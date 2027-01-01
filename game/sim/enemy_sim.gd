## EnemySim — simulación determinista de un enemigo definido por datos.
##
## Los números salen de `data/enemies/*.json` (EnemyCatalog). Vive dentro de
## CombatWorld (RefCounted, sin nodos); la presentación (EnemyActor) solo lee su
## estado y escucha sus señales.
##
## Ciclo: IDLE -> CHASE -> TELEGRAPH -> ACTIVE -> RECOVER -> CHASE ...
## El TELEGRAPH dura `windup` segundos y fija la direccion del ataque al empezar:
## el jugador puede leer la zona y salirse de ella o esquivar justo al caer el
## golpe. El daño se resuelve una sola vez, al empezar ACTIVE.
##
## Implementa la misma interfaz de blanco que DummySim para el Warrior:
## `position`, `radius`, `alive` y `take_damage(amount)`.
class_name EnemySim
extends RefCounted

signal health_changed(current: float, maximum: float)
signal aggroed()
signal telegraph_started(attack: Dictionary, direction: Vector2)
signal attack_active(attack: Dictionary, direction: Vector2)
signal attack_landed(damage: float)
signal attack_missed()
signal hit(amount: float, position: Vector2)
signal died()
signal revived()
signal phase_changed(index: int, phase_name: String)

enum State { IDLE, CHASE, TELEGRAPH, ACTIVE, RECOVER, DEAD, PHASE, STUN }

const WARRIOR_RADIUS := 14.0
## Un enemigo dormido solo nota al jugador a esta fraccion de su rango normal.
const SLEEP_NOTICE_FACTOR := 0.3
## Los que patrullan caminan a esta fraccion de su velocidad.
const PATROL_SPEED_FACTOR := 0.45
## Margen para no quedarse pegado al jugador al perseguirlo.
const CONTACT_GAP := CombatWorld.BODY_GAP
## Maximo de crias invocadas vivas a la vez.
const MAX_SUMMONS := 6
## Con el jugador oculto, un enemigo normal solo lo nota a tan poca distancia (px).
const HIDDEN_NOTICE := 45.0
## Quien vigila (`watch`) solo ve hacia delante (cono de 110°), pero pegado a él (px) te nota siempre.
const WATCH_HALF := deg_to_rad(55.0)
const WATCH_CLOSE := 48.0
## Distancia a la que un enemigo avisa a su campamento.
const GROUP_ALERT_RANGE := 300.0
## Pandilla (`ai.pack`): se cuentan entre sí los que están a esta distancia, y entre un aviso y el siguiente pasa un rato.
const PACK_RANGE := 420.0
const PACK_GAP := 0.35
## Quien dispara aguanta esto sin línea de tiro antes de moverse a buscarla.
const BLOCKED_PATIENCE := 1.5

## Pausa (rugido, invulnerable) al entrar en una fase nueva: dato en data/tower.json > enemy_rules.
static func phase_pause() -> float:
	return TowerCatalog.phase_pause()


## Cuantos cuerpo a cuerpo de un mismo campamento atacan a la vez; los demas rodean (data/tower.json > enemy_rules).
static func max_melee_attackers() -> int:
	return TowerCatalog.max_melee_attackers()


var world: Object = null
var def_id: StringName = &""
var data: Dictionary = {}

var position: Vector2 = Vector2.ZERO
var spawn_position: Vector2 = Vector2.ZERO
var radius: float = 12.0
var max_health: float = 1.0
var health: float = 1.0
var alive: bool = true
var state: int = State.IDLE
var state_time: float = 0.0
var facing: Vector2 = Vector2.RIGHT
var hit_flash_ticks: int = 0

## Fase actual de un jefe (indice en data.phases; 0 si no tiene fases).
var phase: int = 0
## Invocado por un jefe: no reaparece y desaparece con el reinicio.
var summoned: bool = false
## Cuenta para completar el piso (los enemigos normales y el jefe, no las crias).
var required: bool = true
## Reaparece solo tras respawn_seconds (patio); en los pisos de la torre no.
var respawns: bool = true
## Escala de dificultad del piso (vida, y a medio ritmo dano; la XP sube entera).
var level_scale: float = 1.0
var _damage_scale: float = 1.0
## Etiqueta para las misiones ("target", "nest", "boss", "camp_3"...).
var group: String = ""
## Version reforzada de un enemigo normal (mision de caza): mas vida, dano, XP y botin.
var elite: bool = false
var xp_mult: float = 1.0
## Multiplicador de velocidad de movimiento (modificadores de piso y afijo "veloz").
var speed_boost: float = 1.0
## Comportamiento en reposo: "guard" (quieto), "sleep" (dormido: solo nota al jugador muy cerca, lo despierta el dano o un
## companero) o "patrol" (recorre su zona). Un dormido despierto pasa a "guard".
var behavior: String = "guard"
var patrol_radius: float = 110.0
## Calmado: no ataca por verte; solo si le haces daño (`provoked`) o le avisa un compañero.
var calm := false
var provoked := false
## {notice: multiplica la distancia a la que te ve, to: Vector2 hacia donde mira}; vacío = ve alrededor.
var watch: Dictionary = {}
var _patrol_target: Vector2 = Vector2.ZERO
var _patrol_wait: float = 0.0
var _patrol_stuck: float = 0.0
## Afijo de elite ("swift", "shielded", "explosive", "venomous") o "".
var affix: String = ""
## Mientras sea true no recibe dano (jefe protegido por sellos).
var invulnerable: bool = false
var _spawn_timer: float = 0.0
var _spawned: Array = []

## Estados alterados activos (stun, slow, veneno).
var statuses: StatusSet = StatusSet.new()
var drag := DragMark.new()
var opening := Opening.new()

## Altura (px) y salto del enemigo por encima de un muro.
var z: float = 0.0
var leap_target: Vector2 = Vector2.ZERO
var _leap_from: Vector2 = Vector2.ZERO
## Duelista (`ai.duelist`): la cabeza está en Duelist; null en los demás.
var duel: Duelist
var incoming: Dictionary = {}  # habilidad del jugador que está golpeando (la pone PlayerSim)
signal deflected(at: Vector2, from: Vector2)
var _quiet: float = 0.0  # segundos sin que el jugador le pegue
var _hits_taken: int = 0  # golpes seguidos sin contestar (`ai.retaliate`)
var current_attack: Dictionary = {}
var _orbit: float = 0.0  # segundos que lleva rodeando (`ai.skitter`)
var _blocked: float = 0.0  # segundos sin línea de tiro
var _spot: Vector2 = Vector2.INF  # sitio desde el que la tendría
var _detour: float = 0.0  # lado por el que rodea si algo le corta el paso
var _flee_left: float = 0.0
var _flee_wait: float = 0.0
var _flee_dir: Vector2 = Vector2.ZERO
var attack_direction: Vector2 = Vector2.RIGHT
var _attack_cooldowns: Dictionary = {}
var _dash_origin: Vector2 = Vector2.ZERO
var _rng: RandomNumberGenerator


func _init(p_world: Object, p_def_id: StringName, p_position: Vector2, rng_seed: int = 1) -> void:
	world = p_world
	def_id = p_def_id
	data = EnemyCatalog.enemy(p_def_id)
	assert(not data.is_empty(), "enemigo desconocido: %s" % p_def_id)
	position = p_position
	spawn_position = p_position
	_apply_floor()
	statuses.resist = (data.get("resist", {}) as Dictionary).duplicate()
	if bool(data.get("boss", false)):
		# Los jefes (y el elite errante) no se dejan controlar: inmunes a aturdir, silenciar, empujar, atraer y desarmar; frenan la mitad.
		for id: String in ["stun", "silence", "knockback", "pull", "disarm"]:
			statuses.resist[id] = 1.0
		statuses.resist["slow"] = maxf(float(statuses.resist.get("slow", 0.0)), 0.5)
	radius = float(data["stats"]["radius"])
	max_health = float(data["stats"]["health"])
	health = max_health
	_rng = RandomNumberGenerator.new()
	_rng.seed = rng_seed
	if bool(data["ai"].get("duelist", false)):
		duel = Duelist.new()


## Números propios de un piso hecho a mano (`floors` en sus datos, por número de piso): multiplican vida y daño y cambian la
## velocidad. Así el mismo enemigo sirve para la arena y para el piso sin duplicarlo.
func _apply_floor() -> void:
	var layout: FloorLayout = world.layout if world != null else null
	if layout == null or layout.kind != FloorLayout.KIND_FLOOR:
		return
	var own: Dictionary = (data.get("floors", {}) as Dictionary).get(str(layout.floor_number), {})
	var stats: Dictionary = data["stats"]
	stats["health"] = float(stats["health"]) * float(own.get("health", 1.0))
	stats["damage"] = float(stats["damage"]) * float(own.get("damage", 1.0))
	stats["speed"] = float(own.get("speed", stats["speed"]))


## Escala al enemigo segun el piso: vida x scale, dano x (1 + (scale - 1) / 2) y
## XP x scale. Debe llamarse justo despues de crearlo.
func apply_scale(scale: float) -> void:
	level_scale = maxf(scale, 0.1)
	max_health = float(data["stats"]["health"]) * level_scale
	health = max_health
	_damage_scale = 1.0 + (level_scale - 1.0) * 0.5


## Convierte al enemigo en elite: vida, dano, XP y radio segun data/tower.json > enemy_rules.elite (x2,5 / x1,3 / x3 / x1,2) y botin mejor.
func make_elite() -> void:
	var rules := TowerCatalog.elite_rules()
	elite = true
	max_health *= float(rules["health_mult"])
	health = max_health
	_damage_scale *= float(rules["damage_mult"])
	xp_mult = float(rules["xp_mult"])
	radius *= float(rules["radius_mult"])


## Afijo de elite: un rasgo extra (data/floor_modifiers.json > elite_affixes). Se aplica tras make_elite().
func apply_affix(id: String) -> void:
	var def := FloorModifiers.affix(id)
	if def.is_empty():
		return
	affix = id
	match id:
		"swift":
			speed_boost *= float(def["speed"])
		"shielded":
			statuses.apply("shield", 600.0, max_health * float(def["shield_fraction"]))
		"explosive":
			data["on_death"] = {"burst": {"radius": float(def["burst_radius"]), "damage": float(data["stats"]["damage"]) * _damage_scale * float(def["burst_mult"])}}
		"venomous":
			for attack: Dictionary in data["attacks"]:
				if String(attack["shape"]) == "buff":
					continue
				var on_hit: Array = attack.get("on_hit", [])
				on_hit.append({"id": "poison", "duration": float(def["duration"]), "strength": float(def["poison_dps"])})
				attack["on_hit"] = on_hit


func affix_name() -> String:
	return String(FloorModifiers.affix(affix).get("name", ""))


## Refuerza al enemigo (jefes de los pisos x10: mas vida y dano sobre la escala del piso).
func boost(health_mult: float, damage_mult: float) -> void:
	max_health *= health_mult
	health = max_health
	_damage_scale *= damage_mult


## Sabotaje de los suministros del campamento: menos vida maxima y menos dano (una sola vez por enemigo).
var sabotaged: bool = false
## Tajanombres: hasta que tick el enemigo esta marcado (el jugador le hace mas dano).
var marked_until: int = 0


func weaken(health_mult: float, damage_mult: float) -> void:
	if sabotaged:
		return
	sabotaged = true
	max_health *= health_mult
	health = minf(health, max_health)
	_damage_scale *= damage_mult


## Da la alarma: un enemigo que esperaba (guardia, dormido o patrulla) pasa a atacar, y avisa a su campamento.
func alarm() -> void:
	if alive and state == State.IDLE:
		_aggro()


## Los nidos (`spawner` en sus datos) generan crias mientras el jugador esta cerca.
func _step_spawner(delta: float) -> void:
	var spec: Dictionary = data.get("spawner", {})
	if spec.is_empty() or world == null or world.player == null or not world.player.alive:
		return
	if position.distance_to(world.player.position) > float(spec.get("range", 520.0)):
		return
	_spawned = _spawned.filter(func(m: EnemySim) -> bool: return m.alive)
	_spawn_timer += delta
	if _spawn_timer < float(spec["interval"]) or _spawned.size() >= int(spec["max_alive"]):
		return
	_spawn_timer = 0.0
	var angle := _rng.randf() * TAU
	var spot: Vector2 = world.resolve_position(position + Vector2.from_angle(angle) * (radius + 46.0), 12.0)
	var minion: EnemySim = world.add_enemy(StringName(String(spec["id"])), spot, level_scale)
	minion.summoned = true
	minion.required = false
	minion.respawns = false
	minion.state = State.CHASE
	_spawned.append(minion)


func step(_tick_number: int, delta: float, warrior: Object) -> void:
	drag.step(delta)
	if alive:
		_step_spawner(delta)
	if not alive:
		state_time += delta
		var respawn := float(data["respawn_seconds"])
		if respawns and respawn > 0.0 and state_time >= respawn:
			revive()
		return

	_quiet += delta
	if _quiet > 1.0:
		_hits_taken = 0
	if hit_flash_ticks > 0:
		hit_flash_ticks -= 1
	for attack_id: String in _attack_cooldowns.keys():
		var left := maxf(0.0, float(_attack_cooldowns[attack_id]) - delta)
		if left <= 0.0:
			_attack_cooldowns.erase(attack_id)
		else:
			_attack_cooldowns[attack_id] = left

	if duel != null:
		duel.tick(delta)
	opening.step(delta)
	var dot := statuses.step(delta)
	if dot > 0.0:
		_dot_damage(dot)
		if not alive:
			return
	if state == State.STUN:
		if statuses.is_stunned() or opening.helpless > 0.0:
			return
		state = State.CHASE
		state_time = 0.0

	if bool(data.get("inert", false)):
		return                                  # barril: no piensa ni ataca, solo espera a romperse
	var target_alive: bool = warrior != null and bool(warrior.alive)
	match state:
		State.IDLE:
			var notice := 0.0
			if not watch.is_empty() and position != (watch["to"] as Vector2):
				facing = position.direction_to(watch["to"])
			if target_alive:
				notice = _notice_range(warrior) * (SLEEP_NOTICE_FACTOR if behavior == "sleep" else 1.0)
				if warrior.has_method("stealth_factor") and not is_boss():
					notice *= float(warrior.stealth_factor())
			if target_alive and world != null and world.in_village(warrior.position) and not is_boss():
				pass                            # el jugador esta a salvo en la aldea
			elif target_alive and not calm and _sees(warrior, notice) and (world == null or world.line_of_sight(position, warrior.position)):
				_aggro()
			elif behavior == "patrol":
				_step_patrol(delta)
		State.CHASE:
			_step_chase(delta, warrior, target_alive)
		State.TELEGRAPH:
			state_time += delta
			if state_time >= float(current_attack["windup"]):
				_activate(warrior)
		State.ACTIVE:
			state_time += delta
			_step_dash(delta)
			if current_attack.has("leap"):
				_step_leap(warrior)
			# El golpe del salto puede cortarse a sí mismo (una parada al caer): entonces ya no hay ataque que cerrar.
			if state == State.ACTIVE and state_time >= float(current_attack["active"]):
				state = State.RECOVER
				state_time = 0.0
				_maybe_chain(warrior)
		State.RECOVER:
			state_time += delta
			if state_time >= _recovery_time():
				state = State.CHASE
				state_time = 0.0
				current_attack = {}
				if duel != null:
					duel.new_plan(self)
		State.PHASE:
			state_time += delta
			if state_time >= phase_pause():
				state = State.CHASE
				state_time = 0.0


## Distancia a la que nota al jugador: su rango normal, o muy poca si esta oculto (sigilo, humo); los jefes siempre lo ven.
func _notice_range(warrior: Object) -> float:
	var normal := float(data["ai"]["aggro_range"])
	if not is_boss() and warrior.has_method("is_hidden") and warrior.is_hidden():
		return minf(normal, HIDDEN_NOTICE)
	return normal


## ¿Ve al jugador? Sin `watch`, por distancia; vigilando, solo delante y más cerca (o pegado, por donde sea).
func _sees(warrior: Object, notice: float) -> bool:
	var distance: float = position.distance_to(warrior.position)
	if watch.is_empty():
		return distance <= notice
	if distance < WATCH_CLOSE and not (warrior.has_method("is_hidden") and warrior.is_hidden()):
		return true
	return distance <= notice * float(watch["notice"]) and absf(facing.angle_to(warrior.position - position)) <= WATCH_HALF


## `chain` = false cuando el aviso viene de un companero: la alarma llega a los vecinos del que nota al jugador, pero no
## salta de campamento en campamento (antes, una sola mirada despertaba todos los grupos del piso encadenados).
func _aggro(chain: bool = true) -> void:
	if behavior == "sleep":
		behavior = "guard"                      # ya esta despierto
	state = State.CHASE
	state_time = 0.0
	aggroed.emit()
	# Un campamento reacciona junto: los de su grupo que estan cerca tambien atacan.
	if chain and group != "" and world != null and not summoned:
		for mate: EnemySim in world.enemies:
			if mate != self and mate.alive and mate.group == group and mate.state == State.IDLE and mate.position.distance_to(position) <= GROUP_ALERT_RANGE:
				mate._aggro(false)


## Patrulla: camina hasta puntos al azar alrededor de su sitio (RNG propio, determinista), con pausas.
func _step_patrol(delta: float) -> void:
	if world == null:
		return
	if _patrol_wait > 0.0:
		_patrol_wait -= delta
		return
	if _patrol_target == Vector2.ZERO or position.distance_to(_patrol_target) < 8.0 or _patrol_stuck > 1.5:
		var angle := _rng.randf() * TAU
		var reach := _rng.randf_range(patrol_radius * 0.4, patrol_radius)
		_patrol_target = world.resolve_position(spawn_position + Vector2.from_angle(angle) * reach, radius)
		_patrol_wait = _rng.randf_range(0.8, 2.2)
		_patrol_stuck = 0.0
		return
	var heading := (_patrol_target - position).normalized()
	facing = heading
	var step_length := float(data["stats"]["speed"]) * speed_boost * PATROL_SPEED_FACTOR * delta
	var before := position
	position = world.resolve_position(position + heading * step_length, radius, self)
	if position.distance_to(before) < step_length * 0.3:
		_patrol_stuck += delta
	else:
		_patrol_stuck = 0.0


func _step_chase(delta: float, warrior: Object, target_alive: bool) -> void:
	if not target_alive:
		state = State.IDLE
		return
	if world != null and world.in_village(warrior.position) and not is_boss():
		state = State.IDLE                      # no entran en la aldea: pierden al jugador
		return
	_spread(delta)
	var to_target: Vector2 = warrior.position - position
	var distance := to_target.length()
	if distance > float(data["ai"]["aggro_range"]) * float(data["ai"]["leash"]):
		state = State.IDLE
		return
	if not is_boss() and warrior.has_method("is_hidden") and warrior.is_hidden() and distance > HIDDEN_NOTICE:
		# El jugador se oculto: pierde su pista y vuelve a lo suyo.
		state = State.IDLE
		return
	if distance > 0.001:
		facing = to_target / distance

	if duel != null:
		duel.step(self, delta, warrior, distance)
		return
	var speed := float(data["stats"]["speed"]) * _speed_mult() * statuses.speed_mult() * speed_boost
	if _step_flee(delta, distance, speed):
		return
	var sees_target: bool = world == null or world.line_of_sight(position, warrior.position)
	var shot := _shot_radius()
	var clear: bool = shot <= 0.0 or world == null or (sees_target and world.shot_reaches(position, warrior.position, shot))
	if _step_reposition(delta, warrior, distance, speed, shot, clear):
		return
	if sees_target and pack_waits(warrior):
		_step_waiting(delta, warrior, distance, speed)
		return
	# Aporrearlo sin mirar se paga (`ai.retaliate`): al tercer golpe seguido contesta, con su aviso.
	var patience := int(data["ai"].get("retaliate", 0))
	if patience > 0 and _hits_taken >= patience and _ready_attack("pulse") and distance <= float(_attack("pulse")["trigger_range"]):
		_hits_taken = 0
		_start_telegraph(_attack("pulse"))
		return
	if sees_target and _step_skitter(delta, warrior, distance, speed):
		return
	var attack := _pick_attack(distance, clear) if sees_target else {}
	var circling := false
	if not attack.is_empty() and _melee_slots_full(attack):
		attack = {}
		circling = distance < 150.0
	if not attack.is_empty():
		if attack.has("leap"):
			leap_target = _landing(warrior.position)
		_start_telegraph(attack)
		return

	var keep := float(data["ai"].get("keep_distance", 0.0))
	if keep > 0.0:
		# Tirador: retrocede si lo alcanzan y se queda quieto a su distancia.
		if distance < keep * 0.7:
			var retreat := position - facing * speed * delta
			position = world.resolve_position(retreat, radius, self) if world != null else retreat
			return
		if distance <= keep:
			return
	if bool(data.get("stationary", false)):
		return
	var contact := radius + WARRIOR_RADIUS + CONTACT_GAP
	if distance <= contact:
		return
	var step_length := minf(speed * delta, distance - contact)
	var heading := facing
	if not sees_target:
		# Hay un muro por medio: sigue el camino hacia el jugador.
		var flow: Vector2 = world.path_direction(position)
		if flow != Vector2.ZERO:
			heading = flow
	if circling:
		# Espera su turno rodeando al jugador (los demas del campamento ya le estan atacando).
		# Lado de la espera: paridad del indice de spawn (no del id de instancia, que cambia entre partidas y rompia el determinismo).
		var side := 1.0 if (world.enemies.find(self) if world != null else 0) % 2 == 0 else -1.0
		heading = (facing.orthogonal() * side + facing * 0.15).normalized()
		step_length = speed * delta * 0.7
	var desired := position + heading * step_length
	position = world.resolve_position(desired, radius, self) if world != null else desired


func _attack(id: String) -> Dictionary:
	for attack: Dictionary in data["attacks"]:
		if String(attack["id"]) == id:
			return attack
	return {}


func _ready_attack(id: String) -> bool:
	return not _attack_cooldowns.has(id) and not _attack(id).is_empty() and not statuses.has("disarm")


## Lo que dura la recuperación: fallar una estocada o un salto deja vendido más rato.
func _recovery_time() -> float:
	var normal := float(current_attack["recovery"])
	if duel == null:
		return normal
	if duel.missed:
		normal = float(current_attack.get("whiff_recovery", normal))
	# Con el jugador lejos se recompone antes: a tiros no se le clava en el sitio.
	return normal * duel.far_recovery(self)


## Cae al lado del jugador, no encima ni dentro de un muro.
func _landing(aim: Vector2) -> Vector2:
	return world.resolve_position(aim - (aim - position).normalized() * (radius + WARRIOR_RADIUS + CONTACT_GAP), radius, self)


## Segundo tajo encadenado (con su propio aviso, más corto).
func _maybe_chain(warrior: Object) -> void:
	if not current_attack.has("chain") or warrior == null or not warrior.alive:
		return
	# `combo`: la serie sigue siempre, apuntando de nuevo antes de cada aviso (el Picado del capitán).
	if current_attack.has("combo"):
		var next := _attack(String(current_attack["chain"]))
		facing = (warrior.position - position).normalized()
		if next.has("leap"):
			leap_target = _landing(warrior.position)
		_start_telegraph(next)
		return
	# El duelista encadena cuando ha elegido el doble tajo; los demás, a suerte.
	var wanted: bool = duel.plan == "double" if duel != null else _rng.randf() <= float(current_attack.get("chain_chance", 0.0))
	if not wanted or position.distance_to(warrior.position) > 90.0:
		return
	facing = (warrior.position - position).normalized()
	_start_telegraph(_attack(String(current_attack["chain"])))


func _step_leap(warrior: Object) -> void:
	var active := float(current_attack["active"])
	var progress := clampf(state_time / active, 0.0, 1.0)
	position = _leap_from.lerp(leap_target, progress)
	z = sin(PI * progress) * float(current_attack["leap"])
	if state_time >= active:
		position = leap_target
		z = 0.0
		_resolve_hit(warrior)


## Tambaleo de un remate o un golpe pesado: nunca corta un aviso ni un golpe en curso, y tiene inmunidad.
func reel(duration: float) -> void:
	if not alive or state not in [State.IDLE, State.CHASE, State.RECOVER]:
		return
	if statuses.apply("stagger", duration):
		if duel != null:
			duel.interrupt()
		state = State.STUN
		state_time = 0.0
		current_attack = {}


## Los de la pandilla (`ai.pack`) que están peleando cerca, en orden fijo (incluido este).
func _pack() -> Array:
	var out: Array = []
	for mate: EnemySim in world.enemies:
		if mate.alive and mate.state != State.IDLE and bool(mate.data["ai"].get("pack", false)) and mate.position.distance_to(position) <= PACK_RANGE:
			out.append(mate)
	return out


## La araña (`ai.skitter`): rodea deprisa a su distancia, escupe la tela y, cuando ya se ha puesto de lado, salta.
func _step_skitter(delta: float, warrior: Object, distance: float, speed: float) -> bool:
	var cfg: Dictionary = data["ai"].get("skitter", {})
	var around := float(cfg.get("distance", 0.0))
	if around <= 0.0 or distance > around * 1.7:
		return false
	_orbit += delta
	if _orbit >= float(cfg["before_pounce"]) and _ready_attack("pounce") and distance <= float(_attack("pounce")["trigger_range"]):
		_orbit = 0.0
		leap_target = _landing(warrior.position)
		_start_telegraph(_attack("pounce"))
		return true
	if _ready_attack("web") and world.shot_reaches(position, warrior.position, _shot_radius()) and distance >= float(cfg["web_from"]) and distance <= float(_attack("web")["trigger_range"]):
		_start_telegraph(_attack("web"))
		return true
	var side := 1.0 if (world.enemies.find(self) + int(floor(_orbit / 1.6))) % 2 == 0 else -1.0
	var heading := (facing.orthogonal() * side + facing * clampf((distance - around) / 30.0, -1.0, 1.0)).normalized()
	position = world.resolve_position(position + heading * speed * delta, radius, self)
	return true


## El radio del proyectil más gordo que dispara (0: no dispara).
func _shot_radius() -> float:
	var out := 0.0
	for attack: Dictionary in data["attacks"]:
		if String(attack["shape"]) == "projectile":
			out = maxf(out, float((attack.get("projectile", {}) as Dictionary).get("radius", 5.0)))
	return out


## Quien dispara y tiene algo en medio no se queda mirando: pasado un momento rodea hasta un sitio con línea de tiro.
func _step_reposition(delta: float, warrior: Object, distance: float, speed: float, shot: float, clear: bool) -> bool:
	if clear or bool(data.get("stationary", false)):
		_blocked = 0.0
		_spot = Vector2.INF
		return false
	_blocked += delta
	if _blocked < BLOCKED_PATIENCE:
		return false
	if _spot == Vector2.INF or position.distance_to(_spot) < 4.0 or not world.shot_reaches(_spot, warrior.position, shot + 3.0):
		_spot = _firing_spot(warrior.position, distance, shot)
	var heading := Vector2.ZERO
	if _spot != Vector2.INF:
		heading = (_spot - position).normalized()
	else:  # no ve ninguno cerca: va hacia el jugador, por el camino
		heading = world.path_direction(position) if not world.line_of_sight(position, warrior.position) else facing
	if _detour != 0.0:
		heading = (heading.orthogonal() * signf(_detour) + heading * 0.3).normalized()
		_detour = move_toward(_detour, 0.0, delta)
	var before := position
	position = world.resolve_position(position + heading * speed * delta, radius, self)
	if _detour == 0.0 and position.distance_to(before) < speed * delta * 0.35:  # tropieza: rodea, cambiando de lado
		_detour = 0.6 if (int(_blocked / 0.6) + world.enemies.find(self)) % 2 == 0 else -0.6
		_spot = Vector2.INF
	facing = heading if heading != Vector2.ZERO else facing
	return true


## El sitio más a mano alrededor del jugador desde el que se le puede disparar y al que se llega andando recto.
func _firing_spot(target: Vector2, distance: float, shot: float) -> Vector2:
	var reach := float(data["ai"].get("keep_distance", data["ai"].get("wait_distance", 100.0)))
	var around := (position - target).angle()
	for turn: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.7, -1.7, 2.3, -2.3]:
		for far: float in [clampf(distance, 60.0, reach), reach * 0.6]:
			var spot := target + Vector2.from_angle(around + turn) * far
			if spot.distance_to(position) > 12.0 and world.resolve_position(spot, radius, self).distance_to(spot) < 2.0 \
					and world.shot_reaches(spot, target, shot + 3.0) and world.line_of_sight(spot, target) \
					and world.clear_shot(position, spot, radius * 0.7):
				return spot
	return Vector2.INF


## La pandilla no se monta encima: mientras persigue, quien está demasiado junto a otro se aparta.
func _spread(delta: float) -> void:
	if not bool(data["ai"].get("pack", false)):
		return
	for mate: EnemySim in _pack():
		if mate == self:
			continue
		var away := position - mate.position
		var room := radius + mate.radius + 16.0
		if away.length() < room:
			var side := away.normalized() if away.length() > 0.5 else Vector2.from_angle(float(world.enemies.find(self)) * 2.4)
			position = world.resolve_position(position + side * minf(70.0 * delta, room - away.length()), radius, self)


## Si ahora no le toca atacar: ya hay dos avisando o pegando, uno acaba de empezar, o el jugador está aturdido (nada de
## encadenarle golpes que no puede responder).
func pack_waits(warrior: Object) -> bool:
	if world == null or not bool(data["ai"].get("pack", false)):
		return false
	var busy := 0
	for mate: EnemySim in _pack():
		if mate == self or mate.state not in [State.TELEGRAPH, State.ACTIVE] or mate.current_attack.is_empty() \
				or String(mate.current_attack["shape"]) == "buff":
			continue
		busy += 1
		if mate.state == State.TELEGRAPH and mate.state_time < PACK_GAP:
			return true
	if busy >= max_melee_attackers():
		return true
	return busy > 0 and warrior is PlayerSim and warrior.statuses.is_stunned()


## Mientras espera turno: rodea al jugador buscando su hueco del corro, sin amontonarse con los demás.
func _step_waiting(delta: float, warrior: Object, distance: float, speed: float) -> void:
	var mates := _pack()
	var slot: int = maxi(mates.find(self), 0)
	var wanted := float(data["ai"].get("keep_distance", data["ai"].get("wait_distance", 95.0)))
	var spot: Vector2 = warrior.position + Vector2.from_angle(TAU * slot / maxi(mates.size(), 1) + 0.6) * wanted
	var heading := (spot - position).limit_length(30.0) / 30.0
	if distance < wanted - 20.0:
		heading -= facing * 1.2                 # no cruza por encima del jugador
	for mate: EnemySim in mates:
		var apart := position - mate.position
		if mate != self and apart.length() < 52.0 and apart.length_squared() > 0.001:
			heading += apart.normalized()
	if heading.length() > 0.15:
		position = world.resolve_position(position + heading.limit_length(1.0) * speed * 0.7 * delta, radius, self)


## Tirador que huye (`ai.flee`): si se le echan encima corre un momento hacia donde haya sitio; luego tarda en poder repetir.
func _step_flee(delta: float, distance: float, speed: float) -> bool:
	var cfg: Dictionary = data["ai"].get("flee", {})
	if cfg.is_empty() or world == null:
		return false
	_flee_wait = maxf(0.0, _flee_wait - delta)
	if _flee_left <= 0.0:
		if _flee_wait > 0.0 or distance > float(cfg["at"]):
			return false
		_flee_left = float(cfg["seconds"])
		_flee_wait = float(cfg["cooldown"])
		var away := -facing
		var best := -INF
		for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4, 2.1, -2.1]:
			var option := away.rotated(turn)
			var reach: float = world.resolve_position(position + option * 90.0, radius, self).distance_to(position) - absf(turn) * 12.0
			if reach > best:
				best = reach
				_flee_dir = option
	_flee_left -= delta
	facing = _flee_dir
	position = world.resolve_position(position + _flee_dir * speed * float(cfg.get("speed", 1.3)) * delta, radius, self)
	return true


## Un ataque cuerpo a cuerpo no puede empezar si ya hay max_melee_attackers() compañeros de su campamento atacando.
func _melee_slots_full(attack: Dictionary) -> bool:
	if group == "" or world == null or summoned or String(attack["shape"]) == "projectile" or String(attack["shape"]) == "buff":
		return false
	var busy := 0
	for mate: EnemySim in world.enemies:
		if mate != self and mate.alive and mate.group == group and (mate.state == State.TELEGRAPH or mate.state == State.ACTIVE) and not mate.current_attack.is_empty() and String(mate.current_attack["shape"]) != "projectile":
			busy += 1
	return busy >= max_melee_attackers()


## Entre los ataques listos y con el jugador a su alcance de disparo, elige uno
## segun su peso con el RNG del enemigo (determinista).
func _pick_attack(distance: float, clear: bool = true) -> Dictionary:
	var ready: Array = []
	var total := 0.0
	if statuses.has("disarm"):
		return {}
	var allowed := _allowed_attack_ids()
	for attack: Dictionary in data["attacks"]:
		if not allowed.is_empty() and not allowed.has(String(attack["id"])):
			continue
		if _attack_cooldowns.has(String(attack["id"])) or bool(attack.get("special", false)):
			continue
		if distance > float(attack["trigger_range"]) or (not clear and String(attack["shape"]) == "projectile"):
			continue
		if String(attack["shape"]) == "buff" and statuses.has(String((attack["cast"] as Array)[0]["id"])):
			continue
		ready.append(attack)
		total += float(attack["weight"])
	if ready.is_empty():
		return {}
	var roll := _rng.randf() * total
	for attack: Dictionary in ready:
		roll -= float(attack["weight"])
		if roll <= 0.0:
			return attack
	return ready[ready.size() - 1]


func _start_telegraph(attack: Dictionary) -> void:
	current_attack = attack
	if duel != null:
		duel.missed = false
	state = State.TELEGRAPH
	state_time = 0.0
	attack_direction = facing
	telegraph_started.emit(attack, attack_direction)


func _activate(warrior: Object) -> void:
	state = State.ACTIVE
	state_time = 0.0
	_dash_origin = position
	_attack_cooldowns[String(current_attack["id"])] = float(current_attack["cooldown"]) * (duel.cooldown_mult(self) if duel != null else 1.0)
	attack_active.emit(current_attack, attack_direction)
	if current_attack.has("leap"):
		_leap_from = position
		return
	if String(current_attack["shape"]) == "projectile":
		_launch_projectiles()
		_spawn_zone()
		return
	if String(current_attack["shape"]) == "buff":
		_cast_buff()
		return
	_resolve_hit(warrior)
	_spawn_zone()


## Ataques `buff`: aplican estados a si mismo y a los aliados vivos dentro de `range` (escudos).
func _cast_buff() -> void:
	if world == null:
		return
	for ally: EnemySim in world.enemies:
		if not ally.alive or ally.position.distance_to(position) > float(current_attack["range"]) + ally.radius:
			continue
		for effect: Dictionary in current_attack.get("cast", []):
			ally.statuses.apply(String(effect["id"]), float(effect["duration"]), float(effect.get("strength", 0.0)) * level_scale)


## Ataques con `zone`: dejan una zona en el suelo (grietas, charcos) delante del enemigo o bajo el.
func _spawn_zone() -> void:
	if world == null or not current_attack.has("zone"):
		return
	var spec: Dictionary = current_attack["zone"]
	var at := position + attack_direction * float(spec.get("offset", 0.0))
	var base_damage := float(data["stats"]["damage"]) * _damage_scale
	world.spawn_zone(GroundZone.new(spec, at, base_damage))


## El golpe se evalua una sola vez, al caer, contra la zona que se marco.
func _resolve_hit(warrior: Object) -> void:
	if warrior == null or not warrior.alive or not _in_zone(warrior.position):
		if duel != null:
			duel.missed = true
		attack_missed.emit()
		return
	var amount := float(data["stats"]["damage"]) * _damage_scale * float(current_attack["damage_mult"])
	var dealt: float = warrior.take_damage(amount, position, false)
	attack_landed.emit(dealt)
	if dealt > 0.0:
		_apply_on_hit(current_attack)


## Si el ataque en curso amenaza un punto (zona marcada por el telegraph). Lo usan
## los bots para decidir cuando esquivar.
func threatens(point: Vector2) -> bool:
	return not current_attack.is_empty() and String(current_attack["shape"]) != "buff" and _in_zone(point)


## Si un punto (centro del jugador) esta dentro de la zona del ataque actual.
func _in_zone(point: Vector2) -> bool:
	var to_target := point - position
	var distance := to_target.length()
	if String(current_attack["shape"]) == "projectile":
		return _in_projectile_lane(to_target)
	var reach := float(current_attack["range"]) + WARRIOR_RADIUS
	if current_attack.has("leap"):
		return point.distance_to(leap_target) <= reach
	match String(current_attack["shape"]):
		"circle":
			return distance <= reach
		"line":
			var along := to_target.dot(attack_direction)
			var across := absf(to_target.cross(attack_direction))
			return along >= 0.0 and along <= reach and across <= float(current_attack["width"]) * 0.5 + WARRIOR_RADIUS
		_:
			if distance > reach:
				return false
			if distance <= 0.001:
				return true
			return absf(rad_to_deg(attack_direction.angle_to(to_target))) <= float(current_attack["arc"]) * 0.5


## Carril de un ataque de proyectil: un rectangulo hacia delante que se ensancha
## con el abanico (count > 1).
func _in_projectile_lane(to_target: Vector2) -> bool:
	var spec: Dictionary = current_attack["projectile"]
	var length := float(spec["range"]) + WARRIOR_RADIUS
	var along := to_target.dot(attack_direction)
	if along < 0.0 or along > length:
		return false
	var across := absf(to_target.cross(attack_direction))
	var half_spread := deg_to_rad(minf(float(spec["spread"]) * 0.5, 80.0)) if int(spec["count"]) > 1 else 0.0
	return across <= float(spec["radius"]) + WARRIOR_RADIUS + along * tan(half_spread)


## Dispara los proyectiles del ataque en la direccion fijada al empezar el aviso.
func _launch_projectiles() -> void:
	if world == null:
		return
	var spec: Dictionary = current_attack["projectile"]
	var count := int(spec["count"])
	var spread := float(spec["spread"])
	var damage := float(data["stats"]["damage"]) * _damage_scale * float(current_attack["damage_mult"])
	for i: int in range(count):
		var offset := 0.0 if count == 1 else lerpf(-spread * 0.5, spread * 0.5, float(i) / float(count - 1))
		var direction := attack_direction.rotated(deg_to_rad(offset))
		world.spawn_projectile(ProjectileSim.hostile_from_attack(self, current_attack, direction, position + direction * (radius + 4.0), damage))


## Un proyectil de este enemigo ha alcanzado al jugador (dealt = dano real).
func projectile_landed(dealt: float, attack: Dictionary = {}) -> void:
	attack_landed.emit(dealt)
	if dealt > 0.0:
		_apply_on_hit(attack)


## Aplica al jugador los estados que lleva el ataque cuando el golpe le alcanza.
func _apply_on_hit(attack: Dictionary) -> void:
	if world == null or world.player == null:
		return
	for effect: Dictionary in attack.get("on_hit", []):
		world.player.apply_status(String(effect["id"]), float(effect["duration"]), float(effect.get("strength", 0.0)), position)


## Aplica un estado al enemigo. Un stun interrumpe el ataque en curso. Devuelve
## false si es inmune (o su resistencia es total).
func apply_status(id: String, duration: float, strength: float = 0.0, source: Vector2 = Vector2.ZERO) -> bool:
	if not alive or state == State.PHASE:
		return false
	var applied := statuses.apply(id, duration, strength)
	if applied and id == "knockback":
		push_from(source, strength)
		return true
	if applied and (id == "stun" or id == "stagger"):
		if duel != null:
			duel.interrupt()
		state = State.STUN
		state_time = 0.0
		current_attack = {}
	return applied


## Queda abierto (ver Opening): de rodillas y sin actuar. Los jefes solo dan el premio.
func open(seconds: float, immunity: float, force := false) -> bool:
	if not alive or state == State.PHASE or bool(data.get("inert", false)) or not opening.open(seconds, immunity, force, not is_boss()):
		return false
	if duel != null:
		duel.interrupt()
	if not is_boss():
		state = State.STUN
		state_time = 0.0
		current_attack = {}
	return true


func airborne() -> bool:
	return z > 0.5


## Empuje instantaneo lejos de `source` (no atraviesa muros ni a otros).
func push_from(source: Vector2, distance: float) -> void:
	if bool(data.get("stationary", false)):
		return
	var away := position - source
	if away.length_squared() < 0.0001:
		away = -facing
	var desired := position + away.normalized() * distance
	position = world.swept_position(position, desired, radius, self) if world != null else desired


## Dano continuo (veneno): si mata, la XP es del jugador.
func _dot_damage(amount: float) -> void:
	take_damage(amount)
	if not alive and world != null and world.player != null:
		world.player.grant_kill_xp(self)


func _step_dash(delta: float) -> void:
	var dash := float(current_attack.get("dash_distance", 0.0))
	if dash <= 0.0:
		return
	var active := float(current_attack["active"])
	var speed := dash / active
	var travelled := position.distance_to(_dash_origin)
	var step_length := minf(speed * delta, dash - travelled)
	if step_length <= 0.0:
		return
	var desired := position + attack_direction * step_length
	position = world.resolve_position(desired, radius, self) if world != null else desired


func take_damage(amount: float) -> float:
	if not alive or amount <= 0.0 or state == State.PHASE or invulnerable:
		return 0.0
	var armor := float(data["stats"].get("armor", 0.0))
	if duel != null:
		# Castigar un hueco se paga: de rodillas, tambaleado o recuperándose de su ataque, +25 %.
		amount *= 1.25 if state in [State.STUN, State.RECOVER] else 1.0
		amount *= duel.taken(self, incoming)    # guardia, aguante y cuenta de básicos
		incoming = {}
	var reduced := statuses.absorb(amount * (1.0 - armor / (armor + 100.0)))
	if reduced <= 0.0:
		hit_flash_ticks = 3
		return 0.0
	var dealt := minf(reduced, health)
	health -= dealt
	hit_flash_ticks = 6
	_quiet = 0.0
	_hits_taken += 1
	provoked = true
	calm = false
	if state == State.IDLE:
		_aggro()
	health_changed.emit(health, max_health)
	hit.emit(dealt, position)
	if health <= 0.0:
		health = 0.0
		alive = false
		state = State.DEAD
		state_time = 0.0
		current_attack = {}
		died.emit()
	else:
		_check_phase()
	return dealt


func revive() -> void:
	drag.clear()
	phase = 0
	statuses.clear()
	opening.clear()
	alive = true
	health = max_health
	position = spawn_position
	z = 0.0
	if duel != null:
		duel.reset()
	_quiet = 0.0
	_flee_left = 0.0
	_flee_wait = 0.0
	provoked = false
	state = State.IDLE
	state_time = 0.0
	current_attack = {}
	_attack_cooldowns = {}
	hit_flash_ticks = 0
	health_changed.emit(health, max_health)
	revived.emit()


## 0..1 mientras dura el aviso del ataque; 0 fuera de el.
func telegraph_progress() -> float:
	if state != State.TELEGRAPH or current_attack.is_empty():
		return 0.0
	return clampf(state_time / float(current_attack["windup"]), 0.0, 1.0)


func is_telegraphing() -> bool:
	return state == State.TELEGRAPH


func snapshot() -> Dictionary:
	return {
		"id": String(def_id),
		"position": [position.x, position.y],
		"health": health,
		"max_health": max_health,
		"alive": alive,
		"state": state,
		"telegraph": telegraph_progress(),
		"phase": phase,
		"statuses": statuses.snapshot(),
		"opened": opening.left,
		"reaction": "opened" if opening.helpless > 0.0 else ("stagger" if state == State.STUN or _sold() else ""),
		"guard": duel != null and duel.guard_left > 0.0 and state == State.CHASE,
		"enraged": duel != null and duel.enraged,
		"dash": duel != null and duel.stepping(),
		"fleeing": _flee_left > 0.0,
		"drag": drag.view(),
	}


## Falló y sigue clavado más de lo normal: se le ve descompuesto.
func _sold() -> bool:
	return duel != null and duel.missed and state == State.RECOVER and current_attack.has("whiff_recovery") \
			and state_time > float(current_attack["recovery"]) * 0.7


## Entre en la fase que toque segun la vida restante (solo jefes con `phases`).
func _check_phase() -> void:
	var phases: Array = data.get("phases", [])
	if phases.is_empty():
		return
	var fraction := health / max_health
	var target := phase
	for i: int in range(phase + 1, phases.size()):
		if fraction <= float((phases[i] as Dictionary)["hp_below"]):
			target = i
	if target != phase:
		_enter_phase(target)


## Cambio de fase: pausa invulnerable (rugido), ataques y velocidad nuevos y,
## si la fase lo pide, crias invocadas alrededor del jefe.
func _enter_phase(index: int) -> void:
	phase = index
	var spec: Dictionary = data["phases"][index]
	state = State.PHASE
	state_time = 0.0
	current_attack = {}
	_attack_cooldowns = {}
	if duel != null:
		duel.interrupt()
	phase_changed.emit(index, String(spec["name"]))
	if world == null:
		return
	for summon: Dictionary in spec.get("summons", []):
		for n: int in range(int(summon["count"])):
			if _alive_summons() >= MAX_SUMMONS:
				return
			var angle := _rng.randf() * TAU
			var spawn_at: Vector2 = world.resolve_position(position + Vector2.from_angle(angle) * (radius + 70.0), 12.0)
			var minion: EnemySim = world.add_enemy(StringName(String(summon["id"])), spawn_at, level_scale)
			minion.summoned = true
			minion.group = group
			minion.required = false
			minion.data["respawn_seconds"] = 0.0
			minion.state = State.CHASE


func _alive_summons() -> int:
	var count := 0
	for other: EnemySim in world.enemies:
		if other.summoned and other.alive:
			count += 1
	return count


## Ids de ataque permitidos en la fase actual ([] = todos).
func _allowed_attack_ids() -> Array:
	var phases: Array = data.get("phases", [])
	if phases.is_empty():
		return []
	return (phases[phase] as Dictionary).get("attacks", [])


func _speed_mult() -> float:
	var phases: Array = data.get("phases", [])
	if phases.is_empty():
		return 1.0
	return float((phases[phase] as Dictionary)["speed_mult"])


func is_boss() -> bool:
	return bool(data.get("boss", false))


func phase_name() -> String:
	var phases: Array = data.get("phases", [])
	return String((phases[phase] as Dictionary)["name"]) if not phases.is_empty() else ""


## XP que da al morir (dato stats.xp).
func xp_reward(scaled: bool = true) -> int:
	var raw := float(data["stats"].get("xp", 0))
	if scaled and world != null and world.get("layout") != null and (world.get("layout") as FloorLayout).kind == FloorLayout.KIND_FLOOR:
		# En un piso la baja vale una parte fija del nivel del piso (data/tower.json > kill_xp); `scaled = false` es la XP "cruda" del dato (oro).
		var floor_number := (world.get("layout") as FloorLayout).floor_number
		return int(round(TowerCatalog.kill_xp(floor_number, raw) * xp_mult * float(world.call("xp_factor"))))
	var base := raw * level_scale * xp_mult
	return int(round(base * (float(world.call("xp_factor")) if scaled and world != null and world.has_method("xp_factor") else 1.0)))
