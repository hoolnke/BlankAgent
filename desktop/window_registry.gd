extends RefCounted

const Catalog = preload("res://apps/apps.gd")
const PackWindow = preload("res://desktop/pack_window.gd")
var apps = {}
var by_id = {}
var initial = []
var icon_order = []

func register(app,desktop):
	if app in apps.values():
		return false
	app.ui = desktop
	app.setup()
	if by_id.has(app.id) or apps.has(app.title) or app.id.is_empty() or app.title.is_empty():
		app.dispose()
		return false
	apps[app.title] = app
	by_id[app.id] = app.title
	icon_order.append(app.title)
	if app.opened:
		initial.append(app.title)
	return true

func find(id):
	return apps.get(by_id.get(id,""))

func unregister(app):
	apps.erase(app.title)
	by_id.erase(app.id)
	initial.erase(app.title)
	icon_order.erase(app.title)
	app.dispose()

func install(desktop,packs):
	Catalog.install(desktop)
	for pack in packs:
		for definition in pack.get("apps",[]):
			if not definition.get("draw") is Callable or not definition.draw.is_valid():
				push_error("软件缺少有效的绘制回调 "+definition.id)
				continue
			var app = PackWindow.new()
			app.definition = definition
			desktop.install_app(app)

func identities():
	var ids = {}
	for title in apps:
		ids[title] = apps[title].id
	return ids

# Old saves use display titles. Newer saves resolve renamed windows by ID.
# Keep unavailable windows out of live layout and retain their geometry on disk.
func restore_titles(saved):
	var ids = saved.get("window_ids",Catalog.LEGACY_IDS)
	if not ids is Dictionary:
		return false
	var missing = {}
	var indexed = saved.has("window_ids")
	for field in ["windows","icons"]:
		if not saved.get(field) is Dictionary:
			return false
		var restored = {}
		for title in saved[field]:
			var id = ids.get(title,"")
			if not title is String or not id is String or (indexed and id.is_empty()):
				return false
			var name = by_id.get(id,"") if id else title
			if apps.has(name):
				restored[name] = saved[field][title]
			else:
				if not missing.has(title):
					missing[title] = {"id":id}
				missing[title][field] = saved[field][title]
		saved[field] = restored
	for field in ["order","stack"]:
		if not saved.get(field,[]) is Array or ((indexed or field=="order") and not saved.has(field)):
			return false
		var restored = []
		for title in saved.get(field,[]):
			if not title is String or (indexed and not ids.get(title) is String):
				return false
			var name = by_id.get(ids.get(title),"") if ids.has(title) else title
			if apps.has(name):
				restored.append(name)
		saved[field] = restored
	saved["missing_windows"] = missing
	return true
