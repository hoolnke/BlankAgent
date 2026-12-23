extends RefCounted

const Data = preload("res://core/slot_data.gd")

static func valid(saved,game,titles,colors):
	if not Data.subset(saved.order,titles) or not Data.subset(saved.get("stack",[]),titles):
		return false
	if not game.cfg.items.has(saved.get("item","代码优化")):
		return false
	for entry in saved.missing_windows.values():
		if entry.has("windows") and not valid_window(entry.windows):
			return false
		if entry.has("icons") and not valid_icon(entry.icons):
			return false
	for id in saved.windows:
		if id not in titles or not valid_window(saved.windows[id]):
			return false
	for id in saved.icons:
		if id not in titles or not valid_icon(saved.icons[id]):
			return false
	if not Data.number(saved.prefs.get("缩放",100)) or saved.prefs.get("缩放",100)<=0 or saved.prefs.get("背景",0) not in range(colors):
		return false
	return true

static func valid_window(win):
	return win is Dictionary and win.get("r") is Rect2 and win.r.is_finite() and win.get("mini") is bool and win.get("max") is bool

static func valid_icon(position):
	return position is Vector2 and position.is_finite()

# Keep the legacy v1/v2 projections even if a software module is absent.
static func preferences(saved):
	var result = {}
	for key in ["tabs","trees","tab","unread","analysis","calculator","missing_windows"]:
		if saved.has(key):
			result[key] = saved[key]
	return result

static func retain_on_reset(state,clean):
	for key in ["trees","calculator","analysis","missing_windows"]:
		if state.has(key):
			clean[key] = state[key]

static func include_missing(state):
	var missing = state.get("missing_windows",{})
	state.erase("missing_windows")
	for title in missing:
		var entry = missing[title]
		if not entry.id or state.window_ids.has(title) or state.window_ids.values().has(entry.id):
			continue
		state.window_ids[title] = entry.id
		for key in ["windows","icons"]:
			if entry.has(key):
				state[key][title] = entry[key]
