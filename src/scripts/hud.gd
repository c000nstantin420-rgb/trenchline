extends CanvasLayer
## Hud.gd — every UI element (built in code): top bar, selection, orders, minimap, build menu.

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")
const TacScript = preload("res://scripts/tacview.gd")
const EventCardsScript = preload("res://scripts/eventcards.gd")
const AgencyScript = preload("res://scripts/agencyview.gd")
const UiDrawerScript = preload("res://scripts/ui_drawer.gd")
const UiOnboardScript = preload("res://scripts/ui_onboard.gd")

var game = null
var build_open: bool = false
var _tab: int = 0
var terrain_tex: Texture2D = null
var _t: float = 0.0
var _last_state: String = ""

# nodes
var _root: Control = null
var top_bar: ColorRect = null
var bottom_bar: ColorRect = null
var lbl_fuel: Label = null
var lbl_ammo: Label = null
var lbl_men: Label = null
var lbl_vp: Label = null
var lbl_time: Label = null
var lbl_cap: Label = null
var lbl_mode: Label = null
var lbl_warn: Label = null
var lbl_end_reason: Label = null
var cam_btns: Dictionary = {}
var btn_pause: Button = null
var btn_gfx: Button = null
var btn_tech: Button = null
var lbl_cash: Label = null
var lbl_res: Label = null
var tech_panel = null
var tech_open: bool = false
var tac_panel = null
var tac_open: bool = false
var event_panel = null
var agency_panel = null
var agency_open: bool = false
var btn_snd: Button = null
var btn_deploy: Button = null
var btn_ai_opt: Button = null
var btn_continue: Button = null
var drawer = null
var onboard_panel = null
var lbl_groups: Label = null
var goals_panel = null
var killfeed_panel = null
var preview_rect: TextureRect = null
var _menu_btns: Dictionary = {}
var _aux_t: float = 0.0
var sel_panel = null
var minimap = null
var order_bar: HBoxContainer = null
var btn_build: Button = null
var build_panel: PanelContainer = null
var lbl_queue: Label = null
var tab_buttons: Array = []
var build_buttons: Dictionary = {}
var build_defs: Dictionary = {}
var toast_box: VBoxContainer = null
var toasts: Array = []
var menu_overlay: Control = null
var end_overlay: Control = null
var pause_lbl: Label = null
var lbl_end_title: Label = null
var lbl_end_stats: Label = null
var order_btns: Dictionary = {}

const ORDER_TIPS := {
	"move": "Move (right-click). Hold Shift to queue orders.",
	"attack_move": "Attack-move (A): move and engage anything on the way.",
	"stop": "Stop (S).",
	"hold": "Hold position (H).",
	"trench": "Dig trenches: select infantry and drag a line on the map (T).",
	"rail": "Lay rail: links depots to HQ so they refill automatically (R).",
	"bridge": "Build a bridge across water (G).",
	"pontoon": "Build a temporary floating bridge (P) - 120 s, heavy tanks crawl.",
	"demolish": "Blow a bridge span (X).",
	"depot": "Build a forward supply depot - needs an engineer (D).",
	"bunker": "Build a hardened bunker for infantry (K).",
	"techlab": "Build a Tech Lab - generates research points (L). Tech panel: Y.",
	"aidpost": "Build a Field Hospital - heals and rests infantry nearby (O).",
	"training": "Build a Training Camp - new infantry squads start with +1 XP (F).",
	"power_plant": "Build a Power Plant (gen 12) — [ key.",
	"substation": "Build a Substation — ] key.",
	"comms_tower": "Build a Comms Tower (radio relay 1400) — ; key.",
	"water_works": "Build a Water Works (keeps captured cities calm) — ' key.",
	"pow_camp": "Build a POW Camp (cap 24, needs guards + food) — \\ key.",
	"airfield": "Build an Airfield — , key. Aircraft need Airfield + ground crew (infantry within 340 px) + fuel.",
}

const ORDER_DEFS := [
	["move", "Move"], ["attack_move", "Attack"], ["stop", "Stop"], ["hold", "Hold"],
	["trench", "Trench"], ["rail", "Rail"], ["bridge", "Bridge"], ["pontoon", "Ponton"], ["demolish", "Blow"],
	["depot", "Depot"], ["bunker", "Bunker"], ["techlab", "Lab"],
]


class TechPanel extends Control:
	var hud = null
	var _rows: Array = []
	var draw_done: bool = false

	func _draw() -> void:
		draw_done = false
		var g = hud.game
		if g == null or g.tech == null:
			return
		var f: Font = ThemeDB.fallback_font
		var vs: Vector2 = size
		draw_rect(Rect2(0, 0, vs.x, vs.y), Color(0.01, 0.02, 0.03, 0.62))
		var pw: float = 860.0
		var ph: float = minf(520.0, vs.y - 24.0)
		var px: float = (vs.x - pw) * 0.5
		var py: float = (vs.y - ph) * 0.5
		draw_rect(Rect2(px, py, pw, ph), Color(0.05, 0.07, 0.095, 0.98))
		draw_rect(Rect2(px, py, pw, ph), Color(0.38, 0.68, 0.9, 0.9), false, 1.5)
		_hud_text(f, Vector2(px + 20, py + 30), "RESEARCH & UPGRADES", 18, Color(0.55, 0.9, 1.0))
		_hud_text(f, Vector2(px + pw - 150, py + 30), "Y / ESC", 11, Color(0.6, 0.68, 0.75))
		var rclose := Rect2(px + pw - 108, py + 8, 92, 32)
		draw_rect(rclose, Color(0.14, 0.22, 0.30, 0.98))
		draw_rect(rclose, Color(0.5, 0.8, 1.0, 0.9), false, 1.2)
		_hud_text(f, Vector2(rclose.position.x + 20, rclose.position.y + 21), "CLOSE", 13, Color(0.9, 0.96, 1.0))
		var t = g.tech
		var pool: Dictionary = g.pools[0]
		_hud_text(f, Vector2(px + 20, py + 52), "Research %d   Cash %d" % [int(pool.get("research", 0.0)), int(pool.get("cash", 0.0))], 12, Color(0.85, 0.9, 0.95))
		_rows.clear()
		_rows.append({"r": rclose, "kind": "close", "id": ""})
		var y: float = py + 66.0
		var cur_id: String = str(t.cur[0])
		if cur_id != "":
			var cd: Dictionary = t.techs().get(cur_id, {})
			_hud_text(f, Vector2(px + 20, y + 12), "In progress: %s  %d%%" % [str(cd.get("name", cur_id)), int(t.cur_pct(0) * 100.0)], 12, Color(1.0, 0.88, 0.5))
		else:
			_hud_text(f, Vector2(px + 20, y + 12), "No active research — click a row below", 12, Color(0.62, 0.7, 0.78))
		y += 24.0
		for id in t.techs().keys():
			var d: Dictionary = t.techs()[id]
			var r := Rect2(px + 14, y, pw - 28, 22)
			_rows.append({"r": r, "kind": "tech", "id": str(id)})
			var own: bool = t.has(0, str(id))
			var is_cur: bool = str(id) == cur_id
			var prereq: bool = t.prereq_ok(0, str(id))
			var cost: Dictionary = d.get("cost", {})
			var cost_s: String = Data.cost_text("") if cost.is_empty() else ""
			var cparts: Array = []
			for k in cost.keys():
				cparts.append("%s%d" % ["R" if str(k) == "research" else ("$" if str(k) == "cash" else str(k)), int(cost[k])])
			cost_s = " ".join(cparts)
			var stat: String = ""
			var scol := Color(0.78, 0.84, 0.9)
			if own:
				stat = "DONE"
				scol = Color(0.5, 0.95, 0.65)
			elif is_cur:
				stat = "%d%%" % int(t.cur_pct(0) * 100.0)
				scol = Color(1.0, 0.88, 0.5)
			elif not prereq:
				var need: Array = []
				for p in d.get("prereq", []):
					if not t.has(0, str(p)):
						need.append(str(p))
				stat = "locked (needs %s)" % ", ".join(need)
				scol = Color(0.6, 0.62, 0.66)
			elif cur_id != "":
				stat = "queue busy"
				scol = Color(0.62, 0.66, 0.72)
			else:
				stat = "click: " + cost_s
				scol = Color(0.6, 0.86, 1.0) if Data.pool_ok(pool, cost) else Color(1.0, 0.6, 0.42)
			draw_rect(r, Color(0.09, 0.12, 0.16, 0.9))
			_hud_text(f, Vector2(r.position.x + 8, r.position.y + 15), str(d.get("name", id)), 12, Color(0.92, 0.95, 1.0))
			_hud_text(f, Vector2(r.position.x + 236, r.position.y + 15), str(d.get("desc", "")).substr(0, 62), 10, Color(0.62, 0.7, 0.78))
			_hud_text(f, Vector2(r.end.x - 196, r.position.y + 15), stat, 11, scol)
			y += 24.0
		y += 12.0
		_hud_text(f, Vector2(px + 20, y + 12), "UPGRADES (instant, one-time)", 13, Color(0.95, 0.82, 0.45))
		y += 22.0
		for id in t.upgrade_defs().keys():
			var d2: Dictionary = t.upgrade_defs()[id]
			var r2 := Rect2(px + 14, y, pw - 28, 22)
			_rows.append({"r": r2, "kind": "upg", "id": str(id)})
			var owned: bool = t.has_upgrade(0, str(id))
			var cost2: Dictionary = d2.get("cost", {})
			var cps: Array = []
			for k in cost2.keys():
				cps.append("%s%d" % ["R" if str(k) == "research" else ("$" if str(k) == "cash" else str(k)), int(cost2[k])])
			var stat2: String = "OWNED" if owned else ("locked (needs tech)" if (d2.has("tech") and not t.has(0, str(d2["tech"]))) else ("click: " + " ".join(cps) if t.can_buy_upgrade(0, str(id)) else "cost: " + " ".join(cps)))
			var col2: Color = Color(0.5, 0.95, 0.65) if owned else (Color(0.6, 0.86, 1.0) if t.can_buy_upgrade(0, str(id)) else Color(1.0, 0.62, 0.45))
			draw_rect(r2, Color(0.09, 0.12, 0.16, 0.9))
			_hud_text(f, Vector2(r2.position.x + 8, r2.position.y + 15), str(d2.get("name", id)), 12, Color(0.92, 0.95, 1.0))
			_hud_text(f, Vector2(r2.position.x + 236, r2.position.y + 15), str(d2.get("desc", "")).substr(0, 62), 10, Color(0.62, 0.7, 0.78))
			_hud_text(f, Vector2(r2.end.x - 196, r2.position.y + 15), stat2, 11, col2)
			y += 24.0
		draw_done = true

	func _hud_text(f: Font, pos: Vector2, text: String, sz: int, col: Color) -> void:
		draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var g = hud.game
			if g == null or g.tech == null:
				return
			for row in _rows:
				if (row["r"] as Rect2).has_point(event.position):
					if str(row["kind"]) == "close":
						hud.toggle_tech()
						accept_event()
						return
					if str(row["kind"]) == "tech":
						if not g.tech.start_research(0, str(row["id"])):
							pass
					else:
						g.tech.buy_upgrade(0, str(row["id"]))
					queue_redraw()
					accept_event()
					return


class Minimap extends Control:
	var hud = null

	func _draw() -> void:
		var g = hud.game
		var w: float = size.x
		var h: float = size.y
		draw_rect(Rect2(0, 0, w, h), Color(0.03, 0.04, 0.05, 0.96))
		if g == null:
			return
		var mr: Rect2 = hud._mm_rect()
		var ox: float = mr.position.x
		var oy: float = mr.position.y
		var rw: float = mr.size.x
		var rh: float = mr.size.y
		if hud.terrain_tex != null:
			draw_texture_rect(hud.terrain_tex, mr, false, Color(1.45, 1.45, 1.45, 1.0))
		if g.fog != null and g.fog.mini_tex != null:
			draw_texture_rect(g.fog.mini_tex, mr, false)
		var mpx: Vector2 = Data.map_px()
		var sx: float = rw / mpx.x
		var sy: float = rh / mpx.y
		for b in g.world.buildings:
			if not b.alive:
				continue
			var cc: Vector2i = Vector2i(b.cx + int(b.w / 2), b.cy + int(b.h / 2))
			if b.team == 1 and not g.fog.explored_at(0, cc):
				continue
			if b.team < 0 and not g.fog.explored_at(0, cc):
				continue
			var col: Color = Data.TEAM_COLORS[b.team] if b.team >= 0 else Color(0.62, 0.62, 0.58)
			draw_rect(Rect2(ox + b.position.x * sx - 3.0, oy + b.position.y * sy - 3.0, 6.0, 6.0), col.darkened(0.1))
		for z in g.world.zones:
			var zc: Vector2 = z["center"]
			var zr: float = float(z["radius"]) * sx
			var zo: int = int(z["owner"])
			var zcol: Color = Color(0.62, 0.66, 0.7, 0.85) if zo < 0 else (Color(0.3, 0.9, 0.5, 0.95) if zo == 0 else Color(1.0, 0.42, 0.34, 0.95))
			draw_arc(Vector2(ox + zc.x * sx, oy + zc.y * sy), zr, 0.0, TAU, 20, zcol, 1.6)
			if bool(z["key"]):
				draw_arc(Vector2(ox + zc.x * sx, oy + zc.y * sy), zr + 2.0, 0.0, TAU, 20, Color(0.95, 0.85, 0.4, 0.8), 1.0)
			if float(z["prog"]) > 0.0 and int(z["prog_team"]) >= 0:
				var zpc: Color = Color(0.5, 1.0, 0.7, 0.9) if int(z["prog_team"]) == 0 else Color(1.0, 0.5, 0.4, 0.9)
				var zfr: float = clampf(float(z["prog"]) / Data.ZONE_CAPTURE_TIME, 0.0, 1.0)
				draw_arc(Vector2(ox + zc.x * sx, oy + zc.y * sy), zr + 1.0, -PI * 0.5, -PI * 0.5 + TAU * zfr, 20, zpc, 2.4)
		for u in g.units:
			if not u.alive:
				continue
			if u.team == 1 and not g.unit_visible_to(u, 0):
				continue
			var col2: Color = Color(0.5, 0.92, 1.0) if u.team == 0 else Color(1.0, 0.45, 0.35)
			draw_rect(Rect2(ox + u.position.x * sx - 1.5, oy + u.position.y * sy - 1.5, 3.0, 3.0), col2)
		var now_ms: int = Time.get_ticks_msec()
		for pg in g.pings:
			var age: float = float(now_ms - int(pg["t"])) / 1000.0
			if age > 2.6:
				continue
			var pc: Color = pg["c"]
			pc.a = clampf(1.0 - age / 2.6, 0.0, 1.0)
			var pp: Vector2 = pg["p"]
			draw_arc(Vector2(ox + pp.x * sx, oy + pp.y * sy), 2.0 + age * 5.0, 0.0, TAU, 14, pc, 1.5)
		var vs: Vector2 = hud.get_viewport().get_visible_rect().size
		var half: Vector2 = vs * 0.5 / g.cam_zoom
		var cr := Rect2(ox + (g.cam_target.x - half.x) * sx, oy + (g.cam_target.y - half.y) * sy, half.x * 2.0 * sx, half.y * 2.0 * sy)
		draw_rect(cr, Color(0.62, 0.94, 1.0, 0.92), false, 1.3)
		draw_rect(mr, Color(0.36, 0.64, 0.84, 0.85), false, 1.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				hud._minimap_jump(event.position)
		elif event is InputEventMouseMotion:
			if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
				hud._minimap_jump(event.position)


class SelPanel extends Control:
	var hud = null

	func _draw() -> void:
		var g = hud.game
		var f: Font = ThemeDB.fallback_font
		draw_rect(Rect2(0, 0, size.x, size.y), Color(0.04, 0.058, 0.075, 0.92))
		if g == null:
			return
		if g.sel_bld != null and g.sel_bld.alive:
			var b = g.sel_bld
			var tex: Texture2D = Art.building_tex(b.kind, b.team)
			var ts: float = maxf(float(b.w), float(b.h)) * 32.0
			var sc: float = 64.0 / ts
			var iw: float = float(b.w) * 32.0 * sc
			var ih: float = float(b.h) * 32.0 * sc
			draw_texture_rect(tex, Rect2(12.0 + (64.0 - iw) * 0.5, 10.0 + (64.0 - ih) * 0.5, iw, ih), false)
			var col: Color = Data.TEAM_COLORS[b.team] if b.team >= 0 else Color(0.75, 0.75, 0.7)
			draw_string(f, Vector2(88, 26), str(b.display_name()), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
			draw_string(f, Vector2(88, 46), "HP %d / %d" % [int(b.hp), int(b.max_hp)], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.85, 0.88, 0.9))
			var y2: float = 64.0
			if b.cap_fuel > 0.0:
				draw_string(f, Vector2(88, y2), "Fuel stock %d / %d" % [int(b.stock_fuel), int(b.cap_fuel)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.8, 0.45))
				y2 += 17.0
			if b.cap_ammo > 0.0:
				draw_string(f, Vector2(88, y2), "Ammo stock %d / %d" % [int(b.stock_ammo), int(b.cap_ammo)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.6, 0.85, 1.0))
				y2 += 17.0
			if b.kind == "depot":
				draw_string(f, Vector2(88, y2), "Rail-linked: YES" if b.linked else "No rail link (trucks or rail)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.7, 0.95, 0.7) if b.linked else Color(0.85, 0.75, 0.6))
				y2 += 17.0
			if b.source:
				draw_string(f, Vector2(200, 26), "SUPPLY SOURCE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.95, 0.7))
			if b.garrison.size() > 0:
				draw_string(f, Vector2(200, 44), "Garrison: %d" % b.garrison.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.8, 0.9, 1.0))
			return
		if g.sel.is_empty():
			draw_string(f, Vector2(12, 32), "Drag to select units", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.6, 0.68, 0.75))
			draw_string(f, Vector2(12, 54), "Right-click: move / attack · truck + own depot: supply route", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.45, 0.52, 0.58))
			draw_string(f, Vector2(12, 74), "A attack-move · H hold · S stop · B build · TAB tactics", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.45, 0.52, 0.58))
			draw_string(f, Vector2(12, 92), "Q/E yaw · U smoke · V HE · P ponton · O aid · F train · I agency", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.45, 0.52, 0.58))
			return
		var x: float = 8.0
		var count: int = 0
		var n_show: int = mini(g.sel.size(), 8)
		var cw: float = clampf((size.x - 16.0 - float(n_show - 1) * 4.0) / float(maxi(n_show, 1)), 46.0, 96.0)
		for u in g.sel:
			if count >= 8:
				break
			var card := Rect2(x, 6.0, cw, size.y - 12.0)
			draw_rect(card, Color(0.075, 0.105, 0.135, 0.95))
			draw_rect(card, Color(0.30, 0.52, 0.66, 0.85), false, 1.0)
			var tex2: Texture2D = Art.unit_tex(u.kind, u.team)
			var tw: float = float(tex2.get_width())
			var th: float = float(tex2.get_height())
			var k: float = minf(36.0 / tw, 30.0 / th)
			draw_texture_rect(tex2, Rect2(x + cw * 0.5 - tw * k * 0.5, 22.0 - th * k * 0.5, tw * k, th * k), false)
			var nm: String = str(u.def.get("name", u.kind))
			var maxc: int = int(cw / 6.5)
			if nm.length() > maxc:
				nm = nm.substr(0, maxi(maxc - 1, 2)) + "."
			draw_string(f, Vector2(x + 3.0, 42.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.8, 0.86, 0.92))
			if u.role == "inf":
				draw_string(f, Vector2(x + 3.0, size.y - 5.0), "%d/%d" % [u.alive_soldier_count(), u.soldiers.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.82, 0.9, 0.98))
			var bw: float = cw - 8.0
			draw_rect(Rect2(x + 4.0, 48.0, bw, 5.0), Color(0.02, 0.03, 0.04, 0.9))
			draw_rect(Rect2(x + 4.0, 48.0, bw * clampf(u.hp / u.max_hp, 0.0, 1.0), 5.0), Color(0.35, 0.88, 0.45))
			var by: float = 56.0
			if u.max_fuel > 0.0:
				draw_rect(Rect2(x + 4.0, by, bw, 4.0), Color(0.02, 0.03, 0.04, 0.9))
				draw_rect(Rect2(x + 4.0, by, bw * clampf(u.fuel / u.max_fuel, 0.0, 1.0), 4.0), Color(1.0, 0.8, 0.3))
				by += 6.0
			if u.max_ammo > 0.0:
				draw_rect(Rect2(x + 4.0, by, bw, 4.0), Color(0.02, 0.03, 0.04, 0.9))
				draw_rect(Rect2(x + 4.0, by, bw * clampf(u.ammo / u.max_ammo, 0.0, 1.0), 4.0), Color(0.55, 0.85, 1.0))
				by += 6.0
			if u.max_battery > 0.0:
				draw_rect(Rect2(x + 4.0, by, bw, 4.0), Color(0.02, 0.03, 0.04, 0.9))
				draw_rect(Rect2(x + 4.0, by, bw * clampf(u.battery / u.max_battery, 0.0, 1.0), 4.0), Color(0.85, 0.95, 0.4))
				by += 6.0
			if u.max_battery > 0.0:
				draw_string(f, Vector2(x + 3.0, by + 10.0), "%ds" % int(ceil(u.battery)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.85, 0.95, 0.4) if u.battery > 12.0 else Color(1.0, 0.55, 0.35))
			elif u.rearm_t > 0.0 and u.kind != "truck":
				draw_string(f, Vector2(x + 3.0, by + 10.0), "REARM", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.55, 0.9, 1.0))
			elif u.max_ammo > 0.0 and u.ammo < 1.0:
				draw_string(f, Vector2(x + 3.0, by + 10.0), "NO AMMO", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.5, 0.35))
			elif u.max_fuel > 0.0 and u.fuel <= 0.5:
				draw_string(f, Vector2(x + 3.0, by + 10.0), "NO FUEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.55, 0.35))
			elif u.role != "inf" and u.max_ammo > 0.0:
				draw_string(f, Vector2(x + 3.0, by + 10.0), "%d/%d%s" % [int(u.ammo), int(u.max_ammo), (" " + u.ammo_mode.to_upper()) if u.kind == "tank" else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.72, 0.45) if (u.kind == "tank" and u.ammo_mode == "he") else Color(0.62, 0.82, 0.95))
			if u.kind == "truck" and u.route_target != null:
				draw_string(f, Vector2(x + 3.0, by + 10.0), "ROUTE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.5, 0.95, 0.7))
			x += cw + 4.0
			count += 1
		if g.sel.size() > 8:
			draw_string(f, Vector2(x + 2.0, 36.0), "+%d" % (g.sel.size() - 8), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.86, 0.92))
		if g.sel.size() == 1 and g.sel[0].role == "inf" and g.people != null:
			var sq = g.sel[0]
			var px2: float = 112.0
			var maxfear: float = 0.0
			var maxxp: int = 0
			for sd0 in sq.soldiers:
				if sd0.alive:
					maxfear = maxf(maxfear, sd0.fear)
					maxxp = maxi(maxxp, int(sd0.xp))
			draw_string(f, Vector2(px2, 16.0), "SQUAD DETAIL · Eff %d%%" % g.people.effective_strength(sq), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.55, 0.88, 1.0))
			var s0ref = null
			for sd1 in sq.soldiers:
				if sd1.alive:
					s0ref = sd1
					break
			if s0ref != null:
				draw_string(f, Vector2(px2, 31.0), "XP %d  Fear %.1f  Satiety %d%%  Stamina %d%%" % [maxxp, maxfear, int(s0ref.satiety * 100.0), int(s0ref.stamina * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.72, 0.8, 0.86))
			for si in mini(sq.soldiers.size(), 6):
				var sdx = sq.soldiers[si]
				var colx: float = px2 + float(si % 2) * 148.0
				var rowy: float = 47.0 + float(int(si / 2)) * 17.0
				if not sdx.alive:
					draw_string(f, Vector2(colx, rowy), "R%d DEAD" % (si + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.6, 0.45, 0.45))
					continue
				var st: String = g.people.status_text(sdx)
				var stc: Color = Color(0.55, 0.9, 0.6) if st == "OK" else Color(1.0, 0.72, 0.42)
				draw_string(f, Vector2(colx, rowy), "R%d %2d %s" % [si + 1, int(sdx.hp), st.substr(0, 18)], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, stc)


class KillFeed extends Control:
	var hud = null

	func _draw() -> void:
		var g = hud.game
		if g == null:
			return
		var f: Font = ThemeDB.fallback_font
		var y: float = 4.0
		for i in range(g.killfeed.size() - 1, -1, -1):
			var e: Dictionary = g.killfeed[i]
			var age: float = g.time_s - float(e["t"])
			if age > 6.0 or age < 0.0:
				continue
			var a: float = clampf((6.0 - age) / 1.2, 0.0, 1.0)
			var col: Color = Color(0.62, 0.95, 0.7, a) if bool(e["good"]) else Color(1.0, 0.55, 0.45, a)
			draw_string(f, Vector2(0, y + 14.0), str(e["txt"]), HORIZONTAL_ALIGNMENT_RIGHT, size.x, 12, col)
			y += 17.0


class GoalsPanel extends Control:
	var hud = null

	func _draw() -> void:
		var g = hud.game
		if g == null:
			return
		var f: Font = ThemeDB.fallback_font
		var w: float = 372.0
		var h: float = 176.0
		draw_rect(Rect2(0, 0, w, h), Color(0.04, 0.058, 0.075, 0.82))
		draw_rect(Rect2(0, 0, w, h), Color(0.36, 0.62, 0.82, 0.55), false, 1.0)
		var steps: Array = g.tutorial_steps()
		var ti: int = g.tutorial_index()
		if ti >= 0:
			var done_n: int = 0
			for st in steps:
				if bool(st["done"]):
					done_n += 1
			draw_string(f, Vector2(10, 18), "OBJECTIVE  %d/%d" % [ti + 1, steps.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.88, 1.0))
			var cur: Dictionary = steps[ti]
			draw_string(f, Vector2(10, 42), str(cur["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.95, 0.97, 1.0))
			draw_string(f, Vector2(10, 62), str(cur["hint"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.78, 0.85, 0.9))
			for k in steps.size():
				var px: float = 14.0 + k * 16.0
				var col: Color = Color(0.35, 0.85, 0.5) if bool(steps[k]["done"]) else (Color(0.95, 0.85, 0.45) if k == ti else Color(0.25, 0.32, 0.4))
				draw_circle(Vector2(px, 86.0), 4.0, col)
		else:
			draw_string(f, Vector2(10, 18), "MISSION", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.95, 0.65))
			draw_string(f, Vector2(10, 42), "Hold zones — first to %d VP wins" % int(g.vp_win_value), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.95, 0.97, 1.0))
			draw_string(f, Vector2(10, 62), "Every held zone pays VP (gold = key zone, pays more).", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.78, 0.85, 0.9))
			draw_string(f, Vector2(10, 78), "Capture with infantry: stand inside the ring for 4 s.", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.78, 0.85, 0.9))
		var zs: Array = g.world.zones
		draw_string(f, Vector2(10, 122), "ZONES  %d : %d" % [int(g.objective_held(0)), int(g.objective_held(1))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.8, 0.88, 0.95))
		if zs.size() > 0:
			var bw: float = (w - 20.0) / float(zs.size())
			for k in zs.size():
				var z: Dictionary = zs[k]
				var own: int = int(z["owner"])
				var r := Rect2(10.0 + k * bw, 130.0, bw - 4.0, 16.0)
				var col2: Color = Color(0.32, 0.35, 0.4) if own < 0 else (Color(0.28, 0.65, 0.42) if own == 0 else Color(0.72, 0.3, 0.26))
				draw_rect(r, col2)
				var p: float = float(z["prog"]) / float(Data.ZONE_CAPTURE_TIME)
				if p > 0.0 and int(z["prog_team"]) >= 0:
					var pcol: Color = Color(0.5, 0.95, 0.7) if int(z["prog_team"]) == 0 else Color(1.0, 0.5, 0.4)
					draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(p, 0.0, 1.0), r.size.y)), Color(pcol.r, pcol.g, pcol.b, 0.5))
				if bool(z["key"]):
					draw_rect(r, Color(0.95, 0.85, 0.4, 0.9), false, 1.5)
			draw_string(f, Vector2(10, 162), "4 s capture · gold outline = key zone · +%d VP on capture" % int(Data.ZONE_CAPTURE_BONUS), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.6, 0.68, 0.75))

func setup(g) -> void:
	game = g
	layer = 10
	terrain_tex = Art.minimap_tex(game.world)
	_buildRoot()
	_buildTopBar()
	tech_panel = TechPanel.new()
	tech_panel.hud = self
	tech_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	tech_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	tech_panel.visible = false
	_root.add_child(tech_panel)
	tac_panel = TacScript.new()
	tac_panel.hud = self
	tac_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	tac_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	tac_panel.visible = false
	_root.add_child(tac_panel)
	event_panel = EventCardsScript.new()
	event_panel.hud = self
	event_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	event_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	event_panel.visible = false
	_root.add_child(event_panel)
	agency_panel = AgencyScript.new()
	agency_panel.hud = self
	agency_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	agency_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	agency_panel.visible = false
	_root.add_child(agency_panel)
	goals_panel = GoalsPanel.new()
	goals_panel.hud = self
	goals_panel.position = Vector2(10, 60)
	goals_panel.size = Vector2(372, 176)
	goals_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goals_panel.visible = false
	_root.add_child(goals_panel)
	killfeed_panel = KillFeed.new()
	killfeed_panel.hud = self
	killfeed_panel.anchor_left = 1.0
	killfeed_panel.anchor_right = 1.0
	killfeed_panel.offset_left = -300.0
	killfeed_panel.offset_right = -14.0
	killfeed_panel.offset_top = 50.0
	killfeed_panel.offset_bottom = 200.0
	killfeed_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	killfeed_panel.visible = false
	_root.add_child(killfeed_panel)
	lbl_groups = _lbl("", 12, Color(0.72, 0.8, 0.88))
	lbl_groups.position = Vector2(12, 48)
	lbl_groups.visible = false
	_root.add_child(lbl_groups)
	_buildBottomBar()
	_buildBuildPanel()
	_buildToasts()
	_buildCamButtons()
	_buildMenu()
	_buildEnd()
	_buildPause()
	drawer = UiDrawerScript.new()
	drawer.hud = self
	drawer.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	drawer.mouse_filter = Control.MOUSE_FILTER_STOP
	drawer.visible = false
	_root.add_child(drawer)
	onboard_panel = UiOnboardScript.new()
	onboard_panel.hud = self
	onboard_panel.position = Vector2(10, 244)
	onboard_panel.size = Vector2(372, 178)
	_root.add_child(onboard_panel)


func _flat(c: Color, border: Color = Color(1, 1, 1, 0.10), r: int = 8, mx: float = 6.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.set_border_width_all(1)
	s.shadow_color = Color(0, 0, 0, 0.30)
	s.shadow_size = 2
	s.border_color = border
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = 4.0
	s.content_margin_bottom = 4.0
	return s


func _style_btn(b: Button, accent: Color = Color(0.38, 0.72, 0.92)) -> void:
	b.add_theme_stylebox_override("normal", _flat(Color(0.07, 0.10, 0.13, 0.96), Color(0.55, 0.65, 0.75, 0.16)))
	b.add_theme_stylebox_override("hover", _flat(Color(0.13, 0.21, 0.28, 0.98), Color(0.40, 0.75, 0.95)))
	b.add_theme_stylebox_override("pressed", _flat(Color(0.16, 0.32, 0.42, 1.0), accent))
	b.add_theme_stylebox_override("disabled", _flat(Color(0.055, 0.065, 0.075, 0.72), Color(1, 1, 1, 0.04)))
	b.add_theme_stylebox_override("focus", _flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0)))
	b.add_theme_color_override("font_color", Color(0.88, 0.92, 0.95))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_disabled_color", Color(0.57, 0.62, 0.67))
	b.add_theme_font_size_override("font_size", 13)


func _lbl(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _buildRoot() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var vg := TextureRect.new()
	vg.texture = Art.vignette_tex()
	vg.set_anchors_preset(Control.PRESET_FULL_RECT)
	vg.stretch_mode = TextureRect.STRETCH_SCALE
	vg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(vg)


func _buildTopBar() -> void:
	top_bar = ColorRect.new()
	top_bar.color = Color(0.035, 0.05, 0.065, 0.97)
	top_bar.anchor_right = 1.0
	top_bar.offset_bottom = 40.0
	top_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(top_bar)
	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 12.0
	box.offset_right = -12.0
	box.offset_top = 4.0
	box.offset_bottom = -4.0
	box.add_theme_constant_override("separation", 5)
	top_bar.add_child(box)
	var accent_line := ColorRect.new()
	accent_line.color = Color(0.28, 0.58, 0.78, 0.55)
	accent_line.anchor_right = 1.0
	accent_line.offset_top = 40.0
	accent_line.offset_bottom = 41.0
	accent_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(accent_line)
	var title := _lbl("TRENCHLINE", 15, Color(0.52, 0.88, 1.0))
	box.add_child(title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(sp)
	lbl_fuel = _lbl("FUEL 0", 14, Color(1.0, 0.8, 0.4))
	lbl_ammo = _lbl("AMMO 0", 14, Color(0.6, 0.85, 1.0))
	lbl_men = _lbl("MEN 0", 14, Color(0.65, 0.95, 0.7))
	lbl_cash = _lbl("$ 0", 14, Color(0.98, 0.85, 0.45))
	lbl_res = _lbl("RES 0", 14, Color(0.62, 0.86, 1.0))
	lbl_vp = _lbl("VP 0:0", 14, Color(0.95, 0.78, 1.0))
	lbl_cap = _lbl("0/60", 13, Color(0.75, 0.8, 0.85))
	lbl_time = _lbl("00:00", 14, Color(0.85, 0.9, 0.95))
	for pair in [[lbl_fuel, "fuel"], [lbl_ammo, "ammo"], [lbl_men, "men"], [lbl_cash, "cash"], [lbl_res, "research"], [lbl_vp, "vp"]]:
		var ic := TextureRect.new()
		ic.texture = Art.icon_tex(str(pair[1]))
		ic.custom_minimum_size = Vector2(15, 15)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		box.add_child(ic)
		box.add_child(pair[0])
	box.add_child(lbl_cap)
	box.add_child(lbl_time)
	btn_snd = Button.new()
	btn_snd.text = "SND"
	_style_btn(btn_snd)
	btn_snd.custom_minimum_size = Vector2(52, 30)
	btn_snd.focus_mode = Control.FOCUS_NONE
	btn_snd.tooltip_text = "Toggle sound and music"
	btn_snd.pressed.connect(_on_snd)
	box.add_child(btn_snd)
	btn_gfx = Button.new()
	btn_gfx.text = "GFX"
	_style_btn(btn_gfx)
	btn_gfx.custom_minimum_size = Vector2(52, 30)
	btn_gfx.focus_mode = Control.FOCUS_NONE
	btn_gfx.pressed.connect(_on_gfx)
	box.add_child(btn_gfx)
	btn_pause = Button.new()
	btn_pause.text = "PAUSE"
	_style_btn(btn_pause)
	btn_pause.custom_minimum_size = Vector2(58, 30)
	btn_pause.focus_mode = Control.FOCUS_NONE
	btn_pause.pressed.connect(_on_pause)
	box.add_child(btn_pause)
	btn_tech = Button.new()
	btn_tech.text = "TECH"
	_style_btn(btn_tech)
	btn_tech.custom_minimum_size = Vector2(50, 30)
	btn_tech.focus_mode = Control.FOCUS_NONE
	btn_tech.tooltip_text = "Research & upgrades (Y)"
	btn_tech.pressed.connect(_on_tech_btn)
	box.add_child(btn_tech)


func _buildBottomBar() -> void:
	bottom_bar = ColorRect.new()
	bottom_bar.color = Color(0.03, 0.045, 0.06, 0.97)
	var bline := ColorRect.new()
	bline.color = Color(0.28, 0.58, 0.78, 0.55)
	bline.anchor_top = 1.0
	bline.anchor_bottom = 1.0
	bline.anchor_right = 1.0
	bline.offset_top = -118.0
	bline.offset_bottom = -117.0
	bline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bline)
	bottom_bar.anchor_top = 1.0
	bottom_bar.anchor_right = 1.0
	bottom_bar.anchor_bottom = 1.0
	bottom_bar.offset_top = -118.0
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(bottom_bar)

	sel_panel = SelPanel.new()
	sel_panel.hud = self
	sel_panel.position = Vector2(8, 8)
	sel_panel.size = Vector2(408, 102)
	sel_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_bar.add_child(sel_panel)

	order_bar = HBoxContainer.new()
	order_bar.position = Vector2(420, 8)
	order_bar.add_theme_constant_override("separation", 2)
	bottom_bar.add_child(order_bar)
	for d in ORDER_DEFS:
		var id: String = d[0]
		var b := Button.new()
		b.text = str(d[1])
		b.tooltip_text = str(ORDER_TIPS.get(id, ""))
		b.custom_minimum_size = Vector2(50, 54)
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 10)
		b.focus_mode = Control.FOCUS_NONE
		_style_btn(b)
		b.add_theme_stylebox_override("normal", _flat(Color(0.07, 0.10, 0.13, 0.96), Color(0.55, 0.65, 0.75, 0.16), 8, 1.0))
		b.add_theme_stylebox_override("hover", _flat(Color(0.13, 0.21, 0.28, 0.98), Color(0.40, 0.75, 0.95), 8, 1.0))
		b.add_theme_stylebox_override("pressed", _flat(Color(0.16, 0.32, 0.42, 1.0), Color(0.40, 0.75, 0.95), 8, 1.0))
		b.add_theme_stylebox_override("disabled", _flat(Color(0.055, 0.065, 0.075, 0.72), Color(1, 1, 1, 0.04), 8, 1.0))
		b.pressed.connect(_on_order_pressed.bind(id))
		order_bar.add_child(b)
		order_btns[id] = b
	lbl_mode = _lbl("", 12, Color(1.0, 0.85, 0.5))
	lbl_mode.position = Vector2(426, 70)
	bottom_bar.add_child(lbl_mode)

	btn_build = Button.new()
	btn_build.text = "BUILD\n(B)"
	btn_build.anchor_left = 1.0
	btn_build.anchor_right = 1.0
	btn_build.offset_left = -286.0
	btn_build.offset_top = 12.0
	btn_build.offset_right = -180.0
	btn_build.offset_bottom = 104.0
	btn_build.focus_mode = Control.FOCUS_NONE
	_style_btn(btn_build, Color(0.4, 0.75, 0.9))
	btn_build.add_theme_font_size_override("font_size", 15)
	btn_build.pressed.connect(toggle_build)
	bottom_bar.add_child(btn_build)

	minimap = Minimap.new()
	minimap.hud = self
	minimap.anchor_left = 1.0
	minimap.anchor_top = 1.0
	minimap.anchor_right = 1.0
	minimap.anchor_bottom = 1.0
	minimap.offset_left = -170.0
	minimap.offset_top = -108.0
	minimap.offset_right = -10.0
	minimap.offset_bottom = -10.0
	minimap.mouse_filter = Control.MOUSE_FILTER_STOP
	minimap.clip_contents = true
	bottom_bar.add_child(minimap)


func _buildBuildPanel() -> void:
	build_panel = PanelContainer.new()
	build_panel.add_theme_stylebox_override("panel", _flat(Color(0.06, 0.08, 0.1, 0.96), Color(0.3, 0.5, 0.62, 0.7), 8))
	build_panel.anchor_left = 1.0
	build_panel.anchor_top = 1.0
	build_panel.anchor_right = 1.0
	build_panel.anchor_bottom = 1.0
	build_panel.offset_left = -352.0
	build_panel.offset_top = -364.0
	build_panel.offset_right = -8.0
	build_panel.offset_bottom = -124.0
	build_panel.visible = false
	_root.add_child(build_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	build_panel.add_child(v)
	lbl_queue = _lbl("Production queue: idle", 12, Color(0.8, 0.86, 0.92))
	v.add_child(lbl_queue)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	v.add_child(tabs)
	for i in Data.BUILD_TABS.size():
		var tb := Button.new()
		tb.text = str(Data.BUILD_TABS[i][0])
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size", 11)
		_style_btn(tb)
		tb.custom_minimum_size = Vector2(64, 26)
		tb.pressed.connect(_on_tab.bind(i))
		tabs.add_child(tb)
		tab_buttons.append(tb)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	for i in Data.BUILD_TABS.size():
		for id in Data.BUILD_TABS[i][1]:
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(160, 70)
			b.icon = Art.unit_tex(str(id), 0)
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 46)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 11)
			_style_btn(b)
			b.pressed.connect(_on_build_pressed.bind(str(id)))
			grid.add_child(b)
			build_buttons[str(id)] = b
			build_defs[str(id)] = i


func _buildToasts() -> void:
	toast_box = VBoxContainer.new()
	toast_box.anchor_left = 0.5
	toast_box.anchor_right = 0.5
	toast_box.offset_left = 0.0
	toast_box.offset_right = 500.0
	toast_box.offset_top = 46.0
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_root.add_child(toast_box)


func _buildMenu() -> void:
	menu_overlay = Control.new()
	menu_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(menu_overlay)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.04, 0.74)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_overlay.add_child(bg)
	var panel := PanelContainer.new()
	var ps := _flat(Color(0.04, 0.058, 0.075, 0.94), Color(0.3, 0.55, 0.7, 0.55), 14)
	ps.content_margin_left = 34.0
	ps.content_margin_right = 34.0
	ps.content_margin_top = 16.0
	ps.content_margin_bottom = 14.0
	panel.add_theme_stylebox_override("panel", ps)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -455.0
	panel.offset_right = 455.0
	panel.offset_top = 8.0
	panel.offset_bottom = -8.0
	menu_overlay.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := _lbl("TRENCHLINE", 30, Color(0.5, 0.86, 1.0))
	head.add_child(t)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var ver := _lbl("v2.0.0 · Giant Front", 12, Color(0.45, 0.52, 0.58))
	ver.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(ver)
	var sub := _lbl("Modern Warfare RTS — Supply Lines · Trenches · Steel", 12, Color(0.78, 0.85, 0.9))
	v.add_child(sub)
	var line := ColorRect.new()
	line.color = Color(0.3, 0.55, 0.7, 0.35)
	line.custom_minimum_size = Vector2(0, 2)
	v.add_child(line)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 4)
	cols.add_child(left)
	left.add_child(_lbl("OBJECTIVE", 14, Color(1.0, 0.82, 0.45)))
	var lt := _lbl("Battle map · Win at 100 VP by holding ZONES\n(bridges & towns; key zones pay more) or by\ntaking the enemy HQ.\n\n• Fuel/ammo/battery are finite — resupply at\n  depots/trucks. Fog hides enemies until your\n  units or drones spot them.\n• Engineers: trenches, bridges, mines, depots,\n  bunkers, rail, demolitions.\n• Artillery: right-click MOVES it; Attack (A) +\n  tap ground = fire mission (needs a spotter).", 10, Color(0.74, 0.81, 0.87))
	left.add_child(lt)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 4)
	cols.add_child(right)
	right.add_child(_lbl("CONTROLS", 14, Color(1.0, 0.82, 0.45)))
	var rt := _lbl("DESKTOP\nWASD/edge pan · wheel zoom · left-drag select\nright-click = MOVE · A = attack / fire mode\nH hold · S stop · B build · Space pause\n1-9 recall · Z/C pitch · Q/E rotate\n\nTOUCH\ndrag select · tap unit · pinch zoom\ntwo fingers pan + pinch (no rotate)\ntap minimap = jump · < > buttons rotate\n\nTIPS\nTruck + own depot = supply route\nInfantry + house = garrison\nArtillery: Attack (A) + tap = fire mission", 10, Color(0.74, 0.81, 0.87))
	right.add_child(rt)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	v.add_child(gap)
	var orow := HBoxContainer.new()
	orow.alignment = BoxContainer.ALIGNMENT_CENTER
	orow.add_theme_constant_override("separation", 10)
	v.add_child(orow)
	var pv := TextureRect.new()
	pv.custom_minimum_size = Vector2(112, 64)
	pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pv.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pv.texture = terrain_tex
	preview_rect = pv
	orow.add_child(pv)
	var ogrid := GridContainer.new()
	ogrid.columns = 3
	ogrid.add_theme_constant_override("h_separation", 6)
	ogrid.add_theme_constant_override("v_separation", 6)
	orow.add_child(ogrid)
	_menu_btns["mode"] = _menu_opt(ogrid, "MODE: " + str(Data.MODE_NAMES[clampi(Data.MODES.find(Data.MODE), 0, Data.MODE_NAMES.size() - 1)]), _on_cycle_mode)
	_menu_btns["map"] = _menu_opt(ogrid, "MAP: " + str(Data.MAP_NAMES[clampi(Data.MAPS.find(Data.MAP_ID), 0, Data.MAP_NAMES.size() - 1)]), _on_cycle_map)
	_menu_btns["seed"] = _menu_opt(ogrid, "SEED: " + _seed_label(), _on_cycle_seed)
	_menu_btns["start"] = _menu_opt(ogrid, "START: " + str(["LOW", "NORMAL", "HIGH"][clampi(int(Data.START_RES), 0, 2)]), _on_cycle_start)
	_menu_btns["cap"] = _menu_opt(ogrid, "CAP: " + str(Data.unit_cap()), _on_cycle_cap)
	_menu_btns["res"] = _menu_opt(ogrid, "RES: " + str(int(round(float(Data.RES_SCALE) * 100.0))) + "%", _on_cycle_res)
	var dep_row := HBoxContainer.new()
	dep_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dep_row.add_theme_constant_override("separation", 10)
	v.add_child(dep_row)
	var cb := Button.new()
	cb.text = "CONTINUE"
	cb.custom_minimum_size = Vector2(124, 56)
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_size_override("font_size", 14)
	cb.tooltip_text = "Load the last Giant Front save"
	_style_btn(cb, Color(0.55, 0.85, 0.62))
	cb.visible = game != null and game.save_sys != null and game.save_sys.has_save()
	cb.pressed.connect(_on_continue)
	dep_row.add_child(cb)
	btn_continue = cb
	var b := Button.new()
	b.text = "DEPLOY"
	b.custom_minimum_size = Vector2(260, 56)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 22)
	_style_btn(b, Color(0.4, 0.8, 0.95))
	b.pressed.connect(_on_deploy)
	dep_row.add_child(b)
	btn_deploy = b
	var db := Button.new()
	db.text = "AI: " + str(Data.AI_NAMES[clampi(int(Data.AI_LEVEL), 0, 2)])
	db.custom_minimum_size = Vector2(150, 56)
	db.focus_mode = Control.FOCUS_NONE
	db.add_theme_font_size_override("font_size", 16)
	db.tooltip_text = "OPFOR difficulty - click to cycle"
	_style_btn(db, Color(0.88, 0.66, 0.4))
	db.pressed.connect(_on_cycle_ai.bind(db))
	dep_row.add_child(db)
	btn_ai_opt = db


func _buildEnd() -> void:
	end_overlay = Control.new()
	end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	end_overlay.visible = false
	_root.add_child(end_overlay)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.04, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_overlay.add_child(bg)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.offset_left = -320.0
	v.offset_right = 320.0
	v.offset_top = -170.0
	v.offset_bottom = 170.0
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 12)
	end_overlay.add_child(v)
	lbl_end_title = _lbl("VICTORY", 58, Color(0.55, 0.95, 0.65))
	lbl_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(lbl_end_title)
	lbl_end_stats = _lbl("", 16, Color(0.85, 0.9, 0.95))
	lbl_end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(lbl_end_stats)
	lbl_end_reason = _lbl("", 15, Color(0.98, 0.85, 0.6))
	lbl_end_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(lbl_end_reason)
	var b := Button.new()
	b.text = "DEPLOY AGAIN"
	b.custom_minimum_size = Vector2(240, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 18)
	_style_btn(b, Color(0.4, 0.8, 0.95))
	b.pressed.connect(_on_deploy_again)
	v.add_child(b)


func _buildPause() -> void:
	pause_lbl = _lbl("PAUSED  —  SPACE to resume", 30, Color(1, 1, 1, 0.9))
	pause_lbl.set_anchors_preset(Control.PRESET_CENTER)
	pause_lbl.offset_left = -260.0
	pause_lbl.offset_right = 260.0
	pause_lbl.offset_top = -40.0
	pause_lbl.offset_bottom = 20.0
	pause_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_lbl.add_theme_constant_override("outline_size", 6)
	pause_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	pause_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_lbl.visible = false
	_root.add_child(pause_lbl)


# ============================================================ callbacks

func toggle_tac() -> void:
	if not tac_open and tech_open:
		toggle_tech()
	if not tac_open and agency_open:
		agency_open = false
		if agency_panel != null:
			agency_panel.visible = false
	tac_open = not tac_open
	if tac_panel != null:
		if tac_open:
			tac_panel.move_to_front()
		tac_panel.visible = tac_open
		tac_panel.queue_redraw()
	if game != null and game.audio != null:
		game.audio.play("click", Vector2.ZERO, -8.0)


func toggle_agency() -> void:
	if not agency_open:
		if tech_open:
			toggle_tech()
		if tac_open:
			toggle_tac()
	agency_open = not agency_open
	if agency_panel != null:
		if agency_open:
			agency_panel.move_to_front()
		agency_panel.visible = agency_open
		agency_panel.queue_redraw()
	if game != null and game.audio != null:
		game.audio.play("click", Vector2.ZERO, -8.0)


func _on_tech_btn() -> void:
	toggle_tech()


func toggle_tech() -> void:
	if not tech_open and agency_open:
		agency_open = false
		if agency_panel != null:
			agency_panel.visible = false
	if not tech_open and tac_open:
		tac_open = false
		if tac_panel != null:
			tac_panel.visible = false
	tech_open = not tech_open
	if tech_panel != null:
		if tech_open:
			tech_panel.move_to_front()
		tech_panel.visible = tech_open
		tech_panel.queue_redraw()
	if game != null and game.audio != null:
		game.audio.play("click", Vector2.ZERO, -8.0)


func _on_gfx() -> void:
	if game != null:
		game.toggle_gfx()


func _on_snd() -> void:
	if game == null or game.audio == null:
		return
	var m: bool = not game.audio.muted
	game.audio.set_muted(m)
	game._save_settings()
	btn_snd.text = "MUTE" if m else "SND"


func _seed_label() -> String:
	return "RANDOM" if int(Data.MAP_SEED) == 0 else str(int(Data.MAP_SEED))


func _menu_opt(parent, label: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(122, 27)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 10)
	_style_btn(b, Color(0.45, 0.7, 0.9))
	b.pressed.connect(cb.bind(b))
	parent.add_child(b)
	return b


func _menu_sync_texts() -> void:
	_menu_btns["map"].text = "MAP: " + str(Data.MAP_NAMES[clampi(Data.MAPS.find(Data.MAP_ID), 0, Data.MAP_NAMES.size() - 1)])
	_menu_btns["seed"].text = "SEED: " + _seed_label()
	_menu_btns["mode"].text = "MODE: " + str(Data.MODE_NAMES[clampi(Data.MODES.find(Data.MODE), 0, Data.MODE_NAMES.size() - 1)])
	_menu_btns["start"].text = "START: " + str(["LOW", "NORMAL", "HIGH"][clampi(int(Data.START_RES), 0, 2)])
	_menu_btns["cap"].text = "CAP: " + str(Data.unit_cap())
	_menu_btns["res"].text = "RES: " + str(int(round(float(Data.RES_SCALE) * 100.0))) + "%"


func _menu_save() -> void:
	if game != null:
		game._save_settings()


func _on_cycle_map(_b) -> void:
	var i: int = maxi(Data.MAPS.find(Data.MAP_ID), 0)
	Data.MAP_ID = str(Data.MAPS[(i + 1) % Data.MAPS.size()])
	Data.MODE = "skirmish"
	if game != null:
		game.preview_map()
	_menu_sync_texts()
	_menu_save()


func _on_cycle_seed(_b) -> void:
	Data.MAP_SEED = (randi() % 9000) + 1000
	Data.MODE = "skirmish"
	if game != null:
		game.preview_map()
	_menu_sync_texts()
	_menu_save()


func _on_cycle_mode(_b) -> void:
	var i: int = maxi(Data.MODES.find(Data.MODE), 0)
	i = (i + 1) % Data.MODES.size()
	Data.MODE = str(Data.MODES[i])
	Data.MAP_ID = str(Data.MODE_MAPS[i])
	Data.MAP_SEED = 0
	if game != null:
		game.preview_map()
	_menu_sync_texts()
	_menu_save()


func _on_cycle_start(_b) -> void:
	Data.START_RES = (int(Data.START_RES) + 1) % 3
	_menu_sync_texts()
	_menu_save()


func _on_cycle_cap(_b) -> void:
	var opts: Array = [30, 60, 90]
	var i: int = opts.find(int(Data.CAP_SET))
	Data.CAP_SET = int(opts[(i + 1) % opts.size()])
	_menu_sync_texts()
	_menu_save()


func _on_cycle_res(_b) -> void:
	var opts: Array = [1.0, 0.8, 0.65]
	var i: int = 0
	for k in opts.size():
		if is_equal_approx(float(opts[k]), float(Data.RES_SCALE)):
			i = k
	Data.RES_SCALE = float(opts[(i + 1) % opts.size()])
	if game != null:
		game.get_viewport().scaling_3d_scale = float(Data.RES_SCALE)
	_menu_sync_texts()
	_menu_save()


func refresh_preview() -> void:
	if game == null:
		return
	terrain_tex = Art.minimap_tex(game.world)
	if preview_rect != null:
		preview_rect.texture = terrain_tex


func _on_cycle_ai(btn: Button) -> void:
	Data.AI_LEVEL = (int(Data.AI_LEVEL) + 1) % 3
	if game != null:
		game.ai_level = int(Data.AI_LEVEL)
	btn.text = "AI: " + str(Data.AI_NAMES[int(Data.AI_LEVEL)])
	if game != null:
		game._save_settings()


func _on_pause() -> void:
	if game != null and game.state == "play":
		game.paused = not game.paused
		game.audio.play("click", Vector2.ZERO, -8.0)


func _on_continue(_b = null) -> void:
	if game != null:
		game.load_last_save()


func _on_deploy() -> void:
	if game != null:
		game.audio.play("order", Vector2.ZERO, -4.0)
		game.deploy_pressed()


func _on_deploy_again() -> void:
	if game != null:
		game.restart()


func _on_order_pressed(id: String) -> void:
	if game == null or game.state != "play":
		return
	match id:
		"stop":
			game.order_selected_stop()
		"hold":
			game.order_selected_hold()
		_:
			if game.mode == id:
				game.set_mode("")
			else:
				game.set_mode(id)


func _on_tab(i: int) -> void:
	_tab = i
	_refresh_tabs()


func _on_build_pressed(id: String) -> void:
	if game != null:
		game.queue_build(0, id)


func _mm_rect() -> Rect2:
	if minimap == null:
		return Rect2(0, 0, 160, 98)
	var w: float = minimap.size.x
	var h: float = minimap.size.y
	var aw: float = float(Data.MAPW)
	var ah: float = float(Data.MAPH)
	var rw: float = w
	var rh: float = w * ah / maxf(aw, 1.0)
	if rh > h:
		rh = h
		rw = h * aw / maxf(ah, 1.0)
	return Rect2((w - rw) * 0.5, (h - rh) * 0.5, rw, rh)


func _minimap_jump(local_pos: Vector2) -> void:
	if game == null or minimap == null:
		return
	var mr: Rect2 = _mm_rect()
	if not mr.has_point(local_pos):
		return
	var mpx: Vector2 = Data.map_px()
	var wp := Vector2(clampf((local_pos.x - mr.position.x) / mr.size.x, 0.0, 1.0) * mpx.x, clampf((local_pos.y - mr.position.y) / mr.size.y, 0.0, 1.0) * mpx.y)
	game.jump_camera(wp)
	game.add_ping(wp, Color(0.6, 0.95, 1.0))


func toggle_build() -> void:
	build_open = not build_open
	build_panel.visible = build_open
	if build_open:
		_refresh_tabs()
	game.audio.play("click", Vector2.ZERO, -8.0)


func toast(text: String, col: Color = Color(1, 1, 1)) -> void:
	var l := _lbl(text, 15, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.88))
	toast_box.add_child(l)
	toasts.append({"lbl": l, "t": 4.5})
	while toasts.size() > 5:
		var old = toasts.pop_front()
		if is_instance_valid(old["lbl"]):
			old["lbl"].queue_free()


func _refresh_tabs() -> void:
	for i in tab_buttons.size():
		var b: Button = tab_buttons[i]
		b.add_theme_color_override("font_color", Color(1, 0.9, 0.55) if i == _tab else Color(0.75, 0.8, 0.86))
	for id in build_buttons.keys():
		build_buttons[id].visible = int(build_defs[id]) == _tab


func _refresh_build_buttons() -> void:
	var pool: Dictionary = game.pools[0]
	var q: Array = game.prod_queue[0]
	var count: int = 0
	for u in game.units:
		if u.alive and u.team == 0:
			count += 1
	var at_cap: bool = count + q.size() >= Data.unit_cap()
	for id in build_buttons.keys():
		var b: Button = build_buttons[id]
		var def: Dictionary = Data.UNITS[id]
		var cost: Dictionary = def["cost"]
		var ok: bool = Data.pool_ok(pool, cost) and not at_cap
		b.disabled = not ok
		b.text = "%s\n%s · %ds" % [str(def["name"]), Data.cost_text(str(id)), int(def["time"])]
	if q.is_empty():
		lbl_queue.text = "Production queue: idle  (%d/%d units)" % [count, Data.unit_cap()]
	else:
		var first: String = str(q[0])
		var frac: float = clampf(float(game.prod_timer[0]) / maxf(float(Data.UNITS[first]["time"]), 0.01), 0.0, 1.0)
		var bars: String = ""
		var n: int = int(frac * 10.0)
		for i in 10:
			bars += "█" if i < n else "░"
		lbl_queue.text = "%s %s  +%d queued  (%d/%d)" % [str(Data.UNITS[first]["name"]), bars, q.size() - 1, count, Data.unit_cap()]


func _refresh_order_buttons() -> void:
	var has_sel: bool = game.sel.size() > 0
	var has_eng: bool = false
	var has_inf: bool = false
	var has_arty: bool = false
	for u in game.sel:
		if not u.alive:
			continue
		if u.kind == "engineer":
			has_eng = true
		if u.role == "inf":
			has_inf = true
		if u.has_arty_weapon():
			has_arty = true
	for id in order_btns.keys():
		var b: Button = order_btns[id]
		var en: bool = has_sel
		match id:
			"trench":
				en = has_inf
			"rail", "bridge", "pontoon", "depot", "bunker", "techlab", "demolish":
				en = has_eng
			_:
				pass
		var is_job: bool = id in ["trench", "rail", "bridge", "pontoon", "depot", "bunker", "techlab", "demolish"]
		b.visible = (not is_job) or en
		b.disabled = not en
		var active: bool = game.mode == id
		var base_col: Color = Color(0.88, 0.92, 0.95)
		if id in ["trench", "rail", "bridge", "depot", "bunker", "techlab", "demolish"]:
			base_col = Color(0.96, 0.86, 0.6)
		b.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55) if active else base_col)
		b.add_theme_stylebox_override("normal", _flat(Color(0.16, 0.30, 0.40, 1.0) if active else Color(0.07, 0.10, 0.13, 0.96), Color(0.45, 0.88, 1.0, 0.95) if active else Color(0.55, 0.65, 0.75, 0.16), 8, 1.0))


# ============================================================ per-frame update

func _process(delta: float) -> void:
	if game == null:
		return
	_t += delta
	_aux_t += delta
	if _aux_t >= 0.25:
		_aux_t = 0.0
		var playing: bool = game.state == "play"
		var overlay_open: bool = tech_open or tac_open or agency_open or build_open
		if game.civilians != null and game.civilians.pending[0].size() > 0:
			overlay_open = true
		if drawer != null:
			drawer.visible = playing and not overlay_open
			if drawer.visible:
				drawer.update_layout()
				drawer.queue_redraw()
		if onboard_panel != null:
			onboard_panel.visible = playing and not overlay_open and not bool(onboard_panel.dismissed)
			if onboard_panel.visible:
				onboard_panel.queue_redraw()
		if tech_panel != null:
			if tech_open and not playing:
				toggle_tech()
			if tech_open:
				tech_panel.queue_redraw()
		if tac_panel != null:
			if tac_open and not playing:
				toggle_tac()
			if tac_open:
				tac_panel.queue_redraw()
		if agency_panel != null:
			if agency_open and not playing:
				toggle_agency()
			if agency_open:
				agency_panel.queue_redraw()
		if event_panel != null:
			var want_cards: bool = playing and game.civilians != null and not game.civilians.pending[0].is_empty()
			if event_panel.visible != want_cards:
				event_panel.visible = want_cards
				if want_cards:
					event_panel.move_to_front()
			if want_cards:
				event_panel.queue_redraw()
		if goals_panel != null:
			goals_panel.visible = playing
			goals_panel.queue_redraw()
		if killfeed_panel != null:
			killfeed_panel.visible = playing
			killfeed_panel.queue_redraw()
		if lbl_groups != null:
			lbl_groups.visible = playing
			var parts: Array = []
			for k in game.groups.keys():
				var cnt: int = 0
				for u in game.groups[k]:
					if is_instance_valid(u) and u.alive:
						cnt += 1
				if cnt > 0:
					parts.append("%d:%d" % [int(k), cnt])
			lbl_groups.text = ("SQUADS  " + "   ".join(parts)) if parts.size() > 0 else ""
		var now_ms2: int = Time.get_ticks_msec()
		while game.pings.size() > 0 and now_ms2 - int(game.pings[0]["t"]) > 3000:
			game.pings.pop_front()
	if _last_state != game.state:
		_last_state = game.state
		_on_state_changed()
	var playing: bool = game.state == "play"
	top_bar.visible = playing
	bottom_bar.visible = playing
	for cbk in cam_btns.keys():
		cam_btns[cbk].visible = playing
	if lbl_warn != null and not playing:
		lbl_warn.visible = false
	menu_overlay.visible = game.state == "menu"
	end_overlay.visible = game.state == "end"
	pause_lbl.visible = playing and game.paused
	if build_panel.visible != (build_open and playing):
		build_panel.visible = build_open and playing
	# toasts
	var i: int = toasts.size() - 1
	while i >= 0:
		toasts[i]["t"] = float(toasts[i]["t"]) - delta
		var l: Label = toasts[i]["lbl"]
		if is_instance_valid(l):
			l.modulate.a = clampf(float(toasts[i]["t"]) / 0.9, 0.0, 1.0)
		if float(toasts[i]["t"]) <= 0.0:
			if is_instance_valid(l):
				l.queue_free()
			toasts.remove_at(i)
		i -= 1
	if not playing:
		return
	if _t >= 0.2:
		_t = 0.0
		_refresh_top()
		_refresh_build_buttons()
		_refresh_order_buttons()
		lbl_mode.text = _mode_text()
	sel_panel.queue_redraw()
	minimap.queue_redraw()


func _mode_text() -> String:
	if game.mode == "":
		return "Tap / right-click = MOVE  ·  A = ATTACK / FIRE  ·  Q/E or < > rotate"
	match game.mode:
		"attack_move":
			return "MODE: ATTACK / FIRE MISSION — tap target area · HE (V) torches forest (right-click cancels)"
		"pontoon":
			return "MODE: PONTOON — drag across water"
		"mines":
			return "MODE: MINES — tap the ground"
		"demine":
			return "MODE: DEMINE — tap a known mine"
		"move":
			return "MODE: MOVE — tap destination"
		"trench":
			return "MODE: TRENCH — drag a line across the ground"
		"rail":
			return "MODE: RAIL — drag a line to HQ station"
		"bridge":
			return "MODE: BRIDGE — drag across water"
		"demolish":
			return "MODE: DEMOLISH — drag across a bridge"
		"depot", "bunker", "techlab", "aidpost", "training", "power_plant", "substation", "comms_tower", "water_works", "pow_camp", "airfield":
			return "MODE: " + str(Data.BUILDINGS[game.mode]["name"]).to_upper() + " — tap a free spot"
	return ""


func _refresh_top() -> void:
	var pool: Dictionary = game.pools[0]
	var rates: Dictionary = {"fuel": 0.0, "ammo": 0.0, "men": 0.0, "cash": 0.0, "research": 0.0, "food": 0.0}
	for b in game.world.buildings:
		if b.alive and b.team == 0:
			var inc: Dictionary = b.def.get("income", {})
			for k in inc.keys():
				rates[k] = float(rates.get(k, 0.0)) + float(inc[k])
	lbl_fuel.text = "FUEL %d  +%.1f/s" % [int(pool["fuel"]), float(rates["fuel"])]
	lbl_ammo.text = "AMMO %d  +%.1f/s" % [int(pool["ammo"]), float(rates["ammo"])]
	lbl_men.text = "MEN %d  +%.1f/s" % [int(pool["men"]), float(rates["men"])]
	lbl_cash.text = "$ %d +%.1f/s" % [int(pool.get("cash", 0.0)), float(rates.get("cash", 0.0))]
	lbl_res.text = "RES %d +%.1f/s" % [int(pool.get("research", 0.0)), float(rates.get("research", 0.0))]
	var count: int = 0
	for u in game.units:
		if u.alive and u.team == 0:
			count += 1
	lbl_cap.text = "UNITS %d/%d" % [count, Data.unit_cap()]
	var oc: Dictionary = game.objective_control()
	if game.mission == "mission_stand":
		var left: int = maxi(0, 300 - int(game.time_s))
		lbl_vp.text = "HOLD %d:%02d" % [int(left / 60), left % 60]
	elif game.mission == "mission_town":
		var hn: int = 0
		var h0: int = 0
		for b in game.world.buildings:
			if b.alive and b.kind == "house" and b.town_id == 0:
				hn += 1
				if b.team == 0:
					h0 += 1
		lbl_vp.text = "ALDENHOF %d/%d  VP %d:%d  G %d:%d" % [h0, hn, int(float(game.vp[0])), int(float(game.vp[1])), int(oc[0]), int(oc[1])]
	elif game.mission == "mission_river":
		lbl_vp.text = "VP %d:%.0f/%.0f  ZONES %d:%d" % [int(float(game.vp[0])), float(game.vp[1]), float(game.vp_win_value), int(oc[0]), int(oc[1])]
	else:
		lbl_vp.text = "VP %d:%d  ZONES %d:%d" % [int(float(game.vp[0])), int(float(game.vp[1])), int(oc[0]), int(oc[1])]
	var ts: int = int(game.time_s)
	lbl_time.text = "%02d:%02d" % [int(ts / 60), ts % 60]
	if lbl_warn != null:
		var ocw: Dictionary = game.objective_control()
		var wz0: int = int(ocw[0])
		var wz1: int = int(ocw[1])
		if wz1 > wz0 and float(game.vp[1]) > float(game.vp[0]) + 3.0:
			lbl_warn.text = "OPFOR HOLDS %d ZONES  (%d:%d VP) — capture zones to stop their score!" % [wz1, int(float(game.vp[0])), int(float(game.vp[1]))]
			lbl_warn.visible = true
		else:
			lbl_warn.visible = false


func _on_state_changed() -> void:
	if game.state == "end":
		if game.winner == 0:
			lbl_end_title.text = "VICTORY"
			lbl_end_title.add_theme_color_override("font_color", Color(0.55, 0.95, 0.65))
		else:
			lbl_end_title.text = "DEFEAT"
			lbl_end_title.add_theme_color_override("font_color", Color(1.0, 0.45, 0.38))
		var ts: int = int(game.time_s)
		lbl_end_stats.text = "Time %02d:%02d   ·   Enemy units destroyed: %d   ·   Units lost: %d   ·   Units built: %d" % [
			int(ts / 60), ts % 60, int(game.stats["kills"][0]), int(game.stats["lost"][0]), int(game.stats["built"][0])
			]
		if lbl_end_reason != null:
			lbl_end_reason.text = str(game.end_reason)
		build_open = false

func _buildCamButtons() -> void:
	var defs: Array = [["rot_l", "<", -170.0, -126.0], ["rot_r", ">", -124.0, -80.0], ["zin", "+", -78.0, -44.0], ["zout", "-", -42.0, -8.0]]
	for d in defs:
		var b := Button.new()
		b.text = str(d[1])
		_style_btn(b)
		b.focus_mode = Control.FOCUS_NONE
		b.anchor_left = 1.0
		b.anchor_right = 1.0
		b.anchor_top = 1.0
		b.anchor_bottom = 1.0
		b.offset_left = float(d[2])
		b.offset_right = float(d[3])
		b.offset_top = -156.0
		b.offset_bottom = -120.0
		b.add_theme_font_size_override("font_size", 16)
		var id: String = str(d[0])
		b.pressed.connect(_on_cam_btn.bind(id))
		_root.add_child(b)
		cam_btns[id] = b
	lbl_warn = _lbl("", 13, Color(1.0, 0.72, 0.45))
	lbl_warn.anchor_left = 0.5
	lbl_warn.anchor_right = 0.5
	lbl_warn.offset_left = -320.0
	lbl_warn.offset_right = 320.0
	lbl_warn.offset_top = 46.0
	lbl_warn.offset_bottom = 68.0
	lbl_warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_warn.add_theme_constant_override("outline_size", 5)
	lbl_warn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	lbl_warn.visible = false
	_root.add_child(lbl_warn)


func _on_cam_btn(id: String) -> void:
	if game == null:
		return
	match id:
		"rot_l":
			game.rotate_camera(-45.0)
		"rot_r":
			game.rotate_camera(45.0)
		"zin":
			game.zoom_camera(1.18)
		"zout":
			game.zoom_camera(0.85)
