extends Node3D
## Cerdito 3D hecho con piezas (esferas, cilindros, toro) y animado por código.
## Sirve para la mamá cerdita y para los cerditos bebé (is_baby = true).
## Adelante = +Z local.
##
## Acciones en el sitio (action): "eat", "drink", "roll" (revolcón en el barro),
## "shake" (sacudirse), "sleep", "sit", "dance", "sniff", "belly" (panza arriba al tocarla).

signal message(text: String)

var main  # main.gd (sin tipo para acceder a sus constantes)
var is_baby := false
var mom: Node3D = null
var variant := 0          # 0 rosa, 1 rosa claro, 2 con manchitas
var radius := 0.85        # para no atravesarse entre cerditos

# --- movimiento ---
var heading := 0.0
var speed := 0.0
var target := Vector3.ZERO
var has_target := false
var target_speed := 1.2
var target_kind := ""     # "", "food", "drink", "mud", "mom", "play", "ball", "bed", "slide", "hut"
var dest := Vector3.ZERO  # destino final (target es el siguiente punto del camino)
var path: Array = []      # puntos intermedios (p. ej. la puerta de la casita)
var bed := Vector3.ZERO   # sitio para dormir dentro de la casita
var slide_t := 0.0
var slide_tilt := 0.0
var stuck_t := 0.0
var land_squash := 0.0
var last_pos := Vector3.ZERO
var play_buddy: Node3D = null
var idle_timer := 1.5
var walk_phase := 0.0
var jump_y := 0.0
var jump_v := 0.0
var spin_left := 0.0
var t := 0.0
var speed_mult := 1.0
var voice_pitch := 1.0

# --- acciones y estado ---
var action := ""
var action_timer := 0.0
var action_len := 1.0
var happy := 0.0
var muddy := 0.0
var in_mud := false
var snort_timer := 4.0
var blink_timer := 2.5
var lie := 0.0            # 0 de pie, 1 tumbado
var roll := 0.0           # giro lateral (revolcón / panza arriba)
var sit_k := 0.0          # sentado (trasero abajo)
var zzz_timer := 0.0

# --- piezas ---
var body_pivot: Node3D
var head_pivot: Node3D
var legs: Array[Node3D] = []
var ears: Array[Node3D] = []
var eyes: Array[Node3D] = []
var tail: Node3D
var bow: Node3D
var skin: StandardMaterial3D
var skin_dark: StandardMaterial3D
var snout_mat: StandardMaterial3D
var base_pink := Color(1.0, 0.56, 0.68)
var base_dark := Color(0.93, 0.42, 0.56)
var base_snout := Color(0.98, 0.42, 0.58)

const MUD_COLOR := Color(0.42, 0.29, 0.2)


func _ready() -> void:
	if is_baby:
		scale = Vector3.ONE * 0.58
		radius = 0.5
		speed_mult = 1.3
		voice_pitch = 1.45
		if variant == 1:
			base_pink = Color(1.0, 0.68, 0.76)
			base_dark = Color(0.97, 0.55, 0.66)
	else:
		scale = Vector3.ONE * 1.2
	_build()
	heading = randf() * TAU
	idle_timer = randf_range(0.5, 2.0)


func _mat(c: Color, rough := 0.55) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _part(mesh: Mesh, m: Material, parent: Node3D, pos: Vector3, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _sphere(r: float, segs := 24) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = segs / 2
	return s


func _cyl(r_top: float, r_bot: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = 16
	return c


func _build() -> void:
	skin = _mat(base_pink, 0.6)
	skin_dark = _mat(base_dark, 0.6)
	snout_mat = _mat(base_snout, 0.45)
	var black := _mat(Color(0.08, 0.06, 0.06), 0.25)
	var white := _mat(Color(1, 1, 1), 0.3)
	var hoof := _mat(Color(0.35, 0.24, 0.2), 0.7)
	var blush := _mat(Color(1.0, 0.45, 0.6), 0.7)
	var nostril := _mat(Color(0.55, 0.15, 0.3), 0.6)

	body_pivot = Node3D.new()
	add_child(body_pivot)
	# el cuerpo gira alrededor de su centro (revolcón)
	var body_center := Node3D.new()
	body_center.name = "body"
	body_center.position = Vector3(0, 0.6, 0)
	body_pivot.add_child(body_center)
	var body := Node3D.new()
	body.position = Vector3(0, -0.6, 0)
	body_center.add_child(body)

	# los bebés son más redonditos y con la cabeza más grande
	var body_scale := Vector3(1.0, 0.92, 1.12) if is_baby else Vector3(0.98, 0.88, 1.28)
	_part(_sphere(0.5, 32), skin, body, Vector3(0, 0.64, 0), body_scale)
	_part(_sphere(0.42), _mat(Color(1.0, 0.7, 0.78), 0.7), body, Vector3(0, 0.5, 0.05), Vector3(0.9, 0.6, 1.0 if is_baby else 1.12))
	if variant == 2:
		var spot := _mat(Color(0.45, 0.3, 0.25), 0.7)
		for p in [Vector3(0.3, 0.85, -0.2), Vector3(-0.25, 0.9, 0.15), Vector3(0.05, 1.0, -0.35)]:
			_part(_sphere(0.16, 12), spot, body, p, Vector3(1.0, 0.35, 1.0))

	for p in [Vector3(0.25, 0.4, 0.36), Vector3(-0.25, 0.4, 0.36), Vector3(0.25, 0.4, -0.34), Vector3(-0.25, 0.4, -0.34)]:
		var pivot := Node3D.new()
		pivot.position = p
		body.add_child(pivot)
		_part(_cyl(0.13, 0.12, 0.3), skin_dark, pivot, Vector3(0, -0.14, 0))
		_part(_cyl(0.12, 0.13, 0.09), hoof, pivot, Vector3(0, -0.33, 0))
		legs.append(pivot)

	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0, 0.86, 0.6 if not is_baby else 0.52)
	body.add_child(head_pivot)
	var head_s := 1.12 if is_baby else 1.0
	head_pivot.scale = Vector3.ONE * head_s
	_part(_sphere(0.4, 32), skin, head_pivot, Vector3(0, 0, 0.08), Vector3(1.0, 0.92, 0.95))
	_part(_cyl(0.17, 0.18, 0.16), snout_mat, head_pivot, Vector3(0, -0.07, 0.46), Vector3.ONE, Vector3(PI / 2, 0, 0))
	for sx in [-1.0, 1.0]:
		_part(_sphere(0.04, 12), nostril, head_pivot, Vector3(0.06 * sx, -0.06, 0.545), Vector3(0.8, 1.3, 0.4))
		var eye := Node3D.new()
		eye.position = Vector3(0.16 * sx, 0.1, 0.42)
		head_pivot.add_child(eye)
		var er := 0.1 if is_baby else 0.085
		_part(_sphere(er, 16), white, eye, Vector3.ZERO)
		_part(_sphere(er * 0.68, 16), black, eye, Vector3(0, 0, er * 0.53))
		_part(_sphere(er * 0.24, 8), white, eye, Vector3(-er * 0.2, er * 0.3, er * 1.15))
		eyes.append(eye)
		_part(_sphere(0.08, 12), blush, head_pivot, Vector3(0.27 * sx, -0.08, 0.3), Vector3(1.0, 0.6, 0.4))
		var ear := Node3D.new()
		ear.position = Vector3(0.22 * sx, 0.28, 0.0)
		ear.rotation = Vector3(0.7, 0, -0.5 * sx)
		head_pivot.add_child(ear)
		_part(_sphere(0.15, 16), skin_dark, ear, Vector3(0, 0.14, 0), Vector3(0.95, 1.35, 0.32))
		ears.append(ear)

	tail = Node3D.new()
	tail.position = Vector3(0, 0.74, -0.64 if not is_baby else -0.56)
	body.add_child(tail)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.05
	torus.outer_radius = 0.11
	_part(torus, skin_dark, tail, Vector3(0, 0.02, -0.08), Vector3.ONE, Vector3(PI / 2, 0, 0))
	_part(_sphere(0.04, 8), skin_dark, tail, Vector3(0, 0.12, -0.08))

	bow = Node3D.new()
	bow.position = Vector3(0, 0.36, 0.0)
	bow.visible = false
	head_pivot.add_child(bow)
	var bow_mat := _mat(Color(0.95, 0.15, 0.45), 0.4)
	_part(_sphere(0.1, 12), bow_mat, bow, Vector3(0.11, 0.02, 0), Vector3(1.2, 0.8, 0.45), Vector3(0, 0, 0.3))
	_part(_sphere(0.1, 12), bow_mat, bow, Vector3(-0.11, 0.02, 0), Vector3(1.2, 0.8, 0.45), Vector3(0, 0, -0.3))
	_part(_sphere(0.05, 10), _mat(Color(0.75, 0.05, 0.3), 0.4), bow, Vector3(0, 0.02, 0.01))


func body_node() -> Node3D:
	return body_pivot.get_node("body")


# ===================================================================== acciones

func say(sfx: String, volume := 1.0, delay := 0.0) -> void:
	main.play_sfx(sfx, position, delay, volume * (0.75 if is_baby else 1.0), voice_pitch)


func start_action(a: String, length: float) -> void:
	action = a
	action_len = length
	action_timer = length
	has_target = false
	speed = 0.0


func jump(v := 3.4) -> void:
	if jump_y <= 0.01:
		jump_v = v * (0.85 if is_baby else 1.0)


func spin() -> void:
	if action == "slide":
		happy = 1.5
		return
	if action == "sleep":
		_wake()
	action = ""
	spin_left = TAU
	jump(2.6)


func celebrate() -> void:
	if action == "slide":
		happy = 1.5
		return
	if action == "sleep":
		_wake()
	if not is_baby and not bow.visible:
		bow.visible = true
		bow.scale = Vector3.ONE * 0.01
		create_tween().tween_property(bow, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	happy = 2.5
	start_action("dance", 1.8)


## Reacción al tocarlo: varía para que no aburra.
func poke() -> void:
	if action == "slide":
		happy = 1.5
		return
	happy = 1.6
	if action == "sleep":
		_wake()
		jump(3.0)
		say("oink")
		return
	var r := randf()
	if r < 0.4:
		action = ""
		jump()
		say("squeal" if randf() < 0.15 else "oink")
	elif r < 0.65:
		start_action("dance", 1.6)
		say("happy")
	elif r < 0.85:
		start_action("belly", 1.8)  # se pone panza arriba para que le rasquen
		say("happy", 0.8)
	else:
		spin()
		say("squeal")


func _wake() -> void:
	action = ""
	action_timer = 0.0
	message.emit("¡Buenos días! 🐷" if not is_baby else "¡El bebé se despertó! 🐽")


func go_to(p: Vector3, spd := 2.0, kind := "") -> void:
	if action == "sleep":
		_wake()
	if action == "slide":
		return
	action = ""
	dest = Vector3(clampf(p.x, -main.HX + 0.75, main.HX - 0.75), 0, clampf(p.z, -main.HZ + 0.75, main.HZ - 0.75))
	path = main.route(position, dest)
	target = path.pop_front()
	target_speed = spd
	target_kind = kind
	has_target = true


func head_world() -> Vector3:
	return head_pivot.global_position


func sleeping() -> bool:
	return action == "sleep"


# ===================================================================== bucle

func _process(dt: float) -> void:
	t += dt
	_think(dt)
	_animate(dt)


func _think(dt: float) -> void:
	# salto y giro
	if jump_y > 0.0 or jump_v > 0.0:
		jump_v -= 9.8 * dt
		jump_y += jump_v * dt
		if jump_y <= 0.0:
			jump_y = 0.0
			jump_v = 0.0
			land_squash = 0.25  # aplastadito al caer
	if spin_left > 0.0:
		var s := minf(spin_left, dt * 9.0)
		heading += s
		spin_left -= s

	# la comida manda (salvo si duerme)
	var food = null
	if action != "sleep":
		food = main.nearest_landed_food(position)
	if food != null and action != "eat" and action != "slide":
		var fp := Vector3(food.position.x, 0, food.position.z)
		if target_kind != "food" or dest.distance_to(fp) > 0.01:
			if target_kind != "food":
				say("oink", 0.8)
			go_to(fp, 2.4, "food")

	# acciones en el sitio
	if action != "":
		action_timer -= dt
		_action_tick(dt)
		if action_timer <= 0.0:
			_action_end()
		if action != "slide":
			_keep_inside()
		return

	if has_target:
		stuck_t += dt
		if stuck_t > 3.0:
			if position.distance_to(last_pos) < 0.3 and target_kind == "bed" and main.hut_inside(position):
				_arrived(null)  # no llega a su sitio exacto: duerme donde está, dentro de la casita
			elif position.distance_to(last_pos) < 0.3 and target_kind != "food":
				has_target = false
				path.clear()
				idle_timer = randf_range(0.3, 1.0)
			stuck_t = 0.0
			last_pos = position
	if has_target:
		if path.is_empty() and target_kind == "play" and is_instance_valid(play_buddy):
			target = Vector3(play_buddy.position.x, 0, play_buddy.position.z)
		elif path.is_empty() and target_kind == "ball":
			target = Vector3(main.ball.position.x, 0, main.ball.position.z)
		var d := target - Vector3(position.x, 0, position.z)
		var dist := d.length()
		var want := atan2(d.x, d.z)
		var diff := wrapf(want - heading, -PI, PI)
		if spin_left <= 0.0:
			heading += clampf(diff, -5.0 * dt, 5.0 * dt)
		var arrive := 0.15
		if not path.is_empty():
			arrive = 0.35
		else:
			match target_kind:
				"food": arrive = 0.95 * scale.x / 1.2
				"nuzzle": arrive = 1.1
				"play": arrive = 0.9
				"ball": arrive = 0.55
				"mom": arrive = 1.3
				"slide": arrive = 0.25
				"bed": arrive = 0.7
		if dist < arrive and not path.is_empty():
			target = path.pop_front()
		elif dist < arrive:
			_arrived(food)
		else:
			var goal := minf(target_speed * speed_mult, dist * 2.5 + 0.4) if absf(diff) < 1.1 else 0.25
			speed = lerpf(speed, goal, minf(1.0, dt * 6.0))
			position.x += sin(heading) * speed * dt
			position.z += cos(heading) * speed * dt
			walk_phase += speed * dt * (9.5 if is_baby else 7.5)
	else:
		speed = lerpf(speed, 0.0, minf(1.0, dt * 6.0))
		idle_timer -= dt
		if idle_timer <= 0.0:
			_choose_next()

	_keep_inside()
	_check_mud()

	snort_timer -= dt
	if snort_timer <= 0.0:
		snort_timer = randf_range(6.0, 14.0)
		if speed < 0.3:
			say("snort", 0.6)


func _arrived(food) -> void:
	has_target = false
	speed = 0.0
	match target_kind:
		"food":
			if food != null:
				main.eat_food(food, self)
				start_action("eat", 1.1)
		"drink":
			start_action("drink", 2.4)
			heading = 0.0
			say("drink")
			message.emit("¡Me lavo en el agua! 💦" if muddy > 0.2 else "Glu glu glu… 💧")
		"play":
			# lo alcanza: saltito y a correr hacia otro lado
			jump(2.6)
			say("oink", 0.7)
			if is_instance_valid(play_buddy) and play_buddy.action == "":
				play_buddy.jump(2.4)
			idle_timer = randf_range(0.2, 1.0)
		"ball":
			idle_timer = randf_range(0.3, 1.2)
		"bed":
			start_action("sleep", 9999.0)
			heading = randf() * TAU
		"slide":
			if main.slide_free():
				main.slide_take(self)
				start_action("slide", 99.0)
				slide_t = 0.0
			else:
				idle_timer = 0.8
		"hut":
			start_action("sniff", randf_range(1.5, 3.0))
			message.emit("¡Visitando la casita! 🏠" if not is_baby else "¡El bebé se mete en la casita! 🏠")
		"nuzzle":
			if mom != null and not mom.sleeping():
				happy = 2.0
				mom.happy = 2.0
				jump(2.0)
				say("happy", 0.6)
				main.burst(position + Vector3(0, 1.0, 0), 3)
			idle_timer = randf_range(0.5, 1.5)
		_:
			if is_baby and mom != null and mom.sleeping():
				start_action("sleep", randf_range(6.0, 9.0))
				target_kind = ""
				return
			# llegó a su sitio: a veces hace algo
			var r := randf()
			if r < 0.3:
				start_action("sniff", randf_range(1.2, 2.2))
			elif r < 0.42:
				start_action("sit", randf_range(2.0, 4.0))
			elif r < 0.5 and not is_baby:
				start_action("dance", 1.6)
			elif r < 0.56 and (not is_baby or (mom != null and mom.sleeping())):
				start_action("sleep", randf_range(7.0, 11.0))
				message.emit("Zzz… 😴" if not is_baby else "El bebé se echa la siesta 😴")
			else:
				idle_timer = randf_range(0.6, 2.6)
	target_kind = ""


func _choose_next() -> void:
	var r := randf()
	if main.is_night():
		go_to(bed, 1.3, "bed")
		return
	if r < 0.1 and main.slide_free():
		go_to(main.SLIDE_FOOT, 1.8, "slide")
		return
	if r < 0.15:
		go_to(main.HUT_SPOTS.pick_random(), 1.3, "hut")
		return
	r = randf()
	if is_baby:
		var far_from_mom: bool = mom != null and position.distance_to(mom.position) > 4.0
		if mom != null and (far_from_mom or mom.sleeping()):
			# con mamá (y si duerme, a dormir pegadito)
			var side := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 1.2
			go_to(mom.position + side, 1.6, "mom")
			if mom.sleeping():
				target_kind = ""
			return
		if r < 0.3:
			var others: Array = main.babies.filter(func(b): return b != self)
			if not others.is_empty():
				play_buddy = others.pick_random()
				go_to(play_buddy.position, 2.6, "play")
				return
		if r < 0.55 and absf(main.ball.position.x) < main.HX - 1.8 and absf(main.ball.position.z) < main.HZ - 1.8:
			go_to(main.ball.position, 2.3, "ball")
			return
		if r < 0.65:
			go_to(main.MUD + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.4, 0.4)), 1.8, "mud")
			return
		if mom != null and r < 0.75:
			go_to(mom.position, 2.0, "nuzzle")
			return
		if mom != null:
			var near := mom.position + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
			go_to(near, randf_range(1.2, 2.0))
			return
	if r < 0.16:
		go_to(main.MUD + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.3, 0.3)), 1.2, "mud")
	elif r < 0.26 or muddy > 0.7:
		go_to(Vector3(main.TROUGH.x, 0, main.TROUGH.z - main.TROUGH_HALF.y - 0.85), 1.2, "drink")
	elif r < 0.34:
		go_to(main.ball.position, 1.6, "ball")
	else:
		go_to(Vector3(randf_range(-main.HX + 1.0, main.HX - 1.0), 0, randf_range(-main.HZ + 1.0, main.HZ - 1.0)), randf_range(0.9, 1.5))


func _check_mud() -> void:
	var m := Vector2((position.x - main.MUD.x) / main.MUD_R.x, (position.z - main.MUD.z) / main.MUD_R.y)
	var now_in := m.length_squared() < 0.75
	if now_in and not in_mud:
		say("splash")
		happy = 2.0
		main.splash_at(position)
		if randf() < 0.7:
			start_action("roll", 2.6)
			say("happy", 0.8, 0.3)
			message.emit("¡A revolcarse en el barro! 🟤" if not is_baby else "¡El bebé se revuelca! 🟤")
	if now_in:
		muddy = minf(1.0, muddy + get_process_delta_time() * 0.5)
	elif muddy > 0.0:
		muddy = maxf(0.0, muddy - get_process_delta_time() * 0.012)
	in_mud = now_in


func _action_tick(dt: float) -> void:
	match action:
		"roll":
			muddy = minf(1.0, muddy + dt * 0.6)
		"slide":
			slide_t += dt
			var pose: Array = main.slide_pose(slide_t)
			position = pose[0]
			heading = pose[1]
			match pose[2]:
				"climb": slide_tilt = -0.9
				"top": slide_tilt = 0.0
				"slide":
					slide_tilt = 0.5
					if happy <= 0.0:
						happy = 2.0
						say("squeal", 0.9)
						message.emit("¡Uiiii, por el tobogán! 🛝" if not is_baby else "¡El bebé baja por el tobogán! 🛝")
				"hop": slide_tilt = 0.0
				"done":
					slide_tilt = 0.0
					position.y = 0.0
					main.slide_release(self)
					action_timer = 0.0
		"sleep":
			if action_timer > 9000.0 and not main.is_night():
				action_timer = 0.0
			zzz_timer -= dt
			if zzz_timer <= 0.0:
				zzz_timer = 1.1
				main.zzz_at(head_world() + Vector3(0, 0.3, 0))
		"dance":
			if jump_y <= 0.01 and fmod(action_timer, 0.4) < dt * 1.5:
				jump(1.8)
			heading += sin(t * 10.0) * dt * 3.0


func _action_end() -> void:
	var was := action
	action = ""
	match was:
		"drink":
			muddy = 0.0
			idle_timer = 0.8
		"roll":
			start_action("shake", 0.9)
			main.mud_drops(position, scale.x)
			return
		"sleep":
			say("snort", 0.5)
			idle_timer = randf_range(0.3, 2.0)
		"slide":
			idle_timer = 0.4
			jump(2.4)
		_:
			idle_timer = randf_range(0.4, 1.8)


func _keep_inside() -> void:
	position.x = clampf(position.x, -main.HX + 0.7, main.HX - 0.7)
	position.z = clampf(position.z, -main.HZ + 0.7, main.HZ - 0.7)
	for box in main.obstacles:
		var c: Vector3 = box[0]
		var half: Vector2 = box[1]
		var minx := c.x - half.x - radius * 0.7
		var maxx := c.x + half.x + radius * 0.7
		var minz := c.z - half.y - radius * 0.7
		var maxz := c.z + half.y + radius * 0.7
		if position.x > minx and position.x < maxx and position.z > minz and position.z < maxz:
			var dl := position.x - minx
			var dr := maxx - position.x
			var db := position.z - minz
			var dtp := maxz - position.z
			var mm := minf(minf(dl, dr), minf(db, dtp))
			if mm == dl: position.x = minx
			elif mm == dr: position.x = maxx
			elif mm == db: position.z = minz
			else: position.z = maxz


# ===================================================================== animación

func _animate(dt: float) -> void:
	rotation.y = heading
	var moving := minf(1.0, speed / speed_mult)
	var air := jump_y > 0.02
	var k := minf(1.0, dt * 6.0)

	# objetivos de postura según la acción
	var lie_goal := 0.0
	var roll_goal := 0.0
	var sit_goal := 0.0
	match action:
		"sleep":
			lie_goal = 1.0
			roll_goal = 0.25
		"roll":
			lie_goal = 1.0
			roll_goal = 1.6 + sin(t * 5.0) * 0.9   # se revuelca de lado a lado
		"belly":
			lie_goal = 1.0
			roll_goal = 2.6 + sin(t * 8.0) * 0.15  # panza arriba
		"sit":
			sit_goal = 1.0
	lie = lerpf(lie, lie_goal, k)
	roll = lerpf(roll, roll_goal, minf(1.0, dt * 5.0))
	sit_k = lerpf(sit_k, sit_goal, k)

	var bob := absf(sin(walk_phase)) * 0.05 * moving
	body_pivot.position.y = jump_y + bob - lie * 0.3
	var body := body_node()
	body.rotation.z = roll + sin(walk_phase) * 0.05 * moving
	body.rotation.x = -sit_k * 0.45
	body_pivot.rotation.x = lerpf(body_pivot.rotation.x, slide_tilt, minf(1.0, dt * 10.0))
	body_pivot.position.z = -sit_k * 0.1
	if action == "shake":
		body.rotation.z = sin(t * 45.0) * 0.35
	var breath := 1.0 + sin(t * (1.4 if action == "sleep" else 2.4)) * (0.03 if action == "sleep" else 0.015)
	var sq := 1.0
	if land_squash > 0.0:
		land_squash -= dt
		sq = 1.0 - sin(land_squash / 0.25 * PI) * 0.16
	elif jump_y > 0.05:
		sq = 1.0 + minf(absf(jump_v) * 0.025, 0.12)  # estirado en el aire
	body_pivot.scale = Vector3(breath / sqrt(sq), sq / breath, 1.0 / sqrt(sq))

	for i in legs.size():
		var phase := walk_phase + (0.0 if i == 0 or i == 3 else PI)
		var rot := sin(phase) * 0.55 * moving
		if air:
			rot = 0.5 if i < 2 else -0.5
		if lie > 0.3:
			rot = (1.2 if i < 2 else -1.2) * lie
		if action == "roll" or action == "belly":
			rot = sin(t * 14.0 + i) * 0.7  # pataleo
		if sit_k > 0.3 and i >= 2:
			rot = -1.3 * sit_k
		legs[i].rotation.x = lerpf(legs[i].rotation.x, rot, minf(1.0, dt * 14.0))

	# cabeza
	var head_x := 0.0
	match action:
		"eat": head_x = 0.5 + sin(t * 16.0) * 0.12
		"drink": head_x = 0.45 + sin(t * 10.0) * 0.05
		"sniff": head_x = 0.4 + sin(t * 9.0) * 0.08
		"sleep": head_x = 0.25
		"sit": head_x = -0.2 + sin(t * 2.0) * 0.08
	if action == "" and speed < 0.2:
		head_x = sin(t * 9.0) * 0.04
	head_pivot.rotation.x = lerpf(head_pivot.rotation.x, head_x, minf(1.0, dt * 8.0))
	head_pivot.rotation.y = sin(t * 0.9) * 0.25 if action == "sit" else lerpf(head_pivot.rotation.y, 0.0, k)
	head_pivot.rotation.z = sin(t * 1.3) * 0.06

	var flap := sin(walk_phase * 0.5) * 0.25 * moving + (sin(t * 14.0) * 0.15 if happy > 0.0 else 0.0)
	if action == "shake":
		flap = sin(t * 45.0) * 0.5
	for i in ears.size():
		var sx := -1.0 if i == 0 else 1.0
		ears[i].rotation = Vector3(0.7 + flap, 0, -0.5 * sx + flap * 0.5 * sx)

	tail.rotation.y = sin(t * (18.0 if happy > 0.0 or is_baby else 5.0)) * 0.5
	if happy > 0.0:
		happy -= dt

	blink_timer -= dt
	if blink_timer <= 0.0:
		blink_timer = randf_range(2.0, 5.0)
	var closed := blink_timer < 0.13 or happy > 1.2 or action == "sleep"
	for e in eyes:
		e.scale.y = lerpf(e.scale.y, 0.12 if closed else 1.0, minf(1.0, dt * 25.0))

	var mud_k := muddy * 0.75
	skin.albedo_color = base_pink.lerp(MUD_COLOR, mud_k)
	skin_dark.albedo_color = base_dark.lerp(MUD_COLOR.darkened(0.15), mud_k)
	snout_mat.albedo_color = base_snout.lerp(MUD_COLOR, mud_k * 0.6)
