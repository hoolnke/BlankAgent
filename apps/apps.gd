extends RefCounted

# Load optional components by path, including in exported builds.
const LEGACY_IDS = {
	"资源":"core.resources", "科技树":"core.technology", "知识库":"core.library",
	"调试":"core.debug", "系统":"core.settings", "资源分析器":"core.analyzer",
	"资源计算器":"core.calculator", "点阵 01":"core.board.0", "点阵 02":"core.board.1"
}
const MODULES = [
	"resources", "tech_tree", "library", "debug", "settings", "analyzer", "calculator", "board"
]
const SUPPORT = {"calculator":["calculator_controls","calculator_model"]}

static func install(desktop):
	for module in MODULES:
		var folder = "res://apps/"+module+"/"
		var path = folder+module+".gd"
		if not ResourceLoader.exists(path):
			continue
		var complete = true
		for script in SUPPORT.get(module,[]):
			if not ResourceLoader.exists(folder+script+".gd"):
				complete = false
		if not complete:
			continue
		var script = load(path)
		if not script or not script.can_instantiate():
			push_error("软件加载失败 "+path)
			continue
		if module == "board":
			for index in desktop.game.data.boards.size():
				var board = script.new()
				board.index = index
				desktop.install_app(board)
		else:
			desktop.install_app(script.new())
