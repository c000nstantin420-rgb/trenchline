extends SceneTree
## Balance matrix: godot --headless --path . --script tests/soak_matrix.gd -- [minutes]
const Data = preload("res://scripts/data.gd")
const DT := 1.0 / 30.0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var minutes: float = 1.0
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		minutes = float(args[0])
	var cfgs: Array = [
		["valley", "skirmish", 0, "Easy"],
		["valley", "skirmish", 1, "Normal"],
		["valley", "skirmish", 2, "Hard"],
		["river", "mission_river", 1, "River"],
		["city", "mission_town", 1, "City"],
		["valley", "mission_stand", 2, "LastStand"],
		["giant", "skirmish", 1, "Giant"],
	]
	for cfg in cfgs:
		Data.MAP_ID = cfg[0]
		Data.MAP_SEED = 0
		Data.MODE = cfg[1]
		Data.AI_LEVEL = cfg[2]
		Data.START_RES = 1
		Data.CAP_SET = 60
		var game = load("res://main.tscn").instantiate()
		root.add_child(game)
		await process_frame
		await process_frame
		game.manual_sim = true
		game.start_game()
		await process_frame
		var n: int = int(minutes * 60.0 / DT)
		var t_first_kill: float = -1.0
		var t0: int = Time.get_ticks_msec()
		for i in n:
			game.sim_step(DT)
			if t_first_kill < 0.0 and (int(game.stats["kills"][0]) + int(game.stats["kills"][1])) > 0:
				t_first_kill = game.time_s
		var t1: int = Time.get_ticks_msec()
		var nato: int = 0
		var opfor: int = 0
		for u in game.units:
			if u.team == 0:
				nato += 1
			else:
				opfor += 1
		var oc: Dictionary = game.objective_control()
		print("MATRIX %-9s %-8s state=%-4s winner=%2d t=%3d kills=%s lost=%s units=%d/%d vp=%.0f:%.0f ground=%d first_kill=%s ms_tick=%.1f" % [
			str(cfg[3]), str(cfg[0]), game.state, game.winner, int(game.time_s),
			str(game.stats["kills"]), str(game.stats["lost"]), nato, opfor,
			float(game.vp[0]), float(game.vp[1]), int(oc[0]),
			("%.0fs" % t_first_kill) if t_first_kill > 0.0 else "none",
			float(t1 - t0) / float(n)])
		game.queue_free()
		await process_frame
		await process_frame
	quit(0)
