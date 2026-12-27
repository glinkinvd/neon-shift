extends Node3D

## World builder. Two modes:
##  - build(level): the baked original-art club range (nav_check / tests).
##  - build_campaign(campaign): the office building — one floor per campaign
##    entry, each in its own Node3D container lifted by index * pitch, so all
##    floors exist at once (the dollhouse) and the camera rises through the
##    stairwell shaft without any loading. Office floors are painted
##    procedurally from the room list — no baked layer texture.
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

# Office palette: a dark floor after hours — muted blue-gray shells, plywood
# partitions, pale fluorescent points and a few glowing CRT screens.
const OFFICE_WALL := Color("2a3140")
const OFFICE_WALL_TOP := Color("39424f")
const OFFICE_GROUND := Color("0a0c10")
const PLYWOOD := Color("8a8171")
const PLYWOOD_DARK := Color("5f584a")
const PARTITION_H := 1.15
const MONITOR_GLOW := Color("59f7d2")
const MONITOR_CASE := Color("14181f")
const LED_RED := Color("ff5c5c")
const LED_GREEN := Color("57e389")
const OFFICE_PROP_DIR := "res://assets/office/props/"
## Doors look shut until the player walks up to an accessible one; the
## hysteresis keeps a leaf from flickering on the boundary.
const DOOR_OPEN_DIST := 110.0
const DOOR_CLOSE_DIST := 170.0

const ROOM_COLORS := {
	"openspace": Color("222735"), "corridor": Color("2e3444"),
	"office": Color("242a3a"), "meeting": Color("282f44"),
	"toilet": Color("2a3444"), "kitchen": Color("332e24"),
	"server": Color("171b26"), "stair": Color("232835"),
}

## Per-kind volume heights for office props (walls 2.75, partitions 1.15).
const OFFICE_PROP_H := {
	"desk": 0.62, "chair": 0.42, "meeting_table": 0.62, "server_rack": 1.25,
	"copier": 0.75, "vending": 1.35, "plant": 0.85, "kitchen_counter": 0.62,
	"fridge": 1.1, "wc_stall": 1.3, "locker": 1.2, "shelf": 1.0,
	"file_cabinet": 0.75, "water_cooler": 1.05,
}

## Door leaves tint to their card color so a locked doorway reads at a
## glance; the label word mirrors the HUD icons.
const LOCK_TINT := {
	"blue": Color(0.62, 0.82, 1.45), "yellow": Color(1.5, 1.3, 0.6),
	"orange": Color(1.55, 1.0, 0.5), "black": Color(0.42, 0.42, 0.52),
}
const CARD_WORDS := {
	"blue": "СИНЯЯ", "yellow": "ЖЁЛТАЯ", "orange": "ОРАНЖЕВАЯ", "black": "ЧЁРНАЯ",
}

const STAIR_STEPS := 36

var sprites: Sprites
var _mats: Dictionary = {}
var _office_tex: Dictionary = {}
var _level: Dictionary
var _fixtures: Dictionary = {}
var _monitors: Array = []
var _door_labels: Array = []
## Every office door's leaf: shut until the player closes in on an
## accessible one (see update_doors). Locked doors carry their LED here
## and green up when the matching card is taken — the leaf stays shut.
var _animated_doors: Array = []
var _floor_containers: Array = []
var _owner: Node3D = self
var _office := false
var _exit_sprites: Dictionary = {}
var _exit_open := false
var _side_view := false
var _flat_sprites: Array = []
var _omni_count := 0
var _warmup_until := 0
var _warmup_done := false


## Briefly draw the broken fixture art (club) or dead monitor screens (office)
## at spawn: their textures upload to the GPU and shader variants compile
## here, not on the first breach. Time-based, because the first render lands
## ~0.8 s after launch.
func _start_warmup() -> void:
	if _office:
		for monitor in _monitors:
			if bool(monitor.alive):
				(monitor.screen as MeshInstance3D).material_override = monitor.broken
	else:
		for pair in _fixtures.values():
			if pair.get("broken") != null:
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
		if _office:
			for monitor in _monitors:
				if bool(monitor.alive):
					(monitor.screen as MeshInstance3D).material_override = monitor.glow
		else:
			for pair in _fixtures.values():
				if pair.get("broken") != null:
					(pair["mat"] as StandardMaterial3D).albedo_texture = pair["intact"]
			var open: Sprite3D = _exit_sprites.get("open", null)
			if open != null:
				open.visible = false
		set_process(false)


func build(level: Dictionary) -> void:
	sprites = Sprites.new()
	_office = false
	_owner = self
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


## The office building: one container per floor, lifted by pitch. Floors two
## steps away from the active one are hidden (see set_active_floor) — the
## sim freezes them anyway, so this is pure render culling.
func build_campaign(campaign: Dictionary) -> void:
	sprites = Sprites.new()
	_office = true
	_environment()
	var pitch := float(campaign.get("pitch", 3.2))
	var index := 0
	for level in campaign.floors:
		var container := Node3D.new()
		container.position.y = index * pitch
		add_child(container)
		_floor_containers.append(container)
		_owner = container
		_build_office_floor(level, index, pitch)
		index += 1
	_owner = self
	set_active_floor(int(campaign.get("start_floor", 0)))
	_start_warmup()


func set_active_floor(index: int) -> void:
	# The top-down camera sees the topmost slab: any floor above the active
	# one would cover it completely (the identical layouts even looked
	# plausible). Show the active floor and everything below — through the
	# stairwell hole the lower floors stay visible — and hide everything
	# above.
	for i in _floor_containers.size():
		(_floor_containers[i] as Node3D).visible = i <= index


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
	_owner.add_child(node)
	return node


func world_pos(px: Vector2, y := 0.0) -> Vector3:
	return Vector3(px.x / PPU, y, px.y / PPU)


func office_texture(file: String) -> Texture2D:
	if not _office_tex.has(file):
		_office_tex[file] = load(OFFICE_PROP_DIR + file)
	return _office_tex[file]


func remove_fixture(x: float, y: float, w: float, h: float, floor_index := 0) -> void:
	var pair: Dictionary = _fixtures.get(_fixture_key(floor_index, x, y, w, h), {})
	if pair.is_empty():
		return
	var top: MeshInstance3D = pair["top"]
	var box_node: MeshInstance3D = pair.get("box")
	if pair.get("broken") != null:
		(pair["mat"] as StandardMaterial3D).albedo_texture = pair["broken"]
	if box_node != null:
		# A broken door is an EMPTY opening: the box goes away and the
		# debris art drops to the floor as rubble.
		box_node.visible = false
		top.position.y = 0.03
	else:
		# Glass: the pane shatters away entirely.
		top.visible = false
	var led: Dictionary = pair.get("led", {})
	if not led.is_empty():
		(led.node as MeshInstance3D).visible = false


## A monitor died: its screen swaps to the broken art and stops glowing.
func remove_monitor(x: float, y: float, w: float, h: float, floor_index := 0) -> void:
	for monitor in _monitors:
		var rect: Rect2 = monitor.rect
		if int(monitor.floor) == floor_index \
				and absf(rect.position.x - x) < 0.5 and absf(rect.position.y - y) < 0.5 \
				and absf(rect.size.x - w) < 0.5 and absf(rect.size.y - h) < 0.5:
			monitor.alive = false
			(monitor.screen as MeshInstance3D).material_override = monitor.broken
			return


## Card colors are unique per floor, so unlocking a color everywhere hits
## exactly one floor — the one whose doors it opens. The leaf stays shut:
## the door becomes accessible, and opens when the player walks up to it.
func set_unlocked_everywhere(lock: String) -> void:
	for door in _animated_doors:
		if String(door.lock) != lock:
			continue
		door.unlocked = true
		var led: Dictionary = door.led
		if not led.is_empty():
			(led.node as MeshInstance3D).visible = true
			_set_led(led, LED_GREEN)
	for label in _door_labels:
		if String(label.lock) == lock:
			label.open = true
			(label.node as Label3D).visible = false


func _set_led(led: Dictionary, color: Color) -> void:
	var material: StandardMaterial3D = led.mat
	material.albedo_color = color
	material.emission = color


## Restore every dynamic visual: fixture art and boxes, monitor screens,
## door LEDs, leaves and the locked-door labels. The sim rebuilds fresh
## geometry on restart — the world must match, or open doorways keep their
## gone leaves while their hitboxes are back.
func reset_dynamic() -> void:
	for pair in _fixtures.values():
		if pair.get("broken") != null:
			(pair["mat"] as StandardMaterial3D).albedo_texture = pair["intact"]
		var top: MeshInstance3D = pair["top"]
		var box_node: MeshInstance3D = pair.get("box")
		if box_node != null:
			box_node.visible = true
			top.position.y = WALL_H + 0.012
		else:
			top.visible = true
			top.position.y = WALL_H + 0.012
		var led: Dictionary = pair.get("led", {})
		if not led.is_empty():
			(led.node as MeshInstance3D).visible = true
			_set_led(led, LED_RED)
	for door in _animated_doors:
		door.unlocked = false
		door.open = false
		(door.box as MeshInstance3D).visible = true
		(door.top as MeshInstance3D).visible = true
		var door_led: Dictionary = door.led
		if not door_led.is_empty():
			(door_led.node as MeshInstance3D).visible = true
			_set_led(door_led, LED_RED)
	for label in _door_labels:
		label.open = false
		(label.node as Label3D).visible = false
	for monitor in _monitors:
		monitor.alive = bool(monitor.start_alive)
		(monitor.screen as MeshInstance3D).material_override = monitor.glow if bool(monitor.alive) \
			else monitor.dead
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


func _fixture_key(floor_index: int, x: float, y: float, w: float, h: float) -> String:
	return "%d_%d_%d_%d_%d" % [floor_index, roundi(x), roundi(y), roundi(w), roundi(h)]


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
	_owner.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.75, 0.8, 1.0)
	sun.light_energy = 0.4
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.shadow_enabled = false
	_owner.add_child(sun)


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
	_owner.add_child(node)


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
		_owner.add_child(node)


## Club fixtures from the baked manifest (intact/broken art pairs).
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
		_fixtures[_fixture_key(0, x, y, w, h)] = {
			"mat": top.material_override, "top": top, "box": box_node,
			"intact": sprites.texture(String(pair.intact.file)),
			"broken": sprites.texture(String(pair.broken.file)),
			"led": {}, "lock": "",
		}


## The top face is always alpha-blended: the broken art is scattered
## debris on a transparent canvas, and an opaque face would render that
## canvas black. On a door the transparency reveals the dark box beneath
## (an open doorway with fragments); on glass it reveals the floor.
func _fixture_top(size: Vector2, pos: Vector3, file: String) -> MeshInstance3D:
	var node := _flat_quad(size, pos, sprites.texture(file))
	node.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return node


## Club props from the baked manifest: volumetric boxes with the prop art
## on the top face (see PROP_HEIGHTS for the ordering).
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
		var x := float(prop[1])
		var y := float(prop[2])
		var w := float(prop[3])
		var h := float(prop[4])
		var cx := (x + w * 0.5) / PPU
		var cz := (y + h * 0.5) / PPU
		var height: float = PROP_HEIGHTS.get(String(prop[0]), 0.6)
		box(Vector3(w / PPU, height, h / PPU), WALL_COLOR, Vector3(cx, height * 0.5, cz))
		var node := _flat_quad(Vector2(w / PPU, h / PPU), Vector3(cx, height + 0.012, cz),
			sprites.tight_texture(entry.file))


# --- Office floors ----------------------------------------------------------


func _build_office_floor(level: Dictionary, floor_index: int, pitch: float) -> void:
	var size: Array = level.get("size", [1440, 820])
	box(Vector3(size[0] / PPU, GROUND_H, size[1] / PPU), OFFICE_GROUND,
		Vector3(size[0] / PPU * 0.5, -GROUND_H * 0.5, size[1] / PPU * 0.5))
	_room_slabs(level)
	_walls_office(level.get("walls", []))
	_partitions(level.get("partitions", []))
	_build_office_fixtures(level, floor_index)
	_props_office(level.get("props", []))
	_monitors_office(level, floor_index)
	_lights(level.get("lights", []))
	_stairs(level, pitch)
	_save_points(level.get("saves", []))


## The floor is painted from the room list — carpet, corridor, tile, server
## grays. The stairwell shaft stays open (no slab) except a small landing in
## front of the stair door; the steps render below.
func _room_slabs(level: Dictionary) -> void:
	var shaft: Array = level.get("stairs", [])
	var shaft_rect := Rect2(float(shaft[0]), float(shaft[1]), float(shaft[2]), float(shaft[3]))
	for room in level.get("rooms", []):
		var rect := Rect2(float(room[1]), float(room[2]), float(room[3]), float(room[4]))
		var color: Color = ROOM_COLORS.get(String(room[0]), Color("191d26"))
		if String(room[0]) == "stair":
			# Landing strip in front of the stair door, the rest is the hole.
			var landing := _landing_rect(shaft_rect, level)
			if landing.has_area():
				_slab(landing, ROOM_COLORS["corridor"])
			continue
		_slab(rect, color)


func _landing_rect(shaft_rect: Rect2, level: Dictionary) -> Rect2:
	for door in level.doors:
		var rect := Rect2(float(door[0]), float(door[1]), float(door[2]), float(door[3]))
		if rect.grow(2.0).intersects(shaft_rect):
			return rect.grow(24.0).intersection(shaft_rect)
	return Rect2()


func _slab(rect: Rect2, color: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(rect.size.x / PPU, rect.size.y / PPU)
	node.mesh = mesh
	var m := mat(color)
	m.roughness = 0.95
	node.material_override = m
	node.position = Vector3(rect.get_center().x / PPU, FLOOR_Y, rect.get_center().y / PPU)
	_owner.add_child(node)


func _walls_office(walls: Array) -> void:
	for wall in walls:
		var w := float(wall[2])
		var h := float(wall[3])
		var cx := (float(wall[0]) + w * 0.5) / PPU
		var cz := (float(wall[1]) + h * 0.5) / PPU
		box(Vector3(w / PPU, WALL_H, h / PPU), OFFICE_WALL, Vector3(cx, WALL_H * 0.5, cz))
		var node := MeshInstance3D.new()
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(w / PPU, h / PPU)
		node.mesh = mesh
		var m := mat(OFFICE_WALL_TOP)
		m.roughness = 0.9
		node.material_override = m
		node.position = Vector3(cx, WALL_H + 0.012, cz)
		_owner.add_child(node)


## Plywood partitions: low boxes with the tileable plywood texture on top.
func _partitions(partitions: Array) -> void:
	for partition in partitions:
		var w := float(partition[2])
		var h := float(partition[3])
		var cx := (float(partition[0]) + w * 0.5) / PPU
		var cz := (float(partition[1]) + h * 0.5) / PPU
		box(Vector3(w / PPU, PARTITION_H, h / PPU), PLYWOOD_DARK, Vector3(cx, PARTITION_H * 0.5, cz))
		var node := MeshInstance3D.new()
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(w / PPU, h / PPU)
		node.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_texture = office_texture("partition_tile.png")
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.uv1_scale = Vector3(w / 64.0, h / 64.0, 1.0)
		node.material_override = m
		node.position = Vector3(cx, PARTITION_H + 0.012, cz)
		_owner.add_child(node)


func _build_office_fixtures(level: Dictionary, floor_index: int) -> void:
	for door in level.doors:
		var rect := Rect2(float(door[0]), float(door[1]), float(door[2]), float(door[3]))
		var lock := String(door[4]) if door.size() > 4 else ""
		_office_door(rect, floor_index, lock)
	for glass in level.glass:
		_office_fixture(Rect2(float(glass[0]), float(glass[1]), float(glass[2]), float(glass[3])),
			floor_index, "glass", "", "")


## Every office door wears a leaf and looks shut until the player walks up
## to an accessible one (see update_doors). A card-locked leaf is tinted to
## its card color, carries a red LED and a label naming the color; the
## matching card greens the LED but the leaf stays shut — it opens on
## approach just like any other door.
func _office_door(rect: Rect2, floor_index: int, lock: String) -> void:
	var cx := (rect.position.x + rect.size.x * 0.5) / PPU
	var cz := (rect.position.y + rect.size.y * 0.5) / PPU
	var box_node := box(Vector3(rect.size.x / PPU, WALL_H, rect.size.y / PPU), OFFICE_WALL,
		Vector3(cx, WALL_H * 0.5, cz))
	var top := _flat_quad(Vector2(rect.size.x / PPU, rect.size.y / PPU),
		Vector3(cx, WALL_H + 0.012, cz), office_texture("door_office.png"))
	var m := top.material_override
	var led := {}
	if lock != "":
		m.albedo_color = LOCK_TINT.get(lock, Color.WHITE)
		led = _door_led(rect, cx, cz)
		_door_labels.append(_door_label(rect, floor_index, lock))
	_animated_doors.append({
		"box": box_node, "top": top, "center": rect.get_center(),
		"floor": floor_index, "lock": lock, "led": led,
		"unlocked": false, "open": false,
	})


## A locked door explains itself in the world: a persistent red label above
## the leaf naming the card color. No timer, no pulse — the alpha follows
## the player's distance (see update_doors), and it draws over every
## sprite, so the character can never cover it.
func _door_label(rect: Rect2, floor_index: int, lock: String) -> Dictionary:
	var node := Label3D.new()
	node.text = "НУЖНА %s КЛЮЧ-КАРТА" % String(CARD_WORDS.get(lock, lock))
	node.font_size = 64
	node.pixel_size = 0.016
	node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	node.no_depth_test = true
	node.render_priority = 30
	node.outline_size = 10
	node.modulate = Color("ff5c5c", 0.0)
	node.outline_modulate = Color("201018", 0.0)
	var center := Vector2(rect.position.x + rect.size.x * 0.5,
		rect.position.y + rect.size.y * 0.5)
	node.position = Vector3(center.x / PPU, WALL_H + 0.5, center.y / PPU)
	_owner.add_child(node)
	return {"node": node, "center": center, "floor": floor_index, "lock": lock,
		"mod": Color("ff5c5c"), "out": Color("201018"), "open": false}


## Per-frame door state for the active floor: an accessible leaf (no lock,
## or its card is taken) opens when the player walks up to it and shuts
## again once they walk away; locked leaves stay shut. The locked-door
## labels brighten with distance on top of that.
func update_doors(player: Vector2, floor_index: int) -> void:
	for door in _animated_doors:
		if int(door.floor) != floor_index:
			continue
		var accessible := String(door.lock) == "" or bool(door.unlocked)
		var dist := player.distance_to(door.center)
		if bool(door.open):
			if not accessible or dist > DOOR_CLOSE_DIST:
				door.open = false
		elif accessible and dist <= DOOR_OPEN_DIST:
			door.open = true
		(door.box as MeshInstance3D).visible = not bool(door.open)
		(door.top as MeshInstance3D).visible = not bool(door.open)
	for label in _door_labels:
		var node: Label3D = label.node
		if bool(label.open) or int(label.floor) != floor_index:
			node.visible = false
			continue
		var alpha := clampf(1.0 - (player.distance_to(label.center) - 80.0) / 240.0, 0.0, 1.0)
		node.visible = alpha > 0.01
		var mod: Color = label.mod
		mod.a = alpha
		node.modulate = mod
		var out: Color = label.out
		out.a = alpha
		node.outline_modulate = out


## Glass: a floating see-through pane, no box — the sim lets vision through
## it and so does the render.
func _office_fixture(rect: Rect2, floor_index: int, kind: String, lock: String, _art := "") -> void:
	var cx := (rect.position.x + rect.size.x * 0.5) / PPU
	var cz := (rect.position.y + rect.size.y * 0.5) / PPU
	var top := _flat_quad(Vector2(rect.size.x / PPU, rect.size.y / PPU),
		Vector3(cx, WALL_H + 0.012, cz), null)
	var m := top.material_override
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color("9fdcea", 0.4)
	_fixtures[_fixture_key(floor_index, rect.position.x, rect.position.y, rect.size.x, rect.size.y)] = {
		"mat": m, "top": top, "box": null, "intact": m.albedo_texture, "broken": null,
		"led": {}, "lock": "", "floor": floor_index,
	}


## A tiny emissive LED chip on the door's top face: red while the card lock
## holds, green once the matching card unlocks it.
func _door_led(rect: Rect2, cx: float, cz: float) -> Dictionary:
	var node := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(0.14, 0.14)
	node.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = LED_RED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = LED_RED
	m.emission_energy_multiplier = 1.6
	node.material_override = m
	node.position = Vector3(
		cx + (rect.size.x * 0.5 - 5.0) / PPU, WALL_H + 0.016,
		cz + (rect.size.y * 0.5 - 5.0) / PPU)
	_owner.add_child(node)
	return {"node": node, "mat": m}


func _flat_quad(size: Vector2, pos: Vector3, texture: Texture2D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = size
	node.mesh = mesh
	var m := StandardMaterial3D.new()
	if texture != null:
		m.albedo_texture = texture
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 1.0
	node.material_override = m
	node.position = pos
	_owner.add_child(node)
	return node


func _props_office(props: Array) -> void:
	for prop in props:
		var kind := String(prop[0])
		var w := float(prop[3])
		var h := float(prop[4])
		var cx := (float(prop[1]) + w * 0.5) / PPU
		var cz := (float(prop[2]) + h * 0.5) / PPU
		var height: float = OFFICE_PROP_H.get(kind, 0.6)
		box(Vector3(w / PPU, height, h / PPU), PLYWOOD_DARK, Vector3(cx, height * 0.5, cz))
		var texture: Texture2D = office_texture(kind + ".png")
		if texture != null:
			var node := _flat_quad(Vector2(w / PPU, h / PPU), Vector3(cx, height + 0.012, cz), texture)
			node.material_override.roughness = 1.0


## Monitors: a small case on top of its desk with a glowing screen quad.
## The sim rect is the whole desk (a shot into the desk kills the screen),
## but the render is the monitor art size — not a slab over the desk.
## Dead screens (role "") render the dark art and never glow.
func _monitors_office(level: Dictionary, floor_index: int) -> void:
	for entry in level.get("monitors", []):
		var rect := Rect2(float(entry[0]), float(entry[1]), float(entry[2]), float(entry[3]))
		var role := String(entry[4]) if entry.size() > 4 else "patrol"
		var cx := (rect.position.x + rect.size.x * 0.5) / PPU
		var cz := (rect.position.y + rect.size.y * 0.5) / PPU
		var desk_h: float = OFFICE_PROP_H.get("desk", 0.62)
		var case_h := 0.3
		var case_size := Vector2(36.0 / PPU, 28.0 / PPU)
		box(Vector3(case_size.x, case_h, case_size.y), MONITOR_CASE,
			Vector3(cx, desk_h + case_h * 0.5, cz))
		var alive := role != ""
		var screen := _flat_quad(case_size,
			Vector3(cx, desk_h + case_h + 0.012, cz), null)
		var glow := screen.material_override
		glow.albedo_texture = office_texture("monitor.png")
		glow.emission_enabled = true
		glow.emission = MONITOR_GLOW
		glow.emission_energy_multiplier = 1.4
		var broken_m := StandardMaterial3D.new()
		broken_m.albedo_texture = office_texture("monitor_broken.png")
		broken_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		broken_m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		broken_m.roughness = 1.0
		var dead_m := StandardMaterial3D.new()
		dead_m.albedo_texture = office_texture("monitor_off.png")
		dead_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dead_m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		dead_m.roughness = 1.0
		if not alive:
			screen.material_override = dead_m
		_monitors.append({
			"floor": floor_index, "rect": rect, "screen": screen,
			"glow": glow, "broken": broken_m, "dead": dead_m,
			"alive": alive, "start_alive": alive,
		})


func _save_points(saves: Array) -> void:
	for save in saves:
		var texture := office_texture("save_point.png")
		if texture == null:
			continue
		var node := _flat_quad(Vector2(28.0 / PPU, 28.0 / PPU),
			Vector3(float(save[0]) / PPU, 0.03, float(save[1]) / PPU), texture)


## The square-spiral staircase: steps rising along the ring perimeter, plus
## the solid core block inside the ring. One loop of the ring = one floor.
func _stairs(level: Dictionary, pitch: float) -> void:
	var shaft: Array = level.get("stairs", [])
	if shaft.is_empty():
		return
	var inset := 24.0
	var ring := Rect2(float(shaft[0]) + inset, float(shaft[1]) + inset,
		float(shaft[2]) - inset * 2.0, float(shaft[3]) - inset * 2.0)
	var perimeter := 2.0 * (ring.size.x + ring.size.y)
	for i in STAIR_STEPS:
		var arc := (float(i) + 0.5) / float(STAIR_STEPS) * perimeter
		var point := _point_at_arc(ring, arc)
		var t := arc / perimeter
		var node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.75, 0.1, 0.75)
		node.mesh = mesh
		node.material_override = mat(Color("3a414d"))
		node.position = Vector3(point.x / PPU, t * pitch + 0.05, point.y / PPU)
		_owner.add_child(node)
	# The well core inside the ring, full segment height (stacks into a column).
	var core := Rect2(ring.position + Vector2(6, 6), ring.size - Vector2(12, 12))
	if core.has_area():
		box(Vector3(core.size.x / PPU, pitch, core.size.y / PPU), OFFICE_WALL,
			Vector3(core.get_center().x / PPU, pitch * 0.5, core.get_center().y / PPU))


func _point_at_arc(ring: Rect2, arc: float) -> Vector2:
	var perimeter := 2.0 * (ring.size.x + ring.size.y)
	arc = fposmod(arc, perimeter)
	if arc < ring.size.x:
		return Vector2(ring.position.x + arc, ring.position.y)
	arc -= ring.size.x
	if arc < ring.size.y:
		return Vector2(ring.end.x, ring.position.y + arc)
	arc -= ring.size.y
	if arc < ring.size.x:
		return Vector2(ring.end.x - arc, ring.end.y)
	arc -= ring.size.x
	return Vector2(ring.position.x, ring.end.y - arc)


func _lights(lights: Array) -> void:
	var omni_left := 4 if _office else MAX_OMNI
	for light in lights:
		var color := Color(light[2])
		if omni_left > 0:
			var node := OmniLight3D.new()
			node.light_color = color
			node.omni_range = 5.0
			node.light_energy = 0.75
			node.shadow_enabled = false
			node.position = world_pos(Vector2(light[0], light[1]), 2.2)
			_owner.add_child(node)
			omni_left -= 1


func _exit_pad(exit: Array) -> void:
	var open := sprites.make_flat("exit_open.png", 1)
	var closed := sprites.make_flat("exit_closed.png", 1)
	var center := Vector3(exit[0] / PPU, EXIT_Y, exit[1] / PPU)
	open.position = center
	closed.position = center
	open.visible = false
	_owner.add_child(open)
	_owner.add_child(closed)
	_register_flat(open, 120.0)
	_register_flat(closed, 120.0)
	_exit_sprites = {"open": open, "closed": closed}
	set_exit_open(false)


func set_exit_open(open: bool) -> void:
	if _exit_sprites.is_empty():
		return
	if _exit_open == open:
		return
	_exit_open = open
	_exit_sprites.get("open", null).visible = open
	_exit_sprites.get("closed", null).visible = not open


func _register_flat(sprite: Sprite3D, height_px: float) -> void:
	_flat_sprites.append({
		"sprite": sprite,
		"flat_y": sprite.position.y,
		"height": height_px / PPU,
	})
