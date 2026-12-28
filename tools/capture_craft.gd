extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_craft.tscn — los talleres: la herrería, un encargo, la cola y
## la celebración de una pieza rara. No toca ninguna partida.

var city: Node
var dir := OS.get_environment("CAPTURE_DIR")
var now := 1000.0


func _ready() -> void:
	OS.set_environment("PIXELCOMBAT_CHARACTER", "user://capture_character.json")
	GameClock.test_unix = 3600.0
	city = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = func() -> Dictionary: return InputMessage.new().to_dict()
	add_child(city)
	var tower := TowerState.new()
	tower.complete(1)
	city.server.set_tower(tower)
	city.server.craft.clock = func() -> float: return now
	city.server.craft.author = "Nadia"
	var player: PlayerSim = city.server.world.player
	for id: String in {"ore_t1": 17, "wood_t1": 10, "herb_t1": 11, "hide_t1": 23}:
		player.add_material(id, {"ore_t1": 17, "wood_t1": 10, "herb_t1": 11, "hide_t1": 23}[id])
	player.add_gold(140)
	for portal: Dictionary in city.server.layout.portals:
		if portal["id"] == "door_blacksmith":
			player.position = (portal["position"] as Vector2) + Vector2(4, 12)
	await _wait(60)
	await _save("puerta")
	city.toggle_workshop()
	await _wait(20)
	city.workshop.choose("forge_militia_mace")
	await _wait(10)
	await _save("herreria")
	var trainer: Dictionary = RecipeCatalog.recipes_for("blacksmith").filter(func(r: Dictionary) -> bool: return r.get("learn", "") == "trainer")[0]
	city.workshop.choose(trainer["id"])
	await _wait(5)
	await _save("bloqueada")
	_order({"op": "craft", "recipe": "forge_militia_mace"})
	await _wait(10)
	_order({"op": "craft", "recipe": "forge_barbarian_helm"})
	await _wait(10)
	now += 25.0
	city.workshop.choose("forge_militia_mace")
	await _wait(10)
	await _save("cola")
	now += 3600.0
	await _wait(10)
	await _save("cola_lista")
	# Una rara, para ver la celebración.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	player.craft_queue[0]["product"] = {"item": ItemGen.roll_item(rng, 1, "rare", "", "", "militia_mace")}
	_order({"op": "collect"})
	await _wait(55)
	await _save("celebracion")
	await _wait(200)
	_order({"op": "close"})
	await _wait(10)
	_order({"op": "open", "station": "tailor"})
	await _wait(10)
	city.workshop.choose("forge_bone_dagger")
	await _wait(10)
	await _save("encargo")
	get_tree().quit()


func _order(command: Dictionary) -> void:
	city._craft_orders.append(command)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, shot])
