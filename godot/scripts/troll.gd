extends RefCounted
## What the troll does with its hands: it slams, sweeps, grabs and throws people, and hurls boulders.
## Its arms and its club are real things with weight (Wi.Tool). The pose only says where its muscles want them. What they touch,
## how fast and how heavy they are there, decides everything. You can duck under a sweep, or hide behind a wall, until it breaks the wall.

const Ma := preload("res://scripts/machine.gd")
const S := preload("res://scripts/solver.gd")
const Mo := preload("res://scripts/models.gd")
const R := preload("res://scripts/rules.gd")
const Wi := preload("res://scripts/wield.gd")
const Heft := preload("res://scripts/heft.gd")
const MOVES := {
	slam = {wind = .85, hit = 1.3, dur = 2.3},
	sweep = {wind = .85, hit = 1.45, dur = 2.4},
	grab = {wind = .5, hit = .68, dur = 1.25},
	hurl = {wind = 1.25, hit = 1.42, dur = 2.1},
}
const CLUB := 1.9
const CLUB_KG := 115.0 ## oak of that size
const PAW_KG := 62.0 ## the forearm, the fist, and part of the upper arm
const MIGHT := 6200.0 ## how hard an arm pushes, in newton. Against 115 kg that is not much
const TWIST := 3000.0


static func start(f, k: String) -> void:
	f.start_blow(k, Vector3(0, 1, 0), MOVES[k].duplicate())
	f.act.way = 1.0 if randf() < .6 else -1.0
	if k == "sweep" and f.brain.get("prey"): # the bare arm reaches further backhand, the club misses who stands close that way
		var near: float = ((f.brain.prey.pos() - f.pos()) * Vector3(1, 0, 1)).length()
		if not club(f) and near > 1.7:
			f.act.way = -1.0
		elif club(f) and near < 1.8:
			f.act.way = 1.0
	f.act.off = randf_range(-.3, .3)
	f.act.at = f.brain.prey.pos() if f.brain.get("prey") else f.pos() + f.fwd() * 1.5
	# with the club for whoever stands far enough away. Who stands close gets the other fist
	var near_: float = ((f.act.at - f.pos()) * Vector3(1, 0, 1)).length()
	f.act.use = [-1, 1] if not club(f) else [-1] if near_ < 1.9 and f.arm_ok("L") else [1]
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
		# it steps into the blow
		return f.fwd() * 1.5 if f.act.has("W") and f.act.k in ["sweep", "slam"] and dist > (1.2 if _down(you) and not (club(f) and f.act.use.has(1)) else 2.5 if club(f) else 1.7) and f.act.t < f.act.W.hit else Vector3.ZERO
	turn.call(f, atan2(-d.z, d.x), 3.0, dt)
	var front: bool = f.fwd().dot(d.normalized()) > .75
	var far: float = 2.0 + (1.2 if club(f) else .25)
	var low: bool = you.rag or you.crawl # a sweep goes over whoever lies or crawls
	if f.arms() > 0 and b.rest <= 0.0 and front and not above:
		var k := ""
		if dist < 2.0:
			var l := [["slam", 3.0]]
			if not low and not f.crawl:
				l.append(["sweep", 3.5 if f.arm_ok("R") else 0.0])
				if b.grab_t <= 0.0 and f.arm_ok("R") and you.kind == "man":
					l.append(["grab", 3.5])
			k = f.R.draws(l)
		elif dist < far and not you.rag and f.arm_ok("R") and not f.crawl and (club(f) or not low):
			k = "slam" if low or club(f) and randf() < .35 else "sweep"
		if k != "":
			start(f, k)
			b.rest = .6 if k == "slam" else .9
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
static func torso(f, a: Dictionary) -> Vector2:
	match a.k:
		"sweep":
			var p := _angle(a)
			# the shoulders turn with the blow, and the weight of the club takes them further round
			var t: Wi.Tool = f.paws.get(1)
			if t and t.live:
				var x: Vector3 = t.q * Vector3.RIGHT if t.k == "club" else t.hand() - f.shoulder(1)
				p = lerpf(p, atan2(x.dot(f.right()), x.dot(f.fwd())), .5) if absf(p) < 2.5 else p
			return Vector2(clampf(-p * .62, -1.1, 1.1), .18) * (1.0 - smoothstep(a.W.dur - .5, a.W.dur, a.t))
		"grab":
			return Vector2(0, .38 * sin(PI * clampf(a.t / a.W.dur, 0, 1))) if not a.has("has") else Vector2(.25 * sin(a.t * 3.0), -.1)
		"hurl":
			return Vector2(-.5, -.25) * smoothstep(.3, a.W.wind, a.t) if a.t < a.W.wind else Vector2(.5, .35) * (1.0 - smoothstep(a.W.hit, a.W.dur, a.t))
	return Vector2.ZERO


## somebody who lies there gets it low
static func t_up(f) -> bool:
	var t = f.brain.get("prey")
	return not t or not t.rag and not t.crawl


static func _down(t) -> bool:
	return t.rag or t.crawl or t.blend > 0.0


## how deep it goes into its knees and its back, to reach what lies on the ground. Whoever is halfway up again gets it halfway down
static func bend(f, a: Dictionary) -> float:
	var back := 1.0 - smoothstep(a.W.dur - .6, a.W.dur, a.t)
	if a.k == "slam":
		var low := smoothstep(1.15, .4, a.at.y - f.y)
		# the club reaches the ground by itself, the fists need the whole back behind them
		return (.8 if a.use.has(1) and club(f) else DEEP) * low * back * (.5 * smoothstep(0.0, a.W.wind, a.t) + .5 * smoothstep(a.W.wind * .8, a.W.hit - .15, a.t))
	if a.k == "sweep" and not t_up(f):
		return .8 * smoothstep(0.0, a.W.wind, a.t) * back
	return 0.0


const DEEP := 1.15


## a sweep: the angle of the arm, to the right of straight ahead
static func _angle(a: Dictionary) -> float:
	var x := 0.0
	if a.t < a.W.wind:
		x = lerpf(.5, 1.9, smoothstep(0.0, a.W.wind * .85, a.t))
	else:
		x = lerpf(1.9, -1.5, pow(clampf((a.t - a.W.wind) / (a.W.hit + .15 - a.W.wind), 0.0, 1.0), 1.5))
		x = lerpf(x, .3, smoothstep(a.W.hit + .35, a.W.dur, a.t))
	return x * a.get("way", 1.0)


## where the hands go
static func hands(f, a: Dictionary, sh: Callable) -> Dictionary:
	var out := {}
	var fw: Vector3 = f.fwd()
	var rt: Vector3 = f.right()
	var back: float = 1.0 - smoothstep(a.W.dur - .35, a.W.dur, a.t)
	match a.k:
		"slam":
			var v := pow(clampf((a.t - a.W.wind) / (a.W.hit - a.W.wind), 0.0, 1.0), 1.5)
			var u := smoothstep(0.0, a.W.wind * .8, a.t)
			for k in a.use:
				var s: Vector3 = sh.call(k)
				# a little through him, and the two fists side by side
				var to: Vector3 = _goal(f, a) + (rt * k * .12 if a.use.size() > 1 else Vector3.ZERO) - Vector3(0, .1, 0) - s
				var flat := (to * Vector3(1, 0, 1)).normalized()
				var high: Vector3 = s + Vector3(0, 1.35, 0) - fw * .35 - rt * k * .3
				var low: Vector3 = s + to if not (k > 0 and club(f)) else s + flat * 1.25 + Vector3(0, clampf(to.y * .6, -1.1, -.3), 0)
				out[k] = ((s + Vector3(0, -1.55, 0) + fw * .1).lerp(high, u) + (fw * 1.1 + rt * k * .2) * sin(PI * u)).lerp(s + (low - s).limit_length(1.72), v) + (fw * .5) * sin(PI * v)
		"sweep":
			var p := _angle(a)
			var s: Vector3 = sh.call(1)
			var d := fw * cos(p) + rt * sin(p)
			out[1] = Vector3(s.x, f.y + lerpf(1.9, 1.62 if t_up(f) else .75, smoothstep(a.W.wind * .6, a.W.wind + .1, a.t)), s.z) + d * 1.22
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
			out[1] = (s + Vector3(0, -1.0, 0)).lerp(low, u).lerp(high, w).lerp(s + fw * 1.5 + Vector3(0, .25, 0), v) + (fw * .9 + rt * .3) * sin(PI * w)
	if back < 1.0:
		for k in out:
			var s: Vector3 = sh.call(k)
			out[k] = out[k].lerp(s + Vector3(0, -1.55, 0) + fw * .1, 1.0 - back)
	return out


## the spot a slam is meant for. He chooses it while he lifts his arms, then it is too late to change it.
## Only whoever lies there, or is just getting up, he still follows a little
static func _goal(f, a: Dictionary) -> Vector3:
	var t = f.brain.get("prey")
	if t and t.pos().distance_to(f.pos()) < 5.0:
		var low := _down(t)
		var to: Vector3 = t.P.chest.tf.origin + f.right() * a.off * (.3 if low else 1.0)
		if a.t < a.W.wind * .7:
			a.at = to
		elif low and a.t < a.W.hit - .1:
			a.at = a.at.move_toward(to, 3.0 * maxf(0.0, a.t - a.get("seen", a.t)))
		a.seen = a.t
	return a.at


## which way the club points
static func along(f) -> Vector3:
	var a: Dictionary = f.act
	if a.has("W") and a.k == "sweep" and a.t < a.W.dur - .4:
		var p := _angle(a)
		if a.way < 0.0: # backhand the wrist leads, so that the far end of the club lands and not the part near the hand
			p += LEAD * smoothstep(a.W.wind * .8, a.W.wind + .15, a.t) * (1.0 - smoothstep(a.W.hit, a.W.hit + .4, a.t))
		return (f.fwd() * cos(p) + f.right() * sin(p) + Vector3(0, -.1 if t_up(f) else -.2, 0)).normalized()
	if a.has("W") and a.k == "slam" and a.use.has(1) and a.t < a.W.dur - .4:
		var to: Vector3 = _goal(f, a) - f.P.forearm_R.tf * GRIP
		var low := atan2(to.y, Vector2(to.x, to.z).length())
		var e := lerpf(2.2, low, pow(clampf((a.t - a.W.wind) / (a.W.hit - a.W.wind), 0.0, 1.0), 1.5))
		e = lerpf(.3, e, smoothstep(0.0, a.W.wind * .7, a.t))
		return ((to * Vector3(1, 0, 1)).normalized() * cos(e) + Vector3(0, sin(e), 0)).normalized()
	return f.P.forearm_R.tf.basis * (Quaternion(Vector3.BACK, PI + 1.15) * Vector3.UP)


const GRIP := Vector3(0, -.47, 0) ## where the arm ends, seen from the forearm


# ---------------------------------------------------------------- its arms, with their weight

## what it strikes with right now
static func tools(f) -> Array:
	var l := []
	for k in [1, -1]:
		var s := "R" if k > 0 else "L"
		if f.rag or f.crawl or f.dead or not f.arm_ok(s) or f.P["forearm_" + s].gone or (f.act.has("W") and f.act.k in ["grab", "hurl"]):
			f.paws.erase(k)
			continue
		var has: bool = k > 0 and club(f)
		var t: Wi.Tool = f.paws.get(k)
		if not t or (t.k == "club") != has:
			t = Wi.Tool.new()
			t.who = f
			t.side = k
			t.heavy = true
			t.k = "club" if has else "paw"
			t.length = CLUB if has else .25
			t.m = PAW_KG * .5 + (CLUB_KG if has else PAW_KG * .5)
			t.com = CLUB_KG * 1.1 / t.m if has else 0.0
			t.i = 85.0 if has else 6.0
			f.paws[k] = t
		var fo: Transform3D = f.P["forearm_" + s].tf
		var x: Vector3 = along(f) if has else -fo.basis.y.normalized()
		var q := t.to_q if t.live else Quaternion.IDENTITY
		if t.live and f.act.has("W") and f.act.get("use", []).has(k) or f.act.get("k", "") == "sweep" and k > 0:
			# the body waits for the weight: it cannot run ahead of the club it swings
			var lag: float = maxf((t.q * Vector3.RIGHT).angle_to(x), t.hand().distance_to(fo * GRIP) * .9)
			f.act.sp = clampf(1.35 - lag, .25, 1.0)
		t.want = Transform3D(Basis((Quaternion(q * Vector3.RIGHT, x) * q).normalized()), fo * GRIP)
		var w: float = f.weak * pow(f.str, .8) * (.4 if f.stun > 0.0 else 1.0)
		if f.act.has("W") and f.act.k in ["sweep", "slam"] and (f.act.t < f.act.W.wind * .9 or f.act.t > f.act.W.hit + .4):
			w *= .7 # it heaves the weight up and back, all its strength goes into the blow
		t.force = MIGHT * w
		t.torque = TWIST * w
		l.append(t)
	return l


## the arms go where their weight really took them
static func follow(f) -> void:
	for k in f.paws:
		var t: Wi.Tool = f.paws[k]
		if t.live:
			f._reach(k, t.hand(), f.P.chest.tf.basis)
	if f.club:
		f.club.visible = not (f.act.has("W") and f.act.k in ["grab", "hurl"])
		var t: Wi.Tool = f.paws.get(1)
		var fo: Transform3D = f.P.forearm_R.tf
		if t and t.live and t.k == "club":
			f.club.transform = fo.affine_inverse() * Transform3D(Basis(t.q * Quaternion(Vector3.BACK, -PI / 2)), fo * Vector3(0, -.58, 0))


static func hand(f) -> Vector3:
	return f.P.forearm_R.tf * Vector3(0, -.58, 0)


## where its hand can be, seen from the breast, its own side +z. An arm passes in front of the trunk, never through it,
## and goes behind it only a little. Above the shoulder it is free
static func _room(h: Vector3) -> Vector3:
	var least := lerpf(.78, -.35, smoothstep(.4, .9, h.z))
	h = Vector3(maxf(h.x, lerpf(least, -.6, smoothstep(.5, .9, h.y))), h.y, maxf(h.z, -.45))
	# never close to its own shoulder: there the elbow would flip from one side to the other. It goes round in front
	var d := h - SHOULDER
	var l := d.length()
	return h if l > NEAR else SHOULDER + (d + Vector3(1.0, 0, .2) * (NEAR - l)).normalized() * NEAR


const SHOULDER := Vector3(.03, .3, .82) ## seen from the middle of the breast
const NEAR := .85


const LEAD := .5
const ACROSS := -1.5 ## how far round the club points, seen from the breast: across it, and behind its own side
const BEHIND := 2.2


## the shoulder and the wrist stop the arm and the club where a real one would. c: the breast right now
static func bounds(t: Wi.Tool, c: Transform3D) -> void:
	var f = t.who
	var was := t.hand()
	var off: Vector3 = c * (f.mirror(_room(f.mirror(c.affine_inverse() * was, t.side)), t.side) as Vector3) - was
	if off.length_squared() > 1e-8:
		t.p += off
		var n := off.normalized()
		t.v -= n * minf(0.0, (t.v - f.root.v).dot(n))
	if t.k != "club":
		return
	var x: Vector3 = f.mirror(c.basis.inverse() * (t.q * Vector3.RIGHT), t.side)
	var flat := Vector2(x.x, x.z)
	if flat.length() < .45: # it points up or down
		return
	var a := flat.angle()
	if a > ACROSS and a < BEHIND:
		return
	var over := angle_difference(a, ACROSS if absf(angle_difference(a, ACROSS)) < absf(angle_difference(a, BEHIND)) else BEHIND)
	var h := t.hand()
	var up: Vector3 = c.basis.y.normalized()
	t.q = (Quaternion(up, -over * t.side) * t.q).normalized()
	t.p = h + t.q * Vector3(t.com, 0, 0)
	var spin := t.w.dot(up)
	if spin * over * t.side > 0.0: # it was still turning further
		t.w -= up * spin


## who and what is near enough
static func reach_of(g, a: Wi.Tool) -> Array:
	var f = a.who
	var far: float = a.length + 2.6
	var l := [_others(g, f), [], [], g.Scraps.near(g, f.pos(), far) if f.act.has("W") else []]
	for m in g.mach.live.values():
		var b: S.Body = m.body
		if b and not b.held and b.p.distance_to(f.pos()) < Ma.span(m) + far + 1.0:
			l[1].append(m)
	for t in g.land.around(f.pos()):
		if Vector2(t.x - f.root.p.x, t.y - f.root.p.z).length() < far + t.z:
			l[2].append(t)
	return l


static func _others(g, f) -> Array:
	return (g.foes + [g.me]).filter(func(t): return t != f and t.on and t.kind != "troll" and t != f.holds and t.pos().distance_to(f.pos()) < 6.0)


## a small part of a moment: what do the club, the fist and the forearm run into?
static func touch(g, a: Wi.Tool, near: Array) -> void:
	var f = a.who
	var x: Vector3 = a.q * Vector3.RIGHT
	var h := a.hand()
	var s := "R" if a.side > 0 else "L"
	var elbow: Vector3 = f.P["forearm_" + s].tf * Vector3(0, .35, 0)
	var arm: Vector3 = (h - elbow).normalized()
	var swings: bool = f.act.has("W") and f.act.k in ["sweep", "slam"] and f.act.t > f.act.W.wind * .8 and f.act.t < f.act.W.hit + .4
	var segs := [[elbow, arm, h.distance_to(elbow) + .2, .2, "fist" if swings and f.act.k == "slam" else "arm"]]
	if a.k == "club":
		segs.push_front([h, x, CLUB, .17, "club"])
	for q in segs:
		var o: Vector3 = q[0]
		var u: Vector3 = q[1]
		var l: float = q[2]
		for t in near[0]:
			if a.rang.get(t, -9.0) > g.sim.time - .8:
				continue
			var best := {}
			for n in t.P:
				var p = t.P[n]
				if p.b and not p.loose and not p.gone:
					var k := S.ray(p.b, o, u, l, q[3])
					if k >= 0.0:
						# the spot where the middle of this part is closest
						k = clampf((p.b.p - o).dot(u), k, l)
						var d: float = (o + u * k).distance_to(p.b.p)
						if best.is_empty() or d < best.d:
							best = {s = k, d = d, p = p}
			if best.is_empty():
				continue
			var at: Vector3 = o + u * best.s
			var v: Vector3 = _speed(a, q[4], at, h, elbow) - (t.root.v if not t.rag else best.p.b.v)
			var n: Vector3 = (best.p.b.p - at).normalized()
			var vn: float = v.length() * clampf(v.normalized().dot(n) * .5 + .6, 0.0, 1.0)
			if v.dot(n) <= 0.0 or vn < 2.4:
				continue
			if not swings: # no blow is meant: it only shoves him aside
				a.rang[t] = g.sim.time - .6 # the blow itself may still follow
				a.push(at if q[4] == "club" else h, -v * 20.0)
				t.carry((v * Vector3(1, 0, 1)).limit_length(.9) * t.C.M, at, t.rag)
				continue
			a.rang[t] = g.sim.time
			var m: float = 1.0 / a.give(at, v.normalized()) if q[4] == "club" else PAW_KG
			var j := strike(g, f, t, best.p, at, v.normalized(), vn, m, q[4])
			a.push(at if q[4] == "club" else h, -v.normalized() * j)
			g.shake = maxf(g.shake, minf(.3, vn * .025) if t == g.me else .05)
		# what was torn off somebody and lies under the blow
		for p in near[3]:
			if not swings or not p.b or a.rang.get(p, -9.0) > g.sim.time - .8:
				continue
			var k := S.ray(p.b, o, u, l, q[3])
			if k < 0.0:
				continue
			var at: Vector3 = o + u * k
			var v: Vector3 = _speed(a, q[4], at, h, elbow) - p.b.v
			var d := v.normalized()
			if v.length() < 2.4 or d.dot((p.b.p - at).normalized()) <= 0.0:
				continue
			a.rang[p] = g.sim.time
			var mm: float = 1.0 / a.give(at, d) if q[4] == "club" else PAW_KG
			g.Scraps.hit(p, {k = "limb", name = "troll's " + q[4]}, p.b.p - d * .1, d, mm, v.length(), {R = .16, sharp = 0.0, hard = .5, blunt = 1.0, M = g.Scraps.behind(p), tough = p.who.tough})
			if p.b:
				g.sim.vpush(p.b, Vector3.ZERO, (d * Wi.passes(mm, p.m, v.length())).limit_length(p.m * 9.0))
		# walls and machines take the same blow, and stop it when they hold
		for m in near[1]:
			var b: S.Body = m.body
			if not is_instance_valid(b) or b.gone or a.rang.get(m, -9.0) > g.sim.time - .5:
				continue
			var met := Ma.hit(m, o, u, l, q[3] * .6)
			var k: float = met[0]
			if k < 0.0:
				continue
			b = met[1]
			var at: Vector3 = o + u * k
			var v: Vector3 = _speed(a, q[4], at, h, elbow) - b.vel_at(at - b.p)
			var vn := v.length()
			if vn < 2.0 or not swings and vn < 4.5:
				continue
			a.rang[m] = g.sim.time
			var d := v.normalized()
			var mm: float = 1.0 / a.give(at, d) if q[4] == "club" else PAW_KG
			var behind: Heft.Behind = Heft.at(g.sim, b, at, d, vn)
			var big := behind.kg
			var e := .5 * mm * big / (mm + big) * vn * vn
			var j := Wi.passes(mm, big, vn)
			if b.im > 0.0 and b.sub and Ma.Iron.is_(m.p):
				Ma.Iron.shove(g.mach, m, b, at, d, e)
			elif b.im > 0.0:
				behind.knock(g.sim, b, at, mm, vn)
			g.noise(f, 30.0, .4)
			if g._hurt_part(m, e, at, d, {k = "log", mat = "Oak"}) == "broke": # only what it took to break it is gone
				j *= clampf(g.mach.took / maxf(1.0, e), .1, 1.0)
				for o_ in g.mach.heirs:
					a.rang[o_] = g.sim.time
			a.push(at if q[4] == "club" else h, -d * j)
		# a tree stands
		for t in near[2]:
			if a.rang.get(t, -9.0) > g.sim.time - .5:
				continue
			var c := Vector2(t.x, t.y)
			var p0 := Vector2(o.x, o.z)
			var p1 := Vector2(o.x + u.x * l, o.z + u.z * l)
			var w := Geometry2D.get_closest_point_to_segment(c, p0, p1)
			if w.distance_to(c) > t.z + q[3] * .6:
				continue
			var at: Vector3 = o + u * (w.distance_to(p0) / maxf(.01, p1.distance_to(p0)) * l)
			var v := _speed(a, q[4], at, h, elbow)
			var n := Vector3(c.x - w.x, 0, c.y - w.y).normalized()
			var vn := v.dot(n)
			if vn <= 0.0 or at.y > f.y + 6.0:
				continue
			var mm: float = 1.0 / a.give(at, n) if q[4] == "club" else PAW_KG
			a.push(at if q[4] == "club" else h, -n * vn * mm * 1.15)
			if vn > 2.5:
				a.rang[t] = g.sim.time
				g.sfx.play("woodhit", minf(1.3, vn * .12), at, .7)
				g.fx.chips(at, 14, Color(.4, .3, .2), 3.0)
				g.noise(f, 30.0, .4)
	# the ground
	var e: Vector3 = a.tip() if a.k == "club" else h
	var deep: float = g.sim.ground_at(e.x, e.z) + .2 - e.y
	if deep > 0.0:
		var v := a.at(e)
		if v.y < 0.0:
			a.push(e, Vector3(0, -v.y * 1.1 / a.give(e, Vector3.UP), 0))
		if v.y < -3.0 and a.rang.get("ground", -9.0) < g.sim.time - .5:
			a.rang["ground"] = g.sim.time
			g.sfx.play("bigstep", minf(1.2, -v.y * .12), e)
			g.noise(f, 30.0, .4)
			if g.me.pos().distance_to(e) < 12.0:
				g.shake = maxf(g.shake, minf(.2, -v.y * .02))


## how fast this spot of the club or the arm goes. The forearm turns round the shoulder
static func _speed(a: Wi.Tool, what: String, at: Vector3, h: Vector3, elbow: Vector3) -> Vector3:
	if what == "club":
		return a.at(at)
	return a.at(h) * lerpf(.5, 1.0, clampf(at.distance_to(elbow) / maxf(.1, h.distance_to(elbow)), 0.0, 1.0))


## the club or the fist has reached somebody. d: which way it goes, v: how fast, m: how much weight is behind that spot.
## Gives back the push that went into him
static func strike(g, f, t, p, pt: Vector3, d: Vector3, v: float, m: float, what: String) -> float:
	var was: bool = t.rag
	var low: bool = was or t.crawl
	# what comes down from above presses him against the ground, and that does not give way
	var M: float = 1.0 / lerpf(1.0 / t.behind(p), 1.0 / t.behind(p, Vector3.DOWN, m), smoothstep(.45, .95, -d.y))
	var j := Wi.passes(m, t.C.M, v, MIGHT * f.weak, .03)
	var by := {k = "limb", name = "troll's " + what}
	var hit := func(q, part_of: float, push: Vector3) -> void:
		if not q.b or q.gone or q.loose:
			return
		var spot: Vector3 = q.b.p - d * .1
		if q == p:
			spot = q.b.p + (pt - q.b.p).limit_length(.12)
		var u := v * sqrt(part_of)
		var h: Dictionary = t.strike_at(q, spot, {R = .16, sharp = 0.0, hard = .5, blunt = 1.0, M = M, tough = t.tough}, m, u, 0.0)
		h.edged = false
		t.land(q, null, by, spot, d, m, u, h, {by_hand = true, melee = true, j = push})
	var left := 1.0
	var faces: bool = t.fwd().dot(((f.pos() - t.pos()) * Vector3(1, 0, 1)).normalized()) > .35
	var held: bool = not t.guard.is_empty() and faces
	var e := .5 * m * M / (m + M) * v * v
	var mine: bool = t == g.me
	if held and (p.n == "head" or p.n.contains("arm")) and not low: # what he holds up is in front of his head
		p = t.P.chest
	if not low and (held or t.covered(t.pos() - d * 1.1 + Vector3(0, 1.6, 0), p.tf.origin, .2)):
		# something is in between. It takes its share of the blow, the push goes through it all the same
		var main := "R" if t.hand_side > 0 else "L"
		var other := "L" if t.hand_side > 0 else "R"
		if not t.shd.is_empty() and t.arm_ok(other):
			left = .07
			t.soak(e, {k = "log", mat = "Oak"}, {parry = false, shield = true, up = held}, pt)
			hit.call(t.P["forearm_" + other], .05, d * j)
		elif t.arm != "":
			left = .6
			t.soak(e * .5, {k = "log", mat = "Oak"}, {parry = false, shield = false, up = held}, pt)
			hit.call(t.P["forearm_" + main], .08, d * j)
			if t.arm != "" and e > 250.0: # nobody holds on to it
				var w: S.Body = t.disarm()
				if w:
					w.v = d * minf(12.0, v) * .8 + Vector3(0, 2.0, 0)
		elif held: # bare arms before the face
			left = .55
			t.st = maxf(0.0, t.st - 40.0)
			for s in [main, other]:
				hit.call(t.P["forearm_" + s], .37, d * j)
	if not t.dead or was:
		hit.call(p, left, d * j)
	g.sfx.play("thump", minf(1.3, .3 + v * .08), pt, .7)
	t.carry(d * j, pt, was)
	if not t.dead and t.rag:
		t.up = maxf(t.up, 1.5)
		if mine and not was:
			g.say("The troll's %s %s" % [what, "throws you through the air." if j / t.C.M > 4.0 else "sweeps you off your feet."])
	g.Mind.struck(t, f, g)
	return j


## every moment: what it has in its hands
static func hits(g, f, dt: float) -> void:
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
		"grab":
			_grab(g, f, a, dt)
		"hurl":
			_hurl(g, f, a)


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
