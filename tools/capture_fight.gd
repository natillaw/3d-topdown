extends Node
## CAPTURE_DIR=... godot --path . --fixed-fps 60 res://tools/capture_fight.tscn -- <trio|capitan|...> [clase] [semilla]
## Un combate de grupo de verdad (los grupos y bots de tests/sim_enemies.gd) dibujado con todos los enemigos a la vez, a la
## cámara del juego: una hoja de 12 momentos para juzgar si se lee. El héroe no muere. ONLY=1 salta a un momento (depurar).
## TALENTS=id,id: con esos talentos puestos, y los momentos son justo cuando saltan.

const SIM := "res://tests/sim_enemies.gd"
const EVERY := 45  # ticks entre cuadros
const FRAMES := 12

var arena: Node
var sim: Object
var server: LocalServer
var bot: Object
var hero_class := "warrior"
var group := "trio"
var fighters := {}   # índice de enemigo -> Fighter
var seen := {}       # índice -> estado anterior
var marks := {}      # índice -> aviso en el suelo
var spots := {}      # índice -> posición anterior
var target: EnemySim
var tick := 0
var frames: Array[Image] = []
var taken := 0
var _picks := OS.get_environment("TALENTS").split(",", false)
var _shot_at := -1


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	group = args[0] if args else "trio"
	hero_class = args[1] if args.size() > 1 else "warrior"
	var seed_value := int(args[2]) if args.size() > 2 else 3
	sim = load(SIM).new()
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = func(_m: InputMessage) -> void: pass
	add_child(arena)
	arena.set_physics_process(false)
	arena.set_process(false)
	arena.foe.visible = false
	arena.hud.visible = false
	arena._reticle.visible = false
	server = sim.stage(seed_value, sim.GROUPS[group], hero_class)
	arena.server = server
	for id: String in _picks:
		server.world.player.talents[id] = 1
	bot = sim._bot(hero_class, seed_value, true)
	if hero_class == "mage":
		server.world.player.choose_kit(bot.kit)
	if group == "capitan":
		var captain: EnemySim = server.world.enemies[0]
		captain.group = "linde"
		captain.health = captain.max_health * 0.52
		captain.take_damage(captain.max_health * 0.05)


func _fighter(index: int, kind: String) -> Fighter:
	if not fighters.has(index):
		var fighter: Fighter = arena._fighter("male", "duro", "calvo", "corta", [])
		BanditLook.dress(fighter, kind)
		fighters[index] = fighter
	return fighters[index]


func _physics_process(delta: float) -> void:
	RenderingServer.render_loop_enabled = false
	var me := server.world.player
	for enemy: EnemySim in server.world.enemies:
		if enemy.alive and (target == null or not target.alive
				or enemy.position.distance_to(me.position) < target.position.distance_to(me.position) * 0.55):
			target = enemy
	if target == null or (not target.alive and server.world.enemies.all(func(e: EnemySim) -> bool: return not e.alive)):
		_save()
		return
	var view: Dictionary = sim._look(server, target, {})
	var data: Dictionary = bot.act(me, view) if hero_class == "archer" else bot.act(me, view, delta)
	data["class"] = hero_class
	me.health = me.max_health
	var state := server.tick(data, delta)
	arena.state = state
	arena._sync_class(arena.hero, state["player"])
	for event: Dictionary in state["events"]:
		if String(event["t"]) == "clip":
			arena.hero.start_clip(event["clip"], event["at"])
			arena.fx.swing(arena.hero, event["clip"], event["at"], event["ramp"])
		elif String(event["t"]) == "hurt":
			arena.hero.flash(Color(1, 0.2, 0.15))
			arena.fx.hurt(arena.hero.position, event["amount"])
	arena._pose_player(arena.hero, state["player"], delta)
	arena.world_fx.apply(state, {0: arena._class_fx.get(arena.hero)})
	arena._tick_class(arena.hero, state["player"], state["enemies"][0], delta)
	for i in state["enemies"].size():
		_show(i, state["enemies"][i], delta)
	arena._update_camera()
	tick += 1
	if not _picks.is_empty():
		if _shot_at < tick and state["events"].any(func(e: Dictionary) -> bool: return e["t"] == "trait"):
			_shot_at = tick + 7
		if tick == _shot_at:
			_shot()
	elif tick % EVERY == 0:
		_shot()


func _show(i: int, enemy: Dictionary, delta: float) -> void:
	var fighter := _fighter(i, enemy["kind"])
	var at := Vector3(enemy["position"][0], enemy["z"], enemy["position"][1]) / 40.0
	var velocity: Vector3 = (at - spots.get(i, at)) / delta
	spots[i] = at
	velocity.y = 0.0
	fighter.position = at
	var facing: Array = enemy["facing"]
	var phase: int = enemy["state"]
	if enemy.has("attack") and phase in [EnemySim.State.TELEGRAPH, EnemySim.State.ACTIVE, EnemySim.State.RECOVER]:
		facing = enemy["attack"]["dir"]
	fighter.face_to(Vector2(facing[0], facing[1]))
	fighter.pose(delta, velocity.limit_length(6.0), enemy["z"] > 1.0, enemy.get("guard", false), enemy["alive"], enemy["reaction"])
	if phase == seen.get(i, -1):
		return
	if phase == EnemySim.State.TELEGRAPH and enemy["attack"]["shape"] != "buff":
		var attack: Dictionary = enemy["attack"]
		var flight: float = attack["active"] if attack["leap"] else 0.0
		var spot: Array = attack["at"] if attack["leap"] else enemy["position"]
		marks[i] = BanditLook.telegraph(fighter, arena.fx, attack, Vector3(spot[0], 0, spot[1]) / 40.0, attack["windup"] + flight)
	elif phase == EnemySim.State.ACTIVE:
		BanditLook.strike(fighter, arena.fx, enemy["attack"])
	elif seen.get(i, -1) == EnemySim.State.TELEGRAPH:
		arena.fx.stop(marks.get(i, 0))
		fighter.cancel_move()
	seen[i] = phase


func _shot() -> void:
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.resize(640, 360)
	frames.append(image)
	if frames.size() >= FRAMES:
		_save()


func _save() -> void:
	set_physics_process(false)
	if not frames.is_empty():
		var sheet := Image.create(1920, 360 * ceili(frames.size() / 3.0), false, frames[0].get_format())
		for i in frames.size():
			sheet.blit_rect(frames[i], Rect2i(0, 0, 638, 358), Vector2i((i % 3) * 640, (i / 3) * 360))
		sheet.save_png("%s/pelea_%s.png" % [OS.get_environment("CAPTURE_DIR"), group])
		print("hoja pelea_", group)
	get_tree().quit()
