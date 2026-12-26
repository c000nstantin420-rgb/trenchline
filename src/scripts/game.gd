extends Node2D
const EventBusScript = preload("res://scripts/event_bus.gd")
const TechScript = preload("res://scripts/tech.gd")
const TerrainScript = preload("res://scripts/terrain.gd")
const CommsScript = preload("res://scripts/comms.gd")
const AutomationScript = preload("res://scripts/automation.gd")
const IntelScript = preload("res://scripts/intel.gd")
const LinksScript = preload("res://scripts/links.gd")
const PeopleScript = preload("res://scripts/people.gd")
const LogisticsScript = preload("res://scripts/logistics.gd")
const CiviliansScript = preload("res://scripts/civilians.gd")
const AgentsScript = preload("res://scripts/agents.gd")
const InfraScript = preload("res://scripts/infra.gd")
const PrisonersScript = preload("res://scripts/prisoners.gd")
const AirScript = preload("res://scripts/air.gd")
const Combat2Script = preload("res://scripts/combat2.gd")
const SquadAIScript = preload("res://scripts/squad_ai.gd")
const GiantScript = preload("res://scripts/giant.gd")
const SaveScript = preload("res://scripts/save.gd")
## Game.gd — root controller: simulation, combat, logistics, camera, input.

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")
const WorldScript = preload("res://scripts/world.gd")
const FogScript = preload("res://scripts/fog.gd")
const UnitScript = preload("res://scripts/unit.gd")
const FxScript = preload("res://scripts/fx.gd")
const AudioScript = preload("res://scripts/audio.gd")
const AiScript = preload("res://scripts/ai.gd")
const HudScript = preload("res://scripts/hud.gd")
const SoldierLayerScript = preload("res://scripts/soldier_layer.gd")
const View3dScript = preload("res://scripts/view3d.gd")

const SIM_DT := 1.0 / 30.0
const TS := 32

static var auto_start := false

var world = null
var fog = null
var fx = null
var audio = null
var hud = null
var camera: Camera2D = null
var ai = null

var units: Array = []
var soldiers: Array = []
var _sgrid: Dictionary = {}
var _sgrid_t: float = 0.0
var nades_fly: Array = []
var pools: Array = []
var prod_queue: Array = [[], []]
var prod_timer: Array = [0.0, 0.0]
var projectiles: Array = []
var arty_shells: Array = []

var state: String = "menu"
var paused: bool = false
var manual_sim: bool = false
var sim_speed: float = 1.0
var sim_ticks: int = 0
var time_s: float = 0.0
var winner: int = -1
var vp: Array = [0.0, 0.0]
var _vp_acc: float = 0.0
var _town_ctl_last: Dictionary = {}
var stats: Dictionary = {}

# selection & input
var sel: Array = []
var sel_bld = null
var mode: String = ""
var dragging: bool = false
var drag_start: Vector2 = Vector2.ZERO
var drag_now: Vector2 = Vector2.ZERO
var drag_start_px: Vector2 = Vector2.ZERO
var line_start: Vector2i = Vector2i(-1, -1)
var mouse_world: Vector2 = Vector2.ZERO
var groups: Dictionary = {}
var cam_target: Vector2 = Vector2.ZERO
var cam_zoom: float = 1.0
var cam_yaw: float = 0.0
var cam_pitch: float = 50.0
var ai_level: int = int(Data.AI_LEVEL)
var queue_orders: bool = false
var goal_v: Dictionary = {}
var tut_flags: Dictionary = {}
var end_reason: String = ""
var pings: Array = []
var _alert_t: float = -99.0
var _lost_t: float = -99.0
var _auto_gfx: bool = false
var _fps_acc: float = 0.0
var _fps_n: int = 0
var _fps_grace: float = 0.0
var _fps_bad: int = 0
var killfeed: Array = []
var smokes: Array = []
var vp_win_value: float = 100.0
var mission: String = "skirmish"
var last_arty_pos: Vector2 = Vector2.ZERO
var last_arty_time: float = -999.0
var _boot_map: String = "valley"
var _boot_seed: int = 0
var _persist_test: bool = false
var _last_click_ms: int = 0
var _last_click_kind: String = ""
var gfx_quality: int = 1
var _pontoon_acc: float = 0.0
var _shake: float = 0.0
var _acc: float = 0.0
var _supply_acc: float = 0.0
var _link_acc: float = 0.0
var _vis_acc: float = 0.0
var _no_spotter_t: float = 0.0
var _mine_acc: float = 0.0
var _rng := RandomNumberGenerator.new()
var _touches: Dictionary = {}
var _touch_center: Vector2 = Vector2.ZERO
var _touch_dist: float = 0.0
var _touch_valid: bool = false
var _touch_angle: float = 0.0
var ai_enabled: bool = true
var _menu_help: bool = false
var _web_t: float = 0.0
var view3d = null
var bus = null
var tech = null
var terrain = null
var comms = null
var automation = null
var intel = null
var links = null
var people = null
var logistics = null
var civilians = null
var agents = null
var infra = null
var prisoners = null
var air = null
var combat2 = null
var squad_ai = null
var giant = null
var save_sys = null
var prestige: Array = [0.0, 0.0]
var autosave_test: bool = false
var autosave_enabled: bool = true
var _unit_near: Dictionary = {}
var _lod_t: float = 0.0
var mods: Dictionary = {}
var _qa_mode: bool = false
var _qa_t: float = 0.0
var mod_order: Array = []
var drag_now_px: Vector2 = Vector2.ZERO


func _qa_tick(delta: float) -> void:
	if not _qa_mode:
		return
	_qa_t -= delta
	if _qa_t > 0.0:
		return
	_qa_t = 0.35
	var cmd: String = str(JavaScriptBridge.eval("(function(){var c=window.__tl_cmd||'';window.__tl_cmd='';return c;})()", true))
	if cmd != "":
		if cmd == "tac":
			_qa_tac_demo()
		elif cmd == "spot":
			_qa_spot_demo()
		elif cmd == "ew":
			_qa_ew_demo()
		elif cmd == "w4":
			_qa_w4_demo()
		elif cmd == "siege":
			_qa_siege_demo()
		elif cmd == "agency":
			_qa_agency_demo()
		elif cmd == "air":
			_qa_air_demo()
		elif cmd == "airtrans":
			_qa_air_trans_demo()
		elif cmd == "w7":
			_qa_w7_demo()
		else:
			_qa_fire_demo()


func _room_clear_hotkey() -> void:
	if combat2 == null or state != "play":
		return
	var sq = null
	for u in sel:
		if is_instance_valid(u) and u.alive and int(u.team) == 0 and u.role == "inf":
			sq = u
			break
	if sq == null:
		notify("F6: select an infantry squad to clear a building", Color(1.0, 0.75, 0.45))
		return
	var best = null
	var bd: float = 160.0
	for b in world.buildings:
		if b.alive and b.kind == "house":
			var d: float = b.position.distance_to(mouse_world)
			if d < bd:
				bd = d
				best = b
	if best == null:
		bd = 220.0
		for b in world.buildings:
			if b.alive and b.kind == "house":
				var d2: float = b.position.distance_to(sq.position)
				if d2 < bd:
					bd = d2
					best = b
	if best == null:
		notify("No building near the cursor or squad", Color(1.0, 0.75, 0.45))
		return
	if combat2.order_room_clear(sq, best):
		notify("Room clear ordered — building at cursor", Color(1.0, 0.85, 0.5))
	else:
		notify("Cannot clear that building", Color(1.0, 0.65, 0.45))


func _squad_wounded(sq) -> bool:
	if sq == null or not is_instance_valid(sq) or sq.role != "inf":
		return false
	for s in sq.soldiers:
		if s.alive and (float(s.bleeding) > 0.0 or not s.injuries.is_empty()):
			return true
	return false


func _air_hotkey(n: int) -> void:
	if air == null or state != "play" or hud == null:
		return
	var sel_air = null
	var sel_inf = null
	for u in sel:
		if not is_instance_valid(u) or not u.alive or int(u.team) != 0:
			continue
		if u.role == "air" and sel_air == null and str(u.kind) in ["heli_atk", "heli_transport", "jet_strike"]:
			sel_air = u
		elif u.role == "inf":
			sel_inf = u
	var pos: Vector2 = mouse_world
	if pos == Vector2.ZERO:
		pos = cam_target
	match n:
		1:
			if sel_air != null and str(sel_air.kind) in ["heli_atk", "jet_strike"]:
				air.player_launch(0, sel_air, "STRIKE", {"pos": pos})
			else:
				notify("F1: select a helicopter or strike jet, cursor at target", Color(1.0, 0.75, 0.45))
		2:
			if sel_air != null:
				air.player_launch(0, sel_air, "RECON", {"pos": pos})
			else:
				notify("F2: select an aircraft, cursor at recon point", Color(1.0, 0.75, 0.45))
		3:
			if sel_air != null and str(sel_air.kind) == "jet_strike":
				air.player_launch(0, sel_air, "CAP", {"pos": pos})
			else:
				notify("F3: select a Strike Jet, cursor at patrol point", Color(1.0, 0.75, 0.45))
		4:
			var heli = sel_air if (sel_air != null and str(sel_air.kind) == "heli_transport") else null
			if heli == null:
				for u in units:
					if u.alive and int(u.team) == 0 and str(u.kind) == "heli_transport" and air.unit_has_op(u) == null:
						heli = u
						break
			var cargo = sel_inf
			if cargo == null and heli != null:
				var best_d: float = 700.0
				for u in units:
					if u.alive and int(u.team) == 0 and u.role == "inf" and air.unit_has_op(u) == null:
						var d: float = u.position.distance_to(heli.position)
						if d < best_d:
							best_d = d
							cargo = u
			if heli != null and cargo != null:
				air.player_launch(0, heli, "TRANSPORT", {"cargo": cargo, "pos": pos})
			else:
				notify("F4: need an idle Transport Helicopter and infantry squad", Color(1.0, 0.75, 0.45))
		5:
			var heli2 = sel_air if (sel_air != null and str(sel_air.kind) == "heli_transport") else null
			if heli2 == null:
				for u in units:
					if u.alive and int(u.team) == 0 and str(u.kind) == "heli_transport" and air.unit_has_op(u) == null:
						heli2 = u
						break
			var sq = sel_inf if _squad_wounded(sel_inf) else null
			if sq == null and heli2 != null:
				var best_d2: float = 1400.0
				for u in units:
					if u.alive and int(u.team) == 0 and u.role == "inf" and _squad_wounded(u):
						var d2: float = u.position.distance_to(heli2.position)
						if d2 < best_d2:
							best_d2 = d2
							sq = u
			if heli2 != null and sq != null:
				air.player_launch(0, heli2, "EVAC", {"target": sq})
			else:
				notify("F5: need an idle Transport Helicopter and a wounded friendly squad", Color(1.0, 0.75, 0.45))


func _qa_w7_demo() -> void:
	if hud == null:
		return
	if hud.tech_open:
		hud.toggle_tech()
	if hud.tac_open:
		hud.toggle_tac()
	if hud.agency_open:
		hud.toggle_agency()
	if civilians != null:
		while not civilians.pending[0].is_empty():
			civilians.choose_card(int(civilians.pending[0][0]["id"]), "wait")
	var hq = hq_of(0)
	if hq == null:
		return
	var base: Vector2 = world.nearest_free_point(hq.position + Vector2(520.0, 80.0))
	var et = spawn_unit("tank", 1, base)
	et.position = base
	et.heading = 0.0
	var ap: Vector2 = world.nearest_free_point(base + Vector2(-240.0, 0.0))
	var ats = spawn_unit("at", 0, ap)
	ats.position = ap
	ats.heading = 0.0
	fog.compute(self)
	et.order_attack(ats)
	ats.order_attack(et)
	cam_target = base + Vector2(-80.0, 0.0)
	cam_zoom = 1.35
	notify("QA: AT squad hits tank from the rear (x1.8)", Color(0.65, 0.9, 1.0))


func _qa_air_prep() -> Dictionary:
	if hud == null or air == null:
		return {}
	if hud.tech_open:
		hud.toggle_tech()
	if hud.tac_open:
		hud.toggle_tac()
	if hud.agency_open:
		hud.toggle_agency()
	if civilians != null:
		while not civilians.pending[0].is_empty():
			civilians.choose_card(int(civilians.pending[0][0]["id"]), "wait")
	if tech != null:
		tech.done[0]["air_superiority"] = true
	pools[0]["fuel"] = 1200.0
	pools[0]["ammo"] = 1200.0
	pools[0]["cash"] = 1200.0
	pools[0]["men"] = 800.0
	var af = _airfield_b(0)
	if af == null:
		var hq = hq_of(0)
		if hq != null:
			var c0: Vector2i = world.cell_of(hq.position + Vector2(260.0, 80.0))
			for dy in range(-10, 11):
				for dx in range(-10, 11):
					if world.can_place("airfield", c0.x + dx, c0.y + dy):
						af = world.add_building("airfield", c0.x + dx, c0.y + dy, 0)
						break
				if af != null:
					break
	if af == null:
		return {}
	var has_crew: bool = false
	for u in units:
		if u.alive and int(u.team) == 0 and u.role == "inf" and u.position.distance_to(af.position) <= 340.0:
			has_crew = true
			break
	if not has_crew:
		spawn_unit("rifle", 0, world.nearest_free_point(af.position + Vector2(70.0, 70.0)))
	for k in ["heli_atk", "heli_transport", "jet_strike"]:
		var has_k: bool = false
		for u in units:
			if u.alive and int(u.team) == 0 and str(u.kind) == k and u.position.distance_to(af.position) <= 900.0:
				has_k = true
				break
		if not has_k:
			var ku = spawn_unit(k, 0, world.nearest_free_point(af.position + Vector2(-60.0 - 40.0 * float(k.length()), 60.0)))
			ku.order_hold()
	return {"af": af}


func _qa_air_demo() -> void:
	var pr: Dictionary = _qa_air_prep()
	if pr.is_empty():
		return
	var af = pr["af"]
	var w = world
	var tp: Vector2 = w.nearest_free_point(Vector2(clampf(af.position.x + 1050.0, 120.0, Data.map_px().x - 120.0), clampf(af.position.y + 360.0, 120.0, Data.map_px().y - 120.0)))
	var has_t: bool = false
	for u in units:
		if u.alive and int(u.team) == 1 and u.position.distance_to(tp) <= 180.0:
			has_t = true
			break
	if not has_t:
		var tg = spawn_unit("truck", 1, tp)
		tg.position = tp
		var tgi = spawn_unit("rifle", 1, w.nearest_free_point(tp + Vector2(55.0, 25.0)))
		tgi.position = w.nearest_free_point(tp + Vector2(55.0, 25.0))
	for u in units:
		if u.alive and int(u.team) == 0 and str(u.kind) == "heli_atk" and air.unit_has_op(u) == null:
			air.launch(0, u, "STRIKE", {"pos": tp, "follow": true})
			break
	cam_target = af.position
	cam_zoom = 1.2
	notify("QA: attack helicopter strike launched", Color(0.65, 0.9, 1.0))


func _qa_air_trans_demo() -> void:
	var pr: Dictionary = _qa_air_prep()
	if pr.is_empty():
		return
	var af = pr["af"]
	var w = world
	var cdir: Vector2 = (w.center() - af.position).normalized()
	if cdir == Vector2.ZERO:
		cdir = Vector2(1.0, 0.0)
	var dest: Vector2 = w.nearest_free_point(Vector2(clampf(af.position.x + cdir.x * 1300.0, 120.0, Data.map_px().x - 120.0), clampf(af.position.y + cdir.y * 1300.0, 120.0, Data.map_px().y - 120.0)))
	var heli = null
	for u in units:
		if u.alive and int(u.team) == 0 and str(u.kind) == "heli_transport" and air.unit_has_op(u) == null:
			heli = u
			break
	if heli == null:
		heli = spawn_unit("heli_transport", 0, w.nearest_free_point(af.position + Vector2(-90.0, 60.0)))
	var cargo = null
	for u in units:
		if u.alive and int(u.team) == 0 and u.role == "inf" and u.position.distance_to(af.position) <= 650.0:
			cargo = u
			break
	if cargo == null:
		cargo = spawn_unit("rifle", 0, w.nearest_free_point(af.position + Vector2(-70.0, 90.0)))
	if air.launch(0, heli, "TRANSPORT", {"cargo": cargo, "pos": dest, "follow": true}).is_empty():
		notify("QA airtrans: " + air.last_error, Color(1.0, 0.6, 0.4))
		return
	cam_target = af.position
	cam_zoom = 1.2
	notify("QA: transport helicopter launched", Color(0.65, 0.9, 1.0))


func _qa_siege_demo() -> void:
	if hud == null or civilians == null:
		return
	if hud.tech_open:
		hud.toggle_tech()
	if hud.tac_open:
		hud.toggle_tac()
	if hud.agency_open:
		hud.toggle_agency()
	if civilians.cities.size() > 0 and not civilians.cities[0]["siege"] and not civilians.cities[0]["capitulated"]:
		civilians.start_siege(0, 0)
	cam_target = civilians.cities[0]["center"]
	notify("QA: siege of %s" % str(civilians.cities[0]["name"]), Color(1.0, 0.8, 0.5))


func _qa_agency_demo() -> void:
	if hud == null or agents == null:
		return
	if hud.tech_open:
		hud.toggle_tech()
	if hud.tac_open:
		hud.toggle_tac()
	if civilians != null:
		while not civilians.pending[0].is_empty():
			civilians.choose_card(int(civilians.pending[0][0]["id"]), "wait")
	if tech != null:
		tech.done[0]["agents"] = true
	var own: Array = agents.agents_of(0)
	if own.is_empty():
		var ag = agents.recruit(0, "civil")
		if not ag.is_empty():
			own = [ag]
	if not own.is_empty() and str(own[0]["state"]) == "idle":
		agents.start_mission(0, "spy", own[0], {})
	if not hud.agency_open:
		hud.toggle_agency()
	hud.agency_panel.queue_redraw()


func _qa_w4_demo() -> void:
	if hud == null:
		return
	if hud.tech_open:
		hud.toggle_tech()
	if hud.tac_open:
		hud.toggle_tac()
	var sq = null
	for u in units:
		if u.alive and u.team == 0 and u.role == "inf":
			sq = u
			break
	if sq == null:
		return
	var wounded = 0
	for sd in sq.soldiers:
		if sd.alive and wounded == 0:
			sd.hp = sd.max_hp * 0.45
			if people != null:
				people.add_injury(sd, "bleed", 1.2)
				people.add_injury(sd, "fracture", 1.0)
			sd.fear = 0.55
			sd.satiety = 0.32
			sd.xp = 1
			sd.stamina = 0.6
			wounded += 1
		elif sd.alive:
			sd.satiety = 0.3
	var hq = hq_of(0)
	if hq != null:
		var placed := false
		for dy in range(-7, 8):
			for dx in range(4, 14):
				var cc: Vector2i = world.cell_of(hq.position) + Vector2i(dx, dy)
				if world.can_place("aidpost", cc.x, cc.y):
					world.add_building("aidpost", cc.x, cc.y, 0)
					placed = true
					break
			if placed:
				break
		var mpos: Vector2 = world.nearest_free_point(sq.position + Vector2(215, 85))
		var md = spawn_unit("medic", 0, mpos)
		md.position = mpos
	sel = [sq]
	if hud != null and hud.sel_panel != null:
		hud.sel_panel.queue_redraw()
	cam_target = sq.position
	notify("QA: wounded squad selected (squad detail)", Color(1.0, 0.8, 0.5))


func _qa_tac_demo() -> void:
	if hud == null:
		return
	if hud.tech_open:
		hud.toggle_tech()
	var e = null
	for u in units:
		if u.alive and u.team == 1:
			e = u
			break
	var tpos: Vector2 = e.position if e != null else cam_target + Vector2(300, 0)
	if e == null:
		e = spawn_unit("tank", 1, world.nearest_free_point(tpos))
	e.set_meta("qa_contact", true)
	var dpos: Vector2 = e.position + Vector2(-240, 80)
	var dr = spawn_unit("recon", 0, dpos)
	dr.position = dpos
	dr.battery = 300.0
	fog.compute(self)
	if intel != null:
		intel.tick(0.6)
	cam_target = e.position
	if not hud.tac_open:
		hud.toggle_tac()
	hud.tac_panel.queue_redraw()


func _qa_spot_demo() -> void:
	if hud != null:
		if hud.tech_open:
			hud.toggle_tech()
		if hud.tac_open:
			hud.toggle_tac()
	var e = null
	for u in units:
		if u.alive and u.team == 1 and u.role != "air":
			e = u
			break
	if e == null:
		e = spawn_unit("tank", 1, world.nearest_free_point(world.center() + Vector2(200, 0)))
	e.hp = minf(e.hp, 70.0)
	var tpos: Vector2 = e.position
	var spot_pos: Vector2 = tpos + Vector2(-250, 90)
	var dr = spawn_unit("recon", 0, spot_pos)
	dr.position = spot_pos
	dr.battery = 300.0
	dr.max_battery = 300.0
	var arty_pos: Vector2 = world.nearest_free_point(tpos + Vector2(-760, 130))
	var how = spawn_unit("howitzer", 0, arty_pos)
	how.position = arty_pos
	how.ammo = 300.0
	how.fuel = 120.0
	how.max_fuel = 120.0
	fog.compute(self)
	if intel != null:
		intel.tick(0.6)
	if links != null:
		links.create_link("spot_for", dr, how, {"range": 1700.0, "cooldown": 2.0})
	cam_target = tpos
	notify("QA: spotter link armed (auto fire)", Color(0.65, 0.9, 1.0))


func _qa_ew_demo() -> void:
	if hud != null:
		if hud.tech_open:
			hud.toggle_tech()
		if hud.tac_open:
			hud.toggle_tac()
	var hq = hq_of(0)
	var jpos: Vector2 = world.nearest_free_point((hq.position if hq != null else cam_target) + Vector2(460, -140))
	var jm = spawn_unit("jammer", 1, jpos)
	jm.position = jpos
	jm.fuel = 200.0
	cam_target = jpos
	notify("QA: enemy jammer deployed nearby", Color(1.0, 0.6, 0.4))


func _qa_fire_demo() -> void:
	if hud != null and hud.tech_open:
		hud.toggle_tech()
	var w = world
	var best := Vector2i(-1, -1)
	var best_d: float = 1e18
	for pass_g in [Data.G_FOREST_DENSE, Data.G_FOREST]:
		for y in range(16, w.MAPH - 16):
			for x in range(16, w.MAPW - 16):
				var i: int = y * w.MAPW + x
				if w.bi[i] == 0 and w.strct[i] == 0 and int(w.ground[i]) == int(pass_g) and w.elev[i] == 0:
					var d: float = Vector2(x, y).distance_squared_to(Vector2(float(w.MAPW) * 0.55, float(w.MAPH) * 0.5))
					if d < best_d:
						best_d = d
						best = Vector2i(x, y)
		if best.x >= 0:
			break
	if best.x < 0:
		return
	var p: Vector2 = w.tile_center(best)
	cam_target = p
	for yy in range(best.y - 8, best.y + 9):
		for xx in range(best.x - 8, best.x + 9):
			if w.in_bounds(xx, yy):
				var ii: int = yy * w.MAPW + xx
				fog.exp0[ii] = 255
				fog.vis0[ii] = 255
	if terrain != null:
		terrain.ignite(p, 110.0)
		terrain.apply_crater(p + Vector2(150.0, 70.0), 34.0)
	notify("QA: terrain fx", Color(1.0, 0.8, 0.4))


func _web_status(delta: float) -> void:
	if not OS.has_feature("web"):
		return
	_web_t -= delta
	if _web_t > 0.0:
		return
	_web_t = 0.5
	var d: Dictionary = {
		"v": "2.0.0", "map": str(Data.MAP_ID), "mw": int(Data.MAPW), "mh": int(Data.MAPH), "state": state, "cash": int(pools[0].get("cash", 0.0)), "research": int(pools[0].get("research", 0.0)), "tech_open": bool(hud != null and hud.tech_open), "tac_open": bool(hud != null and hud.tac_open), "fires": int(terrain.stats()["fires"]) if terrain != null else 0, "scars": int(terrain.stats()["scars"]) if terrain != null else 0, "contacts": int(intel.contacts(0).size()) if intel != null else 0, "alerts": int(intel.alerts_for(0).size()) if intel != null else 0, "links": int(links.links.size()) if links != null else 0, "auto_fires": int(links.auto_fires) if links != null else 0, "jam_events": int(comms.jam_events) if comms != null else 0, "auto_routes": int(logistics.auto_routes) if logistics != null else 0, "cards": int(civilians.pending[0].size()) if civilians != null else 0, "sieges": int(civilians.stats()["sieges"]) if civilians != null else 0, "pows": int(prisoners.pows_held[0]) if prisoners != null else 0, "agents": int(agents.agents_of(0).size()) if agents != null else 0, "blackout": snappedf(float(infra.blackout[0]), 0.01) if infra != null else 0.0, "agency_open": bool(hud != null and hud.agency_open), "air_ops": int(air.ops.size()) if air != null else 0, "air_strikes": int(air.strikes_warned) if air != null else 0, "air_landed": int(air.landed_refueled) if air != null else 0, "air_transports": int(air.transports_done) if air != null else 0, "air_shotdown": int(air.shot_down) if air != null else 0, "room_clears": int(combat2.room_clears_done) if combat2 != null else 0, "floors_collapsed": int(combat2.floors_collapsed) if combat2 != null else 0, "t": snappedf(time_s, 0.1), "units": units.size(), "ui": {"drawer_open": bool(hud != null and hud.drawer != null and hud.drawer.open), "drawer_tab": str(hud.drawer.active_tab) if (hud != null and hud.drawer != null) else "", "onboard_idx": int(hud.onboard_panel.idx) if (hud != null and hud.onboard_panel != null) else -1, "onboard_dismissed": bool(hud != null and hud.onboard_panel != null and hud.onboard_panel.dismissed), "autosave": bool(autosave_enabled), "policies": {"auto_reinforce": str(automation.policy(0, "auto_reinforce")) if automation != null else "", "auto_logistics": str(automation.policy(0, "auto_logistics")) if automation != null else "", "auto_links": str(automation.policy(0, "auto_links")) if automation != null else ""}}, "mission": (mission if state == "play" else str(Data.MODE)), "save": bool(save_sys != null and save_sys.has_save()), "giant": {"quiet": bool(giant != null and giant.quiet), "quiet_time": float(giant.quiet_time) if giant != null else 0.0, "escalation": int(giant.escalation) if giant != null else 0, "light_waves": int(giant.light_waves) if giant != null else 0, "power_attacks": int(giant.power_attacks) if giant != null else 0, "arms0": int(giant.army_counts[0]) if giant != null else 0, "arms1": int(giant.army_counts[1]) if giant != null else 0, "auto_routes": int(logistics.auto_routes) if logistics != null else 0, "caps0": int(giant.capitals_held(0)) if giant != null and giant.active else 0},
		"fps": int(Engine.get_frames_per_second()), "winner": winner,
		"vp0": snappedf(float(vp[0]), 0.1), "vp1": snappedf(float(vp[1]), 0.1),
		"kills0": int(stats.get("kills", [0, 0])[0]), "yaw": cam_yaw, "zoom": cam_zoom, "mode": mode, "sel": sel.size(), "end_reason": end_reason, "vp": [float(vp[0]), float(vp[1])], "zones": _zones_summary(), "tut": tutorial_index(), "prog0": [float(world.zones[0]["prog"]), int(world.zones[0]["prog_team"])] if world.zones.size() > 0 else [], "pools": [int(pools[0]["fuel"]), int(pools[0]["ammo"])],
		"soldiers": soldiers.size(), "view3d": view3d != null, "gfx": gfx_quality, "ai": ai_level,
		"proc_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"prims": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"objs": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"settings": {"map": str(Data.MAP_ID), "seed": int(Data.MAP_SEED), "mode": str(Data.MODE), "res": float(Data.RES_SCALE), "cap": int(Data.CAP_SET), "ai": int(Data.AI_LEVEL), "muted": bool(audio != null and audio.muted)},
		"opt_pos": _opt_positions(),
	}
	JavaScriptBridge.eval("window.__tl = " + JSON.stringify(d) + ";")


func _ready() -> void:
	bus = EventBusScript.new()
	_rng.seed = 555
	_load_settings()
	Data.set_map(Data.MAP_ID)
	_boot_map = Data.MAP_ID
	_boot_seed = Data.MAP_SEED
	camera = Camera2D.new()
	camera.limit_left = 0
	camera.limit_top = 0
	var mpx0: Vector2 = Data.map_px()
	camera.limit_right = int(mpx0.x)
	camera.limit_bottom = int(mpx0.y)
	camera.position_smoothing_enabled = false
	add_child(camera)

	world = WorldScript.new()
	add_child(world)
	world.smokes_ref = smokes
	world.build()
	world.visible = false

	view3d = View3dScript.new()
	view3d.game = self
	add_child(view3d)
	view3d.build_world()

	fx = FxScript.new()
	fx.view = view3d
	fx.game = self
	var fxl := CanvasLayer.new()
	fxl.layer = 0
	add_child(fxl)
	fxl.add_child(fx)

	fog = FogScript.new()
	world.add_child(fog.rect)

	audio = AudioScript.new()
	add_child(audio)
	audio.warm()
	if bool(_settings_muted):
		audio.set_muted(true)

	pools = [Data.POOL_START[0].duplicate(), Data.POOL_START[1].duplicate()]
	stats = {"kills": [0, 0], "built": [0, 0], "lost": [0, 0], "sk": [0, 0]}
	ai_level = clampi(int(Data.AI_LEVEL), 0, 2)
	ai = AiScript.new()
	ai.setup(self, Data.OPFOR)
	_register_mods()
	save_sys = SaveScript.new()
	save_sys.setup(self)

	get_viewport().scaling_3d_scale = clampf(float(Data.RES_SCALE), 0.5, 1.0)
	hud = HudScript.new()
	add_child(hud)
	hud.setup(self)

	var hq = hq_of(Data.NATO)
	if hq != null:
		cam_target = hq.position
	camera.position = cam_target

	if OS.has_feature("web"):
		_qa_mode = bool(JavaScriptBridge.eval("location.search.indexOf('qa=1')>=0", true))
	if auto_start:
		auto_start = false
		start_game()


func _register_mods() -> void:
	tech = TechScript.new()
	register_mod("tech", tech)
	terrain = TerrainScript.new()
	register_mod("terrain", terrain)
	automation = AutomationScript.new()
	register_mod("automation", automation)
	comms = CommsScript.new()
	register_mod("comms", comms)
	intel = IntelScript.new()
	register_mod("intel", intel)
	links = LinksScript.new()
	register_mod("links", links)
	people = PeopleScript.new()
	register_mod("people", people)
	logistics = LogisticsScript.new()
	register_mod("logistics", logistics)
	civilians = CiviliansScript.new()
	register_mod("civilians", civilians)
	agents = AgentsScript.new()
	register_mod("agents", agents)
	infra = InfraScript.new()
	register_mod("infra", infra)
	prisoners = PrisonersScript.new()
	register_mod("prisoners", prisoners)
	air = AirScript.new()
	register_mod("air", air)
	combat2 = Combat2Script.new()
	register_mod("combat2", combat2)
	squad_ai = SquadAIScript.new()
	register_mod("squad_ai", squad_ai)
	giant = GiantScript.new()
	register_mod("giant", giant)


func register_mod(mname: String, m) -> void:
	if m == null:
		return
	if not mods.has(mname):
		mod_order.append(mname)
	mods[mname] = m
	if m.has_method("setup"):
		m.setup(self)


func _tick_mods(dt: float) -> void:
	for mname in mod_order:
		var m = mods.get(mname, null)
		if m != null and m.has_method("tick"):
			m.tick(dt)


func has_airfield(team: int) -> bool:
	return _airfield_b(team) != null


func _airfield_b(team: int):
	for b in world.buildings:
		if b.alive and int(b.team) == team and b.kind == "airfield":
			return b
	return null


func hq_of(team: int):
	for b in world.buildings:
		if b.alive and b.kind == "hq" and b.team == team:
			return b
	return null


func front_point(team: int) -> Vector2:
	var hq = hq_of(team)
	if hq == null:
		return Data.map_center()
	return hq.position.lerp(world.center(), 0.6)


func start_game() -> void:
	if state == "play":
		return
	state = "play"
	paused = false
	time_s = 0.0
	winner = -1
	end_reason = ""
	tut_flags.clear()
	mission = str(Data.MODE)
	vp_win_value = 100.0
	smokes.clear()
	killfeed.clear()
	last_arty_time = -999.0
	var smul: float = float([0.6, 1.0, 1.6][clampi(int(Data.START_RES), 0, 2)])
	pools = [Data.POOL_START[0].duplicate(), Data.POOL_START[1].duplicate()]
	if tech != null:
		tech.reset()
	if terrain != null:
		terrain.reset()
	if automation != null:
		automation.reset()
	if comms != null:
		comms.reset()
	if intel != null:
		intel.reset()
	if links != null:
		links.reset()
	if people != null:
		people.reset()
	if logistics != null:
		logistics.reset()
	if civilians != null:
		civilians.reset()
	if agents != null:
		agents.reset()
	if infra != null:
		infra.reset()
	if prisoners != null:
		prisoners.reset()
	if air != null:
		air.reset()
	if combat2 != null:
		combat2.reset()
	if squad_ai != null:
		squad_ai.reset()
	if giant != null:
		giant.reset()
	prestige = [0.0, 0.0]
	_unit_near.clear()
	_lod_t = 0.0
	for t0 in 2:
		for k0 in pools[t0].keys():
			pools[t0][k0] = float(pools[t0][k0]) * smul
	vp = [0.0, 0.0]
	_vp_acc = 0.0
	soldiers.clear()
	_sgrid.clear()
	_sgrid_t = 0.0
	nades_fly.clear()
	for t in 2:
		prod_queue[t].clear()
		prod_timer[t] = 0.0
	var nato_hq = hq_of(Data.NATO)
	var op_hq = hq_of(Data.OPFOR)
	var pending_txt: String = str(Data.PENDING_SAVE)
	Data.PENDING_SAVE = ""
	if pending_txt != "" and save_sys != null:
		if save_sys.restore(pending_txt):
			if nato_hq != null:
				cam_target = nato_hq.position
			audio.start_music()
			notify("Save loaded — %s continues" % (("Giant Front" if mission == "giant" else str(mission))), Color(0.65, 0.95, 0.75))
			return
	if mission == "giant":
		_apply_scenario(nato_hq, op_hq)
		if nato_hq != null:
			cam_target = nato_hq.position
		if giant != null:
			giant.start_giant(nato_hq, op_hq)
			if nato_hq != null:
				# Open at the own front line so the preconfigured front is visible right away.
				cam_target = giant.front_mid - giant.front_dir * (6.0 * 32.0)
				camera.position = cam_target
				cam_zoom = 1.0
		fog.compute(self)
		audio.start_music()
		notify(_scenario_banner(), Color(0.55, 0.9, 1.0))
		return
	if nato_hq != null:
		_spawn_start(Data.NATO, nato_hq)
		cam_target = nato_hq.position
	if op_hq != null:
		_spawn_start(Data.OPFOR, op_hq)
		if int(ai_level) >= 2:
			# Hard tier: OPFOR opens with a reinforced armoured group
			for k in 2:
				var ek: String = "tank" if k == 0 else "ifv"
				spawn_unit(ek, Data.OPFOR, world.nearest_free_point(op_hq.position + Vector2(-150.0 - 90.0 * k, 120.0 + 50.0 * k)))
		_spawn_vanguard(op_hq, nato_hq)
	_apply_scenario(nato_hq, op_hq)
	fog.compute(self)
	audio.start_music()
	notify(_scenario_banner(), Color(0.55, 0.9, 1.0))


func restart() -> void:
	auto_start = true
	get_tree().reload_current_scene()


func _spawn_start(team: int, hq) -> void:
	var dir: Vector2 = (Data.map_center() - hq.position).normalized()
	var right: Vector2 = dir.rotated(PI * 0.5)
	var roster: Array = ["rifle", "rifle", "engineer", "tank", "ifv", "howitzer", "truck"]
	for i in roster.size():
		var lateral: float = float((i % 3) - 1) * 74.0
		var fwd: float = 190.0 + float(i / 3) * 90.0
		var pos: Vector2 = world.nearest_free_point(hq.position + dir * fwd + right * lateral)
		spawn_unit(str(roster[i]), team, pos)
	# HQ guard detail inside the capture radius so the HQ is not flipped unopposed
	spawn_unit("rifle", team, world.nearest_free_point(hq.position + dir * 62.0 + right * 34.0))


func _scenario_banner() -> String:
	match mission:
		"giant":
			return "GIANT FRONT — quiet phase 120 s; hold the line, build up, then survive the escalation"
		"mission_river":
			return "CROSSING — bridges are few: take 45 victory points or storm the OPFOR HQ"
		"mission_town":
			return "ALDENHOF — clear the town: capture every house (or win by VP / HQ)"
		"mission_stand":
			return "LAST STAND — hold out for 5:00 against OPFOR waves (Hard)"
	return "Battlegroup deployed — take ground, win the victory points or storm the OPFOR HQ"


func _apply_scenario(nato_hq, op_hq) -> void:
	match mission:
		"giant":
			vp_win_value = 100.0
		"mission_river":
			vp_win_value = 45.0
		"mission_town":
			if world.towns.size() > 0:
				var town0: Dictionary = world.towns[0]
				var cx0: float = float(town0.get("cx", 118)) * float(Data.TS)
				var cy0: float = float(town0.get("cy", 100)) * float(Data.TS)
				var hs: Array = town0.get("houses", []).duplicate()
				hs.sort_custom(func(a, b): return a.position.distance_to(Vector2(cx0, cy0)) < b.position.distance_to(Vector2(cx0, cy0)))
				var placed: int = 0
				for h in hs:
					if placed >= 4:
						break
					if not h.alive:
						continue
					var gu = spawn_unit("rifle", Data.OPFOR, world.nearest_free_point(h.position + Vector2(0, 46)))
					if gu != null:
						gu.order_garrison(h)
					placed += 1
		"mission_stand":
			ai_level = 2
			if nato_hq != null:
				var base: Vector2i = world.cell_of(nato_hq.position)
				var nb: int = 0
				for off in [Vector2i(7, -4), Vector2i(6, 4), Vector2i(9, 1)]:
					var c: Vector2i = base + off
					if world.can_place("bunker", c.x, c.y):
						world.add_building("bunker", c.x, c.y, Data.NATO)
						nb += 1
						if nb >= 2:
							break
				for k in 2:
					spawn_unit("engineer", Data.NATO, world.nearest_free_point(nato_hq.position + Vector2(-70 + 50 * k, 72)))


func _load_settings() -> void:
	if DisplayServer.get_name() == "headless" and not _persist_test:
		return
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") != OK:
		# first launch: start on Easy so new players are not rushed
		Data.AI_LEVEL = 0
		Data.set_map(Data.MAP_ID)
		return
	Data.AI_LEVEL = clampi(int(cf.get_value("game", "ai", 0)), 0, 2)
	var mid: String = str(cf.get_value("game", "map", Data.MAP_ID))
	Data.set_map(mid)
	Data.MAP_SEED = int(cf.get_value("game", "seed", Data.MAP_SEED))
	var md: String = str(cf.get_value("game", "mode", Data.MODE))
	if md in Data.MODES:
		Data.MODE = md
	Data.START_RES = clampi(int(cf.get_value("game", "start_res", Data.START_RES)), 0, 2)
	Data.CAP_SET = clampi(int(cf.get_value("game", "cap", Data.CAP_SET)), 20, 120)
	Data.RES_SCALE = clampf(float(cf.get_value("game", "res", Data.RES_SCALE)), 0.5, 1.0)
	_settings_muted = bool(cf.get_value("audio", "muted", false))
	autosave_enabled = bool(cf.get_value("game", "autosave", true))
	if audio != null:
		audio.set_muted(_settings_muted)


var _settings_muted: bool = false


func _save_settings() -> void:
	if not _persist_test and (DisplayServer.get_name() == "headless" or manual_sim):
		return
	var cf := ConfigFile.new()
	cf.set_value("game", "ai", int(Data.AI_LEVEL))
	cf.set_value("game", "map", str(Data.MAP_ID))
	cf.set_value("game", "seed", int(Data.MAP_SEED))
	cf.set_value("game", "mode", str(Data.MODE))
	cf.set_value("game", "start_res", int(Data.START_RES))
	cf.set_value("game", "cap", int(Data.CAP_SET))
	cf.set_value("game", "res", float(Data.RES_SCALE))
	cf.set_value("audio", "muted", bool(audio != null and audio.muted))
	cf.set_value("game", "autosave", bool(autosave_enabled))
	cf.save("user://settings.cfg")


func load_last_save() -> bool:
	if save_sys == null or not save_sys.has_save():
		return false
	var d: Dictionary = save_sys.read_file()
	if d.is_empty():
		return false
	Data.MAP_ID = str(d.get("map", Data.MAP_ID))
	Data.set_map(Data.MAP_ID)
	Data.MAP_SEED = int(d.get("seed", Data.MAP_SEED))
	Data.MODE = str(d.get("mode", "giant"))
	Data.AI_LEVEL = clampi(int(d.get("ai_level", Data.AI_LEVEL)), 0, 2)
	Data.CAP_SET = clampi(int(d.get("cap_set", Data.CAP_SET)), 20, 120)
	Data.PENDING_SAVE = JSON.stringify(d)
	if Data.MAP_ID != _boot_map or Data.MAP_SEED != _boot_seed:
		_save_settings()
		restart()
	else:
		start_game()
	return true


func deploy_pressed() -> void:
	_save_settings()
	if Data.MAP_ID != _boot_map or Data.MAP_SEED != _boot_seed:
		restart()
	else:
		start_game()


func preview_map() -> void:
	if state != "menu":
		return
	world.generate(Data.MAP_ID, Data.MAP_SEED)
	if hud != null:
		hud.refresh_preview()


func _spawn_vanguard(op_hq, nato_hq) -> void:
	if op_hq == null or nato_hq == null:
		return
	var lvl: int = clampi(ai_level, 0, 2)
	# Easy: the vanguard only secures the nearest zone — no early rush on the player base
	if lvl == 0:
		var zt: Vector2 = nato_hq.position
		var bd: float = 1e12
		for z in world.zones:
			if bool(z["key"]):
				continue
			var dz: float = Vector2(z["center"]).distance_to(op_hq.position)
			if dz < bd:
				bd = dz
				zt = Vector2(z["center"])
		var vpos: Vector2 = world.nearest_free_point(op_hq.position.lerp(zt, 0.5))
		var v0 = spawn_unit("rifle", Data.OPFOR, vpos)
		if v0 != null:
			v0.set_meta("vanguard", true)
			v0.order_move(zt + Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-40, 40)), true)
		return
	var n: int = [1, 1, 3][lvl]
	var base: Vector2 = op_hq.position.lerp(nato_hq.position, [0.45, 0.58, 0.62][lvl])
	var dir: Vector2 = (nato_hq.position - op_hq.position).normalized()
	var side: Vector2 = dir.rotated(PI * 0.5)
	for k in n:
		var pos: Vector2 = world.nearest_free_point(base + side * float(k - n / 2) * 70.0)
		var vk: String = "at" if (lvl == 2 and k == n - 1) else "rifle"
		var vu = spawn_unit(vk, Data.OPFOR, pos)
		if vu != null:
			vu.set_meta("vanguard", true)
			vu.order_move(nato_hq.position + Vector2(_rng.randf_range(-120, 120), _rng.randf_range(-120, 120)), true)
	if lvl == 2:
		var tp: Vector2 = world.nearest_free_point(base - dir * 120.0)
		var tu = spawn_unit("tank", Data.OPFOR, tp)
		if tu != null:
			tu.set_meta("vanguard", true)
			tu.order_move(nato_hq.position, true)
		# Hard: one extra squad peels off to seize the neutral key zone early
		var kz: Dictionary = {}
		for z in world.zones:
			if bool(z["key"]) and Vector2(z["center"]).distance_to(op_hq.position) < 5200.0:
				kz = z
				break
		if not kz.is_empty():
			var kpos: Vector2 = world.nearest_free_point(Vector2(kz["center"]))
			var kv = spawn_unit("rifle", Data.OPFOR, world.nearest_free_point(op_hq.position.lerp(kpos, 0.45)))
			if kv != null:
				kv.set_meta("vanguard", true)
				kv.order_move(kpos + Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-40, 40)), true)


func spawn_unit(kind: String, team: int, pos: Vector2):
	var u = UnitScript.new()
	add_child(u)
	u.setup(self, kind, team, pos)
	units.append(u)
	if u.role == "inf" and people != null:
		people.training_on_spawn(u)
	if u.role == "air" and u.kind in ["heli_atk", "heli_transport", "jet_strike"]:
		u.order_hold()
	return u
	if u.role == "inf":
		_build_sgrid()
	return u


# ============================================================ main loop

func _process(delta: float) -> void:
	_camera_update(delta)
	if view3d != null:
		mouse_world = view3d.screen_to_world(get_viewport().get_mouse_position())
	else:
		mouse_world = get_global_mouse_position()
	if state == "play" and not paused and not manual_sim:
		_acc += delta * sim_speed
		var steps: int = 0
		while _acc >= SIM_DT and steps < 4:
			_acc -= SIM_DT
			sim_step(SIM_DT)
			steps += 1
		if steps == 4:
			_acc = 0.0
	elif state == "play" and manual_sim:
		pass
	_update_visibility(delta)
	_update_overlays()
	_qa_tick(delta)
	_web_status(delta)
	# camera shake
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 1.6)
		camera.offset = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * _shake * 14.0
	else:
		camera.offset = Vector2.ZERO
	camera.position = cam_target
	camera.zoom = Vector2(cam_zoom, cam_zoom)


func sim_step(dt: float) -> void:
	time_s += dt
	sim_ticks += 1
	_no_spotter_t = maxf(0.0, _no_spotter_t - dt)
	_sgrid_t -= dt
	if _sgrid_t <= 0.0:
		_sgrid_t = 0.10
		_build_sgrid()
	_lod_t -= dt
	if _lod_t <= 0.0:
		_lod_t = 0.15
		_rebuild_unit_near()
	for u in units.duplicate():
		if not is_instance_valid(u) or not u.alive:
			continue
		var near_enemy: bool = bool(_unit_near.get(u.get_instance_id(), false))
		var lod_ok: bool = u.role in ["inf", "veh", "arty"] and not near_enemy and u.target == null and str(u.order.get("type", "idle")) in ["idle", "hold"]
		if lod_ok:
			u._lod_dt += dt
			if u._lod_dt < 0.21:
				continue
			var ldt: float = u._lod_dt
			u._lod_dt = 0.0
			u.update(ldt)
		else:
			u._lod_dt = 0.0
			u.update(dt)
	if sim_ticks % 3 == 0:
		_separate()
		_soldier_push()
	_update_projectiles(dt)
	_update_arty(dt)
	_update_nades(dt)
	_update_smokes(dt)
	_mine_acc += dt
	if _mine_acc >= 0.25:
		_mine_acc = 0.0
		_update_mine_detection()
	_pontoon_acc += dt
	if _pontoon_acc >= 0.25:
		var pdt: float = _pontoon_acc
		_pontoon_acc = 0.0
		_pontoon_tick(pdt)
	_supply_acc += dt
	if _supply_acc >= 0.25:
		var sdt: float = _supply_acc
		_supply_acc = 0.0
		_supply_tick(sdt)
		_capture_tick(sdt)
		zone_tick(sdt)
	_tick_mods(dt)
	fog.tick(self, dt)
	_link_acc += dt
	if _link_acc >= 1.0:
		_link_acc = 0.0
		recompute_links()
	_prod_tick(dt)
	if ai_enabled:
		ai.update(dt)
	_vp_acc += dt
	if _vp_acc >= 1.0:
		var vdt: float = _vp_acc
		_vp_acc = 0.0
		_vp_step(vdt)
	if not sel.is_empty():
		for su in sel:
			if is_instance_valid(su) and su.alive and su.team == 0:
				tf("sel")
				break
	# prune dead selection
	_clean_sel()


func _rebuild_unit_near() -> void:
	_unit_near.clear()
	var live: Array = []
	for u in units:
		if is_instance_valid(u) and u.alive:
			live.append(u)
	if live.size() > 260:
		# very large battles: treat everything as near so full sim fidelity holds
		for u in live:
			_unit_near[u.get_instance_id()] = true
		return
	for i in live.size():
		var a = live[i]
		for j in range(i + 1, live.size()):
			var b = live[j]
			if int(a.team) == int(b.team):
				continue
			if a.position.distance_squared_to(b.position) <= 1500.0 * 1500.0:
				_unit_near[a.get_instance_id()] = true
				_unit_near[b.get_instance_id()] = true


func _build_sgrid() -> void:
	_sgrid.clear()
	for sd in soldiers:
		if not sd.alive:
			continue
		var mpx: Vector2 = Data.map_px()
		if sd.position.x < 0.0 or sd.position.y < 0.0 or sd.position.x >= mpx.x or sd.position.y >= mpx.y:
			continue
		var k: int = (int(sd.position.x / 256.0) + 64) * 8192 + int(sd.position.y / 256.0) + 64
		if not _sgrid.has(k):
			_sgrid[k] = []
		_sgrid[k].append(sd)


func soldiers_near(pos: Vector2, r: float) -> Array:
	var out: Array = []
	if _sgrid.is_empty():
		return out
	var c0x: int = int((pos.x - r) / 256.0) + 64
	var c1x: int = int((pos.x + r) / 256.0) + 64
	var c0y: int = int((pos.y - r) / 256.0) + 64
	var c1y: int = int((pos.y + r) / 256.0) + 64
	for cy in range(c0y, c1y + 1):
		for cx in range(c0x, c1x + 1):
			var k: int = cx * 8192 + cy
			if _sgrid.has(k):
				out.append_array(_sgrid[k])
	return out


func _soldier_push() -> void:
	if _sgrid.is_empty():
		return
	for sd in soldiers:
		if not sd.alive or sd.squad == null or sd.squad.garrison != null or sd.squad.in_transport != null:
			continue
		for o in soldiers_near(sd.position, 12.0):
			if o == sd or not o.alive or o.squad == null or o.squad.garrison != null:
				continue
			var dv: Vector2 = sd.position - o.position
			var d2: float = dv.length_squared()
			if d2 >= 100.0 or d2 < 0.0001:
				continue
			var dd: float = sqrt(d2)
			var push: float = (10.0 - dd) * 0.25
			var nrm: Vector2 = dv / dd
			var np: Vector2 = sd.position + nrm * push
			if not world.is_solid_cell(world.cell_of(np)):
				sd.position = np


func throw_grenade(src, pos: Vector2) -> void:
	nades_fly.append({"from": src.position, "to": pos, "t": 0.0, "dur": 0.75, "team": src.team})
	if int(src.team) == 0 or _fx_vis(pos) or _fx_vis(src.position):
		fx.arc(src.position, pos, 0.75)
	audio.play("click", src.position, -14.0, 0.6)


func _update_nades(dt: float) -> void:
	var i: int = nades_fly.size() - 1
	while i >= 0:
		var n: Dictionary = nades_fly[i]
		n["t"] = float(n["t"]) + dt
		if float(n["t"]) >= float(n["dur"]):
			nades_fly.remove_at(i)
			explode(n["to"], Data.GRENADE_BLAST, Data.GRENADE_DMG, Data.GRENADE_AP, int(n["team"]), null)
		i -= 1


func throw_smoke(pos: Vector2, r: float = 78.0, dur: float = 14.0, team: int = 0) -> void:
	smokes.append({"pos": pos, "r": r, "t": 0.0, "dur": dur, "team": team})
	audio.play("click", pos, -10.0, 0.7)


func order_selected_smoke() -> void:
	var n: int = 0
	for u in sel:
		if not u.alive or u.role != "inf":
			continue
		for sd in u.soldiers:
			if sd.alive and sd.grenades > 0:
				sd.grenades -= 1
				throw_smoke(u.position + Vector2.from_angle(u.heading) * 46.0, 78.0, 14.0, u.team)
				fx.ring(u.position, 26.0, Color(0.78, 0.8, 0.82, 0.65), 0.4)
				n += 1
				break
	if n > 0:
		audio.play("order", Vector2.ZERO, -8.0)
	else:
		notify("No smoke grenades available (infantry only)", Color(1.0, 0.75, 0.45))


func toggle_ammo_mode() -> void:
	var n: int = 0
	var mode_now: String = ""
	for u in sel:
		if u.alive and u.kind == "tank":
			u.ammo_mode = str({"ap": "he", "he": "heat", "heat": "ap"}.get(u.ammo_mode, "ap"))
			u._ammo_warned = false
			mode_now = u.ammo_mode
			n += 1
	if n > 0:
		var mtxt: String = "AP — anti-armour kinetic"
		if mode_now == "he":
			mtxt = "HE — area blast vs infantry/buildings"
		elif mode_now == "heat":
			mtxt = "HEAT — shaped charge, reactive armour counters it"
		notify("Tank shells: " + mtxt, Color(0.85, 0.9, 1.0))
		audio.play("click", Vector2.ZERO, -10.0)


func mine_trigger(cx: int, cy: int) -> void:
	var i: int = cy * Data.MAPW + cx
	if not world.mines.has(i):
		return
	var mteam: int = int(world.mines[i])
	if not world.remove_mine_at(cx, cy):
		return
	var cp: Vector2 = world.tile_center(Vector2i(cx, cy))
	explode(cp, Data.MINE_BLAST, Data.MINE_DMG, Data.MINE_AP, mteam, null)
	audio.play("explode", cp, 0.0)


func _spot_mine(pos: Vector2, team: int) -> bool:
	for u in units:
		if not u.alive or u.team != team:
			continue
		if u.position.distance_to(pos) <= Data.mine_detect(u.kind, u.role):
			return true
	return false


func _update_mine_detection() -> void:
	if world.mines.is_empty():
		return
	var spotted_player: int = 0
	for i in world.mines.keys():
		var mteam: int = int(world.mines[i])
		var mc := Vector2i(int(i) % Data.MAPW, int(i / Data.MAPW))
		var mpos: Vector2 = world.tile_center(mc)
		if mteam == 0:
			if (int(world.mines_seen.get(i, 0)) & 2) == 0 and _spot_mine(mpos, 1):
				world.mark_mine_seen(int(i), 1)
		else:
			if (int(world.mines_seen.get(i, 0)) & 1) == 0 and _spot_mine(mpos, 0):
				if world.mark_mine_seen(int(i), 0):
					spotted_player += 1
	if spotted_player > 0 and state == "play":
		notify("Enemy minefield spotted — engineers can clear it (N)", Color(1.0, 0.82, 0.45))
		audio.play("alarm", Vector2.ZERO, -12.0)


func _update_smokes(dt: float) -> void:
	var i: int = smokes.size() - 1
	while i >= 0:
		smokes[i]["t"] = float(smokes[i]["t"]) + dt
		if float(smokes[i]["t"]) >= float(smokes[i]["dur"]):
			smokes.remove_at(i)
		i -= 1


func add_kf(txt: String, good: bool) -> void:
	killfeed.append({"txt": txt, "good": good, "t": time_s})
	if killfeed.size() > 6:
		killfeed.pop_front()


func _pontoon_tick(dt: float) -> void:
	for k in world.pontoon_t.keys():
		var nt: float = float(world.pontoon_t[k]) - dt
		world.pontoon_t[k] = nt
		if nt <= 0.0:
			var cx: int = int(k) % Data.MAPW
			var cy: int = int(k) / Data.MAPW
			if world.remove_pontoon(cx, cy):
				_pontoon_collapsed(cx, cy)


func _pontoon_collapsed(cx: int, cy: int) -> void:
	var cp: Vector2 = world.tile_center(Vector2i(cx, cy))
	fx.explosion(cp, 40.0, false)
	audio.play("explode", cp, -6.0)
	fx.smoke(cp, 1.5, 10.0)
	for u in units.duplicate():
		if not u.alive or u.garrison != null or u.in_transport != null or u.role == "air":
			continue
		if world.cell_of(u.position) == Vector2i(cx, cy):
			u.take_damage(90.0, 15.0, cp, "blast", self)
			if u.alive:
				u.position = world.nearest_free_point(cp + Vector2(0, 64))
				u.path = PackedVector2Array()
				u.path_i = 0
	for sd in soldiers.duplicate():
		if sd.alive and sd.squad != null and sd.squad.garrison == null and sd.squad.in_transport == null and world.cell_of(sd.position) == Vector2i(cx, cy):
			sd.take_damage(90.0, 15.0, cp, "blast", self)


func toggle_gfx() -> void:
	gfx_quality = 1 - gfx_quality
	if view3d != null:
		view3d.apply_gfx(gfx_quality)
	notify("Shadows " + ("ON" if gfx_quality > 0 else "OFF"), Color(0.75, 0.9, 1.0))
	_save_settings()


func on_soldier_died(s) -> void:
	stats["sk"][1 - s.team] += 1
	if s.team == 0 or _fx_vis(s.position):
		fx.smoke(s.position, 1.3, 4.5, Color(0.32, 0.1, 0.08, 0.5))
	soldiers.erase(s)


func _vp_step(dt: float) -> void:
	if state != "play":
		return
	if mission == "mission_stand":
		if time_s >= 300.0 and winner < 0:
			end_game(0, "Held out for 5:00")
		return
	if mission == "mission_town" and winner < 0:
		var hn: int = 0
		var h0: int = 0
		for b in world.buildings:
			if b.alive and b.kind == "house" and b.town_id == 0:
				hn += 1
				if b.team == 0:
					h0 += 1
		if hn > 0 and h0 >= hn:
			end_game(0, "ALDENHOF secured")
			return
	# VP: every zone you hold pays out (key zones pay more); +5 VP on capture in _zone_capture
	for z in world.zones:
		var ow: int = int(z["owner"])
		if ow >= 0:
			var rate: float = Data.ZONE_KEY_VP_RATE if bool(z["key"]) else Data.ZONE_VP_RATE
			vp[ow] = minf(vp_win_value, float(vp[ow]) + rate * dt)
	var giant_hold: bool = mission == "giant" and giant != null and giant.active
	if float(vp[0]) >= vp_win_value and winner < 0 and not giant_hold:
		end_game(0, "Reached %d victory points by holding zones" % int(vp_win_value))
	elif float(vp[1]) >= vp_win_value and winner < 0 and not giant_hold:
		end_game(1, "OPFOR reached %d victory points by holding zones" % int(vp_win_value))


func objective_total() -> int:
	return int(float(objective_control()["total"]))


func objective_held(t: int) -> int:
	return int(float(objective_control()[t]))


func objective_control() -> Dictionary:
	var total: float = float(world.zones.size())
	var c0: float = 0.0
	var c1: float = 0.0
	for z in world.zones:
		if int(z["owner"]) == 0:
			c0 += 1.0
		elif int(z["owner"]) == 1:
			c1 += 1.0
	return {"total": total, 0: c0, 1: c1}


func zone_tick(dt: float) -> void:
	if state != "play":
		return
	for z in world.zones:
		var ctr: Vector2 = z["center"]
		var rad: float = float(z["radius"])
		var pres := [false, false]
		var block := [false, false]
		for u in units:
			if not u.alive:
				continue
			var is_in: bool = u.position.distance_to(ctr) <= rad
			if u.garrison != null and is_instance_valid(u.garrison) and u.garrison.position.distance_to(ctr) <= rad:
				is_in = true
			if not is_in:
				continue
			block[u.team] = true
			if u.role == "inf":
				pres[u.team] = true
		var owner_t: int = int(z["owner"])
		var adv: int = -1
		if owner_t >= 0:
			if block[owner_t]:
				adv = -1
			elif pres[1 - owner_t]:
				adv = 1 - owner_t
		else:
			if pres[0] and not block[1]:
				adv = 0
			elif pres[1] and not block[0]:
				adv = 1
		if adv >= 0:
			if int(z["prog_team"]) != adv:
				z["prog_team"] = adv
				z["prog"] = 0.0
			z["prog"] = float(z["prog"]) + dt
			if float(z["prog"]) >= Data.ZONE_CAPTURE_TIME:
				_zone_capture(z, adv)
		else:
			if float(z["prog"]) > 0.0:
				z["prog"] = maxf(0.0, float(z["prog"]) - dt * 2.0)
			if float(z["prog"]) <= 0.0:
				z["prog_team"] = -1


func _zone_capture(z: Dictionary, team: int) -> void:
	z["owner"] = team
	z["prog"] = 0.0
	z["prog_team"] = -1
	vp[team] = minf(vp_win_value, float(vp[team]) + Data.ZONE_CAPTURE_BONUS)
	if team == 0:
		tf("zone")
		notify("ZONE CAPTURED: %s  (+%d VP)" % [str(z["name"]), int(Data.ZONE_CAPTURE_BONUS)], Color(0.55, 0.95, 0.7))
		audio.play("capture", Vector2.ZERO, -3.0)
		add_ping(z["center"], Color(0.5, 0.95, 0.7))
	else:
		notify("OPFOR captured %s — take it back!" % str(z["name"]), Color(1.0, 0.55, 0.45))
		audio.play("alarm", Vector2.ZERO, -4.0)
		add_ping(z["center"], Color(1.0, 0.45, 0.35))


func tf(id: String, v: int = 1) -> void:
	if int(tut_flags.get(id, 0)) < v:
		tut_flags[id] = v


func tutorial_steps() -> Array:
	var ks: int = int(stats["kills"][0])
	return [
		{"id": "sel", "title": "Select your army", "hint": "Drag a box around your units, or tap one", "done": int(tut_flags.get("sel", 0)) >= 1},
		{"id": "move", "title": "Move a squad", "hint": "Select units, then right-click / tap the ground", "done": int(tut_flags.get("move", 0)) >= 1},
		{"id": "zone", "title": "Capture a zone", "hint": "Keep infantry inside a glowing zone ring for 4 s", "done": int(tut_flags.get("zone", 0)) >= 1},
		{"id": "tank", "title": "Build a tank", "hint": "Select your HQ, then BUILD (B) → Tank", "done": int(tut_flags.get("tank", 0)) >= 1},
		{"id": "fire", "title": "Call an artillery strike", "hint": "Select a howitzer → Attack (A) → tap the target", "done": int(tut_flags.get("fire", 0)) >= 1},
		{"id": "kill", "title": "Destroy an enemy unit", "hint": "Attack-move (A) into contact — enemy kills: %d" % ks, "done": ks >= 1},
	]


func tutorial_index() -> int:
	var st: Array = tutorial_steps()
	for i in st.size():
		if not bool(st[i]["done"]):
			return i
	return -1


func _zones_summary() -> Array:
	var out: Array = []
	for z in world.zones:
		out.append({"name": str(z["name"]), "owner": int(z["owner"]), "key": bool(z["key"]), "prog": float(z["prog"]), "prog_team": int(z["prog_team"])})
	return out

func town_controller(ti: int) -> int:
	if ti < 0 or ti >= world.towns.size():
		return -1
	var t: Dictionary = world.towns[ti]
	var h0: int = 0
	var h1: int = 0
	var n: int = 0
	for h in t["houses"]:
		if not is_instance_valid(h) or not h.alive:
			continue
		n += 1
		if h.team == 0:
			h0 += 1
		elif h.team == 1:
			h1 += 1
	if n <= 0:
		return -1
	if h0 * 2 > n and h0 > h1:
		return 0
	if h1 * 2 > n and h1 > h0:
		return 1
	return -1


func unit_visible_to(u, observer_team: int) -> bool:
	if u == null or not is_instance_valid(u) or not u.alive:
		return false
	if u.team == observer_team:
		return true
	if u.get("squad") != null:
		return soldier_visible_to(u, observer_team)
	if u.get("role") == "inf":
		for sd in u.soldiers:
			if soldier_visible_to(sd, observer_team):
				return true
		return false
	if u.get("role") == null and u.get("in_transport") == null:
		return fog.explored_at(observer_team, world.cell_of(u.position))
	if u.in_transport != null:
		return false
	if u.garrison != null:
		var gc: Vector2i = world.cell_of(u.garrison.position)
		return fog.explored_at(observer_team, gc)
	if not fog.visible_pos(observer_team, u.position):
		return false
	if u.get("role") == "air" and str(u.kind) in ["heli_atk", "heli_transport", "jet_strike"]:
		return true
	var concealed: bool = false
	var c: Vector2i = world.cell_of(u.position)
	if bool(u.def.get("stealth", false)) and float(u.reveal_t) <= 0.0:
		concealed = true
	var tground: int = world.ground_at(c.x, c.y)
	if (tground == Data.G_FOREST or tground == Data.G_FOREST_DENSE) and float(u.reveal_t) <= 0.0:
		concealed = true
	if not concealed:
		return true
	for e in units:
		if not e.alive or e.team != observer_team or e.garrison != null or e.in_transport != null:
			continue
		var d: float = e.position.distance_to(u.position)
		if e.role == "air":
			if e.kind == "recon" and d <= Data.DRONE_FOREST_DETECT:
				return true
		elif d <= forest_see_radius(e, tground):
			return true
	return false


func forest_see_radius(observer, target_ground: int) -> float:
	var lim: float = Data.FOREST_SNEAK_SEE
	if target_ground == Data.G_FOREST and observer.get("role") != "air":
		lim = maxf(lim, observer.vision_px() * Data.LIGHT_FOREST_CONCEAL)
	return lim


func soldier_visible_to(s, observer_team: int) -> bool:
	if s == null or not is_instance_valid(s) or not s.alive:
		return false
	if s.team == observer_team:
		return true
	var sq = s.squad
	if sq == null or not sq.alive:
		return false
	if sq.in_transport != null:
		return false
	if sq.garrison != null:
		return fog.explored_at(observer_team, world.cell_of(sq.garrison.position))
	if not fog.visible_pos(observer_team, s.position):
		return false
	var concealed: bool = false
	if bool(sq.def.get("stealth", false)) and float(s.reveal_t) <= 0.0:
		concealed = true
	var c: Vector2i = world.cell_of(s.position)
	var tground2: int = world.ground_at(c.x, c.y)
	if (tground2 == Data.G_FOREST or tground2 == Data.G_FOREST_DENSE) and float(s.reveal_t) <= 0.0:
		concealed = true
	if not concealed:
		return true
	for e in units:
		if not e.alive or e.team != observer_team or e.garrison != null or e.in_transport != null:
			continue
		var d: float = e.position.distance_to(s.position)
		if e.role == "air":
			if e.kind == "recon" and d <= Data.DRONE_FOREST_DETECT:
				return true
		elif d <= forest_see_radius(e, tground2):
			return true
	return false


func _damage_bridges(pos: Vector2, radius: float, dmg: float) -> void:
	var c0: Vector2i = world.cell_of(pos)
	var rt: int = int(radius / 32.0) + 1
	for dy in range(-rt, rt + 1):
		for dx in range(-rt, rt + 1):
			var cx: int = c0.x + dx
			var cy: int = c0.y + dy
			if world.strct_at(cx, cy) != Data.S_BRIDGE:
				continue
			var cd: float = world.tile_center(Vector2i(cx, cy)).distance_to(pos)
			if cd > radius:
				continue
			if world.damage_bridge(cx, cy, dmg * 0.8):
				_bridge_collapsed(cx, cy)


func _bridge_collapsed(cx: int, cy: int) -> void:
	var cp: Vector2 = world.tile_center(Vector2i(cx, cy))
	if _fx_vis(cp):
		fx.explosion(cp, 58.0, true)
		fx.smoke(cp, 2.5, 16.0)
	audio.play("explode_big", cp, 0.0)
	notify("Bridge destroyed!", Color(1.0, 0.8, 0.5))
	for u in units.duplicate():
		if not u.alive or u.garrison != null or u.in_transport != null or u.role == "air":
			continue
		if world.cell_of(u.position) == Vector2i(cx, cy):
			u.take_damage(130.0, 20.0, cp, "blast", self)
			if u.alive:
				u.position = world.nearest_free_point(cp + Vector2(0, 70))
				u.path = PackedVector2Array()
				u.path_i = 0
	for sd in soldiers.duplicate():
		if not sd.alive or sd.squad == null or sd.squad.garrison != null or sd.squad.in_transport != null:
			continue
		if world.cell_of(sd.position) == Vector2i(cx, cy):
			sd.take_damage(130.0, 20.0, cp, "blast", self)
			if sd.alive:
				sd.position = world.nearest_free_point(cp + Vector2(0, 70))


func _separate() -> void:
	var n: int = units.size()
	for i in n:
		var a = units[i]
		if not a.alive or a.garrison != null or a.in_transport != null or a.role == "air" or a.role == "inf":
			continue
		for j in range(i + 1, n):
			var b = units[j]
			if not b.alive or b.garrison != null or b.in_transport != null or b.role == "air" or b.role == "inf":
				continue
			var dv: Vector2 = b.position - a.position
			var min_d: float = (a.radius + b.radius) * 0.9
			var d2: float = dv.length_squared()
			if d2 >= min_d * min_d or d2 < 0.0001:
				continue
			var d: float = sqrt(d2)
			var push: float = (min_d - d) * 0.3
			var nrm: Vector2 = dv / d
			var pa: Vector2 = a.position - nrm * push
			var pb: Vector2 = b.position + nrm * push
			if not world.is_solid_cell(world.cell_of(pa)):
				a.position = pa
			if not world.is_solid_cell(world.cell_of(pb)):
				b.position = pb


# ============================================================ economy & supply

func _supply_tick(dt: float) -> void:
	# income from owned buildings
	for b in world.buildings:
		if not b.alive or b.team < 0:
			continue
		var inc: Dictionary = b.def.get("income", {})
		if inc.is_empty():
			continue
		var pool: Dictionary = pools[b.team]
		var inc_mul: float = 1.0
		if tech != null:
			inc_mul += tech.mod(int(b.team), "income_all")
		if b.state == "damaged":
			inc_mul *= 0.6
		for k in inc.keys():
			pool[k] = minf(Data.CAP, float(pool.get(k, 0.0)) + float(inc[k]) * inc_mul * dt)
	# sources refill from their team pool
	for b in world.buildings:
		if not b.alive or b.team < 0:
			continue
		var is_src: bool = b.source or (b.kind == "depot" and b.linked)
		if not is_src:
			continue
		var pool2: Dictionary = pools[b.team]
		var rate: float = Data.DEPOT_FILL_RATE * dt
		if b.cap_fuel > 0.0 and b.stock_fuel < b.cap_fuel:
			var add_f: float = minf(minf(b.cap_fuel - b.stock_fuel, rate), float(pool2["fuel"]))
			b.stock_fuel += add_f
			pool2["fuel"] = float(pool2["fuel"]) - add_f
		if b.cap_ammo > 0.0 and b.stock_ammo < b.cap_ammo:
			var add_a: float = minf(minf(b.cap_ammo - b.stock_ammo, rate), float(pool2["ammo"]))
			b.stock_ammo += add_a
			pool2["ammo"] = float(pool2["ammo"]) - add_a
	# units top up from any friendly stocked building nearby
	for u in units:
		if not u.alive or u.in_transport != null or u.garrison != null:
			continue
		var need_f: float = u.max_fuel - u.fuel
		var need_a: float = u.max_ammo - u.ammo
		if need_f < 0.05 and need_a < 0.05:
			continue
		if u.role != "air" and u.path_i < u.path.size():
			continue
		var best = null
		var best_d: float = Data.SUPPLY_RADIUS
		for b in world.buildings:
			if not b.alive or b.team != u.team or not b.has_stock():
				continue
			if b.cap_fuel + b.cap_ammo <= 0.0:
				continue
			var d: float = b.dist_to(u.position)
			if d < best_d:
				best_d = d
				best = b
		if best != null:
			u.rearm_t = 0.4
			if u.role == "inf":
				u.resupply_from(best, dt)
				continue
			var rate2: float = Data.UNIT_RESUPPLY_RATE * dt
			var gf: float = minf(minf(need_f, best.stock_fuel), rate2)
			var ga: float = minf(minf(need_a, best.stock_ammo), rate2)
			best.stock_fuel -= gf
			u.fuel += gf
			best.stock_ammo -= ga
			u.ammo += ga
			if u.team == 0 and ga > 0.0 and need_a > 1.0 and need_a <= rate2 + 0.05:
				pass
	# idle trucks hand out supplies directly
	for u in units:
		if u.alive and u.kind == "truck":
			u.supply_nearby(dt)


func recompute_links() -> void:
	var visited: Dictionary = {}
	for t in 2:
		visited.clear()
		var queue: Array = []
		for b in world.buildings:
			if not b.alive or b.team != t:
				continue
			if b.kind == "depot":
				b.linked = false
			var is_src: bool = b.source
			if not is_src:
				continue
			for y in range(b.cy - 1, b.cy + b.h + 1):
				for x in range(b.cx - 1, b.cx + b.w + 1):
					if not world.in_bounds(x, y):
						continue
					var in_foot: bool = x >= b.cx and x < b.cx + b.w and y >= b.cy and y < b.cy + b.h
					if in_foot:
						continue
					if world.strct_at(x, y) == Data.S_RAIL:
						var key: int = y * Data.MAPW + x
						if not visited.has(key):
							visited[key] = true
							queue.append(Vector2i(x, y))
		var qi: int = 0
		while qi < queue.size():
			var c: Vector2i = queue[qi]
			qi += 1
			for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nc := Vector2i(c.x + dv.x, c.y + dv.y)
				if not world.in_bounds(nc.x, nc.y):
					continue
				if world.strct_at(nc.x, nc.y) != Data.S_RAIL:
					continue
				var key2: int = nc.y * Data.MAPW + nc.x
				if visited.has(key2):
					continue
				visited[key2] = true
				queue.append(nc)
		if visited.is_empty():
			continue
		for b in world.buildings:
			if not b.alive or b.team != t or b.kind != "depot":
				continue
			var hit: bool = false
			for y in range(b.cy - 1, b.cy + b.h + 1):
				for x in range(b.cx - 1, b.cx + b.w + 1):
					if not world.in_bounds(x, y):
						continue
					var in_foot: bool = x >= b.cx and x < b.cx + b.w and y >= b.cy and y < b.cy + b.h
					if in_foot:
						continue
					if visited.has(y * Data.MAPW + x):
						hit = true
			if hit != b.linked:
				b.linked = hit
				if b.team == 0:
					notify(("Rail link established — " if hit else "Rail link lost — ") + b.display_name(), Color(0.7, 0.9, 0.6))


func _prod_tick(dt: float) -> void:
	for t in 2:
		var q: Array = prod_queue[t]
		if q.is_empty():
			continue
		var pm: float = infra.prod_mult(t) if infra != null else 1.0
		prod_timer[t] = float(prod_timer[t]) + dt * pm
		var id: String = str(q[0])
		if float(prod_timer[t]) >= float(Data.UNITS[id]["time"]):
			prod_timer[t] = 0.0
			q.pop_front()
			if q.is_empty():
				prod_timer[t] = 0.0
			var hq = hq_of(t)
			var pos: Vector2 = Data.map_center()
			if bool(Data.UNITS[id].get("airfield", false)):
				var af = _airfield_b(t)
				if af != null:
					pos = world.nearest_free_point(af.position + Vector2(_rng.randf_range(-70.0, 70.0), _rng.randf_range(50.0, 90.0)))
			if hq != null and pos == Data.map_center():
				var dir: Vector2 = (Data.map_center() - hq.position).normalized()
				pos = world.nearest_free_point(hq.position + dir * float(_rng.randf_range(150.0, 230.0)) + dir.rotated(PI * 0.5) * float(_rng.randf_range(-90.0, 90.0)))
			var u = spawn_unit(id, t, pos)
			stats["built"][t] += 1
			if t == 0 and id == "tank":
				tf("tank")
			if t == 0:
				notify(str(Data.UNITS[id]["name"]) + " ready", Color(0.6, 0.9, 1.0))
				audio.play("capture", Vector2.ZERO, -6.0)
				if u.kind in ["rifle", "tank", "ifv", "engineer"]:
					u.order_move(world.nearest_free_point(pos + (Data.map_center() - hq.position).normalized() * 120.0))


func queue_build(team: int, id: String, silent: bool = false) -> bool:
	if state != "play":
		return false
	if not Data.UNITS.has(id):
		return false
	var q: Array = prod_queue[team]
	var count: int = 0
	for u in units:
		if u.alive and u.team == team:
			count += 1
	if count + q.size() >= Data.unit_cap():
		if not silent and team == 0:
			notify("Unit cap reached (%d)" % Data.unit_cap(), Color(1, 0.75, 0.4))
		return false
	if bool(Data.UNITS[id].get("airfield", false)) and not has_airfield(team):
		if not silent and team == 0:
			notify("Requires an Airfield (engineer build: , key)", Color(1.0, 0.7, 0.45))
		return false
	var need_tech: String = str(Data.UNITS[id].get("tech", ""))
	if need_tech != "" and tech != null and not tech.has(team, need_tech):
		if not silent and team == 0:
			notify("Requires tech: " + need_tech.capitalize(), Color(1.0, 0.7, 0.45))
		return false
	var pool: Dictionary = pools[team]
	var cost: Dictionary = Data.UNITS[id]["cost"]
	if not Data.pool_ok(pool, cost):
		if not silent and team == 0:
			notify("Not enough resources for " + str(Data.UNITS[id]["name"]), Color(1, 0.6, 0.4))
			audio.play("alarm", Vector2.ZERO, -10.0)
		return false
	Data.pool_pay(pool, cost)
	q.append(id)
	if team == 0:
		audio.play("click", Vector2.ZERO, -6.0)
	return true


func prod_progress(team: int) -> Array:
	var out: Array = []
	var q: Array = prod_queue[team]
	if q.is_empty():
		return out
	var first: String = str(q[0])
	var total: float = float(Data.UNITS[first]["time"])
	out.append({"id": first, "frac": clampf(float(prod_timer[team]) / maxf(total, 0.01), 0.0, 1.0)})
	for i in range(1, q.size()):
		out.append({"id": str(q[i]), "frac": 0.0})
	return out


func charge_job(team: int, job: String, bkind: String) -> bool:
	var pool: Dictionary = pools[team]
	if job == "build":
		var bdef: Dictionary = Data.BUILDINGS.get(bkind, {})
		var cost: Dictionary = bdef.get("cost", {})
		if not Data.pool_ok(pool, cost):
			return false
		Data.pool_pay(pool, cost)
		return true
	var jd: Dictionary = Data.ENG_JOBS.get(job, {})
	var ammo_cost: float = float(jd.get("ammo", 0.0))
	if ammo_cost > 0.0:
		if float(pool["ammo"]) < ammo_cost:
			return false
		pool["ammo"] = float(pool["ammo"]) - ammo_cost
	return true


func work_cell_ok(job: String, c: Vector2i, team_for_known: int = 0) -> bool:
	if not world.in_bounds(c.x, c.y):
		return false
	if world.building_at(c) != null:
		return false
	var g: int = world.ground_at(c.x, c.y)
	var s: int = world.strct_at(c.x, c.y)
	match job:
		"trench", "rail":
			return s == Data.S_NONE and g != Data.G_WATER
		"bridge":
			return g == Data.G_WATER and s != Data.S_BRIDGE and s != Data.S_PONTOON
		"pontoon":
			return g == Data.G_WATER and s == Data.S_NONE
		"mines":
			return s == Data.S_NONE and g != Data.G_WATER and not world.mines.has(c.y * Data.MAPW + c.x)
		"demine":
			var mi: int = c.y * Data.MAPW + c.x
			return world.mines.has(mi) and world.mine_known(mi, team_for_known)
		"demolish":
			return s == Data.S_BRIDGE
	return false


func finish_work(u, job: String, c: Vector2i) -> void:
	var ok: bool = false
	match job:
		"trench":
			ok = world.set_trench(c.x, c.y)
			if ok:
				if (u != null and u.team == 0) or _fx_vis(world.tile_center(c)):
					fx.smoke(world.tile_center(c), 0.8, 6.0, Color(0.42, 0.36, 0.26, 0.5))
				if u != null and u.team == 0:
					goal_v["trench"] = int(goal_v.get("trench", 0)) + 1
		"rail":
			ok = world.set_rail(c.x, c.y)
		"bridge":
			ok = world.set_bridge(c.x, c.y)
		"pontoon":
			ok = world.set_pontoon(c.x, c.y, u.team)
		"mines":
			ok = world.add_mine(c.x, c.y, u.team)
		"demine":
			ok = world.remove_mine_at(c.x, c.y)
		"demolish":
			if world.collapse_bridge(c.x, c.y):
				_bridge_collapsed(c.x, c.y)
			return
	if ok and job != "trench":
		audio.play("build", world.tile_center(c), -4.0)


func finish_build(u, bkind: String, c: Vector2i) -> void:
	if not world.can_place(bkind, c.x, c.y):
		if u.team == 0:
			notify("No space to build " + str(Data.BUILDINGS.get(bkind, {}).get("name", bkind)), Color(1, 0.6, 0.4))
		return
	var b = world.add_building(bkind, c.x, c.y, u.team)
	audio.play("build", b.position, 0.0)
	if u.team == 0 or _fx_vis(b.position):
		fx.smoke(b.position, 1.2, 14.0)
	if u.team == 0:
		notify(str(b.display_name()) + " built", Color(0.7, 0.95, 0.7))
	recompute_links()


# ============================================================ combat

func _target_point(t) -> Vector2:
	return t.position


func fire_bullet(src, t, w: Dictionary, _i: int) -> void:
	if t == null or not is_instance_valid(t) or not t.alive:
		return
	var is_sol: bool = src.get("wclass") != null
	var reach: float = src.radius * (1.4 if is_sol else 0.9)
	var from: Vector2 = src.position + Vector2.from_angle(src.turret_a if src.has_turret else src.heading) * reach
	var to: Vector2 = _target_point(t)
	var dist: float = from.distance_to(to)
	var falloff: float = clampf(1.45 - dist / maxf(float(w.get("range", 200.0)), 1.0), 0.55, 1.0)
	var dmg: float = float(w.get("dmg", 5.0)) * falloff
	if tech != null and str(t.get("role")) in ["veh", "arty"]:
		dmg *= 1.0 + tech.mod(int(src.team), "dmg_veh")
	if src.role == "inf":
		var sc: Vector2i = src.cell()
		if world.ground_at(sc.x, sc.y) == Data.G_TOWN:
			dmg *= Data.TOWN_INF_DMG
	if src.get("suppress") != null and float(src.suppress) > 0.5:
		dmg *= 0.55
	var hit: Vector2 = to + Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-6, 6))
	var bvis: bool = int(src.team) == 0 or _fx_vis(from) or _fx_vis(hit)
	if bvis and randf() < 0.7:
		fx.tracer(from, hit, Color(1.0, 0.88, 0.5), 1.5)
	if bvis and randf() < 0.35:
		fx.tracer(from, hit.lerp(from, 0.35), Color(1.0, 0.78, 0.4), 1.2)
	var applied_b: float = t.take_damage(dmg, float(w.get("ap", 1.0)), src.position, "direct", self)
	if int(src.team) == 0 and applied_b > 0.4 and not is_sol:
		fx.ring(to, 8.0, Color(1, 1, 1, 0.9), 0.12)
	var snd: String = ""
	if is_sol:
		snd = str(w.get("sound", "rifle"))
	elif src.kind in ["ifv", "aa", "tank"]:
		snd = "mg"
	else:
		snd = "rifle"
	if snd == "mg":
		audio.play("mg", from, -16.0 if is_sol else -12.0, _rng.randf_range(0.92, 1.08))
	else:
		audio.play("rifle", from, -12.0 if is_sol else -10.0, _rng.randf_range(0.9, 1.12))


func fire_shell(src, t, w: Dictionary) -> void:
	if t == null or not is_instance_valid(t):
		return
	var from: Vector2 = src.position + Vector2.from_angle(src.turret_a if src.has_turret else src.heading) * (src.radius * 1.1)
	projectiles.append({
		"pos": from, "prev": from, "last_pos": t.position, "target": t,
		"speed": float(w.get("travel", 600.0)), "dmg": float(w.get("dmg", 60.0)),
		"ap": float(w.get("ap", 30.0)), "blast": float(w.get("blast", 0.0)),
		"team": src.team, "src_pos": src.position, "kind": str(w.get("kind", "shell")),
		"src_kind": src.kind, "ammo_type": str(w.get("ammo_type", "ap")),
	})
	if str(w.get("kind", "shell")) == "atgm":
		audio.play("missile", from, -4.0, _rng.randf_range(0.95, 1.06))
	else:
		audio.play("cannon", from, -3.0, _rng.randf_range(0.94, 1.05))
	if int(src.team) == 0 or _fx_vis(from):
		fx.smoke(from, 0.5, 6.0, Color(0.7, 0.68, 0.62, 0.5))


func fire_arty(src, pos: Vector2, w: Dictionary) -> void:
	var salvo: int = int(w.get("salvo", 1))
	var delay: float = float(w.get("salvo_delay", 0.0))
	var spread: float = float(w.get("salvo_spread", 0.0))
	var from: Vector2 = src.position
	var speed: float = float(w.get("travel", 520.0))
	for n in salvo:
		var aim: Vector2 = pos
		if spread > 0.0 or salvo > 1:
			var ang: float = _rng.randf_range(0.0, TAU)
			var off: float = _rng.randf_range(0.0, spread)
			aim += Vector2.from_angle(ang) * off
		var dur: float = from.distance_to(aim) / speed + 0.2 + float(n) * delay
		arty_shells.append({
			"from": from, "to": aim, "t": -float(n) * delay, "dur": dur,
			"dmg": float(w.get("dmg", 100.0)), "ap": float(w.get("ap", 40.0)),
			"blast": float(w.get("blast", 80.0)), "team": src.team, "warned": false,
		})
		if int(src.team) == 0 or _fx_vis(from) or _fx_vis(aim):
			fx.arc(from, aim, dur)
	if int(src.team) == 0:
		last_arty_pos = src.position
		last_arty_time = time_s
	audio.play("cannon", from, 2.0, _rng.randf_range(0.9, 1.0))


func _update_projectiles(dt: float) -> void:
	var i: int = projectiles.size() - 1
	while i >= 0:
		var p: Dictionary = projectiles[i]
		var tg = p.get("target", null)
		var tp: Vector2 = p["last_pos"]
		if tg != null and is_instance_valid(tg) and tg.alive:
			tp = tg.position
			p["last_pos"] = tp
		var pos: Vector2 = p["pos"]
		var dv: Vector2 = tp - pos
		var d: float = dv.length()
		var step: float = float(p["speed"]) * dt
		var npos: Vector2 = pos + (dv / maxf(d, 0.001)) * minf(step, d)
		if int(p.get("team", 0)) == 0 or _fx_vis(npos) or _fx_vis(p["prev"]):
			fx.tracer(p["prev"], npos, Color(1.0, 0.62, 0.25), 2.6)
		p["prev"] = npos
		p["pos"] = npos
		if d <= maxf(step, 13.0):
			projectiles.remove_at(i)
			_impact_shell(p)
		i -= 1


func _impact_shell(p: Dictionary) -> void:
	var pos: Vector2 = p["pos"]
	var tg = p.get("target", null)
	var direct: bool = false
	if tg != null and is_instance_valid(tg) and tg.alive:
		var r: float = 24.0
		if tg.get("role") != null:
			r += tg.radius
		if tg.position.distance_to(pos) <= r:
			direct = true
			var applied: float = tg.take_damage(float(p["dmg"]), float(p["ap"]), p["src_pos"], "direct", self, str(p.get("ammo_type", "ap")))
			if int(p.get("team", 0)) == 0 and applied > 0.0:
				fx.ring(pos, 9.0, Color(1, 1, 1, 0.9), 0.14)
			if applied <= 0.0:
				if int(p.get("team", 0)) == 0 or _fx_vis(pos):
					fx.ring(pos, 10.0, Color(1, 0.95, 0.8), 0.25)
				audio.play("mg", pos, -6.0, 1.4)
			if int(p.get("team", 0)) == 0 or _fx_vis(pos):
				fx.explosion(pos, 26.0, false)
			audio.play("explode", pos, -6.0)
	if not direct:
		if float(p["blast"]) > 0.0:
			explode(pos, float(p["blast"]), float(p["dmg"]) * 0.5, float(p["ap"]), int(p["team"]), tg if direct else null)
		else:
			if int(p.get("team", 0)) == 0 or _fx_vis(pos):
				fx.smoke(pos, 0.7, 6.0, Color(0.45, 0.4, 0.33, 0.55))
			audio.play("dig", pos, -8.0)
			world.add_scorch_at(pos)
	elif float(p["blast"]) > 0.0:
		explode(pos, float(p["blast"]), float(p["dmg"]) * 0.45, float(p["ap"]), int(p["team"]), tg)


func _update_arty(dt: float) -> void:
	var i: int = arty_shells.size() - 1
	while i >= 0:
		var s: Dictionary = arty_shells[i]
		s["t"] = float(s["t"]) + dt
		var t: float = float(s["t"])
		var dur: float = float(s["dur"])
		if not bool(s["warned"]) and t >= dur - 0.9 and t >= 0.0:
			s["warned"] = true
			audio.play("incoming", s["to"], 2.0, _rng.randf_range(0.9, 1.1))
		if t >= dur:
			arty_shells.remove_at(i)
			var aim: Vector2 = s["to"]
			var team: int = int(s["team"])
			var spot_ok: bool = fog.visible_pos(team, aim)
			if not spot_ok:
				var ang: float = _rng.randf_range(0.0, TAU)
				aim += Vector2.from_angle(ang) * _rng.randf_range(60.0, 190.0)
				if team == 0 and _no_spotter_t <= 0.0:
					_no_spotter_t = 6.0
					notify("No spotter on target — shell scattered", Color(1.0, 0.8, 0.5))
			explode(aim, float(s["blast"]), float(s["dmg"]), float(s["ap"]), team, null)
			if links != null:
				links.on_arty_impact(1 - team, aim, s.get("from", Vector2.ZERO))
		i -= 1


func kamikaze_explode(u, w: Dictionary) -> void:
	if not u.alive:
		return
	var pos: Vector2 = u.position
	var dmg: float = float(w.get("dmg", 110.0))
	var ap: float = float(w.get("ap", 70.0))
	var blast: float = float(w.get("blast", 55.0))
	u.die(self)
	explode(pos, blast, dmg, ap, u.team, null)


func kill_unit_by_battery(u) -> void:
	if not u.alive:
		return
	if u.team == 0 or _fx_vis(u.position):
		fx.smoke(u.position, 1.0, 6.0)
	u.die(self)


func explode(pos: Vector2, radius: float, dmg: float, ap: float, team: int, exclude) -> void:
	if team == 0 or _fx_vis(pos):
		fx.explosion(pos, radius, radius >= 60.0)
	audio.play("explode_big" if radius >= 70.0 else "explode", pos, -2.0 if radius < 70.0 else 2.0, _rng.randf_range(0.92, 1.08))
	if radius >= 40.0:
		world.add_scorch_at(pos)
		for k in 2:
			var ang: float = _rng.randf_range(0.0, TAU)
			world.add_scorch_at(pos + Vector2.from_angle(ang) * _rng.randf_range(8.0, radius * 0.8))
	if terrain != null and radius >= 34.0 and dmg >= 24.0:
		terrain.ignite(pos, radius * 0.45)
		if radius >= 50.0:
			terrain.apply_crater(pos, radius * 0.22)
	if people != null and radius >= 70.0 and dmg >= 55.0:
		people.on_blast(pos, radius)
	# camera shake if visible on screen
	var half: Vector2 = get_viewport_rect().size * 0.5 / cam_zoom
	if _fx_vis(pos) and absf(pos.x - cam_target.x) < half.x + 40.0 and absf(pos.y - cam_target.y) < half.y + 40.0:
		_shake = maxf(_shake, clampf(radius / 140.0, 0.15, 0.6))
	for b in world.buildings:
		if not b.alive:
			continue
		var db: float = b.dist_to(pos)
		if db <= radius:
			b.take_damage(dmg * (1.0 - db / radius) * 0.8, self)
	for u in units.duplicate():
		if not u.alive or u == exclude:
			continue
		if u.garrison != null or u.role == "inf":
			continue
		var d: float = maxf(0.0, u.position.distance_to(pos) - u.radius * 0.5)
		if d <= radius:
			u.take_damage(dmg * (1.0 - d / radius), ap, pos, "blast", self)
	for sd in soldiers_near(pos, radius + 12.0):
		if not sd.alive or sd == exclude:
			continue
		if sd.squad == null or sd.squad.garrison != null or sd.squad.in_transport != null:
			continue
		var ds: float = maxf(0.0, sd.position.distance_to(pos) - 4.0)
		if ds <= radius:
			sd.take_damage(dmg * (1.0 - ds / radius), ap, pos, "blast", self)
	if radius >= 30.0 and dmg >= 40.0:
		_damage_bridges(pos, radius + 10.0, dmg)


func on_unit_died(u) -> void:
	if state == "play":
		add_kf(str(u.def.get("name", u.kind)) + (" destroyed" if u.team == 1 else " lost"), u.team == 1)
	if u.team == 0 and state == "play":
		if time_s - _lost_t > 2.5:
			_lost_t = time_s
			notify("Unit lost: " + str(u.def.get("name", u.kind)), Color(1.0, 0.55, 0.45))
		add_ping(u.position, Color(1.0, 0.3, 0.25))
	if u.role == "inf":
		for sd in u.soldiers:
			sd.alive = false
			soldiers.erase(sd)
	stats["kills"][1 - u.team] += 1
	if u.team == 1:
		tf("kill")
	stats["lost"][u.team] += 1
	var big: bool = u.role == "veh"
	var uvis: bool = u.team == 0 or _fx_vis(u.position)
	if big:
		if uvis:
			fx.explosion(u.position, 44.0, true)
			fx.smoke(u.position, 3.5, 12.0)
		audio.play("explode", u.position, -2.0)
		world.add_scorch_at(u.position)
	else:
		if uvis:
			fx.smoke(u.position, 1.2, 7.0)
	units.erase(u)
	sel.erase(u)
	u.queue_free()


func _fx_vis(pos: Vector2) -> bool:
	if view3d == null:
		return true
	return fog.visible_at(0, world.cell_of(pos))


func on_unit_hit_feedback(u, _dmg: float) -> void:
	if u == null or u.team != 0 or state != "play":
		return
	add_ping(u.position, Color(1.0, 0.4, 0.3))
	if time_s - _alert_t > 5.0:
		_alert_t = time_s
		notify("Under attack!", Color(1.0, 0.45, 0.35))
		audio.play("alarm", u.position, -4.0)


func _queuing() -> bool:
	return queue_orders or Input.is_key_pressed(KEY_SHIFT)


func goal(id: String, v: int = 1) -> void:
	if int(goal_v.get(id, 0)) < v:
		goal_v[id] = v


func add_ping(pos: Vector2, col: Color = Color(1.0, 0.85, 0.4)) -> void:
	pings.append({"p": pos, "c": col, "t": Time.get_ticks_msec()})
	if pings.size() > 16:
		pings.pop_front()


func on_building_destroyed(b) -> void:
	if state == "play" and b.team >= 0:
		add_kf(str(b.display_name()) + (" destroyed" if b.team == 1 else " lost"), b.team == 1)
	if b.team == 0 or _fx_vis(b.position):
		fx.explosion(b.position, 80.0, true)
	audio.play("explode_big", b.position, 2.0)
	world.add_scorch_at(b.position)
	for k in 4:
		var ang: float = _rng.randf_range(0.0, TAU)
		world.add_scorch_at(b.position + Vector2.from_angle(ang) * _rng.randf_range(20.0, 60.0))
	for u in b.garrison.duplicate():
		if is_instance_valid(u) and u.alive:
			u.take_damage(60.0, 20.0, b.position, "inside", self)
	if b.team == 0:
		notify("We lost our " + str(b.display_name()) + "!", Color(1.0, 0.5, 0.4))
		audio.play("alarm", Vector2.ZERO, -2.0)
	elif b.team == 1:
		notify("Enemy " + str(b.display_name()) + " destroyed", Color(0.6, 0.95, 0.6))
	var was_hq: bool = b.kind == "hq"
	var team_was: int = b.team
	world.remove_building(b)
	if sel_bld == b:
		sel_bld = null
	if was_hq and winner < 0 and team_was >= 0:
		end_game(1 - team_was, "Enemy HQ destroyed" if team_was == 0 else "Our HQ was destroyed")


func _capture_tick(dt: float) -> void:
	for b in world.buildings:
		if not b.alive:
			continue
		var cap_time: float = float(b.def.get("capture", 0.0))
		if cap_time <= 0.0:
			continue
		var pres: Array = [false, false]
		for u in units:
			if not u.alive or u.role != "inf" or u.garrison != null:
				continue
			if b.dist_to(u.position) <= Data.CAPTURE_RADIUS:
				pres[u.team] = true
		for u in units:
			if u.alive and u.role != "inf" and u.garrison == null and u.team == b.team and b.team >= 0:
				if b.dist_to(u.position) <= Data.CAPTURE_RADIUS + maxf(16.0, float(u.radius)):
					pres[u.team] = true
		for u in b.garrison:
			if is_instance_valid(u) and u.alive:
				pres[u.team] = true
		var adv_team: int = -1
		if b.team >= 0:
			if pres[b.team]:
				adv_team = -1
			elif pres[1 - b.team]:
				adv_team = 1 - b.team
		else:
			if pres[0] and not pres[1]:
				adv_team = 0
			elif pres[1] and not pres[0]:
				adv_team = 1
		if adv_team >= 0:
			if b.cap_team != adv_team:
				b.cap_team = adv_team
				b.capture = 0.0
			b.capture = float(b.capture) + dt
			if float(b.capture) >= cap_time:
				_flip_building(b, adv_team)
		else:
			if float(b.capture) > 0.0:
				b.capture = maxf(0.0, float(b.capture) - dt * 2.0)
			if float(b.capture) <= 0.0:
				b.cap_team = -1
		b.queue_redraw()


func _flip_building(b, team: int) -> void:
	b.team = team
	b.capture = 0.0
	b.cap_team = -1
	b.refresh_team_tex()
	for u in b.garrison.duplicate():
		if is_instance_valid(u) and u.alive and u.team != team:
			u._leave_garrison()
	if b.town_id >= 0 and world.towns.size() > b.town_id:
		var ti: int = b.town_id
		var before: int = _town_ctl_last.get(ti, -1)
		var now: int = town_controller(ti)
		if now != before:
			_town_ctl_last[ti] = now
			var tn: String = str(world.towns[ti]["name"])
			if now == 0:
				notify("ALDENHOF HELD — " + tn + " is under your control" if tn == "ALDENHOF" else tn + " is under your control (+2 VP)", Color(0.55, 0.95, 0.7))
			elif now == 1:
				notify("Enemy controls " + tn, Color(1.0, 0.55, 0.45))
	if team == 0:
		notify("Captured " + str(b.display_name()), Color(0.55, 0.95, 0.7))
		audio.play("capture", Vector2.ZERO, -4.0)
	else:
		if b.kind == "hq":
			pass
		else:
			notify("Enemy captured " + str(b.display_name()) + "!", Color(1.0, 0.55, 0.45))
			audio.play("alarm", Vector2.ZERO, -6.0)
	if b.kind == "hq" and winner < 0:
		end_game(team, "HQ captured by " + ("NATO" if team == 0 else "OPFOR"))
	recompute_links()


func end_game(team: int, reason: String = "") -> void:
	if state == "end":
		return
	winner = team
	end_reason = reason
	state = "end"
	audio.play("alarm" if team != 0 else "capture", Vector2.ZERO, 0.0)


# ============================================================ selection & orders

func _clean_sel() -> void:
	var keep: Array = []
	for u in sel:
		if is_instance_valid(u) and u.alive:
			keep.append(u)
	sel = keep
	if sel_bld != null and (not is_instance_valid(sel_bld) or not sel_bld.alive):
		sel_bld = null


func _unit_at(pos: Vector2, team_filter: int, only_visible: bool) -> Variant:
	var best = null
	var best_d: float = 1e12
	for u in units:
		if not u.alive or u.in_transport != null:
			continue
		if u.team != team_filter:
			continue
		if only_visible and u.garrison != null:
			continue
		if only_visible and team_filter != 0 and not unit_visible_to(u, 0):
			continue
		var d: float = u.position.distance_to(pos)
		if d <= maxf(u.radius + 10.0, 22.0) and d < best_d:
			best_d = d
			best = u
	return best


func _select_at(pos: Vector2, add: bool) -> void:
	var u = _unit_at(pos, 0, true)
	if u != null:
		var now_ms: int = Time.get_ticks_msec()
		if not add and now_ms - _last_click_ms < 380 and _last_click_kind == u.kind and u.kind != "engineer":
			_last_click_ms = 0
			_select_kind(u.kind)
			return
		_last_click_ms = now_ms
		_last_click_kind = u.kind
		if add:
			if not sel.has(u):
				sel.append(u)
		else:
			sel = [u]
		sel_bld = null
		audio.play("select", Vector2.ZERO, -12.0)
		_play_ack(u)
		return
	var b = world.building_at(world.cell_of(pos))
	if b != null and b.alive:
		sel_bld = b
		if not add:
			sel = []
		audio.play("select", Vector2.ZERO, -12.0)
		return
	if not add:
		sel = []
		sel_bld = null


func _select_kind(kind: String) -> void:
	var out: Array = []
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var w0: Vector2 = _screen_world(Vector2(0, 0))
	var w1: Vector2 = _screen_world(Vector2(vs.x, vs.y))
	var rect: Rect2 = Rect2(w0, w1 - w0).abs().grow(80.0)
	for u in units:
		if u.alive and u.team == 0 and u.kind == kind and u.in_transport == null and u.garrison == null and rect.has_point(u.position):
			out.append(u)
	if out.is_empty():
		return
	sel = out
	sel_bld = null
	audio.play("select", Vector2.ZERO, -12.0)
	notify("%d× %s selected" % [out.size(), str(Data.UNITS[kind]["name"])], Color(0.75, 0.92, 1.0))


func _play_ack(u) -> void:
	var line: String = str(Data.UNITS.get(u.kind, {}).get("name", u.kind))
	if u.team == 0:
		fx.float_text(u.position + Vector2(0, -22.0), line, Color(0.75, 0.92, 1.0))


func _screen_world(sp: Vector2) -> Vector2:
	if view3d != null:
		return view3d.screen_to_world(sp)
	return get_canvas_transform().affine_inverse() * sp


func _box_select_screen(srect: Rect2, add: bool) -> void:
	if not add:
		sel = []
		sel_bld = null
	for u in units:
		if not u.alive or u.team != 0 or u.in_transport != null or u.garrison != null:
			continue
		var hit: bool = srect.has_point(view3d.world_to_screen(u.position, 0.3))
		if not hit and u.role == "inf":
			for sd in u.soldiers:
				if sd.alive and srect.has_point(view3d.world_to_screen(sd.position, 0.25)):
					hit = true
					break
		if hit and not sel.has(u):
			sel.append(u)
	if sel.size() > 0:
		audio.play("select", Vector2.ZERO, -12.0)


func _box_select(rect: Rect2, add: bool) -> void:
	if not add:
		sel = []
		sel_bld = null
	for u in units:
		if not u.alive or u.team != 0 or u.in_transport != null or u.garrison != null:
			continue
		if rect.has_point(u.position):
			if not sel.has(u):
				sel.append(u)
	if sel.size() > 0:
		audio.play("select", Vector2.ZERO, -12.0)


func _order_at(pos: Vector2, attack_move: bool) -> void:
	_clean_sel()
	if sel.is_empty() and sel_bld == null:
		return
	if sel.is_empty():
		return
	# enemy unit under cursor?
	var enemy = _unit_at(pos, 1, true)
	if enemy != null:
		for u in sel:
			u.order_attack(enemy)
		fx.ring(enemy.position, enemy.radius + 10.0, Color(1.0, 0.4, 0.3), 0.5)
		audio.play("order", Vector2.ZERO, -8.0)
		return
	var cell: Vector2i = world.cell_of(pos)
	var b = world.building_at(cell)
	if b != null and b.alive:
		if b.team == 1:
			for u in sel:
				u.order_attack(b)
			fx.ring(b.position, 42.0, Color(1.0, 0.4, 0.3), 0.5)
			audio.play("order", Vector2.ZERO, -8.0)
			return
		if b.team == 0:
			var any_truck: bool = false
			for u in sel:
				if u.kind == "truck":
					u.order_supply_route(b)
					any_truck = true
			if any_truck:
				notify("Supply route → " + str(b.display_name()), Color(0.7, 0.95, 0.8))
				fx.ring(b.position, 44.0, Color(0.5, 0.95, 0.7), 0.5)
				audio.play("order", Vector2.ZERO, -8.0)
				return
			if bool(b.def.get("garrison", false)):
				var any_inf: bool = false
				for u in sel:
					if u.role == "inf":
						u.order_garrison(b)
						any_inf = true
				if any_inf:
					fx.ring(b.position, 40.0, Color(0.5, 0.95, 0.7), 0.5)
					audio.play("order", Vector2.ZERO, -8.0)
					return
			var gp = _free_point_outside(b, pos)
			for u in sel:
				u.order_move(gp, attack_move)
			return
		# neutral building: move next to it (infantry then captures automatically)
		var gp2: Vector2 = _free_point_outside(b, pos)
		for u in sel:
			if u.has_arty_weapon():
				u.order_attack_ground(b.position)
			elif u.kind == "fpv":
				u.order_attack(b)
			else:
				u.order_move(gp2, attack_move)
		fx.ring(b.position, 40.0, Color(0.9, 0.9, 0.9), 0.5)
		audio.play("order", Vector2.ZERO, -8.0)
		return
	# friendly unit: board ifv?
	var friend = _unit_at(pos, 0, true)
	if friend != null:
		if (friend.role == "veh" or friend.role == "arty") and (friend.immobilized_t > 0.0 or friend.hp < friend.max_hp - 1.0):
			var any_fix: bool = false
			for u in sel:
				if u.kind == "engineer" and u != friend:
					u.order_move(world.nearest_free_point(friend.position + Vector2(48, 0)))
					u.order_q.append({"type": "hold"})
					any_fix = true
			if any_fix:
				notify("Engineer repairing " + str(friend.def.get("name", friend.kind)), Color(0.75, 0.95, 0.8))
				fx.ring(friend.position, friend.radius + 8.0, Color(0.5, 0.95, 0.7), 0.5)
				audio.play("order", Vector2.ZERO, -8.0)
				return
		var any_board: bool = false
		for u in sel:
			if u.role == "inf" and friend.kind == "ifv" and friend.passenger == null and u != friend:
				u.order_enter_ifv(friend)
				any_board = true
		if any_board:
			fx.ring(friend.position, friend.radius + 10.0, Color(0.5, 0.95, 0.7), 0.5)
			audio.play("order", Vector2.ZERO, -8.0)
			return
	# ground order: move for everyone. Artillery fires only in Attack mode (A + click / Attack button),
	# FPV drones dive only in Attack mode too — plain right-click/tap always repositions.
	var movers: Array = []
	for u in sel:
		if attack_move and u.has_arty_weapon():
			var w0: Dictionary = u._arty_weapon()
			var mind: float = float(w0.get("min_range", 0.0))
			if u.position.distance_to(pos) >= mind:
				u.order_attack_ground(pos)
				if u.team == 0:
					tf("fire")
				continue
			u.order_move(pos, false)
		elif attack_move and u.kind == "fpv":
			u.order_kamikaze(pos)
		else:
			movers.append(u)
	# group formation: spread movers into a grid around the click point
	var mn: int = movers.size()
	var mcols: int = int(ceil(sqrt(float(mn))))
	for mi in mn:
		var mu = movers[mi]
		var op: Vector2 = pos
		if mn > 1:
			var mrow: int = int(mi / mcols)
			var mcol: int = mi % mcols
			var sp: float = 78.0 if (mu.role == "veh" or mu.role == "arty") else 50.0
			var rows_n: float = float(mn) / float(mcols)
			op = pos + Vector2((mcol - (mcols - 1) * 0.5) * sp, (mrow - (rows_n - 1.0) * 0.5) * sp)
			op = world.nearest_free_point(op)
		mu.order_move(op, attack_move)
		if mu.team == 0:
			tf("move")
	fx.ring(pos, 14.0, Color(0.5, 0.95, 0.7) if not attack_move else Color(1.0, 0.5, 0.35), 0.45)
	audio.play("order", Vector2.ZERO, -8.0)


func _free_point_outside(b, click_pos: Vector2) -> Vector2:
	var dir: Vector2 = (click_pos - b.position)
	var half_w: float = float(b.w) * TS * 0.5 + 24.0
	var half_h: float = float(b.h) * TS * 0.5 + 24.0
	var p: Vector2
	if dir.length() < 4.0:
		p = b.position + Vector2(0, half_h)
	else:
		var n: Vector2 = dir.normalized()
		p = b.position + Vector2(n.x * (half_w + dir.length()), n.y * (half_h + dir.length()))
	return world.nearest_free_point(p)


func order_selected_stop() -> void:
	for u in sel:
		u.order_stop()
	audio.play("click", Vector2.ZERO, -8.0)


func order_selected_hold() -> void:
	for u in sel:
		u.order_hold()
	audio.play("click", Vector2.ZERO, -8.0)


func set_mode(m: String) -> void:
	if state != "play":
		return
	mode = m
	if m != "":
		audio.play("click", Vector2.ZERO, -8.0)
		match m:
			"attack_move":
				notify("Attack-move: tap a target point", Color(0.9, 0.9, 0.9))
			"trench":
				notify("Dig trench: drag a line", Color(0.9, 0.85, 0.7))
			"rail":
				notify("Lay rail: drag a line", Color(0.9, 0.85, 0.7))
			"bridge":
				notify("Build bridge: drag across the water", Color(0.9, 0.85, 0.7))
			"demolish":
				notify("Demolish: drag across a bridge span", Color(0.95, 0.8, 0.6))
			"depot", "bunker", "techlab", "aidpost", "training", "power_plant", "substation", "comms_tower", "water_works", "pow_camp", "airfield":
				notify("Place " + str(Data.BUILDINGS[m]["name"]), Color(0.9, 0.85, 0.7))
	_ghost_clear()


func _ghost_clear() -> void:
	if fx != null:
		fx.ghost = {}


func jump_camera(pos: Vector2) -> void:
	var mpx2: Vector2 = Data.map_px()
	cam_target = Vector2(clampf(pos.x, 0.0, mpx2.x), clampf(pos.y, 0.0, mpx2.y))


func _mode_click_press(pos: Vector2) -> void:
	if mode == "" or sel.is_empty():
		return
	match mode:
		"attack_move", "move":
			_order_at(pos, mode == "attack_move")
			mode = ""
		"depot", "bunker", "techlab", "aidpost", "training", "power_plant", "substation", "comms_tower", "water_works", "pow_camp", "airfield":
			var bdef: Dictionary = Data.BUILDINGS[mode]
			var w: int = int(bdef["w"])
			var h: int = int(bdef["h"])
			var anchor: Vector2i = world.cell_of(pos) - Vector2i(int(w / 2), int(h / 2))
			if not world.can_place(mode, anchor.x, anchor.y):
				notify("Can't build here", Color(1.0, 0.6, 0.4))
				return
			var eng = null
			for u in sel:
				if u.kind == "engineer" and u.alive:
					eng = u
					break
			if eng == null:
				notify("Select an engineer squad first", Color(1.0, 0.7, 0.45))
				return
			eng.order_build(mode, anchor)
			fx.ring(world.tile_center(anchor) , 20.0, Color(0.5, 0.95, 0.7), 0.5)
			audio.play("order", Vector2.ZERO, -8.0)
			mode = ""
			_ghost_clear()
		"trench", "rail", "bridge", "pontoon", "mines", "demine":
			line_start = world.cell_of(pos)
		_:
			pass


func _mode_click_release(pos: Vector2) -> void:
	if mode == "trench" or mode == "rail" or mode == "bridge" or mode == "pontoon" or mode == "mines" or mode == "demine":
		var a: Vector2i = line_start
		var b: Vector2i = world.cell_of(pos)
		line_start = Vector2i(-1, -1)
		var cells: Array = _line_cells(a, b)
		var valid: Array = []
		for c in cells:
			if work_cell_ok(mode, c):
				valid.append(c)
		if valid.is_empty():
			notify("No valid tiles on that line", Color(1.0, 0.6, 0.4))
			return
		var workers: Array = []
		for u in sel:
			if u.alive and u.can_build_job(mode):
				workers.append(u)
		if workers.is_empty():
			notify("Select an engineer (or any infantry for trenches)", Color(1.0, 0.7, 0.45))
			return
		for i in workers.size():
			var sub: Array = []
			for k in range(i, valid.size(), workers.size()):
				sub.append(valid[k])
			if sub.size() > 0:
				workers[i].order_work(mode, sub)
		fx.ring(world.tile_center(valid[0]), 16.0, Color(0.5, 0.95, 0.7), 0.5)
		audio.play("order", Vector2.ZERO, -8.0)
		mode = ""


func _line_cells(a: Vector2i, b: Vector2i) -> Array:
	var out: Array = []
	var x0: int = a.x
	var y0: int = a.y
	var x1: int = b.x
	var y1: int = b.y
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	var guard: int = 0
	while guard < 400:
		guard += 1
		out.append(Vector2i(x0, y0))
		if x0 == x1 and y0 == y1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
	return out


# ============================================================ input

func _unhandled_input(event: InputEvent) -> void:
	if state != "play":
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		var wp: Vector2 = _screen_world(mb.position)
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(1.12, wp)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(1.0 / 1.12, wp)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			pass
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if mode != "":
					_mode_click_press(wp)
				elif _touches.size() < 2:
					dragging = true
					drag_start = wp
					drag_now = wp
					drag_start_px = mb.position
					drag_now_px = mb.position
			else:
				if mode in ["trench", "rail", "bridge"]:
					_mode_click_release(wp)
				elif dragging:
					dragging = false
					if view3d != null:
						var srect: Rect2 = Rect2(drag_start_px, drag_now_px - drag_start_px).abs()
						if srect.size.x > 8.0 or srect.size.y > 8.0:
							_box_select_screen(srect, mb.shift_pressed)
						else:
							_select_at(wp, mb.shift_pressed)
					else:
						var rect: Rect2 = Rect2(drag_start, drag_now - drag_start).abs()
						if rect.size.x > 8.0 or rect.size.y > 8.0:
							_box_select(rect, mb.shift_pressed)
						else:
							_select_at(wp, mb.shift_pressed)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if mode != "":
				mode = ""
				_ghost_clear()
				_ghost_note()
				return
			_order_at(wp, false)
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		var wp2: Vector2 = _screen_world(mm.position)
		mouse_world = wp2
		if dragging:
			drag_now = wp2
			drag_now_px = mm.position
		if mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			cam_target -= _pan_px(mm.relative) / cam_zoom
			_clamp_cam()
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		_touch_valid = false
		if _touches.size() >= 2:
			dragging = false
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		_touches[sd.index] = sd.position
		if _touches.size() == 2:
			dragging = false
			var ks: Array = _touches.keys()
			ks.sort()
			var pa: Vector2 = _touches[ks[0]]
			var pb: Vector2 = _touches[ks[1]]
			var ctr: Vector2 = (pa + pb) * 0.5
			var dst: float = pa.distance_to(pb)
			if _touch_valid:
				cam_target -= _pan_px(ctr - _touch_center) / cam_zoom
				if _touch_dist > 1.0 and dst > 1.0:
					cam_zoom = clampf(cam_zoom * (dst / _touch_dist), 0.45, 1.9)
			# rotation is button/key only — two-finger gestures stay pure pan + pinch
			_touch_center = ctr
			_touch_dist = dst
			_touch_valid = true


func _ghost_note() -> void:
	notify("Cancelled", Color(0.8, 0.8, 0.8))


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event
		if not ke.pressed or ke.echo:
			return
		if state == "menu":
			if ke.keycode == KEY_ENTER or ke.keycode == KEY_SPACE:
				start_game()
			return
		if state == "end":
			if ke.keycode == KEY_ENTER:
				restart()
			return
		match ke.keycode:
			KEY_SPACE:
				paused = not paused
				audio.play("click", Vector2.ZERO, -8.0)
			KEY_ESCAPE:
				if hud != null and hud.tech_open:
					hud.toggle_tech()
				elif hud != null and hud.tac_open:
					hud.toggle_tac()
				elif hud != null and hud.agency_open:
					hud.toggle_agency()
				elif mode != "":
					mode = ""
					_ghost_clear()
				elif hud != null and hud.build_open:
					hud.toggle_build()
				elif sel.size() > 0 or sel_bld != null:
					sel = []
					sel_bld = null
				else:
					paused = not paused
			KEY_TAB:
				if hud != null:
					hud.toggle_tac()
			KEY_B:
				if hud != null:
					hud.toggle_build()
			KEY_A:
				set_mode("attack_move")
			KEY_H:
				order_selected_hold()
			KEY_S:
				order_selected_stop()
			KEY_T:
				set_mode("trench")
			KEY_R:
				set_mode("rail")
			KEY_G:
				set_mode("bridge")
			KEY_D:
				set_mode("depot")
			KEY_K:
				set_mode("bunker")
			KEY_L:
				set_mode("techlab")
			KEY_O:
				set_mode("aidpost")
			KEY_F:
				set_mode("training")
			KEY_I:
				if hud != null:
					hud.toggle_agency()
			KEY_COMMA:
				set_mode("airfield")
			KEY_F1:
				_air_hotkey(1)
			KEY_F2:
				_air_hotkey(2)
			KEY_F3:
				_air_hotkey(3)
			KEY_F4:
				_air_hotkey(4)
			KEY_F5:
				_air_hotkey(5)
			KEY_F6:
				_room_clear_hotkey()
			KEY_BRACKETLEFT:
				set_mode("power_plant")
			KEY_BRACKETRIGHT:
				set_mode("substation")
			KEY_SEMICOLON:
				set_mode("comms_tower")
			KEY_APOSTROPHE:
				set_mode("water_works")
			KEY_BACKSLASH:
				set_mode("pow_camp")
			KEY_Y:
				if hud != null:
					hud.toggle_tech()
			KEY_X:
				set_mode("demolish")
			KEY_P:
				set_mode("pontoon")
			KEY_M:
				set_mode("mines")
			KEY_N:
				set_mode("demine")
			KEY_U:
				order_selected_smoke()
			KEY_V:
				toggle_ammo_mode()
			KEY_J:
				toggle_gfx()
		if ke.keycode >= KEY_1 and ke.keycode <= KEY_9:
			var digit: int = ke.keycode - KEY_0
			if ke.ctrl_pressed:
				groups[digit] = sel.duplicate()
				notify("Group %d assigned (%d units)" % [digit, sel.size()])
			elif groups.has(digit):
				var g: Array = []
				for u in groups[digit]:
					if is_instance_valid(u) and u.alive:
						g.append(u)
				groups[digit] = g
				if g.size() > 0:
					sel = g
					sel_bld = null
					cam_target = g[0].position
					_clamp_cam()
					audio.play("select", Vector2.ZERO, -10.0)


func _zoom_at(f: float, wp: Vector2) -> void:
	var before: Vector2 = wp
	cam_zoom = clampf(cam_zoom * f, 0.45, 1.9)
	if view3d != null:
		var after: Vector2 = _screen_world(get_viewport().get_mouse_position())
		cam_target += before - after
	else:
		var after2: Vector2 = cam_target + (before - cam_target) / f
		cam_target += before - after2
	_clamp_cam()


func rotate_camera(deg: float) -> void:
	cam_yaw = wrapf(cam_yaw + deg_to_rad(deg), -PI, PI)


func zoom_camera(f: float) -> void:
	cam_zoom = clampf(cam_zoom * f, 0.45, 1.9)


func _clamp_cam() -> void:
	var mpx3: Vector2 = Data.map_px()
	cam_target.x = clampf(cam_target.x, 0.0, mpx3.x)
	cam_target.y = clampf(cam_target.y, 0.0, mpx3.y)


func _pan_px(d: Vector2) -> Vector2:
	if view3d != null:
		var c: float = cos(cam_yaw)
		var s2: float = sin(cam_yaw)
		return Vector2(d.x * c + d.y * s2, -d.x * s2 + d.y * c)
	return d


func _camera_update(delta: float) -> void:
	if state == "play" and DisplayServer.get_name() != "headless" and not _auto_gfx:
		_fps_grace += delta
		if _fps_grace > 6.0:
			_fps_acc += delta
			_fps_n += 1
			if _fps_acc >= 4.0:
				var avg: float = float(_fps_n) / _fps_acc
				_fps_acc = 0.0
				_fps_n = 0
				if gfx_quality > 0 and avg < 23.0:
					_fps_bad += 1
					if _fps_bad >= 2:
						_auto_gfx = true
						gfx_quality = 0
						if view3d != null:
							view3d.apply_gfx(0)
						notify("Low FPS — shadows auto-disabled (J or GFX re-enables)", Color(0.8, 0.9, 1.0))
				else:
					_fps_bad = 0
	if Input.is_key_pressed(KEY_Q):
		cam_yaw += 1.5 * delta
	if Input.is_key_pressed(KEY_E):
		cam_yaw -= 1.5 * delta
	cam_yaw = wrapf(cam_yaw, -PI, PI)
	if Input.is_key_pressed(KEY_Z):
		cam_pitch = clampf(cam_pitch - 26.0 * delta, 35.0, 64.0)
	if Input.is_key_pressed(KEY_C):
		cam_pitch = clampf(cam_pitch + 26.0 * delta, 35.0, 64.0)
	if state != "play":
		camera.position = cam_target
		camera.zoom = Vector2(cam_zoom, cam_zoom)
		return
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	if not dragging and _touches.is_empty() and DisplayServer.get_name() != "headless":
		var mp: Vector2 = get_viewport().get_mouse_position()
		var vs: Vector2 = get_viewport().get_visible_rect().size
		if mp.x >= 0.0 and mp.y >= 0.0 and mp.x <= vs.x and mp.y <= vs.y:
			if mp.x < 10.0:
				v.x -= 1.0
			elif mp.x > vs.x - 10.0:
				v.x += 1.0
			if mp.y < 10.0:
				v.y -= 1.0
			elif mp.y > vs.y - 10.0:
				v.y += 1.0
	if v.length_squared() > 0.0 and not paused:
		cam_target += _pan_px(v.normalized() * 900.0 * delta / cam_zoom)
		_clamp_cam()


# ============================================================ overlays

func _update_visibility(delta: float) -> void:
	_vis_acc += delta
	if _vis_acc < 0.15:
		return
	_vis_acc = 0.0
	for u in units:
		if u.team == 0:
			u.visible = u.garrison == null and u.in_transport == null
		else:
			u.visible = u.garrison == null and u.in_transport == null and unit_visible_to(u, 0)
	for b in world.buildings:
		if b.team == 0:
			b.visible = true
		elif b.team == 1:
			var cc: Vector2i = Vector2i(b.cx + int(b.w / 2), b.cy + int(b.h / 2))
			b.visible = fog.explored_at(0, cc)
		else:
			var cc2: Vector2i = Vector2i(b.cx + int(b.w / 2), b.cy + int(b.h / 2))
			b.visible = fog.explored_at(0, cc2)


func _update_overlays() -> void:
	_clean_sel()
	var rings: Array = []
	var bars: Array = []
	var cyan: Color = Color(0.35, 0.88, 1.0, 0.95)
	for u in units:
		if not u.alive or not u.visible or u.garrison != null:
			continue
		var tcol: Color = Color(0.36, 0.82, 1.0, 0.55) if u.team == 0 else Color(1.0, 0.42, 0.32, 0.46)
		rings.append({"pos": u.position, "r": u.radius + 3.0, "col": tcol})
	for u in sel:
		var r: float = u.radius + 8.0
		var p: Vector2 = u.position
		if u.garrison != null:
			r = 44.0
		rings.append({"pos": p, "r": r, "col": cyan})
	if sel_bld != null and sel_bld.alive:
		var r2: float = maxf(float(sel_bld.w), float(sel_bld.h)) * TS * 0.5 + 8.0
		rings.append({"pos": sel_bld.position, "r": r2, "col": cyan})
	for u in units:
		if not u.alive or not u.visible:
			continue
		var is_sel: bool = sel.has(u)
		var dmgd: bool = u.hp < u.max_hp - 0.5
		if not (is_sel or dmgd):
			if u.order.get("type", "idle") in ["work", "build"]:
				pass
			else:
				continue
		var top: Vector2 = u.position + Vector2(0, -u.radius - 13.0)
		var col: Color = Color(0.35, 0.9, 0.45) if u.team == 0 else Color(0.95, 0.4, 0.3)
		bars.append({"pos": top, "anchor": u.position, "dy": 0.0, "w": 26.0, "frac": u.hp / u.max_hp, "col": col})
		if is_sel and u.max_fuel > 0.0:
			bars.append({"pos": top + Vector2(0, 4.0), "anchor": u.position, "dy": 7.0, "w": 26.0, "frac": u.fuel / u.max_fuel, "col": Color(1.0, 0.8, 0.3)})
		if is_sel and u.max_ammo > 0.0:
			bars.append({"pos": top + Vector2(0, 8.0), "anchor": u.position, "dy": 14.0, "w": 26.0, "frac": u.ammo / u.max_ammo, "col": Color(0.55, 0.85, 1.0)})
		if is_sel and u.max_battery > 0.0:
			bars.append({"pos": top + Vector2(0, 8.0), "anchor": u.position, "dy": 21.0, "w": 26.0, "frac": maxf(0.0, u.battery / u.max_battery), "col": Color(0.85, 0.95, 0.4)})
		var sup: float = u.suppress
		if u.role == "inf":
			sup = 0.0
			for sd in u.soldiers:
				if sd.alive and sd.suppress > sup:
					sup = sd.suppress
		if sup > 0.2:
			bars.append({"pos": top + Vector2(0, 16.0), "anchor": u.position, "dy": 28.0, "w": 26.0, "frac": clampf(sup / 2.0, 0.0, 1.0), "col": Color(1.0, 0.95, 0.4) if sup < 1.1 else Color(1.0, 0.45, 0.2)})
		var ot: String = str(u.order.get("type", "idle"))
		if ot == "work":
			var jd: Dictionary = Data.ENG_JOBS.get(str(u.order.get("job", "trench")), {})
			var fr: float = float(u.order.get("prog", 0.0)) / maxf(float(jd.get("time", 1.0)), 0.01)
			bars.append({"pos": top + Vector2(0, -8.0), "anchor": u.position, "dy": -9.0, "w": 26.0, "frac": fr, "col": Color(1.0, 0.72, 0.25)})
		elif ot == "build":
			var bd: Dictionary = Data.BUILDINGS.get(str(u.order.get("bkind", "depot")), {})
			var fr2: float = float(u.order.get("prog", 0.0)) / maxf(float(bd.get("build_time", 20.0)), 0.01)
			bars.append({"pos": top + Vector2(0, -8.0), "anchor": u.position, "dy": -9.0, "w": 26.0, "frac": fr2, "col": Color(1.0, 0.72, 0.25)})
		if u.order.get("type", "") == "work" or u.order.get("type", "") == "build":
			# progress bar even if not selected/damaged
			if not (is_sel or dmgd):
				pass
	# work progress for non-selected units
	for u in units:
		if not u.alive or not u.visible:
			continue
		var ot2: String = str(u.order.get("type", "idle"))
		if ot2 != "work" and ot2 != "build":
			continue
		if sel.has(u) or u.hp < u.max_hp - 0.5:
			continue
		var jd2: Dictionary = Data.ENG_JOBS.get(str(u.order.get("job", "")), {}) if ot2 == "work" else Data.BUILDINGS.get(str(u.order.get("bkind", "")), {})
		var tt: float = float(jd2.get("time", jd2.get("build_time", 1.0)))
		var top2: Vector2 = u.position + Vector2(0, -u.radius - 22.0)
		bars.append({"pos": top2, "anchor": u.position, "dy": -9.0, "w": 24.0, "frac": float(u.order.get("prog", 0.0)) / maxf(tt, 0.01), "col": Color(1.0, 0.72, 0.25)})
	fx.sel_rings = rings
	fx.hp_bars = bars
	# drag box
	if dragging and view3d != null:
		var rect3: Rect2 = Rect2(drag_start_px, drag_now_px - drag_start_px).abs()
		fx.drag_on = rect3.size.x > 8.0 or rect3.size.y > 8.0
		fx.drag_rect = rect3
	elif dragging:
		var rect: Rect2 = Rect2(drag_start, drag_now - drag_start).abs()
		fx.drag_on = rect.size.x > 8.0 or rect.size.y > 8.0
		fx.drag_rect = rect
	else:
		fx.drag_on = false
	# artillery aim preview
	fx.aim = {}
	for u in sel:
		if u.alive and u.has_arty_weapon():
			var wa: Dictionary = u._arty_weapon()
			var dmin: float = float(wa.get("min_range", 0.0))
			if mouse_world.distance_to(u.position) >= dmin:
				fx.aim = {"pos": mouse_world, "r": float(wa.get("blast", 40.0))}
			break
	# build ghost
	fx.ghost = {}
	if mode == "depot" or mode == "bunker" or mode == "techlab" or mode == "aidpost" or mode == "training" or mode == "power_plant" or mode == "substation" or mode == "comms_tower" or mode == "water_works" or mode == "pow_camp" or mode == "airfield":
		var bdef: Dictionary = Data.BUILDINGS[mode]
		var w: int = int(bdef["w"])
		var h: int = int(bdef["h"])
		var anchor: Vector2i = world.cell_of(mouse_world) - Vector2i(int(w / 2), int(h / 2))
		var ok: bool = world.can_place(mode, anchor.x, anchor.y)
		fx.ghost = {
			"tex": Art.building_tex(mode, 0),
			"rect": Rect2(Vector2(anchor.x * TS, anchor.y * TS), Vector2(w * TS, h * TS)),
			"ok": ok,
		}
	elif mode in ["trench", "rail", "bridge", "pontoon", "mines", "demine"] and line_start.x >= 0:
		var hov: Vector2i = world.cell_of(mouse_world)
		fx.ghost = {
			"tex": Art.tile_icon({"trench": "trench", "rail": "rail", "bridge": "bridge", "pontoon": "bridge", "mines": "trench", "demine": "trench"}[mode]),
			"rect": Rect2(Vector2(hov.x * TS, hov.y * TS), Vector2(TS, TS)),
			"ok": work_cell_ok(mode, hov),
		}
	elif mode in ["attack_move", "move"]:
		var hov_r: float = 16.0
		if mode == "attack_move":
			for su2 in sel:
				if su2.has_arty_weapon():
					var aw: Dictionary = su2._arty_weapon()
					hov_r = float(aw.get("range", 900.0))
					break
		fx.hover = {"pos": mouse_world, "r": hov_r, "col": Color(1.0, 0.55, 0.35, 0.9) if mode == "attack_move" else Color(0.5, 0.95, 0.7, 0.9)}
	else:
		fx.hover = {}


func _opt_positions() -> Dictionary:
	var out: Dictionary = {}
	if hud == null:
		return out
	for k in hud._menu_btns.keys():
		var b = hud._menu_btns[k]
		if is_instance_valid(b) and b.is_visible_in_tree():
			var c: Vector2 = b.get_global_rect().get_center()
			out[str(k)] = [snappedf(c.x, 0.1), snappedf(c.y, 0.1)]
	var bd = hud.get("btn_deploy")
	if bd != null and is_instance_valid(bd) and bd.is_visible_in_tree():
		var c2: Vector2 = bd.get_global_rect().get_center()
		out["deploy"] = [snappedf(c2.x, 0.1), snappedf(c2.y, 0.1)]
	var ba = hud.get("btn_ai_opt")
	if ba != null and is_instance_valid(ba) and ba.is_visible_in_tree():
		var c3: Vector2 = ba.get_global_rect().get_center()
		out["ai"] = [snappedf(c3.x, 0.1), snappedf(c3.y, 0.1)]
	var bt = hud.get("btn_tech")
	if bt != null and is_instance_valid(bt) and bt.is_visible_in_tree():
		var c4: Vector2 = bt.get_global_rect().get_center()
		out["tech"] = [snappedf(c4.x, 0.1), snappedf(c4.y, 0.1)]
	var camd = hud.get("cam_btns")
	if camd != null:
		for ck in camd.keys():
			var cb = camd[ck]
			if is_instance_valid(cb) and cb.is_visible_in_tree():
				var c4: Vector2 = cb.get_global_rect().get_center()
				out["cam_" + str(ck)] = [snappedf(c4.x, 0.1), snappedf(c4.y, 0.1)]
	var ord = hud.get("order_btns")
	if ord != null:
		for ok_ in ord.keys():
			var ob = ord[ok_]
			if is_instance_valid(ob) and ob.is_visible_in_tree():
				var c5: Vector2 = ob.get_global_rect().get_center()
				out["ord_" + str(ok_)] = [snappedf(c5.x, 0.1), snappedf(c5.y, 0.1)]
	if hud.tech_open and hud.tech_panel != null:
		for row in hud.tech_panel._rows:
			if str(row.get("kind", "")) == "close":
				var gr: Vector2 = hud.tech_panel.get_global_rect().position
				var rc: Vector2 = (row["r"] as Rect2).get_center()
				out["tech_close"] = [snappedf(gr.x + rc.x, 0.1), snappedf(gr.y + rc.y, 0.1)]
	if hud.agency_open and hud.agency_panel != null:
		for cc in hud.agency_panel._clicks:
			if str(cc.get("act", "")) == "close":
				var gr2: Vector2 = hud.agency_panel.get_global_rect().position
				var rc2: Vector2 = (cc["r"] as Rect2).get_center()
				out["agency_close"] = [snappedf(gr2.x + rc2.x, 0.1), snappedf(gr2.y + rc2.y, 0.1)]
	if hud.tac_open and hud.tac_panel != null:
		for tc in hud.tac_panel._clicks:
			if str(tc.get("act", "")) == "close":
				var gr3: Vector2 = hud.tac_panel.get_global_rect().position
				var rc3: Vector2 = (tc["r"] as Rect2).get_center()
				out["tac_close"] = [snappedf(gr3.x + rc3.x, 0.1), snappedf(gr3.y + rc3.y, 0.1)]
	if hud.drawer != null and hud.drawer.visible:
		var dp: Dictionary = hud.drawer.opt_positions()
		for k in dp.keys():
			out[str(k)] = dp[k]
	if hud.onboard_panel != null and hud.onboard_panel.visible:
		var op: Dictionary = hud.onboard_panel.opt_positions()
		for k in op.keys():
			out[str(k)] = op[k]
	return out


func notify(text: String, col: Color = Color(1, 1, 1)) -> void:
	if hud != null:
		hud.toast(text, col)