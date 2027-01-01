extends Node3D
## Plays the sounds that were exported from the browser version.

var volume := .8
var _bank := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _last := {}
var _next := 0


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
	p.stream = _bank[k].pick_random()
	p.volume_db = linear_to_db(clampf(v * volume, .001, 1.6))
	p.pitch_scale = clampf(pitch, .4, 2.0)
	p.global_position = at
	p.play()
