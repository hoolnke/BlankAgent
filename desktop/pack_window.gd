extends "res://desktop/application.gd"

var definition

func setup():
	id = definition.id
	title = definition.title
	minimum = definition.minimum
	rect = definition.rect
	opened = definition.get("opened",false)
	pinnable = definition.get("pinnable",false)

func draw(w,h):
	definition.draw.call(w,h,ui)

func input(event,local):
	return definition.has("input") and definition.input.call(event,local,ui)

func open():
	if definition.has("open"):
		definition.open.call(ui)

func close():
	if definition.has("close"):
		definition.close.call(ui)

func dispose():
	if definition.has("dispose"):
		definition.dispose.call(ui)
