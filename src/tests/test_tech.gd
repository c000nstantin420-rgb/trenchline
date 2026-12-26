extends SceneTree
## Wave 1: pools generalization (cash/research/food), tech research queue, upgrades, techlab, AI research.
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
	Data.set_map("valley")
	Data.MODE = "skirmish"
	Data.MAP_SEED = 0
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
	var t = game.tech
	var hq0 = game.hq_of(0)
	var near := func(off: Vector2) -> Vector2:
		return game.world.nearest_free_point(hq0.position + off + Vector2(180, 0))

	# pools generalized
	for k in ["fuel", "ammo", "men", "cash", "research", "food"]:
		ok(game.pools[0].has(k), "pool 0 has %s" % k)
	var p_test: Dictionary = {"fuel": 10.0, "ammo": 0.0, "men": 0.0, "cash": 50.0, "research": 5.0}
	ok(not Data.pool_ok(p_test, {"cash": 100.0}), "pool_ok fails when cash short")
	ok(Data.pool_ok(p_test, {"cash": 40.0, "research": 5.0}), "pool_ok handles cash/research")
	Data.pool_pay(p_test, {"cash": 40.0, "research": 5.0})
	ok(is_equal_approx(float(p_test["cash"]), 10.0) and is_equal_approx(float(p_test["research"]), 0.0), "pool_pay deducts arbitrary keys", str(p_test))
	var ct: String = Data.cost_text("techlab")
	ok(ct.contains("C") and ct.contains("F"), "cost_text includes cash tag for techlab", ct)
	ok(str(Data.BUILDINGS["techlab"].get("buildable", false)) == "true", "techlab is buildable")
	ok(float(Data.BUILDINGS["techlab"]["income"].get("research", 0.0)) > 0.0, "techlab produces research")

	# tech module registered & reset
	ok(t != null and game.mods.has("tech"), "tech module registered")
	ok(not t.has(0, "logistics") and str(t.cur[0]) == "", "tech state fresh after start_game")
	ok(not t.can_start(0, "logistics"), "cannot research without research points")
	ok(not t.start_research(0, "logistics"), "start_research rejected when unaffordable")

	game.pools[0]["research"] = 500.0
	ok(t.can_start(0, "logistics"), "can_start logistics with research banked")
	ok(t.start_research(0, "logistics"), "start_research logistics")
	ok(is_equal_approx(float(game.pools[0]["research"]), 460.0), "research cost deducted", str(game.pools[0]["research"]))
	ok(not t.start_research(0, "armor_plates"), "second research blocked while queue busy")
	for i in 20:
		game._tick_mods(1.0)
	ok(not t.has(0, "logistics"), "tech not done before time")
	for i in 10:
		game._tick_mods(1.0)
	ok(t.has(0, "logistics"), "logistics completes after its research time")
	ok(is_equal_approx(t.mod(0, "income_all"), 0.10), "logistics applies income_all +10%", str(t.mod(0, "income_all")))
	# prereq gate
	ok(not t.prereq_ok(0, "apfsds"), "apfsds locked before armor_plates")
	ok(not t.can_start(0, "apfsds"), "can_start apfsds false without prereq")
	ok(t.can_start(0, "armor_plates"), "armor_plates available after logistics")
	t.start_research(0, "armor_plates")
	for i in 40:
		game._tick_mods(1.0)
	ok(t.has(0, "armor_plates"), "armor_plates completes")
	ok(is_equal_approx(t.mod(0, "veh_armor"), 0.12), "armor_plates gives veh_armor 0.12")
	ok(t.can_start(0, "apfsds"), "apfsds now available")

	# upgrades
	game.pools[0]["cash"] = 1000.0
	ok(t.buy_upgrade(0, "armor_kit"), "buy armor_kit upgrade")
	ok(is_equal_approx(float(game.pools[0]["cash"]), 700.0), "upgrade cash deducted")
	ok(not t.buy_upgrade(0, "armor_kit"), "upgrade cannot be bought twice")
	ok(is_equal_approx(t.mod(0, "veh_armor"), 0.22), "upgrade stacks with tech veh_armor", str(t.mod(0, "veh_armor")))
	ok(t.buy_upgrade(0, "field_optics"), "field_optics unlocked by armor_plates tech")
	ok(is_equal_approx(t.mod(0, "dmg_veh"), 0.05), "field_optics gives dmg_veh 0.05")

	# vehicle damage reduction really applies in take_damage
	var tank0 = game.spawn_unit("tank", 0, near.call(Vector2(-140, 80)))
	var tank1 = game.spawn_unit("tank", 1, game.world.nearest_free_point(game.hq_of(1).position + Vector2(-140, 80)))
	var d0: float = tank0.take_damage(100.0, 100.0, tank0.position + Vector2(200, 0), "direct", game)
	var d1: float = tank1.take_damage(100.0, 100.0, tank1.position + Vector2(200, 0), "direct", game)
	ok(d0 < d1 * 0.85 and is_equal_approx(d0, d1 * 0.78), "veh_armor tech+upgrade reduce tank damage by 22%", "d0=%.1f d1=%.1f" % [d0, d1])

	# drone vision tech
	var drone = game.spawn_unit("recon", 0, near.call(Vector2(-200, 120)))
	var v0: float = drone.vision_px()
	game.pools[0]["research"] = 400.0
	ok(t.start_research(0, "drone_range"), "start drone_range")
	for i in 30:
		game._tick_mods(1.0)
	ok(t.has(0, "drone_range"), "drone_range completes")
	var v1: float = drone.vision_px()
	ok(is_equal_approx(v1, v0 * 1.25), "drone vision +25% applied", "%.1f -> %.1f" % [v0, v1])

	# techlab building income increases research pool via _supply_tick
	var placed: bool = false
	for dy in range(-8, 9):
		for dx in range(-8, 9):
			var cc: Vector2i = game.world.cell_of(hq0.position) + Vector2i(dx, dy)
			if game.world.can_place("techlab", cc.x, cc.y):
				game.world.add_building("techlab", cc.x, cc.y, 0)
				placed = true
				break
		if placed:
			break
	ok(placed, "techlab can be placed near HQ")
	var r_before: float = float(game.pools[0]["research"])
	game._supply_tick(1.0)
	var r_gain: float = float(game.pools[0]["research"]) - r_before
	ok(r_gain > 1.5, "techlab adds research income per second", "%.2f" % r_gain)

	# AI researches too
	game.pools[1]["research"] = 200.0
	game.ai._do_research([], null)
	ok(str(game.tech.cur[1]) == "logistics", "AI starts researching logistics", str(game.tech.cur[1]))

	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
