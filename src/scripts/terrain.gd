extends RefCounted
## terrain.gd — Wave 2 module "terrain": fire spread, craters, dense-forest clearing,
## climate effects and gas-cloud plumbing.

const Data = preload("res://scripts/data.gd")
const GasContent = preload("res://scripts/content/gas.gd")

var game = null
var fire_t: Dictionary = {}      # cell idx -> seconds left
var dyn_cells: Dictionary = {}   # idx -> 1 burning, 2 burned/crater (decals)
var crater_marks: Dictionary = {} # idx -> true (crater decal)
var cleared_vege: Array = []     # Vector2i cells whose trees must be hidden
var gas_clouds: Array = []
var dyn_ver: int = 0
var gas_used: Array = []
var _spread_acc: float = 0.0
var _dmg_acc: float = 0.0
var _rng := RandomNumberGenerator.new()
var _fire_told: bool = false


func setup(g) -> void:
	game = g
	_rng.seed = 424242
	reset()


func reset() -> void:
	fire_t.clear()
	dyn_cells.clear()
	crater_marks.clear()
	cleared_vege.clear()
	gas_clouds.clear()
	gas_used.clear()
	dyn_ver += 1
	_spread_acc = 0.0
	_dmg_acc = 0.0
	_fire_told = false
	if game != null and game.world != null and game.world.burn.size() == game.world.N:
		for idx in range(game.world.N):
			if game.world.burn[idx] != 0 or game.world.crater[idx] != 0:
				game.world.burn[idx] = 0
				game.world.crater[idx] = 0


# ------------------------------------------------------------ climate
func climate_at_pos(pos: Vector2) -> int:
	if int(Data.MAPH) < 300:
		return 0
	var ny: float = clampf(pos.y / (float(Data.MAPH) * 32.0), 0.0, 1.0)
	if ny < 0.30:
		return 1   # cold north
	if ny > 0.72:
		return 2   # hot south
	return 0


func fuel_mult(pos: Vector2) -> float:
	return Data.COLD_FUEL_MULT if climate_at_pos(pos) == 1 else 1.0


func fire_mult(pos: Vector2) -> float:
	var cl: int = climate_at_pos(pos)
	if cl == 2:
		return Data.HOT_FIRE_MULT
	if cl == 1:
		return Data.COLD_FIRE_MULT
	return 1.0


# ------------------------------------------------------------ fire
func _fire_dur_for(g: int) -> float:
	match g:
		Data.G_FOREST_DENSE:
			return float(Data.FIRE_DUR["dense"])
		Data.G_FOREST:
			return float(Data.FIRE_DUR["forest"])
		Data.G_FIELD:
			return float(Data.FIRE_DUR["field"])
		Data.G_GRASS:
			return float(Data.FIRE_DUR["grass"])
	return 0.0


func is_burning_cell(c: Vector2i) -> bool:
	if not game.world.in_bounds(c.x, c.y):
		return false
	return fire_t.has(c.y * int(Data.MAPW) + c.x)


func _ignite_cell(x: int, y: int) -> bool:
	var w = game.world
	if not w.in_bounds(x, y):
		return false
	var i: int = y * w.MAPW + x
	if w.bi[i] != 0 or fire_t.has(i):
		return false
	var dur: float = _fire_dur_for(int(w.ground[i]))
	if dur <= 0.0:
		return false
	if fire_t.size() >= 1200:
		return false
	w.burn[i] = 1
	fire_t[i] = dur
	dyn_cells[i] = 1
	dyn_ver += 1
	game.bus.emit("cell_ignited", {"cell": Vector2i(x, y)})
	return true


func ignite(pos: Vector2, radius: float = 0.0) -> int:
	var w = game.world
	var c0: Vector2i = w.cell_of(pos)
	if radius <= 0.0:
		return 1 if _ignite_cell(c0.x, c0.y) else 0
	var rr: int = int(ceil(radius / 32.0))
	var n: int = 0
	for dy in range(-rr, rr + 1):
		for dx in range(-rr, rr + 1):
			var c: Vector2i = Vector2i(c0.x + dx, c0.y + dy)
			if not w.in_bounds(c.x, c.y):
				continue
			if w.tile_center(c).distance_to(pos) > radius + 16.0:
				continue
			if _ignite_cell(c.x, c.y):
				n += 1
	if n > 0 and not _fire_told:
		_fire_told = true
		if game.state == "play":
			game.notify("Fire spreads through dry vegetation", Color(1.0, 0.65, 0.3))
	return n


func _spread_tick() -> void:
	if fire_t.is_empty():
		return
	var w = game.world
	var mw: int = int(Data.MAPW)
	var dirs: Array = [[1, 0, 0.34], [-1, 0, 0.12], [0, 1, 0.16], [0, -1, 0.20]]   # wind blows +x
	for idx in fire_t.keys():
		var x: int = int(idx) % mw
		var y: int = int(idx) / mw
		var cm: float = fire_mult(w.tile_center(Vector2i(x, y)))
		for dd in dirs:
			if _rng.randf() < float(dd[2]) * cm:
				_ignite_cell(x + int(dd[0]), y + int(dd[1]))


func _burn_out(idx: int) -> void:
	var w = game.world
	fire_t.erase(idx)
	w.burn[idx] = 2
	var mw: int = int(Data.MAPW)
	var x: int = int(idx) % mw
	var y: int = int(idx) / mw
	var g: int = int(w.ground[idx])
	if g == Data.G_FOREST_DENSE or g == Data.G_FOREST:
		w.ground[idx] = Data.G_MUD
		cleared_vege.append(Vector2i(x, y))
		w._sync_cell(x, y)
	dyn_cells[idx] = 2
	dyn_ver += 1
	game.bus.emit("cell_burned", {"cell": Vector2i(x, y), "ground": g})


# ------------------------------------------------------------ craters
func apply_crater(pos: Vector2, r_px: float) -> int:
	var w = game.world
	var r: float = clampf(r_px, 16.0, Data.CRATER_RADIUS_CAP)
	var c0: Vector2i = w.cell_of(pos)
	var rr: int = int(ceil(r / 32.0))
	var n: int = 0
	for dy in range(-rr, rr + 1):
		for dx in range(-rr, rr + 1):
			var c: Vector2i = Vector2i(c0.x + dx, c0.y + dy)
			if not w.in_bounds(c.x, c.y):
				continue
			if w.tile_center(c).distance_to(pos) > r:
				continue
			var i: int = c.y * int(Data.MAPW) + c.x
			if w.ground[i] == Data.G_WATER or w.strct[i] == Data.S_BRIDGE or w.strct[i] == Data.S_PONTOON or w.bi[i] != 0:
				continue
			var g0: int = int(w.ground[i])
			w.ground[i] = Data.G_MUD
			if w.elev[i] > 0:
				w.elev[i] = w.elev[i] - 1
			if w.strct[i] == Data.S_TRENCH:
				w.strct[i] = Data.S_NONE
			w.crater[i] = mini(255, int(w.crater[i]) + 140)
			if g0 == Data.G_FOREST_DENSE or g0 == Data.G_FOREST:
				cleared_vege.append(c)
			if fire_t.has(i):
				fire_t.erase(i)
				w.burn[i] = 0
			crater_marks[i] = true
			if g0 != Data.G_FOREST and g0 != Data.G_FOREST_DENSE:
				w.burn[i] = 2
			dyn_cells[i] = 2
			w._sync_cell(c.x, c.y)
			n += 1
	if n > 0:
		dyn_ver += 1
		game.bus.emit("crater_made", {"pos": pos, "radius": r, "cells": n})
	return n


# ------------------------------------------------------------ gas (plumbing)
func deploy_gas(pos: Vector2, kind: String = "chlorine", team: int = 0) -> bool:
	if not GasContent.GASES.has(kind):
		return false
	var gd: Dictionary = GasContent.GASES[kind]
	gas_clouds.append({"pos": pos, "kind": kind, "team": team, "t": 0.0, "dur": float(gd["dur"]), "r": float(gd["radius"])})
	if not gas_used.has(team):
		gas_used.append(team)
	game.bus.emit("gas_deployed", {"pos": pos, "kind": kind, "team": team})
	return true


func _gas_damage(dt: float) -> void:
	var i: int = gas_clouds.size() - 1
	while i >= 0:
		var cl: Dictionary = gas_clouds[i]
		cl["t"] = float(cl["t"]) + dt
		if float(cl["t"]) >= float(cl["dur"]):
			gas_clouds.remove_at(i)
			i -= 1
			continue
		var gd: Dictionary = GasContent.GASES.get(str(cl["kind"]), {})
		var dps: float = float(gd.get("dps", 4.0))
		for sd in game.soldiers.duplicate():
			if sd.alive and sd.position.distance_to(cl["pos"]) <= float(cl["r"]):
				sd.take_damage(dps * dt, 4.0, cl["pos"], "gas", game)
		i -= 1


# ------------------------------------------------------------ tick
func tick(dt: float) -> void:
	# burn timers
	if not fire_t.is_empty():
		for idx in fire_t.keys():
			if not fire_t.has(idx):
				continue
			var t: float = float(fire_t[idx]) - dt
			if t <= 0.0:
				_burn_out(int(idx))
			else:
				fire_t[idx] = t
	_spread_acc += dt
	while _spread_acc >= Data.FIRE_SPREAD_DT:
		_spread_acc -= Data.FIRE_SPREAD_DT
		_spread_tick()
	# periodic fire / gas damage
	_dmg_acc += dt
	while _dmg_acc >= 0.5:
		var step: float = minf(0.5, _dmg_acc)
		_dmg_acc -= step
		if not fire_t.is_empty():
			var w = game.world
			for u in game.units.duplicate():
				if not u.alive or u.role == "air" or u.role == "inf":
					continue
				var c: Vector2i = w.cell_of(u.position)
				if fire_t.has(c.y * int(Data.MAPW) + c.x):
					u.take_damage(Data.FIRE_DPS * step, 5.0, w.tile_center(c), "fire", game)
			if not game.soldiers.is_empty():
				for sd in game.soldiers.duplicate():
					if not sd.alive:
						continue
					var c2: Vector2i = w.cell_of(sd.position)
					if fire_t.has(c2.y * int(Data.MAPW) + c2.x):
						sd.take_damage(Data.FIRE_DPS * 0.8 * step, 5.0, sd.position, "fire", game)
		if not gas_clouds.is_empty():
			_gas_damage(step)


func stats() -> Dictionary:
	var hot: int = 0
	var dark: int = 0
	for v in dyn_cells.values():
		if int(v) == 1:
			hot += 1
		else:
			dark += 1
	return {"fires": fire_t.size(), "burning_cells": hot, "scars": dark, "gas": gas_clouds.size()}
