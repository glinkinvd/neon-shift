extends RefCounted

# The office campaign: four identical-template floors of one building stacked
# vertically (world Y = index * pitch). The stairwell shaft is shared space —
# the player walks it freely; the door from each floor's landing into the
# floor itself is what the cards unlock. Start: floor 3 (index 2), the hero's
# openspace desk.

const Floors := preload("res://data/office/floors.gd")

const PITCH := 3.2
const START_FLOOR := 2


## Builds the campaign data at runtime (const initializers in GDScript cannot
## call functions, so the floor dicts are assembled here once per session).
static func build() -> Dictionary:
	var floors: Array = []
	for index in 4:
		floors.append(Floors.floor_data(index))
	return {
		"name": "Neon Shift: Офис",
		"start_floor": START_FLOOR,
		"pitch": PITCH,
		"floors": floors,
	}
