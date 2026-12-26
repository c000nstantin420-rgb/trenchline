extends RefCounted
## Banned-weapon gas definitions (Wave 2 plumbing; unlock/ROE consequences land in P18).
## Fictional modern-war setting — no real-world reference.

const GASES := {
	"chlorine": {
		"name": "Chlorine Gas", "radius": 150.0, "dur": 30.0, "dps": 4.0,
		"banned": true, "crime_weight": 2,
	},
	"nerve": {
		"name": "Nerve Agent", "radius": 170.0, "dur": 40.0, "dps": 7.0,
		"banned": true, "crime_weight": 4,
	},
}
