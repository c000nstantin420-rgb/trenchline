extends SceneTree
## Wave 9 P26: standalone performance report (Giant boot/sim/fog/200-unit/Save-Load/memory).
## Prints measurements + gate status; exits 0 unless the harness itself errors.
## Run: godot --headless --path . --script tests/perf_gate.gd
const Data = preload("res://scripts/data.gd")
const DT := 1.0 / 30.0
var gates: Array = []

func gate(name: String, val: float, limit: float, unit: String = "ms") -> void:
	var okg: bool = val <= limit
	gates.append([name, okg])
	print("PERF  %-28s %8.2f %s (limit %.2f)  %s" % [name, val, unit, limit, "PASS" if okg else "FAIL"])

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Data.set_map("giant"); Data.MAP_ID = "giant"; Data.MAP_SEED = 0; Data.MODE = "giant"; Data.AI_LEVEL = 1; Data.CAP_SET = 60
	var t0: int = Time.get_ticks_usec()
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var boot_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	gate("giant_boot_headless", boot_ms, 8000.0)
	game.manual_sim = true
	game.ai_enabled = false
	game.ai.enabled = false
	game.state = "menu"
	game.start_game()
	await process_frame
	# start sim cost (48 units barracks quiet)
	var ts: int = Time.get_ticks_usec()
	for i in 30:
		game.sim_step(DT)
	var start_ms: float = float(Time.get_ticks_usec() - ts) / 1000.0 / 30.0
	gate("sim_giant_start", start_ms, 12.0)
	# fog compute (force motion signature change)
	game.fog._last_motion = -1e30
	game.fog.acc = 0.0
	var tf: int = Time.get_ticks_usec()
	game.fog.tick(game, 0.3)
	var fog_compute_ms: float = float(Time.get_ticks_usec() - tf) / 1000.0
	var tf2: int = Time.get_ticks_usec()
	for i in 30:
		game.fog.acc = 0.0
		game.fog.tick(game, 0.26)
	var fog_tick_ms: float = float(Time.get_ticks_usec() - tf2) / 1000.0 / 30.0
	gate("fog_tick_idle_skip", fog_tick_ms, 10.0)
	print("PERF  fog_compute_full            %8.2f ms (report only, gate is tick <=10)" % fog_compute_ms)
	# Save + Load (same map reuse)
	if game.save_sys.has_save():
		game.save_sys.delete_save()
	var ok_s: bool = game.save_sys.save_file()
	var save_ms: float = game.save_sys.last_save_ms
	var dd: Dictionary = game.save_sys.read_file()
	var ok_l: bool = game.save_sys.restore(dd)
	var load_ms: float = game.save_sys.last_load_ms
	gate("save_file", save_ms, 1500.0)
	gate("load_restore", load_ms, 1500.0)
	print("PERF  save_ok=%s load_ok=%s file_bytes=%d" % [str(ok_s), str(ok_l), int(FileAccess.get_file_as_bytes("user://save_giant.json").size()) if game.save_sys.has_save() else 0])
	game.save_sys.delete_save()
	# 200 unit / 600 soldier stress: spawn to 200 units around both HQs, 30 ticks
	var w = game.world
	for u in game.units.duplicate():
		u.alive = false
		game.units.erase(u)
		u.free()
	game.soldiers.clear(); game._sgrid.clear()
	var h0 = game.hq_of(0); var h1 = game.hq_of(1)
	for i in 120:
		var team: int = 0 if i < 60 else 1
		var hq = h0 if team == 0 else h1
		var ang: float = float(i % 12) * 0.5
		var rad: float = 400.0 + float(int(i / 12)) * 70.0
		var u = game.spawn_unit("rifle", team, w.nearest_free_point(hq.position + Vector2(cos(ang), sin(ang)) * rad))
		if u != null:
			u.order_hold()
	for i in 80:
		var team2: int = 0 if i < 40 else 1
		var hq2 = h0 if team2 == 0 else h1
		var ang2: float = float(i % 10) * 0.6
		var rad2: float = 650.0 + float(int(i / 10)) * 60.0
		var u2 = game.spawn_unit("tank", team2, w.nearest_free_point(hq2.position + Vector2(cos(ang2), sin(ang2)) * rad2))
		if u2 != null:
			u2.order_hold()
	var units_n: int = game.units.size()
	var sol_n: int = game.soldiers.size()
	var ts2: int = Time.get_ticks_usec()
	for i in 30:
		game.sim_step(DT)
	var stress_ms: float = float(Time.get_ticks_usec() - ts2) / 1000.0 / 30.0
	gate("sim_200_units_stress", stress_ms, 22.0)
	print("PERF  stress_units=%d soldiers=%d" % [units_n, sol_n])
	var mem_mb: float = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	print("PERF  memory_static_mb            %8.1f MB" % mem_mb)
	var passed_g: int = 0
	for g in gates:
		if bool(g[1]):
			passed_g += 1
	print("PERF_GATES: %d/%d passed (draws/fps measured in webtest_giant; chunk rebuild not measured headless)" % [passed_g, gates.size()])
	quit(0)
