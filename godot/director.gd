class_name Director
extends Node
## Decide qué hacen los animales cuando nadie los toca y monta escenas entre ellos.
## Cada escena es una cola de tareas: tocar a un animal la interrumpe sin romper nada.

var main
var scene_t := 4.0
var last := ""


func _process(dt: float) -> void:
	if not main.started:
		return
	scene_t -= dt
	if scene_t > 0.0 or main.critters.is_empty():
		return
	scene_t = randf_range(3.0, 6.0)
	if main.night or main.party > 0.0 or main.events.on != "":
		return
	var free: Array = main.critters.filter(func(c: Critter) -> bool: return c.free_to_play() and main.in_house(c.position) == "")
	if free.size() < 3:
		return
	free.shuffle()
	var opts := ["kiss", "kiss", "tag", "ride", "ride", "ball", "slide", "slide", "tramp", "greet", "chat"]
	if free.size() > 7:
		opts.append_array(["parade", "ring"])
	opts.erase(last)
	last = opts.pick_random()
	call("_s_" + last, free)


func _near(free: Array, a: Critter) -> Critter:
	var best: Critter = null
	var bd := 99.0
	for c: Critter in free:
		var d := c.position.distance_to(a.position)
		if c != a and d < bd:
			bd = d
			best = c
	return best


func _mark(list: Array, on := true) -> void:
	for c: Critter in list:
		c.busy = on


func _end(c: Critter) -> void:
	c.call_fn(func() -> void: c.busy = false)


## Dos amigos se acercan, se dan un besito de nariz y saltan corazones.
func _s_kiss(free: Array) -> void:
	var a: Critter = free[0]
	var b := _near(free, a)
	_mark([a, b])
	var d := (b.position - a.position)
	d.y = 0
	d = d.normalized() if d.length() > 0.01 else Vector3.RIGHT
	var m := (a.position + b.position) / 2.0
	var gap: float = (a.def.r + b.def.r) * 0.80 + 0.12
	for q in [[a, -1.0, b], [b, 1.0, a]]:
		var c: Critter = q[0]
		c.go(m + d * q[1] * gap, 0.9, 0.2).face(m)
		c.act_for("sniff", 0.5).act_for("kiss", 0.9)
	a.call_fn(func() -> void:
		Sfx.play("kiss", a.global_position, 1.0)
		a.emote("heart")
		b.emote("heart"))
	b.act_for("cheer", 0.7)
	_end(a)
	_end(b)


func _s_chat(free: Array) -> void:
	var a: Critter = free[0]
	var b := _near(free, a)
	_mark([a, b])
	for q in [[a, b], [b, a]]:
		q[0].face(q[1]).call_fn(func() -> void: q[0].say(0.7)).act_for("cheer", 0.6).act_for("sit", 1.2)
		_end(q[0])


## Pilla-pilla: uno corre, otro persigue; al pillarlo se cambian.
func _s_tag(free: Array) -> void:
	var s := free.filter(func(c: Critter) -> bool: return c.small())
	if s.size() < 2:
		return
	var a: Critter = s[0]
	var b := _near(s, a)
	_mark([a, b])
	for i in 4:
		a.go(main.spot(), 1.25, 0.6)
	b.chase(a, 1.45, 0.75).call_fn(func() -> void:
		if a.mode == Critter.Mode.FREE and b.position.distance_to(a.position) < 1.6:
			Sfx.play("giggle", b.global_position, 0.8, b.def.pitch)
			a.stop_all()
			a.jump(4.4)
			a.emote("star")
			b.jump(3.6))
	_end(a)
	_end(b)


## A caballito.
func _s_ride(free: Array) -> void:
	var big := free.filter(func(c: Critter) -> bool: return not c.small() and c.riders.is_empty())
	var s := free.filter(func(c: Critter) -> bool: return c.small())
	if big.is_empty() or s.is_empty():
		return
	var h: Critter = big[0]
	var r := _near(s, h)
	if r == null:
		return
	_mark([h, r])
	h.act_for("sit", 7.5)
	r.chase(h, 1.2, h.def.r + 0.5).call_fn(func() -> void:
		if h.mode == Critter.Mode.FREE and r.position.distance_to(h.position) < 2.2:
			r.mount(h, 11.0)
			r.say(1.0, 1.1)
			r.emote("heart")
			h.stop_all()
			for i in 3:
				h.go(main.spot(), 0.9, 0.6)
		else:
			r.busy = false)
	_end(h)


func _s_ball(free: Array) -> void:
	if main.balls.is_empty():
		return
	var b: RigidBody3D = main.balls.pick_random()
	for c: Critter in free.slice(0, 3):
		if c.position.distance_to(b.position) < 9.0:
			c.chase(b, 1.25, 0.2)


func _s_slide(free: Array) -> void:
	var s := free.filter(func(c: Critter) -> bool: return c.kind != "cow")
	s.sort_custom(func(a: Critter, b: Critter) -> bool: return a.position.distance_to(World.SLIDE) < b.position.distance_to(World.SLIDE))
	for i in mini(3, s.size()):
		send_to_slide(s[i], i * 1.7)


func send_to_slide(c: Critter, wait := 0.0, spd := 1.15) -> void:
	var z := World.SLIDE
	c.busy = true
	c.go(z + Vector3(-1.75, 0, -0.6), spd, 0.5).go(z + Vector3(-1.15, 0, -2.95), spd, 0.4)
	if wait > 0.0:
		c.act_for("sit", wait)
	c.call_fn(func() -> void:
		if main.slide_user != null and is_instance_valid(main.slide_user):
			c.tasks.push_front({k = "call", fn = func() -> void: main.take_slide(c)})
			c.tasks.push_front({k = "act", name = "cheer", sec = 1.8})
		else:
			main.take_slide(c))
	_end(c)


func _s_tramp(free: Array) -> void:
	for c: Critter in free.slice(0, 2):
		if c.kind != "cow":
			c.go(World.TRAMP, 1.2, 0.2)


## Uno se pone delante y saluda al niño.
func _s_greet(free: Array) -> void:
	var c: Critter = free[0]
	c.busy = true
	c.go(main._in_pen(main.cam_at + Vector3(randf_range(-1.6, 1.6), 0, 2.4)), 1.2, 0.4)
	c.call_fn(func() -> void:
		c.look_at_camera()
		c.say())
	c.act_for("wave", 1.8)
	_end(c)


## Desfile: todos en fila detrás de la cerdita.
func _s_parade(free: Array) -> void:
	var lead: Critter = main.critters[0]
	if not lead.free_to_play():
		return
	free.erase(lead)
	var way := [Vector3(0, 0, 8.8), Vector3(3.2, 0, 7.2), Vector3(3.4, 0, 2.0), Vector3(3.6, 0, -1.4), Vector3(-3.4, 0, -1.4), Vector3(-3.6, 0, 4.6), Vector3(0.2, 0, 9.0)]
	_mark([lead])
	for p in way:
		lead.go(p, 0.72, 0.6)
	lead.act_for("cheer", 1.0)
	_end(lead)
	var prev := lead
	for c: Critter in free.slice(0, 7):
		c.busy = true
		for i in 9:
			c.chase(prev, 1.12, prev.def.r + c.def.r + 0.12)
			c.act_for("", 0.25)
		c.act_for("cheer", 0.8)
		_end(c)
		prev = c


## Corro: bailan en círculo.
func _s_ring(free: Array) -> void:
	var l := free.slice(0, 7)
	var c0 := Vector3(0.3, 0, 1.8)
	for i in l.size():
		var c: Critter = l[i]
		var a := TAU * i / l.size()
		c.busy = true
		c.go(c0 + Vector3(cos(a), 0, sin(a)) * 2.3, 1.3, 0.25).face(c0).act_for("dance", 6.0)
		_end(c)


# ===================================================================== a solas

func next_for(c: Critter) -> void:
	if not main.started:      # portada: todos posan mirando al niño
		c.look_at_camera()
		c.act_for(["cheer", "sit", "wave", "sit"].pick_random(), randf_range(1.4, 2.6))
		return
	if main.party > 0.0:
		c.look_at_camera()
		c.act_for("dance", minf(main.party, 6.0) + 0.1)
		return
	if main.night:
		to_bed(c)
		return
	if c.muddy > 0.45 and randf() < 0.6:       # a la bañera
		main.go_bath(c)
		return
	var f = main.nearest_food(c)
	if f != null:
		main.go_eat(c, f)
		return
	var r := randf()
	if c.kind.begins_with("pig") and r < 0.10:
		c.go(World.MUD, 1.0, 0.5)
	elif c.kind == "duck" and r < 0.45:
		c.go(World.POND, 1.0, 0.8)
	elif c.kind == "puppy" and r < 0.30 and not main.balls.is_empty():
		c.chase(main.balls.pick_random(), 1.2, 0.2)
	elif c.kind == "chick" and r < 0.55:
		c.chase(main.hen, 1.1, 0.8).act_for("sniff", 1.0)
	elif c.kind.begins_with("piglet") and r < 0.38:
		c.chase(main.critters[0], 1.1, 1.3)
	elif r < 0.62:
		c.go(main.spot(c.position), randf_range(0.7, 1.05), 0.3)
	elif r < 0.74:
		c.act_for("sniff", randf_range(1.2, 2.2))
	elif r < 0.80:
		c.look_at_camera()
		c.act_for("sit", randf_range(1.8, 3.2))
	elif r < 0.85:
		c.act_for("spin", 0.8)
	elif r < 0.89:
		c.go(World.POND + (c.position - World.POND).normalized() * (World.POND_R + 0.55), 0.9, 0.4).face(World.POND).act_for("drink", 1.6)
	elif r < 0.92:
		c.say(0.5)
	elif r < 0.96:       # visita a su casa
		c.busy = true
		c.enter_home().call_fn(c.look_at_camera).act_for("sit", randf_range(1.5, 3.0)).go(main.spot(), 0.9, 0.5)
		_end(c)
	else:
		c.jump(3.4)


## De noche cada animal duerme en su casa.
func to_bed(c: Critter) -> void:
	c.busy = true
	if main.in_house(c.position) != c.home:
		c.enter_home(1.7)
	c.call_fn(c.look_at_camera).act_for("yawn", 1.5).act_for("sleep", 9999.0)
	_end(c)
