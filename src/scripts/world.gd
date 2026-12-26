extends Node2D
## World.gd — the 128x128 tile battlefield: terrain, structures, buildings, pathfinding.

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")
const BuildingScript = preload("res://scripts/building.gd")

const MapDefs = preload("res://scripts/mapdefs.gd")
const TS := 32
# Runtime dimensions (updated by _apply_dims / Data.set_map); never parse-time consts.
var MAPW: int = 256
var MAPH: int = 256
var N: int = 65536

var ground: PackedByteArray = PackedByteArray()
var elev: PackedByteArray = PackedByteArray()
var strct: PackedByteArray = PackedByteArray()
var scorch: PackedByteArray = PackedByteArray()
var burn: PackedByteArray = PackedByteArray()   # 0 none, 1 burning, 2 burned
var crater: PackedByteArray = PackedByteArray() # 0..255 crater depth mark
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
var zones: Array = []
var checkpoint_slots: Array = []
var astar := AStarGrid2D.new()
var astar_veh := AStarGrid2D.new()
var base_layer := TileMapLayer.new()
var over_layer := TileMapLayer.new()
var _rng := RandomNumberGenerator.new()
var _built := false
var dirty_cells: Array = []
var giant_preplaced: bool = false
var giant_stats: Dictionary = {}

const G_TILE := ["grass", "field", "forest", "town", "road", "water", "mud", "forest"]


func _init() -> void:
	_apply_dims()


func _apply_dims() -> void:
	MAPW = int(Data.MAPW)
	MAPH = int(Data.MAPH)
	N = MAPW * MAPH
	if ground.size() != N:
		ground.resize(N)
		elev.resize(N)
		strct.resize(N)
		scorch.resize(N)
		burn.resize(N)
		crater.resize(N)
		solid.resize(N)
		bi.resize(N)
		ground.fill(0)
		elev.fill(0)
		strct.fill(Data.S_NONE)
		scorch.fill(0)
		burn.fill(0)
		crater.fill(0)
		solid.fill(0)
		bi.fill(0)
	if astar.region.size != Vector2i(MAPW, MAPH):
		astar.region = Rect2i(0, 0, MAPW, MAPH)
		astar_veh.region = Rect2i(0, 0, MAPW, MAPH)
		_setup_astar()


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
			var lvl: int = 1 + int(round((1.0 - d / rf) * (float(Data.ELEV_MAX - 1) + 0.1)))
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
			if ground[i] == Data.G_FOREST or ground[i] == Data.G_FOREST_DENSE:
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
	var veh_solid: bool = is_solid or ground[i] == Data.G_FOREST or ground[i] == Data.G_FOREST_DENSE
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
	if for_veh:
		var gv: int = ground[cell.y * MAPW + cell.x]
		if gv == Data.G_FOREST or gv == Data.G_FOREST_DENSE:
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
	if l and u:
		return "trench_lu"
	if r and u:
		return "trench_ru"
	if l and d:
		return "trench_ld"
	if r and d:
		return "trench_rd"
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
	if l and u:
		return "rail_lu"
	if r and u:
		return "rail_ru"
	if l and d:
		return "rail_ld"
	if r and d:
		return "rail_rd"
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
			if elev[i] != 0 and (ground[i] == Data.G_GRASS or ground[i] == Data.G_FIELD or ground[i] == Data.G_FOREST or ground[i] == Data.G_FOREST_DENSE or ground[i] == Data.G_MUD):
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

func _sx(v: float) -> int:
	return int(round(v * float(MAPW) / 192.0))


func _sy(v: float) -> int:
	return int(round(v * float(MAPH) / 192.0))


func _sc(v: float) -> int:
	# radii / sizes in tiles (geometric mean scale so circles stay circular at equal density)
	return int(round(v * sqrt(float(MAPW) * float(MAPH)) / 192.0))


func center() -> Vector2:
	return Vector2(float(MAPW) * float(TS) * 0.5, float(MAPH) * float(TS) * 0.5)


func _build_checkpoints(n: int, a: Vector2i, b: Vector2i) -> void:
	checkpoint_slots.clear()
	var pa: Vector2 = tile_center(a)
	var pb: Vector2 = tile_center(b)
	var d: Vector2 = pb - pa
	var side: Vector2 = Vector2(-d.y, d.x).normalized()
	for i in n:
		var t: float = (float(i) + 0.7) / float(n)
		var off: float = (30.0 + 22.0 * float(i % 3)) * (1.0 if i % 2 == 0 else -1.0)
		var p: Vector2 = pa + d * t + side * off
		p.x = clampf(p.x, float(TS) * 3.0, float(MAPW - 3) * float(TS))
		p.y = clampf(p.y, float(TS) * 3.0, float(MAPH - 3) * float(TS))
		checkpoint_slots.append(nearest_free_point(p))


func generate(map_id_: String = "valley", map_seed_: int = 0) -> void:
	map_id = map_id_
	map_seed = map_seed_
	if MapDefs.MAPS.has(map_id):
		Data.set_map(map_id)
	_apply_dims()
	_rng.seed = Data.SEED if map_seed_ == 0 else int(map_seed_)
	mines.clear()
	mines_seen.clear()
	ground.fill(Data.G_GRASS)
	elev.fill(0)
	strct.fill(Data.S_NONE)
	scorch.fill(0)
	burn.fill(0)
	crater.fill(0)
	bi.fill(0)
	bridge_hp.clear()
	bridge_sites.clear()
	towns.clear()
	zones.clear()
	buildings.clear()
	checkpoint_slots.clear()
	giant_preplaced = false
	giant_stats.clear()
	var md: Dictionary = MapDefs.get_def(map_id)
	var cnt: Dictionary = md.get("counts", {})
	var area_f: float = float(MAPW * MAPH) / (256.0 * 256.0)
	var k: float = float(MAPW) / 192.0

	# fields and mud patches
	for i in int(cnt.get("fields", 84)):
		_blob(_rng.randi_range(8, MAPW - 8), _rng.randi_range(8, MAPH - 8), _rng.randi_range(_sc(5), _sc(12)), Data.G_FIELD)
	for i in int(cnt.get("mud", 30)):
		_blob(_rng.randi_range(6, MAPW - 6), _rng.randi_range(6, MAPH - 6), _rng.randi_range(2, _sc(5)), Data.G_MUD)

	# river down the middle
	var river_half: int = 4 if map_id == "river" else 2
	for y in MAPH:
		var rivx: int = _sx(92.0) + int(k * (9.0 * sin(float(y) / k * 0.07) + 3.0 * sin(float(y) / k * 0.21)))
		for dx in range(-river_half, river_half + 1):
			if in_bounds(rivx + dx, y):
				ground[idx(rivx + dx, y)] = Data.G_WATER

	# forests, away from bases, towns and the river
	var town_spots: Array = [[118.0, 100.0, 22.0], [54.0, 148.0, 17.0], [62.0, 58.0, 16.0]]
	for i in int(cnt.get("forest", 92)):
		var fx: int = _rng.randi_range(6, MAPW - 6)
		var fy: int = _rng.randi_range(6, MAPH - 6)
		var bad: bool = _dist(fx, fy, _sx(12), _sy(142)) < _sc(16) or _dist(fx, fy, _sx(180), _sy(28)) < _sc(16)
		for ts in town_spots:
			if _dist(fx, fy, _sx(float(ts[0])), _sy(float(ts[1]))) < _sc(float(ts[2])) + 2:
				bad = true
		if bad:
			continue
		if absf(float(fx) - (float(_sx(92.0)) + k * 9.0 * sin(float(fy) / k * 0.07))) < 11.0 * k:
			continue
		_blob(fx, fy, _rng.randi_range(_sc(3), _sc(8)), Data.G_FOREST)

	# dense forest patches (Giant): impassable for vehicles until burned
	for i in int(cnt.get("dense", 0)):
		var dx0: int = _rng.randi_range(8, MAPW - 8)
		var dy0: int = _rng.randi_range(8, MAPH - 8)
		var bad2: bool = _dist(dx0, dy0, _sx(12), _sy(142)) < _sc(14) or _dist(dx0, dy0, _sx(180), _sy(28)) < _sc(14)
		for ts in town_spots:
			if _dist(dx0, dy0, _sx(float(ts[0])), _sy(float(ts[1]))) < _sc(float(ts[2])) + 2:
				bad2 = true
		if bad2:
			continue
		_blob(dx0, dy0, _rng.randi_range(2, maxi(2, _sc(4))), Data.G_FOREST_DENSE)

	# three towns
	_blob(_sx(118), _sy(100), _sc(22) if map_id == "city" else _sc(16), Data.G_TOWN)
	_blob(_sx(54), _sy(148), _sc(12), Data.G_TOWN)
	_blob(_sx(62), _sy(58), _sc(12), Data.G_TOWN)

	# roads (bridges are built automatically where roads cross water)
	_road_h(_sy(100), _sx(4), _sx(188))
	_road_h(_sy(52), _sx(4), _sx(188))
	_road_h(_sy(148), _sx(20), _sx(150))
	_road_h(_sy(58), _sx(44), _sx(100))
	_road_v(_sx(118), _sy(88), _sy(150))
	_road_v(_sx(54), _sy(100), _sy(150))
	_road_v(_sx(62), _sy(42), _sy(142))
	_road_v(_sx(12), _sy(52), _sy(146))
	_road_v(_sx(180), _sy(28), _sy(52))

	# bases cleared (smaller clearing so the surroundings stay interesting) + fields around them
	_clear_circle(_sx(12), _sy(142), _sc(8))
	_clear_circle(_sx(180), _sy(28), _sc(8))
	for bk2 in [[12, 142], [180, 28]]:
		for ai2 in 6:
			var ang2: float = float(ai2) / 6.0 * TAU + 0.4
			var bx: int = _sx(float(bk2[0])) + int(cos(ang2) * float(_sc(15)))
			var by: int = _sy(float(bk2[1])) + int(sin(ang2) * float(_sc(15)))
			_blob(bx, by, _sc(3), Data.G_FIELD)

	# high ground (hills): vision + sniper range bonus
	for i in int(cnt.get("hills", 16)):
		var hx: int = _rng.randi_range(8, MAPW - 8)
		var hy: int = _rng.randi_range(8, MAPH - 8)
		if _dist(hx, hy, _sx(12), _sy(142)) < _sc(16) or _dist(hx, hy, _sx(180), _sy(28)) < _sc(16):
			continue
		_hill_blob(hx, hy, _rng.randi_range(_sc(4), _sc(8)))

	# planned rail runs; corridor is flattened and cleared BEFORE painting
	var rails: Array = [
		[_sx(10.0) + 4, _sy(142), _sx(24), _sy(142)],
		[_sx(24), _sy(142), _sx(24), _sy(94)],
		[_sx(24), _sy(94), _sx(39), _sy(94)],
		[_sx(177), _sy(28), _sx(158), _sy(28)],
		[_sx(158), _sy(28), _sx(158), _sy(58)],
		[_sx(158), _sy(58), _sx(153), _sy(58)],
	]
	var rail_cells: Array = []
	for seg in rails:
		for c in _rail_line(Vector2i(int(seg[0]), int(seg[1])), Vector2i(int(seg[2]), int(seg[3]))):
			rail_cells.append(c)
	for c in rail_cells:
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if in_bounds(c.x + dx, c.y + dy):
					var i3: int = idx(c.x + dx, c.y + dy)
					elev[i3] = 0
					if absi(dx) + absi(dy) <= 1 and (ground[i3] == Data.G_FOREST or ground[i3] == Data.G_FOREST_DENSE):
						ground[i3] = Data.G_GRASS

	_sync_all()
	paint()

	# record prebuilt bridge sites + hp
	for y in MAPH:
		for x in MAPW:
			if strct[idx(x, y)] == Data.S_BRIDGE:
				bridge_hp[idx(x, y)] = 230.0
				bridge_sites.append(Vector2i(x, y))

	# pre-laid rail from each HQ toward its forward station (corners via corner tiles)
	for c in rail_cells:
		_force_rail(c)

	# HQs
	add_building("hq", _sx(10), _sy(140), Data.NATO)
	add_building("hq", _sx(178), _sy(26), Data.OPFOR)

	# strategic buildings (counts scale with map area; classic lists keep the exact old count)
	_place_many("oil", [[26, 122], [18, 108], [34, 134], [44, 164], [148, 74], [158, 62], [142, 86], [166, 70], [70, 122], [96, 74], [126, 70], [138, 130]], int(cnt.get("oil", 12)))
	_place_many("factory", [[32, 118], [60, 84], [156, 60], [132, 72], [48, 62], [112, 122]], int(cnt.get("factory", 6)))
	_place_many("station", [[40, 93], [150, 57], [70, 152], [132, 104], [88, 116], [96, 62]], int(cnt.get("station", 6)))
	_place_many("bunker", [[72, 48], [92, 48], [88, 104], [104, 104], [68, 144], [88, 144], [58, 64], [78, 64], [56, 52], [80, 52]], int(cnt.get("bunker", 10)))
	_place_many("refinery", [[22, 116], [160, 56], [58, 80], [150, 132]], int(cnt.get("refinery", 0)))
	_place_many("airfield", [[14, 126], [176, 42], [96, 152]], int(cnt.get("airfield", 0)))

	# towns: houses claim the town
	_town(0, "ALDENHOF", _sx(118), _sy(100), _sc(22) if map_id == "city" else _sc(16), int(round((34.0 if map_id == "city" else 16.0) * 1.5 * area_f)))
	_town(1, "STEINBACH", _sx(54), _sy(148), _sc(12), int(round(10.0 * 1.5 * area_f)))
	_town(2, "NEUDORF", _sx(62), _sy(58), _sc(12), int(round(10.0 * 1.5 * area_f)))

	# connected trench lines guarding town approaches (no loose single blocks)
	_place_trench_segment(_sx(104), _sy(112), _sx(132), _sy(112))
	_place_trench_segment(_sx(46), _sy(158), _sx(64), _sy(158))
	_place_trench_segment(_sx(52), _sy(66), _sx(72), _sy(66))
	_place_trench_segment(_sx(150), _sy(88), _sx(168), _sy(88))
	if map_id == "giant":
		_place_trench_segment(_sx(84), _sy(58), _sx(104), _sy(58))
		_place_trench_segment(_sx(128), _sy(132), _sx(148), _sy(132))
		_place_trench_segment(_sx(64), _sy(102), _sx(84), _sy(102))
		_place_trench_segment(_sx(116), _sy(40), _sx(136), _sy(40))
		_place_trench_segment(_sx(96), _sy(84), _sx(112), _sy(84))

	# river map: the southern crossing is washed out, only the northern bridges remain
	if map_id == "river":
		for y in MAPH:
			for x in MAPW:
				if strct[idx(x, y)] == Data.S_BRIDGE and absi(y - _sy(148)) <= 4:
					strct[idx(x, y)] = Data.S_NONE
		_sync_all()
		paint()

	# guarantee HQ-to-HQ connectivity
	if astar.get_id_path(Vector2i(_sx(12), _sy(142)), Vector2i(_sx(180), _sy(28))).is_empty():
		for x in range(_sx(14), _sx(178)):
			var cy: int = int(lerpf(float(_sy(142)), float(_sy(28)), float(x - _sx(14)) / float(_sx(164))))
			for dy in range(-2, 3):
				if in_bounds(x, cy + dy):
					var i2: int = idx(x, cy + dy)
					if bi[i2] == 0 and ground[i2] != Data.G_WATER:
						ground[i2] = Data.G_GRASS
						_sync_cell(x, cy + dy)
		paint()

	_build_zones()
	if int(md.get("checkpoints", 0)) > 0:
		_build_checkpoints(int(md["checkpoints"]), Vector2i(_sx(12), _sy(142)), Vector2i(_sx(180), _sy(28)))


func _giant_find_hq(team: int):
	for b in buildings:
		if b.alive and b.kind == "hq" and int(b.team) == team:
			return b
	return null


func _giant_try_build(kind: String, team: int, pos: Vector2, scan: int = 6):
	var b0: BuildingScript = null
	for r in range(0, scan + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c: Vector2i = cell_of(pos)
				var cx: int = c.x + dx - int(Data.BUILDINGS[kind]["w"]) / 2
				var cy: int = c.y + dy - int(Data.BUILDINGS[kind]["h"]) / 2
				if can_place(kind, cx, cy):
					b0 = add_building(kind, cx, cy, team)
					b0.refresh_team_tex()
					return b0
	return null


## Wave 8 P22: preconfigured Giant front — two trench lines, second line, bunkers, forward depots,
## HQ techlabs/aidposts, assigned airfields. Called once per generated giant map at giant start.
func _giant_preplace() -> Dictionary:
	if giant_preplaced:
		return giant_stats
	giant_preplaced = true
	var st: Dictionary = {"trenches": 0, "second_line": 0, "bunkers": 0, "depots": 0, "techlabs": 0, "aidposts": 0, "airfields": 0}
	var hq0 = _giant_find_hq(0)
	var hq1 = _giant_find_hq(1)
	if hq0 == null or hq1 == null:
		giant_stats = st
		return st
	var TS: float = 32.0
	var a: Vector2 = hq0.position
	var b: Vector2 = hq1.position
	var d: Vector2 = (b - a).normalized()
	var side: Vector2 = d.rotated(PI * 0.5)
	var mid: Vector2 = a.lerp(b, 0.5)
	for team in 2:
		var sgn: float = -1.0 if team == 0 else 1.0
		# main trench line (two interleaved rows for thickness) and second line behind it
		for row in 2:
			var off: float = sgn * (5.0 + float(row) * 0.8) * TS
			var t: int = -106
			while t <= 106:
				var c: Vector2i = cell_of(mid + side * (float(t) * TS) + d * off)
				if set_trench(c.x, c.y):
					st["trenches"] += 1
				t += 1
		for row in 2:
			var off2: float = sgn * (23.0 + float(row) * 0.8) * TS
			var t2: int = -74
			while t2 <= 74:
				var c2: Vector2i = cell_of(mid + side * (float(t2) * TS) + d * off2)
				if set_trench(c2.x, c2.y):
					st["second_line"] += 1
				t2 += 1
		# bunkers just behind the main line
		for tb in [-84, -56, -28, 0, 28, 56, 84]:
			var bp: Vector2 = mid + side * (float(tb) * TS) + d * (sgn * 8.5 * TS)
			var bk = _giant_try_build("bunker", team, bp, 4)
			if bk != null:
				st["bunkers"] += 1
		# forward depots / checkpoints
		for td in [-72, -24, 24, 72]:
			var dp: Vector2 = mid + side * (float(td) * TS) + d * (sgn * 12.0 * TS)
			var dep = _giant_try_build("depot", team, dp, 5)
			if dep != null:
				st["depots"] += 1
		# HQ infrastructure: 2 techlabs + aidpost
		var hq = hq0 if team == 0 else hq1
		var fdir: Vector2 = (Data.map_center() - hq.position).normalized()
		var rdir: Vector2 = fdir.rotated(PI * 0.5)
		for k in 2:
			var tp: Vector2 = hq.position + fdir * (150.0 + 30.0 * k) + rdir * (110.0 if k == 0 else -140.0)
			var tl = _giant_try_build("techlab", team, tp, 5)
			if tl != null:
				st["techlabs"] += 1
		var ap: Vector2 = hq.position + fdir * 175.0 + rdir * (20.0 if team == 0 else -20.0)
		var aid = _giant_try_build("aidpost", team, ap, 5)
		if aid != null:
			st["aidposts"] += 1
		# nearest existing airfield belongs to this side (third stays neutral)
		var af = null
		var bd: float = 1e12
		for bd2 in buildings:
			if bd2.alive and bd2.kind == "airfield" and int(bd2.team) < 0:
				var dd: float = bd2.position.distance_to(hq.position)
				if dd < bd:
					bd = dd
					af = bd2
		if af == null:
			af = _giant_try_build("airfield", team, hq.position + fdir * 230.0 - rdir * 160.0, 8)
		if af != null:
			af.team = team
			af.refresh_team_tex()
			st["airfields"] += 1
	giant_stats = st
	return st


func _place_trench_segment(x0: int, y0: int, x1: int, y1: int) -> void:
	var cur := Vector2i(x0, y0)
	var tgt := Vector2i(x1, y1)
	var run: Array = []
	var best: Array = []
	var guard: int = 0
	while guard < 400:
		guard += 1
		var okc: bool = in_bounds(cur.x, cur.y) and elev[idx(cur.x, cur.y)] == 0 and strct[idx(cur.x, cur.y)] == Data.S_NONE and bi[idx(cur.x, cur.y)] == 0 and ground[idx(cur.x, cur.y)] != Data.G_WATER
		if okc:
			run.append(cur)
			if run.size() > best.size():
				best = run.duplicate()
		else:
			run.clear()
		if cur == tgt:
			break
		if cur.x != tgt.x:
			cur.x += signi(tgt.x - cur.x)
		elif cur.y != tgt.y:
			cur.y += signi(tgt.y - cur.y)
	if best.size() >= 5:
		for c2 in best:
			set_trench(c2.x, c2.y)

func _zone_open_point(pos: Vector2) -> Vector2:
	# zone centre on open ground where both foot and vehicles can stand
	var c: Vector2i = cell_of(pos)
	for r in range(1, 10):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var nx: int = c.x + dx
				var ny: int = c.y + dy
				if not in_bounds(nx, ny):
					continue
				var i: int = ny * MAPW + nx
				if solid[i] != 0 or bi[i] != 0:
					continue
				if ground[i] in [Data.G_WATER, Data.G_FOREST]:
					continue
				if strct[i] != Data.S_NONE and strct[i] != Data.S_TRENCH and strct[i] != Data.S_BRIDGE and strct[i] != Data.S_PONTOON:
					continue
				return tile_center(Vector2i(nx, ny))
	return nearest_free_point(pos)


func _build_zones() -> void:
	zones.clear()
	var groups: Array = [[], [], []]
	for c in bridge_sites:
		if strct[idx(c.x, c.y)] != Data.S_BRIDGE:
			continue
		var gi: int = clampi(int(float(c.y) / float(MAPH) * 3.0), 0, 2)
		groups[gi].append(c)
	var bnames: Array = ["NORTH BRIDGE", "CENTER BRIDGE", "SOUTH BRIDGE"]
	for gi in 3:
		var gc: Array = groups[gi]
		if gc.is_empty():
			continue
		var midc: Vector2i = gc[int(gc.size() / 2)]
		var ctr: Vector2 = tile_center(midc)
		if is_solid_cell(cell_of(ctr)):
			ctr = nearest_free_point(ctr)
		zones.append({"id": zones.size(), "name": str(bnames[gi]), "center": ctr, "radius": 340.0, "key": gi == 1, "owner": -1, "prog": 0.0, "prog_team": -1})
	for ti in towns.size():
		var t: Dictionary = towns[ti]
		zones.append({"id": zones.size(), "name": str(t["name"]), "center": tile_center(Vector2i(int(t["cx"]), int(t["cy"]))), "radius": maxf(320.0, float(int(t["r"])) * float(TS) * 0.85), "key": ti == 0, "owner": -1, "prog": 0.0, "prog_team": -1})
	if map_id == "giant":
		var ri: int = 0
		for b in buildings:
			if b.kind == "refinery":
				ri += 1
				var rc: Vector2 = _zone_open_point(b.position)
				zones.append({"id": zones.size(), "name": "REFINERY %d" % ri, "center": rc, "radius": 300.0, "key": false, "owner": -1, "prog": 0.0, "prog_team": -1})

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


func _place_many(kind: String, spots: Array, count: int) -> void:
	if count <= 0:
		return
	var n: int = spots.size()
	for i in count:
		var sp: Array = spots[i % n]
		var dx: int = 0
		var dy: int = 0
		if i >= n:
			dx = _rng.randi_range(-12, 12)
			dy = _rng.randi_range(-10, 10)
		_place(kind, _sx(float(sp[0])) + dx, _sy(float(sp[1])) + dy, -1)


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