extends RefCounted
## What somebody knows, and what he makes of it. He sees, hears, calls the others, fights, and runs or begs when it goes badly.
## Only for those who live somewhere. Whoever you call yourself knows about you from the start.

const F := preload("res://scripts/fighter.gd")
const S := preload("res://scripts/solver.gd")
const Brain := preload("res://scripts/brain.gd")
const Camp := preload("res://scripts/camp.gd")
## how much he can take before he has had enough
const NERVE := {bones = 99.0, vagrant = .5, raider = .8, soldier = 1.15, knight = 1.6, king = 99.0, troll = 1.9}


static func alive(f: F) -> bool:
	return f.on and not f.dead and not f.crip


static func enemy(a: F, b: F) -> bool:
	return a != b and a.side() != b.side()


## whom somebody fights who was called and lives nowhere. The troll, the dead and goblins take whoever is nearest. Men come for you, until one of those is too close or hits them
static func _target(f: F, g) -> F:
	var b := f.brain
	var was: F = b.get("prey")
	var best: F = g.me
	if f.kind == "troll" or f.bony or f.gob:
		var l := 1e9
		for t: F in [g.me] + g.foes:
			if enemy(f, t) and alive(t) and not (f.gob and t.kind == "troll"): # no goblin is that brave
				var d := t.pos().distance_to(f.pos()) * (.7 if t == was else 1.0)
				if d < l:
					l = d
					best = t
	elif was and not was.me and enemy(f, was) and alive(was):
		best = was
	else:
		for t: F in g.foes:
			if enemy(f, t) and alive(t) and t.pos().distance_to(f.pos()) < minf(7.0, g.me.pos().distance_to(f.pos())):
				best = t
	b.prey = best
	return best


static func think(f: F, g, dt: float) -> Vector3:
	var b := f.brain
	if not b.has("home"):
		return Brain.think(f, _target(f, g), dt, g.foes)
	if not alive(f):
		return Vector3.ZERO
	b.t = b.get("t", randf() * .2) - dt
	if b.t <= 0.0:
		_look(f, g, .2)
		b.t += .2
	_listen(f, g)
	var prey: F = b.get("prey")
	if prey and (not alive(prey) or not prey.on):
		b.prey = null
		prey = null
		b.mood = "wary" if b.mood == "fight" else b.mood
		b.wary_t = 6.0
	b.hurry = b.mood in ["fight", "flee"]
	match b.mood:
		"fight":
			if prey:
				_fear(f, g, prey, dt)
				if b.mood != "fight":
					return Vector3.ZERO
				return _hunt(f, g, prey, dt)
			b.mood = "wary"
		"flee":
			return _flee(f, g, prey, dt)
		"beg":
			return _beg(f, g, prey, dt)
		"douse":
			return _douse(f, g, dt)
		"wary":
			return _search(f, g, dt)
	return _calm(f, g, dt)


# ---------------------------------------------------------------- senses

## how much of somebody can be seen from there, 0 to 1. Looks for his head, both shoulders and his belly.
## Hills hide him, and so does everything that is built, whether it stands fast or rolls
static func shown(g, a: Vector3, t: F) -> float:
	var c: Transform3D = t.P.chest.tf
	var mid := c.origin
	var d := mid - a
	var l := d.length()
	if l < .8:
		return 1.0
	d /= l
	var near: Array[S.Body] = []
	for w: S.Body in g.sim.bodies:
		if w.part or w.held or w.ghost or w.gone or w.br < .35:
			continue
		var u := (w.p - a).dot(d)
		if u > -w.br and u < l + w.br and (w.p - a - d * u).length() < w.br + .6:
			near.append(w)
	var n := 0
	for p: Vector3 in [t.P.head.tf.origin, c * Vector3(0, .1, .2 * t.C.size), c * Vector3(0, .1, -.2 * t.C.size), t.P.belly.tf.origin]:
		var e := p - a
		var far := e.length()
		e /= far
		if not near.any(func(w): return S.ray(w, a, e, far) >= 0.0) and not _hill(g, a, e, far):
			n += 1
	return [0.0, .35, .6, .85, 1.0][n]


## does the ground rise in between?
static func _hill(g, a: Vector3, d: Vector3, far: float) -> bool:
	if not g.sim.hills:
		return false
	var s := 1.0
	while s < far - .5:
		var p := a + d * s
		if g.sim.ground_at(p.x, p.z) > p.y:
			return true
		s += .8
	return false


## how well he sees somebody, 0 to about 3
static func sees(f: F, t: F, g) -> float:
	var d := t.pos() - f.pos()
	var far := d.length()
	var n: Dictionary = g.look.now
	var dark: bool = g.look.hour() in ["Night", "Eclipse"]
	var most: float = 30.0 * (.5 if dark else 1.0) * (1.0 - .4 * n.get("mist", 0.0)) * (1.0 - .55 * t.duck)
	if t.me and dark and g.look.set_.lamp:
		most *= 2.0
	if g.fires.any(func(x): return x.distance_to(t.pos()) < 7.0) or g.fire.bright(t.pos()):
		most = maxf(most, 26.0 * (1.0 - .55 * t.duck))
	if f.brain.mood == "fight":
		most *= 1.5
	if far > most or f.brain.get("sleeps", false):
		return 0.0
	var l := f.look * Vector3(1, 0, 1)
	var c := l.normalized().dot((d * Vector3(1, 0, 1)).normalized()) if far > .3 and l.length() > .1 else 1.0
	if c < (.2 if f.brain.mood == "calm" else -.2) and far > (1.1 if t.duck > .5 else 2.2):
		return 0.0
	var a: Vector3 = f.P.head.tf.origin
	var o: Vector3 = t.P.chest.tf.origin
	var much := shown(g, a, t)
	if much == 0.0:
		return 0.0
	# trees hide you, the more the lower you are
	var hid := 1.0
	for u in [.3, .6, .9]:
		for tr in g.land.around(a.lerp(o, u)):
			var p := Geometry2D.get_closest_point_to_segment(Vector2(tr.x, tr.y), Vector2(a.x, a.z), Vector2(o.x, o.z))
			if p.distance_to(Vector2(tr.x, tr.y)) < tr.z + .15:
				hid *= .6
	return hid * much * (.35 + 2.4 * pow(1.0 - far / most, 1.3)) * (.6 + .4 * smoothstep(.2, .8, c)) * (1.0 if t.root.v.length() > .5 else .7)


static func _look(f: F, g, dt: float) -> void:
	var b := f.brain
	var best: F = null
	var much := 0.0
	if f.kind == "man" and b.mood in ["calm", "wary"] and not f.crawl and not g.fire.burning.is_empty():
		var at = g.fire.seen_from(f.pos(), 8.0 if b.get("sleeps", false) else 34.0)
		if at != null:
			b.mood = "douse"
			b.sleeps = false
			b.fire_at = at
			b.rest = .4 + randf() * .9 # it takes a moment
			f.cry(1)
			if at.distance_to(g.me.pos()) < 40.0:
				f.say("%s sees the fire and shouts." % f.title)
	for t: F in [g.me] + g.foes:
		if not t or not enemy(f, t) or not alive(t) or t.brain.get("mood", "") == "beg" and f.kind == "man" or not t.brain.has("home") and not t.me and f.kind == t.kind:
			continue
		if f.pos().distance_to(t.pos()) > 46.0:
			continue
		var s := sees(f, t, g) * (.55 if b.mood == "douse" else 1.0) # he has eyes only for the fire
		if t == b.get("prey"):
			s *= 1.3 # he stays with the one he has
		if s > much:
			much = s
			best = t
	if best:
		b.know = minf(1.5, b.know + dt * much * (1.0 if b.mood == "calm" else 2.2))
		b.seen_at = best.pos()
		b.lost_t = 0.0
		if b.know >= 1.0 and b.mood in ["calm", "wary", "douse"]:
			alarm(f, g, best)
		elif b.mood == "fight" and best != b.prey and (best.pos().distance_to(f.pos()) < 4.0 or f.kind == "troll" and best.pos().distance_to(f.pos()) * 1.5 < b.prey.pos().distance_to(f.pos())):
			b.prey = best
		elif b.know > .45 and b.mood == "calm":
			_wonder(f, g, best.pos())
	else:
		b.lost_t += dt
		if b.mood == "calm":
			b.know = maxf(0.0, b.know - dt * .1)


static func _listen(f: F, g) -> void:
	var b := f.brain
	if b.has("heard") and b.heard.t < g.sim.time:
		# the others need a moment until they have understood the call
		var h: Dictionary = b.heard
		b.erase("heard")
		if b.mood in ["calm", "wary", "douse"] and h.prey and alive(h.prey):
			alarm(f, g, h.prey, false)
	for n in g.heard:
		if n.who == f or b.mood in ["flee", "beg"]:
			continue
		var d: float = n.at.distance_to(f.pos())
		if d > n.r * (.5 if b.get("sleeps", false) else 1.0):
			continue
		if n.has("prey"):
			if n.side == f.side() and not b.has("heard") and b.mood != "fight":
				b.heard = {t = g.sim.time + .25 + randf() * .9, prey = n.prey}
		elif n.side != f.side() and b.mood != "fight":
			b.know = minf(.95, b.know + n.much * (1.3 - d / n.r))
			b.seen_at = n.at
			if b.know > .5 and b.mood == "calm":
				_wonder(f, g, n.at)


static func _wonder(f: F, g, at: Vector3) -> void:
	var b := f.brain
	b.mood = "wary"
	b.wary_t = 9.0
	b.seen_at = at
	b.sleeps = false
	f.cry(0)
	if f.pos().distance_to(g.me.pos()) < 26.0:
		f.say("%s has noticed something." % f.title)


## now he knows. He shouts, and whoever hears it comes
static func alarm(f: F, g, prey: F, shout := true) -> void:
	var b := f.brain
	b.mood = "fight"
	b.prey = prey
	b.know = 1.5
	b.lost_t = 0.0
	b.sleeps = false
	b.seen_at = prey.pos()
	b.rest = .5
	if shout:
		f.cry(3 if f.kind == "troll" else 1)
		g.noise(f, 24.0 if f.kind == "man" else 34.0, 1.0, prey)
		if prey.me:
			f.say("%s has seen you%s." % [f.title, " and shouts for the others" if f.kind == "man" else ""])


## something hit him, and nobody stood there with it. What was thrown comes from somebody; anything else only makes him look where it came from
static func hit_by(f: F, a: S.Body, g) -> void:
	var b := f.brain
	if not b.has("home") or not alive(f):
		return
	if a.thrown > g.sim.time and enemy(f, g.me):
		struck(f, g.me, g)
	elif b.mood == "calm" and a.v.length() > 2.0:
		b.know = .9
		_wonder(f, g, f.pos() - (a.v * Vector3(1, 0, 1)).normalized() * 9.0)


# ---------------------------------------------------------------- what he does

static func _turn(f: F, d: Vector3, rate: float, dt: float) -> void:
	if Vector2(d.x, d.z).length() > .1:
		f.turn_to(atan2(-d.z, d.x), rate, rate * .9, dt)


## through the gate or the hole when the stakes stand in between
static func way(f: F, g, to: Vector3) -> Vector3:
	var land = g.land
	if not land.has_method("inside") or f.kind == "troll":
		return to
	var w := _way(f.pos(), land, to)
	# the king's seat is in the way of whoever stands before it and wants to go behind it
	var s := f.pos() - Camp.KING
	if s.x > -.3 and s.x < 1.6 and absf(s.z) < 2.9 and w.x < Camp.KING.x:
		return Camp.KING + Vector3(1.2, 0, 3.4 if w.z > Camp.KING.z else -3.4)
	return w


static func _way(p: Vector3, land, to: Vector3) -> Vector3:
	var i: bool = land.inside(p)
	if i == land.inside(to):
		# right through the hole first: who turns too early gets caught on the stakes beside it
		if p.distance_to(to) > 3.0:
			var a := Camp.gap(1.5 if i else -1.5)
			var c := Camp.gap(-1.5 if i else 1.5)
			var u := (c - a).normalized()
			var x := (p - a) * Vector3(1, 0, 1)
			var far := x.dot(u)
			if far > 0.0 and far < 2.7 and (x - u * far).length() < 1.0:
				return c
		if not i:
			# not straight through the camp, but round it
			var q := Geometry2D.get_closest_point_to_segment(Vector2(Camp.C.x, Camp.C.z), Vector2(p.x, p.z), Vector2(to.x, to.z))
			var o := q - Vector2(Camp.C.x, Camp.C.z)
			if o.length() < 14.3: # the stakes reach out to 13.3, and he is half a metre wide
				var n := o.normalized() if o.length() > .1 else Vector2(0, 1)
				var v := Vector2(Camp.C.x, Camp.C.z) + n * 17.0
				return Vector3(v.x, p.y, v.y)
		return to
	var best := to
	var l := 1e9
	for w in [[Camp.GATE, Camp.GATE_IN], [Camp.gap(1.5), Camp.gap(-1.5)]]:
		var a: Vector3 = w[1] if i else w[0]
		var c: Vector3 = w[0] if i else w[1]
		var x := p.distance_to(a) + c.distance_to(to)
		if x < l:
			l = x
			var side := (c - a).normalized()
			var off := (p - a) - side * (p - a).dot(side)
			best = c if off.length() < .9 and (p - a).dot(side) > -2.5 else a
	return best


static func _go(f: F, g, to: Vector3, speed: float, dt: float) -> Vector3:
	var w := way(f, g, to)
	var d := (w - f.pos()) * Vector3(1, 0, 1)
	_turn(f, d, 6.0, dt)
	f.look = f.fwd()
	var slow: float = (1.0 - .45 * f.hurt) * (1.0 - f.limpy) * f.weak * f.C.get("fast", 1.0)
	var go := Brain._route(f, d.normalized() * speed * slow, dt)
	# not into the trees
	for t in g.land.around(f.pos()):
		var q := Vector2(f.root.p.x - t.x, f.root.p.z - t.y)
		if q.length() < t.z + .9 and q.length() > .01:
			go += Vector3(q.x, 0, q.y).normalized() * (t.z + .9 - q.length()) * 3.0
	return go


static func _quiet(f: F) -> void:
	f.guard = {}
	f.brain.near = false
	f.st = minf(100.0, f.st + .1)


static func _calm(f: F, g, dt: float) -> Vector3:
	var b := f.brain
	_quiet(f)
	f.look = f.fwd()
	if not f.ready() or f.blend > 0.0:
		return Vector3.ZERO
	if f.crawl:
		return Vector3.ZERO
	var home: Vector3 = b.home.at
	var walk: Array = b.home.get("round", [])
	if walk.size() > 0:
		home = walk[b.get("leg", 0) % walk.size()]
		if f.pos().distance_to(home) < 1.0:
			b.wait = b.get("wait", randf_range(1.5, 5.0)) - dt
			if b.wait <= 0.0:
				b.erase("wait")
				b.leg = b.get("leg", 0) + 1
	var d := (home - f.pos()) * Vector3(1, 0, 1)
	if d.length() > (.9 if walk.size() > 0 else .5):
		return _go(f, g, home, 1.35 if f.kind == "man" else 1.5, dt)
	if walk.is_empty():
		f.turn_to(b.home.yaw, 3.0, 2.6, dt)
	# he looks about now and then
	b.gaze = b.get("gaze", randf() * 9.0) + dt
	f.look = f.fwd().rotated(Vector3.UP, sin(b.gaze * .55) * sin(b.gaze * .23 + 1.0) * .9)
	return Vector3.ZERO


## fire in the camp: he runs there and throws earth on it. When too much burns already, he only keeps away and stares
static func _douse(f: F, g, dt: float) -> Vector3:
	var b := f.brain
	_quiet(f)
	f.look = f.fwd()
	b.rest = maxf(0.0, b.get("rest", 0.0) - dt)
	if not f.ready() or f.blend > 0.0 or f.crawl:
		return Vector3.ZERO
	b.fire_t = b.get("fire_t", 0.0) - dt
	if b.fire_t <= 0.0:
		b.fire_t = .5
		var at = g.fire.seen_from(f.pos(), 42.0)
		if at == null:
			b.mood = "wary" # it is out. Who did this?
			b.wary_t = 12.0
			b.know = maxf(b.know, .5)
			b.seen_at = b.fire_at
			return Vector3.ZERO
		b.fire_at = at
		b.lost = g.fire.burning.filter(func(s): return s.w.distance_to(at) < 5.0).size() > 34
	var d: Vector3 = (b.fire_at - f.pos()) * Vector3(1, 0, 1)
	if b.rest > 0.0:
		_turn(f, d, 5.0, dt)
		return Vector3.ZERO
	var far := 7.0 if b.get("lost", false) else 1.9
	if d.length() > far:
		f.duck = move_toward(f.duck, 0.0, dt * 4.0)
		return _go(f, g, b.fire_at, 3.9, dt)
	_turn(f, d, 6.0, dt)
	if not b.get("lost", false):
		g.fire.throw_earth(f, dt)
	elif d.length() < far - 2.0:
		return -d.normalized() * 1.6
	return Vector3.ZERO


static func _search(f: F, g, dt: float) -> Vector3:
	var b := f.brain
	_quiet(f)
	b.near = true
	f.look = f.fwd()
	if not f.ready() or f.blend > 0.0 or f.crawl:
		return Vector3.ZERO
	b.wary_t -= dt
	if b.wary_t <= 0.0:
		b.mood = "calm"
		b.know = .3
		return Vector3.ZERO
	var d: Vector3 = (b.seen_at - f.pos()) * Vector3(1, 0, 1)
	if b.wary_t > 7.6: # first he only looks
		_turn(f, d, 5.0, dt)
		return Vector3.ZERO
	if d.length() > 1.6 and f.pos().distance_to(b.home.at) < 45.0:
		return _go(f, g, b.seen_at, 1.9, dt)
	b.gaze = b.get("gaze", 0.0) + dt
	f.look = f.fwd().rotated(Vector3.UP, sin(b.gaze * 1.7) * 1.1)
	return Vector3.ZERO


static func _hunt(f: F, g, prey: F, dt: float) -> Vector3:
	var b := f.brain
	var d := (prey.pos() - f.pos()) * Vector3(1, 0, 1)
	if b.lost_t > 7.0 and d.length() > 9.0:
		b.mood = "wary"
		b.wary_t = 12.0
		if prey.me:
			f.say("%s has lost you." % f.title)
		return Vector3.ZERO
	if f.pos().distance_to(b.home.at) > (90.0 if f.kind == "man" else 70.0) and d.length() > 8.0:
		b.mood = "calm"
		b.know = 0.0
		return Vector3.ZERO
	var out := Brain.think(f, prey, dt, g.foes)
	if not f.ready() or f.blend > 0.0 or f.crawl or f.flinch > 0.0 or f.stun > 0.0 or f.kind == "troll" and not f.act.is_empty():
		return out
	# he comes running, and takes the way through the gate
	var to: Vector3 = prey.pos() if b.lost_t < 1.5 else b.seen_at
	if d.length() > 5.0 or way(f, g, to) != to:
		b.near = d.length() < 7.0
		return _go(f, g, to, 4.1 if f.kind == "man" else 2.9, dt)
	return out


## adds up everything that speaks against going on
static func _fear(f: F, g, prey: F, dt: float) -> void:
	var b := f.brain
	if not f.on or f.rag and f.out > 0.0:
		return
	var left: float = (f.blood - f.C.fatal) / (f.C.blood - f.C.fatal)
	var x := (1.0 - left) * 1.1 + f.hurt * .5 + f.pain / f.grit() * .6 + f.limpy * .5
	if f.kind == "man":
		x += .35 * (2 - f.arms()) + (.5 if f.crawl else 0.0) + (.25 if f.arm == "" and b.home.who != "vagrant" else 0.0)
		var near := 0
		for o: F in g.foes:
			if o != f and o.side() == f.side() and o.pos().distance_to(f.pos()) < 13.0:
				if alive(o):
					near += int(o.brain.get("mood", "") == "fight")
				else:
					x += .16
		x -= .1 * mini(near, 3)
		if prey.kind == "troll":
			x += .45
		if g.fallen and f.side() == "men":
			x += .9
		x -= .25 * minf(1.0, (1.0 - (prey.blood - prey.C.fatal) / (prey.C.blood - prey.C.fatal)) + prey.hurt * .5)
	b.fear = x
	if x < b.nerve * pow(f.will, .5):
		return
	if b.get("last_stand", false):
		return
	b.broke = b.get("broke", 0) + 1
	if f.crawl or f.arms() == 0 or b.broke > 2 and randf() < .5:
		_give_up(f, g)
	else:
		b.mood = "flee"
		b.flee_t = 0.0
		b.tired = 0.0
		f.act = {}
		f.guard = {}
		f.cry(3, "hurtbad" if f.kind == "man" else "")
		if f.kind == "man":
			g.noise(f, 26.0, 1.0, prey)
			f.say("%s has had enough. He runs and calls for help." % f.title)
		else:
			f.say("%s turns away. It has had enough." % f.title)


static func _flee(f: F, g, prey: F, dt: float) -> Vector3:
	var b := f.brain
	b.flee_t += dt
	_quiet(f)
	if not f.ready() or f.blend > 0.0:
		return Vector3.ZERO
	if f.crawl:
		_give_up(f, g)
		return Vector3.ZERO
	var from: Vector3 = prey.pos() if prey else b.seen_at
	var away := (f.pos() - from) * Vector3(1, 0, 1)
	if away.length() > 30.0 or not prey and b.flee_t > 6.0:
		# out of danger. What he does then depends on whether anybody is left
		if b.flee_t > 9.0:
			b.mood = "calm"
			b.know = 0.0
			b.prey = null
			if g.fallen and f.side() == "men":
				b.gone = true
			return Vector3.ZERO
	if prey and away.length() < 1.9:
		b.tired += dt
		if b.tired > 1.1:
			b.tired = 0.0
			if randf() < .5 and f.kind == "man":
				_give_up(f, g)
				return Vector3.ZERO
			b.mood = "fight"
			b.last_stand = true
			f.say("%s has nowhere left to run." % f.title)
			return Vector3.ZERO
	# to the king, if he is far enough from the danger, otherwise only away
	var to: Vector3 = f.pos() + away.normalized() * 12.0
	var camp: Vector3 = Camp.KING + Vector3(3, 0, 0)
	if b.get("gone", false) or g.fallen:
		to = f.pos() + (away.normalized() + f.pos().normalized() * .5) * 12.0
	elif f.side() == "men" and f.pos().distance_to(camp) > 9.0 and (camp - f.pos()).normalized().dot(away.normalized()) > -.3:
		to = camp
	elif f.kind == "troll":
		to = b.home.at if (b.home.at - f.pos()).dot(away) > 0.0 else to
	return _go(f, g, to, 4.5 if f.kind == "man" else 2.7, dt)


static func _give_up(f: F, g) -> void:
	var b := f.brain
	b.mood = "beg"
	b.beg_t = 0.0
	b.near = false
	f.act = {}
	f.guard = {}
	if f.arm != "":
		f.disarm()
	f.lost = null
	if not f.shd.is_empty():
		f.drop_shield()
	f.cry(2, "whimper" if f.kind == "man" else "")
	f.say("%s throws his weapon away and begs for his life." % f.title)


## on his knees, with his hands up. If you leave him he goes, and does not come back
static func _beg(f: F, g, prey: F, dt: float) -> Vector3:
	var b := f.brain
	b.beg_t += dt
	f.hold_r = null
	f.hold_l = null
	if not f.ready() or f.blend > 0.0:
		f.duck = 0.0
		return Vector3.ZERO
	var d := (prey.pos() - f.pos()) * Vector3(1, 0, 1) if prey else Vector3(99, 0, 0)
	if d.length() > 11.0 or b.beg_t > 25.0 and d.length() > 4.0:
		f.duck = 0.0
		b.mood = "flee"
		b.gone = true
		b.flee_t = 0.0
		b.tired = -99.0
		if d.length() < 30.0:
			f.say("%s gets up and runs." % f.title)
		return Vector3.ZERO
	f.look = d.normalized() + Vector3(0, .35, 0)
	_turn(f, d, 5.0, dt)
	if not f.crawl:
		f.duck = move_toward(f.duck, 1.0, dt * 2.0)
		var h: Vector3 = f.P.head.tf.origin
		var shake := Vector3(0, sin(b.beg_t * 17.0) * .012, 0)
		if f.arm_ok("R"):
			f.hold_r = h + f.right() * .33 + f.fwd() * .16 + Vector3(0, .1, 0) + shake
		if f.arm_ok("L"):
			f.hold_l = h - f.right() * .33 + f.fwd() * .16 + Vector3(0, .08, 0) - shake
	if fmod(b.beg_t, 3.4) < dt:
		f.cry(0, "whimper" if f.kind == "man" else "")
	return Vector3.ZERO


## somebody hit him. Whoever did it is his enemy now
static func struck(f: F, by: F, g) -> void:
	var b := f.brain
	if not by or not enemy(f, by) or not alive(f):
		return
	if not b.has("home"):
		if by.kind == "troll" and not f.me:
			b.prey = by
		return
	b.seen_at = by.pos()
	if b.mood in ["calm", "wary"]:
		alarm(f, g, by, randf() < .8 or f.kind == "troll")
	elif b.mood == "fight" and by != b.get("prey") and randf() < .6:
		b.prey = by
