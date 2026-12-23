extends "res://desktop/application.gd"

func setup():
	id = "core.board."+str(index)
	title = "点阵 %02d" % (index+1)
	minimum = Vector2(286,250)
	rect = Rect2(128,324,minf(640,ui.size.x*0.345),480) if not index else Rect2(410,240,640,480)
	opened = index == 0
	closable = false
	icon_on_minimize = true
	effect_layer = true

func window_title(width,height):
	return "点阵" if width<450 or height<366 else title

func sync():
	if index >= game.board_count():
		ui.order.erase(title)
	elif not ui.order.has(title):
		ui.open_window(title)

func drag(pos,delta):
	if ui.dragging == "draw" and game.level("连续"):
		touch_point(pos)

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

func toggle_loop():
	var old = game.data.running
	game.request("toggle",[index])
	if old != game.data.running:
		if old>=0:
			ui.switch_flash[old] = 0.2
		if game.data.running>=0:
			ui.switch_flash[index] = 0.2
		ui.stage_seen = 0
		ui.stage_flash = 0.0

func draw(w,h):
	var d = game.data
	var b = d.boards[index]
	var auto = index == d.running
	var sel = b.progress if auto else b.selection
	var compact = w<450 or h<330
	var footer = 56 if compact else 73
	var area = Rect2(14,40,w-28,h-40-footer)
	ui.board_areas[index] = area
	ui.label("%d × %d" % [game.grid(),game.grid()],18,9,15,ui.GREEN)
	ui.label("选点  %d / %d" % [sel.size(),game.required()],85,10,14,ui.DIM)
	ui.label("循环中" if auto else "手动",w-122,10,14,ui.AQUA if auto else ui.DIM,104,2)
	ui.fill(area,Color("030906"),ui.EDGE)
	var rad = radius(area)
	var over = nearest_point(area,ui.hover) if not auto else -1
	if not auto and sel.size() and over>=0 and not sel.has(over):
		ui.draw_line(point_pos(area,sel[0]),point_pos(area,over),Color(ui.GREEN,0.4),1.6*rad,true)
	var completed = ui.auto_paths.get(index,{})
	if auto and completed and completed.path.size()==2:
		ui.draw_line(point_pos(area,completed.path[0]),point_pos(area,completed.path[1]),ui.GREEN,1.6*rad,true)
	for i in game.grid()*game.grid():
		var chosen = sel.has(i) and completed.is_empty()
		var c = Color("ffe550") if chosen else (Color("c8ffcd") if over==i else ui.GREEN)
		var factor = 1.25 if chosen else (1.15 if over==i else 1.0)
		ui.draw_circle(point_pos(area,i),rad*factor,c,true,-1,true)
	if not auto:
		ui.actions.append([area,start_drawing,""])
	if not compact:
		var space = w-(249 if auto and game.level("死循环") else 151)
		ui.label("+"+ui.number(b.last[0])+" 点   +"+ui.number(b.last[1])+" 线",16,h-61,14,ui.TEXT,space)
		if auto:
			var base = game.stats.click_rate(0)
			var extra = game.stats.click_rate(1)
			ui.label(ui.number(base+extra)+" 次/s",16,h-32,14,ui.AQUA)
			ui.hint(Rect2(14,h-35,109,27),"基础 "+ui.number(base)+"    额外 "+ui.number(extra)+" 次/s")
		else:
			ui.label("已结算  "+str(b.count),16,h-32,13,ui.DIM)
		if game.level("内存记忆"):
			var stage = game.stage() if auto else 0
			for i in 5:
				var color = ui.GREEN if i<stage else ui.EDGE
				if auto and ui.stage_flash>0 and i<stage:
					color = color.lerp(Color.WHITE,absf(sin(ui.stage_flash*16)))
				ui.fill(Rect2(126+i*13,h-27,9,9),color)
	if game.level("循环"):
		var enabled = not b.target.is_empty() and d.lock<=0
		var rect = Rect2(w-132,h-footer/2.0-17,116,34)
		ui.button(rect,"停止循环" if auto else "开始循环",toggle_loop,auto,enabled)
		if ui.switch_flash[index]>0:
			var c = Color(Color.WHITE if auto else ui.GREEN,ui.switch_flash[index]*5)
			ui.draw_rect(rect,c,false,2)
		if auto and game.level("死循环"):
			var text = "%d s" % ceili(d.lock) if d.lock>0 else ("解除锁定" if d.dead else "死循环")
			ui.button(Rect2(w-235,rect.position.y,92,34),text,game.request.bind("dead_loop"),d.dead,d.lock<=0)
	if auto:
		ui.fill(Rect2(14,area.end.y,area.size.x*minf(1,d.elapsed/game.interval()),2),ui.AQUA)
		if ui.stage_flash>0:
			var phase = 1-ui.stage_flash/0.6
			var pos = area.position+Vector2(phase*(area.size.x-58),0)
			ui.draw_line(pos,pos+Vector2(58,0),ui.GREEN,2)

func start_drawing():
	ui.dragging="draw"
	touch_point(ui.drag_origin)

func touch_point(pos):
	var id = title
	if ui.top_at(pos)!=id:
		return
	var local=pos-ui.frame(id).position-Vector2(0,ui.HEADER)
	var nearest=nearest_point(ui.board_areas[index],local)
	if nearest>=0:
		var board = game.data.boards[index]
		var previous = board.count
		if not board.selection.has(nearest) and game.speed>0:
			ui.release_shape(index)
		game.select(index,nearest)
		if board.count>previous:
			ui.dragging=""
