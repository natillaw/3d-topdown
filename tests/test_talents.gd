extends SceneTree
## godot --headless --path . -s res://tests/test_talents.gd
## Niveles 1 a 10: ritmo de XP en los pisos, elección de talentos y su efecto en combate; la arena no los cuenta.

const CLASSES := ["warrior", "rogue", "archer", "mage"]
const CityServer := preload("res://net/city_server.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func player_of(class_id: String, level: int) -> PlayerSim:
	var player := CombatWorld.new(7).player
	if class_id != "warrior":
		player.switch_class(class_id)
	player.safe_zone = false
	player.set_level(level)
	return player


func _initialize() -> void:
	test_picks()
	test_effects()
	test_order()
	test_pace()
	print("FALLOS: %d" % failures)
	quit(1 if failures > 0 else 0)


func test_picks() -> void:
	check([1, 2, 3, 4, 6, 8, 10, 12].map(TalentCatalog.points_for_level) == [0, 1, 1, 2, 3, 4, 5, 7], "un talento en los niveles 2, 4, 6, 8 y 10")
	check(TalentCatalog.errors().is_empty(), "los datos de talentos siguen bien")
	for class_id: String in CLASSES:
		var player := player_of(class_id, 1)
		var empty := player.talent_offer().is_empty()
		player.set_level(10)
		var taken := 0
		var branches := {}
		while not player.talent_offer().is_empty():
			var offer := player.talent_offer()
			if taken == 0:
				for id: String in offer:
					branches[TalentCatalog.branch_name(class_id, id)] = true
			if not player.pick_talent(offer[taken % offer.size()]):
				break
			taken += 1
		check(empty and branches.size() == 3 and taken == 5, "%s: nada al nivel 1; tres ramas donde elegir y cinco talentos al 10" % class_id)


## Daño del primer golpe básico contra un muñeco, con o sin talentos (misma semilla).
func first_hit(class_id: String, talents: Array, mode := "pve") -> float:
	var server := LocalServer.new(7)
	server.set_practice("dummy")
	var message := InputMessage.new()
	message.hero = class_id
	message.aim_dir = Vector2.UP
	server.tick(message.to_dict())
	var player: PlayerSim = server.world.player
	player.rule_mode = mode
	player.set_level(10)
	for id: String in talents:
		player.talents[id] = 1
	player._rebuild_keeping_health()
	var dummy: DummySim = server.world.dummies[0]
	player.position = dummy.position + Vector2.DOWN * 45.0
	message.target_pos = dummy.position
	message.actions = {"basic": true}
	for i in 180:
		for event: Dictionary in server.tick(message.to_dict())["events"]:
			if event["t"] == "hit":
				return event["damage"]
	return 0.0


## Los tres primeros notables de daño de una clase (los que suben el golpe).
func damage_nodes(class_id: String) -> Array:
	return TalentCatalog.nodes(class_id).filter(func(n: Dictionary) -> bool:
		return n["kind"] == "notable" and (n["effects"].has("damage_pct") or n["effects"].has("strength") or n["effects"].has("agility") or n["effects"].has("intellect"))) \
			.slice(0, 3).map(func(n: Dictionary) -> String: return n["id"])


func test_effects() -> void:
	for class_id: String in CLASSES:
		var plain := first_hit(class_id, [])
		var strong := first_hit(class_id, damage_nodes(class_id))
		print("     %s: golpe sin talentos %.2f, con tres %.2f" % [class_id, plain, strong])
		check(plain > 0.0 and strong > plain, "%s: los talentos se notan al pegar" % class_id)
	var warrior := player_of("warrior", 4)
	var armor := warrior.stats.get_stat(&"armor")
	var health := warrior.max_health
	warrior.talents["warrior_protector_03_10"] = 1
	warrior._rebuild_keeping_health()
	check(warrior.stats.get_stat(&"armor") == armor + 5.0 and warrior.max_health > health, "Muro vivo da armadura y vida")
	warrior.enter_rules("pvp")
	var pvp_health := warrior.max_health
	var clean := player_of("warrior", 4)
	clean.enter_rules("pvp")
	check(is_equal_approx(pvp_health, clean.max_health) and warrior.talent_offer().is_empty(), "en la arena no cuentan talentos ni nivel")
	var low := player_of("warrior", 1)
	var high := player_of("warrior", 2)
	check(high.stats.get_stat(&"strength") > low.stats.get_stat(&"strength"), "subir de nivel sube la estadística")


func test_order() -> void:
	var server := CityServer.new()
	var player: PlayerSim = server.world.player
	player.set_level(2)
	var message := InputMessage.new()
	var state := server.tick(message.to_dict())
	var view: Dictionary = state["inventory"]["talents"]
	check(view["free"] == 1 and view["offer"].size() == 3 and view["next"] == 4, "la pantalla recibe tres ofertas y el próximo nivel señalado")
	message.actions = {"inventory": {"op": "talent", "id": "warrior_protector_12_12"}}
	state = server.tick(message.to_dict())
	check(player.talents.is_empty() and state["events"].any(func(e: Dictionary) -> bool: return e["t"] == "inventory_denied"), "lo que no se ofrece no se coge")
	message.actions = {"inventory": {"op": "talent", "id": view["offer"][0]["id"]}}
	state = server.tick(message.to_dict())
	view = state["inventory"]["talents"]
	check(view["free"] == 0 and view["offer"].is_empty() and view["taken"].size() == 1, "elegido queda cogido")
	var saved: Dictionary = player.export_state()
	var other := CombatWorld.new(1).player
	other.import_state(saved)
	check(other.talents == player.talents, "se guarda con la partida")
	player.grant_xp(player.xp_to_next())
	state = server.tick(InputMessage.new().to_dict())
	var up: Array = state["events"].filter(func(e: Dictionary) -> bool: return e["t"] == "level_up")
	check(up.size() == 1 and "Fuerza" in up[0]["gains"], "el aviso de nivel dice lo que sube")


## Ritmo: vueltas al bosque del piso 1 (22 bandidos, 882 de XP base) repetidas por los pisos 1 a 10, con racha
## ~1,15 y el recorte por ir sobrado. 1,5 vueltas son unos 30 minutos.
func pace(clears: float) -> Array:
	var level := 1
	var xp := 0.0
	var levels: Array = []
	for floor_number in range(1, 11):
		for kill in roundi(22 * clears):
			var factor := clampf(1.0 - 0.4 * float(level - floor_number - 1), 0.1, 1.0)
			xp += TowerCatalog.kill_xp(floor_number, 882.0 / 22.0) * factor * 1.15
			while xp >= Progression.xp_to_next(level):
				xp -= Progression.xp_to_next(level)
				level += 1
		levels.append(level)
	return levels


func test_pace() -> void:
	print("     nivel | XP para el siguiente | XP acumulada")
	for level in range(1, 11):
		print("     %5d | %6d | %7d" % [level, Progression.xp_to_next(level), Progression.total_xp_for_level(level)])
	for clears: float in [1.0, 1.5, 2.0]:
		print("     %.1f vueltas por piso, nivel al acabar los pisos 1 a 10: %s" % [clears, pace(clears)])
	var usual := pace(1.5)
	check(usual[0] == 2 or usual[0] == 3, "en el piso 1 se sube una o dos veces")
	check(usual[-1] >= 9 and usual[-1] <= 11, "los pisos 1 a 10 dejan hacia el nivel 10")
	check(pace(1.0)[0] == 2, "la primera subida llega en la primera vuelta")
