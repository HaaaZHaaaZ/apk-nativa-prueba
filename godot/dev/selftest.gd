extends Node
## Prueba automática: juega como un niño (dedos incluidos) y comprueba que todo responde.
## godot --headless --fixed-fps 20 -- --test[=trozo]
var m
var ok := 0
var bad: Array = []
func check(c: bool, what: String) -> void:
	if c: ok += 1
	else: bad.append(what); print("FALLO ", what)
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
func finger(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new(); e.index = i; e.position = p; e.pressed = down
	get_viewport().push_input(e, true)
func move(i: int, p: Vector2, v := Vector2.ZERO) -> void:
	var e := InputEventScreenDrag.new(); e.index = i; e.position = p; e.velocity = v
	get_viewport().push_input(e, true)
func at(p: Vector3) -> Vector2:
	return m.camera.unproject_position(p)
func tap(p: Vector2) -> void:
	finger(0, p, true); await get_tree().process_frame; finger(0, p, false)
func press(n: String) -> void:
	var b: Control = m.ui.btn[n].n; await tap(b.global_position + b.size / 2.0)
## Coge a un animal con el dedo y lo suelta sobre un punto del mundo.
func carry(c: Critter, to: Vector3) -> void:
	c.stop_all(); m.focus = null
	await get_tree().process_frame
	var p := at(c.global_position + Vector3(0, c.def.h * 0.5, 0))
	finger(1, p, true)
	for i in 30:
		await get_tree().process_frame
		var g: Vector2 = at(Vector3(to.x, 1.35, to.z)) + Vector2(0, 34)
		move(1, p.lerp(g, minf(1.0, i / 12.0)))
	check(c.mode == Critter.Mode.HELD, "arrastrar " + c.kind)
	c.position = Vector3(to.x, maxf(1.5, to.y), to.z); c.hold_vel = Vector3.ZERO
	finger(1, p, false)
	await get_tree().process_frame
func sane(label: String) -> void:
	for c: Critter in m.critters:
		check(is_finite(c.position.x) and absf(c.position.x) < 11.5 and absf(c.position.z) < 15.5 and c.position.y > -0.6 and c.position.y < 7.0, "%s fuera de sitio (%s) %s modo %d" % [c.kind, label, c.position, c.mode])
	for b: RigidBody3D in m.balls:
		check(absf(b.position.x) < World.HX + 1.0 and absf(b.position.z) < World.HZ + 1.0 and b.position.y > -0.5, "pelota fuera (%s) %s" % [label, b.position])
func _ready() -> void:
	m = get_parent()
	var part: String = m.opts.test
	m.start(true)
	await wait(1.0)
	if has_method("p_" + part): await call("p_" + part)
	print("PRUEBA %s: %d bien, %d mal %s" % [part, ok, bad.size(), bad])
	get_tree().quit(0 if bad.is_empty() else 1)
func p_dedos() -> void:
	var c: Critter = m.critters[4]
	c.stop_all(); await get_tree().process_frame
	var n: int = m.stars
	await tap(at(c.global_position + Vector3(0, 0.8, 0)))
	check(m.stars > n, "tocar da estrella"); check(m.focus != null, "la cámara sigue al tocado")
	await wait(0.4); await tap(at(c.global_position + Vector3(0, 0.8, 0))); await wait(0.25); await tap(at(c.global_position + Vector3(0, 0.8, 0)))
	await wait(0.4); check(c.act == "giggle" or c.act == "spin" or c.taps >= 2, "cosquillas: %s %d" % [c.act, c.taps])
	await wait(7.0)
	m.focus = null; await wait(1.5)
	await press("food"); await wait(0.2); check(m.foods.size() == 3, "botón comida: %d" % m.foods.size())
	await press("bubbles"); await wait(3.0); check(m.fx.bubbles.size() >= 8, "botón burbujas")
	var k: int = m.fx.bubbles.size(); await tap(at(m.fx.bubbles[0].n.position)); check(m.fx.bubbles.size() < k, "explotar burbuja")
	await press("ball"); check(m.balls.size() == 3, "botón pelota")
	await press("music"); check(m.party > 0.0, "botón música"); await wait(1.0)
	check(m.critters.filter(func(q): return q.act == "dance").size() > 6, "bailan")
	await press("rain"); check(m.world.rain > 0.0, "botón lluvia")
	var fl: int = m.world.flowers.size(); await wait(13.0); check(m.world.flowers.size() > fl, "la lluvia hace crecer flores")
	await wait(4.0); check(m.world.bow_k > 0.3, "arcoíris")
	check(m.foods.size() < 3, "se comen la comida: quedan %d" % m.foods.size())
	fl = m.world.flowers.size(); await tap(at(Vector3(0.0, 0, 10.2))); await tap(at(Vector3(-0.9, 0, 9.6))); await tap(at(Vector3(1.9, 0, 10.4))); check(m.world.flowers.size() > fl, "plantar flor")
	finger(0, Vector2(90, 1040), true); finger(1, Vector2(630, 1040), true); move(0, Vector2(70, 1010)); move(1, Vector2(660, 1070)); move(0, Vector2(20, 960)); check(m.zoom < 0.99, "pellizco"); finger(0, Vector2.ZERO, false); finger(1, Vector2.ZERO, false)
	await press("home"); await wait(0.5); await press("home")
	check(is_equal_approx(m.zoom, 1.0), "botón casa")
	sane("dedos")
func p_arrastre() -> void:
	var W = m.world
	var small := {}
	for c in m.critters: small[c.kind] = c
	await carry(small.bunny, W.TRAMP); await wait(1.4); check(small.bunny.bounces > 0 or small.bunny.position.y > 0.5, "conejo rebota en la cama elástica")
	await carry(small.piglet, W.MUD); await wait(1.0); check(small.piglet.muddy > 0.2, "cerdito se embarra")
	await carry(small.puppy, W.POND); await wait(0.9); check(small.puppy.swim, "perrito nada"); await wait(9.0); check(not small.puppy.swim, "perrito sale del agua")
	var cow: Critter = small.cow; cow.stop_all(); cow.act_for("sit", 30.0); await wait(0.3)
	await carry(small.chick, cow.position + Vector3(0, 2.6, 0)); small.chick.position = cow.position + Vector3(0, 2.6, 0); small.chick.vel = Vector3.ZERO; await wait(0.8); check(small.chick.mode == Critter.Mode.RIDE, "pollito monta en la vaca: modo %d" % small.chick.mode)
	await carry(small.hen, World.SLIDE + Vector3(0, 2.6, -0.4)); small.hen.position = World.SLIDE + Vector3(0, 2.6, -0.4); await wait(0.6); check(small.hen.mode == Critter.Mode.PATH or small.hen.position.z > World.SLIDE.z + 1.0, "gallina baja por el tobogán"); await wait(2.0); check(small.hen.mode != Critter.Mode.PATH, "gallina termina el tobogán")
	await carry(small.duck, W.cart.position); small.duck.position = W.cart.position + Vector3(0, 1.4, 0); await wait(1.0); check(small.duck.mode == Critter.Mode.RIDE and W.track_v > 0.5, "pato pasea en el carrito"); await wait(17.5); check(small.duck.mode != Critter.Mode.RIDE, "pato se baja"); await wait(2.0)
	sane("arrastre")
func p_juguetes() -> void:
	await tap(at(m.world.BARN + Vector3(0, 1.6, 1.4))); await wait(1.0); check(m.world.barn_guest.visible, "granero cucú"); await wait(4.0); check(not m.world.barn_guest.visible, "granero cierra")
	var n: int = m.foods.size(); m._toy("tree"); await wait(0.2); check(m.foods.size() == n + 3, "manzanas del árbol")
	m._toy("hay0"); await wait(0.8); check(m.world.hay_guest.visible, "pollito en la paja")
	m._toy("slide"); var u := false
	for i in 80:
		await wait(0.1); u = u or m.slide_user != null
	check(u, "el tobogán se usa al tocarlo")
	m.visit_home("cow"); var ent := false
	for i in 110:
		await wait(0.1); ent = ent or m.in_house(m.critters[5].position) == "cow"
	check(ent, "la vaca entra en su casa al tocarla")
	m.stars = 13; m._star(); check(not m.gift.is_empty(), "llega un regalo"); await wait(5.5); m._open_gift(); await wait(2.6); check(m.critters.any(func(c): return c.hat != ""), "alguien estrena sombrero"); check(m.gift.is_empty(), "el regalo se va")
	sane("juguetes")
func p_noche() -> void:
	m._on_button("day"); await wait(24.0)
	var s: Array = m.critters.filter(func(c): return c.asleep)
	check(s.size() >= 13, "duermen %d de 14: %s" % [s.size(), m.critters.filter(func(c): return not c.asleep).map(func(c): return [c.kind, c.position, c.mode, c.act, c.task, c.swim])])
	for c in m.critters:
		check(m.in_house(c.position) == c.home, "%s duerme en su casa: %s %s" % [c.kind, c.home, c.position])
	m.critters[0].poke(); await wait(3.0); check(m.critters[0].asleep, "despertar un poquito y volver a dormir")
	m._on_button("day"); await wait(9.0)
	check(m.critters.filter(func(c): return c.asleep).is_empty(), "todos despiertos"); check(m.critters.filter(func(c): return m.in_house(c.position) != "").size() < 6, "salen de casa por la mañana")
	sane("noche")
func p_libre() -> void:
	var seen := {}; var corner := 0.0; var worst := 0.0; var still := {}
	for i in 900:
		await wait(0.1)
		for b: RigidBody3D in m.balls:
			if absf(b.position.x) > World.HX - 1.2 and absf(b.position.z) > World.HZ - 1.2: corner += 0.1; worst = maxf(worst, corner)
			else: corner = maxf(0.0, corner - 0.05)
		for c: Critter in m.critters:
			if c.act != "": seen[c.act] = true
			seen["modo%d" % c.mode] = true
			if c.swim: seen["swim"] = true
			if i % 300 == 0: still[c] = c.position
			elif i % 300 == 299: check(c.position.distance_to(still[c]) > 0.05 or c.act != "", "%s parado 30 s" % c.kind)
		if i % 90 == 0: sane("libre %d" % i)
	print("visto: ", seen.keys())
	check(worst < 6.0, "pelota en la esquina %.1f s" % worst)
	for k in ["kiss", "cheer", "sniff", "modo3", "modo4", "swim"]: check(seen.has(k), "no se ha visto " + k)
