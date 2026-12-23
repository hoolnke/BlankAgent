extends "res://desktop/application.gd"

const Data = preload("res://core/slot_data.gd")
var tab = 0
var tab_order = [0]
var pan = Vector2.ZERO
var zoom = 1.0
var tree_area = Rect2()
var tabs = ["点","线","Bug"]
var tab_states = {}
var unread = []
var tab_flash = 0.0
var tab_width = 0.0

func setup():
	id = "core.technology"
	title = "科技树"
	minimum = Vector2(680,528)
	var screen = ui.size
	var x = minf(minf(640,screen.x*0.345)+152,maxf(120,screen.x-710))
	rect = Rect2(x,64,minf(1200,screen.x-x-30),minf(800,screen.y-86))
	opened = true

func validate(saved,candidate):
	var saved_tabs = saved.get("tabs",[0])
	if not Data.subset(saved_tabs,[0,1,2]) or saved_tabs.is_empty() or saved.get("tab",0) not in saved_tabs:
		return false
	if not Data.subset(saved.get("unread",[]),[0,1,2]):
		return false
	for id in saved.get("trees",{}):
		var tree = saved.trees[id]
		if id not in [0,1,2] or not tree is Dictionary or not candidate.tech.has(tree.get("selected")):
			return false
		if not tree.get("pan") is Vector2 or not Data.number(tree.get("zoom")) or tree.zoom<=0:
			return false
	return true

func restore(saved,cfg):
	tab_order = saved.get("tabs",[0])
	tab_states = saved.get("trees",{})
	unread = saved.get("unread",[])
	tab_flash = 0.0
	restore_tree(saved.get("tab",0))

func save(state):
	remember_tree()
	state.merge({"tabs":tab_order,"tab":tab,"trees":tab_states,"unread":unread},true)

func sync():
	reveal_tabs()

func tick(delta):
	tab_flash = maxf(0,tab_flash-delta)
	reveal_tabs()

func input(event,local):
	if event.button_index in [4,5] and tree_area.has_point(local):
		var step = 1 if event.button_index==4 else -1
		zoom = clampf(zoom+0.1*step,0.9,1.6)
		return true
	return false

func drag(pos,delta):
	if ui.dragging == "tab":
		var x = pos.x-ui.frame(title).position.x-14
		var ix = clampi(int(x/tab_width),0,tab_order.size()-1)
		tab_order.erase(ui.drag_data)
		tab_order.insert(ix,ui.drag_data)
	elif ui.dragging == "pan":
		pan = ui.drag_data+delta

func remember_tree():
	tab_states[tab] = {"zoom":zoom,"pan":pan,"selected":ui.selected}

func restore_tree(id):
	tab = id
	var state = tab_states.get(id,{"zoom":1.0,"pan":Vector2.ZERO,"selected":["感知+","循环","异常"][id]})
	zoom = state.zoom
	pan = state.pan
	ui.selected = state.selected

func choose_tab(id):
	remember_tree()
	restore_tree(id)
	unread.erase(id)
	ui.dragging = "tab"
	ui.drag_data = id

func reveal_tabs():
	for id in [1,2]:
		var unlocked = game.data.started if id==1 else (game.balance("core.bug")>0 or game.stats.seen.has(2))
		if unlocked and not tab_order.has(id):
			tab_order.append(id)
			unread.append(id)
			tab_flash = 1.2

func select_tech(key):
	ui.selected = key
	ui.dragging = "pan"
	ui.drag_data = pan

func start_pan():
	ui.dragging="pan"
	ui.drag_data=pan

func draw(w,h):
	tab_width = minf(126,(w-28)/tab_order.size())
	for i in tab_order.size():
		var id = tab_order[i]
		var rect = Rect2(14+i*tab_width,10,tab_width-3,38)
		var active = id==tab
		ui.fill(rect,ui.INK if active else Color("10291f"),ui.GREEN if active else ui.EDGE)
		ui.resource_shape(id,rect.get_center(),7,-0.7)
		if unread.has(id):
			ui.draw_circle(rect.end-Vector2(11,27),3+absf(sin(tab_flash*10))*2,ui.AMBER)
		ui.actions.append([rect,choose_tab.bind(id),tabs[id]+"科技"])
	var side = clampf(w*0.29,212,350)
	tree_area = Rect2(14,47,w-side-36,h-61)
	ui.fill(tree_area,ui.INK,ui.EDGE)
	ui.fill(Rect2(15+tab_order.find(tab)*tab_width,46,tab_width-5,3),ui.INK)
	ui.actions.append([tree_area,Callable(self,"start_pan"),""])
	var cols = maxi(1,int((tree_area.size.x-12)/(145*zoom)))
	var cell = Vector2(minf((tree_area.size.x-14)/cols,178*zoom),84*zoom)
	var keys = []
	for key in game.tech:
		if game.tech[key].tab == tab:
			if key == "新世界" and not game.level("感知+"):
				continue
			if tab == 2 and game.tech[key].need > game.balance("core.bug") and keys.size() and game.tech[keys.back()].need > game.balance("core.bug"):
				break
			keys.append(key)
	var rows = ceili(float(keys.size())/cols)
	pan = pan.clamp(Vector2(minf(0,tree_area.size.x-cell.x*cols-18),minf(0,tree_area.size.y-cell.y*rows-18)),Vector2.ZERO)
	var origin = tree_area.position+Vector2(9,10)+pan
	for i in keys.size():
		var pos = origin+Vector2(i%cols,floori(float(i)/cols))*cell
		var rect = Rect2(pos,cell-Vector2(9,10))
		var key = keys[i]
		var entry = game.tech[key]
		if not tree_area.encloses(rect):
			continue
		var active = key == ui.selected
		var c = ui.GREEN if game.level(key)>0 else ui.DIM
		ui.fill(rect,Color("173a27") if active else ui.PANEL,ui.GREEN if active else ui.EDGE)
		ui.label(entry.get("name",key),pos.x+9,pos.y+6,15,ui.TEXT if active else c,rect.size.x-12)
		var status = str(game.level(key))+" / "+str(int(entry.max))
		if tab==2:
			status = str(int(entry.need))+" Bug" if not game.level(key) else "已激活"
		ui.label(status,pos.x+9,rect.end.y-24,13,ui.AMBER if tab==2 else ui.DIM)
		if rect.size.y>60 and tab!=2:
			var track=Rect2(pos.x+10,rect.end.y-31,rect.size.x-20,2)
			ui.fill(track,ui.EDGE)
			track.size.x *= game.level(key)/float(entry.max)
			ui.fill(track,ui.GREEN)
		ui.actions.append([rect,select_tech.bind(key),""])
	var entry = game.tech[ui.selected]
	var x = w-side
	var full = game.level(ui.selected)>=entry.max
	var allowed = entry.need<=game.balance("core.bug") and not full and (ui.selected!="新世界" or game.level("感知+"))
	ui.fill(Rect2(x-6,47,side-8,h-61),Color("0c201a"),ui.EDGE)
	x+=9
	side-=22
	ui.label(entry.get("name",ui.selected),x,67,21,ui.GREEN)
	ui.label("Lv. %d / %d" % [game.level(ui.selected),entry.max],x,108,16,ui.TEXT)
	var upgrade_rect = Rect2(x,148,side-16,34)
	ui.button(upgrade_rect,"已满级" if full else "免费升级",ui.begin_upgrade.bind(ui.selected,1,upgrade_rect),full,allowed)
	ui.info(entry.detail,x,208,side-18,10)
	ui.draw_multiline_string(ui.face,Vector2(x,h-65),entry.quote,0,side-20,13,3,ui.AQUA)
