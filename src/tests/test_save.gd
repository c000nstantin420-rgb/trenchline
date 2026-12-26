extends SceneTree
## Wave 8 P22: Save/Load roundtrip equivalence (pools, units, soldiers, tech, policies, zones, fog),
## gzip file format, autosave and menu Continue path.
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

func _unit_summary(game) -> Array:
	var out: Array = []
	for u in game.units:
		if not is_instance_valid(u) or not u.alive:
			continue
		out.append({
			"kind": u.kind, "team": int(u.team), "x": float(u.position.x), "y": float(u.position.y),
			"hp": float(u.hp), "ammo": float(u.ammo), "fuel": float(u.fuel),
			"era": int(u.era), "ammo_mode": str(u.ammo_mode),
			"sol": u.alive_soldier_count() if u.role == "inf" else 0,
			"route": u.route_target != null, "gar": u.garrison != null,
		})
	return out

func _compare_units(a: Array, b: Array, label: String) -> bool:
	if a.size() != b.size():
		print("  unit count %d vs %d" % [a.size(), b.size()])
		return false
	for i in a.size():
		var ua: Dictionary = a[i]
		var ub: Dictionary = b[i]
		for k in ["kind", "team", "era", "ammo_mode", "sol", "route", "gar"]:
			if str(ua[k]) != str(ub[k]):
				print("  unit %d %s %s vs %s" % [i, k, str(ua[k]), str(ub[k])])
				return false
		for k in ["x", "y", "hp", "ammo", "fuel"]:
			if absf(float(ua[k]) - float(ub[k])) > 0.05:
				print("  unit %d %s %.3f vs %.3f" % [i, k, float(ua[k]), float(ub[k])])
				return false
	return true

func _run() -> void:
	Data.set_map("giant")
	Data.MAP_ID = "giant"
	Data.MAP_SEED = 0
	Data.MODE = "giant"
	Data.AI_LEVEL = 1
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
	if game.save_sys.has_save():
		game.save_sys.delete_save()
	ok(game.save_sys != null and not game.save_sys.has_save(), "save system ready, no stale save")
	# ---- mutate into a distinctive mid-campaign state
	for i in 12:
		game.sim_step(1.0 / 30.0)
	game.time_s = 47.25
	game.pools[0]["cash"] = 913.0
	game.pools[0]["research"] = 77.0
	game.pools[1]["men"] = 900.0
	game.vp = [42.5, 17.25]
	game.prestige = [31.0, 22.0]
	game.tech.done[0]["logistics"] = true
	game.tech.done[0]["armor_plates"] = true
	game.tech.upgrades[0]["armor_kit"] = true
	game.tech.cur[0] = "apfsds"
	game.tech.prog[0] = 0.63
	game.automation.set_policy(0, "auto_logistics", "auto")
	game.automation.set_policy(0, "auto_drone_route", "ask")
	game.automation.set_policy(1, "auto_links", "auto")
	game.world.zones[0]["owner"] = 0
	game.world.zones[0]["prog"] = 0.42
	game.world.zones[0]["prog_team"] = 0
	game.world.zones[1]["owner"] = 1
	game.world.zones[1]["prog"] = 0.9
	game.world.zones[1]["prog_team"] = 1
	var extra = game.spawn_unit("tank", 0, game.world.nearest_free_point(game.hq_of(0).position + Vector2(200.0, 50.0)))
	extra.ammo_mode = "heat"
	extra.era = 0
	extra.hp = 333.0
	var extra2 = game.spawn_unit("rifle", 1, game.world.nearest_free_point(game.hq_of(1).position + Vector2(-160.0, 80.0)))
	extra2.soldiers[0].alive = false
	extra2._sync_from_soldiers()
	var fog_hash_before: int = hash(game.fog.vis0) ^ (hash(game.fog.exp0) * 7)
	var units0: Array = _unit_summary(game)
	var pools0: Array = [game.pools[0].duplicate(true), game.pools[1].duplicate(true)]
	var tech0: Dictionary = {"done": game.tech.done.duplicate(true), "upgrades": game.tech.upgrades.duplicate(true), "cur": game.tech.cur.duplicate(), "prog": game.tech.prog.duplicate()}
	var rules0: Array = game.automation.rules.duplicate(true)
	var zones0: Array = []
	for z in game.world.zones:
		zones0.append([int(z["owner"]), float(z["prog"]), int(z["prog_team"])])
	# ---- save file timing + existence
	var ok_save: bool = game.save_sys.save_file()
	ok(ok_save and game.save_sys.has_save(), "save file written")
	var fbytes: PackedByteArray = FileAccess.get_file_as_bytes("user://save_giant.json")
	ok(fbytes.size() > 1000 and fbytes.size() < 1500000, "gzip save compact", "%d bytes" % fbytes.size())
	ok(fbytes.size() >= 2 and fbytes[0] != 123 and fbytes[1] != 34, "save is compressed (not plaintext JSON)", "%d %d" % [fbytes[0] if fbytes.size() > 0 else -1, fbytes[1] if fbytes.size() > 1 else -1])
	print("  SAVE file_ms=%.0f load_budget_ms=1500 bytes=%d" % [game.save_sys.last_save_ms, fbytes.size()])
	# ---- destroy state
	game.pools[0]["cash"] = 1.0
	game.pools[0]["research"] = 0.0
	game.tech.done[0].clear()
	game.tech.upgrades[0].clear()
	game.tech.cur[0] = ""
	game.automation.set_policy(0, "auto_logistics", "off")
	game.automation.set_policy(0, "auto_drone_route", "off")
	game.world.zones[0]["owner"] = 1
	game.world.zones[0]["prog"] = 0.99
	game.world.zones[1]["owner"] = 0
	game.time_s = 999.0
	game.vp = [0.0, 0.0]
	game.spawn_unit("tank", 1, game.world.nearest_free_point(game.world.center() + Vector2(300, 0)))
	game.fog.vis0.fill(0)
	# ---- load from disk + compare roundtrip
	var data: Dictionary = game.save_sys.read_file()
	var ok_load: bool = game.save_sys.restore(data)
	ok(ok_load, "save restored from disk")
	var load_ms: float = game.save_sys.last_load_ms
	print("  LOAD ms=%.0f" % load_ms)
	ok(load_ms < 1500.0, "load under 1.5 s budget", "%.0f ms" % load_ms)
	ok(is_equal_approx(float(game.time_s), 47.25) and is_equal_approx(float(game.vp[0]), 42.5) and is_equal_approx(float(game.vp[1]), 17.25), "time + VP restored", "%.2f / %s" % [game.time_s, str(game.vp)])
	var pools_ok: bool = true
	for t in 2:
		for k in pools0[t].keys():
			if absf(float(game.pools[t].get(k, -1.0)) - float(pools0[t][k])) > 0.01:
				pools_ok = false
				print("  pool %d %s %s vs %s" % [t, k, str(game.pools[t].get(k, null)), str(pools0[t][k])])
	ok(pools_ok, "pools restored identically")
	ok(float(game.prestige[0]) == 31.0 and float(game.prestige[1]) == 22.0, "prestige restored")
	var units1: Array = _unit_summary(game)
	ok(_compare_units(units0, units1, "roundtrip"), "units (kinds/teams/positions/hp/ammo/fuel/era/mode/soldiers/routes) restored", "%d units" % units1.size())
	ok(game.tech.done[0].get("logistics", false) and game.tech.done[0].get("armor_plates", false) and game.tech.upgrades[0].get("armor_kit", false), "tech unlocks + upgrades restored")
	ok(str(game.tech.cur[0]) == "apfsds" and absf(float(game.tech.prog[0]) - 0.63) < 0.01, "tech research progress restored", "%s %.2f" % [str(game.tech.cur[0]), float(game.tech.prog[0])])
	ok(game.automation.policy(0, "auto_logistics") == "auto" and game.automation.policy(0, "auto_drone_route") == "ask" and game.automation.policy(1, "auto_links") == "auto", "automation policy rules restored")
	var zones_ok: bool = true
	for i in mini(zones0.size(), game.world.zones.size()):
		var z: Dictionary = game.world.zones[i]
		if int(z["owner"]) != int(zones0[i][0]) or absf(float(z["prog"]) - float(zones0[i][1])) > 0.01 or int(z["prog_team"]) != int(zones0[i][2]):
			zones_ok = false
			print("  zone %d mismatch %s vs %s" % [i, str(z), str(zones0[i])])
	ok(zones_ok, "zones (owners + progress) restored")
	var fog_hash_after: int = hash(game.fog.vis0) ^ (hash(game.fog.exp0) * 7)
	ok(fog_hash_before == fog_hash_after, "fog visibility restored")
	var gar_ok: bool = true
	for b in game.world.buildings:
		if b.alive and b.kind == "hq":
			var garr: int = b.garrison.size()
			# HQ guards may exist; just ensure no dangling invalid refs
			for gu in b.garrison:
				if not is_instance_valid(gu) or not gu.alive:
					gar_ok = false
	ok(gar_ok, "building garrison references valid after restore")
	# ---- second save/load via menu path (same map -> start_game with PENDING_SAVE)
	game.state = "menu"
	var ok_cont: bool = game.load_last_save()
	await process_frame
	ok(ok_cont and game.state == "play", "menu Continue loads save into play", "state=" + str(game.state))
	ok(is_equal_approx(float(game.pools[0]["cash"]), 913.0) and is_equal_approx(float(game.time_s), 47.25), "Continue path restores pools/time", "cash=%.0f t=%.2f" % [float(game.pools[0].get("cash", 0.0)), float(game.time_s)])
	ok(_compare_units(units0, _unit_summary(game), "continue"), "Continue path restores units")
	# ---- autosave after 60 s
	game.save_sys.delete_save()
	game.autosave_test = true
	game.giant.autosave_acc = 59.8
	game.giant.autosave_count = 0
	game.time_s = 200.0
	game.giant.tick(0.3)
	ok(game.giant.autosave_count == 1 and game.save_sys.has_save(), "autosave fires after 60 s", "count=%d" % game.giant.autosave_count)
	ok(game.giant.autosave_acc < 1.0, "autosave accumulator reset")
	game.save_sys.delete_save()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
