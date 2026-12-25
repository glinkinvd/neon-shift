extends SceneTree

const GEO = preload("res://scripts/geometry.gd")
const MATCH = preload("res://scripts/match.gd")
const STEP := 1.0 / 60.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var maps: Array = []
	for index in GEO.DATA.LEVELS.size():
		maps.append(GEO.new(index))
	var session := MATCH.new(maps)
	session.submit_action(session.epoch, MATCH.Action.START)
	var target := Vector2.ZERO
	var previous: Dictionary = {}
	var last_stage := -1
	var visited: Array[int] = []
	for frame in 60 * 190:
		if session.mode != MATCH.Mode.PLAY:
			break
		var changed := last_stage != session.stage
		if changed:
			last_stage = session.stage
			visited.append(session.stage)
			previous.clear()
		if frame % 7 == 0 or changed:
			target = _plan(session)
		var origin := session.player.position
		var movement := ((target - origin) / (214.0 * STEP)).limit_length()
		var aim := session.player.angle
		var action := -1
		var gap := 235.0
		for guard in session.guards:
			var distance := origin.distance_to(guard.position)
			if guard.fallen or distance >= gap or not session.map.visible(origin, guard.position):
				continue
			gap = distance
			var before: Vector2 = previous.get(guard, guard.position)
			var intercept: Vector2 = guard.position + (guard.position - before) * (distance / 780.0 / STEP)
			aim = (intercept - origin).angle()
			action = MATCH.Action.STRIKE if distance < 58.0 else MATCH.Action.FIRE
		for guard in session.guards:
			previous[guard] = guard.position
		var dash := false
		for shot in session.shots:
			var offset := origin - shot.position
			if shot.friendly or shot.life <= 0.0 or session._dash_cooldown > 0.0 or offset.length() > 57 or offset.dot(shot.velocity) <= 0.0:
				continue
			if absf(offset.cross(shot.velocity.normalized())) > 15.0:
				continue
			var evade := shot.velocity.orthogonal().normalized()
			if session.map.solid(origin + evade * 42.0, GEO.RADIUS):
				evade = -evade
			movement = evade
			dash = true
			break
		session.submit_input(session.epoch, frame, movement, aim, false)
		if dash:
			session.submit_action(session.epoch, MATCH.Action.DASH, aim)
		elif action >= 0:
			session.submit_action(session.epoch, action, aim)
		session.advance(STEP)
	print("Complete run: mode=%d stages=%s score=%d left=%d position=%s" % [session.mode, str(visited), session.score, session.remaining, session.player.position])
	quit(0 if session.mode == MATCH.Mode.DONE and visited == [0, 1, 2] else 1)

func _plan(session: MATCH) -> Vector2:
	var here := session.player.position
	var goal := GEO.point(session.map.data.exit)
	if session.remaining == 0 and here.distance_squared_to(goal) < 1521:
		return goal
	var flow := session.map.flow_to(here)
	var start := GEO.cell_at(here)
	if flow[start] < 0:
		for neighbor in session.map.links[start]:
			if flow[neighbor] == neighbor:
				start = neighbor
				break
	var queue := PackedInt32Array([start])
	var cursor := 0
	var selected := start
	while cursor < queue.size():
		var cell := queue[cursor]
		var point := GEO.cell_point(cell)
		cursor += 1
		if _valid_target(session, point, goal):
			selected = cell
			break
		for next in session.map.links[cell]:
			if next != cell and flow[next] == cell:
				queue.append(next)
	while selected != start and flow[selected] >= 0 and flow[selected] != start:
		selected = flow[selected]
	return GEO.cell_point(selected)

func _valid_target(session: MATCH, point: Vector2, goal: Vector2) -> bool:
	if session.remaining == 0:
		return point.distance_squared_to(goal) < 195
	if session.ammo <= 2:
		for pickup in session.pickups:
			if point.distance_squared_to(Vector2(pickup.x, pickup.y)) < 169:
				return true
	var attack_range := 190.0 if session.ammo > 2 else (56.0 if session.ammo == 0 or not session.pickups.is_empty() else 160.0)
	for guard in session.guards:
		if not guard.fallen and guard.position.distance_squared_to(point) < attack_range * attack_range and session.map.visible(point, guard.position):
			return true
	return false
