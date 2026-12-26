extends RefCounted
## intel.gd — Wave 3 module "intel": IntelStore (the ONLY source UI/alerts may read for enemies).

const Data = preload("res://scripts/data.gd")

var game = null
var records: Array = [{}, {}]
var alerts: Array = []
var _scan_t: float = 0.0
var _alert_cd: Dictionary = {}
var TTL := 12.0
var MAX_ALERTS := 24
var _next_ext: int = 1


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	records = [{}, {}]
	alerts.clear()
	_scan_t = 0.0
	_alert_cd.clear()
	_next_ext = 1


func tick(dt: float) -> void:
	_scan_t += dt
	if _scan_t < 0.5:
		return
	_scan_t = 0.0
	var now: float = float(game.time_s)
	for team in 2:
		for key in records[team].keys():
			if now - float(records[team][key]["t"]) > TTL:
				records[team].erase(key)
		for e in game.units:
			if not e.alive or e.team == team:
				continue
			if not game.unit_visible_to(e, team):
				continue
			var key2: String = "u%d" % int(e.get_instance_id())
			var rec: Dictionary = records[team].get(key2, {})
			var is_new: bool = rec.is_empty()
			if is_new:
				rec = {"id": key2, "kind": _kind_of(e), "pos": e.position, "t": now, "conf": 0.9, "est": _est_of(e), "team": e.team, "src": "sight", "eid": int(e.get_instance_id())}
			else:
				rec["pos"] = e.position
				rec["t"] = now
				rec["conf"] = 0.9
				rec["est"] = _est_of(e)
				rec["kind"] = _kind_of(e)
			records[team][key2] = rec
			if is_new:
				_contact_alert(team, rec)
		if game.comms != null:
			for r in game.comms.df_contacts(team):
				var jk: String = "j%d" % int(r["id"])
				var jr: Dictionary = {"id": jk, "kind": "jammer", "pos": r["pos"], "t": now, "conf": float(r["conf"]), "est": "unknown", "team": int(r.get("team", 1 - team)), "src": "sigint"}
				if not records[team].has(jk):
					_alert(team, "jam_detected", r["pos"], "Radio jamming detected (DF estimate)", float(r["conf"]), "sigint")
				records[team][jk] = jr
	# prune alerts
	while alerts.size() > MAX_ALERTS:
		alerts.pop_front()


func _kind_of(e) -> String:
	if e.role == "air":
		return "air"
	if e.role == "arty":
		return "arty"
	if e.role == "inf":
		return "inf"
	if e.kind == "jammer":
		return "veh"
	return "veh"


func _est_of(e) -> String:
	if e.role == "air":
		return "unknown"
	if e.role == "inf":
		return "squad"
	if e.kind == "jammer":
		return "unknown"
	if e.kind in ["tank", "howitzer", "mlrs"]:
		return "platoon"
	return "squad"


func strength_label(team: int, rec: Dictionary) -> String:
	if rec.is_empty() or float(rec.get("conf", 0.0)) < 0.6:
		return "unconfirmed"
	match str(rec.get("est", "unknown")):
		"platoon":
			return "strong"
		"squad":
			return "weak"
	return "equal"


func contacts(team: int) -> Array:
	var out: Array = []
	var now: float = float(game.time_s)
	for key in records[team].keys():
		var rec: Dictionary = records[team][key]
		if now - float(rec["t"]) <= TTL:
			out.append(rec)
	return out


func add_contact(team: int, kind: String, pos: Vector2, conf: float, src: String = "external", est: String = "unknown") -> Dictionary:
	if team < 0 or team > 1:
		return {}
	var key: String = "ext%d" % _next_ext
	_next_ext += 1
	var rec: Dictionary = {"id": key, "kind": kind, "pos": pos, "t": float(game.time_s), "conf": clampf(conf, 0.0, 1.0), "est": est, "team": 1 - team, "src": src, "eid": -1}
	records[team][key] = rec
	return rec


func tac_contacts(team: int) -> Array:
	return contacts(team)


func _contact_alert(team: int, rec: Dictionary) -> void:
	var near_own: bool = false
	var pos: Vector2 = rec["pos"]
	for u in game.units:
		if u.alive and u.team == team and u.position.distance_to(pos) <= 950.0:
			near_own = true
			break
	if not near_own:
		for z in game.world.zones:
			if (z["center"] as Vector2).distance_to(pos) <= 700.0:
				near_own = true
				break
	if not near_own:
		for b in game.world.buildings:
			if b.alive and b.team == team and b.position.distance_to(pos) <= 950.0:
				near_own = true
				break
	if near_own:
		_alert(team, "attack_detected", pos, "Enemy contact near your forces", float(rec["conf"]), str(rec.get("src", "sight")))


func _alert(team: int, kind: String, pos: Vector2, text: String, conf: float, src: String) -> void:
	var ck: String = "%s:%d:%d" % [kind, team, int(pos.x / 600.0) + int(pos.y / 600.0) * 31]
	var now: float = float(game.time_s)
	if now - float(_alert_cd.get(ck, -999.0)) < 9.0:
		return
	_alert_cd[ck] = now
	alerts.append({"type": kind, "team": team, "pos": pos, "text": text, "t": now, "conf": conf, "src": src})
	if team == 0 and kind == "attack_detected":
		game.notify("Intel: enemy contact reported", Color(1.0, 0.75, 0.45))
	game.bus.emit("intel_alert", {"team": team, "type": kind, "pos": pos})


func alerts_for(team: int) -> Array:
	var out: Array = []
	for a in alerts:
		if int(a.get("team", -1)) == team:
			out.append(a)
	return out


func stats() -> Dictionary:
	return {"contacts0": contacts(0).size(), "contacts1": contacts(1).size(), "alerts0": alerts_for(0).size()}
