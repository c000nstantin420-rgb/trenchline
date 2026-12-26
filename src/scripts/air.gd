extends RefCounted
## air.gd — Wave 6 module "air": airfield launches, air missions (STRIKE/RECON/CAP/TRANSPORT/EVAC),
## medevac, transport drops, CAP interception, crash cargo handling.

const Data = preload("res://scripts/data.gd")
const AirC = preload("res://scripts/content/units2.gd")

var game = null
var ops: Array = []
var history: Array = []
var last_error: String = ""
var strikes_warned: int = 0
var landed_refueled: int = 0
var evac_saved: int = 0
var transports_done: int = 0
var shot_down: int = 0
var _next_id: int = 1
var _rng := RandomNumberGenerator.new()


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	ops.clear()
	history.clear()
	last_error = ""
	strikes_warned = 0
	landed_refueled = 0
	evac_saved = 0
	transports_done = 0
	shot_down = 0
	_next_id = 1
	_rng.seed = 60606


func airfield_of(team: int):
	for b in game.world.buildings:
		if b.alive and int(b.team) == team and b.kind == "airfield":
			return b
	return null


func crew_present(team: int, af) -> bool:
	if af == null or not is_instance_valid(af):
		return false
	for u in game.units:
		if u.alive and int(u.team) == team and u.role == "inf" and u.position.distance_to(af.position) <= AirC.CREW_RADIUS:
			return true
	return false


func unit_has_op(u):
	for o in ops:
		if o["unit"] == u:
			return o
	return null


func active_for(team: int) -> int:
	var n: int = 0
	for o in ops:
		if int(o["team"]) == team:
			n += 1
	return n


func launch(team: int, u, kind: String, opts: Dictionary = {}) -> Dictionary:
	last_error = ""
	if u == null or not is_instance_valid(u) or not u.alive or u.role != "air" or int(u.team) != team:
		last_error = "invalid air unit"
		return {}
	if not AirC.SUPPORTED.has(str(u.kind)):
		last_error = "not an air mission unit"
		return {}
	if unit_has_op(u) != null:
		last_error = "unit already on a mission"
		return {}
	if not (kind in AirC.SUPPORTED[str(u.kind)]):
		last_error = "mission not supported by this aircraft"
		return {}
	var af = airfield_of(team)
	if af == null:
		last_error = "no airfield"
		return {}
	if u.kind == "jet_strike" and (game.tech == null or not game.tech.has(team, "air_superiority")):
		last_error = "needs Air Superiority tech"
		return {}
	if not crew_present(team, af):
		last_error = "no ground crew near the airfield"
		return {}
	var lc: Dictionary = AirC.LAUNCH_COST[str(u.kind)]
	if not Data.pool_ok(game.pools[team], lc):
		last_error = "insufficient fuel/ammo"
		return {}
	var dest: Vector2 = opts.get("pos", Vector2.ZERO)
	var cargo = opts.get("cargo", null)
	var evac_sq = opts.get("target", null)
	match kind:
		"STRIKE":
			if dest == Vector2.ZERO:
				last_error = "no strike target"
				return {}
		"RECON":
			if dest == Vector2.ZERO:
				last_error = "no recon point"
				return {}
		"CAP":
			if dest == Vector2.ZERO:
				dest = game.world.center()
		"TRANSPORT":
			if cargo == null or not is_instance_valid(cargo) or not cargo.alive or int(cargo.team) != team or cargo.role != "inf":
				last_error = "no cargo squad"
				return {}
			var cn: int = cargo.alive_soldier_count()
			if cn <= 0 or cn > AirC.CARGO_MAX:
				last_error = "cargo squad must have 1-8 soldiers"
				return {}
			if dest == Vector2.ZERO:
				last_error = "no drop point"
				return {}
		"EVAC":
			if evac_sq == null or not is_instance_valid(evac_sq) or not evac_sq.alive or int(evac_sq.team) != team or evac_sq.role != "inf":
				last_error = "no friendly squad for medevac"
				return {}
			dest = evac_sq.position
	Data.pool_pay(game.pools[team], lc)
	if u.max_fuel > 0.0:
		u.fuel = maxf(0.0, float(u.fuel) - AirC.LAUNCH_BURN)
	u.order_hold()
	u.target = null
	u.path = PackedVector2Array()
	u.path_i = 0
	if kind == "TRANSPORT":
		cargo.alive = false
		cargo.visible = false
	var op: Dictionary = {
		"id": _next_id, "team": team, "unit": u, "kind": kind, "phase": "out",
		"dest": dest, "home": af.position, "speed": float(AirC.SPEED[str(u.kind)]),
		"cargo": cargo, "evac_sq": evac_sq, "result": "", "patrol_t": float(AirC.CAP_PATROL),
		"patrol_keep": float(opts.get("patrol", AirC.CAP_PATROL)), "cap_cd": 0.0,
		"follow": bool(opts.get("follow", false)),
	}
	_next_id += 1
	ops.append(op)
	if kind == "STRIKE":
		strikes_warned += 1
		game.bus.emit("air_strike_warning", {"team": team, "pos": dest, "kind": str(u.kind)})
		if team == 0:
			game.notify("AIR STRIKE INBOUND", Color(1.0, 0.55, 0.35))
	game.bus.emit("air_launched", {"team": team, "kind": kind, "unit_kind": str(u.kind)})
	return op


func player_launch(team: int, u, kind: String, opts: Dictionary = {}) -> bool:
	var op = launch(team, u, kind, opts)
	if op.is_empty():
		if team == 0 and last_error != "":
			game.notify("Air: " + last_error, Color(1.0, 0.7, 0.4))
		return false
	if team == 0:
		game.notify("%s launched: %s" % [str(Data.UNITS[u.kind]["name"]), str(AirC.MISSION_NAMES.get(kind, kind))], Color(0.65, 0.9, 1.0))
	return true


func tick(dt: float) -> void:
	for op in ops.duplicate():
		var u = op["unit"]
		if not is_instance_valid(u) or not u.alive:
			_lost(op)
			continue
		var team: int = int(op["team"])
		var ph: String = str(op["phase"])
		if bool(op.get("follow", false)) and team == 0 and str(op["phase"]) == "out":
			game.cam_target = u.position
		if ph in ["out", "return"]:
			var tp: Vector2 = op["dest"] if ph == "out" else op["home"]
			var dv: Vector2 = tp - u.position
			var d: float = dv.length()
			var step: float = float(op["speed"]) * dt
			if d > step and d > 0.01:
				u.position += dv / d * step
				u.heading = dv.angle()
			else:
				u.position = tp
				if ph == "out":
					_arrive(op)
				else:
					_land(op)
		elif ph == "patrol":
			op["patrol_t"] = float(op["patrol_t"]) - dt
			op["cap_cd"] = float(op["cap_cd"]) - dt
			var pos: Vector2 = op["dest"]
			if float(op["cap_cd"]) <= 0.0:
				op["cap_cd"] = 0.5
				for e in game.units.duplicate():
					if e.alive and int(e.team) != team and e.role == "air" and e.position.distance_to(pos) <= AirC.CAP_RADIUS:
						e.take_damage(AirC.CAP_DMG, 30.0, u.position, "aa", game)
						game.bus.emit("cap_engage", {"team": team, "target_kind": str(e.kind)})
			if float(op["patrol_t"]) <= 0.0:
				op["phase"] = "return"


func _arrive(op: Dictionary) -> void:
	var u = op["unit"]
	var team: int = int(op["team"])
	var kind: String = str(op["kind"])
	var pos: Vector2 = op["dest"]
	match kind:
		"STRIKE":
			var sd: Dictionary = AirC.STRIKE[str(u.kind)]
			game.explode(pos, float(sd["radius"]), float(sd["dmg"]), float(sd["ap"]), team, u)
			op["result"] = "struck"
			op["phase"] = "return"
			game.bus.emit("air_strike_hit", {"team": team, "pos": pos, "kind": str(u.kind)})
		"RECON":
			_reveal(team, pos, int(AirC.RECON_RADIUS))
			if game.intel != null:
				for e in game.units:
					if e.alive and int(e.team) != team and e.role in ["inf", "veh"]:
						if e.position.distance_to(pos) <= float(AirC.RECON_INTEL_RADIUS):
							var jit := Vector2(_rng.randf_range(-45.0, 45.0), _rng.randf_range(-45.0, 45.0))
							game.intel.add_contact(team, "air_recon", e.position + jit, 0.72, "air_recon", ("squad" if e.role == "inf" else "platoon"))
			op["result"] = "recon"
			op["phase"] = "return"
			game.bus.emit("air_recon_done", {"team": team, "pos": pos})
		"CAP":
			op["phase"] = "patrol"
			op["patrol_t"] = float(op.get("patrol_keep", AirC.CAP_PATROL))
		"TRANSPORT":
			var cargo = op["cargo"]
			if cargo != null and is_instance_valid(cargo):
				cargo.alive = true
				cargo.visible = true
				cargo.position = game.world.nearest_free_point(pos)
				cargo.snap_soldiers()
				cargo.order_hold()
			op["result"] = "dropped"
			op["phase"] = "return"
			transports_done += 1
			game.bus.emit("air_transport_dropped", {"team": team, "pos": pos})
		"EVAC":
			var sq = op["evac_sq"]
			var saved: int = 0
			if sq != null and is_instance_valid(sq) and sq.alive and game.people != null:
				saved = game.people.stabilize_squad(sq)
			evac_saved += saved
			op["result"] = "evac_%d" % saved
			op["phase"] = "return"
			game.bus.emit("air_evac_done", {"team": team, "saved": saved, "pos": pos})
			if team == 0 and saved > 0:
				game.notify("Medevac lifted %d wounded" % saved, Color(0.6, 0.95, 0.75))


func _land(op: Dictionary) -> void:
	var u = op["unit"]
	var team: int = int(op["team"])
	u.order_hold()
	if Data.pool_ok(game.pools[team], {"fuel": AirC.LAND_FUEL}):
		Data.pool_pay(game.pools[team], {"fuel": AirC.LAND_FUEL})
		u.fuel = u.max_fuel
		landed_refueled += 1
		game.bus.emit("air_refueled", {"team": team, "unit": u})
	history.append({"team": team, "kind": str(op["kind"]), "result": str(op["result"]), "t": float(game.time_s)})
	ops.erase(op)
	game.bus.emit("air_landed", {"team": team, "kind": str(op["kind"]), "result": str(op["result"])})


func _lost(op: Dictionary) -> void:
	ops.erase(op)
	shot_down += 1
	var u = op.get("unit", null)
	var kind: String = str(op["kind"])
	var team: int = int(op["team"])
	if kind == "TRANSPORT":
		var cargo = op.get("cargo", null)
		if cargo != null and is_instance_valid(cargo) and cargo.role == "inf":
			var survivors: int = 0
			for s in cargo.soldiers:
				if s.alive and _rng.randf() < 0.5:
					survivors += 1
				else:
					s.alive = false
					s.hp = 0.0
			if survivors > 0:
				cargo.alive = true
				cargo.visible = true
				var cpos: Vector2 = u.position if u != null and is_instance_valid(u) else game.world.center()
				cargo.position = game.world.nearest_free_point(cpos + Vector2(_rng.randf_range(-60.0, 60.0), _rng.randf_range(-40.0, 40.0)))
				cargo.snap_soldiers()
				cargo.order_hold()
			else:
				cargo.alive = false
	history.append({"team": team, "kind": kind, "result": "shot_down", "t": float(game.time_s)})
	game.bus.emit("air_shot_down", {"team": team, "kind": kind, "parachutes": 1 if kind == "TRANSPORT" else 0})
	if team == 0:
		game.notify("Aircraft lost!", Color(1.0, 0.5, 0.4))


func _reveal(team: int, pos: Vector2, r_tiles: int) -> void:
	var c: Vector2i = game.world.cell_of(pos)
	var n: int = r_tiles * r_tiles
	var arr: PackedByteArray = game.fog.vis0 if team == 0 else game.fog.vis1
	var ex: PackedByteArray = game.fog.exp0 if team == 0 else game.fog.exp1
	# PackedByteArray values in GDScript are copied; write through fog arrays directly
	for dy in range(-r_tiles, r_tiles + 1):
		for dx in range(-r_tiles, r_tiles + 1):
			if dx * dx + dy * dy > n:
				continue
			var cx: int = c.x + dx
			var cy: int = c.y + dy
			if cx < 0 or cy < 0 or cx >= int(Data.MAPW) or cy >= int(Data.MAPH):
				continue
			var i: int = cy * int(Data.MAPW) + cx
			if team == 0:
				if game.fog.vis0[i] == 0:
					game.fog.vis0[i] = 1
					game.fog.exp0[i] = 1
			else:
				if game.fog.vis1[i] == 0:
					game.fog.vis1[i] = 1
					game.fog.exp1[i] = 1
	if game.fog.has_method("refresh_tex"):
		game.fog.refresh_tex()


func stats() -> Dictionary:
	return {"ops": ops.size(), "strikes_warned": strikes_warned, "landed_refueled": landed_refueled, "evac_saved": evac_saved, "transports_done": transports_done, "shot_down": shot_down}
