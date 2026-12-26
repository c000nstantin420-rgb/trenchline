extends SceneTree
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
	var it = game.intel
	ok(it != null and game.mods.has("intel"), "intel module registered")
	clear_units(game)
	var hq = game.hq_of(0)
	var op = game.hq_of(1)
	# hidden enemy far from any player unit
	var hidden = game.spawn_unit("tank", 1, op.position + Vector2(-150, 80))
	hidden.position = w.nearest_free_point(op.position + Vector2(-150, 80))
	game.fog.compute(game)
	ok(not game.unit_visible_to(hidden, 0), "enemy at OPFOR base is hidden from player")
	it.tick(0.6)
	ok(it.tac_contacts(0).is_empty(), "IntelStore holds no contact for unseen enemy", str(it.tac_contacts(0).size()))
	# visible enemy near own base
	var vis = game.spawn_unit("tank", 1, w.nearest_free_point(hq.position + Vector2(360, 80)))
	vis.position = w.nearest_free_point(hq.position + Vector2(360, 80))
	game.fog.compute(game)
	ok(game.unit_visible_to(vis, 0), "enemy near own base is visible")
	it.tick(0.6)
	var cs: Array = it.tac_contacts(0)
	var found: bool = false
	for c in cs:
		if int(c.get("eid", -1)) == int(vis.get_instance_id()):
			found = true
			ok(float(c["conf"]) >= 0.6, "visible contact has high confidence", str(c["conf"]))
			ok(str(c["src"]) == "sight", "visible contact source is sight")
			ok(it.strength_label(0, c) == "strong", "tank contact estimated strong", it.strength_label(0, c))
	ok(found, "visible enemy written to IntelStore")
	var hidden_present: bool = false
	for c in cs:
		if int(c.get("eid", -1)) == int(hidden.get_instance_id()):
			hidden_present = true
	ok(not hidden_present, "hidden enemy never appears in tac_contacts")
	# data only: records contain no object refs to enemy units
	for c in cs:
		for k in c.keys():
			ok(not (typeof(c[k]) == TYPE_OBJECT), "contact field %s is plain data (no enemy object)" % k)
	ok(it.strength_label(0, {"conf": 0.4, "est": "platoon"}) == "unconfirmed", "strength hidden below conf 0.6")
	ok(it.strength_label(0, {"conf": 0.65, "est": "platoon"}) == "strong", "strength label strong at conf >= 0.6")
	ok(it.strength_label(0, {"conf": 0.65, "est": "squad"}) == "weak", "strength label weak for squad estimate")
	# alert generated for contact near own forces
	var has_alert: bool = false
	for a in it.alerts_for(0):
		if str(a["type"]) == "attack_detected":
			has_alert = true
	ok(has_alert, "attack_detected alert raised for close contact")
	# TTL expiry
	for key in it.records[0].keys():
		if str(key).begins_with("u"):
			it.records[0][key]["t"] = float(game.time_s) - 20.0
	it.tick(0.6)
	# after tick re-scan would re-add visible enemy, so hide it first
	vis.position = op.position + Vector2(-200, 60)
	vis.position = w.nearest_free_point(op.position + Vector2(-200, 60))
	game.fog.compute(game)
	it.records[0].clear()
	it.tick(0.6)
	ok(it.tac_contacts(0).is_empty(), "stale contacts expire (TTL 12 s)")
	# DF contact via jammer -> jam_detected alert with low confidence
	clear_units(game)
	var jm = game.spawn_unit("jammer", 1, w.nearest_free_point(hq.position + Vector2(420, -100)))
	jm.position = w.nearest_free_point(hq.position + Vector2(420, -100))
	game.comms.tick(0.6)
	it.tick(0.6)
	var jfound: bool = false
	for c in it.tac_contacts(0):
		if str(c["kind"]) == "jammer":
			jfound = true
			ok(str(c["src"]) == "sigint", "jammer contact source sigint")
			ok(float(c["conf"]) < 0.6, "initial DF contact low confidence", str(c["conf"]))
			ok(it.strength_label(0, c) == "unconfirmed", "DF contact strength unconfirmed")
	var ja: bool = false
	for a in it.alerts_for(0):
		if str(a["type"]) == "jam_detected":
			ja = true
	ok(jfound, "DF jammer contact stored from comms")
	ok(ja, "jam_detected alert raised")
	# Tactical Manager draws without errors (headless _draw)
	game.hud.toggle_tac()
	await process_frame
	await process_frame
	await process_frame
	ok(game.hud.tac_open, "Tactical Manager opens")
	ok(game.hud.tac_panel.draw_done, "Tactical Manager _draw completes without errors")
	game.hud.toggle_tac()
	ok(not game.hud.tac_open, "Tactical Manager closes")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
