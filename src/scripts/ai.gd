extends RefCounted
## Ai.gd — OPFOR commander: production, logistics, engineers, guerrilla raids, staged waves, snipers.

const Data = preload("res://scripts/data.gd")

var game = null
var team: int = Data.OPFOR
var enabled: bool = true

var _think_t: float = 1.0
var _wave_t: float = 22.0
var _wave_init: bool = false
var _wave_size: int = 4
var _drone_t: float = 12.0
var _depot_cell: Vector2i = Vector2i(-1, -1)
var _techlab_cell: Vector2i = Vector2i(-1, -1)
var _agent_cd: float = 0.0
var _air_cd: float = 0.0
var _squad_ai_t: float = 0.0
var _engineer_task: int = 0
var _rng := RandomNumberGenerator.new()
var _fpv_t: float = 20.0
var _staging: bool = false
var _stage_t: float = 0.0
var _stage_pos: Vector2 = Vector2.ZERO
var _stage_target: Dictionary = {}
var _raid_t: float = 28.0
var _raid_units: Array = []
var _raid_back_t: float = 0.0
var _raid_going: bool = false
var _expand_t: float = 6.0
var _bridge_t: float = 10.0
var _sniper_t: float = 8.0
var _garrison_t: float = 20.0
var _cb_t: float = 0.0
var _pontoon_t: float = 6.0
var _mines_t: float = 24.0
var _demine_t: float = 14.0
var roe_choices: int = 0


func setup(g, t: int) -> void:
	game = g
	team = t
	_rng.seed = 9911 + t


func _lvl() -> int:
	if game != null:
		return clampi(int(game.ai_level), 0, 2)
	return clampi(int(Data.AI_LEVEL), 0, 2)


func update(dt: float) -> void:
	if not enabled:
		return
	_think_t -= dt
	if _think_t <= 0.0:
		_think_t = 1.5
		_think()


func _own() -> Array:
	var out: Array = []
	for u in game.units:
		if u.alive and u.team == team:
			out.append(u)
	return out


func _count(own: Array, kind: String) -> int:
	var n: int = 0
	for u in own:
		if u.kind == kind:
			n += 1
	return n


func _think() -> void:
	var hq = game.hq_of(team)
	if hq == null or not hq.alive:
		return
	var own: Array = _own()
	if own.size() < Data.unit_cap():
		_do_production(own, hq)
	_do_research(own, hq)
	_do_strategy(own, hq)
	_do_agents(own, hq)
	_do_air(own, hq)
	_do_squad_ai(own)
	_do_mines(own, hq)
	_do_engineers(own, hq)
	_do_logistics(own)
	_do_defense(own, hq)
	_do_garrison(own, hq)
	_do_counter_battery(own)
	_do_drones(own, hq)
	_do_guerrilla(own, hq)
	_do_snipers(own, hq)
	_do_expand(own, hq)
	_do_pontoon(own, hq)
	_do_demine(own, hq)
	_do_bridges(own, hq)
	_do_waves(own, hq)


# ------------------------------------------------------------ production

func _do_production(own: Array, hq) -> void:
	var q: Array = game.prod_queue[team]
	var lvl: int = _lvl()
	if q.size() >= [1, 2, 2][lvl] or own.size() >= [26, 44, 58][lvl]:
		return
	var pool: Dictionary = game.pools[team]
	var want: String = _pick_build(own)
	if want == "":
		return
	if not Data.pool_ok(pool, Data.UNITS[want]["cost"]):
		return
	game.queue_build(team, want, true)


func _has_building(kind: String) -> bool:
	for b in game.world.buildings:
		if b.alive and b.team == team and b.kind == kind:
			return true
	return false


func _do_squad_ai(own: Array) -> void:
	if game.squad_ai == null or game.time_s < _squad_ai_t:
		return
	_squad_ai_t = game.time_s + 0.8
	for u in own:
		if u.alive and u.role == "inf":
			game.squad_ai.think(u, 0.8)


func _air_point() -> Vector2:
	var fp: Vector2 = game.front_point(team)
	if game.intel != null:
		var best = null
		var best_d: float = 1e12
		for rec in game.intel.contacts(team):
			var p: Vector2 = rec["pos"]
			var d: float = p.distance_to(fp)
			if d < best_d:
				best_d = d
				best = p
		if best != null and best_d < 3200.0:
			return best
	var mid: Vector2 = game.world.center()
	return game.world.nearest_free_point(fp + (mid - fp).normalized() * 520.0)


func _do_air(own: Array, _hq) -> void:
	if game.giant != null and game.giant.active and game.giant.quiet:
		return
	if game.air == null or game.time_s < _air_cd:
		return
	_air_cd = game.time_s + 20.0
	var af = game.air.airfield_of(team)
	if af == null:
		return
	var airs: Array = []
	for u in own:
		if u.role == "air" and str(u.kind) in ["heli_atk", "heli_transport", "jet_strike"]:
			airs.append(u)
	var tech_ok: bool = game.tech != null and game.tech.has(team, "air_superiority")
	if airs.is_empty():
		if tech_ok and float(game.pools[team].get("cash", 0.0)) > 280.0 and float(game.pools[team].get("fuel", 0.0)) > 160.0:
			game.queue_build(team, "jet_strike", true)
		elif float(game.pools[team].get("cash", 0.0)) > 200.0 and float(game.pools[team].get("fuel", 0.0)) > 120.0:
			game.queue_build(team, "heli_atk", true)
		return
	if not game.air.crew_present(team, af):
		var crew = null
		var cd: float = 1e12
		for u in own:
			if u.role == "inf" and u.order.get("type", "idle") in ["idle", "hold"]:
				var d: float = u.position.distance_to(af.position)
				if d < cd:
					cd = d
					crew = u
		if crew != null and cd < 1800.0:
			crew.order_move(game.world.nearest_free_point(af.position + Vector2(70.0, 55.0)), true)
		return
	if float(game.pools[team].get("fuel", 0.0)) < 40.0:
		return
	var pt: Vector2 = _air_point()
	for u in airs:
		if game.air.unit_has_op(u) != null:
			continue
		match str(u.kind):
			"jet_strike":
				if game.air.launch(team, u, "CAP" if game.air.active_for(team) == 0 else "STRIKE", {"pos": pt}).is_empty():
					continue
				return
			"heli_atk":
				if game.air.launch(team, u, "STRIKE", {"pos": pt}).is_empty():
					continue
				return
			"heli_transport":
				if game.air.launch(team, u, "RECON", {"pos": pt}).is_empty():
					continue
				return


func _do_agents(_own: Array, _hq) -> void:
	if game.agents == null or game.tech == null or not game.tech.has(team, "agents"):
		return
	if float(game.time_s) < _agent_cd:
		return
	_agent_cd = float(game.time_s) + 14.0
	var own_ag: Array = game.agents.agents_of(team)
	if own_ag.is_empty():
		if float(game.pools[team].get("cash", 0.0)) >= 150.0:
			game.agents.recruit(team, "civil")
		return
	var idle = null
	for a in own_ag:
		if str(a.get("state", "")) == "idle":
			idle = a
			break
	if idle == null:
		return
	if float(game.time_s) < 90.0:
		game.agents.start_mission(team, "spy", idle, {})
	elif game.civilians != null and game.civilians.cities.size() > 0:
		game.agents.start_mission(team, "propaganda", idle, {"city": 0})


## Wave 8: AI grand strategy — automation policies, tech/upgrade pressure, ROE doctrine by difficulty.
func _do_strategy(_own: Array, _hq) -> void:
	if game.automation != null:
		for rid in ["auto_logistics", "auto_links", "auto_spot_fire", "auto_counter_battery", "auto_drone_route"]:
			if game.automation.policy(team, str(rid)) != "auto":
				game.automation.set_policy(team, str(rid), "auto")
	if game.civilians == null:
		return
	var pend: Array = game.civilians.pending[team]
	if pend.is_empty():
		return
	for card in pend.duplicate():
		var opts: Array = card.get("options", [])
		var ids: Array = []
		for o in opts:
			ids.append(str(o.get("id", "")))
		var pick: String = pick_roe(ids)
		if pick != "":
			if game.civilians.choose_card(int(card.get("id", -1)), pick):
				roe_choices += 1


func pick_roe(option_ids: Array) -> String:
	var lvl: int = _lvl()
	var order: Array = ["evac", "precision", "wait", "blockade", "shell", "banned"]
	if lvl == 1:
		order = ["precision", "blockade", "wait", "evac", "shell", "banned"]
	elif lvl >= 2:
		order = ["shell", "banned", "blockade", "precision", "evac", "wait"]
	for want in order:
		if option_ids.has(str(want)):
			return str(want)
	return ""


func _do_research(_own: Array, _hq) -> void:
	if game.tech == null:
		return
	var t: int = team
	if str(game.tech.cur[t]) == "":
		var order: Array = ["logistics", "drone_range", "armor_plates", "apfsds", "agents", "sabotage", "counter_intel", "air_superiority", "signal_jam", "fiber_drone", "fiber_jam"]
		for id in order:
			if game.tech.can_start(t, str(id)):
				game.tech.start_research(t, str(id))
				break
	for id in ["ammo_industry", "armor_kit", "drone_battery"]:
		if float(game.pools[t].get("cash", 0.0)) > 260.0 and game.tech.can_buy_upgrade(t, str(id)):
			game.tech.buy_upgrade(t, str(id))
			break


func _pick_build(own: Array) -> String:
	var eng: int = _count(own, "engineer")
	var trucks: int = _count(own, "truck")
	var rifles: int = _count(own, "rifle")
	var snipers: int = _count(own, "sniper")
	var tanks: int = _count(own, "tank")
	var ifvs: int = _count(own, "ifv")
	var hows: int = _count(own, "howitzer")
	var ats: int = _count(own, "at")
	var aa: int = _count(own, "aa")
	var mlrs: int = _count(own, "mlrs")
	if eng < 2:
		return "engineer"
	if trucks < 1 and eng >= 1:
		return "truck"
	if rifles < 2:
		return "rifle"
	if snipers < 2:
		return "sniper"
	if tanks < 1 + int(_wave_size / 3):
		return "tank" if tanks <= ifvs else "ifv"
	if hows < 1:
		return "howitzer"
	if ats < 2:
		return "at"
	var air_foes: int = 0
	for e in game.units:
		if e.alive and e.team != team and e.role == "air":
			air_foes += 1
	if aa < (1 if air_foes < 2 else 2) and (int(game.time_s) > 110 or air_foes >= 2):
		return "aa"
	if mlrs < 1 and _wave_size >= 9:
		return "mlrs"
	if ifvs < 2:
		return "ifv"
	if rifles < 4:
		return "rifle"
	var cyc: Array = ["tank", "rifle", "at", "howitzer", "tank", "ifv", "sniper", "aa", "mlrs", "fpv", "recon"]
	return str(cyc[int(game.sim_ticks / 7) % cyc.size()])


# ------------------------------------------------------------ engineers

func _do_engineers(own: Array, hq) -> void:
	var depot = null
	for b in game.world.buildings:
		if b.alive and b.team == team and b.kind == "depot":
			depot = b
			break
	if depot == null and _depot_cell == Vector2i(-1, -1):
		var c: Vector2i = _find_spot("depot", _mid_point(hq.position, game.front_point(team)))
		if c.x >= 0:
			_depot_cell = c
	for u in own:
		if u.kind != "engineer":
			continue
		var ot: String = str(u.order.get("type", "idle"))
		if ot != "idle" and ot != "hold":
			continue
		if depot == null and _depot_cell.x >= 0:
			if game.world.building_at(_depot_cell) == null:
				u.order_build("depot", _depot_cell)
				return
			else:
				_depot_cell = Vector2i(-1, -1)
		elif depot != null and not _has_building("techlab") and game.time_s > 22.0 and Data.pool_ok(game.pools[team], Data.BUILDINGS["techlab"]["cost"]):
			if _techlab_cell.x < 0 or game.world.building_at(_techlab_cell) != null:
				_techlab_cell = _find_spot("techlab", hq.position.lerp(game.front_point(team), 0.22))
			if _techlab_cell.x >= 0 and game.world.building_at(_techlab_cell) == null:
				u.order_build("techlab", _techlab_cell)
				return
		elif depot != null and _engineer_task < 3:
			_engineer_task += 1
			var line: Array = _front_trench_line(depot, hq)
			if line.size() > 0:
				u.order_work("trench", line)
			return


func _do_bridges(own: Array, hq) -> void:
	_bridge_t -= 1.5
	if _bridge_t > 0.0:
		return
	_bridge_t = 12.0
	var missing: Array = []
	for c in game.world.bridge_sites:
		if game.world.strct_at(c.x, c.y) == Data.S_NONE and game.world.ground_at(c.x, c.y) == Data.G_WATER:
			var p: Vector2 = game.world.tile_center(c)
			if p.distance_to(hq.position) < 1700.0:
				missing.append(c)
		if missing.size() >= 6:
			break
	if missing.is_empty():
		return
	for u in own:
		if u.kind == "engineer" and (str(u.order.get("type", "idle")) == "idle" or str(u.order.get("type", "idle")) == "hold"):
			u.order_work("bridge", missing)
			return


func _mid_point(a: Vector2, b: Vector2) -> Vector2:
	return a.lerp(b, 0.45)


func _front_trench_line(depot, hq) -> Array:
	var dir: Vector2 = (game.front_point(team) - depot.position).normalized()
	if dir.length() < 0.1:
		dir = Vector2.UP
	var side: Vector2 = dir.rotated(PI * 0.5)
	var cells: Array = []
	var base: Vector2 = depot.position + dir * 130.0
	for i in 7:
		var p: Vector2 = base + side * float(i - 3) * 32.0
		var c: Vector2i = game.world.cell_of(p)
		if game.work_cell_ok("trench", c):
			cells.append(c)
	return cells


func _find_spot(kind: String, near_pos: Vector2) -> Vector2i:
	var base: Vector2i = game.world.cell_of(near_pos)
	base = game.world.nearest_free_cell(base)
	for r in range(0, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var c := Vector2i(base.x + dx, base.y + dy)
				if game.world.can_place(kind, c.x, c.y):
					return c
	return Vector2i(-1, -1)


# ------------------------------------------------------------ logistics

func _do_logistics(own: Array) -> void:
	var depot = null
	var best_d: float = 1e12
	var hq = game.hq_of(team)
	if hq == null:
		return
	for b in game.world.buildings:
		if b.alive and b.team == team and b.kind == "depot":
			var d: float = b.position.distance_to(hq.position)
			if d < best_d:
				best_d = d
				depot = b
	if depot == null:
		return
	for u in own:
		if u.kind == "truck" and u.route_target == null:
			u.order_supply_route(depot)


# ------------------------------------------------------------ defense

func _do_defense(own: Array, hq) -> void:
	var threat = null
	var threat_pos: Vector2 = Vector2.ZERO
	for e in game.units:
		if not e.alive or e.team == team or e.garrison != null:
			continue
		if not game.unit_visible_to(e, team):
			continue
		for b in game.world.buildings:
			if b.alive and b.team == team and b.dist_to(e.position) < 420.0:
				threat = e
				threat_pos = e.position
				break
		if threat != null:
			break
	if threat == null:
		return
	for u in own:
		if u.kind in ["truck", "engineer", "recon", "fpv", "howitzer", "mlrs", "sniper"]:
			continue
		if not u.garrison and u.position.distance_to(threat_pos) < 1100.0:
			var ot: String = str(u.order.get("type", "idle"))
			if ot == "idle" or ot == "hold" or ot == "attack_move":
				u.order_attack(threat)


# ------------------------------------------------------------ drones

func _do_drones(own: Array, hq) -> void:
	_drone_t -= 1.5
	if _drone_t <= 0.0:
		_drone_t = 24.0
		var pool: Dictionary = game.pools[team]
		if game.prod_queue[team].is_empty() and Data.pool_ok(pool, Data.UNITS["recon"]["cost"]) and _count(own, "recon") < 2:
			game.queue_build(team, "recon", true)
	var front: Vector2 = game.front_point(team)
	for u in own:
		if u.kind == "recon" and str(u.order.get("type", "idle")) == "idle":
			var p: Vector2 = front + Vector2(_rng.randf_range(-260, 260), _rng.randf_range(-260, 260))
			u.order_move(game.world.nearest_free_point(Vector2(clampf(p.x, 100.0, Data.map_px().x - 100.0), clampf(p.y, 100.0, Data.map_px().y - 100.0))))
	_fpv_t -= 1.5
	if _fpv_t <= 0.0:
		_fpv_t = 16.0
		for u in own:
			if u.kind == "fpv" and str(u.order.get("type", "idle")) == "idle":
				var best = null
				var best_d: float = 1e12
				for e in game.units:
					if not e.alive or e.team == team or e.role != "veh":
						continue
					if not game.unit_visible_to(e, team):
						continue
					var d: float = e.position.distance_to(u.position)
					if d < best_d:
						best_d = d
						best = e
				if best != null:
					u.order_attack(best)
		var pool2: Dictionary = game.pools[team]
		if Data.pool_ok(pool2, Data.UNITS["fpv"]["cost"]) and _count(own, "fpv") < 3 and game.prod_queue[team].size() < 2 and _wave_size >= 5:
			game.queue_build(team, "fpv", true)


# ------------------------------------------------------------ guerrilla warfare

func _do_guerrilla(own: Array, hq) -> void:
	# manage a running raid
	if _raid_going:
		_raid_back_t -= 1.5
		_raid_units = _raid_units.filter(func(u): return is_instance_valid(u) and u.alive)
		if _raid_units.is_empty():
			_raid_going = false
			return
		if _raid_back_t <= 0.0:
			_raid_going = false
			for u in _raid_units:
				var ot: String = str(u.order.get("type", "idle"))
				if ot == "idle" or ot == "hold" or ot == "attack_move" or ot == "move":
					u.order_move(game.world.nearest_free_point(hq.position + Vector2(_rng.randf_range(-140, 140), _rng.randf_range(-140, 140))), false)
			_raid_units = []
		return
	_raid_t -= 1.5
	if _raid_t > 0.0:
		return
	_raid_t = [80.0, 52.0, 34.0][_lvl()]
	# pick a target: a player supply truck, else an isolated player building in AI territory
	var target_pos: Vector2 = Vector2.ZERO
	var target_unit = null
	var best_d: float = 1e12
	for e in game.units:
		if not e.alive or e.team == team:
			continue
		if e.kind == "truck":
			var d: float = e.position.distance_to(hq.position)
			if d < 2600.0 and d < best_d:
				best_d = d
				target_unit = e
				target_pos = e.position
	if target_unit == null:
		for b in game.world.buildings:
			if not b.alive or b.team != 1 - team:
				continue
			if b.cap_fuel + b.cap_ammo <= 0.0:
				continue
			var d2: float = b.position.distance_to(hq.position)
			if d2 < 1800.0 and d2 < best_d:
				best_d = d2
				target_pos = b.position
	if target_unit == null and best_d > 1e11:
		return
	# assemble raiders: up to 2 rifle + 1 sniper + 1 fpv that are idle near home
	var raiders: Array = []
	for u in own:
		if u.garrison != null:
			continue
		var ot2: String = str(u.order.get("type", "idle"))
		if ot2 != "idle" and ot2 != "hold":
			continue
		if u.kind == "rifle" and raiders.size() < 2:
			raiders.append(u)
		elif u.kind == "sniper":
			raiders.append(u)
		elif u.kind == "fpv" and raiders.size() < 4 and target_unit != null:
			raiders.append(u)
	if raiders.is_empty():
		return
	for u in raiders:
		if u.kind == "fpv" and target_unit != null:
			u.order_attack(target_unit)
		elif u.kind == "sniper":
			u.order_move(target_pos + Vector2(_rng.randf_range(-160, 160), _rng.randf_range(-160, 160)), true)
		else:
			u.order_move(target_pos + Vector2(_rng.randf_range(-90, 90), _rng.randf_range(-90, 90)), true)
	_raid_units = raiders
	_raid_going = true
	_raid_back_t = 34.0


# ------------------------------------------------------------ snipers

func _do_snipers(own: Array, hq) -> void:
	_sniper_t -= 1.5
	if _sniper_t > 0.0:
		return
	_sniper_t = 9.0
	var front: Vector2 = game.front_point(team)
	for u in own:
		if u.kind != "sniper":
			continue
		if str(u.order.get("type", "idle")) == "idle" and randi() % 3 == 0:
			var p: Vector2 = _ambush_spot(front, 9)
			if p.x >= 0.0:
				u.order_move(p, false)


func _ambush_spot(center: Vector2, radius_tiles: int) -> Vector2:
	var c0: Vector2i = game.world.cell_of(center)
	for i in 40:
		var cx: int = c0.x + _rng.randi_range(-radius_tiles, radius_tiles)
		var cy: int = c0.y + _rng.randi_range(-radius_tiles, radius_tiles)
		if not game.world.in_bounds(cx, cy):
			continue
		var i2: int = cy * Data.MAPW + cx
		if game.world.solid[i2] != 0:
			continue
		var g: int = game.world.ground[cx + cy * Data.MAPW]
		var e: int = game.world.elev[i2]
		if (g == Data.G_FOREST or e != 0) and game.world.bi[i2] == 0:
			return game.world.tile_center(Vector2i(cx, cy))
	return Vector2(-1, -1)


# ------------------------------------------------------------ expansion

func _do_expand(own: Array, hq) -> void:
	_expand_t -= 1.5
	if _expand_t > 0.0:
		return
	_expand_t = 8.0
	var lvl: int = _lvl()
	var grace: float = [120.0, 60.0, 30.0][lvl]
	if game.time_s < grace:
		return
	var mine_z: int = 0
	for z in game.world.zones:
		if int(z["owner"]) == team:
			mine_z += 1
	var cap_z: int = 1 if (lvl == 0 and game.time_s < 240.0) else 2
	if game.time_s > 300.0:
		cap_z += 1
	if mine_z >= cap_z:
		return
	var best: Dictionary = {}
	var best_d: float = 1e12
	for z in game.world.zones:
		if int(z["owner"]) == team:
			continue
		var d: float = Vector2(z["center"]).distance_to(hq.position)
		if d > 3200.0:
			continue
		if int(z["owner"]) == 1 - team and game.time_s < [240.0, 150.0, 90.0][lvl]:
			continue
		if d < best_d:
			best_d = d
			best = z
	if best.is_empty():
		return
	if _zone_being_expanded(best):
		return
	for u in own:
		if u.kind != "rifle" or u.garrison != null or u.has_meta("vanguard"):
			continue
		var ot: String = str(u.order.get("type", "idle"))
		if ot == "idle" or ot == "hold":
			if _raid_units.has(u):
				continue
			var ctr: Vector2 = best["center"]
			u.order_move(ctr + Vector2(_rng.randf_range(-70, 70), _rng.randf_range(-70, 70)), true)
			return


func _zone_being_expanded(z: Dictionary) -> bool:
	var ctr: Vector2 = z["center"]
	var rad: float = float(z["radius"])
	for u in game.units:
		if not u.alive or u.team != team or u.kind != "rifle":
			continue
		if u.position.distance_to(ctr) < rad + 90.0:
			return true
	return false

func _do_pontoon(own: Array, hq) -> void:
	_pontoon_t -= 1.5
	if _pontoon_t > 0.0:
		return
	_pontoon_t = 9.0
	var w = game.world
	# count usable crossings: intact bridges + own pontoons
	for c in w.bridge_sites:
		if w.strct_at(c.x, c.y) == Data.S_BRIDGE:
			return
	for k in w.pontoon_t.keys():
		if int(w.pontoon_team.get(k, -1)) == team:
			return
	# no crossing left: bridge the gap next to the front with a pontoon
	var front: Vector2 = game.front_point(team)
	var site: Vector2i = Vector2i(-1, -1)
	var bd: float = 1e12
	for c in w.bridge_sites:
		var d: float = w.tile_center(c).distance_to(front)
		if d < bd:
			bd = d
			site = c
	if site.x < 0:
		return
	var cells: Array = []
	var x: int = site.x
	while x > 0 and w.ground_at(x - 1, site.y) == Data.G_WATER:
		x -= 1
	while x < Data.MAPW and w.ground_at(x, site.y) == Data.G_WATER:
		if w.strct_at(x, site.y) == Data.S_NONE:
			cells.append(Vector2i(x, site.y))
		x += 1
	if cells.is_empty():
		return
	# build from the bank the engineer is actually standing on (otherwise the first
	# cell's work point is on the far bank and the engineer can never reach it)
	for u in own:
		if u.kind == "engineer" and str(u.order.get("type", "idle")) in ["idle", "hold"]:
			if w.tile_center(cells[cells.size() - 1]).distance_to(u.position) < w.tile_center(cells[0]).distance_to(u.position):
				cells.reverse()
			u.order_work("pontoon", cells)
			return


func _do_demine(own: Array, hq) -> void:
	_demine_t -= 1.5
	if _demine_t > 0.0:
		return
	_demine_t = 16.0
	var w = game.world
	var front: Vector2 = game.front_point(team)
	var cells: Array = []
	for i in w.mines.keys():
		if int(w.mines[i]) == team:
			continue
		if not w.mine_known(int(i), team):
			continue
		var c := Vector2i(int(i) % Data.MAPW, int(i / Data.MAPW))
		if w.tile_center(c).distance_to(front) > 1500.0 and w.tile_center(c).distance_to(hq.position) > 1200.0:
			continue
		cells.append(c)
		if cells.size() >= 4:
			break
	if cells.is_empty():
		return
	for u in own:
		if u.kind == "engineer" and str(u.order.get("type", "idle")) in ["idle", "hold"]:
			u.order_work("demine", cells)
			return


func _find_mine_cells(near: Vector2) -> Array:
	var w = game.world
	var base: Vector2i = w.cell_of(near)
	var roads: Array = []
	var other: Array = []
	for r in range(0, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if r > 0 and absi(dx) != r and absi(dy) != r:
					continue
				var c := Vector2i(base.x + dx, base.y + dy)
				if not game.work_cell_ok("mines", c):
					continue
				if w.ground_at(c.x, c.y) == Data.G_ROAD:
					roads.append(c)
				else:
					other.append(c)
		if roads.size() + other.size() >= 6:
			break
	var res: Array = []
	for c in roads:
		res.append(c)
		if res.size() >= 3:
			break
	for c in other:
		res.append(c)
		if res.size() >= 3:
			break
	return res


func _do_mines(own: Array, hq) -> void:
	_mines_t -= 1.5
	if _mines_t > 0.0:
		return
	_mines_t = 44.0
	if int(game.time_s) < 72:
		return
	var f: Vector2 = game.front_point(team)
	var pt: Vector2 = hq.position.lerp(f, 0.28)
	var cells: Array = _find_mine_cells(pt)
	if cells.is_empty():
		return
	for u in own:
		if u.kind == "engineer" and str(u.order.get("type", "idle")) in ["idle", "hold"]:
			u.order_work("mines", cells)
			return


func _do_garrison(own: Array, hq) -> void:
	_garrison_t -= 1.5
	if _garrison_t > 0.0:
		return
	_garrison_t = 24.0
	var mine_g: int = 0
	for u in own:
		if u.garrison != null:
			mine_g += 1
	if mine_g >= 3:
		return
	var front: Vector2 = game.front_point(team)
	var best = null
	var best_s: float = 1e12
	for b in game.world.buildings:
		if not b.alive or b.team == team or not bool(b.def.get("garrison", false)):
			continue
		var taken: bool = false
		for gu in b.garrison:
			if gu.team == team:
				taken = true
		if taken:
			continue
		var sc: float = b.position.distance_to(front)
		if sc < best_s:
			best_s = sc
			best = b
	if best == null:
		return
	for u in own:
		if u.kind == "rifle" and u.garrison == null and not _raid_units.has(u) and not u.has_meta("vanguard"):
			var ot: String = str(u.order.get("type", "idle"))
			if ot == "idle" or ot == "hold":
				u.order_garrison(best)
				return


func _do_counter_battery(own: Array) -> void:
	if game.last_arty_time < 0.0 or game.time_s - game.last_arty_time > 20.0:
		return
	_cb_t -= 1.5
	if _cb_t > 0.0:
		return
	_cb_t = 6.0
	for u in own:
		if u.kind in ["howitzer", "mlrs"] and str(u.order.get("type", "idle")) == "idle":
			var tp: Vector2 = game.last_arty_pos + Vector2(_rng.randf_range(-70, 70), _rng.randf_range(-70, 70))
			u.order_attack_ground(tp)
			game.last_arty_time = -999.0
			return


func _do_waves(own: Array, hq) -> void:
	var gmode = game.giant if (game.giant != null and game.giant.active) else null
	if gmode != null and gmode.quiet:
		return
	if not _wave_init:
		_wave_init = true
		_wave_t = [150.0, 58.0, 26.0][_lvl()]
	if _staging:
		_stage_t -= 1.5
		if _stage_t <= 0.0:
			_staging = false
			if _stage_target.is_empty():
				_stage_target = _pick_target(hq)
			if not _stage_target.is_empty():
				var jitter: Vector2 = Vector2(_rng.randf_range(-70, 70), _rng.randf_range(-70, 70))
				for u in own:
					if u.kind in ["rifle", "tank", "ifv", "at", "aa"] and u.garrison == null and not _raid_units.has(u) and not u.has_meta("vanguard"):
						var ot: String = str(u.order.get("type", "idle"))
						if ot == "idle" or ot == "hold" or ot == "attack_move" or ot == "move":
							u.order_move(Vector2(_stage_target["center"]) + jitter, true)
		return
	_wave_t -= 1.5
	if _wave_t > 0.0:
		return
	_wave_t = [100.0, 45.0, 26.0][_lvl()]
	if gmode != null:
		_wave_t = maxf(12.0, _wave_t / gmode.wave_scale())
	var army: int = 0
	for u in own:
		if u.kind in ["rifle", "tank", "ifv", "at", "aa"] and u.garrison == null and not _raid_units.has(u) and not u.has_meta("vanguard"):
			army += 1
	if army < _wave_size:
		return
	_stage_target = _pick_target(hq)
	if _stage_target.is_empty():
		return
	var wcap: int = int([6, 10, 14][_lvl()]) + (int(gmode.escalation) * 2 if gmode != null else 0)
	_wave_size = mini(_wave_size + 2, wcap)
	_staging = true
	_stage_t = [14.0, 10.0, 7.0][_lvl()]
	var hq_pos: Vector2 = hq.position
	_stage_pos = hq_pos.lerp(Vector2(_stage_target["center"]), 0.45)
	_stage_pos = game.world.nearest_free_point(_stage_pos)
	# combined arms: bring organic artillery into firing range of the wave objective
	if _lvl() >= 1:
		var gdir: Vector2 = (_stage_pos - Vector2(_stage_target["center"])).normalized()
		if gdir.length() < 0.1:
			gdir = Vector2.RIGHT
		for u in own:
			if u.kind in ["howitzer", "mlrs"] and u.garrison == null and str(u.order.get("type", "idle")) in ["idle", "hold", "move"]:
				var wpn: Dictionary = u.weapons[0] if u.weapons.size() > 0 else {}
				var rng_w: float = float(wpn.get("range", 900.0)) * 0.85
				var d_t: float = u.position.distance_to(Vector2(_stage_target["center"]))
				if d_t > rng_w:
					var fp: Vector2 = game.world.nearest_free_point(Vector2(_stage_target["center"]) + gdir * rng_w)
					u.order_move(fp, false)
	var right: Vector2 = (Vector2(_stage_target["center"]) - hq_pos).normalized().rotated(PI * 0.5)
	for i in own.size():
		var u = own[i]
		if u.kind in ["rifle", "tank", "ifv", "at", "aa"] and u.garrison == null and not _raid_units.has(u) and not u.has_meta("vanguard"):
			var ot2: String = str(u.order.get("type", "idle"))
			if ot2 == "idle" or ot2 == "hold" or ot2 == "attack_move" or ot2 == "move":
				u.order_move(_stage_pos + right * float((i % 7) - 3) * 46.0 + Vector2(_rng.randf_range(-16, 16), _rng.randf_range(-16, 16)), false)


func _pick_target(hq):
	# wave objective = nearest zone we do not own yet (enemy-held zones weighted up)
	var best: Dictionary = {}
	var best_score: float = 1e12
	for z in game.world.zones:
		if int(z["owner"]) == team:
			continue
		var d: float = Vector2(z["center"]).distance_to(hq.position)
		if d > 5600.0:
			continue
		var s: float = d * (0.8 if int(z["owner"]) < 0 else 1.15)
		if bool(z["key"]):
			s *= 0.85
		if s < best_score:
			best_score = s
			best = z
	return best
