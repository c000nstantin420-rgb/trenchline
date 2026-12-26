extends RefCounted
## Tech.gd — team research queue + one-time upgrades (Wave 1 module "tech").
## Registered on game (`game.tech`) and ticked via game._tick_mods(dt).

const Data = preload("res://scripts/data.gd")
const TechContent = preload("res://scripts/content/techs.gd")
const UpgradeContent = preload("res://scripts/content/upgrades.gd")

var game = null
var done: Array = [{}, {}]
var upgrades: Array = [{}, {}]
var cur: Array = ["", ""]
var prog: Array = [0.0, 0.0]


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	done = [{}, {}]
	upgrades = [{}, {}]
	cur = ["", ""]
	prog = [0.0, 0.0]


func techs() -> Dictionary:
	return TechContent.TECHS


func upgrade_defs() -> Dictionary:
	return UpgradeContent.UPGRADES


func has(team: int, id: String) -> bool:
	if team < 0 or team > 1:
		return false
	return done[team].has(id)


func has_upgrade(team: int, id: String) -> bool:
	if team < 0 or team > 1:
		return false
	return upgrades[team].has(id)


func prereq_ok(team: int, id: String) -> bool:
	var d: Dictionary = TechContent.TECHS.get(id, {})
	if d.is_empty():
		return false
	for p in d.get("prereq", []):
		if not has(team, str(p)):
			return false
	return true


func can_start(team: int, id: String) -> bool:
	if team < 0 or team > 1 or not TechContent.TECHS.has(id):
		return false
	if has(team, id) or str(cur[team]) != "":
		return false
	if not prereq_ok(team, id):
		return false
	return Data.pool_ok(game.pools[team], TechContent.TECHS[id].get("cost", {}))


func start_research(team: int, id: String) -> bool:
	if not can_start(team, id):
		return false
	Data.pool_pay(game.pools[team], TechContent.TECHS[id].get("cost", {}))
	cur[team] = id
	prog[team] = 0.0
	game.bus.emit("research_started", {"team": team, "id": id})
	if team == 0 and game.audio != null:
		game.audio.play("click", Vector2.ZERO, -8.0)
	return true


func cur_pct(team: int) -> float:
	if team < 0 or team > 1 or str(cur[team]) == "":
		return 0.0
	var d: Dictionary = TechContent.TECHS.get(str(cur[team]), {})
	return clampf(float(prog[team]) / maxf(float(d.get("time", 20.0)), 0.01), 0.0, 1.0)


func tick(dt: float) -> void:
	for t in 2:
		var id: String = str(cur[t])
		if id == "":
			continue
		prog[t] = float(prog[t]) + dt
		var d: Dictionary = TechContent.TECHS.get(id, {})
		if float(prog[t]) >= float(d.get("time", 20.0)):
			done[t][id] = true
			prog[t] = 0.0
			cur[t] = ""
			game.bus.emit("tech_unlocked", {"team": t, "id": id})
			if t == 0:
				game.notify("TECH UNLOCKED — " + str(d.get("name", id)), Color(0.55, 0.9, 1.0))


func can_buy_upgrade(team: int, id: String) -> bool:
	if team < 0 or team > 1 or not UpgradeContent.UPGRADES.has(id):
		return false
	if has_upgrade(team, id):
		return false
	var d: Dictionary = UpgradeContent.UPGRADES[id]
	if d.has("tech") and not has(team, str(d["tech"])):
		return false
	return Data.pool_ok(game.pools[team], d.get("cost", {}))


func buy_upgrade(team: int, id: String) -> bool:
	if not can_buy_upgrade(team, id):
		return false
	var d: Dictionary = UpgradeContent.UPGRADES[id]
	Data.pool_pay(game.pools[team], d.get("cost", {}))
	upgrades[team][id] = true
	game.bus.emit("upgrade_bought", {"team": team, "id": id})
	if team == 0 and game.audio != null:
		game.audio.play("click", Vector2.ZERO, -6.0)
	return true


func mod(team: int, key: String) -> float:
	if team < 0 or team > 1:
		return 0.0
	var s: float = 0.0
	for id in done[team].keys():
		s += float(TechContent.TECHS.get(id, {}).get("effects", {}).get(key, 0.0))
	for id in upgrades[team].keys():
		s += float(UpgradeContent.UPGRADES.get(id, {}).get("effects", {}).get(key, 0.0))
	return s
