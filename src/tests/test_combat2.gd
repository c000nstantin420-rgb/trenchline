extends SceneTree
## Wave 7 P20: armor zones (front/side/rear x1.35/x1.8), AP/HEAT/HE ammo, ERA vs HEAT, crits,
## house floors/artillery collapse/civilian losses, floor distribution, room-clear.
const Data = preload("res://scripts/data.gd")
const Armor = preload("res://scripts/content/armor.gd")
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
	var hq1 = game.hq_of(1)
	clear_units(game)
	# ---- pure angle factors
	var pf: Dictionary = Armor.armor_pen(100.0, 60.0, 80.0, "front", "ap")
	var ps: Dictionary = Armor.armor_pen(100.0, 60.0, 80.0, "side", "ap")
	var pr: Dictionary = Armor.armor_pen(100.0, 60.0, 80.0, "rear", "ap")
	ok(is_equal_approx(float(pf["dmg"]), 75.0), "front zone factor 1.0", str(pf["dmg"]))
	ok(is_equal_approx(float(ps["dmg"]), 101.25), "side zone factor 1.35", str(ps["dmg"]))
	ok(is_equal_approx(float(pr["dmg"]), 135.0), "rear zone factor 1.8", str(pr["dmg"]))
	# ---- hit_zone from geometry
	var tank = game.spawn_unit("tank", 1, w.nearest_free_point(hq1.position + Vector2(200.0, 0.0)))
	tank.heading = 0.0
	ok(Armor.hit_zone(tank, tank.position + Vector2(200.0, 0.0)) == "front", "hit from ahead = front zone")
	ok(Armor.hit_zone(tank, tank.position + Vector2(0.0, 200.0)) == "side", "hit from flank = side zone")
	ok(Armor.hit_zone(tank, tank.position + Vector2(-200.0, 0.0)) == "rear", "hit from behind = rear zone")
	# ---- integration: identical tank takes exactly 1.8x from rear with saturating AP
	clear_units(game)
	var base: Vector2 = w.nearest_free_point(hq1.position + Vector2(300.0, 120.0))
	var t_front = game.spawn_unit("tank", 1, w.nearest_free_point(base + Vector2(-120.0, 0.0)))
	var t_rear = game.spawn_unit("tank", 1, w.nearest_free_point(base + Vector2(140.0, 0.0)))
	t_front.heading = 0.0
	t_rear.heading = 0.0
	var d_front: float = t_front.take_damage(20.0, 200.0, t_front.position + Vector2(150.0, 0.0), "direct", game, "ap")
	var d_rear: float = t_rear.take_damage(20.0, 200.0, t_rear.position + Vector2(-150.0, 0.0), "direct", game, "ap")
	ok(absf(d_front - 30.0) < 0.01, "front AP saturating damage 20*1.5", str(d_front))
	ok(absf(d_rear / maxf(d_front, 0.001) - 1.8) < 0.01, "same tank takes 1.8x damage from behind", "%.2f -> %.2f" % [d_front, d_rear])
	# ---- HEAT reduced by reactive armour (ERA), then full effect; AP unaffected
	var era_tank = game.spawn_unit("tank", 1, w.nearest_free_point(base + Vector2(0.0, 180.0)))
	era_tank.heading = 0.0
	era_tank.era = 1
	var hp0: float = float(era_tank.hp)
	var heat1: float = era_tank.take_damage(100.0, 60.0, era_tank.position + Vector2(150.0, 0.0), "direct", game, "heat")
	ok(int(era_tank.era) == 0 and float(era_tank.hp) < hp0, "first HEAT hit consumes reactive armour")
	var heat2: float = era_tank.take_damage(100.0, 60.0, era_tank.position + Vector2(150.0, 0.0), "direct", game, "heat")
	ok(heat2 > heat1 * 1.5, "HEAT damage rises once ERA is spent", "%.1f -> %.1f" % [heat1, heat2])
	var era2 = game.spawn_unit("tank", 1, w.nearest_free_point(base + Vector2(0.0, 240.0)))
	era2.heading = 0.0
	era2.era = 1
	era2.take_damage(60.0, 60.0, era2.position + Vector2(150.0, 0.0), "direct", game, "ap")
	ok(int(era2.era) == 1, "AP kinetic hit does not trigger ERA")
	var era_pen: Dictionary = Armor.armor_pen(100.0, 60.0, 80.0, "front", "heat", 1)
	var no_era: Dictionary = Armor.armor_pen(100.0, 60.0, 80.0, "front", "heat", 0)
	ok(bool(era_pen["era_used"]) and float(era_pen["dmg"]) < float(no_era["dmg"]) * 0.7, "armor_pen HEAT is countered by reactive armour")
	var he_pen: Dictionary = Armor.armor_pen(100.0, 120.0, 80.0, "front", "he", 0)
	ok(float(he_pen["dmg"]) < float(pf["dmg"]), "HE has poor armour penetration", "%.1f" % float(he_pen["dmg"]))
	# ---- ammo mode weapon payload + 3-cycle
	var amtank = game.spawn_unit("tank", 0, w.nearest_free_point(hq1.position + Vector2(0.0, 260.0)))
	var wmain: Dictionary = amtank.weapons[0]
	amtank.ammo_mode = "ap"
	var wap: Dictionary = amtank._eff_weapon(wmain)
	amtank.ammo_mode = "heat"
	var wheat: Dictionary = amtank._eff_weapon(wmain)
	amtank.ammo_mode = "he"
	var whe: Dictionary = amtank._eff_weapon(wmain)
	ok(str(wap.get("ammo_type", "")) == "ap" and str(wheat.get("ammo_type", "")) == "heat" and str(whe.get("ammo_type", "")) == "he", "shell payloads tag ammo_type")
	ok(float(wheat.get("ap", 0.0)) >= 100.0 and float(whe.get("ap", 0.0)) <= 30.0, "HEAT keeps penetration, HE trades it for blast", "heat ap %.0f he ap %.0f" % [float(wheat.get("ap", 0)), float(whe.get("ap", 0))])
	amtank.ammo_mode = "ap"
	game.sel = [amtank]
	game.toggle_ammo_mode()
	ok(amtank.ammo_mode == "he", "ammo cycle AP -> HE")
	game.toggle_ammo_mode()
	ok(amtank.ammo_mode == "heat", "ammo cycle HE -> HEAT")
	game.toggle_ammo_mode()
	ok(amtank.ammo_mode == "ap", "ammo cycle HEAT -> AP")
	# ---- house floors: 2-floor house takes more hits; collapses raise civilian losses
	clear_units(game)
	var cv = game.civilians
	cv.reset()
	var houses: Array = []
	for b in w.buildings:
		if b.alive and b.kind == "house":
			for c in cv.cities:
				if b.position.distance_to(c["center"]) <= float(c["radius"]) + 140.0:
					houses.append({"b": b, "c": c})
					break
	ok(houses.size() >= 4, "town has enough houses for combat tests", str(houses.size()))
	if houses.size() >= 4:
		var h1 = houses[0]["b"]
		var h2 = houses[1]["b"]
		h1.floors = 1
		h1.floors_max = 1
		h1.hp = h1.max_hp
		h2.floors = 2
		h2.floors_max = 2
		h2.hp = h2.max_hp
		var hits1: int = 0
		while h1.alive and hits1 < 8:
			h1.take_damage(400.0, game)
			hits1 += 1
		var loss_before: float = float(houses[1]["c"]["civ_loss"])
		var hits2: int = 0
		while h2.alive and hits2 < 8:
			h2.take_damage(400.0, game)
			hits2 += 1
		ok(h2.alive == false and hits2 > hits1, "house with 2 floors holds more damage", "1F %d hits, 2F %d hits" % [hits1, hits2])
		ok(float(houses[1]["c"]["civ_loss"]) > loss_before, "floor collapse raises civilian losses", "%.2f -> %.2f" % [loss_before, float(houses[1]["c"]["civ_loss"])])
		ok(game.combat2.floors_collapsed >= 2, "floor collapses tracked")
		# floors distribute garrison across storeys
		var h3 = houses[2]["b"]
		h3.floors = 2
		h3.floors_max = 2
		h3.garrison.clear()
		var ga = game.spawn_unit("rifle", 0, w.nearest_free_point(h3.position + Vector2(-50, 40)))
		var gb = game.spawn_unit("rifle", 0, w.nearest_free_point(h3.position + Vector2(50, 40)))
		h3.add_garrison(ga)
		h3.add_garrison(gb)
		ok(h3.floor_of(ga) == 1 and h3.floor_of(gb) == 2 and h3.floor_of(ga) != h3.floor_of(gb), "garrison squads spread across floors", "%d/%d" % [h3.floor_of(ga), h3.floor_of(gb)])
		# room clear reduces defenders and takes the house
		clear_units(game)
		var h4 = houses[3]["b"]
		h4.garrison.clear()
		h4.team = 1
		h4.refresh_team_tex()
		var dpos: Vector2 = w.nearest_free_point(h4.position + Vector2(0.0, 55.0))
		var defender = game.spawn_unit("rifle", 1, dpos)
		defender.position = h4.position
		defender.visible = false
		defender.order_garrison(h4)
		defender.garrison = h4
		h4.add_garrison(defender)
		var apos: Vector2 = w.nearest_free_point(h4.position + Vector2(80.0, 0.0))
		var attacker = game.spawn_unit("rifle", 0, apos)
		attacker.position = apos
		ok(game.combat2.order_room_clear(attacker, h4), "room-clear order accepted")
		var def0: int = defender.alive_soldier_count()
		var cleared: bool = false
		for i in 900:
			game.sim_step(1.0 / 30.0)
			if h4.team == 0 and game.combat2.room_clears_done >= 1:
				cleared = true
				break
		ok(cleared and h4.team == 0, "room-clear takes the house", "team %d, clears %d" % [int(h4.team), int(game.combat2.room_clears_done)])
		ok((not defender.alive) or defender.alive_soldier_count() < def0, "room-clear reduces defenders", "%d -> %d" % [def0, defender.alive_soldier_count() if defender.alive else 0])
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
