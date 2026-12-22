extends RefCounted

# Entries are ordered by occurrence. A real duration of zero denotes offline
# work. Keep speed boundaries so statistics can recover both clocks.
const FRAME_BUDGET = 400
const EPSILON = 1e-9
var pending = []

func append_time(seconds, real_seconds):
	if seconds <= 0:
		return
	if not pending.is_empty() and pending.back().has("seconds"):
		var last = pending.back()
		if last.real * seconds == real_seconds * last.seconds:
			last.seconds += seconds
			last.real += real_seconds
			return
	pending.append({"seconds":seconds, "real":real_seconds})

func append_command(command, args):
	pending.append({"command":command, "args":args})

func restore(entries, game):
	if not entries is Array:
		return false
	for entry in entries:
		if not entry is Dictionary:
			return false
		if entry.has("seconds"):
			for field in ["seconds","real"]:
				var duration = entry.get(field)
				if not (duration is float or duration is int) or not is_finite(duration) or duration < 0:
					return false
			if entry.seconds <= 0 or entry.has("command"):
				return false
		elif not game.valid_command(entry.get("command"),entry.get("args")):
			return false
	pending = entries
	return true

# Stop just before the last tick when an input shares its timestamp. An
# interrupted slice keeps its original mode, including after a save/reload.
func process(game, before_input = false, budget = FRAME_BUDGET):
	var offline_changed = false
	while budget > 0:
		var entry = pending.front() if not pending.is_empty() else null
		if entry != null and entry.has("command"):
			pending.pop_front()
			game.apply_command(entry.command,entry.args)
			continue
		# A command may be the final entry at an online deadline. Complete
		# that tick before stopping or changing to the offline reward rate.
		if entry == null or entry.real == 0:
			if entry == null and before_input:
				break
			if game.data.running>=0 and game.data.elapsed+EPSILON>=game.interval():
				game.data.elapsed = maxf(0.0,game.data.elapsed-game.interval())
				game.tick()
				game.stats.record_tick(game.data)
				budget -= 1
				continue
			if entry == null:
				break
		var offline = entry.real == 0
		if offline and (game.data.running < 0 or not game.item("做梦")):
			pending.pop_front()
			continue
		var exclusive = not offline and (before_input if pending.size() == 1 else pending[1].has("command"))
		var seconds = entry.seconds
		var ratio = entry.real / seconds
		game.offline = offline
		offline_changed = offline_changed or offline
		if game.data.running >= 0:
			var interval = game.interval()
			while budget > 0:
				var until_tick = maxf(0.0, interval-game.data.elapsed)
				if until_tick > seconds+EPSILON or (exclusive and until_tick >= seconds-EPSILON):
					break
				seconds = maxf(0.0,seconds-until_tick)
				game.data.elapsed = maxf(0.0,game.data.elapsed-interval)
				game.data.lock = maxf(0.0,game.data.lock-until_tick)
				if not offline:
					game.stats.advance(until_tick,until_tick*ratio)
				game.tick()
				if not offline:
					game.stats.record_tick(game.data)
				budget -= 1
				interval = game.interval()
			if budget > 0:
				game.data.elapsed += seconds
				game.data.lock = maxf(0.0,game.data.lock-seconds)
		game.offline = false
		if budget == 0 and seconds > 0:
			entry.seconds = seconds
			entry.real = seconds*ratio
			break
		if not offline:
			game.stats.advance(seconds,seconds*ratio)
		pending.pop_front()
	return offline_changed
