extends SceneTree

# Office campaign regression: stairwell floor switching (up and down, no
# loading), the kitchen master card unlocking doors, monitor spawners gated
# to their room, shooting a monitor dead, the boss damage soak dropping the
# stair card (which unlocks every stairwell door), and the full-campaign
# restart.

const Campaign := preload("res://scripts/sim/campaign.gd")
const CampaignData := preload("res://data/office/campaign.gd")
const GeometryLib := preload("res://scripts/sim/geometry.gd")

const DT := 1.0 / 60.0

# The stairwell ring of the placeholder floors: shaft [560,20,160,280]
# shrunk by the campaign's 24 px inset.
const RING := Rect2(584, 44, 112, 232)


## Tangent of the ring at the player's projected point — the walking
## direction that follows the spiral (negate it to descend).
func _ring_tangent(position: Vector2) -> Vector2:
	var c := position.clamp(RING.position, RING.end)
	var left := c.x - RING.position.x
	var right := RING.end.x - c.x
	var top := c.y - RING.position.y
	var bottom := RING.end.y - c.y
	var m := minf(minf(left, right), minf(top, bottom))
	var q := Vector2(c.x, RING.position.y) if m == top else (
		Vector2(c.x, RING.end.y) if m == bottom else (
		Vector2(RING.position.x, c.y) if m == left else Vector2(RING.end.x, c.y)))
	var next_point := _ring_point(_arc_of(q) + 2.0)
	return (next_point - q).normalized()


func _arc_of(p: Vector2) -> float:
	if p.y <= RING.position.y + 0.5:
		return p.x - RING.position.x
	if p.x >= RING.end.x - 0.5:
		return RING.size.x + (p.y - RING.position.y)
	if p.y >= RING.end.y - 0.5:
		return RING.size.x + RING.size.y + (RING.end.x - p.x)
	return RING.size.x + RING.size.y + RING.size.x + (RING.end.y - p.y)


func _ring_point(arc: float) -> Vector2:
	var perimeter := 2.0 * (RING.size.x + RING.size.y)
	arc = fposmod(arc, perimeter)
	if arc < RING.size.x:
		return Vector2(RING.position.x + arc, RING.position.y)
	arc -= RING.size.x
	if arc < RING.size.y:
		return Vector2(RING.end.x, RING.position.y + arc)
	arc -= RING.size.y
	if arc < RING.size.x:
		return Vector2(RING.end.x - arc, RING.end.y)
	arc -= RING.size.x
	return Vector2(RING.position.x, RING.end.y - arc)


func _initialize() -> void:
	var session: RefCounted = Campaign.new(CampaignData.build())
	session.submit_action(Campaign.Action.START)
	session.advance(DT)
	var failures := 0

	# 1) Start floor: the hero wakes on floor 3 (index 2).
	if session.active != 2 or session.floor_number != 3:
		print("OFFICE FAIL: start floor %d" % session.active)
		failures += 1

	# 1b) Nobody may spawn inside a wall or prop: a spawn inside a solid
	# jams the actor forever (the "invisible character" bug).
	if session.geometry.solid(session.player.position, GeometryLib.RADIUS):
		print("OFFICE FAIL: player spawns inside a solid at %s" % session.player.position)
		failures += 1
	for spawn in session.level.guards:
		if session.geometry.solid(GeometryLib.point(spawn), GeometryLib.RADIUS):
			print("OFFICE FAIL: guard spawns inside a solid: %s" % str(spawn))
			failures += 1

	# 1c) The campaign starts shotgun-only: keys beyond ownership are dead.
	session.submit_action(Campaign.Action.EQUIP_2, 0.0)
	session.advance(DT)
	if session.player.weapon != "mossberg":
		print("OFFICE FAIL: unowned slot switched weapons")
		failures += 1
	if (session.player.owned as Array) != ["mossberg"]:
		print("OFFICE FAIL: owned wrong at start: %s" % str(session.player.owned))
		failures += 1

	# 2) Climb: steer along the stairwell ring's tangent — a real walk around
	# the spiral; crossing the ring seam switches floors. The ring entry
	# sits under the stair door in the shaft's south wall.
	session.player.position = Vector2(630, 276)
	session.set_local_input(Vector2(0, -1), -PI / 2.0, false)
	session.advance(DT)  # initializes the ring parameter
	var switched := false
	var last_z: float = session.player_world_z()
	var monotonic := true
	for i in 900:
		session.set_local_input(_ring_tangent(session.player.position), -PI / 2.0, false)
		session.advance(DT)
		var z: float = session.player_world_z()
		if z + 0.4 < last_z:
			monotonic = false
		last_z = z
		if session.active == 3:
			switched = true
			break
	if not switched:
		print("OFFICE FAIL: stair climb never reached floor 4 (active=%d)" % session.active)
		failures += 1
	if not monotonic:
		print("OFFICE FAIL: height dipped while climbing")
		failures += 1

	# 3) Walk back down — backtracking is always free.
	var down := false
	for i in 900:
		session.set_local_input(-_ring_tangent(session.player.position), PI / 2.0, false)
		session.advance(DT)
		if session.active == 2:
			down = true
			break
	if not down:
		print("OFFICE FAIL: stair descent never returned to floor 3 (active=%d)" % session.active)
		failures += 1
	session.set_local_input(Vector2.ZERO, 0.0, false)

	# 4) The kitchen master card unlocks this floor's locked doors.
	session.player.position = Vector2(1280, 735)
	for i in 90:
		session.advance(DT)
	if not session.master_taken:
		print("OFFICE FAIL: master card not picked up")
		failures += 1
	var unlocked_floor := false
	var unlocked_server := false
	for fixture in session.geometry.fixtures:
		var rect: Rect2 = fixture.rect
		if rect.position == Vector2(860, 360) and bool(fixture.unlocked):
			unlocked_floor = true
		if rect.position == Vector2(860, 500) and bool(fixture.unlocked):
			unlocked_server = true
	if not unlocked_floor:
		print("OFFICE FAIL: office door lock not cleared")
		failures += 1
	if not unlocked_server:
		print("OFFICE FAIL: server door lock not cleared")
		failures += 1

	# 5) Shoot the СВ-1 monitor (its rect is the desk footprint) — the room
	# is unlocked by the master card by now.
	var guards_before: int = session.guards.size()
	session.player.position = Vector2(1000, 140)
	var target: Variant = _find_monitor(session, Vector2(900, 60))
	if target == null:
		print("OFFICE FAIL: SE monitor missing")
		failures += 1
	else:
		var aim: float = (target.rect.get_center() - session.player.position).angle()
		session.player.angle = aim
		session.submit_action(Campaign.Action.FIRE, aim)
		for i in 40:
			session.advance(DT)
		if bool(target.alive):
			print("OFFICE FAIL: monitor survived a point-blank desk shot")
			failures += 1

	# 6) Monitors hatch subagents while the player waits in their room (СВ-2).
	session.player.position = Vector2(1240, 260)
	var spawned := false
	for i in 700:
		session.advance(DT)
		if session.guards.size() > guards_before:
			spawned = true
			break
	if not spawned:
		print("OFFICE FAIL: no subagent hatched in the office")
		failures += 1
	# Leave before the fresh subagent's reaction timer ends; the corridor
	# must stay a rest zone.
	session.player.position = Vector2(790, 400)
	session.set_local_input(Vector2.ZERO, 0.0, false)
	session.advance(DT)

	# 7) The boss soaks five hits, falls on the sixth and drops the stair
	# card, which unlocks every stairwell door in the building.
	var boss: Dictionary = {}
	for guard in session.guards:
		if String(guard.get("role", "")) == "boss":
			boss = guard
			break
	if boss.is_empty():
		print("OFFICE FAIL: boss missing")
		failures += 1
	else:
		for i in 5:
			session._m()._hit_guard(boss, 0.0, true)
		if boss.health != 1 or boss.fallen:
			print("OFFICE FAIL: boss soak wrong (health=%d fallen=%s)" % [boss.health, boss.fallen])
			failures += 1
		session._m()._hit_guard(boss, 0.0, true)
		if not boss.fallen:
			print("OFFICE FAIL: boss did not fall on the killing hit")
			failures += 1
		# The stair card drops as a pickup at the boss — walk over to it.
		session.player.position = boss.position
		for i in 40:
			session.advance(DT)
		if not session.stair_taken:
			print("OFFICE FAIL: stair card not registered")
			failures += 1
		if session.wallet <= 0:
			print("OFFICE FAIL: wallet empty after the boss")
			failures += 1
		var stair_unlocked := true
		for floor_match in session.floors:
			# Floors whose stair door is free (the start floor) have no
			# stair lock at all — nothing to unlock there.
			var has_lock := false
			var ok := false
			for fixture in floor_match.geometry.fixtures:
				if String(fixture.get("lock", "")) == "stair":
					has_lock = true
					if bool(fixture.unlocked):
						ok = true
			if has_lock and not ok:
				stair_unlocked = false
		if not stair_unlocked:
			print("OFFICE FAIL: stair doors not unlocked on every floor")
			failures += 1

	# 8) A fall restarts the whole campaign.
	session.submit_action(Campaign.Action.RESTART)
	session.advance(DT)
	if session.active != 2 or session.stair_taken:
		print("OFFICE FAIL: restart did not reset the campaign")
		failures += 1

	if failures == 0:
		print("OFFICE OK floors=%d monitors=%d" % [session.floors.size(), _count_monitors(session)])
		quit(0)
	else:
		quit(1)


func _find_monitor(session: RefCounted, pos: Vector2) -> Variant:
	for monitor in session._m().monitors:
		var rect: Rect2 = monitor.rect
		if rect.position.distance_to(pos) < 1.0:
			return monitor
	return null


func _count_monitors(session: RefCounted) -> int:
	var alive := 0
	for floor_match in session.floors:
		for monitor in floor_match.monitors:
			if bool(monitor.alive):
				alive += 1
	return alive
