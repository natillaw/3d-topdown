extends Node
## CAPTURE_DIR=... godot --fixed-fps 60 --path . res://tools/capture_jobs.tscn — fiesta, refugiados, fiebre, ropa, rumor y vuelta andando.

var city: Node
var dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	GameClock.test_unix = 3600.0
	city = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = func() -> Dictionary: return InputMessage.new().to_dict()
	add_child(city)
	var server: RefCounted = city.server
	var tower := TowerState.new()
	tower.set_flag("artisans_rescued")
	server.set_tower(tower)
	for night: bool in [false, true]:
		GameClock.test_unix = 3600.0 + (GameClock.day_seconds() if night else 0.0)
		var tag := "noche" if night else "dia"
		for event: String in ["festival", "refugees", "fever"]:
			tower.town.event = event
			server.set_tower(tower)
			var at: Array = TownJobs.event(event)["at"]
			await _shot("%s_%s" % [event, tag], Vector2(at[0] + 0.5, at[1] + 2.8))
	GameClock.test_unix = 3600.0
	tower.town.event = ""
	server.set_tower(tower)
	await _shot("ropa_plaza", Vector2(42.5, 30.0))
	await _shot("ropa_talleres", Vector2(34.0, 30.0))
	await _shot("ropa_mercado", Vector2(36.0, 30.0))
	await _shot("ropa_puerta", Vector2(42.5, 19.0))
	await _rumor()
	await _walk_back()
	get_tree().quit()


## Un rumor de verdad en el diálogo: alguien cuenta lo que le ha contado otro.
func _rumor() -> void:
	for deed: String in TownMind.data()["deeds"]:
		var tower := TowerState.new()
		var memory := {"deed": deed, "floor": 2, "step": 0, "born": 0, "imp": 2, "from": "gate_guard_a", "slant": 0}
		tower.town.mind("tavern").memories.append(memory.duplicate())
		tower.town.mind("tavern").last_talk = 0
		if tower.town.talk("tavern", tower)["line"] != TownMind.rumor_line("tavern", memory):
			continue
		tower = TowerState.new()
		tower.town.mind("tavern").memories.append(memory)
		tower.town.mind("tavern").last_talk = 0
		city.server.set_tower(tower)
		await _talk("door_tavern", "dialogo_rumor")
		return
	push_error("No hay rumor que enseñar")


func _walk_back() -> void:
	city._dialog.visible = false
	var server: RefCounted = city.server
	var tower := TowerState.new()
	tower.town.jobs = {"walk": {"at": "offer"}}
	tower.town.choose("wounded", "job:walk", 0, tower)
	server.set_tower(tower)
	server.world.player.position = Vector2(50.5, 55.0) * 32.0
	await _wait(5)
	for y: int in range(54, 45, -1):
		for i in 8:
			server.world.player.position = Vector2(50.5 - (54 - y) * 0.8, y - i / 8.0) * 32.0
			await get_tree().process_frame
	await _wait(30)
	await _save("acompanar")
	tower.town.jobs = {}
	server.set_tower(tower)
	await _wait(70)
	await _save("vuelve_andando")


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
