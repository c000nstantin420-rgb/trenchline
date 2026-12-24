extends SceneTree
## Headless AI soak: godot --headless --path . --script tests/soak.gd -- [minutes]
const Data = preload("res://scripts/data.gd")
const DT := 1.0 / 30.0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var minutes: float = 3.0
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		minutes = float(args[0])
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.manual_sim = true
	game.start_game()
	await process_frame
	var n: int = int(minutes * 60.0 / DT)
	var t0: int = Time.get_ticks_msec()
	for i in n:
		game.sim_step(DT)
	var t1: int = Time.get_ticks_msec()
	var c0: int = 0
	var c1: int = 0
	var kinds: Dictionary = {}
	for u in game.units:
		if u.team == 0:
			c0 += 1
		else:
			c1 += 1
		kinds[u.kind] = int(kinds.get(u.kind, 0)) + 1
	var owned: Dictionary = {0: 0, 1: 0, -1: 0}
	var bld_kinds: Dictionary = {}
	for b in game.world.buildings:
		owned[b.team] = int(owned.get(b.team, 0)) + 1
		if b.has_method("display_name"):
			bld_kinds[b.kind] = int(bld_kinds.get(b.kind, 0)) + 1
	var oc: Dictionary = game.objective_control()
	print("SOAK %.0f min: %.1f s real (%.2f ms/tick)" % [minutes, (t1 - t0) / 1000.0, float(t1 - t0) / float(n)])
	print("state=%s time=%d winner=%d" % [game.state, int(game.time_s), game.winner])
	print("units nato=%d opfor=%d  kinds=%s" % [c0, c1, str(kinds)])
	print("kills nato=%d opfor=%d  built nato=%d opfor=%d  lost nato=%d opfor=%d" % [game.stats["kills"][0], game.stats["kills"][1], game.stats["built"][0], game.stats["built"][1], game.stats["lost"][0], game.stats["lost"][1]])
	print("pools nato=%s opfor=%s" % [str(game.pools[0]), str(game.pools[1])])
	print("vp nato=%.1f opfor=%.1f  control nato=%d opfor=%d total=%d" % [game.vp[0], game.vp[1], oc[0], oc[1], oc["total"]])
	print("buildings owned=%s kinds=%s towns=%s" % [str(owned), str(bld_kinds), str([game.town_controller(0), game.town_controller(1)])])
	var n_depot_ai: int = 0
	var n_trench: int = 0
	for b in game.world.buildings:
		if b.alive and b.team == 1 and b.kind == "depot":
			n_depot_ai += 1
	for i in game.world.strct.size():
		if game.world.strct[i] == Data.S_TRENCH:
			n_trench += 1
	print("opfor depots=%d  trench tiles on map=%d  bridges left=%d" % [n_depot_ai, n_trench, game.world.bridge_hp.size()])
	quit(0)
