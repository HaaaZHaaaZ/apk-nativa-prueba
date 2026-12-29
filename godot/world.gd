class_name World
extends Node3D
## El decorado y sus juguetes: corral, casita, tobogán, cama elástica, estanque, árbol,
## granero sorpresa, tractor, flores musicales, lluvia y arcoíris, día y noche.
## La cámara mira desde +Z hacia -Z.

const HX := 17.6
const HZ := 22.4
## Casa de cada especie: sitio, medio ancho, medio fondo, modelo y [alto de pared] para las luces.
const HOMES := {
	"pig": {at = Vector3(-12.6, 0, -18.6), hx = 1.75, hz = 1.42, model = "house", h = 1.55},
	"cow": {at = Vector3(-3.9, 0, -18.4), hx = 1.70, hz = 1.72, model = "home_cow", h = 2.30},
	"hen": {at = Vector3(5.2, 0, -18.8), hx = 1.28, hz = 1.18, model = "home_hen", h = 1.42},
	"sheep": {at = Vector3(-14.2, 0, -9.0), hx = 1.38, hz = 1.32, model = "home_sheep", h = 1.85},
	"pony": {at = Vector3(13.8, 0, -5.0), hx = 1.58, hz = 1.65, model = "home_pony", h = 2.42},
	"duck": {at = Vector3(-14.6, 0, 6.2), hx = 1.00, hz = 1.00, model = "home_duck", h = 1.32},
	"bunny": {at = Vector3(-14.2, 0, 14.4), hx = 1.20, hz = 1.15, model = "home_bunny", h = 0.0},
	"puppy": {at = Vector3(14.4, 0, 4.8), hx = 1.02, hz = 1.05, model = "home_puppy", h = 1.50},
}
const SLIDE := Vector3(13.6, 0, -15.6)
const TREE := Vector3(6.6, 0, -9.6)
const POND := Vector3(-10.0, 0, -0.2)
const POND_R := 3.0
const TRAMP := Vector3(12.2, 0, 11.4)
const TRAMP_R := 1.25
const MUD := Vector3(11.0, 0, 18.2)
const MUD_R := Vector2(2.7, 1.8)
const BATH := Vector3(4.9, 0, 17.4)          # bañera, junto al barro
const BATH_R := 1.75
const HAY := Vector3(-8.6, 0, 19.6)
const HAY2 := Vector3(-6.9, 0, 20.0)
const PLAZA := Vector4(0.2, 1.4, 6.0, 9.6)   # x, z, medio ancho, medio largo
const XTREE := Vector3(0.4, 0, -4.6)         # abeto de Navidad, en la plaza
const SNOWMAN := Vector3(5.2, 0, 5.2)
const BARN := Vector3(-0.8, 0, -31.0)
const TRACK := Vector3(20.2, 24.9, 0.0)   # medio ancho, medio largo, centro z
const SCALE_C: Array[int] = [0, 2, 4, 7, 9, 12, 14, 16]

var main
var env: Environment
var sky: ShaderMaterial
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var lamp: OmniLight3D
var water: ShaderMaterial
var rips: Array = []
var rip_i := 0
var ground_mat: ShaderMaterial
var fol: ShaderMaterial
var tramp_skel: Skeleton3D
var tramp_y := 0.0
var tramp_v := 0.0
var homes := {}             # especie -> {skel, roof, open, mat}
var tree: Node3D
var tree_skel: Skeleton3D
var tree_shake := 0.0
var barn: Node3D
var barn_skel: Skeleton3D
var barn_open := 0.0
var barn_want := 0.0
var barn_t := -1.0
var barn_guest: Critter
var hays: Array = []
var hay_guest: Critter
var hay_t := -1.0
var tractor: Node3D
var tractor_skel: Skeleton3D
var cart: Node3D
var cart_skel: Skeleton3D
var driver: Critter
var drive := 0.0            # segundos que le quedan de paseo
var track_d := 0.0
var track_v := 0.0
var engine: AudioStreamPlayer3D
var flowers: Array = []
var flower_mesh: Mesh
var clouds: Array = []
var rain := 0.0
var rain_k := 0.0
var rain_mm: MultiMeshInstance3D
var rain_snd: AudioStreamPlayer
var bow: MeshInstance3D
var bow_mat: ShaderMaterial
var bow_k := 0.0
var bow_t := 0.0
var flies: Array = []
var butterflies: Array = []
var day_k := 1.0
var dusk_event := false       # los fuegos artificiales oscurecen el cielo un rato
var bath_water: ShaderMaterial
var bathers := 0
var t := 0.0


var built := false

func build() -> void:
	for step: Callable in [_light, _ground, _nature, _fence, _toys, _lights, _weather, _contacts, _bodies]:
		seed(5)
		step.call()
		await get_tree().process_frame
	randomize()
	built = true


# ===================================================================== construcción

func _light() -> void:
	sky = ShaderMaterial.new()
	sky.shader = load("res://shaders/sky.gdshader")
	var s := Sky.new()
	s.sky_material = sky
	s.radiance_size = Sky.RADIANCE_SIZE_32
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = s
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 105.0
	env.fog_depth_end = 240.0
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	# sombras nítidas y suaves: mapa de 4096 en dos tramos (el cercano se lleva casi todo el detalle).
	# Se ajusta aquí y no en el proyecto para que llegue también por actualización automática.
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.62
	sun.directional_shadow_blend_splits = false
	sun.directional_shadow_fade_start = 0.9
	sun.directional_shadow_max_distance = 62.0
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	add_child(sun)
	fill = DirectionalLight3D.new()      # contraluz suave: separa a los animales del suelo
	fill.rotation_degrees = Vector3(-25, 160, 0)
	fill.light_color = Color("ffd9ec")
	add_child(fill)


func height(x: float, z: float) -> float:
	var r := Vector2(x / 1.72, (z + 2.0) / 2.42).length()
	var k := smoothstep(13.5, 34.0, r)
	return k * (3.2 + 2.4 * sin(x * 0.17 + 1.0) * cos(z * 0.13) + 1.3 * sin(x * 0.31 + z * 0.23)) * (1.0 if z < 18.0 else 0.25)


func _ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 64
	var sz := 250.0
	for j in n + 1:
		for i in n + 1:
			# rejilla más fina en el centro
			var u := (i / float(n)) * 2.0 - 1.0
			var v := (j / float(n)) * 2.0 - 1.0
			var x := signf(u) * pow(absf(u), 1.6) * sz * 0.5
			var z := signf(v) * pow(absf(v), 1.6) * sz * 0.5 - 8.0
			var e := 0.3
			st.set_normal(Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized())
			st.add_vertex(Vector3(x, height(x, z), z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for q in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]:
				st.add_index(q)
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = load("res://shaders/ground.gdshader")
	ground_mat.set_shader_parameter("pen", Vector2(HX, HZ))
	ground_mat.set_shader_parameter("pond", Vector4(POND.x, POND.z, POND_R, 0))
	ground_mat.set_shader_parameter("mudp", Vector4(MUD.x, MUD.z, MUD_R.x, MUD_R.y))
	ground_mat.set_shader_parameter("track", Vector4(TRACK.x, TRACK.y, TRACK.z, 4.0))
	ground_mat.set_shader_parameter("plaza", PLAZA)
	ground_mat.set_shader_parameter("snow", 1.0 if Toy.xmas else 0.0)
	var doors := PackedVector4Array()
	for k in HOMES:
		var d: Vector3 = HOMES[k].at + Vector3(0, 0, HOMES[k].hz)
		doors.append(Vector4(d.x, d.z, clampf(d.x, PLAZA.x - 4.0, PLAZA.x + 4.0), clampf(d.z + 2.2, PLAZA.y - 8.0, PLAZA.y + 8.0)))
	ground_mat.set_shader_parameter("doors", doors)
	var g := MeshInstance3D.new()
	g.mesh = st.commit()
	g.material_override = ground_mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)
	# agua
	var disc := CylinderMesh.new()
	disc.top_radius = POND_R + 0.12
	disc.bottom_radius = POND_R + 0.12
	disc.height = 0.02
	disc.radial_segments = 56
	disc.cap_bottom = false
	water = ShaderMaterial.new()
	water.shader = load("res://shaders/water.gdshader")
	water.set_shader_parameter("radius", POND_R)
	water.set_shader_parameter("ice", 1.0 if Toy.xmas else 0.0)
	for i in 6:
		rips.append(Vector4(0, 0, -9, 0))
	var w := MeshInstance3D.new()
	w.mesh = disc
	w.material_override = water
	w.position = POND + Vector3(0, 0.035, 0)
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(w)
	for q in [Vector3(-1.1, 0.04, -0.9), Vector3(-1.35, 0.04, 0.25), Vector3(0.95, 0.04, -1.15)]:
		var l := Toy.make("lily", Color.WHITE, randf_range(0.8, 1.1))
		l.position = POND + q
		l.rotation.y = randf() * TAU
		add_child(l)


## ¿Hierba dentro del corral? (ni plaza, ni caminos, ni juguetes)
func _meadow(x: float, z: float) -> bool:
	if absf(x) > HX - 0.5 or absf(z) > HZ - 0.5 or home_near(Vector3(x, 0, z), 0.7) != "":
		return false
	if Vector2((x - PLAZA.x) / (PLAZA.z + 0.5), (z - PLAZA.y) / (PLAZA.w + 0.5)).length() < 1.0:
		return false
	for q in [[POND, POND_R + 0.9], [TRAMP, 1.8], [MUD, 3.3], [BATH, 2.6], [HAY, 1.2], [HAY2, 1.2], [TREE, 0.8], [SLIDE, 1.2], [SLIDE + Vector3(0, 0, -2), 1.2], [SLIDE + Vector3(0, 0, 2), 1.3]]:
		if Vector2(x - q[0].x, z - q[0].z).length() < q[1]:
			return false
	for k in HOMES:
		var a := Vector2(HOMES[k].at.x, HOMES[k].at.z + HOMES[k].hz)
		var b := Vector2(clampf(a.x, PLAZA.x - 4.0, PLAZA.x + 4.0), clampf(a.y + 2.2, PLAZA.y - 8.0, PLAZA.y + 8.0))
		if Geometry2D.get_closest_point_to_segment(Vector2(x, z), a, b).distance_to(Vector2(x, z)) < 1.35:
			return false
	return true


func _outside(x: float, z: float) -> bool:
	return (absf(x) > HX + 0.35 or absf(z) > HZ + 0.35) and not _on_track(x, z)


func _on_track(x: float, z: float) -> bool:
	var q := Vector2(absf(x), absf(z - TRACK.z)) - Vector2(TRACK.x, TRACK.y) + Vector2(4, 4)
	var d := Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0.0) - 4.0
	return absf(d) < 1.0


func _nature() -> void:
	fol = ShaderMaterial.new()
	fol.shader = load("res://shaders/foliage.gdshader")
	fol.set_shader_parameter("sway", 0.22)
	var tufts := []
	var tc := []
	for i in (450 if Toy.xmas else 2500):
		var x := randf_range(-31, 31)
		var z := randf_range(-42, 31)
		if not (_outside(x, z) or _meadow(x, z)) or Vector2(x - BARN.x, z - BARN.z).length() < 3.2:
			continue
		var s := randf_range(0.8, 1.7)
		tufts.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, height(x, z) - 0.03, z)))
		tc.append(Color(0.80, 0.95, 0.62).lerp(Color(1.0, 1.06, 0.72), randf()))
	add_child(Toy.scatter("tuft", tufts, fol, tc, false))
	var fl := []
	var fc := []
	var pal := [Color("ffffff"), Color("ffb3c8"), Color("ffe27a"), Color("c9b6ff"), Color("ffc09a")]
	for i in 130:      # corrillos de flores del mismo color
		var cx := randf_range(-28, 28)
		var cz := randf_range(-38, 28)
		var c: Color = pal[i % 5]
		for k in 4:
			var x := cx + randf_range(-0.7, 0.7)
			var z := cz + randf_range(-0.7, 0.7)
			if _outside(x, z) or _meadow(x, z):
				var s := randf_range(1.0, 1.5)
				fl.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, height(x, z), z)))
				fc.append(c)
	if not Toy.xmas:
		add_child(Toy.scatter("flower_far", fl, fol, fc, false))
	var soft := ShaderMaterial.new()
	soft.shader = fol.shader
	soft.set_shader_parameter("sway", 0.022)
	if Toy.xmas:
		soft.set_shader_parameter("snow", 1.0)
		fol.set_shader_parameter("snow", 0.8)
	var trees := []
	var bushes := []
	for q in [Vector2(-11.8, -8), Vector2(-11.2, 2.5), Vector2(11.6, -5), Vector2(11.4, 6), Vector2(-7.4, -14.2), Vector2(5.0, -14.6), Vector2(9.8, -13.4), Vector2(-13.5, -15), Vector2(14.5, -16), Vector2(1.5, -21), Vector2(-7, -23), Vector2(9, -23), Vector2(-17, -3), Vector2(17, -9), Vector2(-18, -20), Vector2(20, -21), Vector2(16, 2)]:
		q = Vector2(q.x * 2.25, q.y * 2.3)
		var s := randf_range(1.0, 1.45)
		trees.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(s, s, s)), Vector3(q.x, height(q.x, q.y) - 0.05, q.y)))
	for i in 40:
		var a := randf() * TAU
		var r := randf_range(23.0, 36.0)
		var x := cos(a) * r
		var z := sin(a) * r * 1.35 - 2.0
		if _outside(x, z) and z < 23.0 and Vector2(x - BARN.x, z - BARN.z).length() > 3.6:
			var s := randf_range(0.8, 1.6)
			bushes.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, height(x, z) - 0.05, z)))
	add_child(Toy.scatter("tree_far", trees.filter(func(_x: Transform3D) -> bool: return not Toy.xmas or randf() < 0.45), soft))
	add_child(Toy.scatter("bush", bushes, soft))
	if Toy.xmas:       # bosque de abetos alrededor
		var firs := []
		for i in 60:
			var a := randf() * TAU
			var r := randf_range(24.0, 44.0)
			var x := cos(a) * r
			var z := sin(a) * r * 1.2 - 4.0
			if _outside(x, z) and z < 27.0 and Vector2(x - BARN.x, z - BARN.z).length() > 5.5:
				var sc := randf_range(0.55, 0.95)
				firs.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(sc, sc, sc)), Vector3(x, height(x, z) - 0.1, z)))
		add_child(Toy.scatter("fir_far", firs, soft))
	var rocks := []
	for i in 9:
		var a := TAU * i / 9.0 + 0.3
		rocks.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * randf_range(0.55, 1.0)), POND + Vector3(cos(a) * (POND_R + 0.32), -0.04, sin(a) * (POND_R + 0.32))) if i % 3 != 1 else Transform3D(Basis().scaled(Vector3.ONE * 0.8), Vector3(22.6, 0, -20.0 + i * 3)))
	add_child(Toy.scatter("rock", rocks, Toy.material(Color.WHITE, true, true)))
	for i in 8:
		var c := Toy.make("cloud", Color.WHITE, randf_range(1.0, 1.9))
		c.position = Vector3(randf_range(-42, 42), randf_range(12.0, 18.0), randf_range(-78, -48))
		for mi: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)
		clouds.append(c)
	# mariposas
	for i in 3:
		var b := Node3D.new()
		var col: Color = [Color("ff9ac0"), Color("8fd0ff"), Color("ffd86b")][i]
		for sd in [-1.0, 1.0]:
			var wing := Node3D.new()
			b.add_child(wing)
			for q in [[Vector3(0.13 * sd, 0, 0.05), 0.13], [Vector3(0.10 * sd, 0, -0.09), 0.09]]:
				var m := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = q[1]
				sm.height = q[1] * 0.25
				sm.radial_segments = 10
				sm.rings = 4
				m.mesh = sm
				m.position = q[0]
				var mt := StandardMaterial3D.new()
				mt.albedo_color = col
				mt.emission_enabled = true
				mt.emission = col * 0.3
				m.material_override = mt
				wing.add_child(m)
		add_child(b)
		butterflies.append(b)


func _fence() -> void:
	var xf := []
	var nx := 22
	var nz := 28
	for i in nx:
		var x := -HX + i * 1.6
		xf.append(Transform3D(Basis(), Vector3(x, 0, -HZ)))
		xf.append(Transform3D(Basis(Vector3.UP, PI), Vector3(-x, 0, HZ)))
	for j in nz:
		var z := -HZ + j * 1.6
		xf.append(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(HX, 0, z)))
		xf.append(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-HX, 0, -z)))
	add_child(Toy.scatter("fence", xf, Toy.material(Color.WHITE, true, true)))


func _toys() -> void:
	for k in HOMES:
		var d: Dictionary = HOMES[k]
		var h := Toy.make(d.model)
		h.position = d.at
		var mt := Toy.material(Color.WHITE, false, true)
		for mi: MeshInstance3D in h.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = mt
		add_child(h)
		var sk := Toy.skeleton(h)
		homes[k] = {skel = sk, roof = sk.find_bone("roof"), open = 0.0, v = 0.0, mat = mt}
	lamp = OmniLight3D.new()
	lamp.position = HOMES.pig.at + Vector3(0, 1.5, 0.3)
	lamp.light_color = Color("ffc06a")
	lamp.omni_range = 5.5
	add_child(lamp)
	var s := Toy.make("slide", Color.WHITE, 1.0, true)
	s.position = SLIDE
	add_child(s)
	tree = Toy.make("tree", Color.WHITE, 1.0, true)
	tree.position = TREE
	add_child(tree)
	tree_skel = Toy.skeleton(tree)
	for i in 7:
		var a := Toy.make("apple", Color.WHITE, 0.85)
		var an := i * 2.4
		a.position = Vector3(cos(an) * 1.18, 2.25 + sin(i * 1.7) * 0.55, sin(an) * 1.18 + 0.15)
		tree.add_child(a)
	var tr := Toy.make("trampoline")
	tr.position = TRAMP
	add_child(tr)
	tramp_skel = Toy.skeleton(tr)
	for q in [[HAY, 0.3], [HAY2, -0.25]]:
		var h := Toy.make("haybale", Color.WHITE, 1.05, true)
		h.position = q[0]
		h.rotation.y = q[1]
		add_child(h)
		hays.append({n = h, k = 0.0, v = 0.0})
	var tub := Toy.make("bath")
	tub.position = BATH
	add_child(tub)
	bath_water = ShaderMaterial.new()
	bath_water.shader = water.shader
	bath_water.set_shader_parameter("radius", 1.40)
	var dm := CylinderMesh.new()
	dm.top_radius = 1.45
	dm.bottom_radius = 1.45
	dm.height = 0.02
	dm.radial_segments = 40
	var bw := MeshInstance3D.new()
	bw.mesh = dm
	bw.material_override = bath_water
	bw.position = BATH + Vector3(0, 0.70, 0)
	bw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bw)
	var foam := []
	for i in 26:
		var a := i * 2.4
		var r := 1.32 - 0.34 * (i % 3) * 0.5
		var sc := randf_range(0.13, 0.27)
		foam.append(Transform3D(Basis.from_scale(Vector3.ONE * sc), BATH + Vector3(cos(a) * r, 0.74, sin(a) * r)))
	add_child(Toy.scatter("snowball", foam, Toy.material(Color(1.06, 1.06, 1.06))))
	barn = Toy.make("barn", Color.WHITE, 1.0, true)
	barn.position = BARN
	add_child(barn)
	barn_skel = Toy.skeleton(barn)
	tractor = Toy.make("tractor", Color.WHITE, 1.05, true)
	add_child(tractor)
	tractor_skel = Toy.skeleton(tractor)
	cart = Toy.make("sleigh" if Toy.xmas else "cart", Color.WHITE, 1.15)
	add_child(cart)
	if not Toy.xmas:
		cart_skel = Toy.skeleton(cart)
	track_d = 4.2
	engine = AudioStreamPlayer3D.new()
	engine.stream = Sfx.looped("engine")
	engine.unit_size = 14.0
	engine.volume_db = -60.0
	add_child(engine)
	flower_mesh = Toy.mesh("flower")


var bulb_mat: ShaderMaterial
var bulb_mode := 0
var xtree: Node3D
var xtree_skel: Skeleton3D
var xtree_k := 0.0
var xtree_mat: ShaderMaterial
var snowman: Node3D
var snow_skel: Skeleton3D
var snow_t := -1.0
var snowmen: Array = []
const BULBS := [Color("ff4058"), Color("ffc21f"), Color("35b3ff"), Color("5fe06a"), Color("ff7ad0")]


## Guirnalda: bombillas a lo largo de una lista de puntos, colgando del nodo dado.
func _garland(parent: Node3D, pts: Array, size := 0.075) -> void:
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 2.0
	sm.radial_segments = 8
	sm.rings = 5
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size * 11.0
	for halo in [false, true]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = q if halo else sm
		mm.instance_count = pts.size()
		for i in pts.size():
			mm.set_instance_transform(i, Transform3D(Basis(), pts[i]))
			mm.set_instance_color(i, BULBS[i % BULBS.size()])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = halo_mat if halo else bulb_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


var halo_mat: ShaderMaterial

func _lights() -> void:
	if not Toy.xmas:
		return
	bulb_mat = ShaderMaterial.new()
	bulb_mat.shader = load("res://shaders/bulb.gdshader")
	halo_mat = ShaderMaterial.new()
	halo_mat.shader = load("res://shaders/halo.gdshader")
	# borde del tejado de cada casa (van pegadas al hueso del tejado: se abren con él) y corona en la fachada
	for k in HOMES:
		var d: Dictionary = HOMES[k]
		var at := BoneAttachment3D.new()
		at.bone_name = "roof"
		homes[k].skel.add_child(at)
		var o: Vector3 = homes[k].skel.get_bone_global_rest(homes[k].roof).origin
		var pts := []
		if d.h > 0.0:
			var w: float = d.hx + 0.32
			var top: float = d.h + w * tan(deg_to_rad(33.0)) + 0.02
			var n := int(w * 3.4)
			for z in [d.hz + 0.30, -d.hz - 0.30]:
				for i in range(-n, n + 1):
					var u := absf(i) / float(n)
					pts.append(Vector3(i / float(n) * w, lerpf(top, d.h - 0.02, u) - 0.10 * absf(sin(i * 1.3)), z) - o)
		else:
			for i in 18:
				var a := TAU * i / 18.0
				pts.append(Vector3(cos(a) * 1.18, 0.98 + 0.05 * (i % 2), sin(a) * 1.08) - o)
		_garland(at, pts)
		var wr := Toy.make("wreath", Color.WHITE, 0.85 if d.h > 0.0 else 0.0001)
		wr.position = d.at + Vector3(d.hx * 0.80, maxf(0.9, d.h * 0.62), d.hz + 0.10)
		add_child(wr)
	# valla entera
	var fp := []
	for i in 22 * 4:
		var x := -HX + i * 0.4
		var dip := 0.93 - 0.16 * sin(fposmod(x + HX, 1.6) / 1.6 * PI)
		fp.append(Vector3(x, dip, HZ + 0.08))
		fp.append(Vector3(x, dip, -HZ + 0.08))
	for i in 28 * 4:
		var z := -HZ + i * 0.4
		var dip := 0.93 - 0.16 * sin(fposmod(z + HZ, 1.6) / 1.6 * PI)
		fp.append(Vector3(HX, dip, z))
		fp.append(Vector3(-HX, dip, z))
	_garland(self, fp, 0.065)
	# el gran abeto, con regalos debajo
	xtree = Toy.make("xmas_tree")
	xtree.position = XTREE
	add_child(xtree)
	xtree_skel = Toy.skeleton(xtree)
	xtree_mat = Toy.material(Color.WHITE, false)
	for mi: MeshInstance3D in xtree.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = xtree_mat
	var tp := []
	for i in 120:
		var u := i / 119.0
		var a := u * TAU * 6.5
		var r := lerpf(1.95, 0.30, u) + 0.05
		tp.append(Vector3(cos(a) * r, lerpf(1.35, 5.75, u), sin(a) * r))
	_garland(xtree, tp, 0.085)
	for i in 7:
		var a := TAU * i / 7.0 + 0.3
		var g := Toy.make("gift", [Color.WHITE, Color("ffb0b8"), Color("c8ffb0"), Color("fff0a0")][i % 4], randf_range(0.55, 0.9))
		g.position = XTREE + Vector3(cos(a) * 1.45, 0, sin(a) * 1.45)
		g.rotation.y = randf() * TAU
		add_child(g)
	snowman = Toy.make("snowman", Color.WHITE, 1.1)
	snowman.position = SNOWMAN
	snowman.rotation.y = -0.25
	add_child(snowman)
	snow_skel = Toy.skeleton(snowman)
	for q in [Vector3(-5.6, 0, 9.4), Vector3(5.8, 0, 10.0), Vector3(-6.0, 0, -5.4), Vector3(4.6, 0, -7.4)]:
		for sd in [-1.0, 1.0]:
			var c := Toy.make("candy", Color.WHITE, 1.9)
			c.position = q + Vector3(sd * 0.42, 0, 0)
			c.rotation.y = 0.0 if sd < 0.0 else PI
			add_child(c)


## Toca el abeto: cambia el juego de luces, gira la estrella y caen galletas.
func poke_xtree() -> void:
	xtree_k = 1.0
	bulb_mode = (bulb_mode + 1) % 3
	bulb_mat.set_shader_parameter("mode", float(bulb_mode))
	Sfx.play("jingle", XTREE + Vector3(0, 3, 0), 1.0)
	main.fx.burst(XTREE + Vector3(0, 4.5, 0.8), "star", 6)
	for i in 3:
		var a := randf_range(0.2, PI - 0.2)
		main.drop_food("cookie", XTREE + Vector3(cos(a) * 2.2, 3.4, sin(a) * 2.2), Vector3(cos(a) * 1.5, 1.0, sin(a) * 1.5))


func poke_snowman() -> void:
	snow_t = 0.0
	Sfx.play("giggle", SNOWMAN, 1.0, 0.7)
	for i in 10:
		main.fx.sparkle(SNOWMAN + Vector3(randf_range(-0.8, 0.8), 2.2, randf_range(-0.4, 0.8)), Color.WHITE)


## Tras una nevada aparece un muñequito nuevo en la pradera.
func grow_snowman(at: Vector3) -> void:
	var n := Toy.make("snowman", Color.WHITE, 0.62)
	n.position = at
	n.rotation.y = randf_range(-0.6, 0.6)
	add_child(n)
	var full := n.scale
	n.scale = full * 0.01
	n.create_tween().tween_property(n, "scale", full, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	snowmen.append(n)
	if snowmen.size() > 5:
		snowmen.pop_front().queue_free()
	Sfx.play("sparkle", at, 0.9)
	main.cheer_all(at)


func _xmas_step(dt: float) -> void:
	xtree_k = maxf(0.0, xtree_k - dt * 0.6)
	xtree_mat.set_shader_parameter("glow", 0.45 * (1.0 - day_k))
	var sh := sin(t * 26.0) * 0.045 * xtree_k + sin(t * 0.9) * 0.006
	xtree_skel.set_bone_pose_rotation(xtree_skel.find_bone("crown"), Quaternion.from_euler(Vector3(sh * 0.5, 0, sh)))
	xtree_skel.set_bone_pose_rotation(xtree_skel.find_bone("star"), Quaternion.from_euler(Vector3(0, sin(t * 0.8) * 0.5 + xtree_k * xtree_k * 14.0, 0)))
	if snow_t >= 0.0:
		snow_t += dt
	var u := clampf(snow_t / 1.6, 0.0, 1.0) if snow_t >= 0.0 else 1.0
	if u >= 1.0:
		snow_t = -1.0
	var k := sin(u * PI) if snow_t >= 0.0 else 0.0
	var b := func(n: String, r: Vector3) -> void: snow_skel.set_bone_pose_rotation(snow_skel.find_bone(n), Quaternion.from_euler(r))
	b.call("body", Vector3(0, 0, sin(t * 1.4) * 0.03 + sin(t * 13.0) * 0.12 * k))
	b.call("head", Vector3(0, sin(t * 0.7) * 0.35 * (1.0 - k), sin(t * 9.0) * 0.18 * k))
	b.call("armR", Vector3(0, 0, sin(t * 2.0) * 0.12 + (0.5 + sin(t * 16.0) * 0.5) * k))
	b.call("armL", Vector3(0, 0, -sin(t * 2.0 + 1.0) * 0.12 - (0.5 + sin(t * 16.0) * 0.5) * k))
	snow_skel.set_bone_pose_position(snow_skel.find_bone("hat"), Vector3(0, 0.78 + k * 0.75, 0))
	snow_skel.set_bone_pose_rotation(snow_skel.find_bone("hat"), Quaternion.from_euler(Vector3(0, u * TAU * 2.0 if k > 0.0 else 0.0, 0)))
	snow_skel.set_bone_pose_scale(snow_skel.find_bone("mouth"), Vector3.ONE * (0.01 + 0.9 * k))


# ---------- sombras de contacto: oscurecen el suelo bajo casas, juguetes, animales y pelotas

var contact: MultiMesh
var contact_static := 0

func _contacts() -> void:
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.size = Vector2(2, 2)
	var list := []
	for k in HOMES:
		var d: Dictionary = HOMES[k]
		list.append([d.at, d.hx, d.hz, 0.3, 0.95])
	list.append_array([[TREE, 0.35, 0.35, 0.35, 0.8], [SLIDE + Vector3(0, 0, -1.9), 0.6, 0.6, 0.3, 0.6], [SLIDE + Vector3(0, 0, 1.6), 0.5, 0.9, 0.3, 0.7], [TRAMP, 1.2, 1.2, 1.2, 0.85], [BATH, 1.55, 1.55, 1.55, 0.9], [HAY, 0.5, 0.5, 0.2, 0.9], [HAY2, 0.5, 0.5, 0.2, 0.9], [BARN, 2.2, 1.8, 0.3, 0.95]])
	if Toy.xmas:
		list.append_array([[XTREE, 1.7, 1.7, 1.7, 0.9], [SNOWMAN, 0.7, 0.7, 0.7, 0.85]])
	for f in [-1.0, 1.0]:
		list.append([Vector3(0, 0, f * HZ), HX, 0.02, 0.02, 0.45])
		list.append([Vector3(f * HX, 0, 0), 0.02, HZ, 0.02, 0.45])
	contact_static = list.size()
	contact = MultiMesh.new()
	contact.transform_format = MultiMesh.TRANSFORM_3D
	contact.use_custom_data = true
	contact.mesh = q
	contact.instance_count = contact_static + 64
	for i in contact_static:
		_contact(i, list[i][0], list[i][1], list[i][2], list[i][3], list[i][4])
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/contact.gdshader")
	m.render_priority = -1
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = contact
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-40, -1, -50), Vector3(80, 3, 100))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _contact(i: int, at: Vector3, hx: float, hz: float, r: float, k: float) -> void:
	var soft := 0.75 + r * 0.35
	contact.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(hx + soft, 1, hz + soft)), Vector3(at.x, 0.03 + i * 0.0006, at.z)))
	contact.set_instance_custom_data(i, Color(hx, hz, r, k))


func _contact_step() -> void:
	var i := contact_static
	for c: Critter in main.critters + main.extras:
		if not is_instance_valid(c):
			continue
		var r: float = c.def.r * 0.42
		_contact(i, c.position, r, r, r, 0.0 if c.swim or c.floor_y > 0.0 else 0.95 * clampf(1.0 - (c.position.y + c.p.y) * 0.55, 0.0, 1.0))
		i += 1
	for b: Node3D in main.balls + main.foods:
		if i >= contact.instance_count:
			break
		_contact(i, b.position, 0.16, 0.16, 0.16, 0.85 * clampf(1.0 - (b.position.y - 0.4) * 0.6, 0.0, 1.0))
		i += 1
	while i < contact.instance_count:
		_contact(i, Vector3(0, -9, 0), 0.1, 0.1, 0.1, 0.0)
		i += 1


func guests() -> void:
	driver = main.make_critter("bunny", true)
	barn_guest = main.make_critter("chick", true)
	barn_guest.def.scale = 2.6
	barn_guest.def.pitch = 0.8
	barn_guest.visible = false
	hay_guest = main.make_critter("chick", true)
	hay_guest.visible = false
	if Toy.xmas:
		driver.wear("santa")
		barn_guest.wear("antlers")
		hay_guest.wear("santa")


func _weather() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var dm := SphereMesh.new()
	dm.radius = 0.035
	dm.height = 0.42
	dm.radial_segments = 6
	dm.rings = 3
	mm.mesh = dm
	mm.instance_count = 230
	rain_mm = MultiMeshInstance3D.new()
	rain_mm.multimesh = mm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.72, 0.90, 1.0)
	rain_mm.material_override = m
	rain_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain_mm.visible = Toy.xmas
	if Toy.xmas:
		dm.radius = 0.055
		dm.height = 0.11
		mm.instance_count = 420
		m.albedo_color = Color(0.97, 0.99, 1.0)
	add_child(rain_mm)
	rain_snd = AudioStreamPlayer.new()
	rain_snd.stream = Sfx.looped("rain")
	rain_snd.volume_db = -60.0
	add_child(rain_snd)
	var q := QuadMesh.new()
	q.size = Vector2(13.0, 6.4)
	bow_mat = ShaderMaterial.new()
	bow_mat.shader = load("res://shaders/rainbow.gdshader")
	var b := MeshInstance3D.new()
	b.mesh = q
	b.material_override = bow_mat
	b.position = Vector3(0.3, 3.9, -12.3)
	add_child(b)
	bow = b
	for i in 26:
		var f := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.07
		sm.height = 0.14
		sm.radial_segments = 8
		sm.rings = 4
		f.mesh = sm
		var fm := StandardMaterial3D.new()
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.albedo_color = Color("fff59a")
		f.material_override = fm
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.position = Vector3(randf_range(-16, 16), randf_range(0.8, 2.8), randf_range(-20, 20))
		f.set_meta("base", f.position)
		add_child(f)
		flies.append(f)


## Cuerpos sólidos para la física de pelotas y comida.
func _bodies() -> void:
	var sb := StaticBody3D.new()
	sb.physics_material_override = PhysicsMaterial.new()
	sb.physics_material_override.bounce = 0.55
	sb.physics_material_override.friction = 0.7
	add_child(sb)
	var add := func(shape: Shape3D, at: Vector3, r := Vector3.ZERO) -> void:
		var c := CollisionShape3D.new()
		c.shape = shape
		c.position = at
		c.rotation = r
		sb.add_child(c)
	add.call(WorldBoundaryShape3D.new(), Vector3.ZERO)
	var bx := func(x: float, y: float, z: float) -> BoxShape3D:
		var b := BoxShape3D.new()
		b.size = Vector3(x, y, z)
		return b
	for s in [-1.0, 1.0]:       # valla con pared invisible muy alta: nada se escapa del corral
		add.call(bx.call(1.0, 30, 80), Vector3(s * (HX + 0.4), 14, 0))
		add.call(bx.call(80, 30, 1.0), Vector3(0, 14, s * (HZ + 0.4)))
	for k in HOMES:       # el tejado a dos aguas hace rodar lo que cae encima
		var d: Dictionary = HOMES[k]
		add.call(bx.call(d.hx * 2.0, 1.6, d.hz * 2.0), d.at + Vector3(0, 0.8, 0))
		for s in [-1.0, 1.0]:
			add.call(bx.call(d.hx * 1.45, 0.3, d.hz * 2.3), d.at + Vector3(s * d.hx * 0.56, 1.7 + d.hx * 0.25, 0), Vector3(0, 0, -s * 0.6))
	for s in [-1.0, 1.0]:
		add.call(bx.call(0.15, 0.7, 3.9), SLIDE + Vector3(s * 0.60, 1.35, 0.5), Vector3(0.43, 0, 0))
	add.call(bx.call(1.1, 0.2, 4.1), SLIDE + Vector3(0, 1.06, 0.55), Vector3(0.43, 0, 0))
	add.call(bx.call(1.2, 1.8, 1.4), SLIDE + Vector3(0, 0.9, -2.0))
	var tk := CylinderShape3D.new()
	tk.radius = 0.35
	tk.height = 2.0
	add.call(tk, TREE + Vector3(0, 1.0, 0))
	var tp := CylinderShape3D.new()
	tp.radius = 1.35
	tp.height = 0.42
	add.call(tp, TRAMP + Vector3(0, 0.21, 0))
	var tb := CylinderShape3D.new()
	tb.radius = 1.7
	tb.height = 1.0
	add.call(tb, BATH + Vector3(0, 0.5, 0))
	if Toy.xmas:
		var xt := CylinderShape3D.new()
		xt.radius = 0.95
		xt.height = 5.0
		add.call(xt, XTREE + Vector3(0, 2.5, 0))
		add.call(bx.call(1.3, 2.4, 1.3), SNOWMAN + Vector3(0, 1.2, 0))
	add.call(bx.call(1.1, 1.1, 1.1), HAY + Vector3(0, 0.55, 0))
	add.call(bx.call(1.1, 1.1, 1.1), HAY2 + Vector3(0, 0.55, 0))


# ===================================================================== juguetes que reaccionan

func ripple(at: Vector3, k: float) -> void:
	rips[rip_i] = Vector4(at.x - POND.x, at.z - POND.z, t, k)
	rip_i = (rip_i + 1) % 6


func tramp_hit(k: float) -> void:
	tramp_v -= 7.0 * k


## Toca el árbol: tiembla y caen manzanas.
func shake_tree() -> void:
	tree_shake = 1.0
	Sfx.play("leaves", TREE + Vector3(0, 2, 0), 1.0)
	for i in 3:
		var a := randf_range(-0.4, PI + 0.4)
		main.drop_food("apple", TREE + Vector3(cos(a) * 1.2, 2.2, sin(a) * 1.0 + 0.3), Vector3(cos(a) * 1.4, 1.0, sin(a) * 2.0 + 0.6))


## Granero sorpresa: ¡cucú!
func open_barn() -> void:
	if barn_t >= 0.0:
		return
	barn_t = 0.0
	barn_want = 1.0
	Sfx.play("door", BARN, 1.0)


func poke_hay(i: int) -> void:
	hays[i].v -= 5.0
	Sfx.play("drop", HAY, 0.8, 0.8)
	main.fx.dust(hays[i].n.position + Vector3(0, 0.9, 0), 1.0)
	if hay_t < 0.0:
		hay_t = 0.0
		hay_guest.position = hays[i].n.position


func start_tractor() -> void:
	Sfx.play("horn", tractor.global_position, 1.0)
	driver.say(0.8)
	drive = 26.0


func plant(at: Vector3) -> void:
	if zone_free(at):
		var n := Node3D.new()
		var what := "flower"
		if Toy.xmas:
			what = ["candy", "fir_far", "flower"].pick_random()
		var m := MeshInstance3D.new()
		m.mesh = flower_mesh if what == "flower" else Toy.mesh(what)
		var mt := ShaderMaterial.new()
		mt.shader = load("res://shaders/toy.gdshader")
		if what == "flower":
			mt.set_shader_parameter("tint", [Color("ffffff"), Color("ff9ab8"), Color("ffdf6b"), Color("bfa8ff"), Color("9ad8ff"), Color("ffb078")].pick_random())
		m.material_override = mt
		m.scale = Vector3.ONE * randf_range(1.5, 2.1) * {"flower": 1.0, "candy": 0.65, "fir_far": 0.13}[what]
		n.add_child(m)
		n.position = Vector3(at.x, 0, at.z)
		n.rotation.y = randf() * TAU
		n.scale = Vector3.ONE * 0.01
		add_child(n)
		n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		flowers.append(n)
		if flowers.size() > 60:
			var o: Node3D = flowers.pop_front()
			var tw := o.create_tween()
			tw.tween_property(o, "scale", Vector3.ONE * 0.01, 0.4)
			tw.tween_callback(o.queue_free)
	# cada columna del corral es una nota: tocar el suelo es tocar música
	var i := clampi(int((at.x + HX) / (2.0 * HX) * SCALE_C.size()), 0, SCALE_C.size() - 1)
	Sfx.play("note", at, 0.9, pow(2.0, (SCALE_C[i] + (0 if at.z > 0.0 else 0)) / 12.0) * (0.5 if main.night else 1.0) * 1.0)
	for k in 3:
		main.fx.sparkle(at)


## Especie de la casa en la que está el punto ("" si está fuera). margin < 0: solo el interior.
static func home_near(p: Vector3, margin: float) -> String:
	for k in HOMES:
		var d: Dictionary = HOMES[k]
		if absf(p.x - d.at.x) < d.hx + margin and absf(p.z - d.at.z) < d.hz + margin:
			return k
	return ""


func zone_free(p: Vector3) -> bool:
	if absf(p.x) > HX - 0.4 or absf(p.z) > HZ - 0.4:
		return false
	for f: Node3D in flowers:
		if f.position.distance_to(Vector3(p.x, 0, p.z)) < 0.55:
			return false
	if Toy.xmas and (Vector2(p.x - XTREE.x, p.z - XTREE.z).length() < 2.6 or p.distance_to(SNOWMAN) < 1.3):
		return false
	if Vector2(p.x - BATH.x, p.z - BATH.z).length() < BATH_R + 0.4:
		return false
	return Vector2(p.x - POND.x, p.z - POND.z).length() > POND_R + 0.3 and Vector2(p.x - TRAMP.x, p.z - TRAMP.z).length() > 1.6 \
		and home_near(p, 0.35) == "" and not (absf(p.x - SLIDE.x) < 0.8 and absf(p.z - SLIDE.z) < 2.9)


func start_rain() -> void:
	rain = 13.0
	bow_t = 0.0
	rain_mm.visible = true
	if not rain_snd.playing and not Toy.xmas:
		rain_snd.play()


# ===================================================================== bucle

## Punto de la pista del tractor a distancia d (rectángulo redondeado).
func track_pose(d: float) -> Array:
	const R := 4.0
	var a := TRACK.x - R
	var b := TRACK.y - R
	var segs := [[2 * a, 0], [PI * R / 2, 1], [2 * b, 2], [PI * R / 2, 3], [2 * a, 4], [PI * R / 2, 5], [2 * b, 6], [PI * R / 2, 7]]
	var total := 4 * a + 4 * b + TAU * R
	d = fposmod(d, total)
	var p := Vector3(-a, 0, TRACK.z + TRACK.y)
	var h := PI / 2
	for s in segs:
		var l: float = s[0]
		if d <= l or s[1] == 7:
			if s[1] % 2 == 0:
				return [p + Vector3(sin(h), 0, cos(h)) * d, h]
			var u := d / R
			var c := p + Vector3(cos(h), 0, -sin(h)) * R
			var h2 := h + u
			return [c - Vector3(cos(h2), 0, -sin(h2)) * R, h2]
		d -= l
		if s[1] % 2 == 0:
			p += Vector3(sin(h), 0, cos(h)) * l
		else:
			var c2 := p + Vector3(cos(h), 0, -sin(h)) * R
			h += PI / 2
			p = c2 - Vector3(cos(h), 0, -sin(h)) * R
	return [p, h]


func _process(dt: float) -> void:
	if not built or driver == null:
		return
	dt = minf(dt, 0.05)
	t += dt
	_sky(dt)
	water.set_shader_parameter("rip", PackedVector4Array(rips))
	water.set_shader_parameter("now", t)
	if bathers > 0:
		if fmod(t, 0.06) < dt:       # ducha
			var a := randf() * TAU
			main.fx.shower(BATH + Vector3(cos(a) * 0.32, 3.2, sin(a) * 0.32))
		if fmod(t, 0.5) < dt:
			main.fx.foam(BATH + Vector3(randf_range(-1.1, 1.1), 1.0, randf_range(-1.1, 1.1)))
	# muelle de la cama elástica
	tramp_v += -tramp_y * 260.0 * dt
	tramp_v *= exp(-6.0 * dt)
	tramp_y = clampf(tramp_y + tramp_v * dt, -0.36, 0.25)
	tramp_skel.set_bone_pose_position(tramp_skel.find_bone("mat"), Vector3(0, 0.42 + tramp_y, 0))
	# árbol
	tree_shake = maxf(0.0, tree_shake - dt * 1.1)
	var sh := sin(t * 34.0) * 0.07 * tree_shake + sin(t * 1.3) * 0.012
	tree_skel.set_bone_pose_rotation(tree_skel.find_bone("crown"), Quaternion.from_euler(Vector3(sh * 0.6, 0, sh)))
	# cada tejado se levanta (con rebote) cuando hay alguien dentro, y de noche las casas brillan
	var busy_home := {}
	for c: Critter in main.critters:
		if c.position.y < 1.4:
			busy_home[home_near(c.position, -0.12)] = true
	for k in homes:
		var h: Dictionary = homes[k]
		h.v += ((1.0 if busy_home.has(k) else 0.0) - h.open) * 60.0 * dt
		h.v *= exp(-9.0 * dt)
		h.open += h.v * dt
		h.skel.set_bone_pose_rotation(h.roof, Quaternion.from_euler(Vector3(-1.5 * h.open, 0, 0)))
		h.mat.set_shader_parameter("glow", 0.42 * (1.0 - day_k))
	for h in hays:
		h.v += -h.k * 190.0 * dt
		h.v *= exp(-8.0 * dt)
		h.k += h.v * dt
		h.n.scale = Vector3(1.05 * (1.0 - h.k * 0.5), 1.05 * (1.0 + h.k), 1.05 * (1.0 - h.k * 0.5))
	_surprises(dt)
	_contact_step()
	if Toy.xmas:
		_xmas_step(dt)
	sun.directional_shadow_max_distance = clampf(main.cam_d * 1.62 + 2.0, 26.0, 130.0)
	_tractor(dt)
	_rain(dt)
	for c: Node3D in clouds:
		c.position.x += dt * 0.35
		if c.position.x > 36.0:
			c.position.x = -36.0
	for i in butterflies.size():
		var b: Node3D = butterflies[i]
		var u := t * 0.32 + i * 2.1
		var np := Vector3(sin(u * 1.3 + i) * 7.0, 1.5 + sin(u * 3.1) * 0.5, cos(u) * 8.5 + 0.5)
		b.rotation = Vector3(0.35, atan2(np.x - b.position.x, np.z - b.position.z), 0)
		b.position = np
		b.visible = day_k > 0.4 and rain_k < 0.3 and not Toy.xmas
		var f := sin(t * 17.0 + i) * 0.95
		b.get_child(0).rotation.z = -f
		b.get_child(1).rotation.z = f
	for i in flies.size():
		var f: MeshInstance3D = flies[i]
		f.visible = day_k < 0.45 and not Toy.xmas
		f.position = f.get_meta("base") + Vector3(sin(t * 0.6 + i) * 0.9, sin(t * 1.1 + i * 2.0) * 0.35, cos(t * 0.5 + i * 1.3) * 0.9)
		f.scale = Vector3.ONE * (0.4 + 0.8 * maxf(0.0, sin(t * 2.2 + i * 1.7)))


func _sky(dt: float) -> void:
	day_k = move_toward(day_k, 0.0 if main.night else (0.12 if dusk_event else 1.0), dt * 0.42)
	var k := smoothstep(0.0, 1.0, day_k)
	var dusk := 1.0 - absf(k * 2.0 - 1.0)
	var grey := rain_k * k
	sun.rotation_degrees = Vector3(lerpf(-42, -50, k), lerpf(-60, 66, k), 0)
	sun.light_color = Color("8fa8ff").lerp(Color("fff0d2"), k).lerp(Color("ffab6b"), dusk * 0.7)
	sun.light_energy = lerpf(0.42, 0.92, k) * (1.0 - grey * 0.35)
	fill.light_energy = lerpf(0.04, 0.10, k)
	env.ambient_light_color = Color("5d6fc4").lerp(Color("cfe4ff"), k).lerp(Color("ffb9a0"), dusk * 0.5)
	env.ambient_light_energy = lerpf(0.70, 0.44, k)
	var top := Color("1c2560").lerp(Color("55b4f7"), k).lerp(Color("8d7fd6"), dusk * 0.5).lerp(Color("9db7c9"), grey * 0.7)
	var hor := Color("5a5aa8").lerp(Color("d9f3ff"), k).lerp(Color("ffb48a"), dusk * 0.8).lerp(Color("cfdce4"), grey * 0.7)
	if Toy.xmas:
		top = top.lerp(Color("7fb2e8"), 0.45 * k)
		hor = hor.lerp(Color("eaf4ff"), 0.6 * k)
		sun.light_color = sun.light_color.lerp(Color("ffe6cf"), 0.5 * k)
		sun.light_color = sun.light_color.lerp(Color("c9cfe6"), 0.75 * (1.0 - k))
		env.ambient_light_color = env.ambient_light_color.lerp(Color("8f97c4"), 0.8 * (1.0 - k))
		env.ambient_light_energy *= lerpf(0.72, 1.0, k)
		sun.light_energy *= 0.94
	sky.set_shader_parameter("top", top)
	sky.set_shader_parameter("hor", hor)
	sky.set_shader_parameter("night", 1.0 - k)
	env.fog_light_color = hor
	lamp.light_energy = 2.6 * (1.0 - k)
	RenderingServer.global_shader_parameter_set("daylight", k)
	RenderingServer.global_shader_parameter_set("wind", 1.0 + rain_k * 1.2)


func _surprises(dt: float) -> void:
	if barn_t >= 0.0:
		barn_t += dt
		var u := barn_t
		if u > 0.35 and not barn_guest.visible:
			barn_guest.visible = true
			barn_guest.position = BARN + Vector3(0, 0, 0.6)
			barn_guest.heading = 0.0
			barn_guest.do_now("cheer", 2.6)
			barn_guest.act = "cheer"
			barn_guest.act_len = 2.6
			barn_guest.act_t = 2.6
			barn_guest.say(1.0)
			Sfx.play("fanfare", BARN, 0.8)
			main.fx.confetti(BARN + Vector3(0, 1.6, 2.6), 40)
			main.cheer_all(BARN)
		barn_guest.position.z = BARN.z + 0.6 + 2.0 * (smoothstep(0.35, 0.75, u) - smoothstep(3.0, 3.5, u))
		if u > 3.3:
			barn_want = 0.0
		if u > 4.2:
			barn_guest.visible = false
			barn_t = -1.0
			Sfx.play("door", BARN, 0.7, 0.9)
	barn_open = lerpf(barn_open, barn_want, minf(1.0, dt * 9.0))
	barn_skel.set_bone_pose_rotation(barn_skel.find_bone("doorL"), Quaternion.from_euler(Vector3(0, -1.9 * barn_open, 0)))
	barn_skel.set_bone_pose_rotation(barn_skel.find_bone("doorR"), Quaternion.from_euler(Vector3(0, 1.9 * barn_open, 0)))
	if hay_t >= 0.0:
		hay_t += dt
		var y := -0.6 + 1.6 * smoothstep(0.1, 0.3, hay_t) + 0.25 * sin(clampf((hay_t - 0.2) / 0.35, 0, 1) * PI) - 1.6 * smoothstep(1.9, 2.2, hay_t)
		if hay_t - dt < 0.12 and hay_t >= 0.12:
			hay_guest.say(1.0)
			hay_guest.heading = 0.4
			hay_guest.act = "wave"
			hay_guest.act_len = 2.0
			hay_guest.act_t = 2.0
			hay_guest.emote("heart")
		hay_guest.visible = hay_t < 2.3
		hay_guest.position.y = y
		if hay_t > 2.4:
			hay_t = -1.0


func _tractor(dt: float) -> void:
	drive = maxf(0.0, drive - dt)
	track_v = lerpf(track_v, 3.4 if drive > 0.0 else 0.0, minf(1.0, dt * 1.4))
	track_d += track_v * dt
	var a := track_pose(track_d)
	var c := track_pose(track_d - 2.75)
	var bump := absf(sin(t * 13.0)) * 0.035 * minf(1.0, track_v)
	tractor.position = a[0] + Vector3(0, bump, 0)
	tractor.rotation = Vector3(0, a[1], sin(t * 11.0) * 0.015 * track_v)
	cart.position = c[0] + Vector3(0, absf(sin(t * 12.0 + 1.0)) * 0.03 * minf(1.0, track_v), 0)
	cart.rotation.y = c[1]
	for w in [["wheelBL", 0.56], ["wheelBR", 0.56], ["wheelFL", 0.35], ["wheelFR", 0.35]]:
		tractor_skel.set_bone_pose_rotation(tractor_skel.find_bone(w[0]), Quaternion(Vector3.RIGHT, fposmod(track_d / w[1], TAU)))
	for w in ["wheelBL", "wheelBR"] if cart_skel else []:
		cart_skel.set_bone_pose_rotation(cart_skel.find_bone(w), Quaternion(Vector3.RIGHT, fposmod(track_d / 0.41, TAU)))
	if driver:
		driver.position = tractor.position + tractor.basis * Vector3(0, 0.95, -0.42)
		driver.heading = a[1]
	engine.position = tractor.position
	engine.volume_db = linear_to_db(maxf(0.001, track_v / 3.4)) - 14.0
	engine.pitch_scale = 0.8 + track_v * 0.09
	if track_v > 0.05 and not engine.playing:
		engine.play()
	elif track_v < 0.03 and engine.playing:
		engine.stop()
	if track_v > 1.0 and fmod(t, 0.4) < dt:
		main.fx.dust(tractor.position + tractor.basis * Vector3(0.24, 1.7, 0.7), 0.6)


var rain_was := false

func _rain(dt: float) -> void:
	rain_was = rain_k > 0.0
	rain = maxf(0.0, rain - dt)
	rain_k = move_toward(rain_k, 1.0 if rain > 0.0 else 0.0, dt * 0.7)
	if rain_mm.visible:
		var mm := rain_mm.multimesh
		for i in mm.instance_count:
			var on := i < mm.instance_count * (maxf(rain_k, 0.35) if Toy.xmas else rain_k)
			var x := fposmod(i * 7.31, 19.0) - 9.5
			var z := fposmod(i * 3.77, 27.0) - 13.5
			x += main.cam_at.x
			z += main.cam_at.z
			var y := fposmod(9.0 - t * (13.0 + i % 5) - i * 1.37, 10.0)
			if Toy.xmas:      # copos: caen despacio y se mecen
				y = fposmod(9.0 - t * (1.0 + (i % 7) * 0.16) * (1.0 + rain_k * 1.3) - i * 1.37, 10.0)
				x += sin(t * 0.9 + i) * 0.5
				z += cos(t * 0.7 + i * 1.7) * 0.4
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3(x, y, z) if on else Vector3(0, -50, 0)))
		if fmod(t, 0.14) < dt and rain_k > 0.4 and not Toy.xmas:
			ripple(POND + Vector3(randf_range(-1.3, 1.3), 0, randf_range(-1.3, 1.3)), 0.8)
		if fmod(t, 1.5) < dt and rain > 0.0:
			var p: Vector3 = main.cam_at + Vector3(randf_range(-5, 5), 0, randf_range(-7, 7))
			if zone_free(p):
				plant(p)
		rain_snd.volume_db = linear_to_db(maxf(0.001, rain_k)) - 12.0
		if rain_k <= 0.0 and (rain_was or not Toy.xmas):
			rain_mm.visible = Toy.xmas
			rain_snd.stop()
			if Toy.xmas:
				for i in 12:
					var p := Vector3(clampf(main.cam_at.x + randf_range(-4.5, 4.5), -HX + 1.5, HX - 1.5), 0, clampf(main.cam_at.z + randf_range(-4, 5), -HZ + 1.5, HZ - 1.5))
					if zone_free(p) and home_near(p, 1.0) == "":
						grow_snowman(p)
						break
			else:
				bow_t = 14.0
			if not main.night and not Toy.xmas:
				Sfx.ui("sparkle", 0.7)
				main.cheer_all(Vector3(0, 6, -20))
	bow_t = maxf(0.0, bow_t - dt)
	bow_k = move_toward(bow_k, 1.0 if bow_t > 0.0 and not main.night else 0.0, dt * 0.55)
	bow_mat.set_shader_parameter("amount", bow_k)
	if bow_k <= 0.01:
		bow.position = Vector3(main.cam_at.x, 3.9, main.cam_at.z - 9.5)

