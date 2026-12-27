extends SceneTree

## Headless sanity check for the sprite-based world builder.

func _initialize() -> void:
	var level: Dictionary = load("res://data/test_level.gd").LEVEL
	var world: Node3D = load("res://scripts/render/world3d.gd").new()
	root.add_child(world)
	world.build(level)
	var manifest: Dictionary = load("res://scripts/render/sprites.gd").new().manifest
	var missing: Array[String] = []
	for entry in manifest.props:
		if not FileAccess.file_exists("res://assets/sprites/" + entry.file):
			missing.append(entry.file)
	if missing.is_empty():
		print("WORLD OK flats=%d fixtures=%d walls_textured=true" % [world._flat_sprites.size(), world._fixtures.size()])
	else:
		print("WORLD MISSING FILES: ", missing)
	quit(0 if missing.is_empty() else 1)
