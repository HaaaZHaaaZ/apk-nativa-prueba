extends Node3D
## Cerdita 3D hecha con piezas (esferas, cilindros, toro) y animada por codigo.
## Adelante = +Z local. La IA es la misma que en la version Kotlin:
## pasea, va a la comida, se mete en el barro, bebe y se lava en el bebedero.

signal tapped_reaction
signal ate(kind: int)
signal message(text: String)

var main  # main.gd (sin tipo para acceder a sus constantes)

# --- estado de movimiento ---
var heading := 0.0
var speed := 0.0
var target := Vector3.ZERO
var has_target := false
var target_speed := 1.2
var going_to_drink := false
var drink_timer := 0.0
var idle_timer := 1.5
var snort_timer := 4.0
var blink_timer := 2.5
var walk_phase := 0.0
var jump_y := 0.0
var jump_v := 0.0
var spin_left := 0.0
var happy := 0.0
var muddy := 0.0
var in_mud := false
var t := 0.0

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

const PINK := Color(1.0, 0.56, 0.68)
const PINK_DARK := Color(0.93, 0.42, 0.56)
const SNOUT := Color(0.98, 0.42, 0.58)
const MUD_COLOR := Color(0.42, 0.29, 0.2)


func _ready() -> void:
	scale = Vector3.ONE * 1.2
	_build()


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
	skin = _mat(PINK, 0.6)
	skin_dark = _mat(PINK_DARK, 0.6)
	snout_mat = _mat(SNOUT, 0.45)
	var black := _mat(Color(0.08, 0.06, 0.06), 0.25)
	var white := _mat(Color(1, 1, 1), 0.3)
	var hoof := _mat(Color(0.35, 0.24, 0.2), 0.7)
	var blush := _mat(Color(1.0, 0.45, 0.6), 0.7)
	var nostril := _mat(Color(0.55, 0.15, 0.3), 0.6)

	body_pivot = Node3D.new()
	add_child(body_pivot)

	# Cuerpo redondito
	_part(_sphere(0.5, 32), skin, body_pivot, Vector3(0, 0.64, 0), Vector3(0.98, 0.88, 1.28))
	# Barriguita algo mas clara
	_part(_sphere(0.42), _mat(Color(1.0, 0.7, 0.78), 0.7), body_pivot, Vector3(0, 0.5, 0.05), Vector3(0.9, 0.6, 1.12))

	# Patas con pivote en la cadera para que caminen
	for p in [Vector3(0.25, 0.4, 0.36), Vector3(-0.25, 0.4, 0.36), Vector3(0.25, 0.4, -0.34), Vector3(-0.25, 0.4, -0.34)]:
		var pivot := Node3D.new()
		pivot.position = p
		body_pivot.add_child(pivot)
		_part(_cyl(0.13, 0.12, 0.3), skin_dark, pivot, Vector3(0, -0.14, 0))
		_part(_cyl(0.12, 0.13, 0.09), hoof, pivot, Vector3(0, -0.33, 0))
		legs.append(pivot)

	# Cabeza
	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0, 0.86, 0.6)
	body_pivot.add_child(head_pivot)
	_part(_sphere(0.4, 32), skin, head_pivot, Vector3(0, 0, 0.08), Vector3(1.0, 0.92, 0.95))
	# Hocico
	_part(_cyl(0.17, 0.18, 0.16), snout_mat, head_pivot, Vector3(0, -0.07, 0.46), Vector3.ONE, Vector3(PI / 2, 0, 0))
	for sx in [-1.0, 1.0]:
		_part(_sphere(0.04, 12), nostril, head_pivot, Vector3(0.06 * sx, -0.06, 0.545), Vector3(0.8, 1.3, 0.4))
		# Ojos con brillo
		var eye := Node3D.new()
		eye.position = Vector3(0.16 * sx, 0.1, 0.42)
		head_pivot.add_child(eye)
		_part(_sphere(0.085, 16), white, eye, Vector3.ZERO)
		_part(_sphere(0.058, 16), black, eye, Vector3(0, 0, 0.045))
		_part(_sphere(0.02, 8), white, eye, Vector3(-0.018, 0.025, 0.098))
		eyes.append(eye)
		# Mofletes
		_part(_sphere(0.08, 12), blush, head_pivot, Vector3(0.27 * sx, -0.08, 0.3), Vector3(1.0, 0.6, 0.4))
		# Orejas que aletean
		var ear := Node3D.new()
		ear.position = Vector3(0.22 * sx, 0.28, 0.0)
		ear.rotation = Vector3(0.7, 0, -0.5 * sx)
		head_pivot.add_child(ear)
		_part(_sphere(0.15, 16), skin_dark, ear, Vector3(0, 0.14, 0), Vector3(0.95, 1.35, 0.32))
		ears.append(ear)

	# Rabito en espiral (toro + punta)
	tail = Node3D.new()
	tail.position = Vector3(0, 0.74, -0.64)
	body_pivot.add_child(tail)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.05
	torus.outer_radius = 0.11
	_part(torus, skin_dark, tail, Vector3(0, 0.02, -0.08), Vector3.ONE, Vector3(PI / 2, 0, 0))
	_part(_sphere(0.04, 8), skin_dark, tail, Vector3(0, 0.12, -0.08))

	# Lazo (oculto hasta que explota un globo)
	bow = Node3D.new()
	bow.position = Vector3(0, 0.36, 0.0)
	bow.visible = false
	head_pivot.add_child(bow)
	var bow_mat := _mat(Color(0.95, 0.15, 0.45), 0.4)
	_part(_sphere(0.1, 12), bow_mat, bow, Vector3(0.11, 0.02, 0), Vector3(1.2, 0.8, 0.45), Vector3(0, 0, 0.3))
	_part(_sphere(0.1, 12), bow_mat, bow, Vector3(-0.11, 0.02, 0), Vector3(1.2, 0.8, 0.45), Vector3(0, 0, -0.3))
	_part(_sphere(0.05, 10), _mat(Color(0.75, 0.05, 0.3), 0.4), bow, Vector3(0, 0.02, 0.01))

	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	_pick_wander_target()


# ===================================================================== acciones

func jump(v := 3.4) -> void:
	if jump_y <= 0.01:
		jump_v = v


func spin() -> void:
	spin_left = TAU
	jump(2.6)


func celebrate() -> void:
	if not bow.visible:
		bow.visible = true
		bow.scale = Vector3.ONE * 0.01
		create_tween().tween_property(bow, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	happy = 2.5
	jump(3.0)


func go_to(p: Vector3) -> void:
	target = Vector3(clampf(p.x, -main.HX + 0.8, main.HX - 0.8), 0, clampf(p.z, -main.HZ + 0.8, main.HZ - 0.8))
	target_speed = 2.0
	has_target = true
	going_to_drink = false
	drink_timer = 0.0


func head_world() -> Vector3:
	return head_pivot.global_position


# ===================================================================== bucle

func _process(dt: float) -> void:
	t += dt
	_step_motion(dt)
	_animate(dt)


func _step_motion(dt: float) -> void:
	# salto
	if jump_y > 0.0 or jump_v > 0.0:
		jump_v -= 9.8 * dt
		jump_y += jump_v * dt
		if jump_y <= 0.0:
			jump_y = 0.0
			jump_v = 0.0
	if spin_left > 0.0:
		var s := minf(spin_left, dt * 9.0)
		heading += s
		spin_left -= s

	# la comida manda
	var food = main.nearest_landed_food(position)
	if food != null:
		var fp: Vector3 = food.position
		if not has_target or target.distance_to(Vector3(fp.x, 0, fp.z)) > 0.01:
			if not has_target or target_speed < 2.0:
				main.play_sfx("oink", position)
			target = Vector3(fp.x, 0, fp.z)
			has_target = true
			target_speed = 2.3
			going_to_drink = false
			drink_timer = 0.0

	if drink_timer > 0.0:
		drink_timer -= dt
		speed = 0.0
		if drink_timer <= 0.0:
			muddy = 0.0
			idle_timer = 1.0
		_keep_inside()
		return

	if has_target:
		var d := target - Vector3(position.x, 0, position.z)
		var dist := d.length()
		var want := atan2(d.x, d.z)
		var diff := wrapf(want - heading, -PI, PI)
		if spin_left <= 0.0:
			heading += clampf(diff, -5.0 * dt, 5.0 * dt)
		var arrive := 0.95 if food != null else 0.15
		if dist < arrive:
			has_target = false
			speed = 0.0
			if food != null:
				main.eat_food(food)
				happy = 1.5
			elif going_to_drink:
				going_to_drink = false
				drink_timer = 2.2
				heading = 0.0  # mirando al bebedero (+Z)
				main.play_sfx("drink", position)
				message.emit("¡Me lavo en el agua! 💦" if muddy > 0.2 else "Glu glu glu… 💧")
			else:
				idle_timer = randf_range(0.8, 3.2)
		else:
			var goal := minf(target_speed, dist * 2.5 + 0.4) if absf(diff) < 1.1 else 0.25
			speed = lerpf(speed, goal, minf(1.0, dt * 6.0))
			position.x += sin(heading) * speed * dt
			position.z += cos(heading) * speed * dt
			walk_phase += speed * dt * 7.5
	else:
		speed = lerpf(speed, 0.0, minf(1.0, dt * 6.0))
		idle_timer -= dt
		if idle_timer <= 0.0:
			_pick_wander_target()

	_keep_inside()

	# barro
	var m := Vector2((position.x - main.MUD.x) / main.MUD_R.x, (position.z - main.MUD.z) / main.MUD_R.y)
	var now_in := m.length_squared() < 0.8
	if now_in and not in_mud:
		main.play_sfx("splash", position)
		main.play_sfx("happy", position, 0.25)
		happy = 2.0
		message.emit("¡Barro! ¡Qué gustito! 🟤")
		main.splash_at(position)
	if now_in:
		muddy = minf(1.0, muddy + dt * 0.5)
	elif muddy > 0.0:
		muddy = maxf(0.0, muddy - dt * 0.015)
	in_mud = now_in

	snort_timer -= dt
	if snort_timer <= 0.0:
		snort_timer = randf_range(5.0, 12.0)
		if speed < 0.3:
			main.play_sfx("snort", position, 0.0, 0.7)


func _keep_inside() -> void:
	position.x = clampf(position.x, -main.HX + 0.75, main.HX - 0.75)
	position.z = clampf(position.z, -main.HZ + 0.75, main.HZ - 0.75)
	var tr: Vector3 = main.TROUGH
	var half: Vector2 = main.TROUGH_HALF
	var minx := tr.x - half.x - 0.6
	var maxx := tr.x + half.x + 0.6
	var minz := tr.z - half.y - 0.6
	var maxz := tr.z + half.y + 0.6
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


func _pick_wander_target() -> void:
	var r := randf()
	going_to_drink = false
	if r < 0.18:
		target = Vector3(main.MUD.x + randf_range(-0.3, 0.3), 0, main.MUD.z + randf_range(-0.2, 0.2))
	elif r < 0.28 or muddy > 0.7:
		target = Vector3(main.TROUGH.x, 0, main.TROUGH.z - main.TROUGH_HALF.y - 0.85)
		going_to_drink = true
	else:
		target = Vector3(randf_range(-main.HX + 1.0, main.HX - 1.0), 0, randf_range(-main.HZ + 1.0, main.HZ - 1.0))
	target_speed = randf_range(0.9, 1.5)
	has_target = true


func _animate(dt: float) -> void:
	rotation.y = heading
	var moving := minf(1.0, speed)
	var air := jump_y > 0.02
	var bob := absf(sin(walk_phase)) * 0.05 * moving
	body_pivot.position.y = jump_y + bob
	# balanceo del cuerpo al andar y respiracion en reposo
	body_pivot.rotation.z = sin(walk_phase) * 0.05 * moving
	var breath := 1.0 + sin(t * 2.4) * 0.015
	body_pivot.scale = Vector3(breath, 1.0 / breath, 1.0)

	for i in legs.size():
		var phase := walk_phase + (0.0 if i == 0 or i == 3 else PI)
		var target_rot := (0.5 if i < 2 else -0.5) if air else sin(phase) * 0.55 * moving
		legs[i].rotation.x = lerpf(legs[i].rotation.x, target_rot, minf(1.0, dt * 14.0))

	# cabeza: olisquea parada, baja a beber
	var sniff := sin(t * 9.0) * 0.04 if speed < 0.2 and drink_timer <= 0.0 else 0.0
	var head_down := 0.45 if drink_timer > 0.0 else 0.0
	head_pivot.rotation.x = lerpf(head_pivot.rotation.x, head_down + sniff, minf(1.0, dt * 8.0))
	head_pivot.rotation.z = sin(t * 1.3) * 0.06

	# orejas
	var flap := sin(walk_phase * 0.5) * 0.25 * moving + (sin(t * 14.0) * 0.15 if happy > 0.0 else 0.0)
	for i in ears.size():
		var sx := -1.0 if i == 0 else 1.0
		ears[i].rotation = Vector3(0.7 + flap, 0, -0.5 * sx + flap * 0.5 * sx)

	# rabito
	tail.rotation.y = sin(t * (18.0 if happy > 0.0 else 5.0)) * 0.5
	if happy > 0.0:
		happy -= dt

	# parpadeo (o ojos cerrados de felicidad)
	blink_timer -= dt
	if blink_timer <= 0.0:
		blink_timer = randf_range(2.0, 5.0)
	var closed := blink_timer < 0.13 or happy > 1.2
	for e in eyes:
		e.scale.y = lerpf(e.scale.y, 0.12 if closed else 1.0, minf(1.0, dt * 25.0))

	# barro: la piel se oscurece
	var mud_k := muddy * 0.75
	skin.albedo_color = PINK.lerp(MUD_COLOR, mud_k)
	skin_dark.albedo_color = PINK_DARK.lerp(MUD_COLOR.darkened(0.15), mud_k)
	snout_mat.albedo_color = SNOUT.lerp(MUD_COLOR, mud_k * 0.6)
