class_name Opening
extends RefCounted
## Estado "abierto" de una unidad: arrodillada, sin poder actuar y con premio para el primer remate.
## Los números están en data/rules.json (combat.player: open_*).

## Segundos que quedan de premio (se gastan con el primer remate).
var left := 0.0
## Segundos sin poder actuar.
var helpless := 0.0
## Segundos hasta poder abrirla otra vez.
var immune := 0.0


## `force` salta la inmunidad (parry en PvE). `kneels` = false en jefes: hay premio, pero siguen actuando.
func open(seconds: float, immunity: float, force := false, kneels := true) -> bool:
	if left > 0.0 or (immune > 0.0 and not force):
		return false
	left = seconds
	helpless = seconds if kneels else 0.0
	immune = seconds + immunity
	return true


## Gasta el premio. La unidad se queda como mucho `rest` segundos más en el suelo.
func consume(rest: float) -> void:
	left = 0.0
	helpless = minf(helpless, rest)


func step(delta: float) -> void:
	left = maxf(0.0, left - delta)
	helpless = maxf(0.0, helpless - delta)
	immune = maxf(0.0, immune - delta)


func clear() -> void:
	left = 0.0
	helpless = 0.0
	immune = 0.0
