extends "res://tools/anim/pose_solver.gd"
## El solver del guerrero más dos canales para tirar con arco: la muñeca se clava en un punto del espacio del personaje.
##   bow   [x, y, z, peso]  muñeca izquierda (la del arco)
##   pull  [x, y, z, peso]  muñeca derecha (la de la cuerda)
## Los puntos están en metros de un cuerpo masculino; el femenino los escala con la cadera. La orientación de cada mano
## sigue saliendo de `bl` y `br`.


func channels(clip: Dictionary, t: float) -> Dictionary:
	var out := super.channels(clip, t)
	var tracks: Dictionary = clip["tracks"]
	for id: String in ["bow", "pull"]:
		out[id] = sample(tracks[id], t, clip.get("loop", false)) if tracks.has(id) else [0.0, 0.0, 0.0, 0.0]
	return out


func solve(c: Dictionary, t := 0.0) -> void:
	var before := _roll.duplicate()
	var frozen := _frozen
	super.solve(c, t)
	var pinned := false
	var chest := turn(c["chest"])
	var yaw: float = c["chest"][1]
	for entry: Array in [["l", "bow", "hl", "el", "bl"], ["r", "pull", "hr", "er", "br"]]:
		var target: Array = c.get(entry[1], [0.0, 0.0, 0.0, 0.0])
		if target[3] <= 0.001:
			continue
		var side: String = entry[0]
		if before.has(side):
			_roll[side] = before[side]
		else:
			_roll.erase(side)
		_frozen = frozen
		var blade := aim(yaw, c[entry[4]][0], c[entry[4]][1])
		_held = blade
		_arm(side, c[entry[2]], c[entry[3]][0], yaw, chest, blade,
				Vector3(target[0], target[1], target[2]) * leg_scale, clampf(target[3], 0.0, 1.0), t)
		pinned = true
	if pinned:
		_finish()
