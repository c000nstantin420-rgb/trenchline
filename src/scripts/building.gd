extends Node2D
## Building.gd — capturable/garrisonable structures with local supply stock.

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")
const TS := 32

var world = null
var kind: String = "house"
var team: int = -1
var cx: int = 0
var cy: int = 0
var w: int = 2
var h: int = 2
var idx: int = 0
var town_id: int = -1
var def: Dictionary = {}

var hp: float = 100.0
var max_hp: float = 100.0
var stock_fuel: float = 0.0
var stock_ammo: float = 0.0
var cap_fuel: float = 0.0
var cap_ammo: float = 0.0
var source: bool = false
var linked: bool = false
var capture: float = 0.0
var cap_team: int = -1
var garrison: Array = []

var sprite: Sprite2D = null
var alive: bool = true
var state: String = "intact"   # intact | damaged (<60% hp) | ruined
var floors_max: int = 1
var floors: int = 1
var rooms: int = 1


func setup(w) -> void:
	world = w
	def = Data.BUILDINGS[kind]
	w = int(def["w"])
	h = int(def["h"])
	max_hp = float(def["hp"])
	hp = max_hp
	state = "intact"
	if kind == "house":
		floors_max = 2
		floors = 2
		rooms = 2
	else:
		floors_max = 1
		floors = 1
		rooms = 1
	cap_fuel = float(def.get("fuel_cap", 0.0))
	cap_ammo = float(def.get("ammo_cap", 0.0))
	source = bool(def.get("source", false))
	stock_fuel = cap_fuel * (1.0 if source else 0.0)
	stock_ammo = cap_ammo * (1.0 if source else 0.0)
	position = Vector2((float(cx) + float(w) * 0.5) * float(TS), (float(cy) + float(h) * 0.5) * float(TS))
	z_index = 3
	sprite = Sprite2D.new()
	sprite.texture = Art.building_tex(kind, team)
	sprite.position = Vector2.ZERO
	add_child(sprite)


func display_name() -> String:
	var base: String = str(def.get("name", kind))
	if kind == "house":
		return "Town " + ("Building" if team >= 0 else "Building")
	return base


func refresh_team_tex() -> void:
	if sprite != null:
		sprite.texture = Art.building_tex(kind, team)
	queue_redraw()


func rect() -> Rect2:
	var size := Vector2(float(w * TS), float(h * TS))
	return Rect2(position - size * 0.5, size)


func center() -> Vector2:
	return position


func dist_to(p: Vector2) -> float:
	return maxf(0.0, (p - position).length() - maxf(float(w), float(h)) * float(TS) * 0.5)


func has_stock() -> bool:
	return stock_fuel > 0.5 or stock_ammo > 0.5


func take_stock(need_f: float, need_a: float) -> Vector2:
	var gf: float = minf(need_f, stock_fuel)
	var ga: float = minf(need_a, stock_ammo)
	stock_fuel -= gf
	stock_ammo -= ga
	return Vector2(gf, ga)


func floor_of(u) -> int:
	if floors <= 0:
		return 0
	var idx: int = garrison.find(u)
	if idx < 0:
		return 0
	return (idx % maxi(1, floors)) + 1


func take_damage(dmg: float, game) -> void:
	if not alive:
		return
	if kind == "house" and floors > 0:
		if dmg >= 55.0 and floors > 1:
			floors -= 1
			hp = minf(hp, max_hp * 0.55)
			if hp < max_hp * 0.6:
				state = "damaged"
			if game != null and game.combat2 != null:
				game.combat2.on_house_floor_collapsed(self)
			queue_redraw()
			if dmg > 1.0 and garrison.size() > 0:
				for u in garrison.duplicate():
					if is_instance_valid(u):
						u.take_damage(dmg * 0.3, 20.0, center(), "inside", game)
			return
		if dmg >= 55.0 and floors == 1:
			floors = 0
			if game != null and game.combat2 != null:
				game.combat2.on_house_floor_collapsed(self)
		elif dmg < 55.0:
			dmg *= 0.7
	hp -= dmg
	if alive and hp < max_hp * 0.6:
		state = "damaged"
	queue_redraw()
	# damage leaks into the garrison
	if dmg > 1.0 and garrison.size() > 0:
		for u in garrison.duplicate():
			if is_instance_valid(u):
				u.take_damage(dmg * 0.3, 20.0, center(), "inside", game)
	if hp <= 0.0:
		hp = 0.0
		alive = false
		state = "ruined"
		game.on_building_destroyed(self)


func add_garrison(u) -> void:
	if not garrison.has(u):
		garrison.append(u)


func remove_garrison(u) -> void:
	garrison.erase(u)


func _draw() -> void:
	if not alive:
		return
	if hp < max_hp - 0.5:
		var bw: float = float(w * TS) - 14.0
		var bx: float = -bw * 0.5
		var by: float = -float(h * TS) * 0.5 - 9.0
		draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, 6.0), Color(0.05, 0.06, 0.07, 0.85))
		var frac: float = clampf(hp / max_hp, 0.0, 1.0)
		var col: Color = Color(0.35, 0.85, 0.45) if frac > 0.5 else (Color(0.95, 0.75, 0.25) if frac > 0.25 else Color(0.95, 0.35, 0.3))
		draw_rect(Rect2(bx, by, bw * frac, 4.0), col)
	if cap_team >= 0 and capture > 0.5 and float(def.get("capture", 0.0)) > 0.0:
		var total: float = float(def.get("capture", 1.0))
		var frac2: float = clampf(capture / total, 0.0, 1.0)
		var bw2: float = float(w * TS) - 24.0
		var bx2: float = -bw2 * 0.5
		var by2: float = -float(h * TS) * 0.5 - 16.0
		draw_rect(Rect2(bx2 - 1.0, by2 - 1.0, bw2 + 2.0, 5.0), Color(0.05, 0.06, 0.07, 0.85))
		draw_rect(Rect2(bx2, by2, bw2 * frac2, 3.0), Data.TEAM_COLORS[cap_team])