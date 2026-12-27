extends Node3D

## Effects: muzzle flashes, casings, particle bursts, decals, glass/wood
## shards, floating score labels and pickup rings. Everything is driven by
## hand-rolled pools of {node, age, life} entries advanced in sync().

const PPU := 16.0
const Weapons := preload("res://scripts/weapons.gd")

const GRAVITY := 12.0
const FLOOR_Y := 0.05
const FLASH_LIFE := 0.07
const CASING_LIFE := 1.2
const DECAL_LIFE := 8.0
const SHARD_LIFE := 0.9
const FLOAT_LIFE := 0.8
const RING_LIFE := 0.45
const BLOOD := Color("8c1f2f")
const POOL_BLOOD := Color("5c1622")
# JS palette (window.LIME/CYAN/PINK in the browser version).
const LIME := Color("c9ff36")
const FLOAT_OUTLINE := Color("221230")
const SPARK := Color("ffd584")
const GLASS_SPARK := Color("b0e8ef")
const SCORCH := Color("1a1420")
const SHOT_FRIENDLY := Color("fff6e3")
const SHOT_HOSTILE := Color("ffc8dd")
const BULLET_POOL := 32
const BULLET_Y := 0.08
const BULLET_PRIORITY := 5
const BULLET_SIZE := 3.0 / PPU  # ~0.19 units, the JS 3 px square core
const BULLET_TRAIL := 10.0 / PPU  # ~0.63 units trail behind the core

var sim: RefCounted
var world: Node3D
var _mats: Dictionary = {}
var floor_y := 0.0
var _bullets: Array = []
var _shot_mats: Dictionary = {}
var _quads: Array = []
var _casings: Array = []
var _sparks: Array = []
var _decals: Array = []
var _shards: Array = []
var _floats: Array = []
var _rings: Array = []
var _exit_open := false
var _warmup_until := 0
var _warmup_hidden := false


func setup(sim_ref: RefCounted, world_ref: Node3D) -> void:
	sim = sim_ref
	world = world_ref
	_exit_open = false
	for i in BULLET_POOL:
		_bullets.append(_make_bullet())
	_shot_mats = {
		"friendly": _mat_glow(SHOT_FRIENDLY, 1.0),
		"friendly_trail": _mat_glow(SHOT_FRIENDLY, 0.4),
		"hostile": _mat_glow(SHOT_HOSTILE, 1.0),
		"hostile_trail": _mat_glow(SHOT_HOSTILE, 0.4),
	}
	for i in 6:
		_quads.append({"node": _make_quad(), "age": FLASH_LIFE, "life": FLASH_LIFE})
	for i in 24:
		_casings.append({"node": _make_casing(), "age": CASING_LIFE, "life": CASING_LIFE, "vel": Vector3.ZERO})
	for i in 6:
		_sparks.append({"node": _make_sparks(), "age": 1.0, "life": 0.5})
	for i in 64:
		_decals.append({"node": _make_decal(), "age": DECAL_LIFE, "life": DECAL_LIFE})
	for i in 16:
		_shards.append({"node": _make_shard(), "age": SHARD_LIFE, "life": SHARD_LIFE, "vel": Vector3.ZERO, "spin": Vector3.ZERO})
	for i in 12:
		_floats.append({"node": _make_float(), "age": FLOAT_LIFE, "life": FLOAT_LIFE})
	for i in 5:
		_rings.append({"node": _make_ring(), "age": RING_LIFE, "life": RING_LIFE})
	_start_warmup()


func handle_event(event: Dictionary) -> void:
	if sim == null:
		return
	match event.type:
		"fire":
			_on_fire(event)
		"impact":
			_on_impact(event)
		"guard_down":
			_on_guard_down(event)
		"player_down":
			_on_player_down(event)
		"dash":
			_on_dash(event)
		"fixture_broken":
			_on_fixture_broken(event)
		"exit_opened":
			_on_exit_opened()
		"pickup":
			_on_pickup(event)
		"float":
			_on_float(event)
		"monitor_broken":
			_on_monitor_broken(event)
		"door_locked":
			_on_door_locked(event)


func sync(sim_ref: RefCounted, delta: float, frozen: bool) -> void:
	sim = sim_ref
	if sim == null:
		return
	floor_y = float(sim.get("floor_y")) if sim.get("floor_y") != null else 0.0
	if not _warmup_hidden:
		# Warm-up: hold the representative nodes on screen until the real
		# time window ends, then hand the pools over to normal play.
		if Time.get_ticks_msec() < _warmup_until:
			return
		_hide_warmup()
		_warmup_hidden = true
	_sync_bullets()
	if not frozen:
		_update_quads(delta)
		_update_casings(delta)
		_update_sparks()
		_update_decals(delta)
		_update_shards(delta)
		_update_floats(delta)
		_update_rings(delta)
	if sim.remaining == 0 and world != null:
		world.set_exit_open(true)


## Draw one representative of every pooled material family for a few
## frames at spawn, so the GL renderer compiles those shader variants
## here instead of on the first shot or the first broken fixture.
func _start_warmup() -> void:
	if sim == null:
		return
	var base := _world_pos(sim.player.position, 0.6 + floor_y)
	var bullet: MeshInstance3D = _bullets[0]["node"]
	bullet.position = base
	bullet.visible = true
	var quad: MeshInstance3D = _quads[0]["node"]
	quad.position = base + Vector3(0.4, 0.0, 0.0)
	quad.scale = Vector3(0.5, 0.5, 0.5)
	quad.visible = true
	var shard: MeshInstance3D = _shards[0]["node"]
	# Warm the shard's own material with exactly the features the break
	# effect uses, so the variant compiles here, not on the first break.
	var shard_material: StandardMaterial3D = shard.material_override
	shard_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shard_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shard_material.albedo_color = Color(GLASS_SPARK.r, GLASS_SPARK.g, GLASS_SPARK.b, 0.8)
	shard.scale = Vector3(0.1, 0.1, 0.03)
	shard.position = base + Vector3(-0.4, 0.0, 0.2)
	shard.visible = true
	var decal: MeshInstance3D = _decals[0]["node"]
	decal.position = base + Vector3(0.0, -0.5, 0.0)
	decal.visible = true
	var casing: MeshInstance3D = _casings[0]["node"]
	casing.position = base + Vector3(-0.6, 0.0, -0.2)
	casing.visible = true
	var ring: MeshInstance3D = _rings[0]["node"]
	ring.position = base + Vector3(0.8, -0.5, 0.0)
	ring.visible = true
	# CPUParticles3D compile their own shader variant on first draw.
	var burst: CPUParticles3D = _sparks[0]["node"]
	burst.color = SPARK
	burst.position = base + Vector3(0.0, 0.0, 0.4)
	burst.restart()
	burst.emitting = true
	burst.visible = true
	# The score label rasterizes font glyphs into an atlas on first draw.
	var float_item: Label3D = _floats[0]["node"]
	float_item.text = "+100"
	float_item.position = base + Vector3(-0.8, 0.6, -0.4)
	float_item.visible = true
	# The first render happens ~0.8 s after launch (scene compile), so the
	# warm-up window must be time-based: frame counts expire before the
	# screen ever draws them.
	_warmup_until = Time.get_ticks_msec() + 2000


func _hide_warmup() -> void:
	(_bullets[0]["node"] as MeshInstance3D).visible = false
	var quad: MeshInstance3D = _quads[0]["node"]
	quad.visible = false
	quad.scale = Vector3.ONE
	(_shards[0]["node"] as MeshInstance3D).visible = false
	(_decals[0]["node"] as MeshInstance3D).visible = false
	(_casings[0]["node"] as MeshInstance3D).visible = false
	(_rings[0]["node"] as MeshInstance3D).visible = false
	var burst: CPUParticles3D = _sparks[0]["node"]
	burst.emitting = false
	burst.visible = false
	var float_item: Label3D = _floats[0]["node"]
	float_item.visible = false
	float_item.text = ""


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


## Emissive, alpha-blended material pinned above the character sprites
## (used by the JS-style shot cores and trails).
func _mat_glow(color: Color, alpha: float) -> StandardMaterial3D:
	var key := "glow_%s_a%d_p%d" % [color.to_html(false), roundi(alpha * 100.0), BULLET_PRIORITY]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(color.r, color.g, color.b, alpha)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 2.0
		m.render_priority = BULLET_PRIORITY
		_mats[key] = m
	return _mats[key]


func _forward(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))


func _world_pos(px: Vector2, y := 0.0) -> Vector3:
	return Vector3(px.x / PPU, y, px.y / PPU)


func _shake(amount: float) -> void:
	var parent := get_parent()
	if parent != null and parent.has_method("add_shake"):
		parent.add_shake(amount)


## Shots are stateless mirrors of sim.shots (positions come from the sim).
func _sync_bullets() -> void:
	var shots: Array = sim.shots
	var count: int = mini(shots.size(), _bullets.size())
	for i in _bullets.size():
		var bullet: Dictionary = _bullets[i]
		var node: MeshInstance3D = bullet.node
		if i >= count:
			node.visible = false
			continue
		var shot: Dictionary = shots[i]
		var friendly: bool = shot.get("friendly", true)
		node.visible = true
		node.position = _world_pos(shot.position, floor_y + BULLET_Y)
		node.rotation.y = -(shot.velocity as Vector2).angle()
		node.material_override = _shot_mats["friendly" if friendly else "hostile"]
		(bullet.trail as MeshInstance3D).material_override = \
			_shot_mats["friendly_trail" if friendly else "hostile_trail"]


func _on_exit_opened() -> void:
	if world != null:
		world.set_exit_open(true)


func _make_quad() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 1.0, 0.06)
	node.mesh = mesh
	# The features are fixed here once — _on_fire only mutates colours and
	# node scale, so no shader variant or mesh rebuild can ever happen
	# mid-fight.
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.emission_enabled = true
	material.emission_energy_multiplier = 3.0
	node.material_override = material
	add_child(node)
	node.visible = false
	return node


## JS shot look: a ~3 px square core with a ~10 px trail behind it.
func _make_bullet() -> Dictionary:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(BULLET_SIZE, 0.03, BULLET_SIZE)
	node.mesh = mesh
	add_child(node)
	node.visible = false
	var trail := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(BULLET_TRAIL, 0.02, BULLET_SIZE * 0.5)
	trail.mesh = tm
	trail.position = Vector3(-(BULLET_SIZE + BULLET_TRAIL) * 0.5 + 0.02, 0.0, 0.0)
	node.add_child(trail)
	return {"node": node, "trail": trail}


func _make_casing() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.12, 0.02, 0.06)
	node.mesh = mesh
	# Unshaded: casings fly across the level, and a shaded material would
	# recompile shader variants every time their omni-light set changes.
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("c9a44a")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override = material
	add_child(node)
	node.visible = false
	return node


func _make_sparks() -> CPUParticles3D:
	var node := CPUParticles3D.new()
	node.one_shot = true
	node.explosiveness = 1.0
	node.amount = 10
	node.lifetime = 0.4
	node.mesh = BoxMesh.new()
	(node.mesh as BoxMesh).size = Vector3(0.06, 0.06, 0.06)
	# Unshaded for the same reason as the casings: the particles fly.
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override = material
	node.direction = Vector3(0.0, 1.0, 0.0)
	node.spread = 70.0
	node.initial_velocity_min = 1.5
	node.initial_velocity_max = 3.5
	node.gravity = Vector3(0.0, -10.0, 0.0)
	node.emitting = false
	add_child(node)
	return node


func _make_decal() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.35
	mesh.bottom_radius = 0.35
	mesh.height = 0.012
	mesh.radial_segments = 8
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(SCORCH.r, SCORCH.g, SCORCH.b, 0.55)
	material.roughness = 1.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.mesh.material = material
	add_child(node)
	node.visible = false
	return node


func _make_shard() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	node.mesh = mesh
	node.material_override = StandardMaterial3D.new()
	add_child(node)
	node.visible = false
	return node


func _make_float() -> Label3D:
	var node := Label3D.new()
	# JS bold 16 px labels: ~16 sim px, i.e. ~1.0 world unit tall.
	node.font_size = 64
	node.pixel_size = 0.016
	node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	node.modulate = LIME
	node.outline_modulate = FLOAT_OUTLINE
	node.outline_size = 10
	node.no_depth_test = true
	add_child(node)
	node.visible = false
	return node


func _make_ring() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.8
	mesh.bottom_radius = 0.8
	mesh.height = 0.04
	mesh.radial_segments = 10
	mesh.material = StandardMaterial3D.new()
	node.mesh = mesh
	var material: StandardMaterial3D = mesh.material
	material.albedo_color = LIME
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.emission_enabled = true
	material.emission = LIME
	material.emission_energy_multiplier = 2.0
	add_child(node)
	node.visible = false
	return node


func _on_fire(event: Dictionary) -> void:
	var spec: Dictionary = Weapons.SPECS.get(event.weapon, {})
	var color: Color = spec.get("color", SPARK)
	var angle: float = event.angle
	var dir := _forward(angle)
	var muzzle := _world_pos(Vector2(event.x, event.y), floor_y + 0.95) + dir * (float(spec.muzzle) / PPU)
	var quad: Dictionary = _grab(_quads)
	quad.age = 0.0
	var node: MeshInstance3D = quad.node
	var size: float = spec.flash / PPU
	var material: StandardMaterial3D = node.material_override
	material.emission = color
	material.albedo_color = Color(color.r, color.g, color.b, 0.85)
	node.scale = Vector3(size, size, 1.0)
	node.position = muzzle + dir * (size * 0.3)
	node.rotation.y = -angle
	node.visible = true
	var casing: Dictionary = _grab(_casings)
	casing.age = 0.0
	var perp := Vector3(sin(angle), 0.0, -cos(angle))
	var side := 1.0 if randf() > 0.5 else -1.0
	casing.vel = perp * 3.0 * side + Vector3(0.0, 2.0, 0.0)
	var casing_node: MeshInstance3D = casing.node
	casing_node.position = muzzle - dir * 0.15
	casing_node.rotation = Vector3(randf() * PI, randf() * PI, randf() * PI)
	casing_node.visible = true


func _on_impact(event: Dictionary) -> void:
	var pos := _world_pos(Vector2(event.x, event.y), floor_y + 0.9)
	var burst: Dictionary = _grab(_sparks)
	burst.age = 0.0
	var node: CPUParticles3D = burst.node
	if event.get("flesh", false):
		node.color = BLOOD
	else:
		node.color = SPARK
	node.position = pos
	node.restart()
	node.emitting = true
	var decal: Dictionary = _grab(_decals)
	decal.age = 0.0
	decal.life = DECAL_LIFE
	# Radius changes are a node scale — the CylinderMesh stays fixed.
	decal.node.scale = Vector3(1.571, 1.0, 1.571) if event.get("heavy", false) else Vector3.ONE
	var material: StandardMaterial3D = decal.node.mesh.material
	material.albedo_color = Color(SCORCH.r, SCORCH.g, SCORCH.b, 0.55)
	decal.alpha = 0.55
	decal.node.position = _world_pos(Vector2(event.x, event.y), floor_y + 0.02)
	decal.node.visible = true


func _on_guard_down(event: Dictionary) -> void:
	var decal: Dictionary = _grab(_decals)
	decal.age = 0.0
	decal.life = DECAL_LIFE
	decal.node.scale = Vector3(2.571, 1.0, 2.571)
	var material: StandardMaterial3D = decal.node.mesh.material
	material.albedo_color = Color(POOL_BLOOD.r, POOL_BLOOD.g, POOL_BLOOD.b, 0.8)
	decal.alpha = 0.8
	decal.node.position = _world_pos(Vector2(event.x, event.y), floor_y + 0.02)
	decal.node.visible = true
	_shake(2.5)


func _on_player_down(event: Dictionary) -> void:
	var pos := _world_pos(Vector2(event.x, event.y), floor_y + 0.9)
	for i in 2:
		var burst: Dictionary = _grab(_sparks)
		burst.age = 0.0
		var node: CPUParticles3D = burst.node
		node.color = BLOOD
		node.position = pos + Vector3(randf_range(-0.2, 0.2), randf_range(0.0, 0.3), randf_range(-0.2, 0.2))
		node.restart()
		node.emitting = true
	_shake(6.0)


func _on_dash(event: Dictionary) -> void:
	var angle: float = event.angle
	var dir := _forward(angle)
	var base := _world_pos(Vector2(event.x, event.y), floor_y + 0.35)
	for offset in [0.0, -0.4, -0.8]:
		var burst: Dictionary = _grab(_sparks)
		burst.age = 0.0
		var node: CPUParticles3D = burst.node
		node.color = Color(SPARK.r, SPARK.g, SPARK.b, 0.8)
		node.position = base + dir * offset
		node.restart()
		node.emitting = true


func _on_fixture_broken(event: Dictionary) -> void:
	var floor_index := int(sim.get("floor_number")) - 1 if sim.get("floor_number") != null else 0
	if world != null:
		world.remove_fixture(event.x, event.y, event.w, event.h, floor_index)
	var glass: bool = event.get("kind", "door") == "glass"
	var base := _world_pos(Vector2(event.x + event.w * 0.5, event.y + event.h * 0.5), floor_y + 1.1)
	for i in 12:
		var shard: Dictionary = _grab(_shards)
		shard.age = 0.0
		var node: MeshInstance3D = shard.node
		# Mesh stays unit-sized; the shape is a node scale — resizing a
		# BoxMesh per break rebuilt its buffers twelve times in a frame.
		node.scale = Vector3(0.1, 0.1, 0.03) if glass else Vector3(0.14, 0.05, 0.09)
		var material: StandardMaterial3D = node.material_override
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(GLASS_SPARK.r, GLASS_SPARK.g, GLASS_SPARK.b, 0.8) \
			if glass else Color("6b4a33")
		node.material_override = material
		node.position = base + Vector3(randf_range(-0.4, 0.4), randf_range(-0.6, 0.6), randf_range(-0.4, 0.4))
		node.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		node.visible = true
		shard.vel = Vector3(randf_range(-3.0, 3.0), randf_range(2.0, 5.0), randf_range(-3.0, 3.0))
		shard.spin = Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
		shard.alpha = 0.8 if glass else 1.0


func _on_pickup(event: Dictionary) -> void:
	var ring: Dictionary = _grab(_rings)
	ring.age = 0.0
	var node: MeshInstance3D = ring.node
	node.position = _world_pos(Vector2(event.x, event.y), floor_y + 0.1)
	node.scale = Vector3(0.4, 1.0, 0.4)
	node.visible = true


func _on_float(event: Dictionary) -> void:
	var float_item: Dictionary = _grab(_floats)
	float_item.age = 0.0
	var node: Label3D = float_item.node
	node.text = str(event.text)
	node.position = _world_pos(Vector2(event.x, event.y), floor_y + 1.5)
	float_item.base_y = node.position.y
	node.modulate = LIME
	node.visible = true


## A locked door explains itself in the world: a red label pops up above
## the door itself and floats away (longer life than score floats).
func _on_door_locked(event: Dictionary) -> void:
	var item: Dictionary = _grab(_floats)
	item.age = 0.0
	item.life = 1.3
	var node: Label3D = item.node
	node.text = "НУЖНА КАРТА ЛЕСТНИЦЫ" if bool(event.get("stair", false)) \
		else "НУЖНА КАРТА-ПРОПУСК"
	node.position = _world_pos(Vector2(event.x + event.w * 0.5, event.y + event.h * 0.5),
		floor_y + 2.3)
	item.base_y = node.position.y
	node.modulate = Color("ff5c5c")
	node.visible = true


## A monitor dies: cyan sparks, glassy shards, a small shake.
func _on_monitor_broken(event: Dictionary) -> void:
	var base := _world_pos(Vector2(event.x + event.w * 0.5, event.y + event.h * 0.5), floor_y + 0.95)
	var burst: Dictionary = _grab(_sparks)
	burst.age = 0.0
	var burst_node: CPUParticles3D = burst.node
	burst_node.color = Color("59f7d2")
	burst_node.position = base
	burst_node.restart()
	burst_node.emitting = true
	for i in 8:
		var shard: Dictionary = _grab(_shards)
		shard.age = 0.0
		var node: MeshInstance3D = shard.node
		node.scale = Vector3(0.08, 0.08, 0.03)
		var material: StandardMaterial3D = node.material_override
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(0.35, 0.97, 0.82, 0.85)
		node.position = base + Vector3(randf_range(-0.2, 0.2), randf_range(-0.1, 0.2), randf_range(-0.2, 0.2))
		node.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		node.visible = true
		shard.vel = Vector3(randf_range(-2.0, 2.0), randf_range(1.5, 3.5), randf_range(-2.0, 2.0))
		shard.spin = Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
		shard.alpha = 0.85
	_shake(2.0)


func _grab(pool: Array) -> Dictionary:
	var oldest: Dictionary = pool[0]
	for item in pool:
		if item.age >= item.life:
			return item
		if item.age > oldest.age:
			oldest = item
	return oldest


## Expire every pooled effect — the level restart must not keep blood
## decals, shards or casings from the previous run.
func reset() -> void:
	_warmup_until = 0
	_warmup_hidden = true
	for bullet in _bullets:
		(bullet["node"] as MeshInstance3D).visible = false
	for quad in _quads:
		quad["age"] = quad["life"]
		(quad["node"] as MeshInstance3D).visible = false
	for casing in _casings:
		casing["age"] = casing["life"]
		casing["vel"] = Vector3.ZERO
		(casing["node"] as MeshInstance3D).visible = false
	for burst in _sparks:
		burst["age"] = burst["life"]
		burst.node.emitting = false
		burst.node.visible = false
	for decal in _decals:
		decal["age"] = decal["life"]
		(decal["node"] as MeshInstance3D).visible = false
	for shard in _shards:
		shard["age"] = shard["life"]
		shard["vel"] = Vector3.ZERO
		(shard["node"] as MeshInstance3D).visible = false
	for float_item in _floats:
		float_item["age"] = float_item["life"]
		(float_item["node"] as Label3D).visible = false
	for ring in _rings:
		ring["age"] = ring["life"]
		(ring["node"] as MeshInstance3D).visible = false


func _update_quads(delta: float) -> void:
	for quad in _quads:
		if quad.age >= quad.life:
			quad.node.visible = false
			continue
		quad.age += delta
		var t: float = quad.age / quad.life
		var material: StandardMaterial3D = quad.node.material_override
		material.albedo_color.a = 0.85 * (1.0 - t)
		material.emission_energy_multiplier = 3.0 * (1.0 - t)


func _update_casings(delta: float) -> void:
	for casing in _casings:
		if casing.age >= casing.life:
			casing.node.visible = false
			continue
		casing.age += delta
		var node: MeshInstance3D = casing.node
		var vel: Vector3 = casing.vel
		vel.y -= GRAVITY * delta
		casing.vel = vel
		node.position += vel * delta
		node.rotation.x += 9.0 * delta
		node.rotation.z += 7.0 * delta
		if node.position.y < floor_y + FLOOR_Y and vel.y < 0.0:
			node.position.y = floor_y + FLOOR_Y
			vel.y = -vel.y * 0.4
			vel.x *= 0.7
			vel.z *= 0.7
			casing.vel = vel


func _update_sparks() -> void:
	for burst in _sparks:
		if burst.age >= burst.life:
			burst.node.emitting = false
			burst.node.visible = false
			continue
		burst.age += get_process_delta_time()
		burst.node.visible = true


func _update_decals(delta: float) -> void:
	for decal in _decals:
		if decal.age >= decal.life:
			decal.node.visible = false
			continue
		decal.age += delta
		var t: float = decal.age / decal.life
		var material: StandardMaterial3D = decal.node.mesh.material
		material.albedo_color.a = decal.get("alpha", 0.7) * (1.0 - t)


func _update_shards(delta: float) -> void:
	for shard in _shards:
		if shard.age >= shard.life:
			shard.node.visible = false
			continue
		shard.age += delta
		var t: float = shard.age / shard.life
		var node: MeshInstance3D = shard.node
		var vel: Vector3 = shard.vel
		vel.y -= GRAVITY * delta
		shard.vel = vel
		node.position += vel * delta
		node.rotation += shard.spin * delta
		if node.position.y < floor_y + FLOOR_Y and vel.y < 0.0:
			node.position.y = floor_y + FLOOR_Y
			vel.y = -vel.y * 0.4
			vel.x *= 0.6
			vel.z *= 0.6
			shard.vel = vel
		var material: StandardMaterial3D = node.material_override
		material.albedo_color.a = shard.get("alpha", 1.0) * (1.0 - t)


func _update_floats(delta: float) -> void:
	for float_item in _floats:
		if float_item.age >= float_item.life:
			float_item.node.visible = false
			continue
		float_item.age += delta
		var t: float = float_item.age / float_item.life
		var node: Label3D = float_item.node
		node.position.y = float_item.get("base_y", 1.5) + t * 0.8
		node.modulate.a = 1.0 - t


func _update_rings(delta: float) -> void:
	for ring in _rings:
		if ring.age >= ring.life:
			ring.node.visible = false
			continue
		ring.age += delta
		var t: float = ring.age / ring.life
		var s := 0.4 + t * 1.0
		ring.node.scale = Vector3(s, 1.0, s)
		var material: StandardMaterial3D = ring.node.mesh.material
		material.emission_energy_multiplier = 2.0 * (1.0 - t)



