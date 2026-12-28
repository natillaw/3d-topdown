class_name NpcMind
extends RefCounted
## Lo que un habitante tiene en la cabeza: opinión de ti, hechos que recuerda, por dónde va en su deseo y qué
## te ha dicho ya. Solo datos; las reglas están en TownMind.

## Cariño, respeto y miedo van por separado: se puede ser respetado y odiado.
const AFFECTION := 0
const RESPECT := 1
const FEAR := 2
const LIMIT := 20
## Pasos del mundo que aguanta un recuerdo según su importancia (3 o más no se olvida).
const LASTS := {1: 2, 2: 4}

var opinion: Array = [0, 0, 0]
## [{deed: String, floor: int, step: int, born: int (edad sin contar los días en blanco), imp: int, from: String ("" si lo vio), slant: int (-1 suaviza, 1 carga)}]
var memories: Array = []
## Paso de su deseo en el que está.
var desire := 0
## Paso en el aprendizaje del héroe (solo lo usa su maestro).
var craft := 0
## id de frase -> veces dicha.
var said: Dictionary = {}
## Última frase y paso del mundo en que hablasteis (-1: nunca).
var last_line := ""
var last_talk := -1


## Suma [cariño, respeto, miedo] y lo deja en sus límites (-20..20; el miedo no baja de 0).
func feel(delta: Array) -> void:
	for i in 3:
		opinion[i] = clampi(int(opinion[i]) + int(delta[i]), 0 if i == FEAR else -LIMIT, LIMIT)


func remembers(deed: String) -> Dictionary:
	for i in range(memories.size() - 1, -1, -1):
		if memories[i]["deed"] == deed:
			return memories[i]
	return {}


## Olvida lo pequeño. `keeps` = signos que no se le borran (un rencoroso no olvida lo malo).
func forget(step: int, keeps: Array, signs: Callable) -> void:
	memories = memories.filter(func(m: Dictionary) -> bool:
		return int(m["imp"]) >= 3 or step - int(m.get("born", m["step"])) < int(LASTS.get(int(m["imp"]), 0)) or keeps.has(signs.call(m["deed"])))


func to_dict() -> Dictionary:
	return {"opinion": opinion.duplicate(), "memories": memories.duplicate(true), "desire": desire, "craft": craft,
		"said": said.duplicate(), "last_line": last_line, "last_talk": last_talk}


## Tolerante: lo que no tiene el tipo esperado se ignora.
static func from_dict(data: Variant) -> NpcMind:
	var mind := NpcMind.new()
	if not (data is Dictionary):
		return mind
	var d: Dictionary = data
	var feelings: Variant = d.get("opinion")
	if feelings is Array and (feelings as Array).size() == 3:
		mind.feel([_num(feelings[0]), _num(feelings[1]), _num(feelings[2])])
	if d.get("memories") is Array:
		for entry: Variant in d["memories"]:
			if entry is Dictionary and (entry as Dictionary).get("deed") is String:
				mind.memories.append({"deed": entry["deed"], "floor": _num(entry.get("floor")), "step": _num(entry.get("step")),
					"born": _num(entry.get("born", entry.get("step"))), "imp": _num(entry.get("imp")), "from": str(entry.get("from", "")), "slant": _num(entry.get("slant"))})
	mind.desire = maxi(_num(d.get("desire")), 0)
	mind.craft = maxi(_num(d.get("craft")), 0)
	if d.get("said") is Dictionary:
		for key: Variant in d["said"]:
			mind.said[str(key)] = _num(d["said"][key])
	mind.last_line = str(d.get("last_line", ""))
	mind.last_talk = _num(d.get("last_talk", -1))
	return mind


static func _num(value: Variant) -> int:
	return int(value) if value is int or value is float else 0
