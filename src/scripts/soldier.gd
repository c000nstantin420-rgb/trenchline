extends RefCounted
## Soldier.gd — one individual infantryman: own position, weapon, ammo, cover, life.

const Data = preload("res://scripts/data.gd")

var game = null
var squad = null
var team: int = 0
var role: String = "inf"
var kind: String = "soldier"
var wclass: String = "rifle"
var w: Dictionary = {}
var alive: bool = true
var hp: float = Data.SOLDIER_HP
var max_hp: float = Data.SOLDIER_HP
var radius: float = Data.SOLDIER_RADIUS
var position: Vector2 = Vector2.ZERO
var heading: float = 0.0
var has_turret: bool = false
var turret_a: float = 0.0
var ammo: float = 0.0
var max_ammo: float = 0.0
var grenades: int = 0
var max_grenades: int = 0
var cd: float = 0.0
var acq_t: float = 0.0
var aim_t: float = 0.0
var aim_target = null
var nade_cd: float = 0.0
var target = null
var suppress: float = 0.0
var reveal_t: float = 0.0
var moving: bool = false
var slot: Vector2 = Vector2.ZERO
var idx: int = 0

# Wave 4 human model (contract 4.3)
var morale: float = 0.7
var fear: float = 0.0
var stamina: float = 1.0
var satiety: float = 0.95
var xp: int = 0
var injuries: Array = []
var bleeding: float = 0.0
var carried_kg: float = 0.0

var garrison:
	get:
		return squad.garrison if squad != null else null


func setup(cls: String, ammo_: float, grenades_: int) -> void:
	wclass = cls
	w = Data.SOLDIER_WEAPONS[cls]
	ammo = ammo_
	max_ammo = ammo_
	grenades = grenades_
	max_grenades = grenades_
	hp = Data.SOLDIER_HP
	max_hp = Data.SOLDIER_HP
	radius = Data.SOLDIER_RADIUS
	morale = 0.7
	fear = 0.0
	stamina = 1.0
	satiety = 0.95
	xp = 0
	injuries = []
	bleeding = 0.0
	carried_kg = 0.0


func cell() -> Vector2i:
	return game.world.cell_of(position)


func on_hill() -> bool:
	var c: Vector2i = cell()
	return game.world.elev_at(c.x, c.y) != 0


func range_px() -> float:
	var r: float = float(w.get("range", 100.0))
	if wclass == "sniper" and on_hill():
		var e: int = game.world.elev_at(position.x / 32, position.y / 32)
		r *= 1.0 + (Data.HILL_SNIPER_BASE - 1.0) + Data.HILL_SNIPER_STEP * float(maxi(e - 1, 0))
	if squad != null and squad.garrison != null:
		r *= Data.GARRISON_RANGE
	return r


func eff_speed() -> float:
	if squad == null:
		return 0.0
	var c: Vector2i = cell()
	var wm: float = game.world.speed_mul(c)
	if wm <= 0.0:
		wm = 1.0
	var spd: float = float(squad.def.get("speed", 56.0)) * wm
	if game.world.elev_at(c.x, c.y) != 0:
		spd *= Data.HILL_SPEED
	if suppress > 1.1:
		return 0.0
	if suppress > 0.5:
		spd *= 0.65
	if game != null and game.people != null:
		spd *= game.people.speed_mult(self)
	return spd


func update(dt: float) -> void:
	if not alive:
		return
	if cd > 0.0:
		cd = maxf(0.0, cd - dt)
	if nade_cd > 0.0:
		nade_cd = maxf(0.0, nade_cd - dt)
	if suppress > 0.0:
		suppress = maxf(0.0, suppress - dt * 2.0)
	if reveal_t > 0.0:
		reveal_t = maxf(0.0, reveal_t - dt)
	if squad == null or not squad.alive:
		return
	if squad.in_transport != null:
		position = squad.in_transport.position
		return
	if squad.garrison != null:
		position = _garrison_spot()
		_combat(dt)
		return
	_move_to_slot(dt)
	_combat(dt)


func _garrison_spot() -> Vector2:
	if squad == null or squad.garrison == null:
		return position
	return squad.garrison.position + slot.rotated(0.7) * 0.8


func _move_to_slot(dt: float) -> void:
	moving = false
	if squad == null:
		return
	var want: Vector2 = squad.position + slot.rotated(squad.heading)
	var dv: Vector2 = want - position
	var d: float = dv.length()
	if d <= 2.0:
		return
	var spd: float = eff_speed()
	if spd <= 0.01:
		return
	var step: float = minf(spd * dt, d)
	var dir: Vector2 = dv / d
	var np: Vector2 = position + dir * step
	if game.world.is_solid_cell(game.world.cell_of(np)):
		var moved: bool = false
		for ang in [0.785, -0.785, 1.35, -1.35, 1.57, -1.57]:
			var cand: Vector2 = position + dir.rotated(ang) * step
			if not game.world.is_solid_cell(game.world.cell_of(cand)):
				np = cand
				moved = true
				break
		if not moved:
			return
	position = np
	moving = true
	heading = lerp_angle(heading, dir.angle(), clampf(dt * 10.0, 0.0, 1.0))


func _combat(dt: float) -> void:
	var sq = squad
	var ot: String = str(sq.order.get("type", "idle"))
	if ot == "work" or ot == "build" or ot == "enter_ifv":
		target = null
		return
	var ord_t = sq.target if ot == "attack" else null
	if ord_t != null and (not is_instance_valid(ord_t) or not ord_t.alive or not game.unit_visible_to(ord_t, team)):
		ord_t = null
	acq_t -= dt
	if acq_t <= 0.0 or target == null or not is_instance_valid(target) or not target.alive or not game.unit_visible_to(target, team):
		acq_t = 0.4 + 0.09 * float(idx % 5)
		target = _pick_target(ord_t)
	if target == null or not is_instance_valid(target) or not target.alive:
		target = null
		return
	if not game.unit_visible_to(target, team):
		target = null
		return
	var tp: Vector2 = target.position
	var tr: float = float(target.radius) if target.get("role") != null else 0.0
	var d: float = maxf(0.0, position.distance_to(tp) - tr * 0.5)
	if d > range_px():
		return
	if wclass != "manpads":
		_try_grenade(d)
	if d < 20.0:
		return
	if sq.garrison == null and target.get("role") != "air":
		if not game.world.los(cell(), game.world.cell_of(tp)):
			return
	if target != aim_target:
		aim_target = target
		aim_t = float(w.get("aim", 0.5))
		if game != null and game.people != null:
			aim_t = aim_t * maxf(0.3, game.people.aim_mult(self)) / maxf(0.5, game.people.xp_mult(self))
	heading = lerp_angle(heading, (tp - position).angle(), clampf(dt * 12.0, 0.0, 1.0))
	if aim_t > 0.0:
		aim_t = maxf(0.0, aim_t - dt)
		return
	if cd > 0.0 or ammo < 1.0:
		return
	if (wclass == "sniper" or wclass == "at") and moving:
		return
	ammo -= 1.0
	cd = 1.0 / maxf(float(w.get("rof", 1.0)), 0.001)
	if game != null and game.people != null:
		cd = cd / maxf(0.5, game.people.xp_mult(self)) / maxf(0.3, game.people.rof_mult(self))
	if suppress > 0.5:
		cd *= 1.35
	_signal_fire()
	if str(w.get("kind", "bullet")) == "bullet":
		game.fire_bullet(self, target, w, 0)
	else:
		game.fire_shell(self, target, w)


func _signal_fire() -> void:
	reveal_t = Data.SNIPER_REVEAL
	if squad != null:
		squad.reveal_t = Data.SNIPER_REVEAL
		for x in squad.soldiers:
			if x.alive:
				x.reveal_t = Data.SNIPER_REVEAL


func _try_grenade(d: float) -> void:
	if suppress > 1.2 and grenades > 0 and nade_cd <= 0.0:
		var cc: Vector2i = cell()
		var cver: bool = squad.garrison != null or game.world.strct_at(cc.x, cc.y) == Data.S_TRENCH or game.world.ground_at(cc.x, cc.y) == Data.G_FOREST
		if cver:
			var st = target
			if st != null and is_instance_valid(st) and st.alive:
				var ds: float = position.distance_to(st.position)
				if ds > 55.0 and ds < 320.0:
					grenades -= 1
					nade_cd = 16.0
					game.throw_smoke(st.position, 80.0, 14.0, team)
					return
	if grenades <= 0 or nade_cd > 0.0:
		return
	if d < 45.0 or d > Data.GRENADE_RANGE:
		return
	var t = target
	if t == null or not is_instance_valid(t) or not t.alive:
		return
	var tcell: Vector2i = game.world.cell_of(t.position)
	var entrenched: bool = game.world.strct_at(tcell.x, tcell.y) == Data.S_TRENCH
	if not entrenched:
		if game.world.cover_at(tcell, true) < 0.8:
			entrenched = true
		elif t.get("garrison") != null:
			entrenched = true
		elif t.get("squad") != null and t.squad != null and t.squad.garrison != null:
			entrenched = true
	if not entrenched:
		return
	grenades -= 1
	nade_cd = Data.GRENADE_CD
	game.throw_grenade(self, t.position + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)))


func _can_engage(t) -> bool:
	var t_role = t.get("role")
	if wclass == "manpads":
		return t_role == "air"
	if t_role == "inf":
		return wclass != "at"
	if t_role == "veh":
		return wclass == "at"
	if t_role == "air":
		return false
	return true


func _pick_target(ord_t):
	if ord_t != null and _can_engage(ord_t):
		var dd: float = position.distance_to(ord_t.position) - float(ord_t.radius) * 0.5
		if dd <= range_px() + 40.0:
			return ord_t
	var wr: float = range_px()
	var best = null
	var best_d: float = 1e12
	var my_cell: Vector2i = cell()
	if wclass != "at" and wclass != "manpads":
		for e in game.soldiers_near(position, wr + 16.0):
			if not e.alive or e.team == team:
				continue
			if e.squad != null and e.squad.garrison != null:
				continue
			if not game.soldier_visible_to(e, team):
				continue
			var d: float = position.distance_to(e.position)
			if d > wr:
				continue
			if not game.world.los(my_cell, e.cell()):
				continue
			if d < best_d:
				best_d = d
				best = e
	if best != null:
		return best
	for e in game.units:
		if not e.alive or e.team == team:
			continue
		if e.role == "inf":
			continue
		if not game.unit_visible_to(e, team):
			continue
		if not _can_engage(e):
			continue
		var d2: float = maxf(0.0, position.distance_to(e.position) - e.radius * 0.5)
		if d2 > wr:
			continue
		if e.role != "air" and not game.world.los(my_cell, e.cell()):
			continue
		if d2 < best_d:
			best_d = d2
			best = e
	return best


func take_damage(dmg: float, ap: float, from_pos: Vector2, dtype: String, g) -> float:
	if not alive:
		return 0.0
	var applied: float = dmg
	var c: Vector2i = cell()
	if dtype != "inside":
		var cm: float = game.world.cover_at(c, true)
		if dtype == "blast":
			cm = clampf(cm * 1.5, 0.5, 1.0)
			if game.world.ground_at(c.x, c.y) == Data.G_TOWN:
				cm *= Data.TOWN_BLAST_MULT
		applied *= cm
	suppress = minf(2.0, suppress + (1.2 if dtype == "blast" else 0.35))
	hp -= applied
	if hp <= 0.0:
		hp = 0.0
		die(g)
		return applied
	if game != null and game.people != null and dtype != "fire":
		game.people.on_soldier_hit(self, dtype, applied)
	return applied


func die(g) -> void:
	if not alive:
		return
	alive = false
	hp = 0.0
	if g != null:
		g.on_soldier_died(self)
	if squad != null and is_instance_valid(squad):
		squad.on_soldier_died(self)
	if g != null and g.people != null:
		g.people.on_soldier_died(self)