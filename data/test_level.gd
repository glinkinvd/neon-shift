extends RefCounted

# Test range "Ночной двор" — placeholder combat sandbox for the 3D port.
# Units are simulation pixels (the browser version coordinate space).
# Schema:
#   size     [w, h]                  world bounds
#   start    [x, y]                  player spawn
#   exit     [x, y]                  extraction pad (opens when all guards are down)
#   floor    [x, y, w, h, "#hex"]    visual floor slabs
#   walls    [x, y, w, h]            solid full-height boxes
#   doors    [x, y, w, h]            breakable fixtures, health 2
#   glass    [x, y, w, h]            breakable fixtures, health 1, transparent for vision
#   props    [kind, x, y, w, h, front?]  solid decorations (kind drives the 3D model)
#   lights   [x, y, "#hex"]          neon light points
#   guards   [x, y, role, angle]     role: patrol | shooter | breacher | gunner
#   supplies [x, y]                  ammo stashes

const LEVEL: Dictionary = {
	"name": "Полигон «Ночной двор»",
	"brief": "Обезвредь охрану полигона и доберись до выхода.",
	"size": [1440, 820],
	"start": [120, 700],
	"exit": [1330, 100],
	"floor": [
		[40, 40, 920, 220, "#262b36"],
		[40, 260, 480, 520, "#26321f"],
		[560, 260, 400, 320, "#2b3040"],
		[560, 580, 400, 200, "#282d38"],
		[960, 40, 440, 340, "#332448"],
	],
	"walls": [
		[0, 0, 1440, 20],
		[0, 800, 1440, 20],
		[0, 0, 20, 820],
		[1420, 0, 20, 820],
		[520, 300, 20, 180],
		[520, 600, 20, 180],
		[40, 260, 240, 20],
		[340, 260, 220, 20],
		[560, 260, 340, 20],
		[980, 380, 180, 20],
		[1260, 380, 160, 20],
		[1170, 40, 20, 120],
		[1170, 300, 20, 80],
		[960, 40, 20, 120],
		[960, 300, 20, 80],
	],
	"doors": [
		[1160, 380, 100, 20],
	],
	"glass": [
		[960, 160, 20, 140],
	],
	"props": [
		["fountain", 710, 390, 100, 100],
		["bench", 640, 320, 70, 22, "s"],
		["bench", 830, 320, 70, 22, "s"],
		["bench", 640, 520, 70, 22, "n"],
		["bench", 830, 520, 70, 22, "n"],
		["tree", 128, 368, 24, 24],
		["tree", 408, 668, 24, 24],
		["tree", 188, 108, 24, 24],
		["tree", 688, 88, 24, 24],
		["tree", 628, 678, 24, 24],
		["tree", 868, 638, 24, 24],
		["crate", 200, 600, 40, 40],
		["crate", 244, 600, 40, 40],
		["crate", 1000, 640, 44, 44],
		["crate", 1300, 120, 40, 40],
		["lamp", 300, 180, 14, 14],
		["lamp", 520, 90, 14, 14],
		["lamp", 840, 180, 14, 14],
		["lamp", 600, 540, 14, 14],
		["lamp", 130, 340, 14, 14],
		["lamp", 1060, 320, 14, 14],
		["sofa", 1240, 60, 80, 24, "s"],
		["table", 1040, 80, 50, 36],
		["booth", 700, 620, 80, 50],
	],
	"lights": [
		[220, 140, "#57c1f3"],
		[640, 150, "#f34e91"],
		[900, 120, "#bc67fa"],
		[130, 470, "#5de2e4"],
		[400, 700, "#f357a2"],
		[760, 300, "#ffd584"],
		[880, 600, "#655cfa"],
		[1080, 120, "#f77ab2"],
		[1300, 300, "#57c1f3"],
	],
	"guards": [
		[860, 150, "patrol", -1.2],
		[420, 180, "shooter", 2.6],
		[300, 500, "patrol", 0.5],
		[860, 470, "breacher", -1.9],
		[1080, 240, "shooter", -1.57],
		[1300, 200, "gunner", 3.14],
	],
	"supplies": [
		[80, 340],
		[1210, 330],
		[1060, 700],
	],
}
