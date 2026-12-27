extends CanvasLayer

## Minimal HUD: a weapon card block top-left (icons, dim slot digits,
## ammo below), score top-right, crosshair, a one-shot dash hint and
## small notices. Built once in _ready(); update_state() only writes
## into cached nodes — never creates or frees children per frame.

const ThemeLib := preload("res://scripts/ui/ui_theme.gd")
const Weapons := preload("res://scripts/weapons.gd")

const SLOT_SIZE := 62.0
const SLOT_MARGIN := 4.0
const NAME_TIME := 3.0
const RELOAD_BAR_WIDTH := 120.0
const RELOAD_BAR_HEIGHT := 5.0
const HINT_TIME := 4.0
const IDLE_TINT := Color(0.5, 0.53, 0.6, 0.55)
const WEAPON_FILES := {
	"glock": "w_glock.png", "mossberg": "w_mossberg.png", "p90": "w_p90.png",
}
## The aikido ladder, lowest rank first: icons stay gray until picked.
const CARD_ORDER := ["blue", "yellow", "orange", "black"]
const CARD_ICON := Vector2(36, 24)
const CURSOR_SIZE := 32
const CURSOR_COLOR := Color("f34e91")

var _tokens: Label
var _floor_label: Label
var _room_label: Label
var _card_icons: Array[TextureRect] = []
var _card_cache: Dictionary = {}
var _ammo: Label
var _weapon_name: Label
var _last_weapon := ""
var _name_start := -1
var _reload_box: VBoxContainer
var _reload_fill: ColorRect
var _panels: Array[Panel] = []
var _icons: Array[TextureRect] = []
var _digits: Array[Label] = []
var _icon_cache: Dictionary = {}
var _slot_styles: Dictionary = {}
var _notice: Label
var _hint: Label
var _hint_start := 0
var _hint_running := false
var _hint_seen_reset := false
var _cursor: ImageTexture
var _cursor_mode := -1


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_weapon_block(root)
	_build_wallet(root)
	_build_floor(root)
	_build_notice(root)
	_build_hint(root)


## Floor indicator top-centre with the current room under it.
func _build_floor(root: Control) -> void:
	_floor_label = ThemeLib.sans_label("ЭТАЖ 3", 16, Color(1, 1, 1, 0.8))
	_floor_label.name = "Floor"
	_floor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_floor_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_floor_label.offset_top = 16
	_floor_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_floor_label)
	_room_label = ThemeLib.sans_label("", 12, ThemeLib.COLORS["dim"])
	_room_label.name = "Room"
	_room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Full-width strip: the text is centered by alignment, so any room name
	# stays under the floor number (a centered-anchor label built with empty
	# text grows rightward from the screen center instead).
	_room_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_room_label.offset_top = 38
	_room_label.offset_bottom = 58
	_room_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_room_label)


## The card texture in both states: gray (desaturated) until the card is
## picked, full color after. Built once per state and cached.
func _card_texture(kind: String, taken: bool) -> Texture2D:
	var key := "%s_%s" % [kind, "on" if taken else "off"]
	if _card_cache.has(key):
		return _card_cache[key]
	var source := load("res://assets/office/props/keycard_%s.png" % kind) as Texture2D
	if taken or source == null:
		_card_cache[key] = source
		return source
	var image := source.get_image()
	# Unpicked: desaturated AND dimmed, so even the black card visibly
	# "lights up" when taken.
	image.adjust_bcs(0.65, 1.0, 0.0)
	var gray := ImageTexture.create_from_image(image)
	_card_cache[key] = gray
	return gray


## Top-right block: the token counter (the currency of the run) with the
## four card icons under it.
func _build_wallet(root: Control) -> void:
	var box := VBoxContainer.new()
	box.name = "WalletBox"
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	box.offset_left = -280
	box.offset_right = -22
	box.offset_top = 14
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	_tokens = ThemeLib.sans_label("ТОКЕНЫ 000", 26, ThemeLib.COLORS["amber"])
	_tokens.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(_tokens)
	var cards := HBoxContainer.new()
	cards.name = "Cards"
	cards.alignment = BoxContainer.ALIGNMENT_END
	cards.add_theme_constant_override("separation", 8)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(cards)
	for kind in CARD_ORDER:
		var icon := TextureRect.new()
		icon.name = "Card_%s" % kind
		icon.custom_minimum_size = CARD_ICON
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = _card_texture(kind, false)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cards.add_child(icon)
		_card_icons.append(icon)


func _slot_style(selected: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(10)
	style.bg_color = Color("10131cd0") if selected else Color("0c0f16aa")
	if selected:
		style.border_width_left = 2
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 2
		style.border_color = ThemeLib.COLORS["orange"]
	return style


## The baked weapon canvases carry transparent side padding; cropping
## to the opaque rect makes the gun itself fill the slot.
## The baked weapon canvases carry transparent side padding; cropping
## to the opaque rect makes the gun itself fill the slot. Cached: this
## runs per frame while slots follow the owned-weapon list.
func _icon_texture(file: String) -> Texture2D:
	if _icon_cache.has(file):
		return _icon_cache[file]
	var source := load("res://assets/sprites/" + file) as Texture2D
	var image := source.get_image()
	if image == null:
		return source
	var rect := image.get_used_rect()
	if rect.size.x <= 0 or rect.size.y <= 0:
		return source
	var atlas := AtlasTexture.new()
	atlas.atlas = source
	atlas.region = Rect2(rect)
	_icon_cache[file] = atlas
	return atlas


func _build_weapon_block(root: Control) -> void:
	var box := VBoxContainer.new()
	box.name = "WeaponBox"
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	box.offset_left = 18
	box.offset_top = 14
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	# Cached once: update_state() must not allocate StyleBoxes per frame.
	_slot_styles = {true: _slot_style(true), false: _slot_style(false)}
	for index in 3:
		var slot := Control.new()
		slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(slot)
		var panel := Panel.new()
		panel.name = "Panel"
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panel.add_theme_stylebox_override("panel", _slot_styles[index == 0])
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(panel)
		_panels.append(panel)
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.texture = null
		icon.visible = false
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = SLOT_MARGIN
		icon.offset_top = SLOT_MARGIN
		icon.offset_right = -SLOT_MARGIN
		icon.offset_bottom = -SLOT_MARGIN
		icon.modulate = Color.WHITE
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(icon)
		_icons.append(icon)
		var digit := ThemeLib.sans_label(str(index + 1), 12, Color("9fdcea", .6))
		digit.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		digit.offset_left = -18
		digit.offset_right = -4
		digit.offset_top = 1
		digit.offset_bottom = 15
		digit.mouse_filter = Control.MOUSE_FILTER_IGNORE
		digit.visible = false
		slot.add_child(digit)
		_digits.append(digit)
	_ammo = ThemeLib.sans_label("10 / 12", 22, Color.WHITE)
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(_ammo)
	_weapon_name = ThemeLib.sans_label("", 15, Color(1, 1, 1, 0.85))
	_weapon_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_weapon_name.visible = false
	box.add_child(_weapon_name)
	_reload_box = VBoxContainer.new()
	_reload_box.add_theme_constant_override("separation", 4)
	_reload_box.visible = false
	_reload_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_reload_box)
	_reload_box.add_child(ThemeLib.sans_label("ПЕРЕЗАРЯДКА", 12, ThemeLib.COLORS["orange"]))
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(RELOAD_BAR_WIDTH, RELOAD_BAR_HEIGHT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_box.add_child(bar)
	var back := ColorRect.new()
	back.color = Color("1d2130")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(back)
	_reload_fill = ColorRect.new()
	_reload_fill.color = ThemeLib.COLORS["orange"]
	_reload_fill.position = Vector2.ZERO
	_reload_fill.size = Vector2(0, RELOAD_BAR_HEIGHT)
	_reload_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_reload_fill)


func _build_notice(root: Control) -> void:
	_notice = ThemeLib.sans_label("", 16, ThemeLib.COLORS["amber"])
	_notice.name = "Notice"
	_notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_notice.offset_top = 16
	_notice.offset_bottom = 40
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.visible = false
	root.add_child(_notice)


func _build_hint(root: Control) -> void:
	_hint = ThemeLib.sans_label("РЫВОК — ПРОБЕЛ", 16, ThemeLib.COLORS["dim"])
	_hint.name = "DashHint"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.offset_left = 20
	_hint.offset_top = -46
	_hint.offset_bottom = -20
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.visible = false
	root.add_child(_hint)


## In play the pink crosshair becomes the actual mouse cursor — a
## hardware cursor with the hotspot at its centre, so it sits exactly
## on the aim point the sim receives. Any other mode restores the
## system arrow (menus, pause).
func _update_cursor(mode: int) -> void:
	if mode == _cursor_mode:
		return
	_cursor_mode = mode
	if mode == 1:
		Input.set_custom_mouse_cursor(
			_crosshair_texture(), Input.CURSOR_ARROW,
			Vector2(CURSOR_SIZE * 0.5, CURSOR_SIZE * 0.5))
	else:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)


func _crosshair_texture() -> ImageTexture:
	if _cursor != null:
		return _cursor
	var image := Image.create_empty(CURSOR_SIZE, CURSOR_SIZE, false, Image.FORMAT_RGBA8)
	var half := CURSOR_SIZE / 2
	var rects: Array[Rect2i] = [
		Rect2i(half - 1, 1, 2, 10),         # top tick
		Rect2i(half - 1, half + 5, 2, 10),  # bottom tick
		Rect2i(1, half - 1, 10, 2),         # left tick
		Rect2i(half + 5, half - 1, 10, 2),  # right tick
		Rect2i(half - 2, half - 2, 4, 4),   # centre dot
	]
	for rect in rects:
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				image.set_pixel(x, y, CURSOR_COLOR)
	_cursor = ImageTexture.create_from_image(image)
	return _cursor


func update_state(state: Dictionary) -> void:
	var mode := int(state.get("mode", 0))
	var floor_number := int(state.get("floor", 0))
	if floor_number > 0:
		_floor_label.text = "ЭТАЖ %d" % floor_number
	var room := String(state.get("room", ""))
	_room_label.text = room
	_room_label.visible = room != ""
	var cards: Dictionary = state.get("cards", {})
	for slot in _card_icons.size():
		_card_icons[slot].texture = _card_texture(String(CARD_ORDER[slot]),
			bool(cards.get(String(CARD_ORDER[slot]), false)))
	_tokens.text = "ТОКЕНЫ %03d" % int(state.get("tokens", 0))
	# Slots follow the OWNED-weapon order: the shotgun is slot 1, purchases
	# take the next slots, and slots that do not exist yet are not drawn.
	var owned: Array = state.get("owned", ["mossberg"])
	var weapon := String(state.get("weapon", "mossberg"))
	var selected_slot := owned.find(weapon)
	if selected_slot < 0:
		selected_slot = 0
	if weapon != _last_weapon:
		if _last_weapon != "":
			_weapon_name.text = str(Weapons.NAMES.get(weapon, weapon))
			_weapon_name.visible = true
			_name_start = Time.get_ticks_msec()
		_last_weapon = weapon
	for slot in 3:
		var has := slot < owned.size()
		_panels[slot].visible = has
		_icons[slot].visible = has
		_digits[slot].visible = has
		if has:
			var id := String(owned[slot])
			var is_selected := slot == selected_slot
			_panels[slot].add_theme_stylebox_override("panel", _slot_styles[is_selected])
			_icons[slot].texture = _icon_texture(WEAPON_FILES[id])
			_icons[slot].modulate = Color.WHITE if is_selected else IDLE_TINT
			_digits[slot].text = str(slot + 1)
	var loaded := int(state.get("loaded", 0))
	var reserve := int(state.get("reserve", 0))
	var capacity := int(state.get("capacity", 0))
	var reloading := bool(state.get("reloading", false))
	_reload_box.visible = reloading
	if reloading:
		var progress: float = clampf(state.get("reload_progress", 0.0), 0.0, 1.0)
		_reload_fill.size = Vector2(RELOAD_BAR_WIDTH * progress, RELOAD_BAR_HEIGHT)
	if loaded == 0 and reserve == 0 and not reloading:
		_ammo.text = "0 / %d" % capacity
		_ammo.add_theme_color_override("font_color", ThemeLib.COLORS["red"])
	else:
		_ammo.text = "%d / %d" % [loaded, capacity]
		_ammo.add_theme_color_override("font_color", Color.WHITE)
	var notice: String = state.get("notice", "")
	_notice.visible = notice != ""
	_notice.text = notice
	_update_cursor(mode)
	_tick_hint(mode)
	if _name_start >= 0:
		var elapsed := (Time.get_ticks_msec() - _name_start) / 1000.0
		_weapon_name.modulate.a = clampf((NAME_TIME - elapsed) / 0.4, 0.0, 1.0)
		_weapon_name.visible = _weapon_name.modulate.a > 0.02


## The dash hint shows once per level start and dissolves away.
func _tick_hint(mode: int) -> void:
	if mode == 0:
		_hint_seen_reset = false
		_hint_running = false
		_hint.visible = false
		return
	if mode == 1 and not _hint_seen_reset:
		_hint_seen_reset = true
		_hint_running = true
		_hint_start = Time.get_ticks_msec()
	if not _hint_running:
		return
	var elapsed: float = (Time.get_ticks_msec() - _hint_start) / 1000.0
	_hint.modulate.a = clampf((HINT_TIME - elapsed) / 1.2, 0.0, 1.0)
	_hint.visible = _hint.modulate.a > 0.02
	if elapsed >= HINT_TIME:
		_hint_running = false
		_hint.visible = false
