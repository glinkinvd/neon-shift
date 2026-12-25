extends Node2D

const Geometry = preload("res://scripts/geometry.gd")
const Match = preload("res://scripts/match.gd")
const LIME := Color("#c9ff36")
const PINK := Color("#ff629f")
const AMBER := Color("#ffad77")
const CYAN := Color("#74e9ff")
const WHITE := Color("#f0eee9")
const INK := Color("#14101e")
const COATS := [Color("#a7cc37"), Color("#bd7152"), Color("#be6999")]
const TRIM := [Color("#526d26"), Color("#854953"), Color("#7b4469")]
const LIGHT := [Color("#e1ff80"), Color("#ffc18a"), Color("#ff9bc3")]
const PANTS := [Color("#667697"), Color("#887084"), Color("#83749b")]


class Floor extends Node2D:
	var zone: Dictionary = {}

	func _draw() -> void:
		if zone.is_empty():
			return
		draw_rect(Rect2(0, 0, 900, 510), Color("#241830"))
		for x in range(8, 900, 16):
			draw_line(Vector2(x, 0), Vector2(x, 510), Color("#442b49"))
		for y in range(8, 510, 16):
			draw_line(Vector2(0, y), Vector2(900, y), Color("#442b49"))
		draw_rect(Rect2(35, 29, 830, 453), Color("#100b1b"))
		_tiles(Rect2(56, 49, 787, 411), Color("#2a2239"))
		for room in zone.floor:
			_tiles(Geometry.rectangle(room), Color(room[4]))
		for light in zone.lights:
			var point := Geometry.point(light)
			var color := Color(light[2])
			for radius in [83, 61, 43, 26, 13]:
				draw_circle(point, radius, Color(color, .026))
		for entry in Geometry.EDGE + zone.walls:
			var box := Geometry.rectangle(entry)
			draw_rect(Rect2(box.position + Vector2(3, 5), box.size), Color("#16101f"))
			draw_rect(box, Color("#251a30"))
			draw_rect(box.grow(-2.0), Color("#463953"))
			draw_rect(Rect2(box.position, Vector2(box.size.x, 2)), Color("#825c7b"))
			var horizontal := box.size.x > box.size.y
			var length := int(box.size.x if horizontal else box.size.y)
			for step in range(7, length - 9, 17):
				var offset := Vector2(step, 5) if horizontal else Vector2(5, step)
				var size := Vector2(8, 2) if horizontal else Vector2(2, 8)
				draw_rect(Rect2(box.position + offset, size), Color("#926687"))
		for item in zone.props:
			_prop(item)
		for light in zone.lights:
			var point := Geometry.point(light)
			for entry in Geometry.EDGE + zone.walls:
				var wall := Geometry.rectangle(entry)
				if not wall.has_point(point):
					continue
				draw_set_transform(point, PI / 2 if wall.size.y > wall.size.x else 0.0)
				draw_rect(Rect2(-11, -2, 22, 4), Color(light[2]))
				draw_line(Vector2(-7, -1), Vector2(7, -1), Color("#ffe8f9"))
				draw_set_transform(Vector2.ZERO)
				break
		for y in range(1, 510, 4):
			draw_line(Vector2(0, y), Vector2(900, y), Color(0.0, 0.0, 0.0, .13))

	func _tiles(area: Rect2, color: Color) -> void:
		draw_rect(area, color)
		for y in range(int(area.position.y), int(area.end.y), 15):
			for x in range(int(area.position.x), int(area.end.x), 15):
				var size := Vector2(minf(15, area.end.x - x), minf(15, area.end.y - y))
				var odd := (floori(x / 15.0) + floori(y / 15.0)) % 2 == 0
				if odd:
					draw_rect(Rect2(Vector2(x, y), size), Color(0, 0, 0, .13))
				draw_line(Vector2(x, y), Vector2(x + size.x, y), Color(1, .63, .9, .06))

	func _prop(item: Array) -> void:
		var box := Geometry.rectangle(item, 1)
		var kind: String = item[0]
		var front: String = item[5] if item.size() > 5 else "s"
		var swatches := {
			"bar": Color("#754360"), "rack": Color("#4b416d"), "sofa": Color("#713767"),
			"crate": Color("#735261"), "table": Color("#65476c"),
			"chair": Color("#805273"), "desk": Color("#997451"), "console": Color("#54778a"),
			"booth": Color("#8c496b"), "arcade": Color("#644677"), "kitchen": Color("#75878c"),
			"workbench": Color("#a08069"), "fan": Color("#668093"), "antenna": Color("#677795"),
			"server": Color("#456579"),
		}
		var base: Color = swatches[kind]
		draw_rect(Rect2(box.position + Vector2(4, 5), box.size), Color("#171221"))
		var angle: float = {"s": 0.0, "w": PI / 2, "n": PI, "e": -PI / 2}[front]
		draw_set_transform(box.get_center(), angle)
		var size := Vector2(box.size.y, box.size.x) if front in ["e", "w"] else box.size
		box = Rect2(-size / 2, size)
		draw_rect(box, base)
		draw_rect(box.grow(-4), base.darkened(.32))
		draw_rect(Rect2(box.position, Vector2(box.size.x, 2)), base.lightened(.3))
		if kind in ["bar", "rack", "sofa", "kitchen", "workbench"]:
			for step in range(6, int(size.x) - 9, 13):
				var offset := box.position + Vector2(step, 6)
				draw_rect(Rect2(offset, Vector2(8, size.y - 12)), base)
				draw_rect(Rect2(offset + Vector2(1, 1), Vector2(4, 2)), base.lightened(.2))
			if kind == "sofa":
				draw_rect(Rect2(box.position + Vector2(2, 2), Vector2(size.x - 4, 5)), base.lightened(.2))
		elif kind in ["desk", "console", "arcade"]:
			var count := maxi(1, roundi(size.x / 40)) if kind == "console" else 1
			for i in count:
				var cx := box.position.x + (i + .5) * size.x / count
				draw_rect(Rect2(cx - 11, box.position.y + 3, 22, 10), INK)
				draw_rect(Rect2(cx - 9, box.position.y + 5, 18, 5), CYAN.darkened(.3))
				draw_rect(Rect2(cx - 9, box.end.y - 8, 18, 5), base.lightened(.45))
		elif kind == "chair":
			draw_rect(Rect2(-7, -8, 14, 5), base.lightened(.4))
			draw_rect(Rect2(-5, -2, 10, 7), base)
		elif kind == "server":
			for row in range(6, int(size.y) - 9, 10):
				draw_rect(Rect2(box.position + Vector2(5, row), Vector2(size.x - 10, 7)), INK)
				draw_rect(Rect2(box.end.x - 10, box.position.y + row + 2, 3, 2), LIME)
		elif kind == "fan":
			draw_circle(Vector2.ZERO, minf(size.x, size.y) * .4, INK)
			for i in 4:
				draw_line(Vector2.ZERO, Vector2.from_angle(i * PI / 2 + .4) * 17, base, 7)
		elif kind == "antenna":
			draw_line(box.position, box.end, CYAN, 1)
			draw_line(Vector2(box.position.x, box.end.y), Vector2(box.end.x, box.position.y), CYAN, 1)
			draw_circle(Vector2.ZERO, 6, PINK)
		elif kind == "booth":
			draw_rect(Rect2(-23, -10, 46, 20), Color("#c48667"))
		else:
			draw_rect(box.grow(-7), base)
			draw_rect(Rect2(box.position + Vector2(9, 8), Vector2(5, 3)), base.lightened(.3))
		draw_set_transform(Vector2.ZERO)


var font: Font
var bold: Font
var floor_layer: Floor
var state: Dictionary = {}
var stage := 0
var map: Dictionary
var positions := PackedVector2Array()
var angles := PackedFloat32Array()
var phases := PackedFloat32Array()
var effects: Array[Dictionary] = []
var overlay_title := "ГОРОД\nНЕ СПИТ."
var overlay_tag := "ПЕРВАЯ СМЕНА"
var overlay_body := "Обезвредь охрану и доберись до выхода."
var overlay_visible := true
var pointer_visible := false
var _elapsed := 0.0
var _preview: Dictionary


func _ready() -> void:
	floor_layer = Floor.new()
	floor_layer.show_behind_parent = true
	add_child(floor_layer)
	_switch_stage(0)
	var actors := PackedFloat32Array([map.start[0], map.start[1], -PI / 2, 0, 0, 0, 0, 0, 0])
	for guard in map.guards:
		actors.append_array(PackedFloat32Array([guard[0], guard[1], guard[3], 0, 0, 0, 0, 0, 0]))
	var loot := PackedVector2Array()
	for item in map.supplies:
		loot.append(Geometry.point(item))
	_preview = {"epoch": 0, "stage": 0, "left": map.guards.size(), "actors": actors, "loot": loot, "shots": PackedFloat32Array()}
	receive(_preview)


func _switch_stage(index: int) -> void:
	stage = index
	map = Geometry.DATA.LEVELS[index]
	floor_layer.zone = map
	floor_layer.queue_redraw()


func receive(snapshot: Dictionary) -> void:
	var actors: PackedFloat32Array = snapshot.actors
	var count := actors.size() / float(Match.ACTOR_STRIDE)
	if state.is_empty() or snapshot.epoch != state.epoch or snapshot.stage != stage or positions.size() != int(count):
		_switch_stage(snapshot.stage)
		positions.resize(int(count))
		angles.resize(int(count))
		phases.resize(int(count))
		effects.clear()
		for index in int(count):
			var base := index * Match.ACTOR_STRIDE
			positions[index] = Vector2(actors[base], actors[base + 1])
			angles[index] = actors[base + 2]
			phases[index] = actors[base + 3]
	else:
		var previous: PackedFloat32Array = state.actors
		for index in range(1, int(count)):
			var base := index * Match.ACTOR_STRIDE
			if int(actors[base + 6]) & Match.FALLEN and not (int(previous[base + 6]) & Match.FALLEN):
				_add_effect(index, Vector2(actors[base], actors[base + 1]), snapshot.combo)
	state = snapshot


func show_preview() -> void:
	state = {}
	receive(_preview)


func _add_effect(index: int, point: Vector2, combo: int) -> void:
	var sparks := PackedVector2Array()
	for i in 16:
		sparks.append(Vector2.from_angle(randf() * TAU) * randf_range(24.0, 160.0))
	var color := PINK if map.guards[index - 1][2] == "shooter" else AMBER
	effects.append({"point": point, "life": .68, "sparks": sparks, "color": color, "caption": "+%d" % (combo * 100)})


func _process(delta: float) -> void:
	_elapsed += delta
	if not state.is_empty():
		var actors: PackedFloat32Array = state.actors
		var weight := 1.0 - exp(-35.0 * delta)
		for index in positions.size():
			var base := index * Match.ACTOR_STRIDE
			var target := Vector2(actors[base], actors[base + 1])
			positions[index] = positions[index].lerp(target, weight)
			angles[index] = lerp_angle(angles[index], actors[base + 2], weight)
			var phase := actors[base + 3]
			var change := wrapf(phase - phases[index], -.5, .5)
			phases[index] = fposmod(phases[index] + change * weight, 1.0)
		for effect in effects:
			effect.life -= delta
		effects = effects.filter(func(effect: Dictionary) -> bool: return effect.life > 0.0)
	queue_redraw()


func _draw() -> void:
	if state.is_empty():
		return
	var exit_position := Geometry.point(map.exit)
	var unlocked := int(state.left) == 0
	var exit_color := LIME if unlocked else Color("#bc78a6")
	_glow(exit_position, exit_color, 32)
	draw_rect(Rect2(exit_position - Vector2(22, 15), Vector2(44, 30)), Color("#221e31"))
	draw_rect(Rect2(exit_position - Vector2(22, 15), Vector2(44, 30)), exit_color, false, 1)
	draw_line(exit_position - Vector2(7, 0), exit_position + Vector2(7, 0), exit_color, 2)
	draw_polyline(PackedVector2Array([exit_position + Vector2(2, -4), exit_position + Vector2(7, 0), exit_position + Vector2(2, 4)]), exit_color, 2)
	_center(font, "ВЫХОД" if unlocked else "ШЛЮЗ", exit_position + Vector2(0, -21), 10, exit_color)

	var actors: PackedFloat32Array = state.actors
	for index in positions.size():
		if int(actors[index * Match.ACTOR_STRIDE + 6]) & Match.FALLEN:
			_draw_actor(index, actors)
	for pickup in state.loot:
		var point := Vector2(pickup.x, pickup.y + sin(_elapsed * 4.0 + pickup.x) * 2.0)
		_glow(point, CYAN, 21)
		draw_rect(Rect2(point - Vector2(7, 5), Vector2(14, 10)), Color("#233c4c"))
		draw_rect(Rect2(point - Vector2(5, 3), Vector2(10, 6)), CYAN)
		draw_rect(Rect2(point - Vector2(1, 3), Vector2(2, 6)), Color("#30596c"))
	for index in positions.size():
		if not (int(actors[index * Match.ACTOR_STRIDE + 6]) & Match.FALLEN):
			_draw_actor(index, actors)
	_draw_pulses(state.shots)
	_draw_effects()
	_draw_frame()
	if overlay_visible:
		_draw_overlay()
	elif pointer_visible and Rect2(0, 0, 900, 510).has_point(get_local_mouse_position()):
		var mouse := get_local_mouse_position()
		for ray in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(mouse + ray * 4, mouse + ray * 10, INK, 3)
			draw_line(mouse + ray * 4, mouse + ray * 10, LIME, 1)


func _draw_actor(index: int, actors: PackedFloat32Array) -> void:
	var base := index * Match.ACTOR_STRIDE
	var point := positions[index]
	var angle := angles[index]
	var flags := int(actors[base + 6])
	var fallen := (flags & Match.FALLEN) != 0
	var kind := 0
	if index > 0:
		kind = 2 if map.guards[index - 1][2] == "shooter" else 1
	if not fallen:
		_glow(point, LIGHT[kind], 25)
		if flags & Match.DASHING:
			draw_line(point, point - Vector2.from_angle(actors[base + 4]) * 26, Color(LIME, .35), 9)
		if actors[base + 7] > 0.0:
			var ray := Vector2.from_angle(angle)
			draw_line(point + ray * 14, point + ray * 47, Color(PINK, .65), 2)
		if flags & Match.STRIKING:
			draw_arc(point, 49, angle - 1.1, angle + 1.1, 24, LIME, 3)

	draw_circle(point + Vector2(3, 5), 14, Color("#1b1123"))
	if fallen:
		angle += .95 if index % 2 else -.95
	draw_set_transform(point.round(), angle + PI / 2.0)
	if fallen:
		_fallen_pose(kind)
	else:
		_standing_pose(kind, phases[index], actors[base + 4] - angle, actors[base + 5], actors[base + 8], bool(flags & Match.STRIKING))
	draw_set_transform(Vector2.ZERO)
	if not fallen and bool(flags & Match.ALERT):
		_pixel(PINK, point.x - 1, point.y - 32, 2, 5)
		_pixel(PINK, point.x - 1, point.y - 25, 2, 2)


func _standing_pose(kind: int, phase: float, movement_angle: float, gait: float, recoil: float, strike: bool) -> void:
	for side in [-1, 1]:
		var step := fposmod(phase + (.5 if side > 0 else 0.0), 1.0)
		var offset := -13.44 + step * 48.0 if step < .56 else 13.44 * cos((step - .56) / .44 * PI)
		var x := roundf(side * 6.0 - sin(movement_angle) * offset * gait)
		var y := roundf(5.0 + cos(movement_angle) * offset * gait + side * (1.0 - gait) * 2.0)
		_boot(kind, x, y)

	var swing := roundf(sin(phase * TAU) * gait * 3.0)
	var tool := kind != 1 and not strike
	var tool_y := -23.0 + roundf(recoil * 26.0)
	for side in [-1, 1]:
		var hand := Vector2(side * 15, -4.0 - side * swing)
		if side > 0 and tool:
			hand = Vector2(12, tool_y + 10)
		elif side > 0 and strike:
			hand = Vector2(17, -16)
		_limb(PackedVector2Array([Vector2(side * 8, -3), Vector2(side * 15, 2), hand]), COATS[kind], 6)
		_hand(kind, hand)
	_jacket(kind)
	_head(kind, -13.0)
	if tool:
		_pixel(INK, 8, tool_y, 8, 11)
		_pixel(PANTS[kind], 9, tool_y + 1, 6, 8)
		_pixel(LIGHT[kind], 10, tool_y + 1, 4, 2)


func _fallen_pose(kind: int) -> void:
	for side in [-1, 1]:
		var foot := Vector2(side * 12, 24 + side * 2)
		_limb(PackedVector2Array([Vector2(side * 6, 6), Vector2(side * 8, 15), foot]), PANTS[kind].darkened(.22), 7)
		_boot(kind, foot.x, foot.y)
		var hand := Vector2(side * 21, 7 + side * 3)
		_limb(PackedVector2Array([Vector2(side * 9, -4), Vector2(side * 17, -1), hand]), TRIM[kind], 6)
		_hand(kind, hand)
	_jacket(kind)
	_pixel(INK, -3, -14, 6, 8)
	_head(kind, -23.0)


func _jacket(kind: int) -> void:
	_pixel(INK, -13, -7, 26, 14)
	_pixel(INK, -10, 5, 20, 6)
	_pixel(COATS[kind], -11, -6, 22, 11)
	_pixel(TRIM[kind], -8, 5, 16, 5)
	_pixel(LIGHT[kind], -11, -5, 6, 3)
	_pixel(LIGHT[kind], 5, -5, 6, 3)
	_pixel(TRIM[kind], -9, 1, 3, 3)
	_pixel(TRIM[kind], 6, 1, 3, 3)
	var detail := Color("#393647") if kind != 2 else Color("#51415f")
	_pixel(detail, -5, 2, 10, 6)
	_pixel(LIGHT[kind], -4, 5, 4, 1)


func _head(kind: int, y: float) -> void:
	_pixel(INK, -5, y, 10, 16)
	_pixel(INK, -8, y + 3, 16, 10)
	_pixel(Color("#514263") if kind == 2 else Color("#303e50"), -6, y + 2, 12, 12)
	if kind == 0:
		_pixel(Color("#8298a7"), -4, y + 2, 8, 2)
		_pixel(Color("#a4f5c2"), -5, y + 5, 10, 3)
		_pixel(Color("#e1ffe9"), -4, y + 5, 5, 1)
		_pixel(Color("#68838a"), -4, y + 10, 8, 3)
	else:
		_pixel(Color("#d49376"), -6, y + 3, 12, 8)
		_pixel(Color("#f4bd97"), -4, y + 4, 8, 4)
		_pixel(INK, -4, y + 6, 2, 1)
		_pixel(INK, 2, y + 6, 2, 1)
		if kind == 2:
			_pixel(TRIM[kind], -7, y + 2, 14, 2)
			_pixel(LIGHT[kind], -5, y + 2, 8, 1)


func _boot(kind: int, x: float, y: float) -> void:
	_pixel(INK, x - 4, y - 5, 8, 11)
	_pixel(PANTS[kind], x - 3, y - 3, 6, 7)
	_pixel(PANTS[kind].lightened(.38), x - 3, y - 3, 6, 3)


func _hand(kind: int, point: Vector2) -> void:
	_pixel(INK, point.x - 4, point.y - 3, 8, 6)
	_pixel(Color("#cf9077") if kind == 2 else Color("#e8ae81"), point.x - 3, point.y - 2, 6, 4)


func _limb(points: PackedVector2Array, color: Color, width: float) -> void:
	draw_polyline(points, INK, width + 3)
	draw_polyline(points, color, width)


func _draw_pulses(pulses: PackedFloat32Array) -> void:
	for index in range(0, pulses.size(), Match.SHOT_STRIDE):
		var point := Vector2(pulses[index + 1], pulses[index + 2])
		var direction := Vector2.from_angle(pulses[index + 3])
		var color := LIME if pulses[index + 4] > 0.0 else PINK
		draw_line(point - direction * 13.0, point, color, 3)
		_pixel(WHITE, point.x - 1, point.y - 1, 3, 3)


func _draw_effects() -> void:
	for effect in effects:
		var point: Vector2 = effect.point
		var alpha := minf(1.0, effect.life * 2.6)
		var elapsed := .68 - float(effect.life)
		for velocity in effect.sparks:
			var spark: Vector2 = point + velocity * elapsed * (1.0 - elapsed)
			_pixel(Color(effect.color, alpha), spark.x, spark.y, 3, 3)
		_center(bold, effect.caption, point - Vector2(0, 14 + elapsed * 35), 16, Color(LIME, alpha))


func _draw_frame() -> void:
	draw_rect(Rect2(0, 0, 900, 510), Color("#594058"), false, 1)
	for corner in [Vector2(10, 10), Vector2(890, 10), Vector2(10, 500), Vector2(890, 500)]:
		var sx := 1.0 if corner.x < 450 else -1.0
		var sy := 1.0 if corner.y < 255 else -1.0
		draw_line(corner, corner + Vector2(sx * 14, 0), Color("#bc729b"))
		draw_line(corner, corner + Vector2(0, sy * 14), Color("#bc729b"))
	draw_circle(Vector2(20, 22), 3, PINK)
	draw_string(bold, Vector2(30, 26), "СЕКТОР %02d" % (stage + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, WHITE)


func _draw_overlay() -> void:
	draw_rect(Rect2(1, 1, 898, 508), Color("#160d20b0"))
	_center(bold, overlay_tag, Vector2(450, 122), 14, Color("#f38eb7"))
	var lines := overlay_title.split("\n")
	for index in lines.size():
		_center(bold, lines[index], Vector2(450, 204 + index * 64), 74, WHITE if index == 0 else LIME)
	_center(font, overlay_body, Vector2(450, 302), 16, Color("#e0d3de"))


func _center(face: Font, value: String, point: Vector2, size: int, color: Color) -> void:
	var length := face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(face, point - Vector2(length * .5, 0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _glow(point: Vector2, color: Color, radius: float) -> void:
	for size in [1.0, .74, .52, .31]:
		draw_circle(point, radius * float(size), Color(color, .035))


func _pixel(color: Color, x: float, y: float, width: float, height: float) -> void:
	draw_rect(Rect2(x, y, width, height), color)
