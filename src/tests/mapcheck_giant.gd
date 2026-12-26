extends SceneTree
## Giant map QA (512x384 default map): size, zones, towns, industry, airfields, checkpoints, terrain, rail, trenches, coverage.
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
	Data.set_map("giant")
	Data.MAP_ID = "giant"
	Data.MODE = "skirmish"
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	for sd in [0, 7]:
		Data.MAP_SEED = sd
		game.world.generate("giant", sd)
		var w = game.world
		var tag: String = "giant/%d" % sd
		ok(w.MAPW == 512 and w.MAPH == 384, "%s dimensions 512x384" % tag)
		ok(w.ground.size() == 512 * 384, "%s tile array size" % tag)
		# zones
		var key_n: int = 0
		for z in w.zones:
			if bool(z["key"]):
				key_n += 1
		ok(w.zones.size() >= 8, "%s at least 8 zones (got %d)" % [tag, w.zones.size()])
		ok(key_n >= 1, "%s has key zone(s) (%d)" % [tag, key_n])
		var hq0 = game.hq_of(0)
		var hq1 = game.hq_of(1)
		ok(hq0 != null and hq1 != null, "%s both HQs exist" % tag)
		for z in w.zones:
			var ctr: Vector2 = z["center"]
			var tc: Vector2i = w.cell_of(ctr)
			ok(not w.is_solid_cell(tc), "%s zone %s centre walkable" % [tag, str(z["name"])])
			if hq0 != null:
				var p0: PackedVector2Array = w.find_path(hq0.position, ctr, false)
				ok(p0.size() > 2, "%s zone %s reachable from NATO HQ (foot)" % [tag, str(z["name"])])
			if hq1 != null:
				var p1: PackedVector2Array = w.find_path(hq1.position, ctr, true)
				ok(p1.size() > 2, "%s zone %s vehicle-reachable from OPFOR HQ" % [tag, str(z["name"])])
		if hq0 != null and hq1 != null:
			var hp: PackedVector2Array = w.find_path(hq0.position, hq1.position)
			ok(hp.size() > 40, "%s HQ-to-HQ path exists" % tag)
		# buildings inventory
		var kinds: Dictionary = {}
		var on_water: int = 0
		for b in w.buildings:
			kinds[b.kind] = int(kinds.get(b.kind, 0)) + 1
			for yy in range(b.cy, b.cy + b.h):
				for xx in range(b.cx, b.cx + b.w):
					if w.in_bounds(xx, yy) and w.ground[yy * w.MAPW + xx] == Data.G_WATER:
						on_water += 1
		ok(on_water == 0, "%s no building on water (%d cells)" % [tag, on_water])
		ok(int(kinds.get("oil", 0)) >= 10, "%s oil derricks >= 10 (%d)" % [tag, int(kinds.get("oil", 0))])
		ok(int(kinds.get("refinery", 0)) >= 4, "%s refineries >= 4 (%d)" % [tag, int(kinds.get("refinery", 0))])
		ok(int(kinds.get("factory", 0)) >= 6, "%s ammo plants >= 6 (%d)" % [tag, int(kinds.get("factory", 0))])
		ok(int(kinds.get("airfield", 0)) >= 2, "%s airfields >= 2 (%d)" % [tag, int(kinds.get("airfield", 0))])
		ok(int(kinds.get("station", 0)) >= 6, "%s rail stations >= 6 (%d)" % [tag, int(kinds.get("station", 0))])
		ok(int(kinds.get("bunker", 0)) >= 10, "%s bunkers >= 10 (%d)" % [tag, int(kinds.get("bunker", 0))])
		ok(int(kinds.get("house", 0)) >= 100, "%s town houses >= 100 (%d)" % [tag, int(kinds.get("house", 0))])
		ok(w.buildings.size() >= 200, "%s total buildings >= 200 (%d)" % [tag, w.buildings.size()])
		# towns
		ok(w.towns.size() >= 3, "%s at least 3 towns" % tag)
		var big: bool = false
		for t in w.towns:
			ok(t["houses"].size() >= 30, "%s town %s houses >= 30 (%d)" % [tag, str(t["name"]), t["houses"].size()])
			if int(t["r"]) >= 20:
				big = true
		ok(big, "%s has a large town (radius >= 20 tiles)" % tag)
		# terrain: elevation + passes
		var elev_cells: int = 0
		var emax: int = 0
		var water_cells: int = 0
		for i in w.ground.size():
			if w.elev[i] > 0:
				elev_cells += 1
				emax = maxi(emax, int(w.elev[i]))
			if w.ground[i] == Data.G_WATER:
				water_cells += 1
		ok(emax == Data.ELEV_MAX, "%s reaches max elevation %d (got %d)" % [tag, Data.ELEV_MAX, emax])
		ok(elev_cells >= 4000, "%s high ground is substantial (%d cells)" % [tag, elev_cells])
		ok(water_cells >= 1500, "%s river exists (%d cells)" % [tag, water_cells])
		# checkpoints (frontline slots)
		ok(w.checkpoint_slots.size() == 24, "%s 24 checkpoint slots (%d)" % [tag, w.checkpoint_slots.size()])
		var bad_cp: int = 0
		for cp in w.checkpoint_slots:
			var p: Vector2 = cp
			var c: Vector2i = w.cell_of(p)
			if not w.in_bounds(c.x, c.y) or w.is_solid_cell(c):
				bad_cp += 1
		ok(bad_cp == 0, "%s checkpoint slots on free ground (%d bad)" % [tag, bad_cp])
		# rail on flat ground
		var rail_n: int = 0
		var rail_hi: int = 0
		for y in w.MAPH:
			for x in w.MAPW:
				var i: int = y * w.MAPW + x
				if w.strct[i] == Data.S_RAIL:
					rail_n += 1
					if w.elev[i] > 0:
						rail_hi += 1
		ok(rail_n > 50, "%s pre-laid rail exists (%d cells)" % [tag, rail_n])
		ok(rail_hi == 0, "%s no rail tile on high ground (%d bad)" % [tag, rail_hi])
		# trench components
		var seen: Dictionary = {}
		var small: int = 0
		var comps: int = 0
		var trench_cells: int = 0
		for y in w.MAPH:
			for x in w.MAPW:
				var i2: int = y * w.MAPW + x
				if w.strct[i2] == Data.S_TRENCH:
					trench_cells += 1
				if w.strct[i2] != Data.S_TRENCH or seen.has(i2):
					continue
				comps += 1
				var stack: Array = [Vector2i(x, y)]
				seen[i2] = true
				var sz: int = 0
				while stack.size() > 0:
					var c2: Vector2i = stack.pop_back()
					sz += 1
					for nb in [Vector2i(c2.x + 1, c2.y), Vector2i(c2.x - 1, c2.y), Vector2i(c2.x, c2.y + 1), Vector2i(c2.x, c2.y - 1)]:
						if not w.in_bounds(nb.x, nb.y):
							continue
						var ni: int = nb.y * w.MAPW + nb.x
						if w.strct[ni] == Data.S_TRENCH and not seen.has(ni):
							seen[ni] = true
							stack.append(nb)
				if sz < 4:
					small += 1
		ok(small == 0, "%s no isolated trench blocks (%d small of %d comps)" % [tag, small, comps])
		ok(comps >= 6, "%s trench lines present (%d comps, %d cells)" % [tag, comps, trench_cells])
		# content coverage
		var content: PackedByteArray = PackedByteArray()
		content.resize(w.MAPW * w.MAPH)
		for yy in w.MAPH:
			for xx in w.MAPW:
				var ii: int = yy * w.MAPW + xx
				if w.ground[ii] in [Data.G_ROAD, Data.G_TOWN, Data.G_FOREST] or w.strct[ii] != Data.S_NONE or w.bi[ii] != 0:
					content[ii] = 1
		var land: int = 0
		var cov: int = 0
		for y in range(0, w.MAPH, 5):
			for x in range(0, w.MAPW, 5):
				var i3: int = y * w.MAPW + x
				if w.ground[i3] == Data.G_WATER:
					continue
				land += 1
				var hit: bool = false
				for dy in [-8, -4, 0, 4, 8]:
					if hit:
						break
					for dx in [-8, -4, 0, 4, 8]:
						var nx: int = x + dx
						var ny: int = y + dy
						if nx >= 0 and ny >= 0 and nx < w.MAPW and ny < w.MAPH and content[ny * w.MAPW + nx] != 0:
							hit = true
							break
				if hit:
					cov += 1
		var frac: float = float(cov) / maxf(1.0, float(land))
		print("GIANTMAP %s zones=%d rail=%d trenches=%d/%d cov=%.2f elev=%d water=%d bld=%d kinds=%s" % [tag, w.zones.size(), rail_n, comps, trench_cells, frac, elev_cells, water_cells, w.buildings.size(), str(kinds)])
		ok(frac > 0.50, "%s map content within 8 tiles > 50%% (got %.1f%%)" % [tag, frac * 100.0])
	print("MAPCHECK_GIANT RESULT: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
