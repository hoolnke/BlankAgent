extends RefCounted

# The original statistics columns and board signals use these fixed positions.
const LEGACY = ["core.point","core.line","core.bug"]
var resources = {}
var columns = LEGACY.duplicate()
var keys = {}
var modifiers = {}
var rewards = []
var gross = Expression.new()

static func valid_id(value):
	return value is String and value.contains(".") and not value.begins_with(".") and not value.ends_with(".")

static func number(value):
	return (value is int or value is float) and is_finite(value)

func register(cfg,technology,packs):
	if not cfg is Dictionary or not technology is Dictionary or not cfg.get("resources") is Array or not cfg.get("items") is Dictionary:
		return "缺少资源、科技或知识定义"
	var definitions = cfg.resources.duplicate()
	var tech = technology.duplicate()
	var items = cfg.items.duplicate()
	for pack in packs:
		if not pack is Dictionary or not pack.get("resources",[]) is Array:
			return "内容包资源列表无效"
		definitions.append_array(pack.get("resources",[]))
		for pair in [[tech,"tech"],[items,"items"]]:
			var additions = pack.get(pair[1],{})
			if not additions is Dictionary:
				return "内容包定义无效 "+pair[1]
			for key in additions:
				if not key is String or not additions[key] is Dictionary or tech.has(key) or items.has(key):
					return "重复或无效的定义 "+str(key)
				pair[0][key] = additions[key].duplicate(true)
	var extra = []
	for definition in definitions:
		if not definition is Dictionary or not valid_id(definition.get("id")):
			return "资源 ID 无效"
		var id = definition.id
		if resources.has(id) or not definition.get("name") is String or not definition.get("color") is String:
			return "资源定义无效 "+id
		if not Color.html_is_valid(definition.color) or not number(definition.get("initial")) or definition.initial<0:
			return "资源颜色或初始值无效 "+id
		resources[id] = definition
		if id not in LEGACY:
			extra.append(id)
	if not resources.has_all(LEGACY):
		return "基础资源缺失"
	extra.sort()
	columns.append_array(extra)
	for entries in [tech,items]:
		for key in entries:
			var entry = entries[key]
			if not entry is Dictionary or not valid_id(entry.get("id")) or not number(entry.get("max")) or entry.max<1:
				return "内容 ID 或等级上限无效 "+str(key)
			var id = entry.id
			if keys.has(id) or resources.has(id) or tech.has(id) or items.has(id):
				return "内容 ID 冲突 "+id
			keys[id] = key
			if entry.has("modifier"):
				var modifier = entry.modifier
				if not modifier is Dictionary or not number(modifier.get("amount")) or modifier.get("resource") not in LEGACY.slice(0,2) or modifier.get("field") not in ["M","B","I"]:
					return "加成引用无效 "+id
				if not modifiers.has(modifier.resource):
					modifiers[modifier.resource] = []
				modifiers[modifier.resource].append([key,modifier])
			if entry.has("on_manual_line"):
				var reward = entry.on_manual_line
				if not reward is Dictionary or not resources.has(reward.get("resource")) or not number(reward.get("amount")) or reward.amount<=0:
					return "结算引用无效 "+id
				rewards.append([key,reward])
	var parameters = PackedStringArray(["mastery","scale_value","amp","iterations"])
	if not cfg.get("production") is Dictionary or not cfg.production.get("gross") is String:
		return "缺少原始产量公式"
	if gross.parse(cfg.production.gross,parameters)!=OK:
		return gross.get_error_text()
	technology.merge(tech)
	cfg.items.merge(items)
	return ""

func resolve(key):
	return keys.get(key,key)

func encode(values,definitions):
	var result = {}
	for key in values:
		result[definitions[key].id] = values[key]
	return result

func decode(values):
	var result = {}
	for key in values:
		result[resolve(key)] = values[key]
	return result
