extends RefCounted

const Geometry = preload("res://scripts/geometry.gd")
enum Mode { READY, PLAY, PAUSE, DEAD, DONE }
enum Action { START, RESTART, PAUSE, DASH, STRIKE, FIRE }

const FALLEN := 1
const ALERT := 2
const DASHING := 4
const STRIKING := 8
const ACTOR_STRIDE := 9
const SHOT_STRIDE := 5
const STEP_DISTANCE := 48.0
const STEP_SETTLE := 0.10
const MAX_AMMO := 12


class Actor:
	var position := Vector2.ZERO
	var origin := Vector2.ZERO
	var angle := -PI / 2.0
	var shooter := false
	var alert := false
	var fallen := false
	var cooldown := 0.0
	var charge := 0.0
	var aim := -PI / 2.0
	var steps := 0.0
	var step_angle := -PI / 2.0
	var step_at := -1.0
	var recoil := 0.0


class Pulse:
	var position := Vector2.ZERO
	var velocity := Vector2.ZERO
	var friendly := false
	var life := 1.1
	var id := 0


var maps: Array
var map: Geometry
var mode := Mode.READY
var stage := 0
var epoch := 0
var tick := 0
var score := 0
var checkpoint := 0
var ammo := 8
var combo := 0
var remaining := 0
var player: Actor
var guards: Array[Actor] = []
var pickups: Array[Vector3] = []
var shots: Array[Pulse] = []

var _exit := Vector2.ZERO
var _elapsed := 0.0
var _flow := PackedInt32Array()
var _flow_in := 0.0
var _combo_left := 0.0
var _dash_cooldown := 0.0
var _dash_left := 0.0
var _dash_direction := Vector2.ZERO
var _strike_left := 0.0
var _shot_id := 0
var _sequence := -1
var _input_at := -1.0
var _input_direction := Vector2.ZERO
var _input_aim := -PI / 2.0
var _input_fire := false
var _pending := 0
var _pending_aim := -PI / 2.0
var _last_command_at := -1.0


func _init(level_maps: Array) -> void:
	maps = level_maps
	_load_stage(0)


func _load_stage(index: int) -> void:
	epoch += 1
	stage = index
	map = maps[index]
	player = Actor.new()
	player.position = Geometry.point(map.data.start)
	_exit = Geometry.point(map.data.exit)
	ammo = 8
	combo = 0
	_combo_left = 0.0
	_dash_left = 0.0
	_dash_cooldown = 0.0
	_strike_left = 0.0
	guards.clear()
	for spawn in map.data.guards:
		var guard := Actor.new()
		guard.position = Geometry.point(spawn)
		guard.origin = guard.position
		guard.shooter = spawn[2] == "shooter"
		guard.angle = spawn[3]
		guard.aim = guard.angle
		guards.append(guard)
	remaining = guards.size()
	pickups.clear()
	for stash in map.data.supplies:
		pickups.append(Vector3(stash[0], stash[1], 4))
	shots.clear()
	_flow = map.flow_to(player.position)
	_flow_in = 0.0
	_clear_input()


func _clear_input() -> void:
	_input_direction = Vector2.ZERO
	_input_aim = player.angle
	_input_fire = false
	_pending = 0
	_input_at = -1.0


func submit_input(revision: int, sequence: int, direction: Vector2, aim: float, fire: bool) -> void:
	if revision != epoch or sequence <= _sequence or mode != Mode.PLAY:
		return
	if not direction.is_finite() or not is_finite(aim):
		return
	_sequence = sequence
	_input_direction = direction.limit_length()
	_input_aim = wrapf(aim, -PI, PI)
	_input_fire = fire
	_input_at = _elapsed


func submit_action(revision: int, action: int, aim := -PI / 2.0) -> void:
	if revision != epoch or action < Action.START or action > Action.FIRE:
		return
	if action >= Action.DASH:
		if mode == Mode.PLAY and is_finite(aim):
			_pending |= 1 << action
			_pending_aim = wrapf(aim, -PI, PI)
		return
	if _elapsed - _last_command_at < .14:
		return
	_last_command_at = _elapsed
	match action:
		Action.START:
			if mode == Mode.DONE:
				score = 0
				checkpoint = 0
				_load_stage(0)
				mode = Mode.PLAY
			elif mode in [Mode.READY, Mode.PAUSE]:
				mode = Mode.PLAY
			elif mode == Mode.DEAD:
				_restart()
		Action.RESTART:
			if mode in [Mode.PLAY, Mode.PAUSE, Mode.DEAD]:
				_restart()
		Action.PAUSE:
			if mode in [Mode.PLAY, Mode.PAUSE]:
				mode = Mode.PAUSE if mode == Mode.PLAY else Mode.PLAY
				_clear_input()


func _restart() -> void:
	score = checkpoint
	_load_stage(stage)
	mode = Mode.PLAY


func advance(delta: float) -> void:
	tick += 1
	_elapsed += delta
	if mode != Mode.PLAY:
		return
	if _elapsed - _input_at > .35:
		_input_direction = Vector2.ZERO
		_input_fire = false
	_update_player(delta)
	_flow_in -= delta
	if _flow_in <= 0.0:
		_flow = map.flow_to(player.position)
		_flow_in = .18
	_update_guards(delta)
	if mode != Mode.PLAY:
		return
	_update_shots(delta)
	if mode != Mode.PLAY:
		return
	_collect()
	if remaining == 0 and player.position.distance_squared_to(_exit) < 625.0:
		score += 500
		checkpoint = score
		if stage + 1 == maps.size():
			mode = Mode.DONE
			_clear_input()
		else:
			_load_stage(stage + 1)


func _update_player(delta: float) -> void:
	_combo_left = maxf(0.0, _combo_left - delta)
	if _combo_left == 0.0:
		combo = 0
	player.cooldown = maxf(0.0, player.cooldown - delta)
	player.recoil = maxf(0.0, player.recoil - delta)
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	_strike_left = maxf(0.0, _strike_left - delta)
	if _strike_left == 0.0:
		player.angle = _pending_aim if _pending != 0 else _input_aim
	if _take(Action.DASH) and _dash_cooldown == 0.0:
		_dash_left = .14
		_dash_cooldown = .65
		_dash_direction = _input_direction.normalized() if not _input_direction.is_zero_approx() else Vector2.from_angle(player.angle)
	if _dash_left > 0.0:
		_move(player, _dash_direction * 600.0 * delta)
		_dash_left = maxf(0.0, _dash_left - delta)
	else:
		_move(player, _input_direction * 214.0 * delta)
	if _take(Action.STRIKE) and player.cooldown == 0.0:
		_strike_left = .17
		player.cooldown = .25
		for guard in guards:
			var offset := guard.position - player.position
			if not guard.fallen and offset.length_squared() <= 3721.0 and absf(angle_difference(player.angle, offset.angle())) < 1.16 and map.visible(player.position, guard.position):
				_knock_out(guard)
	var pressed_fire := _take(Action.FIRE)
	if (pressed_fire or _input_fire) and ammo > 0 and player.cooldown == 0.0:
		ammo -= 1
		player.cooldown = .18
		_launch(player, player.angle, 780.0, true)
		for index in guards.size():
			var guard := guards[index]
			if not guard.fallen and player.position.distance_squared_to(guard.position) < 42025.0 and map.visible(player.position, guard.position):
				_alert(guard, index)
	_pending = 0


func _take(action: int) -> bool:
	return (_pending & (1 << action)) != 0


func _move(actor: Actor, displacement: Vector2) -> void:
	var next := map.move_actor(actor.position, displacement)
	var travel := next - actor.position
	actor.position = next
	if travel.length_squared() > .0025:
		actor.steps = fposmod(actor.steps + travel.length() / STEP_DISTANCE, 1.0)
		actor.step_angle = travel.angle()
		actor.step_at = _elapsed


func _alert(guard: Actor, index: int) -> void:
	if not guard.alert:
		guard.alert = true
		guard.cooldown = .54 + (index % 3) * .11


func _update_guards(delta: float) -> void:
	for index in guards.size():
		var guard := guards[index]
		if guard.fallen:
			continue
		guard.recoil = maxf(0.0, guard.recoil - delta)
		var relative := player.position - guard.position
		var gap := relative.length()
		var direction := relative.angle()
		var visible := gap < 335.0 and map.visible(guard.position, player.position)
		if not guard.alert:
			guard.angle += delta * (.41 + (index % 3) * .17) * (1 if index % 2 else -1)
			if not guard.shooter:
				var phase := _elapsed * .66 + index * 1.6
				var drift := guard.origin + Vector2(cos(phase) * 20.0, sin(phase) * 17.0) - guard.position
				if drift.length_squared() > 4.0:
					_move(guard, drift.limit_length(1.0) * (delta * 28.0))
			if visible and (gap < 82.0 or (gap < 223.0 and absf(angle_difference(guard.angle, direction)) < 1.05)):
				_alert(guard, index)
			continue
		guard.cooldown -= delta
		if guard.charge > 0.0:
			guard.charge -= delta
			if guard.charge <= 0.0:
				_launch(guard, guard.aim, 260.0 + stage * 30.0, false)
			continue
		var attack_range := 205.0 if guard.shooter else 16.0
		if visible:
			guard.angle = direction
			if gap > attack_range:
				var speed := 87.0 if guard.shooter else 131.0 + stage * 9.0
				_move(guard, relative.limit_length(delta * speed))
		else:
			var route := map.waypoint(guard.position, _flow) - guard.position
			if route.length_squared() > 0.01:
				guard.angle = route.angle()
				var speed := 91.0 if guard.shooter else 119.0 + stage * 9.0
				_move(guard, route.limit_length(delta * speed))
		if visible and guard.shooter and gap <= attack_range and guard.cooldown <= 0.0:
			guard.aim = direction
			guard.charge = .31
			guard.cooldown = 1.28 - stage * .12
		if visible and gap < 17.0 and guard.cooldown < .1 and _dash_left == 0.0:
			_fail()
			return


func _launch(actor: Actor, angle: float, speed: float, friendly: bool) -> void:
	var shot := Pulse.new()
	_shot_id += 1
	shot.id = _shot_id
	shot.position = actor.position
	shot.velocity = Vector2.from_angle(angle) * speed
	shot.friendly = friendly
	actor.recoil = .12
	shots.append(shot)


func _update_shots(delta: float) -> void:
	for shot in shots:
		if shot.life <= 0.0:
			continue
		var subdivisions := maxi(1, ceili(shot.velocity.length() * delta / 4.0))
		var movement := shot.velocity * (delta / subdivisions)
		for subdivision in subdivisions:
			shot.position += movement
			if map.solid(shot.position, 1.0):
				shot.life = 0.0
				break
			if shot.friendly:
				for guard in guards:
					if not guard.fallen and shot.position.distance_squared_to(guard.position) < 169.0:
						_knock_out(guard)
						shot.life = 0.0
						break
				if shot.life == 0.0:
					break
			elif _dash_left == 0.0 and shot.position.distance_squared_to(player.position) < Geometry.RADIUS * Geometry.RADIUS:
				_fail()
				return
		shot.life -= delta
	for index in range(shots.size() - 1, -1, -1):
		if shots[index].life <= 0.0:
			shots.remove_at(index)


func _knock_out(guard: Actor) -> void:
	if guard.fallen:
		return
	guard.fallen = true
	remaining -= 1
	combo += 1
	_combo_left = 3.2
	score += combo * 100
	if guard.shooter:
		pickups.append(Vector3(guard.position.x, guard.position.y, 2))
	if remaining == 0:
		for shot in shots:
			if not shot.friendly:
				shot.life = 0.0


func _collect() -> void:
	for index in range(pickups.size() - 1, -1, -1):
		var item := pickups[index]
		if ammo < MAX_AMMO and player.position.distance_squared_to(Vector2(item.x, item.y)) < 400.0:
			ammo = mini(MAX_AMMO, ammo + int(item.z))
			pickups.remove_at(index)


func _fail() -> void:
	player.fallen = true
	mode = Mode.DEAD
	shots.clear()
	_clear_input()


func snapshot() -> Dictionary:
	var actors := PackedFloat32Array()
	_pack_actor(actors, player, int(_dash_left > 0.0) * DASHING | int(_strike_left > 0.0) * STRIKING)
	for guard in guards:
		_pack_actor(actors, guard, 0)
	var loot := PackedVector2Array()
	for pickup in pickups:
		loot.append(Vector2(pickup.x, pickup.y))
	var pulses := PackedFloat32Array()
	for shot in shots:
		pulses.append_array(PackedFloat32Array([shot.id, shot.position.x, shot.position.y, shot.velocity.angle(), int(shot.friendly)]))
	return {
		"epoch": epoch, "tick": tick, "stage": stage, "mode": mode, "ammo": ammo,
		"score": score, "combo": combo, "left": remaining, "actors": actors,
		"loot": loot, "shots": pulses,
	}


func _pack_actor(values: PackedFloat32Array, actor: Actor, status: int) -> void:
	var flags := status | (int(actor.alert) * ALERT) | (int(actor.fallen) * FALLEN)
	var gait := clampf(1.0 - (_elapsed - actor.step_at) / STEP_SETTLE, 0.0, 1.0)
	values.append_array(PackedFloat32Array([
		actor.position.x, actor.position.y, actor.angle, actor.steps, actor.step_angle,
		gait, flags, maxf(0.0, actor.charge), actor.recoil,
	]))
