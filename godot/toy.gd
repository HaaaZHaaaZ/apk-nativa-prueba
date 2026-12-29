class_name Toy
## Fábrica de objetos esculpidos: carga models/<nombre>.glb con el material de juguete.

static var _shader: Shader
static var _mats := {}
static var xmas := false      # tema navideño (lo decide splash.gd por la fecha)


static func material(tint := Color.WHITE, shared := true, snowy := false) -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://shaders/toy.gdshader")
	var key := [tint, snowy]
	if shared and _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("tint", tint)
	if snowy and xmas:
		m.set_shader_parameter("snow", 1.0)
	if shared:
		_mats[key] = m
	return m


static func make(name: String, tint := Color.WHITE, scl := 1.0, snowy := false) -> Node3D:
	var n: Node3D = (load("res://models/%s.glb" % name) as PackedScene).instantiate()
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = material(tint, true, snowy)
	n.scale = Vector3.ONE * scl
	return n


static func mesh(name: String) -> Mesh:
	var n: Node3D = (load("res://models/%s.glb" % name) as PackedScene).instantiate()
	var m: Mesh = (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	n.free()
	return m


static func skeleton(n: Node3D) -> Skeleton3D:
	return n.find_children("*", "Skeleton3D", true, false)[0]


## Muchas copias en pocos dibujos (hierba, flores, valla...). Se reparten en parcelas para que
## la cámara solo dibuje las que ve.
static func scatter(name: String, xf: Array, mat: Material, colors := [], shadows := true, cell := 13.0) -> Node3D:
	var root := Node3D.new()
	var ms := mesh(name)
	var lots := {}
	for i in xf.size():
		var o: Vector3 = xf[i].origin
		var k := Vector2i(floori(o.x / cell), floori(o.z / cell))
		if not lots.has(k):
			lots[k] = []
		lots[k].append(i)
	for k in lots:
		var ids: Array = lots[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = not colors.is_empty()
		mm.mesh = ms
		mm.instance_count = ids.size()
		for j in ids.size():
			mm.set_instance_transform(j, xf[ids[j]])
			if mm.use_colors:
				mm.set_instance_color(j, colors[ids[j]])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root
