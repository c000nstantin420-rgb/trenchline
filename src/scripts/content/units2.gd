extends RefCounted
## Wave 6 P19: air mission content, launch costs, strike profiles.

const CREW_RADIUS := 340.0
const CARGO_MAX := 8
const LAUNCH_BURN := 25.0        # unit fuel burned at launch; landing refills
const LAND_FUEL := 15.0          # pool fuel cost to refuel on landing
const CAP_PATROL := 15.0
const CAP_RADIUS := 900.0
const CAP_DMG := 110.0
const RECON_RADIUS := 11         # tiles revealed around recon point
const RECON_INTEL_RADIUS := 900.0
const AA_RANGE_EXTRA := 0.0

const SPEED := {"heli_atk": 250.0, "heli_transport": 240.0, "jet_strike": 560.0}

const LAUNCH_COST := {
	"heli_atk": {"fuel": 22.0, "ammo": 14.0},
	"heli_transport": {"fuel": 18.0, "ammo": 0.0},
	"jet_strike": {"fuel": 30.0, "ammo": 20.0},
}

const SUPPORTED := {
	"heli_atk": ["STRIKE", "RECON", "CAP"],
	"heli_transport": ["TRANSPORT", "EVAC", "RECON"],
	"jet_strike": ["STRIKE", "RECON", "CAP"],
}

const STRIKE := {
	"jet_strike": {"radius": 120.0, "dmg": 420.0, "ap": 120.0},
	"heli_atk": {"radius": 85.0, "dmg": 260.0, "ap": 60.0},
}

const MISSION_NAMES := {
	"STRIKE": "Strike", "RECON": "Recon", "CAP": "Combat Air Patrol",
	"TRANSPORT": "Transport", "EVAC": "Medical Evac",
}
