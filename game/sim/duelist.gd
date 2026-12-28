## Duelist — la cabeza de un enemigo con `ai.duelist` (el espadachín del Cuervo). Ver docs/kits/BANDIDO.md.
##
## Ronda, alterna golpes, corre a por quien se aleja, se aparta o desvía proyectiles, sale de las zonas marcadas y se
## enfurece una vez. Todo sale de `ai` en data/enemies/bandits.json y del RNG del enemigo (determinista). El enemigo
## sigue siendo de EnemySim: aquí solo se decide qué hace mientras está en CHASE.
class_name Duelist
extends RefCounted

const MELEE_PLANS := ["slash", "double", "feint", "lunge"]

var rushing := false
var guard_left := 0.0
var enraged := false
var plan := "slash"
var pause := 0.0
var missed := false  # el último golpe no dio: si el ataque tiene `whiff_recovery`, queda vendido
var swings := 0      # golpes empezados (los simuladores lo usan para saber si "muerden" una finta)

var _far := 0.0      # tiempo que lleva el jugador lejos
var _side := 1.0
var _side_left := 1.0
var _zig := 1.0
var _zig_left := 0.0
var _history: Array[String] = []
var _dash_left := 0.0
var _dash := Vector2.ZERO
var _step_wait := 0.0
var _guard_wait := 0.0
var _lights := 0          # básicos seguidos que le han entrado o ha parado
var _lights_left := 0.0
var _shots := 0           # disparos seguidos que ha visto venir
var _shots_left := 0.0
var _shot_timer := -1.0   # reacción en marcha ante un proyectil
var _shot: Object = null
var _seen := {}           # id de proyectil ya visto
var _read := {}           # zona -> {left, ok}
var _escaping := false
var _detour := Vector2.ZERO
var _detour_left := 0.0
var _last_target := Vector2.INF
var _target_velocity := Vector2.ZERO


func reset() -> void:
	rushing = false
	guard_left = 0.0
	enraged = false
	plan = "slash"
	pause = 0.5
	missed = false
	_far = 0.0
	_history = []
	_dash_left = 0.0
	_step_wait = 0.0
	_guard_wait = 0.0
	_lights = 0
	_shots = 0
	_shot_timer = -1.0
	_shot = null
	_seen = {}
	_read = {}
	_detour_left = 0.0
	_last_target = Vector2.INF
	_target_velocity = Vector2.ZERO


## Aturdido, abierto o empujado a otra cosa: se le cae la guardia y el paso.
func interrupt() -> void:
	guard_left = 0.0
	_dash_left = 0.0
	_shot_timer = -1.0


## Relojes que corren haga lo que haga.
func tick(delta: float) -> void:
	_step_wait = maxf(0.0, _step_wait - delta)
	_guard_wait = maxf(0.0, _guard_wait - delta)
	_lights_left = maxf(0.0, _lights_left - delta)
	_shots_left = maxf(0.0, _shots_left - delta)
	if _lights_left <= 0.0:
		_lights = 0
	if _shots_left <= 0.0:
		_shots = 0


func stepping() -> bool:
	return _dash_left > 0.0


func cooldown_mult(foe: EnemySim) -> float:
	return float(_cfg(foe, "fury").get("cooldown_mult", 1.0)) if enraged else 1.0


func new_plan(foe: EnemySim) -> void:
	var rng := foe._rng
	var weights: Dictionary = foe.data["ai"].get("plans", {"slash": 1.0})
	var total := 0.0
	var options: Array = []
	for id: String in MELEE_PLANS:
		# Nunca el mismo tres veces seguidas.
		if _history.size() >= 2 and _history[-1] == id and _history[-2] == id:
			continue
		options.append(id)
		total += float(weights.get(id, 0.0))
	var roll := rng.randf() * total
	plan = options[-1]
	for id: String in options:
		roll -= float(weights.get(id, 0.0))
		if roll <= 0.0:
			plan = id
			break
	pause = rng.randf_range(float(foe.data["ai"].get("pause_min", 0.3)), float(foe.data["ai"].get("pause_max", 0.9)))
	if enraged:
		pause *= float(_cfg(foe, "fury").get("pause_mult", 1.0))
	_side = 1.0 if rng.randf() < 0.5 else -1.0


## Cuánto del golpe le entra. Un básico (M1) lo para de frente con la guardia y lo aguanta mientras avisa o pega; a base
## de básicos levanta la guardia. Una habilidad o un pesado le rompe la guardia y entra entero.
func taken(foe: EnemySim, skill: Dictionary) -> float:
	if String(skill.get("kind", "")) != "basic" or String(skill.get("slot", "")) != "M1":
		if not skill.is_empty():
			guard_left = 0.0
		return 1.0
	var cfg := _cfg(foe, "guard")
	var front: bool = foe.world != null and foe.world.player != null \
			and absf(foe.facing.angle_to(foe.world.player.position - foe.position)) <= deg_to_rad(float(cfg.get("arc", 120.0))) * 0.5
	_lights += 1
	_lights_left = 1.5
	if guard_left > 0.0 and foe.state == EnemySim.State.CHASE and front:
		foe.deflected.emit(foe.position, foe.world.player.position)
		return float(cfg.get("parried", 0.25))
	# El aguante es de cuerpo a cuerpo: de lejos, mientras avisa, el tiro sí le hace todo.
	if (foe.state == EnemySim.State.TELEGRAPH or foe.state == EnemySim.State.ACTIVE) and foe.world != null and foe.world.player != null \
			and foe.position.distance_to(foe.world.player.position) <= 120.0:
		return float(foe.data["ai"].get("poise", 1.0))
	if _lights >= int(cfg.get("after_hits", 99)) and _guard_wait <= 0.0 and front and foe.state in [EnemySim.State.CHASE, EnemySim.State.RECOVER]:
		_raise_guard(cfg)
	return 1.0


func _raise_guard(cfg: Dictionary) -> void:
	guard_left = float(cfg["seconds"])
	_guard_wait = float(cfg["cooldown"])


## Lejos del jugador la recuperación se acorta.
func far_recovery(foe: EnemySim) -> float:
	var rush := _cfg(foe, "rush")
	if foe.world == null or foe.world.player == null or foe.position.distance_to(foe.world.player.position) <= float(rush.get("far", INF)):
		return 1.0
	return float(rush.get("recovery_mult", 1.0))


## Desvía un proyectil que va a tocarle este tick: solo básicos, de frente y con la guardia alta.
func deflects(foe: EnemySim, projectile: ProjectileSim, delta: float) -> bool:
	if guard_left <= 0.0 or foe.state != EnemySim.State.CHASE or String(projectile.skill.get("kind", "")) != "basic":
		return false
	var to := projectile.position + projectile.direction * minf(projectile.speed * delta, projectile.range_left)
	var near := Geometry2D.get_closest_point_to_segment(foe.position, projectile.position, to)
	if near.distance_to(foe.position) > projectile.radius + foe.radius + 2.0:
		return false
	return absf(foe.facing.angle_to(-projectile.direction)) <= deg_to_rad(float(_cfg(foe, "guard").get("arc", 120.0))) * 0.5


func step(foe: EnemySim, delta: float, warrior: Object, distance: float) -> void:
	var rng := foe._rng
	var world: CombatWorld = foe.world
	var speed := float(foe.data["stats"]["speed"]) * foe._speed_mult() * foe.statuses.speed_mult() * foe.speed_boost
	if enraged:
		speed *= float(_cfg(foe, "fury").get("speed", 1.0))
	var to := foe.facing
	var around := to.orthogonal() * _side
	if _last_target != Vector2.INF:
		_target_velocity = _target_velocity.lerp(((warrior.position - _last_target) / delta).limit_length(260.0), 0.2)
	_last_target = warrior.position
	_side_left -= delta
	if _side_left <= 0.0:
		_side_left = rng.randf_range(0.7, 1.8)
		_side = -_side

	if _dash_left > 0.0:
		_dash_left -= delta
		foe.position = world.resolve_position(foe.position + _dash * delta, foe.radius, foe)
		return
	var fury := _cfg(foe, "fury")
	if not enraged and not fury.is_empty() and foe.health < foe.max_health * float(fury["below"]) and not foe._attack("fury").is_empty():
		enraged = true
		guard_left = 0.0
		foe._start_telegraph(foe._attack("fury"))
		return

	var held: bool = not foe.drag.view().is_empty()  # arrastrado o retenido: ni se aparta ni desvía
	if not held:
		_watch_shots(foe, delta, warrior)
		if _dash_left > 0.0:
			return
	if _read_floor(foe, delta, warrior, speed, held):
		return
	# En pandilla espera su turno: rodea y amenaza mientras otros atacan.
	if foe.pack_waits(warrior):
		foe._step_waiting(delta, warrior, distance, speed)
		return
	# El ataque propio (`ai.signature`), desde la segunda fase.
	var signature := String(foe.data["ai"].get("signature", ""))
	if foe.phase >= 1 and not signature.is_empty() and foe._ready_attack(signature) and distance <= _trigger(foe, signature):
		if foe._attack(signature).has("leap"):
			foe.leap_target = foe._landing(warrior.position)
		_attack(foe, signature, signature)
		return
	# Contra quien huye (`ai.anti_flee`): si se le va, le lanza algo que frena.
	var anti := _cfg(foe, "anti_flee")
	if not anti.is_empty() and foe._ready_attack(anti["attack"]) and distance >= float(anti["from"]) \
			and distance <= _trigger(foe, anti["attack"]) and world.clear_shot(foe.position, warrior.position) \
			and (rushing or _target_velocity.dot(to) > 40.0 or foe._quiet > 2.0):
		foe.facing = (warrior.position + _target_velocity * float(foe._attack(anti["attack"])["windup"]) - foe.position).normalized()
		_attack(foe, anti["attack"], anti["attack"])
		return
	# Aporrearlo sin leerlo se paga: al tercer golpe seguido contesta, esté como esté, con su aviso.
	var patience := int(foe.data["ai"].get("retaliate", 0))
	if patience > 0 and foe._hits_taken >= patience and foe._ready_attack("riposte") \
			and distance <= float(foe._attack("riposte")["range"]) + EnemySim.WARRIOR_RADIUS:
		foe._hits_taken = 0
		# Ni el castigo se repite tres veces seguidas.
		var id := "backslash" if _history == (["riposte", "riposte"] as Array[String]) else "riposte"
		_attack(foe, id, id)
		return
	if guard_left > 0.0:
		guard_left -= delta
		if distance <= _trigger(foe, "slash") and foe._ready_attack("slash") and _lights == 0:
			guard_left = 0.0
		else:
			var guard := _cfg(foe, "guard")
			var pace := float(guard.get("far_walk" if distance > 120.0 else "walk", 0.45))
			_walk(foe, to if distance > _trigger(foe, "slash") - 8.0 else Vector2.ZERO, speed * pace, delta, warrior)
			return

	var rush := _cfg(foe, "rush")
	if distance > float(rush.get("far", INF)):
		_far += delta
	else:
		_far = maxf(0.0, _far - delta * 2.0)
	if _far >= float(rush.get("after", INF)):
		rushing = true
	elif rushing and distance <= float(rush.get("until", 80.0)):
		rushing = false

	if not world.clear_shot(foe.position, warrior.position):
		# Una columna o un muro por medio: lo salta con aviso o lo rodea por el lado corto.
		if foe._ready_attack("leap") and distance >= 90.0 and distance <= _trigger(foe, "leap"):
			_leap(foe, warrior)
		else:
			_walk(foe, _way_round(foe, delta, warrior.position), speed * (float(rush.get("speed", 1.0)) if rushing else 1.0), delta, warrior)
		return
	_detour_left = 0.0

	if rushing:
		_step_rush(foe, delta, warrior, distance, speed, rush)
		return

	# Se le escapa: a por él ya, sin esperar a que esté lejos.
	if distance > 70.0 and _target_velocity.dot(to) > 90.0:
		rushing = true
		return
	var passive := foe._quiet > 3.0
	if passive:
		pause = 0.0
		speed *= 1.2
	# Si el jugador carga algo grande cerca, se aparta.
	if distance < 110.0 and warrior is PlayerSim and warrior.state == PlayerSim.AttackState.WINDUP and warrior.state_time > 0.2 \
			and String(warrior.current_skill.get("slot", "")) in ["M2", "ULTIMATE"]:
		_walk(foe, -to + around * 0.5, speed, delta, warrior)
		return
	pause -= delta
	var reach := _trigger(foe, "slash")
	if pause > 0.0:
		# Ronda de lado, con el arma viva.
		_walk(foe, around + to * clampf((distance - 85.0) / 30.0, -1.0, 1.0), speed * 0.65, delta, warrior)
		return
	if plan != "lunge" and distance <= reach and foe._ready_attack("feint" if plan == "feint" else "slash"):
		_attack(foe, "feint" if plan == "feint" else "slash", plan)
		return
	if foe._ready_attack("lunge") and distance <= _trigger(foe, "lunge") and distance >= 70.0 and (plan == "lunge" or passive):
		_attack(foe, "lunge", "lunge")
		return
	var wanted := 95.0 if plan == "lunge" and foe._ready_attack("lunge") else reach - 4.0
	if not foe._ready_attack("slash") and not foe._ready_attack("lunge"):
		wanted = 80.0
	# La estocada quiere media distancia: si se le han echado encima, da el tajo en vez de recular sin fin.
	if plan == "lunge" and distance < 62.0:
		plan = "slash"
	var closing := clampf((distance - wanted) / 20.0, -0.7, 1.0)
	_walk(foe, to * closing + around * (0.45 if distance > 60.0 else 0.15), speed, delta, warrior)


## A por el que se aleja: en zigzag, más deprisa, cortando hacia donde va, y con salto o estocada para cerrar.
func _step_rush(foe: EnemySim, delta: float, warrior: Object, distance: float, speed: float, rush: Dictionary) -> void:
	var rng := foe._rng
	# La estocada a la carrera y el salto apuntan adonde va a estar; fijado el rumbo al avisar, ya no gira.
	if foe._ready_attack("dash_cut") and distance >= 45.0 and distance <= _trigger(foe, "dash_cut"):
		var spot: Vector2 = warrior.position + _target_velocity * float(foe._attack("dash_cut")["windup"])
		foe.facing = (spot - foe.position).normalized()
		_attack(foe, "dash_cut", "lunge")
		return
	if foe._ready_attack("leap") and distance >= float(rush.get("leap_from", 130.0)) and distance <= _trigger(foe, "leap"):
		_leap(foe, warrior)
		return
	if distance <= _trigger(foe, "slash") and foe._ready_attack("slash"):
		rushing = false
		_far = 0.0
		_attack(foe, "slash", "slash")
		return
	_zig_left -= delta
	if _zig_left <= 0.0:
		_zig_left = float(rush.get("zig_seconds", 0.45)) * rng.randf_range(0.7, 1.3)
		_zig = -_zig
	var ahead: Vector2 = warrior.position + _target_velocity * minf(distance / maxf(speed, 1.0), float(rush.get("lead", 0.6)))
	ahead = ahead.clamp(foe.world.bounds.position, foe.world.bounds.end)
	var heading := (ahead - foe.position).normalized()
	# Cerca ya no zigzaguea: va recto a por él.
	if distance > 110.0:
		heading = heading.rotated(deg_to_rad(float(rush.get("zigzag", 35.0))) * _zig)
	# Si está disparando o pegando, aprieta más.
	var busy: bool = warrior is PlayerSim and warrior.state != PlayerSim.AttackState.IDLE
	_walk(foe, heading, speed * float(rush.get("speed_busy" if busy else "speed", 1.0)), delta, warrior)


func _leap(foe: EnemySim, warrior: Object) -> void:
	var flight := float(foe._attack("leap")["windup"]) + float(foe._attack("leap")["active"])
	var aim: Vector2 = warrior.position + _target_velocity * flight * float(_cfg(foe, "rush").get("leap_lead", 0.0))
	foe.leap_target = foe._landing(aim.clamp(foe.world.bounds.position, foe.world.bounds.end))
	_attack(foe, "leap", "leap")


func _attack(foe: EnemySim, id: String, name: String) -> void:
	_history.append(name)
	if _history.size() > 2:
		_history.remove_at(0)
	swings += 1
	guard_left = 0.0
	foe._start_telegraph(foe._attack(id))


func _trigger(foe: EnemySim, id: String) -> float:
	return float(foe._attack(id).get("trigger_range", 44.0))


func _cfg(foe: EnemySim, key: String) -> Dictionary:
	return foe.data["ai"].get(key, {})


func _walk(foe: EnemySim, heading: Vector2, speed: float, delta: float, warrior: Object) -> void:
	if heading.length_squared() < 0.0001:
		return
	heading = _avoid_traps(foe, heading.normalized(), warrior)
	var before := foe.position
	foe.position = foe.world.resolve_position(foe.position + heading * speed * delta, foe.radius, foe)
	if foe.position.distance_to(before) < speed * delta * 0.3:
		_side = -_side  # pared: rodea por el otro lado


## Por dónde rodear lo que tapa: el punto de desvío más corto desde el que ya se ve el camino; se mantiene un momento.
func _way_round(foe: EnemySim, delta: float, target: Vector2) -> Vector2:
	_detour_left -= delta
	var world: CombatWorld = foe.world
	if _detour_left > 0.0 and foe.position.distance_to(_detour) > 8.0:
		return (_detour - foe.position).normalized()
	var line := target - foe.position
	var side := line.normalized().orthogonal()
	var best := Vector2.INF
	var cost := INF
	for along: float in [0.25, 0.5, 0.75]:
		for off in range(1, 9):
			for turn: float in [1.0, -1.0]:
				var point: Vector2 = foe.position + line * along + side * turn * 30.0 * off
				if not world.bounds.grow(-foe.radius).has_point(point):
					continue
				var total: float = foe.position.distance_to(point) + point.distance_to(target)
				if total < cost and world.clear_shot(foe.position, point, foe.radius) and world.clear_shot(point, target, foe.radius):
					cost = total
					best = point
	if best == Vector2.INF:
		# No hay un solo giro que valga (mapa de casillas): sigue el camino o rodea de lado.
		var flow := world.path_direction(foe.position)
		return flow if flow != Vector2.ZERO else side * _side + line.normalized() * 0.35
	_detour = best
	_detour_left = 0.35
	return (best - foe.position).normalized()


## Flechas y dardos que vienen hacia él: tarda en reaccionar, a veces falla, y entonces desvía o da un paso de lado.
func _watch_shots(foe: EnemySim, delta: float, warrior: Object) -> void:
	var rng := foe._rng
	var cfg := _cfg(foe, "sidestep")
	var guard := _cfg(foe, "guard")
	if cfg.is_empty() and guard.is_empty():
		return
	if _shot_timer >= 0.0:
		_shot_timer -= delta
		if _shot_timer < 0.0:
			_answer_shot(foe, warrior)
		return
	for projectile: ProjectileSim in foe.world.projectiles:
		if projectile.hostile or _seen.has(projectile.id):
			continue
		var to: Vector2 = foe.position - projectile.position
		var ahead := to.dot(projectile.direction)
		if ahead <= 0.0 or ahead > projectile.range_left + foe.radius or absf(to.cross(projectile.direction)) > projectile.radius + foe.radius + 10.0:
			continue
		_seen[projectile.id] = true
		_shot = projectile
		_shot_timer = float(cfg.get("reaction", 0.25)) + rng.randf_range(-1.0, 1.0) * float(cfg.get("jitter", 0.06))
		return


func _answer_shot(foe: EnemySim, warrior: Object) -> void:
	var rng := foe._rng
	var shot: ProjectileSim = _shot
	_shot = null
	if shot == null or guard_left > 0.0:
		return
	var guard := _cfg(foe, "guard")
	var basic := String(shot.skill.get("kind", "")) == "basic"
	_shots += 1
	_shots_left = 2.0
	# Al tercer tiro seguido ya no se lo piensa.
	if basic and not guard.is_empty() and _guard_wait <= 0.0 and foe.position.distance_to(warrior.position) > _trigger(foe, "slash") \
			and rng.randf() < (1.0 if _shots >= 3 else float(guard["chance"])):
		_raise_guard(guard)
		return
	var cfg := _cfg(foe, "sidestep")
	if cfg.is_empty() or _step_wait > 0.0 or rng.randf() >= float(cfg["chance"]):
		return
	# De lado respecto a la línea del tiro, hacia donde ya está (y hacia donde haya sitio).
	var side: Vector2 = shot.direction.orthogonal()
	if (foe.position - shot.position).dot(side) < 0.0:
		side = -side
	var length := float(cfg["distance"])
	if foe.world.resolve_position(foe.position + side * length, foe.radius, foe).distance_to(foe.position) < length * 0.6:
		side = -side
	_dash = side * (length / float(cfg["seconds"]))
	_dash_left = float(cfg["seconds"])
	_step_wait = float(cfg["cooldown"])


## Zonas marcadas en el suelo que ha dejado el rival y todavía se pueden evitar: [{key, at, radius, kind}].
func _hazards(warrior: Object) -> Array:
	var out: Array = []
	var kit: Object = warrior.get("class_kit")
	if kit == null:
		return out
	for spec: Array in [["meteors", "meteor"], ["vortices", "vortex"], ["rains", "rain"], ["traps", "trap"]]:
		var list: Variant = kit.get(spec[0])
		if not list is Array:
			continue
		for zone: Dictionary in list:
			if bool(zone.get("landed", false)):
				continue
			var radius := float(zone["skill"]["radius"]) if spec[1] == "rain" else float(zone.get("radius", 18.0))
			out.append({"key": "%s%d" % [spec[1], zone["id"]], "at": zone["at"], "radius": radius, "kind": spec[1]})
	return out


## Sale de la zona marcada en la que está, si la ha leído. Devuelve true mientras sale.
func _read_floor(foe: EnemySim, delta: float, warrior: Object, speed: float, held: bool) -> bool:
	var cfg := _cfg(foe, "read")
	if cfg.is_empty():
		return false
	var rng := foe._rng
	for zone: Dictionary in _hazards(warrior):
		var key: String = zone["key"]
		var trap: bool = zone["kind"] == "trap"
		var out: Vector2 = foe.position - zone["at"]
		# El cepo se ve de antes: lo esquiva al pasar (_avoid_traps), no sale corriendo.
		if not trap and out.length() > float(zone["radius"]) + foe.radius * 0.5:
			continue
		if trap and out.length() > 160.0:
			continue
		if not _read.has(key):
			_read[key] = {"left": float(cfg.get("reaction", 0.35)) + rng.randf_range(-1.0, 1.0) * float(cfg.get("jitter", 0.08)),
					"ok": rng.randf() < float(cfg.get("chance", 0.7))}
		var read: Dictionary = _read[key]
		read["left"] = float(read["left"]) - delta
		# Arrastrado solo le queda salir del remolino, y con él ya dentro no llega.
		if trap or float(read["left"]) > 0.0 or not read["ok"] or (held and zone["kind"] != "vortex"):
			continue
		guard_left = 0.0
		var away := out.normalized() if out.length() > 1.0 else -foe.facing
		_walk(foe, away, speed * float(cfg.get("speed", 1.2)), delta, warrior)
		return true
	return false


## No pisa un cepo que ha visto: lo bordea.
func _avoid_traps(foe: EnemySim, heading: Vector2, warrior: Object) -> Vector2:
	for zone: Dictionary in _hazards(warrior):
		if zone["kind"] != "trap" or not _read.has(zone["key"]):
			continue
		var read: Dictionary = _read[zone["key"]]
		var to: Vector2 = zone["at"] - foe.position
		var clear := float(zone["radius"]) + foe.radius + 8.0
		if not read["ok"] or float(read["left"]) > 0.0 or to.dot(heading) <= 0.0 or to.length() > clear + 30.0 \
				or absf(to.cross(heading)) > clear:
			continue
		return (to.orthogonal() * (-1.0 if to.orthogonal().dot(heading) < 0.0 else 1.0)).normalized()
	return heading
