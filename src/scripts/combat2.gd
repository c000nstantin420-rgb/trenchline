extends RefCounted
## combat2.gd — Wave 7 P20: house floor collapse events, civilian casualties from house damage,
## room-clear orders for infantry squads clearing garrisoned buildings.

const Data = preload("res://scripts/data.gd")

var game = null
var floors_collapsed: int = 0
var room_clears_done: int = 0
var room_exchanges: int = 0
var _acc: float = 0.0


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	floors_collapsed = 0
	room_clears_done = 0
	room_exchanges = 0
	_acc = 0.0


func on_house_floor_collapsed(b) -> void:
	floors_collapsed += 1
	game.bus.emit("house_floor_collapsed", {"pos": b.position, "floors": int(b.floors)})
	if game.civilians != null and game.civilians.has_method("register_house_collapse"):
		game.civilians.register_house_collapse(b)


func order_room_clear(sq, b) -> bool:
	if sq == null or not is_instance_valid(sq) or not sq.alive or str(sq.role) != "inf":
		return false
	if b == null or not is_instance_valid(b) or not b.alive or str(b.kind) != "house":
		return false
	sq._clear_order()
	sq.order_move(b.position, true)
	sq.set_meta("room_clear_b", b)
	sq.set_meta("room_clear_cd", 0.0)
	game.bus.emit("room_clear_ordered", {"team": int(sq.team), "pos": b.position})
	return true


func _defenders(b, team: int) -> Array:
	var out: Array = []
	for u in b.garrison:
		if is_instance_valid(u) and u.alive and int(u.team) != team:
			out.append(u)
	return out


func tick(dt: float) -> void:
	_acc += dt
	if _acc < 0.2:
		return
	var step: float = _acc
	_acc = 0.0
	for sq in game.units.duplicate():
		if not is_instance_valid(sq) or not sq.alive or str(sq.role) != "inf":
			continue
		if not sq.has_meta("room_clear_b"):
			continue
		var b = sq.get_meta("room_clear_b", null)
		if b == null or not is_instance_valid(b) or not b.alive:
			sq.remove_meta("room_clear_b")
			continue
		var reach: float = maxf(float(b.w), float(b.h)) * 16.0 + 110.0
		if sq.position.distance_to(b.position) > reach:
			continue
		var cd: float = float(sq.get_meta("room_clear_cd", 0.0)) - step
		if cd > 0.0:
			sq.set_meta("room_clear_cd", cd)
			continue
		sq.set_meta("room_clear_cd", 0.35)
		var defs: Array = _defenders(b, int(sq.team))
		if defs.is_empty():
			var old_team: int = int(b.team)
			b.team = int(sq.team)
			b.capture = 0.0
			b.cap_team = -1
			b.refresh_team_tex()
			sq.remove_meta("room_clear_b")
			sq.order_hold()
			room_clears_done += 1
			game.bus.emit("room_cleared", {"team": int(sq.team), "pos": b.position, "old_team": old_team})
			if int(sq.team) == 0:
				game.notify("Building cleared — occupied", Color(0.7, 0.95, 0.75))
			continue
		room_exchanges += 1
		var d = defs[0]
		# room-to-room fighting: defenders take attrition, attackers may lose a soldier
		d.take_damage(400.0, 25.0, b.position, "inside", game)
		if game._rng.randf() < 0.25 and sq.alive_soldier_count() > 2:
			for s in sq.soldiers:
				if s.alive:
					s.alive = false
					s.hp = 0.0
					sq.on_soldier_died(s)
					break
		game.bus.emit("room_clear_exchange", {"team": int(sq.team), "pos": b.position})


func stats() -> Dictionary:
	return {"floors_collapsed": floors_collapsed, "room_clears": room_clears_done, "room_exchanges": room_exchanges}
