extends SceneTree
## Wave 5 P18b: agents — recruit gate/cost, spy intel, sabotage (depot/jammer), detection, capture card, agency menu state/draw.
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
	game.sel = []

func _has_type_object(v) -> bool:
	if typeof(v) == TYPE_OBJECT:
		return true
	if typeof(v) == TYPE_DICTIONARY:
		for k in v.keys():
			if _has_type_object(v[k]):
				return true
	elif typeof(v) == TYPE_ARRAY:
		for x in v:
			if _has_type_object(x):
				return true
	return false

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
	var ag = game.agents
	var hq = game.hq_of(0)
	var op = game.hq_of(1)
	ok(ag != null and game.mods.has("agents"), "agents module registered")
	clear_units(game)
	# ---- recruit gate + cost
	game.pools[0]["cash"] = 500.0
	ok(ag.recruit(0, "civil").is_empty(), "recruit blocked without Field Agents tech")
	game.tech.done[0]["agents"] = true
	var a = ag.recruit(0, "civil")
	ok(not a.is_empty() and str(a["state"]) == "idle", "agent recruited after tech unlock")
	ok(absf(float(game.pools[0]["cash"]) - 380.0) < 0.01, "recruit costs $120", str(game.pools[0]["cash"]))
	ok(str(a["cover"]) == "civil" and str(a["name"]) != "", "agent has cover and name")
	# ---- spy mission gives intel from hidden rear enemy
	var epos: Vector2 = w.nearest_free_point(op.position + Vector2(-160, 70))
	var et = game.spawn_unit("tank", 1, epos)
	et.position = epos
	game.fog.compute(game)
	game.intel.reset()
	var m = ag.start_mission(0, "spy", a, {})
	ok(not m.is_empty() and str(a["state"]) == "mission", "spy mission started")
	ag.tick(6.0)
	var reports: Dictionary = {}
	for rec in game.intel.contacts(0):
		if str(rec["src"]) == "agent":
			reports[str(rec["kind"])] = true
	ok(reports.has("spy_report"), "spy establishes intel contact on hidden rear units", str(reports.keys()))
	ok(reports.has("tech_report"), "spy reports enemy tech status")
	ok(not _has_type_object(game.intel.contacts(0)), "intel records are plain data")
	ag.tick(15.0)
	ok(bool(m["done"]) and str(m["result"]) == "ok", "spy mission completes")
	ok(str(a["state"]) == "idle" and int(a["xp"]) == 1, "agent returns idle with +1 XP")
	# ---- sabotage depot: damage + supply loss
	var dpos: Vector2 = op.position + Vector2(220, -90)
	var depot = null
	var c0: Vector2i = w.cell_of(dpos)
	for dy in range(-8, 9):
		for dx in range(-8, 9):
			if w.can_place("depot", c0.x + dx, c0.y + dy):
				depot = w.add_building("depot", c0.x + dx, c0.y + dy, 1)
				break
		if depot != null:
			break
	ok(depot != null, "enemy depot placed")
	game.pools[1]["ammo"] = 500.0
	game.pools[1]["fuel"] = 500.0
	var m2 = ag.start_mission(0, "sabotage", a, {"target": depot, "force": true})
	ok(not m2.is_empty(), "sabotage mission started")
	ag.tick(19.0)
	ok(bool(m2["done"]) and str(m2["result"]) == "ok", "sabotage mission completes")
	ok(depot.hp < depot.max_hp, "sabotaged depot damaged", "%.0f/%.0f" % [depot.hp, depot.max_hp])
	ok(float(game.pools[1]["ammo"]) <= 380.5 and float(game.pools[1]["fuel"]) <= 440.5, "sabotage destroys enemy supplies", "A %.0f F %.0f" % [float(game.pools[1]["ammo"]), float(game.pools[1]["fuel"])])
	# ---- sabotage jammer disables it for 30 s, then jamming returns
	clear_units(game)
	var ta = game.spawn_unit("tank", 0, w.nearest_free_point(hq.position + Vector2(0, 260)))
	ta.position = w.nearest_free_point(hq.position + Vector2(0, 260))
	var tb = game.spawn_unit("tank", 0, w.nearest_free_point(ta.position + Vector2(650, 0)))
	tb.position = w.nearest_free_point(ta.position + Vector2(650, 0))
	var mid: Vector2 = w.nearest_free_point((ta.position + tb.position) * 0.5)
	var jm = game.spawn_unit("jammer", 1, mid)
	jm.position = mid
	game.comms.tick(0.6)
	ok(not game.comms.link_ok(0, ta.position, tb.position), "jammer blocks link before sabotage")
	ok(str(a["state"]) == "idle", "agent idle before jammer mission")
	var m3 = ag.start_mission(0, "sabotage", a, {"target": jm, "force": true})
	ag.tick(19.0)
	ok(bool(m3["done"]) and str(m3["result"]) == "ok", "jammer sabotage completed")
	ok(game.comms.jammers(1).is_empty(), "sabotaged jammer offline")
	ok(game.comms.link_ok(0, ta.position, tb.position), "link restored while jammer sabotaged")
	game.time_s += 31.0
	game.comms.tick(0.6)
	ok(not game.comms.jammers(1).is_empty(), "jammer returns after 30 s")
	ok(not game.comms.link_ok(0, ta.position, tb.position), "jamming resumes after 30 s")
	# ---- detection chance monotonic
	clear_units(game)
	a["pos"] = Vector2(1400, 1400)
	a["xp"] = 0
	var ch0: float = ag.detection_chance(a, 1)
	var x1 = game.spawn_unit("tank", 1, a["pos"] + Vector2(60, 0))
	x1.position = a["pos"] + Vector2(60, 0)
	var x2 = game.spawn_unit("tank", 1, a["pos"] + Vector2(-70, 20))
	x2.position = a["pos"] + Vector2(-70, 20)
	var ch_near: float = ag.detection_chance(a, 1)
	ok(ch_near > ch0, "detection rises near enemy units", "%.2f -> %.2f" % [ch0, ch_near])
	game.tech.done[1]["counter_intel"] = true
	var ch_sec: float = ag.detection_chance(a, 1)
	ok(ch_sec > ch_near, "detection rises with observer counter-intel security", "%.2f -> %.2f" % [ch_near, ch_sec])
	a["xp"] = 3
	var ch_xp: float = ag.detection_chance(a, 1)
	ok(ch_xp < ch_sec, "detection falls with agent XP", "%.2f -> %.2f" % [ch_sec, ch_xp])
	game.tech.done[1].erase("counter_intel")
	# ---- capture enemy agent -> event card -> interrogation
	clear_units(game)
	game.tech.done[1]["agents"] = true
	game.pools[1]["cash"] = 500.0
	var enemy_ag = ag.recruit(1, "civil")
	ok(not enemy_ag.is_empty(), "enemy agent recruited for capture test")
	game.civilians.reset()
	game.intel.reset()
	ok(ag.capture_agent(0, enemy_ag), "agent captured")
	ok(str(enemy_ag["state"]) == "captured", "captured state set")
	var cards: Array = game.civilians.cards_for(0)
	ok(cards.size() == 1 and str(cards[0]["card_kind"]) == "agent_captured", "capture event card queued")
	var cid: int = int(cards[0]["id"])
	ok(game.civilians.choose_card(cid, "interrogate"), "interrogation chosen")
	ok(str(enemy_ag["state"]) == "dead", "interrogated agent is spent")
	var found_int: bool = false
	for rec in game.intel.contacts(0):
		if str(rec["kind"]) == "agent_report" and str(rec["src"]) == "interrogation":
			found_int = true
	ok(found_int, "interrogation yields intel record")
	# ---- agency view state is data-only & own-only
	var st: Dictionary = ag.agency_view_state(0)
	ok(bool(st["tech_unlocked"]) and st["agents"].size() >= 1, "agency view lists own agents")
	ok(not _has_type_object(st), "agency view contains plain data only")
	ok(st.has("mission") == false and st.has("agents") and st.has("missions"), "agency view shape")
	var seen_own: bool = true
	for ea in st["agents"]:
		if not str(ea["id"]).begins_with("ag"):
			seen_own = false
	ok(seen_own and st["agents"].size() == ag.agents_of(0).size(), "agency view lists only own team agents")
	# ---- HUD agency menu draws
	game.hud.toggle_agency()
	await process_frame
	await process_frame
	await process_frame
	ok(game.hud.agency_open, "agency menu opens")
	ok(game.hud.agency_panel.draw_done, "agency menu draws without errors")
	game.hud.toggle_agency()
	ok(not game.hud.agency_open, "agency menu closes")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
