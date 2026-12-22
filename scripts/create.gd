extends Control

var _picked := ""
var _cards := {}
var _leaving := false
var _name_note: Label


const UiThemeScript = preload("res://scripts/ui_theme.gd")


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var theme: Theme = UiThemeScript.make()
	self.theme = theme

	var backdrop := ColorRect.new()
	backdrop.color = Color("1a1412")
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 36
	root.offset_top = 28
	root.offset_right = -36
	root.offset_bottom = -28
	root.add_theme_constant_override("separation", 18)
	add_child(root)

	var header := Label.new()
	header.text = "Project Aradell"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 36)
	header.add_theme_color_override("font_color", Color("f0c36a"))
	root.add_child(header)

	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override("separation", 16)
	root.add_child(name_row)
	var name_label := Label.new()
	name_label.text = "Name"
	name_row.add_child(name_label)
	var name_edit := LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.text = "Fire Mage"
	name_edit.custom_minimum_size = Vector2(360, 40)
	name_edit.max_length = 16
	UiThemeScript.apply_name_font(name_edit)
	name_edit.text_changed.connect(func(_next: String) -> void:
		if _name_note != null:
			_name_note.text = ""
	)
	name_row.add_child(name_edit)

	_name_note = Label.new()
	_name_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_note.add_theme_color_override("font_color", Color("e07060"))
	root.add_child(_name_note)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	root.add_child(row)

	for class_id in ["fire_mage", "witch", "illusionist", "thief", "sorceress", "voidling"]:
		row.add_child(_card(class_id))

	var begin := Button.new()
	begin.text = "Enter the wasteland"
	begin.custom_minimum_size = Vector2(0, 56)
	begin.pressed.connect(_begin)
	root.add_child(begin)

	name_edit.grab_focus()
	name_edit.select_all()

	if Game.demo:
		await get_tree().create_timer(0.35).timeout
		await Game.shot("create")
		_picked = "fire_mage"
		_begin()


func _input(event: InputEvent) -> void:
	if _leaving:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_back_to_title()


func _back_to_title() -> void:
	if _leaving:
		return
	_leaving = true
	var err := get_tree().change_scene_to_file("res://scenes/title.tscn")
	if err != OK:
		_leaving = false
		push_error("Could not open the title (%s)" % err)


func _card(class_id: String) -> PanelContainer:
	var cls: Dictionary = Game.rules_data["classes"][class_id]
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_pick(class_id)
	)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var sprite := TextureRect.new()
	var sheet: Texture2D = Game.load_texture("res://art/sprites/%s.png" % str(cls["sprite"]))
	var portrait := AtlasTexture.new()
	portrait.atlas = sheet
	portrait.region = Rect2(0, 0, sheet.get_width() / 3.0, sheet.get_height())
	sprite.texture = portrait
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.custom_minimum_size = Vector2(0, 120)
	sprite.expand_mode = TextureRect.EXPAND_KEEP_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	box.add_child(sprite)
	var title := Label.new()
	title.text = str(cls["name"])
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color("f0c36a"))
	box.add_child(title)
	var role := Label.new()
	role.text = str(cls["role"])
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(role)
	var body := Label.new()
	body.text = str(cls["summary"])
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.custom_minimum_size = Vector2(0, 96)
	box.add_child(body)
	_cards[class_id] = panel
	return panel


func _pick(class_id: String) -> void:
	_picked = class_id
	for id in _cards.keys():
		var panel: PanelContainer = _cards[id]
		panel.modulate = Color(1, 1, 1) if id == class_id else Color(0.55, 0.55, 0.55)


func _begin() -> void:
	if _leaving or _picked == "":
		return
	var edit := get_node_or_null("VBoxContainer/HBoxContainer/NameEdit") as LineEdit
	# NameEdit is nested. Search for it.
	edit = find_child("NameEdit", true, false) as LineEdit
	var hero_name := edit.text.strip_edges() if edit else "Wanderer"
	if hero_name == "":
		hero_name = "Wanderer"
	if Game.hero_name_taken(hero_name):
		_name_note.text = "That name is already taken."
		return
	Game.reset_run()
	Game.hero_name = hero_name
	Game.class_id = _picked
	Game.assign_new_save_path(hero_name, _picked)
	get_tree().change_scene_to_file("res://scenes/zone.tscn")
