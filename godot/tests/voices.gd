extends SceneTree
## Which cry comes when: lifting, letting go, wounds, lost limbs, fire, begging, fainting, a lost head, death.
## Run: godot --headless --path godot --script res://tests/voices.gd

const R := preload("res://scripts/rules.gd")
const Sfx := preload("res://scripts/sfx.gd")
var g
var bad := 0
var heard := []


class Spy extends "res://scripts/sfx.gd":
	var l: Array
	var loud := {} ## how loud each sound was, in its loudest 50 ms
	var _full := {}
	func play(k: String, v := .7, at := Vector3.ZERO, pitch := 1.0, always := false) -> void:
		if has(k):
			l.append(k)
			loud[k] = maxf(loud.get(k, 0.0), clampf(v * volume, 0.0, 1.6) * full(k))
		super.play(k, v, at, pitch, always)

	func full(k: String) -> float:
		if not _full.has(k):
			var w := FileAccess.get_file_as_bytes("res://sounds/%s_1.wav" % k)
			var n := int(w.decode_u32(24) * .05)
			var top := 0.0
			for i in range(44, w.size() - n * 2, n * 2):
				var e := 0.0
				for j in range(i, i + n * 2, 2):
					e += pow(w.decode_s16(j) / 32768.0, 2)
				top = maxf(top, sqrt(e / n))
			_full[k] = top
		return _full[k]


func _initialize() -> void:
	create_timer(55.0).timeout.connect(func(): quit(3))
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	var spy := Spy.new()
	spy.l = heard
	g.add_child(spy)
	g.sfx = spy
	g.set_physics_process(false)
	g.mach.from_text('{"parts":[],"links":[]}')
	g.play()
	for q in [["man_grunt", 7], ["man_heave", 6], ["man_letgo", 3], ["man_hurt", 4], ["man_hurtbad", 7], ["man_scream", 4], ["man_limb", 4], ["man_fire", 4], ["man_dying", 4], ["man_gurgle", 10], ["man_whimper", 11], ["hack", 11], ["tear", 4], ["splash", 3]]:
		if spy._bank.get(q[0], []).size() != q[1]:
			check(false, "%d of %d %s are there" % [spy._bank.get(q[0], []).size(), q[1], q[0]])
	# lifting
	for kg in [2.0, 45.0, 120.0]:
		heard.clear()
		g.make_loose({k = "stone", size = 200.0 * pow(kg / (4.19 * 2600.0), 1.0 / 3.0)}, g.me.pos() + g.me.fwd() * .7 + Vector3(0, .25, 0))
		ticks(10)
		heard.clear()
		g.use()
		ticks(100)
		var up := heard.duplicate()
		heard.clear()
		g.use()
		if kg < 10.0:
			check(g.hold.is_empty() and not "man_heave" in up and not "man_letgo" in heard, "%d kg: no sound" % kg)
		else:
			check("man_heave" in up and "man_letgo" in heard, "%d kg: lifting %s, letting go %s" % [kg, up, heard])
		for b in g.sim.bodies.duplicate():
			if b.pt.get("k", "") == "stone":
				g.drop_thing(b)
	# a hit: the recorded chop or the tearing is the loudest, and the blood stays well below it
	for edged in [true, false]:
		for q in [["forearm_L", 12.0], ["thigh_R", 60.0], ["chest", 150.0], ["belly", 250.0], ["forearm_L", 900.0]]:
			var o = man()
			spy.loud.clear()
			blow(o, q[0], q[1], edged)
			var main: float = spy.loud.get("hack" if edged else "tear", 0.0)
			var t := ""
			var ok := main > 0.0 and not spy.loud.has("cut") and not spy.loud.has("cutdeep")
			for k in spy.loud:
				t += "%s %.2f  " % [k, spy.loud[k]]
				if not k.begins_with("man_"):
					ok = ok and spy.loud[k] <= main * (.55 if k == "gush" else 1.05)
			check(ok, "%s, %s, %d J: %s" % ["cut" if edged else "stab", q[0], q[1], t])
	# crushed and burst: the splash is the loudest
	for q in [["thigh_R", 9000.0], ["head", 9000.0], ["chest", 60000.0]]:
		var o = man()
		spy.loud.clear()
		blow(o, q[0], q[1], false, true)
		var t := ""
		for k in spy.loud:
			t += "%s %.2f  " % [k, spy.loud[k]]
		check(o.P[q[0]].smashed > 0 and spy.loud.get("splash", 0.0) >= spy.loud.values().max(), "burst, %s: %s" % [q[0], t])
	# wounds
	var f = man()
	blow(f, "forearm_L", 12.0)
	check("man_hurt" in heard or "man_hurtbad" in heard, "a cut: %s" % [heard])
	f = man()
	blow(f, "forearm_L", 900.0)
	check("man_limb" in heard and "hack" in heard, "an arm off: %s" % [heard])
	var t: float = f.cry_t - g.sim.time
	f.cry(0)
	f.cry(2)
	check(heard.count("man_limb") == 1 and not "man_hurt" in heard, "nothing small breaks into that scream, which lasts %.1f s" % t)
	await create_timer(.2).timeout
	check("tear" in heard, "and the flesh tears a moment later")
	f.pass_out("", 5.0)
	check(not g.sfx._throat.has(f), "he faints and is silent")
	f = man()
	f.cry(3)
	blow(f, "head", 2500.0)
	check(not g.sfx._throat.has(f) and not "man_dying" in heard, "a split skull ends the scream: %s" % [heard])
	f = man()
	f.cry(3)
	f.sever("head", Vector3.UP)
	check(not g.sfx._throat.has(f), "so does a lost head")
	f = man()
	g.Burns.catch(g.fire, f, "chest") if "Burns" in g else load("res://scripts/burns.gd").catch(g.fire, f, "chest")
	check("man_fire" in heard, "on fire: %s" % [heard])
	f = man()
	f.cry(0, "whimper")
	f.cry(3)
	check(heard == ["man_whimper", "man_scream"], "a scream ends a whimper: %s" % [heard])
	f = man()
	f.pain = f.grit() * .8
	f.sore = f.pain
	for i in 600:
		f.vitals(1.0 / 60.0)
		g.sim.time += 1.0 / 60.0
	check(heard.count("man_whimper") in [1, 2, 3, 4], "badly hurt, ten seconds: %s" % [heard])
	f = man()
	f.dying = 6.0
	for i in 420:
		f.vitals(1.0 / 60.0)
		g.sim.time += 1.0 / 60.0
	check("man_gurgle" in heard and heard[-1] == "man_dying", "a cut throat, then death: %s" % [heard])
	g.stop()
	check(g.sfx._throat.is_empty(), "back to building, all silent")
	print("ALL GOOD" if bad == 0 else "%d PROBLEMS" % bad)
	quit(mini(1, bad))


func check(ok: bool, t: String) -> void:
	print("  ", "ok     " if ok else "WRONG  ", t)
	bad += int(not ok)


func ticks(n: int) -> void:
	for i in n:
		g.tick(1.0 / 60.0)


func man():
	for f in g.foes.duplicate():
		f.remove()
		g.foes.erase(f)
	var f = g.call_man("vagrant", true)
	for s in f.worn.keys():
		f.strip(s)
	heard.clear()
	return f


func blow(f, part: String, joules: float, edged := true, blunt := false) -> void:
	var p = f.P[part]
	var w: Dictionary = R.WEAPONS.axe.w.duplicate()
	if blunt:
		w = R.WEAPONS.mace.w.duplicate()
		w.merge({k = "stone", mat = "Stone"})
	w.M = f.C.M
	w.tough = f.tough
	var n: Vector3 = -p.tf.basis.x
	var pt: Vector3 = p.tf.origin - n * p.h.x
	var h = f.strike_at(p, pt, w, 2.5, sqrt(2.0 * joules / 2.5), 0.0)
	h.edged = edged
	f.land(p, null, w, pt, n, 2.5, sqrt(2.0 * joules / 2.5), h, {sharp = not blunt, melee = not blunt})
