extends RefCounted

## Shared pixel theme. The font is loaded from the file so the game does not
## depend on the editor's import cache.


## Silkscreen draws lowercase with the same outline as uppercase. Names use a
## copy whose lowercase sits at 74.88% of capital height, so "DjCb" and "DJCB" can be told apart.
static var _name_font: FontFile


static func name_font() -> Font:
	if _name_font == null:
		var font := FontFile.new()
		font.hinting = TextServer.HINTING_NONE
		var err := font.load_dynamic_font("res://fonts/AradellName-Regular.ttf")
		if err != OK:
			push_error("Could not load the name font: %s" % err)
		_name_font = font
	return _name_font


static func apply_name_font(control: Control) -> void:
	control.add_theme_font_override("font", name_font())


static func make() -> Theme:
	var theme := Theme.new()
	var font := FontFile.new()
	var err := font.load_dynamic_font("res://fonts/Silkscreen-Regular.ttf")
	if err != OK:
		push_error("Could not load Silkscreen: %s" % err)
	theme.default_font = font
	theme.default_font_size = 16
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("3a241c")
	normal.border_color = Color("c48a3a")
	normal.set_border_width_all(4)
	normal.set_content_margin_all(10)
	var hover := normal.duplicate()
	hover.bg_color = Color("5a3424")
	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", hover)
	theme.set_stylebox("focus", "Button", hover)
	theme.set_color("font_color", "Button", Color("f4e2c4"))
	theme.set_color("font_hover_color", "Button", Color("fff4dc"))
	theme.set_color("font_pressed_color", "Button", Color("fff4dc"))
	theme.set_color("font_disabled_color", "Button", Color("8a7a6a"))
	theme.set_font_size("font_size", "Button", 16)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.12, 0.08, 0.07, 0.92)
	panel.border_color = Color("c48a3a")
	panel.set_border_width_all(4)
	panel.set_content_margin_all(12)
	theme.set_stylebox("panel", "PanelContainer", panel)
	return theme
