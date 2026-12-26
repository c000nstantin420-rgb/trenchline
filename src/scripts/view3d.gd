extends Node3D
## View3d.gd — 3D render layer: heightmap terrain mesh, fog shader, buildings, vehicles, soldiers, trees.
## Simulation stays on the 2D grid (world px); this layer only renders state.

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")

const TS := 32.0
const HU := Data.ELEV_UNIT
const CHUNK := 64
const BASE_DIST := 36.0
const PITCH_DEG := -50.0
const FOV := 40.0
const SHADOWS := true

const G_TILE := ["grass", "field", "forest", "town", "road", "water", "mud", "forest"]

var game = null
var cam: Camera3D
var sun: DirectionalLight3D
var terrain_mat: ShaderMaterial
var trees_mat: ShaderMaterial
var ovl_mat: ShaderMaterial
var ground_tex: ImageTexture
var hmap_tex: ImageTexture
var _trees2: MultiMeshInstance3D
var _soldier_buckets: Dictionary = {}
var _soldier_prev: Dictionary = {}
var _smoke_acc: float = 0.0
var _dyn_ver: int = -1
var _dyn_mm: MultiMeshInstance3D = null
var _fire_mm: MultiMeshInstance3D = null
var _vege_lookup: Dictionary = {}
var _vege_mms: Array = []
var _hidden_vege: Dictionary = {}
var fog_img: Image
var fog_tex: ImageTexture
var _fog_ver: int = -1
var chunks: Dictionary = {}
var bld_nodes: Dictionary = {}
var unit_nodes: Dictionary = {}
var soldier_nodes: Dictionary = {}
var _mats: Dictionary = {}
var _trees: MultiMeshInstance3D = null
var _rally: Dictionary = {}
var _zone_nodes: Dictionary = {}


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 0.5
	cam.far = 420.0
	cam.current = true
	add_child(cam)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, -36.0, 0.0)
	sun.light_energy = 1.55
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = SHADOWS
	sun.directional_shadow_max_distance = 95.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	# ground skirt: hides the void beyond the map edge
	var skirt := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900.0, 900.0)
	skirt.mesh = pm
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(0.13, 0.17, 0.11)
	skirt.material_override = smat
	skirt.position = Vector3(float(Data.MAPW) * 0.5, -0.6, float(Data.MAPH) * 0.5)
	add_child(skirt)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.012, 0.016)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.65, 0.78)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	add_child(we)

	_make_terrain_mats()
	_reset_fog_tex()


# ============================================================ materials

func _make_terrain_mats() -> void:
	terrain_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D ground : filter_linear, repeat_disable;
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform sampler2D fog3d : filter_linear_mipmap, repeat_disable;
uniform vec2 map_size = vec2(256.0, 256.0);
varying vec3 wpos;
varying float rock;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rock = COLOR.a;
}
void fragment() {
	vec2 uv = wpos.xz / map_size;
	vec3 t = texture(ground, uv).rgb;
	float n = h21(floor(wpos.xz * 10.0));
	t *= 0.85 + 0.30 * n;
	vec3 rk = vec3(0.30, 0.29, 0.27) * (0.75 + 0.45 * n);
	t = mix(t, rk, clamp(rock, 0.0, 1.0));
	vec4 hm = texture(hmap, uv);
	float el = hm.r * 4.0;
	float cont = fract(el);
	float cl = smoothstep(0.84, 0.94, cont) * (1.0 - smoothstep(0.965, 1.0, cont)) * step(0.05, el);
	t = mix(t, t * 0.60, cl * 0.50);
	t *= 1.0 + 0.05 * el * 0.25;
	if (hm.g > 0.5) {
		float wv = h21(floor(wpos.xz * 6.0 + vec2(TIME * 0.9, TIME * 0.35)));
		float wv2 = h21(floor(wpos.xz * 3.0 - vec2(TIME * 0.4, TIME * 0.2)) + 3.0);
		t = mix(t, t * (0.75 + 0.5 * wv) + vec3(0.03, 0.06, 0.07) * wv2, 0.85);
		t += vec3(0.10, 0.14, 0.16) * smoothstep(0.86, 0.98, wv) * (0.7 + 0.3 * sin(TIME * 1.3 + wpos.x * 1.7 + wpos.z * 1.1));
	} else {
		float nw = texture(hmap, uv + vec2(0.0045, 0.0045)).g + texture(hmap, uv - vec2(0.0045, 0.0045)).g;
		t = mix(t, vec3(0.47, 0.49, 0.44), clamp(nw, 0.0, 1.0) * 0.30);
	}
	vec3 f = texture(fog3d, uv).rgb;
	float lit = smoothstep(0.42, 0.95, textureLod(fog3d, wpos.xz / map_size, 1.7).r);
	float seen = smoothstep(0.0, 0.35, f.g);
	float shade = mix(0.46, mix(0.80, 1.0, seen), lit);
	ALBEDO = t * COLOR.rgb * shade;
	ROUGHNESS = 1.0;
}
"""
	terrain_mat.shader = sh

	trees_mat = ShaderMaterial.new()
	var sh2 := Shader.new()
	sh2.code = """shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D fog3d : filter_linear_mipmap, repeat_disable;
uniform vec2 map_size = vec2(256.0, 256.0);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 f = texture(fog3d, wpos.xz / map_size).rgb;
	float lit = smoothstep(0.42, 0.95, textureLod(fog3d, wpos.xz / map_size, 1.7).r);
	float seen = smoothstep(0.0, 0.35, f.g);
	float shade = mix(0.42, mix(0.72, 1.0, seen), lit);
	ALBEDO = COLOR.rgb * shade;
	ROUGHNESS = 1.0;
}
"""
	trees_mat.shader = sh2

	ovl_mat = ShaderMaterial.new()
	var sh3 := Shader.new()
	sh3.code = """shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, blend_mix;
uniform sampler2D atlas : filter_nearest, repeat_disable;
uniform sampler2D fog3d : filter_linear_mipmap, repeat_disable;
uniform vec2 map_size = vec2(256.0, 256.0);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.06) { discard; }
	vec3 f = texture(fog3d, wpos.xz / map_size).rgb;
	float lit = smoothstep(0.42, 0.95, textureLod(fog3d, wpos.xz / map_size, 1.7).r);
	float seen = smoothstep(0.0, 0.35, f.g);
	float shade = mix(0.46, mix(0.80, 1.0, seen), lit);
	ALBEDO = t.rgb * shade;
	ALPHA = t.a;
	ROUGHNESS = 1.0;
}
"""
	ovl_mat.shader = sh3


func _mat(key: String, col: Color) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.95
	m.metallic = 0.0
	_mats[key] = m
	return m


func _mat_team(key: String, team: int) -> StandardMaterial3D:
	var c: Color = Color(0.27, 0.33, 0.22) if team == 0 else (Color(0.42, 0.30, 0.21) if team == 1 else Color(0.45, 0.45, 0.43))
	return _mat(key, c)


func _mat_acc(key: String, team: int) -> StandardMaterial3D:
	var c: Color = Color(0.22, 0.72, 0.98) if team == 0 else (Color(0.95, 0.34, 0.22) if team == 1 else Color(0.72, 0.72, 0.7))
	return _mat(key, c)


# ============================================================ terrain

func _reset_fog_tex() -> void:
	var fw: int = int(Data.MAPW)
	var fh: int = int(Data.MAPH)
	fog_img = Image.create(fw, fh, true, Image.FORMAT_RGBA8)
	fog_img.fill(Color(0, 0, 0, 1))
	fog_img.generate_mipmaps()
	fog_tex = ImageTexture.create_from_image(fog_img)
	terrain_mat.set_shader_parameter("fog3d", fog_tex)
	trees_mat.set_shader_parameter("fog3d", fog_tex)
	ovl_mat.set_shader_parameter("fog3d", fog_tex)


func _apply_map_params() -> void:
	var ms := Vector2(float(Data.MAPW), float(Data.MAPH))
	terrain_mat.set_shader_parameter("map_size", ms)
	trees_mat.set_shader_parameter("map_size", ms)
	ovl_mat.set_shader_parameter("map_size", ms)


func build_world() -> void:
	_built_w = int(Data.MAPW)
	_built_h = int(Data.MAPH)
	_apply_map_params()
	_bake_ground()
	_build_hmap()
	ovl_mat.set_shader_parameter("atlas", Art.overlay_atlas())
	# chunks are streamed lazily around the camera in _stream_chunks (see _process)
	_build_trees()
	game.world.dirty_cells.clear()


func _bake_ground() -> void:
	var mw: int = int(Data.MAPW)
	var mh: int = int(Data.MAPH)
	var bs: int = 2
	var W: int = mw * bs
	var H: int = mh * bs
	var w = game.world
	var pal: Array = [
		Color(0.245, 0.315, 0.195), Color(0.42, 0.36, 0.215), Color(0.115, 0.175, 0.10),
		Color(0.345, 0.325, 0.29), Color(0.27, 0.265, 0.25), Color(0.065, 0.165, 0.255),
		Color(0.25, 0.205, 0.145), Color(0.075, 0.125, 0.07),
	]
	var water_i: int = Data.G_WATER
	var road_i: int = Data.G_ROAD
	var field_i: int = Data.G_FIELD
	var town_i: int = Data.G_TOWN
	var mud_i: int = Data.G_MUD
	var forest_i: int = Data.G_FOREST
	var forest_dense_i: int = Data.G_FOREST_DENSE
	var ground: PackedByteArray = w.ground
	var elev: PackedByteArray = w.elev
	var road_ax := PackedByteArray()
	road_ax.resize(mw * mh)
	for y in mh:
		for x in mw:
			var i: int = y * mw + x
			if ground[i] != road_i:
				continue
			var l: bool = x > 0 and ground[i - 1] == road_i
			var r: bool = x < mw - 1 and ground[i + 1] == road_i
			var u: bool = y > 0 and ground[i - mw] == road_i
			var dn: bool = y < mh - 1 and ground[i + mw] == road_i
			if (l or r) and not (u or dn):
				road_ax[i] = 1
			elif (u or dn) and not (l or r):
				road_ax[i] = 2
			elif (l or r) and (u or dn):
				road_ax[i] = 3
	var data := PackedByteArray()
	data.resize(W * H * 4)
	var di: int = 0
	for py in H:
		for px in W:
			var fx: float = (float(px) + 0.5) / float(bs) - 0.5
			var fy: float = (float(py) + 0.5) / float(bs) - 0.5
			var x0: int = int(floor(fx))
			var y0: int = int(floor(fy))
			var tx: float = clampf((fx - float(x0) - 0.10) / 0.80, 0.0, 1.0)
			var ty: float = clampf((fy - float(y0) - 0.10) / 0.80, 0.0, 1.0)
			var ix0: int = clampi(x0, 0, mw - 1)
			var ix1: int = clampi(x0 + 1, 0, mw - 1)
			var iy0: int = clampi(y0, 0, mh - 1) * mw
			var iy1: int = clampi(y0 + 1, 0, mh - 1) * mw
			var c00: Color = pal[ground[iy0 + ix0]]
			var c10: Color = pal[ground[iy0 + ix1]]
			var c01: Color = pal[ground[iy1 + ix0]]
			var c11: Color = pal[ground[iy1 + ix1]]
			var c: Color = c00.lerp(c10, tx).lerp(c01.lerp(c11, tx), ty)
			var cx: int = clampi(int((float(px) + 0.5) / float(bs)), 0, mw - 1)
			var cy: int = clampi(int((float(py) + 0.5) / float(bs)), 0, mh - 1)
			var ci: int = cy * mw + cx
			var g: int = ground[ci]
			var u: float = (float(px % bs) + 0.5) / float(bs)
			var vv: float = (float(py % bs) + 0.5) / float(bs)
			var hv: float = 0.5
			if g == field_i:
				var fur: float = 0.86 + 0.14 * sin(u * 26.0 + float(cx) * 1.7 + vv * 3.0)
				c = c.lerp(c * fur, 0.85)
			elif g == road_i:
				var ax: int = road_ax[ci]
				if ax == 1 and absf(vv - 0.5) < 0.065 and fmod(u * 2.0, 1.0) < 0.55:
					c = Color(0.70, 0.66, 0.50).lerp(c, 0.25)
				elif ax == 2 and absf(u - 0.5) < 0.065 and fmod(vv * 2.0, 1.0) < 0.55:
					c = Color(0.70, 0.66, 0.50).lerp(c, 0.25)
				c = c * (0.94 + 0.12 * hv)
			elif g == water_i:
				c = c * (0.90 + 0.22 * hv) + Color(0.02, 0.045, 0.055) * (0.5 + 0.5 * sin(u * 12.0 + vv * 7.0 + float(cx + cy)))
				var gl: int = ground[ci - 1] if cx > 0 else g
				var gr: int = ground[ci + 1] if cx < mw - 1 else g
				var gu: int = ground[ci - mw] if cy > 0 else g
				var gd: int = ground[ci + mw] if cy < mh - 1 else g
				var sh: float = 0.0
				if gl != water_i:
					sh = maxf(sh, 1.0 - u / 0.32)
				if gr != water_i:
					sh = maxf(sh, 1.0 - (1.0 - u) / 0.32)
				if gu != water_i:
					sh = maxf(sh, 1.0 - vv / 0.32)
				if gd != water_i:
					sh = maxf(sh, 1.0 - (1.0 - vv) / 0.32)
				if sh > 0.0:
					c = c.lerp(Color(0.22, 0.36, 0.40), clampf(sh, 0.0, 1.0) * 0.45)
					if sh > 0.72:
						c = c.lerp(Color(0.58, 0.64, 0.62), (sh - 0.72) * 1.5)
			elif g == town_i:
				c = c * 0.98
			elif g == mud_i:
				c = c * (0.84 + 0.30 * hv) + Color(0.05, 0.04, 0.03) * (0.5 + 0.5 * sin(vv * 9.0 + float(cy)))
			elif g == forest_i or g == forest_dense_i:
				c = c * ((0.82 if g == forest_i else 0.66) + 0.34 * hv)
			else:
				c = c * (0.92 + 0.16 * hv)
				if elev[ci] > 0:
					c = c.lightened(0.02 * float(elev[ci]))
			data[di] = int(clampf(c.r, 0.0, 1.0) * 255.0)
			data[di + 1] = int(clampf(c.g, 0.0, 1.0) * 255.0)
			data[di + 2] = int(clampf(c.b, 0.0, 1.0) * 255.0)
			data[di + 3] = 255
			di += 4
	var img: Image = Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, data)
	ground_tex = ImageTexture.create_from_image(img)
	terrain_mat.set_shader_parameter("ground", ground_tex)


func _build_hmap() -> void:
	var mw: int = int(Data.MAPW)
	var mh: int = int(Data.MAPH)
	var data := PackedByteArray()
	data.resize(mw * mh * 4)
	var elev: PackedByteArray = game.world.elev
	var ground: PackedByteArray = game.world.ground
	var strct: PackedByteArray = game.world.strct
	for i in mw * mh:
		data[i * 4] = int(float(elev[i]) / float(Data.ELEV_MAX) * 255.0)
		var wat: bool = ground[i] == Data.G_WATER and strct[i] != Data.S_BRIDGE and strct[i] != Data.S_PONTOON
		data[i * 4 + 1] = 255 if wat else 0
		data[i * 4 + 2] = 0
		data[i * 4 + 3] = 255
	var img: Image = Image.create_from_data(mw, mh, false, Image.FORMAT_RGBA8, data)
	hmap_tex = ImageTexture.create_from_image(img)
	terrain_mat.set_shader_parameter("hmap", hmap_tex)


func corner_h(cx: int, cy: int) -> float:
	var s: float = 0.0
	var n: int = 0
	var land: bool = false
	for dy in [-1, 0]:
		for dx in [-1, 0]:
			var x: int = cx + dx
			var y: int = cy + dy
			if x < 0 or y < 0 or x >= Data.MAPW or y >= Data.MAPH:
				continue
			var i: int = y * Data.MAPW + x
			s += float(game.world.elev[i])
			n += 1
			if game.world.ground[i] != Data.G_WATER:
				land = true
	if n == 0:
		return 0.07
	return (0.07 if land else 0.0) + (s / float(n)) * HU


func ground_y(wpos: Vector2) -> float:
	var gx: float = wpos.x / TS
	var gz: float = wpos.y / TS
	var x0: int = floori(gx)
	var z0: int = floori(gz)
	var tx: float = gx - float(x0)
	var tz: float = gz - float(z0)
	var h00: float = corner_h(x0, z0)
	var h10: float = corner_h(x0 + 1, z0)
	var h01: float = corner_h(x0, z0 + 1)
	var h11: float = corner_h(x0 + 1, z0 + 1)
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func _tile_name(x: int, y: int) -> String:
	var w = game.world
	var i: int = y * Data.MAPW + x
	var g: int = w.ground[i]
	var nm: String = G_TILE[g]
	if w.elev[i] != 0 and (g == Data.G_GRASS or g == Data.G_FIELD or g == Data.G_FOREST or g == Data.G_MUD):
		nm = "hill"
	var s: int = w.strct[i]
	if s == Data.S_TRENCH:
		nm = w._trench_kind(x, y)
	elif s == Data.S_RAIL:
		nm = w._rail_kind(x, y)
	elif s == Data.S_BRIDGE or s == Data.S_PONTOON:
		nm = "bridge"
	if not Art.ATLAS.has(nm):
		nm = "grass"
	return nm


func _ovl_name(x: int, y: int) -> String:
	var w = game.world
	var i: int = y * Data.MAPW + x
	var s: int = w.strct[i]
	if s == Data.S_NONE and w.mines.has(i):
		if int(w.mines[i]) == 0:
			return "mine"
		if (int(w.mines_seen.get(i, 0)) & 1) != 0:
			return "mine_e"
		return ""
	if s == Data.S_TRENCH:
		return w._trench_kind(x, y)
	if s == Data.S_RAIL:
		var rl2: bool = w.strct_at(x - 1, y) == Data.S_RAIL
		var rr2: bool = w.strct_at(x + 1, y) == Data.S_RAIL
		var ru2: bool = w.strct_at(x, y - 1) == Data.S_RAIL
		var rd2: bool = w.strct_at(x, y + 1) == Data.S_RAIL
		if (rl2 or rr2) and (ru2 or rd2):
			if (rl2 and rr2) and (ru2 and rd2):
				return "rail_x"
			if rl2 and ru2:
				return "rail_lu"
			if rr2 and ru2:
				return "rail_ru"
			if rl2 and rd2:
				return "rail_ld"
			if rr2 and rd2:
				return "rail_rd"
			return "rail_x"
		return w._rail_kind(x, y)
	if s == Data.S_BRIDGE:
		if w.strct_at(x, y - 1) == Data.S_BRIDGE or w.strct_at(x, y + 1) == Data.S_BRIDGE:
			return "bridge_v"
		return "bridge"
	if s == Data.S_PONTOON:
		if w.strct_at(x, y - 1) == Data.S_PONTOON or w.strct_at(x, y + 1) == Data.S_PONTOON:
			return "pontoon_v"
		return "pontoon"
	return ""


func _build_chunk(cc: Vector2i) -> void:
	var x0: int = cc.x * CHUNK
	var z0: int = cc.y * CHUNK
	var x1: int = mini(x0 + CHUNK, Data.MAPW)
	var z1: int = mini(z0 + CHUNK, Data.MAPH)
	if x0 >= x1 or z0 >= z1:
		return
	var w = game.world
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var so := SurfaceTool.new()
	so.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_ovl: bool = false
	for y in range(z0, z1):
		for x in range(x0, x1):
			var i: int = y * Data.MAPW + x
			var sr: int = w.strct[i]
			var h00: float = corner_h(x, y)
			var h10: float = corner_h(x + 1, y)
			var h01: float = corner_h(x, y + 1)
			var h11: float = corner_h(x + 1, y + 1)
			var dip: float = 0.0
			if sr == Data.S_TRENCH:
				dip = -0.10
			elif sr == Data.S_BRIDGE:
				dip = 0.05
			elif sr == Data.S_PONTOON:
				dip = 0.045
			var hs_max: float = maxf(maxf(h00, h10), maxf(h01, h11))
			var hs_min: float = minf(minf(h00, h10), minf(h01, h11))
			var spread: float = hs_max - hs_min
			var hv: int = w.elev[i]
			var sh: float = 0.985 + 0.015 * float((x * 31 + y * 17) % 4) / 3.0 + float(hv) * 0.02
			sh *= 1.0 - clampf(spread * 0.62, 0.0, 0.42)
			var rk: float = clampf((spread - 0.20) * 2.2, 0.0, 0.9)
			var col := Color(sh, sh, sh, rk)
			var xf: float = float(x)
			var zf: float = float(y)
			var va := Vector3(xf, h00 + dip, zf)
			var vb := Vector3(xf, h01 + dip, zf + 1.0)
			var vc := Vector3(xf + 1.0, h11 + dip, zf + 1.0)
			var vd := Vector3(xf + 1.0, h10 + dip, zf)
			st.set_color(col)
			st.set_uv(Vector2(0.0, 0.0))
			st.add_vertex(va)
			st.set_uv(Vector2(0.0, 1.0))
			st.add_vertex(vb)
			st.set_uv(Vector2(1.0, 1.0))
			st.add_vertex(vc)
			st.set_uv(Vector2(0.0, 0.0))
			st.add_vertex(va)
			st.set_uv(Vector2(1.0, 1.0))
			st.add_vertex(vc)
			st.set_uv(Vector2(1.0, 0.0))
			st.add_vertex(vd)
			var on: String = _ovl_name(x, y)
			if on != "":
				has_ovl = true
				var oidx: int = int(Art.OVL.get(on, 0))
				var ou0: float = float(oidx % 8) / 8.0
				var ov0: float = float(int(oidx / 8)) / 4.0
				var ou1: float = ou0 + 0.125
				var ov1: float = ov0 + 0.25
				var lift: float = dip + 0.022
				var oa := Vector3(xf, h00 + lift, zf)
				var ob := Vector3(xf, h01 + lift, zf + 1.0)
				var oc := Vector3(xf + 1.0, h11 + lift, zf + 1.0)
				var od := Vector3(xf + 1.0, h10 + lift, zf)
				so.set_uv(Vector2(ou0, ov0))
				so.add_vertex(oa)
				so.set_uv(Vector2(ou0, ov1))
				so.add_vertex(ob)
				so.set_uv(Vector2(ou1, ov1))
				so.add_vertex(oc)
				so.set_uv(Vector2(ou0, ov0))
				so.add_vertex(oa)
				so.set_uv(Vector2(ou1, ov1))
				so.add_vertex(oc)
				so.set_uv(Vector2(ou1, ov0))
				so.add_vertex(od)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var omesh: ArrayMesh = null
	if has_ovl:
		so.generate_normals()
		omesh = so.commit()
	var pair: Array = chunks.get(cc, [])
	if pair.is_empty():
		var mi := MeshInstance3D.new()
		add_child(mi)
		var mo := MeshInstance3D.new()
		add_child(mo)
		pair = [mi, mo]
		chunks[cc] = pair
	var mi2: MeshInstance3D = pair[0]
	var mo2: MeshInstance3D = pair[1]
	mi2.mesh = mesh
	mi2.material_override = terrain_mat
	mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mo2.mesh = omesh
	mo2.material_override = ovl_mat
	mo2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_cone(st: SurfaceTool, base_y: float, r: float, hgt: float, col: Color, seg: int = 6) -> void:
	for k in seg:
		var a0: float = TAU * float(k) / float(seg)
		var a1: float = TAU * float(k + 1) / float(seg)
		var p0 := Vector3(cos(a0) * r, base_y, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, base_y, sin(a1) * r)
		var tip := Vector3(0.0, base_y + hgt, 0.0)
		var c0: Color = col * 0.85
		var c1: Color = col * 0.72
		var c2: Color = col * 1.12
		st.set_color(c0)
		st.add_vertex(p0)
		st.set_color(c2)
		st.add_vertex(tip)
		st.set_color(c1)
		st.add_vertex(p1)


func _pine_mesh(tone: float = 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := Color(0.26, 0.18, 0.11) * tone
	for k in 4:
		var a0: float = TAU * float(k) / 4.0
		var a1: float = TAU * float(k + 1) / 4.0
		var t0 := Vector3(cos(a0) * 0.07, -0.35, sin(a0) * 0.07)
		var t1 := Vector3(cos(a1) * 0.07, -0.35, sin(a1) * 0.07)
		var t2 := Vector3(cos(a0) * 0.045, 0.55, sin(a0) * 0.045)
		var t3 := Vector3(cos(a1) * 0.045, 0.55, sin(a1) * 0.045)
		st.set_color(trunk)
		st.add_vertex(t0)
		st.add_vertex(t3)
		st.add_vertex(t1)
		st.set_color(trunk)
		st.add_vertex(t0)
		st.add_vertex(t2)
		st.add_vertex(t3)
	_add_cone(st, 0.38, 0.62, 1.05, Color(0.19, 0.33, 0.16) * tone, 4)
	_add_cone(st, 1.05, 0.40, 0.85, Color(0.24, 0.39, 0.19) * tone, 4)
	st.generate_normals()
	return st.commit()


func _bush_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cone(st, 0.0, 0.48, 0.56, Color(0.22, 0.34, 0.17), 4)
	st.generate_normals()
	return st.commit()


func _rock_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg: int = 5
	var ring_y: float = 0.15
	var ring_r: float = 0.34
	var top := Vector3(0.0, 0.54, 0.0)
	var bot := Vector3(0.0, -0.12, 0.0)
	for k in seg:
		var a0: float = TAU * float(k) / float(seg)
		var a1: float = TAU * float(k + 1) / float(seg)
		var p0 := Vector3(cos(a0) * ring_r, ring_y, sin(a0) * ring_r)
		var p1 := Vector3(cos(a1) * ring_r, ring_y, sin(a1) * ring_r)
		st.set_color(Color(0.38, 0.37, 0.35))
		st.add_vertex(p0)
		st.set_color(Color(0.52, 0.50, 0.47))
		st.add_vertex(top)
		st.set_color(Color(0.45, 0.43, 0.41))
		st.add_vertex(p1)
		st.set_color(Color(0.38, 0.37, 0.35))
		st.add_vertex(p0)
		st.set_color(Color(0.30, 0.29, 0.28))
		st.add_vertex(bot)
		st.set_color(Color(0.45, 0.43, 0.41))
		st.add_vertex(p1)
	st.generate_normals()
	return st.commit()


func _mm_pines(cells: Array, mesh: ArrayMesh, bucket: int = -1) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = cells.size()
	for k in cells.size():
		var c: Vector2i = cells[k]
		if bucket >= 0:
			_vege_lookup[c.y * int(Data.MAPW) + c.x] = bucket * 1000000 + k
		var jx: float = float((c.x * 13 + c.y * 7) % 10) * 0.03 - 0.15
		var jz: float = float((c.x * 7 + c.y * 11) % 10) * 0.03 - 0.15
		var sc: float = 0.72 + float((c.x * 3 + c.y * 5) % 5) * 0.11
		var gy: float = ground_y(Vector2((float(c.x) + 0.5 + jx) * TS, (float(c.y) + 0.5 + jz) * TS))
		var b := Basis.IDENTITY.scaled(Vector3(sc, sc, sc)).rotated(Vector3.UP, float((c.x + c.y) % 7) * 0.6)
		mm.set_instance_transform(k, Transform3D(b, Vector3(float(c.x) + 0.5 + jx, gy - 0.04, float(c.y) + 0.5 + jz)))
	return mm


func _mm_static(cells: Array, mesh: ArrayMesh, hash_a: int, hash_b: int, scale_base: float, lift: float, bucket: int = -1) -> MultiMeshInstance3D:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.mesh = mesh
	m.instance_count = cells.size()
	for k in cells.size():
		var c: Vector2i = cells[k]
		if bucket >= 0:
			_vege_lookup[c.y * int(Data.MAPW) + c.x] = bucket * 1000000 + k
		var ox: float = float((c.x * 7 + c.y * 3) % 8) * 0.05 - 0.2
		var oz: float = float((c.y * 5 + c.x * 3) % 8) * 0.05 - 0.2
		var sc: float = scale_base + float((c.x * hash_a + c.y * hash_b) % 5) * 0.14
		var mn := minf(3.0, absf(float((c.x * 3 + c.y * 5) % 7)))
		var b := Basis.IDENTITY.scaled(Vector3(sc, sc * 0.88, sc)).rotated(Vector3.UP, mn * 0.45)
		var px: float = float(c.x) + 0.5 + ox
		var pz: float = float(c.y) + 0.5 + oz
		m.set_instance_transform(k, Transform3D(b, Vector3(px, ground_y(Vector2(px * TS, pz * TS)) + lift, pz)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = m
	mi.material_override = trees_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _build_trees() -> void:
	var w = game.world
	# keep vegetation density per area constant on larger maps (fewer instances per forest tile)
	var vf: float = clampf(65536.0 / float(Data.MAPW * Data.MAPH), 26.0 / 100.0, 1.0)
	_vege_lookup.clear()
	_hidden_vege.clear()
	_vege_mms.clear()
	var keep_a: Array = []
	var keep_b: Array = []
	var bushes: Array = []
	var rocks: Array = []
	for y in range(1, Data.MAPH - 1):
		for x in range(1, Data.MAPW - 1):
			var i: int = y * Data.MAPW + x
			var gi: int = int(w.ground[i])
			if (gi == Data.G_FOREST or gi == Data.G_FOREST_DENSE) and w.strct[i] == 0 and w.bi[i] == 0:
				var dens: float = 95.0 if gi == Data.G_FOREST_DENSE else 55.0
				if float(((x * 73856093) ^ (y * 19349663)) % 100) < dens * vf:
					if (x * 13 + y * 29) % 2 == 0:
						keep_a.append(Vector2i(x, y))
					else:
						keep_b.append(Vector2i(x, y))
				var bdens: float = 70.0 if gi == Data.G_FOREST_DENSE else 42.0
				if float((x * 911 + y * 337) % 100) < bdens * vf:
					bushes.append(Vector2i(x, y))
			elif gi != Data.G_WATER and w.strct[i] == 0 and w.bi[i] == 0:
				if float((x * 577 + y * 811) % 997) < 60.0 * vf:
					var h00: float = corner_h(x, y)
					var h10: float = corner_h(x + 1, y)
					var h01: float = corner_h(x, y + 1)
					var h11: float = corner_h(x + 1, y + 1)
					var sp: float = maxf(maxf(h00, h10), maxf(h01, h11)) - minf(minf(h00, h10), minf(h01, h11))
					if sp >= 0.38 or (w.elev[i] >= 3 and (x + y) % 3 == 0):
						rocks.append(Vector2i(x, y))
	_trees = MultiMeshInstance3D.new()
	_trees.multimesh = _mm_pines(keep_a, _pine_mesh(0.85), 0)
	_trees.material_override = trees_mat
	_trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trees)
	_trees2 = MultiMeshInstance3D.new()
	_trees2.multimesh = _mm_pines(keep_b, _pine_mesh(1.12), 1)
	_trees2.material_override = trees_mat
	_trees2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trees2)
	_vege_mms = [_trees.multimesh, _trees2.multimesh]
	var bmi: MultiMeshInstance3D = _mm_static(bushes, _bush_mesh(), 7, 3, 0.85, -0.02, 2)
	_vege_mms.append(bmi.multimesh)
	var rmi: MultiMeshInstance3D = _mm_static(rocks, _rock_mesh(), 3, 11, 0.85, -0.05, 3)
	_vege_mms.append(rmi.multimesh)


func _sync_dynamic() -> void:
	if game == null or game.terrain == null:
		return
	var tr = game.terrain
	if not tr.cleared_vege.is_empty():
		while not tr.cleared_vege.is_empty():
			var c: Vector2i = tr.cleared_vege.pop_front()
			var ci: int = c.y * int(Data.MAPW) + c.x
			if _vege_lookup.has(ci) and not _hidden_vege.has(ci):
				_hidden_vege[ci] = true
				var packed: int = int(_vege_lookup[ci])
				var bucket: int = int(packed / 1000000)
				var k: int = packed % 1000000
				if bucket < _vege_mms.size():
					var mm: MultiMesh = _vege_mms[bucket]
					if mm != null and k < mm.instance_count:
						mm.set_instance_transform(k, Transform3D(Basis.IDENTITY.scaled(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -50.0, 0.0)))
	if int(tr.dyn_ver) != _dyn_ver:
		_dyn_ver = int(tr.dyn_ver)
		_rebuild_dyn(tr)


func _flame_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in 2:
		var pts: Array = []
		if q == 0:
			pts = [Vector3(-0.5, 0.0, 0.0), Vector3(0.5, 0.0, 0.0), Vector3(0.5, 1.0, 0.0), Vector3(-0.5, 1.0, 0.0)]
		else:
			pts = [Vector3(0.0, 0.0, -0.5), Vector3(0.0, 0.0, 0.5), Vector3(0.0, 1.0, 0.5), Vector3(0.0, 1.0, -0.5)]
		for tri in [[0, 1, 2], [0, 2, 3]]:
			for ti in tri:
				st.set_color(Color(1, 1, 1, 1))
				st.add_vertex(pts[ti])
	st.generate_normals()
	return st.commit()


func _rebuild_dyn(tr) -> void:
	if _dyn_mm == null:
		_dyn_mm = MultiMeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(1.06, 1.06)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_dyn_mm.material_override = mat
		_dyn_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mm0 := MultiMesh.new()
		mm0.transform_format = MultiMesh.TRANSFORM_3D
		mm0.use_colors = true
		mm0.mesh = pm
		mm0.instance_count = 0
		_dyn_mm.multimesh = mm0
		add_child(_dyn_mm)
		_fire_mm = MultiMeshInstance3D.new()
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.vertex_color_use_as_albedo = true
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_fire_mm.material_override = fmat
		_fire_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fm := MultiMesh.new()
		fm.transform_format = MultiMesh.TRANSFORM_3D
		fm.use_colors = true
		fm.mesh = _flame_mesh()
		fm.instance_count = 0
		_fire_mm.multimesh = fm
		add_child(_fire_mm)
	var fires: Array = []
	var scars: Array = []
	for idx in tr.dyn_cells.keys():
		var cx: int = int(idx) % int(Data.MAPW)
		var cy: int = int(idx) / int(Data.MAPW)
		if game.fog != null and not game.fog.explored_at(0, Vector2i(cx, cy)):
			continue
		if tr.fire_t.has(idx):
			fires.append(int(idx))
		else:
			scars.append(int(idx))
	var mm: MultiMesh = _dyn_mm.multimesh
	mm.instance_count = scars.size()
	for k in scars.size():
		var idx2: int = scars[k]
		var cx2: int = idx2 % int(Data.MAPW)
		var cy2: int = idx2 / int(Data.MAPW)
		var wy: float = ground_y(Vector2((float(cx2) + 0.5) * 32.0, (float(cy2) + 0.5) * 32.0)) + 0.055
		mm.set_instance_transform(k, Transform3D(Basis.IDENTITY.rotated(Vector3.UP, float((cx2 * 5 + cy2 * 3) % 4) * 0.35), Vector3(float(cx2) + 0.5, wy, float(cy2) + 0.5)))
		var col: Color
		if tr.crater_marks.has(idx2):
			col = Color(0.085, 0.08, 0.072, 0.72)
		else:
			col = Color(0.065, 0.055, 0.042, 0.66)
		mm.set_instance_color(k, col)
	var fmm: MultiMesh = _fire_mm.multimesh
	fmm.instance_count = fires.size()
	for k2 in fires.size():
		var fi: int = fires[k2]
		var fx2: int = fi % int(Data.MAPW)
		var fy2: int = fi / int(Data.MAPW)
		var hsh: float = float((fx2 * 37 + fy2 * 19) % 10) / 10.0
		var gy: float = ground_y(Vector2((float(fx2) + 0.5) * 32.0, (float(fy2) + 0.5) * 32.0))
		var sc: float = 0.72 + hsh * 0.55
		var b2 := Basis.IDENTITY.scaled(Vector3(sc, sc * (0.85 + hsh * 0.4), sc)).rotated(Vector3.UP, hsh * 1.9)
		fmm.set_instance_transform(k2, Transform3D(b2, Vector3(float(fx2) + 0.5 + (hsh - 0.5) * 0.18, gy - 0.02, float(fy2) + 0.5 + ((hsh * 7.0) - 0.5) * 0.18)))
		fmm.set_instance_color(k2, Color(1.0, 0.42 + hsh * 0.22, 0.07 + hsh * 0.05, 0.42 + hsh * 0.22))


func _update_dirty() -> void:
	if game.world.dirty_cells.is_empty():
		return
	var seen: Dictionary = {}
	for c in game.world.dirty_cells:
		var cc := Vector2i(int(c.x) / CHUNK, int(c.y) / CHUNK)
		seen[cc] = true
	game.world.dirty_cells.clear()
	for cc in seen.keys():
		_build_chunk(cc)


func _update_fog() -> void:
	if game.fog == null or game.fog.ver == _fog_ver:
		return
	_fog_ver = game.fog.ver
	var mw: int = int(Data.MAPW)
	var mh: int = int(Data.MAPH)
	if fog_img == null or fog_img.get_width() != mw or fog_img.get_height() != mh or fog_tex == null:
		_reset_fog_tex()
	var n: int = mw * mh
	var data := PackedByteArray()
	data.resize(n * 4)
	var v0: PackedByteArray = game.fog.vis0
	var e0: PackedByteArray = game.fog.exp0
	for i in n:
		data[i * 4] = 255 if v0[i] != 0 else 0
		data[i * 4 + 1] = 255 if e0[i] != 0 else 0
		data[i * 4 + 2] = 0
		data[i * 4 + 3] = 255
	var base: Image = Image.create_from_data(mw, mh, false, Image.FORMAT_RGBA8, data)
	fog_img = Image.create(mw, mh, true, Image.FORMAT_RGBA8)
	fog_img.blit_rect(base, Rect2i(0, 0, mw, mh), Vector2i.ZERO)
	fog_img.generate_mipmaps()
	fog_tex.update(fog_img)


# ============================================================ camera / projection

var _last_tick: int = -1
var _last_dyn_tick: int = -1
var _chunk_t: float = 0.0
var _built_w: int = 0
var _built_h: int = 0
var _chunks_nx: int = 0
var _chunks_nz: int = 0
var _warm: int = 0


func _stream_chunks(delta: float) -> void:
	_chunks_nx = int(ceil(float(Data.MAPW) / float(CHUNK)))
	_chunks_nz = int(ceil(float(Data.MAPH) / float(CHUNK)))
	_chunk_t -= delta
	if _chunk_t > 0.0:
		return
	var cell: Vector2 = game.cam_target / float(TS)
	var ccx: int = clampi(int(cell.x) / CHUNK, 0, maxi(0, _chunks_nx - 1))
	var ccz: int = clampi(int(cell.y) / CHUNK, 0, maxi(0, _chunks_nz - 1))
	var best := Vector2i(-1, -1)
	var best_d: int = 99999
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cx: int = ccx + dx
			var cz: int = ccz + dz
			if cx < 0 or cz < 0 or cx >= _chunks_nx or cz >= _chunks_nz:
				continue
			var cc := Vector2i(cx, cz)
			var pair = chunks.get(cc, [])
			var has_mesh: bool = pair.size() > 0 and (pair[0] as MeshInstance3D).mesh != null
			if has_mesh:
				continue
			var d: int = dx * dx + dz * dz
			if d < best_d:
				best_d = d
				best = cc
	if best.x < 0:
		_chunk_t = 0.05
		return
	_build_chunk(best)
	_chunk_t = 0.045


func _process(delta: float) -> void:
	if _built_w != int(Data.MAPW) or _built_h != int(Data.MAPH):
		return  # menu map preview changed dimensions: scene reloads on deploy
	_stream_chunks(delta)
	if game == null:
		return
	_update_camera()
	_update_dirty()
	_update_fog()
	if game.sim_ticks != _last_tick or _warm < 3:
		_last_tick = game.sim_ticks
		_warm += 1
		_sync_buildings()
		_sync_units()
		_sync_soldiers()
		_sync_zones()
		if game.sim_ticks != _last_dyn_tick or _dyn_ver < 0:
			_last_dyn_tick = game.sim_ticks
			_sync_dynamic()
	_smoke_acc += delta
	if _smoke_acc >= 0.4:
		_smoke_acc = 0.0
		if game.state == "play":
			for u in game.units:
				if u.alive and u.visible and u.role != "inf" and u.hp < u.max_hp * 0.5:
					if u.team == 0 or game.unit_visible_to(u, 0):
						game.fx.smoke(u.position + Vector2(4, -2), 1.4, 5.0, Color(0.13, 0.13, 0.14, 0.5))
						if u.hp < u.max_hp * 0.25:
							game.fx.smoke(u.position + Vector2(-5, 2), 0.8, 4.0, Color(1.0, 0.55, 0.15, 0.55))
			for b in game.world.buildings:
				if b.alive and b.hp < b.max_hp * 0.55:
					if b.team == 0 or game.fog.explored_at(0, Vector2i(b.cx + int(b.w / 2), b.cy + int(b.h / 2))):
						game.fx.smoke(b.position + Vector2(float(b.w) * 7.0, -float(b.h) * 6.0), 1.6, 9.0, Color(0.14, 0.14, 0.15, 0.5))
						if b.hp < b.max_hp * 0.30:
							game.fx.smoke(b.position + Vector2(float(b.w) * 4.0, -float(b.h) * 3.0), 0.9, 6.0, Color(1.0, 0.52, 0.14, 0.6))
			if game.terrain != null and not game.terrain.fire_t.is_empty():
				var fn: int = 0
				for fi in game.terrain.fire_t.keys():
					if fn >= 14:
						break
					var fx2: int = int(fi) % int(Data.MAPW)
					var fy2: int = int(fi) / int(Data.MAPW)
					if not game.fog.explored_at(0, Vector2i(fx2, fy2)):
						continue
					fn += 1
					var fpos: Vector2 = Vector2((float(fx2) + 0.5) * 32.0, (float(fy2) + 0.5) * 32.0)
					var sj: float = float((fx2 * 29 + fy2 * 13) % 9) - 4.0
					game.fx.smoke(fpos + Vector2(2.0 + sj, -2.0 - sj * 0.4), 1.25 + absf(sj) * 0.08, 4.5, Color(1.0, 0.55, 0.16, 0.34))
					game.fx.smoke(fpos + Vector2(-3.0 - sj * 0.6, -6.0), 1.6 + absf(sj) * 0.1, 6.0, Color(0.16, 0.15, 0.15, 0.32))


func apply_gfx(q: int) -> void:
	sun.shadow_enabled = SHADOWS and q > 0
	if _trees != null:
		_trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _update_camera() -> void:
	var focus: Vector3 = Vector3(game.cam_target.x / TS, ground_y(game.cam_target), game.cam_target.y / TS)
	var z: float = clampf(game.cam_zoom, 0.45, 1.9)
	var dist: float = BASE_DIST / z
	var p: float = deg_to_rad(game.cam_pitch)
	var yaw: float = game.cam_yaw
	cam.position = focus + Vector3(sin(yaw) * cos(p), sin(p), cos(yaw) * cos(p)) * dist
	cam.look_at(focus, Vector3.UP)


func screen_to_world(sp: Vector2) -> Vector2:
	var o: Vector3 = cam.project_ray_origin(sp)
	var d: Vector3 = cam.project_ray_normal(sp)
	if absf(d.y) < 0.0001:
		return game.cam_target
	var y_plane: float = 0.07
	var p: Vector3 = o
	for it in 3:
		var t: float = (y_plane - o.y) / d.y
		p = o + d * t
		var cx: int = clampi(int(p.x), 0, Data.MAPW - 1)
		var cz: int = clampi(int(p.z), 0, Data.MAPH - 1)
		y_plane = 0.07 + float(game.world.elev[cz * Data.MAPW + cx]) * HU
	return Vector2(p.x, p.z) * TS


func world_to_screen(wpos: Vector2, lift: float = 0.0) -> Vector2:
	var p: Vector3 = Vector3(wpos.x / TS, ground_y(wpos) + lift, wpos.y / TS)
	return cam.unproject_position(p)


func project_y(wpos: Vector2, y: float) -> Vector2:
	return cam.unproject_position(Vector3(wpos.x / TS, y, wpos.y / TS))


func screen_scale(wpos: Vector2) -> float:
	var a: Vector2 = world_to_screen(wpos, 0.0)
	var b: Vector2 = world_to_screen(wpos + Vector2(TS, 0.0), 0.0)
	return a.distance_to(b) / TS


# ============================================================ buildings

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, r: float, ln: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = ln
	cm.radial_segments = 8
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _ruin_building(b, ent: Dictionary) -> void:
	var root: Node3D = ent["root"]
	for ch in root.get_children():
		if ch is MeshInstance3D:
			ch.visible = false
		elif ch is Node3D:
			for c2 in ch.get_children():
				if c2 is MeshInstance3D:
					c2.visible = false
	var rb: StandardMaterial3D = _mat("brick_ruin", Color(0.34, 0.30, 0.27))
	var rd: StandardMaterial3D = _mat("brick_ruin2", Color(0.22, 0.19, 0.17))
	var w3: float = float(b.w) * 0.44
	var d3: float = float(b.h) * 0.44
	_box(root, Vector3(w3 * 1.9, 0.2, d3 * 1.9), Vector3(0, 0.1, 0), rd)
	_box(root, Vector3(w3 * 1.1, 0.3, d3 * 0.8), Vector3(w3 * 0.25, 0.27, -d3 * 0.2), rb, Vector3(0.3, 0.2, 0.0))
	_box(root, Vector3(w3 * 0.7, 0.24, d3 * 0.9), Vector3(-w3 * 0.4, 0.22, d3 * 0.15), rb, Vector3(-0.25, -0.4, 0.0))
	_box(root, Vector3(w3 * 0.42, 0.55, d3 * 0.3), Vector3(-w3 * 0.6, 0.27, -d3 * 0.5), rb)


func _sync_buildings() -> void:
	for k in bld_nodes.keys():
		if not is_instance_valid(k) or not game.world.buildings.has(k):
			var gone = bld_nodes[k]
			bld_nodes.erase(k)
			if is_instance_valid(gone):
				gone["root"].queue_free()
			continue
		if not k.alive:
			var dent = bld_nodes[k]
			if is_instance_valid(dent) and not bool(dent.get("ruined", false)):
				dent["ruined"] = true
				_ruin_building(k, dent)
	var w = game.world
	for b in w.buildings:
		if not b.alive or not is_instance_valid(b):
			continue
		var cc: Vector2i = Vector2i(b.cx + int(b.w / 2), b.cy + int(b.h / 2))
		var vis: bool = b.team == 0 or game.fog.explored_at(0, cc)
		var nd = bld_nodes.get(b, null)
		if nd == null:
			if not vis:
				continue
			nd = _make_building(b)
			bld_nodes[b] = nd
		var root: Node3D = nd["root"]
		if int(nd["team"]) != b.team:
			nd["team"] = b.team
			var band: MeshInstance3D = nd.get("band", null)
			if band != null:
				band.material_override = _mat_acc("acc_" + str(b.team), b.team)
		root.visible = vis


func _make_building(b) -> Dictionary:
	var root := Node3D.new()
	var gy: float = ground_y(b.position)
	root.position = Vector3(b.position.x / TS, gy, b.position.y / TS)
	add_child(root)
	var w3: float = float(b.w) * 0.84
	var d3: float = float(b.h) * 0.84
	var wall := _mat("bwall", Color(0.60, 0.57, 0.52))
	var roof := _mat("broof", Color(0.36, 0.22, 0.18))
	var conc := _mat("bconc", Color(0.46, 0.47, 0.46))
	var dark := _mat("bdark", Color(0.16, 0.17, 0.17))
	var steel := _mat("bsteel", Color(0.33, 0.36, 0.37))
	var accent: StandardMaterial3D = _mat_acc("acc_" + str(b.team), b.team)
	var top_y: float = 0.5
	var band_y: float = 0.5
	match b.kind:
		"house":
			var hgt: float = 0.46 + 0.10 * float((b.cx * 3 + b.cy * 5) % 3)
			var wmat: Material = wall if (b.cx + b.cy) % 3 != 0 else _mat("bwall2", Color(0.50, 0.46, 0.40))
			_box(root, Vector3(w3, hgt, d3), Vector3(0, hgt * 0.5, 0), wmat)
			var pm := PrismMesh.new()
			pm.size = Vector3(w3 * 1.04, 0.40, d3 * 1.04)
			var rmi := MeshInstance3D.new()
			rmi.mesh = pm
			var rooft: Array = [roof, _mat("broof_slate", Color(0.24, 0.26, 0.29)), _mat("broof_terra", Color(0.45, 0.24, 0.16))]
			rmi.material_override = rooft[(b.cx * 7 + b.cy * 3) % 3]
			rmi.position = Vector3(0, hgt + 0.20, 0)
			root.add_child(rmi)
			var win := _mat("bwin", Color(0.16, 0.2, 0.24))
			_box(root, Vector3(0.18, 0.24, 0.04), Vector3(0.14, 0.12, d3 * 0.5 + 0.012), dark)
			_box(root, Vector3(0.15, 0.13, 0.04), Vector3(-w3 * 0.26, 0.26, d3 * 0.5 + 0.012), win)
			_box(root, Vector3(0.15, 0.13, 0.04), Vector3(-w3 * 0.02, 0.26, d3 * 0.5 + 0.012), win)
			if (b.cx + b.cy) % 3 == 0:
				_box(root, Vector3(0.13, 0.44, 0.13), Vector3(w3 * 0.24, hgt + 0.34, -d3 * 0.22), roof)
			top_y = hgt + 0.42
			band_y = hgt - 0.09
		"hq":
			_box(root, Vector3(w3, 0.9, d3), Vector3(0, 0.45, 0), conc)
			_box(root, Vector3(w3 * 0.72, 0.11, 0.05), Vector3(0, 0.62, d3 * 0.5 + 0.03), dark)
			_box(root, Vector3(w3 * 0.72, 0.11, 0.05), Vector3(0, 0.62, -d3 * 0.5 - 0.03), dark)
			_box(root, Vector3(w3 * 0.42, 0.45, d3 * 0.42), Vector3(0, 1.12, 0), wall)
			_cyl(root, 0.035, 1.5, Vector3(w3 * 0.32, 1.6, -d3 * 0.32), steel)
			_cyl(root, 0.42, 0.08, Vector3(w3 * 0.32, 2.36, -d3 * 0.32), _mat("bradar", Color(0.42, 0.46, 0.48)), Vector3(0.4, 0, 0))
			_cyl(root, 0.028, 2.7, Vector3(-w3 * 0.34, 1.35, d3 * 0.3), steel)
			_box(root, Vector3(0.52, 0.3, 0.03), Vector3(-w3 * 0.34 + 0.27, 2.55, d3 * 0.3), accent)
			_cyl(root, 0.09, 0.06, Vector3(w3 * 0.2, 0.93, d3 * 0.2), steel)
			top_y = 0.92
			band_y = 0.81
		"depot":
			_box(root, Vector3(w3, 0.55, d3), Vector3(0, 0.28, 0), steel)
			_box(root, Vector3(w3 * 0.55, 0.4, d3 * 0.5), Vector3(w3 * 0.1, 0.2, d3 * 0.22), dark)
			_box(root, Vector3(0.4, 0.3, 0.4), Vector3(-w3 * 0.3, 0.15, d3 * 0.34), _mat("bcrate", Color(0.46, 0.38, 0.25)))
			_box(root, Vector3(0.34, 0.26, 0.34), Vector3(-w3 * 0.1, 0.67, d3 * 0.34), _mat("bcrate2", Color(0.52, 0.44, 0.3)))
			_box(root, Vector3(0.3, 0.22, 0.3), Vector3(-w3 * 0.34, 0.66, d3 * 0.12), _mat("bcrate", Color(0.46, 0.38, 0.25)))
			top_y = 0.56
			band_y = 0.48
		"oil":
			_box(root, Vector3(w3, 0.25, d3), Vector3(0, 0.13, 0), conc)
			_cyl(root, 0.16, 1.9, Vector3(0, 1.15, 0), steel)
			_cyl(root, 0.34, 0.12, Vector3(0, 2.14, 0), dark)
			_box(root, Vector3(0.5, 0.34, 0.36), Vector3(w3 * 0.28, 0.42, d3 * 0.24), dark)
			_cyl(root, 0.4, 0.8, Vector3(-w3 * 0.3, 0.42, d3 * 0.26), _mat("boil", Color(0.40, 0.42, 0.41)))
			_cyl(root, 0.42, 0.06, Vector3(-w3 * 0.3, 0.85, d3 * 0.26), steel)
			top_y = 0.27
			band_y = 0.15
		"factory":
			_box(root, Vector3(w3, 0.85, d3), Vector3(0, 0.43, 0), conc)
			for sx in [-1.0, 0.0, 1.0]:
				var sp := PrismMesh.new()
				sp.size = Vector3(w3 * 0.31, 0.30, d3 * 0.94)
				var sm := MeshInstance3D.new()
				sm.mesh = sp
				sm.material_override = steel
				sm.position = Vector3(sx * w3 * 0.33, 0.99, 0)
				root.add_child(sm)
			_cyl(root, 0.11, 1.2, Vector3(-w3 * 0.28, 1.4, -d3 * 0.2), dark)
			_cyl(root, 0.11, 1.0, Vector3(w3 * 0.05, 1.3, -d3 * 0.2), dark)
			_box(root, Vector3(0.55, 0.5, 0.05), Vector3(0.0, 0.25, d3 * 0.5 + 0.02), dark)
			top_y = 0.87
			band_y = 0.76
		"station":
			_box(root, Vector3(w3, 0.5, d3), Vector3(0, 0.25, 0), wall)
			_box(root, Vector3(w3 * 1.02, 0.07, d3 * 0.62), Vector3(0, 0.56, 0), steel)
			_box(root, Vector3(w3 * 1.06, 0.08, 0.42), Vector3(0, 0.04, d3 * 0.5 + 0.24), _mat("bplat", Color(0.5, 0.48, 0.44)))
			_cyl(root, 0.03, 0.95, Vector3(w3 * 0.42, 0.55, d3 * 0.42), steel)
			_box(root, Vector3(0.2, 0.12, 0.05), Vector3(w3 * 0.42, 0.98, d3 * 0.42), accent)
			top_y = 0.6
			band_y = 0.43
		"bunker":
			_box(root, Vector3(w3, 0.3, d3), Vector3(0, 0.15, 0), conc)
			_box(root, Vector3(w3 * 0.6, 0.16, d3 * 0.5), Vector3(0, 0.36, 0), conc)
			_box(root, Vector3(w3 * 0.42, 0.055, 0.05), Vector3(0, 0.2, d3 * 0.5 + 0.03), dark)
			_box(root, Vector3(w3 * 0.42, 0.055, 0.05), Vector3(0, 0.2, -d3 * 0.5 - 0.03), dark)
			var bag := _mat("bsand", Color(0.60, 0.53, 0.38))
			_box(root, Vector3(0.34, 0.12, 0.2), Vector3(-w3 * 0.36, 0.08, d3 * 0.44), bag)
			_box(root, Vector3(0.30, 0.11, 0.18), Vector3(w3 * 0.34, 0.08, d3 * 0.46), bag)
			_box(root, Vector3(0.32, 0.11, 0.18), Vector3(w3 * 0.36, 0.07, -d3 * 0.44), bag)
			top_y = 0.3
			band_y = 0.23
		"refinery":
			_box(root, Vector3(w3, 0.42, d3), Vector3(0, 0.21, 0), conc)
			for k in 3:
				_cyl(root, 0.30, 0.62, Vector3(-w3 * 0.30 + 0.62 * float(k), 0.58, -d3 * 0.12), steel)
				_cyl(root, 0.32, 0.05, Vector3(-w3 * 0.30 + 0.62 * float(k), 0.91, -d3 * 0.12), dark)
			_cyl(root, 0.12, 1.25, Vector3(w3 * 0.36, 0.72, -d3 * 0.34), _mat("bstack", Color(0.34, 0.32, 0.30)))
			_box(root, Vector3(w3 * 0.34, 0.36, d3 * 0.34), Vector3(w3 * 0.28, 0.52, d3 * 0.26), wall)
			top_y = 0.9
			band_y = 0.44
		"airfield":
			_box(root, Vector3(w3, 0.10, d3), Vector3(0, 0.05, 0), _mat("brunway", Color(0.28, 0.29, 0.30)))
			_box(root, Vector3(w3 * 0.9, 0.02, 0.12), Vector3(0, 0.115, 0), dark)
			for k in 4:
				_box(root, Vector3(0.34, 0.02, 0.05), Vector3(-w3 * 0.3 + 0.66 * float(k), 0.116, d3 * 0.36), _mat("bmark", Color(0.82, 0.80, 0.70)))
			_box(root, Vector3(w3 * 0.22, 0.9, d3 * 0.30), Vector3(w3 * 0.30, 0.55, -d3 * 0.30), conc)
			_box(root, Vector3(w3 * 0.20, 0.2, 0.05), Vector3(w3 * 0.30, 0.82, -d3 * 0.30 + d3 * 0.16), _mat("bwin2", Color(0.18, 0.24, 0.28)))
			_cyl(root, 0.025, 0.7, Vector3(w3 * 0.30, 1.3, -d3 * 0.30), steel)
			top_y = 1.0
			band_y = 0.86
		"power_plant":
			_box(root, Vector3(w3 * 0.86, 0.62, d3 * 0.86), Vector3(0, 0.31, 0), _mat("bpow", Color(0.36, 0.38, 0.40)))
			_cyl(root, w3 * 0.20, 0.26, Vector3(-w3 * 0.22, 0.76, d3 * 0.20), _mat("bpow2", Color(0.28, 0.30, 0.32)))
			_cyl(root, w3 * 0.11, 1.15, Vector3(w3 * 0.26, 1.0, -d3 * 0.24), _mat("bstack", Color(0.32, 0.30, 0.28)))
			top_y = 1.0
			band_y = 0.60
		"substation":
			_box(root, Vector3(w3 * 0.9, 0.36, d3 * 0.9), Vector3(0, 0.18, 0), _mat("bsub", Color(0.30, 0.32, 0.34)))
			for sx in [-0.28, 0.0, 0.28]:
				_cyl(root, 0.06, 0.6, Vector3(w3 * float(sx), 0.65, d3 * 0.18), _mat("bsub2", Color(0.22, 0.24, 0.26)))
				_box(root, Vector3(0.30, 0.28, 0.24), Vector3(w3 * float(sx), 0.45, -d3 * 0.16), _mat("bsub3", Color(0.24, 0.26, 0.28)))
			top_y = 0.9
			band_y = 0.38
		"comms_tower":
			_box(root, Vector3(w3 * 0.6, 0.4, d3 * 0.6), Vector3(0, 0.2, 0), conc)
			_cyl(root, 0.07, 2.3, Vector3(0, 1.55, 0), steel)
			_box(root, Vector3(0.46, 0.10, 0.08), Vector3(0, 2.35, 0), dark)
			_box(root, Vector3(0.34, 0.10, 0.08), Vector3(0, 2.05, 0), dark)
			_cyl(root, 0.05, 0.4, Vector3(0.10, 1.75, 0.0), steel, Vector3(0, 0, 0.9))
			_cyl(root, 0.28, 0.05, Vector3(0.28, 1.95, 0), accent, Vector3(0.9, 0, 0))
			top_y = 0.5
			band_y = 0.42
		"water_works":
			_box(root, Vector3(w3 * 0.9, 0.34, d3 * 0.9), Vector3(0, 0.17, 0), _mat("bwater", Color(0.30, 0.36, 0.40)))
			_cyl(root, w3 * 0.20, 0.60, Vector3(-w3 * 0.20, 0.62, 0), _mat("btank", Color(0.52, 0.58, 0.62)))
			_cyl(root, w3 * 0.20, 0.60, Vector3(w3 * 0.25, 0.62, d3 * 0.05), _mat("btank", Color(0.52, 0.58, 0.62)))
			_box(root, Vector3(w3 * 0.26, 0.34, d3 * 0.5), Vector3(0, 0.34, -d3 * 0.28), conc)
			top_y = 0.9
			band_y = 0.36
		"pow_camp":
			_box(root, Vector3(w3 * 0.96, 0.05, d3 * 0.96), Vector3(0, 0.03, 0), _mat("bcampg", Color(0.30, 0.28, 0.24)))
			for k in 5:
				_box(root, Vector3(0.07, 0.62, 0.07), Vector3(-w3 * 0.46 + float(k) * w3 * 0.23, 0.34, -d3 * 0.46), _mat("bfence", Color(0.34, 0.33, 0.31)))
				_box(root, Vector3(0.07, 0.62, 0.07), Vector3(-w3 * 0.46 + float(k) * w3 * 0.23, 0.34, d3 * 0.46), _mat("bfence", Color(0.34, 0.33, 0.31)))
			_box(root, Vector3(w3 * 0.28, 0.30, d3 * 0.34), Vector3(-w3 * 0.22, 0.20, 0), _mat("bhut", Color(0.42, 0.40, 0.34)))
			_box(root, Vector3(w3 * 0.28, 0.30, d3 * 0.34), Vector3(w3 * 0.16, 0.20, d3 * 0.10), _mat("bhut", Color(0.42, 0.40, 0.34)))
			_cyl(root, 0.05, 1.5, Vector3(w3 * 0.38, 0.95, -d3 * 0.36), steel)
			_box(root, Vector3(0.36, 0.16, 0.36), Vector3(w3 * 0.38, 1.72, -d3 * 0.36), _mat("bwatch", Color(0.30, 0.28, 0.24)))
			top_y = 0.6
			band_y = 0.10
		"aidpost":
			_box(root, Vector3(w3 * 0.92, 0.55, d3 * 0.92), Vector3(0, 0.28, 0), _mat("bmed", Color(0.82, 0.84, 0.82)))
			_box(root, Vector3(w3 * 0.92, 0.10, d3 * 0.92), Vector3(0, 0.58, 0), _mat("bmedroof", Color(0.70, 0.72, 0.70)))
			_box(root, Vector3(0.20, 0.05, 0.62), Vector3(0, 0.66, 0), _mat("bred", Color(0.80, 0.16, 0.14)))
			_box(root, Vector3(0.62, 0.05, 0.20), Vector3(0, 0.66, 0), _mat("bred", Color(0.80, 0.16, 0.14)))
			top_y = 0.72
			band_y = 0.50
		"training":
			_box(root, Vector3(w3, 0.07, d3), Vector3(0, 0.04, 0), _mat("bdrill", Color(0.36, 0.31, 0.23)))
			_box(root, Vector3(w3 * 0.34, 0.42, d3 * 0.30), Vector3(-w3 * 0.28, 0.24, -d3 * 0.28), conc)
			_box(root, Vector3(w3 * 0.22, 0.16, d3 * 0.22), Vector3(w3 * 0.26, 0.11, d3 * 0.24), _mat("bcrate", Color(0.45, 0.38, 0.26)))
			for tb in 3:
				_box(root, Vector3(0.5, 0.05, 0.12), Vector3(w3 * 0.05, 0.12 + float(tb) * 0.12, d3 * 0.08), _mat("bwood", Color(0.5, 0.4, 0.28)))
			top_y = 0.5
			band_y = 0.44
		_:
			_box(root, Vector3(w3, 0.5, d3), Vector3(0, 0.25, 0), conc)
			top_y = 0.5
			band_y = 0.42
	var band := _box(root, Vector3(w3 + 0.07, 0.055, d3 + 0.07), Vector3(0, band_y, 0), accent)
	return {"root": root, "band": band, "team": b.team}


# ============================================================ units

func _sync_units() -> void:
	for k in unit_nodes.keys():
		if not is_instance_valid(k) or not k.alive or not game.units.has(k):
			var d0: Dictionary = unit_nodes[k]
			unit_nodes.erase(k)
			var nd0 = d0.get("root", null)
			if is_instance_valid(nd0):
				nd0.queue_free()
	for u in game.units:
		if not u.alive or u.role == "inf":
			continue
		if u.garrison != null or u.in_transport != null:
			if unit_nodes.has(u):
				var e0 = unit_nodes[u]
				e0["root"].visible = false
			continue
		var ent = unit_nodes.get(u, null)
		if ent == null:
			ent = _make_unit(u)
			unit_nodes[u] = ent
		var root: Node3D = ent["root"]
		var vis: bool = (u.team == 0) or game.unit_visible_to(u, 0)
		root.visible = vis
		if not vis:
			continue
		var alt: float = 0.0
		if u.role == "air":
			if u.kind == "recon":
				alt = 2.6
			elif u.kind in ["heli_atk", "heli_transport"]:
				alt = 2.3
			elif u.kind == "jet_strike":
				alt = 4.2
			else:
				alt = 1.9
		root.position = Vector3(u.position.x / TS, ground_y(u.position) + alt, u.position.y / TS)
		var hull: Node3D = ent.get("hull", null)
		if hull != null and not u.has_turret:
			hull.rotation.y = -u.heading
		elif hull != null:
			hull.rotation.y = -u.heading
		var tur: Node3D = ent.get("turret", null)
		if tur != null:
			tur.rotation.y = -u.turret_a
		var rot: Array = ent.get("rotors", [])
		for i in rot.size():
			var rm: Node3D = rot[i]
			rm.rotation.y = float(Time.get_ticks_msec()) * 0.03 * (1.0 if i % 2 == 0 else -1.0)


func _wheels(parent: Node3D, n: int, half_len: float, zoff: float, r: float, wdt: float, mat: Material) -> void:
	for k in n:
		var x: float = lerpf(-half_len, half_len, float(k) / float(maxi(n - 1, 1)))
		for sgn in [-1.0, 1.0]:
			_cyl(parent, r, wdt, Vector3(x, r + 0.02, zoff * sgn), mat, Vector3(PI * 0.5, 0, 0))


func _make_unit(u) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var tmat: StandardMaterial3D = _mat_team("veh_" + str(u.team), u.team)
	var acc: StandardMaterial3D = _mat_acc("acc_" + str(u.team), u.team)
	var dark := _mat("vdark", Color(0.13, 0.14, 0.13))
	var steel := _mat("vsteel", Color(0.28, 0.30, 0.29))
	var cargo := _mat("vcargo", Color(0.48, 0.43, 0.32))
	var ent: Dictionary = {"root": root, "hull": null, "turret": null, "rotors": []}
	var hull := Node3D.new()
	root.add_child(hull)
	ent["hull"] = hull
	var turret := Node3D.new()
	root.add_child(turret)
	match u.kind:
		"tank":
			_box(hull, Vector3(1.45, 0.30, 0.86), Vector3(0, 0.30, 0), tmat)
			_box(hull, Vector3(0.95, 0.16, 0.66), Vector3(-0.05, 0.53, 0), tmat)
			_box(hull, Vector3(1.34, 0.22, 0.17), Vector3(0, 0.13, 0.44), dark)
			_box(hull, Vector3(1.34, 0.22, 0.17), Vector3(0, 0.13, -0.44), dark)
			_box(hull, Vector3(0.16, 0.12, 0.5), Vector3(-0.58, 0.44, 0), dark)
			_box(turret, Vector3(0.52, 0.24, 0.52), Vector3(-0.06, 0.70, 0), tmat)
			_box(turret, Vector3(0.16, 0.08, 0.2), Vector3(0.02, 0.85, 0), acc)
			_cyl(turret, 0.055, 1.15, Vector3(0.72, 0.70, 0), dark, Vector3(0, 0, PI * 0.5))
			_wheels(hull, 5, 0.48, 0.335, 0.135, 0.13, dark)
			_cyl(turret, 0.14, 0.05, Vector3(-0.14, 0.85, 0.1), steel)
			_box(hull, Vector3(0.36, 0.1, 0.24), Vector3(-0.42, 0.67, 0.0), cargo)
			_cyl(turret, 0.088, 0.24, Vector3(1.33, 0.70, 0), dark, Vector3(0, 0, PI * 0.5))
			_cyl(turret, 0.012, 0.8, Vector3(-0.16, 1.24, 0.16), steel)
			_box(turret, Vector3(0.16, 0.15, 0.42), Vector3(-0.37, 0.74, 0), cargo)
			ent["turret"] = turret
		"ifv":
			_box(hull, Vector3(1.28, 0.40, 0.76), Vector3(0, 0.38, 0), tmat)
			_box(hull, Vector3(1.2, 0.2, 0.15), Vector3(0, 0.14, 0.39), dark)
			_box(hull, Vector3(1.2, 0.2, 0.15), Vector3(0, 0.14, -0.39), dark)
			_box(turret, Vector3(0.34, 0.18, 0.36), Vector3(0.0, 0.66, 0), tmat)
			_box(turret, Vector3(0.1, 0.07, 0.16), Vector3(0.0, 0.78, 0), acc)
			_cyl(turret, 0.035, 0.66, Vector3(0.42, 0.66, 0), dark, Vector3(0, 0, PI * 0.5))
			_wheels(hull, 4, 0.42, 0.315, 0.14, 0.13, dark)
			_cyl(turret, 0.11, 0.05, Vector3(-0.08, 0.78, 0.0), steel)
			_box(hull, Vector3(0.3, 0.1, 0.2), Vector3(0.32, 0.62, 0.0), cargo)
			_cyl(turret, 0.01, 0.6, Vector3(-0.16, 1.08, -0.12), steel)
			ent["turret"] = turret
		"truck":
			_box(hull, Vector3(1.32, 0.18, 0.70), Vector3(0, 0.2, 0), dark)
			_box(hull, Vector3(0.42, 0.44, 0.74), Vector3(0.42, 0.48, 0), tmat)
			_box(hull, Vector3(0.9, 0.52, 0.8), Vector3(-0.16, 0.56, 0), cargo)
			_box(hull, Vector3(0.1, 0.06, 0.3), Vector3(0.64, 0.52, 0), acc)
			_wheels(hull, 3, 0.44, 0.32, 0.14, 0.12, dark)
			_box(hull, Vector3(0.3, 0.16, 0.62), Vector3(0.42, 0.62, 0), _mat("vglass", Color(0.10, 0.14, 0.17)), Vector3(0, 0, 0.25))
		"howitzer":
			_box(hull, Vector3(0.95, 0.22, 0.8), Vector3(0, 0.18, 0), dark)
			_box(hull, Vector3(0.5, 0.28, 0.5), Vector3(-0.05, 0.40, 0), tmat)
			_box(hull, Vector3(0.07, 0.44, 0.72), Vector3(0.18, 0.46, 0), tmat)
			_box(hull, Vector3(0.1, 0.06, 0.24), Vector3(-0.05, 0.57, 0), acc)
			_cyl(hull, 0.065, 1.45, Vector3(0.62, 0.72, 0), dark, Vector3(0, 0, PI * 0.5 - 0.40))
			_wheels(hull, 2, 0.16, 0.29, 0.16, 0.11, dark)
			_box(hull, Vector3(0.8, 0.07, 0.09), Vector3(-0.52, 0.1, 0.2), dark, Vector3(0, 0.4, 0))
			_box(hull, Vector3(0.8, 0.07, 0.09), Vector3(-0.52, 0.1, -0.2), dark, Vector3(0, -0.4, 0))
			_cyl(hull, 0.09, 0.06, Vector3(0.2, 0.5, 0), steel)
		"mlrs":
			_box(hull, Vector3(1.32, 0.18, 0.70), Vector3(0, 0.2, 0), dark)
			_box(hull, Vector3(0.42, 0.44, 0.74), Vector3(0.42, 0.48, 0), tmat)
			_box(hull, Vector3(0.95, 0.42, 0.8), Vector3(-0.18, 0.62, 0), tmat, Vector3(0, 0, 0.28))
			_box(hull, Vector3(0.1, 0.2, 0.66), Vector3(0.1, 0.82, 0), dark, Vector3(0, 0, 0.28))
			_box(hull, Vector3(0.1, 0.06, 0.24), Vector3(0.62, 0.52, 0), acc)
			_wheels(hull, 3, 0.44, 0.32, 0.14, 0.12, dark)
		"aa":
			_box(hull, Vector3(1.32, 0.18, 0.70), Vector3(0, 0.2, 0), dark)
			_box(hull, Vector3(0.42, 0.44, 0.74), Vector3(0.42, 0.48, 0), tmat)
			_box(turret, Vector3(0.46, 0.26, 0.5), Vector3(-0.1, 0.58, 0), tmat)
			_box(turret, Vector3(0.1, 0.06, 0.2), Vector3(-0.1, 0.74, 0), acc)
			_cyl(turret, 0.03, 0.5, Vector3(0.32, 0.62, 0.12), dark, Vector3(0, 0, PI * 0.5 - 0.5))
			_cyl(turret, 0.03, 0.5, Vector3(0.32, 0.62, 0.12), dark, Vector3(0, 0, PI * 0.5 - 0.5))
			_cyl(turret, 0.03, 0.5, Vector3(0.32, 0.62, -0.12), dark, Vector3(0, 0, PI * 0.5 - 0.5))
			_wheels(hull, 3, 0.44, 0.32, 0.14, 0.12, dark)
			ent["turret"] = turret
		"mortar":
			_box(hull, Vector3(0.55, 0.1, 0.5), Vector3(0, 0.12, 0), tmat)
			_box(hull, Vector3(0.36, 0.08, 0.34), Vector3(-0.08, 0.2, 0), dark)
			_cyl(turret, 0.075, 1.05, Vector3(0.32, 0.62, 0), steel, Vector3(0, 0, PI * 0.5 - 0.85))
			_cyl(turret, 0.09, 0.16, Vector3(0.42, 0.88, 0), dark, Vector3(0, 0, PI * 0.5 - 0.85))
			_box(turret, Vector3(0.06, 0.34, 0.06), Vector3(0.08, 0.42, 0.14), dark, Vector3(0.4, 0, 0))
			_box(turret, Vector3(0.06, 0.34, 0.06), Vector3(0.08, 0.42, -0.14), dark, Vector3(-0.4, 0, 0))
		"jammer":
			_box(hull, Vector3(1.30, 0.34, 0.76), Vector3(0, 0.30, 0), tmat)
			_box(hull, Vector3(0.56, 0.20, 0.60), Vector3(-0.20, 0.55, 0), dark)
			_cyl(hull, 0.035, 1.15, Vector3(-0.18, 1.15, 0), steel)
			_box(hull, Vector3(0.20, 0.10, 0.20), Vector3(-0.18, 1.72, 0), acc)
			_cyl(hull, 0.16, 0.05, Vector3(-0.18, 1.38, 0.18), steel, Vector3(0.45, 0, 0))
			_wheels(hull, 3, 0.38, 0.26, 0.14, 0.12, dark)
		"heli_atk":
			_box(hull, Vector3(1.45, 0.55, 0.55), Vector3(0, 0.45, 0), tmat)
			_box(hull, Vector3(0.42, 0.30, 0.48), Vector3(0.62, 0.52, 0), dark)
			_box(hull, Vector3(1.0, 0.12, 0.12), Vector3(-1.05, 0.50, 0), tmat)
			_box(hull, Vector3(0.12, 0.40, 0.06), Vector3(-1.48, 0.68, 0), acc)
			_box(hull, Vector3(0.7, 0.14, 0.18), Vector3(0.15, 0.22, 0.42), dark)
			_box(hull, Vector3(0.7, 0.14, 0.18), Vector3(0.15, 0.22, -0.42), dark)
			_box(hull, Vector3(1.1, 0.05, 0.07), Vector3(0, 0.05, 0.34), steel)
			_box(hull, Vector3(1.1, 0.05, 0.07), Vector3(0, 0.05, -0.34), steel)
			var rb := Node3D.new()
			rb.position = Vector3(0.0, 0.98, 0)
			hull.add_child(rb)
			_box(rb, Vector3(2.35, 0.035, 0.13), Vector3.ZERO, dark)
			_box(rb, Vector3(0.13, 0.035, 2.35), Vector3.ZERO, dark)
			ent["rotors"].append(rb)
			var tb := Node3D.new()
			tb.position = Vector3(-1.48, 0.72, 0.12)
			hull.add_child(tb)
			_box(tb, Vector3(0.03, 0.62, 0.08), Vector3.ZERO, steel)
			_box(tb, Vector3(0.03, 0.08, 0.62), Vector3.ZERO, steel)
			ent["rotors"].append(tb)
			_box(hull, Vector3(0.10, 0.10, 0.50), Vector3(0.42, 0.52, 0.46), acc)
			_box(hull, Vector3(0.10, 0.10, 0.50), Vector3(0.42, 0.52, -0.46), acc)
		"heli_transport":
			_box(hull, Vector3(1.8, 0.75, 0.72), Vector3(0, 0.58, 0), tmat)
			_box(hull, Vector3(0.45, 0.38, 0.62), Vector3(0.82, 0.64, 0), dark)
			_box(hull, Vector3(1.1, 0.13, 0.13), Vector3(-1.20, 0.62, 0), tmat)
			_box(hull, Vector3(0.12, 0.45, 0.06), Vector3(-1.72, 0.82, 0), acc)
			_box(hull, Vector3(0.9, 0.5, 0.02), Vector3(0.15, 0.62, 0.365), steel)
			_box(hull, Vector3(0.9, 0.50, 0.02), Vector3(0.15, 0.62, -0.365), steel)
			_box(hull, Vector3(1.3, 0.05, 0.07), Vector3(0, 0.05, 0.42), steel)
			_box(hull, Vector3(1.3, 0.05, 0.07), Vector3(0, 0.05, -0.42), steel)
			var rb2 := Node3D.new()
			rb2.position = Vector3(0.0, 1.05, 0)
			hull.add_child(rb2)
			_box(rb2, Vector3(2.65, 0.04, 0.14), Vector3.ZERO, dark)
			_box(rb2, Vector3(0.14, 0.04, 2.65), Vector3.ZERO, dark)
			ent["rotors"].append(rb2)
			var tb2 := Node3D.new()
			tb2.position = Vector3(-1.72, 0.86, 0.12)
			hull.add_child(tb2)
			_box(tb2, Vector3(0.03, 0.66, 0.08), Vector3.ZERO, steel)
			_box(tb2, Vector3(0.03, 0.08, 0.66), Vector3.ZERO, steel)
			ent["rotors"].append(tb2)
		"jet_strike":
			_box(hull, Vector3(2.1, 0.32, 0.38), Vector3(0, 0.34, 0), steel)
			_box(hull, Vector3(0.55, 0.26, 0.30), Vector3(0.98, 0.38, 0), dark)
			_box(hull, Vector3(0.26, 0.16, 0.24), Vector3(1.18, 0.50, 0), acc)
			_box(hull, Vector3(0.95, 0.07, 1.5), Vector3(-0.15, 0.33, 0.86), tmat, Vector3(0, 0.42, 0))
			_box(hull, Vector3(0.95, 0.07, 1.5), Vector3(-0.15, 0.33, -0.86), tmat, Vector3(0, -0.42, 0))
			_box(hull, Vector3(0.5, 0.07, 0.75), Vector3(-0.85, 0.55, 0.38), tmat, Vector3(0, 0.45, 0.35))
			_box(hull, Vector3(0.5, 0.07, 0.75), Vector3(-0.85, 0.55, -0.38), tmat, Vector3(0, -0.45, 0.35))
			_box(hull, Vector3(0.65, 0.10, 0.22), Vector3(-0.95, 0.34, 0), acc)
			_box(hull, Vector3(0.60, 0.16, 0.26), Vector3(0.30, 0.52, 0), dark)
		"recon":
			_box(hull, Vector3(0.5, 0.1, 0.5), Vector3(0, 0.0, 0), steel)
			_box(hull, Vector3(0.2, 0.08, 0.2), Vector3(0, 0.07, 0), acc)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var rot := _cyl(hull, 0.26, 0.03, Vector3(0.3 * sx, 0.05, 0.3 * sz), dark)
					ent["rotors"].append(rot)
		"fpv":
			_box(hull, Vector3(0.26, 0.07, 0.26), Vector3(0, 0.0, 0), dark)
			_box(hull, Vector3(0.1, 0.06, 0.1), Vector3(0, 0.05, 0), acc)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var rot2 := _cyl(hull, 0.13, 0.02, Vector3(0.17 * sx, 0.03, 0.17 * sz), steel)
					ent["rotors"].append(rot2)
		_:
			_box(hull, Vector3(1.0, 0.4, 0.7), Vector3(0, 0.3, 0), tmat)
	return ent


# ============================================================ soldiers

func _soldier_mat(team: int, wclass: String) -> StandardMaterial3D:
	var key: String = "sol:%d:%s" % [team, wclass]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = Art.soldier_tex_ext(team, wclass)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


func _soldier_bucket(team: int, wclass: String) -> Dictionary:
	var key: String = "%d:%s" % [team, wclass]
	if _soldier_buckets.has(key):
		return _soldier_buckets[key]
	var qm := QuadMesh.new()
	qm.size = Vector2(0.52, 0.52)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = qm
	mm.instance_count = 256
	var zero := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
	for i in 256:
		mm.set_instance_transform(i, zero)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _soldier_mat(team, wclass)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mmi)
	var b: Dictionary = {"mm": mm, "mmi": mmi, "used": 0}
	_soldier_buckets[key] = b
	return b


func _sync_soldiers() -> void:
	var t_ms: int = Time.get_ticks_msec()
	for b in _soldier_buckets.values():
		b["used"] = 0
	for s in game.soldiers:
		if not s.alive:
			continue
		var pos: Vector3
		var scx: float = 1.0
		var sq = s.squad
		if sq != null and sq.in_transport != null:
			continue
		if sq != null and sq.garrison != null:
			var gb = sq.garrison
			var gc := Vector2i(gb.cx + int(gb.w / 2), gb.cy + int(gb.h / 2))
			if not (s.team == 0 or game.fog.explored_at(0, gc)):
				continue
			var lim: Vector2 = Vector2(float(gb.w) * TS * 0.36, float(gb.h) * TS * 0.36)
			var off: Vector2 = Vector2(s.slot.x * float(gb.w) * 2.4, s.slot.y * float(gb.h) * 2.4).clamp(-lim, lim)
			pos = Vector3((gb.position.x + off.x) / TS, ground_y(gb.position) + 0.78, (gb.position.y + off.y) / TS)
		else:
			if not (s.team == 0 or game.soldier_visible_to(s, 0)):
				continue
			pos = Vector3(s.position.x / TS, ground_y(s.position) + 0.27 + 0.015 * sin(t_ms * 0.012 + float(s.idx)), s.position.y / TS)
			scx = -1.0 if cos(s.heading) < 0.0 else 1.0
		var buck: Dictionary = _soldier_bucket(s.team, s.wclass)
		var used: int = int(buck["used"])
		if used >= 255:
			continue
		var mm: MultiMesh = buck["mm"]
		mm.set_instance_transform(used, Transform3D(Basis.IDENTITY.scaled(Vector3(scx, 1.0, 1.0)), pos))
		buck["used"] = used + 1
	for key in _soldier_buckets.keys():
		var b2: Dictionary = _soldier_buckets[key]
		var n: int = int(b2["used"])
		var prev: int = int(_soldier_prev.get(key, 0))
		if n < prev:
			var mm2: MultiMesh = b2["mm"]
			var zero2 := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
			for i in range(n, prev):
				mm2.set_instance_transform(i, zero2)
		_soldier_prev[key] = n



func _sync_zones() -> void:
	if game == null or game.world == null:
		return
	var w = game.world
	for zi in w.zones.size():
		var z: Dictionary = w.zones[zi]
		var key: int = int(z["id"])
		var node: MeshInstance3D = _zone_nodes.get(key)
		if node == null:
			node = MeshInstance3D.new()
			var pole := CylinderMesh.new()
			pole.top_radius = 0.12
			pole.bottom_radius = 0.18
			pole.height = 8.0
			node.mesh = pole
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(0.86, 0.86, 0.8)
			node.material_override = mat
			add_child(node)
			var flag := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(2.8, 1.7)
			flag.mesh = qm
			var fmat := StandardMaterial3D.new()
			fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			fmat.albedo_color = Color(0.7, 0.72, 0.75)
			flag.material_override = fmat
			flag.position = Vector3(0.0, 3.6, 0.0)
			node.add_child(flag)
			_zone_nodes[key] = node
		var ctr: Vector2 = z["center"]
		node.position = Vector3(ctr.x / TS, ground_y(ctr) - 0.05, ctr.y / TS)
		var own: int = int(z["owner"])
		var col: Color = Color(0.7, 0.72, 0.75) if own < 0 else (Color(0.25, 0.85, 0.45) if own == 0 else Color(0.95, 0.32, 0.26))
		var fnode: MeshInstance3D = node.get_child(0)
		(fnode.material_override as StandardMaterial3D).albedo_color = col
		node.visible = game.state != "menu"
