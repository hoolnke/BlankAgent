extends Control

const GREEN = Color("8aff93")
const INK = Color("06110e")
const DIM = Color("81a795")
const TEXT = Color("def6e4")
const AQUA = Color("66e3d4")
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
	return str(snappedf(n,0.01))

func button(rect, title, callback, active = false, enabled = true, hint = ""):
	var over = rect.has_point(hover) and enabled
	var bg = GREEN if active else (Color("204836") if over else Color("10291f"))
	fill(rect,bg, GREEN if over or active else EDGE)
	var fg = INK if active else (GREEN if enabled else Color("577064"))
	label(title,rect.position.x,rect.get_center().y-10,14,fg,rect.size.x,1)
	if enabled:
		actions.append([rect,callback,hint])

func glow(p,r,c):
	for i in range(6,0,-1):
		draw_circle(p,r*(1+i*0.46),Color(c,0.023*i),true,-1,true)
	draw_circle(p,r,c,true,-1,true)

func glyph(id,p,c):
	var lines = []
	match id:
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
