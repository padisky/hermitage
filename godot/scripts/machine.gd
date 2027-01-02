extends RefCounted
## The blueprint (plain data you edit and save, the same format as the browser version) and how it turns into bodies and joints.

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const Flex := preload("res://scripts/flex.gd")
const Iron := preload("res://scripts/iron.gd")
const Blades := preload("res://scripts/blades.gd")


class Live: ## one part while the machine exists
	var p := {}
	var body: S.Body = null ## of what bends: the piece in its middle
	var segs: Array[S.Body] = [] ## what bends: all its pieces, from one end to the other
	var bones: Skeleton3D = null ## and what bends its picture, see Mo.supple()
	var frame: S.Body = null
	var node: Node3D = null
	var node2: Node3D = null
	var host: S.Body = null ## pulleys ride on something
	var loc := Vector3.ZERO
	var used := false
	var dam := 0.0
	var prised := 0.0 ## how far a goblin has got with pulling it off
	var cells := PackedFloat32Array() ## walls and platforms: the damage of each piece of plank, see grid()
	var cuts: Array = [] ## notches and dents, only to look at: {p, n, d, w, c, r, dent, sd}
	var felt := 0.0 ## how near to breaking it is, as one hears it
	var used_to := 0.0 ## the same over the last second
	var tense := 0.0 ## and for how many more seconds it groans
	var stale := false ## it has to be drawn again
	var gave := 0.0 ## iron: so many radians it has bent since somebody last asked
	var gave_at := Vector3.ZERO
	var tears := false
	var kerfs: Array = [] ## where a saw is on its way through: [{at, deep, u}]
	var felt_by := {} ## a blade: what it cut just now -> until when it lets go of it
	var beaten := 0 ## bent iron: so many blows of the repair hammer it has had
	var beat := 0 ## and for so many more ticks it still gives way, see mend.gd
	var bent: Array = [] ## iron that is bent and one stiff body again: where its pieces are, [{off, bl, p, q}]
	var shown_p := Vector3.INF
	var shown_q := Quaternion.IDENTITY


class LiveLink:
	var l := {}
	var j: S.Joint = null
	var r: S.Rope = null
	var a: S.Body = null
	var local := Vector3.ZERO
	var node: Node3D = null


var parts: Array = []
var links: Array = []
var next := 1
var sim: S
var live := {}
var live_links: Array[LiveLink] = []
var made := Callable() ## (Live) called for every new part, so the game can draw it
var lost := Callable() ## (Live)
var parted := Callable() ## (Rope, Body): a rope loses its hold because this body is gone
var _piece := 1000000
var origin := {} ## the number of a broken piece -> the part of the plan it comes from
# what the last blow did, for whoever struck it
var took := 0.0 ## the J it took to break something
var bit := 0.0 ## how much of a part, or of one plank, is broken now
var cracked := false ## it is half through since this blow
var _fresh_bits: Array[S.Body] = []
var heirs: Array = [] ## what the broken part has turned into
var limber := false ## does wood bend? Only while you play
var limber_t := 0.0
var loose_t := 0.0
var turning: Array = [] ## groups of bodies that turn as one: axles with the gears and wheels on them


# ---------------------------------------------------------------- plain data

static func v(a) -> Vector3:
	return a if a is Vector3 else Vector3(a[0], a[1], a[2])


static func arr(x: Vector3) -> Array:
	return [snappedf(x.x, .001), snappedf(x.y, .001), snappedf(x.z, .001)]


func part(id) -> Dictionary:
	for p in parts:
		if int(p.id) == int(id):
			return p
	return {}


## mine: only what you built, not the camp
func to_text(mine := false) -> String:
	if mine:
		var theirs := {}
		for p in parts:
			if p.get("camp", false):
				theirs[int(p.id)] = true
		if not theirs.is_empty():
			return JSON.stringify({parts = parts.filter(func(p): return not theirs.has(int(p.id))), links = links.filter(func(l): return l.has("nodes") or not theirs.has(int(l.p)) and not theirs.has(int(l.q))), next = next})
	return JSON.stringify({parts = parts, links = links, next = next})


func from_text(s: String) -> bool:
	var d = JSON.parse_string(s)
	if not (d is Dictionary and d.has("parts") and d.has("links")):
		return false
	parts = d.parts
	links = d.links
	next = 1
	for p in parts:
		p.id = int(p.id)
		if not p.get("camp", false):
			next = maxi(next, p.id + 1)
	return true


static func flat(p: Dictionary) -> bool:
	return p.k == "platform" or p.k == "wall" or p.k == "stairs"


static func boxy(p: Dictionary) -> bool:
	return flat(p) or (p.k == "beam" and p.get("t2", p.get("t", 0)) != p.get("t", 0))


static func solid(p: Dictionary) -> bool:
	return p.k in ["beam", "log", "stone", "platform", "wall", "stairs"]


static func gear_r(p: Dictionary) -> float:
	return .34 if p.get("k") == "winch" else p.rad if p.has("rad") else p.teeth * .014


## how thick it is along its axle
static func gear_w(p: Dictionary) -> float:
	return p.get("wide", .1)


static func is_wheel(p: Dictionary) -> bool:
	return p.get("wheel", false)


## which way its axle points. A wheel with a crank always drives forward: to the right, or away from you
static func gear_n(p: Dictionary) -> Vector3:
	var n := v(p.n)
	if not is_wheel(p):
		return n
	var go := n.cross(Vector3.UP)
	return n if (go.x + go.z * .01 > 0.0) != p.get("back", false) else -n


static func turn_q(n: Vector3) -> Quaternion:
	return Quaternion(Vector3.BACK, n) if n.z > -.999 else Quaternion(Vector3.UP, PI)


static func axle_n(p: Dictionary) -> Vector3:
	return (v(p.b) - v(p.a)).normalized()


## what turns: gears, wheels and axles
static func spins(p: Dictionary) -> bool:
	return p.get("k", "") in ["gear", "axle"]


## does this gear, wheel or other axle sit on the axle and turn with it?
static func on_axle(ax: Dictionary, p: Dictionary) -> bool:
	var n := axle_n(ax)
	var long := v(ax.a).distance_to(v(ax.b))
	if p.k == "axle":
		var s := (v(p.a) - v(ax.a)).dot(n)
		var e := (v(p.b) - v(ax.a)).dot(n)
		var off := v(p.a) - v(ax.a) - n * s
		return absf(axle_n(p).dot(n)) > .995 and off.length() < .05 and maxf(s, e) > -.05 and minf(s, e) < long + .05
	if p.k != "gear" or absf(v(p.n).dot(n)) < .995:
		return false
	var d := v(p.a) - v(ax.a)
	var at := d.dot(n)
	var spare := gear_w(p) * .5 + (.5 if int(p.get("on", 0)) == int(ax.id) else .05)
	return (d - n * at).length() < .05 and at > -spare and at < long + spare


## what an axle turns in: [[part, where]]. An empty part is the ground, for an axle that stands upright. What is nailed to the
## axle turns with it instead
func bearings(ax: Dictionary) -> Array:
	var out := []
	var id := int(ax.get("id", 0))
	var along := {}
	for l in links:
		if id > 0 and not l.has("nodes") and l.k != "hinge" and (int(l.p) == id or int(l.q) == id):
			along[int(l.q) if int(l.p) == id else int(l.p)] = true
	var a := v(ax.a)
	var n := axle_n(ax)
	var long := a.distance_to(v(ax.b))
	for q in parts:
		if q.k in ["beam", "log", "wall", "platform"] and not along.has(int(q.id)):
			var at = touching(ax, q)
			if at != null:
				out.append([q, a + n * clampf((at - a).dot(n), 0.0, long)])
	if absf(n.y) > .8:
		var low := a if a.y < ax.b[1] else v(ax.b)
		if low.y < pit_floor(low) + .08:
			out.append([{}, low])
	return out


## do two gears, wheels or axles turn as one?
static func one_axle(p: Dictionary, q: Dictionary) -> bool:
	if p.k == "gear" and q.k == "gear":
		return int(p.get("shaft", p.id)) == int(q.get("shaft", q.id))
	return on_axle(p, q) if p.k == "axle" else on_axle(q, p)


## Everything that turns as one with this gear, wheel or axle: what sits on the same axle, and what is nailed to any of it, and
## to that again. `still`: the parts it turns in. When they are among the riders too, nothing can turn
func riders(id, still := {}) -> Dictionary:
	var g := {int(id): true}
	var todo := [part(id)]
	while not todo.is_empty():
		var p: Dictionary = todo.pop_back()
		var on := part(part(p.get("shaft", p.id)).get("on", 0)) if p.k == "gear" else {}
		if not on.is_empty() and on.k != "axle":
			still[int(on.id)] = true
		if p.k == "axle":
			for x in bearings(p):
				still[int(x[0].get("id", 0))] = true
		for q in parts:
			if spins(q) and not g.has(int(q.id)) and one_axle(p, q):
				g[int(q.id)] = true
				todo.append(q)
	todo = g.keys()
	while not todo.is_empty():
		var i: int = todo.pop_back()
		for l in links:
			if l.has("nodes") or l.k == "hinge" or (int(l.p) != i and int(l.q) != i):
				continue
			var o := int(l.q) if int(l.p) == i else int(l.p)
			if not g.has(o) and not (l.k == "lock" and still.has(o)):
				g[o] = true
				if o and not still.has(o):
					todo.append(o)
	return g


## is anything built onto a gear, wheel or axle?
func has_arms() -> bool:
	return links.any(func(l): return not l.has("nodes") and l.k == "nail" and (spins(part(l.p)) or spins(part(l.q))))


## is it nailed to something that stands still, so that it cannot turn at all?
func jammed(id) -> bool:
	var still := {0: true}
	var g := riders(id, still)
	return g.keys().any(func(i): return still.has(i) or part(i).get("dug", false))


## The gear, wheel or axle that a new part is built onto, so that it turns along: {id, at}, or empty. Whatever starts on one is,
## unless one of its ends is on something that stands still. Whatever only lies against a gear or wheel is, when nothing else
## holds it. An axle that a part only crosses goes on turning in it
func hub_for(p: Dictionary, fresh := true) -> Dictionary:
	if not solid(p) or p.get("dug", false):
		return {}
	var best := {}
	for q in parts:
		if not spins(q) or int(q.get("on", 0)) == int(p.id) or linked(p.id, q.id):
			continue
		var at = touching(p, q)
		if at == null:
			continue
		# it starts right on the axle, or its end lies against the gear
		var from: bool = fresh and p.k in ["beam", "log"] and meet(_dot(p.a, .01 if q.k == "axle" else maxf(p.t, p.get("t2", p.t)) / 100.0), q).get("d", 1.0) < .01
		if q.k == "axle" and not from and not (fresh and p.k == "stone"):
			continue
		var d := v(p.a).distance_to(at) - (100.0 if from else 0.0)
		if best.is_empty() or d < best.d:
			best = {id = int(q.id), at = at, from = from, d = d}
	if best.is_empty():
		return {}
	best.still = {}
	best.along = riders(best.id, best.still)
	for q in parts:
		if int(q.id) != int(p.id) and solid(q) and touching(p, _inset(q)) != null: # not past its end: gears sit on top of posts
			if (not best.from or touching(_dot(p.b), q) != null or meet(_dot(p.a, .01), q).get("d", 1.0) < 0.0) and _stands(q, best):
				return {}
	return best


## does this part stand still when the hub turns? It does when it is nailed, over others too, to the earth or to what holds the hub
func _stands(q: Dictionary, hub: Dictionary) -> bool:
	var g := {int(q.id): true}
	var todo := [int(q.id)]
	while not todo.is_empty():
		var i: int = todo.pop_back()
		if hub.along.has(i) and not hub.still.has(i):
			continue
		if not i or hub.still.has(i) or part(i).get("dug", false):
			return true
		for l in links:
			if not l.has("nodes") and (int(l.p) == i or int(l.q) == i):
				var o := int(l.q) if int(l.p) == i else int(l.p)
				if not g.has(o):
					g[o] = true
					todo.append(o)
	return false


static func _dot(at, wide := .1) -> Dictionary:
	return {k = "stone", size = wide * 100.0, a = at}


static func ax_q(p: Dictionary) -> Quaternion:
	var d := (v(p.b) - v(p.a)).normalized()
	if p.get("q") != null:
		var o := Quaternion(p.q[0], p.q[1], p.q[2], p.q[3])
		o = Quaternion((o * Vector3.RIGHT).normalized(), d) * o
		return o * Quaternion(Vector3.RIGHT, PI / 2) if p.get("roll", false) else o
	return Quaternion(Vector3.RIGHT, d) if d.x > -.99999 else Quaternion(Vector3.UP, PI)


static func rot_q(p: Dictionary) -> Quaternion:
	var r = p.get("rot")
	return Quaternion(r[0], r[1], r[2], r[3]) if r != null else Quaternion.IDENTITY


static func thick(p: Dictionary) -> float:
	return p.get("th", .16 if p.k == "platform" else .4 if p.mat == "Stone" else .2)


## where a flat or square part is: {c, q, o: [middles], h: [half sizes]}
static func shape(p: Dictionary) -> Dictionary:
	var a := v(p.a)
	var b := v(p.b)
	var c := (a + b) * .5
	if p.k == "beam":
		return {c = c, q = ax_q(p), o = [Vector3.ZERO], h = [Vector3(a.distance_to(b) * .5, p.t / 200.0, p.get("t2", p.t) / 200.0)]}
	var d := b - a
	var length := maxf(.1, Vector2(d.x, d.z).length())
	var yaw := 0.0 if p.k == "platform" else atan2(-d.z, d.x)
	var th := thick(p)
	if p.k == "platform":
		return {c = Vector3(c.x, a.y - th * .5, c.z), q = rot_q(p), o = [Vector3.ZERO], h = [Vector3(maxf(.1, absf(d.x) * .5), th * .5, maxf(.1, absf(d.z) * .5))]}
	if p.k == "wall":
		return {c = Vector3(c.x, a.y + p.h * .5, c.z), q = rot_q(p) * Quaternion(Vector3.UP, yaw), o = [Vector3.ZERO], h = [Vector3(length * .5, p.h * .5, th * .5)]}
	var n := maxi(1, roundi(p.h / .24))
	var o := []
	var h := []
	for i in n:
		var y: float = (i + 1) * p.h / n
		o.append(Vector3(-length * .5 + (i + .5) * length / n, y * .5, 0))
		h.append(Vector3(length / n * .5, y * .5, p.w * .5))
	return {c = Vector3(c.x, a.y, c.z), q = Quaternion(Vector3.UP, yaw), o = o, h = h}


static func part_r(p: Dictionary) -> float:
	match p.k:
		"winch": return .34
		"pit": return .3
		"pulley": return .16
		"stone": return p.size / 200.0
		"gear": return gear_r(p)
		"plate": return .6
		"lever": return .25
	if flat(p):
		return .12
	return minf(p.t, p.get("t2", p.t)) / 200.0


static func seg(p: Dictionary) -> Array:
	var a := v(p.a)
	if p.k == "winch":
		return [a, a + Vector3.UP]
	if p.has("b"):
		return [a, v(p.b)]
	return [a, a + Vector3(0, 1.3, 0)] if p.k == "lever" else [a, a]


static func drum_at(p: Dictionary) -> Vector3:
	return v(p.a) + Vector3(0, .9, 0) if p.k == "winch" else v(p.a)


static func is_drum(p: Dictionary) -> bool:
	return not p.is_empty() and (p.k == "gear" or p.k == "winch")


static func centre(p: Dictionary) -> Vector3:
	if flat(p):
		return shape(p).c + (Vector3(0, p.h * .5, 0) if p.k == "stairs" else Vector3.ZERO)
	return (v(p.a) + v(p.b)) * .5 if p.has("b") else drum_at(p)


## Walls and platforms are boards side by side, and each board breaks in pieces of about 70 cm. Those are its cells: number = board * nv + piece.
## u: the axis across the boards, v: along the grain, h: half the size of the whole part
static func grid(p: Dictionary) -> Dictionary:
	if p.k != "wall" and p.k != "platform":
		return {}
	var h: Vector3 = shape(p).h[0]
	if p.k == "platform":
		return {h = h, u = 2, v = 0, nu = maxi(2, roundi(h.z * 2.0 / .32)), nv = maxi(1, roundi(h.x * 2.0 / .7)), blocks = false}
	if p.mat == "Stone":
		return {h = h, u = 0, v = 1, nu = maxi(1, roundi(h.x * 2.0 / .62)), nv = maxi(1, roundi(maxi(1, roundi(h.y * 2.0 / .36)) / 2.0)), blocks = true}
	return {h = h, u = 0, v = 1, nu = maxi(2, roundi(h.x * 2.0 / .29)) if p.get("stakes", false) else maxi(1, roundi(h.x * 2.0 / .3)), nv = maxi(1, roundi(h.y * 2.0 / .7)), blocks = false}


## the middle of a cell, seen from the middle of the whole part
static func cell_mid(gr: Dictionary, i: int) -> Vector3:
	var o := Vector3.ZERO
	o[gr.u] = gr.h[gr.u] * ((i / int(gr.nv) + .5) * 2.0 / gr.nu - 1.0)
	o[gr.v] = gr.h[gr.v] * ((i % int(gr.nv) + .5) * 2.0 / gr.nv - 1.0)
	return o


static func cell_half(gr: Dictionary) -> Vector3:
	var h: Vector3 = gr.h
	h[gr.u] /= gr.nu
	h[gr.v] /= gr.nv
	return h


## true where a board is missing. x: in the frame of its body
static func hole_at(p: Dictionary, x: Vector3) -> bool:
	if not p.has("gone"):
		return false
	var gr := grid(p)
	x -= v(p.off)
	var i := clampi(int((x[gr.u] / gr.h[gr.u] * .5 + .5) * gr.nu), 0, gr.nu - 1)
	var j := clampi(int((x[gr.v] / gr.h[gr.v] * .5 + .5) * gr.nv), 0, gr.nv - 1)
	return p.gone.has(i * int(gr.nv) + j)


static func name_of(p: Dictionary) -> String:
	if p.is_empty():
		return "ground"
	if p.has("name"):
		return p.name
	if p.has("blade"):
		return "axe head" if p.blade == "axe" else "blade"
	if p.get("saw", false):
		return "saw blade"
	if p.k in ["beam", "log", "wall", "platform", "axle"]:
		return p.mat.to_lower() + " " + p.k
	return "wheel" if is_wheel(p) else "disc" if p.k == "gear" and p.get("smooth", false) else p.k


static func mass_of(p: Dictionary) -> float:
	if p.has("kg"):
		return p.kg
	match p.k:
		"pit": return 0.0
		"winch": return 60.0
		"pulley": return 5.0
		"stone": return R.MATS.Stone.rho * 4.19 * pow(p.size / 200.0, 3)
		"lever", "plate": return 20.0
	var rho: float = R.MATS[p.mat].rho
	if flat(p):
		var t := 0.0
		for h in shape(p).h:
			t += 8.0 * h.x * h.y * h.z
		if p.has("gone"):
			var gr := grid(p)
			t *= 1.0 - float(p.gone.size()) / (gr.nu * gr.nv)
		return rho * t * (.3 if p.k == "stairs" else .45 if p.k == "platform" and not p.mat in ["Stone", "Iron"] else 1.0)
	var r := part_r(p)
	if p.get("saw", false):
		return rho * PI * r * r * Blades.PLATE
	if p.k == "gear":
		return maxf(4.0, rho * PI * r * r * (gear_w(p) * (.5 if p.mat != "Stone" else 1.0) if is_wheel(p) else .1))
	var length := v(p.a).distance_to(v(p.b))
	return rho * length * (p.t * p.get("t2", p.t) / 1e4 * (.55 if p.has("blade") else 1.0) if p.k == "beam" else PI * r * r)


static func _box_near(sh: Dictionary, a: Vector3, b: Vector3, r: float) -> Dictionary:
	var best := {}
	var iq: Quaternion = sh.q.inverse()
	var la: Vector3 = iq * (a - sh.c)
	var lb: Vector3 = iq * (b - sh.c)
	for k in sh.o.size():
		var x := la + (lb - la) * S.seg_box(sh.o[k], sh.h[k], la, lb)
		var d := S.box_d(sh.o[k], sh.h[k], x)
		if d < r + .07 and (best.is_empty() or d - r < best.d):
			best = {d = d - r, at = sh.q * (x - S.box_n(sh.o[k], sh.h[k], x) * maxf(0.0, d)) + sh.c}
	return best


## The same for the flat disc of a gear or wheel: from the one to the other and back until it is as near as it gets
static func _disc_near(g: Dictionary, q: Dictionary) -> Dictionary:
	var c := v(g.a)
	var n := v(g.n)
	var r := gear_r(g)
	var w := gear_w(g) * .5
	var box := shape(q) if boxy(q) else {}
	var s := seg(q)
	var x := c
	var y := c
	for i in 60:
		if box.is_empty():
			y = s[0] + (s[1] - s[0]) * S.seg_seg(x, x, s[0], s[1]).y
		else:
			var l: Vector3 = box.q.inverse() * (x - box.c)
			var d := 1e9
			for k in box.o.size():
				var o: Vector3 = box.o[k]
				var h: Vector3 = box.h[k]
				var z := o + (l - o).clamp(-h, h)
				if z.distance_to(l) < d:
					d = z.distance_to(l)
					y = box.c + box.q * z
		var a := n.dot(y - c)
		var was := x
		x = c + n * clampf(a, -w, w) + (y - c - n * a).limit_length(r)
		if was.distance_to(x) < .0005:
			break
	var d := x.distance_to(y) - (part_r(q) if box.is_empty() else 0.0)
	return {at = (x + y) * .5, d = d} if d < .06 else {} # less than the gap between a gear and the beam it sits on


## where two parts can be joined, or null. A gear can also be locked to what holds it, though they do not quite touch
static func join_at(p: Dictionary, q: Dictionary) -> Variant:
	for x in [[p, q], [q, p]]:
		if x[0].get("k", "") == "gear" and int(x[0].get("on", 0)) == int(x[1].get("id", -1)):
			return v(x[0].a)
	return touching(p, q)


## the spot where two parts touch, or null
static func touching(p: Dictionary, q: Dictionary) -> Variant:
	return meet(p, q).get("at")


## the same, and how far they are apart (d, less than 0: one reaches into the other). Empty when they do not touch
static func meet(p: Dictionary, q: Dictionary) -> Dictionary:
	if p.is_empty() or q.is_empty():
		return {}
	if p.k == "gear" or q.k == "gear":
		return _disc_near(p, q) if p.k == "gear" else _disc_near(q, p)
	if boxy(p) or boxy(q):
		var best := {}
		if boxy(p) and boxy(q):
			for k in 2:
				var x := shape(p if k == 0 else q)
				var y := shape(q if k == 0 else p)
				for i in y.o.size():
					var c := []
					for n in 8:
						c.append(y.q * (y.o[i] + y.h[i] * Vector3(1 if n & 4 else -1, 1 if n & 2 else -1, 1 if n & 1 else -1)) + y.c)
					for e in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
						var t := _box_near(x, c[e[0]], c[e[1]], 0.0)
						if not t.is_empty() and (best.is_empty() or t.d < best.d):
							best = t
		else:
			var x := p if boxy(p) else q
			var y := q if boxy(p) else p
			var s := seg(y)
			best = _box_near(shape(x), s[0], s[1], part_r(y))
		return best
	var a := seg(p)
	var b := seg(q)
	var st := S.seg_seg(a[0], a[1], b[0], b[1])
	var x: Vector3 = a[0] + (a[1] - a[0]) * st.x
	var y: Vector3 = b[0] + (b[1] - b[0]) * st.y
	var d := x.distance_to(y) - part_r(p) - part_r(q)
	return {at = (x + y) * .5, d = d} if d < .04 else {}


## a beam or log as the solver has it: its round ends lie within its length
static func _inset(p: Dictionary) -> Dictionary:
	if not p.k in ["beam", "log"] or boxy(p):
		return p
	var q := p.duplicate()
	var d := v(p.b) - v(p.a)
	var in_ := d.normalized() * minf(part_r(p), d.length() * .5)
	q.a = arr(v(p.a) + in_)
	q.b = arr(v(p.b) - in_)
	return q


## the parts that nails, hinges, axles or gears hold. What is not among them only lies somewhere, or hangs on ropes
func fastened() -> Dictionary:
	var held := {}
	for l in links:
		if not l.has("nodes"):
			held[int(l.p)] = true
			held[int(l.q)] = true
	for p in parts:
		if p.has("on"):
			held[int(p.on)] = true
			held[int(p.id)] = true
		if p.k == "axle":
			held[int(p.id)] = true
			for x in bearings(p):
				held[int(x[0].get("id", 0))] = true
	return held


# ---------------------------------------------------------------- editing

func pit_floor(x: Vector3) -> float:
	for p in parts:
		if p.k == "pit":
			var a := v(p.a)
			var b := v(p.b)
			if x.x > minf(a.x, b.x) and x.x < maxf(a.x, b.x) and x.z > minf(a.z, b.z) and x.z < maxf(a.z, b.z):
				return -p.depth
	return 0.0


func is_dug(p: Dictionary) -> bool:
	if p.k == "stairs":
		return true
	if not p.get("dig", false):
		return false
	if p.k == "wall":
		return p.a[1] <= .06
	if p.k == "beam" or p.k == "log":
		return p.a[1] <= pit_floor(v(p.a)) + .06 or p.b[1] <= pit_floor(v(p.b)) + .06
	return false


func linked(a, b) -> bool:
	for l in links:
		if not l.has("nodes") and ((int(l.p) == int(a) and int(l.q) == int(b)) or (int(l.p) == int(b) and int(l.q) == int(a))):
			return true
	return false


## turn: what is built onto a gear, wheel or axle is nailed to that, and to nothing that does not turn along
func auto_nail(p: Dictionary, turn := false) -> void:
	if not solid(p):
		return
	var hub := hub_for(p) if turn else {}
	for q in parts:
		if q == p or not solid(q) or linked(p.id, q.id) or (p.get("dug", false) and q.get("dug", false)) or not hub.is_empty() and _stands(q, hub):
			continue
		var at = touching(p, q)
		if at != null:
			links.append({k = "nail", p = p.id, q = q.id, at = arr(at), col = "none"})
	if not hub.is_empty():
		links.append({k = "nail", p = p.id, q = hub.id, at = arr(hub.at), col = "none"})


func add_part(o: Dictionary, nail := true, mirror := false) -> Dictionary:
	var p := o.duplicate(true)
	p.id = next
	next += 1
	p.dug = is_dug(p)
	parts.append(p)
	if nail:
		auto_nail(p, true)
	# the same part once more on the other side of the middle line
	if mirror and (solid(p) or p.k == "axle") and (absf(p.a[2]) > .05 or (p.has("b") and absf(p.b[2]) > .05)):
		var far: Array = p.b if p.has("b") else p.a
		if v(p.a).distance_to(flip(far)) < .05 and p.has("b") or (p.k == "platform" and absf(p.a[2] + p.b[2]) < .05):
			return p
		var q := o.duplicate(true)
		q.a = arr(flip(p.a))
		if q.has("b"):
			q.b = arr(flip(p.b))
		q = add_part(q, nail)
		q.m = p.id
		p.m = q.id
	return p


static func flip(a) -> Vector3:
	return v(a) * Vector3(1, 1, -1)


func remove_part(id) -> void:
	var g := {int(id): true}
	for n in 4:
		for p in parts:
			if g.has(int(p.get("on", -1))) or g.has(int(p.get("shaft", -1))):
				g[int(p.id)] = true
	parts = parts.filter(func(p): return not g.has(int(p.id)))
	links = links.filter(func(l):
		if l.has("nodes"):
			return not l.nodes.any(func(n): return g.has(int(n.p)))
		return not g.has(int(l.p)) and not g.has(int(l.q)))


# ---------------------------------------------------------------- strength

static func section(p: Dictionary) -> Vector2:
	if flat(p):
		return Vector2(.4 if p.k == "stairs" else thick(p), .8)
	if p.k == "log":
		return Vector2(p.t, p.t) * .0086
	if p.k == "beam":
		return Vector2(p.t, p.get("t2", p.t)) * .01
	return Vector2(.3, .3)


## [pull in N, twist in Nm] a nailed joint holds
static func joint_of(p: Dictionary) -> Vector2:
	var s := section(p)
	var m: Dictionary = R.MATS[p.mat]
	var lo := maxf(minf(s.x, s.y), .06 if p.has("blade") else 0.0) # blades are bolted on
	return Vector2(m.shear * s.x * s.y * .35, m.bend * maxf(s.x, s.y) * lo * lo / 6.0 * (.65 if p.mat == "Iron" else .4) * (.6 if flat(p) else 1.0)) # iron bends before its nails give up


func _bend_of(p: Dictionary, b: S.Body, length: float, fix: int) -> void:
	if not (p.k in ["beam", "log", "platform"]) or length < .7:
		return
	var s: float = R.MATS[p.mat].bend * (Iron.SOFT if p.mat == "Iron" else 1.0)
	if p.k == "platform":
		var h := b.bh[0]
		var th := h.y * 2.0
		var ax := 0 if h.x >= h.z else 2
		var w := 2.0 * (h.z if ax == 0 else h.x)
		if p.has("gone"):
			return _bend_cells(p, b, ax, th, s)
		sim.track(b, ax, 2.0 * (h.x if ax == 0 else h.z), [[2 if ax == 0 else 0, w * th * th / 6.0], [1, th * w * w / 6.0]], s * _board(p))
	elif p.k == "log":
		var c: float = PI * pow(p.t / 100.0, 3) / 32.0
		sim.track(b, 0, length, [[1, c], [2, c]], s * .75, fix)
	else:
		var t: float = p.t / 100.0
		var w: float = p.get("t2", p.t) / 100.0
		sim.track(b, 0, length, [[2, w * t * t / 6.0], [1, t * w * w / 6.0]], s * .75, fix)


## a platform is boards or sheets on a frame, not one solid piece. Only iron that is thick enough is
static func _board(p: Dictionary) -> float:
	return .12 if p.mat == "Stone" else lerpf(.08, .75, Iron.solid(thick(p))) if p.mat == "Iron" else .08


## the stress at which it snaps
static func strong(p: Dictionary) -> float:
	return R.MATS[p.mat].bend * (_board(p) if p.k == "platform" else .75)


static func box_inertia(m: float, h: Vector3) -> Vector3:
	return Vector3(h.y * h.y + h.z * h.z, h.x * h.x + h.z * h.z, h.x * h.x + h.y * h.y) * (m / 3.0)


func _weigh(p: Dictionary, b: S.Body, length: float) -> void:
	var m := mass_of(p)
	if p.has("gone"):
		var all := 0.0
		for h in b.bh:
			all += h.x * h.y * h.z
		var ii := Vector3.ZERO
		for i in b.bo.size():
			var h := b.bh[i]
			var k := m * h.x * h.y * h.z / all
			var o := b.bo[i] * b.bo[i]
			ii += box_inertia(k, h) + Vector3(o.y + o.z, o.x + o.z, o.x + o.y) * k
		b.set_mass(m, ii)
		return
	if b.bo.size() > 0 and p.k != "gear":
		b.set_mass(m, box_inertia(m, b.bh[0]))
		return
	var r := part_r(p)
	match p.k:
		"stone": b.set_mass(m, Vector3.ONE * (.4 * m * r * r))
		"axle": b.set_mass(m, Vector3(m * length * length / 12.0, m * length * length / 12.0, .5 * m * r * r))
		"gear": b.set_mass(m, Vector3(m * (3.0 * r * r + .01) / 12.0 + .05, m * (3.0 * r * r + .01) / 12.0 + .05, m * r * r * .5 + .05))
		_:
			var i := m * (3.0 * r * r + length * length) / 12.0
			b.set_mass(m, Vector3(.5 * m * r * r * (1.33 if p.k == "beam" else 1.0), i, i))


func dug_end(p: Dictionary) -> int:
	return 1 if p.b[1] - pit_floor(v(p.b)) <= .06 and p.a[1] - pit_floor(v(p.a)) > .06 else -1


## a beam, log or board of a given length, in its own frame
func _body_for(p: Dictionary, length: float) -> S.Body:
	var b := S.Body.new()
	b.pt = p
	if boxy(p):
		b.bo = PackedVector3Array([Vector3.ZERO])
		b.bh = PackedVector3Array([p.half if p.k == "platform" else Vector3(length * .5, p.t / 200.0, p.get("t2", p.t) / 200.0)])
		b.walk = p.k == "platform"
	else:
		var r := part_r(p)
		var h := maxf(0.0, length * .5 - r)
		b.ca = PackedVector3Array([Vector3(-h, 0, 0)])
		b.cb = PackedVector3Array([Vector3(h, 0, 0)])
		b.cr = PackedFloat32Array([r])
	return b


## something loose: a stone, a log, a splinter, a weapon
func loose(p: Dictionary, at: Vector3, q := Quaternion.IDENTITY) -> S.Body:
	var length := v(p.a).distance_to(v(p.b)) if p.has("b") else 0.0
	var b: S.Body
	if p.has("box"):
		b = S.Body.new()
		b.pt = p
		b.bo = PackedVector3Array([Vector3.ZERO])
		b.bh = PackedVector3Array([p.box])
	elif p.has("b"):
		b = _body_for(p, length)
	else:
		b = S.Body.new()
		b.pt = p
		b.ca = PackedVector3Array([Vector3.ZERO])
		b.cb = b.ca
		b.cr = PackedFloat32Array([part_r(p)])
	_piece += 1
	p.id = _piece
	b.p = at
	b.q = q.normalized()
	_weigh(p, b, length)
	sim.add(b)
	b.damp = 1.6
	_live(p, b)
	return b


func _live(p: Dictionary, b: S.Body, cuts := [], cells := PackedFloat32Array(), segs: Array[S.Body] = []) -> Live:
	var l := Live.new()
	l.p = p
	l.body = b
	l.segs = segs
	l.cuts = cuts
	l.cells = cells
	if p.has("kink"):
		Iron.kinked(l)
	live[int(p.id)] = l
	if p.has("was"):
		origin[int(p.id)] = origin.get(int(p.was), int(p.was))
	if made.is_valid():
		made.call(l)
	return l


# ---------------------------------------------------------------- blueprint to physics

func body_of(id) -> S.Body:
	var l: Live = live.get(int(id))
	if l and l.p.k == "pulley":
		l = live.get(int(l.p.on))
	return l.body if l and l.body else sim.ground


## the piece of a part that is at this place in the world
func held_at(id, x: Vector3) -> S.Body:
	var l: Live = live.get(int(id))
	if l and l.p.k == "pulley":
		l = live.get(int(l.p.on))
	return near(l, x) if l and l.body else sim.ground


## all the bodies a part is made of. Only what bends has more than one
static func solids(l: Live) -> Array[S.Body]:
	if not l.segs.is_empty():
		return l.segs
	var one: Array[S.Body] = []
	if l.body:
		one.append(l.body)
	return one


static func near(l: Live, x: Vector3) -> S.Body:
	if l.segs.is_empty():
		return l.body
	var best: S.Body = null
	var d := 1e9
	for b in l.segs:
		var e := absf(b.to_l(x)[b.bx]) - b.bl * .5
		if e < d:
			d = e
			best = b
	return best


## where in the part this place is, as if it were straight
static func place(l: Live, x: Vector3) -> Vector3:
	var b := near(l, x)
	return b.to_l(x) + b.off


## and the other way round: where this place of a straight part is now. Returns [body, place in that body]
static func spot(l: Live, x: Vector3) -> Array:
	if l.segs.is_empty():
		return [l.body, x]
	var best: S.Body = null
	var d := 1e9
	for b in l.segs:
		var e := absf((x - b.off)[b.bx]) - b.bl * .5
		if e < d:
			d = e
			best = b
	return [best, x - best.off]


## a ray against a part. Returns [how far or -1, the body it met]
static func hit(l: Live, o: Vector3, d: Vector3, far: float, pad := 0.0) -> Array:
	if l.segs.is_empty():
		return [S.ray(l.body, o, d, far, pad), l.body]
	var best := [-1.0, l.body]
	for b in l.segs:
		var t := S.ray(b, o, d, far, pad)
		if t >= 0.0 and (best[0] < 0.0 or t < best[0]):
			best = [t, b]
	return best


## how much of what it can take it carries now, where it is worst
static func load_of(l: Live) -> float:
	var x := l.body.bload
	for b in l.segs:
		x = maxf(x, b.bload)
	if not l.segs.is_empty() and Iron.is_(l.p): # the solver never snaps it. 1: here it gives way
		x *= Iron.HOLD / (2.0 if l.p.has("blade") else 1.0)
	return x


## how far it reaches from the middle of its body
static func span(l: Live) -> float:
	var r := l.body.br
	for b in l.segs:
		r += b.bl * .5
	return r


## the mass of the whole part
static func weight(l: Live) -> float:
	if l.segs.is_empty():
		return l.body.m
	var m := 0.0
	for b in l.segs:
		m += b.m
	return m


func compile(s: S) -> void:
	sim = s
	sim.clear()
	limber_t = 0.0
	loose_t = 0.5
	var bends := Flex.choose(self) if limber else {}
	live = {}
	origin = {}
	live_links.clear()
	turning.clear()
	for p in parts:
		if p.k == "pit":
			var a := v(p.a)
			var b := v(p.b)
			sim.pits.append({x0 = minf(a.x, b.x), x1 = maxf(a.x, b.x), z0 = minf(a.z, b.z), z1 = maxf(a.z, b.z), d = p.depth})
	for p in parts:
		var dug: bool = p.get("dug", false)
		if p.k in ["pit", "pulley", "lever", "plate"]:
			_live(p, null)
			continue
		var b := S.Body.new()
		b.pt = p
		if p.k == "winch":
			var yq := Quaternion(Vector3.UP, p.get("yaw", 0.0))
			var fr := S.Body.new()
			fr.pt = p
			fr.p = drum_at(p)
			fr.q = yq
			fr.ca = PackedVector3Array([Vector3(0, -.6, 0)])
			fr.cb = PackedVector3Array([Vector3.ZERO])
			fr.cr = PackedFloat32Array([.4])
			sim.add(fr)
			b.p = fr.p
			b.q = yq
			b.ghost = true
			b.crank = true
			b.ratio = p.power
			b.sense = 1
			b.par = fr
			b.set_mass(50.0, Vector3(2, 2, 2))
			sim.add(b)
			sim.joint("hinge", fr, b, fr.p, yq * Vector3.BACK)
			_live(p, b).frame = fr
			continue
		var length := v(p.a).distance_to(v(p.b)) if p.has("b") else 0.0
		if boxy(p):
			var sh := shape(p)
			b.p = sh.c
			b.q = sh.q
			b.bo = PackedVector3Array(sh.o)
			b.bh = PackedVector3Array(sh.h)
			b.walk = p.k != "wall" and p.k != "beam"
		elif p.k == "gear":
			var r := gear_r(p)
			b.p = v(p.a)
			var n := gear_n(p)
			b.q = turn_q(n)
			if is_wheel(p): # round all the way: it rolls over ground, floors and bodies
				b.ca = PackedVector3Array([Vector3.ZERO])
				b.cb = b.ca
				b.cr = PackedFloat32Array([minf(gear_w(p) * .5, r * .4)])
				b.damp = .22 # the axle rubs
			else:
				b.bo = PackedVector3Array([Vector3.ZERO])
				b.bh = PackedVector3Array([Vector3(r * .4, r * .4, .02) if p.get("saw", false) else Vector3(r * .76, r * .76, .05)]) # a saw has to get in
			b.ghost = true
			b.disc = r
			b.crank = p.get("crank", false)
		elif p.k == "axle": # it lies along z, like the axis of a gear
			var half := maxf(0.0, length * .5 - part_r(p))
			b.p = (v(p.a) + v(p.b)) * .5
			b.q = turn_q(axle_n(p))
			b.ca = PackedVector3Array([Vector3(0, 0, -half)])
			b.cb = PackedVector3Array([Vector3(0, 0, half)])
			b.cr = PackedFloat32Array([part_r(p)])
			b.damp = .22
			b.ghost = true
		elif p.has("b"):
			b = _body_for(p, length)
			b.p = (v(p.a) + v(p.b)) * .5
			b.q = ax_q(p)
		else:
			b.p = v(p.a)
			b.ca = PackedVector3Array([Vector3.ZERO])
			b.cb = b.ca
			b.cr = PackedFloat32Array([part_r(p)])
		if bends.has(int(p.id)):
			if p.k == "platform":
				length = 2.0 * maxf(b.bh[0].x, b.bh[0].z)
			var segs := Flex.grow(self, p, b, length)
			_live(p, segs[segs.size() / 2], [], PackedFloat32Array(), segs)
			continue
		sim.add(b)
		_bend_of(p, b, 2.0 * maxf(b.bh[0].x, b.bh[0].z) if p.k == "platform" else length, dug_end(p) if dug else 0)
		if not dug:
			_weigh(p, b, length)
		_live(p, b)
	for l in live.values():
		if l.p.k == "pulley":
			l.host = held_at(l.p.id, v(l.p.a))
			l.loc = l.host.to_l(v(l.p.a))
	_gears()
	for l in links:
		_link(l)
	_groups()
	var sol := parts.filter(solid)
	var held := fastened()
	# what only lies on something goes on lying there. All else that touches passes through each other
	var lies := func(p): return not held.has(int(p.id)) and not p.get("dug", false) and not p.get("camp", false) and p.k in ["beam", "log", "stone", "platform"]
	for i in sol.size():
		for j in range(i + 1, sol.size()):
			if sol[i].get("camp", false) and sol[j].get("camp", false) and (absf(sol[i].a[0] - sol[j].a[0]) > 6.0 or absf(sol[i].a[2] - sol[j].a[2]) > 6.0 or sol[i].dug and sol[j].dug):
				continue
			if touching(sol[i], sol[j]) != null and not ((lies.call(sol[i]) or lies.call(sol[j])) and meet(_inset(sol[i]), _inset(sol[j])).get("d", 1.0) > -.012):
				for x in solids(live[int(sol[i].id)]):
					for y in solids(live[int(sol[j].id)]):
						sim.pass_through(x, y)


func _gears() -> void:
	_axles()
	var gs := []
	for p in parts:
		if p.k == "gear" and not part(p.get("on", 0)).is_empty():
			var g := body_of(p.id)
			var on := held_at(p.on, v(p.a))
			if part(p.on).k != "axle" or not on_axle(part(p.on), p): # one on an axle already hangs on it
				g.par = on
				g.rel0i = (on.q.inverse() * g.q).inverse()
				_turns_on(on, g, v(p.a), gear_n(p), p, part(p.on))
			if not p.get("smooth", false):
				gs.append(p)
	for i in gs.size():
		for k in range(i + 1, gs.size()):
			var a: Dictionary = gs[i]
			var b: Dictionary = gs[k]
			if int(a.get("shaft", a.id)) == int(b.get("shaft", b.id)):
				continue
			var na := v(a.n)
			var nb := v(b.n)
			var d := v(b.a) - v(a.a)
			var s := na.dot(nb)
			if absf(s) < .05: # round the corner
				var x := d.dot(nb)
				var y := d.dot(na)
				if absf(d.dot(na.cross(nb))) < .09 and absf(absf(x) - gear_r(a)) < .09 and absf(absf(y) - gear_r(b)) < .09:
					_mesh(a, b, gear_r(a), gear_r(b), -signf(x * y))
				continue
			var off := d.dot(na)
			if absf(s) > .9 and absf(off) < .12 and absf((d - na * off).length() - gear_r(a) - gear_r(b)) < .07:
				_mesh(a, b, gear_r(a), gear_r(b), signf(s))
	var all := parts.filter(func(p): return p.k == "gear")
	for p in all:
		if p.has("shaft") and body_of(p.shaft).par and body_of(p.id).par:
			_mesh(part(p.shaft), p, 1.0, 1.0, -signf(gear_n(part(p.shaft)).dot(gear_n(p))))
		if p.get("crank", false):
			body_of(p.id).sense = 1
	_regroup()
	for n in all.size() + turning.size():
		for m in sim.meshes:
			if m.a.sense and not m.b.sense:
				m.b.sense = int(-m.s * m.a.sense)
			if m.b.sense and not m.a.sense:
				m.a.sense = int(-m.s * m.b.sense)


func _turns_on(on: S.Body, b: S.Body, at: Vector3, n: Vector3, p: Dictionary, host: Dictionary) -> void:
	var j := sim.joint("hinge", on, b, at, n)
	j.fmax = 160000.0 if p.mat == "Iron" else 60000.0
	j.mmax = 30000.0 if p.mat == "Iron" else 9000.0
	j.names = [p, host]


## every axle turns in what it touches, and takes along the gears and wheels that sit on it
func _axles() -> void:
	var all := parts.filter(func(p): return p.k == "axle")
	for i in all.size():
		var p: Dictionary = all[i]
		var b := body_of(p.id)
		var n := axle_n(p)
		for x in bearings(p):
			_turns_on(held_at(x[0].get("id", 0), x[1]), b, x[1], n, p, x[0])
		var has := [b]
		for q in parts.filter(func(x): return x.k == "gear") + all.slice(i + 1):
			if not on_axle(p, q):
				continue
			var c := body_of(q.id)
			var at := v(p.a) + n * clampf((v(q.a) - v(p.a)).dot(n), 0.0, v(p.a).distance_to(v(p.b)))
			var qn := axle_n(q) if q.k == "axle" else gear_n(q)
			_turns_on(b, c, at, n, q, p)
			_mesh(p, q, 1.0, 1.0, -signf(qn.dot(n)))
			has.append(c)
		for o in turning.duplicate(): # two axles in one line are one group
			if o.any(func(x): return has.has(x)):
				has += o.filter(func(x): return not has.has(x))
				turning.erase(o)
		turning.append(has)


## works out again what holds every axle. Whatever lost its last bearing falls, with everything that is stuck on it
func _regroup() -> void:
	var was := turning
	turning = []
	for all in was:
		var left: Array = all.filter(func(b): return not b.gone)
		while not left.is_empty():
			var one := [left.pop_back()]
			var held := []
			var inner := []
			var i := 0
			while i < one.size():
				for j in sim.joints:
					if j.dead or j.kind == "stab" or (j.a != one[i] and j.b != one[i]):
						continue
					var o: S.Body = j.b if j.a == one[i] else j.a
					if all.has(o):
						if not inner.has(j):
							inner.append(j)
						if not one.has(o):
							one.append(o)
							left.erase(o)
					elif j.kind == "hinge" and not j.link and not held.has(o): # a rod that only hangs on it does not hold it
						held.append(o)
				i += 1
			# what came off no longer turns along
			sim.meshes = sim.meshes.filter(func(x): return x.ra != 1.0 or x.rb != 1.0 or one.has(x.a) == one.has(x.b) or not (all.has(x.a) and all.has(x.b)))
			for b in one:
				if held.is_empty():
					_free(b)
				elif not held.has(b.par):
					_measure_from(b, held[0])
			if held.is_empty():
				for j in inner:
					j.rel = j.a.q.inverse() * j.b.q
					j.kind = "nail"
			if one.size() > 1:
				turning.append(one)


## how far something has turned is counted against what holds it. When that changes, the count goes on
func _measure_from(b: S.Body, on: S.Body) -> void:
	b.par = on
	b.rel0i = Quaternion(Vector3.BACK, b.th) * (on.q.inverse() * b.q).inverse()


func _mesh(a: Dictionary, b: Dictionary, ra: float, rb: float, s: float) -> void:
	var m := S.Mesh_.new()
	m.a = body_of(a.id)
	m.b = body_of(b.id)
	m.ra = ra
	m.rb = rb
	m.s = s
	sim.meshes.append(m)


func _link(l: Dictionary) -> void:
	var o := LiveLink.new()
	o.l = l
	live_links.append(o)
	if l.has("nodes"):
		var r := S.Rope.new()
		o.r = r
		r.link = l
		for i in l.nodes.size():
			var b := held_at(l.nodes[i].p, v(l.nodes[i].at))
			var q := part(l.nodes[i].p)
			var drum: bool = is_drum(q) and l.k == "rope" and (i == 0 or i == l.nodes.size() - 1)
			r.bodies.append(b)
			r.locals.append(Vector3.ZERO if drum else b.to_l(v(l.nodes[i].at)))
			r.drums.append((b.sense if b.sense else 1) if drum else 0)
		var length := rope_len(r)
		if l.k == "spring":
			r.kind = "spring"
			r.length = length * l.rest / 100.0
			r.k = l.power * 1000.0
			r.most = l.power * 3000.0 + 20000.0
		else:
			r.kind = l.get("kind", "Rope")
			r.length = length * (1.0 + l.get("slack", 0) / 100.0)
			r.give = 2e-6 if r.kind == "Chain" else 5e-6
			r.most = R.ROPES[r.kind].max
		sim.ropes.append(r)
		return
	var a := held_at(l.p, v(l.at))
	var b := held_at(l.q, v(l.at))
	o.a = a
	o.local = a.to_l(v(l.at))
	if a.im == 0.0 and b.im == 0.0 and l.k == "nail":
		return
	var f := 1.5e6
	var m := 1.5e6
	for p in [part(l.p), part(l.q)]:
		if not p.is_empty() and p.has("mat"):
			var s := joint_of(p)
			f = minf(f, s.x)
			m = minf(m, s.y)
	if l.k == "hinge" and (a == sim.ground or b == sim.ground):
		for x in solids(live[int(l.q if a == sim.ground else l.p)]):
			x.door = true
	var j := sim.joint("nail" if l.k == "lock" else l.k, a, b, v(l.at), v(l.ax) if l.has("ax") else Vector3.ZERO)
	j.fmax = f * (1.0 if l.k == "nail" else 3.0)
	j.mmax = m * (1.0 if l.k == "nail" else 5.0)
	j.names = [part(l.p), part(l.q)]
	j.link = l
	if l.k != "hinge":
		j.give = 1e-7
		j.bend = .015 / m
	o.j = j


static func rope_len(r: S.Rope) -> float:
	var t := 0.0
	for i in range(1, r.bodies.size()):
		t += r.bodies[i - 1].to_w(r.locals[i - 1]).distance_to(r.bodies[i].to_w(r.locals[i]))
	return t


## parts that are fastened together form one group, gears of a group do not hit it
func _groups() -> void:
	var up := {}
	var find := func(b: S.Body) -> S.Body:
		while up.has(b) and up[b] != b:
			b = up[b]
		return b
	for j in sim.joints:
		if j.a != sim.ground and j.b != sim.ground:
			up[find.call(j.a)] = find.call(j.b)
	for l in links:
		if not l.has("nodes"):
			var a := body_of(l.p)
			var b := body_of(l.q)
			if a != sim.ground and b != sim.ground:
				up[find.call(a)] = find.call(b)
	for b in sim.bodies:
		b.grp = find.call(b).id


# ---------------------------------------------------------------- using it

func release(col: String) -> int:
	var n := 0
	if col == "none":
		return 0
	for o in live_links:
		if o.l.get("col", "none") != col:
			continue
		if o.r and not o.r.open:
			o.r.open = true
			n += 1
		elif o.j and not o.j.dead:
			o.j.dead = true
			n += 1
	return n


## hooks an opened rope back on, so it can be wound again
func rehook() -> void:
	for o in live_links:
		var r := o.r
		if not r or not r.open or r.dead:
			continue
		var wound := false
		var length := rope_len(r)
		for i in r.bodies.size():
			if r.drums[i]:
				wound = true
				length += r.drums[i] * S.DRUM * S.theta(r.bodies[i])
		if wound:
			r.length = length
			r.open = false
			r.soft = 2.2
			r.f = 0.0


## pull at the rope of every winding gear, once the gears have done their work: [{r, drum, load, force}]
func winds() -> Array:
	var f := {}
	for b in sim.bodies:
		if b.crank:
			f[b] = sim.hand * S.HANDLE * b.ratio
	for n in 20:
		for m in sim.meshes:
			if f.has(m.a) and not f.has(m.b):
				f[m.b] = f[m.a] * m.rb / m.ra
			if f.has(m.b) and not f.has(m.a):
				f[m.a] = f[m.b] * m.ra / m.rb
	var out := []
	for r in sim.ropes:
		for i in r.bodies.size():
			if r.drums[i]:
				out.append({r = r, drum = r.bodies[i], load = r.bodies[-1 if i == 0 else 0], force = f.get(r.bodies[i], 0.0) / S.DRUM})
	return out


## the part becomes two, everything fastened to it stays with the half it was on
func snap(b: S.Body, s: float) -> bool:
	var p := b.pt
	var l: Live = live.get(int(p.get("id", -1)))
	if not l or not b.bend or live.size() > 220 or Iron.is_(p) and not l.tears:
		return false
	if not l.segs.is_empty():
		return Flex.snap(self, l, b, s)
	var ax := b.bx
	if p.has("gone"):
		return _part_cells(l, ax, s)
	var length := b.bl
	s = clampf(s, -length * .5 + stub, length * .5 - stub)
	var sd := randf() * 999.0
	var made_: Array[S.Body] = []
	var offs := []
	heirs = []
	sim.drop_keep(b)
	for side in 2:
		var ln := length * .5 - s if side else s + length * .5
		var o := Vector3.ZERO
		o[ax] = s + ln * .5 if side else -length * .5 + ln * .5
		var np := half_of(p, side, sd, ln, ax, b)
		var nb := _body_for(np, ln)
		nb.p = b.to_w(o)
		nb.q = b.q
		nb.v = b.vel_at(nb.p - b.p) if b.im != 0.0 else Vector3.ZERO
		nb.w = b.w
		var fixed: bool = b.im == 0.0 and (side == 1 if b.bfix > 0 else side == 0)
		np.dug = fixed
		if not fixed:
			_weigh(np, nb, ln)
		sim.add(nb)
		_bend_of(np, nb, ln, b.bfix if fixed else 0)
		nb.bsig *= 12.0
		nb.damp = 1.1
		nb.shy = sim.time + .2
		made_.append(nb)
		offs.append(o)
		heirs.append(_live(np, nb, _cuts_of(l, o, func(x): return (x[ax] > s) == (side == 1))))
	_hand_over(b, made_, offs, func(x): return 1 if x[ax] > s else 0, true)
	_gone(l)
	return true


## the plan of one half of a part that snapped. ln: how long it is, sd: what makes the teeth of the torn ends
func half_of(p: Dictionary, side: int, sd: float, ln: float, ax: int, b: S.Body) -> Dictionary:
	var np := p.duplicate()
	_piece += 1
	np.id = _piece
	np.was = p.id
	np.erase("q")
	np.erase("rot")
	var old: Dictionary = p.get("brk", {})
	np.brk = {ax = ax, lo = sd if side else old.get("lo"), hi = old.get("hi") if side else sd}
	if p.k == "platform":
		var h := b.bh[0]
		h[ax] = ln * .5
		np.half = h
		np.a = [-h.x, 0, -h.z]
		np.b = [h.x, 0, h.z]
		np.th = h.y * 2.0
	else:
		np.a = [0, 0, 0]
		np.b = [ln, 0, 0]
		if p.k == "log" and side == 0:
			np.sharp = 30
	return np


## the notches on one piece of a broken part
func _cuts_of(l: Live, o: Vector3, mine: Callable) -> Array:
	return l.cuts.filter(func(c): return mine.call(c.p)).map(func(c):
		var n: Dictionary = c.duplicate()
		n.p -= o
		return n)


## What was fastened to a part goes over to its pieces. which: place in the old part -> number of the piece, or -1 when nothing is left there.
## offs: the middles of the pieces in the old part. bent: the nails near a break give way a little
func _hand_over(b: S.Body, made_: Array[S.Body], offs: Array, which: Callable, bent: bool) -> void:
	for j in sim.joints:
		if j.dead:
			continue
		if j.a == b:
			var n: int = which.call(j.la)
			if n < 0:
				j.dead = true
				continue
			j.la -= offs[n]
			j.a = made_[n]
			if bent:
				_loosen(j)
		if j.b == b:
			var n: int = which.call(j.lb)
			if n < 0:
				j.dead = true
				continue
			j.lb -= offs[n]
			j.b = made_[n]
			if bent:
				_loosen(j)
		if made_.has(j.a) or made_.has(j.b):
			sim.pass_through(j.a, j.b)
	for r in sim.ropes:
		for i in r.bodies.size():
			if r.bodies[i] == b and not r.dead:
				var n: int = which.call(r.locals[i])
				if n < 0:
					r.dead = true
					if parted.is_valid():
						parted.call(r, b)
					break
				r.locals[i] -= offs[n]
				r.bodies[i] = made_[n]
	for k in live_links:
		if k.a == b:
			var n: int = maxi(0, which.call(k.local))
			k.local -= offs[n]
			k.a = made_[n]
	for k in live.values():
		if k.host == b:
			var n: int = which.call(k.loc)
			if n < 0:
				for r in sim.ropes:
					if not r.dead and range(r.bodies.size()).any(func(i): return r.bodies[i].to_w(r.locals[i]).distance_to(b.to_w(k.loc)) < .2):
						r.dead = true
						if parted.is_valid():
							parted.call(r, b)
				_gone(k)
				continue
			k.loc -= offs[n]
			k.host = made_[n]
		if k.body and k.body.par == b and not turning.any(func(x): return x.has(k.body)):
			var n: int = which.call(b.to_l(k.body.p))
			if n < 0:
				come_off(k.body)
			else:
				k.body.par = made_[n]
	for o in sim.bodies:
		if o != b and sim.ignore.has(S.key(o, b)):
			for n in made_:
				if n != o and not sim.ignore.has(S.key(o, n)):
					sim.let_part(o, n)
	for i in made_.size():
		for k in i:
			sim.let_part(made_[k], made_[i])
	if not turning.is_empty():
		_regroup()


## nails next to a break bend: they hold on, but no longer keep things straight
func _loosen(j: S.Joint) -> void:
	if j.kind == "nail" and j.grain < 0.0:
		j.kind = "ball"
		j.lim = 1.75
		j.fmax *= 1.6
		j.bent = true


## a gear or wheel whose axle broke: from now on it is a loose thing that rolls where it likes
func come_off(b: S.Body) -> void:
	if turning.any(func(x): return x.has(b)):
		_regroup()
	else:
		_free(b)


func _free(b: S.Body) -> void:
	b.par = null
	b.crank = false
	b.drive = false
	b.ghost = false
	b.grp = -1
	b.rare = true
	sim.meshes = sim.meshes.filter(func(x): return x.a != b and x.b != b)


func _gone(l: Live) -> void:
	live.erase(int(l.p.id))
	if lost.is_valid():
		lost.call(l)


## how many joules it takes to break something
## all of a wall or a platform; one plank of it breaks sooner, see _harm_cells()
static func need_j(p: Dictionary) -> float:
	if p.is_empty():
		return 0.0
	if R.ARMJ.has(p.k):
		return R.ARMJ[p.k]
	var f: float = R.TOUGH.get(p.get("mat", "Oak"), 1.0)
	match p.k:
		"beam", "log", "axle":
			var a: float = p.t / 100.0
			var b: float = (p.t * .79 if p.k == "log" else p.get("t2", p.t)) / 100.0
			return 1e5 * a * b * sqrt(minf(a, b) / .1) * f
		"platform", "wall": return (3e4 if p.k == "platform" else 4e4) * thick(p) * f * (maxf(1.0, thick(p) / .08) if Iron.is_(p) else 1.0)
		"stairs": return 5200.0 * f
		"gear": return 1700.0 * gear_r(p) / .336 * f * (gear_w(p) / .1 if is_wheel(p) else 1.0)
		"winch": return 4200.0
		"pulley": return 520.0
		"lever": return 420.0
		"plate": return 2600.0
		"stone": return 66.0 * mass_of(p) + 40.0
		"shard": return 260.0 * f
	return 0.0


## an axe is made for wood, flesh is soft
static func tool_k(by: Dictionary, on: Dictionary) -> float:
	if by.is_empty():
		return .5
	var wood: bool = on.get("mat", "") in ["Pine", "Oak", "Ironwood"] or on.k in ["winch", "lever", "pulley", "plate"]
	match by.k:
		"axe": return 3.2 if wood else .5
		"sword": return 1.3 if wood else .35
		"knife": return .6 if wood else .15
		"mace": return 1.7
		"hammer", "crowbar": return 1.5
		"spear": return .7
		"stick": return .5
		"limb", "fist", "gore": return .3
	return 1.25 if by.k == "stone" or by.get("mat", "") in ["Stone", "Iron"] else .85


## damage adds up. Returns "" (nothing), "hurt" or "broke"
func harm(l: Live, e: float, pt: Vector3, dir: Vector3, by: Dictionary) -> String:
	heirs = []
	bit = 0.0
	cracked = false
	var need := need_j(l.p)
	if need <= 0.0 or not live.has(int(l.p.id)):
		return ""
	if l.p.k == "wall" or l.p.k == "platform":
		return _harm_cells(l, e, pt, dir, by)
	if l.p.has("blade"):
		return "hurt"
	if Iron.is_(l.p) and l.p.k in ["beam", "log"]:
		return Iron.struck(self, l, e, pt, dir, by)
	var f := e * tool_k(by, l.p) / need
	if f < .025:
		return ""
	took = need
	bit = f
	cracked = l.dam < .5 and l.dam + f >= .5
	l.dam += f
	_notch(l, f, l.dam, pt, dir, by)
	if Iron.is_(l.p) and l.p.k == "gear" and int(l.dam * 8.0) > int(l.p.get("warp", 0.0) * 8.0):
		l.p.warp = minf(l.dam, 1.0)
		l.stale = true
	if l.dam < 1.0:
		return "hurt"
	var b := near(l, pt)
	if b and b.bend and (b.sub or b.bl > .7) and snap(b, b.to_l(pt)[b.bx]):
		# the blow goes on into both halves
		for h in heirs:
			var x := near(h, pt)
			if x.im > 0.0:
				sim.vpush(x, pt - x.p, dir * minf(x.m * 5.0, sqrt(2.0 * e * minf(x.m, 30.0)) * .5))
		return "broke"
	shatter(l, pt, dir, e)
	return "broke"


## the part is gone, pieces of it fly. Whatever hung on it loses its hold
func shatter(l: Live, _pt: Vector3, dir: Vector3, e: float, ash := false) -> void:
	Flex.stiffen(self, l)
	var p := l.p
	var b := l.body
	var at := b.p if b else v(p.a)
	var q := b.q if b else Quaternion.IDENTITY
	if p.k == "axle": # splinters lie along x
		q *= Quaternion(Vector3.UP, PI / 2)
	var m := maxf(2.0, mass_of(p))
	var vel := b.v if b and b.im != 0.0 else Vector3.ZERO
	var cut: Array[S.Rope] = []
	for r in sim.ropes:
		if r.dead:
			continue
		if (b and r.bodies.has(b)) or (l.frame and r.bodies.has(l.frame)):
			r.dead = true
		if p.k == "pulley":
			for i in r.bodies.size():
				if r.bodies[i].to_w(r.locals[i]).distance_to(l.host.to_w(l.loc)) < .2:
					r.dead = true
		if r.dead:
			cut.append(r)
	for r in cut:
		if parted.is_valid():
			parted.call(r, b)
	if p.k == "pulley":
		at = l.host.to_w(l.loc)
	if b:
		for j in sim.joints:
			if j.a == b or j.b == b or (l.frame and (j.a == l.frame or j.b == l.frame)):
				j.dead = true
		if not turning.is_empty():
			b.gone = true
			_regroup()
		for o in sim.bodies:
			if o.par == b:
				come_off(o)
		sim.meshes = sim.meshes.filter(func(x): return x.a != b and x.b != b and x.a.par and x.b.par)
		for k in live.values():
			if k.host == b:
				_gone(k)
		sim.drop(b)
		if l.frame:
			sim.drop(l.frame)
	_gone(l)
	var kick := minf(9.0, sqrt(2.0 * e / m) * .6)
	var mt: String = p.get("mat", "Stone" if p.k == "stone" else "Oak")
	if ash or p.k == "shard" or live.size() > 240:
		return
	if R.ARMJ.has(p.k):
		# a weapon breaks in two, and both pieces are still there
		var two := R.halves(p)
		for i in 2:
			var h: Dictionary = two[i]
			if h.is_empty():
				continue
			var far: float = (p.b[0] - h.b[0]) * (.5 if i else -.5)
			var x := loose(h, at + q * Vector3(far, 0, 0), q)
			x.shy = sim.time + .25
			x.v = vel * .5 + dir * kick * randf_range(.2, .6) + Vector3(0, randf() * 2.0, 0)
			x.w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 14.0
		return
	# at: where in the part, box: half sizes of a splinter, size: of a piece of stone
	var out := func(o: Vector3, box: Vector3, kg: float, size := 0.0, spin := randf() * TAU):
		if live.size() > 240:
			return
		var x := {k = "stone", size = size}
		if size == 0.0:
			x = {k = "shard", name = "broken " + name_of(p), mat = mt, t = maxf(3.0, minf(box.y, box.z) * 200.0), box = box, kg = maxf(.2, kg), brk = {ax = 0, lo = randf() * 99.0, hi = randf() * 99.0}, was = p.id}
		var b2 := loose(x, at + q * o, q * Quaternion(Vector3.BACK, spin if size == 0.0 else 0.0))
		b2.p.y = maxf(b2.p.y, .08 + sim.ground_at(b2.p.x, b2.p.z))
		b2.damp = .6
		b2.shy = sim.time + .25
		b2.v = vel + dir * kick * (.5 + randf() * .7) + Vector3(randf() - .5, randf(), randf() - .5) * 2.4
		b2.w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 9.0
	if p.k == "gear" and mt == "Iron": # it does not break, it is only good for nothing any more
		var r := gear_r(p)
		var x := loose({k = "shard", name = "bent " + name_of(p), mat = "Iron", t = 6.0, box = Vector3(r * .76, r * .76, maxf(.05, gear_w(p) * .5)), kg = m, disc = p.duplicate(), was = p.id}, at, q)
		x.pt.disc.warp = 1.0
		x.v = vel + dir * kick * .5
		x.w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 3.0
		x.shy = sim.time + .25
	elif p.k == "axle" and mt == "Iron":
		var n := v(p.a).distance_to(v(p.b))
		var x := loose({k = "log", name = "bent axle", mat = "Iron", t = p.t, sharp = 0, kg = m, a = [0, 0, 0], b = [n, 0, 0], kink = randf_range(.5, .9), was = p.id}, at, q)
		x.v = vel + dir * kick * .5
		x.shy = sim.time + .25
	elif p.k == "gear":
		# wedges, like a cake
		var r := gear_r(p)
		var n := 3 if r < .16 else 5 if r < .45 else 7
		for i in n:
			var a := i * TAU / n
			out.call(Vector3(cos(a), sin(a), 0) * r * .5, Vector3(r * .47, r * .27, .045), m / n, 0.0, a)
	elif p.k == "stone":
		if p.size > 26:
			var n := 6 if p.size > 70 else 4
			for i in n:
				var a := i * TAU / n
				var r: float = p.size / 400.0
				out.call(Vector3(cos(a) * r, (randf() - .5) * r, sin(a) * r), Vector3.ZERO, 0.0, p.size * randf_range(.42, .58))
	elif p.k == "wall" or p.k == "platform":
		var gr := grid(p)
		var gone: Dictionary = p.get("gone", {})
		_debris(p, b, range(gr.nu * gr.nv).filter(func(i): return not gone.has(i)), dir, kick, vel)
	elif p.k == "stairs" and b and b.bo.size() > 0:
		# the steps lie side by side
		var h := Vector3(v(p.a).distance_to(v(p.b)) * .5, p.h * .35, p.w * .5)
		var n := clampi(roundi(h.x * 2.0 / .32), 3, 9)
		var tall := h.y > .9 or mt == "Stone"
		for i in n:
			for k in 2 if tall else 1:
				var o := Vector3(((i + .5) / n * 2.0 - 1.0) * h.x, h.y + ((k - .5) * h.y if tall else 0.0), 0)
				if mt == "Stone":
					out.call(o, Vector3.ZERO, 0.0, clampf(h.x * 2.0 / n * 110.0, 12.0, 60.0))
				else:
					var side := Vector3((maxf(.35, h.y * .95) * .5 if tall else maxf(.3, h.z * .8)) * randf_range(.6, 1.1), minf(.06, h.z if tall else h.y) * randf_range(.5, 1.0), h.x / n * randf_range(.4, .95))
					out.call(o, side, minf(40.0, m / n / 2.0), 0.0, PI / 2 if tall else 0.0)
	else:
		var n := 6 if p.k == "winch" else 2 if R.ARMJ.has(p.k) else 4
		var l2 := .7 if p.k == "winch" else v(p.a).distance_to(v(p.b)) * .5 if p.has("b") else .4
		for i in n:
			out.call(Vector3(randf() - .5, randf() - .5, randf() - .5) * .3, Vector3(l2 * randf_range(.3, .65), randf_range(.02, .04), randf_range(.025, .06)), minf(9.0, m / n))


# ---------------------------------------------------------------- walls and platforms, plank by plank

var stub := .3 ## no piece that breaks off a beam is shorter than this
const CELL := .17 ## a piece of plank of 30 x 70 cm breaks at this share of what need_j() says of the whole part


## the blow breaks the plank it hits. What is left of it goes on into the planks beside it
func _harm_cells(l: Live, e: float, pt: Vector3, dir: Vector3, by: Dictionary) -> String:
	var gr := grid(l.p)
	var n: int = gr.nu * gr.nv
	if l.cells.size() != n:
		l.cells.resize(n)
	var gone: Dictionary = l.p.get("gone", {})
	var ch := cell_half(gr)
	var need: float = need_j(l.p) * CELL * 4.0 * ch[gr.u] * ch[gr.v] / .21
	var at := place(l, pt) - v(l.p.get("off", [0, 0, 0]))
	at = at.clamp(-gr.h, gr.h)
	var tool := tool_k(by, l.p)
	var c := -1
	var best := 1e9
	for i in n:
		if not gone.has(i):
			var d := ((at - cell_mid(gr, i)).abs() - ch).clamp(Vector3.ZERO, Vector3.INF).length()
			if d < best:
				best = d
				c = i
	var f := e * tool / need
	if c < 0 or f < .025:
		return ""
	bit = minf(f, 1.0)
	cracked = l.cells[c] < .5 and l.cells[c] + f >= .5
	l.cells[c] += f
	l.dam = l.cells[c]
	_notch(l, f, l.dam, pt, dir, by)
	if Iron.is_(l.p) and not l.segs.is_empty() and Flex.crook(l) > .03: # a bent plate only gets more dents
		l.cells[c] = minf(l.cells[c], .99)
		l.dam = l.cells[c]
	if l.dam < 1.0:
		return "hurt"
	var left := (l.dam - 1.0) * need
	var broken: Array = [c]
	var rest := []
	for i in n:
		if i != c and not gone.has(i):
			rest.append([((at - cell_mid(gr, i)).abs() - ch).clamp(Vector3.ZERO, Vector3.INF).length() + randf() * .12, i])
	if left > 0.0:
		rest.sort_custom(func(x, y): return x[0] < y[0])
		for x in rest:
			var cost: float = need * (1.0 - l.cells[x[1]]) * (1.0 + x[0] * 2.0 + 30.0 * pow(maxf(0.0, x[0] - .45), 2.0)) # planks far away feel little of it
			if left < cost:
				l.cells[x[1]] += left / cost * (1.0 - l.cells[x[1]]) * .8
				break
			left -= cost
			broken.append(x[1])
	took = maxf(need * .2, e * tool - maxf(0.0, left)) / tool
	# the planks beside it lose some of their hold
	for i in broken:
		for k in _beside(gr, i):
			l.cells[k] = minf(.95, l.cells[k] + .12)
	if n - gone.size() - broken.size() < n * .2 or live.size() > 220:
		shatter(l, pt, dir, e)
		return "broke"
	_hole(l, broken, dir, e)
	return "broke"


static func _beside(gr: Dictionary, i: int) -> Array:
	var nv: int = gr.nv
	var out := []
	if i % nv > 0:
		out.append(i - 1)
	if i % nv < nv - 1:
		out.append(i + 1)
	if i >= nv:
		out.append(i - nv)
	if i < nv * (gr.nu - 1):
		out.append(i + nv)
	return out


## what still hangs together
static func _islands(gr: Dictionary, left: Dictionary) -> Array:
	var out := []
	var free := left.duplicate()
	while not free.is_empty():
		var c := {}
		var open := [free.keys()[0]]
		free.erase(open[0])
		while not open.is_empty():
			var i: int = open.pop_back()
			c[i] = true
			for k in _beside(gr, i):
				if free.has(k):
					free.erase(k)
					open.append(k)
		out.append(c)
	return out


## Does this piece of a wall still stand in the ground? When nearly all its planks are cut through below, it falls
func _rooted(p: Dictionary, b: S.Body, gr: Dictionary, c: Dictionary) -> bool:
	var ch := cell_half(gr)
	var boards := {}
	var feet := 0
	for i in c:
		boards[i / int(gr.nv)] = true
		var w := b.to_w(cell_mid(gr, i) + v(p.get("off", [0, 0, 0])))
		var down: float = absf((b.q * Vector3.UP).y) * ch.y + absf((b.q * Vector3.RIGHT).y) * ch.x
		if w.y - down < sim.ground_at(w.x, w.z) + .15:
			feet += 1
	return feet > 0 and (boards.size() < 3 or feet >= boards.size() * .25)


## these cells break out. What no longer hangs together with the rest becomes a part of its own
func _hole(l: Live, broken: Array, dir: Vector3, e: float) -> void:
	Flex.stiffen(self, l) # boards with a hole in them no longer bend
	var p := l.p
	var b := l.body
	var gr := grid(p)
	var off := v(p.get("off", [0, 0, 0]))
	var left := {}
	for i in gr.nu * gr.nv:
		if not p.get("gone", {}).has(i) and not broken.has(i):
			left[i] = true
	var held := []
	for j in sim.joints:
		if not j.dead and (j.a == b or j.b == b):
			held.append(j.la if j.a == b else j.lb)
	var keep := []
	for c in _islands(gr, left):
		var fixed := b.im == 0.0 and _rooted(p, b, gr, c)
		if not fixed and c.size() <= 2 and not held.any(func(x): return self._near_cells(gr, c, x - off) < .1):
			broken.append_array(c.keys()) # a stump of a board falls down
		else:
			keep.append([c, fixed])
	_fresh_bits.clear()
	_debris(p, b, broken, dir, minf(9.0, sqrt(2.0 * e / maxf(4.0, mass_of(p) * broken.size() / (gr.nu * gr.nv))) * .6), b.v if b.im != 0.0 else Vector3.ZERO)
	if keep.is_empty():
		return shatter(l, b.p, dir, e, true)
	_rebuild(l, keep, dir if b.im == 0.0 else Vector3.ZERO)
	for f in _fresh_bits: # they fly out of the hole they were in
		for h in heirs:
			sim.let_part(f, h.body)


static func _near_cells(gr: Dictionary, c: Dictionary, x: Vector3) -> float:
	var ch := cell_half(gr)
	var best := 1e9
	for i in c:
		var d := (x - cell_mid(gr, i)).abs() - ch
		d[3 - gr.u - gr.v] = 0.0
		best = minf(best, d.clamp(Vector3.ZERO, Vector3.INF).length())
	return best


## a platform with holes snaps between two rows of cells
func _part_cells(l: Live, ax: int, s: float) -> bool:
	var gr := grid(l.p)
	var off := v(l.p.off)
	var two := [{}, {}]
	for i in gr.nu * gr.nv:
		if not l.p.gone.has(i):
			two[1 if (cell_mid(gr, i) + off)[ax] > s else 0][i] = true
	if two[0].is_empty() or two[1].is_empty():
		return false
	var keep := []
	for t in two:
		for c in _islands(gr, t):
			keep.append([c, false])
	_rebuild(l, keep, Vector3.ZERO)
	for h in heirs:
		h.body.bsig *= 6.0
	return true


## the old part goes, and each of these sets of cells becomes a part. keep: [[cells, stands in the ground]]
func _rebuild(l: Live, keep: Array, push: Vector3) -> void:
	var p := l.p
	var b := l.body
	var gr := grid(p)
	var off := v(p.get("off", [0, 0, 0]))
	var made_: Array[S.Body] = []
	var offs := []
	heirs = []
	sim.drop_keep(b)
	for x in keep:
		var c: Dictionary = x[0]
		var o := Vector3.ZERO
		if not x[1]: # what is loose turns round its own middle
			for i in c:
				o += cell_mid(gr, i)
			o = o / c.size() + off
		var np := p.duplicate()
		_piece += 1
		np.id = _piece
		np.was = p.id
		np.erase("q")
		np.dug = x[1]
		np.off = arr(off - o)
		np.gone = {}
		for i in gr.nu * gr.nv:
			if not c.has(i):
				np.gone[i] = true
		var nb := S.Body.new()
		nb.pt = np
		_boxes(gr, c, off - o, nb)
		nb.walk = b.walk
		nb.p = b.to_w(o)
		nb.q = b.q
		if b.im != 0.0:
			nb.v = b.vel_at(nb.p - b.p)
			nb.w = b.w
		if not x[1]:
			_weigh(np, nb, 0.0)
			nb.damp = maxf(b.damp, .3)
			if b.im == 0.0: # it loses its hold in the ground and goes over
				nb.v = push * Vector3(1, 0, 1) * .5
				nb.w = Vector3.UP.cross(push) * .5
		sim.add(nb)
		if b.bend:
			_bend_of(np, nb, 0.0, 0)
			nb.bsig = b.bsig
		made_.append(nb)
		offs.append(o)
		var cuts := _cuts_of(l, o, func(y): return self._near_cells(gr, c, y - off) < .02)
		heirs.append(_live(np, nb, cuts, l.cells.duplicate()))
	_hand_over(b, made_, offs, func(y: Vector3) -> int:
		var n := -1
		var best := .12
		for i in keep.size():
			var d: float = self._near_cells(gr, keep[i][0], y - off)
			if d < best:
				best = d
				n = i
		return n, false)
	_gone(l)


## as few boxes as will do
func _boxes(gr: Dictionary, c: Dictionary, off: Vector3, b: S.Body) -> void:
	var nv: int = gr.nv
	var ch := cell_half(gr)
	var all := []
	var was := {}
	for i in gr.nu:
		var now := {}
		var j := 0
		while j < nv:
			if not c.has(i * nv + j):
				j += 1
				continue
			var j0 := j
			while j < nv and c.has(i * nv + j):
				j += 1
			var k := Vector2i(j0, j)
			if was.has(k): # the same piece of the board before this one
				now[k] = was[k]
				now[k][1] = i
			else:
				now[k] = [i, i, j0, j - 1]
				all.append(now[k])
		was = now
	for x in all:
		var o := (cell_mid(gr, x[0] * nv + x[2]) + cell_mid(gr, x[1] * nv + x[3])) * .5
		var h: Vector3 = gr.h
		h[gr.u] = ch[gr.u] * (x[1] - x[0] + 1)
		h[gr.v] = ch[gr.v] * (x[3] - x[2] + 1)
		b.bo.append(o + off)
		b.bh.append(h)


## a platform is as strong as the boards left where it is weakest
func _bend_cells(p: Dictionary, b: S.Body, ax: int, th: float, s: float) -> void:
	var gr := grid(p)
	var rows := {}
	var far := 0.0
	for i in gr.nu * gr.nv:
		if not p.gone.has(i):
			var r: int = i % int(gr.nv) if ax == gr.v else i / int(gr.nv)
			rows[r] = rows.get(r, 0) + 1
	for i in b.bo.size():
		far = maxf(far, absf(b.bo[i][ax]) + b.bh[i][ax])
	if far < .35:
		return
	var w: float = rows.values().min() * 2.0 * cell_half(gr)[gr.u if ax == gr.v else gr.v]
	sim.track(b, ax, far * 2.0, [[2 if ax == 0 else 0, w * th * th / 6.0], [1, th * w * w / 6.0]], s * _board(p))


## Broken cells fly as planks of all lengths and widths, or as stones
func _debris(p: Dictionary, b: S.Body, cells: Array, dir: Vector3, kick: float, vel: Vector3) -> void:
	var gr := grid(p)
	var off := v(p.get("off", [0, 0, 0]))
	var ch := cell_half(gr)
	var has := {}
	for i in cells:
		has[i] = true
	var kg := mass_of(p) / maxf(1.0, gr.nu * gr.nv - p.get("gone", {}).size())
	var fling := func(x: Dictionary, o: Vector3, q: Quaternion) -> void:
		var f := loose(x, b.to_w(o + off), b.q * q)
		f.p.y = maxf(f.p.y, .08 + sim.ground_at(f.p.x, f.p.z))
		f.damp = .6
		f.shy = sim.time + .25
		f.v = vel + dir * kick * (.3 + randf() * .9) + Vector3(randf() - .5, randf(), randf() - .5) * 1.8
		f.w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 7.0
		_fresh_bits.append(f)
	if gr.blocks or p.mat == "Stone":
		for i in cells:
			if live.size() > 240 or cells.size() > 16 and randf() < 1.0 - 16.0 / cells.size():
				continue
			fling.call({k = "stone", size = clampf(minf(ch[gr.u], ch[gr.v]) * 200.0, 12.0, 60.0) * randf_range(.6, 1.1)}, cell_mid(gr, i), Quaternion.IDENTITY)
		return
	# x of a splinter is the way of the grain
	var turn := Quaternion(Vector3.BACK, PI / 2) if gr.v == 1 else Quaternion.IDENTITY
	var thin: float = gr.h[3 - gr.u - gr.v]
	var all := []
	for i in gr.nu:
		var j := 0
		while j < gr.nv:
			if not has.has(i * int(gr.nv) + j):
				j += 1
				continue
			var j0 := j
			while j < gr.nv and has.has(i * int(gr.nv) + j):
				j += 1
			var a: float = -gr.h[gr.v] + j0 * ch[gr.v] * 2.0
			var e: float = -gr.h[gr.v] + j * ch[gr.v] * 2.0
			while e - a > .05:
				var n := randf_range(.35, 1.5)
				if e - a - n < .3:
					n = e - a
				all.append([i, a, a + n])
				a += n
	all.shuffle()
	var many := all.size()
	for k in mini(many, 20):
		if live.size() > 240:
			return
		var x: Array = all[k]
		var o := cell_mid(gr, x[0] * int(gr.nv))
		o[gr.v] = (x[1] + x[2]) * .5
		var half: float = (x[2] - x[1]) * .5
		var w: float = ch[gr.u]
		# a board often splits along the grain
		var part_ := randf_range(.3, .7) if many < 9 and randf() < .65 else 1.0
		for side in 2 if part_ < 1.0 else 1:
			var s := part_ if side == 0 else 1.0 - part_
			var at := o
			at[gr.u] += (-1.0 + s if side == 0 else 1.0 - s) * w
			var l := half * randf_range(.7, .98)
			var t := minf(thin, .11) * randf_range(.55, .95)
			var box := Vector3(l, w * s * .9, t) if gr.v == 1 else Vector3(l, t, w * s * .9)
			fling.call({k = "shard", name = "broken " + name_of(p), mat = p.mat, t = maxf(3.0, minf(box.y, box.z) * 200.0), box = box, kg = clampf(kg * half / ch[gr.v] * s * .8, .2, 40.0), brk = {ax = 0, lo = randf() * 99.0, hi = randf() * 99.0}, was = p.id}, at, turn)


# ---------------------------------------------------------------- notches

## a blow leaves its mark where it fell. Another one in the same place makes it deeper
func _notch(l: Live, f: float, dam: float, pt: Vector3, dir: Vector3, by: Dictionary) -> void:
	var p := l.p
	var b := near(l, pt)
	if not b or not p.k in ["beam", "log", "wall", "platform"] or not p.mat in ["Pine", "Oak", "Ironwood", "Iron"]:
		return
	var x := b.to_l(pt)
	var n := Vector3.ZERO
	var grain := 1 if p.k == "wall" else 0
	var deep := 0.0
	if b.bo.size() > 0:
		var i := 0
		for k in b.bo.size():
			if S.box_d(b.bo[k], b.bh[k], x) < S.box_d(b.bo[i], b.bh[i], x):
				i = k
		n = S.box_n(b.bo[i], b.bh[i], x)
		n[grain] = 0.0
		var k := n.abs().max_axis_index()
		n = Vector3.ZERO if n.length() < .5 else n * Vector3(float(k == 0), float(k == 1), float(k == 2))
		deep = b.bh[i][k] * 2.0
	else:
		n = Vector3(0, x.y, x.z)
		deep = b.cr[0] * 2.0
	if n.length() < .001:
		return
	n = n.normalized()
	x += b.off
	if Iron.is_(p):
		return _dent(l, f, x, n, deep)
	var k: String = by.get("k", "")
	var edge := k in ["axe", "sword", "knife", "spear"]
	var add := deep * ((.05 + .45 * minf(f, 1.0)) if edge else (.02 + .12 * minf(f, 1.0)))
	var c := {}
	for o in l.cuts:
		if o.n.dot(n) > .7 and absf(o.p[grain] - x[grain]) < .12 and o.p.distance_to(x) < .3 and o.dent != edge:
			c = o
	if c.is_empty():
		if l.cuts.size() >= 14:
			l.cuts.remove_at(randi() % 7)
		c = {p = x, n = n, d = 0.0, w = 0.0, c = 0.0, r = {axe = .09, sword = .12, knife = .02, spear = .02}.get(k, .12), dent = not edge, sd = randf() * 99.0}
		l.cuts.append(c)
	c.d = minf(c.d + add, deep * (.55 if edge else .2))
	c.w = c.d * .75 + .018 if edge else .05 + c.d * 1.5
	c.c = clampf(dam * .95 - .1, 0.0, .85)
	l.stale = true


## iron has no notches. A plate bulges, a beam gets a dent
func _dent(l: Live, f: float, x: Vector3, n: Vector3, deep: float) -> void:
	var sheet := flat(l.p)
	var add := .3 * pow(minf(f, 1.0), .6) if sheet else deep * .22 * pow(minf(f, 1.0), .5)
	var most := .4 if sheet else deep * .3
	if sheet: # a thick plate does not bulge, it is only dented
		var k := Iron.solid(deep)
		add *= lerpf(1.0, .35, k)
		most = lerpf(most, minf(deep * .3, .12), k)
	for c in l.cuts:
		if c.n.dot(n) > .7 and c.p.distance_to(x) < (.25 if sheet else .1):
			c.d = minf(c.d + add, most)
			c.w = c.w if sheet else .04 + c.d * 1.2
			l.stale = true
			return
	if l.cuts.size() >= 16:
		l.cuts.remove_at(randi() % 7)
	l.cuts.append({p = x, n = n, d = minf(add, most), w = .04 + add * 1.2, c = 0.0, r = .2 if sheet else .1, dent = true, sd = randf() * 99.0})
	l.stale = true


## too weak to do harm at once, but it adds up
func nibble(l: Live, f: float, pt: Vector3) -> void:
	if l.p.k == "wall" or l.p.k == "platform":
		if l.cells.size() > 0:
			for i in l.cells.size():
				if _near_cells(grid(l.p), {i: true}, place(l, pt) - v(l.p.get("off", [0, 0, 0]))) <= 0.0:
					l.cells[i] = minf(.99, l.cells[i] + f / CELL)
					return
	else:
		l.dam = minf(.99, l.dam + f)
