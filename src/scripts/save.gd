extends RefCounted
## Wave 8 P22: Giant save/load — compressed JSON snapshot v1 in user://save_giant.json
## (Web: IndexedDB via Godot user://). Deterministic rebuild + full state overlay.
const Data = preload("res://scripts/data.gd")
const SAVE_PATH := "user://save_giant.json"
const VERSION := 1

var game = null
var last_save_ms: float = 0.0
var last_load_ms: float = 0.0
var last_size: int = 0
var debug_times: bool = false


func setup(g) -> void:
	game = g


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _enc(v) -> String:
	return Marshalls.raw_to_base64(var_to_bytes(v))


func _dec(s: String):
	return bytes_to_var(Marshalls.base64_to_raw(s))


func save_file(path: String = SAVE_PATH) -> bool:
	var t0: int = Time.get_ticks_usec()
	var data: Dictionary = snapshot()
	var js: String = JSON.stringify(data)
	var f = FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_GZIP)
	if f == null:
		return false
	f.store_string(js)
	f.close()
	last_size = js.length()
	last_save_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	game.bus.emit("game_saved", {"path": path, "ms": last_save_ms})
	return true


func read_file(path: String = SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
	if f == null:
		return {}
	var txt: String = f.get_as_text()
	f.close()
	var d = JSON.parse_string(txt)
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	return d


# ------------------------------------------------------------ snapshot

func snapshot() -> Dictionary:
	var w = game.world
	var out: Dictionary = {
		"v": VERSION,
		"map": str(Data.MAP_ID),
		"seed": int(Data.MAP_SEED),
		"mode": str(game.mission),
		"ai_level": int(game.ai_level),
		"cap_set": int(Data.CAP_SET),
		"time_s": float(game.time_s),
		"sim_ticks": int(game.sim_ticks),
		"vp": [float(game.vp[0]), float(game.vp[1])],
		"vp_win_value": float(game.vp_win_value),
		"pools": [game.pools[0].duplicate(true), game.pools[1].duplicate(true)],
		"stats": game.stats.duplicate(true),
		"prestige": [float(game.prestige[0]), float(game.prestige[1])],
		"rng_seed": str(game._rng.seed),
		"rng_state": str(game._rng.state),
		"world": {
			"strct": _enc(w.strct), "scorch": _enc(w.scorch), "burn": _enc(w.burn),
			"crater": _enc(w.crater), "ground": _enc(w.ground), "elev": _enc(w.elev),
			"bi": _enc(w.bi), "bridge_hp": _strkeys(w.bridge_hp), "mines": _strkeys(w.mines),
			"mines_seen": _strkeys(w.mines_seen), "pontoon_t": _strkeys(w.pontoon_t),
			"pontoon_team": _strkeys(w.pontoon_team),
			"giant_preplaced": bool(w.giant_preplaced),
			"towns_threat": _town_threat_flags(w),
		},
		"fog": {
			"vis0": _enc(game.fog.vis0), "vis1": _enc(game.fog.vis1),
			"exp0": _enc(game.fog.exp0), "exp1": _enc(game.fog.exp1),
		},
		"buildings": [],
		"units": [],
	}
	var alive_index: Dictionary = {}
	var bi_alive: int = 0
	for u in game.units:
		if is_instance_valid(u) and u.alive:
			alive_index[u] = bi_alive
			bi_alive += 1
	var b_alive_index: Dictionary = {}
	var bcnt: int = 0
	for b in w.buildings:
		if is_instance_valid(b) and b.alive:
			b_alive_index[b] = bcnt
			bcnt += 1
	for b in w.buildings:
		if not is_instance_valid(b) or not b.alive:
			continue
		var gar: Array = []
		for gu in b.garrison:
			if is_instance_valid(gu) and alive_index.has(gu):
				gar.append(int(alive_index[gu]))
		out["buildings"].append({
			"kind": b.kind, "team": int(b.team), "cx": b.cx, "cy": b.cy,
			"hp": float(b.hp), "max_hp": float(b.max_hp), "state": str(b.state),
			"floors": int(b.floors), "floors_max": int(b.floors_max), "rooms": int(b.rooms),
			"stock_fuel": float(b.stock_fuel), "stock_ammo": float(b.stock_ammo),
			"cap_fuel": float(b.cap_fuel), "cap_ammo": float(b.cap_ammo),
			"source": bool(b.source), "linked": bool(b.linked),
			"capture": float(b.capture), "cap_team": int(b.cap_team),
			"town_id": int(b.town_id), "garrison": gar,
		})
	var ui: int = 0
	for u in game.units:
		if not is_instance_valid(u) or not u.alive:
			continue
		out["units"].append(_save_unit(u, ui, alive_index, b_alive_index))
		ui += 1
	out["zones"] = []
	for z in w.zones:
		out["zones"].append({"owner": int(z["owner"]), "prog": float(z["prog"]), "prog_team": int(z["prog_team"])})
	out["mods"] = _save_mods()
	return out


func _strkeys(d: Dictionary) -> Dictionary:
	var o: Dictionary = {}
	for k in d.keys():
		o[str(k)] = d[k]
	return o


func _town_threat_flags(w) -> Array:
	var a: Array = []
	for t in w.towns:
		a.append(bool(t.get("threatened", false)))
	return a


func _save_unit(u, idx: int, alive_index: Dictionary = {}, b_alive_index: Dictionary = {}) -> Dictionary:
	var d: Dictionary = {
		"idx": idx, "kind": u.kind, "team": int(u.team),
		"x": float(u.position.x), "y": float(u.position.y),
		"heading": float(u.heading), "turret_a": float(u.turret_a),
		"hp": float(u.hp), "ammo": float(u.ammo), "fuel": float(u.fuel),
		"battery": float(u.battery), "cargo_f": float(u.cargo_f), "cargo_a": float(u.cargo_a),
		"era": int(u.era), "ammo_mode": str(u.ammo_mode),
		"suppress": float(u.suppress), "immobilized_t": float(u.immobilized_t),
		"turret_stun_t": float(u.turret_stun_t), "reveal_t": float(u.reveal_t),
		"order_type": str(u.order.get("type", "idle")),
	}
	if u.order.has("pos"):
		var op: Vector2 = u.order["pos"]
		d["order_x"] = op.x
		d["order_y"] = op.y
	if u.target != null and alive_index.has(u.target):
		d["order_target"] = int(alive_index[u.target])
	if u.garrison != null and b_alive_index.has(u.garrison):
		d["garrison_b"] = int(b_alive_index[u.garrison])
	if u.route_target != null and b_alive_index.has(u.route_target):
		d["route_b"] = int(b_alive_index[u.route_target])
	if u.in_transport != null and alive_index.has(u.in_transport):
		d["in_transport"] = int(alive_index[u.in_transport])
	var metas: Dictionary = {}
	for mk in ["vanguard", "giant_air", "giant_crew", "giant_light", "giant_power", "no_retreat", "sai_auto"]:
		if u.has_meta(mk):
			metas[mk] = u.get_meta(mk)
	if not metas.is_empty():
		d["metas"] = metas
	if u.role == "inf":
		var sol: Array = []
		for sd in u.soldiers:
			sol.append({
				"alive": bool(sd.alive), "hp": float(sd.hp), "ammo": float(sd.ammo),
				"grenades": int(sd.grenades), "suppress": float(sd.suppress),
				"morale": float(sd.morale), "fear": float(sd.fear), "stamina": float(sd.stamina),
				"satiety": float(sd.satiety), "xp": int(sd.xp), "bleeding": float(sd.bleeding),
				"x": float(sd.position.x), "y": float(sd.position.y),
			})
		d["soldiers"] = sol
	return d


func _save_mods() -> Dictionary:
	var m: Dictionary = {}
	if game.tech != null:
		m["tech"] = {
			"done": game.tech.done.duplicate(true),
			"upgrades": game.tech.upgrades.duplicate(true),
			"cur": game.tech.cur.duplicate(),
			"prog": game.tech.prog.duplicate(),
		}
	if game.automation != null:
		m["automation"] = {"rules": game.automation.rules.duplicate(true)}
	if game.civilians != null:
		var cs: Array = []
		for c in game.civilians.cities:
			cs.append({
				"attitude": c.get("attitude", {"0": 0.0, "1": 0.0}),
				"fear": float(c.get("fear", 0.0)), "supplies": float(c.get("supplies", 1.0)),
				"siege": bool(c.get("siege", false)), "siege_by": int(c.get("siege_by", -1)),
				"owner": int(c.get("owner", -1)), "roe": str(c.get("roe", "")),
				"surrender_t": float(c.get("surrender_t", 0.0)), "cap_t": float(c.get("cap_t", 0.0)),
				"hunger_t": float(c.get("hunger_t", 0.0)), "civ_loss": float(c.get("civ_loss", 0.0)),
				"partisan": float(c.get("partisan", 0.0)), "evac": bool(c.get("evac", false)),
				"capitulated": bool(c.get("capitulated", false)), "pop": int(c.get("pop", 40)),
				"threatened": bool(c.get("threatened", false)),
			})
		m["civilians"] = {
			"cities": cs, "reputation": game.civilians.reputation.duplicate(),
			"condemned": game.civilians.condemned.duplicate(),
			"war_crimes": game.civilians.war_crimes.duplicate(true),
		}
	if game.giant != null:
		m["giant"] = {
			"active": bool(game.giant.active), "quiet": bool(game.giant.quiet),
			"escalation": int(game.giant.escalation), "quiet_time": float(game.giant.quiet_time),
			"light_waves": int(game.giant.light_waves), "last_light_t": float(game.giant.last_light_t),
			"power_attacks": int(game.giant.power_attacks), "power_waves": int(game.giant.power_waves),
			"next_power_t": float(game.giant.next_power_t), "pending_attack": game.giant.pending_attack.duplicate(true),
			"threatened_city": int(game.giant.threatened_city), "autosave_acc": float(game.giant.autosave_acc),
			"autosave_count": int(game.giant.autosave_count), "industry_goal": bool(game.giant.industry_goal),
			"army_counts": game.giant.army_counts.duplicate(), "front_mid_x": float(game.giant.front_mid.x),
			"front_mid_y": float(game.giant.front_mid.y), "front_dir_x": float(game.giant.front_dir.x),
			"front_dir_y": float(game.giant.front_dir.y),
		}
	if game.terrain != null:
		var fc: Dictionary = {}
		for k in game.terrain.fire_t.keys():
			fc[str(k)] = float(game.terrain.fire_t[k])
		var dc: Dictionary = {}
		for k in game.terrain.dyn_cells.keys():
			dc[str(k)] = int(game.terrain.dyn_cells[k])
		var cm: Array = []
		for k in game.terrain.crater_marks.keys():
			cm.append(int(k))
		var cv: Array = []
		for c in game.terrain.cleared_vege:
			if c is Vector2i:
				cv.append([int(c.x), int(c.y)])
		m["terrain"] = {"fire_t": fc, "dyn_cells": dc, "crater_marks": cm, "cleared_vege": cv, "gas_used": game.terrain.gas_used.duplicate()}
	if game.infra != null:
		m["infra"] = {"power_ever": game.infra.power_ever.duplicate(), "blackout": game.infra.blackout.duplicate()}
	if game.prisoners != null:
		m["prisoners"] = {
			"pows_held": game.prisoners.pows_held.duplicate(),
			"officers": game.prisoners.officers.duplicate(),
		}
	if game.links != null:
		m["links"] = {"auto_fires": int(game.links.auto_fires)}
	if game.logistics != null:
		m["logistics"] = {"auto_routes": int(game.logistics.auto_routes)}
	if game.squad_ai != null:
		m["squad_ai"] = {"auto_enabled": bool(game.squad_ai.auto_enabled)}
	if game.combat2 != null:
		m["combat2"] = {
			"floors_collapsed": int(game.combat2.floors_collapsed),
			"room_clears_done": int(game.combat2.room_clears_done),
			"room_exchanges": int(game.combat2.room_exchanges),
		}
	if game.air != null:
		m["air"] = {
			"strikes_warned": int(game.air.strikes_warned), "landed_refueled": int(game.air.landed_refueled),
			"evac_saved": int(game.air.evac_saved), "transports_done": int(game.air.transports_done),
			"shot_down": int(game.air.shot_down),
		}
	return m


# ------------------------------------------------------------ restore

func restore(src) -> bool:
	var t0: int = Time.get_ticks_usec()
	var d: Dictionary = {}
	if typeof(src) == TYPE_STRING:
		var parsed = JSON.parse_string(str(src))
		if typeof(parsed) != TYPE_DICTIONARY:
			return false
		d = parsed
	elif typeof(src) == TYPE_DICTIONARY:
		d = src
	else:
		return false
	if int(d.get("v", 0)) != VERSION:
		return false
	var mode: String = str(d.get("mode", "giant"))
	if mode != str(Data.MODE):
		Data.MODE = mode
	game.mission = mode
	game.time_s = float(d.get("time_s", 0.0))
	game.sim_ticks = int(d.get("sim_ticks", 0))
	game.vp_win_value = float(d.get("vp_win_value", 100.0))
	var vp0: Array = d.get("vp", [0.0, 0.0])
	game.vp = [float(vp0[0]), float(vp0[1])]
	for t in 2:
		game.pools[t] = {}
		var p: Dictionary = d.get("pools", [{}, {}])[t]
		for k in p.keys():
			game.pools[t][str(k)] = float(p[k])
	game.stats = d.get("stats", {"kills": [0, 0], "built": [0, 0], "lost": [0, 0], "sk": [0, 0]})
	for k in ["kills", "built", "lost", "sk"]:
		if not game.stats.has(k):
			game.stats[k] = [0, 0]
		else:
			game.stats[k] = [int(game.stats[k][0]), int(game.stats[k][1])]
	var pr: Array = d.get("prestige", [0.0, 0.0])
	game.prestige = [float(pr[0]), float(pr[1])]
	game.winner = -1
	game.end_reason = ""
	game.sel = []
	game.sel_bld = null
	game.smokes.clear()
	game.killfeed.clear()
	game.projectiles.clear()
	game.arty_shells.clear()
	game.nades_fly.clear()
	game.soldiers.clear()
	game._sgrid.clear()
	clear_units_only()
	var _t1: int = Time.get_ticks_usec()
	_restore_world(d)
	var _t2: int = Time.get_ticks_usec()
	_restore_units(d)
	var _t3: int = Time.get_ticks_usec()
	_restore_modules(d)
	var _t4: int = Time.get_ticks_usec()
	if d.has("fog"):
		var fg: Dictionary = d["fog"]
		game.fog.vis0 = _dec(str(fg.get("vis0", "")))
		game.fog.vis1 = _dec(str(fg.get("vis1", "")))
		game.fog.exp0 = _dec(str(fg.get("exp0", "")))
		game.fog.exp1 = _dec(str(fg.get("exp1", "")))
		game.fog._has_tex = false
		game.fog._last_motion = -1e30
		game.fog.refresh_tex()
	game._rng.seed = int(str(d.get("rng_seed", "555")))
	game._rng.state = int(str(d.get("rng_state", "0")))
	game.sim_ticks = int(d.get("sim_ticks", 0))
	game.state = "play"
	game._lod_t = 0.0
	game._unit_near.clear()
	game.automation.queue.clear()
	if game.hud != null:
		game.hud.visible = true
	if debug_times:
		print("SAVE_TIMES world=%.0f units=%.0f mods=%.0f fog=%.0f total=%.0f" % [(_t2 - _t1) / 1000.0, (_t3 - _t2) / 1000.0, (_t4 - _t3) / 1000.0, (Time.get_ticks_usec() - _t4) / 1000.0, (Time.get_ticks_usec() - t0) / 1000.0])
	last_load_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	game.bus.emit("game_loaded", {"ms": last_load_ms})
	return true


func clear_units_only() -> void:
	for u in game.units.duplicate():
		u.alive = false
		game.units.erase(u)
		u.queue_free()
	game.soldiers.clear()
	game._sgrid.clear()


func _restore_world(d: Dictionary) -> void:
	var w = game.world
	var map_id: String = str(d.get("map", Data.MAP_ID))
	var seed_v: int = int(d.get("seed", Data.MAP_SEED))
	Data.set_map(map_id)
	Data.MAP_SEED = seed_v
	# Reuse the already-generated deterministic base when it matches (huge win on Giant).
	var reuse: bool = int(w.N) == int(Data.MAPW) * int(Data.MAPH) and w.map_id == map_id and int(w.map_seed) == seed_v and w.towns.size() > 0
	if not reuse:
		w.generate(map_id, seed_v)
	var wd: Dictionary = d.get("world", {})
	# replace generated structures with snapshot state
	for b in w.buildings:
		if is_instance_valid(b):
			b.queue_free()
	w.buildings.clear()
	w.bi.fill(0)
	for key in ["strct", "scorch", "burn", "crater", "ground", "elev"]:
		if wd.has(key):
			var arr = _dec(str(wd[key]))
			var target = w.get(key)
			if arr is PackedByteArray and arr.size() == target.size():
				w.set(key, arr)
	if wd.has("bi"):
		var bi_r = _dec(str(wd["bi"]))
		if bi_r is PackedInt32Array and bi_r.size() == w.N:
			w.bi = bi_r
		else:
			w.bi.fill(0)
	w.bridge_hp.clear()
	var bhp: Dictionary = wd.get("bridge_hp", {})
	for k in bhp.keys():
		w.bridge_hp[int(str(k))] = float(bhp[k])
	w.mines.clear()
	for k in wd.get("mines", {}).keys():
		w.mines[int(str(k))] = int(float(wd["mines"][k]))
	w.mines_seen.clear()
	for k in wd.get("mines_seen", {}).keys():
		w.mines_seen[int(str(k))] = int(float(wd["mines_seen"][k]))
	w.pontoon_t.clear()
	for k in wd.get("pontoon_t", {}).keys():
		w.pontoon_t[int(str(k))] = float(wd["pontoon_t"][k])
	w.pontoon_team.clear()
	for k in wd.get("pontoon_team", {}).keys():
		w.pontoon_team[int(str(k))] = int(float(wd["pontoon_team"][k]))
	# buildings
	w.bi.fill(0)
	var bins: Array = d.get("buildings", [])
	for bd in bins:
		var b = w.add_building(str(bd["kind"]), int(bd["cx"]), int(bd["cy"]), int(bd["team"]))
		b.hp = float(bd.get("hp", b.max_hp))
		b.max_hp = float(bd.get("max_hp", b.max_hp))
		b.state = str(bd.get("state", "intact"))
		b.floors = int(bd.get("floors", b.floors))
		b.floors_max = int(bd.get("floors_max", b.floors_max))
		b.rooms = int(bd.get("rooms", b.rooms))
		b.stock_fuel = float(bd.get("stock_fuel", 0.0))
		b.stock_ammo = float(bd.get("stock_ammo", 0.0))
		b.cap_fuel = float(bd.get("cap_fuel", b.cap_fuel))
		b.cap_ammo = float(bd.get("cap_ammo", b.cap_ammo))
		b.source = bool(bd.get("source", b.source))
		b.linked = bool(bd.get("linked", false))
		b.capture = float(bd.get("capture", 0.0))
		b.cap_team = int(bd.get("cap_team", -1))
		b.town_id = int(bd.get("town_id", -1))
		b.alive = true
		b.visible = true
		b.sprite.visible = true
		b.refresh_team_tex()
	# restore town house references to the rebuilt building objects
	for t in w.towns:
		var hs: Array = []
		for b in w.buildings:
			if b.alive and b.kind == "house" and int(b.town_id) == int(t.get("id", -1)):
				hs.append(b)
		t["houses"] = hs
	w._sync_all()
	if game.view3d == null:
		w.paint()
	var zs: Array = d.get("zones", [])
	if w.zones.size() != zs.size():
		w._build_zones()
	for i in mini(zs.size(), w.zones.size()):
		w.zones[i]["owner"] = int(zs[i].get("owner", -1))
		w.zones[i]["prog"] = float(zs[i].get("prog", 0.0))
		w.zones[i]["prog_team"] = int(zs[i].get("prog_team", -1))
	var th: Array = wd.get("towns_threat", [])
	for i in mini(th.size(), w.towns.size()):
		w.towns[i]["threatened"] = bool(th[i])
	w.giant_preplaced = bool(wd.get("giant_preplaced", false))
	if w.giant_preplaced and w.giant_stats.is_empty():
		w.giant_stats = {"trenches": 0, "second_line": 0, "bunkers": 0, "depots": 0, "techlabs": 0, "aidposts": 0, "airfields": 0}
	if game.view3d != null and DisplayServer.get_name() != "headless":
		game.view3d.build_world()


func _restore_units(d: Dictionary) -> void:
	var uins: Array = d.get("units", [])
	for ud in uins:
		var u = game.spawn_unit(str(ud["kind"]), int(ud["team"]), Vector2(float(ud["x"]), float(ud["y"])))
		if u == null:
			continue
		u.heading = float(ud.get("heading", 0.0))
		u.turret_a = float(ud.get("turret_a", 0.0))
		u.era = int(ud.get("era", u.era))
		u.ammo_mode = str(ud.get("ammo_mode", "ap"))
		u.suppress = float(ud.get("suppress", 0.0))
		u.immobilized_t = float(ud.get("immobilized_t", 0.0))
		u.turret_stun_t = float(ud.get("turret_stun_t", 0.0))
		u.reveal_t = float(ud.get("reveal_t", 0.0))
		u.hp = float(ud.get("hp", u.hp))
		u.ammo = float(ud.get("ammo", u.ammo))
		u.fuel = float(ud.get("fuel", u.fuel))
		u.battery = float(ud.get("battery", u.battery))
		u.cargo_f = float(ud.get("cargo_f", 0.0))
		u.cargo_a = float(ud.get("cargo_a", 0.0))
		u.target = null
		u.garrison = null
		u.route_target = null
		u.in_transport = null
		if u.role == "inf" and ud.has("soldiers"):
			var ss: Array = ud["soldiers"]
			for si in mini(ss.size(), u.soldiers.size()):
				var sd = u.soldiers[si]
				var sdat: Dictionary = ss[si]
				sd.alive = bool(sdat.get("alive", true))
				sd.hp = float(sdat.get("hp", sd.hp))
				sd.ammo = float(sdat.get("ammo", sd.ammo))
				sd.grenades = int(sdat.get("grenades", sd.grenades))
				sd.suppress = float(sdat.get("suppress", 0.0))
				sd.morale = float(sdat.get("morale", 0.7))
				sd.fear = float(sdat.get("fear", 0.0))
				sd.stamina = float(sdat.get("stamina", 1.0))
				sd.satiety = float(sdat.get("satiety", 0.95))
				sd.xp = int(sdat.get("xp", 0))
				sd.bleeding = float(sdat.get("bleeding", 0.0))
				sd.position = Vector2(float(sdat.get("x", u.position.x)), float(sdat.get("y", u.position.y)))
			u._sync_from_soldiers()
		u.order = {"type": str(ud.get("order_type", "idle"))}
		if ud.has("order_x"):
			u.order["pos"] = Vector2(float(ud["order_x"]), float(ud["order_y"]))
		u.path = PackedVector2Array()
		u.path_i = 0
		if ud.has("metas"):
			for mk in ud["metas"].keys():
				u.set_meta(str(mk), ud["metas"][mk])
	# second pass: links between units/buildings
	var idx_map: Dictionary = {}
	var ui: int = 0
	for u in game.units:
		if is_instance_valid(u) and u.alive:
			idx_map[ui] = u
			ui += 1
	# saved unit list order matches game.units (alive) at snapshot time; rebuild by saved idx mapping
	var by_idx: Dictionary = {}
	for i in uins.size():
		if idx_map.has(i):
			by_idx[int(uins[i].get("idx", i))] = idx_map[i]
	for i in uins.size():
		if not idx_map.has(i):
			continue
		var ud2: Dictionary = uins[i]
		var u2 = idx_map[i]
		if ud2.has("garrison_b"):
			var bi: int = int(ud2["garrison_b"])
			if bi >= 0 and bi < game.world.buildings.size():
				var b = game.world.buildings[bi]
				u2.order_garrison(b)
				u2.garrison = b
				b.add_garrison(u2)
				u2.position = b.position
		if ud2.has("route_b"):
			var bi2: int = int(ud2["route_b"])
			if bi2 >= 0 and bi2 < game.world.buildings.size():
				u2.route_target = game.world.buildings[bi2]
		if ud2.has("order_target"):
			var ti: int = int(ud2["order_target"])
			if ti >= 0 and ti < game.units.size() and is_instance_valid(game.units[ti]):
				u2.target = game.units[ti]
				u2.order["target"] = game.units[ti]
	# building garrisons (index-based after all units exist)
	var bins: Array = d.get("buildings", [])
	for bi3 in mini(bins.size(), game.world.buildings.size()):
		var garr: Array = bins[bi3].get("garrison", [])
		var b3 = game.world.buildings[bi3]
		b3.garrison.clear()
		for gi in garr:
			var uidx: int = int(gi)
			if uidx >= 0 and uidx < game.units.size() and is_instance_valid(game.units[uidx]):
				var gu = game.units[uidx]
				if gu.garrison == null:
					gu.garrison = b3
					b3.garrison.append(gu)
	game.soldiers.clear()
	for u in game.units:
		if u.role == "inf":
			for sd in u.soldiers:
				if sd.alive:
					game.soldiers.append(sd)
	game._sgrid.clear()
	game._sgrid_t = 0.0


func _restore_modules(d: Dictionary) -> void:
	var m: Dictionary = d.get("mods", {})
	if m.has("tech") and game.tech != null:
		var td: Dictionary = m["tech"]
		game.tech.done = [{}, {}]
		game.tech.upgrades = [{}, {}]
		var dn: Array = td.get("done", [{}, {}])
		for t in 2:
			for k in dn[t].keys():
				game.tech.done[t][str(k)] = bool(dn[t][k])
		var up: Array = td.get("upgrades", [{}, {}])
		for t in 2:
			for k in up[t].keys():
				game.tech.upgrades[t][str(k)] = bool(up[t][k])
		var cur_a: Array = td.get("cur", ["", ""])
		var pr_a: Array = td.get("prog", [0.0, 0.0])
		for t in 2:
			game.tech.cur[t] = str(cur_a[t])
			game.tech.prog[t] = float(pr_a[t])
	if m.has("automation") and game.automation != null:
		var rr: Array = m["automation"].get("rules", [{}, {}])
		for t in 2:
			game.automation.rules[t] = {}
			for k in rr[t].keys():
				game.automation.rules[t][str(k)] = str(rr[t][k])
	if m.has("civilians") and game.civilians != null:
		var cd: Dictionary = m["civilians"]
		var cs: Array = cd.get("cities", [])
		for i in mini(cs.size(), game.civilians.cities.size()):
			var c: Dictionary = game.civilians.cities[i]
			var si: Dictionary = cs[i]
			for k in ["attitude", "fear", "supplies", "siege", "siege_by", "owner", "roe", "surrender_t", "cap_t", "hunger_t", "civ_loss", "partisan", "evac", "capitulated", "pop", "threatened"]:
				if si.has(k):
					c[k] = si[k]
			if c.has("attitude") and c["attitude"] is Dictionary:
				c["attitude"] = {"0": float(c["attitude"].get("0", 0.0)), "1": float(c["attitude"].get("1", 0.0))}
			c["siege"] = bool(c.get("siege", false))
			c["evac"] = bool(c.get("evac", false))
			c["capitulated"] = bool(c.get("capitulated", false))
			c["threatened"] = bool(c.get("threatened", false))
		game.civilians.reputation = [float(cd.get("reputation", [0, 0])[0]), float(cd.get("reputation", [0, 0])[1])]
		game.civilians.condemned = [bool(cd.get("condemned", [false, false])[0]), bool(cd.get("condemned", [false, false])[1])]
		game.civilians.war_crimes = cd.get("war_crimes", [])
	if m.has("giant") and game.giant != null:
		var gd: Dictionary = m["giant"]
		game.giant.active = bool(gd.get("active", true))
		game.giant.quiet = bool(gd.get("quiet", false))
		game.giant.escalation = int(gd.get("escalation", 0))
		game.giant.quiet_time = float(gd.get("quiet_time", Data.GIANT_QUIET))
		game.giant.light_waves = int(gd.get("light_waves", 0))
		game.giant.last_light_t = float(gd.get("last_light_t", -999.0))
		game.giant.power_attacks = int(gd.get("power_attacks", 0))
		game.giant.power_waves = int(gd.get("power_waves", 0))
		game.giant.next_power_t = float(gd.get("next_power_t", Data.GIANT_POWER_FIRST))
		game.giant.pending_attack = gd.get("pending_attack", {}).duplicate(true)
		game.giant.threatened_city = int(gd.get("threatened_city", -1))
		game.giant.autosave_acc = float(gd.get("autosave_acc", 0.0))
		game.giant.autosave_count = int(gd.get("autosave_count", 0))
		game.giant.industry_goal = bool(gd.get("industry_goal", false))
		var ac: Array = gd.get("army_counts", [0, 0])
		game.giant.army_counts = [int(ac[0]), int(ac[1])]
		game.giant.front_mid = Vector2(float(gd.get("front_mid_x", 0.0)), float(gd.get("front_mid_y", 0.0)))
		game.giant.front_dir = Vector2(float(gd.get("front_dir_x", 1.0)), float(gd.get("front_dir_y", 0.0)))
	if m.has("terrain") and game.terrain != null:
		var tr: Dictionary = m["terrain"]
		game.terrain.fire_t.clear()
		for k in tr.get("fire_t", {}).keys():
			game.terrain.fire_t[int(str(k))] = float(tr["fire_t"][k])
		game.terrain.dyn_cells.clear()
		for k in tr.get("dyn_cells", {}).keys():
			game.terrain.dyn_cells[int(str(k))] = int(tr["dyn_cells"][k])
		game.terrain.crater_marks.clear()
		for cid in tr.get("crater_marks", []):
			game.terrain.crater_marks[int(cid)] = true
		game.terrain.cleared_vege.clear()
		for pair in tr.get("cleared_vege", []):
			game.terrain.cleared_vege.append(Vector2i(int(pair[0]), int(pair[1])))
		var gu: Array = tr.get("gas_used", [])
		game.terrain.gas_used = gu.duplicate()
		game.terrain.dyn_ver = int(game.terrain.dyn_ver) + 1
	if m.has("infra") and game.infra != null:
		var ir: Dictionary = m["infra"]
		game.infra.power_ever = ir.get("power_ever", [false, false])
		game.infra.blackout = ir.get("blackout", [0.0, 0.0])
	if m.has("prisoners") and game.prisoners != null:
		var pr2: Dictionary = m["prisoners"]
		game.prisoners.pows_held = [int(pr2.get("pows_held", [0, 0])[0]), int(pr2.get("pows_held", [0, 0])[1])]
		game.prisoners.officers = [int(pr2.get("officers", [0, 0])[0]), int(pr2.get("officers", [0, 0])[1])]
	if m.has("links") and game.links != null:
		game.links.auto_fires = int(m["links"].get("auto_fires", 0))
		game.links.links.clear()
	if m.has("logistics") and game.logistics != null:
		game.logistics.auto_routes = int(m["logistics"].get("auto_routes", 0))
	if m.has("squad_ai") and game.squad_ai != null:
		game.squad_ai.auto_enabled = bool(m["squad_ai"].get("auto_enabled", false))
	if m.has("combat2") and game.combat2 != null:
		var c2: Dictionary = m["combat2"]
		game.combat2.floors_collapsed = int(c2.get("floors_collapsed", 0))
		game.combat2.room_clears_done = int(c2.get("room_clears_done", 0))
		game.combat2.room_exchanges = int(c2.get("room_exchanges", 0))
	if m.has("air") and game.air != null:
		var ad: Dictionary = m["air"]
		game.air.ops.clear()
		game.air.strikes_warned = int(ad.get("strikes_warned", 0))
		game.air.landed_refueled = int(ad.get("landed_refueled", 0))
		game.air.evac_saved = int(ad.get("evac_saved", 0))
		game.air.transports_done = int(ad.get("transports_done", 0))
		game.air.shot_down = int(ad.get("shot_down", 0))


func load_text(txt: String) -> bool:
	return restore(txt)
