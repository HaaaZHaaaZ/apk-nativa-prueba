extends Node3D
## Pollito amarillo hecho con piezas. Corretea a saltitos, picotea, aletea,
## sigue al pollito líder, usa el tobogán y de noche duerme en su nido.

var main
var leader: Node3D = null
var radius := 0.3
var is_baby := true
var jump_y := 0.0
var voice_pitch := 1.0
var heading := 0.0
var speed := 0.0
var target := Vector3.ZERO
var has_target := false
var idle_timer := 1.0
var peep_timer := 5.0
var action := ""
var action_timer := 0.0
var slide_t := 0.0
var hop := 0.0
var t := 0.0
var nest_spot := Vector3.ZERO
var stuck_t := 0.0
var last_pos := Vector3.ZERO

var body: Node3D
var head: Node3D
var wings: Array[Node3D] = []
var legs: Array[Node3D] = []
var eyes: Array[Node3D] = []


func _mat(c: Color, rough := 0.6) -> StandardMaterial3D:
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


func _sphere(r: float, segs := 16) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = segs
	s.rings = segs / 2
	return s


func _ready() -> void:
	voice_pitch = randf_range(0.95, 1.2)
	var yellow := _mat(Color(1.0, 0.86, 0.25))
	var orange := _mat(Color(1.0, 0.55, 0.1), 0.5)
	var black := _mat(Color(0.05, 0.05, 0.05), 0.2)
	var white := _mat(Color.WHITE, 0.3)
	body = Node3D.new()
	add_child(body)
	_part(_sphere(0.16), yellow, body, Vector3(0, 0.2, 0), Vector3(1.0, 0.95, 1.1))
	head = Node3D.new()
	head.position = Vector3(0, 0.36, 0.08)
	body.add_child(head)
	_part(_sphere(0.11), yellow, head, Vector3.ZERO)
	var beak := CylinderMesh.new()
	beak.top_radius = 0.0
	beak.bottom_radius = 0.04
	beak.height = 0.08
	_part(beak, orange, head, Vector3(0, -0.01, 0.12), Vector3.ONE, Vector3(PI / 2, 0, 0))
	_part(_sphere(0.03, 8), yellow, head, Vector3(0, 0.11, 0.0), Vector3(0.6, 1.2, 1.2))  # copete
	for sx in [-1.0, 1.0]:
		var e := Node3D.new()
		e.position = Vector3(0.055 * sx, 0.03, 0.085)
		head.add_child(e)
		_part(_sphere(0.026, 10), black, e, Vector3.ZERO)
		_part(_sphere(0.008, 6), white, e, Vector3(-0.006, 0.01, 0.02))
		eyes.append(e)
		var w := Node3D.new()
		w.position = Vector3(0.14 * sx, 0.24, -0.02)
		body.add_child(w)
		_part(_sphere(0.08, 10), yellow, w, Vector3(0.02 * sx, -0.03, 0), Vector3(0.35, 0.8, 1.1))
		wings.append(w)
		var leg := Node3D.new()
		leg.position = Vector3(0.06 * sx, 0.07, 0)
		body.add_child(leg)
		var c := CylinderMesh.new()
		c.top_radius = 0.012
		c.bottom_radius = 0.012
		c.height = 0.08
		_part(c, orange, leg, Vector3(0, -0.035, 0))
		_part(_sphere(0.03, 8), orange, leg, Vector3(0, -0.07, 0.02), Vector3(1, 0.3, 1.3))
		legs.append(leg)
	heading = randf() * TAU


func head_world() -> Vector3:
	return head.global_position


func sleeping() -> bool:
	return action == "sleep"


func poke() -> void:
	if action == "slide":
		return
	action = "flap"
	action_timer = 0.8
	jump_y = 0.001
	hop = 3.0
	main.play_sfx("peeps", position, 0.0, 0.9, voice_pitch * 1.1)


func go_to(p: Vector3, _spd := 1.5) -> void:
	if action == "slide":
		return
	action = ""
	target = Vector3(clampf(p.x, -main.HX + 0.5, main.HX - 0.5), 0, clampf(p.z, -main.HZ + 0.5, main.HZ - 0.5))
	has_target = true


func _process(dt: float) -> void:
	t += dt
	# saltitos
	if jump_y > 0.0 or hop > 0.0:
		hop -= 9.8 * dt
		jump_y += hop * dt
		if jump_y <= 0.0:
			jump_y = 0.0
			hop = 0.0

	if action == "slide":
		slide_t += dt
		var pose: Array = main.slide_pose(slide_t)
		position = pose[0]
		heading = pose[1]
		if pose[2] == "done":
			position.y = 0.0
			action = ""
			main.slide_release(self)
			main.play_sfx("peeps", position, 0.0, 1.0, voice_pitch * 1.25)
		_animate(dt)
		return

	if main.is_night():
		if action != "sleep":
			if Vector2(position.x - nest_spot.x, position.z - nest_spot.z).length() > 0.3:
				_move_towards(nest_spot, 1.4, dt)
				main.keep_out_of_obstacles(self)
				_animate(dt)
				return
			action = "sleep"
		_animate(dt)
		return
	elif action == "sleep":
		action = ""
		main.play_sfx("peeps", position, randf() * 0.6, 0.6, voice_pitch)

	if action != "":
		action_timer -= dt
		if action_timer <= 0.0:
			action = ""
			idle_timer = randf_range(0.3, 1.5)
		_animate(dt)
		return

	if has_target:
		# si no avanza (algo en medio), busca otro sitio
		stuck_t += dt
		if stuck_t > 2.0:
			if position.distance_to(last_pos) < 0.25:
				has_target = false
				idle_timer = 0.2
				go_to(Vector3(randf_range(-4.0, 4.0), 0, randf_range(-2.0, 3.0)))
			stuck_t = 0.0
			last_pos = position
	if has_target:
		if _move_towards(target, 1.5, dt):
			has_target = false
			if target == main.SLIDE_FOOT and main.slide_free():
				action = "slide"
				slide_t = 0.0
				main.slide_take(self)
			else:
				action = "peck"
				action_timer = randf_range(0.8, 2.0)
	else:
		idle_timer -= dt
		if idle_timer <= 0.0:
			var r := randf()
			if r < 0.12 and main.slide_free():
				go_to(main.SLIDE_FOOT)
			elif leader != null and r < 0.6:
				var behind: Vector3 = leader.position - Vector3(sin(leader.heading), 0, cos(leader.heading)) * 0.5
				go_to(behind + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3)))
			else:
				go_to(position + Vector3(randf_range(-3.5, 3.5), 0, randf_range(-3.5, 3.5)))
	main.keep_out_of_obstacles(self)

	peep_timer -= dt
	if peep_timer <= 0.0:
		peep_timer = randf_range(5.0, 14.0)
		main.play_sfx("peeps", position, 0.0, 0.4, voice_pitch)
	_animate(dt)


## Avanza a saltitos hacia p; devuelve true al llegar.
func _move_towards(p: Vector3, spd: float, dt: float) -> bool:
	var d := p - Vector3(position.x, 0, position.z)
	var dist := d.length()
	if dist < 0.2:
		speed = 0.0
		return true
	var diff := wrapf(atan2(d.x, d.z) - heading, -PI, PI)
	heading += clampf(diff, -8.0 * dt, 8.0 * dt)
	speed = lerpf(speed, spd, minf(1.0, dt * 6.0))
	position.x += sin(heading) * speed * dt
	position.z += cos(heading) * speed * dt
	if jump_y <= 0.0:
		hop = 1.3
		jump_y = 0.001
	return false


func _animate(dt: float) -> void:
	rotation.y = heading
	body.position.y = jump_y
	var flap := 0.0
	if action == "flap" or action == "slide" or jump_y > 0.05:
		flap = sin(t * 30.0) * 0.8
	for i in wings.size():
		var sx := -1.0 if i == 0 else 1.0
		wings[i].rotation.z = sx * (0.1 + absf(flap))
	var head_x := 0.0
	match action:
		"peck": head_x = 0.6 if fmod(t, 0.5) < 0.18 else 0.1
		"sleep": head_x = 0.5
	head.rotation.x = lerpf(head.rotation.x, head_x, minf(1.0, dt * 20.0))
	body.scale = Vector3(1, 0.75, 1) if action == "sleep" else Vector3.ONE
	for i in legs.size():
		legs[i].rotation.x = sin(t * 18.0 + i * PI) * 0.6 * minf(1.0, speed)
	var closed := action == "sleep" or fmod(t + position.x, 3.5) < 0.12
	for e in eyes:
		e.scale.y = 0.15 if closed else 1.0
