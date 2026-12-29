class_name Fx
extends Node3D
## Corazones, estrellas, notas, confeti, gotas, burbujas... Todo con vida corta y reciclado al acabar.

var main
var items: Array = []     # {n, v, life, max, grav, spin, s, wob}
var bubbles: Array = []
var bubble_mat: ShaderMaterial
var bubble_mesh: SphereMesh
var dot: SphereMesh
var dots := {}
const RAINBOW := [Color("ff6f91"), Color("ffb14a"), Color("ffe066"), Color("7ddc7a"), Color("6fc3ff"), Color("b79cf5")]


func _ready() -> void:
	bubble_mat = ShaderMaterial.new()
	bubble_mat.shader = load("res://shaders/bubble.gdshader")
	bubble_mesh = SphereMesh.new()
	bubble_mesh.radius = 0.5
	bubble_mesh.height = 1.0
	bubble_mesh.radial_segments = 24
	bubble_mesh.rings = 14
	dot = SphereMesh.new()
	dot.radius = 0.5
	dot.height = 1.0
	dot.radial_segments = 10
	dot.rings = 6


func _spawn(n: Node3D, at: Vector3, v: Vector3, life: float, s: float, grav := 0.0, spin := 0.0) -> void:
	if items.size() > 260:
		n.queue_free()
		return
	add_child(n)
	n.position = at
	n.scale = Vector3.ONE * 0.01
	items.append({n = n, v = v, life = life, max = life, grav = grav, spin = spin, s = s, wob = randf() * TAU})


func _dot(c: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = dot
	if not dots.has(c):
		var sm := StandardMaterial3D.new()
		sm.albedo_color = c
		sm.roughness = 0.4
		sm.emission_enabled = true
		sm.emission = c * 0.35
		dots[c] = sm
	m.material_override = dots[c]
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func _toy(n: String, tint := Color.WHITE) -> Node3D:
	var t := Toy.make(n, tint)
	for mi: MeshInstance3D in t.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return t


## Icono que sube desde la cabeza de un animal.
func emote(who: Node3D, what: String) -> void:
	var at: Vector3 = who.top()
	match what:
		"heart": _spawn(_toy("heart"), at, Vector3(randf_range(-0.3, 0.3), 1.5, 0), 1.3, 1.0)
		"note": _spawn(_toy("note", RAINBOW.pick_random()), at, Vector3(randf_range(-0.6, 0.6), 1.5, 0), 1.4, 1.1)
		"star": _spawn(_toy("star"), at, Vector3(randf_range(-0.4, 0.4), 1.5, 0), 1.2, 0.8)
		"zzz":
			var l := Label3D.new()
			l.text = "Z"
			l.font = load("res://fonts/Fredoka.ttf")
			l.font_size = 120
			l.outline_size = 34
			l.modulate = Color("8fb4ff")
			l.outline_modulate = Color.WHITE
			l.pixel_size = 0.0055
			_spawn(l, at, Vector3(0.25, 0.65, 0), 2.4, 1.0)


func burst(at: Vector3, what: String, n: int) -> void:
	for i in n:
		var a := TAU * i / n + randf() * 0.5
		var v := Vector3(cos(a) * randf_range(1.2, 2.6), randf_range(2.6, 4.6), sin(a) * randf_range(1.2, 2.6))
		var node: Node3D = _toy(what, RAINBOW.pick_random() if what == "note" else Color.WHITE)
		_spawn(node, at, v, randf_range(0.9, 1.3), randf_range(0.45, 0.8), 6.0, randf_range(-3, 3))


func confetti(at: Vector3, n := 46) -> void:
	for i in n:
		var a := randf() * TAU
		var r := randf_range(0.5, 4.2)
		var d := _dot(RAINBOW[i % 6])
		_spawn(d, at, Vector3(cos(a) * r, randf_range(3.5, 8.5), sin(a) * r), randf_range(1.3, 2.2), randf_range(0.10, 0.20), 9.0)


func drops(at: Vector3, n: int, muddy := false) -> void:
	for i in n:
		var a := randf() * TAU
		_spawn(_dot(Color("7a4a28") if muddy else Color("a8e4ff")), at, Vector3(cos(a) * randf_range(1, 2.6), randf_range(1.6, 4.2), sin(a) * randf_range(1, 2.6)), 0.7, randf_range(0.10, 0.20), 12.0)


func dust(at: Vector3, k: float) -> void:
	for i in 7:
		var a := TAU * i / 7.0 + randf() * 0.4
		_spawn(_dot(Color("fff1d6")), at + Vector3(cos(a) * 0.3, 0.12, sin(a) * 0.3), Vector3(cos(a) * 1.5, 0.5, sin(a) * 1.5) * k, 0.5, 0.30 * k + 0.1)


func shower(at: Vector3) -> void:
	_spawn(_dot(Color("bfeaff")), at, Vector3(randf_range(-0.5, 0.5), -3.0, randf_range(-0.5, 0.5)), 0.55, 0.10, 9.0)


func foam(at: Vector3) -> void:
	_spawn(_dot(Color.WHITE), at, Vector3(randf_range(-0.5, 0.5), randf_range(0.5, 1.3), randf_range(-0.5, 0.5)), 1.3, randf_range(0.16, 0.34), 0.6)


## Explosión de fuegos artificiales: esfera de chispas que cae despacio.
func firework(at: Vector3, col: Color, n := 44, k := 1.0) -> void:
	for i in n:
		var y := 1.0 - 2.0 * (i + 0.5) / n
		var r := sqrt(1.0 - y * y)
		var a := i * 2.39996
		var v := Vector3(cos(a) * r, y, sin(a) * r) * randf_range(4.6, 5.8) * k
		_spawn(_spark(col if i % 4 else Color.WHITE), at, v, randf_range(1.2, 1.8), randf_range(0.28, 0.42) * k, 2.6)
		items.back().drag = 1.9


var sparks := {}

func _spark(c: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if not sparks.has("q"):
		var q := QuadMesh.new()
		q.size = Vector2.ONE * 1.6
		sparks.q = q
	m.mesh = sparks.q
	if not sparks.has(c):
		var sm := ShaderMaterial.new()
		sm.shader = Shader.new()
		sm.shader.code = "shader_type spatial; render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled; uniform vec4 c : source_color; void fragment(){ float d=length(UV*2.0-1.0); float a=pow(max(0.0,1.0-d),2.0); ALBEDO=c.rgb*a*1.5+vec3(pow(max(0.0,1.0-d*2.2),2.0)); }"
		sm.set_shader_parameter("c", c)
		sparks[c] = sm
	m.material_override = sparks[c]
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func glow(at: Vector3, col: Color, s := 0.4, life := 0.8, v := Vector3.ZERO) -> void:
	_spawn(_spark(col), at, v, life, s)


func sparkle(at: Vector3, c := Color("fff3a8")) -> void:
	_spawn(_dot(c), at + Vector3(randf_range(-0.3, 0.3), 0.15, randf_range(-0.3, 0.3)), Vector3(randf_range(-0.6, 0.6), randf_range(1.0, 2.2), randf_range(-0.6, 0.6)), 0.7, 0.13, 1.5)


# --------------------------------------------------------------- burbujas (se explotan con el dedo)

func blow(n: int, from: Vector3) -> void:
	for i in n:
		if bubbles.size() > 26:
			return
		var b := MeshInstance3D.new()
		b.mesh = bubble_mesh
		b.material_override = bubble_mat
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)
		b.position = from + Vector3(randf_range(-4.6, 4.6), randf_range(-0.6, 0.6), randf_range(-3.0, 3.0))
		b.scale = Vector3.ONE * 0.01
		bubbles.append({n = b, s = randf_range(0.75, 1.45), t = -i * 0.10, w = randf() * TAU, life = randf_range(9.0, 14.0), top = randf_range(2.2, 4.4)})


func pop(b: Dictionary) -> void:
	bubbles.erase(b)
	Sfx.play("pop_bubble", b.n.position, 1.0, 1.7 - b.s * 0.55)
	for i in 9:
		var a := TAU * i / 9.0
		_spawn(_dot(RAINBOW[i % 6]), b.n.position, (main.camera.global_basis.x * cos(a) + main.camera.global_basis.y * sin(a)) * 2.6, 0.42, 0.13, 2.0)
	b.n.queue_free()


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	if main.camera == null:
		return
	var cam: Camera3D = main.camera
	for i in range(items.size() - 1, -1, -1):
		var e: Dictionary = items[i]
		e.life -= dt
		if e.life <= 0.0:
			e.n.queue_free()
			items.remove_at(i)
			continue
		e.v.y -= e.grav * dt
		if e.has("drag"):
			e.v *= exp(-e.drag * dt)
		e.n.position += e.v * dt
		if e.n.position.y < 0.06 and e.grav > 0.0:
			e.n.position.y = 0.06
			e.v *= 0.4
		var u: float = 1.0 - e.life / e.max
		var s: float = e.s * minf(1.0, u * 7.0) * (1.0 + 0.35 * maxf(0.0, 1.0 - u * 7.0)) * smoothstep(0.0, 0.22, 1.0 - u)
		e.n.global_basis = (cam.global_basis * Basis(Vector3(0, 0, 1), sin(e.wob + u * 7.0) * 0.25 + e.spin * u)).scaled_local(Vector3.ONE * maxf(s, 0.001))
	for i in range(bubbles.size() - 1, -1, -1):
		var b: Dictionary = bubbles[i]
		b.t += dt
		if b.t < 0.0:
			continue
		var k := minf(1.0, b.t * 2.2)
		b.n.scale = Vector3.ONE * b.s * (k * (1.0 + 0.25 * sin(k * PI))) * (1.0 + 0.03 * sin(b.t * 5.0 + b.w))
		b.n.position.y = lerpf(b.n.position.y, b.top + sin(b.t * 0.9 + b.w) * 0.35, dt * 0.55)
		b.n.position.x += sin(b.t * 0.7 + b.w) * 0.35 * dt
		b.n.position.z += cos(b.t * 0.6 + b.w) * 0.25 * dt
		if b.t > b.life:
			pop(b)
