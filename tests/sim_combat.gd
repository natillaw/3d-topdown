extends SceneTree
## godot --headless --path . -s res://tests/sim_combat.gd -- [semillas] [variantes] [base]
## Con `base` solo mide duelos iguales desde esa semilla.
## "variantes": qué juegos de KITS se miden ("1", "1,4"...); sin eso, el informe general.
## Simulación de equilibrio (no es una prueba): un jugador que pelea bien y uno que solo aporrea
## el clic contra el espadachín de la arena, y duelos entre dos que pelean bien.

const REACTION := 0.2   # segundos que tarda en ver un aviso
const LIMIT := 90.0


## Jugador con guion. `skilled` lee avisos (parry, apartarse) y usa las habilidades.
class Bot:
	var skilled := true
	var clicks := 0
	var seen := 0.0   # tiempo que lleva viendo el aviso actual
	var plan := ""    # respuesta elegida para este aviso
	var hold := 0     # ticks que quedan con el clic mantenido (golpe pesado)
	var kit := {}
	var pause := 0
	var strafe := 0.0
	var rhythm := 10  # ticks entre clics
	var rng := RandomNumberGenerator.new()

	## foe: {pos, z, windup_left (-1 si no avisa), shape, reach, dir, open (no puede responder), id}
	func act(me: PlayerSim, foe: Dictionary, delta: float) -> Dictionary:
		var message := InputMessage.new()
		message.kit = kit
		var to: Vector2 = foe["pos"] - me.position
		var distance := to.length()
		message.aim_dir = to.normalized()
		var actions := {}
		clicks += 1
		var click := clicks % rhythm < 4
		if not skilled:
			if distance > 55.0:
				message.move_dir = to.normalized()
			actions["basic"] = click and distance < 100.0
			message.actions = actions
			return message.to_dict()
		var left: float = foe["windup_left"]
		var threatened: bool = left >= 0.0 and foe["threatens"]
		if left >= 0.0:
			seen += delta
		else:
			seen = 0.0
			plan = ""
		if threatened and seen >= REACTION:
			if plan == "" and seen < REACTION + delta * 1.5 and kit["S1"] == "iron_counter" and rng.randf() < 0.6 and me.attack_cooldown_left("S1") <= 0.0 and me.resource.get_current() >= 20.0:
				plan = "counter"
			if plan == "":
				var roll := rng.randf()
				plan = "parry" if roll < 0.45 else ("block" if roll < 0.65 else "move")
				if foe["shape"] == "circle":
					plan = "move"
			match plan:
				"parry":
					actions["dodge"] = left <= 0.1
				"counter":
					actions["s1"] = left <= 0.4 and clicks % 2 == 0
				"block":
					actions["dodge"] = true
				"move":
					var away: Vector2 = -to.normalized()
					if foe["shape"] == "line":
						away = (foe["dir"] as Vector2).orthogonal()
					elif foe["shape"] == "circle":
						away = (me.position - (foe["at"] as Vector2)).normalized()
					message.move_dir = away
			message.actions = actions
			return message.to_dict()
		if foe["guard"] >= REACTION:
			if distance < 130.0:
				message.move_dir = -to.normalized()  # está en postura: se espera
			return message.to_dict()
		if distance > 52.0:
			message.move_dir = to.normalized()
		# No es una máquina: a ratos respira o se mueve de lado en vez de pegar.
		if clicks % 45 == 0:
			var mood := rng.randf()
			pause = 0 if mood < 0.6 else rng.randi_range(8, 24)
			strafe = 0.0 if mood < 0.8 else (1.0 if rng.randf() < 0.5 else -1.0)
		if pause > 0:
			pause -= 1
			message.move_dir = to.normalized().orthogonal() * strafe if strafe != 0.0 else -to.normalized()
			return message.to_dict()
		var open: bool = foe["open"]
		var opened: float = foe["opened"]
		var fury := me.resource.get_current()
		var pulse := clicks % 2 == 0
		if hold > 0:
			hold -= 1
			actions["basic"] = true
		elif _ready(me, "S3") and distance < (118.0 if kit["S3"] == "piercing_thrust" else 74.0) and (opened > 0.1 or (open and fury >= 60.0)):
			actions["s3"] = pulse
		elif opened <= 0.0 and kit["S1"] == "charge" and distance > 85.0 and distance < 190.0 and _ready(me, "S1"):
			actions["s1"] = pulse
		elif opened <= 0.0 and _ready(me, "S2") and (distance < 200.0 and fury < 75.0 if kit["S2"] == "war_cry" else distance < 80.0):
			actions["s2"] = pulse
		elif open and distance < 72.0 and _ready(me, "M2") and fury >= 35.0:
			hold = 34
			actions["basic"] = true
		elif distance < 85.0:
			actions["basic"] = click
		message.actions = actions
		return message.to_dict()

	func _ready(me: PlayerSim, slot: String) -> bool:
		return me.attack_cooldown_left(slot) <= 0.0 and me._afford_reason(slot).is_empty()


func _enemy_view(enemy: EnemySim, me: PlayerSim) -> Dictionary:
	var view := {"pos": enemy.position, "windup_left": -1.0, "shape": "", "dir": enemy.attack_direction, "at": enemy.position,
		"threatens": false, "open": enemy.state == EnemySim.State.RECOVER or enemy.state == EnemySim.State.STUN, "opened": enemy.opening.left, "guard": 0.0}
	if enemy.state == EnemySim.State.TELEGRAPH:
		view["windup_left"] = float(enemy.current_attack["windup"]) - enemy.state_time
		view["shape"] = enemy.current_attack["shape"]
		view["threatens"] = enemy.threatens(me.position)
		if enemy.current_attack.has("leap") and "leap_target" in enemy:
			view["at"] = enemy.get("leap_target")
			view["shape"] = "circle"
			view["windup_left"] = float(view["windup_left"]) + float(enemy.current_attack["active"])
		human(view, enemy)
	return view


## Ningún bot es perfecto: uno de cada seis avisos no lo ve a tiempo, y la mitad de las fintas se las cree (responde al amago).
static func human(view: Dictionary, enemy: EnemySim) -> void:
	if enemy.duel == null:
		return
	if enemy.duel.swings % 6 == 4:
		view["threatens"] = false
	var feint := float(enemy.current_attack.get("feint_at", 0.0))
	if feint > 0.0 and enemy.duel.swings % 2 == 0 and enemy.state_time < feint:
		view["windup_left"] = feint + 0.05 - enemy.state_time


func _rival_view(rival: PlayerSim, me: PlayerSim) -> Dictionary:
	var view := {"pos": rival.position, "windup_left": -1.0, "shape": "cone", "dir": rival.attack_aim, "at": rival.position,
		"threatens": false, "open": rival.state == PlayerSim.AttackState.RECOVERY or rival.helpless(), "opened": rival.opening.left,
		"guard": rival.state_time if rival.stance_active() else 0.0}
	if rival.state == PlayerSim.AttackState.ACTIVE and rival.current_skill.has("run"):
		view["windup_left"] = me.position.distance_to(rival.position) / 300.0
		view["shape"] = "line"
		view["threatens"] = true
	if rival.state == PlayerSim.AttackState.WINDUP and not rival.current_skill.is_empty():
		view["windup_left"] = float(rival.current_skill["windup"]) - rival.state_time
		view["shape"] = "line" if rival.current_skill.get("shape", "") == "line" else "cone"
		view["threatens"] = me.position.distance_to(rival.position) <= rival.attack_range_now() + 14.0
	return view


const KITS := [["charge", "war_cry", "piercing_thrust"], ["iron_counter", "war_cry", "piercing_thrust"],
		["charge", "ground_stomp", "piercing_thrust"], ["charge", "war_cry", "whirlwind"],
		["charge", "ground_stomp", "whirlwind"], ["iron_counter", "ground_stomp", "whirlwind"]]


func _kit(index: int) -> Dictionary:
	return {"S1": KITS[index][0], "S2": KITS[index][1], "S3": KITS[index][2]}


func _bot(skilled: bool, seed_value: int, kit := 0) -> Bot:
	var bot := Bot.new()
	bot.kit = _kit(kit)
	bot.skilled = skilled
	bot.rng.seed = seed_value
	bot.rhythm = bot.rng.randi_range(8, 13)
	return bot


## Una pelea contra el espadachín: {win, time, taken, events}.
## `life`: vida con la que empieza el bandido (1 = entera). Cada semilla cambia sitio y ritmo del clic.
func fight(seed_value: int, skilled: bool, stats: Dictionary, kit := 0, life := 1.0) -> Dictionary:
	var server := LocalServer.new(seed_value)
	var me := server.world.player
	var enemy: EnemySim = server.world.enemies[0]
	var bot := _bot(skilled, seed_value, kit)
	enemy.health *= life
	enemy.position += Vector2.from_angle(bot.rng.randf() * TAU) * bot.rng.randf_range(0.0, 90.0)
	var taken := 0.0
	var last := me.health
	for tick in int(LIMIT * 60.0):
		var state := server.tick(bot.act(me, _enemy_view(enemy, me), 1.0 / 60.0))
		taken += maxf(0.0, last - me.health)
		last = me.health
		_count(stats, state["events"], me)
		if not enemy.alive or not me.alive:
			return {"win": me.alive, "time": tick / 60.0, "taken": taken / me.max_health, "over": true}
	return {"win": false, "time": LIMIT, "taken": taken / me.max_health, "over": false}


## `swap` cambia los sitios; `kit_a` siempre es el del jugador 0, el primero que se procesa.
func duel(seed_value: int, stats: Dictionary, kit_a := 0, kit_b := 0, swap := false) -> Dictionary:
	var server := LocalServer.new(seed_value, true)
	server.join_rival()
	var a := server.players[0]
	var b := server.players[1]
	var bots := [_bot(true, seed_value, kit_a), _bot(true, seed_value + 991, kit_b)]
	var apart: float = bots[0].rng.randf_range(50.0, 130.0)
	a.position = Vector2(480 + (apart if swap else -apart), 650)
	b.position = Vector2(480 - (apart if swap else -apart), 650)
	for tick in int(LIMIT * 60.0):
		var state := server.tick_duel([bots[0].act(a, _rival_view(b, a), 1.0 / 60.0), bots[1].act(b, _rival_view(a, b), 1.0 / 60.0)])
		_count(stats, state["events"], a)
		if not a.alive or not b.alive:
			return {"win": a.alive, "draw": not a.alive and not b.alive, "time": tick / 60.0, "taken": 1.0 - a.health / a.max_health, "over": true}
	return {"win": false, "time": LIMIT, "taken": 0.0, "over": false}


## Daño por habilidad, usos, Furia ganada y gastada (solo del jugador 0).
var _rage := 0.0


func _count(stats: Dictionary, events: Array, me: PlayerSim) -> void:
	var now := me.resource.get_current()
	stats["gain"] = stats.get("gain", 0.0) + maxf(0.0, now - _rage)
	stats["spent"] = stats.get("spent", 0.0) + maxf(0.0, _rage - now)
	_rage = now
	for event: Dictionary in events:
		if int(event.get("who", 0)) != 0:
			continue
		match String(event["t"]):
			"skill":
				stats["use " + event["slot"]] = stats.get("use " + event["slot"], 0) + 1
			"hit":
				var slot := String(event.get("slot", "?"))
				stats["dmg " + slot] = stats.get("dmg " + slot, 0.0) + float(event["damage"])
			"parry", "blocked", "evaded", "counter", "opened":
				stats[event["t"]] = stats.get(event["t"], 0) + 1


func report(title: String, results: Array, stats: Dictionary) -> void:
	var wins := results.filter(func(r: Dictionary) -> bool: return r["win"]).size()
	var done := results.filter(func(r: Dictionary) -> bool: return r["over"])
	var times: Array = done.map(func(r: Dictionary) -> float: return r["time"])
	times.sort()
	var taken := 0.0
	for r: Dictionary in results:
		taken += r["taken"]
	var total := 0.0
	for r: Dictionary in results:
		total += r["time"]
	print("== %s: gana %d/%d · terminadas %d · duración mediana %.1f s (%.1f-%.1f) · vida perdida %d %%" % [title, wins,
			results.size(), done.size(), times[times.size() / 2] if times else -1.0, times[0] if times else -1.0,
			times[-1] if times else -1.0, int(100.0 * taken / results.size())])
	var keys := stats.keys()
	keys.sort()
	var line := PackedStringArray()
	for key: String in keys:
		line.append("%s=%.0f" % [key, stats[key]])
	var dps := PackedStringArray()
	for key: String in keys:
		if key.begins_with("dmg "):
			dps.append("%s %.1f/s" % [key.trim_prefix("dmg "), stats[key] / total])
	print("   " + " ".join(line))
	print("   DPS: " + ", ".join(dps))


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := int(args[0]) if args else 30
	if args.size() > 2:
		_mirror(seeds, int(args[2]))
		quit()
		return
	if args.size() > 1:
		for kit in args[1].split(","):
			_variant(int(kit), seeds)
		quit()
		return
	for spec: Array in [["Pelea bien contra el espadachín", true, 1.0], ["Solo aporrea el clic", false, 1.0],
			["Aporrea y el bandido empieza al 70 %", false, 0.7], ["Aporrea y el bandido empieza al 40 %", false, 0.4]]:
		var stats := {}
		var results: Array = []
		for i in seeds:
			_rage = 0.0
			results.append(fight(100 + i, spec[1], stats, 0, spec[2]))
		report(spec[0], results, stats)
	_mirror(seeds, 500)
	quit()


## Dos guerreros iguales, cada semilla con los dos sitios: el primero de la lista no debe tener ventaja.
func _mirror(seeds: int, base: int) -> void:
	var stats := {}
	var results: Array = []
	for i in seeds * 2:
		_rage = 0.0
		results.append(duel(base + i / 2, stats, 0, 0, i % 2 == 1))
	report("Duelo igualado", results, stats)
	var draws := results.filter(func(r: Dictionary) -> bool: return r.get("draw", false)).size()
	var won := results.filter(func(r: Dictionary) -> bool: return r["win"]).size()
	print("   gana el primero %d %% de %d decididos, %d empates" % [roundi(100.0 * won / (seeds * 2 - draws)), seeds * 2 - draws, draws])


## Un juego de variantes: contra el espadachín y contra el kit 0, por los dos lados.
func _variant(kit: int, seeds: int) -> void:
	var stats := {}
	var results: Array = []
	for i in seeds:
		_rage = 0.0
		results.append(fight(100 + i, true, stats, kit))
	report("PvE " + " + ".join(KITS[kit]), results, stats)
	var won := 0
	var lost := 0
	var used := {}
	for i in seeds * 2:
		var first := i % 2 == 0
		var got := duel(7000 + i / 2, used if first else {}, kit if first else 0, 0 if first else kit, i % 4 > 1)
		if not got["over"] or got["draw"]:
			continue
		if got["win"] == first:
			won += 1
		else:
			lost += 1
	print("   PvP contra el kit 0: %d %% de %d decididos, %d empates · %s" % [roundi(100.0 * won / maxi(1, won + lost)), won + lost, seeds * 2 - won - lost, used])
