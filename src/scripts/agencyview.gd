extends Control
## agencyview.gd — Wave 5 intelligence agency menu (key I).
## Shows own agents, own missions, actions. Enemy info is never read here (IntelStore contract).

var hud = null
var _clicks: Array = []
var draw_done: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _draw() -> void:
	draw_done = false
	if hud == null or hud.game == null or hud.game.agents == null:
		return
	var g = hud.game
	var st: Dictionary = g.agents.agency_view_state(0)
	var f: Font = ThemeDB.fallback_font
	var vs: Vector2 = size
	draw_rect(Rect2(0, 0, vs.x, vs.y), Color(0.01, 0.015, 0.025, 0.9))
	var pw: float = minf(1040.0, vs.x - 40.0)
	var ph: float = minf(vs.y - 30.0, maxf(480.0, 330.0 + 40.0 * float(maxi(st.get("agents", []).size(), st.get("missions", []).size()))))
	var px: float = (vs.x - pw) * 0.5
	var py: float = (vs.y - ph) * 0.5
	draw_rect(Rect2(px, py, pw, ph), Color(0.045, 0.06, 0.08, 0.99))
	draw_rect(Rect2(px, py, pw, ph), Color(0.55, 0.75, 0.95, 0.9), false, 1.6)
	draw_string(f, Vector2(px + 22, py + 34), "INTELLIGENCE AGENCY", HORIZONTAL_ALIGNMENT_LEFT, 420, 20, Color(0.6, 0.86, 1.0))
	draw_string(f, Vector2(px + pw - 206, py + 34), "I / ESC", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.68, 0.75))
	var rcl := Rect2(px + pw - 114, py + 12, 94, 32)
	draw_rect(rcl, Color(0.14, 0.22, 0.30, 0.98))
	draw_rect(rcl, Color(0.5, 0.8, 1.0, 0.9), false, 1.2)
	draw_string(f, Vector2(rcl.position.x + 20, rcl.position.y + 21), "CLOSE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.9, 0.96, 1.0))
	_clicks.append({"r": rcl, "act": "close"})
	var unlocked: bool = bool(st.get("tech_unlocked", false))
	draw_string(f, Vector2(px + 22, py + 58), "Cash $%d   Security %d%%   Black budget ~%d%% of income   Tech: %s" % [int(st.get("cash", 0)), int(float(st.get("security", 0.0)) * 100.0), int(float(st.get("budget", 0.0)) * 100.0), ("Field Agents unlocked" if unlocked else "LOCKED — research Field Agents (Y)")], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.82, 0.9, 0.96))
	# ---- agents column
	var c1: float = px + 22
	var c2: float = px + pw * 0.46
	draw_string(f, Vector2(c1, py + 92), "AGENTS (%d / %d)" % [st.get("agents", []).size(), int(st.get("limit", 4))], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.82, 0.5))
	var cy: float = py + 112.0
	var own_agents: Array = st.get("agents", [])
	if own_agents.is_empty():
		draw_string(f, Vector2(c1, cy + 12), "No agents recruited.", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.68, 0.75))
		cy += 24.0
	for a in own_agents:
		draw_rect(Rect2(c1, cy, pw * 0.42, 36), Color(0.075, 0.1, 0.13, 0.95))
		draw_string(f, Vector2(c1 + 8, cy + 15), "%s  ·  cover: %s" % [str(a["name"]), str(a["cover"])], HORIZONTAL_ALIGNMENT_LEFT, 240, 11, Color(0.9, 0.94, 0.98))
		var stc: Color = Color(0.55, 0.9, 0.62) if str(a["state"]) == "idle" else (Color(1.0, 0.75, 0.4) if str(a["state"]) == "mission" else Color(1.0, 0.45, 0.4))
		draw_string(f, Vector2(c1 + 8, cy + 30), "state: %s   XP %d   missions %d" % [str(a["state"]), int(a["xp"]), int(a["missions_done"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, stc)
		cy += 40.0
	# ---- missions column
	draw_string(f, Vector2(c2, py + 92), "ACTIVE OPERATIONS (%d)" % st.get("missions", []).size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.82, 0.5))
	var my: float = py + 112.0
	var ms: Array = st.get("missions", [])
	if ms.is_empty():
		draw_string(f, Vector2(c2, my + 12), "No operations running.", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.68, 0.75))
		my += 24.0
	for m in ms:
		draw_rect(Rect2(c2, my, pw * 0.5, 36), Color(0.075, 0.1, 0.13, 0.95))
		draw_string(f, Vector2(c2 + 8, my + 15), "%s -> %s" % [str(m["kind"]).to_upper(), str(m["target_label"])], HORIZONTAL_ALIGNMENT_LEFT, 300, 11, Color(0.9, 0.94, 0.98))
		draw_rect(Rect2(c2 + 8, my + 23, pw * 0.5 - 160, 6), Color(0.02, 0.03, 0.04, 0.9))
		draw_rect(Rect2(c2 + 8, my + 23, (pw * 0.5 - 160) * clampf(float(m["progress"]), 0.0, 1.0), 6), Color(0.45, 0.8, 1.0))
		draw_string(f, Vector2(c2 + pw * 0.5 - 136, my + 29), "risk %d%%  %d%%" % [int(float(m["risk"]) * 100.0), int(float(m["progress"]) * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.8, 0.85, 0.9))
		my += 40.0
	# ---- action rows
	var ay: float = maxf(cy, my) + 18.0
	draw_string(f, Vector2(c1, ay), "OPERATIONS (click; needs Field Agents tech, an idle agent and cash)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.8, 0.86, 0.92))
	ay += 12.0
	var acts: Array = [
		["recruit", "Recruit agent — $%d" % int(st.get("agent_cost", 120)), "Hire a new field agent (cover: civil)."],
		["spy", "Reconnaissance (spy)", "Send an idle agent to observe enemy rear: troops, tech, plans -> IntelStore."],
		["steal_tech", "Tech theft", "Steal research data: +40 research and a secret report."],
		["counter_intel", "Counter-intelligence sweep", "Raise own security for 60 s; catches enemy agents."],
		["propaganda", "Propaganda (nearest city)", "Shift a city's attitude toward you (+0.2)."],
	]
	for act in acts:
		var r := Rect2(c1, ay, pw - 44, 34)
		draw_rect(r, Color(0.09, 0.12, 0.16, 0.96))
		draw_rect(r, Color(0.3, 0.45, 0.58, 0.8), false, 1.0)
		draw_string(f, Vector2(c1 + 10, ay + 15), str(act[1]), HORIZONTAL_ALIGNMENT_LEFT, 300, 12, Color(0.92, 0.95, 1.0))
		draw_string(f, Vector2(c1 + 360, ay + 15), str(act[2]).substr(0, 82), HORIZONTAL_ALIGNMENT_LEFT, pw - 420, 10, Color(0.62, 0.7, 0.78))
		_clicks.append({"r": r, "act": str(act[0])})
		ay += 38.0
	draw_string(f, Vector2(c1, py + ph - 16), "Operational note: sabotage missions run through field orders (API/P25 picker); all enemy data shown elsewhere comes only from IntelStore.", HORIZONTAL_ALIGNMENT_LEFT, pw - 44, 10, Color(0.5, 0.58, 0.66))
	draw_done = true


func _idle_agent(g):
	var own: Array = g.agents.agents_of(0)
	for a in own:
		if str(a.get("state", "")) == "idle":
			return a
	return null


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	if hud == null or hud.game == null or hud.game.agents == null:
		return
	var g = hud.game
	var pos: Vector2 = event.position
	for c in _clicks:
		if not (c["r"] as Rect2).has_point(pos):
			continue
		var act: String = str(c["act"])
		if act == "close":
			hud.toggle_agency()
			accept_event()
			return
		var ag = _idle_agent(g)
		match act:
			"recruit":
				var na = g.agents.recruit(0, "civil")
				if na.is_empty():
					g.notify("Cannot recruit: need Field Agents tech, cash and a free slot", Color(1.0, 0.7, 0.45))
				else:
					g.notify("%s recruited" % str(na["name"]), Color(0.7, 0.95, 0.8))
			"spy":
				if ag == null:
					g.notify("No idle agent", Color(1.0, 0.7, 0.45))
				else:
					g.agents.start_mission(0, "spy", ag, {})
			"steal_tech":
				if ag == null:
					g.notify("No idle agent", Color(1.0, 0.7, 0.45))
				else:
					g.agents.start_mission(0, "steal_tech", ag, {})
			"counter_intel":
				if ag == null:
					g.notify("No idle agent", Color(1.0, 0.7, 0.45))
				else:
					g.agents.start_mission(0, "counter_intel", ag, {})
			"propaganda":
				if ag == null:
					g.notify("No idle agent", Color(1.0, 0.7, 0.45))
				elif g.civilians != null and g.civilians.cities.size() > 0:
					g.agents.start_mission(0, "propaganda", ag, {"city": 0})
		queue_redraw()
		accept_event()
		return
