extends Node2D

const RulesScript = preload("res://scripts/sim/rules.gd")

var rules = RulesScript.new()
var state: Dictionary = {}
var in_fight := false
var actors := {}
var player: Node2D
var foe: Node2D
var field_foes: Array[Node2D] = []
var map_size := Vector2.ZERO
var mode := "move"
var menu: Array = []
var menu_index := 0
var chosen_ability := ""
var chosen_hex := ""
var chosen_item := -1
var menu_box: VBoxContainer
var log_label: Label
var gauge_box: VBoxContainer
var hint: Label
var banner: Label
var summary: Label
var fight_panel: PanelContainer
var textures := {}
const WALK_FRAMES := 3
const WALK_SHEETS: Array[String] = ["fire_mage", "witch", "illusionist", "thief"]
var walk_clock := 0.0
var map_texture: Texture2D


func _ready() -> void:
	_build_map()
	_build_hero()
	_build_foe()
	_build_ui()
	if Game.demo:
		_demo()


func _build_map() -> void:
	map_texture = Game.load_texture("res://art/map/wasteland-zone.png")
	var ground: Texture2D = map_texture
	var plate := Vector2(ground.get_width(), ground.get_height())
	var cols := 3
	var rows := 2
	map_size = Vector2(plate.x * cols, plate.y * rows)
	var tiles := Node2D.new()
	tiles.name = "Ground"
	add_child(tiles)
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


func _build_foe() -> void:
	var plate_w: int = map_texture.get_width()
	# Eight level-1 ash rats, off the path, one encounter at a time.
	var spots: Array[Vector2] = [
		Vector2(640, 180),
		Vector2(960, 720),
		Vector2(1600, 200),
		Vector2(2000, 740),
		Vector2(2600, 200),
		Vector2(520, 1100),
		Vector2(1700, 1280),
		Vector2(2800, 1200),
	]
	var index := 1
	for spot in spots:
		var rat := _make_actor("vermin_%d" % index, "rat", spot, "Ash Rat")
		rat.set_meta("enemy_id", "ash_rat")
		rat.set_meta("sprite_id", "rat")
		var rat_body: Sprite2D = rat.get_node("Body")
		rat_body.scale = Vector2(2, 2)
		field_foes.append(rat)
		index += 1
	foe = _make_actor("scavenger", "ash_scavenger", Vector2(plate_w * 2 + 480, 560), "Ash Scavenger")
	foe.set_meta("enemy_id", "ash_scavenger")
	foe.set_meta("sprite_id", "ash_scavenger")
	field_foes.append(foe)


func _nearest_foe() -> Node2D:
	var best: Node2D = null
	var best_d := 150.0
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


func _tex(sprite_id: String) -> Texture2D:
	if textures.has(sprite_id):
		return textures[sprite_id]
	var path := "res://art/sprites/%s.png" % sprite_id
	textures[sprite_id] = Game.load_texture(path)
	return textures[sprite_id]


func _apply_sprite(body: Sprite2D, sprite_id: String) -> void:
	body.texture = _tex(sprite_id)
	body.hframes = WALK_FRAMES if WALK_SHEETS.has(sprite_id) else 1
	body.frame = 0
	var size := _frame_size(body)
	body.position = Vector2(-size.x * body.scale.x * 0.5, -size.y * body.scale.y)


func _frame_size(body: Sprite2D) -> Vector2:
	var cols := maxi(body.hframes, 1)
	return Vector2(body.texture.get_width() / float(cols), body.texture.get_height())


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = preload("res://scripts/ui_theme.gd").make()
	layer.add_child(root)

	hint = Label.new()
	hint.position = Vector2(24, 16)
	hint.size = Vector2(900, 64)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "Barren Wasteland\nArrows or WASD move. The plate is one screen. Z talks. Esc returns to the title."
	root.add_child(hint)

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
	menu_box = VBoxContainer.new()
	menu_box.custom_minimum_size = Vector2(280, 0)
	row.add_child(menu_box)


func _process(delta: float) -> void:
	if in_fight:
		if state.is_empty():
			return
		var events: Array = rules.advance(state, delta)
		_play(events)
		_refresh_gauges()
		_bob(false)
		return
	_move(delta)


func _move(delta: float) -> void:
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
	if moving:
		var speed := float(Game.class_def()["map_speed"])
		var step := Vector2(x, y).normalized() * speed * delta
		player.position += step
		player.position.x = clampf(player.position.x, 24, map_size.x - 24)
		player.position.y = clampf(player.position.y, 48, map_size.y - 24)
		var body: Sprite2D = player.get_node("Body")
		if x < 0.0:
			body.flip_h = true
		elif x > 0.0:
			body.flip_h = false
		_step_walk(body, delta)
		Game.walk_outside_combat(delta, true)
	else:
		walk_clock = 0.0
		var idle: Sprite2D = player.get_node("Body")
		if idle.hframes > 1:
			idle.frame = 0
	_bob(moving)
	var nearest := _nearest_foe()
	var hp_line := _hp_line()
	if str(state.get("phase", "")) == "victory" or str(state.get("phase", "")) == "escaped":
		hint.text = "Barren Wasteland\n%s\nZ fights again. Esc returns to the title." % hp_line
	elif nearest != null:
		var met: Label = nearest.get_node("Name")
		hint.text = "%s\n%s\nZ to fight. Esc returns to the title." % [met.text, hp_line]
	else:
		hint.text = "Barren Wasteland\n%s\nArrows or WASD move. Esc returns to the title." % hp_line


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


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and not in_fight:
			Game.inventory = _carry_inventory()
			get_tree().change_scene_to_file("res://scenes/title.tscn")
			return
		if not in_fight and (event.keycode == KEY_Z or event.keycode == KEY_ENTER or event.keycode == KEY_SPACE):
			var nearest := _nearest_foe()
			if nearest != null:
				foe = nearest
				start_fight()
			return
		if not in_fight:
			return
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_X:
			_back_menu()
		elif event.keycode == KEY_UP or event.keycode == KEY_W:
			_move_menu(-1)
		elif event.keycode == KEY_DOWN or event.keycode == KEY_S:
			_move_menu(1)
		elif event.keycode == KEY_Z or event.keycode == KEY_ENTER or event.keycode == KEY_SPACE:
			_activate(menu_index)


func _hp_line() -> String:
	Game.bind_class_hp()
	var line := "HP %d/%d" % [Game.hp, Game.hp_max]
	if Game.hp < Game.hp_max:
		if Game.walk_regen < Game.WALK_REGEN_DELAY:
			var left := int(Game.WALK_REGEN_DELAY - Game.walk_regen) + 1
			line += "  ·  recovers after %ds of walking" % left
		else:
			line += "  ·  recovering while you walk"
	return line


func start_fight() -> void:
	var seed_value := randi()
	Game.bind_class_hp()
	var enemy_id := str(foe.get_meta("enemy_id", "ash_scavenger"))
	var sprite_id := str(foe.get_meta("sprite_id", "ash_scavenger"))
	state = rules.new_encounter(Game.hero_name, Game.class_id, Game.inventory.duplicate(), seed_value, Game.hp, enemy_id)
	in_fight = true
	fight_panel.visible = true
	banner.visible = false
	mode = "wait_gauge"
	_set_body("hero", str(Game.class_def()["sprite"]))
	_set_body("scavenger", sprite_id)
	_play(rules.advance(state, 0.0))
	_refresh_gauges()


func _move_menu(step: int) -> void:
	if menu.is_empty() or mode == "wait_gauge" or mode == "done":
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


func _open_abilities() -> void:
	if str(state.get("waiting_on", "")) != "hero":
		mode = "wait_gauge"
		menu = []
		_paint_menu()
		return
	mode = "abilities"
	menu = []
	var hero: Dictionary = state["combatants"]["hero"]
	var ids: Array = (Game.class_def()["abilities"] as Array).duplicate()
	ids.append("wait")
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
	else:
		mode = "wait_gauge"
		menu = []
		_paint_menu()


func _play(events: Array) -> void:
	for event in events:
		var kind := str(event.get("type", ""))
		if kind == "log":
			pass
		elif kind == "damage" or kind == "form_damage":
			_burst(str(event.get("element", "")) == "fire")
		elif kind == "form":
			_set_body(str(event["id"]), str(event["animal"]))
			_puff(str(event["id"]))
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
	if in_fight or fight_panel.visible:
		_refresh_log()
		_refresh_gauges()
		if mode == "wait_gauge" and str(state.get("waiting_on", "")) == "hero" and str(state.get("phase", "")) == "fight":
			_open_abilities()


func _end_fight(kind: String) -> void:
	in_fight = false
	mode = "done"
	Game.inventory = _carry_inventory()
	var hero: Dictionary = state["combatants"]["hero"]
	Game.note_hp(int(hero["hp"]), int(hero["hp_max"]))
	banner.visible = true
	var fallen_name := str(state["combatants"]["scavenger"]["name"])
	if kind == "victory":
		banner.text = "%s falls." % fallen_name
	elif kind == "escape":
		banner.text = "You leave the fight. HP stays at %d." % Game.hp
	else:
		banner.text = "You fall in the ash."
	fight_panel.visible = false
	if is_instance_valid(foe):
		foe.modulate = Color(1, 1, 1)


func _carry_inventory() -> Array:
	if state.is_empty() or not state["combatants"].has("hero"):
		return Game.inventory
	return (state["combatants"]["hero"]["inventory"] as Array).duplicate()


func _spawn_image(id: String, sprite_id: String) -> void:
	var spot := player.position + Vector2(70 + actors.size() * 36, 20)
	var node := _make_actor(id, sprite_id, spot, "Image")
	node.get_node("Body").modulate = Color(0.62, 0.82, 1.0, 0.9)
	node.get_node("Name").text = "Image"


func _step_walk(body: Sprite2D, delta: float) -> void:
	if body.hframes <= 1:
		return
	walk_clock += delta
	# Stand, left step, stand, right step. Frame 0 is Kazuko's plate.
	var sequence: Array[int] = [1, 0, 2, 0]
	body.frame = sequence[int(walk_clock * 8.0) % sequence.size()]


func _set_body(id: String, sprite_id: String) -> void:
	var node := _combat_node(id)
	if node == null:
		return
	var body: Sprite2D = node.get_node("Body")
	_apply_sprite(body, sprite_id)
	body.modulate = Color(0.62, 0.82, 1.0, 0.9) if id.begins_with("image_") else Color(1, 1, 1)


func _burst(fire: bool) -> void:
	if not fire or not is_instance_valid(foe):
		return
	var flame := Sprite2D.new()
	flame.texture = _tex("flame")
	flame.hframes = 4
	flame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	flame.position = player.position + Vector2(20, -70)
	add_child(flame)
	var tween := create_tween()
	tween.tween_property(flame, "position", foe.position + Vector2(0, -40), 0.22)
	tween.tween_callback(flame.queue_free)


func _puff(id: String) -> void:
	var node := _combat_node(id)
	if node == null:
		return
	var puff := Sprite2D.new()
	puff.texture = _tex("puff")
	puff.hframes = 4
	puff.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	puff.position = node.position + Vector2(0, -40)
	add_child(puff)
	var tween := create_tween()
	tween.tween_interval(0.35)
	tween.tween_callback(puff.queue_free)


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
		var form := ""
		if str(actor.get("form", "")) != "":
			form = "  %s %d/%d" % [str(actor["form"]), int(actor["form_stamina"]), int(actor["form_stamina_max"])]
		var hex := ""
		if actor.get("hex") is Dictionary:
			hex = "  %s" % str(actor["hex"]["kind"])
		line.text = "%s  %d/%d  MP %d%s%s" % [str(actor["name"]), int(actor["hp"]), int(actor["hp_max"]), int(actor["mp"]), form, hex]
		gauge_box.add_child(line)
		var bar := ProgressBar.new()
		bar.max_value = 100
		bar.value = float(actor["gauge"])
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(280, 14)
		gauge_box.add_child(bar)


func _paint_menu() -> void:
	for child in menu_box.get_children():
		child.queue_free()
	if menu.is_empty():
		summary.text = "The gauge is filling."
		return
	for i in menu.size():
		var entry: Dictionary = menu[i]
		var button := Button.new()
		button.text = str(entry["label"])
		button.disabled = not bool(entry["enabled"])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if i == menu_index and bool(entry["enabled"]):
			button.modulate = Color("f0c36a")
			summary.text = str(entry["summary"])
		button.pressed.connect(_activate.bind(i))
		menu_box.add_child(button)
	if menu_index < menu.size():
		summary.text = str(menu[menu_index]["summary"])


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
