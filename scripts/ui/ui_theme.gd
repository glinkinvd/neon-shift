extends RefCounted

## Shared neon UI palette and widget factory helpers (fonts, labels,
## buttons, panels). All UI screens build their nodes through these.

const COLORS := {
	"orange": Color("ff9a2c"),
	"pink": Color("f34e91"),
	"cyan": Color("57c1f3"),
	"purple": Color("bc67fa"),
	"lime": Color("b8ff5c"),
	"amber": Color("ffd584"),
	"red": Color("ff4d6a"),
	"bg": Color("0b0d12"),
	"panel": Color("141722"),
	"dim": Color("9aa3b2"),
}

static var _font: Font = null


static func font() -> Font:
	if _font != null:
		return _font
	if ResourceLoader.exists("res://assets/fonts/press_start_2p.ttf"):
		_font = load("res://assets/fonts/press_start_2p.ttf") as Font
	if _font == null:
		var fallback := SystemFont.new()
		fallback.font_names = ["DejaVu Sans Mono"]
		_font = fallback
	return _font


static func label(text: String, size: int, color: Color) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_override("font", font())
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .6))
	node.add_theme_constant_override("shadow_offset_x", 1)
	node.add_theme_constant_override("shadow_offset_y", 2)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return node


static func title(text: String, size: int, color: Color) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chroma := [
		[COLORS["pink"], Vector2(-3, 0)],
		[COLORS["cyan"], Vector2(3, 0)],
	]
	for layer in chroma:
		var ghost := label(text, size, layer[0])
		ghost.name = "Ghost"
		ghost.set_anchors_preset(Control.PRESET_FULL_RECT)
		ghost.position = layer[1]
		root.add_child(ghost)
	var main := label(text, size, color)
	main.name = "Main"
	main.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(main)
	root.custom_minimum_size = Vector2(0, size * 1.4)
	return root


static func neon_button(text: String, size: int, accent: Color) -> Button:
	var node := Button.new()
	node.text = text
	node.add_theme_font_override("font", font())
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", accent)
	node.add_theme_color_override("font_hover_color", accent.lightened(.35))
	node.add_theme_color_override("font_pressed_color", accent.darkened(.35))
	node.add_theme_color_override("font_focus_color", accent.lightened(.35))
	node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .6))
	node.add_theme_constant_override("shadow_offset_x", 1)
	node.add_theme_constant_override("shadow_offset_y", 2)
	var base := StyleBoxFlat.new()
	base.bg_color = Color("141722cc")
	base.border_width_left = 2
	base.border_width_top = 2
	base.border_width_right = 2
	base.border_width_bottom = 2
	base.border_color = accent
	base.set_corner_radius_all(4)
	base.content_margin_left = 18
	base.content_margin_right = 18
	base.content_margin_top = 14
	base.content_margin_bottom = 14
	var hover: StyleBoxFlat = base.duplicate()
	hover.bg_color = Color("1d2130")
	hover.border_color = accent.lightened(.45)
	var pressed: StyleBoxFlat = base.duplicate()
	pressed.bg_color = Color("0b0e17cc")
	pressed.border_color = accent.darkened(.3)
	var focus: StyleBoxFlat = hover.duplicate()
	focus.draw_center = false
	focus.border_color = accent.lightened(.45)
	node.add_theme_stylebox_override("normal", base)
	node.add_theme_stylebox_override("hover", hover)
	node.add_theme_stylebox_override("pressed", pressed)
	node.add_theme_stylebox_override("focus", focus)
	node.custom_minimum_size = Vector2(0, size + 40)
	return node


static func panel_style(accent: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0e111acc")
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = accent
	style.set_corner_radius_all(4)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	return style


## --- New typographic style (pause menu, HUD): bold Helvetica-like sans ---

static var _sans: Font = null


static func sans_font() -> Font:
	if _sans != null:
		return _sans
	if ResourceLoader.exists("res://assets/fonts/LiberationSans-Bold.ttf"):
		_sans = load("res://assets/fonts/LiberationSans-Bold.ttf") as Font
	if _sans == null:
		var fallback := SystemFont.new()
		fallback.font_names = ["Liberation Sans", "DejaVu Sans"]
		_sans = fallback
	return _sans


static func sans_label(text: String, size: int, color: Color) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_override("font", sans_font())
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .55))
	node.add_theme_constant_override("shadow_offset_x", 1)
	node.add_theme_constant_override("shadow_offset_y", 1)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return node


## Flat typographic menu item: plain bold text, solid orange on hover.
static func text_button(text: String, size: int) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_ALL
	node.alignment = HORIZONTAL_ALIGNMENT_LEFT
	node.add_theme_font_override("font", sans_font())
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", Color.WHITE)
	node.add_theme_color_override("font_hover_color", COLORS["orange"])
	node.add_theme_color_override("font_pressed_color", COLORS["orange"].darkened(.3))
	node.add_theme_color_override("font_hover_pressed_color", COLORS["orange"].darkened(.3))
	node.add_theme_color_override("font_focus_color", COLORS["orange"])
	node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .55))
	node.add_theme_constant_override("shadow_offset_x", 1)
	node.add_theme_constant_override("shadow_offset_y", 2)
	for style in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		node.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	node.custom_minimum_size.y = size + 14
	return node


## Dark calm panel without the neon border, for the new-style settings.
static func subtle_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0e111acc")
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color("262c3a")
	style.set_corner_radius_all(8)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	return style
