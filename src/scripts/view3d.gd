extends Node3D
## View3d.gd — 3D render layer: heightmap terrain mesh, fog shader, buildings, vehicles, soldiers, trees.
## Simulation stays on the 2D grid (world px); this layer only renders state.

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")

const TS := 32.0
const HU := Data.ELEV_UNIT
const CHUNK := 24
const BASE_DIST := 36.0
const PITCH_DEG := -50.0
const FOV := 40.0
const SHADOWS := true

const G_TILE := ["grass", "field", "forest", "town", "road", "water", "mud"]

var game = null
var cam: Camera3D
var sun: DirectionalLight3D
var terrain_mat: ShaderMaterial
var trees_mat: ShaderMaterial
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

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.65, 0.78)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	add_child(we)

	_make_terrain_mats()
	fog_img = Image.create(Data.MAPW * 2, Data.MAPH * 2, false, Image.FORMAT_RGBA8)
	fog_img.fill(Color(0, 0, 0, 1))
	fog_tex = ImageTexture.create_from_image(fog_img)
	terrain_mat.set_shader_parameter("fog3d", fog_tex)
	trees_mat.set_shader_parameter("fog3d", fog_tex)


# ============================================================ materials

func _make_terrain_mats() -> void:
	terrain_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\n"
	sh.code += "render_mode cull_disabled, diffuse_lambert, specular_disabled;\n"
	sh.code += "uniform sampler2D atlas : filter_nearest, repeat_disable;\n"
	sh.code += "uniform sampler2D fog3d : filter_linear, repeat_disable;\n"
	sh.code += "varying vec3 wpos;\n"
	sh.code += "void vertex() {\n\twpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;\n}\n"
	sh.code += "void fragment() {\n"
	sh.code += "\tvec4 t = texture(atlas, UV);\n"
	sh.code += "\tvec3 f = texture(fog3d, wpos.xz / 192.0).rgb;\n"
	sh.code += "\tfloat vis = f.r;\n\tfloat exp = f.g;\n"
	sh.code += "\tfloat lit = smoothstep(0.35, 0.9, vis);\n"
	sh.code += "\tfloat seen = smoothstep(0.0, 0.35, exp);\n"
	sh.code += "\tfloat shade = mix(0.085, mix(0.5, 1.0, seen), lit);\n"
	sh.code += "\tALBEDO = t.rgb * COLOR.rgb * shade;\n"
	sh.code += "\tROUGHNESS = 1.0;\n"
	sh.code += "}\n"
	terrain_mat.shader = sh

	trees_mat = ShaderMaterial.new()
	var sh2 := Shader.new()
	sh2.code = "shader_type spatial;\n"
	sh2.code += "render_mode cull_disabled, diffuse_lambert, specular_disabled;\n"
	sh2.code += "uniform sampler2D fog3d : filter_linear, repeat_disable;\n"
	sh2.code += "varying vec3 wpos;\n"
	sh2.code += "void vertex() {\n\twpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;\n}\n"
	sh2.code += "void fragment() {\n"
	sh2.code += "\tvec3 f = texture(fog3d, wpos.xz / 192.0).rgb;\n"
	sh2.code += "\tfloat lit = smoothstep(0.35, 0.9, f.r);\n"
	sh2.code += "\tfloat seen = smoothstep(0.0, 0.35, f.g);\n"
	sh2.code += "\tfloat shade = mix(0.08, mix(0.5, 1.0, seen), lit);\n"
	sh2.code += "\tALBEDO = vec3(0.10, 0.21, 0.09) * COLOR.rgb * shade;\n"
	sh2.code += "\tROUGHNESS = 1.0;\n"
	sh2.code += "}\n"
	trees_mat.shader = sh2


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

func build_world() -> void:
	terrain_mat.set_shader_parameter("atlas", Art.tile_atlas())
	var nx: int = int(ceil(float(Data.MAPW) / float(CHUNK)))
	var nz: int = int(ceil(float(Data.MAPH) / float(CHUNK)))
	for cz in nz:
		for cx in nx:
			_build_chunk(Vector2i(cx, cz))
	_build_trees()
	game.world.dirty_cells.clear()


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
	elif s == Data.S_BRIDGE:
		nm = "bridge"
	if not Art.ATLAS.has(nm):
		nm = "grass"
	return nm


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
	for y in range(z0, z1):
		for x in range(x0, x1):
			var i: int = y * Data.MAPW + x
			var g: int = w.ground[i]
			var sr: int = w.strct[i]
			var nm: String = _tile_name(x, y)
			var vn: int = w._variant(x, y, nm, int(Art.VARIANTS.get(nm, 1)))
			var tidx: int = int(Art.ATLAS[nm]) + vn
			var u0: float = float(tidx % 8) / 8.0
			var v0: float = float(int(tidx / 8)) / 6.0
			var u1: float = u0 + 0.125
			var v1: float = v0 + 1.0 / 6.0
			var h00: float = corner_h(x, y)
			var h10: float = corner_h(x + 1, y)
			var h01: float = corner_h(x, y + 1)
			var h11: float = corner_h(x + 1, y + 1)
			if sr == Data.S_TRENCH:
				h00 -= 0.17
				h10 -= 0.17
				h01 -= 0.17
				h11 -= 0.17
			elif sr == Data.S_BRIDGE:
				h00 += 0.05
				h10 += 0.05
				h01 += 0.05
				h11 += 0.05
			# subtle per-cell tint + higher ground slightly lighter + faceted slope shading
			var hv: int = w.elev[i]
			var sh: float = 0.94 + 0.06 * float((x * 31 + y * 17) % 4) / 3.0 + float(hv) * 0.025
			var hs_max: float = maxf(maxf(h00, h10), maxf(h01, h11))
			var hs_min: float = minf(minf(h00, h10), minf(h01, h11))
			sh *= 1.0 - clampf((hs_max - hs_min) * 0.5, 0.0, 0.34)
			var col := Color(sh, sh, sh)
			var xf: float = float(x)
			var zf: float = float(y)
			var xf1: float = float(x + 1)
			var zf1: float = float(y + 1)
			var va := Vector3(xf, h00, zf)
			var vb := Vector3(xf, h01, zf1)
			var vc := Vector3(xf1, h11, zf1)
			var vd := Vector3(xf1, h10, zf)
			var ua := Vector2(u0, v0)
			var ub := Vector2(u0, v1)
			var uc := Vector2(u1, v1)
			var ud := Vector2(u1, v0)
			st.set_color(col)
			st.set_uv(ua)
			st.add_vertex(va)
			st.set_uv(ub)
			st.add_vertex(vb)
			st.set_uv(uc)
			st.add_vertex(vc)
			st.set_uv(ua)
			st.add_vertex(va)
			st.set_uv(uc)
			st.add_vertex(vc)
			st.set_uv(ud)
			st.add_vertex(vd)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mi = chunks.get(cc, null)
	if mi == null:
		mi = MeshInstance3D.new()
		add_child(mi)
		chunks[cc] = mi
	mi.mesh = mesh
	mi.material_override = terrain_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_trees() -> void:
	var w = game.world
	var keep: Array = []
	for y in range(1, Data.MAPH - 1):
		for x in range(1, Data.MAPW - 1):
			var i: int = y * Data.MAPW + x
			if w.ground[i] == Data.G_FOREST and w.strct[i] == 0 and w.bi[i] == 0:
				if ((x * 73856093) ^ (y * 19349663)) % 100 < 55:
					keep.append(Vector2i(x, y))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.5
	cone.height = 1.5
	cone.radial_segments = 5
	cone.rings = 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cone
	mm.instance_count = keep.size()
	for k in keep.size():
		var c: Vector2i = keep[k]
		var jx: float = float((c.x * 13 + c.y * 7) % 10) * 0.03 - 0.15
		var jz: float = float((c.x * 7 + c.y * 11) % 10) * 0.03 - 0.15
		var sc: float = 0.75 + float((c.x * 3 + c.y * 5) % 5) * 0.12
		var gy: float = corner_h(c.x, c.y) + 0.35
		var b := Basis.IDENTITY.scaled(Vector3(sc, sc, sc)).rotated(Vector3.UP, float((c.x + c.y) % 7) * 0.6)
		mm.set_instance_transform(k, Transform3D(b, Vector3(float(c.x) + 0.5 + jx, gy + 0.75 * sc, float(c.y) + 0.5 + jz)))
		var t: float = 0.78 + float((c.x * 5 + c.y * 3) % 5) * 0.09
		mm.set_instance_color(k, Color(t, t, t))
	_trees = MultiMeshInstance3D.new()
	_trees.multimesh = mm
	_trees.material_override = trees_mat
	_trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_trees)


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
	var n: int = Data.MAPW * Data.MAPH
	var data := PackedByteArray()
	data.resize(n * 4)
	var v0: PackedByteArray = game.fog.vis0
	var e0: PackedByteArray = game.fog.exp0
	for i in n:
		data[i * 4] = 255 if v0[i] != 0 else 0
		data[i * 4 + 1] = 255 if e0[i] != 0 else 0
		data[i * 4 + 2] = 0
		data[i * 4 + 3] = 255
	fog_img = Image.create_from_data(Data.MAPW, Data.MAPH, false, Image.FORMAT_RGBA8, data)
	fog_img.resize(Data.MAPW * 2, Data.MAPH * 2, Image.INTERPOLATE_BILINEAR)
	fog_tex.update(fog_img)


# ============================================================ camera / projection

func _process(delta: float) -> void:
	if game == null:
		return
	_update_camera()
	_update_dirty()
	_update_fog()
	_sync_buildings()
	_sync_units()
	_sync_soldiers()


func _update_camera() -> void:
	var focus: Vector3 = Vector3(game.cam_target.x / TS, ground_y(game.cam_target), game.cam_target.y / TS)
	var z: float = clampf(game.cam_zoom, 0.45, 1.9)
	var dist: float = BASE_DIST / z
	var p: float = deg_to_rad(-PITCH_DEG)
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


func _sync_buildings() -> void:
	for k in bld_nodes.keys():
		if not is_instance_valid(k) or not k.alive or not game.world.buildings.has(k):
			var dead = bld_nodes[k]
			bld_nodes.erase(k)
			if is_instance_valid(dead):
				dead.queue_free()
	var w = game.world
	for b in w.buildings:
		if not b.alive or not is_instance_valid(b):
			continue
		var nd = bld_nodes.get(b, null)
		if nd == null:
			var r: Dictionary = _make_building(b)
			nd = r
			bld_nodes[b] = r
		var root: Node3D = nd["root"]
		if int(nd["team"]) != b.team:
			nd["team"] = b.team
			var band: MeshInstance3D = nd.get("band", null)
			if band != null:
				band.material_override = _mat_acc("acc_" + str(b.team), b.team)
		var cc: Vector2i = Vector2i(b.cx + int(b.w / 2), b.cy + int(b.h / 2))
		var vis: bool = false
		if b.team == 0:
			vis = true
		else:
			vis = game.fog.explored_at(0, cc)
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
			_box(root, Vector3(w3, hgt, d3), Vector3(0, hgt * 0.5, 0), wall)
			var pm := PrismMesh.new()
			pm.size = Vector3(w3 * 1.04, 0.40, d3 * 1.04)
			var rmi := MeshInstance3D.new()
			rmi.mesh = pm
			rmi.material_override = roof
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
			_box(root, Vector3(w3 * 0.42, 0.45, d3 * 0.42), Vector3(0, 1.12, 0), wall)
			_cyl(root, 0.035, 1.5, Vector3(w3 * 0.32, 1.6, -d3 * 0.32), steel)
			_cyl(root, 0.42, 0.08, Vector3(w3 * 0.32, 2.36, -d3 * 0.32), _mat("bradar", Color(0.75, 0.78, 0.8)), Vector3(0.4, 0, 0))
			top_y = 0.92
			band_y = 0.81
		"depot":
			_box(root, Vector3(w3, 0.55, d3), Vector3(0, 0.28, 0), steel)
			_box(root, Vector3(w3 * 0.55, 0.4, d3 * 0.5), Vector3(w3 * 0.1, 0.2, d3 * 0.22), dark)
			top_y = 0.56
			band_y = 0.48
		"oil":
			_box(root, Vector3(w3, 0.25, d3), Vector3(0, 0.13, 0), conc)
			_cyl(root, 0.16, 1.9, Vector3(0, 1.15, 0), steel)
			_cyl(root, 0.34, 0.12, Vector3(0, 2.14, 0), dark)
			_box(root, Vector3(0.5, 0.34, 0.36), Vector3(w3 * 0.28, 0.42, d3 * 0.24), dark)
			top_y = 0.27
			band_y = 0.15
		"factory":
			_box(root, Vector3(w3, 0.85, d3), Vector3(0, 0.43, 0), conc)
			_cyl(root, 0.11, 1.2, Vector3(-w3 * 0.28, 1.4, -d3 * 0.2), dark)
			_cyl(root, 0.11, 1.0, Vector3(w3 * 0.05, 1.3, -d3 * 0.2), dark)
			top_y = 0.87
			band_y = 0.76
		"station":
			_box(root, Vector3(w3, 0.5, d3), Vector3(0, 0.25, 0), wall)
			_box(root, Vector3(w3 * 1.02, 0.07, d3 * 0.62), Vector3(0, 0.56, 0), steel)
			top_y = 0.6
			band_y = 0.43
		"bunker":
			_box(root, Vector3(w3, 0.3, d3), Vector3(0, 0.15, 0), conc)
			_box(root, Vector3(w3 * 0.6, 0.16, d3 * 0.5), Vector3(0, 0.36, 0), conc)
			top_y = 0.3
			band_y = 0.23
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
			alt = 2.6 if u.kind == "recon" else 1.9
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
			ent["turret"] = turret
		"ifv":
			_box(hull, Vector3(1.28, 0.40, 0.76), Vector3(0, 0.38, 0), tmat)
			_box(hull, Vector3(1.2, 0.2, 0.15), Vector3(0, 0.14, 0.39), dark)
			_box(hull, Vector3(1.2, 0.2, 0.15), Vector3(0, 0.14, -0.39), dark)
			_box(turret, Vector3(0.34, 0.18, 0.36), Vector3(0.0, 0.66, 0), tmat)
			_box(turret, Vector3(0.1, 0.07, 0.16), Vector3(0.0, 0.78, 0), acc)
			_cyl(turret, 0.035, 0.66, Vector3(0.42, 0.66, 0), dark, Vector3(0, 0, PI * 0.5))
			ent["turret"] = turret
		"truck":
			_box(hull, Vector3(1.32, 0.18, 0.70), Vector3(0, 0.2, 0), dark)
			_box(hull, Vector3(0.42, 0.44, 0.74), Vector3(0.42, 0.48, 0), tmat)
			_box(hull, Vector3(0.9, 0.52, 0.8), Vector3(-0.16, 0.56, 0), cargo)
			_box(hull, Vector3(0.1, 0.06, 0.3), Vector3(0.64, 0.52, 0), acc)
		"howitzer":
			_box(hull, Vector3(0.95, 0.22, 0.8), Vector3(0, 0.18, 0), dark)
			_box(hull, Vector3(0.5, 0.28, 0.5), Vector3(-0.05, 0.40, 0), tmat)
			_box(hull, Vector3(0.07, 0.44, 0.72), Vector3(0.18, 0.46, 0), tmat)
			_box(hull, Vector3(0.1, 0.06, 0.24), Vector3(-0.05, 0.57, 0), acc)
			_cyl(hull, 0.065, 1.45, Vector3(0.62, 0.72, 0), dark, Vector3(0, 0, PI * 0.5 - 0.40))
		"mlrs":
			_box(hull, Vector3(1.32, 0.18, 0.70), Vector3(0, 0.2, 0), dark)
			_box(hull, Vector3(0.42, 0.44, 0.74), Vector3(0.42, 0.48, 0), tmat)
			_box(hull, Vector3(0.95, 0.42, 0.8), Vector3(-0.18, 0.62, 0), tmat, Vector3(0, 0, 0.28))
			_box(hull, Vector3(0.1, 0.2, 0.66), Vector3(0.1, 0.82, 0), dark, Vector3(0, 0, 0.28))
			_box(hull, Vector3(0.1, 0.06, 0.24), Vector3(0.62, 0.52, 0), acc)
		"aa":
			_box(hull, Vector3(1.32, 0.18, 0.70), Vector3(0, 0.2, 0), dark)
			_box(hull, Vector3(0.42, 0.44, 0.74), Vector3(0.42, 0.48, 0), tmat)
			_box(turret, Vector3(0.46, 0.26, 0.5), Vector3(-0.1, 0.58, 0), tmat)
			_box(turret, Vector3(0.1, 0.06, 0.2), Vector3(-0.1, 0.74, 0), acc)
			_cyl(turret, 0.03, 0.5, Vector3(0.32, 0.62, 0.12), dark, Vector3(0, 0, PI * 0.5 - 0.5))
			_cyl(turret, 0.03, 0.5, Vector3(0.32, 0.62, -0.12), dark, Vector3(0, 0, PI * 0.5 - 0.5))
			ent["turret"] = turret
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


func _sync_soldiers() -> void:
	for k in soldier_nodes.keys():
		if not k.alive:
			var sp0: Sprite3D = soldier_nodes[k]
			soldier_nodes.erase(k)
			if is_instance_valid(sp0):
				sp0.queue_free()
	var qmesh: QuadMesh = _rally.get("qmesh", null)
	if qmesh == null:
		qmesh = QuadMesh.new()
		qmesh.size = Vector2(0.52, 0.52)
		_rally["qmesh"] = qmesh
	for s in game.soldiers:
		if not s.alive:
			continue
		var sp: MeshInstance3D = soldier_nodes.get(s, null)
		if sp == null:
			sp = MeshInstance3D.new()
			sp.mesh = qmesh
			sp.material_override = _soldier_mat(s.team, s.wclass)
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(sp)
			soldier_nodes[s] = sp
		var sq = s.squad
		var vis: bool = false
		if sq != null and sq.garrison == null and sq.in_transport == null:
			vis = (s.team == 0) or game.soldier_visible_to(s, 0)
		sp.visible = vis
		if vis:
			sp.position = Vector3(s.position.x / TS, ground_y(s.position) + 0.27, s.position.y / TS)
			if not s.moving:
				pass
			# faint marching bob
			sp.position.y += 0.015 * sin(Time.get_ticks_msec() * 0.012 + float(s.idx))
			# walking lean: turn slightly when moving east/west
			var sc: float = -1.0 if cos(s.heading) < 0.0 else 1.0
			sp.scale = Vector3(sc, 1.0, 1.0)