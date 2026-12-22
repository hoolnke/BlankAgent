extends RefCounted

const SIZES = [75,90,100,110,125,150]

static func draw(w,h,desktop):
	var y = 18
	var prefs = desktop.prefs
	for key in ["吸附","飘字","飞行动画","自动粒子","音效","扫描线"]:
		desktop.label(key,18,y+4,16)
		var enabled = key!="自动粒子" or prefs["飞行动画"]
		desktop.button(Rect2(w-108,y,88,30),"开启" if prefs[key] else "关闭",
			desktop.toggle_preference.bind(key),prefs[key],enabled)
		y += 36
	desktop.label("桌面底色",18,y+6,15)
	for i in desktop.background_colors.size():
		var rect = Rect2(w-185+i*43,y,36,32)
		desktop.fill(rect,desktop.background_colors[i],desktop.GREEN if i==prefs["背景"] else desktop.EDGE)
		desktop.actions.append([rect,func(): prefs["背景"]=i,""])
	y += 46
	desktop.label("界面缩放",18,y+4,15)
	var width = (w-116)/SIZES.size()
	for i in SIZES.size():
		desktop.button(Rect2(100+i*width,y,width-3,32),str(SIZES[i])+"%",
			desktop.set_ui_scale.bind(SIZES[i]),prefs["缩放"]==SIZES[i])
	y += 46
	desktop.label("自动存档",18,y,16,desktop.AQUA)
	for i in range(1,4):
		var rect = Rect2(18+(i-1)*(w-30)/3,y+37,(w-30)/3-7,38)
		desktop.button(rect,"存档 "+str(i),desktop.switch_slot.bind(i),desktop.slot==i)
	desktop.button(Rect2(18,h-60,134,38),"立即保存",desktop.save_slot)
	desktop.label(desktop.demo_version,w-181,h-52,14,desktop.DIM,161,2,desktop.mono)
