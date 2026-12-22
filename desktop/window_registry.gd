extends RefCounted

const Settings = preload("res://apps/settings.gd")

var apps = {}
var by_id = {}
var boards = []
var initial = []
var icon_order = []

func register(id,title,minimum,rect,draw,opened = false,handlers = {}):
	if by_id.has(id) or apps.has(title) or not draw.is_valid():
		push_error("软件注册失败 "+id+" / "+title)
		return false
	apps[title] = {"id":id,"minimum":minimum,"rect":rect,"draw":draw,"handlers":handlers}
	by_id[id] = title
	icon_order.append(title)
	if opened:
		initial.append(title)
	return true

func install(desktop,screen,packs):
	apps.clear()
	by_id.clear()
	boards.clear()
	initial.clear()
	icon_order.clear()
	var width = minf(640,screen.x*0.345)
	var x = minf(width+152,maxf(120,screen.x-710))
	var tree = Rect2(x,64,minf(1200,screen.x-x-30),minf(800,screen.y-86))
	var calculator = Rect2((screen-Vector2(1400,900)).max(Vector2.ZERO)/2,Vector2(1400,900))
	register("core.resources","资源",Vector2(192,180),Rect2(128,64,minf(width,480),240),desktop.resources,true)
	register("core.technology","科技树",Vector2(680,528),tree,desktop.tech_view,true)
	register("core.library","知识库",Vector2(572,542),Rect2(320,124,900,650),desktop.library)
	register("core.debug","调试",Vector2(493,610),Rect2(190,82,640,720),desktop.debug_view)
	register("core.settings","系统",Vector2(516,538),Rect2(340,128,720,540),Settings.draw.bind(desktop))
	register("core.analyzer",desktop.ANALYZER,Vector2(730,605),Rect2(240,90,1200,800),desktop.analyzer_view)
	register("core.calculator",desktop.CALCULATOR,Vector2(760,600),calculator,desktop.calculator_view,false,
		{"input":desktop.calculator_input,"close":desktop.calc_page_change.bind(0)})
	for i in desktop.game.data.boards.size():
		var title = "点阵 %02d" % (i+1)
		var rect = Rect2(128,324,width,480) if not i else Rect2(410,240,640,480)
		register("core.board."+str(i),title,Vector2(286,250),rect,desktop.board_view.bind(i),i==0)
		boards.append(title)
	for pack in packs:
		for app in pack.get("apps",[]):
			var handlers = {}
			for key in ["input","close"]:
				if app.has(key):
					handlers[key] = app[key].bind(desktop)
			register(app.id,app.title,app.minimum,app.rect,app.draw.bind(desktop),false,handlers)

func identities():
	var ids = {}
	for title in apps:
		ids[title] = apps[title].id
	return ids

# Resolve saved titles through stable IDs before validating the layout.
func restore_titles(saved):
	if not saved.has("window_ids"):
		return true
	if not saved.window_ids is Dictionary:
		return false
	for field in ["windows","icons"]:
		if not saved.get(field) is Dictionary:
			return false
		var restored = {}
		for title in saved[field]:
			var id = saved.window_ids.get(title)
			if not id is String:
				return false
			if by_id.has(id):
				restored[by_id[id]] = saved[field][title]
		saved[field] = restored
	for field in ["order","stack"]:
		if not saved.get(field) is Array:
			return false
		var restored = []
		for title in saved[field]:
			var id = saved.window_ids.get(title)
			if not id is String:
				return false
			if by_id.has(id):
				restored.append(by_id[id])
		saved[field] = restored
	return true
