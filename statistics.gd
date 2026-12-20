extends RefCounted

# Each record contains both clocks, stock, and cumulative counters. A chart can
# change time base or averaging period without replaying production events.
const STOCK = 2
const EARNED = 5
const SPENT = 8
const LOST = 11
const BASE_CLICKS = 14
const DISPLAY_SECONDS = 0.25
const PERIODS = [1, 5, 10, 30, 60]
const TIERS = [[0.2, 60.0], [1.0, 3600.0], [60.0, 86400.0]]

var clocks = [0.0, 0.0]
var totals = []
var seen = []
var clicks = [0, 0]
var history = [[], [], []]
var recent = []
var latest = PackedFloat64Array()
var display_row = PackedFloat64Array()
var display_anchor = PackedFloat64Array()
var display_clock = -1
var display_period = 0
var seconds_ratio = 1.0
var counters_changed = false
var revision = 0
var period = 5
var clock = 0
var click_start = 0.0
var click_origin = [0, 0]

func _init():
	for i in 3:
		totals.append({"earned":0.0, "spent":0.0, "lost":0.0, "peak":0.0,
			"maximum":0.0, "count":0, "sources":{}, "windows":{}})

func save():
	return {"totals":totals, "seen":seen, "history":history, "clocks":clocks,
		"recent":recent, "clicks":clicks}

func restore(saved, data):
	if saved.is_empty():
		# Old slots only have stock, loss and board counts, never fabricate sources.
		for r in 2:
			totals[r].lost = data.lost[r]
			totals[r].earned = data.stock[r]
			if data.stock[r]>0:
				totals[r].sources["旧存档结余"] = data.stock[r]
		totals[0].count = data.boards[0].count + data.boards[1].count
		for source in data.sources:
			if source != "调试":
				credit(2,data.sources[source],source)
		if not data.sources.is_empty():
			seen.append(2)
	else:
		totals = saved.totals
		seen = saved.seen
		history = saved.history
		clocks = saved.clocks
		recent = saved.recent
		clicks = saved.clicks
	reset_clicks()
	snapshot(data, true)

func reset_clicks():
	click_start = clocks[0]
	click_origin = clicks.duplicate()
	display_clock = -1

func credit(r, amount, source, window = -1):
	counters_changed = true
	var t = totals[r]
	if amount <= 0:
		t.spent -= amount
		return
	t.earned += amount
	t.sources[source] = t.sources.get(source, 0.0) + amount
	if window >= 0:
		t.windows[window] = t.windows.get(window, 0.0) + amount

func record(index, gains, losses, bonus, rounding, source, kind):
	for r in kind+1:
		var t = totals[r]
		t.count += 1
		t.lost += losses[r]
		credit(r, maxf(0, gains[r]-bonus[r]-rounding[r]), source+"/基础生产", index)
		credit(r, bonus[r], source+"/思考", index)
		credit(r, rounding[r], source+"/近似值", index)

func advance(game_seconds, real_seconds):
	if game_seconds > 0:
		seconds_ratio = real_seconds/game_seconds
		clocks[0] += game_seconds
		clocks[1] += real_seconds

func make_row(data):
	var current = PackedFloat64Array([clocks[0], clocks[1], data.stock[0], data.stock[1], data.bugs])
	for field in ["earned", "spent", "lost"]:
		for t in totals:
			current.append(t[field])
	current.append(clicks[0])
	current.append(clicks[1])
	return current

# A frame can include several clicks. Record their simulation times, not the
# containing frame's end time, so both ends of a rolling window count the same ticks.
func record_tick(data, remaining):
	var row = make_row(data)
	row[0] -= remaining
	row[1] -= remaining*seconds_ratio
	if not recent.is_empty() and row[0] <= recent.back()[0]:
		return
	recent.append(row)
	counters_changed = false

func snapshot(data, force = false):
	var current = make_row(data)
	for r in 3:
		var amount = current[STOCK+r]
		totals[r].maximum = maxf(amount, totals[r].maximum)
		if amount > 0 and not seen.has(r):
			seen.append(r)
	latest = current
	if counters_changed or recent.is_empty():
		if not recent.is_empty() and recent.back()[0] == clocks[0]:
			recent[-1] = current
		else:
			recent.append(current)
		counters_changed = false
	while recent.size() > 2 and recent[1][0] < clocks[0]-60 and recent[1][1] < clocks[1]-60:
		recent.pop_front()
	var anchor = baseline(recent, clocks[clock]-period, clock)
	var settings_changed = display_clock != clock or display_period != period
	if force or settings_changed or clocks[1]-display_row[1] >= DISPLAY_SECONDS-1e-8:
		display_row = current
		display_anchor = anchor
		display_clock = clock
		display_period = period
	for i in TIERS.size():
		var tier = history[i]
		var step = TIERS[i][0]
		var span = TIERS[i][1]
		if tier.is_empty() or current[0]-tier.back()[0] >= step or current[1]-tier.back()[1] >= step:
			tier.append(current)
			revision += 1
		elif current[0] == tier.back()[0] and tier.back()!=current:
			tier[-1] = current
			revision += 1
		while tier.size() > 2 and tier[1][0] < clocks[0]-span and tier[1][1] < clocks[1]-span:
			tier.pop_front()
	for r in seen:
		totals[r].peak = maxf(totals[r].peak, sample_rate(current,anchor,r,EARNED))

func baseline(samples, time, axis):
	return samples[baseline_index(samples,time,axis)]

func baseline_index(samples, time, axis):
	var low = 0
	var high = samples.size()-1
	while low < high:
		var mid = (low+high+1) >> 1
		if samples[mid][axis] <= time+1e-8:
			low = mid
		else:
			high = mid-1
	return low

func rate(r, field = -1):
	return sample_rate(display_row, display_anchor, r, field)

func sample_rate(row, before, r, field = -1, exact = true):
	# The counter is a step function. Its previous change may precede the
	# window by many seconds, but that idle time is outside the denominator.
	var elapsed = minf(period,row[clock]) if exact else row[clock]-before[clock]
	if elapsed <= 0:
		return 0.0
	if field >= 0:
		return (row[field+r]-before[field+r])/elapsed
	return (row[EARNED+r]-before[EARNED+r]-row[SPENT+r]+before[SPENT+r])/elapsed

func click_rate(extra):
	var elapsed = minf(1.0, display_row[0]-click_start)
	if elapsed <= 0:
		return 0.0
	var before = baseline(recent, display_row[0]-1.0, 0)
	var field = BASE_CLICKS+extra
	return (display_row[field]-maxf(click_origin[extra], before[field])) / elapsed

func chart_rows(span, width, stock_chart):
	var samples = []
	var start = clocks[clock]-span
	# Prefer finer samples near the present, coarser samples for older intervals.
	for i in [2, 1, 0]:
		var until = history[i-1].front()[clock] if i else INF
		if until<start-period:
			continue
		var first = baseline_index(history[i],start-period,clock)
		for j in range(first,history[i].size()):
			var row = history[i][j]
			if row[clock] >= until:
				break
			samples.append(row)
	if samples.is_empty() or samples.back()[clock] < clocks[clock]:
		samples.append(latest)
	else:
		samples[-1] = latest
	var rows = []
	var next_time = start
	for row in samples:
		if row[clock] < next_time and row[clock] < clocks[clock]:
			continue
		var values = [row[clock]]
		var start_time = row[clock]-period
		# Older archives may have one full minute between snapshots.
		var exact = start_time >= recent.front()[clock] or recent.front()[clock] == 0
		var before = baseline(recent if exact else samples, start_time, clock)
		for r in 3:
			if stock_chart:
				values.append(row[STOCK+r])
			else:
				values.append(sample_rate(row,before,r,-1,exact))
		rows.append(values)
		next_time = row[clock]+span/maxf(2,width)
	return rows
