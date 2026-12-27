extends Node
## Graba el kit en el juego real, en cuadros sueltos a 30 por segundo (se unen fuera).
## CAPTURE_DIR=... godot --path . --fixed-fps 60 --position 12000,12000 --audio-driver Dummy res://tools/record_warrior.tscn

const A := {"S1": "charge", "S2": "war_cry", "S3": "piercing_thrust"}
const B := {"S1": "iron_counter", "S2": "ground_stomp", "S3": "whirlwind"}
## [segundos (como mucho, si responde al bandido), título, kit, muñeco, distancia (px), {tick: botón}]. "parry" y "counter" responden al aviso del bandido.
const SCENES := [
	[1.5, "Combo", A, true, 58.0, {12: "basic", 24: "basic", 44: "basic"}],
	[1.9, "Carga + Estocada", A, true, 165.0, {12: "s1", 50: "s3"}],
	[2.9, "Pisotón + Torbellino", B, true, 62.0, {12: "s2", 34: "s3"}],
	[6.0, "Parry + Estocada", A, false, 50.0, "parry"],
	[6.0, "Contraataque + Torbellino", B, false, 50.0, "counter"],
]

var arena: Node
var scene := -1
var tick := 0
var frame := 0
var answered := -1
var _title := Label.new()


func _ready() -> void:
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = _drive
	add_child(arena)
	_title.position = Vector2(0, 100)
	_title.size = Vector2(1280, 40)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_constant_override("outline_size", 8)
	_title.add_theme_color_override("font_outline_color", Color("17151e"))
	arena.hud.add_child(_title)


func _next() -> void:
	scene += 1
	tick = 0
	answered = -1
	if scene == SCENES.size():
		get_tree().quit()
		return
	var spec: Array = SCENES[scene]
	var world: CombatWorld = arena.server.world
	arena.server.set_practice("dummy" if spec[3] else "bandit")
	world.player.reset(Vector2(520, 700))
	world.player.choose_kit(spec[2])
	world.player.resource.generate(100.0)
	arena.fx._combo_left = 0.0
	arena.fx._combo.visible = false
	var foe: Object = world.dummies[0] if spec[3] else world.enemies[0]
	foe.revive()
	foe.position = world.player.position + Vector2(0.9, -0.45).normalized() * float(spec[4])
	_title.text = spec[1]


func _drive(message: InputMessage) -> void:
	if scene < 0 or tick >= int(float(SCENES[scene][0]) * 60.0):
		_next()
		if scene == SCENES.size():
			return
	tick += 1
	if answered >= 0 and tick > answered + (75 if SCENES[scene][5] == "parry" else 130):
		tick = 10000  # ya se ha visto: siguiente
	var spec: Array = SCENES[scene]
	var world: CombatWorld = arena.server.world
	var foe: Object = world.dummies[0] if spec[3] else world.enemies[0]
	message.kit = spec[2]
	message.practice = "dummy" if spec[3] else "bandit"
	message.aim_dir = (foe.position - world.player.position).normalized()
	message.target_pos = foe.position
	if spec[5] is Dictionary:
		for at: int in spec[5]:
			if tick >= at and tick < at + 4:
				message.actions[spec[5][at]] = true
	else:
		_answer(message, foe, spec[5])
	if tick % 2 == 0:
		_shot()


## Lee el aviso como un jugador, responde y remata al abierto.
func _answer(message: InputMessage, foe: EnemySim, how: String) -> void:
	var left := float(foe.current_attack.get("windup", 0.0)) * (1.0 - foe.telegraph_progress())
	if answered < 0:
		if foe.state == EnemySim.State.TELEGRAPH and how == "parry":
			message.actions["dodge"] = left < 0.1
		elif foe.state == EnemySim.State.TELEGRAPH:
			message.actions["s1"] = left < 0.35 and tick % 2 == 0
		if foe.opening.left > 0.0:
			answered = tick
	elif tick > answered + 14 and tick < answered + 24:
		message.actions["s3"] = tick % 4 < 2


func _shot() -> void:
	frame += 1
	var index := frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	image.save_jpg("%s/%04d.jpg" % [OS.get_environment("CAPTURE_DIR"), index], 0.92)
