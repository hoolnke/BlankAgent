extends RefCounted

static func stop(game):
	game.yield_cache.clear()
	if game.data.running >= 0:
		game.data.boards[game.data.running].progress.clear()
	game.data.running = -1
	game.data.ticks = 0
	game.data.elapsed = 0.0
	game.data.dead = false
	game.data.lock = 0.0

static func toggle(game, index):
	if index < 0 or index >= game.board_count() or game.data.lock > 0 or not game.level("循环") or game.data.boards[index].target.size() != game.required():
		return
	var start = game.data.running != index
	stop(game)
	game.stats.reset_clicks()
	if start:
		game.data.running = index
		game.data.boards[index].selection.clear()
	game.notify_change()

static func dead_loop(game):
	if game.level("死循环") and game.data.running >= 0 and game.data.lock <= 0:
		game.data.dead = not game.data.dead
		game.data.lock = 180.0 if game.data.dead else 0.0
		game.notify_change()

static func stage(game):
	var n = 0
	while n < 5 and game.data.ticks >= pow(5, n+1):
		n += 1
	return n

static func interval(game):
	var factor = 1.0
	if game.level("内存记忆"):
		factor -= (0.25 + 0.05 * (game.level("内存记忆") - 1)) * stage(game) / 5.0
	return game.cfg.loop_interval * factor / (1.0 + game.level("指令优化") * 0.2)

static func tick(game):
	var index = game.data.running
	var board = game.data.boards[index]
	game.data.ticks += 1
	var code = game.item("代码优化")
	var expected = game.cfg.code_click_factor * code * code
	var extra = floori(expected) + int(code>0 and game.random.stream("core.code_optimization").randf() < fmod(expected,1.0))
	var available = board.target.size() - board.progress.size() - 1
	if code < 5:
		extra = mini(extra, available)
	var recursive = 0
	if extra:
		game.effect.emit("代码优化")
		if game.level("无限递归"):
			while game.random.stream("core.infinite_recursion").randf() < clampf(game.cfg.recursive_chance,0,0.9999):
				extra += 1
				recursive += 1
				game.effect.emit("无限递归")
				game.data.recursions += 1
				if game.data.recursions % 100 == 0:
					game.add_bug("无限递归", 1, index)
	for i in 1 + extra:
		if not game.offline:
			game.stats.clicks[int(i>0)] += 1
		board.progress.append(board.target[board.progress.size()])
		if board.progress.size() == board.target.size():
			var source = "自动循环"
			if i > 0:
				source += "/代码优化"
			if i > 1 and i <= recursive + 1:
				source += "/无限递归"
			game.settle(index, board.progress, true, source)
			board.progress.clear()
			if code < 5:
				break
