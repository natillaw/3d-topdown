extends SceneTree
## godot --headless --path . -s res://tests/test_kit.gd
## Una prueba por cada regla del kit base (docs/GUERRERO_KIT.md), en el servidor real.

const M := 40.0
const TICK := 1.0 / 60.0
const AT := Vector2(480, 640)

var failures := 0
var server: LocalServer
var me: PlayerSim
var foe: Object
var events: Array = []


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func input(actions := {}, move := Vector2.ZERO, aim := Vector2.UP) -> Dictionary:
	var message := InputMessage.new()
	for action: String in actions:
		message.actions[action] = true
	message.move_dir = move
	message.aim_dir = aim
	return message.to_dict()


## Muñeco (o bandido quieto) `distance` metros por delante, Furia llena y las variantes pedidas.
func stage(distance: float, kit := {}, bandit := false) -> void:
	server = LocalServer.new(7)
	me = server.world.player
	server.set_practice("bandit" if bandit else "dummy")
	me.choose_kit(kit)
	me.position = AT
	me.resource.generate(100.0)
	foe = server.world.enemies[0] if bandit else server.world.dummies[0]
	foe.position = AT + Vector2.UP * distance * M
	if bandit:
		foe.data["stats"]["speed"] = 0.0
		foe.data["attacks"] = []
		foe.data["ai"].erase("retaliate")
	events = []


func duel(distance: float, kit := {}) -> void:
	server = LocalServer.new(7, true)
	server.join_rival()
	me = server.players[0]
	foe = server.players[1]
	me.choose_kit(kit)
	me.position = AT
	foe.position = AT + Vector2.UP * distance * M
	me.resource.generate(100.0)
	events = []


## Avanza `seconds`; `held` se mantiene pulsado los primeros `hold` segundos.
func run(seconds: float, held := {}, hold := 0.05, move := Vector2.ZERO, rival := {}) -> void:
	for i in roundi(seconds / TICK):
		var data := input(held if i * TICK < hold else {}, move)
		var state := server.tick_duel([data, input(rival, Vector2.ZERO, Vector2.DOWN)]) if server.pvp else server.tick(data)
		for event: Dictionary in state["events"]:
			event["tick"] = server.world.tick
			events.append(event)


func hits(slot := "") -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e["t"] == "hit" and int(e["who"]) == 0 and (slot == "" or e["slot"] == slot))


func gap() -> float:
	return me.position.distance_to(foe.position) / M


## Segundos desde la orden hasta el primer golpe.
func delay_of(slot: String) -> float:
	var start := 0
	for e: Dictionary in events:
		if e["t"] == "skill" and e["slot"] == slot and start == 0:
			start = e["tick"]
		if e["t"] == "hit" and e["slot"] == slot:
			return (e["tick"] - start) * TICK
	return -1.0


func damage(event: Dictionary) -> float:
	return float(event["damage"]) / (PlayerSim.CRIT_MULTIPLIER if event["critical"] else 1.0)


## Daño medio de una habilidad sin críticos ni tirada (media del arma).
func weapon() -> float:
	var total := 0.0
	var rng := RandomNumberGenerator.new()
	for i in 400:
		total += me.stats.roll_weapon_damage(rng)
	return total / 400.0


func near(value: float, wanted: float, margin: float) -> bool:
	return absf(value - wanted) <= margin


func _initialize() -> void:
	_basics()
	_heavy()
	_defence()
	_charge()
	_counter()
	_cry_and_stomp()
	_finishers()
	_opened_rules()
	_bodies()
	_fairness()
	_choice()
	_evolution()
	quit(1 if failures else 0)


func _basics() -> void:
	stage(1.5)
	me.resource.consume_all()
	for i in 3:
		run(0.2, {"basic": true})
	run(1.0)
	check(hits("M1").size() == 3, "tres clics, tres golpes")
	check(me.resource.get_current() == 24.0, "cada básico da 8 de Furia (%.0f)" % me.resource.get_current())
	var clips := WarriorAnims.clips()
	check(near(delay_of("M1"), clips["basic_1"]["contact"][0], TICK * 1.5), "el golpe cae en el contacto del clip (%.3f s)" % delay_of("M1"))
	check(near(damage(hits("M1")[2]) / weapon(), 0.85, 0.22), "el tercero pega 0,85 (%.2f)" % (damage(hits("M1")[2]) / weapon()))
	stage(2.05)
	foe.position = AT + Vector2.UP * 2.3 * M
	run(0.4, {"basic": true})
	check(hits().is_empty(), "el básico no llega a 2,3 m")
	stage(1.4, {}, true)
	for i in 3:
		run(0.25, {"basic": true})
	run(0.5)
	check(foe.position.distance_to(AT) / M > 1.9, "el tercero empuja (%.2f m)" % (foe.position.distance_to(AT) / M))


func _heavy() -> void:
	var taps: Array = []
	for hold: float in [0.45, 2.2]:
		stage(1.5)
		run(3.0, {"basic": true}, hold)
		taps.append(damage(hits("M2")[0]) if not hits("M2").is_empty() else 0.0)
		if hold > 2.0:
			check(foe.opening.immune > 0.0, "el pesado a carga completa abre")
		else:
			check(foe.opening.immune == 0.0, "sin carga completa no abre")
			check(me.resource.get_current() == 80.0, "el pesado cuesta 20 de Furia")
	check(taps[0] > 0.0 and taps[1] > taps[0] * 1.35, "cargar pega más (%.0f -> %.0f)" % taps)


func _defence() -> void:
	stage(1.3, {}, true)
	run(0.1, {"dodge": true}, 9.0)
	var health := me.health
	me.take_damage(50.0, foe.position)
	run(0.05, {"dodge": true}, 9.0)
	check(me.health == health and foe.opening.left > 0.0 and foe.state == EnemySim.State.STUN, "el parry anula el golpe y abre")
	check(not me.blocking, "tras el parry se puede contestar ya")
	check(gap() > 1.4, "el parry lo aparta a la distancia de la espada (%.2f m)" % gap())
	stage(1.3, {}, true)
	run(0.4, {"dodge": true}, 9.0)
	me.take_damage(50.0, foe.position)
	var front := me.max_health - me.health
	check(front > 0.0 and foe.opening.left == 0.0, "pasada la ventana solo es bloqueo")
	check(me.resource.get_current() < 100.0, "parar un golpe gasta Furia")
	me.health = me.max_health
	me.take_damage(50.0, AT + Vector2.DOWN * 40.0)
	check(me.max_health - me.health > front * 2.0, "por la espalda no se bloquea")


func _charge() -> void:
	stage(4.2)
	run(1.0, {"s1": true})
	check(hits("S1").size() == 1 and foe.opening.immune > 0.0, "la Carga llega a 4,2 m, pega una vez y abre")
	check(gap() >= 0.94 and gap() <= 1.2, "se para delante, sin meterse dentro (%.2f m)" % gap())
	check(me.resource.get_current() == 100.0, "la Carga es gratis")
	stage(6.5)
	run(1.2, {"s1": true})
	check(hits().is_empty() and near(AT.distance_to(me.position) / M, 4.2, 0.4), "si falla corre %.1f m" % (AT.distance_to(me.position) / M))
	stage(3.0)
	foe.position += Vector2(1.1 * M, 0)
	run(1.0, {"s1": true})
	check(hits().is_empty(), "va recta: a 1,1 m de lado no engancha")


func _counter() -> void:
	stage(1.4, {"S1": "iron_counter"}, true)
	run(0.3, {"s1": true})
	var health := me.health
	me.take_damage(60.0, foe.position)
	check(me.health == health and hits().is_empty(), "el Contraataque anula el golpe; la respuesta aún no ha caído")
	run(0.3)
	check(hits("S1").size() == 1 and foe.opening.left > 0.0, "la respuesta pega y abre")
	stage(1.4, {"S1": "iron_counter"}, true)
	run(0.3, {"s1": true})
	me.take_damage(60.0, AT + Vector2.DOWN * 40.0)
	check(me.health < health, "por la espalda no contesta")
	stage(1.4, {"S1": "iron_counter"}, true)
	run(1.3, {"s1": true})
	check(hits().is_empty() and foe.opening.immune == 0.0 and me.state == PlayerSim.AttackState.IDLE, "si nadie pega, no hace nada")


func _cry_and_stomp() -> void:
	stage(1.2, {}, true)
	me.resource.consume_all()
	var before := gap()
	run(0.8, {"s2": true})
	check(near(me.resource.get_current(), 30.0, 0.1) and near(me.statuses.strength("warcry"), 0.2, 0.001), "el Grito da 30 de Furia y +20 % de daño")
	check(near(gap() - before, 0.5, 0.06) and hits().is_empty(), "y empuja 0,5 m sin hacer daño (%.2f)" % (gap() - before))
	stage(2.0, {"S2": "ground_stomp"})
	run(0.8, {"s2": true})
	check(foe.opening.immune > 0.0 and hits("S2").size() == 1 and me.resource.get_current() == 80.0, "el Pisotón abre a 2 m y cuesta 20")


func _finishers() -> void:
	stage(2.6)
	run(0.7, {"s3": true})
	var plain := damage(hits("S3")[0])
	check(near(plain / weapon(), 1.6, 0.4), "la Estocada pega 1,6 a 2,6 m (%.2f)" % (plain / weapon()))
	check(near(me.attack_cooldown_left("S3"), 5.3, 0.15), "espera 6 s")
	stage(2.6)
	foe.open(0.9, 4.0)
	run(0.7, {"s3": true})
	check(hits("S3")[0]["finisher"] and near(damage(hits("S3")[0]) / weapon(), 2.56, 0.45), "a un abierto, +60 %")
	check(me.attack_cooldown_left("S3") < 2.8 and foe.opening.left == 0.0, "y vuelve en la mitad; el estado se gasta")
	stage(2.6)
	foe.position += Vector2(0.75 * M, 0)
	run(0.7, {"s3": true})
	check(hits().is_empty(), "es estrecha: un paso de lado basta")
	stage(1.2, {"S3": "whirlwind"})
	run(2.6, {"s3": true})
	check(hits("S3").size() == 3, "el Torbellino da tres vueltas")
	stage(1.2, {"S3": "whirlwind"})
	foe.open(0.9, 4.0)
	run(2.6, {"s3": true})
	check(hits("S3").size() == 4, "un abierto da una vuelta más (%d)" % hits("S3").size())
	stage(3.0, {"S3": "whirlwind"})
	run(1.2, {"s3": true}, 0.05, Vector2.UP)
	check(AT.distance_to(me.position) > M, "girando se puede andar")
	stage(3.8)
	run(0.45, {"s1": true})
	run(0.9, {"s3": true})
	check(hits("S3").size() == 1 and hits("S3")[0]["finisher"], "Carga y Estocada enlazan")
	for kind: String in ["S3 pve", "S3 pvp"]:
		if kind.ends_with("pvp"):
			duel(1.4, {"S2": "ground_stomp", "S3": "whirlwind"})
		else:
			stage(1.4, {"S2": "ground_stomp", "S3": "whirlwind"})
		run(0.35, {"s2": true})
		run(2.6, {"s3": true})
		check(hits("S3").size() >= 4, "Pisotón y Torbellino enlazan (%s, %d golpes)" % [kind, hits("S3").size()])


func _opened_rules() -> void:
	stage(1.4)
	foe.open(0.9, 4.0)
	run(0.2, {"basic": true})
	check(hits("M1").size() == 1 and foe.opening.left > 0.0, "un golpe normal no gasta el estado")
	check(not foe.open(0.9, 4.0), "abierto no se vuelve a abrir")
	run(2.0)
	check(not foe.open(0.9, 4.0), "ni en los 4 s siguientes")
	run(3.0)
	check(foe.open(0.9, 4.0), "después sí")
	stage(1.4, {}, true)
	foe.open(0.9, 4.0)
	run(0.8)
	check(foe.state == EnemySim.State.STUN, "0,9 s sin actuar en PvE")
	run(0.2)
	check(foe.state != EnemySim.State.STUN, "y se levanta")
	stage(1.4, {}, true)
	foe.data["boss"] = true
	check(foe.open(0.9, 4.0) and foe.opening.left > 0.0 and foe.state != EnemySim.State.STUN, "un jefe da el premio pero no se arrodilla")
	duel(1.4)
	run(0.8, {"s1": true})
	var helpless := 0
	duel(3.0)
	for i in 90:
		run(TICK, {"s1": true}, 9.0 if i < 3 else 0.0)
		helpless += 1 if foe.helpless() else 0
	check(helpless > 0 and helpless * TICK <= 0.52, "en PvP dura %.2f s" % (helpless * TICK))
	# Carga contra un bloqueo: pega menos y no abre.
	duel(3.0)
	run(0.4, {}, 0.0, Vector2.ZERO, {"dodge": true})
	run(0.8, {"s1": true}, 0.05, Vector2.ZERO, {"dodge": true})
	check(hits("S1").size() == 1 and foe.opening.immune == 0.0, "un bloqueo evita que lo abran")
	# Nada de encadenar aperturas: todo el kit seguido contra alguien que no responde.
	duel(3.0)
	helpless = 0
	for i in 600:
		foe.health = foe.max_health
		me.resource.generate(100.0)
		run(TICK, [{"s1": true}, {"s2": true}, {"s3": true}, {"basic": true}][i / 6 % 4], 9.0)
		helpless += 1 if foe.helpless() else 0
	check(helpless < 150, "en 10 s de PvP solo %.1f s sin poder actuar" % (helpless * TICK))


func _bodies() -> void:
	for id: String in ["basic", "s1", "s2", "s3"]:
		for kit: Dictionary in [{}, {"S1": "iron_counter", "S2": "ground_stomp", "S3": "whirlwind"}]:
			stage(1.1, kit)
			var closest := 9.0
			for i in 90:
				run(TICK, {id: true}, 9.0 if i < 60 else 0.0, Vector2.UP)
				closest = minf(closest, gap())
			if closest < 0.94:
				check(false, "%s se mete dentro del muñeco (%.2f m)" % [id, closest])
	check(true, "ninguna habilidad deja un cuerpo dentro de otro")
	duel(2.0)
	var closest := 9.0
	for i in 60:
		var towards := InputMessage.new()
		towards.move_dir = Vector2.DOWN
		server.tick_duel([input({}, Vector2.UP), towards.to_dict()])
		closest = minf(closest, gap())
	check(closest > 0.94, "dos jugadores tampoco (%.2f m)" % closest)
	stage(2.6)
	run(0.7, {"basic": true})
	var advanced := AT.distance_to(me.position) / M
	check(near(advanced, WarriorAnims.travel("basic_1", 1.0), 0.03), "el paso del tajo es el del clip (%.2f m)" % advanced)
	stage(1.55)
	run(0.7, {"basic": true})
	check(gap() > 1.4, "el tajo no se echa encima del rival: se queda a %.2f m" % gap())
	_test_links()


func _fairness() -> void:
	duel(1.5)
	server.tick_duel([input({"basic": true}), input({"basic": true}, Vector2.ZERO, Vector2.DOWN)])
	for i in 20:
		server.tick_duel([input(), input({}, Vector2.ZERO, Vector2.DOWN)])
	check(me.health < me.max_health and foe.health < foe.max_health, "dos tajos a la vez se dan los dos")
	duel(4.0)
	for i in 60:
		server.tick_duel([input({"s1": true} if i < 3 else {}), input({"s1": true} if i < 3 else {}, Vector2.ZERO, Vector2.DOWN)])
	check(me.opening.immune > 0.0 and foe.opening.immune > 0.0, "dos Cargas a la vez abren a los dos")
	duel(1.5)
	me.health = 1.0
	foe.health = 1.0
	for i in 20:
		var tap := {"basic": true} if i < 3 else {}
		server.tick_duel([input(tap), input(tap, Vector2.ZERO, Vector2.DOWN)])
	check(not me.alive and not foe.alive and server.score == [0, 0], "morir a la vez es empate")


func _choice() -> void:
	server = LocalServer.new(7)
	var message := InputMessage.new()
	message.kit = {"S1": "iron_counter", "S2": "war_gods_descent", "S3": "whirlwind", "M1": "charge"}
	message.practice = "dummy"
	var state := server.tick(message.to_dict())
	var ids: Array = ["M1", "S1", "S2", "S3"].map(func(s: String) -> String: return String(server.world.player.loadout[s]["id"]))
	check(ids == ["warrior_m1", "iron_counter", "war_cry", "whirlwind"], "el servidor solo acepta variantes del kit: %s" % [ids])
	check(state["enemies"].size() == 1 and state["enemies"][0]["kind"] == "dummy", "la práctica se elige por la entrada")
	server.tick({"kit": "x", "practice": 5})
	server.world.dummies[0].take_damage(99999.0)
	check(server.world.dummies[0].alive and server.world.dummies[0].health == server.world.dummies[0].max_health, "el muñeco no muere")
	server = LocalServer.new(7, true)
	server.join_rival()
	message.practice = ""
	server.tick_duel([input(), message.to_dict()])
	check(String(server.players[1].loadout["S1"]["id"]) == "iron_counter", "el invitado también elige")
	var other := InputMessage.new()
	other.kit = {"S1": "charge"}
	other.actions = {"basic": true}
	server.tick_duel([input(), other.to_dict()])
	other.actions = {}
	server.tick_duel([input(), other.to_dict()])
	for i in 60:
		other.kit = {"S1": "iron_counter"}
		other.actions = {}
		server.tick_duel([input(), other.to_dict()])
	check(String(server.players[1].loadout["S1"]["id"]) == "charge", "a mitad de ronda no se cambia")


## Una evolución transforma habilidad, clips, color y defensa solo con datos.
func _evolution() -> void:
	var source := SkillCatalog.skill(&"charge")
	source["evolutions"] = {"ber": {"damage_mult": 2.0, "run": {"max": 0.8}}}
	var form := SkillForm.resolve(source, "ber")
	check(form["damage_mult"] == 2.0 and form["active"] == 0.8 and form["ramp"] == "berserker" and form["clips"]["strike"] == "ber_charge_hit",
			"una evolución cambia números, clips y color con datos")
	check(SkillForm.resolve(source)["damage_mult"] == 0.9, "y la base no se entera")
	stage(1.3, {}, true)
	me.class_def = me.class_def.duplicate(true)
	me.class_def["evolutions"] = {"ber": {"defence": {"name": "Parry", "hold": false}}}
	me.evolution = "ber"
	run(0.1, {"dodge": true}, 9.0)
	check(me.blocking, "la defensa de una evolución puede ser solo parry: la ventana existe")
	run(0.2, {"dodge": true}, 9.0)
	check(not me.blocking, "y al pasar se baja sola")


## Enlaces tras el contacto: moverse, defender o una habilidad cortan la recuperación si el golpe ha dado.
func _test_links() -> void:
	var recovery: float = _after_heavy(1.5, {})
	check(_after_heavy(1.5, {"s2": true}) < recovery - 0.1, "una habilidad corta la recuperación de un golpe que da")
	check(_after_heavy(1.5, {"dodge": true}) < recovery - 0.1, "el bloqueo también")
	check(near(_after_heavy(6.0, {"s2": true}), recovery, 0.03), "si el golpe falla, la recuperación se paga entera")
	# Andar libera las piernas pero el siguiente tajo guarda su ritmo.
	stage(1.5)
	server.tick(input({"basic": true}))
	server.tick(input())
	var first := -1
	var starts := 0
	var fast := false
	for i in 40:
		var state: Dictionary = server.tick(input({"basic": true} if i % 6 < 3 else {}, Vector2.RIGHT))
		for event: Dictionary in state["events"]:
			if event["t"] == "clip" and String(event["clip"]).begins_with("basic_1") and first < 0:
				first = i
			if event["t"] == "clip" and event["clip"] == "basic_2":
				starts = i - maxi(first, -1)
		fast = fast or (me.state == PlayerSim.AttackState.RECOVERY and me.velocity.length() > 190.0)
	check(fast, "tras el contacto se sale corriendo a velocidad plena")
	check(absf(starts * TICK - float(WarriorAnims.clips()["basic_1"]["chain"])) < 0.05, "y el segundo tajo no se adelanta (%.2f s)" % (starts * TICK))


## Segundos desde el contacto del pesado hasta que deja de recuperarse, con `then` pulsado desde el contacto.
func _after_heavy(distance: float, then: Dictionary) -> float:
	stage(distance)
	me.buffered_slot = "M2"
	me.buffer_timer = 0.3
	var contact := -1
	for i in 120:
		server.tick(input(then if contact >= 0 else {}))
		if contact < 0 and me.state == PlayerSim.AttackState.RECOVERY:
			contact = i
		elif contact >= 0 and (me.state != PlayerSim.AttackState.RECOVERY or String(me.current_skill["slot"]) != "M2"):
			return (i - contact) * TICK
	return INF
