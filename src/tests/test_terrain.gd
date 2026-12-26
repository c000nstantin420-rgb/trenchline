extends SceneTree
## Wave 2: terrain module — dense forest, fire spread/burn-through, craters, building states,
## light-forest concealment, climate cold fuel, explosion hooks, gas plumbing.

const Data = preload("res://scripts/data.gd")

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


func _sum_soldiers(sq) -> float:
	var s: float = 0.0
	for sd in sq.soldiers:
		if sd.alive:
			s += sd.hp
	return s


func _run() -> void:
	Data.set_map("giant")
	Data.MAP_ID = "giant"
	Data.MAP_SEED = 0
	Data.MODE = "skirmish"
	Data.AI_LEVEL = 0
	Data.CAP_SET = 60
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.manual_sim = true
	game.ai_enabled = false
	game.ai.enabled = false
	game.state = "menu"
	game.start_game()
	await process_frame
	var w = game.world
	var tr = game.terrain
	ok(tr != null and game.mods.has("terrain"), "terrain module registered")
	ok(w.burn.size() == w.N and w.crater.size() == w.N, "burn/crater layers allocated", "%d/%d" % [w.burn.size(), w.crater.size()])

	# scan representative cells
	var dense_cells: Array = []
	var forest_cells: Array = []
	var grass_east: Array = []
	var grass_cold: Array = []
	var grass_mid: Array = []
	for y in range(16, int(Data.MAPH) - 16):
		for x in range(16, int(Data.MAPW) - 16):
			var i: int = y * int(Data.MAPW) + x
			if w.bi[i] != 0 or w.strct[i] != 0 or w.elev[i] != 0:
				continue
			var g: int = int(w.ground[i])
			if g == Data.G_FOREST_DENSE and dense_cells.size() < 300:
				dense_cells.append(Vector2i(x, y))
			elif g == Data.G_FOREST and forest_cells.size() < 600:
				forest_cells.append(Vector2i(x, y))
			elif g == Data.G_GRASS:
				if x > 250 and grass_east.size() < 300:
					grass_east.append(Vector2i(x, y))
				if y < int(Data.MAPH * 0.26) and x < int(Data.MAPW * 0.5) and grass_cold.size() < 100:
					grass_cold.append(Vector2i(x, y))
				if y > int(Data.MAPH * 0.42) and y < int(Data.MAPH * 0.62) and grass_mid.size() < 100:
					grass_mid.append(Vector2i(x, y))
	ok(dense_cells.size() >= 20, "giant generates dense forest patches", str(dense_cells.size()))
	ok(forest_cells.size() >= 100, "giant generates light forest", str(forest_cells.size()))
	ok(grass_east.size() >= 10 and grass_cold.size() >= 5 and grass_mid.size() >= 5, "scan found test grass cells", "%d/%d/%d" % [grass_east.size(), grass_cold.size(), grass_mid.size()])

	# ---- dense forest blocks vehicles, not infantry
	var dc: Vector2i = dense_cells[0]
	var dci: int = dc.y * int(Data.MAPW) + dc.x
	ok(w.cell_blocks(dc, true), "dense forest blocks vehicles (cell_blocks)")
	ok(not w.cell_blocks(dc, false), "dense forest is walkable for infantry")
	ok(w.astar_veh.is_point_solid(dc), "astar_veh treats dense forest as solid")
	ok(is_equal_approx(float(Data.G_COVER[Data.G_FOREST_DENSE]), 0.58), "dense forest has heavy infantry cover")

	# ---- ignite dense -> burns -> passable mud
	ok(tr.ignite(w.tile_center(dc), 0.0) >= 1, "ignite dense forest cell")
	ok(w.burn[dci] == 1, "burn layer marks cell burning")
	ok(tr.fire_t.has(dci), "fire timer tracked")
	tr.tick(43.0)
	ok(w.burn[dci] == 2, "dense cell burned out after its burn time", "burn=%d" % int(w.burn[dci]))
	ok(int(w.ground[dci]) == Data.G_MUD, "burned dense forest turns to mud", str(int(w.ground[dci])))
	ok(not w.cell_blocks(dc, true), "burned dense forest is now passable for vehicles")
	ok(not w.astar_veh.is_point_solid(dc), "astar_veh clears burned dense cell")
	ok(tr.cleared_vege.has(dc), "burned cell queued for tree clearing")

	# ---- spread + unit fire damage
	tr.fire_t.clear()
	tr._spread_acc = 0.0
	tr._dmg_acc = 0.0
	# pick a forest cell far from the burned test cell
	var fc: Vector2i = forest_cells[0]
	for c in forest_cells:
		if c.distance_to(dc) > 40.0:
			fc = c
			break
	var fci: int = fc.y * int(Data.MAPW) + fc.x
	ok(tr.ignite(w.tile_center(fc), 0.0) >= 1, "ignite light forest cell")
	var tank = game.spawn_unit("tank", 0, w.tile_center(fc))
	tank.position = w.tile_center(fc)
	tank.hp = 1000.0
	var hp0: float = tank.hp
	tr.tick(0.5)
	ok(tank.hp < hp0, "burning cell damages vehicles standing in it", "%.2f -> %.2f" % [hp0, tank.hp])
	# spread
	tr.fire_t.clear()
	tr._spread_acc = 0.0
	var fs: Vector2i = forest_cells[5]
	for c in forest_cells:
		if c.distance_to(fc) > 30.0 and c.distance_to(dc) > 30.0:
			fs = c
			break
	ok(tr.ignite(w.tile_center(fs), 0.0) >= 1, "ignite for spread test")
	var spread_ok: bool = false
	for i in 80:
		tr._spread_tick()
		if tr.fire_t.size() > 1:
			spread_ok = true
			break
	ok(spread_ok, "fire spreads to neighbouring flammable cells", str(tr.fire_t.size()))
	tr.fire_t.clear()
	tr._spread_acc = 0.0
	tr._dmg_acc = 0.0

	# ---- crater: mud, elev-1, trench destroyed, layers updated
	var cc: Vector2i = grass_east[0]
	var cci: int = cc.y * int(Data.MAPW) + cc.x
	ok(w.set_trench(cc.x, cc.y), "trench set before crater test")
	w.elev[cci] = 2
	var ncr: int = tr.apply_crater(w.tile_center(cc), 20.0)
	ok(ncr >= 1, "apply_crater affects cells", str(ncr))
	ok(int(w.strct[cci]) == Data.S_NONE, "crater destroys trench")
	ok(int(w.ground[cci]) == Data.G_MUD, "crater ground turns to mud")
	ok(int(w.elev[cci]) == 1, "crater lowers elevation by one level", str(int(w.elev[cci])))
	ok(int(w.crater[cci]) > 0 and tr.crater_marks.has(cci), "crater layers marked")

	# ---- explosion hook: big blast torches/craters terrain
	var ec: Vector2i = forest_cells[forest_cells.size() - 1]
	for c in forest_cells:
		if c.x > 260 and c.y > 120 and c.y < 300:
			ec = c
			break
	var eci: int = ec.y * int(Data.MAPW) + ec.x
	tr.fire_t.clear()
	tr.dyn_cells.clear()
	tr.crater_marks.clear()
	tr.dyn_ver += 1
	game.explode(w.tile_center(ec), 60.0, 40.0, 20.0, 0, null)
	ok(w.crater[eci] > 0 or tr.fire_t.has(eci) or tr.dyn_cells.has(eci), "explode() ignites or craters forest terrain", "crater=%d fires=%d" % [int(w.crater[eci]), tr.fire_t.size()])
	tr.fire_t.clear()
	tr._spread_acc = 0.0
	tr._dmg_acc = 0.0

	# ---- building states + income reduction (refinery)
	var ref = null
	for b in w.buildings:
		if b.alive and b.kind == "refinery":
			ref = b
			break
	ok(ref != null, "refinery exists on giant")
	if ref != null:
		ref.team = 0
		var tm: int = 0
		game.pools[tm]["cash"] = 100.0
		game._supply_tick(1.0)
		var g_intact: float = float(game.pools[tm]["cash"]) - 100.0
		ok(ref.state == "intact", "refinery starts intact")
		ref.take_damage(ref.max_hp * 0.45, game)
		ok(ref.state == "damaged", "refinery enters damaged state under 60% hp", ref.state)
		game.pools[tm]["cash"] = 100.0
		game._supply_tick(1.0)
		var g_dmg: float = float(game.pools[tm]["cash"]) - 100.0
		ok(absf((g_intact - g_dmg) - 0.16) < 0.03, "damaged refinery earns 40% less cash", "%.3f vs %.3f" % [g_intact, g_dmg])
		ref.take_damage(ref.max_hp * 2.0, game)
		ok(ref.state == "ruined" and not ref.alive, "destroyed refinery is ruined", ref.state)
		game.pools[tm]["cash"] = 100.0
		game._supply_tick(1.0)
		var g_dead: float = float(game.pools[tm]["cash"]) - 100.0
		ok(absf((g_dmg - g_dead) - 0.24) < 0.03, "ruined refinery earns nothing", "%.3f vs %.3f" % [g_dmg, g_dead])
		ok(not w.buildings.has(ref), "ruined refinery removed from world")

	# ---- light forest: vehicle visibility distance halved (controlled cell)
	var lfc: Vector2i = grass_east[1]
	for c in grass_east:
		if c.y > 130 and c.y < 280:
			lfc = c
			break
	var li: int = lfc.y * int(Data.MAPW) + lfc.x
	var li_old_ground: int = int(w.ground[li])
	w.ground[li] = Data.G_FOREST
	w._sync_cell(lfc.x, lfc.y)
	var e = game.spawn_unit("tank", 1, w.tile_center(lfc))
	e.position = w.tile_center(lfc)
	e.reveal_t = 0.0
	var obs = game.spawn_unit("tank", 0, w.tile_center(lfc) + Vector2(0, 120))
	obs.position = w.tile_center(lfc) + Vector2(0, 120)
	game.fog.vis0[li] = 255
	game.fog.exp0[li] = 255
	var vv: float = obs.vision_px()
	var diry: float = 1.0 if lfc.y < int(Data.MAPH * 0.5) else -1.0
	ok(tr.climate_at_pos(w.tile_center(lfc)) >= 0, "climate lookup valid")
	obs.position = e.position + Vector2(0, diry * vv * 0.70)
	ok(not game.unit_visible_to(e, 0), "vehicle in light forest unseen at 0.7x observer vision", "v=%.0f" % vv)
	obs.position = e.position + Vector2(0, diry * vv * 0.35)
	ok(game.unit_visible_to(e, 0), "vehicle in light forest seen within half observer vision")
	# control: same distance on open grass -> visible
	var gc: Vector2i = grass_east[0]
	for c in grass_east:
		if c.x > 250 and c.y > 120 and c.y < 300:
			gc = c
			break
	e.position = w.tile_center(gc)
	var gi: int = gc.y * int(Data.MAPW) + gc.x
	game.fog.vis0[gi] = 255
	game.fog.exp0[gi] = 255
	obs.position = e.position + Vector2(0, diry * vv * 0.70)
	ok(game.unit_visible_to(e, 0), "same vehicle visible on open grass at 0.7x vision")
	w.ground[li] = li_old_ground
	w._sync_cell(lfc.x, lfc.y)

	# ---- climate bands + cold fuel multiplier
	ok(tr.climate_at_pos(Vector2(512.0, 32.0 * 20.0)) == 1, "north band is cold")
	ok(tr.climate_at_pos(Vector2(512.0, 32.0 * 200.0)) == 0, "middle band is temperate")
	ok(tr.climate_at_pos(Vector2(512.0, 32.0 * 340.0)) == 2, "south band is hot")
	ok(is_equal_approx(tr.fuel_mult(Vector2(512.0, 32.0 * 20.0)), 1.2), "cold zone fuel multiplier 1.2")
	ok(is_equal_approx(tr.fuel_mult(Vector2(512.0, 32.0 * 200.0)), 1.0), "temperate fuel multiplier 1.0")

	# measured truck fuel burn cold vs temperate on grass strips
	var cold_strip: Array = _find_strip(w, 16, int(Data.MAPH * 0.26), int(Data.MAPW * 0.48))
	var mid_strip: Array = _find_strip(w, int(Data.MAPH * 0.42), int(Data.MAPH * 0.62), int(Data.MAPW * 0.48))
	ok(cold_strip.size() >= 4 and mid_strip.size() >= 4, "found open grass strips north + middle", "%d/%d" % [cold_strip.size(), mid_strip.size()])
	if cold_strip.size() >= 4 and mid_strip.size() >= 4:
		var burn_cold: float = _truck_fuel_used(game, w.tile_center(cold_strip[0]), w.tile_center(cold_strip[3]))
		var burn_mid: float = _truck_fuel_used(game, w.tile_center(mid_strip[0]), w.tile_center(mid_strip[3]))
		var ratio: float = burn_cold / maxf(burn_mid, 0.0001)
		ok(absf(ratio - 1.2) < 0.12, "cold zone fuel drain ~1.2x temperate (measured)", "cold=%.4f mid=%.4f ratio=%.2f" % [burn_cold, burn_mid, ratio])

	# ---- gas plumbing
	tr.fire_t.clear()
	tr._spread_acc = 0.0
	tr._dmg_acc = 0.0
	var gsq = game.spawn_unit("rifle", 1, w.tile_center(grass_east[2]))
	gsq.position = w.tile_center(grass_east[2])
	var gpos: Vector2 = w.tile_center(grass_east[2])
	var shp0: float = _sum_soldiers(gsq)
	ok(tr.deploy_gas(gpos, "chlorine", 0), "deploy_gas accepted")
	ok(tr.gas_used.has(0), "gas usage recorded")
	tr.tick(0.6)
	var shp1: float = _sum_soldiers(gsq)
	ok(shp1 < shp0, "gas cloud damages infantry inside", "%.1f -> %.1f" % [shp0, shp1])

	# ---- web status fields exist
	game._web_status(0.0)
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _find_strip(w, y0: int, y1: int, x_max: int) -> Array:
	for y in range(maxi(8, y0), mini(int(Data.MAPH) - 8, y1)):
		for x in range(8, x_max):
			var okk: bool = true
			for k in 4:
				var c := Vector2i(x + k, y)
				var i: int = c.y * int(Data.MAPW) + c.x
				if w.ground[i] != Data.G_GRASS or w.bi[i] != 0 or w.strct[i] != 0 or w.elev[i] != 0 or w.burn[i] != 0:
					okk = false
					break
			if okk:
				var out: Array = []
				for k in 4:
					out.append(Vector2i(x + k, y))
				return out
	return []


func _truck_fuel_used(game, a: Vector2, b: Vector2) -> float:
	var trk = game.spawn_unit("truck", 0, a)
	trk.position = a
	trk.fuel = 200.0
	trk.order_move(b)
	for i in 300:
		trk.update(0.1)
		if str(trk.order.get("type", "idle")) == "idle":
			break
	var used: float = 200.0 - trk.fuel
	trk.alive = false
	trk.visible = false
	return used
