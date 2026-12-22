extends RefCounted

const Data = preload("res://core/slot_data.gd")

static func restore_analysis(analysis,columns):
	var previous = analysis.get("resource_ids",preload("res://core/content.gd").LEGACY)
	if not previous is Array or previous.is_empty():
		return false
	var current = analysis.get("current",0)
	if current not in range(previous.size()) or analysis.get("page",0) not in [0,1,2]:
		return false
	analysis.current = maxi(0,columns.find(previous[current]))
	for key in ["chosen","pins","order"]:
		if not Data.subset(analysis.get(key,[]),range(previous.size())):
			return false
		var restored = []
		for old in analysis.get(key,[]):
			var index = columns.find(previous[old])
			if index>=0 and not restored.has(index):
				restored.append(index)
		analysis[key] = restored
	if analysis.chosen.is_empty():
		analysis.chosen.append(analysis.current)
	analysis.resource_ids = columns.duplicate()
	return true

static func valid(saved,game,titles,colors):
	if not Data.subset(saved.order,titles) or not Data.subset(saved.get("stack",[]),titles):
		return false
	if not Data.subset(saved.tabs,[0,1,2]) or saved.tabs.is_empty() or saved.get("tab",0) not in saved.tabs:
		return false
	if not Data.subset(saved.get("unread",[]),[0,1,2]) or not game.cfg.items.has(saved.get("item","代码优化")):
		return false
	for id in saved.windows:
		var win = saved.windows[id]
		if id not in titles or not win is Dictionary or not win.get("r") is Rect2 or not win.r.is_finite():
			return false
		if not win.get("mini") is bool or not win.get("max") is bool:
			return false
	for id in saved.icons:
		if id not in titles or not saved.icons[id] is Vector2 or not saved.icons[id].is_finite():
			return false
	for id in saved.get("trees",{}):
		var tree = saved.trees[id]
		if id not in [0,1,2] or not tree is Dictionary or not game.tech.has(tree.get("selected")):
			return false
		if not tree.get("pan") is Vector2 or not Data.number(tree.get("zoom")) or tree.zoom<=0:
			return false
	if not Data.number(saved.prefs.get("缩放",100)) or saved.prefs.get("缩放",100)<=0 or saved.prefs.get("背景",0) not in range(colors):
		return false
	var analysis = saved.get("analysis",{})
	if not restore_analysis(analysis,game.content.columns):
		return false
	for key in ["closed","folded"]:
		if not analysis.get(key,[]) is Array:
			return false
		for value in analysis.get(key,[]):
			if not value is String:
				return false
	return true
