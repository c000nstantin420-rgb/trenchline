extends SceneTree
## Duel matrix: quick TTK sanity table for common matchups (headless, ~20 s).
const Data = preload("res://scripts/data.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Data.set_map("valley")
	Data.MAP_SEED = 0
	Data.MODE = "skirmish"
	Data.AI_LEVEL = 0
	Data.START_RES = 1
	Data.CAP_SET = 60
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.manual_sim = true
	game.start_game()
	await process_frame
	game.ai_enabled = false
	var pairs: Array = [
		["rifle", "rifle", 10.0, 40.0],
		["rifle", "tank", 3.0, 30.0],
		["at", "tank", 8.0, 40.0],
		["tank", "tank", 8.0, 40.0],
		["ifv", "rifle", 6.0, 35.0],
		["tank", "ifv", 8.0, 45.0],
		["ifv", "ifv", 6.0, 40.0],
		["at", "ifv", 6.0, 35.0],
		["rifle", "ifv", 6.0, 40.0],
		["tank", "rifle", 6.0, 35.0],
	]
	var fails: int = 0
	for pr in pairs:
		var ka: String = str(pr[0])
		var kb: String = str(pr[1])
		clear_pair(game)
		var hq = game.hq_of(0)
		var base: Vector2 = game.world.nearest_free_point(hq.position + Vector2(300, -120))
		var ua = game.spawn_unit(ka, 0, game.world.nearest_free_point(base + Vector2(-170, 0)))
		var ub = game.spawn_unit(kb, 1, game.world.nearest_free_point(base + Vector2(170, 0)))
		ua.order_attack(ub)
		ub.order_attack(ua)
		var t0: float = game.time_s
		var steps: int = 0
		while ua.alive and ub.alive and steps < 60 * 30:
			game.sim_step(1.0 / 30.0)
			steps += 1
		var dt: float = game.time_s - t0
		var res: String = "draw"
		if ua.alive and not ub.alive:
			res = ka
		elif ub.alive and not ua.alive:
			res = kb
		print("DUEL %-4s vs %-4s -> %-5s in %4.1fs" % [ka, kb, res, dt])
		if res == "draw":
			print("  DBG a: pos=%s hp=%.0f ord=%s tgt=%s path=%d" % [str(game.world.cell_of(ua.position)), ua.hp, str(ua.order.get("type", "?")), str(ua.target != null), ua.path.size()])
			print("  DBG b: pos=%s hp=%.0f ord=%s tgt=%s path=%d" % [str(game.world.cell_of(ub.position)), ub.hp, str(ub.order.get("type", "?")), str(ub.target != null), ub.path.size()])
			fails += 1
			print("FAIL  duel did not resolve: %s vs %s" % [ka, kb])
		elif dt > 25.0:
			fails += 1
			print("FAIL  duel exceeded 25 s: %s vs %s took %.1fs" % [ka, kb, dt])
	print("DUEL RESULT: %d pairs, %d unresolved" % [pairs.size(), fails])
	quit(1 if fails > 0 else 0)

func clear_pair(game) -> void:
	for u in game.units.duplicate():
		u.alive = false
		game.units.erase(u)
		u.free()
	game.units.clear()
	game.sel = []
	game.sel_bld = null
	game.projectiles.clear()
	game.arty_shells.clear()
