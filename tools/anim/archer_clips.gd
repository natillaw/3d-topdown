extends RefCounted
## Clips del arquero, descritos por poses clave. Canales en pose_solver.gd y archer_solver.gd.
## Tras cambiar algo: tools/build_archer_anims.sh
##
## Además de lo que lleva un clip del guerrero: `draw` [desde, hasta] la mano derecha lleva la cuerda y `arrow`
## [desde, hasta] hay flecha a la vista (en la cuerda si cae dentro de `draw`, si no en la mano).

const Gait := preload("res://tools/anim/warrior_clips.gd")

## Perfil, relajado: el arco bajo en la izquierda y la derecha suelta.
const READY := {
	"root": [0, 0], "hip": [0, -0.07, 0], "hipr": [3, -28, 0], "chest": [6, -34, 0], "head": [4, -4, 0],
	"fl": [0.16, 0.22, 2, 0, 0], "fr": [-0.19, -0.18, -55, 0, 0],
	"hr": [-40, -60, 0.8], "hl": [30, -55, 0.85], "br": [0, 30], "bl": [8, 52], "er": [0], "el": [0], "fist": [0.5], "two": [0],
	"bow": [0.25, 1.00, 0.30, 1], "pull": [-0.27, 0.94, 0.10, 1],
}
## La mano coge la cuerda con la flecha puesta y el arco sube.
const NOCK := {
	"hip": [0, -0.09, 0], "hipr": [2, -45, 0], "chest": [3, -62, 0], "head": [4, -2, 0],
	"fl": [0.14, 0.32, -18, 0, 0], "fr": [-0.17, -0.27, -72, 0, 0],
	"bow": [0.04, 1.40, 0.62, 1], "bl": [0, 76], "pull": [-0.04, 1.40, 0.38, 1], "br": [80, 15], "er": [10], "el": [0],
}
## Media tensión.
const HALF := {
	"hip": [0, -0.10, 0], "hipr": [2, -50, 0], "chest": [1, -70, 0], "head": [4, 0, 0],
	"fl": [0.14, 0.34, -20, 0, 0], "fr": [-0.17, -0.30, -76, 0, 0],
	"bow": [0.01, 1.48, 0.66, 1], "bl": [0, 82], "pull": [-0.09, 1.50, 0.18, 1], "br": [80, 12], "er": [22], "el": [0],
}
## Arco abierto del todo: cuerda a la mejilla, codo alto y hombros abiertos.
const FULL := {
	"hip": [0, -0.11, 0], "hipr": [1, -54, 0], "chest": [-2, -80, 0], "head": [5, 0, 0],
	"fl": [0.14, 0.36, -22, 0, 0], "fr": [-0.16, -0.32, -80, 0, 0],
	"bow": [-0.02, 1.52, 0.68, 1], "bl": [0, 84], "pull": [-0.10, 1.54, -0.02, 1], "br": [80, 8], "er": [34], "el": [0],
}
## Suelta: la mano sale hacia atrás y el arco cabecea.
const LOOSE := {
	"chest": [-5, -88, 0], "bow": [0.0, 1.49, 0.68, 1], "bl": [0, 58], "pull": [-0.17, 1.55, -0.26, 1], "br": [50, 40], "er": [40],
}
## Sacando la siguiente flecha del carcaj, por encima del hombro derecho.
const QUIVER := {
	"hip": [0, -0.08, 0], "hipr": [3, -40, 0], "chest": [6, -55, 0], "head": [6, -2, 0],
	"bow": [0.12, 1.24, 0.52, 1], "bl": [4, 70], "pull": [-0.24, 1.66, -0.14, 1], "br": [-20, 60], "er": [30], "el": [0],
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
	# Quieto: respira, mece el arco y de vez en cuando mira a un lado.
	c["idle"] = {"length": 2.6, "loop": true, "upper": true, "keys": [
		[0.0, pose({})],
		[0.7, {"hip": [0.006, -0.085, 0], "chest": [8, -35, 0], "bow": [0.255, 0.985, 0.31, 1], "pull": [-0.27, 0.925, 0.11, 1]}],
		[1.4, {"head": [4, 22, 0], "bow": [0.25, 1.00, 0.30, 1]}],
		[2.0, {"head": [4, 18, 0], "chest": [7, -33, 0]}],
		[2.6, pose({})],
	]}
	# Disparo rápido: la flecha sale a los 0,20 s y la mano ya va a por la siguiente.
	c["quick_1"] = {"length": 0.66, "contact": [0.20, 0.24], "chain": 0.34, "upper": true, "draw": [0.07, 0.20], "arrow": [0.04, 0.20], "keys": [
		[0.0, pose({})],
		[0.07, pose(NOCK)],
		[0.17, pose(FULL, {"chest": [0, -76, 0]})],
		[0.20, pose(FULL, {"chest": [0, -76, 0]})],
		[0.25, LOOSE],
		[0.34, pose(QUIVER)],
		[0.66, pose({})],
	]}
	c["quick_2"] = {"length": 0.66, "contact": [0.20, 0.24], "chain": 0.34, "upper": true, "draw": [0.08, 0.20], "arrow": [0.0, 0.20], "after": "quick_1", "keys": [
		[0.0, pose(QUIVER)],
		[0.08, pose(NOCK)],
		[0.17, pose(FULL, {"chest": [0, -76, 0]})],
		[0.20, pose(FULL, {"chest": [0, -76, 0]})],
		[0.25, LOOSE],
		[0.34, pose(QUIVER)],
		[0.66, pose({})],
	]}
	# La tercera: dos flechas a la vez, el arco tumbado y más cuerpo.
	c["quick_3"] = {"length": 0.76, "contact": [0.22, 0.26], "chain": 0.40, "upper": true, "draw": [0.09, 0.22], "arrow": [0.0, 0.22], "after": "quick_2", "keys": [
		[0.0, pose(QUIVER)],
		[0.09, pose(NOCK, {"bl": [-10, 50], "hip": [0, -0.13, 0]})],
		[0.19, pose(FULL, {"bl": [-20, 46], "hip": [0, -0.17, 0], "chest": [4, -82, -6], "er": [44]})],
		[0.22, pose(FULL, {"bl": [-20, 46], "hip": [0, -0.17, 0], "chest": [4, -82, -6], "er": [44]})],
		[0.28, {"chest": [-8, -94, 0], "pull": [-0.24, 1.58, -0.28, 1], "bl": [-10, 30], "bow": [0.02, 1.46, 0.68, 1], "br": [40, 45]}],
		[0.40, pose(QUIVER)],
		[0.76, pose({})],
	]}
	# Tensado: los primeros 0,2 s son los mismos que un disparo rápido (soltar ahí lo es).
	c["draw"] = {"length": 0.34, "chain": 0.20, "upper": true, "draw": [0.07, 9.0], "arrow": [0.04, 9.0], "keys": [
		[0.0, pose({})],
		[0.07, pose(NOCK)],
		[0.20, pose(HALF)],
		[0.34, pose(HALF, {"pull": [-0.10, 1.52, 0.10, 1]})],
	]}
	# Sigue abriendo hasta el punto (a los 0,35 s de aquí, 0,55 desde que se pulsó) y aguanta temblando.
	c["draw_hold"] = {"length": 1.5, "upper": true, "draw": [0.0, 9.0], "arrow": [0.0, 9.0], "after": "draw", "keys": [
		[0.0, pose(HALF)],
		[0.20, pose(FULL, {"pull": [-0.10, 1.53, 0.04, 1], "chest": [0, -76, 0]})],
		[0.35, pose(FULL)],
		[0.45, pose(FULL, {"chest": [-3, -82, 0], "hip": [0, -0.13, 0]})],
		[0.55, pose(FULL)],
		[0.66, pose(FULL, {"pull": [-0.095, 1.545, -0.02, 1], "bow": [-0.016, 1.515, 0.68, 1]})],
		[0.78, pose(FULL)],
		[0.90, pose(FULL, {"pull": [-0.10, 1.532, -0.015, 1], "bow": [-0.026, 1.525, 0.68, 1]})],
		[1.02, pose(FULL)],
		[1.14, pose(FULL, {"pull": [-0.092, 1.547, -0.02, 1], "bow": [-0.012, 1.51, 0.68, 1]})],
		[1.26, pose(FULL)],
		[1.5, pose(FULL, {"hip": [0, -0.14, 0]})],
	]}
	c["release"] = {"length": 0.70, "contact": [0.04, 0.08], "chain": 0.34, "upper": true, "draw": [0.0, 0.04], "arrow": [0.0, 0.04], "after": "draw_hold", "keys": [
		[0.0, pose(FULL)],
		[0.04, pose(FULL)],
		[0.10, LOOSE],
		[0.22, {"chest": [-3, -84, 0], "bow": [0.02, 1.44, 0.66, 1], "bl": [0, 30], "pull": [-0.20, 1.53, -0.24, 1]}],
		[0.36, pose(QUIVER)],
		[0.70, pose({})],
	]}
	# El tiro perfecto: el pecho revienta hacia fuera, la mano vuela y el arco gira hasta apuntar al suelo.
	c["release_perfect"] = {"length": 0.82, "contact": [0.04, 0.08], "chain": 0.34, "upper": true, "draw": [0.0, 0.04], "arrow": [0.0, 0.04], "after": "draw_hold", "keys": [
		[0.0, pose(FULL)],
		[0.04, pose(FULL, {"hip": [0, -0.15, 0]})],
		[0.09, {"chest": [-14, -100, 0], "hipr": [-4, -62, 0], "head": [2, 4, 0], "hip": [-0.01, -0.07, -0.08], "bow": [0.03, 1.56, 0.68, 1],
				"bl": [0, 24], "pull": [-0.30, 1.62, -0.38, 1], "br": [20, 55], "er": [48], "fr": [-0.17, -0.42, -82, 20, 0]}],
		[0.24, {"chest": [-11, -96, 0], "bow": [0.05, 1.46, 0.66, 1], "bl": [0, -34], "pull": [-0.34, 1.54, -0.34, 1]}],
		[0.40, pose(QUIVER, {"bl": [0, 20]})],
		[0.82, pose({})],
	]}


static func _skills(c: Dictionary) -> void:
	# --- Salto con disparo: brinco girando sobre sí mismo, sirve hacia cualquier lado ---
	var keys := [[0.0, pose({}, {"bow": [0.25, 1.0, 0.30, 0], "pull": [-0.27, 0.94, 0.10, 0]})],
			[0.05, {"hip": [0, -0.30, 0], "hipr": [26, -28, 0], "chest": [34, -34, 0], "hl": [50, -36, 0.7], "hr": [-52, -40, 0.7], "bl": [30, 20]}]]
	for i in range(1, 5):
		var yaw := -90.0 * i
		var spin := Basis(Vector3.UP, deg_to_rad(yaw))
		var left: Vector3 = spin * Vector3(0.14, 0, 0.14)
		var right: Vector3 = spin * Vector3(-0.14, 0, -0.14)
		var up: float = [0.30, 0.42, 0.36, 0.14][i - 1]
		keys.append([0.05 + 0.065 * i, {"hip": [0, -0.20 + up * 0.55, 0], "hipr": [20, yaw - 28, 0], "chest": [26, yaw - 34, 0], "head": [8, yaw - 4, 0],
				"fl": [left.x, left.z, yaw, 30, up], "fr": [right.x, right.z, yaw - 40, 40, up * 0.8]}])
	keys.append([0.37, {"hip": [0, -0.28, 0], "hipr": [18, -388, 0], "chest": [20, -394, 0], "head": [4, -364, 0],
			"fl": [0.16, 0.22, -358, 0, 0], "fr": [-0.19, -0.18, -415, 0, 0], "hl": [50, -40, 0.75], "hr": [-50, -40, 0.75]}])
	keys.append([0.52, pose({}, {"hipr": [3, -388, 0], "chest": [6, -394, 0], "head": [4, -364, 0], "fl": [0.16, 0.22, -358, 0, 0],
			"fr": [-0.19, -0.18, -415, 0, 0], "bow": [0.25, 1.0, 0.30, 0], "pull": [-0.27, 0.94, 0.10, 0]})])
	c["leap"] = {"length": 0.52, "chain": 0.38, "keys": keys}

	# --- Gancho: tiro tenso y el cuerpo sale detrás de la flecha ---
	var fly := {"hip": [0, 0.06, 0.06], "hipr": [30, -20, 0], "chest": [38, -30, 0], "head": [-14, 0, 0], "fl": [0.12, -0.20, 0, 55, 0.32],
			"fr": [-0.14, -0.50, -20, 65, 0.46], "bow": [0.10, 1.52, 0.66, 1], "bl": [20, 70], "pull": [-0.34, 1.05, -0.28, 1], "br": [-20, 30]}
	c["grapple"] = {"length": 0.72, "contact": [0.12, 0.16], "chain": 0.46, "draw": [0.04, 0.12], "arrow": [0.0, 0.12], "keys": [
		[0.0, pose(QUIVER)],
		[0.05, pose(NOCK, {"hip": [0, -0.18, 0]})],
		[0.11, pose(FULL, {"hip": [0, -0.20, 0]})],
		[0.13, pose(FULL, {"hip": [0, -0.20, 0]})],
		[0.22, pose(fly)],
		[0.44, pose(fly, {"fl": [0.12, -0.10, 0, 45, 0.24], "fr": [-0.14, -0.40, -20, 60, 0.36]})],
		[0.56, {"hip": [0, -0.28, 0], "hipr": [14, -30, 0], "chest": [20, -38, 0], "head": [2, 0, 0], "fl": [0.18, 0.20, 0, 0, 0], "fr": [-0.20, -0.20, -55, 10, 0]}],
		[0.72, pose({})],
	]}

	# --- Rebufo: dispara a sus pies y sale despedido hacia atrás ---
	var down := {"hip": [0, -0.20, 0], "hipr": [14, -48, 0], "chest": [24, -68, 0], "head": [26, 0, 0], "fl": [0.14, 0.30, -20, 0, 0], "fr": [-0.18, -0.28, -76, 0, 0],
			"bow": [0.04, 0.92, 0.62, 1], "bl": [0, 40], "pull": [-0.10, 1.30, 0.14, 1], "br": [80, 0], "er": [30]}
	c["blast"] = {"length": 0.76, "contact": [0.12, 0.16], "chain": 0.42, "draw": [0.04, 0.12], "arrow": [0.0, 0.12], "keys": [
		[0.0, pose(QUIVER)],
		[0.11, pose(down)],
		[0.13, pose(down)],
		[0.22, {"hip": [0, 0.04, -0.14], "hipr": [-10, -40, 0], "chest": [-22, -52, 0], "head": [14, 0, 0], "fl": [0.20, 0.34, 0, -20, 0.34], "fr": [-0.16, 0.02, -50, 40, 0.26],
				"bow": [0.34, 1.50, 0.26, 1], "bl": [30, 30], "pull": [-0.42, 1.46, -0.06, 1], "br": [-40, 40]}],
		[0.36, {"hip": [0, -0.02, -0.08], "fl": [0.20, 0.18, 0, 0, 0.14], "fr": [-0.20, -0.34, -50, 20, 0.08]}],
		[0.46, {"hip": [0, -0.32, -0.02], "hipr": [16, -36, 0], "chest": [26, -40, 0], "fl": [0.18, 0.22, 0, 0, 0], "fr": [-0.22, -0.30, -55, 0, 0],
				"bow": [0.30, 0.90, 0.34, 1], "pull": [-0.32, 0.86, 0.04, 1]}],
		[0.76, pose({})],
	]}

	# --- Marca: señala a la presa con dos dedos ---
	var point := {"hip": [0, -0.11, 0.04], "hipr": [6, 6, 0], "chest": [8, 20, 0], "head": [6, -2, 0], "fl": [0.20, -0.02, 20, 0, 0], "fr": [-0.14, 0.30, -10, 0, 0],
			"bow": [0.34, 0.98, 0.04, 1], "bl": [20, 40], "pull": [-0.12, 1.46, 0.62, 1], "br": [-70, 20], "er": [0]}
	c["mark"] = {"length": 0.62, "contact": [0.10, 0.14], "chain": 0.30, "upper": true, "keys": [
		[0.0, pose({})],
		[0.05, {"pull": [-0.20, 1.55, 0.02, 1], "chest": [2, -44, 0]}],
		[0.11, pose(point)],
		[0.30, pose(point, {"pull": [-0.12, 1.48, 0.60, 1]})],
		[0.62, pose({})],
	]}

	# --- Cepo: lo lanza por abajo ---
	c["snare"] = {"length": 0.68, "contact": [0.18, 0.22], "chain": 0.36, "upper": true, "keys": [
		[0.0, pose({})],
		[0.11, {"hip": [-0.03, -0.24, -0.08], "hipr": [14, -48, 0], "chest": [30, -58, 6], "head": [10, -4, 0], "pull": [-0.38, 0.82, -0.36, 1], "br": [0, -20],
				"bow": [0.20, 1.02, 0.44, 1]}],
		[0.20, {"hip": [0.02, -0.20, 0.12], "hipr": [12, 8, 0], "chest": [20, 26, -4], "head": [8, -4, 0], "pull": [-0.14, 1.04, 0.60, 1], "br": [0, 40],
				"bow": [0.34, 1.04, -0.02, 1], "fr": [-0.14, 0.26, -10, 0, 0], "fl": [0.20, -0.04, 20, 14, 0]}],
		[0.32, {"pull": [-0.06, 1.44, 0.52, 1], "chest": [8, 30, -4], "br": [20, 60]}],
		[0.68, pose({})],
	]}

	# --- Perforante: plantado, abre despacio con todo el cuerpo y el retroceso lo echa atrás ---
	var braced := {"hip": [0, -0.24, 0], "fl": [0.14, 0.46, -24, 0, 0], "fr": [-0.18, -0.42, -82, 0, 0]}
	c["pierce"] = {"length": 0.94, "contact": [0.30, 0.34], "chain": 0.58, "draw": [0.08, 0.30], "arrow": [0.0, 0.30], "keys": [
		[0.0, pose(QUIVER)],
		[0.09, pose(NOCK, {"hip": [0, -0.20, 0]})],
		[0.22, pose(FULL, braced)],
		[0.30, pose(FULL, braced.merged({"chest": [-4, -86, 0], "er": [46], "hip": [0, -0.27, 0]}, true))],
		[0.37, {"chest": [-18, -104, 0], "hipr": [-8, -64, 0], "hip": [-0.02, -0.14, -0.24], "bow": [0.02, 1.58, 0.52, 1], "bl": [0, 20],
				"pull": [-0.32, 1.60, -0.50, 1], "br": [20, 50], "head": [8, 6, 0], "fl": [0.14, 0.30, -24, -16, 0], "fr": [-0.18, -0.60, -82, 0, 0]}],
		[0.56, {"chest": [-10, -92, 0], "hip": [0, -0.22, -0.20], "bow": [0.06, 1.38, 0.56, 1], "bl": [0, -20], "pull": [-0.36, 1.40, -0.36, 1],
				"fl": [0.14, 0.30, -24, 0, 0], "fr": [-0.18, -0.60, -82, 0, 0]}],
		[0.94, pose({})],
	]}

	# --- Lluvia: arco al cielo y echado hacia atrás ---
	var sky := {"hip": [-0.02, -0.16, -0.06], "hipr": [-10, -52, 0], "chest": [-24, -74, 0], "head": [-20, 4, 0], "fl": [0.14, 0.40, -22, 0, 0], "fr": [-0.18, -0.32, -80, 0, 0],
			"bow": [0.02, 1.86, 0.48, 1], "bl": [180, 52], "pull": [-0.12, 1.50, -0.08, 1], "br": [80, -10], "er": [20]}
	c["rain"] = {"length": 0.90, "contact": [0.32, 0.36], "chain": 0.56, "draw": [0.08, 0.32], "arrow": [0.0, 0.32], "keys": [
		[0.0, pose(QUIVER)],
		[0.09, pose(NOCK)],
		[0.24, pose(sky)],
		[0.32, pose(sky, {"chest": [-28, -78, 0], "pull": [-0.13, 1.48, -0.12, 1]})],
		[0.39, {"bow": [0.04, 1.90, 0.42, 1], "bl": [180, 20], "pull": [-0.26, 1.42, -0.32, 1], "chest": [-32, -88, 0]}],
		[0.56, pose(sky, {"bl": [180, 10], "pull": [-0.28, 1.36, -0.28, 1]})],
		[0.90, pose({})],
	]}


static func _moving(c: Dictionary) -> void:
	var carry := {"hipr": [12, -6, 0], "chest": [16, -14, 0], "head": [2, 0, 0], "bow": [0.30, 1.02, 0.28, 1], "bl": [6, 24], "pull": [-0.30, 1.04, 0.10, 1]}
	c["run"] = {"length": 0.50, "loop": true, "speed": 5.0, "keys": [
		[0.0, pose(carry, {"hip": [0, -0.12, 0], "fl": [0.09, 0.36, 0, -10, 0], "fr": [-0.09, -0.40, -6, 50, 0.06],
				"chest": [16, -22, 0], "pull": [-0.30, 1.04, -0.14, 1], "bow": [0.28, 1.02, 0.36, 1]})],
		[0.125, {"hip": [0.01, -0.09, 0], "fl": [0.09, 0.0, 0, 0, 0.001], "fr": [-0.10, -0.08, -4, 60, 0.30], "chest": [16, -14, 0]}],
		[0.25, {"hip": [0, -0.12, 0], "fr": [-0.09, 0.36, 0, -10, 0], "fl": [0.09, -0.40, 6, 50, 0.06], "chest": [16, -4, 0],
				"pull": [-0.24, 1.14, 0.34, 1], "bow": [0.32, 1.00, 0.10, 1]}],
		[0.375, {"hip": [-0.01, -0.09, 0], "fr": [-0.09, 0.0, 0, 0, 0.001], "fl": [0.10, -0.08, 4, 60, 0.30], "chest": [16, -14, 0]}],
		[0.50, pose(carry, {"hip": [0, -0.12, 0], "fl": [0.09, 0.36, 0, -10, 0], "fr": [-0.09, -0.40, -6, 50, 0.06],
				"chest": [16, -22, 0], "pull": [-0.30, 1.04, -0.14, 1], "bow": [0.28, 1.02, 0.36, 1]})],
	]}
	c["walk_back"] = {"length": 0.56, "loop": true, "speed": 3.0, "upper": true, "keys": [
		[0.0, pose(carry, {"hipr": [0, -20, 0], "chest": [4, -30, 0], "fl": [0.12, -0.24, 0, 20, 0], "fr": [-0.14, 0.24, -30, -10, 0]})],
		[0.14, {"fl": [0.12, 0.0, 0, 0, 0.14], "fr": [-0.14, 0.0, -30, 0, 0.001]}],
		[0.28, {"fl": [0.12, 0.24, 0, -10, 0], "fr": [-0.14, -0.24, -30, 20, 0]}],
		[0.42, {"fr": [-0.14, 0.0, -30, 0, 0.14], "fl": [0.12, 0.0, 0, 0, 0.001]}],
		[0.56, pose(carry, {"hipr": [0, -20, 0], "chest": [4, -30, 0], "fl": [0.12, -0.24, 0, 20, 0], "fr": [-0.14, 0.24, -30, -10, 0]})],
	]}
	c["walk_side"] = {"length": 0.56, "loop": true, "speed": 3.0, "upper": true, "keys": [
		[0.0, pose({}, {"fl": [0.30, 0.10, 10, 0, 0], "fr": [-0.10, -0.08, -40, 0, 0]})],
		[0.14, {"fr": [-0.02, -0.08, -40, 20, 0.12], "hip": [0.03, -0.06, 0]}],
		[0.28, {"fl": [0.16, 0.10, 10, 0, 0], "fr": [0.0, -0.08, -40, 0, 0], "hip": [0, -0.09, 0]}],
		[0.42, {"fl": [0.30, 0.10, 10, 0, 0.12], "hip": [-0.02, -0.06, 0]}],
		[0.56, pose({}, {"fl": [0.30, 0.10, 10, 0, 0], "fr": [-0.10, -0.08, -40, 0, 0]})],
	]}
	# Pasos en guardia: medio de perfil, el arco delante y bajo, listo para subir.
	for way: Array in [["step_f", Vector2(0, 1)], ["step_b", Vector2(0, -1)], ["step_l", Vector2(1, 0)], ["step_r", Vector2(-1, 0)]]:
		c[way[0]] = Gait._gait(0.46, 2.6, 0.52, way[1], 0.10, pose({}, {"hip": [0.01 * way[1].x, -0.14, 0.02 * way[1].y],
				"hipr": [6 + 4 * way[1].y, -24, -4 * way[1].x], "chest": [12, -36, 0], "fl": [0.16, 0.16, 6, 0, 0], "fr": [-0.18, -0.15, -44, 0, 0],
				"bow": [0.22, 1.06, 0.36, 1], "pull": [-0.24, 1.02, 0.16, 1]}))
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
	c["jump_start"] = {"length": 0.10, "chain": 0.10, "keys": [
		[0.0, pose({})],
		[0.10, {"hip": [0, -0.28, 0], "hipr": [18, -28, 0], "chest": [26, -34, 0], "bow": [0.34, 0.80, 0.22, 1], "pull": [-0.36, 0.80, -0.06, 1]}],
	]}
	var rise := {"hip": [0, 0.04, 0], "hipr": [6, -26, 0], "chest": [0, -32, 0], "fl": [0.14, 0.16, 0, 20, 0.34], "fr": [-0.16, -0.14, -45, 45, 0.20],
			"bow": [0.36, 1.34, 0.30, 1], "bl": [20, 50], "pull": [-0.40, 1.30, 0.02, 1]}
	c["jump_rise"] = {"length": 0.30, "keys": [[0.0, pose(rise)], [0.30, pose(rise, {"fl": [0.14, 0.18, 0, 10, 0.40], "fr": [-0.16, -0.18, -45, 45, 0.30]})]]}
	var fall := {"hip": [0, 0.0, 0], "hipr": [8, -26, 0], "chest": [10, -32, 0], "fl": [0.17, 0.24, 0, -8, 0.14], "fr": [-0.19, -0.20, -50, 10, 0.10],
			"bow": [0.40, 1.24, 0.26, 1], "bl": [20, 50], "pull": [-0.46, 1.26, 0.02, 1]}
	c["jump_fall"] = {"length": 0.30, "keys": [[0.0, pose(fall)], [0.30, pose(fall, {"fl": [0.18, 0.26, 0, -14, 0.07], "fr": [-0.20, -0.22, -50, 0, 0.05]})]]}
	c["jump_land"] = {"length": 0.32, "chain": 0.18, "keys": [
		[0.0, {"root": [0, 0], "hip": [0, -0.30, 0], "hipr": [20, -30, 0], "chest": [30, -36, 0], "head": [-4, 0, 0], "fl": [0.20, 0.22, 0, 0, 0], "fr": [-0.22, -0.20, -50, 0, 0],
				"hr": [-40, -60, 0.8], "hl": [30, -55, 0.85], "br": [0, 30], "bl": [8, 40], "bow": [0.34, 0.78, 0.30, 1], "pull": [-0.36, 0.72, 0.06, 1]}],
		[0.32, pose({})],
	]}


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
