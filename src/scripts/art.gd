extends RefCounted
## Art.gd — procedural textures. The project ships without a single image asset.

const Data = preload("res://scripts/data.gd")
const TS := 32

const ATLAS := {
	"grass": 0, "field": 4, "forest": 8, "water": 12, "town": 16, "road": 18,
	"mud": 20, "trench": 22, "bridge": 24, "rail": 26, "scorch": 28, "sand": 30,
	"trench_l": 32, "trench_r": 33, "trench_lr": 34, "trench_v": 35, "rail_v": 36,
	"trench_lu": 34, "trench_ru": 34, "trench_ld": 34, "trench_rd": 34,
	"rail_lu": 36, "rail_ru": 36, "rail_ld": 36, "rail_rd": 36,
	"hill": 38,
}
const VARIANTS := {
	"grass": 4, "field": 4, "forest": 4, "water": 4, "town": 2, "road": 2,
	"mud": 2, "trench": 2, "bridge": 2, "rail": 2, "scorch": 2, "sand": 2,
	"trench_l": 1, "trench_r": 1, "trench_lr": 1, "trench_v": 1, "rail_v": 2,
	"trench_lu": 1, "trench_ru": 1, "trench_ld": 1, "trench_rd": 1,
	"rail_lu": 2, "rail_ru": 2, "rail_ld": 2, "rail_rd": 2,
	"hill": 4,
}

const C_GRASS := Color("#3b4831")
const C_FIELD := Color("#6b5f3c")
const C_FOREST := Color("#2c3d26")
const C_TOWN := Color("#5a564d")
const C_ROAD := Color("#6e6a64")
const C_WATER := Color("#2c4a63")
const C_MUD := Color("#4a3f31")
const C_EARTH := Color("#3a2f24")
const C_CONCRETE := Color("#77756e")
const C_METAL := Color("#5f636b")
const C_NEUTRAL := Color("#8d8a82")

static var _cache: Dictionary = {}


static func atlas_coords(idx: int) -> Vector2i:
	return Vector2i(idx % 8, int(idx / 8))


static func _col(c: Color, f: float) -> Color:
	return Color(clampf(c.r * f, 0.0, 1.0), clampf(c.g * f, 0.0, 1.0), clampf(c.b * f, 0.0, 1.0), c.a)


static func _team_colors(team: int) -> Array:
	if team < 0:
		return [Color("#5c5a55"), Color("#8d8a82"), Color("#b9b6ad")]
	if team == Data.NATO:
		return [Color("#2b3b26"), Color("#537049"), Color("#86b06d")]
	return [Color("#3f261e"), Color("#7c4b39"), Color("#b57a5e")]


static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	var x0: int = maxi(x, 0)
	var y0: int = maxi(y, 0)
	var x1: int = mini(x + w, img.get_width())
	var y1: int = mini(y + h, img.get_height())
	if x1 <= x0 or y1 <= y0:
		return
	img.fill_rect(Rect2i(x0, y0, x1 - x0, y1 - y0), c)


static func _circle(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	var r2: float = r * r
	for y in range(int(cy - r), int(cy + r) + 1):
		for x in range(int(cx - r), int(cx + r) + 1):
			var dx: float = float(x) + 0.5 - cx
			var dy: float = float(y) + 0.5 - cy
			if dx * dx + dy * dy <= r2:
				_px(img, x, y, c)


static func _line(img: Image, x0: int, y0: int, x1: int, y1: int, thick: int, c: Color) -> void:
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	var guard: int = 0
	while guard < 4096:
		guard += 1
		_rect(img, x0 - int(thick / 2), y0 - int(thick / 2), thick, thick, c)
		if x0 == x1 and y0 == y1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy


# ============================================================ tile atlas

static func tile_atlas() -> ImageTexture:
	if _cache.has("atlas"):
		return _cache["atlas"]
	var img: Image = Image.create(8 * TS, 6 * TS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for name in ATLAS.keys():
		var base: int = ATLAS[name]
		for v in int(VARIANTS[name]):
			var idx: int = base + v
			_paint_tile(img, (idx % 8) * TS, int(idx / 8) * TS, name, v)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache["atlas"] = tex
	return tex


static func _paint_tile(img: Image, ox: int, oy: int, kind: String, v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + hash(kind) % 1000 + v * 17
	match kind:
		"grass":
			var base: Color = C_GRASS
			_rect(img, ox, oy, TS, TS, base)
			for i in 70:
				var c: Color = _col(C_GRASS, rng.randf_range(0.84, 1.2))
				_px(img, ox + rng.randi_range(0, TS - 1), oy + rng.randi_range(0, TS - 1), c)
			for i in 9:
				var bx: int = rng.randi_range(1, TS - 3)
				var by: int = rng.randi_range(2, TS - 2)
				_px(img, ox + bx, oy + by, _col(C_GRASS, 1.38))
				_px(img, ox + bx, oy + by - 1, _col(C_GRASS, 1.24))
		"field":
			var basef: Color = C_FIELD
			_rect(img, ox, oy, TS, TS, basef)
			for y in range(1, TS, 5):
				_rect(img, ox, oy + y, TS, 2, C_FIELD.darkened(0.28))
				for x in range(0, TS, 3):
					if rng.randf() < 0.55:
						_px(img, ox + x + rng.randi_range(0, 1), oy + y - 1, Color("#8c9a4e"))
			if v % 2 == 1:
				for x in range(0, TS, 8):
					_rect(img, ox + x, oy, 1, TS, Color("#5b5238"))
		"forest":
			_rect(img, ox, oy, TS, TS, C_FOREST.darkened(0.15))
			for i in 9:
				var cx: float = rng.randf_range(2.0, float(TS - 2))
				var cy: float = rng.randf_range(2.0, float(TS - 2))
				var r: float = rng.randf_range(4.5, 7.5)
				_circle(img, float(ox) + cx, float(oy) + cy, r, _col(C_FOREST, rng.randf_range(0.85, 1.12)))
			for i in 9:
				var cx2: float = rng.randf_range(4.0, float(TS - 4))
				var cy2: float = rng.randf_range(4.0, float(TS - 4))
				_circle(img, float(ox) + cx2 - 1.2, float(oy) + cy2 - 1.2, rng.randf_range(1.2, 2.6), _col(C_FOREST, rng.randf_range(1.25, 1.55)))
		"water":
			_rect(img, ox, oy, TS, TS, C_WATER)
			for i in 10:
				var wx: int = rng.randi_range(0, TS - 10)
				var wy: int = rng.randi_range(1, TS - 2)
				var wlen: int = rng.randi_range(4, 9)
				_rect(img, ox + wx, oy + wy, wlen, 1, _col(C_WATER, 1.35))
			for i in 5:
				_rect(img, ox + rng.randi_range(0, TS - 6), oy + rng.randi_range(1, TS - 2), rng.randi_range(3, 6), 1, _col(C_WATER, 0.72))
		"town":
			_rect(img, ox, oy, TS, TS, C_TOWN)
			for i in 26:
				_px(img, ox + rng.randi_range(0, TS - 1), oy + rng.randi_range(0, TS - 1), _col(C_TOWN, rng.randf_range(0.82, 1.15)))
			if v == 0:
				for x in range(0, TS, 8):
					_rect(img, ox + x, oy, 1, TS, _col(C_TOWN, 0.78))
			else:
				for y in range(0, TS, 8):
					_rect(img, ox, oy + y, TS, 1, _col(C_TOWN, 0.78))
		"road":
			_rect(img, ox, oy, TS, TS, C_ROAD)
			for i in 30:
				_px(img, ox + rng.randi_range(0, TS - 1), oy + rng.randi_range(0, TS - 1), _col(C_ROAD, rng.randf_range(0.84, 1.14)))
			_rect(img, ox, oy, TS, 3, _col(C_ROAD, 0.72))
			_rect(img, ox, oy + TS - 3, TS, 3, _col(C_ROAD, 0.72))
			for x in range(2, TS, 12):
				_rect(img, ox + x, oy + 15, 7, 2, Color("#b9b29a"))
		"mud":
			_rect(img, ox, oy, TS, TS, C_MUD)
			for i in 3:
				var mx: float = rng.randf_range(5.0, float(TS - 5))
				var my: float = rng.randf_range(5.0, float(TS - 5))
				_circle(img, float(ox) + mx, float(oy) + my, rng.randf_range(2.5, 4.5), Color("#3a3630"))
				_circle(img, float(ox) + mx, float(oy) + my, rng.randf_range(1.2, 2.2), Color("#4d5560"))
			for i in 16:
				_px(img, ox + rng.randi_range(0, TS - 1), oy + rng.randi_range(0, TS - 1), _col(C_MUD, rng.randf_range(1.1, 1.35)))
		"trench":
			_rect(img, ox, oy, TS, TS, C_EARTH)
			_rect(img, ox, oy, TS, 5, Color("#6a5b42"))
			_rect(img, ox, oy + TS - 5, TS, 5, Color("#5d4f39"))
			_rect(img, ox, oy, 3, TS, Color("#5d4f39"))
			_rect(img, ox + TS - 3, oy, 3, TS, Color("#5d4f39"))
			_rect(img, ox + 5, oy + 7, TS - 10, TS - 14, Color("#17110c"))
			_rect(img, ox + 6, oy + 8, TS - 12, 3, Color("#0c0906"))
			for i in 8:
				_px(img, ox + rng.randi_range(5, TS - 6), oy + rng.randi_range(10, TS - 8), Color("#2a2118"))
			for i in 4:
				_rect(img, ox + 2 + i * 8, oy + 1, 5, 3, Color("#7d6c4e"))
				_rect(img, ox + 4 + i * 8, oy + TS - 4, 5, 3, Color("#7d6c4e"))
		"bridge":
			_rect(img, ox, oy, TS, TS, Color("#63666d"))
			for x in range(0, TS, 4):
				_rect(img, ox + x, oy, 1, TS, Color("#4c4f56"))
			_rect(img, ox, oy, TS, 3, Color("#9aa0a8"))
			_rect(img, ox, oy + TS - 3, TS, 3, Color("#9aa0a8"))
			_rect(img, ox, oy + 14, TS, 2, Color("#4c4f56"))
		"rail":
			_rect(img, ox, oy, TS, TS, Color("#54514b"))
			for i in 24:
				_px(img, ox + rng.randi_range(0, TS - 1), oy + rng.randi_range(0, TS - 1), Color("#6a665f"))
			for y in range(1, TS, 6):
				_rect(img, ox, oy + y, TS, 2, Color("#3c2f22"))
			_rect(img, ox, oy + 9, TS, 2, Color("#2d3036"))
			_rect(img, ox, oy + 10, TS, 1, Color("#8d9199"))
			_rect(img, ox, oy + 22, TS, 2, Color("#2d3036"))
			_rect(img, ox, oy + 23, TS, 1, Color("#8d9199"))
		"scorch":
			_rect(img, ox, oy, TS, TS, Color(0.02, 0.02, 0.02, 0.0))
			_circle(img, float(ox) + 16.0, float(oy) + 16.0, 13.0, Color(0.02, 0.02, 0.02, 0.42))
			_circle(img, float(ox) + 13.0, float(oy) + 19.0, 6.0, Color(0.02, 0.02, 0.02, 0.5))
			for i in 10:
				_px(img, ox + rng.randi_range(3, TS - 4), oy + rng.randi_range(3, TS - 4), Color(0.45, 0.42, 0.38, 0.5))
		"sand":
			_rect(img, ox, oy, TS, TS, _col(Color("#8a7f5f"), 0.95 + 0.05 * v))
			for i in 40:
				_px(img, ox + rng.randi_range(0, TS - 1), oy + rng.randi_range(0, TS - 1), _col(Color("#8a7f5f"), rng.randf_range(0.86, 1.12)))
		"trench_lr":
			_rect(img, ox, oy, TS, TS, C_EARTH)
			_rect(img, ox, oy, TS, 5, Color("#6a5b42"))
			_rect(img, ox, oy + TS - 5, TS, 5, Color("#5d4f39"))
			_rect(img, ox, oy + 5, TS, 22, Color("#17110c"))
			_rect(img, ox, oy + 5, TS, 3, Color("#0c0906"))
			for i in 2:
				_rect(img, ox + 2 + i * 14, oy + 1, 5, 3, Color("#7d6c4e"))
				_rect(img, ox + 9 + i * 14, oy + TS - 4, 5, 3, Color("#7d6c4e"))
		"trench_l":
			_rect(img, ox, oy, TS, TS, C_EARTH)
			_rect(img, ox, oy, TS, 5, Color("#6a5b42"))
			_rect(img, ox, oy + TS - 5, TS, 5, Color("#5d4f39"))
			_rect(img, ox, oy, 4, TS, Color("#5d4f39"))
			_rect(img, ox + 4, oy + 5, TS - 4, 22, Color("#17110c"))
			_rect(img, ox + 4, oy + 5, TS - 4, 3, Color("#0c0906"))
			_rect(img, ox + 4, oy + 7, 3, 20, Color("#0c0906"))
			_rect(img, ox + 12, oy + 1, 5, 3, Color("#7d6c4e"))
			_rect(img, ox + 18, oy + TS - 4, 5, 3, Color("#7d6c4e"))
		"trench_r":
			_rect(img, ox, oy, TS, TS, C_EARTH)
			_rect(img, ox, oy, TS, 5, Color("#6a5b42"))
			_rect(img, ox, oy + TS - 5, TS, 5, Color("#5d4f39"))
			_rect(img, ox + TS - 4, oy, 4, TS, Color("#5d4f39"))
			_rect(img, ox, oy + 5, TS - 4, 22, Color("#17110c"))
			_rect(img, ox, oy + 5, TS - 4, 3, Color("#0c0906"))
			_rect(img, ox + 14, oy + 1, 5, 3, Color("#7d6c4e"))
			_rect(img, ox + 8, oy + TS - 4, 5, 3, Color("#7d6c4e"))
		"trench_v":
			_rect(img, ox, oy, TS, TS, C_EARTH)
			_rect(img, ox, oy, 5, TS, Color("#6a5b42"))
			_rect(img, ox + TS - 5, oy, 5, TS, Color("#5d4f39"))
			_rect(img, ox + 5, oy, 22, TS, Color("#17110c"))
			_rect(img, ox + 5, oy, 3, TS, Color("#0c0906"))
			for i in 2:
				_rect(img, ox + 1, oy + 3 + i * 14, 3, 5, Color("#7d6c4e"))
				_rect(img, ox + TS - 4, oy + 9 + i * 14, 3, 5, Color("#7d6c4e"))
		"hill":
			var hb: Color = Color("#5b6a48")
			_rect(img, ox, oy, TS, TS, hb)
			for i in 56:
				_px(img, ox + rng.randi_range(0, TS - 1), oy + rng.randi_range(0, TS - 1), Color("#5b6a48").darkened(rng.randf_range(-0.14, 0.16)))
			for i in 5:
				var rx: int = rng.randi_range(3, TS - 6)
				var ry: int = rng.randi_range(3, TS - 5)
				_rect(img, ox + rx, oy + ry, rng.randi_range(2, 4), rng.randi_range(1, 3), Color("#7d7a6c"))
				_rect(img, ox + rx, oy + ry, 1, 1, Color("#9a9788"))
			for i in 6:
				var gx: int = rng.randi_range(1, TS - 3)
				var gy: int = rng.randi_range(2, TS - 2)
				_px(img, ox + gx, oy + gy, Color("#75855c"))
		"rail_v":
			_rect(img, ox, oy, TS, TS, Color("#54514b"))
			for i in 24:
				_px(img, ox + rng.randi_range(0, TS - 1), oy + rng.randi_range(0, TS - 1), Color("#6a665f"))
			for x in range(1, TS, 6):
				_rect(img, ox + x, oy, 2, TS, Color("#3c2f22"))
			_rect(img, ox + 9, oy, 2, TS, Color("#2d3036"))
			_rect(img, ox + 10, oy, 1, TS, Color("#8d9199"))
			_rect(img, ox + 22, oy, 2, TS, Color("#2d3036"))
			_rect(img, ox + 23, oy, 1, TS, Color("#8d9199"))


static func tile_icon(kind: String, variant: int = 0) -> ImageTexture:
	var key: String = "ticon:" + kind + ":" + str(variant)
	if _cache.has(key):
		return _cache[key]
	var idx: int = int(ATLAS[kind]) + variant
	var img: Image = Image.create(TS, TS, false, Image.FORMAT_RGBA8)
	img.blit_rect(tile_atlas().get_image(), Rect2i((idx % 8) * TS, int(idx / 8) * TS, TS, TS), Vector2i.ZERO)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


# ============================================================ unit sprites

static func unit_tex(kind: String, team: int) -> Texture2D:
	var key: String = "u:%s:%d" % [kind, team]
	if _cache.has(key):
		return _cache[key]
	var tc: Array = _team_colors(team)
	var dark: Color = tc[0]
	var base: Color = tc[1]
	var hi: Color = tc[2]
	var acc: Color = Data.TEAM_COLORS[team] if team >= 0 else C_NEUTRAL
	if kind in ["rifle", "engineer", "at", "manpads"]:
		return soldier_tex(team)
	var img: Image
	match kind:
		"tank":
			img = Image.create(48, 32, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_rect(img, 3, 0, 42, 7, Color("#26282a"))
			_rect(img, 3, 25, 42, 7, Color("#26282a"))
			for x in range(5, 44, 4):
				_rect(img, x, 1, 1, 5, Color("#3a3c40"))
				_rect(img, x, 26, 1, 5, Color("#3a3c40"))
			_rect(img, 5, 6, 38, 20, base)
			_rect(img, 5, 6, 38, 3, hi)
			_rect(img, 7, 14, 12, 4, dark)
			_rect(img, 40, 9, 4, 14, dark)
			_rect(img, 43, 8, 4, 6, acc)
			_rect(img, 43, 18, 4, 6, acc)
		"mortar":
			img = Image.create(26, 22, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_rect(img, 3, 15, 20, 5, base)
			_rect(img, 3, 15, 20, 1, hi)
			_rect(img, 11, 3, 5, 13, dark)
			_rect(img, 12, 2, 3, 3, Color(0.25, 0.26, 0.28))
			_rect(img, 5, 17, 3, 3, acc)
			_rect(img, 18, 17, 3, 3, acc)
		"ifv":
			img = Image.create(42, 26, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_rect(img, 3, 0, 36, 5, Color("#26282a"))
			_rect(img, 3, 21, 36, 5, Color("#26282a"))
			_rect(img, 4, 5, 34, 16, base)
			_rect(img, 4, 5, 34, 2, hi)
			_rect(img, 30, 6, 7, 14, hi)
			_rect(img, 32, 8, 4, 10, Color("#9fc3d9"))
			_rect(img, 38, 5, 3, 7, acc)
			_rect(img, 38, 14, 3, 7, acc)
		"truck":
			img = Image.create(42, 22, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_rect(img, 4, 0, 34, 4, Color("#26282a"))
			_rect(img, 4, 18, 34, 4, Color("#26282a"))
			_rect(img, 4, 4, 26, 14, dark)
			_rect(img, 6, 5, 22, 12, base)
			for x in range(8, 28, 5):
				_rect(img, x, 5, 1, 12, dark)
			_rect(img, 30, 4, 10, 14, hi)
			_rect(img, 33, 6, 5, 5, Color("#9fc3d9"))
			_rect(img, 1, 4, 3, 14, acc)
		"howitzer":
			img = Image.create(44, 26, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_rect(img, 4, 2, 30, 6, Color("#26282a"))
			_rect(img, 4, 18, 30, 6, Color("#26282a"))
			_rect(img, 5, 8, 28, 10, base)
			_rect(img, 5, 8, 28, 2, hi)
			_rect(img, 2, 10, 4, 6, dark)
			_rect(img, 36, 8, 3, 10, hi)
			_rect(img, 0, 9, 3, 8, acc)
		"mlrs":
			img = Image.create(44, 24, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_rect(img, 4, 0, 36, 4, Color("#26282a"))
			_rect(img, 4, 20, 36, 4, Color("#26282a"))
			_rect(img, 4, 4, 30, 16, base)
			_rect(img, 30, 5, 10, 14, hi)
			_rect(img, 33, 7, 5, 4, Color("#9fc3d9"))
			_rect(img, 1, 4, 3, 16, acc)
		"aa":
			img = Image.create(42, 24, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_rect(img, 4, 0, 32, 4, Color("#26282a"))
			_rect(img, 4, 20, 32, 4, Color("#26282a"))
			_rect(img, 4, 4, 28, 16, base)
			_rect(img, 28, 5, 10, 14, hi)
			_rect(img, 31, 7, 5, 4, Color("#9fc3d9"))
			_rect(img, 1, 4, 3, 16, acc)
		"recon":
			img = Image.create(24, 24, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_circle(img, 5.0, 5.0, 4.0, Color(0.8, 0.85, 0.9, 0.35))
			_circle(img, 19.0, 5.0, 4.0, Color(0.8, 0.85, 0.9, 0.35))
			_circle(img, 5.0, 19.0, 4.0, Color(0.8, 0.85, 0.9, 0.35))
			_circle(img, 19.0, 19.0, 4.0, Color(0.8, 0.85, 0.9, 0.35))
			_line(img, 6, 6, 18, 18, 2, Color("#2a2c30"))
			_line(img, 18, 6, 6, 18, 2, Color("#2a2c30"))
			_rect(img, 9, 9, 6, 6, hi)
			_rect(img, 11, 11, 2, 2, acc)
		"fpv":
			img = Image.create(18, 18, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_line(img, 2, 9, 12, 3, 2, Color("#2a2c30"))
			_line(img, 2, 9, 12, 15, 2, Color("#2a2c30"))
			_rect(img, 8, 7, 8, 4, hi)
			_rect(img, 14, 8, 3, 2, acc)
		"heli_atk":
			img = Image.create(46, 24, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_line(img, 6, 4, 38, 4, 2, Color("#2a2c30"))
			_rect(img, 20, 3, 3, 3, hi)
			_rect(img, 34, 9, 9, 2, dark)
			_rect(img, 8, 9, 26, 9, base)
			_rect(img, 8, 9, 26, 2, hi)
			_rect(img, 30, 10, 7, 6, Color("#9fc3d9"))
			_rect(img, 12, 18, 2, 3, dark)
			_rect(img, 28, 18, 2, 3, dark)
			_rect(img, 10, 20, 22, 2, Color("#2a2c30"))
			_rect(img, 12, 13, 6, 3, acc)
			_rect(img, 24, 13, 6, 3, acc)
		"heli_transport":
			img = Image.create(46, 24, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_line(img, 5, 4, 40, 4, 2, Color("#2a2c30"))
			_rect(img, 20, 3, 3, 3, hi)
			_rect(img, 34, 10, 10, 3, dark)
			_rect(img, 6, 8, 30, 11, base)
			_rect(img, 6, 8, 30, 2, hi)
			_rect(img, 31, 10, 5, 6, Color("#9fc3d9"))
			_rect(img, 12, 12, 16, 2, acc)
			_rect(img, 11, 19, 2, 3, dark)
			_rect(img, 30, 19, 2, 3, dark)
		"jet_strike":
			img = Image.create(46, 24, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_line(img, 14, 12, 28, 3, 3, hi)
			_line(img, 14, 12, 28, 21, 3, hi)
			_rect(img, 8, 10, 30, 4, base)
			_rect(img, 38, 10, 6, 4, acc)
			_line(img, 12, 12, 4, 8, 2, dark)
			_line(img, 12, 12, 4, 16, 2, dark)
			_rect(img, 24, 9, 6, 6, Color("#9fc3d9"))
		"jammer":
			img = Image.create(40, 28, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_rect(img, 4, 10, 30, 13, base)
			_rect(img, 4, 10, 30, 3, hi)
			_rect(img, 8, 5, 14, 7, dark)
			_rect(img, 14, 1, 2, 10, Color("#6f757c"))
			_rect(img, 11, 1, 8, 2, acc)
			for wx in range(6, 33, 6):
				_rect(img, wx, 23, 4, 3, Color("#26282a"))
		_:
			img = Image.create(24, 24, false, Image.FORMAT_RGBA8)
			img.fill(acc)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func turret_tex(kind: String, team: int) -> Texture2D:
	var key: String = "t:%s:%d" % [kind, team]
	if _cache.has(key):
		return _cache[key]
	var tc: Array = _team_colors(team)
	var base: Color = tc[1]
	var hi: Color = tc[2]
	var dark: Color = tc[0]
	var acc: Color = Data.TEAM_COLORS[team] if team >= 0 else C_NEUTRAL
	var img: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match kind:
		"tank":
			_rect(img, 24, 23, 17, 18, base)
			_rect(img, 24, 23, 17, 3, hi)
			_rect(img, 24, 38, 17, 3, dark)
			_rect(img, 40, 30, 22, 4, Color("#3b3e42"))
			_rect(img, 60, 29, 4, 6, Color("#2c2e31"))
			_circle(img, 32.0, 32.0, 4.0, dark)
			_circle(img, 31.0, 31.0, 2.0, hi)
		"ifv":
			_rect(img, 26, 26, 12, 12, base)
			_rect(img, 26, 26, 12, 2, hi)
			_rect(img, 37, 30, 24, 3, Color("#3b3e42"))
			_rect(img, 58, 29, 3, 5, Color("#2c2e31"))
			_rect(img, 28, 38, 6, 3, dark)
			_rect(img, 30, 28, 4, 4, acc)
		"howitzer":
			_rect(img, 24, 24, 16, 16, base)
			_rect(img, 24, 24, 16, 3, hi)
			_rect(img, 34, 29, 28, 5, Color("#3b3e42"))
			_rect(img, 58, 27, 6, 9, Color("#2c2e31"))
			_rect(img, 26, 36, 12, 4, dark)
		"mlrs":
			_rect(img, 22, 22, 20, 20, base)
			for i in 3:
				for j in 3:
					_rect(img, 24 + i * 6, 24 + j * 6, 5, 5, Color("#2c2e31"))
					_rect(img, 25 + i * 6, 25 + j * 6, 3, 3, Color("#6f6a5e"))
			_rect(img, 22, 22, 20, 2, hi)
		"aa":
			_rect(img, 25, 25, 14, 14, base)
			_rect(img, 25, 25, 14, 2, hi)
			_rect(img, 38, 27, 24, 3, Color("#3b3e42"))
			_rect(img, 38, 34, 24, 3, Color("#3b3e42"))
			_rect(img, 60, 26, 3, 5, Color("#2c2e31"))
			_rect(img, 60, 33, 3, 5, Color("#2c2e31"))
			_circle(img, 32.0, 32.0, 3.0, acc)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func soldier_tex(team: int) -> Texture2D:
	var key: String = "soldier:%d" % team
	if _cache.has(key):
		return _cache[key]
	var tc: Array = _team_colors(team)
	var acc: Color = Data.TEAM_COLORS[team] if team >= 0 else C_NEUTRAL
	var img: Image = Image.create(14, 14, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 1, 7, 3, 4, tc[0])
	_rect(img, 10, 7, 3, 4, tc[0])
	_rect(img, 4, 6, 6, 7, tc[0])
	_rect(img, 4, 6, 6, 2, tc[1])
	_circle(img, 7.0, 5.0, 3.6, tc[1])
	_circle(img, 6.0, 4.0, 1.8, tc[2])
	_rect(img, 5, 9, 4, 1, acc)
	_rect(img, 10, 6, 4, 2, Color("#23251f"))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func shadow_tex() -> Texture2D:
	if _cache.has("shadow"):
		return _cache["shadow"]
	var img: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var dx: float = (float(x) - 31.5) / 30.0
			var dy: float = (float(y) - 31.5) / 30.0
			var d: float = clampf(1.0 - sqrt(dx * dx + dy * dy), 0.0, 1.0)
			img.set_pixel(x, y, Color(0, 0, 0, d * d * 0.72))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache["shadow"] = tex
	return tex


static func soldier_tex_ext(team: int, wclass: String) -> Texture2D:
	var key: String = "soldx:%d:%s" % [team, wclass]
	if _cache.has(key):
		return _cache[key]
	var tc: Array = _team_colors(team)
	var acc: Color = Data.TEAM_COLORS[team] if team >= 0 else C_NEUTRAL
	var img: Image = Image.create(14, 14, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 1, 7, 3, 4, tc[0])
	_rect(img, 4, 6, 6, 7, tc[0])
	_rect(img, 4, 6, 6, 2, tc[1])
	_circle(img, 7.0, 5.0, 3.4, tc[1])
	_circle(img, 6.0, 4.2, 1.7, tc[2])
	_rect(img, 5, 9, 4, 1, acc)
	match wclass:
		"sniper":
			_rect(img, 9, 6, 5, 1, Color("#262a22"))
			_rect(img, 8, 4, 3, 1, Color("#1b1f1a"))
			_rect(img, 10, 5, 2, 1, Color("#2f342b"))
		"saw":
			_rect(img, 9, 6, 4, 2, Color("#262a22"))
			_rect(img, 11, 8, 2, 2, Color("#4a4f42"))
		"smg":
			_rect(img, 10, 6, 3, 2, Color("#262a22"))
		"at":
			_rect(img, 1, 4, 9, 3, Color("#3d4334"))
			_rect(img, 10, 4, 2, 3, Color("#20241d"))
			_rect(img, 11, 5, 1, 1, acc)
		"spotter":
			_rect(img, 8, 3, 4, 2, Color("#20241d"))
			_px(img, 9, 3, acc)
			_px(img, 11, 3, acc)
		"medic":
			_rect(img, 10, 6, 3, 2, Color("#262a22"))
			_rect(img, 5, 8, 2, 4, Color("#ececec"))
			_rect(img, 4, 9, 4, 2, Color("#ececec"))
		_:
			_rect(img, 10, 6, 3, 2, Color("#262a22"))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


# ============================================================ buildings

static func building_tex(kind: String, team: int) -> Texture2D:
	var key: String = "b:%s:%d" % [kind, team]
	if _cache.has(key):
		return _cache[key]
	var def: Dictionary = Data.BUILDINGS[kind]
	var w: int = int(def["w"]) * TS
	var h: int = int(def["h"]) * TS
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var tc: Array = _team_colors(team)
	var base: Color = tc[1]
	var hi: Color = tc[2]
	var dark: Color = tc[0]
	var acc: Color = Data.TEAM_COLORS[team] if team >= 0 else C_NEUTRAL
	# ground pad + drop shadow
	_rect(img, 3, 3, w - 4, h - 4, Color(0, 0, 0, 0.35))
	match kind:
		"hq":
			_rect(img, 6, 8, 116, 108, Color("#4a4b4d"))
			_rect(img, 10, 12, 108, 100, C_CONCRETE)
			_rect(img, 10, 12, 108, 6, C_CONCRETE.lightened(0.18))
			_rect(img, 18, 22, 60, 44, Color("#5d6058"))
			_rect(img, 18, 22, 60, 5, Color("#7a7d73"))
			_rect(img, 22, 30, 14, 10, Color("#9fc3d9"))
			_rect(img, 40, 30, 14, 10, Color("#9fc3d9"))
			_rect(img, 58, 30, 10, 10, Color("#3d4039"))
			_rect(img, 84, 20, 24, 24, C_METAL)
			_circle(img, 96.0, 32.0, 8.0, Color("#3c3f44"))
			_circle(img, 96.0, 32.0, 5.0, Color("#aeb2b8"))
			_rect(img, 86, 52, 20, 12, dark)
			_rect(img, 18, 74, 46, 30, Color("#565950"))
			for i in 5:
				_rect(img, 22 + i * 9, 78, 5, 22, Color("#484b44"))
			_circle(img, 100.0, 86.0, 12.0, Color("#3f4348"))
			_circle(img, 100.0, 86.0, 8.0, Color("#565b62"))
			_rect(img, 98, 1, 4, 16, Color("#2e3134"))
			_rect(img, 99, 1, 2, 5, acc)
			_rect(img, 6, 8, 116, 4, acc)
		"depot":
			_rect(img, 4, 6, 88, 88, Color("#42443f"))
			_rect(img, 8, 10, 80, 56, Color("#6b6e66"))
			_rect(img, 8, 10, 80, 5, Color("#8a8d83"))
			for x in range(12, 86, 8):
				_rect(img, x, 16, 3, 48, Color("#5a5d55"))
			_rect(img, 8, 68, 80, 5, Color("#4a4d47"))
			for i in 4:
				_rect(img, 12 + i * 18, 76, 13, 13, Color("#7d6a4d"))
				_rect(img, 12 + i * 18, 76, 13, 3, Color("#9a8562"))
				_rect(img, 12 + i * 18, 76, 3, 13, Color("#5d4f39"))
			_rect(img, 4, 6, 88, 3, acc)
			_rect(img, 70, 4, 3, 12, acc)
		"oil":
			_rect(img, 4, 4, 56, 56, Color("#5c5342"))
			_circle(img, 22.0, 22.0, 15.0, Color("#6b6558"))
			_circle(img, 22.0, 22.0, 11.0, Color("#4c4a44"))
			_rect(img, 20, 10, 4, 24, Color("#2e3134"))
			_rect(img, 12, 20, 20, 4, Color("#2e3134"))
			_circle(img, 22.0, 22.0, 4.0, Color("#8a8f96"))
			_circle(img, 44.0, 42.0, 10.0, Color("#7b7f86"))
			_circle(img, 44.0, 42.0, 7.0, Color("#9aa0a8"))
			_rect(img, 4, 4, 56, 3, acc)
		"factory":
			_rect(img, 4, 4, 88, 88, Color("#3f4142"))
			_rect(img, 8, 8, 80, 60, Color("#666a63"))
			for i in 5:
				_rect(img, 8 + i * 16, 8, 8, 60, Color("#575b55"))
				_rect(img, 16 + i * 16, 8, 8, 60, Color("#777b72"))
			_circle(img, 22.0, 78.0, 8.0, Color("#4c4f55"))
			_circle(img, 22.0, 78.0, 5.0, Color("#7c8188"))
			_circle(img, 42.0, 78.0, 8.0, Color("#4c4f55"))
			_circle(img, 42.0, 78.0, 5.0, Color("#7c8188"))
			_rect(img, 60, 70, 26, 18, Color("#5d6058"))
			_rect(img, 60, 70, 26, 3, Color("#7d8076"))
			_rect(img, 4, 4, 88, 3, acc)
		"house":
			_rect(img, 3, 5, 54, 54, Color(0, 0, 0, 0.3))
			_rect(img, 5, 6, 50, 48, Color("#6d5646"))
			for y in range(8, 52, 5):
				_rect(img, 5, y, 50, 2, Color("#5a4639"))
			_rect(img, 27, 6, 4, 48, Color("#7d6553"))
			_rect(img, 5, 6, 50, 4, Color("#7d6553"))
			_rect(img, 36, 12, 8, 8, Color("#3f3a35"))
			_rect(img, 12, 40, 12, 12, Color("#8f8272"))
			_rect(img, 5, 6, 50, 2, acc)
		"station":
			_rect(img, 4, 6, 88, 88, Color("#4a4c4c"))
			_rect(img, 8, 64, 80, 12, Color("#6e6f6a"))
			for x in range(10, 86, 6):
				_rect(img, x, 64, 2, 12, Color("#585954"))
			_rect(img, 8, 12, 44, 46, Color("#6a6d66"))
			_rect(img, 8, 12, 44, 5, Color("#8a8d83"))
			_rect(img, 14, 22, 10, 10, Color("#9fc3d9"))
			_rect(img, 28, 22, 10, 10, Color("#9fc3d9"))
			_rect(img, 56, 16, 32, 34, Color("#4f534d"))
			for i in 3:
				_rect(img, 60, 20 + i * 10, 24, 6, Color("#3c403a"))
			_rect(img, 4, 6, 88, 3, acc)
			_rect(img, 24, 2, 4, 14, Color("#2e3134"))
		"bunker":
			_rect(img, 5, 5, 54, 54, Color(0, 0, 0, 0.3))
			_rect(img, 7, 7, 50, 48, Color("#6f6e68"))
			_rect(img, 11, 11, 42, 40, Color("#8a8880"))
			_rect(img, 15, 22, 34, 6, Color("#1e1c18"))
			_rect(img, 15, 36, 34, 6, Color("#1e1c18"))
			_rect(img, 11, 11, 42, 4, Color("#a5a39a"))
			_rect(img, 4, 2, 12, 8, Color("#7d6c4e"))
			_rect(img, 48, 2, 12, 8, Color("#7d6c4e"))
			_rect(img, 4, 52, 12, 8, Color("#7d6c4e"))
			_rect(img, 48, 52, 12, 8, Color("#7d6c4e"))
			_rect(img, 7, 7, 50, 3, acc)
		_:
			_rect(img, 4, 4, w - 8, h - 8, base)
			_rect(img, 4, 4, w - 8, 4, hi)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func minimap_tex(world) -> ImageTexture:
	var img: Image = Image.create(Data.MAPW, Data.MAPH, false, Image.FORMAT_RGBA8)
	var cols: Array = [
		Color("#3f4d35"), Color("#5d5335"), Color("#22301d"), Color("#6b675e"),
		Color("#8a857d"), Color("#2a4d6a"), Color("#3f3527"), Color("#16240f"),
	]
	for y in Data.MAPH:
		for x in Data.MAPW:
			var i: int = y * Data.MAPW + x
			var c: Color = cols[world.ground[i]]
			var s: int = world.strct[i]
			if s == Data.S_TRENCH:
				c = Color("#2a2018")
			elif s == Data.S_BRIDGE:
				c = Color("#a9adb4")
			elif s == Data.S_RAIL:
				c = Color("#84817a")
			img.set_pixel(x, y, c)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	return tex

# ============================================================ overlay atlas (transparent decals)

const OVL := {"trench": 0, "trench_l": 1, "trench_r": 2, "trench_lr": 3, "trench_v": 4, "rail": 5, "rail_v": 6, "bridge": 7, "bridge_v": 8, "pontoon": 9, "pontoon_v": 10, "rail_x": 11, "mine": 12, "mine_e": 13, "rail_lu": 14, "rail_ru": 15, "rail_ld": 16, "rail_rd": 17, "trench_lu": 18, "trench_ru": 19, "trench_ld": 20, "trench_rd": 21}
static var _ovl_tex: ImageTexture = null


static func _oh(x: int, y: int) -> float:
	return float((x * 73 + y * 131 + x * y * 7) % 97) / 97.0


static func _opx(img: Image, ox: int, oy: int, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < TS and y < TS:
		img.set_pixel(ox + x, oy + y, c)


static func overlay_atlas() -> ImageTexture:
	if _ovl_tex != null:
		return _ovl_tex
	var img: Image = Image.create(8 * TS, 4 * TS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for name in OVL.keys():
		var idx: int = int(OVL[name])
		_paint_overlay(img, (idx % 8) * TS, int(idx / 8) * TS, str(name))
	_ovl_tex = ImageTexture.create_from_image(img)
	return _ovl_tex


static func _paint_overlay(img: Image, ox: int, oy: int, name: String) -> void:
	var earth_d := Color("#33261c")
	var earth_m := Color("#5a4632")
	var sand := Color("#8f7856")
	var sand_l := Color("#b39b72")
	var steel := Color("#9aa1a8")
	var steel_d := Color("#4c5257")
	var sleeper := Color("#4a3524")
	var wood := Color("#7a5a38")
	var wood_d := Color("#57402a")
	var wood_l := Color("#94714a")
	if name in ["trench_lu", "trench_ru", "trench_ld", "trench_rd"]:
		var th: String = name.substr(7, 1)
		var tv: String = name.substr(8, 1)
		for y in TS:
			for x in TS:
				var hc := Color(0, 0, 0, 0)
				var vc2 := Color(0, 0, 0, 0)
				if (th == "l" and x <= 15) or (th == "r" and x >= 16):
					var t: int = y
					var h: float = _oh(x, y)
					if t >= 5 and t <= 26:
						if t <= 8 or t >= 23:
							hc = sand.lerp(sand_l, h * 0.6).darkened(0.12)
						else:
							var mid: float = absf(float(t) - 15.5) / 7.5
							hc = earth_d.lerp(earth_m, 0.25 + 0.45 * mid + 0.2 * h).darkened(0.25 * mid)
				if (tv == "u" and y <= 15) or (tv == "d" and y >= 16):
					var t2: int = x
					var h2: float = _oh(x, y)
					if t2 >= 5 and t2 <= 26:
						if t2 <= 8 or t2 >= 23:
							vc2 = sand.lerp(sand_l, h2 * 0.6).darkened(0.12)
						else:
							var mid2: float = absf(float(t2) - 15.5) / 7.5
							vc2 = earth_d.lerp(earth_m, 0.25 + 0.45 * mid2 + 0.2 * h2).darkened(0.25 * mid2)
				var cc: Color = hc if hc.a > 0.03 else vc2
				if hc.a > 0.03 and vc2.a > 0.03:
					cc = hc.lerp(vc2, 0.5)
				if cc.a > 0.03:
					_opx(img, ox, oy, x, y, cc)
	elif name in ["rail_lu", "rail_ru", "rail_ld", "rail_rd"]:
		var rh2: String = name.substr(5, 1)
		var rv2: String = name.substr(6, 1)
		for y in TS:
			for x in TS:
				var hh: float = _oh(x, y)
				var rc := Color(0, 0, 0, 0)
				if (rh2 == "l" and x <= 15) or (rh2 == "r" and x >= 16):
					if x % 6 < 2 and y >= 6 and y <= 25:
						rc = sleeper.lerp(wood_d, hh * 0.4)
					if y == 9 or y == 10 or y == 21 or y == 22:
						rc = steel_d if (y == 9 or y == 21) else steel
				if (rv2 == "u" and y <= 15) or (rv2 == "d" and y >= 16):
					var vrc := Color(0, 0, 0, 0)
					if y % 6 < 2 and x >= 6 and x <= 25:
						vrc = sleeper.lerp(wood_d, hh * 0.4)
					if x == 9 or x == 10 or x == 21 or x == 22:
						vrc = steel_d if (x == 9 or x == 21) else steel
					if vrc.a > 0.03:
						rc = vrc if rc.a <= 0.03 else vrc
				if rc.a > 0.03:
					_opx(img, ox, oy, x, y, rc)
	elif name.begins_with("trench"):
		var vert: bool = name == "trench_v"
		var open_a0: bool = name == "trench_l" or name == "trench_lr" or vert
		var open_a1: bool = name == "trench_r" or name == "trench_lr" or vert
		for y in TS:
			for x in TS:
				var a: int = y if vert else x
				var t: int = x if vert else y
				var h: float = _oh(x, y)
				var c := Color(0, 0, 0, 0)
				if t >= 5 and t <= 26:
					if t <= 8 or t >= 23:
						c = sand.lerp(sand_l, h * 0.6).darkened(0.12)
						if (t == 5 or t == 26) and h < 0.4:
							c.a = 0.0
					else:
						var mid: float = absf(float(t) - 15.5) / 7.5
						c = earth_d.lerp(earth_m, 0.25 + 0.45 * mid + 0.2 * h)
						c = c.darkened(0.25 * mid)
				if not open_a0 and a < 3:
					if t >= 7 and t <= 24:
						c = earth_m.lerp(sand, 0.35).darkened(0.1 + 0.25 * h)
				if not open_a1 and a > 28:
					if t >= 7 and t <= 24:
						c = earth_m.lerp(sand, 0.35).darkened(0.1 + 0.25 * h)
				if c.a > 0.03:
					_opx(img, ox, oy, x, y, c)
	elif name.begins_with("rail"):
		var vert2: bool = name == "rail_v"
		for y in TS:
			for x in TS:
				var a: int = y if vert2 else x
				var t: int = x if vert2 else y
				var h: float = _oh(x, y)
				var c := Color(0, 0, 0, 0)
				if a % 6 < 2 and t >= 6 and t <= 25:
					c = sleeper.lerp(wood_d, h * 0.4)
				if t == 9 or t == 10 or t == 21 or t == 22:
					c = steel_d if (t == 9 or t == 21) else steel
					if h < 0.15:
						c = c.darkened(0.15)
				if c.a > 0.03:
					_opx(img, ox, oy, x, y, c)
	elif name == "mine":
		for k in 3:
			var mx: int = 14 + (k % 2) * 6 - 2
			var my: int = 11 + int(k / 2) * 9
			var ck := Color(0.22, 0.24, 0.17)
			for yy in range(-2, 3):
				for xx in range(-2, 3):
					if xx * xx + yy * yy <= 5:
						_opx(img, ox, oy, mx + xx, my + yy, ck if (xx + yy) % 2 == 0 else ck.lightened(0.12))
			_opx(img, ox, oy, mx - 1, my - 1, Color(0.42, 0.45, 0.33))
	elif name == "mine_e":
		for k in 3:
			var mx2: int = 14 + (k % 2) * 6 - 2
			var my2: int = 11 + int(k / 2) * 9
			var ck2 := Color(0.27, 0.22, 0.17)
			for yy in range(-2, 3):
				for xx in range(-2, 3):
					if xx * xx + yy * yy <= 5:
						_opx(img, ox, oy, mx2 + xx, my2 + yy, ck2 if (xx + yy) % 2 == 0 else ck2.lightened(0.15))
			_opx(img, ox, oy, mx2 - 1, my2 - 1, Color(0.72, 0.22, 0.18))
			_opx(img, ox, oy, mx2, my2 - 1, Color(0.95, 0.32, 0.24))
			_opx(img, ox, oy, mx2 + 1, my2, Color(0.62, 0.2, 0.16))
	elif name == "rail_x":
		for y in TS:
			for x in TS:
				var hx: float = _oh(x, y)
				var cx := Color(0, 0, 0, 0)
				if (x % 6 < 2 and y >= 6 and y <= 25) or (y % 6 < 2 and x >= 6 and x <= 25):
					cx = sleeper.lerp(wood_d, hx * 0.4)
				if x == 9 or x == 10 or x == 21 or x == 22:
					cx = steel_d if (x == 9 or x == 21) else steel
				if y == 9 or y == 10 or y == 21 or y == 22:
					cx = steel_d if (y == 9 or y == 21) else steel
				if cx.a > 0.03:
					_opx(img, ox, oy, x, y, cx)
	elif name.begins_with("bridge"):
		var vert3: bool = name == "bridge_v"
		for y in TS:
			for x in TS:
				var a: int = y if vert3 else x
				var t: int = x if vert3 else y
				var h: float = _oh(x, y)
				var c := Color(0, 0, 0, 0)
				if t >= 2 and t <= 29:
					if t <= 4 or t >= 27:
						c = wood_d.darkened(0.1 + 0.25 * h)
					else:
						c = wood.lerp(wood_l, h * 0.55)
						if a % 4 == 0:
							c = wood_d.lerp(c, 0.25)
						if t == 5 or t == 26:
							c = c.darkened(0.35)
				if c.a > 0.03:
					_opx(img, ox, oy, x, y, c)
	elif name.begins_with("pontoon"):
		var vert4: bool = name == "pontoon_v"
		var drum := Color("#8a7a4a")
		var drum_d := Color("#5f5433")
		for y in TS:
			for x in TS:
				var a: int = y if vert4 else x
				var t: int = x if vert4 else y
				var h: float = _oh(x, y)
				var c := Color(0, 0, 0, 0)
				if t >= 7 and t <= 24:
					c = wood.lerp(wood_l, h * 0.4).darkened(0.05)
					if a % 5 == 0:
						c = wood_d.lerp(c, 0.3)
					if t == 7 or t == 24:
						c = wood_d
				elif (t >= 2 and t <= 6) or (t >= 25 and t <= 29):
					if (a / 6) % 2 == 0:
						var td: int = t if t <= 6 else 31 - t
						c = drum.lerp(drum_d, float(td) / 6.0 * 0.7 + 0.2 * h)
						if td == 3 and a % 6 != 0:
							c = c.lightened(0.18)
				if c.a > 0.03:
					_opx(img, ox, oy, x, y, c)

# ============================================================ UI textures: vignette + resource icons

static var _vig_tex: ImageTexture = null
static var _icon_cache: Dictionary = {}


static func vignette_tex() -> ImageTexture:
	if _vig_tex != null:
		return _vig_tex
	var n: int = 96
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var nx: float = (float(x) - float(n - 1) * 0.5) / (float(n - 1) * 0.5)
			var ny: float = (float(y) - float(n - 1) * 0.5) / (float(n - 1) * 0.5)
			var d: float = sqrt(nx * nx + ny * ny)
			var a: float = clampf((d - 0.58) / 0.52, 0.0, 1.0)
			a = a * a * 0.48
			img.set_pixel(x, y, Color(0.0, 0.0, 0.0, a))
	_vig_tex = ImageTexture.create_from_image(img)
	return _vig_tex


static func icon_tex(kind: String) -> ImageTexture:
	if _icon_cache.has(kind):
		return _icon_cache[kind]
	var img: Image = Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match kind:
		"fuel":
			var c := Color(0.98, 0.78, 0.32)
			_rect(img, 2, 4, 8, 7, c)
			_rect(img, 4, 2, 3, 2, c)
			_rect(img, 8, 3, 2, 2, Color(0.72, 0.55, 0.2))
			_rect(img, 4, 6, 4, 1, Color(0.25, 0.18, 0.1))
			_rect(img, 4, 8, 4, 1, Color(0.25, 0.18, 0.1))
		"ammo":
			var c2 := Color(0.62, 0.86, 1.0)
			for bx in [1, 5, 9]:
				_rect(img, bx, 4, 2, 7, c2)
				_rect(img, bx, 2, 2, 2, Color(0.85, 0.93, 1.0))
				_rect(img, bx, 7, 2, 4, Color(0.5, 0.68, 0.82))
		"men":
			var c3 := Color(0.64, 0.94, 0.68)
			_circle(img, 6.0, 5.0, 3.4, c3)
			_rect(img, 2, 7, 8, 2, Color(0.42, 0.7, 0.46))
			_rect(img, 4, 9, 4, 2, Color(0.42, 0.7, 0.46))
		"vp":
			var pole := Color(0.72, 0.74, 0.78)
			_rect(img, 2, 1, 2, 10, pole)
			_rect(img, 4, 1, 7, 5, Color(0.95, 0.78, 1.0))
			_rect(img, 4, 4, 5, 2, Color(0.74, 0.55, 0.85))
		"cash":
			_circle(img, 6.0, 6.0, 5.0, Color(0.95, 0.82, 0.38))
			_circle(img, 6.0, 6.0, 3.8, Color(0.78, 0.62, 0.22))
			_rect(img, 5, 3, 2, 6, Color(0.98, 0.9, 0.58))
		"research":
			_circle(img, 6.0, 6.0, 4.6, Color(0.52, 0.82, 0.98))
			_rect(img, 5, 2, 2, 8, Color(0.86, 0.95, 1.0))
			_rect(img, 2, 5, 8, 2, Color(0.86, 0.95, 1.0))
			_circle(img, 6.0, 6.0, 1.4, Color(0.1, 0.16, 0.22))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache[kind] = tex
	return tex
