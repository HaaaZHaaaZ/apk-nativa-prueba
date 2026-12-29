class_name Ui
extends CanvasLayer
## Interfaz sin texto que leer: botones enormes de gelatina con iconos 3D, anillo de estrellas
## hasta el próximo regalo, tarjeta con el nombre del animal (para decirlo juntos) y portada.
##
## Señal: pressed(nombre)  food | bubbles | ball | music | rain | day | home | mute | update
## Funciones: set_food, set_progress, set_night, set_muted, set_home, name_card, ripple, open

signal pressed(name: String)

const FONT := preload("res://fonts/Fredoka.ttf")
const COLORS := {
	"food": Color("ff7f7a"), "bubbles": Color("58c4f5"), "ball": Color("ffb83d"), "music": Color("b18cf5"), "rain": Color("62cf8d"),
	"day": Color("5a63c9"), "home": Color("ff9ac0"), "star": Color("fff2c4"), "mute": Color("a9b4c8"), "update": Color("5cc96a"),
}

var root: Control
var dock: Control
var btn := {}
var star: Control
var prog := 0.0
var prog_want := 0.0
var card: Label
var card_t := 0.0
var home_on := false
var cine := false
var title: Control
var iris: ColorRect
var iris_mat: ShaderMaterial
var rings: Array = []
var hold := -1.0              # botones de mayores: hay que mantenerlos pulsados
var hold_name := ""
var update_on := false
var update_url := ""
var t := 0.0
var size := Vector2(720, 1280)
var safe_top := 0.0
var k_ui := 1.0


func _ready() -> void:
	layer = 5
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.draw.connect(_draw_rings)
	for n in ["food", "bubbles", "ball", "music", "rain"]:
		_button(n, 124.0)
	_button("day", 96.0)
	_button("home", 84.0)
	_button("mute", 60.0)
	_button("update", 60.0)
	star = _button("star", 104.0)
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	star.material.set_shader_parameter("progress", 0.0)
	star.material.set_shader_parameter("round_k", 1.0)
	card = Label.new()
	card.add_theme_font_override("font", _bold(700))
	card.add_theme_font_size_override("font_size", 74)
	card.add_theme_color_override("font_color", Color.WHITE)
	card.add_theme_color_override("font_outline_color", Color("7a3b6b"))
	card.add_theme_constant_override("outline_size", 26)
	card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.modulate.a = 0.0
	root.add_child(card)
	_title()
	get_viewport().size_changed.connect(_layout)
	_layout()


func _bold(w: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = FONT
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w}
	return f


func _icon(n: String) -> Texture2D:
	return load("res://icons/%s.png" % n)


func _button(n: String, s: float) -> Control:
	var b := ColorRect.new()
	b.size = Vector2(s, s)
	b.pivot_offset = b.size / 2.0
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/jelly.gdshader")
	m.set_shader_parameter("col", COLORS[n])
	b.material = m
	var ic := TextureRect.new()
	ic.name = "icon"
	ic.texture = _icon({"day": "moon", "mute": "speaker"}.merged({"rain": "snow"} if Toy.xmas else {}).get(n, n)) if n != "food" else null
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size = b.size * 0.74
	ic.position = b.size * Vector2(0.13, 0.075)
	ic.pivot_offset = ic.size / 2.0
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	root.add_child(b)
	btn[n] = {n = b, ic = ic, k = 0.0, v = 0.0, down = false, s = s, wob = randf() * TAU, show = 1.0, vis = 0.0}
	b.gui_input.connect(_touch.bind(n))
	return b


func _touch(e: InputEvent, n: String) -> void:
	if not (e is InputEventScreenTouch) or n == "star":
		return
	var b: Dictionary = btn[n]
	if b.vis < 0.5:
		return
	b.down = e.pressed
	if e.pressed:
		b.v = 9.0
	if n in ["mute", "update"]:            # solo para mayores: mantener pulsado
		hold = 0.0 if e.pressed else -1.0
		hold_name = n
	elif e.pressed:
		pressed.emit(n)
	root.accept_event()


func _layout() -> void:
	size = root.get_viewport_rect().size
	var scr := DisplayServer.screen_get_size()
	var sa := DisplayServer.get_display_safe_area()
	safe_top = clampf(float(sa.position.y) / maxf(1.0, scr.y) * size.y, 0.0, 90.0) if OS.has_feature("mobile") else 0.0
	var wide := size.x > size.y
	k_ui = clampf(size.y / 860.0, 1.0, 1.6) if wide else clampf(size.x / 720.0, 1.0, 1.5)
	var names := ["food", "bubbles", "ball", "music", "rain"]
	var step := (124.0 + (12.0 if not wide else 24.0)) * k_ui
	for i in 5:
		var up := sin((i + 0.5) / 5.0 * PI) * 10.0
		_put(names[i], Vector2(size.x / 2.0 + (i - 2) * step, size.y - (82.0 + up) * k_ui))
	var y := 14.0 + safe_top
	_put("star", Vector2(66.0 * k_ui, y + 52.0 * k_ui))
	_put("day", Vector2(size.x - 62.0 * k_ui, y + 50.0 * k_ui))
	_put("home", Vector2(size.x - 62.0 * k_ui, y + 152.0 * k_ui))
	_put("mute", Vector2(size.x - 150.0 * k_ui, y + 40.0 * k_ui))
	_put("update", Vector2(size.x - 222.0 * k_ui, y + 40.0 * k_ui))
	card.size = Vector2(size.x, 100)
	card.position = Vector2(0, y + (112.0 if not wide else 20.0))
	card.pivot_offset = card.size / 2.0
	if iris:
		iris.size = size
		iris_mat.set_shader_parameter("size", size)
	if title:
		title.position = size / 2.0 - Vector2(0, size.y * 0.23)


## Coloca un botón por su centro (la escala se aplica desde el centro).
func _put(n: String, c: Vector2) -> void:
	btn[n].n.position = c - Vector2.ONE * btn[n].s / 2.0


# ===================================================================== portada

func _title() -> void:
	iris = ColorRect.new()
	iris_mat = ShaderMaterial.new()
	iris_mat.shader = load("res://shaders/iris.gdshader")
	iris.material = iris_mat
	iris.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(iris)
	iris.create_tween().tween_method(func(r: float) -> void: iris_mat.set_shader_parameter("r", r), 0.0, 1.1, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	title = Control.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(title)
	if Toy.xmas:
		_greeting()
	var pal := [Color("ff6f91"), Color("ffb02e"), Color("5cc96a"), Color("4db4ff"), Color("a57cf0")]
	var idx := 0
	for row in [["Cerdito", 118, -70.0], ["Juguetón", 118, 62.0]]:
		var word: String = row[0]
		var f := _bold(700)
		var x := 0.0
		var ws := []
		for ch in word:
			var cw := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, row[1]).x
			ws.append(cw)
			x += cw + 5.0
		var px := -x / 2.0
		for i in word.length():
			var l := Label.new()
			l.text = word[i]
			l.add_theme_font_override("font", f)
			l.add_theme_font_size_override("font_size", row[1])
			l.add_theme_color_override("font_color", pal[idx % 5])
			l.add_theme_color_override("font_outline_color", Color.WHITE)
			l.add_theme_constant_override("outline_size", 34)
			l.add_theme_color_override("font_shadow_color", Color(0.35, 0.12, 0.3, 0.35))
			l.add_theme_constant_override("shadow_offset_y", 9)
			l.add_theme_constant_override("shadow_outline_size", 34)
			l.position = Vector2(px, row[2] - 70.0)
			l.size = Vector2(ws[i], 140)
			l.pivot_offset = l.size / 2.0
			l.scale = Vector2.ONE * 0.01
			l.set_meta("y", l.position.y)
			l.set_meta("i", idx)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			title.add_child(l)
			l.create_tween().tween_property(l, "scale", Vector2.ONE, 0.75).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT).set_delay(0.7 + idx * 0.06)
			px += ws[i] + 5.0
			idx += 1


func _greeting() -> void:
	var l := Label.new()
	l.text = "¡Feliz Navidad!"
	l.add_theme_font_override("font", _bold(700))
	l.add_theme_font_size_override("font_size", 54)
	l.add_theme_color_override("font_color", Color("ff4058"))
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.add_theme_constant_override("outline_size", 22)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(700, 80)
	l.pivot_offset = l.size / 2.0
	l.position = Vector2(-350, 128)
	l.set_meta("y", 128.0)
	l.set_meta("i", 20)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(l)


func open(now: bool) -> void:
	if now:
		title.queue_free()
		title = null
		iris.visible = false
		for n in btn:
			btn[n].vis = 1.0
		return
	var ti := title
	title = null
	var i := 0
	for l: Label in ti.get_children():
		var tw := l.create_tween()
		tw.tween_interval(i * 0.03)
		tw.tween_property(l, "position", l.position + Vector2(randf_range(-260, 260), -size.y), 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		i += 1
	ti.create_tween().tween_callback(ti.queue_free).set_delay(1.6)


# ===================================================================== lo que llama main.gd

func set_food(kind: String) -> void:
	btn.food.ic.texture = _icon(kind)
	btn.food.v = 5.0


func set_progress(k: float, _ready_for_more: bool) -> void:
	if k < prog_want:
		prog = 0.0
	prog_want = k
	btn.star.v = 6.0


func set_night(n: bool) -> void:
	btn.day.ic.texture = _icon("sun" if n else "moon")
	btn.day.n.material.set_shader_parameter("col", Color("5ec1ff") if n else COLORS.day)


func set_muted(m: bool) -> void:
	btn.mute.ic.modulate.a = 0.35 if m else 1.0
	btn.mute.n.material.set_shader_parameter("col", Color("e0687a") if m else COLORS.mute)


## Hay versión nueva: "" = descargada, se estrena al reabrir; con url = hay que instalar un APK.
func set_update(url: String) -> void:
	update_on = true
	update_url = url


func set_home(on: bool) -> void:
	home_on = on


## Durante un plano de cine se recogen los botones; vuelven al terminar o al deslizar el dedo.
func set_cine(on: bool) -> void:
	cine = on


func name_card(n: String, sec := 2.6) -> void:
	if card.text != n or card_t <= 0.0:
		card.text = n
		card.add_theme_font_size_override("font_size", int(74.0 * minf(1.0, 13.0 / maxf(1.0, n.length()))))
		card.scale = Vector2.ONE * 0.3
		card.create_tween().tween_property(card, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	card_t = sec


func ripple(p: Vector2) -> void:
	rings.append([p, 0.0])


func _draw_rings() -> void:
	for r in rings:
		var u: float = r[1] / 0.45
		root.draw_arc(r[0], 22.0 + 62.0 * sqrt(u), 0, TAU, 40, Color(1, 1, 1, 0.85 * (1.0 - u)), 11.0 * (1.0 - u) + 1.0, true)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	t += dt
	var playing: bool = title == null
	for n in btn:
		var b: Dictionary = btn[n]
		var want := 1.0 if playing and (n != "home" or home_on) and (n != "update" or update_on) and (not cine or n == "star") else 0.0
		b.vis = move_toward(b.vis, want, dt * 3.0)
		# muelle: rebota como gelatina
		var goal := 0.55 if b.down else 0.0
		b.v += (goal - b.k) * 320.0 * dt
		b.v *= exp(-11.0 * dt)
		b.k += b.v * dt
		var pop: float = b.vis * b.vis * (3.0 - 2.0 * b.vis) * (1.0 + 0.25 * sin(b.vis * PI))
		b.n.visible = b.vis > 0.01
		b.n.scale = Vector2(1.0 + b.k * 0.16, 1.0 - b.k * 0.20) * maxf(pop, 0.01) * k_ui
		b.n.material.set_shader_parameter("press", clampf(b.k * 1.4, 0.0, 1.0))
		b.ic.rotation = sin(t * 1.6 + b.wob) * 0.07 + b.k * 0.25
		b.ic.scale = Vector2.ONE * (1.0 + 0.03 * sin(t * 2.3 + b.wob) + b.k * 0.12)
	prog = lerpf(prog, prog_want, minf(1.0, dt * 7.0))
	btn.star.n.material.set_shader_parameter("progress", prog)
	if hold >= 0.0:
		hold += dt
		if hold > 0.9:
			hold = -1.0
			pressed.emit(hold_name)
	card_t -= dt
	card.modulate.a = move_toward(card.modulate.a, 1.0 if card_t > 0.0 else 0.0, dt * 6.0)
	if title:
		for l: Label in title.get_children():
			l.position.y = l.get_meta("y") + sin(t * 2.4 + l.get_meta("i") * 0.55) * 7.0
			l.rotation = sin(t * 1.7 + l.get_meta("i") * 0.9) * 0.05
	for i in range(rings.size() - 1, -1, -1):
		rings[i][1] += dt
		if rings[i][1] > 0.45:
			rings.remove_at(i)
	root.queue_redraw()
