extends Node3D

## Actors: the player and guards as the original baked sprite frames from the
## characters atlas (tools/extract pipeline), plus ammo pickups, dash ghosts
## and the strike fan. Simulation units are pixels; world units are pixels /
## PPU (x -> x, y -> z, rotation.y = -angle, sprite art faces +X exactly like
## the browser version). Weapons are baked into every frame, so equipping is
## just an atlas region swap via Sprites.set_char_frame.

const Sprites := preload("res://scripts/render/sprites.gd")

const PPU := 16.0
const CHAR_Y := 0.06  # flat sprite above the floor and the prop fixtures
const GHOST_Y := CHAR_Y - 0.01
const GHOST_POOL := 6
const GHOST_LIFE := 0.25
const GHOST_ALPHA := 0.35
const GHOST_INTERVAL := 0.03
const STRIKE_POOL := 3
const STRIKE_Y := 0.9
const STRIKE_LIFE := 0.2
const STRIKE_LIME := Color("c9ff36")  # courier glow, JS slash arc stroke
const STRIKE_WHITE := Color(1.0, 1.0, 1.0)
const PICKUP_POOL := 9
const PICKUP_Y := 0.05
const PICKUP_BOB := 2.0  # sim px, JS supply bob amplitude
const MARKER_SIZE := Vector3(0.12, 0.35, 0.12)
const MARKER_Y := 2.2
const MARKER_Y_TOP := 2.9
const PICKUP_DIR := "res://assets/sprites/"
const CARD_DIR := "res://assets/office/props/"
const CARD_KINDS := ["white", "yellow", "orange", "black"]
const ALERT_ATTACK := Color("ff8ab4")
const ALERT_CALM := Color("9fdcea")
const STATE_ATTACK := "Attack"  # mirror of Match.STATE_ATTACK

var sim: RefCounted
var world: Node3D
var sprites: Sprites
var _mats: Dictionary = {}
var _side_view := false
var _side_y := 2.0
## World-Y offset of the active floor (the campaign stacks floors) plus the
## player's own height while climbing the stairwell ring.
var floor_y := 0.0
var player_local_z := 0.0
var _player: Dictionary = {}
var _guards: Array = []
var _pickups: Array = []
var _ghosts: Array = []
var _strikes: Array = []
var _marker_mesh: BoxMesh
var _ghost_clock := 0.0
var _prev_strike := 0.0
var _pickup_tex: Dictionary = {}


## Pickups wear their own art: ammo crates stay the supply box, the colored
## keycards show the aikido-ladder sprites (baked in the office pipeline) —
## a gray box that unlocks doors would read as nothing at all.
func _pickup_texture(kind: String) -> Texture2D:
	if not _pickup_tex.has(kind):
		var file := "supply.png"
		var dir := PICKUP_DIR
		if kind == "token":
			file = "token.png"
			dir = CARD_DIR
		elif CARD_KINDS.has(kind):
			file = "keycard_%s.png" % kind
			dir = CARD_DIR
		_pickup_tex[kind] = load(dir + file)
	return _pickup_tex[kind]


func setup(sim_ref: RefCounted, world_ref: Node3D) -> void:
	sim = sim_ref
	world = world_ref
	sprites = Sprites.new()
	_side_y = float(int(sprites.manifest.characters.get("cell", 64))) / PPU * 0.5
	_marker_mesh = BoxMesh.new()
	_marker_mesh.size = MARKER_SIZE
	_player = _make_character("courier", "glock")
	add_child(_player.sprite)
	_pickups.clear()
	for i in PICKUP_POOL:
		_pickups.append(_make_pickup())
	_ghosts.clear()
	for i in GHOST_POOL:
		_ghosts.append({"sprite": _make_ghost(), "age": GHOST_LIFE})
	_strikes.clear()
	for i in STRIKE_POOL:
		_strikes.append(_make_strike())


func set_side_view(on: bool) -> void:
	if _side_view == on:
		return
	_side_view = on
	if not _player.is_empty():
		_apply_view(_player.sprite)
	for actor in _guards:
		_apply_view(actor.sprite)
	for ghost in _ghosts:
		_apply_view(ghost.sprite)


func sync(sim_ref: RefCounted, delta: float, frozen: bool) -> void:
	sim = sim_ref
	if sim == null:
		return
	floor_y = float(sim.get("floor_y")) if sim.get("floor_y") != null else 0.0
	player_local_z = 0.0
	if sim.has_method("player_world_z"):
		player_local_z = maxf(0.0, sim.player_world_z() - floor_y)
	var player: Dictionary = sim.player
	_sync_player(player, delta, frozen)
	_sync_guards(frozen)
	_sync_pickups()
	_sync_ghosts(delta, frozen)
	_sync_strikes(player, frozen)


func _mat_alpha(color: Color, alpha: float, priority := 0) -> StandardMaterial3D:
	var key := "%s_a%d_p%d" % [color.to_html(false), roundi(alpha * 100.0), priority]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(color.r, color.g, color.b, alpha)
		m.roughness = 1.0
		m.metallic = 0.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if priority != 0:
			m.render_priority = priority
		_mats[key] = m
	return _mats[key]


func _mat_emis(color: Color, energy: float) -> StandardMaterial3D:
	var key := "%s_e%d" % [color.to_html(false), roundi(energy * 10.0)]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 1.0
		m.metallic = 0.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
		_mats[key] = m
	return _mats[key]


func _world_pos(px: Vector2, y := 0.0) -> Vector3:
	return Vector3(px.x / PPU, y, px.y / PPU)


## Height the character sprite floats at: flat on the floor in top-down mode,
## half the atlas cell in side view so the upright sprite stands on the floor.
func _height() -> float:
	return _side_y if _side_view else CHAR_Y


func _ghost_height() -> float:
	return _side_y if _side_view else GHOST_Y


## Cardboard-theatre switch: stand the flat sprite up and billboard it toward
## the side camera, or lay it back down (yaw is re-applied by sync()).
func _apply_view(sprite: Sprite3D) -> void:
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y if _side_view \
		else BaseMaterial3D.BILLBOARD_DISABLED


func _make_character(type: String, weapon: String) -> Dictionary:
	var sprite := sprites.make_character_sprite(Sprites.char_name(type, weapon, 0))
	sprite.pixel_size = 1.0 / PPU
	_apply_view(sprite)
	return {"sprite": sprite, "type": type, "phase": 0, "mark_color": Color(0, 0, 0)}


## Swap the atlas region for the walk phase / weapon / fallen pose. Falls back
## to the type's first walk frame if the manifest lacks the requested one.
func _set_frame(sprite: Sprite3D, type: String, weapon: String, phase: int, fallen: bool) -> void:
	var frame: String = Sprites.char_fallen(type) if fallen \
		else Sprites.char_name(type, weapon, phase)
	if not sprites.has_char_frame(frame):
		frame = Sprites.char_name(type, weapon, 0)
		if not sprites.has_char_frame(frame):
			return
	sprites.set_char_frame(sprite, frame)


func _make_pickup() -> Sprite3D:
	var sprite := sprites.make_flat("supply.png", 2)
	sprite.visible = false
	add_child(sprite)
	return sprite


func _make_ghost() -> Sprite3D:
	var sprite := sprites.make_character_sprite(Sprites.char_name("courier", "glock", 0))
	sprite.pixel_size = 1.0 / PPU
	sprite.render_priority = 2
	_apply_view(sprite)
	sprite.visible = false
	add_child(sprite)
	return sprite


func _make_strike() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.42, 0.1, 0.1)
	node.mesh = mesh
	add_child(node)
	node.visible = false
	return node


func _make_marker_box() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _marker_mesh
	add_child(node)
	return node


func _sync_player(player: Dictionary, delta: float, frozen: bool) -> void:
	var actor: Dictionary = _player
	var sprite: Sprite3D = actor.sprite
	var fallen: bool = player.get("fallen", false)
	# Freeze the pose while idle: keep the last walk phase index.
	if not fallen and player.get("gait", 0.0) > 0.2 and not frozen:
		actor.phase = Sprites.phase_index(player.get("steps", 0.0))
	_set_frame(sprite, "courier", player.get("weapon", "glock"), actor.phase, fallen)
	sprite.position = Vector3(player.position.x / PPU, floor_y + player_local_z + _height(),
		player.position.y / PPU)
	# JS ctx.rotate(aim) spins clockwise (y-down); Godot yaw spins
	# counter-clockwise on screen, so the sign is negated.
	sprite.rotation.y = -player.get("aim", 0.0)
	_spawn_ghosts(player, delta, frozen)


func _spawn_ghosts(player: Dictionary, delta: float, frozen: bool) -> void:
	var dashing: bool = player.get("dash_left", 0.0) > 0.0 and not player.get("fallen", false)
	if not dashing:
		_ghost_clock = 0.0
		return
	if frozen:
		return
	_ghost_clock -= delta
	if _ghost_clock > 0.0:
		return
	_ghost_clock = GHOST_INTERVAL
	var ghost: Dictionary = _ghosts[0]
	for candidate in _ghosts:
		if candidate.age > ghost.age:
			ghost = candidate
	ghost.age = 0.0
	var sprite: Sprite3D = ghost.sprite
	# Ghosts share the player's current frame region.
	sprite.region_rect = _player.sprite.region_rect
	sprite.position = Vector3(_player.sprite.position.x, floor_y + player_local_z + _ghost_height(),
		_player.sprite.position.z)
	sprite.rotation.y = _player.sprite.rotation.y
	sprite.modulate = Color(1.0, 1.0, 1.0, GHOST_ALPHA)
	sprite.visible = true


func _sync_ghosts(delta: float, frozen: bool) -> void:
	for ghost in _ghosts:
		if ghost.age >= GHOST_LIFE:
			ghost.sprite.visible = false
			continue
		if not frozen:
			ghost.age += delta
		var t: float = ghost.age / GHOST_LIFE
		ghost.sprite.visible = true
		ghost.sprite.position.y = floor_y + player_local_z + _ghost_height()
		ghost.sprite.modulate = Color(1.0, 1.0, 1.0, GHOST_ALPHA * (1.0 - t))


func _sync_guards(frozen: bool) -> void:
	var guards: Array = sim.guards
	if guards.size() != _guards.size():
		for actor in _guards:
			actor.sprite.queue_free()
			actor.mark_a.queue_free()
			actor.mark_b.queue_free()
		_guards.clear()
		for state in guards:
			var actor: Dictionary = _make_character(_guard_sprite(state), _weapon_id(state))
			add_child(actor.sprite)
			actor.mark_a = _make_marker_box()
			actor.mark_b = _make_marker_box()
			actor.mark_a.visible = false
			actor.mark_b.visible = false
			_guards.append(actor)
	var index := 0
	for state in guards:
		var actor: Dictionary = _guards[index]
		index += 1
		var sprite: Sprite3D = actor.sprite
		var fallen: bool = state.get("fallen", false)
		if not fallen and state.get("gait", 0.0) > 0.2 and not frozen:
			actor.phase = Sprites.phase_index(state.get("steps", 0.0))
		_set_frame(sprite, actor.type, _weapon_id(state), actor.phase, fallen)
		sprite.position = _world_pos(state.position, floor_y + _height())
		sprite.rotation.y = -state.get("angle", 0.0)
		_sync_marker(actor, state, fallen)


## JS draws two tiny boxes above the head while a guard is alerted.
func _sync_marker(actor: Dictionary, state: Dictionary, fallen: bool) -> void:
	var alert: bool = state.get("alert", false) and not fallen
	actor.mark_a.visible = alert
	actor.mark_b.visible = alert
	if not alert:
		return
	actor.mark_a.position = _world_pos(state.position, floor_y + MARKER_Y)
	actor.mark_b.position = _world_pos(state.position, floor_y + MARKER_Y_TOP)
	var color: Color = ALERT_ATTACK if state.get("state", "") == STATE_ATTACK else ALERT_CALM
	if actor.mark_color != color:
		actor.mark_color = color
		var material := _mat_emis(color, 1.6)
		actor.mark_a.material_override = material
		actor.mark_b.material_override = material


func _weapon_id(state: Dictionary) -> String:
	var weapon: String = state.get("weapon", "")
	return "none" if weapon == "" else weapon


## The characters atlas has no boss frames yet — fall back to an armed guard
## sprite until the boss art is baked.
func _guard_sprite(state: Dictionary) -> String:
	var type := Sprites.guard_type(String(state.get("role", "patrol")))
	var weapon := _weapon_id(state)
	if sprites.has_char_frame(Sprites.char_name(type, weapon, 0)):
		return type
	return Sprites.guard_type("gunner") if weapon != "none" else Sprites.guard_type("patrol")


func _sync_pickups() -> void:
	var pickups: Array = sim.pickups
	var count: int = mini(pickups.size(), _pickups.size())
	for i in _pickups.size():
		var sprite: Sprite3D = _pickups[i]
		if i >= count:
			sprite.visible = false
			continue
		var pickup: Dictionary = pickups[i]
		sprite.visible = true
		var kind := String(pickup.get("kind", "supply"))
		sprite.texture = _pickup_texture(kind)
		if CARD_KINDS.has(kind):
			# Cards announce themselves: a glow pulse on top of the bob.
			var pulse := 0.72 + 0.28 * sin(sim.clock * 5.0 + pickup.position.x)
			sprite.modulate = Color(1.25, 1.25, 1.0, pulse)
			sprite.scale = Vector3(1.3, 1.0, 1.3)
		elif kind == "token":
			var coin_pulse := 0.8 + 0.2 * sin(sim.clock * 6.0 + pickup.position.x)
			sprite.modulate = Color(1.2, 1.15, 0.85, coin_pulse)
			sprite.scale = Vector3.ONE
		else:
			sprite.modulate = Color.WHITE
			sprite.scale = Vector3.ONE
		# JS supply bob: sin(clock * 4 + x) * 2 sim px on Z.
		var bob: float = sin(sim.clock * 4.0 + pickup.position.x) * PICKUP_BOB / PPU
		sprite.position = Vector3(pickup.position.x / PPU, floor_y + PICKUP_Y,
			pickup.position.y / PPU + bob)


func _sync_strikes(player: Dictionary, frozen: bool) -> void:
	var strike: float = player.get("strike_left", 0.0)
	var active: bool = strike > 0.0 and not player.get("fallen", false)
	if active and _prev_strike <= 0.0 and not frozen:
		for node in _strikes:
			node.visible = true
	_prev_strike = strike
	if not active:
		for node in _strikes:
			node.visible = false
		return
	var t: float = clampf(strike / STRIKE_LIFE, 0.0, 1.0)
	var aim: float = player.get("aim", 0.0)
	for i in _strikes.size():
		var node: MeshInstance3D = _strikes[i]
		var spread := (i - 1) * 0.28
		node.position = _world_pos(player.position, floor_y + STRIKE_Y)
		node.rotation.y = -aim - spread
		node.position.x += cos(aim + spread) * 0.6
		node.position.z += sin(aim + spread) * 0.6
		# Subtle JS slash: white core stroke flanked by the courier lime glow.
		var color: Color = STRIKE_WHITE if i == 1 else STRIKE_LIME
		node.material_override = _mat_alpha(color, 0.5 * t, 4)
