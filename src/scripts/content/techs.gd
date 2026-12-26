extends RefCounted
## Tech tree content (Wave 1). Effects are applied via scripts/tech.gd mod(team, key).
## Keys in "effects": income_all, veh_armor, drone_vision, dmg_veh (fractional modifiers).
## EW/agency techs unlock flags now; their active systems land in Waves 3 & 5.

const TECHS := {
	"logistics": {
		"name": "Field Logistics", "desc": "Better supply chain: all building income +10%.",
		"cost": {"research": 40.0}, "time": 25.0, "prereq": [],
		"effects": {"income_all": 0.10},
	},
	"armor_plates": {
		"name": "Composite Armour", "desc": "Add-on armour kits: vehicles take 12% less damage.",
		"cost": {"research": 60.0}, "time": 35.0, "prereq": ["logistics"],
		"effects": {"veh_armor": 0.12},
	},
	"drone_range": {
		"name": "Drone Datalink", "desc": "Longer drone endurance and optics: drone vision +25%.",
		"cost": {"research": 50.0}, "time": 30.0, "prereq": ["logistics"],
		"effects": {"drone_vision": 0.25},
	},
	"apfsds": {
		"name": "APFSDS Rounds", "desc": "Kinetic penetrators: +15% damage vs vehicles.",
		"cost": {"research": 80.0, "cash": 120.0}, "time": 45.0, "prereq": ["armor_plates"],
		"effects": {"dmg_veh": 0.15},
	},
	"signal_jam": {
		"name": "Signal Jamming", "desc": "Unlocks jammer equipment (active EW in Wave 3).",
		"cost": {"research": 70.0}, "time": 40.0, "prereq": ["drone_range"],
		"effects": {"unlock": 1.0},
	},
	"fiber_drone": {
		"name": "Fibre-Optic Drones", "desc": "Jam-immune fibre drones (active Wave 3).",
		"cost": {"research": 90.0}, "time": 45.0, "prereq": ["signal_jam"],
		"effects": {"unlock": 1.0},
	},
	"fiber_jam": {
		"name": "Fibre Interception", "desc": "Cut enemy fibre links (active Wave 3).",
		"cost": {"research": 110.0}, "time": 50.0, "prereq": ["fiber_drone"],
		"effects": {"unlock": 1.0},
	},
	"agents": {
		"name": "Field Agents", "desc": "Unlocks spies/agency (active Wave 5).",
		"cost": {"research": 45.0, "cash": 80.0}, "time": 25.0, "prereq": [],
		"effects": {"unlock": 1.0},
	},
	"sabotage": {
		"name": "Sabotage Cells", "desc": "Unlocks sabotage missions (active in Wave 5).",
		"cost": {"research": 65.0}, "time": 35.0, "prereq": ["agents"],
		"effects": {"unlock": 1.0},
	},
	"counter_intel": {
		"name": "Counter-Intelligence", "desc": "Hardens your network against enemy agents (active in Wave 5).",
		"cost": {"research": 70.0}, "time": 35.0, "prereq": ["agents"],
		"effects": {"unlock": 1.0},
	},
	"air_superiority": {
		"name": "Air Superiority", "desc": "Unlocks Strike Jets and CAP missions (active in Wave 6).",
		"cost": {"research": 70.0, "cash": 100.0}, "time": 40.0, "prereq": ["logistics"],
		"effects": {"unlock": 1.0},
	},
}
