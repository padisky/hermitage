extends SceneTree
## The repair hammer: what is bent, torn off, broken or cut is made whole again.
## godot --headless --path . --script res://tests/mend.gd -- [bent] [frame] [swing] [cart] [gears] [wall] [hand] [camp]
## -- pics <folder>  takes photographs, needs a window

const S := preload("res://scripts/solver.gd")
const M := preload("res://scripts/machine.gd")
const Mend := preload("res://scripts/mend.gd")
const DT := 1.0 / 60.0
var g
var bad := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var what := OS.get_cmdline_user_args()
	seed(3)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	for i in 6:
		await process_frame
	g.set_physics_process(false)
	create_timer(50.0).timeout.connect(func(): print("BAD  out of time"); quit(3))
	if what.size() and what[0] == "pics":
		await _pics(what[1])
		return quit()
	for w in what if what.size() else ["bent", "frame", "swing", "cart", "gears", "wall", "hand", "camp"]:
		seed(3)
		print("\n== ", w)
		call("_" + w)
	print("ALL GOOD" if bad == 0 else "%d BAD" % bad)
	quit(bad)


func ok(what: String, good: bool, more := "") -> void:
	print("%s %s %s" % ["ok  " if good else "BAD ", what, more])
	bad += int(not good)


func ticks(n: int) -> void:
	for i in n:
		g.tick(DT)


func start(machine: String, at := Vector3(6, 0, 6)) -> void:
	if g.mode == "play":
		g.stop()
	if machine.begins_with("{"):
		g.mach.from_text(machine)
	else:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://machines/ready_made.json"))
		g.mach.from_text(JSON.stringify(d[machine]))
	g.play()
	g.slow_on = false
	g.me.place(at, 0.0)


func live(id: int) -> M.Live:
	return g.mach.live.get(id)


func first(k: String, more := "") -> M.Live:
	for l in g.mach.live.values():
		if l.p.k == k and (more == "" or l.p.get(more, false)):
			return l
	return null


func smash(l: M.Live) -> void:
	g.mach.shatter(l, l.body.p, Vector3.RIGHT, 400.0)


## hammers here until nothing is broken. Returns how many blows it took
func mend(at: Vector3, most := 60) -> int:
	for i in most:
		if Mend.blow(g, null, at, 30.0) == "":
			return i
		ticks(20)
	return most


func state() -> String:
	return ", ".join(Mend.wrong(g).map(func(x): return "%s %d" % [x.what, x.id]))


func count() -> Array:
	var j: int = g.sim.joints.filter(func(x): return not x.dead and not x.a.part and not x.b.part).size()
	return [g.mach.live.size(), j, g.sim.ropes.filter(func(r): return not r.dead).size(), g.sim.meshes.size()]


func calm(what: String) -> void:
	var fast := 0.0
	for b in g.sim.bodies:
		if not b.part and b.im > 0.0 and g.mach.live.has(int(b.pt.get("id", 0))) and not b.pt.get("what", ""):
			fast = maxf(fast, b.v.length())
	ok(what + " stands still afterwards", fast < .5, "%.2f m/s" % fast)


const TWO := '{"id":1,"k":"beam","mat":"Oak","t":24,"a":[-2,0,0],"b":[-2,2,0],"dug":true},{"id":2,"k":"beam","mat":"Oak","t":24,"a":[2,0,0],"b":[2,2,0],"dug":true}'


func _bent() -> void:
	start('{"parts":[%s,{"id":3,"k":"beam","mat":"Iron","t":8,"a":[-2,2.04,0],"b":[2,2.04,0]}],"links":[{"k":"nail","p":1,"q":3,"at":[-2,2.0,0]},{"k":"nail","p":2,"q":3,"at":[2,2.0,0]}]}' % TWO)
	ticks(10)
	var was := count()
	var l := live(3)
	for i in 3:
		M.Iron.shove(g.mach, l, M.near(l, Vector3(0, 2, 0)), Vector3(0, 2, 0), Vector3.DOWN, 5000.0)
		ticks(40)
	var deep: float = M.Flex.crook(l)
	var n := mend(Vector3(0, 2, 0))
	ticks(60)
	l = live(3)
	ok("a bent iron beam is straight again", deep > .1 and M.Flex.crook(l) < .02 and n > 1 and count() == was, "%.2f m -> %.3f m in %d blows, %s %s" % [deep, M.Flex.crook(l), n, count(), state()])


func _frame() -> void:
	start("Frame only")
	ticks(30)
	var was := count()
	for l in g.mach.live.values().slice(1, 5):
		smash(l)
	ticks(120)
	var broke := state()
	var n := mend(Vector3(0, 1, 0))
	ticks(120)
	ok("a broken frame stands again", state() == "" and count().slice(0, 2) == was.slice(0, 2), "%s in %d blows. %s -> %s" % [broke, n, was, count()])
	calm("the frame")


func _swing() -> void:
	start("Swinging log")
	ticks(60)
	var was := count()
	var log_ := first("log")
	var y0 := log_.body.p.y
	var id := int(log_.p.id)
	for r in g.sim.ropes.duplicate():
		r.dead = true
		g.cut_rope(r)
	ticks(90)
	var low := live(id).body.p.y
	var n := mend(Vector3(0, 1, 0))
	ticks(60)
	ok("cut ropes hold the log up again", state() == "" and low < y0 - 2.0 and absf(live(id).body.p.y - y0) < .5, "%.2f -> %.2f -> %.2f m in %d blows, %s %s %s" % [y0, low, live(id).body.p.y, n, was, count(), state()])


func _cart() -> void:
	start("Crank wagon")
	ticks(30)
	g.me.place(Vector3(.4, .68, 0), 0.0)
	g.crank_start()
	ticks(120)
	g.crank_stop()
	ticks(120)
	var was := count()
	var b := first("platform").body
	var far := b.p.x
	smash(first("gear", "crank"))
	smash(first("beam"))
	ticks(120)
	var broke := state()
	var n := mend(b.p)
	ticks(60)
	ok("a cart is mended where it stands", state() == "" and count() == was and far > 2.0, "%.1f m from its start, %s in %d blows, %s %s %s" % [far, broke, n, was, count(), state()])
	calm("the cart")
	b = first("platform").body
	far = b.p.x
	g.me.place(b.p + Vector3(.4, .2, 0), 0.0)
	g.crank_start()
	ticks(180)
	g.crank_stop()
	ok("and drives again", b.p.x > far + 1.5, "%.1f m" % (b.p.x - far))


func _gears() -> void:
	start("Whirling beams")
	ticks(30)
	var was := count()
	smash(first("axle"))
	ticks(120)
	var broke := state()
	var n := mend(Vector3(0, 1, 0))
	ticks(60)
	ok("a torn axle is back with all its arms", state() == "" and count() == was, "%s in %d blows, %s %s %s" % [broke, n, was, count(), state()])
	var c := first("gear", "crank").body
	g.me.place(Vector3(c.p.x, 0, c.p.z + 1.0), 0.0)
	g.crank_start()
	ticks(240)
	g.crank_stop()
	ok("and it turns", absf(S.theta(first("axle").body)) > .5, "%.1f rad" % S.theta(first("axle").body))


func _wall() -> void:
	start('{"parts":[{"id":1,"k":"wall","mat":"Oak","a":[-1.8,0,0],"b":[1.8,0,0],"h":2.2,"th":0.06,"dug":true},{"id":2,"k":"wall","mat":"Iron","a":[-1.8,0,3],"b":[1.8,0,3],"h":2.2,"th":0.06,"dug":true}],"links":[]}')
	ticks(5)
	for z in [0.0, 3.0]:
		for i in 8:
			for l in g.mach.live.values():
				if l.p.k == "wall" and absf(l.body.p.z - z) < .5:
					g._hurt_part(l, 2500.0, Vector3(.5, 1.2, z + .03), Vector3(0, 0, -1), {k = "log", mat = "Oak"})
					break
	ticks(60)
	var broke := state()
	var n := mend(Vector3(0, 1, 1.5))
	ticks(30)
	ok("walls are whole again", broke != "" and state() == "" and live(1) != null and live(2) != null, "%s in %d blows %s" % [broke, n, state()])


## with the hammer in your own hand
func _hand() -> void:
	start("Frame only", Vector3(0, 0, 0))
	ticks(10)
	g.mender()
	ok("K takes the hammer", g.me.arm_p.get("mend", false))
	var l := first("beam")
	var at := l.body.p
	var dam := l.dam
	var tips := {}
	for k in 2:
		if k == 1:
			smash(first("beam"))
			ticks(120)
			print("    smashed: ", state())
		for i in 5 + k * 5:
			g.me.root.p = Vector3(at.x, 0, at.z + .8)
			g.me.root.v = Vector3.ZERO
			g.drag = Vector2(60, 0)
			_look(Vector3(at.x, 1.2, at.z))
			g.attack()
			for t in 60:
				g.tick(DT)
				tips[g.hud._tip.text] = true
			print("    ", g.hud._tip.text, " | ", state())
	ok("a whole beam takes no harm from it, a smashed one comes back", state() == "" and g.mach.live.values().all(func(x): return x.dam <= dam + .001), "%s %s" % [state(), tips.keys()])
	g.mender()
	ok("and puts it away", g.me.arm == "sword")


func _look(at: Vector3) -> void:
	var o: Vector3 = g.me.pos() + Vector3(0, 1.5, 0)
	var d := (at - o).normalized()
	g.yaw = atan2(-d.x, -d.z)
	g.pitch = asin(d.y)
	g.cam.global_position = o - g.look_dir() * .01


## in the valley the whole camp counts as a machine: how long does a blow take there?
func _camp() -> void:
	g.stop()
	g.mach.from_text('{"parts":[],"links":[]}')
	g.go_to("valley")
	g.play()
	ticks(5)
	var t := Time.get_ticks_msec()
	Mend.wrong(g)
	var first_ := Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	var w: Array = Mend.wrong(g)
	print("%d parts, first look %d ms, each after that %d ms, wrong: %d" % [g.mach.live.size(), first_, Time.get_ticks_msec() - t, w.size()])
	var l := first("wall") if first("wall") else first("log")
	var at := l.body.p
	smash(l)
	ticks(30)
	t = Time.get_ticks_msec()
	print(Mend.blow(g, null, at))
	ok("a blow there", Time.get_ticks_msec() - t < 250, "%d ms" % (Time.get_ticks_msec() - t))


# ---------------------------------------------------------------- pictures

var dir := ""


func shot(n: String, eye: Vector3, to: Vector3) -> void:
	g.set_process(true)
	await process_frame
	await process_frame
	for i in 3:
		await process_frame
		g.set_process(false)
		g.cam.global_position = eye
		g.cam.look_at(to)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir + "/" + n + ".png")


func _pics(to: String) -> void:
	dir = to
	start("Crank wagon")
	ticks(30)
	smash(first("gear", "crank"))
	smash(first("beam"))
	ticks(120)
	var at := first("platform").body.p
	await shot("mend0", at + Vector3(2.5, 2.2, 4.5), at)
	g.me.place(at + Vector3(.3, -at.y, 2.2), 0.0)
	g.mender()
	ticks(30)
	mend(at)
	ticks(40)
	at = first("platform").body.p
	await shot("mend1", at + Vector3(2.5, 2.2, 4.5), at)
	await shot("mend2", g.me.pos() + Vector3(.6, 1.5, -1.3), g.me.pos() + Vector3(0, 1.1, 0))
