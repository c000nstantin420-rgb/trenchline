extends RefCounted
## Fog.gd — per-team visibility grid + fog-of-war shader and texture.

const Data = preload("res://scripts/data.gd")

var vis0: PackedByteArray = PackedByteArray()
var vis1: PackedByteArray = PackedByteArray()
var exp0: PackedByteArray = PackedByteArray()
var exp1: PackedByteArray = PackedByteArray()

var img: Image = null
var small: Image = null
var tex: ImageTexture = null
var mini_img: Image = null
var mini_tex: ImageTexture = null
var material: ShaderMaterial = null
var rect: ColorRect = null
var acc: float = 0.0
var ver: int = 0
var _mw: int = 0
var _mh: int = 0
var _last_sig: int = 0
var _has_tex: bool = false


func _init() -> void:
	_alloc_dims()
	_build_material()


func _alloc_dims() -> void:
	_mw = int(Data.MAPW)
	_mh = int(Data.MAPH)
	var n: int = _mw * _mh
	_has_tex = false
	for a in [vis0, vis1, exp0, exp1]:
		a.resize(n)
	vis0.fill(0)
	vis1.fill(0)
	# ensure first allocation is flagged
	if _mw != int(Data.MAPW) or _mh != int(Data.MAPH):
		_has_tex = false
	exp0.fill(0)
	exp1.fill(0)
	small = Image.create(_mw, _mh, false, Image.FORMAT_RGBA8)
	small.fill(Color(0, 0, 0, 0.975))
	img = Image.create(_mw, _mh, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0.975))
	img.generate_mipmaps()
	mini_img = Image.create(_mw, _mh, false, Image.FORMAT_RGBA8)
	mini_img.fill(Color(0, 0, 0, 0.86))
	tex = ImageTexture.create_from_image(img)
	mini_tex = ImageTexture.create_from_image(mini_img)
	if material != null:
		material.set_shader_parameter("fog_tex", tex)
	if rect != null:
		rect.size = Data.map_px()


func _build_material() -> void:
	material = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\n"
	sh.code += "uniform sampler2D fog_tex : filter_linear, repeat_disable;\n"
	sh.code += "uniform float team = 0.0;\n"
	sh.code += "void fragment() {\n"
	sh.code += "\tvec4 f = texture(fog_tex, UV);\n"
	sh.code += "\tfloat v = mix(f.r, f.b, team);\n"
	sh.code += "\tfloat e = mix(f.g, f.a, team);\n"
	sh.code += "\tfloat a = mix(0.94, 0.52, smoothstep(0.0, 0.3, e));\n"
	sh.code += "\ta = mix(a, 0.0, smoothstep(0.4, 0.92, v));\n"
	sh.code += "\tCOLOR = vec4(0.012, 0.02, 0.035, a);\n"
	sh.code += "}\n"
	material.shader = sh
	material.set_shader_parameter("fog_tex", tex)
	material.set_shader_parameter("team", 0.0)
	rect = ColorRect.new()
	rect.size = Data.map_px()
	rect.position = Vector2.ZERO
	rect.material = material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.z_index = 60


func ensure_dims() -> void:
	if _mw != int(Data.MAPW) or _mh != int(Data.MAPH) or vis0.size() != int(Data.MAPW) * int(Data.MAPH):
		_alloc_dims()


func set_team(t: int) -> void:
	material.set_shader_parameter("team", float(t))


var _last_motion: float = -1e30

func tick(game, dt: float) -> void:
	acc += dt
	if acc >= 0.25:
		acc = 0.0
		# Cheap motion signature: skip the expensive full recompute if nothing moved/changed.
		var sig: float = 0.0
		for u in game.units:
			if u.alive:
				sig += floor(u.position.x * 0.25) * 0.37 + floor(u.position.y * 0.25) * 0.73
		for b in game.world.buildings:
			if b.alive and b.team >= 0:
				sig += float(b.team + 1) * 11.0 + float(b.hp) * 0.013
		if sig == _last_motion:
			return
		_last_motion = sig
		compute(game)


func compute(game) -> void:
	ensure_dims()
	vis0.fill(0)
	vis1.fill(0)
	var world = game.world
	for u in game.units:
		if not u.alive or u.garrison != null:
			continue
		var r: int = int(ceil(u.vision_px() / float(Data.TS)))
		_stamp(world, u.team, u.cell(), r, u.role == "air")
	for b in world.buildings:
		if not b.alive or b.team < 0:
			continue
		var rb: int = int(ceil(float(b.def.get("vision", 200.0)) / float(Data.TS)))
		var center: Vector2i = Vector2i(b.cx + int(b.w / 2), b.cy + int(b.h / 2))
		_stamp(world, b.team, center, rb)
	# own buildings are always known
	for b in world.buildings:
		if b.team >= 0:
			var ex: PackedByteArray = exp0 if b.team == 0 else exp1
			for y in range(b.cy, b.cy + b.h):
				for x in range(b.cx, b.cx + b.w):
					if x >= 0 and y >= 0 and x < Data.MAPW and y < Data.MAPH:
						ex[y * Data.MAPW + x] = 1
	_has_tex = true
	refresh_tex()


func _stamp(world, team: int, c: Vector2i, r_tiles: int, air: bool = false) -> void:
	var nx: PackedByteArray = vis0 if team == 0 else vis1
	var ex: PackedByteArray = exp0 if team == 0 else exp1
	var r2: int = r_tiles * r_tiles
	for dy in range(-r_tiles, r_tiles + 1):
		for dx in range(-r_tiles, r_tiles + 1):
			if dx * dx + dy * dy > r2:
				continue
			var cx: int = c.x + dx
			var cy: int = c.y + dy
			if cx < 0 or cy < 0 or cx >= Data.MAPW or cy >= Data.MAPH:
				continue
			var i: int = cy * Data.MAPW + cx
			if nx[i] != 0:
				continue
			# forests hide what is inside from the air beyond a few tiles
			if air and world.ground[i] == Data.G_FOREST and (dx * dx + dy * dy) > 25:
				continue
			if air or world.los(c, Vector2i(cx, cy)):
				nx[i] = 1
				ex[i] = 1


func refresh_tex() -> void:
	var w: int = int(Data.MAPW)
	var h: int = int(Data.MAPH)
	var n: int = w * h
	var data := PackedByteArray()
	data.resize(n * 4)
	var md := PackedByteArray()
	md.resize(n * 4)
	for i in n:
		var v0: bool = vis0[i] != 0
		var e0: bool = exp0[i] != 0
		data[i * 4] = 255 if v0 else 0
		data[i * 4 + 1] = 255 if e0 else 0
		data[i * 4 + 2] = 255 if vis1[i] != 0 else 0
		data[i * 4 + 3] = 255 if exp1[i] != 0 else 0
		md[i * 4] = 3
		md[i * 4 + 1] = 5
		md[i * 4 + 2] = 8
		md[i * 4 + 3] = 0 if v0 else (56 if e0 else 140)
	var base: Image = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	var full: Image = Image.create(w, h, true, Image.FORMAT_RGBA8)
	full.blit_rect(base, Rect2i(0, 0, w, h), Vector2i.ZERO)
	full.generate_mipmaps()
	img = full
	tex.update(img)
	mini_img = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, md)
	mini_tex.update(mini_img)
	ver += 1


func visible_at(team: int, cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= Data.MAPW or cell.y >= Data.MAPH:
		return false
	return (vis0 if team == 0 else vis1)[cell.y * Data.MAPW + cell.x] != 0


func explored_at(team: int, cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= Data.MAPW or cell.y >= Data.MAPH:
		return false
	return (exp0 if team == 0 else exp1)[cell.y * Data.MAPW + cell.x] != 0


func visible_pos(team: int, pos: Vector2) -> bool:
	return visible_at(team, Vector2i(int(pos.x) / Data.TS, int(pos.y) / Data.TS))
