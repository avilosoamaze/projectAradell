extends Node2D

const RulesScript = preload("res://scripts/sim/rules.gd")
const BattleMenu = preload("res://scripts/battle_menu.gd")
const ZoneMapScript = preload("res://scripts/zone_map.gd")

var rules = RulesScript.new()
var state: Dictionary = {}
var in_fight := false
var actors := {}
var player: Node2D
var foe: Node2D
var field_foes: Array[Node2D] = []
var map_size := Vector2.ZERO
var map_cols := 3
var map_rows := 2
var zone_map: Control
var mode := "move"
var menu: Array = []
var menu_index := 0
var chosen_ability := ""
var chosen_hex := ""
var chosen_item := -1
var menu_box: BattleMenu
var log_label: Label
var gauge_box: VBoxContainer
var banner: Label
var stat_card: PanelContainer
var stat_name: Label
var stat_class: Label
var stat_level: Label
var stat_hp: Label
var stat_mp: Label
var stat_status: Label
var stat_enemy: Label
var stat_divider: ColorRect
var summary: Label
var profile_panel: PanelContainer
var profile_from_menu := false
var profile_name: Label
var profile_label: Label
var profile_xp_bar: ProgressBar
var pause_panel: PanelContainer
var pause_page_main: VBoxContainer
var pause_page_settings: VBoxContainer
var pause_page_graphics: VBoxContainer
var pause_page_interface: VBoxContainer
var pause_page_sound: VBoxContainer
var map_health_bars_button: Button
var stat_card_name_class_button: Button
var pause_subpage := "main"
const SAVE_EXIT_TITLE_LABEL := "Save and exit to title screen"
var music_volume_slider: HSlider
var music_mute_button: Button
var _music_volume_before_mute := 100
var banner_token := 0
var fight_panel: PanelContainer
var textures := {}
const WALK_COLUMNS := 4
const WALK_ROWS := 8
const WALK_SHEETS: Array[String] = ["fire_mage", "witch", "illusionist", "thief", "sorceress", "voidling"]
const BATTLE_IDLE_FRAMES := 4
const BATTLE_IDLE_FPS := 6.0
# Sheet rows, matching tools/build_animations.py: S SE E NE N NW W SW.
const FACING_ROWS: Array[int] = [2, 1, 0, 7, 6, 5, 4, 3]
const PARTY_CASTS: Array[String] = [
	"fire", "wildfire", "conflagration", "kindle", "cinder", "hex", "dispel",
	"polymorph", "glower", "unhex", "image", "double", "echo", "redirect",
	"mug", "bomb", "cat", "clone", "knife", "spark", "wisp",
]
const SORCERESS_BASICS: Array[String] = ["ice_spike", "lightning", "spark_flame", "rock", "tornado"]
var walk_clock := 0.0
var battle_idle_clock := 0.0
var last_basic_clip := ""
var last_basic_sheet := ""
var last_basic_origin := Vector2.ZERO
var last_basic_dest := Vector2.ZERO
var last_basic_fx: Sprite2D
var sorceress_choices: Array[String] = []
var thief_home := Vector2.ZERO
var thief_returned := false
var click_goal := Vector2.ZERO
var click_walking := false
var selected_foe: Node2D
const CLICK_ARRIVE := 4.0
const FOE_FIGHT_RANGE := 150.0
const WAYPOINT_REACH := 64.0
var waypoint_node: Node2D
var map_texture: Texture2D
var zone_record: Dictionary = {}
var zone_changing := false
var battle_music: AudioStreamPlayer
var battle_fade: Tween
var battle_token := 0
var field_music: AudioStreamPlayer
var field_fade: Tween
var field_token := 0
const BATTLE_THEME := "res://audio/battle-theme.ogg"
const FIELD_THEME := "res://audio/wasteland-field.ogg"
const BATTLE_FADE_SEC := 1.4


const ZONE_ID := "wasteland"


func _ready() -> void:
	Game._load_zone_data()
	if Game.zone_id == "" or not Game.zones_data.has(Game.zone_id):
		Game.zone_id = ZONE_ID
	zone_record = Game.zone_record()
	_prepare_battle_music()
	_prepare_field_music()
	_build_map()
	_build_hero()
	_build_foe()
	_build_waypoint()
	_apply_field_save()
	_build_ui()
	if Game.anim_preview:
		_anim_preview()
	elif Game.demo:
		_demo()
	elif Game.battle_idle_test:
		_battle_idle_test()
	elif Game.basic_attack_test:
		_basic_attack_test()
	_fade_field_in()


func _build_map() -> void:
	var plate_path := Game.zone_plate_path()
	if plate_path == "":
		plate_path = str(zone_record.get("map", "res://art/map/wasteland-zone.png"))
	map_texture = Game.load_texture(plate_path) if plate_path != "" else null
	var plate := Vector2(1152, 864)
	if map_texture != null:
		plate = Vector2(map_texture.get_width(), map_texture.get_height())
	map_cols = Game.zone_tile_cols()
	map_rows = Game.zone_tile_rows()
	var cols := map_cols
	var rows := map_rows
	map_size = Vector2(plate.x * cols, plate.y * rows)
	var ground: Texture2D = map_texture
	var tiles := Node2D.new()
	tiles.name = "Ground"
	add_child(tiles)
	if ground != null:
		for y in rows:
			for x in cols:
				var sprite := Sprite2D.new()
				sprite.texture = ground
				sprite.centered = false
				sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				sprite.position = Vector2(x * plate.x, y * plate.y)
				tiles.add_child(sprite)
	var world := Node2D.new()
	world.name = "Actors"
	world.y_sort_enabled = true
	add_child(world)


func _build_hero() -> void:
	var cls: Dictionary = Game.class_def()
	player = _make_actor("hero", str(cls["sprite"]), Vector2(220, 560), Game.hero_name)
	var camera := Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(map_size.x)
	camera.limit_bottom = int(map_size.y)
	player.add_child(camera)
	Game.bind_class_hp()
	if Game.class_id != "":
		player.position = Game.zone_position


func _apply_field_save() -> void:
	var remove: Array[Node2D] = []
	for node in field_foes:
		if defeated_foe_saved(str(node.name)):
			remove.append(node)
	for node in remove:
		field_foes.erase(node)
		actors.erase(node.name)
		node.queue_free()


func defeated_foe_saved(foe_name: String) -> bool:
	return Game.defeated_foes.has(foe_name)


func write_save() -> bool:
	if player == null or Game.class_id == "":
		return false
	Game.zone_position = player.position
	if not in_fight:
		Game.inventory = _carry_inventory()
	return Game.save_game(player.position, in_fight, state)


func _save_and_exit_to_title() -> void:
	if not write_save():
		push_error("Save failed before exit to title.")
		if profile_panel != null and profile_panel.visible:
			_fill_profile("\n\nSave failed.")
		return
	if pause_panel != null and pause_panel.visible:
		_close_pause_menu()
	if profile_panel != null and profile_panel.visible:
		_close_profile()
	get_tree().change_scene_to_file("res://scenes/title.tscn")


func _try_zone_exit() -> bool:
	if in_fight or zone_changing or player == null:
		return false
	var edge := ""
	if player.position.x < 24.0:
		edge = "left"
	elif player.position.x > map_size.x - 24.0:
		edge = "right"
	elif player.position.y < 48.0:
		edge = "top"
	elif player.position.y > map_size.y - 24.0:
		edge = "bottom"
	if edge == "":
		return false
	var exits: Dictionary = zone_record.get("exits", {})
	if not exits.has(edge):
		return false
	_enter_zone(exits[edge])
	return true


func _enter_zone(exit: Dictionary) -> void:
	zone_changing = true
	var dest := str(exit.get("zone", ""))
	var arrive := str(exit.get("arrive", "left"))
	Game._load_zone_data()
	if dest == "" or not Game.zones_data.has(dest):
		zone_changing = false
		return
	var x := clampf(player.position.x, 64.0, map_size.x - 64.0)
	var y := clampf(player.position.y, 72.0, map_size.y - 64.0)
	if arrive == "left":
		x = 64.0
	elif arrive == "right":
		x = map_size.x - 64.0
	elif arrive == "top":
		y = 72.0
	elif arrive == "bottom":
		y = map_size.y - 64.0
	Game.zone_id = dest
	Game.zone_position = Vector2(x, y)
	# write_save() copies the edge just left, which is the opposite side of the new zone.
	if Game.class_id != "":
		if not in_fight:
			Game.inventory = _carry_inventory()
		Game.save_game(Game.zone_position, in_fight, state)
	get_tree().change_scene_to_file("res://scenes/zone.tscn")


func _build_foe() -> void:
	# Same encounter pattern as the wasteland: eight level-1 ash rats and one scavenger.
	for row in zone_record.get("foes", []):
		var foe_row: Dictionary = row
		var node := _make_actor(str(foe_row["id"]), str(foe_row["sprite"]), Vector2(float(foe_row["x"]), float(foe_row["y"])), str(foe_row["name"]))
		node.set_meta("enemy_id", str(foe_row["enemy"]))
		node.set_meta("sprite_id", str(foe_row["sprite"]))
		var body: Sprite2D = node.get_node("Body")
		var scale_n := float(foe_row.get("scale", 1))
		body.scale = Vector2(scale_n, scale_n)
		_prepare_enemy_label(node, str(foe_row["name"]))
		field_foes.append(node)
		if str(foe_row["enemy"]) == "ash_scavenger":
			foe = node


func _enemy_record(enemy_id: String) -> Dictionary:
	var enemies: Dictionary = rules.data.get("enemies", {})
	if enemies.has(enemy_id) and enemies[enemy_id] is Dictionary:
		return enemies[enemy_id]
	return {}


func _enemy_level(enemy_id: String) -> int:
	var record := _enemy_record(enemy_id)
	if record.has("level"):
		return maxi(int(record["level"]), 1)
	return 1


func _enemy_title(enemy_id: String, actor_name: String) -> String:
	var record := _enemy_record(enemy_id)
	var shown := str(record.get("name", actor_name))
	return "%s LV %d" % [shown, _enemy_level(enemy_id)]


func _prepare_enemy_label(node: Node2D, actor_name: String) -> void:
	node.set_meta("actor_name", actor_name)
	var label: Label = node.get_node("Name")
	label.text = _enemy_title(str(node.get_meta("enemy_id", "")), actor_name)
	label.visible = false
	label.size = Vector2(240, 24)
	label.position.x = -120


func _refresh_enemy_labels() -> void:
	var nearest: Node2D = null
	if not in_fight:
		nearest = _nearest_foe()
	for node in field_foes:
		if not is_instance_valid(node):
			continue
		var label := node.get_node_or_null("Name") as Label
		if label == null:
			continue
		var show := node == nearest or node == selected_foe
		label.visible = show
		if show:
			label.text = _enemy_title(str(node.get_meta("enemy_id", "")), str(node.get_meta("actor_name", label.text)))


func _nearest_foe() -> Node2D:
	var best: Node2D = null
	var best_d := FOE_FIGHT_RANGE
	for node in field_foes:
		if not is_instance_valid(node):
			continue
		var dist := player.position.distance_to(node.position)
		if dist < best_d:
			best = node
			best_d = dist
	return best


func _combat_node(id: String) -> Node2D:
	if id == "scavenger" and is_instance_valid(foe):
		return foe
	if actors.has(id):
		return actors[id]
	return null


func _make_actor(id: String, sprite_id: String, pos: Vector2, actor_name: String) -> Node2D:
	var node := Node2D.new()
	node.name = id
	node.position = pos
	var shadow := Sprite2D.new()
	shadow.name = "Shadow"
	var body := Sprite2D.new()
	body.name = "Body"
	body.centered = false
	body.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_apply_sprite(body, sprite_id)
	var label := Label.new()
	label.name = "Name"
	label.text = actor_name
	label.position = Vector2(-60, -_frame_size(body).y - 28)
	label.size = Vector2(120, 24)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color("f4e2c4"))
	node.add_child(shadow)
	node.add_child(body)
	node.add_child(label)
	$Actors.add_child(node)
	actors[id] = node
	return node


func _tex_path(path: String) -> Texture2D:
	if textures.has(path):
		return textures[path]
	textures[path] = Game.load_texture(path)
	return textures[path]


func _tex(sprite_id: String) -> Texture2D:
	return _tex_path("res://art/sprites/%s.png" % sprite_id)


func _apply_sprite(body: Sprite2D, sprite_id: String) -> void:
	# Field bodies use the class plate sheet. The eight-row walk sheets from
	# 7a18c93 draw the body off the feet, so the character clipped and vanished
	# while crossing from one screen of the map to the next.
	body.set_meta("sprite_id", sprite_id)
	body.set_meta("showing_back", false)
	body.set_meta("battle_idle", false)
	body.texture = _tex(sprite_id)
	body.hframes = 3 if WALK_SHEETS.has(sprite_id) else 1
	body.vframes = 1
	body.frame = 0
	body.flip_h = false
	body.offset = Vector2.ZERO
	var size := _frame_size(body)
	body.position = Vector2(-size.x * body.scale.x * 0.5, -size.y * body.scale.y)


func _show_back(body: Sprite2D, on: bool) -> void:
	var sprite_id := str(body.get_meta("sprite_id", ""))
	if not WALK_SHEETS.has(sprite_id):
		return
	if bool(body.get_meta("showing_back", false)) == on:
		return
	body.set_meta("showing_back", on)
	var frame := body.frame
	if on:
		body.texture = _tex_path("res://art/sprites/rear/%s.png" % sprite_id)
	else:
		body.texture = _tex(sprite_id)
	body.hframes = 3
	body.vframes = 1
	body.frame = mini(frame, body.hframes - 1)


# Sorceress and Voidling keep their new backs on the walk sheet: northeast
# row 3, north row 4, northwest row 5. The other classes still use rear/.
func _apply_rear_rows(body: Sprite2D, dir: Vector2) -> bool:
	var sprite_id := str(body.get_meta("sprite_id", ""))
	if sprite_id != "sorceress" and sprite_id != "voidling":
		return false
	if dir.y < 0.0:
		var row := _facing_row(dir)
		if row != 3 and row != 4 and row != 5:
			row = 4
		var tex := _tex_path("res://art/sprites/walk/%s.png" % sprite_id)
		if body.texture != tex or body.hframes < WALK_COLUMNS or body.vframes < WALK_ROWS:
			body.texture = tex
			body.hframes = WALK_COLUMNS
			body.vframes = WALK_ROWS
			body.frame = 0
		body.flip_h = false
		body.set_meta("rear_row", row)
		body.set_meta("side_row", -1)
		body.set_meta("diag_row", -1)
		body.set_meta("facing", row)
		body.set_meta("showing_back", false)
		return true
	if int(body.get_meta("rear_row", -1)) >= 0:
		body.texture = _tex(sprite_id)
		body.hframes = 3
		body.vframes = 1
		body.frame = 0
		body.flip_h = false
		body.set_meta("rear_row", -1)
		body.set_meta("showing_back", false)
	return false


# Southeast, northeast, northwest, and southwest for the classes whose
# version 1.5 paste had a new sheet. Rows are 1, 3, 5, and 7.
const DIAGONAL_CLASSES: Array[String] = ["fire_mage", "illusionist", "thief", "sorceress", "witch"]


func _apply_diag_rows(body: Sprite2D, dir: Vector2) -> bool:
	var sprite_id := str(body.get_meta("sprite_id", ""))
	if not DIAGONAL_CLASSES.has(sprite_id):
		return false
	var row := -1
	if dir.length_squared() > 0.0001:
		var faced := _facing_row(dir)
		if faced == 1 or faced == 3 or faced == 5 or faced == 7:
			row = faced
	if row >= 0:
		var tex := _tex_path("res://art/sprites/walk/%s.png" % sprite_id)
		if body.texture != tex or body.hframes < WALK_COLUMNS or body.vframes < WALK_ROWS:
			body.texture = tex
			body.hframes = WALK_COLUMNS
			body.vframes = WALK_ROWS
			body.frame = 0
		body.flip_h = false
		body.set_meta("diag_row", row)
		body.set_meta("rear_row", -1)
		body.set_meta("side_row", -1)
		body.set_meta("facing", row)
		body.set_meta("showing_back", false)
		return true
	if int(body.get_meta("diag_row", -1)) >= 0:
		body.texture = _tex(sprite_id)
		body.hframes = 3
		body.vframes = 1
		body.frame = 0
		body.flip_h = false
		body.set_meta("diag_row", -1)
		body.set_meta("showing_back", false)
	return false


# Straight left and right for the classes that received a version 1.5 side
# sheet. East is row 2, west is row 6.
const SIDE_RIGHT: Array[String] = ["fire_mage", "illusionist", "thief", "sorceress", "witch"]
const SIDE_LEFT: Array[String] = ["fire_mage", "illusionist", "thief", "sorceress", "voidling", "witch"]


func _apply_side_rows(body: Sprite2D, dir: Vector2) -> bool:
	var sprite_id := str(body.get_meta("sprite_id", ""))
	var row := -1
	if dir.y == 0.0 and dir.x > 0.0 and SIDE_RIGHT.has(sprite_id):
		row = 2
	elif dir.y == 0.0 and dir.x < 0.0 and SIDE_LEFT.has(sprite_id):
		row = 6
	if row >= 0:
		var tex := _tex_path("res://art/sprites/walk/%s.png" % sprite_id)
		if body.texture != tex or body.hframes < WALK_COLUMNS or body.vframes < WALK_ROWS:
			body.texture = tex
			body.hframes = WALK_COLUMNS
			body.vframes = WALK_ROWS
			body.frame = 0
		body.flip_h = false
		body.set_meta("side_row", row)
		body.set_meta("rear_row", -1)
		body.set_meta("diag_row", -1)
		body.set_meta("facing", row)
		body.set_meta("showing_back", false)
		return true
	if int(body.get_meta("side_row", -1)) >= 0:
		body.texture = _tex(sprite_id)
		body.hframes = 3
		body.vframes = 1
		body.frame = 0
		body.flip_h = false
		body.set_meta("side_row", -1)
		body.set_meta("showing_back", false)
	return false


func _frame_size(body: Sprite2D) -> Vector2:
	var cols := maxi(body.hframes, 1)
	var rows := maxi(body.vframes, 1)
	return Vector2(body.texture.get_width() / float(cols), body.texture.get_height() / float(rows))


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = preload("res://scripts/ui_theme.gd").make()
	layer.add_child(root)

	stat_card = PanelContainer.new()
	stat_card.name = "StatCard"
	stat_card.position = Vector2(16, 16)
	stat_card.custom_minimum_size = Vector2(280, 248)
	stat_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stat_card)
	var stat_box := VBoxContainer.new()
	stat_box.add_theme_constant_override("separation", 4)
	stat_card.add_child(stat_box)
	stat_name = _stat_line("Name")
	preload("res://scripts/ui_theme.gd").apply_name_font(stat_name)
	stat_box.add_child(stat_name)
	stat_class = _stat_line("Class")
	stat_box.add_child(stat_class)
	stat_level = _stat_line("Level")
	stat_box.add_child(stat_level)
	stat_hp = _stat_line("HP")
	stat_box.add_child(stat_hp)
	stat_mp = _stat_line("MP")
	stat_box.add_child(stat_mp)
	stat_status = _stat_line("Status")
	stat_status.visible = false
	stat_box.add_child(stat_status)
	stat_divider = ColorRect.new()
	stat_divider.name = "StatDivider"
	stat_divider.color = Color("c48a3a")
	stat_divider.custom_minimum_size = Vector2(248, 2)
	stat_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_divider.visible = false
	stat_box.add_child(stat_divider)
	stat_enemy = Label.new()
	stat_enemy.name = "SelectedEnemy"
	stat_enemy.custom_minimum_size = Vector2(248, 72)
	stat_enemy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stat_enemy.add_theme_font_size_override("font_size", 16)
	stat_enemy.add_theme_color_override("font_color", Color("f4e2c4"))
	stat_enemy.text = ""
	stat_box.add_child(stat_enemy)
	_refresh_stat_card()

	var profile_button := Button.new()
	profile_button.name = "ProfileButton"
	profile_button.text = "Profile"
	profile_button.position = Vector2(980, 12)
	profile_button.size = Vector2(148, 40)
	profile_button.focus_mode = Control.FOCUS_NONE
	profile_button.pressed.connect(_toggle_profile)
	root.add_child(profile_button)

	profile_panel = PanelContainer.new()
	profile_panel.name = "Profile"
	profile_panel.position = Vector2(330, 150)
	profile_panel.size = Vector2(490, 420)
	profile_panel.visible = false
	root.add_child(profile_panel)
	var profile_box := VBoxContainer.new()
	profile_box.add_theme_constant_override("separation", 8)
	profile_panel.add_child(profile_box)
	profile_name = Label.new()
	profile_name.name = "ProfileName"
	preload("res://scripts/ui_theme.gd").apply_name_font(profile_name)
	profile_box.add_child(profile_name)
	profile_label = Label.new()
	profile_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	profile_label.custom_minimum_size = Vector2(450, 220)
	profile_box.add_child(profile_label)
	profile_xp_bar = ProgressBar.new()
	profile_xp_bar.name = "XpBar"
	profile_xp_bar.show_percentage = false
	profile_xp_bar.custom_minimum_size = Vector2(450, 18)
	profile_box.add_child(profile_xp_bar)
	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 12)
	profile_box.add_child(save_row)
	var save_profile := Button.new()
	save_profile.text = "Save"
	save_profile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_profile.pressed.connect(_save_from_profile)
	save_row.add_child(save_profile)
	var save_exit := Button.new()
	save_exit.text = SAVE_EXIT_TITLE_LABEL
	save_exit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_exit.pressed.connect(_save_and_exit_to_title)
	save_row.add_child(save_exit)
	var close_profile := Button.new()
	close_profile.text = "Close"
	close_profile.pressed.connect(_exit_profile)
	profile_box.add_child(close_profile)

	_build_pause_menu(root)
	_build_zone_map(root)

	banner = Label.new()
	banner.position = Vector2(280, 120)
	banner.size = Vector2(600, 80)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 28)
	banner.add_theme_color_override("font_color", Color("f0c36a"))
	banner.visible = false
	root.add_child(banner)

	fight_panel = PanelContainer.new()
	fight_panel.position = Vector2(16, 620)
	fight_panel.size = Vector2(1120, 228)
	fight_panel.visible = false
	root.add_child(fight_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	fight_panel.add_child(row)
	gauge_box = VBoxContainer.new()
	gauge_box.custom_minimum_size = Vector2(420, 0)
	row.add_child(gauge_box)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(mid)
	log_label = Label.new()
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_label.custom_minimum_size = Vector2(360, 140)
	mid.add_child(log_label)
	summary = Label.new()
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_theme_color_override("font_color", Color("f0c36a"))
	mid.add_child(summary)
	menu_box = BattleMenu.new()
	menu_box.name = "BattleMenu"
	menu_box.summary = summary
	menu_box.custom_minimum_size = Vector2(280, 0)
	menu_box.activated.connect(_activate)
	row.add_child(menu_box)


func _process(delta: float) -> void:
	_tick_play_time(delta)
	_refresh_profile_xp_if_open()
	_refresh_zone_map()
	if in_fight:
		_refresh_field_health_bars()
		if state.is_empty():
			return
		var events: Array = rules.advance(state, delta)
		_play(events)
		_refresh_gauges()
		_bob(false)
		_tick_battle_idle(delta)
		_tick_poses()
		_tick_status()
		_refresh_stat_card()
		return
	_move(delta)
	_note_waypoint_visit()
	Game.walk_outside_combat(delta, true)
	_tick_poses()
	_tick_status()


func _tick_play_time(delta: float) -> void:
	if Game.class_id == "" or Game.demo or Game.anim_preview or zone_changing:
		return
	Game.add_play_time(delta)


func _move(delta: float) -> void:
	if preview_driving or zone_changing:
		return
	if zone_map != null and zone_map.visible:
		return
	var x := 0.0
	var y := 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"):
		x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"):
		x += 1.0
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"):
		y -= 1.0
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"):
		y += 1.0
	var moving := x != 0.0 or y != 0.0
	var facing := Vector2(x, y)
	var travel := facing
	if moving:
		click_walking = false
	elif click_walking:
		var to_goal := click_goal - player.position
		if to_goal.length() <= CLICK_ARRIVE:
			player.position = click_goal
			click_walking = false
		else:
			travel = to_goal
			facing = _click_facing(to_goal)
			moving = true
	if moving:
		var speed := float(Game.class_def()["map_speed"])
		var step := travel.normalized() * speed * delta
		if click_walking and step.length() >= player.position.distance_to(click_goal):
			player.position = click_goal
			click_walking = false
		else:
			player.position += step
		if _try_zone_exit():
			return
		player.position.x = clampf(player.position.x, 24, map_size.x - 24)
		player.position.y = clampf(player.position.y, 48, map_size.y - 24)
		write_save()
		var body: Sprite2D = player.get_node("Body")
		# The four diagonals use the walk-sheet rows when that class has a new
		# sheet. Straight up still uses the back. Straight left and right use
		# the side rows. Sorceress and Voidling have no rear file, so straight
		# up loads the north row of the walk sheet.
		if not _apply_diag_rows(body, facing) and not _apply_rear_rows(body, facing) and not _apply_side_rows(body, facing):
			if facing.y < 0.0:
				body.flip_h = false
				_show_back(body, true)
			elif facing.x < 0.0:
				body.flip_h = true
				_show_back(body, false)
			elif facing.x > 0.0:
				body.flip_h = false
				_show_back(body, false)
			else:
				_show_back(body, false)
		_step_walk(body, delta, facing)
	else:
		walk_clock = 0.0
		var idle: Sprite2D = player.get_node("Body")
		if int(idle.get_meta("diag_row", -1)) >= 0:
			idle.frame_coords = Vector2i(0, int(idle.get_meta("diag_row")))
		elif int(idle.get_meta("rear_row", -1)) >= 0:
			idle.frame_coords = Vector2i(0, int(idle.get_meta("rear_row")))
		elif int(idle.get_meta("side_row", -1)) >= 0:
			idle.frame_coords = Vector2i(0, int(idle.get_meta("side_row")))
		elif idle.hframes > 1 and idle.vframes <= 1:
			idle.frame = 0
	_bob(moving)
	_refresh_enemy_labels()
	_refresh_field_health_bars()
	_refresh_stat_card()
	_refresh_selection()


func _field_health_bar(node: Node2D) -> ProgressBar:
	var bar := node.get_node_or_null("FieldHealth") as ProgressBar
	if bar != null:
		return bar
	bar = ProgressBar.new()
	bar.name = "FieldHealth"
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(44, 6)
	bar.size = Vector2(44, 6)
	bar.visible = false
	node.add_child(bar)
	return bar


func _place_field_health_bar(node: Node2D, bar: ProgressBar) -> void:
	var body: Sprite2D = node.get_node_or_null("Body")
	var top := -8.0
	if body != null:
		top = body.position.y - 8.0
	var label := node.get_node_or_null("Name") as Label
	if label != null and label.visible:
		top = minf(top, label.position.y - 8.0)
	bar.position = Vector2(-22, top)


func _refresh_field_health_bars() -> void:
	var show := Game.get_field_health_bars() and not in_fight and player != null
	if player != null:
		Game.bind_class_hp()
		var hero_bar := _field_health_bar(player)
		hero_bar.max_value = maxf(float(Game.hp_max), 1.0)
		hero_bar.value = clampf(float(Game.hp), 0.0, hero_bar.max_value)
		hero_bar.visible = show
		_place_field_health_bar(player, hero_bar)
	for node in field_foes:
		if node == null or not is_instance_valid(node):
			continue
		var record := _enemy_record(str(node.get_meta("enemy_id", "")))
		var maximum := maxf(float(record.get("hp", 1)), 1.0)
		var bar := _field_health_bar(node)
		bar.max_value = maximum
		bar.value = maximum
		bar.visible = show
		_place_field_health_bar(node, bar)


func _bob(moving: bool) -> void:
	for id in actors.keys():
		var node: Node2D = actors[id]
		if node == null or not is_instance_valid(node):
			continue
		var body: Sprite2D = node.get_node_or_null("Body")
		if body == null or body.texture == null:
			continue
		var size := _frame_size(body)
		body.position = Vector2(-size.x * body.scale.x * 0.5, -size.y * body.scale.y)


func _click_world(event: InputEventMouseButton) -> Vector2:
	return get_canvas_transform().affine_inverse() * event.position


func _foe_at_world(world: Vector2) -> Node2D:
	var best: Node2D = null
	var best_d := INF
	for node in field_foes:
		if not is_instance_valid(node):
			continue
		if not _foe_contains_point(node, world):
			continue
		var dist := world.distance_to(node.position)
		if dist < best_d:
			best = node
			best_d = dist
	return best


func _foe_contains_point(node: Node2D, world: Vector2) -> bool:
	var body: Sprite2D = node.get_node_or_null("Body")
	if body != null and body.texture != null:
		var size := _frame_size(body)
		var rect := Rect2(node.position + body.position, Vector2(size.x * absf(body.scale.x), size.y * absf(body.scale.y)))
		if rect.has_point(world):
			return true
	var label := node.get_node_or_null("Name") as Label
	if label != null and label.visible:
		var label_rect := Rect2(node.position + label.position, label.size)
		if label_rect.has_point(world):
			return true
	return false


func _field_click_blocked() -> bool:
	if in_fight or zone_changing or preview_driving or player == null:
		return true
	if pause_panel != null and pause_panel.visible:
		return true
	if profile_panel != null and profile_panel.visible:
		return true
	if zone_map != null and zone_map.visible:
		return true
	return false


func _selection_text(node: Node2D) -> String:
	var enemy_id := str(node.get_meta("enemy_id", ""))
	var record := _enemy_record(enemy_id)
	var title := _enemy_title(enemy_id, str(node.get_meta("actor_name", node.name)))
	var hp := int(record.get("hp", 0))
	var mp := int(record.get("mp", 0))
	var speed := int(record.get("speed", 0))
	return "%s\nHP %d\nMP %d\nSpeed %d" % [title, hp, mp, speed]


func _stat_line(node_name: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color("f4e2c4"))
	return label


func _refresh_stat_card() -> void:
	if stat_card == null:
		return
	Game.bind_class_hp()
	Game.bind_class_mp()
	var level_now := Game.level
	var hp_now := Game.hp
	var hp_max_now := Game.hp_max
	var mp_now := Game.mp
	var mp_max_now := Game.mp_max
	if in_fight and state.has("combatants") and state["combatants"].has("hero"):
		var hero: Dictionary = state["combatants"]["hero"]
		hp_now = int(hero["hp"])
		hp_max_now = int(hero.get("hp_max", hp_max_now))
		mp_now = int(hero["mp"])
		mp_max_now = int(hero.get("mp_max", mp_max_now))
	var show_identity := Game.get_stat_card_name_class()
	stat_name.visible = show_identity
	stat_class.visible = show_identity
	if show_identity:
		stat_name.text = Game.hero_name
		var class_name_text := ""
		if Game.class_id != "":
			class_name_text = str(Game.class_def().get("name", Game.class_id))
		stat_class.text = class_name_text
	else:
		stat_name.text = ""
		stat_class.text = ""
	stat_level.text = "Level %d" % level_now
	stat_hp.text = "HP %d/%d" % [hp_now, hp_max_now]
	stat_mp.text = "MP %d/%d" % [mp_now, mp_max_now]
	var recovering := (not in_fight) and (Game.hp < Game.hp_max or Game.mp < Game.mp_max)
	stat_status.visible = recovering
	stat_status.text = "Recovering" if recovering else ""


func _refresh_selection() -> void:
	if stat_enemy == null:
		return
	if in_fight or selected_foe == null or not is_instance_valid(selected_foe):
		if selected_foe != null and not is_instance_valid(selected_foe):
			selected_foe = null
		stat_enemy.text = ""
		if stat_divider != null:
			stat_divider.visible = false
		return
	stat_enemy.text = _selection_text(selected_foe)
	if stat_divider != null:
		stat_divider.visible = true


func _handle_left_click(event: InputEventMouseButton) -> void:
	if _field_click_blocked():
		return
	var clicked := _foe_at_world(_click_world(event))
	selected_foe = clicked
	_refresh_selection()
	_refresh_enemy_labels()


func _handle_right_click(event: InputEventMouseButton) -> void:
	if _field_click_blocked():
		return
	var world := _click_world(event)
	var clicked := _foe_at_world(world)
	if clicked != null and player.position.distance_to(clicked.position) < FOE_FIGHT_RANGE:
		click_walking = false
		foe = clicked
		start_fight()
		return
	click_goal = Vector2(
		clampf(world.x, 24.0, map_size.x - 24.0),
		clampf(world.y, 48.0, map_size.y - 24.0)
	)
	click_walking = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_handle_left_click(event)
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_handle_right_click(event)
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_C:
			_toggle_profile_hotkey()
			return
		if event.keycode == KEY_ESCAPE:
			if profile_from_menu and profile_panel != null and profile_panel.visible:
				_return_profile_to_menu()
				return
			if pause_panel != null and pause_panel.visible:
				_pause_handle_escape()
				return
			if zone_map != null and zone_map.visible:
				_close_zone_map()
				return
			if not in_fight and profile_panel != null and profile_panel.visible:
				_close_profile()
				return
			_open_pause_menu()
			return
		if event.keycode == KEY_M:
			if _pause_menu_holds_input():
				return
			_toggle_zone_map()
			return
		if event.keycode == KEY_Z and zone_map != null and zone_map.visible:
			if _pause_menu_holds_input():
				return
			if zone_map.showing_global:
				_open_zone_map()
			else:
				_open_global_map()
			return
		if in_fight and _pause_menu_holds_input():
			return
		if zone_map != null and zone_map.visible:
			return
		if not in_fight and (event.keycode == KEY_Z or event.keycode == KEY_ENTER or event.keycode == KEY_SPACE):
			var nearest := _nearest_foe()
			if nearest != null:
				foe = nearest
				start_fight()
			return
		if not in_fight:
			return
		if event.keycode == KEY_X:
			_back_menu()
		elif event.keycode == KEY_UP or event.keycode == KEY_W:
			_move_menu(-1)
		elif event.keycode == KEY_DOWN or event.keycode == KEY_S:
			_move_menu(1)
		elif event.keycode == KEY_Z or event.keycode == KEY_ENTER or event.keycode == KEY_SPACE:
			_activate(menu_index)


func start_fight() -> void:
	click_walking = false
	var seed_value := randi()
	Game.bind_class_hp()
	var enemy_id := str(foe.get_meta("enemy_id", "ash_scavenger"))
	var sprite_id := str(foe.get_meta("sprite_id", "ash_scavenger"))
	Game.bind_class_mp()
	state = rules.new_encounter(Game.hero_name, Game.class_id, Game.inventory.duplicate(), seed_value, Game.hp, Game.mp, enemy_id)
	in_fight = true
	_refresh_enemy_labels()
	_refresh_selection()
	fight_panel.visible = true
	banner.visible = false
	mode = "wait_gauge"
	_dismiss_banner()
	_set_body("hero", str(Game.class_def()["sprite"]))
	_show_battle_idle()
	_set_body("scavenger", sprite_id)
	_play(rules.advance(state, 0.0))
	_refresh_gauges()
	if in_fight and mode == "wait_gauge":
		_clear_charging_menu()
	_fade_field_out()
	_fade_battle_in()


func _move_menu(step: int) -> void:
	if menu.is_empty() or mode == "done":
		return
	var guard := 0
	while guard < menu.size():
		menu_index = (menu_index + step + menu.size()) % menu.size()
		if bool(menu[menu_index]["enabled"]):
			break
		guard += 1
	_paint_menu()


func _back_menu() -> void:
	if mode == "targets" or mode == "hex" or mode == "items":
		chosen_ability = ""
		chosen_hex = ""
		chosen_item = -1
		_open_abilities()


func _activate(index: int) -> void:
	if index < 0 or index >= menu.size():
		return
	if not bool(menu[index]["enabled"]):
		return
	menu_index = index
	var entry: Dictionary = menu[index]
	match mode:
		"abilities":
			chosen_ability = str(entry["id"])
			var ability: Dictionary = rules.data["abilities"][chosen_ability]
			if chosen_ability == "hex":
				_open_hex()
			elif chosen_ability == "use":
				_open_items()
			elif str(ability["target"]) == "self" or str(ability["target"]) == "decoy_slot" or str(ability["target"]) == "encounter" or str(ability["target"]) == "all_enemies":
				_commit([])
			else:
				_open_targets()
		"hex":
			chosen_hex = str(entry["id"])
			_open_targets()
		"items":
			chosen_item = int(entry["id"])
			var item_id := str(state["combatants"]["hero"]["inventory"][chosen_item])
			var item: Dictionary = rules.data["items"][item_id]
			if str(item["target"]) == "one_enemy" or str(item["target"]) == "one_ally":
				_open_item_targets(str(item["target"]))
			else:
				_commit([])
		"targets":
			_commit([str(entry["id"])])


func _clear_charging_menu() -> void:
	mode = "wait_gauge"
	menu = []
	menu_index = 0
	_paint_menu()


func _open_abilities() -> void:
	if str(state.get("waiting_on", "")) != "hero":
		_clear_charging_menu()
		return
	mode = "abilities"
	menu = []
	var hero: Dictionary = state["combatants"]["hero"]
	var ids: Array = (Game.class_def()["abilities"] as Array).duplicate()
	ids.append("wait")
	ids.append("run")
	for ability_id in ids:
		var ability: Dictionary = rules.data["abilities"][str(ability_id)]
		var enabled := true
		var reason := ""
		if rules._silenced(hero) and bool(ability.get("spell", false)):
			enabled = false
			reason = " silenced"
		elif int(hero["mp"]) < int(ability.get("mp", 0)):
			enabled = false
			reason = " no MP"
		elif str(ability_id) == "use" and (hero["inventory"] as Array).is_empty():
			enabled = false
			reason = " empty"
		var cost := ""
		if int(ability.get("mp", 0)) > 0:
			cost = "  %d MP" % int(ability.get("mp", 0))
		menu.append({
			"id": str(ability_id),
			"label": "%s%s%s" % [str(ability["name"]), cost, reason],
			"enabled": enabled,
			"summary": str(ability["summary"]),
		})
	menu_index = 0
	_paint_menu()


func _open_hex() -> void:
	mode = "hex"
	menu = []
	for kind in ["slow", "silence", "blind"]:
		menu.append({"id": kind, "label": kind.capitalize(), "enabled": true, "summary": "Hex: %s." % kind})
	menu_index = 0
	_paint_menu()


func _open_items() -> void:
	mode = "items"
	menu = []
	var bag: Array = state["combatants"]["hero"]["inventory"]
	for i in bag.size():
		var item: Dictionary = rules.data["items"][str(bag[i])]
		menu.append({"id": i, "label": str(item["name"]), "enabled": true, "summary": str(item["summary"])})
	menu_index = 0
	_paint_menu()


func _open_targets() -> void:
	mode = "targets"
	menu = []
	var ids: Array = rules.legal_targets(state, "hero", chosen_ability)
	for id in ids:
		menu.append({"id": str(id), "label": _target_label(str(id)), "enabled": true, "summary": "Choose a target."})
	menu_index = 0
	_paint_menu()


func _open_item_targets(kind: String) -> void:
	mode = "targets"
	menu = []
	for id in state["combatants"].keys():
		var actor: Dictionary = state["combatants"][id]
		if not bool(actor["alive"]):
			continue
		var ok := false
		if kind == "one_enemy" and str(actor["side"]) == "enemy" and not bool(actor["is_decoy"]):
			ok = true
		if kind == "one_ally" and str(actor["side"]) == "party":
			ok = true
		if ok:
			menu.append({"id": str(id), "label": _target_label(str(id)), "enabled": true, "summary": "Choose a target."})
	menu_index = 0
	_paint_menu()


func _target_label(id: String) -> String:
	var actor: Dictionary = state["combatants"][id]
	if str(actor.get("form", "")) != "":
		return "%s (%s)" % [str(actor["form"]).capitalize(), str(actor["name"])]
	if bool(actor["is_decoy"]):
		return "Image"
	return str(actor["name"])


func _commit(targets: Array) -> void:
	var extra := {}
	if chosen_hex != "":
		extra["hex"] = chosen_hex
	if chosen_item >= 0:
		extra["item_index"] = chosen_item
	var result: Dictionary = rules.act(state, "hero", chosen_ability, targets, extra)
	_play(result.get("events", []))
	if not bool(result["ok"]):
		summary.text = str(result["error"])
		return
	chosen_ability = ""
	chosen_hex = ""
	chosen_item = -1
	_play(rules.advance(state, 0.0))
	_refresh_gauges()
	if str(state["phase"]) == "fight" and str(state["waiting_on"]) == "hero":
		_open_abilities()
	elif in_fight:
		_clear_charging_menu()
	else:
		mode = "done"
		menu = []
		_paint_menu()


func _play(events: Array) -> void:
	for event in events:
		var kind := str(event.get("type", ""))
		if kind == "log":
			pass
		elif kind == "form":
			_set_body(str(event["id"]), str(event["animal"]))
		elif kind == "unform":
			if actors.has(str(event["id"])):
				var sprite_id := str(state["combatants"][str(event["id"])]["sprite"])
				_set_body(str(event["id"]), sprite_id)
		elif kind == "spawn":
			_spawn_image(str(event["id"]), str(event["sprite"]))
		elif kind == "down":
			var fallen := _combat_node(str(event["id"]))
			if fallen == null:
				pass
			elif str(event["id"]) != "hero" and str(event["id"]) != "scavenger":
				fallen.queue_free()
				actors.erase(str(event["id"]))
			else:
				fallen.modulate = Color(0.45, 0.45, 0.45)
		elif kind == "victory" or kind == "defeat" or kind == "escape":
			_end_fight(kind)
		_present(event)
	if in_fight or fight_panel.visible:
		_refresh_log()
		_refresh_gauges()
		if mode == "wait_gauge" and str(state.get("waiting_on", "")) == "hero" and str(state.get("phase", "")) == "fight":
			_open_abilities()
	_save_after_events(events)


func _save_after_events(events: Array) -> void:
	if events.is_empty():
		return
	for event in events:
		if str((event as Dictionary).get("type", "")) != "log":
			write_save()
			return


func _end_fight(kind: String) -> void:
	_fade_battle_out()
	_fade_field_in()
	in_fight = false
	mode = "done"
	Game.inventory = _carry_inventory()
	var hero: Dictionary = state["combatants"]["hero"]
	Game.note_hp(int(hero["hp"]), int(hero["hp_max"]))
	Game.note_mp(int(hero["mp"]), int(hero.get("mp_max", Game.mp_max)))
	var fallen_name := str(state["combatants"]["scavenger"]["name"])
	if kind == "victory":
		Game.grant_xp(_victory_xp())
		_show_result("%s falls." % fallen_name)
		_remove_dead_rat()
	elif kind == "escape":
		_show_result("You leave the fight.")
	else:
		_respawn_after_death()
		_show_result("You fall in the ash.")
	fight_panel.visible = false
	if is_instance_valid(foe):
		foe.modulate = Color(1, 1, 1)
	if Game.class_id != "":
		_set_body("hero", str(Game.class_def()["sprite"]))
	_refresh_enemy_labels()
	_refresh_selection()
	write_save()


func _waypoint_record(zone_id: String = "") -> Dictionary:
	var record := zone_record if zone_id == "" or zone_id == Game.zone_id else Game.zone_record(zone_id)
	var waypoint: Variant = record.get("waypoint", {})
	if waypoint is Dictionary:
		return waypoint
	return {}


func _waypoint_point(zone_id: String = "") -> Vector2:
	var waypoint := _waypoint_record(zone_id)
	return Vector2(float(waypoint.get("x", 220.0)), float(waypoint.get("y", 560.0)))


func _waypoint_marks() -> Dictionary:
	var marks := {}
	Game._load_zone_data()
	for zone_key in Game.zones_data.keys():
		var zone_id := str(zone_key)
		var waypoint := _waypoint_record(zone_id)
		if waypoint.is_empty():
			continue
		marks[zone_id] = {
			"name": str(waypoint.get("name", "Waypoint")),
			"pos": Vector2(float(waypoint.get("x", 0.0)), float(waypoint.get("y", 0.0))),
			"visited": Game.has_visited_waypoint(zone_id),
		}
	return marks


func _build_waypoint() -> void:
	var waypoint := _waypoint_record()
	if waypoint.is_empty():
		return
	waypoint_node = Node2D.new()
	waypoint_node.name = "Waypoint"
	waypoint_node.position = _waypoint_point()
	var body := Sprite2D.new()
	body.name = "Body"
	body.centered = false
	body.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body.texture = _waypoint_texture(Game.zone_id)
	body.position = Vector2(-16, -40)
	waypoint_node.add_child(body)
	var label := Label.new()
	label.name = "Name"
	label.text = str(waypoint.get("name", "Waypoint"))
	label.position = Vector2(-70, -64)
	label.size = Vector2(140, 22)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color("f4e2c4"))
	waypoint_node.add_child(label)
	$Actors.add_child(waypoint_node)


func _waypoint_texture(zone_id: String) -> Texture2D:
	var image := Image.create(32, 40, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	if zone_id == "frostfield":
		_paint_ice_cairn(image)
	elif zone_id == "jade_forest":
		_paint_stone_shrine(image)
	elif zone_id == "lantern_city":
		_paint_street_lantern(image)
	else:
		_paint_charred_stump(image)
	return ImageTexture.create_from_image(image)


func _paint_rect(image: Image, rect: Rect2i, color: Color) -> void:
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height():
				image.set_pixel(x, y, color)


func _paint_charred_stump(image: Image) -> void:
	_paint_rect(image, Rect2i(10, 16, 12, 22), Color("3a2418"))
	_paint_rect(image, Rect2i(8, 12, 16, 8), Color("2a1810"))
	_paint_rect(image, Rect2i(12, 8, 8, 6), Color("1a100c"))
	_paint_rect(image, Rect2i(14, 18, 4, 16), Color("5a3824"))


func _paint_ice_cairn(image: Image) -> void:
	_paint_rect(image, Rect2i(6, 28, 20, 8), Color("d8eef8"))
	_paint_rect(image, Rect2i(9, 20, 14, 9), Color("b7d7ea"))
	_paint_rect(image, Rect2i(12, 12, 8, 9), Color("eef8ff"))
	_paint_rect(image, Rect2i(14, 8, 4, 5), Color("ffffff"))


func _paint_stone_shrine(image: Image) -> void:
	_paint_rect(image, Rect2i(8, 30, 16, 8), Color("6d6a62"))
	_paint_rect(image, Rect2i(11, 16, 10, 15), Color("8d877c"))
	_paint_rect(image, Rect2i(7, 12, 18, 5), Color("5c584f"))
	_paint_rect(image, Rect2i(14, 20, 4, 6), Color("3f6b3a"))


func _paint_street_lantern(image: Image) -> void:
	_paint_rect(image, Rect2i(14, 16, 4, 22), Color("2c2a28"))
	_paint_rect(image, Rect2i(10, 34, 12, 4), Color("3a3632"))
	_paint_rect(image, Rect2i(9, 6, 14, 12), Color("f0c36a"))
	_paint_rect(image, Rect2i(12, 8, 8, 8), Color("fff1b0"))
	_paint_rect(image, Rect2i(8, 4, 16, 3), Color("4a4038"))


func _note_waypoint_visit() -> void:
	if player == null or in_fight or zone_changing:
		return
	if _waypoint_record().is_empty():
		return
	if player.position.distance_to(_waypoint_point()) <= WAYPOINT_REACH:
		Game.mark_waypoint_visited(Game.zone_id)


func _on_waypoint_activated(zone_id: String) -> void:
	if not Game.has_visited_waypoint(zone_id):
		return
	_teleport_to_waypoint(zone_id)


func _teleport_to_waypoint(zone_id: String) -> void:
	var point := _waypoint_point(zone_id)
	click_walking = false
	_close_zone_map()
	if zone_id == Game.zone_id:
		if player != null:
			player.position = point
		Game.zone_position = point
		write_save()
		return
	if not Game.zones_data.has(zone_id):
		return
	zone_changing = true
	Game.zone_id = zone_id
	Game.zone_position = point
	if Game.class_id != "":
		Game.save_game(point, false, state)
	get_tree().change_scene_to_file("res://scenes/zone.tscn")


func _zone_spawn() -> Vector2:
	var spawn: Variant = zone_record.get("spawn", {})
	if spawn is Dictionary:
		return Vector2(float(spawn.get("x", 220.0)), float(spawn.get("y", 560.0)))
	return Vector2(220, 560)


func _respawn_after_death() -> void:
	click_walking = false
	Game.bind_class_hp()
	Game.bind_class_mp()
	Game.note_hp(Game.hp_max, Game.hp_max)
	if player != null:
		player.position = _zone_spawn()
		player.modulate = Color(1, 1, 1)
	Game.zone_position = _zone_spawn()


func _show_result(text: String) -> void:
	banner_token += 1
	var token := banner_token
	banner.text = text
	banner.visible = true
	var timer := get_tree().create_timer(2.4)
	timer.timeout.connect(func() -> void:
		if token != banner_token or not is_instance_valid(banner):
			return
		banner.visible = false
		banner.text = ""
	)


func _dismiss_banner() -> void:
	banner_token += 1
	if banner != null:
		banner.visible = false
		banner.text = ""


func _remove_dead_rat() -> void:
	if not is_instance_valid(foe):
		return
	if str(foe.get_meta("enemy_id", "")) != "ash_rat":
		return
	var rat_id := str(foe.name)
	if not Game.defeated_foes.has(rat_id):
		Game.defeated_foes.append(rat_id)
	field_foes.erase(foe)
	actors.erase(rat_id)
	foe.queue_free()
	write_save()


func _build_zone_map(root: Control) -> void:
	zone_map = ZoneMapScript.new()
	zone_map.name = "ZoneMap"
	zone_map.visible = false
	zone_map.waypoint_activated.connect(_on_waypoint_activated)
	root.add_child(zone_map)
	_bind_zone_map()


func _bind_zone_map() -> void:
	if zone_map == null:
		return
	var title := Game.zone_display_name()
	if title == "":
		title = Game.zone_id
	zone_map.set_zone(map_texture, map_size, map_cols, map_rows, title)
	zone_map.set_world(_world_map_entries(), Game.zone_id)
	zone_map.set_waypoints(_waypoint_marks())


func _world_map_entries() -> Array:
	var entries: Array = []
	Game._load_zone_data()
	for zone_key in Game.zones_data.keys():
		var zone_id := str(zone_key)
		var path := Game.zone_plate_path(zone_id)
		var texture: Texture2D = _tex_path(path) if path != "" else null
		var record := Game.zone_record(zone_id)
		entries.append({
			"id": zone_id,
			"name": Game.zone_display_name(zone_id),
			"texture": texture,
			"cols": Game.zone_tile_cols(zone_id),
			"rows": Game.zone_tile_rows(zone_id),
			"exits": record.get("exits", {}),
		})
	return entries


func _toggle_zone_map() -> void:
	if zone_map != null and zone_map.visible:
		_close_zone_map()
	else:
		_open_zone_map()


func _open_zone_map() -> void:
	if zone_map == null:
		return
	if profile_panel != null and profile_panel.visible:
		_close_profile()
	_bind_zone_map()
	zone_map.show_zone_map()
	if player != null:
		zone_map.set_player_pos(player.position)
	zone_map.visible = true


func _open_global_map() -> void:
	if zone_map == null:
		return
	if profile_panel != null and profile_panel.visible:
		_close_profile()
	_bind_zone_map()
	zone_map.show_global_map()
	if player != null:
		zone_map.set_player_pos(player.position)
	zone_map.visible = true


func _close_zone_map() -> void:
	if zone_map != null:
		zone_map.visible = false


func _refresh_zone_map() -> void:
	if zone_map == null or not zone_map.visible or player == null:
		return
	zone_map.set_player_pos(player.position)


func _toggle_profile() -> void:
	if profile_panel.visible:
		_exit_profile()
	else:
		profile_from_menu = false
		_open_profile()


func _toggle_profile_hotkey() -> void:
	if profile_panel != null and profile_panel.visible:
		_hide_profile()
	else:
		profile_from_menu = false
		_open_profile()


func _open_profile() -> void:
	_fill_profile()
	_apply_xp_bar()
	profile_panel.visible = true
	profile_panel.move_to_front()
	profile_panel.set_meta("shown_xp", Game.xp)
	profile_panel.set_meta("shown_level", Game.level)


func _hide_profile() -> void:
	var restore_menu := profile_from_menu
	if profile_panel != null:
		profile_panel.visible = false
	profile_from_menu = false
	if restore_menu and pause_panel != null:
		pause_panel.visible = true
		_pause_show_main()


func _close_profile() -> void:
	_hide_profile()


func _exit_profile() -> void:
	var close_menu := profile_from_menu
	profile_from_menu = false
	_hide_profile()
	if close_menu:
		_close_pause_menu()


func _return_profile_to_menu() -> void:
	_hide_profile()
	if pause_panel != null:
		pause_panel.visible = true
		_pause_show_main()


func _pause_menu_holds_input() -> bool:
	return (pause_panel != null and pause_panel.visible) or profile_from_menu


func _pause_open_profile() -> void:
	profile_from_menu = true
	if pause_panel != null:
		pause_panel.visible = false
	_open_profile()


func _build_pause_menu(root: Control) -> void:
	pause_panel = PanelContainer.new()
	pause_panel.name = "PauseMenu"
	pause_panel.position = Vector2(330, 120)
	pause_panel.size = Vector2(490, 510)
	pause_panel.visible = false
	root.add_child(pause_panel)

	pause_page_main = _pause_page_shell()
	pause_panel.add_child(pause_page_main)
	_pause_add_heading(pause_page_main, "Paused")
	_pause_add_menu_button(pause_page_main, "Settings", _pause_open_settings)
	_pause_add_menu_button(pause_page_main, "Graphics options", _pause_open_graphics)
	_pause_add_menu_button(pause_page_main, "Interface options", _pause_open_interface)
	_pause_add_menu_button(pause_page_main, "Sound options", _pause_open_sound)
	_pause_add_menu_button(pause_page_main, "Profile", _pause_open_profile)
	_pause_add_menu_button(pause_page_main, SAVE_EXIT_TITLE_LABEL, _save_and_exit_to_title)
	_pause_add_menu_button(pause_page_main, "Resume", _close_pause_menu)

	pause_page_settings = _pause_page_shell()
	pause_panel.add_child(pause_page_settings)
	pause_page_settings.visible = false
	_pause_add_heading(pause_page_settings, "Settings")
	var settings_note := Label.new()
	settings_note.text = "Sound, graphics, and interface each have their own pause menu entries."
	settings_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	settings_note.custom_minimum_size = Vector2(440, 80)
	pause_page_settings.add_child(settings_note)
	_pause_add_menu_button(pause_page_settings, "Sound options", _pause_open_sound)
	_pause_add_menu_button(pause_page_settings, "Graphics options", _pause_open_graphics)
	_pause_add_menu_button(pause_page_settings, "Interface options", _pause_open_interface)
	_pause_add_menu_button(pause_page_settings, "Back", _pause_show_main)

	pause_page_graphics = _pause_page_shell()
	pause_panel.add_child(pause_page_graphics)
	pause_page_graphics.visible = false
	_pause_add_heading(pause_page_graphics, "Graphics options")
	var graphics_note := Label.new()
	graphics_note.text = "No extra graphics options in this prototype yet."
	graphics_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	graphics_note.custom_minimum_size = Vector2(440, 60)
	pause_page_graphics.add_child(graphics_note)
	_pause_add_menu_button(pause_page_graphics, "Back", _pause_show_main)

	pause_page_interface = _pause_page_shell()
	pause_panel.add_child(pause_page_interface)
	pause_page_interface.visible = false
	_pause_add_heading(pause_page_interface, "Interface options")
	map_health_bars_button = Button.new()
	map_health_bars_button.pressed.connect(_toggle_map_health_bars)
	pause_page_interface.add_child(map_health_bars_button)
	_refresh_map_health_bars_button()
	stat_card_name_class_button = Button.new()
	stat_card_name_class_button.name = "ShowNameAndClass"
	stat_card_name_class_button.pressed.connect(_toggle_stat_card_name_class)
	pause_page_interface.add_child(stat_card_name_class_button)
	_refresh_stat_card_name_class_button()
	_pause_add_menu_button(pause_page_interface, "Back", _pause_show_main)

	pause_page_sound = _pause_page_shell()
	pause_panel.add_child(pause_page_sound)
	pause_page_sound.visible = false
	_pause_add_heading(pause_page_sound, "Sound options")
	var volume_caption := Label.new()
	volume_caption.text = "Music volume (title, wasteland, battle)"
	volume_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pause_page_sound.add_child(volume_caption)
	music_volume_slider = HSlider.new()
	music_volume_slider.min_value = 0.0
	music_volume_slider.max_value = 100.0
	music_volume_slider.step = 1.0
	music_volume_slider.tick_count = 0
	music_volume_slider.value = float(Game.get_music_volume())
	music_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	music_volume_slider.value_changed.connect(_on_music_volume_changed)
	pause_page_sound.add_child(music_volume_slider)
	music_mute_button = Button.new()
	music_mute_button.text = "Mute"
	music_mute_button.pressed.connect(_on_music_mute_pressed)
	pause_page_sound.add_child(music_mute_button)
	_refresh_music_mute_button()
	_pause_add_menu_button(pause_page_sound, "Back", _pause_show_main)

func _pause_page_shell() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	return box


func _pause_add_heading(box: VBoxContainer, text: String) -> void:
	var heading := Label.new()
	heading.text = text
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 28)
	heading.add_theme_color_override("font_color", Color("f0c36a"))
	box.add_child(heading)


func _pause_add_menu_button(box: VBoxContainer, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	box.add_child(button)


func _pause_show_page(page: VBoxContainer, subpage: String) -> void:
	for node in [pause_page_main, pause_page_settings, pause_page_graphics, pause_page_interface, pause_page_sound]:
		if node != null:
			node.visible = node == page
	pause_subpage = subpage


func _pause_show_main() -> void:
	_pause_show_page(pause_page_main, "main")


func _open_pause_menu() -> void:
	if profile_panel != null and profile_panel.visible:
		_close_profile()
	_pause_show_main()
	pause_panel.visible = true


func _close_pause_menu() -> void:
	if pause_panel != null:
		pause_panel.visible = false
	pause_subpage = "main"
	_pause_show_main()


func _pause_handle_escape() -> void:
	if pause_subpage == "main":
		_close_pause_menu()
	else:
		_pause_show_main()


func _pause_open_settings() -> void:
	_pause_show_page(pause_page_settings, "settings")


func _pause_open_graphics() -> void:
	_pause_show_page(pause_page_graphics, "graphics")


func _pause_open_interface() -> void:
	_refresh_map_health_bars_button()
	_refresh_stat_card_name_class_button()
	_pause_show_page(pause_page_interface, "interface")


func _refresh_map_health_bars_button() -> void:
	if map_health_bars_button == null:
		return
	map_health_bars_button.text = "Map health bars: On" if Game.get_field_health_bars() else "Map health bars: Off"


func _toggle_map_health_bars() -> void:
	Game.set_field_health_bars(not Game.get_field_health_bars())
	_refresh_map_health_bars_button()


func _refresh_stat_card_name_class_button() -> void:
	if stat_card_name_class_button == null:
		return
	stat_card_name_class_button.text = "Show name and class: On" if Game.get_stat_card_name_class() else "Show name and class: Off"


func _toggle_stat_card_name_class() -> void:
	Game.set_stat_card_name_class(not Game.get_stat_card_name_class())
	_refresh_stat_card_name_class_button()
	_refresh_stat_card()


func _pause_open_sound() -> void:
	if music_volume_slider != null:
		music_volume_slider.value = float(Game.get_music_volume())
	_refresh_music_mute_button()
	_pause_show_page(pause_page_sound, "sound")


func _on_music_volume_changed(value: float) -> void:
	Game.set_music_volume(int(value))
	_refresh_music_mute_button()


func _refresh_music_mute_button() -> void:
	if music_mute_button == null:
		return
	music_mute_button.text = "Unmute" if Game.get_music_volume() <= 0 else "Mute"


func _on_music_mute_pressed() -> void:
	if Game.get_music_volume() <= 0:
		var restore := _music_volume_before_mute
		if restore <= 0:
			restore = 100
		Game.set_music_volume(restore)
		if music_volume_slider != null:
			music_volume_slider.value = float(restore)
	else:
		_music_volume_before_mute = Game.get_music_volume()
		Game.mute_music()
		if music_volume_slider != null:
			music_volume_slider.value = 0.0
	_refresh_music_mute_button()


func _save_from_profile() -> void:
	var ok := write_save()
	_fill_profile("\n\nSaved." if ok else "\n\nSave failed.")


func _fill_profile(extra: String = "") -> void:
	if profile_name != null:
		profile_name.text = Game.hero_name
	profile_label.text = _profile_text() + extra


func _profile_text() -> String:
	Game.bind_class_hp()
	var cls: Dictionary = Game.class_def()
	var hp_now := Game.hp
	var mp_now := Game.mp
	var mp_max := Game.mp_max
	Game.bind_class_mp()
	if in_fight and state.has("combatants") and state["combatants"].has("hero"):
		var hero: Dictionary = state["combatants"]["hero"]
		hp_now = int(hero["hp"])
		mp_now = int(hero["mp"])
		mp_max = int(hero.get("mp_max", mp_max))
	return "%s\n\nLevel  %d\nXP  %d / %d\nHP  %d/%d\nMP  %d/%d\nGauge speed  %d\nWalk speed  %d" % [
		str(cls["name"]),
		Game.level,
		Game.xp,
		Game.xp_to_next_level(),
		hp_now,
		Game.hp_max,
		mp_now,
		mp_max,
		int(cls["speed"]),
		int(cls["map_speed"]),
	]


func _apply_xp_bar() -> void:
	if profile_xp_bar == null:
		return
	var need := maxi(Game.xp_to_next_level(), 1)
	profile_xp_bar.max_value = need
	profile_xp_bar.value = mini(Game.xp, need)


func _refresh_profile_xp_if_open() -> void:
	if profile_panel == null or not profile_panel.visible:
		return
	if int(profile_panel.get_meta("shown_xp", -1)) == Game.xp and int(profile_panel.get_meta("shown_level", -1)) == Game.level:
		return
	_fill_profile()
	_apply_xp_bar()
	profile_panel.set_meta("shown_xp", Game.xp)
	profile_panel.set_meta("shown_level", Game.level)


## Level-1 on-level fights grant 3 XP. The amount scales with (level + 5) squared.
## An enemy with no level counts as the character's level.
func _victory_xp() -> int:
	var fight_level := Game.level
	if state.has("combatants") and state["combatants"].has("scavenger"):
		var enemy_id := str(state["combatants"]["scavenger"].get("enemy_id", ""))
		var enemies: Dictionary = Game.rules_data.get("enemies", {})
		if enemies.has(enemy_id) and (enemies[enemy_id] as Dictionary).has("level"):
			fight_level = int((enemies[enemy_id] as Dictionary)["level"])
	return Game.xp_for_on_level_fight(fight_level)


func _carry_inventory() -> Array:
	if state.is_empty() or not state["combatants"].has("hero"):
		return Game.inventory
	return (state["combatants"]["hero"]["inventory"] as Array).duplicate()


func _spawn_image(id: String, sprite_id: String) -> void:
	var spot := player.position + Vector2(70 + actors.size() * 36, 20)
	var node := _make_actor(id, sprite_id, spot, "Image")
	node.get_node("Body").modulate = Color(0.62, 0.82, 1.0, 0.9)
	node.get_node("Name").text = "Image"


func _facing_row(dir: Vector2) -> int:
	if dir.length_squared() < 0.0001:
		return 0
	# 0 is east. Sectors are centered on the eight directions the zone allows.
	var shifted := fposmod(dir.angle() + PI / 8.0, TAU)
	var sector := mini(7, int(shifted / (TAU / 8.0)))
	return FACING_ROWS[sector]


# Click walking still heads for the exact point. Facing uses the eight-way
# direction of that point, snapped onto a straight axis when the click is
# mostly up, down, left, or right. A level click is rarely exactly level with
# the feet, and the old facing treated any upward remainder as walking up.
func _click_facing(to_goal: Vector2) -> Vector2:
	match _facing_row(to_goal):
		0:
			return Vector2(0, 1)
		1:
			return Vector2(1, 1)
		2:
			return Vector2(1, 0)
		3:
			return Vector2(1, -1)
		4:
			return Vector2(0, -1)
		5:
			return Vector2(-1, -1)
		6:
			return Vector2(-1, 0)
		7:
			return Vector2(-1, 1)
		_:
			return to_goal


func _pose_active(body: Sprite2D) -> bool:
	return body.has_meta("pose_until") and Time.get_ticks_msec() < int(body.get_meta("pose_until"))


func _step_walk(body: Sprite2D, delta: float, dir: Vector2 = Vector2.ZERO) -> void:
	if body.vframes >= WALK_ROWS and body.hframes >= WALK_COLUMNS:
		var row := _facing_row(dir)
		body.set_meta("facing", row)
		body.flip_h = false
		if _pose_active(body):
			return
		walk_clock += delta
		var sequence: Array[int] = [1, 0, 2, 0]
		body.frame_coords = Vector2i(sequence[int(walk_clock * 8.0) % sequence.size()], row)
		return
	if body.hframes <= 1:
		return
	walk_clock += delta
	var legacy: Array[int] = [1, 0, 2, 0]
	body.frame = legacy[int(walk_clock * 8.0) % legacy.size()]


func _tick_poses() -> void:
	var now := Time.get_ticks_msec()
	for id in actors.keys():
		var node: Node2D = actors[id]
		if node == null or not is_instance_valid(node):
			continue
		var body: Sprite2D = node.get_node_or_null("Body")
		if body == null or body.hframes < WALK_COLUMNS or body.vframes < WALK_ROWS:
			continue
		if _pose_active(body):
			body.frame_coords = Vector2i(3, int(body.get_meta("facing", 0)))
		elif body.has_meta("pose_until"):
			body.remove_meta("pose_until")
			body.frame_coords = Vector2i(0, int(body.get_meta("facing", 0)))


func _set_body(id: String, sprite_id: String) -> void:
	var node := _combat_node(id)
	if node == null:
		return
	var body: Sprite2D = node.get_node("Body")
	_apply_sprite(body, sprite_id)
	body.modulate = Color(0.62, 0.82, 1.0, 0.9) if id.begins_with("image_") else Color(1, 1, 1)
	if id == "hero" and in_fight:
		_show_battle_idle()


func _battle_idle_faces_right() -> bool:
	if player == null or foe == null or not is_instance_valid(foe):
		return true
	return foe.position.x >= player.position.x


func _show_battle_idle() -> void:
	if player == null or Game.class_id == "":
		return
	var body: Sprite2D = player.get_node("Body")
	var sprite_id := str(Game.class_def()["sprite"])
	var tex := _tex_path("res://art/sprites/battle_idle/%s.png" % sprite_id)
	if tex == null:
		return
	body.texture = tex
	body.hframes = BATTLE_IDLE_FRAMES * 2
	body.vframes = 1
	body.flip_h = false
	body.offset = Vector2.ZERO
	body.set_meta("sprite_id", sprite_id)
	body.set_meta("showing_back", false)
	body.set_meta("rear_row", -1)
	body.set_meta("side_row", -1)
	body.set_meta("diag_row", -1)
	body.set_meta("battle_idle", true)
	var faces_right := _battle_idle_faces_right()
	body.set_meta("battle_face_right", faces_right)
	battle_idle_clock = 0.0
	body.frame = BATTLE_IDLE_FRAMES if faces_right else 0
	var size := _frame_size(body)
	body.position = Vector2(-size.x * body.scale.x * 0.5, -size.y * body.scale.y)
	var label: Label = player.get_node_or_null("Name")
	if label != null:
		label.position = Vector2(-60, -size.y - 28)


func _tick_battle_idle(delta: float) -> void:
	if player == null:
		return
	var body: Sprite2D = player.get_node_or_null("Body")
	if body == null or not bool(body.get_meta("battle_idle", false)):
		return
	var faces_right := _battle_idle_faces_right()
	if bool(body.get_meta("battle_face_right", true)) != faces_right:
		body.set_meta("battle_face_right", faces_right)
		battle_idle_clock = 0.0
	battle_idle_clock += delta
	var base := BATTLE_IDLE_FRAMES if faces_right else 0
	body.frame = base + (int(battle_idle_clock * BATTLE_IDLE_FPS) % BATTLE_IDLE_FRAMES)


func _actor_point(id: String) -> Vector2:
	var node := _combat_node(id)
	if node != null:
		return node.position + Vector2(0, -48)
	return player.position


func _fx_texture(sheet: String) -> Texture2D:
	return _tex_path("res://art/sprites/fx/%s.png" % sheet)


func _set_fx_frame(value: float, sprite: Sprite2D) -> void:
	if is_instance_valid(sprite):
		sprite.frame = mini(sprite.hframes - 1, int(value))


func _spawn_fx(sheet: String, pos: Vector2, life: float = 0.42) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = _fx_texture(sheet)
	sprite.hframes = 4
	sprite.frame = 0
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.position = pos
	sprite.z_index = 20
	if sheet == "glower":
		sprite.scale = Vector2(2, 2)
	add_child(sprite)
	var tween := create_tween()
	tween.tween_method(_set_fx_frame.bind(sprite), 0.0, 3.99, life)
	tween.tween_callback(sprite.queue_free)
	return sprite


func _bolt(sheet: String, start: Vector2, end: Vector2) -> void:
	var sprite := _spawn_fx(sheet, start, 0.4)
	var tween := create_tween()
	tween.tween_property(sprite, "position", end, 0.22)


func _flash(id: String, color: Color) -> void:
	var node := _combat_node(id)
	if node == null:
		return
	var body: Sprite2D = node.get_node_or_null("Body")
	if body == null:
		return
	var base := body.modulate
	var tween := create_tween()
	tween.tween_property(body, "modulate", color, 0.06)
	tween.tween_property(body, "modulate", base, 0.18)


func _face_stand(id: String, toward: Vector2) -> void:
	var node := _combat_node(id)
	if node == null:
		return
	var body: Sprite2D = node.get_node("Body")
	if body.vframes < WALK_ROWS:
		return
	var row := _facing_row(toward - node.position)
	body.set_meta("facing", row)
	body.frame_coords = Vector2i(0, row)


func _strike_pose(id: String, toward: Vector2) -> void:
	var node := _combat_node(id)
	if node == null:
		return
	var body: Sprite2D = node.get_node("Body")
	var dest := toward
	if body.vframes >= WALK_ROWS:
		var row := _facing_row(dest - node.position)
		body.set_meta("facing", row)
		body.set_meta("pose_until", Time.get_ticks_msec() + 380)
		body.frame_coords = Vector2i(3, row)
	var step: Vector2 = dest - node.position
	if step.length_squared() < 1.0:
		step = Vector2.RIGHT
	var tween := create_tween()
	tween.tween_property(body, "offset", step.normalized() * 14.0, 0.08)
	tween.tween_property(body, "offset", Vector2.ZERO, 0.16)


func _spell_of(event: Dictionary) -> String:
	var label := str(event.get("label", ""))
	if label == "Bomb":
		return "bomb"
	var ability := str(event.get("ability", ""))
	if ability != "":
		return ability
	match label:
		"Fire":
			return "fire"
		"Wildfire":
			return "wildfire"
		"Cinder":
			return "cinder"
		"Cat":
			return "cat"
		"Knife":
			return "knife"
		"Spark":
			return "spark"
		"Wisp":
			return "wisp"
		"Conflagration":
			return "conflagration"
		"Burn":
			return "kindle"
		"Bomb":
			return "bomb"
		"Strike":
			return "strike"
		"Mug":
			return "mug"
		"Ash Wave":
			return "ash_wave"
	if label.ends_with("nips"):
		return "nip"
	return ""


func _caster_of(spell: String) -> String:
	if PARTY_CASTS.has(spell):
		return "hero"
	return "scavenger"


func _present(event: Dictionary) -> void:
	var kind := str(event.get("type", ""))
	if kind == "" or kind == "log" or kind == "ready":
		return
	var spell := _spell_of(event)
	var target := str(event.get("id", ""))
	if kind == "damage" or kind == "form_damage":
		_present_hit(spell, target, str(event.get("element", "")))
	elif kind == "charge":
		_ensure_charge()
		_flash("hero", Color(1.0, 0.72, 0.35))
		_spawn_fx("conflagration", _actor_point("hero"))
	elif kind == "burn":
		_cast_on("kindle", "hero", target)
	elif kind == "hex":
		var which := "ash_hex" if spell == "ash_hex" else "hex"
		var sprite := _cast_on(which, _caster_of(which), target)
		var hex_kind := str(event.get("kind", ""))
		if which == "hex" and sprite != null:
			if hex_kind == "slow":
				sprite.modulate = Color(0.62, 0.8, 1.0)
			elif hex_kind == "blind":
				sprite.modulate = Color(0.78, 0.78, 0.7)
	elif kind == "dispel":
		_cast_on("dispel", "hero", target)
	elif kind == "form":
		_flash("hero", Color(0.78, 0.62, 1.0))
		_spawn_fx("polymorph", _actor_point(target))
	elif kind == "glower":
		var eyes := _cast_on("glower", "hero", target)
		if eyes != null:
			eyes.position += Vector2(0, -34)
	elif kind == "unhex":
		_cast_on("unhex", "hero", target)
	elif kind == "image":
		_afterimages(target if target != "" else "hero")
		_flash(target if target != "" else "hero", Color(0.7, 0.88, 1.0))
		_spawn_fx("image", _actor_point(target if target != "" else "hero"))
	elif kind == "spawn":
		var which := "echo" if spell == "echo" else "double"
		_spawn_fx(which, _actor_point(str(event.get("owner", "hero"))))
		_fade_in(target)
	elif kind == "redirect":
		_bolt("redirect", _actor_point(target), _actor_point(str(event.get("owner", "hero"))))
		_flash(str(event.get("owner", "hero")), Color(0.7, 0.9, 1.0))
	elif kind == "fizzle":
		_drop_charge()
		_spawn_fx("fizzle", _actor_point(target if target != "" else "hero"))
	elif kind == "miss":
		_spawn_fx("fizzle", _actor_point(target))


func _present_hit(spell: String, target: String, element: String) -> void:
	var caster := _caster_of(spell)
	if spell == "cinder":
		_fire_mage_cinder(target)
	elif spell == "cat":
		_witch_cat(target)
	elif spell == "wisp":
		_voidling_spikes(target)
	elif spell == "spark":
		_sorceress_basic(target)
	elif spell == "knife":
		_thief_dagger(target)
	elif spell == "fire" or spell == "wildfire" or spell == "bomb":
		_flash(caster, Color(1.0, 0.78, 0.4))
		_face_stand(caster, _actor_point(target))
		_bolt(spell, _actor_point(caster) + Vector2(8, -10), _actor_point(target))
	elif spell == "conflagration":
		_spawn_fx("conflagration", _actor_point(target), 0.55)
	elif spell == "kindle":
		_spawn_fx("kindle", _actor_point(target) + Vector2(12, 6), 0.32)
	elif spell == "strike" or spell == "mug" or spell == "nip" or spell == "ash_wave" or spell == "bite" or spell == "clone":
		if spell == "clone":
			_afterimages(caster)
		_strike_pose(caster, _actor_point(target))
		var slash := _spawn_fx("slash", _actor_point(caster), 0.34)
		if spell == "ash_wave":
			slash.scale = Vector2(1.6, 1.2)
		var tween := create_tween()
		tween.tween_property(slash, "position", _actor_point(target), 0.16)
	elif element == "fire":
		_bolt("fire", _actor_point(caster), _actor_point(target))


func _hero_model_point() -> Vector2:
	return _actor_point("hero")


func _launch_from_hero(clip: String, sheet: String, target: String, life: float = 0.36) -> Sprite2D:
	var start := _hero_model_point()
	var dest := _actor_point(target if target != "" else "scavenger")
	last_basic_clip = clip
	last_basic_sheet = sheet
	last_basic_origin = start
	last_basic_dest = dest
	var sprite := _spawn_fx(sheet, start, life)
	sprite.scale = Vector2(2, 2)
	sprite.set_meta("basic_clip", clip)
	last_basic_fx = sprite
	var tween := create_tween()
	tween.tween_property(sprite, "position", dest, life * 0.72)
	return sprite


func _fire_mage_cinder(target: String) -> void:
	_flash("hero", Color(1.0, 0.78, 0.4))
	var snap := _spawn_fx("snap", _hero_model_point(), 0.18)
	snap.scale = Vector2(2, 2)
	_launch_from_hero("cinder", "cinder", target, 0.4)


func _witch_cat(target: String) -> void:
	_flash("hero", Color(0.92, 0.7, 0.4))
	_launch_from_hero("cat", "cat", target, 0.46)


func _voidling_spikes(target: String) -> void:
	_flash("hero", Color(0.72, 0.48, 1.0))
	var spikes := _launch_from_hero("spikes", "spikes", target, 0.4)
	spikes.scale = Vector2(1.4, 2.0)
	var grow := create_tween()
	grow.tween_property(spikes, "scale", Vector2(2.6, 2.0), 0.22)


func _sorceress_basic(target: String) -> void:
	var choice := SORCERESS_BASICS[randi() % SORCERESS_BASICS.size()]
	sorceress_choices.append(choice)
	_flash("hero", Color(0.7, 0.82, 1.0))
	_launch_from_hero("spark", choice, target, 0.42)


func _thief_dagger(target: String) -> void:
	thief_home = player.position
	thief_returned = false
	var enemy := _combat_node(target if target != "" else "scavenger")
	var enemy_pos := enemy.position if enemy != null else foe.position
	var stand_off := -34.0 if enemy_pos.x >= player.position.x else 34.0
	player.position = Vector2(enemy_pos.x + stand_off, enemy_pos.y)
	_flash("hero", Color(0.86, 0.86, 0.9))
	_launch_from_hero("knife", "dagger", target, 0.22)
	var back := create_tween()
	back.tween_interval(0.24)
	back.tween_callback(func() -> void:
		if player != null and is_instance_valid(player):
			player.position = thief_home
		thief_returned = true
	)


func _cast_on(spell: String, caster: String, target: String) -> Sprite2D:
	_flash(caster, Color(0.85, 0.75, 1.0))
	_face_stand(caster, _actor_point(target))
	return _spawn_fx(spell, _actor_point(target))


func _afterimages(id: String) -> void:
	var node := _combat_node(id)
	if node == null:
		return
	var body: Sprite2D = node.get_node("Body")
	for i in 3:
		var ghost := Sprite2D.new()
		ghost.texture = body.texture
		ghost.hframes = body.hframes
		ghost.vframes = body.vframes
		ghost.frame = body.frame
		ghost.centered = false
		ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ghost.modulate = Color(0.65, 0.86, 1.0, 0.5)
		ghost.z_index = 6
		ghost.position = node.position + body.position + Vector2(-18.0 + float(i) * 14.0, 0)
		add_child(ghost)
		var tween := create_tween()
		tween.tween_property(ghost, "modulate:a", 0.0, 0.42)
		tween.parallel().tween_property(ghost, "position:x", ghost.position.x + float(i - 1) * 10.0, 0.42)
		tween.tween_callback(ghost.queue_free)


func _fade_in(id: String) -> void:
	var node := _combat_node(id)
	if node == null:
		return
	var color: Color = node.modulate
	color.a = 0.0
	node.modulate = color
	var tween := create_tween()
	tween.tween_property(node, "modulate:a", 0.9, 0.28)


func _ensure_charge() -> void:
	if not actors.has("hero"):
		return
	var node: Node2D = actors["hero"]
	if node.get_node_or_null("Charge") != null:
		return
	var root := Node2D.new()
	root.name = "Charge"
	root.position = Vector2(0, -56)
	node.add_child(root)
	for i in 4:
		var mote := Sprite2D.new()
		mote.texture = _fx_texture("ember")
		mote.hframes = 4
		mote.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mote.position = Vector2(22, 0).rotated(float(i) * TAU / 4.0)
		root.add_child(mote)


func _drop_charge() -> void:
	if not actors.has("hero"):
		return
	var root: Node = actors["hero"].get_node_or_null("Charge")
	if root != null:
		root.queue_free()


func _tick_status() -> void:
	_tick_charge()
	_tick_kindle()


func _tick_charge() -> void:
	if not actors.has("hero") or not is_instance_valid(actors["hero"]):
		return
	var pending := false
	if in_fight and state.has("combatants") and state["combatants"].has("hero"):
		pending = state["combatants"]["hero"].get("pending") is Dictionary
	var root: Node = actors["hero"].get_node_or_null("Charge")
	if root != null and not pending:
		root.queue_free()
		return
	if pending and root == null:
		_ensure_charge()
		root = actors["hero"].get_node_or_null("Charge")
	if root != null:
		root.rotation = float(Time.get_ticks_msec()) / 260.0
		for child in root.get_children():
			if child is Sprite2D:
				(child as Sprite2D).frame = int(Time.get_ticks_msec() / 90) % 4


func _tick_kindle() -> void:
	if not in_fight:
		return
	for id in actors.keys():
		var node: Node2D = actors[id]
		if node == null or not is_instance_valid(node):
			continue
		var burning := false
		if state.has("combatants") and state["combatants"].has(id):
			burning = state["combatants"][id].get("burn") is Dictionary
		var ember := node.get_node_or_null("Kindle")
		if burning and ember == null:
			var mote := Sprite2D.new()
			mote.name = "Kindle"
			mote.texture = _fx_texture("kindle")
			mote.hframes = 4
			mote.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			mote.position = Vector2(16, -36)
			mote.z_index = 4
			node.add_child(mote)
		elif burning and ember is Sprite2D:
			(ember as Sprite2D).frame = int(Time.get_ticks_msec() / 90) % 4
		elif not burning and ember != null:
			ember.queue_free()


func _refresh_log() -> void:
	if state.is_empty():
		return
	var lines: Array = state["log"]
	var tail: Array = lines.slice(maxi(0, lines.size() - 5), lines.size())
	var text := ""
	for line in tail:
		text += str(line) + "\n"
	log_label.text = text


func _refresh_gauges() -> void:
	if not in_fight:
		return
	for child in gauge_box.get_children():
		child.queue_free()
	for id in state["combatants"].keys():
		var actor: Dictionary = state["combatants"][id]
		if not bool(actor["alive"]) and not bool(actor["is_decoy"]):
			continue
		if not bool(actor["alive"]):
			continue
		var line := Label.new()
		line.text = rules.fight_status_line(actor)
		if id == "hero":
			preload("res://scripts/ui_theme.gd").apply_name_font(line)
		gauge_box.add_child(line)
		var bar := ProgressBar.new()
		bar.max_value = 100
		bar.value = float(actor["gauge"])
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(280, 14)
		gauge_box.add_child(bar)


func _prepare_battle_music() -> void:
	battle_music = AudioStreamPlayer.new()
	battle_music.name = "BattleTheme"
	add_child(battle_music)
	Game.wire_music_player(battle_music)
	if not FileAccess.file_exists(BATTLE_THEME):
		push_error("Battle theme is missing at %s" % BATTLE_THEME)
		return
	var bytes := FileAccess.get_file_as_bytes(BATTLE_THEME)
	var stream := AudioStreamOggVorbis.load_from_buffer(bytes)
	if stream == null:
		push_error("Could not read the battle theme")
		return
	stream.loop = true
	battle_music.stream = stream
	battle_music.volume_linear = 0.0


func _fade_battle_in() -> void:
	if battle_music == null or battle_music.stream == null:
		return
	battle_token += 1
	if battle_fade != null:
		battle_fade.kill()
	if not battle_music.playing:
		battle_music.volume_linear = 0.0
		battle_music.play()
	battle_fade = create_tween()
	battle_fade.set_trans(Tween.TRANS_SINE)
	battle_fade.set_ease(Tween.EASE_IN_OUT)
	battle_fade.tween_property(battle_music, "volume_linear", 1.0, BATTLE_FADE_SEC)


func _fade_battle_out() -> void:
	if battle_music == null or battle_music.stream == null or not battle_music.playing:
		return
	battle_token += 1
	var token := battle_token
	if battle_fade != null:
		battle_fade.kill()
	battle_fade = create_tween()
	battle_fade.set_trans(Tween.TRANS_SINE)
	battle_fade.set_ease(Tween.EASE_IN_OUT)
	battle_fade.tween_property(battle_music, "volume_linear", 0.0, BATTLE_FADE_SEC)
	battle_fade.tween_callback(func() -> void:
		if token == battle_token and battle_music != null:
			battle_music.stop()
	)


func _field_theme_path() -> String:
	var path := Game.zone_music_path()
	if path == "":
		return FIELD_THEME
	return path


func _prepare_field_music() -> void:
	field_music = AudioStreamPlayer.new()
	field_music.name = "FieldTheme"
	add_child(field_music)
	Game.wire_music_player(field_music)
	var theme_path := _field_theme_path()
	if not FileAccess.file_exists(theme_path):
		push_error("Field theme is missing at %s" % theme_path)
		return
	var bytes := FileAccess.get_file_as_bytes(theme_path)
	var stream := AudioStreamOggVorbis.load_from_buffer(bytes)
	if stream == null:
		push_error("Could not read the field theme")
		return
	stream.loop = true
	field_music.stream = stream
	field_music.volume_linear = 0.0


func _fade_field_in() -> void:
	if field_music == null or field_music.stream == null:
		return
	field_token += 1
	if field_fade != null:
		field_fade.kill()
	if not field_music.playing:
		field_music.volume_linear = 0.0
		field_music.play()
	field_fade = create_tween()
	field_fade.set_trans(Tween.TRANS_SINE)
	field_fade.set_ease(Tween.EASE_IN_OUT)
	field_fade.tween_property(field_music, "volume_linear", 1.0, BATTLE_FADE_SEC)


func _fade_field_out() -> void:
	if field_music == null or field_music.stream == null or not field_music.playing:
		return
	field_token += 1
	var token := field_token
	if field_fade != null:
		field_fade.kill()
	field_fade = create_tween()
	field_fade.set_trans(Tween.TRANS_SINE)
	field_fade.set_ease(Tween.EASE_IN_OUT)
	field_fade.tween_property(field_music, "volume_linear", 0.0, BATTLE_FADE_SEC)
	field_fade.tween_callback(func() -> void:
		if token == field_token and field_music != null:
			field_music.stop()
	)


func _paint_menu() -> void:
	if menu.is_empty():
		menu_box.clear()
		summary.text = "The gauge is filling."
		return
	menu_box.present(menu, menu_index)


func _anim_preview() -> void:
	preview_driving = true
	Game.shot_dir = "/tmp/aradell-anim"
	await get_tree().create_timer(0.3).timeout
	var dirs: Array[Vector2] = [
		Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(1, -1),
		Vector2(0, -1), Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1),
	]
	for class_id in WALK_SHEETS:
		Game.class_id = class_id
		_set_body("hero", str(Game.class_def()["sprite"]))
		var body: Sprite2D = player.get_node("Body")
		for dir in dirs:
			if not _apply_diag_rows(body, dir) and not _apply_rear_rows(body, dir):
				_apply_side_rows(body, dir)
			for _step in 4:
				player.position += dir.normalized() * 10.0
				_step_walk(body, 0.14, dir)
				await get_tree().process_frame
			await Game.shot("walk_%s_%d" % [class_id, _facing_row(dir)])
	player.position = foe.position + Vector2(-120, 0)
	var spells: Array[String] = [
		"fire", "wildfire", "conflagration", "kindle", "cinder", "hex", "ash_hex",
		"dispel", "polymorph", "glower", "unhex", "image", "double", "echo", "redirect",
	]
	for spell in spells:
		_face_stand("hero", foe.position)
		if spell == "fire" or spell == "wildfire" or spell == "cinder":
			_bolt(spell, _actor_point("hero"), _actor_point("scavenger"))
		elif spell == "image":
			_afterimages("hero")
			_spawn_fx("image", _actor_point("hero"))
		elif spell == "redirect":
			_bolt("redirect", _actor_point("scavenger"), _actor_point("hero"))
		else:
			var fx := _spawn_fx(spell, _actor_point("scavenger"))
			if spell == "glower":
				fx.position += Vector2(0, -34)
		await get_tree().create_timer(0.16).timeout
		await Game.shot("spell_%s" % spell)
		await get_tree().create_timer(0.3).timeout
	_strike_pose("hero", foe.position)
	var slash := _spawn_fx("slash", _actor_point("hero"), 0.4)
	var swing := create_tween()
	swing.tween_property(slash, "position", _actor_point("scavenger"), 0.16)
	await get_tree().create_timer(0.12).timeout
	await Game.shot("attack")
	Game.class_id = "fire_mage"
	_set_body("hero", "fire_mage")
	start_fight()
	state["waiting_on"] = "hero"
	state["combatants"]["hero"]["ready"] = true
	state["combatants"]["hero"]["gauge"] = 100.0
	var result: Dictionary = rules.act(state, "hero", "cinder", ["scavenger"], {})
	_play(result.get("events", []))
	await get_tree().create_timer(0.14).timeout
	await Game.shot("cinder_cast")
	get_tree().quit()


var preview_driving := false


func _demo() -> void:
	await get_tree().create_timer(0.4).timeout
	await Game.shot("zone")
	for _i in 50:
		player.position.x += 14
		await get_tree().process_frame
	await Game.shot("scrolled")
	player.position = foe.position + Vector2(-100, 0)
	await get_tree().process_frame
	start_fight()
	var deadline := Time.get_ticks_msec() + 8000
	while mode != "abilities" and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	await Game.shot("fight")
	if mode == "abilities":
		for i in menu.size():
			if str(menu[i]["id"]) == "cinder":
				_activate(i)
				break
		await get_tree().process_frame
		await Game.shot("cinder")
	get_tree().quit()


func _idle_white_outline_count(path: String) -> int:
	var image := Image.new()
	if image.load(path) != OK:
		return 9999
	var frames := BATTLE_IDLE_FRAMES * 2
	var frame_w := image.get_width() / frames
	var frame_h := image.get_height()
	var count := 0
	for frame_i in frames:
		var origin_x := frame_i * frame_w
		for y in frame_h:
			for x in frame_w:
				var px := origin_x + x
				var color := image.get_pixel(px, y)
				if color.a < 0.5:
					continue
				var edge := false
				for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + offset.x
					var ny: int = y + offset.y
					if nx < 0 or ny < 0 or nx >= frame_w or ny >= frame_h:
						edge = true
						break
					if image.get_pixel(origin_x + nx, ny).a < 0.5:
						edge = true
						break
				if not edge:
					continue
				var mn := minf(color.r, minf(color.g, color.b))
				var sat := maxf(color.r, maxf(color.g, color.b)) - mn
				if mn >= 0.82 and sat <= 0.12:
					count += 1
	return count


func _battle_idle_test() -> void:
	preview_driving = true
	await get_tree().process_frame
	var failures: PackedStringArray = []
	var target: Node2D = foe
	if target == null and not field_foes.is_empty():
		target = field_foes[0]
	if target == null:
		print("BATTLE_IDLE_TEST_FAIL no enemy")
		get_tree().quit(1)
		return
	for class_id in WALK_SHEETS:
		Game.class_id = class_id
		Game.bind_class_hp()
		Game.bind_class_mp()
		in_fight = false
		_set_body("hero", class_id)
		var field_body: Sprite2D = player.get_node("Body")
		var field_size := _frame_size(field_body)
		var walk_tex := _tex_path("res://art/sprites/walk/%s.png" % class_id)
		var walk_frame := Vector2(walk_tex.get_width() / float(WALK_COLUMNS), walk_tex.get_height() / float(WALK_ROWS))
		var outline_count := _idle_white_outline_count("res://art/sprites/battle_idle/%s.png" % class_id)
		for side in ["right", "left"]:
			foe = target
			if side == "right":
				player.position = target.position + Vector2(-96, 0)
			else:
				player.position = target.position + Vector2(96, 0)
			start_fight()
			await get_tree().process_frame
			var body: Sprite2D = player.get_node("Body")
			var want_right: bool = side == "right"
			var sheet := "res://art/sprites/battle_idle/%s.png" % class_id
			var tex := _tex_path(sheet)
			var frame := body.frame
			var facing_ok := bool(body.get_meta("battle_idle", false)) and body.texture == tex and body.hframes == BATTLE_IDLE_FRAMES * 2
			if want_right:
				facing_ok = facing_ok and bool(body.get_meta("battle_face_right", false)) and frame >= BATTLE_IDLE_FRAMES
			else:
				facing_ok = facing_ok and not bool(body.get_meta("battle_face_right", true)) and frame < BATTLE_IDLE_FRAMES
			var idle_size := _frame_size(body)
			var size_ok := is_equal_approx(idle_size.y, field_size.y) and is_equal_approx(idle_size.y, walk_frame.y) and is_equal_approx(idle_size.x, walk_frame.x)
			var outline_ok := outline_count == 0
			var seen := {frame: true}
			var until := Time.get_ticks_msec() + 500
			while Time.get_ticks_msec() < until:
				await get_tree().process_frame
				seen[body.frame] = true
			var animated := seen.size() >= 2
			var stayed := true
			for shown in seen.keys():
				var shown_frame := int(shown)
				if want_right and shown_frame < BATTLE_IDLE_FRAMES:
					stayed = false
				if not want_right and shown_frame >= BATTLE_IDLE_FRAMES:
					stayed = false
			var line := "%s enemy_on_%s frame=%d frames=%s idle=%s field=%s walk=%s outline=%d" % [class_id, side, frame, str(seen.keys()), str(idle_size), str(field_size), str(walk_frame), outline_count]
			if facing_ok and animated and stayed and size_ok and outline_ok:
				print("BATTLE_IDLE_OK ", line)
			else:
				failures.append(line)
				print("BATTLE_IDLE_FAIL ", line)
			_end_fight("escape")
			await get_tree().process_frame
	if failures.is_empty():
		print("BATTLE_IDLE_TEST_OK")
		get_tree().quit(0)
	else:
		print("BATTLE_IDLE_TEST_FAIL ", failures.size())
		get_tree().quit(1)


func _ready_basic_turn() -> void:
	state["phase"] = "fight"
	state["waiting_on"] = "hero"
	state["combatants"]["hero"]["ready"] = true
	state["combatants"]["hero"]["gauge"] = 100.0
	state["combatants"]["scavenger"]["hp"] = 400
	state["combatants"]["scavenger"]["alive"] = true
	if foe != null and is_instance_valid(foe):
		foe.modulate = Color(1, 1, 1)


func _basic_attack_test() -> void:
	preview_driving = true
	await get_tree().process_frame
	var failures: PackedStringArray = []
	var target: Node2D = foe
	if target == null and not field_foes.is_empty():
		target = field_foes[0]
	if target == null:
		print("BASIC_ATTACK_TEST_FAIL no enemy")
		get_tree().quit(1)
		return
	var cases := [
		{"class_id": "fire_mage", "ability": "cinder", "clip": "cinder", "sheet": "cinder"},
		{"class_id": "witch", "ability": "cat", "clip": "cat", "sheet": "cat"},
		{"class_id": "voidling", "ability": "wisp", "clip": "spikes", "sheet": "spikes"},
		{"class_id": "thief", "ability": "knife", "clip": "knife", "sheet": "dagger"},
	]
	for side in ["right", "left"]:
		for row in cases:
			var line := await _check_basic_travel(target, str(row["class_id"]), str(row["ability"]), str(row["clip"]), str(row["sheet"]), side)
			if line.begins_with("OK "):
				print("BASIC_ATTACK_OK ", line.substr(3))
			else:
				failures.append(line)
				print("BASIC_ATTACK_FAIL ", line)
	var seen := {}
	for _i in 40:
		var spark_line := await _check_basic_travel(target, "sorceress", "spark", "spark", "", "right")
		if spark_line.begins_with("OK "):
			seen[last_basic_sheet] = true
			print("BASIC_ATTACK_OK ", spark_line.substr(3))
		else:
			failures.append(spark_line)
			print("BASIC_ATTACK_FAIL ", spark_line)
	var spark_left := await _check_basic_travel(target, "sorceress", "spark", "spark", "", "left")
	if spark_left.begins_with("OK "):
		seen[last_basic_sheet] = true
		print("BASIC_ATTACK_OK ", spark_left.substr(3))
	else:
		failures.append(spark_left)
		print("BASIC_ATTACK_FAIL ", spark_left)
	var missing: PackedStringArray = []
	for choice in SORCERESS_BASICS:
		if not seen.has(choice):
			missing.append(choice)
	if missing.is_empty():
		print("BASIC_ATTACK_OK sorceress choices ", str(seen.keys()))
	else:
		failures.append("sorceress missing %s saw %s" % [str(missing), str(seen.keys())])
		print("BASIC_ATTACK_FAIL sorceress missing ", missing, " saw ", seen.keys())
	# Illusionist stays on the old clone hit. No new signature clip.
	Game.class_id = "illusionist"
	Game.bind_class_hp()
	in_fight = false
	_set_body("hero", "illusionist")
	foe = target
	player.position = target.position + Vector2(-96, 0)
	start_fight()
	_ready_basic_turn()
	last_basic_clip = ""
	var clone_result: Dictionary = rules.act(state, "hero", "clone", ["scavenger"], {})
	_play(clone_result.get("events", []))
	await get_tree().process_frame
	if last_basic_clip == "":
		print("BASIC_ATTACK_OK illusionist unchanged")
	else:
		failures.append("illusionist clip %s" % last_basic_clip)
		print("BASIC_ATTACK_FAIL illusionist clip ", last_basic_clip)
	_end_fight("escape")
	if failures.is_empty():
		print("BASIC_ATTACK_TEST_OK")
		get_tree().quit(0)
	else:
		print("BASIC_ATTACK_TEST_FAIL ", failures.size())
		get_tree().quit(1)


func _check_basic_travel(target: Node2D, class_id: String, ability: String, clip: String, sheet: String, side: String) -> String:
	Game.class_id = class_id
	Game.bind_class_hp()
	Game.bind_class_mp()
	in_fight = false
	_set_body("hero", class_id)
	foe = target
	if side == "right":
		player.position = target.position + Vector2(-120, 0)
	else:
		player.position = target.position + Vector2(120, 0)
	var home := player.position
	start_fight()
	await get_tree().process_frame
	var body: Sprite2D = player.get_node("Body")
	var idle_ok := bool(body.get_meta("battle_idle", false))
	_ready_basic_turn()
	last_basic_clip = ""
	last_basic_sheet = ""
	thief_returned = false
	var result: Dictionary = rules.act(state, "hero", ability, ["scavenger"], {})
	if not bool(result.get("ok", false)):
		_end_fight("escape")
		return "%s %s act failed %s" % [class_id, side, str(result.get("error", ""))]
	_play(result.get("events", []))
	await get_tree().process_frame
	var origin := last_basic_origin
	var dest := last_basic_dest
	var model := _hero_model_point()
	var started_at_hero := origin.distance_to(model) <= 2.0
	if class_id == "thief":
		started_at_hero = origin.distance_to(_hero_model_point()) <= 2.0 and player.position.distance_to(home) > 20.0
	var toward := dest.distance_to(origin) > 8.0
	var moved := false
	if last_basic_fx != null and is_instance_valid(last_basic_fx):
		var first := last_basic_fx.position
		await get_tree().create_timer(0.12).timeout
		if last_basic_fx != null and is_instance_valid(last_basic_fx):
			var later := last_basic_fx.position
			moved = later.distance_to(dest) < first.distance_to(dest) - 1.0
		else:
			moved = first.distance_to(origin) <= 2.0
	var sheet_ok := sheet == "" or last_basic_sheet == sheet
	if class_id == "sorceress":
		sheet_ok = SORCERESS_BASICS.has(last_basic_sheet)
	var returned := true
	if class_id == "thief":
		var deadline := Time.get_ticks_msec() + 600
		while not thief_returned and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		returned = thief_returned and player.position.distance_to(home) <= 1.0
	var idle_after := bool((player.get_node("Body") as Sprite2D).get_meta("battle_idle", false))
	_end_fight("escape")
	await get_tree().process_frame
	var summary := "%s enemy_on_%s clip=%s sheet=%s origin=%s dest=%s" % [class_id, side, last_basic_clip, last_basic_sheet, str(origin), str(dest)]
	if idle_ok and idle_after and last_basic_clip == clip and sheet_ok and started_at_hero and toward and moved and returned:
		return "OK " + summary
	return "%s idle=%s/%s clip=%s sheet_ok=%s start=%s toward=%s moved=%s return=%s" % [summary, idle_ok, idle_after, last_basic_clip, sheet_ok, started_at_hero, toward, moved, returned]
