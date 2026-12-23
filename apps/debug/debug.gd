extends "res://desktop/application.gd"

func setup():
	id = "core.debug"
	title = "调试"
	minimum = Vector2(493,610)
	rect = Rect2(190,82,640,720)

func draw(w,h):
	var d = game.data
	ui.label("模拟速度",18,18,15,ui.DIM)
	var x=110
	for speed in [0,0.5,1,5,20]:
		ui.button(Rect2(x,13,64,32),"暂停" if speed==0 else str(speed)+"×",func():game.speed=speed,game.speed==speed,not ui.simulation_paused)
		x+=69
	ui.label("Bug    "+str(game.balance("core.bug")),18,70,16,ui.AMBER)
	x=158
	for n in [-100,-1,1,10,100]:
		ui.button(Rect2(x,64,56,32),str(n) if n<0 else "+"+str(n),game.request.bind("bug",[n]))
		x+=60
	ui.label("频率   "+ui.number(d.hz)+" Hz",18,115,15,ui.TEXT)
	ui.button(Rect2(255,111,94,32),"÷ 10",game.request.bind("frequency",[-1]))
	ui.button(Rect2(360,111,94,32),"× 10",game.request.bind("frequency",[1]))
	ui.button(Rect2(18,162,204,34),"忽略 Bug 损失",game.request.bind("skip_loss"),game.skip_loss)
	ui.button(Rect2(233,162,221,34),"强制已解锁的思考",game.request.bind("force_thought"),game.force_thought)
	ui.label("科技    "+ui.selected+"   Lv. "+str(game.level(ui.selected)),18,218,15,ui.TEXT)
	var down = Rect2(338,212,116,32)
	ui.button(down,"降一级",ui.begin_upgrade.bind(ui.selected,-1,down),false,game.level(ui.selected)>0)
	ui.label("知识与插件",18,265,15,ui.DIM)
	var i=0
	for key in game.cfg.items:
		var step = (w-30)/4.0
		ui.button(Rect2(16+(i%4)*step,296+floori(i/4.0)*40,step-6,34),key,ui.choose_item.bind(key),key==ui.item_key)
		i+=1
	ui.button(Rect2(18,389,127,33),"获取 1 份",game.request.bind("grant",[ui.item_key,1]))
	ui.button(Rect2(154,389,139,33),"获取 1023 份",game.request.bind("grant",[ui.item_key,1023]))
	ui.button(Rect2(304,389,150,33),"打开知识库",ui.launch.bind("core.library"),false,ui.registry.by_id.has("core.library"))
	ui.label("实际损失    "+ui.number(d.lost[0])+" 点   "+ui.number(d.lost[1])+" 线",18,445,14,ui.AMBER,w-36)
	ui.label("思考 "+str(d.thoughts)+"    递归 "+str(d.recursions)+"    自迭代 "+str(snappedf(d.learning,0.0001)),18,475,14,ui.TEXT,w-36)
	var sources = []
	for source in d.sources:
		sources.append(source+" "+str(d.sources[source]))
	ui.label("Bug 来源    "+"   ".join(sources),18,506,13,ui.DIM,w-36)
	ui.label("清零进度",18,540,14,ui.AMBER)
	for target in range(1,4):
		ui.button(Rect2(107+(target-1)*116,533,106,32),"存档 "+str(target),ui.ask_reset.bind(target))
