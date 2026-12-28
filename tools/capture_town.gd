extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_town.tscn — la ciudad antes y después de rescatar a los
## maestros, y el cuadro de diálogo con respuestas.

var city: Node
var dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	GameClock.test_unix = 3600.0
	city = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = func() -> Dictionary: return InputMessage.new().to_dict()
	add_child(city)
	await _shot("antes_herreria", Vector2(22.5, 29.6))
	await _talk("door_blacksmith", "antes_puerta")
	await _shot("antes_plaza", Vector2(42.5, 34.0))
	GameClock.test_unix = GameClock.day_seconds() + 3600.0  # de noche: con las ventanas apagadas se nota
	await _shot("noche_taller_cerrado", Vector2(22.5, 29.6))
	GameClock.test_unix = 3600.0
	var tower := TowerState.new()
	tower.memory.record("spared_captain", 1, ["mercy"])
	tower.complete(1)
	city.server.set_tower(tower)
	await _shot("despues_herreria", Vector2(22.5, 29.6))
	await _talk("door_blacksmith", "dialogo_tres_respuestas")
	city._choice = 0
	await _wait(20)
	await _save("dialogo_contestacion")
	await _talk("talk_child", "dialogo_pip")
	await _talk("talk_gate_guard_a", "dialogo_bram")
	GameClock.test_unix = GameClock.day_seconds() + 3600.0
	await _shot("noche_taller_abierto", Vector2(22.5, 29.6))
	GameClock.test_unix = 3600.0
	tower.set_flag("sub_gate_guard_a")
	tower.set_flag("absent_gate_guard_a")
	city.server.set_tower(tower)
	await _talk("talk_gate_guard_a", "dialogo_rufo")
	tower.town.mind("alchemist").memories.clear()
	tower.town.mind("alchemist").memories.append({"deed": "opened_bridge", "floor": 1, "step": tower.town.step, "born": tower.town.step, "imp": 3, "from": "tailor", "slant": 0})
	tower.town.mind("alchemist").desire = 3
	tower.set_flag("asked_mira_relic")
	tower.set_flag("asked_blacksmith_gift")
	await _talk("door_alchemist", "dialogo_rumor")
	get_tree().quit()


## Sin dibujar salvo los últimos fotogramas: aquí no hay GPU y va varias veces más rápido (necesita --fixed-fps).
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


func _talk(portal_id: String, shot: String) -> void:
	for portal: Dictionary in city.server.layout.portals:
		if portal["id"] == portal_id:
			city.server.world.player.position = (portal["position"] as Vector2) + Vector2(10, 30)
	city.scripted_input = func() -> Dictionary: return InputMessage.new().to_dict()
	await _wait(60)
	var message := InputMessage.new()
	message.actions = {"interact": true}
	city.scripted_input = func() -> Dictionary: return message.to_dict()
	await _wait(3)
	city.scripted_input = func() -> Dictionary: return InputMessage.new().to_dict()
	await _wait(30)
	await _save(shot)
