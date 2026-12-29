extends Node3D
## Cerdito Juguetón 2: granja de juguete para niños de 2 años.
##
## Reglas de diseño: todo lo que se toca responde al instante, no se puede perder ni fallar,
## no hace falta leer y cada dedo cuenta (se puede jugar con las dos manos a la vez).

const BPS := 112.0 / 60.0
const GIFT_EVERY := 14
signal loaded                 # el mundo está construido: la pantalla de inicio puede irse

var HATS := ["party", "crown", "flower", "bow", "top"]
var FOODS := ["apple", "carrot", "corn"]
var playable := false
var extras: Array = []        # figurantes de los eventos (para sus sombras de contacto)
var events: FarmEvents
var quality: Quality

# plano cinematográfico: una función que devuelve {at, d, yaw, pitch}. cine_k mezcla con la cámara normal
var cine_fn := Callable()
var cine_on := false
var cine_k := 0.0
var cine_left := 1.0e9
var cine_far := 1.35           # cuánto se aleja: los planos están pensados para 9:16; más estrecha, más lejos
var cs := {at = Vector3.ZERO, d = 20.0, yaw = 0.0, pitch = 0.5}

var world: World
var fx: Fx
var sfx: Sfx
var director: Director
var ui: Ui
var camera: Camera3D
var critters: Array[Critter] = []
var hen: Critter
var balls: Array[RigidBody3D] = []
var foods: Array[RigidBody3D] = []
var night := false
var party := 0.0
var slide_user: Critter = null
var stars := 0
var food_i := 0
var gift := {}
var t := 0.0
var idle := 0.0

# cámara
var fit_d := 50.0              # distancia a la que cabe el corral entero
var near_d := 24.0             # distancia normal de juego
var yaw := 0.0
var zoom := 1.0                # 1 = normal; se amplía hasta ver toda la granja
var view := Vector3(0, 0, 3.0) # punto del suelo que mira la cámara (se mueve con el dedo)
var pan_v := Vector3.ZERO      # inercia al soltar
var cam_at := Vector3(0, 0, 3.0)
var cam_d := 60.0
var focus: Critter = null
var focus_t := 0.0
var intro := 0.0
var started := false
var fingers := {}
var pinch := 0.0
var pinch_a := 0.0

# pruebas en el servidor
var shot := ""
var shot_at := 3.0
var opts := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	shot = opts.get("shot", "")
	shot_at = float(opts.get("at", "3"))
	get_tree().quit_on_go_back = false
	Engine.max_fps = 60
	if Toy.xmas:
		HATS.append_array(["santa", "antlers"])
		FOODS = ["cookie", "apple", "carrot", "corn"]
		ROUND.append_array([[World.XTREE, 1.9], [World.SNOWMAN, 0.75]])
	sfx = Sfx.new()
	add_child(sfx)
	fx = Fx.new()
	fx.main = self
	add_child(fx)
	world = World.new()
	world.main = self
	add_child(world)
	camera = Camera3D.new()
	camera.fov = 34.0
	camera.far = 260.0
	add_child(camera)
	camera.make_current()
	await world.build()
	director = Director.new()
	director.main = self
	add_child(director)
	events = FarmEvents.new()
	events.main = self
	add_child(events)
	_cast()
	world.guests()
	for i in 2:
		add_ball(Vector3(-1.0 + i * 2.4, 0.6, 3.4 - i))
	quality = Quality.new()
	quality.main = self
	quality.frozen = shot != "" or opts.has("test")
	quality.mode = int(opts.get("q", str(Quality.HIGH if quality.frozen else Quality.AUTO)))
	add_child(quality)
	ui = Ui.new()
	add_child(ui)
	ui.quality = quality
	ui.quality_picked.connect(func(m: int) -> void:
		quality.set_mode(m)
		_save())
	ui.pressed.connect(_on_button)
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()
	_load()
	ui.set_food(FOODS[0])
	if Toy.xmas:
		for i in critters.size():
			if critters[i].hat == "":
				critters[i].wear("santa" if i % 2 == 0 else "antlers")
				critters[i].festive = true
	playable = true
	loaded.emit()
	if opts.has("play") or (shot != "" and not opts.has("cover")):
		start(true)
	if opts.has("look"):
		var q: PackedStringArray = opts.look.split(",")
		view = Vector3(float(q[0]), 0, float(q[1]))
		cam_at = view
	if opts.has("zoom"):
		zoom = fit_d / near_d
		view = Vector3.ZERO
	if opts.has("night"):
		night = true
		world.day_k = 0.0
		ui.set_night(true)
	if opts.has("do"):
		_demo(opts.do)
	var up := Updater.new()
	add_child(up)
	up.ready_to_apply.connect(func() -> void: ui.set_update(""))
	up.needs_apk.connect(func(u: String) -> void: ui.set_update(u))
	if opts.has("test"):
		add_child(load("res://dev/selftest.gd").new())


## Solo para capturas: --do=music,rain,gift,poke,carry
func _demo(what: String) -> void:
	await get_tree().create_timer(0.4).timeout
	for w in what.split(","):
		match w:
			"gift":
				_send_gift()
				gift.n.position.y = 2.5
			"poke":
				critters[4].poke()
				_focus(critters[4])
			"carry":
				var c := critters[12]
				c.grab()
				c.hold = Vector3(0.5, 2.0, 4.5)
			"hats":
				for i in 5:
					critters[[0, 5, 6, 12, 13][i]].wear(HATS[i])
			"upd": ui.set_update("")
			"panel": ui.open_panel()
			"tractor", "tree", "barn", "hay0", "slide", "xtree", "snowman", "bath": _toy(w)
			"dirty":
				for i in [0, 1, 4, 5]:
					critters[i].muddy = 0.95
			"ovni", "globo", "huevo", "pinguinos", "bola", "papanoel", "fuegos": events.start(w)
			"open": _open_gift()
			_: _on_button(w)


func _cast() -> void:
	var cast := [["pig", Vector3(0.4, 0, 3.4)], ["piglet", Vector3(-1.7, 0, 5.2)], ["piglet_spot", Vector3(2.5, 0, 5.4)], ["piglet", Vector3(-0.2, 0, 7.4)],
		["sheep", Vector3(-2.6, 0, 0.2)], ["cow", Vector3(2.8, 0, 0.3)], ["pony", Vector3(-4.0, 0, -2.4)],
		["hen", Vector3(1.6, 0, 8.6)], ["chick", Vector3(2.6, 0, 9.2)], ["chick", Vector3(0.9, 0, 9.6)], ["chick", Vector3(3.0, 0, 8.0)],
		["duck", World.POND + Vector3(0.4, 0, 0.4)], ["bunny", Vector3(-2.6, 0, 8.4)], ["puppy", Vector3(0.3, 0, -1.6)]]
	var n := {}
	for c in cast:
		var k: Critter = make_critter(c[0])
		k.position = c[1]
		var i: int = n.get(k.home, 0)
		n[k.home] = i + 1
		k.bed = World.HOMES[k.home].at + {"pig": [Vector3(0.0, 0, -0.50), Vector3(-1.05, 0, 0.40), Vector3(1.05, 0, 0.40), Vector3(0.0, 0, 0.80)],
			"hen": [Vector3(0.0, 0, -0.35), Vector3(-0.62, 0, 0.35), Vector3(0.62, 0, 0.35), Vector3(0.0, 0, 0.55)]}.get(k.home, [Vector3(0, 0, -0.15)])[i]
		if k.kind == "hen":
			hen = k
		k.heading = randf_range(-0.8, 0.8)
		if k.kind == "duck":
			k._enter_water()


## Plano de cine sobre lo que devuelva fn. Dura `sec` o hasta cine_end(); deslizar el dedo lo corta.
func cine(fn: Callable, sec := 1.0e9) -> void:
	if not cine_on and cine_k <= 0.01:
		cs = {at = cam_at, d = cam_d, yaw = yaw, pitch = _pitch_now()}
	cine_fn = fn
	cine_on = true
	cine_left = sec
	focus = null
	pan_v = Vector3.ZERO


func cine_end() -> void:
	if cine_on:
		cine_on = false
		view = _clamp_view(Vector3(cs.at.x, 0, cs.at.z))
		cam_at = view


func is_held(c: Critter) -> bool:
	for k in fingers:
		if fingers[k].mode == "critter" and fingers[k].obj == c:
			return true
	return false


func make_critter(kind: String, puppet := false) -> Critter:
	var c := Critter.new(kind)
	c.main = self
	c.puppet = puppet
	add_child(c)
	if not puppet:
		critters.append(c)
	return c


## Portada -> juego: se abre el telón y la cámara baja planeando.
func start(now := false) -> void:
	if started:
		return
	started = true
	intro = 1.0 if now else 0.0
	ui.open(now)
	if not now:
		Sfx.ui("fanfare", 0.8)
		for c in critters:
			c.act_for("wave", 2.2)


# ===================================================================== zonas y movimiento

func zone_at(p: Vector3) -> String:
	if Vector2(p.x - World.POND.x, p.z - World.POND.z).length() < World.POND_R - 0.15:
		return "pond"
	if Vector2(p.x - World.TRAMP.x, p.z - World.TRAMP.z).length() < World.TRAMP_R:
		return "tramp"
	if Vector2((p.x - World.MUD.x) / World.MUD_R.x, (p.z - World.MUD.z) / World.MUD_R.y).length() < 0.8:
		return "mud"
	return ""


## Casa (especie) en cuyo interior está el punto, o "".
func in_house(p: Vector3) -> String:
	return World.home_near(p, -0.12)


var ROUND := [[World.BATH, 1.75], [World.TREE, 0.45], [World.HAY, 0.8], [World.HAY2, 0.8],
	[World.SLIDE + Vector3(0, 0, -2.1), 0.75], [World.SLIDE + Vector3(0, 0, -0.9), 0.75], [World.SLIDE + Vector3(0, 0, 0.3), 0.75], [World.SLIDE + Vector3(0, 0, 1.5), 0.7]]


## Rumbo que rodea los obstáculos por el lado más corto y no empuja a los demás.
func steer(c: Critter, dir: Vector3, to: Vector3) -> Vector3:
	var d := dir
	var obs := ROUND.duplicate()
	for k in World.HOMES:
		var hm: Dictionary = World.HOMES[k]
		obs.append([hm.at, maxf(hm.hx, hm.hz) * 1.12])
	if zone_at(to) != "pond":
		obs.append([World.POND, World.POND_R + 0.05])
	if zone_at(to) != "tramp":
		obs.append([World.TRAMP, 1.45])
	if zone_at(to) != "mud" and not c.kind.begins_with("pig"):
		obs.append([World.MUD, 1.35])
	for o in obs:
		var rel := Vector3(c.position.x - o[0].x, 0, c.position.z - o[0].z)
		var l := rel.length()
		var r: float = o[1] + c.def.r * 0.6
		if l > r + 1.3 or l < 0.01 or Vector2(to.x - o[0].x, to.z - o[0].z).length() < r * 0.8:
			continue
		if dir.dot(-rel / l) < 0.05:
			continue
		var tan := Vector3(-rel.z, 0, rel.x) / l
		if tan.dot(dir) < 0.0:
			tan = -tan
		d = d.lerp(tan + rel / l * 0.25, clampf(1.15 - (l - r) / 1.3, 0.0, 1.0))
	for o: Critter in critters:
		if o == c or o.mode != Critter.Mode.FREE:
			continue
		var rel := c.position - o.position
		rel.y = 0
		var l := rel.length()
		var r: float = c.def.r + o.def.r + 0.35
		if l < r and l > 0.01 and Vector3(to.x - o.position.x, 0, to.z - o.position.z).length() > r:
			d += rel / l * (1.0 - l / r) * 1.3
	return d.normalized() if d.length() > 0.01 else dir


func keep_in(c: Critter) -> void:
	var p := c.position
	var m: float = c.def.r * 0.75 + 0.15
	var q := Vector3(clampf(p.x, -World.HX + m, World.HX - m), p.y, clampf(p.z, -World.HZ + m, World.HZ - m))
	if c.floor_y > 0.0 or (c.mode == Critter.Mode.AIR and p.distance_to(world.cart.position) < 1.9):
		return
	if q != p:
		c.position = p.move_toward(q, 0.22)
		c.vel.x *= 0.8
		c.vel.z *= 0.8
	if c.position.y > 0.6:
		return
	for o in ROUND:
		_push_out(c, o[0], o[1] + c.def.r * 0.45)
	if in_house(c.position) != "":
		return
	for k in World.HOMES:
		var hm: Dictionary = World.HOMES[k]
		var h: Vector3 = c.position - hm.at
		var hx: float = hm.hx + c.def.r * 0.5
		var hz: float = hm.hz + c.def.r * 0.5
		if absf(h.x) < hx and absf(h.z) < hz:
			if hx - absf(h.x) < hz - absf(h.z):
				c.position.x = hm.at.x + signf(h.x) * hx
			else:
				c.position.z = hm.at.z + signf(h.z) * hz


func _push_out(c: Critter, at: Vector3, r: float) -> void:
	var d := Vector3(c.position.x - at.x, 0, c.position.z - at.z)
	var l := d.length()
	if l < r and l > 0.001:
		c.position += d / l * (r - l)


## Un sitio libre por el que pasear: cerca de `from`, y a menudo a la vista del niño.
func spot(from := Vector3.INF) -> Vector3:
	var c := cam_at if from == Vector3.INF or randf() < 0.45 else from
	for i in 30:
		var r := 5.0 + i * 0.25
		var p := Vector3(clampf(c.x + randf_range(-r, r), -World.HX + 1.2, World.HX - 1.2), 0, clampf(c.z + randf_range(-r, r) * 1.2, -World.HZ + 1.5, World.HZ - 1.2))
		if world.zone_free(p) and world.home_near(p, 1.3) == "" and zone_at(p) == "" and p.distance_to(World.HAY) > 1.6 and p.distance_to(World.HAY2) > 1.6 and p.distance_to(World.TREE) > 1.3:
			return p
	return Vector3(0, 0, 2)


func _separate(dt: float) -> void:
	for i in critters.size():
		var a := critters[i]
		if a.mode != Critter.Mode.FREE:
			continue
		for j in range(i + 1, critters.size()):
			var b := critters[j]
			if b.mode != Critter.Mode.FREE or (a.asleep and b.asleep) or a.host == b or b.host == a:
				continue
			var d := b.position - a.position
			d.y = 0
			var l := d.length()
			var r: float = (a.def.r + b.def.r) * 0.78
			if l < r and l > 0.001:
				var push := d / l * (r - l) * minf(1.0, dt * 9.0)
				var w: float = b.def.r / (a.def.r + b.def.r)
				a.position -= push * w
				b.position += push * (1.0 - w)


# ===================================================================== tobogán y aterrizajes con premio

const RAMP_A := World.SLIDE + Vector3(0, 2.02, -1.35)
const RAMP_B := World.SLIDE + Vector3(0, 0.34, 2.35)


func ramp_y(z: float) -> float:
	return lerpf(RAMP_A.y, RAMP_B.y, clampf((z - RAMP_A.z) / (RAMP_B.z - RAMP_A.z), 0.0, 1.0))


func take_slide(c: Critter) -> void:
	slide_user = c
	var s := World.SLIDE
	c.tasks.push_front({k = "path", pts = [
		[s + Vector3(0, 0, -3.0), 0.4], [s + Vector3(0, 1.98, -1.95), 1.3, "climb"], [RAMP_A, 0.35],
		[RAMP_B, 0.95, "slide"], [Vector3(RAMP_B.x - 0.4, 0, RAMP_B.z + 1.1), 0.42, "hop"]]})


func leave_slide(c: Critter) -> void:
	if slide_user == c:
		slide_user = null


## Soltar un animal encima de otro grande, del tobogán o del carrito tiene premio.
func try_special_landing(c: Critter) -> bool:
	var p := c.position
	if absf(p.x - World.SLIDE.x) < 0.75 and p.z > RAMP_A.z - 0.9 and p.z < RAMP_B.z and p.y > 0.3 and p.y < ramp_y(p.z) + 0.25:
		c.tasks = [{k = "path", pts = [[RAMP_B, 0.95 * clampf((RAMP_B.z - p.z) / 3.7, 0.3, 1.0), "slide"], [Vector3(RAMP_B.x - 0.4, 0, RAMP_B.z + 1.1), 0.42, "hop"]]}, {k = "act", name = "cheer", sec = 0.8}]
		c.mode = Critter.Mode.FREE
		c.task = c.tasks.pop_front()
		c.task.from = p
		c.task.u = 0.0
		c.mode = Critter.Mode.PATH
		Sfx.play("wee", p, 0.9, c.def.pitch)
		return true
	if Vector2(p.x - World.BATH.x, p.z - World.BATH.z).length() < 1.5 and p.y < 1.3 and p.y > 0.2 and world.bathers < 4:
		c.mode = Critter.Mode.FREE
		c.vel = Vector3.ZERO
		c.take_bath()
		return true
	if p.distance_to(world.cart.position + Vector3(0, 0.7, 0)) < 1.15:
		c.mount(world.cart, 16.0)
		world.start_tractor()
		return true
	if c.small():
		for h: Critter in critters:
			if h == c or h.small() or h.mode != Critter.Mode.FREE or h.swim or h.asleep:
				continue
			var top: float = h.def.back * h.def.scale
			if Vector2(p.x - h.position.x, p.z - h.position.z).length() < h.def.r * 1.05 and p.y < top + 0.25 and p.y > top - 0.9:
				c.mount(h, 14.0)
				h.stop_all()
				h.say(0.9)
				h.squash(0.7)
				c.emote("heart")
				h.act_for("cheer", 0.7)
				for i in 3:
					h.go(spot(), 1.0, 0.5)
				return true
	return false


# ===================================================================== pelotas y comida (física de verdad)

func add_ball(at: Vector3) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.mass = 0.35
	b.physics_material_override = PhysicsMaterial.new()
	b.physics_material_override.bounce = 0.72
	b.physics_material_override.friction = 0.6
	b.linear_damp = 0.45
	b.angular_damp = 0.5
	var r := 0.46
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = r
	cs.shape = sh
	b.add_child(cs)
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2
	sm.radial_segments = 32
	sm.rings = 18
	m.mesh = sm
	var mt := ShaderMaterial.new()
	mt.shader = load("res://shaders/ball.gdshader")
	var pal := [[Color("ff5c6c"), Color("ffd23f"), Color("55b4ff")], [Color("8b6cf0"), Color("5fd38a"), Color("ff9ac0")], [Color("ff9a3c"), Color("35c4c9"), Color("ffe066")], [Color("55b4ff"), Color("ff7fa8"), Color("8ee06b")]]
	var p: Array = pal[balls.size() % 4]
	for i in 3:
		mt.set_shader_parameter("c%d" % (i + 1), p[i])
	m.material_override = mt
	b.add_child(m)
	b.position = at
	b.set_meta("r", r)
	add_child(b)
	balls.append(b)
	return b


func drop_food(kind: String, at: Vector3, v := Vector3.ZERO) -> void:
	if foods.size() > 14:
		_remove_food(foods[0])
	var b := RigidBody3D.new()
	b.mass = 0.2
	b.physics_material_override = PhysicsMaterial.new()
	b.physics_material_override.bounce = 0.45
	b.linear_damp = 0.7
	b.angular_damp = 2.2
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.30
	cs.shape = sh
	b.add_child(cs)
	var n := Toy.make(kind, Color.WHITE, 1.55)
	n.position.y = -0.30
	b.add_child(n)
	b.position = at
	b.linear_velocity = v
	b.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	b.set_meta("r", 0.45)
	b.set_meta("bites", 3)
	b.set_meta("born", t)
	b.set_meta("who", 0)
	add_child(b)
	foods.append(b)


func _remove_food(f: RigidBody3D) -> void:
	foods.erase(f)
	for k in fingers:
		if fingers[k].get("obj") == f:
			fingers[k] = {mode = "none", at = fingers[k].at}
	f.queue_free()


func nearest_food(c: Critter):
	var best = null
	var bd := 17.0
	for f in foods:
		if t - f.get_meta("born") < 0.8 or f.get_meta("who") >= 3 or zone_at(f.position) in ["pond", "tramp"]:
			continue
		var d: float = f.position.distance_to(c.position) + f.get_meta("who") * 3.0
		if d < bd:
			bd = d
			best = f
	return best


func go_eat(c: Critter, f: RigidBody3D) -> void:
	f.set_meta("who", f.get_meta("who") + 1)
	c.chase(f, 1.35, c.def.r + 0.35).call_fn(_bite.bind(c, f.get_instance_id()))


func _bite(c: Critter, id: int) -> void:
	var f = instance_from_id(id)
	if f == null or not foods.has(f):
		return
	if c.position.distance_to(f.position) > c.def.r + 1.3:
		f.set_meta("who", maxi(0, f.get_meta("who") - 1))
		return
	c.face(f)
	c.act_for("eat", 0.9)
	c.call_fn(_swallow.bind(c, id))


func _swallow(c: Critter, id: int) -> void:
	var f = instance_from_id(id)
	if f == null or not foods.has(f):
		return
	var left: int = f.get_meta("bites") - (1 if c.small() else 2)
	f.set_meta("bites", left)
	Sfx.play("munch", c.global_position, 0.9, c.def.pitch)
	fx.drops(f.position + Vector3(0, 0.2, 0), 0)
	for i in 5:
		fx.sparkle(f.position, Color("ffd98a"))
	f.get_child(1).scale *= 0.80
	if left <= 0:
		_remove_food(f)
		c.emote("heart")
		c.squash(0.7)
		c.act_for("cheer", 0.7)
	else:
		_bite(c, id)


func _physics_process(dt: float) -> void:
	if not playable:
		return
	for b in balls + foods:
		var p := b.position
		if absf(p.x) > World.HX + 1.2 or absf(p.z) > World.HZ + 1.2 or p.y < -2.0 or p.y > 16.0:
			b.position = Vector3(cam_at.x * 0.7, 3, cam_at.z * 0.7)
			b.linear_velocity = Vector3.ZERO
			continue
		if not b.freeze and p.y < 0.75:
			# «suelo en cuenco»: junto a la valla rueda hacia dentro, nunca se queda en una esquina
			var ex := maxf(0.0, absf(p.x) - (World.HX - 1.3))
			var ez := maxf(0.0, absf(p.z) - (World.HZ - 1.3))
			if ex + ez > 0.0:
				b.apply_central_force(Vector3(-signf(p.x) * ex, 0, -signf(p.z) * ez) * 7.0 * b.mass)
			match zone_at(p):
				"pond" when not Toy.xmas:        # flota
					b.apply_central_force(Vector3(0, (0.42 - p.y) * 60.0 - b.linear_velocity.y * 4.0 + 9.8, 0) * b.mass)
					b.apply_central_force((World.POND - p).slide(Vector3.UP).normalized() * -0.8 * b.mass)
					if b.linear_velocity.y < -2.0:
						splash(p, 0.9)
		if zone_at(p) == "tramp" and p.y < 1.05 and b.linear_velocity.y < 0.6 and not b.freeze:
			b.linear_velocity = Vector3((World.TRAMP.x - p.x) * 0.4 + randf_range(-1, 0.4), 7.5, randf_range(-1.2, 1.2))
			world.tramp_hit(0.6)
			Sfx.play("boing", p, 0.6, 1.4)
		if b.linear_velocity.length() > 12.0:
			b.linear_velocity = b.linear_velocity.normalized() * 12.0
	# patadas de los animales a la pelota
	for b in balls:
		for c in critters:
			if c.mode != Critter.Mode.FREE or c.asleep or c.act != "":
				continue
			var d := Vector3(b.position.x - c.position.x, 0, b.position.z - c.position.z)
			var l := d.length()
			if l < c.def.r * 0.8 + 0.46 and b.position.y < 1.2 and l > 0.01:
				var n := d / l
				if absf(b.position.x) > World.HX - 1.6 or absf(b.position.z) > World.HZ - 1.6:
					n = (n * 0.4 - Vector3(b.position.x, 0, b.position.z).normalized()).normalized()
				if c.speed > 0.7 and b.linear_velocity.dot(n) < 1.5:
					b.linear_velocity = n * (2.8 + c.speed) + Vector3(0, 2.4, 0)
					Sfx.play("drop", b.position, 0.6, 1.5)
					c.squash(0.35)
					if randf() < 0.4:
						c.emote("star")
				else:
					b.apply_central_impulse(n * 0.05)


# ===================================================================== dedos

func _unhandled_input(e: InputEvent) -> void:
	if not playable or ui.panel != null:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			idle = 0.0
			if not started:
				start()
				return
			ui.ripple(e.position)
			fingers[e.index] = _press(e.position)
			fingers[e.index].at = e.position
			fingers[e.index].from = e.position
		elif fingers.has(e.index):
			_lift(fingers[e.index])
			fingers.erase(e.index)
			pinch = 0.0
	elif e is InputEventScreenDrag and fingers.has(e.index):
		idle = 0.0
		var f: Dictionary = fingers[e.index]
		f.at = e.position
		f.vel = e.velocity
		_drag(f)


func ray(p: Vector2, y := 0.0) -> Vector3:
	var o := camera.project_ray_origin(p)
	var d := camera.project_ray_normal(p)
	if d.y > -0.02:
		return Vector3.INF
	return o + d * ((y - o.y) / d.y)


func _hit(at: Vector3, r: float, p: Vector2, min_px := 52.0) -> float:
	if camera.is_position_behind(at):
		return INF
	var c := camera.unproject_position(at)
	var px := maxf(min_px, camera.unproject_position(at + camera.global_basis.x * r).distance_to(c))
	var d := c.distance_to(p) / px
	return d if d < 1.0 else INF


func _press(p: Vector2) -> Dictionary:
	# 1) burbujas
	for b in fx.bubbles:
		if b.t > 0.2 and _hit(b.n.position, b.s * 0.55, p, 44.0) < 1.0:
			fx.pop(b)
			_star()
			return {mode = "bubble", moved = true}
	# 2) regalo
	if not gift.is_empty() and _hit(gift.n.position + Vector3(0, 0.6, 0), 1.1, p, 80.0) < 1.0:
		_open_gift()
		return {mode = "none", moved = true}
	# 3) animales: gana el más centrado bajo el dedo
	var best: Critter = null
	var bd := INF
	for c in critters:
		var d := _hit(c.global_position + Vector3(0, c.def.h * 0.5 + c.p.y, 0), maxf(c.def.r, c.def.h * 0.5) * 1.05, p)
		if d < bd:
			bd = d
			best = c
	# 4) pelotas y comida
	for b in balls + foods:
		var d := _hit(b.position, b.get_meta("r"), p, 46.0)
		if d < bd * 0.9:
			b.apply_central_impulse(Vector3(randf_range(-0.6, 0.6), 2.2, randf_range(-0.8, 0.5)) * b.mass * 2.0)
			Sfx.play("pick", b.position, 0.8, randf_range(0.9, 1.2))
			_star()
			return {mode = "body", obj = b}
	if best:
		best.poke()
		_focus(best)
		_star()
		_buzz()
		return {mode = "critter", obj = best}
	# 5) todo lo demás: si suelta sin mover es un toque; si desliza, mueve la cámara
	pan_v = Vector3.ZERO
	return {mode = "ground", moved = false, time = t}


## Toque corto en un juguete, una casa, el agua o el suelo.
func _tap_world(p: Vector2) -> void:
	for q in [[world.tractor.position + Vector3(0, 1.0, 0), 1.3, "tractor"], [world.cart.position + Vector3(0, 0.6, 0), 0.9, "tractor"],
			[World.TREE + Vector3(0, 2.4, 0), 1.35, "tree"], [World.BARN + Vector3(0, 2.0, 1.0), 2.3, "barn"], [World.HAY + Vector3(0, 0.6, 0), 0.8, "hay0"], [World.HAY2 + Vector3(0, 0.6, 0), 0.8, "hay1"],
			[World.XTREE + Vector3(0, 2.6, 0), 2.0 if Toy.xmas else 0.0001, "xtree"], [World.SNOWMAN + Vector3(0, 1.3, 0), 1.2 if Toy.xmas else 0.0001, "snowman"],
			[World.BATH + Vector3(0, 0.9, 0), 1.7, "bath"], [World.TRAMP + Vector3(0, 0.45, 0), 1.2, "tramp"], [World.SLIDE + Vector3(0, 1.0, 0.3), 1.2, "slide"]]:
		if q[1] > 0.01 and _hit(q[0], q[1], p) < 1.0:
			_toy(q[2])
			_star()
			_buzz()
			return
	for k in World.HOMES:
		var hm: Dictionary = World.HOMES[k]
		if _hit(hm.at + Vector3(0, 1.2, 0.2), hm.hx * 0.95, p) < 1.0:
			visit_home(k)
			_star()
			_buzz()
			return
	var g := ray(p)
	if g == Vector3.INF:
		return
	match zone_at(g):
		"pond": splash(g, 1.0)
		"mud": splash(g, 0.8, true)
		_: world.plant(g)
	_star()
	for c in critters:       # los pequeños que están cerca vienen a ver qué pasa
		if c.small() and c.free_to_play() and c.position.distance_to(g) < 5.0 and randf() < 0.6:
			c.go(g, 1.3, 0.9).act_for("sniff", 0.9)


func _drag(f: Dictionary) -> void:
	var grounds := []
	for k in fingers:
		if fingers[k].mode in ["ground", "none"]:
			grounds.append(fingers[k])
	if grounds.size() >= 2:       # dos dedos en el suelo: girar y acercar
		var a: Vector2 = grounds[0].at
		var b: Vector2 = grounds[1].at
		var d := a.distance_to(b)
		var an := (b - a).angle()
		if pinch > 0.0:
			zoom = clampf(zoom * pinch / maxf(d, 1.0), 0.5, fit_d / near_d)
			yaw = clampf(yaw + angle_difference(pinch_a, an), -1.2, 1.2)
		cine_end()
		for g in grounds:
			g.moved = true
			g.from = g.at
		focus = null
		pinch = d
		pinch_a = an
		return
	match f.mode:
		"critter":
			var c: Critter = f.obj
			if c.mode != Critter.Mode.HELD:
				if f.at.distance_to(f.from) < 24.0:
					return
				c.grab()
				focus = null
			_carry(f)
		"bubble":
			for b in fx.bubbles.duplicate():
				if b.t > 0.2 and _hit(b.n.position, b.s * 0.55, f.at, 40.0) < 1.0:
					fx.pop(b)
		"ground":
			if not f.moved and f.at.distance_to(f.from) < 20.0:
				return
			if not f.moved:
				f.moved = true
				f.from = f.at
				return
			_pan(f.from, f.at)
			f.from = f.at


## El suelo se queda «pegado» al dedo, como al mover un mapa.
func _pan(a: Vector2, b: Vector2) -> void:
	var ga := ray(a)
	var gb := ray(b)
	if ga == Vector3.INF or gb == Vector3.INF:
		return
	focus = null
	cine_end()
	var d := (ga - gb).limit_length(4.0)
	pan_v = pan_v.lerp(d / maxf(get_process_delta_time(), 0.008), 0.35).limit_length(26.0)
	view = _clamp_view(view + d)
	cam_at = view
	camera.global_transform = _cam_xf(cam_at, cam_d, yaw, _pitch_now())


## Hasta dónde puede ir la cámara: cuanto más lejos está, más se queda en el centro.
func _clamp_view(v: Vector3) -> Vector3:
	var k := clampf((fit_d - near_d * zoom) / maxf(fit_d - near_d, 1.0), 0.0, 1.0)
	return Vector3(clampf(v.x, -World.HX * k, World.HX * k), 0, clampf(v.z, -(World.HZ + 3.0) * k, (World.HZ + 0.5) * k))


func _carry(f: Dictionary) -> void:
	var c: Critter = f.obj
	# el animal cuelga un poco por encima del dedo para que no lo tape
	var g := ray(f.at + Vector2(0, -34), 1.35)
	if g != Vector3.INF:
		c.hold = Vector3(clampf(g.x, -World.HX - 2.4, World.HX + 2.4), 1.5, clampf(g.z, -World.HZ - 1.0, World.HZ + 3.2))


func _lift(f: Dictionary) -> void:
	if f.mode == "ground" and not f.moved:
		_tap_world(f.at)
	elif f.mode == "critter" and f.obj.mode == Critter.Mode.HELD:
		f.obj.release(f.obj.hold_vel)
	elif f.mode == "body" and is_instance_valid(f.obj):
		f.obj.gravity_scale = 1.0


func _toy(n: String) -> void:
	match n:
		"tractor": world.start_tractor()
		"bath":
			Sfx.play("scrub", World.BATH, 1.0)
			for i in 6:
				fx.foam(World.BATH + Vector3(randf_range(-1.1, 1.1), 0.9, randf_range(-1.1, 1.1)))
			_call_to_bath()
		"tree": world.shake_tree()
		"xtree":
			world.poke_xtree()
			cheer_all(World.XTREE + Vector3(0, 3, 0))
		"snowman": world.poke_snowman()
		"barn": world.open_barn()
		"hay0": world.poke_hay(0)
		"hay1": world.poke_hay(1)
		"tramp":
			world.tramp_hit(1.0)
			Sfx.play("boing", World.TRAMP, 0.8)
			_invite(World.TRAMP, 2)
		"slide":
			Sfx.play("sparkle", World.SLIDE, 0.7)
			var l := critters.filter(func(c: Critter) -> bool: return c.free_to_play() and c.kind != "cow")
			l.sort_custom(func(a: Critter, b: Critter) -> bool: return a.position.distance_to(World.SLIDE) < b.position.distance_to(World.SLIDE))
			for i in mini(3, l.size()):
				director.send_to_slide(l[i], i * 1.4, 2.3)


## Tocar una casa: sus dueños corren a meterse, saludan por el tejado abierto y vuelven a salir.
func visit_home(k: String) -> void:
	Sfx.play("door", World.HOMES[k].at, 0.8)
	world.homes[k].v += 5.0
	for c in critters:
		if c.home == k and c.mode == Critter.Mode.FREE and not c.swim and not c.asleep:
			c.stop_all()
			c.busy = true
			c.enter_home(2.3)
			c.call_fn(func() -> void: c.say(0.9))
			c.call_fn(c.look_at_camera).act_for("wave", 1.6).go(spot(), 1.1, 0.5)
			c.call_fn(func() -> void: c.busy = false)


## Lleva un punto a un sitio libre dentro del corral.
func _in_pen(p: Vector3) -> Vector3:
	var q := Vector3(clampf(p.x, -World.HX + 1.5, World.HX - 1.5), 0, clampf(p.z, -World.HZ + 1.5, World.HZ - 1.5))
	var k := World.home_near(q, 0.6)
	if k != "":
		q.z = World.HOMES[k].at.z + World.HOMES[k].hz + 1.2
	return q


## Tocar la bañera: vienen corriendo los más sucios (o los que estén más cerca, a jugar con la espuma).
func _call_to_bath() -> void:
	var l := critters.filter(func(c: Critter) -> bool: return c.mode == Critter.Mode.FREE and not c.asleep and not c.swim and not c.bathing and c.act != "roll")
	l.sort_custom(func(a: Critter, b: Critter) -> bool:
		return a.muddy * 60.0 - a.position.distance_to(World.BATH) > b.muddy * 60.0 - b.position.distance_to(World.BATH))
	for c: Critter in l.slice(0, 3 if l.size() > 2 and l[2].muddy > 0.2 else 2):
		go_bath(c, 2.2)


func go_bath(c: Critter, spd := 1.3) -> void:
	c.stop_all()
	c.busy = true
	var d := (c.position - World.BATH) * Vector3(1, 0, 1)
	d = d.normalized() if d.length() > 0.1 else Vector3.BACK
	c.go(World.BATH + d * (World.BATH_R + c.def.r + 0.35), spd, 0.5)
	c.call_fn(func() -> void:
		c.busy = false
		if world.bathers < 3 and c.position.distance_to(World.BATH) < 5.0:
			c.take_bath()
		else:
			c.act_for("sit", 2.0).call_fn(func() -> void: go_bath(c)))


func _invite(at: Vector3, n: int) -> void:
	var l := critters.filter(func(c: Critter) -> bool: return c.free_to_play() and c.small())
	l.sort_custom(func(a: Critter, b: Critter) -> bool: return a.position.distance_to(at) < b.position.distance_to(at))
	for c: Critter in l.slice(0, n):
		c.go(at, 2.0, 0.2)


func _buzz() -> void:
	if OS.has_feature("android"):
		Input.vibrate_handheld(18, 0.35)


func splash(at: Vector3, k: float, muddy := false) -> void:
	if Toy.xmas and not muddy:       # el estanque es una pista de hielo
		for i in int(6 * k) + 2:
			fx.sparkle(at, Color.WHITE)
		Sfx.play("sparkle", at, 0.6 * k, 1.3)
		world.ripple(at, 1.0)
		return
	fx.drops(Vector3(at.x, 0.15, at.z), int(9 * k) + 2, muddy)
	Sfx.play("water", at, 0.75 * k, 0.75 if muddy else 1.1)
	if not muddy:
		world.ripple(at, 1.0)


func cheer_all(at: Vector3) -> void:
	for c in critters:
		if c.free_to_play():
			c.glance(at + Vector3(0, 1, 0), 2.5)
			if randf() < 0.5:
				c.act_for("cheer", randf_range(0.8, 1.4))


# ===================================================================== botones

func _on_button(n: String) -> void:
	idle = 0.0
	_buzz()
	match n:
		"food":
			var k: String = FOODS[food_i]
			food_i = (food_i + 1) % FOODS.size()
			ui.set_food(FOODS[food_i])
			Sfx.ui("pick", 0.8)
			for i in 3:
				drop_food(k, _in_pen(cam_at + Vector3(randf_range(-2.6, 2.6), 0, randf_range(-2.0, 3.0))) + Vector3(0, 6.5 + i * 1.1, 0))
			for c in critters:
				if c.free_to_play():
					c.glance(cam_at + Vector3(0, 5, 0), 1.2)
			_star()
		"bubbles":
			Sfx.ui("whoosh", 0.8)
			fx.blow(12, cam_at + Vector3(0, 0.8, 0.5))
			_star()
		"ball":
			Sfx.ui("boing", 0.7)
			var b: RigidBody3D = add_ball(Vector3.ZERO) if balls.size() < 4 else balls.pick_random()
			b.position = _in_pen(cam_at + Vector3(randf_range(-2, 2), 0, 1.0)) + Vector3(0, 5.5, 0)
			b.linear_velocity = Vector3(randf_range(-2, 2), 0, randf_range(-2.5, 0))
			_invite(_in_pen(cam_at), 3)
			_star()
		"music":
			_party()
			_star()
		"rain":
			world.start_rain()
			Sfx.ui("sparkle", 0.6, 0.8)
			for c in critters:
				if c.kind == "duck" and c.free_to_play():
					c.act_for("dance", 5.0)
			_star()
		"day":
			night = not night
			ui.set_night(night)
			Sfx.ui("sleep" if night else "wake", 0.9)
			for c in critters:
				if night and c.mode == Critter.Mode.FREE and not c.swim:
					c.stop_all()
					c.idle_t = randf_range(0.2, 1.6)
				elif not night:
					c.busy = false
		"home":
			# alterna entre ver toda la granja y volver al centro
			focus = null
			yaw = 0.0
			pan_v = Vector3.ZERO
			view = Vector3(0, 0, 3.0)
			zoom = 1.0 if zoom > 0.9 * fit_d / near_d else fit_d / near_d
			Sfx.ui("whoosh", 0.5)
		"update":        # solo mayores (mantener pulsado): cerrar para estrenarla, o abrir la descarga
			_save()
			if ui.update_url != "":
				OS.shell_open(ui.update_url)
			else:
				get_tree().quit()
		"quality":
			ui.open_panel()
		"mute":
			sfx.set_muted(not sfx.muted)
			ui.set_muted(sfx.muted)
			_save()


func _party() -> void:
	party = 13.0
	Sfx.ui("fanfare", 0.7)
	fx.confetti(cam_at + Vector3(0, 0.6, 0), 40)
	for c in critters:
		if c.mode == Critter.Mode.FREE and not c.swim and not c.asleep and c.act != "roll":
			c.stop_all()
			c.look_at_camera()
			c.act_for("dance", 12.0)
		elif c.asleep:
			c.emote("note")


## Pulso de la música, para bailar a compás.
func beat() -> float:
	return sfx.day.get_playback_position() * BPS


# ===================================================================== estrellas y regalos

func _star() -> void:
	stars += 1
	ui.set_progress(float(stars % GIFT_EVERY) / GIFT_EVERY, gift.is_empty())
	if stars % GIFT_EVERY == 0 and gift.is_empty():
		_send_gift()
	if stars % 5 == 0:
		_save()


func _send_gift() -> void:
	var n := Node3D.new()
	var g := Toy.make("gift", Color.WHITE, 1.25)
	n.add_child(g)
	for i in 3:
		var b := Toy.make("balloon", Fx.RAINBOW[(stars / GIFT_EVERY + i * 2) % 6], 1.0)
		b.position = Vector3((i - 1) * 0.55, 2.0 + (0.35 if i == 1 else 0.0), 0)
		b.rotation.z = -(i - 1) * 0.25
		n.add_child(b)
	add_child(n)
	n.position = _in_pen(cam_at + Vector3(randf_range(-1.2, 1.2), 0, 1.0)) + Vector3(0, 11, 0)
	gift = {n = n, box = g, t = 0.0, down = false}
	var land := Vector3(n.position.x, 0, n.position.z)
	cine(func() -> Dictionary: return {at = land + Vector3(0, 0.9 + n.position.y * 0.45, 0), d = 17.0, yaw = 0.0, pitch = 0.42} if is_instance_valid(n) else {}, 6.0)
	Sfx.ui("sparkle", 1.0)


func _open_gift() -> void:
	if gift.has("open"):
		return
	gift.open = 0.0
	var p: Vector3 = gift.n.position
	Sfx.ui("fanfare", 1.0)
	fx.confetti(p + Vector3(0, 0.8, 0), 60)
	fx.burst(p + Vector3(0, 0.8, 0), "star", 7)
	fx.firework(p + Vector3(0, 1.6, 0), Color("ffd34d"), 30, 0.6)
	_buzz()
	var l := critters.filter(func(c: Critter) -> bool: return (c.hat == "" or c.festive) and c.mode == Critter.Mode.FREE)
	if l.is_empty():
		l = critters.duplicate()
	l.sort_custom(func(a: Critter, b: Critter) -> bool: return a.position.distance_to(p) < b.position.distance_to(p))
	var who: Critter = l[0]
	# plano del premiado: primero se ve el regalo abrirse y luego la cámara lo rodea de cerca
	var t0 := t
	who.stop_all()
	who.busy = true
	who.face(p).act_for("wave", 1.4)
	cine(func() -> Dictionary:
		var u := clampf((t - t0 - 0.25) / 1.1, 0.0, 1.0)
		var c: Vector3 = who.global_position + Vector3(0, who.def.h * 0.55, 0)
		return {at = (p + Vector3(0, 1.0, 0)).lerp(c, smoothstep(0.0, 1.0, u)), d = lerpf(14.0, 6.4 + who.def.h * 1.5, u), yaw = who.heading * 0.0 + sin((t - t0) * 0.55) * 0.55, pitch = 0.27}, 6.6)
	events.clear_at = Vector3(who.position.x, 0, who.position.z)      # que nadie tape al premiado
	var hats := HATS.filter(func(h: String) -> bool: return h != who.hat)
	var h: String = hats.pick_random()
	# el sombrero vuela del regalo a la cabeza
	var fly := Toy.make("hat_" + h, Color.WHITE, 1.6)
	add_child(fly)
	var tw := fly.create_tween()
	tw.tween_method(func(u: float) -> void:
		var q: Vector3 = p.lerp(who.top() - Vector3(0, 0.1, 0), u)
		fly.position = q + Vector3(0, sin(u * PI) * 2.6 + 0.6 * (1.0 - u), 0)
		fly.rotation.y = u * TAU * 2.0, 0.0, 1.0, 1.25).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void:
		fly.queue_free()
		who.wear(h)
		who.say(1.0, 1.1)
		who.emote("heart")
		ui.name_card(who.def.name)
		fx.firework(who.top(), Color("ffe066"), 34, 0.45)
		for i in 14:
			fx.sparkle(who.top())
		Sfx.play("sparkle", who.position, 1.0)
		who.busy = false
		if who.mode == Critter.Mode.FREE and not who.asleep and not who.swim:
			who.stop_all()
			who.look_at_camera()
			who.act_for("spin", 0.8).act_for("cheer", 1.6).act_for("wave", 1.6)
		_save())
	cheer_all(p)


func _step_gift(dt: float) -> void:
	if gift.is_empty():
		return
	var n: Node3D = gift.n
	gift.t += dt
	if gift.has("open"):
		gift.open += dt
		var sk := Toy.skeleton(gift.box)
		sk.set_bone_pose_rotation(sk.find_bone("lid"), Quaternion.from_euler(Vector3(-2.0 * minf(1.0, gift.open * 5.0), 0, 0)))
		for i in 3:
			n.get_child(1 + i).position += Vector3((i - 1) * 0.6, 3.2, 0) * dt
		if gift.open > 1.6:
			n.scale = Vector3.ONE * maxf(0.01, 1.0 - (gift.open - 1.6) * 3.0)
		if gift.open > 1.95:
			n.queue_free()
			gift = {}
			ui.set_progress(float(stars % GIFT_EVERY) / GIFT_EVERY, true)
		return
	n.position.y = maxf(0.0, n.position.y - dt * 2.7)
	n.rotation = Vector3(0, sin(t * 0.8) * 0.3, sin(t * 1.9) * 0.10 * minf(1.0, n.position.y))
	if n.position.y <= 0.0:
		# da saltitos para llamar la atención
		if not gift.down:
			gift.down = true
			gift.t = 0.0
			Sfx.play("drop", n.position, 1.0, 0.8)
			fx.dust(n.position, 1.2)
		var u := fmod(gift.t, 1.3)
		gift.box.position.y = maxf(0.0, sin(u * PI / 0.45)) * 0.35 if u < 0.45 else 0.0
		if gift.t > 16.0:
			_open_gift()


func _save() -> void:
	if shot != "" or opts.has("test"):
		return
	var f := ConfigFile.new()
	f.set_value("farm", "stars", stars)
	f.set_value("farm", "muted", sfx.muted)
	f.set_value("farm", "quality", quality.mode)
	f.set_value("farm", "hats", critters.map(func(c: Critter) -> String: return "" if c.festive else c.hat))
	f.save("user://granja.cfg")


func _load() -> void:
	var f := ConfigFile.new()
	if shot != "" or opts.has("test") or f.load("user://granja.cfg") != OK:
		return
	stars = f.get_value("farm", "stars", 0)
	ui.set_progress(float(stars % GIFT_EVERY) / GIFT_EVERY, true)
	sfx.set_muted(f.get_value("farm", "muted", false))
	ui.set_muted(sfx.muted)
	quality.set_mode(f.get_value("farm", "quality", Quality.AUTO))
	var h: Array = f.get_value("farm", "hats", [])
	for i in mini(h.size(), critters.size()):
		if h[i] in HATS:
			critters[i].wear(h[i])


# ===================================================================== cámara

func _focus(c: Critter) -> void:
	if cine_on:          # durante un evento la cámara no se va con cada toque
		ui.name_card(c.def.name)
		return
	focus = c
	focus_t = 7.0
	ui.name_card(c.def.name)


## Distancias de la cámara según la pantalla: la normal y la que deja ver toda la granja.
func _fit_camera() -> void:
	var vs := get_viewport().get_visible_rect().size
	var asp := vs.x / vs.y
	var tv := tan(deg_to_rad(camera.fov) / 2.0)
	near_d = clampf(6.6 / (tv * asp), 17.0, 29.0) if asp < 1.0 else 19.0
	cine_far = 1.35 * clampf(0.5625 / asp, 1.0, 1.5) if asp < 1.0 else 1.1
	fit_d = maxf((World.HX + 1.0) / (tv * asp), (World.HZ * sin(_pitch()) + 2.5) / (tv * 0.74)) + 3.0


func _pitch() -> float:
	var vs := get_viewport().get_visible_rect().size
	return 0.72 if vs.x > vs.y else 0.80


func _pitch_now() -> float:
	return _pitch() + 0.20 * clampf((cam_d - near_d) / maxf(fit_d - near_d, 1.0), -0.6, 1.0)


func _cam_xf(at: Vector3, d: float, y: float, pitch: float) -> Transform3D:
	var dir := Vector3(sin(y) * cos(pitch), sin(pitch), cos(y) * cos(pitch))
	return Transform3D(Basis(), at + dir * d).looking_at(at, Vector3.UP)


func _camera(dt: float) -> void:
	if not started:
		var a := t * 0.12
		camera.global_transform = _cam_xf(Vector3(0, 1.6, 5.4), 12.0, sin(a) * 0.6, 0.30)
		return
	intro = minf(1.0, intro + dt / 2.6)
	var d := near_d * zoom
	# arrastrando un animal hacia el borde, la cámara avanza sola
	var vs := get_viewport().get_visible_rect().size
	for k in fingers:
		var f: Dictionary = fingers[k]
		if f.mode == "critter" and f.obj.mode == Critter.Mode.HELD:
			var e := Vector2(signf(f.at.x - vs.x / 2.0) * smoothstep(0.34, 0.48, absf(f.at.x / vs.x - 0.5)), signf(f.at.y - vs.y / 2.0) * smoothstep(0.30, 0.44, absf(f.at.y / vs.y - 0.5)))
			view += (Vector3(cos(yaw), 0, -sin(yaw)) * e.x + Vector3(sin(yaw), 0, cos(yaw)) * e.y) * 9.0 * dt
	if fingers.is_empty() and pan_v.length() > 0.05:      # inercia
		view += pan_v * dt
		pan_v *= exp(-4.5 * dt)
	if focus:
		focus_t -= dt
		view = view.lerp(Vector3(focus.global_position.x, 0, focus.global_position.z), minf(1.0, dt * 3.0))
		d = minf(d, near_d * 0.74)
		if focus_t <= 0.0:
			focus = null                        # se queda donde está: no salta de vuelta
	view = _clamp_view(view)
	cam_at = cam_at.lerp(view, minf(1.0, dt * 7.0))
	cam_d = lerpf(cam_d, d, minf(1.0, dt * 3.0)) if intro >= 1.0 else d
	var e := intro * intro * (3.0 - 2.0 * intro)
	if intro < 1.0:
		camera.global_transform = _cam_xf(Vector3(0, 1.6, 5.4).lerp(cam_at, e), lerpf(12.0, d, e), sin(t * 0.12) * 0.6 * (1.0 - e), lerpf(0.30, _pitch(), e))
	else:
		camera.global_transform = _cam_xf(cam_at, cam_d, yaw, _pitch_now())
	# mezcla con el plano de cine
	if cine_on:
		cine_left -= dt
		var q: Dictionary = cine_fn.call() if cine_fn.is_valid() else {}
		if q.is_empty() or cine_left <= 0.0:
			cine_end()
		else:
			var k := minf(1.0, dt * 3.2)
			cs.at = cs.at.lerp(q.at, k)
			cs.d = lerpf(cs.d, q.d * cine_far, k)
			cs.yaw = lerpf(cs.yaw, q.yaw, k)
			cs.pitch = lerpf(cs.pitch, q.pitch, k)
	cine_k = move_toward(cine_k, 1.0 if cine_on else 0.0, dt * 0.95)
	if cine_k > 0.001:
		var m := smoothstep(0.0, 1.0, cine_k)
		camera.global_transform = _cam_xf(cam_at.lerp(cs.at, m), lerpf(cam_d, cs.d, m), lerpf(yaw, cs.yaw, m), lerpf(_pitch_now(), cs.pitch, m))
	ui.set_cine(cine_on)
	ui.set_home(true)


# ===================================================================== bucle

func _process(dt: float) -> void:
	if not playable:
		return
	dt = minf(dt, 0.05)
	t += dt
	party = maxf(0.0, party - dt)
	if party > 0.0 and fmod(t, 0.5) < dt:
		critters.pick_random().emote("note")
	_camera(dt)
	_separate(dt)
	_step_gift(dt)
	for k in fingers:
		var f: Dictionary = fingers[k]
		if f.mode == "critter" and f.obj.mode == Critter.Mode.HELD:
			_carry(f)
		elif f.mode == "body" and is_instance_valid(f.obj) and f.at.distance_to(f.from) > 18.0:
			var g := ray(f.at + Vector2(0, -20), 1.1)
			if g != Vector3.INF:
				f.obj.linear_velocity = (g - f.obj.position) * 11.0
	if started:
		_hints(dt)
	if shot != "":
		get_viewport().disable_3d = t < shot_at - 0.25   # en capturas solo se dibuja el final
	if shot != "" and t >= shot_at:
		print("tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " dibujos ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()


## Si el niño se queda parado, un animal se acerca y lo saluda.
func _hints(dt: float) -> void:
	idle = 0.0 if cine_on else idle + dt
	if idle > 11.0 and not night:
		idle = 3.0
		var l := critters.filter(func(c: Critter) -> bool: return c.free_to_play())
		if not l.is_empty():
			director._s_greet([l.pick_random()])


var _back := -9.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:   # «atrás» dos veces seguidas para salir
		if ui and ui.panel:
			ui.close_panel()
			return
		if t - _back < 2.0:
			_save()
			get_tree().quit()
		_back = t
	elif what == NOTIFICATION_APPLICATION_PAUSED and ui:
		_save()
