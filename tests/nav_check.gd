extends SceneTree

# Nav + reset regression: breaking each fixture must produce exactly the
# same navigation as a full rebuild (guards the regional-rebuild fast
# path), and the world's dynamic sprites must round-trip through
# reset_dynamic() (guards the ЗАНОВО visual reset).

const GeometryLib := preload("res://scripts/sim/geometry.gd")
const LevelData := preload("res://data/test_level.gd")
const WorldBuilder := preload("res://scripts/render/world3d.gd")


func _initialize() -> void:
	var level: Dictionary = LevelData.LEVEL
	var failures := 0
	# The sim models only breakable fixtures — card-locked doors and glass.
	# A free doorway is a plain passage: no fixture, nothing to break.
	var count: int = GeometryLib.new(level).fixtures.size()
	for index in count:
		var fresh := GeometryLib.new(level)
		var incremental := GeometryLib.new(level)
		var rect: Rect2 = incremental.fixtures[index]["rect"]
		if not incremental.break_fixture(rect, true):
			print("NAV FAIL fixture %d did not break" % index)
			failures += 1
			continue
		fresh.fixtures[index]["broken"] = true
		fresh._rebuild()
		if fresh.open_cells != incremental.open_cells:
			print("NAV FAIL fixture %d: open_cells differ" % index)
			failures += 1
		if fresh.links != incremental.links:
			print("NAV FAIL fixture %d: links differ" % index)
			failures += 1
	if failures > 0:
		quit(1)
		return
	print("NAV OK fixtures=%d" % count)

	var world := WorldBuilder.new()
	world.build(level)
	var key: String = world._fixtures.keys()[0]
	var parts := key.split("_")
	world.remove_fixture(float(parts[1]), float(parts[2]), float(parts[3]), float(parts[4]),
		int(parts[0]))
	var pair: Dictionary = world._fixtures[key]
	var mat: StandardMaterial3D = pair["mat"]
	if mat.albedo_texture != pair["broken"]:
		print("RESET FAIL: fixture did not switch to broken art")
		quit(1)
		return
	world.set_exit_open(true)
	world.reset_dynamic()
	if mat.albedo_texture != pair["intact"]:
		print("RESET FAIL: fixture not restored")
		quit(1)
		return
	if world._exit_open:
		print("RESET FAIL: exit pad still open")
		quit(1)
		return
	print("RESET OK")
	quit(0)
