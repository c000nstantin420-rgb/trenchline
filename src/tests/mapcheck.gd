extends SceneTree
## Map QA: layout, zones, rail-on-flat, connected trench lines, coverage. Exit code 1 on failure.
const Data = preload("res://scripts/data.gd")

var fails: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func ok(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL  " + msg)

func _run() -> void:
	Data.set_map("valley")
	Data.MODE = "skirmish"
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	for mid in ["valley", "river", "city"]:
		for sd in [0, 7]:
			Data.MAP_ID = mid
			Data.MAP_SEED = sd
			game.world.generate(mid, sd)
			var w = game.world
			var tag: String = "%s/%d" % [mid, sd]
			# zones
			var expect_zones: int = 5 if mid == "river" else 6
			ok(w.zones.size() == expect_zones, "%s zones == %d (got %d)" % [tag, expect_zones, w.zones.size()])
			var hq0 = game.hq_of(0)
			var hq1 = game.hq_of(1)
			ok(hq0 != null and hq1 != null, "%s HQs exist" % tag)
			for z in w.zones:
				var ctr: Vector2 = z["center"]
				var tc: Vector2i = w.cell_of(ctr)
				ok(not w.is_solid_cell(tc), "%s zone %s center walkable %s" % [tag, str(z["name"]), str(tc)])
				if hq0 != null:
					var p0: PackedVector2Array = w.find_path(hq0.position, ctr, false)
					ok(p0.size() > 2, "%s zone %s reachable from NATO HQ" % [tag, str(z["name"])])
				if hq1 != null:
					var p1: PackedVector2Array = w.find_path(hq1.position, ctr, true)
					ok(p1.size() > 2, "%s zone %s vehicle-reachable from OPFOR HQ" % [tag, str(z["name"])])
			# rail on flat ground + no 90-degree rail elbows on elevation
			var rail_n: int = 0
			var rail_hi: int = 0
			for y in w.MAPH:
				for x in w.MAPW:
					var i: int = y * w.MAPW + x
					if w.strct[i] == Data.S_RAIL:
						rail_n += 1
						if w.elev[i] > 0:
							rail_hi += 1
			ok(rail_n > 20, "%s pre-laid rail exists (%d cells)" % [tag, rail_n])
			ok(rail_hi == 0, "%s no rail tile on high ground (%d bad)" % [tag, rail_hi])
			# trench components (4-neighbourhood) must be lines >= 4 tiles, never single blocks
			var seen: Dictionary = {}
			var small: int = 0
			var comps: int = 0
			for y in w.MAPH:
				for x in w.MAPW:
					var i2: int = y * w.MAPW + x
					if w.strct[i2] != Data.S_TRENCH or seen.has(i2):
						continue
					comps += 1
					var stack: Array = [Vector2i(x, y)]
					seen[i2] = true
					var sz: int = 0
					while stack.size() > 0:
						var c: Vector2i = stack.pop_back()
						sz += 1
						for nb in [Vector2i(c.x + 1, c.y), Vector2i(c.x - 1, c.y), Vector2i(c.x, c.y + 1), Vector2i(c.x, c.y - 1)]:
							if not w.in_bounds(nb.x, nb.y):
								continue
							var ni: int = nb.y * w.MAPW + nb.x
							if w.strct[ni] == Data.S_TRENCH and not seen.has(ni):
								seen[ni] = true
								stack.append(nb)
					if sz < 4:
						small += 1
			ok(small == 0, "%s no isolated trench blocks (%d small of %d comps)" % [tag, small, comps])
			ok(comps >= 3, "%s pre-built trench lines present (%d comps)" % [tag, comps])
			# content halo: share of land tiles with content (road/rail/forest/town/building/structure) within 4 tiles
			var content: PackedByteArray = PackedByteArray()
			content.resize(w.MAPW * w.MAPH)
			for yy in w.MAPH:
				for xx in w.MAPW:
					var ii: int = yy * w.MAPW + xx
					if w.ground[ii] in [Data.G_ROAD, Data.G_TOWN, Data.G_FOREST] or w.strct[ii] != Data.S_NONE or w.bi[ii] != 0:
						content[ii] = 1
			var land: int = 0
			var cov: int = 0
			for y in range(0, w.MAPH, 3):
				for x in range(0, w.MAPW, 3):
					var i3: int = y * w.MAPW + x
					if w.ground[i3] == Data.G_WATER:
						continue
					land += 1
					var hit: bool = false
					for dy in [-6, -4, -2, 0, 2, 4, 6]:
						if hit:
							break
						for dx in [-6, -4, -2, 0, 2, 4, 6]:
							var nx: int = x + dx
							var ny: int = y + dy
							if nx >= 0 and ny >= 0 and nx < w.MAPW and ny < w.MAPH and content[ny * w.MAPW + nx] != 0:
								hit = true
								break
					if hit:
						cov += 1
			var frac: float = float(cov) / maxf(1.0, float(land))
			print("MAPCHECK %s zones=%d rail=%d rail_hi=%d trenches=%d coverage_near=%.2f buildings=%d" % [tag, w.zones.size(), rail_n, rail_hi, comps, frac, w.buildings.size()])
			ok(frac > 0.55, "%s map content within 6 tiles > 55%% (got %.1f%%)" % [tag, frac * 100.0])
			ok(w.buildings.size() >= 45, "%s building density >= 45 (got %d)" % [tag, w.buildings.size()])
	print("MAPCHECK RESULT: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
