extends CanvasLayer

## Full-screen overlays: pause, death, victory and the settings panel.
## Panel visibility is driven by show_pause()/sync_state(); the game
## reads visible_panel and reacts to the request signals only.

signal resume_requested
signal restart_requested
signal menu_requested
signal settings_changed(volume: float, fullscreen: bool)

const ThemeLib := preload("res://scripts/ui/ui_theme.gd")

var _panel := ""
var _last_state := {}

var _dim: ColorRect
var _dialog: CenterContainer
var _dialog_panel: PanelContainer
var _pause_box: VBoxContainer
var _dead_box: VBoxContainer
var _done_box: VBoxContainer
var _dead_score: Label
var _done_score: Label
var _pause_first: Button
var _dead_first: Button
var _done_first: Button
var _settings_overlay: CenterContainer
var _settings_first: Button
var _volume: HSlider
var _percent: Label
var _fullscreen: Button
var _pause_style: StyleBoxFlat
var _dead_style: StyleBoxFlat
var _done_style: StyleBoxFlat


func _ready() -> void:
	layer = 20
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_dim = ColorRect.new()
	_dim.color = Color("05060a", .48)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_dim)
	_build_dialog(root)
	_build_settings(root)


var visible_panel: String:
	get:
		return _panel


func _build_dialog(root: Control) -> void:
	_dialog = CenterContainer.new()
	_dialog.name = "Dialog"
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialog.visible = false
	root.add_child(_dialog)
	_dialog_panel = PanelContainer.new()
	_dialog_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialog.add_child(_dialog_panel)
	var cyan: Color = ThemeLib.COLORS["cyan"]
	var red: Color = ThemeLib.COLORS["red"]
	var lime: Color = ThemeLib.COLORS["lime"]
	_pause_style = ThemeLib.panel_style(cyan)
	_dead_style = ThemeLib.panel_style(red)
	_done_style = ThemeLib.panel_style(lime)
	_pause_box = _make_box("ПАУЗА", cyan, [
		["ПРОДОЛЖИТЬ", cyan, Callable(self, "_on_resume")],
		["ЗАНОВО", ThemeLib.COLORS["amber"], Callable(self, "_on_restart")],
		["НАСТРОЙКИ", ThemeLib.COLORS["purple"], Callable(self, "_show_settings")],
		["В МЕНЮ", red, Callable(self, "_on_menu")],
	])
	_dialog_panel.add_child(_pause_box)
	_dead_box = _make_box("ТЫ ПАЛ", red, [
		["ЗАНОВО", ThemeLib.COLORS["amber"], Callable(self, "_on_restart")],
		["В МЕНЮ", red, Callable(self, "_on_menu")],
	])
	_dialog_panel.add_child(_dead_box)
	_done_box = _make_box("СЕКТОР ЗАЧИЩЕН", lime, [
		["ЗАНОВО", ThemeLib.COLORS["amber"], Callable(self, "_on_restart")],
		["В МЕНЮ", red, Callable(self, "_on_menu")],
	])
	_dialog_panel.add_child(_done_box)
	var score_boxes := [[_dead_box, red], [_done_box, lime]]
	for entry in score_boxes:
		var box: VBoxContainer = entry[0]
		var label := ThemeLib.label("СЧЁТ 000000", 20, entry[1])
		box.add_child(label)
		if box == _dead_box:
			_dead_score = label
			_dead_first = _first_button(box)
		else:
			_done_score = label
			_done_first = _first_button(box)
	_pause_first = _first_button(_pause_box)


func _make_box(heading: String, accent: Color, buttons: Array) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = heading
	box.add_theme_constant_override("separation", 22)
	box.custom_minimum_size = Vector2(560, 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(ThemeLib.title(heading, 40, accent))
	var subtitle := ThemeLib.label("", 14, ThemeLib.COLORS["dim"])
	subtitle.name = "Subtitle"
	box.add_child(subtitle)
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	for def in buttons:
		var button := ThemeLib.neon_button(def[0], 16, def[1])
		button.pressed.connect(def[2])
		row.add_child(button)
	return box


func _first_button(box: VBoxContainer) -> Button:
	var row: HBoxContainer = box.get_node("Buttons")
	return row.get_child(0) as Button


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
	panel.add_theme_stylebox_override("panel", ThemeLib.panel_style(ThemeLib.COLORS["purple"]))
	_settings_overlay.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	box.custom_minimum_size = Vector2(560, 0)
	panel.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	var back := ThemeLib.neon_button("< НАЗАД", 14, ThemeLib.COLORS["purple"])
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(_show_pause_from_settings)
	_settings_first = back
	top.add_child(back)
	box.add_child(ThemeLib.title("НАСТРОЙКИ", 28, ThemeLib.COLORS["purple"]))
	var volume_row := HBoxContainer.new()
	volume_row.add_theme_constant_override("separation", 16)
	box.add_child(volume_row)
	volume_row.add_child(ThemeLib.label("ГРОМКОСТЬ", 14, ThemeLib.COLORS["dim"]))
	_volume = HSlider.new()
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.value = 0.8
	_volume.custom_minimum_size = Vector2(300, 28)
	volume_row.add_child(_volume)
	_percent = ThemeLib.label("80%", 14, ThemeLib.COLORS["amber"])
	_percent.custom_minimum_size = Vector2(72, 0)
	volume_row.add_child(_percent)
	_fullscreen = ThemeLib.neon_button("ПОЛНЫЙ ЭКРАН", 14, ThemeLib.COLORS["amber"])
	_fullscreen.toggle_mode = true
	_fullscreen.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(_fullscreen)
	var push := func() -> void:
		_percent.text = "%d%%" % roundi(_volume.value * 100.0)
		settings_changed.emit(_volume.value, _fullscreen.button_pressed)
	_volume.value_changed.connect(func(_value: float) -> void: push.call())
	_fullscreen.toggled.connect(func(_on: bool) -> void: push.call())


func show_pause() -> void:
	_panel = "pause"
	_dim.visible = true
	_dialog.visible = true
	_settings_overlay.visible = false
	_dialog_panel.add_theme_stylebox_override("panel", _pause_style)
	_pause_box.visible = true
	_dead_box.visible = false
	_done_box.visible = false
	_subtitle(_pause_box, "")
	_pause_first.grab_focus.call_deferred()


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
	elif mode == 4:
		_show_done()
	elif mode == 1 and _panel in ["dead", "done"]:
		hide_all()


func _show_dead() -> void:
	if _panel != "dead":
		_panel = "dead"
		_dim.visible = true
		_dialog.visible = true
		_settings_overlay.visible = false
		_dialog_panel.add_theme_stylebox_override("panel", _dead_style)
		_pause_box.visible = false
		_dead_box.visible = true
		_done_box.visible = false
		_subtitle(_dead_box, str(_last_state.get("stage_name", "")))
		_dead_score.text = "СЧЁТ %06d" % int(_last_state.get("score", 0))
		_dead_first.grab_focus.call_deferred()


func _show_done() -> void:
	if _panel != "done":
		_panel = "done"
		_dim.visible = true
		_dialog.visible = true
		_settings_overlay.visible = false
		_dialog_panel.add_theme_stylebox_override("panel", _done_style)
		_pause_box.visible = false
		_dead_box.visible = false
		_done_box.visible = true
		_subtitle(_done_box, str(_last_state.get("stage_name", "")))
		_done_score.text = "СЧЁТ %06d" % int(_last_state.get("score", 0))
		_done_first.grab_focus.call_deferred()


func _show_settings() -> void:
	_panel = "settings"
	_dialog.visible = false
	_settings_overlay.visible = true
	_dim.visible = true
	_settings_first.grab_focus.call_deferred()


func _show_pause_from_settings() -> void:
	_settings_overlay.visible = false
	_dialog.visible = true
	_panel = "pause"
	_dialog_panel.add_theme_stylebox_override("panel", _pause_style)
	_pause_first.grab_focus.call_deferred()


func _on_resume() -> void:
	resume_requested.emit()


func _on_restart() -> void:
	restart_requested.emit()


func _on_menu() -> void:
	menu_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and _panel == "pause":
		resume_requested.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("confirm") and _panel in ["dead", "done"]:
		restart_requested.emit()
		get_viewport().set_input_as_handled()
