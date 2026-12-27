extends RefCounted

# Office campaign floors — placeholder layouts ("Наклипано") until the real
# building plan arrives. One identical template per floor: an openspace with
# plywood partitions on the west side, a corridor spine, offices / a meeting
# room / toilets / a kitchen / a server room on the east, and the square
# stairwell shaft in the north-east corner. The photo of the real plan will
# only replace these arrays — the schema stays.
#
# Schema additions over data/test_level.gd:
#   rooms      [kind, x, y, w, h, name?]  kind: openspace | corridor | office |
#                                         meeting | toilet | kitchen | server | stair
#   partitions [x, y, w, h]               low plywood walls (rendered short)
#   doors      [x, y, w, h, lock?]        lock: "" free, "floor" master card,
#                                         "server" server card, "stair" stair card
#   monitors   [x, y, w, h, role?]        subagent spawners (role "" = dead screen)
#   cards      [x, y, kind]               kind: "master" | "stair"
#   saves      [x, y]                     save-point markers (visual for now)
#   stairs     [x, y, w, h]               the shaft footprint on this floor

const SIZE := [1440, 820]


static func floor_data(index: int) -> Dictionary:
	var start_floor := index == 2
	var stair_lock := "" if start_floor else "stair"
	var floor_name := "Этаж %d" % (index + 1)
	if start_floor:
		floor_name = "Этаж 3 — Опенспейс"
	var level: Dictionary = {
		"name": floor_name,
		"brief": "Зачисти этаж: мониторы рожают субагентов, пока их не разбить.",
		"size": SIZE,
		"rooms": [
			["openspace", 20, 320, 680, 480],
			["office", 20, 20, 330, 280, "СЗ-1"],
			["office", 370, 20, 330, 280, "СЗ-2"],
			["corridor", 720, 20, 140, 780],
			["meeting", 880, 20, 280, 280, "Переговорка"],
			["office", 1180, 20, 120, 280, "СВ"],
			["stair", 1320, 20, 100, 280],
			["server", 880, 320, 320, 200, "Серверная"],
			["toilet", 1220, 320, 200, 120],
			["office", 880, 540, 320, 260, "ЮВ"],
			["kitchen", 1220, 460, 200, 340],
		],
		"start": [140, 760] if start_floor else [-400, -400],
		"walls": [
			[0, 0, 1440, 20], [0, 800, 1440, 20], [0, 0, 20, 820], [1420, 0, 20, 820],
			[350, 20, 20, 100], [350, 220, 20, 80],
			[700, 20, 20, 300],
			[20, 300, 100, 20], [220, 300, 480, 20], [860, 300, 560, 20],
			[700, 320, 20, 320], [700, 740, 20, 60],
			[860, 20, 20, 80], [860, 320, 20, 60], [860, 480, 20, 40],
			[860, 540, 20, 100], [860, 740, 20, 60],
			[1160, 20, 20, 280],
			[1300, 20, 20, 160], [1300, 280, 20, 20],
			[860, 520, 340, 20],
			[1200, 320, 20, 120], [1200, 440, 20, 100],
			[1220, 440, 40, 20], [1360, 440, 60, 20],
			[1200, 540, 20, 100], [1200, 740, 20, 60],
		],
		"partitions": [
			[50, 492, 300, 14], [410, 492, 290, 14],
			[50, 622, 300, 14], [410, 622, 290, 14],
		],
		"doors": [
			[350, 120, 20, 100, ""],
			[120, 300, 100, 20, "floor"],
			[860, 100, 20, 100, "floor"],
			[860, 380, 20, 100, "server"],
			[860, 640, 20, 100, ""],
			[1300, 180, 20, 100, stair_lock, "stair"],
			[1260, 440, 100, 20, ""],
			[1200, 640, 20, 100, ""],
		],
		"glass": [
			[860, 200, 20, 100],
		],
		"props": [
			# Openspace: two desk rows behind plywood partitions.
			["desk", 60, 420, 96, 48], ["desk", 220, 420, 96, 48],
			["desk", 420, 420, 96, 48], ["desk", 560, 420, 96, 48],
			["desk", 60, 540, 96, 48], ["desk", 220, 540, 96, 48],
			["desk", 420, 540, 96, 48], ["desk", 560, 540, 96, 48],
			["chair", 110, 480, 24, 24], ["chair", 270, 480, 24, 24],
			["chair", 470, 480, 24, 24], ["chair", 610, 480, 24, 24],
			["chair", 110, 600, 24, 24], ["chair", 270, 600, 24, 24],
			["chair", 470, 600, 24, 24], ["chair", 610, 600, 24, 24],
			["plant", 40, 340, 32, 32], ["plant", 640, 340, 32, 32],
			["plant", 40, 750, 32, 32], ["plant", 640, 750, 32, 32],
			# The hero's desk: the vibecoding monitor (dead screen, no spawner).
			["desk", 80, 660, 96, 48],
			["chair", 130, 720, 24, 24],
			# СЗ-1
			["desk", 60, 60, 96, 48], ["file_cabinet", 280, 60, 40, 40],
			["copier", 40, 200, 64, 44], ["plant", 300, 240, 32, 32],
			# СЗ-2
			["desk", 420, 60, 96, 48], ["desk", 560, 180, 96, 48],
			["locker", 640, 40, 44, 48], ["plant", 390, 240, 32, 32],
			# Переговорка
			["meeting_table", 960, 110, 72, 44],
			["chair", 940, 80, 24, 24], ["chair", 1050, 80, 24, 24],
			["chair", 940, 180, 24, 24], ["chair", 1050, 180, 24, 24],
			["water_cooler", 1130, 40, 28, 28], ["plant", 890, 250, 32, 32],
			# СВ
			["desk", 1200, 60, 96, 48], ["shelf", 1185, 220, 60, 34],
			["plant", 1260, 240, 32, 32],
			# Серверная
			["server_rack", 900, 340, 56, 48], ["server_rack", 990, 340, 56, 48],
			["server_rack", 1080, 340, 56, 48],
			# Туалеты
			["wc_stall", 1240, 330, 40, 52], ["wc_stall", 1310, 330, 40, 52],
			# ЮВ
			["desk", 920, 580, 96, 48], ["desk", 1080, 700, 96, 48],
			["copier", 890, 750, 64, 44], ["file_cabinet", 1150, 560, 40, 40],
			["plant", 900, 560, 32, 32], ["plant", 1160, 750, 32, 32],
			# Кухня
			["kitchen_counter", 1230, 750, 96, 40], ["kitchen_counter", 1330, 750, 96, 40],
			["fridge", 1370, 600, 48, 52],
			["meeting_table", 1290, 560, 72, 44],
			["chair", 1270, 530, 24, 24], ["chair", 1340, 620, 24, 24],
			["water_cooler", 1390, 470, 28, 28], ["plant", 1230, 470, 32, 32],
		],
		"monitors": [
			# A monitor's sim rect is its desk footprint: a shot into the
			# desk kills the screen on it (the case renders centered on the
			# desk top). role "" = dead screen, no spawner.
			[80, 660, 96, 48, ""],           # hero desk
			[60, 420, 96, 48, "patrol"],
			[220, 540, 96, 48, "shooter"],
			[420, 420, 96, 48, "patrol"],
			[560, 540, 96, 48, "patrol"],
			[60, 60, 96, 48, "shooter"],     # СЗ-1
			[420, 60, 96, 48, "patrol"],     # СЗ-2
			[960, 110, 72, 44, "patrol"],    # переговорка
			[1200, 60, 96, 48, "shooter"],   # СВ
			[920, 580, 96, 48, "shooter"],   # ЮВ
		],
		"lights": [
			[200, 150, "#cfd8e3"], [500, 150, "#cfd8e3"],
			[360, 500, "#e8f0f8"], [560, 620, "#e8f0f8"],
			[790, 400, "#dfe8f2"], [1020, 180, "#cfd8e3"],
			[1240, 160, "#cfd8e3"], [1040, 420, "#ff9a9a"],
			[1320, 380, "#dfe8f2"], [1320, 620, "#ffe2b0"],
			[1040, 680, "#e8f0f8"], [360, 700, "#e8f0f8"],
		],
		"guards": [
			[300, 520, "patrol", -1.2],
			[520, 650, "shooter", 2.6],
			[180, 150, "shooter", 1.0],
			[500, 150, "patrol", 0.5],
			[1000, 660, "patrol", 1.57],
			[1040, 430, "boss", 3.14],
		],
		"supplies": [
			[90, 110], [1350, 700], [1360, 690], [920, 730],
		],
		"cards": [
			[1350, 700, "master"],
		],
		"saves": [
			[1250, 500],
		],
		"stairs": [1320, 20, 100, 280],
	}
	return level
