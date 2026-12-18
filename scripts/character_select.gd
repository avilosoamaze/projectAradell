extends Control

const UiThemeScript = preload("res://scripts/ui_theme.gd")
const SLOT_LIMIT := 4

var _leaving := false
var _list: VBoxContainer
var _new_btn: Button
var _confirm: Control
var _confirm_edit: LineEdit
var _confirm_note: Label
var _confirm_path := ""
var _confirm_name := ""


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

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 12)
	_list.clip_contents = false
	_list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_list)

	_new_btn = Button.new()
	_new_btn.text = "New character"
	_new_btn.custom_minimum_size = Vector2(320, 64)
	_new_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_new_btn.pressed.connect(_new_character)
	column.add_child(_new_btn)

	var back_btn := Button.new()
	back_btn.text = "Back to title"
	back_btn.custom_minimum_size = Vector2(320, 64)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_btn.pressed.connect(_back_to_title)
	column.add_child(back_btn)

	_build_confirm()
	_rebuild_slots()


func _input(event: InputEvent) -> void:
	if _leaving:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _confirm.visible:
			_close_confirm()
			return
		_back_to_title()


func _rebuild_slots() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.free()
	var saves: Array = Game.list_save_summaries()
	var shown := 0
	var first_select: Button = null
	for summary in saves:
		if shown >= SLOT_LIMIT:
			break
		var select_btn := _add_slot(summary)
		if first_select == null:
			first_select = select_btn
		shown += 1
	if shown == 0:
		var empty := Label.new()
		empty.text = "No saved characters yet."
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_theme_color_override("font_color", Color("8a7a6a"))
		_list.add_child(empty)
	_new_btn.disabled = shown >= SLOT_LIMIT
	if _confirm.visible:
		_confirm_edit.grab_focus()
	elif first_select != null:
		first_select.grab_focus()
	else:
		_new_btn.grab_focus()


func _add_slot(summary: Dictionary) -> Button:
	var path := str(summary["path"])
	var hero_name := str(summary["hero_name"])
	var zone_name := str(summary.get("zone_name", "")).strip_edges()
	var panel := PanelContainer.new()
	panel.clip_contents = false
	panel.custom_minimum_size = Vector2(680, 0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", _slot_style(Color("3a241c")))
	_list.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 0)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(name_row)
	var name_label := Label.new()
	name_label.text = hero_name
	name_label.clip_text = false
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiThemeScript.apply_name_font(name_label)
	name_row.add_child(name_label)
	var info := Label.new()
	info.text = "  ·  %s  ·  Lv %d  ·  %s" % [
		str(summary["class_name"]),
		int(summary["level"]),
		zone_name,
	]
	info.clip_text = false
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(info)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(actions)

	var select_btn := Button.new()
	select_btn.text = "Select"
	select_btn.custom_minimum_size = Vector2(160, 48)
	select_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	select_btn.focus_mode = Control.FOCUS_ALL
	select_btn.pressed.connect(func():
		_load_character(path)
	)
	actions.add_child(select_btn)

	var delete_btn := Button.new()
	delete_btn.text = "Delete"
	delete_btn.custom_minimum_size = Vector2(160, 48)
	delete_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	delete_btn.focus_mode = Control.FOCUS_ALL
	delete_btn.pressed.connect(func():
		_ask_delete(path, hero_name)
	)
	actions.add_child(delete_btn)
	return select_btn


func _slot_style(bg: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = Color("c48a3a")
	box.border_width_left = 4
	box.border_width_top = 4
	box.border_width_right = 4
	box.border_width_bottom = 4
	box.set_content_margin_all(12)
	return box


func _build_confirm() -> void:
	_confirm = Control.new()
	_confirm.visible = false
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.z_index = 10
	add_child(_confirm)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	panel.clip_contents = false
	panel.add_theme_stylebox_override("panel", _slot_style(Color("2a1c16")))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var prompt := Label.new()
	prompt.text = "Are you sure? If you are certain, enter the character's name"
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.custom_minimum_size = Vector2(520, 0)
	box.add_child(prompt)

	_confirm_edit = LineEdit.new()
	_confirm_edit.custom_minimum_size = Vector2(520, 40)
	UiThemeScript.apply_name_font(_confirm_edit)
	_confirm_edit.text_submitted.connect(func(_typed: String) -> void:
		_try_delete()
	)
	box.add_child(_confirm_edit)

	_confirm_note = Label.new()
	_confirm_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_note.custom_minimum_size = Vector2(520, 0)
	_confirm_note.add_theme_color_override("font_color", Color("e07060"))
	box.add_child(_confirm_note)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)

	var delete_btn := Button.new()
	delete_btn.text = "Delete"
	delete_btn.custom_minimum_size = Vector2(160, 48)
	delete_btn.pressed.connect(_try_delete)
	row.add_child(delete_btn)

	var back_btn := Button.new()
	back_btn.text = "Back"
	back_btn.custom_minimum_size = Vector2(160, 48)
	back_btn.pressed.connect(_close_confirm)
	row.add_child(back_btn)


func _ask_delete(path: String, hero_name: String) -> void:
	if _leaving:
		return
	_confirm_path = path
	_confirm_name = hero_name
	_confirm_edit.text = ""
	_confirm_note.text = ""
	_confirm.visible = true
	_confirm_edit.grab_focus()


func _close_confirm() -> void:
	_confirm.visible = false
	_confirm_path = ""
	_confirm_name = ""
	_confirm_edit.text = ""
	_confirm_note.text = ""
	_rebuild_slots()


func _try_delete() -> void:
	if not _confirm.visible or _confirm_path == "":
		return
	if not Game.delete_name_matches(_confirm_edit.text, _confirm_name):
		_confirm_note.text = "That name does not match, including capitals. Nothing was deleted."
		return
	var path := _confirm_path
	if Game.active_save_path == path:
		Game.active_save_path = ""
	Game.delete_save_at(path)
	_close_confirm()


func _load_character(path: String) -> void:
	if _leaving or _confirm.visible:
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
	if _leaving or _new_btn.disabled or _confirm.visible:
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
