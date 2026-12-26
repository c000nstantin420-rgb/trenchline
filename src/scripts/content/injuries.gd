extends RefCounted
## Wave 4 injury types (contract 4.3). Multipliers apply while the injury is active.

const INJURIES := {
	"bleed": {"name": "Bleeding", "bleed": 1.4, "speed": 0.92, "aim": 1.0, "rof": 1.0, "fear": 0.10, "heal_time": 18.0},
	"fracture": {"name": "Fracture", "speed": 0.55, "aim": 1.1, "rof": 1.0, "heal_time": 34.0},
	"concussion": {"name": "Concussion", "speed": 0.9, "aim": 0.6, "rof": 0.85, "vision": 0.85, "heal_time": 22.0},
	"burn": {"name": "Burn", "hp": 0.7, "speed": 0.9, "fear": 0.2, "heal_time": 30.0},
	"gas": {"name": "Gas", "hp": 1.1, "aim": 0.5, "vision": 0.5, "fear": 0.25, "heal_time": 26.0},
	"shock": {"name": "Shock", "aim": 0.75, "rof": 0.85, "fear": 0.35, "heal_time": 16.0},
	"frostbite": {"name": "Frostbite", "speed": 0.75, "aim": 0.85, "heal_time": 30.0},
	"amputation": {"name": "Amputation", "speed": 0.65, "permanent": true},
}
