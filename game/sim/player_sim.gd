## PlayerSim — simulación determinista del Warrior (primer corte).
##
## Solo cambia dentro de step(), que llama CombatWorld una vez por tick fijo.
## La presentación lee sus campos y escucha sus señales; nunca escribe estado.
##
## Implementado: skills por datos (M1, M2 y S1-S5 desde SkillCatalog, con coste de
## Rage, cooldown y formas cone/line/circle), esquiva con i-frames, Rage,
## Vengeful Fury, M1 con cargas y M2 que se carga manteniendo el boton (estilo
## Drakantos), Ultimate Charge (sube al conectar golpes; War God's Descent la
## gasta entera), Special Iron Counter (postura que bloquea y contraataca),
## niveles con XP y skills que se desbloquean por nivel, loadout equipable,
## muerte y reset. El Skill Book completo vive en WarriorKit.
class_name PlayerSim
extends RefCounted

signal health_changed(current: float, maximum: float)
signal resource_changed(current: float, maximum: float)
signal attack_started(skill: Dictionary, direction: Vector2)
signal attack_hit(skill: Dictionary, target: Object, damage: float, critical: bool, hit_position: Vector2)
signal attack_finished(skill: Dictionary)
signal damage_taken(amount: float, source_position: Vector2, is_dot: bool)
signal died()
signal vengeful_changed(active: bool, seconds_left: float)
signal attack_state_changed(state: int)
signal dodge_started(direction: Vector2)
signal dodge_ended()
signal attack_evaded(source_position: Vector2)
signal skill_denied(slot: String, reason: String)
signal ultimate_changed(current: float, maximum: float)
signal ultimate_ready()
signal attack_blocked(source_position: Vector2)
signal xp_gained(amount: int, source_position: Vector2)
signal item_gained(item: Dictionary)
signal bag_full(item: Dictionary)
signal inventory_changed()
signal sneak_changed(active: bool)
## Una pasiva de objeto unico se activo (id de la pasiva).
signal passive_triggered(id: String)
signal gold_changed(total: int)
signal appearance_changed()
signal materials_changed()
signal material_gained(id: String, amount: int)
signal xp_changed(xp: int, to_next: int, level: int)
signal talents_changed
signal trait_fired(data: Dictionary)  # un talento de combate ha saltado (para dibujarlo)
signal leveled_up(new_level: int, unlocked: Array)
signal loadout_changed()
signal class_changed(class_id: String)
signal buff_changed(active: bool, multiplier: float, seconds_left: float)
signal projectiles_launched(skill: Dictionary, direction: Vector2)
signal status_applied(id: String)
## La animación que toca ahora ("" = se cortó) y en qué segundo empieza.
signal clip_started(clip: String, at: float)
## La postura del contraataque anuló un golpe (la respuesta sale a continuación).
signal attack_countered(source_position: Vector2)
## El rival lo ha abierto.
signal was_opened(seconds: float)

enum AttackState { IDLE, WINDUP, ACTIVE, RECOVERY }

const RADIUS := 14.0
const PX_PER_METER := 40.0
## Ticks por segundo de la simulacion (ver TickManager) para medir el enfriamiento del calor.
const HEAT_TICKS_PER_SECOND := 60.0
## Tope de velocidad de movimiento de arquero y mago durante la fase activa y de recuperacion de sus skills (fraccion de la velocidad normal).
## Radio como blanco (la simulacion pide `target.radius` a todo lo que se puede golpear).
var radius: float = RADIUS
## Hacia donde mira, para el golpe por la espalda de un rival.
var facing: Vector2:
	get:
		return aim_dir
## Combate rapido (27 dic 2026): 200 px/s (5 m/s), arranque y frenada secos.
static var MOVE_SPEED: float = CombatTuning.value("player", "move_speed")
## Sigilo (mantener la tecla): mas lento, y los enemigos te notan desde mucho mas cerca. Atacar, esquivar o usar una skill lo corta.
const SNEAK_SPEED := 0.55
## Casteo: desde este windup (s) una skill de clase de distancia muestra la barra de casteo.
const CAST_BAR_MIN := 0.1
const SNEAK_NOTICE := 0.45
const ACCELERATION := 2600.0
const FRICTION := 3200.0
static var BASE_HEALTH: float = CombatTuning.value("player", "base_health")
## Regeneracion de vida fuera de combate (fraccion de la vida maxima por segundo). 0 = sin
## regeneracion; la fija el laboratorio de campana para medir el efecto.
## Regeneracion natural de vida: 0 a proposito. La vida solo se recupera descansando en la aldea/taberna, con comida (estado fed/mend),
## pociones o fogatas.
static var regen_per_second: float = 0.0
## Segundos sin recibir dano para empezar a regenerar.
const REGEN_DELAY := 5.0
static var HEALTH_PER_STAMINA: float = CombatTuning.value("player", "health_per_stamina")

static var RAGE_DECAY_GRACE: float = CombatTuning.value("player", "rage_decay_grace")
static var RAGE_DECAY_PER_SECOND: float = CombatTuning.value("player", "rage_decay_per_second")
## Cambiar de equipo en un piso exige 4 s sin combatir.
const GEAR_SWAP_QUIET_TICKS := 240
static var RAGE_TAKEN_CAP: float = CombatTuning.value("player", "rage_taken_cap")
static var RAGE_TAKEN_MIN: float = CombatTuning.value("player", "rage_taken_min")

## Parte de la recuperación que hay que cumplir antes de cortarla, y distancia (px) a la que un golpe deja de acercarse.
static var RECOVERY_CUT: float = CombatTuning.value("player", "recovery_cut")
const STRIKE_GAP := 58.0
static var BUFFER_SECONDS: float = CombatTuning.value("player", "buffer_seconds")
const SKILL_SLOTS := ["S1", "S2", "S3", "S4", "S5"]
## Slots que se lanzan al pulsar (M1 se lanza manteniendo el boton).
const EDGE_SLOTS := ["M2", "S1", "S2", "S3", "S4", "S5", "SPECIAL", "ULTIMATE"]
static var CRIT_MULTIPLIER: float = CombatTuning.value("player", "crit_multiplier")

var world: Object = null
var stats: CharacterStats
var resource: ClassResource

var position: Vector2 = Vector2(480, 380)
## Altura sobre el suelo y velocidad vertical (px de simulación).
var z: float = 0.0
var vz: float = 0.0
var _block_queued: bool = false  # pulsado durante un ataque: entra al acabar
const FALL_GRAVITY := 1700.0
## Ajustes del bloqueo en data/rules.json (combat.player), por encima de los de la clase.
static var BLOCK_PARRY_WINDOW: float = CombatTuning.value("player", "block_parry_window")
static var BLOCK_COOLDOWN: float = CombatTuning.value("player", "block_cooldown")
static var BLOCK_WEAK_REDUCTION: float = CombatTuning.value("player", "block_weak_reduction")
static var PARRY_RAGE: float = CombatTuning.value("player", "parry_rage")
## Por encima de esta altura los golpes cuerpo a cuerpo del suelo no alcanzan, ni los del jugador al suelo.
const MELEE_REACH_Z := 36.0
var velocity: Vector2 = Vector2.ZERO
## Evolución de la clase ("" = base): transforma habilidades y defensa por datos (SkillForm, `evolutions` de la clase).
var evolution: String = ""
var drag := DragMark.new()
var opening := Opening.new()
## Cómo se libró del último golpe recibido: "", "block", "parry", "stance" o "evade".
var last_guard: String = ""
var _pending: Array = []    # golpes de este tick, a la espera de que se muevan todos
var _clip: String = ""      # animación en curso y su segundo: de ella sale el avance
var _clip_time: float = 0.0
var _released: bool = false # el golpe cargado ya se soltó
var _touched: bool = false  # el golpe en curso ha dado en alguien: su recuperación se puede cortar
var move_input: Vector2 = Vector2.ZERO
var sneaking: bool = false
## Objetos unicos: dano recibido en este piso, golpes seguidos sin recibir dano, pasivas ya usadas en el piso y su enfriamiento.
var damage_taken_floor: float = 0.0
var marked_until: int = 0
var _hit_streak: int = 0
var _passives_used: Dictionary = {}
var _passive_ready: Dictionary = {}
var _stealthy_opener: bool = false
var aim_dir: Vector2 = Vector2.RIGHT

## Nivel y XP dentro del nivel. Las skills se desbloquean por nivel (unlock_level).
var level: int = 1
## Tope de nivel por progreso en la torre (lo pone la sesion: el piso mas alto desbloqueado). 0 = sin tope.
var level_cap: int = 0
var xp: int = 0

var max_health: float = 1.0
var health: float = 1.0
var alive: bool = true

var state: int = AttackState.IDLE
var state_time: float = 0.0
var current_skill: Dictionary = {}
var attack_aim: Vector2 = Vector2.RIGHT
## id de skill -> segundos restantes. El cooldown sigue a la skill, no al slot:
## cambiar el loadout no lo reinicia.
var cooldowns: Dictionary = {}
## slot -> skill (copia del catalogo). Se cambia con set_loadout() en zona segura.
var loadout: Dictionary = {}
var buffered_slot: String = ""
var buffer_timer: float = 0.0

## Ultimate Charge 0..ULTIMATE_CHARGE_MAX. Sube al conectar golpes.
var ultimate_charge: float = 0.0
## Segundos que lleva cargandose el ataque actual con `hold` (M2).
var hold_time: float = 0.0
## Calor de los basicos con `heat` (el Rayo del mago): lanzamientos seguidos; cada uno alarga el windup del siguiente.
var heat_stacks: int = 0
var _heat_last_tick: int = -100000
## slot -> cargas actuales (decimal: se recargan de forma continua). Solo slots
## cuya skill declara `charges` (M1).
var charges: Dictionary = {}
## Punto de aterrizaje de las skills con anchor aim_leap (y origen del salto).
var attack_point: Vector2 = Vector2.ZERO

var dodging: bool = false
var dodge_time: float = 0.0
## Enemigos ya golpeados por la carga actual.
var _dodge_hit: Dictionary = {}
var dodge_dir: Vector2 = Vector2.DOWN
var cooldown_dodge: float = 0.0
var dodge_buffer_timer: float = 0.0

var vengeful_active: bool = false
var vengeful_until_tick: int = 0

var tick: int = 0
var last_combat_tick: int = 0
## Recurso y carga de ultimate ganados en el lanzamiento actual (para respetar el
## tope por lanzamiento de resource_cap y ult_cap).
var _swing_tracker: Dictionary = {"resource": 0.0, "ult": 0.0}

## Clase jugada y su definicion (data/classes). El nivel, la XP y el loadout se
## guardan por clase en `progress` al cambiar de clase.
var class_id: String = "warrior"
var class_def: Dictionary = {}
## Reglas propias de la clase (ver ClassKit).
var class_kit: ClassKit
var resource_kind: String = "rage"
var progress: Dictionary = {}
## Mochila compartida por todas las clases (items concretos, ver ItemGen).
var bag: Array = []
## Equipo de la clase activa: ranura -> item. Cada clase guarda el suyo.
var equipment: Dictionary = {}
## Oro compartido por todas las clases.
var gold: int = 0
## Personaje: nombre, aspecto (cuerpo, piel, pelo...) elegido al crearlo y si ya se creo.
var character_name: String = "Despierto"
## Heroe rival de un piso (RivalDirector): id del rival ("" = jugador normal) y ajuste de vida y dano sobre sus stats de PvE.
var rival_id: String = ""
var tuning_override: Dictionary = {}
var appearance: Dictionary = {}
var character_created: bool = false
## Materiales (id -> cantidad), compartidos por las clases. No ocupan mochila.
var materials: Dictionary = {}
## En zona segura (ciudad, patio) se puede cambiar de clase y de loadout; en un
## piso de la torre no. Lo fija la sesion; los mundos de test son seguros.
var safe_zone: bool = true

## Mejora del siguiente ataque (Special de Mage/Archer, evasion del Rogue).
## Estados alterados activos (stun, slow, veneno).
var statuses: StatusSet = StatusSet.new()

var empower_mult: float = 1.0
var empower_until_tick: int = 0
var _strike_index: int = 0
var _attack_damage_mult: float = 1.0

var _m1_held: bool = false
## Clic derecho: tiempo mantenido (toque = basico, mantener = golpe cargado) y pulso de M1 tras un toque.
static var BASIC_HOLD: float = CombatTuning.value("player", "basic_hold")
var _basic_time: float = 0.0
var _heavy_held: bool = false
var _heavy_fired: bool = false
var _raise_time: float = -1.0  # segundos con el arma alzada antes de saber si es toque o carga
## Combo del basico (pasos) y ultimo tick en que se uso.
var _combo_index: int = 0
var _combo_tick: int = -100000
## Bloqueo (movilidad del guerrero): activo mientras se mantiene Espacio.
var blocking: bool = false
var block_time: float = 0.0
## Solo los tests de mecanicas (LegacyKit) equipan el Counterstrike del guerrero en el hueco Especial de antes.
static var allow_legacy_special: bool = false
signal block_started()
signal stealth_broken()
## Sigilo: bonus del primer golpe al salir de Stealth, golpes envenenados pendientes, golpes que aun aguanta Vanish y critico asegurado.
var _opening_bonus: float = 0.0
var venom_hits: int = 0
var vanish_hits_left: int = 0
var _force_crit: bool = false
signal block_ended()
signal attack_parried(source_position: Vector2)
## Huecos de la clase que se desbloquean por nivel (solo clases con `slot_gates`).
const SLOT_UNLOCK := {"S1": 1, "S2": 1, "S3": 2, "ULTIMATE": 6}
var _stance_spent: bool = false
var _slot_prev: Dictionary = {}
var _actions: Dictionary = {}
var _range_mult: float = 1.0
var _dodge_prev: bool = false
var _rng: RandomNumberGenerator


func _init(p_world: Object = null, p_class_id: String = "warrior") -> void:
	world = p_world
	_rng = _make_rng()
	statuses.applied.connect(func(id: String) -> void: status_applied.emit(id))
	_set_class_data(p_class_id if ClassCatalog.has_class(p_class_id) else "warrior")
	_build_stats()
	resource = ClassCatalog.create_resource(class_id)
	_auto_equip(_ids_unlocked_between(0, level))
	reset(position)


func _set_class_data(new_class_id: String) -> void:
	class_id = new_class_id
	class_def = ClassCatalog.class_def(class_id)
	resource_kind = String(class_def["resource"]["kind"])
	if class_kit != null:
		class_kit.reset()  # lo que dejó en el suelo se va con ella
	class_kit = ClassKit.create(self)


## Elige una variante por hueco ({"S1": id, ...}); lo que falte o no valga se queda con la de siempre.
func choose_kit(kit: Dictionary) -> void:
	var chosen: Dictionary = (class_def["default_loadout"] as Dictionary).duplicate()
	var variants: Dictionary = class_def.get("variants", {})
	for slot: String in variants:
		if kit.get(slot) is String and (variants[slot] as Array).has(kit[slot]):
			chosen[slot] = kit[slot]
	set_loadout(chosen)


## Equipa skills por slot ({"M1": id, "M2": id, "S1": id, ...} ) sustituyendo el
## loadout actual. Ignora ids desconocidos, no implementados, bloqueados por nivel
## o que no caben en el slot.
func set_loadout(new_loadout: Dictionary) -> void:
	loadout = {}
	charges = {}
	for slot: String in new_loadout:
		var id := StringName(String(new_loadout[slot]))
		if not _equip_reason(slot, id).is_empty():
			continue
		_equip_internal(slot, SkillCatalog.skill(id))
	loadout_changed.emit()


func _equip_internal(slot: String, source: Dictionary) -> void:
	var skill := SkillForm.resolve(source, evolution)
	skill["slot"] = slot
	if orb_sockets.has(slot):
		# Un orbe engastado sigue a su hueco mientras la skill nueva lo admita; si no, vuelve a la bolsa de orbes.
		if rule_mode == "pve" and OrbCatalog.fit_reason(String(orb_sockets[slot]), skill).is_empty():
			skill = OrbCatalog.apply(skill, String(orb_sockets[slot]))
			skill["slot"] = slot
		elif rule_mode == "pve":
			_return_orb(slot)
	loadout[slot] = skill
	if skill.has("charges"):
		charges[slot] = float(skill["charges"]["max"])


## "" si `id` se puede equipar en `slot`; si no, el motivo: "slot", "unknown",
## "not_implemented", "locked" (nivel insuficiente), "wrong_class" o "wrong_slot".
func _equip_reason(slot: String, id: StringName) -> String:
	if slot != "M1" and slot != "M2" and slot != "SPECIAL" and slot != "ULTIMATE" and not SKILL_SLOTS.has(slot):
		return "slot"
	var skill: Dictionary = SkillCatalog.skill(id)
	if skill.is_empty():
		return "unknown"
	if String(skill.get("class", "")) != class_id:
		return "wrong_class"
	if skill.has("subclass") and String(skill["subclass"]) != subclass:
		return "wrong_subclass"
	if not bool(skill.get("implemented", false)):
		return "not_implemented"
	if bool(skill.get("world", false)) and not learned_skills.has(String(id)):
		return "not_learned"
	if int(skill["unlock_level"]) > level:
		return "locked"
	if bool(class_def.get("slot_gates", false)) and SLOT_UNLOCK.has(slot) and level < int(SLOT_UNLOCK[slot]):
		return "slot_locked"
	if not slot_accepts(slot, skill):
		return "wrong_slot"
	return ""


## Un slot S1-S5 acepta skills genericas ("S"); los demas, solo la suya.
func slot_accepts(slot: String, skill: Dictionary) -> bool:
	var skill_slot := String(skill.get("slot", ""))
	if SKILL_SLOTS.has(slot):
		return skill_slot == "S"
	if slot == "SPECIAL" and bool(skill.get("legacy_special", false)) and allow_legacy_special:
		return true
	return skill_slot == slot


## Skills "de mundo" aprendidas (libros, jefes, maestros): no vienen con la clase; se guardan.
var learned_skills: Array = []

## Orbes de habilidad (data/orbs.json, docs/ORBES.md): `orbs_owned` = {orbe: cantidad} sin engastar; `orb_sockets` = {hueco: orbe}
## de la clase actual (se guardan en el progreso de cada clase). Solo cuentan en la aventura (no en PvP normalizado).
var orbs_owned: Dictionary = {}
var orb_sockets: Dictionary = {}
signal orb_obtained(orb_id: String)
## Talentos (por clase): {id_de_talento: rango}, subclase elegida ("" = ninguna) y bonos ya sumados.
var talents: Dictionary = {}
var subclass: String = ""
var _talent_bonus: Dictionary = {}
var traits := TalentTraits.new(self)
## Curacion al golpear de la subclase (Berserker): ventana de 1 s con tope.
var _heal_window_tick: int = 0
var _heal_window_total: float = 0.0

## Consumibles (pociones y comida) por id; no ocupan la mochila. Enfriamiento compartido de pociones.
var consumables: Dictionary = {}
## Enfriamiento restante (s) de cada categoria de pocion: health, resource, elixir, flask y kit (data/consumables.json > cooldowns).
var potion_cooldowns: Dictionary = {}
## Enfriamiento de las pociones de vida (alias de potion_cooldowns["health"]).
var potion_cooldown_left: float:
	get:
		return float(potion_cooldowns.get("health", 0.0))
	set(value):
		potion_cooldowns["health"] = value
## Maestria de oficio por estacion (blacksmith, tailor, carpenter, alchemist...) de 1 a 100 y recetas aprendidas (las de `learn: default` se conocen siempre).
var crafting_skill: Dictionary = {}
var known_recipes: Array = []
## Fabricaciones en curso: [{id, recipe_id, station, tier, started, ready (reloj del sistema), skill_up, difficulty, product}] (ver Crafting.enqueue).
var craft_queue: Array = []
var craft_serial: int = 0
signal recipe_learned(recipe_id: String)


func skill_of(station: String) -> int:
	return int(crafting_skill.get(station, 1))


func add_skill(station: String, amount: int = 1) -> void:
	crafting_skill[station] = mini(skill_of(station) + amount, RecipeCatalog.MAX_SKILL)


func knows_recipe(recipe_id: String) -> bool:
	if known_recipes.has(recipe_id):
		return true
	return String(RecipeCatalog.recipe(recipe_id).get("learn", "default")) == "default"


func learn_recipe(recipe_id: String) -> bool:
	if RecipeCatalog.recipe(recipe_id).is_empty() or knows_recipe(recipe_id):
		return false
	known_recipes.append(recipe_id)
	recipe_learned.emit(recipe_id)
	return true


## Cargas del frasco de vida (se rellenan en hogueras, taberna, ciudad y patio; ver data/consumables.json).
var flask_charges: int = ConsumableCatalog.flask_charges()
signal flask_used
signal consumable_used(id: String)
## Una tecla rapida no pudo usar el consumible (motivo: cooldown, full, wrong_class, no_floor, enemies_near, too_close...).
signal consumable_failed(reason: String)
## Encargos del Gremio aceptados, contador del tablon y total cobrados.
var bounties: Array = []
var bounty_serial: int = 0
var bounties_done: int = 0
## Alijo del banco (items guardados en la ciudad).
var bank: Array = []
const BANK_SIZE := 30


func consumable_count(id: String) -> int:
	return int(consumables.get(id, 0))


## Anade `count` unidades (hasta el tope de pila); devuelve cuantas entraron.
func add_consumable(id: String, count: int = 1) -> int:
	if not ConsumableCatalog.has(id) or count <= 0:
		return 0
	var room := ConsumableCatalog.stack_limit(id) - consumable_count(id)
	var added := mini(count, maxi(room, 0))
	if added > 0:
		consumables[id] = consumable_count(id) + added
		inventory_changed.emit()
	return added


## La skill de mundo de la clase que aun no se conoce y es mas facil (menor nivel); &"" si ya las conoce todas.
func _next_world_skill() -> StringName:
	var best: StringName = &""
	var best_level := 1000
	for id: StringName in SkillCatalog.ids_for_class(class_id):
		var skill: Dictionary = SkillCatalog.skill(id)
		if bool(skill.get("world", false)) and bool(skill.get("implemented", false)) and not learned_skills.has(String(id)) and int(skill["unlock_level"]) < best_level:
			best = id
			best_level = int(skill["unlock_level"])
	return best


## Usa un consumible: "" si se uso o el motivo ("none", "dead", "cooldown", "full").
func use_consumable(id: String) -> String:
	if not alive:
		return "dead"
	if not rule("allow_consumables"):
		return "rules"
	if consumable_count(id) <= 0 or not ConsumableCatalog.has(id):
		return "none"
	var spec: Dictionary = ConsumableCatalog.item(id)
	var effect: Dictionary = spec["effect"]
	if String(spec["kind"]) == "book":
		var target := String(effect.get("learn", "world_skill"))
		var next: StringName = _next_world_skill() if target == "world_skill" else StringName(target)
		if next == &"":
			return "known"
		var skill: Dictionary = SkillCatalog.skill(next)
		if not skill.is_empty() and String(skill.get("class", "")) != class_id:
			return "wrong_class"
		if not learn_skill(next):
			return "known"
	elif String(spec["kind"]) == "recipe":
		if not learn_recipe(String(effect.get("learn", ""))):
			return "known"
	elif String(spec["kind"]) == "kit":
		var reason := _place_campfire()
		if reason != "":
			return reason
	elif String(spec["kind"]) == "potion":
		var group := ConsumableCatalog.group_of(id)
		if not ConsumableCatalog.usable_by(id, class_id):
			return "wrong_class"
		if float(potion_cooldowns.get(group, 0.0)) > 0.0:
			return "cooldown"
		if effect.has("elixir"):
			statuses.apply("elixir_" + String(effect["elixir"]), float(effect["duration"]), float(effect["amount"]))
			_refresh_gear()                                 # el elixir suma atributos: se recalcula
		else:
			var heal := float(effect.get("heal", 0.0)) + float(effect.get("heal_pct", 0.0)) * max_health
			var restore := float(effect.get("resource_flat", 0.0)) + float(effect.get("resource_pct", 0.0)) * resource.max_amount
			var can_heal := heal > 0.0 and health < max_health
			var can_restore := restore > 0.0 and resource.get_current() < resource.max_amount
			if effect.has("resource_kind") and String(effect["resource_kind"]) != resource_kind:
				return "wrong_class"
			if not can_heal and not can_restore:
				return "full"
			if can_heal:
				health = minf(max_health, health + heal)
				health_changed.emit(health, max_health)
			if can_restore:
				_gain_resource(restore)
		potion_cooldowns[group] = ConsumableCatalog.cooldown(group)
	else:
		statuses.apply(String(effect["status"]), float(effect["duration"]), float(effect["strength"]))
	consumables[id] = consumable_count(id) - 1
	if consumables[id] <= 0:
		consumables.erase(id)
	inventory_changed.emit()
	consumable_used.emit(id)
	return ""


## Kit de hoguera: la coloca el mundo en tus pies. Devuelve el motivo si no se puede ("" = colocada).
func _place_campfire() -> String:
	return world.place_campfire(position) if world != null else "no_floor"


## Rellena el frasco de vida (hogueras, taberna, ciudad y patio).
func refill_flask() -> void:
	if flask_charges < ConsumableCatalog.flask_charges():
		flask_charges = ConsumableCatalog.flask_charges()
		inventory_changed.emit()


## Bebe una carga del frasco: cura el porcentaje fijo y tiene su propio enfriamiento corto (las cargas son el limite).
func use_flask() -> String:
	if not alive:
		return "dead"
	if not rule("allow_consumables"):
		return "rules"
	if flask_charges <= 0:
		return "none"
	if float(potion_cooldowns.get("flask", 0.0)) > 0.0:
		return "cooldown"
	if health >= max_health:
		return "full"
	health = minf(max_health, health + ConsumableCatalog.flask_heal_pct() * max_health)
	health_changed.emit(health, max_health)
	flask_charges -= 1
	potion_cooldowns["flask"] = ConsumableCatalog.cooldown("flask")
	inventory_changed.emit()
	flask_used.emit()
	return ""


## Tecla rapida: usa el mejor consumible de `quick` ("health" | "resource") que tengas. La vida usa antes el frasco.
func use_quick(quick: String) -> String:
	if quick == "health" and flask_charges > 0:
		var result := use_flask()
		if result != "none":
			return result
	var owned: Array = ConsumableCatalog.quick_ids(quick, class_id).filter(func(i: String) -> bool: return consumable_count(i) > 0)   # de mejor a peor
	if owned.is_empty():
		return "none"
	var pick := String(owned[0])
	if quick == "health":
		# La pocion mas pequena que cubre lo que te falta; si ninguna llega, la mas grande (no se gasta una enorme por un rasguno).
		var missing := max_health - health
		for i: int in range(owned.size() - 1, -1, -1):
			if float(ConsumableCatalog.item(String(owned[i]))["effect"].get("heal", 0.0)) >= missing:
				pick = String(owned[i])
				break
	return use_consumable(pick)


## Aprende una skill de mundo de la clase actual. false si no existe, no es de mundo o ya la tiene.
func learn_skill(id: StringName) -> bool:
	if not rule("allow_world_skills"):
		return false
	var skill: Dictionary = SkillCatalog.skill(id)
	if skill.is_empty() or String(skill.get("class", "")) != class_id or not bool(skill.get("world", false)) or learned_skills.has(String(id)):
		return false
	learned_skills.append(String(id))
	if level >= int(skill["unlock_level"]):
		_auto_equip([id])
	loadout_changed.emit()
	return true


## El loadout solo se edita en reposo (zona segura / entre combates).
func can_edit_loadout() -> bool:
	return alive and state == AttackState.IDLE and not dodging and safe_zone


## El equipo se cambia en reposo y tambien dentro de los pisos, si llevas unos segundos sin combatir.
func can_change_gear() -> bool:
	return alive and state == AttackState.IDLE and not dodging and not blocking and (safe_zone or tick - last_combat_tick > GEAR_SWAP_QUIET_TICKS)


## Por que no se puede cambiar de equipo ahora (texto para el jugador); "" si se puede.
func gear_block_reason() -> String:
	if can_change_gear():
		return ""
	if not alive:
		return "Estas muerto."
	if blocking:
		return "Estas bloqueando: suelta el bloqueo."
	if state != AttackState.IDLE or dodging:
		return "Termina la accion en curso."
	var left := float(GEAR_SWAP_QUIET_TICKS - (tick - last_combat_tick)) / 60.0
	return "Acabas de pelear o recibir dano: espera %.0f s." % maxf(left, 1.0)


## Equipa `id` en `slot`. Devuelve "" si salio bien o el motivo del rechazo (los
## de _equip_reason, mas "busy" si no se puede editar ahora). Si la skill ya
## estaba en otro slot, se mueve.
func equip(slot: String, id: StringName) -> String:
	if not can_edit_loadout():
		return "busy"
	var reason := _equip_reason(slot, id)
	if not reason.is_empty():
		return reason
	for other: String in loadout.keys():
		if StringName(String((loadout[other] as Dictionary)["id"])) == id:
			_return_orb(other)
			loadout.erase(other)
			charges.erase(other)
	_equip_internal(slot, SkillCatalog.skill(id))
	loadout_changed.emit()
	return ""


## Vacia un slot S1-S5, SPECIAL o ULTIMATE (M1 y M2 no se vacian).
func unequip(slot: String) -> bool:
	if not can_edit_loadout() or not loadout.has(slot):
		return false
	if slot == "M1" or slot == "M2":
		return false
	_return_orb(slot)
	loadout.erase(slot)
	loadout_changed.emit()
	return true


# --- Orbes de habilidad -------------------------------------------------------------


func orb_count(orb_id: String) -> int:
	return int(orbs_owned.get(orb_id, 0))


func orbs_total() -> int:
	var total := 0
	for id: String in orbs_owned:
		total += int(orbs_owned[id])
	return total


## Anade un orbe a la bolsa de orbes. false si no existe.
func give_orb(orb_id: String, amount: int = 1) -> bool:
	if not OrbCatalog.has(orb_id) or amount <= 0:
		return false
	orbs_owned[orb_id] = orb_count(orb_id) + amount
	inventory_changed.emit()
	return true


## Compra un orbe al precio del dato: "" si va bien; si no, el motivo ("unknown", "gold").
func buy_orb(orb_id: String) -> String:
	if not OrbCatalog.has(orb_id):
		return "unknown"
	var price := OrbCatalog.price(orb_id)
	if gold < price:
		return "gold"
	if orb_count(orb_id) >= OrbCatalog.stack_limit():
		return "full"
	spend_gold(price)
	give_orb(orb_id)
	return ""


## "" si `orb_id` se puede engastar en `slot`; si no: "busy", "unknown", "none" (no lo tienes), "slot", "empty" o el motivo de ajuste
## de OrbCatalog ("shape", "damage", "projectile", "cost", "forbid").
func orb_reason(slot: String, orb_id: String) -> String:
	if rule_mode != "pve" or not can_edit_loadout():
		return "busy"
	if not OrbCatalog.has(orb_id):
		return "unknown"
	if orb_count(orb_id) <= 0 and String(orb_sockets.get(slot, "")) != orb_id:
		return "none"
	if not OrbCatalog.slots().has(slot):
		return "slot"
	if not loadout.has(slot):
		return "empty"
	return OrbCatalog.fit_reason(orb_id, SkillCatalog.skill(StringName(String((loadout[slot] as Dictionary)["id"]))))


## Engasta un orbe en un hueco (si ya habia otro, vuelve a la bolsa). "" si va bien; si no, el motivo de `orb_reason`.
func socket_orb(slot: String, orb_id: String) -> String:
	var reason := orb_reason(slot, orb_id)
	if not reason.is_empty():
		return reason
	if String(orb_sockets.get(slot, "")) == orb_id:
		return ""
	_return_orb(slot)
	orbs_owned[orb_id] = orb_count(orb_id) - 1
	if orbs_owned[orb_id] <= 0:
		orbs_owned.erase(orb_id)
	orb_sockets[slot] = orb_id
	var base := SkillCatalog.skill(StringName(String((loadout[slot] as Dictionary)["id"])))
	_equip_internal(slot, base)
	loadout_changed.emit()
	inventory_changed.emit()
	return ""


## Saca el orbe de un hueco y lo devuelve a la bolsa. false si no habia.
func unsocket_orb(slot: String) -> bool:
	if not orb_sockets.has(slot) or not can_edit_loadout():
		return false
	_return_orb(slot)
	if loadout.has(slot):
		_equip_internal(slot, SkillCatalog.skill(StringName(String((loadout[slot] as Dictionary)["id"]))))
	loadout_changed.emit()
	inventory_changed.emit()
	return true


func _return_orb(slot: String) -> void:
	if not orb_sockets.has(slot):
		return
	var id := String(orb_sockets[slot])
	orb_sockets.erase(slot)
	if OrbCatalog.has(id):
		orbs_owned[id] = orb_count(id) + 1


## Sorteo del botin de un jefe (determinista con el RNG del jugador).
func _orb_drop_on_kill(enemy: Object) -> void:
	if rule_mode != "pve" or not (enemy.has_method("is_boss") and enemy.is_boss()):
		return
	var id := OrbCatalog.boss_drop(_rng)
	if id != "" and give_orb(id):
		orb_obtained.emit(id)


func is_unlocked(id: StringName) -> bool:
	var skill: Dictionary = SkillCatalog.skill(id)
	return not skill.is_empty() and int(skill["unlock_level"]) <= level


# --- Niveles y XP -----------------------------------------------------------


func xp_to_next() -> int:
	return Progression.xp_to_next(level)


## Racha de bajas: cada baja dentro de la ventana y sin recibir dano suma un paso de XP extra (data/progression.json).
var kill_streak: int = 0
var streak_left: float = 0.0


func streak_multiplier() -> float:
	return 1.0 + Progression.streak_step() * float(mini(maxi(kill_streak - 1, 0), Progression.streak_max_steps()))


## XP de una baja: la del enemigo por la racha. Solo cuenta la racha en pisos de la torre.
func grant_kill_xp(enemy: Object) -> void:
	var base := int(enemy.xp_reward())
	if world != null and world.get("layout") != null and (world.get("layout") as FloorLayout).kind == FloorLayout.KIND_FLOOR:
		kill_streak = kill_streak + 1 if streak_left > 0.0 else 1
		streak_left = Progression.streak_window()
		base = int(round(float(base) * streak_multiplier()))
	grant_xp(base, enemy.position)


## XP por un acto u objetivo de un piso: `share` es su parte del total del piso (cuatro actos: 0.25 cada uno; el piso
## de una vez: 1). La llama el piso una sola vez por logro. Con el mismo recorte que las bajas si vas sobrado.
## Devuelve la XP dada. El total por piso está en data/tower.json > completion_xp; pesa más que matar.
func grant_floor_xp(floor_number: int, share: float = 1.0) -> int:
	var over := level - (floor_number + 1)
	var amount := roundi(float(TowerCatalog.completion_xp(floor_number)) * share * clampf(1.0 - 0.4 * float(over), 0.1, 1.0))
	grant_xp(amount, position)
	return amount


## Suma XP (p. ej. al matar un enemigo) y sube de nivel las veces que haga falta.
## Subir de nivel recalcula los stats, cura del todo y equipa las skills que se
## desbloquean en los slots libres.
func grant_xp(amount: int, source_position: Vector2 = Vector2.ZERO) -> void:
	var ceiling := effective_max_level()
	if amount <= 0 or level >= Progression.max_level() or not rule("allow_xp"):
		return
	xp_gained.emit(amount, source_position)
	xp += amount
	var previous := level
	while level < ceiling and xp >= Progression.xp_to_next(level):
		xp -= Progression.xp_to_next(level)
		level += 1
	if level >= ceiling:
		# Tope alcanzado: la barra se queda casi llena y la XP sobrante se convierte en oro ("gloria").
		var kept := mini(xp, maxi(Progression.xp_to_next(level) - 1, 0))
		var surplus := xp - kept
		xp = kept
		if surplus > 0 and Progression.glory_gold_per_xp() > 0.0:
			add_gold(int(floor(float(surplus) * Progression.glory_gold_per_xp())))
	if level != previous:
		_apply_level_change(previous)
	xp_changed.emit(xp, xp_to_next(), level)


## Nivel maximo que se puede alcanzar ahora: el tope del piso (level_cap) si lo hay y, si no, el maximo del juego.
func effective_max_level() -> int:
	return mini(level_cap, Progression.max_level()) if level_cap > 0 else Progression.max_level()


## Fija el nivel (depuracion, tests y reinicio). Con un nivel menor se retiran las
## skills que dejan de estar desbloqueadas.
func set_level(new_level: int) -> void:
	var previous := level
	level = clampi(new_level, 1, Progression.max_level())
	xp = 0
	_apply_level_change(previous)
	xp_changed.emit(xp, xp_to_next(), level)


func reset_progression() -> void:
	set_level(1)


func _apply_level_change(previous: int) -> void:
	_build_stats()
	health = max_health
	var unlocked: Array = []
	if level < previous:
		for slot: String in loadout.keys():
			if int((loadout[slot] as Dictionary)["unlock_level"]) > level:
				loadout.erase(slot)
				charges.erase(slot)
	else:
		unlocked = _ids_unlocked_between(previous, level)
		_auto_equip(unlocked)
	health_changed.emit(health, max_health)
	loadout_changed.emit()
	if level > previous:
		leveled_up.emit(level, unlocked)


## Ids de skills implementadas cuyo nivel de desbloqueo esta en (from, to], por
## orden de nivel.
func _ids_unlocked_between(from_level: int, to_level: int) -> Array:
	var found: Array = []
	for id: StringName in SkillCatalog.ids_for_class(class_id):
		var skill: Dictionary = SkillCatalog.skill(id)
		var unlock_at := int(skill["unlock_level"])
		if bool(skill.get("world", false)) and not learned_skills.has(String(id)):
			continue
		if bool(skill.get("implemented", false)) and unlock_at > from_level and unlock_at <= to_level:
			found.append({"id": id, "level": unlock_at})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["level"]) < int(b["level"]))
	return found.map(func(entry: Dictionary) -> StringName: return entry["id"])


## Pone cada skill recien desbloqueada en su slot preferido (el del default_loadout
## de la clase)
## si esta libre, o en el primer slot libre donde quepa.
func _auto_equip(ids: Array) -> void:
	for id: StringName in ids:
		var skill: Dictionary = SkillCatalog.skill(id)
		var already := false
		for slot: String in loadout:
			if StringName(String((loadout[slot] as Dictionary)["id"])) == id:
				already = true
		if already:
			continue
		var target := ""
		var defaults: Dictionary = class_def["default_loadout"]
		for slot: String in defaults:
			if StringName(String(defaults[slot])) == id and not loadout.has(slot) and slot_accepts(slot, skill):
				target = slot
		if target.is_empty():
			for slot: String in ["M1", "M2", "S1", "S2", "S3", "S4", "S5", "SPECIAL", "ULTIMATE"]:
				if not loadout.has(slot) and slot_accepts(slot, skill):
					target = slot
					break
		if not target.is_empty():
			_equip_internal(target, skill)


func _refill_charges() -> void:
	for slot: String in loadout:
		var skill: Dictionary = loadout[slot]
		if skill.has("charges"):
			charges[slot] = float(skill["charges"]["max"])


## Re-siembra el RNG propio con una sal (CombatWorld.add_opponent): sin ella, el jugador y cada rival
## sacarian la misma racha de criticos en un duelo.
func reseed_rng(salt: int) -> void:
	_rng = _make_rng()
	_rng.seed = int(_rng.seed) + salt * 104729


func _make_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	if world != null and world.get("rng") != null:
		rng.seed = int(world.rng.seed)
	else:
		rng.seed = 1337
	return rng


# --- Talentos y subclases -------------------------------------------------------------


func talents_unlocked() -> bool:
	return talent_points_total() > 0 and rule("allow_xp")


func talent_points_total() -> int:
	return TalentCatalog.points_for_level(level)


func talent_points_spent() -> int:
	return TalentCatalog.spent(class_id, talents)


func talent_points_free() -> int:
	return maxi(talent_points_total() - talent_points_spent(), 0)


func talent_rank(node_id: String) -> int:
	return int(talents.get(node_id, 0))


## Motivo por el que no se puede coger el nodo ("" = se puede): unknown, locked (arbol cerrado), max (ya cogido),
## points (sin puntos) o path (no esta junto a la raiz ni a un nodo cogido).
func talent_reason(node_id: String) -> String:
	var entry := TalentCatalog.node(class_id, node_id)
	if entry.is_empty() or String(entry["kind"]) == "root":
		return "unknown"
	if not talents_unlocked():
		return "locked"
	if talent_rank(node_id) > 0:
		return "max"
	if talent_points_free() <= 0:
		return "points"
	if not TalentCatalog.reachable(class_id, talents, node_id):
		return "path"
	return ""


func spend_talent(node_id: String) -> bool:
	if talent_reason(node_id) != "":
		return false
	talents[node_id] = 1
	_rebuild_keeping_health()
	talents_changed.emit()
	return true


## Los talentos entre los que elegir con un punto libre ([] si no toca).
func talent_offer() -> Array:
	return TalentCatalog.offer(class_id, talents) if talents_unlocked() and talent_points_free() > 0 else []


## Gasta un punto en uno de los ofrecidos (no hace falta estar unido a la raíz, como en el árbol).
func pick_talent(node_id: String) -> bool:
	if not node_id in talent_offer():
		return false
	talents[node_id] = 1
	_rebuild_keeping_health()
	talents_changed.emit()
	return true


## Motivo por el que no se puede devolver un nodo: unknown, busy (fuera de zona segura), gold o path (dejaria nodos sueltos).
func refund_reason(node_id: String) -> String:
	if talent_rank(node_id) <= 0:
		return "unknown"
	if not safe_zone:
		return "busy"
	if gold < TalentCatalog.refund_gold():
		return "gold"
	if not TalentCatalog.can_refund(class_id, talents, node_id):
		return "path"
	return ""


## Devuelve un nodo (cuesta oro, solo en zona segura y si no deja otros nodos desconectados de la raiz).
func refund_talent(node_id: String) -> bool:
	if refund_reason(node_id) != "":
		return false
	spend_gold(TalentCatalog.refund_gold())
	talents.erase(node_id)
	_rebuild_keeping_health()
	talents_changed.emit()
	return true


## Precio de reiniciar los talentos (oro por punto gastado).
func respec_cost() -> int:
	return talent_points_spent() * TalentCatalog.respec_gold_per_point()


## Reinicia los talentos en zona segura pagando oro. Devuelve "" si sale bien, o busy, gold o empty.
func respec_talents() -> String:
	if not safe_zone:
		return "busy"
	if talent_points_spent() <= 0:
		return "empty"
	if gold < respec_cost():
		return "gold"
	spend_gold(respec_cost())
	talents = {}
	_rebuild_keeping_health()
	talents_changed.emit()
	return ""


## Motivo por el que no se puede elegir la subclase: unknown, chosen, level o boss ("" = se puede).
func subclass_reason(subclass_id: String) -> String:
	if TalentCatalog.subclass(class_id, subclass_id).is_empty():
		return "unknown"
	if subclass != "":
		return "chosen"
	if level < TalentCatalog.unlock_level():
		return "level"
	var flags: Variant = world.get("story_flags") if world != null else null
	if not (flags is Dictionary and bool((flags as Dictionary).get(TalentCatalog.subclass_flag(), false))):
		return "boss"
	return ""


## true si ya puede elegir subclase y aun no lo ha hecho (para avisar al jugador).
func subclass_pending() -> bool:
	if subclass != "" or level < TalentCatalog.unlock_level():
		return false
	var flags: Variant = world.get("story_flags") if world != null else null
	return flags is Dictionary and bool((flags as Dictionary).get(TalentCatalog.subclass_flag(), false))


## Elige la subclase: sus tres skills sustituyen a las de los huecos S1-S3 (rework de skills; no suma stats).
func choose_subclass(subclass_id: String) -> bool:
	if subclass_reason(subclass_id) != "":
		return false
	subclass = subclass_id
	_grant_dual_wield_starter()
	var slots: Array[String] = ["S1", "S2", "S3"]
	var ids := SkillCatalog.ids_for_subclass(class_id, subclass_id)
	for i: int in range(mini(ids.size(), slots.size())):
		if _equip_reason(slots[i], ids[i]).is_empty():
			_equip_internal(slots[i], SkillCatalog.skill(ids[i]))
	_ensure_subclass_ultimate()
	_rebuild_keeping_health()
	loadout_changed.emit()
	talents_changed.emit()
	return true


## La ultimate de la subclase sustituye a la de la clase (tambien en partidas guardadas antes de que existiera).
func _ensure_subclass_ultimate() -> void:
	if subclass == "":
		return
	var id := SkillCatalog.ultimate_for_subclass(class_id, subclass)
	if id == &"" or (loadout.has("ULTIMATE") and StringName(String((loadout["ULTIMATE"] as Dictionary)["id"])) == id):
		return
	if _equip_reason("ULTIMATE", id).is_empty():
		_equip_internal("ULTIMATE", SkillCatalog.skill(id))


## Valor de un pasivo de la subclase elegida (0 si no hay, o fuera del modo aventura).
func subclass_passive(key: String) -> float:
	if subclass == "" or rule_mode != "pve":
		return 0.0
	return float((TalentCatalog.subclass(class_id, subclass).get("passive", {}) as Dictionary).get(key, 0.0))


## Doble arma (Berserker): el golpe basico pega otra vez con la segunda arma, con una fraccion del dano. Devuelve el dano hecho.
func _offhand_strike(target: Object, damage: float, skill: Dictionary) -> float:
	var mult := _offhand_hit_mult()
	if mult <= 0.0 or String(skill.get("kind", "")) != "basic" or not target.alive or not dual_wield_active():
		return 0.0
	# La segunda arma pega segun lo que vale: su dano medio frente al de la mano derecha (entre la mitad y 1,6 veces).
	var main_average := _weapon_average("weapon")
	var ratio := clampf(_weapon_average("offhand") / main_average, 0.5, 1.6) if main_average > 0.0 else 1.0
	var extra := damage * mult * ratio
	return target.take_damage(extra, position) if target is PlayerSim else target.take_damage(extra)


## Curacion pequena al golpear (Berserker): un porcentaje de la vida maxima por golpe, con tope por segundo.
func _heal_on_hit(dealt: float) -> void:
	# El Berserker solo se cura al golpear llevando dos armas; el efecto "Vampirico" del equipo siempre cuenta.
	var pct := subclass_passive("heal_on_hit_pct") if (not can_dual_wield() or dual_wield_active()) else 0.0
	pct += float(_talent_bonus.get("heal_on_hit_pct", 0.0))
	if pct <= 0.0 or dealt <= 0.0 or not alive or health >= max_health:
		return
	if tick - _heal_window_tick >= 60:
		_heal_window_tick = tick
		_heal_window_total = 0.0
	var room := max_health * maxf(subclass_passive("heal_cap_per_second"), 0.03) - _heal_window_total
	var amount := minf(max_health * pct, maxf(room, 0.0))
	if amount <= 0.0:
		return
	_heal_window_total += amount
	health = minf(max_health, health + amount)
	health_changed.emit(health, max_health)


## Al elegir una subclase de doble arma sin arma en la mano izquierda se entrega una espada corta (a la mochila si lleva un arma de dos manos).
func _grant_dual_wield_starter() -> void:
	if not can_dual_wield() or equipment.has("offhand"):
		return
	var starter_id := String(_class_dual_wield().get("starter", "short_sword"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + level
	var starter := ItemGen.roll_item(rng, 1, "common", "", "", starter_id)
	if main_hands() == 2:
		add_item(starter)
	else:
		equipment[ "offhand"] = starter
		_refresh_gear()


## Tras cargar: lo que no cabe en las manos (segunda arma sin doble arma, objeto de mano izquierda con arma de dos manos) vuelve a la mochila.
func _sanitize_hands() -> void:
	if not equipment.has("offhand"):
		return
	var id := String((equipment["offhand"] as Dictionary)["id"])
	var is_weapon := String(ItemCatalog.item(id).get("slot", "")) == "weapon"
	if (is_weapon and not can_dual_wield()) or (main_hands() == 2 and not ItemCatalog.is_free_hand(id)):
		if bag.size() < ItemCatalog.bag_size():
			bag.append(equipment["offhand"])
		equipment.erase("offhand")


func _rebuild_keeping_health() -> void:
	var ratio := health / maxf(max_health, 1.0)
	_build_stats()
	health = max_health * ratio
	health_changed.emit(health, max_health)


func _refresh_talent_bonus() -> void:
	if talent_points_spent() > talent_points_total():
		talents = {}                          # el nivel bajo (pruebas) deja de pagar los puntos gastados
	_talent_bonus = TalentCatalog.bonuses(class_id, talents) if rule_mode == "pve" else {}
	if rule_mode == "pve":
		# Los efectos del equipo (afijos con efecto) suman en las mismas claves que los del arbol de talentos.
		for slot: String in equipment:
			var gear_bonus := ItemCatalog.effect_bonus(equipment[slot] as Dictionary)
			for key: String in gear_bonus:
				_talent_bonus[key] = float(_talent_bonus.get(key, 0.0)) + float(gear_bonus[key])
		# La pasiva de la subclase suma en las mismas claves (`passive.bonus`); sus condicionales van en _talent_damage_mult.
		if subclass != "":
			var passive_bonus: Variant = (TalentCatalog.subclass(class_id, subclass).get("passive", {}) as Dictionary).get("bonus", {})
			if passive_bonus is Dictionary:
				for key: String in passive_bonus:
					_talent_bonus[key] = float(_talent_bonus.get(key, 0.0)) + float(passive_bonus[key])


## Multiplicador (1 + bono) con suelo `floor_value`: dano recibido y enfriamientos nunca bajan de ahi.
func _talent_mult(key: String, floor_value: float) -> float:
	return maxf(1.0 + float(_talent_bonus.get(key, 0.0)), floor_value)


func _talent_damage_mult(target: Object, behind: bool = false) -> float:
	var mult := 1.0 + float(_talent_bonus.get("damage_pct", 0.0))
	mult += _subclass_damage_bonus(target, behind)
	if health < max_health * 0.4:
		mult += float(_talent_bonus.get("low_health_damage_pct", 0.0))
	if target.get("max_health") != null and float(target.health) <= float(target.max_health) * 0.3:
		mult += float(_talent_bonus.get("execute_damage_pct", 0.0))
	return maxf(mult, 0.1)


## Condicionales de la pasiva de subclase (solo aventura): contra un estado (`vs_<estado>_pct`), enemigo sano,
## de lejos, quieto o por la espalda. Devuelve la suma de bonos (0,3 = +30 %).
func _subclass_damage_bonus(target: Object, behind: bool) -> float:
	if subclass == "" or rule_mode != "pve":
		return 0.0
	var passive: Dictionary = TalentCatalog.subclass(class_id, subclass).get("passive", {})
	var bonus := 0.0
	for key: String in passive:
		if key.begins_with("vs_") and key.ends_with("_pct") and target.get("statuses") != null:
			if (target.statuses as StatusSet).has(key.substr(3, key.length() - 7)):
				bonus += float(passive[key])
	if float(passive.get("full_health_pct", 0.0)) > 0.0 and target.get("max_health") != null and float(target.health) >= float(target.max_health) * 0.9:
		bonus += float(passive["full_health_pct"])
	if float(passive.get("far_pct", 0.0)) > 0.0 and target.position.distance_to(position) >= float(passive.get("far_distance", 220.0)):
		bonus += float(passive["far_pct"])
	if float(passive.get("still_pct", 0.0)) > 0.0 and _still_time >= STILL_SECONDS:
		bonus += float(passive["still_pct"])
	if behind:
		bonus += float(passive.get("behind_pct", 0.0))
	return bonus


## Segundos seguidos sin moverse (para la pasiva del Centinela y la carga de su ultimate).
const STILL_SECONDS := 0.8
var _still_time: float = 0.0


func _update_still(delta: float) -> void:
	if alive and move_input.length() < 0.1 and not dodging:
		_still_time += delta
	else:
		_still_time = 0.0
	var per_second := float(_ult_cfg().get("on_still_per_second", 0.0))
	if per_second > 0.0 and _still_time >= STILL_SECONDS and tick - last_combat_tick < 300:
		_gain_ultimate(per_second * delta)


## Bono de oficio del arbol de talentos (tiempo de recoleccion y fabricacion, calidad al fabricar); 0 si no hay.
func trade_bonus(key: String) -> float:
	return float(_talent_bonus.get(key, 0.0))


func _talent_on_kill() -> void:
	var heal_pct := float(_talent_bonus.get("kill_heal_pct", 0.0))
	if heal_pct > 0.0 and alive:
		health = minf(max_health, health + max_health * heal_pct)
		health_changed.emit(health, max_health)


## Suma de los elixires activos: cuando cambia (se bebe uno o termina) se recalculan los atributos.
var _elixir_seen: float = 0.0


func _elixir_signature() -> float:
	return statuses.strength("elixir_strength") + statuses.strength("elixir_agility") * 1000.0 + statuses.strength("elixir_intellect") * 1000000.0


func _check_elixir_change() -> void:
	if not is_equal_approx(_elixir_signature(), _elixir_seen):
		_refresh_gear()


func _build_stats() -> void:
	var base: Dictionary = class_def["stats"]
	var growth: Dictionary = Progression.growth(class_id)
	var levels_gained := float(level - 1)
	stats = CharacterStats.new()
	stats.main_stat = StringName(String(class_def["main_stat"]))
	for stat: String in ["strength", "agility", "stamina", "intellect", "armor"]:
		stats.set_base_stat(StringName(stat), float(base[stat]) + float(growth.get(stat + "_per_level", 0.0)) * levels_gained)
	var gear := gear_stats()
	_refresh_talent_bonus()
	_elixir_seen = _elixir_signature()
	for stat: String in ["elixir_strength", "elixir_agility", "elixir_intellect"]:
		var plain := stat.trim_prefix("elixir_")
		gear[plain] = float(gear.get(plain, 0.0)) + statuses.strength(stat)      # elixires de alquimia: puntos exactos
	for stat: String in ["strength", "agility", "stamina", "intellect", "armor"]:
		stats.set_base_stat(StringName(stat), stats.get_stat(StringName(stat)) + float(gear.get(stat, 0.0)) + float(_talent_bonus.get(stat, 0.0)))
	stats.set_base_stat(&"attack_power_bonus", float(gear.get("attack_power_bonus", 0.0)))
	stats.set_base_stat(&"spell_power_bonus", float(gear.get("spell_power_bonus", 0.0)))
	stats.set_base_stat(&"crit_chance", float(base["crit_chance"]) + float(gear.get("crit_chance", 0.0)) + float(_talent_bonus.get("crit_chance", 0.0)))
	stats.set_base_stat(&"weapon_min", float(base["weapon_min"]) + float(gear.get("weapon_min", 0.0)))
	stats.set_base_stat(&"weapon_max", float(base["weapon_max"]) + float(gear.get("weapon_max", 0.0)))
	stats.set_base_stat(&"weapon_speed", float(base["weapon_speed"]))
	max_health = (BASE_HEALTH + stats.get_stat(&"stamina") * HEALTH_PER_STAMINA) * pvp_tuning("health") * (1.0 + float(_talent_bonus.get("max_health_pct", 0.0)))
	health = max_health


func reset(spawn: Vector2 = Vector2(480, 380)) -> void:
	position = spawn
	heat_stacks = 0
	_heat_last_tick = -100000
	velocity = Vector2.ZERO
	move_input = Vector2.ZERO
	aim_dir = Vector2.RIGHT
	health = max_health
	alive = true
	damage_taken_floor = 0.0
	_hit_streak = 0
	_heal_window_tick = 0
	_heal_window_total = 0.0
	_passives_used = {}
	state = AttackState.IDLE
	state_time = 0.0
	current_skill = {}
	cooldowns = {}
	_slot_prev = {}
	buffered_slot = ""
	buffer_timer = 0.0
	dodging = false
	dodge_time = 0.0
	cooldown_dodge = 0.0
	dodge_buffer_timer = 0.0
	_dodge_prev = false
	blocking = false
	block_time = 0.0
	z = 0.0
	vz = 0.0
	_block_queued = false
	_basic_time = 0.0
	_heavy_fired = false
	_raise_time = -1.0
	_heavy_held = false
	vengeful_active = false
	vengeful_until_tick = 0
	last_combat_tick = 0
	_swing_tracker = {"resource": 0.0, "ult": 0.0}
	empower_mult = 1.0
	empower_until_tick = 0
	_strike_index = 0
	hold_time = 0.0
	statuses.clear(true)
	_range_mult = 1.0
	_refill_charges()
	ultimate_charge = 0.0
	opening.clear()
	drag.clear()
	class_kit.reset()
	last_guard = ""
	_pending = []
	_clip = ""
	attack_point = position
	resource.current_amount = float(class_def["resource"]["start"])
	ultimate_changed.emit(ultimate_charge, WarriorKit.ULTIMATE_CHARGE_MAX)
	health_changed.emit(health, max_health)
	resource_changed.emit(resource.get_current(), resource.max_amount)
	attack_state_changed.emit(state)


func step(tick_number: int, delta: float, input: Object) -> void:
	tick = tick_number
	_read_input(input, delta)
	_tick_timers(delta)
	for group: String in potion_cooldowns.keys():
		potion_cooldowns[group] = maxf(0.0, float(potion_cooldowns[group]) - delta)
	_check_elixir_change()
	streak_left = maxf(0.0, streak_left - delta)
	if streak_left <= 0.0:
		kill_streak = 0
	opening.step(delta)
	drag.step(delta)
	_update_statuses(delta)
	_update_dodge(delta)
	if airborne():
		buffered_slot = ""  # en el aire no se empiezan ataques
		buffer_timer = 0.0
	_update_attack(delta)
	class_kit.step(delta)
	_update_movement(delta)
	_update_height(delta)
	_update_resource(delta)
	_update_regen(delta)
	_update_still(delta)


## false = no se le puede apuntar (humo).
func aimable() -> bool:
	return class_kit.aimable()


## Aturdido, tambaleado o abierto: no puede hacer nada.
func helpless() -> bool:
	return statuses.is_stunned() or opening.helpless > 0.0


## Queda abierto (ver Opening). Corta lo que estuviera haciendo.
func open(seconds: float, immunity: float, force := false) -> bool:
	if not alive or not opening.open(seconds, immunity, force):
		return false
	_interrupt()
	was_opened.emit(seconds)
	return true


## Tambaleo corto (remate del combo): no corta un aviso ni un golpe, y no se encadena.
func reel(duration: float) -> void:
	if alive and not helpless() and state in [AttackState.IDLE, AttackState.RECOVERY] and statuses.apply("stagger", duration):
		_interrupt()


func _interrupt() -> void:
	if state != AttackState.IDLE:
		_cancel_attack()
	if blocking:
		_end_block(mobility())
	buffered_slot = ""
	buffer_timer = 0.0
	dodge_buffer_timer = 0.0


func airborne() -> bool:
	return z > 0.5


## Gravedad. En el juego no se salta: solo despega lo que levanta una habilidad (vuelos del arquero).
func _update_height(delta: float) -> void:
	vz -= FALL_GRAVITY * delta
	z = maxf(0.0, z + vz * delta)
	if z == 0.0:
		vz = 0.0


func _update_regen(delta: float) -> void:
	if not alive or health >= max_health:
		return
	var mend := statuses.strength("mend")
	if mend > 0.0:
		# Comida de combate (racion, asado): cura tambien peleando.
		health = minf(max_health, health + max_health * mend * delta)
	if regen_per_second <= 0.0 and not statuses.has("fed"):
		return
	if tick - last_combat_tick < int(REGEN_DELAY * 60.0):
		return
	health = minf(max_health, health + max_health * (regen_per_second + statuses.strength("fed")) * delta)


func _read_input(input: Object, delta: float = 1.0 / 60.0) -> void:
	_actions = {} if input == null else (input.actions as Dictionary).duplicate()
	if input == null:
		move_input = Vector2.ZERO
		if sneaking:
			sneaking = false
			sneak_changed.emit(false)
		_m1_held = false
		_dodge_prev = false
		_slot_prev = {}
		return
	move_input = (input.move_dir as Vector2).limit_length(1.0)
	class_kit.cursor = input.target_pos
	_update_sneak()
	var aim: Vector2 = input.aim_dir
	if aim.length_squared() > 0.0001:
		aim_dir = aim.normalized()
	class_kit.input(input, _actions, delta)
	# Boton basico: si el pesado (M2) esta listo, pulsar ya empieza a cargarlo; soltar antes de BASIC_HOLD da el M1.
	# Sin pesado disponible, pulsar da el M1 y mantener lo repite hasta que vuelva.
	if bool(_actions.get("basic", false)):
		if _basic_time == 0.0:
			_heavy_held = _heavy_ready()
			if not _heavy_held:
				_buffer_basic()
		_basic_time += delta
		if not _heavy_held and _basic_time >= hand_time(BASIC_HOLD) and buffered_slot in ["", "M1"] and _heavy_ready():
			_heavy_held = true
			_basic_time = hand_time(BASIC_HOLD)
			buffered_slot = ""
		if _heavy_held:
			_actions["m2"] = true
			_slot_prev["M2"] = true
			if String(current_skill.get("slot", "")) == "M2":
				_heavy_fired = true
			elif _heavy_fired:  # ya salio y sigue pulsado: vuelven los basicos
				_heavy_held = false
				_heavy_fired = false
			elif _basic_time >= hand_time(BASIC_HOLD) and buffered_slot in ["", "M1"]:
				buffered_slot = "M2"
				buffer_timer = hand_time(BUFFER_SECONDS)
		_actions["m1"] = not _heavy_held
	else:
		if _heavy_held and not _heavy_fired and _basic_time < hand_time(BASIC_HOLD) and buffered_slot in ["", "M1"]:
			_buffer_basic()
		_basic_time = 0.0
		_heavy_held = false
		_heavy_fired = false
	_show_raise(delta)
	_m1_held = bool(_actions.get("m1", false))
	var dodge_pressed := bool(_actions.get("dodge", false))
	if dodge_pressed and not _dodge_prev:
		dodge_buffer_timer = hand_time(float(WarriorKit.DODGE["buffer"]))
	_dodge_prev = dodge_pressed
	# M2 y S1-S5 se lanzan al pulsar (mantener M2 despues del windup la carga).
	for slot: String in EDGE_SLOTS:
		var pressed := bool(_actions.get(slot.to_lower(), false))
		if pressed and not bool(_slot_prev.get(slot, false)):
			buffered_slot = slot
			buffer_timer = hand_time(BUFFER_SECONDS)
		_slot_prev[slot] = pressed
	for quick: String in ["quick_health", "quick_resource", "quick_food", "quick_elixir", "quick_kit"]:
		var held := bool(_actions.get(quick, false))
		if held and not bool(_slot_prev.get(quick, false)):
			var outcome := use_quick(quick.trim_prefix("quick_"))
			if outcome != "":
				consumable_failed.emit("%s:%s" % [quick.trim_prefix("quick_"), outcome])
		_slot_prev[quick] = held
	# Atajos de depuracion (F5 sube un nivel, F6 vuelve al nivel 1): son acciones
	# del input para que sigan siendo deterministas.
	for action: String in ["debug_level_up", "debug_level_reset", "debug_class_next"]:
		var down := bool(_actions.get(action, false))
		if down and not bool(_slot_prev.get(action, false)):
			if action == "debug_level_up":
				set_level(level + 1)
			elif action == "debug_level_reset":
				reset_progression()
			else:
				var ids := ClassCatalog.all_ids()
				switch_class(ids[(ids.find(class_id) + 1) % ids.size()])
		_slot_prev[action] = down


## Segundos de la mano (toque o mantener, pulsación guardada) en reloj de combate: en la vida real duran lo mismo
## vaya el combate al ritmo que vaya.
func hand_time(seconds: float) -> float:
	return seconds * (world.pace if world != null else 1.0)


func _heavy_ready() -> bool:
	return loadout.has("M2") and attack_cooldown_left("M2") <= 0.0 and _afford_reason("M2").is_empty()


func _buffer_basic() -> void:
	if buffered_slot in ["", "M1"]:
		buffered_slot = "M1"
		buffer_timer = maxf(hand_time(BUFFER_SECONDS), total_attack_duration(loadout.get("M1", {})) + 0.1)  # un clic al empezar el tajo no se pierde


## Mientras se decide entre toque y carga ya se ve levantar el arma: la carga sigue luego desde ese segundo.
func _show_raise(delta: float) -> void:
	var waiting := _heavy_held and not _heavy_fired and state == AttackState.IDLE and alive and not dodging and not blocking and not helpless()
	if waiting:
		if _raise_time < 0.0:
			_raise_time = 0.0
			clip_started.emit(String((loadout["M2"].get("clips", {}) as Dictionary).get("ready", "")), 0.0)
		else:
			_raise_time += delta
	elif _raise_time >= 0.0:
		_raise_time = -1.0
		if state == AttackState.IDLE and buffered_slot == "":
			clip_started.emit("", 0.0)


## Aplica un estado al jugador (stun, slow, veneno). Devuelve false si es inmune.
## Un stun cancela lo que estuviera haciendo, incluida la esquiva.
func apply_status(id: String, duration: float, strength: float = 0.0, source: Vector2 = Vector2.ZERO) -> bool:
	if not alive:
		return false
	var applied := statuses.apply(id, duration, strength)
	if applied and (id == "knockback" or id == "pull"):
		push_from(source, strength if id == "knockback" else -strength)
		return true
	if applied and id == "stun":
		if state != AttackState.IDLE:
			_cancel_attack()
		if dodging:
			dodging = false
			dodge_ended.emit()
		buffered_slot = ""
		buffer_timer = 0.0
		dodge_buffer_timer = 0.0
	return applied


## Empuje instantaneo lejos de `source` (knockback). No atraviesa muros.
func push_from(source: Vector2, distance: float) -> void:
	var away := position - source
	if away.length_squared() < 0.0001:
		away = -aim_dir
	if distance < 0.0:
		# Atraer: sin pasar de largo del origen.
		distance = -minf(-distance, maxf(away.length() - RADIUS - 8.0, 0.0))
	position = world.swept_position(position, position + away.normalized() * distance, RADIUS) if world != null else position + away.normalized() * distance
	velocity = Vector2.ZERO


## Avanza los estados; el veneno hace su dano continuo (que ignora i-frames y
## posturas). Aturdido, el jugador pierde las pulsaciones bufferizadas.
func _update_statuses(delta: float) -> void:
	var dot := statuses.step(delta)
	if dot > 0.0 and alive:
		take_damage(dot, Vector2.ZERO, true)
	if helpless():
		buffered_slot = ""
		buffer_timer = 0.0
		dodge_buffer_timer = 0.0


func _tick_timers(delta: float) -> void:
	for slot: String in charges.keys():
		var recharge := float((loadout[slot] as Dictionary)["charges"]["recharge"])
		charges[slot] = minf(float((loadout[slot] as Dictionary)["charges"]["max"]), float(charges[slot]) + delta / recharge)
	for slot: String in cooldowns.keys():
		var left := maxf(0.0, float(cooldowns[slot]) - delta)
		if left <= 0.0001:  # el resto de coma flotante no debe costar un tick entre golpes
			cooldowns.erase(slot)
		else:
			cooldowns[slot] = left
	cooldown_dodge = maxf(0.0, cooldown_dodge - delta)
	dodge_buffer_timer = maxf(0.0, dodge_buffer_timer - delta)
	if buffer_timer > 0.0:
		buffer_timer = maxf(0.0, buffer_timer - delta)
		if buffer_timer <= 0.0:
			buffered_slot = ""


## Esquiva: avanza la que esta en curso o arranca la bufferizada. Puede cancelar
## un ataque en WINDUP o RECOVERY, no en ACTIVE.
func _update_dodge(delta: float) -> void:
	var mob := mobility()
	if String(mob.get("kind", "")) == "block":
		_update_block(delta, mob)
		return
	if dodging:
		dodge_time += delta
		return
	if dodge_buffer_timer <= 0.0 or cooldown_dodge > 0.0 or not alive or helpless():
		return
	if mob.has("cost") and resource.get_current() < float(mob["cost"]):
		return
	if state == AttackState.ACTIVE and not current_skill.has("stance"):
		return
	if state != AttackState.IDLE and bool(current_skill.get("uncancelable", false)):
		return
	_start_dodge(delta)


## Habilidad de movilidad de la clase (barra espaciadora): el esquive base de WarriorKit.DODGE con
## lo que redefina `mobility` en la clase (rodar, cargar, blink, salto atras).
func mobility() -> Dictionary:
	var merged: Dictionary = WarriorKit.DODGE.duplicate()
	for key: String in class_def.get("mobility", {}):
		merged[key] = class_def["mobility"][key]
	merged.merge((class_def.get("evolutions", {}) as Dictionary).get(evolution, {}).get("defence", {}), true)
	return merged


## El Blink es un teletransporte en PvE; en PvP (DuelLab, stats normalizados) conserva el salto rapido con colisiones.
func _is_teleporting(mob: Dictionary) -> bool:
	return String(mob.get("kind", "")) == "blink" and (rule_mode == "pve" or bool(mob.get("teleport", false)))


func _start_dodge(delta_for_start: float) -> void:
	dodge_buffer_timer = 0.0
	if state != AttackState.IDLE:
		_cancel_attack()
	var mob := mobility()
	var mode := String(mob.get("dir", "move"))
	if mode == "aim":
		dodge_dir = aim_dir
	elif mode == "back":
		dodge_dir = -aim_dir
	elif move_input.length_squared() > 0.0001:
		dodge_dir = move_input.normalized()
	elif mode == "move_aim":
		dodge_dir = aim_dir
	else:
		dodge_dir = -aim_dir
	if mob.has("cost"):
		resource.consume(float(mob["cost"]))
		resource_changed.emit(resource.get_current(), resource.max_amount)
	dodging = true
	dodge_time = delta_for_start
	_dodge_hit = {}
	cooldown_dodge = float(mob["cooldown"]) * _talent_mult("mobility_cooldown_pct", 0.2)
	var left_from := position
	if _is_teleporting(mob):
		# Teletransporte de verdad: salta de golpe al punto libre mas lejano del trayecto, por encima de agua y obstaculos.
		position = world.blink_destination(position, dodge_dir, float(mob["distance"]), RADIUS) if world != null else position + dodge_dir * float(mob["distance"])
	_gain_ultimate(float(_ult_cfg().get("on_dodge", 0.0)))
	class_kit.dodged()
	traits.fire("dodge", {"from": left_from})
	dodge_started.emit(dodge_dir)


## Corta el ataque actual sin resolver el golpe. Los cooldowns ya gastados se
## conservan para que cancelar con la esquiva no sea gratis.
func _cancel_attack() -> void:
	var cancelled := current_skill
	state = AttackState.IDLE
	state_time = 0.0
	current_skill = {}
	buffered_slot = ""
	buffer_timer = 0.0
	hold_time = 0.0
	_clip = ""
	clip_started.emit("", 0.0)
	attack_state_changed.emit(state)
	attack_finished.emit(cancelled)


func _update_attack(delta: float) -> void:
	if state == AttackState.IDLE:
		_try_start_attack()
		return

	state_time += delta

	if state == AttackState.ACTIVE and current_skill.has("strikes"):
		_process_strikes()

	if state == AttackState.WINDUP and _is_charging(delta):
		return
	if state == AttackState.WINDUP and state_time >= float(current_skill["windup"]):
		_apply_hold_bonus()
		state = AttackState.ACTIVE
		state_time -= float(current_skill["windup"])
		if String(current_skill.get("anchor", "self")) == "aim_leap":
			position = attack_point if world == null or world.path_is_clear(position, attack_point) else world.swept_position(position, attack_point, RADIUS)
			velocity = Vector2.ZERO
		_set_clip("run")
		_set_clip("loop")
		_enter_active()
		attack_state_changed.emit(state)
	elif state == AttackState.ACTIVE and state_time >= float(current_skill["active"]):
		if current_skill.has("run"):
			_end_run()
			return
		if current_skill.has("stance"):
			_clip = ""
			clip_started.emit("", 0.0)
		state = AttackState.RECOVERY
		state_time -= float(current_skill["active"])
		_set_clip("end")
		attack_state_changed.emit(state)
	elif state == AttackState.RECOVERY and (state_time >= float(current_skill["recovery"]) or _skill_waits()):
		var finished := current_skill
		state = AttackState.IDLE
		state_time = 0.0
		current_skill = {}
		_clip = ""
		attack_state_changed.emit(state)
		attack_finished.emit(finished)
		_try_start_attack()  # lo que espera en el buffer entra en este mismo tick


## Pasado el contacto, y un poco más, la recuperación se puede cortar: andando si es del combo, y con lo que sea si el
## golpe ha dado. Fallar un golpe fuerte se sigue pagando entero. El siguiente tajo del combo guarda siempre su ritmo.
func _can_cut(touched := true) -> bool:
	return state == AttackState.RECOVERY and current_skill.has("clips") and state_time >= float(current_skill["recovery"]) * RECOVERY_CUT \
			and (_touched or not touched)


func _legs_free() -> bool:
	return _can_cut(String(current_skill.get("slot", "")) != "M1")


## Hay una habilidad pulsada que puede entrar ya.
func _skill_waits() -> bool:
	return buffered_slot not in ["", "M1"] and _can_cut() and class_kit.may_cut(buffered_slot) and loadout.has(buffered_slot) \
			and attack_cooldown_left(buffered_slot) <= 0.0 and _afford_reason(buffered_slot).is_empty()


## Pasa a la animación de ese papel (ver SkillForm); nada si la habilidad no lo tiene.
func _set_clip(role: String, at := 0.0) -> void:
	var clip := String((current_skill.get("clips", {}) as Dictionary).get(role, ""))
	if clip.is_empty():
		return
	_clip = clip
	_clip_time = at
	clip_started.emit(clip, at)


## La carrera acaba (choca o se agota): entra el golpe por su contacto y queda la recuperación.
func _end_run() -> void:
	state = AttackState.RECOVERY
	state_time = 0.0
	velocity = Vector2.ZERO
	_set_clip("strike", SkillForm.contact(current_skill["clips"]["strike"]))
	attack_state_changed.emit(state)


## La carrera choca con el primero que tenga delante, a la distancia que pide su clip.
func _check_run() -> void:
	if state != AttackState.ACTIVE or not current_skill.has("run"):
		return
	for target: Object in _targets_in_shape(world.get_living_targets(self), current_skill, 1.0, position, attack_aim):
		if _same_height(target):
			_pending.append([current_skill, _attack_damage_mult, 1.0, position, attack_aim, _swing_tracker])
			_end_run()
			return


func _same_height(target: Object) -> bool:
	var target_z: Variant = target.get("z")
	return absf(z - (float(target_z) if target_z != null else 0.0)) <= MELEE_REACH_Z


## Lo que ocurre al empezar la fase ACTIVE segun el tipo de skill: abrir la
## postura, aplicar la mejora, lanzar proyectiles, empezar los golpes multiples o
## resolver el golpe.
func _enter_active() -> void:
	if class_kit.enter_active(current_skill):
		return
	if current_skill.has("stance"):
		_stance_spent = false
		return
	if current_skill.has("buff"):
		var buff: Dictionary = current_skill["buff"]
		_apply_buff(float(buff["next_damage_mult"]), float(buff["duration"]))
		return
	if current_skill.has("teleport_behind"):
		_shadow_step()
		return
	if String(current_skill.get("shape", "")) == "self" and current_skill.has("zone") and not current_skill.has("self_status"):
		_spawn_skill_zone()
		return
	if current_skill.has("grant_venom_hits"):
		venom_hits = int(current_skill["grant_venom_hits"])
		return
	if current_skill.has("self_heal_pct"):
		health = minf(max_health, health + max_health * float(current_skill["self_heal_pct"]))
		health_changed.emit(health, max_health)
		return
	if current_skill.has("self_status"):
		var self_status: Dictionary = current_skill["self_status"]
		statuses.apply(String(self_status["id"]), float(self_status["duration"]), float(self_status["strength"]))
		if current_skill.has("resource_burst"):
			_gain_resource(float(current_skill["resource_burst"]))
		if bool(current_skill.get("vanish", false)):
			vanish_hits_left = 1
			_combo_index = 0
			_force_crit = true
		# Una skill "self" solo potencia (y suelta su zona); una con otra forma (las ultimates de subclase) ademas golpea.
		if String(current_skill.get("shape", "cone")) == "self":
			if current_skill.has("zone"):
				_spawn_skill_zone()
			return
	match String(current_skill.get("shape", "cone")):
		"projectile":
			_launch_projectiles()
		"self":
			pass
		_:
			if current_skill.has("run"):
				pass  # pega al chocar (_check_run)
			elif current_skill.has("strikes"):
				_strike_index = 0
				_process_strikes()
			else:
				_resolve_attack_hit()


## Resuelve los golpes multiples que ya tocan segun el tiempo de la fase ACTIVE.
## El ultimo golpe usa final_mult.
func _process_strikes() -> void:
	var strikes: Dictionary = current_skill["strikes"]
	var count := int(strikes["count"])
	var interval := float(strikes["interval"])
	while _strike_index < count and state_time >= float(_strike_index) * interval:
		var strike_mult := float(strikes["final_mult"]) if _strike_index == count - 1 else 1.0
		_resolve_attack_hit(strike_mult)
		_strike_index += 1


## Lanza los proyectiles de la skill (en abanico si count > 1) con el dano ya
## calculado (carga, mejoras, pasiva). Comparten el tope de recurso del lanzamiento.
func _launch_projectiles() -> void:
	if world == null:
		return
	var spec: Dictionary = current_skill["projectile"]
	var count := int(spec["count"])
	var spread := float(spec["spread"])
	for i: int in range(count):
		var offset := 0.0 if count == 1 else lerpf(-spread * 0.5, spread * 0.5, float(i) / float(count - 1))
		var direction := attack_aim.rotated(deg_to_rad(offset))
		var projectile := ProjectileSim.new(self, current_skill, direction, position + direction * (RADIUS - 2.0), _attack_damage_mult, _range_mult * _floor_range_factor(), _swing_tracker)
		world.spawn_projectile(projectile)
	projectiles_launched.emit(current_skill, attack_aim)


## Mejora el siguiente ataque con dano x `multiplier` durante `seconds`. No se
## acumula: volver a aplicarla la refresca.
func _apply_buff(multiplier: float, seconds: float) -> void:
	empower_mult = multiplier
	empower_until_tick = tick + int(seconds * 60.0)
	buff_changed.emit(true, empower_mult, seconds)


func _consume_empower() -> void:
	empower_mult = 1.0
	empower_until_tick = 0
	buff_changed.emit(false, 1.0, 0.0)


func empower_seconds_left() -> float:
	if empower_mult <= 1.0:
		return 0.0
	return maxf(0.0, float(empower_until_tick - tick) / 60.0)


## Mantener el boton de una skill con `hold` tras acabar el windup la carga hasta
## su maximo, momento en que se lanza sola. Devuelve true mientras sigue cargando.
func _is_charging(delta: float) -> bool:
	if not current_skill.has("hold"):
		return false
	var hold: Dictionary = current_skill["hold"]
	var at := float(hold.get("at", current_skill["windup"]))  # desde aquí espera; el resto del aviso es la descarga
	if _released or state_time < at:
		return false
	if hold_time < float(hold["max"]) and _slot_held(String(current_skill["slot"])):
		if hold_time == 0.0:
			_set_clip("hold")
		hold_time = minf(hold_time + delta, float(hold["max"]))
		state_time = at
		return true
	_released = true
	_set_clip("strike", class_kit.released())
	return false


func _slot_held(slot: String) -> bool:
	return bool(_actions.get(slot.to_lower(), false))


## Aplica el bonus de la carga justo al soltar: dano y alcance proporcionales a
## lo mantenido.
func _apply_hold_bonus() -> void:
	if not current_skill.has("hold") or hold_time <= 0.0:
		return
	var hold: Dictionary = current_skill["hold"]
	var fraction := clampf(hold_time / float(hold["max"]), 0.0, 1.0)
	if hold.has("full_on_hit") and fraction >= 0.99:
		current_skill["on_hit"] = (current_skill.get("on_hit", []) as Array) + (hold["full_on_hit"] as Array)
	if bool(hold.get("full_opens", false)) and fraction >= 0.99:
		current_skill["opens"] = true
	_attack_damage_mult *= 1.0 + fraction * float(hold["damage_bonus"])
	_range_mult = 1.0 + fraction * float(hold["range_bonus"])


## 0..1: cuanto lleva cargado el ataque actual (0 si no tiene `hold`).
func charge_fraction() -> float:
	if state != AttackState.WINDUP or not current_skill.has("hold"):
		return 0.0
	return clampf(hold_time / float(current_skill["hold"]["max"]), 0.0, 1.0)


## Alcance real del ataque actual, con el bonus de carga ya aplicado.
func attack_range_now() -> float:
	if current_skill.is_empty():
		return 0.0
	var base_range: float = float(current_skill["range"]) if current_skill.has("range") else float(current_skill.get("projectile", {}).get("range", 0.0))
	return base_range * _range_mult * (_floor_range_factor() if current_skill.has("projectile") else 1.0)


## Alcance de los proyectiles del jugador segun el modificador del piso (niebla: menos).
func _floor_range_factor() -> float:
	if world == null or world.layout == null or world.layout.modifier.is_empty():
		return 1.0
	return float(world.layout.modifier.get("player_range", 1.0))


func charges_left(slot: String) -> float:
	return float(charges.get(slot, 0.0))


func charges_max(slot: String) -> float:
	if not loadout.has(slot) or not (loadout[slot] as Dictionary).has("charges"):
		return 0.0
	return float((loadout[slot] as Dictionary)["charges"]["max"])


func _try_start_attack() -> void:
	if not alive or dodging or blocking or helpless():
		return
	if buffered_slot != "":
		var slot := buffered_slot
		if not loadout.has(slot):
			buffered_slot = ""
			buffer_timer = 0.0
		elif attack_cooldown_left(slot) <= 0.0:
			buffered_slot = ""
			buffer_timer = 0.0
			var reason := _afford_reason(slot)
			if reason.is_empty():
				_start_attack(slot)
				return
			skill_denied.emit(slot, reason)
	if _m1_held and loadout.has("M1") and attack_cooldown_left("M1") <= 0.0 and _afford_reason("M1").is_empty():
		_start_attack("M1")


## "" si se puede pagar la skill del slot; si no, el motivo ("resource" = Rage,
## "charge" = Ultimate Charge).
func _afford_reason(slot: String) -> String:
	if not loadout.has(slot):
		return "slot"
	var skill: Dictionary = loadout[slot]
	var why := class_kit.deny(slot)
	if not why.is_empty():
		return why
	if statuses.has("silence") and slot != "M1" and slot != "M2":
		return "silenced"
	if resource.get_current() < float(skill.get("cost", 0.0)) and not skill.has("spark_mult"):
		return "resource"
	if ultimate_charge < float(skill.get("charge", 0.0)):
		return "charge"
	if skill.has("charges") and float(charges.get(slot, 0.0)) < 1.0:
		return "charges"
	return ""


func _start_attack(slot: String) -> void:
	if state != AttackState.IDLE or not loadout.has(slot):
		return

	var recast := class_kit.recast(slot)
	current_skill = (loadout[slot] if recast.is_empty() else recast).duplicate(true)
	if current_skill.has("stealth_toggle") and is_hidden():
		# Volver a usar Stealth/Vanish estando oculto lo rompe (sin gastar).
		current_skill = {}
		_break_stealth()
		return
	if not current_skill.has("stealth_toggle"):
		_stealthy_opener = is_hidden() or sneaking
		_break_stealth()
	if current_skill.has("combo"):
		_apply_combo()
	_apply_heat()
	_apply_mage_rules()
	var cost := float(current_skill.get("cost", 0.0))
	if cost > 0.0:
		resource.consume(cost)
		resource_changed.emit(resource.get_current(), resource.max_amount)
	if current_skill.has("charges"):
		charges[slot] = maxf(0.0, float(charges.get(slot, 0.0)) - 1.0)
	hold_time = 0.0
	_released = false
	_touched = false
	_range_mult = 1.0
	_stance_spent = false
	var charge := float(current_skill.get("charge", 0.0))
	if charge > 0.0:
		ultimate_charge = maxf(0.0, ultimate_charge - charge)
		ultimate_changed.emit(ultimate_charge, WarriorKit.ULTIMATE_CHARGE_MAX)

	var cast_cfg: Dictionary = _ult_cfg().get("on_cast", {})
	if not cast_cfg.is_empty() and String(current_skill.get("slot", "")) != "ULTIMATE":
		_gain_ultimate(float(cast_cfg.get("flat", 0.0)) + cost * float(cast_cfg.get("per_cost", 0.0)))

	attack_aim = aim_dir
	state = AttackState.WINDUP
	state_time = 0.0
	_swing_tracker = {"resource": 0.0, "ult": 0.0}
	_strike_index = 0
	_cast_twists()
	_attack_damage_mult = float(current_skill["damage_mult"])
	if empower_mult > 1.0 and not current_skill.has("buff") and String(current_skill.get("shape", "cone")) != "self":
		_attack_damage_mult *= empower_mult
		_consume_empower()
	attack_point = position
	if String(current_skill.get("anchor", "self")) == "aim_leap":
		var landing := position + attack_aim * float(current_skill["leap_distance"])
		attack_point = world.resolve_position(landing, RADIUS) if world != null else landing
	elif String(current_skill.get("anchor", "self")) == "aim_point":
		var marked := position + attack_aim * float(current_skill["point_distance"])
		attack_point = world.resolve_position(marked, RADIUS) if world != null else marked

	if bool(current_skill.get("consumes_vengeful", false)) and vengeful_active:
		_attack_damage_mult *= 1.0 + float(WarriorKit.PASSIVE["bonus"])
		vengeful_active = false
		vengeful_until_tick = 0
		vengeful_changed.emit(false, 0.0)

	# Los basicos cuentan el cooldown desde que acaba el ataque; las demas skills,
	# desde que se lanzan.
	var cooldown_key := String(current_skill["id"])
	if String(current_skill["kind"]) == "basic":
		cooldowns[cooldown_key] = total_attack_duration(current_skill) + float(current_skill["cooldown"])
	else:
		# Suelo del 40 % del enfriamiento base: orbe de Ritmo + talentos + subclase no pueden dejar una skill en rafaga.
		var base_cooldown := float(SkillCatalog.skill(StringName(String(current_skill["id"]))).get("cooldown", current_skill["cooldown"]))
		cooldowns[cooldown_key] = maxf(float(current_skill["cooldown"]) * _talent_mult("cooldown_pct", 0.5), base_cooldown * 0.4)

	class_kit.started(current_skill)
	attack_state_changed.emit(state)
	attack_started.emit(current_skill, attack_aim)
	for role: String in ["ready", "stance", "strike"]:
		if (current_skill.get("clips", {}) as Dictionary).has(role):
			var raised := maxf(_raise_time, 0.0) if slot == "M2" and role == "ready" else 0.0
			_raise_time = -1.0
			state_time = raised
			_set_clip(role, raised)
			break


## Giros propios de las skills de subclase (campos opcionales del dato, ver docs/PLAN_SUBCLASES.md): al lanzar
## `hp_cost_pct` (gasta vida), `shield_pct` (escudo = % de la vida maxima, `shield_duration` s), `refund_mobility`
## (la movilidad vuelve al instante) y `force_crit` (el siguiente golpe es critico).
func _cast_twists() -> void:
	if current_skill.is_empty() or rule_mode != "pve":
		return
	var hp_cost := float(current_skill.get("hp_cost_pct", 0.0))
	if hp_cost > 0.0:
		health = maxf(1.0, health - max_health * hp_cost)
		health_changed.emit(health, max_health)
	var shield := float(current_skill.get("shield_pct", 0.0))
	if shield > 0.0:
		statuses.apply("shield", float(current_skill.get("shield_duration", 5.0)), max_health * shield)
	if bool(current_skill.get("refund_mobility", false)):
		cooldown_dodge = 0.0
	if bool(current_skill.get("force_crit", false)):
		_force_crit = true


## Giros al golpear: `lifesteal_pct` (cura un % del dano hecho), `kill_refund` (si mata, devuelve esa fraccion del
## enfriamiento) y `spread_status` ({id, duration, strength, radius}: si mata, el estado salta a los enemigos cercanos).
func _hit_twists(target: Object, skill: Dictionary, dealt: float) -> void:
	if rule_mode != "pve" or not alive:
		return
	var lifesteal := float(skill.get("lifesteal_pct", 0.0))
	if lifesteal > 0.0 and dealt > 0.0 and health < max_health:
		health = minf(max_health, health + dealt * lifesteal)
		health_changed.emit(health, max_health)
	if target.alive:
		return
	var refund := float(skill.get("kill_refund", 0.0))
	if refund > 0.0 and cooldowns.has(String(skill.get("id", ""))):
		cooldowns[String(skill["id"])] = float(cooldowns[String(skill["id"])]) * (1.0 - refund)
	if skill.has("spread_status") and world != null:
		var spec: Dictionary = skill["spread_status"]
		for other: Object in world.get_living_targets(self):
			if other != target and other.alive and other.has_method("apply_status") and other.position.distance_to(target.position) <= float(spec.get("radius", 90.0)):
				other.apply_status(String(spec["id"]), float(spec["duration"]), float(spec.get("strength", 0.0)), position)


## Origen de la zona del golpe: el punto marcado (aim_point) o el propio jugador.
func _hit_origin() -> Vector2:
	if String(current_skill.get("anchor", "self")) == "aim_point":
		return attack_point
	return position


## Apunta el golpe de la skill actual (cone, line o circle). Se resuelve cuando todos los jugadores se han movido
## (CombatWorld._land_hits), para que dos golpes del mismo tick valgan los dos. Los proyectiles no usan esta ruta.
func _resolve_attack_hit(strike_mult: float = 1.0) -> void:
	if current_skill.is_empty() or world == null:
		return
	var shape := String(current_skill.get("shape", "cone"))
	if shape == "projectile" or shape == "self":
		return
	if not current_skill.has("strikes") or _strike_index <= 0:
		_spawn_skill_zone()                 # una sola zona por lanzamiento aunque haya varios golpes
	_pending.append([current_skill, _attack_damage_mult * strike_mult, _range_mult, _hit_origin(), attack_aim, _swing_tracker])


## Los golpes de este tick con sus blancos: [[golpe, blancos], ...]. Aún no hace daño.
func gather_hits() -> Array:
	_check_run()
	var found: Array = []
	for blow: Array in _pending:
		var targets := _targets_in_shape(world.get_living_targets(self), blow[0], blow[2], blow[3], blow[4]).filter(_same_height)
		found.append([blow, targets])
	_pending = []
	return found


func land_hits(found: Array) -> void:
	for entry: Array in found:
		var blow: Array = entry[0]
		for target: Object in entry[1]:
			_apply_skill_hit(target, blow[0], float(blow[1]) * _zone_multiplier(target, blow), blow[5])


## Pasivas de los objetos unicos al golpear: Tajanombres marca tras N golpes seguidos; Colmillo Silente silencia al abrir desde el sigilo.
func _unique_passives_on_hit(target: Object, dealt: float) -> void:
	if dealt <= 0.0 or not target.alive:
		return
	if has_passive("scraped_name"):
		var name_cfg := UniqueRegistry.passive("scraped_name")
		_hit_streak += 1
		if _hit_streak >= int(name_cfg.get("streak", 4)) and tick >= int(_passive_ready.get("scraped_name", 0)) and target.get("marked_until") != null:
			target.marked_until = tick + int(float(name_cfg.get("mark_seconds", 4.0)) * 60.0)
			_passive_ready["scraped_name"] = tick + int(float(name_cfg.get("cooldown", 8.0)) * 60.0)
			_hit_streak = 0
			passive_triggered.emit("scraped_name")
	if _stealthy_opener:
		_stealthy_opener = false
		if has_passive("silent_fang") and tick >= int(_passive_ready.get("silent_fang", 0)) and target.has_method("apply_status"):
			var fang := UniqueRegistry.passive("silent_fang")
			target.apply_status("silence", float(fang.get("silence_seconds", 1.5)), 0.0, position)
			_passive_ready["silent_fang"] = tick + int(float(fang.get("cooldown", 10.0)) * 60.0)
			passive_triggered.emit("silent_fang")


## true si lleva equipado un objeto con la pasiva `id` (objetos unicos).
func has_passive(id: String) -> bool:
	for slot: String in equipment:
		var base := ItemCatalog.item(String((equipment[slot] as Dictionary).get("id", "")))
		if String(base.get("passive", "")) == id:
			return true
	return false


## Un golpe de `skill` contra `target` con multiplicador `mult`: critico, tirada de
## dano (fisico con arma o magico con Spell Power), XP si muere, recurso y carga de
## ultimate (con los topes de `tracker`) y la senal attack_hit.
func _apply_skill_hit(target: Object, skill: Dictionary, mult: float, tracker: Dictionary) -> void:
	if not target.alive and not target is PlayerSim:
		return                                      # cayó por otro golpe de este mismo tick
	skill["finished"] = false
	if bool(skill.get("harmless", false)):
		if skill.has("push") and target.has_method("push_from"):
			target.push_from(position, float(skill["push"]))
		return
	var rolled := {"mult": mult, "critical": _rng.randf() < stats.get_crit_chance() or _force_crit}
	_force_crit = false
	class_kit.roll_hit(target, skill, rolled)
	mult = rolled["mult"]
	var critical: bool = rolled["critical"]
	var roll: float = stats.roll_spell_damage(_rng) if String(skill.get("damage_type", "physical")) == "magic" else stats.roll_weapon_damage(_rng)
	var damage: float = roll * mult * (1.0 + statuses.strength("might") + statuses.strength("warcry")) * pvp_tuning("damage")
	if target is PlayerSim:   # solo entre jugadores: la habilidad (datos) y el cruce de clases (data/rules.json)
		damage *= float(skill.get("rival_mult", 1.0)) * versus_mult(target)
	var marked: Variant = target.get("marked_until")
	if marked != null and int(marked) > tick:
		damage *= float(UniqueRegistry.passive("scraped_name").get("mark_mult", 1.2))     # marcado por Tajanombres
	var behind := _is_behind(target)
	var bonus := 0.0
	if behind:
		bonus += float(class_def.get("backstab_bonus", 0.0))
	if statuses.has("backstab") and behind:
		bonus += statuses.strength("backstab")
		statuses.remove("backstab")
	if _opening_bonus > 0.0:
		bonus += _opening_bonus
		_opening_bonus = 0.0
	damage *= 1.0 + bonus
	var opened: bool = target.get("opening") != null and target.opening.left > 0.0
	if opened and skill.has("finisher"):
		damage *= 1.0 + float(skill["finisher"].get("damage_bonus", 0.0))
	damage *= _talent_damage_mult(target, behind) * traits.damage_mult(target)
	if skill.has("bonus_vs") and target.get("statuses") != null and (target.statuses as StatusSet).has(String(skill["bonus_vs"]["status"])):
		damage *= float(skill["bonus_vs"]["mult"])
	if skill.has("execute") and target.get("max_health") != null and float(target.health) <= float(target.max_health) * float(skill["execute"]["below"]):
		if bool(skill["execute"].get("kill", false)):
			if not (target.has_method("is_boss") and target.is_boss()):
				damage = float(target.health) + 1000.0
		else:
			damage *= float(skill["execute"]["mult"])
	if critical:
		damage *= CRIT_MULTIPLIER + float(_talent_bonus.get("crit_damage_pct", 0.0))
	# Un rival (PvP) recibe el golpe con su origen, para que el bloqueo y la esquiva funcionen como siempre.
	if target is EnemySim:
		target.incoming = skill                     # un duelista no se toma igual un básico que una habilidad
	var dealt: float = target.take_damage(damage, skill.get("from", position)) if target is PlayerSim else target.take_damage(damage)
	if dealt <= 0.0:
		return                                      # parado, esquivado o inmune: quien lo recibe ya ha avisado
	_touched = true
	var guarded: bool = target is PlayerSim and target.last_guard != ""
	dealt += _offhand_strike(target, damage, skill)
	_heal_on_hit(dealt)
	if target.alive and dealt > 0.0 and target.has_method("apply_status"):
		if venom_hits > 0:
			venom_hits -= 1
			target.apply_status("poison", 5.0, 6.0, position)
		elif String(class_def.get("passive", "")) == "shadow_venom" and level >= int(class_def.get("passive_level", 1)) and behind:
			target.apply_status("poison", 3.0, 3.0, position)
	_unique_passives_on_hit(target, dealt)
	_hit_twists(target, skill, dealt)
	skill["last_reaction"] = ""
	var winding: bool = target is EnemySim and target.state == EnemySim.State.TELEGRAPH
	var stunned_before: bool = target.statuses.is_stunned() if target.get("statuses") != null else false
	if not target.alive and target.has_method("xp_reward"):
		grant_kill_xp(target)
		_talent_on_kill()
		_orb_drop_on_kill(target)
		traits.fire("kill", {"target": target, "skill": skill, "behind": behind})
	elif dealt > 0.0 and skill.has("on_hit") and target.has_method("apply_status"):
		for effect: Dictionary in skill["on_hit"]:
			target.apply_status(String(effect["id"]), float(effect["duration"]), float(effect.get("strength", 0.0)), position)
	if target.alive and dealt > 0.0:
		if skill.has("push") and target.has_method("push_from"):
			target.push_from(position, float(skill["push"]))
		if opened and skill.has("finisher"):
			_finish(target, skill)
		elif bool(skill.get("opens", false)) and not guarded:
			_open_target(target)
		if skill.has("reel") and not guarded and target.has_method("reel"):
			target.reel(float(skill["reel"]))
		if target.get("statuses") != null and not stunned_before and target.statuses.is_stunned():
			skill["last_reaction"] = "interrupt" if winding else "stagger"

	var resource_left: float = float(skill["resource_cap"]) - float(tracker["resource"])
	var resource_gain := minf(float(skill["resource_gain"]), maxf(resource_left, 0.0))
	if resource_gain > 0.0:
		tracker["resource"] = float(tracker["resource"]) + resource_gain
		_gain_resource(resource_gain)

	var cfg: Dictionary = _ult_cfg()
	var ult_left: float = float(skill.get("ult_cap", 0.0)) - float(tracker["ult"])
	var ult_gain := minf(float(skill.get("ult_gain", 0.0)), maxf(ult_left, 0.0)) * float(cfg.get("hit_scale", 1.0))
	if ult_gain > 0.0:
		tracker["ult"] = float(tracker["ult"]) + ult_gain
		_gain_ultimate(ult_gain)
	_ult_extras_on_hit(cfg, target, skill, critical)
	skill["guarded"] = guarded
	class_kit.after_hit(target, skill, dealt, critical)
	traits.fire("hit", {"target": target, "skill": skill, "behind": behind})

	last_combat_tick = tick
	attack_hit.emit(skill, target, dealt, critical, target.position)


## Abre a un rival; `always` (parry en PvE) salta su inmunidad.
func _open_target(target: Object, always := false) -> void:
	if target.has_method("open"):
		var suffix := "_pvp" if rule_mode == "pvp" else ""
		target.open(CombatTuning.value("player", "open_seconds" + suffix), CombatTuning.value("player", "open_immunity" + suffix),
				always and rule_mode != "pvp")


## Un remate acierta a un abierto: gasta el estado y cobra su premio.
func _finish(target: Object, skill: Dictionary) -> void:
	var prize: Dictionary = skill["finisher"]
	skill["finished"] = true
	target.opening.consume(CombatTuning.value("player", "open_rest"))
	var id := String(skill["id"])
	if prize.has("cooldown_mult") and cooldowns.has(id):
		cooldowns[id] = float(cooldowns[id]) * float(prize["cooldown_mult"])
	var extra := int(skill.get("extra_spins", 0))
	if prize.has("extra_spins") and extra < int(prize["max_extra"]):
		skill["extra_spins"] = extra + 1
		skill["strikes"]["count"] = int(skill["strikes"]["count"]) + 1
		skill["active"] = float(skill["active"]) + float(skill["strikes"]["interval"])


## Reglas de carga de la ultimate: las de la subclase elegida (solo en aventura) o, si no hay, las de la clase.
func _ult_cfg() -> Dictionary:
	if subclass != "" and rule_mode == "pve":
		var own: Variant = TalentCatalog.subclass(class_id, subclass).get("ult_charge")
		if own is Dictionary and not (own as Dictionary).is_empty():
			return own
	return class_def.get("ult_charge", {})


## Texto de como se carga la ultimate (subclase o clase), para el libro de skills.
func ult_charge_text() -> String:
	return String(_ult_cfg().get("_doc", ""))


## Cada clase carga su ultimate a su manera (`ult_charge` en la clase): el guerrero con golpes y
## castigo recibido, el picaro esquivando y rematando envenenados, el mago lanzando hechizos y el
## arquero con aciertos a larga distancia y criticos.
func _ult_extras_on_hit(cfg: Dictionary, target: Object, skill: Dictionary, critical: bool) -> void:
	if cfg.is_empty() or String(skill.get("slot", "")) == "ULTIMATE":
		return
	var extra := 0.0
	if critical:
		extra += float(cfg.get("on_crit", 0.0))
	if target.get("statuses") != null and target.statuses.has("poison"):
		extra += float(cfg.get("on_poisoned", 0.0))
	var far: Dictionary = cfg.get("far_hit", {})
	if not far.is_empty() and target.position.distance_to(position) >= float(far["distance"]):
		extra += float(far["amount"])
	# Reglas de subclase: golpear a quien tiene un estado, a un enemigo sano, por la espalda o estando oculto.
	var on_status: Dictionary = cfg.get("on_status", {})
	if not on_status.is_empty() and target.get("statuses") != null:
		for status_id: String in on_status:
			if (target.statuses as StatusSet).has(status_id):
				extra += float(on_status[status_id])
	if float(cfg.get("on_full_health", 0.0)) > 0.0 and target.get("max_health") != null and float(target.health) >= float(target.max_health) * 0.9:
		extra += float(cfg["on_full_health"])
	if float(cfg.get("on_behind", 0.0)) > 0.0 and _is_behind(target):
		extra += float(cfg["on_behind"])
	if float(cfg.get("on_concealed", 0.0)) > 0.0 and statuses.has("concealed"):
		extra += float(cfg["on_concealed"])
	if not target.alive:
		extra += float(cfg.get("on_kill", 0.0))
	if extra > 0.0:
		_gain_ultimate(extra)


func _gain_ultimate_class(kind: String, base: float) -> void:
	var cfg: Dictionary = _ult_cfg()
	var value := base * float(cfg.get("hit_scale", 1.0)) if kind == "hit" else base
	if value > 0.0:
		_gain_ultimate(value)


## Impacto de un proyectil (llamado por ProjectileSim). `scale` reduce el dano
## de las explosiones respecto al impacto directo.
func projectile_hit(projectile: Object, target: Object, scale: float = 1.0) -> void:
	_apply_skill_hit(target, projectile.skill, float(projectile.damage_mult) * scale, projectile.tracker)


## Multiplicador por zona: las skills con center_radius pegan mas fuerte al
## centro (War God's Descent).
func _zone_multiplier(target: Object, blow: Array) -> float:
	var skill: Dictionary = blow[0]
	if skill.has("center_radius") and target.position.distance_to(blow[3]) <= float(skill["center_radius"]):
		return float(skill["center_mult"])
	return 1.0


## Objetivos dentro de la forma de la skill, con el limite max_targets
## (los mas cercanos primero). Mantiene el orden original si no hay limite.
func _targets_in_shape(candidates: Array, skill: Dictionary, range_mult: float, origin: Vector2, aim: Vector2) -> Array:
	var shape := String(skill.get("shape", "cone"))
	var attack_range := float(skill["range"]) * range_mult
	var hits: Array = []
	for target: Object in candidates:
		var to_target: Vector2 = target.position - origin
		var distance := to_target.length()
		# Un enemigo justo encima del jugador (distancia 0, p. ej. empujado contra una esquina) tambien recibe el golpe: antes se
		# descartaba y el combate quedaba bloqueado sin que nadie hiciera dano (atasco del bot en el piso 20).
		if distance > attack_range + target.radius:
			continue
		if shape == "cone":
			if absf(rad_to_deg(aim.angle_to(to_target))) > float(skill["arc"]) * 0.5:
				continue
		elif shape == "line":
			var along := to_target.dot(aim)
			var across := absf(to_target.cross(aim))
			if along < 0.0 or along > attack_range + target.radius:
				continue
			if across > float(skill["width"]) * 0.5 + target.radius:
				continue
		# circle: basta con estar a menos de range + radio.
		hits.append(target)
	var limit := int(skill.get("max_targets", 0))
	if limit > 0 and hits.size() > limit:
		hits.sort_custom(func(a: Object, b: Object) -> bool:
			return a.position.distance_squared_to(origin) < b.position.distance_squared_to(origin))
		hits = hits.slice(0, limit)
	return hits


func _update_movement(delta: float) -> void:
	if not alive:
		velocity = Vector2.ZERO
		return
	if class_kit.move(delta):
		return
	if dodging:
		_move_dodge(delta)
		return
	if state == AttackState.WINDUP and String(current_skill.get("anchor", "self")) == "aim_leap":
		_move_leap(delta)
		return
	_update_sneak()
	if state == AttackState.ACTIVE and current_skill.has("run"):
		velocity = attack_aim * SkillForm._info(current_skill["clips"]["run"], "speed") * PX_PER_METER
		position = world.resolve_position(position + velocity * delta, RADIUS) if world != null else position + velocity * delta
		return
	var factor := (0.0 if opening.helpless > 0.0 else 1.0) * _movement_factor() * statuses.speed_mult() * (0.5 if blocking else 1.0) * (SNEAK_SPEED if sneaking else 1.0)
	var desired := move_input * MOVE_SPEED * factor
	var rate := ACCELERATION if move_input.length_squared() > 0.0001 else FRICTION
	velocity = velocity.move_toward(desired, rate * delta)
	if velocity.length_squared() < 0.01:
		velocity = Vector2.ZERO
	position += velocity * delta + _clip_travel(delta)
	if world != null:
		position = world.resolve_position(position, RADIUS)


## Avance que pide la animación en este tick (px). Con las piernas andando manda el jugador, no el clip.
func _clip_travel(delta: float) -> Vector2:
	if _clip.is_empty() or state == AttackState.IDLE:
		return Vector2.ZERO
	var before := WarriorAnims.travel(_clip, _clip_time)
	_clip_time += delta
	if move_input.length_squared() > 0.01 and (bool(WarriorAnims.clips()[_clip]["upper"]) or _legs_free()):
		return Vector2.ZERO
	var step := (WarriorAnims.travel(_clip, _clip_time) - before) * PX_PER_METER
	return attack_aim * minf(step, _room_ahead()) if step > 0.0 else attack_aim * step


## Lo que un golpe puede avanzar sin echarse encima del rival de delante: se pelea a la distancia de la espada larga.
func _room_ahead() -> float:
	var room := INF
	if world != null:
		for target: Object in world.get_living_targets(self):
			var to: Vector2 = target.position - position
			if absf(attack_aim.angle_to(to)) < deg_to_rad(40.0) and _same_height(target):
				room = minf(room, maxf(0.0, to.length() - float(class_def.get("strike_gap", STRIKE_GAP))))
	return room


## Descanso en una hoguera: cura `fraction` de la vida maxima (y vuelve el recurso de clase a la mitad).
func rest(fraction: float) -> void:
	if not alive:
		return
	health = minf(max_health, health + max_health * fraction)
	health_changed.emit(health, max_health)


## Salto de las skills aim_leap: recorre la distancia hasta attack_point durante
## el windup, ignorando el input de movimiento.
func _move_leap(delta: float) -> void:
	var speed: float = float(current_skill["leap_distance"]) / maxf(float(current_skill["windup"]), 0.001)
	var target := position.move_toward(attack_point, speed * delta)
	position = world.swept_position(position, target, RADIUS) if world != null else target       # no atraviesa muros ni obstaculos
	velocity = Vector2.ZERO


## La carga (guerrero): aturde a cada enemigo que toca durante el desplazamiento.
func _charge_hits(mob: Dictionary) -> void:
	for target: Object in world.get_living_targets(self):
		if _dodge_hit.has(target.get_instance_id()):
			continue
		if target.position.distance_to(position) > RADIUS + float(target.radius) + 8.0:
			continue
		_dodge_hit[target.get_instance_id()] = true
		if target.has_method("apply_status"):
			target.apply_status("stun", float(mob["stun_on_hit"]), 0.0)
		var dealt: float = target.take_damage(stats.roll_weapon_damage(_rng) * float(mob.get("damage_mult", 0.6)))
		if not target.alive and target.has_method("xp_reward"):
			grant_kill_xp(target)
		_gain_ultimate_class("hit", float(mob.get("ult_gain", 4.0)))
		last_combat_tick = tick
		attack_hit.emit({"id": "charge", "slot": "MOBILITY", "kind": "skill"}, target, dealt, false, target.position)


## Un paso de la esquiva. Ocupa exactamente `duration` segundos y recorre
## `distance` px; el tick que cumple la duracion es el ultimo con movimiento de
## esquiva y ahi termina.
func _move_dodge(delta: float) -> void:
	var mob := mobility()
	var is_blink := _is_teleporting(mob)
	var dodge_speed: float = float(mob["distance"]) / float(mob["duration"])
	velocity = Vector2.ZERO if is_blink else dodge_dir * dodge_speed
	position += velocity * delta
	if world != null:
		if not is_blink:
			position = world.resolve_position(position, RADIUS)
		if mob.has("stun_on_hit"):
			_charge_hits(mob)
	if dodge_time >= float(mob["duration"]) - 0.0001:
		dodging = false
		velocity = dodge_dir * MOVE_SPEED if move_input.length_squared() > 0.0001 else Vector2.ZERO
		dodge_ended.emit()


## Clases de distancia (`caster` en su dato: arquero y mago): castean sus skills y el basico y se quedan quietos mientras cargan.
func is_caster() -> bool:
	return bool(class_def.get("caster", false))


## Progreso (0-1) del casteo en curso; -1 si no hay casteo con barra (no es clase de distancia, el golpe es casi instantaneo o ya salio).
func cast_progress() -> float:
	if not is_caster() or state != AttackState.WINDUP or current_skill.is_empty():
		return -1.0
	var windup := float(current_skill["windup"])
	if windup < CAST_BAR_MIN:
		return -1.0
	return clampf(state_time / windup, 0.0, 1.0)


## Tope de velocidad (fraccion de la normal) entre disparos en PvE: `after_cast_move_cap` en el dato de la clase (el mago lo trae; sin dato no hay tope).
func _cast_move_cap() -> float:
	if rule_mode != "pve":
		return 1.0                  # en PvP (stats normalizados, ver DuelLab) no se frena: el kiteo solo se castiga contra enemigos del juego
	return float(class_def.get("after_cast_move_cap", 1.0))


func _movement_factor() -> float:
	if state == AttackState.IDLE or current_skill.is_empty() or _legs_free():
		return 1.0
	var move: Dictionary = current_skill["move"]
	if state == AttackState.WINDUP:
		if is_caster():
			return 0.0                          # casteando: parado
		return float(move["windup"])
	# Los lanzadores tampoco corren a medio gas entre disparos: kitear spameando el basico era imbatible (D: casteo).
	if state == AttackState.ACTIVE:
		return minf(float(move["active"]), _cast_move_cap())
	return minf(float(move["recovery"]), _cast_move_cap())


func _gain_ultimate(amount: float) -> void:
	amount *= 1.0 + float(_talent_bonus.get("ult_charge_pct", 0.0))
	var before := ultimate_charge
	ultimate_charge = minf(ultimate_charge + amount, WarriorKit.ULTIMATE_CHARGE_MAX)
	if is_equal_approx(before, ultimate_charge):
		return
	ultimate_changed.emit(ultimate_charge, WarriorKit.ULTIMATE_CHARGE_MAX)
	if before < WarriorKit.ULTIMATE_CHARGE_MAX and ultimate_charge >= WarriorKit.ULTIMATE_CHARGE_MAX:
		ultimate_ready.emit()


func ultimate_ready_now() -> bool:
	return ultimate_charge >= WarriorKit.ULTIMATE_CHARGE_MAX


func _gain_resource(amount: float) -> void:
	var before := resource.get_current()
	resource.generate(amount)
	if not is_equal_approx(before, resource.get_current()):
		resource_changed.emit(resource.get_current(), resource.max_amount)


## Mantenimiento por tick: caduca la pasiva y las mejoras, y mueve el recurso segun
## la clase (Rage decae fuera de combate; Energy y Mana se regeneran).
func _update_resource(delta: float) -> void:
	if vengeful_active and tick >= vengeful_until_tick:
		vengeful_active = false
		vengeful_changed.emit(false, 0.0)
	if empower_mult > 1.0 and tick >= empower_until_tick:
		_consume_empower()

	if resource_kind == "focus":
		return  # la concentración solo se mueve con las reglas de la clase
	if resource_kind == "rage":
		if resource.get_current() <= 0.0:
			return
		var grace_ticks := int(RAGE_DECAY_GRACE * 60.0)
		if tick - last_combat_tick > grace_ticks:
			var before := resource.get_current()
			resource.current_amount = maxf(0.0, before - RAGE_DECAY_PER_SECOND * delta)
			if not is_equal_approx(before, resource.get_current()):
				resource_changed.emit(resource.get_current(), resource.max_amount)
		return
	if resource.current_amount < resource.max_amount:
		var before := resource.current_amount
		var regen := float(class_def["resource"]["regen_per_second"])
		if rule_mode != "pve" and class_def["resource"].has("regen_per_second_pvp"):
			regen = float(class_def["resource"]["regen_per_second_pvp"])   # PvP normalizado: sin el freno de mana del PvE (DuelLab)
		if tick - last_combat_tick > 180 and class_def["resource"].has("regen_out_of_combat"):
			regen = float(class_def["resource"]["regen_out_of_combat"])
		resource.generate(regen * delta)
		if not is_equal_approx(before, resource.current_amount):
			resource_changed.emit(resource.get_current(), resource.max_amount)


func take_damage(amount: float, source_position: Vector2 = Vector2.ZERO, is_dot: bool = false) -> float:
	if not alive or amount <= 0.0:
		return 0.0
	last_guard = ""
	if (is_invulnerable() or class_kit.untouchable()) and not is_dot:
		last_guard = "evade"
		class_kit.evaded(source_position)
		traits.fire("evade")
		attack_evaded.emit(source_position)
		_gain_ultimate(float(_ult_cfg().get("on_evade", 0.0)))
		return 0.0
	if not is_dot and z > MELEE_REACH_Z:
		last_guard = "evade"
		attack_evaded.emit(source_position)
		return 0.0
	if not is_dot and _stance_blocks(source_position):
		last_guard = "stance"
		_block_with_stance(source_position)
		return 0.0
	if blocking and not is_dot and _block_covers(source_position):
		last_guard = "block"
		var left := _resolve_block(amount, source_position)
		if left < 0.0:
			return 0.0
		amount = left

	var reduced := statuses.absorb(amount * (1.0 - armor_reduction()) * (1.0 + statuses.strength("curse")) * _talent_mult("damage_taken_pct", 0.3))
	if statuses.has("manashield") and reduced > 0.0 and resource.get_current() > 0.0:
		# Mana Shield: el mana absorbe parte del dano (1 de mana por 1 de dano).
		var soaked := minf(reduced * statuses.strength("manashield"), resource.get_current())
		resource.consume(soaked)
		resource_changed.emit(resource.get_current(), resource.max_amount)
		reduced -= soaked
	if reduced <= 0.0:
		return 0.0
	var dealt := minf(reduced, health)
	if dealt >= health and has_passive("last_breath") and not _passives_used.has("last_breath"):
		# Ultimo aliento: una vez por piso, un golpe mortal te deja en 1 de vida y un escudo breve.
		_passives_used["last_breath"] = true
		var breath := UniqueRegistry.passive("last_breath")
		dealt = maxf(health - 1.0, 0.0)
		statuses.apply("shield", float(breath.get("shield_seconds", 1.5)), max_health * float(breath.get("shield_fraction", 0.15)))
		passive_triggered.emit("last_breath")
	damage_taken_floor += dealt
	if not is_dot and dealt > 0.0:
		_hit_streak = 0
	_hit_breaks_stealth()
	health -= dealt

	if resource_kind == "rage" and not is_dot:
		var percent_lost := (dealt / max_health) * 100.0
		_gain_resource(clampf(percent_lost, RAGE_TAKEN_MIN, RAGE_TAKEN_CAP))
	last_combat_tick = tick
	if not is_dot:
		var taken_cfg: Dictionary = _ult_cfg()
		_gain_ultimate(clampf((dealt / max_health) * 100.0 * float(taken_cfg.get("on_taken_per_percent", 0.0)), 0.0, float(taken_cfg.get("on_taken_cap", 10.0))))



	health_changed.emit(health, max_health)
	if dealt > 0.0 and not is_dot:
		kill_streak = 0                                  # recibir un golpe corta la racha
		streak_left = 0.0
	damage_taken.emit(dealt, source_position, is_dot)
	if dealt > 0.0 and not is_dot:
		traits.fire("hurt")
	class_kit.damaged(dealt, is_dot)

	if health <= 0.0:
		health = 0.0
		alive = false
		dodging = false
		state = AttackState.IDLE
		current_skill = {}
		velocity = Vector2.ZERO
		died.emit()

	return dealt


## Verdadero durante la ventana de i-frames de la esquiva.
func is_invulnerable() -> bool:
	if not dodging:
		return false
	var mob := mobility()
	return dodge_time >= float(mob["iframe_start"]) and dodge_time < float(mob["iframe_end"])


func dodge_cooldown_left() -> float:
	return cooldown_dodge


func dodge_cooldown_total() -> float:
	return float(mobility()["cooldown"])


## Verdadero mientras la postura del Special esta abierta (y no ha bloqueado aun).
func stance_active() -> bool:
	return state == AttackState.ACTIVE and current_skill.has("stance") and not _stance_spent


## Una fuente real (distinta de Vector2.ZERO) dentro del arco frontal de la
## postura, segun hacia donde apunta el jugador, es bloqueada.
func _stance_blocks(source_position: Vector2) -> bool:
	if not stance_active() or source_position == Vector2.ZERO:
		return false
	var toward := source_position - position
	if toward.length_squared() < 0.0001:
		return true
	return absf(rad_to_deg(aim_dir.angle_to(toward))) <= float(current_skill["stance"]["arc"]) * 0.5 + 0.01


## Anula el golpe, gira hacia quien lo lanzo y devuelve el contraataque con la
## forma de la skill. Despues recupera mas rapido que si la postura expira.
func _block_with_stance(source_position: Vector2) -> void:
	_stance_spent = true
	var toward := source_position - position
	if toward.length_squared() > 0.0001:
		attack_aim = toward.normalized()
	if (current_skill.get("clips", {}) as Dictionary).has("strike"):
		# La respuesta es un golpe con su propia animación, no un daño instantáneo.
		attack_countered.emit(source_position)
		current_skill.erase("stance")
		SkillForm.time_strike(current_skill)
		state = AttackState.WINDUP
		state_time = 0.0
		attack_state_changed.emit(state)
		_set_clip("strike")
		return
	attack_blocked.emit(source_position)
	_resolve_attack_hit()
	var empower: Dictionary = current_skill["stance"].get("empower", {})
	if not empower.is_empty():
		_apply_buff(float(empower["mult"]), float(empower["duration"]))
	current_skill["recovery"] = float(current_skill["stance"]["counter_recovery"])
	state = AttackState.RECOVERY
	state_time = 0.0
	attack_state_changed.emit(state)


## Cambia de clase (solo en reposo). Cada clase conserva su propio nivel, XP y
## loadout: volver a una clase la deja como estaba. Es la misma simulacion, con
## otro recurso, otros stats y otras skills; las senales siguen conectadas.
func switch_class(new_class_id: String) -> String:
	if not ClassCatalog.has_class(new_class_id):
		return "unknown"
	if new_class_id == class_id:
		return ""
	if not can_edit_loadout():
		return "busy"
	_save_progress()
	_activate_class(new_class_id)
	return ""


## Deja `new_class_id` como clase activa con su nivel, XP y loadout guardados en
## `progress` (o los de un personaje nuevo si no hay).
func _activate_class(new_class_id: String) -> void:
	_set_class_data(new_class_id)
	var saved: Dictionary = progress.get(class_id, {})
	level = int(saved.get("level", 1))
	xp = int(saved.get("xp", 0))
	equipment = {}
	for slot: String in saved.get("equipment", {}):
		var piece: Variant = (saved["equipment"] as Dictionary)[slot]
		if ItemCatalog.is_valid_item(piece) and ItemCatalog.fits_slot(String(piece["id"]), slot) and ItemCatalog.can_equip_base(String(piece["id"]), class_id):
			equipment[slot] = ItemCatalog.normalized(piece)
	talents = {}
	for id: String in _as_dict(saved.get("talents")):
		var entry := TalentCatalog.node(class_id, id)
		if not entry.is_empty() and String(entry["kind"]) != "root" and _as_int((saved["talents"] as Dictionary)[id], 0) > 0:
			talents[id] = 1
	subclass = String(saved.get("subclass", "")) if not TalentCatalog.subclass(class_id, String(saved.get("subclass", ""))).is_empty() else ""
	_sanitize_hands()
	if not saved.has("equipment"):
		_grant_dual_wield_starter()                 # personaje nuevo de una clase de doble arma (Picaro): segunda arma de inicio
	_build_stats()
	resource.resource_name = String(class_def["resource"]["name"])
	resource.max_amount = float(class_def["resource"]["max"])
	loadout = {}
	charges = {}
	orb_sockets = {}
	for orb_slot: String in _as_dict(saved.get("orbs")):
		if OrbCatalog.slots().has(orb_slot) and OrbCatalog.has(String(saved["orbs"][orb_slot])):
			orb_sockets[orb_slot] = String(saved["orbs"][orb_slot])
	if saved.has("loadout"):
		for slot: String in saved["loadout"]:
			var id := StringName(String(saved["loadout"][slot]))
			if _equip_reason(slot, id).is_empty():
				_equip_internal(slot, SkillCatalog.skill(id))
	else:
		_auto_equip(_ids_unlocked_between(0, level))
	_ensure_subclass_ultimate()
	reset(position)
	class_changed.emit(class_id)
	loadout_changed.emit()
	xp_changed.emit(xp, xp_to_next(), level)


## Modo de reglas (data/rules.json): "pve" es la aventura; "pvp" normaliza al personaje.
var rule_mode: String = "pve"
## Estado de la aventura guardado mientras se juega una partida normalizada.
var _pve_state: Dictionary = {}


## Cambia de modo de reglas. En PvP el personaje se sustituye por uno normalizado de la misma clase (nivel
## fijo, sin equipo ni consumibles ni skills de mundo); al volver a "pve" se restaura la aventura tal cual.
func enter_rules(mode: String) -> String:
	if not RuleSet.has_mode(mode):
		return "unknown"
	if mode == rule_mode:
		return ""
	if rule_mode == "pve":
		_pve_state = export_state()
	rule_mode = mode
	var rules := RuleSet.rules(mode)
	if not bool(rules["normalized"]):
		import_state(_pve_state)
		_pve_state = {}
		return ""
	progress = {}
	learned_skills = []
	orbs_owned = {}
	orb_sockets = {}
	consumables = {}
	progress[class_id] = {"level": int(rules["level"]), "xp": 0, "equipment": {}}
	_activate_class(class_id)
	return ""


## Multiplicador de equilibrio PvP de esta clase ("health" o "damage"); 1.0 fuera de PvP.
func pvp_tuning(key: String) -> float:
	if not tuning_override.is_empty():
		return float(tuning_override.get(key, 1.0))
	if rule_mode == "pve":
		return 1.0
	var tuning: Dictionary = RuleSet.rules(rule_mode).get("class_tuning", {})
	return float((tuning.get(class_id, {}) as Dictionary).get(key, 1.0))


## class_tuning.<clase>.vs.<rival>: multiplicador de daño contra esa clase en concreto (ver tools/sim_duels.gd).
func versus_mult(target: Object) -> float:
	var tuning: Dictionary = RuleSet.rules(rule_mode).get("class_tuning", {})
	var versus: Dictionary = (tuning.get(class_id, {}) as Dictionary).get("vs", {})
	return float(versus.get(target.class_id, 1.0))


func rule(key: String) -> bool:
	return bool(RuleSet.rules(rule_mode).get(key, true))


## Estado que se guarda en disco: la clase activa y el nivel, XP y loadout de cada
## clase.
func export_state() -> Dictionary:
	if rule_mode != "pve" and not _pve_state.is_empty():
		return _pve_state.duplicate(true)      # en una partida normalizada no se guarda nada del personaje de arena
	_save_progress()
	return {"orbs": orbs_owned.duplicate(), "class_id": class_id, "progress": progress.duplicate(true), "bag": bag.duplicate(true), "gold": gold, "materials": materials.duplicate(), "consumables": consumables.duplicate(), "flask": flask_charges, "crafting": {"skill": crafting_skill.duplicate(), "known": known_recipes.duplicate(), "queue": craft_queue.duplicate(true), "serial": craft_serial}, "bank": bank.duplicate(true), "bounties": bounties.duplicate(true), "bounty_serial": bounty_serial, "bounties_done": bounties_done, "learned": learned_skills.duplicate(), "character": {"name": character_name, "appearance": appearance.duplicate(), "created": character_created}}


## Restaura un estado guardado (sin comprobar si se puede editar el loadout).
## Una entrada de la cola guardada, saneada, o {} si esta rota (receta/producto desconocidos, tiempos invalidos).
func _valid_craft_entry(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var entry: Dictionary = raw
	var recipe := RecipeCatalog.recipe(String(entry.get("recipe_id", "")))
	var product: Variant = entry.get("product")
	if recipe.is_empty() or not (product is Dictionary) or not (entry.get("started") is float or entry.get("started") is int) or not (entry.get("ready") is float or entry.get("ready") is int):
		return {}
	var tier := _as_int(entry.get("tier"), 0)
	if tier < 1 or tier > MaterialCatalog.tier_count() or float(entry["ready"]) < float(entry["started"]):
		return {}
	var clean_product: Dictionary = {}
	if (product as Dictionary).has("item") and ItemCatalog.is_valid_item(product["item"]):
		clean_product = {"item": ItemCatalog.normalized(product["item"])}
	elif (product as Dictionary).has("consumable") and ConsumableCatalog.has(String(product["consumable"])):
		clean_product = {"consumable": String(product["consumable"])}
	elif (product as Dictionary).has("orb") and OrbCatalog.has(String(product["orb"])):
		clean_product = {"orb": String(product["orb"])}
	elif (product as Dictionary).has("material") and MaterialCatalog.is_valid(String(product["material"])):
		clean_product = {"material": String(product["material"]), "amount": maxi(_as_int(product.get("amount"), 1), 1)}
	if clean_product.is_empty():
		return {}
	var clean := {"id": maxi(_as_int(entry.get("id"), 0), 1), "recipe_id": String(recipe["id"]), "station": String(recipe["station"]), "tier": tier, "started": float(entry["started"]), "ready": float(entry["ready"]),
		"skill_up": bool(entry.get("skill_up", false)), "difficulty": String(entry.get("difficulty", "orange")), "product": clean_product}
	if bool(entry.get("commission", false)):
		clean["commission"] = true
		clean["town_price"] = clampf(float(entry.get("town_price", 1.0)), 0.85, 1.5)
	return clean


func import_state(data: Dictionary) -> void:
	var saved := _as_dict(data.get("progress"))
	progress = {}
	for id: String in saved:
		if ClassCatalog.has_class(id) and saved[id] is Dictionary:
			progress[id] = (saved[id] as Dictionary).duplicate(true)
	gold = maxi(_as_int(data.get("gold"), 0), 0)
	consumables = {}
	var saved_consumables := _as_dict(data.get("consumables"))
	for id: String in saved_consumables:
		if ConsumableCatalog.has(id) and _as_int(saved_consumables[id], 0) > 0:
			consumables[id] = mini(_as_int(saved_consumables[id], 0), ConsumableCatalog.stack_limit(id))
	bank = []
	for piece: Variant in _as_array(data.get("bank")):
		if ItemCatalog.is_valid_item(piece) and bank.size() < BANK_SIZE:
			bank.append(ItemCatalog.normalized(piece))
	potion_cooldowns = {}
	crafting_skill = {}
	known_recipes = []
	var saved_crafting := _as_dict(data.get("crafting"))
	for station: String in _as_dict(saved_crafting.get("skill")):
		if RecipeCatalog.station_ids().has(station) or MaterialCatalog.GATHER_SKILL_NAMES.has(station):
			crafting_skill[station] = clampi(_as_int((saved_crafting["skill"] as Dictionary)[station], 1), 1, RecipeCatalog.MAX_SKILL)
	for recipe_id: Variant in _as_array(saved_crafting.get("known")):
		if not RecipeCatalog.recipe(String(recipe_id)).is_empty() and not known_recipes.has(String(recipe_id)):
			known_recipes.append(String(recipe_id))
	craft_queue = []
	craft_serial = maxi(_as_int(saved_crafting.get("serial"), 0), 0)
	for raw: Variant in _as_array(saved_crafting.get("queue")):
		var entry := _valid_craft_entry(raw)
		if not entry.is_empty():
			craft_queue.append(entry)
			craft_serial = maxi(craft_serial, int(entry["id"]))
	flask_charges = clampi(_as_int(data.get("flask"), ConsumableCatalog.flask_charges()), 0, ConsumableCatalog.flask_charges())
	bounties = []
	for entry: Variant in _as_array(data.get("bounties")):
		if entry is Dictionary and (entry as Dictionary).has("template") and (entry as Dictionary).has("count") and (entry as Dictionary).has("progress"):
			bounties.append((entry as Dictionary).duplicate(true))
	bounty_serial = maxi(_as_int(data.get("bounty_serial"), 0), 0)
	bounties_done = maxi(_as_int(data.get("bounties_done"), 0), 0)
	orbs_owned = {}
	var saved_orbs := _as_dict(data.get("orbs"))
	for orb_id: String in saved_orbs:
		if OrbCatalog.has(orb_id) and _as_int(saved_orbs[orb_id], 0) > 0:
			orbs_owned[orb_id] = _as_int(saved_orbs[orb_id], 0)
	learned_skills = []
	for id: Variant in _as_array(data.get("learned")):
		if SkillCatalog.skill(StringName(String(id))).get("world", false) and not learned_skills.has(String(id)):
			learned_skills.append(String(id))
	var saved_character := _as_dict(data.get("character"))
	character_name = str(saved_character.get("name", "Despierto"))
	appearance = _as_dict(saved_character.get("appearance")).duplicate()
	character_created = bool(saved_character.get("created", false))
	materials = {}
	var saved_materials := _as_dict(data.get("materials"))
	for id: String in saved_materials:
		if MaterialCatalog.is_valid(id) and _as_int(saved_materials[id], 0) > 0:
			materials[id] = _as_int(saved_materials[id], 0)
	bag = []
	for piece: Variant in _as_array(data.get("bag")):
		if ItemCatalog.is_valid_item(piece) and bag.size() < ItemCatalog.bag_size():
			bag.append(ItemCatalog.normalized(piece))
	var target := str(data.get("class_id", "warrior"))
	_activate_class(target if ClassCatalog.has_class(target) else "warrior")


static func _as_dict(value: Variant) -> Dictionary:
	return (value as Dictionary) if value is Dictionary else {}


static func _as_array(value: Variant) -> Array:
	return (value as Array) if value is Array else []


static func _as_int(value: Variant, fallback: int) -> int:
	if value is int or value is float:
		return int(value)
	if value is String and (value as String).is_valid_int():
		return int(value)
	return fallback


func _save_progress() -> void:
	var equipped: Dictionary = {}
	for slot: String in loadout:
		equipped[slot] = String((loadout[slot] as Dictionary)["id"])
	progress[class_id] = {"level": level, "xp": xp, "loadout": equipped, "equipment": equipment.duplicate(true), "talents": talents.duplicate(), "subclass": subclass, "orbs": orb_sockets.duplicate()}


# --- Inventario y equipo ------------------------------------------------------


## Suma de los stats del equipo puesto.
func gear_stats() -> Dictionary:
	var total: Dictionary = {}
	for slot: String in equipment:
		for stat: String in (equipment[slot] as Dictionary)["stats"]:
			if slot == "offhand" and (stat == "weapon_min" or stat == "weapon_max"):
				continue                                    # el dano del arma de la mano izquierda es del segundo golpe, no de la base
			total[stat] = float(total.get(stat, 0.0)) + float((equipment[slot] as Dictionary)["stats"][stat])
	return total


func bag_has_room() -> bool:
	return bag.size() < ItemCatalog.bag_size()


## Guarda un item en la mochila; si no cabe, avisa con bag_full y lo pierde.
func add_item(item: Dictionary) -> bool:
	if bag.size() >= ItemCatalog.bag_size():
		bag_full.emit(item)
		return false
	bag.append(item)
	item_gained.emit(item)
	inventory_changed.emit()
	return true


## Motivo por el que no se puede equipar el item de la mochila (o "" si se puede).
func equip_reason(index: int, target_slot: String = "") -> String:
	if index < 0 or index >= bag.size():
		return "unknown"
	if not rule("allow_gear"):
		return "rules"
	if not can_change_gear():
		return "busy"
	var piece: Dictionary = bag[index]
	var id := String(piece["id"])
	if not ItemCatalog.can_equip_base(id, class_id):
		return "class"
	var slot := equip_slot_for(index, target_slot)
	if not ItemCatalog.fits_slot(id, slot):
		return "slot"
	if slot == "offhand":
		if String(ItemCatalog.item(id)["slot"]) == "weapon" and not can_dual_wield():
			return "no_dual_wield"                      # una segunda arma solo la lleva quien tiene doble arma (Berserker)
		if main_hands() == 2 and not ItemCatalog.is_free_hand(id):
			return "two_handed"                         # con un arma de dos manos no queda mano libre
	elif slot == "weapon" and ItemCatalog.hands(id) == 2 and equipment.has("offhand") and not ItemCatalog.is_free_hand(String((equipment["offhand"] as Dictionary)["id"])):
		var needed := bag.size() - 1 + (1 if equipment.has("weapon") else 0) + 1
		if needed > ItemCatalog.bag_size():
			return "full"                               # el objeto de la mano izquierda vuelve a la mochila
	return ""


## Ranura en la que se equipara el item de la mochila: la pedida o, por defecto, la suya; un arma de una mano va a la mano
## izquierda si ya se lleva otra de una mano en la derecha y se tiene doble arma.
func equip_slot_for(index: int, target_slot: String = "") -> String:
	if target_slot != "":
		return target_slot
	var id := String((bag[index] as Dictionary)["id"])
	var own := String(ItemCatalog.item(id).get("slot", ""))
	if own == "weapon" and ItemCatalog.hands(id) == 1 and can_dual_wield() and equipment.has("weapon") and main_hands() == 1 and not equipment.has("offhand"):
		return "offhand"
	return own


## Manos que ocupa el arma de la mano derecha (un arma equipada; sin arma equipada cuenta una).
func main_hands() -> int:
	if not equipment.has("weapon"):
		return 1
	return maxi(ItemCatalog.hands(String((equipment["weapon"] as Dictionary)["id"])), 1)


## Doble arma: el Berserker puede llevar un arma de una mano en cada mano.
func can_dual_wield() -> bool:
	return not _class_dual_wield().is_empty() or subclass_passive("dual_wield") > 0.0


## Doble arma propia de la clase (data/classes/*.json "dual_wield": {hit_mult, starter}); el Picaro lleva dos dagas siempre.
func _class_dual_wield() -> Dictionary:
	if rule_mode != "pve":
		return {}
	return ClassCatalog.class_def(class_id).get("dual_wield", {})


## Fraccion de dano del segundo golpe: la de la clase o, si no, la de la subclase.
func _offhand_hit_mult() -> float:
	return maxf(float(_class_dual_wield().get("hit_mult", 0.0)), subclass_passive("offhand_hit_mult"))


## Doble arma en uso: la subclase la permite y lleva un arma (no un escudo) en la mano izquierda.
func dual_wield_active() -> bool:
	if not can_dual_wield() or not equipment.has("offhand"):
		return false
	return String(ItemCatalog.item(String((equipment["offhand"] as Dictionary)["id"])).get("slot", "")) == "weapon"


## Dano medio del arma de un objeto equipado (0 si no es un arma).
func _weapon_average(slot: String) -> float:
	if not equipment.has(slot):
		return 0.0
	var stats: Dictionary = (equipment[slot] as Dictionary)["stats"]
	return (float(stats.get("weapon_min", 0.0)) + float(stats.get("weapon_max", 0.0))) * 0.5


## Equipa el item de la mochila; el que hubiera en esa ranura vuelve a la mochila. `target_slot` ("offhand") permite elegir la mano.
func equip_from_bag(index: int, target_slot: String = "") -> String:
	var reason := equip_reason(index, target_slot)
	if reason != "":
		return reason
	var piece: Dictionary = bag[index]
	var slot := equip_slot_for(index, target_slot)
	var previous: Variant = equipment.get(slot)
	bag.remove_at(index)
	equipment[slot] = piece
	if previous != null:
		bag.append(previous)
	# Un arma de dos manos libera la mano izquierda (salvo el carcaj, que no ocupa mano).
	if slot == "weapon" and ItemCatalog.hands(String(piece["id"])) == 2 and equipment.has("offhand") and not ItemCatalog.is_free_hand(String((equipment["offhand"] as Dictionary)["id"])):
		bag.append(equipment["offhand"])
		equipment.erase("offhand")
	_refresh_gear()
	return ""


func unequip_gear(slot: String) -> String:
	if not equipment.has(slot):
		return "unknown"
	if not can_change_gear():
		return "busy"
	if bag.size() >= ItemCatalog.bag_size():
		return "full"
	bag.append(equipment[slot])
	equipment.erase(slot)
	_refresh_gear()
	return ""


func material_count(id: String) -> int:
	return int(materials.get(id, 0))


func add_material(id: String, amount: int) -> void:
	if amount <= 0 or not MaterialCatalog.is_valid(id):
		return
	materials[id] = material_count(id) + amount
	material_gained.emit(id, amount)
	materials_changed.emit()


## Si hay de todo lo que pide `cost` (id -> cantidad).
func has_materials(cost: Dictionary) -> bool:
	for id: String in cost:
		if material_count(id) < int(cost[id]):
			return false
	return true


func spend_materials(cost: Dictionary) -> bool:
	if not has_materials(cost):
		return false
	for id: String in cost:
		materials[id] = material_count(id) - int(cost[id])
		if int(materials[id]) <= 0:
			materials.erase(id)
	materials_changed.emit()
	return true


## Devuelve XP caida (alma): se suma al nivel actual sin el castigo de sobrenivel y respetando el tope del piso.
func recover_xp(amount: int) -> void:
	if amount > 0:
		grant_xp(amount, position)


## Muerte en un piso: quita la fraccion de XP del nivel y de oro que marca data/death.json y devuelve lo perdido
## {xp, gold} para dejarlo en un alma. No toca equipo ni mochila. En PvP no pasa nada.
func lose_progress_on_death() -> Dictionary:
	if rule_mode != "pve" or not rule("allow_xp"):
		return {"xp": 0, "gold": 0}
	var lost_xp := int(floor(float(xp) * DeathRules.xp_loss()))
	var lost_gold := int(floor(float(gold) * DeathRules.gold_loss()))
	if lost_xp > 0:
		xp -= lost_xp
		xp_changed.emit(xp, xp_to_next(), level)
	if lost_gold > 0:
		gold -= lost_gold
		gold_changed.emit(gold)
	return {"xp": lost_xp, "gold": lost_gold}


func spend_gold(amount: int) -> bool:
	if amount < 0 or gold < amount:
		return false
	gold -= amount
	gold_changed.emit(gold)
	return true


## Fija el nombre y el aspecto del personaje (el creador); la ropa no se elige: sale del equipo.
func set_character(new_name: String, new_appearance: Dictionary) -> void:
	character_name = new_name.strip_edges() if not new_name.strip_edges().is_empty() else "Despierto"
	appearance = new_appearance.duplicate()
	character_created = true
	appearance_changed.emit()


func add_gold(amount: int) -> void:
	if amount <= 0:
		return
	gold += amount
	gold_changed.emit(gold)


## Vende un item de la mochila (solo en zona segura); devuelve el oro ganado, -1 si no se puede
## vender aqui (indice invalido o fuera de zona segura) o -2 si el objeto no se vende (unicos).
func sell_from_bag(index: int) -> int:
	if index < 0 or index >= bag.size() or not safe_zone:
		return -1
	if not ItemCatalog.can_sell(bag[index]):
		return -2
	var value := ItemCatalog.sell_value(bag[index])
	bag.remove_at(index)
	add_gold(value)
	inventory_changed.emit()
	return value


## Tira un item de la mochila sin cobrar nada.
func discard_from_bag(index: int) -> bool:
	if index < 0 or index >= bag.size():
		return false
	bag.remove_at(index)
	inventory_changed.emit()
	return true


## Recalcula los stats tras cambiar el equipo conservando el porcentaje de vida.
func _refresh_gear() -> void:
	var ratio := health / maxf(max_health, 1.0)
	_build_stats()
	health = max_health * ratio
	inventory_changed.emit()


## Bloqueo del guerrero ----------------------------------------------------------------


func _update_block(delta: float, mob: Dictionary) -> void:
	var held := bool(_actions.get("dodge", false))
	if blocking:
		block_time += delta
		# Una evolución sin bloqueo (`hold`: false) solo tiene la ventana del parry.
		if not held or not alive or helpless() or (not bool(mob.get("hold", true)) and block_time > BLOCK_PARRY_WINDOW):
			_end_block(mob)
		return
	if not held:
		_block_queued = false
	elif dodge_buffer_timer > 0.0:
		_block_queued = true
	if not _block_queued or cooldown_dodge > 0.0 or not alive or helpless():
		return
	# Diseño 3D: los ataques no se cancelan; el bloqueo espera a que terminen o a que se pueda cortar la recuperación.
	if airborne() or (state != AttackState.IDLE and not _can_cut()):
		return
	if state != AttackState.IDLE:
		_cancel_attack()
	dodge_buffer_timer = 0.0
	_block_queued = false
	blocking = true
	block_time = 0.0
	block_started.emit()


func _end_block(mob: Dictionary) -> void:
	blocking = false
	cooldown_dodge = BLOCK_COOLDOWN * _talent_mult("mobility_cooldown_pct", 0.2)
	block_ended.emit()


## El golpe viene del frente (dentro del arco del escudo).
func _block_covers(source_position: Vector2) -> bool:
	if source_position == Vector2.ZERO:
		return false
	var toward := source_position - position
	if toward.length_squared() < 0.0001:
		return true
	return absf(rad_to_deg(aim_dir.angle_to(toward))) <= float(mobility().get("block_arc", 150.0)) * 0.5


## Devuelve el dano que aun pasa (>= 0) o -1 si el golpe se anula del todo (parry perfecto).
func _resolve_block(amount: float, source_position: Vector2) -> float:
	var mob := mobility()
	if block_time <= BLOCK_PARRY_WINDOW:
		last_guard = "parry"
		_end_block(mob)
		_on_parry(source_position)
		return -1.0
	# Aguantar el escudo es gratis; parar un golpe gasta Furia. Si no alcanza, la guardia es débil.
	var cost := amount * float(mob["block_cost"])
	var strong: bool = resource.get_current() >= cost
	resource.consume(minf(cost, resource.get_current()))
	resource_changed.emit(resource.get_current(), resource.max_amount)
	if strong:
		_trigger_vengeful()
	attack_blocked.emit(source_position)
	traits.fire("guard")
	return amount * (1.0 - (float(mob["block_reduction"]) if strong else BLOCK_WEAK_REDUCTION))


func _on_parry(source_position: Vector2) -> void:
	attack_parried.emit(source_position)
	var nearest: Object = null
	var best := 80.0
	for target: Object in world.get_living_targets(self) if world != null else []:
		var distance: float = target.position.distance_to(source_position)
		if distance < best:
			best = distance
			nearest = target
	if nearest != null:
		_open_target(nearest, true)
		# Lo aparta hasta la distancia de la espada: cae de rodillas delante, no encima.
		if nearest.has_method("push_from"):
			nearest.push_from(position, maxf(0.0, STRIKE_GAP - nearest.position.distance_to(position)))
	_gain_ultimate(float(_ult_cfg().get("on_parry", 12.0)))
	_gain_resource(PARRY_RAGE)
	_trigger_vengeful()
	traits.fire("guard")
	last_combat_tick = tick


## Furia vengativa (pasiva del guerrero, desde su nivel de pasiva): tras bloquear o hacer parry, el siguiente golpe fuerte hace mas dano.
func _trigger_vengeful() -> void:
	if String(class_def.get("passive", "")) != "vengeful_fury" or level < int(class_def.get("passive_level", 1)):
		return
	vengeful_active = true
	vengeful_until_tick = tick + int(float(WarriorKit.PASSIVE["window"]) * 60.0)
	vengeful_changed.emit(true, vengeful_seconds_left())


## Paso del combo del basico: sube el dano y el arco del tercero y le anade empuje.
func _apply_combo() -> void:
	var combo: Dictionary = current_skill["combo"]
	if tick - _combo_tick > int(float(combo["reset"]) * 60.0):
		_combo_index = 0
	var index := _combo_index
	if combo["steps"] is Array:  # cada tajo cambia lo que quiera de la base
		var steps: Array = combo["steps"]
		index %= steps.size()
		current_skill.merge(steps[index], true)
		current_skill["clips"]["strike"] = steps[index]["clip"]
		SkillForm.time_strike(current_skill)
		current_skill["combo_step"] = index
		_combo_index = (index + 1) % steps.size()
		_combo_tick = tick
		return
	current_skill["damage_mult"] = float(current_skill["damage_mult"]) * float((combo["mults"] as Array)[index])
	current_skill["arc"] = float(current_skill.get("arc", 90.0)) + float((combo["arc_bonus"] as Array)[index])
	if index == int(combo["steps"]) - 1:
		# El remate empuja más y hace tambalear.
		current_skill["push"] = float(combo.get("last_push", current_skill.get("push", 0.0)))
		current_skill["reel"] = float(combo.get("last_reel", 0.0))
	current_skill["combo_step"] = index
	_combo_index = (index + 1) % int(combo["steps"])
	_combo_tick = tick


## Zona de suelo de una skill (grieta de la ultimate): dana a los enemigos que se queden dentro.
func _spawn_skill_zone() -> void:
	if not current_skill.has("zone") or world == null:
		return
	var spec: Dictionary = (current_skill["zone"] as Dictionary).duplicate(true)
	spec["owner"] = "player"
	world.spawn_zone(GroundZone.new(spec, _hit_origin(), stats.roll_weapon_damage(_rng)))


## Magia: Arcane Surge (tras una skill, el siguiente basico sale gratis y +50 %) y el chispazo (basico sin mana).
## Calor (`heat` en el dato de la skill): cada lanzamiento seguido suma una carga y alarga el windup `windup_per_stack` s
## por carga (hasta `max_stacks` cargas); tras `reset_after` s sin lanzar se enfria del todo. Quien spamea el basico
## se queda quieto cada vez mas tiempo (los lanzadores no se mueven en el windup) y el kiteo deja de ser gratis.
func _apply_heat() -> void:
	var heat: Dictionary = current_skill.get("heat", {})
	if heat.is_empty() or rule_mode != "pve":
		return                      # solo PvE: en PvP (stats normalizados, DuelLab) el basico no se calienta
	if float(tick - _heat_last_tick) / HEAT_TICKS_PER_SECOND > float(heat["reset_after"]):
		heat_stacks = 0
	current_skill["windup"] = float(current_skill["windup"]) + float(heat_stacks) * float(heat["windup_per_stack"])
	current_skill["damage_mult"] = float(current_skill["damage_mult"]) + float(heat_stacks) * float(heat.get("damage_per_stack", 0.0))   # compensa el windup mas largo (el primer disparo no lleva bonus)
	heat_stacks = mini(heat_stacks + 1, int(heat["max_stacks"]))
	_heat_last_tick = tick


func _apply_mage_rules() -> void:
	var surge_on := String(class_def.get("passive", "")) == "arcane_surge" and level >= int(class_def.get("passive_level", 1))
	var kind := String(current_skill.get("kind", ""))
	if surge_on and kind == "basic" and statuses.has("surge"):
		statuses.remove("surge")
		current_skill["cost"] = 0.0
		current_skill["damage_mult"] = float(current_skill["damage_mult"]) * 1.5
		return
	if surge_on and (kind == "skill" or kind == "ultimate"):
		statuses.apply("surge", 8.0, 0.5)
	if current_skill.has("spark_mult") and resource.get_current() < float(current_skill.get("cost", 0.0)):
		current_skill["cost"] = 0.0
		current_skill["damage_mult"] = float(current_skill["damage_mult"]) * float(current_skill["spark_mult"])


## Sigilo ---------------------------------------------------------------------------------


## Mantener la tecla de sigilo con el cuerpo libre (sin atacar, esquivar ni bloquear) agacha al personaje.
func _update_sneak() -> void:
	var wanted := bool(_actions.get("sneak", false)) and can_sneak() and alive and state == AttackState.IDLE and not dodging and not blocking
	if wanted != sneaking:
		sneaking = wanted
		sneak_changed.emit(sneaking)


## Solo las clases con `can_sneak` en su dato (hoy el picaro) pueden ir en sigilo; es su tema. El arquero se puede anadir con una linea.
func can_sneak() -> bool:
	return bool(class_def.get("can_sneak", false))


## Multiplicador del radio con el que los enemigos te notan (1 normal; menos en sigilo).
func stealth_factor() -> float:
	return SNEAK_NOTICE if sneaking else 1.0


func is_hidden() -> bool:
	return statuses.has("stealth") or statuses.has("vanish") or statuses.has("concealed")


## Sale del sigilo (atacar, usar otra skill, recibir dano): Stealth deja un bonus para el primer golpe.
func _break_stealth() -> void:
	if not is_hidden():
		return
	_opening_bonus = statuses.strength("stealth")
	statuses.remove("stealth")
	statuses.remove("vanish")
	statuses.remove("concealed")
	vanish_hits_left = 0
	stealth_broken.emit()


## Un golpe recibido: rompe Stealth y el humo; Vanish aguanta el primero.
func _hit_breaks_stealth() -> void:
	if statuses.has("vanish") and vanish_hits_left > 0:
		vanish_hits_left -= 1
		return
	if is_hidden():
		_break_stealth()


## El jugador esta a la espalda del objetivo (este mira en sentido contrario).
func _is_behind(target: Object) -> bool:
	if target.get("facing") == null:
		return false
	var to_player: Vector2 = (position - target.position).normalized()
	return (target.facing as Vector2).dot(to_player) < -0.25


## Shadow Step: te teletransportas detras del enemigo mas cercano hacia donde apuntas.
func _shadow_step() -> void:
	var spec: Dictionary = current_skill["teleport_behind"]
	var best: EnemySim = null
	var best_distance := float(spec["range"])
	if world != null:
		for enemy: EnemySim in world.enemies:
			if not enemy.alive:
				continue
			var to_enemy := enemy.position - position
			var distance := to_enemy.length()
			if distance > best_distance or distance < 0.001:
				continue
			if absf(rad_to_deg(aim_dir.angle_to(to_enemy))) > 55.0:
				continue
			best = enemy
			best_distance = distance
	if best == null:
		return
	var behind := best.position - best.facing * (best.radius + RADIUS + 6.0)
	position = world.swept_position(position, behind, RADIUS)
	aim_dir = (best.position - position).normalized()
	velocity = Vector2.ZERO
	statuses.apply(String(spec["backstab"]["id"]), float(spec["backstab"]["duration"]), float(spec["backstab"]["strength"]))


func armor_reduction() -> float:
	var armor := stats.get_stat(&"armor")
	return armor / (armor + 100.0)


func vengeful_seconds_left() -> float:
	if not vengeful_active:
		return 0.0
	return maxf(0.0, float(vengeful_until_tick - tick) / 60.0)


func total_attack_duration(skill: Dictionary) -> float:
	if skill.is_empty():
		return 0.0
	return float(skill["windup"]) + float(skill["active"]) + float(skill["recovery"])


func attack_cooldown_left(slot: String) -> float:
	if not loadout.has(slot) or not class_kit.recast(slot).is_empty():
		return 0.0
	if (loadout[slot] as Dictionary).has("stealth_toggle") and is_hidden():
		return 0.0
	return float(cooldowns.get(String((loadout[slot] as Dictionary)["id"]), 0.0))


func attack_cooldown_total(slot: String) -> float:
	if not loadout.has(slot):
		return 0.0
	var skill: Dictionary = loadout[slot]
	if String(skill["kind"]) == "basic":
		return total_attack_duration(skill) + float(skill["cooldown"])
	return float(skill["cooldown"])


func is_attacking() -> bool:
	return state != AttackState.IDLE


func resource_amount() -> float:
	return resource.get_current()


func snapshot() -> Dictionary:
	return {
		"position": [position.x, position.y],
		"velocity": [velocity.x, velocity.y],
		"aim": [aim_dir.x, aim_dir.y],
		"health": health,
		"max_health": max_health,
		"class": class_id,
		"statuses": statuses.snapshot(),
		"resource": resource.get_current(),
		"empower": empower_mult,
		"state": state,
		"vengeful": vengeful_active,
		"dodging": dodging,
		"dodge_cd": cooldown_dodge,
		"cooldowns": cooldowns.duplicate(),
		"ultimate": ultimate_charge,
		"level": level,
		"xp": xp,
		"charges": charges.duplicate(),
		"hold": hold_time,
		"alive": alive,
		"drag": drag.view(),
	}
