class_name Critter
extends Node3D
## Un animal de juguete: una sola malla esculpida con esqueleto, animada por código.
##
## - Qué hace: una cola de tareas (`tasks`) que el juego o el director pueden interrumpir.
## - Dónde está: `mode` (libre, en la mano, por el aire, montado, siguiendo un camino).
## - Cómo se mueve: la postura (`p`) busca suavemente su objetivo; orejas, cola y aplastamiento son muelles.
## Adelante = +Z local.

enum Mode { FREE, HELD, AIR, RIDE, PATH }

const KINDS := {
	"pig": {scale = 1.12, speed = 1.9, r = 0.72, h = 1.55, voice = "oink", pitch = 1.0, gait = "walk", back = 1.12, name = "CERDITA"},
	"piglet": {scale = 0.92, speed = 2.7, r = 0.45, h = 1.25, voice = "oink", pitch = 1.35, gait = "walk", back = 0.80, name = "CERDITO"},
	"piglet_spot": {scale = 0.92, speed = 2.7, r = 0.45, h = 1.25, voice = "oink", pitch = 1.45, gait = "walk", back = 0.80, name = "CERDITO"},
	"sheep": {scale = 1.0, speed = 1.9, r = 0.62, h = 1.6, voice = "baa", pitch = 1.0, gait = "walk", back = 1.15, name = "OVEJA"},
	"cow": {scale = 1.10, speed = 1.5, r = 0.92, h = 2.1, voice = "moo", pitch = 0.95, gait = "walk", back = 1.42, name = "VACA"},
	"pony": {scale = 1.04, speed = 2.3, r = 0.82, h = 2.3, voice = "whinny", pitch = 1.0, gait = "walk", back = 1.38, name = "CABALLO"},
	"hen": {scale = 1.12, speed = 2.1, r = 0.42, h = 1.15, voice = "cluck", pitch = 1.0, gait = "bird", back = 0.66, name = "GALLINA"},
	"chick": {scale = 0.80, speed = 2.3, r = 0.30, h = 0.85, voice = "peeps", pitch = 1.0, gait = "bird", back = 0.5, name = "POLLITO"},
	"duck": {scale = 1.12, speed = 1.8, r = 0.42, h = 1.15, voice = "quack", pitch = 1.0, gait = "bird", back = 0.66, name = "PATO"},
	"bunny": {scale = 0.95, speed = 2.8, r = 0.42, h = 1.4, voice = "bunny", pitch = 1.0, gait = "hop", back = 0.70, name = "CONEJO"},
	"puppy": {scale = 1.02, speed = 3.0, r = 0.48, h = 1.35, voice = "bark", pitch = 1.1, gait = "walk", back = 0.82, name = "PERRITO"},
	# visitantes de los eventos
	"penguin": {scale = 1.05, speed = 1.7, r = 0.42, h = 1.15, voice = "quack", pitch = 1.35, gait = "bird", back = 0.66, name = "PINGÜINO"},
	"dino": {scale = 1.05, speed = 1.6, r = 0.7, h = 1.95, voice = "roar", pitch = 1.1, gait = "walk", back = 1.0, name = "DINOSAURIO"},
	"deer": {scale = 1.0, speed = 2.6, r = 0.6, h = 2.0, voice = "peeps", pitch = 0.7, gait = "walk", back = 1.2, name = "RENO"},
}
const BIG := ["pig", "sheep", "cow", "pony"]

var main                       # main.gd
var kind := "pig"
var def: Dictionary
var puppet := false            # figurante (granero, tractor): solo postura, sin decisiones
var mode := Mode.FREE
var heading := 0.0
var vel := Vector3.ZERO        # velocidad en el aire
var speed := 0.0
var tasks: Array = []
var task: Dictionary = {}
var act := ""                  # acción actual (dance, giggle, eat, sleep...)
var act_t := 0.0
var act_len := 1.0
var muddy := 0.0
var swim := false
var floor_y := 0.0             # altura del suelo que pisa (dentro de la bañera)
var force := {}                # postura impuesta a los figurantes
var foam_node: Node3D
var asleep := false
var busy := false              # en una escena del director
var bounces := 0
var host: Node3D = null        # sobre quién va montado
var ride_t := 0.0
var ride_cool := 0.0         # tras bajarse, no vuelve a montar enseguida
var riders: Array = []
var hold := Vector3.ZERO       # hacia dónde lo lleva el dedo
var hold_vel := Vector3.ZERO
var taps := 0
var tap_t := -9.0
var bed := Vector3.ZERO
var home := "pig"             # especie dueña de su casa
var t := 0.0
var idle_t := 1.0
var beat_off := 0.0

# postura (valor actual); objetivo en `g`
var p := {y = 0.0, pitch = 0.0, roll = 0.0, yaw = 0.0, hp = 0.0, hy = 0.0, hr = 0.0, mouth = 0.0, eye = 1.0, wing = 0.0, legs = 0.0}
var g := {}
var walk := 0.0
var sq := 1.0                  # aplastamiento (muelle)
var sq_v := 0.0
var ear := 0.0
var ear_v := 0.0
var talk := 0.0
var blink := 2.0
var look: Vector3 = Vector3.INF
var look_t := 0.0
var last_vy := 0.0

var rig: Node3D
var skel: Skeleton3D
var mat: ShaderMaterial
var bones := {}
var rest := {}
var hat_node: Node3D
var hat := ""
var festive := false           # el gorro es del tema navideño, no un regalo

static var _shader: Shader


func _init(k := "pig") -> void:
	kind = k
	def = KINDS[k].duplicate()
	def.scale *= 1.20
	def.r *= 1.12
	def.h *= 1.20
	home = {"piglet": "pig", "piglet_spot": "pig", "chick": "hen"}.get(k, k)


func _ready() -> void:
	if _shader == null:
		_shader = load("res://shaders/toy.gdshader")
	rig = Node3D.new()
	add_child(rig)
	var m: Node3D = (load("res://models/%s.glb" % kind) as PackedScene).instantiate()
	rig.add_child(m)
	rig.scale = Vector3.ONE * def.scale
	skel = m.find_children("*", "Skeleton3D", true, false)[0]
	mat = ShaderMaterial.new()
	mat.shader = _shader
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = mat
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		bones[n] = i
		rest[n] = skel.get_bone_rest(i).origin
	if bones.has("mouth") and def.gait != "bird":
		skel.set_bone_pose_scale(bones.mouth, Vector3.ONE * 0.01)
	heading = randf() * TAU
	t = randf() * 10.0
	beat_off = 0.0 if randf() < 0.5 else 0.5
	idle_t = randf_range(0.3, 2.5)


# ===================================================================== órdenes

func go(to: Vector3, spd := 1.0, near := 0.15) -> Critter:
	tasks.append({k = "go", to = to, spd = spd, near = near, age = 0.0})
	return self


func chase(who: Node3D, spd := 1.2, near := 0.9) -> Critter:
	tasks.append({k = "chase", who = who, spd = spd, near = near, age = 0.0})
	return self


func act_for(name: String, sec: float) -> Critter:
	tasks.append({k = "act", name = name, sec = sec})
	return self


func face(at) -> Critter:
	tasks.append({k = "face", at = at, age = 0.0})
	return self


## Va a su casa, entra por la puerta y se coloca en su sitio.
func enter_home(spd := 1.0) -> Critter:
	var hm: Dictionary = World.HOMES[home]
	go(hm.at + Vector3(0, 0, hm.hz + def.r + 0.6), spd, 0.35)
	return follow([[hm.at + Vector3(0, 0, hm.hz * 0.5), 0.8], [bed, 0.55]])


func call_fn(f: Callable) -> Critter:
	tasks.append({k = "call", fn = f})
	return self


## Camino en 3D sin esquivar nada (escaleras, puerta de casa): [[punto, segundos, postura], ...]
func follow(points: Array) -> Critter:
	tasks.append({k = "path", pts = points})
	return self


func stop_all() -> void:
	tasks.clear()
	task = {}
	act = ""
	busy = false
	_leave_bath()
	if asleep:
		asleep = false
	if mode == Mode.PATH:
		mode = Mode.AIR
		vel = Vector3.ZERO
		main.leave_slide(self)


func do_now(name: String, sec: float) -> void:
	stop_all()
	act_for(name, sec)


func free_to_play() -> bool:
	return not puppet and mode == Mode.FREE and not busy and not asleep and not swim and act == "" and tasks.is_empty()


func small() -> bool:
	return not BIG.has(kind)


func jump(v := 4.2) -> void:
	if mode == Mode.FREE and not swim:
		mode = Mode.AIR
		vel = Vector3(sin(heading), 0, cos(heading)) * speed + Vector3(0, v, 0)
		squash(-0.25)


func squash(amount: float) -> void:
	sq_v -= amount * 14.0


func say(vol := 1.0, extra := 1.0) -> void:
	talk = 0.45
	Sfx.play(def.voice, global_position, vol, def.pitch * extra * randf_range(0.94, 1.08))


func emote(what: String) -> void:
	main.fx.emote(self, what)


func top() -> Vector3:
	return global_position + Vector3(0, def.h * rig.scale.y / def.scale * def.scale + 0.15, 0)


func glance(at: Vector3, sec := 1.6) -> void:
	look = at
	look_t = sec


# ===================================================================== el dedo

## Tocar: cada toque seguido provoca una reacción más grande.
func poke() -> void:
	taps = taps + 1 if t - tap_t < 1.4 else 1
	tap_t = t
	if mode == Mode.HELD:
		return
	if mode == Mode.PATH or mode == Mode.RIDE or puppet:
		say()
		squash(0.4)
		emote("heart")
		return
	if asleep:
		# abre un ojo, bosteza y sigue durmiendo
		act = "yawn"
		act_t = 1.6
		act_len = 1.6
		asleep = false
		Sfx.play("yawn", global_position, 0.8, def.pitch)
		tasks = [{k = "act", name = "sleep", sec = 9999.0}]
		return
	stop_all()
	if swim:
		say()
		squash(0.5)
		if not Toy.xmas:
			main.splash(global_position, 0.8)
		return
	if taps == 1:
		say()
		emote("heart")
		look_at_camera()
		jump(4.0)
	elif taps == 2:
		say(1.0, 1.1)
		act_for("spin", 0.8)
	else:
		# ¡cosquillas!
		Sfx.play("giggle", global_position, 1.0, def.pitch * 0.95)
		emote("heart")
		main.fx.burst(global_position + Vector3(0, def.h * 0.6, 0), "heart", 5)
		act_for("giggle", 1.7)
	for o: Critter in main.critters:
		if o != self and o.free_to_play() and o.position.distance_to(position) < 3.5:
			o.glance(global_position + Vector3(0, 0.8, 0), 1.8)


func grab() -> void:
	stop_all()
	if mode == Mode.RIDE:
		_dismount(false)
	swim = false
	mode = Mode.HELD
	hold = position + Vector3(0, 1.2, 0)
	squash(-0.6)
	say(0.9, 1.12)


func release(throw_v: Vector3) -> void:
	ride_cool = 0.0          # lo suelta el niño: que haga caso a donde lo pone
	mode = Mode.AIR
	vel = Vector3(clampf(throw_v.x, -6, 6), clampf(throw_v.y, -2, 4), clampf(throw_v.z, -6, 6)) * 0.55
	bounces = 0


func look_at_camera() -> void:
	var d: Vector3 = main.camera.global_position - global_position
	if task.is_empty() and not tasks.is_empty():
		tasks.push_front({k = "face", at = global_position + Vector3(d.x, 0, d.z), age = 0.0})
	else:
		face(global_position + Vector3(d.x, 0, d.z))


func mount(h: Node3D, sec: float) -> void:
	stop_all()
	host = h
	mode = Mode.RIDE
	ride_t = sec
	squash(0.6)
	if h is Critter:
		h.riders.append(self)


func _dismount(hop := true) -> void:
	if host is Critter:
		host.riders.erase(self)
	host = null
	mode = Mode.AIR
	ride_cool = t + 2.5
	# salta hacia dentro del corral
	var a := atan2(-position.x, -position.z) + randf_range(-0.7, 0.7)
	vel = Vector3(sin(a) * 2.2, 4.2, cos(a) * 2.2) if hop else Vector3.ZERO


# ===================================================================== bucle

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	t += dt
	g = {y = 0.0, pitch = 0.0, roll = 0.0, yaw = 0.0, hp = 0.0, hy = 0.0, hr = 0.0, mouth = 0.0, eye = 1.0, wing = 0.0, legs = 0.0}
	match mode:
		Mode.HELD: _held(dt)
		Mode.AIR: _air(dt)
		Mode.RIDE: _riding(dt)
		Mode.PATH: _on_path(dt)
		_: _free(dt)
	_pose(dt)


func _held(dt: float) -> void:
	var before := position
	position = position.lerp(hold, minf(1.0, dt * 14.0))
	hold_vel = hold_vel.lerp((position - before) / maxf(dt, 0.001), minf(1.0, dt * 9.0))
	heading = lerp_angle(heading, atan2(main.camera.global_position.x - position.x, main.camera.global_position.z - position.z), dt * 6.0)
	# cuelga y se balancea al moverlo
	g.pitch = -0.25 + clampf(-hold_vel.z * 0.09, -0.6, 0.6)
	g.roll = clampf(hold_vel.x * 0.10, -0.8, 0.8)
	g.legs = 1.0
	g.wing = 0.6 + 0.6 * sin(t * 26.0) if def.gait == "bird" else 0.0
	g.hp = -0.15
	g.mouth = 0.7


func _air(dt: float) -> void:
	vel.y -= 15.0 * dt
	last_vy = vel.y
	position += vel * dt
	main.keep_in(self)
	g.legs = 0.6
	g.pitch = clampf(-vel.y * 0.05, -0.35, 0.35)
	g.wing = 0.5 + 0.7 * sin(t * 30.0) if def.gait == "bird" else 0.0
	if def.gait == "bird" and vel.y < -2.6:
		vel.y = -2.6     # las aves planean
	if vel.y > 0.0:
		return
	# ¿aterriza sobre alguien grande, en el tobogán o en el carrito?
	if t > ride_cool and main.try_special_landing(self):
		return
	if position.y <= 0.0:
		_land()


func _land() -> void:
	position.y = 0.0
	var hit := clampf(-last_vy / 9.0, 0.15, 1.0)
	var zone: String = main.zone_at(position)
	if zone == "tramp" and bounces < 5:
		bounces += 1
		main.world.tramp_hit(hit)
		Sfx.play("boing", global_position, 0.8, def.pitch * (0.9 + bounces * 0.07))
		vel = Vector3((main.world.TRAMP.x - position.x) * 0.5, 6.6 + minf(bounces, 3) * 0.7, (main.world.TRAMP.z - position.z) * 0.5)
		if bounces == 5:
			var a := randf_range(PI * 0.75, PI * 1.6)
			vel = Vector3(sin(a) * 2.6, 6.0, cos(a) * 2.6)
		squash(0.9)
		if bounces == 2:
			Sfx.play("wee", global_position, 0.7, def.pitch)
			main.fx.burst(global_position + Vector3(0, 1, 0), "star", 5)
		return
	mode = Mode.FREE
	speed = 0.0
	bounces = 0
	squash(hit * 1.1)
	if zone == "pond":
		_enter_water()
	elif zone == "mud":
		main.splash(global_position, 1.0, true)
		muddy = minf(1.0, muddy + 0.5)
		tasks.push_front({k = "act", name = "roll", sec = 2.4})
	elif hit > 0.35:
		Sfx.play("drop", global_position, 0.6 * hit, clampf(1.3 / def.scale / def.r * 0.6, 0.7, 1.5))
		main.fx.dust(global_position, hit)


func _enter_water() -> void:
	if Toy.xmas:           # hielo: a patinar
		swim = true
		tasks.clear()
		task = {}
		act = ""
		idle_t = randf_range(5.0, 9.0)
		Sfx.play("wee", global_position, 0.5, def.pitch)
		return
	swim = true
	tasks.clear()
	task = {}
	act = ""
	muddy = 0.0
	idle_t = randf_range(9.0, 15.0) if kind == "duck" else randf_range(3.5, 6.0)
	main.splash(global_position, 1.3)


func _riding(dt: float) -> void:
	if host == null or not is_instance_valid(host):
		_dismount(false)
		return
	ride_t -= dt
	var seat := Vector3.ZERO
	if host is Critter:
		var hc: Critter = host
		seat = hc.global_position + Vector3(0, hc.def.back * hc.def.scale * hc.sq + hc.p.y, 0) - Vector3(sin(hc.heading), 0, cos(hc.heading)) * 0.12
		heading = lerp_angle(heading, hc.heading, dt * 8.0)
		if hc.mode == Mode.HELD or hc.swim or hc.act == "roll":
			ride_t = 0.0
	else:
		seat = host.global_position + Vector3(0, 0.05, 0)
		heading = lerp_angle(heading, host.global_rotation.y, dt * 8.0)
	position = position.lerp(seat, minf(1.0, dt * 18.0))
	g.legs = 0.55
	g.y = absf(sin(t * 7.0)) * 0.05
	g.roll = sin(t * 3.5) * 0.08
	g.eye = 0.12 if fmod(t, 4.0) < 1.4 else 1.0
	if ride_t <= 0.0:
		_dismount()


func _on_path(dt: float) -> void:
	var pts: Array = task.pts
	var a: Vector3 = task.from
	var b: Array = pts[0]
	task.u += dt / b[1]
	var u := minf(task.u, 1.0)
	var pose: String = b[2] if b.size() > 2 else "walk"
	var e := u * u if pose == "slide" else u
	position = a.lerp(b[0], e)
	if pose == "hop":
		position.y += sin(u * PI) * 0.7
	var d: Vector3 = b[0] - a
	if Vector2(d.x, d.z).length() > 0.05:
		heading = lerp_angle(heading, atan2(d.x, d.z), minf(1.0, dt * 12.0))
	match pose:
		"climb":
			g.pitch = -0.75
			walk += dt * 9.0
			g.y = absf(sin(walk)) * 0.10
		"slide":
			g.pitch = 0.10
			g.legs = 1.0
			g.mouth = 1.0
			g.wing = 1.2
		_:
			walk += dt * 9.0
			g.y = absf(sin(walk)) * 0.06
	if u >= 1.0:
		if pose == "slide":
			squash(0.5)
		pts.pop_front()
		task.from = position
		task.u = 0.0
		if pts.is_empty():
			mode = Mode.FREE
			position.y = maxf(0.0, position.y)
			task = {}
			main.leave_slide(self)
		elif pts[0].size() > 2 and pts[0][2] == "slide":
			Sfx.play("wee", global_position, 0.9, def.pitch)


func _free(dt: float) -> void:
	if puppet:
		if act != "":
			_do_act(dt)
		elif speed > 0.05:
			_gait(dt)
		for k in force:
			g[k] = force[k]
		return
	position.y = lerpf(position.y, floor_y, minf(1.0, dt * 10.0))
	if swim:
		_swim(dt)
		return
	if act != "":
		_do_act(dt)
		speed = lerpf(speed, 0.0, minf(1.0, dt * 8.0))
		main.keep_in(self)
		return
	if task.is_empty():
		if tasks.is_empty():
			_idle(dt)
			return
		task = tasks.pop_front()
		if task.k in ["go", "chase"] and main.in_house(position) != "":
			tasks.push_front(task)
			var hm: Dictionary = World.HOMES[main.in_house(position)]
			task = {k = "path", pts = [[hm.at + Vector3(0, 0, hm.hz * 0.4), 0.45], [hm.at + Vector3(0, 0, hm.hz + def.r + 0.45), 0.8]]}
	match task.k:
		"act":
			act = task.name
			act_len = task.sec
			act_t = task.sec
			asleep = act == "sleep"
			task = {}
		"call":
			var f: Callable = task.fn
			task = {}
			f.call()
		"path":
			mode = Mode.PATH
			task.from = position
			task.u = 0.0
		"face":
			var at: Vector3 = task.at.global_position if task.at is Node3D else task.at
			var want := atan2(at.x - position.x, at.z - position.z)
			heading = rotate_toward(heading, want, dt * 8.0)
			walk += dt * 6.0
			task.age += dt
			if absf(angle_difference(heading, want)) < 0.08 or task.age > 0.9:
				task = {}
		"go", "chase":
			_travel(dt)


func _travel(dt: float) -> void:
	task.age += dt
	var to: Vector3
	if task.k == "chase":
		if not is_instance_valid(task.who):
			task = {}
			return
		to = task.who.global_position
	else:
		to = task.to
	var d := Vector3(to.x - position.x, 0, to.z - position.z)
	var dist := d.length()
	if dist < task.near or task.age > (34.0 if task.k == "go" else 12.0):
		task = {}
		return
	var dir: Vector3 = main.steer(self, d / dist, to)
	var want := atan2(dir.x, dir.z)
	heading = rotate_toward(heading, want, dt * (6.5 if small() else 4.5))
	var align := clampf(cos(angle_difference(heading, want)), 0.15, 1.0)
	var top_v: float = def.speed * task.spd * align * minf(1.0, dist * 1.6 + 0.25)
	speed = lerpf(speed, top_v, minf(1.0, dt * 5.0))
	position += Vector3(sin(heading), 0, cos(heading)) * speed * dt
	main.keep_in(self)
	_gait(dt)
	var zone: String = main.zone_at(position)
	if zone == "tramp":
		jump(5.0)
	elif zone == "pond":
		_enter_water()
	elif zone == "mud" and muddy < 0.25 and kind.begins_with("pig"):
		muddy = 0.5
		main.splash(global_position, 1.0, true)
		tasks.push_front({k = "act", name = "roll", sec = 2.6})
		task = {}


func _gait(dt: float) -> void:
	var k := clampf(speed / def.speed, 0.0, 1.5)
	match def.gait:
		"hop":
			walk += dt * (5.0 + speed * 1.7)
			var h := maxf(0.0, sin(walk))
			g.y = h * 0.42 * minf(1.0, k + 0.3)
			g.pitch = -cos(walk) * 0.28 * minf(1.0, k + 0.2)
			g.legs = h
		"bird":
			walk += dt * (5.0 + speed * 6.0)
			g.roll = sin(walk) * 0.16 * minf(1.0, k + 0.3)
			g.y = absf(cos(walk)) * 0.05
			g.hp = sin(walk * 2.0) * 0.10
			g.wing = 0.25 * k + (0.5 * absf(sin(t * 22.0)) if k > 1.05 else 0.0)
		_:
			walk += dt * (3.2 + speed * (3.9 if small() else 2.9))
			g.y = absf(sin(walk)) * (0.07 if small() else 0.05) * minf(1.0, k + 0.2)
			g.roll = sin(walk) * 0.055
			g.pitch = sin(walk * 2.0) * 0.03 + 0.05 * k
			g.hp = -0.05 * k + sin(walk * 2.0 + 0.8) * 0.05


func _idle(dt: float) -> void:
	speed = lerpf(speed, 0.0, minf(1.0, dt * 8.0))
	g.hy = sin(t * 0.8 + beat_off * 9.0) * 0.30
	g.hr = sin(t * 0.55) * 0.09
	main.keep_in(self)
	idle_t -= dt
	if idle_t <= 0.0:
		idle_t = randf_range(0.6, 2.8)
		main.director.next_for(self)


func _swim(dt: float) -> void:
	var c: Vector3 = main.world.POND
	idle_t = minf(idle_t - dt, 1.5) if main.night else idle_t - dt
	if Toy.xmas:
		_skate(dt)
		return
	position.y = lerpf(position.y, -0.24 * def.scale, dt * 6.0)
	g.y = sin(t * 2.6) * 0.05
	g.roll = sin(t * 1.9) * 0.08
	g.legs = 0.6 + 0.4 * sin(t * 10.0)
	g.hp = -0.12
	var rad: float = main.world.POND_R * (0.55 if kind == "duck" else 0.35)
	var a := t * (0.55 if kind == "duck" else 0.35) + beat_off * 6.0
	var to := c + Vector3(cos(a), 0, sin(a)) * rad
	if idle_t <= 0.0:
		to = c + Vector3(1.0, 0, 0.3).normalized() * (main.world.POND_R + 1.4)   # sale hacia el centro del corral
	var d := Vector3(to.x - position.x, 0, to.z - position.z)
	if d.length() > 0.05:
		heading = rotate_toward(heading, atan2(d.x, d.z), dt * 3.0)
		position += d.normalized() * minf(d.length() * 1.5, 1.3) * dt
	if fmod(t, 0.9) < dt:
		main.world.ripple(position, 0.5)
	if main.zone_at(position) != "pond":
		swim = false
		mode = Mode.AIR
		vel = Vector3(sin(heading) * 2.0, 3.2, cos(heading) * 2.0)
		tasks = [{k = "act", name = "shake", sec = 0.9}]


## Patina en círculos y hace piruetas; al cansarse sale por el lado de la plaza.
func _skate(dt: float) -> void:
	var c: Vector3 = main.world.POND
	position.y = lerpf(position.y, 0.05, dt * 8.0)
	var a := atan2(position.z - c.z, position.x - c.x)
	var rad: float = main.world.POND_R * (0.45 + 0.22 * sin(beat_off * 9.0 + def.r * 7.0))
	var to := c + Vector3(cos(a + 0.7), 0, sin(a + 0.7)) * rad
	if idle_t <= 0.0:
		to = c + Vector3(1.0, 0, 0.3).normalized() * (main.world.POND_R + 1.4)
	var d := Vector3(to.x - position.x, 0, to.z - position.z)
	speed = lerpf(speed, 2.6, dt * 2.0)
	position += d.normalized() * speed * dt
	var twirl := fmod(t + beat_off * 4.0, 5.0)
	if twirl < 1.1 and idle_t > 0.0:
		heading += TAU * 1.6 * dt
		g.y = sin(twirl / 1.1 * PI) * 0.35
		g.wing = 1.2
		g.mouth = 1.0
	elif d.length() > 0.05:
		heading = rotate_toward(heading, atan2(d.x, d.z), dt * 4.0)
	g.roll = 0.16 + sin(t * 3.2) * 0.10
	g.legs = 0.25 + 0.3 * sin(t * 3.2)
	if fmod(t, 0.35) < dt:
		main.world.ripple(position, 0.8)
	if main.zone_at(position) != "pond":
		swim = false
		speed = 1.0
		tasks = [{k = "act", name = "cheer", sec = 0.9}]


# ===================================================================== acciones

func _do_act(dt: float) -> void:
	act_t -= dt
	var u := 1.0 - act_t / act_len
	match act:
		"spin":
			heading += TAU / act_len * dt
			g.y = sin(u * PI) * 0.7
			g.wing = 1.0
			g.mouth = 1.0
		"giggle":
			# panza arriba, patalea y se ríe
			var k := smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.85, 1.0, u))
			g.roll = (PI * 0.86 + sin(t * 15.0) * 0.16) * k
			g.y = 0.12 * k
			g.legs = sin(t * 20.0) * k
			g.eye = 0.08
			g.mouth = 1.0
			g.wing = absf(sin(t * 18.0)) * k
		"roll":
			var k2 := smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.88, 1.0, u))
			g.roll = (PI + sin(t * 5.0) * 1.0) * k2
			g.y = 0.10 * k2
			g.legs = sin(t * 14.0) * k2
			g.eye = 0.08
			g.mouth = 0.8
			muddy = minf(1.0, muddy + dt * 0.4)
			if fmod(t, 0.45) < dt:
				main.splash(global_position, 0.4, true)
		"shake":
			g.roll = sin(t * 42.0) * 0.30
			g.hr = sin(t * 42.0 + 1.0) * 0.35
			g.eye = 0.1
			ear_v += sin(t * 42.0) * 3.0
			if fmod(t, 0.12) < dt:
				main.fx.drops(global_position + Vector3(0, def.h * 0.5, 0), 3, muddy > 0.2)
			muddy = maxf(0.0, muddy - dt * 0.12)
		"dance":
			var b: float = main.beat() + beat_off
			var s := sin(b * PI)
			g.y = absf(s) * 0.26
			g.roll = sin(b * PI * 0.5) * 0.16
			g.hr = cos(b * PI) * 0.24
			g.hp = -absf(s) * 0.15
			g.legs = absf(s) * 0.7
			g.wing = absf(s) * 1.1
			g.mouth = 0.5 + 0.5 * absf(s)
			if fmod(b, 8.0) > 6.0:
				heading += PI * main.BPS * dt
			g.eye = 0.1 if fmod(b, 4.0) > 2.6 else 1.0
			if fmod(b, 1.0) < dt * main.BPS:
				squash(0.28)
		"eat":
			g.hp = 0.72 + sin(t * 15.0) * 0.12
			g.mouth = 0.5 + 0.5 * sin(t * 15.0)
		"sniff":
			g.hp = 0.62 + sin(t * 9.0) * 0.07
			g.hy = sin(t * 1.7) * 0.30
		"bath":
			# en remojo: se balancea, cierra los ojos y se le va el barro
			g.y = sin(t * 3.0) * 0.06
			g.roll = sin(t * 4.2) * 0.14
			g.hr = sin(t * 5.0) * 0.2
			g.hp = -0.18
			g.eye = 0.1
			g.mouth = 0.5 + 0.4 * sin(t * 5.0)
			g.wing = 0.5 + 0.5 * sin(t * 12.0)
			muddy = maxf(0.0, muddy - dt / 3.2)
			if fmod(t, 0.85) < dt:
				Sfx.play("scrub", global_position, 0.8)
		"drink":
			g.hp = 0.80 + sin(t * 8.0) * 0.05
			g.mouth = 0.4
		"wave":
			# saluda a la cámara
			g.pitch = -0.32
			g.hr = sin(t * 7.0) * 0.22
			g.legs = 0.5 + 0.5 * sin(t * 13.0)
			g.wing = 0.6 + 0.5 * sin(t * 15.0)
			g.mouth = 0.8
			g.y = absf(sin(t * 6.5)) * 0.12
		"kiss":
			g.pitch = 0.10 * sin(u * PI)
			g.hp = -0.15 * sin(u * PI)
			g.eye = 0.08
			g.hr = 0.12
		"yawn":
			g.hp = -0.35 * sin(u * PI)
			g.mouth = sin(u * PI)
			g.eye = 0.35
			g.y = -_lie_depth() * (1.0 - 0.3 * sin(u * PI))
			g.legs = 1.1
		"cheer":
			g.y = absf(sin(t * 9.0)) * 0.32
			g.wing = 1.0
			g.mouth = 1.0
			g.eye = 0.1
		"sit":
			g.pitch = -0.38
			g.y = -0.10
			g.hp = 0.20
			g.hr = sin(t * 1.4) * 0.14
		"sleep":
			g.y = -_lie_depth() + sin(t * 1.7) * 0.02
			g.legs = 1.2
			g.hp = 0.42
			g.hr = 0.22
			g.eye = 0.06
			if fmod(t + beat_off, 2.6) < dt:
				emote("zzz")
			if not main.night and act_len > 900.0:
				act_t = 0.0
				tasks.append({k = "act", name = "shake", sec = 0.6})
	if act_t <= 0.0:
		if act == "bath":
			_leave_bath()
		act = ""
		asleep = false


## Se mete en la bañera (desde el borde o porque lo sueltan encima).
func take_bath() -> void:
	var slot: int = main.world.bathers % 3
	main.world.bathers += 1
	floor_y = 0.26
	bathing = true
	var off := Vector3(0, 0, 0.25) if not small() else Vector3([-0.62, 0.62, 0.0][slot], 0, [0.35, 0.35, -0.55][slot])
	tasks.push_front({k = "act", name = "bath", sec = 4.6})
	tasks.push_front({k = "path", pts = [[World.BATH + off + Vector3(0, 0.26, 0), 0.5, "hop"]]})
	main.fx.drops(World.BATH + Vector3(0, 0.9, 0), 10)
	Sfx.play("water", World.BATH, 0.9)
	if foam_node == null:
		foam_node = Node3D.new()
		add_child(foam_node)
		foam_node.top_level = true
		for i in 7:
			var b := MeshInstance3D.new()
			b.mesh = main.fx.dot
			b.material_override = main.fx._dot(Color.WHITE).material_override
			var a := i * 2.4
			b.position = Vector3(cos(a) * 0.17, 0.05 + 0.05 * (i % 3), sin(a) * 0.17) if i else Vector3(0, 0.2, 0)
			b.scale = Vector3.ONE * (0.26 - 0.02 * i)
			foam_node.add_child(b)


var bathing := false

func _leave_bath() -> void:
	if not bathing:
		return
	bathing = false
	floor_y = 0.0
	main.world.bathers = maxi(0, main.world.bathers - 1)
	if foam_node:
		foam_node.queue_free()
		foam_node = null
	if mode == Mode.FREE and act == "bath":      # limpio y reluciente: sale de un salto y se sacude
		var out := World.BATH + Vector3(randf_range(-1.2, 0.4), 0, 2.9)
		tasks.push_front({k = "act", name = "cheer", sec = 1.0})
		tasks.push_front({k = "act", name = "shake", sec = 0.8})
		tasks.push_front({k = "path", pts = [[out, 0.6, "hop"]]})
		muddy = 0.0
		Sfx.play("sparkle", global_position, 1.0)
		main.fx.burst(global_position + Vector3(0, def.h * 0.7, 0), "star", 5)


func _lie_depth() -> float:
	return {"pig": 0.20, "cow": 0.38, "pony": 0.42, "sheep": 0.28, "bunny": 0.08, "puppy": 0.22}.get(kind, 0.12)


# ===================================================================== postura

func _pose(dt: float) -> void:
	if act == "" and mode == Mode.FREE and task.is_empty() == false and def.gait == "walk":
		pass
	# mirar hacia algo interesante
	if look_t > 0.0:
		look_t -= dt
		var d := look - global_position
		var a := clampf(angle_difference(heading, atan2(d.x, d.z)), -1.0, 1.0)
		g.hy += a * 0.8
		g.hp += clampf(-(d.y - def.h * 0.6) * 0.18, -0.5, 0.3)
	if talk > 0.0:
		talk -= dt
		g.mouth = maxf(g.mouth, absf(sin(talk * 16.0)))
	blink -= dt
	if blink < 0.0:
		blink = randf_range(1.6, 4.8)
	if blink < 0.11:
		g.eye = 0.08
	var k := minf(1.0, dt * 13.0)
	for n in p:
		p[n] = lerpf(p[n], g[n], minf(1.0, dt * 26.0) if n in ["eye", "mouth", "y", "wing"] else k)
	# muelles: cuerpo de gelatina y orejas
	sq_v += (1.0 - sq) * 210.0 * dt
	sq_v *= exp(-9.0 * dt)
	sq = clampf(sq + sq_v * dt, 0.62, 1.35)
	var drive: float = vel.y * 0.05 if mode == Mode.AIR else (p.y * 1.2 - 0.10 * speed / maxf(def.speed, 0.1))
	ear_v += (drive - ear) * 150.0 * dt
	ear_v *= exp(-6.5 * dt)
	ear = clampf(ear + ear_v * dt, -1.0, 1.0)

	rotation = Vector3(0, heading, 0)
	var s: float = def.scale
	rig.scale = Vector3(s / sqrt(sq), s * sq, s / sqrt(sq))
	# el giro lateral pasa por el centro del cuerpo para rodar sin hundirse
	var c: float = rest.body.y * s
	var bas := Basis.from_euler(Vector3(p.pitch, p.yaw, p.roll))
	rig.basis = bas * Basis.from_scale(rig.scale)
	var lift := (1.0 - cos(p.roll)) * 0.5 * c * 0.15
	rig.position = Vector3(0, p.y + lift, 0) + Vector3(0, c, 0) - bas * Vector3(0, c, 0)

	var breath := 1.0 + sin(t * (1.7 if asleep else 2.8)) * (0.035 if asleep else 0.014)
	skel.set_bone_pose_scale(bones.body, Vector3(breath, breath, 1.0))
	skel.set_bone_pose_rotation(bones.head, Quaternion.from_euler(Vector3(p.hp, p.hy, p.hr)))
	for sd in [["earL", -1.0], ["earR", 1.0]]:
		if bones.has(sd[0]):
			skel.set_bone_pose_rotation(bones[sd[0]], Quaternion.from_euler(Vector3(-ear * 0.9, 0, sd[1] * (-ear * 0.7 + sin(t * 1.3 + sd[1]) * 0.05))))
	if bones.has("tail"):
		var wag := sin(t * (15.0 if (talk > 0.0 or act in ["wave", "dance", "cheer"] or kind == "puppy") else 4.0)) * 0.42
		skel.set_bone_pose_rotation(bones.tail, Quaternion.from_euler(Vector3(ear * 0.6, wag, 0)))
	for e in ["eyeL", "eyeR"]:
		skel.set_bone_pose_scale(bones[e], Vector3(1.0 + (1.0 - p.eye) * 0.14, maxf(p.eye, 0.07), 1.0))
	if def.gait == "bird":
		skel.set_bone_pose_rotation(bones.mouth, Quaternion.from_euler(Vector3(p.mouth * 0.55, 0, 0)))
		skel.set_bone_pose_rotation(bones.wingL, Quaternion.from_euler(Vector3(0, 0, -p.wing)))
		skel.set_bone_pose_rotation(bones.wingR, Quaternion.from_euler(Vector3(0, 0, p.wing)))
	elif bones.has("mouth"):
		skel.set_bone_pose_scale(bones.mouth, Vector3(maxf(0.01, p.mouth * 0.9 + 0.05 if p.mouth > 0.08 else 0.01), maxf(0.01, p.mouth), maxf(0.01, minf(1.0, p.mouth * 2.0))))
	# patas
	var st := clampf(speed / def.speed, 0.0, 1.3) if mode == Mode.FREE else (1.0 if mode == Mode.PATH else 0.0)
	if def.gait == "bird":
		for sd in [["legL", 0.0], ["legR", PI]]:
			skel.set_bone_pose_rotation(bones[sd[0]], Quaternion.from_euler(Vector3(sin(walk + sd[1]) * 0.75 * st + p.legs * 0.7, 0, 0)))
	else:
		for l in [["legFL", 0.0, 1.0], ["legFR", PI, 1.0], ["legBL", PI, -1.0], ["legBR", 0.0, -1.0]]:
			var sw := sin(walk + l[1]) * 0.62 * st if def.gait == "walk" else 0.0
			skel.set_bone_pose_rotation(bones[l[0]], Quaternion.from_euler(Vector3(-sw - p.legs * 0.85 * l[2], 0, 0)))
			var up := maxf(0.0, cos(walk + l[1])) * 0.07 * st if def.gait == "walk" else 0.0
			skel.set_bone_pose_position(bones[l[0]], rest[l[0]] - rest.body + Vector3(0, up, 0))
	mat.set_shader_parameter("mud", muddy)
	if muddy > 0.0 and act != "roll":
		muddy = maxf(0.0, muddy - dt * 0.0025)      # casi no se va solo: para eso está la bañera
	if foam_node:
		var fb := skel.global_transform * skel.get_bone_global_pose(bones.head)
		foam_node.global_position = fb * (CROWN[kind] - rest_global("head"))
		foam_node.scale = Vector3.ONE * (1.6 if not small() else 1.1)
	if hat_node:
		var hb := skel.global_transform * skel.get_bone_global_pose(bones.head)
		hat_node.global_transform = hb * Transform3D(Basis.IDENTITY, hat_off)


# ===================================================================== sombreros

var hat_off := Vector3.ZERO

func wear(h: String) -> void:
	hat = h
	if hat_node:
		hat_node.queue_free()
		hat_node = null
	if h == "":
		return
	festive = false
	hat_node = Toy.make("hat_" + h)
	add_child(hat_node)
	hat_node.top_level = true
	# coronilla de cada animal (altura y profundidad de la cabeza en el modelo)
	hat_off = CROWN[kind] - rest_global("head")
	hat_node.scale = Vector3.ONE
	squash(0.8)


const CROWN := {
		"pig": Vector3(0, 1.41, 0.46), "piglet": Vector3(0, 1.25, 0.28), "piglet_spot": Vector3(0, 1.25, 0.28), "sheep": Vector3(0, 1.55, 0.54),
		"cow": Vector3(0, 1.84, 0.72), "pony": Vector3(0, 2.14, 0.72), "hen": Vector3(0, 1.0, 0.10), "chick": Vector3(0, 0.96, 0.15),
		"duck": Vector3(0, 1.02, 0.15), "bunny": Vector3(0, 1.10, 0.24), "puppy": Vector3(0, 1.26, 0.38),
		"penguin": Vector3(0, 0.96, 0.15), "dino": Vector3(0, 1.80, 0.34), "deer": Vector3(0, 1.78, 0.60)}


func rest_global(b: String) -> Vector3:
	return skel.get_bone_global_rest(bones[b]).origin
