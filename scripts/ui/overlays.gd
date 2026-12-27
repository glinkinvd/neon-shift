extends CanvasLayer

## Full-screen overlays: pause, death, victory and the settings panel.
## Panel visibility is driven by show_pause()/sync_state(); the game
## reads visible_panel and reacts to the request signals only.

signal resume_requested
signal restart_requested
signal menu_requested
signal settings_changed(volume: float, fullscreen: bool, parallax: float)

const ThemeLib := preload("res://scripts/ui/ui_theme.gd")

var _panel := ""
var _last_state := {}

var _dim: ColorRect
var _dialog: Control
var _pause_box: VBoxContainer
var _dead_box: VBoxContainer
var _dead_score: Label
var _pause_first: Button
var _dead_first: Button
var _settings_overlay: CenterContainer
var _settings_first: Button
var _volume: HSlider
var _percent: Label
var _parallax: HSlider
var _parallax_percent: Label
var _fullscreen: Button
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _bars_pos := 0.0
var _root: Control
var _warmup_until := 0
var _warmup_done := false

const BAR_ASPECT := 21.0 / 9.0
const BAR_TIME := 0.25


func _ready() -> void:
	layer = 20
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_root = root
	_dim = ColorRect.new()
	_dim.color = Color("05060a", .48)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_dim)
	_build_bars(root)
	_build_dialog(root)
	_build_settings(root)
	# UI warm-up: draw every overlay once almost fully transparent, so the
	# canvas shaders compile and the fonts rasterize at spawn instead of
	# on the first pause or death screen. Time-based, because the first
	# render lands ~0.8 s after launch.
	_root.modulate = Color(1.0, 1.0, 1.0, 0.003)
	_dim.visible = true
	_dialog.visible = true
	_settings_overlay.visible = true
	_warmup_until = Time.get_ticks_msec() + 2000


## Cinematic letterbox: while any overlay is shown the game view crops
## to 21:9 via black bars sliding in from top and bottom.
func _build_bars(root: Control) -> void:
	_bar_top = ColorRect.new()
	_bar_top.name = "BarTop"
	_bar_top.color = Color.BLACK
	_bar_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bar_top)
	_bar_bottom = ColorRect.new()
	_bar_bottom.name = "BarBottom"
	_bar_bottom.color = Color.BLACK
	_bar_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bar_bottom)


func _process(delta: float) -> void:
	if not _warmup_done:
		if Time.get_ticks_msec() < _warmup_until:
			return
		_warmup_done = true
		_root.modulate = Color.WHITE
		_dim.visible = _panel != ""
		_dialog.visible = _panel != ""
		_settings_overlay.visible = _panel == "settings"
	var size := _dim.size
	var target := maxf(0.0, (size.y - size.x / BAR_ASPECT) * 0.5)
	var direction := delta / BAR_TIME if _panel != "" else -delta / BAR_TIME
	_bars_pos = clampf(_bars_pos + direction, 0.0, 1.0)
	var height := target * smoothstep(0.0, 1.0, _bars_pos)
	_bar_top.offset_bottom = height
	_bar_bottom.offset_top = -height


var visible_panel: String:
	get:
		return _panel


func _build_dialog(root: Control) -> void:
	_dialog = Control.new()
	_dialog.name = "Dialog"
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialog.visible = false
	root.add_child(_dialog)
	_pause_box = _make_box("ПАУЗА", [
		["ПРОДОЛЖИТЬ", Callable(self, "_on_resume")],
		["ЗАНОВО", Callable(self, "_on_restart")],
		["НАСТРОЙКИ", Callable(self, "_show_settings")],
		["В МЕНЮ", Callable(self, "_on_menu")],
	])
	_dialog.add_child(_pause_box)
	_dead_box = _make_box("GAME OVER", [
		["ЗАНОВО", Callable(self, "_on_restart")],
		["В МЕНЮ", Callable(self, "_on_menu")],
	], ThemeLib.COLORS["red"])
	_dialog.add_child(_dead_box)
	_dead_score = _dead_box.get_node("Score") as Label
	_dead_first = _first_button(_dead_box)
	_pause_first = _first_button(_pause_box)


func _make_box(heading: String, buttons: Array, score_color: Color = Color.TRANSPARENT) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = heading
	box.add_theme_constant_override("separation", 8)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	var title := ThemeLib.sans_label(heading, 56, Color.WHITE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(title)
	var subtitle := ThemeLib.sans_label("", 15, ThemeLib.COLORS["dim"])
	subtitle.name = "Subtitle"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(subtitle)
	if score_color != Color.TRANSPARENT:
		var score := ThemeLib.sans_label("СЧЁТ 000000", 26, score_color)
		score.name = "Score"
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(score)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 26
	box.add_child(spacer)
	var column := VBoxContainer.new()
	column.name = "Buttons"
	column.add_theme_constant_override("separation", 4)
	box.add_child(column)
	for def in buttons:
		var button := ThemeLib.text_button(def[0], 32)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.pressed.connect(def[1])
		column.add_child(button)
	return box


## Anchor a dialog column to the left screen edge, vertically centred.
func _place(box: Control) -> void:
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 56)


func _first_button(box: VBoxContainer) -> Button:
	var column: VBoxContainer = box.get_node("Buttons")
	return column.get_child(0) as Button


func _subtitle(box: VBoxContainer, text: String) -> void:
	(box.get_node("Subtitle") as Label).text = text


func _build_settings(root: Control) -> void:
	_settings_overlay = CenterContainer.new()
	_settings_overlay.name = "SettingsOverlay"
	_settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_overlay.visible = false
	root.add_child(_settings_overlay)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", ThemeLib.subtle_panel_style())
	_settings_overlay.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	box.custom_minimum_size = Vector2(560, 0)
	panel.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	var back := ThemeLib.text_button("< НАЗАД", 16)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(show_pause_from_settings)
	_settings_first = back
	top.add_child(back)
	box.add_child(ThemeLib.sans_label("НАСТРОЙКИ", 28, Color.WHITE))
	var volume_row := HBoxContainer.new()
	volume_row.add_theme_constant_override("separation", 16)
	box.add_child(volume_row)
	volume_row.add_child(ThemeLib.sans_label("ГРОМКОСТЬ", 14, ThemeLib.COLORS["dim"]))
	_volume = HSlider.new()
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.value = 0.8
	_volume.custom_minimum_size = Vector2(300, 28)
	volume_row.add_child(_volume)
	_percent = ThemeLib.sans_label("80%", 14, ThemeLib.COLORS["amber"])
	_percent.custom_minimum_size = Vector2(72, 0)
	volume_row.add_child(_percent)
	_fullscreen = ThemeLib.text_button("ПОЛНЫЙ ЭКРАН", 16)
	_fullscreen.toggle_mode = true
	_fullscreen.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(_fullscreen)
	var parallax_row := HBoxContainer.new()
	parallax_row.add_theme_constant_override("separation", 16)
	box.add_child(parallax_row)
	parallax_row.add_child(ThemeLib.sans_label("ПАРАЛЛАКС", 14, ThemeLib.COLORS["dim"]))
	_parallax = HSlider.new()
	_parallax.min_value = 0.0
	_parallax.max_value = 100.0
	_parallax.step = 5.0
	_parallax.value = 100.0
	_parallax.custom_minimum_size = Vector2(300, 28)
	parallax_row.add_child(_parallax)
	_parallax_percent = ThemeLib.sans_label("100%", 14, ThemeLib.COLORS["amber"])
	_parallax_percent.custom_minimum_size = Vector2(72, 0)
	parallax_row.add_child(_parallax_percent)
	var push_all := func() -> void:
		_percent.text = "%d%%" % roundi(_volume.value * 100.0)
		_parallax_percent.text = "%d%%" % roundi(_parallax.value)
		settings_changed.emit(_volume.value, _fullscreen.button_pressed, _parallax.value)
	_volume.value_changed.connect(func(_value: float) -> void: push_all.call())
	_fullscreen.toggled.connect(func(_on: bool) -> void: push_all.call())
	_parallax.value_changed.connect(func(_value: float) -> void: push_all.call())


## Fill the controls from the stored settings without emitting
## signals — used once at session start.
func apply_settings(settings: Dictionary) -> void:
	_volume.set_value_no_signal(float(settings.get("volume", 0.8)))
	_percent.text = "%d%%" % roundi(_volume.value * 100.0)
	_fullscreen.set_pressed_no_signal(bool(settings.get("fullscreen", false)))
	_parallax.set_value_no_signal(float(settings.get("parallax", 0.0)))
	_parallax_percent.text = "%d%%" % roundi(_parallax.value)


func show_pause() -> void:
	_panel = "pause"
	_dim.visible = true
	_dialog.visible = true
	_settings_overlay.visible = false
	_pause_box.visible = true
	_dead_box.visible = false
	_subtitle(_pause_box, "")
	_place(_pause_box)
	get_viewport().gui_release_focus()


func hide_all() -> void:
	_panel = ""
	_dim.visible = false
	_dialog.visible = false
	_settings_overlay.visible = false


func sync_state(state: Dictionary) -> void:
	_last_state = state.duplicate()
	var mode := int(state.get("mode", 0))
	if mode == 3:
		_show_dead()
	elif mode == 1 and _panel == "dead":
		hide_all()


func _show_dead() -> void:
	if _panel != "dead":
		_panel = "dead"
		_dim.visible = true
		_dialog.visible = true
		_settings_overlay.visible = false
		_pause_box.visible = false
		_dead_box.visible = true
		_subtitle(_dead_box, "")
		_dead_score.text = "СЧЁТ %06d" % int(_last_state.get("score", 0))
		_place(_dead_box)
		get_viewport().gui_release_focus()


func _show_settings() -> void:
	_panel = "settings"
	_dialog.visible = false
	_settings_overlay.visible = true
	_dim.visible = true
	get_viewport().gui_release_focus()


## Esc from the in-pause settings screen: back to the pause menu.
func show_pause_from_settings() -> void:
	_settings_overlay.visible = false
	_dialog.visible = true
	_panel = "pause"
	_place(_pause_box)
	get_viewport().gui_release_focus()


func _on_resume() -> void:
	resume_requested.emit()


func _on_restart() -> void:
	restart_requested.emit()


func _on_menu() -> void:
	menu_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("confirm") and _panel == "dead":
		restart_requested.emit()
		get_viewport().set_input_as_handled()
		return
	# Highlight follows the mouse; keyboard navigation only wakes up on
	# the first arrow press, so nothing glows until the user asks for it.
	var target := _focus_target()
	if target == null or _panel == "":
		return
	if event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down") \
			or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		var current := get_viewport().gui_get_focus_owner()
		if current == null or not current.is_visible_in_tree():
			target.grab_focus.call_deferred()
			get_viewport().set_input_as_handled()


func _focus_target() -> Control:
	match _panel:
		"pause":
			return _pause_first
		"dead":
			return _dead_first
		"settings":
			return _settings_first
	return null
