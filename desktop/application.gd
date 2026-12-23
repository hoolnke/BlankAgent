extends RefCounted

# One instance per window. The desktop owns its lifetime and drawing surface.
var ui
var game:
	get: return ui.game
var id: String
var title: String
var minimum: Vector2
var rect: Rect2
var opened := false
var closable := true
var icon_on_minimize := false
var effect_layer := false
var pinnable := false
var pinned := false
var index := -1

func setup():
	pass

func window_title(width,height):
	return title

func draw(w,h):
	pass

func input(event,local):
	return false

func open():
	pass

func close():
	pass

func dispose():
	pass

func restore(saved,cfg):
	pass

func validate(saved,candidate):
	return true

func save(state):
	pass

func save_config(cfg):
	pass

func reset(state):
	pass
