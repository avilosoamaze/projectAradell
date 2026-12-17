extends Node

## Hot reload preview. This window stays open. When project files change on
## disk, it reloads scripts and mounts the first zone again.

const ZONE_SCENE := "res://scenes/zone.tscn"
const SELF_SCRIPT := "res://scripts/hot_reload_preview.gd"
const WATCH_EXT := ["gd", "tscn", "json", "png", "ttf"]
const POLL_SEC := 0.5
const QUIET_SEC := 0.4

var _zone: Node = null
var _status: Label
var _stamps: Dictionary = {}
var _poll := 0.0
var _pending := false
var _quiet := 0.0
var _applying := false


func _ready() -> void:
	Game.hot_reload_preview = true
	DisplayServer.window_set_title("Project Aradell — Hot Reload Preview")
	if Game.class_id == "":
		Game.hero_name = "Wanderer"
		Game.class_id = "fire_mage"
		Game.inventory = []
	_build_banner()
	_stamps = _scan()
	_mount_zone()


func _process(delta: float) -> void:
	if _applying:
		return
	if _pending:
		_quiet -= delta
		if _quiet <= 0.0:
			_apply_hot_reload()
		return
	_poll += delta
	if _poll < POLL_SEC:
		return
	_poll = 0.0
	var now := _scan()
	if _changed(now):
		_pending = true
		_quiet = QUIET_SEC
		_status.text = "Hot reload preview — waiting for files to settle"


func _build_banner() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var theme: Theme = preload("res://scripts/ui_theme.gd").make()
	_status = Label.new()
	_status.name = "HotReloadStatus"
	_status.theme = theme
	_status.text = "Hot reload preview"
	_status.position = Vector2(24, 800)
	_status.size = Vector2(1100, 48)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color("f0c36a"))
	layer.add_child(_status)


func _mount_zone() -> void:
	if is_instance_valid(_zone):
		_zone.free()
	_zone = null
	var packed := ResourceLoader.load(ZONE_SCENE, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
	if packed == null:
		_status.text = "Hot reload preview — the first zone scene did not load"
		push_error("Hot reload preview could not load %s" % ZONE_SCENE)
		return
	_zone = packed.instantiate()
	add_child(_zone)
	move_child(_zone, 0)


func _apply_hot_reload() -> void:
	_applying = true
	_pending = false
	var now := _scan()
	var changed: Array[String] = []
	for path in now.keys():
		if not _stamps.has(path) or int(_stamps[path]) != int(now[path]):
			changed.append(path)
	for path in _stamps.keys():
		if not now.has(path):
			changed.append(str(path))
	_stamps = now
	var self_changed := false
	var game_changed := false
	# Drop the zone before reloading its scripts. Godot refuses a script
	# reload while an instance of that script is still alive.
	if is_instance_valid(_zone):
		_zone.free()
		_zone = null
	for path in changed:
		if path == SELF_SCRIPT:
			self_changed = true
			continue
		if path.ends_with("game.gd"):
			game_changed = true
			continue
		if path.ends_with(".gd"):
			_reload_script(path)
	_mount_zone()
	if game_changed:
		_status.text = "Hot reload preview — launch it again to pick up Game autoload changes"
	elif self_changed:
		_status.text = "Hot reload preview — launch it again to pick up changes to the hot reload preview itself"
	else:
		_status.text = "Hot reload preview"
	print("HOT_RELOAD ", ", ".join(changed))
	_applying = false


func _reload_script(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Hot reload preview could not read %s" % path)
		return
	var script := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE) as GDScript
	if script == null:
		script = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as GDScript
	if script == null:
		push_error("Hot reload preview could not load %s" % path)
		_status.text = "Hot reload preview — reload failed for %s" % path.get_file()
		return
	script.source_code = text
	var keep_state := path.ends_with("game.gd")
	var err := script.reload(keep_state)
	if err != OK:
		push_error("Hot reload preview could not reload %s (%s)" % [path, err])
		_status.text = "Hot reload preview — reload failed for %s" % path.get_file()


func _changed(now: Dictionary) -> bool:
	if now.size() != _stamps.size():
		return true
	for path in now.keys():
		if not _stamps.has(path) or int(_stamps[path]) != int(now[path]):
			return true
	return false


func _scan() -> Dictionary:
	var stamps := {}
	_walk("res://", stamps)
	return stamps


func _walk(dir_path: String, stamps: Dictionary) -> void:
	var folder := DirAccess.open(dir_path)
	if folder == null:
		return
	folder.list_dir_begin()
	var name := folder.get_next()
	while name != "":
		if not name.begins_with("."):
			var path := dir_path.path_join(name)
			if folder.current_is_dir():
				if name != ".godot":
					_walk(path, stamps)
			else:
				var ext := name.get_extension().to_lower()
				if ext in WATCH_EXT:
					stamps[path] = FileAccess.get_modified_time(path)
		name = folder.get_next()
	folder.list_dir_end()
