extends SceneTree
## Wave 9 P25: UI layout — drawer tabs/settings, onboarding 8 cards, touch sizes, 1024x768 + 1280x720 geometry.
const Data = preload("res://scripts/data.gd")
const UiSettings = preload("res://scripts/ui_settings.gd")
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

func _find_click(ctrl, act: String) -> Rect2:
	for c in ctrl._clicks:
		if str(c["act"]) == act:
			return c["r"]
	return Rect2()

func _redraw(node) -> void:
	node.queue_redraw()
	for i in 3:
		await process_frame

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
	ok(hud.drawer != null and hud.onboard_panel != null, "drawer + onboarding instantiated")
	ok(hud.tech_panel != null and hud.tac_panel != null and hud.agency_panel != null and hud.event_panel != null and hud.end_overlay != null, "full-screen overlays present")
	# ---- onboarding 8 steps
	ok(hud.onboard_panel.STEPS.size() == 8, "onboarding has 8 steps", str(hud.onboard_panel.STEPS.size()))
	ok(str(hud.onboard_panel.STEPS[0]["t"]).contains("FRONT"), "first onboarding card speaks to Giant front", str(hud.onboard_panel.STEPS[0]["t"]))
	hud.onboard_panel.visible = true
	for i in 2:
		await process_frame
	ok(hud.onboard_panel.draw_done, "onboarding draws")
	var nxt := _find_click(hud.onboard_panel, "next")
	var hid := _find_click(hud.onboard_panel, "hide")
	ok(nxt.size.y >= 44.0 and hid.size.y >= 44.0, "onboarding buttons >=44 px", "%s / %s" % [str(nxt.size), str(hid.size)])
	await _click(hud.onboard_panel, nxt.get_center())
	ok(hud.onboard_panel.idx == 1, "onboard NEXT advances card", str(hud.onboard_panel.idx))
	await _click(hud.onboard_panel, hid.get_center())
	ok(hud.onboard_panel.dismissed, "onboard HIDE hides cards")
	hud.onboard_panel.visible = true
	hud.onboard_panel.dismissed = false
	hud.drawer.visible = true
	hud.drawer.update_layout()
	await _redraw(hud.drawer)
	# ---- drawer tabs rail
	ok(hud.drawer.TABS.size() == 7, "drawer exposes 7 tabs", str(hud.drawer.TABS))
	for req in ["build", "tactical", "tech", "links", "logistics", "city", "settings"]:
		ok(hud.drawer.TABS.has(req), "drawer tab " + req)
	ok(not hud.drawer.open and hud.drawer.draw_done, "drawer starts collapsed and draws")
	var all44: bool = true
	for c in hud.drawer._clicks:
		if c["r"].size.y < 43.9 or c["r"].size.x < 43.9:
			all44 = false
	ok(all44 and hud.drawer._clicks.size() >= 8, "collapsed rail buttons >=44 px", "%d buttons" % hud.drawer._clicks.size())
	var pos = game._opt_positions()
	ok(pos.has("drawer_toggle") and pos.has("drawer_tab_settings"), "drawer buttons exported in opt_pos", str(pos.keys().slice(-6)))
	# ---- open settings tab
	var ts := _find_click(hud.drawer, "tab:settings")
	_click(hud.drawer, ts.get_center())
	ok(hud.drawer.open and hud.drawer.active_tab == "settings", "tab click opens SETTINGS")
	hud.drawer.update_layout()
	await _redraw(hud.drawer)
	ok(hud.drawer.draw_done and hud.drawer.size.x >= 300.0, "settings drawer widened", str(hud.drawer.size))
	# all drawer clickables still >=44 tall
	var min_h: float = 999.0
	for c in hud.drawer._clicks:
		min_h = minf(min_h, (c["r"] as Rect2).size.y)
	ok(min_h >= 43.9, "all settings controls >=44 px tall", "%.1f" % min_h)
	# all policies represented + cycle works
	var row_rects: Dictionary = {}
	for c in hud.drawer._clicks:
		if str(c["act"]).begins_with("policy:"):
			row_rects[str(c["act"])] = c["r"]
	var all_pol: bool = true
	for pid in UiSettings.POLICY_IDS:
		if not row_rects.has("policy:" + pid):
			all_pol = false
	ok(all_pol and row_rects.size() == 6, "all 6 automation policies in settings", str(row_rects.size()))
	var before_pol: String = game.automation.policy(0, "auto_reinforce")
	_click(hud.drawer, (row_rects["policy:auto_reinforce"] as Rect2).get_center())
	var expect_next: String = "auto" if before_pol == "off" else ("ask" if before_pol == "auto" else "off")
	ok(game.automation.policy(0, "auto_reinforce") == expect_next, "policy button cycles AUTO/ASK/OFF", "%s -> %s" % [before_pol, game.automation.policy(0, "auto_reinforce")])
	# system toggles
	var auto0: bool = game.autosave_enabled
	var ar := Rect2()
	for c in hud.drawer._clicks:
		if str(c["act"]) == "toggle_autosave":
			ar = c["r"]
	await _click(hud.drawer, ar.get_center())
	ok(game.autosave_enabled != auto0, "autosave toggle flips setting", str(game.autosave_enabled))
	var gf0: int = game.gfx_quality
	var gr := Rect2()
	for c in hud.drawer._clicks:
		if str(c["act"]) == "toggle_gfx":
			gr = c["r"]
	await _click(hud.drawer, gr.get_center())
	ok(int(game.gfx_quality) != gf0, "gfx toggle flips quality", "%d -> %d" % [gf0, int(game.gfx_quality)])
	var snd0: bool = bool(game.audio.muted)
	var sr := Rect2()
	for c in hud.drawer._clicks:
		if str(c["act"]) == "toggle_snd":
			sr = c["r"]
	await _click(hud.drawer, sr.get_center())
	ok(bool(game.audio.muted) != snd0, "sound toggle flips mute", str(game.audio.muted))
	ok(UiSettings.ROE_STANDARDS.size() == 5 and str(UiSettings.ROE_STANDARDS[0]) == "EVAC" and str(UiSettings.ROE_STANDARDS[1]) == "PRECISION", "ROE standards listed (EVAC/PRECISION first)")
	ok(UiSettings.KEYBINDS.size() >= 4, "keybind overview entries listed", str(UiSettings.KEYBINDS.size()))
	# tabs open content and draw cleanly
	for tab in ["build", "tactical", "tech", "links", "logistics", "city"]:
		hud.drawer.set_tab(tab)
		hud.drawer.update_layout()
		await _redraw(hud.drawer)
		ok(hud.drawer.draw_done and hud.drawer.active_tab == tab, "drawer %s tab renders" % tab)
	# ---- layout at 1024x768 and 1280x720: drawer fits and touch actions stay on-screen
	for dims in [Vector2i(1024, 768), Vector2i(1280, 720)]:
		root.size = dims
		await process_frame
		hud.drawer.set_tab("settings")
		hud.drawer.update_layout(Vector2(float(dims.x), float(dims.y)))
		await _redraw(hud.drawer)
		var dgr: Rect2 = Rect2(Vector2(float(dims.x) + hud.drawer.offset_left, hud.drawer.offset_top), Vector2(hud.drawer.offset_right - hud.drawer.offset_left, hud.drawer.offset_bottom - hud.drawer.offset_top))
		var last_click: Dictionary = hud.drawer._clicks[hud.drawer._clicks.size() - 1]
		var center_r: Rect2 = last_click["r"]
		var last_abs: Rect2 = Rect2(dgr.position + center_r.position, center_r.size)
		ok(dgr.position.x >= 0.0 and dgr.end.x <= float(dims.x) + 0.5 and dgr.position.y >= 0.0 and dgr.end.y <= float(dims.y) + 0.5, "drawer fits %dx%d" % [dims.x, dims.y], str(dgr))
		ok(last_abs.end.y <= float(dims.y) + 0.5 and last_abs.end.x <= float(dims.x) + 0.5 and last_click["r"].size.y >= 43.9, "last settings control on-screen at %dx%d" % [dims.x, dims.y], str(last_abs))
		# visible order buttons touch-sized and contextual (<=6)
		var vis_ord: int = 0
		var ord_ok: bool = true
		for bid in hud.order_btns.keys():
			var b = hud.order_btns[bid]
			if b.visible:
				vis_ord += 1
				if b.size.x < 44.0 or b.size.y < 44.0:
					ord_ok = false
		ok(vis_ord <= 6 and ord_ok, "contextual order bar <=6 touch buttons at %dx%d" % [dims.x, dims.y], "%d visible" % vis_ord)
		var ovr_ok: bool = true
		for c in hud.drawer._clicks:
			if c["r"].size.x < 43.9 or c["r"].size.y < 43.9:
				ovr_ok = false
		ok(ovr_ok, "drawer touch targets >=44 at %dx%d" % [dims.x, dims.y])
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
