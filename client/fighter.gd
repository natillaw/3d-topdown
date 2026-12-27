class_name Fighter
extends LowpolyCharacter
## Personaje en escena: elige la animación a partir del estado que manda el servidor.

var _busy := 0.0  # segundos que dura el clip de ataque en curso
var _dead := false


func arm() -> void:
	var sword := (load("res://assets/models/lowpoly/sword.glb") as PackedScene).instantiate() as Node3D
	attach_to_hand(sword, "r")


## Oscurece o tiñe las piezas de armadura (para distinguir a los enemigos).
func dye(color: Color) -> void:
	for mi in meshes:
		if not String(mi.name).begins_with("Armor_"):
			continue
		for i in mi.mesh.get_surface_count():
			var copy := mi.mesh.surface_get_material(i).duplicate() as StandardMaterial3D
			copy.albedo_color = copy.albedo_color * color
			mi.set_surface_override_material(i, copy)


## Lanza un ataque: el golpe del clip (fracción `contact`) cae al acabar la preparación.
func attack(anim: String, contact: float, windup: float, follow: float, from := 0.0, to := 1.0) -> void:
	_busy = windup + follow
	play_clip(anim, from, to, contact, windup, follow)


func die() -> void:
	if _dead:
		return
	_dead = true
	_busy = 0.0
	play("ual1/Death01", 0.1, 1.0, true)


## Locomoción y posturas; no pisa un ataque en curso.
func pose(delta: float, speed: float, airborne: bool, blocking: bool, alive: bool) -> void:
	_busy = maxf(0.0, _busy - delta)
	if not alive:
		die()
		return
	if _dead:
		_dead = false
		_busy = 0.0
		play("ual1/Sword_Idle", 0.1, 1.0, true)
	if _busy > 0.0:
		return
	if airborne:
		play("ual1/Jump", 0.12)
	elif blocking:
		play("ual2/Idle_Shield", 0.08)
	elif speed > 0.3:
		play("ual1/Jog_Fwd", 0.08, clampf(speed / 3.6, 0.5, 1.6))
	else:
		play("ual1/Sword_Idle", 0.1)


## Gira con suavidad hacia una dirección de la simulación (x, y) -> mundo (x, z).
func face_to(direction: Vector2, delta: float, rate := 14.0) -> void:
	if direction.length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.y), minf(1.0, rate * delta))
