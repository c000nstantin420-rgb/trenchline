extends Node2D
## Fx.gd — transient effects + selection/health overlays, projected world→screen through View3d.

var view = null
var game = null

var tracers: Array = []
var explosions: Array = []
var arcs: Array = []
var smokes: Array = []
var rings: Array = []
var texts: Array = []

# persistent overlays, refilled by Game each frame
var sel_rings: Array = []
var hp_bars: Array = []
var ghost: Dictionary = {}
var drag_on: bool = false
var drag_rect: Rect2 = Rect2()
var hover: Dictionary = {}
var aim: Dictionary = {}

var _font: Font = null


func _ready() -> void:
	z_index = 0
	_font = ThemeDB.fallback_font


func tracer(a: Vector2, b: Vector2, col: Color = Color(1.0, 0.9, 0.55), w: float = 1.6) -> void:
	if tracers.size() > 400:
		tracers.pop_front()
	tracers.append({"a": a, "b": b, "t": 0.0, "dur": 0.10, "col": col, "w": w})


func explosion(pos: Vector2, radius: float, big: bool = false) -> void:
	explosions.append({"pos": pos, "r": radius, "t": 0.0, "dur": 0.5 if big else 0.38, "big": big})
	if big:
		for i in 3:
			smoke(pos + Vector2(randf_range(-10, 10), randf_range(-10, 10)), 1.6, 10.0)
	if explosions.size() > 60:
		explosions.pop_front()


func arc(from: Vector2, to: Vector2, dur: float) -> void:
	arcs.append({"from": from, "to": to, "t": 0.0, "dur": dur})
	if arcs.size() > 40:
		arcs.pop_front()


func smoke(pos: Vector2, dur: float = 2.0, r0: float = 8.0, col: Color = Color(0.25, 0.25, 0.26, 0.55)) -> void:
	smokes.append({"pos": pos, "t": 0.0, "dur": dur, "r0": r0, "col": col})
	if smokes.size() > 150:
		smokes.pop_front()


func ring(pos: Vector2, r: float, col: Color, dur: float = 0.45) -> void:
	rings.append({"pos": pos, "r": r, "col": col, "t": 0.0, "dur": dur})


func float_text(pos: Vector2, txt: String, col: Color = Color(1, 1, 1)) -> void:
	texts.append({"pos": pos, "txt": txt, "col": col, "t": 0.0, "dur": 1.2})


func _process(dt: float) -> void:
	for arr in [tracers, explosions, arcs, smokes, rings, texts]:
		var i: int = arr.size() - 1
		while i >= 0:
			arr[i]["t"] = float(arr[i]["t"]) + dt
			if float(arr[i]["t"]) >= float(arr[i]["dur"]):
				arr.remove_at(i)
			i -= 1
	queue_redraw()


# ------------------------------------------------------------ projection helpers

func _p(wpos: Vector2, lift: float = 0.0) -> Vector2:
	return view.world_to_screen(wpos, lift)


func _circ(wpos: Vector2, r_px: float, n: int = 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var y0: float = view.ground_y(wpos) + 0.04
	for k in n:
		var a: float = TAU * float(k) / float(n)
		pts.append(view.project_y(wpos + Vector2(cos(a), sin(a)) * r_px, y0))
	return pts


func _draw_smokes() -> void:
	if game == null:
		return
	for sm in game.smokes:
		var tt: float = float(sm["t"])
		var dur: float = float(sm["dur"])
		var grow: float = clampf(tt / 1.2, 0.0, 1.0)
		var fade: float = clampf((dur - tt) / 2.5, 0.0, 1.0)
		if fade <= 0.0:
			continue
		var rr: float = float(sm["r"]) * grow
		var sp: Vector2 = sm["pos"]
		draw_colored_polygon(_circ(sp, rr, 16), Color(0.58, 0.60, 0.62, 0.40 * fade))
		draw_colored_polygon(_circ(sp + Vector2(rr * 0.35, -rr * 0.2), rr * 0.62, 12), Color(0.66, 0.68, 0.70, 0.36 * fade))
		draw_colored_polygon(_circ(sp + Vector2(-rr * 0.3, rr * 0.25), rr * 0.55, 12), Color(0.48, 0.50, 0.52, 0.34 * fade))


func _circ_line(wpos: Vector2, r_px: float, col: Color, w: float, n: int = 16) -> void:
	var pts: PackedVector2Array = _circ(wpos, r_px, n)
	pts.append(pts[0])
	draw_polyline(pts, col, w, true)


func _draw() -> void:
	if view == null:
		return
	_draw_smokes()
	if not aim.is_empty():
		var ap: Vector2 = aim["pos"]
		var ar: float = float(aim["r"])
		draw_colored_polygon(_circ(ap, ar, 18), Color(1.0, 0.45, 0.2, 0.10))
		_circ_line(ap, ar, Color(1.0, 0.55, 0.3, 0.75), 1.4, 20)
		_circ_line(ap, 8.0, Color(1.0, 0.55, 0.3, 0.9), 1.6, 8)
	for tr in tracers:
		var k: float = float(tr["t"]) / float(tr["dur"])
		var a: Color = tr["col"]
		a.a = 1.0 - k
		var pa: Vector2 = _p(tr["a"], 0.45)
		var pb: Vector2 = _p(tr["b"], 0.45)
		draw_line(pa, pb, a, float(tr["w"]), true)
		if float(tr["w"]) >= 2.0:
			draw_circle(pb, 2.5, Color(1.0, 0.8, 0.4, (1.0 - k) * 0.9))
	for ex in explosions:
		var k2: float = float(ex["t"]) / float(ex["dur"])
		var p: Vector2 = ex["pos"]
		var rr: float = float(ex["r"])
		var rad: float = rr * (0.35 + 0.65 * sqrt(k2))
		draw_colored_polygon(_circ(p, rad, 16), Color(1.0, 0.5, 0.12, 0.50 * (1.0 - k2)))
		draw_colored_polygon(_circ(p, rad * 0.58, 14), Color(1.0, 0.82, 0.38, 0.62 * (1.0 - k2)))
		if k2 > 0.25:
			draw_colored_polygon(_circ(p, rad * 0.9, 14), Color(0.12, 0.12, 0.12, 0.35 * (1.0 - k2)))
	for ar in arcs:
		var k3: float = float(ar["t"]) / float(ar["dur"])
		var a2: Vector2 = ar["from"]
		var b2: Vector2 = ar["to"]
		var h: float = minf(a2.distance_to(b2) * 0.22, 260.0)
		var n: int = 14
		var last: Vector2 = Vector2.ZERO
		var any: bool = false
		for s in n + 1:
			var u: float = float(s) / float(n)
			if u > k3:
				break
			var wp: Vector2 = a2.lerp(b2, u)
			var sp: Vector2 = _p(wp, 0.12 + sin(u * PI) * h / 32.0)
			last = sp
			any = true
			if s % 2 == 0:
				draw_circle(sp, 1.8, Color(1.0, 0.85, 0.5, 0.4))
		if any:
			draw_circle(last, 2.8, Color(1.0, 0.95, 0.7, 0.95))
	for sm in smokes:
		var k4: float = float(sm["t"]) / float(sm["dur"])
		var c: Color = sm["col"]
		c.a = float(sm["col"].a) * (1.0 - k4)
		var sp2: Vector2 = _p(sm["pos"], 0.15 + 1.2 * k4)
		var sc: float = view.screen_scale(sm["pos"])
		draw_circle(sp2, maxf(1.5, float(sm["r0"]) * sc * (1.0 + k4 * 1.6)), c)
	for rg in rings:
		var k5: float = float(rg["t"]) / float(rg["dur"])
		var c2: Color = rg["col"]
		c2.a = 1.0 - k5
		_circ_line(rg["pos"], float(rg["r"]), c2, 2.0, 22)
	for tx in texts:
		var k6: float = float(tx["t"]) / float(tx["dur"])
		var c3: Color = tx["col"]
		c3.a = 1.0 - k6
		var sp3: Vector2 = _p(tx["pos"], 0.6 + 0.9 * k6)
		draw_string(_font, sp3, str(tx["txt"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, c3)

	for sr in sel_rings:
		_circ_line(sr["pos"], float(sr["r"]), sr["col"], 2.0, 26)
	for hb in hp_bars:
		if not hb.has("anchor"):
			continue
		var sp4: Vector2 = _p(hb["anchor"], 0.55)
		var bw: float = float(hb["w"])
		var bp: Vector2 = Vector2(sp4.x, sp4.y + float(hb.get("dy", 0.0)) - 18.0)
		draw_rect(Rect2(bp.x - bw * 0.5 - 1.0, bp.y - 1.0, bw + 2.0, 5.0), Color(0.04, 0.05, 0.06, 0.85))
		var frac: float = clampf(float(hb["frac"]), 0.0, 1.0)
		draw_rect(Rect2(bp.x - bw * 0.5, bp.y, bw * frac, 3.0), hb["col"])
	if drag_on:
		draw_rect(drag_rect, Color(0.3, 0.85, 1.0, 0.10), true)
		draw_rect(drag_rect, Color(0.3, 0.85, 1.0, 0.55), false, 1.5)
	if not ghost.is_empty():
		var grect: Rect2 = ghost.get("rect", Rect2())
		var ok: bool = ghost.get("ok", true)
		var cols := Color(0.35, 0.95, 0.5) if ok else Color(1.0, 0.3, 0.25)
		var p1: Vector2 = grect.position
		var p2: Vector2 = Vector2(grect.end.x, grect.position.y)
		var p3: Vector2 = grect.end
		var p4: Vector2 = Vector2(grect.position.x, grect.end.y)
		var poly := PackedVector2Array([_p(p1, 0.05), _p(p2, 0.05), _p(p3, 0.05), _p(p4, 0.05)])
		draw_colored_polygon(poly, Color(cols.r, cols.g, cols.b, 0.26))
		var loop := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]])
		draw_polyline(loop, Color(cols.r, cols.g, cols.b, 0.85), 2.0, true)
	if not hover.is_empty():
		_circ_line(hover["pos"], float(hover["r"]), hover["col"], 1.6, 20)