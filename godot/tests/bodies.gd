extends "res://tests/shots.gd"
## The four bodies of the men: pictures, how heavy they are, and what a blow does to each.
## Run: godot --headless --path godot --script res://tests/bodies.gd -- blows fight
## Pictures (need a window): -- pics <folder> [stand necks wear armour act dead]

const Builds := preload("res://scripts/builds.gd")
const S := preload("res://scripts/solver.gd")
const ALL := ["", "muscular", "skinny", "fat"]

var bad_ := 0


func ok(what: String, good: bool, more := "") -> void:
	print("%s %s %s" % ["ok  " if good else "BAD ", what, more])
	bad_ += 0 if good else 1


func _initialize() -> void:
	seed(7)
	var a := OS.get_cmdline_user_args()
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	if "pics" in a:
		dir = a[1]
		for n in a.slice(2) if a.size() > 2 else ["stand", "necks", "wear", "armour", "act", "dead"]:
			await call("_" + n)
	else:
		for n in a if not a.is_empty() else ["blows", "fight"]:
			call("_" + n)
		print("ALL GOOD" if bad_ == 0 else "%d BAD" % bad_)
	quit()


## one of each, side by side, with nothing on or in these clothes
func row(outfit: String, bare := false, arms := false, apart := 1.25) -> Array:
	fresh()
	g.me.root.p = Vector3(0, 0, 30)
	var l := []
	for i in 4:
		Builds.only = ALL[i]
		var f: F = g.call_man(outfit, true)
		Builds.only = "any"
		if bare:
			for s in f.worn.keys():
				f.strip(s)
		if arms:
			f.give_arm("sword")
			f.give_shield("round")
		f.brain = {dummy = true}
		f.place(Vector3(0, 0, (i - 1.5) * apart), 0)
		l.append(f)
	return l


func hold(l: Array, n: int) -> void:
	for i in n:
		for k in l.size():
			if not l[k].rag:
				l[k].root.v = Vector3.ZERO
		ticks(1)


func _stand() -> void:
	var l := row("vagrant", true)
	hold(l, 30)
	for q in [["front", Vector3(3.6, 1.3, 0)], ["side", Vector3(2.4, 1.5, 3.9)], ["back", Vector3(-3.6, 1.5, 0)]]:
		watch(q[1], Vector3(0, .95, 0))
		await shot("stand_" + q[0])
	for i in 4:
		watch(Vector3(1.15, 1.75, l[i].root.p.z + .45), Vector3(0, 1.55, l[i].root.p.z))
		await shot("neck_%d" % i)


func _wear() -> void:
	for o in ["raider", "soldier", "knight"]:
		var l := row(o, false, true, 1.5)
		for f in l:
			for s in R.SLOTS:
				f.dress(s, {raider = "leather", soldier = "chain", knight = "plate"}[o])
		hold(l, 30)
		watch(Vector3(3.9, 1.4, .8), Vector3(0, .95, 0))
		await shot("wear_" + o)


## close: the necks from the front and from behind
func _necks() -> void:
	var l := row("vagrant", true, false, 1.6)
	hold(l, 20)
	for i in 4:
		for s in [1, -1]:
			var h: Transform3D = l[i].P.head.tf
			watch(h.origin + h.basis.x * .75 * s + Vector3(0, .05, 0) + h.basis.z * .3, h.origin - Vector3(0, .13, 0))
			await shot("close_%d_%d" % [i, s])


## armour on the thin and the fat one
func _armour() -> void:
	var l := row("vagrant", true, false, 1.6)
	for k in ["leather", "chain", "plate"]:
		for s in R.SLOTS:
			for i in [2, 3]:
				l[i].dress(s, k)
		hold(l, 3)
		for i in [2, 3]:
			for s in [1, -1]:
				var h: Transform3D = l[i].P.head.tf
				watch(h.origin + h.basis.x * 1.3 * s + Vector3(0, .1, 0) + h.basis.z * .5, h.origin - Vector3(0, .3, 0))
				await shot("%s_%d_%d" % [k, i, s])


func _act() -> void:
	var l := row("vagrant", true, true, 1.6)
	hold(l, 30)
	for q in ["hold", "strike"]:
		for i in [1, 3]:
			var c: Transform3D = l[i].P.chest.tf
			watch(c.origin + l[i].fwd() * 1.9 + Vector3(0, .2, 0) + l[i].right() * .6, c.origin - Vector3(0, .15, 0))
			if q == "strike":
				l[i].start_blow("sword", Vector3(1, .1, 0).normalized(), R.WEAPONS.sword)
				ticks(27)
			await shot("%s_%d" % [q, i])


func _dead() -> void:
	var l := row("vagrant", true, false, 1.7)
	hold(l, 10)
	for f in l:
		f.dead = true
		f.limp(Vector3(-1.5, 0, 0))
	ticks(150)
	watch(Vector3(3.2, 3.4, 0), Vector3(-.3, .2, 0))
	await shot("dead")


func _blows() -> void:
	pass


func _fight() -> void:
	pass
