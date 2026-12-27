extends Node3D

## Static world builder from the baked original-art assets (tools/extract):
## the floor is the level layer texture painted by the JS renderer code, walls
## are volumetric boxes with the baked wall art on their top face, props and
## fixtures are the original sprite PNGs lying flat on the floor plane.
## Simulation units are pixels; world units are pixels / PPU (x -> x, y -> z).

const Sprites := preload("res://scripts/render/sprites.gd")

const PPU := 16.0
const WALL_H := 2.75
const GROUND_H := 0.3
const FLOOR_Y := 0.02
const PROP_Y := 0.035
const FIXTURE_Y := 0.045
const EXIT_Y := 0.03
const BG_COLOR := Color("0b0d12")
const AMBIENT_COLOR := Color("3a3f55")
const FOG_COLOR := Color("10131c")
const WALL_COLOR := Color("1c232b")
const GROUND_COLOR := Color("0e0a1a")
const MAX_OMNI := 12

var sprites: Sprites
var _mats: Dictionary = {}
var _level: Dictionary
var _fixtures: Dictionary = {}
var _exit_sprites: Dictionary = {}
var _exit_open := false
var _side_view := false
var _flat_sprites: Array = []
var _omni_count := 0
var _warmup_until := 0
var _warmup_done := false


## Briefly draw the broken fixture art and the open exit pad at spawn:
## their textures upload to the GPU and shader variants compile here,
## not on the first breach / first cleared exit. Time-based, because the
## first render lands ~0.8 s after launch.
func _start_warmup() -> void:
	for pair in _fixtures.values():
		(pair["mat"] as StandardMaterial3D).albedo_texture = pair["broken"]
	var open: Sprite3D = _exit_sprites.get("open", null)
	if open != null:
		open.visible = true
	_warmup_until = Time.get_ticks_msec() + 2000


func _process(_delta: float) -> void:
	if not _warmup_done:
		if Time.get_ticks_msec() < _warmup_until:
			return
		_warmup_done = true
		for pair in _fixtures.values():
			(pair["mat"] as StandardMaterial3D).albedo_texture = pair["intact"]
		var open: Sprite3D = _exit_sprites.get("open", null)
		if open != null:
			open.visible = false
		set_process(false)


func build(level: Dictionary) -> void:
	sprites = Sprites.new()
	_level = level
	_environment()
	_ground(level)
	_floor(level)
	_walls(level.get("walls", []))
	_build_fixtures()
	_props(level.get("props", []))
	_lights(level.get("lights", []))
	_exit_pad(level.get("exit", [0, 0]))
	_start_warmup()


func mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html(false)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 1.0
		m.metallic = 0.0
		_mats[key] = m
	return _mats[key]


func box(size: Vector3, color: Color, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = mat(color)
	node.position = pos
	add_child(node)
	return node


func world_pos(px: Vector2, y := 0.0) -> Vector3:
	return Vector3(px.x / PPU, y, px.y / PPU)


func remove_fixture(x: float, y: float, w: float, h: float) -> void:
	var pair: Dictionary = _fixtures.get(_fixture_key(x, y, w, h), {})
	if pair.is_empty():
		return
	(pair["mat"] as StandardMaterial3D).albedo_texture = pair["broken"]
	# A broken door is an EMPTY opening: the box goes away (the sim stops
	# blocking it too) and the debris art drops to the floor as rubble.
	# Glass keeps its floating pane and only swaps the art.
	var box_node: MeshInstance3D = pair.get("box")
	if box_node != null:
		box_node.visible = false
		(pair["top"] as MeshInstance3D).position.y = 0.03


func set_exit_open(open: bool) -> void:
	if _exit_open == open:
		return
	_exit_open = open
	_exit_sprites.get("open", null).visible = open
	_exit_sprites.get("closed", null).visible = not open


## Restore every breakable fixture to its intact art and close the exit
## pad. The sim rebuilds its geometry on restart — the world sprites
## must match, or doors stay visually broken while their hitboxes are
## back (reported after a ЗАНОВО from the death screen).
func reset_dynamic() -> void:
	for pair in _fixtures.values():
		(pair["mat"] as StandardMaterial3D).albedo_texture = pair["intact"]
		var box_node: MeshInstance3D = pair.get("box")
		if box_node != null:
			box_node.visible = true
			(pair["top"] as MeshInstance3D).position.y = WALL_H + 0.012
	set_exit_open(false)


## Toggle the cardboard-theatre mode used by the side camera: flat floor
## sprites stand up and face the camera.
func set_side_view(on: bool) -> void:
	if _side_view == on:
		return
	_side_view = on
	for entry in _flat_sprites:
		var sprite: Sprite3D = entry.sprite
		if on:
			sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			sprite.position.y = entry.height * 0.5 * 0.92
		else:
			sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			sprite.position.y = entry.flat_y


## Keep the optical depth of the fog constant as the parallax slider
## moves the camera closer (higher fov) or further away.
func set_camera_height(height: float) -> void:
	if _env != null:
		_env.fog_density = FOG_DENSITY * FOG_CAMERA_DIST / maxf(height, 1.0)


func _fixture_key(x: float, y: float, w: float, h: float) -> String:
	return "%d_%d_%d_%d" % [roundi(x), roundi(y), roundi(w), roundi(h)]


const FOG_DENSITY := 0.00097  # tuned for the default top camera distance
const FOG_CAMERA_DIST := 81.98  # CAMERA_HEIGHT*0.5/tan(11°) — the distance the density was matched to

var _env: Environment


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT_COLOR
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = FOG_COLOR
	env.fog_density = FOG_DENSITY  # matched to the top camera distance (was 0.004 @ y=20)
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.05
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env = env
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.75, 0.8, 1.0)
	sun.light_energy = 0.4
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.shadow_enabled = false
	add_child(sun)


func _ground(level: Dictionary) -> void:
	var size: Array = level.get("size", [1440, 820])
	box(Vector3(size[0] / PPU, GROUND_H, size[1] / PPU), GROUND_COLOR,
		Vector3(size[0] / PPU * 0.5, -GROUND_H * 0.5, size[1] / PPU * 0.5))


## One textured quad carrying the level layer baked by the original JS
## renderer (tiles, decals, neon glows, wall shadows).
func _floor(level: Dictionary) -> void:
	var size: Array = level.get("size", [1440, 820])
	var node := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(size[0] / PPU, size[1] / PPU)
	node.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_texture = sprites.layer_texture()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 1.0
	node.material_override = m
	node.position = Vector3(size[0] / PPU * 0.5, FLOOR_Y, size[1] / PPU * 0.5)
	add_child(node)


func _walls(walls: Array) -> void:
	for wall in walls:
		var x := float(wall[0])
		var y := float(wall[1])
		var w := float(wall[2])
		var h := float(wall[3])
		var cx := (x + w * 0.5) / PPU
		var cz := (y + h * 0.5) / PPU
		box(Vector3(w / PPU, WALL_H, h / PPU), WALL_COLOR, Vector3(cx, WALL_H * 0.5, cz))
		# The top face carries the exact baked wall art, so the top-down view
		# stays pixel-identical to the browser version.
		var node := MeshInstance3D.new()
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(w / PPU, h / PPU)
		node.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_texture = sprites.crop_image(String(sprites.manifest.layer), Rect2i(x, y, w, h))
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.roughness = 1.0
		node.material_override = m
		node.position = Vector3(cx, WALL_H + 0.012, cz)
		add_child(node)


func _build_fixtures() -> void:
	var by_id: Dictionary = {}
	for entry in sprites.manifest.fixtures:
		var item: Dictionary = by_id.get_or_add(String(entry.id), {})
		item[String(entry.state)] = entry
	for id in by_id:
		var pair: Dictionary = by_id[id]
		if not pair.has("intact") or not pair.has("broken"):
			continue
		var rect: Array = pair.intact.rect
		var x := float(rect[0])
		var y := float(rect[1])
		var w := float(rect[2])
		var h := float(rect[3])
		var cx := (x + w * 0.5) / PPU
		var cz := (y + h * 0.5) / PPU
		var glass: bool = String(pair.intact.get("kind", "door")) == "glass"
		var box_node: MeshInstance3D = null
		# Doors are solid wall segments: a dark box with the panel art on
		# top. Glass is a floating see-through pane — the sim lets vision
		# through it, and the art's alpha keeps the floor visible. The top
		# face spans the sprite canvas (pw/ph), which may overhang the sim
		# rect exactly like the original flat sprite did.
		if not glass:
			box_node = box(Vector3(w / PPU, WALL_H, h / PPU), WALL_COLOR, Vector3(cx, WALL_H * 0.5, cz))
		var top := _fixture_top(
			Vector2(float(pair.intact.pw) / PPU, float(pair.intact.ph) / PPU),
			Vector3(cx, WALL_H + 0.012, cz), String(pair.intact.file))
		_fixtures[_fixture_key(rect[0], rect[1], rect[2], rect[3])] = {
			"mat": top.material_override,
			"top": top,
			"box": box_node,
			"intact": sprites.texture(String(pair.intact.file)),
			"broken": sprites.texture(String(pair.broken.file)),
		}


## The top face is always alpha-blended: the broken art is scattered
## debris on a transparent canvas, and an opaque face would render that
## canvas black. On a door the transparency reveals the dark box beneath
## (an open doorway with fragments); on glass it reveals the floor.
func _fixture_top(size: Vector2, pos: Vector3, file: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = size
	node.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_texture = sprites.texture(file)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 1.0
	node.material_override = m
	node.position = pos
	add_child(node)
	return node


## Per-kind volume heights, world units. The perspective camera leans
## taller volumes harder at the screen edges — walls are 2.75 — so the
## ordering is: crates < bench ≈ table ≈ sofa < fountain < booth <
## lamp < tree < walls.
const PROP_HEIGHTS := {
	"crate": 0.55,
	"bench": 0.65,
	"table": 0.7,
	"sofa": 0.7,
	"fountain": 0.9,
	"booth": 1.3,
	"lamp": 1.6,
	"tree": 2.3,
}


func _props(props: Array) -> void:
	var baked: Dictionary = {}
	for entry in sprites.manifest.props:
		baked[int(entry.index)] = entry
	for i in props.size():
		var prop: Array = props[i]
		if not baked.has(i):
			continue
		var entry: Dictionary = baked[i]
		# Volumetric like the walls: a box carrying the prop art on its
		# top face, so the parallax leans props along with the walls.
		# Heights are per kind (prop[0]) and proportionate to each other.
		var x := float(prop[1])
		var y := float(prop[2])
		var w := float(prop[3])
		var h := float(prop[4])
		var cx := (x + w * 0.5) / PPU
		var cz := (y + h * 0.5) / PPU
		var height: float = PROP_HEIGHTS.get(String(prop[0]), 0.6)
		box(Vector3(w / PPU, height, h / PPU), WALL_COLOR, Vector3(cx, height * 0.5, cz))
		var node := MeshInstance3D.new()
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(w / PPU, h / PPU)
		node.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_texture = sprites.tight_texture(entry.file)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.roughness = 1.0
		node.material_override = m
		node.position = Vector3(cx, height + 0.012, cz)
		add_child(node)


func _lights(lights: Array) -> void:
	var omni_left := MAX_OMNI
	for light in lights:
		var color := Color(light[2])
		if omni_left > 0:
			var node := OmniLight3D.new()
			node.light_color = color
			node.omni_range = 5.0
			node.light_energy = 0.75
			node.shadow_enabled = false
			node.position = world_pos(Vector2(light[0], light[1]), 2.2)
			add_child(node)
			omni_left -= 1


func _exit_pad(exit: Array) -> void:
	var open := sprites.make_flat("exit_open.png", 1)
	var closed := sprites.make_flat("exit_closed.png", 1)
	var center := Vector3(exit[0] / PPU, EXIT_Y, exit[1] / PPU)
	open.position = center
	closed.position = center
	open.visible = false
	add_child(open)
	add_child(closed)
	_register_flat(open, 120.0)
	_register_flat(closed, 120.0)
	_exit_sprites = {"open": open, "closed": closed}
	set_exit_open(false)


func _register_flat(sprite: Sprite3D, height_px: float) -> void:
	_flat_sprites.append({
		"sprite": sprite,
		"flat_y": sprite.position.y,
		"height": height_px / PPU,
	})
