extends RefCounted
## Clips del arquero, descritos por poses clave. Canales en pose_solver.gd y archer_solver.gd.
## Tras cambiar algo: tools/build_archer_anims.sh
##
## Además de lo que lleva un clip del guerrero: `draw` [desde, hasta] la mano derecha lleva la cuerda y `arrow`
## [desde, hasta] hay flecha a la vista (en la cuerda si cae dentro de `draw`, si no en la mano); `arrows` cuántas.
## `along`: el cuerpo se orienta hacia donde avanza hasta ese segundo. `air`: en vuelo manda el clip entero (true) o cede
## enseguida a la pose de vuelo (false).
##
## Todos los disparos del botón izquierdo empiezan igual hasta los 0,20 s (mano al carcaj, flecha a la cuerda), porque
## hasta entonces no se sabe si el clic es una flecha rápida o un tensado.

const Gait := preload("res://tools/anim/warrior_clips.gd")

## Perfil, relajado: el arco bajo en la izquierda y la derecha suelta.
const READY := {
	"root": [0, 0], "hip": [0, -0.07, 0], "hipr": [3, -28, 0], "chest": [6, -34, 0], "head": [4, -4, 0],
	"fl": [0.16, 0.22, 2, 0, 0], "fr": [-0.19, -0.18, -55, 0, 0],
	"hr": [-40, -60, 0.8], "hl": [30, -55, 0.85], "br": [0, 30], "bl": [8, 52], "er": [0], "el": [0], "fist": [1], "two": [0],
	"bow": [0.25, 1.00, 0.30, 1], "pull": [-0.27, 0.94, 0.10, 1],
}
## La mano entra en el carcaj, por encima del hombro derecho; el arco ya sube.
const GRAB := {
	"hip": [0.01, -0.10, -0.02], "hipr": [4, -34, 0], "chest": [7, -44, -5], "head": [6, -2, 0],
	"fl": [0.15, 0.28, -8, 0, 0], "fr": [-0.18, -0.24, -64, 0, 0],
	"bow": [0.13, 1.26, 0.50, 1], "bl": [6, 60], "pull": [-0.25, 1.68, -0.13, 1], "br": [50, 60], "er": [34], "el": [0],
}
## La flecha en la cuerda y el arco arriba.
const NOCK := {
	"hip": [0, -0.11, 0.01], "hipr": [3, -44, 0], "chest": [5, -60, 0], "head": [5, -2, 0],
	"fl": [0.14, 0.33, -18, 0, 0], "fr": [-0.17, -0.28, -72, 0, 0],
	"bow": [0.04, 1.42, 0.62, 1], "bl": [0, 78], "pull": [-0.03, 1.42, 0.40, 1], "br": [80, 15], "er": [12], "el": [0],
}
## Media tensión.
const HALF := {
	"hip": [0, -0.12, -0.03], "hipr": [2, -50, 0], "chest": [1, -70, 0], "head": [5, 0, 0],
	"fl": [0.14, 0.35, -20, 0, 0], "fr": [-0.17, -0.31, -76, 0, 0],
	"bow": [0.01, 1.49, 0.66, 1], "bl": [0, 83], "pull": [-0.08, 1.50, 0.20, 1], "br": [80, 12], "er": [24], "el": [0],
}
## Arco abierto del todo: el peso en la pierna de atrás, los hombros abiertos y el codo alto.
const FULL := {
	"hip": [-0.01, -0.13, -0.08], "hipr": [-1, -56, 0], "chest": [-4, -82, 0], "head": [6, 0, 0],
	"fl": [0.14, 0.38, -22, 0, 0], "fr": [-0.16, -0.33, -80, 0, 0],
	"bow": [-0.02, 1.52, 0.68, 1], "bl": [0, 84], "pull": [-0.10, 1.54, -0.02, 1], "br": [80, 8], "er": [36], "el": [0],
}


static func pose(base: Dictionary, changes := {}) -> Dictionary:
	var out := READY.duplicate(true)
	out.merge(base.duplicate(true), true)
	out.merge(changes, true)
	return out


static func all() -> Dictionary:
	var clips := {}
	_shooting(clips)
	_skills(clips)
	_moving(clips)
	_reactions(clips)
	var named := {}
	for id: String in clips:
		var clip: Dictionary = clips[id]
		clip["tracks"] = {}
		for row: Array in clip["keys"]:
			for channel: String in row[1]:
				if not clip["tracks"].has(channel):
					clip["tracks"][channel] = []
				clip["tracks"][channel].append([float(row[0]), row[1][channel]])
		if clip.has("after"):
			clip["after"] = "arc_" + String(clip["after"])
		named["arc_" + id] = clip
	return named


static func _shooting(c: Dictionary) -> void:
	# Quieto y de perfil: cambia el peso de pierna, otea a los dos lados, sube el arco y pasa los dedos por la cuerda.
	var light := {"hip": [0.03, -0.06, 0.02], "hipr": [2, -24, 2], "chest": [5, -30, -2]}
	var check := {"hip": [-0.02, -0.08, -0.02], "chest": [12, -44, 0], "head": [24, 10, 4], "bow": [0.15, 1.16, 0.44, 1], "bl": [14, 58], "br": [70, 20], "er": [6]}
	c["idle"] = {"length": 6.4, "loop": true, "upper": true, "keys": [
		[0.0, pose({})],
		[0.8, pose(light, {"head": [2, 10, 0], "bow": [0.26, 0.985, 0.31, 1], "bl": [8, 46], "pull": [-0.27, 0.925, 0.12, 1]})],
		[1.5, pose(light, {"head": [2, 34, 0], "hip": [0.035, -0.075, 0.02], "bow": [0.26, 0.98, 0.29, 1], "bl": [10, 48]})],
		[2.2, pose(light, {"head": [2, 36, 0]})],
		[2.7, pose({}, {"head": [3, -26, 0], "hip": [-0.02, -0.08, -0.02], "chest": [7, -38, 1]})],
		[3.4, pose({}, {"head": [3, -30, 0], "hip": [-0.03, -0.07, -0.02], "chest": [5, -39, 1], "bow": [0.24, 1.01, 0.30, 1]})],
		[4.0, pose(check, {"pull": [0.02, 1.34, 0.30, 1]})],
		[4.5, pose(check, {"pull": [0.05, 1.08, 0.24, 1]})],
		[4.7, pose(check, {"pull": [0.03, 1.10, 0.16, 1], "head": [20, 8, 2]})],
		[5.5, pose({}, {"hip": [0.01, -0.09, 0], "head": [2, 2, 0]})],
		[6.4, pose({})],
	]}

	# --- Tres flechas, tres cuerpos ---
	var start := pose(GRAB, {"pull": [-0.28, 1.46, 0.02, 1], "bow": [0.17, 1.16, 0.44, 1], "chest": [7, -38, -3]})
	# 1: seca y erguida; paso corto adelante y la mano sale recta hacia atrás.
	c["quick_1"] = {"length": 1.0, "leave": 0.36, "contact": [0.30, 0.34], "chain": 0.65, "upper": true, "draw": [0.155, 0.30], "arrow": [0.06, 0.30], "keys": [
		[0.0, start],
		[0.06, pose(GRAB)],
		[0.155, pose(NOCK)],
		[0.20, pose(HALF, {"pull": [-0.05, 1.45, 0.32, 1]})],
		[0.27, pose(FULL)],
		[0.30, pose(FULL, {"hip": [-0.01, -0.14, -0.09]})],
		[0.35, {"chest": [-8, -96, 0], "hipr": [-2, -62, 0], "hip": [0, -0.09, -0.02], "head": [5, 2, 0], "bow": [0.02, 1.50, 0.71, 1], "bl": [0, 48],
				"pull": [-0.24, 1.57, -0.32, 1], "br": [40, 40], "er": [44], "fl": [0.14, 0.44, -20, 0, 0]}],
		[0.43, {"chest": [-3, -84, 0], "hip": [0, -0.11, 0.03], "bow": [0.05, 1.40, 0.66, 1], "bl": [0, 22], "pull": [-0.36, 1.44, -0.26, 1], "br": [0, 40]}],
		[0.55, pose(GRAB, {"pull": [-0.31, 1.58, -0.14, 1], "bow": [0.10, 1.28, 0.56, 1], "bl": [2, 44], "fl": [0.14, 0.40, -14, 0, 0], "fr": [-0.18, -0.24, -66, 0, 0]})],
		[1.0, pose({})],
	]}
	# 2: abre el pie de atrás y tira de frente, arco tumbado a la izquierda y cuerda al pecho.
	var open := {"hip": [0.03, -0.17, 0.0], "hipr": [6, -22, 3], "chest": [6, -50, 9], "head": [6, -2, 6], "fl": [0.20, 0.34, 0, 0, 0], "fr": [-0.30, -0.12, -52, 0, 0],
			"bow": [0.02, 1.36, 0.67, 1], "bl": [82, 48], "pull": [-0.17, 1.38, 0.02, 1], "br": [80, -20], "er": [12]}
	c["quick_2"] = {"length": 1.0, "leave": 0.36, "contact": [0.30, 0.34], "chain": 0.65, "upper": true, "draw": [0.155, 0.30], "arrow": [0.06, 0.30], "after": "quick_1", "keys": [
		[0.0, pose(GRAB, {"pull": [-0.31, 1.58, -0.14, 1]})],
		[0.06, pose(GRAB)],
		[0.155, pose(NOCK, {"fl": [0.18, 0.34, -6, 0, 0], "fr": [-0.24, -0.19, -62, 20, 0.05], "bl": [50, 66], "bow": [0.05, 1.37, 0.62, 1], "pull": [-0.02, 1.36, 0.40, 1]})],
		[0.27, pose(open)],
		[0.30, pose(open, {"hip": [0.02, -0.18, -0.03]})],
		[0.35, {"chest": [-2, -70, 4], "hipr": [2, -38, 0], "hip": [0.02, -0.13, 0.04], "bow": [0.07, 1.34, 0.70, 1], "bl": [70, 14], "pull": [-0.42, 1.36, -0.20, 1], "br": [10, 10], "er": [24]}],
		[0.43, {"chest": [4, -56, 2], "hip": [0.02, -0.14, 0.02], "bow": [0.14, 1.24, 0.62, 1], "bl": [50, 0], "pull": [-0.46, 1.24, -0.12, 1]}],
		[0.55, pose(GRAB, {"pull": [-0.33, 1.56, -0.12, 1], "bow": [0.14, 1.22, 0.54, 1], "bl": [20, 40], "fl": [0.20, 0.34, 0, 0, 0], "fr": [-0.30, -0.12, -52, 0, 0]})],
		[1.0, pose({})],
	]}
	# 3: paso largo atrás, dos flechas, arco casi tumbado y una coz que lo echa sobre el talón.
	var deep := {"hip": [-0.02, -0.29, -0.10], "hipr": [2, -58, 0], "chest": [6, -84, -8], "head": [6, 0, -6], "fl": [0.14, 0.44, -20, 0, 0], "fr": [-0.20, -0.52, -84, 0, 0],
			"bow": [0.04, 1.16, 0.66, 1], "bl": [-84, 16], "pull": [-0.16, 1.22, -0.04, 1], "br": [80, 50], "er": [30]}
	c["quick_3"] = {"length": 1.15, "leave": 0.44, "contact": [0.38, 0.42], "chain": 0.76, "upper": true, "draw": [0.17, 0.38], "arrow": [0.06, 0.38], "arrows": 2, "after": "quick_2", "keys": [
		[0.0, pose(GRAB, {"pull": [-0.33, 1.56, -0.12, 1]})],
		[0.07, pose(GRAB)],
		[0.17, pose(NOCK, {"bl": [-60, 46], "hip": [0, -0.20, -0.04], "bow": [0.05, 1.24, 0.60, 1], "pull": [-0.04, 1.26, 0.38, 1], "fr": [-0.19, -0.40, -76, 20, 0.07]})],
		[0.33, pose(deep)],
		[0.38, pose(deep, {"hip": [-0.02, -0.31, -0.13], "chest": [3, -88, -8]})],
		[0.44, {"chest": [-16, -106, -2], "hipr": [-8, -66, 0], "hip": [-0.02, -0.17, -0.22], "head": [4, 4, 0], "bow": [0.06, 1.34, 0.64, 1], "bl": [-70, -14],
				"pull": [-0.36, 1.36, -0.50, 1], "br": [10, 40], "er": [50], "fl": [0.14, 0.42, -20, -24, 0]}],
		[0.56, {"chest": [-8, -92, 0], "hip": [-0.01, -0.22, -0.17], "bow": [0.12, 1.28, 0.62, 1], "bl": [-30, -26], "pull": [-0.44, 1.30, -0.38, 1], "fl": [0.14, 0.40, -18, 0, 0]}],
		[0.75, pose(GRAB, {"pull": [-0.33, 1.36, -0.12, 1], "bow": [0.17, 1.14, 0.50, 1], "bl": [6, 30], "fr": [-0.19, -0.40, -70, 0, 0], "hip": [0, -0.13, -0.05]})],
		[1.15, pose({})],
	]}

	# Tensado: hasta los 0,20 s es una flecha rápida; luego sigue abriendo.
	c["draw"] = {"length": 0.34, "chain": 0.20, "upper": true, "draw": [0.155, 9.0], "arrow": [0.06, 9.0], "keys": [
		[0.0, start],
		[0.06, pose(GRAB)],
		[0.155, pose(NOCK)],
		[0.20, pose(HALF, {"pull": [-0.05, 1.45, 0.32, 1]})],
		[0.34, pose(HALF)],
	]}
	# A los 0,35 s de aquí (0,55 desde que se pulsó) está abierto: coge aire, lo aguanta y el temblor va a más.
	var hold := [
		[0.0, pose(HALF, {"pull": [-0.05, 1.45, 0.32, 1]})],
		[0.16, pose(HALF, {"pull": [-0.08, 1.51, 0.14, 1], "chest": [1, -74, 0]})],
		[0.35, pose(FULL)],
		[0.50, pose(FULL, {"chest": [-7, -86, 0], "hip": [-0.01, -0.15, -0.10], "er": [40], "pull": [-0.11, 1.54, -0.04, 1]})],
	]
	for i in 20:
		var shake := 0.003 + 0.0045 * i / 20.0
		var side := 1.0 if i % 2 == 0 else -1.0
		hold.append([0.60 + 0.045 * i, pose(FULL, {"chest": [-7 + side * shake * 60.0, -86, 0], "hip": [-0.01, -0.15 - 0.001 * i, -0.10], "er": [40.0 + side * shake * 300.0],
				"pull": [-0.11, 1.54 + side * shake, -0.04, 1], "bow": [-0.02 - side * shake * 0.6, 1.52 - side * shake * 0.8, 0.68, 1]})])
	c["draw_hold"] = {"length": 1.5, "upper": true, "draw": [0.0, 9.0], "arrow": [0.0, 9.0], "after": "draw", "keys": hold}
	var tense := pose(FULL, {"chest": [-7, -86, 0], "hip": [-0.01, -0.15, -0.10], "er": [40], "pull": [-0.11, 1.54, -0.04, 1]})
	c["release"] = {"length": 0.85, "leave": 0.10, "contact": [0.04, 0.08], "chain": 0.34, "upper": true, "draw": [0.0, 0.04], "arrow": [0.0, 0.04], "after": "draw_hold", "keys": [
		[0.0, tense],
		[0.04, tense],
		[0.10, {"chest": [-9, -98, 0], "hipr": [-2, -62, 0], "hip": [0, -0.09, -0.05], "bow": [0.02, 1.51, 0.71, 1], "bl": [0, 44], "pull": [-0.26, 1.58, -0.36, 1], "br": [40, 40], "er": [46]}],
		[0.20, {"chest": [-5, -90, 0], "hip": [0, -0.11, 0.02], "bow": [0.03, 1.43, 0.68, 1], "bl": [0, 12], "pull": [-0.38, 1.44, -0.32, 1], "br": [0, 40]}],
		[0.36, pose(GRAB, {"pull": [-0.36, 1.30, -0.12, 1], "bow": [0.12, 1.24, 0.56, 1], "bl": [4, 34]})],
		[0.85, pose({})],
	]}
	# El tiro perfecto: el pecho revienta hacia fuera, la mano vuela, el pie de atrás resbala y el arco cae girando.
	c["release_perfect"] = {"length": 1.0, "leave": 0.18, "contact": [0.04, 0.08], "chain": 0.34, "upper": true, "draw": [0.0, 0.04], "arrow": [0.0, 0.04], "after": "draw_hold", "keys": [
		[0.0, tense],
		[0.04, pose(FULL, {"hip": [-0.01, -0.18, -0.11], "chest": [-6, -87, 0], "pull": [-0.11, 1.54, -0.05, 1], "er": [42]})],
		[0.09, {"chest": [-20, -110, 0], "hipr": [-9, -70, 0], "head": [0, 6, 0], "hip": [-0.02, -0.08, -0.18], "bow": [0.04, 1.57, 0.68, 1],
				"bl": [0, 16], "pull": [-0.34, 1.66, -0.50, 1], "br": [20, 55], "er": [50], "fr": [-0.17, -0.50, -84, 10, 0], "fl": [0.14, 0.38, -20, -20, 0]}],
		[0.22, {"chest": [-14, -102, 0], "hip": [-0.01, -0.14, -0.16], "bow": [0.07, 1.44, 0.68, 1], "bl": [0, -46], "pull": [-0.46, 1.52, -0.44, 1], "fl": [0.14, 0.36, -18, 0, 0]}],
		[0.40, pose(GRAB, {"bl": [4, -10], "bow": [0.14, 1.22, 0.58, 1], "pull": [-0.42, 1.18, -0.20, 1], "chest": [0, -62, 0], "hip": [0, -0.13, -0.08], "fr": [-0.18, -0.42, -74, 0, 0]})],
		[1.0, pose({})],
	]}


static func _skills(c: Dictionary) -> void:
	# --- Voltereta hacia donde se mueve, el arco recogido a lo ancho; acaba en cuclillas con la mano en el carcaj ---
	var ball := {"hip": [0, -0.50, 0], "hipr": [48, 0, 0], "chest": [96, 0, 0], "head": [128, 0, 0], "fl": [0.11, 0.10, 0, 30, 0.10], "fr": [-0.11, 0.06, 0, 30, 0.10],
			"hl": [22, -34, 0.62], "hr": [-10, -44, 0.60], "bl": [84, 4], "br": [80, 0], "bow": [0.25, 1.0, 0.30, 0], "pull": [-0.27, 0.94, 0.10, 0]}
	var crouch := pose(GRAB, {"hip": [0, -0.42, 0.02], "hipr": [18, -26, 0], "chest": [26, -36, 0], "head": [2, 0, 0], "fl": [0.17, 0.26, 0, 0, 0], "fr": [-0.18, -0.22, -44, 46, 0],
			"bow": [0.16, 0.98, 0.54, 1], "bl": [10, 52], "pull": [-0.26, 1.22, -0.04, 1]})
	# `contact`: acabada la voltereta, si sigue andando las piernas vuelven a su paso. Sale ya en el aire: el esquive se
	# mueve desde el primer cuadro y con los pies en el suelo patinaban.
	c["leap"] = {"length": 0.80, "contact": [0.33, 0.37], "chain": 0.40, "along": 0.27, "keys": [
		[0.0, pose(ball, {"hip": [0, -0.34, 0.08], "hipr": [44, 0, 0], "chest": [66, 0, 0], "head": [40, 0, 0], "fl": [0.12, 0.10, 0, 20, 0.20], "fr": [-0.12, -0.34, 0, 40, 0.20],
				"hl": [20, 6, 0.8], "hr": [-14, 0, 0.85], "flip": [0]})],
		[0.05, pose(ball, {"hip": [0, -0.36, 0.10], "hipr": [66, 0, 0], "chest": [92, 0, 0], "head": [90, 0, 0], "fl": [0.12, -0.24, 0, 60, 0.16], "fr": [-0.12, -0.50, 0, 70, 0.10],
				"hl": [16, -26, 0.85], "hr": [-10, -40, 0.85], "flip": [28]})],
		[0.12, pose(ball, {"flip": [130]})],
		[0.20, pose(ball, {"flip": [245]})],
		[0.265, pose(ball, {"hipr": [30, 0, 0], "chest": [66, 0, 0], "head": [60, 0, 0], "fl": [0.13, 0.22, 0, 0, 0.0], "fr": [-0.13, 0.06, 0, 20, 0.0], "flip": [336]})],
		[0.32, crouch.merged({"hip": [0, -0.46, 0.04], "flip": [360]}, true)],
		[0.40, crouch.merged({"pull": [-0.25, 1.36, -0.10, 1], "flip": [360]}, true)],
		[0.80, pose({}, {"flip": [360]})],
	]}

	# --- Gancho: tiro tenso desde el suelo y se planta contra el tirón; el vuelo es "jump_rise" ---
	var anchor := {"hip": [0, -0.26, -0.12], "hipr": [-4, -52, 0], "chest": [2, -78, 0], "fl": [0.14, 0.46, -20, 0, 0], "fr": [-0.18, -0.34, -80, 0, 0]}
	c["grapple"] = {"length": 0.80, "contact": [0.12, 0.16], "chain": 0.46, "air": false, "draw": [0.03, 0.12], "arrow": [0.0, 0.12], "keys": [
		[0.0, pose(NOCK, {"pull": [-0.12, 1.52, 0.20, 1], "hip": [0, -0.18, 0]})],
		[0.04, pose(NOCK, {"hip": [0, -0.22, -0.04]})],
		[0.10, pose(FULL, anchor)],
		[0.12, pose(FULL, anchor)],
		[0.18, {"chest": [-12, -92, 0], "hip": [0, -0.22, -0.18], "bow": [0.02, 1.54, 0.70, 1], "bl": [0, 40], "pull": [-0.30, 1.56, -0.36, 1], "br": [20, 50], "fl": [0.14, 0.46, -20, -18, 0]}],
		[0.29, pose(anchor, {"hip": [0, -0.34, -0.20], "chest": [-8, -46, 0], "hipr": [-10, -40, 0], "head": [4, 0, 0], "bow": [0.03, 1.46, 0.66, 1], "bl": [0, 66], "pull": [-0.08, 1.24, 0.46, 1],
				"br": [40, 30], "fl": [0.14, 0.46, -10, -14, 0]})],
		[0.46, pose(anchor, {"hip": [0, -0.24, -0.08], "chest": [8, -40, 0], "bow": [0.12, 1.24, 0.54, 1], "bl": [6, 58], "pull": [-0.22, 1.06, 0.26, 1]})],
		[0.80, pose({})],
	]}

	# --- Rebufo: dispara a sus pies y la explosión lo tira hacia atrás hecho un arco ---
	var down := {"hip": [0, -0.26, 0.02], "hipr": [18, -46, 0], "chest": [30, -66, 0], "head": [36, 0, 0], "fl": [0.16, 0.30, -20, 0, 0], "fr": [-0.18, -0.30, -76, 0, 0],
			"bow": [0.05, 0.92, 0.56, 1], "bl": [0, 34], "pull": [-0.10, 1.36, 0.12, 1], "br": [80, 0], "er": [40]}
	c["blast"] = {"length": 0.90, "contact": [0.12, 0.16], "chain": 0.42, "air": true, "draw": [0.03, 0.12], "arrow": [0.0, 0.12], "keys": [
		[0.0, pose(NOCK, {"bow": [0.06, 1.18, 0.58, 1], "bl": [0, 56], "pull": [-0.04, 1.34, 0.36, 1], "chest": [16, -58, 0], "head": [22, 0, 0]})],
		[0.10, pose(down)],
		[0.12, pose(down)],
		[0.19, {"hip": [0, 0.02, -0.20], "hipr": [-34, -34, 0], "chest": [-12, -40, 0], "head": [16, 0, 0], "fl": [0.18, 0.62, 0, -30, 0.42], "fr": [-0.16, 0.40, -20, -10, 0.26],
				"bow": [0.44, 1.46, 0.42, 1], "bl": [40, 20], "pull": [-0.52, 1.44, 0.24, 1], "br": [-50, 40], "er": [20]}],
		[0.28, {"hip": [0, -0.04, -0.16], "hipr": [-14, -36, 0], "chest": [10, -40, 0], "fl": [0.20, 0.44, 0, -16, 0.26], "fr": [-0.18, 0.00, -40, 20, 0.12],
				"bow": [0.46, 1.38, 0.32, 1], "pull": [-0.54, 1.36, 0.08, 1]}],
		[0.36, {"hip": [0, -0.38, -0.06], "hipr": [20, -36, 0], "chest": [34, -40, 0], "head": [0, 0, 0], "fl": [0.20, 0.36, 0, 0, 0], "fr": [-0.22, -0.34, -55, 20, 0],
				"bow": [0.36, 0.98, 0.42, 1], "bl": [20, 30], "pull": [-0.42, 0.74, 0.02, 1], "br": [0, 20]}],
		[0.46, {"hip": [0, -0.34, -0.04], "chest": [26, -40, 0]}],
		[0.90, pose({})],
	]}

	# --- Marca: abre el arco sin flecha y clava la vista en la presa; lo baja sin prisa ---
	var sight := {"hip": [0.01, -0.12, 0.02], "chest": [2, -80, 3], "head": [9, 0, -9], "pull": [-0.09, 1.55, 0.03, 1], "bow": [-0.01, 1.54, 0.68, 1]}
	c["mark"] = {"length": 0.90, "contact": [0.10, 0.14], "chain": 0.30, "upper": true, "draw": [0.035, 0.40], "keys": [
		[0.0, pose(NOCK, {"pull": [-0.10, 1.40, 0.28, 1], "bow": [0.10, 1.32, 0.56, 1]})],
		[0.04, pose(NOCK)],
		[0.10, pose(FULL, sight)],
		[0.36, pose(FULL, sight.merged({"hip": [0.01, -0.14, 0.03], "head": [11, 0, -11]}, true))],
		[0.52, pose(NOCK, {"bow": [0.08, 1.30, 0.58, 1], "bl": [2, 66], "pull": [-0.06, 1.24, 0.36, 1]})],
		[0.90, pose({})],
	]}

	# --- Cepo: lo saca de la cadera y lo lanza por abajo con un paso ---
	c["snare"] = {"length": 0.85, "contact": [0.18, 0.22], "chain": 0.36, "upper": true, "keys": [
		[0.0, pose({}, {"pull": [-0.32, 0.88, -0.12, 1], "hip": [-0.02, -0.14, -0.04], "chest": [16, -46, 4]})],
		[0.10, {"hip": [-0.04, -0.28, -0.12], "hipr": [12, -58, 0], "chest": [32, -72, 8], "head": [6, -4, 0], "pull": [-0.40, 0.84, -0.50, 1], "br": [0, -30],
				"bow": [0.14, 1.08, 0.52, 1], "bl": [10, 44], "fl": [0.17, 0.26, 6, 0, 0], "fr": [-0.19, -0.26, -60, 0, 0]}],
		[0.20, {"hip": [0.03, -0.24, 0.16], "hipr": [14, 14, 0], "chest": [24, 30, -6], "head": [4, -4, 0], "pull": [-0.12, 1.00, 0.72, 1], "br": [0, 40],
				"bow": [0.44, 1.02, -0.14, 1], "bl": [40, 20], "fr": [-0.16, 0.36, -8, 0, 0], "fl": [0.19, 0.04, 20, 24, 0]}],
		[0.30, {"hip": [0.02, -0.18, 0.18], "chest": [10, 38, -6], "pull": [-0.04, 1.52, 0.60, 1], "br": [20, 70], "bow": [0.46, 1.06, -0.18, 1]}],
		[0.44, {"hip": [0.01, -0.12, 0.10], "chest": [8, 6, -2], "pull": [-0.16, 1.24, 0.42, 1], "bow": [0.34, 1.02, 0.12, 1], "fr": [-0.18, 0.10, -30, 0, 0], "fl": [0.18, 0.14, 10, 0, 0]}],
		[0.85, pose({})],
	]}

	# --- Perforante: plantado, abre despacio con todo el cuerpo y el retroceso lo echa atrás ---
	var braced := {"hip": [0, -0.29, -0.08], "fl": [0.14, 0.50, -24, 0, 0], "fr": [-0.18, -0.46, -82, 0, 0]}
	c["pierce"] = {"length": 1.10, "upper": true, "contact": [0.30, 0.34], "chain": 0.58, "draw": [0.08, 0.30], "arrow": [0.0, 0.30], "keys": [
		[0.0, pose(GRAB)],
		[0.09, pose(NOCK, {"hip": [0, -0.20, 0]})],
		[0.22, pose(FULL, braced)],
		[0.30, pose(FULL, braced.merged({"chest": [-8, -90, 0], "er": [48], "hip": [0, -0.33, -0.14], "pull": [-0.11, 1.52, -0.08, 1]}, true))],
		[0.36, {"chest": [-24, -114, 0], "hipr": [-12, -70, 0], "hip": [-0.02, -0.14, -0.28], "bow": [0.02, 1.58, 0.52, 1], "bl": [0, 6],
				"pull": [-0.34, 1.62, -0.62, 1], "br": [20, 50], "head": [8, 6, 0], "fl": [0.14, 0.30, -24, -16, 0], "fr": [-0.18, -0.60, -82, 0, 0]}],
		[0.56, {"chest": [-10, -92, 0], "hip": [0, -0.22, -0.20], "bow": [0.06, 1.38, 0.56, 1], "bl": [0, -44], "pull": [-0.48, 1.36, -0.44, 1],
				"fl": [0.14, 0.30, -24, 0, 0], "fr": [-0.18, -0.60, -82, 0, 0]}],
		[1.10, pose({})],
	]}

	# --- Lluvia: arco al cielo y echado hacia atrás ---
	var sky := {"hip": [-0.02, -0.16, -0.06], "hipr": [-10, -52, 0], "chest": [-24, -74, 0], "head": [-20, 4, 0], "fl": [0.14, 0.40, -22, 0, 0], "fr": [-0.18, -0.32, -80, 0, 0],
			"bow": [0.04, 1.90, 0.30, 1], "bl": [180, 33], "pull": [-0.12, 1.40, -0.04, 1], "br": [80, -10], "er": [14]}
	c["rain"] = {"length": 1.05, "upper": true, "contact": [0.32, 0.36], "chain": 0.56, "draw": [0.08, 0.32], "arrow": [0.0, 0.32], "keys": [
		[0.0, pose(GRAB)],
		[0.09, pose(NOCK, {"hip": [0, -0.22, 0.02]})],
		[0.24, pose(sky)],
		[0.32, pose(sky, {"chest": [-32, -80, 0], "hip": [-0.02, -0.22, -0.02], "hipr": [-16, -54, 0], "head": [-28, 4, 0], "pull": [-0.14, 1.34, -0.10, 1]})],
		[0.38, {"bow": [0.05, 1.96, 0.24, 1], "bl": [180, 0], "pull": [-0.32, 1.12, -0.34, 1], "chest": [-36, -94, 0], "hip": [-0.02, -0.10, 0.02], "fr": [-0.18, -0.32, -80, 14, 0]}],
		[0.56, pose(sky, {"bl": [180, 10], "bow": [0.08, 1.80, 0.40, 1], "pull": [-0.42, 1.20, -0.28, 1], "chest": [-18, -70, 0]})],
		[1.05, pose({})],
	]}


static func _moving(c: Dictionary) -> void:
	var carry := {"hipr": [14, -8, 0], "chest": [22, -14, 0], "head": [2, 0, 0], "bow": [0.36, 0.94, 0.16, 1], "bl": [2, 14], "pull": [-0.30, 1.06, 0.10, 1], "br": [0, 40],
			"fl": [0.09, -0.02, 2, 0, 0], "fr": [-0.09, -0.02, -4, 0, 0]}
	# Carrera ligera: los brazos reman a la contra de las piernas y el arco cabecea con cada zancada.
	c["run"] = _sway(Gait._gait(0.50, 5.0, 0.32, Vector2(0, 1), 0.24, pose(carry, {"hip": [0, -0.10, 0.02]}), {"bob": 0.035, "twist": 14.0}), 0.17, 0.26, 12.0)
	# Pasos en guardia: medio de perfil, el arco delante y bajo, listo para subir.
	for way: Array in [["step_f", Vector2(0, 1)], ["step_b", Vector2(0, -1)], ["step_l", Vector2(1, 0)], ["step_r", Vector2(-1, 0)]]:
		c[way[0]] = _sway(Gait._gait(0.46, 2.6, 0.52, way[1], 0.10, pose({}, {"hip": [0.01 * way[1].x, -0.14, 0.02 * way[1].y],
				"hipr": [6 + 4 * way[1].y, -24, -4 * way[1].x], "chest": [12, -36, 0], "fl": [0.16, 0.16, 6, 0, 0], "fr": [-0.18, -0.15, -44, 0, 0],
				"bow": [0.22, 1.06, 0.36, 1], "pull": [-0.24, 1.02, 0.16, 1]})), 0.04, 0.07, 5.0)
	# Salida: la pierna de atrás estira y el arco se pega al cuerpo, por delante de la cadera.
	c["push"] = {"length": 0.20, "chain": 0.20, "upper": true, "keys": [
		[0.0, pose(carry, {"hip": [0, -0.23, 0.05], "hipr": [18, -16, 0], "chest": [28, -22, 0], "head": [-2, 0, 0], "fl": [0.10, 0.16, 4, 0, 0], "fr": [-0.13, -0.40, -14, 34, 0]})],
		[0.10, {"hip": [0, -0.18, 0.06], "fr": [-0.12, -0.50, -10, 52, 0.02], "fl": [0.09, 0.24, 2, 6, 0.08]}],
		[0.20, pose(carry, {"hip": [0, -0.12, 0.02], "fr": [-0.10, -0.28, -6, 50, 0.18], "fl": [0.09, 0.30, 2, -8, 0.0]})],
	]}
	# Frenada: clava el pie de delante, la cadera se queda atrás y vuelve a la guardia de perfil.
	c["brake"] = {"length": 0.34, "chain": 0.12, "upper": true, "keys": [
		[0.0, pose({}, {"hip": [0, -0.19, -0.13], "hipr": [-6, -34, 0], "chest": [-2, -40, 0], "head": [12, 0, 0], "fl": [0.15, 0.40, 2, -12, 0], "fr": [-0.19, -0.18, -55, 6, 0],
				"bow": [0.30, 1.16, 0.34, 1], "pull": [-0.40, 1.10, 0.02, 1]})],
		[0.10, {"hip": [0, -0.24, -0.08], "chest": [10, -36, 0], "fl": [0.16, 0.38, 2, 0, 0]}],
		[0.34, pose({})],
	]}
	# En el aire solo va cuando tira de él el gancho: estirado detrás del arco, y al final adelanta las piernas para caer.
	var towed := {"hip": [0, 0.02, 0.10], "hipr": [70, -14, 0], "chest": [72, -22, 0], "head": [14, 0, 0], "fl": [0.10, -0.52, 0, 62, 0.46], "fr": [-0.12, -0.72, -10, 70, 0.34],
			"bow": [0.05, 1.54, 0.82, 1], "bl": [10, 60], "pull": [-0.40, 1.02, -0.30, 1], "br": [-20, 10]}
	c["jump_rise"] = {"length": 0.30, "keys": [[0.0, pose(towed)], [0.30, pose(towed, {"fl": [0.10, -0.44, 0, 60, 0.50], "fr": [-0.12, -0.66, -10, 70, 0.42]})]]}
	var fall := {"hip": [0, 0.0, -0.04], "hipr": [4, -24, 0], "chest": [24, -30, 0], "head": [6, 0, 0], "fl": [0.15, 0.42, 0, -16, 0.22], "fr": [-0.17, -0.06, -40, 24, 0.22],
			"bow": [0.28, 1.36, 0.46, 1], "bl": [20, 50], "pull": [-0.44, 1.28, 0.02, 1]}
	c["jump_fall"] = {"length": 0.30, "keys": [[0.0, pose(fall)], [0.30, pose(fall, {"fl": [0.16, 0.40, 0, -14, 0.10], "fr": [-0.19, -0.14, -46, 14, 0.10]})]]}
	c["jump_land"] = {"length": 0.32, "chain": 0.18, "keys": [
		[0.0, {"root": [0, 0], "hip": [0, -0.30, 0], "hipr": [20, -30, 0], "chest": [30, -36, 0], "head": [-4, 0, 0], "fl": [0.20, 0.22, 0, 0, 0], "fr": [-0.22, -0.20, -50, 0, 0],
				"hr": [-40, -60, 0.8], "hl": [30, -55, 0.85], "br": [0, 30], "bl": [8, 40], "bow": [0.34, 0.78, 0.30, 1], "pull": [-0.36, 0.72, 0.06, 1]}],
		[0.32, pose({})],
	]}


## Balanceo de los brazos en un ciclo de andar: `arm` metros el arco, `hand` la mano libre y `dip` grados de cabeceo.
static func _sway(clip: Dictionary, arm: float, hand: float, dip: float) -> Dictionary:
	for row: Array in clip["keys"]:
		if not row[1].has("bow"):
			continue
		var phase: float = TAU * row[0] / clip["length"]
		var swing := cos(phase)  # en 0 pisa el pie izquierdo: el brazo izquierdo está atrás
		var bounce := cos(2.0 * phase - 0.9)
		var bow: Array = row[1]["bow"].duplicate()
		var pull: Array = row[1]["pull"].duplicate()
		bow[1] += arm * 0.16 * bounce
		bow[2] -= arm * swing
		pull[0] += hand * 0.25 * maxf(0.0, swing)
		pull[1] += hand * 0.30 * absf(swing)
		pull[2] += hand * swing
		row[1]["bow"] = bow
		row[1]["pull"] = pull
		row[1]["bl"] = [row[1]["bl"][0], row[1]["bl"][1] + dip * sin(phase - 0.6) + dip * 0.4 * bounce]
	return clip


static func _reactions(c: Dictionary) -> void:
	c["flinch_l"] = {"length": 0.30, "upper": true, "keys": [
		[0.0, pose({})],
		[0.07, {"chest": [-12, -58, -10], "head": [-8, -20, -6], "hip": [-0.03, -0.09, -0.05], "bow": [0.22, 1.04, 0.12, 1], "pull": [-0.32, 1.12, -0.06, 1]}],
		[0.30, pose({})],
	]}
	c["flinch_r"] = {"length": 0.30, "upper": true, "keys": [
		[0.0, pose({})],
		[0.07, {"chest": [-12, -8, 10], "head": [-8, 18, 6], "hip": [0.03, -0.09, -0.05], "bow": [0.34, 1.10, 0.16, 1], "pull": [-0.28, 1.06, 0.20, 1]}],
		[0.30, pose({})],
	]}
	var dazed := {"hip": [-0.02, -0.16, -0.10], "hipr": [-6, -30, 4], "chest": [-10, -38, 8], "head": [20, -12, 8], "fl": [0.20, 0.16, 6, -12, 0], "fr": [-0.24, -0.30, -50, 0, 0],
			"bow": [0.38, 0.92, 0.10, 1], "bl": [20, 20], "pull": [-0.38, 1.08, 0.18, 1]}
	c["stagger"] = {"length": 0.70, "keys": [
		[0.0, pose({})],
		[0.12, pose(dazed)],
		[0.34, {"chest": [8, -30, -8], "head": [22, 8, -6], "hip": [0.04, -0.18, -0.04]}],
		[0.70, pose(dazed, {"chest": [0, -34, 4]})],
	]}
	var knelt := {"hip": [0, -0.46, -0.04], "hipr": [14, -18, 0], "chest": [32, -20, 4], "head": [30, 0, 6], "fl": [0.20, 0.30, 0, 0, 0], "fr": [-0.16, -0.36, -20, 75, 0],
			"bow": [0.30, 0.56, 0.42, 1], "bl": [0, 80], "pull": [-0.22, 0.42, 0.26, 1], "br": [0, 20]}
	c["opened"] = {"length": 1.0, "keys": [
		[0.0, pose({})],
		[0.14, pose(knelt, {"chest": [40, -20, 4]})],
		[0.45, pose(knelt)],
		[0.75, {"chest": [36, -18, 2], "head": [34, 4, 2]}],
		[1.0, pose(knelt)],
	]}
	c["death"] = {"length": 1.0, "keys": [
		[0.0, pose({})],
		[0.2, {"hip": [0, -0.16, -0.16], "hipr": [-20, -30, 0], "chest": [-30, -30, 0], "head": [-24, 0, 0], "bow": [0.42, 1.20, -0.10, 1], "pull": [-0.45, 1.24, -0.14, 1]}],
		[1.0, {"hip": [0, -0.78, -0.55], "hipr": [-80, -20, 0], "chest": [-86, -20, 0], "head": [-60, 0, 0], "fl": [0.20, 0.20, 10, -40, 0], "fr": [-0.22, 0.02, -30, -30, 0],
				"bow": [0.55, 0.14, -0.60, 1], "bl": [90, 0], "pull": [-0.55, 0.14, -0.62, 1], "br": [-90, 0]}],
	]}
