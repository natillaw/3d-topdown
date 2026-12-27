class_name LocalServer
extends RefCounted
## Servidor autoritativo dentro del mismo proceso. El cliente solo envía entradas (Dictionary) y
## recibe estado (Dictionary): para jugar en red basta con transportar esos dos diccionarios.

const ARENA := Rect2(0, 0, 960, 960)
const PLATFORMS := [
	{"rect": Rect2(150, 170, 200, 160), "height": 40.0},
	{"rect": Rect2(150, 70, 200, 100), "height": 80.0},
	{"rect": Rect2(650, 250, 140, 140), "height": 40.0},
]
const SPAWN := Vector2(480, 700)
const ENEMY_SPAWN := Vector2(480, 330)
const RESPAWN_SECONDS := 3.0
## Ritmo pesado: la preparación y la recuperación de los ataques duran más que en el pixel art.
const TEMPO := 1.4

const DUEL_SPAWNS := [Vector2(300, 650), Vector2(660, 650)]

var world: CombatWorld
var pvp := false
var players: Array[PlayerSim] = []
var score := [0, 0]
var _events: Array = []
var _dead_for := 0.0


func _init(seed_value := 1337, duel := false) -> void:
	pvp = duel
	world = CombatWorld.new(seed_value)
	world.setup_arena(ARENA)
	world.platforms = PLATFORMS
	var player := world.player
	player.safe_zone = false
	players = [player]
	if pvp:
		player.enter_rules("pvp")  # nivel fijo y sin equipo: decide la habilidad
		_heavy(player)
		player.reset(DUEL_SPAWNS[0])
		_watch(player, 0)
		return
	player.set_level(10)
	_heavy(player)
	player.reset(SPAWN)
	_watch(player, 0)
	var enemy := world.add_enemy(&"bandit_swordsman", ENEMY_SPAWN, 1.0)
	# En la arena el enemigo te ve desde cualquier punto.
	enemy.data = enemy.data.duplicate(true)
	enemy.data["ai"]["aggro_range"] = 2000.0
	enemy.max_health *= 3.0  # muñeco de arena: que aguante varios combos
	enemy.health = enemy.max_health
	enemy.died.connect(func() -> void: _events.append({"t": "enemy_died"}))


func _heavy(player: PlayerSim) -> void:
	for slot: String in player.loadout.keys():
		var skill: Dictionary = (player.loadout[slot] as Dictionary).duplicate(true)
		for phase: String in ["windup", "recovery"]:
			skill[phase] = float(skill.get(phase, 0.0)) * TEMPO
		player.loadout[slot] = skill


## Entra el segundo jugador del duelo.
func join_rival() -> void:
	if players.size() > 1:
		return
	var rival := world.add_opponent("warrior", DUEL_SPAWNS[1])
	_heavy(rival)
	players.append(rival)
	_watch(rival, 1)
	score = [0, 0]
	_new_round()


func leave_rival() -> void:
	if players.size() < 2:
		return
	world.remove_opponent(players.pop_back())
	score = [0, 0]
	_new_round()


func _new_round() -> void:
	_dead_for = 0.0
	world.zones.clear()
	world.projectiles.clear()
	for i in players.size():
		players[i].reset(DUEL_SPAWNS[i])
		players[i].ultimate_charge = 0.0
		players[i].resource.consume_all()
	_events.append({"t": "round"})


func _watch(player: PlayerSim, who: int) -> void:
	var log_event := func(event: Dictionary) -> void:
		event["who"] = who
		_events.append(event)
	player.attack_started.connect(func(skill: Dictionary, direction: Vector2) -> void:
		log_event.call({"t": "skill", "id": String(skill.get("id", "")), "slot": String(skill.get("slot", "")),
			"shape": String(skill.get("shape", "")), "range": float(skill.get("range", 0.0)),
			"arc": float(skill.get("arc", 360.0)), "width": float(skill.get("width", 30.0)),
			"windup": float(skill.get("windup", 0.1)), "active": float(skill.get("active", 0.1)),
			"recovery": float(skill.get("recovery", 0.1)), "dir": [direction.x, direction.y]}))
	player.attack_hit.connect(func(_skill: Dictionary, _target: Object, damage: float, critical: bool, at: Vector2) -> void:
		log_event.call({"t": "hit", "damage": damage, "critical": critical, "pos": [at.x, at.y]}))
	player.damage_taken.connect(func(amount: float, _source: Vector2, _dot: bool) -> void:
		log_event.call({"t": "hurt", "amount": amount}))
	player.attack_blocked.connect(func(_source: Vector2) -> void: log_event.call({"t": "blocked"}))
	player.attack_parried.connect(func(_source: Vector2) -> void: log_event.call({"t": "parry"}))
	player.attack_evaded.connect(func(_source: Vector2) -> void: log_event.call({"t": "evaded"}))
	player.skill_denied.connect(func(_slot: String, reason: String) -> void:
		log_event.call({"t": "denied", "reason": reason}))


## Avanza un tick con la entrada del cliente y devuelve el estado.
func tick(input: Dictionary, delta := 1.0 / 60.0) -> Dictionary:
	world.pending_input = InputMessage.from_dict(input)
	world.step(delta)
	var player := world.player
	if not player.alive:
		_dead_for += delta
		if _dead_for >= RESPAWN_SECONDS:
			_dead_for = 0.0
			player.reset(SPAWN)
			_events.append({"t": "respawn"})
	var state := snapshot()
	_events = []
	return state


## Un tick de duelo: `inputs` lleva la entrada de cada jugador presente.
func tick_duel(inputs: Array, delta := 1.0 / 60.0) -> Dictionary:
	world.pending_input = _message(inputs[0])
	if players.size() > 1:
		world.submit_opponent_input(players[1], _message(inputs[1]))
	world.step(delta)
	if players.size() > 1:
		var dead := players.filter(func(p: PlayerSim) -> bool: return not p.alive)
		if not dead.is_empty():
			if _dead_for == 0.0:
				var winner := -1
				if dead.size() == 1:
					winner = 1 - players.find(dead[0])
					score[winner] += 1
				_events.append({"t": "round_over", "winner": winner})
			_dead_for += delta
			if _dead_for >= RESPAWN_SECONDS:
				_new_round()
	var state := duel_snapshot()
	_events = []
	return state


func duel_snapshot() -> Dictionary:
	return {"tick": world.tick, "players": players.map(_view), "score": score.duplicate(), "events": _events.duplicate()}


## Las entradas pueden venir de la red: se comprueba el tipo y no se admite ir más rápido.
func _message(data: Variant) -> InputMessage:
	var message: InputMessage = InputMessage.from_dict(data if data is Dictionary else {})
	message.move_dir = message.move_dir.limit_length(1.0)
	return message


func _view(player: PlayerSim) -> Dictionary:
	var view := player.snapshot()
	view["z"] = player.z
	view["airborne"] = player.airborne()
	view["blocking"] = player.blocking
	view["attack_dir"] = [player.attack_aim.x, player.attack_aim.y]
	view["max_resource"] = player.resource.max_amount
	var skills := {}
	for slot: String in player.loadout:
		var skill: Dictionary = player.loadout[slot]
		skills[slot] = {"name": String(skill.get("hud_label_es", skill.get("name", slot))),
			"cooldown": float(player.cooldowns.get(slot, 0.0)), "cost": float(skill.get("cost", 0.0))}
	view["skills"] = skills
	return view


func snapshot() -> Dictionary:
	var me := _view(world.player)
	var foes: Array = []
	for enemy: EnemySim in world.enemies:
		var foe := enemy.snapshot()
		foe["radius"] = enemy.radius
		foe["facing"] = [enemy.facing.x, enemy.facing.y]
		if not enemy.current_attack.is_empty():
			var attack: Dictionary = enemy.current_attack
			foe["attack"] = {"id": String(attack.get("id", "")), "shape": String(attack.get("shape", "cone")),
				"range": float(attack.get("range", 40.0)), "arc": float(attack.get("arc", 360.0)),
				"width": float(attack.get("width", 30.0)), "windup": float(attack.get("windup", 0.5)),
				"active": float(attack.get("active", 0.1)), "recovery": float(attack.get("recovery", 0.5)),
				"dir": [enemy.attack_direction.x, enemy.attack_direction.y]}
		foes.append(foe)
	return {"tick": world.tick, "player": me, "enemies": foes, "events": _events.duplicate()}
