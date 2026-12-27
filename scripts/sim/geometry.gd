extends RefCounted

# Simulation geometry for one level: obstacles, breakable fixtures, vision,
# sound attenuation and flow-field navigation. Ported from the browser
# version (world-geometry.js); units are simulation pixels.

const RADIUS := 10.0
const CELL := 14.0
const FLOW_CACHE := 512
const WALL_TRANSMISSION := 0.86
const SOFT_TRANSMISSION := 0.74

var size := Vector2.ZERO
var cols := 0
var rows := 0
var cells := 0
var obstacles: Array[Rect2] = []
var opaque: Array[bool] = []
var powers: Array[float] = []
var fixtures: Array[Dictionary] = []
var open_cells := PackedByteArray()
var links: Array[PackedInt32Array] = []
var _walls: Array[Rect2] = []
var _props: Array[Rect2] = []
var _flows := {}
var _pending := {}
var _budget := 0
var _last_complete := false
var _visited := PackedInt32Array()
var _generation := 0


func _init(level: Dictionary) -> void:
	size = Vector2(level.size[0], level.size[1])
	cols = ceili(size.x / CELL)
	rows = ceili(size.y / CELL)
	cells = cols * rows
	for box in level.walls:
		_walls.append(rectangle(box))
	for box in level.doors:
		var lock := String(box[4]) if box.size() > 4 else ""
		# A free doorway is a plain passage: no fixture, nothing to open or
		# break — the body and the sight line just go through.
		if lock == "":
			continue
		fixtures.append({"rect": rectangle(box), "kind": "door", "health": 2,
			"broken": false, "lock": lock})
	for box in level.glass:
		fixtures.append({"rect": rectangle(box), "kind": "glass", "health": 1, "broken": false})
	for prop in level.props:
		_props.append(rectangle(prop, 1))
	# Plywood partitions are low walls: solid and opaque for the sim, rendered
	# short by the world builder (they live in a separate array only for art).
	for partition in level.get("partitions", []):
		_props.append(rectangle(partition, 0))
	_rebuild()


## Rebuilds the obstacle list and navigation after a fixture changed.
func _rebuild() -> void:
	obstacles.clear()
	opaque.clear()
	powers.clear()
	for rect in _walls:
		obstacles.append(rect)
		opaque.append(true)
		powers.append(WALL_TRANSMISSION)
	for rect in _props:
		obstacles.append(rect)
		opaque.append(true)
		powers.append(SOFT_TRANSMISSION)
	for fixture in fixtures:
		if fixture.broken:
			continue
		obstacles.append(fixture.rect)
		# Glass stops bullets and mutes sound but is transparent for vision.
		opaque.append(fixture.kind != "glass")
		powers.append(SOFT_TRANSMISSION)
	_build_navigation()
	_flows.clear()


func _refresh_obstacles() -> void:
	obstacles.clear()
	opaque.clear()
	powers.clear()
	for rect in _walls:
		obstacles.append(rect)
		opaque.append(true)
		powers.append(WALL_TRANSMISSION)
	for rect in _props:
		obstacles.append(rect)
		opaque.append(true)
		powers.append(SOFT_TRANSMISSION)
	for fixture in fixtures:
		if fixture.broken:
			continue
		obstacles.append(fixture.rect)
		# Glass stops bullets and mutes sound but is transparent for vision.
		opaque.append(fixture.kind != "glass")
		powers.append(SOFT_TRANSMISSION)


func _refresh_cell(cell: int) -> void:
	var center := cell_point(cell)
	open_cells[cell] = int(center.x >= 0.0 and center.x < size.x
		and center.y >= 0.0 and center.y < size.y and not solid(center, RADIUS))


func _link_cell(cell: int) -> void:
	var adjacent := PackedInt32Array()
	var north := cell >= cols and open_cells[cell - cols]
	var south := cell < cells - cols and open_cells[cell + cols]
	var west := cell % cols > 0 and open_cells[cell - 1]
	var east := cell % cols < cols - 1 and open_cells[cell + 1]
	if north:
		adjacent.append(cell - cols)
	if south:
		adjacent.append(cell + cols)
	if west:
		adjacent.append(cell - 1)
	if east:
		adjacent.append(cell + 1)
	# Diagonal steps need both orthogonal neighbours open, otherwise the
	# straight line between the cell centres clips the obstacle corner —
	# the classic stuck-on-a-corner artifact of 4-way grids.
	if north and west and open_cells[cell - cols - 1]:
		adjacent.append(cell - cols - 1)
	if north and east and open_cells[cell - cols + 1]:
		adjacent.append(cell - cols + 1)
	if south and west and open_cells[cell + cols - 1]:
		adjacent.append(cell + cols - 1)
	if south and east and open_cells[cell + cols + 1]:
		adjacent.append(cell + cols + 1)
	links[cell] = adjacent


func _build_navigation() -> void:
	open_cells.resize(cells)
	_visited.resize(cells)
	_visited.fill(0)
	links.clear()
	links.resize(cells)
	for cell in cells:
		_refresh_cell(cell)
	for cell in cells:
		_link_cell(cell)


## After one fixture changed, refresh only the nav cells whose openness
## can differ (centers within RADIUS of the rect) plus the border ring
## whose links point into them — a full-grid rebuild here was the freeze
## on every door and glass panel.
func _rebuild_region(rect: Rect2) -> void:
	_refresh_obstacles()
	var region := rect.grow(RADIUS + 2.0 * CELL)
	var col0 := clampi(floori(region.position.x / CELL) - 1, 0, cols - 1)
	var row0 := clampi(floori(region.position.y / CELL) - 1, 0, rows - 1)
	var col1 := clampi(floori(region.end.x / CELL) + 1, 0, cols - 1)
	var row1 := clampi(floori(region.end.y / CELL) + 1, 0, rows - 1)
	for row in range(row0, row1 + 1):
		for col in range(col0, col1 + 1):
			_refresh_cell(row * cols + col)
	for row in range(maxi(row0 - 1, 0), mini(row1 + 1, rows - 1) + 1):
		for col in range(maxi(col0 - 1, 0), mini(col1 + 1, cols - 1) + 1):
			_link_cell(row * cols + col)


## Damages a breakable fixture. force smashes it outright, otherwise one hit
## point is removed. Returns true when the fixture broke (and rebuilds nav).
func break_fixture(rect: Rect2, force: bool) -> bool:
	for fixture in fixtures:
		if fixture.broken or fixture.rect != rect:
			continue
		# Card-locked doors never break: the matching card is the only key.
		if String(fixture.get("lock", "")) != "":
			return false
		if not force:
			fixture.health -= 1
			if fixture.health > 0:
				return false
		fixture.broken = true
		_after_breach(rect)
		return true
	return false


## Shared post-breach work: rebuild the region's nav cells and park every
## cached flow field for a staggered refresh (a full drop here made every
## guard rebuild a BFS in the same frame — see begin_frame).
func _after_breach(rect: Rect2) -> void:
	_rebuild_region(rect)
	for root in _flows.keys():
		_pending[root] = _flows[root]
	_flows.clear()


## The matching card opens every intact fixture carrying the lock right
## away: the leaf goes away, the passage and the sight line open (the world
## hides the leaf and greens the LED).
func unlock(lock_id: String) -> void:
	for fixture in fixtures:
		if String(fixture.get("lock", "")) == lock_id and not fixture.broken:
			fixture.broken = true
			_after_breach(fixture.rect)


## Called once per sim frame; bounds how many stale flow fields refresh
## per frame so a fixture break never spikes the frame time.
func begin_frame() -> void:
	_budget = 2


func solid(position: Vector2, radius: float, ignore_fixtures := false) -> bool:
	if position.x < 0.0 or position.y < 0.0 or position.x >= size.x or position.y >= size.y:
		return true
	var base := _walls.size() + _props.size()
	var limit := base if ignore_fixtures else obstacles.size()
	var radius_squared := radius * radius
	for index in limit:
		var box := obstacles[index]
		var dx := position.x - clampf(position.x, box.position.x, box.end.x)
		var dy := position.y - clampf(position.y, box.position.y, box.end.y)
		if dx * dx + dy * dy < radius_squared:
			return true
	return false


func move_actor(position: Vector2, movement: Vector2) -> Vector2:
	var next := position + Vector2(movement.x, 0.0)
	if solid(next, RADIUS):
		next.x = position.x
	var vertical := next + Vector2(0.0, movement.y)
	return next if solid(vertical, RADIUS) else vertical


## Line of sight. Glass is transparent; `ignored` skips one rect (self).
func visible(from: Vector2, to: Vector2, ignored := Rect2()) -> bool:
	var delta := to - from
	for index in obstacles.size():
		if not opaque[index]:
			continue
		var box := obstacles[index]
		if ignored.has_area() and box == ignored:
			continue
		if _intersects_segment(from, delta, box):
			return false
	return true


func clear_shot(from: Vector2, to: Vector2) -> bool:
	return visible(from, to)


func can_move_direct(from: Vector2, to: Vector2) -> bool:
	return visible(from, to) and not solid(from, RADIUS) and not solid(to, RADIUS)


## Whether a straight run keeps the actor's body clear of obstacles —
## unlike visible(), which tests the bare segment line and happily sends
## a 10 px body grazing a corner it will then bump into and stall on.
func can_walk_direct(from: Vector2, to: Vector2) -> bool:
	var delta := to - from
	var length := delta.length()
	if length < 0.001:
		return not solid(from, RADIUS - 1.0)
	var steps := maxi(int(length / (CELL * 0.5)), 1)
	for i in steps + 1:
		if solid(from + delta * (float(i) / steps), RADIUS - 1.0):
			return false
	return true


## Breadth-first flow field towards `destination`, cached per target cell.
## When `stop_at` (a cell index) is labelled the search stops early: the
## chain from that cell back to the destination is already complete, which
## keeps the per-frame cost low for guards close to their goal. Fully
## explored fields are cached until a fixture breaks (see _rebuild).
func flow_to(destination: Vector2, stop_at := -1) -> PackedInt32Array:
	var root := cell_at(destination)
	if not open_cells[root]:
		if links[root].is_empty():
			var blank := PackedInt32Array()
			blank.resize(cells)
			blank.fill(-1)
			return blank
		root = links[root][0]
	if _flows.has(root):
		return _flows[root]
	if _pending.has(root):
		# A cached route invalidated by a fixture break. Refresh at most
		# _budget fields per frame; until then the stale route — still
		# walkable, just not through the new hole — keeps guards moving.
		if _budget > 0:
			_budget -= 1
			_pending.erase(root)
			var fresh := _search(root, -1)
			_flows[root] = fresh
			return fresh
		return _pending[root]
	var path := _search(root, stop_at)
	if _last_complete:
		if _flows.size() >= FLOW_CACHE:
			_flows.erase(_flows.keys()[0])
		_flows[root] = path
	return path


## One breadth-first pass from `root`; when `stop_at` is labelled the
## search ends early (incomplete results are never cached).
func _search(root: int, stop_at: int) -> PackedInt32Array:
	_generation += 1
	var generation := _generation
	var path := PackedInt32Array()
	path.resize(cells)
	path.fill(-1)
	var queue := PackedInt32Array()
	queue.resize(cells)
	path[root] = root
	_visited[root] = generation
	queue[0] = root
	var head := 0
	var tail := 1
	_last_complete = true
	while head < tail:
		var current := queue[head]
		head += 1
		for adjacent in links[current]:
			if _visited[adjacent] == generation:
				continue
			_visited[adjacent] = generation
			path[adjacent] = current
			if adjacent == stop_at:
				head = tail
				_last_complete = false
				break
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


static func point(values: Array) -> Vector2:
	return Vector2(values[0], values[1])


static func rectangle(values: Array, offset := 0) -> Rect2:
	return Rect2(values[offset], values[offset + 1], values[offset + 2], values[offset + 3])


func cell_at(position: Vector2) -> int:
	var column := clampi(floori(position.x / CELL), 0, maxi(cols - 1, 0))
	var row := clampi(floori(position.y / CELL), 0, maxi(rows - 1, 0))
	return row * cols + column


@warning_ignore("integer_division")
func cell_point(cell: int) -> Vector2:
	return Vector2((cell % cols + 0.5) * CELL, (cell / cols + 0.5) * CELL)


static func circle_hits(center: Vector2, radius: float, box: Rect2) -> bool:
	var closest := center.clamp(box.position, box.end)
	return center.distance_squared_to(closest) < radius * radius


static func line_intersects(a: Vector2, b: Vector2, box: Rect2) -> bool:
	return _intersects_segment(a, b - a, box)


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
