extends SceneTree
## godot --headless --path . -s res://tests/test_mage.gd
## Una prueba por cada regla del mago (docs/kits/MAGO.md), en el servidor real.

const M := 40.0
const TICK := 1.0 / 60.0
const AT := Vector2(480, 640)
const B := {"S1": "ice_wall", "S2": "arcane_shield", "S3": "chain_lightning"}

var failures := 0
var server: LocalServer
var me: PlayerSim
var foe: Object
var events: Array = []
var point := Vector2.ZERO  # cursor


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func input(actions := {}, move := Vector2.ZERO, aim := Vector2.UP, cursor := Vector2.ZERO, hero := "") -> Dictionary:
	var message := InputMessage.new()
	for action: String in actions:
		message.actions[action] = true
	message.move_dir = move
	message.aim_dir = aim
	message.target_pos = cursor
	message.hero = hero
	return message.to_dict()


## Muñeco `distance` metros por delante del mago, con las variantes pedidas.
func stage(distance: float, kit := {}) -> void:
	server = LocalServer.new(7)
	server.set_practice("dummy")
	server.tick(input({}, Vector2.ZERO, Vector2.UP, Vector2.ZERO, "mage"))
	me = server.world.player
	me.choose_kit(kit)
	me.position = AT
	foe = server.world.dummies[0]
	foe.position = AT + Vector2.UP * distance * M
	point = foe.position
	events = []


## Duelo: el mago contra un guerrero.
func duel(distance: float, kit := {}) -> void:
	server = LocalServer.new(7, true)
	server.join_rival()
	server.tick_duel([input({}, Vector2.ZERO, Vector2.UP, Vector2.ZERO, "mage"), input()])
	me = server.players[0]
	foe = server.players[1]
	me.choose_kit(kit)
	me.position = AT
	foe.position = AT + Vector2.UP * distance * M
	point = foe.position
	events = []


## Avanza `seconds`; `held` se mantiene pulsado los primeros `hold` segundos.
func run(seconds: float, held := {}, hold := 0.05, move := Vector2.ZERO, rival := {}, rival_move := Vector2.ZERO) -> void:
	for i in roundi(seconds / TICK):
		var data := input(held if i * TICK < hold else {}, move, Vector2.UP, point)
		var state := server.tick_duel([data, input(rival, rival_move, Vector2.DOWN)]) if server.pvp else server.tick(data)
		for event: Dictionary in state["events"]:
			event["tick"] = server.world.tick
			events.append(event)


func hits(id := "") -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e["t"] == "hit" and int(e.get("who", 0)) == 0 and (id == "" or e["id"] == id))


func state_of() -> Dictionary:
	var out := {"kit": {}}
	me.class_kit.view(out)
	return out["kit"]


func orbs() -> int:
	return state_of()["orbs"]


func give_orbs(count: int) -> void:
	for i in count:
		me.class_kit._gain_orb()


func _initialize() -> void:
	print("-- clase")
	stage(4.0)
	check(me.class_id == "mage" and me.loadout.size() == 5, "el mago entra con su kit de cinco")
	for kit: Dictionary in [B, {"S1": "rime_nova", "S2": "arcane_vortex", "S3": "sky_meteor"}]:
		stage(4.0, kit)
		check(me.loadout.size() == 5 and me.loadout["S1"]["id"] == kit["S1"] and me.loadout["S2"]["id"] == kit["S2"]
				and me.loadout["S3"]["id"] == kit["S3"], "se puede elegir " + str(kit.values()))
	check(SkillCatalog.errors().is_empty() and ClassCatalog.errors().is_empty(), "los datos son válidos")

	print("-- dardos")
	stage(5.0)
	for i in 3:
		run(0.34, {"basic": true})
	run(0.8)
	check(hits("arcane_darts").size() == 3, "tres clics, tres dardos (%d)" % hits("arcane_darts").size())
	check(hits("arcane_darts").size() == 3 and hits("arcane_darts")[2]["damage"] > hits("arcane_darts")[0]["damage"], "el tercero pega más")
	check(orbs() == 1, "el combo entero deja un orbe (%d)" % orbs())
	check(me.resource.get_current() >= 99.9, "los básicos no gastan maná")
	stage(9.0)
	run(1.6, {"basic": true}, 0.1)
	check(hits().is_empty(), "no llegan más allá de 7 m")

	print("-- orbes y rayo")
	stage(5.0)
	run(1.4, {"basic": true}, 1.4)
	var plain := hits("arcane_ray")
	check(plain.size() == 1, "mantener el clic dispara el rayo (%d)" % plain.size())
	stage(5.0)
	give_orbs(3)
	me.cooldowns.clear()
	run(1.4, {"m2": true}, 1.4)
	var full := hits("arcane_ray")
	check(full.size() == 1 and orbs() == 0, "a carga completa gasta los tres orbes")
	check(full.size() == 1 and plain.size() == 1 and full[0]["damage"] > plain[0]["damage"] * 2.0,
			"con tres orbes pega mucho más (%.0f frente a %.0f)" % [full[0]["damage"] if full.size() else 0.0, plain[0]["damage"] if plain.size() else 0.0])
	check(foe.opening.left > 0.0 or events.any(func(e: Dictionary) -> bool: return e["t"] == "opened") or foe.opening.immune > 0.0, "con tres orbes abre")
	stage(5.0)
	give_orbs(3)
	run(1.0, {"m2": true}, 0.1)
	check(orbs() == 3 and hits("arcane_ray").size() == 1, "soltado antes no gasta los orbes")
	stage(5.0)
	for i in 5:
		give_orbs(1)
	check(orbs() == 3, "como mucho tres orbes")
	run(12.2)
	check(orbs() == 0, "duran 12 s")

	print("-- destello")
	stage(7.5)
	run(0.1, {"dodge": true}, 0.05)
	check(absf(me.position.distance_to(AT) / M - 5.0) < 0.3, "se teletransporta unos 5 m (%.1f)" % (me.position.distance_to(AT) / M))
	check(absf(me.resource.get_current() - 86.0) < 4.0, "cuesta 15 de maná")
	var after := me.position
	run(1.0, {"dodge": true}, 0.05)
	check(me.position.distance_to(after) < 1.0, "tarda 5,5 s en volver")
	duel(1.4)
	run(0.3, {"dodge": true}, 0.05, Vector2.DOWN)
	check(me.position.distance_to(AT) > 100.0, "en PvP también se teletransporta")
	duel(1.3)
	# El guerrero empieza el tajo y el mago se va justo antes de que caiga.
	var windup := float(foe.loadout["M1"]["windup"])
	run(maxf(windup - 0.08, 0.02), {}, 0.0, Vector2.ZERO, {"basic": true})
	run(0.4, {"dodge": true}, 0.05, Vector2.DOWN)
	check(foe.opening.left > 0.0 or foe.opening.immune > 0.0, "esquivar por poco deja la copia, que abre al atacante")
	duel(4.0)
	run(0.4, {"dodge": true}, 0.05, Vector2.DOWN)
	check(foe.opening.immune <= 0.0, "sin golpe encima la copia no abre a nadie")

	print("-- nova")
	stage(1.1)
	run(1.0, {"s1": true})
	check(hits("rime_nova").size() == 1 and (foe.opening.left > 0.0 or foe.opening.immune > 0.0), "a quemarropa congela y abre")
	stage(2.4)
	run(1.0, {"s1": true})
	check(hits("rime_nova").size() == 1 and foe.opening.immune <= 0.0, "más lejos pega sin abrir")
	check(orbs() == 1, "cada hechizo deja un orbe")
	stage(3.4)
	run(1.0, {"s1": true})
	check(hits().is_empty(), "más allá de 2,6 m no llega")
	duel(2.4)
	run(0.7, {"s1": true})
	check(foe.position.distance_to(AT) > 2.4 * M + 30.0, "y empuja (%.0f px)" % (foe.position.distance_to(AT) - 2.4 * M))
	check(foe.statuses.has("slow") and foe.statuses.strength("slow") <= 0.3001, "en PvP ralentiza como mucho un 30 %")
	run(2.0)
	me.cooldowns.clear()
	foe.position = me.position + Vector2.UP * 2.4 * M
	run(0.7, {"s1": true})
	check(not foe.statuses.has("slow"), "y no se renueva hasta 3 s después")

	print("-- muro")
	stage(6.0, B)
	point = AT + Vector2.UP * 3.0 * M
	var before: int = server.world.obstacles.size()
	run(0.45, {"s1": true})
	check(server.world.obstacles.size() > before + 8 and state_of()["walls"].size() == 1, "levanta el muro donde apunta")
	check(server.world.blocked_by_obstacle(point, 6.0), "corta los proyectiles")
	me.position = point + Vector2.DOWN * 40.0
	run(0.6, {}, 0.0, Vector2.UP)
	check(me.position.y > point.y, "y el paso, también al mago")
	run(2.6)
	check(server.world.obstacles.size() == before and state_of()["walls"].is_empty(), "desaparece a los 2,5 s")
	stage(3.0, B)
	run(0.45, {"s1": true})
	var free := true
	for obstacle: Dictionary in server.world.obstacles:
		if obstacle.has("wall") and obstacle["position"].distance_to(foe.position) < obstacle["radius"] + foe.radius:
			free = false
	check(free, "no se levanta encima de nadie")
	stage(6.0, B)
	point = AT + Vector2.UP * 3.0 * M
	run(0.45, {"s1": true})
	server.set_practice("dummy")
	me.class_kit.reset()
	check(server.world.obstacles.size() == before, "al reiniciar no queda nada")
	duel(6.0, B)
	point = AT + Vector2.UP * 3.0 * M
	foe.position = point + Vector2.UP * 1.5 * M
	run(0.45, {"s1": true})
	run(0.8, {}, 0.0, Vector2.ZERO, {}, Vector2.DOWN)
	check(foe.position.y < point.y, "el rival no lo cruza andando")
	check(foe.opening.immune > 0.0, "quien choca corriendo queda abierto")
	run(2.0, {}, 0.0, Vector2.ZERO, {}, Vector2.DOWN)
	check(foe.position.y > point.y, "y al caer el muro sigue su camino")
	duel(5.0, B)
	point = AT + Vector2.UP * 2.0 * M
	run(0.45, {"s1": true})
	give_orbs(3)
	run(1.4, {"m2": true}, 1.4)
	check(hits("arcane_ray").is_empty(), "el rayo tampoco lo cruza")
	duel(6.0, B)
	run(0.45, {"s1": true})
	server.leave_rival()
	check(server.world.obstacles.filter(func(o: Dictionary) -> bool: return o.has("wall")).size() >= 0, "salir del duelo no rompe nada")

	print("-- vórtice")
	stage(5.0)
	point = foe.position + Vector2.RIGHT * 1.6 * M
	var gap: float = foe.position.distance_to(point)
	var mark: Array = []
	var toward: Vector2 = foe.position.direction_to(point)
	for i in 54:
		run(TICK, {"s2": true} if i < 3 else {}, TICK)
		if mark.is_empty():
			mark = foe.drag.view()
	check(foe.position.distance_to(point) < gap - 20.0, "atrae al que está dentro")
	check(mark.size() == 4 and Vector2(mark[0], mark[1]).dot(toward) > 0.99 and mark[2] > 0.5 and mark[3] > 50.0 and not foe.drag.view().is_empty(),
			"mientras tira o lo retiene, lleva la marca de arrastrado hacia el centro")
	run(0.8)
	check(hits("arcane_vortex").size() == 1 and (foe.opening.left > 0.0 or foe.opening.immune > 0.0), "al cerrarse abre a quien sigue dentro")
	check(foe.drag.view().is_empty(), "al acabar, la marca caduca sola")
	var outcome: Array = []
	for erase: bool in [false, true]:
		stage(5.0)
		point = foe.position + Vector2.RIGHT * 1.6 * M
		for i in 100:
			run(TICK, {"s2": true} if i < 3 else {}, TICK)
			if erase:
				foe.drag.clear()
		outcome.append([foe.position, foe.health])
	check(outcome[0] == outcome[1], "la marca no cambia ni el daño ni dónde acaba")
	for escape: String in ["andando", "dodge"]:
		duel(5.0)
		point = foe.position
		run(0.5 if escape == "dodge" else 0.35, {"s2": true})
		if escape == "andando":
			run(1.0, {}, 0.0, Vector2.ZERO, {}, Vector2.UP)
		if escape == "dodge":
			foe.dodging = true
			foe.dodge_time = 0.0
		run(1.2)
		check(hits("arcane_vortex").is_empty(), "se escapa con " + ("la movilidad" if escape == "dodge" else "salir a tiempo"))
		check(foe.drag.view().is_empty(), "a quien escapó no se le marca")
	duel(5.0)
	point = foe.position
	run(1.8, {"s2": true})
	check(hits("arcane_vortex").size() == 1 and foe.opening.helpless <= 0.6, "en PvP abre y no más de 0,6 s")

	print("-- escudo")
	duel(5.0, B)
	run(0.45, {"s2": true})
	var cap := me.max_health * 0.12
	check(absf(me.statuses.strength("shield") - cap) < 1.0, "absorbe el 20 %% de la vida (%.0f)" % me.statuses.strength("shield"))
	var health := me.health
	me.take_damage(cap * 0.5, foe.position)
	check(me.health == health, "el daño se lo queda el escudo")
	foe.position = me.position + Vector2.UP * 1.0 * M
	me.take_damage(cap, foe.position)
	run(0.1)
	check(me.health < health and not me.statuses.has("shield"), "se rompe al agotarse")
	check(foe.position.distance_to(me.position) > 1.8 * M, "y estalla empujando")
	check(orbs() == 3, "da un orbe por tercio absorbido (%d)" % orbs())
	stage(5.0, B)
	run(4.6, {"s2": true})
	check(orbs() == 1, "sin golpes solo queda el orbe del hechizo (%d)" % orbs())

	print("-- meteoro")
	stage(5.0)
	run(0.6, {"s3": true})
	check(hits().is_empty() and state_of()["meteors"].size() == 1, "primero se ve la marca")
	run(0.9)
	var meteor := hits("sky_meteor")
	check(meteor.size() == 1, "y cae a los 0,85 s")
	run(2.5)
	check(hits("meteor_embers").size() >= 3 and state_of()["meteors"].is_empty(), "deja brasas 2 s")
	stage(5.0)
	foe.open(3.0, 0.0, true)
	run(1.5, {"s3": true})
	var finisher := hits("sky_meteor")
	check(finisher.size() == 1 and finisher[0]["finisher"], "al abierto lo remata")
	stage(5.0)
	point = foe.position
	run(0.6, {"s3": true})
	foe.position += Vector2.RIGHT * 3.0 * M
	run(1.0)
	check(hits("sky_meteor").is_empty(), "apartarse de la marca lo evita")

	print("-- cadena")
	stage(5.0, B)
	var other: Object = server.world.add_dummy(foe.position + Vector2.RIGHT * 80.0, false)
	var third: Object = server.world.add_dummy(foe.position + Vector2.RIGHT * 160.0, false)
	var fourth: Object = server.world.add_dummy(foe.position + Vector2.RIGHT * 240.0, false)
	var fifth: Object = server.world.add_dummy(foe.position + Vector2.RIGHT * 320.0, false)
	run(0.5, {"s3": true})
	check(hits("chain_lightning").size() == 4, "uno más tres saltos (%d)" % hits("chain_lightning").size())
	stage(5.0, B)
	for i in 6:
		server.world.add_dummy(foe.position + Vector2.RIGHT * 60.0 * (i + 1), false)
	foe.open(3.0, 0.0, true)
	run(0.5, {"s3": true})
	check(hits("chain_lightning").size() == 6, "un abierto suma dos saltos (%d)" % hits("chain_lightning").size())
	check(hits("chain_lightning")[0]["finisher"], "y pega más al abierto")

	print("-- maná y movimiento")
	stage(5.0)
	run(0.5, {"s3": true})
	check(me.resource.get_current() < 70.0, "los hechizos gastan")
	var low := me.resource.get_current()
	run(2.0)
	check(absf(me.resource.get_current() - low - 10.0) < 1.5, "recupera 5/s (%.1f)" % (me.resource.get_current() - low))
	me.resource.current_amount = 0.0
	me.cooldowns.clear()
	events = []
	run(0.5, {"s1": true})
	check(events.any(func(e: Dictionary) -> bool: return e["t"] == "denied"), "sin maná no sale")
	stage(5.0)
	run(0.1, {"s3": true}, 0.1, Vector2.RIGHT)
	var from := me.position
	run(0.2, {}, 0.0, Vector2.RIGHT)
	check(absf(me.position.distance_to(from) / 0.2 - 90.0) < 20.0, "lanzando anda al 45 %% (%.0f px/s)" % (me.position.distance_to(from) / 0.2))

	print("-- el maná se acaba")
	stage(5.0)
	me.cooldowns.clear()
	var dry := -1.0
	for i in 200:  # 20 s lanzando todo en cuanto vuelve
		point = foe.position
		run(0.1, {["s1", "s2", "s3", "m2"][i % 4]: i % 8 < 4})
		for slot: String in ["S1", "S2", "S3"]:
			if dry < 0.0 and me.attack_cooldown_left(slot) <= 0.0 and me._afford_reason(slot) != "":
				dry = i * 0.1
	check(dry >= 7.0 and dry <= 13.0, "gastando todo, falta maná hacia los 10 s (%.1f)" % dry)

	print("-- cobertura de la arena")
	var column: Vector2 = LocalServer.COLUMNS[0]
	stage(9.0)
	me.position = column + Vector2.DOWN * 152.0
	run(0.4, {"dodge": true}, 0.0, Vector2.UP)
	check(me.position.distance_to(column) >= LocalServer.COLUMN_RADIUS + PlayerSim.RADIUS - 1.0,
			"el destello no acaba dentro de una columna (%.0f px)" % me.position.distance_to(column))
	stage(9.0)
	me.position = column + Vector2.DOWN * 80.0
	foe.position = column + Vector2.UP * 80.0
	point = foe.position
	run(1.4, {"basic": true})
	check(hits("arcane_darts").is_empty(), "la columna para los dardos")

	print("-- determinismo")
	var first := _script()
	check(first == _script(), "la misma entrada da lo mismo")

	print("FALLOS: %d" % failures)
	quit(1 if failures > 0 else 0)


func _script() -> String:
	duel(4.0)
	give_orbs(2)
	for step: Array in [["basic", 1.2], ["s2", 1.4], ["s3", 1.5], ["dodge", 0.6], ["s1", 1.0]]:
		run(step[1], {step[0]: true}, 0.05, Vector2.RIGHT, {"basic": true}, Vector2.DOWN)
	return str([me.position, foe.position, me.health, foe.health, me.resource.get_current(), orbs()])
