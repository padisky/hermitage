extends RefCounted
## How the others think. A man watches your weapon, tries to get in its way, and looks for the side you leave open. The troll just comes.

const F := preload("res://scripts/fighter.gd")
const Troll := preload("res://scripts/troll.gd")
const R := preload("res://scripts/rules.gd")
const DIRS := {right = Vector2(.95, .3), left = Vector2(-.95, .3), over = Vector2(0, 1), over_r = Vector2(.7, .7), over_l = Vector2(-.7, .7), low_r = Vector2(.85, -.5)}


## returns the speed he wants to go, in the world
static func think(f: F, you: F, dt: float, all: Array) -> Vector3:
	var b := f.brain
	var d := you.pos() - f.pos()
	d.y = 0.0
	var dist := d.length()
	b.near = dist < 5.0 and you.ready() and b.get("foe", true)
	b.rest = maxf(0.0, b.get("rest", .8) - dt)
	f.look = (you.P.head.tf.origin - f.P.head.tf.origin) if dist < 14.0 else f.fwd()
	if not f.ready() or not b.get("foe", true) or f.blend > 0.0:
		return Vector3.ZERO
	if f.kind == "troll":
		return Troll.think(f, you, dt, d, dist, all, _route, _turn)
	if f.bony and (f.crawl or f.arms() == 0):
		return F.Bones.think(f, you, dt, d, dist)
	if f.crawl:
		# he has lost his legs and wants to live
		_turn(f, atan2(d.z, -d.x), 1.5, dt)
		return f.fwd() * (.15 + .2 * f.arms()) * f.weak
	if f.gob:
		return F.Goblin.think(f, you, dt, dist, all)
	if not you.on or you.dead:
		return Vector3.ZERO
	return _man(f, you, dt, d, dist, all)


static func _turn(f: F, to: float, rate: float, dt: float) -> void:
	f.turn_to(to, rate, rate * .9, dt)


## walk round what is in the way: when he stands still while he wants to go, he tries another side
static func _route(f: F, go: Vector3, dt: float) -> Vector3:
	var b := f.brain
	if go.length() < .8:
		return go
	if b.get("side_t", 0.0) > 0.0:
		b.side_t -= dt
		return go.rotated(Vector3.UP, b.side * 1.25)
	b.stall = b.get("stall", 0.0) + dt if f.root.v.dot(go.normalized()) < go.length() * .35 else maxf(0.0, b.get("stall", 0.0) - dt)
	if b.stall > .7:
		b.stall = 0.0
		b.side = -b.get("side", 1.0 if randf() < .5 else -1.0)
		b.side_t = .6 + minf(2.5, b.get("tries", 0) * .4)
		b.tries = b.get("tries", 0) + 1
	return go


## his weapon lies on the ground and he is near it: he picks it up. Returns where he has to go for that
static func _fetch(f: F, dist: float, _dt: float) -> Vector3:
	if f.arm == "" and f.lost and not f.lost.gone and not f.lost.held and f.lost.stick.is_empty() and f.arms() > 0:
		var q := f.lost.p - f.root.p
		q.y = 0.0
		if q.length() < 1.1:
			var kk: String = f.lost.pt.get("name", f.lost.pt.k)
			f.take(f.lost)
			f.lost = null
			f.brain.rest = .8
			f.say("%s picks up its %s." % [f.title, kk] if f.bony or f.gob else "He picks up his %s." % kk)
		elif q.length() < 5.0 and dist > 1.6:
			return q.normalized() * 3.0
	return Vector3.ZERO


static func _man(f: F, you: F, dt: float, d: Vector3, dist: float, all: Array) -> Vector3:
	var b := f.brain
	var sk := f.skill
	var k := f.arm if f.arm != "" else "fist"
	var w0: Dictionary = f.gun()
	var reach: float = .95 + w0.len * .6
	var a := f.act
	var go := 0.0
	var side := 0.0
	_turn(f, atan2(-d.z, d.x), 2.5 if a.has("W") and a.t > a.W.wind and a.t < a.W.hit else 8.0, dt)
	f.st = minf(100.0, f.st + dt * 9.0)
	b.guard_t = b.get("guard_t", 0.0) - dt
	if b.guard_t <= 0.0:
		f.guard = {}
	var back_ := _fetch(f, dist, dt)
	if back_ != Vector3.ZERO:
		return back_
	if f.flinch > 0.0 or f.stun > 0.0:
		if f.stun > 0.0:
			f.guard = {}
			if a.has("W") and a.t < a.W.hit:
				f.act = {}
		return f.fwd() * (-.6 if f.stun > 0.0 else -.2)
	# he sees your blow coming. How fast and how often he gets it right depends on his skill
	var m := you.act
	var coming: bool = m.has("W") and m.t < m.W.hit and f.fwd().dot(d) > 0.0 and dist < m.W.get("len", 1.3) + 2.1
	if coming and (f.arm != "" or not f.shd.is_empty()) and not (a.has("W") and a.t > a.W.wind and not f.open()):
		if b.get("seen") != m or (m.dir - b.get("seen_dir", Vector3.ZERO)).length() > .7:
			b.seen = m
			b.seen_dir = m.dir
			b.react = (.34 - .24 * sk) * randf_range(.7, 1.3)
			b.right = randf() < .22 + .62 * sk + (.08 if not f.shd.is_empty() else 0.0)
			b.done = false
		b.react -= dt
		if b.react <= 0.0 and not b.done:
			b.done = true
			# he judges where it will land, and is wrong by more or less
			b.off = Vector2.from_angle(randf() * TAU) * (randf_range(0.0, .3 - .25 * sk) if b.right else randf_range(.7, 1.3))
			f.guard = {x = 0.0, y = 0.0, t0 = f.sim.time}
			f.act = {}
		if not f.guard.is_empty():
			b.guard_t = .3
			var at: Vector3 = you.aim if you.aim.distance_to(f.pos() + Vector3(0, 1.1, 0)) < 1.2 else f.P.chest.tf.origin
			var c := (f.cover(at, you.right() * m.dir.x + Vector3(0, m.dir.y, 0)) + (b.get("off", Vector2.ZERO) as Vector2)).limit_length(1.0)
			f.guard.x = c.x
			f.guard.y = c.y
	elif not f.shd.is_empty() and a.is_empty() and f.guard.is_empty() and dist < reach + .9 and b.rest > .3 and sk > .4:
		f.guard = {x = 0.0, y = 0.0, t0 = -9.0}
		b.guard_t = .2
	var busy := 0
	for o in all:
		if o != f and o.on and o.kind == "man" and not o.act.is_empty() and not o.rag:
			busy += 1
	a = f.act
	if a.has("W"):
		if a.feint and a.t > a.W.wind * .8:
			a.feint = false
			a.dir = _pick(f, you, k)
			a.t = a.W.wind * .45
		go = 2.6 if a.t > a.W.wind and a.t < a.W.hit and dist > reach - .3 else 1.6 if dist > reach - .1 else 0.0
		if b.get("combo", 0) > 0 and f.open() and dist < reach + .4 and f.st > 25.0 and f.guard.is_empty():
			b.combo -= 1
			f.st -= 8.0
			_blow(f, you, k, true)
			a = f.act
		b.rest = (.3 + randf() * (1.1 - .7 * sk)) * (1.4 if a.stop else 1.0)
	elif f.guard.is_empty() and b.rest <= 0.0 and dist < reach + .35 and busy < 2 and absf(you.y - f.y) < 1.2:
		_blow(f, you, k, false)
		# the better he is, the more often one blow follows the other
		b.combo = int(randf() < .1 + .5 * sk) + int(sk > .5 and randf() < .3)
	else:
		if not b.has("circle"):
			b.circle = 1.0 if randf() < .5 else -1.0
		if randf() < dt * .35:
			b.circle = -b.circle
		var keep: float = reach + 1.0 if busy >= 2 else reach + .35 if b.rest > 0.0 else reach - .12
		if dist > keep + 1.2:
			go = 3.4
		else:
			go = clampf((dist - keep) * 3.4, -1.5, 2.6)
			if dist < keep + .8 and (busy >= 2 or b.rest > .15):
				side = b.circle * (.7 + .6 * sk)
		if not f.guard.is_empty():
			go *= .6
	var tp = you.P.get(b.get("spot", "chest"))
	f.aim = tp.tf.origin if tp and not tp.gone and not tp.loose else you.P.belly.tf.origin
	var slow: float = (1.0 - .28 * minf(1.0, f.worn_kg() / (38.0 * f.str))) * (1.0 - .45 * f.hurt) * (1.0 - f.limpy) * f.weak * f.C.get("fast", 1.0)
	var push := Vector3.ZERO
	for o in all:
		if o != f and o.on and not o.rag:
			var q: Vector3 = f.root.p - o.root.p
			q.y = 0.0
			var r: float = .8 if o.kind == "man" else 1.6
			if q.length() < r and q.length() > .01:
				push += q.normalized() * (r - q.length()) * 6.0
	return _route(f, (f.fwd() * go + f.right() * side) * slow, dt) + push


static func _blow(f: F, you: F, k: String, follow: bool, stab := false) -> void:
	var sk := f.skill
	var di := _pick(f, you, k)
	if follow and di.z == 0.0 and randf() < .7: # the easiest way on is back from the other side
		di = F.dir_of(.95 if f.act.dir.x < 0.0 else -.95, randf_range(-.2, .7))
	if stab:
		di = Vector3(0, 0, 1)
	var w: Dictionary = f.gun(di.z > 0.0).duplicate()
	var quick: bool = f.rip > f.sim.time
	var wind: float = w.wind * (.9 if quick else 1.75 - .45 * sk) + (.03 if quick else .14)
	w.dur = wind + (w.dur - w.wind) * 1.15
	w.hit = wind + (w.hit - w.wind) * 1.05
	w.wind = wind
	f.start_blow(k, di, w, 1.0 - .12 * minf(1.0, f.worn_kg() / 40.0))
	f.act.feint = sk > .55 and not quick and not follow and randf() < .25
	f.rip = 0.0
	# he picks a real spot to aim at
	var spots := [["chest", 3.0], ["head", 1.6 + sk], ["belly", 2.0], ["thigh_L", .9], ["thigh_R", .9], ["upperarm_L", 1.0], ["upperarm_R", 1.0]]
	f.brain.spot = R.draws(spots)
	if not you.guard.is_empty() and randf() < sk: # past your shield, if he can
		var gd := Vector2(you.guard.x, you.guard.y)
		for i in 2:
			var s: String = R.draws(spots)
			if you.cover(you.P[s].tf.origin, Vector3.ZERO).distance_to(gd) > you.cover(you.P[f.brain.spot].tf.origin, Vector3.ZERO).distance_to(gd):
				f.brain.spot = s


static func _pick(f: F, you: F, k: String) -> Vector3:
	var l: Array[Vector3] = []
	if f.gun().cut:
		for n in DIRS:
			l.append(F.dir_of(DIRS[n].x, DIRS[n].y))
	if f.gun().stab:
		l.append(Vector3(0, 0, 1))
		for n in (["right", "left", "over"] if f.gun().cut else ["right", "left", "over", "over_r", "over_l"]):
			l.append(F.dir_of(DIRS[n].x, DIRS[n].y, true))
	if you.guard.is_empty() or randf() > f.skill:
		return l.pick_random()
	var best := l[0]
	var bd := -1.0
	for d in l:
		var q := Vector2(-d.x - you.guard.x, d.y - you.guard.y).length() + randf() * .3
		if q > bd:
			bd = q
			best = d
	return best
