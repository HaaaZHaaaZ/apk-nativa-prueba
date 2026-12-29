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
## Lleva la cámara a ese punto y devuelve dónde se ve en pantalla.
func at(p: Vector3) -> Vector2:
	m.view = m._clamp_view(p); m.cam_at = m.view; m.pan_v = Vector3.ZERO; m._camera(0.0001)
	return m.camera.unproject_position(p)
func seen(p: Vector3) -> Vector2:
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
		var g: Vector2 = seen(c.position + Vector3(1.2, 0.3, 0.6)) + Vector2(0, 34)
		move(1, p.lerp(g, minf(1.0, i / 12.0)))
	check(c.mode == Critter.Mode.HELD, "arrastrar " + c.kind)
	c.position = Vector3(to.x, maxf(1.5, to.y), to.z); c.hold_vel = Vector3.ZERO
	finger(1, p, false)
	await get_tree().process_frame
func sane(label: String) -> void:
	for c: Critter in m.critters:
		check(is_finite(c.position.x) and absf(c.position.x) < 22.5 and absf(c.position.z) < 27.5 and c.position.y > -0.6 and c.position.y < 7.0, "%s fuera de sitio (%s) %s modo %d" % [c.kind, label, c.position, c.mode])
	for b: RigidBody3D in m.balls:
		check(absf(b.position.x) < World.HX + 1.0 and absf(b.position.z) < World.HZ + 1.0 and b.position.y > -0.5, "pelota fuera (%s) %s" % [label, b.position])
func _ready() -> void:
	m = get_parent()
	var part: String = m.opts.test
	m.start(true)
	m.events.wait = 1.0e9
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
	await wait(2.0)
	m.focus = null; m.zoom = 1.0; await wait(1.0)
	await press("food"); await wait(0.2); check(m.foods.size() == 3, "botón comida: %d" % m.foods.size())
	await press("bubbles"); await wait(3.0); check(m.fx.bubbles.size() >= 8, "botón burbujas")
	var k: int = m.fx.bubbles.size(); await tap(at(m.fx.bubbles[0].n.position)); check(m.fx.bubbles.size() < k, "explotar burbuja")
	await press("ball"); check(m.balls.size() == 3, "botón pelota")
	await press("music"); check(m.party > 0.0, "botón música"); await wait(1.0)
	check(m.critters.filter(func(q): return q.act == "dance").size() > 6, "bailan")
	await press("rain"); check(m.world.rain > 0.0, "botón lluvia")
	var fl: int = m.world.flowers.size(); await wait(13.0); check(m.world.flowers.size() > fl, "la lluvia hace crecer flores")
	await wait(4.0); check(m.world.bow_k > 0.3 or (Toy.xmas and m.world.snowmen.size() > 0), "arcoíris o muñeco de nieve")
	await wait(5.0); check(m.foods.size() < 3, "se comen la comida: %s %s" % [m.foods.map(func(f): return [f.position, f.get_meta("who"), f.get_meta("bites")]), m.critters.map(func(c): return [c.kind, c.act, c.task.get("k", ""), c.busy])])
	fl = m.world.flowers.size(); await tap(at(Vector3(0.0, 0, 12.2))); await tap(at(Vector3(-3.0, 0, 11.6))); await tap(at(Vector3(2.6, 0, 11.4))); check(m.world.flowers.size() > fl, "plantar flor")
	# deslizar con un dedo: la cámara recorre la granja y el suelo sigue al dedo
	at(Vector3(0, 0, 11.5)); await get_tree().process_frame
	var free_p := Vector2(360, 700); var v0: Vector3 = m.view; fl = m.world.flowers.size()
	for c2 in m.critters: c2.position += Vector3(0, 0, -6) if c2.position.z > 8.0 else Vector3.ZERO
	for b2 in m.balls + m.foods: b2.position = Vector3(0, 1, -3)
	var g0: Vector3 = m.ray(free_p); finger(0, free_p, true)
	for i in 14: move(0, free_p + Vector2(0, 14.0 * (i + 1))); await get_tree().process_frame
	check(m.view.z < v0.z - 1.5, "deslizar mueve la cámara %.1f -> %.1f" % [v0.z, m.view.z])
	check(g0.distance_to(m.ray(free_p + Vector2(0, 196))) < 0.9, "el suelo sigue al dedo (%.2f)" % g0.distance_to(m.ray(free_p + Vector2(0, 196))))
	var vz: float = m.view.z; finger(0, free_p, false); await wait(0.6); check(m.view.z < vz - 0.2, "inercia al soltar"); check(m.world.flowers.size() == fl, "deslizar no planta flores")
	vz = m.view.z; await wait(3.0); check(absf(m.view.z - vz) < 0.6, "la cámara se queda donde la dejas")
	for q in [Vector3(99, 0, 99), Vector3(-99, 0, -99)]:
		m.view = q; await wait(0.2); check(absf(m.view.x) <= World.HX + 0.01 and absf(m.view.z) <= World.HZ + 3.1, "límites de la cámara"); check(absf(m.view.x) > World.HX - 1.0, "se llega a las esquinas")
	at(Vector3(0, 0, 11.5)); m.zoom = 1.0
	finger(0, Vector2(300, 650), true); finger(1, Vector2(430, 650), true); move(0, Vector2(330, 650)); move(1, Vector2(400, 650)); move(0, Vector2(345, 650)); check(m.zoom > 1.05, "pellizco aleja %.2f" % m.zoom); finger(0, Vector2.ZERO, false); finger(1, Vector2.ZERO, false)
	m.zoom = 1.0; await press("home"); check(m.zoom > 1.3, "botón casa: ver toda la granja"); await wait(1.0); await press("home"); check(is_equal_approx(m.zoom, 1.0), "botón casa: volver")
	sane("dedos")
func p_calidad() -> void:
	var b: Control = m.ui.btn.quality.n; var p := b.global_position + b.size / 2.0
	await tap(p); await wait(0.3); check(m.ui.panel == null, "un toque corto no abre los ajustes")
	finger(0, p, true); await wait(1.2); finger(0, p, false); await wait(0.2); check(m.ui.panel != null, "mantener pulsado abre los ajustes")
	for i in [1, 2, 3, 4, 0]:
		var row: Control = m.ui.panel.get_child(0).get_child(2 + i)
		await tap(row.get_global_transform() * (row.size / 2.0)); await wait(0.2)
		var want: int = i if i > 0 else m.quality.top()
		check(m.quality.mode == i and m.quality.level == want, "elegir calidad %d (modo %d, nivel %d)" % [i, m.quality.mode, m.quality.level])
		check(is_equal_approx(get_viewport().scaling_3d_scale, Quality.LEVELS[want][0]), "resolución del nivel %d" % want)
		check(m.ui.panel != null, "el panel sigue abierto")
	var v: Vector3 = m.view; finger(0, Vector2(360, 1240), true); move(0, Vector2(360, 900)); await wait(0.2); finger(0, Vector2(360, 900), false)
	check(m.view.distance_to(v) < 0.01, "con el panel abierto no se mueve la granja")
	var x: Control = m.ui.panel.get_child(0).get_child(1); await tap(x.get_global_transform() * (x.size / 2.0)); await wait(0.2); check(m.ui.panel == null, "la X cierra")
	m.quality.frozen = false; m.quality.set_mode(Quality.AUTO); var top: int = m.quality.level
	for i in 60: m.quality._process(0.1)
	check(m.quality.level == top - 1, "automática baja un nivel si va lento"); m.quality.set_mode(Quality.HIGH)
	for i in 120: m.quality._process(0.1)
	check(m.quality.level == Quality.HIGH, "la elegida a mano no baja sola"); m.quality.frozen = true
func p_arrastre() -> void:
	var W = m.world
	var small := {}
	for c in m.critters: small[c.kind] = c
	await carry(small.bunny, W.TRAMP); await wait(1.4); check(small.bunny.bounces > 0 or small.bunny.position.y > 0.5, "conejo rebota en la cama elástica")
	await carry(small.piglet, W.MUD); await wait(1.0); check(small.piglet.muddy > 0.2, "cerdito se embarra")
	await carry(small.puppy, W.POND); await wait(0.9); check(small.puppy.swim, "perrito nada o patina"); var out := false
	for i in 90:      # puede volver a entrar tras una pelota: basta con que salga
		await wait(0.1); out = out or not small.puppy.swim
	check(out, "perrito sale del agua")
	var cow: Critter = small.cow; cow.stop_all(); cow.act_for("sit", 30.0); await wait(0.3)
	await carry(small.chick, cow.position + Vector3(0, 2.6, 0)); small.chick.position = cow.position + Vector3(0, 2.6, 0); small.chick.vel = Vector3.ZERO; await wait(0.8); check(small.chick.mode == Critter.Mode.RIDE, "pollito monta en la vaca: modo %d" % small.chick.mode)
	small.hen.stop_all(); small.hen.position = cow.position + Vector3(0, 1.5, 0); small.hen.mount(cow, 30.0); await wait(0.2); check(small.hen.mode == Critter.Mode.RIDE, "gallina montada antes de cogerla")
	await carry(small.hen, World.SLIDE + Vector3(0, 2.6, -0.4)); small.hen.position = World.SLIDE + Vector3(0, 2.6, -0.4); await wait(0.6); check(small.hen.mode == Critter.Mode.PATH or small.hen.position.z > World.SLIDE.z + 1.0, "gallina baja por el tobogán"); await wait(2.0); check(small.hen.mode != Critter.Mode.PATH, "gallina termina el tobogán")
	await carry(small.duck, W.cart.position); small.duck.position = W.cart.position + Vector3(0, 1.4, 0); await wait(1.0); check(small.duck.mode == Critter.Mode.RIDE and W.track_v > 0.5, "pato pasea en el carrito"); await wait(17.5); check(small.duck.mode != Critter.Mode.RIDE, "pato se baja"); await wait(2.0)
	sane("arrastre")
func p_juguetes() -> void:
	await tap(at(m.world.BARN + Vector3(0, 1.6, 1.4))); await wait(1.0); check(m.world.barn_guest.visible, "granero cucú"); await wait(4.0); check(not m.world.barn_guest.visible, "granero cierra")
	var n: int = m.foods.size(); m._toy("tree"); await wait(0.2); check(m.foods.size() == n + 3, "manzanas del árbol")
	if Toy.xmas:
		n = m.foods.size(); await tap(at(World.XTREE + Vector3(0, 2.6, 0))); await wait(0.3); check(m.foods.size() >= n + 3, "galletas del abeto"); check(m.world.bulb_mode == 1, "cambian las luces")
		await tap(at(World.SNOWMAN + Vector3(0, 1.3, 0))); await wait(0.2); check(m.world.snow_t > 0.0, "muñeco de nieve saluda")
	m._toy("hay0"); await wait(0.8); check(m.world.hay_guest.visible, "pollito en la paja")
	m._toy("slide"); var u := false
	for i in 110:
		await wait(0.1); u = u or m.slide_user != null
	check(u, "el tobogán se usa al tocarlo")
	m.visit_home("cow"); var ent := false
	for i in 110:
		await wait(0.1); ent = ent or m.in_house(m.critters[5].position) == "cow"
	check(ent, "la vaca entra en su casa al tocarla")
	m.stars = 13; m._star(); check(not m.gift.is_empty(), "llega un regalo"); await wait(5.5); m._open_gift(); await wait(2.6); check(m.critters.any(func(c): return c.hat != "" and not c.festive), "alguien estrena sombrero"); check(m.gift.is_empty(), "el regalo se va")
	sane("juguetes")
func p_eventos() -> void:
	await _run_events(["ovni", "globo", "huevo", "bola"])
func p_eventos2() -> void:
	await _run_events(["pinguinos", "papanoel", "fuegos"])
	m.events.wait = 0.2; await wait(0.6); check(m.events.on != "", "los eventos saltan solos"); check(m.cine_on, "la cámara va al evento")
	finger(0, Vector2(360, 700), true)
	for i in 8: move(0, Vector2(360, 700 + i * 14)); await get_tree().process_frame
	check(not m.cine_on, "deslizar el dedo recupera la cámara"); finger(0, Vector2.ZERO, false)
func _run_events(l: Array) -> void:
	for e in l:
		m.events.start(e); await wait(1.0)
		check(m.events.on == e and m.cine_on, e + " empieza"); var n := 0.0; var bad_cam := 0
		while m.events.on != "" and n < 45.0:
			await wait(0.2); n += 0.2
			var o: Vector3 = m.camera.global_position
			if not o.is_finite() or o.y < 0.4: bad_cam += 1
		check(n < 45.0, "%s termina (%.0f s)" % [e, n]); check(bad_cam == 0, e + " cámara bajo el suelo %d" % bad_cam)
		check(m.extras.is_empty() and not m.cine_on, e + " limpia"); await wait(1.5); sane(e)
func p_banera() -> void:
	var g: Critter = m.critters[1]; g.muddy = 0.95; g.stop_all(); m._call_to_bath(); await wait(0.5)
	var inb := false; var n := 0.0
	while n < 30.0 and not (inb and not g.bathing): await wait(0.2); n += 0.2; inb = inb or g.bathing
	check(inb, "el cerdito sucio se mete en la bañera"); check(g.muddy < 0.05, "sale limpio (%.2f)" % g.muddy); await wait(3.0); check(not g.bathing and m.world.bathers == 0 and g.floor_y == 0.0, "sale de la bañera"); check(g.foam_node == null, "sin espuma")
	var c: Critter = m.critters[5]; c.muddy = 1.0; await carry(c, World.BATH); await wait(1.4); check(c.bathing, "soltar la vaca en la bañera"); c.grab(); await wait(0.2); check(m.world.bathers == 0 and not c.bathing, "sacarla con el dedo"); c.release(Vector3.ZERO); c.position = Vector3(0, 1, 5); await wait(1.0)
	m.stars = 13; m._star(); check(m.cine_on, "la cámara va al regalo"); await wait(6.0); m._open_gift(); await wait(2.4); check(m.cine_on, "plano del premiado")
	var who = m.critters.filter(func(q): return q.hat != "" and not q.festive)
	check(who.size() == 1 and Vector2(m.cs.at.x - who[0].position.x, m.cs.at.z - who[0].position.z).length() < 1.2, "la cámara está con quien recibe el regalo"); await wait(6.0); check(not m.cine_on, "la cámara vuelve")
	sane("bañera")
func p_noche() -> void:
	m._on_button("day"); await wait(40.0)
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
