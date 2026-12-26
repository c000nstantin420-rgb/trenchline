extends RefCounted
## mapdefs.gd — map presets for Trenchline 2.0 (sizes, feature densities, extras).
## Design space for layout coordinates stays 0..192 on both axes (normalized in world.gd).

const MAPS := {
	"giant": {
		"name": "GIANT FRONT", "w": 512, "h": 384, "seed": 9027,
		"counts": {"fields": 252, "mud": 90, "forest": 276, "dense": 18, "hills": 48, "oil": 36, "factory": 18,
			"station": 18, "bunker": 30, "refinery": 4, "airfield": 3},
		"checkpoints": 24, "extra_zones": "refineries",
	},
	"valley": {
		"name": "VALLEY", "w": 256, "h": 256, "seed": 2027,
		"counts": {"fields": 84, "mud": 30, "forest": 92, "hills": 16, "oil": 12, "factory": 6,
			"station": 6, "bunker": 10, "refinery": 0, "airfield": 0},
		"checkpoints": 0,
	},
	"river": {
		"name": "RIVER", "w": 256, "h": 256, "seed": 2027,
		"counts": {"fields": 84, "mud": 30, "forest": 92, "hills": 16, "oil": 12, "factory": 6,
			"station": 6, "bunker": 10, "refinery": 0, "airfield": 0},
		"checkpoints": 0,
	},
	"city": {
		"name": "CITY", "w": 256, "h": 256, "seed": 2027,
		"counts": {"fields": 84, "mud": 30, "forest": 48, "hills": 16, "oil": 12, "factory": 6,
			"station": 6, "bunker": 10, "refinery": 0, "airfield": 0},
		"checkpoints": 0,
	},
}


static func get_def(id: String) -> Dictionary:
	return MAPS.get(id, MAPS["valley"])


static func size_of(id: String) -> Vector2i:
	var m: Dictionary = get_def(id)
	return Vector2i(int(m["w"]), int(m["h"]))
