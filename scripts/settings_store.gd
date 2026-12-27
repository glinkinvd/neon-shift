extends RefCounted

## Persistent user settings (volume, fullscreen, parallax) kept in
## user://settings.cfg. Screens read with read() to initialise their
## controls and write through write() on every change; the actual
## application (audio bus, window mode, camera fov) stays with the
## owning screen via the small helpers below.

const PATH := "user://settings.cfg"

const DEFAULTS := {"volume": 0.8, "fullscreen": false, "parallax": 100.0}


static func read() -> Dictionary:
	var out := DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		out["volume"] = clampf(float(cfg.get_value("audio", "volume", DEFAULTS["volume"])), 0.0, 1.0)
		out["fullscreen"] = bool(cfg.get_value("video", "fullscreen", DEFAULTS["fullscreen"]))
		out["parallax"] = clampf(float(cfg.get_value("video", "parallax", DEFAULTS["parallax"])), 0.0, 100.0)
	return out


static func write(settings: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", clampf(float(settings.get("volume", 0.8)), 0.0, 1.0))
	cfg.set_value("video", "fullscreen", bool(settings.get("fullscreen", false)))
	cfg.set_value("video", "parallax", clampf(float(settings.get("parallax", 0.0)), 0.0, 100.0))
	cfg.save(PATH)


static func apply_audio(volume: float) -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(clampf(volume, 0.0001, 1.0)))
	AudioServer.set_bus_mute(bus, volume <= 0.001)


static func apply_fullscreen(enabled: bool) -> void:
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED)
