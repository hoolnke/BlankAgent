extends "res://ui/surface.gd"

const Game = preload("res://core/game.gd")
const Stats = preload("res://core/statistics.gd")
const SPANS = [10,30,60,300,3600]
const PAGES = ["实时监测","来源分析","历史统计"]
const LAYOUTS = ["分栏","列表","卡片"]
const SCALES = ["线性","对称对数","相对变化"]
const PLOTS = ["单项","叠加","分图"]

var game = Game.new()
var analysis = {}
var display_options = {"layout":0, "plot":0, "axis":0, "interval":5, "clock":0,
	"span":60.0, "stock":false, "pinned":false, "formula":false}
var plot_rect = Rect2()
var source_area = Rect2()
var source_scroll = 0
var source_limit = 0
var chart_key = []
var chart = []
var resource_slots = {}
var moving_resource = -1
var drag_offset = Vector2.ZERO
var analyzer_origin = Vector2.ZERO
var simulation_paused = false

func restore_display(saved):
	if not saved is Dictionary:
		return
	var choices = {"layout":range(LAYOUTS.size()),"plot":range(PLOTS.size()),
		"axis":range(SCALES.size()),"clock":[0,1],"interval":Stats.PERIODS}
	for key in choices:
		if saved.get(key) is int and saved[key] in choices[key]:
			display_options[key] = saved[key]
	for key in ["pinned","stock","formula"]:
		if saved.get(key) is bool:
			display_options[key] = saved[key]
	var span = saved.get("span")
	if (span is float or span is int) and is_finite(span):
		display_options.span = clampf(span,1.0,86400.0)

func reset_analysis():
	analysis = {"resource_ids":game.content.columns.duplicate(), "page":0, "current":0, "chosen":[0], "pins":[], "order":[],
		"closed":[], "folded":[]}
	chart_key.clear()
	source_scroll = 0
	moving_resource = -1

func rate_text(r):
	var value = game.stats.rate(r)
	return ("+" if value > 0 else "")+number(value)+"/s"

func rate_hint(r):
	var stats = game.stats
	var made = stats.rate(r,stats.earned_column)
	var lost = stats.rate(r,stats.lost_column)
	return "原产 "+number(made+lost)+"   损失 "+number(lost)+"   实得 "+number(made)+"   消耗 "+number(stats.rate(r,stats.spent_column))+"   净增 "+rate_text(r)

func option(key, value):
	display_options[key] = value
	game.stats.clock = display_options.clock
	game.stats.period = display_options.interval
	chart_key.clear()

func cycle(key, choices):
	var i = choices.find(display_options[key])
	option(key, choices[(i+1)%choices.size()])

func flip(list, value):
	if list.has(value):
		list.erase(value)
	else:
		list.append(value)

func set_page(page):
	analysis.page = page
	source_scroll = 0

func pick_resource(r):
	analysis.current = r
	source_scroll = 0
	if not analysis.chosen.has(r):
		analysis.chosen.append(r)
	moving_resource = r
	drag_offset = hover-analyzer_origin-resource_slots[r].position

func move_resource(local):
	if moving_resource < 0:
		return
	for r in resource_slots:
		if r != moving_resource and resource_slots[r].has_point(local):
			var list = analysis.pins if analysis.pins.has(moving_resource) else analysis.order
			if list.has(r):
				var target = list.find(r)
				list.erase(moving_resource)
				list.insert(target,moving_resource)
			break
	moving_resource = -1

func choose_series(r):
	if analysis.chosen.has(r) and analysis.chosen.size() == 1:
		return
	flip(analysis.chosen,r)

func analyzer_view(w,h):
	var stats = game.stats
	var opt = display_options
	var wide = w >= 945
	var layout = opt.layout
	var page = analysis.page
	var panel_w = clampf(w*0.24,204,280)
	var top = 74.0
	var left = 18.0
	plot_rect = Rect2()
	source_area = Rect2()
	resource_slots.clear()
	for r in stats.seen:
		if not analysis.order.has(r):
			analysis.order.append(r)
	for i in 3:
		button(Rect2(18+i*102,14,98,34),PAGES[i],set_page.bind(i),page==i)
	button(Rect2(w-314,14,94,34),["游戏时间","现实时间"][opt.clock],option.bind("clock",1-opt.clock))
	button(Rect2(w-214,14,96,34),str(opt.interval)+" 秒均值",cycle.bind("interval",Stats.PERIODS))
	button(Rect2(w-112,14,94,34),LAYOUTS[layout]+"  ▾",cycle.bind("layout",[0,1,2]))
	draw_line(Vector2(0,60),Vector2(w,60),EDGE)
	if stats.seen.is_empty():
		label("等待首次获得资源",0,h/2,17,DIM,w,1)
		return
	if not stats.seen.has(analysis.current):
		analysis.current = stats.seen[0]
	var order = analysis.pins.duplicate()
	for r in analysis.order:
		if not order.has(r):
			order.append(r)
	if layout == 0:
		left = panel_w+34
		draw_line(Vector2(panel_w+16,60),Vector2(panel_w+16,h),EDGE)
		var y = top
		for group in ["收藏","基础资源","异常"]:
			var ids = []
			for r in order:
				var section = "收藏" if analysis.pins.has(r) else ("异常" if r==2 else "基础资源")
				if group == section:
					ids.append(r)
			if ids.is_empty():
				continue
			var closed = analysis.closed.has(group)
			label(("＋  " if closed else "−  ")+group,20,y,14,DIM)
			actions.append([Rect2(16,y,panel_w-6,26),flip.bind(analysis.closed,group),""])
			y+=28
			if not closed:
				for r in ids:
					resource_tile(Rect2(12,y,panel_w-8,72),r,true)
					y+=78
			y+=10
	else:
		var cell_w = (w-36)/order.size()
		for j in order.size():
			var rect = Rect2(18+j*cell_w,top,cell_w-4,78)
			if layout == 1:
				rect = Rect2(18,top+j*33,w-36,31)
			resource_tile(rect,order[j],layout==2)
		top += (order.size()*33 if layout==1 else 78)+10
	var content = Rect2(left,top,w-left-18,h-top-12)
	match page:
		0: monitor(content,wide)
		1: sources(content)
		2: summary(content)
	if moving_resource >= 0 and resource_slots.has(moving_resource):
		var rect = resource_slots[moving_resource]
		var pos = hover-drag_offset
		if rect.position.distance_to(pos)>5:
			var outline = Rect2(pos,rect.size).intersection(Rect2(0,0,w,h))
			if outline.has_area():
				draw_rect(outline,GREEN,false,1)

func resource_tile(rect,r,card):
	var pos = rect.position
	var c = RES_COLORS[r]
	var selected = r==analysis.current
	fill(rect,Color("153528") if selected else INK,c if selected else EDGE)
	resource_slots[r] = rect
	actions.append([rect,pick_resource.bind(r),"拖动排序"])
	resource_shape(r,pos+Vector2(19,16),6,-0.7)
	label(RES_NAMES[r],pos.x+34,pos.y+5,15,c)
	var amount = number(game.stats.latest[Stats.STOCK+r])
	if card:
		label(amount,pos.x+12,pos.y+34,19,TEXT,rect.size.x-92,0,mono)
		label(rate_text(r),rect.end.x-94,pos.y+37,14,c,84,2,mono)
	else:
		label(amount,pos.x+rect.size.x*0.26,pos.y+4,16,TEXT,-1,0,mono)
		label(rate_text(r),pos.x+rect.size.x*0.52,pos.y+4,16,c,-1,0,mono)
	button(Rect2(rect.end.x-61,pos.y+3,26,24),"✓" if analysis.chosen.has(r) else " ",choose_series.bind(r),analysis.chosen.has(r),true,"参与多资源对比")
	button(Rect2(rect.end.x-31,pos.y+3,26,24),"★" if analysis.pins.has(r) else "☆",flip.bind(analysis.pins,r),false,true,"收藏置顶")

func monitor(rect,wide):
	var r = analysis.current
	var opt = display_options
	var x = rect.position.x
	var y = rect.position.y
	var w = rect.size.x
	var right = rect.end.x
	var c = RES_COLORS[r]
	var stats = game.stats
	var short = rect.size.y<480
	resource_shape(r,Vector2(x+12,y+17),8,-0.65)
	label(RES_NAMES[r],x+30,y+3,20,c)
	label(number(stats.latest[Stats.STOCK+r]),x+91,y,25,TEXT,w-210,0,mono)
	label(rate_text(r),right-156,y+3,21,c,154,2,mono)
	hint(Rect2(x,y,w,36),rate_hint(r))
	y+=46
	if not short:
		var tags = ["原产/s","Bug 损失/s","实得/s","消耗/s"]
		var made = stats.rate(r,stats.earned_column)
		var lost = stats.rate(r,stats.lost_column)
		var rates = [made+lost,lost,made,stats.rate(r,stats.spent_column)]
		for j in 4:
			var width = w/4
			var pos = x+j*width
			label(tags[j],pos,y,13,DIM,width-5)
			label(number(rates[j]),pos,y+19,17,RED if j==1 and lost>0 else TEXT,width-5,0,mono)
		y+=54
	button(Rect2(x,y,86,30),"持有总量" if opt.stock else "净增长/s",option.bind("stock",not opt.stock),true)
	button(Rect2(x+91,y,62,30),PLOTS[opt.plot],cycle.bind("plot",[0,1,2]))
	button(Rect2(x+158,y,89,30),SCALES[opt.axis],cycle.bind("axis",[0,1,2]))
	if wide and w>560:
		for j in SPANS.size():
			button(Rect2(right-260+j*52,y,48,30),["10s","30s","1m","5m","1h"][j],option.bind("span",float(SPANS[j])),opt.span==SPANS[j])
	else:
		button(Rect2(right-94,y,94,30),duration(opt.span),cycle.bind("span",SPANS))
	y+=42
	var detail = 42
	if r<2:
		detail = 96 if opt.formula else 56
	plot_rect = Rect2(x,y,w,rect.end.y-y-detail-8)
	plot_area(plot_rect)
	y=plot_rect.end.y+8
	if r>2:
		return
	if r==2:
		label("每个 Bug 对每种资源的单次产量扣减 1，最低为 0",x,y+6,14,DIM,w)
		return
	var a = game.attributes(r,game.required())
	var details = "熟练度 %s    额外规模 %s    增幅 ×%s    迭代 %s" % [number(a.mastery),number(a.extra),number(a.amp),number(a.iterations)]
	label(details,x,y+6,14,DIM,w-181)
	button(Rect2(right-176,y,80,30),"计算器",Callable(self,"open_calculator").bind(r),false,true,"查看完整公式与来源")
	button(Rect2(right-90,y,90,30),"收起公式" if opt.formula else "展开公式",option.bind("formula",not opt.formula))
	if opt.formula:
		var scale_text = "(%s + %s^%.4f)" % [game.required(),number(a.extra),a.exponent] if r==0 else "(1 + %s)^%.4f" % [number(a.extra),a.exponent]
		label("单次原产 = √%s × %s × %s × %s²" % [number(a.mastery),scale_text,number(a.amp),number(a.iterations)],x,y+36,14,TEXT,w)
		var loss = 0 if game.skip_loss else game.balance("core.bug")
		label("扣减后 = max(0, %s − %s) = %s" % [number(a.gross),loss,number(maxf(0,a.gross-loss))],x,y+60,14,c,w)

func duration(seconds):
	if seconds < 60:
		return number(seconds)+" 秒"
	if seconds < 3600:
		return number(seconds/60)+" 分"
	return number(seconds/3600)+" 小时"

func axis_value(value,initial):
	match display_options.axis:
		1: return signf(value)*log(1+absf(value))
		2: return 100*(value-initial)/absf(initial) if initial else 0.0
	return value

func tick_text(value):
	match display_options.axis:
		1: return number(signf(value)*(exp(absf(value))-1))
		2: return number(value)+"%"
	return number(value)

func plot_area(rect):
	var stats = game.stats
	var opt = display_options
	var key = [stats.revision,opt.span,opt.stock,opt.interval,opt.clock,int(rect.size.x)]
	if chart_key != key:
		chart_key = key
		chart = stats.chart_rows(opt.span,rect.size.x,opt.stock)
	var series = [analysis.current] if opt.plot==0 else analysis.chosen
	var rows = series.size() if opt.plot==2 else 1
	fill(rect,INK,EDGE)
	var unit = "持有量" if opt.stock else "净增长 / 秒"
	label(unit+"   ·   "+duration(opt.span),rect.position.x+12,rect.position.y+6,13,DIM)
	for j in series.size():
		var r = series[j]
		label("● "+RES_NAMES[r],rect.end.x-64*(series.size()-j),rect.position.y+6,13,RES_COLORS[r])
	var height = (rect.size.y-54)/rows
	for j in rows:
		var box = Rect2(rect.position+Vector2(82,36+j*height),Vector2(rect.size.x-98,height-9))
		plot_lines(box,[series[j]] if rows>1 else series)
	label("−"+duration(opt.span),rect.position.x+82,rect.end.y-23,12,DIM)
	label("−"+duration(opt.span/2),rect.get_center().x-14,rect.end.y-23,12,DIM,94,1)
	label("现在",rect.end.x-46,rect.end.y-23,12,DIM)
	if rect.has_point(hover) and not chart.is_empty():
		var t = stats.clocks[stats.clock] - opt.span*clampf((rect.end.x-16-hover.x)/(rect.size.x-98),0,1)
		var row = stats.baseline(chart,t,0)
		var ago = stats.clocks[stats.clock]-row[0]
		var msg = duration(ago)+"前"
		for r in series:
			msg+="    "+RES_NAMES[r]+" "+number(row[r+1])+("" if opt.stock else "/s")
		hint(rect,msg)

func plot_lines(box,series):
	var opt = display_options
	var origins = {}
	var bottom = 0.0
	var top = 0.0
	for r in series:
		origins[r] = 0.0
		for row in chart:
			if row[r+1] != 0:
				origins[r] = row[r+1]
				break
	for row in chart:
		for r in series:
			var v = axis_value(row[r+1],origins[r])
			top = maxf(top,v)
			bottom = minf(bottom,v)
	if top == bottom:
		top += 1
	var ticks = 4 if box.size.y>135 else 1
	for i in ticks+1:
		var ratio = float(i)/ticks
		var y = box.position.y + box.size.y*ratio
		draw_line(Vector2(box.position.x,y),Vector2(box.end.x,y),Color("1a392c"))
		label(tick_text(lerpf(top,bottom,ratio)),box.position.x-79,y-8,12,DIM,71,2,mono)
	for j in range(1,4):
		var x = box.position.x+box.size.x*j/4
		draw_line(Vector2(x,box.position.y),Vector2(x,box.end.y),Color("11271f"))
	for r in series:
		var line = PackedVector2Array()
		for row in chart:
			var age = game.stats.clocks[game.stats.clock]-row[0]
			var v = axis_value(row[r+1],origins[r])
			line.append(box.end-Vector2(box.size.x*clampf(age/opt.span,0,1),box.size.y*(v-bottom)/(top-bottom)))
		if line.size()>1:
			draw_polyline(line,RES_COLORS[r],2.0,true)
		if line.size():
			draw_circle(line[-1],3,RES_COLORS[r],true,-1,true)

func sources(rect):
	var r = analysis.current
	var t = game.stats.totals[r]
	var x = rect.position.x
	var y = rect.position.y
	var w = rect.size.x
	label(RES_NAMES[r]+"  /  累计来源",x,y,18,RES_COLORS[r])
	label("实得 "+number(t.earned)+"     损失 "+number(t.lost),x,y+2,14,DIM,w,2)
	y+=43
	var tree = {}
	for path in t.sources:
		var node = ""
		for part in path.split("/"):
			node = part if node.is_empty() else node+"/"+part
			tree[node] = tree.get(node,0.0)+t.sources[path]
	var rows = []
	for i in game.data.boards.size():
		if i>=game.board_count() and not t.windows.has(i):
			continue
		rows.append(["点阵 0"+str(i+1),t.windows.get(i,0.0),0,""])
	var keys = tree.keys()
	keys.sort()
	for path in keys:
		var visible_row = true
		for parent in analysis.folded:
			if path.begins_with(parent+"/"):
				visible_row = false
		if not visible_row:
			continue
		var folder = not t.sources.has(path)
		var prefix = ("＋ " if analysis.folded.has(path) else "− ") if folder else ""
		rows.append([prefix+path.get_file(),tree[path],path.count("/"),path if folder else ""])
	source_area = Rect2(x,y,w,rect.end.y-y)
	var limit = floori(source_area.size.y/39)
	source_limit = maxi(0,rows.size()-limit)
	source_scroll = clampi(source_scroll,0,source_limit)
	for j in range(source_scroll,mini(rows.size(),source_scroll+limit)):
		var row = rows[j]
		var ratio = row[1]/t.earned if t.earned>0 else 0.0
		label(row[0],x+row[2]*14,y+5,14,TEXT,146)
		label(number(row[1]),x+w-110,y+5,15,TEXT,110,2,mono)
		label("%.1f%%" % (ratio*100),x+145,y+6,14,DIM,65,2,mono)
		fill(Rect2(x+222,y+13,w-346,6),EDGE)
		fill(Rect2(x+222,y+13,(w-346)*ratio,6),RES_COLORS[r])
		if row[3]:
			actions.append([Rect2(x,y,w,36),flip.bind(analysis.folded,row[3]),"展开或折叠来源"])
		y+=39
	if source_limit>0:
		fill(Rect2(rect.end.x-2,source_area.position.y+(source_area.size.y-40)*source_scroll/source_limit,2,40),DIM)

func summary(rect):
	var r = analysis.current
	var t = game.stats.totals[r]
	var names = ["累计获得量","累计消耗量","累计 Bug 损失","最高每秒产量","最高持有量","累计生产次数"]
	var fields = ["earned","spent","lost","peak","maximum","count"]
	label(RES_NAMES[r]+"  /  历史统计",rect.position.x,rect.position.y,18,RES_COLORS[r])
	var cell = Vector2(rect.size.x/2,(rect.size.y-100)/3)
	for i in fields.size():
		var pos = rect.position+Vector2(0,44)+cell*Vector2(i%2,floori(i/2.0))
		fill(Rect2(pos,cell-Vector2(8,8)),INK,EDGE)
		label(names[i],pos.x+16,pos.y+12,14,DIM)
		label(number(t[fields[i]]),pos.x+16,pos.y+cell.y*0.45,22,TEXT,-1,0,mono)
	button(Rect2(rect.position.x,rect.end.y-44,235,34),"查看来源与窗口累计贡献  →",set_page.bind(1))
