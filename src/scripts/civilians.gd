extends RefCounted
## civilians.gd — Wave 5 module "civilians": city states, siege, ROE decision cards, attitude,
## partisan raids, civilian intel, reputation / condemned flags.

const Data = preload("res://scripts/data.gd")
const Roes = preload("res://scripts/content/roes.gd")

var game = null
var cities: Array = []
var pending: Array = [[], []]
var reputation: Array = [0.0, 0.0]
var condemned: Array = [false, false]
var war_crimes: Array = []
var _acc: float = 0.0
var _slow: float = 0.0
var _next_card: int = 1
var _rng := RandomNumberGenerator.new()


func setup(g) -> void:
	game = g
	_build_cities()
	reset()


func _build_cities() -> void:
	cities.clear()
	var w = game.world
	for i in w.towns.size():
		var t: Dictionary = w.towns[i]
		var center: Vector2 = w.tile_center(Vector2i(int(t["cx"]), int(t["cy"])))
		var rad: float = maxf(320.0, float(int(t["r"])) * float(w.TS) * 0.85)
		var houses: Array = []
		for b in w.buildings:
			if b.alive and b.kind == "house" and b.position.distance_to(center) <= rad + 48.0:
				houses.append(b)
		cities.append({
			"id": i, "name": str(t.get("name", "Town %d" % i)), "center": center, "radius": rad,
			"houses": houses, "pop": maxi(40, houses.size() * 10),
			"pop0": maxi(40, houses.size() * 10),
			"attitude": {"0": 0.0, "1": 0.0}, "fear": 0.0, "supplies": 1.0,
			"siege": false, "siege_by": -1, "owner": -1, "roe": "", "surrender_t": 0.0,
			"cap_t": 0.0, "hunger_t": 0.0, "civ_loss": 0.0, "partisan": 0.0,
			"evac": false, "capitulated": false, "last_raid": -999.0, "last_intel": -999.0,
		})


func reset() -> void:
	pending = [[], []]
	reputation = [0.0, 0.0]
	condemned = [false, false]
	war_crimes.clear()
	_acc = 0.0
	_slow = 0.0
	_next_card = 1
	_rng.seed = 5150
	# rebuild cities after map regeneration (houses may be new objects)
	for c in cities:
		c["attitude"] = {"0": 0.0, "1": 0.0}
		c["fear"] = 0.0
		c["supplies"] = 1.0
		c["siege"] = false
		c["siege_by"] = -1
		c["owner"] = -1
		c["roe"] = ""
		c["surrender_t"] = 0.0
		c["cap_t"] = 0.0
		c["hunger_t"] = 0.0
		c["civ_loss"] = 0.0
		c["partisan"] = 0.0
		c["evac"] = false
		c["capitulated"] = false
		c["pop"] = int(c.get("pop0", 40))
		c["last_raid"] = -999.0
		c["last_intel"] = -999.0
	_refresh_houses()


func _refresh_houses() -> void:
	var w = game.world
	for c in cities:
		var houses: Array = []
		for b in w.buildings:
			if b.alive and b.kind == "house" and b.position.distance_to(c["center"]) <= float(c["radius"]) + 48.0:
				houses.append(b)
		c["houses"] = houses


# ------------------------------------------------------------ cards
func add_card(team: int, card: Dictionary) -> Dictionary:
	if team < 0 or team > 1:
		return {}
	card["id"] = _next_card
	_next_card += 1
	card["team"] = team
	card["t"] = float(game.time_s)
	pending[team].append(card)
	if team == 0:
		game.notify("DECISION: " + str(card.get("title", "Event")), Color(1.0, 0.82, 0.45))
		if game.audio != null:
			game.audio.play("alarm", Vector2.ZERO, -9.0)
	game.bus.emit("event_card", {"team": team, "id": card["id"], "kind": card.get("card_kind", "")})
	return card


func cards_for(team: int) -> Array:
	return pending[team]


func choose_card(card_id: int, option_id: String) -> bool:
	for team in 2:
		for i in pending[team].size():
			var card: Dictionary = pending[team][i]
			if int(card["id"]) != card_id:
				continue
			pending[team].remove_at(i)
			var kind: String = str(card.get("card_kind", "roe_choice"))
			if kind == "roe_choice":
				_apply_roe(int(card["city"]), team, option_id)
			elif kind == "agent_captured" and game.agents != null:
				game.agents.handle_capture_option(team, card, option_id)
			elif kind == "surrender_offer" and game.prisoners != null:
				game.prisoners.handle_surrender_option(team, card, option_id)
			game.bus.emit("event_card_chosen", {"team": team, "card": card_id, "option": option_id})
			return true
	return false


func roe_options() -> Array:
	var out: Array = []
	for id in ["evac", "precision", "blockade", "shell", "banned", "wait"]:
		var d: Dictionary = Roes.ROES[id]
		out.append({"id": id, "label": str(d["name"]), "risk": str(d["risk_civ"]), "crime": bool(d["crime"]), "desc": str(d["desc"])})
	return out


func start_siege(city_id: int, by_team: int) -> bool:
	if city_id < 0 or city_id >= cities.size():
		return false
	var c: Dictionary = cities[city_id]
	if c["siege"] or c["capitulated"]:
		return false
	c["siege"] = true
	c["siege_by"] = by_team
	c["roe"] = ""
	c["cap_t"] = 0.0
	c["hunger_t"] = 0.0
	c["surrender_t"] = 0.0
	add_card(by_team, {
		"card_kind": "roe_choice", "city": city_id,
		"title": "Siege of %s — rules of engagement" % str(c["name"]),
		"text": "Enemy forces surround %s. Decide how to proceed. Civilian risk figures are estimates only." % str(c["name"]),
		"options": roe_options(),
	})
	game.bus.emit("city_siege_tick", {"city": city_id, "team": by_team})
	return true


func _roe_crime(team: int, c: Dictionary, kind: String) -> void:
	war_crimes.append({"team": team, "city": int(c["id"]), "kind": kind, "t": float(game.time_s)})
	for i in pending[1 - team].size():
		pass


func _apply_roe(city_id: int, team: int, roe: String) -> bool:
	if city_id < 0 or city_id >= cities.size() or not Roes.ROES.has(roe):
		return false
	var c: Dictionary = cities[city_id]
	if not c["siege"]:
		return false
	match roe:
		"wait":
			pass
		"evac":
			c["roe"] = "evac"
			c["evac"] = true
			c["surrender_t"] = 110.0
			c["civ_loss"] = minf(0.15, float(c["civ_loss"]) + 0.02)
			c["pop"] = int(float(c["pop"]) * 0.7)
			c["attitude"][str(team)] = clampf(float(c["attitude"][str(team)]) + 0.15, -1.0, 1.0)
		"precision":
			c["roe"] = "precision"
			c["surrender_t"] = 130.0
			c["civ_loss"] = minf(0.2, float(c["civ_loss"]) + 0.01)
		"blockade":
			c["roe"] = "blockade"
			c["cap_t"] = 0.0
			c["hunger_t"] = 0.0
			c["surrender_t"] = 0.0
		"shell":
			c["roe"] = "shell"
			c["surrender_t"] = 30.0
			c["civ_loss"] = clampf(float(c["civ_loss"]) + 0.35, 0.0, 1.0)
			c["pop"] = int(float(c["pop"]) * 0.65)
			c["attitude"][str(team)] = clampf(float(c["attitude"][str(team)]) - 0.4, -1.0, 1.0)
			c["partisan"] = minf(1.5, float(c["partisan"]) + 0.35)
			reputation[team] = float(reputation[team]) - 0.2
			_roe_crime(team, c, "area_bombardment")
			var hcount: int = 0
			for h in c["houses"]:
				if h != null and is_instance_valid(h) and h.alive:
					h.take_damage(h.max_hp * 0.45, game)
					hcount += 1
					if hcount >= 12:
						break
		"banned":
			c["roe"] = "banned"
			c["surrender_t"] = 18.0
			c["civ_loss"] = clampf(float(c["civ_loss"]) + 0.65, 0.0, 1.0)
			c["pop"] = int(float(c["pop"]) * 0.4)
			c["attitude"][str(team)] = clampf(float(c["attitude"][str(team)]) - 0.8, -1.0, 1.0)
			c["partisan"] = minf(1.5, float(c["partisan"]) + 0.6)
			reputation[team] = float(reputation[team]) - 0.6
			condemned[team] = true
			_roe_crime(team, c, "banned_weapons")
			if game.terrain != null:
				var ctr: Vector2 = c["center"]
				game.terrain.deploy_gas(ctr, "chlorine", team)
				game.terrain.deploy_gas(ctr + Vector2(90, 40), "nerve", team)
				game.terrain.deploy_gas(ctr + Vector2(-80, -50), "chlorine", team)
	game.bus.emit("city_roe", {"city": city_id, "team": team, "roe": roe})
	return true


func _capitulate(c: Dictionary, team: int, how: String) -> void:
	if c["capitulated"]:
		return
	c["capitulated"] = true
	c["siege"] = false
	c["owner"] = team
	if how in ["blockade", "precision", "evac"]:
		c["attitude"][str(team)] = clampf(float(c["attitude"][str(team)]) + 0.1, -1.0, 1.0)
	else:
		c["attitude"][str(team)] = clampf(float(c["attitude"][str(team)]) - 0.1, -1.0, 1.0)
	game.bus.emit("city_capitulated", {"city": int(c["id"]), "team": team, "how": how})
	if team == 0:
		game.notify("%s capitulated to you (%s)" % [str(c["name"]), how], Color(0.7, 0.95, 0.7))


# ------------------------------------------------------------ tick
func tick(dt: float) -> void:
	_acc += dt
	if _acc < 0.5:
		return
	var step: float = _acc
	_acc = 0.0
	_slow += step
	for c in cities:
		_tick_city(c, step)
	if _slow >= 1.0:
		_slow = 0.0
		_auto_siege()


func _auto_siege() -> void:
	for c in cities:
		if c["siege"] or c["capitulated"]:
			continue
		var cnt: Array = [0, 0]
		for u in game.units:
			if not u.alive or u.role == "air":
				continue
			var d: float = u.position.distance_to(c["center"])
			if d <= float(c["radius"]) * 1.05:
				cnt[int(u.team)] += 1
			elif d <= float(c["radius"]) * 1.25:
				cnt[int(u.team)] += 0
		if cnt[0] >= 3 and cnt[1] == 0:
			start_siege(int(c["id"]), 0)
		elif cnt[1] >= 3 and cnt[0] == 0:
			start_siege(int(c["id"]), 1)


func _tick_city(c: Dictionary, dt: float) -> void:
	var team: int = int(c["siege_by"])
	# water / occupation attitude
	if int(c["owner"]) >= 0:
		var ow: int = int(c["owner"])
		if game.infra != null and not game.infra.water_ok(ow, c["center"]):
			c["attitude"][str(ow)] = clampf(float(c["attitude"][str(ow)]) - 0.02 * dt, -1.0, 1.0)
		elif not condemned[ow]:
			c["attitude"][str(ow)] = clampf(float(c["attitude"][str(ow)]) + 0.002 * dt, -1.0, 1.0)
	if not c["siege"]:
		if not c["capitulated"]:
			c["supplies"] = minf(1.0, float(c["supplies"]) + 0.01 * dt)
		# partisans when occupied and hostile
		if int(c["owner"]) >= 0:
			var ow2: int = int(c["owner"])
			if float(c["attitude"][str(ow2)]) < -0.4:
				c["partisan"] = minf(1.5, float(c["partisan"]) + 0.05 * dt)
				if float(c["partisan"]) >= 1.0 and float(game.time_s) - float(c["last_raid"]) >= 20.0:
					_partisan_raid(c, ow2)
			else:
				c["partisan"] = maxf(0.0, float(c["partisan"]) - 0.02 * dt)
		_civ_intel(c, dt)
		return
	# besieged
	var roe: String = str(c["roe"])
	if roe == "blockade":
		c["supplies"] = maxf(0.0, float(c["supplies"]) - 0.015 * dt)
		c["attitude"][str(team)] = clampf(float(c["attitude"][str(team)]) - 0.002 * dt, -1.0, 1.0)
		if float(c["supplies"]) < 0.25:
			c["hunger_t"] = float(c["hunger_t"]) + dt
			if float(c["hunger_t"]) > 60.0:
				c["civ_loss"] = clampf(float(c["civ_loss"]) + 0.0008 * dt, 0.0, 1.0)
		if float(c["supplies"]) < 0.1:
			c["cap_t"] = float(c["cap_t"]) + dt
			if float(c["cap_t"]) >= 35.0:
				_capitulate(c, team, "blockade")
	elif roe in ["evac", "precision", "shell", "banned"]:
		c["surrender_t"] = float(c["surrender_t"]) - dt
		if roe in ["shell", "banned"]:
			c["attitude"][str(team)] = clampf(float(c["attitude"][str(team)]) - 0.01 * dt, -1.0, 1.0)
			c["partisan"] = minf(1.5, float(c["partisan"]) + 0.01 * dt)
		if float(c["surrender_t"]) <= 0.0:
			_capitulate(c, team, roe)


func _partisan_raid(c: Dictionary, owner: int) -> void:
	c["last_raid"] = float(game.time_s)
	c["partisan"] = 0.3
	var pool: Dictionary = game.pools[owner]
	pool["fuel"] = maxf(0.0, float(pool.get("fuel", 0.0)) - 15.0)
	pool["ammo"] = maxf(0.0, float(pool.get("ammo", 0.0)) - 15.0)
	game.bus.emit("partisan_raid", {"city": int(c["id"]), "team": owner})
	if owner == 0:
		game.notify("Partisans raid supply in %s (-15 fuel, -15 ammo)" % str(c["name"]), Color(1.0, 0.6, 0.4))


func _civ_intel(c: Dictionary, dt: float) -> void:
	if float(c["attitude"]["0"]) <= 0.2:
		return
	if float(game.time_s) - float(c["last_intel"]) < 5.0:
		return
	if game.intel == null:
		return
	var found: bool = false
	for u in game.units:
		if not u.alive or u.team != 1:
			continue
		if u.position.distance_to(c["center"]) <= 1200.0:
			var jit: Vector2 = Vector2(_rng.randf_range(-90.0, 90.0), _rng.randf_range(-90.0, 90.0))
			game.intel.add_contact(0, "civ_report", u.position + jit, 0.55, "civilians", "unknown")
			found = true
	if found:
		c["last_intel"] = float(game.time_s)
		game.bus.emit("civ_intel", {"city": int(c["id"])})


# ------------------------------------------------------------ views
func register_house_collapse(b) -> void:
	for c in cities:
		if b.position.distance_to(c["center"]) <= float(c["radius"]) + 180.0:
			c["civ_loss"] = clampf(float(c["civ_loss"]) + 0.04, 0.0, 1.0)
			c["fear"] = minf(1.5, float(c["fear"]) + 0.08)
			c["pop"] = maxi(0, int(float(c["pop"]) * 0.94))
			game.bus.emit("civilian_casualties", {"city": int(c["id"]), "kind": "house_collapse"})
			return


func state_for_team(team: int) -> Array:
	var out: Array = []
	for c in cities:
		out.append({
			"id": int(c["id"]), "name": str(c["name"]), "attitude": snappedf(float(c["attitude"][str(team)]), 0.01),
			"supplies": snappedf(float(c["supplies"]), 0.01), "siege": bool(c["siege"]), "owner": int(c["owner"]),
			"roe": str(c["roe"]), "partisan": snappedf(float(c["partisan"]), 0.01),
			"civ_loss": snappedf(float(c["civ_loss"]), 0.01), "pop": int(c["pop"]),
			"capitulated": bool(c["capitulated"]),
		})
	return out


func stats() -> Dictionary:
	var siege_n: int = 0
	var losses: float = 0.0
	for c in cities:
		if c["siege"]:
			siege_n += 1
		losses = maxf(losses, float(c["civ_loss"]))
	return {"cities": cities.size(), "sieges": siege_n, "cards0": pending[0].size(), "civ_loss": snappedf(losses, 0.01), "reputation0": snappedf(float(reputation[0]), 0.01), "condemned0": bool(condemned[0])}
