extends Node
## Lámina de todos los efectos desde la cámara del juego, sobre el suelo más cargado, en cuatro rampas.
## CAPTURE_DIR=... godot --path . --fixed-fps 30 ... res://tools/styles/fx_sheet.tscn ; luego fx_sheet.py

const Diorama := preload("res://tools/styles/diorama.gd")
const Scenery := preload("res://tools/styles/scenery.gd")
const RAMPS := ["steel", "berserker", "muro", "knight"]
## Píxel (en 1280x720) donde pisa cada muestra. El orden es el de las etiquetas de fx_sheet.py.
const SPOTS := [
	Vector2(150, 215), Vector2(385, 215), Vector2(600, 215), Vector2(840, 215), Vector2(1095, 420),
	Vector2(150, 440), Vector2(385, 440), Vector2(630, 440), Vector2(870, 440), Vector2(640, 640),
	Vector2(150, 640), Vector2(400, 640), Vector2(870, 640), Vector2(1130, 640), Vector2(760, 545)]

var dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	for ramp: String in RAMPS:
		await _sheet(ramp)
	print("GRABADO láminas de efectos")
	get_tree().quit()


## Punto del suelo que se ve en el píxel de la celda i.
func _cell(i: int) -> Vector3:
	var scale := 720.0 / 9.75
	var spot: Vector2 = SPOTS[i]
	return Scenery.at((spot.x - 640.0) / scale, (spot.y - 408.0) / (scale * sin(deg_to_rad(35.264))))


func _sheet(ramp: String) -> void:
	var view := Diorama.viewport(Vector2i(1280, 720))
	add_child(view)
	var diorama: Node3D = Diorama.new()
	view.add_child(diorama)
	diorama.build(false)
	diorama.female.visible = false
	diorama.hero.visible = false
	diorama.enemy.visible = false
	var cam: Camera3D = diorama.camera(false)
	cam.size = 9.75
	cam.make_current()
	var fx := ArtFx.new()
	diorama.add_child(fx)
	fx.set_process(false)
	var people: Array = []
	for i in 15:
		if i in [4, 6, 9, 12]:  # grietas, onda, mancha y avisos se ven solos
			people.append(null)
			continue
		var c: Fighter = diorama.character("male", {"face": "duro", "beard": "corta"},
				["shoulders", "chest", "legs", "boots", "hands"], true)
		c.position = _cell(i)
		c.rotation.y = deg_to_rad(80.0)
		c.set_process(false)
		c.player.play("ual1/Sword_Idle")
		people.append(c)
	await get_tree().process_frame
	var right := (Scenery.at(1, 0) - Scenery.at(0, 0)).normalized()
	var front := Vector3(right.x, 0, right.z)
	var up := Vector3.UP
	# Efectos de vida corta: se crean y se congelan a media vida, los lentos primero.
	fx.cracks(_cell(4), 1.3)
	fx.blood(_cell(9) + up * 0.9, "blood" if ramp != "knight" else ramp, 1.5)
	fx.aura(people[7], ramp, 2.0)
	fx.vulnerable(people[10], 3.0, "danger" if ramp == "steel" else ramp)
	fx.telegraph_circle(_cell(12) + right * -1.5, 0.75, 1.0, "danger")
	fx.telegraph_cone(_cell(12) + right * -0.1 + front * -0.4, Vector3(1, 0, 0), 1.4, 90.0, 1.0, "danger")
	fx.telegraph_line(_cell(12) + right * 1.2, Vector3(1, 0, 0), 1.5, 0.5, 1.0, "danger")
	fx.advance(0.55)
	fx.shockwave(_cell(6), 1.35, ramp, 0.5)
	fx.advance(0.06)
	fx.dust(_cell(3) + front * 0.4, 1.3)
	fx.advance(0.05)
	fx.slash(_cell(1) + up * 1.0, front, 1.4, 130.0, ramp)
	fx.thrust(_cell(2) + up * 1.05, front, 2.0, ramp)
	fx.impact(_cell(5) + up * 1.15, ramp, 1.4)
	fx.block(_cell(8) + up * 1.1, front, ramp)
	fx.parry(_cell(11) + up * 1.2, front, "gold" if ramp == "steel" else ramp)
	fx.slash(_cell(13) + up * 0.9, front, 1.5, 360.0, ramp, false, 0.0, 0.4)
	fx.impact(_cell(14) + up * 1.1, ramp, 1.0)
	fx.cracks(_cell(14), 0.9)
	fx.dust(_cell(14), 1.0)
	fx.advance(0.09)
	# La estela se graba al final, en su propia reserva, mientras el primero ataca.
	var tail := ArtFx.new()
	diorama.add_child(tail)
	tail.set_process(false)
	var swinger: Fighter = people[0]
	var clip := "ual2/Sword_Regular_A"
	var length: float = swinger.player.get_animation(clip).length
	swinger.player.play(clip)
	swinger.player.pause()
	for i in 10:  # la pose se pone a mano para que la estela sea siempre la misma
		swinger.player.seek(length * (0.22 + i * 0.035), true)
		await get_tree().process_frame
		await get_tree().process_frame
		if i == 0:
			tail.sword_trail(swinger, ramp, 1.0)
		tail.advance(1.0 / 110.0)
	for i in 6:
		await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png("%s/fx_%s.png" % [dir, ramp])
	view.queue_free()
	await get_tree().process_frame
