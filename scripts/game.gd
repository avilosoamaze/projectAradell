extends Node

const LEGACY_SAVE_PATH := "user://aradell_save.json"
const SAVES_DIR := "user://saves"
const SETTINGS_PATH := "user://settings.json"
const SAVE_FORMAT := 1
const ZONE_WASTELAND := "wasteland"
const MUSIC_BUS_NAME := "Music"

## 0–100 shared volume for title, wasteland, and battle music (100 = full).
var music_volume := 100
## Field health bars above the player and enemies. Off matches the current map display.
var field_health_bars := false
## Name and class on the top-left stat card. On by default. Separate from map health bars.
var stat_card_name_class := true

var rules_data: Dictionary = {}
var zones_data: Dictionary = {}
var hero_name := "Wanderer"
var class_id := ""
var inventory: Array = []
var demo := false
var hot_reload_preview := false
var anim_preview := false
var battle_idle_test := false
var basic_attack_test := false
var shot_dir := "/tmp/aradell-shots"
## Path for the active character's save file. Empty until create or load picks one.
var active_save_path := ""
## -1 until a class is chosen. Combat writes the real value; escape does not heal it.
var hp := -1
var hp_max := -1
## -1 until a class is chosen. Combat writes MP. After a fight, MP recovers like HP.
var mp := -1
var mp_max := -1
## Characters start at level 1. The zone shows this; it is not sent by the client.
var level := 1
## Progress toward the next level. The profile bar reads this.
var xp := 0
## Currency total for the active character.
var gold := 0
## Seconds spent in the wasteland with this character loaded.
var play_time_sec := 0.0
var _play_time_saved_floor := 0
## Seconds spent recovering outside combat since the last fight ended.
var walk_regen := 0.0
var hp_fraction := 0.0
## HP when the last fight ended. Recovery fills from this value to full.
var regen_from_hp := -1
## MP when the last fight ended. Recovery fills from this value to full.
var regen_from_mp := -1
## Last field position and cleared encounters (restored when continuing).
var zone_id := ZONE_WASTELAND
var zone_position := Vector2(220, 560)
var defeated_foes: Array = []
## Zone ids whose waypoint the player has physically reached.
var visited_waypoints: Array = []
## After a fight, HP and MP restore to full over this many seconds.
const POST_BATTLE_REGEN_SECONDS := 2.5


func _ready() -> void:
	rules_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	_load_zone_data()
	_ensure_music_bus()
	_load_settings()
	var args := OS.get_cmdline_user_args()
	demo = args.has("--demo")
	anim_preview = args.has("--anim-preview")
	battle_idle_test = args.has("--battle-idle-test")
	basic_attack_test = args.has("--basic-attack-test")
	var class_flag := args.find("--class")
	if class_flag >= 0 and class_flag + 1 < args.size():
		class_id = str(args[class_flag + 1])
		hero_name = "DJCB"
	call_deferred("_hook_autosave_on_quit")


func class_def() -> Dictionary:
	return rules_data["classes"][class_id]


func _load_zone_data() -> void:
	if not zones_data.is_empty():
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones.json"))
	if parsed is Dictionary:
		zones_data = parsed


## Display name stored on the zone record. The wasteland record is "Wasteland".
func zone_display_name(id: String = "") -> String:
	_load_zone_data()
	var key := zone_id if id == "" else id
	if not zones_data.has(key) or not zones_data[key] is Dictionary:
		return ""
	return str((zones_data[key] as Dictionary).get("name", ""))


## The current zone record from data/zones.json. Empty when that id is missing.
func zone_record(id: String = "") -> Dictionary:
	_load_zone_data()
	var key := zone_id if id == "" else id
	if not zones_data.has(key) or not zones_data[key] is Dictionary:
		return {}
	return zones_data[key]


## Existing plate path for a zone. Records may store it as plate or map.
func zone_plate_path(id: String = "") -> String:
	var record := zone_record(id)
	var plate := str(record.get("plate", "")).strip_edges()
	if plate != "":
		return plate
	return str(record.get("map", "")).strip_edges()


## Field theme for a zone. Missing records keep the wasteland walking theme.
func zone_music_path(id: String = "") -> String:
	var music := str(zone_record(id).get("music", "")).strip_edges()
	if music != "":
		return music
	return "res://audio/wasteland-field.ogg"


func zone_tile_cols(id: String = "") -> int:
	return maxi(int(zone_record(id).get("cols", 3)), 1)


func zone_tile_rows(id: String = "") -> int:
	return maxi(int(zone_record(id).get("rows", 2)), 1)


## Name the select screen can show. A save written before zone names still resolves from the zone id.
func zone_name_for_save(data: Dictionary) -> String:
	var stored := str(data.get("zone_name", "")).strip_edges()
	if stored != "":
		return stored
	var id := str(data.get("zone_id", ZONE_WASTELAND))
	return zone_display_name(id)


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
	var before := hp
	hp = clampi(current, 0, hp_max)
	walk_regen = 0.0
	hp_fraction = 0.0
	regen_from_hp = hp
	if hp != before:
		request_immediate_save()


func note_mp(current: int, maximum: int) -> void:
	mp_max = maxi(maximum, 1)
	var before := mp
	mp = clampi(current, 0, mp_max)
	walk_regen = 0.0
	regen_from_mp = mp
	if mp != before:
		request_immediate_save()


## XP to the next level is 100 times (level + 5) squared.
func xp_to_next_level() -> int:
	var step := level + 5
	return 100 * step * step


## An on-level fight grants XP scaled from 3 at level 1, using that same curve.
func xp_for_on_level_fight(fight_level: int) -> int:
	var step := maxi(fight_level, 1) + 5
	return int(3 * step * step / 36.0)


func grant_xp(amount: int) -> void:
	if amount <= 0:
		return
	var before_level := level
	xp += amount
	while xp >= xp_to_next_level():
		xp -= xp_to_next_level()
		level += 1
	if level != before_level or amount > 0:
		request_immediate_save()


func add_play_time(delta: float) -> void:
	if class_id == "" or delta <= 0.0:
		return
	play_time_sec += delta
	var whole := int(play_time_sec)
	if whole > _play_time_saved_floor:
		_play_time_saved_floor = whole
		request_immediate_save()


func adjust_gold(delta: int) -> void:
	if delta == 0:
		return
	gold = maxi(0, gold + delta)
	request_immediate_save()


func request_immediate_save() -> void:
	if class_id == "":
		return
	var tree := get_tree()
	if tree == null:
		return
	var zone = tree.current_scene
	if zone != null and zone.has_method("write_save"):
		zone.call("write_save")


func reset_run() -> void:
	hero_name = "Wanderer"
	class_id = ""
	inventory = []
	level = 1
	xp = 0
	gold = 0
	play_time_sec = 0.0
	_play_time_saved_floor = 0
	active_save_path = ""
	clear_hp()


func clear_hp() -> void:
	hp = -1
	hp_max = -1
	mp = -1
	mp_max = -1
	walk_regen = 0.0
	hp_fraction = 0.0
	regen_from_hp = -1
	regen_from_mp = -1
	zone_id = ZONE_WASTELAND
	zone_position = Vector2(220, 560)
	defeated_foes = []
	visited_waypoints = []


func has_visited_waypoint(zone_id: String) -> bool:
	return visited_waypoints.has(zone_id)


func mark_waypoint_visited(zone_id: String) -> void:
	if zone_id == "" or visited_waypoints.has(zone_id):
		return
	visited_waypoints.append(zone_id)
	request_immediate_save()


## After a fight, HP and MP restore to full over POST_BATTLE_REGEN_SECONDS,
## whether the player walks or stands still. This never runs during a fight.
func walk_outside_combat(delta: float, _moving: bool = true) -> void:
	var hp_needs := hp >= 0 and hp_max > 0 and hp < hp_max
	var mp_needs := mp >= 0 and mp_max > 0 and mp < mp_max
	if not hp_needs and not mp_needs:
		return
	if hp_needs and regen_from_hp < 0:
		regen_from_hp = hp
	if mp_needs and regen_from_mp < 0:
		regen_from_mp = mp
	walk_regen += delta
	var span := maxf(POST_BATTLE_REGEN_SECONDS, 0.001)
	var t := clampf(walk_regen / span, 0.0, 1.0)
	var before_hp := hp
	var before_mp := mp
	if hp_needs:
		var filled_hp := int(round(lerpf(float(regen_from_hp), float(hp_max), t)))
		hp = clampi(filled_hp, 0, hp_max)
		if t >= 1.0:
			hp = hp_max
			hp_fraction = 0.0
	if mp_needs:
		var filled_mp := int(round(lerpf(float(regen_from_mp), float(mp_max), t)))
		mp = clampi(filled_mp, 0, mp_max)
		if t >= 1.0:
			mp = mp_max
	if hp != before_hp or mp != before_mp:
		request_immediate_save()


func test_walk_regen() -> String:
	hp = 10
	hp_max = 90
	walk_regen = 0.0
	hp_fraction = 0.0
	regen_from_hp = 10
	walk_outside_combat(1.0, false)
	if hp <= 10 or hp >= 90:
		return "standing still did not start recovery"
	walk_outside_combat(1.5, true)
	if hp != 90:
		return "recovery did not fill in about 2.5 seconds: %d" % hp
	hp = 89
	regen_from_hp = 89
	walk_regen = 0.0
	walk_outside_combat(5.0, true)
	if hp != 90:
		return "regen passed full"
	hp = 90
	hp_max = 90
	mp = 8
	mp_max = 42
	walk_regen = 0.0
	regen_from_mp = 8
	walk_outside_combat(1.0, false)
	if hp != 90:
		return "full hp changed while mp recovered"
	if mp <= 8 or mp >= 42:
		return "standing still did not start mp recovery"
	walk_outside_combat(1.5, true)
	if mp != 42:
		return "mp recovery did not fill in about 2.5 seconds: %d" % mp
	if hp != 90:
		return "hp left full during mp recovery"
	mp = 41
	regen_from_mp = 41
	walk_regen = 0.0
	walk_outside_combat(5.0, true)
	if mp != 42:
		return "mp regen passed full"
	hp = 10
	hp_max = 90
	mp = 8
	mp_max = 42
	walk_regen = 0.0
	regen_from_hp = 10
	regen_from_mp = 8
	walk_outside_combat(2.5, false)
	if hp != 90:
		return "shared recovery did not fill hp: %d" % hp
	if mp != 42:
		return "shared recovery did not fill mp: %d" % mp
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


func _ensure_saves_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVES_DIR))


func has_save() -> bool:
	return list_save_summaries().size() > 0


## True only when a save already uses this exact name, capitals included.
func hero_name_taken(candidate: String) -> bool:
	for summary in list_save_summaries():
		if str(summary.get("hero_name", "")) == candidate:
			return true
	return false


## Delete proceeds only when the typed text matches the saved name, capitals included.
func delete_name_matches(typed: String, saved_name: String) -> bool:
	return typed == saved_name


func delete_save_at(path: String) -> void:
	if path == "" or not FileAccess.file_exists(path):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func delete_save() -> void:
	if active_save_path != "":
		delete_save_at(active_save_path)
	elif FileAccess.file_exists(LEGACY_SAVE_PATH):
		delete_save_at(LEGACY_SAVE_PATH)


func _slug_for_filename(name: String) -> String:
	var slug := ""
	for ch in name.strip_edges().to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			slug += ch
		elif ch == " " or ch == "-" or ch == "_":
			if slug.length() > 0 and not slug.ends_with("_"):
				slug += "_"
	if slug == "":
		slug = "wanderer"
	return slug


func assign_new_save_path(hero_name_in: String, class_id_in: String) -> void:
	_ensure_saves_dir()
	var base := _slug_for_filename(hero_name_in)
	if class_id_in != "":
		base = "%s_%s" % [base, _slug_for_filename(class_id_in)]
	var candidate := "%s/%s.json" % [SAVES_DIR, base]
	var serial := 2
	while FileAccess.file_exists(candidate):
		candidate = "%s/%s_%d.json" % [SAVES_DIR, base, serial]
		serial += 1
	active_save_path = candidate


func _write_path_for_save() -> String:
	if active_save_path != "":
		return active_save_path
	if FileAccess.file_exists(LEGACY_SAVE_PATH):
		return LEGACY_SAVE_PATH
	_ensure_saves_dir()
	assign_new_save_path(hero_name, class_id)
	return active_save_path


func save_game(position: Vector2, in_fight: bool, combat_state: Dictionary) -> bool:
	if class_id == "":
		return false
	bind_class_hp()
	var path := _write_path_for_save()
	var payload := {
		"format": SAVE_FORMAT,
		"hero_name": hero_name,
		"class_id": class_id,
		"level": level,
		"xp": xp,
		"gold": gold,
		"play_time_sec": play_time_sec,
		"hp": hp,
		"hp_max": hp_max,
		"mp": mp,
		"mp_max": mp_max,
		"walk_regen": walk_regen,
		"hp_fraction": hp_fraction,
		"regen_from_hp": regen_from_hp,
		"regen_from_mp": regen_from_mp,
		"inventory": inventory.duplicate(true),
		"zone_id": zone_id,
		"zone_name": zone_display_name(),
		"position_x": position.x,
		"position_y": position.y,
		"defeated_foes": defeated_foes.duplicate(),
		"visited_waypoints": visited_waypoints.duplicate(),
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
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write save at %s" % path)
		return false
	file.store_string(text)
	file.close()
	zone_position = position
	active_save_path = path
	return true


func _parse_save_dictionary(data: Dictionary) -> bool:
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
	xp = maxi(int(data.get("xp", 0)), 0)
	gold = maxi(int(data.get("gold", 0)), 0)
	play_time_sec = maxf(float(data.get("play_time_sec", 0.0)), 0.0)
	_play_time_saved_floor = int(play_time_sec)
	hp = int(data.get("hp", -1))
	hp_max = int(data.get("hp_max", -1))
	mp = int(data.get("mp", -1))
	mp_max = int(data.get("mp_max", -1))
	walk_regen = float(data.get("walk_regen", 0.0))
	hp_fraction = float(data.get("hp_fraction", 0.0))
	regen_from_hp = int(data.get("regen_from_hp", hp))
	regen_from_mp = int(data.get("regen_from_mp", mp))
	inventory = (data.get("inventory", []) as Array).duplicate(true)
	zone_id = str(data.get("zone_id", ZONE_WASTELAND))
	zone_position = Vector2(float(data.get("position_x", 220.0)), float(data.get("position_y", 560.0)))
	defeated_foes = []
	for id in data.get("defeated_foes", []):
		defeated_foes.append(str(id))
	visited_waypoints = []
	for id in data.get("visited_waypoints", []):
		visited_waypoints.append(str(id))
	bind_class_hp()
	return true


func load_save(path: String = "") -> bool:
	var load_path := path if path != "" else active_save_path
	if load_path == "" and FileAccess.file_exists(LEGACY_SAVE_PATH):
		load_path = LEGACY_SAVE_PATH
	if load_path == "" or not FileAccess.file_exists(load_path):
		return false
	var text := FileAccess.get_file_as_string(load_path)
	var parsed = JSON.parse_string(text)
	if parsed == null or not parsed is Dictionary:
		push_error("Save file is not valid JSON.")
		return false
	if not _parse_save_dictionary(parsed):
		return false
	active_save_path = load_path
	return true


func read_save_summary(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if parsed == null or not parsed is Dictionary:
		return {}
	var data: Dictionary = parsed
	if int(data.get("format", 0)) != SAVE_FORMAT:
		return {}
	var cid := str(data.get("class_id", ""))
	if cid == "" or not rules_data.has("classes") or not rules_data["classes"].has(cid):
		return {}
	var cls: Dictionary = rules_data["classes"][cid]
	return {
		"path": path,
		"hero_name": str(data.get("hero_name", "Wanderer")),
		"class_id": cid,
		"class_name": str(cls.get("name", cid)),
		"level": maxi(int(data.get("level", 1)), 1),
		"hp": int(data.get("hp", -1)),
		"hp_max": int(data.get("hp_max", -1)),
		"mp": int(data.get("mp", -1)),
		"mp_max": int(data.get("mp_max", -1)),
		"zone_id": str(data.get("zone_id", ZONE_WASTELAND)),
		"zone_name": zone_name_for_save(data),
	}


func list_save_summaries() -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	if FileAccess.file_exists(LEGACY_SAVE_PATH):
		var legacy := read_save_summary(LEGACY_SAVE_PATH)
		if not legacy.is_empty():
			out.append(legacy)
			seen[LEGACY_SAVE_PATH] = true
	var dir := DirAccess.open(SAVES_DIR)
	if dir != null:
		dir.list_dir_begin()
		var entry := dir.get_next()
		while entry != "":
			if not dir.current_is_dir() and entry.ends_with(".json"):
				var file_path := "%s/%s" % [SAVES_DIR, entry]
				if not seen.has(file_path):
					var summary := read_save_summary(file_path)
					if not summary.is_empty():
						out.append(summary)
			entry = dir.get_next()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["hero_name"]).nocasecmp_to(str(b["hero_name"])) < 0
	)
	return out


func test_save_roundtrip() -> String:
	if rules_data.is_empty():
		rules_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	var backup := _snapshot_runtime()
	reset_run()
	class_id = "fire_mage"
	hero_name = "Tester"
	level = 1
	xp = 17
	gold = 3
	play_time_sec = 125.5
	hp = 44
	hp_max = 90
	mp = 12
	mp_max = 48
	walk_regen = 1.0
	hp_fraction = 0.25
	regen_from_hp = 44
	regen_from_mp = 12
	inventory = ["potion"]
	defeated_foes = ["vermin_1"]
	zone_position = Vector2(100, 200)
	assign_new_save_path(hero_name, class_id)
	var test_path := active_save_path
	if not save_game(zone_position, false, {}):
		_restore_runtime(backup)
		delete_save_at(test_path)
		return "could not write save"
	if not load_save(test_path):
		_restore_runtime(backup)
		delete_save_at(test_path)
		return "could not read save"
	if hero_name != "Tester" or class_id != "fire_mage" or hp != 44 or mp != 12 or xp != 17 or gold != 3:
		_restore_runtime(backup)
		delete_save_at(test_path)
		return "fields mismatched after load"
	if absf(play_time_sec - 125.5) > 0.01:
		_restore_runtime(backup)
		delete_save_at(test_path)
		return "fields mismatched after load"
	if not hero_name_taken("Tester") or hero_name_taken("tester"):
		_restore_runtime(backup)
		delete_save_at(test_path)
		return "name uniqueness ignored capitals"
	if not delete_name_matches("Tester", "Tester") or delete_name_matches("tester", "Tester"):
		_restore_runtime(backup)
		delete_save_at(test_path)
		return "delete confirmation ignored capitals"
	if absf(walk_regen - 1.0) > 0.001 or absf(hp_fraction - 0.25) > 0.001 or regen_from_hp != 44 or regen_from_mp != 12:
		_restore_runtime(backup)
		delete_save_at(test_path)
		return "regen timers mismatched"
	if zone_position != Vector2(100, 200) or defeated_foes.size() != 1:
		_restore_runtime(backup)
		delete_save_at(test_path)
		return "zone state mismatched"
	var zone_problem := _check_saved_zone_name(test_path)
	if zone_problem != "":
		_restore_runtime(backup)
		delete_save_at(test_path)
		return zone_problem
	xp = 90
	if not load_save(test_path) or xp != 17:
		_restore_runtime(backup)
		delete_save_at(test_path)
		return "switching characters kept the previous xp"
	delete_save_at(test_path)
	var legacy_problem := _check_legacy_and_missing_xp()
	if legacy_problem != "":
		_restore_runtime(backup)
		return legacy_problem
	_restore_runtime(backup)
	return ""


func _check_saved_zone_name(path: String) -> String:
	_load_zone_data()
	if zone_display_name("wasteland") != "Wasteland":
		return "wasteland zone is not named Wasteland"
	for zone_key in zones_data.keys():
		if zone_display_name(str(zone_key)) == "":
			return "zone %s has no display name" % str(zone_key)
	var written = JSON.parse_string(FileAccess.get_file_as_string(path))
	if written == null or not written is Dictionary or str(written.get("zone_name", "")) != "Wasteland":
		return "save did not store the zone name"
	var summary := read_save_summary(path)
	if str(summary.get("zone_name", "")) != "Wasteland":
		return "select summary missing the zone name"
	var older := path.get_basename() + "_unnamed.json"
	var older_text := JSON.stringify({
		"format": SAVE_FORMAT,
		"hero_name": "Older",
		"class_id": "fire_mage",
		"level": 1,
		"zone_id": "wasteland",
	})
	var older_file := FileAccess.open(older, FileAccess.WRITE)
	if older_file == null:
		return "could not write a save without a zone name"
	older_file.store_string(older_text)
	older_file.close()
	var older_summary := read_save_summary(older)
	delete_save_at(older)
	if str(older_summary.get("zone_name", "")) != "Wasteland":
		return "an older save did not resolve the zone name"
	return ""


func _check_legacy_and_missing_xp() -> String:
	var had_legacy := FileAccess.file_exists(LEGACY_SAVE_PATH)
	var legacy_backup := FileAccess.get_file_as_string(LEGACY_SAVE_PATH) if had_legacy else ""
	xp = 41
	level = 3
	hero_name = "Legacy"
	class_id = "witch"
	active_save_path = LEGACY_SAVE_PATH
	if not save_game(Vector2(12, 34), false, {}):
		_restore_legacy_file(had_legacy, legacy_backup)
		return "could not write legacy save"
	xp = 90
	var legacy_ok := load_save(LEGACY_SAVE_PATH) and xp == 41
	_restore_legacy_file(had_legacy, legacy_backup)
	if not legacy_ok:
		return "legacy save did not restore xp"
	_ensure_saves_dir()
	var old_path := "%s/xp_missing_test.json" % SAVES_DIR
	var old_text := JSON.stringify({
		"format": SAVE_FORMAT,
		"hero_name": "Old",
		"class_id": "fire_mage",
		"level": 4,
	})
	var old_file := FileAccess.open(old_path, FileAccess.WRITE)
	if old_file == null:
		return "could not write old save"
	old_file.store_string(old_text)
	old_file.close()
	xp = 80
	if not load_save(old_path) or xp != 0 or level != 4:
		delete_save_at(old_path)
		return "missing xp leaked %d" % xp
	delete_save_at(old_path)
	return ""


func _restore_legacy_file(had_legacy: bool, legacy_backup: String) -> void:
	if not had_legacy:
		delete_save_at(LEGACY_SAVE_PATH)
		return
	var file := FileAccess.open(LEGACY_SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(legacy_backup)
	file.close()


func _snapshot_runtime() -> Dictionary:
	return {
		"hero_name": hero_name,
		"class_id": class_id,
		"inventory": inventory.duplicate(true),
		"level": level,
		"xp": xp,
		"gold": gold,
		"play_time_sec": play_time_sec,
		"hp": hp,
		"hp_max": hp_max,
		"mp": mp,
		"mp_max": mp_max,
		"walk_regen": walk_regen,
		"hp_fraction": hp_fraction,
		"regen_from_hp": regen_from_hp,
		"regen_from_mp": regen_from_mp,
		"zone_id": zone_id,
		"zone_position": zone_position,
		"defeated_foes": defeated_foes.duplicate(),
		"visited_waypoints": visited_waypoints.duplicate(),
		"active_save_path": active_save_path,
	}


func _restore_runtime(snap: Dictionary) -> void:
	hero_name = str(snap["hero_name"])
	class_id = str(snap["class_id"])
	inventory = (snap["inventory"] as Array).duplicate(true)
	level = int(snap["level"])
	xp = int(snap.get("xp", 0))
	gold = int(snap.get("gold", 0))
	play_time_sec = float(snap.get("play_time_sec", 0.0))
	_play_time_saved_floor = int(play_time_sec)
	hp = int(snap["hp"])
	hp_max = int(snap["hp_max"])
	mp = int(snap["mp"])
	mp_max = int(snap["mp_max"])
	walk_regen = float(snap["walk_regen"])
	hp_fraction = float(snap["hp_fraction"])
	regen_from_hp = int(snap.get("regen_from_hp", hp))
	regen_from_mp = int(snap.get("regen_from_mp", mp))
	zone_id = str(snap["zone_id"])
	zone_position = snap["zone_position"]
	defeated_foes = (snap["defeated_foes"] as Array).duplicate()
	visited_waypoints = (snap.get("visited_waypoints", []) as Array).duplicate()
	active_save_path = str(snap.get("active_save_path", ""))


func _ensure_music_bus() -> void:
	var idx := AudioServer.get_bus_index(MUSIC_BUS_NAME)
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, MUSIC_BUS_NAME)
		AudioServer.set_bus_send(idx, "Master")
	_apply_music_volume()


func wire_music_player(player: AudioStreamPlayer) -> void:
	_ensure_music_bus()
	player.bus = MUSIC_BUS_NAME


func get_music_volume() -> int:
	return music_volume


func set_music_volume(percent: int) -> void:
	music_volume = clampi(percent, 0, 100)
	_apply_music_volume()
	_save_settings()


func mute_music() -> void:
	set_music_volume(0)


func get_field_health_bars() -> bool:
	return field_health_bars


func set_field_health_bars(on: bool) -> void:
	field_health_bars = on
	_save_settings()


func get_stat_card_name_class() -> bool:
	return stat_card_name_class


func set_stat_card_name_class(on: bool) -> void:
	stat_card_name_class = on
	_save_settings()


func _apply_music_volume() -> void:
	var idx := AudioServer.get_bus_index(MUSIC_BUS_NAME)
	if idx < 0:
		return
	if music_volume <= 0:
		AudioServer.set_bus_mute(idx, true)
		return
	AudioServer.set_bus_mute(idx, false)
	var linear := music_volume / 100.0
	AudioServer.set_bus_volume_db(idx, linear_to_db(linear))


func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	if parsed is Dictionary:
		if parsed.has("music_volume"):
			music_volume = clampi(int(parsed["music_volume"]), 0, 100)
		elif bool(parsed.get("music_muted", false)):
			music_volume = 0
		field_health_bars = bool(parsed.get("field_health_bars", false))
		stat_card_name_class = bool(parsed.get("stat_card_name_class", true))
	_apply_music_volume()


func _save_settings() -> void:
	var data := {}
	if FileAccess.file_exists(SETTINGS_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if parsed is Dictionary:
			data = parsed
	data["music_volume"] = music_volume
	data["field_health_bars"] = field_health_bars
	data["stat_card_name_class"] = stat_card_name_class
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data))


func _hook_autosave_on_quit() -> void:
	var tree := get_tree()
	if tree == null:
		return
	if not tree.about_to_quit.is_connected(_save_on_exit):
		tree.about_to_quit.connect(_save_on_exit)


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