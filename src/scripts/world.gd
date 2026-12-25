extends Node2D
## World.gd — the 128x128 tile battlefield: terrain, structures, buildings, pathfinding.

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")
const BuildingScript = preload("res://scripts/building.gd")

const TS := 32
const MAPW := Data.MAPW
const MAPH := Data.MAPH
const N := Data.MAPW * Data.MAPH

var ground: PackedByteArray = PackedByteArray()
var elev: PackedByteArray = PackedByteArray()
var strct: PackedByteArray = PackedByteArray()
var scorch: PackedByteArray = PackedByteArray()
var solid: PackedByteArray = PackedByteArray()
var bi: PackedInt32Array = PackedInt32Array()
var buildings: Array = []
var bridge_hp: Dictionary = {}
var bridge_sites: Array = []
var map_id: String = "valley"
var map_seed: int = 0
var mines: Dictionary = {}
var mines_seen: Dictionary = {}
var smokes_ref: Array = []
var pontoon_t: Dictionary = {}
var pontoon_team: Dictionary = {}
var towns: Array = []
var astar := AStarGrid2D.new()
var astar_veh := AStarGrid2D.new()
var base_layer := TileMapLayer.new()
var over_layer := TileMapLayer.new()
var _rng := RandomNumberGenerator.new()
var _built := false
var dirty_cells: Array = []

const G_TILE := ["grass", "field", "forest", "town", "road", "water", "mud"]


func _init() -> void:
	ground.resize(N)
	elev.resize(N)
	elev.fill(0)
	strct.resize(N)
	scorch.resize(N)
	solid.resize(N)
	bi.resize(N)
	ground.fill(0)
	strct.fill(0)
	scorch.fill(0)
	solid.fill(0)
	bi.fill(0)


func build() -> void:
	if _built:
		return
	_built = true
	_setup_layers()
	_setup_astar()
	generate(Data.MAP_ID, Data.MAP_SEED)
	paint()


func _setup_layers() -> void:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TS, TS)
	var src := TileSetAtlasSource.new()
	src.texture = Art.tile_atlas()
	src.texture_region_size = Vector2i(TS, TS)
	for i in 48:
		src.create_tile(Vector2i(i % 8, int(i / 8)))
	ts.add_source(src, 0)
	base_layer.tile_set = ts
	over_layer.tile_set = ts
	base_layer.z_index = 0
	over_layer.z_index = 2
	base_layer.name = "Base"
	over_layer.name = "Over"
	add_child(base_layer)
	add_child(over_layer)


func _setup_astar() -> void:
	for a in [astar, astar_veh]:
		a.region = Rect2i(0, 0, MAPW, MAPH)
		a.cell_size = Vector2i(1, 1)
		a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		a.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		a.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		a.update()


# ------------------------------------------------------------ queries

func idx(cx: int, cy: int) -> int:
	return cy * MAPW + cx


func in_bounds(cx: int, cy: int) -> bool:
	return cx >= 0 and cy >= 0 and cx < MAPW and cy < MAPH


func cell_of(pos: Vector2) -> Vector2i:
	return Vector2i(clampi(int(pos.x) / TS, 0, MAPW - 1), clampi(int(pos.y) / TS, 0, MAPH - 1))


func tile_center(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * TS + TS * 0.5, cell.y * TS + TS * 0.5)


func ground_at(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return Data.G_WATER
	return ground[cy * MAPW + cx]


func elev_at(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return 0
	return elev[cy * MAPW + cx]


func _hill_blob(cx: int, cy: int, r: int) -> void:
	# real heightmap: level 1 at the rim up to level 4 at the crest
	var rf: float = float(r)
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			if not in_bounds(x, y):
				continue
			var dx: float = float(x - cx)
			var dy: float = float(y - cy)
			var d: float = sqrt(dx * dx + dy * dy)
			if d > rf:
				continue
			var lvl: int = 1 + int(round((1.0 - d / rf) * 3.1))
			lvl = clampi(lvl, 1, Data.ELEV_MAX)
			var i: int = idx(x, y)
			var g: int = ground[i]
			if g == Data.G_GRASS or g == Data.G_FIELD or g == Data.G_FOREST or g == Data.G_MUD:
				if lvl > elev[i]:
					elev[i] = lvl


func strct_at(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return Data.S_NONE
	return strct[cy * MAPW + cx]


func is_solid_cell(cell: Vector2i) -> bool:
	if not in_bounds(cell.x, cell.y):
		return true
	return solid[cell.y * MAPW + cell.x] != 0


func building_at(cell: Vector2i) -> BuildingScript:
	if not in_bounds(cell.x, cell.y):
		return null
	var i: int = bi[cell.y * MAPW + cell.x]
	if i <= 0 or i - 1 >= buildings.size():
		return null
	return buildings[i - 1]


func speed_mul(cell: Vector2i) -> float:
	if not in_bounds(cell.x, cell.y):
		return 0.0
	var i: int = cell.y * MAPW + cell.x
	if strct[i] == Data.S_BRIDGE or strct[i] == Data.S_PONTOON:
		return 1.0
	var g: int = ground[i]
	var m: float = Data.G_MOVE[g]
	if m <= 0.0:
		return 0.0
	if strct[i] == Data.S_TRENCH:
		m *= 0.75
	return m


func cover_at(cell: Vector2i, is_inf: bool) -> float:
	if not in_bounds(cell.x, cell.y):
		return 1.0
	var i: int = cell.y * MAPW + cell.x
	var c: float = 1.0
	if is_inf:
		c = Data.G_COVER[ground[i]]
	if strct[i] == Data.S_TRENCH and is_inf:
		c = minf(c, 1.0) * 0.30
	return c


func los(a: Vector2i, b: Vector2i) -> bool:
	var x0: int = a.x
	var y0: int = a.y
	var x1: int = b.x
	var y1: int = b.y
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	var step: int = 0
	var guard: int = 0
	var h_end: int = 0
	if in_bounds(x0, y0):
		h_end = maxi(h_end, elev[y0 * MAPW + x0])
	if in_bounds(x1, y1):
		h_end = maxi(h_end, elev[y1 * MAPW + x1])
	while guard < 400:
		guard += 1
		if x0 == x1 and y0 == y1:
			return true
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
		step += 1
		if x0 == x1 and y0 == y1:
			return true
		if step >= 2:
			if not in_bounds(x0, y0):
				return false
			var i: int = y0 * MAPW + x0
			if ground[i] == Data.G_FOREST:
				return false
			if bi[i] != 0:
				return false
			if elev[i] > h_end:
				return false
			for sm in smokes_ref:
				var sp: Vector2 = sm["pos"]
				var rr: float = float(sm["r"])
				var dxs: float = (float(x0) + 0.5) * float(Data.TS) - sp.x
				var dys: float = (float(y0) + 0.5) * float(Data.TS) - sp.y
				if dxs * dxs + dys * dys < rr * rr:
					return false
	return true


func astar_weight(cx: int, cy: int) -> float:
	var i: int = cy * MAPW + cx
	var w: float = Data.G_COST[ground[i]]
	if elev[i] != 0:
		w += 0.25
	if strct[i] == Data.S_TRENCH:
		w += 0.3
	elif strct[i] == Data.S_BRIDGE:
		w = 0.9
	elif strct[i] == Data.S_PONTOON:
		w = 1.05
	return w


func _sync_cell(cx: int, cy: int) -> void:
	dirty_cells.append(Vector2i(cx, cy))
	if not in_bounds(cx, cy):
		return
	var cell := Vector2i(cx, cy)
	var i: int = cy * MAPW + cx
	var is_solid: bool = (ground[i] == Data.G_WATER and strct[i] != Data.S_BRIDGE and strct[i] != Data.S_PONTOON) or bi[i] != 0
	solid[i] = 1 if is_solid else 0
	astar.set_point_solid(cell, is_solid)
	if not is_solid:
		astar.set_point_weight_scale(cell, astar_weight(cx, cy))
	var veh_solid: bool = is_solid or ground[i] == Data.G_FOREST
	astar_veh.set_point_solid(cell, veh_solid)
	if not veh_solid:
		astar_veh.set_point_weight_scale(cell, astar_weight(cx, cy))


func _sync_all() -> void:
	for cy in MAPH:
		for cx in MAPW:
			_sync_cell(cx, cy)


func cell_blocks(cell: Vector2i, for_veh: bool) -> bool:
	if is_solid_cell(cell):
		return true
	if for_veh and ground[cell.y * MAPW + cell.x] == Data.G_FOREST:
		return true
	return false


func _free_near_c(cell: Vector2i, for_veh: bool) -> Vector2i:
	if not cell_blocks(cell, for_veh):
		return cell
	for r in range(1, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var c := Vector2i(cell.x + dx, cell.y + dy)
				if in_bounds(c.x, c.y) and not cell_blocks(c, for_veh):
					return c
	return Vector2i(-1, -1)


func find_path(from: Vector2, to: Vector2, for_veh: bool = false) -> PackedVector2Array:
	var a: Vector2i = cell_of(from)
	var b: Vector2i = cell_of(to)
	if cell_blocks(a, for_veh):
		a = _free_near_c(a, for_veh)
	if cell_blocks(b, for_veh):
		b = _free_near_c(b, for_veh)
	if a.x < 0 or b.x < 0 or cell_blocks(a, for_veh) or cell_blocks(b, for_veh):
		return PackedVector2Array()
	var grid: AStarGrid2D = astar_veh if for_veh else astar
	var cells: PackedVector2Array = grid.get_point_path(a, b)
	if cells.is_empty():
		return PackedVector2Array()
	var out := PackedVector2Array()
	for i in cells.size():
		var c: Vector2i = Vector2i(cells[i])
		out.append(tile_center(c))
	if out.size() > 0 and not for_veh:
		out[out.size() - 1] = _free_point_near(to)
	return out


func _free_near(cell: Vector2i) -> Vector2i:
	for r in range(1, 9):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var c := Vector2i(cell.x + dx, cell.y + dy)
				if in_bounds(c.x, c.y) and not is_solid_cell(c):
					return c
	return cell


func _free_point_near(pos: Vector2) -> Vector2:
	var c: Vector2i = cell_of(pos)
	if not is_solid_cell(c):
		return pos
	return tile_center(_free_near(c))


func nearest_free_cell(cell: Vector2i) -> Vector2i:
	return _free_near(cell)


func nearest_free_point(pos: Vector2) -> Vector2:
	return _free_point_near(pos)


# ------------------------------------------------------------ terrain edits

func set_trench(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var i: int = cy * MAPW + cx
	if bi[i] != 0 or strct[i] != Data.S_NONE or ground[i] == Data.G_WATER:
		return false
	strct[i] = Data.S_TRENCH
	_sync_cell(cx, cy)
	_refresh_around(cx, cy)
	return true


func set_rail(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var i: int = cy * MAPW + cx
	if bi[i] != 0 or strct[i] != Data.S_NONE or ground[i] == Data.G_WATER:
		return false
	strct[i] = Data.S_RAIL
	_sync_cell(cx, cy)
	_refresh_around(cx, cy)
	return true


func set_bridge(cx: int, cy: int, hp: float = -1.0) -> bool:
	if not in_bounds(cx, cy):
		return false
	var i: int = cy * MAPW + cx
	if bi[i] != 0 or ground[i] != Data.G_WATER or strct[i] == Data.S_BRIDGE:
		return false
	strct[i] = Data.S_BRIDGE
	bridge_hp[i] = Data.BRIDGE_HP if hp < 0.0 else hp
	_sync_cell(cx, cy)
	_refresh_around(cx, cy)
	return true


func add_mine(cx: int, cy: int, team: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var i: int = cy * MAPW + cx
	if mines.has(i) or bi[i] != 0 or ground[i] == Data.G_WATER or strct[i] != Data.S_NONE:
		return false
	mines[i] = team
	dirty_cells.append(Vector2i(cx, cy))
	return true


func remove_mine_at(cx: int, cy: int) -> bool:
	var i: int = cy * MAPW + cx
	if not mines.has(i):
		return false
	mines.erase(i)
	mines_seen.erase(i)
	dirty_cells.append(Vector2i(cx, cy))
	return true


func mine_known(i: int, team: int) -> bool:
	if not mines.has(i):
		return false
	if int(mines[i]) == team:
		return true
	return (int(mines_seen.get(i, 0)) & (1 << team)) != 0


func mark_mine_seen(i: int, team: int) -> bool:
	if not mines.has(i):
		return false
	var bit: int = 1 << team
	var cur: int = int(mines_seen.get(i, 0))
	if (cur & bit) != 0:
		return false
	mines_seen[i] = cur | bit
	if team == 0:
		dirty_cells.append(Vector2i(i % MAPW, int(i / MAPW)))
	return true


func set_pontoon(cx: int, cy: int, team: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var i: int = cy * MAPW + cx
	if bi[i] != 0 or ground[i] != Data.G_WATER or strct[i] == Data.S_PONTOON or strct[i] == Data.S_BRIDGE:
		return false
	strct[i] = Data.S_PONTOON
	pontoon_t[i] = Data.PONTOON_TTL
	pontoon_team[i] = team
	_sync_cell(cx, cy)
	_refresh_around(cx, cy)
	return true


func remove_pontoon(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var i: int = cy * MAPW + cx
	if strct[i] != Data.S_PONTOON:
		return false
	strct[i] = Data.S_NONE
	pontoon_t.erase(i)
	pontoon_team.erase(i)
	_sync_cell(cx, cy)
	_refresh_around(cx, cy)
	return true


func damage_bridge(cx: int, cy: int, dmg: float) -> bool:
	if not in_bounds(cx, cy):
		return false
	var i: int = cy * MAPW + cx
	if strct[i] != Data.S_BRIDGE:
		return false
	var hp: float = float(bridge_hp.get(i, Data.BRIDGE_HP)) - dmg
	if hp <= 0.0:
		return collapse_bridge(cx, cy)
	bridge_hp[i] = hp
	return false


func collapse_bridge(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var i: int = cy * MAPW + cx
	if strct[i] != Data.S_BRIDGE:
		return false
	strct[i] = Data.S_NONE
	bridge_hp.erase(i)
	_sync_cell(cx, cy)
	_refresh_around(cx, cy)
	return true


func bridge_hp_at(cx: int, cy: int) -> float:
	var i: int = cy * MAPW + cx
	return float(bridge_hp.get(i, 0.0))


func _trench_kind(cx: int, cy: int) -> String:
	var l: bool = strct_at(cx - 1, cy) == Data.S_TRENCH
	var r: bool = strct_at(cx + 1, cy) == Data.S_TRENCH
	var u: bool = strct_at(cx, cy - 1) == Data.S_TRENCH
	var d: bool = strct_at(cx, cy + 1) == Data.S_TRENCH
	if l and r:
		return "trench_lr"
	if r:
		return "trench_l"
	if l:
		return "trench_r"
	if u or d:
		return "trench_v"
	return "trench"


func _rail_kind(cx: int, cy: int) -> String:
	var l: bool = strct_at(cx - 1, cy) == Data.S_RAIL
	var r: bool = strct_at(cx + 1, cy) == Data.S_RAIL
	var u: bool = strct_at(cx, cy - 1) == Data.S_RAIL
	var d: bool = strct_at(cx, cy + 1) == Data.S_RAIL
	if (u or d) and not (l or r):
		return "rail_v"
	return "rail"


func _refresh_around(cx: int, cy: int) -> void:
	_redraw_over(cx, cy)
	_redraw_over(cx - 1, cy)
	_redraw_over(cx + 1, cy)
	_redraw_over(cx, cy - 1)
	_redraw_over(cx, cy + 1)


func add_scorch_at(pos: Vector2) -> void:
	var c: Vector2i = cell_of(pos)
	if in_bounds(c.x, c.y) and scorch[c.y * MAPW + c.x] == 0:
		scorch[c.y * MAPW + c.x] = 1
		_redraw_over(c.x, c.y)


func _variant(cx: int, cy: int, name: String, count: int) -> int:
	if count <= 1:
		return 0
	var h: int = cx * 374761393 + cy * 668265263
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return absi(h) % count


func _redraw_over(cx: int, cy: int) -> void:
	if not in_bounds(cx, cy):
		return
	var cell := Vector2i(cx, cy)
	var i: int = cy * MAPW + cx
	var s: int = strct[i]
	if s == Data.S_TRENCH:
		var tk: String = _trench_kind(cx, cy)
		over_layer.set_cell(cell, 0, Art.atlas_coords(int(Art.ATLAS[tk]) + _variant(cx, cy, tk, int(Art.VARIANTS[tk]))))
	elif s == Data.S_BRIDGE:
		over_layer.set_cell(cell, 0, Art.atlas_coords(Art.ATLAS["bridge"] + _variant(cx, cy, "bridge", 2)))
	elif s == Data.S_RAIL:
		var rk: String = _rail_kind(cx, cy)
		over_layer.set_cell(cell, 0, Art.atlas_coords(int(Art.ATLAS[rk]) + _variant(cx, cy, rk, int(Art.VARIANTS[rk]))))
	elif scorch[i] != 0:
		over_layer.set_cell(cell, 0, Art.atlas_coords(Art.ATLAS["scorch"] + _variant(cx, cy, "scorch", 2)))
	else:
		over_layer.set_cell(cell, -1)


func paint() -> void:
	for cy in MAPH:
		for cx in MAPW:
			var i: int = cy * MAPW + cx
			var name: String = G_TILE[ground[i]]
			if elev[i] != 0 and (ground[i] == Data.G_GRASS or ground[i] == Data.G_FIELD or ground[i] == Data.G_FOREST or ground[i] == Data.G_MUD):
				name = "hill"
			var v: int = _variant(cx, cy, name, int(Art.VARIANTS[name]))
			base_layer.set_cell(Vector2i(cx, cy), 0, Art.atlas_coords(int(Art.ATLAS[name]) + v))
			_redraw_over(cx, cy)


# ------------------------------------------------------------ buildings

func can_place(kind: String, cx: int, cy: int) -> bool:
	var def: Dictionary = Data.BUILDINGS[kind]
	var w: int = int(def["w"])
	var h: int = int(def["h"])
	# keep a 1-tile margin from the map border
	if cx < 1 or cy < 1 or cx + w > MAPW - 1 or cy + h > MAPH - 1:
		return false
	for y in range(cy, cy + h):
		for x in range(cx, cx + w):
			var i: int = y * MAPW + x
			if bi[i] != 0:
				return false
			var g: int = ground[i]
			if g == Data.G_WATER:
				return false
			if strct[i] == Data.S_RAIL or strct[i] == Data.S_TRENCH:
				return false
	return true


func add_building(kind: String, cx: int, cy: int, team: int) -> BuildingScript:
	var def: Dictionary = Data.BUILDINGS[kind]
	var w: int = int(def["w"])
	var h: int = int(def["h"])
	var b: BuildingScript = BuildingScript.new()
	b.kind = kind
	b.team = team
	b.cx = cx
	b.cy = cy
	b.w = w
	b.h = h
	add_child(b)
	b.setup(self)
	for y in range(cy, cy + h):
		for x in range(cx, cx + w):
			if in_bounds(x, y):
				bi[y * MAPW + x] = buildings.size() + 1
	buildings.append(b)
	b.idx = buildings.size() - 1
	for y in range(cy, cy + h):
		for x in range(cx, cx + w):
			_sync_cell(x, y)
	return b


func remove_building(b: BuildingScript) -> void:
	var k: int = buildings.find(b)
	if k < 0:
		return
	buildings.remove_at(k)
	for i in buildings.size():
		buildings[i].idx = i
	for y in range(b.cy, b.cy + b.h):
		for x in range(b.cx, b.cx + b.w):
			if in_bounds(x, y):
				bi[y * MAPW + x] = 0
				_sync_cell(x, y)
	for i in range(buildings.size()):
		# rebuild bi after index shifts
		var ob: BuildingScript = buildings[i]
		for yy in range(ob.cy, ob.cy + ob.h):
			for xx in range(ob.cx, ob.cx + ob.w):
				if in_bounds(xx, yy):
					bi[yy * MAPW + xx] = i + 1
	b.queue_free()


func capture_building(b: BuildingScript, team: int) -> void:
	b.team = team


# ------------------------------------------------------------ generation

func generate(map_id_: String = "valley", map_seed_: int = 0) -> void:
	map_id = map_id_
	map_seed = map_seed_
	_rng.seed = Data.SEED if map_seed_ == 0 else int(map_seed_)
	mines.clear()
	mines_seen.clear()
	ground.fill(Data.G_GRASS)
	elev.fill(0)
	strct.fill(Data.S_NONE)
	scorch.fill(0)
	bi.fill(0)
	bridge_hp.clear()
	bridge_sites.clear()
	towns.clear()
	buildings.clear()

	# fields and mud patches
	for i in 26:
		_blob(_rng.randi_range(8, MAPW - 8), _rng.randi_range(8, MAPH - 8), _rng.randi_range(5, 11), Data.G_FIELD)
	for i in 14:
		_blob(_rng.randi_range(6, MAPW - 6), _rng.randi_range(6, MAPH - 6), _rng.randi_range(2, 5), Data.G_MUD)

	# river down the middle
	var river_half: int = 4 if map_id == "river" else 2
	for y in MAPH:
		var rivx: int = int(92.0 + 9.0 * sin(float(y) * 0.07) + 3.0 * sin(float(y) * 0.21))
		for dx in range(-river_half, river_half + 1):
			if in_bounds(rivx + dx, y):
				ground[idx(rivx + dx, y)] = Data.G_WATER

	# forests, away from bases, towns and the river
	for i in (22 if map_id == "city" else 40):
		var fx: int = _rng.randi_range(6, MAPW - 6)
		var fy: int = _rng.randi_range(6, MAPH - 6)
		if _dist(fx, fy, 12, 142) < 16 or _dist(fx, fy, 180, 28) < 16 or _dist(fx, fy, 118, 100) < 20 or _dist(fx, fy, 54, 148) < 17:
			continue
		if absf(float(fx) - (92.0 + 9.0 * sin(float(fy) * 0.07))) < 11.0:
			continue
		_blob(fx, fy, _rng.randi_range(3, 8), Data.G_FOREST)

	# two towns
	_blob(118, 100, 22 if map_id == "city" else 15, Data.G_TOWN)
	_blob(54, 148, 12, Data.G_TOWN)

	# roads (with bridges over water)
	_road_h(100, 4, 188)
	_road_h(52, 4, 188)
	_road_h(148, 20, 150)
	_road_v(118, 88, 150)
	_road_v(54, 100, 148)
	_road_v(12, 52, 146)
	_road_v(180, 28, 52)

	# bases cleared
	_clear_circle(12, 142, 12)
	_clear_circle(180, 28, 12)

	# high ground (hills): vision + sniper range bonus
	for i in 12:
		var hx: int = _rng.randi_range(8, MAPW - 8)
		var hy: int = _rng.randi_range(8, MAPH - 8)
		if _dist(hx, hy, 12, 142) < 16 or _dist(hx, hy, 180, 28) < 16:
			continue
		_hill_blob(hx, hy, _rng.randi_range(4, 8))

	_sync_all()
	paint()

	# record prebuilt bridge sites + hp
	for y in MAPH:
		for x in MAPW:
			if strct[idx(x, y)] == Data.S_BRIDGE:
				bridge_hp[idx(x, y)] = 230.0
				bridge_sites.append(Vector2i(x, y))

	# pre-laid rail from each HQ toward its forward station
	for c in _rail_line(Vector2i(14, 142), Vector2i(24, 142)):
		_force_rail(c)
	for c in _rail_line(Vector2i(24, 142), Vector2i(24, 94)):
		_force_rail(c)
	for c in _rail_line(Vector2i(24, 94), Vector2i(39, 94)):
		_force_rail(c)
	for c in _rail_line(Vector2i(177, 28), Vector2i(158, 28)):
		_force_rail(c)
	for c in _rail_line(Vector2i(158, 28), Vector2i(158, 58)):
		_force_rail(c)
	for c in _rail_line(Vector2i(158, 58), Vector2i(153, 58)):
		_force_rail(c)

	# HQs
	add_building("hq", 10, 140, Data.NATO)
	add_building("hq", 178, 26, Data.OPFOR)

	# strategic buildings
	_place("oil", 26, 122, -1)
	_place("oil", 18, 108, -1)
	_place("oil", 34, 134, -1)
	_place("oil", 44, 164, -1)
	_place("oil", 148, 74, -1)
	_place("oil", 158, 62, -1)
	_place("oil", 142, 86, -1)
	_place("oil", 166, 70, -1)
	_place("factory", 32, 118, -1)
	_place("factory", 60, 84, -1)
	_place("factory", 156, 60, -1)
	_place("factory", 132, 72, -1)
	_place("station", 40, 93, -1)
	_place("station", 150, 57, -1)
	_place("station", 70, 152, -1)
	_place("station", 132, 104, -1)
	# bunkers guarding the three bridge approaches
	_place("bunker", 72, 48, -1)
	_place("bunker", 92, 48, -1)
	_place("bunker", 88, 104, -1)
	_place("bunker", 104, 104, -1)
	_place("bunker", 68, 144, -1)
	_place("bunker", 88, 144, -1)

	# towns: houses claim the town
	_town(0, "ALDENHOF", 118, 100, 22 if map_id == "city" else 15, 34 if map_id == "city" else 16)
	_town(1, "STEINBACH", 54, 148, 12, 10)

	# river map: the southern crossing is washed out, only the two northern bridges remain
	if map_id == "river":
		for y in MAPH:
			for x in MAPW:
				if strct[idx(x, y)] == Data.S_BRIDGE and absi(y - 148) <= 3:
					strct[idx(x, y)] = Data.S_NONE
		_sync_all()
		paint()

	# guarantee HQ-to-HQ connectivity
	if astar.get_id_path(Vector2i(12, 142), Vector2i(180, 28)).is_empty():
		for x in range(14, 178):
			var cy: int = int(lerpf(142.0, 28.0, float(x - 14) / 164.0))
			for dy in range(-2, 3):
				if in_bounds(x, cy + dy):
					var i2: int = idx(x, cy + dy)
					if bi[i2] == 0 and ground[i2] != Data.G_WATER:
						ground[i2] = Data.G_GRASS
						_sync_cell(x, cy + dy)
		paint()


func _town(ti: int, tname: String, cx: int, cy: int, r: int, n_houses: int) -> void:
	var t: Dictionary = {"id": ti, "name": tname, "cx": cx, "cy": cy, "r": r, "houses": []}
	towns.append(t)
	var placed: int = 0
	var tries: int = 0
	while placed < n_houses and tries < 900:
		tries += 1
		var hx: int = _rng.randi_range(cx - r + 2, cx + r - 3)
		var hy: int = _rng.randi_range(cy - r + 2, cy + r - 3)
		if _dist(hx, hy, cx, cy) > float(r - 2):
			continue
		if not can_place("house", hx, hy):
			continue
		var ok: bool = true
		for y in range(hy, hy + 2):
			for x in range(hx, hx + 2):
				if ground_at(x, y) != Data.G_TOWN:
					ok = false
		if not ok:
			continue
		var b = add_building("house", hx, hy, -1)
		b.town_id = ti
		t["houses"].append(b)
		placed += 1


func _dist(x0: int, y0: int, x1: int, y1: int) -> float:
	var dx: float = float(x0 - x1)
	var dy: float = float(y0 - y1)
	return sqrt(dx * dx + dy * dy)


func _blob(cx: int, cy: int, r: int, g: int) -> void:
	var r2: float = float(r * r)
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			if not in_bounds(x, y):
				continue
			var dx: float = float(x - cx)
			var dy: float = float(y - cy)
			var d: float = dx * dx + dy * dy
			if d <= r2 * (0.75 + 0.5 * _rng.randf()):
				if ground[idx(x, y)] != Data.G_WATER:
					ground[idx(x, y)] = g


func _clear_circle(cx: int, cy: int, r: int) -> void:
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			if in_bounds(x, y) and _dist(x, y, cx, cy) <= float(r):
				if ground[idx(x, y)] != Data.G_WATER:
					ground[idx(x, y)] = Data.G_GRASS


func _road_h(cy: int, x0: int, x1: int) -> void:
	for x in range(x0, x1 + 1):
		for dy in range(-1, 2):
			var y: int = cy + dy
			if not in_bounds(x, y):
				continue
			var i: int = idx(x, y)
			if ground[i] == Data.G_WATER:
				strct[i] = Data.S_BRIDGE
			else:
				ground[i] = Data.G_ROAD


func _road_v(cx: int, y0: int, y1: int) -> void:
	for y in range(y0, y1 + 1):
		for dx in range(-1, 2):
			var x: int = cx + dx
			if not in_bounds(x, y):
				continue
			var i: int = idx(x, y)
			if ground[i] == Data.G_WATER:
				strct[i] = Data.S_BRIDGE
			else:
				ground[i] = Data.G_ROAD


func _touches_water(x: int, y: int) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if ground_at(x + d.x, y + d.y) == Data.G_WATER:
			return true
	return false


func _rail_line(a: Vector2i, b: Vector2i) -> Array:
	var out: Array = []
	var cur: Vector2i = a
	var guard: int = 0
	while cur != b and guard < 500:
		guard += 1
		out.append(cur)
		if cur.x != b.x:
			cur.x += signi(b.x - cur.x)
		elif cur.y != b.y:
			cur.y += signi(b.y - cur.y)
	out.append(b)
	return out


func _force_rail(c: Vector2i) -> void:
	if not in_bounds(c.x, c.y):
		return
	var i: int = idx(c.x, c.y)
	if ground[i] == Data.G_WATER or bi[i] != 0 or strct[i] != Data.S_NONE:
		return
	strct[i] = Data.S_RAIL
	_redraw_over(c.x, c.y)


func _place(kind: String, cx: int, cy: int, team: int) -> BuildingScript:
	var def: Dictionary = Data.BUILDINGS[kind]
	var w: int = int(def["w"])
	var h: int = int(def["h"])
	var tries: int = 0
	while tries < 60 and not can_place(kind, cx, cy):
		var jx: int = _rng.randi_range(-5, 5)
		var jy: int = _rng.randi_range(-5, 5)
		if can_place(kind, cx + jx, cy + jy):
			cx += jx
			cy += jy
			break
		cx += 1
		tries += 1
		if cx + w >= MAPW - 1:
			cx = 4
			cy += 1
	return add_building(kind, cx, cy, team)