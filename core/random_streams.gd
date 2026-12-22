extends RefCounted

var master_seed: int
var streams = {}
var state: Dictionary:
	get:
		var result = {"seed":master_seed}
		for key in streams:
			result[key] = streams[key].state
		return result

func _init(initial_seed = null):
	var generator = RandomNumberGenerator.new()
	master_seed = generator.seed if initial_seed == null else initial_seed

func stream(key):
	if not streams.has(key):
		var generator = RandomNumberGenerator.new()
		generator.seed = master_seed ^ hash(key)
		streams[key] = generator
	return streams[key]

func restore(saved):
	if not saved is Dictionary or not saved.get("seed") is int:
		return false
	master_seed = saved.seed
	streams.clear()
	for key in saved:
		if not key is String or not saved[key] is int:
			return false
		if key!="seed":
			stream(key).state = saved[key]
	return true
