extends Node2D
const Armor = preload("res://scripts/content/armor.gd")
## Unit.gd — one controllable combat/logistics element with its own state machine.

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")
const SoldierScript = preload("res://scripts/soldier.gd")
const TS := 32

const TURRET_KINDS := ["tank", "ifv", "howitzer", "mlrs", "aa"]
const FORM_6 := [Vector2(-9, -7), Vector2(2, -9), Vector2(-3, 0), Vector2(9, -2), Vector2(-8, 7), Vector2(6, 8)]
const FORM_4 := [Vector2(-7, -6), Vector2(7, -6), Vector2(-6, 7), Vector2(7, 7)]

var game = null
var team: int = 0
var kind: String = "rifle"
var def: Dictionary = {}
var weapons: Array = []
var role: String = "inf"
var radius: float = 15.0
var alive: bool = true
var surrendered: bool = false

var hp: float = 100.0
var max_hp: float = 100.0
var fuel: float = 0.0
var max_fuel: float = 0.0
var burn: float = 0.0
var ammo: float = 0.0
var max_ammo: float = 0.0
var battery: float = 0.0
var max_battery: float = 0.0
var cargo_f: float = 0.0
var cargo_a: float = 0.0

var heading: float = 0.0
var turret_a: float = 0.0
var has_turret: bool = false
var turret_speed: float = 2.0

var order: Dictionary = {"type": "idle"}
var target = null
var path: PackedVector2Array = PackedVector2Array()
var path_i: int = 0
var cds: Array = []
var acq_t: float = 0.0
var suppress: float = 0.0
var garrison = null
var in_transport = null
var passenger = null
var route_target = null
var stealth: bool = false
var reveal_t: float = 0.0
var immobilized_t: float = 0.0
var order_q: Array = []
var rearm_t: float = 0.0
var ammo_mode: String = "ap"
var era: int = 0
var era_max: int = 0
var turret_stun_t: float = 0.0
var last_hit_zone: String = ""
var last_crit: String = ""
var _lod_dt: float = 0.0
var _ammo_warned: bool = false
var _fuel_warned: bool = false
var _bat_warned: bool = false
var mobility: String = "track"
var _repath: float = 0.0
var _stuck_t: float = 0.0
var _stuck_fails: int = 0
var _truck_dest: Vector2 = Vector2(-1, -1)
var _moved: bool = false
var _work_paid: bool = false

var shadow: Sprite2D = null
var hull: Sprite2D = null
var turret: Sprite2D = null
var men: Array = []
var _man_off: Array = []
var soldiers: Array = []


func setup(g, k: String, t: int, pos: Vector2) -> void:
	game = g
	kind = k
	team = t
	def = Data.UNITS[k]
	weapons = def.get("weapons", [])
	role = str(def.get("role", "inf"))
	radius = float(def.get("radius", 15.0))
	max_hp = float(def["hp"])
	hp = max_hp
	max_fuel = float(def.get("fuel", 0.0))
	fuel = max_fuel
	max_ammo = float(def.get("ammo", 0.0))
	ammo = max_ammo
	burn = float(def.get("burn", 0.0))
	max_battery = float(def.get("battery", 0.0))
	battery = max_battery
	has_turret = TURRET_KINDS.has(kind)
	stealth = bool(def.get("stealth", false))
	mobility = str(Data.MOBILITY.get(kind, "track"))
	turret_speed = float(def.get("turret_speed", 2.0))
	position = pos
	heading = 0.0
	era_max = int(def.get("era", 0))
	era = era_max
	turret_stun_t = 0.0
	last_hit_zone = ""
	last_crit = ""
	_lod_dt = 0.0
	for i in weapons.size():
		cds.append(0.0)
	_build_visuals()
	if role == "inf":
		_spawn_soldiers()
	z_index = 6 if role == "air" else (5 if role == "inf" else 4)


func _build_visuals() -> void:
	if game != null and game.view3d != null:
		return
	shadow = Sprite2D.new()
	shadow.texture = Art.shadow_tex()
	var sc: float = radius * 2.8 / 64.0
	shadow.scale = Vector2(sc, sc * 0.82)
	if role == "air":
		shadow.position = Vector2(14, 16)
		shadow.modulate = Color(1, 1, 1, 0.7)
	add_child(shadow)
	if role == "inf":
		pass  # individual soldiers are drawn by SoldierLayer
	else:
		hull = Sprite2D.new()
		hull.texture = Art.unit_tex(kind, team)
		add_child(hull)
		if has_turret:
			turret = Sprite2D.new()
			turret.texture = Art.turret_tex(kind, team)
			add_child(turret)


func _spawn_soldiers() -> void:
	var comp: Array = Data.INF_COMP.get(kind, Data.INF_COMP["rifle"])
	var form: Array = FORM_6 if comp.size() > FORM_4.size() else FORM_4
	if comp.size() == 2:
		form = [Vector2(-6, -4), Vector2(6, 6)]
	_man_off.clear()
	soldiers.clear()
	for i in comp.size():
		var cs = comp[i]
		var sd = SoldierScript.new()
		sd.game = game
		sd.squad = self
		sd.team = team
		sd.idx = i
		sd.setup(str(cs[0]), float(cs[1]), int(cs[2]))
		sd.slot = form[i % form.size()]
		_man_off.append(sd.slot)
		sd.position = position + sd.slot.rotated(heading)
		soldiers.append(sd)
		game.soldiers.append(sd)
	_recalc_bounds()
	hp = max_hp
	ammo = max_ammo


func _recalc_bounds() -> void:
	max_hp = 0.0
	max_ammo = 0.0
	for sd in soldiers:
		max_hp += sd.max_hp
		max_ammo += sd.max_ammo
	_sync_from_soldiers()


func _sync_from_soldiers() -> void:
	var thp: float = 0.0
	var tammo: float = 0.0
	for sd in soldiers:
		if sd.alive:
			thp += sd.hp
			tammo += sd.ammo
	hp = thp
	ammo = tammo


func alive_soldier_count() -> int:
	var n: int = 0
	for sd in soldiers:
		if sd.alive:
			n += 1
	return n


func snap_soldiers() -> void:
	for sd in soldiers:
		if sd.alive:
			sd.position = position + sd.slot.rotated(heading)


func on_soldier_died(sd) -> void:
	_sync_from_soldiers()
	if alive_soldier_count() == 0 and alive:
		die(game)


func resupply_from(b, dt: float) -> void:
	var rate: float = Data.UNIT_RESUPPLY_RATE * 0.25 * dt
	for sd in soldiers:
		if not sd.alive:
			continue
		if sd.ammo < sd.max_ammo - 0.01 and b.stock_ammo > 0.05:
			var take: float = minf(minf(sd.max_ammo - sd.ammo, b.stock_ammo), rate)
			sd.ammo += take
			b.stock_ammo = float(b.stock_ammo) - take
		if sd.grenades < sd.max_grenades and b.stock_ammo > Data.GRENADE_STOCK_COST + 0.05:
			b.stock_ammo = float(b.stock_ammo) - Data.GRENADE_STOCK_COST
			sd.grenades += 1
	_sync_from_soldiers()


func give_ammo(a: float) -> float:
	if role != "inf":
		var g2: float = minf(a, max(0.0, max_ammo - ammo))
		ammo += g2
		return g2
	var given: float = 0.0
	for sd in soldiers:
		if not sd.alive:
			continue
		var need: float = sd.max_ammo - sd.ammo
		if need > 0.05 and given < a:
			var g: float = minf(need, a - given)
			sd.ammo += g
			given += g
	_sync_from_soldiers()
	return given


func _damage_soldiers(dmg: float, ap: float, from_pos: Vector2, dtype: String, g) -> float:
	var n: int = alive_soldier_count()
	if n == 0:
		return 0.0
	var per: float = dmg / float(n)
	var total: float = 0.0
	for sd in soldiers.duplicate():
		if sd.alive:
			total += sd.take_damage(per, ap, from_pos, dtype, g)
	_sync_from_soldiers()
	return total


func _inf_tick(dt: float) -> void:
	for sd in soldiers:
		if sd.alive:
			sd.update(dt)
	_sync_from_soldiers()


func cell() -> Vector2i:
	return game.world.cell_of(position)


func is_air() -> bool:
	return role == "air"


func on_hill() -> bool:
	if role == "air":
		return false
	var c: Vector2i = cell()
	return game.world.elev_at(c.x, c.y) != 0


func vision_px() -> float:
	var v: float = float(def.get("vision", 240.0))
	var e: int = game.world.elev_at(position.x / 32, position.y / 32)
	if e > 0:
		v *= 1.0 + (Data.HILL_VISION_BASE - 1.0) + Data.HILL_VISION_STEP * float(e - 1)
	if role == "air" and game != null and game.tech != null:
		v *= 1.0 + game.tech.mod(team, "drone_vision")
	return v


func range_mult() -> float:
	var m: float = 1.0
	if kind == "sniper":
		var e: int = game.world.elev_at(position.x / 32, position.y / 32)
		if e > 0:
			m *= 1.0 + (Data.HILL_SNIPER_BASE - 1.0) + Data.HILL_SNIPER_STEP * float(e - 1)
	if garrison != null:
		m *= Data.GARRISON_RANGE
	return m


func wpn_range(w: Dictionary) -> float:
	return float(w.get("range", 0.0)) * range_mult()


func max_weapon_range() -> float:
	var r: float = 0.0
	for w in weapons:
		r = maxf(r, wpn_range(w))
	return r


func can_build_job(job: String) -> bool:
	if job == "trench":
		return bool(def.get("canbuild", false))
	return kind == "engineer"


func eff_speed() -> float:
	var spd: float = float(def.get("speed", 50.0))
	if role == "air":
		return spd
	if immobilized_t > 0.0:
		return 0.0
	var c: Vector2i = cell()
	var wm: float = game.world.speed_mul(c)
	if wm <= 0.0:
		return 0.0
	spd *= wm
	if game.world.elev_at(c.x, c.y) != 0:
		spd *= Data.WHEEL_HILL if (mobility == "wheel" and role != "inf") else Data.HILL_SPEED
	if mobility == "wheel" and game.world.ground_at(c.x, c.y) == Data.G_MUD:
		spd *= Data.WHEEL_MUD
	if role == "veh" and game.world.ground_at(c.x, c.y) == Data.G_TOWN:
		spd *= Data.TOWN_VEH_SPEED
	if game.world.strct_at(c.x, c.y) == Data.S_PONTOON:
		spd *= 0.5 if kind == "tank" else 0.72
	if suppress > 0.5:
		spd *= 0.65
	if max_fuel > 0.0 and fuel <= 0.0:
		return 0.0
	return spd


# ============================================================ orders

func _apply_order_dict(od: Dictionary) -> void:
	var tp: String = str(od.get("type", ""))
	if tp == "move":
		order_move(od.get("pos", position), false)
	elif tp == "attack_move":
		order_move(od.get("pos", position), true)
	elif tp == "attack_ground":
		order_attack_ground(od.get("pos", position))
	elif tp == "attack":
		var t = od.get("target")
		if t != null and is_instance_valid(t) and t.alive:
			order_attack(t)
	elif tp == "hold":
		order_hold()


func _clear_order() -> void:
	order = {"type": "idle"}
	path = PackedVector2Array()
	path_i = 0
	target = null


func _leave_garrison() -> void:
	if garrison == null:
		return
	garrison.remove_garrison(self)
	var bpos: Vector2 = garrison.position
	var half: float = float(garrison.h) * float(TS) * 0.5 + 18.0
	position = bpos + Vector2(0, half)
	position = game.world.nearest_free_point(position)
	garrison = null
	visible = true
	snap_soldiers()


func order_move(pos: Vector2, attack: bool = false, keep_route: bool = false) -> void:
	if role == "air" and kind == "fpv":
		order_kamikaze(pos)
		return
	if role == "air" and kind in ["heli_atk", "jet_strike"] and game != null and game.air != null:
		game.air.player_launch(team, self, "STRIKE", {"pos": pos})
		return
	if game != null and game._queuing() and str(order.get("type", "idle")) not in ["idle", "hold"]:
		if order_q.size() < 8:
			order_q.append({"type": "attack_move" if attack else "move", "pos": pos})
		return
	order_q.clear()
	_leave_garrison()
	if team == 0 and game != null:
		game.goal("move")
	if not keep_route and route_target != null:
		route_target = null
	order = {"type": "attack_move" if attack else "move", "pos": pos}
	target = null
	_set_path(pos)


func order_attack(t) -> void:
	if t == null:
		return
	if game != null and game._queuing() and str(order.get("type", "idle")) not in ["idle", "hold"]:
		if order_q.size() < 8:
			order_q.append({"type": "attack", "target": t})
		return
	order_q.clear()
	if role == "air" and kind == "fpv":
		order = {"type": "kamikaze", "pos": t.position}
		return
	if garrison != null:
		target = t
		order = {"type": "hold"}
		return
	order = {"type": "attack", "target": t}
	target = t
	_repath = 0.0


func order_attack_ground(pos: Vector2) -> void:
	if game != null and game._queuing() and str(order.get("type", "idle")) not in ["idle", "hold"]:
		if order_q.size() < 8:
			order_q.append({"type": "attack_ground", "pos": pos})
		return
	order_q.clear()
	if role == "air" and kind == "fpv":
		order_kamikaze(pos)
		return
	if not has_arty_weapon():
		order_move(pos, true)
		return
	order = {"type": "attack_ground", "pos": pos}
	target = null


func order_kamikaze(pos: Vector2) -> void:
	order = {"type": "kamikaze", "pos": pos}


func has_arty_weapon() -> bool:
	for w in weapons:
		if str(w.get("kind", "")) == "arty":
			return true
	return false


func order_stop() -> void:
	_clear_order()


func order_hold() -> void:
	path = PackedVector2Array()
	path_i = 0
	order = {"type": "hold"}


func order_garrison(b) -> void:
	if b == null or not b.alive:
		return
	order_q.clear()
	if team == 0 and game != null:
		game.goal("garrison")
	_leave_garrison()
	order = {"type": "garrison", "bld": b}
	_set_path(b.position)


func order_enter_ifv(ifv) -> void:
	if ifv == null or ifv.passenger != null:
		return
	_leave_garrison()
	order = {"type": "enter_ifv", "ifv": ifv}
	_set_path(ifv.position)


func order_unload() -> void:
	if passenger != null and is_instance_valid(passenger):
		var p = passenger
		passenger = null
		p.in_transport = null
		p.visible = true
		p.position = game.world.nearest_free_point(position + Vector2(40, 28))
		p.snap_soldiers()
		p._clear_order()


func order_work(job: String, cells: Array) -> void:
	if cells.is_empty() or not can_build_job(job):
		return
	_leave_garrison()
	order = {"type": "work", "job": job, "cells": cells, "i": 0, "prog": 0.0}
	target = null
	_work_paid = false
	_repath = 0.0
	_set_path(_work_point(cells[0]))


func order_build(bkind: String, cellv: Vector2i) -> void:
	if not can_build_job("build") and kind != "engineer":
		return
	_leave_garrison()
	order = {"type": "build", "bkind": bkind, "cell": cellv, "prog": 0.0}
	target = null
	_work_paid = false
	_repath = 0.0
	_set_path(_build_stand_point(bkind, cellv))


func order_supply_route(b) -> void:
	if kind != "truck" or b == null:
		return
	if team == 0 and game != null:
		game.goal("route")
	route_target = b
	_truck_dest = Vector2(-1, -1)
	order_stop()


# ============================================================ per-tick update

func state_name() -> String:
	if surrendered:
		return "surrendered"
	return "alive" if alive else "dead"


func update(dt: float) -> void:
	if not alive:
		return
	if surrendered:
		_moved = false
		target = null
		return
	if in_transport != null:
		if is_instance_valid(in_transport):
			position = in_transport.position
		return
	_moved = false
	if garrison != null:
		position = garrison.position
		if role == "inf":
			_inf_tick(dt)
		else:
			_update_combat(dt)
		return
	if reveal_t > 0.0:
		reveal_t = maxf(0.0, reveal_t - dt)
	if turret_stun_t > 0.0:
		turret_stun_t = maxf(0.0, turret_stun_t - dt)
	if rearm_t > 0.0:
		rearm_t = maxf(0.0, rearm_t - dt)
	if max_battery > 0.0:
		battery -= dt
		if kind == "recon" and battery < 12.0 and not _bat_warned and battery > 0.0:
			_bat_warned = true
			if team == 0:
				game.notify("Recon drone battery low — returning to base", Color(1.0, 0.85, 0.5))
				game.fx.float_text(position + Vector2(0, -16.0), "LOW BATTERY", Color(1.0, 0.8, 0.4))
			var hq = game.hq_of(team)
			if hq != null and str(order.get("type", "idle")) != "move":
				order_q.clear()
				order_move(game.world.nearest_free_point(hq.position + Vector2(0, 56)))
		if battery <= 0.0:
			if kind == "fpv":
				game.kamikaze_explode(self, weapons[0] if weapons.size() > 0 else {})
			else:
				if team == 0 and not _bat_warned:
					game.notify("Drone battery exhausted — lost", Color(1.0, 0.6, 0.4))
				game.kill_unit_by_battery(self)
			return
	if max_fuel > 0.0:
		if fuel <= 0.0 and not _fuel_warned:
			_fuel_warned = true
			if team == 0:
				game.notify(str(def.get("name", kind)) + " out of fuel — resupply at depot or truck", Color(1.0, 0.65, 0.35))
				game.fx.float_text(position + Vector2(0, -radius - 14.0), "NO FUEL", Color(1.0, 0.55, 0.3))
		elif fuel > 2.0:
			_fuel_warned = false
	if kind == "truck":
		_truck_tick(dt)
	if kind == "engineer":
		_repair_nearby(dt)

	if str(order.get("type", "idle")) == "idle" and not order_q.is_empty():
		_apply_order_dict(order_q.pop_front())
	var ot: String = str(order.get("type", "idle"))
	match ot:
		"idle", "hold":
			pass
		"move":
			if _step_move(dt):
				order = {"type": "idle"}
		"attack_move":
			_tick_attack_move(dt)
		"attack":
			_tick_attack(dt)
		"attack_ground":
			_tick_attack_ground(dt)
		"kamikaze":
			_tick_kamikaze(dt)
		"work":
			_tick_work(dt)
		"build":
			_tick_build(dt)
		"garrison":
			_tick_garrison(dt)
		"enter_ifv":
			_tick_enter_ifv(dt)

	if _moved and max_fuel > 0.0:
		var fburn: float = burn
		if game.terrain != null:
			fburn *= game.terrain.fuel_mult(position)
		fuel = maxf(0.0, fuel - fburn * dt)
		if fuel <= 0.0 and not _fuel_warned:
			_fuel_warned = true
			if team == 0:
				game.notify("Unit out of fuel — needs a depot or truck")
				game.audio.play("alarm", position)
		elif fuel > 5.0:
			_fuel_warned = false
	if role == "inf":
		_inf_tick(dt)
	else:
		_update_combat(dt)


func _update_visual_facing() -> void:
	if hull != null:
		hull.rotation = heading
		if shadow != null:
			shadow.rotation = 0.0
	if men.size() > 0:
		for i in men.size():
			var off: Vector2 = _man_off[i].rotated(heading)
			men[i].position = off
	if turret != null:
		turret.rotation = turret_a


# ------------------------------------------------------------ movement

func _set_path(dest: Vector2) -> void:
	path = game.world.find_path(position, dest, role == "veh" or role == "arty")
	path_i = 0
	if path.size() > 0 and position.distance_to(path[0]) < 12.0:
		path_i = 1


func _step_move(dt: float) -> bool:
	if path.is_empty() or path_i >= path.size():
		return true
	var spd: float = eff_speed()
	if spd <= 0.001:
		return false
	var remaining: float = spd * dt
	var moved: float = 0.0
	var last_dir: Vector2 = Vector2.RIGHT
	while remaining > 0.0 and path_i < path.size():
		var tp: Vector2 = path[path_i]
		var dv: Vector2 = tp - position
		var d: float = dv.length()
		if d < 6.0:
			path_i += 1
			continue
		var step: float = minf(remaining, d)
		if role == "veh" or role == "arty":
			var np2: Vector2 = position + dv / d * step
			var ncell: Vector2i = game.world.cell_of(np2)
			var cur_c: Vector2i = cell()
			var blocked: bool = game.world.ground_at(ncell.x, ncell.y) == Data.G_FOREST
			if not blocked:
				var de: int = game.world.elev_at(ncell.x, ncell.y) - game.world.elev_at(cur_c.x, cur_c.y)
				if de >= Data.CLIMB_MAX_DIFF:
					blocked = true
			if blocked:
				path = PackedVector2Array()
				path_i = 0
				break
		position += dv / d * step
		if role == "veh" or role == "arty":
			var mc: Vector2i = cell()
			var mi: int = mc.y * Data.MAPW + mc.x
			if game.world.mines.has(mi) and int(game.world.mines[mi]) != team:
				game.mine_trigger(mc.x, mc.y)
				if not alive:
					return false
				path = PackedVector2Array()
				path_i = 0
				break
		last_dir = dv
		remaining -= step
		moved += step
		if d - step < 6.0:
			path_i += 1
	# blocked / stuck detection: wiggle once, then cancel the order
	if moved > 4.0 * dt:
		_stuck_t = 0.0
		_stuck_fails = 0
	elif moved <= 0.001:
		_stuck_t += dt
		if _stuck_t > 2.4 and game != null:
			_stuck_t = 0.0
			if _stuck_fails < 2:
				_stuck_fails += 1
				var ba: float = position.x * 0.013 + position.y * 0.007 + game.time_s * 1.7
				_set_path(game.world.nearest_free_point(position + Vector2.from_angle(ba) * 52.0))
			else:
				_stuck_fails = 0
				order = {"type": "idle"}
				path = PackedVector2Array()
				path_i = 0
				if team == 0:
					game.notify("Path blocked — order cancelled", Color(1.0, 0.8, 0.5))
	if moved > 0.01:
		_moved = true
		if role != "air":
			heading = lerp_angle(heading, last_dir.angle(), clampf(dt * 7.0, 0.0, 1.0))
		else:
			heading = last_dir.angle()
	_update_visual_facing()
	return path_i >= path.size()


func _tick_attack_move(dt: float) -> void:
	if target != null and _target_valid(target, false):
		var d: float = _dist_to(target)
		if d <= max_weapon_range() * 0.95 and _best_cur_range() + 0.01 >= d:
			# stop and fight
			_update_visual_facing()
			return
	elif target != null and not _target_valid(target, false):
		target = null
	if _step_move(dt):
		order = {"type": "idle"}


func _best_cur_range() -> float:
	var r: float = 0.0
	for w in weapons:
		if str(w.get("kind", "")) == "arty":
			continue
		r = maxf(r, float(w.get("range", 0.0)))
	return r


func _tick_attack(dt: float) -> void:
	var t = order.get("target", null)
	if t == null or not _target_valid(t, true):
		_clear_order()
		return
	target = t
	var d: float = _dist_to(t)
	var rng: float = _reach_against(t)
	_repath -= dt
	if d > rng * 0.92:
		if _repath <= 0.0:
			_repath = 0.7
			_set_path(t.position)
		_step_move(dt)
	else:
		path = PackedVector2Array()
		path_i = 0


func _reach_against(t) -> float:
	# infantry: close to an effective distance so the whole squad's weapons are inside their range
	# (unit.weapons is empty for squads → previously 0 → squads ran into melee and milled around)
	if role == "inf":
		var comp: Array = Data.INF_COMP.get(kind, [])
		var rmin: float = 0.0
		var rmax: float = 0.0
		for c in comp:
			var sw: Dictionary = Data.SOLDIER_WEAPONS.get(str(c[0]), {})
			var rr: float = float(sw.get("range", 200.0))
			if rmin <= 0.0 or rr < rmin:
				rmin = rr
			rmax = maxf(rmax, rr)
		if rmin <= 0.0:
			rmin = 200.0
		if kind == "sniper" or kind == "at":
			return rmax * 0.8
		return rmin * 0.65
	# veh/arty: engagement distance vs this target: respect the AP-vs-infantry close-range caps in _w_should_use
	var best: float = 0.0
	var is_unit: bool = "role" in t
	for w in weapons:
		if not _w_can_hit(w, t):
			continue
		var r: float = wpn_range(w)
		if is_unit and str(t.role) == "inf" and float(w.get("ap", 0.0)) >= 50.0:
			if kind == "tank":
				r = minf(r, 152.0)
			else:
				r = minf(r, 222.0)
		best = maxf(best, r)
	if best <= 0.0:
		best = max_weapon_range()
	return best


func _tick_attack_ground(dt: float) -> void:
	var pos: Vector2 = order.get("pos", position)
	var w: Dictionary = _arty_weapon()
	if w.is_empty():
		_clear_order()
		return
	var d: float = position.distance_to(pos)
	var rng: float = float(w["range"])
	var minr: float = float(w.get("min_range", 0.0))
	_repath -= dt
	if d > rng * 0.95 or d < minr * 1.05:
		if _repath <= 0.0:
			_repath = 0.8
			var dest: Vector2 = pos
			if d > rng:
				dest = position + (pos - position).normalized() * maxf(60.0, d - rng * 0.8)
			elif d < minr:
				dest = position - (pos - position).normalized() * maxf(80.0, minr * 1.2 - d)
			dest = game.world.nearest_free_point(dest)
			_set_path(dest)
		_step_move(dt)
		return
	path = PackedVector2Array()
	path_i = 0
	_aim_at(pos, dt)
	if _w_ready(0, w) and _aimed_at(pos):
		_fire_arty(w, pos)


func _arty_weapon() -> Dictionary:
	for w in weapons:
		if str(w.get("kind", "")) == "arty":
			return w
	return {}


func _arty_index() -> int:
	for i in weapons.size():
		if str(weapons[i].get("kind", "")) == "arty":
			return i
	return 0


func _tick_kamikaze(dt: float) -> void:
	var pos: Vector2 = order.get("pos", position)
	var dv: Vector2 = pos - position
	var d: float = dv.length()
	if d < 14.0:
		game.kamikaze_explode(self, weapons[0] if weapons.size() > 0 else {})
		return
	var step: float = minf(float(def["speed"]) * dt, d)
	position += dv / d * step
	heading = dv.angle()
	_moved = true
	_update_visual_facing()
	# direct hit on a unit?
	for e in game.units:
		if not e.alive or e.team == team:
			continue
		if e.position.distance_to(position) < e.radius + 8.0:
			game.kamikaze_explode(self, weapons[0] if weapons.size() > 0 else {})
			return


func _repair_nearby(dt: float) -> void:
	var ot: String = str(order.get("type", "idle"))
	if ot != "idle" and ot != "hold":
		return
	for u in game.units:
		if u == self or not u.alive or u.team != team or u.garrison != null:
			continue
		if u.role != "veh" and u.role != "arty":
			continue
		if u.immobilized_t <= 0.0 and u.hp >= u.max_hp - 0.5:
			continue
		if position.distance_to(u.position) > 74.0:
			continue
		u.immobilized_t = maxf(0.0, u.immobilized_t - dt * 3.0)
		u.hp = minf(u.max_hp, u.hp + 2.5 * dt)


func _work_point(c: Vector2i) -> Vector2:
	var w = game.world
	var p: Vector2 = w.tile_center(c)
	if not w.is_solid_cell(c):
		return p
	# solid target (water / structure): work from the nearest walkable tile on OUR side
	var best: Vector2 = w.nearest_free_point(p)
	var best_d: float = position.distance_to(best)
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var nx: int = c.x + dx
				var ny: int = c.y + dy
				if not w.in_bounds(nx, ny):
					continue
				if w.solid[ny * Data.MAPW + nx] != 0:
					continue
				var q: Vector2 = w.tile_center(Vector2i(nx, ny))
				var dd: float = position.distance_to(q)
				if dd < best_d:
					best_d = dd
					best = q
	return best


func _build_stand_point(bkind: String, c: Vector2i) -> Vector2:
	var defb: Dictionary = Data.BUILDINGS.get(bkind, {})
	var w: int = int(defb.get("w", 2))
	var h: int = int(defb.get("h", 2))
	var center: Vector2 = Vector2((float(c.x) + float(w) * 0.5) * float(TS), (float(c.y) + float(h) * 0.5) * float(TS))
	var best: Vector2 = center
	var best_d: float = 1e12
	var cands: Array = [
		Vector2((float(c.x) - 1.0) * float(TS) + 16.0, center.y),
		Vector2((float(c.x + w) + 0.5) * float(TS), center.y),
		Vector2(center.x, (float(c.y) - 1.0) * float(TS) + 16.0),
		Vector2(center.x, (float(c.y + h) + 0.5) * float(TS)),
	]
	for k in cands:
		var cc: Vector2i = game.world.cell_of(k)
		if not game.world.is_solid_cell(cc):
			var d: float = k.distance_to(position)
			if d < best_d:
				best_d = d
				best = k
	if best_d > 1e11:
		best = game.world.nearest_free_point(center)
	return best


func _tick_work(dt: float) -> void:
	var job: String = str(order.get("job", "trench"))
	var cells: Array = order.get("cells", [])
	var i: int = int(order.get("i", 0))
	if i >= cells.size():
		_clear_order()
		return
	var c: Vector2i = cells[i]
	if not game.work_cell_ok(job, c, team):
		order["i"] = i + 1
		order["prog"] = 0.0
		_work_paid = false
		if i + 1 < cells.size():
			_repath = 0.0
			_set_path(_work_point(cells[i + 1]))
		return
	var wp: Vector2 = _work_point(c)
	var d: float = position.distance_to(wp)
	if d > 46.0:
		_repath -= dt
		if _repath <= 0.0:
			_repath = 0.9
			_set_path(wp)
		_step_move(dt)
		return
	path = PackedVector2Array()
	path_i = 0
	var jobdef: Dictionary = Data.ENG_JOBS.get(job, {})
	if not _work_paid:
		if not game.charge_job(team, job, ""):
			if team == 0:
				game.notify("Not enough resources for " + str(jobdef.get("name", job)))
			_clear_order()
			return
		_work_paid = true
	order["prog"] = float(order.get("prog", 0.0)) + dt
	_face_pos(game.world.tile_center(c), dt)
	if float(order["prog"]) >= float(jobdef.get("time", 1.0)):
		game.finish_work(self, job, c)
		order["i"] = i + 1
		order["prog"] = 0.0
		_work_paid = false
		if i + 1 < cells.size():
			_repath = 0.0
			_set_path(_work_point(cells[i + 1]))
		else:
			_clear_order()


func _tick_build(dt: float) -> void:
	var bkind: String = str(order.get("bkind", "depot"))
	var c: Vector2i = order.get("cell", Vector2i.ZERO)
	var stand: Vector2 = _build_stand_point(bkind, c)
	var d: float = position.distance_to(stand)
	if d > 42.0:
		_repath -= dt
		if _repath <= 0.0:
			_repath = 1.0
			_set_path(stand)
		_step_move(dt)
		return
	path = PackedVector2Array()
	path_i = 0
	var bdef: Dictionary = Data.BUILDINGS.get(bkind, {})
	if not _work_paid:
		if not game.charge_job(team, "build", bkind):
			if team == 0:
				game.notify("Not enough resources for " + str(bdef.get("name", bkind)))
			_clear_order()
			return
		_work_paid = true
	order["prog"] = float(order.get("prog", 0.0)) + dt
	if float(order["prog"]) >= float(bdef.get("build_time", 20.0)):
		game.finish_build(self, bkind, c)
		_clear_order()


func _tick_garrison(dt: float) -> void:
	var b = order.get("bld", null)
	if b == null or not is_instance_valid(b) or not b.alive or not bool(b.def.get("garrison", false)):
		_clear_order()
		return
	if b.dist_to(position) < 26.0:
		garrison = b
		b.add_garrison(self)
		visible = false
		position = b.position
		order = {"type": "hold"}
		path = PackedVector2Array()
		return
	_repath -= dt
	if _repath <= 0.0:
		_repath = 0.8
		_set_path(b.position)
	_step_move(dt)


func _tick_enter_ifv(dt: float) -> void:
	var ifv = order.get("ifv", null)
	if ifv == null or not is_instance_valid(ifv) or not ifv.alive or ifv.passenger != null:
		_clear_order()
		return
	if position.distance_to(ifv.position) < 42.0:
		in_transport = ifv
		ifv.passenger = self
		visible = false
		_clear_order()
		return
	_repath -= dt
	if _repath <= 0.0:
		_repath = 0.8
		_set_path(ifv.position)
	_step_move(dt)


func _face_pos(p: Vector2, dt: float) -> void:
	var dv: Vector2 = p - position
	if dv.length() > 1.0:
		heading = lerp_angle(heading, dv.angle(), clampf(dt * 6.0, 0.0, 1.0))
		_update_visual_facing()


# ------------------------------------------------------------ truck logistics

func _truck_tick(dt: float) -> void:
	if route_target != null and (not is_instance_valid(route_target) or not route_target.alive):
		route_target = null
	if route_target == null:
		return
	var loaded: bool = cargo_f + cargo_a > 1.0
	var dest_obj = null
	var dest_pos: Vector2
	if loaded:
		dest_obj = route_target
		dest_pos = route_target.position
	else:
		dest_obj = _truck_load_source()
		if dest_obj == null:
			return
		dest_pos = dest_obj.position
	var d: float = position.distance_to(dest_pos)
	var reach: float = 150.0
	if d > reach:
		if order.get("type", "idle") != "move" or _truck_dest.distance_to(dest_pos) > 50.0:
			_truck_dest = dest_pos
			order_move(dest_pos, false, true)
		return
	# parked: load or unload
	path = PackedVector2Array()
	path_i = 0
	if not loaded:
		var src = dest_obj
		var room: float = Data.TRUCK_CARGO - cargo_f - cargo_a
		var want_f: float = minf(room * 0.5, float(src.stock_fuel))
		var want_a: float = minf(room - want_f, float(src.stock_ammo))
		var rate: float = Data.TRUCK_LOAD_RATE * dt
		var gf: float = minf(want_f, rate)
		var ga: float = minf(want_a, rate)
		if gf > 0.0 or ga > 0.0:
			src.take_stock(gf, ga)
			cargo_f += gf
			cargo_a += ga
			_moved = false
	else:
		var room_f: float = float(route_target.cap_fuel) - float(route_target.stock_fuel)
		var room_a: float = float(route_target.cap_ammo) - float(route_target.stock_ammo)
		var rate2: float = Data.TRUCK_LOAD_RATE * dt
		var uf: float = minf(minf(cargo_f, room_f), rate2)
		var ua: float = minf(minf(cargo_a, room_a), rate2)
		if uf > 0.0 or ua > 0.0:
			cargo_f -= uf
			cargo_a -= ua
			route_target.stock_fuel = float(route_target.stock_fuel) + uf
			route_target.stock_ammo = float(route_target.stock_ammo) + ua
			if team == 0 and cargo_f + cargo_a <= 1.0:
				game.notify("Supply delivered to " + route_target.display_name())
		if route_target.cap_fuel <= 0.0 and route_target.cap_ammo <= 0.0:
			route_target = null


func _truck_load_source():
	var best = null
	var best_d: float = 1e12
	for b in game.world.buildings:
		if not b.alive or b.team != team:
			continue
		if b == route_target:
			continue
		if b.cap_fuel + b.cap_ammo <= 0.0:
			continue
		if b.stock_fuel + b.stock_ammo < 1.0:
			continue
		var d: float = position.distance_to(b.position)
		if d < best_d:
			best_d = d
			best = b
	return best


func supply_nearby(dt: float) -> void:
	# Idle truck hands cargo straight to units around it
	if kind != "truck" or route_target != null or cargo_f + cargo_a <= 0.5:
		return
	var rate: float = 30.0 * dt
	for u in game.units:
		if u.team != team or not u.alive or u == self or u.in_transport != null:
			continue
		if u.position.distance_to(position) > Data.TRUCK_AURA:
			continue
		if u.max_fuel > 0.0 and u.fuel < u.max_fuel - 0.1 and cargo_f > 0.0:
			var gf: float = minf(minf(u.max_fuel - u.fuel, cargo_f), rate)
			u.fuel += gf
			cargo_f -= gf
		if u.max_ammo > 0.0 and u.ammo < u.max_ammo - 0.1 and cargo_a > 0.0:
			var ga: float = minf(minf(u.max_ammo - u.ammo, cargo_a), rate * 2.0)
			cargo_a -= u.give_ammo(ga)
		if cargo_f + cargo_a <= 0.05:
			return


# ------------------------------------------------------------ combat

func _target_valid(t, explicit: bool) -> bool:
	if t == null or not is_instance_valid(t):
		return false
	if not t.alive:
		return false
	if t.team == team:
		return false
	var is_unit: bool = t.get("role") != null
	if is_unit and t.garrison != null:
		return false
	if not explicit and not game.unit_visible_to(t, team):
		return false
	return true


func _dist_to(t) -> float:
	if t.get("role") != null:
		return maxf(0.0, position.distance_to(t.position) - t.radius * 0.5)
	return t.dist_to(position)


func _w_can_hit(w: Dictionary, t) -> bool:
	var is_unit: bool = t.get("role") != null
	var is_air_t: bool = is_unit and t.role == "air"
	var aa: bool = bool(w.get("aa_only", false))
	if str(w.get("kind", "")) == "kamikaze":
		return true
	if aa != is_air_t:
		return false
	return true


func _w_should_use(w: Dictionary, t, d: float) -> bool:
	if not _w_can_hit(w, t):
		return false
	var rng: float = wpn_range(w)
	var minr: float = float(w.get("min_range", 0.0))
	if d > rng or d < minr:
		return false
	var is_unit: bool = t.get("role") != null
	if is_unit and float(w.get("ap", 0.0)) >= 50.0 and t.role == "inf" and kind != "tank" and d > 230.0:
		return false
	if kind == "tank" and is_unit and t.role == "inf" and int(w.get("ap", 0)) >= 50 and d > 160.0:
		return false
	return true


func _w_ready(i: int, w: Dictionary) -> bool:
	if i < 0 or i >= cds.size():
		return false
	if float(cds[i]) > 0.0:
		return false
	var cost: float = float(w.get("cost", 0.0))
	if cost > 0.0 and ammo < cost:
		if team == 0 and not _ammo_warned:
			_ammo_warned = true
			game.notify(str(def.get("name", kind)) + " out of ammo — resupply at depot or truck", Color(1.0, 0.7, 0.4))
			game.fx.float_text(position + Vector2(0, -radius - 14.0), "OUT OF AMMO", Color(1.0, 0.6, 0.35))
		return false
	_ammo_warned = false
	return true


func _aim_at(p: Vector2, dt: float) -> void:
	var want: float = (p - position).angle()
	if has_turret:
		turret_a = rotate_toward(turret_a, want, turret_speed * dt)
		_update_visual_facing()
	else:
		heading = lerp_angle(heading, want, clampf(dt * 8.0, 0.0, 1.0))
		_update_visual_facing()


func _aimed_at(p: Vector2) -> bool:
	if not has_turret:
		return true
	var want: float = (p - position).angle()
	return absf(angle_difference(turret_a, want)) < 0.14


func _update_combat(dt: float) -> void:
	if role == "inf":
		return
	for i in cds.size():
		if float(cds[i]) > 0.0:
			cds[i] = float(cds[i]) - dt
	if suppress > 0.0:
		suppress = maxf(0.0, suppress - dt * 2.0)
	if weapons.is_empty():
		return
	if turret_stun_t > 0.0:
		return
	acq_t -= dt
	var ot: String = str(order.get("type", "idle"))
	var auto_ok: bool = ot == "idle" or ot == "hold" or ot == "attack_move" or ot == "move"
	if role == "arty" and ot == "move":
		auto_ok = false
	if ot == "attack" or ot == "attack_ground" or ot == "kamikaze" or ot == "work" or ot == "build" or ot == "garrison" or ot == "enter_ifv":
		auto_ok = false
	if kind == "fpv":
		auto_ok = false
	if acq_t <= 0.0:
		acq_t = 0.35
		if auto_ok:
			target = _acquire()
		elif target != null and not _target_valid(target, true):
			target = null
	if target == null or not is_instance_valid(target) or not target.alive:
		target = null
		return
	if not auto_ok and ot != "attack":
		target = null
		return
	if target.team == team:
		target = null
		return
	if role == "arty" and target.get("role") != null and not game.unit_visible_to(target, team):
		target = null
		return
	if not _target_valid(target, true):
		target = null
		return
	var d: float = _dist_to(target)
	_aim_at(target.position, dt)
	for i in weapons.size():
		var w: Dictionary = weapons[i]
		if str(w.get("kind", "")) == "arty":
			if not _w_ready(i, w) or not _w_should_use(w, target, d):
				continue
			if not _aimed_at(target.position):
				continue
			if target.get("role") != null and not game.unit_visible_to(target, team):
				continue
			_fire_arty(w, target.position)
		else:
			if not _w_ready(i, w) or not _w_should_use(w, target, d):
				continue
			if not _aimed_at(target.position):
				continue
			if not _has_los_to(target):
				continue
			_fire_direct(i, w, target)
	if _moved == false and not has_turret and ot != "move" and ot != "attack_move":
		pass


func _has_los_to(t) -> bool:
	if t.get("role") == "air":
		return true
	var other_cell: Vector2i = game.world.cell_of(t.position)
	return game.world.los(cell(), other_cell)


func _acquire():
	var best = null
	var best_score: float = 1e12
	var my_cell: Vector2i = cell()
	var is_arty: bool = role == "arty"
	for e in game.units:
		if not e.alive or e.team == team or e.garrison != null:
			continue
		var d: float = position.distance_to(e.position) - e.radius * 0.5
		if d > max_weapon_range():
			continue
		if not game.unit_visible_to(e, team):
			continue
		var ok: bool = false
		for w in weapons:
			if str(w.get("kind", "")) == "kamikaze":
				continue
			if not _w_should_use(w, e, d):
				continue
			if str(w.get("kind", "")) == "arty":
				ok = true
				break
			if e.role == "air" or game.world.los(my_cell, e.cell()):
				ok = true
				break
		if not ok:
			continue
		var score: float = d
		if e.role == "veh" and float(weapons[0].get("ap", 0.0)) >= 60.0:
			score -= 250.0
		if e.role == "inf" and float(weapons[0].get("ap", 0.0)) >= 60.0:
			score += 500.0
		if e.role == "air":
			score += 60.0
		if kind == "aa" and e.role == "air":
			score -= 500.0
		if score < best_score:
			best_score = score
			best = e
	for e in game.soldiers_near(position, max_weapon_range() + 20.0):
		if not e.alive or e.team == team:
			continue
		if e.squad != null and e.squad.garrison != null:
			continue
		if not game.soldier_visible_to(e, team):
			continue
		var d: float = position.distance_to(e.position)
		if d > max_weapon_range():
			continue
		var ok: bool = false
		for w in weapons:
			if str(w.get("kind", "")) == "kamikaze":
				continue
			if not _w_should_use(w, e, d):
				continue
			if str(w.get("kind", "")) == "arty":
				ok = true
				break
			if game.world.los(my_cell, e.cell()):
				ok = true
				break
		if not ok:
			continue
		var score3: float = d
		if float(weapons[0].get("ap", 0.0)) >= 60.0:
			score3 += 500.0
		if score3 < best_score:
			best_score = score3
			best = e
	return best


func _eff_weapon(w: Dictionary) -> Dictionary:
	if kind == "tank" and str(w.get("kind", "")) == "shell" and float(w.get("ap", 0.0)) >= 80.0:
		if ammo_mode == "he":
			var w2: Dictionary = w.duplicate()
			w2["dmg"] = float(w.get("dmg", 100.0)) * 1.15
			w2["ap"] = 22.0
			w2["blast"] = float(w.get("blast", 0.0)) + 42.0
			w2["ammo_type"] = "he"
			return w2
		if ammo_mode == "heat":
			var w3: Dictionary = w.duplicate()
			w3["dmg"] = float(w.get("dmg", 100.0)) * 0.95
			w3["ap"] = 110.0
			w3["blast"] = float(w.get("blast", 0.0)) * 0.6
			w3["ammo_type"] = "heat"
			return w3
		var w4: Dictionary = w.duplicate()
		w4["ammo_type"] = "ap"
		return w4
	return w


func _fire_direct(i: int, w: Dictionary, t) -> void:
	var cost: float = float(w.get("cost", 0.0))
	ammo = maxf(0.0, ammo - cost)
	reveal_t = Data.SNIPER_REVEAL
	cds[i] = 1.0 / maxf(float(w.get("rof", 1.0)), 0.001)
	var k: String = str(w.get("kind", "bullet"))
	var muzzles: int = 1
	if k == "bullet":
		game.fire_bullet(self, t, w, i)
	elif k == "shell":
		game.fire_shell(self, t, _eff_weapon(w))
	elif k == "atgm":
		game.fire_shell(self, t, w)


func _fire_arty(w: Dictionary, pos: Vector2) -> void:
	var idx: int = _arty_index()
	if not _w_ready(idx, w):
		return
	reveal_t = Data.SNIPER_REVEAL
	ammo = maxf(0.0, ammo - float(w.get("cost", 0.0)))
	cds[idx] = 1.0 / maxf(float(w.get("rof", 0.05)), 0.001)
	game.fire_arty(self, pos, w)


# ============================================================ damage

func take_damage(dmg: float, ap: float, from_pos: Vector2, dtype: String, g, ammo: String = "ap") -> float:
	if not alive:
		return 0.0
	# Hard tier: veteran OPFOR (deal +22 %, take -18 %)
	if game != null and int(game.ai_level) >= 2:
		if team == 1:
			dmg *= 0.82
		elif team == 0:
			dmg *= 1.22
	if garrison != null and dtype != "inside":
		garrison.take_damage(dmg, g)
		return 0.0
	if role == "veh" and game != null and game.tech != null:
		dmg *= maxf(0.25, 1.0 - game.tech.mod(team, "veh_armor"))
	if role == "inf":
		return _damage_soldiers(dmg, ap, from_pos, dtype, g)
	var applied: float = dmg
	var is_inf: bool = role == "inf"
	if role == "veh" and dtype != "fire":
		var zone: String = Armor.hit_zone(self, from_pos)
		last_hit_zone = zone
		var armor: float = Armor.armor_value(self, zone)
		var res: Dictionary = Armor.armor_pen(dmg, ap, armor, zone, ammo, era)
		if not bool(res["pen"]):
			return 0.0
		applied = float(res["dmg"])
		if bool(res["era_used"]) and era > 0:
			era -= 1
			if g != null:
				g.bus.emit("era_triggered", {"unit": self, "team": team})
		if dtype != "blast" and g != null:
			if (kind == "tank" or kind == "ifv") and ap >= 80.0 and immobilized_t <= 0.0 and g._rng.randf() < Data.TRACK_HIT_CHANCE:
				immobilized_t = Data.IMMOB_TIME
				last_crit = "track"
				if team == 0 and g != null:
					g.notify("Track hit — " + str(def.get("name", "vehicle")) + " immobilized", Color(1.0, 0.6, 0.35))
					g.audio.play("alarm", position, -8.0)
			elif has_turret and zone in ["side", "rear"] and turret_stun_t <= 0.0 and g._rng.randf() < 0.08:
				turret_stun_t = 6.0
				last_crit = "turret"
				if team == 0:
					g.notify("Turret jammed — " + str(def.get("name", "vehicle")), Color(1.0, 0.7, 0.4))
			elif zone == "rear" and kind in ["tank", "ifv", "mlrs", "howitzer"] and hp <= max_hp * 0.45 and g._rng.randf() < 0.12:
				applied *= 1.4
				last_crit = "ammo_rack"
				if g.fx != null:
					g.fx.explosion(position, 20.0, false)
				g.bus.emit("ammo_rack_hit", {"unit": self, "team": team})
	if is_inf:
		var cm: float = game.world.cover_at(cell(), true)
		if dtype == "blast":
			cm = clampf(cm * 1.5, 0.5, 1.0)
		applied *= cm
		suppress = minf(2.0, suppress + 1.2 if dtype == "blast" else suppress + 0.35)
	if dtype == "blast":
		if role == "veh":
			applied *= 0.75
		var tc: Vector2i = cell()
		if game.world.ground_at(tc.x, tc.y) == Data.G_TOWN:
			applied *= Data.TOWN_BLAST_MULT
	hp -= applied
	if hp <= 0.0:
		hp = 0.0
		die(g)
	else:
		if team == 0 and applied > 8.0 and g != null:
			g.on_unit_hit_feedback(self, applied)
	return applied


func _armor_vs(from_pos: Vector2) -> float:
	var af: float = float(def.get("armor_f", 0.0))
	var asd: float = float(def.get("armor_s", af))
	if af <= 0.0 and asd <= 0.0:
		return 0.0
	var dir: Vector2 = (from_pos - position)
	if dir.length() < 0.01:
		return asd
	dir = dir.normalized()
	var facing: Vector2 = Vector2.from_angle(heading)
	var dot: float = dir.dot(facing)
	if dot > 0.707:
		return af
	if dot < -0.5:
		return asd * 0.6
	return asd


func die(g) -> void:
	if not alive:
		return
	alive = false
	hp = 0.0
	if role == "inf":
		for sd in soldiers:
			sd.alive = false
			sd.hp = 0.0
	if garrison != null:
		garrison.remove_garrison(self)
		garrison = null
	if passenger != null and is_instance_valid(passenger):
		var p = passenger
		passenger = null
		p.in_transport = null
		p.visible = true
		p.position = game.world.nearest_free_point(position + Vector2(30, 20))
		p.snap_soldiers()
		p._clear_order()
	if in_transport != null and is_instance_valid(in_transport):
		if in_transport.passenger == self:
			in_transport.passenger = null
		in_transport = null
	visible = false
	if g != null:
		g.on_unit_died(self)


func resupply_amounts(need_f: float, need_a: float) -> Vector2:
	return Vector2(clampf(need_f, 0.0, max_fuel - fuel), clampf(need_a, 0.0, max_ammo - ammo))

func status_text() -> String:
	if not alive:
		return ""
	if suppress > 2.2:
		return "PINNED"
	if suppress > 1.2:
		return "SUPPRESSED"
	if _stuck_t > 0.9:
		return "BLOCKED"
	if max_fuel > 0.0 and fuel <= 0.5:
		return "NO FUEL"
	if max_ammo > 0.0 and ammo < 0.5:
		return "NO AMMO"
	if garrison != null:
		return "GARRISON"
	if role == "inf" and str(order.get("type", "idle")) in ["idle", "hold"] and game != null and float(game.world.cover_at(game.world.cell_of(position), true)) > 0.2:
		return "IN COVER"
	return ""
