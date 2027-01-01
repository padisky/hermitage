extends SceneTree
## The skeleton: no blood, no pain, bones come off, it crawls to you, bites without arms, and only dies by the head.
## godot --headless --path . --script res://tests/bones.gd -- [wounds] [crawl] [bite] [fight]

const F := preload("res://scripts/fighter.gd")
var g
var bad := 0


func _init() -> void:
	_run.call_deferred()


func ok(what: String, good: bool, more := "") -> void:
	print("%s %s %s" % ["ok  " if good else "BAD ", what, more])
	bad += int(not good)


func wait(sec: float) -> void:
	for i in int(sec * 60.0):
		g.tick(1.0 / 60.0)


func hit(f: F, n: String, k: String, j: float, at := Vector3.ZERO) -> Dictionary:
	var p = f.P[n]
	var w: Dictionary = F.R.WEAPONS[k].w.duplicate()
	w.M = f.C.M
	w.tough = f.tough
	if w.sharp == 0.0:
		w.blunt = .6 if k == "mace" else 1.0
	var pt: Vector3 = p.b.to_w(at)
	var v := sqrt(2.0 * j / 2.5)
	var h := f.strike_at(p, pt, w, 2.5, v, at.z)
	f.land(p, null, F.R.arm_item(k), pt, Vector3(1, 0, 0), 2.5, v, h, {sharp = w.sharp > 0.0, by_hand = true, melee = true, j = Vector3(20, 0, 0)})
	return h


func call_one(dist := 3.0) -> F:
	for f in g.foes:
		f.remove()
	g.foes.clear()
	var f: F = g.call_bones()
	f.root.p = g.me.pos() + Vector3(dist, 0, 0)
	f.yaw = PI
	g.tick(1.0 / 60.0)
	return f


func _run() -> void:
	var what := OS.get_cmdline_user_args()
	create_timer(55.0).timeout.connect(func(): quit(3))
	seed(4)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	g.mach.from_text('{"parts":[],"links":[]}')
	g.play()
	g.slow_on = false
	wait(.3)
	if what.is_empty() or "wounds" in what:
		print("blows until it gives:")
		for k in ["sword", "axe", "mace", "spear", "knife"]:
			var l := []
			for n in ["head", "chest", "belly", "upperarm_L", "forearm_L", "thigh_L", "shin_L"]:
				var f := call_one()
				var i := 0
				while i < 40:
					i += 1
					if hit(f, n, k, float(F.R.WEAPONS[k].j)).out[0].state == "broken":
						break
				l.append("%s %d" % [n, i])
			print("  %s: %s" % [k, ", ".join(l)])
		var f := call_one()
		for n in ["forearm_L", "upperarm_R", "shin_L", "thigh_R", "chest", "chest", "chest", "belly"]:
			for i in 8:
				if not f.P[n].loose:
					hit(f, n, "axe", 140.0)
		wait(.5)
		ok("all limbs off, still not dead", not f.dead and f.arms() == 0 and f.crawl)
		ok("no blood, no pain", f.blood == f.C.blood and f.bleed == 0.0 and f.pain == 0.0 and f.out == 0.0 and not f.crip)
		var h := hit(f, "head", "sword", 300.0, Vector3(0, -.14, 0))
		ok("a cut through the neck ends it", f.dead and f.P.head.loose and h.neck)
		wait(1.0)
		f = call_one()
		hit(f, "head", "mace", 700.0)
		ok("a smashed skull ends it", f.dead and f.P.head.gone)
		wait(2.0)
	if what.is_empty() or "crawl" in what:
		var f := call_one(5.0)
		g.me.will = 50.0
		F.Bones.lose(f, "thigh_R", Vector3.UP)
		wait(2.5)
		var d0: float = f.pos().distance_to(g.me.pos())
		wait(3.0)
		ok("crawls towards you", f.crawl and f.pos().distance_to(g.me.pos()) < d0 - 1.0, "%.1f -> %.1f m" % [d0, f.pos().distance_to(g.me.pos())])
		_bites(f, "crawling")
	if what.is_empty() or "bite" in what:
		var f := call_one(3.0)
		g.me.will = 50.0
		for s in ["L", "R"]:
			F.Bones.lose(f, "upperarm_" + s, Vector3.UP)
		_bites(f, "without arms")
	if what.is_empty() or "fight" in what:
		var f := call_one(3.0)
		f.disarm()
		f.take(g.make_loose(g.item("sword"), f.pos() + Vector3(0, 1, 0)))
		var b0: float = g.me.blood
		for i in 1500:
			g.tick(1.0 / 60.0)
			if g.me.blood < b0 or g.me.dead:
				break
		ok("it strikes you with its sword", g.me.blood < b0, "%.1f s" % (g.sim.time))
	print("ALL GOOD" if bad == 0 else "%d BAD" % bad)
	quit(bad)


func _bites(f: F, how: String) -> void:
	var b0: float = g.me.blood
	var pain: float = g.me.pain
	var n := 0
	var was := 0.0
	for i in 720:
		g.tick(1.0 / 60.0)
		n += int(f.snap > was)
		was = f.snap
	ok("bites you %s" % how, g.me.pain > pain or g.me.blood < b0, "%d bites, %.2f litres, pain %d" % [n, b0 - g.me.blood, int(g.me.pain)])
	g.me.pain = 0.0
	g.me.sore = 0.0
