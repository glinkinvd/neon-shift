extends SceneTree

# Smoke test for the pure simulation: a scripted bot must clear the test
# range and reach the exit within 120 s of simulated time.

const Sim := preload("res://scripts/sim/match.gd")
const LevelData := preload("res://data/test_level.gd")
const DT := 1.0 / 60.0
const BUDGET := 120.0
const STALL_LIMIT := 40.0


func _initialize() -> void:
	var session: RefCounted = Sim.new(LevelData.LEVEL)
	var previous := {}
	var frame := 0
	var elapsed := 0.0
	var stall := 0.0
	var best: int = session.remaining
	var deaths := 0
	var stuck_at: Vector2 = session.player.position
	var stuck_time := 0.0
	var next_dash := 3.0
	var next_equip := 5.0
	var equip_index := 0
	while elapsed < BUDGET and session.mode != Sim.Mode.DONE:
		frame += 1
		elapsed += DT
		if session.mode == Sim.Mode.READY:
			session.submit_action(Sim.Action.START)
		elif session.mode == Sim.Mode.DEAD:
			deaths += 1
			session.submit_action(Sim.Action.START)
			previous.clear()
		var player: Dictionary = session.player
		var target: Dictionary = {}
		var target_gap := INF
		for guard in session.guards:
			if guard.fallen:
				continue
			var gap: float = player.position.distance_to(guard.position)
			if gap < target_gap:
				target_gap = gap
				target = guard
		var goal: Vector2 = target.position if not target.is_empty() else session.exit
		var seen: bool = not target.is_empty() and session.geometry.visible(player.position, target.position)
		var aim: float = (goal - player.position).angle()
		if not target.is_empty():
			var before: Vector2 = previous.get(target.index, target.position)
			var lead: Vector2 = (target.position - before) * (target_gap / 805.0 / DT)
			aim = (target.position + lead - player.position).angle()
			previous[target.index] = target.position
		var flow: PackedInt32Array = session.geometry.flow_to(goal)
		var waypoint: Vector2 = session.geometry.waypoint(player.position, flow)
		var direction: Vector2 = waypoint - player.position
		if direction.length() < 8.0:
			direction = goal - player.position
		if seen and target_gap < 110.0:
			direction = player.position - target.position
		if direction.length() > 1.0:
			direction = direction.normalized()
		# wedged against a wall or fixture: smash forward with the baton
		if player.position.distance_to(stuck_at) < 2.0:
			stuck_time += DT
		else:
			stuck_time = 0.0
			stuck_at = player.position
		if stuck_time > 0.5:
			session.submit_action(Sim.Action.STRIKE, aim)
		var stock: Dictionary = player.inventory[player.weapon]
		if stock.loaded == 0 and stock.reserve > 0:
			session.submit_action(Sim.Action.RELOAD, aim)
		if elapsed >= next_dash:
			next_dash = elapsed + 3.0
			session.submit_action(Sim.Action.DASH, aim)
		if elapsed >= next_equip:
			next_equip = elapsed + 5.0
			session.submit_action(Sim.Action.EQUIP_0 + equip_index, aim)
			equip_index = (equip_index + 1) % 3
		session.set_local_input(direction, aim, seen and frame % 2 == 0)
		session.advance(DT)
		if session.remaining < best:
			best = session.remaining
			stall = 0.0
		else:
			stall += DT
		if stall > STALL_LIMIT:
			break
	if session.mode == Sim.Mode.DONE and session.remaining == 0 and session.score > 0:
		print("SMOKE OK time=%.1fs score=%d guards=%d/%d deaths=%d frames=%d" % [
			elapsed, session.score, session.total - session.remaining, session.total, deaths, frame])
		quit(0)
	else:
		_report(session, elapsed, best, deaths, frame)
		quit(1)


func _report(session: RefCounted, elapsed: float, best: int, deaths: int, frame: int) -> void:
	print("SMOKE FAIL time=%.1fs mode=%d score=%d remaining=%d best=%d total=%d deaths=%d frames=%d" % [
		elapsed, session.mode, session.score, session.remaining, best, session.total, deaths, frame])
	var stock: Dictionary = session.player.inventory[session.player.weapon]
	print("  player pos=%s weapon=%s loaded=%d reserve=%d dash_cd=%.2f" % [
		session.player.position, session.player.weapon, stock.loaded, stock.reserve,
		session.player.dash_cd])
	for guard in session.guards:
		if guard.fallen:
			continue
		print("  guard#%d %s pos=%s state=%s alert=%s charge=%.2f" % [
			guard.index, guard.role, guard.position, guard.state, guard.alert, guard.charge])
