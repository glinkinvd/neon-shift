extends RefCounted

## Multi-floor campaign simulation: one Match per floor, only the active
## floor advances — guards on other floors are frozen, and bullets, vision
## and sound never cross floors (each Match is a full simulation boundary).
## The stairwell shaft is shared space with identical geometry on every
## floor: the player's height follows the projection of their position onto
## the square-spiral ring, and crossing the ring seam switches the active
## floor. Every landing doorway is open — the shaft is always walkable;
## the colored cards gate the rooms.
##
## Exposes the Match interface as a facade so game.gd, actors and effects
## keep working unchanged.

const MatchLib := preload("res://scripts/sim/match.gd")

const Mode := MatchLib.Mode
const Action := MatchLib.Action

const RING_INSET := 24.0
const SEAM_EPSILON := 0.5

var data: Dictionary
var floors: Array = []
var active := 0
var pitch := 3.2

## Cards taken so far, by color: the global campaign state the HUD reads
## (a card picked on any floor stays taken).
var cards := {}

var wallet := 0

var _events: Array = []
var _ring_rect := Rect2()
var _shaft := Rect2()
var _perimeter := 1.0
var _entry := 0.0
var _prev_param := 0.0
var _param_ready := false
var _prev_pos := Vector2.ZERO
var _player_param := 0.0


func _init(campaign: Dictionary) -> void:
	data = campaign
	pitch = float(campaign.get("pitch", 3.2))
	active = int(campaign.get("start_floor", 0))
	for level in campaign.floors:
		floors.append(MatchLib.new(level))
	_init_ring()


func _m() -> MatchLib:
	return floors[active]


# --- Stair geometry ---------------------------------------------------------

## The square-spiral ring: the shaft rect shrunk by the walk margin.
func _init_ring() -> void:
	var level: Dictionary = data.floors[active]
	var shaft: Array = level.get("stairs", [0, 0, 100, 100])
	_shaft = Rect2(float(shaft[0]), float(shaft[1]), float(shaft[2]), float(shaft[3]))
	_ring_rect = Rect2(float(shaft[0]) + RING_INSET, float(shaft[1]) + RING_INSET,
		float(shaft[2]) - RING_INSET * 2.0, float(shaft[3]) - RING_INSET * 2.0)
	_perimeter = 2.0 * (_ring_rect.size.x + _ring_rect.size.y)
	_entry = _entry_arc()
	_player_param = 0.0


## Arc length of the seam — the ring point nearest the stair door.
func _entry_arc() -> float:
	var level: Dictionary = data.floors[active]
	var shaft := Rect2(float(level.stairs[0]), float(level.stairs[1]),
		float(level.stairs[2]), float(level.stairs[3]))
	for door in level.doors:
		var rect := Rect2(float(door[0]), float(door[1]), float(door[2]), float(door[3]))
		if rect.grow(2.0).intersects(shaft):
			return _ring_arc(rect.get_center())
	return 0.0


func _project_perimeter(ring: Rect2, position: Vector2) -> Vector2:
	var c := position.clamp(ring.position, ring.end)
	var left := c.x - ring.position.x
	var right := ring.end.x - c.x
	var top := c.y - ring.position.y
	var bottom := ring.end.y - c.y
	var m := minf(minf(left, right), minf(top, bottom))
	if m == top:
		return Vector2(c.x, ring.position.y)
	if m == bottom:
		return Vector2(c.x, ring.end.y)
	if m == left:
		return Vector2(ring.position.x, c.y)
	return Vector2(ring.end.x, c.y)


## Arc length along the perimeter from the top-left corner, walking
## top → right → bottom → left. Corner-continuous by construction.
func _ring_arc(position: Vector2) -> float:
	var p := _project_perimeter(_ring_rect, position)
	if p.y <= _ring_rect.position.y + 0.5:
		return p.x - _ring_rect.position.x
	if p.x >= _ring_rect.end.x - 0.5:
		return _ring_rect.size.x + (p.y - _ring_rect.position.y)
	if p.y >= _ring_rect.end.y - 0.5:
		return _ring_rect.size.x + _ring_rect.size.y + (_ring_rect.end.x - p.x)
	return _ring_rect.size.x + _ring_rect.size.y + _ring_rect.size.x + (_ring_rect.end.y - p.y)


func _param_for(position: Vector2) -> float:
	return fposmod(_ring_arc(position) - _entry, _perimeter) / _perimeter


# --- Stair traversal --------------------------------------------------------

func _update_stairs() -> void:
	# Height tracking lives ONLY inside the stairwell shaft: projecting an
	# arbitrary floor position onto the ring made the player (and the
	# camera) float above the floor slab — and the next floor's slab
	# rendered right over them, hiding the character completely.
	if not _shaft.has_point(_m().player.position):
		_player_param = 0.0
		_param_ready = false
		return
	var param := _param_for(_m().player.position)
	if not _param_ready:
		_prev_param = param
		_param_ready = true
		_player_param = param
		return
	var delta_param := param - _prev_param
	_prev_param = param
	_player_param = param
	if absf(delta_param) < SEAM_EPSILON:
		return
	# The ring parameter wrapped: the seam was crossed on the ring.
	var going_up := delta_param < 0.0
	var next_floor := active + (1 if going_up else -1)
	if next_floor < 0 or next_floor >= floors.size():
		# No floor beyond the seam (top of the building / ground): undo the
		# move that crossed it — the player keeps sliding along the wall.
		_m().player.position = _prev_pos
		_prev_param = _param_for(_prev_pos)
		_player_param = _prev_param
		return
	_switch_floor(next_floor)


func _switch_floor(next_floor: int) -> void:
	var to: MatchLib = floors[next_floor]
	to.adopt_player(_m().player, _m().player.position)
	if to.mode == Mode.READY:
		to.submit_action(Action.START)
		to.drain_events()
	active = next_floor
	_events.append({"type": "floor_changed", "floor": active + 1, "name": to.level_name})


## World-space height of the player in units: floor base + ring progress.
func player_world_z() -> float:
	return (active + _player_param) * pitch


# --- Match facade -----------------------------------------------------------

var mode: int:
	get: return _m().mode
	set(value): _m().mode = value

var hit_stop: float:
	get: return _m().hit_stop
	set(value): _m().hit_stop = value

var score: int:
	get: return _m().score

var clock: float:
	get: return _m().clock

var cleared: bool:
	get: return _m().cleared

var remaining: int:
	get: return _m().remaining

var total: int:
	get: return _m().total

var player: Dictionary:
	get: return _m().player

var guards: Array[Dictionary]:
	get: return _m().guards

var shots: Array[Dictionary]:
	get: return _m().shots

var pickups: Array:
	get: return _m().pickups

var geometry: RefCounted:
	get: return _m().geometry

var level_name: String:
	get: return _m().level_name

var level: Dictionary:
	get: return data.floors[active]

var floor_y: float:
	get: return active * pitch

var floor_number: int:
	get: return active + 1

var room_name: String:
	get: return _m().room_name_at(_m().player.position)


func set_local_input(direction: Vector2, aim: float, fire_held: bool) -> void:
	_m().set_local_input(direction, aim, fire_held)


func submit_action(action: int, aim := 0.0) -> void:
	# Death or ЗАНОВО restarts the whole campaign: for now a fall resets
	# every floor (checkpoint design comes later).
	if action == Action.RESTART or (action == Action.START and _m().mode == Mode.DEAD):
		_rebuild()
		return
	_m().submit_action(action, aim)


func _rebuild() -> void:
	active = int(data.get("start_floor", 0))
	cards.clear()
	wallet = 0
	floors.clear()
	for level in data.floors:
		floors.append(MatchLib.new(level))
	_events.append({"type": "campaign_reset", "floor": active + 1, "name": _m().level_name})
	_init_ring()
	_param_ready = false
	_m().submit_action(Action.START)
	_m().drain_events()


func advance(delta: float) -> void:
	_prev_pos = _m().player.position
	_m().advance(delta)
	_collect_events()
	if _m().mode == Mode.PLAY:
		_update_stairs()


func tension() -> String:
	return _m().tension()


## Drains the active floor's events. A card unlocks its color on EVERY
## floor: colors are unique per floor, and the black card is picked up on
## floor 3 while its locks live on floor 4.
func _collect_events() -> void:
	for event in _m().drain_events():
		if event.type == "token":
			# The wallet lives here: it survives floor switches and dies
			# only with the full campaign restart.
			wallet += int(event.get("value", 0))
		if event.type == "card":
			var kind := String(event.get("kind", ""))
			cards[kind] = true
			for floor_match in floors:
				floor_match.geometry.unlock(kind)
		_events.append(event)


func drain_events() -> Array:
	var drained := _events
	_events = []
	return drained
