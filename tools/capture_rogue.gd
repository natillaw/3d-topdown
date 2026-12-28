extends "res://tools/capture_arena.gd"
## Como capture_arena, con el pícaro: CAPTURE_DIR=... godot --path . --fixed-fps 60 --position 12000,12000 res://tools/capture_rogue.tscn [-- nombres]

const A := {"S1": "rog_shadow_step", "S2": "rog_venom", "S3": "rog_throat"}
const R := {"S1": "rog_anchor", "S2": "rog_smoke", "S3": "rog_dance"}
## Jugadas seguidas: [desde, hasta, hacia dónde anda ("al" = al rival, "" = quieto, o un Vector2), botón, variantes].
## Enlaces de movimiento (parado, arrancar, golpear corriendo, salir, frenar, media vuelta) y el clip de muestra.
var LINES := {
	"enlaces": [[0, 30, "", "", A], [30, 66, "al", "", A], [66, 108, "al", "clics", A], [108, 140, Vector2(-0.7, 0.7), "", A],
			[140, 164, "", "", A], [164, 190, Vector2(0.7, -0.7), "", A], [190, 214, "lado", "clics", A], [214, 240, Vector2(-0.6, -0.8), "", A]],
	"clip": [[0, 30, "", "", A], [30, 62, "al", "", A], [62, 120, "al", "clics", A], [120, 126, "al", "dodge", A], [150, 156, "al", "s2", A],
			[170, 232, "al", "clics", A], [240, 270, "", "basic", A], [290, 296, "lado", "s1", A], [310, 316, "", "s3", A],
			[345, 395, Vector2(0.8, 0.6), "", R], [400, 406, "", "s1", R], [445, 451, "", "s1", R], [480, 530, "al", "clics", R],
			[535, 541, "", "s3", R], [620, 626, "", "s2", R], [650, 672, Vector2(-0.7, 0.7), "", R], [690, 720, "al", "clics", R]],
}
var _film := 0


func _ready() -> void:
	KitPanel.hero_class = "rogue"
	plays = {
		"calentar": {"dist": 200.0, "shots": [4, 3, 6]},
		"combo": {"dist": 62.0, "kit": A, "press": {4: "basic", 16: "basic", 28: "basic", 40: "basic"}, "shots": [4, 3, 24]},
		"combo_espalda": {"dist": 55.0, "dummy": true, "kit": A, "behind": true, "press": {20: "basic", 32: "basic", 44: "basic", 56: "basic"}, "shots": [18, 3, 24]},
		"carrera": {"dist": 220.0, "kit": A, "move": "side", "shots": [10, 2, 18]},
		"lado": {"dist": 120.0, "kit": A, "move": "side", "hold": [], "shots": [10, 3, 12]},
		"cruce": {"dist": 90.0, "kit": A, "hold": [[4, 40, "basic"]], "shots": [16, 3, 24]},
		"voltereta": {"dist": 62.0, "kit": A, "move": "forward", "press": {20: "dodge"}, "shots": [19, 2, 18]},
		"sombra": {"dist": 180.0, "kit": A, "press": {20: "s1"}, "shots": [19, 3, 18]},
		"ancla": {"dist": 200.0, "kit": R, "press": {20: "s1", 70: "s1"}, "shots": [20, 4, 30]},
		"veneno": {"dist": 62.0, "kit": A, "press": {4: "s2", 40: "basic", 52: "basic", 64: "basic", 76: "basic"}, "shots": [6, 5, 24]},
		"humo": {"dist": 120.0, "kit": R, "press": {20: "s2"}, "shots": [20, 5, 24]},
		"garganta": {"dist": 62.0, "kit": A, "press": {20: "s3"}, "shots": [19, 3, 18]},
		"remate": {"dist": 62.0, "kit": A, "press": {4: "s2", 40: "basic", 52: "basic", 64: "basic", 76: "basic", 112: "s3"}, "shots": [70, 3, 24]},
		"danza": {"dist": 90.0, "kit": R, "press": {20: "s3"}, "shots": [20, 3, 24]},
		"reposo": {"dist": 90.0, "kit": A, "shots": [30, 5, 18]},
		"pasivo": {"dist": 200.0, "kit": A, "shots": [30, 8, 12]},
		"enlaces": {"dist": 210.0, "kit": A, "shots": [30, 5, 42]},
		"clip": {"dist": 200.0, "kit": A, "shots": [9999, 1, 1]},
	}
	super()


func _drive(message: InputMessage) -> void:
	super(message)
	if current == "":
		return
	var setup: Dictionary = plays[current]
	var player: PlayerSim = arena.server.world.player
	if tick == 2:
		player.cooldowns = {}
		player.resource.generate(100.0)
		if setup.get("behind", false):
			var enemy: Object = _rival()
			enemy.facing = -message.aim_dir
			player.position = enemy.position - enemy.facing * float(setup["dist"])
	if LINES.has(current):
		_line(message, player)
	if String(setup.get("move", "")) == "forward":
		message.move_dir = message.aim_dir


func _line(message: InputMessage, player: PlayerSim) -> void:
	var to: Vector2 = _rival().position - player.position
	for row: Array in LINES[current]:
		message.kit = row[4] if tick >= row[0] else message.kit
		if tick < row[0] or tick >= row[1]:
			continue
		if row[2] is Vector2:
			message.move_dir = (row[2] as Vector2).normalized()
		elif row[2] == "al" and to.length() > 46.0:
			message.move_dir = to.normalized()
		elif row[2] == "lado":
			message.move_dir = to.normalized().orthogonal()
		match String(row[3]):
			"clics":
				message.actions = {"basic": (tick - int(row[0])) % 12 < 4}
			"basic":
				message.actions = {"basic": true}
			"":
				pass
			var button:
				message.actions = {button: tick < int(row[0]) + 4}
	if current == "clip":
		if tick % 2 == 0:
			_frame()
		if tick >= 720:
			taken = 1


## Un cuadro del clip entero, a 960x540.
func _frame() -> void:
	_film += 1
	var index := _film
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	image.save_jpg("%s/clip/%04d.jpg" % [dir, index], 0.9)
