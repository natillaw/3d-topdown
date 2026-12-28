extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_inventory.tscn — pantalla de inventario (vacía, llena,
## comparando; guerrero y mago) y el héroe en la ciudad y la arena antes y después de equiparse.
## Usa su propia partida (user://capture_progress.json): nunca la real.

const PATH := "user://capture_progress.json"
const CROP := Vector2i(240, 260)

var dir := OS.get_environment("CAPTURE_DIR")
var _sheet: Array = []  # recortes del héroe, en filas


func _ready() -> void:
	GameClock.test_unix = 3600.0
	for sex: String in ["male", "female"]:
		for class_id: String in ["warrior", "mage"]:
			await _city(sex, class_id)
	_save_sheet()
	await _arena()
	get_tree().quit()


func _look(sex: String) -> Dictionary:
	var look := CharacterSave.DEFAULT.duplicate(true)
	look.merge({"sex": sex, "name": "Aldana" if sex == "female" else "Bruno", "hair": "coleta" if sex == "female" else "corto"}, true)
	return look


func _idle(_fighter: Variant = null) -> Dictionary:
	return InputMessage.new().to_dict()


func _city(sex: String, class_id: String) -> void:
	_wipe()
	if class_id != "warrior":
		var fresh := PlayerSim.new()
		fresh.switch_class(class_id)
		ProgressStore.load_into(fresh, "user://capture_none.json")
		ProgressStore.save_from(fresh, PATH)
	var city: Node = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = _idle
	city.save_path = PATH
	city.look = _look(sex)
	add_child(city)
	city.server.world.player.position = Vector2(40.0, 37.0) * 32.0
	var player: PlayerSim = city.server.world.player
	for npc: Dictionary in city._npcs:
		npc["node"].visible = false  # que ningún habitante tape al héroe
		if npc.has("label"):
			npc["label"].visible = false
	city._npcs = []
	var name := "%s_%s" % [class_id, sex]
	# Se quita lo de inicio para enseñar el antes y el después.
	var pieces: Array = player.equipment.values()
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProgressStore.STARTER))
	for id: String in table[player.class_id]:
		player.bag.append(pieces.filter(func(p: Dictionary) -> bool: return p["id"] == id)[0])
	player.equipment.clear()
	player._refresh_gear()
	await _wait(40)
	await _hero_shot(city)
	# Personaje nuevo: las piezas de inicio en la mochila, comparando el peto con nada puesto.
	city.inventory.visible = true
	await _wait(4)
	city.inventory.select(city.inventory.cell_at(2))
	await _shot(name + "_inicio")
	for i in [4, 3, 2, 1, 0]:  # de atrás adelante: los índices de delante no se mueven
		city._orders.append({"op": "equip", "index": i, "id": player.bag[i]["id"]})
		await _wait(6)
	city.inventory.visible = false
	await _wait(20)
	await _hero_shot(city)
	_fill(player, class_id)
	city.inventory.visible = true
	await _wait(6)
	var wanted := "plate_cuirass" if class_id == "warrior" else "silk_robe"
	for i in player.bag.size():
		if player.bag[i]["id"] == wanted:
			city.inventory.select(city.inventory.cell_at(i))
			break
	await _shot(name + "_llena_compara")
	if sex == "male":
		city.inventory.select(city.inventory.slot_cell("chest"))
		await _shot(name + "_puesto")
	for slot: String in ["head", "shoulders", "chest", "legs", "feet"]:
		for i in player.bag.size():
			if ItemCatalog.item(player.bag[i]["id"])["slot"] == slot and player.bag[i]["rarity"] != "common" \
					and ItemCatalog.can_equip_base(player.bag[i]["id"], class_id):
				city._orders.append({"op": "equip", "index": i, "id": player.bag[i]["id"]})
				await _wait(6)
				break
	await _shot(name + "_mejor_equipo")
	if sex == "male":
		# Una pieza peor que la puesta (rojo) y otra de otra clase.
		for wish: String in ["leather_vest" if class_id == "warrior" else "padded_robe", ""]:
			for i in player.bag.size():
				var id: String = player.bag[i]["id"]
				if id == wish or (wish.is_empty() and not ItemCatalog.can_equip_base(id, class_id)):
					city.inventory.select(city.inventory.cell_at(i))
					break
			await _shot(name + ("_otra_clase" if wish.is_empty() else "_peor"))
	city.inventory.visible = false
	await _wait(20)
	await _hero_shot(city)
	if sex == "male" and class_id == "warrior":
		await _shot("hud_ciudad")
		player.grant_xp(player.xp_to_next())
		await _wait(30)
		await _shot("sube_nivel")
		city.server.save()
		player.bag.clear()
		player.equipment.clear()
		player._refresh_gear()
		city.inventory.visible = true
		await _wait(8)
		city.inventory.select(city.inventory.cell_at(0))
		await _shot("mochila_vacia")
	city.save_path = ""
	city.server.save_path = ""
	city.queue_free()
	await _wait(3)


## Mochila llena de piezas variadas, fijas.
func _fill(player: PlayerSim, class_id: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var warrior := class_id == "warrior"
	var picks: Array = ([["plain_tunic", "common"], ["great_sword", "rare"], ["oak_staff", "uncommon"], ["plate_cuirass", "epic"],
			["iron_barbuta", "uncommon"], ["plate_pauldrons", "rare"], ["plate_greaves", "epic"], ["iron_boots", "uncommon"],
			["wooden_shield", "common"], ["traveler_cloak", "rare"], ["chitin_vest", "uncommon"], ["line_warrior_head", "rare"]]
			if warrior else [["plain_tunic", "common"], ["birch_staff", "rare"], ["iron_barbuta", "uncommon"], ["silk_robe", "epic"],
			["moon_hat", "uncommon"], ["scholar_epaulets", "rare"], ["scholar_trousers", "epic"], ["court_shoes", "uncommon"],
			["spell_tome", "common"], ["scholar_mantle", "rare"], ["study_cardigan", "uncommon"], ["hazel_wand", "rare"]])
	player.bag.clear()
	for pick: Array in picks:
		var piece := ItemGen.roll_item(rng, 1, pick[1], "", "", pick[0])
		if pick[0] in ["plate_cuirass", "silk_robe"]:
			piece["maker"] = "Brida, la herrera" if warrior else "Ilsa, la sastra"
			piece["history"] = ["Forjado para quien cruzó el puente roto" if warrior else "Tejida con seda del bosque"]
		player.add_item(piece)
	var others := ItemCatalog.items_for("ring") + ItemCatalog.items_for("weapon") + ItemCatalog.items_for("chest") + ItemCatalog.items_for("feet")
	var i := 0
	while player.bag.size() < ItemCatalog.bag_size():
		player.add_item(ItemGen.roll_item(rng, 1, ["common", "uncommon", "rare"][i % 3], "", "", others[(i * 7) % others.size()]["id"]))
		i += 1
	player.add_gold(1234)
	for id: String in ["ore_t1", "tin_t1", "ore_t2"]:
		player.add_material(id, 3 + player.materials.size() * 4)
	player.grant_xp(900)


func _arena() -> void:
	for sex_class: String in ["warrior"]:
		var player := PlayerSim.new()
		for id: String in ["plate_cuirass", "plate_greaves", "iron_boots", "iron_barbuta", "plate_pauldrons"]:
			var rng := RandomNumberGenerator.new()
			player.add_item(ItemGen.roll_item(rng, 1, "rare", "", "", id))
			player.equip_from_bag(player.bag.size() - 1)
		_wipe()
		ProgressStore.save_from(player, PATH)
		var arena: Node = (load("res://client/arena.tscn") as PackedScene).instantiate()
		arena.scripted_input = _idle
		arena.save_path = PATH
		add_child(arena)
		await _wait(60)
		await _shot("arena_" + sex_class)
		arena.queue_free()


func _wipe() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


## Sin GPU, dibujar es lo caro: solo se dibujan los últimos cuadros de cada espera (necesita --fixed-fps).
func _wait(frames: int) -> void:
	for i in frames:
		RenderingServer.render_loop_enabled = i >= frames - 3
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true


func _image() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _shot(name: String) -> void:
	await _wait(8)
	(await _image()).save_png("%s/%s.png" % [dir, name])


## El héroe recortado, de frente a la cámara.
func _hero_shot(city: Node) -> void:
	city.hero.rotation.y = city.CAM_YAW
	await _wait(8)
	var image := await _image()
	var scale := image.get_height() / 720.0
	var center: Vector2 = city.camera.unproject_position(city.hero.global_position + Vector3.UP * 0.9) * scale
	var crop := image.get_region(Rect2i(Vector2i(center) - Vector2i(70, 90), Vector2i(140, 170)))
	crop.resize(CROP.x * 1, CROP.x * 170 / 140, Image.INTERPOLATE_LANCZOS)
	_sheet.append(crop)


## Filas: guerrero y mago, hombre y mujer. Columnas: sin nada, piezas de inicio, mejor equipo.
func _save_sheet() -> void:
	var cell: Vector2i = _sheet[0].get_size()
	var sheet := Image.create(cell.x * 3, cell.y * (_sheet.size() / 3), false, _sheet[0].get_format())
	for i in _sheet.size():
		sheet.blit_rect(_sheet[i], Rect2i(Vector2i.ZERO, cell), Vector2i(i % 3 * cell.x, i / 3 * cell.y))
	sheet.save_png(dir + "/ciudad_antes_despues.png")
