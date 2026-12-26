extends RefCounted
## squad_ai.gd — Wave 7 P21: local squad decisions (cover switch, flank, retreat, focus fire, urban).
## Pure decision helpers are testable; automatic ticking runs for AI squads via ai.gd and for
## opted-in squads via `squad_ai.auto_enabled` + squad meta `sai_auto`.

const Data = preload("res://scripts/data.gd")

var game = null
var auto_enabled: bool = false
var events: Array = []
var _acc: float = 0.0


func setup(g) -> void:
	game = g
	reset()


func reset() -> void:
	auto_enabled = false
	events.clear()
	_acc = 0.0


func alive_frac(sq) -> float:
	if sq == null or not is_instance_valid(sq) or sq.soldiers.is_empty():
		return 0.0
	return float(sq.alive_soldier_count()) / float(sq.soldiers.size())


func avg_fear(sq) -> float:
	if sq == null or not is_instance_valid(sq):
		return 0.0
	var n: int = 0
	var s: float = 0.0
	for sd in sq.soldiers:
		if sd.alive:
			n += 1
			s += float(sd.fear)
	return s / float(maxi(1, n))


func should_retreat(sq) -> bool:
	if sq == null or not is_instance_valid(sq) or not sq.alive or sq.role != "inf":
		return false
	if bool(sq.get_meta("no_retreat", false)):
		return false
	if str(sq.order.get("type", "idle")) in ["work", "build", "garrison", "room_clear"]:
		return false
	if sq.has_meta("room_clear_b"):
		return false
	var m = sq.get("garrison")
	if m != null:
		return false
	return alive_frac(sq) <= 0.5 and avg_fear(sq) >= 0.7


func _chosen_cover_cell(sq, radius: int, away_from = null):
	var w = game.world
	var c0: Vector2i = w.cell_of(sq.position)
	var cur: float = w.cover_at(c0, true)
	var best = null
	var best_score: float = 1e12
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if dx * dx + dy * dy > radius * radius:
				continue
			var cc := Vector2i(c0.x + dx, c0.y + dy)
			if not w.in_bounds(cc.x, cc.y):
				continue
			if w.is_solid_cell(cc):
				continue
			var cov: float = w.cover_at(cc, true)
			var tp: Vector2 = w.tile_center(cc)
			var d: float = tp.distance_to(sq.position)
			if d < 24.0 or d > float(radius) * 32.0:
				continue
			var score: float = cov * 100.0 + d * 0.02
			if away_from != null:
				score -= tp.distance_to(away_from) * 0.08
			if cov > cur - 0.05 and away_from == null:
				continue
			if score < best_score:
				best_score = score
				best = cc
	if best == null:
		return null
	return best


func choose_cover(sq, radius: int = 8) -> Vector2:
	if sq == null or not is_instance_valid(sq):
		return Vector2.ZERO
	var cur: float = game.world.cover_at(game.world.cell_of(sq.position), true)
	var cc = _chosen_cover_cell(sq, radius)
	if cc == null:
		return sq.position
	var tp: Vector2 = game.world.tile_center(cc)
	var nc: float = game.world.cover_at(cc, true)
	if nc >= cur - 0.01:
		return sq.position
	return tp


func flank_waypoint(sq, target) -> Vector2:
	if sq == null or target == null:
		return sq.position
	var ang: float = (sq.position - target.position).angle()
	var side: float = 1.0
	var cross: float = (target.position - sq.position).cross(sq.position - target.position)
	if cross < 0.0:
		side = -1.0
	var wp: Vector2 = target.position + Vector2.from_angle(ang + side * deg_to_rad(75.0)) * 230.0
	var mpx: Vector2 = Data.map_px()
	wp.x = clampf(wp.x, 40.0, mpx.x - 40.0)
	wp.y = clampf(wp.y, 40.0, mpx.y - 40.0)
	return game.world.nearest_free_point(wp)


func priority_score(t, from_pos: Vector2 = Vector2.ZERO) -> float:
	if t == null or not is_instance_valid(t):
		return -1e9
	var score: float = 0.0
	if t.get("role") == null:
		var k: String = str(t.get("kind"))
		score = 800.0 if k == "hq" else 260.0
	else:
		match str(t.get("kind")):
			"at":
				score = 420.0
			"medic":
				score = 340.0
			"tank", "ifv", "howitzer", "mlrs":
				score = 140.0
			_:
				score = 60.0
	if from_pos != Vector2.ZERO:
		score -= t.position.distance_to(from_pos) * 0.04
	return score


func pick_focus(sq, targets: Array):
	var best = null
	var best_s: float = -1e9
	for t in targets:
		if t == null or not is_instance_valid(t) or not t.alive:
			continue
		if int(t.team) == int(sq.team):
			continue
		var s: float = priority_score(t, sq.position)
		if s > best_s:
			best_s = s
			best = t
	return best


func _enemies_near(sq, radius: float) -> Array:
	var out: Array = []
	for u in game.units:
		if u.alive and int(u.team) != int(sq.team) and u.position.distance_to(sq.position) <= radius:
			out.append(u)
	return out


func _nearest_enemy(sq):
	var best = null
	var bd: float = 1e12
	for u in game.units:
		if u.alive and int(u.team) != int(sq.team):
			var d: float = u.position.distance_to(sq.position)
			if d < bd:
				bd = d
				best = u
	return best


func _has_at(sq) -> bool:
	for sd in sq.soldiers:
		if sd.alive and str(sd.wclass) == "at":
			return true
	return false


func _nearest_enemy_vehicle(sq, radius: float):
	var best = null
	var bd: float = radius
	for u in game.units:
		if u.alive and int(u.team) != int(sq.team) and u.role == "veh":
			var d: float = u.position.distance_to(sq.position)
			if d < bd:
				bd = d
				best = u
	return best


func think(sq, dt: float = 0.8) -> void:
	if sq == null or not is_instance_valid(sq) or not sq.alive or sq.role != "inf":
		return
	if sq.soldiers.is_empty():
		return
	if sq.get("garrison") != null or sq.in_transport != null:
		return
	if sq.has_meta("room_clear_b"):
		return
	var ot: String = str(sq.order.get("type", "idle"))
	if ot in ["work", "build", "room_clear", "enter_ifv"]:
		return
	if should_retreat(sq):
		if not bool(sq.get_meta("sai_retreating", false)):
			var enemy = _nearest_enemy(sq)
			var cc = _chosen_cover_cell(sq, 10, enemy.position if enemy != null else null)
			var dest: Vector2 = sq.position
			if cc != null:
				dest = game.world.tile_center(cc)
			else:
				var away: Vector2 = (sq.position - (enemy.position if enemy != null else game.world.center())).normalized()
				dest = game.world.nearest_free_point(sq.position + away * 220.0)
			sq.order_move(dest, true)
			sq.set_meta("sai_retreating", true)
			events.append({"type": "retreat", "team": int(sq.team), "t": float(game.time_s)})
			if events.size() > 64:
				events.pop_front()
		return
	sq.set_meta("sai_retreating", false)
	if float(sq.get("suppress")) > 0.7 and ot in ["idle", "hold", "move"]:
		var cov_pt: Vector2 = choose_cover(sq, 7)
		if cov_pt.distance_to(sq.position) > 10.0:
			var nc: float = game.world.cover_at(game.world.cell_of(cov_pt), true)
			sq.order_move(cov_pt, true)
			events.append({"type": "cover", "team": int(sq.team), "cover": nc, "t": float(game.time_s)})
			if events.size() > 64:
				events.pop_front()
			return
	if ot == "attack" and sq.target != null and is_instance_valid(sq.target) and sq.target.get("role") != null:
		var tgt = sq.target
		var cands: Array = []
		for u in game.units:
			if u.alive and int(u.team) != int(sq.team) and u.get("role") != null and u.position.distance_to(sq.position) <= 430.0:
				cands.append(u)
		var best = pick_focus(sq, cands)
		if best != null and best != tgt and priority_score(best, sq.position) > priority_score(tgt, sq.position) + 60.0:
			sq.order_attack(best)
			events.append({"type": "focus", "team": int(sq.team), "t": float(game.time_s)})
			if events.size() > 64:
				events.pop_front()
			return
	if ot in ["idle", "hold"] and _has_at(sq):
		var ev = _nearest_enemy_vehicle(sq, 560.0)
		if ev != null and not bool(sq.get_meta("sai_flanked", false)):
			var wp = flank_waypoint(sq, ev)
			sq.order_move(wp, true)
			sq.set_meta("sai_flanked", true)
			events.append({"type": "flank", "team": int(sq.team), "t": float(game.time_s)})
			if events.size() > 64:
				events.pop_front()


func tick(dt: float) -> void:
	if not auto_enabled:
		return
	_acc += dt
	if _acc < 0.5:
		return
	var step: float = _acc
	_acc = 0.0
	for sq in game.units.duplicate():
		if not is_instance_valid(sq) or not sq.alive or sq.role != "inf":
			continue
		if int(sq.team) <= 1 and bool(sq.get_meta("sai_auto", false)):
			think(sq, step)


func stats() -> Dictionary:
	return {"auto": auto_enabled, "events": events.size()}
