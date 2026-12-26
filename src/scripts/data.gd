extends RefCounted
## Data.gd — static definitions for Trenchline (all balance numbers live here).

const MapDefs = preload("res://scripts/mapdefs.gd")

const TS := 32
const SEED := 2027
# Runtime map dimensions (changed by set_map when a map is selected/generated).
static var MAPW: int = 512
static var MAPH: int = 384
static var MAP_PX: float = 16384.0

# --- ground ids
const G_GRASS := 0
const G_FIELD := 1
const G_FOREST := 2
const G_TOWN := 3
const G_ROAD := 4
const G_WATER := 5
const G_MUD := 6
const G_FOREST_DENSE := 7   # Wave 2: dense forest — impassable for vehicles, passable after burning

const G_COST := [1.0, 1.05, 1.85, 1.12, 0.68, 0.0, 1.45, 2.2]   # path cost weight
const G_MOVE := [1.0, 1.0, 0.55, 1.0, 1.25, 0.0, 0.72, 0.38]     # actual speed multiplier
const G_COVER := [1.0, 0.92, 0.65, 0.72, 1.0, 1.0, 1.0, 0.58]    # incoming direct dmg mult (inf)
const LIGHT_FOREST_CONCEAL := 0.5   # visibility multiplier for vehicles in light forest
const FIRE_SPREAD_DT := 2.5         # seconds per spread step
const FIRE_DUR := {"dense": 42.0, "forest": 30.0, "field": 16.0, "grass": 14.0}
const FIRE_DPS := 6.0
const CRATER_RADIUS_CAP := 44.0
const COLD_FUEL_MULT := 1.2
const HOT_FIRE_MULT := 1.3
const COLD_FIRE_MULT := 0.75
const HILL_VISION_BASE := 1.25
const HILL_VISION_STEP := 0.05
const HILL_SNIPER_BASE := 1.20
const HILL_SNIPER_STEP := 0.05
const HILL_SPEED := 0.90
const ELEV_MAX := 4
const ELEV_UNIT := 0.34
const TOWN_VEH_SPEED := 0.72
const TOWN_INF_DMG := 1.15
const TOWN_BLAST_MULT := 0.80
const GARRISON_RANGE := 1.15
const FOREST_SNEAK_SEE := 130.0
const DRONE_FOREST_DETECT := 200.0

# --- individual soldier simulation
const SOLDIER_HP := 56.0
const SOLDIER_RADIUS := 6.0
const GRENADE_DMG := 72.0
const GRENADE_AP := 12.0
const GRENADE_BLAST := 68.0
const GRENADE_RANGE := 150.0
const GRENADE_CD := 16.0
const GRENADE_STOCK_COST := 4.0
const SOLDIER_WEAPONS := {
	"rifle": {"name": "Rifle", "range": 230.0, "dmg": 7.0, "ap": 1.0, "rof": 1.3, "kind": "bullet", "sound": "rifle", "aim": 0.55},
	"saw": {"name": "SAW", "range": 260.0, "dmg": 5.2, "ap": 2.0, "rof": 5.5, "kind": "bullet", "sound": "mg", "aim": 0.35},
	"smg": {"name": "SMG", "range": 170.0, "dmg": 4.2, "ap": 1.0, "rof": 4.5, "kind": "bullet", "sound": "mg", "aim": 0.3},
	"sniper": {"name": "Sniper rifle", "range": 560.0, "dmg": 44.0, "ap": 12.0, "rof": 0.28, "kind": "bullet", "sound": "rifle", "aim": 1.1},
	"at": {"name": "AT4", "range": 430.0, "dmg": 125.0, "ap": 85.0, "rof": 0.15, "kind": "atgm", "travel": 520.0, "blast": 40.0, "aim": 0.9},
	"spotter": {"name": "Carbine", "range": 180.0, "dmg": 3.5, "ap": 1.0, "rof": 1.0, "kind": "bullet", "sound": "rifle", "aim": 0.45},
	"medic": {"name": "SMG", "range": 170.0, "dmg": 4.4, "ap": 1.0, "rof": 4.5, "kind": "bullet", "sound": "mg", "aim": 0.3},
	"manpads": {"name": "MANPADS", "range": 620.0, "dmg": 95.0, "ap": 40.0, "rof": 0.4, "kind": "bullet", "sound": "mg", "aim": 0.8, "aa_only": true},
}
# per squad kind: list of [weapon class, rounds carried, grenades]
const INF_COMP := {
	"rifle": [["rifle", 70, 2], ["rifle", 70, 2], ["rifle", 70, 2], ["rifle", 70, 2], ["saw", 130, 1]],
	"engineer": [["smg", 70, 2], ["smg", 70, 2], ["smg", 70, 2], ["rifle", 70, 2]],
	"sniper": [["sniper", 16, 0], ["spotter", 45, 1]],
	"at": [["at", 4, 0], ["at", 4, 0], ["rifle", 70, 1], ["rifle", 70, 1]],
	"medic": [["medic", 80, 2], ["medic", 80, 2], ["smg", 70, 1]],
	"manpads": [["manpads", 6, 0], ["manpads", 6, 0], ["rifle", 45, 1]],
}


# --- struct layer
const S_NONE := 0
const S_TRENCH := 1
const S_BRIDGE := 2
const S_RAIL := 3
const S_PONTOON := 4

# --- teams
const NATO := 0
const OPFOR := 1
const CAP := 4000.0

const TEAM_COLORS := [Color(0.36, 0.82, 1.0), Color(1.0, 0.42, 0.32)]

# --- tunables
const CAPTURE_RADIUS := 96.0
const SUPPLY_RADIUS := 300.0
const TRUCK_AURA := 260.0
const POOL_KEYS := ["fuel", "ammo", "men", "cash", "research", "food"]
const POOL_START := [
	{"fuel": 1400.0, "ammo": 1800.0, "men": 500.0, "cash": 550.0, "research": 0.0, "food": 450.0},
	{"fuel": 1400.0, "ammo": 1800.0, "men": 500.0, "cash": 550.0, "research": 0.0, "food": 450.0},
]
# --- Wave 8: Giant Front campaign tuning
const GIANT_QUIET := 120.0
const GIANT_ESC_STEP := 90.0
const GIANT_POWER_FIRST := 150.0
const GIANT_POWER_WARN := 25.0
const GIANT_POWER_INTERVAL := 140.0
const GIANT_CAPITALS_NEEDED := 2
const GIANT_RESERVE_MEN := 140.0
const GIANT_PRESTIGE := 25.0
const TRUCK_CARGO := 300.0
const TRUCK_LOAD_RATE := 80.0
const DEPOT_FILL_RATE := 40.0
const UNIT_RESUPPLY_RATE := 20.0
const UNIT_CAP := 60
const DETECT_RANGE := 120.0
const DRONE_DETECT_RANGE := 430.0
const SNIPER_REVEAL := 5.0
const VP_WIN := 100.0
const ZONE_CAPTURE_TIME := 4.0
const ZONE_VP_RATE := 0.12
const ZONE_KEY_VP_RATE := 0.2
const ZONE_CAPTURE_BONUS := 3.0
const BRIDGE_HP := 170.0
const MINE_DMG := 95.0
const MINE_AP := 75.0
const MINE_BLAST := 28.0
const PONTOON_TTL := 120.0
const WHEEL_MUD := 0.6
const WHEEL_HILL := 0.75
const CLIMB_MAX_DIFF := 2
const TRACK_HIT_CHANCE := 0.2
const IMMOB_TIME := 30.0
const AI_NAMES := ["Easy", "Normal", "Hard"]
static var AI_LEVEL: int = 1
const MAPS := ["giant", "valley", "river", "city"]
const MAP_NAMES := ["GIANT FRONT", "VALLEY", "RIVER", "CITY"]
const MODES := ["giant", "skirmish", "mission_river", "mission_town", "mission_stand"]
const MODE_NAMES := ["GIANT FRONT", "SKIRMISH", "MISSION: CROSSING", "MISSION: ALDENHOF", "MISSION: LAST STAND"]
const MODE_MAPS := ["giant", "valley", "river", "city", "valley"]
static var MAP_ID: String = "giant"
static var MAP_SEED: int = 0
static var MODE: String = "giant"
static var PENDING_SAVE: String = ""
static var START_RES: int = 1
static var CAP_SET: int = 60
static var RES_SCALE: float = 1.0


static func unit_cap() -> int:
	return int(CAP_SET)


static func set_map(id: String) -> void:
	var key: String = id if MapDefs.MAPS.has(id) else "valley"
	MAP_ID = key
	var m: Dictionary = MapDefs.MAPS[key]
	MAPW = int(m["w"])
	MAPH = int(m["h"])
	MAP_PX = float(MAPW * TS)


static func map_px() -> Vector2:
	return Vector2(float(MAPW * TS), float(MAPH * TS))


static func map_center() -> Vector2:
	return map_px() * 0.5


static func mine_detect(kind: String, role: String) -> float:
	if kind == "engineer":
		return 78.0
	if role == "air":
		return 66.0
	if role == "inf":
		return 48.0
	return 36.0
const MOBILITY := {"tank": "track", "ifv": "track", "truck": "wheel", "howitzer": "wheel", "mlrs": "wheel", "aa": "wheel"}

const UNITS := {
	"rifle": {
		"name": "Rifle Squad", "role": "inf", "hp": 100.0, "armor_f": 0.0, "armor_s": 0.0,
		"speed": 56.0, "radius": 15.0, "vision": 280.0, "fuel": 0.0, "ammo": 30.0,
		"cost": {"fuel": 40.0, "ammo": 60.0, "men": 80.0}, "time": 12.0,
		"squadsize": 6, "build": true, "canbuild": true,
		"desc": "Six riflemen. Captures buildings, garrisons, digs trenches.",
		"weapons": [
			{"name": "Rifle", "range": 230.0, "dmg": 6.0, "ap": 1.0, "rof": 1.6, "cost": 0.5, "kind": "bullet", "travel": 0.0, "blast": 0.0},
			{"name": "AT4", "range": 250.0, "dmg": 70.0, "ap": 60.0, "rof": 0.12, "cost": 3.0, "kind": "shell", "travel": 520.0, "blast": 20.0},
		],
	},
	"engineer": {
		"name": "Engineer Squad", "role": "inf", "hp": 80.0, "armor_f": 0.0, "armor_s": 0.0,
		"speed": 56.0, "radius": 15.0, "vision": 240.0, "fuel": 0.0, "ammo": 20.0,
		"cost": {"fuel": 30.0, "ammo": 70.0, "men": 60.0}, "time": 11.0,
		"squadsize": 4, "build": true, "canbuild": true,
		"desc": "Digs trenches, lays rail, builds bridges, depots and bunkers.",
		"weapons": [
			{"name": "Rifle", "range": 200.0, "dmg": 4.0, "ap": 1.0, "rof": 1.4, "cost": 0.5, "kind": "bullet", "travel": 0.0, "blast": 0.0},
		],
	},
	"medic": {
		"name": "Field Medic Team", "role": "inf", "hp": 80.0, "armor_f": 0.0, "armor_s": 0.0,
		"speed": 60.0, "radius": 15.0, "vision": 260.0, "fuel": 0.0, "ammo": 20.0,
		"cost": {"fuel": 25.0, "ammo": 30.0, "men": 30.0, "cash": 20.0}, "time": 7.0,
		"squadsize": 3, "build": true, "canbuild": false,
		"desc": "Stops bleeding and patches wounded soldiers nearby. Carry a white cross.",
		"weapons": [
			{"name": "SMG", "range": 170.0, "dmg": 4.4, "ap": 1.0, "rof": 4.5, "cost": 0.3, "kind": "bullet", "travel": 0.0, "blast": 0.0},
		],
	},
	"at": {
		"name": "AT Team", "role": "inf", "hp": 70.0, "armor_f": 0.0, "armor_s": 0.0,
		"speed": 50.0, "radius": 15.0, "vision": 280.0, "fuel": 0.0, "ammo": 12.0,
		"cost": {"fuel": 40.0, "ammo": 120.0, "men": 60.0}, "time": 14.0,
		"squadsize": 4, "build": true, "canbuild": false, "stealth": true,
		"desc": "Anti-tank guided missile team. Concealed in cover; long reach, deadly against armor.",
		"weapons": [
			{"name": "ATGM", "range": 420.0, "dmg": 95.0, "ap": 80.0, "rof": 0.14, "cost": 3.0, "kind": "atgm", "travel": 600.0, "blast": 12.0},
		],
	},
	"sniper": {
		"name": "Sniper Team", "role": "inf", "hp": 60.0, "armor_f": 0.0, "armor_s": 0.0,
		"speed": 52.0, "radius": 13.0, "vision": 340.0, "fuel": 0.0, "ammo": 14.0,
		"cost": {"fuel": 30.0, "ammo": 90.0, "men": 40.0}, "time": 14.0,
		"squadsize": 2, "build": true, "canbuild": false, "stealth": true,
		"desc": "Two-man sniper team. Concealed in cover until it fires or an enemy comes close. Long-range precision fire kills infantry.",
		"weapons": [
			{"name": "Sniper", "range": 560.0, "dmg": 44.0, "ap": 12.0, "rof": 0.28, "cost": 2.0, "kind": "bullet", "travel": 0.0, "blast": 0.0},
		],
	},
	"tank": {
		"name": "MBT", "role": "veh", "hp": 420.0, "armor_f": 80.0, "armor_s": 35.0, "armor_r": 30.0, "era": 1,
		"speed": 86.0, "radius": 22.0, "vision": 320.0, "fuel": 120.0, "ammo": 24.0, "burn": 0.5,
		"cost": {"fuel": 280.0, "ammo": 350.0, "men": 90.0}, "time": 30.0,
		"squadsize": 0, "build": true, "canbuild": false, "turret_speed": 1.6,
		"desc": "Main battle tank. Packed frontal armor, thirsty for fuel.",
		"weapons": [
			{"name": "120mm", "range": 430.0, "dmg": 115.0, "ap": 95.0, "rof": 0.18, "cost": 4.0, "kind": "shell", "travel": 900.0, "blast": 26.0},
			{"name": "Coax", "range": 230.0, "dmg": 5.0, "ap": 1.0, "rof": 4.0, "cost": 0.15, "kind": "bullet", "travel": 0.0, "blast": 0.0},
		],
	},
	"ifv": {
		"name": "IFV", "role": "veh", "hp": 200.0, "armor_f": 25.0, "armor_s": 12.0,
		"speed": 112.0, "radius": 20.0, "vision": 340.0, "fuel": 80.0, "ammo": 30.0, "burn": 0.32,
		"cost": {"fuel": 160.0, "ammo": 180.0, "men": 60.0}, "time": 21.0,
		"squadsize": 0, "build": true, "canbuild": false, "turret_speed": 2.4, "transport": 1,
		"desc": "Fast infantry fighting vehicle. Autocannon, ATGM, carries a squad.",
		"weapons": [
			{"name": "25mm", "range": 300.0, "dmg": 11.0, "ap": 20.0, "rof": 4.5, "cost": 1.0, "kind": "bullet", "travel": 0.0, "blast": 0.0},
			{"name": "ATGM", "range": 380.0, "dmg": 80.0, "ap": 70.0, "rof": 0.1, "cost": 4.0, "kind": "atgm", "travel": 600.0, "blast": 12.0},
		],
	},
	"truck": {
		"name": "Supply Truck", "role": "veh", "hp": 90.0, "armor_f": 6.0, "armor_s": 4.0,
		"speed": 98.0, "radius": 20.0, "vision": 280.0, "fuel": 90.0, "ammo": 0.0, "burn": 0.35,
		"cost": {"fuel": 120.0, "ammo": 100.0, "men": 40.0}, "time": 16.0,
		"squadsize": 0, "build": true, "canbuild": false, "cargo": 300.0,
		"desc": "Hauls 300 supply. Right-click a depot to set up an automatic shuttle route.",
		"weapons": [],
	},
	"jammer": {
		"name": "EW Jammer", "role": "veh", "hp": 190.0, "armor_f": 5.0, "armor_s": 4.0,
		"speed": 74.0, "radius": 18.0, "vision": 320.0, "fuel": 110.0, "ammo": 0.0, "burn": 0.3,
		"cost": {"fuel": 70.0, "ammo": 0.0, "men": 1.0, "cash": 260.0}, "time": 11.0,
		"squadsize": 0, "build": true, "canbuild": false, "tech": "signal_jam",
		"desc": "Mobile radio jammer (720 px bubble). Blocks enemy comms; fibre links resist it. Needs Signal Jamming tech.",
		"weapons": [],
	},
	"howitzer": {
		"name": "Howitzer", "role": "arty", "hp": 160.0, "armor_f": 8.0, "armor_s": 6.0,
		"speed": 34.0, "radius": 22.0, "vision": 240.0, "fuel": 60.0, "ammo": 20.0, "burn": 0.18,
		"cost": {"fuel": 180.0, "ammo": 250.0, "men": 50.0}, "time": 26.0,
		"squadsize": 0, "build": true, "canbuild": false, "turret_speed": 0.6,
		"desc": "155mm indirect fire. Needs a spotter (any friendly unit or drone) with eyes on target.",
		"weapons": [
			{"name": "155mm", "range": 2600.0, "min_range": 420.0, "dmg": 150.0, "ap": 40.0, "rof": 0.05, "cost": 5.0, "kind": "arty", "travel": 520.0, "blast": 90.0},
		],
	},
	"mlrs": {
		"name": "MLRS", "role": "arty", "hp": 180.0, "armor_f": 10.0, "armor_s": 8.0,
		"speed": 74.0, "radius": 22.0, "vision": 260.0, "fuel": 90.0, "ammo": 12.0, "burn": 0.3,
		"cost": {"fuel": 280.0, "ammo": 350.0, "men": 50.0}, "time": 34.0,
		"squadsize": 0, "build": true, "canbuild": false, "turret_speed": 0.8,
		"desc": "Rocket artillery. Six-rocket salvo wipes out anything in the open.",
		"weapons": [
			{"name": "Rockets", "range": 3000.0, "min_range": 600.0, "dmg": 65.0, "ap": 35.0, "rof": 0.022, "cost": 10.0, "kind": "arty", "travel": 620.0, "blast": 75.0, "salvo": 6, "salvo_delay": 0.14, "salvo_spread": 55.0},
		],
	},
	"mortar": {
		"name": "Mortar Team", "role": "arty", "hp": 70.0, "armor_f": 0.0, "armor_s": 0.0,
		"speed": 40.0, "radius": 14.0, "vision": 260.0, "fuel": 0.0, "ammo": 24.0, "burn": 0.0,
		"cost": {"fuel": 60.0, "ammo": 90.0, "men": 30.0}, "time": 13.0,
		"squadsize": 0, "build": true, "canbuild": false, "turret_speed": 3.2,
		"desc": "81mm indirect fire team. Short range, cheap, needs a spotter.",
		"weapons": [
			{"name": "81mm", "range": 760.0, "min_range": 130.0, "dmg": 52.0, "ap": 14.0, "rof": 0.12, "cost": 3.0, "kind": "arty", "travel": 420.0, "blast": 46.0},
		],
	},
	"manpads": {
		"name": "MANPADS Team", "role": "inf", "hp": 70.0, "armor_f": 0.0, "armor_s": 0.0,
		"speed": 50.0, "radius": 14.0, "vision": 400.0, "fuel": 0.0, "ammo": 12.0,
		"cost": {"fuel": 35.0, "ammo": 60.0, "men": 45.0}, "time": 10.0,
		"squadsize": 3, "build": true, "canbuild": true,
		"desc": "Three-man air-defence team. MANPADS lock only onto aircraft; cannot engage ground targets.",
		"weapons": [],
	},
	"heli_atk": {
		"name": "Attack Helicopter", "role": "air", "hp": 240.0, "armor_f": 6.0, "armor_s": 4.0,
		"speed": 250.0, "radius": 26.0, "vision": 520.0, "fuel": 100.0, "ammo": 24.0,
		"cost": {"fuel": 70.0, "ammo": 80.0, "cash": 180.0}, "time": 18.0,
		"squadsize": 0, "build": true, "canbuild": false, "airfield": true,
		"desc": "Rocket/missile helicopter. Strikes ground targets with warning; parks at Airfield.",
		"weapons": [],
	},
	"heli_transport": {
		"name": "Transport Helicopter", "role": "air", "hp": 190.0, "armor_f": 4.0, "armor_s": 3.0,
		"speed": 240.0, "radius": 26.0, "vision": 380.0, "fuel": 90.0, "ammo": 0.0,
		"cost": {"fuel": 55.0, "ammo": 30.0, "cash": 140.0}, "time": 15.0,
		"squadsize": 0, "build": true, "canbuild": false, "airfield": true,
		"desc": "Lifts up to 8 infantry (airmobile drop) or evacs wounded squads from the field.",
		"weapons": [],
	},
	"jet_strike": {
		"name": "Strike Jet", "role": "air", "hp": 160.0, "armor_f": 5.0, "armor_s": 4.0,
		"speed": 560.0, "radius": 30.0, "vision": 320.0, "fuel": 120.0, "ammo": 20.0,
		"cost": {"fuel": 100.0, "ammo": 120.0, "cash": 240.0}, "time": 22.0,
		"tech": "air_superiority", "squadsize": 0, "build": true, "canbuild": false, "airfield": true,
		"desc": "One-pass strike fighter / CAP. Requires Air Superiority tech, Airfield and crew.",
		"weapons": [],
	},
	"recon": {
		"name": "Recon Drone", "role": "air", "hp": 25.0, "armor_f": 0.0, "armor_s": 0.0,
		"speed": 150.0, "radius": 10.0, "vision": 560.0, "fuel": 0.0, "ammo": 0.0, "battery": 55.0,
		"cost": {"fuel": 30.0, "ammo": 70.0, "men": 0.0}, "time": 6.0,
		"squadsize": 0, "build": true, "canbuild": false,
		"desc": "Quadcopter spotter. Huge vision, 55 s battery — feeds artillery.",
		"weapons": [],
	},
	"fpv": {
		"name": "FPV Strike", "role": "air", "hp": 20.0, "armor_f": 0.0, "armor_s": 0.0,
		"speed": 185.0, "radius": 8.0, "vision": 200.0, "fuel": 0.0, "ammo": 0.0, "battery": 35.0,
		"cost": {"fuel": 40.0, "ammo": 60.0, "men": 0.0}, "time": 5.0,
		"squadsize": 0, "build": true, "canbuild": false,
		"desc": "Kamikaze drone. Send it at a vehicle — one big boom.",
		"weapons": [
			{"name": "Warhead", "range": 24.0, "dmg": 110.0, "ap": 70.0, "rof": 99.0, "cost": 0.0, "kind": "kamikaze", "blast": 55.0},
		],
	},
	"aa": {
		"name": "AA Truck", "role": "veh", "hp": 140.0, "armor_f": 10.0, "armor_s": 6.0,
		"speed": 96.0, "radius": 20.0, "vision": 380.0, "fuel": 70.0, "ammo": 40.0, "burn": 0.3,
		"cost": {"fuel": 160.0, "ammo": 200.0, "men": 50.0}, "time": 20.0,
		"squadsize": 0, "build": true, "canbuild": false, "turret_speed": 3.0,
		"desc": "Twin 30mm anti-air gun. Shreds drones, cannot hit ground.",
		"weapons": [
			{"name": "30mm AA", "range": 400.0, "dmg": 28.0, "ap": 5.0, "rof": 5.0, "cost": 1.0, "kind": "bullet", "travel": 0.0, "blast": 0.0, "aa_only": true},
		],
	},
}

const BUILD_TABS := [
	["Infantry", ["rifle", "sniper", "engineer", "at", "medic", "manpads"]],
	["Armor", ["tank", "ifv", "aa"]],
	["Support", ["mortar", "howitzer", "mlrs", "recon", "fpv", "jammer"]],
	["Logistics", ["truck"]],
	["Air", ["heli_atk", "heli_transport", "jet_strike"]],
]

const BUILDINGS := {
	"hq": {
		"name": "HQ", "w": 4, "h": 4, "hp": 2600.0, "vision": 440.0,
		"fuel_cap": 2000.0, "ammo_cap": 2000.0, "source": true, "capture": 24.0,
		"income": {"fuel": 1.4, "ammo": 2.2, "men": 1.5, "cash": 0.8},
		"cost": {"fuel": 0.0, "ammo": 0.0, "men": 0.0}, "build_time": 0.0, "garrison": false,
	},
	"depot": {
		"name": "Supply Depot", "w": 3, "h": 3, "hp": 700.0, "vision": 300.0,
		"fuel_cap": 800.0, "ammo_cap": 800.0, "source": false, "capture": 8.0,
		"income": {}, "cost": {"fuel": 220.0, "ammo": 140.0, "men": 0.0},
		"build_time": 30.0, "garrison": false, "buildable": true,
	},
	"oil": {
		"name": "Oil Derrick", "w": 2, "h": 2, "hp": 500.0, "vision": 240.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 6.0,
		"income": {"fuel": 2.8, "cash": 0.35}, "cost": {"fuel": 0.0, "ammo": 0.0, "men": 0.0},
		"build_time": 0.0, "garrison": false,
	},
	"factory": {
		"name": "Ammo Plant", "w": 3, "h": 3, "hp": 700.0, "vision": 260.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 8.0,
		"income": {"ammo": 2.6, "cash": 0.25}, "cost": {"fuel": 0.0, "ammo": 0.0, "men": 0.0},
		"build_time": 0.0, "garrison": false,
	},
	"house": {
		"name": "Town Building", "w": 2, "h": 2, "hp": 350.0, "vision": 200.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 5.0,
		"income": {"men": 0.5, "cash": 0.22, "food": 0.18}, "cost": {"fuel": 0.0, "ammo": 0.0, "men": 0.0},
		"build_time": 0.0, "garrison": true,
	},
	"station": {
		"name": "Rail Station", "w": 3, "h": 3, "hp": 800.0, "vision": 300.0,
		"fuel_cap": 1200.0, "ammo_cap": 1200.0, "source": true, "capture": 10.0,
		"income": {"fuel": 0.6, "ammo": 0.6, "men": 0.3, "cash": 0.3},
		"cost": {"fuel": 0.0, "ammo": 0.0, "men": 0.0}, "build_time": 0.0, "garrison": false,
	},
	"bunker": {
		"name": "Bunker", "w": 2, "h": 2, "hp": 900.0, "vision": 280.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 0.0,
		"income": {}, "cost": {"fuel": 60.0, "ammo": 140.0, "men": 0.0},
		"build_time": 16.0, "garrison": true, "buildable": true,
	},
	"refinery": {
		"name": "Refinery", "w": 3, "h": 3, "hp": 650.0, "vision": 260.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 12.0,
		"income": {"fuel": 5.0, "cash": 0.4}, "cost": {"fuel": 0.0, "ammo": 0.0, "men": 0.0},
		"build_time": 0.0, "garrison": false,
	},
	"airfield": {
		"name": "Airfield", "w": 4, "h": 3, "hp": 900.0, "vision": 300.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 20.0,
		"income": {}, "cost": {"fuel": 80.0, "ammo": 0.0, "men": 20.0, "cash": 220.0},
		"build_time": 28.0, "garrison": false, "buildable": true, "parked": 0,
	},
	"power_plant": {
		"name": "Power Plant", "w": 3, "h": 3, "hp": 720.0, "vision": 260.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 8.0,
		"income": {}, "cost": {"fuel": 90.0, "ammo": 0.0, "men": 30.0, "cash": 200.0},
		"build_time": 22.0, "garrison": false, "buildable": true, "gen": 12.0,
	},
	"substation": {
		"name": "Substation", "w": 2, "h": 2, "hp": 420.0, "vision": 200.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 6.0,
		"income": {}, "cost": {"fuel": 30.0, "ammo": 0.0, "men": 10.0, "cash": 80.0},
		"build_time": 12.0, "garrison": false, "buildable": true, "dist": 1200.0,
	},
	"comms_tower": {
		"name": "Comms Tower", "w": 2, "h": 2, "hp": 400.0, "vision": 260.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 6.0,
		"income": {}, "cost": {"fuel": 25.0, "ammo": 0.0, "men": 10.0, "cash": 90.0},
		"build_time": 12.0, "garrison": false, "buildable": true, "range": 1400.0,
	},
	"water_works": {
		"name": "Water Works", "w": 3, "h": 3, "hp": 600.0, "vision": 220.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 8.0,
		"income": {}, "cost": {"fuel": 60.0, "ammo": 0.0, "men": 20.0, "cash": 160.0},
		"build_time": 20.0, "garrison": false, "buildable": true, "water": 6.0,
	},
	"pow_camp": {
		"name": "POW Camp", "w": 4, "h": 3, "hp": 620.0, "vision": 240.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 8.0,
		"income": {}, "cost": {"fuel": 40.0, "ammo": 0.0, "men": 20.0, "cash": 80.0},
		"build_time": 18.0, "garrison": false, "buildable": true, "cap": 24.0,
	},
	"aidpost": {
		"name": "Field Hospital", "w": 2, "h": 2, "hp": 520.0, "vision": 240.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 6.0,
		"income": {}, "cost": {"fuel": 50.0, "ammo": 0.0, "men": 20.0, "cash": 140.0},
		"build_time": 16.0, "garrison": false, "buildable": true,
	},
	"training": {
		"name": "Training Camp", "w": 2, "h": 2, "hp": 520.0, "vision": 240.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 6.0,
		"income": {}, "cost": {"fuel": 40.0, "ammo": 20.0, "men": 10.0, "cash": 150.0},
		"build_time": 14.0, "garrison": false, "buildable": true,
	},
	"techlab": {
		"name": "Tech Lab", "w": 3, "h": 3, "hp": 600.0, "vision": 280.0,
		"fuel_cap": 0.0, "ammo_cap": 0.0, "source": false, "capture": 10.0,
		"income": {"research": 1.6}, "cost": {"fuel": 80.0, "ammo": 0.0, "men": 40.0, "cash": 220.0},
		"build_time": 22.0, "garrison": false, "buildable": true,
	},
}

# Engineer construction jobs (per tile where applicable)
const ENG_JOBS := {
	"trench": {"name": "Trench", "key": "T", "time": 1.0, "ammo": 0.0, "line": true,
		"desc": "Dig a trench line. Heavy cover for infantry."},
	"rail": {"name": "Rail", "key": "R", "time": 0.8, "ammo": 12.0, "line": true,
		"desc": "Lay rail. Connects depots to HQ — they refill automatically."},
	"bridge": {"name": "Bridge", "key": "G", "time": 2.5, "ammo": 30.0, "line": true,
		"desc": "Span water tiles so vehicles can cross."},
	"depot": {"name": "Depot", "key": "D", "time": 30.0, "ammo": 140.0, "fuel": 220.0, "line": false,
		"desc": "Forward supply point. Trucks or rail keep it stocked."},
	"bunker": {"name": "Bunker", "key": "K", "time": 16.0, "ammo": 140.0, "fuel": 60.0, "line": false,
		"desc": "Hardened garrison position for infantry."},
	"mines": {"name": "Mines", "key": "M", "time": 1.4, "ammo": 16.0, "line": true,
		"desc": "Lay anti-vehicle mines. Hidden from the enemy until they drive over them."},
	"demine": {"name": "Demine", "key": "N", "time": 0.5, "ammo": 0.0, "line": true,
		"desc": "Clear mines from a line of tiles."},
	"pontoon": {"name": "Pontoon", "key": "P", "time": 3.0, "ammo": 25.0, "line": true,
		"desc": "Quick floating bridge on water. Collapses after 120 s; heavy tanks crawl across."},
	"demolish": {"name": "Demolish", "key": "X", "time": 1.6, "ammo": 20.0, "line": true,
		"desc": "Blow a bridge span. Cuts crossings and kills whatever stands on it."},
}

const ORDER_KEYS := ["rifle", "sniper", "engineer", "at", "tank", "ifv", "aa", "howitzer", "mlrs", "recon", "fpv", "truck"]


const POOL_TAGS := {"fuel": "F", "ammo": "A", "men": "M", "cash": "C", "research": "R", "food": "Food"}


static func cost_text(id: String) -> String:
	if id == "":
		return ""
	var parts: Array = []
	var c: Dictionary = {}
	if UNITS.has(id):
		c = UNITS[id]["cost"]
	elif BUILDINGS.has(id):
		c = BUILDINGS[id]["cost"]
	for k in POOL_KEYS:
		var v: float = float(c.get(k, 0.0))
		if v <= 0.0:
			continue
		if UNITS.has(id) and k in ["men"] and v <= 0.0:
			continue
		parts.append("%d %s" % [int(round(v)), str(POOL_TAGS.get(k, k))])
	return "  ".join(parts)


static func pool_ok(pool: Dictionary, cost: Dictionary) -> bool:
	for k in cost.keys():
		if float(pool.get(k, 0.0)) < float(cost.get(k, 0.0)):
			return false
	return true


static func pool_pay(pool: Dictionary, cost: Dictionary) -> void:
	for k in cost.keys():
		var v: float = float(cost.get(k, 0.0))
		if v != 0.0:
			pool[k] = float(pool.get(k, 0.0)) - v


static func wpn(id: String, i: int) -> Dictionary:
	var w: Array = UNITS[id]["weapons"]
	if i < 0 or i >= w.size():
		return {}
	return w[i]