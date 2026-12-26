extends RefCounted
## infra.gd — Wave 5 module "infra": power network, comms towers, water supply.
## Teams that never built infrastructure stay on legacy direct power (no effects).

const Data = preload("res://scripts/data.gd")

var game = null
var power_ever: Array = [false, false]
var blackout: Array = [0.0, 0.0]
var prod_factor: Array = [1.0, 1.0]
var radio_factor: Array = [1.0, 1.0]
var gen: Array = [0.0, 0.0]
var load: Array = [0.0, 0.0]
var _t: float = 0.0
var _prev_blackout: Array = [0.0, 0.0]


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	power_ever = [false, false]
	blackout = [0.0, 0.0]
	prod_factor = [1.0, 1.0]
	radio_factor = [1.0, 1.0]
	gen = [0.0, 0.0]
	load = [0.0, 0.0]
	_t = 0.0
	_prev_blackout = [0.0, 0.0]


func tick(dt: float) -> void:
	_t += dt
	if _t < 0.5:
		return
	_t = 0.0
	recalc()


func recalc() -> void:
	for team in 2:
		var gsum: float = 0.0
		var plants: int = 0
		var infra_n: int = 0
		var bld_n: int = 0
		for b in game.world.buildings:
			if not b.alive or int(b.team) != team:
				continue
			bld_n += 1
			match str(b.kind):
				"power_plant":
					plants += 1
					infra_n += 1
					gsum += 12.0
				"substation", "comms_tower", "water_works":
					infra_n += 1
		var u_n: int = 0
		for u in game.units:
			if u.alive and int(u.team) == team:
				u_n += 1
		if plants > 0 or infra_n > 0:
			power_ever[team] = true
		var lsum: float = 0.5 * float(bld_n) + 0.35 * float(u_n)
		if not bool(power_ever[team]):
			gsum = 99999.0
		else:
			gsum += 6.0   # HQ backup generator
		gen[team] = gsum
		load[team] = lsum
		var bo: float = 0.0 if lsum <= 0.0 else clampf(1.0 - gsum / lsum, 0.0, 1.0)
		blackout[team] = bo
		prod_factor[team] = 0.7 if bo > 0.5 else 1.0
		radio_factor[team] = 0.5 if bo > 0.5 else 1.0
		if _prev_blackout[team] <= 0.5 and bo > 0.5:
			game.bus.emit("blackout_started", {"team": team})
			if team == 0:
				game.notify("BLACKOUT — power grid overloaded: radio range -50%, production -30%", Color(1.0, 0.55, 0.35))
		elif _prev_blackout[team] > 0.5 and bo <= 0.5:
			game.bus.emit("blackout_ended", {"team": team})
		_prev_blackout[team] = bo


func range_mult(team: int) -> float:
	if team < 0 or team > 1:
		return 1.0
	return float(radio_factor[team])


func prod_mult(team: int) -> float:
	if team < 0 or team > 1:
		return 1.0
	return float(prod_factor[team])


func water_ok(team: int, pos: Vector2) -> bool:
	for b in game.world.buildings:
		if b.alive and int(b.team) == team and b.kind == "water_works" and b.position.distance_to(pos) <= 1500.0:
			return true
	return false


func comms_towers(team: int) -> Array:
	var out: Array = []
	for b in game.world.buildings:
		if b.alive and int(b.team) == team and b.kind == "comms_tower":
			out.append(b)
	return out


func stats() -> Dictionary:
	return {"blackout0": snappedf(float(blackout[0]), 0.01), "blackout1": snappedf(float(blackout[1]), 0.01), "prod0": snappedf(float(prod_factor[0]), 0.01), "radio0": snappedf(float(radio_factor[0]), 0.01), "towers0": comms_towers(0).size()}
