extends "res://game.gd"

# A detached Game instance shares the production formula but never advances a board.
const NAMES = ["点","线"]
const FIELDS = {"M":"mastery","B":"extra","I":"amp","C":"iterations","X":"exponent"}
const TERMS = {"M":"熟练度","B":"额外规模","I":"运算增幅","C":"迭代次数","X":"资源指数"}
const MODES = ["不触发","数学期望","指定触发","最低收益","最高收益"]
const METRICS = ["原始产量","实得收益","理论每秒","增长百分比","单位增益","Bug 损失","累计收益","熟练度 M","额外规模 ΔB","运算增幅 I","迭代次数 C","资源指数 X","Bug 数"]
const AXES = ["累计结算","游戏秒数"]
var specs = {}
var groups = {}
var axis_names = {}
var defaults = {}
var equipped_keys = {}

func define(group,key,title,value,step=1.0,minimum=0.0,maximum=1e12,integer=false):
	if not groups.has(group):
		groups[group] = []
	groups[group].append(key)
	specs[key] = {"title":title,"step":step,"min":minimum,"max":maximum,"int":integer}
	defaults[key] = value

func setup():
	define("结算","shape","结构 · 0点 1线",0,1,0,1,true)
	define("结算","points","参与点数 N",1,1,1,1000000,true)
	define("结算","hz","频率 Hz",cfg.base_hz,1,2,2e12)
	define("结算","bugs","Bug 数 D",0,1,0,1e12,true)
	define("结算","dead","死循环",0,1,0,1,true)
	define("结算","skip","忽略损失",0,1,0,1,true)
	define("结算","force","强制思考",0,1,0,1,true)
	define("结算","stage","记忆阶段",0,1,0,5,true)
	define("结算","clicks","基础点击/s",0,0.1)
	define("结算","rate","成图次数/s",0,0.1)
	define("成长","learning","自迭代累计",0,0.0002)
	define("成长","generated","自迭代 Bug",0,1,0,1e12,true)
	define("成长","focus","过拟合 · 0点 1线",0,1,0,1,true)
	for r in 2:
		define("成长","deduced"+str(r),NAMES[r]+" · 反向推导",0,1)
		define("成长","recycled"+str(r),NAMES[r]+" · 废物利用",0,0.01)
	for key in tech:
		define("科技",key,key,0,1,0,100000,true)
	for key in cfg.items:
		define("知识",key,key,0,1,0,100000,true)
		equipped_keys[key] = "装备"+key
		define("装备",equipped_keys[key],key,0,1,0,1,true)
	for r in 2:
		for symbol in FIELDS:
			var key = NAMES[r]+symbol
			var step = 0.01 if symbol in ["X","I"] else 1
			define(NAMES[r]+"属性",key,TERMS[symbol],0,step,-1e12,1e12,symbol=="C")
			define("模式","mode"+key,key,0,1,0,2,true)
	for key in AXES:
		axis_names[key] = key
	for group in ["结算","成长","点属性","线属性","科技","知识"]:
		for key in groups[group]:
			if specs[key].max>1:
				axis_names[key] = group+" · "+specs[key].title

func snapshot(live):
	var p = defaults.duplicate()
	var d = live.data
	p.hz = d.hz
	p.points = live.required()
	p.shape = int(p.points>1)
	p.bugs = d.bugs
	p.dead = int(d.dead)
	p.stage = live.stage()
	p.skip = int(live.skip_loss)
	p.force = int(live.force_thought)
	p.learning = d.learning
	p.generated = d.sources.get("自迭代",0)
	p.focus = maxi(0,d.focus)
	for r in 2:
		p["deduced"+str(r)] = d.deduced[r]
		p["recycled"+str(r)] = d.recycled[r]
	for key in tech:
		p[key] = live.level(key)
	for key in cfg.items:
		p[key] = d.bag.get(key,{}).get("rank",0)
		p[equipped_keys[key]] = int(live.item(key)>0)
	return p

func clean(input):
	if not input is Dictionary or not input.has_all(defaults.keys()):
		return {}
	var p = defaults.duplicate()
	for key in input:
		if not specs.has(key):
			continue
		var value = input[key]
		if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(value):
			return {}
		p[key] = bounded(key,value)
	for key in cfg.items:
		if not p[key]:
			p[equipped_keys[key]] = 0
	return p

func bounded(key,value):
	var spec = specs[key]
	var result = clampf(value,spec.min,spec.max)
	return roundi(result) if spec.int else result

func normal_cap(key):
	if tech.has(key):
		return int(tech[key].max)
	if cfg.items.has(key):
		return int(cfg.items[key].max)
	return specs[key].max

func apply_limits(p):
	for key in tech:
		p[key] = mini(p[key],tech[key].max) if p.bugs>=tech[key].need else 0
	if not p["感知+"]:
		p["新世界"] = 0
	if not p["死循环"] or not p["循环"]:
		p.dead = 0
	p.points = 1 + p["新世界"]
	p.shape = int(p.points>1)
	var remaining = 1000*p["内存"]
	var used = {}
	for key in cfg.items:
		p[key] = mini(p[key],cfg.items[key].max)
		var toggle = equipped_keys[key]
		if not p[toggle]:
			continue
		var cost = cfg.items[key].bytes*((1 << int(p[key]))-1)
		p[toggle] = int(p[key]>0 and cost<=remaining and fit_item(key,used))
		if p[toggle]:
			remaining -= cost

func fit_item(key,used):
	for y in int(cfg.test_grid[1]):
		for x in int(cfg.test_grid[0]):
			var cells = []
			for tile in cfg.items[key].tiles:
				var pos = Vector2i(x+tile[0],y+tile[1])
				if used.has(pos) or pos.x>=cfg.test_grid[0] or pos.y>=cfg.test_grid[1]:
					break
				cells.append(pos)
			if cells.size()==cfg.items[key].tiles.size():
				for cell in cells:
					used[cell] = true
				return true
	return false

func prepare(p):
	data.levels = p
	data.placed.clear()
	for key in cfg.items:
		if p[equipped_keys[key]] and p[key]>0:
			data.placed[key] = Vector2i.ZERO
			data.bag[key] = {"rank":p[key]}
	data.hz = p.hz
	data.bugs = p.bugs
	data.dead = bool(p.dead)
	data.focus = p.focus
	data.learning = p.learning
	data.ticks = pow(5,p.stage)
	for r in 2:
		data.deduced[r] = p["deduced"+str(r)]
		data.recycled[r] = p["recycled"+str(r)]

func adjusted(p,r,source=null):
	var base = attributes(r,p.points,{},source)
	var changes = {}
	for symbol in FIELDS:
		var key = NAMES[r]+symbol
		var mode = p["mode"+key]
		if not mode:
			continue
		var value = p[key]
		if mode==2:
			value += base[FIELDS[symbol]]
		if symbol=="X":
			value = clampf(value,0.000001,16.0)
		elif symbol=="C":
			value = maxi(1,roundi(value))
		else:
			value = maxf(0,value)
		changes[symbol] = value
	return attributes(r,p.points,changes) if changes else base

func production_rate(p):
	var delay = interval()
	var clicks = p.clicks if p.clicks>0 else (1.0/delay if delay>0 and level("循环") else 0.0)
	var rank = item("代码优化")
	var extra = cfg.code_click_factor*rank*rank
	var recursion = clampf(cfg.recursive_chance,0.0,0.9999) if level("无限递归") else 0.0
	var count = p.points
	var effective = 1.0 + extra + minf(1,extra)*recursion/(1-recursion)
	if rank<5:
		# Only clicks remaining in this figure count. Renewal time for one or two
		# points is exact. Larger test figures use a bounded recurrence.
		var n = mini(512,count)
		var delay_by_size = [0.0,1.0]
		var repeated = 0.0
		for i in range(2,n+1):
			repeated = (1-recursion)*delay_by_size[i-2]+recursion*repeated
			delay_by_size.append(1+(1-extra)*delay_by_size[i-1]+extra*repeated)
		effective = n/delay_by_size[n]
	var rate = p.rate if p.rate>0 else clicks*effective/count
	return {"clicks":clicks,"extra":clicks*(effective-1),"rate":rate}

func probability(chance,mode,trigger):
	if chance<=0:
		return 0.0
	if mode==0:
		return 0.0
	if mode==2:
		return float(trigger)
	if mode==3:
		return float(chance>=1)
	if mode==4:
		return 1.0
	return minf(1,chance)

func evaluate(p,r,options,source=null):
	prepare(p)
	var a = adjusted(p,r,source)
	var thought = 0.0
	if level("思考") and r==p.shape:
		var chance = 1.0 if p.force else 0.05*(level("思考")+level("反思"))
		thought = probability(chance,options.mode,options.thought)
	var eligible = 1.0
	if r==1 and not p.shape:
		eligible = probability(0.05*item("幻觉"),options.mode,options.illusion) if required()>=2 else 0.0
	var deduction = 0 if p.skip else p.bugs
	var loss = minf(deduction,a.gross)
	var net = a.gross-loss
	var times = 1 + (floor(p.bugs/100.0) if item("缺陷美") else 0)
	var bonus = times*maxi(1,level("总结")*2)
	var unit = pow(10,mini(100,item("近似值")-1)) if item("近似值") else 0.0
	# Round each outcome before weighting it. Rounding the mean biases the result.
	var low = ceil(net/unit)*unit if unit else net
	var high = ceil((net+bonus)/unit)*unit if unit else net+bonus
	var gain = lerpf(low,high,thought)*eligible
	var speed_info = production_rate(p)
	var result = {"a":a,"M":a.mastery,"B":a.extra,"I":a.amp,"X":a.exponent,
		"C":a.iterations,"N":p.points,"D":deduction,"F":p.hz,"eligible":eligible,
		"gross":a.gross*eligible,"loss":loss*eligible,"net":net*eligible,"bonus":bonus*thought*eligible,
		"rounding":gain-(net+bonus*thought)*eligible,"gain":gain,"thought":thought,
		"clicks":speed_info.clicks,"extra":speed_info.extra,"rate":speed_info.rate,
		"per_second":gain*speed_info.rate,"step":learning_step(mini(300,item("自迭代"))),
		"gap":learning_gap(),"active":active_learning(),"bugs":p.bugs}
	return result

func project(p,count,step):
	var future = p.duplicate()
	future.learning += step*floor(maxf(0,count))
	var generated = floor(future.learning+1e-9)-floor(p.learning+1e-9)
	future.bugs += generated
	future.generated += generated
	return future

func compare(p,r,options,current):
	var rows = []
	for key in groups["科技"]+groups["知识"]:
		var trial = p.duplicate()
		var is_item = cfg.items.has(key)
		var rank = int(p[key])
		if is_item and not p[equipped_keys[key]]:
			rank = 0
		trial[key] = 0
		if key=="死循环":
			trial.dead = 0
		var removed = evaluate(trial,r,options) if rank else current
		trial.dead = p.dead
		if is_item:
			trial[equipped_keys[key]] = 1
		trial[key] = mini(rank+1,normal_cap(key)) if rank<normal_cap(key) else rank
		var next = evaluate(trial,r,options)
		trial[key] = normal_cap(key)
		var full = evaluate(trial,r,options)
		rows.append({"key":key,"rank":rank,"removed":removed.gain,
			"contribution":current.gain-removed.gain,"next":next.gain-current.gain,
			"full":full.gain-current.gain,"speed":next.per_second-current.per_second})
	rows.sort_custom(func(a,b): return a.next>b.next)
	return rows

func sample(p,r,options,axis,x,initial):
	var trial = p.duplicate()
	if axis in AXES:
		var count = x if axis==AXES[0] else x*initial.rate
		trial = project(p,count,initial.step)
	else:
		trial[axis] = bounded(axis,x)
		if cfg.items.has(axis):
			trial[equipped_keys[axis]] = 1
		if specs.has("mode"+axis) and not trial["mode"+axis]:
			trial["mode"+axis] = 1
	return evaluate(trial,r,options)

func curve(p,r,options,axis,metric,start,end,step,horizon):
	var initial = evaluate(p,r,options)
	var baseline = sample(p,r,options,axis,start,initial).gain if metric==3 else 0.0
	if metric==3 and not baseline:
		return []
	var points = []
	var previous = {}
	var last_x = start
	var total = 0.0
	var intervals = clampi(ceili((end-start)/step),1,500)
	var stride = maxf(step,(end-start)/500.0)
	if axis in AXES and start>0:
		# Midpoint integration also covers the history before the visible range.
		var factor = 1.0 if axis==AXES[0] else initial.rate
		for i in 64:
			total += sample(p,r,options,axis,start*(i+0.5)/64.0,initial).gain*start*factor/64.0
	for i in intervals+1:
		var x = minf(end,start+i*stride) if i<intervals else end
		var result = sample(p,r,options,axis,x,initial)
		if previous and x>last_x:
			var count = (x-last_x)*(initial.rate if axis==AXES[1] else 1.0)
			total += count*(previous.gain+result.gain)/2
		var value = result.gain
		match metric:
			0: value = result.gross
			2: value = result.per_second
			3: value = 100*(result.gain-baseline)/baseline
			4: value = (result.gain-previous.gain)/(x-last_x) if previous and x>last_x else 0.0
			5: value = result.loss
			6: value = total if axis in AXES else result.per_second*horizon
			7,8,9,10,11: value = result[["M","B","I","C","X"][metric-7]]
			12: value = result.bugs
		if is_finite(value):
			points.append([x,value])
		last_x = x
		previous = result
	return points
