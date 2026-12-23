extends "res://effects/effects.gd"

var slot = 1
var note = ""
var note_time = 0.0
var dragging = ""
var drag_id = ""
var drag_origin = Vector2.ZERO
var drag_data
var held = {}
var selected = "感知+"
var item_key = "代码优化"
var focus_kind = 0
var simulation_paused = false
var resume_speed = 1.0
var saved_preferences = {}
var background_colors = [Color("050e0c"),Color("010503"),Color("0c161e"),Color("18201e")]

const ICON_SIZE = Vector2(86,84)
const GRID = Vector2(96,96)
const ORIGIN = Vector2(12,46)
var menu = Vector2(-1,-1)
var timer = 0.0
var last_time = 0
const SlotStore = preload("res://core/slot_store.gd")
const SlotData = preload("res://core/slot_data.gd")
const SlotLayout = preload("res://desktop/slot_layout.gd")
var content_packs = []
var active_store
var simulation_clock = 0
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
		var active = cfg.get_value("save","slot",1)
		if active is int:
			slot = clampi(active,1,3)
	adapt_screen()
	registry.install(self,content_packs)
	for app in registry.apps.values():
		if app.has_method("configure"):
			app.configure(cfg)
	load_slot()

func notify_user(message):
	note = message
	note_time = 2.5

func choose_item(key):
	item_key = key

func begin_upgrade(key,amount,rect):
	game.request("level",[key,amount])
	held = {"key":key,"delta":amount,"rect":rect,"window":drag_id,"age":0.0,"next":0.4}

func pause_simulation():
	if not simulation_paused:
		resume_speed = game.speed
		game.speed = 0
		simulation_paused = true

func resume_simulation():
	if simulation_paused:
		game.speed = resume_speed
		simulation_clock = Time.get_ticks_usec()
		simulation_paused = false

func first_free_icon(title):
	var rows = int(last_cell().y)+1
	for j in registry.icon_order.size():
		var candidate = ORIGIN+GRID*Vector2(floori(float(j)/rows),j%rows)
		var free = true
		for other in icons:
			if other!=title and icons[other].distance_to(candidate)<75:
				free = false
				break
		if free:
			return candidate
	return ORIGIN

func launch(id):
	if registry.by_id.has(id):
		open_window(registry.by_id[id])

# Startup registration precedes slot selection. Later installs attach only
# their own window, without reinstalling or resetting the other applications.
func install_app(app):
	if not registry.register(app,self):
		return false
	if not active_store:
		return true
	var cfg = ConfigFile.new()
	cfg.load(user_file("active.cfg"))
	if app.has_method("configure"):
		app.configure(cfg)
	if not app.validate(saved_preferences,game):
		registry.unregister(app)
		return false
	var missing = saved_preferences.get("missing_windows",{})
	var previous = {}
	for name in missing.keys():
		if missing[name].id == app.id:
			previous = missing[name]
			missing.erase(name)
			break
	var title = app.title
	windows[title] = previous.get("windows",{"r":app.rect,"mini":false,"max":false})
	icons[title] = previous.get("icons",first_free_icon(title))
	icon_stack.append(title)
	if app.has_method("prepare"):
		app.prepare(game)
	app.restore(saved_preferences,cfg)
	if app.opened:
		open_window(title)
	if app.has_method("sync"):
		app.sync()
	fit_windows()
	return true

func remove_app(id):
	var app = registry.find(id)
	if not app:
		return false
	var title = app.title
	if active_store:
		app.save(saved_preferences)
		var cfg = ConfigFile.new()
		cfg.load(user_file("active.cfg"))
		app.save_config(cfg)
		cfg.save(user_file("active.cfg"))
		var missing = saved_preferences.get("missing_windows",{})
		missing[title] = {"id":id,"windows":windows[title],"icons":icons[title]}
		saved_preferences["missing_windows"] = missing
	close_app(title)
	actions.clear()
	if drag_id == title or (dragging == "icon" and drag_data.has(title)):
		dragging = ""
		held.clear()
	selected_icons.erase(title)
	icon_stack.erase(title)
	icons.erase(title)
	windows.erase(title)
	registry.unregister(app)
	if app.effect_layer:
		finish_flights()
	return true

func modal_app():
	for title in order:
		var app = registry.apps[title]
		if app.has_method("modal_active") and app.modal_active():
			return app
	return null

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
	order = registry.initial.duplicate()
	icon_stack = registry.icon_order.duplicate()
	windows = {}
	icons = {}
	var rows = maxi(1,floori((size.y-ORIGIN.y)/GRID.y))
	for index in icon_stack.size():
		var id = icon_stack[index]
		icons[id] = ORIGIN+Vector2(floori(float(index)/rows),index%rows)*GRID
		windows[id] = {"r":registry.apps[id].rect,"mini":false,"max":false}
	fit_windows()

func fit_windows():
	for id in windows:
		var r = windows[id].r
		r.size = r.size.max(registry.apps[id].minimum).min(size)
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
	for app in registry.apps.values():
		if app.has_method("sync"):
			app.sync()
	if not game.level("微观世界"):
		for win in windows.values():
			win.mini = false

func restack():
	var pinned = []
	for id in order:
		if registry.apps[id].pinned:
			pinned.append(id)
	for id in pinned:
		order.erase(id)
		order.append(id)

func open_window(id):
	if not windows.has(id):
		return
	var opening = not order.has(id)
	windows[id].mini = false
	order.erase(id)
	order.append(id)
	restack()
	if opening:
		registry.apps[id].open()

func minimize(id):
	windows[id].mini = true
	icon_stack.erase(id)
	icon_stack.append(id)

func maximize(id):
	windows[id].max = not windows[id].max

func close_app(id):
	if id not in order:
		return
	order.erase(id)
	registry.apps[id].close()
	if drag_id == id:
		held.clear()
		dragging = ""

func pin(id):
	var app = registry.apps[id]
	app.pinned = not app.pinned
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
	var title = registry.apps[id].window_title(w,h)
	label(title,x+44,y+6,16,TEXT)
	var right=x+w-35
	if registry.apps[id].closable:
		button(Rect2(right,y+2,32,32),"×",close_app.bind(id),false,true,"关闭")
		right-=34
	button(Rect2(right,y+2,32,32),"□",maximize.bind(id),false,true,"还原" if win.max else "最大化")
	if game.level("微观世界"):
		right-=34
		button(Rect2(right,y+2,32,32),"−",minimize.bind(id),false,true,"最小化")
	if registry.apps[id].pinnable:
		right-=34
		var pinned = registry.apps[id].pinned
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
	registry.apps[id].draw(w,h-HEADER)
	hover+=offset
	draw_set_transform(Vector2.ZERO)
	for i in range(start,actions.size()):
		actions[i][0].position+=offset
	if not win.max:
		for length in [6,10,14]:
			draw_line(r.end-Vector2(length,3),r.end-Vector2(3,length),DIM)

func icon_visible(id):
	return not registry.apps[id].icon_on_minimize or (order.has(id) and windows[id].mini)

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
	if not active_store:
		label("存档 %d 读取失败，原文件已保留。请选择存档或重试。" % slot,0,size.y/2-55,18,AMBER,size.x,1)
		for id in range(1,4):
			button(Rect2(size.x/2+(id-2)*150-67,size.y/2,134,38),"重试" if id==slot else "存档 "+str(id),switch_slot.bind(id))
		return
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
	for id in registry.icon_order:
		if registry.apps[id].effect_layer and (windows[id].mini or not order.has(id)):
			draw_effects(id)
	for id in order:
		if windows[id].mini:
			continue
		actions.append([frame(id),Callable(),""])
		draw_window(id)
		if registry.apps[id].effect_layer:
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
	var modal = modal_app()
	if reset_target:
		draw_reset()
	elif modal:
		modal.draw_modal()
	var act=action_at(hover)
	if act and act[2] and not dragging:
		var width = minf(size.x-8,face.get_string_size(act[2],0,-1,14).x+24)
		var pos=(hover+Vector2(10,22)).min(size-Vector2(width+2,34))
		fill(Rect2(pos,Vector2(width,31)),INK,EDGE)
		label(act[2],pos.x+10,pos.y+5,14,TEXT,width-16)
	if note_time>0:
		fill(Rect2(size.x/2-200,size.y-49,400,38),INK,EDGE)
		label(note,size.x/2-200,size.y-41,15,GREEN,400,1)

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
	var app = registry.apps.get(drag_id)
	if app and app.has_method("release"):
		app.release(pos)
	dragging=""
	held.clear()

func _input(event):
	if not active_store:
		if event is InputEventMouseButton and event.button_index==1 and event.pressed:
			var action = action_at(event.position/scale)
			if action and action[1].is_valid():
				action[1].call()
		return
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventMouseMotion and dragging=="draw"):
		step_simulation(true)
	var modal = modal_app()
	if reset_target or modal:
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			reset_target = 0
			if modal:
				modal.cancel_modal()
		if event is InputEventMouseButton and event.pressed:
			var modal_action = action_at(event.position/scale)
			if event.button_index==1 and modal_action and modal_action[1].is_valid():
				modal_action[1].call()
			elif modal and event.button_index in [4,5]:
				modal.scroll_modal(1 if event.button_index==5 else -1)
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
	var id = top_at(pos)
	var local = pos-frame(id).position-Vector2(0,HEADER) if id else pos
	if id and registry.apps[id].input(event,local):
		if event.button_index==1:
			open_window(id)
		return
	if event.button_index==2:
		menu=pos.min(size-Vector2(152,49))
		return
	if menu.x>=0:
		menu=Vector2(-1,-1)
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
		"icon":
			drag_icons(delta)
		"box":
			preview=Rect2(drag_origin,delta).abs()
			selected_icons.clear()
			for id in registry.icon_order:
				if icon_visible(id) and preview.intersects(Rect2(icons[id],ICON_SIZE)):
					selected_icons.append(id)
		"resize":
			preview=drag_data
			var min_size = registry.apps[drag_id].minimum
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
		_:
			var app = registry.apps.get(drag_id)
			if dragging and app and app.has_method("drag"):
				app.drag(pos,delta)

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
		game.request("level",[key,held.delta])
		if game.timeline.pending.is_empty() and (old==game.level(key) or game.level(key)==0 or game.level(key)==game.tech[key].max):
			held.clear()
			return
		var speed = 3.0
		if held.next>=1:
			speed = minf(15,held.next*5)
		else:
			speed = 3+(held.next-0.4)*2.0/0.6
		held.next+=1/speed

func step_simulation(before_input = false):
	var now = Time.get_ticks_usec()
	var elapsed = (now-simulation_clock)*0.000001
	simulation_clock = now
	if not game.data.started or simulation_paused:
		return
	if game.speed > 0:
		game.timeline.append_time(elapsed*game.speed,elapsed)
	if game.timeline.process(game,before_input):
		for r in 2:
			displayed[r] = game.balance(game.content.columns[r])-pending[r]

func _process(delta):
	if not active_store:
		queue_redraw()
		return
	icon_motion = maxf(0,icon_motion-delta)
	var now=Time.get_ticks_msec()
	var elapsed=(now-last_time)*0.001 if last_time else delta
	last_time=now
	frame_step=lerpf(frame_step,delta,0.12)
	timer+=elapsed
	note_time-=elapsed
	stage_flash=maxf(0,stage_flash-delta)
	sound.enabled=prefs["音效"]
	step_simulation(not held.is_empty())
	repeat_upgrade(delta)
	if game.data.started:
		game.stats.snapshot(game.data)
		for app in registry.apps.values():
			if app.has_method("tick"):
				app.tick(delta)
		if game.level("内存记忆") and game.stage()>stage_seen:
			stage_flash=0.6
		stage_seen=game.stage()
		update_effects(delta)
	if timer>=20 and game.data.started:
		save_slot(false)
	queue_redraw()

func slot_path(id=slot):
	return user_file("slot_"+str(id)+".bin")

func prepare_stats(candidate):
	for app in registry.apps.values():
		if app.has_method("prepare"):
			app.prepare(candidate)

func preferences():
	var state = saved_preferences.duplicate()
	for app in registry.apps.values():
		app.save(state)
	return state

func prepare_slot(id):
	var store = SlotStore.new(slot_path(id))
	var saved = store.read()
	if saved == null:
		return null
	var candidate = Game.new(content_packs)
	if not candidate.stats:
		return null
	prepare_stats(candidate)
	if saved:
		if not registry.restore_titles(saved) or not SlotData.restore(saved,candidate):
			return null
		if not SlotLayout.valid(saved,candidate,registry.icon_order,background_colors.size()):
			return null
		for app in registry.apps.values():
			if not app.validate(saved,candidate):
				return null
	else:
		candidate.stats.restore({},candidate.data)
	store.writable = true
	return {"store":store,"game":candidate,"saved":saved}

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
	if id not in [1,2,3] or not active_store:
		return
	var state = {}
	var store = active_store
	if id==slot:
		state = preferences()
		state.merge({"windows":windows.duplicate(true),"prefs":prefs,"icons":icons.duplicate(),"stack":icon_stack})
	else:
		var target = prepare_slot(id)
		if not target:
			notify_user("读取失败，已取消清零")
			return
		store = target.store
		state = target.saved
		if state.is_empty():
			notify_user("存档 %d 已是空白" % id)
			return
	for win in state.windows.values():
		win.mini = false
	var fresh = Game.new(content_packs)
	var clean = {"version":2,"data":fresh.save_data(),"at":Time.get_unix_time_from_system(),
		"window_ids":registry.identities(),"order":registry.initial.duplicate(),"tabs":[0],"windows":state.windows,
		"prefs":state.prefs,"icons":state.icons,"stack":state.get("stack",registry.icon_order.duplicate())}
	SlotLayout.retain_on_reset(state,clean)
	for app in registry.apps.values():
		app.reset(clean)
	SlotLayout.include_missing(clean)
	if not store.write(clean,true):
		notify_user("写入失败或存档已变更，已取消清零")
		return
	if id==slot:
		var ignore_loss = game.skip_loss
		var force = game.force_thought
		var previous_speed = resume_speed if simulation_paused else game.speed
		prepare_stats(fresh)
		fresh.stats.restore({},fresh.data)
		registry.restore_titles(clean)
		activate_slot(id,{"game":fresh,"store":store,"saved":clean})
		game.skip_loss = ignore_loss
		game.force_thought = force
		game.speed = previous_speed if previous_speed>0 else 1.0
		focus_kind = 0
	else:
		notify_user("存档 %d 已清零" % id)

func save_slot(show_message=true):
	if not active_store:
		return false
	step_simulation()
	game.stats.snapshot(game.data,true)
	var state = {"version":2,"data":game.save_data(),"windows":windows.duplicate(),"icons":icons.duplicate(),
		"window_ids":registry.identities(),"order":order,"prefs":prefs,"at":Time.get_unix_time_from_system(),
		"pending_time":game.timeline.pending,"random_state":game.random.state,"stats":game.stats.save(),
		"item":item_key,"stack":icon_stack}
	state.merge(preferences(),true)
	if not state.has("tabs"):
		state["tabs"] = [0]
	SlotLayout.include_missing(state)
	if not game.timeline.pending.is_empty():
		state["pending_debug"] = [game.skip_loss,game.force_thought]
	if not active_store.write(state):
		timer = 0
		notify_user("保存失败或存档已变更，原档已保留")
		return false
	var cfg = ConfigFile.new()
	cfg.load(user_file("active.cfg"))
	cfg.set_value("save","slot",slot)
	for app in registry.apps.values():
		app.save_config(cfg)
	cfg.save(user_file("active.cfg"))
	timer=0.0
	if show_message:
		notify_user("已保存至存档 "+str(slot))
	return true

func load_slot():
	var target = prepare_slot(slot)
	if not target:
		notify_user("读取存档 %d 失败" % slot)
		return false
	activate_slot(slot,target)
	return true

func activate_slot(slot_id,target):
	if active_store:
		for title in order.duplicate():
			close_app(title)
		game.produced.disconnect(produce)
		game.changed.disconnect(sync_windows)
		game.effect.disconnect(play_effect)
		game.bug_acquired.disconnect(on_bug)
		game.command_failed.disconnect(notify_user)
	slot = slot_id
	active_store = target.store
	var saved = target.saved
	reset_target=0
	icon_motion=0.0
	simulation_paused=false
	actions.clear()
	game=target.game
	RES_NAMES.clear()
	RES_COLORS.clear()
	for resource_id in game.content.columns:
		var resource = game.content.resources[resource_id]
		RES_NAMES.append(resource.name)
		RES_COLORS.append(Color(resource.color))
	game.command_failed.connect(notify_user)
	game.produced.connect(produce)
	game.changed.connect(sync_windows)
	game.effect.connect(play_effect)
	game.bug_acquired.connect(on_bug)
	saved_preferences = SlotLayout.preferences(saved)
	simulation_clock=Time.get_ticks_usec()
	last_time=0
	timer=0
	selected="感知+"
	item_key="代码优化"
	focus_kind=0
	dragging=""
	held.clear()
	auto_delay=0.0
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
	if saved:
		prefs.merge(saved.prefs,true)
	adapt_screen()
	reset_layout()
	if saved:
		windows.merge(saved.windows,true)
		icons.merge(saved.icons,true)
		order=saved.order
		icon_stack=saved.get("stack",icon_stack)
		for id in registry.icon_order:
			if not icon_stack.has(id):
				icon_stack.append(id)
		item_key=saved.get("item",item_key)
		if game.data.started:
			game.timeline.append_time(maxf(0,Time.get_unix_time_from_system()-saved.at),0.0)
	var cfg=ConfigFile.new()
	cfg.load(user_file("active.cfg"))
	for app in registry.apps.values():
		app.restore(saved,cfg)
	for title in order.duplicate():
		if registry.apps.has(title):
			registry.apps[title].open()
	finish_flights()
	fit_windows()
	sync_windows()
	restack()
	stage_seen=game.stage()
	update_targets()

func switch_slot(id):
	if id not in [1,2,3] or (active_store and slot==id):
		return
	var target = prepare_slot(id)
	if not target:
		notify_user("存档 %d 读取失败，已保留原档" % id)
		return
	if active_store and not save_slot(false):
		return
	activate_slot(id,target)
	var cfg=ConfigFile.new()
	cfg.load(user_file("active.cfg"))
	cfg.set_value("save","slot",slot)
	cfg.save(user_file("active.cfg"))

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		held.clear()
		dragging=""
		preview=Rect2()
		for app in registry.apps.values():
			if app.has_method("cancel_input"):
				app.cancel_input()
	if what==NOTIFICATION_WM_CLOSE_REQUEST and not test_mode:
		save_slot(false)

func _exit_tree():
	for title in order.duplicate():
		close_app(title)
	for app in registry.apps.values():
		app.dispose()
