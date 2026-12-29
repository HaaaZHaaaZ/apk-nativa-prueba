extends Node3D
## Solo desarrollo: renderiza los iconos de los botones y el de la app con los modelos del juego.
var cam: Camera3D
var vp: SubViewport
func _ready() -> void:
	vp = SubViewport.new(); vp.size = Vector2i(256, 256); vp.transparent_bg = true; vp.msaa_3d = Viewport.MSAA_8X; vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; add_child(vp)
	var env := Environment.new(); env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.92, 0.94, 1.0); env.ambient_light_energy = 1.5
	var we := WorldEnvironment.new(); we.environment = env; vp.add_child(we)
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-42, -28, 0); s.light_energy = 1.5; vp.add_child(s)
	cam = Camera3D.new(); cam.fov = 24; vp.add_child(cam)
	for q in [["apple", "apple", Vector3(0.25, 0.5, 0)], ["carrot", "carrot", Vector3(0.9, 2.2, 0.35)], ["corn", "corn", Vector3(0.9, 0.7, 0.3)], ["note", "music", Vector3(0, 0.35, 0)],
			["icon_rain", "rain", Vector3(0.1, 0.2, 0)], ["icon_moon", "moon", Vector3(0, 0.25, 0)], ["icon_sun", "sun", Vector3.ZERO], ["house", "home", Vector3(0.35, 0.55, 0)], ["star", "star", Vector3(0, 0.3, 0)], ["icon_speaker", "speaker", Vector3.ZERO], ["icon_update", "update", Vector3.ZERO], ["icon_gear", "gear", Vector3(0.1, 0.25, 0)], ["cookie", "cookie", Vector3(1.35, 0, 0)], ["icon_snow", "snow", Vector3(0, 0.3, 0)]]:
		await snap(Toy.make(q[0]), q[2], q[1])
	var ball := MeshInstance3D.new(); ball.mesh = SphereMesh.new(); var m := ShaderMaterial.new(); m.shader = load("res://shaders/ball.gdshader"); ball.material_override = m
	await snap(ball, Vector3(0.75, 0.5, 0.35), "ball")
	var bs := Node3D.new()
	for b in [[Vector3(-0.22, -0.16, 0), 0.62], [Vector3(0.38, 0.28, 0.1), 0.40], [Vector3(0.34, -0.42, 0.1), 0.24]]:
		var mi := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = b[1]; sm.height = b[1] * 2; mi.mesh = sm; mi.position = b[0]
		var st := ShaderMaterial.new(); st.shader = Shader.new()
		st.shader.code = "shader_type spatial; render_mode unshaded; void fragment(){ float f=1.0-clamp(dot(NORMAL,VIEW),0.0,1.0); vec3 rb=0.6+0.4*cos(6.28*(f*0.9+NORMAL.y*0.35+vec3(0.0,0.33,0.67))); float hi=smoothstep(0.93,0.95,dot(NORMAL,normalize(vec3(-0.5,0.6,0.62)))); ALBEDO=mix(vec3(0.88,0.97,1.0),rb,smoothstep(0.1,0.9,f))+hi; ALPHA=clamp(0.42+f*0.75+hi,0.0,1.0); }"
		mi.material_override = st; bs.add_child(mi)
	await snap(bs, Vector3.ZERO, "bubbles")
	# icono de la app: la cerdita con corona de flores
	vp.size = Vector2i(512, 512)
	for fg in [false, true]:
		var pg := Node3D.new(); var p := Toy.make("pig"); pg.add_child(p); var h := Toy.make("hat_flower", Color.WHITE, 1.35); h.position = Vector3(0, 1.40, 0.42); pg.add_child(h)
		var sk := Toy.skeleton(p); sk.set_bone_pose_scale(sk.find_bone("mouth"), Vector3(0.9, 0.7, 1))
		if not fg:
			env.background_mode = Environment.BG_COLOR; env.background_color = Color("8fdcff"); vp.transparent_bg = false
		else:
			env.background_mode = Environment.BG_CLEAR_COLOR; vp.transparent_bg = true; vp.size = Vector2i(432, 432)
		vp.add_child(pg); pg.rotation = Vector3(0.05, 0.42, 0)
		cam.look_at_from_position(Vector3(0, 1.15, 7.0) if not fg else Vector3(0, 1.05, 10.2), Vector3(0.10, 0.93, 0)); cam.fov = 18
		for i in 6: await get_tree().process_frame
		vp.get_texture().get_image().save_png("res://icon.png" if not fg else "res://icon_foreground.png")
		pg.queue_free(); await get_tree().process_frame
	env.background_mode = Environment.BG_CLEAR_COLOR; vp.transparent_bg = true; vp.size = Vector2i(640, 640)
	for hat in ["flower", "santa"]:
		var mg := Node3D.new(); var mp := Toy.make("pig"); mg.add_child(mp)
		var hh := Toy.make("hat_" + hat, Color.WHITE, 1.35 if hat == "flower" else 1.9); hh.position = Vector3(0, 1.40, 0.42); mg.add_child(hh)
		var ms := Toy.skeleton(mp); ms.set_bone_pose_scale(ms.find_bone("mouth"), Vector3(0.9, 0.7, 1))
		vp.add_child(mg); mg.rotation = Vector3(0.05, 0.42, 0); cam.look_at_from_position(Vector3(0, 1.1, 7.6), Vector3(0.06, 0.96, 0)); cam.fov = 18
		for i in 6: await get_tree().process_frame
		var im := vp.get_texture().get_image(); var ur := im.get_used_rect(); im = im.get_region(ur)
		var sq := maxi(ur.size.x, ur.size.y); var o := Image.create(sq, sq, false, Image.FORMAT_RGBA8); o.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i((sq - ur.size.x) / 2, sq - ur.size.y))
		o.resize(512, 512, Image.INTERPOLATE_LANCZOS); o.save_png("res://icons/mascot%s.png" % ("" if hat == "flower" else "_xmas"))
		mg.queue_free(); await get_tree().process_frame
	var bg := Image.create(432, 432, false, Image.FORMAT_RGB8); bg.fill(Color("8fdcff")); bg.save_png("res://icon_background.png")
	get_tree().quit()
func snap(n: Node3D, r: Vector3, name: String) -> void:
	var piv := Node3D.new(); vp.add_child(piv); piv.rotation = r; piv.add_child(n)
	var bb := AABB(); var first := true
	var list := n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D: list.append(n)
	for mi: MeshInstance3D in list:
		var b := (piv.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb() if mi.skin == null else mi.mesh.get_aabb()
		bb = b if first else bb.merge(b); first = false
	n.position -= bb.get_center()
	cam.fov = 24; cam.position = Vector3(0, 0, bb.size.length() * 0.5 / tan(deg_to_rad(12)) * 0.98); cam.rotation = Vector3.ZERO
	for i in 5: await get_tree().process_frame
	var im := vp.get_texture().get_image(); var ur := im.get_used_rect()
	var sq := maxi(ur.size.x, ur.size.y) + 6
	var out := Image.create(sq, sq, false, Image.FORMAT_RGBA8); out.blit_rect(im, ur, Vector2i((sq - ur.size.x) / 2, (sq - ur.size.y) / 2))
	out.resize(192, 192, Image.INTERPOLATE_LANCZOS); out.save_png("res://icons/%s.png" % name)
	piv.queue_free(); await get_tree().process_frame
