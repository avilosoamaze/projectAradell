extends Node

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
## Characters start at level 1. The zone shows this; it is not sent by the client.
var level := 1
## Seconds spent walking outside combat since the last fight ended.
var walk_regen := 0.0
var hp_fraction := 0.0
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


func note_hp(current: int, maximum: int) -> void:
	hp_max = maxi(maximum, 1)
	hp = clampi(current, 0, hp_max)
	walk_regen = 0.0
	hp_fraction = 0.0


func clear_hp() -> void:
	hp = -1
	hp_max = -1
	walk_regen = 0.0
	hp_fraction = 0.0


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
