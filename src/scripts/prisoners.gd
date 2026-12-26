extends RefCounted
## prisoners.gd — Wave 5 module "prisoners": squad surrender, POW holding, camps,
## interrogation, mistreatment crimes, escape & enemy liberation.

const Data = preload("res://scripts/data.gd")

var game = null
var pows_held: Array = [0, 0]        # prisoners held by team
var officers: Array = [0, 0]
var camp_pows: Dictionary = {}        # camp instance_id -> prisoners
var uncamped: Array = [0, 0]
var _t: float = 0.0
var _sec_t: float = 0.0
var _last_overflow: float = -999.0
var _rng := RandomNumberGenerator.new()


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	pows_held = [0, 0]
	officers = [0, 0]
	camp_pows.clear()
	uncamped = [0, 0]
	_t = 0.0
	_sec_t = 0.0
	_last_overflow = -999.0
	_rng.seed = 88421


func camps_of(team: int) -> Array:
	var out: Array = []
	for b in game.world.buildings:
		if b.alive and int(b.team) == team and b.kind == "pow_camp":
			out.append(b)
	return out


func tick(dt: float) -> void:
	_t += dt
	if _t < 0.5:
		return
	var step: float = _t
	_t = 0.0
	_surrender_scan()
	_assign_all()
	_camp_tick(step)


func _surrender_scan() -> void:
	for u in game.units.duplicate():
		if not u.alive or u.role != "inf" or bool(u.get("surrendered")):
			continue
		var total: int = u.soldiers.size()
		if total <= 0:
			continue
		var alive_n: int = 0
		var fear_sum: float = 0.0
		for s in u.soldiers:
			if s.alive:
				alive_n += 1
				fear_sum += float(s.fear)
		if alive_n <= 0:
			continue
		var cohesion: float = float(alive_n) / float(total)
		var avg_fear: float = fear_sum / float(alive_n)
		if avg_fear >= 1.6 and cohesion <= 0.25:
			u.surrendered = true
			u.order_stop()
			u.target = null
			game.bus.emit("squad_surrendered", {"team": int(u.team), "pos": u.position})
			if game.civilians != null:
				game.civilians.add_card(1 - int(u.team), {
					"card_kind": "surrender_offer", "unit": u,
					"title": "Enemy squad offers surrender",
					"text": "A shattered enemy squad raises a white flag (%d men left). Accepting takes them prisoner; refusing forces them to keep fighting." % alive_n,
					"options": [
						{"id": "accept", "label": "Accept surrender", "risk": "none", "crime": false, "desc": "Disarm and send to a POW camp."},
						{"id": "reject", "label": "Refuse", "risk": "low", "crime": false, "desc": "Fight on; slight reputation cost."},
					],
				})


func handle_surrender_option(capturing_team: int, card: Dictionary, opt: String) -> void:
	var u = card.get("unit", null)
	if u == null or not is_instance_valid(u) or not u.alive:
		return
	if opt == "accept" and bool(u.get("surrendered")):
		var men: int = u.alive_soldier_count()
		pows_held[capturing_team] = int(pows_held[capturing_team]) + men
		if men >= 3:
			officers[capturing_team] = int(officers[capturing_team]) + 1
		game.pools[int(u.team)]["men"] = maxf(0.0, float(game.pools[int(u.team)].get("men", 0.0)) - float(men))
		u.surrendered = false
		u.alive = false
		game.bus.emit("pow_captured", {"team": capturing_team, "men": men})
	else:
		u.surrendered = false
		for s in u.soldiers:
			if s.alive:
				s.fear = maxf(0.7, float(s.fear) - 0.5)
		if game.civilians != null:
			game.civilians.reputation[capturing_team] = float(game.civilians.reputation[capturing_team]) - 0.02
		game.bus.emit("surrender_rejected", {"team": capturing_team})
	_assign_all()


func _assign_all() -> void:
	var seen: Dictionary = {}
	for team in 2:
		var remaining: int = int(pows_held[team])
		for b in camps_of(team):
			var id: int = int(b.get_instance_id())
			seen[id] = true
			var take: int = mini(24, remaining)
			camp_pows[id] = take
			remaining -= take
		uncamped[team] = maxi(0, remaining)
		if remaining > 0 and float(game.time_s) - _last_overflow > 12.0:
			_last_overflow = float(game.time_s)
			game.bus.emit("pow_overflow", {"team": team, "men": remaining})
	for k in camp_pows.keys():
		if not seen.has(int(k)):
			camp_pows.erase(k)


func _camp_tick(step: float) -> void:
	_sec_t += step
	if _sec_t < 1.0:
		return
	var sec: float = _sec_t
	_sec_t = 0.0
	for team in 2:
		for b in camps_of(team):
			var id: int = int(b.get_instance_id())
			var n: int = int(camp_pows.get(id, 0))
			if n <= 0:
				continue
			# liberation by enemy infantry close to the camp
			var freed: bool = false
			for u in game.units:
				if u.alive and int(u.team) != team and u.role != "air" and u.position.distance_to(b.position) <= 230.0:
					freed = true
					break
			if freed:
				pows_held[team] = maxi(0, int(pows_held[team]) - n)
				camp_pows[id] = 0
				game.bus.emit("pow_liberated", {"team": team, "men": n, "pos": b.position})
				if team == 0:
					game.notify("POW camp liberated by the enemy (-%d prisoners)" % n, Color(1.0, 0.6, 0.4))
				continue
			# food supply
			var pool: Dictionary = game.pools[team]
			var need: float = 0.02 * float(n) * sec
			var food: float = float(pool.get("food", 0.0))
			var fed: bool = food >= need
			if fed:
				pool["food"] = food - need
			# guards: friendly inf squads within 260 px
			var guards: int = 0
			for u in game.units:
				if u.alive and int(u.team) == team and u.role == "inf" and u.position.distance_to(b.position) <= 260.0:
					guards += 1
			var need_guards: int = int(ceil(float(n) / 6.0))
			var under: float = 0.0 if guards >= need_guards else 1.0 - float(guards) / float(maxi(1, need_guards))
			var p_escape: float = 0.05 + 0.25 * under + (0.15 if not fed else 0.0)
			if _rng.randf() < p_escape:
				var esc: int = maxi(1, int(ceil(float(n) * 0.2)))
				esc = mini(esc, n)
				pows_held[team] = maxi(0, int(pows_held[team]) - esc)
				camp_pows[id] = n - esc
				game.bus.emit("pow_escape", {"team": team, "men": esc})
				if team == 0:
					game.notify("%d prisoners escaped from the POW camp" % esc, Color(1.0, 0.7, 0.4))


func interrogate(team: int) -> bool:
	if int(pows_held[team]) <= 0 or game.intel == null:
		return false
	var hq = game.hq_of(1 - team)
	var pos: Vector2 = (hq.position if hq != null else game.world.center()) + Vector2(_rng.randf_range(-80.0, 80.0), _rng.randf_range(-80.0, 80.0))
	var conf: float = 0.8 if int(officers[team]) > 0 else 0.65
	game.intel.add_contact(team, "pow_report", pos, conf, "pow_interrogation", "platoon")
	if int(officers[team]) > 0:
		game.intel.add_contact(team, "pow_tech", pos + Vector2(40, -40), 0.75, "pow_interrogation", "platoon")
	game.bus.emit("pow_interrogated", {"team": team, "officers": int(officers[team])})
	return true


func mistreat(team: int) -> bool:
	if int(pows_held[team]) <= 0:
		return false
	if game.civilians != null:
		game.civilians.war_crimes.append({"team": team, "kind": "pow_mistreatment", "t": float(game.time_s)})
		game.civilians.condemned[team] = true
		game.civilians.reputation[team] = float(game.civilians.reputation[team]) - 0.4
	game.bus.emit("pow_mistreated", {"team": team})
	return true


func release(team: int, n: int = 1) -> int:
	var give: int = mini(maxi(n, 0), int(pows_held[team]))
	if give <= 0:
		return 0
	pows_held[team] = int(pows_held[team]) - give
	officers[team] = maxi(0, int(officers[team]) - (1 if give >= 3 else 0))
	if game.civilians != null:
		game.civilians.reputation[team] = float(game.civilians.reputation[team]) + 0.04
	_assign_all()
	game.bus.emit("pow_released", {"team": team, "men": give})
	return give


func stats() -> Dictionary:
	return {"held0": int(pows_held[0]), "held1": int(pows_held[1]), "camps0": camps_of(0).size(), "camps1": camps_of(1).size(), "officers0": int(officers[0]), "uncamped0": int(uncamped[0])}
