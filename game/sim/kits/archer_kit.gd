extends ClassKit
## Reglas del arquero (docs/kits/ARQUERO.md): tensado con punto perfecto, concentración, flechas con altura, gancho,
## rebufo, marca, cepo y lluvia. La concentración es el pulso: disparar la gasta, respirar la devuelve y sin ella
## no hay tiro perfecto. Los números salen de data/classes/archer.json ("archer") y data/skills/archer.json.

const DRAW := "arc_draw"
const SLOT_DRAW := "M2"
const PHYSICAL := ["arc_quick", "arc_draw", "arc_pierce"]

## Lo que viaja al cliente sobre flechas que acaban de clavarse se guarda estos ticks.
const ENDED_TICKS := 12

var traps: Array = []  # {id, at, arm, life}
var rains: Array = []  # {id, at, z, t, done, skill, tracker}
var mark: Object = null
var mark_left := 0.0
var mark_stacks := 0
var glide := {}        # {from, to, z0, z1, t, time, lift}
var pulls: Array = []  # {target, left, step}
var half_draw := 0.0   # segundos que dura la mejora del salto: el siguiente tensado llega en la mitad
var ready_draw := 0.0  # esquiva por poco: el siguiente tensado llega ya perfecto
var grade := ""        # último disparo de tensado: "weak", "normal", "perfect"
var winded := false    # sin pulso: flechas flojas y sin perfecto hasta recuperar un poco
var refunds := 0       # perfectos que han devuelto concentración (el cliente late con cada uno)

var _calm := 0.0       # segundos sin disparar ni tensar
var _queued := false   # clic dado antes de que acabe el ritmo de la flecha anterior

var _pressed := false
var _target := Vector2.ZERO
var _lock := 0.0
var _ended: Array = []
var _next := 0
var _draw_tick := 0  # en qué tick se empezó a tensar


## Flecha del arquero: vuela en el plano a la altura de los pies de quien la tira (se dibuja un metro más arriba),
## baja sola desde una plataforma, choca con las plataformas altas y no atraviesa en un tick a quien cruza.
class Arrow extends ProjectileSim:
	const BODY := 72.0    # alto de un cuerpo (px)
	const CHEST := 40.0   # a qué altura sobre z va la flecha
	const DROP := 200.0   # px/s que baja al salir de una plataforma
	var kit: ClassKit
	var surface := ""     # dónde acabó: "ground", "wall" o "body"
	var struck: Object = null

	func step(world: Object, delta: float) -> void:
		if not alive:
			return
		var distance := minf(speed * delta, range_left)
		var from := position
		position += direction * distance
		range_left -= distance
		travelled += distance
		var floor_at: float = world.floor_height(position)
		if floor_at < z:
			z = move_toward(z, floor_at, DROP * delta)
		if floor_at > z + CHEST + 4.0:
			position = from
			_end("wall")
			return
		var crossed: Array = []
		for target: Object in world.get_living_targets(owner):
			if _already_hit.has(target.get_instance_id()):
				continue
			var near := Geometry2D.get_closest_point_to_segment(target.position, from, position)
			var height: Variant = target.get("z")
			var feet := float(height) if height != null else 0.0
			if near.distance_to(target.position) <= radius + float(target.radius) and z + CHEST >= feet and z + CHEST <= feet + BODY:
				crossed.append(target)
		crossed.sort_custom(func(a: Object, b: Object) -> bool: return from.distance_squared_to(a.position) < from.distance_squared_to(b.position))
		for target: Object in crossed:
			_already_hit[target.get_instance_id()] = true
			kit.arrow_hit(self, target)
			if pierce_left <= 0:
				position = Geometry2D.get_closest_point_to_segment(target.position, from, position)
				struck = target
				_end("body")
				return
			pierce_left -= 1
		if not world.bounds.has_point(position) or world.blocked_by_obstacle(position, radius):
			_end("wall")
		elif range_left <= 0.001:
			_end("ground")

	func _end(where: String) -> void:
		surface = where
		alive = false


func _cfg() -> Dictionary:
	return me.class_def.get("archer", {})


func reset() -> void:
	traps = []
	rains = []
	pulls = []
	glide = {}
	mark = null
	mark_left = 0.0
	mark_stacks = 0
	half_draw = 0.0
	ready_draw = 0.0
	grade = ""
	_pressed = false
	_lock = 0.0
	_ended = []
	winded = false
	_calm = 0.0
	_queued = false


# --- Entrada: un solo botón para disparar y tensar ---------------------------------

## Pulsar empieza a tensar; soltar antes de 0,2 s es un disparo rápido. Con el tensado en espera, sale el rápido.
func input(message: Object, actions: Dictionary, _delta: float) -> void:
	_target = message.target_pos
	var player := me
	var pressed := bool(actions.get("basic", false))
	actions.erase("basic")
	# Ni andando ni volviendo a pulsar sale antes de tiempo: el clic espera a que acabe la flecha anterior.
	if float(player.cooldowns.get("arc_quick", 0.0)) > 0.0:
		_queued = _queued or (pressed and not _pressed)
		_pressed = false
		player._slot_prev[SLOT_DRAW] = bool(actions.get("m2", false))
		return
	if _queued and not pressed:
		player.buffered_slot = "M1"
		player.buffer_timer = PlayerSim.BUFFER_SECONDS
	_queued = false
	if pressed and _lock <= 0.0 and player.loadout.has(SLOT_DRAW):
		var can_draw: bool = player.attack_cooldown_left(SLOT_DRAW) <= 0.0
		if not _pressed:
			player.buffered_slot = SLOT_DRAW if can_draw else "M1"
			player.buffer_timer = PlayerSim.BUFFER_SECONDS
		elif can_draw and player.state == PlayerSim.AttackState.IDLE and player.buffered_slot == "":
			player.buffered_slot = SLOT_DRAW
			player.buffer_timer = PlayerSim.BUFFER_SECONDS
		actions["m2"] = true
	# Que el motor no vuelva a apuntarlo por su cuenta.
	player._slot_prev[SLOT_DRAW] = bool(actions.get("m2", false))
	_pressed = pressed


## El tensado se soltó antes de ser tal: es un disparo rápido y sigue por donde iba la animación.
func _to_quick() -> void:
	var player := me
	var quick: Dictionary = (player.loadout["M1"] as Dictionary).duplicate(true)
	player.cooldowns.erase(DRAW)
	player.current_skill = quick
	player._apply_combo()
	player._attack_damage_mult = float(player.current_skill["damage_mult"])
	player.cooldowns["arc_quick"] = maxf(0.0, player.total_attack_duration(player.current_skill) - player.state_time)
	player.hold_time = 0.0
	player._released = true


func started(skill: Dictionary) -> void:
	if skill.get("id", "") == DRAW:
		_draw_tick = me.tick


## La cuerda se suelta: el servidor decide si fue flojo, normal o perfecto. Devuelve el segundo del clip de suelta.
func released() -> float:
	var player := me
	if player.current_skill.get("id", "") != DRAW:
		return 0.0
	if player.hold_time <= 0.0:
		_to_quick()
		return player.state_time
	var skill := player.current_skill
	var held := _held_seconds()
	var window := _window()
	grade = "weak" if held < window[0] - 0.0001 else ("perfect" if held <= window[1] + 0.0001 else "normal")
	if winded and grade == "perfect":
		grade = "normal"
	var shot: Dictionary = skill["grades"][grade]
	skill["grade"] = grade
	skill["damage_mult"] = shot["damage_mult"]
	skill["projectile"] = (skill["projectile"] as Dictionary).duplicate()
	skill["projectile"].merge(shot["projectile"], true)
	if grade == "perfect":
		skill["opens"] = true
		skill["clips"]["strike"] = "arc_release_perfect"
	player._attack_damage_mult = float(shot["damage_mult"])
	half_draw = 0.0
	ready_draw = 0.0
	return 0.0


## Lo que lleva pulsado el tensado, contado en ticks.
func _held_seconds() -> float:
	return (me.tick - _draw_tick) / 60.0


## [desde, hasta] del tiro perfecto, en segundos desde que se pulsó.
func _window() -> Array:
	var cfg: Dictionary = _cfg()["perfect"]
	if ready_draw > 0.0:
		return [float(cfg["ready_point"]), float(cfg["ready_point"]) + float(cfg["ready_window"])]
	var point := float(cfg["point"]) * (float(cfg["leap_factor"]) if half_draw > 0.0 else 1.0)
	return [point - float(cfg["early"]), point + float(cfg["window"]) + float(cfg["late"])]


# --- Fase activa ---------------------------------------------------------------

func enter_active(skill: Dictionary) -> bool:
	var player := me
	var aim := player.attack_aim
	match String(skill["id"]):
		"arc_quick", "arc_draw", "arc_pierce":
			skill = _spend(skill)
			var count := int(skill["projectile"]["count"])
			var spread := deg_to_rad(float(skill["projectile"]["spread"]))
			for i in count:
				var angle := 0.0 if count == 1 else lerpf(-spread / 2.0, spread / 2.0, float(i) / float(count - 1))
				_shoot(skill, aim.rotated(angle), float(skill["projectile"]["range"]))
			if skill.has("recoil"):
				_slide_self(-aim, float(skill["recoil"]), 0.14, 0.0)
		"arc_grapple":
			var reach := float(skill["projectile"]["range"])
			if _target != Vector2.ZERO:
				reach = clampf(player.position.distance_to(_target), 40.0, reach)
			_shoot(skill, aim, reach)
		"arc_blast":
			_blast(skill, aim)
		"arc_mark":
			_set_mark(skill, aim)
		"arc_snare":
			_set_trap(skill, aim)
		"arc_rain":
			_next += 1
			var at := _point(aim, float(skill["reach"]))
			rains.append({"id": _next, "at": at, "z": player.world.floor_height(at), "t": 0.0, "done": 0,
					"skill": skill.duplicate(true), "tracker": {"resource": 0.0, "ult": 0.0}})
		_:
			return false
	player.projectiles_launched.emit(skill, aim)
	return true


## Lo que cuesta soltar la cuerda. El tensado perfecto se paga solo y sobra.
func _spend(skill: Dictionary) -> Dictionary:
	var focus: Dictionary = _cfg()["focus"]
	_calm = 0.0
	if skill["id"] == "arc_quick":
		if winded:
			me._attack_damage_mult *= float(focus["weak_mult"])
			skill = skill.duplicate(true)
			skill["projectile"]["visual"] = "arc_weak"
		_focus(-float(focus["quick"]))
	elif skill["id"] == DRAW:
		_focus(-float(focus["draw"]))
		if skill.get("grade", "") == "perfect":
			_focus(float(focus["perfect"]))
			refunds += 1
	return skill


func _shoot(skill: Dictionary, direction: Vector2, reach: float) -> void:
	var player := me
	var spec: Dictionary = (skill["projectile"] as Dictionary).duplicate()
	spec["range"] = reach
	var own := skill.duplicate(true)
	own["projectile"] = spec
	var arrow := Arrow.new(player, own, direction, player.position + direction * (PlayerSim.RADIUS - 2.0),
			player._attack_damage_mult, 1.0, player._swing_tracker)
	arrow.kit = self
	player.world.spawn_projectile(arrow)


## Punto marcado con el cursor, a `reach` px como mucho.
func _point(aim: Vector2, reach: float) -> Vector2:
	var player := me
	var distance := reach
	if _target != Vector2.ZERO:
		distance = minf(player.position.distance_to(_target), reach)
	var at := player.position + aim * distance
	var bounds: Rect2 = player.world.bounds
	return at.clamp(bounds.position + Vector2.ONE * PlayerSim.RADIUS, bounds.end - Vector2.ONE * PlayerSim.RADIUS)


## Una flecha toca un cuerpo.
func arrow_hit(arrow: Arrow, target: Object) -> void:
	if arrow.skill["id"] == "arc_grapple":
		return
	var player := me
	var skill: Dictionary = arrow.skill.duplicate(true)
	skill["distance"] = arrow.travelled + PlayerSim.RADIUS
	# De dónde "viene" el golpe: por detrás de la flecha y a la altura del blanco, para bloqueos y alturas.
	skill["from"] = target.position - arrow.direction * 24.0
	player._apply_skill_hit(target, skill, arrow.damage_mult, arrow.tracker)


func projectile_ended(projectile: ProjectileSim) -> void:
	if not projectile is Arrow:
		return
	var arrow := projectile as Arrow
	_ended.append({"id": arrow.id, "position": [arrow.position.x, arrow.position.y], "z": arrow.z, "surface": arrow.surface,
			"direction": [arrow.direction.x, arrow.direction.y], "visual": arrow.visual, "tick": me.tick})
	if arrow.skill["id"] == "arc_grapple" and me.alive and not me.helpless() and not me.dodging:
		_anchor(arrow)


# --- Daño -----------------------------------------------------------------------

func roll_hit(target: Object, skill: Dictionary, hit: Dictionary) -> void:
	var id := String(skill.get("id", ""))
	if skill.get("grade", "") == "perfect":
		# El número del perfecto ya cuenta el crítico.
		hit["critical"] = true
		hit["mult"] = float(hit["mult"]) / PlayerSim.CRIT_MULTIPLIER
	if id in PHYSICAL and float(skill.get("distance", 999.0)) < float(_cfg()["near"]["distance"]):
		hit["mult"] = float(hit["mult"]) * float(_cfg()["near"]["mult"])
	if id in PHYSICAL and target == mark and mark_left > 0.0:
		hit["mult"] = float(hit["mult"]) * (1.0 + float(_cfg()["mark"]["step"]) * float(mark_stacks + 1))
	if id == "arc_rain" and target.get("opening") != null and target.opening.left > 0.0:
		hit["mult"] = float(hit["mult"]) * (1.0 + float(skill["opened_bonus"]))


func after_hit(target: Object, skill: Dictionary, dealt: float, _critical: bool) -> void:
	var id := String(skill.get("id", ""))
	if dealt <= 0.0 or not id in PHYSICAL:
		return
	if target == mark and mark_left > 0.0 and target.alive:
		mark_stacks += 1
		if mark_stacks >= int(_cfg()["mark"]["hits"]):
			me._open_target(target)
			mark = null
			mark_left = 0.0


func damaged(dealt: float, is_dot: bool) -> void:
	if dealt > 0.0 and not is_dot:
		_focus(-float(_cfg()["focus"]["lost"]))


func _focus(amount: float) -> void:
	var player := me
	var before := player.resource.current_amount
	player.resource.current_amount = clampf(before + amount, 0.0, player.resource.max_amount)
	if not is_equal_approx(before, player.resource.current_amount):
		player.resource_changed.emit(player.resource.current_amount, player.resource.max_amount)
	_check_pulse()


func _check_pulse() -> void:
	var left := me.resource.get_current()
	if left <= 0.001:
		winded = true
	elif left >= float(_cfg()["focus"]["recover"]) - 0.001:
		winded = false


## Respirar: un rato sin disparar ni tensar y la concentración vuelve. Moverse no lo frena.
func _breathe(delta: float) -> void:
	var player := me
	var focus: Dictionary = _cfg()["focus"]
	_check_pulse()  # las habilidades también pueden dejarlo a cero
	if player.state == PlayerSim.AttackState.WINDUP or player.state == PlayerSim.AttackState.ACTIVE:
		_calm = 0.0
		return
	_calm += delta
	if _calm > float(focus["calm"]):
		_focus(float(focus["regen"]) * delta)


# --- Salto ----------------------------------------------------------------------

func dodged() -> void:
	glide = {}
	half_draw = float(_cfg()["perfect"]["buff_seconds"])
	me.clip_started.emit("arc_leap", 0.0)


func evaded(_source: Vector2) -> void:
	if me.dodging:
		ready_draw = float(_cfg()["perfect"]["buff_seconds"])


# --- Cada tick ------------------------------------------------------------------

func step(delta: float) -> void:
	var player := me
	half_draw = maxf(0.0, half_draw - delta)
	ready_draw = maxf(0.0, ready_draw - delta)
	_lock = maxf(0.0, _lock - delta)
	_ended = _ended.filter(func(e: Dictionary) -> bool: return player.tick - int(e["tick"]) < ENDED_TICKS)
	var skill := player.current_skill
	if player.state == PlayerSim.AttackState.WINDUP and not skill.is_empty():
		# Se sigue apuntando hasta que sale la flecha.
		if String(skill.get("shape", "")) == "projectile" or skill.get("id", "") == "arc_rain":
			player.attack_aim = player.aim_dir
		if skill.get("id", "") == DRAW and not player._released and player.hold_time <= 0.0 and not player._slot_held(SLOT_DRAW):
			_to_quick()
			player._set_clip("strike", player.state_time)
	mark_left = maxf(0.0, mark_left - delta)
	if mark != null and (mark_left <= 0.0 or not mark.alive):
		mark = null
		mark_left = 0.0
	_breathe(delta)
	_step_traps(delta)
	_step_rains(delta)
	for pull: Dictionary in pulls:
		pull["left"] = float(pull["left"]) - delta
		var target: Object = pull["target"]
		if target.alive:
			target.push_from(player.position, -float(pull["step"]))
	pulls = pulls.filter(func(p: Dictionary) -> bool: return float(p["left"]) > 0.001)


# --- Movimiento propio: gancho, rebufo y retroceso ------------------------------

func move(delta: float) -> bool:
	if glide.is_empty():
		return false
	var player := me
	if player.helpless() or not player.alive:
		glide = {}
		return false
	glide["t"] = float(glide["t"]) + delta
	var u := clampf(float(glide["t"]) / float(glide["time"]), 0.0, 1.0)
	var from: Vector2 = glide["from"]
	var to: Vector2 = glide["to"]
	var at := from.lerp(to, 1.0 - (1.0 - u) * (1.0 - u))
	var height := lerpf(glide["z0"], glide["z1"], minf(1.0, u * 2.5)) + sin(u * PI) * float(glide["lift"])
	# Antes de cruzar el borde de una plataforma ya va por encima.
	var ahead := at + (to - from).normalized() * (PlayerSim.RADIUS + 6.0)
	if float(glide["z1"]) > float(glide["z0"]):
		height = maxf(height, minf(player.world.floor_height(ahead), float(glide["z1"])))
	player.position = at
	player.z = maxf(height, player.world.floor_height(at))
	player.vz = 0.0
	player.velocity = Vector2.ZERO
	if u >= 1.0:
		player.position = to
		player.z = player.world.floor_height(to)
		glide = {}
		for target: Object in player.world.get_living_targets(player):
			if target.position.distance_to(to) < 70.0:
				_lock = float(_cfg()["arrive_lock"])
	return true


func _start_glide(to: Vector2, time: float, lift: float) -> void:
	var player := me
	glide = {"from": player.position, "to": to, "z0": player.z, "z1": player.world.floor_height(to), "t": 0.0, "time": time, "lift": lift}


## Sitio libre más cercano a `point`: dentro de la arena, fuera de muros y cuerpos, y no metido en una plataforma.
func safe_spot(point: Vector2) -> Vector2:
	var world: Object = me.world
	var at := point
	for attempt in 4:
		at = world.resolve_position(at, PlayerSim.RADIUS)
		var out: Vector2 = world.push_from_platforms(at, world.floor_height(at), PlayerSim.RADIUS)
		if out.is_equal_approx(at):
			return at
		at = out
	return me.position


## Hasta dónde llega un cuerpo empujado desde `from`: se para en muros, bordes y escalones (no en otros cuerpos).
func slide(from: Vector2, height: float, direction: Vector2, distance: float) -> Vector2:
	var world: Object = me.world
	var inside: Rect2 = world.bounds.grow(-PlayerSim.RADIUS)
	var at := from
	var steps := int(ceil(distance / 4.0))
	for i in range(1, steps + 1):
		var point := from + direction * minf(4.0 * i, distance)
		if not inside.has_point(point) or world.blocked_by_obstacle(point, PlayerSim.RADIUS) \
				or (world.grid != null and not world.grid.push_out(point, PlayerSim.RADIUS).is_equal_approx(point)) \
				or not world.push_from_platforms(point, height, PlayerSim.RADIUS).is_equal_approx(point):
			break
		at = point
	return at


func _slide_self(direction: Vector2, distance: float, time: float, lift: float) -> void:
	var player := me
	var to := slide(player.position, player.z, direction, distance)
	_start_glide(safe_spot(to), time, lift)


## La flecha gancho se ha clavado: tirar de quien dispara (y del alcanzado).
func _anchor(arrow: Arrow) -> void:
	var player := me
	var cfg: Dictionary = _cfg()["grapple"]
	var to := arrow.position
	if arrow.struck != null:
		var target: Object = arrow.struck
		var apart: Vector2 = target.position - player.position
		var gap: float = PlayerSim.RADIUS + float(target.radius) + 16.0
		var half := maxf(0.0, (apart.length() - gap) / 2.0)
		var side: Vector2 = apart.normalized()
		if target.has_method("push_from") and not (target.has_method("is_boss") and target.is_boss()):
			pulls.append({"target": target, "left": float(cfg["pull_time"]), "step": half / (float(cfg["pull_time"]) * 60.0)})
		else:
			half *= 2.0
		to = slide(player.position, player.z, side, half)
	else:
		if arrow.surface == "wall":
			to = arrow.position - arrow.direction * PlayerSim.RADIUS
			# Si es el canto de una plataforma, se sube a ella.
			var beyond := arrow.position + arrow.direction * 12.0
			for platform: Dictionary in player.world.platforms:
				var rect: Rect2 = platform["rect"]
				if rect.has_point(beyond) and float(platform["height"]) > arrow.z:
					var inner := rect.grow(-(PlayerSim.RADIUS + 4.0))
					to = (beyond + arrow.direction * PlayerSim.RADIUS).clamp(inner.position, inner.end)
	to = safe_spot(to)
	var time := maxf(float(cfg["min_time"]), player.position.distance_to(to) / float(cfg["speed"]))
	_start_glide(to, time, float(cfg["lift"]))


## Rebufo: él sale hacia atrás y los de cerca, hacia el otro lado; contra un muro quedan abiertos.
func _blast(skill: Dictionary, aim: Vector2) -> void:
	var player := me
	var origin := player.position
	for target: Object in player.world.get_living_targets(player):
		var apart: Vector2 = target.position - origin
		var height: Variant = target.get("z")
		if apart.length() > float(skill["radius"]) + float(target.radius) or absf(player.z - (float(height) if height != null else 0.0)) > PlayerSim.MELEE_REACH_Z:
			continue
		var away := apart.normalized() if apart.length_squared() > 0.01 else aim
		var wanted := float(skill["push"])
		var to := slide(target.position, float(height) if height != null else 0.0, away, wanted)
		var blocked := to.distance_to(target.position) < wanted * 0.7
		if target.has_method("push_from") and not (target.has_method("is_boss") and target.is_boss()):
			target.push_from(target.position - away, to.distance_to(target.position))
		if blocked:
			player._open_target(target)
	_slide_self(-aim, float(skill["jump"]), float(skill["jump_time"]), 22.0)


func _set_mark(skill: Dictionary, aim: Vector2) -> void:
	var player := me
	var best: Object = null
	var score := INF
	for target: Object in player.world.get_living_targets(player):
		var to: Vector2 = target.position - player.position
		var near: bool = _target != Vector2.ZERO and target.position.distance_to(_target) < 60.0
		if to.length() > float(skill["reach"]) + float(target.radius) or (not near and absf(aim.angle_to(to)) > deg_to_rad(float(skill["arc"]) / 2.0)):
			continue
		if target.has_method("aimable") and not target.aimable():
			continue
		if target is PlayerSim and not target.class_kit.aimable():
			continue
		var value: float = absf(aim.angle_to(to)) * 200.0 + to.length() * 0.2 - (500.0 if near else 0.0)
		if value < score:
			score = value
			best = target
	if best == null:
		# Sin presa: no se gasta.
		player.cooldowns.erase("arc_mark")
		player._gain_resource(float(skill["cost"]))
		player.skill_denied.emit("S2", "target")
		return
	mark = best
	mark_left = float(skill["seconds"])
	mark_stacks = 0


func _set_trap(skill: Dictionary, aim: Vector2) -> void:
	var at := _point(aim, float(skill["reach"]))
	at = safe_spot(at)
	_next += 1
	traps.append({"id": _next, "at": at, "arm": float(skill["arm"]), "life": float(skill["seconds"]), "radius": float(skill["radius"])})
	while traps.size() > int(skill["max_traps"]):
		traps.pop_front()


func _step_traps(delta: float) -> void:
	var player := me
	var gone: Array = []
	for trap: Dictionary in traps:
		trap["life"] = float(trap["life"]) - delta
		if float(trap["arm"]) > 0.0:
			trap["arm"] = float(trap["arm"]) - delta
		elif _spring(trap):
			gone.append(trap)
			continue
		if float(trap["life"]) <= 0.0:
			gone.append(trap)
	for trap: Dictionary in gone:
		traps.erase(trap)
		if float(trap["life"]) > 0.0:
			_ended.append({"id": -int(trap["id"]), "position": [trap["at"].x, trap["at"].y], "z": player.world.floor_height(trap["at"]),
					"surface": "trap", "direction": [0.0, 1.0], "visual": "arc_snare", "tick": player.tick})


## true si alguien lo pisa y queda abierto. A quien no se puede abrir ahora, el cepo lo espera.
func _spring(trap: Dictionary) -> bool:
	var player := me
	var at: Vector2 = trap["at"]
	var floor_at: float = player.world.floor_height(at)
	for target: Object in player.world.get_living_targets(player):
		var height: Variant = target.get("z")
		if target.position.distance_to(at) > float(trap["radius"]) + float(target.radius) \
				or absf((float(height) if height != null else 0.0) - floor_at) > 12.0 or target.get("opening") == null:
			continue
		var before: float = target.opening.left
		player._open_target(target)
		if target.opening.left > before:
			return true
	return false


func _step_rains(delta: float) -> void:
	var player := me
	for rain: Dictionary in rains:
		rain["t"] = float(rain["t"]) + delta
		var skill: Dictionary = rain["skill"]
		while int(rain["done"]) < int(skill["hits"]) and float(rain["t"]) >= float(skill["delay"]) + float(skill["interval"]) * int(rain["done"]):
			rain["done"] = int(rain["done"]) + 1
			for target: Object in player.world.get_living_targets(player):
				var height: Variant = target.get("z")
				if target.position.distance_to(rain["at"]) > float(skill["radius"]) + float(target.radius) \
						or absf((float(height) if height != null else 0.0) - float(rain["z"])) > PlayerSim.MELEE_REACH_Z:
					continue
				var hit := skill.duplicate(true)
				hit["from"] = rain["at"]
				player._apply_skill_hit(target, hit, float(skill["damage_mult"]), rain["tracker"])
	rains = rains.filter(func(r: Dictionary) -> bool: return int(r["done"]) < int(r["skill"]["hits"]))


func view(out: Dictionary) -> void:
	var player := me
	var skill := player.current_skill
	var drawing: bool = player.state == PlayerSim.AttackState.WINDUP and skill.get("id", "") == DRAW and not player._released
	var window := _window()
	var kit: Dictionary = out["kit"]
	kit["drawing"] = drawing
	kit["held"] = _held_seconds() if drawing else 0.0
	kit["window"] = window
	kit["grade"] = grade
	kit["winded"] = winded
	kit["refunds"] = refunds
	kit["buff"] = 2 if ready_draw > 0.0 else (1 if half_draw > 0.0 else 0)
	kit["gliding"] = not glide.is_empty()
	kit["mark"] = {} if mark == null else {"position": [mark.position.x, mark.position.y], "stacks": mark_stacks, "left": mark_left,
			"hits": int(_cfg()["mark"]["hits"])}
	kit["traps"] = traps.map(func(t: Dictionary) -> Dictionary: return {"id": t["id"], "position": [t["at"].x, t["at"].y],
			"z": player.world.floor_height(t["at"]), "armed": float(t["arm"]) <= 0.0, "radius": t["radius"]})
	kit["rains"] = rains.map(func(r: Dictionary) -> Dictionary: return {"id": r["id"], "position": [r["at"].x, r["at"].y], "z": r["z"],
			"radius": r["skill"]["radius"], "t": r["t"], "delay": r["skill"]["delay"], "done": r["done"]})
	kit["ended"] = _ended.duplicate()
