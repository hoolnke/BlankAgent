extends "res://surface.gd"

const Game = preload("res://game.gd")
var game = Game.new()
var sound = preload("res://sound.gd").new()
var prefs = {"吸附":true,"飘字":true,"自动粒子":true,"音效":true,"扫描线":true,"背景":0}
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
var history = []
var tabs = ["点","线","Bug"]

func notify_user(message):
	note = message
	note_time = 2.5

func info(content,x,y,w,lines=3):
	draw_multiline_string(face,Vector2(x,y+face.get_ascent(14)),content,0,w,14,lines,DIM)

func resources(w,h):
	var d = game.data
	var step = (w-32)/3.0
	for i in 3:
		var x = 16+step*i
		var c = [GREEN,AQUA,AMBER][i]
		label(["点","线","Bug"][i],x,15,14,c)
		label(number(displayed[i]) if i<2 else str(d.bugs),x,38,23,c,step-6,0,mono)
		if i:
			draw_line(Vector2(x-10,17),Vector2(x-10,67),EDGE)
	var y = h-28
	label("频率  "+number(d.hz)+" Hz",16,y,13,DIM)
	label("结算  "+str(d.boards[0].count+d.boards[1].count),w-185,y,13,DIM,167,2)
	if h >= 136:
		var points = PackedVector2Array()
		for i in history.size():
			points.append(Vector2(w-16-(history.size()-1-i)*(w-32)/60.0,y-9-history[i]*(h-118)))
		draw_line(Vector2(16,y-9),Vector2(w-16,y-9),EDGE)
		if points.size()>1:
			draw_polyline(points,GREEN,1.5,true)

func point_pos(rect,point):
	if game.grid() == 1:
		return rect.get_center()
	var gap = minf(rect.size.x,rect.size.y)*0.55
	return rect.get_center()+Vector2(point%2-0.5,floori(point/2.0)-0.5)*gap

func board_view(w,h,index):
	var d = game.data
	var b = d.boards[index]
	var auto = index == d.running
	var sel = b.progress if auto else b.selection
	label("%d × %d" % [game.grid(),game.grid()],18,13,15,GREEN)
	label("选点  %d / %d" % [sel.size(),game.required()],85,13,14,DIM)
	label("循环中" if auto else "手动",w-122,13,14,AQUA if auto else DIM,104,2)
	var area = Rect2(16,46,w-32,h-115)
	board_areas[index] = area
	fill(area,Color("06120e"),EDGE)
	var center = area.get_center()
	for x in range(-int(area.size.x/48),int(area.size.x/48)+1):
		for y in range(-int(area.size.y/48),int(area.size.y/48)+1):
			draw_circle(center+Vector2(x,y)*24,1,Color("183629"))
	for a in [-1,1]:
		for bsign in [-1,1]:
			var corner = center + Vector2(a,bsign)*area.size*0.5
			draw_line(corner,corner-Vector2(14*a,0),GREEN,2)
			draw_line(corner,corner-Vector2(0,14*bsign),GREEN,2)
	for i in game.grid()*game.grid():
		var p = point_pos(area,i)
		var over = p.distance_to(hover) < game.cfg.point_radius*game.cfg.hit_scale and not auto
		draw_arc(p,18 if over else 15,0,TAU,40,GREEN if over or sel.has(i) else EDGE,1,true)
		glow(p,game.cfg.point_radius,AQUA if sel.has(i) else GREEN)
	if not auto:
		actions.append([area,Callable(self,"start_drawing").bind(index),""])
	label("+"+number(b.last[0])+" 点   +"+number(b.last[1])+" 线",16,h-56,14,TEXT,w-165)
	if auto:
		label("%.3f s    记忆 %d/5" % [game.interval(),game.stage()],16,h-33,12,AQUA)
	else:
		label("已结算  "+str(b.count),16,h-33,12,DIM)
	if game.level("循环"):
		var free = d.running < 0 or auto
		var caption = "暂停循环" if auto else ("开始循环" if free else "循环占用")
		button(Rect2(w-132,h-51,116,32),caption,game.toggle.bind(index),auto,free and not b.target.is_empty() and d.lock<=0)
		if auto and game.level("死循环"):
			var locked = d.lock>0
			var text = "%d s" % ceili(d.lock) if locked else ("解除锁定" if d.dead else "死循环")
			button(Rect2(w-235,h-51,92,32),text,game.dead_loop,d.dead,not locked)
	if auto:
		fill(Rect2(16,h-69,(w-32)*minf(1,d.elapsed/game.interval()),2),AQUA)

func choose_tab(id):
	tab = id
	pan = Vector2.ZERO
	selected = ["感知+","循环","异常"][id]
	dragging = "tab"
	drag_data = id

func select_tech(key):
	selected = key
	dragging = "pan"
	drag_data = pan

func upgrade(key,delta):
	game.change_level(key,delta)
	sound.play("升级")

func tech_view(w,h):
	var d = game.data
	var tw = (w-36)/3.0
	for i in 3:
		var id = tab_order[i]
		button(Rect2(14+i*(tw+4),13,tw,32),tabs[id]+"科技",choose_tab.bind(id),tab==id)
	tree_area = Rect2(14,55,w-28,h-225)
	fill(tree_area,INK,EDGE)
	actions.append([tree_area,Callable(self,"start_pan"),""])
	var cols = maxi(2,int((tree_area.size.x-12)/145))
	var cell = Vector2((tree_area.size.x-14)/cols,clampf((tree_area.size.y-20)/4.0,64,94))*zoom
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
	var y = h-156
	var allowed = entry.need<=d.bugs and game.level(selected)<entry.max and (selected!="新世界" or game.level("感知+"))
	label(selected,16,y,19,GREEN)
	label("Lv. "+str(game.level(selected)),126,y+3,15,TEXT)
	button(Rect2(w-124,y,108,32),"已满级" if game.level(selected)>=entry.max else "免费升级",upgrade.bind(selected,1),false,allowed)
	info(entry.detail,16,y+41,w-32,4)
	label(entry.quote,16,h-36,13,AQUA,w-32)

func choose_item(key):
	item_key = key

func place_at(origin):
	var msg = game.place(item_key,origin,focus_kind)
	if msg:
		notify_user(msg)

func remove_item():
	game.data.placed.erase(item_key)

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
		button(Rect2(x,13,64,32),"暂停" if speed==0 else str(speed)+"×",func():game.speed=speed,game.speed==speed)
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
	button(Rect2(338,212,116,32),"降一级",upgrade.bind(selected,-1),false,game.level(selected)>0)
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

func settings(w,h):
	var y=18
	for key in ["吸附","飘字","自动粒子","音效","扫描线"]:
		label(key,18,y+4,16)
		button(Rect2(w-108,y,88,30),"开启" if prefs[key] else "关闭",func():prefs[key]=not prefs[key],prefs[key])
		y+=42
	label("桌面底色",18,y+6,15)
	for i in background_colors.size():
		var r = Rect2(w-185+i*43,y,36,32)
		fill(r,background_colors[i],GREEN if i==prefs["背景"] else EDGE)
		actions.append([r,func():prefs["背景"]=i,""])
	y+=64
	label("自动存档",18,y,16,AQUA)
	for i in range(1,4):
		var r=Rect2(18+(i-1)*(w-30)/3,y+37,(w-30)/3-7,38)
		button(r,"存档 "+str(i),Callable(self,"switch_slot").bind(i),slot==i)
	button(Rect2(18,h-60,134,38),"立即保存",Callable(self,"save_slot"))
	button(Rect2(w-164,h-60,145,38),"恢复初始布局",Callable(self,"reset_layout"))
