extends "res://apps/calculator/calculator_controls.gd"

const ROW = 32
const TOP = 101
const EXPRESSIONS = [
	["√","M"," × (","N"," + Δ","B","^X",") × ","I"," × ","C","^2"],
	["√","M"," × (1 + Δ","B",")","^X"," × ","I"," × ","C","^2"]
]

func draw(w,h):
	calc_update()
	calc_width = clampf(w*0.25,244,320)
	calc_focus = ""
	for hit in calc_hits:
		if hit.has("symbol") and hit.rect.has_point(ui.hover):
			calc_focus = hit.symbol
	calc_hits.clear()
	for i in 4:
		ui.button(Rect2(12+94*i,10,90,32),CALC_PAGES[i],calc_page_change.bind(i),i==calc_page)
	var status = "模拟 · 暂停中" if ui.simulation_paused else ("已冻结" if calc_frozen else "实时")
	ui.label(status,w-362,16,14,ui.AMBER if ui.simulation_paused else ui.GREEN,103,2)
	ui.button(Rect2(w-249,10,76,32),"继续显示" if calc_frozen else "冻结显示",func(): calc_frozen=not calc_frozen,calc_frozen,not ui.simulation_paused)
	ui.button(Rect2(w-168,10,74,32),str(CALC_REFRESH[calc_refresh])+" 秒",next_refresh,false,true,"实时刷新间隔")
	ui.button(Rect2(w-89,10,77,32),str(calc_digits)+" 位",pick_digits,false,true,"显示小数位数")
	for r in 2:
		ui.button(Rect2(12+67*r,54,63,32),ui.RES_NAMES[r],toggle_calc_resource.bind(r),r in calc_resources)
	ui.button(Rect2(146,54,85,32),"并排比较",show_both,calc_resources.size()==2)
	var x = calc_width+12
	ui.button(Rect2(x,54,113,32),Model.MODES[calc_options.mode]+" ▾",pick_probability)
	if calc_options.mode==2:
		ui.button(Rect2(x+119,54,76,32),"思考",toggle_chance.bind("thought"),calc_options.thought)
		ui.button(Rect2(x+201,54,76,32),"幻觉",toggle_chance.bind("illusion"),calc_options.illusion)
	else:
		ui.label("思考与幻觉按所选规则结算",x+125,60,13,ui.DIM,w-x-246)
	if calc_page>=2:
		ui.button(Rect2(w-122,54,110,32),"用实时数据" if ui.simulation_paused else "用模拟数据",switch_dataset)
	ui.draw_line(Vector2(0,94),Vector2(w,94),ui.EDGE)
	ui.draw_line(Vector2(calc_width,94),Vector2(calc_width,h),ui.EDGE)
	if calc_page==3:
		curve_controls(h)
		draw_curves(Rect2(calc_width+20,TOP+8,w-calc_width-40,h-TOP-25))
	else:
		if ui.simulation_paused:
			simulation_controls(h)
		else:
			live_controls(h)
		if jump_to and Time.get_ticks_msec()>=jump_after:
			calc_open[jump_to] = true
		var rows = analysis_rows() if calc_page==2 else result_rows()
		draw_calc_rows(rows,calc_width+15,w-calc_width-30,h)

func show_both():
	calc_resources = [0,1]
	calc_scroll = 0
	calc_dirty = true

func switch_dataset():
	var page = calc_page
	calc_page_change(0 if ui.simulation_paused else 1)
	calc_page = page

func pick_digits():
	var choices = []
	for n in 13:
		choices.append(str(n)+" 位小数")
	ask_choices("显示精度",choices,func(i): calc_digits=i)

func next_refresh():
	calc_refresh = (calc_refresh+1)%CALC_REFRESH.size()
	calc_time = 0

func toggle_calc_resource(r):
	if calc_resources.size()==1:
		calc_resources = [r]
	else:
		calc_resources.erase(r)
	calc_scroll = 0
	calc_dirty = true

func pick_probability():
	ask_choices("概率效果",Model.MODES,func(i):
		calc_options.mode = i
		calc_dirty = true
	)

func toggle_chance(key):
	calc_options[key] = not calc_options[key]
	calc_dirty = true

func live_controls(h):
	var p = calc_live
	var w = calc_width-26
	ui.label("当前图形",15,TOP+8,14,ui.DIM)
	ui.label("两点连线" if p.shape else "单点",15,TOP+32,23,ui.GREEN)
	var y = TOP+79
	for pair in [["频率 F",p.hz],["资源指数 X",calc_results[0].X],["持有 Bug",p.bugs],["累计熟练度",p.learning],["本次生效",calc_results[0].active]]:
		ui.label(pair[0],15,y,14,ui.DIM)
		calc_value(pair[1],Rect2(101,y-4,w-86,27),ui.TEXT)
		y += 31
	ui.label("自迭代 · "+("已装备" if p["装备自迭代"] else "未装备"),15,y+6,15,ui.AQUA)
	ui.button(Rect2(14,y+39,w,32),"模拟装备自迭代",try_learning,false,not p["装备自迭代"])
	ui.button(Rect2(14,y+79,w,32),"预测 "+str(calc_range["预测秒数"])+" 秒",range_prompt.bind("预测秒数"))
	if h>550:
		ui.info("悬停查看完整数值，单击字母定位来源，右键复制。",15,h-71,w)

func set_group(i):
	calc_group = i
	calc_side = 0

func simulation_controls(h):
	var w = calc_width-22
	var half = (w-4)/2
	ui.button(Rect2(11,TOP,half,29),"读取游戏数据",func(): calc_use(model.snapshot(game)))
	ui.button(Rect2(15+half,TOP,half,29),"初始值",func(): calc_use(model.defaults))
	ui.button(Rect2(11,TOP+34,half,29),"已解除限制" if calc_unlimited else "正常限制",calc_limits,calc_unlimited,true,"正常限制检查科技门槛、内存和格子")
	ui.button(Rect2(15+half,TOP+34,half,29),"恢复等级上限",cap_levels)
	var titles = ["方案","保存","删除","导入","导出"]
	var callbacks = [choose_preset,name_preset,delete_preset,calc_file.bind(false),calc_file.bind(true)]
	for i in titles.size():
		ui.button(Rect2(11+i*w/5,TOP+68,w/5-2,28),titles[i],callbacks[i],false,i!=2 or not calc_presets.is_empty())
	for i in CALC_GROUPS.size():
		ui.button(Rect2(11+(i%3)*w/3,TOP+106+floori(i/3.0)*31,w/3-3,28),CALC_GROUPS[i],set_group.bind(i),i==calc_group)
	var keys = model.groups[CALC_GROUPS[calc_group]]
	var top = TOP+177
	var count = maxi(1,floori((h-top-35)/56.0))
	side_limit = maxi(0,keys.size()-count)
	calc_side = mini(calc_side,side_limit)
	for i in mini(count,keys.size()):
		param_row(keys[calc_side+i],top+i*56,w)
	var help = "滚轮调整数值 · Shift ±10"
	if calc_group==0:
		help = "两项速率填 0 表示自动"
	if calc_group>=4:
		help = "点击模式切换 · 双击公式可编辑"
	ui.label(help,12,h-29,12,ui.DIM,w-49)
	ui.label("%d/%d" % [mini(calc_side+count,keys.size()),keys.size()],calc_width-63,h-29,12,ui.DIM,52,2)

func choose_preset():
	ask_choices("读取方案",BUILT_INS+calc_presets.keys(),calc_preset)

func name_preset():
	ask_text("保存模拟方案 · 同名覆盖","",save_preset)

func delete_preset():
	ask_choices("选择要删除的自定义方案",calc_presets.keys(),func(i): calc_presets.erase(calc_presets.keys()[i]))

func param_row(key,y,w):
	var spec = model.specs[key]
	var title = spec.title
	var value = calc_sim[key]
	var color = ui.TEXT
	var mode_key = "mode"+key
	var item = model.cfg.items.has(key)
	if item or model.tech.has(key):
		var cap = model.normal_cap(key)
		title += "   Lv."+str(value)+" / "+str(cap)
		if value>cap:
			color = ui.AMBER
		if item:
			var on = calc_sim[model.equipped_keys[key]]
			ui.button(Rect2(w-60,y,70,22),"已装备" if on else "未装备",calc_edit.bind(model.equipped_keys[key],1-on),on==1)
	if calc_sim.has(mode_key):
		var mode = calc_sim[mode_key]
		ui.button(Rect2(w-65,y,75,22),["跟随","固定值","额外加成"][mode],change_mode.bind(key),mode>0)
		if not mode:
			value = calc_results[Model.NAMES.find(key.left(1))][key.right(1)]
	ui.label(title,12,y,14,color,w-73 if item or calc_sim.has(mode_key) else w)
	var rect = Rect2(45,y+23,w-68,28)
	if spec.max==1 and spec.min==0:
		var text = "开启" if value else "关闭"
		if key in ["focus","shape"]:
			text = Model.NAMES[int(value)]
		ui.button(Rect2(12,y+23,w-2,28),text,calc_edit.bind(key,1-value),bool(value))
		return
	ui.button(Rect2(11,y+23,31,28),"−",calc_bump.bind(key,-1))
	ui.button(Rect2(w-20,y+23,31,28),"+",calc_bump.bind(key,1))
	var text = str(int(value)) if spec.int else calc_fmt(value)
	ui.button(rect,text,edit_param.bind(key,value),false,true,calc_exact(value)+" · 滚轮调整，Shift ±10")
	calc_hits.append({"rect":rect,"key":key,"copy":calc_exact(value)})

func edit_param(key,value):
	ask_number(model.specs[key].title,value,func(v): calc_edit(key,v))

func change_mode(key):
	var mode_key = "mode"+key
	var mode = (calc_sim[mode_key]+1)%3
	calc_sim[mode_key] = mode
	if mode==1:
		calc_sim[key] = calc_results[Model.NAMES.find(key.left(1))][key.right(1)]
	else:
		calc_sim[key] = 0
	calc_dirty = true

func result_rows():
	var rows = [["heading","单次结算","formula"]]
	if calc_open.formula:
		rows.append(["expression",false])
		rows.append(["expression",true])
		rows.append(["intermediate"])
		rows.append(["deduction"])
	rows.append(["value","最终获得","gain"])
	rows.append(["heading","结算步骤","steps"])
	if calc_open.steps:
		rows.append_array([["value","结算资格概率","eligible"],["value","扣减前产量","gross"],
			["value","Bug 实际损失","loss"],["value","扣减后收益","net"],["value","思考触发率","thought"],
			["value","思考附加","bonus"],["value","近似值补差","rounding"]])
	rows.append(["heading","产量与点击 · 每游戏秒","speed"])
	if calc_open.speed:
		rows.append_array([["value","基础点击","clicks"],["value","额外点击","extra"],
			["value","预计成图","rate"],["value","理论每秒","per_second"]])
		if calc_rate_clock:
			rows.append(["real_rate"])
		rows.append(["rates"])
	rows.append(["heading","属性来源",""])
	for symbol in ["M","N","B","I","C","F","X","D"]:
		rows.append(["symbol",symbol])
		if not calc_open.get(symbol,false):
			continue
		var names = []
		for r in calc_resources:
			for key in calc_sources[r].get(symbol,{}):
				if not names.has(key):
					names.append(key)
		for key in names:
			rows.append(["source",symbol,key])
		if not names:
			var detail = {"N":"当前图形的参与点数","C":"资源初始迭代次数来自配置",
				"F":"当前运行频率，计算下限 2 Hz","X":"X = 1 − 0.25 / (1 + log₁₀(F / 2))",
				"D":"每种资源独立扣除，最低为 0"}
			rows.append(["text",detail[symbol]])
		if symbol in Model.FIELDS:
			for r in calc_resources:
				var key = Model.NAMES[r]+symbol
				var mode = calc_parameters()["mode"+key]
				if mode:
					rows.append(["text",ui.RES_NAMES[r]+(" · 固定值 " if mode==1 else " · 额外加成 ")+calc_fmt(calc_parameters()[key])])
	rows.append(["heading","自迭代 · 成长预测","learning"])
	if calc_open.learning:
		var p = calc_parameters()
		var result = calc_results[0]
		rows.append(["learn_status"])
		if not p["装备自迭代"]:
			rows.append(["equipped_gain"])
		rows.append(["text","历史累计 "+calc_fmt(p.learning)+"    生效 "+calc_fmt(result.active)+"    每次 +"+calc_fmt(result.step)])
		rows.append(["text","累计产生 "+str(p.generated)+" Bug    距下次 "+calc_fmt(result.gap)])
		if result.step>0:
			var count = ceili(result.gap/result.step-1e-9)
			var duration = calc_fmt(count/result.rate)+" 秒" if result.rate>0 else "未自动生产"
			rows.append(["text","下一个 Bug 还需 %d 次结算 · %s" % [count,duration]])
		var time = calc_range["预测秒数"]
		if not calc_cache.has("forecast"):
			calc_cache.forecast = model.project(p,time*result.rate,result.step)
		rows.append(["forecast",calc_cache.forecast,time])
		rows.append(["future_gain",calc_cache.forecast])
		rows.append(["text","按当前成图速度，仅推进自迭代及其产生的 Bug。"])
	return rows

func analysis_rows():
	var rows = []
	var p = calc_parameters()
	for r in calc_resources:
		var result = calc_results[r]
		if not calc_cache.has(r):
			calc_cache[r] = model.compare(p,r,calc_options,result)
		rows.append(["heading",ui.RES_NAMES[r]+" · 单次 "+calc_fmt(result.gain)+"    按升一级增量排序",""])
		rows.append(["text","各项独立移除后复算，贡献率以当前收益为分母。"])
		rows.append(["comparison",["来源","移除后","贡献量","贡献率","升一级","至满级","升级/s"]])
		for entry in calc_cache[r]:
			var share = calc_fmt(100*entry.contribution/result.gain)+"%" if result.gain else "—"
			rows.append(["comparison",[entry.key+" "+str(entry.rank),entry.removed,entry.contribution,share,entry.next,entry.full,entry.speed]])
		rows.append(["heading",ui.RES_NAMES[r]+" · 属性敏感度",""])
		for symbol in Model.FIELDS:
			var trial = p.duplicate()
			var key = Model.NAMES[r]+symbol
			trial["mode"+key] = 1
			var increment = 1 if symbol=="C" else result[symbol]*0.01
			trial[key] = result[symbol]+increment
			var diff = model.evaluate(trial,r,calc_options).gain-result.gain
			var percent = calc_fmt(100*diff/result.gain)+"%" if result.gain else "—"
			var desc = " +1 次" if symbol=="C" else " +1%"
			rows.append(["text",Model.TERMS[symbol]+desc+"     产量变化 "+calc_fmt(diff)+"    "+percent])
	return rows

func toggle_row(key):
	calc_open[key] = not calc_open.get(key,false)

func draw_calc_rows(rows,x,w,h):
	var count = maxi(1,floori((h-TOP-32)/float(ROW)))
	calc_limit = maxi(0,rows.size()-count)
	if jump_to and Time.get_ticks_msec()>=jump_after:
		calc_scroll = rows.find(["symbol",jump_to])
		jump_to = ""
	calc_scroll = clampi(calc_scroll,0,calc_limit)
	for i in mini(count,rows.size()):
		var row = rows[i+calc_scroll]
		var y = TOP+i*ROW
		if i%2==1:
			ui.fill(Rect2(x,y,w,ROW),Color("0c211a"))
		var column = w/calc_resources.size()
		var indent = minf(160,w*0.31)
		var width = (w-indent)/calc_resources.size()
		match row[0]:
			"heading":
				ui.fill(Rect2(x,y,w,ROW-2),Color("15372a"))
				var key = row[2]
				var title = row[1]
				if key:
					title = ("−   " if calc_open[key] else "+   ")+title
					ui.actions.append([Rect2(x,y,w,ROW),toggle_row.bind(key),"展开 / 收起"])
				ui.label(title,x+9,y+5,15,ui.GREEN,w-14)
				if key and calc_page!=2:
					for j in calc_resources.size():
						var r = calc_resources[j]
						ui.label(ui.RES_NAMES[r],x+indent+j*width,y+5,15,ui.RES_COLORS[r],width-12,2)
			"expression","intermediate","deduction":
				for j in calc_resources.size():
					draw_equation(row,calc_resources[j],Rect2(x+j*column,y,column,ROW))
			"value","symbol","source","rates","real_rate","future_gain","equipped_gain":
				var title = row[1] if row.size()>1 else ""
				var symbol = ""
				if row[0]=="symbol":
					symbol = row[1]
					title = ("− " if calc_open.get(symbol,false) else "+ ")+symbol+"  "+SYMBOLS[symbol].get_slice(" · ",0)
					ui.actions.append([Rect2(x,y,indent,ROW),toggle_row.bind(symbol),SYMBOLS[symbol]])
				elif row[0]=="source":
					title = "     "+("× " if row[1]=="I" else "")+row[2]
				elif row[0]=="rates":
					title = "实测 / 现实秒" if calc_rate_clock else "实测 / 游戏秒"
				elif row[0]=="real_rate":
					title = "理论 / 现实秒"
				elif row[0]=="future_gain":
					title = "预计单次收益"
				elif row[0]=="equipped_gain":
					title = "装备后收益变化"
				ui.label(title,x+7,y+6,14,ui.GREEN if symbol and symbol==calc_focus else ui.DIM,indent-8)
				for j in calc_resources.size():
					var r = calc_resources[j]
					var rect = Rect2(x+indent+j*width,y,width-10,ROW)
					var value
					var field = ""
					match row[0]:
						"value","symbol":
							field = row[2] if row[0]=="value" else symbol
							value = calc_results[r][field]
						"source": value = calc_sources[r].get(row[1],{}).get(row[2])
						"rates": value = calc_rates[r]
						"real_rate": value = calc_results[r].per_second*calc_rate_speed
						"future_gain":
							var key = "future"+str(r)
							if not calc_cache.has(key):
								calc_cache[key] = model.evaluate(row[1],r,calc_options).gain
							value = calc_cache[key]
						"equipped_gain":
							var key = "equipped"+str(r)
							if not calc_cache.has(key):
								var trial = calc_parameters().duplicate()
								trial["装备自迭代"] = 1
								trial["自迭代"] = maxi(1,trial["自迭代"])
								calc_cache[key] = model.evaluate(trial,r,calc_options).gain-calc_results[r].gain
							value = calc_cache[key]
					if value==null:
						ui.label("—",rect.position.x,y+5,14,ui.DIM,rect.size.x,2)
					elif field in ["eligible","thought"]:
						ui.label(calc_fmt(value*100)+"%",rect.position.x,y+5,14,ui.RES_COLORS[r],rect.size.x,2)
						ui.hint(rect,calc_exact(value))
					else:
						calc_value(value,rect,ui.RES_COLORS[r],str(r)+field,symbol,r)
			"text": ui.label(row[1],x+9,y+6,14,ui.TEXT,w-15)
			"learn_status":
				var on = calc_parameters()["装备自迭代"]
				ui.label("自迭代 Lv.%d   ·   %s" % [calc_parameters()["自迭代"],"已装备" if on else "未装备"],x+9,y+5,14,ui.AQUA)
				ui.button(Rect2(x+w-142,y+1,138,29),"模拟装备",try_learning,false,not on)
			"forecast":
				ui.button(Rect2(x+5,y+1,128,29),str(row[2])+" 秒后",range_prompt.bind("预测秒数"))
				ui.label("累计 "+calc_fmt(row[1].learning)+"    Bug "+str(row[1].bugs),x+146,y+6,14,ui.AMBER,w-148)
			"comparison": draw_comparison(row[1],x,y,w)
	if calc_limit:
		var rail = h-TOP-34
		var length = rail*count/rows.size()
		ui.fill(Rect2(x+w+4,TOP+calc_scroll*(rail-length)/calc_limit,3,length),ui.EDGE)
	var note_text = "滚轮浏览  %d / %d" % [mini(calc_scroll+count,rows.size()),rows.size()]
	ui.label(note_text,x,h-27,13,ui.DIM,w,2)

func draw_comparison(values,x,y,w):
	var column = (w-100)/6
	ui.label(values[0],x+5,y+6,13,ui.TEXT,96)
	for j in 6:
		var value = values[j+1]
		var rect = Rect2(x+100+j*column,y,column-4,ROW)
		if value is String:
			ui.label(value,rect.position.x,y+6,13,ui.DIM,rect.size.x,2)
			ui.hint(rect,value)
		else:
			calc_value(value,rect,ui.GREEN if value>0 else (ui.RED if value<0 else ui.DIM))

func calc_value(value,rect,tint,token="",symbol="",r=0):
	var text = calc_fmt(value)
	var exact = calc_exact(value)
	var change = calc_changes.get(token)
	var value_width = rect.size.x
	if change and change[1]>Time.get_ticks_msec():
		tint = ui.GREEN if change[0]>0 else ui.RED
		ui.fill(rect,Color(tint,0.08))
		var diff = ("+" if change[0]>0 else "")+calc_fmt(change[0])
		if rect.size.x>160 and ui.mono.get_string_size(text,0,-1,15).x<rect.size.x*0.6:
			ui.label(diff,rect.position.x+2,rect.position.y+7,12,tint,rect.size.x*0.4)
			value_width *= 0.6
		exact += "   Δ "+diff
	if symbol and calc_focus==symbol:
		ui.fill(rect,Color(ui.GREEN,0.12))
	var font_size = clampi(floori(value_width/(maxi(1,text.length())*0.58)),11,15)
	ui.label(text,rect.position.x,rect.get_center().y-10,font_size,tint,rect.size.x,2,ui.mono)
	var hit = {"rect":rect,"copy":calc_exact(value)}
	if symbol:
		exact = SYMBOLS[symbol]+"   "+exact
		hit["symbol"] = symbol
		hit["r"] = r
	calc_hits.append(hit)
	ui.hint(rect,exact)

func draw_equation(row,r,rect):
	var a = calc_results[r]
	var parts = EXPRESSIONS[r].duplicate()
	var substitute = row[0]=="expression" and row[1]
	var numerical = substitute or row[0]!="expression"
	if row[0]=="intermediate":
		parts = [calc_fmt(sqrt(a.M))," × ",calc_fmt(a.a.scale)," × ","I"," × ",calc_fmt(a.C*a.C)," = ",calc_fmt(a.a.gross)]
	elif row[0]=="deduction":
		parts = ["max(0, ",calc_fmt(a.a.gross)," − ","D",") = ",calc_fmt(maxf(0,a.a.gross-a.D))]
	elif not substitute:
		parts = ["R = max(0, "]+parts+[" − ","D",")"]
	var pieces = []
	var full = ""
	var extent = 0.0
	for part in parts:
		var power = part.begins_with("^")
		var raw = part.trim_prefix("^")
		var symbol = raw if SYMBOLS.has(raw) else ""
		var text = calc_fmt(a[symbol]) if numerical and symbol else raw
		if substitute and part==" + Δ":
			text = " + "
		var f = 12 if power else 16
		var width = ui.face.get_string_size(text,0,-1,f).x
		pieces.append([text,symbol,power,width,f])
		extent += width
		full += ("^" if power else "")+text
	var ratio = minf(1.0,(rect.size.x-12)/maxf(1,extent))
	if not a.eligible:
		full += "   本次无该资源"
	var origin = rect.get_center()-Vector2(extent*ratio/2,0)
	calc_hits.append({"rect":rect,"copy":full})
	ui.hint(rect,full+"    右键复制")
	var offset = ui.frame(title).position+Vector2(0,ui.HEADER)
	ui.draw_set_transform(offset+origin,0,Vector2.ONE*ratio)
	var pos = 0.0
	for part in pieces:
		var symbol = part[1]
		var tint = ui.TEXT if a.eligible else ui.DIM
		if symbol:
			var hit = Rect2(origin.x+pos*ratio,rect.position.y,maxf(5,part[3]*ratio),ROW)
			var change = calc_changes.get(str(r)+symbol)
			tint = ui.RES_COLORS[r]
			if change and change[1]>Time.get_ticks_msec():
				tint = ui.GREEN if change[0]>0 else ui.RED
			if symbol==calc_focus:
				ui.fill(Rect2(pos,-13,part[3],26),Color(ui.GREEN,0.25))
			ui.hint(hit,SYMBOLS[symbol]+"   "+calc_exact(a[symbol]))
			calc_hits.append({"rect":hit,"symbol":symbol,"r":r,"copy":calc_exact(a[symbol])})
		ui.label(part[0],pos,-17 if part[2] else -10,part[4],tint)
		pos += part[3]
	ui.draw_set_transform(offset)

func range_prompt(key):
	ask_number(key,calc_range[key],func(value):
		var v = clampf(value,0,1e12)
		if key=="步长":
			v = maxf(0.000001,v)
		if (key=="起点" and v>=calc_range["终点"]) or (key=="终点" and v<=calc_range["起点"]):
			ui.notify_user("终点须大于起点")
			return
		calc_range[key] = v
		calc_cache.clear()
	)

func choose_axis(second):
	var titles = model.axis_names.values()
	if second:
		titles.push_front("关闭对比")
	ask_choices("对比参数" if second else "横轴参数",titles,func(i):
		if second:
			calc_axis_b = "" if i==0 else model.axis_names.keys()[i-1]
		else:
			calc_axis = model.axis_names.keys()[i]
		calc_cache.clear()
	)

func choose_metric():
	ask_choices("纵轴指标",Model.METRICS,func(i):
		calc_metric = i
		calc_cache.clear()
	)

func curve_controls(h):
	var w = calc_width-26
	var y = TOP
	var titles = ["横轴","对比参数","纵轴"]
	var choices = [model.axis_names[calc_axis],model.axis_names.get(calc_axis_b,"关闭对比"),Model.METRICS[calc_metric]]
	var callbacks = [choose_axis.bind(false),choose_axis.bind(true),choose_metric]
	for i in 3:
		ui.label(titles[i],14,y+2,14,ui.DIM)
		ui.button(Rect2(14,y+24,w,31),choices[i]+" ▾",callbacks[i])
		y += 63
	for key in calc_range:
		ui.label(key,14,y+5,14,ui.DIM)
		ui.button(Rect2(94,y,w-80,30),str(calc_range[key]),range_prompt.bind(key))
		y += 36
	ui.button(Rect2(14,y+3,w,31),"纵轴 · 对称对数" if calc_log else "纵轴 · 线性",func(): calc_log=not calc_log)
	if h>y+100:
		ui.info("时间预测固定成图速度，仅推进自迭代与对应 Bug。累计收益按采样区间估算。",14,y+47,w,4)

func transformed(v):
	if calc_log:
		return signf(v)*log(1+absf(v))/log(10.0)
	return v

func draw_curves(area):
	var graph = Rect2(area.position+Vector2(86,78),area.size-Vector2(105,153))
	var minimum = 0.0
	var maximum = 0.0
	var start = calc_range["起点"]
	var end = calc_range["终点"]
	var series = []
	var colors = [ui.GREEN,ui.AQUA,ui.AMBER,Color("c7a6ff")]
	var axes = [calc_axis]
	if calc_axis_b:
		axes.append(calc_axis_b)
	for axis in axes:
		for r in calc_resources:
			var key = axis+str(r)
			if not calc_cache.has(key):
				calc_cache[key] = model.curve(calc_parameters(),r,calc_options,axis,calc_metric,start,end,calc_range["步长"],calc_range["预测秒数"])
			var samples = calc_cache[key]
			for sample in samples:
				var v = transformed(sample[1])
				minimum = minf(minimum,v)
				maximum = maxf(maximum,v)
			var tint = colors[r+2*axes.find(axis)]
			var title = ui.RES_NAMES[r]+" · "+model.axis_names[axis]
			if not samples:
				title += "（起始收益为零）"
			var index = series.size()
			ui.label(title,area.position.x+index%2*area.size.x/2,area.position.y+floori(index/2.0)*26,14,tint,area.size.x/2-4)
			series.append([samples,tint])
	if maximum<=minimum:
		maximum = minimum+1
	ui.fill(graph,ui.INK,ui.EDGE)
	for i in 5:
		var fraction = i/4.0
		var x = graph.position.x+graph.size.x*fraction
		var y = graph.end.y-graph.size.y*fraction
		var v = lerpf(minimum,maximum,fraction)
		if calc_log:
			v = signf(v)*(pow(10,absf(v))-1)
		ui.draw_line(Vector2(graph.position.x,y),Vector2(graph.end.x,y),ui.EDGE)
		ui.label(ui.number(v),area.position.x,y-9,12,ui.DIM,79,2)
		ui.label(ui.number(lerpf(start,end,fraction)),x-40,graph.end.y+7,12,ui.DIM,80,1)
	var readout = []
	var under = graph.has_point(ui.hover)
	var fraction = clampf((ui.hover.x-graph.position.x)/graph.size.x,0,1)
	if under:
		ui.draw_line(Vector2(ui.hover.x,graph.position.y),Vector2(ui.hover.x,graph.end.y),ui.DIM)
	for line in series:
		var points = PackedVector2Array()
		var nearest = INF
		var index = 0
		for sample in line[0]:
			var t = (sample[0]-start)/(end-start)
			var height = (transformed(sample[1])-minimum)/(maximum-minimum)
			if absf(fraction-t)<nearest:
				index = points.size()
				nearest = absf(fraction-t)
			points.append(Vector2(graph.position.x+t*graph.size.x,graph.end.y-height*graph.size.y))
		if points.size()>1:
			ui.draw_polyline(points,line[1],2,true)
			if under:
				ui.draw_circle(points[index],4,line[1])
				readout.append(calc_fmt(line[0][index][0])+" → "+calc_fmt(line[0][index][1]))
	if under:
		for i in readout.size():
			ui.label(readout[i],area.position.x+i%2*area.size.x/2,graph.end.y+30+floori(i/2.0)*21,13,series[i][1],area.size.x/2-4)
	else:
		var caption = "悬停查看采样值 · 最多 501 个采样点"
		if calc_metric==6 and calc_axis not in Model.AXES:
			caption = "累计收益按 "+str(calc_range["预测秒数"])+" 秒估算"
		ui.label(caption,area.position.x,graph.end.y+38,13,ui.DIM,area.size.x)
