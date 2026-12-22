extends RefCounted

const Content = preload("res://core/content.gd")

static func number(value):
	return (value is float or value is int) and is_finite(value)

static func pair(values):
	return values is Array and values.size()==2 and number(values[0]) and number(values[1])

static func subset(values, choices):
	if not values is Array:
		return false
	for value in values:
		if not choices.has(value):
			return false
	return true

static func restore(saved, game):
	if not saved.has_all(["data","windows","icons","prefs","order","tabs","at"]):
		return false
	for key in ["data","windows","icons","prefs","trees","analysis","stats","calculator"]:
		if not saved.get(key,{}) is Dictionary:
			return false
	if not number(saved.at) or not number(saved.get("waiting",0)) or saved.get("waiting",0)<0:
		return false
	if not saved.data.has_all(["started","levels","boards"]):
		return false
	var data = game.data
	var balances = data.balances
	data.merge(saved.data,true)
	if not data.balances is Dictionary:
		return false
	if saved.data.has("balances"):
		if not data.balances.has_all(game.content.LEGACY):
			return false
		balances.merge(data.balances,true)
	else:
		if not pair(data.get("stock")) or not number(data.get("bugs",0)):
			return false
		for i in 2:
			balances[game.content.LEGACY[i]] = data.stock[i]
		balances["core.bug"] = data.get("bugs",0)
	for amount in balances.values():
		if not number(amount) or amount<0:
			return false
	data.balances = balances
	data.erase("stock")
	data.erase("bugs")
	for field in ["levels","bag","placed"]:
		var source = field+"_by_id"
		if data.has(source):
			if not data[source] is Dictionary:
				return false
			data[field] = game.content.decode(data[source])
			data.erase(source)
	if not data.started is bool or not data.dead is bool or not data.levels is Dictionary or not data.sources is Dictionary:
		return false
	for key in ["ticks","thoughts","recursions"]:
		if not data[key] is int or data[key]<0:
			return false
	for key in ["hz","learning","elapsed","lock"]:
		if not number(data[key]) or data[key]<0:
			return false
	for key in ["lost","deduced","recycled"]:
		if not pair(data[key]):
			return false
	for key in data.levels:
		var level = data.levels[key]
		if not game.tech.has(key) or not level is int or level<0 or level>game.tech[key].max:
			return false
	for key in data.sources:
		if not key is String or not number(data.sources[key]):
			return false
	if not data.bag is Dictionary or not data.placed is Dictionary or data.focus not in [-1,0,1]:
		return false
	for key in data.bag:
		var item = data.bag[key]
		if not game.cfg.items.has(key) or not item is Dictionary:
			return false
		if not item.get("rank") is int or item.rank<1 or item.rank>game.cfg.items[key].max or not item.get("copies") is int or item.copies<0:
			return false
	for key in data.placed:
		if not data.bag.has(key) or not data.placed[key] is Vector2i:
			return false
	if not data.boards is Array or data.boards.size()!=2 or not data.running is int or data.running < -1 or data.running >= game.board_count():
		return false
	for board in data.boards:
		if not board is Dictionary or not pair(board.get("last")) or not board.get("count") is int or board.count<0:
			return false
		for key in ["target","selection","progress"]:
			if not subset(board.get(key),range(game.grid()*game.grid())):
				return false
		if board.target.size() not in [0,game.required()] or board.progress.size()>=game.required():
			return false
	if data.running>=0 and data.boards[data.running].target.is_empty():
		return false
	if not valid_stats(saved.get("stats",{})):
		return false
	if saved.has("random_state"):
		if not game.random.restore(saved.random_state):
			return false
	if not game.timeline.restore(saved.get("pending_time",[]),game):
		return false
	if not saved.has("pending_time") and saved.get("waiting",0)>0:
		game.timeline.append_time(saved.waiting,0.0)
	if saved.has("pending_debug"):
		var flags = saved.pending_debug
		if not flags is Array or flags.size()!=2 or not flags[0] is bool or not flags[1] is bool:
			return false
		game.skip_loss = flags[0]
		game.force_thought = flags[1]
	game.stats.restore(saved.get("stats",{}),data)
	return true

static func valid_stats(stats):
	if stats.is_empty():
		return true
	var ids = stats.get("resource_ids",Content.LEGACY)
	if not ids is Array or ids.slice(0,Content.LEGACY.size())!=Content.LEGACY:
		return false
	var seen_ids = {}
	for id in ids:
		if not id is String or seen_ids.has(id):
			return false
		seen_ids[id] = true
	if not stats.get("recent") is Array:
		return false
	if not pair(stats.get("clocks")) or not pair(stats.get("clicks")) or not subset(stats.get("seen"),range(ids.size())):
		return false
	if not stats.get("totals") is Array or stats.totals.size()!=ids.size():
		return false
	for total in stats.totals:
		if not total is Dictionary or not total.get("sources") is Dictionary or not total.get("windows") is Dictionary:
			return false
		for key in ["earned","lost","spent","peak","maximum","count"]:
			if not number(total.get(key)):
				return false
		for key in total.sources:
			if not key is String or not number(total.sources[key]):
				return false
		for key in total.windows:
			if key not in [0,1] or not number(total.windows[key]):
				return false
	if not stats.get("history") is Array or stats.history.size()!=3:
		return false
	for tier in stats.history+[stats.recent]:
		if not tier is Array:
			return false
		for row in tier:
			if not row is PackedFloat64Array or row.size()!=4+4*ids.size():
				return false
	return true
