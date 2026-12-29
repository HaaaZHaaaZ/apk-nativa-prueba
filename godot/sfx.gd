class_name Sfx
extends Node
## Sonido: efectos 3D, música de día y de noche con fundido, y silencio para mayores.

const FILES := {
	"oink": ["oink_1", "oink_2", "oink_3"], "snort": ["snort"], "munch": ["munch"],
	"baa": ["cc0/Baa.ogg"], "moo": ["cc0/Moo.ogg"], "whinny": ["cc0/Whinny.ogg"], "peeps": ["cc0/Peeps.ogg"],
}
static var me: Sfx
var cache := {}
var pool: Array[AudioStreamPlayer3D] = []
var flat: Array[AudioStreamPlayer] = []
var ni := 0
var nf := 0
var day: AudioStreamPlayer
var night: AudioStreamPlayer
var night_k := 0.0
var last := {}
var muted := false


func _ready() -> void:
	me = self
	for i in 14:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 18.0
		p.max_db = 0.0
		p.panning_strength = 0.6
		p.attenuation_filter_cutoff_hz = 20500
		add_child(p)
		pool.append(p)
	for i in 5:
		var f := AudioStreamPlayer.new()
		add_child(f)
		flat.append(f)
	day = _music("music_xmas" if Toy.xmas else "music_day")
	night = _music("music_xmas_night" if Toy.xmas else "music_night")


func _music(n: String) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = looped(n)
	a.volume_db = -60.0
	add_child(a)
	a.play()
	return a


static func looped(n: String) -> AudioStream:
	var s: AudioStreamWAV = load("res://sounds/%s.wav" % n)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	return s


func stream(n: String) -> AudioStream:
	if not cache.has(n):
		var l := []
		for f: String in FILES.get(n, [n]):
			l.append(load("res://sounds/" + (f if f.ends_with(".ogg") else f + ".wav")))
		cache[n] = l
	return cache[n].pick_random()


## Efecto en el mundo. El mismo sonido no se repite en menos de 60 ms (sin estruendos).
static func play(n: String, at: Vector3, vol := 1.0, pitch := 1.0) -> void:
	var now := Time.get_ticks_msec()
	if me == null or now - me.last.get(n, -999) < 60:
		return
	me.last[n] = now
	var p := me.pool[me.ni]
	me.ni = (me.ni + 1) % me.pool.size()
	p.stream = me.stream(n)
	p.position = at
	p.volume_db = linear_to_db(clampf(vol, 0.01, 1.2)) - 3.0
	p.pitch_scale = clampf(pitch, 0.4, 2.6)
	p.play()


static func ui(n: String, vol := 1.0, pitch := 1.0) -> void:
	if me == null:
		return
	var p := me.flat[me.nf]
	me.nf = (me.nf + 1) % me.flat.size()
	p.stream = me.stream(n)
	p.volume_db = linear_to_db(vol) - 4.0
	p.pitch_scale = pitch
	p.play()


func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, m)


func _process(dt: float) -> void:
	night_k = move_toward(night_k, 1.0 if get_parent().night else 0.0, dt * 0.35)
	var party := 5.0 if get_parent().party > 0.0 else 0.0
	day.volume_db = linear_to_db(maxf(0.001, 1.0 - night_k)) - 15.0 + party
	night.volume_db = linear_to_db(maxf(0.001, night_k)) - 13.0 + party
