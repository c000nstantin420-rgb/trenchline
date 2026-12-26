extends SceneTree
## MapDefs/Data runtime map dimensions contract (fast, no scene boot).
const Data = preload("res://scripts/data.gd")
const MapDefs = preload("res://scripts/mapdefs.gd")

var passed: int = 0
var failed: int = 0

func ok(c: bool, msg: String, detail: String = "") -> void:
	if c:
		passed += 1
	else:
		failed += 1
		print("FAIL  %s  [%s]" % [msg, detail])

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	ok(Data.MAPS.size() == 4 and str(Data.MAPS[0]) == "giant", "giant is the first/default map entry", str(Data.MAPS))
	ok(Data.MAP_NAMES.size() == Data.MAPS.size(), "MAP_NAMES aligns with MAPS")
	ok(MapDefs.MAPS.has("giant") and MapDefs.MAPS.has("valley") and MapDefs.MAPS.has("river") and MapDefs.MAPS.has("city"), "mapdefs cover all maps")
	var g: Dictionary = MapDefs.MAPS["giant"]
	ok(int(g["w"]) == 512 and int(g["h"]) == 384, "giant is 512x384", str(g))
	ok(int(g["checkpoints"]) == 24, "giant defines 24 checkpoint slots", str(g.get("checkpoints", -1)))
	var gc: Dictionary = g["counts"]
	ok(int(gc["oil"]) >= 10 and int(gc["refinery"]) >= 4 and int(gc["airfield"]) >= 2 and int(gc["factory"]) >= 6, "giant counts cover oil/refinery/airfield/factory", str(gc))
	Data.set_map("giant")
	ok(Data.MAPW == 512 and Data.MAPH == 384 and is_equal_approx(Data.MAP_PX, 16384.0), "Data.set_map giant sets runtime dims", "%d %d %.0f" % [Data.MAPW, Data.MAPH, Data.MAP_PX])
	ok(Data.map_center() == Vector2(8192.0, 6144.0), "map_center on giant", str(Data.map_center()))
	ok(Data.map_px() == Vector2(16384.0, 12288.0), "map_px rectangular on giant", str(Data.map_px()))
	Data.set_map("valley")
	ok(Data.MAPW == 256 and Data.MAPH == 256 and is_equal_approx(Data.MAP_PX, 8192.0), "Data.set_map valley restores classic dims", "%d %d" % [Data.MAPW, Data.MAPH])
	Data.set_map("bogus_not_a_map")
	ok(Data.MAP_ID == "valley" and Data.MAPW == 256, "unknown map id falls back to valley", "%s %d" % [Data.MAP_ID, Data.MAPW])
	for bk in ["refinery", "airfield"]:
		ok(Data.BUILDINGS.has(bk), "building %s exists" % bk)
		if Data.BUILDINGS.has(bk):
			var bd: Dictionary = Data.BUILDINGS[bk]
			ok(bd.has("w") and bd.has("h") and bd.has("hp") and bd.has("income") and bd.has("cost") and bd.has("capture"), "building %s has required keys" % bk)
	Data.set_map("giant")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
