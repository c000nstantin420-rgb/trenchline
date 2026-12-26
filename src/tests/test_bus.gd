extends SceneTree
## EventBus + module host contract (frozen in Wave 0).
const Data = preload("res://scripts/data.gd")


class DummyMod:
	extends RefCounted
	var ticks: int = 0
	var game = null
	var events: Array = []

	func setup(g) -> void:
		game = g
		g.bus.on("unit_died", _on_unit_died)

	func tick(dt: float) -> void:
		ticks += 1

	func _on_unit_died(p: Dictionary) -> void:
		events.append(p)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Data.set_map("valley")
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var passed: int = 0
	var failed: int = 0
	if game.bus != null:
		passed += 1
	else:
		failed += 1
		print("FAIL  game.bus exists")
	# bus delivery + payload
	var seen: Array = []
	var cb := func(p): seen.append(p)
	game.bus.on("test_event", cb)
	var n: int = game.bus.emit("test_event", {"x": 1})
	if n == 1 and seen.size() == 1 and str(seen[0].get("event", "")) == "test_event" and int(seen[0].get("x", 0)) == 1:
		passed += 1
	else:
		failed += 1
		print("FAIL  event delivered with payload", str(seen))
	game.bus.off("test_event", cb)
	game.bus.emit("test_event", {"x": 2})
	if seen.size() == 1:
		passed += 1
	else:
		failed += 1
		print("FAIL  off() removes subscriber")
	# module host: register + tick order + setup calls
	var d := DummyMod.new()
	game.register_mod("dummy", d)
	game._tick_mods(0.016)
	game._tick_mods(0.016)
	if d.ticks == 2 and d.game == game and game.mod_order.has("dummy"):
		passed += 1
	else:
		failed += 1
		print("FAIL  module tick/setup contract", "ticks=%d" % d.ticks)
	game.bus.emit("unit_died", {"unit": 42})
	if d.events.size() == 1 and int(d.events[0].get("unit", 0)) == 42:
		passed += 1
	else:
		failed += 1
		print("FAIL  module subscribed via bus in setup()", str(d.events))
	# sim_step drives registered modules
	var before: int = d.ticks
	game.manual_sim = true
	game.sim_step(1.0 / 30.0)
	if d.ticks > before:
		passed += 1
	else:
		failed += 1
		print("FAIL  sim_step calls module ticks")
	# default game registers at least the bus & empty mod contract without error
	if game.mods.has("dummy"):
		passed += 1
	else:
		failed += 1
		print("FAIL  mods dict retains module")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
