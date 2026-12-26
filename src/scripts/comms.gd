extends RefCounted
## comms.gd — Wave 3 module "comms": radio network, jammers, DF, fibre immunity.

const Data = preload("res://scripts/data.gd")
const Ew = preload("res://scripts/content/ew.gd")

var game = null
var reports: Array = [{}, {}]   # team -> {jammer_id: {id, pos, conf, t, src}}
var jam_events: int = 0
var jam_end_events: int = 0
var _t: float = 0.0
var _rng := RandomNumberGenerator.new()


func setup(g) -> void:
	game = g
	_rng.seed = 913377
	reset()


func reset() -> void:
	reports = [{}, {}]
	jam_events = 0
	jam_end_events = 0
	_t = 0.0


func _range_mult(team: int) -> float:
	if game != null and game.infra != null:
		return game.infra.range_mult(team)
	return 1.0


func _unit_range(u) -> float:
	var r: float = Ew.UNIT_RANGE["veh"]
	if str(u.role) == "air":
		r = Ew.UNIT_RANGE["air"]
	elif u.kind == "truck":
		r = Ew.UNIT_RANGE["truck"]
	elif u.role == "inf":
		r = Ew.UNIT_RANGE["inf"]
	elif u.role == "arty":
		r = Ew.UNIT_RANGE["arty"]
	return r * _range_mult(int(u.team))


func radio_nodes(team: int) -> Array:
	var out: Array = []
	for b in game.world.buildings:
		if not b.alive or b.team != team:
			continue
		var r: float = 0.0
		match b.kind:
			"hq":
				r = Ew.HQ_RANGE
			"depot":
				r = Ew.DEPOT_RANGE
			"techlab":
				r = Ew.LAB_RANGE
			"station":
				r = Ew.STATION_RANGE
			"comms_tower":
				r = 1400.0
		if r > 0.0:
			out.append({"ref": b, "pos": b.position, "r": r * _range_mult(team)})
	for u in game.units:
		if not u.alive or u.team != team:
			continue
		out.append({"ref": u, "pos": u.position, "r": _unit_range(u)})
	return out


func jammers(team: int) -> Array:
	var out: Array = []
	for u in game.units:
		if u.alive and u.team == team and u.kind == "jammer":
			if float(game.time_s) < float(u.get_meta("sabotaged_until", 0.0)):
				continue
			out.append(u)
	return out


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var l2: float = ab.length_squared()
	if l2 < 0.001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _fiber_jammer_blocks(team: int, pos_a: Vector2, pos_b: Vector2) -> bool:
	for j in jammers(1 - team):
		if game.tech == null or not game.tech.has(1 - team, "fiber_jam"):
			continue
		if _seg_dist(j.position, pos_a, pos_b) <= Ew.FIBER_JAM_RADIUS:
			return true
	return false


func segment_jammed(team: int, pos_a: Vector2, pos_b: Vector2, fiber: bool = false) -> bool:
	if fiber:
		return _fiber_jammer_blocks(team, pos_a, pos_b)
	for j in jammers(1 - team):
		var r: float = Ew.JAM_RADIUS
		if _seg_dist(j.position, pos_a, pos_b) <= r:
			return true
	return false


func _nearest_node(nodes: Array, pos: Vector2) -> int:
	var best: int = -1
	var bd: float = 90.0
	for i in nodes.size():
		var d: float = (nodes[i].pos as Vector2).distance_to(pos)
		if d < bd:
			bd = d
			best = i
	return best


func net_ok(team: int, pos_a: Vector2, pos_b: Vector2, fiber: bool = false) -> bool:
	if fiber:
		return not _fiber_jammer_blocks(team, pos_a, pos_b)
	if segment_jammed(team, pos_a, pos_b, false):
		return false
	var nodes: Array = radio_nodes(team)
	var ia: int = _nearest_node(nodes, pos_a)
	var ib: int = _nearest_node(nodes, pos_b)
	if ia < 0 or ib < 0:
		return false
	if ia == ib:
		return true
	var seen: Dictionary = {ia: true}
	var queue: Array = [ia]
	while not queue.is_empty():
		var cur: int = int(queue.pop_front())
		var cn: Dictionary = nodes[cur]
		for nxt in nodes.size():
			if seen.has(nxt):
				continue
			var nn: Dictionary = nodes[nxt]
			var rng: float = minf(float(cn.r), float(nn.r))
			if (cn.pos as Vector2).distance_to(nn.pos) > rng:
				continue
			if segment_jammed(team, cn.pos, nn.pos, false):
				continue
			if nxt == ib:
				return true
			seen[nxt] = true
			queue.append(nxt)
	return false


func link_ok(team: int, pos_a: Vector2, pos_b: Vector2, fiber: bool = false) -> bool:
	if not segment_jammed(team, pos_a, pos_b, fiber):
		if net_ok(team, pos_a, pos_b, fiber):
			return true
	return false


func df_contacts(team: int) -> Array:
	var out: Array = []
	for k in reports[team].keys():
		out.append(reports[team][k])
	return out


func tick(dt: float) -> void:
	_t += dt
	if _t < 0.5:
		return
	_t = 0.0
	for team in 2:
		var nodes: Array = radio_nodes(team)
		var active: Dictionary = {}
		for j in jammers(1 - team):
			var near: bool = false
			for n in nodes:
				if (n.pos as Vector2).distance_to(j.position) <= Ew.JAM_RADIUS:
					near = true
					break
			if not near:
				continue
			var jid: int = int(j.get_instance_id())
			active[jid] = true
			if not reports[team].has(jid):
				var ang: float = _rng.randf_range(0.0, TAU)
				var err: float = _rng.randf_range(0.4, 1.0) * Ew.DF_JITTER
				var est_pos: Vector2 = j.position + Vector2.from_angle(ang) * err
				reports[team][jid] = {"id": jid, "pos": est_pos, "conf": Ew.DF_BASE_CONF, "t": game.time_s, "src": "sigint", "team": 1 - team}
				jam_events += 1
				game.bus.emit("jam_detected", {"team": team, "jammer": jid, "pos": est_pos, "conf": Ew.DF_BASE_CONF})
				if team == 0:
					game.notify("Radio jamming detected — DF contact (conf %d%%)" % int(Ew.DF_BASE_CONF * 100.0), Color(1.0, 0.7, 0.35))
					if game.audio != null:
						game.audio.play("alarm", Vector2.ZERO, -8.0)
			else:
				var rec: Dictionary = reports[team][jid]
				rec["t"] = game.time_s
				rec["conf"] = minf(Ew.DF_MAX_CONF, float(rec["conf"]) + (Ew.DF_MAX_CONF - Ew.DF_BASE_CONF) * (0.5 / Ew.DF_GROW_SEC))
		for jid in reports[team].keys():
			if not active.has(jid):
				var rec2: Dictionary = reports[team][jid]
				reports[team].erase(jid)
				jam_end_events += 1
				game.bus.emit("jam_ended", {"team": team, "jammer": int(jid), "pos": rec2.get("pos", Vector2.ZERO)})


func stats() -> Dictionary:
	return {"jam_events": jam_events, "jam_end": jam_end_events, "df": reports[0].size() + reports[1].size()}
