extends RefCounted
## Clips del pícaro (ver warrior_clips.gd para el formato y pose_solver.gd para los canales). Daga derecha en agarre
## normal, izquierda en agarre inverso (`bl` = hacia dónde apunta la hoja). Siempre bajo, sobre las puntas, y la cadera
## va por delante del pecho y este del brazo.
## Regenerar: tools/godot.sh 100 --headless --path . -s res://tools/anim/bake_warrior.gd -- rogue

const War := preload("res://tools/anim/warrior_clips.gd")

const AFTER := {
	"rog_run": "rog_idle", "rog_step_f": "rog_idle", "rog_step_b": "rog_idle", "rog_step_l": "rog_idle", "rog_step_r": "rog_idle",
	"rog_push": "rog_idle", "rog_brake": "rog_idle", "rog_basic_1": "rog_idle", "rog_basic_2": "rog_basic_1", "rog_basic_3": "rog_basic_2", "rog_basic_4": "rog_basic_3",
	"rog_cross_ready": "rog_idle", "rog_cross_hold": "rog_cross_ready", "rog_cross_strike": "rog_cross_hold",
	"rog_step": "rog_idle", "rog_anchor_throw": "rog_idle", "rog_anchor_dash": "rog_idle", "rog_venom": "rog_idle",
	"rog_smoke": "rog_idle", "rog_throat": "rog_idle", "rog_dance_in": "rog_idle", "rog_dance_loop": "rog_dance_in",
	"rog_dance_out": "rog_dance_loop", "rog_roll": "rog_idle", "rog_flinch_l": "rog_idle", "rog_flinch_r": "rog_idle",
	"rog_stagger": "rog_idle", "rog_opened": "rog_stagger", "rog_jump_start": "rog_idle", "rog_jump_rise": "rog_jump_start",
	"rog_jump_fall": "rog_jump_rise", "rog_jump_land": "rog_jump_fall", "rog_death": "rog_stagger",
}

const GUARD := {
	"root": [0, 0], "hip": [0, -0.20, 0], "hipr": [10, -20, 0], "chest": [26, -12, 0], "head": [2, 8, 0],
	"fl": [0.19, 0.24, 10, 20, 0], "fr": [-0.22, -0.20, -40, 34, 0],
	"hr": [-30, -40, 0.66], "br": [6, 4], "hl": [24, -30, 0.60], "bl": [118, -28], "er": [6], "el": [16],
	"two": [0], "fist": [1],
}


static func guard(z := 0.0, changes := {}) -> Dictionary:
	var out := GUARD.duplicate(true)
	out["root"] = [0, z]
	for foot: String in ["fl", "fr"]:
		out[foot][1] += z
	out.merge(changes, true)
	return out


static func all() -> Dictionary:
	var clips := {}
	_move(clips)
	_basics(clips)
	_skills(clips)
	_body(clips)
	for id: String in clips:
		var clip: Dictionary = clips[id]
		clip["reverse_l"] = true
		clip["tip"] = 0.56  # largo de dagger.glb
		if AFTER.has(id):
			clip["after"] = AFTER[id]
		clip["tracks"] = {}
		for row: Array in clip["keys"]:
			for channel: String in row[1]:
				if not clip["tracks"].has(channel):
					clip["tracks"][channel] = []
				clip["tracks"][channel].append([float(row[0]), row[1][channel]])
	return clips


static func _move(c: Dictionary) -> void:
	# Quieto: rebota sobre las puntas y cambia el peso de pie; las hojas nunca se paran.
	c["rog_idle"] = {"length": 1.6, "loop": true, "upper": true, "keys": [
		[0.0, guard()],
		[0.4, {"hip": [0.035, -0.235, 0.01], "hipr": [12, -24, 3], "chest": [28, -10, 0], "head": [2, 4, 0],
				"hr": [-32, -44, 0.66], "br": [2, -4], "hl": [22, -27, 0.60], "bl": [122, -22]}],
		[0.8, {"hip": [0.0, -0.19, 0.0], "hipr": [9, -19, 0], "chest": [24, -13, 0], "hr": [-28, -38, 0.68], "br": [10, 10],
				"hl": [26, -32, 0.60], "bl": [112, -32]}],
		[1.2, {"hip": [-0.035, -0.235, -0.01], "hipr": [12, -16, -3], "chest": [28, -16, 0], "head": [3, 12, 0],
				"hr": [-33, -43, 0.64], "br": [0, 2], "hl": [21, -28, 0.58], "bl": [126, -26]}],
		[1.6, guard()],
	]}
	# Carrera: muy inclinado, brazos atrás con las hojas rozando el aire, zancada larga y sobre las puntas. Las
	# zancadas salen de la misma receta que las del guerrero (en 0 pisa el pie izquierdo).
	c["rog_run"] = War._gait(0.48, 5.0, 0.30, Vector2(0, 1), 0.26, guard(0, {"hip": [0, -0.20, 0.03], "hipr": [26, 0, 0], "chest": [42, 0, 0],
			"head": [-8, 0, 0], "fl": [0.08, -0.04, 2, 0, 0], "fr": [-0.08, -0.04, -4, 0, 0], "hr": [-138, -40, 0.82], "br": [172, -8],
			"hl": [138, -40, 0.82], "bl": [-10, -16], "er": [0], "el": [0]}), {"bob": 0.04, "twist": 16.0})
	# Pasos en guardia: agazapado y sin cruzar los pies, cortos y rápidos.
	for way: Array in [["rog_step_f", Vector2(0, 1)], ["rog_step_b", Vector2(0, -1)], ["rog_step_l", Vector2(1, 0)], ["rog_step_r", Vector2(-1, 0)]]:
		c[way[0]] = War._gait(0.38, 3.2, 0.5, way[1], 0.09, guard(0, {"hip": [0.01 * way[1].x, -0.23, 0.02 * way[1].y],
				"hipr": [10 + 5 * way[1].y, -12, -6 * way[1].x], "fl": [0.18, 0.13, 10, 0, 0], "fr": [-0.19, -0.13, -30, 0, 0]}), {"bob": 0.025, "twist": 8.0})
	# Arranque: se dispara desde abajo.
	c["rog_push"] = {"length": 0.18, "chain": 0.18, "upper": true, "keys": [
		[0.0, guard(0, {"hip": [0, -0.36, 0.08], "hipr": [28, -10, 0], "chest": [46, -12, 0], "head": [-10, 4, 0], "fl": [0.10, 0.18, 4, 10, 0],
				"fr": [-0.13, -0.44, -14, 44, 0], "hr": [-60, -46, 0.76], "br": [-120, -6], "hl": [70, -44, 0.70], "bl": [40, -20]})],
		[0.09, {"hip": [0, -0.24, 0.09], "fr": [-0.12, -0.56, -10, 60, 0.04], "fl": [0.09, 0.28, 2, 8, 0.10], "hr": [-120, -40, 0.80], "br": [-160, -8], "hl": [120, -40, 0.78], "bl": [0, -18]}],
		[0.18, {"hip": [0, -0.19, 0.04], "hipr": [26, 0, 0], "chest": [42, 0, 0], "fr": [-0.09, -0.26, -6, 50, 0.24], "fl": [0.08, 0.30, 2, -6, 0.0]}],
	]}
	# Frenada: derrapa de lado, casi sentado, con una hoja rozando el suelo.
	c["rog_brake"] = {"length": 0.32, "chain": 0.10, "upper": true, "keys": [
		[0.0, guard(0, {"hip": [0, -0.30, -0.14], "hipr": [-4, -52, 0], "chest": [14, -40, 6], "head": [8, 30, 0], "fl": [0.15, 0.44, -20, -10, 0],
				"fr": [-0.20, -0.22, -70, 8, 0], "hr": [-96, -52, 0.88], "br": [-140, -30], "hl": [50, -10, 0.70], "bl": [140, -10]})],
		[0.10, {"hip": [0, -0.42, -0.10], "chest": [24, -36, 6], "hr": [-88, -60, 0.90]}],
		[0.20, {"hip": [0, -0.26, -0.03], "hipr": [8, -30, 0], "chest": [26, -18, 0], "fl": [0.19, 0.36, 4, 0, 0], "hr": [-44, -46, 0.74], "br": [-20, -10]}],
		[0.32, guard()],
	]}


## Cuatro colmillos: derecha de fuera adentro, izquierda inversa de dentro afuera, derecha de revés hacia arriba y
## las dos en tijera. Cada uno empieza donde acabó el anterior.
static func _basics(c: Dictionary) -> void:
	var end1 := {"root": [0, 0.12], "hipr": [10, 26, 0], "hip": [0.03, -0.24, 0.05], "chest": [26, 40, 0], "head": [4, -6, 0],
			"hr": [52, -28, 0.72], "br": [104, -12], "hl": [62, -30, 0.55], "bl": [150, -10], "fl": [0.19, 0.36, 10, 20, 0], "fr": [-0.22, -0.08, -40, 34, 0]}
	c["rog_basic_1"] = {"length": 0.50, "contact": [0.07, 0.11], "chain": 0.21, "upper": true, "keys": [
		[0.0, guard()],
		[0.025, {"hipr": [10, -2, 0]}],
		[0.045, {"chest": [20, -52, -4], "hr": [-82, -6, 0.70], "br": [-130, 26], "hl": [8, -20, 0.62], "bl": [110, -20], "hip": [-0.04, -0.22, 0.0], "root": [0, 0.01]}],
		[0.07, {"hipr": [10, 24, 0], "fl": [0.19, 0.36, 10, 20, 0]}],
		[0.085, {"chest": [26, 2, 0], "hr": [-6, -16, 0.95], "br": [6, -4], "hl": [44, -30, 0.55], "root": [0, 0.08]}],
		[0.115, {"chest": [27, 36, 2], "hr": [40, -26, 0.88], "br": [72, -10], "root": [0, 0.12], "hip": [0.03, -0.24, 0.05], "fr": [-0.22, -0.20, -40, 34, 0]}],
		[0.21, end1],
		[0.50, guard(0.12)],
	]}
	var end2 := {"root": [0, 0.24], "hipr": [12, -30, 0], "hip": [-0.04, -0.24, 0.06], "chest": [24, -46, 0], "head": [4, 12, 0],
			"hr": [-58, -36, 0.55], "br": [-30, -24], "hl": [-46, -18, 0.80], "bl": [-110, -6], "fl": [0.19, 0.48, 10, 20, 0], "fr": [-0.22, -0.02, -40, 34, 0]}
	c["rog_basic_2"] = {"length": 0.50, "contact": [0.07, 0.11], "chain": 0.21, "upper": true, "keys": [
		[0.0, end1],
		[0.025, {"hipr": [10, 14, 0]}],
		[0.045, {"chest": [22, 52, 4], "hl": [86, -4, 0.62], "bl": [170, 6], "hr": [40, -44, 0.55], "br": [70, -30], "root": [0, 0.14]}],
		[0.07, {"hipr": [12, -28, 0]}],
		[0.085, {"chest": [26, -8, 0], "hl": [18, -8, 0.90], "bl": [96, -2], "hr": [-30, -44, 0.55], "root": [0, 0.21], "fl": [0.19, 0.48, 10, 20, 0]}],
		[0.115, {"chest": [25, -44, -2], "hl": [-42, -12, 0.90], "bl": [8, 0], "root": [0, 0.24], "hip": [-0.04, -0.25, 0.06]}],
		[0.155, {"bl": [-70, -4]}],
		[0.21, end2],
		[0.50, guard(0.24)],
	]}
	var end3 := {"root": [0, 0.34], "hipr": [4, 18, 0], "hip": [0.02, -0.16, 0.04], "chest": [12, 30, 4], "head": [2, -4, 0],
			"hr": [-52, 24, 0.82], "br": [-82, 56], "hl": [40, -40, 0.55], "bl": [126, -22], "fl": [0.19, 0.46, 10, 12, 0], "fr": [-0.22, 0.14, -40, 40, 0]}
	c["rog_basic_3"] = {"length": 0.52, "contact": [0.08, 0.12], "chain": 0.22, "upper": true, "keys": [
		[0.0, end2],
		[0.03, {"hip": [-0.03, -0.31, 0.04], "hipr": [20, -26, 0]}],
		[0.055, {"chest": [38, -40, 0], "hr": [44, -52, 0.66], "br": [110, -30], "hl": [6, -26, 0.60], "bl": [70, -30]}],
		[0.08, {"hipr": [2, 16, 0]}],
		[0.095, {"chest": [20, 0, 0], "hr": [0, -10, 0.96], "br": [-4, 24], "root": [0, 0.31], "hip": [0, -0.20, 0.08], "fr": [-0.22, 0.14, -40, 40, 0]}],
		[0.125, {"chest": [6, 34, 6], "hr": [-46, 22, 0.94], "br": [-70, 60], "root": [0, 0.34], "hl": [46, -44, 0.55], "bl": [132, -18]}],
		[0.22, end3],
		[0.52, guard(0.34)],
	]}
	# 4. Tijera: se abre entera, salta medio paso y las dos hojas cierran en cruz mientras cae casi al suelo.
	c["rog_basic_4"] = {"length": 0.66, "contact": [0.09, 0.14], "chain": 0.31, "upper": true, "keys": [
		[0.0, end3],
		[0.03, {"hip": [0, -0.12, 0.02], "hipr": [-2, 0, 0]}],
		[0.06, {"chest": [-6, 0, 0], "head": [10, 0, 0], "hr": [-86, 34, 0.86], "br": [-120, 50], "hl": [86, 34, 0.86], "bl": [150, 40],
				"fr": [-0.22, 0.34, -30, 30, 0.14], "fl": [0.19, 0.52, 10, 30, 0.08], "root": [0, 0.44]}],
		[0.095, {"hipr": [22, 0, 0]}],
		[0.11, {"chest": [32, 0, 0], "hr": [6, -14, 0.92], "br": [52, -14], "hl": [-6, -18, 0.90], "bl": [-52, -10], "root": [0, 0.56]}],
		[0.14, {"hip": [0, -0.36, 0.08], "chest": [44, 0, 0], "head": [-8, 0, 0], "hr": [34, -40, 0.82], "br": [84, -34], "hl": [-32, -42, 0.82], "bl": [-92, -30],
				"fl": [0.24, 0.88, 14, 6, 0], "fr": [-0.26, 0.30, -44, 46, 0], "root": [0, 0.62]}],
		[0.22, {"hip": [0, -0.38, 0.08], "chest": [46, 0, 0], "hr": [38, -46, 0.80], "hl": [-36, -48, 0.80]}],
		[0.31, {"hip": [0, -0.30, 0.04], "chest": [34, -4, 0], "hr": [6, -48, 0.70], "br": [30, -20], "hl": [-6, -44, 0.66], "bl": [20, -34]}],
		[0.66, guard(0.62)],
	]}


static func _skills(c: Dictionary) -> void:
	# --- Cruce: se encoge con las hojas cruzadas al pecho y sale disparado abriéndolas en cruz ---
	var coil := {"root": [0, 0], "hip": [-0.02, -0.36, -0.10], "hipr": [20, -28, 0], "chest": [38, -22, 0], "head": [-10, 14, 0],
			"fl": [0.19, 0.34, 8, 16, 0], "fr": [-0.22, -0.34, -44, 46, 0], "hr": [42, -20, 0.52], "br": [122, 16],
			"hl": [-40, -14, 0.52], "bl": [-120, 20], "er": [20], "el": [20]}
	c["rog_cross_ready"] = {"length": 0.12, "chain": 0.12, "keys": [
		[0.0, guard()],
		[0.05, {"hip": [0, -0.28, -0.06], "hr": [6, -30, 0.55], "hl": [0, -26, 0.55]}],
		[0.12, coil],
	]}
	c["rog_cross_hold"] = {"length": 0.24, "loop": true, "keys": [
		[0.0, coil],
		[0.08, {"hip": [-0.025, -0.385, -0.115], "chest": [41, -25, 0], "br": [126, 20], "bl": [-124, 24]}],
		[0.16, {"hip": [-0.015, -0.355, -0.095], "chest": [37, -20, 0], "br": [119, 13], "bl": [-116, 17]}],
		[0.24, coil],
	]}
	var flight := {"hip": [0, -0.34, 0.20], "hipr": [40, 0, 0], "chest": [54, 0, 0], "head": [-28, 0, 0],
			"fl": [0.10, 0.40, 0, 20, 0.14], "fr": [-0.10, -0.52, -6, 64, 0.22], "hr": [-70, -12, 0.96], "br": [-110, 4],
			"hl": [70, -12, 0.96], "bl": [110, 4], "er": [0], "el": [0]}
	c["rog_cross_strike"] = {"length": 0.70, "contact": [0.05, 0.15], "chain": 0.40, "keys": [
		[0.0, coil],
		[0.035, {"hip": [0, -0.32, 0.12], "hipr": [34, 0, 0], "chest": [48, 0, 0], "hr": [4, -10, 0.94], "br": [34, 4], "hl": [-4, -10, 0.94], "bl": [-34, 4]}],
		[0.07, flight],
		[0.15, flight.merged({"hr": [-108, 0, 0.94], "br": [-150, 12], "hl": [108, 0, 0.94], "bl": [150, 12], "fl": [0.14, 0.42, 6, 0, 0.0], "fr": [-0.16, -0.46, -30, 50, 0]}, true)],
		# Frenada: clavado en el suelo, de cara a quien acaba de cruzar.
		[0.24, {"hip": [0, -0.40, -0.04], "hipr": [14, -34, 0], "chest": [30, -30, 0], "head": [-6, 18, 0], "hr": [-96, -34, 0.80], "br": [-140, -10],
				"hl": [44, -28, 0.70], "bl": [120, -30], "fl": [0.22, 0.40, 14, 0, 0], "fr": [-0.28, -0.36, -52, 24, 0]}],
		[0.40, {"hip": [0, -0.30, -0.02], "chest": [30, -20, 0], "hr": [-52, -40, 0.70], "br": [-30, -6], "hl": [30, -30, 0.62]}],
		[0.70, guard()],
	]}

	# --- Paso sombrío: se hunde tapándose con el brazo y reaparece ya girando hacia la espalda ---
	c["rog_step"] = {"length": 0.62, "contact": [0.15, 0.18], "chain": 0.38, "keys": [
		[0.0, guard()],
		[0.07, {"hip": [0, -0.34, 0.0], "hipr": [16, 30, 0], "chest": [36, 52, 0], "head": [14, 30, 0], "hr": [46, -26, 0.55], "br": [130, 0],
				"hl": [4, 4, 0.55], "bl": [-96, 6], "fl": [0.14, 0.14, 24, 30, 0], "fr": [-0.14, -0.10, -10, 40, 0]}],
		[0.145, {"hip": [0, -0.56, 0.0], "hipr": [24, 60, 0], "chest": [56, 84, 0], "head": [26, 40, 0], "hr": [60, -40, 0.45], "hl": [-10, -20, 0.45],
				"fl": [0.12, 0.10, 40, 46, 0], "fr": [-0.12, -0.08, 10, 56, 0]}],
		[0.155, {"hip": [0, -0.50, 0.0], "hipr": [18, -60, 0], "chest": [42, -78, 0], "head": [0, 20, 0], "hr": [-80, -20, 0.7], "br": [-150, 20],
				"hl": [50, -20, 0.6], "bl": [130, -10]}],
		[0.26, {"hip": [0, -0.30, 0.05], "hipr": [10, -26, 0], "chest": [28, -30, 0], "head": [2, 8, 0], "hr": [-56, -6, 0.72], "br": [-24, 40],
				"hl": [26, -18, 0.66], "bl": [110, -20], "fl": [0.20, 0.28, 10, 16, 0], "fr": [-0.22, -0.22, -44, 36, 0]}],
		[0.38, {"hip": [0, -0.24, 0.02], "hr": [-40, -30, 0.68], "br": [0, 14]}],
		[0.62, guard()],
	]}

	# --- Daga ancla: latigazo por encima del hombro con todo el cuerpo detrás ---
	c["rog_anchor_throw"] = {"length": 0.58, "contact": [0.09, 0.12], "chain": 0.30, "upper": true, "keys": [
		[0.0, guard()],
		[0.05, {"hipr": [4, -46, 0], "hip": [-0.05, -0.20, -0.06], "chest": [8, -62, -8], "hr": [-112, 40, 0.66], "br": [-150, 10],
				"hl": [6, -6, 0.86], "bl": [90, 0], "fr": [-0.22, -0.24, -52, 20, 0]}],
		[0.075, {"hipr": [12, 6, 0]}],
		[0.095, {"chest": [26, 4, 0], "hr": [-8, 8, 0.97], "br": [0, -4], "hip": [0.02, -0.24, 0.10], "root": [0, 0.12], "fl": [0.19, 0.44, 10, 4, 0]}],
		[0.14, {"chest": [40, 36, 6], "hipr": [16, 24, 0], "hr": [30, -34, 0.94], "br": [40, -46], "hl": [70, -30, 0.7], "bl": [150, -10], "root": [0, 0.18]}],
		[0.30, {"chest": [34, 22, 3], "hr": [20, -46, 0.82], "br": [30, -40], "hip": [0.01, -0.26, 0.06], "fr": [-0.22, -0.04, -46, 40, 0]}],
		[0.58, guard(0.18)],
	]}
	# Vuela tras la daga: casi tumbado, las hojas por delante en punta.
	var dive := {"hip": [0, -0.26, 0.16], "hipr": [52, 0, 0], "chest": [62, 0, 0], "head": [-44, 0, 0], "fl": [0.09, -0.20, 0, 50, 0.30],
			"fr": [-0.09, -0.55, -4, 70, 0.46], "hr": [-6, 2, 0.98], "br": [0, 0], "hl": [34, -10, 0.86], "bl": [6, -4], "er": [0], "el": [0]}
	c["rog_anchor_dash"] = {"length": 0.72, "contact": [0.05, 0.22], "chain": 0.42, "keys": [
		[0.0, guard()],
		[0.035, {"hip": [0, -0.36, -0.04], "hipr": [24, -10, 0], "chest": [44, -20, 0], "hr": [-60, -30, 0.5]}],
		[0.07, dive],
		[0.18, dive.merged({"chest": [60, 14, 0], "hr": [30, -14, 0.96], "br": [50, -10], "hl": [-20, -8, 0.90], "bl": [-60, 0]}, true)],
		[0.23, {"hip": [0, -0.42, 0.06], "hipr": [20, 30, 0], "chest": [36, 40, 0], "head": [-10, -10, 0], "hr": [70, -34, 0.86], "br": [120, -20],
				"hl": [-44, -30, 0.80], "bl": [-110, -20], "fl": [0.22, 0.44, 14, 0, 0], "fr": [-0.26, -0.30, -46, 30, 0]}],
		[0.42, {"hip": [0, -0.28, 0.02], "hipr": [12, 0, 0], "chest": [28, 4, 0], "hr": [0, -44, 0.70], "br": [30, -14], "hl": [20, -36, 0.64], "bl": [110, -30]}],
		[0.72, guard()],
	]}

	# --- Filo envenenado: afila una hoja contra otra delante de la cara y las abre de golpe ---
	c["rog_venom"] = {"length": 0.56, "contact": [0.16, 0.20], "chain": 0.30, "upper": true, "keys": [
		[0.0, guard()],
		[0.07, {"hipr": [8, -4, 0], "hip": [0, -0.16, 0.0], "chest": [10, -4, 0], "head": [12, 4, 0], "hr": [22, 2, 0.58], "br": [78, 30],
				"hl": [-18, -10, 0.56], "bl": [-70, 24]}],
		[0.14, {"hr": [36, -8, 0.62], "br": [92, 6], "hl": [-32, 4, 0.60], "bl": [-92, -6], "chest": [14, -2, 0]}],
		[0.18, {"hip": [0, -0.28, 0.04], "hipr": [16, -10, 0], "chest": [30, -8, 0], "head": [-6, 0, 0], "hr": [-66, -16, 0.90], "br": [-100, 20],
				"hl": [66, -16, 0.90], "bl": [110, 20]}],
		[0.30, {"hip": [0, -0.25, 0.02], "hr": [-52, -28, 0.80], "br": [-60, 10], "hl": [52, -28, 0.72]}],
		[0.56, guard()],
	]}

	# --- Bomba de humo: sube la mano y la estrella contra el suelo, cayendo con ella ---
	c["rog_smoke"] = {"length": 0.66, "contact": [0.16, 0.20], "chain": 0.34, "keys": [
		[0.0, guard()],
		[0.09, {"hip": [0, -0.08, 0], "hipr": [-4, -10, 0], "chest": [-8, -16, 0], "head": [-4, 8, 0], "hr": [-30, 62, 0.82], "br": [-100, 40],
				"hl": [40, -10, 0.55], "bl": [130, 0], "fl": [0.19, 0.24, 10, 34, 0], "fr": [-0.22, -0.20, -40, 50, 0]}],
		[0.17, {"hip": [0, -0.48, 0.06], "hipr": [26, 0, 0], "chest": [52, 6, 0], "head": [-16, 0, 0], "hr": [6, -62, 0.90], "br": [20, -70],
				"hl": [78, -16, 0.80], "bl": [150, -20], "fl": [0.26, 0.30, 24, 0, 0], "fr": [-0.30, -0.24, -54, 38, 0]}],
		[0.34, {"hip": [0, -0.44, 0.04], "chest": [46, -6, 0], "hr": [-10, -58, 0.84], "br": [10, -50], "hl": [66, -26, 0.74]}],
		[0.66, guard()],
	]}

	# --- Garganta: un solo tajo. La izquierda adelante como quien agarra, la derecha muy atrás, y cruza todo ---
	c["rog_throat"] = {"length": 0.82, "contact": [0.12, 0.16], "chain": 0.42, "keys": [
		[0.0, guard()],
		[0.08, {"hipr": [6, -52, 0], "hip": [-0.07, -0.30, -0.08], "chest": [14, -74, -8], "head": [2, 36, 0], "hr": [-108, 6, 0.72], "br": [-164, 14],
				"hl": [56, 2, 0.90], "bl": [160, -10], "fl": [0.19, 0.32, 8, 10, 0], "fr": [-0.22, -0.28, -62, 14, 0]}],
		[0.105, {"hipr": [8, 14, 0], "br": [-150, 8], "hr": [-92, 8, 0.80]}],
		[0.125, {"chest": [18, -6, 0], "hr": [-12, 6, 0.99], "br": [-26, 2], "hip": [0, -0.26, 0.12], "root": [0, 0.26], "fl": [0.19, 0.62, 10, 0, 0],
				"hl": [70, -20, 0.6]}],
		[0.16, {"hipr": [8, 40, 0], "chest": [20, 58, 8], "head": [2, -22, 0], "hr": [46, 4, 0.96], "br": [100, 0], "hip": [0.05, -0.28, 0.14],
				"root": [0, 0.34], "hl": [96, -34, 0.66], "bl": [176, -20], "fr": [-0.22, -0.20, -40, 46, 0]}],
		[0.28, {"chest": [23, 68, 10], "hr": [62, -2, 0.92], "br": [126, -8], "hip": [0.05, -0.31, 0.14]}],
		[0.42, {"hipr": [10, 22, 0], "chest": [26, 34, 4], "hr": [40, -30, 0.78], "br": [80, -20], "hip": [0.02, -0.26, 0.08], "hl": [50, -30, 0.6]}],
		[0.82, guard(0.34)],
	]}

	# --- Danza de filos: se comprime, salta, y corta girando en el aire; un corte por cada mano ---
	var air_a := {"hip": [0, -0.20, 0], "hipr": [14, -40, -8], "chest": [28, -58, -10], "head": [4, 20, 0], "fl": [0.16, 0.20, 0, 30, 0.14],
			"fr": [-0.18, -0.26, -30, 50, 0.24], "hr": [-100, 16, 0.80], "br": [-150, 20], "hl": [34, -20, 0.80], "bl": [100, 0], "er": [0], "el": [0]}
	var air_b := {"hip": [0, -0.26, 0], "hipr": [14, 40, 8], "chest": [30, 58, 10], "head": [4, -20, 0], "fl": [0.18, -0.22, 30, 50, 0.22],
			"fr": [-0.16, 0.24, 0, 30, 0.12], "hr": [52, -24, 0.84], "br": [100, -16], "hl": [96, 6, 0.80], "bl": [160, 10]}
	c["rog_dance_in"] = {"length": 0.14, "chain": 0.14, "keys": [
		[0.0, guard()],
		[0.07, {"hip": [0, -0.42, -0.06], "hipr": [26, -30, 0], "chest": [46, -40, 0]}],
		[0.14, air_a],
	]}
	c["rog_dance_loop"] = {"length": 0.48, "loop": true, "contact": [0.0, 0.48], "chain": 0.24, "keys": [
		[0.0, air_a],
		[0.035, {"hr": [-8, -4, 0.98], "br": [-4, 0], "chest": [26, -6, 0], "hipr": [14, 6, 0]}],
		[0.08, {"hr": [56, -14, 0.92], "br": [110, -8], "chest": [28, 48, 8], "hl": [100, 10, 0.75]}],
		[0.15, {"hip": [0, -0.08, 0], "fl": [0.14, 0.02, 10, 50, 0.30], "fr": [-0.14, -0.08, -10, 60, 0.36]}],
		[0.24, air_b],
		[0.275, {"hl": [10, -2, 0.98], "bl": [20, 0], "chest": [26, 6, 0], "hipr": [14, -6, 0]}],
		[0.32, {"hl": [-52, -12, 0.92], "bl": [-100, -8], "chest": [28, -46, -8], "hr": [-30, -34, 0.6]}],
		[0.39, {"hip": [0, -0.08, 0], "fl": [0.14, -0.08, 10, 60, 0.36], "fr": [-0.14, 0.02, -10, 50, 0.30]}],
		[0.48, air_a],
	]}
	c["rog_dance_out"] = {"length": 0.60, "chain": 0.28, "keys": [
		[0.0, air_a],
		[0.10, {"hip": [0, -0.46, 0], "hipr": [24, -20, 0], "chest": [42, -10, 0], "head": [-12, 6, 0], "hr": [-84, -30, 0.90], "br": [-120, -14],
				"hl": [84, -30, 0.86], "bl": [130, -20], "fl": [0.28, 0.26, 20, 8, 0], "fr": [-0.30, -0.28, -48, 30, 0]}],
		[0.28, {"hip": [0, -0.36, 0], "chest": [34, -12, 0], "hr": [-52, -40, 0.74], "br": [-20, -10], "hl": [40, -30, 0.64]}],
		[0.60, guard()],
	]}


static func _body(c: Dictionary) -> void:
	# Voltereta: se hace un ovillo, gira entera por delante y sale ya en guardia.
	var tuck := {"hip": [0, -0.50, 0], "hipr": [40, 0, 0], "chest": [72, 0, 0], "head": [40, 0, 0], "fl": [0.12, 0.10, 0, 40, 0.16],
			"fr": [-0.12, -0.02, 0, 50, 0.16], "hr": [22, -44, 0.45], "br": [150, 20], "hl": [-22, -44, 0.45], "bl": [-150, 20], "er": [0], "el": [0]}
	c["rog_roll"] = {"length": 0.40, "chain": 0.30, "keys": [
		[0.0, guard(0, {"flip": [0]})],
		[0.05, tuck.merged({"flip": [50]})],
		[0.11, {"flip": [140], "hip": [0, -0.54, 0]}],
		[0.18, {"flip": [252], "hip": [0, -0.54, 0]}],
		[0.25, tuck.merged({"flip": [340]})],
		[0.30, {"flip": [360], "hip": [0, -0.40, 0.02], "hipr": [20, -14, 0], "chest": [38, -8, 0], "head": [-4, 6, 0], "hr": [-40, -40, 0.7], "br": [10, -10],
				"hl": [30, -30, 0.6], "bl": [120, -28], "fl": [0.20, 0.28, 10, 10, 0], "fr": [-0.22, -0.20, -40, 30, 0]}],
		[0.40, guard(0, {"flip": [360]})],
	]}

	c["rog_jump_start"] = {"length": 0.12, "chain": 0.12, "keys": [
		[0.0, guard()],
		[0.12, {"hip": [0, -0.36, 0], "hipr": [20, -10, 0], "chest": [42, -6, 0], "hr": [-70, -48, 0.8], "br": [-140, -20], "hl": [70, -48, 0.8]}],
	]}
	var up := {"hip": [0, -0.10, 0], "hipr": [8, -10, 0], "chest": [20, -8, 0], "head": [6, 0, 0], "fl": [0.14, 0.24, 6, 20, 0.34],
			"fr": [-0.14, -0.16, -20, 50, 0.46], "hr": [-72, -8, 0.82], "br": [-140, -10], "hl": [66, -6, 0.82], "bl": [130, -14], "er": [0], "el": [0]}
	c["rog_jump_rise"] = {"length": 0.5, "loop": true, "upper": true, "keys": [
		[0.0, up], [0.25, {"hr": [-76, -2, 0.84], "hl": [70, 0, 0.84], "fl": [0.14, 0.26, 6, 20, 0.38]}], [0.5, up],
	]}
	var down := up.merged({"chest": [26, -8, 0], "head": [12, 0, 0], "hr": [-84, 20, 0.86], "br": [-130, 20], "hl": [80, 22, 0.86], "bl": [120, 10],
			"fl": [0.20, 0.16, 8, 20, 0.14], "fr": [-0.20, -0.22, -30, 36, 0.20]}, true)
	c["rog_jump_fall"] = {"length": 0.4, "loop": true, "upper": true, "keys": [
		[0.0, down], [0.2, {"hr": [-86, 24, 0.86], "hl": [82, 26, 0.86]}], [0.4, down],
	]}
	c["rog_jump_land"] = {"length": 0.32, "chain": 0.12, "upper": true, "keys": [
		[0.0, {"hip": [0, -0.14, 0], "hipr": [10, -14, 0], "chest": [24, -10, 0], "hr": [-60, -10, 0.8], "br": [-90, 0], "hl": [56, -10, 0.8], "bl": [130, -20],
				"fl": [0.19, 0.24, 10, 10, 0], "fr": [-0.22, -0.20, -40, 20, 0]}],
		[0.07, {"hip": [0, -0.46, 0.02], "hipr": [24, -18, 0], "chest": [46, -10, 0], "head": [-10, 6, 0], "hr": [-48, -50, 0.82], "br": [-20, -30], "hl": [48, -52, 0.8]}],
		[0.32, guard()],
	]}

	for spec: Array in [["rog_flinch_l", 1.0], ["rog_flinch_r", -1.0]]:
		var s: float = spec[1]
		c[spec[0]] = {"length": 0.3, "chain": 0.0, "upper": true, "keys": [
			[0.0, guard()],
			[0.07, {"hip": [-0.04 * s, -0.17, -0.07], "hipr": [-2, -20 - 14 * s, 0], "chest": [4, -12 - 30 * s, -12 * s], "head": [-14, -20 * s, -8 * s],
					"hr": [-48, -26, 0.62], "br": [-30, 30], "hl": [46, -18, 0.56]}],
			[0.3, guard()],
		]}
	# Tambaleo: se va hacia atrás y manotea para no caer.
	var reeled := {"hip": [0.05, -0.20, -0.18], "hipr": [-10, -20, 8], "chest": [-14, -30, 10], "head": [-20, 14, 8], "hr": [-92, 14, 0.82], "br": [-130, 40],
			"hl": [74, 20, 0.78], "bl": [140, 20], "fl": [0.20, 0.20, 10, -20, 0], "fr": [-0.24, -0.42, -44, 10, 0]}
	c["rog_stagger"] = {"length": 0.6, "chain": 0.6, "keys": [
		[0.0, guard()], [0.14, reeled], [0.34, {"hip": [-0.04, -0.30, -0.10], "chest": [22, -4, -8], "head": [14, 0, -6], "hr": [-60, -40, 0.8], "br": [-40, -20]}],
		[0.6, guard()],
	]}
	# Abierto: rodilla en tierra, apoyado en la daga derecha y con la cabeza colgando.
	var down_knee := {"hip": [0, -0.50, -0.06], "hipr": [16, -10, 0], "chest": [40, -6, 4], "head": [38, -4, 6], "fl": [0.19, 0.30, 10, 0, 0],
			"fr": [-0.18, -0.44, -14, 70, 0], "hr": [-18, -66, 0.94], "br": [0, -88], "hl": [30, -68, 0.72], "bl": [100, -60], "er": [0], "el": [0]}
	c["rog_opened"] = {"length": 1.0, "loop": true, "keys": [
		[0.0, down_knee],
		[0.5, {"hip": [0.01, -0.52, -0.06], "chest": [44, -6, 6], "head": [44, -6, 10]}],
		[1.0, down_knee],
	]}
	c["rog_death"] = {"length": 1.3, "chain": 1.3, "keys": [
		[0.0, guard(0, {"flip": [0]})],
		[0.14, reeled.merged({"flip": [-6]})],
		[0.45, down_knee.merged({"flip": [0], "head": [-10, 0, 10], "chest": [6, -10, 8], "hr": [-50, -60, 0.9], "br": [-60, -40], "hl": [50, -60, 0.9]}, true)],
		[0.62, {"flip": [8]}],
		[0.95, {"flip": [84], "hip": [0, -0.74, -0.06], "hipr": [6, -6, 6], "chest": [6, -8, 10], "head": [-20, 30, 12], "hr": [-100, 10, 0.95], "br": [-90, 0],
				"hl": [70, -20, 0.9], "bl": [90, 0], "fl": [0.22, 0.10, 14, 30, 0], "fr": [-0.22, -0.40, -30, 60, 0]}],
		[1.05, {"flip": [78]}],
		[1.3, {"flip": [84]}],
	]}
