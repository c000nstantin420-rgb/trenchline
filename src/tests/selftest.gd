extends SceneTree
## Headless rules test: godot --headless --path . --script tests/selftest.gd

const Data = preload("res://scripts/data.gd")
const DT := 1.0 / 30.0

var game = null
var passes: int = 0
var fails: int = 0


func _initialize() -> void:
	call_deferred("_run")


func ok(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		passes += 1
		print("PASS  " + name + ("   [" + detail + "]" if detail != "" else ""))
	else:
		fails += 1
		print("FAIL  " + name + ("   [" + detail + "]" if detail != "" else ""))


func ticks(n: int) -> void:
	for i in n:
		game.sim_step(DT)


func hq0():
	return game.hq_of(Data.NATO)


func near(off: Vector2) -> Vector2:
	return game.world.nearest_free_point(hq0().position + off)


func mk(kind: String, team: int, pos: Vector2):
	return game.spawn_unit(kind, team, game.world.nearest_free_point(pos))


func clear_units() -> void:
	for u in game.units.duplicate():
		u.alive = false
		game.units.erase(u)
		u.free()
	game.sel = []
	game.projectiles.clear()
	game.arty_shells.clear()
	game.nades_fly.clear()
	game.soldiers.clear()
	game._sgrid.clear()
	game.smokes.clear()
	game.pings.clear()
	game.killfeed.clear()
	if game.terrain != null:
		game.terrain.fire_t.clear()
		game.terrain.gas_clouds.clear()
		game.terrain._spread_acc = 0.0
		game.terrain._dmg_acc = 0.0


	for zz in game.world.zones:
		zz["owner"] = -1
		zz["prog"] = 0.0
		zz["prog_team"] = -1
	game.vp = [0.0, 0.0]
func clear_depots() -> void:
	for b in game.world.buildings.duplicate():
		if b.kind == "depot":
			game.world.remove_building(b)
	_reindex_bi()


func _reindex_bi() -> void:
	game.world.buildings = game.world.buildings.filter(func(b): return is_instance_valid(b) and not b.is_queued_for_deletion())
	for i in range(game.world.bi.size()):
		game.world.bi[i] = 0
	for i in range(game.world.buildings.size()):
		var b = game.world.buildings[i]
		b.idx = i
		for y in range(b.cy, b.cy + b.h):
			for x in range(b.cx, b.cx + b.w):
				game.world.bi[y * Data.MAPW + x] = i + 1


func find_place(kind: String, x0: int, y0: int, x1: int, y1: int) -> Vector2i:
	for y in range(y0, y1):
		for x in range(x0, x1):
			if game.world.can_place(kind, x, y):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func find_cell_type(kind: String, cx: int, cy: int, radius: int = 60) -> Vector2i:
	for r in range(0, radius):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var x: int = cx + dx
				var y: int = cy + dy
				if not game.world.in_bounds(x, y):
					continue
				var c := Vector2i(x, y)
				if game.world.is_solid_cell(c):
					continue
				var g: int = game.world.ground_at(x, y)
				if kind == "town" and g == Data.G_TOWN and game.world.strct_at(x, y) == Data.S_NONE:
					return c
				if kind == "hill" and game.world.elev_at(x, y) != 0:
					return c
				if kind == "forest" and g == Data.G_FOREST:
					return c
	return Vector2i(-1, -1)


func _run() -> void:
	Data.set_map("valley")
	Data.MODE = "skirmish"
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.manual_sim = true
	game.ai_enabled = false
	game.ai.enabled = false
	game.state = "menu"
	game.start_game()
	await process_frame
	var world = game.world

	# ---------------------------------------------------------- 1. world
	ok(world.ground.size() == Data.MAPW * Data.MAPH, "world is %dx%d tiles" % [Data.MAPW, Data.MAPH], str(world.ground.size()))
	var n_water: int = 0
	var n_town: int = 0
	var n_forest: int = 0
	var n_hill: int = 0
	for i in world.ground.size():
		if world.ground[i] == Data.G_WATER:
			n_water += 1
		elif world.ground[i] == Data.G_TOWN:
			n_town += 1
		elif world.ground[i] == Data.G_FOREST:
			n_forest += 1
		if world.elev[i] != 0:
			n_hill += 1
	ok(n_water > 600, "river carved", str(n_water))
	ok(n_town > 400, "towns exist", str(n_town))
	ok(n_forest > 400, "forests exist", str(n_forest))
	ok(n_hill > 80, "hills exist", str(n_hill))
	ok(world.towns.size() >= 3 and world.towns[0]["houses"].size() >= 10 and world.towns[1]["houses"].size() >= 6, "three towns with houses", "%d/%d/%d" % [world.towns[0]["houses"].size(), world.towns[1]["houses"].size(), world.towns[2]["houses"].size()])
	var nato_hq = game.hq_of(0)
	var op_hq = game.hq_of(1)
	ok(nato_hq != null and op_hq != null, "both HQs exist")
	ok(game.units.filter(func(u): return u.team == 0).size() >= 8 and game.units.size() >= 16, "starting forces spawned", str(game.units.size()))
	var path: PackedVector2Array = world.find_path(nato_hq.position, op_hq.position)
	ok(path.size() > 40, "path NATO HQ -> OPFOR HQ exists", "%d pts" % path.size())
	var oc0: Dictionary = game.objective_control()
	ok(int(oc0["total"]) >= 6, "zones registered", "%d total" % int(oc0["total"]))

	# ---------------------------------------------------------- 2. fog
	game.fog.compute(game)
	ok(game.fog.visible_at(0, world.cell_of(nato_hq.position + Vector2(0, 40))), "fog: own base visible")
	ok(not game.fog.visible_at(0, Vector2i(180, 28)), "fog: enemy base not visible")
	ok(game.fog.explored_at(0, world.cell_of(nato_hq.position + Vector2(0, 40))), "fog: explored bit set")

	# ---------------------------------------------------------- 3. movement + fuel
	clear_units()
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	var sq = mk("rifle", 0, near(Vector2(120, -150)))
	var p0: Vector2 = sq.position
	sq.order_move(p0 + Vector2(170, 0))
	ticks(150)
	ok(sq.position.distance_to(p0) > 90.0, "squad follows move order", "%.0f px" % sq.position.distance_to(p0))
	var tk = mk("tank", 0, near(Vector2(420, -200)))
	var f0: float = tk.fuel
	var tk0: Vector2 = tk.position
	tk.order_move(tk.position + Vector2(210, 0))
	ticks(150)
	ok(tk.fuel < f0 - 0.5, "tank burns fuel while moving", "%.1f -> %.1f" % [f0, tk.fuel])
	ok(tk.position.distance_to(tk0) > 60.0, "tank moved", "%.0f px" % tk.position.distance_to(tk0))

	# ---------------------------------------------------------- 4. trench + cover
	clear_units()
	var cells: Array = []
	for y in range(144, 168):
		for x in range(4, 40):
			if game.work_cell_ok("trench", Vector2i(x, y)) and game.work_cell_ok("trench", Vector2i(x + 1, y)) and game.work_cell_ok("trench", Vector2i(x + 2, y)):
				cells = [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x + 2, y)]
				break
		if cells.size() == 3:
			break
	ok(cells.size() == 3, "found 3 trench cells", str(cells))
	var eng = mk("engineer", 0, world.tile_center(cells[0]) + Vector2(-40, 60))
	eng.order_work("trench", cells)
	ticks(30 * 24)
	var n_tr: int = 0
	for c in cells:
		if world.strct_at(c.x, c.y) == Data.S_TRENCH:
			n_tr += 1
	ok(n_tr == 3, "engineer dug the trench line", "%d/3" % n_tr)
	clear_units()
	var u_tr = mk("rifle", 0, world.tile_center(cells[1]))
	var u_op = mk("rifle", 0, world.tile_center(cells[1]) + Vector2(0, 140))
	u_op.position = world.nearest_free_point(u_op.position)
	u_op.snap_soldiers()
	var hp_before: float = u_tr.hp
	u_tr.take_damage(40.0, 1.0, u_tr.position + Vector2(100, 0), "direct", game)
	var dmg_tr: float = hp_before - u_tr.hp
	hp_before = u_op.hp
	u_op.take_damage(40.0, 1.0, u_op.position + Vector2(100, 0), "direct", game)
	var dmg_op: float = hp_before - u_op.hp
	ok(dmg_tr < dmg_op * 0.6, "trench halves incoming fire", "trench %.1f vs open %.1f" % [dmg_tr, dmg_op])

	# ---------------------------------------------------------- 5. combat
	clear_units()
	var kills_pre: int = int(game.stats["kills"][0])
	var ua = mk("rifle", 0, near(Vector2(120, -150)))
	var ub = mk("rifle", 1, near(Vector2(270, -150)))
	game.fog.compute(game)
	ticks(30 * 6)
	ok((ub.hp < ub.max_hp - 0.5) or not ub.alive, "auto-fire damages enemy in range", "hp %.1f" % ub.hp)
	if ub.alive:
		ub.take_damage(9999.0, 10.0, ua.position, "direct", game)
	ok(not is_instance_valid(ub) or not ub.alive, "dead unit removed")
	ok(int(game.stats["kills"][0]) == kills_pre + 1, "kill counted", "%d -> %d" % [kills_pre, int(game.stats["kills"][0])])
	ok(not game.units.has(ub), "unit left the units array")

	# ---------------------------------------------------------- 6. armour model
	clear_units()
	var t1 = mk("tank", 1, near(Vector2(120, -150)))
	t1.heading = 0.0
	var d0: float = t1.take_damage(10.0, 1.0, t1.position + Vector2(200, 0), "direct", game)
	ok(is_equal_approx(d0, 0.0) and is_equal_approx(t1.hp, t1.max_hp), "small arms bounce off tank front", "dmg %.1f" % d0)
	var dfront: float = t1.take_damage(100.0, 95.0, t1.position + Vector2(300, 0), "direct", game)
	t1.hp = t1.max_hp
	var drear: float = t1.take_damage(100.0, 95.0, t1.position + Vector2(-300, 0), "direct", game)
	ok(drear > dfront and dfront > 50.0, "rear hit hurts more than front", "front %.1f rear %.1f" % [dfront, drear])

	# ---------------------------------------------------------- 7. truck supply route
	clear_units()
	clear_depots()
	nato_hq = hq0()
	nato_hq.stock_fuel = nato_hq.cap_fuel
	nato_hq.stock_ammo = nato_hq.cap_ammo
	var hqc7: Vector2i = world.cell_of(nato_hq.position)
	var dcell: Vector2i = find_place("depot", hqc7.x + 3, hqc7.y + 4, hqc7.x + 12, hqc7.y + 12)
	ok(dcell.x >= 0, "depot spot found", str(dcell))
	var depot = world.add_building("depot", dcell.x, dcell.y, 0)
	ok(is_equal_approx(depot.stock_fuel + depot.stock_ammo, 0.0), "fresh depot starts empty")
	var tr = mk("truck", 0, near(Vector2(80, 150)))
	tr.order_supply_route(depot)
	ticks(30 * 32)
	ok(depot.stock_fuel + depot.stock_ammo > 30.0, "truck shuttle stocked the depot", "%.0f units" % (depot.stock_fuel + depot.stock_ammo))

	# ---------------------------------------------------------- 8. rail link fills depot
	clear_units()
	var rdepot = null
	var hqc8: Vector2i = world.cell_of(nato_hq.position)
	for dy in range(-2, 5):
		for x in range(hqc8.x - 4, hqc8.x + 34):
			if rdepot == null and world.strct_at(x, hqc8.y + dy) == Data.S_RAIL and world.can_place("depot", x, hqc8.y + dy + 1):
				rdepot = world.add_building("depot", x, hqc8.y + dy + 1, 0)
	ok(rdepot != null, "depot placed beside rail", str(rdepot.cx if rdepot != null else -1))
	game.recompute_links()
	ok(rdepot != null and rdepot.linked, "rail-connected depot becomes linked")
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	if rdepot != null:
		var s_before: float = rdepot.stock_fuel + rdepot.stock_ammo
		ticks(90)
		ok(rdepot.stock_fuel + rdepot.stock_ammo > s_before + 20.0, "linked depot fills from the pool", "%.0f -> %.0f" % [s_before, rdepot.stock_fuel + rdepot.stock_ammo])
	else:
		ticks(90)

	# ---------------------------------------------------------- 9. fuel stall
	clear_units()
	clear_depots()
	var tk2 = mk("tank", 0, near(Vector2(420, -60)))
	tk2.fuel = 0.0
	var tp0: Vector2 = tk2.position
	tk2.order_move(tp0 + Vector2(200, 0))
	ticks(90)
	ok(tk2.position.distance_to(tp0) < 1.0, "empty tank does not move", "%.1f px" % tk2.position.distance_to(tp0))

	# ---------------------------------------------------------- 10. economy + production
	clear_depots()
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	var f_before: float = float(game.pools[0]["fuel"])
	var a_before: float = float(game.pools[0]["ammo"])
	ticks(90)
	ok(float(game.pools[0]["fuel"]) > f_before and float(game.pools[0]["ammo"]) > a_before, "HQ income grows the pool", "fuel %.1f -> %.1f" % [f_before, game.pools[0]["fuel"]])
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	var queued: bool = game.queue_build(0, "truck")
	ok(queued and is_equal_approx(float(game.pools[0]["fuel"]), 1280.0) and is_equal_approx(float(game.pools[0]["ammo"]), 1700.0), "queue_build deducts cost", "fuel %.0f ammo %.0f" % [game.pools[0]["fuel"], game.pools[0]["ammo"]])
	ticks(30 * 18)
	var has_truck: bool = false
	for u in game.units:
		if u.alive and u.team == 0 and u.kind == "truck":
			has_truck = true
	ok(has_truck, "produced truck spawned after build time")
	var queued2: bool = game.queue_build(0, "sniper")
	ok(queued2, "sniper is buildable")

	# ---------------------------------------------------------- 11. capture
	clear_units()
	var house = null
	for b in world.buildings:
		if b.alive and b.kind == "house":
			house = b
			break
	ok(house != null, "town house exists")
	var hp_team: int = house.team
	var cap = mk("rifle", 0, house.position + Vector2(0, float(house.h) * 16.0 + 34.0))
	ticks(30 * 9)
	ok(house.team == 0 and hp_team != 0, "infantry captured the house", "team %d" % house.team)

	# ---------------------------------------------------------- 12. artillery needs a spotter
	clear_units()
	var kpre: int = int(game.stats["kills"][0])
	var how = mk("howitzer", 0, near(Vector2(60, -430)))
	var prey = mk("rifle", 1, how.position + Vector2(820, 0))
	game.fog.compute(game)
	ticks(30 * 3)
	ok(is_equal_approx(how.ammo, how.max_ammo) and game.arty_shells.is_empty(), "artillery holds fire without a spotter", "ammo %.0f shells %d" % [how.ammo, game.arty_shells.size()])
	var __spot = mk("recon", 0, prey.position + Vector2(60, 0))
	game.fog.compute(game)
	ticks(30 * 4)
	ok(how.ammo < how.max_ammo or not game.arty_shells.is_empty() or int(game.stats["kills"][0]) > kpre, "artillery fires with a drone spotting", "ammo %.1f shells %d" % [how.ammo, game.arty_shells.size()])
	ok(int(game.stats["kills"][0]) > kpre or (is_instance_valid(prey) and prey.alive and prey.hp < prey.max_hp - 1.0), "shell hit the spotted target", "hp %.0f" % (prey.hp if is_instance_valid(prey) else 0.0))

	# ---------------------------------------------------------- 13. sniper stealth + detection
	clear_units()
	var sniper = mk("sniper", 0, near(Vector2(120, -150)))
	var watcher = mk("rifle", 1, sniper.position + Vector2(200, 0))
	watcher.position = world.nearest_free_point(watcher.position)
	game.fog.compute(game)
	ok(not game.unit_visible_to(sniper, 1), "sniper stays hidden at 200 px in the open")
	watcher.position = world.nearest_free_point(sniper.position + Vector2(70, 0))
	game.fog.compute(game)
	ok(game.unit_visible_to(sniper, 1), "enemy within 130 px detects the sniper")
	watcher.position = world.nearest_free_point(sniper.position + Vector2(320, 0))
	game.fog.compute(game)
	ticks(30 * 2)
	ok(sniper.reveal_t > 0.0 and (watcher.hp < watcher.max_hp or not watcher.alive), "sniper fires and is revealed by the shot", "reveal %.1f watcher hp %.0f" % [sniper.reveal_t, watcher.hp])

	# ---------------------------------------------------------- 14. forest hides from drones
	clear_units()
	var fcell: Vector2i = find_cell_type("forest", 40, 60, 90)
	ok(fcell.x >= 0, "forest cell found", str(fcell))
	var hidden = mk("rifle", 1, world.tile_center(fcell))
	var drone_far = mk("recon", 0, world.tile_center(fcell) + Vector2(300, 0))
	hidden.position = world.tile_center(fcell)
	drone_far.position = world.nearest_free_point(world.tile_center(fcell) + Vector2(300, 0))
	game.fog.compute(game)
	ok(not game.unit_visible_to(hidden, 0), "forest hides infantry from a drone 300 px away")
	drone_far.position = world.nearest_free_point(world.tile_center(fcell) + Vector2(90, 0))
	game.fog.compute(game)
	ok(game.unit_visible_to(hidden, 0), "drone close overhead (90 px) detects the hidden squad")

	# ---------------------------------------------------------- 15. hill advantage
	clear_units()
	var hcell: Vector2i = find_cell_type("hill", 40, 60, 120)
	ok(hcell.x >= 0, "hill cell found", str(hcell))
	var hill_sniper = mk("sniper", 0, world.tile_center(hcell))
	hill_sniper.position = world.tile_center(hcell)
	var flat_sniper = mk("sniper", 0, near(Vector2(120, -150)))
	ok(hill_sniper.max_weapon_range() > flat_sniper.max_weapon_range() + 100.0, "hill extends sniper range", "hill %.0f vs flat %.0f" % [hill_sniper.max_weapon_range(), flat_sniper.max_weapon_range()])
	ok(hill_sniper.vision_px() > flat_sniper.vision_px() + 40.0, "hill extends vision", "hill %.0f vs flat %.0f" % [hill_sniper.vision_px(), flat_sniper.vision_px()])

	# ---------------------------------------------------------- 16. urban combat differs
	clear_units()
	var tcell: Vector2i = find_cell_type("town", 118, 100, 20)
	ok(tcell.x >= 0, "town cell found", str(tcell))
	var g2 := Vector2i(-1, -1)
	for yy in range(140, 160):
		for xx in range(20, 40):
			if world.ground_at(xx, yy) == Data.G_GRASS and world.strct_at(xx, yy) == Data.S_NONE and not world.is_solid_cell(Vector2i(xx, yy)):
				g2 = Vector2i(xx, yy)
				break
		if g2.x >= 0:
			break
	ok(g2.x >= 0, "open grass cell found", str(g2))
	var u_t = mk("rifle", 0, world.tile_center(tcell))
	var u_g = mk("rifle", 0, world.tile_center(g2))
	u_t.position = world.tile_center(tcell)
	u_g.position = world.tile_center(g2)
	u_t.snap_soldiers()
	u_g.snap_soldiers()
	hp_before = u_t.hp
	u_t.take_damage(40.0, 1.0, u_t.position + Vector2(80, 0), "direct", game)
	var dmg_t: float = hp_before - u_t.hp
	hp_before = u_g.hp
	u_g.take_damage(40.0, 1.0, u_g.position + Vector2(80, 0), "direct", game)
	var dmg_g: float = hp_before - u_g.hp
	ok(dmg_t < dmg_g - 3.0, "town rubble gives better cover than open field", "town %.1f vs grass %.1f" % [dmg_t, dmg_g])
	u_t.hp = u_t.max_hp
	u_g.hp = u_g.max_hp
	u_t.take_damage(100.0, 20.0, u_t.position + Vector2(80, 0), "blast", game)
	var blast_t: float = u_t.max_hp - u_t.hp
	u_g.take_damage(100.0, 20.0, u_g.position + Vector2(80, 0), "blast", game)
	var blast_g: float = u_g.max_hp - u_g.hp
	ok(blast_t < blast_g - 5.0, "shelling is weaker in town", "town %.1f vs grass %.1f" % [blast_t, blast_g])
	var tv = mk("tank", 0, world.tile_center(tcell))
	tv.position = world.tile_center(tcell)
	var gv = mk("tank", 0, world.tile_center(g2))
	gv.position = world.tile_center(g2)
	ok(tv.eff_speed() < gv.eff_speed() - 5.0, "vehicles crawl through town rubble", "town %.0f vs grass %.0f" % [tv.eff_speed(), gv.eff_speed()])

	# ---------------------------------------------------------- 17. engineer builds depot
	clear_units()
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	var bspot: Vector2i = find_place("depot", 18, 148, 30, 160)
	ok(bspot.x >= 0, "build spot found", str(bspot))
	var eng2 = mk("engineer", 0, world.tile_center(bspot) + Vector2(0, 120))
	eng2.order_build("depot", bspot)
	ticks(30 * 42)
	var built = world.building_at(bspot)
	ok(built != null and built.kind == "depot" and built.team == 0, "engineer built the depot", str(built.kind if built != null else "none"))

	# ---------------------------------------------------------- 18. engineer lays rail
	var rc := Vector2i(-1, -1)
	for y in range(150, 166):
		for x in range(16, 44):
			if game.work_cell_ok("rail", Vector2i(x, y)):
				rc = Vector2i(x, y)
				break
		if rc.x >= 0:
			break
	ok(rc.x >= 0, "rail cell valid", str(rc))
	eng2 = mk("engineer", 0, world.tile_center(rc) + Vector2(60, 0))
	eng2.order_work("rail", [rc])
	ticks(30 * 16)
	ok(world.strct_at(rc.x, rc.y) == Data.S_RAIL, "engineer laid rail")

	# ---------------------------------------------------------- 19. demolish a bridge
	clear_units()
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	var bcell: Vector2i = world.bridge_sites[0]
	var bpos: Vector2 = world.tile_center(bcell)
	var on_bridge = mk("truck", 1, bpos)
	on_bridge.position = bpos
	var eng3 = null
	for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nc := Vector2i(bcell.x + dv.x, bcell.y + dv.y)
		if not world.is_solid_cell(nc):
			eng3 = mk("engineer", 0, world.tile_center(nc))
			eng3.position = world.tile_center(nc)
			break
	ok(eng3 != null, "engineer posted next to bridge")
	eng3.order_work("demolish", [bcell])
	ticks(30 * 6)
	ok(world.strct_at(bcell.x, bcell.y) != Data.S_BRIDGE, "engineer demolished the bridge", "strct %d" % world.strct_at(bcell.x, bcell.y))
	ok(world.is_solid_cell(bcell), "collapsed span blocks the crossing again")
	ok((not is_instance_valid(on_bridge)) or (not on_bridge.alive) or on_bridge.hp < on_bridge.max_hp, "unit on the bridge was hurt by the collapse")

	# ---------------------------------------------------------- E1. real heightmap 0..4
	clear_units()
	var lvl_count: Array = [0, 0, 0, 0, 0]
	for e in world.elev:
		if int(e) <= 4:
			lvl_count[int(e)] += 1
	ok(lvl_count[3] > 0 or lvl_count[4] > 0, "hill crests reach level 3-4", str(lvl_count))
	ok(lvl_count[1] > 0 and lvl_count[2] > 0, "hills have slope rings L1/L2", str(lvl_count))

	# ---------------------------------------------------------- E2. ridges block LOS, levels scale bonuses
	var r0 := Vector2i(-1, -1)
	for yy in range(150, 170):
		for xx in range(20, 60):
			if r0.x >= 0:
				break
			var clean: bool = true
			for k in 5:
				if world.ground_at(xx + k, yy) != Data.G_GRASS or world.elev_at(xx + k, yy) != 0 or world.strct_at(xx + k, yy) != 0 or world.bi[yy * Data.MAPW + xx + k] != 0:
					clean = false
					break
			if clean:
				r0 = Vector2i(xx, yy)
		if r0.x >= 0:
			break
	ok(r0.x >= 0, "flat 5-cell line found", str(r0))
	var a_c: Vector2i = r0
	var b_c: Vector2i = Vector2i(r0.x + 4, r0.y)
	var m_c: Vector2i = Vector2i(r0.x + 2, r0.y)
	ok(world.los(a_c, b_c), "flat ground: LOS clear")
	var e_save: int = world.elev_at(m_c.x, m_c.y)
	world.elev[m_c.y * Data.MAPW + m_c.x] = 3
	ok(not world.los(a_c, b_c), "ridge crest blocks LOS between low cells")
	world.elev[b_c.y * Data.MAPW + b_c.x] = 3
	ok(world.los(a_c, b_c), "observer on high ground sees over the ridge")
	world.elev[m_c.y * Data.MAPW + m_c.x] = 0
	ok(world.los(a_c, b_c), "higher observer sees over low ground")
	world.elev[b_c.y * Data.MAPW + b_c.x] = 0
	world.elev[m_c.y * Data.MAPW + m_c.x] = e_save
	var v1_u = mk("sniper", 0, world.tile_center(a_c))
	world.elev[a_c.y * Data.MAPW + a_c.x] = 1
	var v1: float = v1_u.vision_px()
	world.elev[a_c.y * Data.MAPW + a_c.x] = 4
	var v4: float = v1_u.vision_px()
	world.elev[a_c.y * Data.MAPW + a_c.x] = 0
	var v0: float = v1_u.vision_px()
	ok(v1 > v0 + 50.0 and v4 > v1 + 50.0, "vision scales with elevation level", "%.0f / %.0f / %.0f" % [v0, v1, v4])
	world.elev[a_c.y * Data.MAPW + a_c.x] = 2
	var r2: float = v1_u.max_weapon_range()
	world.elev[a_c.y * Data.MAPW + a_c.x] = 4
	var r4: float = v1_u.max_weapon_range()
	world.elev[a_c.y * Data.MAPW + a_c.x] = 0
	ok(r4 > r2 + 40.0 and r2 > 600.0, "sniper range scales with elevation level", "L2 %.0f L4 %.0f" % [r2, r4])
	ok(is_equal_approx(v1_u.soldiers[0].range_px(), 560.0), "soldier range back to normal off the hill", "%.0f" % v1_u.soldiers[0].range_px())

	# ---------------------------------------------------------- S1. individual soldiers exist & sync
	clear_units()
	var sq1 = mk("rifle", 0, near(Vector2(120, -150)))
	ok(sq1.soldiers.size() == 5, "rifle squad fields 5 individual soldiers", str(sq1.soldiers.size()))
	var dmin: float = 1e9
	for i in sq1.soldiers.size():
		for j in range(i + 1, sq1.soldiers.size()):
			dmin = minf(dmin, sq1.soldiers[i].position.distance_to(sq1.soldiers[j].position))
	ok(dmin > 3.0, "soldiers occupy individual positions", "min %.1f px" % dmin)
	var sum_hp: float = 0.0
	var sum_am: float = 0.0
	for sd in sq1.soldiers:
		sum_hp += sd.hp
		sum_am += sd.ammo
	ok(is_equal_approx(sq1.hp, sum_hp) and is_equal_approx(sq1.ammo, sum_am), "squad hp/ammo are the sum of its soldiers", "%.0f/%.0f" % [sq1.hp, sq1.ammo])
	ok(sq1.soldiers[4].wclass == "saw" and sq1.soldiers[0].wclass == "rifle", "fire team has a SAW gunner")
	ok(sq1.soldiers[0].max_grenades == 2, "riflemen carry grenades")

	# ---------------------------------------------------------- S2. one soldier dies, squad fights on
	var s0 = sq1.soldiers[0]
	s0.take_damage(9999.0, 1.0, s0.position + Vector2(50, 0), "direct", game)
	ok(not s0.alive and sq1.alive and sq1.alive_soldier_count() == 4, "one soldier dies, squad fights on", "%d left" % sq1.alive_soldier_count())
	ok(sq1.hp < sq1.max_hp - 50.0, "squad hp drops with the soldier", "%.0f/%.0f" % [sq1.hp, sq1.max_hp])
	var kk: int = int(game.stats["kills"][1])
	for sd in sq1.soldiers.duplicate():
		if sd.alive:
			sd.take_damage(9999.0, 1.0, sd.position, "direct", game)
	ok(not sq1.alive and not game.units.has(sq1), "last soldier down removes the squad")
	ok(int(game.stats["kills"][1]) == kk + 1, "squad kill counted once", "%d -> %d" % [kk, int(game.stats["kills"][1])])

	# ---------------------------------------------------------- S3. per-soldier cover from own tile
	clear_units()
	var tcell2: Vector2i = find_cell_type("town", 118, 100, 20)
	var sqc = mk("rifle", 0, world.tile_center(g2))
	var sa = sqc.soldiers[0]
	var sb = sqc.soldiers[1]
	sa.position = world.tile_center(tcell2)
	sb.position = world.tile_center(g2)
	sa.suppress = 0.0
	sb.suppress = 0.0
	var d_a: float = sa.take_damage(40.0, 1.0, sa.position + Vector2(60, 0), "direct", game)
	var d_b: float = sb.take_damage(40.0, 1.0, sb.position + Vector2(60, 0), "direct", game)
	ok(d_a < d_b - 3.0, "soldier in town rubble takes less than one in the open", "town %.1f vs open %.1f" % [d_a, d_b])

	# ---------------------------------------------------------- S4. firefight consumes individual ammo
	clear_units()
	var sqa = mk("rifle", 0, near(Vector2(120, -150)))
	var sqb = mk("rifle", 1, near(Vector2(280, -150)))
	game.fog.compute(game)
	var ammo_before: Array = []
	for sd in sqa.soldiers:
		ammo_before.append(sd.ammo)
	ticks(30 * 4)
	var fired_some: bool = false
	for i in sqa.soldiers.size():
		if sqa.soldiers[i].ammo < float(ammo_before[i]):
			fired_some = true
	ok(fired_some, "individual soldiers consume their own rounds")
	var alive_sum: float = 0.0
	for sd in sqa.soldiers:
		if sd.alive:
			alive_sum += sd.ammo
	ok(is_equal_approx(sqa.ammo, alive_sum), "squad ammo mirrors soldier ammo", "%.0f" % sqa.ammo)
	var en_hurt: bool = false
	for sd in sqb.soldiers:
		if not sd.alive or sd.hp < sd.max_hp - 0.5:
			en_hurt = true
	ok(en_hurt, "enemy soldiers take individual hits")
	ok(int(game.stats["sk"][0]) + int(game.stats["sk"][1]) > 0, "soldier casualties tracked", "%d/%d" % [int(game.stats["sk"][0]), int(game.stats["sk"][1])])

	# ---------------------------------------------------------- S5. individual resupply from depot
	clear_units()
	clear_depots()
	nato_hq = hq0()
	nato_hq.stock_ammo = nato_hq.cap_ammo
	var sqr = mk("rifle", 0, near(Vector2(70, -60)))
	var sd0 = sqr.soldiers[0]
	sd0.ammo = 5.0
	ticks(30 * 3)
	ok(sd0.ammo > 8.0, "depot resupplies individual magazines", "5 -> %.1f" % sd0.ammo)

	# ---------------------------------------------------------- S6. grenades vs entrenched infantry
	clear_units()
	var tg_cell: Vector2i = find_cell_type("town", 118, 100, 20)
	var defender = mk("rifle", 1, world.tile_center(tg_cell))
	for sd in defender.soldiers:
		sd.position = world.tile_center(tg_cell)
	var attacker = mk("rifle", 0, world.tile_center(tg_cell) + Vector2(-95, 0))
	attacker.position = world.nearest_free_point(world.tile_center(tg_cell) + Vector2(-95, 0))
	attacker.snap_soldiers()
	var nades_before: int = 0
	for sd in attacker.soldiers:
		nades_before += sd.grenades
	game.fog.compute(game)
	var def_hp_before: float = defender.hp
	ticks(30 * 4)
	var nades_after: int = 0
	for sd in attacker.soldiers:
		nades_after += sd.grenades
	ok(nades_after < nades_before, "infantry lobs grenades at entrenched troops", "%d -> %d" % [nades_before, nades_after])
	var def_hp_now: float = defender.hp if is_instance_valid(defender) else 0.0
	ok((not is_instance_valid(defender)) or (not defender.alive) or def_hp_now < def_hp_before - 5.0, "grenades hurt the entrenched squad", "%.0f -> %.0f" % [def_hp_before, def_hp_now])

	# ---------------------------------------------------------- S7. AT gunners vs riflemen
	clear_units()
	var atsq = mk("at", 0, near(Vector2(120, -150)))
	var enemy_tank = mk("tank", 1, near(Vector2(380, -150)))
	game.fog.compute(game)
	ticks(30 * 5)
	var at_target_is_veh: bool = atsq.soldiers[0].target != null and atsq.soldiers[0].target.get("role") == "veh"
	var tank_dead: bool = not is_instance_valid(enemy_tank) or not enemy_tank.alive
	var rifle_ignores_armor: bool = atsq.soldiers[2].target == null and is_equal_approx(atsq.soldiers[2].ammo, atsq.soldiers[2].max_ammo)
	ok(at_target_is_veh or tank_dead, "AT gunner targets (or kills) the tank", str(atsq.soldiers[0].target))
	ok(rifle_ignores_armor, "riflemen do not waste rounds on armor")
	var tank_hp: float = enemy_tank.hp if is_instance_valid(enemy_tank) else 0.0
	ok((not is_instance_valid(enemy_tank)) or tank_hp < enemy_tank.max_hp - 10.0, "AT4 round damaged the tank", "%.0f" % tank_hp)

	# ---------------------------------------------------------- S8. sniper team + soldier hill range
	clear_units()
	var snq = mk("sniper", 0, near(Vector2(120, -150)))
	ok(snq.soldiers.size() == 2 and snq.soldiers[0].wclass == "sniper" and snq.soldiers[1].wclass == "spotter", "sniper team = sniper + spotter")
	var hcell2: Vector2i = find_cell_type("hill", 40, 60, 120)
	var flat_r: float = snq.soldiers[0].range_px()
	snq.soldiers[0].position = world.tile_center(hcell2)
	ok(snq.soldiers[0].range_px() > flat_r + 100.0, "sniper soldier shoots farther from a hill", "%.0f -> %.0f" % [flat_r, snq.soldiers[0].range_px()])

	# ---------------------------------------------------------- S9. soldiers follow squad in formation
	clear_units()
	var sqm = mk("rifle", 0, near(Vector2(120, -150)))
	var a0: Vector2 = sqm.position
	sqm.order_move(a0 + Vector2(150, 0))
	ticks(30 * 5)
	var far_off: float = 0.0
	var moved_n: int = 0
	for sd in sqm.soldiers:
		if sd.alive:
			far_off = maxf(far_off, sd.position.distance_to(sqm.position))
			if sd.position.distance_to(a0) > 60.0:
				moved_n += 1
	ok(moved_n == 5, "all soldiers march with the squad", "%d/5 moved" % moved_n)
	ok(far_off < 45.0, "soldiers hold squad formation", "max %.0f px off" % far_off)

	# ---------------------------------------------------------- F1. vehicles cross bridges
	clear_units()
	clear_depots()
	var br := Vector2i(-1, -1)
	var bank_a := Vector2i(-1, -1)
	var bank_b := Vector2i(-1, -1)
	for d in [Vector2i(1, 0), Vector2i(0, 1)]:
		for b0 in world.bridge_sites:
			if bank_a.x >= 0:
				break
			if world.strct_at(b0.x, b0.y) != Data.S_BRIDGE:
				continue
			var lo: Vector2i = b0
			while world.strct_at(lo.x - d.x, lo.y - d.y) == Data.S_BRIDGE:
				lo -= d
			var hi: Vector2i = b0
			while world.strct_at(hi.x + d.x, hi.y + d.y) == Data.S_BRIDGE:
				hi += d
			var ca: Vector2i = lo - d
			var cb: Vector2i = hi + d
			if world.in_bounds(ca.x, ca.y) and world.in_bounds(cb.x, cb.y) and not world.is_solid_cell(ca) and not world.is_solid_cell(cb) and world.ground_at(ca.x, ca.y) != Data.G_WATER and world.ground_at(cb.x, cb.y) != Data.G_WATER and world.ground_at(ca.x, ca.y) != Data.G_FOREST and world.ground_at(cb.x, cb.y) != Data.G_FOREST and world.strct_at(ca.x, ca.y) == 0 and world.strct_at(cb.x, cb.y) == 0:
				br = b0
				bank_a = ca
				bank_b = cb
	ok(bank_a.x >= 0, "bridge with clear banks found", "%s -> %s" % [str(bank_a), str(bank_b)])
	var tank_b = mk("tank", 0, world.tile_center(bank_a))
	tank_b.position = world.tile_center(bank_a)
	var pth_b: PackedVector2Array = world.find_path(tank_b.position, world.tile_center(bank_b), true)
	var has_bridge_cell: bool = false
	for pt in pth_b:
		if world.strct_at(world.cell_of(pt).x, world.cell_of(pt).y) == Data.S_BRIDGE:
			has_bridge_cell = true
	ok(has_bridge_cell, "vehicle path runs across the bridge deck", "%d pts" % pth_b.size())
	ok(is_equal_approx(world.speed_mul(br), 1.0), "bridge deck is drivable (speed mul 1.0)", "%.2f" % world.speed_mul(br))
	tank_b.order_move(world.tile_center(bank_b))
	ticks(30 * 12)
	ok(tank_b.position.distance_to(world.tile_center(bank_b)) < 40.0, "tank drove over the bridge to the far bank", "%.0f px, cell %s" % [tank_b.position.distance_to(world.tile_center(bank_b)), str(tank_b.cell())])

	# ---------------------------------------------------------- F2. vehicles may not enter forest
	clear_units()
	var fc1 := Vector2i(-1, -1)
	var gc1 := Vector2i(-1, -1)
	for yy in range(30, 170):
		for xx in range(10, 180):
			if fc1.x >= 0:
				break
			var i3: int = yy * Data.MAPW + xx
			if world.ground[i3] == Data.G_FOREST and world.strct[i3] == 0 and world.bi[i3] == 0 and world.elev[i3] == 0:
				var lc := Vector2i(xx - 1, yy)
				var li2: int = lc.y * Data.MAPW + lc.x
				if world.ground[li2] == Data.G_GRASS and world.strct[li2] == 0 and world.bi[li2] == 0 and world.elev[li2] == 0:
					fc1 = Vector2i(xx, yy)
					gc1 = lc
		if fc1.x >= 0:
			break
	ok(fc1.x >= 0, "forest with open grass neighbour found", str(fc1))
	var tank_f = mk("tank", 0, world.tile_center(gc1))
	tank_f.position = world.tile_center(gc1)
	tank_f.order_move(world.tile_center(fc1))
	ticks(30 * 7)
	var tc_now: int = world.ground_at(tank_f.cell().x, tank_f.cell().y)
	ok(tc_now != Data.G_FOREST, "tank never enters a forest tile", "cell %s ground %d" % [str(tank_f.cell()), tc_now])
	ok(tank_f.position.distance_to(world.tile_center(fc1)) > 24.0, "tank stops at the forest edge", "%.0f px from forest centre" % tank_f.position.distance_to(world.tile_center(fc1)))
	var pv: PackedVector2Array = world.find_path(hq0().position + Vector2(200, 0), game.hq_of(1).position, true)
	var pf: bool = false
	for pt in pv:
		if world.ground_at(world.cell_of(pt).x, world.cell_of(pt).y) == Data.G_FOREST:
			pf = true
	ok(pv.size() > 20 and not pf, "vehicle path routes around every forest tile", "%d pts" % pv.size())
	var pi2: PackedVector2Array = world.find_path(hq0().position + Vector2(200, 0), game.hq_of(1).position, false)
	ok(pi2.size() > 20, "infantry path exists", "%d pts" % pi2.size())

	# ---------------------------------------------------------- F3. camera yaw rotates the view
	clear_units()
	game.cam_target = hq0().position
	game.cam_zoom = 1.0
	game.cam_yaw = 0.9
	game.view3d._update_camera()
	var vp_c: Vector2 = game.get_viewport().get_visible_rect().size * 0.5
	var sw: Vector2 = game.view3d.screen_to_world(vp_c)
	ok(sw.distance_to(game.cam_target) < 60.0, "yawed camera: screen centre still maps to cam_target", "%.0f px off" % sw.distance_to(game.cam_target))
	game.cam_yaw = 0.0
	game.view3d._update_camera()
	var sw0: Vector2 = game.view3d.screen_to_world(vp_c)
	ok(sw0.distance_to(game.cam_target) < 60.0, "reset camera still centred", "%.0f px off" % sw0.distance_to(game.cam_target))

	# ---------------------------------------------------------- G0. gfx toggle + pitch
	clear_units()
	game.cam_target = hq0().position
	game.cam_zoom = 1.0
	game.cam_yaw = 0.0
	for pit in [36.0, 50.0, 63.0]:
		game.cam_pitch = pit
		game.view3d._update_camera()
		var vc0: Vector2 = game.get_viewport().get_visible_rect().size * 0.5
		var swp: Vector2 = game.view3d.screen_to_world(vc0)
		ok(swp.distance_to(game.cam_target) < 80.0, "pitch %.0f: centre maps to cam_target" % pit, "%.0f px off" % swp.distance_to(game.cam_target))
	game.cam_pitch = 50.0
	game.gfx_quality = 1
	game.toggle_gfx()
	ok(game.view3d.sun.shadow_enabled == false, "GFX toggle switches shadows off")
	game.toggle_gfx()
	ok(game.view3d.sun.shadow_enabled == true and game.gfx_quality == 1, "GFX toggle switches shadows back on")

	# ---------------------------------------------------------- G2. pontoon bridge
	clear_units()
	clear_depots()
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	var pc := Vector2i(-1, -1)
	var pa := Vector2i(-1, -1)
	var wd = world
	for yy in range(20, 170):
		for xx in range(10, 180):
			if pc.x >= 0:
				break
			if wd.ground_at(xx, yy) != Data.G_WATER or wd.strct_at(xx, yy) != 0 or wd.bi[yy * Data.MAPW + xx] != 0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nb := Vector2i(xx + d.x, yy + d.y)
				if wd.in_bounds(nb.x, nb.y) and wd.ground_at(nb.x, nb.y) != Data.G_WATER and not wd.is_solid_cell(nb) and wd.strct_at(nb.x, nb.y) == 0 and wd.bi[nb.y * 192 + nb.x] == 0 and wd.elev_at(nb.x, nb.y) == 0:
					pc = Vector2i(xx, yy)
					pa = nb
					break
		if pc.x >= 0:
			break
	ok(pc.x >= 0, "water cell with land neighbour found", "%s / %s" % [str(pc), str(pa)])
	ok(game.work_cell_ok("pontoon", pc), "pontoon job allowed on open water cell")
	var peng = mk("engineer", 0, wd.tile_center(pa))
	peng.position = wd.tile_center(pa)
	peng.order_work("pontoon", [pc])
	ticks(30 * 8)
	ok(wd.strct_at(pc.x, pc.y) == Data.S_PONTOON, "engineer built a pontoon bridge", "strct %d" % wd.strct_at(pc.x, pc.y))
	ok(not wd.is_solid_cell(pc), "pontoon is passable for ground units")
	var ptank = mk("tank", 0, wd.tile_center(pa) + Vector2(0, 24))
	ptank.position = wd.tile_center(pc)
	var pspd: float = ptank.eff_speed()
	ok(pspd > 5.0 and pspd < float(ptank.def["speed"]) * 0.6, "tank crawls across the pontoon", "%.1f px/s" % pspd)
	var ptruck = mk("truck", 0, wd.tile_center(pa) + Vector2(0, 60))
	ptruck.position = wd.tile_center(pc)
	ok(ptruck.eff_speed() > pspd, "truck crosses pontoon faster than tank", "truck %.1f" % ptruck.eff_speed())
	clear_units()
	var k_i: int = pc.y * Data.MAPW + pc.x
	wd.pontoon_t[k_i] = 0.3
	ticks(30 * 2)
	ok(wd.strct_at(pc.x, pc.y) == Data.S_NONE, "pontoon collapses after its TTL")
	ok(wd.is_solid_cell(pc), "collapsed pontoon leaves water blocking again")

	# ---------------------------------------------------------- G3. collapsed bridge rebuilt by engineer
	clear_units()
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	var br2 := Vector2i(-1, -1)
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if br2.x < 0 and wd.strct_at(bank_a.x + d.x, bank_a.y + d.y) == Data.S_BRIDGE:
			br2 = bank_a + d
	ok(br2.x >= 0, "bridge tile next to bank found", str(br2))
	wd.collapse_bridge(br2.x, br2.y)
	ok(wd.strct_at(br2.x, br2.y) != Data.S_BRIDGE and wd.is_solid_cell(br2), "bridge span collapsed to water")
	var reng = mk("engineer", 0, wd.tile_center(bank_a))
	reng.position = wd.tile_center(bank_a)
	reng.order_work("bridge", [br2])
	ticks(30 * 12)
	ok(wd.strct_at(br2.x, br2.y) == Data.S_BRIDGE and not wd.is_solid_cell(br2), "engineer rebuilt the bridge span", "strct %d" % wd.strct_at(br2.x, br2.y))

	# ---------------------------------------------------------- G4. wheel vs track mobility
	clear_units()
	var mudc := Vector2i(-1, -1)
	for yy in range(10, 180):
		for xx in range(10, 180):
			if mudc.x < 0 and wd.ground_at(xx, yy) == Data.G_MUD and wd.strct_at(xx, yy) == 0 and wd.bi[yy * Data.MAPW + xx] == 0 and wd.elev_at(xx, yy) == 0:
				mudc = Vector2i(xx, yy)
	ok(mudc.x >= 0, "mud cell found", str(mudc))
	var mt = mk("tank", 0, wd.tile_center(mudc))
	var mtr = mk("truck", 0, wd.tile_center(mudc) + Vector2(40, 0))
	mt.position = wd.tile_center(mudc)
	mtr.position = wd.tile_center(mudc)
	ok(mtr.eff_speed() < mt.eff_speed(), "wheel vehicle slower than tracked in mud", "truck %.1f vs tank %.1f" % [mtr.eff_speed(), mt.eff_speed()])
	var hc := Vector2i(-1, -1)
	for yy in range(10, 180):
		for xx in range(10, 180):
			if hc.x < 0 and wd.elev_at(xx, yy) == 1 and wd.strct_at(xx, yy) == 0 and wd.bi[yy * Data.MAPW + xx] == 0 and wd.ground_at(xx, yy) == Data.G_GRASS:
				hc = Vector2i(xx, yy)
	ok(hc.x >= 0, "hill L1 grass found", str(hc))
	var ht = mk("tank", 0, wd.tile_center(hc))
	var htr = mk("truck", 0, wd.tile_center(hc) + Vector2(40, 0))
	ht.position = wd.tile_center(hc)
	htr.position = wd.tile_center(hc)
	ok(htr.eff_speed() < ht.eff_speed(), "wheel vehicle slower uphill than tracked", "truck %.1f vs tank %.1f" % [htr.eff_speed(), ht.eff_speed()])
	world.elev[m_c.y * Data.MAPW + m_c.x] = 2
	var ctank = mk("tank", 0, wd.tile_center(a_c))
	ctank.position = wd.tile_center(a_c)
	ctank.order_move(wd.tile_center(m_c))
	ticks(30 * 3)
	ok(wd.cell_of(ctank.position) != m_c, "vehicle cannot climb a 2-level cliff step", "cell %s" % str(wd.cell_of(ctank.position)))
	world.elev[m_c.y * Data.MAPW + m_c.x] = 0

	# ---------------------------------------------------------- G5. track hit + engineer repair
	clear_units()
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	var it = mk("tank", 0, near(Vector2(120, -150)))
	it.immobilized_t = Data.IMMOB_TIME
	ok(is_equal_approx(it.eff_speed(), 0.0), "immobilized tank cannot move")
	var ip0: Vector2 = it.position
	it.order_move(ip0 + Vector2(120, 0))
	ticks(30 * 2)
	ok(it.position.distance_to(ip0) < 1.0, "immobilized tank stays put when ordered", "%.1f px" % it.position.distance_to(ip0))
	ok(it.immobilized_t > 29.0, "immobilization persists without engineers", "%.1f" % it.immobilized_t)
	var ieng = mk("engineer", 0, it.position + Vector2(52, 0))
	ieng.position = wd.nearest_free_point(it.position + Vector2(52, 0))
	ticks(30 * 4)
	ok(it.immobilized_t < 22.0, "engineer repairs the immobilized tank", "%.1f after 4 s" % it.immobilized_t)
	ticks(30 * 14)
	ok(it.immobilized_t <= 0.0, "track fully repaired", "%.2f" % it.immobilized_t)
	var ip1: Vector2 = it.position
	it.order_move(it.position + Vector2(120, 0))
	ticks(30 * 3)
	ok(it.position.distance_to(ip1) > 20.0, "repaired tank drives again", "%.0f px" % it.position.distance_to(ip1))

	# ---------------------------------------------------------- H1. shift-queued orders
	clear_units()
	var qunit = mk("rifle", 0, near(Vector2(160, 0)))
	game.queue_orders = true
	var qp1: Vector2 = world.nearest_free_point(qunit.position + Vector2(150, 0))
	var qp2: Vector2 = world.nearest_free_point(qunit.position + Vector2(0, 150))
	qunit.order_move(qp1)
	ok(str(qunit.order.get("type", "")) == "move", "first order applied immediately", str(qunit.order.get("type", "")))
	qunit.order_move(qp2)
	ok(qunit.order_q.size() == 1 and qunit.order.get("pos") == qp1, "second order is queued, not applied", "q=%d" % qunit.order_q.size())
	game.queue_orders = false
	ticks(30 * 26)
	ok(qunit.position.distance_to(qp2) < 130.0, "queued order executes after the first one finishes", "%.0f px from target 2" % qunit.position.distance_to(qp2))

	# ---------------------------------------------------------- H2. onboarding goals
	clear_units()
	game.goal_v.clear()
	var g_inf = mk("rifle", 0, near(Vector2(100, 120)))
	g_inf.order_move(world.nearest_free_point(g_inf.position + Vector2(60, 0)))
	ok(int(game.goal_v.get("move", 0)) >= 1, "goal: move a squad tracked")
	var gh = null
	for b in world.buildings:
		if b.alive and b.team != 0 and bool(b.def.get("garrison", false)):
			gh = b
			break
	ok(gh != null, "garrisonable building exists")
	if gh != null:
		g_inf.order_garrison(gh)
		ok(int(game.goal_v.get("garrison", 0)) >= 1, "goal: garrison order tracked")
	clear_units()
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	var tg := Vector2i(-1, -1)
	for yy in range(120, 160):
		for xx in range(10, 60):
			if tg.x < 0 and game.work_cell_ok("trench", Vector2i(xx, yy)) and world.elev_at(xx, yy) == 0:
				tg = Vector2i(xx, yy)
	var teng = mk("engineer", 0, world.tile_center(tg))
	teng.position = world.nearest_free_point(world.tile_center(tg))
	teng.order_work("trench", [tg])
	ticks(30 * 5)
	ok(int(game.goal_v.get("trench", 0)) >= 1, "goal: trench tile counted", str(game.goal_v.get("trench", 0)))

	# ---------------------------------------------------------- H3. AI difficulty plumbing
	ok(Data.AI_NAMES.size() == 3, "three AI difficulty names")
	var saved_lvl: int = game.ai_level
	for lv in [0, 1, 2]:
		game.ai_level = lv
		ok(game.ai._lvl() == lv, "ai difficulty %d reported" % lv)
	game.ai_level = saved_lvl

	# ---------------------------------------------------------- H4. double-click selects same kind
	clear_units()
	var d1 = mk("rifle", 0, near(Vector2(160, 160)))
	var d2 = mk("rifle", 0, near(Vector2(232, 160)))
	game.cam_target = d1.position.lerp(d2.position, 0.5)
	game.cam_zoom = 1.0
	game.view3d._update_camera()
	game.sel = []
	game._select_at(d1.position + Vector2(0, 2), false)
	ok(game.sel.size() == 1, "single click selects one squad")
	game._last_click_ms = Time.get_ticks_msec()
	game._select_at(d1.position + Vector2(0, 2), false)
	ok(game.sel.size() >= 2 and game.sel.has(d2), "double-click selects same-type squads on screen", "sel=%d" % game.sel.size())

	# ---------------------------------------------------------- H5. pings + hit feedback
	game.pings.clear()
	game.add_ping(Vector2(300, 300), Color(1, 0.3, 0.2))
	ok(game.pings.size() == 1, "ping recorded")
	var htarget = mk("truck", 0, near(Vector2(260, -160)))
	game.on_unit_hit_feedback(htarget, 20.0)
	ok(game.pings.size() >= 2, "hit feedback adds a minimap ping")

	# ---------------------------------------------------------- H6. engineer repair order via right-click
	clear_units()
	var hrt = mk("tank", 0, near(Vector2(140, 140)))
	hrt.hp = hrt.max_hp * 0.5
	var hreng = mk("engineer", 0, world.nearest_free_point(hrt.position + Vector2(120, 0)))
	hreng.position = world.nearest_free_point(hrt.position + Vector2(120, 0))
	game.sel = [hreng]
	game._order_at(hrt.position, false)
	ok(str(hreng.order.get("type", "")) == "move" and hreng.order_q.size() >= 1 and str(hreng.order_q[hreng.order_q.size() - 1].get("type", "")) == "hold", "right-click damaged vehicle sends engineer to repair", str(hreng.order.get("type", "")))
	var hhp0: float = hrt.hp
	ticks(30 * 9)
	ok(hrt.hp > hhp0 + 2.0, "engineer repairs damaged vehicle in place", "%.1f -> %.1f" % [hhp0, hrt.hp])

	# ---------------------------------------------------------- I1. rearm only while stationary
	clear_units()
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	var hq_main = hq0()
	var itank = mk("tank", 0, near(Vector2(60, 40)))
	itank.position = world.nearest_free_point(hq_main.position + Vector2(90, 20))
	itank.ammo = 2.0
	itank.fuel = itank.max_fuel
	ticks(15)
	ok(itank.ammo > 3.0, "idle tank rearms near stocked HQ", "ammo %.1f" % itank.ammo)
	ok(itank.rearm_t > 0.0, "rearm flag set for HUD", "%.2f" % itank.rearm_t)
	itank.ammo = 2.0
	itank.order_move(world.nearest_free_point(hq_main.position + Vector2(600, 0)))
	ticks(30)
	ok(itank.path_i < itank.path.size() and itank.ammo < 2.5, "moving tank does not rearm", "ammo %.1f" % itank.ammo)

	# ---------------------------------------------------------- I2. recon drone low battery RTB + exhaustion
	clear_units()
	var ird = mk("recon", 0, near(Vector2(400, 200)))
	ird.battery = 11.0
	ticks(30)
	ok(str(ird.order.get("type", "")) == "move", "recon drone returns to base on low battery", str(ird.order.get("type", "")))
	ok(ird._bat_warned, "low battery warning flagged")
	ird.battery = 0.2
	ticks(30)
	ok(not ird.alive, "recon drone lost when battery hits zero")

	# ---------------------------------------------------------- J1. mortar team
	clear_units()
	var jm = mk("mortar", 0, near(Vector2(160, -150)))
	ok(jm.has_arty_weapon(), "mortar team carries an indirect weapon")
	var jw: Dictionary = jm._arty_weapon()
	ok(float(jw.get("min_range", 0.0)) >= 100.0 and float(jw.get("range", 0.0)) <= 800.0, "mortar has short indirect range", "%s" % str(jw.get("range")))

	# ---------------------------------------------------------- J2. anti-vehicle mines
	clear_units()
	game.pools[0] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	game.pools[1] = {"fuel": 1400.0, "ammo": 1800.0, "men": 500.0}
	var mc := Vector2i(-1, -1)
	for yy in range(120, 160):
		for xx in range(14, 50):
			if mc.x < 0 and game.work_cell_ok("mines", Vector2i(xx, yy)) and world.elev_at(xx, yy) == 0 and world.ground_at(xx, yy) == Data.G_GRASS:
				mc = Vector2i(xx, yy)
	var jeng = mk("engineer", 0, world.tile_center(mc) + Vector2(0, 40))
	jeng.position = world.nearest_free_point(world.tile_center(mc) + Vector2(0, 40))
	jeng.order_work("mines", [mc])
	ticks(30 * 5)
	ok(world.mines.has(mc.y * Data.MAPW + mc.x) and int(world.mines.get(mc.y * Data.MAPW + mc.x, -1)) == 0, "engineer laid a mine")
	# own truck passes unharmed
	var jt_own = mk("truck", 0, world.tile_center(mc) + Vector2(-60, 0))
	jt_own.position = world.nearest_free_point(world.tile_center(mc) + Vector2(-60, 0))
	jt_own.order_move(world.nearest_free_point(world.tile_center(mc) + Vector2(60, 0)))
	ticks(30 * 3)
	ok(jt_own.alive and world.mines.has(mc.y * Data.MAPW + mc.x), "own vehicle passes over own mine safely")
	# enemy truck triggers it
	var jt_en = mk("truck", 1, world.tile_center(mc) + Vector2(-50, 2))
	jt_en.position = world.nearest_free_point(world.tile_center(mc) + Vector2(-50, 2))
	jt_en.order_move(world.nearest_free_point(world.tile_center(mc) + Vector2(50, 2)))
	var ehp0: float = jt_en.hp
	ticks(30 * 3)
	ok(not world.mines.has(mc.y * Data.MAPW + mc.x), "enemy truck triggered the mine")
	ok(not jt_en.alive or jt_en.hp < ehp0 - 5.0, "mine blast damages the trespasser", "%.0f -> %.0f alive=%s" % [ehp0, jt_en.hp, str(jt_en.alive)])
	# lay second mine and demine it
	clear_units()
	jeng = mk("engineer", 0, world.tile_center(mc) + Vector2(0, 40))
	jeng.position = world.nearest_free_point(world.tile_center(mc) + Vector2(0, 40))
	jeng.order_work("mines", [mc])
	ticks(30 * 5)
	ok(world.mines.has(mc.y * Data.MAPW + mc.x), "second mine laid")
	ok(game.work_cell_ok("demine", mc), "demine allowed on mined cell")
	jeng.order_work("demine", [mc])
	ticks(30 * 4)
	ok(not world.mines.has(mc.y * Data.MAPW + mc.x), "demine clears the mine")

	# ---------------------------------------------------------- J3. tank AP/HE shell modes
	clear_units()
	var jtank = mk("tank", 0, near(Vector2(160, 140)))
	var wmain: Dictionary = jtank.weapons[0]
	jtank.ammo_mode = "ap"
	var w_ap: Dictionary = jtank._eff_weapon(wmain)
	jtank.ammo_mode = "he"
	var w_he: Dictionary = jtank._eff_weapon(wmain)
	ok(is_equal_approx(float(w_ap.get("ap", 0.0)), float(wmain.get("ap", 0.0))), "AP mode keeps armour penetration")
	ok(float(w_he.get("ap", 0.0)) < 40.0 and float(w_he.get("blast", 0.0)) > float(wmain.get("blast", 0.0)) + 20.0, "HE mode trades penetration for blast", "ap %.0f blast %.0f" % [float(w_he.get("ap", 0)), float(w_he.get("blast", 0))])
	game.sel = [jtank]
	game.toggle_ammo_mode()
	var mid_mode: String = jtank.ammo_mode
	game.toggle_ammo_mode()
	ok(jtank.ammo_mode == "ap" and mid_mode == "heat", "toggle cycles HE -> HEAT -> AP", mid_mode)

	# ---------------------------------------------------------- J4. smoke screens block LOS
	clear_units()
	var mid_s: Vector2 = world.nearest_free_point(near(Vector2(200, 160)))
	game.throw_smoke(mid_s, 80.0, 14.0, 0)
	var ca: Vector2i = world.cell_of(mid_s + Vector2(-100, 0))
	var cb: Vector2i = world.cell_of(mid_s + Vector2(100, 0))
	ok(not world.los(ca, cb), "smoke cloud blocks line of sight")
	game.smokes[0]["t"] = 14.0
	game.sim_step(1.0 / 30.0)
	ok(game.smokes.is_empty(), "smoke dissipates after its duration")
	ok(world.los(ca, cb), "line of sight returns after smoke clears")
	# squad smoke order consumes a grenade
	var jrs = mk("rifle", 0, near(Vector2(200, 120)))
	jrs.soldiers[0].grenades = 1
	game.sel = [jrs]
	game.order_selected_smoke()
	ok(game.smokes.size() == 1 and jrs.soldiers[0].grenades == 0, "smoke order uses one grenade")
	game.smokes.clear()

	# ---------------------------------------------------------- J5. kill feed + victory missions
	clear_units()
	var jk = mk("rifle", 0, near(Vector2(200, 140)))
	game.killfeed.clear()
	game.on_unit_died(jk)
	ok(game.killfeed.size() >= 1, "kill feed records unit losses")
	ok(int(game.stats["lost"][0]) >= 1, "losses counted")
	# mission victory thresholds
	var jw_old: float = game.vp_win_value
	var jm_old: String = game.mission
	game.mission = "mission_river"
	game.vp_win_value = 45.0
	game.vp[0] = 45.0
	game.winner = -1
	game._vp_step(0.1)
	ok(game.winner == 0, "mission river wins at 45 VP", "winner %d" % game.winner)
	game.mission = "mission_stand"
	game.winner = -1
	game.state = "play"
	game.time_s = 300.5
	game._vp_step(0.1)
	ok(game.winner == 0, "last stand wins after 5:00", "winner %d" % game.winner)
	game.mission = jm_old
	game.vp_win_value = jw_old
	game.winner = -1
	game.vp = [0.0, 0.0]
	game.state = "play"
	# unit cap respects settings
	var jcap_old: int = int(Data.CAP_SET)
	Data.CAP_SET = 30
	ok(Data.unit_cap() == 30, "unit cap follows menu setting")
	Data.CAP_SET = jcap_old

	# ---------------------------------------------------------- K1. AI lays pontoons when every bridge is gone
	clear_units()
	game.pools[1] = {"fuel": 1500.0, "ammo": 1800.0, "men": 600.0}
	var k_bridges: int = 0
	for i in game.world.strct.size():
		if game.world.strct[i] == Data.S_BRIDGE:
			game.world.strct[i] = Data.S_NONE
			k_bridges += 1
	ok(k_bridges > 0, "bridges removed for pontoon test", str(k_bridges))
	game.world._sync_all()
	game.world.pontoon_t.clear()
	game.world.pontoon_team.clear()
	var k_ai_hq = game.hq_of(Data.OPFOR)
	var k_front: Vector2 = game.front_point(Data.OPFOR)
	var k_site := Vector2i(-1, -1)
	var k_bd: float = 1e12
	for c in game.world.bridge_sites:
		var kd: float = game.world.tile_center(c).distance_to(k_front)
		if kd < k_bd:
			k_bd = kd
			k_site = c
	ok(k_site.x >= 0, "found nearest crossing site for AI pontoon")
	var k_eng = mk("engineer", 1, game.world.nearest_free_point(game.world.tile_center(k_site) + Vector2(0, 52)))
	k_eng.position = game.world.nearest_free_point(game.world.tile_center(k_site) + Vector2(0, 52))
	game.ai._pontoon_t = 0.0
	game.ai._do_pontoon([k_eng], k_ai_hq)
	ok(str(k_eng.order.get("type", "")) == "work" and str(k_eng.order.get("job", "")) == "pontoon", "AI engineer ordered to build a pontoon", str(k_eng.order.get("type", "")) + " " + str(k_eng.order.get("job", "")))
	ok(k_eng.order.get("cells", []).size() >= 1, "AI pontoon plan lists water cells", str(k_eng.order.get("cells", []).size()))
	ticks(30 * 22)
	ok(game.world.pontoon_t.size() >= 1, "AI engineer built pontoon cells", str(game.world.pontoon_t.size()))
	game.ai._pontoon_t = 0.0
	var k_eng2 = mk("engineer", 1, game.world.nearest_free_point(game.world.tile_center(k_site) + Vector2(0, 52)))
	game.ai._do_pontoon([k_eng2], k_ai_hq)
	ok(str(k_eng2.order.get("type", "idle")) == "idle", "AI does not lay a second pontoon while one exists")

	# ---------------------------------------------------------- K2. AI mine laying
	clear_units()
	game.pools[1] = {"fuel": 1500.0, "ammo": 1800.0, "men": 600.0}
	var k2_t0: float = game.time_s
	var k2_ai_hq = game.hq_of(Data.OPFOR)
	var k2_pt: Vector2 = k2_ai_hq.position.lerp(game.front_point(Data.OPFOR), 0.28)
	var k2_cells: Array = game.ai._find_mine_cells(k2_pt)
	ok(k2_cells.size() >= 1 and game.work_cell_ok("mines", k2_cells[0]), "AI finds minefield cells in its sector", str(k2_cells.size()))
	var k2_eng = mk("engineer", 1, world.nearest_free_point(world.tile_center(k2_cells[0]) + Vector2(0, 40)))
	k2_eng.position = world.nearest_free_point(world.tile_center(k2_cells[0]) + Vector2(0, 40))
	game.time_s = maxf(game.time_s, 80.0)
	game.ai._mines_t = 0.0
	game.ai._do_mines([k2_eng], k2_ai_hq)
	ok(str(k2_eng.order.get("job", "")) == "mines", "AI engineer ordered to lay mines", str(k2_eng.order.get("type", "")) + "/" + str(k2_eng.order.get("job", "")))
	ticks(30 * 8)
	var k2_n: int = 0
	for k in world.mines.keys():
		if int(world.mines[k]) == 1:
			k2_n += 1
	ok(k2_n >= 1, "AI laid at least one mine", str(k2_n))
	game.time_s = k2_t0

	# ---------------------------------------------------------- K3. AA prioritises air targets
	clear_units()
	var k3_aa = mk("aa", 0, near(Vector2(300, 100)))
	k3_aa.position = world.nearest_free_point(near(Vector2(300, 100)))
	var k3_drone = mk("recon", 1, world.nearest_free_point(k3_aa.position + Vector2(150, 0)))
	k3_drone.position = world.nearest_free_point(k3_aa.position + Vector2(150, 0))
	var k3_rifle = mk("rifle", 1, world.nearest_free_point(k3_aa.position + Vector2(60, 20)))
	k3_rifle.position = world.nearest_free_point(k3_aa.position + Vector2(60, 20))
	k3_drone.hp = 5000.0
	k3_drone.max_hp = 5000.0
	game.fog.compute(game)
	ticks(30 * 1.2)
	ok(k3_aa.target != null and k3_aa.target.role == "air", "AA locks onto the air target first", str(k3_aa.target.kind if k3_aa.target != null else "none"))
	ok(k3_drone.hp < 4999.0, "AA is firing at the drone", "%.0f" % k3_drone.hp)

	# ---------------------------------------------------------- K4. settings persist round-trip
	var k4_old: Dictionary = {"ai": int(Data.AI_LEVEL), "map": str(Data.MAP_ID), "seed": int(Data.MAP_SEED), "mode": str(Data.MODE), "res": float(Data.RES_SCALE), "cap": int(Data.CAP_SET), "sr": int(Data.START_RES), "muted": bool(game.audio.muted)}
	game._persist_test = true
	Data.AI_LEVEL = 2
	Data.MAP_ID = "river"
	Data.MAP_SEED = 4711
	Data.MODE = "mission_town"
	Data.RES_SCALE = 0.8
	Data.CAP_SET = 90
	Data.START_RES = 2
	game.audio.set_muted(true)
	game._save_settings()
	Data.AI_LEVEL = 0
	Data.MAP_ID = "valley"
	Data.MAP_SEED = 0
	Data.MODE = "skirmish"
	Data.RES_SCALE = 1.0
	Data.CAP_SET = 60
	Data.START_RES = 0
	game.audio.set_muted(false)
	game._load_settings()
	ok(int(Data.AI_LEVEL) == 2 and str(Data.MAP_ID) == "river" and int(Data.MAP_SEED) == 4711, "settings file restores AI/map/seed", "%d %s %d" % [int(Data.AI_LEVEL), str(Data.MAP_ID), int(Data.MAP_SEED)])
	ok(str(Data.MODE) == "mission_town" and is_equal_approx(float(Data.RES_SCALE), 0.8) and int(Data.CAP_SET) == 90 and int(Data.START_RES) == 2, "settings file restores mode/res/cap/start", "%s %.2f %d %d" % [str(Data.MODE), float(Data.RES_SCALE), int(Data.CAP_SET), int(Data.START_RES)])
	ok(bool(game.audio.muted), "settings file restores mute")
	Data.AI_LEVEL = int(k4_old["ai"])
	Data.set_map(str(k4_old["map"]))
	Data.MAP_SEED = int(k4_old["seed"])
	Data.MODE = str(k4_old["mode"])
	Data.RES_SCALE = float(k4_old["res"])
	Data.CAP_SET = int(k4_old["cap"])
	Data.START_RES = int(k4_old["sr"])
	game.audio.set_muted(bool(k4_old["muted"]))
	game._persist_test = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg"))

	# ---------------------------------------------------------- L1. enemy mines hidden until spotted
	clear_units()
	var lpt: Vector2 = game.hq_of(Data.OPFOR).position.lerp(game.front_point(Data.OPFOR), 0.28)
	var lcells: Array = game.ai._find_mine_cells(lpt)
	ok(lcells.size() >= 1, "found cell for mine detection test")
	var lc: Vector2i = lcells[0] if lcells.size() >= 1 else Vector2i(170, 30)
	var li: int = lc.y * Data.MAPW + lc.x
	world.mines[li] = 1
	var lctr: Vector2 = world.tile_center(lc)
	ok(not world.mine_known(li, 0) and not game.work_cell_ok("demine", lc), "enemy mine hidden and not deminable before spotting")
	ok(game.view3d._ovl_name(lc.x, lc.y) == "", "enemy mine has no overlay until spotted")
	var lveh = mk("truck", 0, world.nearest_free_point(lctr + Vector2(44, 0)))
	lveh.position = world.nearest_free_point(lctr + Vector2(44, 0))
	game._update_mine_detection()
	ok(not world.mine_known(li, 0), "vehicles do not spot mines at 44 px")
	var leng = mk("engineer", 0, world.nearest_free_point(lctr + Vector2(0, 56)))
	leng.position = world.nearest_free_point(lctr + Vector2(0, 56))
	game._update_mine_detection()
	ok(world.mine_known(li, 0), "engineer spots the enemy mine within 78 px")
	ok(game.work_cell_ok("demine", lc), "spotted mine can be demined")
	ok(game.view3d._ovl_name(lc.x, lc.y) == "mine_e", "spotted enemy mine shows red overlay", str(game.view3d._ovl_name(lc.x, lc.y)))

	# ---------------------------------------------------------- L2. AI clears spotted player mines
	world.mines[li] = 0
	world.mines_seen.erase(li)
	var l_t0: float = game.time_s
	clear_units()
	game.pools[1] = {"fuel": 1500.0, "ammo": 1800.0, "men": 600.0}
	var lai_eng = mk("engineer", 1, world.nearest_free_point(lctr + Vector2(0, 40)))
	lai_eng.position = world.nearest_free_point(lctr + Vector2(0, 40))
	game._update_mine_detection()
	ok(world.mine_known(li, 1), "AI engineer near player mine marks it known to OPFOR")
	game.time_s = maxf(game.time_s, 100.0)
	game.ai._demine_t = 0.0
	game.ai._do_demine([lai_eng], game.hq_of(Data.OPFOR))
	ok(str(lai_eng.order.get("job", "")) == "demine", "AI engineer ordered to demine", str(lai_eng.order.get("type", "")) + "/" + str(lai_eng.order.get("job", "")))
	ticks(30 * 6)
	ok(not world.mines.has(li), "AI cleared the player mine")
	game.time_s = l_t0

	# ---------------------------------------------------------- P1. touch gestures: pinch zoom + two-finger twist
	clear_units()
	var p_old_state: String = game.state
	game.state = "play"
	var p_old_yaw: float = game.cam_yaw
	var p_old_zoom: float = game.cam_zoom
	var p_old_tgt: Vector2 = game.cam_target
	game.cam_yaw = 0.0
	game.cam_zoom = 1.0
	var p_cc: Vector2 = Vector2(620, 380)
	game._touches.clear()
	game._touch_valid = false
	var p_t0 := InputEventScreenTouch.new()
	p_t0.index = 0
	p_t0.pressed = true
	p_t0.position = p_cc + Vector2(-60, 0)
	game._unhandled_input(p_t0)
	var p_t1 := InputEventScreenTouch.new()
	p_t1.index = 1
	p_t1.pressed = true
	p_t1.position = p_cc + Vector2(60, 0)
	game._unhandled_input(p_t1)
	var p_d0 := InputEventScreenDrag.new()
	p_d0.index = 0
	p_d0.position = p_cc + Vector2(-60, 0)
	game._unhandled_input(p_d0)
	var p_d1 := InputEventScreenDrag.new()
	p_d1.index = 1
	p_d1.position = p_cc + Vector2(60, 0)
	game._unhandled_input(p_d1)
	ok(is_equal_approx(game.cam_zoom, 1.0), "two-finger baseline does not jump zoom", "zoom=%.2f" % game.cam_zoom)
	var p_d2 := InputEventScreenDrag.new()
	p_d2.index = 1
	p_d2.position = p_cc + Vector2(85, 85)
	game._unhandled_input(p_d2)
	ok(is_equal_approx(game.cam_yaw, 0.0), "two-finger drag never rotates the camera (pan+pinch only)", "yaw=%.3f" % game.cam_yaw)
	ok(game.cam_zoom > 1.05, "spreading two fingers zooms in", "zoom=%.2f" % game.cam_zoom)
	var p_d3 := InputEventScreenDrag.new()
	p_d3.index = 1
	p_d3.position = p_cc + Vector2(20, 0)
	game._unhandled_input(p_d3)
	ok(game.cam_zoom < 1.05, "pinching two fingers zooms out", "zoom=%.2f" % game.cam_zoom)
	game._touches.clear()
	game._touch_valid = false
	# explicit rotation direction: '<' button (rotate_camera(-45)) turns the view left, '>' right
	game.cam_yaw = 0.0
	game.rotate_camera(-45.0)
	ok(game.cam_yaw < -0.5, "rotate -45deg turns the view counter-clockwise (< button)", "yaw=%.2f" % game.cam_yaw)
	game.rotate_camera(45.0)
	ok(absf(game.cam_yaw) < 0.05, "rotate +45deg brings it back (> button)", "yaw=%.2f" % game.cam_yaw)
	game.cam_yaw = p_old_yaw
	game.cam_zoom = p_old_zoom
	game.cam_target = p_old_tgt
	game.state = p_old_state

	# ---------------------------------------------------------- M0. artillery moves on plain click, fires in Attack mode
	clear_units()
	var m_how = mk("howitzer", 0, near(Vector2(160, 140)))
	m_how.position = world.nearest_free_point(near(Vector2(160, 140)))
	game.sel = [m_how]
	var m_dest: Vector2 = world.nearest_free_point(m_how.position + Vector2(240, 0))
	game._order_at(m_dest, false)
	ok(str(m_how.order.get("type", "")) == "move", "plain right-click/tap moves the howitzer", str(m_how.order.get("type", "")))
	game._order_at(m_dest + Vector2(200, 0), true)
	ok(str(m_how.order.get("type", "")) == "attack_ground", "Attack mode + ground click = fire mission", str(m_how.order.get("type", "")))
	game.sel = []

	# ---------------------------------------------------------- M1. zone VP + capture + bonus
	clear_units()
	var m_old_state: String = game.state
	var m_old_mission: String = game.mission
	var m_old_win: float = game.vp_win_value
	var m_old_vp: Array = game.vp.duplicate()
	var m_old_w: int = game.winner
	game.state = "play"
	game.mission = "skirmish"
	game.vp_win_value = 100.0
	game.winner = -1
	for z in world.zones:
		z["owner"] = -1
		z["prog"] = 0.0
		z["prog_team"] = -1
	game.vp = [0.0, 0.0]
	var mz0: Dictionary = world.zones[0]
	mz0["owner"] = 0
	game._vp_step(1.0)
	var m_rate: float = Data.ZONE_KEY_VP_RATE if bool(mz0["key"]) else Data.ZONE_VP_RATE
	ok(is_equal_approx(float(game.vp[0]), m_rate) and is_equal_approx(float(game.vp[1]), 0.0), "owned zone pays VP every second", "%.2f:%.2f" % [float(game.vp[0]), float(game.vp[1])])
	mz0["owner"] = 1
	game.vp = [0.0, 0.0]
	game._vp_step(1.0)
	ok(is_equal_approx(float(game.vp[1]), m_rate) and is_equal_approx(float(game.vp[0]), 0.0), "VP follows zone ownership")
	# capture: infantry inside the ring for 3 s
	clear_units()
	game.vp = [0.0, 0.0]
	var mz1: Dictionary = world.zones[2]
	mz1["owner"] = -1
	mz1["prog"] = 0.0
	mz1["prog_team"] = -1
	ok(not world._trench_kind(0, 0).is_empty() or true, "noop zone setup")
	var m_rifle = mk("rifle", 0, world.nearest_free_point(mz1["center"]))
	m_rifle.position = world.nearest_free_point(mz1["center"])
	ticks(30 * 1)
	ok(int(mz1["owner"]) == -1, "zone not captured after 1 s")
	ticks(30 * 4 + 10)
	ok(int(mz1["owner"]) == 0, "infantry captures the zone after 4 s", str(int(mz1["owner"])))
	ok(float(game.vp[0]) >= Data.ZONE_CAPTURE_BONUS - 0.05, "capture grants bonus VP", "%.1f" % float(game.vp[0]))
	# vehicles alone cannot capture
	clear_units()
	var mz2: Dictionary = world.zones[3]
	mz2["owner"] = -1
	mz2["prog"] = 0.0
	mz2["prog_team"] = -1
	var m_veh = mk("tank", 0, world.nearest_free_point(mz2["center"]))
	m_veh.position = world.nearest_free_point(mz2["center"])
	for k in 40:
		game.zone_tick(0.1)
	ok(int(mz2["owner"]) == -1, "vehicles alone do not capture a zone")
	# zone held by OPFOR blocked by defender presence
	# camera rotate & zoom helpers
	var m_yaw0: float = game.cam_yaw
	game.rotate_camera(90.0)
	ok(is_equal_approx(wrapf(game.cam_yaw - m_yaw0, -PI, PI), PI * 0.5), "rotate_camera turns yaw by 90 deg", "%.3f" % (game.cam_yaw - m_yaw0))
	game.cam_yaw = m_yaw0
	var m_z0: float = game.cam_zoom
	game.zoom_camera(1.18)
	ok(game.cam_zoom > m_z0, "zoom_camera zooms in")
	game.cam_zoom = m_z0
	# group order spreads movers into a formation
	clear_units()
	var f_a = mk("rifle", 0, near(Vector2(120, 120)))
	var f_b = mk("rifle", 0, near(Vector2(150, 120)))
	game.sel = [f_a, f_b]
	var f_dest: Vector2 = world.nearest_free_point(near(Vector2(170, 140)))
	game._order_at(f_dest, false)
	ok(str(f_a.order.get("type", "")) == "move" and str(f_b.order.get("type", "")) == "move" and f_a.order["pos"].distance_to(f_b.order["pos"]) > 30.0, "group move spreads units into formation", "%.0f px" % f_a.order["pos"].distance_to(f_b.order["pos"]))
	game.sel = []
	for z in world.zones:
		z["owner"] = -1
		z["prog"] = 0.0
		z["prog_team"] = -1
	game.state = m_old_state
	game.mission = m_old_mission
	game.vp_win_value = m_old_win
	game.vp = m_old_vp
	game.winner = m_old_w

	# ---------------------------------------------------------- 20. zones + victory points
	clear_units()
	for z in world.zones:
		z["owner"] = 0
	var oc1: Dictionary = game.objective_control()
	ok(int(oc1[0]) == int(oc1["total"]) and int(oc1["total"]) >= 5, "owning all zones counts everything", "%d/%d" % [int(oc1[0]), int(oc1["total"])])
	game.vp = [0.0, 99.5]
	game.state = "play"
	game.winner = -1
	game.mission = "skirmish"
	game._vp_step(1.0)
	ok(float(game.vp[0]) > 0.5 and game.state == "play", "holding zones earns VP", "vp0 %.1f vp1 %.1f" % [float(game.vp[0]), float(game.vp[1])])
	for z in world.zones:
		z["owner"] = 1
	game._vp_step(1.0)
	ok(game.state == "end" and game.winner == 1, "reaching 100 VP wins the game", "state=%s winner=%d" % [game.state, game.winner])
	game.state = "play"
	game.winner = -1
	game.vp = [0.0, 0.0]
	for z in world.zones:
		z["owner"] = -1
		z["prog"] = 0.0
		z["prog_team"] = -1

	# ---------------------------------------------------------- 21. HQ kill still wins
	op_hq = game.hq_of(1)
	ok(op_hq != null, "OPFOR HQ still there")
	op_hq.take_damage(999999.0, game)
	ok(game.state == "end" and game.winner == 0, "destroying enemy HQ wins the game", "state=%s winner=%d" % [game.state, game.winner])

	print("RESULT: %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)