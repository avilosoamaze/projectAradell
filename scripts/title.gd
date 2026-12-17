extends Control


const UiThemeScript = preload("res://scripts/ui_theme.gd")

var _leaving := false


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
	backdrop.offset_left = 0.0
	backdrop.offset_top = 0.0
	backdrop.offset_right = 0.0
	backdrop.offset_bottom = 0.0
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	# Fill the window, then center the block. A fixed position assumed the
	# full 1152x864 frame was visible, which crops the title in a smaller window.
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_left = 0.0
	center.offset_top = 0.0
	center.offset_right = 0.0
	center.offset_bottom = 0.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 28)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)

	var title := Label.new()
	title.text = "Project Aradell"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.clip_text = false
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color("f0c36a"))
	column.add_child(title)

	var sub := Label.new()
	sub.text = "The barren wasteland"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.clip_text = false
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.add_theme_font_size_override("font_size", 24)
	sub.add_theme_color_override("font_color", Color("c4b4a4"))
	column.add_child(sub)

	if Game.has_save():
		var continue_btn := Button.new()
		continue_btn.name = "Continue"
		continue_btn.text = "Continue"
		continue_btn.custom_minimum_size = Vector2(320, 64)
		continue_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		continue_btn.focus_mode = Control.FOCUS_ALL
		continue_btn.mouse_filter = Control.MOUSE_FILTER_STOP
		continue_btn.pressed.connect(_continue_game)
		column.add_child(continue_btn)

	var button := Button.new()
	button.name = "NewGame"
	button.text = "New Game"
	button.custom_minimum_size = Vector2(320, 64)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.pressed.connect(_new_game)
	column.add_child(button)
	var continue_focus := column.get_node_or_null("Continue") as Button
	if continue_focus != null:
		continue_focus.grab_focus()
	else:
		button.grab_focus()

	var hot_reload := Button.new()
	hot_reload.name = "HotReloadPreview"
	hot_reload.text = "Hot reload preview"
	hot_reload.custom_minimum_size = Vector2(320, 64)
	hot_reload.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hot_reload.focus_mode = Control.FOCUS_ALL
	hot_reload.mouse_filter = Control.MOUSE_FILTER_STOP
	hot_reload.pressed.connect(_open_hot_reload_preview)
	column.add_child(hot_reload)

	var note := Label.new()
	note.text = "Godot 4.8 stable  ·  one screen is not the whole zone"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.clip_text = false
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.add_theme_color_override("font_color", Color("8a7a6a"))
	column.add_child(note)

	if Game.demo:
		await get_tree().create_timer(0.35).timeout
		await Game.shot("title")
		_new_game()


func _unhandled_input(event: InputEvent) -> void:
	if _leaving:
		return
	if event.is_action_pressed("ui_accept"):
		_new_game()
		get_viewport().set_input_as_handled()


func _open_hot_reload_preview() -> void:
	if _leaving:
		return
	_leaving = true
	var err := get_tree().change_scene_to_file("res://scenes/hot_reload_preview.tscn")
	if err != OK:
		_leaving = false
		push_error("Could not open the hot reload preview (%s)" % err)


func _new_game() -> void:
	if _leaving:
		return
	_leaving = true
	var err := get_tree().change_scene_to_file("res://scenes/create.tscn")
	if err != OK:
		_leaving = false
		push_error("Could not open character create (%s)" % err)


func _continue_game() -> void:
	if _leaving:
		return
	if not Game.load_save():
		push_error("Could not load save.")
		return
	_leaving = true
	var err := get_tree().change_scene_to_file("res://scenes/zone.tscn")
	if err != OK:
		_leaving = false
		push_error("Could not open wasteland (%s)" % err)
