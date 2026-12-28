class_name DragMark
extends RefCounted
## Marca de "lo están arrastrando" (vórtice, gancho...). Solo para que se vea: no cambia reglas ni movimiento.
## Quien tira la renueva cada tick; si nadie lo hace, caduca sola.

const SECONDS := 0.1

var dir := Vector2.ZERO  # hacia dónde tiran
var force := 0.0         # 0-1
var speed := 0.0         # px/s que ha movido el tirón en este tick (0: solo lo retiene)
var left := 0.0


## `moved`: lo que el tirón lo ha desplazado en este tick. Sin desplazamiento conserva la última dirección.
func pull(moved: Vector2, delta: float, strength: float, toward := Vector2.ZERO) -> void:
	if toward.length_squared() > 1.0:
		dir = toward.normalized()
	elif moved.length_squared() > 0.000001:
		dir = moved.normalized()
	force = clampf(strength, 0.0, 1.0)
	speed = moved.length() / delta
	left = SECONDS


func step(delta: float) -> void:
	left = maxf(0.0, left - delta)


func clear() -> void:
	left = 0.0
	dir = Vector2.ZERO


## [x, y, fuerza, px/s] o [] si no tiran de él. La velocidad solo vale recién marcada.
func view() -> Array:
	if left <= 0.0:
		return []
	return [dir.x, dir.y, force, speed if left > SECONDS - 0.025 else 0.0]
