## FloorPayout — oro que paga un piso al completarse, segun lo que hiciste (data/economy.json, docs/ECONOMIA.md).
##
## `stats`: {optional_done, optional_total, kills, kills_total, events_done, events_total, finds_done, finds_total}.
## Las partes que el piso no ofrecia (total 0) no cuentan: un piso sin secundarias no te penaliza por no hacerlas.
class_name FloorPayout
extends RefCounted

const PATH := "res://data/economy.json"

static var _data: Dictionary = {}
static var _loaded: bool = false


static func _config() -> Dictionary:
	if not _loaded:
		_loaded = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed
	return _data.get("floor_gold", {})


## Contra el farmeo: pisos de diferencia con el mas alto abierto a partir de los cuales los encargos no cuentan bajas.
static func bounty_gap() -> int:
	_config()
	return int((_data.get("farming", {}) as Dictionary).get("bounty_gap", 99))


## Multiplicador de la probabilidad de botin normal segun lo por debajo del tope que esta el piso (1 = sin cambio).
static func loot_mult(gap: int) -> float:
	_config()
	var farming: Dictionary = _data.get("farming", {})
	return float(farming.get("loot_mult", 1.0)) if gap >= int(farming.get("loot_gap", 99)) else 1.0


static func base_gold(floor_number: int) -> int:
	var config := _config()
	return int(config.get("base", 0)) + int(config.get("per_floor", 0)) * maxi(floor_number, 1)


## Oro extra del piso (eventos, rivales, cofres) tras aplicar el rejugado: pagado entero la primera vez y `replay_share` despues.
static func bonus_gold(raw: int, first_time: bool = true) -> int:
	if first_time:
		return raw
	return int(round(float(raw) * float(_config().get("replay_share", 1.0))))


## {gold, score, share, parts: [{id, ratio, weight}]} del piso. `first_time` false = rejugado (paga solo replay_share).
static func compute(floor_number: int, stats: Dictionary, first_time: bool = true) -> Dictionary:
	var config := _config()
	var weights: Dictionary = config.get("weights", {})
	var parts: Array = []
	var weighted := 0.0
	var total_weight := 0.0
	for id: String in weights:
		var weight := float(weights[id])
		var ratio := 1.0
		if id == "main":
			ratio = 1.0
		else:
			var total := int(stats.get(_total_key(id), 0))
			if total <= 0:
				continue
			ratio = clampf(float(stats.get(_done_key(id), 0)) / float(total), 0.0, 1.0)
		parts.append({"id": id, "ratio": ratio, "weight": weight})
		weighted += ratio * weight
		total_weight += weight
	var score := weighted / total_weight if total_weight > 0.0 else 1.0
	var min_share := float(config.get("min_share", 0.4))
	var share := min_share + (1.0 - min_share) * score
	if score >= float(config.get("perfect_at", 1.1)):
		share += float(config.get("perfect_bonus", 0.0))
	if not first_time:
		share *= float(config.get("replay_share", 1.0))
	return {"gold": int(round(float(base_gold(floor_number)) * share)), "score": score, "share": share, "parts": parts}


static func _done_key(id: String) -> String:
	return {"optional": "optional_done", "combat": "kills", "events": "events_done", "finds": "finds_done"}.get(id, id + "_done")


static func _total_key(id: String) -> String:
	return {"optional": "optional_total", "combat": "kills_total", "events": "events_total", "finds": "finds_total"}.get(id, id + "_total")


const PART_NAMES := {"main": "principal", "optional": "secundarias", "combat": "combate", "events": "eventos", "finds": "hallazgos"}


## Texto corto del pago para el mensaje del piso: "+120 de oro (principal 100 %, combate 60 %...)".
static func summary(result: Dictionary) -> String:
	var bits: Array[String] = []
	for part: Dictionary in result["parts"]:
		bits.append("%s %d %%" % [PART_NAMES.get(String(part["id"]), String(part["id"])), int(round(float(part["ratio"]) * 100.0))])
	return "+%d de oro (%s)" % [int(result["gold"]), ", ".join(bits)]
