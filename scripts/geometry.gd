extends RefCounted

const DATA = preload("res://data/zones.gd")
const WIDTH := 900
const HEIGHT := 510
const RADIUS := 10.0
const CELL := 14
const COLS := 65
const ROWS := 37
const CELLS := COLS * ROWS
const EDGE := [[43, 36, 814, 13], [43, 460, 814, 14], [43, 49, 13, 411], [843, 49, 14, 411]]

var data: Dictionary
var walls: Array[Rect2] = []
var obstacles: Array[Rect2] = []
var open_cells := PackedByteArray()
var links: Array[PackedInt32Array] = []


func _init(index: int) -> void:
	data = DATA.LEVELS[index]
	for box in EDGE + data.walls:
		walls.append(rectangle(box))
	obstacles.assign(walls)
	for prop in data.props:
		obstacles.append(rectangle(prop, 1))

	open_cells.resize(CELLS)
	links.resize(CELLS)
	for cell in CELLS:
		var point := cell_point(cell)
		open_cells[cell] = int(Rect2(55, 48, 788, 412).has_point(point) and not solid(point, RADIUS))
	for cell in CELLS:
		var adjacent := PackedInt32Array()
		if cell >= COLS and open_cells[cell - COLS]:
			adjacent.append(cell - COLS)
		if cell < CELLS - COLS and open_cells[cell + COLS]:
			adjacent.append(cell + COLS)
		if cell % COLS > 0 and open_cells[cell - 1]:
			adjacent.append(cell - 1)
		if cell % COLS < COLS - 1 and open_cells[cell + 1]:
			adjacent.append(cell + 1)
		links[cell] = adjacent


static func point(values: Array) -> Vector2:
	return Vector2(values[0], values[1])


static func rectangle(values: Array, offset := 0) -> Rect2:
	return Rect2(values[offset], values[offset + 1], values[offset + 2], values[offset + 3])


static func cell_at(position: Vector2) -> int:
	var column := clampi(floori(position.x / CELL), 0, COLS - 1)
	var row := clampi(floori(position.y / CELL), 0, ROWS - 1)
	return row * COLS + column


@warning_ignore("integer_division")
static func cell_point(cell: int) -> Vector2:
	return Vector2((cell % COLS + 0.5) * CELL, (cell / COLS + 0.5) * CELL)


func solid(position: Vector2, radius: float) -> bool:
	for box in obstacles:
		var closest := position.clamp(box.position, box.end)
		if position.distance_squared_to(closest) < radius * radius:
			return true
	return false


func move_actor(position: Vector2, movement: Vector2) -> Vector2:
	var next := position + Vector2(movement.x, 0)
	if solid(next, RADIUS):
		next.x = position.x
	var vertical := next + Vector2(0, movement.y)
	return next if solid(vertical, RADIUS) else vertical


func visible(from: Vector2, to: Vector2) -> bool:
	var delta := to - from
	for box in obstacles:
		if _intersects_segment(from, delta, box):
			return false
	return true


static func _intersects_segment(from: Vector2, delta: Vector2, box: Rect2) -> bool:
	var near := 0.0
	var far := 1.0
	for axis in 2:
		var origin: float = from[axis]
		var velocity: float = delta[axis]
		if is_zero_approx(velocity):
			if origin < box.position[axis] or origin > box.end[axis]:
				return false
			continue
		var a: float = (box.position[axis] - origin) / velocity
		var b: float = (box.end[axis] - origin) / velocity
		near = maxf(near, minf(a, b))
		far = minf(far, maxf(a, b))
		if near > far:
			return false
	return true


func flow_to(destination: Vector2) -> PackedInt32Array:
	var queue := PackedInt32Array()
	queue.resize(CELLS)
	var path := PackedInt32Array()
	path.resize(CELLS)
	path.fill(-1)
	var start := cell_at(destination)
	if not open_cells[start] and not links[start].is_empty():
		start = links[start][0]
	path[start] = start
	queue[0] = start
	var cursor := 0
	var tail := 1
	while cursor < tail:
		var current := queue[cursor]
		cursor += 1
		for adjacent in links[current]:
			if path[adjacent] == -1:
				path[adjacent] = current
				queue[tail] = adjacent
				tail += 1
	return path


func waypoint(from: Vector2, flow: PackedInt32Array) -> Vector2:
	var cell := cell_at(from)
	if flow[cell] >= 0:
		return cell_point(flow[cell])
	for adjacent in links[cell]:
		if flow[adjacent] >= 0:
			return cell_point(adjacent)
	return from
