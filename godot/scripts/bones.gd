extends RefCounted
## The skeleton. It moves, fights and carries weapons like a man (kind is "man"), but it is nothing but bone (`bony`): no blood,
## no pain, no fear. Blows add up in every bone until it gives and comes off. Only without its skull does it stop.

const F := preload("res://scripts/fighter.gd")
const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const Ma := preload("res://scripts/machine.gd")
const Mo := preload("res://scripts/models.gd")

## joules until a bone gives, all blows on it together
const NEED := {head = 300.0, neck = 150.0, chest = 170.0, belly = 300.0, upperarm = 130.0, forearm = 100.0, thigh = 220.0, shin = 150.0}
const NAMES := {head = "Skull", neck = "Neck bone", chest = "Ribs", belly = "Hip bone", upperarm = "Arm bone", forearm = "Forearm bones", thigh = "Thigh bone", shin = "Shin bone"}
const SHATTER := 2.6 ## so many times more than it needs, and the bone flies to pieces
const COLOR := Color(.8, .75, .6)
const ARMS := [["sword", 4], ["axe", 4], ["mace", 3], ["spear", 3], ["knife", 2], ["torch", 1], ["", 1]]
const SHIELDS := [["", 6], ["round", 3], ["buckler", 2], ["heater", 1]]
const JAW := Vector3(-.005, -.03, 0) ## where the lower jaw turns, seen from the middle of the skull
const SNAP := .62 ## a bite, seconds
const SHUT := .26 ## that much is left of it when the teeth close
const TEETH := {R = .02, sharp = .8, hard = .9, max = .022, thin = true}


## a man's measures at half his weight
static func body() -> Dictionary:
	var c := F.MAN.duplicate(true)
	c.M = 45.0
	for n in c.parts:
		c.parts[n][3] *= c.M / F.MAN.M
	return c


# ---------------------------------------------------------------- blows

## what a blow does to a bone. It looks like what R.strike() gives, but nothing is ever pierced and nothing bleeds
static func strike(f: F, p, w: Dictionary, m: float, v: float) -> Dictionary:
	var b := R.base(p.n)
	var e: float = .5 * m * v * v * w.M / (m + w.M)
	if w.has("arm"):
		e *= w.arm.thru
	var neck: bool = R.on_neck(p.n, w.at) and not f.P.head.loose
	var what := "neck" if neck else b
	var need: float = NEED[what]
	var by: float = w.get("blunt", 0.0)
	if by > 0.0: # soft things such as a fist or a foot do less than iron
		need *= by * (1.5 - .5 * w.hard)
	elif w.has("edge"): # an edge bites into bone slowly
		need *= 2.0 if w.get("thin", false) else 1.25
	else: # a point finds little to push against, and slips between the ribs
		need *= 5.0 if b in ["chest", "belly"] else 2.2
	var q := R._l(NAMES[what], .03, 8e6, 0.0, need)
	var share := e / need
	if share < .12:
		share = 0.0
	if neck:
		p.set_meta("neck", p.get_meta("neck", 0.0) + share)
	else:
		p.crk += share
	var full: float = p.get_meta("neck") if neck else p.crk
	var broken := full >= 1.0 and share > 0.0
	return {part = p.n, E0 = e, left = 0.0, depth = 0.0, hole = 0.0, out = [{n = q.n, f = minf(1.0, full), state = "broken" if broken else "cracked" if share > 0.0 else "untouched", q = q}],
		bleed = 0.0, pierced = false, through = false, severed = broken and (p.limb or neck), stuck = false, blunt = by > 0.0, neck = neck, share = share, edged = false}


## returns true when the thing that hit goes on through
static func land(f: F, p, a: S.Body, by: Dictionary, pt: Vector3, n: Vector3, m: float, v: float, h: Dictionary, o: Dictionary) -> bool:
	var g = f.g
	var broken: bool = h.out[0].state == "broken"
	p.cool = f.sim.time + (.12 if o.get("melee", false) else .7)
	var loud := clampf(.45 + h.E0 / 260.0, .45, 1.3)
	if h.has("piece"):
		var k: String = h.piece.kind
		g.sfx.play("clang" if k == "plate" else k, loud * .8, pt)
	g.sfx.play("boneclack", loud, pt, randf_range(.88, 1.12) * (.8 if p.n in ["head", "chest"] else 1.0))
	if broken:
		g.sfx.play("bonebig" if h.E0 > 200.0 else "bone", 1.0, pt, 1.1)
	g.fx.chips(pt, int(3 + minf(22.0, h.share * 14.0) + (10 if broken else 0)), COLOR, 2.4)
	g.hud.layers(h.out)
	if h.has("fell"):
		f.strip(h.fell.slot)
	if h.share > 0.0:
		f.say("%s hits the skeleton in the %s. %s: %s." % [Ma.name_of(by).capitalize() if by.has("k") else "It", R.label(p.n) if not h.neck else "neck", "Broken" if broken else "Cracked", h.out[0].n.to_lower()])
	# the blow throws it around, but it does not stop for it
	var s := f.right().dot(n)
	var x := minf(1.0, h.E0 / 250.0)
	f.tv += Vector3(s * 9.0, s * 5.0, f.fwd().dot(n) * 10.0) * x * (1.0 if not p.leg else .3)
	f.nod_v += Vector2(-f.fwd().dot(n), s) * -12.0 * x * (1.0 if p.n == "head" else .3)
	var vc: float = m * v / (m + f.C.M)
	var falls: bool = not f.stands(o.j, pt) if o.has("j") else vc > f.C.knock
	if broken:
		give(f, p, n, h, Ma.name_of(by))
		if a and p.b and p.loose:
			f.sim.pass_through(a, p.b)
	if falls and not f.rag and not f.crawl and not f.dead:
		f.limp(Vector3(f.root.v.x, .2, f.root.v.z) if o.has("j") else Vector3(f.root.v.x + n.x * vc * .6, .2, f.root.v.z + n.z * vc * .6))
		f.up = maxf(f.up, 1.8)
	return broken and h.severed


## a bone gives way
static func give(f: F, p, n: Vector3, h: Dictionary, what: String) -> void:
	if f.dead:
		return crumble(f, p, n)
	var out := n * randf_range(1.5, 3.5) + Vector3(0, 1.2, 0)
	var far: bool = h.E0 > SHATTER * h.out[0].q.brk
	match R.base(p.n):
		"chest" when not h.get("neck", false):
			p.crk = 0.0
			p.smashed += 1
			if p.smashed <= 3:
				hole(f, p, n)
				for i in 2:
					f._gib("rib", p.tf.origin, out.normalized(), .3, randf_range(.8, 1.0))
			if p.smashed == 3 or far and p.smashed < 3:
				p.smashed = 3
				f.say("The ribs give way. Both arms fall off.")
				for s in ["L", "R"]:
					lose(f, "upperarm_" + s, out)
		"belly":
			p.crk = 0.0
			if f.P.thigh_L.loose and f.P.thigh_R.loose:
				return
			f.say("The hip bone breaks. The legs fall off.")
			hole(f, p, n)
			for s in ["L", "R"]:
				lose(f, "thigh_" + s, out)
		_:
			if p.n == "head" or h.get("neck", false):
				if h.get("neck", false):
					f.sever("head", out)
					return die(f, "The skull comes off. The skeleton falls apart.")
				shatter(f, p, n)
				return die(f, "The %s smashes the skull. The skeleton falls apart." % what)
			if p.loose:
				return
			lose(f, p.n, out)
			if far:
				shatter(f, p, n)
			f.say("The %s %s." % [R.label(p.n), "flies to pieces" if far else "comes off"])


## a blow on a bone that lies about
static func scrap(f: F, p, pt: Vector3, n: Vector3, h: Dictionary) -> void:
	var g = f.g
	var broken: bool = h.out[0].state == "broken"
	g.sfx.play("boneclack", clampf(.45 + h.E0 / 260.0, .45, 1.3), pt, randf_range(.88, 1.12))
	g.fx.chips(pt, int(3 + minf(22.0, h.share * 14.0)), COLOR, 2.4)
	if broken:
		g.sfx.play("bonebig" if h.E0 > 200.0 else "bone", 1.0, pt, 1.1)
		crumble(f, p, n)


## nothing lives in it any more: the ribs go piece by piece, every other bone flies to splinters
static func crumble(f: F, p, n: Vector3) -> void:
	p.crk = 0.0
	var up := Vector3(n.x, maxf(.5, n.y), n.z).normalized()
	if p.n == "chest" and p.smashed < 3:
		p.smashed += 1
		hole(f, p, n)
		for i in 2:
			f._gib("rib", p.tf.origin + Vector3(0, .06, 0), up, .3, randf_range(.8, 1.0))
		return
	f.say("The %s flies to pieces." % R.label(p.n))
	shatter(f, p, up)


## a limb comes off at its joint, with all that hangs on it
static func lose(f: F, name: String, v: Vector3) -> void:
	var p = f.P[name]
	if p.loose or p.gone:
		return
	var side: String = name.right(1)
	if p.leg:
		f.bad["leg_" + side] = true
		if not f.crawl:
			f.crawl = true
			f.limp(Vector3(f.root.v.x, -.2, f.root.v.z))
			f.up = maxf(f.up, 1.4)
	else:
		f.bad["arm_" + side] = true
		if side == ("R" if f.hand_side > 0 else "L"):
			f.disarm()
			f.act = {}
		elif not f.shd.is_empty():
			f.drop_shield()
		f.hand_side = 1 if f.arm_ok("R") else -1
	f.sever(name, v)


## nothing is left of this bone but splinters
static func shatter(f: F, p, n: Vector3) -> void:
	if p.gone or not p.b:
		return
	f.free_part(p, Vector3.ZERO)
	if p.j2:
		p.j2.dead = true
		p.j2 = null
	for k in p.kids:
		if f.P[k].j2:
			f.P[k].j2.dead = true
			f.P[k].j2 = null
	var at: Vector3 = p.b.p
	for w in (["shell", "shell", "shell", "bone"] if p.n == "head" else ["bone", "bone", "bone"]):
		f._gib(w, at, n, .25, randf_range(.7, 1.0))
	f.g.fx.chips(at, 30, COLOR, 3.6)
	p.loose = true
	p.gone = true
	f.sim.drop(p.b)
	p.b = null
	p.node.visible = false


## a hole in the ribs or the hip, without any flesh in it
static func hole(f: F, p, n: Vector3) -> void:
	var u: Vector3 = -(p.tf.basis.inverse() * n)
	u = Vector3(u.x, u.y * .4 + randf_range(-.4, .3), u.z).normalized()
	for q in f._hides(p):
		if q[0].has_meta("skin"):
			var cut := Mo.bite(q[0].mesh, q[1], u * p.h * .95, .105 * randf_range(.9, 1.15), randf() * 9.0)
			if cut:
				q[0].mesh = cut


## whatever held it together is gone: every bone falls on its own
static func die(f: F, text: String) -> void:
	if f.dead:
		return
	f.dead = true
	f.limp(f.root.v)
	for n in ["forearm_L", "forearm_R", "upperarm_L", "upperarm_R", "shin_L", "shin_R", "thigh_L", "thigh_R", "chest"]:
		var p = f.P[n]
		if not p.loose and not p.gone and randf() < .9:
			f.sever(n, f.root.v + Vector3(randf() - .5, randf() * .6, randf() - .5) * 1.4)
	f.g.sfx.play("bonefall", 1.1, f.P.belly.tf.origin, randf_range(.92, 1.08))
	f.g.heavy(f, .7)
	f.finish(text)


static func fall_hurt(f: F, v: float) -> void:
	if v < 6.6 or f.dead:
		return
	f.g.sfx.play("bonebig", 1.1, f.pos())
	f.say("The skeleton lands at %.1f m/s. Its shins break off." % v)
	for s in ["L", "R"]:
		lose(f, "shin_" + s, Vector3(randf() - .5, .5, randf() - .5) * 2.0)


# ---------------------------------------------------------------- its voice, its jaw, its teeth

## it has no throat: a dry hiss, and teeth that clatter
static func cry(f: F, lvl: int) -> void:
	if f.mute or f.dead or f.P.head.loose or f.cry_t > f.sim.time:
		return
	f.cry_t = f.sim.time + .8
	f.mouth_t = f.sim.time + .7
	f.g.sfx.play("bonehiss" if lvl > 0 else "bonejaw", .8, f.P.head.tf.origin, f.pitch)


static func jaw(f: F, dt: float) -> void:
	var j: Node3D = f.P.head.get_meta("jaw")
	var t: float = f.sim.time
	var open := .12
	if f.dead:
		open = .5
	elif f.snap > SHUT:
		open = .62
	elif f.snap > 0.0:
		open = 0.0
	elif f.mouth_t > t:
		open = .2 + .18 * sin(t * 47.0)
	j.rotation.z = lerpf(j.rotation.z, -open, 1.0 - exp(-dt * 30.0))


## how far it throws itself forward in a bite: back a little, then out
static func lunge(f: F) -> float:
	if f.snap <= 0.0:
		return 0.0
	return -.35 * smoothstep(SNAP, SHUT + .16, f.snap) if f.snap > SHUT + .16 else lerpf(1.0, -.35, smoothstep(SHUT, SHUT + .16, f.snap)) if f.snap > SHUT else smoothstep(0.0, SHUT, f.snap)


static func live(f: F, dt: float) -> void:
	f.weak = 1.0
	f.moan_t -= dt
	if f.moan_t <= 0.0:
		f.moan_t = randf_range(3.0, 7.0)
		if f.brain.get("near", false):
			cry(f, 1 if randf() < .6 else 0)
	if f.snap > 0.0:
		var was := f.snap
		f.snap = maxf(0.0, f.snap - dt)
		if f.rag:
			f.snap = 0.0
		elif was > SHUT and f.snap <= SHUT:
			_teeth(f)


## the jaws close on whatever part is in front of them
static func _teeth(f: F) -> void:
	var t: F = f.brain.get("prey")
	var hd: Transform3D = f.P.head.tf
	var mouth := hd * Vector3(.09, -.06, 0)
	f.g.sfx.play("bonebite", .9, mouth, f.pitch)
	if not t or not t.on:
		return
	var best := {}
	for n in t.P:
		var p = t.P[n]
		if not p.b or p.loose or p.gone:
			continue
		for to: Vector3 in [p.b.p, p.b.to_w(p.b.ca[0]), p.b.to_w(p.b.cb[0])]:
			var u := (to - mouth).normalized()
			var s := S.ray(p.b, mouth - u * .08, u, .36, .03)
			if s >= 0.0 and (best.is_empty() or s < best.s):
				best = {s = s, p = p, u = u}
	if best.is_empty():
		return
	var at: Vector3 = mouth + best.u * (best.s - .08)
	var w := TEETH.duplicate()
	w.M = t.C.M
	w.tough = t.tough
	var h := t.strike_at(best.p, at, w, 5.0, 5.2, best.p.b.to_l(at).z)
	h.edged = false
	var was := t.rag
	var j: Vector3 = best.u * 34.0
	t.land(best.p, null, {k = "limb", name = "bite of the skull"}, at, best.u, 5.0, 5.2, h, {sharp = true, by_hand = true, melee = true, j = j})
	t.carry(j, at, was)
	f.g.Mind.struck(t, f, f.g)


## it has no arms left, or no legs: it comes for you all the same, and bites
static func think(f: F, you: F, dt: float, d: Vector3, dist: float) -> Vector3:
	var b := f.brain
	b.prey = you
	if not you.on or you.dead:
		return Vector3.ZERO
	f.turn_to(atan2(-d.z, d.x), 5.0 if not f.crawl else 2.6, 4.5 if not f.crawl else 2.2, dt)
	var ahead: bool = f.fwd().dot(d.normalized()) > .75
	# lying down the head is a good way in front of the hips
	var near: float = (1.35 if you.rag or you.crawl else 1.15) if f.crawl else .8
	if f.snap > 0.0:
		return f.fwd() * (2.4 if f.snap < SHUT + .2 and f.snap > SHUT - .05 and dist > near * .6 else 0.0)
	if dist < near + .25 and ahead and b.rest <= 0.0 and absf(you.y - f.y) < .8:
		f.snap = SNAP
		b.rest = randf_range(.5, 1.1) + SNAP
		return Vector3.ZERO
	var pace: float = .55 + .4 * f.arms() if f.crawl else 2.9
	if dist < near:
		return f.fwd() * (-.4 if dist < near * .6 else 0.0)
	return preload("res://scripts/brain.gd")._route(f, f.fwd() * pace, dt) if ahead else f.fwd() * pace * .3
