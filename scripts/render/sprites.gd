extends RefCounted

## Registry for the baked original-art sprite assets (tools/extract pipeline).
## Simulation pixels map 1:1 onto sprite pixels; PPU converts to world units.
## All sprites are Sprite3D lying flat on the floor plane (texture right = +X,
## texture down = +Z, matching the browser version's screen axes).

const PPU := 16.0
const DIR := "res://assets/sprites/"
const PHASES := 12
const WALK_CYCLE := 48.0  # sim px per full step cycle (STEP_CYCLE_DISTANCE)

var manifest: Dictionary
var _textures: Dictionary = {}


func _init() -> void:
	var file := FileAccess.open(DIR + "manifest.json", FileAccess.READ)
	manifest = JSON.parse_string(file.get_as_text()) as Dictionary


func texture(file: String) -> Texture2D:
	if not _textures.has(file):
		_textures[file] = load(DIR + file)
	return _textures[file]


func layer_texture() -> Texture2D:
	return texture(manifest.layer)


func crop_image(file: String, region: Rect2i) -> ImageTexture:
	var image := (texture(file) as Texture2D).get_image()
	return ImageTexture.create_from_image(image.get_region(region))


## The art cropped to its opaque pixels — transparent canvas margins
## would render as black on an opaque volume top face.
func tight_texture(file: String) -> Texture2D:
	var source := texture(file) as Texture2D
	var image := source.get_image()
	if image == null:
		return source
	var rect := image.get_used_rect()
	if rect.size.x <= 0 or rect.size.y <= 0:
		return source
	var atlas := AtlasTexture.new()
	atlas.atlas = source
	atlas.region = Rect2(rect)
	return atlas


static func char_name(type: String, weapon: String, phase: int) -> String:
	return "%s:%s:p%d" % [type, weapon, posmod(phase, PHASES)]


static func char_fallen(type: String) -> String:
	return "%s:fallen" % type


static func guard_type(role: String) -> String:
	return "guard_" + role


func has_char_frame(name: String) -> bool:
	return manifest.characters.frames.has(name)


func make_character_sprite(frame: String) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = texture(manifest.characters.sheet)
	sprite.pixel_size = 1.0 / PPU
	sprite.region_enabled = true
	sprite.render_priority = 3
	sprite.shaded = false
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.rotation_degrees.x = -90.0
	_set_region(sprite, frame)
	return sprite


func set_char_frame(sprite: Sprite3D, frame: String) -> void:
	if sprite.has_meta("char_frame") and sprite.get_meta("char_frame") == frame:
		return
	sprite.set_meta("char_frame", frame)
	_set_region(sprite, frame)


func _set_region(sprite: Sprite3D, frame: String) -> void:
	var rect: Array = manifest.characters.frames[frame]
	sprite.region_rect = Rect2i(rect[0], rect[1], rect[2], rect[3])


## A flat sprite centred on its node origin (props, fixtures, pickups...).
func make_flat(file: String, priority := 2) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = texture(file)
	sprite.pixel_size = 1.0 / PPU
	sprite.shaded = false
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.render_priority = priority
	sprite.rotation_degrees.x = -90.0
	return sprite


## Walk-phase index from the sim's normalized step accumulator.
static func phase_index(steps: float) -> int:
	return int(steps * PHASES) % PHASES
