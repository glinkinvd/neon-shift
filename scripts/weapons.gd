extends RefCounted

# Weapon constants ported 1:1 from the browser version (weapons.js).
# All timing/speed values are simulation units: seconds and pixels.

const IDS: Array[String] = ["glock", "mossberg", "p90"]

const NAMES: Dictionary = {
	"glock": "Glock 19X",
	"mossberg": "Mossberg 500A",
	"p90": "FN P90",
}

const SPECS: Dictionary = {
	"glock": {
		"capacity": 12, "loaded": 10, "reserve": 12, "crate": 6,
		"interval": 0.22, "reload": 0.72, "speed": 805.0, "life": 0.86,
		"offsets": [0.0], "spread": 0.0, "automatic": false,
		"color": Color("ffd584"), "flash": 21.0, "shake": 3.2, "muzzle": 12.0,
	},
	"mossberg": {
		"capacity": 5, "loaded": 4, "reserve": 6, "crate": 3,
		"interval": 0.68, "reload": 1.09, "speed": 875.0, "life": 0.32,
		"offsets": [-0.19, -0.125, -0.06, 0.0, 0.06, 0.125, 0.19], "spread": 0.0, "automatic": false,
		"color": Color("ff9769"), "flash": 38.0, "shake": 8.5, "muzzle": 25.0,
	},
	"p90": {
		"capacity": 22, "loaded": 16, "reserve": 20, "crate": 10,
		"interval": 0.09, "reload": 0.88, "speed": 850.0, "life": 0.70,
		"offsets": [0.0], "spread": 0.052, "automatic": true,
		"color": Color("9ceafa"), "flash": 17.0, "shake": 1.9, "muzzle": 18.0,
	},
}


static func spec(id: String) -> Dictionary:
	return SPECS[id]
