extends Node

const SAVE_PATH := "user://aradell_save.json"
const SAVE_FORMAT := 1
const ZONE_WASTELAND := "wasteland"

var rules_data: Dictionary = {}
var hero_name := "Wanderer"
var class_id := ""
var inventory: Array = []
var demo := false
var hot_reload_preview := false
var anim_preview := false
var shot_dir := "/tmp/aradell-shots"
## -1 until a class is chosen. Combat writes the real value; escape does not heal it.
var hp := -1
var hp_max := -1
## -1 until a class is chosen. Combat writes MP; the field keeps it between fights.
var mp := -1
var mp_max := -1
## Characters start at level 1. The zone shows this; it is not sent by the client.
var level := 1
## Seconds spent walking outside combat since the last fight ended.
var walk_regen := 0.0
var hp_fraction := 0.0
## Last field position and cleared encounters (restored when continuing).
var zone_id := ZONE_WASTELAND
var zone_position := Vector2(220, 560)
var defeated_foes: Array = []
const WALK_REGEN_DELAY := 60.0
const WALK_REGEN_RATE := 1.0


func _ready() -> void:
	rules_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	var args := OS.get_cmdline_user_args()
	demo = args.has("--demo")
	anim_preview = args.has("--anim-preview")
	var class_flag := args.find("--class")
	if class_flag >= 0 and class_flag + 1 < args.size():
		class_id = str(args[class_flag + 1])
		hero_name = "DJCB"


func class_def() -> Dictionary:
	return rules_data["classes"][class_id]


func bind_class_hp() -> void:
	if class_id == "":
		return
	var maximum := int(class_def()["hp"])
	hp_max = maximum
	if hp < 0 or hp > maximum:
		hp = maximum
	bind_class_mp()


func bind_class_mp() -> void:
	if class_id == "":
		return
	var maximum := int(class_def()["mp"])
	mp_max = maximum
	if mp < 0 or mp > maximum:
		mp = maximum


func note_hp(current: int, maximum: int) -> void:
	hp_max = maxi(maximum, 1)
	hp = clampi(current, 0, hp_max)
	walk_regen = 0.0
	hp_fraction = 0.0


func note_mp(current: int, maximum: int) -> void:
	mp_max = maxi(maximum, 1)
	mp = clampi(current, 0, mp_max)


func reset_run() -> void:
	hero_name = "Wanderer"
	class_id = ""
	inventory = []
	level = 1
	clear_hp()


func clear_hp() -> void:
	hp = -1
	hp_max = -1
	mp = -1
	mp_max = -1
	walk_regen = 0.0
	hp_fraction = 0.0
	zone_id = ZONE_WASTELAND
	zone_position = Vector2(220, 560)
	defeated_foes = []


## Walking outside combat. The first minute does not heal. After that, each
## further second of walking restores WALK_REGEN_RATE hit points. Standing still
## does not count, and this never runs during a fight.
func walk_outside_combat(delta: float, moving: bool) -> void:
	if hp < 0 or hp_max <= 0 or not moving or hp >= hp_max:
		return
	var before := walk_regen
	walk_regen += delta
	if walk_regen <= WALK_REGEN_DELAY:
		return
	var regen_from := maxf(before, WALK_REGEN_DELAY)
	hp_fraction += WALK_REGEN_RATE * (walk_regen - regen_from)
	var gained := int(hp_fraction)
	if gained <= 0:
		return
	hp_fraction -= float(gained)
	hp = mini(hp_max, hp + gained)


func test_walk_regen() -> String:
	hp = 10
	hp_max = 90
	walk_regen = 0.0
	hp_fraction = 0.0
	walk_outside_combat(59.0, true)
	if hp != 10:
		return "regen healed before a minute of walking"
	walk_outside_combat(30.0, false)
	if hp != 10 or walk_regen != 59.0:
		return "standing still advanced recovery"
	walk_outside_combat(1.0, true)
	if hp != 10:
		return "the first minute of walking healed"
	walk_outside_combat(3.0, true)
	if hp != 13:
		return "regen rate %d" % hp
	hp = 89
	walk_outside_combat(5.0, true)
	if hp != 90:
		return "regen passed full"
	return ""


func load_texture(path: String) -> Texture2D:
	var image := Image.new()
	var err := image.load(path)
	if err != OK:
		push_error("Could not read %s (%s)" % [path, err])
		return null
	return ImageTexture.create_from_image(image)


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(shot_dir)
	var path := "%s/%s.png" % [shot_dir, name]
	image.save_png(path)
	print("SHOT ", path)


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func save_game(position: Vector2, in_fight: bool, combat_state: Dictionary) -> bool:
	if class_id == "":
		return false
	bind_class_hp()
	var payload := {
		"format": SAVE_FORMAT,
		"hero_name": hero_name,
		"class_id": class_id,
		"level": level,
		"hp": hp,
		"hp_max": hp_max,
		"mp": mp,
		"mp_max": mp_max,
		"walk_regen": walk_regen,
		"hp_fraction": hp_fraction,
		"inventory": inventory.duplicate(true),
		"zone_id": zone_id,
		"position_x": position.x,
		"position_y": position.y,
		"defeated_foes": defeated_foes.duplicate(),
		"gauge_speed": int(class_def()["speed"]),
		"walk_speed": int(class_def()["map_speed"]),
	}
	if in_fight and combat_state.has("combatants") and combat_state["combatants"].has("hero"):
		var hero: Dictionary = combat_state["combatants"]["hero"]
		payload["hp"] = int(hero["hp"])
		payload["hp_max"] = int(hero["hp_max"])
		payload["mp"] = int(hero["mp"])
		payload["mp_max"] = int(hero.get("mp_max", mp_max))
		payload["inventory"] = (hero["inventory"] as Array).duplicate(true)
	var text := JSON.stringify(payload)
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write save at %s" % SAVE_PATH)
		return false
	file.store_string(text)
	file.close()
	zone_position = position
	return true


func load_save() -> bool:
	if not has_save():
		return false
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	var parsed = JSON.parse_string(text)
	if parsed == null or not parsed is Dictionary:
		push_error("Save file is not valid JSON.")
		return false
	var data: Dictionary = parsed
	if int(data.get("format", 0)) != SAVE_FORMAT:
		push_error("Unsupported save format.")
		return false
	var cid := str(data.get("class_id", ""))
	if cid == "" or not rules_data.has("classes") or not rules_data["classes"].has(cid):
		push_error("Save has an unknown class.")
		return false
	hero_name = str(data.get("hero_name", "Wanderer"))
	class_id = cid
	level = maxi(int(data.get("level", 1)), 1)
	hp = int(data.get("hp", -1))
	hp_max = int(data.get("hp_max", -1))
	mp = int(data.get("mp", -1))
	mp_max = int(data.get("mp_max", -1))
	walk_regen = float(data.get("walk_regen", 0.0))
	hp_fraction = float(data.get("hp_fraction", 0.0))
	inventory = (data.get("inventory", []) as Array).duplicate(true)
	zone_id = str(data.get("zone_id", ZONE_WASTELAND))
	zone_position = Vector2(float(data.get("position_x", 220.0)), float(data.get("position_y", 560.0)))
	defeated_foes = []
	for id in data.get("defeated_foes", []):
		defeated_foes.append(str(id))
	bind_class_hp()
	return true


func test_save_roundtrip() -> String:
	if rules_data.is_empty():
		rules_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	var backup := _snapshot_runtime()
	reset_run()
	class_id = "fire_mage"
	hero_name = "Tester"
	level = 1
	hp = 44
	hp_max = 90
	mp = 12
	mp_max = 48
	walk_regen = 12.5
	hp_fraction = 0.25
	inventory = ["potion"]
	defeated_foes = ["vermin_1"]
	zone_position = Vector2(100, 200)
	if not save_game(zone_position, false, {}):
		_restore_runtime(backup)
		return "could not write save"
	if not load_save():
		_restore_runtime(backup)
		return "could not read save"
	if hero_name != "Tester" or class_id != "fire_mage" or hp != 44 or mp != 12:
		_restore_runtime(backup)
		return "fields mismatched after load"
	if absf(walk_regen - 12.5) > 0.001 or absf(hp_fraction - 0.25) > 0.001:
		_restore_runtime(backup)
		return "regen timers mismatched"
	if zone_position != Vector2(100, 200) or defeated_foes.size() != 1:
		_restore_runtime(backup)
		return "zone state mismatched"
	delete_save()
	_restore_runtime(backup)
	return ""


func _snapshot_runtime() -> Dictionary:
	return {
		"hero_name": hero_name,
		"class_id": class_id,
		"inventory": inventory.duplicate(true),
		"level": level,
		"hp": hp,
		"hp_max": hp_max,
		"mp": mp,
		"mp_max": mp_max,
		"walk_regen": walk_regen,
		"hp_fraction": hp_fraction,
		"zone_id": zone_id,
		"zone_position": zone_position,
		"defeated_foes": defeated_foes.duplicate(),
	}


func _restore_runtime(snap: Dictionary) -> void:
	hero_name = str(snap["hero_name"])
	class_id = str(snap["class_id"])
	inventory = (snap["inventory"] as Array).duplicate(true)
	level = int(snap["level"])
	hp = int(snap["hp"])
	hp_max = int(snap["hp_max"])
	mp = int(snap["mp"])
	mp_max = int(snap["mp_max"])
	walk_regen = float(snap["walk_regen"])
	hp_fraction = float(snap["hp_fraction"])
	zone_id = str(snap["zone_id"])
	zone_position = snap["zone_position"]
	defeated_foes = (snap["defeated_foes"] as Array).duplicate()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_on_exit()
		get_tree().quit()


func _save_on_exit() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var zone := tree.current_scene
	if zone != null and zone.has_method("write_save"):
		zone.call("write_save")
