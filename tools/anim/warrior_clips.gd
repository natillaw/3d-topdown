extends RefCounted
## Clips propios del guerrero, descritos por poses clave. El significado de cada canal está en pose_solver.gd.
## Tras cambiar algo: tools/build_warrior_anims.sh
##
## Cada clip: `length`, `loop`, `contact` [inicio, fin] del golpe, `chain` (desde cuándo puede empezar el siguiente),
## `upper` (sirve encima de las piernas de andar) y `keys` [[segundo, {canal: valores}], ...]. Un canal que falta en
## una pose clave no se toca en ese instante: así cadera, pecho y brazo llevan ritmos distintos.

## Clip del que viene cada uno: hereda el giro del antebrazo para enlazar sin tirón. El anterior va siempre antes en la lista.
const AFTER := {
	"basic_1": "idle", "basic_1_run": "idle", "basic_2": "basic_1", "basic_3": "basic_2", "heavy_raise": "idle", "heavy_hold": "heavy_raise",
	"heavy_release": "heavy_hold", "charge_start": "idle", "charge_run": "charge_start", "charge_hit": "charge_run",
	"counter_hit": "counter_hold", "war_cry": "idle", "stomp": "idle", "thrust": "idle", "whirl_start": "idle",
	"whirl_loop": "whirl_start", "whirl_end": "whirl_loop", "block_hit": "block", "parry": "block", "flinch_l": "idle", "flinch_r": "idle",
	"stagger": "idle", "opened": "stagger", "jump_rise": "idle", "jump_fall": "jump_rise", "jump_land": "jump_fall",
	"run": "idle", "step_f": "idle", "step_b": "idle", "step_l": "idle", "step_r": "idle", "push": "idle", "brake": "idle",
	"ber_basic_1": "ber_idle", "ber_basic_2": "ber_basic_1", "ber_basic_3": "ber_basic_2", "ber_charge_hit": "ber_charge_run", "ber_war_cry": "ber_idle",
	"muro_basic_1": "muro_idle", "muro_basic_2": "muro_basic_1", "muro_basic_3": "muro_basic_2", "muro_block_hit": "muro_block",
	"muro_charge_hit": "muro_charge_run", "cab_basic_1": "cab_idle", "cab_basic_2": "cab_basic_1", "cab_basic_3": "cab_basic_2",
	"cab_thrust": "cab_idle", "cab_counter_hit": "cab_counter_hold",
}

const GUARD := {
	"root": [0, 0], "hip": [0, -0.12, 0], "hipr": [6, -30, 0], "chest": [11, -26, 0], "head": [6, 0, 0],
	"fl": [0.19, 0.28, 14, 0, 0], "fr": [-0.22, -0.24, -46, 4, 0],
	"hr": [12, -42, 0.70], "br": [28, 48], "hl": [42, -34, 0.62], "er": [0], "el": [0], "two": [1], "fist": [1],
}


## La guardia después de haber avanzado `z` metros, con cambios encima.
static func guard(z := 0.0, changes := {}, base := GUARD) -> Dictionary:
	var out := base.duplicate(true)
	out["root"] = [0, z]
	for foot: String in ["fl", "fr"]:
		out[foot][1] += z
	out.merge(changes, true)
	return out


static func all() -> Dictionary:
	var clips := {}
	_basics(clips)
	_heavy(clips)
	_skills(clips)
	_defence(clips)
	_locomotion(clips)
	_reactions(clips)
	_berserker(clips)
	_wall(clips)
	_knight(clips)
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


static func _basics(c: Dictionary) -> void:
	# Quieto en guardia: espada a dos manos delante de la cadera derecha. Respira (pecho y hombros), pasa el peso de una
	# pierna a otra, mira y mece la punta. También es el reposo del bandido: a 100 px tiene que verse vivo.
	c["idle"] = {"length": 3.6, "loop": true, "upper": true, "keys": [
		[0.0, guard()],
		[0.45, {"hip": [0.045, -0.150, 0.02], "hipr": [7, -27, 3], "chest": [15, -24, 1], "hr": [13, -48, 0.69], "br": [27, 40]}],
		[0.90, {"hip": [0.085, -0.115, 0.03], "hipr": [6, -24, 5], "chest": [7, -20, 2], "head": [3, 12, 0], "hr": [11, -36, 0.72], "br": [24, 60]}],
		[1.35, {"hip": [0.05, -0.150, 0.015], "chest": [15, -25, 1], "hr": [13, -47, 0.69], "br": [28, 41]}],
		[1.80, {"hip": [0.0, -0.110, 0.0], "hipr": [6, -30, 0], "chest": [6, -28, 0], "head": [5, 0, 0], "hr": [12, -37, 0.71], "br": [31, 58]}],
		[2.25, {"hip": [-0.045, -0.150, -0.015], "hipr": [7, -34, -3], "chest": [15, -30, -1], "hr": [10, -48, 0.69], "br": [33, 40]}],
		[2.70, {"hip": [-0.075, -0.115, -0.025], "hipr": [6, -37, -5], "chest": [7, -33, -2], "head": [6, -12, 0], "hr": [9, -36, 0.72], "br": [32, 58]}],
		[3.15, {"hip": [-0.035, -0.150, -0.01], "chest": [15, -29, -1], "hr": [11, -47, 0.69], "br": [29, 41]}],
		[3.60, guard()],
	]}
	# 1. Del hombro derecho a la cadera izquierda: carga atrás, la cadera abre, el pecho la sigue y la hoja llega la última;
	# se pasa un poco y se recoge donde empieza el 2.
	c["basic_1"] = {"length": 0.66, "contact": [0.09, 0.14], "chain": 0.34, "upper": true, "keys": [
		[0.0, guard()],
		[0.035, {"hipr": [4, -48, 0], "hip": [-0.05, -0.15, -0.09]}],
		[0.05, {"chest": [-6, -62, -9], "head": [6, -4, 0], "hr": [-12, 34, 0.62], "br": [30, 126], "root": [0, 0.05]}],
		[0.075, {"hipr": [8, 4, 0], "hip": [0, -0.20, 0.06]}],
		[0.09, {"chest": [9, -16, 0], "hr": [16, 12, 0.90], "br": [10, 74], "fr": [-0.16, 0.66, -8, 0, 0], "fl": [0.19, 0.28, 14, 0, 0]}],
		[0.115, {"chest": [18, 14, 3], "hr": [24, -14, 0.97], "br": [12, 8]}],
		[0.14, {"hipr": [10, 28, 0], "chest": [23, 36, 7], "hr": [38, -34, 0.95], "br": [46, -24], "root": [0, 0.28], "head": [8, 8, 0]}],
		[0.20, {"hipr": [11, 38, 0], "hip": [0.04, -0.28, 0.10], "chest": [24, 56, 10], "hr": [54, -46, 0.86], "br": [92, -32], "root": [0, 0.31]}],
		[0.34, {"hipr": [8, 30, 0], "hip": [0.03, -0.21, 0.04], "chest": [17, 45, 6], "hr": [50, -42, 0.72], "br": [104, -16], "root": [0, 0.31],
				"fl": [0.19, 0.28, 30, 16, 0], "fr": [-0.16, 0.66, -8, 0, 0], "head": [6, 4, 0]}],
		[0.66, guard(0.31)],
	]}
	# El mismo tajo cuando venía corriendo (solo dibujo): zancada larga del pie derecho y todo el cuerpo detrás.
	var dash: Dictionary = c["basic_1"].duplicate(true)
	for row: Array in dash["keys"]:
		for id: String in ["root", "fl", "fr", "hip"]:
			row[1].erase(id)
	dash["keys"][0][1].merge({"root": [0, 0], "hip": [0, -0.15, 0.03], "fl": [0.12, 0.10, 8, 6, 0], "fr": [-0.14, -0.30, -20, 40, 0.06]})
	dash["keys"][2][1].merge({"hip": [-0.02, -0.12, 0.02]})
	dash["keys"][4][1].merge({"root": [0, 0.27], "hip": [0, -0.20, 0.08], "fr": [-0.14, 0.98, -6, -8, 0]})
	dash["keys"][6][1].merge({"root": [0, 0.42], "hip": [0.02, -0.30, 0.10], "fr": [-0.14, 0.98, -6, 0, 0], "fl": [0.12, 0.10, 20, 44, 0]})
	dash["keys"][7][1].merge({"root": [0, 0.56], "hip": [0.03, -0.30, 0.09]})
	dash["keys"][8][1].merge({"root": [0, 0.62], "hip": [0.03, -0.22, 0.04], "fr": [-0.14, 0.98, -6, 0, 0], "fl": [0.12, 0.10, 20, 50, 0.02]})
	dash["keys"][9][1].merge(guard(0.62))
	c["basic_1_run"] = dash
	# 2. La hoja sigue hacia atrás por la izquierda y vuelve en un revés ancho de la cintura al pecho, con el
	# pie izquierdo dando el paso; termina abierta a la derecha.
	c["basic_2"] = {"length": 0.68, "contact": [0.09, 0.14], "chain": 0.35, "upper": true, "keys": [
		[0.0, {"root": [0, 0], "hipr": [8, 30, 0], "hip": [0.03, -0.21, 0.04], "chest": [17, 45, 6], "head": [6, 4, 0], "hr": [50, -42, 0.72],
				"br": [104, -16], "hl": [42, -34, 0.62], "fr": [-0.16, 0.35, -8, 0, 0], "fl": [0.19, -0.03, 30, 16, 0], "two": [1], "fist": [1]}],
		[0.05, {"hipr": [6, 48, 0], "hip": [0.07, -0.30, -0.03], "chest": [10, 74, 2], "head": [6, -22, 0], "hr": [72, -26, 0.75], "br": [134, -4], "root": [0, 0.05],
				"two": [0], "hl": [20, -20, 0.6]}],
		[0.085, {"hipr": [8, 14, 0], "chest": [12, 44, 0], "hr": [50, -24, 0.95], "br": [88, 0], "fl": [0.20, 0.66, 14, 0, 0]}],
		[0.115, {"chest": [12, -6, 0], "hr": [6, -20, 0.99], "br": [20, 2], "two": [0], "hl": [62, -18, 0.8]}],
		[0.14, {"hipr": [6, -52, 0], "hip": [-0.04, -0.31, 0.10], "chest": [11, -52, 0], "hr": [-22, -16, 0.98], "br": [-36, 2], "root": [0, 0.28], "head": [6, 18, 0]}],
		[0.20, {"hipr": [4, -68, 0], "chest": [8, -86, -3], "hr": [-52, -8, 0.90], "br": [-84, 10], "root": [0, 0.31], "head": [4, 30, 0], "two": [0], "hl": [78, -10, 0.85]}],
		# La izquierda vuelve al pomo por delante del pecho antes de agarrar: de golpe daba un latigazo.
		[0.27, {"hl": [8, 6, 0.8], "bl": [-112, 58], "two": [0]}],
		[0.35, {"hipr": [0, -40, 0], "hip": [-0.04, -0.15, 0.0], "chest": [-2, -48, -6], "hr": [-18, 34, 0.62], "br": [-140, 58], "two": [1],
				"fl": [0.20, 0.66, 14, 0, 0], "fr": [-0.16, 0.35, -34, 18, 0], "head": [2, -4, 0], "root": [0, 0.31]}],
		[0.68, guard(0.31)],
	]}
	# 3. Remate por encima de la cabeza: sube la hoja desde donde quedó, se estira entero y cae con todo el peso; se hunde
	# de más y rebota.
	c["basic_3"] = {"length": 0.82, "contact": [0.13, 0.18], "chain": 0.42, "upper": true, "keys": [
		[0.0, {"root": [0, 0], "hipr": [0, -40, 0], "hip": [-0.04, -0.15, 0.0], "chest": [-2, -48, -6], "head": [2, -4, 0], "hr": [-18, 34, 0.62], "br": [-140, 58],
				"hl": [42, -34, 0.62], "fl": [0.20, 0.35, 14, 0, 0], "fr": [-0.16, 0.04, -34, 18, 0], "two": [1], "fist": [1]}],
		[0.062, {"hipr": [-10, -16, 0], "hip": [0, 0.04, -0.03], "chest": [-24, -16, 0], "head": [-8, 0, 0], "hr": [12, 76, 0.76], "br": [12, 152], "root": [0, 0.10], "fl": [0.20, 0.35, 14, 14, 0]}],
		[0.092, {"hipr": [8, 0, 0], "hip": [0, -0.04, 0.09], "chest": [-14, -6, 0], "hr": [18, 66, 0.86], "br": [12, 134]}],
		[0.12, {"chest": [10, 2, 0], "hr": [21, 26, 0.95], "br": [8, 62], "fr": [-0.18, 0.86, -10, 0, 0]}],
		[0.143, {"chest": [24, 4, 0], "hr": [22, -10, 0.97], "br": [4, 10], "hipr": [14, 6, 0], "hip": [0, -0.26, 0.11]}],
		[0.17, {"chest": [32, 5, 0], "head": [2, 0, 0], "hr": [23, -36, 0.95], "br": [2, -16], "root": [0, 0.44]}],
		[0.23, {"hip": [0, -0.40, 0.12], "chest": [42, 5, 0], "hr": [23, -46, 0.92], "br": [2, -22]}],
		[0.33, {"hip": [0, -0.27, 0.08], "hipr": [12, 6, 0], "chest": [25, 5, 0], "hr": [23, -36, 0.89], "br": [2, -10], "root": [0, 0.44], "head": [2, 0, 0]}],
		[0.42, {"fl": [0.20, 0.35, 24, 24, 0], "fr": [-0.18, 0.86, -10, 0, 0], "hip": [0, -0.21, 0.04], "chest": [20, -2, 0], "hr": [20, -44, 0.80], "br": [12, 8]}],
		[0.82, guard(0.44)],
	]}


static func _heavy(c: Dictionary) -> void:
	# Carga: hoja sobre el hombro derecho, peso en la pierna de atrás. El bucle tiembla de tensión.
	var wound := {"root": [0, 0], "hip": [-0.06, -0.18, -0.11], "hipr": [0, -54, 0], "chest": [-5, -74, -6], "head": [6, -10, 0],
			"fl": [0.17, 0.32, 4, 0, 0], "fr": [-0.20, -0.24, -62, 0, 0], "hr": [4, 14, 0.56], "br": [-128, 40],
			"hl": [20, 0, 0.6], "two": [1], "fist": [1], "er": [10], "el": [0]}
	c["heavy_raise"] = {"length": 0.26, "chain": 0.26, "keys": [
		[0.0, guard()],
		[0.10, {"hipr": [4, -46, 0], "hip": [-0.03, -0.12, -0.06], "hr": [6, -12, 0.55], "br": [10, 80]}],
		[0.18, {"chest": [-2, -62, -4], "br": [40, 120]}],
		[0.26, wound.merged({"br": [52, 140]}, true)],
	]}
	c["heavy_hold"] = {"length": 0.32, "loop": true, "keys": [
		[0.0, wound],
		[0.08, {"hr": [5, 15, 0.56], "br": [-130, 41], "hip": [-0.06, -0.185, -0.11]}],
		[0.16, {"hr": [3, 13, 0.56], "br": [-126, 38], "chest": [-6, -76, -6], "hip": [-0.065, -0.19, -0.115]}],
		[0.24, {"hr": [5, 15, 0.56], "br": [-130, 41], "hip": [-0.06, -0.185, -0.11]}],
		[0.32, wound],
	]}
	# Suelta: tajo horizontal enorme con paso de la pierna derecha; la espada arrastra el cuerpo hasta el otro lado.
	c["heavy_release"] = {"length": 0.86, "contact": [0.08, 0.14], "chain": 0.50, "keys": [
		[0.0, wound],
		[0.045, {"hipr": [4, 4, 0], "hip": [-0.02, -0.17, 0.02], "chest": [2, -60, -4], "br": [-126, 20], "hr": [6, 6, 0.62]}],
		[0.085, {"hipr": [8, 32, 0], "chest": [10, -10, 0], "hr": [16, -4, 0.90], "br": [-30, 24], "root": [0, 0.30], "fr": [-0.18, 0.86, 0, 0, 0]}],
		[0.125, {"hipr": [9, 50, 0], "hip": [0.04, -0.24, 0.08], "chest": [16, 42, 6], "hr": [34, -20, 0.94], "br": [34, 12], "root": [0, 0.46], "head": [8, 8, 0]}],
		[0.19, {"chest": [22, 56, 9], "hr": [44, -32, 0.93], "br": [66, -8], "root": [0, 0.52]}],
		[0.25, {"chest": [27, 60, 9], "hipr": [13, 52, 0], "hr": [48, -36, 0.90], "br": [82, -22], "hip": [0.05, -0.35, 0.10]}],
		[0.38, {"chest": [25, 56, 8], "hipr": [12, 48, 0], "hr": [46, -36, 0.88], "br": [78, -17], "hip": [0.05, -0.32, 0.09], "root": [0, 0.52], "fl": [0.17, 0.32, 40, 26, 0], "fr": [-0.18, 0.86, 0, 0, 0], "head": [6, 6, 0]}],
		[0.50, {"hip": [0.03, -0.26, 0.05], "chest": [20, 34, 4], "hr": [36, -44, 0.80], "br": [60, 0]}],
		[0.86, guard(0.52)],
	]}


static func _skills(c: Dictionary) -> void:
	# --- Carga: hombro izquierdo por delante y la espada larga arrastrada atrás, a dos manos ---
	var low := {"hip": [0, -0.20, 0], "hipr": [26, -30, 0], "chest": [40, -44, 0], "head": [2, 0, 0], "hr": [-14, -58, 0.86], "br": [-128, -4],
			"hl": [22, -28, 0.45], "bl": [-50, 40], "fist": [1], "two": [1], "root": [0, 0]}
	c["charge_start"] = {"length": 0.14, "chain": 0.14, "keys": [
		[0.0, guard(0, {"bl": [0, 50]})],
		[0.07, {"hip": [0, -0.24, -0.08], "hipr": [18, -40, 0], "br": [-70, 40]}],
		[0.14, low.merged({"fl": [0.10, 0.34, 0, 0, 0], "fr": [-0.10, -0.42, -10, 44, 0.02]})],
	]}
	var run := {"length": 0.36, "loop": true, "speed": 7.5, "keys": [
		[0.0, low.merged({"fl": [0.09, 0.36, 0, -8, 0], "fr": [-0.09, -0.44, -6, 50, 0.04]})],
		[0.09, {"hip": [0.01, -0.24, 0], "fl": [0.09, 0.02, 0, 0, 0.001], "fr": [-0.10, -0.12, -4, 60, 0.26]}],
		[0.135, {"fr": [-0.10, 0.26, 0, 14, 0.18]}],
		[0.18, low.merged({"fr": [-0.09, 0.36, 0, -8, 0], "fl": [0.09, -0.44, 6, 50, 0.04], "hipr": [26, -14, 0], "chest": [41, -40, 0]}, true)],
		[0.27, {"hip": [-0.01, -0.24, 0], "fr": [-0.09, 0.02, 0, 0, 0.001], "fl": [0.10, -0.12, 4, 60, 0.26]}],
		[0.315, {"fl": [0.10, 0.26, 0, 14, 0.18]}],
		[0.36, low.merged({"fl": [0.09, 0.36, 0, -8, 0], "fr": [-0.09, -0.44, -6, 50, 0.04]})],
	]}
	c["charge_run"] = run
	# Impacto: el hombro izquierdo entra desde abajo y todo el cuerpo se estira detrás.
	c["charge_hit"] = {"length": 0.62, "contact": [0.05, 0.12], "chain": 0.36, "stop": 0.95, "keys": [
		[0.0, low.merged({"fl": [0.10, 0.36, 0, 0, 0], "fr": [-0.10, -0.40, -10, 44, 0.02]})],
		[0.05, {"hipr": [16, -52, 0], "chest": [24, -74, -14], "hip": [0.02, -0.18, 0.16], "root": [0, 0.12], "head": [8, -10, 0]}],
		[0.09, {"hipr": [10, -58, 0], "chest": [10, -86, -22], "hip": [0.02, -0.15, 0.22], "hr": [6, -40, 0.72], "br": [-104, -2], "root": [0, 0.16], "fl": [0.10, 0.42, -20, 0, 0]}],
		[0.20, {"hipr": [12, -56, 0], "chest": [11, -83, -19], "hip": [0.02, -0.16, 0.21], "hr": [6, -42, 0.72], "root": [0, 0.16], "fr": [-0.10, -0.40, -40, 40, 0]}],
		[0.36, {"hip": [0, -0.12, 0.04], "chest": [10, -50, -4], "hr": [10, -46, 0.66], "br": [-40, 40]}],
		[0.62, guard(0.16, {"bl": [0, 50]})],
	]}

	# --- Contraataque: de lado, hoja escondida atrás y el pecho descubierto que invita a pegar ---
	var bait := {"root": [0, 0], "hip": [-0.05, -0.20, -0.10], "hipr": [2, -58, 0], "chest": [2, -66, 0], "head": [4, -6, 0],
			"fl": [0.10, 0.36, 4, 0, 0], "fr": [-0.18, -0.26, -76, 0, 0], "hr": [2, -54, 0.76], "br": [-104, -14], "hl": [30, -40, 0.7],
			"bl": [60, 84], "er": [0], "el": [0], "fist": [1], "two": [1]}
	c["counter_hold"] = {"length": 1.0, "loop": true, "keys": [
		[0.0, bait],
		[0.5, {"hip": [-0.05, -0.215, -0.10], "br": [-104, -18], "chest": [3, -68, 0]}],
		[1.0, bait],
	]}
	# Respuesta: sale por debajo y corta de abajo arriba atravesando al rival.
	c["counter_hit"] = {"length": 0.74, "contact": [0.10, 0.16], "chain": 0.42, "keys": [
		[0.0, bait],
		[0.05, {"hipr": [8, -30, 0], "hip": [-0.02, -0.26, 0.0], "chest": [14, -70, 4], "hr": [2, -54, 0.84], "br": [-84, -24]}],
		[0.09, {"hipr": [4, 20, 0]}],
		[0.11, {"chest": [8, -4, 0], "hr": [18, -24, 0.97], "br": [0, -4], "root": [0, 0.36], "fr": [-0.16, 0.98, 0, 0, 0], "hip": [0, -0.20, 0.08]}],
		[0.15, {"hipr": [-4, 44, 0], "chest": [-6, 36, 6], "hr": [28, 28, 0.96], "br": [28, 52], "root": [0, 0.56]}],
		[0.21, {"hip": [0.02, -0.08, 0.12], "chest": [-13, 48, 9], "hr": [30, 52, 0.88], "br": [44, 92], "root": [0, 0.60], "head": [-4, 14, 0]}],
		[0.34, {"hip": [0.02, -0.10, 0.10], "hipr": [-2, 44, 0], "chest": [-11, 46, 8], "hr": [30, 48, 0.84], "br": [48, 98], "fl": [0.10, 0.36, 30, 30, 0], "fr": [-0.16, 0.98, 0, 0, 0], "root": [0, 0.60]}],
		[0.74, guard(0.60, {"bl": [0, 50]})],
	]}

	# --- Grito de guerra: se encoge y estalla; suelta la izquierda para alzar la espada al cielo con una mano ---
	c["war_cry"] = {"length": 0.86, "contact": [0.20, 0.26], "chain": 0.56, "keys": [
		[0.0, guard()],
		[0.10, {"two": [1]}],
		[0.12, {"hip": [0, -0.26, -0.02], "hipr": [18, 0, 0], "chest": [36, 6, 0], "head": [32, 4, 0], "hr": [30, -34, 0.50], "br": [40, 76], "hl": [-10, -34, 0.45],
				"fl": [0.24, 0.14, 20, 0, 0]}],
		[0.16, {"two": [0]}],
		[0.20, {"hip": [0, -0.06, 0.05], "hipr": [-6, -4, 0], "chest": [-18, -4, 0], "head": [-24, 0, 0], "hr": [-72, 48, 0.97], "br": [-66, 72], "hl": [82, -18, 0.86], "fr": [-0.24, -0.16, -36, 0, 0]}],
		[0.27, {"hip": [0, -0.09, 0.06], "chest": [-24, -6, 0], "head": [-30, 0, 0], "hr": [-74, 52, 0.98], "br": [-70, 78], "hl": [88, -14, 0.9]}],
		[0.33, {"chest": [-21, -4, 0], "head": [-26, 3, 0], "hr": [-74, 50, 0.97]}],
		[0.39, {"chest": [-24, -6, 0], "head": [-29, -3, 0], "hr": [-74, 52, 0.98]}],
		[0.45, {"chest": [-21, -4, 0], "head": [-26, 2, 0], "hr": [-74, 50, 0.97], "hl": [88, -14, 0.9]}],
		[0.52, {"two": [0]}],
		[0.56, {"hip": [0, -0.09, 0.05], "hipr": [-4, -6, 0], "chest": [-18, -6, 0], "head": [-16, 0, 0], "hr": [-72, 46, 0.94], "br": [-66, 72], "hl": [80, -18, 0.86],
				"fl": [0.24, 0.14, 20, 0, 0], "fr": [-0.24, -0.16, -36, 0, 0]}],
		[0.70, {"hr": [-28, -6, 0.80], "br": [-10, 74], "hl": [50, -28, 0.66]}],
		[0.82, {"two": [1]}],
		[0.86, guard()],
	]}

	# --- Pisotón: rodilla al pecho con la espada en alto y todo el cuerpo cae sobre ese pie ---
	c["stomp"] = {"length": 0.86, "contact": [0.26, 0.32], "chain": 0.56, "keys": [
		[0.0, guard()],
		[0.06, {"hip": [0.04, -0.15, 0.02], "chest": [16, -10, 0], "fr": [-0.14, -0.06, -20, 30, 0.06]}],
		[0.17, {"hip": [0.10, 0.03, 0.04], "hipr": [-14, 4, 8], "chest": [-12, 6, 10], "head": [14, 0, 0], "fr": [-0.16, 0.30, -8, 10, 0.60], "fl": [0.17, 0.12, 14, 8, 0],
				"hr": [6, 56, 0.74], "br": [-70, 84]}],
		[0.215, {"hip": [0.09, 0.03, 0.05], "fl": [0.17, 0.12, 14, 8, 0], "fr": [-0.18, 0.33, -8, 4, 0.62], "chest": [-14, 6, 10], "hr": [6, 60, 0.74]}],
		[0.26, {"hip": [-0.02, -0.24, 0.10], "hipr": [14, 0, 0], "fr": [-0.32, 0.34, -26, 0, 0.0], "fl": [0.28, 0.02, 24, 0, 0], "chest": [20, 0, 0]}],
		[0.30, {"hip": [-0.03, -0.31, 0.12], "hipr": [18, 0, 0], "chest": [32, 0, 0], "head": [16, 0, 0], "hr": [2, -36, 0.78], "br": [-66, 24]}],
		[0.42, {"hip": [-0.03, -0.28, 0.11], "hipr": [16, 0, 0], "chest": [28, 0, 0], "head": [6, 0, 0], "hr": [2, -36, 0.77], "br": [-62, 28], "fl": [0.28, 0.02, 30, 14, 0]}],
		[0.56, {"hip": [-0.01, -0.18, 0.05], "chest": [18, -6, 0], "hr": [6, -42, 0.70], "br": [-20, 46], "fr": [-0.32, 0.34, -26, 0, 0], "fl": [0.28, 0.02, 30, 14, 0]}],
		[0.86, guard()],
	]}

	# --- Estocada: recoge la espada a la cadera y se tira a fondo con las dos manos detrás de la punta ---
	c["thrust"] = {"length": 0.80, "contact": [0.13, 0.20], "chain": 0.46, "keys": [
		[0.0, guard()],
		[0.08, {"hip": [-0.04, -0.18, -0.12], "hipr": [6, -52, 0], "chest": [8, -66, 0], "hr": [10, -36, 0.46], "br": [64, 4], "head": [4, 0, 0], "root": [0, 0.06]}],
		[0.115, {"hipr": [8, 4, 0], "hip": [0, -0.22, 0.02], "root": [0, 0.46], "fl": [0.12, 0.28, 30, 0, 0]}],
		[0.14, {"chest": [16, -8, 0], "hr": [18, -14, 0.92], "br": [8, 4], "root": [0, 0.80], "fr": [-0.06, 1.46, 0, 0, 0]}],
		[0.165, {"hipr": [12, 26, 0], "hip": [0.0, -0.33, 0.10], "chest": [24, 16, 0], "hr": [16, -8, 0.985], "br": [-16, 2], "root": [0, 0.99], "head": [2, 0, 0]}],
		[0.20, {"hip": [0, -0.36, 0.13], "chest": [27, 20, 0], "root": [0, 1.02], "hr": [15, -8, 0.985], "br": [-20, 1]}],
		[0.32, {"hip": [0, -0.34, 0.11], "hipr": [12, 24, 0], "chest": [25, 18, 0], "hr": [15, -9, 0.97], "br": [-18, 3], "fl": [0.12, 0.28, 50, 34, 0], "fr": [-0.06, 1.46, 0, 0, 0], "root": [0, 1.02]}],
		[0.46, {"hip": [0, -0.20, 0.0], "chest": [12, 0, 0], "hr": [16, -36, 0.68], "br": [4, 30]}],
		[0.80, guard(1.02)],
	]}

	# --- Torbellino: brazos estirados y el cuerpo echado hacia atrás contra el peso de la espada ---
	c["whirl_start"] = {"length": 0.16, "chain": 0.16, "keys": [
		[0.0, guard()],
		[0.09, {"hip": [-0.03, -0.18, 0], "hipr": [4, -50, 0], "chest": [6, -84, 0], "hr": [0, -22, 0.8], "br": [-90, 6]}],
		[0.16, _spin(0.0)],
	]}
	c["whirl_loop"] = {"length": 0.34, "loop": true, "contact": [0.0, 0.34], "keys": _spin_keys(0.34)}
	c["whirl_end"] = {"length": 0.66, "chain": 0.36, "keys": [
		[0.0, _spin(0.0)],
		[0.10, {"hipr": [6, 66, 0], "chest": [8, 52, 0], "hr": [16, -22, 0.93], "br": [-14, 12], "hip": [0, -0.24, 0], "head": [6, 34, 0], "fl": [0.06, -0.16, 70, 10, 0]}],
		[0.19, {"hipr": [8, 72, 0], "chest": [18, 74, 5], "hr": [32, -34, 0.92], "br": [40, -8], "hip": [0, -0.29, 0.03], "head": [6, 30, 0], "fr": [0.04, 0.46, 34, 0, 0]}],
		[0.32, {"hipr": [8, 68, 0], "chest": [18, 71, 5], "hr": [32, -35, 0.90], "br": [42, -16], "hip": [0, -0.28, 0.03], "head": [4, 20, 0], "fr": [0.04, 0.46, 34, 0, 0], "fl": [0.06, -0.16, 70, 10, 0]}],
		[0.66, guard()],
	]}


## Postura del torbellino con el cuerpo girado `yaw` grados.
static func _spin(yaw: float) -> Dictionary:
	return {"root": [0, 0], "hip": [0, -0.21, 0], "hipr": [0, yaw + 14, 0], "chest": [-6, yaw - 8, -6], "head": [4, yaw + 24, 0],
			"hr": [10, -10, 0.97], "br": [-44, -4], "hl": [74, 4, 0.9], "two": [1], "fist": [1],
			"fl": _orbit(0.27, 0.15, yaw, 20.0), "fr": _orbit(-0.27, -0.12, yaw, -10.0)}


static func _orbit(x: float, z: float, yaw: float, toe: float) -> Array:
	var at := Vector2(x, z).rotated(-deg_to_rad(yaw))
	return [at.x, at.y, yaw + toe, 14, 0]


## Una vuelta: el giro es constante y los pies se turnan, uno clavado mientras el otro da la zancada.
static func _spin_keys(length: float) -> Array:
	var keys := [[0.0, _spin(0.0)]]
	for i in range(1, 8):
		var yaw := 45.0 * i
		var row := _spin(yaw)
		row.erase("fl")
		row.erase("fr")
		keys.append([length * i / 8.0, row])
	keys.append([length, _spin(360.0)])
	# Izquierdo clavado en el primer tercio, derecho en el segundo.
	keys[2][1]["fl"] = _orbit(0.27, 0.15, 50.0, 20.0)
	keys[4][1]["fl"] = _orbit(0.27, 0.15, 180.0, 20.0).slice(0, 4) + [0.05]
	keys[6][1]["fl"] = _orbit(0.27, 0.15, 312.0, 20.0)
	keys[2][1]["fr"] = _orbit(-0.27, -0.12, 100.0, -10.0).slice(0, 4) + [0.05]
	keys[4][1]["fr"] = _orbit(-0.27, -0.12, 208.0, -10.0)
	keys[6][1]["fr"] = _orbit(-0.27, -0.12, 262.0, -10.0)
	return keys


static func _defence(c: Dictionary) -> void:
	# Bloqueo: empuñadura a la derecha y la hoja cruzada en alto delante de la cara, rodillas flexionadas.
	var block := {"root": [0, 0], "hip": [0, -0.20, -0.04], "hipr": [8, -14, 0], "chest": [12, -8, 0], "head": [12, 0, 0],
			"fl": [0.18, 0.20, 10, 0, 0], "fr": [-0.19, -0.18, -36, 4, 0], "hr": [6, -4, 0.66], "br": [88, 32],
			"hl": [10, 0, 0.6], "two": [1], "fist": [1], "er": [0], "el": [0]}
	c["block"] = {"length": 1.2, "loop": true, "upper": true, "keys": [
		[0.0, block],
		[0.6, {"hip": [0, -0.215, -0.04], "hr": [6, -7, 0.65], "chest": [13, -8, 0]}],
		[1.2, block],
	]}
	c["block_hit"] = {"length": 0.30, "chain": 0.18, "upper": true, "keys": [
		[0.0, block],
		[0.05, {"hip": [0, -0.27, -0.16], "hipr": [2, -18, 0], "chest": [-8, -14, 0], "head": [14, 0, 0], "hr": [8, 6, 0.50], "br": [92, 44], "root": [0, -0.06], "fr": [-0.19, -0.18, -36, 0, 0]}],
		[0.12, {"hip": [0, -0.25, -0.10], "chest": [4, -10, 0], "hr": [7, 0, 0.57], "root": [0, -0.10]}],
		[0.30, block.merged({"root": [0, -0.10], "fl": [0.18, 0.10, 10, 0, 0], "fr": [-0.19, -0.28, -36, 4, 0]}, true)],
	]}
	# Parry: palanca seca de las dos manos que barre la hoja hacia fuera y descubre el pecho del rival.
	c["parry"] = {"length": 0.46, "contact": [0.04, 0.10], "chain": 0.24, "upper": true, "keys": [
		[0.0, block],
		[0.045, {"chest": [2, -18, 0], "hipr": [2, -28, 0], "hr": [14, 8, 0.86], "br": [22, 62], "hip": [0, -0.12, 0.05]}],
		[0.09, {"chest": [-4, -44, -6], "hr": [-4, 18, 0.90], "br": [-48, 46], "head": [2, -4, 0]}],
		[0.18, {"chest": [-3, -44, -6], "hr": [-4, 16, 0.86], "br": [-56, 50], "hip": [0, -0.11, 0.04], "hipr": [2, -32, 0]}],
		[0.46, guard()],
	]}
	# En el aire (el salto del bandido): la espada recogida junto a la cadera al subir y en alto al caer.
	var tuck := {"root": [0, 0], "hip": [0, 0.0, 0], "hipr": [10, -14, 0], "chest": [18, -20, 0], "head": [6, 0, 0], "fl": [0.13, 0.14, 8, 30, 0.42],
			"fr": [-0.13, -0.10, -10, 46, 0.24], "hr": [6, -40, 0.66], "br": [-30, 40], "hl": [62, -40, 0.74], "fist": [1], "two": [1]}
	var fall := {"root": [0, 0], "hip": [0, 0, 0], "hipr": [2, -14, 0], "chest": [8, -16, 0], "head": [16, 0, 0], "fl": [0.15, 0.10, 8, 26, 0.10],
			"fr": [-0.15, -0.12, -10, 34, 0.05], "hr": [6, -8, 0.68], "br": [-10, 78], "hl": [72, -12, 0.8], "fist": [1], "two": [1]}
	c["jump_rise"] = {"length": 0.5, "loop": true, "upper": true, "keys": [[0.0, tuck], [0.25, {"hr": [6, -37, 0.66], "br": [-30, 44]}], [0.5, tuck]]}
	c["jump_fall"] = {"length": 0.4, "loop": true, "upper": true, "keys": [[0.0, fall], [0.2, {"hr": [6, -4, 0.68], "br": [-10, 82]}], [0.4, fall]]}
	c["jump_land"] = {"length": 0.32, "chain": 0.12, "upper": true, "keys": [
		[0.0, fall.merged({"fl": [0.17, 0.16, 12, 0, 0], "fr": [-0.18, -0.12, -30, 0, 0], "hip": [0, -0.06, 0]}, true)],
		[0.07, {"hip": [0, -0.32, 0.02], "hipr": [16, -14, 0], "chest": [32, -12, 0], "head": [6, 0, 0], "hr": [18, -44, 0.80], "br": [10, 16]}],
		[0.12, {"hip": [0, -0.30, 0.02], "chest": [30, -12, 0]}],
		[0.32, guard()],
	]}


## Zancada en la dirección `to` (x izquierda, z frente) a `speed` m/s: apoyo lineal, así el pie no patina; pies en
## contrafase, el izquierdo pisa en 0. `home` = dónde cae cada pie parado.
static func _gait(length: float, speed: float, duty: float, to: Vector2, lift: float, upper: Dictionary, extra := {}) -> Dictionary:
	var keys := {}
	var reach := speed * length * duty
	for side: String in ["l", "r"]:
		var home: Array = upper["f" + side]
		var shift := 0.0 if side == "l" else 0.5
		for step: Array in [[0.0, 0.5, -10.0, 0.0], [0.25, 0.25, 0.0, 0.0], [0.5, 0.0, 0.0, 0.0], [0.75, -0.25, 8.0, 0.0], [1.0, -0.5, 34.0, 0.0],
				[1.28, -0.42, 48.0, 0.75], [1.62, 0.12, 24.0, 1.0], [1.88, 0.55, -4.0, 0.35]]:
			var phase: float = step[0] * duty if step[0] <= 1.0 else duty + (step[0] - 1.0) * (1.0 - duty)
			var at := fposmod(phase + shift, 1.0)
			var spot := to * float(step[1]) * reach
			var heel: float = step[2] * (to.y if absf(to.y) > 0.5 else 0.4)
			if to.y < 0.0:  # hacia atrás pisa con la punta y levanta el talón al llegar
				heel = [16.0, 6.0, 0.0, 0.0, -6.0, 10.0, 24.0, 22.0][[0.0, 0.25, 0.5, 0.75, 1.0, 1.28, 1.62, 1.88].find(step[0])]
			keys.get_or_add(snappedf(at, 0.0001), {})["f" + side] = [home[0] + spot.x, home[1] + spot.y, home[2], heel, step[3] * lift + (0.001 if step[0] < 1.0 else 0.0)]
	for i in 5:
		var at := i * 0.25
		var row: Dictionary = keys.get_or_add(at, {})
		var body := upper.duplicate(true)
		body.erase("fl")
		body.erase("fr")
		var swing := cos(TAU * at)
		var bob := cos(2.0 * TAU * (at - duty * 0.5))  # más bajo a mitad del apoyo
		var up: float = extra.get("bob", 0.02)
		var twist: float = extra.get("twist", 5.0)
		body["hip"] = [body["hip"][0] - 0.012 * swing, body["hip"][1] - up * bob, body["hip"][2]]
		body["hipr"] = [body["hipr"][0], body["hipr"][1] - twist * swing, body["hipr"][2]]
		body["chest"] = [body["chest"][0], body["chest"][1] + twist * 0.8 * swing, body["chest"][2]]
		body["hr"] = [body["hr"][0], body["hr"][1] - 60.0 * up * bob, body["hr"][2]]
		for id: String in body:
			if not row.has(id):
				row[id] = body[id]
	for side: String in ["fl", "fr"]:  # el bucle cierra donde empieza
		if keys[0.0].has(side):
			keys.get_or_add(1.0, {})[side] = keys[0.0][side]
	var times := keys.keys()
	times.sort()
	# Los pies no siempre tienen clave en 0 y 1: se saca de la curva de los vecinos.
	for side: String in ["fl", "fr"]:
		if not keys[0.0].has(side):
			var own := times.filter(func(t: float) -> bool: return keys[t].has(side))
			var a: float = own[-1]
			var b: float = own[0] + 1.0
			var mix := []
			for i in 5:
				mix.append(lerpf(keys[a][side][i], keys[own[0]][side][i], (1.0 - a) / (b - a)))
			keys[0.0][side] = mix
			keys[1.0][side] = mix
	return {"length": length, "loop": true, "upper": true, "speed": speed, "keys": times.map(func(t: float) -> Array: return [t * length, keys[t]])}


## Locomoción a dos manos. El ritmo real lo pone la velocidad (Fighter); aquí va el de cada clip.
static func _locomotion(c: Dictionary) -> void:
	# Carrera: inclinado, hombros que contragiran y la hoja baja y atrás, lista para subir por encima del hombro.
	c["run"] = _gait(0.54, 5.0, 0.32, Vector2(0, 1), 0.24, guard(0, {"hip": [0, -0.10, 0.02], "hipr": [22, -8, 0], "chest": [34, -24, 0], "head": [6, 0, 0],
			"fl": [0.08, -0.04, 2, 0, 0], "fr": [-0.08, -0.04, -4, 0, 0], "hr": [-10, -56, 0.80], "br": [-134, -8]}), {"bob": 0.035, "twist": 13.0})
	# Pasos en guardia, para atacar y bloquear en movimiento.
	for way: Array in [["step_f", Vector2(0, 1)], ["step_b", Vector2(0, -1)], ["step_l", Vector2(1, 0)], ["step_r", Vector2(-1, 0)]]:
		c[way[0]] = _gait(0.46, 2.6, 0.52, way[1], 0.10, guard(0, {"hip": [0.01 * way[1].x, -0.17, 0.02 * way[1].y], "hipr": [6 + 4 * way[1].y, -20, -5 * way[1].x],
				"fl": [0.17, 0.14, 12, 0, 0], "fr": [-0.18, -0.14, -34, 0, 0]}))
	# Empujón de salida (y de media vuelta): la pierna de atrás estira y el cuerpo ya va por delante.
	c["push"] = {"length": 0.20, "chain": 0.20, "upper": true, "keys": [
		[0.0, guard(0, {"hip": [0, -0.25, 0.06], "hipr": [20, -16, 0], "chest": [32, -26, 0], "head": [-2, 0, 0], "fl": [0.10, 0.16, 4, 0, 0], "fr": [-0.13, -0.42, -14, 34, 0],
				"hr": [0, -52, 0.72], "br": [-70, 20]})],
		[0.10, {"hip": [0, -0.19, 0.07], "fr": [-0.12, -0.52, -10, 52, 0.02], "fl": [0.09, 0.24, 2, 6, 0.08], "hr": [-8, -54, 0.74], "br": [-124, -4]}],
		[0.20, {"hip": [0, -0.13, 0.03], "hipr": [22, -8, 0], "chest": [34, -24, 0], "fr": [-0.10, -0.30, -6, 50, 0.20], "fl": [0.08, 0.30, 2, -8, 0.0], "br": [-134, -8]}],
	]}
	# Frenada: clava el pie izquierdo por delante, la cadera se queda atrás y la espada sigue un poco.
	c["brake"] = {"length": 0.34, "chain": 0.12, "upper": true, "keys": [
		[0.0, guard(0, {"hip": [0, -0.20, -0.14], "hipr": [-6, -30, 0], "chest": [2, -34, 0], "head": [12, 0, 0], "fl": [0.15, 0.40, 8, -12, 0], "fr": [-0.18, -0.20, -40, 6, 0],
				"hr": [2, -46, 0.72], "br": [-60, 14]})],
		[0.09, {"hip": [0, -0.27, -0.10], "hipr": [2, -32, 0], "chest": [14, -30, 0], "fl": [0.16, 0.40, 10, 0, 0], "hr": [10, -50, 0.78], "br": [0, 18]}],
		[0.20, {"hip": [0, -0.17, -0.02], "chest": [15, -26, 0], "fl": [0.17, 0.40, 12, 0, 0], "br": [22, 42]}],
		[0.34, guard()],
	]}


static func _reactions(c: Dictionary) -> void:
	# El golpe entra por la izquierda / derecha del personaje: el cuerpo se tuerce hacia el otro lado y la cabeza va detrás.
	for side: float in [1.0, -1.0]:
		c["flinch_l" if side > 0.0 else "flinch_r"] = {"length": 0.30, "chain": 0.0, "upper": true, "keys": [
			[0.0, guard()],
			[0.04, {"chest": [-14, -16 - 44 * side, 18 * side], "hip": [-0.05 * side, -0.10, -0.05], "hr": [8, -30, 0.56], "br": [20, 66]}],
			[0.07, {"head": [-20, -46 * side, 28 * side], "hipr": [0, -24 - 12 * side, 4 * side]}],
			[0.12, {"chest": [-8, -16 - 34 * side, 14 * side], "hip": [-0.04 * side, -0.10, -0.04]}],
			[0.30, guard()],
		]}
	# Tambaleo: la izquierda pierde el mango, los brazos vuelan, dos pasos atrás y acaba clavando la espada para no caer.
	c["stagger"] = {"length": 0.60, "chain": 0.60, "keys": [
		[0.0, guard()],
		[0.05, {"two": [0]}],
		[0.07, {"hipr": [-10, -10, 0], "chest": [-26, -4, 6], "head": [-34, 6, 8], "hip": [0, -0.10, -0.14], "hr": [-60, 30, 0.9], "br": [-70, 40], "hl": [70, 40, 0.88], "fist": [0], "root": [0, -0.10], "fr": [-0.16, -0.18, -40, 0, 0]}],
		[0.18, {"fr": [-0.22, -0.56, -44, 0, 0], "fl": [0.14, 0.20, 12, -16, 0], "hip": [-0.02, -0.18, -0.10], "root": [0, -0.28]}],
		[0.24, {"chest": [-14, 8, -4], "head": [-6, 10, -6], "hr": [-66, -10, 0.92], "br": [-80, -4], "hl": [76, 4, 0.9], "two": [0]}],
		[0.36, {"fl": [0.20, -0.20, 24, 0, 0], "hip": [0.03, -0.22, -0.02], "root": [0, -0.40], "chest": [16, -20, 6], "head": [24, -6, 6], "hr": [-34, -8, 0.86], "br": [-34, 14]}],
		[0.46, {"hr": [0, -4, 0.80], "br": [-10, -44], "hl": [22, -14, 0.74]}],
		[0.50, {"two": [1]}],
		[0.53, opened(-0.40)],
		[0.60, opened(-0.40)],
	]}
	c["opened"] = {"length": 1.0, "loop": true, "keys": [
		[0.0, opened()],
		[0.25, {"chest": [36, 2, 6], "head": [50, 10, 14], "hip": [0.02, -0.43, 0.0]}],
		[0.5, {"chest": [33, -4, 0], "head": [44, -2, 0], "hip": [0, -0.42, 0.0]}],
		[0.75, {"chest": [36, -8, -5], "head": [50, -12, -14], "hip": [-0.02, -0.43, 0.0]}],
		[1.0, opened()],
	]}


## Abierto: una rodilla en tierra, colgado con las dos manos de la espada clavada y la cabeza caída. Se lee de lejos.
static func opened(z := 0.0) -> Dictionary:
	return {"root": [0, z], "hip": [0, -0.42, 0], "hipr": [18, -10, 0], "chest": [33, -2, 0], "head": [44, 2, 0],
			"fl": [0.20, z + 0.30, 16, 0, 0], "fr": [-0.16, z - 0.34, -8, 62, 0], "hr": [10, -1, 0.82], "br": [-24, -60],
			"hl": [38, -20, 0.8], "fist": [1], "two": [1], "er": [0], "el": [0]}


# --- Evoluciones: solo los clips donde el arma o la actitud cambian el movimiento ---

## Berserker: dos espadas, encorvado hacia delante, siempre a punto de caer sobre el rival.
const BER := {
	"root": [0, 0], "hip": [0, -0.21, 0.02], "hipr": [18, -14, 0], "chest": [34, -8, 0], "head": [6, 0, 0],
	"fl": [0.24, 0.26, 18, 0, 0], "fr": [-0.27, -0.24, -36, 14, 0], "hr": [-64, -40, 0.84], "br": [-22, -8],
	"hl": [60, -34, 0.80], "bl": [18, 2], "er": [0], "el": [0], "two": [0], "fist": [1],
}


static func _berserker(c: Dictionary) -> void:
	c["ber_idle"] = {"length": 1.0, "loop": true, "upper": true, "keys": [
		[0.0, guard(0, {}, BER)],
		[0.5, {"hip": [0.015, -0.25, 0.03], "chest": [38, -4, 3], "hr": [-66, -44, 0.86], "br": [-26, -14], "hl": [62, -38, 0.82], "bl": [22, -4]}],
		[1.0, guard(0, {}, BER)],
	]}
	# 1. Zarpazo de la derecha, de fuera adentro, tirándose encima.
	c["ber_basic_1"] = {"length": 0.56, "contact": [0.08, 0.13], "chain": 0.28, "upper": true, "keys": [
		[0.0, guard(0, {}, BER)],
		[0.05, {"hipr": [16, -34, 0], "chest": [22, -56, -6], "hr": [-56, 22, 0.80], "br": [-128, 40], "hl": [34, -20, 0.7], "bl": [10, 10], "root": [0, 0.06]}],
		[0.09, {"hipr": [18, 16, 0], "hip": [0, -0.24, 0.08], "chest": [32, 0, 0], "hr": [-8, -6, 0.95], "br": [-10, 0], "fr": [-0.22, 0.68, -6, 0, 0], "fl": [0.24, 0.26, 18, 0, 0]}],
		[0.125, {"chest": [40, 38, 8], "hr": [30, -44, 0.95], "br": [44, -32], "hl": [70, -10, 0.86], "bl": [96, 10], "root": [0, 0.34]}],
		[0.18, {"hipr": [20, 30, 0], "chest": [42, 46, 9], "hr": [38, -52, 0.90], "br": [58, -38], "hl": [72, 6, 0.86], "bl": [122, 24], "root": [0, 0.38], "head": [4, 6, 0]}],
		[0.28, {"hipr": [18, 34, 0], "hip": [0, -0.24, 0.06], "chest": [36, 48, 6], "hr": [30, -56, 0.82], "br": [40, -30], "hl": [64, 24, 0.80], "bl": [138, 42],
				"fl": [0.24, 0.26, 30, 24, 0], "fr": [-0.22, 0.68, -6, 0, 0], "root": [0, 0.38], "head": [4, 6, 0]}],
		[0.56, guard(0.38, {}, BER)],
	]}
	# 2. La izquierda ya venía cargada: cruza al otro lado.
	c["ber_basic_2"] = {"length": 0.56, "contact": [0.07, 0.12], "chain": 0.28, "upper": true, "keys": [
		[0.0, {"root": [0, 0], "hipr": [18, 34, 0], "hip": [0, -0.24, 0.06], "chest": [36, 48, 6], "head": [4, 6, 0], "hr": [30, -56, 0.82], "br": [40, -30],
				"hl": [64, 24, 0.80], "bl": [138, 42], "fl": [0.24, -0.12, 30, 24, 0], "fr": [-0.22, 0.30, -6, 0, 0], "two": [0], "fist": [1]}],
		[0.08, {"hipr": [18, -14, 0], "hip": [0, -0.25, 0.08], "chest": [34, 0, 0], "hl": [8, -6, 0.95], "bl": [10, 0], "fl": [0.22, 0.66, 8, 0, 0], "hr": [-20, -50, 0.8], "br": [-20, -20]}],
		[0.115, {"chest": [40, -38, -8], "hl": [-30, -40, 0.95], "bl": [-44, -30], "root": [0, 0.32], "hr": [-70, -10, 0.86], "br": [-96, 10]}],
		[0.17, {"hipr": [20, -32, 0], "chest": [42, -48, -9], "hl": [-38, -48, 0.90], "bl": [-58, -36], "hr": [-70, 14, 0.86], "br": [-118, 34], "root": [0, 0.36], "head": [4, -6, 0]}],
		[0.28, {"hipr": [6, -10, 0], "hip": [0, -0.12, 0.04], "chest": [2, -10, 0], "hr": [-34, 54, 0.80], "br": [-30, 118], "hl": [34, 54, 0.80], "bl": [30, 118],
				"fr": [-0.22, 0.30, -20, 24, 0], "fl": [0.22, 0.66, 8, 0, 0], "root": [0, 0.36], "head": [4, 0, 0]}],
		[0.56, guard(0.36, {}, BER)],
	]}
	# 3. Salto corto y las dos espadas caen cruzadas en aspa.
	c["ber_basic_3"] = {"length": 0.76, "contact": [0.14, 0.20], "chain": 0.40, "upper": true, "keys": [
		[0.0, {"root": [0, 0], "hipr": [6, -10, 0], "hip": [0, -0.12, 0.04], "chest": [2, -10, 0], "head": [4, 0, 0], "hr": [-34, 54, 0.80], "br": [-30, 118],
				"hl": [34, 54, 0.80], "bl": [30, 118], "fr": [-0.22, -0.06, -20, 24, 0], "fl": [0.22, 0.30, 8, 0, 0], "two": [0], "fist": [1]}],
		[0.08, {"hip": [0, 0.12, 0.06], "hipr": [-8, 0, 0], "chest": [-20, 0, 0], "hr": [-28, 72, 0.9], "br": [-20, 140], "hl": [28, 72, 0.9], "bl": [20, 140],
				"fl": [0.20, 0.36, 8, 36, 0.16], "fr": [-0.20, 0.14, -8, 54, 0.26], "root": [0, 0.20]}],
		[0.145, {"chest": [20, 0, 0], "hr": [-8, 6, 0.95], "br": [6, 24], "hl": [8, 6, 0.95], "bl": [-6, 24], "fr": [-0.24, 0.40, -14, 0, 0], "fl": [0.24, 0.80, 10, 0, 0], "root": [0, 0.42]}],
		[0.185, {"hip": [0, -0.36, 0.10], "hipr": [24, 0, 0], "chest": [44, 0, 0], "hr": [10, -50, 0.94], "br": [38, -28], "hl": [-10, -50, 0.94], "bl": [-38, -28], "root": [0, 0.50], "head": [2, 0, 0]}],
		[0.24, {"hip": [0, -0.40, 0.10], "chest": [48, 0, 0], "hr": [-8, -56, 0.94], "br": [2, -26], "hl": [8, -56, 0.94], "bl": [-2, -26]}],
		[0.40, {"hip": [0, -0.34, 0.06], "hipr": [22, -4, 0], "chest": [42, -2, 0], "hr": [-40, -52, 0.9], "br": [-20, -20], "hl": [40, -50, 0.9], "bl": [20, -16],
				"fr": [-0.24, 0.40, -14, 20, 0], "fl": [0.24, 0.80, 10, 0, 0], "root": [0, 0.50]}],
		[0.76, guard(0.50, {}, BER)],
	]}
	# Torbellino con las dos hojas abiertas, volcado hacia delante.
	var spin := _spin_keys(0.27)
	for row: Array in spin:
		var yaw: float = row[1]["chest"][1] + 8.0
		row[1].merge({"hip": [0, -0.27, 0], "hipr": [10, yaw + 10, 0], "chest": [20, yaw, 0], "head": [10, yaw + 24, 0], "hr": [-78, -14, 0.96], "br": [-96, -8],
				"hl": [78, -4, 0.96], "bl": [62, 2], "two": [0]}, true)
	c["ber_whirl_loop"] = {"length": 0.27, "loop": true, "contact": [0.0, 0.27], "keys": spin}
	# Carrera con las espadas atrás, como alas.
	var run: Dictionary = c["charge_run"].duplicate(true)
	for row: Array in run["keys"]:
		row[1].merge({"hr": [-78, -30, 0.92], "br": [-150, 4], "hl": [78, -30, 0.92], "bl": [150, 4], "two": [0]}, true)
		if row[1].has("chest"):
			row[1]["chest"] = [48, row[1]["chest"][1] * 0.0, 0]
			row[1]["hipr"] = [32, row[1]["hipr"][1] + 22.0, 0]
	c["ber_charge_run"] = run
	# Impacto: las dos espadas se cierran en tijera.
	c["ber_charge_hit"] = {"length": 0.64, "contact": [0.05, 0.12], "chain": 0.36, "stop": 1.05, "keys": [
		[0.0, {"root": [0, 0], "hip": [0, -0.20, 0], "hipr": [30, 0, 0], "chest": [44, 0, 0], "head": [2, 0, 0], "hr": [-78, -30, 0.92], "br": [-150, 4], "hl": [78, -30, 0.92],
				"bl": [150, 4], "fl": [0.14, 0.38, 6, 0, 0], "fr": [-0.14, -0.40, -10, 44, 0.02], "fist": [1]}],
		[0.05, {"hr": [-40, -8, 0.95], "br": [-46, 0], "hl": [40, -8, 0.95], "bl": [46, 0], "chest": [30, 0, 0], "root": [0, 0.12]}],
		[0.09, {"hip": [0, -0.28, 0.16], "hipr": [22, 0, 0], "chest": [36, 0, 0], "hr": [16, -22, 0.92], "br": [46, -8], "hl": [-16, -14, 0.86], "bl": [-46, 4], "root": [0, 0.16], "fl": [0.18, 0.52, 6, 0, 0]}],
		[0.20, {"hip": [0, -0.30, 0.15], "chest": [38, 0, 0], "hr": [22, -26, 0.88], "br": [62, -10], "hl": [-22, -16, 0.82], "bl": [-62, 2], "root": [0, 0.16], "fr": [-0.18, -0.40, -30, 34, 0]}],
		[0.36, {"hip": [0, -0.26, 0.08], "hr": [-20, -34, 0.86], "br": [0, -8], "hl": [22, -28, 0.82], "bl": [0, 2], "fl": [0.18, 0.52, 6, 0, 0], "fr": [-0.18, -0.40, -30, 34, 0]}],
		[0.64, guard(0.16, {}, BER)],
	]}
	# Grito: no se yergue; se agacha, abre los brazos hacia atrás y ruge hacia delante.
	c["ber_war_cry"] = {"length": 0.80, "contact": [0.18, 0.24], "chain": 0.52, "keys": [
		[0.0, guard(0, {}, BER)],
		[0.10, {"hip": [0, -0.10, -0.06], "hipr": [0, 0, 0], "chest": [-10, 0, 0], "head": [-14, 0, 0], "hr": [20, -20, 0.5], "br": [60, 50], "hl": [-20, -20, 0.5], "bl": [-60, 50]}],
		[0.18, {"hip": [0, -0.36, 0.06], "hipr": [26, 0, 0], "chest": [50, 0, 0], "head": [-10, 0, 0], "hr": [-92, -14, 0.96], "br": [-96, 26], "hl": [92, -14, 0.96], "bl": [96, 26],
				"fl": [0.32, 0.26, 26, 0, 0], "fr": [-0.32, -0.16, -34, 0, 0]}],
		[0.24, {"hip": [0, -0.39, 0.07], "chest": [54, 0, 0], "head": [-16, 0, 0], "hr": [-98, -10, 0.97], "br": [-104, 32], "hl": [98, -10, 0.97], "bl": [104, 32]}],
		[0.31, {"head": [-12, 6, 0], "chest": [51, 3, 2]}], [0.38, {"head": [-16, -6, 0], "chest": [54, -3, -2]}], [0.45, {"head": [-12, 4, 0], "chest": [51, 2, 0]}],
		[0.52, {"hip": [0, -0.36, 0.06], "hipr": [24, 0, 0], "chest": [48, 0, 0], "head": [-8, 0, 0], "hr": [-94, -14, 0.95], "br": [-96, 24], "hl": [94, -14, 0.95], "bl": [96, 24],
				"fl": [0.32, 0.26, 26, 0, 0], "fr": [-0.32, -0.16, -34, 0, 0]}],
		[0.80, guard(0, {}, BER)],
	]}


## Muro: escudo por delante, centro de gravedad muy bajo, pasos cortos y pesados.
const WALL := {
	"root": [0, 0], "hip": [0, -0.22, -0.02], "hipr": [8, -24, 0], "chest": [14, -20, 0], "head": [8, 0, 0],
	"fl": [0.24, 0.26, 12, 0, 0], "fr": [-0.27, -0.24, -50, 0, 0], "hr": [-58, -44, 0.70], "br": [16, 34],
	"hl": [2, -22, 0.58], "bl": [40, 86], "er": [0], "el": [0], "two": [0], "fist": [1],
}


static func _wall(c: Dictionary) -> void:
	c["muro_idle"] = {"length": 2.0, "loop": true, "upper": true, "keys": [
		[0.0, guard(0, {}, WALL)],
		[1.0, {"hip": [0, -0.235, -0.02], "chest": [16, -20, 0], "hl": [2, -24, 0.57], "hr": [-58, -46, 0.70]}],
		[2.0, guard(0, {}, WALL)],
	]}
	# 1. Puñetazo de escudo: el cuerpo entero detrás.
	c["muro_basic_1"] = {"length": 0.66, "contact": [0.10, 0.16], "chain": 0.36, "upper": true, "keys": [
		[0.0, guard(0, {}, WALL)],
		[0.06, {"hip": [-0.02, -0.26, -0.10], "hipr": [8, 6, 0], "chest": [12, 16, 0], "hl": [-6, -26, 0.40]}],
		[0.11, {"hipr": [10, -44, 0], "hip": [0.02, -0.25, 0.10], "chest": [18, -50, -4], "hl": [44, -4, 0.80], "bl": [70, 88], "fl": [0.22, 0.56, 8, 0, 0], "root": [0, 0.22]}],
		[0.15, {"chest": [18, -62, -6], "hl": [56, 2, 0.88], "hip": [0.03, -0.24, 0.14], "root": [0, 0.28], "hr": [-60, -40, 0.66], "br": [30, 30]}],
		[0.24, {"chest": [18, -60, -6], "hl": [54, 0, 0.86], "hipr": [10, -46, 0], "hip": [0.03, -0.25, 0.13], "root": [0, 0.28]}],
		[0.36, {"hipr": [6, -40, 0], "hip": [0, -0.20, 0.04], "chest": [6, -52, -4], "hl": [40, -10, 0.70], "bl": [60, 86], "hr": [-50, 26, 0.66], "br": [-120, 62],
				"fl": [0.22, 0.56, 8, 0, 0], "fr": [-0.27, -0.24, -50, 20, 0], "root": [0, 0.28], "head": [8, 0, 0]}],
		[0.66, guard(0.28, {}, WALL)],
	]}
	# 2. Tajo corto y pesado por encima del escudo.
	c["muro_basic_2"] = {"length": 0.68, "contact": [0.11, 0.17], "chain": 0.38, "upper": true, "keys": [
		[0.0, {"root": [0, 0], "hipr": [6, -40, 0], "hip": [0, -0.20, 0.04], "chest": [6, -52, -4], "head": [8, 0, 0], "hl": [40, -10, 0.70], "bl": [60, 86], "hr": [-50, 26, 0.66],
				"br": [-120, 62], "fl": [0.22, 0.28, 8, 0, 0], "fr": [-0.27, -0.52, -50, 20, 0], "two": [0], "fist": [1]}],
		[0.07, {"chest": [0, -50, -6], "hr": [-44, 46, 0.76], "br": [-100, 96]}],
		[0.12, {"hipr": [12, 0, 0], "hip": [0, -0.26, 0.10], "chest": [18, -4, 2], "hr": [-6, 4, 0.92], "br": [-6, 22], "fr": [-0.24, 0.02, -34, 0, 0], "hl": [30, -36, 0.55], "bl": [50, 80]}],
		[0.165, {"chest": [26, 18, 6], "hipr": [12, 14, 0], "hr": [10, -42, 0.94], "br": [14, -24], "root": [0, 0.22], "hip": [0, -0.31, 0.10]}],
		[0.26, {"chest": [25, 18, 6], "hr": [10, -44, 0.92], "br": [16, -22], "root": [0, 0.24], "hl": [36, -34, 0.55]}],
		[0.38, {"hipr": [4, 14, 0], "hip": [0, -0.16, 0.0], "chest": [4, 12, 0], "hr": [-40, -40, 0.74], "br": [-10, 10], "hl": [8, 34, 0.62], "bl": [30, 100], "root": [0, 0.24],
				"fl": [0.22, 0.28, 8, 14, 0], "fr": [-0.24, 0.02, -34, 0, 0]}],
		[0.68, guard(0.24, {}, WALL)],
	]}
	# 3. Levanta el escudo y lo clava en el suelo delante de él.
	c["muro_basic_3"] = {"length": 0.90, "contact": [0.17, 0.23], "chain": 0.48, "upper": true, "keys": [
		[0.0, {"root": [0, 0], "hipr": [4, 14, 0], "hip": [0, -0.16, 0.0], "chest": [4, 12, 0], "head": [8, 0, 0], "hr": [-40, -40, 0.74], "br": [-10, 10], "hl": [8, 34, 0.62],
				"bl": [30, 100], "fl": [0.22, 0.04, 8, 14, 0], "fr": [-0.24, -0.22, -34, 0, 0], "two": [0], "fist": [1]}],
		[0.10, {"hip": [0, 0.0, 0.0], "hipr": [-8, 6, 0], "chest": [-16, 4, 0], "hl": [10, 62, 0.84], "bl": [20, 118], "hr": [-66, 10, 0.86], "br": [-80, 50]}],
		[0.17, {"hip": [0, -0.30, 0.10], "hipr": [18, -8, 0], "chest": [30, -10, 0], "hl": [10, -26, 0.80], "bl": [30, 78], "fl": [0.24, 0.52, 10, 0, 0], "root": [0, 0.24]}],
		[0.21, {"hip": [0, -0.44, 0.12], "hipr": [22, -10, 0], "chest": [42, -12, 0], "hl": [8, -56, 0.84], "bl": [30, 74], "root": [0, 0.26], "hr": [-76, -20, 0.90], "br": [-100, 0]}],
		[0.36, {"hip": [0, -0.42, 0.11], "chest": [39, -12, 0], "hl": [8, -54, 0.83], "root": [0, 0.26], "hr": [-76, -22, 0.90]}],
		[0.48, {"hip": [0, -0.30, 0.05], "chest": [26, -16, 0], "fl": [0.24, 0.52, 10, 0, 0], "fr": [-0.24, -0.22, -44, 10, 0]}],
		[0.90, guard(0.26, {}, WALL)],
	]}
	var bunker := guard(0, {"hip": [0, -0.36, -0.02], "hipr": [14, -30, 0], "chest": [26, -30, 0], "head": [14, 0, 0], "hl": [20, 0, 0.56], "bl": [56, 88],
			"hr": [-70, -30, 0.66], "br": [40, 24]}, WALL)
	c["muro_block"] = {"length": 1.4, "loop": true, "upper": true, "keys": [
		[0.0, bunker], [0.7, {"hip": [0, -0.375, -0.02], "hl": [20, -2, 0.55]}], [1.4, bunker]]}
	c["muro_block_hit"] = {"length": 0.26, "chain": 0.14, "upper": true, "keys": [
		[0.0, bunker],
		[0.04, {"hip": [0, -0.40, -0.10], "chest": [18, -34, 0], "hl": [20, 4, 0.44], "root": [0, -0.03]}],
		[0.26, guard(-0.05, {"hip": [0, -0.36, -0.02], "hipr": [14, -30, 0], "chest": [26, -30, 0], "head": [14, 0, 0], "hl": [20, 0, 0.56], "bl": [56, 88],
				"hr": [-70, -30, 0.66], "br": [40, 24]}, WALL)],
	]}
	# Carga: el escudo va delante y no se mueve; todo lo demás empuja.
	var run: Dictionary = c["charge_run"].duplicate(true)
	for row: Array in run["keys"]:
		row[1].merge({"hl": [26, -6, 0.62], "bl": [50, 80], "hr": [-70, -44, 0.66], "br": [30, 10], "two": [0]}, true)
		if row[1].has("chest"):
			row[1]["chest"] = [34, -34, 0]
	run["speed"] = 6.0
	run["length"] = 0.40
	for row: Array in run["keys"]:
		row[0] = snappedf(row[0] * 0.40 / 0.36, 0.001)
	c["muro_charge_run"] = run
	c["muro_charge_hit"] = {"length": 0.70, "contact": [0.05, 0.13], "chain": 0.40, "stop": 1.0, "keys": [
		[0.0, {"root": [0, 0], "hip": [0, -0.22, 0], "hipr": [26, -24, 0], "chest": [34, -34, 0], "head": [6, 0, 0], "hl": [26, -6, 0.62], "bl": [50, 80], "hr": [-70, -44, 0.66],
				"br": [30, 10], "fl": [0.16, 0.38, 0, 0, 0], "fr": [-0.14, -0.40, -10, 44, 0.02], "fist": [1]}],
		[0.05, {"hl": [46, 6, 0.80], "bl": [70, 86], "chest": [24, -50, -4], "hip": [0, -0.26, 0.14], "root": [0, 0.10]}],
		[0.10, {"hl": [54, 14, 0.88], "bl": [76, 92], "chest": [12, -62, -8], "hipr": [14, -46, 0], "hip": [0, -0.20, 0.20], "root": [0, 0.16], "fl": [0.20, 0.50, 6, 0, 0]}],
		[0.22, {"hl": [54, 12, 0.86], "chest": [14, -60, -7], "hip": [0, -0.22, 0.18], "root": [0, 0.16], "fr": [-0.22, -0.40, -46, 30, 0]}],
		[0.40, {"hip": [0, -0.24, 0.06], "chest": [16, -34, 0], "hl": [20, -14, 0.64], "fl": [0.20, 0.50, 6, 0, 0], "fr": [-0.22, -0.40, -46, 30, 0]}],
		[0.70, guard(0.16, {}, WALL)],
	]}


## Caballero: erguido, de perfil, punta siempre al rival y la mano libre a la espalda.
const KNIGHT := {
	"root": [0, 0], "hip": [0, -0.09, 0], "hipr": [0, 34, 0], "chest": [0, 44, 0], "head": [2, 4, 0],
	"fl": [0.10, -0.24, 78, 0, 0], "fr": [-0.06, 0.24, 2, 0, 0], "hr": [-52, -30, 0.70], "br": [-42, 12],
	"hl": [150, -58, 0.62], "er": [0], "el": [0], "two": [0], "fist": [0.7],
}


static func _knight(c: Dictionary) -> void:
	c["cab_idle"] = {"length": 2.0, "loop": true, "upper": true, "keys": [
		[0.0, guard(0, {}, KNIGHT)],
		[1.0, {"hip": [0, -0.10, 0.01], "hr": [-52, -28, 0.71], "br": [-42, 15]}],
		[2.0, guard(0, {}, KNIGHT)],
	]}
	# 1. Corte corto de muñeca hacia fuera, casi sin mover el cuerpo.
	c["cab_basic_1"] = {"length": 0.56, "contact": [0.08, 0.12], "chain": 0.31, "upper": true, "keys": [
		[0.0, guard(0, {}, KNIGHT)],
		[0.05, {"chest": [-2, 54, 0], "hr": [-22, 6, 0.55], "br": [40, 70], "hipr": [0, 40, 0], "hip": [0, -0.11, -0.03]}],
		[0.09, {"chest": [2, 38, 0], "hr": [-34, -4, 0.92], "br": [-32, 10], "fr": [-0.06, 0.54, 2, 0, 0], "hip": [0, -0.16, 0.06], "root": [0, 0.20]}],
		[0.12, {"chest": [2, 30, 0], "hr": [-52, -10, 0.95], "br": [-78, -4], "root": [0, 0.27]}],
		[0.17, {"chest": [1, 28, 0], "hr": [-58, -8, 0.93], "br": [-92, 6], "hipr": [0, 28, 0], "root": [0, 0.28], "hip": [0, -0.17, 0.06]}],
		[0.31, {"chest": [0, 30, 0], "hr": [-58, 14, 0.74], "br": [-96, 64], "hipr": [0, 28, 0], "hip": [0, -0.12, 0.02], "fr": [-0.06, 0.54, 2, 0, 0],
				"fl": [0.10, 0.02, 78, 0, 0], "root": [0, 0.28], "hl": [150, -58, 0.62]}],
		[0.56, guard(0.28, {}, KNIGHT)],
	]}
	# 2. Vuelve por el mismo camino, de fuera adentro.
	c["cab_basic_2"] = {"length": 0.56, "contact": [0.08, 0.12], "chain": 0.31, "upper": true, "keys": [
		[0.0, {"root": [0, 0], "chest": [0, 30, 0], "hr": [-58, 14, 0.74], "br": [-96, 64], "hipr": [0, 28, 0], "hip": [0, -0.12, 0.02], "fr": [-0.06, 0.26, 2, 0, 0],
				"fl": [0.10, -0.26, 78, 0, 0], "hl": [150, -58, 0.62], "head": [2, 4, 0], "two": [0], "fist": [0.7]}],
		[0.045, {"chest": [-2, 24, 0], "hr": [-62, 26, 0.72], "br": [-120, 78]}],
		[0.09, {"chest": [2, 42, 0], "hr": [-46, 0, 0.93], "br": [-46, 8], "fr": [-0.06, 0.54, 2, 0, 0], "hip": [0, -0.16, 0.06], "root": [0, 0.20]}],
		[0.12, {"chest": [3, 52, 0], "hr": [-34, -10, 0.94], "br": [-6, -4], "root": [0, 0.27], "hipr": [0, 42, 0]}],
		[0.17, {"chest": [3, 55, 0], "hr": [-28, -10, 0.90], "br": [10, 0], "root": [0, 0.28], "hip": [0, -0.17, 0.06]}],
		[0.31, {"chest": [2, 58, 0], "hipr": [0, 46, 0], "hr": [-72, -34, 0.50], "br": [-58, 6], "hip": [0, -0.18, -0.08], "fr": [-0.06, 0.54, 2, 0, 0], "fl": [0.10, 0.02, 78, 0, 0],
				"root": [0, 0.28], "hl": [150, -40, 0.66]}],
		[0.56, guard(0.28, {}, KNIGHT)],
	]}
	# 3. Fondo de esgrima: recta, limpia, brazo trasero que cae para equilibrar.
	c["cab_basic_3"] = {"length": 0.72, "contact": [0.10, 0.16], "chain": 0.40, "upper": true, "keys": [
		[0.0, {"root": [0, 0], "chest": [2, 58, 0], "hipr": [0, 46, 0], "hr": [-72, -34, 0.50], "br": [-58, 6], "hip": [0, -0.18, -0.08], "head": [2, 4, 0],
				"fr": [-0.06, 0.26, 2, 0, 0], "fl": [0.10, -0.26, 78, 0, 0], "hl": [150, -40, 0.66], "two": [0], "fist": [0.4]}],
		[0.07, {"hr": [-62, -8, 0.88], "br": [-58, 2], "hip": [0, -0.20, 0.04], "root": [0, 0.20]}],
		[0.105, {"chest": [6, 66, 0], "hr": [-64, 0, 0.99], "br": [-66, 0], "hip": [0, -0.31, 0.12], "fr": [-0.06, 0.96, 0, 0, 0], "root": [0, 0.46], "hl": [122, -4, 0.94]}],
		[0.15, {"chest": [7, 70, 0], "hr": [-68, 1, 0.995], "br": [-70, -1], "hip": [0, -0.34, 0.14], "root": [0, 0.50], "hl": [118, -10, 0.96]}],
		[0.27, {"chest": [6, 67, 0], "hr": [-65, 0, 0.98], "br": [-67, 1], "hip": [0, -0.32, 0.12], "root": [0, 0.50], "hl": [120, -8, 0.95], "fr": [-0.06, 0.96, 0, 0, 0], "fl": [0.10, -0.26, 78, 0, 0]}],
		[0.40, {"chest": [0, 50, 0], "hr": [-54, -20, 0.74], "br": [-46, 14], "hip": [0, -0.16, 0.0]}],
		[0.72, guard(0.50, {}, KNIGHT)],
	]}
	# Estocada del Caballero: saluda un instante con la hoja vertical y atraviesa a la carrera.
	c["cab_thrust"] = {"length": 0.84, "contact": [0.16, 0.24], "chain": 0.50, "keys": [
		[0.0, guard(0, {}, KNIGHT)],
		[0.09, {"hip": [0, -0.06, -0.06], "chest": [-4, 40, 0], "hr": [-10, -2, 0.45], "br": [-30, 86], "head": [0, 4, 0], "fr": [-0.06, 0.18, 2, 0, 0], "root": [0, 0]}],
		[0.13, {"hr": [-52, -6, 0.60], "br": [-46, 10], "hip": [0, -0.20, 0.06], "root": [0, 0.36], "fl": [0.10, -0.24, 78, 30, 0]}],
		[0.165, {"chest": [16, 68, 0], "hr": [-66, 2, 0.99], "br": [-68, 0], "hip": [0, -0.26, 0.18], "root": [0, 0.92], "fr": [-0.05, 1.46, 0, 0, 0], "hl": [116, 4, 0.96]}],
		[0.22, {"chest": [18, 74, 0], "hr": [-72, 2, 0.995], "br": [-74, -1], "hip": [0, -0.37, 0.16], "root": [0, 1.06], "fl": [0.10, 0.42, 78, 20, 0], "hl": [112, -6, 0.97], "head": [4, 4, 0]}],
		[0.36, {"chest": [16, 71, 0], "hr": [-69, 2, 0.98], "br": [-71, 1], "hip": [0, -0.35, 0.14], "root": [0, 1.06], "fr": [-0.05, 1.46, 0, 0, 0], "fl": [0.10, 0.42, 78, 20, 0], "hl": [114, -4, 0.96]}],
		[0.50, {"chest": [2, 50, 0], "hr": [-54, -20, 0.74], "br": [-46, 14], "hip": [0, -0.18, 0.02]}],
		[0.84, guard(1.06, {}, KNIGHT)],
	]}
	# Contraataque: brazo extendido, punta en la cara del rival.
	var line := guard(0, {"hip": [0, -0.14, -0.06], "chest": [-2, 58, 0], "hipr": [0, 44, 0], "hr": [-56, 6, 0.94], "br": [-54, 10], "hl": [140, -50, 0.6]}, KNIGHT)
	c["cab_counter_hold"] = {"length": 1.0, "loop": true, "keys": [[0.0, line], [0.5, {"br": [-52, 14], "hip": [0, -0.15, -0.06]}], [1.0, line]]}
	c["cab_counter_hit"] = {"length": 0.66, "contact": [0.11, 0.16], "chain": 0.36, "keys": [
		[0.0, line],
		[0.05, {"hr": [-34, 10, 0.70], "br": [30, 44], "chest": [-4, 48, 0], "root": [0, 0]}],
		[0.08, {"hr": [-46, 0, 0.72], "br": [-40, 12], "hip": [0, -0.20, 0.0], "root": [0, 0.12]}],
		[0.115, {"chest": [8, 68, 0], "hr": [-66, 4, 0.99], "br": [-68, 4], "hip": [0, -0.30, 0.12], "fr": [-0.06, 0.92, 0, 0, 0], "root": [0, 0.42], "hl": [118, -4, 0.95]}],
		[0.16, {"chest": [9, 71, 0], "hr": [-69, 4, 0.995], "br": [-71, 3], "root": [0, 0.46], "hip": [0, -0.32, 0.13]}],
		[0.28, {"chest": [8, 68, 0], "hr": [-66, 4, 0.98], "br": [-68, 5], "root": [0, 0.46], "hip": [0, -0.30, 0.11], "fr": [-0.06, 0.92, 0, 0, 0], "hl": [120, -6, 0.94]}],
		[0.66, guard(0.46, {}, KNIGHT)],
	]}
