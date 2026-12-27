extends Node

## Game session: owns the simulation, the pixelated 3D viewport, camera,
## input, sound and UI overlays. Simulation units are pixels; world units
## are pixels / PPU (x -> x, y -> z, rotation.y = -angle, meshes face +X).

signal exit_to_menu

const Sim := preload("res://scripts/sim/match.gd")
const CampaignSim := preload("res://scripts/sim/campaign.gd")
const CampaignData := preload("res://data/office/campaign.gd")
const Weapons := preload("res://scripts/weapons.gd")
const WorldBuilder := preload("res://scripts/render/world3d.gd")
const Actors := preload("res://scripts/render/actors.gd")
const Effects := preload("res://scripts/render/effects.gd")
const Hud := preload("res://scripts/ui/hud.gd")
const Overlays := preload("res://scripts/ui/overlays.gd")
const Intro := preload("res://scripts/ui/intro.gd")
const SettingsStore := preload("res://scripts/settings_store.gd")
const Sound := preload("res://scripts/sound.gd")

const PPU := 16.0
const RENDER_SHRINK := 2
const CAMERA_HEIGHT := 31.875
const TOP_FOV := 22.0  # light parallax: walls lean away from the screen centre
const PARALLAX_FOV_MAX := 48.0  # slider 100%: strong lean, still short of fisheye
const CAMERA_FOLLOW := 14.0
const SIDE_OFFSET := Vector3(-9.0, 5.5, 0.0)
const SIDE_LOOK_AT := Vector3(0.0, 1.0, 0.0)
const SIDE_FOV := 55.0
const SHAKE_DECAY := 30.0

enum Mode { READY, PLAY, PAUSE, DEAD, DONE }

var sim: RefCounted
var campaign: Dictionary
var world: Node3D
var actors: Node3D
var effects: Node3D
var camera: Camera3D
var camera_side: Camera3D
var side_view := false
var hud: CanvasLayer
var overlays: CanvasLayer
var intro: CanvasLayer
var sound: Node

var _viewport: SubViewport
var _container: SubViewportContainer
var _freeze := 0.0
var _shake := 0.0
var _notice := ""
var _notice_left := 0.0
var _was_playing := false
var _top_fov := TOP_FOV
var _top_dist := CAMERA_HEIGHT * 0.5 / tan(deg_to_rad(TOP_FOV * 0.5))
var _settings := {}
var _auto_reload := false
var _last_frame_us := 0
var _spike_mute_us := 0
var _event_trace := ""
var _sound_phase := ""
var _side_center := Vector3.ZERO
var _last_aim := -PI / 2.0


func _ready() -> void:
	campaign = CampaignData.build()
	sim = CampaignSim.new(campaign)
	_build_viewport()
	world = WorldBuilder.new()
	_viewport.add_child(world)
	world.build_campaign(campaign)
	actors = Actors.new()
	_viewport.add_child(actors)
	actors.setup(sim, world)
	effects = Effects.new()
	_viewport.add_child(effects)
	effects.setup(sim, world)
	hud = Hud.new()
	add_child(hud)
	overlays = Overlays.new()
	add_child(overlays)
	overlays.resume_requested.connect(_on_resume)
	overlays.restart_requested.connect(_on_restart)
	overlays.menu_requested.connect(func() -> void: exit_to_menu.emit())
	overlays.settings_changed.connect(_on_settings)
	sound = Sound.new()
	add_child(sound)
	sound.toggle(true)
	sound.in_game = true
	_load_and_apply_settings()
	# The intro plays once per launch; restarts (deaths, ЗАНОВО) skip it —
	# the sim stays READY (and ignores input) until the shotgun goes off.
	intro = Intro.new()
	add_child(intro)
	intro.finished.connect(_on_intro_finished)


func _on_intro_finished() -> void:
	sim.submit_action(Sim.Action.START)
	_snap_camera()


## The intro's shotgun blast: the real recording plus a screen kick.
func intro_shot() -> void:
	sound.gun_fire("mossberg")
	add_shake(9.0)


func _build_viewport() -> void:
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.stretch_shrink = RENDER_SHRINK
	_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_container)
	_viewport = SubViewport.new()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.handle_input_locally = false
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_container.add_child(_viewport)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = TOP_FOV
	camera.rotation_degrees = Vector3(-90, 0, 0)
	camera.current = true
	_viewport.add_child(camera)
	camera_side = Camera3D.new()
	camera_side.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera_side.fov = SIDE_FOV
	camera_side.current = false
	_viewport.add_child(camera_side)
	_snap_camera()


func _physics_process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var gap := now - _last_frame_us
	_last_frame_us = now
	_handle_actions()
	_push_input()
	_notice_left = maxf(0.0, _notice_left - delta)
	var marks := ""
	var t := now
	var spent := 0
	if freeze_world():
		_freeze = maxf(0.0, _freeze - delta)
	else:
		var playing_before: bool = sim.mode == Mode.PLAY
		sim.advance(delta)
		_consume_events()
		if sim.hit_stop > 0.0:
			_freeze = sim.hit_stop
			sim.hit_stop = 0.0
		_was_playing = playing_before
		spent = Time.get_ticks_usec() - t
		if spent > 4000:
			marks += " sim=%d" % spent
			t = Time.get_ticks_usec()
	_sync_sound_phase()
	_follow_camera(delta)
	actors.sync(sim, delta, freeze_world())
	spent = Time.get_ticks_usec() - t
	if spent > 4000:
		marks += " actors=%d" % spent
		t = Time.get_ticks_usec()
	effects.sync(sim, delta, freeze_world())
	spent = Time.get_ticks_usec() - t
	if spent > 4000:
		marks += " effects=%d" % spent
		t = Time.get_ticks_usec()
	# Locked-door labels brighten as the player walks up to them.
	world.update_door_labels(sim.player.position, sim.floor_number - 1)
	hud.update_state(_hud_state())
	overlays.sync_state(_overlay_state())
	spent = Time.get_ticks_usec() - t
	if spent > 4000:
		marks += " ui=%d" % spent
	# Frame-time diagnostics: gaps between physics frames catch render-side
	# stalls (shader, texture and font-atlas builds run on the main thread);
	# section marks catch slow simulation or UI work.
	if gap > 30000 and now > _spike_mute_us:
		_spike_mute_us = now + 400000
		print("SPIKE gap=%.1fms%s mode=%d events=[%s] draws=%d prims=%d" % [
			gap / 1000.0, marks, sim.mode, _event_trace,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _sync_sound_phase() -> void:
	var phase := "ready"
	match sim.mode:
		Mode.PLAY:
			phase = "play"
		Mode.PAUSE:
			phase = "pause"
		Mode.DEAD:
			phase = "dead"
		Mode.DONE:
			phase = "done"
	if phase != _sound_phase:
		_sound_phase = phase
		sound.set_phase(phase)
	sound.set_tension(sim.tension() if sim.has_method("tension") else "action")


func freeze_world() -> bool:
	return _freeze > 0.0


func _handle_actions() -> void:
	if Input.is_action_just_pressed("fullscreen"):
		_apply_fullscreen(not _read_fullscreen())
		_settings["fullscreen"] = _read_fullscreen()
		SettingsStore.write(_settings)
	if Input.is_action_just_pressed("camera_view"):
		side_view = not side_view
		camera.current = not side_view
		camera_side.current = side_view
		actors.set_side_view(side_view)
		world.set_side_view(side_view)
	if Input.is_action_just_pressed("pause"):
		# Esc is owned by this poll — exactly one handler per press. An
		# event-phase resume would be re-paused by this very poll within
		# the same physics frame, so resume and settings-back live here.
		if sim.mode == Mode.PLAY and overlays.visible_panel == "":
			_toggle_pause()
		elif sim.mode == Mode.PAUSE and overlays.visible_panel == "pause":
			overlays.hide_all()
			sim.submit_action(Sim.Action.PAUSE)
		elif sim.mode == Mode.PAUSE and overlays.visible_panel == "settings":
			overlays.show_pause_from_settings()
		return
	if sim.mode != Mode.PLAY:
		return
	if Input.is_action_just_pressed("dash"):
		sim.submit_action(Sim.Action.DASH, _aim_angle())
	if Input.is_action_just_pressed("strike"):
		sim.submit_action(Sim.Action.STRIKE, _aim_angle())
	if Input.is_action_just_pressed("reload"):
		sim.submit_action(Sim.Action.RELOAD, _aim_angle())
	_auto_reload_check()
	for index in 3:
		if Input.is_action_just_pressed("weapon_%d" % (index + 1)):
			sim.submit_action(Sim.Action.EQUIP_0 + index, _aim_angle())


## Magazine ran dry with rounds in reserve: reload once, automatically.
## The one-shot flag keeps the poll from spamming RELOAD every frame
## while the reload is in progress; it resets as soon as the weapon
## holds ammo again.
func _auto_reload_check() -> void:
	var stock: Dictionary = sim.player.inventory[sim.player.weapon]
	var empty: bool = stock.loaded == 0 and stock.reserve > 0
	if empty and sim.player.reload_left <= 0.0 and not _auto_reload:
		_auto_reload = true
		sim.submit_action(Sim.Action.RELOAD, _aim_angle())
	elif not empty:
		_auto_reload = false


func _push_input() -> void:
	if sim.mode != Mode.PLAY:
		sim.set_local_input(Vector2.ZERO, _aim_angle(), false)
		return
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	sim.set_local_input(direction, _aim_angle(), Input.is_action_pressed("fire"))


func _aim_angle() -> float:
	if side_view:
		return _last_aim
	var view_size := Vector2(_viewport.size)
	var local := _container.get_local_mouse_position() / float(RENDER_SHRINK)
	var pixels_per_view := CAMERA_HEIGHT * PPU / view_size.y
	var center := _camera_center_px()
	var world := center + (local - view_size * 0.5) * pixels_per_view
	var target: Vector2 = sim.player.position
	if world == target:
		return _last_aim
	_last_aim = (world - target).angle()
	return _last_aim


func _camera_center_px() -> Vector2:
	return Vector2(camera.position.x, camera.position.z) * PPU


func _follow_camera(delta: float) -> void:
	var view_size := Vector2(_viewport.size)
	var half := Vector2(CAMERA_HEIGHT * view_size.x / view_size.y, CAMERA_HEIGHT) * 0.5 * PPU
	var bounds: Vector2 = Vector2(sim.level.size[0], sim.level.size[1])
	var target: Vector2 = sim.player.position
	var lo := half - Vector2.ZERO
	var hi := bounds - half
	target.x = clampf(target.x, minf(lo.x, hi.x), maxf(lo.x, hi.x))
	target.y = clampf(target.y, minf(lo.y, hi.y), maxf(lo.y, hi.y))
	var current := _camera_center_px()
	var weight := 1.0 - exp(-delta * CAMERA_FOLLOW)
	var next := current.lerp(target, weight)
	_shake = maxf(0.0, _shake - SHAKE_DECAY * delta * _shake - 0.001)
	var jitter := Vector2.ZERO
	if _shake > 0.05:
		jitter = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
	var position := (next + jitter) / PPU
	# The camera rides at the player's height: on the floor plane, or partway
	# up the stairwell ring while climbing — no cuts, no loading.
	camera.position = Vector3(position.x, _top_dist + sim.player_world_z(), position.y)
	_follow_side_camera(delta, Vector3(jitter.x, 0.0, jitter.y))


func _follow_side_camera(delta: float, jitter: Vector3) -> void:
	var player: Vector2 = sim.player.position
	var target := Vector3(player.x / PPU, 0.0, player.y / PPU)
	var weight := 1.0 - exp(-delta * CAMERA_FOLLOW)
	_side_center = _side_center.lerp(target, weight)
	var lift := Vector3(0.0, sim.floor_y, 0.0)
	camera_side.position = _side_center + SIDE_OFFSET + lift + jitter
	camera_side.look_at(_side_center + SIDE_LOOK_AT + lift)


func _snap_camera() -> void:
	if sim == null:
		return
	var view_size := Vector2(_viewport.size)
	var half := Vector2(CAMERA_HEIGHT * view_size.x / view_size.y, CAMERA_HEIGHT) * 0.5 * PPU
	var bounds: Vector2 = Vector2(sim.level.size[0], sim.level.size[1])
	var target: Vector2 = sim.player.position
	target.x = clampf(target.x, minf(half.x, bounds.x - half.x), maxf(half.x, bounds.x - half.x))
	target.y = clampf(target.y, minf(half.y, bounds.y - half.y), maxf(half.y, bounds.y - half.y))
	camera.position = Vector3(target.x / PPU, _top_dist + sim.player_world_z(), target.y / PPU)
	_side_center = Vector3(sim.player.position.x / PPU, 0.0, sim.player.position.y / PPU)
	var lift := Vector3(0.0, sim.floor_y, 0.0)
	camera_side.position = _side_center + SIDE_OFFSET + lift
	camera_side.look_at(_side_center + SIDE_LOOK_AT + lift)


func _consume_events() -> void:
	var trace := ""
	for event in sim.drain_events():
		if trace.length() < 80:
			trace += "%s " % event.type
		match event.type:
			"fire":
				_shake = minf(12.0, _shake + Weapons.SPECS[event.weapon]["shake"])
				sound.gun_fire(event.weapon)
			"guard_down":
				_shake = minf(12.0, _shake + 3.0)
			"notice":
				_notice = event.message
				_notice_left = 2.4
			"monitor_broken":
				world.remove_monitor(float(event.x), float(event.y), float(event.w),
					float(event.h), sim.floor_number - 1)
			"floor_changed":
				_notice = "ЭТАЖ %d · %s" % [int(event.floor), str(event.get("name", ""))]
				_notice_left = 2.6
				world.set_active_floor(sim.floor_number - 1)
			"card":
				# Card colors are unique per floor, so greening the lock on
				# every floor hits exactly the floor whose doors it opens.
				world.set_unlocked_everywhere(String(event.get("kind", "")))
			"campaign_reset":
				world.reset_dynamic()
				world.set_active_floor(sim.floor_number - 1)
				_snap_camera()
		effects.handle_event(event)
		if event.has("sound") and event.type != "fire":
			sound.effect(event.sound)
	_event_trace = trace.strip_edges()


func add_shake(amount: float) -> void:
	_shake = minf(12.0, _shake + amount)


func _toggle_pause() -> void:
	if sim.mode == Mode.PLAY:
		sim.submit_action(Sim.Action.PAUSE)
		overlays.show_pause()


func _on_resume() -> void:
	if sim.mode == Mode.PAUSE:
		overlays.hide_all()
		sim.submit_action(Sim.Action.PAUSE)


func _on_restart() -> void:
	overlays.hide_all()
	sim.submit_action(Sim.Action.RESTART)
	_freeze = 0.0
	_notice = ""
	_auto_reload = false
	# The sim rebuilds its geometry fresh; the world sprites and pooled
	# effects must match, or broken doors keep their art while their
	# hitboxes are whole again.
	world.reset_dynamic()
	effects.reset()
	_snap_camera()


## Parallax slider: 0% keeps the tuned light lean, 100% goes strong.
## The ground stays framed at CAMERA_HEIGHT sim px (the camera height
## is recomputed from the fov), so the mouse-to-world aim mapping —
## which is exactly linear and fov-independent — needs no changes.
func set_parallax(percent: float) -> void:
	_top_fov = lerpf(TOP_FOV, PARALLAX_FOV_MAX, clampf(percent / 100.0, 0.0, 1.0))
	_top_dist = CAMERA_HEIGHT * 0.5 / tan(deg_to_rad(_top_fov * 0.5))
	if camera != null:
		camera.fov = _top_fov
		_snap_camera()
	if world != null:
		world.set_camera_height(_top_dist)


func _load_and_apply_settings() -> void:
	_settings = SettingsStore.read()
	_apply_settings(_settings, false)
	overlays.apply_settings(_settings)


func _apply_settings(settings: Dictionary, persist: bool = true) -> void:
	SettingsStore.apply_audio(settings.get("volume", 0.8))
	SettingsStore.apply_fullscreen(settings.get("fullscreen", false))
	set_parallax(settings.get("parallax", 0.0))
	if persist:
		_settings = settings.duplicate()
		SettingsStore.write(_settings)


func _on_settings(volume: float, fullscreen: bool, parallax: float) -> void:
	_apply_settings({"volume": volume, "fullscreen": fullscreen, "parallax": parallax})


func _read_fullscreen() -> bool:
	return DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN


func _apply_fullscreen(enabled: bool) -> void:
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and sim != null and sim.mode == Mode.PLAY:
		sim.submit_action(Sim.Action.PAUSE)
		overlays.show_pause()


func _hud_state() -> Dictionary:
	var spec: Dictionary = Weapons.SPECS[sim.player.weapon]
	var stock: Dictionary = sim.player.inventory[sim.player.weapon]
	return {
		"mode": sim.mode,
		"weapon": sim.player.weapon,
		"capacity": spec.capacity,
		"loaded": stock.loaded,
		"reserve": stock.reserve,
		"reloading": sim.player.reload_left > 0.0,
		"reload_progress": 1.0 - sim.player.reload_left / spec.reload if sim.player.reload_left > 0.0 else 0.0,
		"notice": _notice if _notice_left > 0.0 else "",
		"floor": sim.floor_number,
		"room": sim.room_name,
		"cards": sim.cards,
		"tokens": sim.wallet,
		"owned": sim.player.owned,
	}


func _overlay_state() -> Dictionary:
	return {
		"mode": sim.mode,
		"score": sim.score,
		"stage_name": sim.level_name,
	}
