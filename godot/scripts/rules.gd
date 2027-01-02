extends RefCounted
## Every number that decides an outcome. No drawing, no physics engine. Moved over from rules.js, body.js, gear.js and people.js.

const GRAV := 14.0
const BLEED := .38
const GIVE := .02 ## wood bends: how far its outermost fibres stretch before they tear. `flex` is each kind against this
const MATS := {
	Pine = {rho = 500.0, hard = .3, bend = 28e6, shear = 5e6, flex = 1.25, c = 0xb58a55},
	Oak = {rho = 750.0, hard = .6, bend = 46e6, shear = 8e6, flex = 1.0, c = 0x8a5f38},
	Ironwood = {rho = 1150.0, hard = 1.0, bend = 75e6, shear = 13e6, flex = .7, c = 0x57382c},
	Iron = {rho = 7800.0, hard = 1.0, bend = 220e6, shear = 90e6, c = 0x5d6064},
	Stone = {rho = 2600.0, hard = .9, bend = 20e6, shear = 12e6, c = 0x77736a},
}
const ROPES := {
	Rope = {max = 16000.0, c = 0xc9b68c, r = .035, cut = 430.0},
	Chain = {max = 70000.0, c = 0x55585c, r = .05, cut = 2600.0},
}
const COL := {none = 0x3a322b, red = 0xd02a30, blue = 0x3f78b8, yellow = 0xd9a92e}
const TOUGH := {Pine = .55, Oak = 1.0, Ironwood = 1.7, Iron = 7.0, Stone = 1.1}

# ---------------------------------------------------------------- weapons

const REACH_FIST := .1
## j: what an ordinary person puts into one blow. wind, hit, dur: seconds
const WEAPONS := {
	fist = {j = 55.0, kg = 4.0, len = .1, wind = .1, hit = .2, dur = .44, cost = 5.0, cut = false, stab = true, w = {R = .04, sharp = 0.0, hard = .5}},
	knife = {j = 50.0, kg = .3, len = .34, wind = .13, hit = .23, dur = .43, cost = 2.5, cut = true, stab = true, w = {R = .013, sharp = .95, hard = 1.0, edge = .07, wedge = .05, t0 = .001, cut = .09, thin = true, max = .05}},
	sword = {j = 135.0, kg = 1.2, len = .95, wind = .21, hit = .35, dur = .65, cost = 5.0, cut = true, stab = true, w = {R = .05, sharp = .95, hard = 1.0, edge = .12, wedge = .05, t0 = .0015, cut = .13, max = .2}},
	axe = {j = 140.0, kg = .9, len = .55, wind = .26, hit = .42, dur = .78, cost = 5.5, cut = true, stab = false, w = {R = .05, sharp = .95, hard = 1.0, edge = .1, cut = .11, max = .14}},
	mace = {j = 165.0, kg = 1.7, len = .68, wind = .31, hit = .49, dur = .91, cost = 7.5, cut = true, stab = false, w = {R = .032, sharp = 0.0, hard = 1.0, max = .1}},
	hammer = {j = 95.0, kg = 1.1, len = .42, wind = .2, hit = .33, dur = .64, cost = 4.5, cut = true, stab = false, w = {R = .022, sharp = 0.0, hard = 1.0, max = .1}},
	crowbar = {j = 120.0, kg = 1.6, len = .62, wind = .27, hit = .43, dur = .8, cost = 6.0, cut = true, stab = true, w = {R = .02, sharp = 0.0, hard = 1.0, max = .1}},
	torch = {j = 70.0, kg = .8, len = .66, wind = .19, hit = .33, dur = .62, cost = 4.0, cut = true, stab = true, w = {R = .035, sharp = 0.0, hard = .45, max = .1}},
	spear = {j = 120.0, kg = 1.3, len = 1.9, wind = .19, hit = .3, dur = .6, cost = 5.0, cut = false, stab = true, w = {R = .022, sharp = .95, hard = 1.0, cut = .07, thin = true, max = .5}},
}
const IRONS := ["mace", "hammer", "crowbar"] ## what only crushes, and is iron
const STAB := {j = 120.0, kg = 1.2, len = .95, wind = .19, hit = .3, dur = .6, cost = 5.0, cut = true, stab = true, w = {R = .02, sharp = .95, hard = 1.0, cut = .07, thin = true, max = .4}}
const JAB := {j = 65.0, kg = .3, len = .34, wind = .11, hit = .2, dur = .4, cost = 2.5, cut = true, stab = true, w = {R = .013, sharp = .95, hard = 1.0, cut = .05, thin = true, max = .2}}
const THRUST := {sword = STAB, knife = JAB} ## what both cuts and stabs, when it stabs
const ARMJ := {spear = 900.0, axe = 2600.0, sword = 6500.0, knife = 4500.0, mace = 5500.0, hammer = 3200.0, crowbar = 12000.0, stick = 420.0, torch = 700.0}
## the wood of each handle
const SHAFT := {spear = 0xa07a4a, axe = 0x9a6f40, mace = 0x5a4030, torch = 0x6b4c2e, hammer = 0x7a5836}
static var _arms := {}


## what is left of a weapon still works, only shorter. cut: which piece of the whole one it is, 0 the grip and 1 the point.
## A stick is what stays in your hand when the head is gone: cut.y is its length in metres
static func weapon(k: String, cut := Vector2(0, 1), thrust := false) -> Dictionary:
	if k == "":
		k = "fist"
	var w0: Dictionary = WEAPONS.spear if k == "stick" else THRUST[k] if thrust and THRUST.has(k) else WEAPONS[k]
	if k != "stick" and cut == Vector2(0, 1):
		return w0
	var id := [k, cut, thrust]
	if _arms.has(id):
		return _arms[id]
	var o: Dictionary = w0.duplicate(true)
	_arms[id] = o
	var s := cut.y - cut.x
	if k == "stick":
		# splinters tear flesh, but they are only wood
		o.merge({len = s, kg = .7 * s, j = 45.0 + 55.0 * minf(1.0, s), cut = true, w = {R = .03, sharp = .5, hard = .55, cut = .05, max = .16}}, true)
		return o
	o.len = w0.len * s
	var fast := lerpf(.78, 1.0, s)
	for t in ["wind", "hit", "dur"]:
		o[t] = w0[t] * fast
	o.j = w0.j * lerpf(.5, 1.0, s)
	o.w.max = minf(w0.w.max, o.len * .6)
	if SHAFT.has(k):
		o.kg = w0.kg * (.65 + .35 * s) # the head weighs most
	else:
		o.kg = w0.kg * s
		if cut.y < .97 and thrust:
			o.w.sharp = .6
		if cut.x > 0.0: # a point without a grip only stabs
			o.cut = false
			o.stab = true
			o.w = STAB.w.duplicate()
			o.w.max = o.len * .6
	return o


static func arm_item(k: String, cut := Vector2(0, 1), c := 0) -> Dictionary:
	var w := weapon(k, cut)
	var blunt := k in IRONS or k in ["stick", "torch"] or (cut.y < .97 and k != "axe")
	var p := {k = k, mat = "Oak" if k in ["stick", "torch"] else "Iron", kg = w.kg, t = 4, sharp = 0 if blunt else 95, a = [0, 0, 0], b = [w.len, 0, 0]}
	if k == "stick":
		p.merge({cut = cut, c = c, name = "broken stick", brk = {ax = 0, lo = null, hi = randf() * 99.0}})
	elif cut != Vector2(0, 1):
		p.cut = cut
		p.name = "broken " + k
		if cut.x > 0.0:
			p.name = {spear = "short spear", axe = "axe head", mace = "mace head", torch = "torch head", sword = "sword point", knife = "knife point", hammer = "hammer head", crowbar = "piece of a crowbar"}[k]
	return p


## the hammer that mends machines, see mend.gd
static func mender() -> Dictionary:
	var p := arm_item("hammer")
	p.mend = true
	p.name = "repair hammer"
	return p


## a weapon breaks in two: [what stays at the grip, what falls off]. A piece too small to use is {}
static func halves(p: Dictionary) -> Array:
	var cut: Vector2 = p.get("cut", Vector2(0, 1))
	var m := lerpf(cut.x, cut.y, randf_range(.42, .62))
	var l := []
	var k: String = p.k
	for i in 2:
		var q := Vector2(cut.x, m) if i == 0 else Vector2(m, cut.y)
		if k == "stick" or (SHAFT.has(k) and i == 0):
			var length: float = (q.y - q.x) * (1.0 if k == "stick" else float(WEAPONS[k].len))
			l.append(arm_item("stick", Vector2(0, length), p.get("c", SHAFT.get(k, 0xa07a4a))) if length > .17 else {})
		else:
			l.append(arm_item(k, q) if (q.y - q.x) * WEAPONS[k].len > .12 else {})
	return l

# ---------------------------------------------------------------- armour

## edge, point: pressure (Pa) needed to get through. thru: share of a stopped blow that still reaches the body
const KIND := {
	leather = {n = "Leather", mark = "scuffed", t = .008, edge = 5.5e7, point = 2.3e7, thru = .8, tough = 1500.0, kg = {head = .5, chest = 3.2, hands = .3, legs = 1.7, feet = .9}},
	chain = {n = "Chain mail", mark = "bent", t = .004, edge = 1.1e9, point = 1.25e8, thru = .68, tough = 4200.0, kg = {head = 1.7, chest = 8.6, hands = .9, legs = 4.6, feet = 1.5}},
	plate = {n = "Plate", mark = "dented", t = .004, edge = 2e9, point = 9e8, thru = .33, tough = 9500.0, kg = {head = 2.6, chest = 11.0, hands = 1.6, legs = 7.0, feet = 2.4}},
}
const SLOTS := {
	head = ["head"], chest = ["chest", "belly", "upperarm_L", "upperarm_R"], hands = ["forearm_L", "forearm_R"],
	legs = ["thigh_L", "thigh_R", "shin_L", "shin_R"], feet = ["shin_L", "shin_R"],
}
const SHIELD := {
	buckler = {name = "buckler", kg = 1.4, R = .18, reach = .8, need = 9000.0, mat = "Iron"},
	round = {name = "round shield", kg = 3.4, R = .33, reach = .94, need = 3200.0, mat = "Oak"},
	heater = {name = "kite shield", kg = 4.4, R = .38, reach = .99, need = 4200.0, mat = "Oak"},
}
const OUTFITS := {
	vagrant = {w = 3.0, say = "A vagrant", arms = [["knife", 3], ["axe", 2], ["mace", 1], ["", 1]], shield = [["", 9], ["buckler", 1]], wear = {leather = .22}, skill = [.1, .4], str = [.8, 1.05]},
	raider = {w = 4.0, say = "A raider", arms = [["axe", 4], ["sword", 3], ["spear", 2], ["mace", 1]], shield = [["", 4], ["round", 5], ["buckler", 1]], wear = {leather = .6, chain = .12}, skill = [.3, .65], str = [.95, 1.25]},
	soldier = {w = 3.0, say = "A soldier", arms = [["sword", 4], ["spear", 4], ["mace", 2]], shield = [["", 2], ["heater", 5], ["round", 3]], wear = {chain = .68, plate = .14, leather = .12}, skill = [.5, .8], str = [1.0, 1.3]},
	knight = {w = 1.6, say = "A knight", arms = [["sword", 5], ["mace", 4], ["axe", 2]], shield = [["", 4], ["heater", 6]], wear = {plate = .84, chain = .14}, skill = [.65, .95], str = [1.15, 1.5]},
	king = {w = 0.0, say = "A king", arms = [["axe", 1]], shield = [["heater", 1]], wear = {plate = 1.0}, skill = [.9, 1.0], str = [1.5, 1.7]},
}
## joules a blunt blow needs to burst a part instead of only breaking it
const BURST := {
	man = {head = 850.0, chest = 3500.0, belly = 3000.0, limb = 1300.0},
	troll = {head = 22000.0, chest = 70000.0, belly = 60000.0, limb = 18000.0},
}


static func base(part: String) -> String:
	return part.trim_suffix("_L").trim_suffix("_R")


## is this spot covered? "yes", "" (nothing there) or the name of a real opening. l: the place on the body part
static func covers(slot: String, kind: String, part: String, l: Vector3) -> String:
	var p := kind == "plate"
	var le := kind == "leather"
	var n := base(part)
	var az := absf(l.z)
	match slot:
		"head":
			if p:
				return "neck" if l.y < -.135 else "eye slit" if l.x > .05 and absf(l.y - .02) < .021 and az < .075 else "yes"
			if le:
				return "yes" if l.y > .035 or (l.x < -.02 and l.y > -.08) else "neck" if l.y < -.12 else "open face"
			return "open face" if l.x > .035 and l.y < .06 and l.y > -.1 and az < .055 else "yes"
		"chest":
			if n == "chest":
				if l.y > (.185 if p else .21):
					return "neck"
				if (p and az > .12 and l.y > 0.0 and l.y < .165) or (le and az > .14 and l.y > .04 and l.y < .16):
					return "armpit"
				return "waist" if p and l.y < -.19 else "yes"
			if n == "belly":
				return "waist" if p and l.y > .075 else "yes" if l.y > -.27 else ""
			return "yes" if l.y > (0.0 if le else -.095) else "" if le else "elbow"
		"hands":
			return "yes" if l.y < (-.09 if le else .1) else "" if le else "elbow"
		"legs":
			if n == "thigh":
				return "back of the knee" if p and l.y < -.14 and l.x < .01 else "yes"
			if l.y > -.15:
				return "back of the knee" if p and l.y > .13 and l.x < .01 else "yes"
			return ""
	return "yes" if l.y <= -.15 else ""


# ---------------------------------------------------------------- the body in layers

static var bone := 1.7 ## how much more a bone stands than flesh and real bone would: a blade often stops at it
static var column := true ## something thick does not bore through a spine, it snaps it. SNAP: J, a man and a troll
const SNAP := [700.0, 9000.0]
static var keen := 1.5 ## an edge that is stopped in a bone does not snap it as easily as a club does

static func _l(n: String, t: float, res: float, bleed := 0.0, brk := 0.0) -> Dictionary:
	return {n = n, t = t, res = res, bleed = bleed, bone = brk > 0.0, brk = brk, arm = false}


## a cut that lands under the jaw or just above the collarbones goes across the neck
static func on_neck(part: String, at: Vector3) -> bool:
	return at.y < -.118 or at.y < -.08 and at.x < .04 if part == "head" else part == "chest" and (at.y > .185 or at.y > .165 and absf(at.z) < .08)


## edge: a blade that is drawn across it. It is wider than the neck, so it opens the artery and the throat
static func _neck(z: float, edge := false) -> Array:
	var a := [_l("Skin", .004, 1.4e6)]
	if edge:
		return a + [_l("Muscle", .008, 6e5, .1), _l("Neck artery", .008, 3e5, 1.0), _l("Throat", .02, 3e5, .7), _l("Neck bone", .03, 8e6, 0, 230), _l("Back of the neck", .02, 6e5, .1)]
	if absf(z) > .018:
		a += [_l("Muscle", .012, 6e5, .1), _l("Neck artery", .012, 3e5, 2.6)]
	else:
		a.append(_l("Throat", .028, 3e5, .7))
	return a + [_l("Neck bone", .03, 8e6, 0, 230), _l("Back of the neck", .02, 6e5, .1)]


## a human: the same kind of layers as a troll, only much thinner. at: where it landed, or null
static func thin_layers(part: String, z: float, at, edge := false) -> Array:
	var c := absf(z) < .03
	var x: float = at.x if at != null else .09
	var y: float = at.y if at != null else 0.0
	var has: bool = at != null
	var s := _l("Skin", .004, 1.4e6)
	match base(part):
		"head":
			if has and (y < -.118 or edge and on_neck("head", at)):
				return _neck(z, edge)
			if has and x > .045 and absf(y - .018) < .02 and absf(z) > .01 and absf(z) < .055:
				return [s, _l("Eye", .02, 1.5e5, .12), _l("Brain", .12, 2e5, .6), _l("Back of the skull", .008, 1.1e7, 0, 9e9)]
			if has and x > .03 and y < -.05:
				return [s, _l("Jaw", .014, 9e6, 0, 80), _l("Throat", .05, 3e5, .6), _l("Neck bone", .03, 8e6, 0, 300)]
			return [s, _l("Skull", .008, 1.1e7, 0, 95), _l("Brain", .14, 2e5, .6), _l("Back of the skull", .008, 1.1e7, 0, 9e9)]
		"chest":
			if has and (y > .185 or edge and on_neck("chest", at)):
				return _neck(z, edge)
			var a := [s, _l("Muscle", .02, 6e5, .05), _l("Ribs", .008, 8e6, 0, 115)]
			if absf(z + .025) < .05 and y > -.07 and y < .1:
				a.append(_l("Heart", .06, 4e5, 2.5))
			a.append(_l("Lung", .08, 2e5, .35))
			a.append(_l("Spine", .04, 9e6, 0, 9e9) if c else _l("Lung", .05, 2e5, .2))
			a.append(_l("Back", .03, 6e5, .05))
			return a
		"belly":
			var a := [s, _l("Fat", .02, 3e5, .02), _l("Muscle", .015, 6e5, .06)]
			if has and y > .04 and z > .01:
				a.append(_l("Liver", .07, 2.5e5, .7))
			a.append(_l("Guts", .07 if has and y < -.1 else .12, 2.5e5, .3))
			if has and y < -.1:
				a.append(_l("Hip bone", .02, 9e6, 0, 420))
			elif c:
				a.append(_l("Spine", .04, 9e6, 0, 9e9))
			a.append(_l("Back", .04, 6e5, .05))
			return a
		"thigh":
			var a := [s]
			if z * (1.0 if part.ends_with("_L") else -1.0) > .02 and has:
				a.append(_l("Leg artery", .02, 4e5, 1.6))
			return a + [_l("Muscle", .055, 6e5, .28), _l("Thigh bone", .03, 9e6, 0, 240), _l("Back muscle", .05, 6e5, .1)]
		"shin":
			return [s, _l("Shin bone", .026, 9e6, 0, 150), _l("Calf", .06, 6e5, .12)]
		"upperarm":
			return [s, _l("Muscle", .025, 6e5, .15), _l("Arm bone", .022, 8e6, 0, 115), _l("Back muscle", .025, 6e5, .08)]
	return [s, _l("Muscle", .018, 6e5, .1), _l("Forearm bones", .018, 8e6, 0, 90), _l("Back muscle", .015, 6e5, .05)]


static var hide := 5.5e6 ## the skin of a troll: four times as tough as that of a man, and ten times as thick


static func layers(part: String, z: float, r: float) -> Array:
	var c := absf(z) < .16 + r * .5
	match base(part):
		"head":
			return [_l("Hide", .02, hide), _l("Skull", .04, 1.1e7, 0, 2600), _l("Brain", .24, 2e5, 2), _l("Back of the skull", .05, 1.1e7, 0, 9e9)]
		"chest":
			var a := [_l("Hide", .04, hide), _l("Muscle", .06, 6e5, .4), _l("Ribs", .02, 8e6, 0, 1900), _l("Lung", .22, 2e5, 2.2)]
			a += [_l("Heart", .13, 4e5, 7), _l("Spine", .1, 9e6, 0, 9e9)] if c else [_l("Lung", .12, 2e5, 1.2)]
			return a + [_l("Back", .15, 6e5, .4)]
		"belly":
			var a := [_l("Hide", .04, hide), _l("Fat", .12, 3e5, .15), _l("Muscle", .05, 6e5, .5), _l("Guts", .32, 2.5e5, 1.6)]
			if c:
				a.append(_l("Spine", .1, 9e6, 0, 9e9))
			return a + [_l("Back", .2, 6e5, .4)]
		"thigh":
			return [_l("Hide", .03, hide), _l("Muscle", .09, 6e5, .6), _l("Thigh bone", .08, 9e6, 0, 3000), _l("Back muscle", .12, 6e5, .5)]
		"shin":
			return [_l("Hide", .03, hide), _l("Shin bone", .06, 9e6, 0, 2500), _l("Calf", .1, 6e5, .4)]
		"upperarm":
			return [_l("Hide", .02, hide), _l("Muscle", .05, 6e5, .5), _l("Arm bone", .05, 8e6, 0, 1500), _l("Back muscle", .05, 6e5, .4)]
	return [_l("Hide", .02, hide), _l("Muscle", .04, 6e5, .4), _l("Forearm bones", .05, 8e6, 0, 1300), _l("Back muscle", .04, 6e5, .3)]


# ---------------------------------------------------------------- what a blow does

## w: R radius m, sharp 0..1, hard, and what it meets: M mass, tough, at, arm. m in kg, v in m/s
static func strike(part: String, w: Dictionary, m: float, v: float, z := 0.0, behind := false) -> Dictionary:
	var r0: float = w.R
	var s: float = w.sharp
	var hard: float = w.hard
	var mass: float = w.get("M", 1100.0)
	var k: float = w.get("tough", 1.0)
	var edge: float = w.get("edge", 0.0)
	var lay := thin_layers(part, z, w.get("at"), edge > 0.0) if k < 1.0 else layers(part, z, r0)
	if w.has("more") and lay[-1].n != "Back of the neck": # what is between the skin of a fat or a muscular man and his bones
		for q in lay:
			if not q.bone and q.n != "Skin":
				q.t *= w.lean
		if w.more > 0.0:
			if w.fat:
				lay.insert(1, _l("Fat", w.more, 3e5, .02))
			for q in lay:
				if q.n == "Muscle" and not w.fat:
					q.t += w.more
			lay[-1].t += w.more
	for q in lay:
		if q.bone:
			q.brk *= bone
			if q.n != "Ribs": # a blade finds its way between them
				q.res *= bone * (4.0 if edge > 0.0 and w.get("thin", false) else 1.0) # a knife only scratches them
	if behind:
		var skin = lay.pop_front()
		lay.reverse()
		lay.push_front(skin)
	var g = w.get("arm") # armour is one more layer on the outside. What it stops still arrives as a blunt blow
	if g:
		var q := _l(g.n, g.t, g.edge if edge > 0.0 else g.point)
		q.arm = true
		lay.push_front(q)
	var blunt: float = w.get("blunt", 0.0)
	var e0 := .5 * m * v * v * mass / (m + mass)
	if g and blunt > 0.0:
		e0 *= g.thru
	var e := e0
	var x := 0.0
	var r := r0 * pow(1.0 - s, 1.6) + .01 * s
	var slope := tan(deg_to_rad(50.0 - 38.0 * s))
	var out := []
	for q in lay:
		out.append({n = q.n, f = 0.0, state = "untouched", q = q})
	var res := {part = part, E0 = e0, left = 0.0, depth = 0.0, hole = 0.0, out = out, bleed = 0.0, pierced = false, through = false, severed = false, stuck = false, blunt = blunt > 0.0}
	if blunt > 0.0:
		var i := -1
		for a in out.size():
			if out[a].q.bone and out[a].q.brk < 1e6:
				i = a
				break
		if i >= 0 and e0 > out[i].q.brk * blunt:
			out[i].state = "broken"
			out[i].f = 1.0
			if i + 1 < out.size() and e0 > out[i].q.brk * blunt * 4.0:
				out[i + 1].state = "crushed"
				out[i + 1].f = .6
				res.bleed = .5 * sqrt(k) * BLEED
		elif g and i >= 0 and e0 > out[i].q.brk * blunt * .62:
			out[i].state = "cracked"
		if g:
			out[0].state = g.mark
		return res
	var most: float = w.get("max", INF)
	for o in out:
		var q: Dictionary = o.q
		var y := 0.0
		if q.bone:
			r += .02 * s * (1.0 - hard) + .004
		while y < q.t and e > 0.0 and x < most:
			if x < w.get("pre", 0.0) and not q.arm:
				y += .004
				x += .004
				continue
			var a := minf(r0, r + x * slope)
			var area: float = edge * (w.get("t0", .0025) + w.get("wedge", .2) * x) if edge > 0.0 else PI * a * a
			var cost: float = q.res * area * .004 * (2.4 if q.bone and edge > 0.0 else 1.0)
			if column and q.n == "Spine" and edge == 0.0:
				cost = minf(cost, SNAP[int(k >= 1.0)] * bone * .004 / q.t)
			e -= cost
			if e > 0.0:
				y += .004
				x += .004
		o.f = minf(1.0, y / q.t)
		if o.f > 0.0:
			o.state = ("broken" if q.bone else "pierced") if o.f >= 1.0 else ("cracked" if q.bone else "torn")
		if e <= 0.0 or x >= most:
			break
	var pierced: bool = out[0].f >= 1.0 and (not g or out[1].f >= 1.0)
	if g and not pierced:
		e0 *= g.thru
		if out[0].f < 1.0:
			out[0].state = g.mark
	for o in out:
		if o.q.bone and o.f < 1.0 and e0 > o.q.brk * (keen if edge > 0.0 and pierced else 1.0):
			o.state = "broken"
	var hole: float = w.get("cut", minf(r0, r + x * slope))
	var through := out.all(func(o): return o.f >= 1.0)
	var limb := not (part.contains("chest") or part.contains("belly"))
	if part == "head" and not pierced and e0 > 6000.0 * k:
		for o in out:
			if o.n == "Brain":
				o.state = "crushed"
	var bleed := 0.0
	var burst := 0.0
	if not pierced and not limb and e0 > 8000.0 * k:
		for o in out:
			if o.n == "Lung" or o.n == "Guts":
				o.state = "crushed"
				break
		burst = 1.4 * (.1 if k < 1.0 else 1.0)
	if pierced:
		for o in out:
			bleed += o.q.bleed * o.f * minf(2.2, hole / .09)
	res.E0 = e0
	res.left = maxf(0.0, e)
	res.depth = x
	res.hole = hole
	res.bleed = (bleed + burst) * BLEED
	res.pierced = pierced
	res.through = through
	res.severed = limb and through and not w.get("thin", false)
	res.stuck = pierced and not limb and x > .28
	return res


static func draws(a: Array) -> Variant:
	var t := 0.0
	for x in a:
		t += x[1]
	var r := randf() * t
	for x in a:
		r -= x[1]
		if r <= 0.0:
			return x[0]
	return a[0][0]


const NAMES := {head = "head", chest = "chest", belly = "belly", thigh = "thigh", shin = "shin", upperarm = "upper arm", forearm = "forearm"}


static func label(part: String) -> String:
	return ("left " if part.ends_with("_L") else "right " if part.ends_with("_R") else "") + NAMES[base(part)]
