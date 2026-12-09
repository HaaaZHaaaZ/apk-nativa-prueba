extends CanvasLayer
## Interfaz de la granja (separada del mundo 3D para poder rediseñarla sin tocar main.gd).
##
## Señales que escucha main.gd:
signal feed(kind: int)          # 0 manzana, 1 zanahoria, 2 maíz
signal spin
signal balloon(color_name: String)
signal toggle_day
signal recenter
##
## Funciones que llama main.gd:
##   set_stars(n), set_belly(v), set_stats(oinks, comidas, juegos), say(texto),
##   set_night(es_noche), show_focus(etiqueta)  ("" = ocultar)
##
## Pulido de Muse Meta (v1.3.x): animaciones de entrada, pancita con color
## según el nivel y transición suave, confeti al ganar estrellas, tema
## nocturno en tarjeta/burbuja/dock y globos/botones con balanceo suave.
## La API (señales y funciones) no cambia.

const FONT := preload("res://fonts/Fredoka.ttf")
const PINK := Color(0.96, 0.36, 0.58)
const PINK_SOFT := Color(1.0, 0.89, 0.93)
const BROWN := Color(0.42, 0.22, 0.16)

var root: Control
var card: PanelContainer
var title_label: Label
var stars_label: Label
var belly_bar: ProgressBar
var belly_icon: Label
var stats_label: Label
var bubble: PanelContainer
var bubble_label: Label
var focus_tag: PanelContainer
var focus_label: Label
var day_btn: Button
var dock: PanelContainer
var confetti: CPUParticles2D
var shown_stars := 0
var night := false
var belly_state := -1  # 0 hambrienta, 1 normal, 2 llenita
var belly_tween: Tween
var focus_base_top := 0.0


func _ready() -> void:
	layer = 5
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)
	var safe := DisplayServer.get_display_safe_area()
	var top_pad: int = 18 + maxi(0, safe.position.y) * 720 / maxi(1, DisplayServer.screen_get_size().x)
	_build_top(top_pad)
	_build_bubble(top_pad)
	_build_focus_tag(top_pad)
	_build_balloons()
	_build_dock()
	confetti = _make_confetti()
	root.add_child(confetti)


# ===================================================================== estilo

func _make_theme() -> Theme:
	var th := Theme.new()
	var f := FontVariation.new()
	f.base_font = FONT
	f.variation_opentype = {"wght": 600}
	th.default_font = f
	th.default_font_size = 32
	return th


func _box(bg: Color, radius: int, border := Color(0, 0, 0, 0), bw := 0, shadow := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	if shadow > 0:
		s.shadow_color = Color(0.3, 0.1, 0.15, 0.28)
		s.shadow_size = shadow
		s.shadow_offset = Vector2(0, 4)
	s.anti_aliasing = true
	return s


func _pad(s: StyleBoxFlat, h: int, v: int) -> StyleBoxFlat:
	s.content_margin_left = h
	s.content_margin_right = h
	s.content_margin_top = v
	s.content_margin_bottom = v
	return s


## Botón redondo con rebote al pulsar.
func _round_button(text: String, bg: Color, size: int, border := Color.WHITE, tooltip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.custom_minimum_size = Vector2(size, size)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", int(size * 0.46))
	b.add_theme_stylebox_override("normal", _box(bg, size, border, 6))
	b.add_theme_stylebox_override("hover", _box(bg.lightened(0.08), size, border, 6))
	b.add_theme_stylebox_override("pressed", _box(bg.darkened(0.15), size, border, 6, 2))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pivot_offset = Vector2(size, size) / 2.0
	b.button_down.connect(func(): _squash(b, 0.86))
	b.button_up.connect(func(): _squash(b, 1.0))
	return b


func _squash(c: Control, to: float) -> void:
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * to, 0.08 if to < 1.0 else 0.25) \
		.set_trans(Tween.TRANS_BACK if to >= 1.0 else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Entrada suave: aparece fundiéndose y creciendo desde su pivote.
func _entrance(c: Control, delay: float, pivot_frac := Vector2(0.5, 0.5)) -> void:
	c.modulate.a = 0.0
	await get_tree().process_frame
	if not is_instance_valid(c):
		return
	c.pivot_offset = c.size * pivot_frac
	c.scale = Vector2.ONE * 0.9
	var tw := c.create_tween().set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.3).set_delay(delay)
	tw.tween_property(c, "scale", Vector2.ONE, 0.45).set_delay(delay) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ===================================================================== partes

func _build_top(top_pad: int) -> void:
	# tarjeta de la granja (izquierda)
	card = PanelContainer.new()
	card.position = Vector2(18, top_pad)
	card.add_theme_stylebox_override("panel", _pad(_box(Color(1, 1, 1, 0.92), 34, PINK_SOFT, 4), 18, 12))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	card.add_child(h)
	var avatar := PanelContainer.new()
	avatar.custom_minimum_size = Vector2(86, 86)
	avatar.add_theme_stylebox_override("panel", _box(Color(1.0, 0.8, 0.86), 43, PINK, 4, 0))
	h.add_child(avatar)
	var face := Label.new()
	face.text = "🐷"
	face.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	face.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	face.add_theme_font_size_override("font_size", 50)
	avatar.add_child(face)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	h.add_child(v)
	title_label = Label.new()
	title_label.text = "La granja de Cerdito"
	title_label.add_theme_font_size_override("font_size", 26)
	title_label.add_theme_color_override("font_color", BROWN)
	v.add_child(title_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	stars_label = Label.new()
	stars_label.text = "⭐ 0"
	stars_label.add_theme_font_size_override("font_size", 34)
	stars_label.add_theme_color_override("font_color", Color(0.95, 0.5, 0.0))
	stars_label.pivot_offset = Vector2(30, 20)
	row.add_child(stars_label)
	belly_icon = Label.new()
	belly_icon.text = "🍽️"
	belly_icon.add_theme_font_size_override("font_size", 26)
	row.add_child(belly_icon)
	belly_bar = ProgressBar.new()
	belly_bar.custom_minimum_size = Vector2(150, 22)
	belly_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	belly_bar.show_percentage = false
	belly_bar.max_value = 100
	belly_bar.add_theme_stylebox_override("background", _box(PINK_SOFT, 11, Color(0, 0, 0, 0), 0, 0))
	belly_bar.add_theme_stylebox_override("fill", _box(PINK, 11, Color(0, 0, 0, 0), 0, 0))
	row.add_child(belly_bar)
	stats_label = Label.new()
	stats_label.add_theme_font_size_override("font_size", 18)
	stats_label.add_theme_color_override("font_color", Color(0.55, 0.4, 0.36))
	v.add_child(stats_label)

	# botones de la derecha: día/noche y volver a ver el corral
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	col.offset_left = -112
	col.offset_right = -20
	col.offset_top = top_pad
	col.add_theme_constant_override("separation", 14)
	root.add_child(col)
	day_btn = _round_button("🌙", Color(0.36, 0.42, 0.85), 92, Color.WHITE, "Día / noche")
	day_btn.pressed.connect(func(): toggle_day.emit())
	col.add_child(day_btn)
	var home := _round_button("🏡", Color(0.45, 0.75, 0.4), 92, Color.WHITE, "Ver todo el corral")
	home.pressed.connect(func(): recenter.emit())
	col.add_child(home)
	_entrance(card, 0.0, Vector2(0.0, 0.0))
	_entrance(col, 0.12, Vector2(1.0, 0.0))


func _build_bubble(top_pad: int) -> void:
	bubble = PanelContainer.new()
	bubble.set_anchors_preset(Control.PRESET_CENTER_TOP)
	bubble.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bubble.offset_top = top_pad + 150
	bubble.custom_minimum_size = Vector2(420, 0)
	bubble.add_theme_stylebox_override("panel", _pad(_box(Color(1, 1, 1, 0.95), 30, PINK, 4), 26, 10))
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bubble)
	bubble_label = Label.new()
	bubble_label.text = "¡Hola! ¡Tócame! 🐷"
	bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble_label.custom_minimum_size = Vector2(380, 0)
	bubble_label.add_theme_font_size_override("font_size", 32)
	bubble_label.add_theme_color_override("font_color", Color(0.7, 0.12, 0.38))
	bubble.add_child(bubble_label)
	_entrance(bubble, 0.2, Vector2(0.5, 0.0))


func _build_focus_tag(top_pad: int) -> void:
	focus_tag = PanelContainer.new()
	focus_tag.set_anchors_preset(Control.PRESET_CENTER_TOP)
	focus_tag.grow_horizontal = Control.GROW_DIRECTION_BOTH
	focus_tag.offset_top = top_pad + 245
	focus_base_top = focus_tag.offset_top
	focus_tag.add_theme_stylebox_override("panel", _pad(_box(Color(1.0, 0.95, 0.75, 0.96), 26, Color(0.95, 0.7, 0.2), 4), 18, 6))
	focus_tag.visible = false
	root.add_child(focus_tag)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	focus_tag.add_child(h)
	focus_label = Label.new()
	focus_label.add_theme_font_size_override("font_size", 28)
	focus_label.add_theme_color_override("font_color", BROWN)
	h.add_child(focus_label)
	var close := _round_button("✕", Color(0.95, 0.55, 0.3), 44, Color.WHITE, "Dejar de seguir")
	close.add_theme_font_size_override("font_size", 22)
	close.pressed.connect(func(): recenter.emit())
	h.add_child(close)


func _build_balloons() -> void:
	# globos flotando a la izquierda, por encima de la barra de abajo
	var cols := [[Color(1, 0.45, 0.65), "rosa"], [Color(1, 0.8, 0.2), "amarillo"], [Color(0.35, 0.65, 1.0), "azul"]]
	for i in cols.size():
		var holder := Control.new()
		holder.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		holder.offset_left = 26 + i * 84
		holder.offset_top = -430 + (i % 2) * 40
		holder.offset_right = holder.offset_left
		holder.offset_bottom = holder.offset_top
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(holder)
		var string := Line2D.new()
		string.points = PackedVector2Array([Vector2(37, 84), Vector2(32, 120), Vector2(40, 150)])
		string.width = 3
		string.default_color = Color(1, 1, 1, 0.9)
		holder.add_child(string)
		var b := Button.new()
		b.text = "★"
		b.tooltip_text = "¡Explota el globo!"
		b.size = Vector2(74, 88)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 30)
		b.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
		var st := _box(cols[i][0], 40, cols[i][0].lightened(0.35), 4, 6)
		st.corner_radius_bottom_left = 30
		st.corner_radius_bottom_right = 30
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_stylebox_override("pressed", st)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.pivot_offset = Vector2(37, 44)
		holder.add_child(b)
		b.pressed.connect(_pop.bind(b, cols[i][1], holder))
		var tw := holder.create_tween().set_loops()
		tw.tween_property(holder, "position:y", -14.0, 1.1 + i * 0.2).as_relative().set_trans(Tween.TRANS_SINE)
		tw.tween_property(holder, "position:y", 14.0, 1.1 + i * 0.2).as_relative().set_trans(Tween.TRANS_SINE)
		holder.pivot_offset = Vector2(37, 150)
		var sway := holder.create_tween().set_loops()
		sway.tween_property(holder, "rotation", 0.06, 1.4 + i * 0.25).set_trans(Tween.TRANS_SINE)
		sway.tween_property(holder, "rotation", -0.06, 1.4 + i * 0.25).set_trans(Tween.TRANS_SINE)


func _pop(b: Button, color_name: String, holder: Control) -> void:
	if b.disabled:
		return
	b.disabled = true
	confetti.global_position = b.get_global_rect().get_center()
	confetti.restart()
	balloon.emit(color_name)
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2(1.4, 1.4), 0.06)
	tw.tween_property(b, "scale", Vector2(0.05, 0.05), 0.08)
	tw.tween_callback(func(): holder.visible = false)
	tw.tween_interval(2.0)
	tw.tween_callback(func():
		holder.visible = true
		b.scale = Vector2(0.1, 0.1))
	tw.tween_property(b, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): b.disabled = false)


func _build_dock() -> void:
	dock = PanelContainer.new()
	dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.offset_left = 14
	dock.offset_right = -14
	dock.offset_bottom = -18
	dock.add_theme_stylebox_override("panel", _pad(_box(Color(1, 1, 1, 0.9), 44, PINK_SOFT, 5), 14, 14))
	root.add_child(dock)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	dock.add_child(h)
	var items := [
		["🍎", "Manzana", Color(1.0, 0.55, 0.55), "Dar una manzana"],
		["🥕", "Zanahoria", Color(1.0, 0.7, 0.4), "Dar una zanahoria"],
		["🌽", "Maíz", Color(1.0, 0.86, 0.35), "Dar maíz"],
		["🌀", "¡Vueltas!", Color(0.55, 0.75, 1.0), "¡A dar vueltas!"],
	]
	for i in items.size():
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		var b := _round_button(items[i][0], items[i][2], 124, Color.WHITE, items[i][3])
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(b)
		var cap := Label.new()
		cap.text = items[i][1]
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.add_theme_font_size_override("font_size", 24)
		cap.add_theme_color_override("font_color", BROWN)
		v.add_child(cap)
		if i < 3:
			b.pressed.connect(func(): feed.emit(i))
		else:
			b.pressed.connect(func(): spin.emit())
		# balanceo suave y desfasado para invitar a tocar
		var wiggle := b.create_tween().set_loops()
		wiggle.tween_interval(0.6 + i * 0.35)
		wiggle.tween_property(b, "rotation", 0.05, 0.35).set_trans(Tween.TRANS_SINE)
		wiggle.tween_property(b, "rotation", -0.05, 0.7).set_trans(Tween.TRANS_SINE)
		wiggle.tween_property(b, "rotation", 0.0, 0.35).set_trans(Tween.TRANS_SINE)
	_entrance(dock, 0.1, Vector2(0.5, 1.0))


func _make_confetti() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 40
	p.lifetime = 1.1
	p.explosiveness = 1.0
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.initial_velocity_min = 220.0
	p.initial_velocity_max = 480.0
	p.gravity = Vector2(0, 700)
	p.scale_amount_min = 6.0
	p.scale_amount_max = 11.0
	p.angular_velocity_min = -400
	p.angular_velocity_max = 400
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.4, 0.6))
	g.add_point(0.33, Color(1, 0.85, 0.2))
	g.add_point(0.66, Color(0.4, 0.75, 1.0))
	g.set_color(g.get_point_count() - 1, Color(0.5, 0.9, 0.4))
	p.color_initial_ramp = g
	return p


# ===================================================================== API

func set_stars(n: int) -> void:
	stars_label.text = "⭐ %d" % n
	if n > shown_stars and shown_stars > 0:
		var tw := stars_label.create_tween()
		tw.tween_property(stars_label, "scale", Vector2(1.35, 1.35), 0.08)
		tw.tween_property(stars_label, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
		if stars_label.size.x > 0 and is_instance_valid(confetti):
			confetti.global_position = stars_label.get_global_rect().get_center()
			confetti.restart()
	shown_stars = n


func set_belly(v: float) -> void:
	var state := 2 if v >= 70 else (1 if v >= 25 else 0)
	var fill := Color(0.45, 0.85, 0.45) if state == 2 else (Color(1.0, 0.72, 0.3) if state == 1 else Color(0.95, 0.35, 0.4))
	belly_bar.add_theme_stylebox_override("fill", _box(fill, 11, Color(0, 0, 0, 0), 0, 0))
	if belly_tween and belly_tween.is_valid():
		belly_tween.kill()
	belly_tween = belly_bar.create_tween()
	belly_tween.tween_property(belly_bar, "value", clampf(v, 0.0, 100.0), 0.45) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if state != belly_state:
		belly_state = state
		belly_icon.text = "😋" if state == 2 else ("🍽️" if state == 1 else "😢")
		belly_icon.pivot_offset = belly_icon.size / 2.0
		var tw := belly_icon.create_tween()
		tw.tween_property(belly_icon, "scale", Vector2.ONE * 1.35, 0.1)
		tw.tween_property(belly_icon, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_stats(oinks: int, comidas: int, juegos: int) -> void:
	stats_label.text = "Mimos %d · Comidas %d · Juegos %d" % [oinks, comidas, juegos]


func say(text: String) -> void:
	if bubble_label.text == text:
		return
	bubble_label.text = text
	bubble.pivot_offset = bubble.size / 2.0
	bubble.scale = Vector2(0.85, 0.85)
	bubble.rotation = -0.02
	var tw := bubble.create_tween().set_parallel(true)
	tw.tween_property(bubble, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(bubble, "rotation", 0.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_night(is_night: bool) -> void:
	night = is_night
	day_btn.text = "☀️" if is_night else "🌙"
	var bg := Color(1.0, 0.75, 0.3) if is_night else Color(0.36, 0.42, 0.85)
	day_btn.add_theme_stylebox_override("normal", _box(bg, 92, Color.WHITE, 6))
	day_btn.add_theme_stylebox_override("hover", _box(bg.lightened(0.08), 92, Color.WHITE, 6))
	day_btn.add_theme_stylebox_override("pressed", _box(bg.darkened(0.15), 92, Color.WHITE, 6, 2))
	dock.add_theme_stylebox_override("panel", _pad(_box(Color(0.92, 0.92, 1.0, 0.88) if is_night else Color(1, 1, 1, 0.9), 44, Color(0.6, 0.65, 0.95) if is_night else PINK_SOFT, 5), 14, 14))
	card.add_theme_stylebox_override("panel", _pad(_box(Color(0.88, 0.9, 1.0, 0.92) if is_night else Color(1, 1, 1, 0.92), 34, Color(0.6, 0.65, 0.95) if is_night else PINK_SOFT, 4), 18, 12))
	bubble.add_theme_stylebox_override("panel", _pad(_box(Color(0.9, 0.92, 1.0, 0.95) if is_night else Color(1, 1, 1, 0.95), 30, Color(0.55, 0.6, 0.95) if is_night else PINK, 4), 26, 10))
	bubble_label.add_theme_color_override("font_color", Color(0.25, 0.3, 0.7) if is_night else Color(0.7, 0.12, 0.38))
	title_label.add_theme_color_override("font_color", Color(0.3, 0.32, 0.65) if is_night else BROWN)


func show_focus(label: String) -> void:
	if label == "":
		if focus_tag.visible:
			var tw := focus_tag.create_tween().set_parallel(true)
			tw.tween_property(focus_tag, "modulate:a", 0.0, 0.2)
			tw.tween_property(focus_tag, "offset_top", focus_base_top - 16.0, 0.2)
			tw.chain().tween_callback(func(): focus_tag.visible = false)
		return
	focus_label.text = "👀 " + label
	focus_tag.visible = true
	focus_tag.modulate.a = 0.0
	focus_tag.offset_top = focus_base_top - 16.0
	var tw := focus_tag.create_tween().set_parallel(true)
	tw.tween_property(focus_tag, "modulate:a", 1.0, 0.2)
	tw.tween_property(focus_tag, "offset_top", focus_base_top, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
