extends RefCounted
## Wave 9 P25: Settings metadata & actions shared by the drawer SETTINGS tab and tests.

const POLICY_IDS := ["auto_spot_fire", "auto_counter_battery", "auto_drone_route", "auto_links", "auto_reinforce", "auto_logistics"]
const POLICY_LABELS := {
	"auto_spot_fire": "Spotter auto fire",
	"auto_counter_battery": "Counter-battery",
	"auto_drone_route": "Drone patrol route",
	"auto_links": "Auto link suggestions",
	"auto_reinforce": "Fall back <50% HP",
	"auto_logistics": "Auto supply trucks",
}
const ROE_STANDARDS := ["EVAC", "PRECISION", "BLOCKADE", "SHELL (war crime)", "BANNED (war crime)"]
const KEYBINDS := [
	"TAB / M tactics · Y tech · I agency · B build",
	"Right-click move/attack · A attack-move · H hold · S stop",
	"V ammo mode · U smoke · F6 room clear · F1-F5 air ops",
	"Q/E rotate · wheel/+- zoom · drag select · Esc closes panels",
	"Touch: tap select, two-finger pan/pinch, buttons for all modes",
]


static func policy_text(pol: String) -> String:
	return str(pol).to_upper()


static func cycle_policy(game, team: int, id: String) -> String:
	if game == null or game.automation == null:
		return "off"
	var nxt: String = game.automation.cycle_policy(team, id)
	game.bus.emit("ui_policy_changed", {"team": team, "id": id, "policy": nxt})
	return nxt


static func toggle_autosave(game) -> bool:
	if game == null:
		return false
	game.autosave_enabled = not bool(game.autosave_enabled)
	game._save_settings()
	return bool(game.autosave_enabled)


static func all_rows(game) -> Array:
	var out: Array = []
	if game == null or game.automation == null:
		return out
	for id in POLICY_IDS:
		out.append({"id": id, "label": str(POLICY_LABELS.get(id, id)), "value": policy_text(game.automation.policy(0, id))})
	return out
