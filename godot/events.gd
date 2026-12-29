class_name FarmEvents
extends Node
## Cada cierto tiempo pasa algo especial en la granja y la cámara va a verlo.
##
## Cada evento es una función _e_<nombre> que se lee de arriba abajo: mueve cosas con `during`
## y elige planos con `look`. Si el niño desliza el dedo, recupera la cámara y el evento sigue.
## Al terminar (o si algo falla) se limpia todo lo que creó.

const TITLES := {
	"ovni": "¡UN OVNI!", "globo": "¡UN GLOBO!", "huevo": "¡HUEVO SORPRESA!", "pinguinos": "¡PINGÜINOS!",
	"bola": "¡BOLA GIGANTE!", "papanoel": "¡PAPÁ NOEL!", "fuegos": "¡FUEGOS ARTIFICIALES!",
}
const FIRST := 32.0

var main
var wait := FIRST
var on := ""
var stage: Node3D
var queue: Array = []          # se barajan: no se repite ninguno hasta que salen todos
var t := 0.0
var clear_at := Vector3.INF     # centro del escenario: nadie se queda delante de la cámara
var clear_t := 0.0
var shot := {at = Vector3.ZERO, d = 20.0, yaw = 0.0, pitch = 0.5}


func _process(dt: float) -> void:
	t += dt
	if on == "" and not main.cine_on:
		clear_at = Vector3.INF
	if clear_at != Vector3.INF:
		clear_t -= dt
		if clear_t <= 0.0:
			clear_t = 0.4
			_keep_clear()
	if on != "" or not main.started or main.intro < 1.0:
		return
	if not main.fingers.is_empty() or not main.gift.is_empty() or main.party > 0.0 or main.cine_on:
		wait = maxf(wait, 3.0)      # no interrumpe al niño en mitad de algo
		return
	wait -= dt
	if wait <= 0.0:
		start(_choose())


func _choose() -> String:
	if queue.is_empty():
		queue = ["ovni", "globo", "huevo", "pinguinos", "bola", "fuegos"]
		if Toy.xmas:
			queue.append("papanoel")
		queue.shuffle()
	for i in queue.size():
		if not main.night or queue[i] in ["fuegos", "papanoel"]:
			return queue.pop_at(i)
	return "fuegos"


func start(n: String) -> void:
	if on != "":
		return
	on = n
	stage = Node3D.new()
	main.add_child(stage)
	Sfx.ui("fanfare", 0.7)
	main.ui.name_card(TITLES[n], 3.4)
	main.cine(func() -> Dictionary: return shot)
	await call("_e_" + n)
	for c in main.extras:
		if is_instance_valid(c):
			c.queue_free()
	main.extras.clear()
	stage.queue_free()
	main.world.dusk_event = false
	clear_at = Vector3.INF
	main.cine_end()
	on = ""
	wait = randf_range(50.0, 85.0)


# ===================================================================== herramientas

## Repite fn(u) con u de 0 a 1 durante `sec` segundos.
func during(sec: float, fn: Callable) -> void:
	var u := 0.0
	while u < 1.0:
		await get_tree().process_frame
		u = minf(1.0, u + minf(get_process_delta_time(), 0.05) / sec)
		fn.call(u)


func pause(sec: float) -> void:
	await during(sec, func(_u: float) -> void: pass)


func look(at: Vector3, d: float, yaw := 0.0, pitch := 0.5) -> void:
	shot = {at = at, d = d, yaw = yaw, pitch = pitch}


func prop(n: String, at: Vector3, s := 1.0, tint := Color.WHITE) -> Node3D:
	var p := Toy.make(n, tint, s)
	p.position = at
	stage.add_child(p)
	return p


func actor(kind: String, at: Vector3, heading := 0.0) -> Critter:
	var c: Critter = main.make_critter(kind, true)
	c.position = at
	c.heading = heading
	main.extras.append(c)
	return c


func perform(c: Critter, act: String, sec: float) -> void:
	c.act = act
	c.act_len = sec
	c.act_t = sec


## Hueco despejado de la plaza, lo más cerca posible de donde mira el niño.
func place() -> Vector3:
	var best := Vector3(0.2, 0, 6.5)
	var bd := 1.0e9
	for p in [Vector3(0.2, 0, 6.5), Vector3(-2.6, 0, 2.2), Vector3(2.4, 0, 1.6), Vector3(-1.0, 0, 9.0), Vector3(-8.0, 0, 12.5), Vector3(8.6, 0, 1.0), Vector3(-9.5, 0, -8.5), Vector3(9.5, 0, -11.0), Vector3(1.0, 0, -14.0)]:
		var d: float = p.distance_to(main.cam_at)
		if d < bd and (d < 9.0 or bd > 9.0):
			bd = d
			best = p
	return best


func _in_front(c: Critter, at: Vector3) -> bool:
	var d := c.position - at
	return d.z > 0.2 and d.z < 13.0 and absf(d.x) < 3.8


func _step_aside(c: Critter, at: Vector3) -> void:
	c.go(at + Vector3((1.0 if c.position.x >= at.x else -1.0) * randf_range(4.4, 5.2), 0, randf_range(-1.2, 0.8)), 2.4, 0.5)


func _keep_clear() -> void:
	for c: Critter in main.critters:
		if c.mode == Critter.Mode.FREE and not c.busy and not c.asleep and not c.swim and not c.bathing and c.act != "dance" and _in_front(c, clear_at):
			if c.task.get("k", "") != "go" or absf(c.task.to.x - clear_at.x) < 3.8:
				c.stop_all()
				_step_aside(c, clear_at)
				c.face(clear_at).act_for("cheer", 1.2)


## Todos miran; los que están libres se apartan un poco y animan.
func crowd(at: Vector3, r := 3.4) -> void:
	clear_at = at if r > 0.0 else Vector3.INF
	for c: Critter in main.critters:
		if c.free_to_play() or (c.mode == Critter.Mode.FREE and not c.asleep and not c.swim and not c.bathing and c.act in ["", "sniff", "sit"]):
			var d: Vector3 = c.position - at
			d.y = 0
			if d.length() < 11.0:
				c.stop_all()
				if r > 0.0 and _in_front(c, at):       # delante de la cámara taparía: a un lado
					_step_aside(c, at)
				elif d.length() < r:
					c.go(at + (d.normalized() if d.length() > 0.1 else Vector3.BACK) * (r + 0.4), 1.6, 0.4)
				c.face(at).act_for("cheer", randf_range(1.0, 2.0)).act_for("sit", randf_range(1.0, 2.5))


func dance_all(sec: float) -> void:
	for c: Critter in main.critters:
		if c.mode == Critter.Mode.FREE and not c.asleep and not c.swim and not c.bathing:
			c.stop_all()
			c.look_at_camera()
			c.act_for("dance", sec)


# ===================================================================== eventos

## Un ovni simpático sube a un animal con su rayo, le pone un gorro y lo devuelve.
func _e_ovni() -> void:
	var c: Critter = null
	for k in ["cow", "sheep", "pig", "pony", "puppy", "bunny"]:
		for q: Critter in main.critters:
			if q.kind == k and c == null and q.mode == Critter.Mode.FREE and not q.asleep and not q.swim and not q.bathing and main.in_house(q.position) == "":
				c = q
	if c == null:
		return
	c.stop_all()
	c.busy = true
	c.act_for("sit", 6.0)
	var base := c.position
	var up := prop("ufo", base + Vector3(-16, 11, -8), 1.15)
	look(base + Vector3(0, 2.7, 0), 16.5, 0.22, 0.34)
	Sfx.play("ufo", base, 0.9)
	await during(2.4, func(u: float) -> void:
		var e := 1.0 - pow(1.0 - u, 3.0)
		up.position = (base + Vector3(-16, 11, -8)).lerp(base + Vector3(0, 6.2, 0), e) + Vector3(0, sin(u * 9.0) * 0.4 * (1.0 - u), 0)
		up.rotation = Vector3(0, 0.0, -0.45 * (1.0 - e))
		if randf() < 0.4:
			main.fx.glow(up.position, Color("b79cff"), 0.5))
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.65
	cm.bottom_radius = 1.75
	cm.height = 5.9
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 32
	beam.mesh = cm
	var bm := ShaderMaterial.new()
	bm.shader = Shader.new()
	bm.shader.code = "shader_type spatial; render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled; uniform float k = 0.0; void fragment(){ float s = 0.55 + 0.45 * sin(UV.y * 40.0 + TIME * 12.0); float f = pow(abs(dot(NORMAL, VIEW)), 1.5); ALBEDO = mix(vec3(0.35,0.95,0.75), vec3(0.75,0.6,1.0), UV.y) * (0.22 + 0.22 * s) * f * k; }"
	beam.material_override = bm
	beam.position = base + Vector3(0, 2.95, 0)
	stage.add_child(beam)
	Sfx.play("ufo", base, 0.9, 1.25)
	crowd(base, 3.0)
	if c.mode == Critter.Mode.FREE:
		c.grab()
	var mine := func() -> bool: return c.mode == Critter.Mode.HELD and not main.is_held(c)
	await during(3.0, func(u: float) -> void:
		bm.set_shader_parameter("k", minf(1.0, u * 4.0))
		if mine.call():
			c.hold = base + Vector3(sin(u * 12.0) * 0.25, 0.3 + 3.0 * smoothstep(0.0, 1.0, u), 0)
		up.position = base + Vector3(sin(t * 2.0) * 0.15, 6.2 + sin(t * 3.0) * 0.12, 0)
		if randf() < 0.5:
			main.fx.sparkle(base + Vector3(randf_range(-1, 1), randf_range(0, 4), randf_range(-1, 1)), Color("c9ffe8")))
	main.fx.firework(base + Vector3(0, 4.0, 0), Color("9affd8"), 26, 0.55)
	Sfx.play("sparkle", base, 1.0)
	if c.hat == "" or c.festive:
		c.wear(["party", "crown", "bow"].pick_random())
		c.festive = true          # prestado: no ocupa el sitio de un regalo
	c.say(1.0, 1.15)
	look(base + Vector3(0, 3.2, 0), 11.0, -0.2, 0.22)
	await during(1.8, func(u: float) -> void:
		up.position = base + Vector3(sin(t * 2.0) * 0.15, 6.2 + sin(t * 3.0) * 0.12, 0)
		if mine.call():
			c.hold = base + Vector3(sin(u * 9.0) * 0.3, 3.3, 0))
	await during(1.8, func(u: float) -> void:
		up.position = base + Vector3(sin(t * 2.0) * 0.15, 6.2 + sin(t * 3.0) * 0.12, 0)
		if mine.call():
			c.hold = base + Vector3(0, 3.3 - 2.9 * smoothstep(0.0, 1.0, u), 0)
		bm.set_shader_parameter("k", minf(1.0, (1.0 - u) * 3.0)))
	beam.visible = false
	if mine.call():
		c.release(Vector3.ZERO)
		c.act_for("shake", 0.6).act_for("cheer", 1.6)
	look(base + Vector3(0, 3.4, 0), 18.0, 0.1, 0.30)
	Sfx.play("ufo", base, 0.8, 1.5)
	await during(2.2, func(u: float) -> void:
		up.position = base + Vector3(0, 6.2, 0) + Vector3(20, 12, -12) * u * u * u
		up.rotation = Vector3(0, sin(u * 20.0) * 0.3 * (1.0 - u), -0.5 * u)
		main.fx.glow(up.position, Color("ffd86b"), 0.6, 0.7))


## Globo aerostático: aterriza un visitante, reparte merienda y se va.
func _e_globo() -> void:
	var p := place()
	var b := prop("airballoon", p + Vector3(-9, 17, -9), 1.25)
	var who := actor("penguin", b.position)
	who.wear("crown" if not Toy.xmas else "santa")
	perform(who, "wave", 99.0)
	var ride := func() -> void:
		who.position = b.position + b.basis * Vector3(0, 0.62, 0.12)
	crowd(p, 3.2)
	await during(5.0, func(u: float) -> void:
		var e := 1.0 - pow(1.0 - u, 2.2)
		b.position = (p + Vector3(-9, 17, -9)).lerp(p, e) + Vector3(sin(u * 8.0) * 0.6 * (1.0 - u), 0, 0)
		b.rotation = Vector3(0, u * 0.6, sin(t * 1.6) * 0.07)
		ride.call()
		look(b.position + Vector3(0, lerpf(1.5, 3.0, e), 0), lerpf(17.0, 21.0, e), lerpf(-0.5, 0.1, e), lerpf(0.05, 0.32, e)))
	main.fx.dust(p, 1.4)
	Sfx.play("drop", p, 1.0, 0.7)
	who.say(1.0)
	who.emote("heart")
	look(p + Vector3(0, 3.3, 0), 19.0, 0.15, 0.30)
	for i in 6:
		await pause(0.45)
		var a := TAU * i / 6.0 + 0.4
		main.drop_food(main.FOODS.pick_random(), p + Vector3(cos(a) * 1.4, 2.4, sin(a) * 1.4), Vector3(cos(a) * 3.2, 4.2, sin(a) * 3.2))
		who.squash(0.5)
		Sfx.play("pick", p, 0.8, 0.9 + i * 0.08)
	main.fx.confetti(p + Vector3(0, 2.0, 0), 40)
	who.say(1.0, 1.1)
	await pause(1.6)
	Sfx.play("whoosh", p, 1.0, 0.8)
	await during(4.2, func(u: float) -> void:
		b.position = p + Vector3(8.0 * u * u, 18.0 * u * u, -8.0 * u * u)
		b.rotation = Vector3(0, 0.6 + u, sin(t * 1.6) * 0.08)
		ride.call()
		look(b.position * Vector3(0.6, 1, 0.6) + p * Vector3(0.4, 0, 0.4) + Vector3(0, 2.5, 0), 21.0, 0.2, 0.18))


## Cae un huevo gigante, tiembla, se abre... ¡y sale un dinosaurio bailarín!
func _e_huevo() -> void:
	var p := place()
	var e := prop("egg", p + Vector3(0, 14, 0), 1.35)
	var sk := Toy.skeleton(e)
	var base := e.scale
	look(p + Vector3(0, 2.2, 0), 15.0, -0.25, 0.36)
	crowd(p, 3.0)
	Sfx.play("whoosh", p, 1.0, 0.7)
	await during(1.1, func(u: float) -> void:
		e.position.y = 14.0 * (1.0 - u * u))
	Sfx.play("boing", p, 1.0, 0.7)
	main.fx.dust(p, 2.0)
	await during(1.2, func(u: float) -> void:
		var k := exp(-u * 4.0) * cos(u * 22.0) * 0.32
		e.scale = base * Vector3(1.0 + k, 1.0 - k, 1.0 + k)
		e.position.y = absf(sin(u * PI * 2.0)) * 1.1 * (1.0 - u))
	look(p + Vector3(0, 1.7, 0), 9.5, 0.12, 0.30)
	for i in 3:
		Sfx.play("crack", p, 1.0, 0.9 + i * 0.15)
		await during(0.55, func(u: float) -> void:
			e.rotation.z = sin(u * PI * 4.0) * (0.10 + i * 0.05) * (1.0 - u)
			e.position.y = maxf(0.0, sin(u * PI * 2.0)) * 0.12)
		await pause(0.32)
	var d := actor("dino", p, 0.15)
	d.visible = true
	main.fx.confetti(p + Vector3(0, 2.0, 0), 60)
	main.fx.burst(p + Vector3(0, 2.0, 0), "star", 8)
	Sfx.play("fanfare", p, 0.9)
	await during(0.55, func(u: float) -> void:
		var o := 1.0 - pow(1.0 - u, 3.0)
		sk.set_bone_pose_rotation(sk.find_bone("top"), Quaternion.from_euler(Vector3(-2.0 * o, 0, 0)))
		d.position.y = lerpf(-0.9, 0.55, o) + sin(u * PI) * 0.9)
	d.say(1.0)
	d.emote("heart")
	perform(d, "wave", 2.0)
	await pause(1.9)
	await during(0.7, func(u: float) -> void:          # sale de un salto
		d.position = p.lerp(p + Vector3(0.2, 0, 2.6), u) + Vector3(0, 0.55 * (1.0 - u) + sin(u * PI) * 1.6, 0))
	d.squash(1.0)
	main.fx.dust(d.position, 1.2)
	look(p + Vector3(0.2, 1.3, 2.2), 11.0, 0.0, 0.36)
	dance_all(5.6)
	perform(d, "dance", 5.4)
	await during(5.4, func(_u: float) -> void:
		if randf() < 0.06:
			d.emote("note"))
	d.say(1.0, 1.1)
	perform(d, "wave", 1.4)
	await pause(1.4)
	await during(0.8, func(u: float) -> void:          # y vuelve a su huevo
		d.position = (p + Vector3(0.2, 0, 2.6)).lerp(p + Vector3(0, 0.2, 0), u) + Vector3(0, sin(u * PI) * 2.0, 0))
	await during(0.4, func(u: float) -> void:
		d.position.y = 0.2 - 1.2 * u
		sk.set_bone_pose_rotation(sk.find_bone("top"), Quaternion.from_euler(Vector3(-2.0 * (1.0 - u), 0, 0))))
	d.visible = false
	await during(0.6, func(u: float) -> void:
		e.scale = base * Vector3(1.0 + 0.2 * u, 1.0 - 0.25 * u, 1.0 + 0.2 * u)
		e.rotation.z = sin(u * 60.0) * 0.04)
	Sfx.play("whoosh", p, 1.0, 1.2)
	Sfx.play("wee", p, 0.8)
	await during(1.7, func(u: float) -> void:          # despega como un cohete
		e.scale = base * Vector3(0.9, 1.15, 0.9)
		e.position.y = 26.0 * u * u
		look(p + Vector3(0, 2.0 + minf(9.0, e.position.y * 0.55), 0), 17.0, 0.0, 0.14)
		for i in 2:
			main.fx.glow(e.position + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4)), [Color("ffb14a"), Color("ff6f91"), Color("ffe066")].pick_random(), 0.7, 0.8, Vector3(0, -3, 0)))


## Cinco pingüinos cruzan la granja, hacen la ola y se van deslizándose de barriga.
func _e_pinguinos() -> void:
	var p := place()
	var l: Array[Critter] = []
	for i in 5:
		var c := actor("penguin", p + Vector3(-11.0 - i * 1.25, 0, 0.8), PI / 2)
		c.speed = 1.7
		if i == 0:
			c.wear("crown")
		l.append(c)
	crowd(p, 2.8)
	await during(6.4, func(u: float) -> void:
		for i in 5:
			var c := l[i]
			c.position = p + Vector3(lerpf(-11.0, 2.5, u) - i * 1.25, 0, 0.8 + sin(c.position.x * 0.9) * 0.25)
		look(l[2].position + Vector3(0.8, 0.8, 0), lerpf(9.0, 11.5, u), lerpf(0.55, 0.0, u), 0.24)
		if randf() < 0.02:
			l.pick_random().say(0.7))
	for c in l:
		c.speed = 0.0
	await during(0.4, func(u: float) -> void:
		for c in l:
			c.heading = PI / 2 * (1.0 - u))
	look(l[2].position + Vector3(0, 1.0, 0), 15.5, 0.0, 0.26)
	for r in 3:                                         # la ola
		await during(1.15, func(u: float) -> void:
			for i in 5:
				var k := clampf((u * 1.6 - i * 0.15) / 0.5, 0.0, 1.0)
				l[i].position.y = sin(k * PI) * 0.95
				l[i].force = {wing = 1.9 * sin(k * PI), mouth = sin(k * PI)})
		l[r + 1].say(0.8)
		l[r].emote("heart")
	for c in l:
		c.force = {}
		c.position.y = 0.0
	Sfx.play("wee", p, 0.9, 1.2)
	var from := l.map(func(c: Critter) -> Vector3: return c.position)
	await during(3.0, func(u: float) -> void:           # ¡de barriga!
		for i in 5:
			var k := clampf(u * 1.35 - i * 0.07, 0.0, 1.0)
			l[i].heading = lerp_angle(l[i].heading, PI / 2, 0.2)
			l[i].force = {pitch = 1.35 * smoothstep(0.0, 0.12, k), y = sin(clampf(k / 0.14, 0, 1) * PI) * 0.7 + 0.12, wing = 1.3, mouth = 1.0, legs = 1.0}
			l[i].position = from[i] + Vector3(16.0 * k * k, 0, 0)
			if k > 0.1 and randf() < 0.35:
				main.fx.foam(l[i].position + Vector3(-0.5, 0.15, 0))
		look(l[2].position * Vector3(0.7, 0, 0.7) + p * Vector3(0.3, 0, 0.3) + Vector3(0, 0.8, 0), 13.0, -0.35, 0.28))


## Una bola gigante rueda creciendo y al final estalla: dentro había un pollito.
func _e_bola() -> void:
	var p := place()
	var b: Node3D
	if Toy.xmas:
		b = prop("snowball", p)
	else:
		b = Node3D.new()
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		m.mesh = sm
		m.material_override = ShaderMaterial.new()
		m.material_override.shader = load("res://shaders/ball.gdshader")
		b.add_child(m)
		stage.add_child(b)
	crowd(p, 4.0)
	var last := [0.0]
	Sfx.play("whoosh", p, 1.0, 0.5)
	await during(4.6, func(u: float) -> void:
		var r := lerpf(0.55, 2.1, u)
		var x := lerpf(-13.0, 0.0, 1.0 - pow(1.0 - u, 1.6))
		b.position = p + Vector3(x, r + absf(sin(u * 16.0)) * 0.35 * (1.0 - u), 0.4)
		b.basis = Basis.from_scale(Vector3.ONE * r) * Basis(Vector3.FORWARD, x / r * 1.4)
		look(b.position + Vector3(1.2 * (1.0 - u), 0.2, 0), lerpf(9.0, 15.0, u), lerpf(0.6, 0.0, u), 0.26)
		if u - last[0] > 0.035:
			last[0] = u
			main.fx.foam(b.position + Vector3(-r * 0.8, -r * 0.7, 0.4))
		for c: Critter in main.critters:                # todos saltan para apartarse
			if c.mode == Critter.Mode.FREE and not c.asleep and not c.swim and not c.bathing and Vector2(c.position.x - b.position.x, c.position.z - b.position.z).length() < r + 1.4:
				c.stop_all()
				c.position.z += (0.25 if c.position.z >= b.position.z else -0.25)
				c.jump(4.6)
				c.say(0.8, 1.15))
	var c0 := b.position
	var s0 := b.basis
	await during(1.1, func(u: float) -> void:            # tiembla
		b.basis = Basis.from_scale(Vector3.ONE * (1.0 + 0.10 * sin(u * 40.0) * u)) * s0
		if fmod(u, 0.25) < 0.03:
			Sfx.play("crack", p, 0.8, 0.8 + u * 0.5))
	b.visible = false
	Sfx.play("boing", p, 1.0, 0.8)
	Sfx.play("fanfare", p, 0.9)
	main.fx.firework(c0, Color("e6f4ff") if Toy.xmas else Color("ffd34d"), 50, 0.9)
	main.fx.confetti(c0, 60)
	var k := actor("chick", c0, 0.0)
	k.def.scale *= 1.9
	k.wear("santa" if Toy.xmas else "party")
	look(p + Vector3(0, 1.0, 0.4), 8.5, 0.12, 0.30)
	await during(0.9, func(u: float) -> void:
		k.position = Vector3(c0.x, maxf(0.0, c0.y * (1.0 - u) + sin(u * PI) * 2.6), c0.z)
		k.force = {wing = 1.0 + sin(t * 30.0), mouth = 1.0})
	k.force = {}
	k.squash(1.0)
	k.say(1.0)
	k.emote("heart")
	dance_all(3.4)
	perform(k, "dance", 3.4)
	await pause(3.4)
	perform(k, "wave", 1.2)
	await pause(1.2)
	Sfx.play("pop_bubble", k.position, 1.0)
	main.fx.burst(k.position + Vector3(0, 0.8, 0), "star", 6)
	k.visible = false
	await pause(0.7)


## Papá Noel cruza el cielo con sus renos y deja caer regalos en paracaídas.
func _e_papanoel() -> void:
	var p := place()
	var sl := prop("sleigh", p, 1.25)
	var sa := prop("santa", p, 1.15)
	var arm := Toy.skeleton(sa)
	var dr: Array[Critter] = []
	for i in 4:
		var c := actor("deer", p)
		c.speed = 3.2
		dr.append(c)
	var pos := func(s: float) -> Vector3:                # arco por el cielo
		var u := s / 34.0
		return p + Vector3(lerpf(-20.0, 20.0, u), 5.6 + sin(u * PI) * 2.4 + sin(s * 0.5) * 0.4, lerpf(-9.0, -1.0, sin(u * PI)))
	var falling: Array = []
	var bell := [0.0]
	await during(8.0, func(u: float) -> void:
		var s := lerpf(-1.0, 35.0, u)
		var a: Vector3 = pos.call(s)
		var f: Vector3 = (pos.call(s + 0.6) - a).normalized()
		sl.look_at_from_position(a, a + f, Vector3.UP, true)
		sl.scale = Vector3.ONE * 1.25
		sa.global_transform = Transform3D(sl.basis.orthonormalized(), a + Vector3(0, 0.75, 0)).scaled_local(Vector3.ONE * 1.15)
		arm.set_bone_pose_rotation(arm.find_bone("armR"), Quaternion.from_euler(Vector3(0, 0, 0.35 + sin(t * 9.0) * 0.4)))
		for i in 4:
			var q: Vector3 = pos.call(s + 2.7 + (i / 2) * 1.75)
			var side := Vector3(-f.z, 0, f.x).normalized() * (0.55 if i % 2 == 0 else -0.55)
			dr[i].position = q + side + Vector3(0, 0.25 + absf(sin(t * 7.0 + i)) * 0.18, 0)
			dr[i].heading = atan2(f.x, f.z)
			dr[i].force = {pitch = -f.y * 0.8}
		look(a.lerp(p + Vector3(0, 3.4, 0), 0.12) + f * 4.2, 21.5, 0.0, 0.08)
		main.fx.glow(a - f * 1.6 + Vector3(randf_range(-0.4, 0.4), 0.2, randf_range(-0.4, 0.4)), [Color("ffe9a0"), Color("fff6d8"), Color("ff9ac0")].pick_random(), 0.35, 1.4, Vector3(0, -0.4, 0))
		if t - bell[0] > 1.5:
			bell[0] = t
			Sfx.play("jingle", a, 0.9)
		if falling.size() < 4 and u > 0.30 + falling.size() * 0.12:
			Sfx.play("hoho" if falling.size() % 2 == 0 else "sparkle", a, 1.0)
			var g := Node3D.new()
			stage.add_child(g)
			var bx := Toy.make("gift", [Color.WHITE, Color("ffb0b8"), Color("c8ffb0"), Color("fff0a0")][falling.size()], 0.95)
			g.add_child(bx)
			var bl := Toy.make("balloon", Fx.RAINBOW[falling.size()], 1.0)
			bl.position.y = 1.7
			g.add_child(bl)
			g.position = a
			var an := TAU * falling.size() / 4.0 + 0.6
			falling.append({g = g, bx = bx, bl = bl, from = a, to = p + Vector3(cos(an) * 2.0, 0, sin(an) * 1.6 + 0.6), k = 0.0})
		_fall(falling))
	sl.visible = false
	sa.visible = false
	for c in dr:
		c.visible = false
	look(p + Vector3(0, 1.8, 0.6), 12.5, 0.1, 0.36)
	crowd(p, 3.4)
	await during(3.4, func(_u: float) -> void: _fall(falling))
	for q in falling:
		var sk := Toy.skeleton(q.bx)
		Sfx.play("sparkle", q.to, 1.0)
		main.fx.confetti(q.to + Vector3(0, 0.8, 0), 22)
		main.fx.burst(q.to + Vector3(0, 0.8, 0), "star", 3)
		main.drop_food("cookie", q.to + Vector3(0, 1.1, 0), Vector3(randf_range(-2, 2), 4.0, randf_range(-1, 2.4)))
		await during(0.45, func(u: float) -> void:
			sk.set_bone_pose_rotation(sk.find_bone("lid"), Quaternion.from_euler(Vector3(-2.0 * u, 0, 0)))
			q.bl.position.y += 0.16)
	dance_all(3.0)
	await during(2.6, func(u: float) -> void:
		for q in falling:
			q.bl.position.y += 0.14
			q.bx.scale = Vector3.ONE * 0.95 * (1.0 - smoothstep(0.75, 1.0, u) * 0.99))


func _fall(list: Array) -> void:
	for q in list:
		q.k = minf(1.0, q.k + minf(get_process_delta_time(), 0.05) / 4.2)
		q.g.position = q.from.lerp(q.to, q.k) + Vector3(sin(t * 1.6 + q.to.x) * 0.5 * (1.0 - q.k), 0, 0)
		q.g.rotation.z = sin(t * 2.0 + q.to.x) * 0.16 * (1.0 - q.k)
		if q.k >= 1.0 and not q.has("hit"):
			q.hit = true
			main.fx.dust(q.to, 1.0)
			Sfx.play("drop", q.to, 0.8)


## Anochece un momento y el cielo se llena de fuegos artificiales suaves.
func _e_fuegos() -> void:
	var p := place()
	main.world.dusk_event = true
	look(p + Vector3(0, 5.0, -5.0), 21.0, 0.0, 0.02)
	crowd(p + Vector3(0, 0, -9), 0.0)
	await pause(1.6)
	var pal := [Color("ff5c86"), Color("ffd34d"), Color("5fc8ff"), Color("8dff9a"), Color("c79bff"), Color("ff9a4d")]
	for i in 11:
		var from := p + Vector3(randf_range(-4.5, 4.5), 0.5, -11.0 + randf_range(-3, 2))
		var to := from + Vector3(randf_range(-1.5, 1.5), randf_range(8.0, 12.5), 0)
		var col: Color = pal[i % 6]
		if i % 3 == 0:
			Sfx.play("whoosh", from, 0.6, 1.3)
		await during(0.62, func(u: float) -> void:
			main.fx.glow(from.lerp(to, 1.0 - pow(1.0 - u, 2.0)), Color("ffe9b0"), 0.38, 0.5, Vector3(0, -1, 0)))
		main.fx.firework(to, col, 46, randf_range(0.85, 1.25))
		Sfx.play("firework", to, 0.9, randf_range(0.85, 1.2))
		if i % 4 == 1:
			main.critters.pick_random().emote("star")
	var c := p + Vector3(0, 9.5, -11.0)
	for i in 3:
		main.fx.firework(c + Vector3((i - 1) * 4.2, (i % 2) * 1.6, 0), pal[i * 2], 50, 1.35)
	Sfx.play("firework", c, 1.0, 0.9)
	Sfx.ui("fanfare", 0.7)
	for q: Critter in main.critters:
		if q.free_to_play():
			q.act_for("cheer", 2.0)
	await pause(2.6)
