class_name ClassFx
extends Node3D
## Efectos propios de una clase para UN personaje. Cada clase la extiende en `client/fx/<clase>_fx.gd`; la arena
## crea uno cuando el personaje cambia de clase. Solo dibuja: recibe los eventos y el estado del servidor.

var fighter: Fighter
var fx: CombatFx


static func create(class_id: String, on: Fighter, combat: CombatFx) -> ClassFx:
	var path := "res://client/fx/%s_fx.gd" % class_id
	if not ResourceLoader.exists(path):
		return null
	var out: ClassFx = load(path).new()
	out.fighter = on
	out.fx = combat
	return out


## Un evento de este personaje ("clip", "strike", "hit", "skill"...). true = ya está dibujado: no se hace lo normal.
func event(_event: Dictionary) -> bool:
	return false


## Cada tick, con la vista del jugador que manda el servidor (y lo que su ClassKit añadió en view["kit"]).
## `foe` es la del rival (vacía si no hay).
func tick(_view: Dictionary, _foe: Dictionary, _delta: float) -> void:
	pass


## Dibujo propio de un proyectil o de una zona de este personaje; null = el pintado genérico. Se llama al aparecer.
func make_projectile(_data: Dictionary) -> Node3D:
	return null


func make_zone(_data: Dictionary) -> Node3D:
	return null
