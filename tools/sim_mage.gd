extends "res://tests/sim_combat.gd"
## godot --headless --path . -s res://tools/sim_mage.gd -- all|pve|masher|flee|group|pvp [semillas] [kit: a|b|...]
## Equilibrio del mago con bots (no es una prueba). "pve" juega bien: guarda distancia, rodea las columnas, busca línea
## de tiro, adelanta los tiros y combina sus hechizos. "masher" aporrea el clic casi quieto; "flee" huye y solo hace clic.
## "group": juega bien contra tres bandidos a la vez durante un minuto (nadie muere) y mide el daño.

const SETS := {"a": {"S1": "rime_nova", "S2": "arcane_vortex", "S3": "sky_meteor"},
		"b": {"S1": "ice_wall", "S2": "arcane_shield", "S3": "chain_lightning"},
		# Un solo cambio sobre "a", para saber cuál decide.
		"muro": {"S1": "ice_wall", "S2": "arcane_vortex", "S3": "sky_meteor"},
		"escudo": {"S1": "rime_nova", "S2": "arcane_shield", "S3": "sky_meteor"},
		"cadena": {"S1": "rime_nova", "S2": "arcane_vortex", "S3": "chain_lightning"}}


class Mage:
	var kit := {}
	var rng := RandomNumberGenerator.new()
	var clicks := 0
	var rhythm := 10
	var seen := 0.0
	var hold := 0
	var strafe := 1.0
	var last := Vector2.INF
	var speed := Vector2.ZERO
	var legs := BotBrain.new()  # solo para rodear obstáculos igual que los bots del juego

	func act(me: PlayerSim, foe: Dictionary, delta: float) -> Dictionary:
		var message := InputMessage.new()
		message.kit = kit
		var at: Vector2 = foe["pos"]
		if last != Vector2.INF:
			speed = speed.lerp((at - last) / delta, 0.2)
		last = at
		var to := at - me.position
		var distance := to.length()
		var lead := at + speed.limit_length(220.0) * (distance / 520.0)
		message.aim_dir = (lead - me.position).normalized()
		message.target_pos = at + speed.limit_length(220.0) * 0.35  # el vórtice y el meteoro, adonde va
		var actions := {}
		clicks += 1
		if clicks % 50 == 0 and rng.randf() < 0.4:
			strafe = -strafe
		# Moverse: lejos, de lado y sin dejarse arrinconar.
		var away := -to.normalized()
		var side := to.normalized().orthogonal() * strafe
		var move := Vector2.ZERO
		if distance < 170.0:
			move = away + side * 0.8
		elif distance > 250.0:
			move = to.normalized()
		else:
			move = side * 0.6
		var inner: Rect2 = me.world.bounds.grow(-110.0)
		if not inner.has_point(me.position):
			move = (me.world.bounds.get_center() - me.position).normalized() + side * 0.7
		# Con una columna en medio se sale de lado hasta volver a ver al rival.
		var sight: bool = me.world.clear_shot(me.position, at, 6.0)
		if not sight:
			var round_it := to.normalized().orthogonal()
			if not me.world.clear_shot(me.position + round_it * strafe * 50.0, at, 6.0) \
					and me.world.clear_shot(me.position - round_it * strafe * 50.0, at, 6.0):
				strafe = -strafe
			move = round_it * strafe + to.normalized() * (0.4 if distance > 170.0 else 0.0)
		message.move_dir = legs._steer(me.world, me, move.normalized())
		var left: float = foe["windup_left"]
		if left >= 0.0:
			seen += delta
		else:
			seen = 0.0
		var threatened: bool = left >= 0.0 and foe["threatens"] and seen >= REACTION
		if threatened:
			var out := (away + side).normalized()
			if foe["shape"] == "line":  # de una estocada se sale hacia un lado, no hacia atrás
				var across: Vector2 = (foe["dir"] as Vector2).orthogonal()
				side = across if across.dot(me.position - at) >= 0.0 else -across
				out = side
			message.move_dir = legs._steer(me.world, me, out)
			if left <= 0.16 and me.cooldown_dodge <= 0.0:
				message.move_dir = (side + away * 0.4).normalized()
				actions["dodge"] = true
		var pulse := clicks % 2 == 0
		var orbs: int = me.class_kit.orbs.size()
		var open: bool = foe["opened"] > 0.0 or foe["open"]
		var held: bool = not me.class_kit.vortices.is_empty()
		if hold > 0:
			hold -= 1
			actions["m2"] = true
			message.aim_dir = (at - me.position).normalized()
		elif not threatened or left > 0.4:
			# Juego con Cadena: primero abrir (muro sobre el rival, escudo pegado o rayo de tres orbes) y entonces la Cadena.
			var chain: bool = kit["S3"] == "chain_lightning"
			var mana: float = me.resource.get_current()
			var soon: bool = chain and me.attack_cooldown_left("S3") <= 1.5
			if distance < 100.0 and kit["S1"] == "rime_nova" and _ready(me, "S1"):
				actions["s1"] = pulse
			elif chain and foe["opened"] > 0.25 and distance < 290.0 and _ready(me, "S3"):
				actions["s3"] = pulse
			elif kit["S1"] == "ice_wall" and distance < 230.0 and foe["opened"] <= 0.0 and _ready(me, "S1") and (soon and mana >= 50.0 or mana >= 75.0):
				message.target_pos = lead
				message.aim_dir = (lead - me.position).normalized()
				actions["s1"] = pulse
			elif kit["S3"] == "sky_meteor" and held and _ready(me, "S3"):  # la combinación: meteoro sobre el vórtice
				message.target_pos = me.class_kit.vortices[0]["at"]
				actions["s3"] = pulse
			elif kit["S2"] == "arcane_vortex" and distance < 290.0 and _ready(me, "S2") and me.resource.get_current() >= 60.0:
				actions["s2"] = pulse
			elif kit["S2"] == "arcane_shield" and distance < 120.0 and _ready(me, "S2") and mana >= 55.0:
				actions["s2"] = pulse
			elif distance < 290.0 and _ready(me, "S3") and (chain and _no_opener(me) and mana >= 60.0 or not chain and (open or mana >= 65.0)):
				actions["s3"] = pulse
			elif sight and distance < 270.0 and distance > 90.0 and me.attack_cooldown_left("M2") <= 0.0 \
					and (orbs >= 3 or (orbs >= 2 and open and not chain)) and mana >= 12.0:
				if me.state == 0:  # con un dardo en marcha no entra: se espera a que acabe
					hold = 40
					actions["m2"] = true
			elif sight and distance < 270.0:
				actions["basic"] = clicks % rhythm < 4
		message.actions = actions
		return message.to_dict()

	## Sin nada con lo que abrir en los próximos segundos: la Cadena se tira sin más.
	func _no_opener(me: PlayerSim) -> bool:
		return me.attack_cooldown_left("S1") > 3.0 and me.attack_cooldown_left("S2") > 3.0 and me.class_kit.orbs.size() < 3

	func _ready(me: PlayerSim, slot: String) -> bool:
		return me.attack_cooldown_left(slot) <= 0.0 and me._afford_reason(slot).is_empty()


## El guerrero bueno además sale de las marcas del suelo y del remolino, y rodea el muro y las columnas.
class Reader extends Bot:
	var marked := 0.0
	var legs := BotBrain.new()

	func move(me: PlayerSim, mage: PlayerSim, data: Dictionary, delta: float) -> Dictionary:
		var message = InputMessage.from_dict(escape(me, mage, data, delta))
		message.move_dir = legs._steer(me.world, me, message.move_dir)
		return message.to_dict()

	func escape(me: PlayerSim, mage: PlayerSim, data: Dictionary, delta: float) -> Dictionary:
		var circles: Array = mage.class_kit.vortices + mage.class_kit.meteors.filter(func(m: Dictionary) -> bool: return not m["landed"])
		for circle: Dictionary in circles:
			var out: Vector2 = me.position - circle["at"]
			if out.length() > float(circle["radius"]) + 10.0:
				continue
			marked += delta
			if marked < REACTION:
				return data
			var message = InputMessage.from_dict(data)
			message.move_dir = out.normalized() if out.length() > 1.0 else Vector2.DOWN
			return message.to_dict()
		marked = 0.0
		for wall: Dictionary in mage.class_kit.walls:  # rodea el muro por el extremo más cercano
			if Geometry2D.segment_intersects_segment(me.position, mage.position, wall["a"], wall["b"]) != null:
				var end: Vector2 = wall["a"] if me.position.distance_to(wall["a"]) < me.position.distance_to(wall["b"]) else wall["b"]
				var past: Vector2 = end + (end - (wall["a"] + wall["b"]) * 0.5).normalized() * 45.0
				var message = InputMessage.from_dict(data)
				message.move_dir = (past - me.position).normalized()
				return message.to_dict()
		return data


func _mage(seed_value: int, set_name: String) -> Mage:
	var bot := Mage.new()
	bot.kit = SETS[set_name]
	bot.rng.seed = seed_value
	bot.rhythm = bot.rng.randi_range(8, 12)
	return bot


func _mage_fight(seed_value: int, how: String, stats: Dictionary, set_name: String) -> Dictionary:
	var server := LocalServer.new(seed_value)
	server._set_class(0, "mage")
	var me := server.world.player
	var enemy: EnemySim = server.world.enemies[0]
	var bot := _mage(seed_value, set_name)
	me.choose_kit(bot.kit)
	enemy.position += Vector2.from_angle(bot.rng.randf() * TAU) * bot.rng.randf_range(0.0, 90.0)
	var taken := 0.0
	var health := me.health
	var clicks := 0
	for tick in int(LIMIT * 60.0):
		var data := bot.act(me, _enemy_view(enemy, me), 1.0 / 60.0)
		if how != "pve":  # solo clic: "masher" avanza hasta tener alcance y se planta; "flee" además se aleja siempre
			var message := InputMessage.new()
			clicks += 1
			message.kit = bot.kit
			var to := enemy.position - me.position
			message.aim_dir = to.normalized()
			message.target_pos = enemy.position
			if to.length() > 270.0:
				message.move_dir = message.aim_dir
			elif how == "flee" and to.length() < 250.0:
				var back := -message.aim_dir
				if not me.world.bounds.grow(-90.0).has_point(me.position + back * 60.0):  # no quedarse en la pared
					back = (back.orthogonal() + (me.world.bounds.get_center() - me.position).normalized()).normalized()
				message.move_dir = bot.legs._steer(me.world, me, back)
			message.actions = {"basic": clicks % bot.rhythm < 4}
			data = message.to_dict()
		var state := server.tick(data)
		taken += maxf(0.0, health - me.health)
		health = me.health
		_count(stats, state["events"], me)
		# Cuánto va seco de maná y cuántos dardos le salen flojos por tirarlos retrocediendo.
		stats["ticks"] = stats.get("ticks", 0) + 1
		if me.resource.get_current() < 15.0:
			stats["seco"] = stats.get("seco", 0) + 1
		for event: Dictionary in state["events"]:
			if String(event["t"]) == "strike" and String(event["id"]) == "arcane_darts":
				stats["dardos"] = stats.get("dardos", 0) + 1
				if bool(me.current_skill.get("weak", false)):
					stats["flojos"] = stats.get("flojos", 0) + 1
		if not enemy.alive or not me.alive:
			return {"win": me.alive, "time": tick / 60.0, "taken": taken / me.max_health, "over": true}
	return {"win": false, "time": LIMIT, "taken": taken / me.max_health, "over": false}


func _mage_duel(seed_value: int, stats: Dictionary, set_name: String, swap: bool) -> Dictionary:
	var server := LocalServer.new(seed_value, true)
	server.join_rival()
	server._set_class(0, "mage")
	var a := server.players[0]
	var b := server.players[1]
	var mage := _mage(seed_value, set_name)
	a.choose_kit(mage.kit)
	var warrior := Reader.new()
	warrior.kit = _kit(seed_value % 2 * 4)
	warrior.rng.seed = seed_value + 991
	warrior.rhythm = warrior.rng.randi_range(8, 13)
	var apart: float = mage.rng.randf_range(80.0, 150.0)
	a.position = Vector2(480 + (apart if swap else -apart), 650)
	b.position = Vector2(480 - (apart if swap else -apart), 650)
	for tick in int(LIMIT * 60.0):
		var first := mage.act(a, _rival_view(b, a), 1.0 / 60.0)
		var second := warrior.move(b, a, warrior.act(b, _rival_view(a, b), 1.0 / 60.0), 1.0 / 60.0)
		var state := server.tick_duel([first, second])
		_count(stats, state["events"], a)
		if not a.alive or not b.alive:
			return {"win": a.alive, "draw": not a.alive and not b.alive, "time": tick / 60.0, "taken": 1.0 - a.health / a.max_health, "over": true}
	return {"win": false, "time": LIMIT, "taken": 0.0, "over": false}


## Lo que pide el equilibrio: victorias, mediana del tiempo en las ganadas y parte del daño hecha con los básicos.
func _summary(results: Array, stats: Dictionary) -> void:
	var times: Array = results.filter(func(r: Dictionary) -> bool: return r["win"]).map(func(r: Dictionary) -> float: return r["time"])
	times.sort()
	var total := 0.0
	for key: String in stats:
		if key.begins_with("dmg "):
			total += stats[key]
	print("   >> victorias %d/%d · mediana al ganar %.1f s · básicos %d %% · rayo %d %%" % [times.size(), results.size(),
			times[times.size() / 2] if times else -1.0, roundi(100.0 * stats.get("dmg M1", 0.0) / maxf(total, 1.0)),
			roundi(100.0 * stats.get("dmg M2", 0.0) / maxf(total, 1.0))])
	if stats.has("ticks"):
		print("   >> maná bajo 15: %d %% del tiempo · dardos flojos %d %%" % [roundi(100.0 * stats.get("seco", 0) / float(stats["ticks"])),
				roundi(100.0 * stats.get("flojos", 0) / maxf(stats.get("dardos", 0), 1.0))])


## Tres bandidos a la vez, un minuto, sin que muera nadie: cuánto daño mete cada juego contra un grupo.
func _mage_group(seed_value: int, stats: Dictionary, set_name: String) -> float:
	var server := LocalServer.new(seed_value)
	server._set_class(0, "mage")
	var me := server.world.player
	var bot := _mage(seed_value, set_name)
	me.choose_kit(bot.kit)
	var first: EnemySim = server.world.enemies[0]
	for i in 2:
		server.world.add_enemy(first.def_id, first.position + Vector2(90.0 * (1 - 2 * i), 30.0 + bot.rng.randf_range(0.0, 40.0)))
	var total := 0.0
	for tick in int(60.0 * 60.0):
		me.health = me.max_health
		var near: EnemySim = null
		for enemy: EnemySim in server.world.enemies:
			enemy.health = enemy.max_health
			if near == null or enemy.position.distance_squared_to(me.position) < near.position.distance_squared_to(me.position):
				near = enemy
		var state := server.tick(bot.act(me, _enemy_view(near, me), 1.0 / 60.0))
		_count(stats, state["events"], me)
		for event: Dictionary in state["events"]:
			if String(event["t"]) == "hit" and int(event.get("who", 0)) == 0:
				total += float(event["damage"])
	return total


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args else "all"
	var seeds := int(args[1]) if args.size() > 1 else 30
	var set_name: String = args[2] if args.size() > 2 else "a"
	for how: String in ["pve", "masher", "flee"] if mode == "all" else [mode]:
		var stats := {}
		var results: Array = []
		if how == "group":
			var total := 0.0
			for i in seeds:
				_rage = 100.0
				total += _mage_group(100 + i, stats, set_name)
			var parts := PackedStringArray()
			for key: String in stats:
				if key.begins_with("dmg "):
					parts.append("%s %.0f" % [key.trim_prefix("dmg "), stats[key] / seeds])
			print("== Mago contra 3 bandidos, kit %s: %.0f de daño por minuto (%s)" % [set_name, total / seeds, ", ".join(parts)])
			continue
		for i in seeds:
			_rage = 100.0
			if how == "pvp":
				results.append(_mage_duel(500 + i / 2, stats, set_name, i % 2 == 1))
			else:
				results.append(_mage_fight(100 + i, how, stats, set_name))
		report("Mago %s, kit %s" % [how, set_name], results, stats)
		_summary(results, stats)
	quit()
