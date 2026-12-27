class_name SkillForm
extends RefCounted
## Convierte el dato de una habilidad en su forma jugable: le aplica la evolución y saca los tiempos de sus clips
## (data/anims/warrior.json), que son la única fuente. En el JSON esos tiempos van a 0.
##
## `clips` dice qué animación toca en cada papel:
##   strike            golpe: aviso = contact[0], golpe = contact, recuperación = chain - contact[1]
##   ready             preparación antes del golpe, de la carrera o de los giros
##   hold              espera cargando entre ready y strike (con `hold`)
##   run               carrera (con `run: {max}`); al chocar o acabarse entra strike por su contacto
##   loop, end         giros (con `spins: {count, extra}`) y salida
##   stance            postura (con `stance`); al parar un golpe entra strike
## `evolutions: {ber: {campo: valor}}` sustituye campos (los diccionarios se mezclan); los clips con versión propia de la
## evolución se cambian solos. Quien lee la habilidad no sabe de evoluciones.


static func resolve(source: Dictionary, evolution := "") -> Dictionary:
	var skill := source.duplicate(true)
	var changes: Dictionary = (skill.get("evolutions", {}) as Dictionary).get(evolution, {})
	skill.erase("evolutions")
	_merge(skill, changes)
	skill["ramp"] = skill.get("ramp", {"ber": "berserker", "muro": "muro", "cab": "knight"}.get(evolution, "steel"))
	if not skill.has("clips"):
		return skill
	var clips: Dictionary = skill["clips"]
	for role: String in clips:
		clips[role] = WarriorAnims.variant(String(clips[role]), evolution)
	for step: Dictionary in skill.get("combo", {}).get("steps", []):
		step["clip"] = WarriorAnims.variant(String(step["clip"]), evolution)
	if skill.has("combo"):
		clips["strike"] = skill["combo"]["steps"][0]["clip"]
	if clips.has("loop"):
		var turn := _info(clips["loop"], "chain")
		var spins: Dictionary = skill["spins"]
		skill["windup"] = _info(clips["ready"], "chain")
		skill["active"] = turn * float(spins["count"])
		skill["recovery"] = _info(clips["end"], "chain")
		skill["strikes"] = {"count": int(spins["count"]), "interval": turn, "final_mult": 1.0}
	elif clips.has("run"):
		skill["windup"] = _info(clips["ready"], "chain")
		skill["active"] = float(skill["run"]["max"])
		skill["recovery"] = _info(clips["strike"], "chain") - contact(clips["strike"])
	elif not clips.has("stance"):
		time_strike(skill)
	return skill


## Tiempos del clip de golpe (más la preparación, si la tiene).
static func time_strike(skill: Dictionary) -> void:
	var clips: Dictionary = skill["clips"]
	var strike: Dictionary = WarriorAnims.clips()[clips["strike"]]
	var ready := _info(clips["ready"], "chain") if clips.has("ready") else 0.0
	skill["windup"] = ready + float(strike["contact"][0])
	skill["active"] = float(strike["contact"][1]) - float(strike["contact"][0])
	skill["recovery"] = float(strike["chain"]) - float(strike["contact"][1])
	if skill.has("hold"):
		skill["hold"]["at"] = ready


static func contact(clip: String) -> float:
	return float(WarriorAnims.clips()[clip]["contact"][0])


static func _info(clip: String, field: String) -> float:
	return float(WarriorAnims.clips()[clip][field])


static func _merge(into: Dictionary, changes: Dictionary) -> void:
	for key: String in changes:
		if into.get(key) is Dictionary and changes[key] is Dictionary:
			_merge(into[key], changes[key])
		else:
			into[key] = changes[key].duplicate(true) if changes[key] is Dictionary or changes[key] is Array else changes[key]
