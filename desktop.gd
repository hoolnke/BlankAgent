extends "res://calculator.gd"

const MIN_SIZE = [Vector2(192,180),Vector2(680,528),Vector2(572,542),
	Vector2(493,610),Vector2(516,538),Vector2(286,250),Vector2(286,250),Vector2(730,605),Vector2(760,600)]
const ICON_SIZE = Vector2(86,84)
const GRID = Vector2(96,96)
const ORIGIN = Vector2(12,46)
var menu = Vector2(-1,-1)
var timer = 0.0
var last_time = 0
var waiting = 0.0
var test_mode = false
var selected_icons = []
var icon_stack = []
var icon_from = {}
var icon_motion = 0.0
var reset_target = 0
var preview = Rect2()
var corner = Vector2.ZERO
var pointer = Vector2.ZERO
var demo_version = ProjectSettings.get_setting("application/config/version")

func _ready():
	add_child(sound)
	test_mode = "--test-demo" in OS.get_cmdline_user_args()
	Engine.max_fps = 60
	get_window().min_size = Vector2i(860,550)
	get_window().title = "空白智能体  ·  "+demo_version
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	get_window().size_changed.connect(adapt_screen)
	var cfg = ConfigFile.new()
	if cfg.load(user_file("active.cfg"))==OK:
		slot = clampi(cfg.get_value("save","slot",1),1,3)
		display_options.merge(cfg.get_value("analysis","display",{}),true)
	adapt_screen()
	load_slot()

func user_file(name):
	return "user://"+("test_010_" if test_mode else "")+name

func set_ui_scale(value):
	prefs["缩放"]=value
	adapt_screen()

func adapt_screen():
	var screen = Vector2(get_window().size)
	if screen.x<=0 or screen.y<=0:
		return
	var base = clampf(minf(screen.x/2000.0,screen.y/1100.0),0.78,1.0)
	var factor = minf(base*prefs["缩放"]/100.0,minf(screen.x/760.0,screen.y/620.0))
	scale = Vector2.ONE*factor
	size = screen/factor
	fit_windows()

func toggle_preference(key):
	prefs[key] = not prefs[key]
	if key in ["飞行动画","自动粒子"] and not prefs[key]:
		finish_flights()

func reset_layout():
	var w = minf(640,size.x*0.345)
	var x = minf(w+152,maxf(120,size.x-710))
	var rects = [
		Rect2(128,64,minf(w,480),240), Rect2(x,64,minf(1200,size.x-x-30),minf(800,size.y-86)),
		Rect2(320,124,900,650),Rect2(190,82,640,720),Rect2(340,128,720,540),
		Rect2(128,324,w,480),Rect2(410,240,640,480),Rect2(240,90,1200,800),
		Rect2((size-Vector2(1400,900)).max(Vector2.ZERO)/2,Vector2(1400,900))]
	order = ["资源","科技树","点阵 01"]
	icon_stack = TITLES.duplicate()
	var rows = maxi(1,floori((size.y-ORIGIN.y)/GRID.y))
	var index = 0
	for i in [0,1,2,3,4,7,8,5,6]:
		var id = TITLES[i]
		icons[id] = ORIGIN+Vector2(floori(float(index)/rows),index%rows)*GRID
		windows[id] = {"r":rects[i],"mini":false,"max":false}
		index+=1
	fit_windows()

func fit_windows():
	for id in windows:
		var r = windows[id].r
		r.size = r.size.max(MIN_SIZE[TITLES.find(id)]).min(size)
		r.position = r.position.clamp(Vector2(80-r.size.x,0), Vector2(size.x-80,size.y-HEADER))
		windows[id].r = r
	align_icons()

func last_cell():
	return ((size-ICON_SIZE-ORIGIN)/GRID).floor().max(Vector2.ZERO)

func align_icons():
	if icons.is_empty():
		return
	var occupied = {}
	var displaced = []
	var last = last_cell()
	for id in icon_stack:
		var cell = ((icons[id]-ORIGIN)/GRID).round().clamp(Vector2.ZERO,last)
		if occupied.has(cell):
			displaced.append(id)
		else:
			occupied[cell] = id
			icons[id] = ORIGIN + cell*GRID
	for id in displaced:
		var nearest = Vector2.ZERO
		var distance = INF
		for x in int(last.x)+1:
			for y in int(last.y)+1:
				var cell = Vector2(x,y)
				var d = icons[id].distance_squared_to(ORIGIN+cell*GRID)
				if not occupied.has(cell) and d < distance:
					nearest = cell
					distance = d
		occupied[nearest] = id
		icons[id] = ORIGIN + nearest*GRID

func icon_position(id):
	if dragging == "icon" and drag_data.has(id):
		return icons[id]+preview.position
	if icon_motion > 0 and icon_from.has(id):
		return icons[id].lerp(icon_from[id],pow(icon_motion/0.1,2))
	return icons[id]

func drag_icons(delta):
	var low = Vector2(-INF,-INF)
	var high = Vector2(INF,INF)
	for id in drag_data:
		low = low.max(ORIGIN-icons[id])
		high = high.min(ORIGIN+last_cell()*GRID-icons[id])
	preview.position = delta.clamp(low,high)

func drop_icons(pos):
	var delta = pos-drag_origin
	drag_icons(delta if delta.length()>4 else Vector2.ZERO)
	var shift = preview.position.snapped(GRID)
	icon_from = icons.duplicate()
	var targets = {}
	for id in drag_data:
		icon_from[id] += preview.position
		targets[icons[id]+shift] = id
	# Walk back through overlapping selections to the first vacated cell.
	if shift != Vector2.ZERO:
		for id in icons:
			if drag_data.has(id):
				icons[id] += shift
			else:
				while targets.has(icons[id]):
					icons[id] -= shift
	icon_motion = 0.1

func sync_windows():
	if game.board_count()==2 and not order.has("点阵 02"):
		open_window("点阵 02")
	if game.board_count()==1:
		order.erase("点阵 02")
	if not game.level("微观世界"):
		for win in windows.values():
			win.mini = false
	reveal_tabs()

func restack():
	var pinned = []
	for id in order:
		if (id==ANALYZER and display_options.pinned) or (id==CALCULATOR and calc_pinned):
			pinned.append(id)
	for id in pinned:
		order.erase(id)
		order.append(id)

func open_window(id):
	windows[id].mini = false
	order.erase(id)
	order.append(id)
	restack()

func minimize(id):
	windows[id].mini = true
	icon_stack.erase(id)
	icon_stack.append(id)

func maximize(id):
	windows[id].max = not windows[id].max

func close_app(id):
	if id==CALCULATOR:
		calc_page_change(0)
	order.erase(id)

func pin(id):
	if id==CALCULATOR:
		calc_pinned = not calc_pinned
	else:
		display_options.pinned = not display_options.pinned
	restack()

func draw_window(id):
	var win = windows[id]
	var r = frame(id)
	var x = r.position.x
	var y = r.position.y
	var w = r.size.x
	var h = r.size.y
	var active = order.back()==id
	fill(Rect2(r.position+Vector2(5,7),r.size),Color(0,0,0,0.42))
	fill(r,PANEL,GREEN if active else EDGE)
	fill(Rect2(x+1,y+1,w-2,HEADER-2),Color("173d2e") if active else Color("10261e"))
	glyph(id,Vector2(x+22,y+18),GREEN)
	var title = "点阵" if id.begins_with("点阵") and (w<450 or h<366) else id
	label(title,x+44,y+6,16,TEXT)
	var right=x+w-35
	if not id.begins_with("点阵"):
		button(Rect2(right,y+2,32,32),"×",close_app.bind(id),false,true,"关闭")
		right-=34
	button(Rect2(right,y+2,32,32),"□",maximize.bind(id),false,true,"还原" if win.max else "最大化")
	if game.level("微观世界"):
		right-=34
		button(Rect2(right,y+2,32,32),"−",minimize.bind(id),false,true,"最小化")
	if id in [ANALYZER,CALCULATOR]:
		right-=34
		var pinned = calc_pinned if id==CALCULATOR else display_options.pinned
		button(Rect2(right,y+2,32,32),"",pin.bind(id),pinned,true,"取消置顶" if pinned else "置顶")
		var c = INK if pinned else GREEN
		var p = Vector2(right+16,y+16)
		draw_line(p-Vector2(5,7),p+Vector2(5,-7),c,2)
		draw_line(p-Vector2(7,0),p+Vector2(7,0),c,2)
		draw_line(p-Vector2(0,7),p+Vector2(0,8),c,2)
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
		CALCULATOR: calculator_view(w,h-HEADER)
		ANALYZER:
			analyzer_origin = offset
			analyzer_view(w,h-HEADER)
		_: board_view(w,h-HEADER,TITLES.find(id)-5)
	hover+=offset
	draw_set_transform(Vector2.ZERO)
	for i in range(start,actions.size()):
		actions[i][0].position+=offset
	if not win.max:
		for length in [6,10,14]:
			draw_line(r.end-Vector2(length,3),r.end-Vector2(3,length),DIM)

func icon_visible(id):
	return not id.begins_with("点阵") or (order.has(id) and windows[id].mini)

func draw_icon(id):
	var pos = icon_position(id)
	var r = Rect2(pos,ICON_SIZE)
	var selected_icon = selected_icons.has(id)
	var over = r.has_point(hover) and top_at(hover)==""
	if over or selected_icon:
		fill(r,Color("153329"),GREEN if selected_icon else EDGE)
	var center = pos+ICON_CENTER
	draw_set_transform(center,0,Vector2.ONE*1.5)
	glyph(id,Vector2.ZERO,GREEN if order.has(id) else Color("87c5a0"))
	draw_set_transform(Vector2.ZERO)
	if over or selected_icon:
		label(id,pos.x,pos.y+54,16,TEXT,86,1)
	actions.append([r,select_icon.bind(id),""])

func _draw():
	actions.clear()
	hover=get_local_mouse_position()
	if not game.data.started:
		fill(Rect2(Vector2.ZERO,size),Color.BLACK)
		draw_circle(size/2,game.cfg.point_radius,GREEN,true,-1,true)
		return
	fill(Rect2(Vector2.ZERO,size),background_colors[prefs["背景"]])
	label("空白智能体",22,12,16,GREEN)
	label(demo_version,126,14,14,DIM,-1,0,mono)
	label("SLOT 0"+str(slot)+"   /   "+str(game.speed)+"×",size.x-318,12,15,DIM,291,2,mono)
	for id in icon_stack:
		if icon_visible(id):
			draw_icon(id)
	for id in ["点阵 01","点阵 02","资源"]:
		if windows[id].mini or not order.has(id):
			draw_effects(id)
	for id in order:
		if windows[id].mini:
			continue
		actions.append([frame(id),Callable(),""])
		draw_window(id)
		if id.begins_with("点阵") or id=="资源":
			draw_effects(id)
	if prefs["扫描线"]:
		for y in range(0,int(size.y),4):
			draw_line(Vector2(0,y),Vector2(size.x,y),Color(0,0,0,0.056))
	if dragging=="resize":
		draw_rect(preview,GREEN,false,1.5)
	if dragging=="box":
		fill(preview,Color(GREEN,0.08),GREEN)
	if menu.x>=0:
		fill(Rect2(menu,Vector2(152,49)),PANEL,EDGE)
		label("暂无可用操作",menu.x+19,menu.y+13,14,DIM)
	if reset_target:
		draw_reset()
	elif calc_dialog_active():
		draw_calc_dialog()
	var act=action_at(hover)
	if act and act[2] and not dragging:
		var width = minf(size.x-8,face.get_string_size(act[2],0,-1,14).x+24)
		var pos=(hover+Vector2(10,22)).min(size-Vector2(width+2,34))
		fill(Rect2(pos,Vector2(width,31)),INK,EDGE)
		label(act[2],pos.x+10,pos.y+5,14,TEXT,width-16)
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
	if top_at(pos)!=id:
		return
	var local=pos-frame(id).position-Vector2(0,HEADER)
	var nearest=nearest_point(board_areas[index],local)
	if nearest>=0:
		var board = game.data.boards[index]
		var previous = board.count
		if not board.selection.has(nearest) and game.speed>0:
			release_shape(index)
		game.select(index,nearest)
		if board.count>previous:
			dragging=""

func top_at(pos):
	for i in range(order.size()-1,-1,-1):
		var id=order[i]
		if not windows[id].mini and frame(id).has_point(pos):
			return id
	return ""

func select_icon(id):
	icon_motion = 0.0
	preview = Rect2()
	dragging="icon"
	drag_id=id
	if not selected_icons.has(id):
		selected_icons=[id]
	drag_data={}
	for item in selected_icons:
		drag_data[item]=icons[item]
	icon_stack.erase(id)
	icon_stack.append(id)

func release(pos):
	if dragging=="icon":
		drop_icons(pos)
	elif dragging=="resize":
		windows[drag_id].r=preview
		fit_windows()
	elif dragging=="move" and pos.y<=1 and drag_origin.distance_to(pos)>5:
		windows[drag_id].max=true
	if moving_resource>=0:
		move_resource(pos-frame(ANALYZER).position-Vector2(0,HEADER))
	dragging=""
	held.clear()

func _input(event):
	if reset_target or calc_dialog_active():
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			reset_target = 0
			close_calc_dialog()
		if event is InputEventMouseButton and event.pressed:
			var modal_action = action_at(event.position/scale)
			if event.button_index==1 and modal_action and modal_action[1].is_valid():
				modal_action[1].call()
			elif event.button_index in [4,5]:
				scroll_choices(1 if event.button_index==5 else -1)
		return
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		menu=Vector2(-1,-1)
	if event is InputEventMouseMotion:
		pointer = event.position/scale
		drag(pointer,event.alt_pressed)
		check_hold(pointer)
	if not event is InputEventMouseButton:
		return
	var pos=event.position/scale
	pointer = pos
	if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		release(pos)
		return
	if not event.pressed:
		return
	if not game.data.started:
		if event.button_index==1 and pos.distance_to(size/2)<=game.cfg.point_radius*game.cfg.hit_scale:
			game.select(0,0)
		return
	if top_at(pos)==CALCULATOR and calculator_input(event,pos-frame(CALCULATOR).position-Vector2(0,HEADER)):
		if event.button_index==1:
			open_window(CALCULATOR)
		return
	if event.button_index==2:
		menu=pos.min(size-Vector2(152,49))
		return
	if menu.x>=0:
		menu=Vector2(-1,-1)
		return
	var id=top_at(pos)
	if event.button_index in [4,5]:
		var local = pos-frame(id).position-Vector2(0,HEADER) if id else pos
		var step = 1 if event.button_index==4 else -1
		if id=="科技树" and tree_area.has_point(local):
			zoom=clampf(zoom+0.1*step,0.9,1.6)
		if id==ANALYZER:
			if plot_rect.has_point(local):
				option("span",clampf(display_options.span*pow(0.8,step),1,86400))
			elif source_area.has_point(local):
				source_scroll = clampi(source_scroll-step,0,source_limit)
		return
	if event.button_index!=1:
		return
	drag_origin=pos
	drag_id=id
	if id:
		selected_icons.clear()
		open_window(id)
		var r=frame(id)
		var near_x = minf(r.end.x-pos.x,pos.x-r.position.x)
		var near_y = minf(r.end.y-pos.y,pos.y-r.position.y)
		if not windows[id].max and near_x<10 and near_y<10:
			dragging="resize"
			drag_data=r
			preview=r
			corner=(pos-r.get_center()).sign()
			return
	hover=pos
	var act=action_at(pos)
	if act and act[1].is_valid():
		act[1].call()
		if dragging=="icon" and event.double_click:
			open_window(drag_id)
			dragging=""
			selected_icons.clear()
	elif id and pos.y<frame(id).position.y+HEADER:
		if event.double_click:
			maximize(id)
		else:
			dragging="move"
			drag_data=frame(id)
	elif not id:
		selected_icons.clear()
		dragging="box"
		preview=Rect2(pos,Vector2.ZERO)

func drag(pos,alt):
	var delta=pos-drag_origin
	match dragging:
		"draw":
			if game.level("连续"):
				touch_point(pos,drag_data)
		"icon":
			drag_icons(delta)
		"box":
			preview=Rect2(drag_origin,delta).abs()
			selected_icons.clear()
			for id in TITLES:
				if icon_visible(id) and preview.intersects(Rect2(icons[id],ICON_SIZE)):
					selected_icons.append(id)
		"tab":
			var r=frame("科技树")
			var ix=clampi(int((pos.x-r.position.x-14)/tab_width),0,tab_order.size()-1)
			tab_order.erase(drag_data)
			tab_order.insert(ix,drag_data)
		"pan":
			pan=drag_data+delta
		"resize":
			preview=drag_data
			var min_size = MIN_SIZE[TITLES.find(drag_id)]
			preview.size=(drag_data.size+delta*corner).max(min_size).min(size)
			for axis in 2:
				if corner[axis]<0:
					preview.position[axis]=drag_data.end[axis]-preview.size[axis]
		"move":
			if windows[drag_id].max:
				if delta.length()<5:
					return
				windows[drag_id].max=false
				drag_data=windows[drag_id].r
				drag_data.position=pos-Vector2(drag_data.size.x*drag_origin.x/size.x,drag_origin.y)
				drag_origin=pos
				delta=Vector2.ZERO
			var r=drag_data
			r.position+=delta
			if prefs["吸附"] and not alt:
				r.position+=snap_offset(r)
			windows[drag_id].r=r
			fit_windows()

func snap_offset(rect):
	var closest = Vector2(11,11)
	for id in order+[""]:
		if id==drag_id or (id and windows[id].mini):
			continue
		var other=frame(id) if id else Rect2(Vector2.ZERO,size)
		for axis in 2:
			for edge in [other.position[axis],other.end[axis]]:
				for value in [rect.position[axis],rect.end[axis]]:
					if absf(edge-value)<absf(closest[axis]):
						closest[axis]=edge-value
	for axis in 2:
		if absf(closest[axis])>10:
			closest[axis]=0
	return closest

func check_hold(pos):
	if held.is_empty():
		return
	var id = held.window
	var local = pos-frame(id).position-Vector2(0,HEADER)
	if top_at(pos)!=id or not held.rect.has_point(local):
		held.clear()

func repeat_upgrade(dt):
	check_hold(pointer)
	if held.is_empty():
		return
	held.age+=dt
	while held.age>=held.next:
		var key = held.key
		var old = game.level(key)
		game.change_level(key,held.delta)
		if old==game.level(key) or game.level(key)==0 or game.level(key)==game.tech[key].max:
			held.clear()
			return
		var speed = 3.0
		if held.next>=1:
			speed = minf(15,held.next*5)
		else:
			speed = 3+(held.next-0.4)*2.0/0.6
		held.next+=1/speed

func _process(delta):
	icon_motion = maxf(0,icon_motion-delta)
	var now=Time.get_ticks_msec()
	var elapsed=(now-last_time)*0.001 if last_time else delta
	last_time=now
	frame_step=lerpf(frame_step,delta,0.12)
	timer+=elapsed
	note_time-=elapsed
	tab_flash=maxf(0,tab_flash-delta)
	stage_flash=maxf(0,stage_flash-delta)
	sound.enabled=prefs["音效"]
	repeat_upgrade(delta)
	if waiting>0 and not simulation_paused:
		game.offline=true
		var chunk=minf(300*game.interval(),waiting)
		game.advance(chunk)
		waiting-=chunk
		game.offline=false
		for r in 2:
			displayed[r]=game.data.stock[r]-pending[r]
	if game.data.started:
		game.stats.advance(elapsed*game.speed,elapsed)
		game.advance(elapsed*game.speed)
		game.stats.snapshot(game.data)
		reveal_tabs()
		if game.level("内存记忆") and game.stage()>stage_seen:
			stage_flash=0.6
		stage_seen=game.stage()
		update_effects(delta)
	if timer>=20 and game.data.started:
		save_slot(false)
	queue_redraw()

func slot_path(id=slot):
	return user_file("slot_"+str(id)+".bin")

func write_state(id,state):
	var path = slot_path(id)
	var file = FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not file:
		notify_user("存档写入失败")
		return false
	file.store_var(state)
	file.flush()
	var ok = file.get_error()==OK
	file.close()
	if not ok or DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))!=OK:
		notify_user("保存失败")
		return false
	return true

func ask_reset(id):
	reset_target = id
	actions.clear()

func cancel_reset():
	reset_target = 0
	actions.clear()

func draw_reset():
	actions.clear()
	fill(Rect2(Vector2.ZERO,size),Color(0,0,0,0.68))
	var p = (size-Vector2(454,192))/2
	fill(Rect2(p,Vector2(454,192)),PANEL,EDGE)
	label("清零存档 %d 的游玩进度？" % reset_target,p.x+24,p.y+19,20,AMBER)
	label("资源、科技、知识和历史记录将永久清除。",p.x+24,p.y+61,15,TEXT)
	label("保留桌面布局、设置和模拟方案。此操作无法撤销。",p.x+24,p.y+88,14,DIM)
	button(Rect2(p.x+195,p.y+133,103,36),"取消",cancel_reset)
	button(Rect2(p.x+309,p.y+133,123,36),"确认清零",confirm_reset)

func confirm_reset():
	var id = reset_target
	reset_target = 0
	actions.clear()
	if id not in [1,2,3]:
		return
	var state = {}
	if id==slot:
		remember_tree()
		state = {"windows":windows.duplicate(true),"prefs":prefs,"icons":icons,"stack":icon_stack,
			"analysis":analysis,"calculator":calc_save(),"trees":tab_states}
	else:
		if not FileAccess.file_exists(slot_path(id)):
			notify_user("存档 %d 已是空白" % id)
			return
		var file = FileAccess.open(slot_path(id),FileAccess.READ)
		if not file:
			notify_user("读取失败，已取消清零")
			return
		state = file.get_var()
		file.close()
		if not state is Dictionary or state.get("version") not in [1,2] or not state.get("windows") is Dictionary or not state.get("icons") is Dictionary or not state.get("prefs") is Dictionary:
			notify_user("无法识别存档，已取消清零")
			return
	for win in state.windows.values():
		win.mini = false
	var clean = {"version":2,"data":Game.new().data,"at":Time.get_unix_time_from_system(),
		"order":["资源","科技树","点阵 01"],"tabs":[0],"windows":state.windows,
		"prefs":state.prefs,"icons":state.icons,"trees":state.get("trees",{}),
		"stack":state.get("stack",TITLES.duplicate()),"calculator":state.get("calculator",{})}
	var preferences = state.get("analysis",{}).duplicate(true)
	preferences["current"] = 0
	preferences["chosen"] = [0]
	preferences["order"] = []
	preferences["closed"] = []
	clean["analysis"] = preferences
	if not write_state(id,clean):
		return
	if id==slot:
		var ignore_loss = game.skip_loss
		var force = game.force_thought
		var previous_speed = calc_speed if simulation_paused else game.speed
		load_slot()
		game.skip_loss = ignore_loss
		game.force_thought = force
		game.speed = previous_speed if previous_speed>0 else 1.0
		focus_kind = 0
	else:
		notify_user("存档 %d 已清零" % id)

func save_slot(show_message=true):
	remember_tree()
	game.stats.snapshot(game.data,true)
	var state = {"version":2,"data":game.data,"windows":windows,"icons":icons,
		"order":order,"tabs":tab_order,"prefs":prefs,"at":Time.get_unix_time_from_system(),
		"waiting":waiting,"stats":game.stats.save(),"analysis":analysis,"trees":tab_states,
		"tab":tab,"unread":unread,"item":item_key,"stack":icon_stack}
	state["calculator"] = calc_save()
	if not write_state(slot,state):
		return false
	var cfg = ConfigFile.new()
	cfg.set_value("save","slot",slot)
	cfg.set_value("analysis","display",display_options)
	cfg.set_value("analysis","rect",windows[ANALYZER].r)
	cfg.save(user_file("active.cfg"))
	timer=0.0
	if show_message:
		notify_user("已保存至存档 "+str(slot))
	return true

func load_slot():
	reset_target=0
	icon_motion=0.0
	simulation_paused=false
	actions.clear()
	game=Game.new()
	game.produced.connect(produce)
	game.changed.connect(sync_windows)
	game.effect.connect(play_effect)
	game.bug_acquired.connect(on_bug)
	reset_analysis()
	waiting=0.0
	last_time=0
	timer=0
	tab_order=[0]
	tab_states.clear()
	unread=[]
	item_key="代码优化"
	dragging=""
	held.clear()
	auto_delay=0.0
	tab_flash=0.0
	note_time=0.0
	selected_icons.clear()
	menu=Vector2(-1,-1)
	board_areas.clear()
	auto_paths.clear()
	stage_flash=0
	fault_timer=0
	fault_burst=0
	bug_flash=0
	switch_flash=[0.0,0.0]
	icon_flash=[0.0,0.0,0.0]
	var path=slot_path()
	var saved={}
	if FileAccess.file_exists(path):
		var f=FileAccess.open(path,FileAccess.READ)
		var value=f.get_var() if f else null
		if value is Dictionary and value.get("version") in [1,2]:
			saved=value
			game.data.merge(saved.data,true)
			prefs.merge(saved.prefs,true)
		else:
			notify_user("存档读取失败")
	adapt_screen()
	reset_layout()
	if saved:
		windows.merge(saved.windows,true)
		icons.merge(saved.icons,true)
		order=saved.order
		tab_order=saved.tabs
		icon_stack=saved.get("stack",icon_stack)
		for id in TITLES:
			if not icon_stack.has(id):
				icon_stack.append(id)
		tab_states=saved.get("trees",{})
		unread=saved.get("unread",[])
		item_key=saved.get("item",item_key)
		analysis.merge(saved.get("analysis",{}),true)
		if saved.version==1:
			icons[ANALYZER]=Vector2(12,10)
			for j in 9:
				var candidate = ORIGIN+Vector2(0,96*j)
				var free = true
				for other in TITLES:
					if other!=ANALYZER and icons[other].distance_to(candidate)<75:
						free=false
				if free:
					icons[ANALYZER]=candidate
					break
		if game.item("做梦") and game.data.running>=0:
			waiting=saved.get("waiting",0.0)+maxf(0,Time.get_unix_time_from_system()-saved.at)
	var cfg=ConfigFile.new()
	if cfg.load(user_file("active.cfg"))==OK:
		windows[ANALYZER].r=cfg.get_value("analysis","rect",windows[ANALYZER].r)
	restore_tree(saved.get("tab",0))
	game.stats.clock=display_options.clock
	game.stats.period=display_options.interval
	game.stats.restore(saved.get("stats",{}),game.data)
	calc_restore(saved.get("calculator",{}))
	finish_flights()
	fit_windows()
	sync_windows()
	restack()
	stage_seen=game.stage()
	update_targets()

func switch_slot(id):
	if slot==id or not save_slot(false):
		return
	slot=id
	load_slot()
	var cfg=ConfigFile.new()
	cfg.load(user_file("active.cfg"))
	cfg.set_value("save","slot",slot)
	cfg.save(user_file("active.cfg"))

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		held.clear()
		dragging=""
		preview=Rect2()
		moving_resource=-1
	if what==NOTIFICATION_WM_CLOSE_REQUEST and not test_mode:
		save_slot(false)
