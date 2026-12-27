extends Node3D

## Actors: player and guards meshes synced from the simulation, plus bullets,
## pickups, dash ghosts and the strike fan. Simulation units are pixels;
## world units are pixels / PPU (x -> x, y -> z, rotation.y = -angle, +X faces).

const PPU := 16.0
const Weapons := preload("res://scripts/weapons.gd")

const SKIN := Color("d8a37a")
const MODE_PLAY := 1
const FALL_TIME := 0.15
const BULLET_POOL := 32
const GHOST_POOL := 6
const GHOST_LIFE := 0.25
const STRIKE_POOL := 3

const PLAYER_PALETTE := {
	"jacket": Color("57c1f3"), "insert": Color("f34e91"),
	"cap": Color("f34e91"), "pants": Color("2b3340"),
}
const GUARD_PALETTES := {
	"patrol": {"jacket": Color("9aa3b2"), "cap": Color("6e7482"), "pants": Color("3a4150")},
	"shooter": {"jacket": Color("5c3a4d"), "cap": Color("f34e91"), "pants": Color("3c2833")},
	"breacher": {"jacket": Color("6e4a2e"), "cap": Color("ff9769"), "pants": Color("42301f")},
	"gunner": {"jacket": Color("2e4a5c"), "cap": Color("57c1f3"), "pants": Color("1f3340")},
}
const GUARD_GUN := {
	"shooter": Vector3(0.5, 0.14, 0.1),
	"breacher": Vector3(0.85, 0.16, 0.12),
	"gunner": Vector3(0.7, 0.2, 0.16),
}
const PLAYER_GUN := {
	"glock": Vector3(0.5, 0.14, 0.1),
	"mossberg": Vector3(0.85, 0.16, 0.12),
	"p90": Vector3(0.7, 0.2, 0.16),
}

var sim: RefCounted
var world: Node3D
var _mats: Dictionary = {}
var _player: Dictionary = {}
var _guards: Array = []
var _bullets: Array = []
var _pickups: Array = []
var _ghosts: Array = []
var _strikes: Array = []
var _ghost_clock := 0.0
var _prev_strike := 0.0
var _exit_open := false


func setup(sim_ref: RefCounted, world_ref: Node3D) -> void:
	sim = sim_ref
	world = world_ref
	_build_player()
	_bullets.clear()
	for i in BULLET_POOL:
		_bullets.append(_make_bullet())
	_pickups.clear()
	for i in 9:
		_pickups.append(_make_pickup())
	_ghosts.clear()
	for i in GHOST_POOL:
		_ghosts.append({"node": _make_ghost(), "age": GHOST_LIFE})
	_strikes.clear()
	for i in STRIKE_POOL:
		_strikes.append(_make_strike())


func sync(sim_ref: RefCounted, delta: float, frozen: bool) -> void:
	sim = sim_ref
	if sim == null:
		return
	var player: Dictionary = sim.player
	_sync_player(player, delta, frozen)
	_sync_guards(delta, frozen)
	_sync_bullets()
	_sync_pickups(frozen)
	_sync_ghosts(delta, frozen)
	_sync_strikes(player, delta, frozen)


func _mat(color: Color) -> StandardMaterial3D:
	if world != null and world.has_method("mat"):
		return world.mat(color)
	var key := color.to_html(false)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 1.0
		m.metallic = 0.0
		_mats[key] = m
	return _mats[key]


func _mat_alpha(color: Color, alpha: float) -> StandardMaterial3D:
	var key := "%s_a%d" % [color.to_html(false), roundi(alpha * 100.0)]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(color.r, color.g, color.b, alpha)
		m.roughness = 1.0
		m.metallic = 0.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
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


func _box(parent: Node3D, size: Vector3, color: Color, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	parent.add_child(node)
	return node


func _world_pos(px: Vector2, y := 0.0) -> Vector3:
	return Vector3(px.x / PPU, y, px.y / PPU)


func _build_player() -> void:
	_player = _make_character(PLAYER_PALETTE, PLAYER_GUN.glock, true)
	add_child(_player.root)
	var line := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.4, 0.02, 0.05)
	line.mesh = mesh
	line.material_override = _mat_alpha(Color(1, 1, 1), 0.15)
	line.position = Vector3(1.0 + 0.75, 0.9, 0.0)
	_player.root.add_child(line)
	_player.aim_line = line


func _make_bullet() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.22, 0.07, 0.07)
	node.mesh = mesh
	add_child(node)
	node.visible = false
	var tail := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.4, 0.05, 0.05)
	tail.mesh = tm
	tail.position = Vector3(-0.31, 0.0, 0.0)
	node.add_child(tail)
	return node


func _make_pickup() -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var crate := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.5, 0.3, 0.36)
	crate.mesh = mesh
	crate.material_override = _mat_emis(Color("b8ff5c"), 1.8)
	crate.position = Vector3(0.0, 0.45, 0.0)
	root.add_child(crate)
	var base := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.42
	disc.bottom_radius = 0.42
	disc.height = 0.03
	disc.radial_segments = 7
	base.mesh = disc
	base.material_override = _mat_emis(Color("b8ff5c"), 1.0)
	base.position = Vector3(0.0, 0.03, 0.0)
	root.add_child(base)
	root.visible = false
	return {"root": root, "crate": crate}


func _make_ghost() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.55, 0.55, 0.95)
	node.mesh = mesh
	node.material_override = _mat_alpha(Color("57c1f3"), 0.35)
	add_child(node)
	node.visible = false
	return node


func _make_strike() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.42, 0.1, 0.1)
	node.mesh = mesh
	node.material_override = _mat_alpha(Color(1, 1, 1), 0.5)
	add_child(node)
	node.visible = false
	return node


func _make_character(palette: Dictionary, gun_size: Vector3, is_player: bool) -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var actor := {"root": root, "body": body}
	for side in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(0.0, 0.5, side * 0.16)
		body.add_child(hip)
		_box(hip, Vector3(0.16, 0.5, 0.16), palette.pants, Vector3(0.0, -0.25, 0.0))
		actor["leg_%s" % ("l" if side < 0.0 else "r")] = hip
	# Top-down rig: the visible footprint must read like the 2D sprite
	# (~20 px across the shoulders, big head cap, gun sticking forward).
	actor.torso = _box(body, Vector3(0.55, 0.55, 0.95), palette.jacket, Vector3(0.0, 0.775, 0.0))
	var trim: Color = palette.get("insert", palette.jacket.darkened(0.25))
	if is_player:
		_box(body, Vector3(0.5, 0.12, 0.85), trim, Vector3(0.0, 0.62, 0.0))
	actor.head = _box(body, Vector3(0.42, 0.42, 0.42), SKIN, Vector3(0.0, 1.27, 0.0))
	actor.cap = _box(body, Vector3(0.46, 0.12, 0.46), palette.cap, Vector3(0.0, 1.54, 0.0))
	if is_player:
		_box(actor.cap, Vector3(0.42, 0.05, 0.16), palette.cap.darkened(0.2), Vector3(0.1, -0.07, 0.0))
	for side in [-1.0, 1.0]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(0.0, 1.0, side * 0.52)
		body.add_child(shoulder)
		_box(shoulder, Vector3(0.15, 0.44, 0.15), palette.jacket.darkened(0.1), Vector3(0.0, -0.18, 0.0))
		actor["arm_%s" % ("l" if side < 0.0 else "r")] = shoulder
	var weapon := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = gun_size
	weapon.mesh = wm
	var weapon_mat := StandardMaterial3D.new()
	weapon_mat.albedo_color = Color("20242e")
	weapon_mat.roughness = 1.0
	weapon_mat.metallic = 0.0
	weapon.material_override = weapon_mat
	weapon.position = Vector3(gun_size.x * 0.5 + 0.08, -0.3, 0.02)
	actor.arm_r.add_child(weapon)
	actor.weapon = weapon
	actor.weapon_id = ""
	actor.weapon_mat = weapon_mat
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(12.0, 0.05, 0.05)
	beam.mesh = bm
	beam.material_override = _mat_alpha(Color("f34e91"), 0.25)
	beam.position = Vector3(6.0 + gun_size.x + 0.1, -0.3, 0.02)
	actor.arm_r.add_child(beam)
	beam.visible = false
	actor.beam = beam
	var disk := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.5
	dm.bottom_radius = 0.5
	dm.height = 0.03
	dm.radial_segments = 8
	disk.mesh = dm
	disk.material_override = _mat_emis(Color("57c1f3"), 1.4)
	disk.position = Vector3(0.0, 0.04, 0.0)
	root.add_child(disk)
	disk.visible = false
	actor.disk = disk
	if is_player:
		var mark := MeshInstance3D.new()
		var mm := BoxMesh.new()
		mm.size = Vector3(0.26, 0.26, 0.04)
		mark.mesh = mm
		mark.material_override = _mat_emis(Color("ffd584"), 2.0)
		mark.position = Vector3(0.0, 1.95, 0.0)
		root.add_child(mark)
		mark.visible = false
		actor.reload_mark = mark
	else:
		actor.reload_mark = disk
	actor.fall_t = 0.0
	actor.fallen = false
	return actor


func _sync_player(player: Dictionary, delta: float, frozen: bool) -> void:
	var actor: Dictionary = _player
	var root: Node3D = actor.root
	root.position = _world_pos(player.position)
	var aim: float = player.aim
	if player.get("fallen", false):
		root.rotation.y = -player.angle
		_advance_fall(actor, true, delta, frozen)
	else:
		root.rotation.y = -aim
		_advance_fall(actor, false, delta, frozen)
	_animate_walk(actor, player, frozen)
	var weapon_id: String = player.get("weapon", "glock")
	if actor.weapon_id != weapon_id:
		actor.weapon_id = weapon_id
		var gun: Vector3 = PLAYER_GUN.get(weapon_id, PLAYER_GUN.glock)
		(actor.weapon.mesh as BoxMesh).size = gun
		actor.weapon.position.x = gun.x * 0.5 + 0.08
	var arm: Node3D = actor.arm_r
	var reloading: float = player.get("reload_left", 0.0)
	if reloading > 0.0:
		arm.rotation.x = lerpf(arm.rotation.x, 0.9, 0.35)
		var mark: MeshInstance3D = actor.reload_mark
		mark.visible = not frozen and fmod(sim.clock, 0.4) < 0.25
	else:
		arm.rotation.x = lerpf(arm.rotation.x, -minf(player.get("recoil", 0.0), 1.2) * 0.3, 0.4)
		actor.reload_mark.visible = false
	var dashing: bool = player.get("dash_left", 0.0) > 0.0
	if dashing and not frozen:
		_ghost_clock -= delta
		if _ghost_clock <= 0.0:
			_spawn_ghost(root)
			_ghost_clock = 0.03
	elif not dashing:
		_ghost_clock = 0.0
	var mode: int = sim.mode
	actor.aim_line.visible = mode == MODE_PLAY and not player.get("fallen", false)
	actor.disk.visible = false


func _advance_fall(actor: Dictionary, fallen: bool, delta: float, frozen: bool) -> void:
	var root: Node3D = actor.root
	if fallen:
		if not actor.get("fallen", false) and not frozen:
			actor.fall_t = 0.0
		actor.fallen = true
		if not frozen:
			actor.fall_t = minf(actor.fall_t + delta, FALL_TIME)
		var t: float = actor.fall_t / FALL_TIME
		root.rotation.z = PI * 0.5 * t
		root.position.y = lerpf(root.position.y, 0.15, t)
	else:
		actor.fallen = false
		actor.fall_t = 0.0
		root.rotation.z = lerpf(root.rotation.z, 0.0, 0.5)
		root.position.y = lerpf(root.position.y, 0.0, 0.5)


func _animate_walk(actor: Dictionary, state: Dictionary, frozen: bool) -> void:
	var steps: float = state.get("steps", 0.0)
	var gait: float = state.get("gait", 0.0)
	var swing := sin(steps * TAU) * gait * 0.35
	var bob := absf(sin(steps * TAU * 0.5)) * gait * 0.06
	actor.leg_l.rotation.x = swing
	actor.leg_r.rotation.x = -swing
	actor.arm_l.rotation.x = -swing * 0.7
	actor.torso.position.y = 0.775 + bob
	actor.head.position.y = 1.19 + bob
	actor.cap.position.y = 1.36 + bob


func _sync_guards(delta: float, frozen: bool) -> void:
	var guards: Array = sim.guards
	if guards.size() != _guards.size():
		for actor in _guards:
			actor.root.queue_free()
		_guards.clear()
		for state in guards:
			var role: String = state.get("role", "patrol")
			var palette: Dictionary = GUARD_PALETTES.get(role, GUARD_PALETTES.patrol)
			var gun: Vector3 = GUARD_GUN.get(role, Vector3.ZERO)
			var actor: Dictionary = _make_character(palette, gun, false)
			if role == "patrol" or gun == Vector3.ZERO:
				actor.weapon.visible = false
				actor.beam.visible = false
			add_child(actor.root)
			_guards.append(actor)
	var index := 0
	for state in guards:
		var actor: Dictionary = _guards[index]
		index += 1
		var root: Node3D = actor.root
		root.position = _world_pos(state.position)
		var angle: float = state.angle
		var fallen: bool = state.get("fallen", false)
		if fallen:
			root.rotation.y = -angle
			_advance_fall(actor, true, delta, frozen)
		else:
			root.rotation.y = -angle
			_advance_fall(actor, false, delta, frozen)
		_animate_walk(actor, state, frozen)
		var aim: float = state.get("aim", angle)
		var arm: Node3D = actor.arm_r
		arm.rotation.y = -(aim - angle)
		var charge: float = state.get("charge", 0.0)
		var beam: MeshInstance3D = actor.beam
		if charge > 0.0 and actor.weapon.visible:
			beam.visible = true
			actor.weapon_mat.emission_enabled = true
			actor.weapon_mat.emission = Color("ff9769")
			actor.weapon_mat.emission_energy_multiplier = 0.5 + charge * 2.5
		else:
			beam.visible = false
			actor.weapon_mat.emission_energy_multiplier = 0.0
		var alert: bool = state.get("alert", false)
		actor.disk.visible = alert


func _sync_bullets() -> void:
	var shots: Array = sim.shots
	var count: int = mini(shots.size(), BULLET_POOL)
	for i in BULLET_POOL:
		var node: MeshInstance3D = _bullets[i]
		if i >= count:
			node.visible = false
			continue
		var shot: Dictionary = shots[i]
		var velocity: Vector2 = shot.velocity
		node.visible = true
		node.position = _world_pos(shot.position, 0.85)
		node.rotation.y = -velocity.angle()
		var heavy: bool = shot.get("heavy", false)
		node.scale = Vector3(1.0, 1.8, 1.8) if heavy else Vector3.ONE
		var color: Color = shot.get("color", Color(1, 1, 0.8))
		node.material_override = _mat_emis(color, 2.0)
		var tail: MeshInstance3D = node.get_child(0)
		tail.material_override = _mat_alpha(color, 0.4)


func _sync_pickups(frozen: bool) -> void:
	var pickups: Array = sim.pickups
	var count: int = mini(pickups.size(), _pickups.size())
	for i in _pickups.size():
		var item: Dictionary = _pickups[i]
		var root: Node3D = item.root
		if i >= count:
			root.visible = false
			continue
		var pickup: Dictionary = pickups[i]
		root.visible = true
		root.position = _world_pos(pickup.position)
		if not frozen:
			item.crate.rotation.y += get_process_delta_time() * 2.0
			item.crate.position.y = 0.45 + sin(sim.clock * 3.0) * 0.08


func _sync_ghosts(delta: float, frozen: bool) -> void:
	for ghost in _ghosts:
		if ghost.age >= GHOST_LIFE:
			ghost.node.visible = false
			continue
		if not frozen:
			ghost.age += delta
		var t: float = ghost.age / GHOST_LIFE
		ghost.node.visible = true
		ghost.node.material_override = _mat_alpha(Color("57c1f3"), 0.35 * (1.0 - t))


func _spawn_ghost(root: Node3D) -> void:
	var ghost: Dictionary = _ghosts[0]
	for candidate in _ghosts:
		if candidate.age > ghost.age:
			ghost = candidate
	ghost.age = 0.0
	var node: MeshInstance3D = ghost.node
	node.visible = true
	node.position = root.position + Vector3(0.0, 0.78, 0.0)
	node.rotation.y = root.rotation.y
	node.material_override = _mat_alpha(Color("57c1f3"), 0.35)


func _sync_strikes(player: Dictionary, delta: float, frozen: bool) -> void:
	var strike: float = player.get("strike_left", 0.0)
	var active: bool = strike > 0.0 and not player.get("fallen", false)
	if active and _prev_strike <= 0.0 and not frozen:
		for node in _strikes:
			node.visible = true
			node.position = _world_pos(player.position, 0.9)
			node.rotation.y = -player.aim
	_prev_strike = strike
	if not active:
		for node in _strikes:
			node.visible = false
		return
	for i in _strikes.size():
		var node: MeshInstance3D = _strikes[i]
		var spread := (i - 1) * 0.28
		node.position = _world_pos(player.position, 0.9)
		node.rotation.y = -player.aim - spread
		node.position.x += cos(player.aim + spread) * 0.6
		node.position.z += sin(player.aim + spread) * 0.6
		var t: float = clampf(strike / 0.2, 0.0, 1.0)
		node.material_override = _mat_alpha(Color(1, 1, 1), 0.5 * t)



