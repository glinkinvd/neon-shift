extends RefCounted

## Match simulation: pure logic, no nodes. Owns the player, the guard AI
## (full port of guard-ai.js), shots, pickups, scoring and the event stream.
## Units are simulation pixels; one tick is 1/60 s. Consumed by game.gd.

const Geometry := preload("res://scripts/sim/geometry.gd")
const Weapons := preload("res://scripts/weapons.gd")

enum Mode { READY, PLAY, PAUSE, DEAD, DONE }
enum Action { START, RESTART, PAUSE, DASH, STRIKE, FIRE, RELOAD, EQUIP_0, EQUIP_1, EQUIP_2 }

const STEP_DISTANCE := 48.0
const STEP_SETTLE := 0.10
const WALK_SPEED := 214.0
const DASH_SPEED := 600.0
const DASH_TIME := 0.14
const DASH_COOLDOWN := 0.65
const STRIKE_TIME := 0.17
const STRIKE_REACH := 61.0
const STRIKE_ARC := 1.16
const STRIKE_COOLDOWN := 0.25
const KICK_REACH := 66.0
const EMPTY_COOLDOWN := 0.23
const EQUIP_COOLDOWN := 0.14
const COMBO_WINDOW := 3.2
const PICKUP_RANGE := 20.0
const EXIT_RANGE := 25.0
const GUARD_HIT_RADIUS := 13.0
const MELEE_RANGE := 22.0
const MELEE_ARC := 0.8
const INPUT_TIMEOUT := 0.5
const MAX_EVENTS := 500
const MONITOR_SCORE := 75
const SPAWN_INTERVAL := 5.5
const SPAWN_CAP := 3
const BUMP_NOTICE_COOLDOWN := 1.2

const STATE_PATROL := "Patrol"
const STATE_INVESTIGATE := "Investigate"
const STATE_CHASE := "Alert/Chase"
const STATE_ATTACK := "Attack"
const STATE_COVER := "Take Cover"

const ROLES := {
	"patrol": {"weapon": "", "range": 16.0, "speed": 131.0, "path_speed": 119.0,
		"windup": 0.0, "recovery": 0.65, "speed_shot": 0.0, "spread": [0.0], "volley": 1},
	"shooter": {"weapon": "glock", "range": 205.0, "speed": 87.0, "path_speed": 91.0,
		"windup": 0.31, "recovery": 1.28, "speed_shot": 270.0, "spread": [0.0], "volley": 1,
		"signal": Color("ff629f")},
	"breacher": {"weapon": "mossberg", "range": 132.0, "speed": 104.0, "path_speed": 105.0,
		"windup": 0.52, "recovery": 1.65, "speed_shot": 328.0,
		"spread": [-0.19, -0.095, 0.0, 0.095, 0.19], "volley": 1, "signal": Color("ffb06e")},
	"gunner": {"weapon": "p90", "range": 196.0, "speed": 80.0, "path_speed": 91.0,
		"windup": 0.40, "recovery": 1.82, "speed_shot": 298.0, "spread": [0.0], "volley": 3,
		"signal": Color("7ceaff")},
	"boss": {"weapon": "p90", "range": 250.0, "speed": 78.0, "path_speed": 86.0,
		"windup": 0.45, "recovery": 1.5, "speed_shot": 300.0, "spread": [0.0], "volley": 4,
		"signal": Color("ff5c5c")},
}

var geometry: Geometry
var mode := Mode.READY
var cleared := false
var stage := 0
var clock := 0.0
var score := 0
var checkpoint := 0
var combo := 0
var combo_left := 0.0
## Hit-stop micro-freezes were removed (they read as stutter during gun
## fights and door breaches); the mechanism stays dormant in case a
## tiny juice value ever comes back.
var hit_stop := 0.0
var remaining := 0
var total := 0
var level_name := ""
var exit := Vector2.ZERO
var player: Dictionary
var guards: Array[Dictionary] = []
var shots: Array[Dictionary] = []
var pickups: Array[Dictionary] = []
var events: Array = []
var rooms: Array[Dictionary] = []
var monitors: Array[Dictionary] = []
var cards_taken := {}

## The aikido ladder: each card color has its floor, its door locks, its
## pickup art and its label word.
const CARD_WORDS := {
	"white": "БЕЛАЯ", "yellow": "ЖЁЛТАЯ", "orange": "ОРАНЖЕВАЯ", "black": "ЧЁРНАЯ",
}

var _level: Dictionary
var _bump_at := -10.0
var _pending := 0
var _pending_aim := 0.0
var _input_direction := Vector2.ZERO
var _input_aim := 0.0
var _input_fire := false
var _fire_edge := false
var _input_at := -1.0
var _dash_direction := Vector2.ZERO
var _shot_id := 0


func _init(level: Dictionary) -> void:
	_level = level
	level_name = level.name
	exit = Geometry.point(level.get("exit", [-99999.0, -99999.0]))
	_load()


func _load() -> void:
	geometry = Geometry.new(_level)
	player = {
		"position": Geometry.point(_level.start), "angle": -PI / 2.0, "aim": -PI / 2.0,
		"steps": 0.0, "step_angle": 0.0, "step_at": -10.0, "gait": 0.0, "fallen": false,
		# The office campaign starts shotgun-only (the intro pulls it from
		# the pocket); the other slots are vending purchases.
		"weapon": "mossberg", "owned": ["mossberg"], "inventory": {},
		"cooldown": 0.0, "reload_left": 0.0,
		"dash_left": 0.0, "dash_cd": 0.0, "strike_left": 0.0, "recoil": 0.0,
	}
	for id in Weapons.IDS:
		if (player.owned as Array).has(id):
			var spec: Dictionary = Weapons.SPECS[id]
			player.inventory[id] = {"loaded": spec.loaded, "reserve": spec.reserve}
	guards.clear()
	var index := 0
	for spawn in _level.guards:
		var role: Dictionary = ROLES[spawn[2]]
		guards.append({
			"position": Geometry.point(spawn), "origin": Geometry.point(spawn),
			"angle": spawn[3], "aim": spawn[3], "origin_angle": spawn[3],
			"steps": 0.0, "step_angle": spawn[3], "step_at": -10.0, "gait": 0.0,
			"fallen": false, "alert": false, "role": spawn[2], "state": STATE_PATROL,
			"weapon": role.weapon, "charge": 0.0, "recoil": 0.0, "index": index,
			"cooldown": 0.0, "stunned": 0.0, "memory": 0.0, "reaction": 0.0,
			"last_known": null, "dodge": 1.0 if index % 2 else -1.0,
			"anchor": Geometry.point(spawn), "anchor_age": 0.0,
			"side": 1.0 if index % 2 else -1.0,
			"patrol_step": 0, "patrol_wait": 0.4 + index % 3 * 0.32,
			"patrol_point": null, "patrol_heading": null,
			"cover": null, "cover_time": 0.0, "burst_left": 0, "burst_delay": 0.0,
			"health": 6 if spawn[2] == "boss" else 1, "spawned_room": -1,
		})
		index += 1
	remaining = guards.size()
	total = remaining
	combo = 0
	combo_left = 0.0
	hit_stop = 0.0
	pickups.clear()
	for stash in _level.supplies:
		pickups.append({"position": Geometry.point(stash), "count": 4, "kind": "supply"})
	for card in _level.get("cards", []):
		pickups.append({"position": Geometry.point(card), "kind": String(card[2])})
	rooms.clear()
	for entry in _level.get("rooms", []):
		rooms.append({
			"kind": String(entry[0]), "rect": Geometry.rectangle(entry, 1),
			"name": String(entry[5]) if entry.size() > 5 else "", "spawned_alive": 0,
		})
	monitors.clear()
	var monitor_index := 0
	for entry in _level.get("monitors", []):
		var monitor_role := String(entry[4]) if entry.size() > 4 else "patrol"
		var monitor_rect := Geometry.rectangle(entry, 0)
		monitors.append({
			"rect": monitor_rect, "room": _room_of_rect(monitor_rect),
			"role": monitor_role, "alive": monitor_role != "",
			"left": 3.0 + monitor_index * 0.8,
		})
		monitor_index += 1
	shots.clear()
	events.clear()
	cleared = false
	_clear_input()
	_emit({"type": "sound", "name": "start"})


func _clear_input() -> void:
	_input_direction = Vector2.ZERO
	_input_aim = player.angle if not player.is_empty() else -PI / 2.0
	_input_fire = false
	_fire_edge = false
	_pending = 0
	_input_at = -1.0


func set_local_input(direction: Vector2, aim: float, fire_held: bool) -> void:
	if mode != Mode.PLAY:
		return
	if not direction.is_finite() or not is_finite(aim):
		return
	_fire_edge = fire_held and not _input_fire
	_input_direction = direction.limit_length()
	_input_aim = wrapf(aim, -PI, PI)
	_input_fire = fire_held
	_input_at = clock


func submit_action(action: int, aim := 0.0) -> void:
	if action < Action.START or action > Action.EQUIP_2 or not is_finite(aim):
		return
	match action:
		Action.START:
			if mode == Mode.DEAD:
				_restart()
			elif mode == Mode.DONE:
				score = 0
				checkpoint = 0
				_load()
				mode = Mode.PLAY
			elif mode == Mode.READY or mode == Mode.PAUSE:
				mode = Mode.PLAY
				_clear_input()
		Action.RESTART:
			if mode != Mode.READY:
				_restart()
		Action.PAUSE:
			if mode == Mode.PLAY or mode == Mode.PAUSE:
				mode = Mode.PAUSE if mode == Mode.PLAY else Mode.PLAY
				_clear_input()
		_:
			if mode == Mode.PLAY:
				_pending |= 1 << action
				_pending_aim = wrapf(aim, -PI, PI)


func _restart() -> void:
	score = checkpoint
	_load()
	mode = Mode.PLAY


func advance(delta: float) -> void:
	# Resets the per-frame flow-field refresh budget after fixture breaks.
	geometry.begin_frame()
	clock += delta
	_refresh_gait()
	if mode != Mode.PLAY:
		return
	if hit_stop > 0.0:
		hit_stop = maxf(0.0, hit_stop - delta)
		return
	if combo_left > 0.0:
		combo_left = maxf(0.0, combo_left - delta)
		if combo_left == 0.0:
			combo = 0
	_update_player(delta)
	if mode != Mode.PLAY:
		return
	_update_guards(delta)
	if mode != Mode.PLAY:
		return
	_update_shots(delta)
	if mode != Mode.PLAY:
		return
	_update_monitors(delta)
	_update_pickups()
	# Reaching the open exit clears the sector but does not end the
	# session: the score bonus is granted once, the notice fires and the
	# player is free to keep roaming the emptied level (no DONE state).
	# Floors without an exit pad (the office campaign) clear on the last
	# guard falling.
	if remaining == 0 and not cleared and exit.x < -90000.0:
		cleared = true
		score += 500
		checkpoint = score
	if remaining == 0 and not cleared and player.position.distance_squared_to(exit) < EXIT_RANGE * EXIT_RANGE:
		cleared = true
		score += 500
		checkpoint = score
		_clear_input()
		_emit({"type": "sound", "name": "clear"})
		_emit({"type": "notice", "message": "ЗАЧИЩЕНО"})


func drain_events() -> Array:
	var drained := events
	events = []
	return drained


func _emit(event: Dictionary) -> void:
	events.append(event)
	if events.size() > MAX_EVENTS:
		events.pop_front()


func _take(action: int) -> bool:
	return (_pending & (1 << action)) != 0


func _refresh_gait() -> void:
	if not player.is_empty():
		player.gait = clampf(1.0 - (clock - player.step_at) / STEP_SETTLE, 0.0, 1.0)
	for guard in guards:
		guard.gait = clampf(1.0 - (clock - guard.step_at) / STEP_SETTLE, 0.0, 1.0)


func _move(actor: Dictionary, displacement: Vector2) -> Vector2:
	var next := geometry.move_actor(actor.position, displacement)
	var travel: Vector2 = next - actor.position
	actor.position = next
	if travel.length_squared() > 0.0025:
		actor.steps = fposmod(actor.steps + travel.length() / STEP_DISTANCE, 1.0)
		actor.step_angle = travel.angle()
		actor.step_at = clock
	return travel


func _update_player(delta: float) -> void:
	if player.fallen:
		return
	if clock - _input_at > INPUT_TIMEOUT:
		_input_direction = Vector2.ZERO
		_input_fire = false
		_fire_edge = false
	player.cooldown = maxf(0.0, player.cooldown - delta)
	if player.reload_left > 0.0:
		player.reload_left = maxf(0.0, player.reload_left - delta)
		if player.reload_left == 0.0:
			_finish_reload()
	player.recoil = maxf(0.0, player.recoil - delta)
	player.dash_cd = maxf(0.0, player.dash_cd - delta)
	player.strike_left = maxf(0.0, player.strike_left - delta)
	var aim: float = _pending_aim if _pending != 0 else _input_aim
	if player.strike_left == 0.0:
		player.aim = aim
		player.angle = aim
	for offset in 3:
		if _take(Action.EQUIP_0 + offset):
			_equip(offset)
	if _take(Action.DASH) and player.dash_cd == 0.0:
		player.dash_left = DASH_TIME
		player.dash_cd = DASH_COOLDOWN
		_dash_direction = (_input_direction.normalized() if not _input_direction.is_zero_approx()
			else Vector2.from_angle(player.angle))
		_emit({"type": "dash", "x": player.position.x, "y": player.position.y,
			"angle": _dash_direction.angle(), "sound": "dash"})
	if _take(Action.STRIKE):
		_strike()
	if _take(Action.RELOAD):
		_reload()
	if _take(Action.FIRE) or _fire_edge:
		_fire()
	if _input_fire and Weapons.SPECS[player.weapon].automatic:
		_fire()
	_pending = 0
	_fire_edge = false
	if player.dash_left > 0.0:
		player.dash_left = maxf(0.0, player.dash_left - delta)
		_kick(player, _dash_direction.angle(), 18.0 + DASH_SPEED * delta)
		_move(player, _dash_direction * DASH_SPEED * delta)
	else:
		_move(player, _input_direction * WALK_SPEED * delta)
	_player_doors()
	if player.strike_left <= 0.0:
		player.aim = _input_aim
		player.angle = _input_aim


func _equip(index: int) -> void:
	# Keys 1..3 address the OWNED order (shotgun first); an index beyond
	# the owned list is a slot that does not exist yet — ignored silently.
	var owned: Array = player.owned
	if index < 0 or index >= owned.size():
		return
	var id: String = String(owned[index])
	if player.weapon == id:
		return
	player.weapon = id
	player.reload_left = 0.0
	player.cooldown = maxf(player.cooldown, EQUIP_COOLDOWN)
	player.recoil = 0.0
	_emit({"type": "sound", "name": "equip"})


## The vending machine opens a weapon slot: it joins the inventory loaded
## from its spec.
func unlock_weapon(id: String) -> void:
	if (player.owned as Array).has(id) or not Weapons.SPECS.has(id):
		return
	player.owned.append(id)
	var spec: Dictionary = Weapons.SPECS[id]
	player.inventory[id] = {"loaded": spec.loaded, "reserve": spec.reserve}
	_emit({"type": "notice", "message": "КУПЛЕНО: %s" % Weapons.NAMES[id]})
	_emit({"type": "sound", "name": "card"})


func _reload() -> void:
	var stock: Dictionary = player.inventory[player.weapon]
	var spec: Dictionary = Weapons.SPECS[player.weapon]
	if player.reload_left > 0.0 or stock.reserve <= 0 or stock.loaded >= spec.capacity:
		return
	player.reload_left = spec.reload
	_emit({"type": "sound", "name": "equip"})


func _finish_reload() -> void:
	var stock: Dictionary = player.inventory[player.weapon]
	var spec: Dictionary = Weapons.SPECS[player.weapon]
	var count: int = mini(spec.capacity - stock.loaded, stock.reserve)
	stock.loaded += count
	stock.reserve -= count
	_emit({"type": "sound", "name": "reload"})


func _fire() -> void:
	if player.cooldown > 0.0 or player.reload_left > 0.0:
		return
	var spec: Dictionary = Weapons.SPECS[player.weapon]
	var stock: Dictionary = player.inventory[player.weapon]
	if stock.loaded <= 0:
		player.cooldown = EMPTY_COOLDOWN
		_emit({"type": "sound", "name": "empty"})
		if stock.reserve > 0:
			_reload()
		else:
			_emit({"type": "notice", "message": "НЕТ ПАТРОНОВ · СМЕНИ ОРУЖИЕ"})
		return
	stock.loaded -= 1
	player.cooldown = spec.interval
	var sway: float = (randf() - 0.5) * spec.spread if spec.spread > 0.0 else 0.0
	for offset in spec.offsets:
		_launch(player, player.angle + offset + sway, spec.speed, true, spec.color, spec.life)
	player.recoil = 0.12
	_emit({"type": "fire", "x": player.position.x, "y": player.position.y, "angle": player.angle,
		"weapon": player.weapon, "friendly": true, "sound": "fire"})
	_hear(player.position, 530.0 if player.weapon == "mossberg" else 440.0)


func _strike() -> void:
	if player.cooldown > 0.0:
		return
	player.reload_left = 0.0
	player.cooldown = STRIKE_COOLDOWN
	player.strike_left = STRIKE_TIME
	_emit({"type": "sound", "name": "dash"})
	_kick(player, player.angle, KICK_REACH)
	for guard in guards:
		if guard.fallen:
			continue
		var offset: Vector2 = guard.position - player.position
		if offset.length() > STRIKE_REACH:
			continue
		if not geometry.clear_shot(player.position, guard.position):
			continue
		if absf(angle_difference(player.angle, offset.angle())) >= STRIKE_ARC:
			continue
		_hit_guard(guard, offset.angle(), true)


## Smashes fixtures along a segment (melee strikes and dashes).
func _kick(actor: Dictionary, angle: float, reach: float) -> void:
	var end: Vector2 = actor.position + Vector2.from_angle(angle) * reach
	for fixture in geometry.fixtures:
		if fixture.broken:
			continue
		var rect: Rect2 = fixture.rect
		if not Geometry.line_intersects(actor.position, end, rect):
			continue
		if not geometry.visible(actor.position, rect.get_center(), rect):
			continue
		_hit_fixture(fixture, angle, true, false)
	for monitor in monitors:
		if not monitor.alive:
			continue
		var rect: Rect2 = monitor.rect
		if not Geometry.line_intersects(actor.position, end, rect):
			continue
		if not geometry.visible(actor.position, rect.get_center(), rect):
			continue
		_destroy_monitor(monitor)


## Damages a fixture. Returns true when it broke; the caller emits the impact.
func _hit_fixture(fixture: Dictionary, angle: float, force: bool, silent: bool) -> bool:
	if fixture.broken:
		return false
	var rect: Rect2 = fixture.rect
	if not geometry.break_fixture(rect, force):
		return false
	var kind: String = fixture.kind
	var center: Vector2 = rect.get_center()
	_emit({"type": "fixture_broken", "x": rect.position.x, "y": rect.position.y,
		"w": rect.size.x, "h": rect.size.y, "kind": kind,
		"sound": "glass" if kind == "glass" else "breach"})
	_hear(center, 245.0 if kind == "glass" else 330.0)
	if kind == "door" and force and not silent:
		for guard in guards:
			if guard.fallen:
				continue
			if center.distance_to(guard.position) < 70.0 and geometry.visible(center, guard.position):
				_stun(guard, center)
	return true


func _knock_out(guard: Dictionary, angle: float, heavy: bool) -> void:
	if guard.fallen:
		return
	guard.fallen = true
	remaining -= 1
	combo += 1
	combo_left = COMBO_WINDOW
	var reward := 100 * combo
	score += reward
	_emit({"type": "guard_down", "x": guard.position.x, "y": guard.position.y,
		"angle": angle, "heavy": heavy, "reward": reward, "sound": "hit"})
	_emit({"type": "float", "x": guard.position.x, "y": guard.position.y, "text": "+%d" % reward})
	_spawn_tokens(guard.position, 4 if String(guard.get("role", "")) == "boss" else 3,
		10 if String(guard.get("role", "")) == "boss" else 5)
	if guard.weapon != "":
		pickups.append({"position": guard.position, "count": 2, "kind": "supply"})
	if remaining == 0:
		for shot in shots:
			if not shot.friendly:
				shot.life = 0.0
		if _level.has("exit"):
			_emit({"type": "notice", "message": "ШЛЮЗ ОТКРЫТ"})
			_emit({"type": "exit_opened"})
		else:
			_emit({"type": "notice", "message": "ЭТАЖ ЗАЧИЩЕН"})
		_emit({"type": "sound", "name": "clear"})
	var room_index: int = guard.get("spawned_room", -1)
	if room_index >= 0 and room_index < rooms.size():
		rooms[room_index]["spawned_alive"] = maxi(0, int(rooms[room_index]["spawned_alive"]) - 1)
	if String(guard.get("role", "")) == "boss":
		var boss_card := String(_level.get("boss_card", ""))
		if boss_card != "":
			# The floor-3 server boss carries the black card: the key to
			# the main server on the top floor.
			pickups.append({"position": guard.position, "kind": boss_card})
			_emit({"type": "notice", "message": "%s КЛЮЧ-КАРТА · ГЛАВНАЯ СЕРВЕРНАЯ" % CARD_WORDS[boss_card]})
			_emit({"type": "sound", "name": "card"})


func _damage_player(angle: float, _heavy: bool) -> void:
	if player.fallen or player.dash_left > 0.0 or mode != Mode.PLAY:
		return
	player.fallen = true
	mode = Mode.DEAD
	_emit({"type": "player_down", "x": player.position.x, "y": player.position.y,
		"angle": angle, "sound": "fail"})
	shots.clear()
	_clear_input()


func _update_pickups() -> void:
	var index := pickups.size() - 1
	while index >= 0:
		var pickup: Dictionary = pickups[index]
		if not player.fallen and player.position.distance_to(pickup.position) <= PICKUP_RANGE:
			var kind := String(pickup.get("kind", "supply"))
			if kind == "supply":
				var spec: Dictionary = Weapons.SPECS[player.weapon]
				var stock: Dictionary = player.inventory[player.weapon]
				if stock.reserve < spec.capacity * 2:
					stock.reserve = mini(spec.capacity * 2,
						stock.reserve + ceili(spec.crate * pickup.count / 4.0))
					_emit({"type": "sound", "name": "pickup"})
					pickups.remove_at(index)
			elif kind == "token":
				# The wallet lives on the campaign (it survives floor
				# switches); the sim just reports the pickup.
				_emit({"type": "token", "value": int(pickup.get("value", 5))})
				_emit({"type": "sound", "name": "token"})
				pickups.remove_at(index)
			else:
				_take_card(kind)
				pickups.remove_at(index)
		index -= 1


func _launch(actor: Dictionary, angle: float, speed: float, friendly: bool,
		color: Color, life: float) -> void:
	_shot_id += 1
	shots.append({
		"id": _shot_id,
		"position": actor.position,
		"velocity": Vector2.from_angle(angle) * speed,
		"friendly": friendly, "color": color, "life": life,
		"heavy": actor.weapon == "mossberg",
	})


func _update_shots(delta: float) -> void:
	for shot in shots:
		if shot.life <= 0.0:
			continue
		var segments := maxi(1, ceili(shot.velocity.length() * delta / 4.0))
		var stride := delta / segments
		var angle: float = shot.velocity.angle()
		for segment in segments:
			shot.position += shot.velocity * stride
			# Monitors ride on desks, so a shot must be able to kill the
			# screen BEFORE the desk itself stops the bullet.
			if shot.friendly:
				var monitor_hit := false
				for monitor in monitors:
					if not monitor.alive:
						continue
					if Geometry.circle_hits(shot.position, 6.0, monitor.rect):
						_destroy_monitor(monitor)
						shot.life = 0.0
						monitor_hit = true
						break
				if monitor_hit:
					break
			if geometry.solid(shot.position, 1.0):
				var fixture := _fixture_at(shot.position)
				if not fixture.is_empty():
					var broke := _hit_fixture(fixture, angle, false, false)
					if broke and fixture.kind == "glass" and not geometry.solid(shot.position, 1.0):
						continue
				_emit({"type": "impact", "x": shot.position.x, "y": shot.position.y,
					"angle": angle, "heavy": shot.heavy, "flesh": false, "sound": "hit"})
				shot.life = 0.0
				break
			if shot.friendly:
				var hit := false
				for guard in guards:
					if guard.fallen:
						continue
					if shot.position.distance_squared_to(guard.position) < GUARD_HIT_RADIUS * GUARD_HIT_RADIUS:
						_hit_guard(guard, angle, shot.heavy)
						shot.life = 0.0
						hit = true
						break
				if hit:
					break
			elif player.dash_left <= 0.0 \
					and shot.position.distance_squared_to(player.position) < Geometry.RADIUS * Geometry.RADIUS:
				_emit({"type": "impact", "x": shot.position.x, "y": shot.position.y,
					"angle": angle, "heavy": shot.heavy, "flesh": true, "sound": "hit"})
				shot.life = 0.0
				_damage_player(angle, shot.heavy)
				if mode != Mode.PLAY:
					return
				break
		shot.life -= delta
	for index in range(shots.size() - 1, -1, -1):
		if shots[index].life <= 0.0:
			shots.remove_at(index)


func _fixture_at(position: Vector2) -> Dictionary:
	for fixture in geometry.fixtures:
		if not fixture.broken and Geometry.circle_hits(position, 1.0, fixture.rect):
			return fixture
	return {}


# --- Guard AI (port of guard-ai.js) -----------------------------------------


func _update_guards(delta: float) -> void:
	for guard in guards:
		if guard.fallen:
			continue
		_update_guard(guard, delta)
		if mode != Mode.PLAY:
			return


func _update_guard(guard: Dictionary, delta: float) -> void:
	guard.recoil = maxf(0.0, guard.recoil - delta)
	guard.cooldown -= delta
	if guard.stunned > 0.0:
		guard.stunned -= delta
		return
	var seen := _perceive(guard)
	if not seen.is_empty():
		guard.last_known = seen.position
		guard.memory = 6.0
		if guard.state == STATE_PATROL or guard.state == STATE_INVESTIGATE:
			_change(guard, STATE_CHASE)
			guard.reaction = maxf(guard.reaction, 0.25 + guard.index % 4 * 0.075 - stage * 0.025)
	else:
		guard.memory = maxf(0.0, guard.memory - delta)
	if guard.state == STATE_PATROL:
		_patrol(guard, delta)
		return
	if guard.reaction > 0.0:
		guard.reaction -= delta
		if guard.last_known != null:
			_face(guard, (guard.last_known - guard.position).angle(), delta)
		return
	if guard.state == STATE_ATTACK:
		_attack(guard, delta, seen)
		return
	if guard.state == STATE_COVER:
		if guard.cover != null and guard.position.distance_to(guard.cover) > 5.0 and guard.cover_time > 0.0:
			_follow(guard, guard.cover, delta, ROLES[guard.role].path_speed)
		elif guard.last_known != null:
			_face(guard, (guard.last_known - guard.position).angle(), delta)
		guard.cover_time -= delta
		if guard.cover_time <= 0.0:
			_change(guard, STATE_CHASE)
		return
	if seen.is_empty() and (guard.last_known == null or guard.memory <= 0.0
			or guard.position.distance_to(guard.last_known) < 13.0):
		_face(guard, guard.angle + guard.dodge * 0.7, delta * 0.35)
		if guard.memory <= 0.0 or guard.last_known == null:
			guard.patrol_point = guard.origin
			_change(guard, STATE_PATROL)
		else:
			_change(guard, STATE_INVESTIGATE)
		return
	var role: Dictionary = ROLES[guard.role]
	var gap: float = guard.position.distance_to(seen.position) if not seen.is_empty() else INF
	if not seen.is_empty() and guard.weapon != "" and gap <= role.range \
			and guard.cooldown <= 0.0 and geometry.clear_shot(guard.position, seen.position):
		var heading: float = (seen.position - guard.position).angle()
		_face(guard, heading, delta)
		if absf(angle_difference(guard.angle, heading)) < 0.12:
			guard.aim = heading
			guard.charge = role.windup
			_change(guard, STATE_ATTACK)
		return
	if not seen.is_empty() and guard.weapon == "" and gap < 18.0 and guard.cooldown <= 0.0:
		var heading: float = (seen.position - guard.position).angle()
		_face(guard, heading, delta)
		guard.aim = heading
		guard.charge = 0.17
		_change(guard, STATE_ATTACK)
		return
	var goal: Variant = _flank(guard, seen) if not seen.is_empty() else guard.last_known
	var speed: float = role.speed if not seen.is_empty() else role.path_speed
	if seen.is_empty() or gap > role.range or not geometry.clear_shot(guard.position, seen.position) \
			or goal != seen.position:
		_follow(guard, goal, delta, speed + (0.0 if guard.weapon != "" else stage * 6.0))
	else:
		_face(guard, (seen.position - guard.position).angle(), delta)


func _perceive(guard: Dictionary) -> Dictionary:
	if player.fallen:
		return {}
	var active: bool = guard.state != STATE_PATROL
	var extent := 335.0 if active else 265.0
	var cone := 1.4 if active else 1.08
	var gap: float = guard.position.distance_to(player.position)
	if gap > extent:
		return {}
	if gap > 48.0 and absf(angle_difference(guard.angle, (player.position - guard.position).angle())) > cone:
		return {}
	if geometry.visible(guard.position, player.position):
		return player
	return {}


func _change(guard: Dictionary, state: String) -> void:
	guard.state = state
	guard.alert = state != STATE_PATROL


func _investigate(guard: Dictionary, point: Vector2) -> void:
	guard.last_known = point
	guard.memory = 5.0
	_change(guard, STATE_INVESTIGATE)
	guard.reaction = 0.24 + guard.index % 3 * 0.07


func _stun(guard: Dictionary, point: Vector2) -> void:
	_investigate(guard, point)
	guard.stunned = 1.15
	guard.charge = 0.0
	guard.burst_left = 0
	guard.cooldown = 0.65


## Sound propagation: only idle guards react, walls mute more than props.
func _hear(source: Vector2, radius: float) -> void:
	for guard in guards:
		if guard.fallen or guard.stunned > 0.0:
			continue
		if guard.state != STATE_PATROL and guard.state != STATE_INVESTIGATE:
			continue
		var gap: float = guard.position.distance_to(source)
		if gap > radius:
			continue
		var transmission := 1.0
		for index in geometry.obstacles.size():
			if Geometry.line_intersects(guard.position, source, geometry.obstacles[index]):
				transmission *= geometry.powers[index]
		if gap < radius * maxf(0.22, transmission):
			_investigate(guard, source)


func _face(guard: Dictionary, heading: float, delta: float) -> void:
	if absf(angle_difference(guard.angle, heading)) > 0.65:
		guard.step_at = clock - STEP_SETTLE
	guard.angle += clampf(angle_difference(guard.angle, heading), -delta * 10.0, delta * 10.0)


func _walk(guard: Dictionary, target: Vector2, delta: float, speed: float) -> void:
	var heading: float = (target - guard.position).angle()
	_face(guard, heading, delta)
	# Pivot before walking; never slide backwards mid-turn.
	if absf(angle_difference(guard.angle, heading)) > 0.38:
		return
	_open_for_guard(guard, target)
	var distance := minf(speed * delta, guard.position.distance_to(target))
	var travel := _move(guard, Vector2.from_angle(heading) * distance)
	if travel.length_squared() > 0.0025:
		# Wall sliding can alter the actual vector; keep the body forward.
		if absf(angle_difference(guard.angle, travel.angle())) > 0.65:
			guard.angle = travel.angle()
		else:
			_face(guard, travel.angle(), delta)


## Guards smash fixtures that block their path (doors quietly, glass loudly).
func _open_for_guard(guard: Dictionary, target: Vector2) -> void:
	for fixture in geometry.fixtures:
		if fixture.broken:
			continue
		var rect: Rect2 = fixture.rect
		if not Geometry.circle_hits(guard.position, 23.0, rect):
			continue
		if not Geometry.line_intersects(guard.position, target, rect):
			continue
		_hit_fixture(fixture, (target - guard.position).angle(), true, fixture.kind == "door")


func _follow(guard: Dictionary, target: Variant, delta: float, speed: float) -> void:
	if target == null or guard.position.distance_to(target) < 3.0:
		return
	# Anti-stuck, measured against an anchor: a guard pinned on a wall
	# vertex either stands still or circles it, so it barely leaves the
	# anchor — while every legitimate route (patrol, a cover run, a slide
	# along a wall) covers 30+ px per second and keeps the anchor fresh.
	# Measuring progress toward the target instead was wrong: real
	# detours also leave the distance flat and dragged guards sideways.
	guard.anchor_age += delta
	if guard.position.distance_to(guard.anchor) > 16.0:
		guard.anchor = guard.position
		guard.anchor_age = 0.0
	elif guard.anchor_age > 1.0 and guard.position.distance_to(target) > 20.0:
		_sidestep(guard, target as Vector2, delta, speed)
		return
	if geometry.can_walk_direct(guard.position, target):
		_walk(guard, target, delta, speed)
		return
	var flow := geometry.flow_to(target, geometry.cell_at(guard.position))
	var current := geometry.cell_at(guard.position)
	var step: int = flow[current]
	if step < 0:
		for adjacent in geometry.links[current]:
			if flow[adjacent] >= 0:
				step = adjacent
				break
	if step < 0:
		return
	if step == current:
		_walk(guard, target, delta, speed)
		return
	var waypoint: Vector2 = geometry.cell_point(step)
	# Path smoothing: when the cell after next is a clear straight run,
	# head there instead of stepping through the corner cell — guards
	# stop zig-zagging through every grid corner.
	var next_step: int = flow[step]
	if next_step >= 0 and next_step != current:
		var ahead: Vector2 = geometry.cell_point(next_step)
		if geometry.can_walk_direct(guard.position, ahead):
			waypoint = ahead
	var center: Vector2 = geometry.cell_point(current)
	if geometry.open_cells[current] and guard.position.distance_to(center) > 3.0 \
			and not geometry.can_walk_direct(guard.position, waypoint):
		_walk(guard, center, delta, speed)
	else:
		_walk(guard, waypoint, delta, speed)


## Slide around a corner: walk perpendicular to the blocked heading. The
## side is picked once per jam and only flips when it is actually
## blocked — re-testing the open cell every frame made guards twitch
## left and right at a corner forever.
func _sidestep(guard: Dictionary, target: Vector2, delta: float, speed: float) -> void:
	var dir: Vector2 = target - guard.position
	if dir == Vector2.ZERO:
		return
	var perp := Vector2(dir.y, -dir.x).normalized()
	if not geometry.open_cells[geometry.cell_at(guard.position + perp * guard.side * Geometry.CELL)]:
		guard.side = -guard.side
	var slide: Vector2 = guard.position + perp * guard.side * Geometry.CELL
	if geometry.can_walk_direct(guard.position, slide):
		_walk(guard, slide, delta, speed)
	else:
		guard.side = -guard.side
		_walk(guard, geometry.cell_point(geometry.cell_at(guard.position)), delta, speed)


func _patrol(guard: Dictionary, delta: float) -> void:
	if guard.patrol_wait > 0.0:
		guard.patrol_wait -= delta
		var resting: float = guard.patrol_heading if guard.patrol_heading != null \
			else guard.angle + guard.dodge * 0.8
		_face(guard, resting, delta * 0.34)
		return
	if guard.patrol_point == null or guard.position.distance_to(guard.patrol_point) < 5.0:
		guard.patrol_step += 1
		guard.patrol_wait = 0.65 + guard.index % 4 * 0.2
		var heading: float = guard.origin_angle + guard.patrol_step * PI / 2.0 * guard.dodge
		guard.patrol_heading = heading
		var distance := 38.0 if guard.weapon != "" else 57.0
		var point: Vector2 = guard.origin + Vector2.from_angle(heading) * distance
		guard.patrol_point = guard.origin if geometry.solid(point, Geometry.RADIUS) else point
		return
	_follow(guard, guard.patrol_point, delta, 34.0 if guard.weapon != "" else 43.0)


## Concealed spot off the target's line of fire, reachable in a straight run.
func _find_cover(guard: Dictionary, target: Dictionary) -> Variant:
	var away: float = (guard.position - target.position).angle()
	for radius in [68.0, 105.0, 145.0]:
		for offset in [guard.dodge * 1.05, -guard.dodge * 1.05, 0.0, guard.dodge * 1.8]:
			var heading: float = away + offset
			var point: Vector2 = guard.position + Vector2.from_angle(heading) * radius
			if geometry.solid(point, Geometry.RADIUS) or geometry.visible(target.position, point):
				continue
			if not geometry.can_move_direct(guard.position, point):
				continue
			return point
	return null


## Armed guards with index % 3 == 1 swing wide around the target instead of
## walking straight at it.
func _flank(guard: Dictionary, target: Dictionary) -> Vector2:
	if guard.index % 3 != 1 or guard.weapon == "":
		return target.position
	var heading: float = (guard.position - target.position).angle() + guard.dodge * 1.15
	var point: Vector2 = target.position + Vector2.from_angle(heading) * 112.0
	if geometry.solid(point, Geometry.RADIUS, true) or not geometry.visible(point, target.position) \
			or guard.position.distance_to(point) < 28.0:
		return target.position
	return point


func _attack(guard: Dictionary, delta: float, seen: Dictionary) -> void:
	if guard.charge > 0.0:
		guard.charge -= delta
		if guard.charge > 0.0:
			return
		if guard.weapon != "":
			guard.burst_left = ROLES[guard.role].volley - 1
			guard.burst_delay = 0.115
			_shoot_guard(guard)
		elif not seen.is_empty() and guard.position.distance_to(seen.position) < MELEE_RANGE \
				and absf(angle_difference(guard.aim, (seen.position - guard.position).angle())) < MELEE_ARC:
			_damage_player(guard.aim, true)
	elif guard.burst_left > 0:
		guard.burst_delay -= delta
		if guard.burst_delay > 0.0:
			return
		guard.burst_left -= 1
		guard.burst_delay = 0.115
		_shoot_guard(guard)
	if guard.burst_left > 0:
		return
	guard.cooldown = ROLES[guard.role].recovery - minf(stage, 4.0) * 0.06
	var cover: Variant = null
	if guard.weapon != "" and not seen.is_empty() and guard.index % 3 != 0:
		cover = _find_cover(guard, seen)
	if cover != null:
		guard.cover = cover
		guard.cover_time = guard.position.distance_to(cover) / ROLES[guard.role].path_speed + 0.65
		_change(guard, STATE_COVER)
	else:
		_change(guard, STATE_CHASE)


func _shoot_guard(guard: Dictionary) -> void:
	var role: Dictionary = ROLES[guard.role]
	var variation: float = ((role.volley - 1.0) / 2.0 - guard.burst_left) * 0.046
	for offset in role.spread:
		_launch(guard, guard.aim + offset + variation,
			role.speed_shot + minf(stage, 3.0) * 13.0, false, role.signal,
			0.53 if guard.role == "breacher" else 0.92)
	guard.recoil = 0.12
	_emit({"type": "fire", "x": guard.position.x, "y": guard.position.y, "angle": guard.aim,
		"weapon": guard.weapon, "friendly": false, "sound": "fire"})
	_hear(guard.position, 440.0 if guard.weapon == "mossberg" else 340.0)


## A shot or a melee hit lands on a guard: regular ones fall in one hit, the
## server-room boss soaks several — every non-lethal hit alerts him.
func _hit_guard(guard: Dictionary, angle: float, heavy: bool) -> void:
	guard.health -= 1
	if guard.health <= 0:
		_knock_out(guard, angle, heavy)
		return
	_emit({"type": "impact", "x": guard.position.x, "y": guard.position.y,
		"angle": angle, "heavy": heavy, "flesh": true, "sound": "hit"})
	guard.last_known = player.position
	guard.memory = 6.0
	if guard.state == STATE_PATROL or guard.state == STATE_INVESTIGATE:
		_change(guard, STATE_CHASE)
		guard.reaction = maxf(guard.reaction, 0.3)


## Monitors hatch subagents only while the player stands in the same office
## or meeting room; the corridor is a rest zone by design, so nothing ever
## spawns behind the player's back out there.
func _update_monitors(delta: float) -> void:
	if player.fallen:
		return
	var room_index := _room_at(player.position)
	if room_index < 0:
		return
	var kind := String(rooms[room_index]["kind"])
	if kind != "office" and kind != "meeting":
		return
	if int(rooms[room_index]["spawned_alive"]) >= SPAWN_CAP:
		return
	for monitor in monitors:
		if not monitor.alive or int(monitor.room) != room_index:
			continue
		monitor.left -= delta
		if monitor.left <= 0.0:
			monitor.left = SPAWN_INTERVAL
			_spawn_from_monitor(monitor, room_index)


func _spawn_from_monitor(monitor: Dictionary, room_index: int) -> void:
	var center: Vector2 = monitor.rect.get_center()
	var half: Vector2 = monitor.rect.size * 0.5 + Vector2(14, 14)
	var spawn_at := center
	for offset in [Vector2(half.x, 0), Vector2(-half.x, 0), Vector2(0, half.y), Vector2(0, -half.y),
			Vector2(half.x, half.y), Vector2(-half.x, -half.y),
			Vector2(half.x, -half.y), Vector2(-half.x, half.y)]:
		var candidate: Vector2 = center + offset
		if not geometry.solid(candidate, Geometry.RADIUS):
			spawn_at = candidate
			break
	var role := String(monitor.role)
	var role_spec: Dictionary = ROLES[role]
	var index := guards.size()
	var heading: float = (player.position - spawn_at).angle()
	guards.append({
		"position": spawn_at, "origin": spawn_at,
		"angle": heading, "aim": heading, "origin_angle": heading,
		"steps": 0.0, "step_angle": heading, "step_at": -10.0, "gait": 0.0,
		"fallen": false, "alert": true, "role": role, "state": STATE_CHASE,
		"weapon": role_spec.weapon, "charge": 0.0, "recoil": 0.0, "index": index,
		"cooldown": 0.0, "stunned": 0.0, "memory": 6.0, "reaction": 0.35,
		"last_known": player.position, "dodge": 1.0 if index % 2 else -1.0,
		"anchor": spawn_at, "anchor_age": 0.0,
		"side": 1.0 if index % 2 else -1.0,
		"patrol_step": 0, "patrol_wait": 0.0,
		"patrol_point": null, "patrol_heading": null,
		"cover": null, "cover_time": 0.0, "burst_left": 0, "burst_delay": 0.0,
		"health": 1, "spawned_room": room_index,
	})
	remaining += 1
	total += 1
	rooms[room_index]["spawned_alive"] = int(rooms[room_index]["spawned_alive"]) + 1
	_emit({"type": "monitor_spawn", "x": spawn_at.x, "y": spawn_at.y, "sound": "monitor"})


func _destroy_monitor(monitor: Dictionary) -> void:
	monitor.alive = false
	score += MONITOR_SCORE
	var center: Vector2 = monitor.rect.get_center()
	_emit({"type": "monitor_broken", "x": monitor.rect.position.x, "y": monitor.rect.position.y,
		"w": monitor.rect.size.x, "h": monitor.rect.size.y, "sound": "monitor"})
	_emit({"type": "float", "x": center.x, "y": center.y, "text": "+%d" % MONITOR_SCORE})
	_spawn_tokens(center, 2, 5)


## Tokens scatter around a death site: each lands on a spot clear of solids
## (fallback stays at the center — bodies never die inside walls).
func _spawn_tokens(center: Vector2, count: int, value: int) -> void:
	for i in count:
		var at := center
		for offset in [Vector2(10, 0), Vector2(-10, 0), Vector2(0, 10), Vector2(0, -10),
				Vector2(14, 14), Vector2(-14, -14), Vector2(14, -14), Vector2(-14, 14)]:
			var candidate: Vector2 = center + offset.rotated(randf() * TAU)
			if not geometry.solid(candidate, 4.0):
				at = candidate
				break
		pickups.append({"position": at, "kind": "token", "value": value})


## Door fixtures are only the card-locked ones now: free doorways are plain
## passages and a card turns its door into one. Pressing a locked door
## thuds — the world label above it explains the color.
func _player_doors() -> void:
	for fixture in geometry.fixtures:
		if fixture.broken or String(fixture.kind) != "door":
			continue
		var rect: Rect2 = fixture.rect
		if not Geometry.circle_hits(player.position, Geometry.RADIUS + 2.0, rect):
			continue
		if clock - _bump_at > BUMP_NOTICE_COOLDOWN:
			_bump_at = clock
			_emit({"type": "door_locked", "x": rect.position.x, "y": rect.position.y,
				"w": rect.size.x, "h": rect.size.y})
			_emit({"type": "sound", "name": "empty"})
		return


## Card pickups: the card unlocks every door carrying its color. Colors are
## unique per floor (the aikido ladder), so unlocking the color on this
## floor's geometry is enough here — the campaign broadcasts it to every
## floor anyway, because the black card is picked up on floor 3 but opens
## the main server on floor 4.
func _take_card(kind: String) -> void:
	if not CARD_WORDS.has(kind) or cards_taken.has(kind):
		return
	cards_taken[kind] = true
	geometry.unlock(kind)
	_emit({"type": "card", "kind": kind})
	_emit({"type": "float", "x": player.position.x, "y": player.position.y - 24,
		"text": "%s КЛЮЧ-КАРТА" % CARD_WORDS[kind]})
	_emit({"type": "sound", "name": "card"})


func _room_of_rect(rect: Rect2) -> int:
	var center := rect.get_center()
	for index in rooms.size():
		if (rooms[index]["rect"] as Rect2).has_point(center):
			return index
	return -1


func _room_at(position: Vector2) -> int:
	for index in rooms.size():
		if (rooms[index]["rect"] as Rect2).has_point(position):
			return index
	return -1


## The Russian label of the room at a spot — the HUD shows it under the
## floor number. Named rooms (СВ-1, Серверная...) use their name; unnamed
## ones fall back to their kind's word.
const ROOM_WORDS := {
	"openspace": "ОПЕНСПЕЙС", "corridor": "КОРИДОР", "kitchen": "КУХНЯ",
	"toilet": "ТУАЛЕТ", "stair": "ЛЕСТНИЦА", "server": "СЕРВЕРНАЯ",
	"office": "КАБИНЕТ", "meeting": "ПЕРЕГОВОРКА",
}
func room_name_at(position: Vector2) -> String:
	var room_index := _room_at(position)
	if room_index < 0:
		return ""
	var room: Dictionary = rooms[room_index]
	var name := String(room["name"])
	if name != "":
		return name.to_upper()
	return String(ROOM_WORDS.get(String(room["kind"]), ""))


## Music tension for the current spot: rooms with live threats hum with the
## action loop; corridors, the kitchen and toilets keep the calm pad.
func tension() -> String:
	var room_index := _room_at(player.position)
	if room_index < 0:
		return "calm"
	var room: Dictionary = rooms[room_index]
	var kind := String(room["kind"])
	if kind == "corridor" or kind == "kitchen" or kind == "toilet" or kind == "stair":
		return "calm"
	if int(room["spawned_alive"]) > 0:
		return "action"
	for monitor in monitors:
		if monitor.alive and String(monitor.role) != "" and int(monitor.room) == room_index:
			return "action"
	var rect: Rect2 = room["rect"]
	for guard in guards:
		if not guard.fallen and rect.has_point(guard.position):
			return "action"
	return "calm"


## Campaign floor switch: adopt the travelling player (inventory, weapon,
## timers) at a position on this floor. The stair shaft geometry is identical
## on every floor, so x/y carries over unchanged.
func adopt_player(source: Dictionary, position: Vector2) -> void:
	player = source.duplicate(true)
	player["position"] = position
	player["fallen"] = false
	player["dash_left"] = 0.0
	player["strike_left"] = 0.0
	player["recoil"] = 0.0
	_clear_input()
