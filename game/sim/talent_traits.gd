class_name TalentTraits
extends RefCounted
## Lo que hacen en combate los talentos de los niveles 2 y 4 (data/traits.json). PlayerSim avisa de lo que pasa con
## `fire` y aquí se decide si salta. Simulación pura y determinista; en la arena no cuentan. El daño propio de un
## talento no vuelve a disparar talentos.

var _me: WeakRef
var me: PlayerSim:
	get:
		return _me.get_ref() as PlayerSim

var _ready_at := {}  # id -> tick a partir del que puede volver a saltar
var _count := {}     # id -> golpes contados (filtro `every`)
var _empower := 0.0
var _empower_until := 0
var _mark: WeakRef = null
var _mark_bonus := 0.0
var _mark_until := 0


func _init(player: PlayerSim) -> void:
	_me = weakref(player)


func reset() -> void:
	_ready_at = {}
	_count = {}
	_empower_until = 0
	_mark = null


## Cuánto más pega el golpe que va contra `target`; gasta lo que hubiera guardado.
func damage_mult(target: Object) -> float:
	var mult := 1.0
	if me.tick < _empower_until:
		mult += _empower
		_empower_until = 0
	if _mark != null and me.tick < _mark_until and _mark.get_ref() == target:
		mult += _mark_bonus
		_mark = null
	return mult


## `what`: guard, hit, kill, dodge, evade o hurt. `context`: target, skill, behind, from.
func fire(what: String, context := {}) -> void:
	if me.rule_mode != "pve" or me.world == null or not me.alive:
		return
	for id: String in me.talents:
		var trait_data := TalentCatalog.trait_of(id)
		if trait_data.get("on", "") == what and _passes(id, trait_data, context):
			_ready_at[id] = me.tick + int(float(trait_data.get("cooldown", 0.0)) * 60.0)
			_do(trait_data, context)


func _passes(id: String, data: Dictionary, context: Dictionary) -> bool:
	if me.tick < int(_ready_at.get(id, 0)):
		return false
	var skill: Dictionary = context.get("skill", {})
	if data.has("skill") and not String(skill.get("id", "")) in data["skill"]:
		return false
	if data.has("combo") and int(skill.get("combo_step", 0)) != int(data["combo"]):
		return false
	if data.has("grade") and String(skill.get("grade", "")) != String(data["grade"]):
		return false
	if data.get("behind", false) and not context.get("behind", false):
		return false
	if data.has("below") and me.health > me.max_health * float(data["below"]):
		return false
	var target: Object = context.get("target")
	if data.has("near") and (target == null or me.position.distance_to(target.position) > float(data["near"])):
		return false
	if data.has("every"):
		_count[id] = int(_count.get(id, 0)) + 1
		return int(_count[id]) % int(data["every"]) == 0
	return true


func _do(data: Dictionary, context: Dictionary) -> void:
	var target: Object = context.get("target")
	var seconds := float(data.get("duration", 0.0))
	match String(data["do"]):
		"wave":
			var at := me.position
			if data["at"] == "target":
				at = target.position
			elif data["at"] == "from":
				at = context["from"]
			var radius := float(data["radius"])
			var caught: Array = me.world.get_living_targets(me).filter(func(t: Object) -> bool:
				return t != (target if data["at"] == "target" else null) and t.position.distance_to(at) <= radius + float(t.radius))
			# A quemarropa o al salir de la voltereta, sin nadie cerca no se gasta ni se dibuja nada.
			if caught.is_empty() and data["at"] != "from":
				return
			for other: Object in caught:
				_hurt(other, float(data.get("damage", 0.0)))
				if data.has("push") and other.alive and other.has_method("push_from"):
					other.push_from(at, float(data["push"]))
				if data.has("slow") and other.alive:
					other.apply_status("slow", seconds, float(data["slow"]), at)
			_show(data, "wave", at, at, radius)
		"jump":
			var next := _nearest(target.position, float(data["radius"]), target)
			if next != null:
				_show(data, "jump", target.position, next.position, 0.0)
				_hurt(next, float(data["damage"]))
		"mark":
			var next := _nearest(target.position, float(data["radius"]), target)
			if next != null:
				_mark = weakref(next)
				_mark_bonus = float(data["bonus"])
				_mark_until = me.tick + int(seconds * 60.0)
				_show(data, "mark", target.position, next.position, float(next.radius))
		"heal":
			me.health = minf(me.max_health, me.health + me.max_health * float(data["heal"]))
			me.health_changed.emit(me.health, me.max_health)
			me._gain_resource(float(data.get("resource", 0.0)))
			_show(data, "heal", me.position, me.position, 30.0)
		"shield":
			me.statuses.apply("shield", seconds, me.max_health * float(data["shield"]))
			_show(data, "shield", me.position, me.position, 34.0)
		"empower":
			_empower = float(data["bonus"])
			_empower_until = me.tick + int(seconds * 60.0)
			_show(data, "empower", me.position, me.position, 26.0)
		"slow", "bleed":
			if target != null and target.alive and target.has_method("apply_status"):
				var slow: bool = data["do"] == "slow"
				target.apply_status("slow" if slow else "poison", seconds, float(data["slow" if slow else "dps"]), me.position)
				_show(data, String(data["do"]), target.position, target.position, float(target.radius) + 8.0)


func _nearest(at: Vector2, radius: float, skip: Object) -> Object:
	var best: Object = null
	var near := radius
	for other: Object in me.world.get_living_targets(me):
		if other != skip and other.position.distance_to(at) <= near:
			near = other.position.distance_to(at)
			best = other
	return best


## Daño de un talento: `mult` veces una tirada del arma (o del hechizo).
func _hurt(target: Object, mult: float) -> void:
	if mult <= 0.0 or not target.alive:
		return
	var magic := me.class_id == "mage"
	var roll: float = me.stats.roll_spell_damage(me._rng) if magic else me.stats.roll_weapon_damage(me._rng)
	var dealt: float = target.take_damage(roll * mult * me._talent_damage_mult(target))
	if dealt <= 0.0:
		return
	var height: Variant = target.get("z")
	me.attack_hit.emit({"id": "talent", "slot": "S", "kind": "skill", "ramp": "gold"}, target, dealt, false, target.position)
	if not target.alive and target.has_method("xp_reward"):
		me.grant_kill_xp(target)
		me._talent_on_kill()


func _show(data: Dictionary, kind: String, from: Vector2, to: Vector2, radius: float) -> void:
	me.trait_fired.emit({"kind": kind, "name": String(data["name"]), "from": [from.x, from.y], "to": [to.x, to.y], "radius": radius,
			"duration": float(data.get("duration", 0.0))})
