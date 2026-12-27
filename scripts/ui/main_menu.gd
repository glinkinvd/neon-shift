extends Control

## Main menu: synthwave background, logo, tile buttons and the
## settings panel. Only emits signals — main.gd owns the game flow.

signal start_campaign
signal quit_requested
signal settings_changed(volume: float, fullscreen: bool, parallax: float)

const ThemeLib := preload("res://scripts/ui/ui_theme.gd")
const SettingsStore := preload("res://scripts/settings_store.gd")

const SHADER_CODE := """
shader_type canvas_item;

void fragment() {
	vec2 uv = UV;
	float horizon = 0.333;
	vec3 top = vec3(0.16, 0.07, 0.28);
	vec3 bottom = vec3(0.02, 0.03, 0.06);
	vec3 col = mix(top, bottom, uv.y);
	float glow = 1.0 - smoothstep(horizon, horizon + 0.22, uv.y);
	col += vec3(0.20, 0.05, 0.22) * glow;
	if (uv.y > horizon) {
		float depth = (uv.y - horizon) / (1.0 - horizon);
		float fan = abs(uv.x - 0.5) / max(depth, 0.001);
		float vd = abs(fract(fan * 6.0) - 0.5) - 0.44;
		float vline = 1.0 - smoothstep(0.0, 0.06, vd);
		float hd = abs(fract(depth * 9.0 - TIME * 0.45) - 0.5) - 0.42;
		float hline = 1.0 - smoothstep(0.0, 0.08, hd);
		float fade = smoothstep(0.0, 0.18, depth);
		col += vec3(0.95, 0.31, 0.57) * vline * fade * 0.55;
		col += vec3(0.34, 0.76, 0.95) * hline * fade * 0.45;
	}
	float scan = 1.0 - step(mod(FRAGCOORD.y, 3.0), 0.999) * 0.08;
	col *= scan;
	vec2 centered = uv - 0.5;
	float vig = 1.0 - smoothstep(0.45, 0.95, length(centered * vec2(1.1, 1.35)));
	col *= vig;
	COLOR = vec4(col, 1.0);
}
"""

var _tiles: Array[Button] = []
var _settings_panel: Control
var _settings_back: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_header()
	_build_tiles()
	_build_corner()
	_build_settings()
	for index in _tiles.size():
		var tile := _tiles[index]
		if index > 0:
			tile.focus_neighbor_left = tile.get_path_to(_tiles[index - 1])
		if index < _tiles.size() - 1:
			tile.focus_neighbor_right = tile.get_path_to(_tiles[index + 1])
	_tiles[0].grab_focus.call_deferred()


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = ThemeLib.COLORS["bg"]
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = SHADER_CODE
	var material := ShaderMaterial.new()
	material.shader = shader
	bg.material = material
	add_child(bg)


func _build_header() -> void:
	var box := VBoxContainer.new()
	box.name = "Header"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	box.offset_top = 56
	box.offset_bottom = 300
	box.add_theme_constant_override("separation", 18)
	add_child(box)
	var logo := ThemeLib.title("NEON SHIFT", 72, Color.WHITE)
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(logo)
	box.add_child(ThemeLib.label("НОЧНАЯ СМЕНА · ПРОТОТИП 3D", 14, ThemeLib.COLORS["cyan"]))


func _build_tiles() -> void:
	var row := HBoxContainer.new()
	row.name = "Tiles"
	row.add_theme_constant_override("separation", 24)
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	row.offset_left = -294
	row.offset_right = 294
	row.offset_top = -240
	row.offset_bottom = -60
	add_child(row)
	var defs := [
		["КАМПАНИЯ", "cyan", Callable(self, "_on_campaign")],
		["НАСТРОЙКИ", "amber", Callable(self, "_on_settings_tile")],
		["ВЫХОД", "red", Callable(self, "_on_quit")],
	]
	for def in defs:
		var accent: Color = ThemeLib.COLORS[def[1]]
		var tile := _make_tile(def[0], accent)
		row.add_child(tile)
		_tiles.append(tile)
		tile.pressed.connect(def[2])


func _make_tile(caption: String, accent: Color) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = Vector2(180, 180)
	tile.focus_mode = Control.FOCUS_ALL
	var normal := ThemeLib.panel_style(accent)
	normal.bg_color = Color("141722cc")
	var hot: StyleBoxFlat = normal.duplicate()
	hot.bg_color = Color("1d2130ee")
	hot.border_color = accent.lightened(.45)
	var down: StyleBoxFlat = hot.duplicate()
	down.bg_color = Color("0b0e17ee")
	down.border_color = accent.darkened(.3)
	tile.add_theme_stylebox_override("normal", normal)
	tile.add_theme_stylebox_override("hover", hot)
	tile.add_theme_stylebox_override("focus", hot)
	tile.add_theme_stylebox_override("pressed", down)
	var icon := _make_icon(caption)
	icon.position = Vector2(90, 66)
	tile.add_child(icon)
	var label := ThemeLib.label(caption, 16, accent)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	label.offset_top = -52
	label.offset_bottom = -20
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(label)
	return tile


func _make_icon(caption: String) -> Node2D:
	var root := Node2D.new()
	if caption == "КАМПАНИЯ":
		root.add_child(_poly(PackedVector2Array([
			Vector2(-18, -24), Vector2(26, 0), Vector2(-18, 24)]), ThemeLib.COLORS["cyan"]))
	elif caption == "НАСТРОЙКИ":
		var amber := ThemeLib.COLORS["amber"]
		root.add_child(_poly(PackedVector2Array([
			Vector2(-24, -24), Vector2(24, -24), Vector2(24, 24), Vector2(-24, 24)]), amber))
		root.add_child(_poly(PackedVector2Array([
			Vector2(-10, -10), Vector2(10, -10), Vector2(10, 10), Vector2(-10, 10)]),
			ThemeLib.COLORS["bg"]))
	else:
		var red := ThemeLib.COLORS["red"]
		root.add_child(_poly(PackedVector2Array([
			Vector2(-20, -26), Vector2(20, -26), Vector2(20, 26), Vector2(-20, 26)]), red))
		root.add_child(_poly(PackedVector2Array([
			Vector2(-11, -17), Vector2(11, -17), Vector2(11, 17), Vector2(-11, 17)]),
			ThemeLib.COLORS["bg"]))
		root.add_child(_poly(PackedVector2Array([
			Vector2(3, -2), Vector2(9, -2), Vector2(9, 4), Vector2(3, 4)]), red))
	return root


func _poly(points: PackedVector2Array, color: Color) -> Polygon2D:
	var node := Polygon2D.new()
	node.polygon = points
	node.color = color
	return node


func _build_corner() -> void:
	var corner := ThemeLib.label("godot-3d · v0.1", 12, ThemeLib.COLORS["dim"])
	corner.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	corner.offset_left = 16
	corner.offset_top = -34
	corner.offset_bottom = -14
	corner.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(corner)


func _build_settings() -> void:
	var center := CenterContainer.new()
	center.name = "SettingsOverlay"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.visible = false
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ThemeLib.panel_style(ThemeLib.COLORS["purple"]))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	box.custom_minimum_size = Vector2(520, 0)
	panel.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	var back := ThemeLib.neon_button("< НАЗАД", 14, ThemeLib.COLORS["purple"])
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(_hide_settings)
	_settings_back = back
	top.add_child(back)
	box.add_child(ThemeLib.title("НАСТРОЙКИ", 28, ThemeLib.COLORS["purple"]))
	var volume := HSlider.new()
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = 0.8
	volume.custom_minimum_size = Vector2(300, 28)
	var percent := ThemeLib.label("80%", 14, ThemeLib.COLORS["amber"])
	percent.custom_minimum_size = Vector2(72, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.add_child(ThemeLib.label("ГРОМКОСТЬ", 14, ThemeLib.COLORS["dim"]))
	row.add_child(volume)
	row.add_child(percent)
	box.add_child(row)
	var fullscreen := ThemeLib.neon_button("ПОЛНЫЙ ЭКРАН", 14, ThemeLib.COLORS["amber"])
	fullscreen.toggle_mode = true
	fullscreen.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	fullscreen.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(fullscreen)
	var parallax := HSlider.new()
	parallax.min_value = 0.0
	parallax.max_value = 100.0
	parallax.step = 5.0
	parallax.value = 100.0
	parallax.custom_minimum_size = Vector2(300, 28)
	var parallax_percent := ThemeLib.label("100%", 14, ThemeLib.COLORS["amber"])
	parallax_percent.custom_minimum_size = Vector2(72, 0)
	var parallax_row := HBoxContainer.new()
	parallax_row.add_theme_constant_override("separation", 16)
	parallax_row.add_child(ThemeLib.label("ПАРАЛЛАКС", 14, ThemeLib.COLORS["dim"]))
	parallax_row.add_child(parallax)
	parallax_row.add_child(parallax_percent)
	box.add_child(parallax_row)
	var stored := SettingsStore.read()
	volume.value = float(stored.get("volume", 0.8))
	percent.text = "%d%%" % roundi(volume.value * 100.0)
	parallax.value = float(stored.get("parallax", 100.0))
	parallax_percent.text = "%d%%" % roundi(parallax.value)
	var push := func() -> void:
		percent.text = "%d%%" % roundi(volume.value * 100.0)
		parallax_percent.text = "%d%%" % roundi(parallax.value)
		settings_changed.emit(volume.value, fullscreen.button_pressed, parallax.value)
	volume.value_changed.connect(func(_value: float) -> void: push.call())
	fullscreen.toggled.connect(func(_on: bool) -> void: push.call())
	parallax.value_changed.connect(func(_value: float) -> void: push.call())
	_settings_panel = center


func _on_campaign() -> void:
	start_campaign.emit()


func _on_settings_tile() -> void:
	_settings_panel.visible = true
	_settings_back.grab_focus()


func _hide_settings() -> void:
	_settings_panel.visible = false
	_tiles[1].grab_focus()


func _on_quit() -> void:
	quit_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and _settings_panel.visible:
		_hide_settings()
		get_viewport().set_input_as_handled()
