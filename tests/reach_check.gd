extends SceneTree

# Reachability regression: a BFS over every floor from its free entry (the
# spawn on the start floor, the open stairwell doorway on the others) must
# reach the floor's card with NO cards at all, and after unlocking the
# floor's own color — every pickup, every room's door approach, every
# monitor, every guard and every room interior. Catches furniture jammed
# into doorways and cards walled in by desks: the "can't take the card /
# can't enter the office" bug class.

const CampaignData := preload("res://data/office/campaign.gd")
const GeometryLib := preload("res://scripts/sim/geometry.gd")

const STEP := 8.0                                    # BFS grid step (sim px)
const CLEARANCE := GeometryLib.RADIUS + 2.0          # body + walking margin
const REACH := 20.0                                  # pickup range
const GUARD_REACH := 24.0


func _initialize() -> void:
	var campaign: Dictionary = CampaignData.build()
	var failures := 0
	for index in campaign.floors.size():
		failures += _check_floor(campaign.floors[index], index)
	if failures == 0:
		print("REACH OK floors=%d" % campaign.floors.size())
		quit(0)
	else:
		quit(1)


func _check_floor(level: Dictionary, index: int) -> int:
	var geometry := GeometryLib.new(level)
	var size := Vector2(level.size[0], level.size[1])
	var failures := 0

	# The entry: the spawn on the start floor, the open stairway doorway
	# (a gap in the south band of the shaft) on every other floor.
	var root := Vector2(level.start[0], level.start[1])
	if root.x < 0.0:
		root = _stair_door_center(level)
	if geometry.solid(root, CLEARANCE):
		print("REACH FAIL floor %d: entry blocked at %s" % [index, root])
		return 1

	# Pass 1 — pristine geometry: the floor's own card must sit in a free
	# zone, and every free doorway must be walkable through.
	var pristine := _bfs(geometry, size, root)
	for card in level.get("cards", []):
		if not _reachable_near(pristine, GeometryLib.point(card), REACH):
			print("REACH FAIL floor %d: card %s unreachable without cards (at %s)"
				% [index, card[2], str(card)])
			failures += 1
	for door in level.doors:
		if door.size() > 4 and String(door[4]) != "":
			continue
		if not _reachable_near(pristine, _door_center(door), REACH):
			print("REACH FAIL floor %d: free doorway jammed (at %s)" % [index, str(door)])
			failures += 1

	# Pass 2 — the floor's card unlocks its rooms: everything reachable.
	var lock := ""
	for door in level.doors:
		if door.size() > 4 and String(door[4]) != "":
			lock = String(door[4])
			break
	geometry.unlock(lock)
	var open := _bfs(geometry, size, root)
	for card in level.get("cards", []):
		if not _reachable_near(open, GeometryLib.point(card), REACH):
			print("REACH FAIL floor %d: card %s unreachable after unlock (at %s)"
				% [index, card[2], str(card)])
			failures += 1
	for stash in level.supplies:
		if not _reachable_near(open, GeometryLib.point(stash), REACH):
			print("REACH FAIL floor %d: supply unreachable (at %s)" % [index, str(stash)])
			failures += 1
	for entry in level.monitors:
		if not _monitor_reachable(open, GeometryLib.rectangle(entry)):
			print("REACH FAIL floor %d: monitor walled in (at %s)" % [index, str(entry)])
			failures += 1
	for spawn in level.guards:
		if not _reachable_near(open, GeometryLib.point(spawn), GUARD_REACH):
			print("REACH FAIL floor %d: guard unreachable (at %s)" % [index, str(spawn)])
			failures += 1
	for door in level.doors:
		if door.size() <= 4 or String(door[4]) == "":
			continue
		# Just inside the doorway: the room must take the body in.
		var inside := _door_center(door) + Vector2(CLEARANCE + 6.0, 0.0)
		if not _reachable_near(open, inside, 4.0):
			print("REACH FAIL floor %d: door approach blocked (at %s)" % [index, str(door)])
			failures += 1
	for room in level.rooms:
		if not _room_entered(open, GeometryLib.rectangle(room, 1)):
			print("REACH FAIL floor %d: room %s has no reachable spot" % [index, room[0]])
			failures += 1
	return failures


## The center of the doorway that opens into the stairwell shaft.
func _stair_door_center(level: Dictionary) -> Vector2:
	var shaft := Rect2(float(level.stairs[0]), float(level.stairs[1]),
		float(level.stairs[2]), float(level.stairs[3]))
	for door in level.doors:
		var rect := GeometryLib.rectangle(door)
		if rect.grow(2.0).intersects(shaft):
			return rect.get_center()
	return shaft.get_center()


func _door_center(door: Array) -> Vector2:
	return GeometryLib.rectangle(door).get_center()


## Flood-fills the walkable grid (4-way) from `root`; returns the set of
## reachable cell coordinates.
func _bfs(geometry: RefCounted, size: Vector2, root: Vector2) -> Dictionary:
	var cols := int(size.x / STEP) + 1
	var rows := int(size.y / STEP) + 1
	var seen := {}
	var queue: Array[Vector2i] = []
	var start := Vector2i(int(root.x / STEP), int(root.y / STEP))
	seen[start] = true
	queue.append(start)
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var point := Vector2(cell.x * STEP, cell.y * STEP)
		if geometry.solid(point, CLEARANCE):
			continue
		for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = cell + offset
			if next.x < 0 or next.y < 0 or next.x >= cols or next.y >= rows or seen.has(next):
				continue
			seen[next] = true
			queue.append(next)
	return seen


func _reachable_near(seen: Dictionary, target: Vector2, reach: float) -> bool:
	var span := int(ceil(reach / STEP))
	var cell := Vector2i(int(target.x / STEP), int(target.y / STEP))
	for dx in range(-span, span + 1):
		for dy in range(-span, span + 1):
			if not seen.has(cell + Vector2i(dx, dy)):
				continue
			var point := Vector2((cell.x + dx) * STEP, (cell.y + dy) * STEP)
			if point.distance_to(target) <= reach:
				return true
	return false


## A monitor sits on its desk (a solid): one clear approach on any of the
## four sides is enough to shoot the screen.
func _monitor_reachable(seen: Dictionary, rect: Rect2) -> bool:
	var half := rect.size * 0.5 + Vector2(CLEARANCE + 2.0, CLEARANCE + 2.0)
	var center := rect.get_center()
	for offset in [Vector2(0, half.y), Vector2(0, -half.y), Vector2(half.x, 0),
			Vector2(-half.x, 0)]:
		if _reachable_near(seen, center + offset, 8.0):
			return true
	return false


func _room_entered(seen: Dictionary, rect: Rect2) -> bool:
	var col0 := int(rect.position.x / STEP)
	var col1 := int(rect.end.x / STEP)
	var row0 := int(rect.position.y / STEP)
	var row1 := int(rect.end.y / STEP)
	for row in range(row0, row1 + 1):
		for col in range(col0, col1 + 1):
			if seen.has(Vector2i(col, row)):
				return true
	return false
