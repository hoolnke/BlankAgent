extends "res://desktop/application.gd"

const Model = preload("res://apps/calculator/calculator_model.gd")
const CALC_PAGES = ["实时计算","模拟计算","收益分析","变化曲线"]
const CALC_GROUPS = ["结算","科技","知识","成长","点属性","线属性"]
const CALC_REFRESH = [0.1,0.25,0.5,1.0,2.0]
const BUILT_INS = ["初始状态","科技满级","知识满级","高频率","大量 Bug"]
const SYMBOLS = {"M":"熟练度 · 总和开平方","B":"额外生产规模 · 各来源加算","I":"运算增幅 · 各来源相乘",
	"C":"迭代次数 · 取平方","X":"资源指数 · 由频率决定","F":"频率 Hz","N":"参与图形的点数","D":"Bug 扣减 · 每个扣 1"}
var model = Model.new()
var calc_page = 0
var calc_live = {}
var calc_sim = {}
var calc_frozen = false
var calc_unlimited = true
var calc_options = {"mode":1,"thought":true,"illusion":true}
var calc_digits = 4
var calc_refresh = 1
var calc_group = 0
var calc_resources = [0]
var calc_results = {}
var calc_sources = {}
var calc_changes = {}
var calc_time = 0
var calc_rates = [0.0,0.0]
var calc_rate_clock = 0
var calc_rate_speed = 1.0
var calc_dirty = true
var calc_presets = {}
var calc_cache = {}
var calc_open = {"formula":true,"steps":true,"speed":true,"learning":true,"M":true}
var calc_scroll = 0
var calc_limit = 0
var calc_side = 0
var side_limit = 0
var calc_width = 0.0
var calc_hits = []
var calc_focus = ""
var calc_dialog = {}
var calc_editor
var calc_files
var calc_axis = "游戏秒数"
var calc_axis_b = ""
var calc_metric = 1
var calc_range = {"起点":0.0,"终点":100.0,"步长":1.0,"预测秒数":60.0}
var calc_log = false
var jump_to = ""
var jump_after = 0

func setup():
	id = "core.calculator"
	title = "资源计算器"
	minimum = Vector2(760,600)
	var extent = Vector2(1400,900)
	rect = Rect2((ui.size-extent).max(Vector2.ZERO)/2,extent)
	pinnable = true

func validate(saved,candidate):
	return valid_calculator(saved.get("calculator",{}))

func save(state):
	state["calculator"] = calc_save()

func restore(saved,cfg):
	calc_restore(saved.get("calculator",{}))

func close():
	calc_page_change(0)
	cancel_modal()
	if is_instance_valid(calc_files):
		calc_files.hide()

func dispose():
	calc_dialog.clear()
	if is_instance_valid(calc_editor):
		calc_editor.queue_free()
	if is_instance_valid(calc_files):
		if calc_files.file_selected.is_connected(calc_file_selected):
			calc_files.file_selected.disconnect(calc_file_selected)
		calc_files.queue_free()
	calc_editor = null
	calc_files = null

func calc_save():
	return {"digits":calc_digits,"refresh":calc_refresh,"pinned":pinned,
		"simulation":calc_sim,"presets":calc_presets,"unlimited":calc_unlimited,
		"resources":calc_resources,"options":calc_options,"range":calc_range,
		"axis":calc_axis,"secondary":calc_axis_b,"metric":calc_metric,"log":calc_log}

func valid_calculator(saved):
	if not model.specs:
		model.setup()
	if saved.get("refresh",1) not in range(CALC_REFRESH.size()) or saved.get("digits",4) not in range(13):
		return false
	if saved.get("metric",1) not in range(Model.METRICS.size()) or not model.axis_names.has(saved.get("axis","游戏秒数")):
		return false
	if saved.get("secondary","") != "" and not model.axis_names.has(saved.secondary):
		return false
	var resources = saved.get("resources",[0])
	if not resources is Array or resources.is_empty():
		return false
	for resource in resources:
		if resource not in [0,1]:
			return false
	for key in ["presets","simulation","options","range"]:
		if not saved.get(key,{}) is Dictionary:
			return false
	if saved.get("simulation",{}) and model.clean(saved.simulation).is_empty():
		return false
	for title in saved.get("presets",{}):
		if not title is String or model.clean(saved.presets[title]).is_empty():
			return false
	if saved.has("options"):
		if saved.options.get("mode") not in range(Model.MODES.size()):
			return false
		if not saved.options.get("thought") is bool or not saved.options.get("illusion") is bool:
			return false
	if saved.has("range"):
		for key in ["起点","终点","步长","预测秒数"]:
			var value = saved.range.get(key)
			if not (value is float or value is int) or not is_finite(value):
				return false
		if saved.range["步长"] <= 0 or saved.range["起点"]>=saved.range["终点"]:
			return false
	return true

func calc_restore(saved):
	jump_to = ""
	calc_cache.clear()
	if not model.specs:
		model.setup()
	calc_page = 0
	calc_frozen = false
	calc_live = {}
	calc_sim = model.clean(saved.get("simulation",{}))
	calc_presets = saved.get("presets",{})
	calc_digits = saved.get("digits",4)
	calc_refresh = saved.get("refresh",1)
	pinned = saved.get("pinned",false)
	calc_unlimited = saved.get("unlimited",true)
	calc_resources = saved.get("resources",[0])
	calc_options = saved.get("options",{"mode":1,"thought":true,"illusion":true})
	calc_range = saved.get("range",{"起点":0.0,"终点":100.0,"步长":1.0,"预测秒数":60.0})
	calc_axis = saved.get("axis","游戏秒数")
	calc_axis_b = saved.get("secondary","")
	calc_metric = saved.get("metric",1)
	calc_log = saved.get("log",false)
	calc_scroll = 0
	calc_side = 0
	calc_group = 0
	calc_results.clear()
	calc_changes.clear()
	calc_hits.clear()
	calc_time = 0
	calc_dirty = true
	cancel_modal()

func calc_page_change(page):
	jump_to = ""
	if page==1 and not ui.simulation_paused:
		if not calc_sim:
			calc_sim = model.snapshot(game)
		capture_rates()
		ui.pause_simulation()
	elif page==0 and ui.simulation_paused:
		ui.resume_simulation()
	calc_page = page
	calc_scroll = 0
	calc_side = 0
	calc_time = 0
	calc_dirty = true
	calc_changes.clear()
	calc_results.clear()
	calc_hits.clear()

func open_calculator(r):
	calc_resources = [r]
	calc_frozen = false
	calc_page_change(0)
	ui.open_window(title)

func calc_parameters():
	return calc_sim if ui.simulation_paused else calc_live

func capture_rates():
	calc_rates = [game.stats.rate(0),game.stats.rate(1)]
	calc_rate_clock = game.stats.clock
	calc_rate_speed = game.speed

func calc_update():
	var now = Time.get_ticks_msec()
	if not ui.simulation_paused and (not calc_live or (not calc_frozen and now>=calc_time)):
		var p = model.snapshot(game)
		capture_rates()
		calc_time = now + int(CALC_REFRESH[calc_refresh]*1000)
		if p!=calc_live:
			calc_live = p
			calc_dirty = true
	if not calc_dirty:
		return
	calc_cache.clear()
	calc_dirty = false
	for r in 2:
		calc_sources[r] = {}
		var result = model.evaluate(calc_parameters(),r,calc_options,calc_sources[r])
		if calc_results.has(r):
			for key in result:
				if key=="a":
					continue
				var diff = result[key]-calc_results[r][key]
				if absf(diff)>1e-12:
					calc_changes[str(r)+key] = [diff,now+750]
		calc_results[r] = result

func calc_fmt(value):
	if not is_finite(value):
		return "超出范围"
	if absf(value)>=1e10:
		var power = floori(log(absf(value))/log(10.0))
		return "%.*f" % [mini(5,calc_digits),value/pow(10,power)]+"e"+str(power)
	return "%.*f" % [calc_digits,value]

func calc_exact(value):
	return JSON.stringify(value,"",false,true)

func calc_edit(key,value):
	var p = calc_sim
	p[key] = model.bounded(key,value)
	if model.cfg.items.has(key):
		p[model.equipped_keys[key]] = int(p[key]>0)
	if key in model.groups["装备"]:
		var item_name = key.trim_prefix("装备")
		if p[key]:
			p[item_name] = maxi(1,p[item_name])
	if model.specs.has("mode"+key) and not p["mode"+key]:
		p["mode"+key] = 1
	if key in ["感知+","新世界"]:
		p.points = 1 + int(p["感知+"]>0 and p["新世界"]>0)
		p.shape = p.points-1
	if key=="shape":
		p.points = 1+p.shape
	if not calc_unlimited:
		model.apply_limits(p)
	calc_dirty = true

func calc_bump(key,direction):
	var amount = 10.0 if Input.is_key_pressed(KEY_SHIFT) else model.specs[key].step
	var value = calc_sim[key]
	if model.specs.has("mode"+key) and not calc_sim["mode"+key]:
		value = calc_results[Model.NAMES.find(key.left(1))][key.right(1)]
	calc_edit(key,value+amount*direction)

func calc_use(p):
	if not p:
		ui.notify_user("参数格式无效")
		return
	calc_sim = p.duplicate()
	if not calc_unlimited:
		model.apply_limits(calc_sim)
	calc_dirty = true
	calc_scroll = 0

func calc_limits():
	calc_unlimited = not calc_unlimited
	if not calc_unlimited:
		model.apply_limits(calc_sim)
	calc_dirty = true

func cap_levels():
	for key in model.tech.keys()+model.cfg.items.keys():
		calc_sim[key] = mini(calc_sim[key],model.normal_cap(key))
	calc_dirty = true

func try_learning():
	var p = calc_parameters().duplicate()
	p["自迭代"] = maxi(1,p["自迭代"])
	p["装备自迭代"] = 1
	calc_page_change(1)
	calc_use(p)
	calc_group = 3
	if not calc_sim["装备自迭代"]:
		ui.notify_user("内存或格子不足，可在解除限制后模拟装备")

func modal_active():
	return not calc_dialog.is_empty()

func cancel_modal():
	calc_dialog = {}
	ui.actions.clear()
	if is_instance_valid(calc_editor):
		calc_editor.hide()
		calc_editor.release_focus()

func ask_text(title,value,callback):
	if not is_instance_valid(calc_editor):
		calc_editor = LineEdit.new()
		ui.add_child(calc_editor)
		calc_editor.max_length = 64
		calc_editor.add_theme_font_override("font",ui.face)
		calc_editor.text_submitted.connect(submit_calc_text)
	calc_dialog = {"title":title,"callback":callback}
	ui.actions.clear()
	calc_editor.text = str(value)
	calc_editor.show()
	calc_editor.grab_focus.call_deferred()
	calc_editor.select_all.call_deferred()

func submit_calc_text(value):
	if not calc_dialog.has("callback"):
		return
	var fn = calc_dialog.callback
	cancel_modal()
	fn.call(value.strip_edges())

func ask_number(title,value,callback):
	ask_text(title,calc_exact(value),func(s):
		if s.is_valid_float() and is_finite(s.to_float()):
			callback.call(s.to_float())
		else:
			ui.notify_user("请输入有限数值")
	)

func ask_choices(title,choices,callback):
	calc_dialog = {"title":title,"list":choices,"callback":callback,"scroll":0}
	ui.actions.clear()

func scroll_modal(step):
	if calc_dialog.has("list"):
		calc_dialog.scroll = clampi(calc_dialog.scroll+step,0,maxi(0,calc_dialog.list.size()-12))

func calc_pick(value):
	var fn = calc_dialog.callback
	cancel_modal()
	fn.call(value)

func draw_modal():
	ui.actions.clear()
	ui.fill(Rect2(Vector2.ZERO,ui.size),Color(0,0,0,0.65))
	var listing = calc_dialog.has("list")
	var height = 104+mini(12,calc_dialog.list.size())*33 if listing else 176
	var p = (ui.size-Vector2(460,height))/2
	ui.fill(Rect2(p,Vector2(460,height)),ui.PANEL,ui.EDGE)
	ui.label(calc_dialog.title,p.x+20,p.y+15,17,ui.GREEN,415)
	if listing:
		for i in mini(12,calc_dialog.list.size()):
			var index = calc_dialog.scroll+i
			ui.button(Rect2(p.x+20,p.y+49+i*33,420,30),calc_dialog.list[index],calc_pick.bind(index))
		if calc_dialog.list.size()>12:
			ui.label("%d–%d / %d   滚轮翻页" % [calc_dialog.scroll+1,calc_dialog.scroll+12,calc_dialog.list.size()],p.x+20,p.y+height-40,14,ui.DIM)
	else:
		calc_editor.position = p+Vector2(20,57)
		calc_editor.size = Vector2(420,39)
		ui.button(Rect2(p.x+214,p.y+height-48,106,32),"确认",func(): submit_calc_text(calc_editor.text),true)
	ui.button(Rect2(p.x+334,p.y+height-48,106,32),"取消",cancel_modal)

func calc_preset(index):
	if index>=BUILT_INS.size():
		calc_use(model.clean(calc_presets.values()[index-BUILT_INS.size()]))
		return
	var p = model.defaults.duplicate()
	match index:
		1:
			for key in model.tech:
				p[key] = model.normal_cap(key)
			p.points = 2
			p.shape = 1
		2:
			p["内存"] = 10
			for key in model.cfg.items:
				p[key] = model.normal_cap(key)
				p[model.equipped_keys[key]] = 1
		3: p.hz = 2000000
		4: p.bugs = 10000
	calc_use(p)

func save_preset(title):
	if not title or title in BUILT_INS:
		ui.notify_user("请使用有效的自定义名称")
		return
	calc_presets[title] = calc_sim.duplicate()
	ui.notify_user("已保存方案 · "+title)

func calc_file(exporting):
	if not is_instance_valid(calc_files):
		calc_files = FileDialog.new()
		ui.add_child(calc_files)
		calc_files.access = FileDialog.ACCESS_FILESYSTEM
		calc_files.filters = PackedStringArray(["*.json ; JSON"])
		calc_files.use_native_dialog = true
		calc_files.file_selected.connect(calc_file_selected)
	calc_files.file_mode = FileDialog.FILE_MODE_SAVE_FILE if exporting else FileDialog.FILE_MODE_OPEN_FILE
	calc_files.title = "导出模拟参数" if exporting else "导入模拟参数"
	calc_files.current_file = "资源计算器.json" if exporting else ""
	calc_files.popup_centered_ratio(0.65)

func calc_file_selected(path):
	if calc_files.file_mode==FileDialog.FILE_MODE_SAVE_FILE:
		if not path.to_lower().ends_with(".json"):
			path += ".json"
		var file = FileAccess.open(path+".tmp",FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify({"version":1,"parameters":calc_sim},"  ",false,true))
			file.flush()
			var ok = file.get_error()==OK
			file.close()
			if ok and DirAccess.rename_absolute(path+".tmp",path)==OK:
				ui.notify_user("已导出模拟参数")
				return
		ui.notify_user("导出失败")
		return
	var file = FileAccess.open(path,FileAccess.READ)
	if file and file.get_length()<=1048576:
		var json = JSON.new()
		if json.parse(file.get_as_text())==OK and json.data is Dictionary and json.data.get("version")==1:
			var p = model.clean(json.data.get("parameters"))
			if p:
				calc_use(p)
				ui.notify_user("已导入模拟参数")
				return
	ui.notify_user("请选择有效的资源计算器 JSON 方案")

func calc_variable(r,symbol):
	var key = {"D":"bugs","N":"points","F":"hz"}.get(symbol,Model.NAMES[r]+symbol)
	if symbol=="D" and calc_sim.skip:
		ui.notify_user("已忽略 Bug 损失，请先关闭该选项")
		return
	var value = calc_results[r][symbol]
	if model.specs.has("mode"+key):
		var mode = calc_sim["mode"+key]
		if mode:
			value = calc_sim[key]
	ask_number(Model.NAMES[r]+" · "+SYMBOLS[symbol],value,func(v): calc_edit(key,v))

func input(event,pos):
	if pos.y<0:
		return false
	var wheel = event.button_index in [4,5]
	for i in range(calc_hits.size()-1,-1,-1):
		var hit = calc_hits[i]
		if not hit.rect.has_point(pos):
			continue
		if event.button_index==2 and hit.has("copy"):
			DisplayServer.clipboard_set(hit.copy)
			ui.notify_user("已复制")
			return true
		if wheel and hit.has("key"):
			calc_bump(hit.key,1 if event.button_index==4 else -1)
			return true
		if event.button_index==1 and hit.has("symbol"):
			if event.double_click and ui.simulation_paused:
				jump_to = ""
				calc_variable(hit.r,hit.symbol)
			else:
				jump_to = hit.symbol
				jump_after = Time.get_ticks_msec()+(450 if ui.simulation_paused else 0)
			return true
	if wheel:
		var delta = -1 if event.button_index==4 else 1
		if pos.x<calc_width:
			calc_side = clampi(calc_side+delta,0,side_limit)
		else:
			calc_scroll = clampi(calc_scroll+delta*2,0,calc_limit)
		return true
	return false
