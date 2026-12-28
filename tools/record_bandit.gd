extends Node
## CAPTURE_DIR=... godot --path . --fixed-fps 60 --position 12000,12000 --audio-driver Dummy res://tools/record_bandit.tscn -- guerrero
## Una pelea de verdad contra el bandido, en cuadros sueltos a 15 por segundo (CAPTURE_DIR/<clase>/NNN.png): la misma
## partida y el mismo bot que los simuladores, con marcador y sin inmortalidad. Una pelea por proceso.
## SEED elige la partida; DRY=1 solo la juega y dice cómo acaba.

const EVERY := 4
const TOP := 84                      # franja del marcador del rival
const ACTION := Vector2i(720, 480)
const BOTTOM := 130                  # franja de nuestras barras y botones

const SIMS := {"guerrero": "res://tests/sim_combat.gd", "arquero": "res://tests/sim_archer.gd",
		"mago": "res://tools/sim_mage.gd", "picaro": "res://tests/sim_rogue.gd"}

var arena: Node
var dir := OS.get_environment("CAPTURE_DIR")
var hero := "guerrero"
var sim: Object                      # el guion del simulador, para usar su bot y lo que ese bot ve
var bot: Object
var seed_value := 100
var tick := 0
var after := 90                      # ticks que se sigue grabando tras el final
var frames: Array[Image] = []
var _focus := Vector3.INF


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	hero = args[0] if args else "guerrero"
	if OS.get_environment("SEED") != "":
		seed_value = int(OS.get_environment("SEED"))
	sim = load(SIMS[hero]).new()
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = _drive
	add_child(arena)
	var server := LocalServer.new(seed_value)
	var enemy: EnemySim = server.world.enemies[0]
	match hero:
		"guerrero":
			bot = sim._bot(true, seed_value, 0)
			for slot: String in ["chest", "hands", "legs", "boots"]:
				arena.hero.equip(slot, "knight")  # sin partida guardada saldría sin ropa
		"arquero":
			bot = sim._archer(seed_value)
		"mago":
			server._set_class(0, "mage")
			bot = sim._mage(seed_value, "a")
			server.world.player.choose_kit(bot.kit)
		"picaro":
			bot = sim._rogue(seed_value, true, sim.RA)
	enemy.position += Vector2.from_angle(bot.rng.randf() * TAU) * bot.rng.randf_range(0.0, 90.0)
	arena.hud._help.visible = false  # la línea de controles saldría cortada
	arena.server = server
	arena.state = server.snapshot()
	if OS.get_environment("DRY") == "":
		DirAccess.make_dir_recursive_absolute("%s/%s" % [dir, hero])


func _drive(message: InputMessage) -> void:
	# Sin GPU dibujar es lo caro: solo se dibujan los cuadros que se guardan.
	RenderingServer.render_loop_enabled = false
	var server: LocalServer = arena.server
	var me := server.world.player
	var enemy: EnemySim = server.world.enemies[0]
	if not me.alive or not enemy.alive or tick > 90 * 60:
		after -= 1
	if after <= 0:
		_finish(me, enemy)
		return
	var view: Dictionary = sim._enemy_view(enemy, me)
	var data: Dictionary
	if not me.alive or not enemy.alive:
		data = InputMessage.new().to_dict()
		data["class"] = me.class_id
	elif hero == "arquero":
		data = bot.act(me, view)
	else:
		data = bot.act(me, view, 1.0 / 60.0)
	var wanted: InputMessage = InputMessage.from_dict(data)
	for field: String in ["move_dir", "aim_dir", "target_pos", "actions", "kit", "practice", "hero"]:
		message.set(field, wanted.get(field))
	tick += 1
	if tick % EVERY == 0 and OS.get_environment("DRY") == "":
		RenderingServer.render_loop_enabled = true
		_shot()


func _finish(me: PlayerSim, enemy: EnemySim) -> void:
	set_process(false)
	for i in frames.size():
		frames[i].save_png("%s/%s/%03d.png" % [dir, hero, i])
	print("pelea %s semilla %d: %s a los %.1f s, vida %d %% contra %d %%" % [hero, seed_value,
			"gana" if not enemy.alive else "pierde", (tick - 90) / 60.0, roundi(100.0 * me.health / me.max_health),
			roundi(100.0 * maxf(enemy.health, 0.0) / enemy.max_health)])
	arena.scripted_input = Callable()
	get_tree().quit()


func _shot() -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var camera: Camera3D = arena.camera
	var middle: Vector3 = arena.hero.position.lerp(arena.foe.position, 0.5) + Vector3.UP * 0.9
	# El encuadre solo se mueve si la pelea se sale: así el suelo está quieto y el clip pesa poco.
	if _focus == Vector3.INF:
		_focus = middle
	var off := middle - _focus
	if off.length() > 1.9:
		_focus += off.normalized() * minf(off.length() - 1.9, 0.35)
	var size := image.get_size()
	var at := Vector2i(camera.unproject_position(_focus) * (size.x / get_viewport().get_visible_rect().size.x)) - ACTION / 2
	at = at.clamp(Vector2i(0, TOP), size - ACTION - Vector2i(0, BOTTOM))
	var left := (size.x - ACTION.x) / 2
	var frame := Image.create(ACTION.x, TOP + ACTION.y + BOTTOM, false, image.get_format())
	frame.blit_rect(image, Rect2i(left, 0, ACTION.x, TOP), Vector2i.ZERO)
	frame.blit_rect(image, Rect2i(at, ACTION), Vector2i(0, TOP))
	frame.blit_rect(image, Rect2i(left, size.y - BOTTOM, ACTION.x, BOTTOM), Vector2i(0, TOP + ACTION.y))
	frames.append(frame)
