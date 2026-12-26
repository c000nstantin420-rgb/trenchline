extends SceneTree
## Wave 7 UI: Tech / Agency / Tactical Manager touch CLOSE buttons.
const Data = preload("res://scripts/data.gd")
var passed: int = 0
var failed: int = 0

func ok(c: bool, msg: String, detail: String = "") -> void:
	if c:
		passed += 1
	else:
		failed += 1
		print("FAIL  %s  [%s]" % [msg, detail])

func _initialize() -> void:
	call_deferred("_run")

func _click(ctrl, center: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = center
	ctrl._gui_input(ev)

func _run() -> void:
	Data.set_map("valley")
	Data.MAP_ID = "valley"
	Data.MAP_SEED = 0
	Data.MODE = "skirmish"
	Data.AI_LEVEL = 0
	Data.CAP_SET = 60
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.manual_sim = true
	game.ai_enabled = false
	game.ai.enabled = false
	game.state = "menu"
	game.start_game()
	await process_frame
	var hud = game.hud
	# ---- Tech panel
	hud.toggle_tech()
	for i in 3:
		await process_frame
	var tp = hud.tech_panel
	ok(hud.tech_open and tp.draw_done, "tech panel opens and draws")
	var tc = null
	for row in tp._rows:
		if str(row["kind"]) == "close":
			tc = row["r"]
	ok(tc != null and tc.size.x >= 80.0 and tc.size.y >= 30.0, "tech CLOSE button present and touch-sized", str(tc))
	if tc != null:
		_click(tp, tc.get_center())
	ok(not hud.tech_open, "tech touch CLOSE closes the tech panel")
	await process_frame
	await process_frame
	# ---- Agency panel
	hud.toggle_agency()
	for i in 3:
		await process_frame
	var ap = hud.agency_panel
	ok(hud.agency_open and ap.draw_done, "agency panel opens and draws")
	var ac = null
	for c in ap._clicks:
		if str(c["act"]) == "close":
			ac = c["r"]
	ok(ac != null and ac.size.x >= 80.0 and ac.size.y >= 30.0, "agency CLOSE button present and touch-sized", str(ac))
	if ac != null:
		_click(ap, ac.get_center())
	ok(not hud.agency_open, "agency touch CLOSE closes the agency panel")
	await process_frame
	await process_frame
	# ---- Tactical Manager
	hud.toggle_tac()
	for i in 4:
		await process_frame
	var tv = hud.tac_panel
	ok(hud.tac_open and tv.draw_done, "TAC opens and draws")
	var xc = null
	for c in tv._clicks:
		if str(c["act"]) == "close":
			xc = c["r"]
	ok(xc != null and xc.size.x >= 80.0 and xc.size.y >= 30.0, "TAC CLOSE button present and touch-sized", str(xc))
	if xc != null:
		_click(tv, xc.get_center())
	ok(not hud.tac_open, "TAC touch CLOSE closes the tactical manager")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
