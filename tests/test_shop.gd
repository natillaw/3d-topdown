extends SceneTree
## godot --headless --path . -s res://tests/test_shop.gd
## La economía: la bolsa de los bandidos, la tienda (comprar, vender, precios por la opinión del pueblo) y la primera
## pieza rara al fabricar en el piso 1. Usa solo user://test_shop.json: nunca la partida real.

const CityServer := preload("res://net/city_server.gd")
const PATH := "user://test_shop.json"

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func wipe() -> void:
	for extra: String in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(PATH + extra):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH + extra))


func city(class_id := "warrior") -> RefCounted:
	var out := CityServer.new()
	if class_id != "warrior":
		out.world.player.switch_class(class_id)
	out.set_tower(TowerState.new())
	return out


func send(server: RefCounted, order: Variant) -> Dictionary:
	var message := InputMessage.new()
	message.actions = {"shop": order}
	return server.tick(message.to_dict())


func denied(state: Dictionary) -> String:
	for event: Dictionary in state["events"]:
		if event["t"] == "shop_denied":
			return event["reason"]
	return ""


## Oro que dejan los bandidos de una vuelta al bosque del piso 1: 21 rasos y el Capitán del Cuervo.
func floor_gold(seed_value: int) -> int:
	var world := CombatWorld.new()
	world.loot_rng.seed = seed_value
	for i in 22:
		var id: StringName = &"crow_captain" if i == 0 else [&"bandit_thug", &"bandit_archer", &"bandit_swordsman"][i % 3]
		world._drop_purse(EnemySim.new(world, id, Vector2.ZERO))
	return world.player.gold


func _initialize() -> void:
	wipe()
	test_purse()
	test_shop()
	test_early_rare()
	test_no_profit()
	wipe()
	print("FALLOS: %d" % failures)
	quit(1 if failures > 0 else 0)


func test_purse() -> void:
	var total := 0
	var low := 100000
	var high := 0
	for seed_value in range(1, 41):
		var gold := floor_gold(seed_value)
		total += gold
		low = mini(low, gold)
		high = maxi(high, gold)
	var average := total / 40.0
	print("     oro por vuelta al piso 1: media %.0f, entre %d y %d" % [average, low, high])
	check(average >= 50.0 and average <= 90.0, "una vuelta da para un encargo barato o dos o tres pociones")


func test_shop() -> void:
	var server := city()
	var player: PlayerSim = server.world.player
	var state := send(server, null)
	check((state["shop"] as Dictionary).is_empty(), "la tienda empieza cerrada")
	check(denied(send(server, {"op": "buy", "id": "health_potion"})) == "closed", "sin abrirla no se compra")
	state = send(server, {"op": "open"})
	var ids: Array = state["shop"]["stock"].map(func(e: Dictionary) -> String: return e["id"])
	check("health_potion" in ids and "iron_sword" in ids and "travel_ration" in ids, "vende pociones, comida y equipo de inicio")
	check(not "oak_staff" in ids and not "mana_potion" in ids, "nada de otras clases")
	check(ids.all(func(id: String) -> bool: return not id.begins_with("line_") and ItemCatalog.item(id).get("shop", false) or ConsumableCatalog.has(id)), "solo lo marcado para vender")
	check(denied(send(server, {"op": "buy", "id": "health_potion"})) == "gold", "sin oro no hay trato")
	check(denied(send(server, {"op": "buy", "id": "militia_mace"})) == "unknown", "lo que no está a la venta no se compra")
	player.add_gold(200)
	var before := player.consumable_count("health_potion")
	send(server, {"op": "buy", "id": "health_potion"})
	check(player.consumable_count("health_potion") == before + 1 and player.gold == 175, "una poción cuesta 25")
	var bag := player.bag.size()
	send(server, {"op": "buy", "id": "iron_sword"})
	check(player.bag.size() == bag + 1 and player.gold == 115 and player.bag[-1]["rarity"] == "common", "la espada de inicio cuesta 60 y es común")
	check(denied(send(server, {"op": "sell", "index": bag, "id": "otra"})) == "unknown", "vender comprueba que sea ese objeto")
	state = send(server, {"op": "sell", "index": bag, "id": "iron_sword"})
	check(player.bag.size() == bag and player.gold > 115 and player.gold < 175, "se vende por menos de lo que cuesta")
	check(denied(send(server, {"op": "sell", "index": 99, "id": "iron_sword"})) == "unknown", "un índice que no existe no vende")

	server.tower.town.mind("merchant").opinion[NpcMind.AFFECTION] = 100
	check(is_equal_approx(server.shop.factor(), 0.85) and server.shop.price("iron_sword") == 51, "por mucho que te quieran, la rebaja no pasa del 15 %")
	server.tower.town.mind("merchant").opinion[NpcMind.AFFECTION] = -5
	check(server.shop.price("iron_sword") == 63, "si no se fían de ti, cobran de más")
	send(server, {"op": "close"})
	check((send(server, null)["shop"] as Dictionary).is_empty(), "se cierra")


func test_early_rare() -> void:
	var early := Crafting.rarity_odds(1.0, false, 1)
	var free := Crafting.rarity_odds(1.0, false, 0)
	print("     fabricando en el piso 1: raro %.1f %%, épico %.1f %% (sin compuerta: raro %.1f %%)" % [early["rare"] * 100.0, early["epic"] * 100.0, free["rare"] * 100.0])
	check(early["rare"] >= 0.02 and early["rare"] <= 0.03 and early["epic"] == 0.0, "en el piso 1 sale algo raro de vez en cuando, nunca épico")
	var total := 0.0
	for rarity: String in early:
		total += early[rarity]
	check(is_equal_approx(total, 1.0), "las probabilidades suman 1")
	check(is_equal_approx(Crafting.rarity_odds(1.0, false, 5)["rare"], free["rare"]), "desde el piso 5 el raro va entero, como antes")


## Nada de lo que se paga con oro (comprar o encargar) se puede vender por más de lo que costó.
func test_no_profit() -> void:
	var cheapest_buy := 100000
	for entry: Dictionary in ItemCatalog.shop_items():
		cheapest_buy = mini(cheapest_buy, roundi(float(entry["value"]) * 3.0 * 0.85))
	var common := ItemCatalog.sell_value({"id": "iron_sword", "rarity": "common"})
	check(common < cheapest_buy, "lo comprado se vende siempre por menos (%d < %d)" % [common, cheapest_buy])
	var by_rarity: Array = ["common", "uncommon", "rare"].map(func(r: String) -> int: return ItemCatalog.sell_value({"id": "claymore", "rarity": r, "fx": [{}, {}]}))
	print("     vender común, poco común y raro: ", by_rarity)
	check(by_rarity[1] >= 15 and by_rarity[1] <= 20 and by_rarity[2] <= 40 and by_rarity[2] > by_rarity[1], "raro 40 como mucho y poco común entre 15 y 20")
	var losing := true
	for recipe: Dictionary in RecipeCatalog.recipes():
		if not Crafting.commissionable(recipe):
			continue
		for tier in range(1, 11):
			# Un encargo llega como mucho a raro y lo entrega como pieza fabricada.
			var best := ItemCatalog.sell_value({"id": recipe["item"], "rarity": "rare", "tier": tier, "crafted": true})
			losing = losing and best < Crafting.commission_price(recipe, tier)
	check(losing, "ningún encargo, ni saliendo raro, se vende por más de lo que cuesta")
