extends "res://tools/capture_arena.gd"
## CAPTURE_DIR=... godot --path . --fixed-fps 60 --position 12000,12000 res://tools/capture_mage.tscn -- nombres...
## Cuadros seguidos de cada hechizo en la arena real, a tamaño de juego. "clip" guarda además cuadros sueltos
## (clip_0000.png...) a 15 por segundo para montar la animación. CLOSE=1 acerca la cámara.

const KA := {"S1": "rime_nova", "S2": "arcane_vortex", "S3": "sky_meteor"}
const KB := {"S1": "ice_wall", "S2": "arcane_shield", "S3": "chain_lightning"}
const SHOT := Vector2i(460, 360)


func _ready() -> void:
	# cursor: fracción del camino al rival donde apunta (1 = sobre él); side: desvío lateral en px.
	plays = {
		"dardos": {"dist": 190.0, "press": {4: "basic", 26: "basic", 48: "basic"}, "shots": [8, 4, 20]},
		"rayo": {"dist": 200.0, "orbs": 3, "hold": [[4, 60, "m2"]], "shots": [4, 4, 20]},
		"rayo_0": {"dist": 200.0, "orbs": 0, "hold": [[4, 60, "m2"]], "shots": [40, 3, 10]},
		"rayo_1": {"dist": 200.0, "orbs": 1, "hold": [[4, 60, "m2"]], "shots": [40, 3, 10]},
		"rayo_2": {"dist": 200.0, "orbs": 2, "hold": [[4, 60, "m2"]], "shots": [40, 3, 10]},
		"rayo_3": {"dist": 200.0, "orbs": 3, "hold": [[4, 60, "m2"]], "shots": [40, 3, 10]},
		"nova": {"dist": 48.0, "press": {4: "s1"}, "shots": [6, 3, 20]},
		"nova_lejos": {"dist": 92.0, "press": {4: "s1"}, "shots": [10, 3, 15]},
		"muro": {"dist": 230.0, "kit": KB, "cursor": 0.55, "press": {4: "s1"}, "shots": [6, 9, 20]},
		# Al alcance de las púas: a un paso por delante y con el rival en plena línea.
		"muro_golpe": {"dist": 190.0, "kit": KB, "cursor": 0.86, "press": {4: "s1"}, "shots": [6, 3, 15]},
		"muro_encima": {"dist": 190.0, "kit": KB, "cursor": 1.0, "press": {4: "s1"}, "shots": [6, 3, 15]},
		"vortice_meteoro": {"dist": 180.0, "press": {4: "s2", 44: "s3"}, "shots": [44, 5, 25]},
		"vm_golpe": {"dist": 180.0, "press": {4: "s2", 44: "s3"}, "shots": [116, 1, 15]},
		# A cuadro seguido: el arranque de la cadena sobre un abierto y el destello del Meteoro.
		"cadena_seguida": {"dist": 180.0, "kit": KB, "press": {4: "s3"}, "open": true, "shots": [14, 1, 15]},
		"meteoro_seguido": {"dist": 180.0, "press": {4: "s3"}, "shots": [78, 1, 15]},
		"vortice": {"dist": 170.0, "side": 60.0, "press": {4: "s2"}, "shots": [6, 5, 20]},
		# El ATRAPADO en el centro del cuadro. cursor > 1: el tirón le llega por la espalda; < 1: por delante.
		"vortice_cuerpo": {"dist": 150.0, "cursor": 1.0, "side": 75.0, "press": {4: "s2"}, "foe": "male", "frame": "foe", "shots": [18, 5, 25]},
		"vortice_delante": {"dist": 200.0, "cursor": 0.6, "press": {4: "s2"}, "foe": "male", "frame": "foe", "shots": [18, 5, 25]},
		"vortice_detras": {"dist": 120.0, "cursor": 1.65, "press": {4: "s2"}, "foe": "male", "frame": "foe", "shots": [18, 5, 25]},
		"vortice_mujer": {"dist": 150.0, "cursor": 1.0, "side": 75.0, "press": {4: "s2"}, "foe": "female", "frame": "foe", "shots": [18, 5, 25]},
		# El bandido intenta llegar al mago mientras el remolino se lo lleva.
		"vortice_andando": {"dist": 200.0, "cursor": 1.34, "side": 25.0, "press": {4: "s2"}, "chase": true, "enemy": true, "foe": "male", "frame": "foe", "shots": [18, 5, 25]},
		"gancho_cuerpo": {"dist": 230.0, "hero": "archer", "kit": {"S1": "arc_grapple"}, "press": {4: "s1"}, "foe": "male", "frame": "foe", "shots": [6, 2, 25]},
		"gancho_mujer": {"dist": 230.0, "hero": "archer", "kit": {"S1": "arc_grapple"}, "press": {4: "s1"}, "foe": "female", "frame": "foe", "shots": [6, 2, 25]},
		"escudo": {"dist": 52.0, "kit": KB, "enemy": true, "press": {4: "s2"}, "shots": [8, 11, 25]},
		"meteoro": {"dist": 180.0, "press": {4: "s3"}, "shots": [8, 5, 25]},
		"cadena": {"dist": 180.0, "kit": KB, "press": {4: "s3"}, "shots": [4, 3, 15]},
		"cadena_abierto": {"dist": 180.0, "kit": KB, "press": {4: "s3"}, "open": true, "shots": [4, 3, 15]},
		"cadena_grupo": {"dist": 150.0, "kit": KB, "press": {4: "s3"}, "group": [Vector2(42, 85), Vector2(-35, 175)], "shots": [4, 3, 15]},
		"destello": {"dist": 210.0, "move": "side", "press": {20: "dodge"}, "shots": [18, 3, 15]},
		"copia": {"dist": 50.0, "enemy": true, "parry": true, "event": "telegraph", "shots": [0, 4, 25]},
		"andar": {"dist": 220.0, "move": "", "walk": [[4, 40, Vector2(1, 0)], [40, 76, Vector2(-1, 0)], [96, 130, Vector2(0, 1)]],
				"press": {110: "basic"}, "shots": [6, 4, 35]},
		"sin_mana": {"dist": 180.0, "move": "", "mana": 12.0, "press": {20: "s3", 40: "basic"}, "shots": [6, 6, 10]},
		"reposo": {"dist": 400.0, "move": "", "shots": [10, 23, 15]},
		"gestos": {"dist": 200.0, "move": "", "press": {4: "basic", 26: "basic", 48: "basic"}, "shots": [4, 3, 30]},
		"clip": {"dist": 200.0, "hold": [[262, 330, "m2"]],
				"press": {4: "basic", 26: "basic", 48: "basic", 620: "basic", 642: "basic", 664: "basic", 96: "s2", 140: "s3", 366: "dodge", 388: "s1"}, "shots": [2, 4, 180]},
		"clip_b": {"dist": 200.0, "kit": KB, "cursor": 0.5, "press": {4: "s1", 100: "s2", 200: "s3"}, "shots": [2, 4, 80]},
	}
	KitPanel.hero_class = "mage"
	queue = Array(OS.get_cmdline_user_args())
	if queue.is_empty():
		queue = plays.keys()
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = _drive
	add_child(arena)
	arena.server._set_class(0, "mage")
	if OS.get_environment("CLOSE") == "1":
		arena.camera.size = 5.5


func _drive(message: InputMessage) -> void:
	var setup: Dictionary = plays.get(current, {})
	if not setup.is_empty() and not setup.has("kit"):
		setup["kit"] = KA
	super._drive(message)
	if current == "":
		return
	setup = plays[current]
	if not setup.has("kit"):
		setup["kit"] = KA
	message.kit = setup["kit"]
	KitPanel.hero_class = String(setup.get("hero", "mage"))
	message.hero = KitPanel.hero_class
	var player: PlayerSim = arena.server.world.player
	var enemy: Object = _rival()
	if setup.get("open", false) and tick == 2:
		enemy.open(5.0, 0.0, true)
	if tick == 2:  # más muñecos para ver los saltos; el juego solo dibuja uno, así que se ponen a mano
		for offset: Vector2 in setup.get("group", []):
			var spot: Vector2 = enemy.position + offset
			arena.server.world.add_dummy(spot, false)
			var doll := TrainingDummy.new()
			arena.add_child(doll)
			doll.position = Vector3(spot.x, 0.0, spot.y) / 40.0
	var aim: Vector2 = (enemy.position - player.position)
	var point: Vector2 = player.position + aim * float(setup.get("cursor", 1.0)) + aim.normalized().orthogonal() * float(setup.get("side", 0.0))
	message.target_pos = point
	if not setup.has("move"):
		message.aim_dir = (point - player.position).normalized()
	if tick == 1 and setup.has("foe") and arena.foe.sex != setup["foe"]:
		var old: Fighter = arena.foe
		arena.foe = arena._fighter(setup["foe"], "duro" if setup["foe"] == "male" else "fino", "peinado", "corta" if setup["foe"] == "male" else "sin", ["chest", "hands", "legs", "boots"])
		arena.foe.dye(Color(0.55, 0.3, 0.22))
		old.queue_free()
	if setup.get("chase", false) and enemy is EnemySim:
		# Anda hacia el mago sin atacar (la escena base lo devolvería a su sitio).
		enemy.duel.pause = 0.0
		for attack: Dictionary in enemy.data["attacks"]:
			enemy._attack_cooldowns[attack["id"]] = 9.0
		if tick == 1:
			enemy._aggro()
	if tick == 2:
		player.cooldowns.clear()
		player.cooldown_dodge = 0.0
		player.resource.current_amount = float(setup.get("mana", 100.0))
		player.class_kit.reset()
		for i in int(setup.get("orbs", 0)):
			player.class_kit._gain_orb()
	if setup.has("walk"):
		message.move_dir = Vector2.ZERO
		for step: Array in setup["walk"]:
			if tick >= step[0] and tick < step[1]:
				message.move_dir = step[2]
	enemy.health = enemy.max_health


func _shot() -> void:
	var into := frames
	var play := current
	var number := taken
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var camera: Camera3D = arena.camera
	var middle: Vector3 = arena.hero.position.lerp(arena._target().position, 0.0 if plays[play].has("move") else 0.5) + Vector3.UP * 1.0
	if plays[play].get("frame", "") == "foe":
		middle = arena._target().position + Vector3.UP * 0.9
	var size := Vector2(SHOT) * (image.get_height() / 720.0)
	var at := camera.unproject_position(middle) * (image.get_size().x / get_viewport().get_visible_rect().size.x) - size / 2
	var cut := Image.create(int(size.x), int(size.y), false, image.get_format())
	cut.blit_rect(image, Rect2i(Vector2i(at), Vector2i(size)), Vector2i.ZERO)
	cut.resize(SHOT.x, SHOT.y)
	if play.begins_with("clip"):
		cut.save_png("%s/%s_%04d.png" % [dir, play, number])
	else:
		into.append(cut)


func _save() -> void:
	if frames.is_empty():
		return
	var cell := SHOT + Vector2i(2, 2)
	var sheet := Image.create(cell.x * 5, cell.y * ceili(frames.size() / 5.0), false, frames[0].get_format())
	sheet.fill(Color.BLACK)
	for i in frames.size():
		sheet.blit_rect(frames[i], Rect2i(Vector2i.ZERO, SHOT), Vector2i(i % 5, i / 5) * cell)
	var suffix := "_cerca" if OS.get_environment("CLOSE") == "1" else ""
	sheet.save_png("%s/%s%s.png" % [dir, current, suffix])
	print("hoja ", current)
