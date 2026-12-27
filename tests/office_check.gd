extends SceneTree

# Office campaign regression: stairwell floor switching (up and down, no
# loading), the kitchen master card unlocking doors, monitor spawners gated
# to their room, shooting a monitor dead, the boss damage soak dropping the
# stair card (which unlocks every stairwell door), and the full-campaign
# restart.

const Campaign := preload("res://scripts/sim/campaign.gd")
const CampaignData := preload("res://data/office/campaign.gd")

const DT := 1.0 / 60.0


func _initialize() -> void:
	var session: RefCounted = Campaign.new(CampaignData.build())
	session.submit_action(Campaign.Action.START)
	session.advance(DT)
	var failures := 0

	# 1) Start floor: the hero wakes on floor 3 (index 2).
	if session.active != 2 or session.floor_number != 3:
		print("OFFICE FAIL: start floor %d" % session.active)
		failures += 1

	# 2) Climb: walk the stairwell ring; crossing the seam switches floors.
	session.player.position = Vector2(1344, 230)
	session.set_local_input(Vector2(0, -1), -PI / 2.0, false)
	session.advance(DT)  # initializes the ring parameter
	var switched := false
	var last_z: float = session.player_world_z()
	var monotonic := true
	for i in 600:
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
	session.set_local_input(Vector2(0, 1), PI / 2.0, false)
	var down := false
	for i in 600:
		session.advance(DT)
		if session.active == 2:
			down = true
			break
	if not down:
		print("OFFICE FAIL: stair descent never returned to floor 3 (active=%d)" % session.active)
		failures += 1
	session.set_local_input(Vector2.ZERO, 0.0, false)

	# 4) The kitchen master card unlocks this floor's locked doors.
	session.player.position = Vector2(1350, 700)
	for i in 90:
		session.advance(DT)
	if not session.master_taken:
		print("OFFICE FAIL: master card not picked up")
		failures += 1
	var unlocked_floor := false
	var unlocked_server := false
	for fixture in session.geometry.fixtures:
		var rect: Rect2 = fixture.rect
		if rect.position == Vector2(860, 100) and bool(fixture.unlocked):
			unlocked_floor = true
		if rect.position == Vector2(860, 380) and bool(fixture.unlocked):
			unlocked_server = true
	if not unlocked_floor:
		print("OFFICE FAIL: office door lock not cleared")
		failures += 1
	if not unlocked_server:
		print("OFFICE FAIL: server door lock not cleared")
		failures += 1

	# 5) Shoot the ЮВ monitor (its rect is the desk footprint).
	var guards_before: int = session.guards.size()
	session.player.position = Vector2(1000, 545)
	var target: Variant = _find_monitor(session, Vector2(920, 580))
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

	# 6) Monitors hatch subagents while the player waits in their room (СВ).
	session.player.position = Vector2(1240, 200)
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
