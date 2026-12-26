extends Control
## eventcards.gd — Wave 5 decision card overlay (ROE / captured agent / surrender offers).
## Estimated risks only; war-crime options carry explicit warnings.

var hud = null
var _clicks: Array = []
var draw_done: bool = false
var _last_count: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _draw() -> void:
	draw_done = false
	if hud == null or hud.game == null or hud.game.civilians == null:
		return
	var g = hud.game
	if g.civilians.pending[0].is_empty():
		return
	_last_count = g.civilians.pending[0].size()
	_clicks.clear()
	var card: Dictionary = g.civilians.pending[0][0]
	var f: Font = ThemeDB.fallback_font
	var vs: Vector2 = size
	draw_rect(Rect2(0, 0, vs.x, vs.y), Color(0.01, 0.015, 0.02, 0.58))
	var opts: Array = card.get("options", [])
	var pw: float = minf(840.0, vs.x - 60.0)
	var ph: float = minf(vs.y - 40.0, 160.0 + float(opts.size()) * 50.0 + 16.0)
	var px: float = (vs.x - pw) * 0.5
	var py: float = (vs.y - ph) * 0.5
	draw_rect(Rect2(px, py, pw, ph), Color(0.055, 0.07, 0.09, 0.99))
	draw_rect(Rect2(px, py, pw, ph), Color(0.95, 0.75, 0.35, 0.9), false, 2.0)
	draw_string(f, Vector2(px + 22, py + 32), str(card.get("title", "DECISION")), HORIZONTAL_ALIGNMENT_LEFT, pw - 44, 18, Color(1.0, 0.85, 0.5))
	draw_multiline_string(f, Vector2(px + 22, py + 58), str(card.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, pw - 44, 12, 3, Color(0.82, 0.86, 0.9))
	if int(card.get("team", 0)) != 0:
		draw_string(f, Vector2(px + 22, py + 58), "resolving...", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.65, 0.7))
	var cy: float = py + 112.0
	for o in opts:
		var r := Rect2(px + 16, cy, pw - 32, 44)
		var crime: bool = bool(o.get("crime", false))
		draw_rect(r, Color(0.09, 0.11, 0.14, 0.97))
		draw_rect(r, Color(0.9, 0.35, 0.3, 0.85) if crime else Color(0.35, 0.55, 0.7, 0.8), false, 1.2)
		var risk: String = str(o.get("risk", "unknown"))
		var risk_col: Color = Color(0.55, 0.92, 0.62) if risk in ["none", "low"] else (Color(1.0, 0.78, 0.4) if risk == "medium" else Color(1.0, 0.45, 0.35))
		draw_string(f, Vector2(px + 28, cy + 17), str(o.get("label", o.get("id", "?"))).substr(0, 34), HORIZONTAL_ALIGNMENT_LEFT, 360, 13, Color(0.92, 0.95, 1.0))
		var tags: String = "est. civilian risk: " + risk
		if crime:
			tags += "  ·  WAR CRIME WARNING"
		draw_string(f, Vector2(r.end.x - 330, cy + 17), tags, HORIZONTAL_ALIGNMENT_LEFT, 318, 10, risk_col if not crime else Color(1.0, 0.4, 0.35))
		draw_string(f, Vector2(px + 28, cy + 35), str(o.get("desc", "")).substr(0, 96), HORIZONTAL_ALIGNMENT_LEFT, pw - 56, 10, Color(0.62, 0.7, 0.78))
		_clicks.append({"r": r, "id": str(o.get("id", ""))})
		cy += 50.0
	draw_done = true


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	if hud == null or hud.game == null or hud.game.civilians == null:
		return
	var pos: Vector2 = event.position
	for c in _clicks:
		if (c["r"] as Rect2).has_point(pos):
			var card: Dictionary = hud.game.civilians.pending[0][0]
			hud.game.civilians.choose_card(int(card["id"]), str(c["id"]))
			queue_redraw()
			accept_event()
			return
