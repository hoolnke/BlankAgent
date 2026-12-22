extends RefCounted

signal produced(index, path, gains, automatic, critical, losses)
signal bug_acquired(count)
const Content = preload("res://core/content.gd")
const Statistics = preload("res://core/statistics.gd")
var content = Content.new()
var stats
signal effect(kind)
signal changed
signal command_failed(message)
var timeline = preload("res://core/timeline.gd").new()
const BoardLoop = preload("res://core/board_loop.gd")
const Production = preload("res://core/production.gd")
var random = preload("res://core/random_streams.gd").new()
var yield_cache = {}

var cfg = JSON.parse_string(FileAccess.get_file_as_string("res://data/config.json"))
var tech = JSON.parse_string(FileAccess.get_file_as_string("res://data/tech.json"))
var data = {
	"started": false, "levels": {}, "balances": {}, "hz": 2.0,
	"sources": {}, "lost": [0.0, 0.0], "recycled": [0.0, 0.0],
	"thoughts": 0, "recursions": 0, "deduced": [0, 0], "learning": 0.0,
	"bag": {}, "placed": {}, "focus": -1, "boards": [],
	"running": -1, "elapsed": 0.0, "ticks": 0, "dead": false, "lock": 0.0
}
var speed = 1.0
var skip_loss = false
var force_thought = false
var offline = false

func _init(packs = []):
	var error = content.register(cfg,tech,packs)
	if error:
		push_error(error)
		return
	stats = Statistics.new(content.columns)
	for id in content.columns:
		data.balances[id] = content.resources[id].initial
	data.hz = cfg.base_hz
	for i in 2:
		data.boards.append({"selection": [], "target": [], "progress": [], "last":[0.0,0.0], "count":0})
	data.balances["core.bug"] = int(data.balances["core.bug"])

func notify_change():
	yield_cache.clear()
	changed.emit()

func balance(id):
	return data.balances[id]

func level(key):
	return data.levels.get(content.keys.get(key,key),0)

func source_rank(key):
	return level(key) if tech.has(key) else item(key)

func save_data():
	var result = data.duplicate()
	for field in ["levels","bag","placed"]:
		result[field+"_by_id"] = content.encode(data[field],tech if field=="levels" else cfg.items)
	# Keep the original projections available to pre-migration readers.
	result.stock = [balance("core.point"),balance("core.line")]
	result.bugs = balance("core.bug")
	return result

func grid():
	return 1 + level("感知+")

func required():
	return mini(grid(), 1 + level("新世界"))

func board_count():
	return 1 + level("多线程")

func change_level(key, amount):
	key = content.resolve(key)
	var entry = tech[key]
	if amount > 0 and entry.need > data.balances["core.bug"]:
		return
	if key == "新世界" and not level("感知+"):
		return
	var previous_interval = interval()
	var old_size = grid()
	var old_count = required()
	data.levels[key] = clampi(level(key) + amount, 0, int(entry.max))
	if not level("感知+"):
		data.levels["新世界"] = 0
	if old_size != grid() or old_count != required():
		stop()
		for board in data.boards:
			board.selection.clear()
			board.target.clear()
	if not level("循环") or data.running >= board_count():
		stop()
	if not level("死循环"):
		data.dead = false
		data.lock = 0.0
	if data.running >= 0 and interval() != previous_interval:
		data.elapsed *= interval() / previous_interval
	if key == "内存" and used_memory() > capacity():
		data.placed.clear()
	notify_change()

func item(key):
	key = content.keys.get(key,key)
	if not data.placed.has(key):
		return 0
	return data.bag[key].rank

func capacity():
	return 1000 * level("内存")

func used_memory():
	var used = 0
	for key in data.placed:
		used += int(cfg.items[key].bytes) * ((1 << item(key)) - 1)
	return used

func grant(key, count):
	if not data.bag.has(key):
		data.bag[key] = {"rank":1, "copies":0}
		count -= 1
	data.bag[key].copies += count
	notify_change()

func merge(key):
	if not data.bag.has(key):
		return
	var bag = data.bag[key]
	var price = 1 << bag.rank
	if bag.rank >= cfg.items[key].max or bag.copies < price:
		return
	if item(key) and used_memory() + price * cfg.items[key].bytes > capacity():
		return false
	bag.rank += 1
	bag.copies -= price
	notify_change()
	return true

func occupied(except = ""):
	var cells = {}
	for key in data.placed:
		if key != except:
			for tile in cfg.items[key].tiles:
				cells[data.placed[key] + Vector2i(tile[0],tile[1])] = key
	return cells

func place(key, origin, focus):
	if not data.bag.has(key):
		return "先在调试软件中获取知识"
	var cells = occupied(key)
	for tile in cfg.items[key].tiles:
		var pos = origin + Vector2i(tile[0],tile[1])
		if cells.has(pos) or pos.x < 0 or pos.y < 0 or pos.x >= cfg.test_grid[0] or pos.y >= cfg.test_grid[1]:
			return "格子已占用或超出范围"
	if not item(key) and used_memory() + cfg.items[key].bytes * ((1 << data.bag[key].rank) - 1) > capacity():
		return "内存不足，请升级「内存」"
	if key == "过拟合" and data.focus < 0:
		data.focus = focus
	data.placed[key] = origin
	notify_change()
	return ""

func add_bug(source, count = 1, index = -1, notify = true):
	yield_cache.clear()
	data.balances["core.bug"] += count
	data.sources[source] = data.sources.get(source, 0) + count

	if source != "调试" and not offline:
		stats.credit(2, count, source, index)
		stats.totals[2].count += 1
		if notify:
			bug_acquired.emit(count)

func learning_step(rank):
	if rank <= 0:
		return 0.0
	return 0.0002 * pow(2, rank - 1) * (2 if rank >= 10 else 1)

func active_learning():
	return data.learning if item("自迭代") else 0.0

func learning_gap():
	return floor(data.learning + 1e-9) + 1.0 - data.learning

func attributes(kind, points, adjustments = {}, sources = null):
	var exponent = 1.0 - 0.25 / (1.0 + log(maxf(2.0, data.hz) / 2.0) / log(10.0))
	var mastery = 1.0 + active_learning() + data.deduced[kind]
	var extra = data.recycled[kind]
	var experience = data.balances["core.bug"] * 0.05 if level("错误经验") else 0.0
	extra += experience
	var amp = 1.2 if data.dead else 1.0
	var keys = ["感知","基本功"] if kind == 0 else ["联想","延伸","编织"]
	if sources != null:
		sources["M"] = {"基础":1.0,"自迭代":active_learning(),"反向推导":data.deduced[kind]}
		sources["B"] = {"废物利用":data.recycled[kind],"错误经验":experience}
		sources["I"] = {"死循环":amp}
	for key in keys:
		var amount = cfg.mastery[key] * level(key)
		mastery += amount
		if sources != null:
			sources.M[key] = amount
	if kind == 0:
		extra += level("重影") + 5 * level("聚集")
		amp *= 1 + level("繁衍")
		if sources != null:
			sources.B.merge({"重影":level("重影"),"聚集":5*level("聚集")})
			sources.I["繁衍"] = 1 + level("繁衍")
	else:
		extra += level("平行线")
		if sources != null:
			sources.B["平行线"] = level("平行线")
	for source in content.modifiers.get(content.columns[kind],[]):
		var key = source[0]
		var modifier = source[1]
		var value = modifier.amount * source_rank(key)
		match modifier.field:
			"M": mastery += value
			"B": extra += value
			"I": amp *= 1.0 + value
		if sources != null:
			sources[modifier.field][key] = 1.0+value if modifier.field=="I" else value
	if item("过拟合"):
		var multiplier = maxf(0.0, 1.0 + item("过拟合") * (1.0 if data.focus == kind else -0.5))
		mastery *= multiplier
		if sources != null:
			sources.M["×过拟合"] = multiplier
	var iterations = cfg.iterations[kind]
	if adjustments:
		mastery = adjustments.get("M", mastery)
		extra = adjustments.get("B", extra)
		amp = adjustments.get("I", amp)
		iterations = adjustments.get("C", iterations)
		exponent = adjustments.get("X", exponent)
	var scale_value = points + pow(extra, exponent) if kind == 0 else pow(1 + extra, exponent)
	return {"mastery":mastery, "extra":extra, "scale":scale_value,
		"amp":amp, "iterations":iterations, "exponent":exponent,
		"gross":content.gross.execute([mastery,scale_value,amp,iterations])}

func yield_before_loss(kind, points):
	var cache_key = Vector2i(kind,points)
	if not yield_cache.has(cache_key):
		yield_cache[cache_key] = attributes(kind,points).gross
	return yield_cache[cache_key]

func settle(index, path, automatic, source = "手动"):
	var losses = [0.0, 0.0]
	var bonus = [0.0, 0.0]
	var rounding = [0.0, 0.0]
	var kind = int(path.size() == 2)
	var gains = [0.0, 0.0]
	var highest = kind
	var illusion = kind==0 and item("幻觉") and random.stream("core.illusion").randf()<Production.illusion_chance(self)
	if illusion:
		highest = 1
	for r in highest + 1:
		var gross = yield_before_loss(r, path.size())
		losses[r] = Production.loss(gross,data.balances["core.bug"],skip_loss)
		gains[r] = gross-losses[r]
	var thought = level("思考")>0 and (force_thought or random.stream("core.thinking").randf()<Production.thought_chance(self,false))
	var times = 0
	if thought:
		times = Production.thought_count(data.balances["core.bug"],item("缺陷美"))
		bonus[kind] = Production.thought_bonus(times,level("总结"))
		gains[kind] += bonus[kind]
	var precision = item("近似值")
	for r in highest+1:
		if precision:
			var rounded = Production.rounded(gains[r],precision)
			rounding[r] = rounded-gains[r]
			gains[r] = rounded
		if offline:
			gains[r] *= cfg.production.offline_factor

	# Commit the entire figure before notifying observers or starting another.
	for r in highest+1:
		var loss = losses[r]
		if loss and level("废物利用"):
			var steps = floor((data.lost[r]+loss)/10000.0)-floor(data.lost[r]/10000.0)
			if steps:
				data.recycled[r] += steps*0.01
				yield_cache.clear()
		data.lost[r] += loss
		data.balances[content.columns[r]] += gains[r]
	var new_bugs = 0
	for i in times:
		data.thoughts += 1
		if level("反向推导") and data.thoughts % 50 == 0:
			data.deduced[kind] += 10
			yield_cache.clear()
		if level("反思") and random.stream("core.reflection").randf() < cfg.reflect_bug_chance:
			add_bug("反思",1,index,false)
			new_bugs += 1
	if not automatic and kind==1:
		for entry in content.rewards:
			if source_rank(entry[0])>0:
				var reward = entry[1]
				data.balances[reward.resource] += reward.amount
				var column = content.columns.find(reward.resource)
				stats.credit(column,reward.amount,entry[0],index)
				stats.totals[column].count += 1
	var rank = item("自迭代")
	if rank:
		var previous = data.learning
		data.learning += learning_step(rank)
		yield_cache.clear()
		if Production.learning_bugs(previous,data.learning):
			add_bug("自迭代",1,index,false)
			new_bugs += 1
	data.boards[index].last = gains
	data.boards[index].count += 1
	if not offline:
		stats.record(index, gains, losses, bonus, rounding, source, highest)
		if illusion:
			effect.emit("幻觉")
		for i in times:
			effect.emit("思考")
		for i in new_bugs:
			bug_acquired.emit(1)
		produced.emit(index, path.duplicate(), gains, automatic, thought, losses)

func select(index, point):
	if speed == 0:
		return
	request("select",[index,point])

func select_point(index,point):
	if index < 0 or index == data.running or index >= board_count() or point < 0 or point >= grid()*grid():
		return
	var board = data.boards[index]
	if board.selection.has(point):
		return
	board.selection.append(point)
	if board.selection.size() == required():
		board.target = board.selection.duplicate()
		board.selection.clear()
		data.started = true
		settle(index, board.target, false)

func stop():
	BoardLoop.stop(self)

func toggle(index):
	BoardLoop.toggle(self,index)

func dead_loop():
	BoardLoop.dead_loop(self)

func stage():
	return BoardLoop.stage(self)

func interval():
	return BoardLoop.interval(self)

func tick():
	BoardLoop.tick(self)

func advance(seconds, real_seconds = -1.0):
	if real_seconds < 0:
		real_seconds = 0.0 if offline else seconds
	timeline.append_time(seconds,real_seconds)
	var was_offline = offline
	offline = false
	timeline.process(self)
	offline = was_offline

const CONTENT_COMMANDS = ["level","grant","place","merge","remove"]

func request(command, args = []):
	if not valid_command(command,args):
		return
	if command in CONTENT_COMMANDS:
		var definitions = tech if command=="level" else cfg.items
		args = args.duplicate()
		args[0] = definitions[content.resolve(args[0])].id
	if timeline.pending.is_empty():
		apply_command(command,args)
	else:
		timeline.append_command(command,args)

# Saved commands only dispatch known gameplay operations, never arbitrary methods.
func valid_command(command,args):
	if not args is Array:
		return false
	match command:
		"level":
			return args.size()==2 and tech.has(content.resolve(args[0])) and args[1] in [-1,1]
		"select":
			return args.size()==2 and args[0] in [0,1] and args[1] is int
		"toggle":
			return args.size()==1 and args[0] in [0,1]
		"grant":
			return args.size()==2 and cfg.items.has(content.resolve(args[0])) and args[1] is int and args[1]>0
		"place":
			return args.size()==3 and cfg.items.has(content.resolve(args[0])) and args[1] is Vector2i and args[2] in [0,1]
		"merge","remove":
			return args.size()==1 and cfg.items.has(content.resolve(args[0]))
		"bug","frequency":
			return args.size()==1 and args[0] is int
		"dead_loop","skip_loss","force_thought":
			return args.is_empty()
	return false

func apply_command(command,args):
	if command in CONTENT_COMMANDS:
		args = args.duplicate()
		args[0] = content.resolve(args[0])
	match command:
		"level":
			change_level(args[0],args[1])
		"select":
			select_point(args[0],args[1])
		"toggle":
			toggle(args[0])
		"dead_loop":
			dead_loop()
		"grant":
			grant(args[0],args[1])
		"place":
			var error = place(args[0],args[1],args[2])
			if error:
				command_failed.emit(error)
		"merge":
			if merge(args[0]) == false:
				command_failed.emit("内存不足，可卸下后合成")
		"remove":
			data.placed.erase(args[0])
			notify_change()
		"bug":
			yield_cache.clear()
			if args[0]>0:
				add_bug("调试",args[0])
			else:
				data.balances["core.bug"] = maxi(0,data.balances["core.bug"]+args[0])
		"frequency":
			yield_cache.clear()
			data.hz = clampf(data.hz*pow(10,args[0]),2,2e12)
		"skip_loss":
			skip_loss = not skip_loss
		"force_thought":
			force_thought = not force_thought
