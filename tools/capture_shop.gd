extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_shop.tscn — la tienda: comprar, vender y la rebaja. No toca
## ninguna partida.

var city: Node
var dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	OS.set_environment("PIXELCOMBAT_CHARACTER", "user://capture_character.json")
	GameClock.test_unix = 3600.0
	city = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = func() -> Dictionary: return InputMessage.new().to_dict()
	add_child(city)
	var player: PlayerSim = city.server.world.player
	player.add_gold(62)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	player.add_item(ItemGen.roll_item(rng, 1, "common", "", "", "militia_mace"))
	player.add_item(ItemGen.roll_item(rng, 1, "rare", "", "", "militia_mace"))
	city.server.tower.town.mind("merchant").opinion[NpcMind.AFFECTION] = 6
	for portal: Dictionary in city.server.layout.portals:
		if portal["id"] == "door_store":
			player.position = (portal["position"] as Vector2) + Vector2(4, 12)
	await _wait(60)
	await _save("tienda_puerta")
	city.toggle_workshop()
	await _wait(20)
	await _save("tienda")
	city._shop_orders.append({"op": "buy", "id": "health_potion"})
	await _wait(10)
	await _save("tienda_comprado")
	get_tree().quit()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, shot])
