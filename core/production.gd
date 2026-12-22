extends RefCounted

# One branch of a production event. The calculator weights complete branches.
static func loss(gross,bugs,ignore):
	return 0.0 if ignore else minf(bugs,gross)

static func rounded(value,rank):
	if rank<=0 or value<=0:
		return value
	var unit = pow(10,mini(100,rank-1))
	return ceil(value/unit)*unit

static func thought_count(bugs,flaw):
	return 1 + (floori(bugs/100.0) if flaw else 0)

static func thought_bonus(count,summary):
	return count * maxi(1,summary*2)

static func thought_chance(game,forced):
	if not game.level("思考"):
		return 0.0
	return 1.0 if forced else game.cfg.production.thought_chance*(game.level("思考")+game.level("反思"))

static func illusion_chance(game):
	return game.cfg.production.illusion_chance*game.item("幻觉") if game.required()>=2 else 0.0

static func learning_bugs(previous,current):
	return floori(current+1e-9)-floori(previous+1e-9)
