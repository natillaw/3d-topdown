extends SceneTree
## tools/godot.sh 240 --headless --path . --script res://tests/test_run_log.gd
## El registro de partida (net/run_log.gd): un bot juega un par de minutos del piso 1, se repite desde los bytes y el
## final tiene que ser idéntico. Además mide cuánto ocupa y comprueba que la basura y otra versión no se aceptan.

const FloorServer := preload("res://net/floor_server.gd")
const TICKS := 7200  # dos minutos
const DELTA := 1.0 / 60.0

var failures := 0
var _rng := RandomNumberGenerator.new()  # el azar del bot, no el de la simulación
var _astar := AStarGrid2D.new()
var _goal := -1
var _goal_ticks := 0
var _skip := {}


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	_rng.seed = 5
	var run_log := RunLog.new()
	var server := FloorServer.new(7, {"class": "warrior", "run_log": run_log})
	server.world.pace = CombatTuning.pace()  # como el cliente: con ritmo frenado hay ticks de mundo repetidos
	run_log.start(server, DELTA)
	_build_paths(server)
	var by_hand := false
	var deaths := 0
	for i in TICKS:
		var input := _bot(server, i)
		var sent := input.duplicate(true)
		var state: Dictionary = server.tick(input, DELTA)
		if i == 0:
			by_hand = run_log.ticks == 0
		if by_hand:
			run_log.record(server.world.tick, sent)
		deaths += int(state["events"].any(func(e: Dictionary) -> bool: return e["t"] == "respawn"))
	print("     graba %s" % ("la prueba (FloorServer aún no llama a record)" if by_hand else "FloorServer"))
	check(run_log.ticks == TICKS, "un registro por tick, sin duplicar (%d de %d)" % [run_log.ticks, TICKS])

	var end := _summary(server)
	print("     final: acto %d, pasos %s, muertos %d, usados %d, vida %.2f, caídas %d, posición %s" % [server.acts.index,
			server.acts.done.keys(), end["dead"].size(), end["used"].size(), server.world.player.health, deaths,
			server.world.player.position])
	check(not end["dead"].is_empty() and not end["used"].is_empty(), "la partida hace algo: pelea y usa objetos")

	var bytes := run_log.to_bytes()
	var loaded := RunLog.from_bytes(bytes)
	check(loaded != null and loaded.ticks == TICKS and var_to_bytes(loaded.header) == var_to_bytes(run_log.header),
			"los bytes se vuelven a leer")
	var per_minute := bytes.size() * 3600.0 / TICKS
	var minutes_40 := per_minute * 40.0
	print("     %d bytes en %d ticks: %.0f bytes/min, %.2f MB en 40 min (ratón moviéndose en cada tick)"
			% [bytes.size(), TICKS, per_minute, minutes_40 / 1048576.0])
	# Tope del peor caso: 3 MB (arquitecto, 1 ene 2027). Medido: 2,66 MB con el cursor temblando en cada tick y 0,74 MB
	# sin temblor. Redondear la entrada en origen queda para el online.
	check(minutes_40 < 3.0 * 1048576.0, "40 min caben en 3 MB")

	var make := func(header: Dictionary) -> Variant:
		return FloorServer.new(header["seed"], {"class": header["hero"]["class_id"], "kit": header["kit"],
				"mission": (header["mission"] as Dictionary).duplicate(true)})
	var again: Variant = loaded.replay(make) if loaded != null else null
	check(again != null, "la repetición se monta")
	if again != null:
		var copy := _summary(again)
		for key: String in end:
			check(var_to_bytes(end[key]) == var_to_bytes(copy[key]), "repetido, igual: %s" % key)
	print("     huella del final: %d" % hash(var_to_bytes(end)))
	_test_changes()
	_test_garbage(bytes, make)
	quit(1 if failures else 0)


## Solo se guarda lo que cambia, y un campo que desaparece no se arrastra.
func _test_changes() -> void:
	var small := RunLog.new()
	for input: Dictionary in [{"a": 1, "b": 2, "tick": 1}, {"a": 1, "b": 2, "tick": 2}, {"a": 1.0, "b": 2}, {"a": 1.0}]:
		small.record(0, input)
	check(small.ticks == 4 and small._entries.size() == 3 and small._entries[2][1] == {"a": 1.0},
			"las entradas iguales no se repiten")


func _test_garbage(bytes: PackedByteArray, make: Callable) -> void:
	var noise := PackedByteArray()
	for i in 500:
		noise.append(_rng.randi() % 256)
	var cut := bytes.slice(0, bytes.size() / 2)
	var flipped := bytes.duplicate()
	flipped[flipped.size() - 3] ^= 0xff
	var huge := bytes.duplicate()
	huge.encode_u32(5, 0xffffffff)
	check([PackedByteArray(), noise, "PRUN".to_ascii_buffer(), cut, flipped, huge].all(
			func(b: PackedByteArray) -> bool: return RunLog.from_bytes(b) == null), "la basura se rechaza")
	var other := bytes.duplicate()
	other[4] = RunLog.VERSION + 1
	check(RunLog.from_bytes(other) == null, "otra versión de formato se rechaza")
	var stale := RunLog.from_bytes(bytes)
	stale.header["data"] = "otros datos"
	check(stale.replay(make) == null, "con otros datos del juego no se repite")


## Lo que tiene que coincidir entre la partida y su repetición.
func _summary(server: RefCounted) -> Dictionary:
	var player: PlayerSim = server.world.player
	var advance: Dictionary = server.advance()
	var dead: Array = []
	var foes: Array = []
	for i in server.world.enemies.size():
		var enemy: EnemySim = server.world.enemies[i]
		foes.append([enemy.position, enemy.health, enemy.alive])
		if not enemy.alive:
			dead.append(i)
	return {"position": player.position, "health": player.health, "dead": dead, "used": advance["used"],
		"acts": [server.acts.index, server.acts.done.keys()], "enemies": foes, "advance": advance,
		"materials": player.materials, "rng": [server.world.rng.state, server.world.loot_rng.state, server.world.tick]}


func _build_paths(server: RefCounted) -> void:
	var grid: TileGrid = server.layout.grid
	_astar.region = Rect2i(0, 0, grid.cols, grid.rows)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	for r in grid.rows:
		for c in grid.cols:
			_astar.set_point_solid(Vector2i(c, r), not grid.is_walkable_point(grid.cell_center(c, r)))


## Pelea lo que tiene cerca y, si no, va al objeto disponible más próximo y lo usa. El cursor tiembla en cada tick.
func _bot(server: RefCounted, tick_number: int) -> Dictionary:
	var player: PlayerSim = server.world.player
	var from := player.position
	var foe: EnemySim = null
	for enemy: EnemySim in server.world.enemies:
		if enemy.alive and from.distance_to(enemy.position) < (220.0 if foe == null else from.distance_to(foe.position)):
			foe = enemy
	var target := from + Vector2.RIGHT * 100.0
	var move := Vector2.ZERO
	var actions := {"basic": false, "dodge": false, "s1": false, "s2": false, "s3": false, "interact": false,
		"health": player.health < player.max_health * 0.5 and tick_number % 30 == 0}
	if foe != null:
		target = foe.position
		if from.distance_to(target) > 45.0:
			move = from.direction_to(target)
		actions["basic"] = tick_number % 20 < 15
		for slot: String in ["s1", "s2", "s3"]:
			actions[slot] = _rng.randf() < 0.02
		actions["dodge"] = _rng.randf() < 0.01
	else:
		var object := _next_object(server)
		if not object.is_empty():
			target = object["pos"]
			if from.distance_to(target) > 40.0:
				move = _towards(server.layout.grid, from, target)
			else:
				actions["interact"] = true
	var cursor := target + Vector2(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-6.0, 6.0))
	var message := InputMessage.new()
	message.tick = tick_number
	message.move_dir = move
	message.aim_dir = from.direction_to(cursor)
	message.target_pos = cursor
	message.actions = actions
	return message.to_dict()


func _next_object(server: RefCounted) -> Dictionary:
	var from: Vector2 = server.world.player.position
	var best := {}
	for object: Dictionary in server._objects:
		if object["kind"] in ["entrance", "note"] or _skip.has(object["id"]) or server._is_done(object) or not server._on(object):
			continue
		# Lo del relato va primero: así avanzan los actos.
		var score := from.distance_to(object["pos"]) - (100000.0 if object.has("step") else 0.0)
		if best.is_empty() or score < best["score"]:
			best = {"id": object["id"], "pos": object["pos"], "score": score}
	if not best.is_empty():
		_goal_ticks = _goal_ticks + 1 if best["id"] == _goal else 0
		_goal = best["id"]
		if _goal_ticks > 2400:
			_skip[_goal] = true
	return best


func _towards(grid: TileGrid, from: Vector2, to: Vector2) -> Vector2:
	var start := Vector2i((from / 32.0).floor()).clamp(Vector2i.ZERO, Vector2i(grid.cols - 1, grid.rows - 1))
	var path := _astar.get_id_path(start, Vector2i((to / 32.0).floor()), true)
	if path.size() < 2:
		return from.direction_to(to)
	return from.direction_to(grid.cell_center(path[1].x, path[1].y))
