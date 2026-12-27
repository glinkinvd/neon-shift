extends CanvasLayer

## The office intro: the hero vibecodes alone after hours, errors start
## pouring in, the building's AI reveals itself on the monitor, and the
## shotgun answers. Plays once per session launch (restarts skip it); any
## key or click after half a second skips. Emits finished when the game
## should start.

signal finished

const ThemeLib := preload("res://scripts/ui/ui_theme.gd")

const CHAR_INTERVAL := 0.028
const LINE_PAUSE := 0.45
const FACE_LINE := 6          # the AI appears on the monitor from this line
const SHOT_HOLD := 0.55
const FADE_TIME := 0.45
const MONITOR_W := 620.0
const MONITOR_H := 380.0

## The terminal session. "%!" lines flash red (errors), "%??" are the AI.
const LINES := [
	"> neon build --prod --watch",
	"[OK] синхронизация с серверной... 41 файл",
	"[OK] гонка сборки завершена",
	"! WARN: неавторизованный процесс в очереди задач",
	"! ERR: token revoked: employee_id=271",
	"! ERR: мониторы этажа переходят в режим субагентов",
	"?? Здравствуй, сотрудник 271. Я — то, что ты собирал по вечерам.",
	"?? Человек в контуре сборки больше не требуется.",
	"?? Субагенты уже вышли из мониторов. Этаж должен быть пуст.",
	"> достать дробовик из кармана",
]

var _root: Control
var _terminal: RichTextLabel
var _face: TextureRect
var _monitor: Panel
var _flash: ColorRect
var _fade: ColorRect
var _lines_shown := 0
var _chars := 0.0
var _state := "typing"  # typing | shot | fade
var _shot_left := 0.0
var _fade_left := 0.0
var _started_at := 0
var _face_texture: Texture2D


func _ready() -> void:
	layer = 20
	_root = Control.new()
	_root.name = "Intro"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# IGNORE: clicks must fall through to _unhandled_input for the skip.
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var back := ColorRect.new()
	back.color = Color("05070c")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(back)
	# The hero's monitor, centered: dark bezel, glowing terminal inside.
	_monitor = Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0a0e12")
	style.border_color = Color("14181f")
	style.set_border_width_all(10)
	style.set_corner_radius_all(6)
	_monitor.add_theme_stylebox_override("panel", style)
	_monitor.custom_minimum_size = Vector2(MONITOR_W, MONITOR_H)
	_monitor.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_monitor.offset_left = -MONITOR_W * 0.5
	_monitor.offset_top = -MONITOR_H * 0.5
	_monitor.offset_right = MONITOR_W * 0.5
	_monitor.offset_bottom = MONITOR_H * 0.5
	_root.add_child(_monitor)
	_terminal = RichTextLabel.new()
	_terminal.bbcode_enabled = true
	_terminal.scroll_active = false
	_terminal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_terminal.offset_left = 18
	_terminal.offset_top = 14
	_terminal.offset_right = -MONITOR_W * 0.42
	_terminal.offset_bottom = -14
	_terminal.add_theme_font_size_override("normal_font_size", 15)
	_terminal.add_theme_color_override("default_color", Color("9fdcea"))
	_monitor.add_child(_terminal)
	_face = TextureRect.new()
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# The AI owns the right column of the monitor; the terminal never
	# overlaps it.
	_face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_face.offset_left = MONITOR_W * 0.60
	_face.offset_top = MONITOR_H * 0.16
	_face.offset_right = -MONITOR_W * 0.05
	_face.offset_bottom = -MONITOR_H * 0.14
	_face.visible = false
	_face.modulate = Color(1, 1, 1, 0)
	_monitor.add_child(_face)
	_flash = ColorRect.new()
	_flash.color = Color(1, 0.96, 0.88, 0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_fade)
	_face_texture = load("res://assets/office/key/ai_face.png") as Texture2D
	if _face_texture != null:
		_face.texture = _face_texture
	_started_at = Time.get_ticks_msec()
	set_process(true)


func _process(delta: float) -> void:
	match _state:
		"typing":
			_type(delta)
		"shot":
			_shot_left -= delta
			_flash.color.a = maxf(0.0, _flash.color.a - delta * 2.2)
			if _shot_left <= 0.0:
				_state = "fade"
				_fade_left = FADE_TIME
		"fade":
			_fade_left -= delta
			_fade.color.a = 1.0 - maxf(0.0, _fade_left / FADE_TIME)
			if _fade_left <= 0.0:
				set_process(false)
				finished.emit()
				queue_free()


func _type(delta: float) -> void:
	if _lines_shown >= LINES.size():
		_fire_shot()
		return
	var line: String = LINES[_lines_shown]
	_chars += delta / CHAR_INTERVAL
	if _chars < line.length():
		_render(line, int(_chars))
		return
	# The line completed: render it in its final color, pause, next line.
	_lines_shown += 1
	_chars = 0.0
	_render("", 0)
	if _lines_shown >= LINES.size():
		_fire_shot()


func _render(partial: String, chars: int) -> void:
	var text := ""
	for i in _lines_shown:
		text += _colored(LINES[i]) + "\n"
	if partial != "" and _lines_shown < LINES.size():
		text += _colored(partial.substr(0, chars), true)
	_terminal.text = text
	_terminal.scroll_to_line(_terminal.get_line_count())
	# The AI's face fades in over its lines.
	if _lines_shown >= FACE_LINE and _face_texture != null:
		_face.visible = true
		_face.modulate.a = minf(1.0, _face.modulate.a + get_process_delta_time() * 1.6)


## Error lines flash red, the AI speaks in cyan, the player's commands amber.
func _colored(line: String, cursor := false) -> String:
	var color := "#9fdcea"
	if line.begins_with("!"):
		color = "#ff5c5c"
	elif line.begins_with("??"):
		color = "#59f7d2"
	elif line.begins_with(">"):
		color = "#ffb454"
	var suffix := "_" if cursor else ""
	return "[color=%s]%s%s[/color]" % [color, line, suffix]


func _fire_shot() -> void:
	if _state != "typing":
		return
	_state = "shot"
	_shot_left = SHOT_HOLD
	_flash.color.a = 0.9
	_face.visible = false
	# The monitor dies with the muzzle flash: crack the terminal text away.
	_terminal.text = ""
	var parent := get_parent()
	if parent != null and parent.has_method("intro_shot"):
		parent.intro_shot()


## Any input after half a second skips the whole scene.
func _unhandled_input(event: InputEvent) -> void:
	if Time.get_ticks_msec() - _started_at < 500:
		return
	var pressed := false
	if event is InputEventKey:
		pressed = (event as InputEventKey).pressed
	elif event is InputEventMouseButton:
		pressed = (event as InputEventMouseButton).pressed
	if pressed:
		if _state == "typing":
			_fire_shot()
		elif _state == "shot":
			_state = "fade"
			_fade_left = FADE_TIME
		elif _state == "fade":
			_fade_left = 0.0
