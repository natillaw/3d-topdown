class_name ClassKit
extends RefCounted
## Reglas propias de una clase. La base no hace nada; cada clase la extiende en `game/sim/kits/<clase>_kit.gd` y
## redefine solo los ganchos que necesita. PlayerSim llama a cada uno en una línea. Es simulación pura y determinista.

## El jugador al que pertenece (referencia débil: el jugador ya guarda al kit).
var me: PlayerSim:
	get:
		return _me.get_ref() as PlayerSim

var _me: WeakRef
## Punto bajo el cursor (px), para lo que se lanza a distancia; (0, 0) si no lo hay.
var cursor := Vector2.ZERO


static func create(player: PlayerSim) -> ClassKit:
	var path := "res://game/sim/kits/%s_kit.gd" % player.class_id
	var kit: ClassKit = load(path).new() if ResourceLoader.exists(path) else ClassKit.new()
	kit._me = weakref(player)
	return kit


## Al aparecer o empezar ronda.
func reset() -> void:
	pass


## Una vez por tick, después de resolver el ataque y antes de moverse.
func step(_delta: float) -> void:
	pass


## La entrada de este tick antes de leerla: se puede cambiar `actions` (p. ej. otro trato para el clic).
func input(_message: Object, _actions: Dictionary, _delta: float) -> void:
	pass


## Si lo que espera en `_slot` puede cortar la recuperación del ataque en curso.
func may_cut(_slot: String) -> bool:
	return true


## Se suelta una habilidad de mantener. Devuelve el segundo por el que entra su clip de golpe.
func released() -> float:
	return 0.0


## Otra habilidad que sale ahora en ese hueco en vez de la equipada (un segundo toque), sin mirar su espera. {} = la de siempre.
func recast(_slot: String) -> Dictionary:
	return {}


## Acaba de empezar `skill` (una copia: se puede cambiar).
func started(_skill: Dictionary) -> void:
	pass


## Empieza la fase activa. true = la clase se encarga y no se hace lo normal (golpe, proyectil...).
func enter_active(_skill: Dictionary) -> bool:
	return false


## Antes de calcular el daño: `hit` lleva {"mult", "critical"} y se puede cambiar.
func roll_hit(_target: Object, _skill: Dictionary, _hit: Dictionary) -> void:
	pass


## Después del daño de un golpe o proyectil propio.
func after_hit(_target: Object, _skill: Dictionary, _dealt: float, _critical: bool) -> void:
	pass


## true = la clase mueve al personaje en este tick.
func move(_delta: float) -> bool:
	return false


## Ha empezado la defensa de movimiento (voltereta, destello, salto).
func dodged() -> void:
	pass


## Un golpe ha pasado a través de la defensa de movimiento.
func evaded(_source: Vector2) -> void:
	pass


## Ha recibido daño.
func damaged(_dealt: float, _is_dot: bool) -> void:
	pass


## Un proyectil propio ha dejado de volar.
func projectile_ended(_projectile: ProjectileSim) -> void:
	pass


## false = ahora no se le puede apuntar (las habilidades que buscan blanco lo saltan).
func aimable() -> bool:
	return true


## Motivo para no poder usar la habilidad equipada en ese hueco ("" = se puede).
func deny(_slot: String) -> String:
	return ""


## true = ahora mismo los golpes le atraviesan.
func untouchable() -> bool:
	return false


## true = ahora no ocupa sitio: se le atraviesa.
func bodiless() -> bool:
	return false


## Añade a la vista que viaja al cliente lo que su HUD y sus efectos necesiten (normalmente en `view["kit"]`).
func view(_view: Dictionary) -> void:
	pass
