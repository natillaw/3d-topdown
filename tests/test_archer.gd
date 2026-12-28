extends SceneTree
## godot --headless --path . -s res://tests/test_archer.gd
## Una prueba por cada regla del arquero (docs/kits/ARQUERO.md), en el servidor real.

const M := 40.0
const TICK := 1.0 / 60.0
const AT := Vector2(480, 660)

var failures := 0
var server: LocalServer
var me: PlayerSim
var foe: Object
var events: Array = []
var aim := Vector2.UP
var spot := Vector2.ZERO  # punto bajo el cursor


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func input(actions := {}, move := Vector2.ZERO) -> Dictionary:
	var message := InputMessage.new()
	for action: String in actions:
		message.actions[action] = true
	message.move_dir = move
	message.aim_dir = aim
	message.target_pos = spot
	message.hero = "archer"
	return message.to_dict()


## Muñeco (o bandido quieto) `distance` metros por delante y la concentración llena.
func stage(distance: float, kit := {}, bandit := false) -> void:
	server = LocalServer.new(7)
	me = server.world.player
	server.set_practice("bandit" if bandit else "dummy")
	aim = Vector2.UP
	spot = Vector2.ZERO
	server.tick(input())
	me.choose_kit(kit)
	me.position = AT
	me.resource.current_amount = 100.0
	foe = server.world.enemies[0] if bandit else server.world.dummies[0]
	foe.position = AT + Vector2.UP * distance * M
	if bandit:
		foe.data["stats"]["speed"] = 0.0
		foe.data["attacks"] = []
		foe.data["ai"].erase("retaliate")
	events = []


## Avanza `seconds`; `held` se mantiene pulsado los primeros `hold` segundos.
func run(seconds: float, held := {}, hold := 0.05, move := Vector2.ZERO) -> void:
	for i in roundi(seconds / TICK):
		var state := server.tick(input(held if i < roundi(hold / TICK) else {}, move))
		for event: Dictionary in state["events"]:
			event["tick"] = server.world.tick
			events.append(event)


func hits() -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e["t"] == "hit")


func total() -> float:
	var out := 0.0
	for e: Dictionary in hits():
		out += float(e["damage"])
	return out


## Daño en veces el ataque medio, sin contar críticos al azar.
func mult(event: Dictionary) -> float:
	var damage := float(event["damage"])
	if event["critical"]:
		damage /= PlayerSim.CRIT_MULTIPLIER
	return damage / weapon()


func weapon() -> float:
	var sum := 0.0
	var rng := RandomNumberGenerator.new()
	for i in 600:
		sum += me.stats.roll_weapon_damage(rng)
	return sum / 600.0


func kit_view() -> Dictionary:
	return server.snapshot()["player"]["kit"]


## Mantiene el clic `seconds` y devuelve el estado del disparo ("" si fue rápido).
func shoot(seconds: float, after := 0.8) -> String:
	me.class_kit.grade = ""
	run(seconds + after, {"basic": true}, seconds)
	return me.class_kit.grade




func _initialize() -> void:
	_setup()
	_quick()
	_draw_window()
	_focus()
	_breath()
	_rhythm()
	_leap()
	_grapple()
	_blast()
	_mark()
	_snare()
	_pierce()
	_rain()
	_cover()
	_pvp()
	_determinism()
	print("FALLOS: %d" % failures)
	quit(1 if failures else 0)


func _setup() -> void:
	stage(5.0)
	check(me.class_id == "archer" and me.level == 10, "el servidor pone al arquero a nivel 10")
	check(me.loadout.size() == 5, "kit completo de cinco botones")
	check(SkillCatalog.errors().is_empty() and ClassCatalog.errors().is_empty(), "datos sin errores %s %s" % [SkillCatalog.errors(), ClassCatalog.errors()])
	for slot: String in ["S1", "S2", "S3"]:
		for id: String in me.class_def["variants"][slot]:
			me.choose_kit({slot: id})
			check(String(me.loadout[slot]["id"]) == id, "variante equipable: " + id)


func _quick() -> void:
	stage(5.0)
	run(0.6, {"basic": true}, 0.08)
	check(hits().size() == 1 and absf(mult(hits()[0]) - 0.6) < 0.12, "clic: una flecha de 0,6 (%s)" % [hits().map(mult)])
	check(me.cooldown_dodge == 0.0 and not me.cooldowns.has("arc_draw"), "el clic no gasta el tensado")
	stage(5.0)
	for i in 3:
		run(0.67, {"basic": true}, 0.07)
	run(0.8)
	check(hits().size() == 4, "tres clics: la tercera son dos flechas (%d aciertos)" % hits().size())
	var last: int = hits()[-1]["tick"] - hits()[0]["tick"]
	check(absf(last * TICK - 1.32) < 0.12, "de la primera a la tercera, 1,3 s (%.2f)" % (last * TICK))
	# Ni machacando el botón ni andando a la vez salen más deprisa que su ritmo.
	for move: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN]:
		for beat in [2, 5, 9]:
			stage(5.0)
			var shots: Array = []
			var note := func(_skill: Dictionary, _aim: Vector2) -> void: shots.append(me.tick)
			me.projectiles_launched.connect(note)
			for i in 300:
				aim = me.position.direction_to(foe.position)
				run(TICK, {"basic": true} if i % beat < (beat + 1) / 2 else {}, TICK, move if i % 60 < 30 else -move)
			me.projectiles_launched.disconnect(note)
			var gaps: Array = []
			for i in range(1, shots.size()):
				gaps.append((shots[i] - shots[i - 1]) * TICK)
			var turn: float = (shots[3] - shots[0]) * TICK if shots.size() > 3 else 0.0
			check(gaps.size() >= 6 and float(gaps.min()) > 0.63 and turn > 2.02, "a clics cada %d ticks: %.2f s entre flechas, %.2f s la vuelta" % [beat, gaps.min(), turn])
	stage(1.3)
	run(0.6, {"basic": true}, 0.08)
	check(hits().size() == 1 and mult(hits()[0]) < 0.53, "a menos de 2 m pega un 25 %% menos (%.2f)" % mult(hits()[0]))


func _draw_window() -> void:
	for spec: Array in [[0.30, "weak", 0.9], [0.50, "weak", 0.9], [0.53, "perfect", 2.6], [0.62, "perfect", 2.6], [0.76, "perfect", 2.6], [0.82, "normal", 1.7], [1.2, "normal", 1.7]]:
		stage(5.0)
		var got := shoot(spec[0])
		var damage := float(hits()[0]["damage"]) / weapon() if hits() else 0.0
		if got != "perfect" and hits() and hits()[0]["critical"]:
			damage /= PlayerSim.CRIT_MULTIPLIER
		check(got == spec[1] and absf(damage - float(spec[2])) < float(spec[2]) * 0.17, "soltar a %.2f s: %s, %.2f de daño" % [spec[0], got, damage])
	stage(5.0)
	shoot(0.6, 0.3)
	check(foe.opening.left > 0.0, "el perfecto abre")
	stage(3.0)
	server.world.add_dummy(AT + Vector2.UP * 6.0 * M, false)
	shoot(0.6)
	check(hits().size() == 2, "el perfecto atraviesa")
	stage(5.0)
	shoot(1.0)
	check(foe.opening.left <= 0.0, "el normal no abre")
	stage(5.0)
	run(2.4, {"basic": true}, 2.4)
	check(me.class_kit.grade == "normal" and hits().size() >= 1, "mantener sin fin: sale solo como normal")
	stage(5.0)
	run(0.45, {"basic": true}, 0.45, Vector2.RIGHT)
	var speed := me.velocity.length() / PlayerSim.MOVE_SPEED
	check(speed > 0.28 and speed < 0.42, "tensando se anda al 35 %% (%.2f)" % speed)


func focus() -> float:
	return me.resource.get_current()


func _focus() -> void:
	stage(5.0)
	me.reset(AT)
	check(focus() == 100.0, "empieza llena")
	run(0.45, {"basic": true}, 0.07)
	check(focus() == 90.0, "un disparo rápido cuesta 10 (%.0f)" % focus())
	me.resource.current_amount = 50.0
	shoot(1.0, 0.1)
	check(focus() == 40.0, "tensar cuesta 10 (%.0f)" % focus())
	run(1.0)
	me.cooldowns.clear()
	me.resource.current_amount = 50.0
	shoot(0.6, 0.1)
	check(focus() == 70.0 and me.class_kit.refunds == 1, "el perfecto devuelve 30: sale ganando (%.0f)" % focus())
	me.take_damage(5.0, foe.position)
	check(focus() == 60.0, "recibir un golpe: -10 (%.0f)" % focus())


func _breath() -> void:
	stage(5.0)
	me.resource.current_amount = 40.0
	run(0.5)
	check(focus() == 40.0, "antes de 0,6 s no vuelve")
	run(1.1, {}, 0.0, Vector2.RIGHT)
	check(absf(focus() - 65.0) < 2.0, "respirando vuelve a 25/s, también andando (%.0f)" % focus())
	me.resource.current_amount = 40.0
	run(1.4, {"basic": true}, 1.4)
	check(focus() == 40.0, "tensando no se respira (%.0f)" % focus())
	# Machacar el clic la vacía en unos 6 s.
	stage(5.0)
	var empty := -1.0
	for i in 600:
		server.tick(input({"basic": true} if i % 8 < 4 else {}))
		if me.class_kit.winded:
			empty = i * TICK
			break
	check(empty > 4.5 and empty < 7.0, "machacando se queda sin pulso en unos 6 s (%.1f)" % empty)
	run(0.3)
	check(me.statuses.speed_mult() < 0.7, "sin pulso se anda ahogado (%.2f)" % me.statuses.speed_mult())
	foe.health = foe.max_health
	events = []
	me.cooldowns.clear()
	run(0.8, {"basic": true}, 0.08)
	check(hits().size() >= 1 and mult(hits()[0]) < 0.4, "sin pulso la flecha sale floja (%.2f)" % (mult(hits()[0]) if hits() else 0.0))
	me.resource.current_amount = 5.0
	me.cooldowns.clear()
	check(shoot(0.6, 0.1) == "normal", "sin pulso no hay perfecto")
	run(2.0)
	check(not me.class_kit.winded and focus() >= 20.0, "respirando recupera el pulso (%.0f)" % focus())
	me.cooldowns.clear()
	check(shoot(0.6, 0.1) == "perfect", "con pulso vuelve el perfecto")


## Ni machacando ni andando para cortar la recuperación sale una flecha antes de su tiempo.
func _rhythm() -> void:
	for moving: bool in [false, true]:
		stage(5.0)
		var shots: Array = []
		for i in 360:
			me.resource.current_amount = 100.0
			var move := Vector2.RIGHT * (1.0 if i % 120 < 60 else -1.0) if moving and i % 3 != 0 else Vector2.ZERO
			for event: Dictionary in server.tick(input({"basic": true} if i % 6 < 3 else {}, move))["events"]:
				if event["t"] == "strike" and event["id"] == "arc_quick":
					shots.append(server.world.tick)
		var tight := 999.0
		for i in range(1, shots.size()):
			tight = minf(tight, (shots[i] - shots[i - 1]) * TICK)
		check(shots.size() >= 8 and shots.size() <= 11 and tight >= 0.45,
				"%s: %d flechas en 6 s, la más seguida a %.2f s" % ["andando" if moving else "quieto", shots.size(), tight])


func _leap() -> void:
	stage(5.0)
	var from := me.position
	run(0.6, {"dodge": true}, 0.05, Vector2.RIGHT)
	check(me.position.x - from.x > 2.5 * M, "salto de 2,8 m hacia donde se mueve (%.1f m)" % ((me.position.x - from.x) / M))
	aim = from.direction_to(foe.position)
	aim = me.position.direction_to(foe.position)
	check(shoot(0.34) == "perfect", "tras el salto el punto llega en la mitad")
	stage(5.0)
	run(0.05, {"dodge": true}, 0.05, Vector2.RIGHT)
	me.take_damage(10.0, foe.position)
	check(me.health == me.max_health, "intocable al empezar el salto")
	run(0.5, {}, 0.0)
	aim = me.position.direction_to(foe.position)
	check(shoot(0.25) == "perfect", "esquivar por poco: el siguiente llega ya perfecto")


func _grapple() -> void:
	var kit := {"S1": "arc_grapple"}
	stage(7.0, kit)
	aim = Vector2.RIGHT
	spot = AT + Vector2.RIGHT * 200.0
	var from := me.position
	run(0.9, {"s1": true})
	check(absf(me.position.x - from.x - 200.0) < 16.0 and me.z == 0.0, "gancho al suelo: llega al punto (%.0f px)" % (me.position.x - from.x))
	stage(4.0, kit)
	run(0.9, {"s1": true})
	var gap := me.position.distance_to(foe.position) / M
	check(gap < 2.6, "sobre el muñeco (no se mueve): llega hasta él (%.1f m)" % gap)
	stage(4.0, kit, true)
	var there: Vector2 = foe.position
	var mark: Array = []
	for i in 54:
		run(TICK, {"s1": true} if i < 3 else {}, TICK)
		if mark.is_empty():
			mark = foe.drag.view()
	check(foe.position.distance_to(there) > 30.0 and me.position.distance_to(AT) > 30.0, "sobre un enemigo: tira de los dos")
	check(mark.size() == 4 and mark[1] > 0.99 and mark[3] > 50.0 and foe.drag.view().is_empty(),
			"el gancho marca al arrastrado y la marca caduca")
	# Seguridad: desde muchos sitios y en muchas direcciones nunca acaba dentro de nada ni fuera de la arena.
	stage(9.0, kit)
	var bad: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var starts: Array = [Vector2(480, 660), Vector2(120, 250), Vector2(380, 250), Vector2(250, 360), Vector2(720, 420), Vector2(20, 20), Vector2(940, 940), Vector2(600, 300)]
	for start: Vector2 in starts:
		for i in 16:
			me.reset(start)
			me.position = start
			aim = Vector2.from_angle(TAU * i / 16.0)
			spot = start + aim * rng.randf_range(60.0, 300.0)
			run(0.9, {"s1": true})
			if not server.world.bounds.grow(-13.0).has_point(me.position) \
					or server.world.blocked_by_obstacle(me.position, PlayerSim.RADIUS - 0.5) or me.z != 0.0:
				bad.append([start, i, me.position, me.z])
	check(bad.is_empty(), "128 ganchos: nunca dentro de una pared ni fuera %s" % [bad.slice(0, 4)])
	me.reset(Vector2(250, 460))
	me.position = Vector2(250, 420)
	aim = Vector2.UP
	spot = Vector2(250, 200)
	run(0.9, {"s1": true})
	check(me.position.distance_to(Vector2(250, 250)) < 45.0, "la columna sirve de ancla (a %.0f px)" % me.position.distance_to(Vector2(250, 250)))


func _blast() -> void:
	var kit := {"S1": "arc_blast"}
	stage(1.3, kit, true)
	var there: Vector2 = foe.position
	var from := me.position
	run(0.9, {"s1": true})
	check(me.position.y - from.y > 2.5 * M, "rebufo: 3 m atrás (%.1f)" % ((me.position.y - from.y) / M))
	check(there.y - foe.position.y > 1.1 * M, "rebufo: aparta 1,5 m al de cerca (%.1f)" % ((there.y - foe.position.y) / M))
	check(foe.opening.left <= 0.0, "en campo abierto no abre")
	stage(1.3, kit, true)
	me.position = Vector2(480, 80)
	foe.position = Vector2(480, 28)
	run(0.5, {"s1": true})
	check(foe.opening.left > 0.0 or foe.opening.helpless > 0.0, "contra el muro queda abierto")
	stage(1.3, kit)
	me.position = Vector2(480, 940)
	aim = Vector2.UP
	run(0.9, {"s1": true})
	check(server.world.bounds.grow(-13.0).has_point(me.position), "de espaldas al muro no se sale")


func _mark() -> void:
	stage(5.0, {"S2": "arc_mark"})
	run(0.5, {"s2": true})
	check(kit_view()["mark"].get("stacks", -1) == 0 and me.resource.get_current() == 75.0, "marca puesta por 25")
	var seen: Array = []
	for i in 5:
		run(0.67, {"basic": true}, 0.07)
		seen.append(snappedf(mult(hits()[-1]), 0.01) if hits() else 0.0)
	run(0.3)
	check(foe.opening.left > 0.0 or me.class_kit.mark == null, "la quinta abre y gasta la marca")
	check(hits().size() >= 6 and mult(hits()[4]) > 0.6 * 1.33 and mult(hits()[5]) < 0.7, "cada flecha crece %s" % [hits().map(mult)])
	stage(5.0, {"S2": "arc_mark"})
	aim = Vector2.DOWN
	run(0.5, {"s2": true})
	check(me.resource.get_current() == 100.0 and me.attack_cooldown_left("S2") <= 0.0, "sin presa no se gasta")


func _snare() -> void:
	stage(8.0, {"S2": "arc_snare"}, true)
	spot = AT + Vector2.UP * 160.0
	run(0.6, {"s2": true})
	check(kit_view()["traps"].size() == 1, "cepo en el suelo")
	foe.position = AT + Vector2.UP * 160.0
	run(0.2)
	check(foe.opening.left <= 0.0, "sin armar (0,5 s) no salta")
	foe.position = AT + Vector2.UP * 400.0
	run(1.0)
	foe.position = AT + Vector2.UP * 160.0
	run(0.1)
	check(foe.opening.left > 0.0 and kit_view()["traps"].is_empty(), "quien lo pisa queda abierto y el cepo se gasta")
	stage(8.0, {"S2": "arc_snare"}, true)
	var second := server.world.add_enemy(&"bandit_swordsman", AT + Vector2.LEFT * 300.0)
	second.data["stats"]["speed"] = 0.0
	second.data["attacks"] = []
	second.data["ai"].erase("retaliate")
	spot = AT + Vector2.UP * 160.0
	run(1.2, {"s2": true})
	second.position = AT + Vector2.UP * 160.0
	run(0.1)
	var sprung: Array = (kit_view()["ended"] as Array).filter(func(e: Dictionary) -> bool: return e["surface"] == "trap")
	check(sprung.size() == 1 and sprung[0]["prey"] == {"enemy": 1}, "con dos enemigos, el cepo dice que atrapó al segundo")
	stage(8.0, {"S2": "arc_snare"})
	for i in 3:
		me.cooldowns.clear()
		spot = AT + Vector2(float(i - 1) * 60.0, -100.0)
		aim = AT.direction_to(spot)
		run(0.6, {"s2": true})
	check(kit_view()["traps"].size() == 2, "máximo dos")
	run(13.0)
	check(kit_view()["traps"].is_empty(), "duran 12 s")


func _pierce() -> void:
	stage(4.0, {"S3": "arc_pierce"})
	server.world.add_dummy(AT + Vector2.UP * 6.5 * M, false)
	var from := me.position
	run(1.0, {"s3": true})
	check(hits().size() == 2 and me.resource.get_current() >= 70.0, "perforante: atraviesa a los dos")
	check(absf(mult(hits()[0]) - 1.9) < 0.3, "1,9 de daño (%.2f)" % mult(hits()[0]))
	check(me.position.y - from.y > 24.0, "el retroceso echa atrás (%.1f m)" % ((me.position.y - from.y) / M))
	stage(4.0, {"S3": "arc_pierce"})
	foe.open(0.9, 4.0)
	run(1.0, {"s3": true})
	check(mult(hits()[0]) > 2.6, "a un abierto +60 %% (%.2f)" % mult(hits()[0]))


func _rain() -> void:
	stage(5.0, {"S3": "arc_rain"})
	spot = foe.position
	run(2.2, {"s3": true})
	check(hits().size() == 7, "lluvia: siete impactos (%d)" % hits().size())
	check(absf(total() / weapon() - 2.1) < 0.6, "0,3 cada uno (%.2f)" % (total() / weapon()))
	stage(5.0, {"S3": "arc_rain"})
	spot = foe.position
	foe.open(9.0, 4.0)
	run(2.2, {"s3": true})
	check(total() / weapon() > 2.9, "los abiertos atraen flechas (%.2f)" % (total() / weapon()))
	var big := hits().filter(func(e: Dictionary) -> bool: return e["finisher"]).size()
	check(big == 1, "la lluvia sobre un abierto celebra el remate una sola vez (%d)" % big)


func _cover() -> void:
	stage(5.0)
	me.position = Vector2(190, 560)
	foe.position = Vector2(190, 380)
	run(0.8, {"basic": true}, 0.08)
	check(hits().is_empty(), "un muro bajo para las flechas")


func _pvp() -> void:
	server = LocalServer.new(7, true)
	server.join_rival()
	aim = Vector2.UP
	spot = Vector2.ZERO
	var rival_message := InputMessage.new()
	rival_message.aim_dir = Vector2.DOWN
	var rival_input := rival_message.to_dict()
	server.tick_duel([input(), rival_input])
	me = server.players[0]
	foe = server.players[1]
	me.position = AT
	foe.position = AT + Vector2.UP * 200.0
	for i in 70:
		server.tick_duel([input({"basic": true} if i < 36 else {}), rival_input])
	check(foe.opening.helpless > 0.0 or foe.opening.left > 0.0 or foe.opening.immune > 0.0, "en duelo el perfecto abre")
	check(foe.opening.helpless <= 0.5 and foe.opening.immune > 5.0, "en duelo abierto 0,5 s y 6 de inmunidad")
	me.choose_kit({"S2": "arc_snare"})
	me.cooldowns.clear()
	me.resource.current_amount = 100.0
	foe.opening.immune = 0.0
	foe.opening.left = 0.0
	foe.opening.helpless = 0.0
	foe.position = AT + Vector2.UP * 400.0
	var trap_message := InputMessage.new()
	trap_message.aim_dir = Vector2.UP
	trap_message.target_pos = AT + Vector2.UP * 160.0
	trap_message.actions = {"s2": true}
	for i in 70:
		server.tick_duel([trap_message.to_dict() if i < 4 else input(), rival_input])
	var laid: Array = server._view(me)["kit"]["traps"][0]["position"]
	foe.position = Vector2(laid[0], laid[1])
	server.tick_duel([input(), rival_input])
	var mine: Array = (server._view(me)["kit"]["ended"] as Array).filter(func(e: Dictionary) -> bool: return e["surface"] == "trap")
	check(mine.size() == 1 and mine[0]["prey"] == {"player": 1}, "en duelo el cepo dice que atrapó al rival")
	var warrior := server.players[1]
	var effective := func(p: PlayerSim) -> float: return p.max_health / (1.0 - p.armor_reduction())
	print("     vida efectiva en duelo: arquero %.0f, guerrero %.0f (%.0f %%)" % [effective.call(me), effective.call(warrior), 100.0 * effective.call(me) / effective.call(warrior)])


func _determinism() -> void:
	var runs: Array = []
	for attempt in 2:
		stage(5.0, {"S1": "arc_grapple", "S2": "arc_snare", "S3": "arc_rain"}, true)
		foe.data["stats"]["speed"] = 130.0
		var trace: Array = []
		var rng := RandomNumberGenerator.new()
		rng.seed = 9
		for i in 900:
			var actions := {}
			if i % 50 < 36:
				actions["basic"] = true
			for slot: String in ["s1", "s2", "s3", "dodge"]:
				if rng.randf() < 0.02:
					actions[slot] = true
			aim = me.position.direction_to(foe.position)
			spot = foe.position
			server.tick(input(actions, Vector2.from_angle(float(i) * 0.03)))
			if i % 30 == 0:
				trace.append([me.position, me.z, me.health, foe.position, foe.health, me.resource.get_current()])
		runs.append(str(trace))
	check(runs[0] == runs[1], "dos partidas iguales dan lo mismo")
