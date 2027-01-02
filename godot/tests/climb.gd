extends SceneTree
## Jumping onto a beam: on posts and on a wagon, from a standstill, running, and from close by. Also: both solvers see the same floor.
## Run: godot --headless --path godot --script res://tests/climb.gd
var bad := 0
func _initialize() -> void:
	create_timer(50.0).timeout.connect(func(): quit(3))
	var g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	for t in [20, 24, 30]:
		for how in ["fixed", "wagon"]:
			for side in ["side", "run", "up"]:
				var y := .5
				var l := '{"id":1,"k":"beam","mat":"Oak","a":[-1.3,%f,0],"b":[1.3,%f,0],"t":%d}' % [y, y, t]
				if how == "wagon":
					var i := 2
					for x in [-1.3, 1.3]:
						l += ',{"id":%d,"k":"beam","mat":"Oak","a":[%f,0.5,-1],"b":[%f,0.5,1],"t":%d}' % [i, x, x, t]
						l += ',{"id":%d,"back":false,"crank":false,"dug":false,"k":"gear","mat":"Oak","n":[0,0,-1],"odd":false,"on":%d,"rad":0.5,"smooth":true,"wheel":true,"wide":0.14,"a":[%f,0.5,-1.16]},{"id":%d,"back":false,"crank":false,"dug":false,"k":"gear","mat":"Oak","n":[0,0,-1],"odd":false,"on":%d,"rad":0.5,"smooth":true,"wheel":true,"wide":0.14,"a":[%f,0.5,1.16]}' % [i + 1, i, x, i + 2, i, x]
						i += 3
				else:
					for x in [-1.1, 1.1]:
						l += ',{"id":%d,"k":"beam","mat":"Oak","a":[%f,0,0],"b":[%f,0.4,0],"t":14,"dug":true}' % [9 if x > 0 else 8, x, x]
				g.stop()
				var nails := []
				if how == "wagon":
					for q in [[2, -1.3], [5, 1.3]]: nails.append('{"at":[%f,0.5,0],"col":"none","k":"nail","p":1,"q":%d}' % [q[1], q[0]])
				else:
					for q in [[8, -1.1], [9, 1.1]]: nails.append('{"at":[%f,0.4,0],"col":"none","k":"nail","p":1,"q":%d}' % [q[1], q[0]])
				g.mach.from_text('{"parts":[%s],"links":[%s]}' % [l, ",".join(nails)])
				g.play()
				for i in 30: g.tick(1.0 / 60.0)
				g.me.root.p = Vector3(0, 0, .75 if side != "up" else .55)
				g.me.y = 0.0
				g.yaw = 0.0
				var top := 0.0
				var onit := 0
				for i in 150:
					var z: float = g.me.root.p.z + g.me.root.v.z * .08
					g.move = Vector2(0, signf(z) if (side == "run" or i > 9) and absf(z) > .04 else 0.0)
					if i == 10: g.jump()
					g.tick(1.0 / 60.0)
					top = maxf(top, g.me.y)
					if i > 120 and g.me.ground and g.me.y > .45: onit += 1
				# the script version of the solver has to see the same floor as the fast one
				var d := 0.0
				if g.sim._n:
					var n = g.sim._n
					var spots := []
					for k in 60: spots.append(Vector3(randf_range(-1.6, 1.6), randf_range(0, 1.1), randf_range(-1.3, 1.3)))
					var fast: Array = spots.map(func(s): return g.sim.floor_at(s.x, s.z, s.y, .5)[0])
					g.sim._n = null
					for k in 60: d = maxf(d, absf(fast[k] - g.sim.floor_at(spots[k].x, spots[k].z, spots[k].y, .5)[0]))
					g.sim._n = n
				var ok: bool = onit > 20 and d < .01
				bad += int(not ok)
				print("  %s beam %d cm, %s, %s: feet at %.2f, beam at %.2f, solvers differ by %.3f" % ["ok    " if ok else "WRONG ", t, how, side, g.me.y, beam(g), d])
	print("ALL GOOD" if bad == 0 else "%d PROBLEMS" % bad)
	quit()


func beam(g) -> float:
	for b in g.sim.bodies:
		if b.pt.get("id") == 1: return b.p.y + b.pt.t / 200.0
	return -1.0
