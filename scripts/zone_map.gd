extends Control

## Full-zone map overlay. Draws the current zone, a legend, and a global
## map of every zone. The gold marker is the player's current position.


signal global_requested
signal zone_requested
signal waypoint_activated(zone_id: String)

const GLOBAL_CELLS := {
	"lantern_city": Vector2i(1, 0),
	"frostfield": Vector2i(0, 1),
	"wasteland": Vector2i(1, 1),
	"jade_forest": Vector2i(2, 1),
}

var plate: Texture2D
var map_size := Vector2.ZERO
var cols := 3
var rows := 2
var player_pos := Vector2.ZERO
var zone_title := ""
var current_zone_id := ""
var viewed_zone_id := ""
var player_plate: Texture2D
var player_map_size := Vector2.ZERO
var player_cols := 3
var player_rows := 2
var map_rect := Rect2()
var showing_global := false
var world_zones: Array = []
var legend: PanelContainer
var legend_zone: Label
var legend_you: Label
var legend_zones: OptionButton
var global_button: Button
var zone_button: Button
var waypoints := {}
const WAYPOINT_HIT := 16.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	_build_legend()


func set_zone(texture: Texture2D, size: Vector2, tile_cols: int, tile_rows: int, title: String) -> void:
	player_plate = texture
	player_map_size = size
	player_cols = maxi(tile_cols, 1)
	player_rows = maxi(tile_rows, 1)
	zone_title = title
	_apply_viewed_zone_data()
	_refresh_legend()
	queue_redraw()


func set_world(zones: Array, zone_id: String) -> void:
	world_zones = zones
	current_zone_id = zone_id
	viewed_zone_id = zone_id
	_apply_viewed_zone_data()
	_refresh_legend()
	queue_redraw()


func set_waypoints(marks: Dictionary) -> void:
	waypoints = marks
	queue_redraw()


func set_player_pos(pos: Vector2) -> void:
	if player_pos == pos:
		return
	player_pos = pos
	queue_redraw()


func show_zone_map() -> void:
	showing_global = false
	viewed_zone_id = current_zone_id
	_apply_viewed_zone_data()
	_refresh_legend()
	queue_redraw()


func show_global_map() -> void:
	showing_global = true
	viewed_zone_id = current_zone_id
	_apply_viewed_zone_data()
	_refresh_legend()
	queue_redraw()


func marker_position() -> Vector2:
	if showing_global:
		return _global_marker_position()
	_layout_map()
	if map_size.x <= 0.0 or map_size.y <= 0.0:
		return map_rect.position
	var nx := clampf(player_pos.x / map_size.x, 0.0, 1.0)
	var ny := clampf(player_pos.y / map_size.y, 0.0, 1.0)
	return map_rect.position + Vector2(nx * map_rect.size.x, ny * map_rect.size.y)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if showing_global:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var zone_id := _waypoint_hit(event.position)
		if zone_id == "":
			return
		waypoint_activated.emit(zone_id)
		accept_event()


func waypoint_marker_position(zone_id: String = "") -> Vector2:
	_layout_map()
	var view_id := zone_id if zone_id != "" else (viewed_zone_id if viewed_zone_id != "" else current_zone_id)
	var mark: Dictionary = waypoints.get(view_id, {})
	if mark.is_empty() or map_size.x <= 0.0 or map_size.y <= 0.0:
		return map_rect.position
	var pos: Vector2 = mark.get("pos", Vector2.ZERO)
	var nx := clampf(pos.x / map_size.x, 0.0, 1.0)
	var ny := clampf(pos.y / map_size.y, 0.0, 1.0)
	return map_rect.position + Vector2(nx * map_rect.size.x, ny * map_rect.size.y)


func _waypoint_hit(screen: Vector2) -> String:
	var view_id := viewed_zone_id if viewed_zone_id != "" else current_zone_id
	if view_id == "" or not waypoints.has(view_id):
		return ""
	if screen.distance_to(waypoint_marker_position(view_id)) <= WAYPOINT_HIT:
		return view_id
	return ""


func _build_legend() -> void:
	legend = PanelContainer.new()
	legend.name = "MapLegend"
	legend.position = Vector2(24, 72)
	legend.size = Vector2(280, 280)
	legend.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(legend)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	legend.add_child(box)
	var heading := Label.new()
	heading.text = "Legend"
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", Color("f0c36a"))
	box.add_child(heading)
	legend_you = Label.new()
	legend_you.text = "Gold marker: you"
	box.add_child(legend_you)
	legend_zone = Label.new()
	legend_zone.autowrap_mode = TextServer.AUTOWRAP_OFF
	legend_zone.clip_text = false
	box.add_child(legend_zone)
	legend_zones = OptionButton.new()
	legend_zones.name = "ZoneDropdown"
	legend_zones.focus_mode = Control.FOCUS_NONE
	legend_zones.fit_to_longest_item = false
	_style_zone_dropdown()
	legend_zones.item_selected.connect(_on_zone_dropdown_selected)
	box.add_child(legend_zones)
	global_button = Button.new()
	global_button.name = "GlobalMapButton"
	global_button.text = "Global map (Z)"
	global_button.focus_mode = Control.FOCUS_NONE
	global_button.pressed.connect(_on_global_pressed)
	box.add_child(global_button)
	zone_button = Button.new()
	zone_button.name = "ZoneMapButton"
	zone_button.text = "Zone map (Z)"
	zone_button.focus_mode = Control.FOCUS_NONE
	zone_button.pressed.connect(_on_zone_pressed)
	box.add_child(zone_button)
	_refresh_legend()


func _refresh_legend() -> void:
	if legend_zone != null:
		legend_zone.text = "Current zone: %s" % (zone_title if zone_title != "" else current_zone_id)
	if legend_zones != null:
		_refresh_zone_dropdown()
	if global_button != null:
		global_button.visible = not showing_global
	if zone_button != null:
		zone_button.visible = showing_global


func _style_zone_dropdown() -> void:
	if legend_zones == null:
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("3a241c")
	normal.border_color = Color("c48a3a")
	normal.set_border_width_all(2)
	normal.set_content_margin_all(6)
	var hover := normal.duplicate()
	hover.bg_color = Color("5a3424")
	legend_zones.add_theme_stylebox_override("normal", normal)
	legend_zones.add_theme_stylebox_override("hover", hover)
	legend_zones.add_theme_stylebox_override("pressed", hover)
	legend_zones.add_theme_stylebox_override("focus", hover)
	legend_zones.add_theme_color_override("font_color", Color("f4e2c4"))
	legend_zones.add_theme_color_override("font_hover_color", Color("fff4dc"))
	legend_zones.add_theme_color_override("font_pressed_color", Color("fff4dc"))
	legend_zones.add_theme_font_size_override("font_size", 16)


func _refresh_zone_dropdown() -> void:
	if legend_zones == null:
		return
	legend_zones.clear()
	var current_name := zone_title if zone_title != "" else current_zone_id
	if current_name == "":
		current_name = _zone_name_for(current_zone_id)
	legend_zones.add_item(current_name)
	legend_zones.set_item_metadata(0, current_zone_id)
	for nearby_id in _nearby_zone_ids():
		legend_zones.add_item(_zone_name_for(nearby_id))
		legend_zones.set_item_metadata(legend_zones.item_count - 1, nearby_id)
	_select_viewed_zone_in_dropdown()


func _nearby_zone_ids() -> PackedStringArray:
	var nearby: PackedStringArray = []
	var seen := {}
	var current_entry := _world_entry(current_zone_id)
	var exits = current_entry.get("exits", {})
	if exits is Dictionary:
		for edge in exits.keys():
			var dest = exits[edge]
			var dest_id := ""
			if dest is Dictionary:
				dest_id = str(dest.get("zone", ""))
			else:
				dest_id = str(dest)
			if dest_id == "" or dest_id == current_zone_id or seen.has(dest_id):
				continue
			seen[dest_id] = true
			nearby.append(dest_id)
	if nearby.is_empty():
		for entry in world_zones:
			if not entry is Dictionary:
				continue
			var zone_id := str(entry.get("id", ""))
			if zone_id == "" or zone_id == current_zone_id or seen.has(zone_id):
				continue
			seen[zone_id] = true
			nearby.append(zone_id)
	return nearby


func _world_entry(zone_id: String) -> Dictionary:
	for entry in world_zones:
		if entry is Dictionary and str(entry.get("id", "")) == zone_id:
			return entry
	return {}


func _zone_name_for(zone_id: String) -> String:
	var entry := _world_entry(zone_id)
	var named := str(entry.get("name", ""))
	if named != "":
		return named
	if zone_id != "":
		return zone_id
	return zone_title


func _select_viewed_zone_in_dropdown() -> void:
	if legend_zones == null:
		return
	var select_id := viewed_zone_id if viewed_zone_id != "" else current_zone_id
	for i in legend_zones.item_count:
		if str(legend_zones.get_item_metadata(i)) == select_id:
			legend_zones.select(i)
			return
	if legend_zones.item_count > 0:
		legend_zones.select(0)


func _on_zone_dropdown_selected(index: int) -> void:
	if legend_zones == null or index < 0 or index >= legend_zones.item_count:
		return
	var zone_id := str(legend_zones.get_item_metadata(index))
	if zone_id == "":
		return
	viewed_zone_id = zone_id
	showing_global = false
	_apply_viewed_zone_data()
	if global_button != null:
		global_button.visible = true
	if zone_button != null:
		zone_button.visible = false
	queue_redraw()


func _apply_viewed_zone_data() -> void:
	var view_id := viewed_zone_id if viewed_zone_id != "" else current_zone_id
	if view_id == "" or view_id == current_zone_id:
		plate = player_plate
		map_size = player_map_size
		cols = player_cols
		rows = player_rows
		return
	var entry := _world_entry(view_id)
	var texture: Texture2D = entry.get("texture", null)
	plate = texture
	cols = maxi(int(entry.get("cols", 3)), 1)
	rows = maxi(int(entry.get("rows", 2)), 1)
	if texture != null:
		map_size = Vector2(texture.get_width() * cols, texture.get_height() * rows)
	else:
		map_size = player_map_size


func _viewed_zone_title() -> String:
	var view_id := viewed_zone_id if viewed_zone_id != "" else current_zone_id
	if view_id == "" or view_id == current_zone_id:
		return zone_title if zone_title != "" else current_zone_id
	return _zone_name_for(view_id)


func _showing_player_zone() -> bool:
	var view_id := viewed_zone_id if viewed_zone_id != "" else current_zone_id
	return view_id == "" or view_id == current_zone_id


func _on_global_pressed() -> void:
	show_global_map()
	global_requested.emit()


func _on_zone_pressed() -> void:
	show_zone_map()
	zone_requested.emit()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.03, 0.78), true)
	if showing_global:
		_draw_global()
	else:
		_draw_zone()
	var font: Font = get_theme_default_font()
	if font == null:
		font = ThemeDB.fallback_font
	var font_size := 18
	var title := "All zones" if showing_global else "%s  ·  complete zone" % _viewed_zone_title()
	var title_size := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, Vector2((size.x - title_size.x) * 0.5, 42.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("f0c36a"))
	var hint := "Z global map. M closes the map" if not showing_global else "Z zone map. M closes the map. Zone map returns to this zone."
	var hint_size := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	draw_string(font, Vector2((size.x - hint_size.x) * 0.5, size.y - 28.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("f4e2c4"))


func _draw_zone() -> void:
	_layout_map()
	var frame := map_rect.grow(10.0)
	draw_rect(frame, Color("3a241c"), true)
	draw_rect(frame, Color("c48a3a"), false, 4.0)
	if plate != null and map_rect.size.x > 0.0 and map_rect.size.y > 0.0:
		_draw_tiled(plate, cols, rows, map_size, map_rect)
	_draw_waypoint()
	if _showing_player_zone():
		_draw_marker(marker_position())


func _draw_waypoint() -> void:
	var view_id := viewed_zone_id if viewed_zone_id != "" else current_zone_id
	if view_id == "" or not waypoints.has(view_id):
		return
	var mark: Dictionary = waypoints[view_id]
	var at := waypoint_marker_position(view_id)
	var visited := bool(mark.get("visited", false))
	var fill := Color("7ec8e3") if visited else Color("8a8178")
	draw_circle(at, 8.0, Color(0.08, 0.05, 0.04, 0.9))
	draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), fill, true)
	var font: Font = get_theme_default_font()
	if font == null:
		font = ThemeDB.fallback_font
	draw_string(font, at + Vector2(10, 4), str(mark.get("name", "Waypoint")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("fff4dc"))


func _draw_global() -> void:
	_layout_map()
	var origin := map_rect.position
	var cell := Vector2(map_rect.size.x / 3.0, map_rect.size.y / 2.0)
	for entry in world_zones:
		if not entry is Dictionary:
			continue
		var zone_id := str(entry.get("id", ""))
		var grid: Vector2i = GLOBAL_CELLS.get(zone_id, Vector2i(-1, -1))
		if grid.x < 0:
			continue
		var rect := Rect2(origin + Vector2(float(grid.x) * cell.x, float(grid.y) * cell.y), cell).grow(-6.0)
		draw_rect(rect.grow(4.0), Color("3a241c"), true)
		draw_rect(rect.grow(4.0), Color("c48a3a"), false, 3.0)
		var texture: Texture2D = entry.get("texture", null)
		var zone_cols := maxi(int(entry.get("cols", 3)), 1)
		var zone_rows := maxi(int(entry.get("rows", 2)), 1)
		var zone_size := Vector2.ZERO
		if texture != null:
			zone_size = Vector2(texture.get_width() * zone_cols, texture.get_height() * zone_rows)
			_draw_tiled(texture, zone_cols, zone_rows, zone_size, rect)
		var font: Font = get_theme_default_font()
		if font == null:
			font = ThemeDB.fallback_font
		draw_string(font, rect.position + Vector2(8, 18), str(entry.get("name", zone_id)), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("fff4dc"))
	_draw_marker(_global_marker_position())


func _draw_tiled(texture: Texture2D, tile_cols: int, tile_rows: int, zone_size: Vector2, dest: Rect2) -> void:
	var plate_size := Vector2(texture.get_width(), texture.get_height())
	var scale := Vector2(dest.size.x / maxf(zone_size.x, 1.0), dest.size.y / maxf(zone_size.y, 1.0))
	for y in tile_rows:
		for x in tile_cols:
			var tile := Rect2(
				dest.position + Vector2(float(x) * plate_size.x, float(y) * plate_size.y) * scale,
				plate_size * scale
			)
			draw_texture_rect(texture, tile, false)


func _draw_marker(mark: Vector2) -> void:
	draw_circle(mark, 9.0, Color(0.08, 0.05, 0.04, 0.9))
	draw_circle(mark, 6.0, Color("f0c36a"))
	draw_circle(mark, 2.5, Color("fff4dc"))


func _global_marker_position() -> Vector2:
	_layout_map()
	var grid: Vector2i = GLOBAL_CELLS.get(current_zone_id, Vector2i(1, 1))
	var cell := Vector2(map_rect.size.x / 3.0, map_rect.size.y / 2.0)
	var rect := Rect2(map_rect.position + Vector2(float(grid.x) * cell.x, float(grid.y) * cell.y), cell).grow(-6.0)
	var nx := 0.5
	var ny := 0.5
	if player_map_size.x > 0.0 and player_map_size.y > 0.0:
		nx = clampf(player_pos.x / player_map_size.x, 0.0, 1.0)
		ny = clampf(player_pos.y / player_map_size.y, 0.0, 1.0)
	return rect.position + Vector2(nx * rect.size.x, ny * rect.size.y)


func _layout_map() -> void:
	var top := 64.0
	var bottom := 56.0
	var left := 320.0
	var right := 36.0
	var avail := Vector2(maxf(size.x - left - right, 1.0), maxf(size.y - top - bottom, 1.0))
	var aspect := 1.5
	if not showing_global and map_size.y > 0.0:
		aspect = map_size.x / map_size.y
	var fitted := avail
	if avail.x / maxf(avail.y, 1.0) > aspect:
		fitted.x = avail.y * aspect
	else:
		fitted.y = avail.x / maxf(aspect, 0.0001)
	map_rect = Rect2(
		Vector2(left + (avail.x - fitted.x) * 0.5, top + (avail.y - fitted.y) * 0.5),
		fitted
	)
