class_name Toy
## Fábrica de objetos esculpidos: carga models/<nombre>.glb con el material de juguete.

static var _shader: Shader
static var _mats := {}


static func material(tint := Color.WHITE, shared := true) -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://shaders/toy.gdshader")
	if shared and _mats.has(tint):
		return _mats[tint]
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("tint", tint)
	if shared:
		_mats[tint] = m
	return m


static func make(name: String, tint := Color.WHITE, scl := 1.0) -> Node3D:
	var n: Node3D = (load("res://models/%s.glb" % name) as PackedScene).instantiate()
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = material(tint)
	n.scale = Vector3.ONE * scl
	return n


static func mesh(name: String) -> Mesh:
	var n: Node3D = (load("res://models/%s.glb" % name) as PackedScene).instantiate()
	var m: Mesh = (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	n.free()
	return m


static func skeleton(n: Node3D) -> Skeleton3D:
	return n.find_children("*", "Skeleton3D", true, false)[0]


## Muchas copias en un solo dibujo (hierba, flores, valla...).
static func scatter(name: String, xf: Array, mat: Material, colors := []) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh(name)
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	return mi
