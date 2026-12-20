extends RefCounted

signal produced(index, path, gains, automatic, critical, losses)
signal bug_acquired(count)
var stats = preload("res://statistics.gd").new()
signal effect(kind)
signal changed

var cfg = JSON.parse_string(FileAccess.get_file_as_string("res://data/config.json"))
var tech = JSON.parse_string(FileAccess.get_file_as_string("res://data/tech.json"))
var data = {
	"started": false, "levels": {}, "stock": [0.0, 0.0], "hz": 2.0,
	"bugs": 0, "sources": {}, "lost": [0.0, 0.0], "recycled": [0.0, 0.0],
	"thoughts": 0, "recursions": 0, "deduced": [0, 0], "learning": 0.0,
	"bag": {}, "placed": {}, "focus": -1, "boards": [],
	"running": -1, "elapsed": 0.0, "ticks": 0, "dead": false, "lock": 0.0
}
var speed = 1.0
var skip_loss = false
var force_thought = false
var offline = false

func _init():
	data.hz = cfg.base_hz
	for i in 2:
		data.boards.append({"selection": [], "target": [], "progress": [], "last":[0.0,0.0], "count":0})

func level(key):
	return data.levels.get(key, 0)

func grid():
	return 1 + level("感知+")

func required():
	return mini(grid(), 1 + level("新世界"))

func board_count():
	return 1 + level("多线程")

func change_level(key, amount):
	var entry = tech[key]
	if amount > 0 and entry.need > data.bugs:
		return
	if key == "新世界" and not level("感知+"):
		return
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
	if key == "内存" and used_memory() > capacity():
		data.placed.clear()
	changed.emit()

func item(key):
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
	changed.emit()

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
	changed.emit()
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
	changed.emit()
	return ""

func add_bug(source, count = 1, index = -1):
	data.bugs += count
	data.sources[source] = data.sources.get(source, 0) + count

	if source != "调试" and not offline:
		stats.credit(2, count, source, index)
		stats.totals[2].count += 1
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
	var experience = data.bugs * 0.05 if level("错误经验") else 0.0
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
		extra += level("输出")
		amp *= 1 + level("繁衍")
		if sources != null:
			sources.B.merge({"重影":level("重影"),"聚集":5*level("聚集"),"输出":level("输出")})
			sources.I["繁衍"] = 1 + level("繁衍")
	else:
		extra += level("平行线")
		if sources != null:
			sources.B["平行线"] = level("平行线")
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
		"gross":sqrt(mastery) * scale_value * amp * iterations * iterations}

func yield_before_loss(kind, points):
	return attributes(kind, points).gross

func settle(index, path, automatic, source = "手动"):
	var losses = [0.0, 0.0]
	var bonus = [0.0, 0.0]
	var rounding = [0.0, 0.0]
	var kind = int(path.size() == 2)
	var gains = [0.0, 0.0]
	var highest = kind
	if kind == 0 and required() >= 2 and randf() < 0.05 * item("幻觉"):
		highest = 1
		effect.emit("幻觉")
	for r in highest + 1:
		var gross = yield_before_loss(r, path.size())
		var loss = 0.0 if skip_loss else minf(data.bugs, gross)
		losses[r] = loss
		gains[r] = gross - loss
		if level("废物利用"):
			data.recycled[r] += (floor((data.lost[r]+loss)/10000.0) - floor(data.lost[r]/10000.0)) * 0.01
		data.lost[r] += loss
	var thought = level("思考") > 0 and (force_thought or randf() < 0.05 * (level("思考") + level("反思")))
	if thought:
		var times = 1 + (floori(data.bugs / 100.0) if item("缺陷美") else 0)
		bonus[kind] = times * maxi(1, level("总结") * 2)
		gains[kind] += bonus[kind]
		for i in times:
			effect.emit("思考")
			data.thoughts += 1
			if level("反向推导") and data.thoughts % 50 == 0:
				data.deduced[kind] += 10
			if level("反思") and randf() < cfg.reflect_bug_chance:
				add_bug("反思", 1, index)
	for r in 2:
		if item("近似值") and gains[r] > 0:
			var unit = pow(10, item("近似值") - 1)
			rounding[r] = ceil(gains[r] / unit) * unit - gains[r]
			gains[r] += rounding[r]
		if offline:
			gains[r] *= 0.5
		data.stock[r] += gains[r]
	var rank = item("自迭代")
	if rank:
		var learned = learning_step(rank)
		var old = floori(data.learning + 1e-9)
		data.learning += learned
		if floori(data.learning + 1e-9) > old:
			add_bug("自迭代", 1, index)
	data.boards[index].last = gains
	data.boards[index].count += 1
	if not offline:
		stats.record(index, gains, losses, bonus, rounding, source, highest)
		produced.emit(index, path.duplicate(), gains, automatic, thought, losses)

func select(index, point):
	if speed == 0 or index == data.running or index >= board_count() or point < 0 or point >= grid()*grid():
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
	if data.running >= 0:
		data.boards[data.running].progress.clear()
	data.running = -1
	data.ticks = 0
	data.elapsed = 0.0
	data.dead = false
	data.lock = 0.0

func toggle(index):
	if index < 0 or index >= board_count() or data.lock > 0 or not level("循环") or data.boards[index].target.size() != required():
		return
	var start = data.running != index
	stop()
	stats.reset_clicks()
	if start:
		data.running = index
		data.boards[index].selection.clear()
	changed.emit()

func dead_loop():
	if level("死循环") and data.running >= 0 and data.lock <= 0:
		data.dead = not data.dead
		data.lock = 180.0 if data.dead else 0.0
		changed.emit()

func stage():
	var n = 0
	while n < 5 and data.ticks >= pow(5, n+1):
		n += 1
	return n

func interval():
	var factor = 1.0
	if level("内存记忆"):
		factor -= (0.25 + 0.05 * (level("内存记忆") - 1)) * stage() / 5.0
	return cfg.loop_interval * factor / (1.0 + level("指令优化") * 0.2)

func tick():
	var index = data.running
	var board = data.boards[index]
	data.ticks += 1
	var code = item("代码优化")
	var expected = cfg.code_click_factor * code * code
	var extra = floori(expected) + int(randf() < fmod(expected,1.0))
	var available = board.target.size() - board.progress.size() - 1
	if code < 5:
		extra = mini(extra, available)
	var recursive = 0
	if extra:
		effect.emit("代码优化")
		if level("无限递归"):
			while randf() < clampf(cfg.recursive_chance,0,0.9999):
				extra += 1
				recursive += 1
				effect.emit("无限递归")
				data.recursions += 1
				if data.recursions % 100 == 0:
					add_bug("无限递归", 1, index)
	for i in 1 + extra:
		if not offline:
			stats.clicks[int(i>0)] += 1
		board.progress.append(board.target[board.progress.size()])
		if board.progress.size() == board.target.size():
			var source = "自动循环"
			if i > 0:
				source += "/代码优化"
			if i > 1 and i <= recursive + 1:
				source += "/无限递归"
			settle(index, board.progress, true, source)
			board.progress.clear()
			if code < 5:
				break

func advance(seconds):
	if data.running < 0 or seconds <= 0:
		return
	data.elapsed += seconds
	data.lock = maxf(0, data.lock - seconds)
	# Keep unprocessed time for the following frame.
	var steps = 0
	while data.elapsed+1e-9 >= interval() and steps < 400:
		data.elapsed = maxf(0,data.elapsed-interval())
		tick()
		if not offline:
			stats.record_tick(data,data.elapsed)
		steps += 1
