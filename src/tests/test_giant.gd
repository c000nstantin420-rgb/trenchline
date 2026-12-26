extends SceneTree
## Wave 8 P22: Giant Front setup, preconfigured front, quiet phase, escalation, power attacks,
## victory conditions, AI grand strategy and autosave.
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

func _run() -> void:
	Data.set_map("giant")
	Data.MAP_ID = "giant"
	Data.MAP_SEED = 0
	Data.MODE = "giant"
	Data.AI_LEVEL = 1
	Data.START_RES = 1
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
	var gi = game.giant
	ok(gi != null and game.mods.has("giant") and gi.active, "giant module active")
	# ---- preconfigured front
	var st: Dictionary = w.giant_stats
	ok(int(st.get("trenches", 0)) >= 100, "both main trench lines built", str(st.get("trenches", 0)))
	ok(int(st.get("second_line", 0)) >= 50, "second trench line built", str(st.get("second_line", 0)))
	ok(int(st.get("bunkers", 0)) >= 6, "front bunkers built", str(st.get("bunkers", 0)))
	ok(int(st.get("depots", 0)) >= 4, "forward depots built", str(st.get("depots", 0)))
	ok(int(st.get("techlabs", 0)) >= 4 and int(st.get("aidposts", 0)) >= 2, "HQ techlabs and aidposts built", str(st))
	ok(int(st.get("airfields", 0)) >= 2, "airfields assigned to both sides", str(st.get("airfields", 0)))
	var counts: Dictionary = {"bunker": [0, 0], "depot": [0, 0], "techlab": [0, 0], "airfield": [0, 0], "aidpost": [0, 0], "refinery": [0, 0], "factory": [0, 0], "oil": [0, 0], "tank": [0, 0], "ifv": [0, 0], "howitzer": [0, 0], "engineer": [0, 0], "truck": [0, 0], "heli_atk": [0, 0], "jet_strike": [0, 0], "rifle": [0, 0], "at": [0, 0]}
	for b in w.buildings:
		if b.alive and int(b.team) in [0, 1] and counts.has(b.kind):
			counts[b.kind][int(b.team)] += 1
	for u in game.units:
		if u.alive and int(u.team) in [0, 1] and counts.has(u.kind):
			counts[u.kind][int(u.team)] += 1
	for t in 2:
		ok(counts["bunker"][t] >= 3 and counts["depot"][t] >= 2 and counts["techlab"][t] >= 2 and counts["airfield"][t] >= 1 and counts["aidpost"][t] >= 1, "team %d owns front infrastructure" % t, str(counts))
		ok(counts["refinery"][t] >= 1 and counts["factory"][t] >= 1 and counts["oil"][t] >= 1, "team %d owns industry/oil" % t, "ref %d fac %d oil %d" % [counts["refinery"][t], counts["factory"][t], counts["oil"][t]])
	# own trench cells (front side)
	var trench0: int = 0
	var trench1: int = 0
	for y in w.MAPH:
		for x in w.MAPW:
			if w.strct[y * w.MAPW + x] == Data.S_TRENCH:
				pass
	# count via preplace stats already; verify actual strct has trenches
	for i in w.strct.size():
		if w.strct[i] == Data.S_TRENCH:
			trench0 += 1
	ok(trench0 >= 200, "trench cells present in world structure layer", str(trench0))
	# ---- starting armies 18-25 units per side incl armour, artillery, engineers, logistics, air
	for t in 2:
		var n: int = 0
		for u in game.units:
			if u.alive and int(u.team) == t:
				n += 1
		ok(n >= 18 and n <= 25, "team %d starts with 18-25 units" % t, str(n))
		ok(int(gi.army_counts[t]) == n, "giant army count matches team %d units" % t, "%d/%d" % [gi.army_counts[t], n])
		ok(counts["tank"][t] >= 2 and counts["ifv"][t] >= 2 and counts["howitzer"][t] >= 1 and counts["engineer"][t] >= 2 and counts["truck"][t] >= 2, "team %d army has combined arms + logistics" % t, str(counts))
		ok(counts["heli_atk"][t] >= 1 and counts["jet_strike"][t] >= 1, "team %d air wing parked" % t, "heli %d jet %d" % [counts["heli_atk"][t], counts["jet_strike"][t]])
		ok(game.air.crew_present(t, game.air.airfield_of(t)), "team %d airfield has ground crew" % t)
		ok(game.tech.has(t, "air_superiority"), "team %d starts with Air Superiority" % t)
		var routed: int = 0
		for u in game.units:
			if u.alive and u.team == t and u.kind == "truck" and u.route_target != null:
				routed += 1
		ok(routed >= 1, "team %d trucks on auto supply routes" % t, str(routed))
		ok(game.automation.policy(t, "auto_logistics") == "auto", "team %d auto logistics policy on" % t)
	ok(is_equal_approx(float(game.pools[0]["men"]), 640.0) and is_equal_approx(float(game.pools[1]["men"]), 640.0), "reserve personnel added to pools", str(game.pools[0]["men"]))
	ok(float(game.prestige[0]) > 0.0 and float(game.prestige[1]) > 0.0, "campaign starts with prestige", str(game.prestige))
	var z_own: Array = [0, 0]
	for z in w.zones:
		if int(z["owner"]) == 0:
			z_own[0] += 1
		elif int(z["owner"]) == 1:
			z_own[1] += 1
	ok(z_own[0] > 0 and z_own[1] > 0, "zones pre-owned on both sides", str(z_own))
	var ref_z: int = 0
	for z in w.zones:
		if str(z["name"]).begins_with("REFINERY") and int(z["owner"]) >= 0:
			ref_z += 1
	ok(ref_z >= 2, "refinery zones owned", str(ref_z))
	var threat_n: int = 0
	for c in game.civilians.cities:
		if bool(c.get("threatened", false)):
			threat_n += 1
	ok(threat_n == 1 and gi.threatened_city >= 0, "exactly one city threatened at front edge", "%d / %d" % [threat_n, gi.threatened_city])
	ok(game.civilians.cities[gi.threatened_city]["supplies"] < 1.0, "threatened city supplies depressed")
	# ---- quiet phase / light waves / no defeat
	game.time_s = 25.0
	gi.last_light_t = -999.0
	gi.tick(0.1)
	ok(gi.light_waves == 1 and gi.quiet, "quiet phase spawns a light contact wave")
	var light_n: int = 0
	for u in game.units:
		if u.alive and u.has_meta("giant_light"):
			light_n += 1
	ok(light_n >= 1 and light_n <= 2, "light wave is 1-2 squads", str(light_n))
	for tt in [50.0, 85.0, 119.0]:
		game.time_s = tt
		gi.tick(0.2)
	ok(gi.quiet and gi.escalation == 0 and game.winner < 0, "no escalation/defeat during first 120 s", "t=%.0f q=%s esc=%d win=%d" % [game.time_s, str(gi.quiet), gi.escalation, game.winner])
	# ---- escalation stages 1..4
	game.time_s = 121.0
	gi.tick(0.1)
	ok(not gi.quiet and gi.escalation == 1, "escalation stage 1 after 120 s", str(gi.escalation))
	var ws1: float = gi.wave_scale()
	game.time_s = 211.0
	gi.tick(0.1)
	ok(gi.escalation == 2 and gi.wave_scale() > ws1, "escalation stage 2 grows waves", "%.2f -> %.2f" % [ws1, gi.wave_scale()])
	game.time_s = 391.0
	gi.tick(0.1)
	ok(gi.escalation == 4, "escalation tops out at stage 4", str(gi.escalation))
	# ---- power attack warning + region + follow-through (start fresh timing)
	gi.pending_attack = {}
	gi.power_attacks = 0
	gi.power_waves = 0
	gi.next_power_t = game.time_s + 1.0
	game.time_s += 2.0
	gi.tick(0.1)
	ok(gi.power_attacks == 1 and not gi.pending_attack.is_empty(), "power attack warning scheduled")
	var pa: Dictionary = gi.pending_attack
	ok(str(pa.get("region", "")) != "" and float(pa.get("due", 0.0)) > game.time_s, "warning carries region and ETA", str(pa.get("region", "")))
	var card_found: bool = false
	for card in game.civilians.pending[0]:
		if str(card.get("card_kind", "")) == "power_attack" and str(card.get("title", "")).contains(str(pa.get("region", "?"))):
			card_found = true
			ok(str(card.get("text", "")).contains("ETA") and card.get("options", []).size() >= 2, "power attack card has text + options")
	ok(card_found, "power attack event card queued with warning region")
	var before_pa: int = game.units.size()
	game.time_s = float(pa["due"]) + 0.2
	gi.tick(0.1)
	ok(gi.pending_attack.is_empty() and gi.power_waves >= 4 and game.units.size() >= before_pa + 4, "power attack launches follow-up wave", "waves=%d units=%d->%d" % [gi.power_waves, before_pa, game.units.size()])
	# ---- AI grand strategy: policies, ROE by difficulty, tech/upgrade use
	game.ai_level = 0
	ok(game.ai.pick_roe(["evac", "precision", "shell", "wait"]) == "evac", "Easy AI prefers EVAC")
	game.ai_level = 1
	ok(game.ai.pick_roe(["evac", "precision", "shell", "wait"]) == "precision", "Normal AI prefers PRECISION")
	game.ai_level = 2
	ok(game.ai.pick_roe(["evac", "precision", "shell", "banned", "wait"]) == "shell", "Hard AI escalates to SHELL")
	game.automation.set_policy(1, "auto_logistics", "off")
	game.automation.set_policy(1, "auto_links", "off")
	game.civilians.add_card(1, {"card_kind": "roe_test", "title": "AI ROE", "text": "test", "options": [{"id": "evac", "label": "EVAC"}, {"id": "precision", "label": "PREC"}, {"id": "shell", "label": "SHELL"}, {"id": "wait", "label": "WAIT"}]})
	game.ai._do_strategy([], null)
	ok(game.automation.policy(1, "auto_logistics") == "auto" and game.automation.policy(1, "auto_links") == "auto", "AI grand strategy enforces automation policies")
	ok(game.civilians.pending[1].is_empty() and game.ai.roe_choices >= 1, "AI resolves its ROE cards", "pending=%d choices=%d" % [game.civilians.pending[1].size(), game.ai.roe_choices])
	game.pools[1]["cash"] = 900.0
	game.ai._do_research([], null)
	ok(str(game.tech.cur[1]) != "" or game.tech.upgrades[1].size() > 0, "AI starts research/buys upgrades with budget", "cur=%s ups=%s" % [str(game.tech.cur[1]), str(game.tech.upgrades[1])])
	# ---- victory helpers & capitulation
	game.vp[0] = 100.0
	ok(not gi.vp_win_ok(0), "VP 100 alone does not win in Giant mode")
	for b in game.civilians.cities[0]["houses"]:
		b.team = 0
	ok(gi.capitals_held(0) == 1 and not gi.vp_win_ok(0), "one capital is not enough", str(gi.capitals_held(0)))
	for b in game.civilians.cities[1]["houses"]:
		b.team = 0
	ok(gi.capitals_held(0) >= 2 and gi.vp_win_ok(0), "VP 100 + 2/3 capitals meets win condition", "%d caps" % gi.capitals_held(0))
	ok(not gi.all_cities_fallen_to(0), "not all cities fallen yet")
	for c in game.civilians.cities:
		c["capitulated"] = true
	ok(gi.all_cities_fallen_to(0), "all cities capitulated -> capitulation condition")
	# restore city flags before ending via VP+capitals
	for c in game.civilians.cities:
		c["capitulated"] = false
	gi.tick(0.1)
	ok(game.winner == 0 and game.end_reason.contains("capitals"), "Giant victory triggers at VP 100 + 2 capitals", "winner=%d reason=%s" % [game.winner, game.end_reason])
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
