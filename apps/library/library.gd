extends "res://desktop/application.gd"

func setup():
	id = "core.library"
	title = "知识库"
	minimum = Vector2(572,542)
	rect = Rect2(320,124,900,650)

func place_at(origin):
	game.request("place",[ui.item_key,origin,ui.focus_kind])

func remove_item():
	game.request("remove",[ui.item_key])

func merge_item():
	game.request("merge",[ui.item_key])

func draw(w,h):
	var d = game.data
	var cfg = game.cfg
	var item = cfg.items[ui.item_key]
	var bag = d.bag.get(ui.item_key,{"rank":0,"copies":0})
	ui.label("内存   %d / %d B" % [game.used_memory(),game.capacity()],18,14,16,ui.AQUA)
	ui.label("测试规格",w-94,16,13,ui.DIM)
	var i = 0
	for key in cfg.items:
		var count = d.bag.get(key,{"rank":0}).rank
		var text = key+"  "+str(count)
		if game.item(key):
			text = "◆ "+text
		ui.button(Rect2(16,53+i*41,140,35),text,ui.choose_item.bind(key),key==ui.item_key)
		i+=1
	var cells = game.occupied()
	var cell = minf((w-194)/cfg.test_grid[0],(h-230)/cfg.test_grid[1])
	var neighbors = []
	for p in cells:
		if cfg.items[cells[p]].get("plugin",false):
			for n in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
				if cells.has(p+n):
					neighbors.append(p+n)
	for x in int(cfg.test_grid[0]):
		for y in int(cfg.test_grid[1]):
			var origin = Vector2i(x,y)
			var key = cells.get(origin,"")
			var r = Rect2(175+x*cell,54+y*cell,cell-3,cell-3)
			ui.button(r,key.left(2),place_at.bind(origin),key==ui.item_key)
			if neighbors.has(origin):
				ui.draw_rect(r,ui.AMBER,false,2)
	var base = h-161
	ui.label(ui.item_key+"    Lv. "+str(bag.rank)+"     "+str(int(item.bytes))+" B / 份",175,base,15,ui.GREEN)
	if ui.item_key == "自迭代":
		var equipped = game.item(ui.item_key)
		var status = "已装备" if equipped else "未装备 · 未生效"
		ui.label("%s    累计 %.4f    生效 %.4f" % [status,d.learning,game.active_learning()],175,base+26,14,ui.AQUA,w-192)
		ui.label("每次 +%.4f    距下个 Bug %.4f" % [game.learning_step(equipped),game.learning_gap()],175,base+50,14,ui.TEXT,w-192)
		ui.label("累计产生 %d Bug    每满 1 熟练度产生 1 Bug" % d.sources.get("自迭代",0),175,base+73,13,ui.DIM,w-192)
	else:
		ui.info(item.desc,175,base+29,w-192,3)
	for tile in item.tiles:
		ui.fill(Rect2(21+tile[0]*16,h-106+tile[1]*16,13,13),ui.AQUA)
	if ui.item_key=="过拟合":
		var target = d.focus if d.focus>=0 else ui.focus_kind
		ui.button(Rect2(69,h-111,86,34),"目标 "+["点","线"][target],func(): ui.focus_kind=1-ui.focus_kind,false,d.focus<0)
	var price = 1 << bag.rank
	ui.label("余量 "+str(bag.copies),16,h-48,14,ui.DIM)
	ui.button(Rect2(144,h-56,142,35),"合成  ×"+str(price),merge_item,false,bag.rank>0 and bag.rank<item.max and bag.copies>=price)
	ui.button(Rect2(298,h-56,88,35),"卸下",remove_item,false,game.item(ui.item_key)>0)
	ui.button(Rect2(w-135,h-56,119,35),"调试获取",ui.launch.bind("core.debug"),false,ui.registry.by_id.has("core.debug"))
