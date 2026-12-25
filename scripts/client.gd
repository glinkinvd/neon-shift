extends Control

const Network = preload("res://scripts/network.gd")
const Match = preload("res://scripts/match.gd")
const Arena = preload("res://scripts/arena.gd")
const Sound = preload("res://scripts/sound.gd")
const LIME := Color("#c9ff36")
const WHITE := Color("#f0eee9")
const MUTED := Color("#a3a3af")
const PINK := Color("#f45a9b")
const LINE := Color("#30313a")
const GAME := Rect2(32, 153, 900, 510)
const SIDE := Rect2(951, 153, 297, 570)
const CONFIG := "user://neon-shift.cfg"

var network: Network
var arena: Arena
var audio: Sound
var face: Font
var bold: Font
var mono: Font
var primary: Button
var status: Button
var sound_button: Button
var network_button: Button
var address: LineEdit
var art: Texture2D
var state: Dictionary = {}
var record := 0
var sound_on := false
var auto_start := false
var connection_message := "Локальная игра или подключение по адресу"
var _mouse_aim := false
var _fire_held := false
var _aim := -PI / 2.0
var _save := ConfigFile.new()


func _init(transport: Network) -> void:
	network = transport


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	face = _font(["Segoe UI", "DejaVu Sans"])
	bold = _font(["Segoe UI", "DejaVu Sans"], 800)
	mono = _font(["Cascadia Mono", "Consolas", "DejaVu Sans Mono"], 600)
	art = load("res://art/night-courier.jpg")
	_save.load(CONFIG)
	record = int(_save.get_value("game", "record", 0))
	sound_on = bool(_save.get_value("game", "sound", false))

	var viewport_mask := Control.new()
	viewport_mask.position = GAME.position
	viewport_mask.size = GAME.size
	viewport_mask.clip_contents = true
	viewport_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(viewport_mask)
	arena = Arena.new()
	arena.font = face
	arena.bold = bold
	viewport_mask.add_child(arena)
	audio = Sound.new()
	add_child(audio)
	audio.toggle(sound_on)

	primary = _button(Rect2(365, 479, 234, 47), "НАЧАТЬ ИГРУ  →", true)
	primary.pressed.connect(_primary_action)
	status = _button(Rect2(1111, 106, 137, 31), "ОЖИДАНИЕ")
	status.pressed.connect(func() -> void: network.send_action(Match.Action.PAUSE))
	sound_button = _button(Rect2(1072, 14, 110, 34), "ЗВУК")
	sound_button.pressed.connect(_toggle_sound)
	var full := _button(Rect2(1190, 14, 58, 34), "F11")
	full.tooltip_text = "Полноэкранный режим"
	full.pressed.connect(_fullscreen)

	address = LineEdit.new()
	address.position = Vector2(965, 628)
	address.size = Vector2(166, 33)
	address.text = "127.0.0.1:29920"
	address.placeholder_text = "Адрес сервера"
	address.max_length = 150
	address.add_theme_font_override("font", mono)
	address.add_theme_font_size_override("font_size", 12)
	address.add_theme_stylebox_override("normal", _style(Color("#1b1d22"), LINE))
	address.text_submitted.connect(func(value: String) -> void: connect_address(value))
	add_child(address)
	network_button = _button(Rect2(1138, 628, 95, 33), "ВОЙТИ")
	network_button.pressed.connect(_network_action)

	network.connection_changed.connect(_connection_changed)
	network.snapshot_received.connect(_snapshot)
	_sync_controls()


func _font(names: Array[String], weight := 400) -> SystemFont:
	var result := SystemFont.new()
	result.font_names = PackedStringArray(names)
	result.font_weight = weight
	return result


func _style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.content_margin_left = 7
	style.content_margin_right = 7
	return style


func _button(box: Rect2, title: String, prominent := false) -> Button:
	var button := Button.new()
	button.text = title
	button.position = box.position
	button.size = box.size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", mono)
	button.add_theme_font_size_override("font_size", 15 if prominent else 11)
	if prominent:
		button.add_theme_stylebox_override("normal", _style(LIME, LIME))
		button.add_theme_stylebox_override("hover", _style(Color("#e1ff80"), LIME))
		button.add_theme_stylebox_override("pressed", _style(Color("#9bc825"), LIME))
		for key in ["font_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(key, Color("#151805"))
	else:
		button.add_theme_stylebox_override("normal", _style(Color("#191b20"), LINE))
		button.add_theme_stylebox_override("hover", _style(Color("#282e1b"), Color("#627931")))
		button.add_theme_stylebox_override("pressed", _style(Color("#303c1c"), LIME))
		button.add_theme_stylebox_override("disabled", _style(Color("#15161a"), LINE))
	add_child(button)
	return button


func _mode() -> int:
	return int(state.get("mode", Match.Mode.READY))


func _primary_action() -> void:
	if network.connection == Network.Connection.OFFLINE:
		auto_start = true
		var result := network.start_local()
		if result != OK:
			auto_start = false
			connection_message = "Локальный сервер: %s" % error_string(result)
			_sync_controls()
	elif network.connection == Network.Connection.ONLINE:
		network.send_action(Match.Action.START)


func _network_action() -> void:
	if network.connection == Network.Connection.OFFLINE:
		connect_address(address.text)
	else:
		network.disconnect_client()


func connect_address(value: String) -> void:
	if network.connection != Network.Connection.OFFLINE:
		return
	var host := value.strip_edges()
	var port := Network.DEFAULT_PORT
	if host.begins_with("[") and "]:" in host:
		var bracket := host.find("]:")
		var suffix := host.substr(bracket + 2)
		port = suffix.to_int() if suffix.is_valid_int() else 0
		host = host.substr(1, bracket - 1)
	elif host.count(":") == 1:
		var parts := host.split(":", false)
		if parts.size() != 2 or not parts[1].is_valid_int():
			port = 0
		else:
			host = parts[0]
			port = parts[1].to_int()
	if host.is_empty() or port < 1 or port > 65535:
		connection_message = "Проверь адрес и порт сервера"
		return
	address.text = value
	address.release_focus()
	var result := network.open_connection(host, port)
	if result != OK:
		connection_message = "Подключение: %s" % error_string(result)
		_sync_controls()


func _connection_changed(connection: int, message: String) -> void:
	connection_message = message
	if connection == Network.Connection.OFFLINE:
		state = {}
		arena.show_preview()
		_mouse_aim = false
		_fire_held = false
		auto_start = false
	_sync_controls()


func _snapshot(incoming: Dictionary) -> void:
	var previous := state
	state = incoming
	arena.receive(state)
	if previous.is_empty() or previous.epoch != state.epoch:
		_mouse_aim = false
		_fire_held = false
		var actors: PackedFloat32Array = state.actors
		_aim = actors[2]
		if not previous.is_empty() and previous.stage != state.stage:
			audio.effect("clear")
	elif state.mode != previous.mode:
		_fire_held = false
		if state.mode == Match.Mode.DEAD:
			audio.effect("fail")
		elif state.mode == Match.Mode.DONE:
			audio.effect("clear")
		elif state.mode == Match.Mode.PLAY:
			audio.effect("start")
	if not previous.is_empty() and previous.epoch == state.epoch:
		if state.left < previous.left:
			audio.effect("clear" if state.left == 0 else "hit")
		elif state.ammo < previous.ammo:
			audio.effect("fire")
		elif state.ammo > previous.ammo:
			audio.effect("pickup")
	if state.score > record:
		record = state.score
		_save_preferences()
	if auto_start and state.mode == Match.Mode.READY:
		auto_start = false
		network.send_action(Match.Action.START)
	audio.in_game = _mode() == Match.Mode.PLAY
	audio.stage = state.stage
	_sync_controls()


func _sync_controls() -> void:
	var current := _mode()
	var connected := network.connection == Network.Connection.ONLINE
	var connecting := network.connection == Network.Connection.CONNECTING or (connected and state.is_empty())
	var content := [
		["ПЕРВАЯ СМЕНА", "ГОРОД\nНЕ СПИТ.", "Обезвредь охрану и доберись до выхода.", "НАЧАТЬ ИГРУ  →"],
		["", "", "", ""],
		["СМЕНА ПРИОСТАНОВЛЕНА", "ПАУЗА.", "Сектор ждёт.", "ПРОДОЛЖИТЬ  →"],
		["СИГНАЛ ПОТЕРЯН", "СБОЙ\nСИГНАЛА.", "Начни сектор заново.", "ПОВТОРИТЬ  →"],
		["ВСЕ СЕКТОРЫ ПРОЙДЕНЫ", "СМЕНА\nОКОНЧЕНА.", "Итоговый счёт %05d" % int(state.get("score", 0)), "ЕЩЁ СМЕНА  →"],
	]
	arena.overlay_visible = current != Match.Mode.PLAY
	arena.overlay_tag = content[current][0]
	arena.overlay_title = content[current][1]
	arena.overlay_body = connection_message if connecting else content[current][2]
	arena.pointer_visible = current == Match.Mode.PLAY
	primary.visible = arena.overlay_visible
	primary.disabled = connecting
	primary.text = "ПОДКЛЮЧЕНИЕ…" if connecting else content[current][3]
	status.disabled = current not in [Match.Mode.PLAY, Match.Mode.PAUSE]
	status.text = ["ОЖИДАНИЕ", "В ИГРЕ Ⅱ", "ПАУЗА", "СБОЙ", "ЗАВЕРШЕНО"][current]
	status.add_theme_color_override("font_color", LIME if current == Match.Mode.PLAY else WHITE)
	sound_button.text = "ЗВУК ВКЛ" if sound_on else "ЗВУК ВЫКЛ"
	address.editable = network.connection == Network.Connection.OFFLINE
	network_button.text = "ВОЙТИ" if address.editable else "ВЫЙТИ"
	audio.in_game = current == Match.Mode.PLAY


func _physics_process(_delta: float) -> void:
	if _mode() != Match.Mode.PLAY or state.is_empty():
		return
	var movement := Vector2(
		float(_pressed(KEY_D, KEY_RIGHT)) - float(_pressed(KEY_A, KEY_LEFT)),
		float(_pressed(KEY_S, KEY_DOWN)) - float(_pressed(KEY_W, KEY_UP))
	).limit_length()
	if _mouse_aim:
		var target := arena.get_local_mouse_position() - arena.positions[0]
		if not target.is_zero_approx():
			_aim = target.angle()
	elif not movement.is_zero_approx():
		_aim = movement.angle()
	network.send_input(movement, _aim, _fire_held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))


func _pressed(primary_key: Key, alternate: Key) -> bool:
	return Input.is_physical_key_pressed(primary_key) or Input.is_physical_key_pressed(alternate)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_fire_held = false
	if event is InputEventMouseMotion and GAME.has_point(get_local_mouse_position()):
		_mouse_aim = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and _mode() == Match.Mode.PLAY and GAME.has_point(get_local_mouse_position()):
		_mouse_aim = true
		var target := arena.get_local_mouse_position() - arena.positions[0]
		if not target.is_zero_approx():
			_aim = target.angle()
		if event.button_index == MOUSE_BUTTON_LEFT:
			_fire_held = true
			network.send_action(Match.Action.FIRE, _aim)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			network.send_action(Match.Action.STRIKE, _aim)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode if event.physical_keycode != 0 else event.keycode:
			KEY_ENTER, KEY_KP_ENTER:
				if primary.visible and not primary.disabled:
					_primary_action()
			KEY_ESCAPE:
				network.send_action(Match.Action.PAUSE)
			KEY_R:
				network.send_action(Match.Action.RESTART)
			KEY_SPACE:
				network.send_action(Match.Action.DASH, _aim)
			KEY_M:
				_toggle_sound()
			KEY_F11:
				_fullscreen()


func _process(_delta: float) -> void:
	var hide_cursor := _mode() == Match.Mode.PLAY and GAME.has_point(get_local_mouse_position())
	var cursor := Input.MOUSE_MODE_HIDDEN if hide_cursor else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != cursor:
		Input.mouse_mode = cursor
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and network != null and _mode() == Match.Mode.PLAY:
		_fire_held = false
		network.send_input(Vector2.ZERO, _aim, false)
		network.send_action(Match.Action.PAUSE)


func _toggle_sound() -> void:
	sound_on = not sound_on
	audio.toggle(sound_on)
	_save_preferences()
	_sync_controls()


func _fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _save_preferences() -> void:
	_save.set_value("game", "record", record)
	_save.set_value("game", "sound", sound_on)
	_save.save(CONFIG)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1280, 800), Color("#0c0d0f"))
	draw_rect(Rect2(0, 0, 1280, 62), Color("#111216"))
	draw_line(Vector2(0, 62), Vector2(1280, 62), LINE)
	draw_rect(Rect2(32, 15, 33, 33), LIME)
	draw_colored_polygon(PackedVector2Array([Vector2(50, 20), Vector2(41, 34), Vector2(48, 34), Vector2(46, 43), Vector2(57, 28), Vector2(50, 28)]), Color("#11160a"))
	_text(bold, "NEON", Vector2(76, 41), 24, WHITE)
	_text(bold, "SHIFT", Vector2(150, 41), 24, LIME)
	_text(mono, "РЕКОРД", Vector2(911, 35), 11, MUTED)
	_text(mono, "%05d" % record, Vector2(973, 36), 16, LIME)
	_text(mono, "АРКАДНЫЙ ЭКШЕН", Vector2(32, 90), 11, MUTED)
	_text(bold, "Ночная смена.", Vector2(31, 134), 43, WHITE)
	_draw_hud()
	_draw_mission()
	_draw_controls()


func _draw_hud() -> void:
	draw_rect(Rect2(32, 663, 900, 60), Color("#121316"))
	draw_rect(Rect2(32, 663, 900, 60), LINE, false)
	var labels := ["СИГНАЛ", "ИМПУЛЬСЫ", "КОМБО", "СЧЁТ"]
	var stats := ["", "%02d / 12" % int(state.get("ammo", 8)), "×%d" % int(state.get("combo", 0)), "%05d" % int(state.get("score", 0))]
	for index in 4:
		var x := 32.0 + index * 225.0
		if index > 0:
			draw_line(Vector2(x, 664), Vector2(x, 722), LINE)
		_text(mono, labels[index], Vector2(x + 15, 684), 11, MUTED)
		if index == 0:
			for bar in 5:
				draw_rect(Rect2(x + 16 + bar * 11, 695, 8, 13), Color("#693147") if _mode() == Match.Mode.DEAD else LIME)
		else:
			_text(mono, stats[index], Vector2(x + 15, 710), 20, LIME if index == 3 else WHITE)


func _draw_mission() -> void:
	var index := int(state.get("stage", 0))
	var map: Dictionary = Match.Geometry.DATA.LEVELS[index]
	draw_rect(SIDE, Color("#121316"))
	draw_rect(SIDE, LINE, false)
	_text(mono, "МАРШРУТ", Vector2(965, 176), 11, MUTED)
	_text(mono, "%02d / 03" % (index + 1), Vector2(1174, 176), 12, LIME)
	if art != null:
		draw_texture_rect_region(art, Rect2(952, 190, 295, 243), Rect2(0, 223, 600, 494))
		for row in 36:
			draw_rect(Rect2(952, 397 + row, 295, 1), Color(0.02, 0.03, 0.025, float(row) / 39))
	_text(mono, "СЕКТОР %02d" % (index + 1), Vector2(965, 394), 11, LIME)
	_text(bold, map.name, Vector2(965, 424), 30, WHITE)
	var total: int = map.guards.size()
	var remaining := int(state.get("left", total))
	_text(bold, "Обезвредь охрану" if remaining else "Доберись до выхода", Vector2(965, 460), 16, WHITE)
	var description := str(map.brief) if remaining else "Зелёный шлюз открыт."
	_text(face, description, Vector2(965, 482), 12, MUTED, 264)
	_text(mono, "ОХРАНА", Vector2(965, 511), 11, MUTED)
	_text(mono, "%02d / %02d" % [total - remaining, total], Vector2(1175, 511), 11, WHITE)
	draw_rect(Rect2(965, 521, 268, 4), LINE)
	draw_rect(Rect2(965, 521, 268.0 * (total - remaining) / total, 4), LIME)
	for slot in 3:
		draw_rect(Rect2(965 + slot * 90, 544, 86, 2), LIME if slot <= index else LINE)
	draw_line(Vector2(965, 583), Vector2(1233, 583), LINE)
	_text(mono, "СЕРВЕР ENET", Vector2(965, 608), 11, MUTED)
	_text(face, connection_message, Vector2(965, 685), 12, LIME if network.connection == Network.Connection.ONLINE else MUTED, 267)


func _draw_controls() -> void:
	draw_rect(Rect2(32, 737, 1216, 39), Color("#111215"))
	draw_rect(Rect2(32, 737, 1216, 39), LINE, false)
	var labels := [
		"УПРАВЛЕНИЕ", "WASD  Движение", "ЛКМ  Импульс", "ПКМ  Удар",
		"ПРОБЕЛ  Рывок", "R  Заново", "ESC  Пауза",
	]
	var x := 46.0
	for index in labels.size():
		_text(mono, labels[index], Vector2(x, 761), 11, WHITE if index == 0 else MUTED)
		x += mono.get_string_size(labels[index], HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 31.0


func _text(font: Font, value: String, position_on_screen: Vector2, height: int, color: Color, width := -1) -> void:
	draw_string(font, position_on_screen, value, HORIZONTAL_ALIGNMENT_LEFT, width, height, color)
