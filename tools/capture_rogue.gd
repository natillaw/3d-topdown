extends "res://tools/capture_arena.gd"
## Como capture_arena, con el pícaro: CAPTURE_DIR=... godot --path . --fixed-fps 60 --position 12000,12000 res://tools/capture_rogue.tscn [-- nombres]

const A := {"S1": "rog_shadow_step", "S2": "rog_venom", "S3": "rog_throat"}
const R := {"S1": "rog_anchor", "S2": "rog_smoke", "S3": "rog_dance"}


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
		"danza": {"dist": 90.0, "kit": R, "press": {20: "s3"}, "shots": [20, 3, 24]},
		"pasivo": {"dist": 200.0, "kit": A, "shots": [30, 8, 12]},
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
	if String(setup.get("move", "")) == "forward":
		message.move_dir = message.aim_dir
