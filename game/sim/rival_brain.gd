## RivalBrain — la IA de un heroe rival: un BotBrain que se mueve y dispara mas como una persona que como un bot de
## laboratorio. Apunta con adelanto a los proyectiles, no se queda parado (rodea al blanco a su distancia en vez de
## esperar), usa la movilidad de su clase para escapar cuando le tienen encima (blink, voltereta, salto atras),
## esquiva los golpes avisados del jugador (heredado) y esquiva los muros del mapa. No hace trampas: solo lee el estado
## publico de la simulacion y devuelve el mismo InputMessage que el teclado y el raton.
class_name RivalBrain
extends BotBrain

const STRAFE_SWITCH_TICKS := 80
const ESCAPE_RANGE := 85.0
const WALL_PROBE := 38.0

var _tick: int = 0


func _init() -> void:
	dodge_enemies = true
	use_stances = true
	avoid_obstacles = true


func decide(world: CombatWorld) -> InputMessage:
	var message := super.decide(world)
	_tick += 1
	var player: PlayerSim = me
	if player == null or not player.alive:
		return message
	var target := _nearest_target(world, player)
	if target == null:
		return message
	var to_target: Vector2 = target.position - player.position
	var distance := to_target.length()
	var m1: Dictionary = player.loadout.get("M1", {})
	var ranged := String(m1.get("shape", "cone")) == "projectile"

	message.aim_dir = _lead_aim(player, target, distance, message.aim_dir)

	# Quieto frente al blanco = blanco facil: rodea en circulos a su distancia, cambiando de lado cada cierto tiempo.
	if ranged and message.move_dir == Vector2.ZERO and distance > ESCAPE_RANGE:
		var side := 1.0 if (_tick / STRAFE_SWITCH_TICKS) % 2 == 0 else -1.0
		message.move_dir = to_target.normalized().orthogonal() * side

	# Le tienen encima: movilidad de la clase hacia atras (una pulsacion por flanco, como el teclado).
	if ranged and distance < ESCAPE_RANGE and not player.dodging and player.dodge_cooldown_left() <= 0.0 and not bool(_pressed_last.get("dodge", false)):
		message.actions["dodge"] = true
		message.move_dir = -to_target.normalized()

	message.move_dir = _free_direction(world, player, message.move_dir)
	_pressed_last["dodge"] = bool(message.actions.get("dodge", false))
	return message


## Hacia donde apuntar para que un proyectil llegue al blanco en movimiento (con la velocidad del blanco y la del disparo).
func _lead_aim(player: PlayerSim, target: Object, distance: float, fallback: Vector2) -> Vector2:
	var m1: Dictionary = player.loadout.get("M1", {})
	if String(m1.get("shape", "cone")) != "projectile":
		return fallback
	var speed := float((m1["projectile"] as Dictionary).get("speed", 400.0))
	var velocity: Variant = target.get("velocity")
	if not (velocity is Vector2):
		return fallback
	var aim_point: Vector2 = target.position + (velocity as Vector2) * (distance / maxf(speed, 1.0)) * 0.85
	var dir := aim_point - player.position
	return dir.normalized() if dir.length_squared() > 1.0 else fallback


## Si el paso siguiente da contra un muro del mapa (arboles, agua), prueba direcciones cercanas hasta hallar una libre.
func _free_direction(world: CombatWorld, player: PlayerSim, dir: Vector2) -> Vector2:
	if dir == Vector2.ZERO or world.grid == null:
		return dir
	if world.grid.is_walkable_point(player.position + dir * WALL_PROBE):
		return dir
	for angle: float in [0.6, -0.6, 1.2, -1.2, 1.8, -1.8, 2.6, -2.6]:
		var candidate := dir.rotated(angle)
		if world.grid.is_walkable_point(player.position + candidate * WALL_PROBE):
			return candidate
	return dir
