extends Node2D
## Fx.gd — all transient effects + selection/health overlays in one _draw pass.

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

var _font: Font = null


func _ready() -> void:
	z_index = 30
	_font = ThemeDB.fallback_font


func tracer(a: Vector2, b: Vector2, col: Color = Color(1.0, 0.9, 0.55), w: float = 1.6) -> void:
	if tracers.size() > 400:
		tracers.pop_front()
	tracers.append({"a": a, "b": b, "t": 0.0, "dur": 0.10, "col": col, "w": w})


func explosion(pos: Vector2, radius: float, big: bool = false) -> void:
	explosions.append({"pos": pos, "r": radius, "t": 0.0, "dur": 0.5 if big else 0.38, "big": big})
	if big:
		for i in 3:
			smoke(pos + Vector2(randf_range(-10, 10), randf_range(-10, 10)), 0.0)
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
	var i: int = tracers.size() - 1
	while i >= 0:
		tracers[i]["t"] = float(tracers[i]["t"]) + dt
		if float(tracers[i]["t"]) >= float(tracers[i]["dur"]):
			tracers.remove_at(i)
		i -= 1
	i = explosions.size() - 1
	while i >= 0:
		explosions[i]["t"] = float(explosions[i]["t"]) + dt
		if float(explosions[i]["t"]) >= float(explosions[i]["dur"]):
			explosions.remove_at(i)
		i -= 1
	i = arcs.size() - 1
	while i >= 0:
		arcs[i]["t"] = float(arcs[i]["t"]) + dt
		if float(arcs[i]["t"]) >= float(arcs[i]["dur"]):
			arcs.remove_at(i)
		i -= 1
	i = smokes.size() - 1
	while i >= 0:
		smokes[i]["t"] = float(smokes[i]["t"]) + dt
		if float(smokes[i]["t"]) >= float(smokes[i]["dur"]):
			smokes.remove_at(i)
		i -= 1
	i = rings.size() - 1
	while i >= 0:
		rings[i]["t"] = float(rings[i]["t"]) + dt
		if float(rings[i]["t"]) >= float(rings[i]["dur"]):
			rings.remove_at(i)
		i -= 1
	i = texts.size() - 1
	while i >= 0:
		texts[i]["t"] = float(texts[i]["t"]) + dt
		if float(texts[i]["t"]) >= float(texts[i]["dur"]):
			texts.remove_at(i)
		i -= 1
	queue_redraw()


func _draw() -> void:
	for tr in tracers:
		var k: float = float(tr["t"]) / float(tr["dur"])
		var a: Color = tr["col"]
		a.a = 1.0 - k
		draw_line(tr["a"], tr["b"], a, float(tr["w"]), true)
		if float(tr["w"]) >= 2.0:
			draw_circle(tr["b"], 2.5, Color(1.0, 0.8, 0.4, (1.0 - k) * 0.9))
	for ex in explosions:
		var k2: float = float(ex["t"]) / float(ex["dur"])
		var p: Vector2 = ex["pos"]
		var rr: float = float(ex["r"])
		var rad: float = rr * (0.35 + 0.65 * sqrt(k2))
		draw_circle(p, rad, Color(1.0, 0.5, 0.12, 0.50 * (1.0 - k2)))
		draw_circle(p, rad * 0.58, Color(1.0, 0.82, 0.38, 0.62 * (1.0 - k2)))
		if k2 > 0.25:
			draw_circle(p, rad * 0.9, Color(0.12, 0.12, 0.12, 0.35 * (1.0 - k2)))
	for ar in arcs:
		var k3: float = float(ar["t"]) / float(ar["dur"])
		var a2: Vector2 = ar["from"]
		var b2: Vector2 = ar["to"]
		var h: float = minf(a2.distance_to(b2) * 0.22, 260.0)
		var pts: Array = []
		var n: int = 14
		for s in n + 1:
			var u: float = float(s) / float(n)
			if u > k3:
				break
			pts.append(a2.lerp(b2, u) + Vector2(0, -sin(u * PI) * h))
		for q in range(0, pts.size(), 2):
			draw_circle(pts[q], 1.6, Color(1.0, 0.85, 0.5, 0.35))
		if pts.size() > 0:
			draw_circle(pts[pts.size() - 1], 2.6, Color(1.0, 0.95, 0.7, 0.95))
	for sm in smokes:
		var k4: float = float(sm["t"]) / float(sm["dur"])
		var c: Color = sm["col"]
		c.a = float(sm["col"].a) * (1.0 - k4)
		draw_circle(sm["pos"] + Vector2(0, -18.0 * k4), float(sm["r0"]) * (1.0 + k4 * 1.6), c)
	for rg in rings:
		var k5: float = float(rg["t"]) / float(rg["dur"])
		var c2: Color = rg["col"]
		c2.a = 1.0 - k5
		draw_arc(rg["pos"], float(rg["r"]), 0.0, TAU, 28, c2, 2.0, true)
	for tx in texts:
		var k6: float = float(tx["t"]) / float(tx["dur"])
		var c3: Color = tx["col"]
		c3.a = 1.0 - k6
		var p3: Vector2 = tx["pos"] + Vector2(0, -22.0 * k6)
		draw_string(_font, p3, str(tx["txt"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, c3)

	for sr in sel_rings:
		draw_arc(sr["pos"], float(sr["r"]), 0.0, TAU, 26, sr["col"], 2.0, true)
	for hb in hp_bars:
		var bp: Vector2 = hb["pos"]
		var bw: float = float(hb["w"])
		draw_rect(Rect2(bp.x - bw * 0.5 - 1.0, bp.y - 1.0, bw + 2.0, 5.0), Color(0.04, 0.05, 0.06, 0.85))
		var frac: float = clampf(float(hb["frac"]), 0.0, 1.0)
		draw_rect(Rect2(bp.x - bw * 0.5, bp.y, bw * frac, 3.0), hb["col"])
		if hb.has("w2"):
			var frac2: float = clampf(float(hb["frac2"]), 0.0, 1.0)
			draw_rect(Rect2(bp.x - bw * 0.5, bp.y + 4.0, bw * frac2, 2.0), hb["col2"])
			if hb.has("frac3"):
				draw_rect(Rect2(bp.x - bw * 0.5, bp.y + 7.0, bw * clampf(float(hb["frac3"]), 0.0, 1.0), 2.0), hb["col3"])
	if drag_on:
		draw_rect(drag_rect, Color(0.3, 0.85, 1.0, 0.10), true)
		draw_rect(drag_rect, Color(0.3, 0.85, 1.0, 0.55), false, 1.5)
	if not ghost.is_empty():
		var gtex: Texture2D = ghost.get("tex", null)
		var grect: Rect2 = ghost.get("rect", Rect2())
		var ok: bool = ghost.get("ok", true)
		if gtex != null:
			draw_texture_rect(gtex, grect, false, Color(1, 1, 1, 0.62) if ok else Color(1, 0.35, 0.3, 0.5))
		draw_rect(grect, Color(0.35, 0.95, 0.5, 0.8) if ok else Color(1.0, 0.3, 0.25, 0.85), false, 2.0)
	if not hover.is_empty():
		draw_arc(hover["pos"], float(hover["r"]), 0.0, TAU, 20, hover["col"], 1.5, true)
