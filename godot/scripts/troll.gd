extends RefCounted
## What the troll does with its hands: it slams, sweeps, grabs and throws people, and hurls boulders.
## Everything goes by where its arm and its club really are. You can duck under a sweep, or hide behind a wall, until it breaks the wall.

const S := preload("res://scripts/solver.gd")
const Mo := preload("res://scripts/models.gd")
const MOVES := {
	slam = {wind = .62, hit = .82, dur = 1.55},
	sweep = {wind = .72, hit = 1.0, dur = 1.75},
	grab = {wind = .5, hit = .68, dur = 1.25},
	hurl = {wind = 1.25, hit = 1.42, dur = 2.1},
}
const CLUB := 1.9


static func start(f, k: String) -> void:
	f.start_blow(k, Vector3(0, 1, 0), MOVES[k].duplicate())
	f.act.way = 1.0 if randf() < .6 else -1.0
	if k == "sweep" and f.brain.get("prey"): # the bare arm reaches further backhand, the club misses who stands close that way
		var near: float = ((f.brain.prey.pos() - f.pos()) * Vector3(1, 0, 1)).length()
		if not club(f) and near > 1.7:
			f.act.way = -1.0
		elif club(f) and near < 1.8:
			f.act.way = 1.0
	f.act.hit_ = []
	if k != "slam":
		f.cry(1)


static func think(f, you, dt: float, d: Vector3, dist: float, all: Array, go: Callable, turn: Callable) -> Vector3:
	var b: Dictionary = f.brain
	b.rock_t = b.get("rock_t", 3.0) - dt
	b.grab_t = b.get("grab_t", 2.0) - dt
	if you.dead:
		return Vector3.ZERO
	var above: bool = you.y - f.y > 2.7
	var sp: float = (1.75 if dist < 5.0 else 2.7) * (1.0 - .5 * f.hurt) * f.weak * (.38 + .14 * f.arms() if f.crawl else 1.0 - f.limpy) * (.12 if f.flinch > 0.0 else 1.0)
	f.aim = you.pos() + Vector3(0, 1.2, 0)
	if not f.act.is_empty():
		if f.act.has("W") and f.act.t < f.act.W.wind * .8:
			turn.call(f, atan2(-d.z, d.x), 1.6, dt)
		return Vector3.ZERO
	turn.call(f, atan2(-d.z, d.x), 3.0, dt)
	var front: bool = f.fwd().dot(d.normalized()) > .75
	var far: float = 2.0 + (1.2 if club(f) else .25)
	if f.arms() > 0 and b.rest <= 0.0 and front and not above:
		var k := ""
		if dist < 2.0:
			var l := [["slam", 3.0]]
			if not you.rag and not f.crawl:
				l.append(["sweep", 3.5 if f.arm_ok("R") else 0.0])
				if b.grab_t <= 0.0 and f.arm_ok("R") and you.kind == "man":
					l.append(["grab", 3.5])
			k = f.R.draws(l)
		elif dist < far and not you.rag and f.arm_ok("R") and not f.crawl:
			k = "sweep"
		if k != "":
			start(f, k)
			b.rest = .25 if k == "slam" else .5
			if k == "grab":
				b.grab_t = 7.0
			return Vector3.ZERO
	# it cannot reach you: then a boulder does
	if b.rest <= 0.0 and b.rock_t <= 0.0 and f.arm_ok("R") and not f.crawl and front and (above and dist < 14.0 or dist > 7.5 and dist < 19.0 and you.on):
		b.rock_t = randf_range(6.0, 11.0)
		if above or randf() < .6:
			start(f, "hurl")
			b.rest = .6
			return Vector3.ZERO
	# something stands in the way: it goes through
	if b.get("stall", 0.0) > .45 and b.rest <= 0.0 and f.arm_ok("R") and not f.crawl:
		start(f, "sweep")
		b.rest = .4
		b.stall = 0.0
	return go.call(f, f.fwd() * sp, dt) if dist > 1.5 else Vector3.ZERO


static func club(f) -> bool:
	return f.club != null and f.arm_ok("R") and not f.P.forearm_R.gone


static func give_club(f) -> void:
	f.club = Node3D.new()
	f.club.position = Vector3(0, -.58, .0)
	f.P.forearm_R.node.add_child(f.club)
	Mo.add(f.club, Mo.loft([[-.35, .1, .1, 0], [.0, .1, .1, 0], [.7, .13, .12, .02], [1.5, .19, .18, -.02], [1.85, .22, .21, 0], [2.0, .12, .12, 0]], 9, 9), Mo.mat(0x3d3128, "wood"))
	for i in 5: # what is left of its branches
		var a := i * 2.1
		Mo.add(f.club, Mo.cyl(.01, .045, .3, 6), Mo.mat(0x4a3b2e, "wood"), Vector3(cos(a) * .22, .8 + i * .23, sin(a) * .22), Vector3(sin(a) * 1.1, 0, -cos(a) * 1.1))


## how far the torso turns and leans in this moment: {y, z}
static func torso(a: Dictionary) -> Vector2:
	match a.k:
		"sweep":
			var p := _angle(a)
			return Vector2(-p * .45, .18)
		"grab":
			return Vector2(0, .38 * sin(PI * clampf(a.t / a.W.dur, 0, 1))) if not a.has("has") else Vector2(.25 * sin(a.t * 3.0), -.1)
		"hurl":
			return Vector2(-.5, -.25) * smoothstep(.3, a.W.wind, a.t) if a.t < a.W.wind else Vector2(.5, .35) * (1.0 - smoothstep(a.W.hit, a.W.dur, a.t))
	return Vector2.ZERO


## somebody who lies there gets it low
static func t_up(f) -> bool:
	var t = f.brain.get("prey")
	return not t or not t.rag and not t.crawl


## a sweep: the angle of the arm, to the right of straight ahead
static func _angle(a: Dictionary) -> float:
	var x := 0.0
	if a.t < a.W.wind:
		x = lerpf(.5, 1.75, smoothstep(0.0, a.W.wind * .85, a.t))
	else:
		x = lerpf(1.75, -1.35, smoothstep(0.0, 1.0, (a.t - a.W.wind) / (a.W.hit + .12 - a.W.wind)))
		x = lerpf(x, .3, smoothstep(a.W.hit + .2, a.W.dur, a.t))
	return x * a.get("way", 1.0)


## where the hands go
static func hands(f, a: Dictionary, sh: Callable) -> Dictionary:
	var out := {}
	var fw: Vector3 = f.fwd()
	var rt: Vector3 = f.right()
	var back: float = 1.0 - smoothstep(a.W.dur - .35, a.W.dur, a.t)
	match a.k:
		"sweep":
			var p := _angle(a)
			var s: Vector3 = sh.call(1)
			var d := fw * cos(p) + rt * sin(p)
			out[1] = Vector3(s.x, f.y + lerpf(1.95, 1.74 if t_up(f) else .75, smoothstep(a.W.wind * .6, a.W.wind + .1, a.t)), s.z) + d * 1.22
		"grab":
			if a.has("has"):
				var lift := smoothstep(a.caught, a.caught + .5, a.t)
				var go := smoothstep(a.W.dur - .55, a.W.dur - .38, a.t)
				out[1] = f.pos() + fw * (1.0 + .9 * go - .5 * sin(PI * smoothstep(a.W.dur - .95, a.W.dur - .45, a.t))) + rt * .35 + Vector3(0, lerpf(1.3, 2.7, lift) + .06 * sin(a.t * 19.0), 0)
			else:
				var u := smoothstep(0.0, a.W.wind, a.t)
				var v := smoothstep(a.W.wind, a.W.hit, a.t)
				for k in [1, -1]:
					out[k] = f.pos() + fw * (.7 + 1.0 * v) + rt * k * lerpf(1.0, .28, v) * (1.0 + .2 * u) + Vector3(0, lerpf(1.6, 1.15, v), 0)
		"hurl":
			var s: Vector3 = sh.call(1)
			var u := smoothstep(.1, .5, a.t)
			var w := smoothstep(.55, a.W.wind, a.t)
			var v := smoothstep(a.W.wind, a.W.hit, a.t)
			var low: Vector3 = f.pos() + fw * 1.1 + rt * .6 + Vector3(0, .6, 0)
			var high: Vector3 = s - fw * .5 + Vector3(0, .95, 0) + rt * .25
			out[1] = (s + Vector3(0, -1.0, 0)).lerp(low, u).lerp(high, w).lerp(s + fw * 1.5 + Vector3(0, .25, 0), v)
	if back < 1.0:
		for k in out:
			var s: Vector3 = sh.call(k)
			out[k] = out[k].lerp(s + Vector3(0, -1.55, 0) + fw * .1, 1.0 - back)
	return out


## in a sweep the club lies level, pointing away from the shoulder
static func along(f) -> Vector3:
	var p := _angle(f.act)
	return (f.fwd() * cos(p) + f.right() * sin(p) + Vector3(0, -.03, 0)).normalized()


static func hand(f) -> Vector3:
	return f.P.forearm_R.tf * Vector3(0, -.58, 0)


## every moment: does the arm, the club or the hand reach somebody?
static func hits(g, f, dt: float) -> void:
	if f.club:
		var q := Quaternion(Vector3.BACK, PI + (.12 if f.act.has("W") and f.act.k == "slam" else 1.15))
		if f.act.has("W") and f.act.k == "sweep" and f.act.t < f.act.W.hit + .3:
			q = f.P.forearm_R.tf.basis.get_rotation_quaternion().inverse() * Quaternion(Vector3.UP, along(f))
		f.club.quaternion = f.club.quaternion.normalized().slerp(q.normalized(), 1.0 - exp(-dt * (24.0 if f.act.has("W") else 7.0)))
		f.club.visible = not (f.act.has("W") and f.act.k in ["grab", "hurl"])
	var a: Dictionary = f.act
	if a.has("rock") and (f.rag or not a.has("W")):
		a.rock.held = false
		a.erase("rock")
	if f.rag and f.holds:
		_drop(f)
	if not a.has("W"):
		if f.holds:
			_drop(f)
		return
	match a.k:
		"slam":
			_slam(g, f, a)
		"sweep":
			_sweep(g, f, a)
		"grab":
			_grab(g, f, a, dt)
		"hurl":
			_hurl(g, f, a)


static func _others(g, f) -> Array:
	return (g.foes + [g.me]).filter(func(t): return t != f and t.on and not t.dead and t.kind != "troll" and t.pos().distance_to(f.pos()) < 5.0)


## the fist or the club lands on somebody. Returns whether it went through
static func strike(g, f, t, part: String, e: float, d: Vector3, throw_: Vector3, what: String) -> bool:
	var low: bool = t.rag or t.crawl
	var to: Vector3 = t.P[part].tf.origin
	# an arm like a tree finds every guard that is turned towards it
	var held: bool = not t.guard.is_empty() and t.fwd().dot(((f.pos() - t.pos()) * Vector3(1, 0, 1)).normalized()) > .35
	if not low and (held or t.covered(t.pos() - d * 1.1 + Vector3(0, 1.6, 0), to, .22)):
		t.soak(e * .6, {k = "fist"}, {parry = false, shield = not t.shd.is_empty(), up = held}, t.pos() + Vector3(0, 1.3, 0) - d * .4)
		if held: # no man holds out against this for long
			t.st = maxf(0.0, t.st - 18.0 / t.str)
			t._hurts(5.0)
		if held and t.st > 0.0 and not t.guard.is_empty():
			if t == g.me:
				g.say("You catch the troll's %s and are thrown back." % what)
			t.root.v = d * (6.5 + e * .0016) / maxf(.6, pow(t.str, .3)) # even the best guard does not hold him in his place
			t.shoved = .5
			t.stun = .75
			return false
		e *= .5
		part = "forearm_" + ("L" if t.hand_side > 0 else "R")
	var p = t.P[part]
	if not p.b or p.gone or p.loose:
		p = t.P.chest
	var v := sqrt(2.0 * e / 95.0)
	var pt: Vector3 = p.b.p - d * .1
	var h: Dictionary = t.strike_at(p, pt, {R = .16, sharp = 0.0, hard = .5, blunt = 1.0, M = 84.0, tough = .035}, 95.0, v, 0.0)
	h.edged = false
	t.land(p, null, {k = "limb", name = "troll's " + what}, pt, d, 95.0, v, h, {by_hand = true, melee = true})
	t.limp(throw_)
	t.up = maxf(t.up, 1.5)
	g.Mind.struck(t, f, g)
	return true


static func _slam(g, f, a: Dictionary) -> void:
	if a.t < a.W.hit or a.has("did"):
		return
	a.did = true
	g.sfx.play("bigstep", .9, f.pos())
	if g.me and f.pos().distance_to(g.me.pos()) < 12.0:
		g.shake = maxf(g.shake, .12)
	g.noise(f, 30.0, .4)
	for t in _others(g, f):
		var d: Vector3 = t.pos() - f.pos()
		if absf(d.y) > 2.7 or Vector2(d.x, d.z).length() > 2.35 or f.fwd().dot(d.normalized()) < .4:
			continue
		d.y = 0.0
		d = d.normalized()
		var e := 880.0 + randf() * (2100.0 if t.rag or t.crawl else 980.0)
		strike(g, f, t, f.R.draws([["chest", 5], ["belly", 2], ["upperarm_L", 1.2], ["upperarm_R", 1.2], ["head", 1.2]]), e, d, d * 5.0 + Vector3(0, 2.6, 0), "fist")


static func _sweep(g, f, a: Dictionary) -> void:
	if a.t < a.W.wind + .04 or a.t > a.W.hit + .14:
		return
	var has := club(f)
	var o: Vector3 = f.P.forearm_R.tf * Vector3(0, .3, 0)
	var e0: Vector3 = hand(f)
	var u := (e0 - o).normalized()
	if has:
		o = e0
		u = along(f)
	var l: float = CLUB if has else o.distance_to(e0) + .25
	var p := _angle(a)
	var side: Vector3 = (f.fwd() * -sin(p) + f.right() * cos(p)) * -a.way # where it is going
	for t in _others(g, f):
		if a.hit_.has(t):
			continue
		var best := {}
		for n in t.P:
			var q = t.P[n]
			if q.b and not q.loose:
				var s := S.ray(q.b, o, u, l, .2 if has else .24)
				if s >= 0.0 and (best.is_empty() or s < best.s):
					best = {s = s, n = n}
		if best.is_empty():
			continue
		a.hit_.append(t)
		var e := (780.0 + randf() * 870.0) * (1.35 if has else 1.0)
		if best.n in ["head", "chest", "belly", "upperarm_L", "upperarm_R"]:
			best.n = f.R.draws([["chest", 5], ["upperarm_L" if a.way < 0.0 else "upperarm_R", 3], ["belly", 1.5], ["head", 1]])
		if strike(g, f, t, best.n, e, side, side * 6.5 + Vector3(0, 2.4, 0), "club" if has else "arm"):
			g.shake = maxf(g.shake, .2 if t == g.me else .05)
	# walls and machines do not stop it for long
	for m in g.mach.live.values():
		var b: S.Body = m.body
		if not b or b.held or a.hit_.has(m) or b.p.distance_to(f.pos()) > b.br + 4.5:
			continue
		var s := S.ray(b, o, u, l, .12)
		if s >= 0.0:
			a.hit_.append(m)
			var at := o + u * s
			if b.im > 0.0:
				g.sim.vpush(b, at - b.p, side * minf(b.m * 7.0, 900.0))
			g._hurt_part(m, 4600.0 if has else 2600.0, at, side, {k = "log", mat = "Oak"})
			g.noise(f, 30.0, .4)


static func _grab(g, f, a: Dictionary, dt: float) -> void:
	if not a.has("has"):
		if a.t < a.W.hit or a.has("did"):
			return
		a.did = true
		for t in _others(g, f):
			var d: Vector3 = (t.pos() - f.pos()) * Vector3(1, 0, 1)
			if t.rag or d.length() > 2.25 or f.fwd().dot(d.normalized()) < .7 or absf(t.y - f.y) > 1.2:
				continue
			a.has = t
			a.caught = a.t
			a.W.dur = a.t + 2.4
			a.free = 0.0
			f.holds = t
			t.limp(Vector3.ZERO)
			t.up = 9.0
			t.cry(3)
			f.cry(1)
			g.sfx.play("thump", 1.0, t.pos())
			if t == g.me:
				g.say("The troll has you.")
				g.hud.tip("Press Space again and again to break free")
				g.struggle = 0.0
			return
		return
	var t = a.has
	var c: S.Body = t.P.chest.b
	if not t.on or not c or f.flinch > .35 or t == g.me and g.struggle >= 1.0 or t.P.chest.loose:
		if t == g.me and g.struggle >= 1.0:
			g.say("You twist out of its hand.")
		_drop(f)
		a.t = maxf(a.t, a.W.dur - .3)
		a.erase("has")
		return
	if a.t < a.W.dur - .4:
		t.wake()
		t.up = 9.0 if not t.dead else 0.0
		var to := hand(f)
		c.v = ((to - c.p) * 13.0).limit_length(11.0) + Vector3(0, .24, 0)
		c.w *= .9
		var k := 1.0 - exp(-dt * 5.0)
		for n in t.P:
			var b: S.Body = t.P[n].b
			if b and b != c and b.im > 0.0 and not t.P[n].loose:
				b.v = b.v.lerp(c.v, k)
		if not a.has("crush") and a.t > a.caught + .95:
			a.crush = true
			t._hurts(14.0)
			t.hurt = minf(1.0, t.hurt + .1)
			t.cry(3)
			g.sfx.play("bone", .5, c.p)
			if t == g.me:
				g.me_hit(320.0)
	elif f.holds:
		f.holds = null
		var v: Vector3 = f.fwd() * 10.0 + Vector3(0, -.3, 0)
		for n in t.P:
			var b: S.Body = t.P[n].b
			if b and b.im > 0.0 and not t.P[n].loose:
				b.v = v + Vector3(randf() - .5, randf() - .5, randf() - .5)
		t.up = 1.7
		t.fell = true
		t.vmax = 0.0
		g.sfx.play("w_big", 1.0, f.pos() + Vector3(0, 2, 0))
		if t == g.me:
			g.say("It throws you away like a bone.")


static func _drop(f) -> void:
	if f.holds:
		f.holds.up = 1.2
		f.holds = null


static func _hurl(g, f, a: Dictionary) -> void:
	if a.t > .5 and not a.has("rock") and not a.has("did"):
		var b: S.Body = g.make_loose({k = "stone", size = randf_range(38.0, 47.0)}, hand(f) + Vector3(0, -.1, 0))
		b.held = true
		a.rock = b
		g.sfx.play("rock", .7, b.p, .8)
	if not a.has("rock"):
		return
	var b: S.Body = a.rock
	if b.gone:
		a.erase("rock")
		return
	if a.t < a.W.hit - .04:
		b.p = f.P.forearm_R.tf * Vector3(.08, -.72, 0)
		b.v = Vector3.ZERO
		return
	a.did = true
	a.erase("rock")
	b.held = false
	for n in f.P:
		if f.P[n].b:
			g.sim.let_part(b, f.P[n].b)
	var t = f.brain.get("prey") if f.brain.get("prey") else g.me
	var d: Vector3 = t.P.chest.tf.origin - b.p
	# a high slow arc, hardly more than it needs to get there: you see it coming
	var v := maxf(9.0, 1.06 * sqrt(g.R.GRAV * maxf(.1, d.y + d.length())))
	d += t.root.v * (d.length() / v) * .7
	var flat := maxf(.05, Vector2(d.x, d.z).length())
	var q: float = pow(v, 4) - g.R.GRAV * (g.R.GRAV * flat * flat + 2.0 * d.y * v * v)
	var ang := .7 if q < 0.0 else atan((v * v - sqrt(q)) / (g.R.GRAV * flat))
	b.v = Vector3(d.x, 0, d.z).normalized() * v * cos(ang) + Vector3(0, v * sin(ang), 0)
	b.w = Vector3(randf(), randf(), randf()) * 5.0
	b.thrown = 0.0 # marked as thrown, it would spare you: your own throws never hurt you
	b.rest()
	b.shy = 0.0
	g.sfx.play("w_big", .9, b.p)
