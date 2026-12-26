extends RefCounted
## EventBus.gd — tiny pub/sub bus used by Trenchline 2.0 modules (frozen contract v1).

var subs: Dictionary = {}


func on(kind: String, cb: Callable) -> void:
	if not subs.has(kind):
		subs[kind] = []
	var arr: Array = subs[kind]
	if not arr.has(cb):
		arr.append(cb)


func off(kind: String, cb: Callable) -> void:
	if subs.has(kind):
		var arr: Array = subs[kind]
		arr.erase(cb)


func emit(kind: String, payload: Dictionary = {}) -> int:
	if not subs.has(kind):
		return 0
	var arr: Array = (subs[kind] as Array).duplicate()
	var p: Dictionary = payload.duplicate()
	p["event"] = kind
	for cb in arr:
		if cb is Callable and cb.is_valid():
			cb.call(p)
	return arr.size()


func clear() -> void:
	subs.clear()
