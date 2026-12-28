extends SceneTree
## godot --headless --path . -s res://tests/test_craft.gd
## Oficios: talleres por clase, encargos, confianza, cola, firma de las piezas y lo que da el botín del piso 1.
## Usa solo user://test_craft.json: nunca la partida real.

const CityServer := preload("res://net/city_server.gd")
const PATH := "user://test_craft.json"
const CLASSES := ["warrior", "rogue", "archer", "mage"]
## Lo mínimo que deja una vuelta al piso 1: los cofres, un golpe de recolección por veta y la mitad de las pieles
## que sueltan de media sus 22 bandidos. Sin oro, sin carbón, sin seda.
const RUN := {"ore_t1": 13, "wood_t1": 7, "herb_t1": 7, "hide_t1": 15}
## Las primeras piezas de cada clase.
const FIRST := {
	"warrior": ["forge_militia_mace", "forge_barbarian_helm"],
	"rogue": ["forge_bone_dagger", "sew_quiet_boots"],
	"archer": ["carve_hunter_crossbow", "sew_quiet_boots_archer"],
	"mage": ["carve_birch_staff", "sew_line_mage_chest"],
}

var failures := 0
var now := 1000.0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func wipe() -> void:
	for extra: String in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(PATH + extra):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH + extra))


## Un servidor de ciudad con un personaje de `class_id`; con `rescued`, los maestros ya están en casa.
func city(class_id := "warrior", rescued := true) -> RefCounted:
	var out := CityServer.new()
	if class_id != "warrior":
		out.world.player.switch_class(class_id)
	var tower := TowerState.new()
	if rescued:
		tower.complete(1)
	out.set_tower(tower)
	out.craft.clock = func() -> float: return now
	return out


func give(server: RefCounted, materials: Dictionary, gold := 0) -> void:
	for id: String in materials:
		server.world.player.add_material(id, materials[id])
	if gold > 0:
		server.world.player.add_gold(gold)


## Manda una orden como lo haría el cliente.
func send(server: RefCounted, order: Variant) -> Dictionary:
	var message := InputMessage.new()
	message.actions = {"craft": order}
	return server.tick(message.to_dict())


func denied(state: Dictionary) -> String:
	for event: Dictionary in state["events"]:
		if event["t"] == "craft_denied":
			return event["reason"]
	return ""


func listed(state: Dictionary) -> Array:
	return state["craft"]["recipes"].map(func(r: Dictionary) -> String: return r["recipe"])


func view(state: Dictionary, id: String) -> Dictionary:
	for recipe: Dictionary in state["craft"]["recipes"]:
		if recipe["recipe"] == id:
			return recipe
	return {}


func stat_line(stats: Dictionary) -> String:
	var parts: Array = []
	for stat: String in stats:
		parts.append("%s %s" % [stat, str(snappedf(float(stats[stat]), 0.1))])
	return ", ".join(parts)


func _initialize() -> void:
	check(RecipeCatalog.errors().is_empty(), "las recetas cargan sin errores")
	data()
	workshops()
	orders()
	trust()
	floor_one()
	saving()
	wipe()
	print("FALLOS: %d" % failures)
	quit(1 if failures > 0 else 0)


func data() -> void:
	print("-- recetas por clase")
	var good := true
	for station: String in CraftApi.workshops():
		var class_id := String(RecipeCatalog.station(station)["class"])
		var recipes := RecipeCatalog.recipes_for(station)
		for recipe: Dictionary in recipes:
			if recipe.has("item") and String(ItemCatalog.item(recipe["item"])["slot"]) != "ring" \
					and not ItemCatalog.can_equip_base(recipe["item"], class_id):
				good = false
				print("     ", recipe["id"], " no lo puede usar ", class_id)
		check(recipes.size() >= 20, "%s tiene sus recetas (%d)" % [RecipeCatalog.station_name(station), recipes.size()])
	check(good, "en cada taller solo hay cosas de su clase")
	var classes := CraftApi.workshops().map(func(s: String) -> String: return RecipeCatalog.station(s)["class"])
	classes.sort()
	check(classes == ["archer", "mage", "rogue", "warrior"], "hay un taller por clase")
	check(CraftApi.workshops().all(func(s: String) -> bool:
		return TownMind.who(s)["teaches_class"] == RecipeCatalog.station(s)["class"]), "y es el de su maestro en el pueblo")
	var common := RecipeCatalog.recipes_for("common")
	check(common.any(func(r: Dictionary) -> bool: return r.has("consumable")) and common.any(func(r: Dictionary) -> bool:
		return r.get("item", "") == "copper_ring"), "pociones y anillos sencillos son de todos")


func workshops() -> void:
	print("-- talleres")
	var server := city("warrior", false)
	var state := send(server, {"op": "open", "station": "blacksmith"})
	check(denied(state) == "closed" and state["craft"].is_empty(), "antes de rescatar a los maestros, el taller está cerrado")
	check("blacksmith" in state["town"]["absent"], "y el maestro no está")
	server = city()
	state = send(server, {"op": "open", "station": "blacksmith"})
	check(denied(state) == "" and state["craft"]["station"] == "blacksmith" and not state["craft"]["commission"],
			"rescatados, el guerrero entra a su herrería")
	check(listed(state).has("forge_militia_mace") and listed(state).has("brew_health_potion") and not listed(state).has("forge_bone_dagger"),
			"ve lo suyo y lo de todos, no lo de otra clase")
	check(denied(send(server, {"op": "craft", "recipe": "forge_bone_dagger"})) == "unknown", "no puede pedir lo de otro taller")
	check(Crafting.reason(server.world.player, "forge_bone_dagger", 1, 1) == "class", "ni fabricarlo por su cuenta")
	check(denied(send(server, {"op": "craft", "recipe": "forge_militia_mace"})) == "materials", "sin materiales no hay maza")
	check(send(server, {"op": "close"})["craft"].is_empty(), "cerrar")
	check(denied(send(server, {"op": "craft", "recipe": "forge_militia_mace"})) == "closed", "sin taller abierto no se fabrica")


func orders() -> void:
	print("-- cola, firma y encargos")
	var server := city()
	server.craft.author = "Nadia"
	var player: PlayerSim = server.world.player
	give(server, {"ore_t1": 6, "wood_t1": 3})
	send(server, {"op": "open", "station": "blacksmith"})
	var state := send(server, {"op": "craft", "recipe": "forge_militia_mace"})
	check(denied(state) == "" and state["craft"]["queue"].size() == 1 and player.material_count("ore_t1") == 0, "el encargo gasta y entra en la cola")
	check(denied(send(server, {"op": "collect"})) == "not_ready", "no se recoge antes de tiempo")
	now += 3600.0
	var bag := player.bag.size()
	state = send(server, {"op": "collect"})
	var made: Array = state["events"].filter(func(e: Dictionary) -> bool: return e["t"] == "crafted")
	check(made.size() == 1 and player.bag.size() == bag + 1 and state["craft"]["queue"].is_empty(), "pasado el tiempo, a la mochila")
	var piece: Dictionary = player.bag.back()
	check(piece["maker"] == "Nadia" and String(piece["history"][0]).begins_with("Forjado por Nadia"), "lleva quién la hizo y su historia: %s" % [piece.get("history")])

	# El guerrero le encarga a Lena una daga: oro de más, firmada por su maestra y como mucho rara.
	# Con lo que el pueblo le cobra de más o de menos a este héroe.
	var price := Crafting.commission_price(RecipeCatalog.recipe("forge_bone_dagger"), 1, float(TownMind.master_opinion(server.tower, "rogue")["price"]))
	give(server, {"ore_t1": 4, "hide_t1": 3})
	state = send(server, {"op": "open", "station": "tailor"})
	check(state["craft"]["commission"] and view(state, "forge_bone_dagger")["gold"] == price and Crafting.commission_price(RecipeCatalog.recipe("forge_bone_dagger"), 1) >= 60, "en otro taller todo es encargo y cuesta oro (%d)" % price)
	check(denied(send(server, {"op": "craft", "recipe": "forge_bone_dagger"})) == "gold", "sin oro no hay encargo")
	give(server, {}, price)
	var skill := player.skill_of("tailor")
	state = send(server, {"op": "craft", "recipe": "forge_bone_dagger"})
	check(denied(state) == "" and player.gold == 0, "encargo pagado")
	now += 3600.0
	send(server, {"op": "collect"})
	piece = player.bag.back()
	check(piece["maker"] == "Lena" and "por encargo de Nadia" in String(piece["history"][0]), "la firma Lena: %s" % [piece.get("history")])
	check(player.skill_of("tailor") == skill, "un encargo no te enseña el oficio")
	var epic := 0.0
	var smith := city("rogue")
	smith.world.player.crafting_skill["blacksmith"] = 100
	var odds := Crafting.odds_for(smith.world.player, RecipeCatalog.recipe("forge_militia_mace"), false, 20, true)
	epic = odds["epic"]
	check(epic == 0.0 and odds["rare"] > 0.0, "un encargo llega como mucho a raro")
	var mine := city()
	mine.world.player.crafting_skill["blacksmith"] = 100
	var better := Crafting.odds_for(mine.world.player, RecipeCatalog.recipe("forge_militia_mace"), false, 20)
	check(better["epic"] > 0.0 and better["rare"] > odds["rare"], "el del oficio, con maestría, llega a épico")

	# Cancelar un encargo devuelve parte también del oro.
	give(server, {"ore_t1": 4, "hide_t1": 3}, price)
	send(server, {"op": "open", "station": "tailor"})
	state = send(server, {"op": "craft", "recipe": "forge_bone_dagger"})
	send(server, {"op": "cancel", "id": state["craft"]["queue"][0]["entry"]})
	check(player.craft_queue.is_empty() and player.gold > 0 and player.gold < price, "cancelar devuelve una parte (%d de oro)" % player.gold)

	# Lo raro se avisa para celebrarlo.
	player.craft_queue.append({"id": 99, "recipe_id": "forge_militia_mace", "station": "blacksmith", "tier": 1, "started": now - 10.0, "ready": now,
		"skill_up": false, "difficulty": "orange", "product": {"item": ItemGen.roll_item(RandomNumberGenerator.new(), 1, "rare", "", "", "militia_mace")}})
	state = send(server, {"op": "collect"})
	check(state["events"].any(func(e: Dictionary) -> bool: return e["t"] == "crafted" and e["rare"]), "recoger algo raro se anuncia para celebrarlo")


func trust() -> void:
	print("-- confianza del maestro")
	var server := city()
	server.world.player.crafting_skill["blacksmith"] = 100
	server.world.player.add_gold(5000)
	var recipe: Dictionary = RecipeCatalog.recipes_for("blacksmith").filter(func(r: Dictionary) -> bool: return r.get("learn", "") == "trainer")[0]
	var head: NpcMind = server.tower.town.mind("blacksmith")
	head.opinion[NpcMind.AFFECTION] = 2
	var state := send(server, {"op": "open", "station": "blacksmith"})
	check(view(state, recipe["id"])["locked"], "una receta buena está bloqueada: %s" % recipe["id"])
	check(denied(send(server, {"op": "learn", "recipe": recipe["id"]})) == "trust", "y el maestro no la enseña")
	head.opinion[NpcMind.AFFECTION] = 6
	send(server, {"op": "close"})
	state = send(server, {"op": "open", "station": "blacksmith"})
	check(not view(state, recipe["id"])["locked"] and denied(send(server, {"op": "learn", "recipe": recipe["id"]})) == ""
			and server.world.player.knows_recipe(recipe["id"]), "con su confianza, se aprende")


func floor_one() -> void:
	print("-- con una vuelta al piso 1: ", RUN)
	var starter: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProgressStore.STARTER))
	print("  clase    | ranura | de inicio -> fabricada (común, el peor resultado)")
	for class_id: String in CLASSES:
		var server := city(class_id)
		var player: PlayerSim = server.world.player
		give(server, RUN)
		var made := 0
		var better := 0
		for id: String in FIRST[class_id]:
			var recipe := RecipeCatalog.recipe(id)
			send(server, {"op": "open", "station": recipe["station"]})
			var state := send(server, {"op": "craft", "recipe": id})
			if denied(state) != "":
				print("     ", id, ": ", denied(state))
				continue
			now += 3600.0
			send(server, {"op": "collect"})
			made += 1
			var base := ItemCatalog.item(String(recipe["item"]))
			var slot := String(base["slot"])
			var old: Dictionary = {"stats": {}}
			var old_name := "nada"
			for start: String in starter[class_id]:
				if ItemCatalog.item(start)["slot"] == slot:
					old = ItemCatalog.item(start)
					old_name = old["name"]
			var gain := 0.0
			var loss := 0.0
			for stat: String in base["stats"]:
				gain += maxf(float(base["stats"][stat]) - float(old["stats"].get(stat, 0.0)), 0.0)
			for stat: String in old["stats"]:
				loss += maxf(float(old["stats"][stat]) - float(base["stats"].get(stat, 0.0)), 0.0)
			better += int(gain > loss)
			print("  %-8s | %-6s | %s (%s) -> %s (%s) · %s" % [class_id, slot, old_name, stat_line(old["stats"]),
					base["name"], stat_line(base["stats"]), RecipeCatalog.cost_at(recipe, 1)])
		check(made >= 1 and better == made, "%s fabrica %d piezas mejores que las de inicio" % [class_id, better])


func saving() -> void:
	print("-- guardado")
	wipe()
	var server := CityServer.new()
	server.open_save(PATH)
	var tower := TowerState.new()
	tower.complete(1)
	server.set_tower(tower)
	server.craft.clock = func() -> float: return now
	give(server, {"ore_t1": 4, "hide_t1": 3}, 200)
	send(server, {"op": "open", "station": "tailor"})
	send(server, {"op": "craft", "recipe": "forge_bone_dagger"})
	var again := CityServer.new()
	again.open_save(PATH)
	var queue: Array = again.world.player.craft_queue
	check(queue.size() == 1 and queue[0].get("commission", false) and queue[0]["product"]["item"]["maker"] == "Lena",
			"la cola sobrevive a cerrar el juego, con la firma")
	check(not send(again, {"op": "open", "station": "tailor"})["craft"].is_empty(), "y el taller sigue abierto")
