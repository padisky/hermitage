extends SceneTree
## Blows by weight: the troll's club and fists, what a guard is worth, flying into things, kicks and shoves.
## Run: godot --headless --path godot --script res://tests/weight.gd -- [guard miss fly kick]
var g
var bad := 0


func ok(t: String, x: bool) -> void:
	bad += int(not x)
	print("  %s %s" % ["ok    " if x else "WRONG ", t])


func ticks(n: int) -> void:
	for i in n:
		g.tick(1.0 / 60.0)


func _initialize() -> void:
	create_timer(55.0).timeout.connect(func(): quit(3))
	seed(4)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	g.mach.from_text('{"parts":[],"links":[]}')
	var all := OS.get_cmdline_user_args()
	for n in (all if all.size() else PackedStringArray(["guard", "miss", "fly", "kick"])):
		call("_" + n)
	print("ALL GOOD" if bad == 0 else "%d PROBLEMS" % bad)
	quit()


## the troll with its club, standing before you
func _before(far: float):
	g.stop()
	g.play()
	g.yaw = 0.0
	g.call_troll()
	var t = g.foes[-1]
	if not t.club:
		g.Troll.give_club(t)
	for i in 30:
		t.root.p = g.me.root.p + Vector3(0, 0, -far)
		t.yaw = -PI / 2
		t.brain.rest = 99.0
		ticks(1)
	t.brain.prey = g.me
	return t


## gives back how far you fly
func _swing(t, way: float) -> float:
	var p: Vector3 = g.me.pos()
	g.Troll.start(t, "sweep")
	t.act.way = way
	var far := 0.0
	for i in 190:
		t.brain.rest = 99.0
		ticks(1)
		far = maxf(far, ((g.me.pos() - p) * Vector3(1, 0, 1)).length())
	return far


func _guard() -> void:
	for how in ["bare arms", "sword", "shield"]:
		for way in [1.0, -1.0]:
			g.guard_on = true
			g.dress_me("leather")
			var t = _before(2.7)
			var me = g.me
			if how != "shield":
				me.give_shield("")
			if how == "bare arms":
				me.give_arm("")
			ticks(10)
			var far := _swing(t, way)
			var arms := int(me.P.forearm_L.broke) + int(me.P.forearm_R.broke)
			ok("%s against the club: thrown %.1f m, %d forearms broken%s" % [how, far, arms, ", dead" if me.dead else ""], far > 2.5 and (how != "bare arms" or arms > 0) and (how != "shield" or not me.dead))
	g.guard_on = false


func _miss() -> void:
	var t = _before(2.7)
	g.duck_ = true
	ticks(30)
	var far := _swing(t, -1.0)
	g.duck_ = false
	ok("ducked under it: moved %.1f m, pain %.0f" % [far, g.me.pain], far < .5 and g.me.pain < 1.0)
	t = _before(7.0)
	g.Troll.start(t, "sweep")
	var top := 0.0
	for i in 120:
		t.brain.rest = 99.0
		ticks(1)
		var w = t.paws.get(1)
		if w:
			top = maxf(top, w.at(w.tip()).length())
	ok("the end of the club gets up to %.0f m/s" % top, top > 9.0 and top < 26.0)


func _fly() -> void:
	for v in [4.0, 9.0]:
		for what in ["tree", "man"]:
			g.stop()
			g.play()
			var f = g.call_man("vagrant", true)
			var d := Vector3(0, 0, 1)
			var o = null
			if what == "tree":
				var tr: Vector3 = g.land.trunks[0]
				for t in g.land.trunks:
					if Vector2(t.x, t.y).length() < Vector2(tr.x, tr.y).length():
						tr = t
				d = Vector3(tr.x, 0, tr.y).normalized()
				f.root.p = Vector3(tr.x, 0, tr.y) - d * 2.0
			else:
				o = g.call_man("vagrant", true)
				f.root.p = Vector3.ZERO
			for i in 10:
				if o:
					f.root.p = Vector3.ZERO
					o.root.p = d * 1.6
				ticks(1)
			f.carry(d * 84.0 * v, f.P.chest.tf.origin)
			var down := false
			for i in 60:
				ticks(1)
				down = down or o and o.rag
			ok("into a %s at %d m/s: pain %.0f%s" % [what, v, f.pain, ", knocks him over" if down else ""], (f.pain > 20.0 or f.dead or f.out > 0.0 or v < 5.0) and (o == null or down))


func _kick() -> void:
	for s in [1.0, 2.0]:
		g.stop()
		g.play()
		g.yaw = 0.0
		g.me.str = s
		var f = g.call_man("raider", true)
		for i in 20:
			f.root.p = g.me.root.p + Vector3(0, 0, -1.1)
			ticks(1)
		g.kick()
		var down := false
		var p: Vector3 = f.pos()
		for i in 50:
			ticks(1)
			down = down or f.rag
		ok("a kick, %d times as strong: %.1f m%s" % [s, f.pos().distance_to(p), ", he falls" if down else ""], down == (s > 1.0) and f.pos().distance_to(p) > .15)
	var t = _before(1.9)
	g.me.str = 1.0
	g.kick()
	ticks(40)
	ok("the troll does not even notice", not t.rag)
