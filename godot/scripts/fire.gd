extends Node3D
## Fire. Every piece of wood is a row of spots. A spot takes up heat until it catches, then it burns away from the outside in,
## and heats what is near: above it most, downwind more, across a gap hardly. What is half burnt carries half as much,
## so a house does not vanish in flames, it falls down because its posts are too thin.
## How people burn is in burns.gd. How it all looks is in flames.gd.

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const M := preload("res://scripts/machine.gd")
const Mo := preload("res://scripts/models.gd")
const Flames := preload("res://scripts/flames.gd")
const Burns := preload("res://scripts/burns.gd")

const CHAR := .0011 ## metres of wood a full fire eats in a second. Real fire needs a hundred times as long
const HIGH := 1.5 ## how far above itself a flame still lights things
const FAR := 2.1
const STEP := .1 ## each spot is worked out ten times a second, a sixth of them at a time
## how much longer than pine it needs to catch, and to burn away
const SLOW := {Pine = .8, Oak = 1.15, Ironwood = 1.8}
const TORCH_T := 200.0 ## seconds a torch burns


class Spot:
	var t: Thing = null
	var l := Vector3.ZERO ## where on the piece
	var w := Vector3.ZERO ## and in the world
	var r := .05 ## half as thick as the wood is here
	var heat := 0.0 ## 1: it catches
	var burn := 0.0 ## 0 no flame, 1 all ablaze
	var left := 1.0 ## wood that has not burnt yet
	var wet := 0.0
	var near := [] ## [spot, how much of my heat gets there]
	var near_t := 0.0
	var near_at := Vector3.ZERO
	var roof := false ## no rain gets here
	var on := false
	var i := 0
	var sd := randf()

	## the piece of wood it sits in. What bends has several
	func body() -> S.Body:
		return M.spot(t.l, l)[0]

	func now() -> Vector3:
		var q := M.spot(t.l, l)
		return q[0].to_w(q[1])


class Thing:
	var l: M.Live
	var b: S.Body:
		get:
			return l.body
	var id := 0
	var slow := 1.0
	var spots: Array[Spot] = []
	var hot := false ## burns, or has burnt
	var was := {} ## body: how strong and heavy it was before the fire: [bsig, m, ii]
	var hold := {} ## joint: what it held before the fire
	var skins := [] ## what draws the black and the glow
	var weak_t := 0.0
	var gone := false


var g
var sim: S
var look: Flames
var things := {}
var burning: Array[Spot] = []
var old := {} ## pieces that just broke: what comes out of them keeps burning
var torches := 5
var belt := {}: ## the weapon at your side: {p, dam, gore}. kept: you put it there yourself, so it stays until you draw it
	set(x):
		belt = x
		if g:
			g.show_belt()
var hold_on := false
var press := 0.0 ## the torch is held against something
var hold_t := 0.0
var strike_t := 0.0 ## flint and steel
var gusts := Vector3.ZERO
var rain := 0.0
var _turn := 0
var _slow := 0.0
var _ropes := {}
var _earth := 0.0
var _told := {}
var _roar := 0.0


func _ready() -> void:
	look = Flames.new()
	look.fire = self
	add_child(look)


func clear() -> void:
	for t in things.values():
		t.gone = true
	things.clear()
	burning.clear()
	old.clear()
	_ropes.clear()
	_told.clear()
	torches = 5
	belt = {}
	hots.clear()
	strike_t = 0.0
	hold_on = false
	look.clear()


# ---------------------------------------------------------------- what can burn

static func wood(p: Dictionary) -> bool:
	if p.k in ["winch", "pulley"]:
		return p.k == "winch"
	return p.get("mat", "") in SLOW and not R.ARMJ.has(p.k)


## where the spots of a piece are, and how thick it is there
static func spots_of(l: M.Live) -> Array:
	var p := l.p
	var b := l.body
	var out := []
	if p.k == "gear":
		var r := M.gear_r(p)
		var th := M.gear_w(p) * .5
		out.append([Vector3.ZERO, maxf(.05, th)])
		if r > .25:
			for i in 4:
				out.append([Vector3(cos(i * PI / 2), sin(i * PI / 2), 0) * r * .75, th])
		return out
	if p.k == "winch":
		return [[Vector3(0, -.4, 0), .1], [Vector3.ZERO, .1]]
	if p.has("gone"): # boards are missing
		var gr := M.grid(p)
		var h: Vector3 = gr.h
		var n := [clampi(roundi(h[gr.u] * 2.0 / .85), 1, 7), clampi(roundi(h[gr.v] * 2.0 / .85), 1, 7)]
		for i in n[0]:
			for j in n[1]:
				var c := Vector3.ZERO
				c[gr.u] = ((i + .5) / n[0] * 2.0 - 1.0) * h[gr.u]
				c[gr.v] = ((j + .5) / n[1] * 2.0 - 1.0) * h[gr.v]
				c += M.v(p.off)
				if not M.hole_at(p, c):
					out.append([c, clampf(h[3 - gr.u - gr.v], .02, .16)])
		if out.is_empty():
			out.append([b.bo[0], .1])
		return out
	if b.bo.size() > 1: # stairs
		for i in range(0, b.bo.size(), 2):
			out.append([b.bo[i] + Vector3(0, b.bh[i].y, 0), .07])
		return out
	# what bends is a row of bodies, and all of it can burn
	var mid := Vector3.ZERO
	var long := 0.0
	if not l.segs.is_empty():
		var lo: float = l.segs[0].off[b.bx] - l.segs[0].bl * .5
		var hi: float = l.segs[-1].off[b.bx] + l.segs[-1].bl * .5
		mid[b.bx] = (lo + hi) * .5
		long = (hi - lo) * .5
	if b.bo.size() > 0:
		var h := b.bh[0]
		if long > 0.0:
			h[b.bx] = long
		var thin: int = h.min_axis_index()
		var ax := [0, 1, 2].filter(func(x): return x != thin)
		var n := ax.map(func(x): return clampi(roundi(h[x] * 2.0 / (.62 if h[x] > h[thin] * 2.5 and p.k in ["beam", "shard"] else .85)), 1, 7))
		for i in n[0]:
			for j in n[1]:
				var c := mid
				c[ax[0]] = ((i + .5) / n[0] * 2.0 - 1.0) * h[ax[0]]
				c[ax[1]] = ((j + .5) / n[1] * 2.0 - 1.0) * h[ax[1]]
				out.append([c, clampf(h[thin], .02, .16)])
		return out
	if b.ca.size() > 0:
		var along := Vector3.BACK if p.k == "axle" else Vector3.RIGHT
		var half := long if long > 0.0 else b.ca[0].length() + b.cr[0]
		var n := clampi(roundi(half * 2.0 / .6), 1, 12)
		for i in n:
			out.append([mid + along * ((i + .5) / n * 2.0 - 1.0) * half, b.cr[0]])
	return out


## a piece came into the world
func made(l: M.Live) -> void:
	if not l.body or not wood(l.p):
		return
	var t := Thing.new()
	t.l = l
	t.id = int(l.p.id)
	t.slow = SLOW.get(l.p.get("mat", "Oak"), 1.0)
	for b in M.solids(l):
		t.was[b] = [b.bsig, b.m, b.ii]
	for x in spots_of(l):
		var s := Spot.new()
		s.t = t
		s.l = x[0]
		s.r = x[1]
		s.w = s.now()
		s.i = t.spots.size()
		t.spots.append(s)
	things[t.id] = t
	# a piece of something that burns goes on burning
	var was = l.p.get("was")
	if was != null:
		var from: Thing = things.get(int(was), old.get(int(was)))
		if from and from.hot:
			for s in t.spots:
				var best: Spot = null
				for o in from.spots:
					if not best or o.w.distance_squared_to(s.w) < best.w.distance_squared_to(s.w):
						best = o
				s.left = clampf(best.left, .12, 1.0)
				s.heat = best.heat
				if best.burn > 0.0 or s.left < .5:
					light(s, maxf(.3, best.burn), true)
			t.hot = true
			look.skin(t)


## somebody cut into it: black wood stays black
func redrawn(l: M.Live) -> void:
	var t: Thing = things.get(int(l.p.id))
	if t and not t.skins.is_empty():
		look.again(t)


func lost(l: M.Live) -> void:
	var t: Thing = things.get(int(l.p.id))
	if not t or t.l != l:
		return
	things.erase(t.id)
	t.gone = true
	if t.hot:
		old[t.id] = t


## is this spot aflame now?
func light(s: Spot, much := .08, quiet := false) -> void:
	if s.on or s.left <= 0.0 or s.t.gone:
		return
	s.on = true
	s.burn = much
	s.heat = 1.0
	s.near_t = 0.0
	s.roof = _under(s.w)
	burning.append(s)
	if not s.t.hot:
		s.t.hot = true
		look.skin(s.t)
		if not quiet:
			g.sfx.play("ignite", .55, s.w, randf_range(.85, 1.15))


func put_out(s: Spot) -> void:
	s.on = false
	s.burn = 0.0
	s.heat = minf(s.heat, .25)
	burning.erase(s)


## sets fire to a part, for the tests
func torch_it(id: int, at := Vector3.INF) -> void:
	var t: Thing = things.get(id)
	if not t:
		return
	var best: Spot = null
	for s in t.spots:
		if not best or at != Vector3.INF and s.w.distance_to(at) < best.w.distance_to(at):
			best = s
	light(best, .5)


## something flat above it keeps the rain off
func _under(w: Vector3) -> bool:
	for l in g.mach.live.values():
		if l.p.k == "platform" and l.body and l.body.p.y > w.y + .15:
			for b in M.solids(l):
				var q: Vector3 = b.to_l(w)
				for i in b.bo.size():
					var h: Vector3 = b.bh[i]
					if absf(q.x - b.bo[i].x) < h.x and absf(q.z - b.bo[i].z) < h.z:
						return true
	return false


func under_water(w: Vector3) -> bool:
	return sim.hills != null and w.y < -.36 and sim.pits.is_empty()


# ---------------------------------------------------------------- heat

## the way the flames lean
func up() -> Vector3:
	return (Vector3.UP + gusts * .3).normalized()


## how much heat of a full flame at a gets to b
static func reach(a: Vector3, b: Vector3, u: Vector3, high := HIGH) -> float:
	var d := b - a
	var h := d.dot(u)
	var c := 0.0
	if h > -.2 and h < high:
		c = exp(-(d - u * h).length_squared() / .16) * (1.0 - .8 * maxf(0.0, h) / high)
	return c * .5 + .05 / (d.length_squared() + .12)


func _neighbours(s: Spot) -> void:
	s.near.clear()
	s.near_t = randf_range(1.6, 2.6)
	s.near_at = s.w
	s.roof = _under(s.w)
	var u := up()
	for t: Thing in things.values():
		if t.b.p.distance_to(s.w) > M.span(t.l) + FAR:
			continue
		for o in t.spots:
			if o == s or o.left <= 0.0:
				continue
			var d := o.w.distance_to(s.w)
			if d > FAR:
				continue
			var k := reach(s.w, o.w, u)
			if t == s.t and d < 1.0:
				k += .13
			if k > .012:
				s.near.append([o, k])


## heat from something that is no wood: a torch, a campfire, a burning man
func warm(at: Vector3, much: float, dt: float, high := .8, but: S.Body = null) -> void:
	var u := up()
	for t: Thing in things.values():
		if t.b == but or t.b.p.distance_to(at) > M.span(t.l) + 1.1:
			continue
		for s in t.spots:
			if s.on or s.left <= 0.0:
				continue
			# a flame that licks along a big piece heats the nearest place on it
			var w := S.closest(M.near(t.l, at), at)
			var near: bool = s.w.distance_to(at) < 1.0
			if near and w.d < .3:
				_heat(s, much * (.75 if w.d < .16 else .4) * (1.0 if s.w.distance_to(at) < .6 else .55), dt)
			else:
				_heat(s, much * reach(at, s.w, u, high), dt)


func _heat(s: Spot, k: float, dt: float) -> void:
	var damp: float = 1.0 + 1.7 * (0.0 if s.roof else g.look.now.get("wet", 0.0)) + 2.0 * s.wet
	s.heat += k * .75 * dt / (clampf(s.r / .07, .4, 2.2) * s.t.slow * damp)
	if s.heat >= 1.0:
		if under_water(s.w):
			s.heat = 0.0
		else:
			light(s)


## heat on a person at p. but: whose own torch does not count
func heat_at(p: Vector3, near: Array) -> float:
	var q := 0.0
	var u := up()
	for x in near:
		var d: Vector3 = p - x[0]
		var h := d.dot(u)
		var k := 0.0
		if h > -.25 and h < x[2]:
			k = exp(-(d - u * h).length_squared() / .11) * (1.0 - .7 * maxf(0.0, h) / x[2])
		q += x[1] * (k + .02 / (d.length_squared() + .12))
	return q


## every flame close to somebody: [where, how strong, how high, whose]
func flames_near(at: Vector3, far: float, but = null) -> Array:
	var out := []
	far *= far
	for x in hots:
		if x[3] != but and (x[0] as Vector3).distance_squared_to(at) < far:
			out.append(x)
	return out


var hots := [] ## everything that burns now, looked up ten times a second


func _gather() -> void:
	hots.clear()
	for s in burning:
		if s.burn > .1:
			hots.append([s.w, s.burn, 1.2, s])
	if g.look.set_.fire:
		for c: Vector3 in g.fires:
			hots.append([c + Vector3(0, .15, 0), 1.0, .9, self])
	for x in lit_torches():
		hots.append([x[0], .8, .5, x[1]])
	for f in everyone():
		for n in f.flames:
			if f.P[n].b:
				hots.append([f.P[n].tf.origin, .45, .6, f])


func everyone() -> Array:
	return g.foes + ([g.me] if g.me else [])


## burning torches: [where the flame is, who holds it or null, the torch, its body]
func lit_torches() -> Array:
	var out := []
	for f in everyone():
		if f.arm == "torch" and f.arm_p.get("lit", false) and f.arm_node and f.arm_p.get("cut", Vector2(0, 1)).y > .9:
			out.append([f.arm_node.global_transform * _head(f.arm_p), f, f.arm_p, null])
	for l in _loose_torches:
		if l.body and not l.body.gone and l.p.get("lit", false) and l.p.get("cut", Vector2(0, 1)).y > .9:
			out.append([l.body.to_w(_head(l.p)), null, l.p, l.body])
	return out


## where it burns, seen from its middle. A broken one is shorter
static func _head(p: Dictionary) -> Vector3:
	var c: Vector2 = p.get("cut", Vector2(0, 1))
	return Vector3(.33 - ((c.x + c.y) * .5 - .5) * .66, 0, 0)


var _loose_torches: Array = []


## fire near this spot, so that whoever stands there can be seen
func bright(at: Vector3) -> bool:
	for s in burning:
		if s.w.distance_squared_to(at) < 64.0:
			return true
	return lit_torches().any(func(x): return x[0].distance_to(at) < 4.0) or everyone().any(func(f): return not f.flames.is_empty() and f.pos().distance_to(at) < 4.0)


# ---------------------------------------------------------------- one moment

func tick(dt: float) -> void:
	var n: Dictionary = g.look.now
	rain = n.get("rain", 0.0)
	gusts = Vector3(.8, 0, .45) * n.get("wind", 0.0) * 1.0
	_turn = (_turn + 1) % 6
	var i := _turn
	var list := burning
	if not list.is_empty():
		list = burning.duplicate()
	while i < list.size():
		_burn(list[i], STEP * dt * 60.0)
		i += 6
	_torch(dt)
	if _turn == 0:
		_gather()
	_slow -= dt
	if _slow <= 0.0:
		_slow = .25
		_rest(.25)
	Burns.tick(self, dt)
	if _earth > 0.0:
		_earth -= dt


func _burn(s: Spot, dt: float) -> void:
	if not s.on:
		return
	var t := s.t
	if t.gone:
		s.on = false
		burning.erase(s)
		return
	s.w = s.now()
	if under_water(s.w) or s.left <= 0.0:
		if s.left > 0.0:
			s.wet = 1.0
		return put_out(s)
	var open := 0.0 if s.roof else rain
	var to := 1.0 - .85 * open
	s.burn = move_toward(s.burn, to, dt * (.3 if s.burn < to else .22))
	if open > .5 and randf() < dt * .05 * open: # heavy rain wins in the end
		s.wet = .6
		return put_out(s)
	s.left -= CHAR * s.burn * dt / (s.r * sqrt(t.slow))
	s.near_t -= dt
	if s.near_t <= 0.0 or s.near_at.distance_squared_to(s.w) > .05:
		_neighbours(s)
	for x in s.near:
		var o: Spot = x[0]
		if not o.on and o.left > 0.0 and not o.t.gone:
			_heat(o, x[1] * s.burn, dt)
	t.weak_t -= dt
	if t.weak_t <= 0.0:
		t.weak_t = .4
		_weaken(t)


## what has burnt away no longer carries anything
func _weaken(t: Thing) -> void:
	var b := t.b
	var l := t.l
	var all := 0.0
	var worst: Spot = t.spots[0]
	var out := 0
	var thin := 9.0
	for s in t.spots:
		all += maxf(0.0, s.left)
		var end: bool = t.spots.size() > 2 and (s.i == 0 or s.i == t.spots.size() - 1)
		var x: float = s.left * .5 + .5 if end and s.left > 0.0 else s.left # the ends carry less
		if x < thin:
			thin = x
			worst = s
		if s.left <= 0.0:
			out += 1
	all /= t.spots.size()
	look.char_(t)
	# a wall or a wheel falls apart when most of it is gone. A beam burns through in one place
	var long := b.bend and (b.sub or b.bl > .9)
	if out == t.spots.size() or (not long and out > t.spots.size() * .45) or (l.p.k == "shard" and all < .15):
		return _ash(t)
	var all_b := M.solids(l)
	for x in all_b:
		if not t.was.has(x): # it is a new body since the last time
			t.was[x] = [M.strong(l.p), x.m, x.ii] if x.bend else [0.0, x.m, x.ii]
		var w0: Array = t.was[x]
		if x.im > 0.0 and x.stick.is_empty() and not x.held and absf(x.m - w0[1] * (.2 + .8 * all)) > w0[1] * .08:
			var k := .2 + .8 * all
			x.m = w0[1] * k
			x.im = 1.0 / x.m
			x.ii = w0[2] / k
			x.rare = true
		if x.bend:
			var left: float = worst.left
			if x.sub: # only the fire in this piece counts
				left = 1.0
				for s in t.spots:
					if s.body() == x:
						left = minf(left, s.left)
			x.bsig = w0[0] * maxf(.004, pow(maxf(0.0, left), 2.2))
			_rouse(x)
	for j in sim.joints:
		if j.dead or j.fmax <= 0.0 or not (all_b.has(j.a) or all_b.has(j.b)):
			continue
		var at: Vector3 = j.a.to_w(j.la) if all_b.has(j.a) else j.b.to_w(j.lb)
		var near: Spot = null
		for s in t.spots:
			if not near or s.w.distance_squared_to(at) < near.w.distance_squared_to(at):
				near = s
		var k := maxf(.004, pow(clampf(near.left * 1.25, 0.0, 1.0), 1.7))
		if not t.hold.has(j):
			t.hold[j] = 1.0
		if k < t.hold[j] * .93:
			j.fmax *= k / t.hold[j]
			j.mmax *= k / t.hold[j]
			t.hold[j] = k
			_rouse(j.a)
			_rouse(j.b)
	if long and worst.left <= 0.0:
		var at: float = worst.l[b.bx]
		var half := 0.0
		for x in all_b:
			half += x.bl * .5
		if absf(at) < half - .25:
			var x: S.Body = worst.body()
			if g.mach.snap(x, at - x.off[b.bx]):
				g.sfx.play("snapwood", .8, worst.w, .9)
				look.burst(worst.w, 10)
				return
		_ash(t)


## what lies still is not worked out. It has to feel that something gives way
func _rouse(b: S.Body) -> void:
	if b.im > 0.0 and not b.root and not b.held and b.v.length_squared() < .01:
		b.v.y -= .004
	sim.stir = true


func _ash(t: Thing) -> void:
	var b := t.b
	var at := b.p
	var big: bool = M.mass_of(t.l.p) > 45.0 and t.l.p.k != "shard"
	look.burst(at, 26 if big else 6)
	g.fx.soot(at, clampf(b.br * .7, .25, 1.6))
	if big:
		g.sfx.play("snapwood", .9, at, .8)
		g.sfx.play("earth", .7, at, .7)
	# what still has some wood in it falls down in burning pieces
	var some: bool = t.l.p.k != "shard" and t.spots.any(func(s): return s.left > .2)
	g.mach.shatter(t.l, at, Vector3.DOWN, 8.0, not some)


## the slow things: ropes, campfires, rain on what is no longer burning
func _rest(dt: float) -> void:
	for k in old.keys():
		old.erase(k)
	_loose_torches = g.mach.live.values().filter(func(l): return l.p.k == "torch")
	for t: Thing in things.values():
		if t.b.im != 0.0 or t.hot:
			for s in t.spots:
				if not s.on:
					s.w = s.now()
					s.heat = maxf(0.0, s.heat - dt * (.035 + .1 * rain))
					s.wet = 1.0 if under_water(s.w) else maxf(0.0, s.wet - dt * .03)
	if g.look.set_.fire:
		for c: Vector3 in g.fires:
			warm(c + Vector3(0, .2, 0), .55, dt, .9)
	if burning.is_empty():
		return
	for r in sim.ropes:
		if r.dead or r.open or r.kind != "Rope":
			continue
		for i in r.bodies.size() - 1:
			var a := r.bodies[i].to_w(r.locals[i])
			var b := r.bodies[i + 1].to_w(r.locals[i + 1])
			for s in burning:
				var q := S.seg_seg(s.w, s.w + up() * .9, a, b)
				if (s.w + up() * .9 * q.x).distance_to(a + (b - a) * q.y) < .3:
					_ropes[r] = _ropes.get(r, 0.0) + dt * s.burn
		if _ropes.get(r, 0.0) > 2.2:
			r.dead = true
			g.cut_rope(r)
			g.sfx.play("snaprope", .9, r.bodies[0].to_w(r.locals[0]))
			g.say("A rope burns through.")
	if randf() < minf(.5, burning.size() * .03):
		var s: Spot = burning.pick_random()
		g.sfx.play("pop", randf_range(.25, .6), s.w, randf_range(.7, 1.3))
		look.burst(s.w + Vector3(0, .2, 0), 3)


# ---------------------------------------------------------------- putting it out

## earth, or hands. Returns how much fire was there
func smother(at: Vector3, r: float, k: float) -> int:
	var n := 0
	for s: Spot in burning.duplicate():
		if s.w.distance_to(at) < r:
			n += 1
			s.burn -= k
			if s.burn <= .05:
				s.wet = .7
				put_out(s)
	for f in everyone():
		for m in f.flames.keys():
			if f.P[m].tf.origin.distance_to(at) < r:
				n += 1
				f.flames[m] -= k * 7.0
	return n


## Z: you throw earth on the fire in front of you
func throw_earth(f, dt: float) -> void:
	if f.rag or f.dead or f.arms() == 0:
		return
	var from: Vector3 = f.pos()
	var down: Vector3 = from + f.fwd() * .55 + Vector3(0, .12, 0)
	if f.me:
		var u := clampf(_earth / .8, 0.0, 1.0)
		f.hold_r = down.lerp(from + f.fwd() * .8 + Vector3(0, 1.1, 0), sin(u * PI)) + f.right() * .15
		f.duck = maxf(f.duck, .6)
	if f.brain.get("earth_t", 0.0) > sim.time:
		return
	f.brain.earth_t = sim.time + .8
	if f.me:
		_earth = .8
	var best: Vector3 = from + f.fwd() * 1.3 + Vector3(0, .3, 0)
	var far := 2.9
	for s in burning:
		var d: Vector3 = s.w - from
		if d.y < 2.6 and d.length() < far and (d * Vector3(1, 0, 1)).normalized().dot(f.fwd()) > .2:
			far = d.length()
			best = s.w
	for i in 16:
		var d: Vector3 = (best - down) * 2.1 + Vector3(randf() - .5, randf() + 2.4, randf() - .5) * 1.4
		g.fx.chips(down, 1, Color(.13, .09, .055), .5)
		g.fx.fling(d)
	g.sfx.play("earth", .55 if f.me else .4, best)
	smother(best, .85, .55)
	if f.me:
		g._tired(4.0)


# ---------------------------------------------------------------- torches

func _torch(dt: float) -> void:
	for x in lit_torches():
		var p: Dictionary = x[2]
		var f = x[1]
		p.left = p.get("left", TORCH_T) - dt * (1.0 + 2.0 * rain)
		if p.left <= 0.0 or under_water(x[0]):
			p.lit = false
			g.sfx.play("sizzle", .3, x[0])
			if f and f.me:
				g.hud.tip("The torch has gone out")
			continue
		if _turn == 0:
			warm(x[0], 1.0, dt * 6.0, .6, x[3])
	var me = g.me
	if not me:
		return
	press = maxf(0.0, press - dt * 2.5)
	if hold_on:
		_apply(dt)
	# an unlit torch catches at any fire
	if me.arm == "torch" and not me.arm_p.get("lit", false) and me.arm_node and me.arm_p.get("left", TORCH_T) > 0.0:
		var at: Vector3 = me.arm_node.global_transform * Vector3(.33, 0, 0)
		if heat_at(at, flames_near(at, 2.2, me)) > .12:
			_kindle(me)
		elif strike_t > 0.0 and me.arms() > 1 and not me.rag:
			strike_t -= dt / (1.0 + rain * 1.5)
			me.hold_l = at - me.fwd() * .05
			if fmod(strike_t, .42) < dt:
				g.fx.chips(at, 5, Color(3, 2, .9), 1.4, true)
				g.sfx.play("metal", .22, at, 1.9)
			if strike_t <= 0.0:
				_kindle(me)
	if me.arm == "" and not belt.is_empty() and not belt.get("kept", false) and me.arms() > 0 and not me.rag and me.act.is_empty() and me.brain.get("away", 0.0) < sim.time:
		me.give_arm(belt.p)
		me.arm_dam = belt.dam
		me.bloody(belt.gore)
		belt = {}


func _kindle(me) -> void:
	strike_t = 0.0
	me.arm_p.lit = true
	g.sfx.play("ignite", .45, me.pos(), 1.3)


## wood you are looking at, close enough to hold a torch to it: {t, at}
func in_reach() -> Dictionary:
	var me = g.me
	var o: Vector3 = me.pos() + Vector3(0, 1.35 - .5 * me.duck, 0)
	var d: Vector3 = g.look_dir()
	var out := {}
	var far := 1.55
	for t: Thing in things.values():
		if t.b.held or t.b.p.distance_to(o) > M.span(t.l) + far:
			continue
		var h: float = M.hit(t.l, o, d, far, .06)[0]
		if h >= 0.0 and h < far:
			far = h
			out = {t = t, at = o + d * h}
	return out


## you hold T: the torch goes to the wood you look at, and stays there until that burns
func _apply(dt: float) -> void:
	var me = g.me
	hold_t += dt
	if hold_t < .2 or me.rag or me.dead or not me.act.is_empty() or me.arm != "torch" or not me.arm_p.get("lit", false):
		return
	var r := in_reach()
	if r.is_empty():
		return
	press = minf(1.0, press + dt * 5.0)
	warm(r.at, 1.7, dt, .7)
	for s in r.t.spots:
		if s.on and s.w.distance_to(r.at) < 1.0 and not r.t.get_meta("told", false):
			r.t.set_meta("told", true)
			g.hud.tip("The %s burns" % M.name_of(r.t.l.p))


## T goes down and comes up again. A short press with a burning torch puts it away
func key(down: bool) -> void:
	var lit: bool = g.me.arm == "torch" and g.me.arm_p.get("lit", false)
	if down:
		hold_on = lit
		hold_t = 0.0
		if not lit:
			draw_torch()
	elif hold_on:
		hold_on = false
		if hold_t < .25:
			draw_torch()


## T: takes out a torch and lights it, or puts it away
func draw_torch() -> void:
	var me = g.me
	if me.dead or me.rag or not g.hold.is_empty() or me.arms() == 0:
		return
	if me.arm == "torch":
		if me.arm_p.get("left", TORCH_T) > 15.0:
			torches += 1
		me.give_arm("")
		me.brain.away = 0.0
		return
	if torches <= 0:
		return g.hud.tip("You have no torch left")
	torches -= 1
	if me.arm != "":
		if not belt.is_empty():
			g.make_loose(belt.p, me.pos() + me.right() * .4 + Vector3(0, .8, 0))
			g.mach.live[int(belt.p.id)].dam = belt.dam
		belt = {p = me.arm_p, dam = me.arm_dam, gore = me.gore}
	me.act = {}
	me.give_arm("torch")
	me.arm_p.left = TORCH_T
	strike_t = 1.7
	g.hud.tip("Hold T and look at wood to set it on fire. Blows with it burn people")


## a torch in somebody's face
func brand(f, t, p, pt: Vector3, e: float) -> void:
	if f.arm == "torch" and f.arm_p.get("lit", false):
		Burns.touch(self, t, p, clampf(.25 + e / 90.0, .25, 1.1))
		look.burst(pt, 9)


## it lies there and burns on
func dropped(b: S.Body) -> void:
	_loose_torches.append(g.mach.live.get(int(b.pt.id)))


# ---------------------------------------------------------------- what others make of it

## nobody walks into flames. Changes the way he wants to go
func shy(f, go: Vector3) -> Vector3:
	var pad := .95 if f.kind == "man" else 1.9
	var out := go
	var here: Vector3 = f.pos()
	for x in flames_near(here + Vector3(0, .6, 0), pad + 1.6, f):
		var d: Vector3 = here - x[0]
		if x[0].y > here.y + 2.1 * f.C.size:
			continue
		d.y = 0.0
		var l := maxf(.05, d.length())
		var r := pad + (1.3 if f.kind == "troll" else 0.0) # a troll hates fire
		if l > r:
			continue
		d /= l
		var into := out.dot(d)
		if into < 0.0:
			out -= d * into
			out += Vector3(d.z, 0, -d.x) * (1.0 if go.dot(Vector3(d.z, 0, -d.x)) >= 0.0 else -1.0) * minf(1.3, -into)
		out += d * (1.0 - l / r) * 2.4
	return out


## the nearest fire that should not be there
func seen_from(at: Vector3, far: float) -> Variant:
	var best = null
	for s in burning:
		var d := s.w.distance_to(at)
		if d < far:
			far = d
			best = s.w
	return best


func _process(dt: float) -> void:
	if g.mode != "play":
		return
	# a big fire roars
	var v := 0.0
	for s in burning:
		v += s.burn / (1.0 + pow(s.w.distance_to(g.cam.global_position) * .22, 2.0))
	_roar += (v - _roar) * minf(1.0, dt * 2.0)


func loud() -> float:
	return _roar if g.mode == "play" else 0.0
