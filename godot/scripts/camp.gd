extends RefCounted
## What stands in the valley and who lives there. Everything is built from the same parts you build with, so everything can be broken.

const Vale := preload("res://scripts/vale.gd")
const FIRST := 5000 ## the numbers of these parts begin here, far from yours
const C := Vale.CAMP
const SIDES := 22
const GATE := Vector3(-5.4, 0, 0) ## just outside the gate
const GATE_IN := Vector3(-8.0, 0, 0)
const KING := Vector3(-28.0, 0, 0)


static func _dir(a: float) -> Vector3:
	return Vector3(cos(a), 0, sin(a))


## the hole at the back, where the wood has rotted
static func gap(out := 0.0) -> Vector3:
	return C + _dir(PI + .29 + .075) * (Vale.CAMP_R + out)


## {parts, links}, all marked as belonging to the camp
static func plan(land: Vale) -> Dictionary:
	var ps := []
	var ls := []
	var add := func(p: Dictionary) -> Dictionary:
		p.id = FIRST + ps.size()
		p.camp = true
		p.dug = p.get("dug", true)
		ps.append(p)
		return p
	var wall := func(a: Vector3, b: Vector3, h: float, th: float, mat: String, stakes := false):
		return add.call({k = "wall", mat = mat, h = h, th = th, dig = true, stakes = stakes, a = [a.x, a.y, a.z], b = [b.x, b.y, b.z]})
	var post := func(a: Vector3, h: float, t: float, mat := "Oak"):
		return add.call({k = "beam", mat = mat, t = t, dig = true, a = [a.x, a.y, a.z], b = [a.x, a.y + h, a.z]})
	var nail := func(p: Dictionary, q: Dictionary, at: Vector3):
		ls.append({k = "nail", p = p.id, q = q.id, at = [at.x, at.y, at.z], col = "none"})
	# the ring of stakes. Open towards the path, and rotten in one place at the back
	var w := TAU / SIDES
	for i in range(1, SIDES):
		var a := C + _dir((i - .5) * w) * Vale.CAMP_R
		var b := C + _dir((i + .5) * w) * Vale.CAMP_R
		if i == SIDES / 2 + 1:
			b = a.lerp(b, .56)
		wall.call(a, b, 2.7 + .25 * (i * 7 % 3), .26, "Pine", true)
	var g0 := C + _dir(-.5 * w) * (Vale.CAMP_R + .15)
	var g1 := C + _dir(.5 * w) * (Vale.CAMP_R + .15)
	var p0 = post.call(g0, 4.0, 34)
	var p1 = post.call(g1, 4.0, 34)
	var top = add.call({k = "beam", mat = "Oak", t = 30, dig = false, dug = false, a = [g0.x, 3.85, g0.z - .7], b = [g1.x, 3.85, g1.z + .7]})
	nail.call(top, p0, Vector3(g0.x, 3.85, g0.z))
	nail.call(top, p1, Vector3(g1.x, 3.85, g1.z))
	# three huts, open to the fire
	for h in [[Vector3(-21.0, 0, -8.6), 1.0], [Vector3(-22.5, 0, 8.4), -1.0], [Vector3(-13.6, 0, -8.2), 1.0]]:
		var o: Vector3 = h[0]
		var s: float = h[1] # which way it opens, in z
		var l = wall.call(o + Vector3(-1.9, 0, -1.3 * s), o + Vector3(-1.9, 0, 1.3 * s), 2.0, .14, "Pine")
		var r = wall.call(o + Vector3(1.9, 0, -1.3 * s), o + Vector3(1.9, 0, 1.3 * s), 2.0, .14, "Pine")
		wall.call(o + Vector3(-1.8, 0, -1.4 * s), o + Vector3(1.8, 0, -1.4 * s), 2.0, .14, "Pine")
		var roof = add.call({k = "platform", mat = "Pine", h = 2.17, legs = false, dug = false, a = [o.x - 2.25, 2.17, o.z - 1.75], b = [o.x + 2.25, 2.17, o.z + 1.75]})
		for q in [[l, -1.9], [r, 1.9]]:
			for z in [-1.0, 1.0]:
				nail.call(roof, q[0], o + Vector3(q[1], 2.02, z))
	# the seat of the one who rules here
	wall.call(KING + Vector3(0, 0, -2.0), KING + Vector3(0, 0, 2.0), .36, 2.8, "Stone")
	wall.call(KING + Vector3(-1.0, .36, -.55), KING + Vector3(-1.0, .36, .55), 1.9, .2, "Oak")
	wall.call(KING + Vector3(-.65, .36, -.45), KING + Vector3(-.65, .36, .45), .5, .55, "Oak")
	for z in [-2.6, 2.6]:
		post.call(KING + Vector3(-.4, 0, z), 3.4, 20)
	# a place to look over the wall
	var hi = add.call({k = "platform", mat = "Oak", h = 3.1, legs = true, dug = false, a = [-12.6, 3.1, 5.2], b = [-9.8, 3.1, 8.0]})
	for x in [-12.48, -9.92]:
		for z in [5.32, 7.88]:
			var l = post.call(Vector3(x, 0, z), 2.93, 24)
			nail.call(hi, l, Vector3(x, 2.94, z))
	add.call({k = "stairs", mat = "Oak", h = 3.1, w = 1.2, a = [-17.3, 0, 6.6], b = [-12.8, 0, 6.6]})
	# what is left of a stone house, a long way off
	var r: Vector3 = land.ruin
	var rng := RandomNumberGenerator.new()
	rng.seed = land.sd
	for q in [[-5.2, -3.2, -2.0, -3.2], [-1.9, -3.2, 1.4, -3.2], [1.6, -3.2, 4.6, -3.2], [-5.2, 3.2, -2.2, 3.2], [1.2, 3.2, 4.6, 3.2], [-5.3, -2.9, -5.3, -.2], [-5.3, .1, -5.3, 2.9], [4.7, -2.9, 4.7, -.9]]:
		wall.call(r + Vector3(q[0], 0, q[1]), r + Vector3(q[2], 0, q[3]), rng.randf_range(.9, 3.0), .5, "Stone")
	return {parts = ps, links = ls}


## who lives where: [outfit, where, which way he looks, what he does, points of his round]
static func people(land: Vale) -> Array:
	var x0 := land.stream_x(land.trail_z(70.0)) + 13.0
	var ford := land.on(x0, land.trail_z(x0) + 2.4)
	var out := [
		{who = "vagrant", at = land.on(122.0, land.trail_z(122.0)), yaw = 0.0, round = [land.on(122.0, land.trail_z(122.0)), land.on(104.0, land.trail_z(104.0))]},
		{who = "raider", at = ford + Vector3(-.4, 0, 1.4), look = ford, fire = true},
		{who = "vagrant", at = ford + Vector3(-1.0, 0, -1.3), yaw = 0.0},
		{who = "knight", at = land.ruin + Vector3(-2.5, 0, .4), yaw = 0.0, name = "The knight of the ruin"},
		{who = "troll", at = land.den, yaw = 0.0},
		{who = "soldier", at = Vector3(-4.2, 0, -2.3), yaw = 0.0},
		{who = "raider", at = Vector3(-4.2, 0, 2.4), yaw = 0.0},
		{who = "raider", at = C + Vector3(1.5, 0, 1.4), look = C},
		{who = "vagrant", at = C + Vector3(-1.2, 0, 1.6), look = C},
		{who = "soldier", at = Vector3(-14, 0, -4.5), yaw = 0.0, round = [Vector3(-14, 0, -4.5), Vector3(-25, 0, -5), Vector3(-26, 0, 4.5), Vector3(-15, 0, 4.0)]},
		{who = "king", at = KING + Vector3(.35, .36, 0), yaw = 0.0, name = "The king of the valley"},
	]
	for p in out:
		if p.has("look"):
			var d: Vector3 = p.look - p.at
			p.yaw = atan2(-d.z, d.x)
	return out


## what lies about: [what, where]. Chests give something when you open them
static func chests(land: Vale) -> Array:
	var x0 := land.stream_x(land.trail_z(70.0)) + 13.0
	return [
		{at = land.on(x0 + 2.0, land.trail_z(x0) + 4.4), yaw = .4, give = "cloth"},
		{at = land.ruin + Vector3(-4.4, 0, -2.2), yaw = .2, give = "mail"},
		{at = Vector3(-21.9, 0, -9.3), yaw = 0.0, give = "cloth"},
		{at = Vector3(-23.3, 0, 9.1), yaw = PI, give = "plate"},
	]


const ARMS := [["spear", Vector3(-14.9, .1, -8.0)], ["spear", Vector3(-14.6, .1, -7.8)], ["axe", Vector3(-12.9, .1, -8.3)], ["mace", Vector3(-12.5, .1, -7.9)], ["axe", Vector3(-20.1, .1, -8.3)]]
