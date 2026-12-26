extends SceneTree
## Wave 7 P21 soak: Giant map, 200 units / 600 soldiers, 60 s simulated headless with ms/tick budget.
const Data = preload("res://scripts/data.gd")
const DT := 1.0 / 15.0
const BUDGET_MS := 220.0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Data.set_map("giant")
	Data.MAP_ID = "giant"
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
	game.ai_enabled = false
	game.ai.enabled = false
	game.state = "menu"
	game.start_game()
	await process_frame
	var w = game.world
	for u in game.units.duplicate():
		u.alive = false
		game.units.erase(u)
		u.free()
	game.soldiers.clear()
	game._sgrid.clear()
	game.sel = []
	var hq0 = game.hq_of(0)
	var hq1 = game.hq_of(1)
	var n0: int = 0
	var n1: int = 0
	for i in 60:
		var gx: float = float(i % 10) * 46.0
		var gy: float = float(int(i / 10)) * 46.0
		var u0 = game.spawn_unit("rifle", 0, w.nearest_free_point(hq0.position + Vector2(120.0 + gx, 90.0 + gy)))
		if u0 != null:
			u0.order_hold()
			n0 += 1
		var u1 = game.spawn_unit("rifle", 1, w.nearest_free_point(hq1.position + Vector2(-120.0 - gx, -90.0 - gy)))
		if u1 != null:
			u1.order_hold()
			n1 += 1
	for i in 40:
		var gx2: float = float(i % 8) * 60.0
		var gy2: float = float(int(i / 8)) * 60.0
		var t0 = game.spawn_unit("tank", 0, w.nearest_free_point(hq0.position + Vector2(140.0 + gx2, 220.0 + gy2)))
		if t0 != null:
			t0.order_hold()
			n0 += 1
		var t1 = game.spawn_unit("tank", 1, w.nearest_free_point(hq1.position + Vector2(-140.0 - gx2, -220.0 - gy2)))
		if t1 != null:
			t1.order_hold()
			n1 += 1
	var soldiers_n: int = 0
	for u in game.units:
		if u.alive and u.role == "inf":
			soldiers_n += u.alive_soldier_count()
	print("SOAK_BIG setup: units=%d (t0 %d / t1 %d) soldiers=%d" % [game.units.size(), n0, n1, soldiers_n])
	var ticks: int = 900
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		ticks = int(args[0])
	var t_start: int = Time.get_ticks_usec()
	for i in ticks:
		game.sim_step(DT)
		if ticks <= 60 and (i + 1) % 5 == 0:
			print("  soak tick ", i + 1, " ms_so_far=", (Time.get_ticks_usec() - t_start) / 1000)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t_start) / 1000.0
	var per_tick: float = elapsed_ms / float(ticks)
	var alive_units: int = 0
	var alive_soldiers: int = 0
	for u in game.units:
		if u.alive:
			alive_units += 1
			if u.role == "inf":
				alive_soldiers += u.alive_soldier_count()
	print("SOAK_BIG RESULT: units=%d soldiers=%d ticks=%d elapsed=%.1fs ms/tick=%.2f alive_units=%d alive_soldiers=%d budget=%.0f" % [game.units.size(), soldiers_n, ticks, elapsed_ms / 1000.0, per_tick, alive_units, alive_soldiers, BUDGET_MS])
	var okc: bool = game.units.size() >= 180 and per_tick <= BUDGET_MS
	if per_tick > BUDGET_MS:
		print("FAIL  soak_big exceeded budget: %.2f ms/tick > %.1f" % [per_tick, BUDGET_MS])
	quit(0 if okc else 1)
