extends Control
## Wave 9 P25: 8-step onboarding cards (Giant-first), touch buttons >= 44 px.

var hud = null
var idx: int = 0
var dismissed: bool = false
var draw_done: bool = false
var _clicks: Array = []

const STEPS := [
	{"t": "DEINE FRONT HÄLT VON ALLEIN", "b": "Gräben, Bunker und Vorposten stehen. Du entscheidest, wo du eingreifst — der Rest läuft über Automation."},
	{"t": "AUSWÄHLEN & BEFEHLEN", "b": "Tippe Einheiten an oder ziehe einen Rahmen. Rechtsklick bewegt, A = Attack-Move, H = Halten, S = Stopp."},
	{"t": "BAUEN & VERSORGEN", "b": "Depots versorgen die Front, Techlabs forschen, Flugplätze starten Luftoperationen. Baue über B oder den BUILD-Tab im Drawer."},
	{"t": "DRAWER RECHTS", "b": "BUILD, TACTICAL, TECH, LINKS, LOGISTICS, CITY und SETTINGS liegen im rechten Drawer. Tippe einen Tab zum Aufklappen."},
	{"t": "RUHEPHASE 120 s", "b": "Am Anfang gibt es nur leichte Kontaktwellen. Ab 120 s eskalieren die Wellen in vier Stufen — nutze die Zeit zum Aufbau."},
	{"t": "POWER-ATTACK-WARNUNG", "b": "Eine Warnkarte nennt Region und 25 s ETA. Verstärke die Region oder kontere mit Artillerie, Luft und Reserven."},
	{"t": "AUTOMATION", "b": "Im SETTINGS-Tab stellst du jede Regel auf AUTO, ASK oder OFF. ASK legt nur eine Karte in die Warteschlange und blockiert nie die Simulation."},
	{"t": "SPEICHERN & LADEN", "b": "Autosave alle 60 s. Im Menü lädt CONTINUE deinen letzten Giant-Speicherstand. SETTINGS zeigt Toggles und alle Keybinds."},
]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

func current() -> Dictionary:
	return STEPS[clampi(idx, 0, STEPS.size() - 1)]

func next_step() -> void:
	if idx < STEPS.size() - 1:
		idx += 1
	else:
		idx = 0
	queue_redraw()

func hide_cards() -> void:
	dismissed = true
	visible = false

func _draw() -> void:
	draw_done = false
	_clicks.clear()
	if hud == null or hud.game == null or dismissed:
		return
	var vs: Vector2 = size
	var f: Font = ThemeDB.fallback_font
	draw_rect(Rect2(0, 0, vs.x, vs.y), Color(0.055, 0.075, 0.095, 0.94))
	draw_rect(Rect2(0, 0, vs.x, vs.y), Color(0.42, 0.75, 0.95, 0.55), false, 1.2)
	draw_string(f, Vector2(12, 20), "ONBOARDING %d/%d" % [idx + 1, STEPS.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.45, 0.82, 1.0))
	var cur: Dictionary = current()
	draw_string(f, Vector2(12, 42), str(cur["t"]), HORIZONTAL_ALIGNMENT_LEFT, vs.x - 180, 13, Color(1.0, 0.88, 0.55))
	draw_multiline_string(f, Vector2(12, 60), str(cur["b"]), HORIZONTAL_ALIGNMENT_LEFT, vs.x - 24, 11, 4, Color(0.85, 0.9, 0.95))
	var nxt := Rect2(vs.x - 152, vs.y - 52, 140, 44)
	var hd := Rect2(vs.x - 152, 6, 140, 44)
	draw_rect(nxt, Color(0.14, 0.30, 0.40, 0.96))
	draw_rect(nxt, Color(0.45, 0.8, 1.0, 0.85), false, 1.2)
	draw_string(f, Vector2(nxt.position.x + 28, nxt.position.y + 27), "NEXT %d/%d" % [idx + 1, STEPS.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.94, 0.97, 1.0))
	draw_rect(hd, Color(0.10, 0.13, 0.16, 0.9))
	draw_rect(hd, Color(0.5, 0.6, 0.7, 0.4), false, 1.0)
	draw_string(f, Vector2(hd.position.x + 44, hd.position.y + 27), "HIDE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.82, 0.86, 0.9))
	_clicks = [{"r": nxt, "act": "next"}, {"r": hd, "act": "hide"}]
	draw_done = true

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	var pos: Vector2 = event.position
	for c in _clicks:
		if (c["r"] as Rect2).has_point(pos):
			if str(c["act"]) == "next":
				next_step()
			else:
				hide_cards()
			accept_event()
			return

func opt_positions() -> Dictionary:
	if not visible or not draw_done:
		return {}
	var out: Dictionary = {}
	var gr: Vector2 = get_global_rect().position
	for c in _clicks:
		var rc: Vector2 = (c["r"] as Rect2).get_center()
		out["onboard_" + str(c["act"])] = [snappedf(gr.x + rc.x, 0.1), snappedf(gr.y + rc.y, 0.1)]
	return out
