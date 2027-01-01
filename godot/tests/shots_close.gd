extends "res://tests/shots.gd"
## Close pictures of bodies and wounds, and a check that no surface is inside out.
## Run (needs a window): godot --path godot --script res://tests/shots_close.gd -- <folder>

const S := preload("res://scripts/solver.gd")
const Mo := preload("res://scripts/models.gd")


func _initialize() -> void:
	seed(4)
	dir = OS.get_cmdline_user_args()[0]
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	fresh("Swinging log")
	for k in ["raider", "soldier", "knight"]:
		g.call_man(k)
	g.call_troll()
	for k in ["buckler", "round", "heater"]:
		g.me.give_shield(k)
		inside_out(g.world)
	for k in R.WEAPONS:
		g.me.give_arm("" if k == "fist" else k)
		inside_out(g.world)
	for m in ["Oak", "Stone", "Iron"]:
		for p in [{k = "log", t = 24, sharp = 90, a = [0, 0, 0], b = [2, 0, 0]}, {k = "beam", t = 24, a = [0, 0, 0], b = [2, 0, 0], brk = {ax = 0, lo = null, hi = 5.0}}, {k = "gear", teeth = 24, a = [0, 0, 0], n = [0, 0, 1]}, {k = "shard", t = 8, box = Vector3(.4, .035, .06), brk = {ax = 0, lo = null, hi = 5.0}}]:
			p.mat = m
			p.id = 1
			inside_out(Mo.part(p))
	print("inside out: ", bad)
	# wounds
	fresh()
	g.me.root.p = Vector3.ZERO
	g.yaw = -PI / 2
	var f: F = g.call_man("vagrant", true)
	for s in f.worn.keys():
		f.strip(s)
	f.root.p = Vector3(1.15, 0, 0)
	f.yaw = PI
	f.will = 50.0
	g.my_end = 99.0
	ticks(20)
	watch(Vector3(.1, 1.5, .9), Vector3(1.45, 1.15, 0))
	await shot("close0")
	for i in 5:
		g.me.give_arm(["sword", "mace", "knife", "sword", "axe"][i])
		var to_: Vector3 = f.P[["chest", "belly", "chest", "belly", "chest"][i]].tf.origin
		var d: Vector3 = to_ - Vector3(0, 1.5, 0)
		g.yaw = atan2(-d.x, -d.z)
		g.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		g.cam.global_position = Vector3(0, 1.5, 0)
		g.drag = Vector2([60, -60, 0, -60, 60][i], 10)
		g.attack(i == 2)
		ticks(75)
		var c: Vector3 = f.P.chest.tf.origin
		watch(c + Vector3(-1.1, .35, .7) if not f.rag else c + Vector3(-.6, 1.2, .5), c - Vector3(0, .12, 0) if not f.rag else c)
		await shot("close%d" % (i + 1))
		print(g.hud.last())
	print("wounds on him: ", f.P.values().filter(func(p): return p.dmg > 0.0).map(func(p): return p.n))
	await _gallery()
	fresh()
	var tr: F = g.call_troll()
	tr.brain.foe = false
	tr.root.p = Vector3(3, 0, 0)
	tr.yaw = PI
	ticks(10)
	watch(Vector3(.3, 2.0, 1.6), Vector3(3, 1.7, 0))
	await shot("close_troll")
	g.keys_on = false
	g.hud.menu(true)
	await shot("menu")
	quit()


## the same blows on a man and a troll, seen from the sunny side
func _gallery() -> void:
	for who in ["man", "troll"]:
		fresh()
		g.me.root.p = Vector3(-8, 0, 8)
		var t: F = g.call_man("vagrant", true) if who == "man" else g.call_troll()
		t.brain.foe = false
		t.will = 500.0
		for s in t.worn.keys():
			t.strip(s)
		t.root.p = Vector3.ZERO
		t.yaw = .63
		ticks(40)
		var fw := t.fwd()
		var rt := t.right()
		var big := 1.0 if who == "man" else 2.4
		var c: Vector3 = t.P.chest.tf.origin
		watch(c + fw * 1.25 * big + rt * .2, c - Vector3(0, .12, 0) * big)
		await shot("wound_%s0" % who)
		for q in [["chest", .1, .08, true, 300.0], ["chest", -.09, -.02, false, 260.0], ["belly", .05, 0.0, true, 350.0], ["upperarm_L", 0.0, 0.0, true, 60.0], ["head", .0, .03, false, 25.0]]:
			var p = t.P[q[0]]
			if p.gone or not p.b:
				continue
			var from: Vector3 = p.tf.origin + (rt * q[1] + Vector3(0, q[2], 0)) * big + fw * 1.5 * big
			var d := S.ray(p.b, from, -fw, 5.0, 0.0)
			if d < 0.0:
				print("missed ", q)
				continue
			var pt := from - fw * d
			var w: Dictionary = R.WEAPONS["sword" if q[3] else "mace"].w.duplicate()
			w.M = t.C.M
			w.tough = t.tough
			if not q[3]:
				w.blunt = .6
			var v := sqrt(2.0 * q[4] * big / 2.5)
			p.cool = 0.0
			var h := t.strike_at(p, pt, w, 2.5, v, 0.0)
			h.edged = q[3]
			t.land(p, null, g.item("sword" if q[3] else "mace"), pt, -fw, 2.5, v, h, {sharp = q[3], by_hand = true, melee = true, cut = (rt + Vector3(0, .6, 0)).normalized() if q[3] else Vector3.ZERO})
		ticks(20)
		g.fx.clear()
		c = t.P.chest.tf.origin
		watch(c + fw * 1.25 * big + rt * .2, c - Vector3(0, .12, 0) * big)
		await shot("wound_%s1" % who)
		print(who, " rag ", t.rag, " ", t.P.values().filter(func(p): return p.dmg > 0.0).map(func(p): return p.n))


var bad := {}


## the space a closed surface holds is negative when its faces point the wrong way
func inside_out(n: Node) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false) + n.find_children("*", "MultiMeshInstance3D", true, false):
		var mesh: Mesh = m.mesh if m is MeshInstance3D else m.multimesh.mesh
		if m.material_override is StandardMaterial3D and m.material_override.cull_mode != BaseMaterial3D.CULL_BACK:
			continue
		for s in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[0]
			var ix = a[Mesh.ARRAY_INDEX]
			var c := mesh.get_aabb().get_center()
			var vol := 0.0
			for i in range(0, ix.size() if ix else v.size(), 3):
				var p := [0, 1, 2].map(func(k): return v[ix[i + k] if ix else i + k] - c)
				vol -= p[0].dot(p[1].cross(p[2]))
			if vol < 0.0:
				bad["%s %s" % [m.get_parent().get_path() if m.is_inside_tree() else "part", mesh.get_aabb().size]] = vol
