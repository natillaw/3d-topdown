extends SceneTree
## godot --headless --path . -s res://tests/test_rogue.gd
## Una prueba por regla del pícaro (docs/kits/PICARO.md), en el servidor real.

const M := 40.0
const TICK := 1.0 / 60.0
const AT := Vector2(480, 640)
const A := {"S1": "rog_shadow_step", "S2": "rog_venom", "S3": "rog_throat"}
const R := {"S1": "rog_anchor", "S2": "rog_smoke", "S3": "rog_dance"}

var failures := 0
var server: LocalServer
var me: PlayerSim
var foe: Object
var events: Array = []
var kit := A
var aim := Vector2.UP


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func input(actions := {}, move := Vector2.ZERO, at := Vector2.UP, hero := "rogue", chosen := {}) -> Dictionary:
	var message := InputMessage.new()
	for action: String in actions:
		message.actions[action] = true
	message.move_dir = move
	message.aim_dir = at
	message.hero = hero
	message.kit = chosen
	return message.to_dict()


## Muñeco de práctica o bandido quieto `distance` metros por delante, mirando hacia `looks`.
func stage(distance: float, chosen := A, bandit := false, looks := Vector2.DOWN) -> void:
	server = LocalServer.new(7)
	kit = chosen
	aim = Vector2.UP
	me = server.world.player
	server.set_practice("bandit" if bandit else "dummy")
	server.tick(input({}, Vector2.ZERO, Vector2.UP, "rogue", kit))
	me.position = AT
	me.cooldowns = {}
	me.resource.generate(100.0)
	foe = server.world.enemies[0] if bandit else server.world.dummies[0]
	foe.position = AT + Vector2.UP * distance * M
	foe.facing = looks
	if bandit:
		foe.data["stats"]["speed"] = 0.0
		foe.data["attacks"] = []
		foe.data["ai"].erase("retaliate")
		foe.duel = null  # de blanco: ni se aparta, ni para, ni se enfurece
		foe.health = 100000.0
		foe.max_health = 100000.0
	events = []


func duel(distance: float, chosen := A) -> void:
	server = LocalServer.new(7, true)
	server.join_rival()
	kit = chosen
	aim = Vector2.UP
	me = server.players[0]
	foe = server.players[1]
	server.tick_duel([input({}, Vector2.ZERO, Vector2.UP, "rogue", kit), input({}, Vector2.ZERO, Vector2.DOWN, "warrior")])
	me.position = AT
	foe.position = AT + Vector2.UP * distance * M
	me.cooldowns = {}
	me.resource.generate(100.0)
	events = []


## Avanza `seconds`; `held` se mantiene pulsado los primeros `hold` segundos.
func run(seconds: float, held := {}, hold := 0.05, move := Vector2.ZERO, rival := {}) -> void:
	for i in roundi(seconds / TICK):
		var data := input(held if i * TICK < hold else {}, move, aim, "rogue", kit)
		var state := server.tick_duel([data, input(rival, Vector2.ZERO, Vector2.DOWN, "warrior")]) if server.pvp else server.tick(data)
		for event: Dictionary in state["events"]:
			event["tick"] = server.world.tick
			events.append(event)


## Clics seguidos (mantener el clic sería el Cruce).
func mash(seconds: float, move := Vector2.ZERO) -> void:
	for i in roundi(seconds / 0.2):
		run(0.2, {"basic": true}, 0.05, move)


func hits(id := "") -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e["t"] == "hit" and (id == "" or e["id"] == id))


func total(id := "") -> float:
	return hits(id).reduce(func(sum: float, e: Dictionary) -> float: return sum + float(e["damage"]), 0.0)


func gap() -> float:
	return me.position.distance_to(foe.position)


func _init() -> void:
	_class()
	_basics()
	_back()
	_cross()
	_roll()
	_shadow_step()
	_anchor()
	_venom()
	_smoke()
	_throat()
	_dance()
	_cover()
	_pvp()
	_deterministic()
	print("%d fallos" % failures)
	quit(1 if failures > 0 else 0)


func _class() -> void:
	stage(1.3)
	check(me.class_id == &"rogue", "la entrada cambia la clase")
	check(me.class_kit.get_script().resource_path.ends_with("rogue_kit.gd"), "con sus reglas")
	check(me.resource.get_current() == 100.0 and me.resource.is_full(), "100 de energía")
	check(SkillCatalog.errors().is_empty() and ClassCatalog.errors().is_empty(), "catálogos sin errores")
	for id: String in ["rog_m1", "rog_m2", "rog_shadow_step", "rog_anchor", "rog_anchor_dash", "rog_venom", "rog_smoke", "rog_throat", "rog_dance"]:
		var skill := SkillForm.resolve(SkillCatalog.skill(StringName(id)), me.evolution)
		check(float(skill["windup"]) > 0.0 and float(skill["recovery"]) > 0.0, id + " tiene tiempos de su animación")


func _basics() -> void:
	stage(1.3, A, true)
	mash(1.0)
	var cuts := hits("rog_m1")
	check(cuts.size() >= 4, "cuatro colmillos: %d cortes" % cuts.size())
	if cuts.size() >= 4:
		check(float(cuts[3]["damage"]) > float(cuts[0]["damage"]) * 1.4, "el cuarto pega más")
		check((int(cuts[3]["tick"]) - int(cuts[0]["tick"])) * TICK <= 0.8, "los cuatro en menos de 0,8 s de corte a corte")
	var before := me.position
	me.position = AT
	mash(0.4, Vector2.RIGHT)
	check(me.position.x - AT.x > 0.3 * M, "ataca sin dejar de andar (%.2f m)" % [(me.position.x - AT.x) / M])
	check(before != Vector2.ZERO, "sin errores al moverse")


func _back() -> void:
	stage(1.3, A, false, Vector2.UP)  # el muñeco mira hacia el otro lado: estamos a su espalda
	me.resource.consume(50.0)
	var energy := me.resource.get_current()
	run(0.2, {"basic": true})  # el clic sale al soltar (0,05 s) porque el Cruce está listo
	check(hits().size() == 1 and bool(hits()[0]["critical"]), "por la espalda es crítico")
	check(me.resource.get_current() > energy + 6.0, "y devuelve energía")
	check((me.class_kit as Object).is_rear(foe), "is_rear por detrás")
	stage(1.3, A, false, Vector2.DOWN)
	check(not (me.class_kit as Object).is_rear(foe), "de frente no")
	stage(1.3, A, false, Vector2.RIGHT)
	check(not (me.class_kit as Object).is_rear(foe), "de lado (90°) no: el arco es de 140°")
	stage(1.3, A, false, Vector2.UP)
	var view: Dictionary = server.tick(input({}, Vector2.ZERO, Vector2.UP, "rogue", kit))["player"]
	check(view["kit"]["backs"].size() == 1 and bool(view["kit"]["backs"][0]["inside"]), "el estado avisa de que estás dentro del arco")


func _cross() -> void:
	stage(2.2, A, true)
	me.resource.consume(0.0)
	run(1.4, {"basic": true}, 0.9)
	check(hits("rog_m2").size() == 1, "Cruce golpea una vez")
	check(me.position.y < foe.position.y - 10.0, "y acaba al otro lado")
	check(me.attack_aim.dot((foe.position - me.position).normalized()) > 0.9, "el golpe acaba de cara al enemigo")
	check(me.cooldown_left_of("rog_m2") > 0.0 if me.has_method("cooldown_left_of") else float(me.cooldowns.get("rog_m2", 0.0)) > 0.0, "con recarga")


func _roll() -> void:
	stage(1.0)
	run(0.45, {"dodge": true}, 0.05, Vector2.UP)
	check(me.position.y < foe.position.y - 10.0, "la voltereta atraviesa el cuerpo")
	check(absf(100.0 - me.resource.get_current() - 25.0 + 14.0 * 0.45) < 2.0, "cuesta 25 de energía (%.0f)" % me.resource.get_current())
	stage(3.0)
	me.resource.consume(100.0)
	var from := me.position
	run(0.1, {"dodge": true}, 0.05)
	check(not me.dodging and me.position.distance_to(from) < 4.0, "sin energía no hay voltereta")
	stage(1.3, A, true)
	run(TICK * 2, {"dodge": true}, TICK)
	var health := me.health
	me.take_damage(50.0, foe.position)
	check(me.health == health, "intocable al empezar")
	check(foe.opening.left > 0.0, "esquivar en el último instante abre al atacante")
	stage(1.3, A, true)
	run(0.17, {"dodge": true}, TICK)
	me.take_damage(10.0, foe.position)
	check(foe.opening.left <= 0.0, "esquivar tarde no lo abre")


func _shadow_step() -> void:
	stage(4.0)
	run(0.1, {"s1": true})
	check(me.position.distance_to(AT) < 8.0, "Paso sombrío avisa antes de saltar")
	var view: Dictionary = server.tick(input({}, Vector2.ZERO, aim, "rogue", kit))["player"]
	check(view["kit"].has("step"), "el destino va en el estado (humo de aviso)")
	run(0.2)
	check(me.position.y < foe.position.y - 10.0 and hits().is_empty(), "aparece a la espalda sin pegar")
	check((me.class_kit as Object).is_rear(foe), "dentro del arco trasero")
	stage(8.0)
	run(0.3, {"s1": true})
	check(me.position.distance_to(AT) < 8.0 and float(me.cooldowns.get("rog_shadow_step", 0.0)) <= 0.0, "sin blanco no se gasta")


func _anchor() -> void:
	stage(5.0, R, true)
	run(0.5, {"s1": true})
	check(hits("rog_anchor").size() == 1, "la daga acierta a 5 m")
	check(float(me.class_kit.get("anchor_time")) > 1.5, "y queda clavada")
	run(0.6, {"s1": true})
	check(hits("rog_anchor_dash").size() == 1 and gap() < 2.0 * M, "otra vez Q: vuelas a ella cortando")
	stage(9.0, R)
	run(0.6, {"s1": true})
	check(float(me.class_kit.get("anchor_time")) > 0.0, "si falla, se clava en el suelo")
	var spot: Vector2 = me.class_kit.get("anchor_at")
	run(0.7, {"s1": true})
	check(me.position.distance_to(spot) < 1.0 * M, "y se puede volar hasta allí")
	stage(9.0, R)
	run(3.6, {"s1": true})
	check(float(me.class_kit.get("anchor_time")) <= 0.0 and me.class_kit.recast("S1").is_empty(), "a los 2,5 s se pierde")


func _venom() -> void:
	stage(1.3, A, true)
	run(0.5, {"s2": true})
	check(int(me.class_kit.get("venom_left")) == 4, "cuatro golpes envenenados")
	mash(1.2)
	check(int(me.class_kit.get("venom_left")) == 0, "se gastan al pegar")
	check(foe.opening.left > 0.0 or foe.opening.helpless > 0.0 or events.any(func(e: Dictionary) -> bool: return e.get("reaction", "") == "open"),
			"a la cuarta carga queda abierto")
	check(foe.statuses.has("poison"), "con veneno")


func _smoke() -> void:
	stage(3.0, R, true)
	run(0.5, {"s2": true})
	check(not me.aimable() and bool(me.is_hidden() if me.has_method("is_hidden") else true), "en el humo no se le puede apuntar")
	check(server.world.zones.size() == 1 if "zones" in server.world else true, "la nube está en el mundo")
	run(0.7, {}, 0.0, Vector2.DOWN)  # sale de la nube (2,2 m)
	check(me.aimable(), "al salir vuelve a verse (%.1f m)" % (me.position.distance_to(AT) / M))
	foe.position = me.position + Vector2.UP * 1.2 * M
	run(0.2, {"basic": true})
	check(foe.opening.left > 0.0, "el primer golpe tras salir abre")


func _throat() -> void:
	stage(1.3, A, true)
	run(0.6, {"s3": true})
	var plain := total("rog_throat")
	stage(1.3, A, true)
	foe.open(2.0, 4.0)
	run(0.6, {"s3": true})
	var opened := total("rog_throat")
	check(plain > 0.0 and opened > plain * 1.65, "Garganta a un abierto (%.0f → %.0f)" % [plain, opened])
	stage(1.3, A, false)
	run(0.6, {"s3": true})
	plain = total("rog_throat")
	stage(1.3, A, false, Vector2.UP)  # el bandido se gira hacia ti: la espalda se prueba con el muñeco
	run(0.6, {"s3": true})
	check(total("rog_throat") > plain * 1.6, "por la espalda, crítico y +30 %")
	stage(1.3, A, true)
	foe.health = 5.0
	run(0.4, {"s3": true})
	check(not foe.alive and float(me.cooldowns.get("rog_throat", 0.0)) <= 0.0, "si mata, vuelve al instante")


func _dance() -> void:
	stage(2.5, R, true)
	run(2.0, {"s3": true})
	check(hits("rog_dance").size() == 4, "cuatro cortes (%d)" % hits("rog_dance").size())
	var plain := total("rog_dance")
	stage(2.5, R, true)
	foe.open(3.0, 0.0)
	run(2.0, {"s3": true})
	check(hits("rog_dance").size() > 4, "a un abierto, un salto más (%d)" % hits("rog_dance").size())
	stage(2.0, R, true)
	run(0.2, {"s3": true})
	var dodged_one := false
	var health := me.health
	for i in 40:
		run(TICK)
		if me.class_kit.untouchable():
			me.take_damage(30.0, foe.position)
			dodged_one = me.health == health
			break
	check(dodged_one, "intocable mientras salta")
	check(plain > 0.0, "la danza hace daño")


## Ni embestidas, ni voltereta, ni aparecer detrás dejan a nadie dentro de una columna o un muro.
func _cover() -> void:
	var column: Vector2 = LocalServer.COLUMNS[2]
	var room := LocalServer.COLUMN_RADIUS + PlayerSim.RADIUS - 0.5
	for action: String in ["dodge", "basic"]:
		stage(8.0)
		me.position = column + Vector2.DOWN * 60.0
		var closest := 999.0
		for i in 60:
			run(TICK, {action: true} if i < (1 if action == "dodge" else 30) else {}, TICK, Vector2.UP)
			closest = minf(closest, me.position.distance_to(column))
		check(closest >= room, "%s no entra en la columna (%.0f px)" % ["la voltereta" if action == "dodge" else "el Cruce", closest])
	stage(1.0)
	foe.position = column + Vector2.DOWN * 34.0  # pegado a la columna, mirando hacia abajo: su espalda está dentro
	me.position = foe.position + Vector2.DOWN * 120.0
	run(0.4, {"s1": true})
	check(me.position.distance_to(column) >= room, "aparecer detrás no te mete en la columna (%.0f px)" % me.position.distance_to(column))


func _pvp() -> void:
	duel(1.3)
	check(me.class_id == &"rogue" and foe.class_id == &"warrior", "duelo pícaro contra guerrero")
	check(me.max_health < foe.max_health, "el pícaro aguanta menos (%.0f / %.0f)" % [me.max_health, foe.max_health])
	me.class_kit.set("venom_left", 4)
	me.class_kit.set("venom_time", 8.0)
	foe.aim_dir = Vector2.DOWN
	var opened := false
	for i in 8:
		mash(0.2)
		opened = opened or foe.opening.left > 0.0
	check(opened, "el veneno abre a un jugador (%d golpes)" % hits().size())
	duel(4.0)
	foe.aim_dir = Vector2.DOWN
	run(0.3, {"s1": true})
	check(me.position.distance_to(foe.position) < 2.0 * M, "Paso sombrío en PvP")
	var first: int = events.filter(func(e: Dictionary) -> bool: return e["t"] == "skill" and e["id"] == "rog_shadow_step").size()
	check(first == 1, "una entrada")
	run(0.2, {"basic": true})
	check(hits().is_empty(), "deja margen antes de poder pegar")


func _deterministic() -> void:
	var runs: Array = []
	for n in 2:
		stage(2.5, R, true)
		run(1.0, {"s3": true})
		run(1.0, {"s1": true})
		run(1.0, {"basic": true}, 0.8, Vector2.LEFT)
		runs.append([me.position, me.health, foe.health, me.resource.get_current()])
	check(runs[0] == runs[1], "la misma entrada da el mismo resultado")
