extends SceneTree
## godot --headless --path . -s res://tests/sim_archer.gd -- [duelos] [pve,mash,flee,warrior,pvp] [semilla] [habilidades, p. ej. arc_blast,arc_rain]
## Balance del arquero con bots. El arquero guarda 5-7 m, se mueve de lado, adelanta el tiro y suelta el tensado
## con un error de ±0,08 s (una persona no acierta siempre el punto). El guerrero es el bot de tests/sim_combat.gd,
## que además ve venir las flechas como cualquier otro aviso.

const Warrior := preload("res://tests/sim_combat.gd")
const LIMIT := 90.0
const DT := 1.0 / 60.0

var swaps := PackedStringArray()  # variantes que sustituyen a las de gancho, marca y perforante


class Archer:
	var rng := RandomNumberGenerator.new()
	var mash := false
	var flee := false    # además de aporrear, rodea la arena sin parar y salta si le alcanzan
	var clicks := 0
	var waited := 0.0
	var resting := false  # recuperando el aliento: sin flechas rápidas
	var focus_log: Array = []
	var seen := 0.0
	var hold := 0.0      # segundos que aún se mantiene el tensado
	var side := 1.0
	var last := Vector2.INF
	var drift := Vector2.ZERO  # velocidad del rival, suavizada
	var kit := {}

	func act(me: PlayerSim, foe: Dictionary) -> Dictionary:
		var message := InputMessage.new()
		message.hero = "archer"
		message.kit = kit
		clicks += 1
		var pos: Vector2 = foe["pos"]
		if last != Vector2.INF:
			drift = drift.lerp((pos - last) / DT, 0.15).limit_length(220.0)
		last = pos
		var to := pos - me.position
		var distance := to.length()
		var lead := pos + drift * clampf(distance / 850.0, 0.0, 0.5)
		message.aim_dir = (lead - me.position).normalized()
		message.target_pos = lead
		var actions := {}
		if flee:
			var out: Vector2 = -to.normalized()
			var around: Vector2 = to.orthogonal().normalized() * side
			var run: Vector2 = around + out * (1.2 if distance < 230.0 else -0.4 if distance > 270.0 else 0.0)
			var room: Rect2 = me.world.bounds.grow(-140.0)
			if not room.has_point(me.position):
				var home: Vector2 = (me.world.bounds.get_center() - me.position).normalized()
				if around.dot(home) < -0.2:
					side = -side
				run += home * 1.6
			message.move_dir = run.normalized()
			actions["basic"] = clicks % 8 < 4
			actions["dodge"] = distance < 80.0 and me.cooldown_dodge <= 0.0 and clicks % 2 == 0
			message.actions = actions
			return message.to_dict()
		if mash:
			actions["basic"] = clicks % 8 < 4
			if distance > 270.0:
				message.move_dir = to.normalized()
			message.actions = actions
			return message.to_dict()
		var left: float = foe["windup_left"]
		var threatened: bool = left >= 0.0 and foe["threatens"]
		seen = seen + DT if left >= 0.0 else 0.0
		if clicks % 70 == 0 and rng.randf() < 0.5:
			side = -side
		# Sitio: 5-7 m, de lado; si hay pared cerca, hacia el centro.
		var away := -to.normalized()
		var move := to.orthogonal().normalized() * side
		if distance < 200.0:
			move = (away + move * 0.6).normalized()
		elif distance > 280.0:
			move = (to.normalized() + move * 0.4).normalized()
		if not me.world.bounds.grow(-110.0).has_point(me.position):
			var home: Vector2 = (me.world.bounds.get_center() - me.position).normalized()
			move = (move + home * 1.4).normalized()
		message.move_dir = move
		if threatened and seen >= Warrior.REACTION and left <= 0.3 and distance < 170.0 and me.cooldown_dodge <= 0.0:
			actions["dodge"] = clicks % 2 == 0
			message.move_dir = (away + to.orthogonal().normalized() * side).normalized() if distance > 45.0 else away
		if threatened and seen >= Warrior.REACTION and foe["shape"] == "line":
			var across: Vector2 = (foe["dir"] as Vector2).orthogonal()
			message.move_dir = across if across.dot(me.position - pos) >= 0.0 else -across
		var pulse := clicks % 2 == 0
		var focus := me.resource.get_current()
		focus_log.append(focus)
		if focus < 25.0:
			resting = true
		elif focus > 55.0:
			resting = false
		var opened: float = foe["opened"]
		var winded: bool = me.class_kit.get("winded") == true
		if hold > 0.0:
			# El tensado solo cuenta desde que la cuerda está cogida; si no llega a cogerla, lo deja.
			waited += DT
			if me.state == PlayerSim.AttackState.WINDUP and me.current_skill.get("id", "") == "arc_draw":
				hold -= DT
			if waited > 2.0:
				hold = 0.0
			actions["basic"] = hold > 0.0
		elif distance < 85.0 and _ready(me, "S1"):
			actions["s1"] = pulse
			# El gancho, lejos y hacia el centro; el rebufo, apuntando al rival.
			if me.loadout["S1"]["id"] == "arc_grapple":
				var spot: Vector2 = me.position + (away * 1.0 + (me.world.bounds.get_center() - me.position).normalized()).normalized() * 250.0
				message.aim_dir = (spot - me.position).normalized()
				message.target_pos = spot
		elif _ready(me, "S3") and distance < 310.0 and (opened > 0.15 or focus >= 70.0):
			actions["s3"] = pulse
		elif _ready(me, "S2") and distance < (300.0 if me.loadout["S2"]["id"] == "arc_mark" else 200.0) and opened <= 0.0:
			actions["s2"] = pulse
			if me.loadout["S2"]["id"] == "arc_snare":
				message.target_pos = me.position.lerp(pos, 0.5)
		elif _ready(me, "M2") and not winded and (not resting or focus >= 40.0) and distance > 110.0 and distance < 320.0 and not threatened:
			hold = 0.62 + rng.randfn(0.0, 0.08)
			waited = 0.0
			actions["basic"] = true
		elif distance < 270.0 and not resting:
			actions["basic"] = clicks % 22 < 4
		message.actions = actions
		return message.to_dict()

	func _ready(me: PlayerSim, slot: String) -> bool:
		return me.attack_cooldown_left(slot) <= 0.0 and me._afford_reason(slot).is_empty()


func _archer(seed_value: int, mash := false, flee := false) -> Archer:
	var bot := Archer.new()
	bot.rng.seed = seed_value + 17
	bot.mash = mash
	bot.flee = flee
	bot.kit = {"S1": "arc_grapple", "S2": "arc_mark", "S3": "arc_pierce"}
	for id: String in swaps:
		bot.kit[{"arc_blast": "S1", "arc_snare": "S2", "arc_rain": "S3"}[id]] = id
	return bot


func _warrior(seed_value: int) -> Object:
	var bot: Object = Warrior.Bot.new()
	bot.kit = {"S1": "charge", "S2": "war_cry", "S3": "piercing_thrust"}
	bot.rng.seed = seed_value
	bot.rhythm = bot.rng.randi_range(8, 13)
	return bot


func _enemy_view(enemy: EnemySim, me: PlayerSim) -> Dictionary:
	var view := {"pos": enemy.position, "windup_left": -1.0, "shape": "", "dir": enemy.attack_direction, "at": enemy.position,
		"threatens": false, "open": enemy.state == EnemySim.State.RECOVER or enemy.state == EnemySim.State.STUN, "opened": enemy.opening.left, "guard": 0.0}
	if enemy.state == EnemySim.State.TELEGRAPH:
		view["windup_left"] = float(enemy.current_attack["windup"]) - enemy.state_time
		view["shape"] = enemy.current_attack["shape"]
		view["threatens"] = enemy.threatens(me.position)
		if enemy.current_attack.has("leap"):
			view["at"] = enemy.leap_target
			view["shape"] = "circle"
			view["windup_left"] = float(view["windup_left"]) + float(enemy.current_attack["active"])
		Warrior.human(view, enemy)
	return view


## Lo que ve un jugador del otro, más las flechas que vienen hacia él.
func _rival_view(rival: PlayerSim, me: PlayerSim) -> Dictionary:
	var view := {"pos": rival.position, "windup_left": -1.0, "shape": "cone", "dir": rival.attack_aim, "at": rival.position,
		"threatens": false, "open": rival.state == PlayerSim.AttackState.RECOVERY or rival.helpless(), "opened": rival.opening.left,
		"guard": rival.state_time if rival.stance_active() else 0.0}
	if rival.state == PlayerSim.AttackState.ACTIVE and rival.current_skill.has("run"):
		view.merge({"windup_left": me.position.distance_to(rival.position) / 300.0, "shape": "line", "threatens": true}, true)
	elif rival.state == PlayerSim.AttackState.WINDUP and not rival.current_skill.is_empty() and rival.class_id == "warrior":
		view["windup_left"] = float(rival.current_skill["windup"]) - rival.state_time
		view["shape"] = "line" if rival.current_skill.get("shape", "") == "line" else "cone"
		view["threatens"] = me.position.distance_to(rival.position) <= rival.attack_range_now() + 14.0
	for arrow: Object in me.world.projectiles:
		if arrow.owner == me:
			continue
		var to: Vector2 = me.position - arrow.position
		var ahead := to.dot(arrow.direction)
		if ahead > 0.0 and ahead < arrow.range_left + 20.0 and absf(to.dot(arrow.direction.orthogonal())) < 24.0:
			view.merge({"windup_left": ahead / arrow.speed, "shape": "line", "dir": arrow.direction, "threatens": true}, true)
	return view


func _count(stats: Dictionary, events: Array, who: int) -> void:
	for event: Dictionary in events:
		if int(event.get("who", 0)) != who:
			continue
		match String(event["t"]):
			"hit":
				var key := "dmg " + String(event.get("id", "?"))
				stats[key] = stats.get(key, 0.0) + float(event["damage"])
			"parry", "blocked", "evaded", "opened", "hurt":
				stats[event["t"]] = stats.get(event["t"], 0) + 1


## Por dónde anda la concentración del arquero.
func _pulse(stats: Dictionary, me: PlayerSim) -> void:
	if me.class_id != "archer":
		return
	var left := me.resource.get_current()
	stats["ticks"] = stats.get("ticks", 0) + 1
	stats["low"] = stats.get("low", 0) + (1 if left < 30.0 else 0)
	stats["high"] = stats.get("high", 0) + (1 if left > 80.0 else 0)
	stats["winded"] = stats.get("winded", 0) + (1 if me.class_kit.get("winded") == true else 0)


## Contra el espadachín. `hero`: "archer", "mash", "flee" o "warrior".
func _fight(seed_value: int, hero: String, stats: Dictionary) -> Dictionary:
	var server := LocalServer.new(seed_value)
	var me := server.world.player
	var enemy: EnemySim = server.world.enemies[0]
	var bot: Object = _warrior(seed_value) if hero == "warrior" else _archer(seed_value, hero == "mash", hero == "flee")
	enemy.position += Vector2.from_angle(bot.rng.randf() * TAU) * bot.rng.randf_range(0.0, 90.0)
	var taken := 0.0
	var last := me.health
	var far := 0
	for tick in int(LIMIT * 60.0):
		var message: Dictionary = bot.act(me, _enemy_view(enemy, me), DT) if hero == "warrior" else bot.act(me, _enemy_view(enemy, me))
		var state := server.tick(message)
		if tick == 0:
			last = me.health
		taken += maxf(0.0, last - me.health)
		last = me.health
		var apart := me.position.distance_to(enemy.position)
		far += 1 if apart >= 200.0 else 0
		_count(stats, state["events"], 0)
		_pulse(stats, me)
		if not enemy.alive or not me.alive:
			return {"win": me.alive, "time": tick / 60.0, "taken": taken / me.max_health, "over": true, "far": float(far) / (tick + 1), "health": me.max_health}
	return {"win": false, "time": LIMIT, "taken": taken / me.max_health, "over": false, "far": float(far) / (LIMIT * 60.0), "health": me.max_health}


## Arquero contra guerrero; `swap` cambia los sitios.
func _duel(seed_value: int, stats: Dictionary, swap: bool) -> Dictionary:
	var server := LocalServer.new(seed_value, true)
	server.join_rival()
	var a := server.players[0]
	var b := server.players[1]
	var archer := _archer(seed_value)
	var warrior: Object = _warrior(seed_value + 991)
	var idle := InputMessage.new()
	idle.hero = "archer"
	server.tick_duel([idle.to_dict(), InputMessage.new().to_dict()])
	var apart: float = archer.rng.randf_range(60.0, 180.0)
	a.position = Vector2(480 + (apart if swap else -apart), 650)
	b.position = Vector2(480 - (apart if swap else -apart), 650)
	a.health = a.max_health
	b.health = b.max_health
	var far := 0
	for tick in int(LIMIT * 60.0):
		var state := server.tick_duel([archer.act(a, _rival_view(b, a)), warrior.act(b, _rival_view(a, b), DT)])
		_count(stats, state["events"], 0)
		_pulse(stats, a)
		far += 1 if a.position.distance_to(b.position) >= 200.0 else 0
		if not a.alive or not b.alive:
			return {"win": a.alive and not b.alive, "draw": not a.alive and not b.alive, "time": tick / 60.0,
					"taken": 1.0 - a.health / a.max_health, "over": true, "far": float(far) / (tick + 1), "health": a.max_health}
	return {"win": false, "draw": false, "time": LIMIT, "taken": 1.0 - a.health / a.max_health, "over": false,
			"left": [a.health / a.max_health, b.health / b.max_health], "far": float(far) / (LIMIT * 60.0), "health": a.max_health}


func _report(title: String, results: Array, stats: Dictionary) -> void:
	var wins := results.filter(func(r: Dictionary) -> bool: return r["win"]).size()
	var done := results.filter(func(r: Dictionary) -> bool: return r["over"])
	var times: Array = done.map(func(r: Dictionary) -> float: return r["time"])
	times.sort()
	var taken := 0.0
	var total := 0.0
	var far := 0.0
	for r: Dictionary in results:
		taken += r["taken"]
		total += r["time"]
		far += r["far"]
	var draws := results.filter(func(r: Dictionary) -> bool: return r.get("draw", false)).size()
	print("== %s: gana %d/%d · terminadas %d · empates %d · mediana %.1f s (%.1f-%.1f) · vida perdida %d %% · a 5 m o más %d %% · vida %d" % [
			title, wins, results.size(), done.size(), draws, times[times.size() / 2] if times else -1.0, times[0] if times else -1.0,
			times[-1] if times else -1.0, int(100.0 * taken / results.size()), int(100.0 * far / results.size()), int(results[0]["health"])])
	var line := PackedStringArray()
	var damage := 0.0
	if stats.has("ticks"):
		var ticks := float(stats["ticks"])
		print("   concentración: bajo 30 %d %% · sobre 80 %d %% · sin pulso %d %%" % [int(100.0 * stats["low"] / ticks), int(100.0 * stats["high"] / ticks), int(100.0 * stats["winded"] / ticks)])
	for key: String in ["ticks", "low", "high", "winded"]:
		stats.erase(key)
	var keys := stats.keys()
	keys.sort()
	for key: String in keys:
		if key.begins_with("dmg "):
			damage += stats[key]
			line.append("%s %.1f/s" % [key.trim_prefix("dmg "), stats[key] / total])
		else:
			line.append("%s=%d" % [key, stats[key]])
	print("   DPS %.1f · básicos %d %% · %s" % [damage / total, roundi(100.0 * stats.get("dmg arc_quick", 0.0) / maxf(damage, 1.0)), " · ".join(line)])




func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var count := int(args[0]) if args else 30
	var modes: PackedStringArray = (args[1] if args.size() > 1 else "pve,mash,warrior,pvp").split(",")
	var base := int(args[2]) if args.size() > 2 else 100
	if args.size() > 3:
		swaps = args[3].split(",")
	for mode: String in modes:
		var stats := {}
		var results: Array = []
		for i in count:
			results.append(_duel(base + i / 2, stats, i % 2 == 1) if mode == "pvp" else _fight(base + i, "archer" if mode == "pve" else mode, stats))
		_report({"pve": "Arquero contra el espadachín", "mash": "Arquero que solo aporrea el clic",
				"warrior": "Guerrero contra el espadachín", "flee": "Arquero que huye y solo hace clic",
				"pvp": "Arquero contra guerrero"}[mode], results, stats)
	quit()
