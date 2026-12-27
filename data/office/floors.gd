extends RefCounted

# Office campaign floors — placeholder layouts ("Наклипано") until the real
# building plan arrives. The floor honors the access rules:
#   - every room opens ONLY into the corridor (no room-to-room doors);
#   - the stairwell shaft sits in the openspace's north-east corner and its
#     door opens straight into the hall, so the stairs are reachable from
#     the spawn; on other floors that door is card-locked.
# The photo of the real plan will only replace these arrays — the schema stays.
#
# Schema additions over data/test_level.gd:
#   rooms      [kind, x, y, w, h, name?]  kind: openspace | corridor | office |
#                                         meeting | toilet | kitchen | server | stair
#   partitions [x, y, w, h]               low plywood walls (rendered short)
#   doors      [x, y, w, h, lock?, art?]  lock: "" free, "floor" master card,
#                                         "server" server card, "stair" stair card
#   monitors   [x, y, w, h, role?]        subagent spawners (rect = desk
#                                         footprint, role "" = dead screen)
#   cards      [x, y, kind]               kind: "master" | "stair"
#   saves      [x, y]                     save-point markers (visual for now)
#   stairs     [x, y, w, h]               the shaft footprint on this floor


static func floor_data(index: int) -> Dictionary:
	var start_floor := index == 2
	var stair_lock := "" if start_floor else "stair"
	var floor_name := "Этаж %d" % (index + 1)
	if start_floor:
		floor_name = "Этаж 3 — Опенспейс"
	var level: Dictionary = {
		"name": floor_name,
		"brief": "Зачисти этаж: мониторы рожают субагентов, пока их не разбить.",
		"size": [1440, 820],
		"rooms": [
			["openspace", 20, 20, 560, 780],
			["openspace", 600, 260, 100, 540],
			["stair", 600, 20, 100, 220],
			["corridor", 720, 20, 140, 780],
			["office", 880, 20, 540, 140, "СВ-1"],
			["office", 880, 180, 540, 140, "СВ-2"],
			["meeting", 880, 340, 540, 110, "Переговорка"],
			["server", 880, 470, 540, 120, "Серверная"],
			["toilet", 880, 610, 540, 80],
			["kitchen", 880, 710, 540, 90],
		],
		"start": [140, 760] if start_floor else [-400, -400],
		"walls": [
			[0, 0, 1440, 20], [0, 800, 1440, 20], [0, 0, 20, 820], [1420, 0, 20, 820],
			# The shaft cell: west wall and the south band with the stair door.
			[580, 20, 20, 220],
			[600, 240, 30, 20], [690, 240, 10, 20],
			# Corridor west wall with the openspace opening (y480..560).
			[700, 20, 20, 460], [700, 560, 20, 240],
			# Corridor east wall: segments between the five room doors and
			# the meeting-room glass pane.
			[860, 20, 20, 30], [860, 130, 20, 80], [860, 290, 20, 70],
			[860, 450, 20, 50], [860, 570, 20, 40], [860, 660, 20, 50],
			[860, 760, 20, 40],
			# East wing room separators.
			[880, 160, 540, 20], [880, 320, 540, 20], [880, 450, 540, 20],
			[880, 590, 540, 20], [880, 690, 540, 20],
		],
		"partitions": [
			[50, 352, 300, 14], [370, 352, 180, 14],
		],
		"doors": [
			[630, 240, 60, 20, stair_lock, "stair"],
			[860, 50, 20, 80, "floor"],
			[860, 210, 20, 80, ""],
			[860, 360, 20, 60, "floor"],
			[860, 500, 20, 70, "server"],
			[860, 610, 20, 50, ""],
			[860, 710, 20, 50, ""],
		],
		"glass": [
			[860, 420, 20, 30],
		],
		"props": [
			# Openspace: two desk rows behind plywood partitions.
			["desk", 60, 280, 96, 48], ["desk", 220, 280, 96, 48],
			["desk", 380, 280, 96, 48],
			["desk", 60, 400, 96, 48], ["desk", 220, 400, 96, 48],
			["desk", 380, 400, 96, 48],
			["chair", 110, 328, 24, 24], ["chair", 270, 328, 24, 24],
			["chair", 430, 328, 24, 24],
			["chair", 110, 448, 24, 24], ["chair", 270, 448, 24, 24],
			["chair", 430, 448, 24, 24],
			["plant", 40, 40, 32, 32], ["plant", 540, 40, 32, 32],
			["plant", 40, 750, 32, 32], ["plant", 540, 750, 32, 32],
			# The strip south of the shaft.
			["locker", 610, 300, 44, 48], ["plant", 610, 380, 32, 32],
			# The hero's desk: the vibecoding monitor (dead screen, no spawner).
			["desk", 80, 640, 96, 48],
			["chair", 130, 700, 24, 24],
			# СВ-1
			["desk", 900, 60, 96, 48], ["desk", 1060, 60, 96, 48],
			["file_cabinet", 1300, 40, 40, 40], ["plant", 1390, 110, 32, 32],
			# СВ-2
			["desk", 900, 220, 96, 48], ["desk", 1060, 220, 96, 48],
			["copier", 1290, 260, 64, 44], ["plant", 1380, 290, 32, 32],
			# Переговорка
			["meeting_table", 1080, 380, 72, 44],
			["chair", 1050, 350, 24, 24], ["chair", 1150, 350, 24, 24],
			["chair", 1050, 430, 24, 24], ["chair", 1150, 430, 24, 24],
			["water_cooler", 1390, 350, 28, 28], ["plant", 890, 410, 32, 32],
			# Серверная
			["server_rack", 900, 490, 56, 48], ["server_rack", 1000, 490, 56, 48],
			["server_rack", 1100, 490, 56, 48],
			# Туалеты
			["wc_stall", 900, 620, 40, 52], ["wc_stall", 960, 620, 40, 52],
			# Кухня
			["kitchen_counter", 900, 750, 96, 40], ["kitchen_counter", 1010, 750, 96, 40],
			["fridge", 1300, 720, 48, 52],
			["meeting_table", 1180, 720, 72, 44],
			["water_cooler", 1390, 720, 28, 28], ["plant", 890, 720, 32, 32],
		],
		"monitors": [
			# A monitor's sim rect is its desk footprint: a shot into the
			# desk kills the screen on it. role "" = dead screen, no spawner.
			[80, 640, 96, 48, ""],           # hero desk
			[60, 280, 96, 48, "patrol"],
			[220, 400, 96, 48, "shooter"],
			[380, 280, 96, 48, "patrol"],
			[900, 60, 96, 48, "shooter"],    # СВ-1
			[1060, 220, 96, 48, "patrol"],   # СВ-2
			[1080, 380, 72, 44, "patrol"],   # переговорка
		],
		"lights": [
			[300, 500, "#e8f0f8"], [150, 200, "#cfd8e3"], [450, 200, "#cfd8e3"],
			[790, 400, "#dfe8f2"], [1150, 100, "#cfd8e3"], [1150, 250, "#cfd8e3"],
			[1150, 400, "#cfd8e3"], [1150, 530, "#ff9a9a"], [1150, 650, "#dfe8f2"],
			[1150, 750, "#ffe2b0"], [300, 700, "#e8f0f8"], [650, 500, "#dfe8f2"],
		],
		"guards": [
			[300, 520, "patrol", -1.2],
			[500, 320, "shooter", 2.6],
			[1250, 120, "shooter", 1.0],
			[1150, 560, "boss", 3.14],
		],
		"supplies": [
			[1300, 120], [920, 290], [1100, 730], [1360, 780],
		],
		"cards": [
			[1280, 735, "master"],
		],
		"saves": [
			[960, 720],
		],
		"stairs": [600, 20, 100, 220],
	}
	return level
