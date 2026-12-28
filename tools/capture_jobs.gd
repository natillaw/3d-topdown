extends Node
## CAPTURE_DIR=... godot --fixed-fps 60 --path . res://tools/capture_jobs.tscn — encargos, lista (J) y sucesos en la plaza.

var city: Node
var dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	GameClock.test_unix = 3600.0
	city = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = func() -> Dictionary: return InputMessage.new().to_dict()
	add_child(city)
	var server: RefCounted = city.server
	var tower := TowerState.new()
	server.set_tower(tower)
	await _talk("talk_child", "encargo_oferta")
	city._choice = 0
	await _wait(10)
	city._dialog.visible = false
	city._journal.visible = true
	await _shot("lista_entre_manos", Vector2(46.0, 37.0))
	city._journal.visible = false
	tower.town.event = "robbery"
	server.set_tower(tower)
	await _shot("suceso_robo", Vector2(44.5, 37.6))
	server.world.player.position = Vector2(44.5, 37.3) * 32.0
	await _wait(20)
	await _press("suceso_decision")
	city._choice = 1
	await _wait(30)
	await _save("suceso_resuelto")
	for event: String in ["fever", "festival", "refugees"]:
		tower.town.event = event
		server.set_tower(tower)
		var at: Array = TownJobs.event(event)["at"]
		await _shot("suceso_" + event, Vector2(at[0], at[1] + 2.0))
	tower.town.event = ""
	tower.town.events_done = {"festival": "music", "refugees": "open", "fever": "tavern"}
	tower.town.jobs = {"walk": {"at": "offer"}}
	tower.town.choose("wounded", "job:walk", 0, tower)
	server.set_tower(tower)
	server.world.player.position = Vector2(50.5, 55.0) * 32.0
	await _wait(5)
	for y: int in range(54, 45, -1):  # caminar un tramo para que Sorel vaya detrás
		for i in 8:
			server.world.player.position = Vector2(50.5 - (54 - y) * 0.8, y - i / 8.0) * 32.0
			await get_tree().process_frame
	await _wait(30)
	await _save("acompanar")
	await _shot("restos_en_la_plaza", Vector2(43.0, 37.0))
	get_tree().quit()


## Sin dibujar salvo los últimos fotogramas (no hay GPU); necesita --fixed-fps.
func _wait(frames: int) -> void:
	for i in frames:
		RenderingServer.render_loop_enabled = i >= frames - 5
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, shot])


func _shot(shot: String, cell: Vector2) -> void:
	city._dialog.visible = false
	city.server.world.player.position = cell * 32.0
	await _wait(60)
	await _save(shot)


func _press(shot: String) -> void:
	var message := InputMessage.new()
	message.actions = {"interact": true}
	city.scripted_input = func() -> Dictionary: return message.to_dict()
	await _wait(3)
	city.scripted_input = func() -> Dictionary: return InputMessage.new().to_dict()
	await _wait(30)
	await _save(shot)


func _talk(portal_id: String, shot: String) -> void:
	for portal: Dictionary in city.server.layout.portals:
		if portal["id"] == portal_id:
			city.server.world.player.position = (portal["position"] as Vector2) + Vector2(10, 30)
	await _wait(60)
	await _press(shot)
