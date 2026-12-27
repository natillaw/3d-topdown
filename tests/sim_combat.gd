extends SceneTree
## godot --headless --path . -s res://tests/sim_combat.gd -- [semillas]
## Simulación de equilibrio (no es una prueba): un jugador que pelea bien y uno que solo aporrea
## el clic contra el espadachín de la arena, y duelos entre dos que pelean bien.

const REACTION := 0.22  # segundos que tarda en ver un aviso
const LIMIT := 90.0


## Jugador con guion. `skilled` lee avisos (parry, salto, apartarse) y usa las habilidades.
class Bot:
	var skilled := true
	var clicks := 0
	var seen := 0.0   # tiempo que lleva viendo el aviso actual
	var plan := ""    # respuesta elegida para este aviso
	var rng := RandomNumberGenerator.new()

	## foe: {pos, z, windup_left (-1 si no avisa), shape, reach, dir, open (no puede responder), id}
	func act(me: PlayerSim, foe: Dictionary, delta: float) -> Dictionary:
		var message := InputMessage.new()
		var to: Vector2 = foe["pos"] - me.position
		var distance := to.length()
		message.aim_dir = to.normalized()
		var actions := {}
		clicks += 1
		var click := clicks % 10 < 4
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
			if plan == "":
				var roll := rng.randf()
				plan = "parry" if roll < 0.45 else ("block" if roll < 0.65 else ("move" if roll < 0.85 else "jump"))
				if foe["shape"] == "circle":
					plan = "move"
			match plan:
				"parry":
					actions["dodge"] = left <= 0.1
				"block":
					actions["dodge"] = true
				"jump":
					actions["jump"] = left <= 0.25
				"move":
					var away: Vector2 = -to.normalized()
					if foe["shape"] == "line":
						away = (foe["dir"] as Vector2).orthogonal()
					elif foe["shape"] == "circle":
						away = (me.position - (foe["at"] as Vector2)).normalized()
					message.move_dir = away
			message.actions = actions
			return message.to_dict()
		if distance > 60.0:
			message.move_dir = to.normalized()
		var open: bool = foe["open"]
		if me.ultimate_charge >= 100.0 and distance < 160.0 and open:
			actions["ultimate"] = clicks % 2 == 0
		elif distance > 100.0 and distance < 175.0 and me.attack_cooldown_left("S1") <= 0.0:
			actions["s1"] = clicks % 2 == 0
		elif distance < 130.0 and me.attack_cooldown_left("S2") <= 0.0:
			actions["s2"] = clicks % 2 == 0
		elif distance < 200.0 and distance > 70.0 and me.attack_cooldown_left("S3") <= 0.0 and me.resource.get_current() >= 25.0:
			actions["s3"] = clicks % 2 == 0
		elif open and distance < 75.0 and me.attack_cooldown_left("M2") <= 0.0 and me.resource.get_current() >= 15.0:
			actions["m2"] = clicks % 2 == 0
		elif distance < 85.0:
			actions["basic"] = click
		message.actions = actions
		return message.to_dict()


func _enemy_view(enemy: EnemySim, me: PlayerSim) -> Dictionary:
	var view := {"pos": enemy.position, "windup_left": -1.0, "shape": "", "dir": enemy.attack_direction, "at": enemy.position,
		"threatens": false, "open": enemy.state == EnemySim.State.RECOVER or enemy.state == EnemySim.State.STUN}
	if enemy.state == EnemySim.State.TELEGRAPH:
		view["windup_left"] = float(enemy.current_attack["windup"]) - enemy.state_time
		view["shape"] = enemy.current_attack["shape"]
		view["threatens"] = enemy.threatens(me.position)
		if enemy.current_attack.has("leap") and "leap_target" in enemy:
			view["at"] = enemy.get("leap_target")
			view["shape"] = "circle"
			view["windup_left"] = float(view["windup_left"]) + float(enemy.current_attack["active"])
	return view


func _rival_view(rival: PlayerSim, me: PlayerSim) -> Dictionary:
	var view := {"pos": rival.position, "windup_left": -1.0, "shape": "cone", "dir": rival.attack_aim, "at": rival.position,
		"threatens": false, "open": rival.state == PlayerSim.AttackState.RECOVERY or rival.statuses.is_stunned()}
	if rival.state == PlayerSim.AttackState.WINDUP and not rival.current_skill.is_empty():
		view["windup_left"] = float(rival.current_skill["windup"]) - rival.state_time
		view["shape"] = "line" if rival.current_skill.get("shape", "") == "line" else "cone"
		view["threatens"] = me.position.distance_to(rival.position) <= rival.attack_range_now() + 14.0
	return view


func _bot(skilled: bool, seed_value: int) -> Bot:
	var bot := Bot.new()
	bot.skilled = skilled
	bot.rng.seed = seed_value
	return bot


## Una pelea contra el espadachín: {win, time, taken, events}.
func fight(seed_value: int, skilled: bool, stats: Dictionary) -> Dictionary:
	var server := LocalServer.new(seed_value)
	var me := server.world.player
	var enemy: EnemySim = server.world.enemies[0]
	var bot := _bot(skilled, seed_value)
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


func duel(seed_value: int, stats: Dictionary) -> Dictionary:
	var server := LocalServer.new(seed_value, true)
	server.join_rival()
	var a := server.players[0]
	var b := server.players[1]
	a.position = Vector2(400, 650)
	b.position = Vector2(560, 650)
	var bots := [_bot(true, seed_value), _bot(true, seed_value + 991)]
	for tick in int(LIMIT * 60.0):
		var state := server.tick_duel([bots[0].act(a, _rival_view(b, a), 1.0 / 60.0), bots[1].act(b, _rival_view(a, b), 1.0 / 60.0)])
		_count(stats, state["events"], a)
		if not a.alive or not b.alive:
			return {"win": a.alive, "time": tick / 60.0, "taken": 1.0 - a.health / a.max_health, "over": true}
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
			"parry", "blocked", "evaded":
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
	for spec: Array in [["Pelea bien contra el espadachín", true], ["Solo aporrea el clic", false]]:
		var stats := {}
		var results: Array = []
		for i in seeds:
			_rage = 0.0
			results.append(fight(100 + i, spec[1], stats))
		report(spec[0], results, stats)
	var stats := {}
	var results: Array = []
	for i in seeds:
		_rage = 0.0
		results.append(duel(500 + i, stats))
	report("Duelo igualado", results, stats)
	quit()
