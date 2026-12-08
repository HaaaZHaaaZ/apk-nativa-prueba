extends Node3D
## Cerdito Juguetón 3D: corral con luces y sombras reales, cámara orbital,
## comida que cae, barro, bebedero y UI grande para peques.

const HX := 6.0
const HZ := 4.5
const MUD := Vector3(-3.0, 0, 1.6)
const MUD_R := Vector2(1.9, 1.35)
const TROUGH := Vector3(4.0, 0, 3.4)
const TROUGH_HALF := Vector2(1.0, 0.32)
const HUT := Vector3(-4.3, 0, -3.0)
const HUT_HALF := Vector2(1.1, 0.85)
const FOOD_VALUES := [20, 15, 25]
const FOOD_NAMES := ["manzana", "zanahoria", "maíz"]
const FOOD_EMOJI := ["🍎", "🥕", "🌽"]

var pig: Node3D                 # mamá cerdita
var babies: Array[Node3D] = []  # cerditos bebé
var pigs: Array[Node3D] = []    # todos
var ball: Node3D
var ball_vel := Vector3.ZERO
var obstacles := [[TROUGH, TROUGH_HALF], [HUT, HUT_HALF]]
var camera: Camera3D
var cam_target := Vector3(0, 0.4, 0)
var yaw := PI / 2 + 0.3
var pitch := 0.92
var cam_dist := 12.8
var yaw_vel := 0.0

var foods: Array[Node3D] = []
var food_vel := {}
var particles: Array = []   # [node, vel, life, max_life, gravity]
var butterfly: Node3D
var butterfly_wings: Array[Node3D] = []
var mud_bubbles: Array[Node3D] = []
var water_mat: StandardMaterial3D
var t := 0.0

# sonido
var sfx := {}
var players3d: Array[AudioStreamPlayer3D] = []
var player_ui: AudioStreamPlayer
var next_player := 0

# gestos
var touches := {}
var touch_start := Vector2.ZERO
var touch_time := 0.0
var dragging := false
var pinch_dist := 0.0

# marcador
var stars := 0
var oinks := 0
var comidas := 0
var juegos := 0
var belly := 45.0
var stars_label: Label
var status_label: Label
var stats_label: Label
var belly_bar: ProgressBar
var hunger_timer := 0.0

# modo captura (solo para pruebas en el servidor)
var shot_path := ""
var shot_frames := 0
var demo := false
var closeup := false


func _ready() -> void:
	randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a == "--demo":
			demo = true
		elif a == "--selftest":
			_selftest.call_deferred()
		elif a == "--closeup":
			demo = true
			closeup = true
	if "--icon" in OS.get_cmdline_user_args() or "--icon-fg" in OS.get_cmdline_user_args():
		_icon_mode("--icon-fg" in OS.get_cmdline_user_args())
		return
	_load_sounds()
	_build_environment()
	_build_ground()
	_build_fence()
	_build_trough()
	_build_decor()
	_build_butterfly()
	_build_hut()
	_build_ball()
	pig = _new_pig(false, 0)
	pig.position = Vector3(0.5, 0, -0.5)
	for i in 3:
		var b := _new_pig(true, i)
		b.mom = pig
		b.position = pig.position + Vector3(randf_range(-2.0, 2.0), 0, randf_range(-2.0, 2.0))
		babies.append(b)
	_build_camera()
	_build_ui()
	_update_ui()
	if demo:
		pig.position = Vector3(0.6, 0, -0.4)
		pig.heading = -2.4
		pig.bow.visible = true
		var spots := [Vector3(2.0, 0, 0.6), Vector3(-1.0, 0, 1.2), Vector3(1.6, 0, -2.0)]
		for i in babies.size():
			babies[i].position = spots[i]
			babies[i].heading = -1.5 + i
		for p in pigs:
			p.has_target = false
			p.idle_timer = 99.0
		babies[1].start_action("belly", 99.0)
		drop_food(0)
		drop_food(2)
		for f in foods:
			f.position = Vector3(-0.6 + foods.find(f) * 1.4, 0, 2.4)


## Render del icono de la app: solo la cerdita de frente, fondo transparente.
func _new_pig(baby: bool, variant: int) -> Node3D:
	var p: Node3D = preload("res://pig.gd").new()
	p.main = self
	p.is_baby = baby
	p.variant = variant
	add_child(p)
	p.message.connect(_say)
	pigs.append(p)
	return p


func _icon_mode(foreground: bool) -> void:
	get_viewport().transparent_bg = foreground
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR if foreground else Environment.BG_COLOR
	env.background_color = Color(1.0, 0.86, 0.91)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 0.9, 0.95)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-35), deg_to_rad(25), 0)
	sun.light_energy = 0.9
	add_child(sun)
	pig = preload("res://pig.gd").new()
	pig.main = self
	add_child(pig)
	pig.set_process(false)
	pig.bow.visible = true
	camera = Camera3D.new()
	camera.fov = 30
	add_child(camera)
	camera.position = Vector3(0.9, 1.45, 3.4).normalized() * (6.2 if foreground else 4.6) + Vector3(0, 0.5, 0)
	camera.look_at(Vector3(0.05, 0.85, 0.35), Vector3.UP)
	shot_frames = 80


## Prueba automática (solo servidor): toca, alimenta, gira, explota un globo y sale.
func _selftest() -> void:
	await get_tree().create_timer(0.5).timeout
	_tap(camera.unproject_position(pig.global_position + Vector3(0, 0.8, 0)))
	_on_feed(0)
	_on_feed(1)
	_on_feed(2)
	await get_tree().create_timer(1.0).timeout
	_on_spin()
	_tap(camera.unproject_position(babies[0].global_position + Vector3(0, 0.5, 0)))
	var balloon: Button = find_children("*", "Button", true, false)[0]
	balloon.pressed.emit()
	_tap(camera.unproject_position(MUD))
	await get_tree().create_timer(25.0).timeout
	var acts := []
	for p in pigs:
		acts.append("%s(%.1f,%.1f)%s" % ["bebé" if p.is_baby else "mamá", p.position.x, p.position.z, p.action])
	print("SELFTEST comidas=%d estrellas=%d juegos=%d oinks=%d barro=%.2f lazo=%s pelota=(%.1f,%.1f) %s" % [comidas, stars, juegos, oinks, pig.muddy, pig.bow.visible, ball.position.x, ball.position.z, acts])
	get_tree().quit()


# ===================================================================== sonido

func _load_sounds() -> void:
	var names := {
		"oink": ["oink_1", "oink_2", "oink_3"], "snort": ["snort"], "squeal": ["squeal"],
		"munch": ["munch"], "splash": ["splash"], "happy": ["happy"], "pop": ["pop"], "drink": ["drink"],
	}
	for k in names:
		var arr: Array = []
		for n in names[k]:
			arr.append(load("res://sounds/%s.wav" % n))
		sfx[k] = arr
	for i in 8:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 16.0
		p.max_db = 3.0
		add_child(p)
		players3d.append(p)
	player_ui = AudioStreamPlayer.new()
	add_child(player_ui)


## Sonido posicional: se oye por el lado del corral donde está la cerdita.
func play_sfx(name: String, pos: Vector3, delay := 0.0, volume := 1.0, pitch := 1.0) -> void:
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(play_sfx.bind(name, pos, 0.0, volume, pitch))
		return
	var list: Array = sfx.get(name, [])
	if list.is_empty():
		return
	var p := players3d[next_player]
	next_player = (next_player + 1) % players3d.size()
	p.stream = list.pick_random()
	p.global_position = pos + Vector3(0, 0.8, 0)
	p.volume_db = linear_to_db(volume)
	p.pitch_scale = pitch * (randf_range(0.93, 1.12) if name in ["oink", "snort"] else 1.0)
	p.play()


func play_ui(name: String) -> void:
	var list: Array = sfx.get(name, [])
	if list.is_empty():
		return
	player_ui.stream = list.pick_random()
	player_ui.play()


# ===================================================================== mundo

func _mat(c: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _noise_mat(c1: Color, c2: Color, scale_uv: float, freq := 0.05, rough := 0.95) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = freq
	noise.fractal_octaves = 4
	var grad := Gradient.new()
	grad.set_color(0, c1)
	grad.set_color(1, c2)
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = grad
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_scale = Vector3(scale_uv, scale_uv, 1)
	m.roughness = rough
	return m


func _add(mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	(parent if parent != null else self).add_child(mi)
	return mi


func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _sphere(r: float, segs := 16) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = maxi(4, segs / 2)
	return s


func _cyl(rt: float, rb: float, h: float, segs := 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = segs
	return c


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.6, 0.95)
	sky_mat.sky_horizon_color = Color(0.75, 0.88, 1.0)
	sky_mat.ground_horizon_color = Color(0.6, 0.75, 0.5)
	sky_mat.ground_bottom_color = Color(0.3, 0.45, 0.25)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.38
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color(0.8, 0.9, 1.0)
	env.fog_density = 0.0025
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-52), deg_to_rad(-35), 0)
	sun.light_energy = 0.95
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 45.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)


func _build_ground() -> void:
	var grass := PlaneMesh.new()
	grass.size = Vector2(80, 80)
	_add(grass, _noise_mat(Color(0.3, 0.52, 0.2), Color(0.44, 0.66, 0.27), 20.0, 0.08), Vector3.ZERO)

	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(HX * 2, HZ * 2)
	_add(floor_mesh, _noise_mat(Color(0.72, 0.56, 0.36), Color(0.86, 0.72, 0.5), 3.0, 0.06), Vector3(0, 0.01, 0))

	# paja suelta (multimesh: muchas briznas, un solo dibujo)
	var straw := MultiMesh.new()
	straw.transform_format = MultiMesh.TRANSFORM_3D
	straw.mesh = _box(0.025, 0.012, 0.26)
	straw.instance_count = 420
	for i in straw.instance_count:
		var b := Basis(Vector3.UP, randf() * TAU)
		straw.set_instance_transform(i, Transform3D(b, Vector3(randf_range(-HX + 0.2, HX - 0.2), 0.02, randf_range(-HZ + 0.2, HZ - 0.2))))
	var smi := MultiMeshInstance3D.new()
	smi.multimesh = straw
	smi.material_override = _mat(Color(0.98, 0.86, 0.45), 0.9)
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smi)

	# charco de barro: brillante (mojado) con borde más claro
	var mud := _cyl(1.0, 1.0, 0.04, 40)
	var mud_mat := _mat(Color(0.36, 0.2, 0.09), 0.25)
	mud_mat.metallic_specular = 0.35
	_add(_cyl(1.0, 1.0, 0.03, 40), _mat(Color(0.5, 0.36, 0.24), 0.6), MUD + Vector3(0, 0.012, 0), Vector3.ZERO, Vector3(MUD_R.x * 1.12, 1, MUD_R.y * 1.15))
	_add(mud, mud_mat, MUD + Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(MUD_R.x, 1, MUD_R.y))
	var bubble_mat := _mat(Color(0.45, 0.32, 0.22), 0.1)
	for i in 6:
		var b := _add(_sphere(0.07, 10), bubble_mat, MUD + Vector3(randf_range(-1.1, 1.1), 0.03, randf_range(-0.7, 0.7)))
		mud_bubbles.append(b)


func _build_fence() -> void:
	var wood := _noise_mat(Color(0.55, 0.34, 0.18), Color(0.7, 0.47, 0.27), 1.0, 0.3, 0.9)
	var post := _box(0.2, 1.1, 0.2)
	var cap := _cyl(0.0, 0.15, 0.14, 4)
	var nx := 10
	var nz := 8
	var spots: Array[Vector3] = []
	for i in nx + 1:
		var x := -HX + i * (2 * HX / nx)
		spots.append(Vector3(x, 0, -HZ))
		spots.append(Vector3(x, 0, HZ))
	for j in range(1, nz):
		var z := -HZ + j * (2 * HZ / nz)
		spots.append(Vector3(-HX, 0, z))
		spots.append(Vector3(HX, 0, z))
	for s in spots:
		_add(post, wood, s + Vector3(0, 0.55, 0))
		_add(cap, wood, s + Vector3(0, 1.17, 0), Vector3(0, PI / 4, 0))
	for y in [0.42, 0.82]:
		_add(_box(HX * 2, 0.13, 0.07), wood, Vector3(0, y, -HZ))
		_add(_box(HX * 2, 0.13, 0.07), wood, Vector3(0, y, HZ))
		_add(_box(0.07, 0.13, HZ * 2), wood, Vector3(-HX, y, 0))
		_add(_box(0.07, 0.13, HZ * 2), wood, Vector3(HX, y, 0))


func _build_trough() -> void:
	var wood := _mat(Color(0.45, 0.28, 0.15), 0.85)
	var w := 0.09
	var h := 0.45
	var hx := TROUGH_HALF.x
	var hz := TROUGH_HALF.y
	_add(_box(hx * 2, h, w), wood, TROUGH + Vector3(0, h / 2, -hz))
	_add(_box(hx * 2, h, w), wood, TROUGH + Vector3(0, h / 2, hz))
	_add(_box(w, h, hz * 2), wood, TROUGH + Vector3(-hx, h / 2, 0))
	_add(_box(w, h, hz * 2), wood, TROUGH + Vector3(hx, h / 2, 0))
	_add(_box(hx * 2, 0.06, hz * 2), wood, TROUGH + Vector3(0, 0.05, 0))
	water_mat = _mat(Color(0.3, 0.7, 0.95, 0.85), 0.05)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.metallic_specular = 1.0
	var water := _add(_box(hx * 2 - w, 0.02, hz * 2 - w), water_mat, TROUGH + Vector3(0, h - 0.1, 0))
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_decor() -> void:
	var trunk := _mat(Color(0.45, 0.3, 0.18), 0.9)
	var leaves := [_mat(Color(0.25, 0.55, 0.2), 0.8), _mat(Color(0.32, 0.62, 0.24), 0.8), _mat(Color(0.2, 0.48, 0.2), 0.8)]
	# árboles redonditos alrededor
	var tree_spots := [Vector3(-9.5, 0, -7.0), Vector3(-10.5, 0, 1.0), Vector3(9.8, 0, -6.0), Vector3(10.2, 0, 3.6),
		Vector3(-7.0, 0, 8.0), Vector3(4.5, 0, 8.6), Vector3(0.5, 0, -8.6), Vector3(-13.0, 0, -3.5), Vector3(13.0, 0, -0.5),
		Vector3(-4.0, 0, -9.5), Vector3(8.0, 0, 8.5), Vector3(-12.0, 0, 6.0)]
	for p in tree_spots:
		var s := randf_range(0.85, 1.25)
		_add(_cyl(0.16 * s, 0.24 * s, 1.6 * s), trunk, p + Vector3(0, 0.8 * s, 0))
		_add(_sphere(1.0 * s), leaves.pick_random(), p + Vector3(0, 2.1 * s, 0))
		_add(_sphere(0.75 * s), leaves.pick_random(), p + Vector3(0.55 * s, 1.75 * s, 0.25 * s))
		_add(_sphere(0.7 * s), leaves.pick_random(), p + Vector3(-0.5 * s, 1.85 * s, -0.3 * s))
	# arbustos
	for i in 16:
		var a := randf() * TAU
		var r := randf_range(7.5, 11.0)
		_add(_sphere(randf_range(0.35, 0.6)), leaves.pick_random(), Vector3(cos(a) * r * 1.2, 0.2, sin(a) * r), Vector3.ZERO, Vector3(1, 0.7, 1))
	# flores (multimesh con colores)
	var fm := MultiMesh.new()
	fm.transform_format = MultiMesh.TRANSFORM_3D
	fm.use_colors = true
	fm.mesh = _sphere(0.07, 8)
	fm.instance_count = 260
	var cols := [Color(1, 0.92, 0.25), Color(1, 1, 1), Color(1, 0.6, 0.75), Color(0.8, 0.6, 1.0), Color(1, 0.5, 0.3)]
	for i in fm.instance_count:
		var p := Vector3.ZERO
		while true:
			p = Vector3(randf_range(-15, 15), 0.07, randf_range(-12, 12))
			if absf(p.x) > HX + 0.5 or absf(p.z) > HZ + 0.5:
				break
		fm.set_instance_transform(i, Transform3D(Basis(), p))
		fm.set_instance_color(i, cols[i % cols.size()])
	var fmi := MultiMeshInstance3D.new()
	fmi.multimesh = fm
	var fmat := _mat(Color.WHITE, 0.7)
	fmat.vertex_color_use_as_albedo = true
	fmi.material_override = fmat
	fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fmi)
	# fardos de paja
	var hay := _noise_mat(Color(0.9, 0.75, 0.35), Color(0.98, 0.86, 0.5), 2.0, 0.2, 0.95)
	for p in [Vector3(-HX - 1.2, 0.4, 2.0), Vector3(-HX - 1.1, 0.4, 3.0), Vector3(-HX - 1.15, 1.1, 2.5)]:
		_add(_cyl(0.42, 0.42, 0.9, 20), hay, p, Vector3(PI / 2, 0, 0))
	# granero
	var barn := Node3D.new()
	barn.position = Vector3(-HX - 4.6, 0, -1.5)
	barn.rotation.y = PI / 2 + 0.35
	add_child(barn)
	var red := _mat(Color(0.75, 0.18, 0.15), 0.8)
	var white := _mat(Color(0.97, 0.95, 0.9), 0.8)
	_add(_box(2.6, 1.8, 2.2), red, Vector3(0, 0.9, 0), Vector3.ZERO, Vector3.ONE, barn)
	var roof := PrismMesh.new()
	roof.size = Vector3(2.9, 1.0, 2.5)
	_add(roof, _mat(Color(0.45, 0.25, 0.2), 0.8), Vector3(0, 2.3, 0), Vector3.ZERO, Vector3.ONE, barn)
	_add(_box(1.0, 1.2, 0.05), white, Vector3(0, 0.6, 1.11), Vector3.ZERO, Vector3.ONE, barn)
	_add(_box(0.9, 1.1, 0.06), _mat(Color(0.6, 0.12, 0.1), 0.8), Vector3(0, 0.58, 1.12), Vector3.ZERO, Vector3.ONE, barn)


## Casita de madera dentro del corral (techo a dos aguas, abierta por delante).
func _build_hut() -> void:
	var hut := Node3D.new()
	hut.position = HUT
	add_child(hut)
	var wood := _noise_mat(Color(0.62, 0.4, 0.22), Color(0.75, 0.52, 0.3), 1.5, 0.25, 0.9)
	var hx := HUT_HALF.x
	var hz := HUT_HALF.y
	_add(_box(hx * 2, 1.2, 0.1), wood, Vector3(0, 0.6, -hz), Vector3.ZERO, Vector3.ONE, hut)
	_add(_box(0.1, 1.2, hz * 2), wood, Vector3(-hx, 0.6, 0), Vector3.ZERO, Vector3.ONE, hut)
	_add(_box(0.1, 1.2, hz * 2), wood, Vector3(hx, 0.6, 0), Vector3.ZERO, Vector3.ONE, hut)
	_add(_box(hx * 0.6, 1.2, 0.1), wood, Vector3(-hx * 0.7, 0.6, hz), Vector3.ZERO, Vector3.ONE, hut)
	_add(_box(hx * 0.6, 1.2, 0.1), wood, Vector3(hx * 0.7, 0.6, hz), Vector3.ZERO, Vector3.ONE, hut)
	var roof := PrismMesh.new()
	roof.size = Vector3(hx * 2 + 0.5, 0.8, hz * 2 + 0.5)
	_add(roof, _mat(Color(0.8, 0.3, 0.25), 0.8), Vector3(0, 1.6, 0), Vector3.ZERO, Vector3.ONE, hut)
	# paja dentro
	_add(_cyl(1.0, 1.0, 0.08, 20), _noise_mat(Color(0.95, 0.8, 0.4), Color(1.0, 0.9, 0.55), 2.0, 0.3), Vector3(0, 0.04, 0), Vector3.ZERO, Vector3(hx * 0.9, 1, hz * 0.9), hut)
	# cartelito con corazón
	var sign_mat := _mat(Color(1, 0.95, 0.85), 0.8)
	_add(_box(0.6, 0.35, 0.05), sign_mat, Vector3(0, 1.5, hz + 0.28), Vector3.ZERO, Vector3.ONE, hut)
	var h := _heart(Color(1, 0.3, 0.5))
	h.position = Vector3(0, 1.5, hz + 0.32)
	h.scale = Vector3.ONE * 0.9
	hut.add_child(h)


## Pelota de colores que los cerditos empujan con el hocico.
func _build_ball() -> void:
	ball = Node3D.new()
	ball.position = Vector3(1.5, 0.32, 1.5)
	add_child(ball)
	_add(_sphere(0.32, 24), _mat(Color(0.95, 0.2, 0.25), 0.35), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, ball)
	var band := TorusMesh.new()
	band.inner_radius = 0.29
	band.outer_radius = 0.35
	_add(band, _mat(Color(1, 0.85, 0.15), 0.4), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, ball)
	_add(band, _mat(Color(0.2, 0.55, 0.95), 0.4), Vector3.ZERO, Vector3(PI / 2, 0, 0), Vector3.ONE, ball)
	_add(band, _mat(Color.WHITE, 0.4), Vector3.ZERO, Vector3(0, 0, PI / 2), Vector3.ONE, ball)


func zzz_at(p: Vector3) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.55, 0.65, 1.0)
	var z := Node3D.new()
	z.position = p
	add_child(z)
	# una «Z» con tres barritas
	_add(_box(0.22, 0.05, 0.02), m, Vector3(0, 0.1, 0), Vector3.ZERO, Vector3.ONE, z)
	_add(_box(0.28, 0.05, 0.02), m, Vector3.ZERO, Vector3(0, 0, 0.95), Vector3.ONE, z)
	_add(_box(0.22, 0.05, 0.02), m, Vector3(0, -0.1, 0), Vector3.ZERO, Vector3.ONE, z)
	particles.append([z, Vector3(randf_range(0.1, 0.3), 0.5, 0), 2.0, 2.0, 0.0])


func mud_drops(p: Vector3, k: float) -> void:
	var mud := _mat(Color(0.38, 0.25, 0.16), 0.2)
	for i in 12:
		var a := randf() * TAU
		var s := randf_range(1.5, 3.0)
		var d := _add(_sphere(0.05 * k, 6), mud, p + Vector3(0, 0.6 * k, 0))
		particles.append([d, Vector3(cos(a) * s, randf_range(1.0, 2.5), sin(a) * s), 0.7, 0.7, 9.8])


func _step_ball(dt: float) -> void:
	# empujones de los cerditos
	for p in pigs:
		var d := Vector3(ball.position.x - p.position.x, 0, ball.position.z - p.position.z)
		var reach: float = 0.32 + p.radius * 0.9
		if d.length() < reach and d.length() > 0.001:
			var n := d.normalized()
			ball.position += n * (reach - d.length())
			ball_vel += n * maxf(1.5, p.speed * 1.6)
			if randf() < 0.3:
				ball_vel.y = 2.0
	ball_vel.y -= 9.8 * dt
	ball.position += ball_vel * dt
	if ball.position.y < 0.32:
		ball.position.y = 0.32
		ball_vel.y = -ball_vel.y * 0.4 if absf(ball_vel.y) > 1.0 else 0.0
	var fr := maxf(0.0, 1.0 - 1.4 * dt)
	ball_vel.x *= fr
	ball_vel.z *= fr
	# rebote en la valla y en obstáculos
	var lim := Vector2(HX - 0.4, HZ - 0.4)
	if absf(ball.position.x) > lim.x:
		ball.position.x = signf(ball.position.x) * lim.x
		ball_vel.x = -ball_vel.x * 0.7
	if absf(ball.position.z) > lim.y:
		ball.position.z = signf(ball.position.z) * lim.y
		ball_vel.z = -ball_vel.z * 0.7
	for o in obstacles:
		var c: Vector3 = o[0]
		var h: Vector2 = o[1] + Vector2(0.32, 0.32)
		var lx := ball.position.x - c.x
		var lz := ball.position.z - c.z
		if absf(lx) < h.x and absf(lz) < h.y:
			if h.x - absf(lx) < h.y - absf(lz):
				ball.position.x = c.x + signf(lx) * h.x
				ball_vel.x = -ball_vel.x * 0.7
			else:
				ball.position.z = c.z + signf(lz) * h.y
				ball_vel.z = -ball_vel.z * 0.7
	# que ruede: giro según la velocidad
	var v := Vector3(ball_vel.x, 0, ball_vel.z)
	if v.length() > 0.01:
		ball.rotate(Vector3.UP.cross(v).normalized(), v.length() * dt / 0.32)


func _separate_pigs() -> void:
	for i in pigs.size():
		for j in range(i + 1, pigs.size()):
			var a: Node3D = pigs[i]
			var b: Node3D = pigs[j]
			if a.sleeping() and b.sleeping():
				continue
			var d := Vector3(b.position.x - a.position.x, 0, b.position.z - a.position.z)
			var min_d: float = (a.radius + b.radius) * 0.75
			var l := d.length()
			if l < min_d and l > 0.001:
				var push := d / l * (min_d - l) * 0.5
				a.position -= push
				b.position += push


func _build_butterfly() -> void:
	butterfly = Node3D.new()
	add_child(butterfly)
	var wing_mat := _mat(Color(1.0, 0.7, 0.1), 0.6)
	wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for sx in [-1.0, 1.0]:
		var pivot := Node3D.new()
		butterfly.add_child(pivot)
		_add(_box(0.22, 0.01, 0.2), wing_mat, Vector3(0.11 * sx, 0, 0), Vector3.ZERO, Vector3.ONE, pivot)
		butterfly_wings.append(pivot)
	_add(_cyl(0.02, 0.02, 0.18, 6), _mat(Color(0.2, 0.15, 0.1)), Vector3.ZERO, Vector3(PI / 2, 0, 0), Vector3.ONE, butterfly)


# ===================================================================== cámara y gestos

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 52.0
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(camera)
	_update_camera()


func _update_camera() -> void:
	if closeup:
		cam_target = pig.position + Vector3(0.6, 0.7, 0.4)
		cam_dist = 6.5
		pitch = 0.45
		yaw = pig.heading + 0.7
	var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.position = cam_target + dir * cam_dist
	camera.look_at(cam_target, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = event.position
			if touches.size() == 1:
				touch_start = event.position
				touch_time = t
				dragging = false
				yaw_vel = 0.0
			elif touches.size() == 2:
				pinch_dist = _pinch()
				dragging = true
		else:
			if touches.size() == 1 and not dragging and t - touch_time < 0.5:
				_tap(event.position)
			touches.erase(event.index)
			if touches.is_empty():
				dragging = false
	elif event is InputEventScreenDrag:
		touches[event.index] = event.position
		if touches.size() >= 2:
			var d := _pinch()
			if pinch_dist > 0.0:
				cam_dist = clampf(cam_dist * pinch_dist / maxf(d, 1.0), 6.0, 24.0)
			pinch_dist = d
		else:
			if not dragging and event.position.distance_to(touch_start) > 14.0:
				dragging = true
			if dragging:
				yaw -= event.relative.x * 0.008
				yaw_vel = -event.relative.x * 0.008 * 60.0
				pitch = clampf(pitch + event.relative.y * 0.004, 0.5, 1.35)


func _pinch() -> float:
	var pts := touches.values()
	return (pts[0] as Vector2).distance_to(pts[1])


func _tap(screen: Vector2) -> void:
	# ¿algún cerdito? (el más cercano en pantalla)
	var best: Node3D = null
	var best_d := INF
	for p in pigs:
		var center: Vector3 = p.global_position + Vector3(0, (0.75 + p.jump_y) * p.scale.x / 1.2, 0)
		if camera.is_position_behind(center):
			continue
		var rpx := _screen_radius(center, 1.0 * p.scale.x / 1.2)
		var d := camera.unproject_position(center).distance_to(screen)
		var dh := camera.unproject_position(p.head_world()).distance_to(screen)
		var hit := minf(d, dh * 1.4)
		if hit < rpx and hit < best_d:
			best_d = hit
			best = p
	if best != null:
		best.poke()
		burst(best.global_position + Vector3(0, 1.4 * best.scale.x / 1.2 + 0.3, 0), 7)
		oinks += 1
		stars += 1
		if best.is_baby:
			_say(["¡Iiii! 🐽", "¡Soy un bebé cerdito!", "¡Oinki!", "¡Juega conmigo!"].pick_random())
		else:
			_say(["¡Oink!", "¡Hola! 🐷", "¡Uiiiii!", "¡Qué divertido!", "¡Oink oink!"].pick_random())
		_update_ui()
		return
	# ¿el suelo?
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if dir.y >= -0.001:
		return
	var hit := from + dir * (-from.y / dir.y)
	if absf(hit.x) < HX and absf(hit.z) < HZ:
		pig.go_to(hit, 2.0)
		play_sfx("snort", pig.position, 0.0, 0.7)
		for b in babies:
			if not b.sleeping() and randf() < 0.7:
				b.go_to(hit + Vector3(randf_range(-1.2, 1.2), 0, randf_range(-1.2, 1.2)), 2.2)
		for i in 6:
			var a := i * TAU / 6.0
			_spawn_sparkle(hit + Vector3(0, 0.05, 0), Vector3(cos(a) * 1.2, 0.8, sin(a) * 1.2), Color(1, 1, 1), 0.45)


func _screen_radius(world: Vector3, r: float) -> float:
	var right := camera.global_transform.basis.x * r
	return camera.unproject_position(world).distance_to(camera.unproject_position(world + right))


# ===================================================================== comida

func _food_mesh(kind: int) -> Node3D:
	var n := Node3D.new()
	match kind:
		0:  # manzana
			_add(_sphere(0.17, 20), _mat(Color(0.9, 0.12, 0.12), 0.35), Vector3(0, 0.15, 0), Vector3.ZERO, Vector3(1, 0.9, 1), n)
			_add(_cyl(0.015, 0.015, 0.1, 6), _mat(Color(0.4, 0.25, 0.1)), Vector3(0, 0.33, 0), Vector3.ZERO, Vector3.ONE, n)
			_add(_sphere(0.05, 8), _mat(Color(0.2, 0.7, 0.2)), Vector3(0.05, 0.33, 0), Vector3(0, 0, 0.6), Vector3(1.4, 0.4, 0.8), n)
		1:  # zanahoria
			_add(_cyl(0.09, 0.0, 0.5, 14), _mat(Color(1.0, 0.5, 0.1), 0.6), Vector3(0, 0.09, 0), Vector3(0, 0, PI / 2), Vector3.ONE, n)
			for i in 3:
				_add(_cyl(0.0, 0.03, 0.2, 6), _mat(Color(0.2, 0.7, 0.2)), Vector3(0.3, 0.1 + i * 0.03, (i - 1) * 0.04), Vector3(0, 0, -PI / 2 + (i - 1) * 0.3), Vector3.ONE, n)
		_:  # mazorca
			var cob := CapsuleMesh.new()
			cob.radius = 0.09
			cob.height = 0.45
			_add(cob, _noise_mat(Color(0.95, 0.75, 0.1), Color(1.0, 0.9, 0.35), 4.0, 0.5, 0.5), Vector3(0, 0.1, 0), Vector3(0, 0, PI / 2), Vector3.ONE, n)
			_add(_sphere(0.1, 8), _mat(Color(0.45, 0.75, 0.25)), Vector3(-0.2, 0.1, 0), Vector3.ZERO, Vector3(1.6, 0.5, 1.0), n)
	n.scale = Vector3.ONE * 1.5
	n.set_meta("kind", kind)
	return n


func drop_food(kind: int) -> void:
	var p := Vector3.ZERO
	while true:
		p = Vector3(randf_range(-HX + 0.8, HX - 0.8), 4.5, randf_range(-HZ + 0.8, HZ - 0.8))
		var free := true
		for o in obstacles:
			if absf(p.x - o[0].x) < o[1].x + 0.9 and absf(p.z - o[0].z) < o[1].y + 0.9:
				free = false
		if free:
			break
	var f := _food_mesh(kind)
	f.position = p
	f.rotation.y = randf() * TAU
	add_child(f)
	foods.append(f)
	food_vel[f] = 0.0
	f.set_meta("landed", false)
	if foods.size() > 6:
		var old: Node3D = foods.pop_front()
		food_vel.erase(old)
		old.queue_free()
	if demo:
		f.position.y = 0.0
		f.set_meta("landed", true)


func nearest_landed_food(from: Vector3) -> Node3D:
	if demo:
		return null
	var best: Node3D = null
	var bd := INF
	for f in foods:
		if f.get_meta("landed"):
			var d := Vector2(f.position.x - from.x, f.position.z - from.z).length()
			if d < bd:
				bd = d
				best = f
	return best


func eat_food(f: Node3D, eater: Node3D) -> void:
	if not foods.has(f):
		return
	var kind: int = f.get_meta("kind")
	foods.erase(f)
	food_vel.erase(f)
	for i in 8:
		_spawn_sparkle(f.position + Vector3(0, 0.2, 0), Vector3(randf_range(-1, 1), randf_range(1.5, 3), randf_range(-1, 1)), Color(1, 0.9, 0.5), 0.6, 7.0)
	f.queue_free()
	play_sfx("munch", eater.position, 0.0, 0.8 if eater.is_baby else 1.0, eater.voice_pitch)
	burst(eater.global_position + Vector3(0, 1.4 * eater.scale.x / 1.2, 0), 3)
	comidas += 1
	stars += 1
	belly = minf(100.0, belly + FOOD_VALUES[kind])
	if belly >= 100.0:
		_say("¡Estoy llenito! 🐷")
		play_sfx("happy", eater.position, 0.9)
	elif belly >= 70.0:
		_say("¡Ñam ñam! ¡Qué delicia de %s!" % FOOD_NAMES[kind])
	else:
		_say("¡Ñam! ¡Me gusta el %s!" % FOOD_NAMES[kind])
	_update_ui()


# ===================================================================== partículas

func _heart(color: Color) -> Node3D:
	var n := Node3D.new()
	var m := _mat(color, 0.4)
	m.emission_enabled = true
	m.emission = color * 0.4
	_add(_sphere(0.08, 10), m, Vector3(-0.055, 0.03, 0), Vector3.ZERO, Vector3.ONE, n)
	_add(_sphere(0.08, 10), m, Vector3(0.055, 0.03, 0), Vector3.ZERO, Vector3.ONE, n)
	_add(_box(0.12, 0.12, 0.08), m, Vector3(0, -0.04, 0), Vector3(0, 0, PI / 4), Vector3.ONE, n)
	return n


func burst(at: Vector3, n: int) -> void:
	for i in n:
		if randf() < 0.6:
			var h := _heart([Color(1, 0.2, 0.4), Color(1, 0.45, 0.7), Color(0.95, 0.1, 0.25)].pick_random())
			h.position = at + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
			add_child(h)
			particles.append([h, Vector3(randf_range(-0.7, 0.7), randf_range(1.2, 2.2), randf_range(-0.7, 0.7)), 1.4, 1.4, 0.0])
		else:
			_spawn_sparkle(at, Vector3(randf_range(-1.2, 1.2), randf_range(1.5, 2.8), randf_range(-1.2, 1.2)), Color(1, 0.85, 0.2), 1.0, 2.0)


func _spawn_sparkle(at: Vector3, vel: Vector3, color: Color, life: float, gravity := 3.0) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	var s := _add(_sphere(0.05, 8), m, at)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.append([s, vel, life, life, gravity])


func splash_at(p: Vector3) -> void:
	var mud := _mat(Color(0.38, 0.25, 0.16), 0.2)
	for i in 14:
		var a := randf() * TAU
		var s := randf_range(0.8, 2.0)
		var d := _add(_sphere(0.06, 8), mud, p + Vector3(0, 0.15, 0))
		particles.append([d, Vector3(cos(a) * s, randf_range(2.0, 4.0), sin(a) * s), 0.8, 0.8, 9.8])


# ===================================================================== bucle

func _process(dt: float) -> void:
	t += dt
	if butterfly == null:
		if shot_path != "":
			shot_frames += 1
			if shot_frames == 90:
				get_viewport().get_texture().get_image().save_png(shot_path)
				get_tree().quit()
		return
	if not dragging and absf(yaw_vel) > 0.001:
		yaw += yaw_vel * dt
		yaw_vel *= maxf(0.0, 1.0 - 3.0 * dt)
	_update_camera()

	_step_ball(dt)
	_separate_pigs()

	# comida cayendo con rebote
	for f in foods:
		if not f.get_meta("landed"):
			var v: float = food_vel[f] - 9.8 * dt
			f.position.y += v * dt
			if f.position.y <= 0.0:
				f.position.y = 0.0
				if absf(v) > 2.5:
					v = -v * 0.35
				else:
					v = 0.0
					f.set_meta("landed", true)
			food_vel[f] = v
		else:
			f.scale = Vector3.ONE * (1.0 + sin(t * 6.0) * 0.04)

	# partículas
	for i in range(particles.size() - 1, -1, -1):
		var p: Array = particles[i]
		var node: Node3D = p[0]
		p[2] -= dt
		if p[2] <= 0.0:
			node.queue_free()
			particles.remove_at(i)
			continue
		var vel: Vector3 = p[1]
		vel.y -= p[4] * dt
		p[1] = vel
		node.position += vel * dt
		if node.position.y < 0.02:
			node.position.y = 0.02
		var k: float = p[2] / p[3]
		node.scale = Vector3.ONE * clampf(k * 2.0, 0.05, 1.0)
		if node.get_child_count() > 0:
			node.look_at(camera.global_position, Vector3.UP, true)

	# mariposa
	var bt := t * 0.35
	butterfly.position = Vector3(3.6 * sin(bt) + 0.8 * sin(bt * 2.3), 1.7 + 0.35 * sin(bt * 5.0), 2.6 * cos(bt * 0.8))
	butterfly.rotation.y = atan2(3.6 * cos(bt), -2.6 * 0.8 * sin(bt * 0.8))
	var flap := sin(t * 18.0) * 1.0
	butterfly_wings[0].rotation.z = flap
	butterfly_wings[1].rotation.z = -flap

	# burbujas del barro
	for i in mud_bubbles.size():
		var ph := fmod(t * 0.6 + i * 0.27, 1.0)
		mud_bubbles[i].scale = Vector3.ONE * (ph * 1.2)

	# la pancita se vacía poco a poco
	hunger_timer += dt
	if hunger_timer >= 5.0:
		hunger_timer = 0.0
		belly = maxf(0.0, belly - 1.0)
		if int(belly) == 20:
			_say("¡Tengo hambre! 🍎🥕🌽")
		_update_ui()

	if shot_path != "":
		shot_frames += 1
		if shot_frames == 90:
			get_viewport().get_texture().get_image().save_png(shot_path)
			get_tree().quit()


# ===================================================================== interfaz

func _round_style(bg: Color, border: Color, radius := 60) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(5)
	s.set_corner_radius_all(radius)
	s.shadow_color = Color(0, 0, 0, 0.25)
	s.shadow_size = 6
	s.shadow_offset = Vector2(0, 3)
	return s


func _big_button(text: String, bg: Color, border: Color, size := 140) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(size, size)
	b.add_theme_font_size_override("font_size", int(size * 0.45))
	b.add_theme_stylebox_override("normal", _round_style(bg, border, size))
	b.add_theme_stylebox_override("hover", _round_style(bg, border, size))
	b.add_theme_stylebox_override("pressed", _round_style(bg.darkened(0.12), border.darkened(0.2), size))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.focus_mode = Control.FOCUS_NONE
	return b


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var safe := DisplayServer.get_display_safe_area()
	var top_pad := 24 + maxi(0, safe.position.y) * 720 / maxi(1, DisplayServer.screen_get_size().x)

	# --- arriba ---
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 20
	top.offset_right = -20
	top.offset_top = top_pad
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)

	var bar := PanelContainer.new()
	var bar_style := _round_style(Color(1, 1, 1, 0.85), Color(1, 0.75, 0.85), 40)
	bar_style.content_margin_left = 26
	bar_style.content_margin_right = 26
	bar_style.content_margin_top = 12
	bar_style.content_margin_bottom = 12
	bar.add_theme_stylebox_override("panel", bar_style)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	bar.add_child(row)
	stars_label = Label.new()
	stars_label.add_theme_font_size_override("font_size", 46)
	stars_label.add_theme_color_override("font_color", Color(0.94, 0.42, 0.0))
	row.add_child(stars_label)
	var pig_icon := Label.new()
	pig_icon.text = "🐷"
	pig_icon.add_theme_font_size_override("font_size", 42)
	row.add_child(pig_icon)
	belly_bar = ProgressBar.new()
	belly_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	belly_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	belly_bar.custom_minimum_size = Vector2(0, 30)
	belly_bar.show_percentage = false
	belly_bar.max_value = 100
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 0.88, 0.92)
	bg.set_corner_radius_all(15)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(0.93, 0.25, 0.48)
	fg.set_corner_radius_all(15)
	belly_bar.add_theme_stylebox_override("background", bg)
	belly_bar.add_theme_stylebox_override("fill", fg)
	row.add_child(belly_bar)

	var status_panel := PanelContainer.new()
	var st := _round_style(Color(1, 1, 1, 0.85), Color(1, 0.75, 0.85), 40)
	st.content_margin_left = 30
	st.content_margin_right = 30
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	status_panel.add_theme_stylebox_override("panel", st)
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(status_panel)
	status_label = Label.new()
	status_label.text = "¡Hola! ¡Tócame! 🐷"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 36)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", Color(0.68, 0.08, 0.34))
	status_panel.add_child(status_label)

	stats_label = Label.new()
	stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats_label.add_theme_font_size_override("font_size", 24)
	stats_label.add_theme_color_override("font_color", Color.WHITE)
	stats_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	stats_label.add_theme_constant_override("outline_size", 6)
	top.add_child(stats_label)

	# --- abajo ---
	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -30
	bottom.offset_left = 20
	bottom.offset_right = -20
	bottom.add_theme_constant_override("separation", 22)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)

	var balloons := HBoxContainer.new()
	balloons.alignment = BoxContainer.ALIGNMENT_CENTER
	balloons.add_theme_constant_override("separation", 40)
	balloons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(balloons)
	var bcols := [[Color(1, 0.56, 0.75), Color(0.9, 0.33, 0.5), "rosa"],
		[Color(1, 0.88, 0.3), Color(0.95, 0.7, 0.1), "amarillo"],
		[Color(0.45, 0.75, 1.0), Color(0.2, 0.5, 0.9), "azul"]]
	for i in bcols.size():
		var c: Array = bcols[i]
		var b := _big_button("★", c[0], c[1], 104)
		b.add_theme_color_override("font_color", Color.WHITE)
		b.pivot_offset = Vector2(52, 52)
		b.pressed.connect(_pop_balloon.bind(b, c[2]))
		balloons.add_child(b)
		var tw := b.create_tween().set_loops()
		tw.tween_property(b, "position:y", -12.0, 0.7 + i * 0.13).as_relative().set_trans(Tween.TRANS_SINE)
		tw.tween_property(b, "position:y", 12.0, 0.7 + i * 0.13).as_relative().set_trans(Tween.TRANS_SINE)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(buttons)
	for k in 3:
		var fb := _big_button(FOOD_EMOJI[k], Color(1, 1, 1, 0.92), Color(0.96, 0.56, 0.7), 140)
		fb.pressed.connect(_on_feed.bind(k))
		buttons.add_child(fb)
	var spin_b := _big_button("🌀", Color(1, 1, 1, 0.92), Color(0.5, 0.7, 0.95), 140)
	spin_b.pressed.connect(_on_spin)
	buttons.add_child(spin_b)


func _on_feed(kind: int) -> void:
	drop_food(kind)
	_say("¡Ahí va %s! %s" % [FOOD_NAMES[kind], FOOD_EMOJI[kind]])


func _on_spin() -> void:
	juegos += 1
	stars += 1
	for p in pigs:
		if p == pig or randf() < 0.6:
			p.spin()
	play_sfx("squeal", pig.position)
	burst(pig.global_position + Vector3(0, 1.3, 0), 8)
	_say("¡A dar vueltas! ¡Uiiiii!")
	_update_ui()


func _pop_balloon(b: Button, color_name: String) -> void:
	if b.disabled:
		return
	b.disabled = true
	juegos += 1
	stars += 1
	play_ui("pop")
	play_sfx("happy", pig.position, 0.18)
	for p in pigs:
		p.celebrate()
	burst(pig.global_position + Vector3(0, 1.4, 0), 10)
	_say("¡PUM! ¡Globo %s!" % color_name)
	_update_ui()
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2(0.05, 0.05), 0.13)
	tw.tween_property(b, "modulate:a", 0.0, 0.01)
	tw.tween_interval(1.8)
	tw.tween_property(b, "modulate:a", 1.0, 0.01)
	tw.tween_property(b, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): b.disabled = false)


func _say(text: String) -> void:
	status_label.text = text


func _update_ui() -> void:
	stars_label.text = "⭐ %d" % stars
	stats_label.text = "Oinks: %d - Comidas: %d - Juegos: %d" % [oinks, comidas, juegos]
	belly_bar.value = belly
