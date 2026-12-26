extends RefCounted
## One-time upgrades bought with cash (Wave 1). Instant effect via scripts/tech.gd mod().

const UPGRADES := {
	"armor_kit": {
		"name": "Reactive Armour Kit", "desc": "Vehicles take 10% less damage.",
		"cost": {"cash": 300.0}, "effects": {"veh_armor": 0.10},
	},
	"ammo_industry": {
		"name": "Ammo Industry Refit", "desc": "All building income +5%.",
		"cost": {"cash": 220.0}, "effects": {"income_all": 0.05},
	},
	"drone_battery": {
		"name": "Drone Battery Pack", "desc": "Drone vision +15%.",
		"cost": {"cash": 180.0}, "effects": {"drone_vision": 0.15},
	},
	"field_optics": {
		"name": "Gunner Optics", "desc": "+5% damage vs vehicles.",
		"cost": {"cash": 260.0}, "tech": "armor_plates", "effects": {"dmg_veh": 0.05},
	},
}
