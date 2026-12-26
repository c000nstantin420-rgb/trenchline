extends Control
## tacview.gd — Wave 3 Tactical Manager overlay (Tab): map + intel contacts + alerts + tabs.
## Reads enemy info ONLY from game.intel (IntelStore). Own units/zones/links are own state.

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")

var hud = null
var tab: String = "SITUATION"
var draw_done: bool = false
const TABS := ["SITUATION", "LINKS", "RULES", "LOGISTICS", "CITIES"]
var _mm_tex: Texture2D = null
var _clicks: Array = []
var _map_rect := Rect2()
var _px_size := Vector2(1, 1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ensure_tex() -> void:
	if _mm_tex == null and hud != null and hud.game != null:
		_mm_tex = Art.minimap_tex(hud.game.world)


func _w2m(p: Vector2, r: Rect2) -> Vector2:
	var mpx: Vector2 = Data.map_px()
	return Vector2(r.position.x + p.x / mpx.x * r.size.x, r.position.y + p.y / mpx.y * r.size.y)


func _m2w(p: Vector2, r: Rect2) -> Vector2:
	var mpx: Vector2 = Data.map_px()
	return Vector2((p.x - r.position.x) / r.size.x * mpx.x, (p.y - r.position.y) / r.size.y * mpx.y)


func _draw() -> void:
	_clicks.clear()
	var g = hud.game
	if g == null:
		return
	_ensure_tex()
	draw_done = false
	var f: Font = ThemeDB.fallback_font
	var vs: Vector2 = size
	_px_size = vs
	draw_rect(Rect2(0, 0, vs.x, vs.y), Color(0.015, 0.02, 0.03, 0.985))
	# header
	draw_string(f, Vector2(24, 32), "TACTICAL MANAGER", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.55, 0.9, 1.0))
	draw_string(f, Vector2(300, 31), "Giant Front — Tab / Esc · click map = jump camera", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.63, 0.7))
	var rtc := Rect2(vs.x - 124, 8, 100, 32)
	draw_rect(rtc, Color(0.14, 0.22, 0.30, 0.98))
	draw_rect(rtc, Color(0.5, 0.8, 1.0, 0.9), false, 1.2)
	draw_string(f, Vector2(rtc.position.x + 22, rtc.position.y + 21), "CLOSE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.9, 0.96, 1.0))
	_clicks.append({"r": rtc, "act": "close"})
	# tabs
	var tx: float = 24.0
	for tname in TABS:
		var tw: float = 112.0
		var r := Rect2(tx, 44, tw, 24)
		var active: bool = tname == tab
		draw_rect(r, Color(0.16, 0.32, 0.42, 0.95) if active else Color(0.07, 0.10, 0.14, 0.95))
		draw_rect(r, Color(0.40, 0.75, 0.95, 0.9) if active else Color(0.3, 0.4, 0.48, 0.5), false, 1.0)
		draw_string(f, Vector2(tx + 10, 61), tname, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.97, 1.0) if active else Color(0.6, 0.68, 0.75))
		_clicks.append({"r": r, "act": "tab", "arg": tname})
		tx += tw + 4.0
	# map rect
	var avail_w: float = vs.x - 24.0 * 3.0 - 330.0
	var avail_h: float = vs.y - 104.0
	var ar: float = float(Data.MAPW) / float(Data.MAPH)
	var mw: float = minf(avail_w, avail_h * ar)
	var mh: float = mw / ar
	var mr := Rect2(24.0, 82.0, mw, mh)
	_map_rect = mr
	# map
	if _mm_tex != null:
		draw_texture_rect(_mm_tex, mr, false)
	draw_rect(mr, Color(0.0, 0.0, 0.0, 0.22))
	draw_rect(mr, Color(0.4, 0.65, 0.85, 0.8), false, 1.5)
	_clicks.append({"r": mr, "act": "map", "arg": mr})
	# own recon coverage rings
	for u in g.units:
		if u.alive and u.team == 0 and u.role == "air":
			var cp: Vector2 = _w2m(u.position, mr)
			var rr: float = u.vision_px() / Data.map_px().x * mr.size.x
			draw_arc(cp, rr, 0.0, TAU, 28, Color(0.45, 0.8, 1.0, 0.35), 1.2)
	# zones
	for z in g.world.zones:
		var zc: Vector2 = _w2m(z["center"], mr)
		var zr: float = float(z["radius"]) / Data.map_px().x * mr.size.x
		var own: int = int(z.get("owner", -1))
		var zcol: Color = Color(0.45, 0.8, 1.0, 0.85) if own == 0 else (Color(1.0, 0.45, 0.4, 0.85) if own == 1 else Color(0.75, 0.78, 0.82, 0.6))
		if bool(z.get("key", false)):
			draw_arc(zc, zr, 0.0, TAU, 30, Color(1.0, 0.85, 0.35, 0.9), 2.0)
		else:
			draw_arc(zc, zr, 0.0, TAU, 26, zcol, 1.4)
		draw_string(f, zc + Vector2(-20, 4), str(z.get("name", "")).substr(0, 10), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, zcol)
	# own links
	for l in g.links.links:
		var kind: String = str(l["kind"])
		var a = l.get("a", null)
		var b = l.get("b", null)
		if kind == "spot_for" and a != null and b != null and is_instance_valid(a) and is_instance_valid(b) and a.team == 0:
			var pa: Vector2 = _w2m(a.position, mr)
			var pb: Vector2 = _w2m(b.position, mr)
			draw_line(pa, pb, Color(0.4, 0.9, 1.0, 0.5), 1.3)
		elif kind == "route" and a != null and is_instance_valid(a) and a.team == 0:
			var prev: Vector2 = _w2m(a.position, mr)
			for wp in l.get("route", []):
				var pp: Vector2 = _w2m(wp, mr)
				draw_line(prev, pp, Color(0.5, 0.95, 0.6, 0.45), 1.2)
				prev = pp
	# own units
	for u in g.units:
		if not u.alive or u.team != 0:
			continue
		var up: Vector2 = _w2m(u.position, mr)
		var ucol: Color = Color(0.55, 0.9, 1.0) if u.role != "veh" else Color(0.95, 0.92, 0.65)
		if u.kind == "jammer":
			ucol = Color(0.95, 0.55, 0.95)
		draw_circle(up, 3.2, ucol)
	# intel contacts (ONLY source for enemies)
	for c in g.intel.tac_contacts(0):
		var cp2: Vector2 = _w2m(c["pos"], mr)
		var conf: float = float(c["conf"])
		var ccol: Color = Color(1.0, 0.32, 0.28) if conf >= 0.6 else Color(1.0, 0.65, 0.3)
		if conf >= 0.6:
			draw_circle(cp2, 4.5, ccol)
			draw_arc(cp2, 8.0, 0.0, TAU, 12, Color(ccol.r, ccol.g, ccol.b, 0.6), 1.2)
		else:
			draw_arc(cp2, 6.5, 0.0, TAU, 10, ccol, 1.4)
			draw_arc(cp2, 10.5, 0.0, TAU, 10, Color(ccol.r, ccol.g, ccol.b, 0.5), 1.0)
		var lab: String = str(c["kind"]).to_upper()
		if conf >= 0.6:
			lab += " · " + g.intel.strength_label(0, c)
		draw_string(f, cp2 + Vector2(10, -6), lab.substr(0, 16), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ccol)
		draw_string(f, cp2 + Vector2(10, 6), "%d%%" % int(conf * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.85, 0.8, 0.75))
	# alerts rings
	for a in g.intel.alerts_for(0):
		var ap: Vector2 = _w2m(a["pos"], mr)
		var age: float = float(g.time_s) - float(a["t"])
		if age < 18.0:
			draw_arc(ap, 6.0 + age * 0.6, 0.0, TAU, 16, Color(1.0, 0.4, 0.3, maxf(0.0, 0.8 - age * 0.045)), 1.4)
	# right panel
	var px: float = mr.end.x + 16.0
	var pw: float = vs.x - px - 20.0
	var py: float = 82.0
	draw_rect(Rect2(px, py, pw, vs.y - py - 20.0), Color(0.05, 0.07, 0.1, 0.9))
	draw_rect(Rect2(px, py, pw, vs.y - py - 20.0), Color(0.35, 0.55, 0.72, 0.6), false, 1.0)
	var cy: float = py + 22.0
	match tab:
		"SITUATION":
			draw_string(f, Vector2(px + 12, cy), "ALERTS", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.8, 0.45))
			cy += 20.0
			var al: Array = g.intel.alerts_for(0)
			if al.is_empty():
				draw_string(f, Vector2(px + 12, cy), "No alerts — quiet sector.", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.7, 0.75))
				cy += 18.0
			var shown: int = 0
			for i in range(al.size() - 1, -1, -1):
				if shown >= 9:
					break
				var a2: Dictionary = al[i]
				var age2: float = float(g.time_s) - float(a2["t"])
				draw_string(f, Vector2(px + 12, cy), "%s  -%ds" % [str(a2["text"]).substr(0, 30), int(age2)], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.72, 0.5))
				draw_string(f, Vector2(px + 12, cy + 13), "src: %s  conf %d%%" % [str(a2.get("src", "?")), int(float(a2["conf"]) * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.6, 0.66, 0.72))
				cy += 32.0
				shown += 1
			cy = maxf(cy + 8.0, py + (vs.y - py) * 0.52)
			draw_string(f, Vector2(px + 12, cy), "LEGEND", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.86, 0.92))
			cy += 18.0
			draw_circle(Vector2(px + 20, cy - 4), 4.0, Color(1.0, 0.32, 0.28))
			draw_string(f, Vector2(px + 32, cy), "Confirmed contact >= 60%", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.8, 0.85))
			cy += 17.0
			draw_arc(Vector2(px + 20, cy - 4), 5.0, 0.0, TAU, 10, Color(1.0, 0.65, 0.3), 1.4)
			draw_string(f, Vector2(px + 32, cy), "Low confidence DF estimate", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.8, 0.85))
			cy += 17.0
			draw_string(f, Vector2(px + 12, cy + 4), "Enemy strength shown only >= 60% conf.", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.62, 0.7))
			cy += 20.0
			draw_string(f, Vector2(px + 12, cy + 4), "Contacts: %d   Alerts: %d" % [g.intel.tac_contacts(0).size(), al.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.65, 0.85, 0.95))
		"LINKS":
			draw_string(f, Vector2(px + 12, cy), "LINKS (%d)" % g.links.links.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.8, 0.45))
			cy += 20.0
			for l in g.links.links:
				var la = l.get("a", null)
				var lb = l.get("b", null)
				var sa: String = str(la.kind) if la != null and is_instance_valid(la) else "-"
				var sb: String = str(lb.kind) if lb != null and is_instance_valid(lb) else "-"
				var pol: String = str(l.get("policy", "")) if str(l.get("policy", "")) != "" else "(rule)"
				draw_string(f, Vector2(px + 12, cy), "#%d %s: %s -> %s  [%s]" % [int(l["id"]), str(l["kind"]), sa, sb, pol], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.82, 0.9, 0.96))
				cy += 17.0
			draw_string(f, Vector2(px + 12, cy + 6), "Auto fire missions: %d" % g.links.auto_fires, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.65, 0.85, 0.95))
		"RULES":
			draw_string(f, Vector2(px + 12, cy), "AUTOMATION RULES", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.8, 0.45))
			cy += 22.0
			for rid in g.automation.RULE_DEFS.keys():
				var pol2: String = g.automation.policy(0, str(rid))
				var rr := Rect2(px + 8, cy - 13, pw - 16, 34)
				draw_rect(rr, Color(0.09, 0.13, 0.18, 0.95))
				draw_rect(rr, Color(0.3, 0.42, 0.52, 0.7), false, 1.0)
				draw_string(f, Vector2(px + 14, cy), str(g.automation.RULE_DEFS[rid]["label"]).substr(0, 32), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.9, 0.94, 0.98))
				var pc: Color = Color(0.5, 0.95, 0.65) if pol2 == "auto" else (Color(1.0, 0.8, 0.45) if pol2 == "ask" else Color(0.65, 0.68, 0.72))
				draw_string(f, Vector2(px + 14, cy + 15), "policy: " + pol2.to_upper() + "  (click to cycle)", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pc)
				_clicks.append({"r": rr, "act": "rule", "arg": str(rid)})
				cy += 40.0
			draw_string(f, Vector2(px + 12, cy + 8), "Pending asks: %d (ask never blocks the sim)" % g.automation.queue.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.65, 0.72, 0.8))
		"LOGISTICS":
			draw_string(f, Vector2(px + 12, cy), "SUPPLY SITES", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.8, 0.45))
			cy += 20.0
			for b in g.world.buildings:
				if not b.alive or b.team != 0:
					continue
				if b.cap_fuel > 0.0 or b.cap_ammo > 0.0:
					draw_string(f, Vector2(px + 12, cy), "%s  F %d/%d  A %d/%d" % [str(b.display_name()).substr(0, 12), int(b.stock_fuel), int(b.cap_fuel), int(b.stock_ammo), int(b.cap_ammo)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.82, 0.9, 0.96))
					cy += 15.0
				if cy > vs.y - 60.0:
					break
		"CITIES":
			draw_string(f, Vector2(px + 12, cy), "ZONES", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.8, 0.45))
			cy += 20.0
			for z in g.world.zones:
				var ownz: int = int(z.get("owner", -1))
				var zc2: Color = Color(0.55, 0.85, 1.0) if ownz == 0 else (Color(1.0, 0.5, 0.45) if ownz == 1 else Color(0.7, 0.72, 0.76))
				draw_string(f, Vector2(px + 12, cy), "%s  [%s]" % [str(z.get("name", "")).substr(0, 18), ("NATO" if ownz == 0 else ("OPFOR" if ownz == 1 else "neutral"))], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, zc2)
				cy += 16.0
				if cy > vs.y - 50.0:
					break
	draw_string(f, Vector2(24, vs.y - 12), "TAB tactical · Y research · Q/E rotate · intel contacts are estimates (source: sight / sigint / drone)", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.45, 0.52, 0.6))
	draw_done = true


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	var pos: Vector2 = event.position
	for c in _clicks:
		if (c["r"] as Rect2).has_point(pos):
			var act: String = str(c["act"])
			if act == "close":
				hud.toggle_tac()
				accept_event()
				return
			elif act == "tab":
				tab = str(c["arg"])
			elif act == "rule":
				hud.game.automation.cycle_policy(0, str(c["arg"]))
			elif act == "map":
				var wp: Vector2 = _m2w(pos, c["arg"])
				hud.game.cam_target = wp
				hud.game.notify("Camera moved to sector", Color(0.7, 0.9, 1.0))
			queue_redraw()
			accept_event()
			return
