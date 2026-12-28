extends SceneTree
## godot --headless --path . -s res://tests/test_arena.gd

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func input(actions := {}, move := Vector2.ZERO, aim := Vector2.UP) -> Dictionary:
	var message := InputMessage.new()
	message.actions = actions
	message.move_dir = move
	message.aim_dir = aim
	return message.to_dict()


func fresh() -> LocalServer:
	var server := LocalServer.new()
	server.world.enemies.clear()
	return server


func run(server: LocalServer, ticks: int, data: Dictionary) -> Dictionary:
	var state := {}
	for i in ticks:
		state = server.tick(data)
	return state


func _initialize() -> void:
	var server := fresh()
	var me := server.world.player
	check(me.loadout.keys() == ["M1", "M2", "S1", "S2", "S3"], "el guerrero tiene básico, pesado y tres habilidades, sin definitiva: %s" % [me.loadout.keys()])

	server.tick(input({"jump": true}))
	run(server, 10, input({"jump": true}))
	check(me.z == 0.0, "no se salta")
	for case: Array in [[Vector2(250, 330), "una columna"], [Vector2(190, 560), "un muro bajo"]]:
		me.position = case[0]
		run(server, 60, input({}, Vector2.UP))
		check(LocalServer.cover().all(func(block: Dictionary) -> bool:
				return me.position.distance_to(block["position"]) >= float(block["radius"]) + PlayerSim.RADIUS - 0.5), "no se atraviesa " + case[1])

	# El espadachín llega hasta quien se esconde detrás de la cobertura, venga de donde venga.
	var lost: Array = []
	for hide: Vector2 in [Vector2(190, 505), Vector2(190, 455), Vector2(770, 505), Vector2(250, 210), Vector2(710, 830), Vector2(100, 480)]:
		for angle in 6:
			server = LocalServer.new(angle + 1)
			me = server.world.player
			var foe: EnemySim = server.world.enemies[0]
			foe.position = server.world.resolve_position(hide + Vector2.from_angle(TAU * angle / 6.0) * 260.0, foe.radius, foe)
			var near := false
			for i in 480:
				me.position = hide
				me.health = me.max_health
				server.tick(input())
				near = near or foe.position.distance_to(hide) < 66.0
			if not near:
				lost.append([hide, angle, foe.position])
	check(lost.is_empty(), "el espadachín no se atasca en la cobertura %s" % [lost])

	server = fresh()
	me = server.world.player
	me.resource.generate(50.0)
	server.tick(input({"basic": true}))
	run(server, 3, input())
	check(me.state != PlayerSim.AttackState.IDLE, "el clic lanza el básico")
	run(server, 2, input({"dodge": true}))
	check(not me.blocking, "el bloqueo no cancela un ataque")
	run(server, 90, input({"dodge": true}))
	check(me.blocking, "el bloqueo entra al terminar")
	run(server, 5, input())

	server = fresh()
	me = server.world.player
	var starts: Array[int] = []
	var finished := -1
	var combo: Array = []
	for i in 120:  # tres clics cortos, cada 0,2 s
		var state := server.tick(input({"basic": i % 12 < 4 and i < 36}))
		for event: Dictionary in state["events"]:
			if event["t"] == "skill" and event["slot"] == "M1":
				starts.append(i)
				combo.append(event["combo"])
		if finished < 0 and starts.size() == 3 and me.state == PlayerSim.AttackState.IDLE:
			finished = i
	check(combo == [0, 1, 2], "tres clics dan el combo de tres tajos: %s en %s" % [combo, starts])
	check(finished > 0 and finished <= 74, "el combo termina en %.2f s" % (finished / 60.0))
	check(starts.size() == 3 and starts[1] - starts[0] <= 23 and starts[2] - starts[1] <= 23, "sin huecos entre tajos")

	server = fresh()
	var slots: Array = []
	starts = []
	for i in 240:  # mantener el botón: carga de una vez, sin golpe previo, y luego encadena básicos
		server.world.player.resource.generate(100.0)
		for event: Dictionary in server.tick(input({"basic": true}))["events"]:
			if event["t"] == "skill":
				slots.append(event["slot"])
	check(slots.count("M1") >= 5 and slots.count("M2") == 1 and slots[0] == "M2", "mantener carga sin golpe previo: %s" % [slots])

	var full := LocalServer.new()
	var hurt := false
	var telegraph := false
	for i in 900:
		var state := full.tick(input())
		telegraph = telegraph or (state["enemies"][0].has("attack"))
		for event: Dictionary in state["events"]:
			hurt = hurt or event["t"] == "hurt"
	check(telegraph and hurt, "el espadachín se acerca, avisa y golpea")
	var copy: Variant = bytes_to_var(var_to_bytes(full.snapshot()))
	check(copy is Dictionary and (copy as Dictionary).has("player"), "el estado se puede enviar por red")
	_duelist()
	quit(1 if failures else 0)


## Un duelo recién puesto: nuestro personaje quieto en el centro y el bandido a `apart` px.
func _duel(apart: float, seed_value := 5) -> LocalServer:
	var server := LocalServer.new(seed_value)
	var me := server.world.player
	var foe: EnemySim = server.world.enemies[0]
	me.position = Vector2(480, 650)
	foe.position = me.position + Vector2(apart, 0.0)
	foe.facing = Vector2.LEFT
	foe.spawn_position = foe.position
	foe._aggro()
	return server


## Un arquero huye del bandido rodeando la arena sin dejar de disparar; devuelve [segundo del primer golpe, golpes, lo que hizo cada tick].
func _flee(seed_value: int, seconds: float) -> Array:
	var server := _duel(200.0, seed_value)
	server._set_class(0, "archer")
	var me := server.world.player
	var foe: EnemySim = server.world.enemies[0]
	var first := INF
	var hits := 0
	var trace: Array = []
	for i in int(seconds * 60.0):
		var from_center := me.position - server.world.bounds.get_center()
		var away := (me.position - foe.position).normalized()
		var heading := (away * 0.5 + from_center.orthogonal().normalized() - from_center / 300.0).normalized()
		me.health = me.max_health
		var data := input({"basic": i % 20 < 4}, heading, -away)
		data["class"] = "archer"
		for event: Dictionary in server.tick(data)["events"]:
			if event["t"] == "hurt":
				first = minf(first, i / 60.0)
				hits += 1
		trace.append([foe.position, foe.state, me.position])
	return [first, hits, trace]


func _duelist() -> void:
	var run_away := _flee(5, 15.0)
	check(run_away[0] <= 5.0 and run_away[1] >= 3, "el bandido alcanza a quien huye: primer golpe a los %.1f s, %d en 15 s" % [run_away[0], run_away[1]])
	check(_flee(5, 15.0)[2] == run_away[2], "la misma semilla da la misma pelea")

	# La guardia: un básico de frente casi no entra, una habilidad entra entera y se la rompe.
	var server := _duel(170.0)
	var foe: EnemySim = server.world.enemies[0]
	var basic := {"kind": "basic", "slot": "M1"}
	var skill := {"kind": "skill", "slot": "S1"}
	foe.incoming = skill
	var whole := foe.take_damage(100.0)
	foe.duel.guard_left = 0.8
	foe.incoming = basic
	var parried := foe.take_damage(100.0)
	check(parried < whole * 0.3, "con la guardia alta un básico casi no entra (%.0f de %.0f)" % [parried, whole])
	foe.incoming = skill
	check(is_equal_approx(foe.take_damage(100.0), whole) and foe.duel.guard_left <= 0.0, "una habilidad entra entera y le baja la guardia")
	for case: Array in [[basic, true, "un proyectil básico de frente se desvía"], [skill, false, "el de una habilidad no"]]:
		var shot: Dictionary = (case[0] as Dictionary).merged({"projectile": {"speed": 400, "radius": 5, "range": 300, "pierce": 0, "visual": "arrow"}})
		var projectile := ProjectileSim.new(server.world.player, shot, Vector2.RIGHT, foe.position - Vector2(12, 0), 1.0, 1.0, {})
		foe.duel.guard_left = 0.8
		foe.state = EnemySim.State.CHASE
		check(foe.duel.deflects(foe, projectile, 1.0 / 60.0) == case[1], case[2])

	# La finta: avisa, amaga a mitad y deja al menos 0,4 s desde el amago hasta el golpe.
	server = _duel(50.0)
	foe = server.world.enemies[0]
	foe.duel.plan = "feint"
	foe.duel.pause = 0.0
	var begun := -1
	var hit := -1
	var attack := {}
	for i in 200:
		var state := server.tick(input({}, Vector2.ZERO, Vector2.RIGHT))
		if begun < 0 and foe.state == EnemySim.State.TELEGRAPH:
			begun = i
			attack = foe.current_attack
		for event: Dictionary in state["events"]:
			if event["t"] == "hurt" and hit < 0:
				hit = i
	check(attack.get("id", "") == "feint" and float(attack.get("windup", 0.0)) - float(attack.get("feint_at", 9.0)) >= 0.4 \
			and hit - begun >= int(float(attack.get("windup", 9.0)) * 60.0) - 1, "la finta amaga y avisa antes de pegar (%.2f s)" % ((hit - begun) / 60.0))
	check(foe.data["attacks"].all(func(a: Dictionary) -> bool: return float(a["windup"]) >= 0.4), "ningún golpe avisa menos de 0,4 s")

	# Abierto no se aparta ni desvía: abrir y rematar siempre funciona.
	server = _duel(170.0)
	foe = server.world.enemies[0]
	foe.open(2.0, 4.0)
	var stood := foe.position
	var shot := {"kind": "basic", "slot": "M1", "projectile": {"speed": 200, "radius": 5, "range": 400, "pierce": 0, "visual": "arrow"}}
	server.world.projectiles.append(ProjectileSim.new(server.world.player, shot, Vector2.RIGHT, server.world.player.position, 1.0, 1.0, {}))
	var dodged := false
	for i in 45:
		server.tick(input())
		dodged = dodged or foe.duel.stepping() or foe.duel.guard_left > 0.0
	check(not dodged and foe.position.is_equal_approx(stood), "abierto no esquiva ni desvía")
