extends RefCounted
## agents.gd — Wave 5 module "agents": spies, saboteurs, propaganda, tech theft, counter-intel,
## detection/capture event cards, agency menu data model.

const Data = preload("res://scripts/data.gd")
const Ag = preload("res://scripts/content/agency.gd")

const CALLSIGNS := ["Kiebitz", "Reiher", "Fuchs", "Elster", "Dachs", "Iltis", "Weihe", "Marder"]

var game = null
var agents_list: Array = []
var missions: Array = []
var security_bonus: Array = [0.0, 0.0]
var _bonus_until: Array = [0.0, 0.0]
var _next_agent: int = 1
var _next_mission: int = 1
var _t: float = 0.0
var _rng := RandomNumberGenerator.new()


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	agents_list.clear()
	missions.clear()
	security_bonus = [0.0, 0.0]
	_bonus_until = [0.0, 0.0]
	_next_agent = 1
	_next_mission = 1
	_t = 0.0
	_rng.seed = 99117


func _hq_pos(team: int) -> Vector2:
	var hq = game.hq_of(team)
	return hq.position if hq != null else Vector2(Data.map_px().x * 0.5, Data.map_px().y * 0.5)


func agents_of(team: int) -> Array:
	var out: Array = []
	for a in agents_list:
		if int(a["team"]) == team:
			out.append(a)
	return out


func active_missions(team: int) -> Array:
	var out: Array = []
	for m in missions:
		if int(m["team"]) == team and not bool(m["done"]):
			out.append(m)
	return out


func recruit(team: int, cover: String = "civil", pos: Vector2 = Vector2.ZERO) -> Dictionary:
	if team < 0 or team > 1 or game.tech == null or not game.tech.has(team, "agents"):
		return {}
	if agents_of(team).size() >= Ag.AGENT_LIMIT:
		return {}
	if not Data.pool_ok(game.pools[team], {"cash": Ag.AGENT_COST}):
		return {}
	Data.pool_pay(game.pools[team], {"cash": Ag.AGENT_COST})
	if not cover in Ag.COVERS:
		cover = "civil"
	if pos == Vector2.ZERO:
		pos = _hq_pos(team) + Vector2(_rng.randf_range(-160.0, 160.0), _rng.randf_range(-160.0, 160.0))
	var idx: int = _next_agent
	_next_agent += 1
	var ag: Dictionary = {
		"id": "ag%d" % idx, "team": team, "name": "%s %s" % [("Agent" if team == 0 else "Operative"), CALLSIGNS[(idx - 1) % CALLSIGNS.size()]],
		"cover": cover, "pos": pos, "state": "idle", "xp": 0, "missions_done": 0,
		"detected": {"0": 0.0, "1": 0.0}, "captured_by": -1,
	}
	agents_list.append(ag)
	game.bus.emit("agent_recruited", {"team": team, "id": ag["id"]})
	return ag


func start_mission(team: int, kind: String, agent, opts: Dictionary = {}) -> Dictionary:
	if not (agent is Dictionary):
		return {}
	if str(agent.get("state", "")) != "idle" or int(agent.get("team", -1)) != team:
		return {}
	if not Ag.MISSION_DURATION.has(kind):
		return {}
	var pos: Vector2 = opts.get("pos", Vector2.ZERO)
	var target = opts.get("target", null)
	var city: int = int(opts.get("city", -1))
	match kind:
		"spy":
			if pos == Vector2.ZERO:
				pos = _hq_pos(1 - team) + Vector2(_rng.randf_range(-120.0, 120.0), _rng.randf_range(-120.0, 120.0))
		"sabotage":
			if target == null or not is_instance_valid(target):
				return {}
			if target.get("alive") != true:
				return {}
			pos = target.position
		"propaganda":
			if game.civilians == null or city < 0 or city >= game.civilians.cities.size():
				return {}
			pos = game.civilians.cities[city]["center"]
		"steal_tech":
			pos = opts.get("pos", _hq_pos(1 - team))
		"counter_intel":
			pos = agent["pos"]
	var dur: float = float(Ag.MISSION_DURATION[kind])
	var risk: float = 0.2
	if kind == "sabotage":
		risk = 1.0 - sabotage_chance(team, agent, target)
	elif kind != "counter_intel":
		risk = 0.3
	var m: Dictionary = {
		"id": "m%d" % _next_mission, "kind": kind, "team": team, "agent": agent, "target": target,
		"city": city, "pos": pos, "progress": 0.0, "duration": dur, "risk": risk, "done": false,
		"forced": bool(opts.get("force", false)), "intel_t": 0.0, "result": "",
	}
	_next_mission += 1
	agent["state"] = "mission"
	agent["pos"] = pos
	missions.append(m)
	game.bus.emit("agent_mission_started", {"team": team, "id": m["id"], "kind": kind})
	return m


# ------------------------------------------------------------ chances
func security(team: int) -> float:
	if team < 0 or team > 1:
		return 0.0
	var s: float = Ag.SECURITY_BASE + float(security_bonus[team])
	if game.tech != null and game.tech.has(team, "counter_intel"):
		s += Ag.SECURITY_PER_TECH
	return s


func sabotage_chance(team: int, agent: Dictionary, _target) -> float:
	var xp: float = float(agent.get("xp", 0))
	var sec: float = security(1 - team)
	var c: float = Ag.SABOTAGE_BASE_CHANCE + 0.06 * xp - sec * 0.5
	if game.tech != null and game.tech.has(team, "double_agents"):
		c += 0.10
	return clampf(c, 0.10, 0.95)


func detection_chance(agent: Dictionary, observer_team: int) -> float:
	if int(agent["team"]) == observer_team:
		return 0.0
	var near: int = 0
	for u in game.units:
		if u.alive and int(u.team) == observer_team and u.role != "air":
			if u.position.distance_to(agent["pos"]) <= 280.0:
				near += 1
				if near >= 4:
					break
	var c: float = 0.05 + 0.04 * float(near) + 0.30 * security(observer_team) - 0.04 * float(agent.get("xp", 0))
	match str(agent.get("cover", "civil")):
		"worker":
			c -= 0.02
		"refugee":
			c -= 0.01
	return clampf(c, 0.01, 0.95)


# ------------------------------------------------------------ tick
func tick(dt: float) -> void:
	for t in 2:
		if float(security_bonus[t]) > 0.0 and float(game.time_s) >= float(_bonus_until[t]):
			security_bonus[t] = 0.0
	_t += dt
	if _t < 0.5:
		return
	var step: float = _t
	_t = 0.0
	for m in missions.duplicate():
		if bool(m["done"]):
			continue
		var team: int = int(m["team"])
		m["progress"] = float(m["progress"]) + step
		if str(m["kind"]) == "spy":
			m["intel_t"] = float(m["intel_t"]) + step
			if float(m["intel_t"]) >= 5.0:
				m["intel_t"] = 0.0
				_spy_intel(m)
		if float(m["progress"]) >= float(m["duration"]):
			_complete(m)
	_detect_tick(step)


func _spy_intel(m: Dictionary) -> void:
	if game.intel == null:
		return
	var team: int = int(m["team"])
	var pos: Vector2 = m["pos"]
	for u in game.units:
		if not u.alive or int(u.team) == team:
			continue
		if u.position.distance_to(pos) <= 650.0:
			var jit: Vector2 = Vector2(_rng.randf_range(-50.0, 50.0), _rng.randf_range(-50.0, 50.0))
			game.intel.add_contact(team, "spy_report", u.position + jit, 0.75, "agent", "squad")
	game.intel.add_contact(team, "tech_report", _hq_pos(1 - team) + Vector2(40, 30), 0.70, "agent", "platoon")


func _complete(m: Dictionary) -> void:
	m["done"] = true
	var team: int = int(m["team"])
	var agent: Dictionary = m["agent"]
	if not agent is Dictionary:
		return
	agent["missions_done"] = int(agent.get("missions_done", 0)) + 1
	if int(agent["xp"]) < 3:
		agent["xp"] = int(agent["xp"]) + 1
	match str(m["kind"]):
		"spy":
			_spy_intel(m)
			m["result"] = "ok"
		"sabotage":
			var t = m.get("target", null)
			if bool(m.get("forced", false)):
				_sabotage_apply(m, team, t)
				m["result"] = "ok"
			elif _rng.randf() < sabotage_chance(team, agent, t):
				_sabotage_apply(m, team, t)
				m["result"] = "ok"
			else:
				m["result"] = "failed"
				game.bus.emit("sabotage_failed", {"team": team, "id": m["id"]})
		"propaganda":
			if game.civilians != null and int(m["city"]) >= 0:
				var c: Dictionary = game.civilians.cities[int(m["city"])]
				c["attitude"][str(team)] = clampf(float(c["attitude"][str(team)]) + 0.2, -1.0, 1.0)
				c["attitude"][str(1 - team)] = clampf(float(c["attitude"][str(1 - team)]) - 0.1, -1.0, 1.0)
			m["result"] = "ok"
		"steal_tech":
			game.pools[team]["research"] = minf(Data.CAP, float(game.pools[team].get("research", 0.0)) + 40.0)
			if game.intel != null:
				game.intel.add_contact(team, "tech_report", _hq_pos(1 - team) + Vector2(60, -30), 0.72, "agent", "platoon")
			m["result"] = "ok"
		"counter_intel":
			security_bonus[team] = minf(0.75, float(security_bonus[team]) + 0.25)
			_bonus_until[team] = float(game.time_s) + 60.0
			m["result"] = "ok"
	agent["state"] = "idle"
	agent["pos"] = _hq_pos(team) + Vector2(_rng.randf_range(-120.0, 120.0), _rng.randf_range(-120.0, 120.0))
	game.bus.emit("agent_mission_done", {"team": team, "id": m["id"], "kind": m["kind"], "result": m["result"]})


func _sabotage_apply(m: Dictionary, team: int, t) -> void:
	if t == null or not is_instance_valid(t) or t.get("alive") != true:
		return
	var enemy_team: int = 1 - team
	if t.get("cx") != null:
		# building target
		var bk: String = str(t.kind)
		match bk:
			"depot", "factory", "refinery", "oil":
				t.take_damage(t.max_hp * 0.7, game)
				game.pools[enemy_team]["ammo"] = maxf(0.0, float(game.pools[enemy_team].get("ammo", 0.0)) - 120.0)
				game.pools[enemy_team]["fuel"] = maxf(0.0, float(game.pools[enemy_team].get("fuel", 0.0)) - 60.0)
				game.bus.emit("sabotage_explosion", {"team": enemy_team, "pos": t.position, "kind": bk})
			"airfield":
				t.take_damage(t.max_hp * 0.3, game)
				t.set_meta("grounded_until", float(game.time_s) + 45.0)
			"power_plant", "substation", "comms_tower", "water_works":
				t.take_damage(t.max_hp * 0.75, game)
			_:
				t.take_damage(t.max_hp * 0.5, game)
		game.bus.emit("sabotage_done", {"team": team, "kind": bk, "pos": t.position})
	else:
		# unit target
		var uk: String = str(t.kind)
		if uk == "jammer":
			t.set_meta("sabotaged_until", float(game.time_s) + 30.0)
			game.bus.emit("sabotage_done", {"team": team, "kind": "jammer", "pos": t.position})
		else:
			t.take_damage(120.0, 60.0, t.position, "direct", game)
			if uk in ["tank", "howitzer", "mlrs", "ifv"]:
				t.immobilized_t = maxf(float(t.immobilized_t), 20.0)
			game.bus.emit("sabotage_done", {"team": team, "kind": uk, "pos": t.position})


func _detect_tick(step: float) -> void:
	for a in agents_list.duplicate():
		if str(a["state"]) in ["captured", "dead"]:
			continue
		for observer in 2:
			if observer == int(a["team"]):
				continue
			var ch: float = detection_chance(a, observer)
			a["detected"][str(observer)] = clampf(float(a["detected"][str(observer)]) + ch * step, 0.0, 2.0)
			if float(a["detected"][str(observer)]) >= 1.0:
				game.intel.add_contact(observer, "agent", a["pos"], 0.65, "sigint", "unknown")
				var close: bool = false
				for u in game.units:
					if u.alive and int(u.team) == observer and u.role != "air" and u.position.distance_to(a["pos"]) <= 150.0:
						close = true
						break
				if close:
					capture_agent(observer, a)
					break
				a["detected"][str(observer)] = 0.85


func capture_agent(capturing_team: int, agent: Dictionary) -> bool:
	if agent == null or not (agent is Dictionary) or str(agent["state"]) in ["captured", "dead"]:
		return false
	if int(agent["team"]) == capturing_team:
		return false
	agent["state"] = "captured"
	agent["captured_by"] = capturing_team
	game.bus.emit("agent_captured", {"team": capturing_team, "id": agent["id"]})
	if game.civilians != null:
		game.civilians.add_card(capturing_team, {
			"card_kind": "agent_captured", "agent": str(agent["id"]),
			"title": "Enemy agent captured (%s)" % str(agent["name"]),
			"text": "Your patrol caught an enemy operative. Decide what to do. Interrogation yields intelligence; exchange or release may buy goodwill.",
			"options": [
				{"id": "interrogate", "label": "Interrogate", "risk": "none", "crime": false, "desc": "Extract intel reports. Agent is spent."},
				{"id": "exchange", "label": "Exchange", "risk": "low", "crime": false, "desc": "Trade back for cash (+40) and a favour."},
				{"id": "release", "label": "Release", "risk": "low", "crime": false, "desc": "Free the agent; small reputation gain."},
			],
		})
	return true


func handle_capture_option(team: int, card: Dictionary, opt: String) -> void:
	var aid: String = str(card.get("agent", ""))
	var agent: Dictionary = {}
	for a in agents_list:
		if str(a["id"]) == aid:
			agent = a
			break
	if agent.is_empty():
		return
	match opt:
		"interrogate":
			if game.intel != null:
				game.intel.add_contact(team, "agent_report", _hq_pos(1 - team) + Vector2(-50, 40), 0.75, "interrogation", "platoon")
			agent["state"] = "dead"
		"exchange":
			game.pools[team]["cash"] = minf(Data.CAP, float(game.pools[team].get("cash", 0.0)) + 40.0)
			agent["state"] = "idle"
			agent["captured_by"] = -1
			agent["pos"] = _hq_pos(int(agent["team"]))
		"release":
			agent["state"] = "idle"
			agent["captured_by"] = -1
			agent["pos"] = _hq_pos(int(agent["team"]))
			if game.civilians != null:
				game.civilians.reputation[team] = float(game.civilians.reputation[team]) + 0.03
	game.bus.emit("agent_handled", {"team": team, "option": opt, "id": aid})


# ------------------------------------------------------------ views
func agency_view_state(team: int) -> Dictionary:
	var own: Array = []
	for a in agents_of(team):
		own.append({"id": a["id"], "name": a["name"], "cover": a["cover"], "state": a["state"], "xp": int(a["xp"]), "missions_done": int(a["missions_done"])})
	var ms: Array = []
	for m in active_missions(team):
		var tl: String = "target"
		match str(m["kind"]):
			"spy":
				tl = "enemy rear area"
			"propaganda":
				tl = "city #%d" % int(m["city"])
			"sabotage":
				var t = m.get("target", null)
				tl = ("enemy " + ("building" if t != null and is_instance_valid(t) and t.get("cx") != null else "unit"))
			"steal_tech":
				tl = "enemy research"
			"counter_intel":
				tl = "own network"
		ms.append({"id": m["id"], "kind": m["kind"], "progress": snappedf(float(m["progress"]) / maxf(float(m["duration"]), 0.01), 0.01), "risk": snappedf(float(m["risk"]), 0.01), "target_label": tl})
	var cap_n: int = 0
	for a in agents_of(team):
		if str(a["state"]) == "captured":
			cap_n += 1
	return {
		"team": team, "tech_unlocked": bool(game.tech != null and game.tech.has(team, "agents")),
		"cash": int(game.pools[team].get("cash", 0.0)), "budget": 0.15, "security": snappedf(security(team), 0.01),
		"agents": own, "missions": ms, "captured": cap_n, "agent_cost": int(Ag.AGENT_COST), "limit": Ag.AGENT_LIMIT,
	}


func stats() -> Dictionary:
	return {"agents0": agents_of(0).size(), "agents1": agents_of(1).size(), "missions": missions.size(), "captured": agents_list.filter(func(a): return str(a["state"]) == "captured").size()}
