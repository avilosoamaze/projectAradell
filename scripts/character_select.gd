extends Control

const UiThemeScript = preload("res://scripts/ui_theme.gd")

var _leaving := false
var _rows: Array[Button] = []


func _ready() -> void:
	Game.hot_reload_preview = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiThemeScript.make()

	var backdrop := ColorRect.new()
	backdrop.color = Color("1a1412")
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 20)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)

	var title := Label.new()
	title.text = "Choose a character"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("f0c36a"))
	column.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(520, 320)
	scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	column.add_child(scroll)

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	var saves: Array = Game.list_save_summaries()
	for summary in saves:
		list.add_child(_save_row(summary))

	if saves.is_empty():
		var empty := Label.new()
		empty.text = "No saved characters yet."
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_theme_color_override("font_color", Color("8a7a6a"))
		list.add_child(empty)

	var new_btn := Button.new()
	new_btn.text = "New character"
	new_btn.custom_minimum_size = Vector2(320, 64)
	new_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	new_btn.pressed.connect(_new_character)
	column.add_child(new_btn)

	var back_btn := Button.new()
	back_btn.text = "Back to title"
	back_btn.custom_minimum_size = Vector2(320, 64)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_btn.pressed.connect(_back_to_title)
	column.add_child(back_btn)

	if _rows.size() > 0:
		_rows[0].grab_focus()
	elif not saves.is_empty():
		new_btn.grab_focus()
	else:
		new_btn.grab_focus()


func _save_row(summary: Dictionary) -> Button:
	var path := str(summary["path"])
	var label := "%s  ·  %s  ·  Lv %d  ·  HP %d/%d  ·  MP %d/%d" % [
		str(summary["hero_name"]),
		str(summary["class_name"]),
		int(summary["level"]),
		maxi(int(summary["hp"]), 0),
		maxi(int(summary["hp_max"]), 1),
		maxi(int(summary["mp"]), 0),
		maxi(int(summary["mp_max"]), 1),
	]
	var btn := Button.new()
	btn.text = label
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(480, 56)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_ALL
	btn.pressed.connect(func():
		_load_character(path)
	)
	_rows.append(btn)
	return btn


func _load_character(path: String) -> void:
	if _leaving:
		return
	if not Game.load_save(path):
		push_error("Could not load save at %s" % path)
		return
	_leaving = true
	var err := get_tree().change_scene_to_file("res://scenes/zone.tscn")
	if err != OK:
		_leaving = false
		push_error("Could not open wasteland (%s)" % err)


func _new_character() -> void:
	if _leaving:
		return
	_leaving = true
	Game.reset_run()
	var err := get_tree().change_scene_to_file("res://scenes/create.tscn")
	if err != OK:
		_leaving = false
		push_error("Could not open character create (%s)" % err)


func _back_to_title() -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().change_scene_to_file("res://scenes/title.tscn")