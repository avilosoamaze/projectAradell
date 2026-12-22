extends Control

## Full-zone map overlay. Draws the existing zone plate tiled to the live
## map size and marks the player's current position on that complete area.


var plate: Texture2D
var map_size := Vector2.ZERO
var cols := 3
var rows := 2
var player_pos := Vector2.ZERO
var zone_title := "Wasteland"
var map_rect := Rect2()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0


func set_zone(texture: Texture2D, size: Vector2, tile_cols: int, tile_rows: int, title: String) -> void:
	plate = texture
	map_size = size
	cols = maxi(tile_cols, 1)
	rows = maxi(tile_rows, 1)
	zone_title = title if title != "" else "Wasteland"
	queue_redraw()


func set_player_pos(pos: Vector2) -> void:
	if player_pos == pos:
		return
	player_pos = pos
	queue_redraw()


func marker_position() -> Vector2:
	_layout_map()
	if map_size.x <= 0.0 or map_size.y <= 0.0:
		return map_rect.position
	var nx := clampf(player_pos.x / map_size.x, 0.0, 1.0)
	var ny := clampf(player_pos.y / map_size.y, 0.0, 1.0)
	return map_rect.position + Vector2(nx * map_rect.size.x, ny * map_rect.size.y)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	_layout_map()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.03, 0.78), true)
	var frame := map_rect.grow(10.0)
	draw_rect(frame, Color("3a241c"), true)
	draw_rect(frame, Color("c48a3a"), false, 4.0)
	if plate != null and map_rect.size.x > 0.0 and map_rect.size.y > 0.0:
		var plate_size := Vector2(plate.get_width(), plate.get_height())
		var scale := Vector2(map_rect.size.x / maxf(map_size.x, 1.0), map_rect.size.y / maxf(map_size.y, 1.0))
		for y in rows:
			for x in cols:
				var dest := Rect2(
					map_rect.position + Vector2(float(x) * plate_size.x, float(y) * plate_size.y) * scale,
					plate_size * scale
				)
				draw_texture_rect(plate, dest, false)
	var mark := marker_position()
	draw_circle(mark, 9.0, Color(0.08, 0.05, 0.04, 0.9))
	draw_circle(mark, 6.0, Color("f0c36a"))
	draw_circle(mark, 2.5, Color("fff4dc"))
	var font: Font = get_theme_default_font()
	if font == null:
		font = ThemeDB.fallback_font
	var font_size := 18
	var title := "%s  ·  complete zone" % zone_title
	var title_size := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, Vector2((size.x - title_size.x) * 0.5, 42.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("f0c36a"))
	var hint := "M closes the map"
	var hint_size := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	draw_string(font, Vector2((size.x - hint_size.x) * 0.5, size.y - 28.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("f4e2c4"))


func _layout_map() -> void:
	var top := 64.0
	var bottom := 56.0
	var side := 48.0
	var avail := Vector2(maxf(size.x - side * 2.0, 1.0), maxf(size.y - top - bottom, 1.0))
	var aspect := 1.0
	if map_size.y > 0.0:
		aspect = map_size.x / map_size.y
	var fitted := avail
	if avail.x / maxf(avail.y, 1.0) > aspect:
		fitted.x = avail.y * aspect
	else:
		fitted.y = avail.x / maxf(aspect, 0.0001)
	map_rect = Rect2(
		Vector2((size.x - fitted.x) * 0.5, top + (avail.y - fitted.y) * 0.5),
		fitted
	)
