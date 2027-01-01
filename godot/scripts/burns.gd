extends RefCounted
## What fire does to people and trolls. Heat is counted for each part of the body: first the clothes catch, then the skin burns,
## then the flesh under it. Pain comes long before death. Water, earth, your hands or rolling on the ground put it out.

const R := preload("res://scripts/rules.gd")
const S := preload("res://scripts/solver.gd")

## seconds in a full flame until: the skin is red, it blisters, the flesh is burnt, nothing is left of it
const DEEP := [.5, 2.2, 6.0, 15.0]
const CLOTH_T := 9.0 ## how long the clothes on one part burn
## what you wear: how easily it catches, how much heat gets through to the skin
const WEAR := {"": [1.0, 1.0], "leather": [.5, .55], "chain": [.55, .85], "plate": [.22, .45]}
const BIG := ["chest", "belly", "head"]


static func worn(f, n: String) -> String:
	for s in f.worn:
		if R.SLOTS[s].has(n) and f.worn[s].kind != "leather":
			return f.worn[s].kind
	for s in f.worn:
		if R.SLOTS[s].has(n):
			return f.worn[s].kind
	return ""


static func thick(f) -> float:
	return 1.0 if f.kind == "man" else 3.4


static func tick(fire, dt: float) -> void:
	var g = fire.g
	var i := 0
	for f in fire.everyone():
		i += 1
		if not f.on:
			continue
		if not f.flames.is_empty():
			_aflame(fire, f, dt)
		if (fire._turn + i) % 6 == 0:
			_heat(fire, f, dt * 6.0)


## what the flames round him do to him
static func _heat(fire, f, dt: float) -> void:
	if f.bony: # bare bone does not burn
		return
	var near: Array = fire.flames_near(f.pos() + Vector3(0, .8 * f.C.size, 0), 2.4 * f.C.size, f)
	var any: bool = not f.flames.is_empty()
	if near.is_empty() and not any:
		if not f.singe.is_empty():
			for n in f.singe.keys():
				f.singe[n] -= dt * .15
				if f.singe[n] <= 0.0:
					f.singe.erase(n)
		return
	for n in f.P:
		var p = f.P[n]
		if p.gone or p.loose or not p.b:
			continue
		var at: Vector3 = p.tf.origin
		var q: float = fire.heat_at(at, near) if not near.is_empty() else 0.0
		if f.flames.has(n):
			q += .62
		elif any: # from one part to the next, upwards most
			for m in f.flames:
				if p.par == m or f.P[m].par == n:
					q += (.19 if at.y > f.P[m].tf.origin.y - .05 else .08) * (.35 if f.rag and f.out <= 0.0 and not f.dead else 1.0)
		if q < .05:
			continue
		var w: Array = WEAR[worn(f, n)]
		if not f.flames.has(n) and not fire.under_water(at):
			f.singe[n] = f.singe.get(n, 0.0) + q * dt * w[0] * (.45 if f.kind == "troll" else 1.0) / (1.0 + 2.5 * f.soaked)
			if f.singe[n] > .55 and f.charred.get(n, 0.0) < DEEP[3]:
				catch(fire, f, n)
		if not f.dead or f.charred.get(n, 0.0) < DEEP[2]:
			sear(fire, f, p, q * dt * w[1])


static func catch(fire, f, n: String) -> void:
	var g = fire.g
	if f.flames.has(n) or f.P[n].gone or f.soaked > .8:
		return
	if f.flames.is_empty():
		g.sfx.play("ignite", .6, f.P[n].tf.origin, 1.15)
		f.fire_t = 0.0
		if not f.dead:
			f.cry(3, "fire" if f.kind == "man" else "")
			f.say("%s %s on fire!" % [f.it(), "are" if f.me else "is"])
		if f.me:
			g.hud.tip("You burn! Hold Ctrl to beat the flames out with your hands, or get into water")
		f.wake()
	f.flames[n] = CLOTH_T * randf_range(.8, 1.2)
	f.singe[n] = 0.0


## a moment of burning
static func _aflame(fire, f, dt: float) -> void:
	var g = fire.g
	f.fire_t += dt
	var less: float = 1.0 + 1.6 * fire.rain
	# hands that beat, or a body that rolls over
	if not f.dead and f.out <= 0.0:
		if f.rag:
			less += 3.4 * minf(1.0, f.P.chest.b.w.length() * .5) if f.P.chest.b else 0.0
		elif f.duck > .6 and f.arms() > 0 and f.root.v.length() < 1.5:
			less += 1.6 * f.arms()
			if f.me:
				var k := sin(f.fire_t * 17.0)
				var at: Vector3 = f.P[f.flames.keys()[0]].tf.origin
				f.hold_r = at + f.fwd() * .16 + Vector3(0, k * .1, 0) + f.right() * .05
				f.hold_l = at + f.fwd() * .16 - Vector3(0, k * .1, 0) - f.right() * .05
		elif f.root.v.length() > 3.0:
			less = maxf(.5, less - .35) # running fans it
	for n in f.flames.keys():
		var p = f.P[n]
		var at: Vector3 = p.tf.origin
		f.flames[n] -= dt * less * (1.0 if f.kind == "man" else .8)
		if fire.under_water(at) or f.y < -.3 and fire.sim.hills and f.duck > .5:
			f.flames[n] = 0.0
			f.soaked = 1.0
		if f.flames[n] <= 0.0 or p.gone or p.loose:
			f.flames.erase(n)
			f.singe[n] = -1.2 # what has burnt once does not catch again at once
	if f.flames.is_empty():
		g.sfx.play("sizzle", .4, f.pos() + Vector3(0, 1, 0))
		if f.kind == "man" and not f.dead and f.cry_l == f.CRY.man_fire[0]:
			f._silence(.7)
			f.moan_t = 1.0
		if f.me and not f.dead:
			g.hud.tip("The flames are out")
		return
	for s in f.worn.keys(): # leather and straps burn away
		var q: Dictionary = f.worn[s]
		if R.SLOTS[s].any(func(n): return f.flames.has(n)):
			q.dam += dt * (.06 if q.kind == "leather" else .012)
			if q.dam >= 1.0:
				f.say("%s %s burns away." % [f.own(), q.name])
				f.strip(s)
	# and he sets fire to what he touches
	f.warm_t -= dt
	if f.warm_t <= 0.0:
		f.warm_t = .2
		fire.warm(f.P.chest.tf.origin, .35 + .08 * f.flames.size(), .2, .9)


## x: seconds of a full flame on the bare skin
static func sear(fire, f, p, x: float) -> void:
	var g = fire.g
	var n: String = p.n
	var was: float = f.charred.get(n, 0.0)
	var now := was + x / thick(f)
	f.charred[n] = now
	p.dmg = maxf(p.dmg, minf(1.0, now / DEEP[2] * .8))
	fire.look.scorch(f, p, now)
	if f.dead:
		return
	# what is burnt through no longer hurts
	f._hurts(x / thick(f) * (8.5 if now < DEEP[2] else 2.0) * (1.3 if n in BIG else .8))
	f.hurt = minf(1.0, f.hurt + x / thick(f) * .012)
	# fire closes wounds, and dries you out
	if f.bleed > 0.0:
		var b: float = f.bleed
		f.bleed = maxf(0.0, f.bleed - x * (.1 if f.wound == n else .012))
		if f.me and b > .02 and f.bleed <= .02:
			g.hud.tip("The heat has closed your wound")
	if now > DEEP[1]:
		f.blood -= x * (.03 if f.kind == "man" else .1)
	for i in DEEP.size():
		if was < DEEP[i] and now >= DEEP[i]:
			_stage(fire, f, p, i)


static func _stage(fire, f, p, i: int) -> void:
	var g = fire.g
	var what := R.label(p.n)
	var me: bool = f.me
	if i == 1:
		g.sfx.play("sizzle", .45, p.tf.origin, randf_range(.85, 1.15))
		f.cry(3 if randf() < .6 else 2, "fire" if f.kind == "man" and not f.flames.is_empty() else "")
		if me:
			f.say("Your %s blisters." % what)
	elif i == 2:
		g.sfx.play("sizzle", .7, p.tf.origin, .8)
		f.cry(3, "fire" if f.kind == "man" else "")
		if me or p.n in BIG:
			f.say("%s %s is burnt to the flesh." % [f.own(), what])
		if p.n == "chest" or p.n == "head":
			if f.dying <= 0.0:
				f.dying = 9.0 * pow(f.will, .6) * (1.0 if f.kind == "man" else 2.0)
				f.say("%s %s fire. The lungs are burnt." % [f.it(), "breathe" if me else "breathes"])
		elif p.limb:
			lame(f, p)
	elif i == 3 and p.limb:
		f.say("Nothing is left of %s %s but bone." % [f.own(), what])


## muscles that are cooked no longer pull
static func lame(f, p) -> void:
	var side: String = p.n.right(1)
	if p.leg:
		if not f.bad.has("leg_" + side):
			f.bad["leg_" + side] = true
			f.say("%s leg gives way." % f.own())
			f.crawl = true
			if not f.rag:
				f.limp(f.root.v)
				f.up = 1.6
		return
	if f.bad.has("arm_" + side):
		return
	f.bad["arm_" + side] = true
	if side == ("R" if f.hand_side > 0 else "L"):
		if f.arm != "":
			f.disarm()
	elif not f.shd.is_empty():
		f.drop_shield()
	f.hand_side = 1 if f.arm_ok("R") else -1


## a flame is pressed against him: a torch, a burning beam
static func touch(fire, f, p, much: float) -> void:
	if p.gone or p.loose or f.bony:
		return
	var w: Array = WEAR[worn(f, p.n)]
	sear(fire, f, p, much * w[1])
	f.singe[p.n] = maxf(0.0, f.singe.get(p.n, 0.0)) + much * .6 * w[0] * (.45 if f.kind == "troll" else 1.0)
	if f.singe[p.n] > .55:
		catch(fire, f, p.n)


# ---------------------------------------------------------------- what he does when he burns

## the way he runs, or null when he still has his wits about him
static func panic(fire, f, dt: float) -> Variant:
	var g = fire.g
	if f.flames.is_empty() or f.dead or f.crip or f.me:
		return null
	var b: Dictionary = f.brain
	if f.rag:
		roll(f, dt)
		if f.out <= 0.0:
			f.up = maxf(f.up, .25) # he stays down until it is out
		return null
	if b.get("dummy", false) or not f.ready() or f.blend > 0.0:
		return null
	f.act = {}
	f.guard = {}
	b.near = false
	if b.get("mood", "") in ["calm", "wary"]:
		b.mood = "wary"
		b.wary_t = 9.0
		b.sleeps = false
	if fmod(f.fire_t, 1.3) < dt:
		f.cry(3, "fire" if f.kind == "man" else "")
	var land = g.land
	var to := Vector3.INF
	if fire.sim.hills and land.has_method("stream_x"):
		var z: float = f.root.p.z
		var w := Vector3(land.stream_x(z), 0, z)
		if absf(w.x - f.root.p.x) < 24.0:
			to = w
	# whoever keeps his head throws himself down and rolls
	var wits: float = 1.0 + (1.0 - f.skill) * 2.6
	if to == Vector3.INF and f.fire_t > wits and f.kind == "man":
		f.limp(f.root.v + f.fwd() * .6)
		f.up = 1.5
		f.say("%s throws himself down and rolls." % f.title)
		return Vector3.ZERO
	var go := Vector3.ZERO
	if to != Vector3.INF:
		go = (to - f.root.p) * Vector3(1, 0, 1)
	else:
		if not b.has("run_a") or fmod(f.fire_t, .9) < dt:
			b.run_a = f.yaw + randf_range(-1.3, 1.3)
		go = Vector3(cos(b.run_a), 0, -sin(b.run_a))
	if go.length() < .8:
		f.duck = move_toward(f.duck, 1.0, dt * 4.0) # into the water with him
		return Vector3.ZERO
	go = go.normalized()
	f.turn_to(atan2(-go.z, go.x), 8.0, 7.0, dt)
	f.look = f.fwd()
	# hands over the head
	if f.kind == "man":
		var h: Vector3 = f.P.head.tf.origin
		var k := sin(f.fire_t * 19.0) * .09
		if f.arm_ok("L") and f.shd.is_empty():
			f.hold_l = h - f.right() * .28 + Vector3(0, .12 + k, 0)
	return go * (4.9 if f.kind == "man" else 3.4) * f.weak * (1.0 - f.limpy)


## over and over on the ground
static func roll(f, dt: float) -> void:
	if f.out > 0.0 or f.dead or f.crip:
		return
	var c = f.P.chest.b
	if not c or c.im == 0.0:
		return
	var ax: Vector3 = (f.P.head.tf.origin - f.P.belly.tf.origin).normalized()
	var way: float = 1.0 if int(f.fire_t * .55) % 2 == 0 else -1.0
	for n in ["chest", "belly", "thigh_L", "thigh_R"]:
		var b = f.P[n].b
		if b and b.im > 0.0:
			b.w += ax * (way * 6.5 - b.w.dot(ax)) * minf(1.0, dt * 9.0)
			b.v += ax.cross(Vector3.UP) * -way * 2.2 * dt
