extends "res://apps.gd"

const TITLES = ["资源","科技树","知识库","调试","系统","点阵 01","点阵 02"]
const HEADER = 40
const MIN_SIZE = [Vector2(340,150),Vector2(470,440),Vector2(572,542),Vector2(493,593),Vector2(393,501),Vector2(397,394),Vector2(397,394)]
var windows = {}
var icons = {}
var order = []
var effects = []
var menu = Vector2(-1,-1)
var timer = 0.0
var sample_time = 0.0
var sample_count = 0
var last_time = 0
var waiting = 0.0
var test_mode = false

func _ready():
	add_child(sound)
	test_mode = "--test-demo" in OS.get_cmdline_user_args()
	Engine.max_fps = 60
	get_window().min_size = Vector2i(860,550)
	resized.connect(fit_windows)
	if not test_mode:
		var cfg = ConfigFile.new()
		if cfg.load("user://active.cfg")==OK:
			slot = clampi(cfg.get_value("save","slot",1),1,3)
	load_slot()

func reset_layout():
	var rects = [
		Rect2(120,52,480,206), Rect2(627,52,672,693), Rect2(474,100,690,563),
		Rect2(140,90,514,615),Rect2(802,120,435,532),Rect2(120,280,480,465),Rect2(650,215,485,483)]
	order = ["资源","科技树","点阵 01"]
	if game.board_count()==2:
		order.append("点阵 02")
	for i in TITLES.size():
		var id = TITLES[i]
		icons[id] = Vector2(16,42+i*88)
		windows[id] = {"r":rects[i],"mini":false,"max":false}
	fit_windows()

func fit_windows():
	for key in windows:
		var r = windows[key].r
		r.size = r.size.max(MIN_SIZE[TITLES.find(key)]).min(size)
		r.position = r.position.clamp(Vector2(78-r.size.x,0), Vector2(size.x-78,size.y-HEADER))
		windows[key].r = r
		icons[key] = icons[key].clamp(Vector2.ZERO,size-Vector2(83,80))

func sync_windows():
	if game.board_count()==2 and not order.has("点阵 02"):
		open_window("点阵 02")
	if game.board_count()==1:
		order.erase("点阵 02")
	if not game.level("微观世界"):
		for win in windows.values():
			win.mini = false

func open_window(id):
	windows[id].mini = false
	order.erase(id)
	order.append(id)

func frame(id):
	return Rect2(Vector2.ZERO,size) if windows[id].max else windows[id].r

func show_app(id):
	dragging = "icon"
	drag_id = id
	drag_data = icons[id]

func minimize(id):
	windows[id].mini = true

func maximize(id):
	windows[id].max = not windows[id].max

func close_app(id):
	order.erase(id)

func draw_window(id):
	var win = windows[id]
	var r = frame(id)
	var x = r.position.x
	var y = r.position.y
	var w = r.size.x
	var h = r.size.y
	var active = order.back()==id
	fill(Rect2(r.position+Vector2(6,7),r.size),Color(0,0,0,0.4))
	fill(r,PANEL,GREEN if active else EDGE)
	fill(Rect2(x+1,y+1,w-2,HEADER-2),Color("163428") if active else Color("10261e"))
	glyph(id,Vector2(x+25,y+20),GREEN)
	label(id,x+50,y+9,16,TEXT)
	var right=x+w-38
	if not id.begins_with("点阵"):
		button(Rect2(right,y+6,29,27),"×",close_app.bind(id),false,true,"关闭")
		right-=36
	button(Rect2(right,y+6,29,27),"□",maximize.bind(id),false,true,"还原" if win.max else "最大化")
	if game.level("微观世界"):
		button(Rect2(right-36,y+6,29,27),"−",minimize.bind(id),false,true,"最小化")
	var offset = r.position+Vector2(0,HEADER)
	var start=actions.size()
	draw_set_transform(offset)
	hover-=offset
	match id:
		"资源": resources(w,h-HEADER)
		"科技树": tech_view(w,h-HEADER)
		"知识库": library(w,h-HEADER)
		"调试": debug_view(w,h-HEADER)
		"系统": settings(w,h-HEADER)
		_: board_view(w,h-HEADER,TITLES.find(id)-5)
	hover+=offset
	draw_set_transform(Vector2.ZERO)
	for i in range(start,actions.size()):
		actions[i][0].position+=offset
	if not win.max:
		for s in [6,10,14]:
			draw_line(r.end-Vector2(s,3),r.end-Vector2(3,s),DIM)

func _draw():
	actions.clear()
	hover=get_local_mouse_position()
	if not game.data.started:
		fill(Rect2(Vector2.ZERO,size),Color.BLACK)
		glow(size/2,game.cfg.point_radius*(1.0+0.04*sin(Time.get_ticks_msec()/350.0)),GREEN)
		return
	fill(Rect2(Vector2.ZERO,size),background_colors[prefs["背景"]])
	label("空白智能体",24,12,15,GREEN)
	label("SLOT 0"+str(slot)+"   /   "+str(game.speed)+"×",size.x-318,12,15,DIM,291,2,mono)
	for id in TITLES:
		if id.begins_with("点阵") and not (order.has(id) and windows[id].mini):
			continue
		var pos=icons[id]
		var r = Rect2(pos,Vector2(82,78))
		if r.has_point(hover) or windows[id].mini:
			fill(r,Color("12291f"),EDGE)
		glyph(id,pos+Vector2(41,28),GREEN if order.has(id) else DIM)
		label(id,pos.x,pos.y+49,14,TEXT,82,1)
		actions.append([r,show_app.bind(id),""])
	for id in order:
		if windows[id].mini:
			continue
		actions.append([frame(id),Callable(),""])
		draw_window(id)
	draw_effects()
	if prefs["扫描线"]:
		for y in range(0,int(size.y),4):
			draw_line(Vector2(0,y),Vector2(size.x,y),Color(0,0,0,0.056))
	if menu.x>=0:
		fill(Rect2(menu,Vector2(152,49)),PANEL,EDGE)
		label("暂无可用操作",menu.x+19,menu.y+13,14,DIM)
	var act=action_at(hover)
	if act and act[2]:
		var p=hover.clamp(Vector2.ZERO,size-Vector2(110,65))+Vector2(8,22)
		fill(Rect2(p,Vector2(92,31)),INK,EDGE)
		label(act[2],p.x+10,p.y+5,14,TEXT)
	if note_time>0:
		fill(Rect2(size.x/2-200,size.y-49,400,38),INK,EDGE)
		label(note,size.x/2-200,size.y-41,15,GREEN,400,1)

func start_pan():
	dragging="pan"
	drag_data=pan

func start_drawing(index):
	dragging="draw"
	drag_data=index
	touch_point(drag_origin,index)

func touch_point(pos,index):
	var id = TITLES[index+5]
	var local=pos-frame(id).position-Vector2(0,HEADER)
	var area=board_areas[index]
	if not area.has_point(local):
		return
	var nearest=-1
	var distance=game.cfg.hit_scale*game.cfg.point_radius
	for i in game.grid()*game.grid():
		var d=point_pos(area,i).distance_to(local)
		if d < distance:
			nearest=i
			distance=d
	if nearest>=0:
		var previous = game.data.boards[index].count
		game.select(index,nearest)
		if game.data.boards[index].count>previous:
			dragging=""

func top_at(pos):
	for i in range(order.size()-1,-1,-1):
		var id=order[i]
		if not windows[id].mini and frame(id).has_point(pos):
			return id
	return ""

func _input(event):
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		menu=Vector2(-1,-1)
	if event is InputEventMouseMotion:
		drag(event.position)
	if not event is InputEventMouseButton:
		return
	var pos=event.position
	if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		if dragging=="icon":
			if drag_origin.distance_to(pos)<5:
				open_window(drag_id)
			else:
				icons[drag_id]=(icons[drag_id]-Vector2(16,42)).snapped(Vector2(88,88))+Vector2(16,42)
				fit_windows()
		dragging=""
		return
	if not event.pressed:
		return
	if not game.data.started:
		if event.button_index==1 and pos.distance_to(size/2)<=game.cfg.point_radius*game.cfg.hit_scale:
			game.select(0,0)
		return
	if event.button_index==2:
		menu=pos.min(size-Vector2(152,49))
		return
	if menu.x>=0:
		menu=Vector2(-1,-1)
		return
	var id=top_at(pos)
	if event.button_index in [4,5]:
		if id=="科技树" and tree_area.has_point(pos-frame(id).position-Vector2(0,HEADER)):
			zoom=clampf(zoom+(0.1 if event.button_index==4 else -0.1),0.9,1.6)
		return
	if event.button_index!=1:
		return
	drag_origin=pos
	drag_id=id
	if id:
		open_window(id)
		var r=frame(id)
		if not windows[id].max and (r.end-pos).length()<23:
			dragging="resize"
			drag_data=r
			return
	var act=action_at(pos)
	if act and act[1].is_valid():
		act[1].call()
	elif id and pos.y<frame(id).position.y+HEADER:
		if event.double_click:
			maximize(id)
		elif not windows[id].max:
			dragging="move"
			drag_data=frame(id)

func drag(pos):
	var delta=pos-drag_origin
	match dragging:
		"draw":
			if game.level("连续"):
				touch_point(pos,drag_data)
		"icon":
			icons[drag_id]=drag_data+delta
		"tab":
			var r=frame("科技树")
			var ix=clampi(int((pos.x-r.position.x)*3/r.size.x),0,2)
			tab_order.erase(drag_data)
			tab_order.insert(ix,drag_data)
		"pan":
			pan=drag_data+delta
		"resize":
			windows[drag_id].r.size=drag_data.size+delta
			fit_windows()
		"move":
			var r=drag_data
			r.position+=delta
			if prefs["吸附"]:
				for id in order+[""]:
					if id==drag_id or (id and windows[id].mini):
						continue
					var other=frame(id) if id else Rect2(Vector2.ZERO,size)
					for axis in 2:
						for edge in [other.position[axis],other.end[axis]]:
							if abs(r.position[axis]-edge)<10:
								r.position[axis]=edge
							if abs(r.end[axis]-edge)<10:
								r.position[axis]=edge-r.size[axis]
			windows[drag_id].r=r
			fit_windows()

func play_effect(kind):
	if not game.offline:
		sound.play(kind)

func produce(index,path,gains,auto,critical):
	sample_count+=1
	var id=TITLES[5+index]
	var points=[]
	if windows[id].mini:
		points.append(icons[id]+Vector2(41,28))
	elif not board_areas.has(index):
		points.append(size/2)
	else:
		for item in path:
			points.append(frame(id).position+Vector2(0,HEADER)+point_pos(board_areas[index],item))
	if not auto:
		sound.play("连线" if path.size()==2 else "落点")
	if auto and (not prefs["自动粒子"] or effects.size()>=12):
		for i in 2:
			displayed[i]+=gains[i]
		return
	effects.append({"points":points,"gains":gains,"time":0.0,"auto":auto,"crit":critical})

func draw_effects():
	for fx in effects:
		var t = fx.time
		var center=(fx.points[0]+fx.points.back())*0.5
		var win=windows["资源"]
		for i in 2:
			if fx.gains[i]<=0:
				continue
			var target=frame("资源").position+Vector2(32+i*(frame("资源").size.x-32)/3.0,94)
			if win.mini or not order.has("资源"):
				target=icons["资源"]+Vector2(41,28)
			var c = GREEN if i==0 else AQUA
			if t<0.3 and not fx.auto:
				var a=center.lerp(target,t*0.42)+Vector2(0,-24*t)
				var v=(fx.points.back()-center).rotated(t*1.6)*(1-t*1.9)
				draw_line(a-v,a+v,c,2,true)
				glow(a+v,5,c)
				glow(a-v,5,c)
			else:
				var progress=t if fx.auto else (t-0.3)/0.7
				for k in (4 if fx.auto else 13):
					var vec=Vector2.from_angle(k*2.4)*sin(progress*PI)*(17+k*3)
					draw_circle(center.lerp(target,progress)+vec,2.2,c)
			if not fx.auto and prefs["飘字"]:
				label("+"+number(fx.gains[i])+[" 点"," 线"][i],center.x+20,center.y-55*t-30+i*32,22 if fx.crit else 15,AMBER if fx.crit else c)

func _process(delta):
	var now=Time.get_ticks_msec()
	var elapsed=(now-last_time)*0.001 if last_time else delta
	last_time=now
	timer+=elapsed
	note_time-=elapsed
	sound.enabled=prefs["音效"]
	if waiting>0:
		game.offline=true
		var chunk=minf(300*game.interval(),waiting)
		game.advance(chunk)
		waiting-=chunk
		game.offline=false
		displayed=game.data.stock.duplicate()
	game.advance(elapsed*game.speed)
	for fx in effects.duplicate():
		fx.time+=delta/(0.33 if fx.auto else 0.58)
		if fx.time>=1.0:
			for i in 2:
				displayed[i]+=fx.gains[i]
			effects.erase(fx)
	sample_time+=elapsed
	if sample_time>=0.5:
		history.append(minf(1,sample_count/6.0))
		if history.size()>60:
			history.pop_front()
		sample_time=0
		sample_count=0
	if timer>=20 and game.data.started:
		save_slot(false)
	queue_redraw()

func slot_path():
	return "user://"+("test_" if test_mode else "")+"slot_"+str(slot)+".bin"

func save_slot(show_message=true):
	var path=slot_path()
	var file=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not file:
		notify_user("存档写入失败")
		return false
	file.store_var({"version":1,"data":game.data,"windows":windows,"icons":icons,
		"order":order,"tabs":tab_order,"prefs":prefs,"at":Time.get_unix_time_from_system(),"waiting":waiting})
	file.flush()
	var ok=file.get_error()==OK
	file.close()
	if not ok or DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))!=OK:
		notify_user("保存失败")
		return false
	timer=0.0
	if show_message:
		notify_user("已保存至存档 "+str(slot))
	return true

func load_slot():
	game=Game.new()
	game.produced.connect(produce)
	game.changed.connect(sync_windows)
	game.effect.connect(play_effect)
	reset_layout()
	waiting=0.0
	tab=0
	tab_order=[0,1,2]
	selected="感知+"
	pan=Vector2.ZERO
	zoom=1
	history.clear()
	sample_count=0
	effects.clear()
	board_areas.clear()
	var path=slot_path()
	if FileAccess.file_exists(path):
		var f=FileAccess.open(path,FileAccess.READ)
		var saved=f.get_var() if f else null
		if saved is Dictionary and saved.get("version")==1:
			game.data.merge(saved.data,true)
			windows.merge(saved.windows,true)
			icons.merge(saved.icons,true)
			order=saved.order
			tab_order=saved.tabs
			prefs.merge(saved.prefs,true)
			if game.item("做梦") and game.data.running>=0:
				waiting=saved.get("waiting",0.0)+maxf(0,Time.get_unix_time_from_system()-saved.at)
			fit_windows()
			sync_windows()
		else:
			notify_user("存档读取失败")
	displayed=game.data.stock.duplicate()

func switch_slot(id):
	if slot==id or not save_slot(false):
		return
	slot=id
	load_slot()
	if not test_mode:
		var cfg=ConfigFile.new()
		cfg.set_value("save","slot",slot)
		cfg.save("user://active.cfg")

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and not test_mode:
		save_slot(false)
