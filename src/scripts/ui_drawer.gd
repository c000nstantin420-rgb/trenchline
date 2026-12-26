extends Control
## Wave 9 P25: right-side command drawer (collapsible; tabs BUILD/TACTICAL/TECH/LINKS/LOGISTICS/CITY/SETTINGS).
## All controls are >= 44 px touch targets; Settings tab hosts all automation policies, gfx/audio/autosave and keybinds.
const UiSettings = preload("res://scripts/ui_settings.gd")
const Data = preload("res://scripts/data.gd")

var hud = null
var open: bool = false
var active_tab: String = "build"
var draw_done: bool = false
var _clicks: Array = []
var _notice: String = ""
var _notice_t: float = 0.0

const TABS := ["build", "tactical", "tech", "links", "logistics", "city", "settings"]
const TAB_LABELS := ["BUILD", "TAC", "TECH", "LINKS", "LOGI", "CITY", "SET"]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

func update_layout(hs_override: Vector2 = Vector2.ZERO) -> void:
	if hud == null or hud._root == null:
		return
	var hs: Vector2 = hs_override if hs_override.x > 0.0 and hs_override.y > 0.0 else hud._root.size
	if hs.x <= 0.0 or hs.y <= 0.0:
		hs = Vector2(1280.0, 720.0)
	var h: float = clampf(hs.y - 66.0 - 124.0, 330.0, 566.0)
	var w: float = 336.0 if open else 94.0
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = -w
	offset_right = 0.0
	offset_top = 64.0
	offset_bottom = 64.0 + h

func set_tab(t: String) -> void:
	if TABS.has(t):
		active_tab = t
		open = true
		queue_redraw()

func toggle_open() -> void:
	open = not open
	queue_redraw()

func _process(delta: float) -> void:
	if _notice_t > 0.0:
		_notice_t -= delta
		if _notice_t <= 0.0:
			_notice = ""
			queue_redraw()

func _draw() -> void:
	draw_done = false
	_clicks.clear()
	if hud == null or hud.game == null:
		return
	var vs: Vector2 = size
	if vs.x < 40.0 or vs.y < 100.0:
		return
	var g = hud.game
	var f: Font = ThemeDB.fallback_font
	var w: float = vs.x
	var h: float = vs.y
	var cw: float = w - 102.0
	draw_rect(Rect2(0, 0, w, h), Color(0.035, 0.05, 0.068, 0.97))
	draw_rect(Rect2(0, 0, w, h), Color(0.40, 0.72, 0.95, 0.45), false, 1.2)
	# right tab rail
	var rx: float = w - 90.0
	var tog := Rect2(rx, 6, 86, 44)
	draw_rect(tog, Color(0.10, 0.16, 0.21, 0.98))
	draw_rect(tog, Color(0.45, 0.78, 0.98, 0.65), false, 1.0)
	draw_string(f, Vector2(rx + 10, 33), "CLOSE" if open else "DRAWER", HORIZONTAL_ALIGNMENT_CENTER, 70, 11, Color(0.9, 0.96, 1.0))
	_clicks.append({"r": tog, "act": "toggle", "id": "drawer_toggle"})
	var ty: float = 54.0
	for i in TABS.size():
		var tid: String = TABS[i]
		var tr := Rect2(rx, ty, 86, 44)
		var act_on: bool = open and tid == active_tab
		draw_rect(tr, Color(0.14, 0.27, 0.36, 0.98) if act_on else Color(0.075, 0.10, 0.13, 0.96))
		draw_rect(tr, Color(0.45, 0.82, 1.0, 0.85) if act_on else Color(0.42, 0.52, 0.62, 0.35), false, 1.0)
		draw_string(f, Vector2(rx + 12, ty + 27), str(TAB_LABELS[i]), HORIZONTAL_ALIGNMENT_CENTER, 62, 11, Color(0.94, 0.97, 1.0))
		_clicks.append({"r": tr, "act": "tab:" + tid, "id": "tab_" + tid})
		ty += 46.0
	if not open:
		draw_done = true
		return
	# content header
	draw_string(f, Vector2(10, 24), active_tab.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, cw, 15, Color(0.55, 0.86, 1.0))
	draw_line(Vector2(8, 31), Vector2(cw + 4, 31), Color(0.4, 0.65, 0.85, 0.4), 1.0)
	match active_tab:
		"build":
			_draw_build(g, f, cw, h)
		"tactical":
			_draw_tactical(g, f, cw, h)
		"tech":
			_draw_tech(g, f, cw, h)
		"links":
			_draw_links(g, f, cw, h)
		"logistics":
			_draw_logistics(g, f, cw, h)
		"city":
			_draw_city(g, f, cw, h)
		"settings":
			_draw_settings(g, f, cw, h)
	if _notice != "":
		draw_string(f, Vector2(10, h - 10), _notice, HORIZONTAL_ALIGNMENT_LEFT, cw, 10, Color(0.65, 0.95, 0.72))
	draw_done = true


func _button(pos: Vector2, sz: Vector2, label: String, act: String, accent: Color = Color(0.38, 0.68, 0.9), font_size: int = 11) -> void:
	var f: Font = ThemeDB.fallback_font
	draw_rect(Rect2(pos, sz), Color(0.09, 0.13, 0.17, 0.98))
	draw_rect(Rect2(pos, sz), accent, false, 1.1)
	draw_string(f, Vector2(pos.x + 8, pos.y + sz.y * 0.5 + 4), label, HORIZONTAL_ALIGNMENT_CENTER, sz.x - 16, font_size, Color(0.94, 0.97, 1.0))
	_clicks.append({"r": Rect2(pos, sz), "act": act, "id": act})


func _line(f: Font, x: float, y: float, text: String, cw: float, col: Color = Color(0.84, 0.89, 0.94), fs: int = 11) -> void:
	draw_string(f, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, cw, fs, col)


func _draw_build(g, f: Font, cw: float, h: float) -> void:
	var q: Array = g.prod_queue[0] if g.prod_queue.size() > 0 else []
	_line(f, 10, 52, "Queue: %s" % ("empty" if q.is_empty() else ", ".join(q)), cw)
	_line(f, 10, 70, "Cash %.0f  Men %.0f  Fuel %.0f  Ammo %.0f" % [float(g.pools[0].get("cash", 0)), float(g.pools[0].get("men", 0)), float(g.pools[0].get("fuel", 0)), float(g.pools[0].get("ammo", 0))], cw, Color(0.78, 0.86, 0.92), 10)
	_line(f, 10, 88, "Units %d / %d" % [g.units.size(), Data_unit_cap()], cw, Color(0.78, 0.86, 0.92), 10)
	_line(f, 10, 116, "Depots supply the front, techlabs", cw, Color(0.65, 0.73, 0.8), 10)
	_line(f, 10, 130, "research, airfields launch air ops.", cw, Color(0.65, 0.73, 0.8), 10)
	_button(Vector2(10, 150), Vector2(cw, 44), "OPEN BUILD PANEL (B)", "open_build")


func Data_unit_cap() -> int:
	return int(Data.unit_cap())


func _draw_tactical(g, f: Font, cw: float, h: float) -> void:
	_line(f, 10, 52, "VP  %.1f : %.1f   (Goal 100 + 2 capitals)" % [float(g.vp[0]), float(g.vp[1])], cw)
	_line(f, 10, 70, "Zones: %s" % str(g.objective_control()), cw, Color(0.82, 0.88, 0.94), 10)
	_line(f, 10, 88, "Contacts: %d   Alerts: %d" % [int(g.intel.contacts(0).size()) if g.intel != null else 0, int(g.intel.alerts_for(0).size()) if g.intel != null else 0], cw, Color(0.82, 0.88, 0.94), 10)
	_line(f, 10, 106, "Links: %d   Auto fire: %d" % [int(g.links.links.size()) if g.links != null else 0, int(g.links.auto_fires) if g.links != null else 0], cw, Color(0.82, 0.88, 0.94), 10)
	_line(f, 10, 130, "Tactical map + infrastructure + intel", cw, Color(0.65, 0.73, 0.8), 10)
	_line(f, 10, 144, "contacts live in the TAC overlay.", cw, Color(0.65, 0.73, 0.8), 10)
	_button(Vector2(10, 164), Vector2(cw, 44), "OPEN TAC (TAB / M)", "open_tac")


func _draw_tech(g, f: Font, cw: float, h: float) -> void:
	var cur: String = str(g.tech.cur[0]) if g.tech != null else ""
	var prog: float = float(g.tech.prog[0]) if g.tech != null else 0.0
	var done_n: int = g.tech.done[0].size() if g.tech != null else 0
	var up_n: int = g.tech.upgrades[0].size() if g.tech != null else 0
	_line(f, 10, 52, "Research: %s" % ("idle" if cur == "" else "%s (%d%%)" % [cur, int(prog * 100.0)]), cw)
	_line(f, 10, 70, "Unlocked: %d   Upgrades: %d" % [done_n, up_n], cw, Color(0.82, 0.88, 0.94), 10)
	_line(f, 10, 88, "Research pool: %.0f" % float(g.pools[0].get("research", 0.0)), cw, Color(0.82, 0.88, 0.94), 10)
	_line(f, 10, 114, "Air Superiority, armor kits, drones,", cw, Color(0.65, 0.73, 0.8), 10)
	_line(f, 10, 128, "EW, agents — full tree in TECH (Y).", cw, Color(0.65, 0.73, 0.8), 10)
	_button(Vector2(10, 150), Vector2(cw, 44), "OPEN TECH TREE (Y)", "open_tech")


func _draw_links(g, f: Font, cw: float, h: float) -> void:
	var jam: int = int(g.comms.jam_events) if g.comms != null else 0
	var radio: float = float(g.infra.radio_factor[0]) if g.infra != null else 1.0
	_line(f, 10, 52, "Links: %d   Auto fires: %d" % [int(g.links.links.size()) if g.links != null else 0, int(g.links.auto_fires) if g.links != null else 0], cw)
	_line(f, 10, 70, "Comms jams: %d   Radio x%.2f" % [jam, radio], cw, Color(0.82, 0.88, 0.94), 10)
	_line(f, 10, 88, "Auto links policy: %s" % str(g.automation.policy(0, "auto_links")).to_upper() if g.automation != null else "-", cw, Color(0.82, 0.88, 0.94), 10)
	_line(f, 10, 114, "Chain: spotter drone → artillery;", cw, Color(0.65, 0.73, 0.8), 10)
	_line(f, 10, 128, "recon → strike. Manage in TAC LINKS.", cw, Color(0.65, 0.73, 0.8), 10)
	_button(Vector2(10, 150), Vector2(cw, 44), "OPEN TACTICS LINKS", "open_tac")


func _draw_logistics(g, f: Font, cw: float, h: float) -> void:
	var pol: String = str(g.automation.policy(0, "auto_logistics")).to_upper() if g.automation != null else "-"
	var routes: int = int(g.logistics.auto_routes) if g.logistics != null else 0
	var routed: int = 0
	for u in g.units:
		if u.alive and int(u.team) == 0 and u.kind == "truck" and u.route_target != null:
			routed += 1
	var depots: int = 0
	for b in g.world.buildings:
		if b.alive and int(b.team) == 0 and b.kind == "depot":
			depots += 1
	_line(f, 10, 52, "Auto-logistics: %s" % pol, cw)
	_line(f, 10, 70, "Auto routes: %d   Trucks routed: %d" % [routes, routed], cw, Color(0.82, 0.88, 0.94), 10)
	_line(f, 10, 88, "Depots: %d   Food: %.0f" % [depots, float(g.pools[0].get("food", 0.0))], cw, Color(0.82, 0.88, 0.94), 10)
	_line(f, 10, 114, "Trucks shuttle ammo, fuel and food", cw, Color(0.65, 0.73, 0.8), 10)
	_line(f, 10, 128, "to stocked depots near the front.", cw, Color(0.65, 0.73, 0.8), 10)
	_button(Vector2(10, 150), Vector2(cw, 44), "SETTINGS: AUTO-LOGISTICS", "tab:settings")


func _draw_city(g, f: Font, cw: float, h: float) -> void:
	var y: float = 50.0
	var cv = g.civilians
	if cv != null:
		for c in cv.cities:
			var state: String = "threatened" if bool(c.get("threatened", false)) else ""
			if bool(c.get("capitulated", false)):
				state = "capitulated"
			elif int(c.get("owner", -1)) >= 0:
				state = "owned T%d" % int(c["owner"])
			_line(f, 10, y, "%s  %s" % [str(c.get("name", "?")), state], cw, Color(0.88, 0.9, 0.94) if state == "" else Color(1.0, 0.82, 0.5), 10)
			y += 16.0
	y += 4.0
	var power: String = "-"
	if g.infra != null:
		power = "gen %.0f load %.0f blackout %.0fs" % [float(g.infra.gen[0]), float(g.infra.load[0]), float(g.infra.blackout[0])]
	_line(f, 10, y, "INFRASTRUCTURE", cw, Color(0.55, 0.86, 1.0), 11)
	y += 16.0
	_line(f, 10, y, "Power: " + power, cw, Color(0.82, 0.88, 0.94), 10)
	y += 14.0
	_line(f, 10, y, "Radio x%.2f  Prod x%.2f" % [float(g.infra.radio_factor[0]) if g.infra != null else 1.0, float(g.infra.prod_factor[0]) if g.infra != null else 1.0], cw, Color(0.82, 0.88, 0.94), 10)
	y += 14.0
	var ww: int = 0
	for wb in g.world.buildings:
		if wb.alive and int(wb.team) == 0 and wb.kind == "water_works":
			ww += 1
	_line(f, 10, y, "Water works: %d" % ww, cw, Color(0.82, 0.88, 0.94), 9)
	y += 16.0
	_line(f, 10, y, "PRISONERS & ROE", cw, Color(0.55, 0.86, 1.0), 11)
	y += 16.0
	_line(f, 10, y, "POWs %d  camps %d" % [int(g.prisoners.pows_held[0]) if g.prisoners != null else 0, int(g.prisoners.camp_pows.size()) if g.prisoners != null else 0], cw, Color(0.82, 0.88, 0.94), 10)
	y += 14.0
	_line(f, 10, y, "ROE defaults: EVAC / PRECISION", cw, Color(0.82, 0.88, 0.94), 9)
	y += 13.0
	_line(f, 10, y, "BANNED only with crime warning.", cw, Color(0.95, 0.65, 0.55), 9)


func _draw_settings(g, f: Font, cw: float, h: float) -> void:
	var y: float = 38.0
	_line(f, 10, y, "AUTOMATION — PLAYER", cw, Color(0.55, 0.86, 1.0), 11)
	y += 8.0
	for row in UiSettings.all_rows(g):
		draw_rect(Rect2(10, y, cw, 46.0), Color(0.065, 0.09, 0.12, 0.95))
		draw_string(f, Vector2(16, y + 28), str(row["label"]), HORIZONTAL_ALIGNMENT_LEFT, cw - 92, 10, Color(0.88, 0.92, 0.96))
		var br := Rect2(cw + 4 - 88, y + 1, 86, 44)
		var pol: String = str(row["value"])
		var accent := Color(0.45, 0.85, 0.62) if pol == "AUTO" else (Color(0.95, 0.78, 0.42) if pol == "ASK" else Color(0.7, 0.72, 0.76))
		_button(Vector2(br.position.x, br.position.y), Vector2(86, 44), pol, "policy:" + str(row["id"]), accent, 10)
		y += 48.0
	y += 4.0
	_line(f, 10, y, "SYSTEM", cw, Color(0.55, 0.86, 1.0), 11)
	y += 8.0
	var bw: float = (cw - 4.0) * 0.5
	var b1 := Rect2(10, y, bw, 44)
	_button(b1.position, b1.size, "GFX: %s" % ("HIGH" if int(g.gfx_quality) > 0 else "LOW"), "toggle_gfx")
	var b2 := Rect2(10 + bw + 4, y, bw, 44)
	_button(b2.position, b2.size, "SND: %s" % ("MUTED" if (g.audio != null and g.audio.muted) else "ON"), "toggle_snd")
	y += 48.0
	var b3 := Rect2(10, y, bw, 44)
	_button(b3.position, b3.size, "AUTOSAVE: %s" % ("ON" if bool(g.autosave_enabled) else "OFF"), "toggle_autosave")
	var b4 := Rect2(10 + bw + 4, y, bw, 44)
	_button(b4.position, b4.size, "SAVE NOW", "save_now")
	y += 52.0
	_line(f, 10, y, "KEYBINDS", cw, Color(0.55, 0.86, 1.0), 10)
	y += 13.0
	for i in mini(4, UiSettings.KEYBINDS.size()):
		_line(f, 10, y, str(UiSettings.KEYBINDS[i]), cw, Color(0.72, 0.79, 0.86), 8)
		y += 11.0
	y += 3.0
	_line(f, 10, y, "ROE: " + " · ".join(UiSettings.ROE_STANDARDS), cw, Color(0.72, 0.79, 0.86), 8)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	var pos: Vector2 = event.position
	for i in range(_clicks.size() - 1, -1, -1):
		var c: Dictionary = _clicks[i]
		if (c["r"] as Rect2).has_point(pos):
			_action(str(c["act"]))
			accept_event()
			return


func _action(act: String) -> void:
	if act == "toggle":
		toggle_open()
		return
	if act.begins_with("tab:"):
		set_tab(act.substr(4))
		return
	var g = hud.game
	if g == null:
		return
	if act == "open_build":
		hud.toggle_build()
	elif act == "open_tac":
		hud.toggle_tac()
	elif act == "open_tech":
		hud.toggle_tech()
	elif act.begins_with("policy:"):
		UiSettings.cycle_policy(g, 0, act.substr(7))
		queue_redraw()
	elif act == "toggle_gfx":
		hud._on_gfx()
		queue_redraw()
	elif act == "toggle_snd":
		hud._on_snd()
		queue_redraw()
	elif act == "toggle_autosave":
		UiSettings.toggle_autosave(g)
		queue_redraw()
	elif act == "save_now":
		var ok_s: bool = false
		if g.save_sys != null and not g.manual_sim:
			ok_s = g.save_sys.save_file()
		_notice = "SAVED" if ok_s else "SAVE SKIPPED (manual-sim / unavailable)"
		_notice_t = 2.0
		queue_redraw()


func opt_positions() -> Dictionary:
	if not visible or not draw_done:
		return {}
	var out: Dictionary = {}
	var gr: Vector2 = get_global_rect().position
	for c in _clicks:
		var act: String = str(c["act"])
		var rc: Vector2 = (c["r"] as Rect2).get_center()
		out["drawer_" + act.replace(":", "_")] = [snappedf(gr.x + rc.x, 0.1), snappedf(gr.y + rc.y, 0.1)]
	return out
