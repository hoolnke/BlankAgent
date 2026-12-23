extends "res://desktop/application.gd"

const SIZES = [75,90,100,110,125,150]

func setup():
	id = "core.settings"
	title = "系统"
	minimum = Vector2(516,538)
	rect = Rect2(340,128,720,540)

func draw(w,h):
	var y = 18
	var prefs = ui.prefs
	for key in ["吸附","飘字","飞行动画","自动粒子","音效","扫描线"]:
		ui.label(key,18,y+4,16)
		var enabled = key!="自动粒子" or prefs["飞行动画"]
		ui.button(Rect2(w-108,y,88,30),"开启" if prefs[key] else "关闭",
			ui.toggle_preference.bind(key),prefs[key],enabled)
		y += 36
	ui.label("桌面底色",18,y+6,15)
	for i in ui.background_colors.size():
		var rect = Rect2(w-185+i*43,y,36,32)
		ui.fill(rect,ui.background_colors[i],ui.GREEN if i==prefs["背景"] else ui.EDGE)
		ui.actions.append([rect,func(): prefs["背景"]=i,""])
	y += 46
	ui.label("界面缩放",18,y+4,15)
	var width = (w-116)/SIZES.size()
	for i in SIZES.size():
		ui.button(Rect2(100+i*width,y,width-3,32),str(SIZES[i])+"%",
			ui.set_ui_scale.bind(SIZES[i]),prefs["缩放"]==SIZES[i])
	y += 46
	ui.label("自动存档",18,y,16,ui.AQUA)
	for i in range(1,4):
		var rect = Rect2(18+(i-1)*(w-30)/3,y+37,(w-30)/3-7,38)
		ui.button(rect,"存档 "+str(i),ui.switch_slot.bind(i),ui.slot==i)
	ui.button(Rect2(18,h-60,134,38),"立即保存",ui.save_slot)
	ui.label(ui.demo_version,w-181,h-52,14,ui.DIM,161,2,ui.mono)
