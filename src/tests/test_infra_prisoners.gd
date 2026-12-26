extends SceneTree
## Wave 5 P18c: infrastructure (power blackout, comms tower, water) + surrender & POW camps.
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

func build_near(w, kind: String, team: int, center: Vector2, rr: int = 14):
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
	var infra = game.infra
	var hq = game.hq_of(0)
	ok(infra != null and game.mods.has("infra"), "infra module registered")
	ok(game.prisoners != null and game.mods.has("prisoners"), "prisoners module registered")
	clear_units(game)
	# ---- baseline legacy power: no effects
	infra.reset()
	infra.recalc()
	ok(float(infra.blackout[0]) == 0.0 and is_equal_approx(float(infra.prod_mult(0)), 1.0), "legacy teams without infrastructure get no blackout")
	var tank0 = game.spawn_unit("tank", 0, w.nearest_free_point(hq.position + Vector2(220, 220)))
	ok(is_equal_approx(game.comms._unit_range(tank0), 1200.0), "radio range baseline 1200 px")
	clear_units(game)
	# ---- power plants power the grid; destroying them -> blackout effects
	var p1 = build_near(w, "power_plant", 0, hq.position + Vector2(320, -80))
	var p2 = build_near(w, "power_plant", 0, hq.position + Vector2(420, -160))
	ok(p1 != null and p2 != null, "two power plants built")
	for i in 35:
		game.spawn_unit("tank", 0, w.nearest_free_point(hq.position + Vector2(180 + (i % 5) * 30, 260 + int(i / 5) * 30)))
	infra.recalc()
	ok(float(infra.blackout[0]) == 0.0, "grid with 2 plants covers load", "gen=%.0f load=%.0f" % [float(infra.gen[0]), float(infra.load[0])])
	var unit0 = game.units[0]
	ok(is_equal_approx(game.comms._unit_range(unit0), 1200.0), "radio range unchanged while powered")
	p1.take_damage(99999.0, game)
	p2.take_damage(99999.0, game)
	infra.recalc()
	ok(float(infra.blackout[0]) > 0.5, "destroying plants causes blackout (>50% unserved)", "%.2f" % float(infra.blackout[0]))
	ok(is_equal_approx(float(infra.prod_mult(0)), 0.7), "blackout cuts production to 70%")
	ok(is_equal_approx(game.comms._unit_range(unit0), 600.0), "blackout halves radio range", str(game.comms._unit_range(unit0)))
	var p3 = build_near(w, "power_plant", 0, hq.position + Vector2(320, -80))
	ok(p3 != null, "replacement power plant built (repair/replace restores grid)")
	infra.recalc()
	ok(float(infra.blackout[0]) <= 0.5, "grid restored after plant rebuild", "%.2f" % float(infra.blackout[0]))
	ok(is_equal_approx(game.comms._unit_range(unit0), 1200.0), "radio range restored after grid repair")
	clear_units(game)
	# ---- comms tower bridges a gap; destroying it cuts the edge; rebuilding restores it
	var tower = build_near(w, "comms_tower", 0, Vector2(4700, 3400), 30)
	ok(tower != null, "comms tower built far from HQ")
	if tower != null:
		var ta = game.spawn_unit("tank", 0, tower.position + Vector2(-1050, 0))
		ta.position = tower.position + Vector2(-1050, 0)
		var tb = game.spawn_unit("tank", 0, tower.position + Vector2(1050, 0))
		tb.position = tower.position + Vector2(1050, 0)
		ok(ta.position.distance_to(tb.position) > 2000.0, "test tanks are 2100 px apart (beyond direct link)")
		ok(game.comms.net_ok(0, ta.position, tb.position), "comms tower bridges the radio net path")
		var tc: Vector2i = w.cell_of(tower.position)
		var tpos: Vector2 = tower.position
		tower.take_damage(99999.0, game)
		ok(not game.comms.net_ok(0, ta.position, tb.position), "destroyed comms tower cuts the net edge")
		var tower2 = w.add_building("comms_tower", tc.x, tc.y, 0)
		ok(tower2 != null and game.comms.net_ok(0, ta.position, tb.position), "rebuilt comms tower restores the net")
	clear_units(game)
	# ---- water works keep captured city calm; destroying it drains attitude
	game.civilians.reset()
	game.civilians.cities[0]["owner"] = 0
	game.civilians.cities[0]["attitude"]["0"] = 0.0
	var ww = build_near(w, "water_works", 0, game.civilians.cities[0]["center"], 16)
	ok(ww != null, "water works built at captured city")
	for i in 12:
		game.civilians.tick(0.6)
	var att_ok: float = float(game.civilians.cities[0]["attitude"]["0"])
	ok(att_ok > 0.0, "water supply lets captured city attitude recover", "%.3f" % att_ok)
	ww.take_damage(99999.0, game)
	for i in 12:
		game.civilians.tick(0.6)
	var att_bad: float = float(game.civilians.cities[0]["attitude"]["0"])
	ok(att_bad < att_ok - 0.05, "destroying water works drains city attitude", "%.3f -> %.3f" % [att_ok, att_bad])
	# ---- surrender -> event card -> accept -> POW camp
	clear_units(game)
	game.civilians.reset()
	game.prisoners.reset()
	game.intel.reset()
	var camp = build_near(w, "pow_camp", 0, hq.position + Vector2(360, 140))
	ok(camp != null, "POW camp built")
	var sqp: Vector2 = w.nearest_free_point(hq.position + Vector2(1000, -260))
	var esq = game.spawn_unit("rifle", 1, sqp)
	esq.position = sqp
	if esq.soldiers.size() >= 5:
		for i in range(1, esq.soldiers.size()):
			esq.soldiers[i].alive = false
			esq.soldiers[i].hp = 0.0
	esq.soldiers[0].fear = 1.8
	ok(esq.alive_soldier_count() == 1, "squad reduced to one shaken survivor", str(esq.alive_soldier_count()))
	var men1_before: float = float(game.pools[1]["men"])
	game.prisoners.tick(0.6)
	ok(bool(esq.surrendered) and esq.state_name() == "surrendered", "fear>1.6 & cohesion<=0.25 -> squad surrenders", esq.state_name())
	var cards: Array = game.civilians.cards_for(0)
	ok(cards.size() >= 1 and str(cards[cards.size() - 1]["card_kind"]) == "surrender_offer", "surrender offer card queued")
	if cards.size() >= 1:
		var c: Dictionary = cards[cards.size() - 1]
		ok(game.civilians.choose_card(int(c["id"]), "accept"), "accept surrender chosen")
		ok(int(game.prisoners.pows_held[0]) == 1, "captured soldier added to POW holding", str(game.prisoners.pows_held[0]))
		ok(float(game.pools[1]["men"]) <= men1_before - 1.0, "surrendered men removed from owner's pool")
		ok(not esq.alive, "surrendered squad removed from battlefield")
		ok(int(game.prisoners.camp_pows.get(int(camp.get_instance_id()), 0)) >= 1, "prisoner assigned to POW camp")
	# ---- interrogation yields intel; mistreatment = war crime
	ok(game.prisoners.interrogate(0), "interrogate POW")
	var pow_int: bool = false
	for rec in game.intel.contacts(0):
		if str(rec["kind"]) == "pow_report" and str(rec["src"]) == "pow_interrogation":
			pow_int = true
	ok(pow_int, "interrogation creates intel record")
	ok(game.prisoners.mistreat(0), "mistreat POWs")
	ok(bool(game.civilians.condemned[0]) and float(game.civilians.reputation[0]) < -0.2, "mistreatment sets condemned flag and reputation loss")
	var wc: bool = false
	for x in game.civilians.war_crimes:
		if str(x["kind"]) == "pow_mistreatment":
			wc = true
	ok(wc, "mistreatment recorded as war crime")
	# ---- camp consumes food; enemy raid liberates prisoners
	game.prisoners.pows_held[0] = 4
	game.prisoners._assign_all()
	game.pools[0]["food"] = 50.0
	var guard_pos: Vector2 = w.nearest_free_point(camp.position + Vector2(60, 0))
	var guard = game.spawn_unit("rifle", 0, guard_pos)
	guard.position = guard_pos
	for i in 6:
		game.prisoners.tick(0.6)
	ok(float(game.pools[0]["food"]) < 49.9, "POW camp consumes food from pool", "%.2f" % float(game.pools[0]["food"]))
	ok(int(game.prisoners.pows_held[0]) >= 1, "prisoners still held under guard", str(game.prisoners.pows_held[0]))
	var raider_pos: Vector2 = w.nearest_free_point(camp.position + Vector2(-70, 0))
	var raider = game.spawn_unit("rifle", 1, raider_pos)
	raider.position = raider_pos
	game.prisoners.tick(0.6)
	ok(int(game.prisoners.pows_held[0]) == 0, "enemy raid liberates the POW camp", str(game.prisoners.pows_held[0]))
	# ---- no guards -> prisoners escape
	clear_units(game)
	game.prisoners.reset()
	game.civilians.reset()
	var sq2p: Vector2 = w.nearest_free_point(hq.position + Vector2(1000, -260))
	var esq2 = game.spawn_unit("rifle", 1, sq2p)
	esq2.position = sq2p
	for i in range(1, esq2.soldiers.size()):
		esq2.soldiers[i].alive = false
		esq2.soldiers[i].hp = 0.0
	esq2.soldiers[0].fear = 1.8
	game.prisoners.tick(0.6)
	var cards2: Array = game.civilians.cards_for(0)
	game.civilians.choose_card(int(cards2[cards2.size() - 1]["id"]), "accept")
	ok(int(game.prisoners.pows_held[0]) == 1, "single prisoner held for escape test", str(game.prisoners.pows_held[0]))
	game.pools[0]["food"] = 200.0
	var escaped: bool = false
	for i in 40:
		game.prisoners.tick(0.6)
		if int(game.prisoners.pows_held[0]) == 0:
			escaped = true
			break
	ok(escaped, "prisoners escape when camp is unguarded")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
