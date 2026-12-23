extends "res://desktop/application.gd"

var resource_centers = {}

func setup():
	id = "core.resources"
	title = "资源"
	minimum = Vector2(192,180)
	rect = Rect2(128,64,minf(480,ui.size.x*0.345),240)
	opened = true
	effect_layer = true

func update_targets(destinations):
	var window = ui.frame(title)
	resource_layout(window.size.x,window.size.y-ui.HEADER)
	for i in destinations.size():
		if not ui.order.has(title) or ui.windows[title].mini:
			destinations[i] = ui.icons[title]+ui.ICON_CENTER
		else:
			destinations[i] = window.position+Vector2(0,ui.HEADER)+resource_centers.get(i,window.size/2)

func resource_layout(w,h):
	var ids = game.stats.seen
	var vertical = w < 3.2*h or w < ids.size()*152 or ids.size()<2
	var step = (h-8 if vertical else w-12)/maxi(1,ids.size())
	for i in ids.size():
		var r = ids[i]
		resource_centers[r] = Vector2(27,4+step*(i+0.5)) if vertical else Vector2(22+i*step,h/2)
	return vertical

func draw(w,h):
	var vertical = resource_layout(w,h)
	var ids = game.stats.seen
	var width = w if vertical else (w-12)/maxi(1,ids.size())
	for r in ids:
		var p = resource_centers[r]
		var c = ui.RES_COLORS[r]
		var pulse = ui.icon_flash[r] if r<ui.icon_flash.size() else 0.0
		if pulse > 0:
			ui.draw_circle(p,12+pulse*3,Color(c,0.18*pulse),true,-1,true)
		ui.resource_shape(r,p,7+2*pulse,-0.65,c.lerp(Color.WHITE,pulse))
		var count = ui.number(ui.displayed[r]) if r<2 else ui.number(game.balance(game.content.columns[r]))
		var x = p.x+17
		if vertical and w>=300:
			ui.label(ui.RES_NAMES[r],x,p.y-11,15,c)
			ui.label(count,x+46,p.y-17,24,ui.TEXT,w-202,0,ui.mono)
			ui.label(ui.rate_text(r),w-116,p.y-11,16,c,96,2,ui.mono)
		else:
			ui.label(count,x,p.y-20,16,ui.TEXT,width-44,0,ui.mono)
			ui.label(ui.rate_text(r),x,p.y+1,13,c,width-44,0,ui.mono)
		ui.hint(Rect2(p.x-15,p.y-20,width-20,40),ui.RES_NAMES[r]+"    "+ui.rate_hint(r))
