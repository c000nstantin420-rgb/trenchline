extends RefCounted
## logistics.gd — Wave 4 module "logistics": automatic truck route assignment to meet demand.

var game = null
var _t: float = 0.0
var _ask_t: float = 0.0
var auto_routes: int = 0
var last_route: Dictionary = {}


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	_t = 0.0
	_ask_t = 0.0
	auto_routes = 0
	last_route.clear()


func tick(dt: float) -> void:
	_t += dt
	_ask_t = maxf(0.0, _ask_t - dt)
	if _t < 2.0:
		return
	_t = 0.0
	for team in 2:
		var pol: String = game.automation.policy(team, "auto_logistics") if game.automation != null else "off"
		if pol == "off":
			continue
		if pol == "ask":
			if _ask_t <= 0.0:
				var dem0 = _find_demand(team)
				if dem0 != null:
					_ask_t = 8.0
					game.automation.maybe(team, "auto_logistics", {"demand": dem0["kind"]})
			continue
		_auto_assign(team)


func _auto_assign(team: int) -> void:
	var dem = _find_demand(team)
	if dem == null:
		return
	var depot = _pick_depot(team, dem["pos"])
	if depot == null:
		return
	for u in game.units:
		if u.alive and u.team == team and u.kind == "truck" and u.route_target == null:
			u.route_target = depot
			u._truck_dest = Vector2(-1, -1)
			u.order_stop()
			auto_routes += 1
			last_route = {"team": team, "truck": u, "target": depot, "demand": dem["kind"]}
			game.bus.emit("auto_route", {"team": team, "truck": u, "target": depot})
			return


func _find_demand(team: int):
	for u in game.units:
		if not u.alive or u.team != team or u.kind == "truck":
			continue
		if u.max_ammo > 1.0 and u.ammo < u.max_ammo * 0.55:
			return {"kind": "ammo", "pos": u.position, "unit": u}
		if u.max_fuel > 1.0 and u.fuel < u.max_fuel * 0.45:
			return {"kind": "fuel", "pos": u.position, "unit": u}
		if u.role == "inf":
			for sd in u.soldiers:
				if sd.alive and sd.satiety < 0.45:
					return {"kind": "food", "pos": u.position, "unit": u}
	return null


func _pick_depot(team: int, near: Vector2):
	var best = null
	var best_d: float = 1800.0
	for b in game.world.buildings:
		if not b.alive or b.team != team or b.kind != "depot":
			continue
		if b.cap_fuel + b.cap_ammo <= 0.0:
			continue
		var d: float = b.position.distance_to(near)
		if d < best_d:
			best_d = d
			best = b
	return best
