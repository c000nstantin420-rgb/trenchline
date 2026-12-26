extends SceneTree
const Data = preload("res://scripts/data.gd")
const Ew = preload("res://scripts/content/ew.gd")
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
	var cm = game.comms
	ok(cm != null and game.mods.has("comms"), "comms module registered")
	var hq = game.hq_of(0)
	clear_units(game)
	var a = game.spawn_unit("tank", 0, w.nearest_free_point(hq.position + Vector2(0, 320)))
	a.position = w.nearest_free_point(hq.position + Vector2(0, 320))
	var b = game.spawn_unit("tank", 0, w.nearest_free_point(a.position + Vector2(640, 0)))
	b.position = w.nearest_free_point(a.position + Vector2(640, 0))
	ok(cm.radio_nodes(0).size() >= 3, "radio nodes include HQ + units", str(cm.radio_nodes(0).size()))
	ok(cm.net_ok(0, a.position, b.position), "radio net path OK between squads")
	ok(cm.link_ok(0, a.position, b.position), "link OK without jammer")
	ok(cm.net_ok(0, a.position, b.position, true), "fibre link OK without fibre-jammer")
	# jammer at midpoint
	var mid: Vector2 = w.nearest_free_point((a.position + b.position) * 0.5)
	var jm = game.spawn_unit("jammer", 1, mid)
	jm.position = mid
	ok(not cm.link_ok(0, a.position, b.position), "jammer blocks radio link")
	ok(not cm.net_ok(0, a.position, b.position), "jammer blocks net path (all edges jammed)")
	# DF
	ok(cm.df_contacts(0).is_empty(), "no DF contact before comms tick")
	cm.tick(0.6)
	var df: Array = cm.df_contacts(0)
	ok(df.size() == 1, "DF contact created on jamming", str(df.size()))
	var conf0: float = float(df[0]["conf"])
	ok(absf(conf0 - Ew.DF_BASE_CONF) < 0.01, "DF starts at base confidence", str(conf0))
	ok(df[0]["pos"].distance_to(jm.position) <= Ew.DF_JITTER + 2.0, "DF estimate jittered around jammer")
	ok(cm.jam_events >= 1, "jam_detected event counted")
	for i in 14:
		cm.tick(0.5)
	df = cm.df_contacts(0)
	var conf1: float = float(df[0]["conf"])
	ok(conf1 > 0.6 and conf1 <= Ew.DF_MAX_CONF + 0.001, "DF confidence rises over time toward 0.8", "%.3f" % conf1)
	# fibre immunity / fibre-jam counter
	ok(cm.link_ok(0, a.position, b.position, true), "fibre link immune to normal jamming")
	game.tech.done[1]["fiber_jam"] = true
	ok(not cm.link_ok(0, a.position, b.position, true), "fibre link cut by enemy fibre-jam tech + jammer")
	game.tech.done[1].erase("fiber_jam")
	# destroy jammer -> link restored, jam_ended
	jm.take_damage(9999.0, 100.0, jm.position, "direct", game)
	ok(not jm.alive, "jammer destroyed")
	ok(cm.link_ok(0, a.position, b.position), "radio link restored after jammer destroyed")
	var ended_before: int = cm.jam_end_events
	cm.tick(0.6)
	ok(cm.df_contacts(0).is_empty(), "DF report cleared when jamming ends")
	ok(cm.jam_end_events > ended_before, "jam_ended event counted")
	# BFS multi-hop: A near B, C far beyond A's range, B bridges
	clear_units(game)
	var n1 = game.spawn_unit("tank", 0, w.nearest_free_point(hq.position + Vector2(0, 420)))
	var n2 = game.spawn_unit("tank", 0, w.nearest_free_point(n1.position + Vector2(700, 0)))
	var n3 = game.spawn_unit("tank", 0, w.nearest_free_point(n2.position + Vector2(700, 0)))
	n1.position = w.nearest_free_point(hq.position + Vector2(0, 420))
	n2.position = w.nearest_free_point(n1.position + Vector2(700, 0))
	n3.position = w.nearest_free_point(n2.position + Vector2(700, 0))
	ok(n1.position.distance_to(n3.position) > 1200.0, "relay chain exceeds single-link range")
	ok(cm.net_ok(0, n1.position, n3.position), "BFS relay path succeeds via intermediate node")
	n2.alive = false
	ok(not cm.net_ok(0, n1.position, n3.position), "relay cut breaks net path")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
