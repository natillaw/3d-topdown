## GameClock — el reloj del mundo: ciclo de 10 horas reales (5 h de dia y 5 h de noche).
##
## Es la hora del mundo: igual para todos y sin ajuste en el juego. Hoy sale del reloj del sistema; al subir el juego
## saldra de la hora del servidor (`set_server_offset`). La simulacion NUNCA lee este reloj (determinismo, pruebas, bots,
## red): solo la presentacion (luz, ambiente). Parametros en `data/clock.json`.
##
## Ciclo: t = 0 es el amanecer; [0, day) dia; [day, cycle) noche. Las transiciones estan centradas en t = 0 y t = day y
## duran `twilight_minutes`.
class_name GameClock
extends RefCounted

const PATH := "res://data/clock.json"

static var _data: Dictionary = {}
static var _loaded: bool = false
## Desfase (s) entre el reloj local y el del servidor; 0 mientras el juego es local.
static var _server_offset: float = 0.0
## Solo pruebas y capturas (no hay ajuste para el jugador): hora UNIX fija. -1 = usa la hora real.
static var test_unix: float = -1.0


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file != null:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			_data = parsed


static func cycle_seconds() -> float:
	_ensure_loaded()
	return float(_data.get("cycle_hours", 10.0)) * 3600.0


static func day_seconds() -> float:
	_ensure_loaded()
	return float(_data.get("day_hours", 5.0)) * 3600.0


static func twilight_seconds() -> float:
	_ensure_loaded()
	return float(_data.get("twilight_minutes", 30.0)) * 60.0


## Hora UNIX del mundo: la del servidor (cuando exista) o la del sistema.
static func now() -> float:
	if test_unix >= 0.0:
		return test_unix
	return Time.get_unix_time_from_system() + _server_offset


## Sincroniza con el servidor: `server_unix` es su hora actual en el momento de llamar.
static func set_server_offset(server_unix: float) -> void:
	_server_offset = server_unix - Time.get_unix_time_from_system()


## Segundo dentro del ciclo (0 = amanecer).
static func cycle_time(unix: float = -1.0) -> float:
	var t := unix if unix >= 0.0 else now()
	return fposmod(t, cycle_seconds())


## Cantidad de luz (0 = noche cerrada, 1 = pleno dia) con amanecer y atardecer suaves.
static func light(unix: float = -1.0) -> float:
	var t := cycle_time(unix)
	var cycle := cycle_seconds()
	var day := day_seconds()
	var half := twilight_seconds() * 0.5
	var from_dawn := t if t < cycle * 0.5 + day * 0.5 else t - cycle   # distancia con signo al amanecer
	if absf(from_dawn) <= half:
		return _smooth((from_dawn + half) / (2.0 * half))
	var from_dusk := t - day
	if absf(from_dusk) <= half:
		return 1.0 - _smooth((from_dusk + half) / (2.0 * half))
	return 1.0 if t < day else 0.0


static func _smooth(x: float) -> float:
	var v := clampf(x, 0.0, 1.0)
	return v * v * (3.0 - 2.0 * v)


static func is_day(unix: float = -1.0) -> bool:
	return light(unix) >= 0.5


## "amanecer", "dia", "atardecer" o "noche".
static func period(unix: float = -1.0) -> String:
	var t := cycle_time(unix)
	var half := twilight_seconds() * 0.5
	var cycle := cycle_seconds()
	var day := day_seconds()
	if t <= half or t >= cycle - half:
		return "amanecer"
	if absf(t - day) <= half:
		return "atardecer"
	return "dia" if t < day else "noche"


## Segundos hasta el proximo cambio dia/noche (la mitad del amanecer o del atardecer).
static func seconds_until_change(unix: float = -1.0) -> float:
	var t := cycle_time(unix)
	var day := day_seconds()
	if t < day:
		return day - t
	return cycle_seconds() - t


## Estacion del año. Preparada para otono, invierno, etc.; por ahora siempre "verano" (sin estaciones).
static func season(_unix: float = -1.0) -> String:
	return "verano"


## Color con el que se multiplica la imagen: blanco de dia, azulado de noche y un toque calido en el atardecer y el amanecer.
static func tint(unix: float = -1.0) -> Color:
	_ensure_loaded()
	var amount := light(unix)
	var night: Array = _data.get("night_tint", [0.42, 0.5, 0.78])
	var dusk: Array = _data.get("dusk_tint", [1.0, 0.82, 0.68])
	var night_color := Color(float(night[0]), float(night[1]), float(night[2]), 1.0)
	var base := night_color.lerp(Color.WHITE, amount)
	var warm := 1.0 - absf(amount - 0.5) * 2.0                       # maximo a mitad del atardecer o del amanecer
	return base.lerp(Color(base.r * float(dusk[0]), base.g * float(dusk[1]), base.b * float(dusk[2]), 1.0), warm * 0.7)


## Texto corto para el HUD: "Dia, cambia en 2 h 41 min".
static func describe(unix: float = -1.0) -> String:
	var seconds := int(seconds_until_change(unix))
	var name := "Dia" if is_day(unix) else "Noche"
	return "%s, cambia en %d h %02d min" % [name, seconds / 3600, (seconds % 3600) / 60]
