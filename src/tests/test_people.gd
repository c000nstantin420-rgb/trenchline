extends SceneTree
## Wave 4 P14: injuries/bleed, fear retreat, medic, satiety/hunger, field hospital, training/XP, detail status.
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
		game.terrain._spread_acc = 0.0
		game.terrain._dmg_acc = 0.0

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
	var pp = game.people
	var hq = game.hq_of(0)
	ok(pp != null and game.mods.has("people"), "people module registered")

	# ---- injury + bleed kills without help
	clear_units(game)
	var sq = game.spawn_unit("rifle", 0, w.nearest_free_point(hq.position + Vector2(420, 180)))
	sq.position = w.nearest_free_point(hq.position + Vector2(420, 180))
	ok(sq.soldiers.size() >= 5, "rifle squad has soldiers", str(sq.soldiers.size()))
	var sd = sq.soldiers[0]
	sd.satiety = 0.95
	pp.add_injury(sd, "bleed", 1.0)
	ok(sd.bleeding > 0.0 and sd.injuries.size() == 1, "bleed injury raises bleeding")
	var hp0: float = sd.hp
	pp.tick_soldier(sd, 1.0)
	ok(sd.hp < hp0 - 0.5, "bleeding drains hp over time", "%.1f -> %.1f" % [hp0, sd.hp])
	pp.tick_soldier(sd, 80.0)
	ok(not sd.alive, "untreated heavy bleeding kills the soldier")
	# ---- shot wounds (probabilistic hook) instead of instant kill
	var sq2 = game.spawn_unit("rifle", 0, w.nearest_free_point(hq.position + Vector2(-420, -160)))
	sq2.position = w.nearest_free_point(hq.position + Vector2(-420, -160))
	var sd2 = sq2.soldiers[0]
	for i in 30:
		pp.on_soldier_hit(sd2, "bullet", 8.0)
		if not sd2.injuries.is_empty():
			break
	ok(sd2.alive and not sd2.injuries.is_empty(), "bullet hit can wound (injury added) without killing", str(sd2.injuries.size()))
	# ---- injury modifiers
	var sd3 = sq2.soldiers[1]
	var base_spd: float = sd3.eff_speed()
	pp.add_injury(sd3, "fracture", 1.0)
	var frac_spd: float = sd3.eff_speed()
	ok(frac_spd < base_spd * 0.65, "fracture halves movement speed", "%.1f -> %.1f" % [base_spd, frac_spd])
	var sd4 = sq2.soldiers[2]
	pp.add_injury(sd4, "concussion", 1.0)
	ok(absf(pp.aim_mult(sd4) - 0.6) < 0.01, "concussion aim multiplier 0.6")
	# ---- medic stops bleeding and heals
	clear_units(game)
	var wsq = game.spawn_unit("rifle", 0, w.nearest_free_point(hq.position + Vector2(520, -140)))
	wsq.position = w.nearest_free_point(hq.position + Vector2(520, -140))
	var wsd = wsq.soldiers[0]
	wsd.hp = 20.0
	pp.add_injury(wsd, "bleed", 1.0)
	var msq = game.spawn_unit("medic", 0, w.nearest_free_point(wsq.position + Vector2(34, 0)))
	msq.position = w.nearest_free_point(wsq.position + Vector2(34, 0))
	ok(msq.soldiers.size() >= 2, "medic team spawned")
	pp.tick(1.0)
	ok(wsd.bleeding <= 0.0, "medic stops bleeding", str(wsd.bleeding))
	var bleed_left: bool = false
	for inj in wsd.injuries:
		if str(inj["type"]) == "bleed":
			bleed_left = true
	ok(not bleed_left, "medic removes bleed injury")
	ok(wsd.hp > 20.0, "medic heals wounded soldier", "%.1f" % wsd.hp)
	# ---- fear > 1.2 triggers cover/retreat order
	clear_units(game)
	var fcell := Vector2i(-1, -1)
	for y in range(20, 120):
		for x in range(20, 120):
			var i: int = y * int(Data.MAPW) + x
			if int(w.ground[i]) == Data.G_FOREST and w.bi[i] == 0 and w.strct[i] == 0:
				fcell = Vector2i(x, y)
				break
		if fcell.x >= 0:
			break
	ok(fcell.x >= 0, "found forest cover cell")
	var fpos: Vector2 = w.tile_center(fcell) + Vector2(30, 24)
	var fsq = game.spawn_unit("rifle", 0, fpos)
	fsq.position = w.nearest_free_point(fpos)
	for sd5 in fsq.soldiers:
		sd5.fear = 1.35
	pp.tick(0.5)
	ok(str(fsq.order.get("type", "")) == "move" and bool(fsq.get_meta("retreating", false)), "fear > 1.2 sends squad to cover/retreat", str(fsq.order.get("type", "")))
	# ---- blast raises fear
	clear_units(game)
	var bsq = game.spawn_unit("rifle", 0, w.nearest_free_point(hq.position + Vector2(200, 220)))
	bsq.position = w.nearest_free_point(hq.position + Vector2(200, 220))
	var f0: float = bsq.soldiers[0].fear
	pp.on_blast(bsq.position, 100.0)
	ok(bsq.soldiers[0].fear > f0 + 0.2, "artillery blast raises fear")
	# ---- hunger drains satiety / morale / stamina; resupply near base consumes food pool
	clear_units(game)
	var hs = game.spawn_unit("rifle", 0, w.nearest_free_point(hq.position + Vector2(1300, 500)))
	hs.position = w.nearest_free_point(hq.position + Vector2(1300, 500))
	var hsd = hs.soldiers[0]
	hsd.satiety = 0.16
	hsd.stamina = 0.5
	hsd.morale = 0.7
	pp.tick_soldier(hsd, 12.0)
	ok(hsd.satiety < 0.16, "satiety drains over time", "%.3f" % hsd.satiety)
	ok(hsd.morale < 0.7 and hsd.stamina < 0.5, "hunger lowers morale and stamina", "m=%.2f st=%.2f" % [hsd.morale, hsd.stamina])
	# resupply near own HQ with food pool
	var nsq = game.spawn_unit("rifle", 0, w.nearest_free_point(hq.position + Vector2(90, 60)))
	nsq.position = w.nearest_free_point(hq.position + Vector2(90, 60))
	var nsd = nsq.soldiers[0]
	nsd.satiety = 0.3
	game.pools[0]["food"] = 100.0
	var food0: float = float(game.pools[0]["food"])
	pp.tick_soldier(nsd, 4.0)
	ok(nsd.satiety > 0.35, "field kitchen/base resupply restores satiety", "%.2f" % nsd.satiety)
	ok(float(game.pools[0]["food"]) < food0, "eating consumes team food pool", "%.2f" % float(game.pools[0]["food"]))
	# ---- field hospital heals injuries and removes them over time
	clear_units(game)
	var hp_pos: Vector2 = w.nearest_free_point(hq.position + Vector2(380, -260))
	var hsquad = game.spawn_unit("rifle", 0, hp_pos)
	hsquad.position = hp_pos
	var hsd2 = hsquad.soldiers[0]
	hsd2.hp = 25.0
	hsd2.satiety = 0.9
	pp.add_injury(hsd2, "bleed", 1.0)
	pp.add_injury(hsd2, "fracture", 1.0)
	hsquad.order_hold()
	var placed: bool = false
	var cx0: int = w.cell_of(hp_pos).x
	var cy0: int = w.cell_of(hp_pos).y
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			if w.can_place("aidpost", cx0 + dx, cy0 + dy):
				var near_d: float = w.tile_center(Vector2i(cx0 + dx, cy0 + dy)).distance_to(hsd2.position)
				if near_d < 130.0:
					w.add_building("aidpost", cx0 + dx, cy0 + dy, 0)
					placed = true
					break
		if placed:
			break
	ok(placed, "field hospital placed near squad for test")
	for i in 180:
		pp.tick_soldier(hsd2, 0.25)
	ok(hsd2.hp > hsd2.max_hp - 2.0, "field hospital heals rapidly", "%.1f/%.1f" % [hsd2.hp, hsd2.max_hp])
	var frac_left: bool = false
	for inj2 in hsd2.injuries:
		if str(inj2["type"]) == "fracture":
			frac_left = true
	ok(not frac_left, "field hospital treats fracture over time")
	ok(hsd2.bleeding <= 0.0, "field hospital stops bleeding")
	# ---- training building gives new infantry +1 XP; XP effect +5%/level
	clear_units(game)
	var plain = game.spawn_unit("rifle", 0, w.nearest_free_point(hq.position + Vector2(300, 300)))
	ok(int(plain.soldiers[0].xp) == 0, "new squad without training starts at XP 0")
	var tplaced: bool = false
	for dy in range(-9, 10):
		for dx in range(4, 16):
			var cc: Vector2i = w.cell_of(hq.position) + Vector2i(dx, dy)
			if w.can_place("training", cc.x, cc.y):
				w.add_building("training", cc.x, cc.y, 0)
				tplaced = true
				break
		if tplaced:
			break
	ok(tplaced, "training camp built")
	var trained = game.spawn_unit("rifle", 0, w.nearest_free_point(hq.position + Vector2(-260, 260)))
	var all_xp1: bool = true
	for sdt in trained.soldiers:
		if int(sdt.xp) < 1:
			all_xp1 = false
	ok(all_xp1, "training camp gives new squads +1 XP")
	ok(absf(pp.xp_mult(trained.soldiers[0]) - 1.05) < 0.001, "XP level 1 gives +5% aim/ROF")
	# ---- status text + effective strength
	var sds = trained.soldiers[0]
	pp.add_injury(sds, "bleed", 1.0)
	sds.fear = 1.4
	sds.satiety = 0.1
	var st: String = pp.status_text(sds)
	ok(st.contains("BLEED") and st.contains("PANIC") and st.contains("HUNGER"), "status text lists conditions", st)
	trained.soldiers[1].hp = 1.0
	var eff: int = pp.effective_strength(trained)
	ok(eff > 0 and eff < 90, "effective strength reflects casualties", str(eff))
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
