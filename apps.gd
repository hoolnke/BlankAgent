extends "res://analyzer.gd"
var sound = preload("res://sound.gd").new()
var prefs = {"缩放":100,"飞行动画":true,"吸附":true,"飘字":true,"自动粒子":true,"音效":true,"扫描线":true,"背景":0}
var displayed = [0.0,0.0]
var slot = 1
var tab = 0
var tab_order = [0,1,2]
var pan = Vector2.ZERO
var zoom = 1.0
var tree_area = Rect2()
var selected = "感知+"
var item_key = "代码优化"
var focus_kind = 0
var note = ""
var note_time = 0.0
var dragging = ""
var drag_id = ""
var drag_origin = Vector2.ZERO
var drag_data
var board_areas = {}
var background_colors = [Color("050e0c"),Color("010503"),Color("0c161e"),Color("18201e")]
var tabs = ["点","线","Bug"]

func notify_user(message):
	note = message
	note_time = 2.5

func info(content,x,y,w,lines=3):
	draw_multiline_string(face,Vector2(x,y+face.get_ascent(14)),content,0,w,14,lines,DIM)

var resource_centers = {}
var icon_flash = [0.0,0.0,0.0]
var switch_flash = [0.0,0.0]
var stage_flash = 0.0
var stage_seen = 0
var tab_states = {}
var unread = []
var tab_flash = 0.0
var tab_width = 0.0
var held = {}
var auto_paths = {}
var bug_flash = 0.0
const SIZES = [75,90,100,110,125,150]

func resource_layout(w,h):
	var ids = game.stats.seen
	var vertical = w < 3.2*h or w < ids.size()*152 or ids.size()<2
	var step = (h-8 if vertical else w-12)/maxi(1,ids.size())
	for i in ids.size():
		var r = ids[i]
		resource_centers[r] = Vector2(27,4+step*(i+0.5)) if vertical else Vector2(22+i*step,h/2)
	return vertical

func resources(w,h):
	var vertical = resource_layout(w,h)
	var ids = game.stats.seen
	var width = w if vertical else (w-12)/maxi(1,ids.size())
	for r in ids:
		var p = resource_centers[r]
		var c = RES_COLORS[r]
		var pulse = icon_flash[r]
		if pulse > 0:
			draw_circle(p,12+pulse*3,Color(c,0.18*pulse),true,-1,true)
		resource_shape(r,p,7+2*pulse,-0.65,c.lerp(Color.WHITE,pulse))
		var count = number(displayed[r]) if r<2 else str(game.data.bugs)
		var x = p.x+17
		if vertical and w>=300:
			label(RES_NAMES[r],x,p.y-11,15,c)
			label(count,x+46,p.y-17,24,TEXT,w-202,0,mono)
			label(rate_text(r),w-116,p.y-11,16,c,96,2,mono)
		else:
			label(count,x,p.y-20,16,TEXT,width-44,0,mono)
			label(rate_text(r),x,p.y+1,13,c,width-44,0,mono)
		hint(Rect2(p.x-15,p.y-20,width-20,40),RES_NAMES[r]+"    "+rate_hint(r))

func point_pos(rect,point):
	if game.grid() == 1:
		return rect.get_center()
	var gap = minf(game.cfg.board.max_gap,minf(rect.size.x,rect.size.y)*0.55)
	return rect.get_center()+Vector2(point%2-0.5,floori(point/2.0)-0.5)*gap

func radius(area):
	return clampf(game.cfg.point_radius*minf(area.size.x,area.size.y)/331.0,5,16)

func nearest_point(area,pos):
	if not area.has_point(pos):
		return -1
	var nearest = -1
	var dist = radius(area)*game.cfg.hit_scale
	for i in game.grid()*game.grid():
		var d = point_pos(area,i).distance_to(pos)
		if d < dist:
			nearest = i
			dist = d
	return nearest

func toggle_loop(index):
	var old = game.data.running
	game.toggle(index)
	if old != game.data.running:
		if old>=0:
			switch_flash[old] = 0.2
		if game.data.running>=0:
			switch_flash[index] = 0.2
		stage_seen = 0
		stage_flash = 0.0

func board_view(w,h,index):
	var d = game.data
	var b = d.boards[index]
	var auto = index == d.running
	var sel = b.progress if auto else b.selection
	var compact = w<450 or h<330
	var footer = 56 if compact else 73
	var area = Rect2(14,40,w-28,h-40-footer)
	board_areas[index] = area
	label("%d × %d" % [game.grid(),game.grid()],18,9,15,GREEN)
	label("选点  %d / %d" % [sel.size(),game.required()],85,10,14,DIM)
	label("循环中" if auto else "手动",w-122,10,14,AQUA if auto else DIM,104,2)
	fill(area,Color("030906"),EDGE)
	var rad = radius(area)
	var over = nearest_point(area,hover) if not auto else -1
	if not auto and sel.size() and over>=0 and not sel.has(over):
		draw_line(point_pos(area,sel[0]),point_pos(area,over),Color(GREEN,0.4),1.6*rad,true)
	var completed = auto_paths.get(index,{})
	if auto and completed and completed.path.size()==2:
		draw_line(point_pos(area,completed.path[0]),point_pos(area,completed.path[1]),GREEN,1.6*rad,true)
	for i in game.grid()*game.grid():
		var chosen = sel.has(i) and completed.is_empty()
		var c = Color("ffe550") if chosen else (Color("c8ffcd") if over==i else GREEN)
		var factor = 1.25 if chosen else (1.15 if over==i else 1.0)
		draw_circle(point_pos(area,i),rad*factor,c,true,-1,true)
	if not auto:
		actions.append([area,Callable(self,"start_drawing").bind(index),""])
	if not compact:
		var space = w-(249 if auto and game.level("死循环") else 151)
		label("+"+number(b.last[0])+" 点   +"+number(b.last[1])+" 线",16,h-61,14,TEXT,space)
		if auto:
			var base = game.stats.click_rate(0)
			var extra = game.stats.click_rate(1)
			label(number(base+extra)+" 次/s",16,h-32,14,AQUA)
			hint(Rect2(14,h-35,109,27),"基础 "+number(base)+"    额外 "+number(extra)+" 次/s")
		else:
			label("已结算  "+str(b.count),16,h-32,13,DIM)
		if game.level("内存记忆"):
			var stage = game.stage() if auto else 0
			for i in 5:
				var color = GREEN if i<stage else EDGE
				if auto and stage_flash>0 and i<stage:
					color = color.lerp(Color.WHITE,absf(sin(stage_flash*16)))
				fill(Rect2(126+i*13,h-27,9,9),color)
	if game.level("循环"):
		var enabled = not b.target.is_empty() and d.lock<=0
		var rect = Rect2(w-132,h-footer/2.0-17,116,34)
		button(rect,"停止循环" if auto else "开始循环",toggle_loop.bind(index),auto,enabled)
		if switch_flash[index]>0:
			var c = Color(Color.WHITE if auto else GREEN,switch_flash[index]*5)
			draw_rect(rect,c,false,2)
		if auto and game.level("死循环"):
			var text = "%d s" % ceili(d.lock) if d.lock>0 else ("解除锁定" if d.dead else "死循环")
			button(Rect2(w-235,rect.position.y,92,34),text,game.dead_loop,d.dead,d.lock<=0)
	if auto:
		fill(Rect2(14,area.end.y,area.size.x*minf(1,d.elapsed/game.interval()),2),AQUA)
		if stage_flash>0:
			var phase = 1-stage_flash/0.6
			var pos = area.position+Vector2(phase*(area.size.x-58),0)
			draw_line(pos,pos+Vector2(58,0),GREEN,2)

func remember_tree():
	tab_states[tab] = {"zoom":zoom,"pan":pan,"selected":selected}

func restore_tree(id):
	tab = id
	var state = tab_states.get(id,{"zoom":1.0,"pan":Vector2.ZERO,"selected":["感知+","循环","异常"][id]})
	zoom = state.zoom
	pan = state.pan
	selected = state.selected

func choose_tab(id):
	remember_tree()
	restore_tree(id)
	unread.erase(id)
	dragging = "tab"
	drag_data = id

func reveal_tabs():
	for id in [1,2]:
		var unlocked = game.data.started if id==1 else (game.data.bugs>0 or game.stats.seen.has(2))
		if unlocked and not tab_order.has(id):
			tab_order.append(id)
			unread.append(id)
			tab_flash = 1.2

func select_tech(key):
	selected = key
	dragging = "pan"
	drag_data = pan

func begin_upgrade(key,amount,rect):
	game.change_level(key,amount)
	held = {"key":key,"delta":amount,"rect":rect,"window":drag_id,"age":0.0,"next":0.4}

func tech_view(w,h):
	var d = game.data
	tab_width = minf(126,(w-28)/tab_order.size())
	for i in tab_order.size():
		var id = tab_order[i]
		var rect = Rect2(14+i*tab_width,10,tab_width-3,38)
		var active = id==tab
		fill(rect,INK if active else Color("10291f"),GREEN if active else EDGE)
		resource_shape(id,rect.get_center(),7,-0.7)
		if unread.has(id):
			draw_circle(rect.end-Vector2(11,27),3+absf(sin(tab_flash*10))*2,AMBER)
		actions.append([rect,choose_tab.bind(id),tabs[id]+"科技"])
	var side = clampf(w*0.29,212,350)
	tree_area = Rect2(14,47,w-side-36,h-61)
	fill(tree_area,INK,EDGE)
	fill(Rect2(15+tab_order.find(tab)*tab_width,46,tab_width-5,3),INK)
	actions.append([tree_area,Callable(self,"start_pan"),""])
	var cols = maxi(1,int((tree_area.size.x-12)/(145*zoom)))
	var cell = Vector2(minf((tree_area.size.x-14)/cols,178*zoom),84*zoom)
	var keys = []
	for key in game.tech:
		if game.tech[key].tab == tab:
			if key == "新世界" and not game.level("感知+"):
				continue
			if tab == 2 and game.tech[key].need > d.bugs and keys.size() and game.tech[keys.back()].need > d.bugs:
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
		var active = key == selected
		var c = GREEN if game.level(key)>0 else DIM
		fill(rect,Color("173a27") if active else PANEL,GREEN if active else EDGE)
		label(key,pos.x+9,pos.y+6,15,TEXT if active else c,rect.size.x-12)
		var status = str(game.level(key))+" / "+str(int(entry.max))
		if tab==2:
			status = str(int(entry.need))+" Bug" if not game.level(key) else "已激活"
		label(status,pos.x+9,rect.end.y-24,13,AMBER if tab==2 else DIM)
		if rect.size.y>60 and tab!=2:
			var track=Rect2(pos.x+10,rect.end.y-31,rect.size.x-20,2)
			fill(track,EDGE)
			track.size.x *= game.level(key)/float(entry.max)
			fill(track,GREEN)
		actions.append([rect,select_tech.bind(key),""])
	var entry = game.tech[selected]
	var x = w-side
	var full = game.level(selected)>=entry.max
	var allowed = entry.need<=d.bugs and not full and (selected!="新世界" or game.level("感知+"))
	fill(Rect2(x-6,47,side-8,h-61),Color("0c201a"),EDGE)
	x+=9
	side-=22
	label(selected,x,67,21,GREEN)
	label("Lv. %d / %d" % [game.level(selected),entry.max],x,108,16,TEXT)
	var upgrade_rect = Rect2(x,148,side-16,34)
	button(upgrade_rect,"已满级" if full else "免费升级",begin_upgrade.bind(selected,1,upgrade_rect),full,allowed)
	info(entry.detail,x,208,side-18,10)
	draw_multiline_string(face,Vector2(x,h-65),entry.quote,0,side-20,13,3,AQUA)

func choose_item(key):
	item_key = key

func place_at(origin):
	var msg = game.place(item_key,origin,focus_kind)
	if msg:
		notify_user(msg)

func remove_item():
	game.data.placed.erase(item_key)
	game.changed.emit()

func merge_item():
	if not game.merge(item_key):
		notify_user("内存不足，可卸下后合成")

func library(w,h):
	var d = game.data
	var cfg = game.cfg
	var item = cfg.items[item_key]
	var bag = d.bag.get(item_key,{"rank":0,"copies":0})
	label("内存   %d / %d B" % [game.used_memory(),game.capacity()],18,14,16,AQUA)
	label("测试规格",w-94,16,13,DIM)
	var i = 0
	for key in cfg.items:
		var count = d.bag.get(key,{"rank":0}).rank
		var text = key+"  "+str(count)
		if game.item(key):
			text = "◆ "+text
		button(Rect2(16,53+i*41,140,35),text,choose_item.bind(key),key==item_key)
		i+=1
	var cells = game.occupied()
	var cell = minf((w-194)/cfg.test_grid[0],(h-230)/cfg.test_grid[1])
	var neighbors = []
	for p in cells:
		if cfg.items[cells[p]].get("plugin",false):
			for n in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
				if cells.has(p+n):
					neighbors.append(p+n)
	for x in int(cfg.test_grid[0]):
		for y in int(cfg.test_grid[1]):
			var origin = Vector2i(x,y)
			var key = cells.get(origin,"")
			var r = Rect2(175+x*cell,54+y*cell,cell-3,cell-3)
			button(r,key.left(2),place_at.bind(origin),key==item_key)
			if neighbors.has(origin):
				draw_rect(r,AMBER,false,2)
	var base = h-161
	label(item_key+"    Lv. "+str(bag.rank)+"     "+str(int(item.bytes))+" B / 份",175,base,15,GREEN)
	if item_key == "自迭代":
		var equipped = game.item(item_key)
		var status = "已装备" if equipped else "未装备 · 未生效"
		label("%s    累计 %.4f    生效 %.4f" % [status,d.learning,game.active_learning()],175,base+26,14,AQUA,w-192)
		label("每次 +%.4f    距下个 Bug %.4f" % [game.learning_step(equipped),game.learning_gap()],175,base+50,14,TEXT,w-192)
		label("累计产生 %d Bug    每满 1 熟练度产生 1 Bug" % d.sources.get("自迭代",0),175,base+73,13,DIM,w-192)
	else:
		info(item.desc,175,base+29,w-192,3)
	for tile in item.tiles:
		fill(Rect2(21+tile[0]*16,h-106+tile[1]*16,13,13),AQUA)
	if item_key=="过拟合":
		var target = d.focus if d.focus>=0 else focus_kind
		button(Rect2(69,h-111,86,34),"目标 "+["点","线"][target],func(): focus_kind=1-focus_kind,false,d.focus<0)
	var price = 1 << bag.rank
	label("余量 "+str(bag.copies),16,h-48,14,DIM)
	button(Rect2(144,h-56,142,35),"合成  ×"+str(price),merge_item,false,bag.rank>0 and bag.rank<item.max and bag.copies>=price)
	button(Rect2(298,h-56,88,35),"卸下",remove_item,false,game.item(item_key)>0)
	button(Rect2(w-135,h-56,119,35),"调试获取",Callable(self,"open_window").bind("调试"))

func change_bug(n):
	if n>0:
		game.add_bug("调试",n)
	else:
		game.data.bugs = maxi(0,game.data.bugs+n)

func debug_view(w,h):
	var d = game.data
	label("模拟速度",18,18,15,DIM)
	var x=110
	for speed in [0,0.5,1,5,20]:
		button(Rect2(x,13,64,32),"暂停" if speed==0 else str(speed)+"×",func():game.speed=speed,game.speed==speed,not simulation_paused)
		x+=69
	label("Bug    "+str(d.bugs),18,70,16,AMBER)
	x=158
	for n in [-100,-1,1,10,100]:
		button(Rect2(x,64,56,32),str(n) if n<0 else "+"+str(n),change_bug.bind(n))
		x+=60
	label("频率   "+number(d.hz)+" Hz",18,115,15,TEXT)
	button(Rect2(255,111,94,32),"÷ 10",func():d.hz=maxf(2,d.hz/10))
	button(Rect2(360,111,94,32),"× 10",func():d.hz=minf(2e12,d.hz*10))
	button(Rect2(18,162,204,34),"忽略 Bug 损失",func():game.skip_loss=not game.skip_loss,game.skip_loss)
	button(Rect2(233,162,221,34),"强制已解锁的思考",func():game.force_thought=not game.force_thought,game.force_thought)
	label("科技    "+selected+"   Lv. "+str(game.level(selected)),18,218,15,TEXT)
	var down = Rect2(338,212,116,32)
	button(down,"降一级",begin_upgrade.bind(selected,-1,down),false,game.level(selected)>0)
	label("知识与插件",18,265,15,DIM)
	var i=0
	for key in game.cfg.items:
		var step = (w-30)/4.0
		button(Rect2(16+(i%4)*step,296+floori(i/4.0)*40,step-6,34),key,choose_item.bind(key),key==item_key)
		i+=1
	button(Rect2(18,389,127,33),"获取 1 份",game.grant.bind(item_key,1))
	button(Rect2(154,389,139,33),"获取 1023 份",game.grant.bind(item_key,1023))
	button(Rect2(304,389,150,33),"打开知识库",Callable(self,"open_window").bind("知识库"))
	label("实际损失    "+number(d.lost[0])+" 点   "+number(d.lost[1])+" 线",18,445,14,AMBER,w-36)
	label("思考 "+str(d.thoughts)+"    递归 "+str(d.recursions)+"    自迭代 "+str(snappedf(d.learning,0.0001)),18,475,14,TEXT,w-36)
	var sources = []
	for source in d.sources:
		sources.append(source+" "+str(d.sources[source]))
	label("Bug 来源    "+"   ".join(sources),18,506,13,DIM,w-36)
	label("清零进度",18,540,14,AMBER)
	for target in range(1,4):
		button(Rect2(107+(target-1)*116,533,106,32),"存档 "+str(target),Callable(self,"ask_reset").bind(target))

func settings(w,h):
	var y=18
	for key in ["吸附","飘字","飞行动画","自动粒子","音效","扫描线"]:
		label(key,18,y+4,16)
		button(Rect2(w-108,y,88,30),"开启" if prefs[key] else "关闭",Callable(self,"toggle_preference").bind(key),prefs[key],key!="自动粒子" or prefs["飞行动画"])
		y+=36
	label("桌面底色",18,y+6,15)
	for i in background_colors.size():
		var r = Rect2(w-185+i*43,y,36,32)
		fill(r,background_colors[i],GREEN if i==prefs["背景"] else EDGE)
		actions.append([r,func():prefs["背景"]=i,""])
	y+=46
	label("界面缩放",18,y+4,15)
	for i in SIZES.size():
		var width = (w-116)/6
		button(Rect2(100+i*width,y,width-3,32),str(SIZES[i])+"%",Callable(self,"set_ui_scale").bind(SIZES[i]),prefs["缩放"]==SIZES[i])
	y+=46
	label("自动存档",18,y,16,AQUA)
	for i in range(1,4):
		var r=Rect2(18+(i-1)*(w-30)/3,y+37,(w-30)/3-7,38)
		button(r,"存档 "+str(i),Callable(self,"switch_slot").bind(i),slot==i)
	button(Rect2(18,h-60,134,38),"立即保存",Callable(self,"save_slot"))
	label(ProjectSettings.get_setting("application/config/version"),w-181,h-52,14,DIM,161,2,mono)
