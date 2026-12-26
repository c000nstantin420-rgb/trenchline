extends RefCounted
## Wave 8 P22: Giant Front campaign module — preconfigured front, quiet phase, escalation stages,
## power-attack warnings, capital/industry victory conditions and autosave pacing.
const Data = preload("res://scripts/data.gd")

var game = null
var active: bool = false
var quiet: bool = true
var escalation: int = 0
var quiet_time: float = Data.GIANT_QUIET
var light_waves: int = 0
var last_light_t: float = -999.0
var power_attacks: int = 0
var power_waves: int = 0
var next_power_t: float = Data.GIANT_POWER_FIRST
var pending_attack: Dictionary = {}
var threatened_city: int = -1
var autosave_acc: float = 0.0
var autosave_count: int = 0
var autosave_interval: float = 60.0
var industry_goal: bool = false
var front_mid: Vector2 = Vector2.ZERO
var front_dir: Vector2 = Vector2.RIGHT
var army_counts: Array = [0, 0]
var _contact_done: bool = false


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	active = false
	quiet = true
	escalation = 0
	quiet_time = Data.GIANT_QUIET
	light_waves = 0
	last_light_t = -999.0
	power_attacks = 0
	power_waves = 0
	next_power_t = Data.GIANT_POWER_FIRST
	pending_attack = {}
	threatened_city = -1
	autosave_acc = 0.0
	autosave_count = 0
	autosave_interval = 60.0
	industry_goal = false
	army_counts = [0, 0]
	_contact_done = false


func _hq(team: int):
	return game.hq_of(team)


# ------------------------------------------------------------ start setup

func start_giant(nato_hq, op_hq) -> void:
	active = true
	quiet = true
	escalation = 0
	army_counts = [0, 0]
	if nato_hq != null and op_hq != null:
		front_mid = nato_hq.position.lerp(op_hq.position, 0.5)
		front_dir = (op_hq.position - nato_hq.position).normalized()
	game.world._giant_preplace()
	_assign_industry(nato_hq, op_hq)
	_assign_zones(nato_hq, op_hq)
	_assign_cities()
	# reserves + prestige + expeditionary stocks
	for t in 2:
		game.pools[t]["men"] = float(game.pools[t].get("men", 0.0)) + Data.GIANT_RESERVE_MEN
		game.pools[t]["fuel"] = float(game.pools[t].get("fuel", 0.0)) + 250.0
		game.pools[t]["ammo"] = float(game.pools[t].get("ammo", 0.0)) + 250.0
		game.pools[t]["cash"] = float(game.pools[t].get("cash", 0.0)) + 220.0
	game.prestige = [Data.GIANT_PRESTIGE, Data.GIANT_PRESTIGE]
	if game.tech != null:
		for t in 2:
			game.tech.done[t]["air_superiority"] = true
	if game.automation != null:
		game.automation.set_policy(0, "auto_logistics", "auto")
		game.automation.set_policy(1, "auto_logistics", "auto")
	_armies(nato_hq, op_hq)
	game.bus.emit("giant_started", {"mid": front_mid})


func _assign_industry(nato_hq, op_hq) -> void:
	if nato_hq == null or op_hq == null:
		return
	for b in game.world.buildings:
		if not b.alive or int(b.team) >= 0:
			continue
		if not (b.kind in ["oil", "factory", "station", "refinery", "power_plant", "comms_tower", "water_works", "airfield"]):
			continue
		if b.kind == "airfield":
			continue  # preplace already assigned the nearest two
		var d0: float = b.position.distance_to(nato_hq.position)
		var d1: float = b.position.distance_to(op_hq.position)
		if d0 + 650.0 < d1:
			b.team = 0
			b.refresh_team_tex()
		elif d1 + 650.0 < d0:
			b.team = 1
			b.refresh_team_tex()


func _assign_zones(nato_hq, op_hq) -> void:
	if nato_hq == null or op_hq == null:
		return
	for z in game.world.zones:
		var c: Vector2 = z["center"]
		var d0: float = c.distance_to(nato_hq.position)
		var d1: float = c.distance_to(op_hq.position)
		if str(z["name"]).begins_with("REFINERY"):
			var rb = _refinery_near(c)
			if rb != null and int(rb.team) >= 0:
				z["owner"] = int(rb.team)
				z["prog"] = 1.0
				z["prog_team"] = int(rb.team)
				continue
		if d0 + 650.0 < d1:
			z["owner"] = 0
			z["prog"] = 1.0
			z["prog_team"] = 0
		elif d1 + 650.0 < d0:
			z["owner"] = 1
			z["prog"] = 1.0
			z["prog_team"] = 1
		else:
			z["owner"] = -1
			z["prog"] = 0.0
			z["prog_team"] = -1


func _refinery_near(pos: Vector2):
	var best = null
	var bd: float = 320.0
	for b in game.world.buildings:
		if b.alive and b.kind == "refinery":
			var d: float = b.position.distance_to(pos)
			if d < bd:
				bd = d
				best = b
	return best


func _assign_cities() -> void:
	if game.civilians == null:
		return
	game.civilians._refresh_houses()
	threatened_city = -1
	var best_d: float = 1e12
	for i in game.civilians.cities.size():
		var c: Dictionary = game.civilians.cities[i]
		c["threatened"] = false
		var d: float = Vector2(c["center"]).distance_to(front_mid)
		if d < best_d:
			best_d = d
			threatened_city = i
	if threatened_city >= 0:
		game.civilians.cities[threatened_city]["threatened"] = true
		game.civilians.cities[threatened_city]["supplies"] = 0.82
		if threatened_city < game.world.towns.size():
			game.world.towns[threatened_city]["threatened"] = true
		game.notify("%s is threatened at the front edge" % str(game.civilians.cities[threatened_city].get("name", "Town")), Color(1.0, 0.78, 0.45))


func _front_side(team: int) -> Vector2:
	return front_mid + front_dir * (-8.0 * 32.0 if team == 0 else 8.0 * 32.0)


func _armies(nato_hq, op_hq) -> void:
	for team in 2:
		var hq = nato_hq if team == 0 else op_hq
		if hq == null:
			continue
		var roster: Array = ["tank", "tank", "ifv", "ifv", "howitzer", "mlrs", "aa",
			"rifle", "rifle", "rifle", "rifle", "at", "at", "engineer", "engineer",
			"medic", "sniper", "manpads", "truck", "truck"]
		var dir: Vector2 = (Data.map_center() - hq.position).normalized()
		var right: Vector2 = dir.rotated(PI * 0.5)
		var fside: Vector2 = front_dir.rotated(PI * 0.5)
		var trucks: Array = []
		var n: int = 0
		for i in roster.size():
			var kind: String = str(roster[i])
			var pos: Vector2
			if i < 4:
				# forward garrison: two rifle, one tank, one engineer on the own trench line
				var wps: Array = [Vector2(-4.5, -1.5), Vector2(3.5, 0.5), Vector2(-1.0, -2.5), Vector2(4.5, 2.0)]
				pos = game.world.nearest_free_point(_front_side(team) + fside * (float(wps[i].x) * 32.0) + front_dir * (float(wps[i].y) * 32.0))
			else:
				var ang: float = float(i) * 0.72 + (0.0 if team == 0 else 0.4)
				var rad: float = 155.0 + float(i % 4) * 62.0
				pos = game.world.nearest_free_point(hq.position + right * (cos(ang) * rad * 1.25) + dir * (120.0 + sin(ang) * rad))
			var u = game.spawn_unit(kind, team, pos)
			if u != null:
				n += 1
				if kind == "truck":
					trucks.append(u)
				if i < 4:
					u.order_hold()
		# air wing parked at the airfield + ground crew inside CREW_RADIUS
		var af = null
		for b in game.world.buildings:
			if b.alive and b.kind == "airfield" and int(b.team) == team:
				af = b
				break
		if af != null:
			var ap: Vector2 = af.position
			for k in 3:
				var ak: String = ["heli_atk", "heli_transport", "jet_strike"][k]
				var au = game.spawn_unit(ak, team, game.world.nearest_free_point(ap + Vector2(60.0 + float(k) * 46.0, 64.0)))
				if au != null:
					n += 1
					au.set_meta("giant_air", true)
			var crew = game.spawn_unit("rifle", team, game.world.nearest_free_point(ap + Vector2(0.0, 68.0)))
			if crew != null:
				n += 1
				crew.set_meta("giant_crew", true)
		# trucks start on explicit supply runs; auto_logistics keeps reassigning afterwards
		var depots: Array = []
		for b in game.world.buildings:
			if b.alive and b.kind == "depot" and int(b.team) == team:
				depots.append(b)
		for ti in trucks.size():
			var depot = null
			if not depots.is_empty():
				depot = depots[ti % depots.size()]
			elif hq != null:
				depot = hq
			if depot != null:
				trucks[ti].order_supply_route(depot)
		army_counts[team] = n


# ------------------------------------------------------------ tick

func tick(dt: float) -> void:
	if not active or game == null or game.state != "play":
		return
	var t: float = float(game.time_s)
	if t < quiet_time:
		quiet = true
		if t >= 24.0 and t - last_light_t >= 34.0 and light_waves < 3:
			last_light_t = t
			_spawn_light_wave()
		return
	if quiet:
		quiet = false
		game.notify("Quiet phase over — OPFOR escalates!", Color(1.0, 0.55, 0.4))
		game.bus.emit("giant_quiet_end", {})
	var stage: int = clampi(1 + int((t - quiet_time) / Data.GIANT_ESC_STEP), 1, 4)
	if stage != escalation:
		escalation = stage
		game.notify("Escalation stage %d — heavier waves, artillery and air support" % stage, Color(1.0, 0.7, 0.35))
		game.bus.emit("giant_escalation", {"stage": stage})
	# power attack warnings + follow-through
	if pending_attack.is_empty():
		if t >= next_power_t and game.civilians != null and game.civilians.pending[0].size() < 2:
			_begin_power_attack(t)
	else:
		if t >= float(pending_attack.get("due", 1e9)):
			_resolve_power_attack(t)
	_check_end()
	# autosave once per 60 s of play
	if bool(game.autosave_enabled) and ((not game.manual_sim) or bool(game.get("autosave_test"))):
		autosave_acc += dt
		if autosave_acc >= autosave_interval:
			autosave_acc = 0.0
			if game.save_sys != null:
				var ok_s: bool = game.save_sys.save_file()
				if ok_s:
					autosave_count += 1
					game.bus.emit("autosave", {"count": autosave_count})


func wave_scale() -> float:
	if escalation <= 0:
		return 1.0
	return [1.0, 1.15, 1.32, 1.55, 1.8][clampi(escalation, 0, 4)]


func _spawn_light_wave() -> void:
	var enemy_hq = _hq(1)
	if enemy_hq == null:
		return
	# probe a neutral/player zone near the front — never the NATO HQ
	var target: Vector2 = Data.map_center()
	var best_d: float = 1e12
	for z in game.world.zones:
		if int(z["owner"]) == 1:
			continue
		var zd: float = Vector2(z["center"]).distance_to(enemy_hq.position)
		if zd < best_d:
			best_d = zd
			target = Vector2(z["center"])
	var n: int = 1 + (light_waves % 2)
	for k in n:
		var p: Vector2 = game.world.nearest_free_point(_front_side(1) + Vector2(-60.0 + float(k) * 70.0, 80.0 + float(k) * 36.0))
		var u = game.spawn_unit("rifle", 1, p)
		if u != null:
			u.set_meta("giant_light", true)
			u.order_move(target + Vector2(_rng_x(40.0), _rng_x(40.0)), true)
	light_waves += 1
	if not _contact_done:
		_contact_done = true
		game.notify("Contact — OPFOR patrols probe the front line", Color(0.95, 0.82, 0.5))
		game.bus.emit("giant_contact", {})


func _rng_x(amp: float) -> float:
	if game != null and game._rng != null:
		return game._rng.randf_range(-amp, amp)
	return 0.0


func _pick_attack_region() -> Dictionary:
	var zs: Array = game.world.zones
	if zs.is_empty():
		return {"id": -1, "name": "FRONT", "center": Data.map_center()}
	var idx: int = 0
	if game._rng != null:
		idx = int(game._rng.randi_range(0, zs.size() - 1))
	var z: Dictionary = zs[idx]
	return {"id": int(z.get("id", idx)), "name": str(z.get("name", "ZONE %d" % idx)), "center": Vector2(z["center"])}


func _begin_power_attack(t: float) -> void:
	var reg: Dictionary = _pick_attack_region()
	pending_attack = {"due": t + Data.GIANT_POWER_WARN, "region": reg["name"], "zone_id": reg["id"], "center": reg["center"], "warned_at": t}
	power_attacks += 1
	var card: Dictionary = {
		"card_kind": "power_attack",
		"title": "POWER ATTACK WARNING — " + str(reg["name"]),
		"text": "OPFOR is massing for a power attack in region %s. ETA %d s. Brace your line or counter with air/artillery." % [str(reg["name"]), int(Data.GIANT_POWER_WARN)],
		"options": [
			{"id": "brace", "label": "BRACE", "desc": "Dig in and prepare the defence of " + str(reg["name"]), "risk": "medium"},
			{"id": "wait", "label": "ACKNOWLEDGE", "desc": "Keep current orders, no automatic change", "risk": "none"},
		],
	}
	if game.civilians != null:
		game.civilians.add_card(0, card)
	game.notify("POWER ATTACK WARNING: %s — ETA %d s" % [str(reg["name"]), int(Data.GIANT_POWER_WARN)], Color(1.0, 0.5, 0.35))
	game.bus.emit("power_attack_warning", pending_attack)


func _resolve_power_attack(t: float) -> void:
	var ctr: Vector2 = pending_attack.get("center", Data.map_center())
	var ohq = _hq(1)
	var base: Vector2 = ctr
	if ohq != null:
		base = ohq.position.lerp(ctr, 0.35)
	for i in 4:
		var kind: String = ["rifle", "rifle", "tank", "ifv"][i]
		var p: Vector2 = game.world.nearest_free_point(base + Vector2(float((i % 2) * 60 - 30), float(int(i / 2) * 50 - 25)))
		var u = game.spawn_unit(kind, 1, p)
		if u != null:
			u.set_meta("giant_power", true)
			u.order_move(ctr + Vector2(_rng_x(90.0), _rng_x(90.0)), true)
			power_waves += 1
	game.notify("POWER ATTACK — %s is being hit!" % str(pending_attack.get("region", "FRONT")), Color(1.0, 0.42, 0.32))
	game.bus.emit("power_attack_launched", pending_attack)
	pending_attack = {}
	next_power_t = t + Data.GIANT_POWER_INTERVAL


# ------------------------------------------------------------ victory conditions

func capitals_held(team: int) -> int:
	if game.civilians == null:
		return 0
	var held: int = 0
	for c in game.civilians.cities:
		var houses: Array = c["houses"]
		var total: int = 0
		var own: int = 0
		for b in houses:
			if is_instance_valid(b) and b.alive:
				total += 1
				if int(b.team) == team:
					own += 1
		if total > 0 and own >= total:
			held += 1
	return held


func capitals_lost_to(team: int) -> int:
	return capitals_held(1 - team)


func all_cities_fallen_to(team: int) -> bool:
	if game.civilians == null or game.civilians.cities.is_empty():
		return false
	for c in game.civilians.cities:
		if not (bool(c.get("capitulated", false)) or int(c.get("owner", -1)) == team):
			return false
	return true


func vp_win_ok(team: int) -> bool:
	if float(game.vp[team]) < game.vp_win_value - 0.001:
		return false
	return capitals_held(team) >= Data.GIANT_CAPITALS_NEEDED


func industry_wrecked(team: int) -> bool:
	var n: int = 0
	for b in game.world.buildings:
		if b.alive and b.kind in ["refinery", "factory"] and int(b.team) == team:
			n += 1
	return n == 0


func _check_end() -> void:
	if game.winner >= 0:
		return
	if vp_win_ok(0):
		game.end_game(0, "VP 100 + %d/%d capitals" % [capitals_held(0), game.civilians.cities.size()])
		return
	if vp_win_ok(1):
		game.end_game(1, "OPFOR reached VP 100 + %d capitals" % capitals_held(1))
		return
	if all_cities_fallen_to(0):
		game.end_game(0, "OPFOR capitulated — all cities taken")
		return
	if all_cities_fallen_to(1):
		game.end_game(1, "NATO capitulated — all cities lost")
		return
	if industry_goal and industry_wrecked(1):
		game.end_game(0, "OPFOR industry destroyed")
