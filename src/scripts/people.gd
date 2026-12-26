extends RefCounted
## people.gd — Wave 4 module "people": injuries, bleeding, fear/morale, stamina, satiety,
## XP, field medics, field hospital (aidpost) treatment, training, retreat behaviour.

const Data = preload("res://scripts/data.gd")
const Inj = preload("res://scripts/content/injuries.gd")

var game = null
var _acc: float = 0.0
var _rng := RandomNumberGenerator.new()
var _retreat_cd: Dictionary = {}


func setup(g) -> void:
	game = g
	_rng.seed = 77123
	reset()


func reset() -> void:
	_acc = 0.0
	_retreat_cd.clear()
	_rng.seed = 77123


var _bld_cache: Array = [[], []]
var _bkind_cache: Dictionary = {}
var _cache_ok: bool = false


func _rebuild_bld_cache() -> void:
	_bld_cache = [[], []]
	_bkind_cache = {}
	for b in game.world.buildings:
		if not b.alive or int(b.team) < 0 or int(b.team) > 1:
			continue
		_bld_cache[int(b.team)].append(b.position)
		if not _bkind_cache.has(b.kind):
			_bkind_cache[b.kind] = [[], []]
		_bkind_cache[b.kind][int(b.team)].append(b.position)
	_cache_ok = true


func tick(dt: float) -> void:
	_acc += dt
	if _acc < 0.25:
		return
	var step: float = _acc
	_acc = 0.0
	_rebuild_bld_cache()
	_medic_pass(step)
	for s in game.soldiers.duplicate():
		if s.alive:
			tick_soldier(s, step)
	_cache_ok = false


func tick_soldier(s, dt: float) -> void:
	if s == null or not s.alive:
		return
	# ---- ongoing injury damage / bleeding
	if s.bleeding > 0.0:
		s.hp -= s.bleeding * dt
		if s.hp <= 0.0:
			s.hp = 0.0
			s.die(game)
			return
	for inj in s.injuries:
		var d: Dictionary = Inj.INJURIES.get(str(inj["type"]), {})
		var hpd: float = float(d.get("hp", 0.0))
		if hpd > 0.0:
			s.hp -= hpd * dt
			if s.hp <= 0.0:
				s.hp = 0.0
				s.die(game)
				return
	# ---- satiety drains over time (~8 min full -> 0)
	s.satiety = clampf(s.satiety - dt / 480.0, 0.0, 1.0)
	var sq = s.squad
	var stationary: bool = sq == null or sq.garrison != null or str(sq.order.get("type", "idle")) in ["idle", "hold", "garrison"]
	# resupply from own buildings with the team food pool
	if s.satiety < 0.95 and _near_own_building(s, 230.0):
		var pool: Dictionary = game.pools[int(s.team)]
		var food: float = float(pool.get("food", 0.0))
		if food > 0.5:
			var eat: float = minf(food, 0.08 * dt)
			pool["food"] = food - eat
			s.satiety = clampf(s.satiety + 0.11 * dt, 0.0, 1.0)
	# ---- starvation
	if s.satiety < 0.15:
		s.morale = maxf(0.0, s.morale - 0.02 * dt)
		s.stamina = maxf(0.0, s.stamina - 0.04 * dt)
		s.fear = minf(2.0, s.fear + 0.012 * dt)
	# ---- stamina
	if s.moving:
		s.stamina = maxf(0.0, s.stamina - 0.012 * dt * (1.35 if s.satiety < 0.3 else 1.0))
	elif s.satiety > 0.2:
		s.stamina = minf(1.0, s.stamina + 0.02 * dt)
	# ---- fear / morale
	if s.suppress > 0.8:
		s.fear = minf(2.0, s.fear + 0.07 * dt)
	else:
		s.fear = maxf(0.0, s.fear - 0.03 * dt)
	if s.fear < 0.6 and s.satiety > 0.3:
		s.morale = minf(0.7, s.morale + 0.004 * dt)
	for inj2 in s.injuries:
		var d2: Dictionary = Inj.INJURIES.get(str(inj2["type"]), {})
		var fadd: float = float(d2.get("fear", 0.0))
		if fadd > 0.0:
			s.fear = minf(2.0, s.fear + fadd * dt * 0.08)
	if s.fear > 1.2 and sq != null:
		_retreat_squad(sq)
	# ---- field hospital (aidpost) treatment & rest
	if _near_own_building_kind(s, "aidpost", 175.0) and stationary:
		s.bleeding = 0.0
		_remove_injury(s, "bleed")
		s.hp = minf(s.max_hp, s.hp + 6.0 * dt)
		s.stamina = minf(1.0, s.stamina + 0.12 * dt)
		s.fear = maxf(0.0, s.fear - 0.12 * dt)
		for inj3 in s.injuries.duplicate():
			var d3: Dictionary = Inj.INJURIES.get(str(inj3["type"]), {})
			if bool(d3.get("permanent", false)):
				continue
			inj3["age"] = float(inj3.get("age", 0.0)) + dt
			if float(inj3["age"]) >= float(d3.get("heal_time", 25.0)):
				_remove_injury(s, str(inj3["type"]))
	elif stationary and s.satiety > 0.3:
		s.hp = minf(s.max_hp, s.hp + 0.6 * dt)


func _near_own_building(s, radius: float) -> bool:
	if _cache_ok:
		var r2: float = radius * radius
		for p in _bld_cache[int(s.team)]:
			if p.distance_squared_to(s.position) <= r2:
				return true
		return false
	for b in game.world.buildings:
		if b.alive and b.team == int(s.team) and b.position.distance_to(s.position) <= radius:
			return true
	return false


func _near_own_building_kind(s, kind: String, radius: float) -> bool:
	if _cache_ok and _bkind_cache.has(kind):
		var r2: float = radius * radius
		for p in _bkind_cache[kind][int(s.team)]:
			if p.distance_squared_to(s.position) <= r2:
				return true
		return false
	for b in game.world.buildings:
		if b.alive and b.team == int(s.team) and b.kind == kind and b.position.distance_to(s.position) <= radius:
			return true
	return false


# ------------------------------------------------------------ injuries
func on_soldier_hit(s, dtype: String, applied: float) -> void:
	if s == null or not s.alive or applied <= 0.0:
		return
	var chance: float = 0.0
	var kind: String = ""
	match dtype:
		"bullet":
			var r: float = _rng.randf()
			if r < 0.35:
				_roll_injury(s, ["bleed", "concussion", "fracture"], applied)
		"blast", "inside":
			_roll_injury(s, ["concussion", "burn", "fracture"], applied)
		"fire":
			if _rng.randf() < 0.45:
				add_injury(s, "burn", clampf(0.6 + applied / 30.0, 0.6, 1.6))
		"gas":
			if _rng.randf() < 0.5:
				add_injury(s, "gas", clampf(0.7 + applied / 20.0, 0.7, 1.6))
		"direct", "shell":
			_roll_injury(s, ["bleed", "concussion", "fracture"], applied)


func _roll_injury(s, pool: Array, applied: float) -> void:
	var r: float = _rng.randf()
	var pick: String = ""
	var acc: float = 0.0
	var probs: Array = [0.35, 0.15, 0.10]
	for i in mini(pool.size(), probs.size()):
		acc += float(probs[i])
		if r < acc:
			pick = str(pool[i])
			break
	if pick != "":
		add_injury(s, pick, clampf(0.6 + applied / 35.0, 0.6, 1.8))


func stabilize_squad(sq) -> int:
	if sq == null or not is_instance_valid(sq) or not sq.alive:
		return 0
	var n: int = 0
	for s in sq.soldiers:
		if not s.alive:
			continue
		if float(s.bleeding) <= 0.0 and s.injuries.is_empty():
			continue
		n += 1
		s.bleeding = 0.0
		for i in range(s.injuries.size() - 1, -1, -1):
			if str(s.injuries[i]["type"]) == "bleed":
				s.injuries.remove_at(i)
		s.hp = minf(s.max_hp, float(s.hp) + 10.0)
	if n > 0:
		game.bus.emit("medevac_stabilized", {"team": int(sq.team), "count": n})
	return n


func add_injury(s, type: String, sev: float = 1.0) -> void:
	if s == null or not s.alive or not Inj.INJURIES.has(type):
		return
	for inj in s.injuries:
		if str(inj["type"]) == type:
			inj["sev"] = maxf(float(inj["sev"]), sev)
			inj["age"] = 0.0
			inj["t"] = float(game.time_s)
			_refresh_bleed(s)
			return
	s.injuries.append({"type": type, "sev": sev, "t": float(game.time_s), "age": 0.0})
	_refresh_bleed(s)
	game.bus.emit("soldier_injury", {"team": s.team, "type": type})


func _refresh_bleed(s) -> void:
	var b: float = 0.0
	for inj in s.injuries:
		if str(inj["type"]) == "bleed":
			var d: Dictionary = Inj.INJURIES["bleed"]
			b = maxf(b, float(d.get("bleed", 1.4)) * float(inj.get("sev", 1.0)))
	s.bleeding = b


func _remove_injury(s, type: String) -> void:
	for i in range(s.injuries.size() - 1, -1, -1):
		if str(s.injuries[i]["type"]) == type:
			s.injuries.remove_at(i)
	if type == "bleed":
		s.bleeding = 0.0


func remove_injury(s, type: String) -> void:
	_remove_injury(s, type)


func on_blast(pos: Vector2, radius: float) -> void:
	for s in game.soldiers:
		if s.alive and s.position.distance_to(pos) <= radius * 1.25:
			s.fear = minf(2.0, s.fear + 0.28)
			s.morale = maxf(0.0, s.morale - 0.06)


func on_soldier_died(s) -> void:
	# squad mates lose nerve when a comrade falls
	var sq = s.squad
	if sq == null or not is_instance_valid(sq):
		return
	for o in sq.soldiers:
		if o.alive and o != s:
			o.fear = minf(2.0, o.fear + 0.35)
			o.morale = maxf(0.0, o.morale - 0.10)


func _retreat_squad(sq) -> void:
	var now: float = float(game.time_s)
	if now - float(_retreat_cd.get(sq.get_instance_id(), -999.0)) < 6.0:
		return
	var ot: String = str(sq.order.get("type", "idle"))
	if ot == "attack_ground" or ot == "work" or ot == "build":
		return
	var best: Vector2 = Vector2.ZERO
	var found: bool = false
	var c0: Vector2i = game.world.cell_of(sq.position)
	for rr in [6, 5, 4, 3]:
		for dy in range(-rr, rr + 1, 2):
			for dx in range(-rr, rr + 1, 2):
				var c := Vector2i(c0.x + dx, c0.y + dy)
				if not game.world.in_bounds(c.x, c.y):
					continue
				if game.world.cover_at(c, true) < 0.85 and not game.world.is_solid_cell(c):
					best = game.world.tile_center(c)
					found = true
					break
			if found:
				break
		if found:
			break
	if not found:
		best = game.hq_of(int(sq.team)).position if game.hq_of(int(sq.team)) != null else sq.position
	_retreat_cd[sq.get_instance_id()] = now
	sq.set_meta("retreating", true)
	sq.order_move(best)
	game.bus.emit("squad_retreat", {"team": sq.team})


# ------------------------------------------------------------ medics
func _medic_pass(dt: float) -> void:
	for u in game.units:
		if not u.alive or u.kind != "medic" or u.role != "inf":
			continue
		for sq in game.units:
			if not sq.alive or sq == u or sq.team != u.team or sq.role != "inf":
				continue
			if sq.position.distance_to(u.position) > 130.0:
				continue
			for sd in sq.soldiers:
				if not sd.alive:
					continue
				if absf(sd.hp - sd.max_hp) < 0.5 and sd.bleeding <= 0.0 and sd.injuries.is_empty():
					continue
				if sd.position.distance_to(u.position) > 150.0:
					continue
				if sd.bleeding > 0.0:
					sd.bleeding = 0.0
					_remove_injury(sd, "bleed")
				sd.hp = minf(sd.max_hp, sd.hp + 3.2 * dt)
				sd.fear = maxf(0.0, sd.fear - 0.05 * dt)
				game.bus.emit("medic_treat", {"team": sd.team})


# ------------------------------------------------------------ XP / training
func add_xp(s, n: int = 1) -> void:
	if s == null or not s.alive:
		return
	s.xp = clampi(int(s.xp) + n, 0, 3)


func train_squad(sq, n: int = 1) -> void:
	if sq == null:
		return
	for sd in sq.soldiers:
		if sd.alive:
			add_xp(sd, n)


func xp_mult(s) -> float:
	return 1.0 + 0.05 * float(s.xp) if s != null else 1.0


func training_on_spawn(u) -> void:
	if u == null or u.role != "inf":
		return
	for b in game.world.buildings:
		if b.alive and b.team == int(u.team) and b.kind == "training":
			train_squad(u, 1)
			return


# ------------------------------------------------------------ modifiers
func speed_mult(s) -> float:
	if s == null:
		return 1.0
	var m: float = 1.0
	for inj in s.injuries:
		m *= float(Inj.INJURIES.get(str(inj["type"]), {}).get("speed", 1.0))
	if s.stamina < 0.15:
		m *= 0.85
	if s.satiety < 0.15:
		m *= 0.9
	if s.fear > 1.2:
		m *= 0.9
	return m


func aim_mult(s) -> float:
	if s == null:
		return 1.0
	var m: float = 1.0
	for inj in s.injuries:
		m *= float(Inj.INJURIES.get(str(inj["type"]), {}).get("aim", 1.0))
	return m


func rof_mult(s) -> float:
	if s == null:
		return 1.0
	var m: float = 1.0
	for inj in s.injuries:
		m *= float(Inj.INJURIES.get(str(inj["type"]), {}).get("rof", 1.0))
	return m


func vision_mult(s) -> float:
	if s == null:
		return 1.0
	var m: float = 1.0
	for inj in s.injuries:
		m *= float(Inj.INJURIES.get(str(inj["type"]), {}).get("vision", 1.0))
	return m


func effective_strength(sq) -> int:
	if sq == null or sq.soldiers.is_empty():
		return 0
	var hp_cur: float = 0.0
	var hp_max: float = 0.0
	var alive_n: int = 0
	for sd in sq.soldiers:
		hp_max += sd.max_hp
		if sd.alive:
			hp_cur += sd.hp
			alive_n += 1
	var f: float = (hp_cur / maxf(hp_max, 1.0)) * 0.7 + (float(alive_n) / float(sq.soldiers.size())) * 0.3
	return int(clampf(f, 0.0, 1.0) * 100.0)


func status_text(s) -> String:
	if s == null or not s.alive:
		return "DEAD"
	var tags: Array = []
	for inj in s.injuries:
		var t: String = str(inj["type"])
		tags.append({"bleed": "BLEED", "fracture": "FRAC", "concussion": "CONC", "burn": "BURN", "gas": "GAS", "shock": "SHOCK", "frostbite": "FROST", "amputation": "AMPUT"}.get(t, t.to_upper()))
	if s.fear > 1.2:
		tags.append("PANIC")
	elif s.fear > 0.8:
		tags.append("FEAR")
	if s.satiety < 0.15:
		tags.append("HUNGER")
	elif s.satiety < 0.35:
		tags.append("HUNGRY")
	if s.stamina < 0.15:
		tags.append("TIRED")
	if tags.is_empty():
		return "OK"
	return " ".join(tags)
