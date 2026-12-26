extends RefCounted
## Wave 5 intelligence agency content: mission kinds, covers, costs.

const AGENT_COST := 120.0        # cash
const AGENT_LIMIT := 4
const MISSION_DURATION := {
	"spy": 20.0, "sabotage": 18.0, "propaganda": 12.0, "steal_tech": 16.0, "counter_intel": 8.0,
}

const MISSION_DEFS := {
	"spy": {"name": "Reconnaissance", "desc": "Observe target area: reports troops, tech and plans to IntelStore."},
	"sabotage": {"name": "Sabotage", "desc": "Damages a known target: depot/factory, jammer, power, comms, water, airfield or gun."},
	"propaganda": {"name": "Propaganda", "desc": "Shift a city's attitude toward you."},
	"steal_tech": {"name": "Tech Theft", "desc": "Steal research data: +research, secret report."},
	"counter_intel": {"name": "Counter-Intelligence", "desc": "Raise your security for a while; hunts enemy agents."},
}

const COVERS := ["civil", "worker", "refugee"]

const SECURITY_BASE := 0.15
const SECURITY_PER_TECH := 0.20
const SECURITY_BONUS := 0.25
const SABOTAGE_BASE_CHANCE := 0.80
