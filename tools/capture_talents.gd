extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_talents.tscn — subida de nivel, aviso y pantalla de
## talentos. No toca ninguna partida.

var city: Node
var dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	OS.set_environment("PIXELCOMBAT_CHARACTER", "user://capture_character.json")
	GameClock.test_unix = 3600.0
	city = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = func() -> Dictionary: return InputMessage.new().to_dict()
	add_child(city)
	var player: PlayerSim = city.server.world.player
	await _wait(60)
	player.grant_xp(player.xp_to_next())
	await _wait(30)
	await _save("nivel")
	await _wait(200)
	await _save("nivel_aviso")
	city.level_ui.toggle()
	await _wait(10)
	await _save("talentos")
	city.level_ui.panel.choose(1)
	await _wait(10)
	player.set_level(6)
	await _wait(10)
	await _save("talentos_seis")
	get_tree().quit()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, shot])
