extends Node3D
## Animal de granja con modelo 3D animado (Quaternius, CC0): oveja, vaca o caballo.
## Pasea por su zona, pace, hace su sonido, salta si lo tocas y, si puede (oveja), usa el tobogán.

var main
var kind := "sheep"            # sheep | cow | horse
var region := Rect2(-5, -4, 10, 8)   # zona por la que pasea (x, z)
var target_height := 1.1
var can_slide := false
var sound := "baa"
var radius := 0.6
var is_baby := false           # para compartir interfaz con los cerditos
var jump_y := 0.0
var voice_pitch := 1.0

var model: Node3D
var anim: AnimationPlayer
var heading := 0.0
var speed := 0.0
var target := Vector3.ZERO
var has_target := false
var target_speed := 1.0
var idle_timer := 1.0
var sound_timer := 6.0
var action := ""
var action_timer := 0.0
var slide_t := 0.0
var t := 0.0
var current_anim := ""
var skeleton: Skeleton3D
var feet: Array[int] = []
var grounded_frames := 0
var stuck_t := 0.0
var last_pos := Vector3.ZERO
var model_yaw := 0.0         # los modelos de Quaternius miran hacia +Z, como nuestro rumbo


func _ready() -> void:
	var scene: PackedScene = load("res://models/%s.fbx" % kind.capitalize())
	model = scene.instantiate()
	add_child(model)
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		anim = ap
	if anim:
		for n in anim.get_animation_list():
			if n.ends_with("Walk") or n.ends_with("Idle") or n.ends_with("Run") or n.ends_with("WalkSlow"):
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	for sk in model.find_children("*", "Skeleton3D", true, false):
		skeleton = sk
	if skeleton:
		for i in skeleton.get_bone_count():
			var bn := skeleton.get_bone_name(i)
			if bn.ends_with("_end") and (bn.contains("Foot") or bn.contains("LowLeg")):
				feet.append(i)
	_fit_height.call_deferred()
	heading = randf() * TAU
	idle_timer = randf_range(0.5, 3.0)
	sound_timer = randf_range(4.0, 12.0)
	_play("Idle")


func _fit_height() -> void:
	var aabb := AABB()
	var first := true
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var box: AABB = mi.global_transform * mi.get_aabb()
		aabb = box if first else aabb.merge(box)
		first = false
	if aabb.size.y > 0.0001:
		var k := target_height / aabb.size.y
		model.scale *= k
		model.position.y -= (aabb.position.y - global_position.y) * k


## Apoya las pezuñas en el suelo: mide dónde quedan los huesos de los pies y baja/sube el modelo.
func _ground_feet() -> void:
	if skeleton == null or feet.is_empty():
		return
	var min_y := INF
	for i in feet:
		var p := skeleton.global_transform * skeleton.get_bone_global_pose(i).origin
		min_y = minf(min_y, p.y)
	if min_y < INF:
		model.position.y -= (min_y - global_position.y) - 0.02


func _play(name: String, speed_scale := 1.0) -> void:
	if anim == null:
		return
	var full := "Armature|" + name
	if not anim.has_animation(full):
		return
	anim.speed_scale = speed_scale
	if current_anim != full:
		anim.play(full, 0.25)
		current_anim = full


func head_world() -> Vector3:
	return global_position + Vector3(sin(heading), 0, cos(heading)) * target_height * 0.6 + Vector3(0, target_height * 0.8, 0)


func sleeping() -> bool:
	return action == "sleep"


func poke() -> void:
	if action == "slide":
		return
	action = "jump"
	action_timer = 0.9
	has_target = false
	anim.stop()
	current_anim = ""
	_play("Jump", 1.2)
	main.play_sfx(sound, position, 0.0, 1.0, voice_pitch)


func go_to(p: Vector3, spd := 1.2) -> void:
	if action == "slide":
		return
	action = ""
	target = Vector3(clampf(p.x, region.position.x, region.end.x), 0, clampf(p.z, region.position.y, region.end.y))
	target_speed = spd
	has_target = true


func _process(dt: float) -> void:
	t += dt
	# las primeras veces (y de vez en cuando) ajusta los pies al suelo
	if grounded_frames < 30 or (action != "slide" and fmod(t, 2.0) < dt):
		grounded_frames += 1
		if action != "slide":
			_ground_feet()
	if action == "slide":
		_slide_step(dt)
		return
	if action != "":
		action_timer -= dt
		if action == "sleep":
			_play("Idle", 0.25)
			if not main.is_night():
				action = ""
		elif action_timer <= 0.0:
			action = ""
			idle_timer = randf_range(0.5, 2.0)
		rotation.y = heading + model_yaw
		return

	if main.is_night() and kind != "horse":
		action = "sleep"
		has_target = false
		return

	if has_target:
		stuck_t += dt
		if stuck_t > 2.5:
			if position.distance_to(last_pos) < 0.3:
				has_target = false
				idle_timer = randf_range(0.3, 1.0)
			stuck_t = 0.0
			last_pos = position
		var d := target - Vector3(position.x, 0, position.z)
		var dist := d.length()
		var diff := wrapf(atan2(d.x, d.z) - heading, -PI, PI)
		heading += clampf(diff, -3.0 * dt, 3.0 * dt)
		if dist < 0.25:
			has_target = false
			if target == main.SLIDE_FOOT and can_slide and main.slide_free():
				action = "slide"
				slide_t = 0.0
				main.slide_take(self)
			else:
				idle_timer = randf_range(1.5, 5.0)
		else:
			var goal := minf(target_speed, dist * 2.0 + 0.3) if absf(diff) < 1.0 else 0.15
			speed = lerpf(speed, goal, minf(1.0, dt * 4.0))
			position.x += sin(heading) * speed * dt
			position.z += cos(heading) * speed * dt
	else:
		speed = lerpf(speed, 0.0, minf(1.0, dt * 5.0))
		idle_timer -= dt
		if idle_timer <= 0.0:
			if can_slide and randf() < 0.2 and main.slide_free():
				go_to(main.SLIDE_FOOT, 1.6)
			else:
				go_to(Vector3(randf_range(region.position.x, region.end.x), 0, randf_range(region.position.y, region.end.y)), randf_range(0.6, 1.2))

	if speed > 1.3:
		_play("Run", speed / 2.0)
	elif speed > 0.1:
		_play("Walk", speed / 0.9)
	else:
		_play("Idle")
	rotation.y = heading + model_yaw
	main.keep_out_of_obstacles(self)

	sound_timer -= dt
	if sound_timer <= 0.0:
		sound_timer = randf_range(8.0, 18.0)
		main.play_sfx(sound, position, 0.0, 0.55, voice_pitch)


func _slide_step(dt: float) -> void:
	slide_t += dt
	var pose: Array = main.slide_pose(slide_t)
	position = pose[0]
	heading = pose[1]
	rotation.y = heading + model_yaw
	rotation.x = 0.0
	_play("Run" if pose[2] == "climb" else "Jump", 1.0)
	if pose[2] == "done":
		position.y = 0.0
		action = ""
		main.slide_release(self)
		idle_timer = 0.5
		main.play_sfx(sound, position, 0.0, 0.9, voice_pitch * 1.1)
