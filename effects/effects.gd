extends "res://ui/surface.gd"

const Game = preload("res://core/game.gd")
var game = Game.new()
var sound = preload("res://audio/sound.gd").new()
var prefs = {"缩放":100,"飞行动画":true,"吸附":true,"飘字":true,"自动粒子":true,"音效":true,"扫描线":true,"背景":0}
var displayed = [0.0,0.0]
var board_areas = {}
var icon_flash = [0.0,0.0,0.0]
var switch_flash = [0.0,0.0]
var stage_flash = 0.0
var stage_seen = 0
var auto_paths = {}
var bug_flash = 0.0
var registry = preload("res://desktop/window_registry.gd").new()
const HEADER = 36
const ICON_CENTER = Vector2(43,31)
var windows = {}
var icons = {}
var order = []
var shapes = []
var particles = []
var pending = [0.0,0.0]
var destinations = [Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
var auto_delay = 0.0
var auto_queue = {}
var fault_burst = 0
var fault_timer = 0.0
var rng = RandomNumberGenerator.new()
var frame_step = 1.0/60.0

func frame(id):
	return Rect2(Vector2.ZERO,size) if windows[id].max else windows[id].r

func update_targets():
	var resources = registry.find("core.resources")
	if resources:
		resources.update_targets(destinations)

func finish_flights():
	particles.clear()
	shapes.clear()
	auto_queue.clear()
	pending = [0.0,0.0]
	displayed = [game.balance("core.point"),game.balance("core.line")]

func on_bug(count):
	fault_burst += count
	bug_flash = 0.38
	icon_flash[2] = 1.0
	if fault_timer<=0:
		fault_timer = 0.09

func play_effect(kind):
	if not game.offline:
		sound.play(kind)

func release_shape(index):
	for shape in shapes:
		if shape.index == index:
			shape.age = maxf(shape.age,game.cfg.board.hold)

func produce(index,path,gains,auto,critical,losses):
	var board = registry.find("core.board."+str(index))
	if not board or not registry.find("core.resources"):
		finish_flights()
		return
	var id = board.title
	var pos = icons[id]+ICON_CENTER
	var arm = Vector2.ZERO
	var rad = game.cfg.point_radius
	if not windows[id].mini and board_areas.has(index):
		var area = board_areas[index]
		var a = board.point_pos(area,path.front())
		var b = board.point_pos(area,path.back())
		pos = frame(id).position+Vector2(0,HEADER)+(a+b)/2
		arm = (b-a)/2
		rad = board.radius(area)
	elif not game.data.boards[1].count and game.data.boards[0].count==1:
		pos = size/2
	if auto:
		var interval = game.interval()/maxf(0.01,game.speed)
		if interval>3*frame_step or not auto_paths.has(index):
			auto_paths[index] = {"path":path,"time":clampf(interval*0.6,frame_step*2,0.16)}
	else:
		sound.play("连线" if path.size()==2 else "落点")
		release_shape(index)
	if not prefs["飞行动画"] or (auto and not prefs["自动粒子"]):
		for r in 2:
			displayed[r] = game.balance(game.content.columns[r])-pending[r]
		return
	for r in 2:
		pending[r]+=gains[r]
	if auto and auto_queue.has(index):
		var batch = auto_queue[index]
		for r in 2:
			batch.gains[r] += gains[r]
			batch.losses[r] += losses[r]
		return
	var fx = {"index":index, "id":id, "pos":pos, "arm":arm, "radius":rad,
		"gains":gains.duplicate(), "losses":losses.duplicate(), "age":0.0,
		"auto":auto, "critical":critical,"bias":rng.randf_range(-0.13,0.13)}
	if auto:
		auto_queue[index] = fx
	else:
		shapes.append(fx)

func shape_pose(fx):
	var phase = clampf((fx.age-game.cfg.board.hold)/game.cfg.board.lift,0,1)
	var delta = destinations[0]-fx.pos
	var direction = delta.normalized().rotated(fx.bias)
	var travel = clampf(delta.length()*0.18,32,126)*(1+fx.bias)
	var center = fx.pos+direction*travel*phase+Vector2.UP*sin(phase*PI*0.7)*34
	var arm = fx.arm.rotated(phase*(direction.x*0.35+fx.bias))
	arm.y *= 1-phase*0.55
	arm *= 1-phase*0.26
	return [center,arm,fx.radius*(1-phase*0.26),phase]

func silhouette(center,arm,rad,c):
	if arm.length_squared()>0.01:
		draw_line(center-arm,center+arm,c,rad*1.6,true)
		draw_circle(center-arm,rad,c,true,-1,true)
	draw_circle(center+arm,rad,c,true,-1,true)

func draw_shape(fx):
	var pose = shape_pose(fx)
	var center = pose[0]
	var arm = pose[1]
	var rad = pose[2]
	var t = pose[3]
	if t>0:
		silhouette(fx.pos+Vector2(1,4),fx.arm,fx.radius+1,Color(0,0,0,0.45*(1-t)))
		silhouette(center+Vector2(0,3*t),arm,rad,Color("3b9157"))
	silhouette(center,arm,rad,GREEN)
	if prefs["飘字"]:
		for i in 2:
			if fx.gains[i]>0:
				label("+"+number(fx.gains[i])+" "+RES_NAMES[i],fx.pos.x+16,fx.pos.y-65-fx.age*60+i*25,20 if fx.critical else 15,AMBER if fx.critical else RES_COLORS[i])

func scatter(fx):
	var pose = [fx.pos,fx.arm,fx.radius] if fx.auto else shape_pose(fx)
	for r in 2:
		var amount = fx.gains[r]+fx.losses[r]
		if amount<=0:
			continue
		var cfg = game.cfg.particles
		var count = floori(minf(20,amount))
		var fraction = fmod(amount,1.0)
		var magnitude = log(maxf(1.0,amount/20.0))/log(10.0)
		if amount>20:
			count = mini(cfg.max_count,roundi(20+15*magnitude))
		var pressure = clampf((particles.size()-80)/420.0,0,1)
		if not fx.auto:
			pressure *= 0.25
		count = maxi(1,roundi(count*(1-0.80*pressure))) if count>0 else 0
		var n = count+int(fraction>0)
		if fx.auto:
			n = mini(n,maxi(1,int(cfg.auto_limit)-particles.size()))
		var broken = roundi(n*fx.losses[r]/amount)
		if fx.losses[r]>0 and fx.gains[r]>0:
			n = maxi(2,n)
			broken = clampi(broken,1,n-1)
		var healthy = n-broken
		var remaining = fx.gains[r]
		var diameter = clampf(12-log(maxf(1,amount/5.0))/log(2.0),10,12) if amount<=20 else maxf(5,10-magnitude-1.2*minf(1,magnitude/0.7))
		var profile = cfg.point if r==0 else cfg.line
		var has_fraction = fmod(fx.gains[r],1.0)>0.000001
		for j in n:
			var damaged = j>=healthy
			var small = (has_fraction and j==healthy-1) or (damaged and j==n-1 and fmod(fx.losses[r],1.0)>0.000001)
			var value = 0.0
			if not damaged:
				var pieces = healthy-j
				value = remaining/pieces
				if has_fraction and pieces>1:
					value = floorf(fx.gains[r])/(healthy-1)
				if pieces==1:
					value = remaining
				remaining -= value
			var point = pose[0]
			if r==0 and j>=(2 if pose[1].length()>0 else 1):
				point += pose[1]*rng.randf_range(-1,1)+Vector2.from_angle(rng.randf()*TAU)*pose[2]*0.65
			var factor = 1.0
			if n>10:
				var roll = rng.randf()
				factor = 0.75 if roll<0.2 else (1.25 if roll>0.8 else 1.0)
			var mass = factor*profile.mass
			var dir = Vector2.from_angle(rng.randf()*TAU)
			var velocity = (dir*rng.randf_range(108,320)+point.direction_to(destinations[r])*95)/mass
			particles.append({"id":fx.id, "r":r, "value":value, "pos":point, "vel":velocity,
				"rad":diameter*0.5*factor*(1-pressure*0.2)*(0.5 if small else 1.0),
				"age":0.0, "speed":profile.speed*rng.randf_range(0.88,1.12),
				"inertia":profile.inertia*mass, "angle":dir.angle(), "damage":damaged,
				"break_at":rng.randf_range(0.2,0.6), "start_distance":0.0, "shatter":0.0})

func move_particle(p,dt):
	p.age += dt
	if p.shatter>0:
		p.shatter += dt
		return p.shatter<0.18
	var dest = destinations[p.r]
	if p.age < 0.115:
		p.vel *= exp(-7*dt)
		p.angle += dt*8
	else:
		var distance = p.pos.distance_to(dest)
		if p.start_distance==0:
			p.start_distance = maxf(1,distance)
		if p.damage and distance <= maxf(10,p.start_distance*(1-p.break_at)):
			p.shatter = 0.001
			return true
		var direction = p.pos.direction_to(dest)
		var speed = minf(p.speed,220+(p.age-0.115)*1650)
		var turn = 1-exp(-dt/maxf(0.01,p.inertia*minf(1,distance/220)))
		p.vel = p.vel.lerp(direction*speed,turn)
		p.angle = lerp_angle(p.angle,p.vel.angle(),minf(1,dt*12))
		if distance < maxf(6,p.vel.length()*dt+1) or p.age>6:
			if p.damage:
				p.shatter = 0.001
				return true
			pending[p.r] = maxf(0,pending[p.r]-p.value)
			if pending[p.r]<0.0000001:
				pending[p.r]=0.0
			displayed[p.r] = game.balance(game.content.columns[p.r])-pending[p.r]
			icon_flash[p.r] = 1.0
			return false
	p.pos += p.vel*dt
	return true

func update_effects(dt):
	update_targets()
	for r in 3:
		icon_flash[r] = maxf(0,icon_flash[r]-dt*5)
	for i in 2:
		switch_flash[i] = maxf(0,switch_flash[i]-dt)
		if auto_paths.has(i):
			auto_paths[i].time-=dt
			if auto_paths[i].time<=0 or i!=game.data.running:
				auto_paths.erase(i)
	bug_flash = maxf(0,bug_flash-dt)
	if fault_timer>0:
		fault_timer-=dt
		if fault_timer<=0:
			sound.fault(fault_burst)
			fault_burst = 0
	auto_delay -= dt
	if auto_delay<=0 and not auto_queue.is_empty() and particles.size()<game.cfg.particles.auto_limit:
		for batch in auto_queue.values():
			scatter(batch)
		auto_queue.clear()
		auto_delay = clampf(maxf(dt*2.0,particles.size()/4500.0),0.025,0.14)
	for i in range(shapes.size()-1,-1,-1):
		var fx = shapes[i]
		fx.age+=dt
		if fx.age >= game.cfg.board.hold+game.cfg.board.lift:
			scatter(fx)
			shapes.remove_at(i)
	var keep = 0
	for p in particles:
		if move_particle(p,minf(dt,0.05)):
			particles[keep]=p
			keep+=1
	particles.resize(keep)

func draw_effects(id):
	for shape in shapes:
		if shape.id==id:
			draw_shape(shape)
	for p in particles:
		if p.id!=id:
			continue
		if p.shatter>0:
			var phase = p.shatter/0.18
			for k in 7:
				var bit = p.pos+Vector2.from_angle(p.angle+k*2.4)*phase*(12+k*3)
				var c = [RED,AQUA,GREEN][k%3]
				fill(Rect2(bit,Vector2(4,2)),Color(c,(1-phase)*(0.7+0.3*cos(phase*28+k))))
			continue
		var rad = p.rad
		if p.age>0.115:
			rad *= clampf(p.pos.distance_to(destinations[p.r])/46,0.28,1)
		if p.vel.length_squared()>420000:
			draw_line(p.pos-p.vel*0.019,p.pos,Color(RES_COLORS[p.r],0.27),maxf(1,rad*0.6),true)
		resource_shape(p.r,p.pos,rad,p.angle)
	if registry.apps[id].id=="core.resources" and bug_flash>0:
		var pos = destinations[2]
		for j in 9:
			var flicker = sin(j*57+bug_flash*120)
			var c = [RED,AQUA,GREEN][j%3]
			fill(Rect2(pos+Vector2(flicker*16-10,(j-4)*3),Vector2(15+7*flicker,2)),Color(c,bug_flash*2.5))

func rate_text(r):
	var value = game.stats.rate(r)
	return ("+" if value > 0 else "")+number(value)+"/s"

func rate_hint(r):
	var stats = game.stats
	var made = stats.rate(r,stats.earned_column)
	var lost = stats.rate(r,stats.lost_column)
	return "原产 "+number(made+lost)+"   损失 "+number(lost)+"   实得 "+number(made)+"   消耗 "+number(stats.rate(r,stats.spent_column))+"   净增 "+rate_text(r)
