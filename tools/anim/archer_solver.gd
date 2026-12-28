extends "res://tools/anim/pose_solver.gd"
## El solver del guerrero más dos canales para tirar con arco: la muñeca se clava en un punto del espacio del personaje.
##   bow   [x, y, z, peso]  muñeca izquierda (la del arco)
##   pull  [x, y, z, peso]  muñeca derecha (la de la cuerda)
##   flip  [grados]         voltereta hacia delante de todo el cuerpo hecho una bola, rodando sobre el suelo
## Los puntos están en metros de un cuerpo masculino; el femenino los escala con la cadera. La orientación de cada mano
## sigue saliendo de `bl` y `br`.


func _init() -> void:
	elbow_step = deg_to_rad(16.0)


func channels(clip: Dictionary, t: float) -> Dictionary:
	var out := super.channels(clip, t)
	var tracks: Dictionary = clip["tracks"]
	for id: String in ["bow", "pull"]:
		out[id] = sample(tracks[id], t, clip.get("loop", false)) if tracks.has(id) else [0.0, 0.0, 0.0, 0.0]
	out["flip"] = sample(tracks["flip"], t, false) if tracks.has("flip") else [0.0]
	return out


func solve(c: Dictionary, t := 0.0) -> void:
	var before := _roll.duplicate()
	var poles := _poles.duplicate()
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
		if poles.has(side):
			_poles[side] = poles[side]
		else:
			_poles.erase(side)
		_frozen = frozen
		var blade := aim(yaw, c[entry[4]][0], c[entry[4]][1])
		_held = blade
		_arm(side, c[entry[2]], c[entry[3]][0], yaw, chest, blade,
				Vector3(target[0], target[1], target[2]) * leg_scale, clampf(target[3], 0.0, 1.0), t)
		pinned = true
	if pinned:
		_finish()
	var angle := fposmod(float(c.get("flip", [0.0])[0]), 360.0)
	if angle > 0.01:
		_tumble(deg_to_rad(angle))


## Gira la pose ya resuelta alrededor de su centro y la baja o sube hasta que lo más bajo toque el suelo.
func _tumble(angle: float) -> void:
	var middle := (at("pelvis") + at("spine_03")) / 2.0
	var spin := Transform3D(Basis(Vector3.RIGHT, angle), middle) * Transform3D(Basis.IDENTITY, -middle)
	for i in range(1, global.size()):
		global[i] = spin * global[i]
	var lowest := 9.0
	for spot: Array in [["pelvis", 0.13], ["spine_02", 0.13], ["spine_03", 0.14], ["Head", 0.14], ["ball_l", 0.03], ["ball_r", 0.03],
			["foot_l", 0.06], ["foot_r", 0.06], ["calf_l", 0.06], ["calf_r", 0.06], ["hand_l", 0.05], ["hand_r", 0.05]]:
		lowest = minf(lowest, at(spot[0]).y - float(spot[1]))
	for i in range(1, global.size()):
		global[i].origin.y -= lowest
	var pelvis: int = _id["pelvis"]
	pose[pelvis] = (global[skeleton.get_bone_parent(pelvis)].basis.inverse() * global[pelvis].basis).get_rotation_quaternion()
