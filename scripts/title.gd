extends Control


const UiThemeScript = preload("res://scripts/ui_theme.gd")

const TITLE_THEME := "res://audio/title-theme.ogg"
const TITLE_FADE_SEC := 1.4

var _leaving := false
var title_music: AudioStreamPlayer
var title_fade: Tween
var title_token := 0
var mute_btn: Button
var _music_volume_before_mute := 100


func _ready() -> void:
	_prepare_title_music()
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

	mute_btn = Button.new()
	mute_btn.name = "MuteMusic"
	mute_btn.custom_minimum_size = Vector2(320, 64)
	mute_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mute_btn.focus_mode = Control.FOCUS_ALL
	mute_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	mute_btn.pressed.connect(_toggle_title_mute)
	column.add_child(mute_btn)
	_refresh_mute_button()

	var note := Label.new()
	note.text = "Godot 4.8 stable  ·  one screen is not the whole zone"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.clip_text = false
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.add_theme_color_override("font_color", Color("8a7a6a"))
	column.add_child(note)

	_fade_title_in()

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


func _prepare_title_music() -> void:
	title_music = AudioStreamPlayer.new()
	title_music.name = "TitleTheme"
	add_child(title_music)
	Game.wire_music_player(title_music)
	if not FileAccess.file_exists(TITLE_THEME):
		push_error("Title theme is missing at %s" % TITLE_THEME)
		return
	var bytes := FileAccess.get_file_as_bytes(TITLE_THEME)
	var stream := AudioStreamOggVorbis.load_from_buffer(bytes)
	if stream == null:
		push_error("Could not read the title theme")
		return
	stream.loop = true
	title_music.stream = stream
	title_music.volume_linear = 0.0


func _fade_title_in() -> void:
	if title_music == null or title_music.stream == null:
		return
	title_token += 1
	if title_fade != null:
		title_fade.kill()
	if not title_music.playing:
		title_music.volume_linear = 0.0
		title_music.play()
	title_fade = create_tween()
	title_fade.set_trans(Tween.TRANS_SINE)
	title_fade.set_ease(Tween.EASE_IN_OUT)
	title_fade.tween_property(title_music, "volume_linear", 1.0, TITLE_FADE_SEC)


func _fade_title_out() -> void:
	if title_music == null or title_music.stream == null or not title_music.playing:
		return
	title_token += 1
	var token := title_token
	if title_fade != null:
		title_fade.kill()
	title_fade = create_tween()
	title_fade.set_trans(Tween.TRANS_SINE)
	title_fade.set_ease(Tween.EASE_IN_OUT)
	title_fade.tween_property(title_music, "volume_linear", 0.0, TITLE_FADE_SEC)
	title_fade.tween_callback(func() -> void:
		if token == title_token and title_music != null:
			title_music.stop()
	)


func _leave_title(scene_path: String) -> void:
	if _leaving:
		return
	_leaving = true
	_fade_title_out()
	var err := get_tree().change_scene_to_file(scene_path)
	if err != OK:
		_leaving = false
		_fade_title_in()
		push_error("Could not change scene (%s)" % err)


func _open_hot_reload_preview() -> void:
	if _leaving:
		return
	_leave_title("res://scenes/hot_reload_preview.tscn")
func _new_game() -> void:
	if _leaving:
		return
	_leave_title("res://scenes/create.tscn")


func _continue_game() -> void:
	if _leaving:
		return
	_leave_title("res://scenes/character_select.tscn")


func _title_music_muted() -> bool:
	return Game.get_music_volume() <= 0


func _refresh_mute_button() -> void:
	if mute_btn == null:
		return
	mute_btn.text = "Unmute" if _title_music_muted() else "Mute"


func _toggle_title_mute() -> void:
	if _title_music_muted():
		var restore := _music_volume_before_mute
		if restore <= 0:
			restore = 100
		Game.set_music_volume(restore)
	else:
		_music_volume_before_mute = Game.get_music_volume()
		Game.mute_music()
	_refresh_mute_button()
