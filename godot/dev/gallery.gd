extends Node3D
## Solo desarrollo: hoja de contactos de los modelos.  godot res://dev/gallery.tscn -- --shot=x.png --set=animals
func _ready() -> void:
	var sets := {"animals": ["pig", "piglet", "piglet_spot", "sheep", "cow", "pony", "hen", "chick", "duck", "bunny", "puppy"],
		"props": ["tree", "bush", "flower", "tuft", "rock", "cloud", "fence", "house", "barn", "slide", "trampoline", "tractor", "cart", "gift", "haybale"], "homes": ["house", "home_cow", "home_pony", "home_sheep", "home_hen", "home_duck", "home_puppy", "home_bunny"],
		"events": ["penguin", "dino", "deer", "santa", "egg", "ufo", "airballoon", "bath"],
		"small": ["apple", "carrot", "corn", "balloon", "lily", "star", "heart", "note", "hat_party", "hat_crown", "hat_flower", "hat_bow", "hat_top"]}
	var which := "animals"
	var yaw := 0.45
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--set="): which = a.substr(6)
		if a.begins_with("--shot="): shot = a.substr(7)
		if a.begins_with("--yaw="): yaw = float(a.substr(6))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.85, 0.75)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.9, 1.0)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-50, 30, 0); s.light_energy = 1.1; s.shadow_enabled = true; add_child(s)
	var names: Array = sets[which]
	var cols := 4
	var cell := 3.0
	for i in names.size():
		var n := Toy.make(names[i])
		var bb := AABB()
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false): bb = bb.merge(mi.mesh.get_aabb())
		var piv := Node3D.new()
		add_child(piv)
		piv.add_child(n)
		n.position = -bb.get_center()
		piv.scale = Vector3.ONE * 2.3 / maxf(bb.size.y, maxf(bb.size.x, bb.size.z) * 0.9)
		piv.rotation = Vector3(0.15, yaw, 0)
		piv.position = Vector3((i % cols - (cols - 1) / 2.0) * cell, -(i / cols) * cell, 0)
	var rows := ceili(names.size() / float(cols))
	var c := Camera3D.new(); c.projection = Camera3D.PROJECTION_ORTHOGONAL; c.size = rows * cell; add_child(c)
	c.position = Vector3(0, -(rows - 1) * cell / 2.0, 20)
	for i in 12: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(shot)
	get_tree().quit()
