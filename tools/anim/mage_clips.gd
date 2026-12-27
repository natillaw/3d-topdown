extends RefCounted
## Clips propios del mago (prefijo mag_), descritos por poses clave. Canales en pose_solver.gd; formato en warrior_clips.gd.
## Tras cambiar algo: tools/build_warrior_anims.sh class=mage
##
## El mago va erguido y sin prisa: el bastón (mano derecha, br = hacia dónde apunta el cristal) dirige, la izquierda
## libre habla. Cada hechizo tiene su silueta: dardo con la mano, estoque con el bastón, golpe a dos manos; lanza
## baja (rayo), clavar el bastón (nova), arrancar del suelo (muro), agarrar y tirar (vórtice), abrirse (escudo),
## bajar el cielo (meteoro) y latigazo recto (cadena).
## Solo tambaleo, abierto y muerte mueven la raíz: lanzar no desplaza al personaje.

const AFTER := {
	"mag_bolt_1": "mag_idle", "mag_bolt_2": "mag_bolt_1", "mag_bolt_3": "mag_bolt_2", "mag_ray_raise": "mag_idle",
	"mag_ray_hold": "mag_ray_raise", "mag_ray_release": "mag_ray_hold", "mag_blink": "mag_idle", "mag_nova": "mag_idle",
	"mag_wall": "mag_idle", "mag_vortex": "mag_idle", "mag_shield": "mag_idle", "mag_meteor": "mag_idle",
	"mag_chain": "mag_idle", "mag_block_hit": "mag_block", "mag_flinch_l": "mag_idle", "mag_flinch_r": "mag_idle",
	"mag_stagger": "mag_idle", "mag_opened": "mag_stagger", "mag_jump_start": "mag_idle", "mag_jump_rise": "mag_jump_start",
	"mag_jump_fall": "mag_jump_rise", "mag_jump_land": "mag_jump_fall", "mag_death": "mag_idle",
}

const GUARD := {
	"root": [0, 0], "hip": [0, -0.05, 0], "hipr": [0, -16, 0], "chest": [2, -14, 0], "head": [2, 0, 0],
	"fl": [0.15, 0.15, 8, 0, 0], "fr": [-0.16, -0.10, -30, 0, 0],
	"hr": [-60, -48, 0.76], "br": [-16, 80], "hl": [44, -56, 0.78], "er": [0], "el": [0], "two": [0], "along": [0.35], "fist": [0],
}


static func guard(changes := {}) -> Dictionary:
	var out := GUARD.duplicate(true)
	out.merge(changes, true)
	return out


static func all() -> Dictionary:
	var clips := {}
	_moving(clips)
	_bolts(clips)
	_ray(clips)
	_spells(clips)
	_reactions(clips)
	for id: String in AFTER:
		clips[id]["after"] = AFTER[id]
	for id: String in clips:
		var clip: Dictionary = clips[id]
		clip["tracks"] = {}
		for row: Array in clip["keys"]:
			for channel: String in row[1]:
				if not clip["tracks"].has(channel):
					clip["tracks"][channel] = []
				clip["tracks"][channel].append([float(row[0]), row[1][channel]])
	return clips


static func _moving(c: Dictionary) -> void:
	# Quieto: respira despacio, el bastón oscila y la mano libre juega con la magia, palma arriba.
	c["mag_idle"] = {"length": 3.2, "loop": true, "upper": true, "keys": [
		[0.0, guard()],
		[0.8, {"hip": [0.006, -0.062, 0.0], "chest": [4, -15, 0], "br": [-14, 78], "hl": [40, -52, 0.76]}],
		[1.6, {"hip": [0, -0.05, 0], "chest": [1, -13, 0], "hl": [22, -34, 0.66], "head": [8, 14, 0], "br": [-10, 81]}],
		[2.3, {"hl": [28, -30, 0.64], "head": [7, 10, 0], "chest": [3, -14, 0], "hip": [-0.004, -0.06, 0]}],
		[3.2, guard()],
	]}
	# Trote erguido: el bastón por delante y la mano libre atrás, como si apartara el aire.
	var base := {"root": [0, 0], "hip": [0, -0.11, 0], "hipr": [10, -8, 0], "chest": [15, -10, 0], "head": [2, 0, 0],
			"hr": [-50, -48, 0.70], "br": [-6, 58], "hl": [70, -48, 0.82], "two": [0], "fist": [0.2]}
	var t := 0.44
	c["mag_run"] = {"length": t, "loop": true, "upper": false, "speed": 3.6, "keys": [
		[0.0, base.merged({"fl": [0.09, 0.40, 2, -10, 0], "fr": [-0.09, -0.40, -8, 46, 0.10]})],
		[t * 0.25, {"hip": [0.012, -0.15, 0], "fl": [0.09, 0.0, 2, 0, 0.001], "fr": [-0.10, -0.14, -6, 60, 0.26],
				"hr": [-50, -52, 0.70], "br": [-6, 54]}],
		[t * 0.375, {"fr": [-0.10, 0.20, -4, 14, 0.16]}],
		[t * 0.5, base.merged({"fr": [-0.09, 0.40, -4, -10, 0], "fl": [0.09, -0.40, 6, 46, 0.10], "hipr": [10, 8, 0],
				"chest": [15, -22, 0], "hr": [-52, -46, 0.72], "hl": [44, -52, 0.82]}, true)],
		[t * 0.75, {"hip": [-0.012, -0.15, 0], "fr": [-0.09, 0.0, -4, 0, 0.001], "fl": [0.10, -0.14, 4, 60, 0.26],
				"hr": [-50, -52, 0.70], "br": [-6, 54]}],
		[t * 0.875, {"fl": [0.10, 0.20, 2, 14, 0.16]}],
		[t, base.merged({"fl": [0.09, 0.40, 2, -10, 0], "fr": [-0.09, -0.40, -8, 46, 0.10]})],
	]}
	# De lado (hacia su izquierda): pasos sin cruzar, el pecho siempre al frente.
	var side := guard({"hip": [0, -0.12, 0], "hipr": [4, 0, 0], "chest": [5, -8, 0]})
	side.erase("fl")
	side.erase("fr")
	var s := 0.44
	c["mag_walk_side"] = {"length": s, "loop": true, "upper": false, "speed": 1.8, "keys": [
		[0.0, side.merged({"fl": [0.46, 0.04, 14, 0, 0.001], "fr": [-0.34, -0.04, -20, 0, 0.001]})],
		[s * 0.25, {"hip": [0.03, -0.10, 0], "fl": [0.26, 0.04, 14, 0, 0.001], "fr": [-0.18, -0.04, -20, 0, 0.09],
				"hl": [50, -52, 0.78]}],
		[s * 0.5, side.merged({"fl": [0.06, 0.04, 14, 0, 0.001], "fr": [-0.02, -0.04, -20, 0, 0.001]})],
		[s * 0.75, {"hip": [-0.03, -0.10, 0], "fr": [-0.18, -0.04, -20, 0, 0.001], "fl": [0.26, 0.04, 14, 0, 0.09],
				"hl": [40, -56, 0.80]}],
		[s, side.merged({"fl": [0.46, 0.04, 14, 0, 0.001], "fr": [-0.34, -0.04, -20, 0, 0.001]})],
	]}
	# Hacia atrás: sin perder de vista al rival, apoyando la punta.
	var back := guard({"hip": [0, -0.11, -0.02], "hipr": [4, -10, 0], "chest": [8, -12, 0]})
	back.erase("fl")
	back.erase("fr")
	var b := 0.50
	c["mag_walk_back"] = {"length": b, "loop": true, "upper": false, "speed": 2.4, "keys": [
		[0.0, back.merged({"fl": [0.13, -0.30, 8, 0, 0.001], "fr": [-0.14, 0.30, -14, 0, 0.001]})],
		[b * 0.25, {"hip": [0.01, -0.09, -0.02], "fl": [0.13, 0.0, 8, 0, 0.001], "fr": [-0.14, 0.0, -14, 20, 0.12],
				"hl": [52, -50, 0.78]}],
		[b * 0.5, back.merged({"fl": [0.13, 0.30, 8, 0, 0.001], "fr": [-0.14, -0.30, -14, 0, 0.001]})],
		[b * 0.75, {"hip": [-0.01, -0.09, -0.02], "fr": [-0.14, 0.0, -14, 0, 0.001], "fl": [0.13, 0.0, 8, 20, 0.12],
				"hl": [38, -58, 0.80]}],
		[b, back.merged({"fl": [0.13, -0.30, 8, 0, 0.001], "fr": [-0.14, 0.30, -14, 0, 0.001]})],
	]}


static func _bolts(c: Dictionary) -> void:
	# 1. Con la mano libre: la recoge junto a las costillas y suelta el dardo con la palma, brazo entero.
	c["mag_bolt_1"] = {"length": 0.66, "contact": [0.14, 0.18], "chain": 0.36, "upper": true, "keys": [
		[0.0, guard()],
		[0.09, {"hipr": [0, 4, 0], "chest": [-4, 24, 0], "hl": [70, -14, 0.42], "br": [-20, 72], "hip": [-0.02, -0.08, -0.04]}],
		[0.14, {"hipr": [4, -30, 0], "chest": [8, -40, 0], "hl": [34, 2, 0.98], "br": [-4, 74], "hip": [0.01, -0.13, 0.08],
				"hr": [-70, -40, 0.72], "head": [2, 0, 0], "fl": [0.15, 0.32, 8, 0, 0]}],
		[0.22, {"chest": [8, -44, 0], "hl": [34, 6, 0.99]}],
		[0.36, {"hipr": [2, -24, 0], "chest": [4, -28, 0], "hl": [44, -18, 0.80], "br": [-14, 76], "hip": [0, -0.10, 0.04],
				"fl": [0.15, 0.32, 8, 0, 0], "hr": [-52, -46, 0.74]}],
		[0.66, guard()],
	]}
	# 2. Estoque de bastón: lo recoge atrás y clava el cristal hacia delante; la izquierda vuela atrás.
	c["mag_bolt_2"] = {"length": 0.66, "contact": [0.13, 0.17], "chain": 0.36, "upper": true, "keys": [
		[0.0, guard({"hipr": [2, -24, 0], "chest": [4, -28, 0], "hl": [44, -18, 0.80], "br": [-14, 76], "fl": [0.15, 0.32, 8, 0, 0]})],
		[0.07, {"hipr": [0, -40, 0], "chest": [-2, -58, 0], "hr": [-66, -22, 0.50], "br": [20, 40], "hl": [24, -6, 0.72],
				"hip": [-0.03, -0.09, -0.06]}],
		[0.13, {"hipr": [6, 12, 0], "chest": [12, 26, 0], "hr": [-30, -2, 0.98], "br": [-24, 14], "hl": [104, -34, 0.90],
				"hip": [0.02, -0.17, 0.10], "fr": [-0.16, 0.12, -24, 14, 0]}],
		[0.22, {"chest": [13, 30, 0], "hr": [-30, 0, 0.99], "br": [-26, 12], "hl": [112, -32, 0.92]}],
		[0.36, {"hipr": [2, -4, 0], "chest": [4, 2, 0], "hr": [-44, -26, 0.78], "br": [-10, 52], "hl": [64, -36, 0.80],
				"hip": [0, -0.11, 0.02], "fr": [-0.16, -0.10, -30, 0, 0], "fl": [0.15, 0.32, 8, 0, 0]}],
		[0.66, guard()],
	]}
	# 3. El grande: sube los dos brazos sobre la cabeza y los descarga juntos hacia delante, con un paso.
	c["mag_bolt_3"] = {"length": 0.92, "contact": [0.25, 0.29], "chain": 0.48, "upper": true, "keys": [
		[0.0, guard({"hipr": [2, -4, 0], "chest": [4, 2, 0], "hr": [-44, -26, 0.78], "br": [-10, 52], "hl": [64, -36, 0.80]})],
		[0.09, {"hip": [0, -0.14, -0.04], "chest": [10, -6, 0], "hr": [-60, -10, 0.60], "hl": [60, -10, 0.55], "br": [-10, 70]}],
		[0.18, {"hipr": [-6, -8, 0], "hip": [0, -0.01, -0.08], "chest": [-20, -8, 0], "head": [-10, 0, 0], "hr": [-34, 66, 0.82],
				"br": [-10, 118], "hl": [34, 66, 0.82], "fl": [0.15, 0.15, 8, 10, 0], "fist": [0.6]}],
		[0.25, {"hipr": [12, -6, 0], "hip": [0, -0.24, 0.12], "chest": [24, -6, 0], "head": [4, 0, 0], "hr": [-18, -4, 0.97],
				"br": [4, 10], "hl": [14, -2, 0.97], "fl": [0.18, 0.46, 8, 0, 0], "fist": [0]}],
		[0.34, {"hip": [0, -0.26, 0.12], "chest": [26, -6, 0], "hr": [-18, -10, 0.96], "br": [4, 6], "hl": [16, -6, 0.96]}],
		[0.48, {"hipr": [8, -10, 0], "hip": [0, -0.18, 0.06], "chest": [16, -10, 0], "hr": [-36, -30, 0.80], "br": [-6, 40],
				"hl": [30, -30, 0.75], "fl": [0.18, 0.46, 8, 0, 0]}],
		[0.92, guard()],
	]}


static func _ray(c: Dictionary) -> void:
	# Carga del rayo: de perfil y bajo, el bastón como una lanza a la cadera y la izquierda bajo el cristal.
	var wound := {"root": [0, 0], "hip": [-0.03, -0.20, -0.08], "hipr": [4, -46, 0], "chest": [8, -58, 0], "head": [6, -4, 0],
			"fl": [0.16, 0.38, 6, 0, 0], "fr": [-0.19, -0.24, -60, 0, 0], "hr": [-52, -40, 0.62], "br": [56, 8], "hl": [52, -12, 0.82],
			"two": [1], "along": [0.28], "fist": [0], "er": [0], "el": [0]}
	c["mag_ray_raise"] = {"length": 0.24, "chain": 0.24, "upper": false, "keys": [
		[0.0, guard()],
		[0.10, {"chest": [-4, -30, 0], "hr": [-55, -10, 0.70], "br": [40, 55], "hip": [0, -0.08, -0.04], "two": [0.3]}],
		[0.24, wound],
	]}
	c["mag_ray_hold"] = {"length": 0.32, "loop": true, "upper": false, "keys": [
		[0.0, wound],
		[0.08, {"hr": [-51, -39, 0.62], "br": [57, 9], "hip": [-0.03, -0.206, -0.08], "chest": [8, -59, 0]}],
		[0.16, {"hr": [-53, -41, 0.62], "br": [55, 7], "hip": [-0.034, -0.214, -0.085], "chest": [9, -57, 0]}],
		[0.24, {"hr": [-51, -39, 0.62], "br": [57, 9], "hip": [-0.03, -0.206, -0.08], "chest": [8, -59, 0]}],
		[0.32, wound],
	]}
	# Disparo: todo el cuerpo detrás del cristal y el retroceso lo echa atrás.
	c["mag_ray_release"] = {"length": 0.86, "contact": [0.07, 0.17], "chain": 0.44, "upper": false, "keys": [
		[0.0, wound],
		[0.07, {"hipr": [12, -6, 0], "hip": [0.02, -0.30, 0.18], "chest": [18, 4, 0], "hr": [2, -6, 0.96], "br": [-4, 3],
				"hl": [14, 6, 0.96], "two": [0], "head": [4, 0, 0], "fl": [0.18, 0.56, 6, 0, 0]}],
		[0.14, {"hip": [-0.02, -0.25, 0.02], "chest": [-8, 0, 0], "hr": [2, 10, 0.80], "br": [-4, 22], "head": [-4, 0, 0],
				"hl": [44, 30, 0.90]}],
		[0.26, {"chest": [-11, -4, 0], "hr": [0, 14, 0.74], "br": [-4, 28], "hl": [56, 30, 0.86]}],
		[0.44, {"hipr": [2, -30, 0], "hip": [0, -0.14, -0.02], "chest": [4, -28, 0], "hr": [-48, -36, 0.72], "br": [12, 56],
				"hl": [50, -40, 0.72], "two": [0], "fl": [0.16, 0.38, 6, 0, 0]}],
		[0.86, guard()],
	]}


static func _spells(c: Dictionary) -> void:
	# Destello: aparece recogido, con una rodilla baja, y se despliega.
	c["mag_blink"] = {"length": 0.46, "chain": 0.14, "upper": false, "keys": [
		[0.0, guard({"hip": [0, -0.36, 0], "hipr": [20, -20, 0], "chest": [34, -30, 0], "head": [14, 0, 0], "hr": [-20, -30, 0.45],
				"br": [-40, 74], "hl": [6, -26, 0.40], "fl": [0.20, 0.28, 12, 0, 0], "fr": [-0.22, -0.34, -30, 50, 0]})],
		[0.10, {"hip": [0, -0.20, 0], "chest": [-4, -8, 0], "head": [-6, 0, 0], "hr": [-76, -10, 0.92], "br": [-50, 56],
				"hl": [80, -6, 0.92]}],
		[0.20, {"hip": [0, -0.14, 0], "chest": [-6, -10, 0], "hr": [-72, -20, 0.90], "hl": [78, -14, 0.90]}],
		[0.46, guard()],
	]}
	# Nova: se cruza de brazos, alza el bastón con las puntas de los pies y lo CLAVA; la izquierda barre abierta.
	c["mag_nova"] = {"length": 0.98, "contact": [0.28, 0.34], "chain": 0.60, "upper": false, "keys": [
		[0.0, guard()],
		[0.10, {"hip": [0, -0.20, -0.02], "chest": [24, 6, 0], "head": [16, 0, 0], "hr": [14, -16, 0.52], "br": [10, 82],
				"hl": [-28, -12, 0.55], "fist": [0.8]}],
		[0.20, {"hip": [0, 0.03, 0], "hipr": [-6, -10, 0], "chest": [-16, -10, 0], "head": [-22, 0, 0], "hr": [-24, 58, 0.84],
				"br": [0, 92], "hl": [48, 52, 0.86], "fl": [0.15, 0.15, 8, 22, 0], "fr": [-0.16, -0.10, -30, 22, 0], "fist": [1]}],
		[0.28, {"hip": [0, -0.34, 0.08], "hipr": [14, -12, 0], "chest": [28, -14, 0], "head": [2, 0, 0], "hr": [-18, -40, 0.86],
				"br": [0, 88], "hl": [86, -16, 0.98], "fl": [0.26, 0.30, 20, 0, 0], "fr": [-0.28, -0.22, -44, 0, 0], "fist": [0]}],
		[0.36, {"hip": [0, -0.37, 0.08], "chest": [30, -16, 0], "hl": [104, -12, 0.99]}],
		[0.50, {"hip": [0, -0.35, 0.07], "chest": [26, -16, 0], "head": [-2, 0, 0], "hr": [-20, -40, 0.85], "hl": [112, -8, 0.96]}],
		[0.60, {"hip": [0, -0.22, 0.03], "chest": [14, -14, 0], "hl": [80, -34, 0.82], "fl": [0.26, 0.30, 20, 0, 0],
				"fr": [-0.28, -0.22, -44, 0, 0]}],
		[0.98, guard()],
	]}
	# Muro: hunde el cristal hacia el suelo delante y ARRANCA hacia arriba con los dos brazos.
	c["mag_wall"] = {"length": 0.96, "contact": [0.28, 0.34], "chain": 0.60, "upper": false, "keys": [
		[0.0, guard()],
		[0.15, {"hip": [0, -0.36, 0.04], "hipr": [18, -6, 0], "chest": [40, -6, 0], "head": [20, 0, 0], "hr": [-18, -44, 0.88],
				"br": [6, -34], "hl": [20, -52, 0.92], "fl": [0.22, 0.34, 14, 0, 0], "fr": [-0.22, -0.24, -36, 14, 0], "fist": [1]}],
		[0.22, {"hip": [0, -0.38, 0.03], "chest": [42, -6, 0], "hr": [-20, -48, 0.88], "hl": [22, -56, 0.92]}],
		[0.29, {"hip": [0, -0.02, 0], "hipr": [-6, -6, 0], "chest": [-16, -4, 0], "head": [-14, 0, 0], "hr": [-32, 42, 0.90],
				"br": [-10, 86], "hl": [36, 46, 0.94], "fl": [0.22, 0.34, 14, 14, 0], "fist": [0]}],
		[0.36, {"hip": [0, 0.01, -0.02], "chest": [-20, -4, 0], "hr": [-34, 50, 0.92], "hl": [40, 56, 0.95]}],
		[0.50, {"hip": [0, -0.03, -0.01], "chest": [-14, -6, 0], "head": [-6, 0, 0], "hr": [-36, 40, 0.86], "hl": [42, 44, 0.90]}],
		[0.60, {"hip": [0, -0.08, 0], "chest": [0, -10, 0], "hr": [-48, 0, 0.78], "br": [-12, 80], "hl": [50, -8, 0.78],
				"fl": [0.22, 0.34, 14, 0, 0], "fr": [-0.22, -0.24, -36, 14, 0]}],
		[0.96, guard()],
	]}
	# Vórtice: alarga la mano abierta hacia lejos, la cierra y TIRA hasta el pecho, echando el peso atrás.
	c["mag_vortex"] = {"length": 0.90, "contact": [0.26, 0.32], "chain": 0.56, "upper": false, "keys": [
		[0.0, guard()],
		[0.13, {"hip": [0.01, -0.18, 0.14], "hipr": [10, -34, 0], "chest": [18, -46, 0], "head": [2, 0, 0], "hr": [-84, -36, 0.86],
				"br": [-40, 66], "hl": [40, 4, 0.99], "fl": [0.17, 0.42, 6, 0, 0], "fr": [-0.19, -0.22, -44, 16, 0]}],
		[0.20, {"hip": [0.01, -0.19, 0.15], "chest": [20, -48, 0], "hl": [42, 6, 0.99], "fist": [0]}],
		[0.27, {"hip": [-0.03, -0.20, -0.16], "hipr": [-4, 2, 0], "chest": [-14, 8, 0], "head": [6, 0, 0], "hl": [26, -18, 0.38],
				"fist": [1], "el": [30], "br": [-30, 74], "fl": [0.17, 0.42, 6, -16, 0], "fr": [-0.19, -0.22, -44, 0, 0]}],
		[0.42, {"hip": [-0.03, -0.21, -0.17], "chest": [-16, 12, 0], "hl": [34, -22, 0.36]}],
		[0.56, {"hip": [-0.01, -0.12, -0.06], "chest": [-4, -2, 0], "hl": [40, -38, 0.60], "fist": [0.4], "el": [0],
				"fl": [0.17, 0.42, 6, 0, 0]}],
		[0.90, guard()],
	]}
	# Escudo: recoge el bastón ante el pecho y se abre en cruz.
	c["mag_shield"] = {"length": 0.78, "contact": [0.16, 0.22], "chain": 0.42, "upper": true, "keys": [
		[0.0, guard()],
		[0.08, {"hip": [0, -0.15, 0], "chest": [16, -4, 0], "head": [14, 0, 0], "hr": [6, -16, 0.52], "br": [0, 90], "hl": [-10, -16, 0.55],
				"fist": [1]}],
		[0.16, {"hip": [0, -0.06, 0], "hipr": [-4, -6, 0], "chest": [-12, -4, 0], "head": [-12, 0, 0], "hr": [-84, 10, 0.94],
				"br": [-44, 74], "hl": [86, 12, 0.97], "fist": [0]}],
		[0.28, {"chest": [-14, -4, 0], "hr": [-86, 14, 0.96], "hl": [88, 18, 0.98]}],
		[0.42, {"hip": [0, -0.07, 0], "chest": [-6, -8, 0], "head": [-4, 0, 0], "hr": [-72, -14, 0.86], "br": [-26, 78], "hl": [72, -18, 0.84]}],
		[0.78, guard()],
	]}
	# Meteoro: brazo al cielo, agarra algo allá arriba y lo BAJA de golpe hasta señalar el suelo.
	c["mag_meteor"] = {"length": 1.14, "contact": [0.40, 0.46], "chain": 0.72, "upper": false, "keys": [
		[0.0, guard()],
		[0.09, {"hip": [0, -0.20, 0], "chest": [20, 6, 0], "hl": [30, -46, 0.55], "head": [6, 0, 0]}],
		[0.22, {"hip": [0, 0.02, -0.03], "hipr": [-6, -10, 0], "chest": [-18, -16, 0], "head": [-32, 0, 0], "hr": [-80, -34, 0.90],
				"br": [-50, 70], "hl": [40, 80, 0.98], "fist": [0], "fl": [0.17, 0.22, 8, 10, 0], "fr": [-0.19, -0.16, -36, 0, 0]}],
		[0.32, {"hip": [0, 0.03, -0.05], "chest": [-22, -20, 0], "hl": [56, 82, 0.98], "fist": [1], "el": [0]}],
		[0.40, {"hip": [0, -0.32, 0.12], "hipr": [14, -24, 0], "chest": [32, -34, 0], "head": [10, 0, 0], "hr": [-84, -26, 0.92],
				"br": [-70, 40], "hl": [28, -42, 0.99], "fl": [0.19, 0.44, 8, 0, 0], "fr": [-0.22, -0.26, -46, 10, 0]}],
		[0.46, {"hip": [0, -0.37, 0.13], "chest": [36, -36, 0], "hl": [28, -46, 0.99]}],
		[0.60, {"hip": [0, -0.35, 0.12], "chest": [32, -34, 0], "head": [2, 0, 0], "hl": [28, -40, 0.97]}],
		[0.72, {"hip": [0, -0.20, 0.06], "chest": [16, -26, 0], "hl": [34, -40, 0.80], "br": [-30, 66], "hr": [-64, -40, 0.80], "fist": [0.3],
				"fl": [0.19, 0.44, 8, 0, 0]}],
		[1.14, guard()],
	]}
	# Cadena de rayos: se carga junto a la oreja y suelta un latigazo recto que se queda temblando.
	c["mag_chain"] = {"length": 0.78, "contact": [0.14, 0.20], "chain": 0.44, "upper": true, "keys": [
		[0.0, guard()],
		[0.08, {"hipr": [0, 8, 0], "chest": [-8, 30, 0], "head": [0, 0, 0], "hl": [86, 30, 0.44], "br": [-20, 80], "hip": [-0.03, -0.10, -0.06],
				"fist": [1], "el": [20]}],
		[0.14, {"hipr": [6, -44, 0], "chest": [10, -62, 0], "hl": [62, 6, 0.99], "hr": [-72, -46, 0.84], "br": [-30, 72],
				"hip": [0.02, -0.19, 0.10], "fist": [0], "el": [0], "fl": [0.15, 0.40, 8, 0, 0]}],
		[0.19, {"hl": [60, 10, 0.99], "chest": [9, -65, 0]}],
		[0.24, {"hl": [65, 4, 0.99], "chest": [11, -61, 0]}],
		[0.29, {"hl": [61, 9, 0.99], "chest": [9, -64, 0]}],
		[0.44, {"hipr": [2, -30, 0], "chest": [4, -36, 0], "hl": [50, -16, 0.82], "hip": [0, -0.12, 0.04], "fl": [0.15, 0.40, 8, 0, 0]}],
		[0.78, guard()],
	]}


static func _reactions(c: Dictionary) -> void:
	# Defensa: el bastón atravesado y la palma por delante.
	var ward := guard({"hip": [0, -0.18, -0.04], "hipr": [6, -30, 0], "chest": [10, -30, 0], "head": [8, 0, 0], "fl": [0.17, 0.24, 8, 0, 0],
			"fr": [-0.19, -0.20, -44, 0, 0], "hr": [-8, -12, 0.55], "br": [86, 56], "hl": [32, -4, 0.82]})
	c["mag_block"] = {"length": 1.4, "loop": true, "upper": true, "keys": [
		[0.0, ward], [0.7, {"hip": [0, -0.195, -0.04], "hl": [32, -6, 0.81]}], [1.4, ward]]}
	c["mag_block_hit"] = {"length": 0.30, "chain": 0.18, "upper": true, "keys": [
		[0.0, ward],
		[0.05, {"hip": [0, -0.26, -0.14], "chest": [-8, -34, 0], "head": [14, 0, 0], "hl": [34, 4, 0.60]}],
		[0.30, ward],
	]}
	for side: float in [1.0, -1.0]:
		c["mag_flinch_l" if side > 0.0 else "mag_flinch_r"] = {"length": 0.30, "chain": 0.0, "upper": true, "keys": [
			[0.0, guard()],
			[0.04, {"chest": [-14, -14 - 44 * side, 18 * side], "hip": [-0.05 * side, -0.06, -0.05], "hr": [-58, -30, 0.7], "br": [-30, 66], "hl": [66, -30, 0.7]}],
			[0.07, {"head": [-20, -46 * side, 28 * side], "hipr": [0, -16 - 12 * side, 4 * side]}],
			[0.12, {"chest": [-8, -14 - 34 * side, 14 * side], "hip": [-0.04 * side, -0.06, -0.04]}],
			[0.30, guard()],
		]}
	c["mag_stagger"] = {"length": 0.60, "chain": 0.60, "upper": false, "keys": [
		[0.0, guard()],
		[0.07, {"hipr": [-10, -10, 0], "chest": [-26, -4, 6], "head": [-34, 6, 8], "hip": [0, -0.08, -0.14], "hr": [-70, 10, 0.9], "br": [-60, 40],
				"hl": [80, 30, 0.9], "root": [0, -0.10], "fr": [-0.16, -0.20, -40, 0, 0]}],
		[0.18, {"fr": [-0.22, -0.58, -44, 0, 0], "fl": [0.14, 0.08, 12, -16, 0], "hip": [-0.02, -0.18, -0.10], "root": [0, -0.28]}],
		[0.36, {"fl": [0.20, -0.30, 24, 0, 0], "hip": [0.03, -0.24, -0.02], "root": [0, -0.40], "chest": [20, -14, 6], "head": [24, -6, 6],
				"hr": [-50, -30, 0.80], "br": [-20, 74], "hl": [58, -40, 0.90]}],
		[0.60, opened(-0.40)],
	]}
	c["mag_opened"] = {"length": 1.0, "loop": true, "upper": false, "keys": [
		[0.0, opened()],
		[0.25, {"chest": [38, -4, 9], "head": [48, 10, 14], "hl": [34, -74, 0.95], "hip": [0.02, -0.43, 0.0]}],
		[0.5, {"chest": [34, -12, 0], "head": [42, -2, 0], "hip": [0, -0.42, 0.0]}],
		[0.75, {"chest": [38, -16, -7], "head": [48, -12, -14], "hl": [48, -70, 0.93], "hip": [-0.02, -0.43, 0.0]}],
		[1.0, opened()],
	]}
	var tuck := {"root": [0, 0], "hip": [0, 0.0, 0], "hipr": [8, -12, 0], "chest": [12, -12, 0], "head": [6, 0, 0], "fl": [0.13, 0.14, 8, 30, 0.38],
			"fr": [-0.13, -0.10, -10, 46, 0.22], "hr": [-66, -24, 0.80], "br": [-20, 66], "hl": [70, -20, 0.80], "fist": [0], "two": [0]}
	var fall := {"root": [0, 0], "hip": [0, 0, 0], "hipr": [0, -12, 0], "chest": [6, -12, 0], "head": [14, 0, 0], "fl": [0.15, 0.10, 8, 26, 0.10],
			"fr": [-0.15, -0.12, -10, 34, 0.05], "hr": [-72, -4, 0.82], "br": [-28, 72], "hl": [78, 4, 0.86], "fist": [0], "two": [0]}
	c["mag_jump_start"] = {"length": 0.14, "chain": 0.14, "upper": false, "keys": [
		[0.0, guard({"hip": [0, -0.22, 0], "chest": [22, -14, 0], "hl": [50, -64, 0.8]})],
		[0.06, {"hip": [0, 0.02, 0], "chest": [0, -12, 0], "fl": [0.13, 0.10, 8, 44, 0.05], "fr": [-0.13, -0.14, -10, 50, 0.05], "hr": [-60, 0, 0.8], "hl": [66, 30, 0.86]}],
		[0.14, tuck],
	]}
	c["mag_jump_rise"] = {"length": 0.5, "loop": true, "upper": true, "keys": [[0.0, tuck], [0.25, {"hl": [72, -14, 0.80], "hr": [-68, -20, 0.80]}], [0.5, tuck]]}
	c["mag_jump_fall"] = {"length": 0.4, "loop": true, "upper": true, "keys": [[0.0, fall], [0.2, {"hl": [78, 10, 0.86], "hr": [-72, 0, 0.82]}], [0.4, fall]]}
	c["mag_jump_land"] = {"length": 0.32, "chain": 0.12, "upper": true, "keys": [
		[0.0, fall.merged({"fl": [0.17, 0.16, 12, 0, 0], "fr": [-0.18, -0.12, -30, 0, 0], "hip": [0, -0.06, 0]}, true)],
		[0.07, {"hip": [0, -0.32, 0.02], "hipr": [14, -14, 0], "chest": [30, -12, 0], "head": [6, 0, 0], "hr": [-58, -40, 0.80], "br": [-12, 78], "hl": [52, -44, 0.84]}],
		[0.12, {"hip": [0, -0.30, 0.02], "chest": [28, -12, 0]}],
		[0.32, guard()],
	]}
	# Muerte: dos pasos sin fuerza, las rodillas ceden y cae de espaldas con los brazos abiertos.
	c["mag_death"] = {"length": 1.5, "chain": 1.5, "upper": false, "keys": [
		[0.0, guard()],
		[0.14, {"chest": [-24, -4, 8], "head": [-32, 10, 10], "hip": [0, -0.08, -0.12], "hr": [-72, 6, 0.9], "br": [-60, 46], "hl": [80, 24, 0.9],
				"fr": [-0.18, -0.34, -40, 0, 0], "root": [0, -0.12]}],
		[0.42, {"chest": [22, -8, 6], "head": [32, 0, 10], "hip": [0.02, -0.40, -0.18], "hr": [-62, -46, 0.86], "br": [-60, 30],
				"hl": [50, -60, 0.9], "fl": [0.18, -0.05, 16, 0, 0], "root": [0, -0.30]}],
		[0.80, {"hipr": [-62, -10, 4], "chest": [-58, -10, 6], "head": [-36, 8, 6], "hip": [0, -0.68, -0.44], "hr": [-84, 10, 0.92],
				"br": [-80, 0], "hl": [86, 16, 0.92], "root": [0, -0.50], "fl": [0.18, -0.05, 16, -30, 0], "fr": [-0.22, -0.40, -30, -20, 0]}],
		[1.02, {"hipr": [-86, -10, 4], "chest": [-86, -10, 6], "head": [-78, 14, 6], "hip": [0, -0.80, -0.56], "hr": [-88, 60, 0.94],
				"br": [-90, 6], "hl": [88, 62, 0.94], "fl": [0.20, -0.02, 20, -40, 0.02], "fr": [-0.22, -0.30, -30, -40, 0.02]}],
		[1.14, {"hip": [0, -0.77, -0.57], "chest": [-80, -10, 6], "head": [-70, 14, 6]}],
		[1.30, {"hip": [0, -0.81, -0.58], "chest": [-86, -10, 6], "head": [-82, 18, 6]}],
		[1.5, {"hip": [0, -0.81, -0.58], "chest": [-86, -10, 6], "head": [-82, 18, 6]}],
	]}


## Abierto: rodilla en tierra, colgado del bastón clavado y la cabeza caída.
static func opened(z := 0.0) -> Dictionary:
	return {"root": [0, z], "hip": [0, -0.42, 0], "hipr": [18, -10, 0], "chest": [34, -10, 0], "head": [44, 2, 0],
			"fl": [0.20, z + 0.30, 16, 0, 0], "fr": [-0.16, z - 0.34, -8, 62, 0], "hr": [-10, -8, 0.72], "br": [0, 86],
			"hl": [38, -72, 0.94], "fist": [0], "two": [0], "er": [0], "el": [0]}
