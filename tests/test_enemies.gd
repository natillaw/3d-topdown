extends SceneTree
## godot --headless --path . -s res://tests/test_enemies.gd
## Los bandidos del piso 1: números del piso, turnos de la pandilla, matón, arquero y capitán.

const Sim := preload("res://tests/sim_enemies.gd")
const DT := 1.0 / 60.0

var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FALLO: ", what)


func _initialize() -> void:
	check(EnemyCatalog.errors().is_empty(), "datos válidos: %s" % str(EnemyCatalog.errors()))
	_data()
	_floor_numbers()
	_pack()
	_thug()
	_archer()
	_captain()
	_determinism()
	print("Bandidos: %s" % ("bien" if failures == 0 else "%d fallos" % failures))
	quit(1 if failures else 0)


func _def(id: String) -> Dictionary:
	var server := Sim.stage(1, [id])
	return (server.world.enemies[0] as EnemySim).data


## Todos los golpes se avisan al menos 0,4 s.
func _data() -> void:
	for id: String in BanditLook.KINDS + CreatureLook.KINDS:
		for attack: Dictionary in _def(id)["attacks"]:
			check(float(attack["windup"]) >= 0.4, "%s %s avisa demasiado poco" % [id, attack["id"]])


func _floor_numbers() -> void:
	var floor_one: EnemySim = Sim.stage(1, ["bandit_swordsman"]).world.enemies[0]
	var arena: EnemySim = LocalServer.new(1).world.enemies[0]
	var base := float(EnemyCatalog.enemy(&"bandit_swordsman")["stats"]["health"])
	check(is_equal_approx(floor_one.max_health, base * float(floor_one.data["floors"]["1"]["health"])), "vida del piso")
	check(is_equal_approx(float(floor_one.data["stats"]["speed"]), 115.0), "velocidad del piso")
	check(arena.max_health > floor_one.max_health * 4.0, "la arena conserva sus multiplicadores")


## Personaje que no muere ni se mueve, con los enemigos encima.
func _run(server: LocalServer, seconds: float, each: Callable) -> void:
	var me := server.world.player
	var message := InputMessage.new()
	message.kit = KitPanel.chosen()
	for tick in int(seconds * 60.0):
		me.health = me.max_health
		message.aim_dir = (server.world.enemies[0].position - me.position).normalized()
		server.tick(message.to_dict())
		each.call(tick)


func _busy(enemy: EnemySim) -> bool:
	return enemy.alive and (enemy.state == EnemySim.State.TELEGRAPH or enemy.state == EnemySim.State.ACTIVE) \
			and String(enemy.current_attack.get("shape", "buff")) != "buff"


func _pack() -> void:
	var seen := {"most": 0, "close": 0, "ticks": 0, "attacked": {}}
	for seed_value in 3:
		var server := Sim.stage(seed_value + 1, ["bandit_swordsman", "bandit_thug", "bandit_archer", "bandit_swordsman", "bandit_thug"])
		var enemies := server.world.enemies
		_run(server, 30.0, func(tick: int) -> void:
			var busy := 0
			for i in enemies.size():
				var enemy: EnemySim = enemies[i]
				if _busy(enemy):
					busy += 1
					seen["attacked"][enemy.def_id] = true
				for j in range(i + 1, enemies.size()):
					if tick > 180:
						seen["ticks"] += 1
						if enemy.position.distance_to(enemies[j].position) < 24.0:
							seen["close"] += 1
			seen["most"] = maxi(seen["most"], busy))
	check(seen["most"] == 2, "atacan como mucho dos a la vez, y alguna vez dos (%d)" % seen["most"])
	check(seen["attacked"].size() == 3, "los tres tipos llegan a atacar")
	check(float(seen["close"]) / seen["ticks"] < 0.03, "no se amontonan (%.3f)" % (float(seen["close"]) / seen["ticks"]))


## Deja al enemigo quieto y le hace soltar un ataque concreto contra el personaje, a `apart` px.
func _strike(server: LocalServer, id: String, apart: float) -> EnemySim:
	var enemy: EnemySim = server.world.enemies[0]
	var me := server.world.player
	enemy.duel = null
	enemy.position = me.position + Vector2(0, -apart)
	enemy.facing = Vector2(0, 1)
	for attack: Dictionary in enemy.data["attacks"]:
		if attack["id"] == id:
			enemy._start_telegraph(attack)
	return enemy


func _thug() -> void:
	for id: String in ["smash", "sweep"]:
		var server := Sim.stage(1, ["bandit_thug"])
		var me := server.world.player
		var thug := _strike(server, id, 45.0)
		var start := me.position
		for tick in 90:
			server.tick(InputMessage.new().to_dict())
		check(me.health < me.max_health and me.position.distance_to(start) > 8.0, "%s: pega y empuja" % id)
		check(float(thug.current_attack.get("recovery", 1.0)) >= 1.0, "%s: deja hueco para castigar" % id)
	check(float(_def("bandit_thug")["stats"]["speed"]) < 75.0, "el matón es lento")
	# Saliendo del alcance durante el aviso no alcanza.
	var server := Sim.stage(1, ["bandit_thug"])
	var me := server.world.player
	_strike(server, "smash", 45.0)
	var message := InputMessage.new()
	message.move_dir = Vector2(0, 1)
	for tick in 70:
		server.tick(message.to_dict())
	check(me.health == me.max_health, "entrando y saliendo se esquiva la maza")


func _archer() -> void:
	var server := Sim.stage(1, ["bandit_archer"])
	var archer: EnemySim = server.world.enemies[0]
	var me := server.world.player
	archer.position = me.position + Vector2(0, -60.0)
	var seen := {"far": 0.0, "shots": 0, "close_shot": false, "fled": false}
	_run(server, 3.0, func(_tick: int) -> void:
		seen["far"] = maxf(seen["far"], archer.position.distance_to(me.position))
		seen["fled"] = seen["fled"] or bool(archer.snapshot()["fleeing"]))
	check(seen["fled"] and seen["far"] > 120.0, "el arquero huye si te acercas (%.0f px)" % seen["far"])
	archer.position = me.position + Vector2(0, -200.0)
	_run(server, 6.0, func(_tick: int) -> void:
		if archer.state == EnemySim.State.ACTIVE and archer.state_time < DT * 1.5:
			seen["shots"] += 1
			seen["close_shot"] = seen["close_shot"] or archer.position.distance_to(me.position) < 90.0)
	check(seen["shots"] >= 2 and not seen["close_shot"], "dispara de lejos")
	check(archer.data["attacks"].all(func(a: Dictionary) -> bool: return a["shape"] == "projectile"), "no tiene golpe cuerpo a cuerpo")


func _captain() -> void:
	var server := Sim.stage(1, ["crow_captain"])
	var captain: EnemySim = server.world.enemies[0]
	captain.group = "linde"
	check(captain.is_boss(), "es jefe")
	var used := {}
	var order: Array = []
	var last := {"state": -1}
	var watch := func(_tick: int) -> void:
		if captain.state == EnemySim.State.TELEGRAPH and captain.state_time < DT * 1.5:
			var id := String(captain.current_attack["id"])
			used[id] = true
			if order.is_empty() or order[-1] != id:
				order.append(id)
		last["state"] = captain.state
	_run(server, 20.0, watch)
	check(not used.has("dive1") and server.world.enemies.size() == 1, "con más de media vida ni llama ni se lanza")
	check(used.size() >= 3, "usa varios golpes en la primera fase (%s)" % str(used.keys()))
	check("slash,backslash" in ",".join(order), "encadena el tajo (%s)" % ",".join(order))
	captain.health = captain.max_health * 0.52
	captain.take_damage(captain.max_health * 0.05)
	order.clear()
	used.clear()
	_run(server, 30.0, watch)
	var thugs := server.world.enemies.filter(func(e: EnemySim) -> bool: return e.def_id == &"bandit_thug")
	check(captain.phase == 1 and thugs.size() == 2, "a media vida llama a dos matones (%d)" % thugs.size())
	check(thugs.all(func(e: EnemySim) -> bool: return e.group == "linde"), "los matones son de su grupo")
	check("dive1,dive2,dive3" in ",".join(order), "triple picado seguido (%s)" % ",".join(order))

	_anti_flee()


## Contra quien huye: cuchillos que frenan.
func _anti_flee() -> void:
	var server := Sim.stage(2, ["crow_captain"])
	var captain: EnemySim = server.world.enemies[0]
	var me := server.world.player
	var message := InputMessage.new()
	message.kit = KitPanel.chosen()
	var thrown := false
	var slowed := false
	captain.position = me.position + Vector2(0, -150.0)
	for tick in 360:
		var away: Vector2 = me.position - captain.position
		message.move_dir = Vector2.ZERO if thrown else away.normalized().rotated(1.3)  # huye rodeando; visto el cuchillo, se planta
		message.aim_dir = -away.normalized()
		me.health = me.max_health
		server.tick(message.to_dict())
		thrown = thrown or captain.current_attack.get("id", "") == "daggers"
		slowed = slowed or me.statuses.speed_mult() < 1.0
	check(thrown, "al que huye le lanza cuchillos")
	check(slowed, "y los cuchillos frenan")
	_slime()
	_spider()
	_blocked_shot()


## El limo se parte en dos crías sin botín, y aporrearlo sin mirar le hace reventar.
func _slime() -> void:
	var server := Sim.stage(3, ["slime"])
	var world := server.world
	var slime: EnemySim = world.enemies[0]
	for i in 3:
		slime.take_damage(2.0)
	slime.position = world.player.position + Vector2(0, -40.0)
	server.tick(InputMessage.new().to_dict())
	check(slime.current_attack.get("id", "") == "pulse", "al tercer golpe seguido revienta, con aviso")
	slime.take_damage(100000.0)
	var young := world.enemies.filter(func(e: EnemySim) -> bool: return e.def_id == &"slime_small")
	check(young.size() == 2 and young.all(func(e: EnemySim) -> bool: return e.alive and e.summoned), "al morir se parte en dos")
	for child: EnemySim in young:
		child.take_damage(100000.0)
	check(world.enemies.size() == 3, "las crías no se vuelven a partir")


## La araña escupe tela que frena y salta; cae pronto.
func _spider() -> void:
	var server := Sim.stage(4, ["spider"])
	var spider: EnemySim = server.world.enemies[0]
	var me := server.world.player
	spider.position = me.position + Vector2(0, -150.0)
	var seen := {"web": false, "pounce": false, "slow": false}
	_run(server, 8.0, func(_tick: int) -> void:
		var id: String = spider.current_attack.get("id", "")
		seen["web"] = seen["web"] or id == "web"
		seen["pounce"] = seen["pounce"] or id == "pounce"
		seen["slow"] = seen["slow"] or me.statuses.speed_mult() < 1.0)
	check(seen["web"] and seen["slow"], "escupe tela y frena")
	check(seen["pounce"], "salta")
	check(spider.max_health < 80.0 and float(spider.data["stats"]["speed"]) > 100.0, "es frágil y rápida en el piso")


## Con un obstáculo en medio, quien dispara no se queda parado: busca ángulo y acierta.
func _blocked_shot() -> void:
	for kind: String in ["bandit_archer", "spider"]:
		var server := Sim.stage(5, [kind])
		var world := server.world
		var foe: EnemySim = world.enemies[0]
		var me := world.player
		foe.position = me.position + Vector2(0, -160.0)
		foe.data = foe.data.duplicate(true)
		foe.data["attacks"] = foe.data["attacks"].filter(func(a: Dictionary) -> bool: return a["shape"] == "projectile")
		foe.data["ai"].erase("flee")
		world.obstacles = [{"position": me.position + Vector2(0, -60.0), "radius": 24.0}]
		check(not world.shot_reaches(foe.position, me.position), "%s: el obstáculo tapa el tiro" % kind)
		var start := foe.position
		var seen := {"early": false, "hit": false, "moved": 0.0}
		_run(server, 8.0, func(tick: int) -> void:
			seen["early"] = seen["early"] or (tick < 80 and foe.position.distance_to(start) > 30.0)
			seen["moved"] = maxf(seen["moved"], foe.position.distance_to(start))
			seen["hit"] = seen["hit"] or me.health < me.max_health)
		# La araña ya se mueve en redondo antes; el arquero aguanta quieto el primer momento.
		check((kind == "spider" or not seen["early"]) and seen["moved"] > 30.0, "%s: se recoloca" % kind)
		check(seen["hit"], "%s: desde el sitio nuevo acierta" % kind)

func _determinism() -> void:
	var traces: Array = []
	for i in 2:
		var server := Sim.stage(5, ["bandit_swordsman", "bandit_thug", "bandit_archer"])
		var trace: Array = []
		_run(server, 12.0, func(tick: int) -> void:
			if tick % 30 == 0:
				for enemy: EnemySim in server.world.enemies:
					trace.append([enemy.position, enemy.state]))
		traces.append(str(trace))
	check(traces[0] == traces[1], "misma semilla, mismo combate")
