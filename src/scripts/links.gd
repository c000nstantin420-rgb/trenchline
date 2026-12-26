extends RefCounted
## links.gd — Wave 3 module "links": spot_for auto fire, drone routes, counter-battery, auto-links.

const Data = preload("res://scripts/data.gd")

var game = null
var links: Array = []
var auto_fires: int = 0
var _next_id: int = 1
var _tick_t: float = 0.0
var _auto_t: float = 0.0
var _cb_cd: Array = [0.0, 0.0]


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	links.clear()
	auto_fires = 0
	_next_id = 1
	_tick_t = 0.0
	_auto_t = 0.0
	_cb_cd = [0.0, 0.0]


func create_link(kind: String, a, b, opts: Dictionary = {}) -> Dictionary:
	var l: Dictionary = {
		"id": _next_id, "kind": kind, "a": a, "b": b,
		"range": float(opts.get("range", 1600.0)),
		"fiber": bool(opts.get("fiber", false)),
		"policy": str(opts.get("policy", "")),
		"route": opts.get("route", []).duplicate() if opts.has("route") else [],
		"wp": 0,
		"threshold": float(opts.get("threshold", 0.6)),
		"cooldown": float(opts.get("cooldown", 5.0)),
		"last_fire": -999.0,
	}
	_next_id += 1
	links.append(l)
	game.bus.emit("link_created", {"id": l["id"], "kind": kind})
	return l


func remove_link(id: int) -> bool:
	for i in links.size():
		if int(links[i]["id"]) == id:
			var a = links[i].get("a", null)
			if a != null and is_instance_valid(a):
				a.set_meta("link_fire", -1)
			links.remove_at(i)
			return true
	return false


func links_for(unit_or_team) -> Array:
	var out: Array = []
	if unit_or_team is int:
		for l in links:
			if _alive(l.get("a", null)) and int(l["a"].team) == int(unit_or_team):
				out.append(l)
			elif _alive(l.get("b", null)) and int(l["b"].team) == int(unit_or_team):
				out.append(l)
	else:
		for l in links:
			if l.get("a", null) == unit_or_team or l.get("b", null) == unit_or_team:
				out.append(l)
	return out


func _alive(o) -> bool:
	return o != null and is_instance_valid(o) and o.alive


func _eff_policy(team: int, l: Dictionary, rule_id: String) -> String:
	var p: String = str(l.get("policy", ""))
	if p != "":
		return p
	if game.automation != null:
		return game.automation.policy(team, rule_id)
	return "off"


func tick(dt: float) -> void:
	_cb_cd[0] = maxf(0.0, float(_cb_cd[0]) - dt)
	_cb_cd[1] = maxf(0.0, float(_cb_cd[1]) - dt)
	_tick_t += dt
	if _tick_t < 0.3:
		return
	_tick_t = 0.0
	for l in links.duplicate():
		match str(l["kind"]):
			"spot_for":
				_tick_spot(l)
			"route":
				_tick_route(l)
	_auto_t += 0.3
	if _auto_t >= 5.0:
		_auto_t = 0.0
		_auto_links()


func _tick_spot(l: Dictionary) -> void:
	var spotter = l.get("a", null)
	var arty = l.get("b", null)
	if not _alive(spotter) or not _alive(arty):
		return
	if not arty.has_arty_weapon():
		return
	var team: int = int(arty.team)
	var fiber: bool = bool(l.get("fiber", false))
	if not fiber and spotter.role == "air" and game.tech != null and game.tech.has(team, "fiber_drone"):
		fiber = true
	var ok: bool = game.comms.link_ok(team, spotter.position, arty.position, fiber)
	if not ok:
		if _is_link_firing(arty, int(l["id"])):
			arty.order_stop()
			arty.set_meta("link_fire", -1)
		return
	if spotter.position.distance_to(arty.position) > float(l["range"]):
		return
	var wpn: Dictionary = arty._arty_weapon()
	var rng: float = float(wpn.get("range", 0.0))
	var minr: float = float(wpn.get("min_range", 0.0))
	if rng <= 0.0:
		return
	var best = null
	var best_d: float = 1e18
	for c in game.intel.contacts(team):
		if int(c.get("team", team)) == team:
			continue
		if str(c.get("kind", "")) == "jammer":
			continue
		if float(c.get("conf", 0.0)) < float(l.get("threshold", 0.6)):
			continue
		var d: float = arty.position.distance_to(c["pos"])
		if d > rng * 0.95 or d < minr * 1.1:
			continue
		if d < best_d:
			best_d = d
			best = c
	if best == null:
		return
	var pos: Vector2 = best["pos"]
	var pol: String = _eff_policy(team, l, "auto_spot_fire")
	if pol == "off":
		return
	var now: float = float(game.time_s)
	if pol == "ask":
		if now - float(l["last_fire"]) >= 5.0:
			l["last_fire"] = now
			game.automation.maybe(team, "auto_spot_fire", {"link": l["id"], "pos": pos})
		return
	if now - float(l["last_fire"]) < float(l["cooldown"]):
		return
	if _is_link_firing(arty, int(l["id"])) and (arty.order.get("pos", Vector2.ZERO) as Vector2).distance_to(pos) < 45.0:
		return
	l["last_fire"] = now
	arty.set_meta("link_fire", int(l["id"]))
	arty.order_attack_ground(pos)
	auto_fires += 1
	game.bus.emit("auto_fire", {"team": team, "link": int(l["id"]), "pos": pos, "kind": "spot_for"})


func _is_link_firing(arty, link_id: int) -> bool:
	return str(arty.order.get("type", "")) == "attack_ground" and int(arty.get_meta("link_fire", -1)) == link_id


func _tick_route(l: Dictionary) -> void:
	var u = l.get("a", null)
	if not _alive(u):
		return
	var route: Array = l.get("route", [])
	if route.is_empty():
		return
	var ot: String = str(u.order.get("type", "idle"))
	if ot != "idle" and ot != "hold":
		return
	var idx: int = int(l.get("wp", 0)) % route.size()
	var wp: Vector2 = route[idx]
	if u.position.distance_to(wp) < 70.0:
		idx = (idx + 1) % route.size()
		l["wp"] = idx
		wp = route[idx]
	u.order_move(wp)
	u.set_meta("link_route", int(l["id"]))


func set_route(l: Dictionary, route: Array) -> void:
	l["route"] = route.duplicate()
	l["wp"] = 0


func make_auto_route(team: int, u) -> Array:
	var zs: Array = []
	for z in game.world.zones:
		zs.append({"d": u.position.distance_to(z["center"]), "c": z["center"]})
	zs.sort_custom(func(a, b): return float(a["d"]) < float(b["d"]))
	var out: Array = []
	for i in mini(3, zs.size()):
		var c: Vector2 = zs[i]["c"]
		out.append(game.world.nearest_free_point(c + Vector2((i - 1) * 120.0, 40.0)))
	return out


func _auto_links() -> void:
	if game.automation == null:
		return
	for team in 2:
		if game.automation.policy(team, "auto_links") == "auto":
			for u in game.units:
				if not u.alive or u.team != team or u.role != "air" or u.kind != "recon":
					continue
				var has_spot: bool = false
				for l in links:
					if str(l["kind"]) == "spot_for" and l.get("a", null) == u:
						has_spot = true
						break
				if has_spot:
					continue
				var best_arty = null
				var best_d: float = 1650.0
				for a in game.units:
					if not a.alive or a.team != team or not a.has_arty_weapon():
						continue
					var d: float = a.position.distance_to(u.position)
					if d < best_d and game.comms.link_ok(team, u.position, a.position, false):
						best_d = d
						best_arty = a
				if best_arty != null:
					create_link("spot_for", u, best_arty, {"range": 1600.0})
		if game.automation.policy(team, "auto_drone_route") == "auto":
			for u in game.units:
				if not u.alive or u.team != team or u.kind != "recon":
					continue
				var has_route: bool = false
				for l in links:
					if str(l["kind"]) == "route" and l.get("a", null) == u:
						has_route = true
						break
				if has_route:
					continue
				var rt: Array = make_auto_route(team, u)
				if rt.size() >= 2:
					create_link("route", u, null, {"route": rt})


func on_arty_impact(target_team: int, impact_pos: Vector2, src_pos: Vector2) -> void:
	game.bus.emit("arty_impact", {"team": target_team, "pos": impact_pos, "src_pos": src_pos})
	if src_pos == Vector2.ZERO or game.automation == null:
		return
	var pol: String = game.automation.policy(target_team, "auto_counter_battery")
	if pol == "off":
		return
	if pol == "ask":
		game.automation.maybe(target_team, "auto_counter_battery", {"src_pos": src_pos, "impact": impact_pos})
		return
	if float(_cb_cd[target_team]) > 0.0:
		return
	for u in game.units:
		if not u.alive or u.team != target_team or not u.has_arty_weapon():
			continue
		var wpn: Dictionary = u._arty_weapon()
		if u.position.distance_to(src_pos) > float(wpn.get("range", 0.0)) * 0.95:
			continue
		if _is_link_firing(u, int(u.get_meta("link_fire", -1))):
			continue
		u.set_meta("link_fire", 0)
		u.order_attack_ground(src_pos)
		_cb_cd[target_team] = 8.0
		auto_fires += 1
		game.bus.emit("auto_fire", {"team": target_team, "link": 0, "pos": src_pos, "kind": "counter_battery"})
		return


func stats() -> Dictionary:
	return {"links": links.size(), "auto_fires": auto_fires}
