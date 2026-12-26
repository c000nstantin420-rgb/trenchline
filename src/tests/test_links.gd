extends SceneTree
## Wave 3 P12: links — spot_for auto fire (really fires), policies, jam cuts fire, manual route, counter-battery.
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
	if game.terrain != null:
		game.terrain.fire_t.clear()
		game.terrain.gas_clouds.clear()
		game.terrain._spread_acc = 0.0
		game.terrain._dmg_acc = 0.0

func run_sim(game, sec: float, fog_every: bool = true) -> void:
	var n: int = int(sec * 30.0)
	for i in n:
		game.sim_step(1.0 / 30.0)
		if fog_every and i % 10 == 0:
			game.fog.compute(game)

func setup_spot(game, w, hq, off: Vector2, ehp: float = 35.0) -> Array:
	var epos: Vector2 = w.nearest_free_point(hq.position + off)
	var enemy = game.spawn_unit("tank", 1, epos)
	enemy.position = epos
	enemy.hp = ehp
	enemy.heading = PI
	var rp: Vector2 = epos + Vector2(-250, 90)
	var recon = game.spawn_unit("recon", 0, rp)
	recon.position = rp
	recon.battery = 300.0
	recon.max_battery = 300.0
	var hp2: Vector2 = w.nearest_free_point(epos + Vector2(-700, 130))
	var how = game.spawn_unit("howitzer", 0, hp2)
	how.position = hp2
	how.ammo = 300.0
	how.fuel = 120.0
	how.max_fuel = 120.0
	# keep the howitzer busy moving (artillery only auto-fires when idle): any damage must come from the link
	how.order_move(w.nearest_free_point(how.position + Vector2(0, -450)))
	return [enemy, recon, how]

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
	var hq = game.hq_of(0)
	ok(game.links != null and game.mods.has("links"), "links module registered")
	ok(game.automation != null and game.mods.has("automation"), "automation module registered")
	ok(game.automation.policy(0, "auto_spot_fire") == "auto", "default policy auto for spot fire")

	# ---- 1. auto spot fire hits the target
	clear_units(game)
	var cfg: Array = setup_spot(game, w, hq, Vector2(620, -160))
	var enemy = cfg[0]
	var recon = cfg[1]
	var how = cfg[2]
	game.fog.compute(game)
	game.intel.tick(0.6)
	ok(game.intel.tac_contacts(0).size() >= 1, "spotter creates intel contact")
	var lnk = game.links.create_link("spot_for", recon, how, {"range": 1700.0, "cooldown": 1.5})
	ok(lnk["id"] > 0, "spot_for link created")
	var fires0: int = game.links.auto_fires
	var ehp0: float = enemy.hp
	run_sim(game, 14.0)
	ok(game.links.auto_fires > fires0, "spot link issues automatic fire mission", str(game.links.auto_fires))
	ok(not enemy.alive or enemy.hp < ehp0 - 1.0, "auto-fired artillery actually damages the spotted target", "alive=%s hp=%.1f" % [str(enemy.alive), enemy.hp])
	ok(game.links.links_for(0).size() >= 1, "links_for(team) lists team links")

	# ---- 2. policy off blocks auto fire; ask queues without blocking
	clear_units(game)
	game.automation.set_policy(0, "auto_spot_fire", "off")
	cfg = setup_spot(game, w, hq, Vector2(560, 180), 35.0)
	enemy = cfg[0]
	recon = cfg[1]
	how = cfg[2]
	game.fog.compute(game)
	game.intel.tick(0.6)
	game.links.create_link("spot_for", recon, how, {"range": 1700.0, "cooldown": 1.0})
	fires0 = game.links.auto_fires
	run_sim(game, 6.0)
	ok(game.links.auto_fires == fires0, "policy off: no automatic fire mission")
	ok(enemy.alive and absf(enemy.hp - 35.0) < 0.1, "policy off: target untouched")
	game.automation.set_policy(0, "auto_spot_fire", "ask")
	var q0: int = game.automation.pending(0)
	run_sim(game, 2.0)
	ok(game.links.auto_fires == fires0, "policy ask: does not fire automatically")
	ok(game.automation.pending(0) > q0, "policy ask: queues decision without blocking sim", str(game.automation.pending(0)))
	game.automation.set_policy(0, "auto_spot_fire", "auto")

	# ---- 3. jammer cuts the link -> no fire
	clear_units(game)
	cfg = setup_spot(game, w, hq, Vector2(540, -240), 40.0)
	enemy = cfg[0]
	recon = cfg[1]
	how = cfg[2]
	var jp: Vector2 = w.nearest_free_point((recon.position + how.position) * 0.5)
	var jm = game.spawn_unit("jammer", 1, jp)
	jm.position = jp
	game.fog.compute(game)
	game.intel.tick(0.6)
	game.comms.tick(0.6)
	game.links.create_link("spot_for", recon, how, {"range": 1700.0, "cooldown": 1.0})
	fires0 = game.links.auto_fires
	run_sim(game, 7.0)
	ok(not game.comms.link_ok(0, recon.position, how.position), "jammer blocks spotter-arty link")
	ok(game.links.auto_fires == fires0, "jammed link: no automatic fire")
	ok(enemy.alive and absf(enemy.hp - 40.0) < 0.2, "jammed link: target unharmed", "alive=%s hp=%.1f how_order=%s" % [str(enemy.alive), enemy.hp, str(how.order.get("type", ""))])
	# kill jammer -> link re-establishes & fire resumes
	jm.take_damage(9999.0, 100.0, jm.position, "direct", game)
	run_sim(game, 9.0)
	ok(game.links.auto_fires > fires0, "after jammer destroyed auto fire resumes")

	# ---- 4. manual drone route is flown
	clear_units(game)
	var dpos: Vector2 = w.nearest_free_point(hq.position + Vector2(180, 260))
	var dr = game.spawn_unit("recon", 0, dpos)
	dr.position = dpos
	dr.battery = 400.0
	dr.max_battery = 400.0
	var p1: Vector2 = w.nearest_free_point(dr.position + Vector2(280, 0))
	var p2: Vector2 = w.nearest_free_point(dr.position + Vector2(280, 220))
	var rl = game.links.create_link("route", dr, null, {"route": [p1, p2]})
	run_sim(game, 9.0, false)
	ok(dr.position.distance_to(dpos) > 160.0, "drone moved along manual route", "%.0f px" % dr.position.distance_to(dpos))
	ok(int(rl.get("wp", 0)) >= 1 or dr.position.distance_to(p2) < 90.0, "route waypoint advanced", "wp=%s" % str(rl.get("wp")))

	# ---- 5. counter-battery on enemy arty impact
	clear_units(game)
	game.automation.set_policy(0, "auto_counter_battery", "auto")
	var ohp: Vector2 = w.nearest_free_point(hq.position + Vector2(430, 220))
	var own_how = game.spawn_unit("howitzer", 0, ohp)
	own_how.position = ohp
	own_how.ammo = 100.0
	own_how.fuel = 80.0
	own_how.max_fuel = 80.0
	var ehp: Vector2 = w.nearest_free_point(own_how.position + Vector2(700, 120))
	var enemy_how = game.spawn_unit("howitzer", 1, ehp)
	enemy_how.position = ehp
	enemy_how.ammo = 40.0
	enemy_how.fuel = 80.0
	fires0 = game.links.auto_fires
	var aim: Vector2 = own_how.position + Vector2(210, 110)
	game.fire_arty(enemy_how, aim, enemy_how._arty_weapon())
	var dur: float = 0.1
	for s in game.arty_shells:
		dur = maxf(dur, float(s["dur"]))
	ok(dur > 0.3, "enemy shell airborne", "%.2f" % dur)
	run_sim(game, dur + 1.2)
	ok(game.links.auto_fires > fires0, "counter-battery auto fire triggered by enemy arty impact", str(game.links.auto_fires))
	ok(str(own_how.order.get("type", "")) == "attack_ground", "own howitzer ordered to fire at origin", str(own_how.order.get("type", "")))
	ok((own_how.order.get("pos", Vector2.ZERO) as Vector2).distance_to(enemy_how.position) < 60.0, "counter-battery target near enemy origin")

	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
