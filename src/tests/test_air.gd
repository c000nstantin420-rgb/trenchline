extends SceneTree
## Wave 6 P19: airfield gate/crew/fuel, heli/jet strike, transport drop, medevac, recon intel & fog, CAP, MANPADS AA vs rifle immunity.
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

func clear_units(game) -> void:
	for u in game.units.duplicate():
		u.alive = false
		game.units.erase(u)
		u.free()
	game.soldiers.clear()
	game._sgrid.clear()
	game.projectiles.clear()
	game.arty_shells.clear()
	if game.terrain != null:
		game.terrain.fire_t.clear()
		game.terrain.gas_clouds.clear()
		game.terrain._spread_acc = 0.0
		game.terrain._dmg_acc = 0.0
	game.sel = []

func build_near(w, kind: String, team: int, center: Vector2, rr: int = 26):
	var c0: Vector2i = w.cell_of(center)
	for d in range(0, rr + 1):
		for dy in range(-d, d + 1):
			for dx in range(-d, d + 1):
				if absi(dx) != d and absi(dy) != d:
					continue
				var cc := Vector2i(c0.x + dx, c0.y + dy)
				if w.can_place(kind, cc.x, cc.y):
					return w.add_building(kind, cc.x, cc.y, team)
	return null

func _run() -> void:
	Data.set_map("valley")
	Data.MAP_ID = "valley"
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
	var air = game.air
	var hq = game.hq_of(0)
	ok(air != null and game.mods.has("air"), "air module registered")
	clear_units(game)
	game.pools[0]["fuel"] = 2000.0
	game.pools[0]["ammo"] = 2000.0
	game.pools[0]["men"] = 2000.0
	game.pools[0]["cash"] = 2000.0
	# ---- airfield gate: no airfield -> no aircraft queue
	ok(not game.queue_build(0, "heli_atk", true), "heli queue blocked without airfield")
	ok(not game.queue_build(0, "jet_strike", true), "jet queue blocked without airfield/tech")
	var af = build_near(w, "airfield", 0, hq.position + Vector2(280.0, 90.0))
	ok(af != null, "airfield built (buildable)")
	ok(not game.queue_build(0, "jet_strike", true), "jet queue blocked without Air Superiority tech")
	ok(game.queue_build(0, "heli_atk", true), "heli can be queued with airfield")
	game.prod_queue[0].clear()
	game.prod_timer[0] = 0.0
	game.pools[0]["fuel"] = 2000.0
	game.pools[0]["ammo"] = 2000.0
	game.pools[0]["men"] = 2000.0
	game.pools[0]["cash"] = 2000.0
	game.tech.done[0]["air_superiority"] = true
	ok(game.queue_build(0, "jet_strike", true), "jet can be queued after Air Superiority")
	game.prod_queue[0].clear()
	game.prod_timer[0] = 0.0
	# ---- launch prerequisites: airfield + crew + fuel
	var hp1: Vector2 = w.nearest_free_point(af.position + Vector2(-80.0, 70.0))
	var heli = game.spawn_unit("heli_atk", 0, hp1)
	heli.position = hp1
	heli.order_hold()
	var tp: Vector2 = w.nearest_free_point(af.position + Vector2(340.0, 120.0))
	var truck = game.spawn_unit("truck", 1, tp)
	truck.position = tp
	ok(air.launch(0, heli, "STRIKE", {"pos": tp}).is_empty() and air.last_error.find("crew") >= 0, "launch blocked without ground crew", air.last_error)
	var cp: Vector2 = w.nearest_free_point(af.position + Vector2(75.0, 80.0))
	var crew = game.spawn_unit("rifle", 0, cp)
	crew.position = cp
	game.pools[0]["fuel"] = 1.0
	ok(air.launch(0, heli, "STRIKE", {"pos": tp}).is_empty(), "launch blocked without fuel")
	game.pools[0]["fuel"] = 2000.0
	game.pools[0]["ammo"] = 2000.0
	var f_before: float = float(game.pools[0]["fuel"])
	var fuel_before: float = float(heli.fuel)
	var op = air.launch(0, heli, "STRIKE", {"pos": tp})
	ok(not op.is_empty(), "heli strike mission launched", air.last_error)
	ok(air.strikes_warned == 1, "strike warning issued at launch")
	ok(float(game.pools[0]["fuel"]) < f_before and float(heli.fuel) < fuel_before, "launch consumes fuel")
	for i in 240:
		air.tick(0.1)
		if not truck.alive and air.ops.is_empty():
			break
	ok(not truck.alive, "helicopter strike kills target")
	ok(air.landed_refueled >= 1, "landing refuels aircraft from pool", str(air.landed_refueled))
	ok(is_equal_approx(float(heli.fuel), float(heli.max_fuel)), "aircraft fuel restored after landing", "%.1f/%.1f" % [float(heli.fuel), float(heli.max_fuel)])
	# ---- transport drop
	var ht = game.spawn_unit("heli_transport", 0, w.nearest_free_point(af.position + Vector2(-40.0, 90.0)))
	ht.position = game.world.nearest_free_point(af.position + Vector2(-40.0, 90.0))
	ht.order_hold()
	var cargo = game.spawn_unit("rifle", 0, w.nearest_free_point(af.position + Vector2(-95.0, 95.0)))
	cargo.position = w.nearest_free_point(af.position + Vector2(-95.0, 95.0))
	var dest: Vector2 = w.nearest_free_point(af.position + Vector2(460.0, -110.0))
	var base_cargo: Vector2 = cargo.position
	var mtr = air.launch(0, ht, "TRANSPORT", {"cargo": cargo, "pos": dest})
	ok(not mtr.is_empty(), "transport mission launched", air.last_error)
	ok(not cargo.alive, "cargo squad is in transit")
	for i in 260:
		air.tick(0.1)
		if air.transports_done >= 1 and cargo.alive:
			break
	ok(cargo.alive and cargo.position.distance_to(dest) < 70.0, "transport drops squad at destination", "%.0f px from dest" % cargo.position.distance_to(dest))
	ok(cargo.position.distance_to(base_cargo) > 250.0, "dropped squad moved far from pickup")
	for i in 300:
		air.tick(0.1)
		if air.unit_has_op(ht) == null:
			break
	# ---- medevac
	var ep: Vector2 = w.nearest_free_point(af.position + Vector2(-150.0, -40.0))
	var esq = game.spawn_unit("rifle", 0, ep)
	esq.position = ep
	var s0 = esq.soldiers[0]
	game.people.add_injury(s0, "bleed", 1.2)
	ok(float(s0.bleeding) > 0.0, "soldier is bleeding before medevac")
	var mev = air.launch(0, ht, "EVAC", {"target": esq})
	ok(not mev.is_empty(), "medevac mission launched", air.last_error)
	for i in 300:
		air.tick(0.1)
		if air.evac_saved >= 1:
			break
	ok(air.evac_saved >= 1, "medevac stabilizes wounded soldiers", str(air.evac_saved))
	ok(float(s0.bleeding) <= 0.0 and s0.injuries.is_empty(), "bleeding stopped and bleed injury removed")
	for i in 300:
		air.tick(0.1)
		if air.unit_has_op(ht) == null:
			break
	# ---- recon reveals fog + writes intel on enemy rear
	var rt: Vector2 = w.nearest_free_point(af.position + Vector2(780.0, 430.0))
	var rcell: Vector2i = w.cell_of(rt)
	var before_vis: int = int(game.fog.vis0[rcell.y * int(Data.MAPW) + rcell.x])
	var en = game.spawn_unit("tank", 1, rt)
	en.position = rt
	game.intel.reset()
	game.fog.compute(game)
	game.pools[0]["fuel"] = 2000.0
	game.pools[0]["ammo"] = 2000.0
	var mrc = air.launch(0, ht, "RECON", {"pos": rt})
	ok(not mrc.is_empty(), "recon mission launched", air.last_error)
	for i in 300:
		air.tick(0.1)
		var uo = air.unit_has_op(ht)
		if uo != null and str(uo["phase"]) == "return":
			break
	var uo2 = air.unit_has_op(ht)
	ok(uo2 == null or str(uo2["phase"]) == "return", "recon reached target and returns")
	ok(int(game.fog.vis0[rcell.y * int(Data.MAPW) + rcell.x]) != 0 and before_vis == 0, "recon reveals fog around target", "before %d" % before_vis)
	var got_recon: bool = false
	for rec in game.intel.contacts(0):
		if str(rec["kind"]) == "air_recon" and str(rec["src"]) == "air_recon":
			got_recon = true
	ok(got_recon, "recon adds IntelStore contacts for hidden enemy units")
	for i in 300:
		air.tick(0.1)
		if air.unit_has_op(ht) == null:
			break
	# ---- CAP intercepts enemy aircraft
	var jet = game.spawn_unit("jet_strike", 0, w.nearest_free_point(af.position + Vector2(-60.0, -100.0)))
	jet.position = w.nearest_free_point(af.position + Vector2(-60.0, -100.0))
	jet.order_hold()
	var cap_pt: Vector2 = w.nearest_free_point(af.position + Vector2(520.0, -240.0))
	var eh = game.spawn_unit("heli_atk", 1, cap_pt + Vector2(80.0, 0.0))
	eh.position = cap_pt + Vector2(80.0, 0.0)
	game.pools[0]["fuel"] = 2000.0
	game.pools[0]["ammo"] = 2000.0
	var mcap = air.launch(0, jet, "CAP", {"pos": cap_pt, "patrol": 3.0})
	ok(not mcap.is_empty(), "CAP mission launched with jet", air.last_error)
	for i in 300:
		air.tick(0.1)
		if not eh.alive:
			break
	ok(not eh.alive, "CAP jet shoots down enemy aircraft")
	air.reset()
	# ---- MANPADS hits helicopter; rifle cannot
	clear_units(game)
	var pp: Vector2 = w.nearest_free_point(Vector2(2400.0, 2400.0))
	var mp = game.spawn_unit("manpads", 0, pp)
	mp.position = pp
	var eh2p: Vector2 = w.nearest_free_point(pp + Vector2(160.0, 0.0))
	var eh2 = game.spawn_unit("heli_atk", 1, eh2p)
	eh2.position = eh2p
	eh2.order_hold()
	game.fog.compute(game)
	for i in 120:
		game.sim_step(0.05)
		if eh2.hp < eh2.max_hp or not eh2.alive:
			break
	ok((not eh2.alive) or float(eh2.hp) < float(eh2.max_hp), "MANPADS damages helicopter", "hp %.0f/%.0f" % [float(eh2.hp), float(eh2.max_hp)])
	clear_units(game)
	var rp: Vector2 = w.nearest_free_point(Vector2(2400.0, 2400.0))
	var rifle = game.spawn_unit("rifle", 0, rp)
	rifle.position = rp
	var eh3p: Vector2 = w.nearest_free_point(rp + Vector2(140.0, 0.0))
	var eh3 = game.spawn_unit("heli_atk", 1, eh3p)
	eh3.position = eh3p
	eh3.order_hold()
	game.fog.compute(game)
	for i in 160:
		game.sim_step(0.05)
	ok(is_equal_approx(float(eh3.hp), float(eh3.max_hp)), "rifle squad cannot damage air units", "hp %.0f/%.0f" % [float(eh3.hp), float(eh3.max_hp)])
	# ---- units data sanity
	ok(Data.UNITS.has("manpads") and Data.UNITS.has("heli_atk") and Data.UNITS.has("heli_transport") and Data.UNITS.has("jet_strike"), "new air/AA units defined")
	ok(Data.BUILD_TABS.size() == 5 and str(Data.BUILD_TABS[4][0]) == "Air", "Air build tab present")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
