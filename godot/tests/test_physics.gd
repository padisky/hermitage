extends SceneTree
## Compares this version with numbers recorded from the browser version.
## Run: godot --headless --path godot --script res://tests/test_physics.gd

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const M := preload("res://scripts/machine.gd")

var bad := 0


func _init() -> void:
	_strikes()
	for hz in ([960.0, 600.0, 480.0] if OS.get_cmdline_user_args().has("all") else [S.new().rate]):
		print("\n--- %d small steps a second" % hz)
		_machines(hz)
	print("\n%s" % ("ALL GOOD" if bad == 0 else "%d PROBLEMS" % bad))
	quit(mini(bad, 1))


func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		if bad < 25:
			print("  WRONG  ", what)


func _load(f: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/ref/" + f))


func _same(a: Dictionary, b: Dictionary, what: String) -> void:
	for k in ["E0", "depth", "bleed"]:
		check(absf(a[k] - b[k]) < maxf(.0042, absf(b[k]) * .002), "%s %s %s, should be %s" % [what, k, a[k], b[k]])
	for k in ["pierced", "through", "severed", "stuck"]:
		check(a[k] == b[k], "%s %s %s, should be %s" % [what, k, a[k], b[k]])
	check(a.out.size() == b.out.size(), what + " layers")
	for i in mini(a.out.size(), b.out.size()):
		check(a.out[i].n == b.out[i][0] and a.out[i].state == b.out[i][2], "%s: %s %s, should be %s" % [what, a.out[i].n, a.out[i].state, b.out[i]])


func _strikes() -> void:
	var d = _load("strike.json")
	var b0 := bad
	# the browser version has softer bones and a softer troll, and there a cut across the neck misses the throat
	var ours := [R.bone, R.keen, R.hide]
	R.bone = 1.0
	R.keen = 1.0
	R.hide = 1.8e6
	R.column = false
	for c in d.man:
		var w: Dictionary = (R.STAB if c.k == "stab" else R.JAB if c.k == "knife" else R.WEAPONS[c.k]).w.duplicate()
		if w.has("edge") and c.at != null and R.on_neck(c.part, w.get("at", Vector3(c.at.x, c.at.y, c.at.z))):
			continue
		w.M = 84.0
		w.tough = .035
		if c.at != null:
			w.at = Vector3(c.at.x, c.at.y, c.at.z)
		if c.arm != null:
			w.arm = R.KIND[c.arm]
		if w.sharp == 0.0:
			w.blunt = .6 if c.k == "mace" else 1.0
		if w.has("edge") and c.part in ["chest", "belly"]:
			w.max = .085
		_same(R.strike(c.part, w, c.m, c.v, c.z), c.r, "%s on %s (%s)" % [c.k, c.part, c.arm])
	for c in d.troll:
		_same(R.strike(c.part, {R = c.R, sharp = c.sharp, hard = .6}, c.m, c.v, c.z), c.r, "troll %s" % c.part)
	R.column = true
	R.bone = ours[0]
	R.keen = ours[1]
	R.hide = ours[2]
	print("Wounds: %d blows compared, %d differences" % [d.man.size() + d.troll.size(), bad - b0])


func _machines(hz: float) -> void:
	var d = _load("machines.json")
	for n in d:
		var ref: Dictionary = d[n]
		var m := M.new()
		var s := S.new()
		s.rate = hz
		s.no_snap = true
		m.from_text(JSON.stringify(ref.bp))
		m.compile(s)
		var broke := []
		s.on_break = func(j): broke.append(j.kind)
		for x in ref.masses:
			var b := m.body_of(x[0]) if x[0] != null else null
			if b and b.im != 0.0 and m.part(x[0]).k != "winch":
				check(absf(b.m - x[1]) < .01 * x[1] + .01, "%s: mass of part %s is %s, should be %s" % [n, x[0], b.m, x[1]])
		var t0 := Time.get_ticks_usec()
		for i in 120:
			s.simulate(1.0 / 60.0)
		var off := 0.0
		for x in ref.rest:
			var l = m.live.get(int(x[0]))
			if l and l.body and m.part(x[0]).k != "winch":
				off = maxf(off, l.body.p.distance_to(Vector3(x[1], x[2], x[3])))
		var lo := 0.0
		var lr := 0.0
		for i in ref.loads.size():
			var o: M.LiveLink = m.live_links[i]
			lo = maxf(lo, o.j.load if o.j else o.r.load if o.r else 0.0)
			lr = maxf(lr, ref.loads[i])
		var bend := 0.0
		for b in s.bodies:
			bend = maxf(bend, b.bload)
		for c in ["red", "blue", "yellow"]:
			m.release(c)
		var body: S.Body = m.body_of(ref.track)
		var top := 0.0
		var path := 0.0
		for i in 180:
			s.simulate(1.0 / 60.0)
			top = maxf(top, body.v.length())
			if i % 6 == 5 and i < 90:
				var w: Array = ref.path[i / 6]
				path = maxf(path, body.p.distance_to(Vector3(w[0], w[1], w[2])))
		var ms := (Time.get_ticks_usec() - t0) / 300.0 / 1000.0
		print("%-22s rest off %.3f m, load %.2f (was %.2f), bend %.2f, top speed %.2f (was %.2f), path off %.2f m, broke %d, %.1f ms a frame" % [n, off, lo, lr, bend, top, ref.vmax, path, broke.size(), ms])
		check(off < .05, n + " does not stand still as it did")
		check(absf(top - ref.vmax) < maxf(.3, ref.vmax * .05), n + " swings at another speed")
		check(absf(lo - lr) < maxf(.03, lr * .15), n + " carries other loads")
		check(broke.is_empty(), n + " broke")
