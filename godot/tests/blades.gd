extends SceneTree
## What the weapons in the hands really do: how fast they land, what stops them, and whether a shield in the way is enough.
##   godot --headless --path . --script res://tests/blades.gd

const F := preload("res://scripts/fighter.gd")
const R := preload("res://scripts/rules.gd")
const DT := 1.0 / 60.0
var g


func _initialize() -> void:
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	g.slow_on = false
	seed(4)
	var a := Array(OS.get_cmdline_user_args())
	if a.is_empty() or a.has("speeds"):
		speeds()
	if a.is_empty() or a.has("shields"):
		shields()
	if a.is_empty() or a.has("others"):
		others()
	if a.is_empty() or a.has("reach"):
		reach()
	quit()


func fresh() -> void:
	g.stop()
	g.ed.load_named("Empty ground")
	g.play()
	g.first = false
	g.me.will = 1.0
	g.guard_on = false
	g.dress_me("none")


func look(p: Vector3) -> void:
	var d: Vector3 = p - (g.me.pos() + Vector3(0, 1.6, 0))
	g.yaw = atan2(-d.x, -d.z)
	g.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	g.cam.global_position = g.me.pos() + Vector3(0, 1.6, 0) - g.look_dir() * .01


func speeds() -> void:
	for k in ["fist", "knife", "sword", "axe", "mace", "spear"]:
		for stab in ([false, true] if k == "sword" else [false]):
			var l := []
			for i in 10:
				fresh()
				g.me.give_shield("")
				g.me.give_arm("" if k == "fist" else k)
				g.me.str = 1.0
				var f = g.call_man("vagrant", true)
				for s in f.worn.keys():
					f.strip(s)
				f.give_arm("")
				g.me.root.p = Vector3.ZERO
				var far: float = {fist = .85, knife = 1.0, spear = 2.0, sword = 1.5}.get(k, 1.35)
				f.root.p = Vector3(far, 0, 0)
				f.yaw = PI
				for t in 20:
					look(f.P.chest.tf.origin)
					g.tick(DT)
				g.felt = {}
				g.drag = [Vector2(60, 10), Vector2(-60, 10), Vector2(50, 40), Vector2(-50, 40), Vector2(0, 60)][i % 5]
				g.attack(stab)
				for t in 60:
					look(f.P.chest.tf.origin)
					g.tick(DT)
				if g.felt.has("v"):
					l.append(g.felt)
			var e := 0.0
			var v := 0.0
			for x in l:
				e += x.e / l.size()
				v += x.v / l.size()
			print("%s%s: %d of 10 landed, %.0f J (table %.0f), %.1f m/s   %s" % [k, " thrust" if stab else "", l.size(), e, R.WEAPONS[k].j if not stab else R.STAB.j, v, l.map(func(x): return "%d@%.2f" % [x.e, x.along])])


## a foe strikes from each side. Your shield is in the right place, in the wrong place, or there is only a sword
func shields() -> void:
	for sh in ["round", "heater", "buckler", ""]:
		for k in ["sword", "axe", "mace", "spear"]:
			var kept := [0, 0]
			var notes := [[], []]
			var n := 0
			for d in [Vector2(1, .2), Vector2(-1, .2), Vector2(0, 1), Vector2(.7, .7), Vector2(-.7, .7), Vector2(0, 0)]:
				if k == "spear" and d != Vector2.ZERO or d == Vector2.ZERO and k in ["axe", "mace"]:
					continue
				n += 1
				for right in 2:
					fresh()
					var me = g.me
					me.give_shield(sh)
					me.give_arm("sword" if sh == "" else "")
					var f = g.call_man("raider")
					f.give_shield("")
					f.give_arm(k)
					f.brain.foe = false
					me.root.p = Vector3.ZERO
					f.root.p = Vector3(2.3 if k == "spear" else 1.6, 0, 0)
					f.yaw = PI
					g.guard_on = true
					var log_ := []
					var dir: Vector3 = F.dir_of(d.x, d.y, d == Vector2.ZERO) if d != Vector2.ZERO else Vector3(0, 0, 1)
					for i in 90:
						look(f.pos() + Vector3(0, 1.3, 0))
						f.aim = me.P.chest.tf.origin if d.y < .9 else me.P.head.tf.origin
						var c: Vector2 = me.cover(f.aim, f.right() * dir.x + Vector3(0, dir.y, 0))
						g.guard_p = c if right == 1 else Vector2(0, -1) if c.y > -.3 else Vector2(0, 1)
						if i == 20:
							f.start_blow(k, dir, f.gun(dir.z > 0.0))
							me.st = 100.0
						g.tick(DT)
						if not g.felt.is_empty():
							log_.append("%d%s%d%s" % [i - 20, g.felt.get("block", g.felt.get("part", "-")), g.felt.e, "" if g.felt.who == me else "!"])
							g.felt = {}
					notes[right].append("%s:%s" % [d, ",".join(log_)])
					var hurt: bool = me.P.values().any(func(p): return p.dmg > 0.0)
					kept[right] += int(not hurt)
			print("%s against %s: in the right place stopped %d of %d, held low %d of %d" % [sh if sh else "sword", k, kept[1], n, kept[0], n], "   ", notes[1], "   LOW ", notes[0])


## a foe who stands in the way of another foe's blow takes it
func others() -> void:
	var n := 0
	for i in 6:
		fresh()
		g.me.root.p = Vector3(9, 0, 0)
		var f = g.call_man("raider")
		var o = g.call_man("vagrant", true)
		for s in o.worn.keys():
			o.strip(s)
		f.give_arm(["sword", "axe", "mace"][i % 3])
		f.brain.foe = false
		f.root.p = Vector3.ZERO
		f.yaw = 0.0
		o.root.p = Vector3(1.2, 0, 0)
		for t in 80:
			f.aim = o.P.chest.tf.origin
			if t == 20:
				f.start_blow(f.arm, F.dir_of(.9, .3), f.gun())
			g.tick(DT)
		n += int(o.P.values().any(func(p): return p.dmg > 0.0))
	print("a foe in the way of another foe: hit %d of 6 times" % n)


## how far the arm is stretched while a blow runs, 1 is straight. In brackets: what the pose asks for
func reach() -> void:
	for c in [["right", Vector2(60, 0), "sword"], ["left", Vector2(-60, 0), "sword"], ["over", Vector2(0, 60), "sword"], ["diag", Vector2(45, 45), "axe"], ["diag_l", Vector2(-45, 45), "mace"], ["stab", Vector2.ZERO, "sword"], ["fist", Vector2.ZERO, "fist"]]:
		fresh()
		var me = g.me
		me.give_shield("")
		me.give_arm("" if c[2] == "fist" else c[2])
		me.str = 1.0
		me.root.p = Vector3.ZERO
		for t in 30:
			look(Vector3(3, 1.4, 0))
			g.tick(DT)
		g.drag = c[1]
		g.attack(c[0] == "stab")
		var l := ""
		var most := 0.0
		while me.act.has("W") and me.act.t < me.act.W.hit + .1:
			g.tick(DT)
			if me.act.is_empty() or me.act.t < me.act.W.wind - .01:
				continue
			var sh: Vector3 = me.shoulder(1)
			var r: float = me.main_t.hand().distance_to(sh) / .62
			most = maxf(most, r)
			var x: Vector3 = me.main_t.q * Vector3.RIGHT
			l += "%s%.2f(%.2f) %d  " % ["| " if absf(me.act.t - me.act.W.hit) < DT * .5 else "", r, me.grip_m.origin.distance_to(sh) / .62, rad_to_deg(x.angle_to(Vector3(1, 0, 0)))]
		print("%s: at most %.2f   %s" % [c[0], most, l])
