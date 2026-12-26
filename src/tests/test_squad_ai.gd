extends SceneTree
## Wave 7 P21: squad AI — cover switch, flank waypoints (>60°), retreat (cohesion/fear, no_retreat), focus fire.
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
	game.sel = []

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
	var sa = game.squad_ai
	var hq = game.hq_of(0)
	ok(sa != null and game.mods.has("squad_ai"), "squad_ai module registered")
	clear_units(game)
	# ---- choose cover (trench cell nearby)
	var p0: Vector2 = w.nearest_free_point(hq.position + Vector2(260.0, -130.0))
	var sq = game.spawn_unit("rifle", 0, p0)
	sq.position = p0
	var c0: Vector2i = w.cell_of(p0)
	var cov_cur: float = w.cover_at(c0, true)
	var tc := Vector2i(c0.x + 3, c0.y)
	if w.in_bounds(tc.x, tc.y) and not w.is_solid_cell(tc):
		w.strct[tc.y * int(Data.MAPW) + tc.x] = Data.S_TRENCH
	var cpt: Vector2 = sa.choose_cover(sq, 6)
	var ccell: Vector2i = w.cell_of(cpt)
	ok(w.cover_at(ccell, true) < cov_cur - 0.05, "choose_cover finds protective cell", "%.2f -> %.2f" % [cov_cur, w.cover_at(ccell, true)])
	# ---- auto tick disabled by default; suppression triggers cover switch when enabled
	sq.suppress = 1.0
	sq.order = {"type": "hold"}
	sa.tick(1.0)
	ok(str(sq.order.get("type", "")) == "hold", "auto tick disabled by default")
	sa.auto_enabled = true
	sq.set_meta("sai_auto", true)
	sa.events.clear()
	sa.tick(1.0)
	ok(str(sq.order.get("type", "")) in ["move", "attack_move"] and not sa.events.is_empty() and str(sa.events[sa.events.size() - 1]["type"]) == "cover", "suppressed squad switches to cover automatically", str(sa.events))
	# ---- flank waypoint >60° around target
	clear_units(game)
	var fp0: Vector2 = w.nearest_free_point(hq.position + Vector2(-260.0, 200.0))
	var fat = game.spawn_unit("at", 0, fp0)
	fat.position = fp0
	var fpos: Vector2 = w.nearest_free_point(fp0 + Vector2(330.0, 0.0))
	var ftank = game.spawn_unit("tank", 1, fpos)
	ftank.position = fpos
	sa.events.clear()
	var orig_pos: Vector2 = fat.position
	ok(sa._has_at(fat), "AT squad detected as anti-armour")
	sa.think(fat, 0.8)
	var wp: Vector2 = fat.order.get("pos", Vector2.ZERO)
	if fat.path.size() > 0:
		wp = fat.path[fat.path.size() - 1]
	ok(str(fat.order.get("type", "")) in ["move", "attack_move"] and not sa.events.is_empty() and str(sa.events[sa.events.size() - 1]["type"]) == "flank", "AT squad flanks a tank when idle", str(sa.events))
	var a1: float = rad_to_deg((orig_pos - ftank.position).angle())
	var a2: float = rad_to_deg((wp - ftank.position).angle())
	var dang: float = absf(rad_to_deg(angle_difference(deg_to_rad(a1), deg_to_rad(a2))))
	ok(dang > 60.0, "flank waypoint deviates >60° from direct approach", "%.1f°" % dang)
	# ---- retreat on cohesion/fear, and no_retreat flag
	clear_units(game)
	var rp: Vector2 = w.nearest_free_point(hq.position + Vector2(120.0, 240.0))
	var rsq = game.spawn_unit("rifle", 0, rp)
	rsq.position = rp
	if rsq.soldiers.size() >= 5:
		for i in range(2, rsq.soldiers.size()):
			rsq.soldiers[i].alive = false
			rsq.soldiers[i].hp = 0.0
	for sd in rsq.soldiers:
		if sd.alive:
			sd.fear = 1.2
	ok(sa.should_retreat(rsq), "low cohesion + high fear triggers retreat")
	sa.events.clear()
	sa.think(rsq, 0.8)
	ok(str(rsq.order.get("type", "")) in ["move", "attack_move"] and not sa.events.is_empty() and str(sa.events[sa.events.size() - 1]["type"]) == "retreat", "retreat order issued", str(sa.events))
	rsq.set_meta("no_retreat", true)
	ok(not sa.should_retreat(rsq), "no_retreat flag suppresses retreat")
	rsq.remove_meta("no_retreat")
	# ---- focus fire prioritises AT / medic squads
	clear_units(game)
	var q0: Vector2 = w.nearest_free_point(hq.position + Vector2(0.0, 300.0))
	var fsq = game.spawn_unit("rifle", 0, q0)
	fsq.position = q0
	var er = game.spawn_unit("rifle", 1, w.nearest_free_point(q0 + Vector2(170.0, 0.0)))
	er.position = q0 + Vector2(170.0, 0.0)
	var em = game.spawn_unit("medic", 1, w.nearest_free_point(q0 + Vector2(170.0, 30.0)))
	em.position = q0 + Vector2(170.0, 30.0)
	var eat = game.spawn_unit("at", 1, w.nearest_free_point(q0 + Vector2(170.0, -30.0)))
	eat.position = q0 + Vector2(170.0, -30.0)
	ok(sa.priority_score(eat, q0) > sa.priority_score(em, q0) and sa.priority_score(em, q0) > sa.priority_score(er, q0), "priority AT > medic > rifle")
	var pick = sa.pick_focus(fsq, [er, em, eat])
	ok(pick == eat, "pick_focus chooses enemy AT team")
	fsq.order_attack(er)
	sa.events.clear()
	sa.think(fsq, 0.8)
	ok(fsq.target == eat and not sa.events.is_empty() and str(sa.events[sa.events.size() - 1]["type"]) == "focus", "focus fire retargets from rifle to AT team", "target=" + (str(fsq.target.kind) if fsq.target != null else "null"))
	sa.reset()
	ok(not sa.auto_enabled and sa.events.is_empty(), "squad_ai.reset restores defaults")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
