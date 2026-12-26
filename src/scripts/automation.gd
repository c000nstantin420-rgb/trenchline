extends RefCounted
## automation.gd — Wave 3 policy registry auto | ask | off (ask never blocks the sim).

var game = null
var rules: Array = [{}, {}]
var queue: Array = []

const RULE_DEFS := {
	"auto_spot_fire": {"label": "Spotter -> artillery auto fire", "policy": "auto"},
	"auto_counter_battery": {"label": "Automatic counter-battery", "policy": "auto"},
	"auto_drone_route": {"label": "Automatic drone patrol routes", "policy": "auto"},
	"auto_links": {"label": "Automatic link suggestions", "policy": "auto"},
	"auto_reinforce": {"label": "Fall back when squad < 50% HP", "policy": "off"},
	"auto_logistics": {"label": "Auto-assign trucks to supply demand", "policy": "ask"},
}


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	rules = [{}, {}]
	queue.clear()
	for t in 2:
		for id in RULE_DEFS.keys():
			rules[t][id] = str(RULE_DEFS[id]["policy"])


func policy(team: int, id: String) -> String:
	if team < 0 or team > 1:
		return "off"
	return str(rules[team].get(id, "off"))


func set_policy(team: int, id: String, pol: String) -> bool:
	if team < 0 or team > 1 or not RULE_DEFS.has(id):
		return false
	if pol not in ["auto", "ask", "off"]:
		return false
	rules[team][id] = pol
	game.bus.emit("rule_policy", {"team": team, "id": id, "policy": pol})
	return true


func cycle_policy(team: int, id: String) -> String:
	var cur: String = policy(team, id)
	var nxt: String = "auto" if cur == "off" else ("ask" if cur == "auto" else "off")
	set_policy(team, id, nxt)
	return nxt


func maybe(team: int, id: String, payload: Dictionary) -> String:
	var pol: String = policy(team, id)
	if pol == "ask":
		queue.append({"rule": id, "team": team, "t": game.time_s, "payload": payload})
		if queue.size() > 24:
			queue.pop_front()
	return pol


func pending(team: int) -> int:
	var n: int = 0
	for q in queue:
		if int(q.get("team", -1)) == team:
			n += 1
	return n
