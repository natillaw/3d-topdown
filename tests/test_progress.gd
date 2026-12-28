extends SceneTree
## godot --headless --path . -s res://tests/test_progress.gd
## Guardado, inventario y equipo. Usa solo user://test_progress.json: nunca la partida real.

const CityServer := preload("res://net/city_server.gd")
const GearLook := preload("res://client/gear_look.gd")
const PATH := "user://test_progress.json"

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func wipe() -> void:
	for extra: String in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(PATH + extra):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH + extra))


func write(text: String) -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func item(id: String, rarity := "common") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = id.hash()
	return ItemGen.roll_item(rng, 1, rarity, "", "", id)


func ids(list: Array) -> Array:
	return list.map(func(p: Dictionary) -> String: return p["id"])


## Manda una orden al servidor de la ciudad como lo haría el cliente.
func send(server: RefCounted, order: Variant) -> Dictionary:
	var message := InputMessage.new()
	message.actions = {"inventory": order}
	return server.tick(message.to_dict())


func denied(state: Dictionary) -> String:
	for event: Dictionary in state["events"]:
		if event["t"] == "inventory_denied":
			return event["reason"]
	return ""


func server(class_id := "warrior") -> RefCounted:
	var out := CityServer.new()
	if class_id != "warrior":
		out.world.player.switch_class(class_id)
	out.open_save(PATH)
	return out


## Deja un personaje nuevo con sus piezas de inicio en la mochila, en el orden del dato, y nada puesto.
func bare(city: RefCounted) -> void:
	var player: PlayerSim = city.world.player
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProgressStore.STARTER))
	var pieces: Array = player.equipment.values() + player.bag
	player.bag = []
	for id: String in table[player.class_id]:
		player.bag.append(pieces.filter(func(p: Dictionary) -> bool: return p["id"] == id)[0])
	player.equipment.clear()
	player._refresh_gear()
	city.inventory.take_events()


func _initialize() -> void:
	GameClock.test_unix = 3600.0
	wipe()
	_test_new_character()
	_test_orders()
	_test_save()
	_test_broken()
	_test_tower()
	_test_extra_fields()
	_test_level()
	_test_looks()
	_test_screen.call_deferred()


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	root.push_input(event)


func click(at: Vector2, button := MOUSE_BUTTON_LEFT, double := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = button
		event.double_click = double and pressed
		event.pressed = pressed
		root.push_input(event, true)


func frames(count := 4) -> void:
	for i in count:
		await physics_frame
		await process_frame


func _shows(character: LowpolyCharacter, mesh: String) -> bool:
	return character.meshes.any(func(m: MeshInstance3D) -> bool: return String(m.name) == mesh and m.visible)


## La pantalla de verdad en la ciudad: teclas y clics llegan al servidor y el héroe se viste.
func _test_screen() -> void:
	wipe()
	var city: Node = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.save_path = PATH
	root.size = Vector2i(1280, 720)
	root.add_child(city)
	current_scene = city
	await frames()
	check(_garments(city.hero) > 0 and not city.inventory.visible, "el héroe nuevo va vestido")
	bare(city.server)
	await frames()
	check(city.hero.gear.is_empty(), "y sin nada va en ropa interior")
	key(KEY_I)
	await frames()
	check(city.inventory.visible, "I abre la mochila")
	click(city.inventory.cell_at(2).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await frames()
	check(city.server.world.player.equipment.has("chest"), "clic derecho equipa")
	check(_garments(city.hero) > 0, "y el héroe lo lleva puesto")
	click(city.inventory.cell_at(1).get_global_rect().get_center(), MOUSE_BUTTON_LEFT, true)
	await frames()
	check(city.server.world.player.equipment.has("head"), "doble clic equipa")
	click(city.inventory.slot_cell("chest").get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await frames()
	check(not city.server.world.player.equipment.has("chest") and not city.hero.gear.has("chest"), "clic derecho en la ranura lo quita")
	key(KEY_ESCAPE)
	await frames()
	check(not city.inventory.visible and current_scene == city, "Esc cierra la mochila sin salir de la ciudad")
	var again := server()
	check(again.world.player.equipment.has("head"), "lo hecho en la pantalla queda guardado")
	city.queue_free()
	await frames()
	wipe()
	quit(1 if failures else 0)


func _test_new_character() -> void:
	var city := server()
	var player: PlayerSim = city.world.player
	check(player.equipment.size() == 6 and player.bag.is_empty(), "personaje nuevo: con las piezas y el arma de inicio puestas")
	check(FileAccess.file_exists(PATH) and not FileAccess.file_exists(PATH + ".tmp"), "se guarda al entrar, sin dejar el temporal")
	for class_id: String in ["warrior", "rogue", "mage", "archer"]:
		wipe()
		var other := PlayerSim.new(null, class_id)
		ProgressStore.load_into(other, PATH)
		check(other.equipment.has("weapon") and other.equipment.values().all(func(p: Dictionary) -> bool: return ItemCatalog.can_equip_base(p["id"], class_id)),
				"las piezas de inicio de %s le valen" % class_id)
	check(not CityServer.new().inventory.snapshot().is_empty() and CityServer.new().save_path.is_empty(), "sin abrir partida no se guarda nada")


func _test_orders() -> void:
	wipe()
	var city := server()
	bare(city)
	var player: PlayerSim = city.world.player
	var armor: float = player.stats.get_stat(&"armor")
	var state := send(city, {"op": "equip", "index": 2, "id": "leather_vest"})
	check(denied(state) == "" and player.equipment.has("chest") and player.bag.size() == 5, "ponerse el jubón")
	check(player.stats.get_stat(&"armor") > armor and state["inventory"]["stats"]["armor"] == player.stats.get_stat(&"armor"),
			"las estadísticas suben y llegan en el estado")
	check(state["inventory"]["equipment"]["chest"]["id"] == "leather_vest", "el equipo llega en el estado")
	check(bytes_to_var(var_to_bytes(state)) is Dictionary, "el estado se puede enviar por red")

	# Órdenes inválidas: nada cambia.
	var before := var_to_str(player.export_state())
	for order: Variant in [{"op": "equip", "index": 40, "id": "iron_sword"}, {"op": "equip", "index": -1, "id": "iron_sword"},
			{"op": "equip", "index": 0.5, "id": "iron_sword"}, {"op": "equip", "index": "0", "id": "iron_sword"},
			{"op": "equip", "index": 0, "id": "oak_staff"}, {"op": "equip", "index": 0}, {"op": "drop", "index": 99, "id": "x"},
			{"op": "sell", "index": [], "id": "x"}, {"op": "unequip", "slot": "nada"}, {"op": "unequip", "slot": 3},
			{"op": "regalar", "index": 0, "id": "iron_sword"}, {"op": 7}, "equip", 5, {}]:
		state = send(city, order)
		check(denied(state) != "", "se rechaza %s" % [order])
	check(var_to_str(player.export_state()) == before, "ninguna orden inválida cambia nada")

	player.add_item(item("oak_staff"))
	state = send(city, {"op": "equip", "index": player.bag.size() - 1, "id": "oak_staff"})
	check(denied(state) == "class" and not player.equipment.has("weapon"), "un guerrero no se pone el bastón de mago")
	check(not state["inventory"]["bag"][player.bag.size() - 1]["usable"], "y el estado lo marca como no usable")

	state = send(city, {"op": "unequip", "slot": "chest"})
	check(denied(state) == "" and player.equipment.is_empty() and ids(player.bag).has("leather_vest"), "quitarse el jubón")
	check(player.stats.get_stat(&"armor") == armor, "las estadísticas vuelven")

	send(city, {"op": "equip", "index": player.bag.size() - 1, "id": "leather_vest"})
	while player.bag.size() < ItemCatalog.bag_size():
		player.add_item(item("worn_boots"))
	state = send(city, {"op": "unequip", "slot": "chest"})
	check(denied(state) == "full" and player.equipment.has("chest") and player.bag.size() == 40, "con la mochila llena no se quita")
	check(not player.add_item(item("worn_boots")) and player.bag.size() == 40, "ni entra nada más")
	var boots := ids(player.bag).find("worn_boots")
	state = send(city, {"op": "equip", "index": boots, "id": "worn_boots"})
	check(denied(state) == "" and player.bag.size() == 39 and player.equipment.has("feet"), "pero sí se puede poner algo")

	var gold: int = player.gold
	state = send(city, {"op": "sell", "index": 0, "id": player.bag[0]["id"]})
	check(denied(state) == "" and player.gold > gold and state["inventory"]["gold"] == player.gold, "vender en la ciudad da oro")
	var count: int = player.bag.size()
	send(city, {"op": "drop", "index": 0, "id": player.bag[0]["id"]})
	check(player.bag.size() == count - 1, "tirar quita el objeto")


func _test_save() -> void:
	wipe()
	var city := server()
	bare(city)
	send(city, {"op": "equip", "index": 2, "id": "leather_vest"})
	city.world.player.add_gold(77)
	city.world.player.add_material("ore_t1", 4)
	city.world.player.grant_xp(3000)
	city.save()
	var again := server()
	var player: PlayerSim = again.world.player
	check(player.equipment.has("chest") and player.bag.size() == 5, "al volver sigue el equipo y la mochila")
	check(player.gold == 77 and player.material_count("ore_t1") == 4, "y el oro y los materiales")
	check(player.level == 2 and player.xp == 600, "y el nivel y la XP (%d, %d)" % [player.level, player.xp])
	check(var_to_str(again.inventory.snapshot()["stats"]) == var_to_str(city.inventory.snapshot()["stats"]), "con las mismas estadísticas")
	check(player.position.is_equal_approx(again.layout.player_spawn), "empieza en la puerta")

	wipe()
	var mage := server("mage")
	bare(mage)
	send(mage, {"op": "equip", "index": 2, "id": "padded_robe"})
	var back := PlayerSim.new()
	ProgressStore.load_into(back, PATH)
	check(back.class_id == "mage" and back.equipment.has("chest"), "se conserva la clase y su equipo")
	check(InventoryApi.saved_equipment(PATH).get("mage", {}).has("chest"), "la arena lee el equipo sin cargar la partida")

	var pvp := PlayerSim.new()
	ProgressStore.load_into(pvp, PATH)
	pvp.enter_rules("pvp")
	ProgressStore.save_from(pvp, PATH)
	check(ProgressStore.read(PATH)["progress"]["mage"]["equipment"].has("chest"), "guardar en PvP no pisa la aventura")


func _test_broken() -> void:
	for text: String in ["{ esto no es json", "[1, 2]", "", "{\"version\": 99, \"state\": {}}", "{\"version\": 1, \"state\": 3}",
			"{\"version\": 1, \"state\": {\"progress\": 5}}"]:
		wipe()
		write(text)
		var player := PlayerSim.new()
		ProgressStore.load_into(player, PATH)
		check(player.level == 1 and player.equipment.size() == 6 and FileAccess.get_file_as_string(PATH + ".bak") == text,
				"archivo roto (%s): se aparta como .bak y se empieza de cero" % text.left(24))
	wipe()
	write("{ roto")
	ProgressStore.save_tower(TowerState.new(), PATH)
	check(FileAccess.get_file_as_string(PATH + ".bak") == "{ roto", "guardar tampoco pisa un archivo roto sin apartarlo")
	wipe()
	write(JSON.stringify({"version": 1, "state": {"class_id": "warrior", "bag": [item("worn_boots"), {"id": "nada"}, 4],
			"progress": {"warrior": {"level": "x", "xp": [], "equipment": {"chest": 9, "feet": item("worn_boots")}, "loadout": 2}, "mage": 3}}}))
	var odd := PlayerSim.new()
	ProgressStore.load_into(odd, PATH)
	check(odd.level == 1 and odd.bag.size() == 1 and odd.equipment.keys() == ["feet"], "lo que está mal se descarta y lo bueno se queda")


func _test_tower() -> void:
	wipe()
	check(ProgressStore.load_tower(PATH).completed_count() == 0, "sin partida, torre nueva")
	var tower := TowerState.new()
	tower.complete(1)
	tower.visit(2)
	tower.set_flag("rask_defeated")
	tower.memory = WorldMemory.from_dict({"deeds": [{"id": "freed_prisoner", "floor": 1, "tags": ["mercy"]}]})
	ProgressStore.save_tower(tower, PATH)
	var city := server()  # la torre existe antes que el jugador: es un personaje nuevo
	check(city.world.player.equipment.size() == 6, "guardar la torre primero no quita las piezas de inicio")
	city.world.player.add_gold(5)
	city.save()
	var back := ProgressStore.load_tower(PATH)
	check(back.is_completed(1) and back.visits(2) == 1 and back.has_flag("rask_defeated"), "guardar al jugador no pisa la torre")
	check(var_to_str(back.memory.to_dict()) == var_to_str(tower.memory.to_dict()), "la memoria de actos se conserva")
	ProgressStore.save_tower(back, PATH)
	check(ProgressStore.read(PATH)["gold"] == 5, "guardar la torre no pisa al jugador")


func _test_extra_fields() -> void:
	wipe()
	var city := server()
	var player: PlayerSim = city.world.player
	var blade := item("iron_sword", "epic")
	blade["maker"] = "Brida"
	blade["history"] = ["Venció al capitán del Cuervo"]
	player.bag.clear()
	player.add_item(blade)
	city.save()
	var again := server()
	var view: Dictionary = again.inventory.snapshot()["bag"][0]
	check(view["maker"] == "Brida" and view["history"] == ["Venció al capitán del Cuervo"], "maker e history se guardan y llegan al cliente")
	check(view["effects"].size() == 2 and view["effects"][0]["text"].ends_with("."), "los efectos llegan como frases")
	send(again, {"op": "equip", "index": 0, "id": "iron_sword"})
	check(again.world.player.equipment["weapon"]["maker"] == "Brida", "y siguen al ponérselo")
	blade["maker"] = 4
	blade["history"] = "mal"
	city.save()
	var odd := server()
	check(odd.world.player.bag[0]["history"] == [] and not odd.world.player.bag[0].has("maker"), "campos extra raros no rompen nada")


func _test_level() -> void:
	wipe()
	var city := server()
	city.world.player.grant_xp(2400)
	var state := send(city, null)
	check(state["events"].any(func(e: Dictionary) -> bool: return e["t"] == "level_up" and e["level"] == 2), "avisa al subir de nivel")
	check(state["inventory"]["level"] == 2 and state["inventory"]["xp_next"] == Progression.xp_to_next(2), "nivel y XP en el estado")
	check(send(city, null)["events"].is_empty(), "y avisa una sola vez")


func _test_looks() -> void:
	var missing: Array = []
	for entry: Dictionary in ItemCatalog.items():
		var seen := 0
		for material: String in GearLook.data()["items"]:
			seen += int(entry["id"] in GearLook.data()["items"][material])
		if seen != int(GearLook.data()["slots"].has(entry["slot"]) or entry["slot"] == "back"):  # la capa también se ve
			missing.append(entry["id"])
	check(missing.is_empty(), "cada objeto que se ve tiene un material y solo uno: %s" % [missing])
	var worn := GearLook.pieces({"chest": {"id": "plate_cuirass"}, "feet": {"id": "iron_boots"}, "ring": {"id": "copper_ring"}})
	check(worn.keys() == ["chest", "hands", "boots"], "el peto de hierro trae guanteletes y el anillo no se ve: %s" % [worn.keys()])
	check(GearLook.pieces({"chest": {"id": "padded_robe"}}).keys() == ["chest"], "la túnica no trae guantes")

	var character := LowpolyCharacter.new()
	root.add_child(character)
	character.build()
	GearLook.dress(character, {"chest": {"id": "padded_robe", "rarity": "epic"}})
	check(character.gear.is_empty() and _garments(character) > 4, "la túnica es ropa propia, no las placas")
	GearLook.dress(character, {})
	check(character.gear.is_empty() and _garments(character) == 0, "y sin nada va en ropa interior")
	GearLook.dress(character, {"chest": {"id": "plate_cuirass"}})
	check(character.gear == {"chest": "knight", "hands": "knight"}, "las placas sí son las piezas 3D")

	var heads: Array = []
	for entry: Dictionary in ItemCatalog.items():
		if entry["slot"] == "head" and GearLook.headwear_of(entry["id"]).is_empty() and not GearLook.material_of(entry["id"]) in ["iron", "bronze"]:
			heads.append(entry["id"])
	check(heads.is_empty(), "solo los de metal son yelmo: %s" % [heads])
	for sex: String in ["male", "female"]:
		var bare_head := LowpolyCharacter.new()
		bare_head.sex = sex
		bare_head.hair = "largo"
		root.add_child(bare_head)
		bare_head.build()
		for id: String in ["cloth_hood", "leather_cap", "celestial_hat"]:
			GearLook.dress(bare_head, {"head": {"id": id, "rarity": "rare"}})
			check(not bare_head.gear.has("head") and _shows(bare_head, "Face_joven"), "%s deja la cara a la vista (%s)" % [id, sex])
		GearLook.dress(bare_head, {"head": {"id": "iron_barbuta"}})
		check(bare_head.gear.has("head") and not _shows(bare_head, "Face_joven"), "el yelmo de metal la tapa")
		bare_head.free()


func _garments(character: LowpolyCharacter) -> int:
	return character.skeleton.get_children().filter(func(n: Node) -> bool: return n.has_meta(Garments.GROUP) and not n.is_queued_for_deletion()).size()
