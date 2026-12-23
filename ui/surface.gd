extends Control

const GREEN = Color("8aff93")
const INK = Color("06110e")
const DIM = Color("81a795")
const TEXT = Color("def6e4")
const AQUA = Color("50dafa")
const RED = Color("ff6371")
var RES_COLORS = []
var RES_NAMES = []
const ANALYZER = "资源分析器"
const CALCULATOR = "资源计算器"
const AMBER = Color("ffc989")
const EDGE = Color("285240")
const PANEL = Color("0a1915")
const FONT_NAMES = ["Microsoft YaHei UI","Microsoft YaHei","SimHei","Noto Sans CJK SC"]
var face = SystemFont.new()
var mono = SystemFont.new()
var actions = []
var hover = Vector2(-100,-100)

func _init():
	face.font_names = PackedStringArray(FONT_NAMES)
	mono.font_names = PackedStringArray(["Consolas","Cascadia Mono"])
	mono.fallbacks = [face]

func fill(rect, color, border = null):
	draw_rect(rect,color)
	if border != null:
		draw_rect(rect,border,false,1)

func label(s, x, y, font_size = 15, color = TEXT, width = -1, align = 0, font = face):
	draw_string(font,Vector2(x,y+font.get_ascent(font_size)),str(s),align,width,font_size,color)

func number(n):
	if abs(n) > 10000:
		var exponent = floori(log(abs(n))/log(10))
		return str(snappedf(n / pow(10,exponent),0.01))+"e"+str(exponent)
	var rounded = snappedf(n,0.01)
	return str(roundi(rounded)) if absf(rounded-roundf(rounded))<0.0001 else str(rounded)

func button(rect, title, callback, active = false, enabled = true, hint = ""):
	var over = rect.has_point(hover) and enabled
	var bg = GREEN if active else (Color("204836") if over else Color("10291f"))
	fill(rect,bg, GREEN if over or active else EDGE)
	var fg = INK if active else (GREEN if enabled else Color("577064"))
	label(title,rect.position.x,rect.get_center().y-10,14,fg,rect.size.x,1)
	if enabled:
		actions.append([rect,callback,hint])

func resource_shape(index, pos, radius, angle = 0.0, tint = null):
	var c = RES_COLORS[index] if tint == null else tint
	match index:
		0:
			draw_circle(pos,radius,c,true,-1,true)
		1:
			var arm = Vector2.from_angle(angle)*radius*1.25
			var cap = radius*0.32
			draw_line(pos-arm,pos+arm,c,2*cap,true)
			draw_circle(pos-arm,cap,c,true,-1,true)
			draw_circle(pos+arm,cap,c,true,-1,true)
		2:
			for k in range(-2,3):
				var shift = radius*0.25*(1 if k%2 else -1)
				fill(Rect2(pos+Vector2(-radius+shift,k*radius*0.4-radius*0.16),Vector2(radius*1.8,radius*0.32)),c)

		_:
			draw_circle(pos,radius,c,true,-1,true)

func hint(rect, content):
	actions.append([rect,Callable(),content])

func glyph(id,p,c):
	var lines = []
	match id:
		CALCULATOR:
			label("ƒ(x)",p.x-17,p.y-13,19,c,34,1)
		ANALYZER:
			lines=[[-13,11,-13,-11],[-13,11,13,11],[-10,4,-4,-3,2,1,11,-10]]
			draw_circle(p+Vector2(11,-10),2.4,c)
		"科技树":
			lines = [[-12,9,0,-10,12,9,-12,9]]
			for v in [Vector2(-12,9),Vector2(12,9),Vector2(0,-10)]:
				draw_circle(p+v,3.5,c)
		"知识库":
			for x in [-1,1]:
				for y in [-1,1]:
					draw_rect(Rect2(p+Vector2(7*x-5,7*y-5),Vector2(10,10)),c,x==y)
		"资源":
			lines=[[-12,9,-12,3],[-4,9,-4,-7],[4,9,4,-1],[12,9,12,-12]]
		"调试":
			lines=[[-12,-9,-3,0,-12,9],[1,9,12,9]]
		"系统":
			for i in [-1,0,1]:
				draw_line(p+Vector2(-12,8*i),p+Vector2(12,8*i),c,1.5)
				draw_circle(p+Vector2(6 if i else -5,8*i),3.3,c)
		_:
			draw_arc(p,12,0,TAU,40,c,1.2,true)
			draw_circle(p,4,c)
	for chain in lines:
		for i in range(2,chain.size(),2):
			draw_line(p+Vector2(chain[i-2],chain[i-1]),p+Vector2(chain[i],chain[i+1]),c,2,true)

func action_at(pos):
	for i in range(actions.size()-1,-1,-1):
		if actions[i][0].has_point(pos):
			return actions[i]
	return []

func info(content,x,y,w,lines=3):
	draw_multiline_string(face,Vector2(x,y+face.get_ascent(14)),content,0,w,14,lines,DIM)
