extends SceneTree
## bash tools/godot.sh 230 --headless --path . -s res://tools/sim_duels.gd -- [duelos por casilla] [parejas] [juegos]
##   parejas: "mage-archer,warrior-rogue" (sin eso, las seis) · juegos: "a", "b" o "a,b"
## Duelos entre las cuatro clases con los bots de cada una (no es una prueba). Se reparte en 4 procesos de Godot
## (este y tres más, cada uno por turno con tools/godot.sh). La mitad de los duelos cada clase es el jugador 0 (el
## primero que se procesa) y la mitad empieza en cada lado. Juego A contra juego A, B contra B.
## TUNE="warrior.damage=0.6,mage.vs.rogue=1.2,skill.sky_meteor=0.8" prueba multiplicadores de arena (y el `rival_mult`
## de una habilidad) sin tocar data/.
## DETAIL=1 añade el daño por habilidad de cada casilla.

const Warrior := preload("res://tests/sim_combat.gd")
const ArcherSim := preload("res://tests/sim_archer.gd")
const RogueSim := preload("res://tests/sim_rogue.gd")
const MageSim := preload("res://tools/sim_mage.gd")

const DT := 1.0 / 60.0
const LIMIT := 90.0
const WORKERS := 4   # JOBS=1 para medir en un solo proceso
const PAIRS := [["warrior", "rogue"], ["warrior", "mage"], ["warrior", "archer"], ["rogue", "mage"], ["rogue", "archer"], ["mage", "archer"]]
const NAMES := {"warrior": "guerrero", "rogue": "pícaro", "mage": "mago", "archer": "arquero"}
const KITS := {
	"warrior": {"a": {"S1": "charge", "S2": "war_cry", "S3": "piercing_thrust"}, "b": {"S1": "iron_counter", "S2": "ground_stomp", "S3": "whirlwind"}},
	"rogue": {"a": {"S1": "rog_shadow_step", "S2": "rog_venom", "S3": "rog_throat"}, "b": {"S1": "rog_anchor", "S2": "rog_smoke", "S3": "rog_dance"}},
	"mage": {"a": {"S1": "rime_nova", "S2": "arcane_vortex", "S3": "sky_meteor"}, "b": {"S1": "ice_wall", "S2": "arcane_shield", "S3": "chain_lightning"}},
	"archer": {"a": {"S1": "arc_grapple", "S2": "arc_mark", "S3": "arc_pierce"}, "b": {"S1": "arc_blast", "S2": "arc_snare", "S3": "arc_rain"}},
}


## Un jugador con guion: el bot de su clase más lo que cualquier persona haría (salir de las marcas del suelo,
## rodear muros y columnas).
class DuelBot:
	var hero := ""
	var bot: Object
	var marked := 0.0
	var legs := BotBrain.new()

	func act(me: PlayerSim, rival: PlayerSim, view: Dictionary) -> Dictionary:
		var data: Dictionary = bot.act(me, view) if hero == "archer" else bot.act(me, view, DT)
		var message: InputMessage = InputMessage.from_dict(data)
		message.hero = hero
		var circles: Array = []
		if rival.class_id == "mage":
			circles = rival.class_kit.vortices + rival.class_kit.meteors.filter(func(m: Dictionary) -> bool: return not m["landed"])
		elif rival.class_id == "archer":
			for rain: Dictionary in rival.class_kit.rains:
				circles.append({"at": rain["at"], "radius": rain["skill"].get("radius", 90.0)})
		var inside := false
		for circle: Dictionary in circles:
			var out: Vector2 = me.position - circle["at"]
			if out.length() > float(circle["radius"]) + 10.0:
				continue
			inside = true
			marked += DT
			if marked >= Warrior.REACTION:
				message.move_dir = out.normalized() if out.length() > 1.0 else Vector2.DOWN
			break
		if not inside:
			marked = 0.0
			if rival.class_id == "mage":
				for wall: Dictionary in rival.class_kit.walls:  # rodea el muro por el extremo más cercano
					if Geometry2D.segment_intersects_segment(me.position, rival.position, wall["a"], wall["b"]) != null:
						var end: Vector2 = wall["a"] if me.position.distance_to(wall["a"]) < me.position.distance_to(wall["b"]) else wall["b"]
						var past: Vector2 = end + (end - (wall["a"] + wall["b"]) * 0.5).normalized() * 45.0
						message.move_dir = (past - me.position).normalized()
						break
		message.move_dir = legs._steer(me.world, me, message.move_dir)
		return message.to_dict()


func _fighter(hero: String, set_name: String, seed_value: int) -> DuelBot:
	var fighter := DuelBot.new()
	fighter.hero = hero
	match hero:
		"warrior":
			fighter.bot = Warrior.Bot.new()
		"rogue":
			fighter.bot = RogueSim.RogueBot.new()
		"mage":
			fighter.bot = MageSim.Mage.new()
		"archer":
			fighter.bot = ArcherSim.Archer.new()
	fighter.bot.kit = KITS[hero][set_name]
	fighter.bot.rng.seed = seed_value
	if "rhythm" in fighter.bot:
		fighter.bot.rhythm = fighter.bot.rng.randi_range(8, 12)
	return fighter


## Lo que un jugador ve del otro: sus avisos cuerpo a cuerpo y los proyectiles que vienen hacia él.
func _see(rival: PlayerSim, me: PlayerSim) -> Dictionary:
	var view := {"pos": rival.position, "windup_left": -1.0, "shape": "cone", "dir": rival.attack_aim, "at": rival.position,
		"threatens": false, "open": rival.state == PlayerSim.AttackState.RECOVERY or rival.helpless(), "opened": rival.opening.left,
		"guard": rival.state_time if rival.stance_active() else 0.0}
	if rival.state == PlayerSim.AttackState.ACTIVE and rival.current_skill.has("run"):
		view.merge({"windup_left": me.position.distance_to(rival.position) / 300.0, "shape": "line", "threatens": true}, true)
	elif rival.state == PlayerSim.AttackState.WINDUP and not rival.current_skill.is_empty() and rival.class_id in ["warrior", "rogue"]:
		view["windup_left"] = float(rival.current_skill["windup"]) - rival.state_time
		view["shape"] = "line" if rival.current_skill.get("shape", "") == "line" else "cone"
		view["threatens"] = me.position.distance_to(rival.position) <= rival.attack_range_now() + 14.0
	for arrow: ProjectileSim in me.world.projectiles:
		if arrow.owner == me:
			continue
		var to: Vector2 = me.position - arrow.position
		var ahead := to.dot(arrow.direction)
		if ahead > 0.0 and ahead < arrow.range_left + 20.0 and absf(to.dot(arrow.direction.orthogonal())) < 24.0:
			view.merge({"windup_left": ahead / arrow.speed, "shape": "line", "dir": arrow.direction, "threatens": true}, true)
	return view


## Un duelo de la casilla. `index` decide quién es el jugador 0 y en qué lado empieza cada uno.
func _duel(pair: Array, set_name: String, index: int, damage: Dictionary) -> Dictionary:
	var first := index % 2  # qué clase de la pareja es el jugador 0
	var left := (index / 2) % 2  # qué jugador empieza a la izquierda
	var seed_value := 500 + index
	var heroes := [pair[first], pair[1 - first]]
	var server := LocalServer.new(seed_value, true)
	server.join_rival()
	var fighters: Array[DuelBot] = [_fighter(heroes[0], set_name, seed_value), _fighter(heroes[1], set_name, seed_value + 991)]
	for i in 2:
		server._set_class(i, heroes[i])
		server.players[i].choose_kit(KITS[heroes[i]][set_name])
	var a := server.players[0]
	var b := server.players[1]
	var apart: float = fighters[0].bot.rng.randf_range(60.0, 180.0)
	a.position = Vector2(480 + (apart if left else -apart), 650)
	b.position = Vector2(480 - (apart if left else -apart), 650)
	a.health = a.max_health
	b.health = b.max_health
	var far := 0
	var tick := 0
	while tick < int(LIMIT * 60.0) and a.alive and b.alive:
		var one: Dictionary = fighters[0].act(a, b, _see(b, a))
		var two: Dictionary = fighters[1].act(b, a, _see(a, b))
		# Como `tick_duel`, sin montar la foto del estado que aquí nadie mira (es casi todo el coste).
		server.world.pending_input = InputMessage.from_dict(one)
		server.world.pending_input.move_dir = server.world.pending_input.move_dir.limit_length(1.0)
		var other: InputMessage = InputMessage.from_dict(two)
		other.move_dir = other.move_dir.limit_length(1.0)
		server.world.submit_opponent_input(b, other)
		server.world.step(DT)
		tick += 1
		far += 1 if a.position.distance_to(b.position) >= 200.0 else 0
		for event: Dictionary in server._events:
			if event["t"] == "hit":
				var key: String = heroes[int(event.get("who", 0))] + " " + String(event.get("id", "?"))
				damage[key] = float(damage.get(key, 0.0)) + float(event["damage"])
		server._events.clear()
	# Sin terminar, gana quien conserve más parte de su vida.
	var lead := a.health / a.max_health - b.health / b.max_health
	if a.alive != b.alive:
		lead = 1.0 if a.alive else -1.0
	var score := 0.5 if is_zero_approx(lead) else (1.0 if (lead > 0.0) == (first == 0) else 0.0)
	return {"score": score, "time": tick / 60.0, "open": a.alive and b.alive, "far": float(far) / maxi(1, tick)}


func _cells(wanted: String, sets: String) -> Array:
	var cells := []
	for pair: Array in PAIRS:
		if wanted != "" and not wanted.split(",").has("%s-%s" % pair):
			continue
		for set_name: String in sets.split(","):
			cells.append([pair, set_name])
	return cells


## La parte `part` de `parts`: un duelo de cada `parts`, de todas las casillas (así cuestan parecido).
func _work(cells: Array, count: int, part: int, parts: int) -> Dictionary:
	_tune()
	var done := {}
	var index := 0
	for c in cells.size():
		var out := {"results": [], "damage": {}}
		for i in count:
			if index % parts == part:
				out["results"].append(_duel(cells[c][0], cells[c][1], i, out["damage"]))
			index += 1
		done[str(c)] = out
	return done


func _tune() -> void:
	var tuning: Dictionary = RuleSet.rules("pvp").get("class_tuning", {})
	for change: String in OS.get_environment("TUNE").split(",", false):
		var parts := change.split("=")
		var path := parts[0].split(".")
		var value := float(parts[1])
		if path[0] == "skill":
			SkillCatalog.skill(StringName(path[1]))   # carga el catálogo
			SkillCatalog._skills[StringName(path[1])]["rival_mult"] = value
		elif path[1] == "vs":
			if not tuning[path[0]].has("vs"):
				tuning[path[0]]["vs"] = {}
			tuning[path[0]]["vs"][path[2]] = value
		else:
			tuning[path[0]][path[1]] = value


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "part":  # proceso ayudante: part k n duelos parejas juegos archivo
		var done := _work(_cells(args[4], args[5]), int(args[3]), int(args[1]), int(args[2]))
		var file := FileAccess.open(args[6] + ".tmp", FileAccess.WRITE)
		file.store_string(JSON.stringify(done))
		file.close()
		DirAccess.rename_absolute(args[6] + ".tmp", args[6])
		quit()
		return
	var started := Time.get_ticks_msec()
	var count := int(args[0]) if args.size() > 0 else 100
	var wanted: String = args[1] if args.size() > 1 else ""
	var sets: String = args[2] if args.size() > 2 else "a,b"
	var cells := _cells(wanted, sets)
	var files := []
	var pids := []
	var jobs := int(OS.get_environment("JOBS")) if OS.has_environment("JOBS") else WORKERS
	for part in range(1, jobs):
		var path := ProjectSettings.globalize_path("res://.godot/duels_%d_%d.json" % [OS.get_process_id(), part])
		files.append(path)
		pids.append(OS.create_process("bash", [ProjectSettings.globalize_path("res://tools/godot.sh"), "230", "--headless", "--path",
				ProjectSettings.globalize_path("res://"), "-s", "res://tools/sim_duels.gd", "--", "part", str(part), str(jobs), str(count),
				wanted, sets, path]))
	var parts := [_work(cells, count, 0, jobs)]
	for i in files.size():
		while not FileAccess.file_exists(files[i]):
			if not OS.is_process_running(pids[i]) and not FileAccess.file_exists(files[i]):
				printerr("un proceso ayudante terminó sin resultados (parte %d)" % (i + 1))
				quit(1)
				return
			OS.delay_msec(200)
		parts.append(JSON.parse_string(FileAccess.get_file_as_string(files[i])))
		DirAccess.remove_absolute(files[i])
	_report(cells, parts)
	print("(%d duelos en %.0f s)" % [cells.size() * count, (Time.get_ticks_msec() - started) / 1000.0])
	quit()


func _report(cells: Array, parts: Array) -> void:
	var means := {}
	print("| Pareja | Juego | Gana la 1.ª | Mediana | Sin acabar | A 5 m o más |")
	print("|---|---|---|---|---|---|")
	for c in cells.size():
		var results := []
		var damage := {}
		for part: Dictionary in parts:
			results.append_array(part[str(c)]["results"])
			for key: String in part[str(c)]["damage"]:
				damage[key] = float(damage.get(key, 0.0)) + float(part[str(c)]["damage"][key])
		var score := 0.0
		var far := 0.0
		var open := 0
		var times := []
		for result: Dictionary in results:
			score += result["score"]
			far += result["far"]
			open += 1 if result["open"] else 0
			times.append(result["time"])
		times.sort()
		var rate := 100.0 * score / results.size()
		var median: float = times[times.size() / 2]
		var pair := "%s - %s" % [NAMES[cells[c][0][0]], NAMES[cells[c][0][1]]]
		means[pair] = means.get(pair, []) + [rate]
		print("| %s | %s | %.0f %%%s | %.1f s%s | %d | %.0f %% |" % [pair, String(cells[c][1]).to_upper(), rate,
				" ✗" if rate < 35.0 or rate > 65.0 else "", median, " ✗" if median < 15.0 or median > 40.0 else "", open,
				100.0 * far / results.size()])
		if OS.has_environment("DETAIL"):
			var keys := damage.keys()
			keys.sort()
			var line := PackedStringArray()
			for key: String in keys:
				line.append("%s %.0f" % [key, damage[key] / results.size()])
			print("    daño medio: " + ", ".join(line))
	for pair: String in means:
		var sum := 0.0
		for rate: float in means[pair]:
			sum += rate
		var mean: float = sum / means[pair].size()
		print("MEDIA %s: %.0f %%%s" % [pair, mean, " ✗" if mean < 40.0 or mean > 60.0 else ""])
