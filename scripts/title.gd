extends Control


const UiThemeScript = preload("res://scripts/ui_theme.gd")


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var theme: Theme = UiThemeScript.make()
	self.theme = theme

	var backdrop := ColorRect.new()
	backdrop.color = Color("1a1412")
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_CENTER)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 28)
	column.custom_minimum_size = Vector2(720, 0)
	add_child(column)
	column.position = Vector2(216, 240)

	var title := Label.new()
	title.text = "Project Aradell"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color("f0c36a"))
	column.add_child(title)

	var sub := Label.new()
	sub.text = "The barren wasteland"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 24)
	sub.add_theme_color_override("font_color", Color("c4b4a4"))
	column.add_child(sub)

	var button := Button.new()
	button.text = "New Game"
	button.custom_minimum_size = Vector2(280, 64)
	button.pressed.connect(_new_game)
	column.add_child(button)

	var note := Label.new()
	note.text = "Godot 4.8 stable  ·  one screen is not the whole zone"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_color_override("font_color", Color("8a7a6a"))
	column.add_child(note)

	if Game.demo or Game.class_id != "":
		await get_tree().create_timer(0.35).timeout
		if Game.demo:
			await Game.shot("title")
		_new_game()


func _new_game() -> void:
	if Game.class_id != "" and not Game.demo:
		get_tree().change_scene_to_file("res://scenes/zone.tscn")
		return
	get_tree().change_scene_to_file("res://scenes/create.tscn")
