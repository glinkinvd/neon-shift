extends CanvasLayer

## In-game HUD. Built once in _ready(); update_state() only writes into
## cached nodes — never creates or frees children per frame.

const ThemeLib := preload("res://scripts/ui/ui_theme.gd")

const AMMO_SIZE := 48
const BAR_WIDTH := 200.0
const BAR_HEIGHT := 10.0

var _score: Label
var _combo: Label
var _guard: Label
var _exit: Label
var _level: Label
var _notice_panel: PanelContainer
var _notice: Label
var _dash: Label
var _ammo: Label
var _reload_box: VBoxContainer
var _reload_fill: ColorRect
var _weapon: Label
var _slots: Array[Label] = []
var _slot_active: StyleBoxFlat
var _slot_idle: StyleBoxFlat
var _crosshair: Control


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_left_top(root)
	_build_right_top(root)
	_build_top_center(root)
	_build_left_bottom(root)
	_build_right_center(root)
	_build_crosshair(root)


func _build_left_top(root: Control) -> void:
	var box := VBoxContainer.new()
	box.name = "ScoreBox"
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	box.offset_left = 20
	box.offset_top = 16
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	_score = ThemeLib.label("СЧЁТ 000000", 24, ThemeLib.COLORS["lime"])
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(_score)
	_combo = ThemeLib.label("КОМБО ×2", 24, ThemeLib.COLORS["pink"])
	_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_combo.visible = false
	box.add_child(_combo)


func _build_right_top(root: Control) -> void:
	var box := VBoxContainer.new()
	box.name = "GuardBox"
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	box.offset_left = -420
	box.offset_right = -20
	box.offset_top = 16
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	_guard = ThemeLib.label("ОХРАНА 0/0", 20, ThemeLib.COLORS["dim"])
	_guard.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_guard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_guard)
	_exit = ThemeLib.label("ШЛЮЗ ЗАКРЫТ", 20, ThemeLib.COLORS["red"])
	_exit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_exit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_exit)


func _build_top_center(root: Control) -> void:
	var box := VBoxContainer.new()
	box.name = "LevelBox"
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	box.offset_top = 12
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	_level = ThemeLib.label("", 14, ThemeLib.COLORS["dim"])
	box.add_child(_level)
	_notice_panel = PanelContainer.new()
	_notice_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_notice_panel.add_theme_stylebox_override("panel", ThemeLib.panel_style(ThemeLib.COLORS["amber"]))
	_notice_panel.visible = false
	_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_notice_panel)
	_notice = ThemeLib.label("", 20, ThemeLib.COLORS["amber"])
	_notice_panel.add_child(_notice)


func _build_left_bottom(root: Control) -> void:
	_dash = ThemeLib.label("РЫВОК [ПРОБЕЛ]", 16, ThemeLib.COLORS["lime"])
	_dash.name = "Dash"
	_dash.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_dash.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_dash.offset_left = 20
	_dash.offset_top = -46
	_dash.offset_bottom = -18
	_dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_dash)


func _build_right_center(root: Control) -> void:
	var box := VBoxContainer.new()
	box.name = "AmmoBox"
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	box.offset_left = -320
	box.offset_right = -24
	box.offset_top = -120
	box.offset_bottom = 120
	box.add_theme_constant_override("separation", 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	_ammo = ThemeLib.label("0/0", AMMO_SIZE, ThemeLib.COLORS["amber"])
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_ammo)
	_reload_box = VBoxContainer.new()
	_reload_box.add_theme_constant_override("separation", 6)
	_reload_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	_reload_box.visible = false
	box.add_child(_reload_box)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	_reload_box.add_child(bar)
	var back := ColorRect.new()
	back.color = Color("1d2130")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.add_child(back)
	_reload_fill = ColorRect.new()
	_reload_fill.color = ThemeLib.COLORS["lime"]
	_reload_fill.position = Vector2.ZERO
	_reload_fill.size = Vector2(0, BAR_HEIGHT)
	bar.add_child(_reload_fill)
	_reload_box.add_child(ThemeLib.label("ПЕРЕЗАРЯДКА", 14, ThemeLib.COLORS["lime"]))
	_weapon = ThemeLib.label("", 16, ThemeLib.COLORS["cyan"])
	_weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_weapon)
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 8)
	slots.size_flags_horizontal = Control.SIZE_SHRINK_END
	box.add_child(slots)
	_slot_active = ThemeLib.panel_style(ThemeLib.COLORS["amber"])
	_slot_active.content_margin_left = 10
	_slot_active.content_margin_right = 10
	_slot_active.content_margin_top = 6
	_slot_active.content_margin_bottom = 6
	_slot_idle = ThemeLib.panel_style(Color("3a4152"))
	_slot_idle.content_margin_left = 10
	_slot_idle.content_margin_right = 10
	_slot_idle.content_margin_top = 6
	_slot_idle.content_margin_bottom = 6
	for index in 3:
		var slot := PanelContainer.new()
		slot.add_theme_stylebox_override("panel", _slot_idle)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slots.add_child(slot)
		var digit := ThemeLib.label(str(index + 1), 14, ThemeLib.COLORS["dim"])
		slot.add_child(digit)
		_slots.append(digit)


func _build_crosshair(root: Control) -> void:
	_crosshair = Control.new()
	_crosshair.name = "Crosshair"
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.visible = false
	root.add_child(_crosshair)
	var pink := ThemeLib.COLORS["pink"]
	for offset in [
		[Vector2(-1, -20), Vector2(2, 10)],
		[Vector2(-1, 10), Vector2(2, 10)],
		[Vector2(-20, -1), Vector2(10, 2)],
		[Vector2(10, -1), Vector2(10, 2)],
	]:
		var tick := ColorRect.new()
		tick.color = pink
		tick.position = offset[0]
		tick.size = offset[1]
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(tick)
	var dot := ColorRect.new()
	dot.color = pink
	dot.position = Vector2(-2, -2)
	dot.size = Vector2(4, 4)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.add_child(dot)


func update_state(state: Dictionary) -> void:
	var blink := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 2.2)
	_score.text = "СЧЁТ %06d" % int(state.get("score", 0))
	var combo := int(state.get("combo", 1))
	_combo.visible = combo > 1
	if _combo.visible:
		_combo.text = "КОМБО ×%d" % combo
		_combo.modulate = Color(1, 1, 1, lerpf(.55, 1.0, blink))
	_guard.text = "ОХРАНА %d/%d" % [int(state.get("remaining", 0)), int(state.get("total", 0))]
	if bool(state.get("exit_open", false)):
		_exit.text = "ШЛЮЗ ОТКРЫТ — К ВЫХОДУ"
		_exit.add_theme_color_override("font_color", ThemeLib.COLORS["lime"])
		_exit.modulate = Color(1, 1, 1, lerpf(.6, 1.0, blink))
	else:
		_exit.text = "ШЛЮЗ ЗАКРЫТ"
		_exit.add_theme_color_override("font_color", ThemeLib.COLORS["red"])
		_exit.modulate = Color.WHITE
	_level.text = str(state.get("level_name", ""))
	var notice: String = state.get("notice", "")
	_notice_panel.visible = notice != ""
	_notice.text = notice
	var dash_ready := bool(state.get("dash_ready", false))
	_dash.add_theme_color_override(
		"font_color", ThemeLib.COLORS["lime"] if dash_ready else Color("444444"))
	var playing := int(state.get("mode", 0)) == 1
	_crosshair.visible = playing
	var loaded := int(state.get("loaded", 0))
	var reserve := int(state.get("reserve", 0))
	var capacity := int(state.get("capacity", 0))
	var reloading := bool(state.get("reloading", false))
	_reload_box.visible = reloading
	_ammo.visible = not reloading
	if reloading:
		var progress: float = clampf(state.get("reload_progress", 0.0), 0.0, 1.0)
		_reload_fill.size = Vector2(BAR_WIDTH * progress, BAR_HEIGHT)
	elif loaded == 0 and reserve == 0:
		_ammo.text = "НЕТ ПАТРОНОВ"
		_ammo.add_theme_color_override("font_color", ThemeLib.COLORS["red"])
	else:
		_ammo.text = "%d/%d" % [loaded, capacity]
		_ammo.add_theme_color_override("font_color", ThemeLib.COLORS["amber"])
	_weapon.text = str(state.get("weapon_name", ""))
	var index := clampi(int(state.get("weapon_index", 0)), 0, 2)
	for slot in range(_slots.size()):
		var panel := _slots[slot].get_parent() as PanelContainer
		var active := slot == index
		panel.add_theme_stylebox_override("panel", _slot_active if active else _slot_idle)
		_slots[slot].add_theme_color_override(
			"font_color", ThemeLib.COLORS["amber"] if active else ThemeLib.COLORS["dim"])
