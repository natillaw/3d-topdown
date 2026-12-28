extends "res://tests/sim_combat.gd"
## godot --headless --path . -s res://tests/sim_rogue.gd -- <pregunta> [peleas]
## Equilibrio del pícaro (no es una prueba). Preguntas: bandido, bandido_b, aporrea, guerrero, guerrero_aporrea,
## duelo, duelo_b.

const RA := {"S1": "rog_shadow_step", "S2": "rog_venom", "S3": "rog_throat"}
const RB := {"S1": "rog_anchor", "S2": "rog_smoke", "S3": "rog_dance"}


class RogueBot extends Bot:
	var roll_at := 0.1  # con cuánto aviso por delante rueda: varía de una vez a otra, como una persona
	func act(me: PlayerSim, foe: Dictionary, delta: float) -> Dictionary:
		var message := InputMessage.new()
		message.hero = "rogue"
		message.kit = kit
		var to: Vector2 = foe["pos"] - me.position
		var distance := to.length()
		message.aim_dir = to.normalized()
		var actions := {}
		clicks += 1
		var click := clicks % rhythm < 4
		if not skilled:
			if distance > 50.0:
				message.move_dir = to.normalized()
			actions["basic"] = click and distance < 80.0
			message.actions = actions
			return message.to_dict()
		var left: float = foe["windup_left"]
		if left >= 0.0:
			seen += delta
		else:
			seen = 0.0
			plan = ""
		var pulse := clicks % 2 == 0
		if left >= 0.0 and foe["threatens"] and seen >= REACTION:
			if plan == "":
				var roll := rng.randf()
				plan = "roll" if roll < 0.65 else "move"
				if foe["shape"] == "circle":
					plan = "move"
				roll_at = rng.randf_range(0.04, 0.34)  # unas veces tarde, otras pronto: no siempre esquiva
			var away: Vector2 = -to.normalized()
			if foe["shape"] == "line":
				away = (foe["dir"] as Vector2).orthogonal()
			elif foe["shape"] == "circle":
				away = (me.position - (foe["at"] as Vector2)).normalized()
			match plan:
				"roll":
					actions["dodge"] = left <= roll_at
					message.move_dir = to.normalized()  # atraviesa y sale a su espalda
				"move":
					message.move_dir = away
			message.actions = actions
			return message.to_dict()
		if distance > 48.0:
			message.move_dir = to.normalized()
		else:
			message.move_dir = to.normalized().orthogonal()  # busca la espalda
		if clicks % 45 == 0:
			var mood := rng.randf()
			pause = 0 if mood < 0.6 else rng.randi_range(8, 24)
		if pause > 0:
			pause -= 1
			message.move_dir = -to.normalized()
			return message.to_dict()
		var opened: float = foe["opened"]
		var energy := me.resource.get_current()
		if hold > 0:
			hold -= 1
			actions["basic"] = true
		elif _ready(me, "S3") and distance < 66.0 and (opened > 0.1 or foe["open"] or rng.randf() < 0.03):
			actions["s3"] = pulse
		elif _ready(me, "S2") and distance < 90.0 and (kit["S2"] != "rog_smoke" or foe["open"]):
			actions["s2"] = pulse
		elif _ready(me, "S1") and distance < 200.0 and (distance > 70.0 or foe["open"]):
			actions["s1"] = pulse
		elif distance > 60.0 and distance < 120.0 and energy >= 45.0 and _ready(me, "M2"):
			hold = 30
			actions["basic"] = true
		elif distance < 75.0:
			actions["basic"] = click
		message.actions = actions
		return message.to_dict()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var what: String = args[0] if args.size() > 0 else "bandido"
	var count := int(args[1]) if args.size() > 1 else 30
	var wins := 0
	var draws := 0
	var unfinished := 0
	var times: Array = []
	var taken := 0.0
	var damage := {}
	for i in count:
		var seed_value := 101 + i * 7
		var out: Dictionary
		match what:
			"bandido":
				out = rogue_fight(seed_value, true, RA, damage)
			"bandido_b":
				out = rogue_fight(seed_value, true, RB, damage)
			"aporrea":
				out = rogue_fight(seed_value, false, RA, damage)
			"guerrero":
				out = fight(seed_value, true, _stats(), 0)
			"guerrero_aporrea":
				out = fight(seed_value, false, _stats(), 0)
			"duelo":
				out = rogue_duel(seed_value, RA, 0, i % 2 == 1)
			"duelo_b":
				out = rogue_duel(seed_value, RB, 0, i % 2 == 1)
			"duelo_muro":
				out = rogue_duel(seed_value, RA, 5, i % 2 == 1)
		wins += 1 if out["win"] else 0
		draws += 1 if out.get("draw", false) else 0
		unfinished += 0 if out["over"] else 1
		times.append(out["time"])
		taken += out["taken"]
	times.sort()
	print("SIM %s n=%d victorias=%d (%.0f %%) empates=%d sin_acabar=%d tiempo_mediano=%.1f s vida_perdida=%.0f %%" % [
			what, count, wins, 100.0 * wins / count, draws, unfinished, times[times.size() / 2], 100.0 * taken / count])
	if not damage.is_empty():
		var sum := 0.0
		for id: String in damage:
			sum += damage[id]
		for id: String in damage:
			print("  %s %.0f %%" % [id, 100.0 * damage[id] / sum])
	quit()


func _stats() -> Dictionary:
	return {"damage": {}, "uses": {}, "gained": 0.0, "spent": 0.0, "last": -1.0, "parry": 0, "blocked": 0, "counter": 0}


func _rogue(seed_value: int, skilled: bool, kit: Dictionary) -> RogueBot:
	var bot := RogueBot.new()
	bot.kit = kit
	bot.skilled = skilled
	bot.rng.seed = seed_value
	bot.rhythm = bot.rng.randi_range(8, 13)
	return bot


func rogue_fight(seed_value: int, skilled: bool, kit: Dictionary, damage: Dictionary) -> Dictionary:
	var server := LocalServer.new(seed_value)
	var me := server.world.player
	var enemy: EnemySim = server.world.enemies[0]
	var bot := _rogue(seed_value, skilled, kit)
	enemy.position += Vector2.from_angle(bot.rng.randf() * TAU) * bot.rng.randf_range(0.0, 90.0)
	var taken := 0.0
	var last := -1.0
	var enemy_last := enemy.health
	for tick in int(LIMIT * 60.0):
		var state := server.tick(bot.act(me, _enemy_view(enemy, me), 1.0 / 60.0))
		if last >= 0.0:
			taken += maxf(0.0, last - me.health)
		last = me.health
		var direct := 0.0
		for event: Dictionary in state["events"]:
			if event["t"] == "hit":
				damage[event["id"]] = float(damage.get(event["id"], 0.0)) + float(event["damage"])
				direct += float(event["damage"])
		if enemy_last - enemy.health - direct > 0.001:  # lo que no viene de un golpe es el veneno
			damage["rog_veneno"] = float(damage.get("rog_veneno", 0.0)) + enemy_last - enemy.health - direct
		enemy_last = enemy.health
		if not enemy.alive or not me.alive:
			return {"win": me.alive, "time": tick / 60.0, "taken": taken / me.max_health, "over": true}
	return {"win": false, "time": LIMIT, "taken": taken / me.max_health, "over": false}


## El pícaro es el jugador 0 salvo con `swap` (cambia también el orden de proceso). "win" = gana el pícaro.
func rogue_duel(seed_value: int, kit: Dictionary, warrior_kit: int, swap: bool) -> Dictionary:
	var server := LocalServer.new(seed_value, true)
	server.join_rival()
	var rogue := server.players[1 if swap else 0]
	var warrior := server.players[0 if swap else 1]
	var bot := _rogue(seed_value, true, kit)
	var other := _bot(true, seed_value + 991, warrior_kit)
	var apart := bot.rng.randf_range(50.0, 130.0)
	rogue.position = Vector2(480 - apart, 650)
	warrior.position = Vector2(480 + apart, 650)
	for tick in int(LIMIT * 60.0):
		var mine := bot.act(rogue, _rival_view(warrior, rogue), 1.0 / 60.0)
		var theirs := other.act(warrior, _rival_view(rogue, warrior), 1.0 / 60.0)
		server.tick_duel([theirs, mine] if swap else [mine, theirs])
		if not rogue.alive or not warrior.alive:
			return {"win": rogue.alive, "draw": not rogue.alive and not warrior.alive, "time": tick / 60.0,
					"taken": 1.0 - rogue.health / rogue.max_health, "over": true}
	return {"win": rogue.health / rogue.max_health > warrior.health / warrior.max_health, "time": LIMIT,
			"taken": 1.0 - rogue.health / rogue.max_health, "over": false}
