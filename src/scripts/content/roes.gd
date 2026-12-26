extends RefCounted
## Wave 5 ROE options for a besieged city. Risks are estimates only.

const ROES := {
	"wait": {
		"name": "Wait", "risk_civ": "unknown", "crime": false,
		"desc": "Take no decision yet. Siege continues, defenders may sortie.",
	},
	"evac": {
		"name": "Evacuation Corridor", "risk_civ": "low", "crime": false,
		"desc": "Open a corridor and move civilians out. Later fewer recruits, better attitude.",
	},
	"precision": {
		"name": "Precision Strikes", "risk_civ": "low", "crime": false,
		"desc": "Hit military targets only. Slower, minimal civilian losses.",
	},
	"blockade": {
		"name": "Blockade", "risk_civ": "medium", "crime": false,
		"desc": "Cut supplies until hunger forces surrender. Risk rises with time.",
	},
	"shell": {
		"name": "Area Bombardment", "risk_civ": "high", "crime": true,
		"desc": "Flatten the district. Fast, many civilian casualties, war-crime case.",
	},
	"banned": {
		"name": "Prohibited Weapons", "risk_civ": "extreme", "crime": true,
		"desc": "Gas / cluster munitions. Mass casualties, condemned, partisans.",
	},
}
