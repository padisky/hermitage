extends RefCounted
## Goblins. Small, but flesh and blood like men (kind is "man", `gob` is true). They come as a gang and are cowards: they creep up
## where you do not look, dart in, stab and are gone again. Meanwhile one of them saws through ropes and springs, or pulls gears and
## wheels off your machine.

const F := preload("res://scripts/fighter.gd")
const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const Ma := preload("res://scripts/machine.gd")
const Brain := preload("res://scripts/brain.gd")

const SIZE := .72 ## next to a man
## what they carry. The first of a gang always has a knife
const ARMS := [["knife", 12], ["hammer", 3], ["crowbar", 3], ["axe", 2]]
const SPOTS := [["belly", 3], ["chest", 3], ["thigh_L", 2], ["thigh_R", 2], ["shin_L", .6], ["shin_R", .6]]
## which of their own cries takes the place of a man's
const VOICE := {
	man_grunt = "gob_yip", man_whimper = "gob_whine", man_heave = "gob_yip", man_letgo = "gob_yip", man_gurgle = "man_gurgle",
	man_hurt = "gob_hurt", man_hurtbad = "gob_scream", man_scream = "gob_scream", man_fire = "gob_scream", man_limb = "gob_scream", man_dying = "gob_die",
}
const WIDE := 7.5 ## how far off they lie in wait, and how far off they dance about once the fight is on
const CLOSE := 4.4
const SLOTS := [0.0, .95, -.95, 1.8, -1.8]
## seconds until it is through. blade: with an edge, else with teeth and nails
const SAW := {Rope = {blade = 3.2, none = 7.0}, spring = {blade = 4.5, none = 6.5}}
const PULL := {crowbar = 2.6, hammer = 3.6, none = 5.2} ## and until a gear comes off
const HIGH := 1.3 ## nothing above this can be reached
const LEAP := 2.95 ## except what it can jump up to and hang from
const HANG := 1.4 ## then its feet are that far below its hands
const EASY := .72 ## and here it likes to work


## a small body: long arms, short legs, the head pushed forward
static func body() -> Dictionary:
	return {
		M = 34.2, shove = 420.0, blood = 2.4, fatal = 1.45, floor = .6, E = 250.0, D = .09, knock = .75, min = 16.0, tough = .035,
		hip = .555, spine = Vector3(0, .19, 0), neck = Vector3(.115, .331, 0), sh = Vector3(-.014, .295, .194), arm = .2, fore = .27,
		leg = Vector3(.02, .011, .097), thigh = .25, shin = .25, ankle = .072, wide = .115, size = SIZE,
		parts = {
			belly = ["", Vector3(0, .083, 0), Vector3(.1, .1, .12), 8.5], chest = ["belly", Vector3(0, .151, 0), Vector3(.1, .15, .14), 9.5],
			head = ["chest", Vector3(.104, .083, 0), Vector3(.1, .115, .085), 3.6], upperarm = ["chest", Vector3(0, -.1, 0), Vector3(.042, .11, .042), 1.1],
			forearm = ["upperarm", Vector3(0, -.135, 0), Vector3(.04, .15, .04), .9], thigh = ["belly", Vector3(0, -.12, 0), Vector3(.062, .14, .062), 2.9],
			shin = ["thigh", Vector3(0, -.125, 0), Vector3(.048, .14, .048), 1.4]},
	}


## what all goblins of a gang share: when the next ones jump you, and who works at what
static func new_gang() -> Dictionary:
	return {l = [], n = 0, cold = true, next = 2.0, wait = 0.0, jobs = {}, no = {}, seek = 1.0, laugh = 1.5}


static func join(f: F, gang: Dictionary, first: bool) -> void:
	f.brain = {rest = .5, gang = gang, slot = gang.l.size(), mode = "creep", t = 0.0, pain = 0.0}
	f.skill = clampf(randf_range(.25, .55) * f.g.foe_skill, 0.0, 1.0)
	f.str = randf_range(.6, .8)
	f.give_arm("knife" if first else R.draws(ARMS))
	gang.l.append(f)
	gang.n = gang.l.size()


# ---------------------------------------------------------------- thinking

static func _alive(f: F) -> bool:
	return f.on and not f.dead and not f.crip


## does he look its way? A goblin notices that
static func watched(by: F, f: F) -> bool:
	if by.rag or by.out > 0.0 or by.dead:
		return false
	var d := (f.pos() - by.pos()) * Vector3(1, 0, 1)
	var l := by.look * Vector3(1, 0, 1)
	return d.length() < 20.0 and l.length() > .01 and l.normalized().dot(d.normalized()) > .77


static func _to(f: F, mode: String, sec := 0.0) -> void:
	f.brain.mode = mode
	f.brain.t = sec
	f.brain.hit = false
	f.brain.stall = 0.0
	if mode != "work":
		f.job = {}
		f.brain.gang.jobs.erase(f)


static func scare(f: F, sec: float, from: F = null) -> void:
	var runs: bool = f.brain.mode == "flee"
	if runs and f.brain.t > sec:
		return
	_to(f, "flee", sec)
	f.brain.from = from
	f.act = {}
	if not runs:
		f.cry(0, "whimper")


static func think(f: F, you: F, dt: float, dist: float, all: Array) -> Vector3:
	var b := f.brain
	var g = f.g
	if not b.has("gang"):
		join(f, new_gang(), true)
		b = f.brain
	var gang: Dictionary = b.gang
	var l: Array = gang.l.filter(_alive)
	# one that is on its feet thinks for all
	if l.filter(func(o): return o.ready() and not o.crawl and o.blend <= 0.0).find(f) == 0:
		_plan(gang, l, g, you, dt)
	b.t -= dt
	f.st = minf(100.0, f.st + dt * 9.0)
	b.near = dist < 4.0 and b.mode in ["rush", "back"]
	# pain frightens it, and so does a troll
	var hurt: float = f.pain / f.grit()
	if hurt > b.pain + .12 and f.flinch <= 0.0:
		if randf() < .8:
			scare(f, randf_range(1.6, 3.0) + 5.0 * hurt)
		b.pain = hurt
	b.pain = minf(b.pain, maxf(hurt, b.pain - dt * .05))
	if f.arms() == 0:
		scare(f, 9.0)
	for t in all:
		if t.kind == "troll" and _alive(t) and t.pos().distance_to(f.pos()) < 8.0:
			scare(f, 2.5, t)
	var go := Vector3.ZERO
	if f.flinch > 0.0 or f.stun > 0.0:
		if b.mode == "work": # it lets go
			_to(f, "creep")
		f.duck = move_toward(f.duck, 0.0, dt * 3.0)
		return f.fwd() * -.5
	if you.dead and b.mode in ["rush", "back"]:
		_to(f, "creep")
	match b.mode:
		"rush":
			go = _rush(f, you, dt, dist)
		"back":
			f.duck = move_toward(f.duck, 0.0, dt * 4.0)
			_face(f, you, dt, 9.0)
			go = -_way(f, you) * (4.4 if dist < 6.0 else 1.5)
			if b.t <= 0.0:
				_to(f, "creep")
		"flee":
			var from: F = b.from if b.get("from") and _alive(b.from) else you
			var away := -_way(f, from)
			f.duck = move_toward(f.duck, 0.0, dt * 4.0)
			Brain._turn(f, atan2(-away.z, away.x), 9.0, dt)
			f.look = away
			go = away * 5.0
			if from == you and dist < 1.3 and b.get("stall", 0.0) > .35 and f.arms() > 0: # cornered, it bites back
				_to(f, "rush")
			elif b.t <= 0.0:
				_to(f, "creep")
		"work":
			go = _work(f, g, you, dist, dt)
		_:
			go = Brain._fetch(f, dist, dt)
			if go == Vector3.ZERO:
				go = _creep(f, g, you, gang, dt, dist)
	go *= f.weak * (1.0 - f.limpy) * (1.0 - .4 * f.hurt)
	go = Brain._route(f, go, dt)
	for o in all:
		if o != f and o.on and not o.rag:
			var q: Vector3 = (f.root.p - o.root.p) * Vector3(1, 0, 1)
			if q.length() < .75 and q.length() > .01:
				go += q.normalized() * (.75 - q.length()) * 6.0
	return go


static func _way(f: F, you: F) -> Vector3:
	var d := (you.pos() - f.pos()) * Vector3(1, 0, 1)
	return d.normalized() if d.length() > .01 else f.fwd()


static func _face(f: F, you: F, dt: float, rate: float) -> void:
	var d := _way(f, you)
	Brain._turn(f, atan2(-d.z, d.x), rate, dt)


## what the gang does next. One of them thinks for all
static func _plan(gang: Dictionary, l: Array, g, you: F, dt: float) -> void:
	if l.size() < gang.n: # one of them is dead: the others lose heart
		gang.n = l.size()
		for o: F in l:
			if randf() < .8:
				scare(o, randf_range(2.5, 5.0))
		gang.next = 3.0
	gang.laugh -= dt
	gang.next -= dt
	gang.seek -= dt
	gang.wait += dt
	var creep := l.filter(func(o): return o.brain.mode == "creep" and o.ready())
	if gang.laugh <= 0.0: # now and then one of them cannot keep quiet
		gang.laugh = randf_range(5.0, 11.0)
		if gang.cold and not creep.is_empty() and not you.dead:
			_laugh(creep.pick_random())
	if gang.seek <= 0.0:
		gang.seek = 1.1
		_hire(gang, l, creep, g, you)
		creep = creep.filter(func(o): return o.brain.mode == "creep")
	if gang.next > 0.0 or you.dead or creep.is_empty():
		return
	gang.next = .3
	var down: bool = you.rag or you.crawl or you.blend > 0.0
	var busy: bool = down or you.hold_r != null or you.act.has("W") or l.any(func(o): return o.brain.mode == "rush")
	var near := creep.filter(func(o): return o.pos().distance_to(you.pos()) < (WIDE + 2.0 if gang.cold else CLOSE + 2.5))
	var free := l.filter(func(o): return o.brain.mode != "work").size()
	var unseen := near.filter(func(o): return not watched(you, o))
	var go: bool = near.size() >= ceili(free * .7) and not unseen.is_empty() or gang.wait > 11.0 or busy and not gang.cold or down
	if near.is_empty() or not go or l.size() == 1 and unseen.is_empty() and gang.wait < 9.0:
		return
	# from behind first
	near.sort_custom(func(a, c): return _front(you, a) < _front(you, c))
	var n: int = near.size() if down else 1 if l.size() < 3 and not gang.cold else 2
	for o: F in near.slice(0, n):
		_to(o, "rush", 4.0)
	if gang.cold:
		gang.cold = false
		_laugh(near[0], "gob_screech")
	gang.wait = 0.0
	gang.next = randf_range(1.5, 3.0) * (1.6 if l.size() == 1 else 1.0)


static func _front(you: F, f: F) -> float:
	return (you.look * Vector3(1, 0, 1)).normalized().dot(-_way(f, you))


static func _laugh(f: F, k := "gob_giggle") -> void:
	if f.cry_t > f.sim.time or f.mute:
		return
	f.cry_l = 0.0
	f.cry_t = f.sim.time + f.g.sfx.voice(f, k, .55 if k == "gob_giggle" else .9, f.pitch)


## round you, to where you do not look
static func _creep(f: F, g, you: F, gang: Dictionary, dt: float, dist: float) -> Vector3:
	var b := f.brain
	if you.dead: # there is nothing left to do but to grin
		f.duck = move_toward(f.duck, .3, dt)
		return Vector3.ZERO
	var d := (f.pos() - you.pos()) * Vector3(1, 0, 1)
	var seen := watched(you, f)
	var cold: bool = gang.cold
	var r := WIDE if cold else CLOSE
	var has: float = atan2(-d.z, d.x)
	var l := you.look * Vector3(1, 0, 1)
	var off := angle_difference(has, atan2(-l.z, l.x) + PI + SLOTS[b.slot % SLOTS.size()])
	if cold and absf(off) > 1.0: # a wide bow while it is still in front of you
		r += 3.0
	var out := d.normalized()
	var round_ := Vector3(out.z, 0, -out.x) * signf(off) * minf(1.0, absf(off) * 2.0) # the way the angle grows
	var v := 4.0 if dist > 20.0 else 2.6 if dist > 11.0 else 1.7
	var low := .35 if dist > 20.0 else .8 if dist > 11.0 else 1.0
	if not cold:
		v = 3.7
		low = .3
		if dist > 14.0 and b.t <= 0.0: # it has lost you, or you ran: back to sneaking
			gang.cold = true
			gang.wait = 0.0
	elif seen and dist < 15.0: # caught in the open it stands as still as a stone. When you go on looking it slinks aside
		b.still = b.get("still", 0.0) + dt
		if b.still < 2.4:
			v = 0.0
		else:
			v = 2.4
			if dist < 5.0: # too late for hiding
				gang.wait += dt * 4.0
	else:
		b.still = maxf(0.0, b.get("still", 0.0) - dt)
	f.duck = move_toward(f.duck, low, dt * 2.5)
	_face(f, you, dt, 6.0)
	f.aim = you.P.belly.tf.origin
	if v == 0.0:
		return Vector3.ZERO
	return (round_ + out * clampf((r - dist) * .8, -1.0, 1.0)).limit_length(1.0) * v


## in, a stab or two, and out again
static func _rush(f: F, you: F, dt: float, dist: float) -> Vector3:
	var b := f.brain
	var a := f.act
	var reach: float = .74 + f.gun().len * .6
	f.duck = move_toward(f.duck, 0.0, dt * 5.0)
	_face(f, you, dt, 2.5 if a.has("W") and a.t > a.W.wind and a.t < a.W.hit else 10.0)
	var tp = you.P.get(b.get("spot", "belly"))
	f.aim = tp.tf.origin if tp and not tp.gone and not tp.loose else you.P.belly.tf.origin
	# it sees your blow coming and is gone, if it is quick
	var m := you.act
	if m.has("W") and m.t < m.W.hit and not is_same(b.get("seen"), m) and dist < m.W.get("len", 1.0) + 1.7 and _front(you, f) > .5:
		b.seen = m
		if randf() < .3 + .5 * f.skill and not (a.has("W") and a.t > a.W.wind):
			f.act = {}
			_to(f, "back", randf_range(.5, .9))
			return -_way(f, you) * 4.4
	if a.has("W"):
		if b.get("more", 0) > 0 and f.open() and dist < reach + .4:
			b.more -= 1
			_stab(f, you, true)
		return f.fwd() * (3.4 if dist > reach - .2 and a.t < a.W.hit else .4)
	if b.hit: # that is enough for now
		_to(f, "back", randf_range(.9, 1.6))
		return Vector3.ZERO
	if b.t <= 0.0 or absf(you.y - f.y) > 1.2:
		_to(f, "creep")
		return Vector3.ZERO
	if dist < reach + .3:
		b.hit = true
		b.more = int(randf() < .6) + int(you.rag or randf() < .25)
		_stab(f, you, false)
	return f.fwd() * (5.2 if dist > reach else 1.0)


static func _stab(f: F, you: F, follow: bool) -> void:
	Brain._blow(f, you, f.arm if f.arm != "" else "fist", follow, f.arm == "knife" and randf() < .65)
	f.act.feint = false
	f.brain.spot = R.draws(SPOTS)


# ---------------------------------------------------------------- sabotage

## who sneaks off to the machine. Somebody always stays to keep you busy, if there is somebody
static func _hire(gang: Dictionary, l: Array, creep: Array, g, you: F) -> void:
	for o in gang.jobs.keys():
		if not _alive(o) or o.brain.mode != "work":
			gang.jobs.erase(o)
	if creep.is_empty() or gang.jobs.size() >= maxi(1, l.size() - 1 if gang.cold or you.dead else 1):
		return
	# who has the right tool goes first
	creep.sort_custom(func(a, c): return a.arm == "knife" and c.arm != "knife")
	for o: F in creep:
		var j := _prize(o, g, you, gang)
		if j.is_empty():
			continue
		_to(o, "work")
		gang.jobs[o] = j.what
		o.brain.task = j
		o.brain.task_t = 0.0
		return


static func _edge(f: F) -> bool:
	return f.arm in ["knife", "axe", "sword"]


## a rope, a spring, a gear or a wheel nearby that it can reach. A rope under load is the nicest. Chains are too hard for it
static func _prize(f: F, g, you: F, gang: Dictionary) -> Dictionary:
	var best := {}
	var low := 32.0
	var skip := func(x) -> bool: return gang.jobs.values().has(x) or gang.no.get(x, -1.0) > g.sim.time
	for r: S.Rope in g.sim.ropes:
		if r.dead or r.open or not SAW.has(r.kind) or skip.call(r):
			continue
		for i in r.bodies.size() - 1:
			for u in [.5, .4, .6, .3, .7, .2, .8, .1, .9]:
				var p := r.bodies[i].to_w(r.locals[i]).lerp(r.bodies[i + 1].to_w(r.locals[i + 1]), u)
				var h: float = p.y - g.sim.ground_at(p.x, p.z)
				if h < .08 or h > LEAP or p.distance_to(you.pos()) < 4.0 and not you.dead:
					continue
				var far := p.distance_to(f.pos()) + (absf(h - EASY) * 5.0 if h < HIGH else 6.0 + h) - minf(6.0, r.f / 1500.0) - (4.0 if _edge(f) else 0.0)
				if far < low:
					low = far
					best = {what = r, i = i, u = u}
	for l: Ma.Live in g.mach.live.values():
		if l.p.k != "gear" or not l.body or l.body.held or skip.call(l) or not _joint(g, l.body):
			continue
		var p := _rim(g, l.body)
		if p == Vector3.INF or p.distance_to(you.pos()) < 4.0 and not you.dead:
			continue
		var far := p.distance_to(f.pos()) + (6.0 if p.y - g.sim.ground_at(p.x, p.z) > HIGH else 0.0) - (4.0 if f.arm in ["crowbar", "hammer"] else 0.0)
		if far < low:
			low = far
			best = {what = l}
	return best


static func _joint(g, b: S.Body) -> S.Joint:
	for j: S.Joint in g.sim.joints:
		if j.b == b and j.kind == "hinge" and not j.link and not j.dead:
			return j
	return null


## where hands get hold of a gear: as near as they can to where it is easy, at its lowest teeth when it hangs high
static func _rim(g, b: S.Body) -> Vector3:
	var h: float = b.p.y - g.sim.ground_at(b.p.x, b.p.z)
	var r := b.br * .75 * (1.0 - absf((b.q * Vector3.BACK).y))
	var to := clampf(EASY, h - r, h + r)
	return b.p + Vector3(0, to - h, 0) if to < LEAP else Vector3.INF


## the spot it works at right now, and which way the thing runs there. Nothing when there is nothing left to do
static func _spot(g, j: Dictionary) -> Array:
	if j.what is S.Rope:
		var r: S.Rope = j.what
		if r.dead or r.open or j.i > r.bodies.size() - 2:
			return []
		var a := r.bodies[j.i].to_w(r.locals[j.i])
		var b := r.bodies[j.i + 1].to_w(r.locals[j.i + 1])
		return [a.lerp(b, j.u), (b - a).normalized()]
	var l: Ma.Live = j.what
	if not g.mach.live.has(int(l.p.id)) or not l.body or l.body.gone or l.body.held or not _joint(g, l.body):
		return []
	var at := _rim(g, l.body)
	return [] if at == Vector3.INF else [at, Vector3.UP]


## where it can stand to get at that: on the ground, and with no wall in between
static func _stand(f: F, g, at: Vector3, own: S.Body) -> Vector3:
	var best := Vector3.INF
	var high: bool = at.y - g.sim.ground_at(at.x, at.z) > HIGH
	var near: Array = g.sim.bodies.filter(func(b): return not b.part and not b.held and not b.ghost and not b.gone and b != own and b.p.distance_to(at) < b.br + (3.0 if high else 1.3))
	var n := (own.q * Vector3.BACK * Vector3(1, 0, 1)).normalized() if own else Vector3.ZERO
	if high: # right below, with nothing in the way up
		for i in 9:
			var p: Vector3 = at + Vector3(cos(i * PI / 4), 0, sin(i * PI / 4)) * (.18 if i else 0.0)
			p.y = g.sim.ground_at(p.x, p.z)
			if not near.any(func(b): return S.ray(b, p + Vector3(0, .25, 0), Vector3.UP, at.y - p.y - .4, .14) >= 0.0):
				return p
		return best
	for r in [.4, .55] if not own else [.48, own.br + .28]: # in front of a gear, and only beside it when there is no room
		for i in 8:
			var d := Vector3(cos(i * PI / 4), 0, sin(i * PI / 4))
			if own and r < .5:
				if i > 5 or n == Vector3.ZERO:
					continue
				d = n.rotated(Vector3.UP, (i / 2 - 1) * .5) * (1 if i % 2 else -1)
			var p: Vector3 = at + d * r
			p.y = g.sim.ground_at(p.x, p.z)
			if absf(p.y - f.y) > .8 or near.any(func(b): return S.ray(b, p + Vector3(0, 1.0, 0), Vector3.DOWN, .75, .2) >= 0.0):
				continue
			var o := p + Vector3(0, .8, 0)
			var way := at - o
			if near.any(func(b): return S.ray(b, o, way.normalized(), maxf(.05, way.length() - .12)) >= 0.0):
				continue
			if best == Vector3.INF or p.distance_to(f.pos()) < best.distance_to(f.pos()):
				best = p
		if best != Vector3.INF:
			break
	return best


static func _work(f: F, g, you: F, dist: float, dt: float) -> Vector3:
	var b := f.brain
	var j: Dictionary = b.task
	var gang: Dictionary = b.gang
	var s := _spot(g, j)
	if s.is_empty(): # somebody else was quicker, or it broke
		_to(f, "creep")
		return Vector3.ZERO
	# caught at it
	if not you.dead and dist < 3.4 and watched(you, f) or dist < 1.6 and not you.dead:
		gang.no[j.what] = g.sim.time + 6.0
		scare(f, randf_range(1.5, 2.5))
		return Vector3.ZERO
	var at: Vector3 = s[0]
	var gear: bool = j.what is Ma.Live
	if gear and b.has("stand") and b.stand != Vector3.INF and not f.job.is_empty(): # from the side it reaches the teeth, not the middle
		var c: S.Body = j.what.body
		var off: Vector3 = (f.pos() - at) * Vector3(1, 0, 1)
		at += off.normalized() * clampf(off.length() - .42, 0.0, c.br)
	b.task_t += dt
	b.look_t = b.get("look_t", 0.0) - dt
	if b.look_t <= 0.0 or not b.has("stand") or not is_same(b.get("stand_for"), j):
		b.look_t = 1.0
		b.stand = _stand(f, g, at, j.what.body if gear else null)
		b.stand_for = j
	if b.stand == Vector3.INF or b.task_t > 16.0: # no way to get there
		gang.no[j.what] = g.sim.time + 30.0
		_to(f, "creep")
		return Vector3.ZERO
	var to: Vector3 = (b.stand - f.pos()) * Vector3(1, 0, 1)
	var l := to.length()
	var high: bool = at.y - g.sim.ground_at(at.x, at.z) > HIGH
	if high and f.job.has("leap") and not f.job.hang:
		if f.y >= at.y - HANG - .1:
			f.job.hang = true
			g.sfx.play("creak", .3, at, 1.3)
		elif f.ground: # it jumped short
			gang.no[j.what] = g.sim.time + 8.0
			_to(f, "creep")
		return Vector3.ZERO
	if l > (.1 if f.job.is_empty() else .3) and not f.job.has("leap"):
		f.job = {}
		f.duck = move_toward(f.duck, .8 if dist < 18.0 else .4, dt * 2.5)
		Brain._turn(f, atan2(-to.z, to.x), 7.0, dt)
		f.look = to
		return to.normalized() * minf(2.9, .35 + l * 2.5)
	if high and f.job.is_empty():
		if f.ground and f.duck < .2:
			f.vy = sqrt(2.0 * R.GRAV * maxf(.1, at.y - f.y - HANG + .1))
			f.ground = false
			f.job = {at = at, along = s[1], t = 0.0, gear = gear, leap = true, hang = false}
			f.cry(0)
		f.duck = move_toward(f.duck, 0.0, dt * 4.0)
		return Vector3.ZERO
	b.task_t = minf(b.task_t, 8.0)
	var d := (at - f.pos()) * Vector3(1, 0, 1)
	Brain._turn(f, atan2(-d.z, d.x), 8.0, dt)
	f.look = at - f.P.head.tf.origin
	f.aim = at
	f.duck = move_toward(f.duck, clampf((.8 - (at.y - f.y)) / .5, .15, 1.0), dt * 3.0)
	f.job.merge({at = at, along = s[1], t = f.job.get("t", 0.0) + dt, gear = gear}, true)
	f.hold_l = at + ((s[1] as Vector3) * .13 if not gear else f.right() * -.13 * f.hand_side + Vector3(0, .05, 0))
	b.noise = b.get("noise", 0.0) - dt
	if gear:
		_pull(f, g, j.what, at, dt)
	else:
		_saw(f, g, j.what, at, dt)
	return Vector3.ZERO


static func _saw(f: F, g, r: S.Rope, at: Vector3, dt: float) -> void:
	var b := f.brain
	r.dam += dt / (SAW[r.kind].blade if _edge(f) else SAW[r.kind].none) * (1.0 if f.arms() > 1 else .6)
	if b.noise <= 0.0:
		b.noise = .34
		g.sfx.play("saw" if r.kind == "Rope" else "file", .5, at, randf_range(.92, 1.08))
		g.fx.chips(at, 3, Color(.75, .68, .5) if r.kind == "Rope" else Color(1, .8, .4), 1.0, r.kind != "Rope")
	if r.dam < 1.0:
		return
	r.dead = true
	g.cut_rope(r)
	g.sfx.play("spring" if r.kind == "spring" else "snaprope", 1.1, at)
	g.say("A goblin has cut through the %s!" % r.kind.to_lower())
	_done(f)


static func _pull(f: F, g, l: Ma.Live, at: Vector3, dt: float) -> void:
	var b := f.brain
	l.prised += dt / PULL.get(f.arm, PULL.none) * (1.0 if f.arms() > 1 else .6)
	if b.noise <= 0.0:
		b.noise = .7
		g.sfx.play("creak", .6, at, randf_range(1.1, 1.3))
		if f.arm in ["hammer", "crowbar"]:
			g.sfx.play("clang", .25, at, randf_range(1.1, 1.3))
	if l.prised < 1.0:
		return
	var c := l.body
	var what := Ma.name_of(l.p)
	_joint(g, c).dead = true
	g.mach.come_off(c)
	c.v = (f.pos() - c.p).normalized() * Vector3(1.2, 0, 1.2) + Vector3(0, .8, 0)
	l.prised = 0.0
	g.sfx.play("snapwood", .8, at, 1.3)
	g.fx.chips(at, 8, Color(.6, .45, .28))
	g.say("A goblin has pulled the %s off!" % what)
	_done(f)


static func _done(f: F) -> void:
	_to(f, "back", .8)
	_laugh(f)


## the tool in its hand goes to and fro where it works
static func hands(f: F, at: Transform3D) -> Dictionary:
	var j := f.job
	var i := at.affine_inverse()
	var s := sin(j.t * (9.0 if j.gear else 15.0))
	var out: Vector3 = (f.P.chest.tf.origin - j.at) * Vector3(1, 0, 1)
	out = out.normalized() if out.length() > .05 else -f.fwd()
	var d: Vector3 # where the tool points, across the rope
	var L: float = f.gun().len if f.arm != "" else .1
	if j.gear: # it levers, up and down
		d = (-out + Vector3(0, .5 * s, 0)).normalized()
	else:
		d = (j.along as Vector3).cross(out).normalized()
		if d.dot(f.right()) * f.hand_side > 0.0: # from its own side across
			d = -d
		d = (d - out * .7).normalized()
	var h: Vector3 = j.at - d * (minf(L * .55, .3) + (0.0 if j.gear else s * .05)) - (Vector3.ZERO if j.gear else d * .02)
	return {H = F.mirror(i * h / SIZE, f.hand_side), d = F.mirror(i.basis * d, f.hand_side).normalized(), e = F.mirror(i.basis * (j.along if not j.gear else Vector3.UP), f.hand_side), go = false}
