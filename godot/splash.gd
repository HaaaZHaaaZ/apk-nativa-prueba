extends Node
## Pantalla de inicio: la cerdita, el título y el número de versión, mientras se construye la granja.
## También decide el tema: del 1 de diciembre al 8 de enero es Navidad (se pone y se quita solo).

const MIN_TIME := 2.6

var layer: CanvasLayer
var pig: TextureRect
var dots: Array = []
var flakes: Array = []
var root: Control
var t := 0.0


static func is_xmas(d: Dictionary) -> bool:
	return d.month == 12 or (d.month == 1 and d.day <= 8)


func _ready() -> void:
	Toy.xmas = is_xmas(Time.get_date_dict_from_system())
	var fast := false
	var snap := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--xmas="):
			Toy.xmas = a.ends_with("1")
		elif a.begins_with("--splash="):
			snap = a.trim_prefix("--splash=")
		elif a.begins_with("--shot=") or a.begins_with("--test") or a == "--play":
			fast = true
	_draw_all()
	for i in 3:
		await get_tree().process_frame
	if snap != "":
		t = 1.0
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(snap)
		get_tree().quit()
		return
	var game: Node = load("res://game.tscn").instantiate()
	get_tree().root.add_child(game)
	if not game.playable:
		await game.loaded
	get_tree().current_scene = game
	if not fast and t < MIN_TIME:
		await get_tree().create_timer(MIN_TIME - t).timeout
	if not fast:
		var tw := create_tween()
		tw.tween_property(root, "modulate:a", 0.0, 0.45)
		await tw.finished
	layer.queue_free()
	queue_free()


func _label(text: String, size: int, col: Color, outline: Color, ow: int, w: int) -> Label:
	var l := Label.new()
	var f := FontVariation.new()
	f.base_font = load("res://fonts/Fredoka.ttf")
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w}
	l.text = text
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", ow)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(l)
	return l


func _draw_all() -> void:
	layer = CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	var vs := get_viewport().get_visible_rect().size
	var top := Color("26367f") if Toy.xmas else Color("5bbcf7")
	var low := Color("6f8fe0") if Toy.xmas else Color("c9f0ff")
	var g := Gradient.new()
	g.set_color(0, top)
	g.set_color(1, low)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_to = Vector2(0, 1)
	var bg := TextureRect.new()
	bg.texture = gt
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(bg)
	if Toy.xmas:
		for i in 46:
			var f := Panel.new()
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(1, 1, 1, randf_range(0.5, 1.0))
			sb.set_corner_radius_all(20)
			f.add_theme_stylebox_override("panel", sb)
			var r := randf_range(5, 15)
			f.size = Vector2(r, r)
			root.add_child(f)
			flakes.append([f, randf() * vs.x, randf() * vs.y, randf_range(50, 120), randf() * TAU])
	var hill := Panel.new()       # suelo redondeado: hierba o nieve
	var hs := StyleBoxFlat.new()
	hs.bg_color = Color("eef6ff") if Toy.xmas else Color("7fd257")
	hs.set_corner_radius_all(int(vs.x))
	hs.corner_detail = 40
	hill.add_theme_stylebox_override("panel", hs)
	hill.size = Vector2(vs.x * 1.9, vs.x * 1.9)
	var u := minf(vs.x, vs.y)
	hill.position = Vector2(vs.x / 2.0 - hill.size.x / 2.0, vs.y * 0.5 + u * 0.16)
	root.add_child(hill)
	pig = TextureRect.new()
	pig.texture = load("res://icons/mascot_xmas.png" if Toy.xmas else "res://icons/mascot.png")
	pig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pig.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pig.size = Vector2.ONE * u * 0.72
	pig.position = Vector2(vs.x / 2.0, vs.y * 0.5) - pig.size * Vector2(0.5, 0.56)
	pig.pivot_offset = pig.size * Vector2(0.5, 0.95)
	root.add_child(pig)
	var ti := _label("Cerdito Juguetón", int(u * 0.118), Color("ff6f91"), Color.WHITE, int(u * 0.045), 700)
	ti.size = Vector2(vs.x, u * 0.18)
	ti.position = Vector2(0, vs.y * 0.5 - u * 0.66 if vs.y > vs.x else u * 0.02)
	var y := vs.y * 0.5 + u * 0.40
	for i in 3:
		var d := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = [Color("ff5c6c"), Color("ffb52e"), Color("4db4ff")][i]
		sb.set_corner_radius_all(40)
		d.add_theme_stylebox_override("panel", sb)
		d.size = Vector2.ONE * u * 0.035
		d.pivot_offset = d.size / 2.0
		d.position = Vector2(vs.x / 2.0 + (i - 1) * u * 0.065 - d.size.x / 2.0, y)
		d.set_meta("y", d.position.y)
		root.add_child(d)
		dots.append(d)
	var v := _label("versión %s" % str(Engine.get_meta("version", ProjectSettings.get_setting("application/config/version", ""))), int(u * 0.05), Color("5b6fae") if Toy.xmas else Color("3f8f3a"), Color(1, 1, 1, 0.0), 0, 600)
	v.size = Vector2(vs.x, u * 0.08)
	v.position = Vector2(0, vs.y - u * 0.15)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	t += dt
	if pig == null or not is_instance_valid(layer):
		return
	var b := absf(sin(t * 3.4))
	pig.scale = Vector2(1.03 - b * 0.05, 0.96 + b * 0.07)
	pig.rotation = sin(t * 1.7) * 0.035
	for i in dots.size():
		dots[i].position.y = dots[i].get_meta("y") - maxf(0.0, sin(t * 6.0 - i * 0.7)) * 22.0
	var h := get_viewport().get_visible_rect().size.y
	for f in flakes:
		f[2] = fposmod(f[2] + f[3] * dt, h + 20.0)
		f[0].position = Vector2(f[1] + sin(t + f[4]) * 24.0, f[2] - 20.0)
