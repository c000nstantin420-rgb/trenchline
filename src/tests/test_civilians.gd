extends SceneTree
## Wave 5 P18: city siege, ROE decision cards, attitude, blockade, shell/banned war crimes, partisans, civ intel.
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

func _boot_unused() -> Variant:
	Data.set_map("valley")
	Data.MAP_ID = "valley"
	Data.MAP_SEED = 0
	Data.MODE = "skirmish"
	Data.AI_LEVEL = 0
	Data.CAP_SET = 60
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	return game

func _run() -> void:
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
	var cv = game.civilians
	var w = game.world
	ok(cv != null and game.mods.has("civilians"), "civilians module registered")
	ok(cv.cities.size() == 3, "valley has 3 city states", str(cv.cities.size()))
	clear_units(game)
	cv.reset()
	# ---- event card on siege + HUD card draw
	ok(cv.start_siege(0, 0), "siege started on city 0")
	ok(cv.cards_for(0).size() == 1, "ROE decision card queued for attacker")
	var card: Dictionary = cv.cards_for(0)[0]
	ok(str(card["card_kind"]) == "roe_choice" and int(card["team"]) == 0, "card is roe_choice for team 0")
	var opts: Array = card["options"]
	ok(opts.size() == 6, "six ROE options incl. wait", str(opts.size()))
	var has_banned: bool = false
	for o in opts:
		if str(o["id"]) == "banned" and bool(o["crime"]):
			has_banned = true
	ok(has_banned, "banned option carries crime warning")
	game.hud._aux_t = 0.4
	await process_frame
	await process_frame
	ok(game.hud.event_panel.visible, "HUD event card panel visible")
	ok(game.hud.event_panel.draw_done, "event card panel draws without errors")
	# ---- EVAC
	var att0: float = float(cv.cities[0]["attitude"]["0"])
	var pop0: int = int(cv.cities[0]["pop"])
	ok(cv.choose_card(int(card["id"]), "evac"), "EVAC option chosen")
	ok(cv.cards_for(0).is_empty(), "card consumed")
	ok(str(cv.cities[0]["roe"]) == "evac", "city ROE set to evac")
	ok(float(cv.cities[0]["attitude"]["0"]) > att0 + 0.1, "evac raises attitude", "%.2f" % float(cv.cities[0]["attitude"]["0"]))
	ok(int(cv.cities[0]["pop"]) < pop0, "evac reduces city population", "%d -> %d" % [pop0, int(cv.cities[0]["pop"])])
	ok(float(cv.cities[0]["civ_loss"]) < 0.1, "evac keeps civilian losses low")
	await process_frame
	game.hud._aux_t = 0.4
	await process_frame
	ok(not game.hud.event_panel.visible, "event panel hides when no cards")
	# ---- EVAC capitulates over time
	cv.cities[0]["surrender_t"] = 0.2
	cv.tick(0.6)
	ok(bool(cv.cities[0]["capitulated"]) and int(cv.cities[0]["owner"]) == 0, "evac city capitulates after timer")
	# ---- PRECISION
	cv.reset()
	cv.start_siege(1, 0)
	var c1: Dictionary = cv.cards_for(0)[0]
	var att1: float = float(cv.cities[1]["attitude"]["0"])
	cv.choose_card(int(c1["id"]), "precision")
	ok(str(cv.cities[1]["roe"]) == "precision" and float(cv.cities[1]["attitude"]["0"]) <= att1 + 0.02, "precision keeps attitude neutral")
	ok(absf(float(cv.cities[1]["surrender_t"]) - 130.0) < 0.1, "precision takes 50% longer")
	# ---- SHELL
	cv.reset()
	cv.start_siege(0, 0)
	var c2: Dictionary = cv.cards_for(0)[0]
	var h_hp: Dictionary = {}
	for h in cv.cities[0]["houses"]:
		h_hp[h.get_instance_id()] = h.hp
	cv.choose_card(int(c2["id"]), "shell")
	ok(str(cv.cities[0]["roe"]) == "shell", "shell ROE set")
	ok(float(cv.cities[0]["civ_loss"]) >= 0.35, "shell causes heavy civilian losses", "%.2f" % float(cv.cities[0]["civ_loss"]))
	ok(float(cv.cities[0]["attitude"]["0"]) <= -0.4, "shell collapses city attitude", "%.2f" % float(cv.cities[0]["attitude"]["0"]))
	ok(float(cv.reputation[0]) < -0.15, "shell costs reputation")
	var wc: bool = false
	for x in cv.war_crimes:
		if str(x["kind"]) == "area_bombardment":
			wc = true
	ok(wc, "shell recorded as war crime")
	var damaged_h: bool = false
	for h in cv.cities[0]["houses"]:
		if h.hp < float(h_hp.get(h.get_instance_id(), h.max_hp)):
			damaged_h = true
	ok(damaged_h, "shelling damages city houses")
	# ---- BANNED
	cv.reset()
	cv.start_siege(0, 0)
	var c3: Dictionary = cv.cards_for(0)[0]
	game.terrain.gas_clouds.clear()
	cv.choose_card(int(c3["id"]), "banned")
	ok(bool(cv.condemned[0]), "banned weapons set condemned flag")
	ok(float(cv.reputation[0]) < -0.5, "banned weapons crush reputation")
	ok(float(cv.cities[0]["civ_loss"]) >= 0.65, "banned weapons cause very heavy civilian losses")
	ok(not game.terrain.gas_clouds.is_empty(), "banned weapons deploy gas clouds")
	var wc2: bool = false
	for x in cv.war_crimes:
		if str(x["kind"]) == "banned_weapons":
			wc2 = true
	ok(wc2, "banned weapons recorded as war crime")
	game.terrain.gas_clouds.clear()
	# ---- BLOCKADE -> surrender
	cv.reset()
	clear_units(game)
	cv.start_siege(2, 0)
	var c4: Dictionary = cv.cards_for(0)[0]
	cv.choose_card(int(c4["id"]), "blockade")
	ok(str(cv.cities[2]["roe"]) == "blockade", "blockade ROE set")
	clear_units(game)  # remove spawning? none
	cv.cities[2]["supplies"] = 0.09
	cv.cities[2]["cap_t"] = 34.0
	for i in 12:
		cv.tick(0.6)
		if bool(cv.cities[2]["capitulated"]):
			break
	ok(bool(cv.cities[2]["capitulated"]) and int(cv.cities[2]["owner"]) == 0, "blockade forces capitulation after hunger timer", "supplies=%.2f" % float(cv.cities[2]["supplies"]))
	ok(float(cv.cities[2]["supplies"]) <= 0.1, "blockade drains supplies")
	# ---- friendly city intel, hostile city gives none
	cv.reset()
	intel_reset(game)
	cv.cities[0]["attitude"]["0"] = 0.6
	var epos: Vector2 = w.nearest_free_point(cv.cities[0]["center"] + Vector2(220, 60))
	var et = game.spawn_unit("tank", 1, epos)
	et.position = epos
	game.fog.compute(game)
	cv.tick(1.0)
	var civ_ct: bool = false
	for rec in game.intel.contacts(0):
		if str(rec["kind"]) == "civ_report" and str(rec["src"]) == "civilians":
			civ_ct = true
	ok(civ_ct, "friendly city supplies civilian intel contacts")
	cv.cities[0]["attitude"]["0"] = 0.05
	game.intel.records[0].clear()
	game.intel._next_ext = 1
	cv.cities[0]["last_intel"] = -999.0
	cv.tick(1.0)
	ok(game.intel.contacts(0).is_empty(), "hostile/neutral city supplies no civilian intel")
	# ---- partisan raid against hostile occupier
	clear_units(game)
	cv.reset()
	cv.cities[0]["owner"] = 0
	cv.cities[0]["attitude"]["0"] = -0.6
	cv.cities[0]["partisan"] = 0.99
	game.pools[0]["fuel"] = 500.0
	game.pools[0]["ammo"] = 500.0
	var raided: bool = false
	for i in 30:
		cv.tick(0.6)
		if float(game.pools[0]["fuel"]) < 490.0:
			raided = true
			break
	ok(raided, "partisans raid occupier supply when attitude < -0.4", "fuel=%.1f" % float(game.pools[0]["fuel"]))
	ok(float(cv.cities[0]["partisan"]) <= 1.01, "partisan level tracked")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func intel_reset(game) -> void:
	if game.intel != null:
		game.intel.reset()
