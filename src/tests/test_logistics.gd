extends SceneTree
## Wave 4 P15: automatic truck logistics routes, convoy delivery, policy ask/off.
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
	var lg = game.logistics
	var auto = game.automation
	var hq = game.hq_of(0)
	ok(lg != null and game.mods.has("logistics"), "logistics module registered")
	ok(auto.RULE_DEFS.has("auto_logistics"), "auto_logistics rule exists")
	ok(auto.policy(0, "auto_logistics") == "ask", "auto_logistics defaults to ask (never moves trucks without consent)")

	# ---- setup: depot near front, low-ammo tank near depot, idle truck near HQ
	clear_units(game)
	var tank_pos: Vector2 = w.nearest_free_point(hq.position + Vector2(520, 140))
	var tank = game.spawn_unit("tank", 0, tank_pos)
	tank.position = tank_pos
	tank.ammo = 2.0
	tank.fuel = tank.max_fuel
	var depot = null
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			var cc: Vector2i = w.cell_of(tank_pos) + Vector2i(dx, dy)
			if w.can_place("depot", cc.x, cc.y):
				depot = w.add_building("depot", cc.x, cc.y, 0)
				break
		if depot != null:
			break
	ok(depot != null, "forward depot placed near tank")
	var truck_pos: Vector2 = w.nearest_free_point(hq.position + Vector2(120, 60))
	var truck = game.spawn_unit("truck", 0, truck_pos)
	truck.position = truck_pos
	ok(truck.route_target == null, "truck starts without route")
	# policy off -> nothing
	auto.set_policy(0, "auto_logistics", "off")
	lg.tick(2.1)
	ok(truck.route_target == null and lg.auto_routes == 0, "policy off: no auto route")
	# policy ask -> queues a decision, no truck movement
	auto.set_policy(0, "auto_logistics", "ask")
	auto.queue.clear()
	lg._ask_t = 0.0
	lg.tick(2.1)
	ok(truck.route_target == null, "policy ask: truck not auto-routed")
	var queued: bool = false
	for q in auto.queue:
		if str(q.get("rule", "")) == "auto_logistics":
			queued = true
	ok(queued, "policy ask: logistics demand queued as ask", str(auto.queue.size()))
	# policy auto -> route assigned
	auto.set_policy(0, "auto_logistics", "auto")
	lg.tick(2.1)
	ok(truck.route_target == depot, "auto logistics assigns idle truck to demand depot")
	ok(lg.auto_routes >= 1, "auto_routes counter incremented")
	# ---- convoy actually delivers: simulate
	var delivered: bool = false
	var resupplied: bool = false
	for i in 1500:
		game.sim_step(1.0 / 30.0)
		if float(depot.stock_ammo) > 5.0:
			delivered = true
		if tank.ammo > 4.0:
			resupplied = true
		if delivered and resupplied:
			break
	ok(delivered, "truck convoy delivers ammo to forward depot", "stock=%.1f" % depot.stock_ammo)
	ok(resupplied, "low-ammo tank is resupplied from depot", "ammo=%.1f" % tank.ammo)
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
