extends Node3D
## Plays the sounds: those of the browser version, and the recorded voices that tools/cut_voices.py cuts.

var volume := .8
var _bank := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _last := {}
var _next := 0
var _throat := {} ## who is crying out right now: the player his voice comes from
var _groans := {} ## the same for long sounds that stay with a thing


func _ready() -> void:
	for f in DirAccess.get_files_at("res://sounds"):
		var n := f.trim_suffix(".import").trim_suffix(".remap")
		if not n.ends_with(".wav"):
			continue
		var k := n.get_basename()
		k = k.substr(0, k.rfind("_"))
		var s := _open("res://sounds/" + n)
		if s:
			if not _bank.has(k):
				_bank[k] = []
			if not _bank[k].has(s):
				_bank[k].append(s)
	for i in 24:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 5.0
		p.max_distance = 70.0
		add_child(p)
		_pool.append(p)


## the editor turns a wav into its own format on first opening. Until then it is read as it is: 16 bit, one channel
func _open(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		return load(path)
	var d := FileAccess.get_file_as_bytes(path)
	if d.size() < 46:
		return null
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = d.decode_u32(24)
	w.data = d.slice(44)
	return w


func has(k: String) -> bool:
	return _bank.has(k)


## a sound that never ends, silent at first. Whoever asked for it sets how loud it is
func loop(k: String) -> AudioStreamPlayer:
	if not _bank.has(k):
		return null
	var s: AudioStreamWAV = _bank[k][0].duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = -80.0
	add_child(p)
	p.play()
	return p


## a voice. A man has only one: a new cry ends the one before. It follows his head. Returns how long it lasts
func voice(who, k: String, v: float, pitch: float) -> float:
	hush(who, .05)
	if not _bank.has(k):
		return 0.0
	play(k, v, who.P.head.tf.origin, pitch, true)
	_throat[who] = _last_p
	return _last_p.stream.get_length() / _last_p.pitch_scale


## he falls silent, within so many seconds
func hush(who, sec := .1) -> void:
	var from := _throat if _throat.has(who) else _groans
	if not from.has(who):
		return
	var p: AudioStreamPlayer3D = from[who]
	from.erase(who)
	if p.playing:
		var t := create_tween()
		t.tween_property(p, "volume_db", -60.0, sec)
		t.tween_callback(p.stop)
		p.set_meta("fade", t)


func quiet() -> void:
	for who in _throat.keys() + _groans.keys():
		hush(who)


## A long sound that goes on while this is called, as loud as it is told and from where the thing is now. When it runs out the
## next one starts. hush() ends it. slide: its pitch follows too
func groan(who, k: String, v: float, pitch: float, at: Vector3, slide := false) -> void:
	if not _bank.has(k):
		return
	var p: AudioStreamPlayer3D = _groans.get(who)
	if p and p.playing:
		p.volume_db = move_toward(p.volume_db, linear_to_db(clampf(v * volume, .001, 1.6)), 2.5)
		p.global_position = at
		if slide:
			p.pitch_scale = move_toward(p.pitch_scale, clampf(pitch, .4, 2.0), .02)
		return
	play(k, v, at, pitch, true)
	_groans[who] = _last_p


func groaning() -> Array:
	return _groans.keys()


func _process(_dt: float) -> void:
	for who in _throat.keys():
		if _throat[who].playing:
			_throat[who].global_position = who.P.head.tf.origin
		else:
			_throat.erase(who)


func _pick(k: String) -> AudioStream:
	var l: Array = _bank[k]
	var s: AudioStream = l.pick_random()
	if l.size() > 1 and s == _was.get(k): # never the same one twice running
		s = l[(l.find(s) + 1 + randi() % (l.size() - 1)) % l.size()]
	_was[k] = s
	return s


var _was := {}
var _last_p: AudioStreamPlayer3D = null


func play(k: String, v := .7, at := Vector3.ZERO, pitch := 1.0, always := false) -> void:
	if not _bank.has(k):
		return
	var now := Time.get_ticks_msec()
	if not always: # the same sound twice at once is only louder
		if now - _last.get(k, -99) < 35:
			return
		_last[k] = now
	var p := _pool[_next]
	for i in _pool.size():
		var q := _pool[(_next + i) % _pool.size()]
		if not q.playing:
			p = q
			break
	_next = (_next + 1) % _pool.size()
	if p.has_meta("fade"):
		p.get_meta("fade").kill()
		p.remove_meta("fade")
	for of in [_throat, _groans]: # everything is busy, somebody loses his voice
		for who in of.keys():
			if of[who] == p:
				of.erase(who)
	_last_p = p
	p.stream = _pick(k)
	p.volume_db = linear_to_db(clampf(v * volume, .001, 1.6))
	p.pitch_scale = clampf(pitch, .4, 2.0)
	p.global_position = at
	p.play()
