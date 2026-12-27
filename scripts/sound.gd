extends Node

## Game audio: the rendered soundtrack (two ogg loops crossfaded per phase)
## plus CC0 gun recordings, and tiny procedural blips for sim events that
## have no recording. Owns two music players and a round-robin SFX pool;
## all timing (fades, the mossberg pump ratchet, blip cooldowns) runs in
## _process(). Gunshots bypass effect(): the sim "fire" event is ignored
## there and game.gd calls gun_fire(weapon) instead, so a shot plays once.

const RATE := 22050
const POOL_SIZE := 6
const PUMP_DELAY := 0.5          # mossberg: shot → pump-action ratchet
const FADE_RATE := 4.0           # crossfade lerp speed; ~0.8 s to settle
const BLIP_COOLDOWN := 0.05      # min gap between same-name blips
const SFX_DB := -4.0
const DB_COMBAT := -8.0          # combat loop, in-game
const DB_CALM_INGAME := -12.0    # calm loop, corridors / cleared rooms
const DB_CALM_PAUSE := -16.0     # calm loop, paused
const DB_CALM_MENU := -14.0      # calm loop, ready / dead / done
const DB_SILENT := -60.0

const MUSIC_COMBAT_PATH := "res://assets/audio/music_combat.ogg"
const MUSIC_CALM_PATH := "res://assets/audio/music_calm.ogg"
const MUSIC_COMBAT_OFFICE := "res://assets/audio/office_action.wav"
const MUSIC_CALM_OFFICE := "res://assets/audio/office_calm.wav"

const GUN_PATHS := {
	"glock": "res://assets/audio/gun_glock.wav",
	"mossberg": "res://assets/audio/gun_mossberg.wav",
	"p90": "res://assets/audio/gun_p90.wav",
	"pump": "res://assets/audio/gun_pump.wav",
}

# Gun recordings sit lower than blips: they are the loudest layer, and the
# sum of music (-8 dB) + gun + a couple of blips must stay ≈ 0 dBFS.
const GUN_DB := {
	"glock": -7.0, "mossberg": -9.0, "p90": -7.0, "pump": -9.0,
}

# Per-phase target dB for (combat, calm). The loops run at 134 / 128 BPM so
# beats never stay locked — crossfade by volume only, never restart.
const PHASE_DB := {
	"play": Vector2(DB_COMBAT, DB_SILENT),
	"pause": Vector2(DB_SILENT, DB_CALM_PAUSE),
	"dead": Vector2(DB_SILENT, DB_CALM_MENU),
	"done": Vector2(DB_SILENT, DB_CALM_MENU),
	"ready": Vector2(DB_SILENT, DB_CALM_MENU),
}

# Procedural blips for sim sounds with no recording, built once in code as
# 16-bit mono chirps: [from_hz, to_hz, seconds, square, amplitude, decay].
# Subtle UI cues; amplitudes ≤ 0.4 keeps a stacked pool below 0 dBFS.
const BLIPS := {
	"start": [320.0, 640.0, 0.22, true, 0.32, 9.0],    # mission start, rising
	"clear": [520.0, 1040.0, 0.25, false, 0.38, 7.0],  # exit opened, chime
	"dash": [880.0, 260.0, 0.12, false, 0.34, 16.0],   # dash / strike whoosh
	"equip": [1500.0, 1100.0, 0.05, true, 0.22, 40.0], # weapon handling click
	"reload": [980.0, 640.0, 0.09, true, 0.28, 24.0],  # round chambered
	"empty": [240.0, 180.0, 0.06, true, 0.26, 30.0],   # dry-fire click
	"glass": [2400.0, 1500.0, 0.12, false, 0.28, 14.0],# glass shattering
	"breach": [170.0, 95.0, 0.15, false, 0.40, 12.0],  # door/fixture thud
	"hit": [300.0, 200.0, 0.08, false, 0.28, 20.0],    # impacts, frequent
	"fail": [440.0, 170.0, 0.25, false, 0.38, 8.0],    # player down, falling
	"pickup": [780.0, 1240.0, 0.10, false, 0.30, 14.0],# ammo picked up
	"token": [1040.0, 1560.0, 0.09, false, 0.30, 12.0],# token coin picked up
	"unlock": [660.0, 990.0, 0.16, true, 0.30, 12.0],  # card lock released
	"monitor": [900.0, 140.0, 0.22, false, 0.36, 10.0],# CRT pop / subagent spawn
	"card": [880.0, 1320.0, 0.14, false, 0.32, 9.0],   # keycard picked up
	"floor": [520.0, 780.0, 0.30, false, 0.30, 6.0],   # stairwell floor change
}

var enabled := false
var in_game := false
var _phase := "ready"
var _tension := "action"
var _combat: AudioStreamPlayer
var _calm: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _pool_index := 0
var _pumps: Array[float] = []      # countdowns to the next pump ratchet
var _cooldown: Dictionary = {}     # blip name → seconds left
var _blips: Dictionary = {}        # blip name → generated AudioStreamWAV
var _guns: Dictionary = {}         # weapon id → AudioStreamWAV (null if missing)
var _combat_gain := 0.0            # linear gains chasing PHASE_DB targets
var _calm_gain := 0.0
var _started := false


func _ready() -> void:
	_combat = _music_player(MUSIC_COMBAT_PATH, MUSIC_COMBAT_OFFICE)
	_calm = _music_player(MUSIC_CALM_PATH, MUSIC_CALM_OFFICE)
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.volume_db = SFX_DB
		add_child(player)
		_pool.append(player)
	# Preload recordings and blips: a lazy first use would hitch the
	# exact shot or impact it belongs to.
	for weapon in GUN_PATHS:
		_gun_stream(weapon)
	for blip in BLIPS:
		_blip_stream(blip)


func toggle(value: bool) -> void:
	if enabled == value:
		return
	enabled = value
	if enabled:
		_start_music()
	else:
		_stop_all()


## Music phase: "play" | "pause" | "dead" | "done" | "ready". While
## in_game == false the phase is forced to "ready" (menu levels). Gains
## chase the PHASE_DB targets in _process(), so set_phase() only stores.
func set_phase(phase: String) -> void:
	_phase = phase


## In-play tension from the sim: "action" drives the combat loop, "calm"
## (corridors, cleared rooms) fades in the quiet loop.
func set_tension(tension: String) -> void:
	_tension = tension


## Plays the recorded gunshot for a weapon id ("glock" | "mossberg" | "p90").
## The mossberg also schedules its pump-action ratchet ≈ 0.5 s later. Unknown
## ids (e.g. unarmed guards) are ignored silently.
func gun_fire(weapon: String) -> void:
	if not enabled:
		return
	var stream := _gun_stream(weapon)
	if stream != null:
		_play(stream, float(GUN_DB.get(weapon, SFX_DB)))
	if weapon == "mossberg":
		_pumps.append(PUMP_DELAY)


## Sim sound events (match.gd). "fire" is deliberately ignored — gunshots go
## through gun_fire() with the real recordings. Unknown names are ignored.
func effect(name: String) -> void:
	if not enabled or name == "fire":
		return
	if not BLIPS.has(name):
		return
	if float(_cooldown.get(name, 0.0)) > 0.0:
		return
	var stream := _blip_stream(name)
	if stream == null:
		return
	_cooldown[name] = BLIP_COOLDOWN
	_play(stream, SFX_DB)


func _process(delta: float) -> void:
	if not enabled or _combat == null:
		return
	# Music crossfade: exponential chase of the current phase targets. While
	# playing, the room tension picks the loop: combat in live offices, the
	# calm pad in corridors and cleared rooms.
	var phase := _phase if in_game else "ready"
	var targets: Vector2
	if phase == "play":
		targets = Vector2(DB_COMBAT, DB_SILENT) if _tension == "action" \
			else Vector2(DB_SILENT, DB_CALM_INGAME)
	else:
		targets = PHASE_DB.get(phase, PHASE_DB["ready"])
	var weight := 1.0 - exp(-delta * FADE_RATE)
	_combat_gain = lerpf(_combat_gain, db_to_linear(targets.x), weight)
	_calm_gain = lerpf(_calm_gain, db_to_linear(targets.y), weight)
	_combat.volume_db = linear_to_db(maxf(_combat_gain, 0.0001))
	_calm.volume_db = linear_to_db(maxf(_calm_gain, 0.0001))
	# Mossberg pump ratchet.
	for i in range(_pumps.size() - 1, -1, -1):
		_pumps[i] -= delta
		if _pumps[i] <= 0.0:
			_pumps.remove_at(i)
			var pump := _gun_stream("pump")
			if pump != null:
				_play(pump, float(GUN_DB["pump"]))
	# Blip cooldowns so shotgun impact bursts collapse into one blip.
	var expired: Array = []
	for key in _cooldown:
		_cooldown[key] = float(_cooldown[key]) - delta
		if float(_cooldown[key]) <= 0.0:
			expired.append(key)
	for key in expired:
		_cooldown.erase(key)


func _start_music() -> void:
	if _started or _combat == null:
		return
	_started = true
	# Both loops start together at zero gain and fade in to the phase level;
	# they keep playing forever afterwards, crossfaded by volume only.
	if _combat.stream != null:
		_combat.play()
	if _calm.stream != null:
		_calm.play()
	set_tension(_tension)


func _stop_all() -> void:
	_started = false
	_pumps.clear()
	_cooldown.clear()
	if _combat != null:
		_combat.stop()
		_combat.volume_db = DB_SILENT
	if _calm != null:
		_calm.stop()
		_calm.volume_db = DB_SILENT
	for player in _pool:
		player.stop()


## Prefers the synthesized office loops when present (tools/audio_gen), with
## their WAV loop points set in code; falls back to the club OGG loops.
func _music_player(fallback: String, office: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	add_child(player)
	var stream: AudioStream = null
	if ResourceLoader.exists(office):
		stream = load(office)
		if stream is AudioStreamWAV:
			var wav := stream as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = wav.data.size() / 2
	elif ResourceLoader.exists(fallback):
		stream = load(fallback)
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
	if stream == null:
		push_warning("sound.gd: missing music import: %s" % fallback)
		return player
	player.stream = stream
	return player


func _gun_stream(weapon: String) -> AudioStreamWAV:
	if _guns.has(weapon):
		return _guns[weapon]
	var stream: AudioStreamWAV = null
	var path: String = GUN_PATHS.get(weapon, "")
	if path != "":
		stream = load(path) as AudioStreamWAV
		if stream == null:
			push_warning("sound.gd: missing gun recording: %s" % path)
	_guns[weapon] = stream
	return stream


# Builds each blip once: a pitch-sweeping chirp with exponential decay and
# short de-click lead-in / tail, mixed down to 16-bit mono PCM.
func _blip_stream(name: String) -> AudioStreamWAV:
	if _blips.has(name):
		return _blips[name]
	var shape: Array = BLIPS[name]
	var seconds := float(shape[2])
	var count := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		phase += TAU * lerpf(float(shape[0]), float(shape[1]), t / seconds) / RATE
		var value := sin(phase)
		if shape[3]:
			value = signf(value)
		var attack := minf(1.0, t / 0.004)                # de-click lead-in
		var release := minf(1.0, (seconds - t) / 0.010)   # de-click tail
		var amp := float(shape[4]) * exp(-t * float(shape[5])) * attack * release
		data.encode_s16(i * 2, int(clampf(value * amp, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	_blips[name] = wav
	return wav


# Round-robin pool: a still-playing voice is simply stolen.
func _play(stream: AudioStream, db: float) -> void:
	if stream == null or _pool.is_empty():
		return
	var player := _pool[_pool_index]
	_pool_index = (_pool_index + 1) % _pool.size()
	player.stream = stream
	player.volume_db = db
	player.play()
