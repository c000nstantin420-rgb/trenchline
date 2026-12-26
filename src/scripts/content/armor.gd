extends RefCounted
## Wave 7 P20: armour angles, ammunition types (AP / HEAT / HE), penetration model.
## `armor_pen` is pure so tests and duel_matrix can evaluate matchups directly.

const ZONE_FACTOR := {"front": 1.0, "side": 1.35, "rear": 1.8}
const HEAT_AP := 110.0
const HEAT_DMG_MULT := 0.95
const HEAT_ERA_MULT := 0.55
const HE_AP_CAP := 30.0
const HE_DMG_MULT := 0.85
const AMMO_MODES := ["ap", "heat", "he"]


static func hit_zone(target, from_pos: Vector2) -> String:
	if target == null:
		return "front"
	var dir: Vector2 = from_pos - target.position
	if dir.length() < 0.01:
		return "front"
	dir = dir.normalized()
	var facing: Vector2 = Vector2.from_angle(float(target.heading))
	var dot: float = dir.dot(facing)
	if dot >= 0.707:
		return "front"
	if dot <= -0.5:
		return "rear"
	return "side"


static func armor_value(target, zone: String) -> float:
	var d: Dictionary = {}
	if target != null and target.get("def") != null:
		d = target.def
	var af: float = float(d.get("armor_f", 0.0))
	var asd: float = float(d.get("armor_s", af))
	var ar: float = float(d.get("armor_r", asd))
	if zone == "front":
		return af
	if zone == "rear":
		return ar
	return asd


static func armor_pen(dmg: float, ap: float, armor: float, zone: String = "front", ammo: String = "ap", era: int = 0) -> Dictionary:
	var ammo_k: String = ammo if ammo in ["ap", "heat", "he"] else "ap"
	var zf: float = float(ZONE_FACTOR.get(zone, 1.0))
	var out: Dictionary = {"dmg": 0.0, "pen": false, "zone": zone, "ammo": ammo_k, "era_used": false, "ratio": 0.0}
	if armor <= 0.0:
		out["pen"] = true
		out["dmg"] = dmg * zf * (HEAT_DMG_MULT if ammo_k == "heat" else 1.0)
		return out
	var ap_eff: float = ap
	var dmg_m: float = 1.0
	if ammo_k == "heat":
		ap_eff = HEAT_AP
		dmg_m = HEAT_DMG_MULT
		if era > 0:
			dmg_m *= HEAT_ERA_MULT
			out["era_used"] = true
	elif ammo_k == "he":
		ap_eff = minf(ap, HE_AP_CAP)
		dmg_m = HE_DMG_MULT
	if ap_eff < armor * 0.3:
		out["dmg"] = 0.0
		out["pen"] = false
		return out
	var ratio: float = clampf(ap_eff / armor, 0.25, 1.5)
	out["pen"] = true
	out["ratio"] = ratio
	out["dmg"] = dmg * dmg_m * ratio * zf
	return out
