extends Node3D

## Static world builder: environment, ground, floors, walls, doors/glass,
## props, neon strips and the extraction pad. Simulation units are pixels;
## world units are pixels / PPU (x -> x, y -> z, meshes face +X).

const PPU := 16.0
const WALL_H := 2.75
const WALL_TOP := 0.16
const BG_COLOR := Color("0b0d12")
const AMBIENT_COLOR := Color("3a3f55")
const FOG_COLOR := Color("10131c")
const ASPHALT := Color("20242d")
const WALL_COLOR := Color("353c4e")
const WALL_EDGE := Color("4b5470")
const DOOR_COLOR := Color("6b4a33")
const EXIT_CLOSED := Color("f34e91")
const EXIT_OPEN := Color("b8ff5c")
const GLASS_COLOR := Color(0.65, 0.82, 0.95, 0.35)
const MAX_OMNI := 18

var _mats: Dictionary = {}
var _emis: Dictionary = {}
var _fixtures: Dictionary = {}
var _exit_mat: StandardMaterial3D
var _exit_open := false
var _omni_count := 0
var _rng := RandomNumberGenerator.new()


func build(level: Dictionary) -> void:
	_rng.seed = 20261227
	_environment()
	_ground(level)
	_floors(level.get("floor", []))
	_walls(level.get("walls", []))
	_doors(level.get("doors", []))
	_glass(level.get("glass", []))
	_props(level.get("props", []))
	_lights(level.get("lights", []))
	_exit_pad(level.get("exit", [0, 0]))


func mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html(false)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 1.0
		m.metallic = 0.0
		_mats[key] = m
	return _mats[key]


func emis(color: Color, energy := 2.0) -> StandardMaterial3D:
	var key := "%s@%.1f" % [color.to_html(false), energy]
	if not _emis.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 1.0
		m.metallic = 0.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
		_emis[key] = m
	return _emis[key]


func box(size: Vector3, color: Color, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = mat(color)
	node.position = pos
	add_child(node)
	return node


func glow_box(size: Vector3, color: Color, energy: float, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = emis(color, energy)
	node.position = pos
	add_child(node)
	return node


func world_pos(px: Vector2, y := 0.0) -> Vector3:
	return Vector3(px.x / PPU, y, px.y / PPU)


func remove_fixture(x: float, y: float, w: float, h: float) -> void:
	var nodes: Array = _fixtures.get(_fixture_key(x, y, w, h), [])
	for node in nodes:
		if is_instance_valid(node):
			node.visible = false


func set_exit_open(open: bool) -> void:
	if _exit_open == open:
		return
	_exit_open = open
	if _exit_mat != null:
		_apply_exit(open)


func _apply_exit(open: bool) -> void:
	var color: Color = EXIT_OPEN if open else EXIT_CLOSED
	var energy := 1.8 if open else 1.0
	_exit_mat.albedo_color = color
	_exit_mat.emission = color
	_exit_mat.emission_energy_multiplier = energy


func _fixture_key(x: float, y: float, w: float, h: float) -> String:
	return "%d_%d_%d_%d" % [roundi(x), roundi(y), roundi(w), roundi(h)]


func _center(values: Array) -> Vector2:
	return Vector2(float(values[0]) + float(values[2]) * 0.5, float(values[1]) + float(values[3]) * 0.5)


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT_COLOR
	env.ambient_light_energy = 0.95
	env.fog_enabled = true
	env.fog_light_color = FOG_COLOR
	env.fog_density = 0.005
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.1
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.75, 0.8, 1.0)
	sun.light_energy = 0.45
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.shadow_enabled = false
	add_child(sun)


func _ground(level: Dictionary) -> void:
	var size: Array = level.get("size", [1440, 820])
	var node := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(size[0] / PPU, size[1] / PPU)
	node.mesh = mesh
	node.material_override = mat(ASPHALT)
	node.position = Vector3(size[0] / PPU * 0.5, 0.0, size[1] / PPU * 0.5)
	add_child(node)


func _floors(floors: Array) -> void:
	for slab in floors:
		var w: float = slab[2] / PPU
		var h: float = slab[3] / PPU
		var base := Color(slab[4]).lightened(0.22)
		var shift := _rng.randf_range(-0.05, 0.05)
		var color := base.lightened(shift) if shift > 0.0 else base.darkened(-shift)
		var node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(w, 0.12, h)
		node.mesh = mesh
		node.material_override = mat(color)
		node.position = Vector3((slab[0] + slab[2] * 0.5) / PPU, 0.06, (slab[1] + slab[3] * 0.5) / PPU)
		add_child(node)


func _walls(walls: Array) -> void:
	for wall in walls:
		var w: float = wall[2] / PPU
		var h: float = wall[3] / PPU
		var center := _center(wall)
		var cx := center.x / PPU
		var cz := center.y / PPU
		box(Vector3(w, WALL_H, h), WALL_COLOR, Vector3(cx, WALL_H * 0.5, cz))
		box(Vector3(w + 0.04, WALL_TOP, h + 0.04), WALL_EDGE, Vector3(cx, WALL_H + WALL_TOP * 0.5, cz))


func _doors(doors: Array) -> void:
	for door in doors:
		var w: float = door[2] / PPU
		var h: float = door[3] / PPU
		var center := _center(door)
		var cx := center.x / PPU
		var cz := center.y / PPU
		var nodes: Array = []
		var panel := box(Vector3(w, 2.1, h), DOOR_COLOR, Vector3(cx, 1.05, cz))
		nodes.append(panel)
		var across := Vector3(w + 0.06, 0.08, h + 0.06)
		var frame := glow_box(across, Color("ffd584"), 1.8, Vector3(cx, 2.14, cz))
		nodes.append(frame)
		_fixtures[_fixture_key(door[0], door[1], door[2], door[3])] = nodes


func _glass(glass: Array) -> void:
	for pane in glass:
		var w: float = pane[2] / PPU
		var h: float = pane[3] / PPU
		var center := _center(pane)
		var cx := center.x / PPU
		var cz := center.y / PPU
		var nodes: Array = []
		var node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(w, 2.2, h)
		node.mesh = mesh
		node.material_override = _glass_mat()
		node.position = Vector3(cx, 1.2, cz)
		add_child(node)
		nodes.append(node)
		var edge := glow_box(Vector3(w + 0.04, 0.06, h + 0.04), Color("57c1f3"), 1.2, Vector3(cx, 2.32, cz))
		nodes.append(edge)
		_fixtures[_fixture_key(pane[0], pane[1], pane[2], pane[3])] = nodes


func _glass_mat() -> StandardMaterial3D:
	var key := "glass"
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = GLASS_COLOR
		m.roughness = 1.0
		m.metallic = 0.0
		m.emission_enabled = true
		m.emission = Color(0.34, 0.56, 0.72)
		m.emission_energy_multiplier = 0.35
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]


func _exit_pad(exit: Array) -> void:
	var cx := float(exit[0]) / PPU
	var cz := float(exit[1]) / PPU
	var half := 30.0 / PPU
	var bar := Vector3(half * 2.0, 0.05, 0.08)
	box(bar, WALL_COLOR, Vector3(cx, 0.03, cz - half))
	box(bar, WALL_COLOR, Vector3(cx, 0.03, cz + half))
	box(Vector3(0.08, 0.05, half * 2.0), WALL_COLOR, Vector3(cx - half, 0.03, cz))
	box(Vector3(0.08, 0.05, half * 2.0), WALL_COLOR, Vector3(cx + half, 0.03, cz))
	var node := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(half * 1.7, half * 1.7)
	node.mesh = mesh
	_exit_mat = StandardMaterial3D.new()
	_exit_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_exit_mat.emission_enabled = true
	_exit_mat.emission = EXIT_CLOSED
	_exit_mat.emission_energy_multiplier = 1.2
	_exit_mat.albedo_color = EXIT_CLOSED
	node.mesh.material = _exit_mat
	node.position = Vector3(cx, 0.14, cz)
	add_child(node)
	_fixtures["exit"] = [node]


func _props(props: Array) -> void:
	for prop in props:
		var kind: String = prop[0]
		var w: float = prop[3] / PPU
		var h: float = prop[4] / PPU
		var pos := Vector3((float(prop[1]) + prop[3] * 0.5) / PPU, 0.0, (float(prop[2]) + prop[4] * 0.5) / PPU)
		var front: String = prop[5] if prop.size() > 5 else ""
		var yaw := _front_yaw(front)
		match kind:
			"fountain": _prop_fountain(pos, w)
			"tree": _prop_tree(pos, w)
			"crate": _prop_crate(pos, w)
			"lamp": _prop_lamp(pos, yaw)
			"sofa": _prop_sofa(pos, w, yaw)
			"table": _prop_table(pos, w, h)
			"booth": _prop_booth(pos, w, h)
			"bench": _prop_bench(pos, w, yaw)
			"bar": _prop_bar(pos, w, yaw)
			"arcade": _prop_arcade(pos, w, h, yaw)
			"rack": _prop_rack(pos, w, h, yaw)
			"kitchen": _prop_kitchen(pos, w, h, yaw)
			"server": _prop_server(pos, w, h, yaw)
			"desk": _prop_desk(pos, w, h, yaw)
			"chair": _prop_chair(pos, w, yaw)
			"console": _prop_console(pos, w, h, yaw)
			"workbench": _prop_workbench(pos, w, h, yaw)
			"fan": _prop_fan(pos, w)
			"antenna": _prop_antenna(pos, w)


func _front_yaw(front: String) -> float:
	match front:
		"n": return PI * 0.5
		"s": return -PI * 0.5
		"w": return PI
		"v": return PI * 0.5
		_: return 0.0


func _prop_fountain(pos: Vector3, w: float) -> void:
	var r := maxf(w * 0.5, 1.2)
	var pool := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = 0.5
	mesh.radial_segments = 8
	pool.mesh = mesh
	pool.material_override = mat(Color("4a4f5e"))
	pool.position = pos + Vector3(0.0, 0.25, 0.0)
	add_child(pool)
	var water := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = r * 0.82
	disc.bottom_radius = r * 0.82
	disc.height = 0.04
	disc.radial_segments = 8
	water.mesh = disc
	water.material_override = emis(Color("57c1f3"), 0.7)
	water.position = pos + Vector3(0.0, 0.48, 0.0)
	add_child(water)
	box(Vector3(0.3, 1.1, 0.3), Color("5a6070"), pos + Vector3(0.0, 0.5, 0.0))
	for i in 2:
		var bowl := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.28
		bm.bottom_radius = 0.16
		bm.height = 0.18
		bm.radial_segments = 7
		bowl.mesh = bm
		bowl.material_override = mat(Color("5a6070"))
		var side := 1.0 if i == 0 else -1.0
		bowl.position = pos + Vector3(side * r * 0.8, 0.7, 0.0)
		add_child(bowl)


func _prop_tree(pos: Vector3, w: float) -> void:
	box(Vector3(0.18, 1.4, 0.18), Color("4a3527"), pos + Vector3(0.0, 0.7, 0.0))
	var crown := 90.0 / PPU
	var base := Color("35502e")
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = crown * 0.5
	cone.height = 1.1
	cone.radial_segments = 7
	var low := MeshInstance3D.new()
	low.mesh = cone
	low.material_override = mat(base)
	low.position = pos + Vector3(0.0, 1.7, 0.0)
	add_child(low)
	var top := MeshInstance3D.new()
	var tc := CylinderMesh.new()
	tc.top_radius = 0.02
	tc.bottom_radius = crown * 0.34
	tc.height = 0.9
	tc.radial_segments = 7
	top.mesh = tc
	top.material_override = mat(base.lightened(0.06))
	top.position = pos + Vector3(0.0, 2.5, 0.0)
	add_child(top)


func _prop_crate(pos: Vector3, w: float) -> void:
	var size := Vector3(maxf(w, 1.0), 0.9, maxf(w, 1.0))
	box(size, Color("7a5a3a"), pos + Vector3(0.0, 0.45, 0.0))
	box(Vector3(size.x + 0.03, 0.08, size.z + 0.03), Color("5e4429"), pos + Vector3(0.0, 0.9, 0.0))


func _prop_lamp(pos: Vector3, yaw: float) -> void:
	box(Vector3(0.16, 2.6, 0.16), Color("2a2e3a"), pos + Vector3(0.0, 1.3, 0.0))
	var hues := [Color("57c1f3"), Color("f34e91"), Color("bc67fa")]
	var hue: Color = hues[_omni_count % hues.size()]
	glow_box(Vector3(0.34, 0.16, 0.34), hue, 1.6, pos + Vector3(0.0, 2.7, 0.0))
	if _omni_count < MAX_OMNI:
		var light := OmniLight3D.new()
		light.light_color = hue
		light.omni_range = 6.0
		light.light_energy = 1.2
		light.shadow_enabled = false
		light.position = pos + Vector3(0.0, 2.5, 0.0)
		add_child(light)
		_omni_count += 1


func _prop_sofa(pos: Vector3, w: float, yaw: float) -> void:
	box(Vector3(w, 0.35, 0.8), Color("5c3a4d"), pos + Vector3(0.0, 0.18, 0.0))
	var back := Node3D.new()
	back.rotation.y = yaw
	add_child(back)
	var back_node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, 0.8, 0.16)
	back_node.mesh = mesh
	back_node.material_override = mat(Color("4d3040"))
	back_node.position = Vector3(0.0, 0.55, -0.32)
	back.add_child(back_node)
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.16, 0.5, 0.8)
	arm.mesh = am
	arm.material_override = mat(Color("4d3040"))
	arm.position = Vector3(-w * 0.5 + 0.08, 0.42, 0.0)
	back.add_child(arm)
	var arm2 := MeshInstance3D.new()
	arm2.mesh = am
	arm2.material_override = mat(Color("4d3040"))
	arm2.position = Vector3(w * 0.5 - 0.08, 0.42, 0.0)
	back.add_child(arm2)


func _prop_table(pos: Vector3, w: float, h: float) -> void:
	box(Vector3(w, 0.1, h), Color("3a3f4d"), pos + Vector3(0.0, 0.62, 0.0))
	for off in [Vector3(w * 0.5 - 0.08, 0, h * 0.5 - 0.08), Vector3(-w * 0.5 + 0.08, 0, h * 0.5 - 0.08), Vector3(w * 0.5 - 0.08, 0, -h * 0.5 + 0.08), Vector3(-w * 0.5 + 0.08, 0, -h * 0.5 + 0.08)]:
		box(Vector3(0.09, 0.62, 0.09), Color("2c303b"), pos + Vector3(off.x, 0.31, off.z))


func _prop_booth(pos: Vector3, w: float, h: float) -> void:
	box(Vector3(w, 0.4, h * 0.4), Color("6e2f4f"), pos + Vector3(0.0, 0.2, h * 0.22))
	box(Vector3(w, 1.1, 0.14), Color("5a2740"), pos + Vector3(0.0, 0.55, -h * 0.42))
	box(Vector3(w * 0.6, 0.08, 0.5), Color("33384a"), pos + Vector3(0.0, 0.6, 0.1))
	box(Vector3(0.1, 0.6, 0.1), Color("33384a"), pos + Vector3(-w * 0.2, 0.3, 0.1))
	box(Vector3(0.1, 0.6, 0.1), Color("33384a"), pos + Vector3(w * 0.2, 0.3, 0.1))
	glow_box(Vector3(w * 0.5, 0.05, 0.03), Color("f34e91"), 1.5, pos + Vector3(0.0, 1.15, -h * 0.42))


func _prop_bench(pos: Vector3, w: float, yaw: float) -> void:
	var root := Node3D.new()
	root.rotation.y = yaw
	root.position = pos
	add_child(root)
	var seat := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, 0.1, 0.45)
	seat.mesh = mesh
	seat.material_override = mat(Color("4a3527"))
	seat.position = Vector3(0.0, 0.42, 0.0)
	root.add_child(seat)
	for off in [-w * 0.5 + 0.1, w * 0.5 - 0.1]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.08, 0.42, 0.4)
		leg.mesh = lm
		leg.material_override = mat(Color("2f2820"))
		leg.position = Vector3(off, 0.21, 0.0)
		root.add_child(leg)
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, 0.5, 0.08)
	back.mesh = bm
	back.material_override = mat(Color("4a3527"))
	back.position = Vector3(0.0, 0.7, -0.2)
	root.add_child(back)


func _prop_bar(pos: Vector3, w: float, yaw: float) -> void:
	box(Vector3(w, 1.05, 0.6), Color("2c2633"), pos + Vector3(0.0, 0.52, 0.0))
	glow_box(Vector3(w * 0.9, 0.06, 0.05), Color("f34e91"), 1.8, pos + Vector3(0.0, 1.1, 0.26))
	var top := Node3D.new()
	top.rotation.y = yaw
	add_child(top)
	var shelf := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w * 0.8, 0.05, 0.2)
	shelf.mesh = mesh
	shelf.material_override = mat(Color("3a3142"))
	shelf.position = Vector3(0.0, 1.6, -0.1)
	top.add_child(shelf)


func _prop_arcade(pos: Vector3, w: float, h: float, yaw: float) -> void:
	var root := Node3D.new()
	root.rotation.y = yaw
	root.position = pos
	add_child(root)
	var body := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, 1.5, h * 0.7)
	body.mesh = mesh
	body.material_override = mat(Color("2b2f3c"))
	body.position = Vector3(0.0, 0.75, 0.0)
	root.add_child(body)
	var screen := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(w * 0.7, 0.5, 0.03)
	screen.mesh = sm
	screen.material_override = emis(Color("f34e91"), 2.2)
	screen.position = Vector3(0.0, 1.05, h * 0.35)
	root.add_child(screen)


func _prop_rack(pos: Vector3, w: float, h: float, yaw: float) -> void:
	var root := Node3D.new()
	root.rotation.y = yaw
	root.position = pos
	add_child(root)
	for side in [-w * 0.5, w * 0.5]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.08, 1.6, h * 0.7)
		post.mesh = pm
		post.material_override = mat(Color("3d4452"))
		post.position = Vector3(side, 0.8, 0.0)
		root.add_child(post)
	for level in [0.55, 1.15]:
		var shelf := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(w, 0.06, h * 0.7)
		shelf.mesh = sm
		shelf.material_override = mat(Color("4a5263"))
		shelf.position = Vector3(0.0, level, 0.0)
		root.add_child(shelf)
		var item := MeshInstance3D.new()
		var im := BoxMesh.new()
		im.size = Vector3(w * 0.3, 0.2, h * 0.4)
		item.mesh = im
		item.material_override = mat(Color("b8ff5c").darkened(0.55))
		item.position = Vector3(-w * 0.15, level + 0.13, 0.0)
		root.add_child(item)


func _prop_kitchen(pos: Vector3, w: float, h: float, yaw: float) -> void:
	var root := Node3D.new()
	root.rotation.y = yaw
	root.position = pos
	add_child(root)
	var counter := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, 0.85, h)
	counter.mesh = mesh
	counter.material_override = mat(Color("535a68"))
	counter.position = Vector3(0.0, 0.42, 0.0)
	root.add_child(counter)
	var top := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(w + 0.04, 0.06, h + 0.04)
	top.mesh = tm
	top.material_override = mat(Color("8f97a8"))
	top.position = Vector3(0.0, 0.88, 0.0)
	root.add_child(top)


func _prop_server(pos: Vector3, w: float, h: float, yaw: float) -> void:
	var root := Node3D.new()
	root.rotation.y = yaw
	root.position = pos
	add_child(root)
	var rack := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, 1.7, h)
	rack.mesh = mesh
	rack.material_override = mat(Color("1d212b"))
	rack.position = Vector3(0.0, 0.85, 0.0)
	root.add_child(rack)
	for i in 4:
		var dot := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(0.05, 0.05, 0.02)
		dot.mesh = dm
		dot.material_override = emis(Color("57c1f3"), 2.4)
		dot.position = Vector3(w * 0.3, 0.35 + i * 0.32, h * 0.5 + 0.01)
		root.add_child(dot)


func _prop_desk(pos: Vector3, w: float, h: float, yaw: float) -> void:
	var root := Node3D.new()
	root.rotation.y = yaw
	root.position = pos
	add_child(root)
	var top := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(w, 0.08, h)
	top.mesh = tm
	top.material_override = mat(Color("3c4250"))
	top.position = Vector3(0.0, 0.72, 0.0)
	root.add_child(top)
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, 0.7, 0.07)
	back.mesh = bm
	back.material_override = mat(Color("30353f"))
	back.position = Vector3(0.0, 0.36, -h * 0.5 + 0.04)
	root.add_child(back)


func _prop_chair(pos: Vector3, w: float, yaw: float) -> void:
	var root := Node3D.new()
	root.rotation.y = yaw
	root.position = pos
	add_child(root)
	var seat := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w * 0.8, 0.08, w * 0.8)
	seat.mesh = mesh
	seat.material_override = mat(Color("373d4c"))
	seat.position = Vector3(0.0, 0.42, 0.0)
	root.add_child(seat)
	var stem := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.07
	cm.height = 0.42
	cm.radial_segments = 6
	stem.mesh = cm
	stem.material_override = mat(Color("242932"))
	stem.position = Vector3(0.0, 0.21, 0.0)
	root.add_child(stem)


func _prop_console(pos: Vector3, w: float, h: float, yaw: float) -> void:
	var root := Node3D.new()
	root.rotation.y = yaw
	root.position = pos
	add_child(root)
	var base := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, 0.7, h)
	base.mesh = mesh
	base.material_override = mat(Color("2e3442"))
	base.position = Vector3(0.0, 0.35, 0.0)
	root.add_child(base)
	var panel := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(w * 0.85, 0.05, h * 0.7)
	panel.mesh = pm
	panel.material_override = emis(Color("b8ff5c"), 1.6)
	panel.rotation.x = -0.5
	panel.position = Vector3(0.0, 0.78, h * 0.12)
	root.add_child(panel)


func _prop_workbench(pos: Vector3, w: float, h: float, yaw: float) -> void:
	var root := Node3D.new()
	root.rotation.y = yaw
	root.position = pos
	add_child(root)
	var bench := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, 0.1, h)
	bench.mesh = mesh
	bench.material_override = mat(Color("6b4a33"))
	bench.position = Vector3(0.0, 0.78, 0.0)
	root.add_child(bench)
	for off in [-w * 0.5 + 0.07, w * 0.5 - 0.07]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.09, 0.78, h * 0.9)
		leg.mesh = lm
		leg.material_override = mat(Color("4a3a2c"))
		leg.position = Vector3(off, 0.39, 0.0)
		root.add_child(leg)


func _prop_fan(pos: Vector3, w: float) -> void:
	var shroud := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = w * 0.5
	mesh.bottom_radius = w * 0.5
	mesh.height = 0.3
	mesh.radial_segments = 8
	shroud.mesh = mesh
	shroud.material_override = mat(Color("39404e"))
	shroud.rotation.z = PI * 0.5
	shroud.position = pos + Vector3(0.0, 1.2, 0.0)
	add_child(shroud)
	box(Vector3(0.12, 1.2, 0.12), Color("242932"), pos + Vector3(0.0, 0.6, 0.0))
	for i in 3:
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w * 0.85, 0.04, 0.12)
		blade.mesh = bm
		blade.material_override = mat(Color("5a6274"))
		blade.rotation.y = i * TAU / 3.0
		blade.position = pos + Vector3(0.0, 1.2, 0.0)
		add_child(blade)


func _prop_antenna(pos: Vector3, w: float) -> void:
	box(Vector3(0.1, 2.6, 0.1), Color("3a4150"), pos + Vector3(0.0, 1.3, 0.0))
	for i in 3:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5 - i * 0.12, 0.04, 0.04)
		bar.mesh = bm
		bar.material_override = mat(Color("5a6274"))
		bar.position = pos + Vector3(0.0, 1.7 + i * 0.4, 0.0)
		add_child(bar)
	glow_box(Vector3(0.08, 0.08, 0.08), Color("f34e91"), 2.0, pos + Vector3(0.0, 2.7, 0.0))


func _lights(lights: Array) -> void:
	var omni_left := 3
	var index := 0
	for light in lights:
		var color := Color(light[2])
		var pos := world_pos(Vector2(light[0], light[1]))
		var strip := glow_box(Vector3(60.0 / PPU, 0.05, 8.0 / PPU), color, 1.3, pos + Vector3(0.0, 0.03, 0.0))
		# Level data gives only a point; alternate the strip orientation so
		# neighbouring strips read as a varied neon layout on the floor.
		if index % 2 == 1:
			strip.rotation.y = PI * 0.5
		if omni_left > 0:
			var node := OmniLight3D.new()
			node.light_color = color
			node.omni_range = 5.0
			node.light_energy = 0.8
			node.shadow_enabled = false
			node.position = pos + Vector3(0.0, 1.8, 0.0)
			add_child(node)
			omni_left -= 1
		index += 1
