extends Node

var rules_data: Dictionary = {}
var hero_name := "Wanderer"
var class_id := ""
var inventory: Array = []
var demo := false
var hot_reload_preview := false
var shot_dir := "/tmp/aradell-shots"


func _ready() -> void:
	rules_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	var args := OS.get_cmdline_user_args()
	demo = args.has("--demo")
	var class_flag := args.find("--class")
	if class_flag >= 0 and class_flag + 1 < args.size():
		class_id = str(args[class_flag + 1])
		hero_name = "DJCB"


func class_def() -> Dictionary:
	return rules_data["classes"][class_id]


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
