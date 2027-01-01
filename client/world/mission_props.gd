extends RefCounted
## Lo que las misiones de un piso ponen en el mundo (solo dibujo): los objetos de cada `look`, la gente de cada `who`,
## el cono de quien vigila, la postura de sigilo y la aguja de la brújula. client/floor.gd y forest_scenery.gd lo usan.

const Kit := preload("res://client/world/world_kit.gd")
const City := preload("res://client/city.gd")
const PX := 1.0 / 40.0
## Quién es cada maestro en la ciudad (game/world/layouts.gd).
const MASTERS := {"brann": "blacksmith", "lena": "tailor", "tomas": "carpenter", "mira": "alchemist"}
## El cono de quien vigila: medio ángulo y el radio (m) en el que te notan por donde sea (game/sim/enemy_sim.gd).
const WATCH_HALF := deg_to_rad(55.0)
const WATCH_CLOSE := 1.2

## Lo pequeño se agranda para que se reconozca a tamaño de juego.
const SIZES := {"waterskin": 1.9, "whistle": 1.7, "pouch": 1.7, "compass": 1.25, "note": 1.15, "letter": 1.2, "keys": 1.15, "herbs": 1.15}
static var _meshes := {}  # "cone" / "close" -> malla compartida
static var _flat: StandardMaterial3D


static func _c(role: String) -> Color:
	return ArtKit.PALETTE[role]


# ── Objetos ──────────────────────────────────────────────────────────────

## Dibuja `look` en `kit`, con el origen en el suelo. `variant` distingue los mojones. `used`: cómo queda después de
## usarlo. Devuelve false si después no queda nada (se ha recogido).
static func prop(kit: Kit, look: String, variant: String, used: bool) -> bool:
	kit.xf = kit.xf.scaled_local(Vector3.ONE * float(SIZES.get(look, 1.0)))
	kit.rng.seed = hash(look + variant)  # dos iguales salen idénticos: los tres sitios de una búsqueda no se distinguen
	var wood := _c("wood")
	var pale := _c("wall")
	var leather := _c("leather")
	var iron := _c("metal_dark")
	var gold := _c("gold")
	var stone := _c("stone")
	var dirt := _c("dirt")
	var red := _c("foliage_red")
	var ink := _c("pupil")
	var canvas := Color("b9834a")  # la lona de las tiendas del campamento
	var lying := Basis(Vector3.BACK, PI / 2)
	match look:
		"cart":  # carreta volcada
			if used:
				return false
			kit.box(Vector3(0, 0.3, 0), Vector3(0.9, 0.1, 0.6), pale.lerp(wood, 0.55), Basis(Vector3.BACK, 0.5))
			for x: float in [-0.3, 0.35]:
				kit.cyl(Vector3(x, 0.22, 0.36), 0.24, 0.24, 0.07, wood, 10, Kit.Kind.PLAIN, Basis(Vector3.RIGHT, PI / 2))
			kit.box(Vector3(0.5, 0.08, -0.2), Vector3(0.8, 0.07, 0.07), wood, Basis(Vector3.UP, 0.6))
		"cloth":  # jirón de tela enganchado
			if used:
				return false
			kit.cyl(Vector3.ZERO, 0.05, 0.03, 0.75, wood, 6)
			kit.leaf([Vector3(0, 0.74, 0), Vector3(0.36, 0.64, -0.24), Vector3(0.25, 0.36, -0.16), Vector3(0.02, 0.48, 0)], Vector3(0.6, 0.2, 1), red, Kit.Kind.PLAIN)
		"embers":
			for i in 8:
				kit.ball(Vector3(cos(i * 0.8) * 0.3, 0.05, sin(i * 0.8) * 0.3), Vector3(0.09, 0.06, 0.09), stone.darkened(0.25), 0.2)
			for i in 5:
				var at := Vector3(cos(i * 1.4) * 0.12, 0.04, sin(i * 1.4) * 0.12)
				kit.ball(at, Vector3(0.08, 0.05, 0.08), iron if used else Color("ff9a2b"), 0.1, 0, 0 if used else Kit.Kind.GLOW)
		"cage", "cage_open":
			var open := used or look == "cage_open"
			kit.cyl(Vector3(0, 0, 0), 0.58, 0.58, 0.07, pale.lerp(wood, 0.5), 8)
			for i in 10:
				var a := TAU * i / 10.0
				if open and (i == 1 or i == 2):  # el hueco de la puerta mira a la cámara
					continue
				kit.cyl(Vector3(cos(a) * 0.5, 0, sin(a) * 0.5), 0.036, 0.036, 1.3, wood, 5)
			kit.cyl(Vector3(0, 1.3, 0), 0.58, 0.48, 0.1, pale.lerp(wood, 0.5), 8)
			if open:  # la puerta, caída hacia fuera, y la cuerda cortada
				var out := Vector3(0.68, 0.05, 0.62)
				for i in 4:
					kit.box(out + Vector3(i * 0.09 - 0.14, 0, -i * 0.09 + 0.14), Vector3(0.05, 0.05, 0.8), wood, Basis(Vector3.UP, PI / 4))
				kit.box(out, Vector3(0.5, 0.06, 0.06), pale.lerp(wood, 0.5), Basis(Vector3.UP, PI / 4))
				_coil(kit, Vector3(0.1, 0.07, 0.72), 0.14, pale.lerp(dirt, 0.5))
			else:
				kit.box(Vector3(0.37, 0.75, 0.37), Vector3(0.12, 0.16, 0.08), iron, Basis(Vector3.UP, PI / 4), Kit.Kind.METAL)
		"tools":
			if used:
				return false
			_box(kit, Vector3(0, 0.2, 0), 0.4)
			kit.cyl(Vector3(0.18, 0.3, 0.1), 0.03, 0.03, 0.55, wood, 6, Kit.Kind.PLAIN, Basis(Vector3.BACK, -0.6))
			kit.box(Vector3(0.47, 0.74, 0.1), Vector3(0.22, 0.13, 0.13), iron, Basis(Vector3.BACK, -0.6), Kit.Kind.METAL)
		"planks":
			if used:
				return false
			for i in 4:
				kit.box(Vector3(0, 0.05 + i * 0.08, 0), Vector3(1.0, 0.07, 0.2), pale.lerp(wood, 0.4 + i * 0.12), Basis(Vector3.UP, i * 0.25 - 0.3))
		"stash":  # bulto tapado con una lona y atado
			if used:
				kit.leaf([Vector3(-0.42, 0.02, -0.2), Vector3(0.1, 0.03, -0.4), Vector3(0.44, 0.02, 0.05), Vector3(0.05, 0.03, 0.4), Vector3(-0.36, 0.02, 0.24)], Vector3.UP, canvas, Kit.Kind.PLAIN)
				_coil(kit, Vector3(0.25, 0.05, 0.28), 0.12, pale)
				_box(kit, Vector3(-0.08, 0.13, -0.05), 0.22)
			else:
				var cover := pale.lerp(canvas, 0.35)
				kit.cyl(Vector3.ZERO, 0.5, 0.36, 0.14, cover.darkened(0.08), 9)
				kit.ball(Vector3(0.02, 0.2, 0), Vector3(0.38, 0.28, 0.32), cover, 0.08, 2, 0, -0.14)
				kit.ball(Vector3(-0.12, 0.38, -0.08), Vector3(0.2, 0.17, 0.2), cover, 0.1, 1)
				var rope := leather.darkened(0.1)
				var over := [Vector3(-0.44, 0.08, 0.1), Vector3(-0.3, 0.41, 0.07), Vector3(-0.08, 0.56, 0.0), Vector3(0.2, 0.47, -0.05), Vector3(0.44, 0.1, -0.08)]
				for i in over.size() - 1:
					_segment(kit, over[i] + Vector3(0, 0, 0.06), over[i + 1] + Vector3(0, 0, 0.06), 0.03, rope)
				kit.ball(Vector3(-0.06, 0.59, 0.06), Vector3.ONE * 0.07, rope, 0.15, 0)
		"footprints":  # un rastro de pisadas en tierra removida
			if used:
				return false
			_patch(kit, 0.75, 0.5, dirt)
			for i in 5:
				var at := Vector3(-0.52 + i * 0.26, 0.022, (0.12 if i % 2 else -0.12) - (i - 2) * 0.06)
				kit.ball(at, Vector3(0.11, 0.012, 0.07), ink.lerp(leather, 0.45), 0.0, 1)
				kit.ball(at + Vector3(0.14, 0.0, -0.03), Vector3(0.05, 0.012, 0.055), ink.lerp(leather, 0.45), 0.0, 0)
		"rope":  # estaca con la soga atada; usada, la soga cortada en el suelo
			kit.cyl(Vector3.ZERO, 0.09, 0.07, 0.55, wood, 7)
			kit.ball(Vector3(0, 0.56, 0), Vector3(0.08, 0.05, 0.08), pale.lerp(wood, 0.4))
			var hemp := pale.lerp(dirt, 0.45)
			if used:
				_coil(kit, Vector3(0.28, 0.05, 0.2), 0.16, hemp)
				kit.cyl(Vector3(0.02, 0.4, 0.06), 0.03, 0.03, 0.3, hemp, 5, Kit.Kind.PLAIN, Basis(Vector3.RIGHT, 2.5))
			else:
				for y: float in [0.3, 0.37, 0.44]:
					kit.cyl(Vector3(0, y, 0), 0.105, 0.105, 0.045, hemp, 9)
				_segment(kit, Vector3(0.05, 0.4, 0.05), Vector3(0.55, 0.04, 0.5), 0.035, hemp)
				_coil(kit, Vector3(-0.22, 0.05, 0.24), 0.15, hemp)
		"horn":  # el cuerno de alarma, colgado de dos palos
			var bone := _c("flower_white").lerp(dirt, 0.25)
			if not used:
				for x: float in [-0.45, 0.45]:
					kit.cyl(Vector3(x, 0, -x), 0.06, 0.05, 1.15, wood, 7)
				_segment(kit, Vector3(-0.45, 1.1, 0.45), Vector3(0.45, 1.1, -0.45), 0.04, wood)
				_segment(kit, Vector3(-0.15, 1.08, 0.15), Vector3(-0.2, 0.82, 0.2), 0.018, leather)
				_segment(kit, Vector3(0.18, 1.08, -0.18), Vector3(0.2, 0.86, -0.2), 0.018, leather)
			var from := Vector3(-0.3, 0.07 if used else 0.76, 0.3)
			var points := [from, from + Vector3(0.22, -0.02, -0.18), from + Vector3(0.42, 0.06, -0.38), from + Vector3(0.52, 0.28, -0.5)]
			for i in 3:
				var a: Vector3 = points[i]
				var b: Vector3 = points[i + 1]
				if used:
					a.y = 0.07 + i * 0.02
					b.y = 0.09 + i * 0.02
				_segment(kit, a, b, 0.04 + i * 0.045, bone, 0.085 + i * 0.045)
				kit.ball(b, Vector3.ONE * (0.086 + i * 0.045), gold if i == 2 else leather, 0.0, 0, Kit.Kind.METAL if i == 2 else 0)
		"waterskin":
			if used:  # vaciado, con su charco
				_patch(kit, 0.42, 0.34, _c("water_deep"))
				kit.ball(Vector3(0, 0.05, 0), Vector3(0.27, 0.06, 0.19), leather, 0.06, 1)
				return true
			kit.ball(Vector3(0, 0.2, 0), Vector3(0.24, 0.22, 0.18), leather.lightened(0.12), 0.05, 2, 0, -0.18)
			kit.cyl(Vector3(0, 0.36, 0), 0.08, 0.055, 0.16, leather, 8)
			kit.cyl(Vector3(0, 0.51, 0), 0.062, 0.062, 0.07, wood, 8)
			_segment(kit, Vector3(-0.17, 0.3, 0), Vector3(0.0, 0.46, 0.08), 0.022, wood)
			_segment(kit, Vector3(0.17, 0.3, 0), Vector3(0.0, 0.46, 0.08), 0.022, wood)
		"medicine":  # la caja de medicinas, con sus frascos
			if used:
				return false
			kit.box(Vector3(0, 0.18, 0), Vector3(0.62, 0.34, 0.42), pale.lerp(wood, 0.35))
			kit.box(Vector3(0, 0.35, 0), Vector3(0.66, 0.06, 0.46), wood)
			for i in 4:
				var x := -0.21 + i * 0.14
				var liquid: Color = [_c("holy"), _c("leaves"), _c("flower_red"), _c("holy")][i]
				kit.cyl(Vector3(x, 0.38, 0), 0.055, 0.055, 0.13, liquid, 8, Kit.Kind.METAL)
				kit.cyl(Vector3(x, 0.51, 0), 0.028, 0.028, 0.06, wood, 6)
			kit.ball(Vector3(0, 0.18, 0.225), Vector3(0.09, 0.12, 0.02), _c("leaves"), 0.0, 1)
		"herbs":  # tres manojos atados, ordenados
			if used:
				return false
			for i in 3:
				var base := Vector3(-0.26 + i * 0.26, 0.05, 0.26 - i * 0.26)
				for k in 5:
					var tip := base + Vector3((k - 2) * 0.075, 0.3 + 0.05 * (k % 2), -0.05 * (k % 3))
					_segment(kit, base, tip, 0.016, _c("leaves"))
					kit.ball(tip, Vector3(0.055, 0.075, 0.055), _c("grass_light") if k % 2 else _c("leaves"), 0.1, 0, Kit.Kind.PLANT)
				kit.ball(base + Vector3(0, 0.36, 0), Vector3.ONE * 0.05, Color("b06ad6"), 0.0, 0)
				kit.cyl(base + Vector3(0, 0.08, 0), 0.055, 0.055, 0.05, red, 8)
		"smelter":  # hornillo de piedra con su cazo
			for i in 7:
				var a := TAU * i / 7.0
				kit.ball(Vector3(cos(a) * 0.3, 0.13, sin(a) * 0.3), Vector3(0.14, 0.15, 0.14), stone, 0.18, 1, 0, -0.12)
			if used:  # volcado y apagado
				kit.cyl(Vector3(0.55, 0.18, 0.35), 0.17, 0.21, 0.3, iron, 9, Kit.Kind.METAL, Basis(Vector3.BACK, 1.9))
				_patch(kit, 0.3, 0.24, ink.lerp(iron, 0.4))
				return true
			for i in 4:
				kit.ball(Vector3(cos(i * 1.7) * 0.13, 0.08, sin(i * 1.7) * 0.13), Vector3(0.09, 0.07, 0.09), Color("ff9a2b"), 0.1, 0, Kit.Kind.GLOW)
			kit.cyl(Vector3(0, 0.25, 0), 0.19, 0.26, 0.28, iron, 10, Kit.Kind.METAL)
			kit.cyl(Vector3(0, 0.53, 0), 0.22, 0.22, 0.02, Color("ff9a2b"), 10, Kit.Kind.GLOW)
		"note":  # un papel sobre una piedra, sujeto con un canto
			if used:
				return false
			kit.ball(Vector3(0, 0.14, 0), Vector3(0.34, 0.18, 0.28), stone, 0.14, 1, 0, -0.14)
			_sheet(kit, Vector3(0.01, 0.33, 0.02), 0.44, 0.34, _c("flower_white"))
			for i in 3:
				kit.box(Vector3(0.01, 0.345, -0.06 + i * 0.07), Vector3(0.28, 0.008, 0.022), ink, Basis(Vector3.UP, 0.35))
			kit.ball(Vector3(-0.14, 0.38, 0.08), Vector3(0.06, 0.045, 0.06), stone.darkened(0.25), 0.15, 0)
		"letter":
			if used:
				return false
			kit.cyl(Vector3.ZERO, 0.24, 0.2, 0.3, wood.lightened(0.15), 9)
			_sheet(kit, Vector3(0, 0.32, 0), 0.4, 0.28, _c("flower_white"))
			kit.cyl(Vector3(0.02, 0.33, 0.02), 0.06, 0.05, 0.03, red, 10)
		"whistle":  # el silbato, sobre un paño en un tocón
			if used:
				return false
			kit.cyl(Vector3.ZERO, 0.28, 0.23, 0.36, wood, 9)
			_sheet(kit, Vector3(0, 0.375, 0), 0.4, 0.34, red)
			_segment(kit, Vector3(-0.14, 0.43, 0.1), Vector3(0.14, 0.43, -0.1), 0.05, gold)
			kit.ball(Vector3(0.14, 0.44, -0.1), Vector3.ONE * 0.075, gold, 0.0, 1, Kit.Kind.METAL)
		"keys":  # la anilla de llaves, colgada de un poste
			if used:
				return false
			kit.cyl(Vector3.ZERO, 0.08, 0.06, 0.95, wood, 7)
			kit.box(Vector3(0.1, 0.88, 0.1), Vector3(0.05, 0.05, 0.3), wood, Basis(Vector3.UP, PI / 4))
			for i in 9:
				var a := TAU * i / 9.0
				var b := TAU * (i + 1) / 9.0
				var side := Vector3(0.707, 0, -0.707)
				_segment(kit, Vector3(0.2, 0.72, 0.2) + side * cos(a) * 0.12 + Vector3.UP * sin(a) * 0.12,
						Vector3(0.2, 0.72, 0.2) + side * cos(b) * 0.12 + Vector3.UP * sin(b) * 0.12, 0.018, gold)
			for i in 3:
				var at := Vector3(0.2, 0.6, 0.2) + Vector3(0.707, 0, -0.707) * (i - 1) * 0.09
				_segment(kit, at, at + Vector3(0, -0.24, 0), 0.022, iron.lightened(0.25))
				kit.box(at + Vector3(0.03, -0.22, -0.03), Vector3(0.08, 0.04, 0.03), iron.lightened(0.25), Basis(Vector3.UP, PI / 4), Kit.Kind.METAL)
		"pouch":
			if used:
				return false
			kit.ball(Vector3(0, 0.15, 0), Vector3(0.22, 0.18, 0.2), leather.lightened(0.18), 0.08, 1, 0, -0.14)
			kit.cyl(Vector3(0, 0.28, 0), 0.07, 0.11, 0.1, leather.lightened(0.18), 8)
			kit.cyl(Vector3(0, 0.29, 0), 0.085, 0.085, 0.035, gold, 10)
		"trap":  # cepo de hierro: abierto, con los dientes arriba; desarmado, cerrado
			_patch(kit, 0.46, 0.4, dirt)
			kit.cyl(Vector3(0, 0.02, 0), 0.12, 0.12, 0.035, iron, 10, Kit.Kind.METAL)
			for i in 12:
				var a := TAU * i / 12.0
				var out := Vector3(cos(a), 0, sin(a))
				if used:
					var z := -0.28 + (i % 6) * 0.11
					var lean := Basis(Vector3.RIGHT, 0.45 if i < 6 else -0.45)
					kit.cyl(Vector3(0, 0.03, z), 0.035, 0.0, 0.2, iron.lightened(0.3), 5, Kit.Kind.METAL, lean)
				else:
					_segment(kit, out * 0.34 + Vector3(0, 0.05, 0), Vector3(cos(a + TAU / 12.0), 0, sin(a + TAU / 12.0)) * 0.34 + Vector3(0, 0.05, 0), 0.032, iron)
					kit.cyl(out * 0.33 + Vector3(0, 0.07, 0), 0.04, 0.0, 0.18, iron.lightened(0.3), 5, Kit.Kind.METAL)
			_segment(kit, Vector3(0.34, 0.04, 0), Vector3(0.62, 0.04, 0.16), 0.025, iron)
		"deer":  # corzo tumbado, con la pata en el cepo
			if used:
				return false
			var fur := leather.lerp(canvas, 0.55)
			kit.ball(Vector3(0, 0.27, 0), Vector3(0.44, 0.23, 0.24), fur, 0.05, 2)
			kit.ball(Vector3(-0.38, 0.3, 0.02), Vector3(0.14, 0.14, 0.17), _c("flower_white"), 0.05, 1)
			_segment(kit, Vector3(0.3, 0.33, 0), Vector3(0.5, 0.66, 0.05), 0.09, fur, 0.07)
			kit.ball(Vector3(0.56, 0.72, 0.08), Vector3(0.16, 0.11, 0.11), fur, 0.0, 1)
			kit.ball(Vector3(0.7, 0.69, 0.1), Vector3.ONE * 0.04, ink, 0.0, 0)
			for z: float in [-0.08, 0.12]:
				kit.cyl(Vector3(0.48, 0.78, z), 0.045, 0.0, 0.18, leather, 5, Kit.Kind.PLAIN, Basis(Vector3.BACK, 0.4) * Basis(Vector3.RIGHT, z * 3.0))
			for leg: Array in [[0.24, 0.16, 0.55, 0.4], [0.1, 0.18, 0.3, 0.46], [-0.24, 0.16, -0.05, 0.46], [-0.33, 0.12, -0.5, 0.36]]:
				_segment(kit, Vector3(leg[0], 0.2, leg[1]), Vector3(leg[2], 0.05, leg[3]), 0.048, fur, 0.032)
			_segment(kit, Vector3(0.48, 0.07, 0.4), Vector3(0.62, 0.07, 0.38), 0.05, iron)
		"grave":  # el mayoral bajo una manta; enterrado, sus piedras y las riendas
			if used:
				_patch(kit, 0.78, 0.5, dirt)
				for i in 3:
					kit.ball(Vector3(-0.4 + i * 0.4, 0.14, 0), Vector3(0.24, 0.17, 0.2), stone.lightened(0.15 if i == 1 else 0.0), 0.14, 1, 0, -0.12)
				_coil(kit, Vector3(0, 0.33, 0), 0.13, leather)
			else:
				kit.ball(Vector3(0, 0.15, 0), Vector3(0.62, 0.2, 0.3), Color("6a8a9a"), 0.06, 2, 0, -0.14)
				kit.ball(Vector3(0.58, 0.12, 0), Vector3(0.15, 0.13, 0.15), _c("skin"), 0.0, 1)
				for z: float in [-0.08, 0.1]:
					kit.ball(Vector3(-0.66, 0.09, z), Vector3(0.14, 0.1, 0.08), leather, 0.0, 1)
		"reins":
			if used:
				return false
			_coil(kit, Vector3(-0.15, 0.05, 0), 0.24, leather)
			_coil(kit, Vector3(0.2, 0.07, 0.12), 0.18, leather.lightened(0.1))
			_segment(kit, Vector3(0.3, 0.05, 0.2), Vector3(0.6, 0.04, -0.1), 0.03, leather)
			for at: Vector3 in [Vector3(-0.15, 0.09, 0.24), Vector3(0.6, 0.06, -0.1)]:
				kit.ball(at, Vector3.ONE * 0.065, gold, 0.0, 1, Kit.Kind.METAL)
		"marker":
			return _marker(kit, variant, used)
		"compass":
			if used:
				return false
			kit.ball(Vector3(0, 0.13, 0), Vector3(0.34, 0.17, 0.3), stone, 0.12, 1, 0, -0.13)
			kit.cyl(Vector3(0, 0.28, 0), 0.2, 0.2, 0.07, gold, 14, Kit.Kind.METAL)
			kit.cyl(Vector3(0, 0.35, 0), 0.155, 0.155, 0.012, _c("flower_white"), 14)
			_segment(kit, Vector3(0, 0.372, 0), Vector3(0.09, 0.372, -0.09), 0.026, _c("accent"), 0.004)
			_segment(kit, Vector3(0, 0.372, 0), Vector3(-0.09, 0.372, 0.09), 0.026, iron, 0.004)
		"sick_tent":
			for x: float in [-0.7, 0.7]:
				kit.cyl(Vector3(x, 0, -0.45), 0.05, 0.04, 1.15, wood, 6)
			kit.box(Vector3(0, 1.0, -0.2), Vector3(1.6, 0.06, 0.8), canvas, Basis(Vector3.RIGHT, 0.35))
			kit.box(Vector3(0, 0.06, 0.05), Vector3(1.2, 0.1, 0.55), pale)
			kit.ball(Vector3(0.05, 0.2, 0.05), Vector3(0.45, 0.16, 0.24), Color("8a6a9a"), 0.06, 1)
			kit.ball(Vector3(-0.52, 0.2, 0.05), Vector3.ONE * 0.14, _c("skin"), 0.0, 1)
		_:
			if used:
				return false
			_box(kit, Vector3(0, 0.2, 0), 0.4)
	return true


## Los mojones del santuario se distinguen de un vistazo. "suelta": la piedra que se carga; "muescas": la marcada.
## Usado: el mojón queda encendido; la piedra suelta desaparece.
static func _marker(kit: Kit, variant: String, used: bool) -> bool:
	var stone := _c("stone").lightened(0.12)
	var moss := _c("moss")
	match variant:
		"suelta":
			if used:
				return false
			kit.ball(Vector3(0, 0.18, 0), Vector3(0.3, 0.22, 0.26), stone.lightened(0.15), 0.12, 1, 0, -0.17)
			return true
		"tumbado":
			_block(kit, Vector3(0, 0.2, 0), Vector3(1.05, 0.34, 0.42), stone, Basis(Vector3.UP, PI / 4))
			for i in 7:
				var at := Vector3(-0.35 + i * 0.12, 0.05, 0.35 - i * 0.12) + Vector3(0.2 if i % 2 else -0.2, 0, 0.2 if i % 2 else -0.2)
				kit.cyl(at, 0.04, 0.0, 0.32, _c("tuft"), 5, Kit.Kind.PLANT)
		"partido":
			for side: float in [-1.0, 1.0]:
				var at := Vector3(side * 0.15, 0, -side * 0.15)
				_block(kit, at + Vector3(0, 0.44, 0), Vector3(0.24, 0.92 + side * 0.06, 0.3), stone, Basis(Vector3.UP, PI / 4) * Basis(Vector3.BACK, -side * 0.14))
		"musgo":
			_block(kit, Vector3(0, 0.44, 0), Vector3(0.48, 0.9, 0.36), stone, Basis(Vector3.UP, PI / 4))
			kit.ball(Vector3(0, 0.9, 0), Vector3(0.36, 0.17, 0.32), moss, 0.2, 1, 0, -0.06)
			for at: Vector3 in [Vector3(0.2, 0.66, 0.2), Vector3(0.28, 0.36, -0.04), Vector3(0.0, 0.18, 0.28)]:
				kit.ball(at, Vector3(0.17, 0.22, 0.12), moss, 0.25, 1)
		"nido":
			_block(kit, Vector3(0, 0.4, 0), Vector3(0.44, 0.82, 0.38), stone, Basis(Vector3.UP, PI / 4))
			for i in 12:
				var a := TAU * i / 12.0
				_segment(kit, Vector3(cos(a) * 0.24, 0.86, sin(a) * 0.24), Vector3(cos(a + 0.9) * 0.24, 0.94, sin(a + 0.9) * 0.24), 0.04, _c("wood").lightened(0.2))
			for spot: Vector3 in [Vector3(-0.07, 0.9, 0), Vector3(0.08, 0.9, 0.04), Vector3(0.0, 0.9, -0.09)]:
				kit.ball(spot, Vector3(0.07, 0.09, 0.07), _c("holy"), 0.0, 1)
		_:  # muescas talladas
			_block(kit, Vector3(0, 0.34, 0), Vector3(0.5, 0.7, 0.3), stone, Basis(Vector3.UP, PI / 4))
			for i in 4:
				kit.box(Vector3(0.11 - 0.07 * i + 0.11, 0.44, 0.11 + 0.07 * i - 0.11), Vector3(0.035, 0.22, 0.035), _c("pupil"), Basis(Vector3.UP, PI / 4))
	if used:
		for i in 5:
			var a := TAU * i / 5.0
			kit.ball(Vector3(cos(a) * 0.46, 0.06, sin(a) * 0.46), Vector3.ONE * 0.06, _c("holy"), 0.0, 0, Kit.Kind.GLOW)
		kit.ball(Vector3(0.24, 0.5, 0.24), Vector3.ONE * 0.08, _c("holy"), 0.0, 1, Kit.Kind.GLOW)
	return true


static func _block(kit: Kit, at: Vector3, size: Vector3, color: Color, basis: Basis) -> void:
	kit.box(at, size, color, basis, 0, 0.75)


static func _box(kit: Kit, at: Vector3, size: float) -> void:
	kit.box(at, Vector3.ONE * size, _c("wall").lerp(_c("wood"), 0.45))
	for y: float in [-0.5, 0.5]:
		kit.box(at + Vector3(0, y * size, 0), Vector3(size * 1.08, size * 0.12, size * 1.08), _c("wood"))


## Palo o soga de `from` a `to`.
static func _segment(kit: Kit, from: Vector3, to: Vector3, radius: float, color: Color, end := -1.0) -> void:
	var length := from.distance_to(to)
	if length < 0.001:
		return
	var basis := Basis(Quaternion(Vector3.UP, (to - from) / length))
	kit.cyl(from, radius, radius if end < 0.0 else end, length, color, 6, Kit.Kind.PLAIN, basis)


static func _coil(kit: Kit, at: Vector3, radius: float, color: Color) -> void:
	for i in 10:
		var a := TAU * i / 10.0
		var b := TAU * (i + 1) / 10.0
		_segment(kit, at + Vector3(cos(a), 0, sin(a)) * radius, at + Vector3(cos(b), 0, sin(b)) * radius, 0.03, color)


## Mancha en el suelo.
static func _patch(kit: Kit, x: float, z: float, color: Color) -> void:
	var ring: Array = []
	for i in 12:
		var a := TAU * i / 12.0
		ring.append(Vector3(cos(a) * x, 0.012, sin(a) * z) * Vector3(kit.rng.randf_range(0.8, 1.1), 1.0, kit.rng.randf_range(0.8, 1.1)))
	kit.leaf(ring, Vector3.UP, color, Kit.Kind.PLAIN, false)


static func _sheet(kit: Kit, at: Vector3, width: float, depth: float, color: Color) -> void:
	var turn := Basis(Vector3.UP, 0.35)
	var x := turn * Vector3(width * 0.5, 0, 0)
	var z := turn * Vector3(0, 0, depth * 0.5)
	kit.leaf([at - x - z, at + x - z, at + x + z, at - x + z], Vector3.UP, color, Kit.Kind.PLAIN)


# ── Gente ────────────────────────────────────────────────────────────────

## La persona `who`, colgada de `parent`: sin arma, sin procesar su pose de combate y en reposo.
## Los maestros salen como en la ciudad (misma cara, pelo, piel y colores de ropa).
static func person(parent: Node, who: String) -> Fighter:
	var rng := RandomNumberGenerator.new()
	var fighter := Fighter.new()
	var spec: Dictionary = {}
	if MASTERS.has(who):
		var id := "npc_" + String(MASTERS[who])
		var look: Dictionary = Layouts.NPCS[MASTERS[who]]["look"]
		rng.seed = id.hash()
		fighter.sex = "female" if String(look["body"]) == "female" else "male"
		fighter.face = LowpolyCharacter.FACES[rng.randi() % LowpolyCharacter.FACES.size()]
		var female := fighter.sex == "female"
		fighter.hair = (["media", "largo", "coleta", "mono", "corto"] if female else ["calvo", "corto", "peinado", "media", "coleta"])[rng.randi() % 5]
		fighter.beard = "sin" if female or String(look["beard"]).is_empty() else ["bigote", "corta", "larga"][rng.randi() % 3]
		fighter.skin = City.SKINS[rng.randi() % City.SKINS.size()]
		fighter.hair_color = City.HAIR_TONES.get(String(look["hair_color"]), City.HAIR_TONES.values()[rng.randi() % City.HAIR_TONES.size()])
		var clothes: Dictionary = City._clothes(id)
		spec = {"gear": ["chest", "legs", "boots"], "chest": clothes["chest"], "legs": clothes["legs"], "boots": clothes["feet"]}
	else:
		var crow := ["chest", "hands", "legs", "boots"]
		match who:
			"boy":
				spec = {"face": "joven", "hair": "corto", "gear": ["chest", "legs", "boots"], "chest": "#a42a40", "legs": "#6c544a", "boots": "#543a30", "size": 0.68}
			"messenger":
				spec = {"face": "fino", "hair": "media", "gear": crow, "chest": "#a42a40", "legs": "#8a6a46", "boots": "#543a30", "flag": true}
			"dealer":
				spec = {"face": "duro", "hair": "corto", "gear": crow, "chest": "#5a2430", "legs": "#33262e", "boots": "#262330", "hood": "#4a3a48"}
			"liar_1":
				spec = {"face": "veterano", "hair": "calvo", "beard": "larga", "gear": crow, "chest": "#764c38", "legs": "#543a30", "boots": "#33262e"}
			"liar_2":
				spec = {"face": "fino", "hair": "coleta", "gear": crow, "chest": "#3f6a4a", "legs": "#4a3a38", "boots": "#33262e"}
			"deserter":
				spec = {"face": "joven", "hair": "peinado", "beard": "corta", "gear": ["chest", "legs"], "chest": "#8a7a5a", "legs": "#6c544a", "boots": "#543a30"}
			"soldier":
				spec = {"face": "duro", "hair": "corto", "beard": "bigote", "gear": ["shoulders", "chest", "hands", "legs", "boots"],
						"chest": "#a42a40", "legs": "#543a30", "boots": "#33262e", "metal": "#8a5c44"}
			"guide":
				spec = {"face": "veterano", "hair": "corto", "beard": "larga", "gear": ["chest", "legs", "boots"], "chest": "#7a6a48", "legs": "#4a4238", "boots": "#6a4a32"}
			_:
				spec = {"face": "joven", "hair": "corto", "gear": ["chest", "legs", "boots"], "chest": "#7a6a48", "legs": "#4a4238", "boots": "#6a4a32"}
		fighter.face = spec["face"]
		fighter.hair = spec["hair"]
		fighter.beard = spec.get("beard", "sin")
	parent.add_child(fighter)
	fighter.build()
	for slot: String in spec["gear"]:
		fighter.equip(slot, "knight")
	var colors := {}
	for slot: String in spec["gear"]:
		var tone := _tone_of(String(spec.get("legs" if slot == "legs" else ("boots" if slot == "boots" else "chest"), "#6a4a32")))
		for part: String in ["tela", "cuero", "rojo", "oro"]:
			colors["%s.%s" % [slot, part]] = "#" + tone.to_html(false)
		colors[slot + ".acero"] = "#" + (_tone_of(String(spec["metal"])) if spec.has("metal") else tone.lightened(0.12)).to_html(false)
		colors[slot + ".acero_osc"] = "#" + tone.darkened(0.25).to_html(false)
	fighter.repaint(colors)
	if spec.has("hood"):
		Wearables.headwear(fighter, "hood", Color(String(spec["hood"])), Color(String(spec["hood"])).darkened(0.25), null)
	fighter.scale = Vector3.ONE * float(spec.get("size", 1.0))
	ArtKit.apply_character(fighter, false)
	fighter.set_process(false)
	if spec.get("flag", false):  # el trapo blanco del mensajero, en un palo
		var kit := Kit.new()
		_segment(kit, Vector3.ZERO, Vector3(0, 1.9, 0), 0.025, _c("wood"))
		kit.leaf([Vector3(0, 1.88, 0), Vector3(0.42, 1.8, 0), Vector3(0.34, 1.5, 0), Vector3(0, 1.52, 0)], Vector3.BACK, _c("flower_white"), Kit.Kind.PLAIN)
		var stick := mesh_node(kit, false)
		stick.position = Vector3(0.36, 0, 0.05)
		fighter.add_child(stick)
	play(fighter, "ual1/Idle")
	return fighter


static func _tone_of(text: String) -> Color:
	if text.begins_with("#"):
		return Color(text)
	return ArtKit.PALETTE.get(text, City.CLOTH.get(text, Color("6a4a32")))


## Pone `clip` en bucle, si no lo está ya.
static func play(character: LowpolyCharacter, clip: String) -> void:
	if character.player.current_animation == clip:
		return
	character.player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	character.play(clip, 0.2)


## Ivo: "sentado" en un tronco, herido o cansado, o "colgado" por los brazos de un poste del puente.
static func captain(parent: Node, how: String) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var fighter := Fighter.new()
	fighter.sex = "male"
	root.add_child(fighter)
	fighter.build()
	fighter.arm()
	ArtKit.apply_character(fighter, false)
	BanditLook.dress(fighter, "crow_captain")
	fighter.sword.visible = false
	fighter.set_process(false)
	var kit := Kit.new()
	if how == "sentado":
		play(fighter, "ual1/Sitting_Idle")
		_segment(kit, Vector3(-0.6, 0.26, -0.3), Vector3(0.6, 0.26, -0.3), 0.24, _c("wood").lightened(0.08))
		for x: float in [-0.6, 0.6]:
			kit.ball(Vector3(x, 0.26, -0.3), Vector3(0.05, 0.22, 0.22), _c("wall").lerp(_c("wood"), 0.4), 0.0, 1)
	else:  # se ha colado por un boquete del puente y se agarra al tablón: medio cuerpo por debajo, y vivo
		play(fighter, "ual1/Idle")
		fighter.player.advance(0.5)
		fighter.player.pause()
		var skeleton := fighter.skeleton
		for side: String in ["l", "r"]:
			var out := 0.35 if side == "l" else -0.35
			_aim(skeleton, "upperarm_" + side, "lowerarm_" + side, Vector3(out, -0.3, 1))
			_aim(skeleton, "lowerarm_" + side, "hand_" + side, Vector3(-out, -0.75, 1))
		_aim(skeleton, "neck_01", "Head", Vector3(0, 1, -0.12))  # la cara hacia quien llega
		root.rotation.y = PI / 4
		fighter.position.y = -1.0
		# El boquete (tapa lo que queda debajo), las tablas partidas alrededor y el tablón al que se agarra.
		var wood := _c("wood")
		kit.box(Vector3(0, 0.05, -0.02), Vector3(1.45, 0.02, 1.0), _c("pupil"))
		for i in 6:
			var z := -0.44 + i * 0.19
			for x: float in [-1.0, 1.0]:
				var long := 0.18 + 0.2 * float((i * 7 + int(x) + 5) % 3) / 2.0
				kit.box(Vector3(x * (0.76 - long * 0.5), 0.08, z), Vector3(long, 0.07, 0.15), wood.lightened(0.04 * (i % 3)),
						Basis(Vector3.UP, x * 0.06 * (i % 2)))
		_segment(kit, Vector3(-0.8, 0.12, 0.52), Vector3(0.8, 0.12, 0.52), 0.11, wood.lightened(0.22))
		var slip := root.create_tween().set_loops()  # resbala y vuelve a izarse
		slip.tween_property(fighter, "position:y", -1.08, 0.9).set_trans(Tween.TRANS_SINE)
		slip.tween_property(fighter, "position:y", -0.93, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		slip.tween_property(fighter, "position:y", -1.0, 0.5).set_trans(Tween.TRANS_SINE)
	root.add_child(mesh_node(kit, how == "sentado"))
	return root


## Gira el hueso para que apunte (hacia su hijo) en la dirección `dir` del esqueleto.
static func _aim(skeleton: Skeleton3D, bone_name: String, child_name: String, dir: Vector3) -> void:
	var bone := skeleton.find_bone(bone_name)
	var child := skeleton.find_bone(child_name)
	if child < 0:
		child = skeleton.find_bone(child_name.to_lower())
	if bone < 0 or child < 0:
		return
	var pose := skeleton.get_bone_global_pose(bone)
	var now := (skeleton.get_bone_global_pose(child).origin - pose.origin).normalized()
	var turned := Basis(Quaternion(now, dir.normalized())) * pose.basis
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis
	skeleton.set_bone_pose_rotation(bone, (parent.inverse() * turned).orthonormalized().get_rotation_quaternion())


static func mesh_node(kit: Kit, shadows := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = kit.commit()
	node.material_override = ArtKit.scenery_material()
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


# ── Vigilancia ───────────────────────────────────────────────────────────

## El cono tenue en el suelo de quien vigila: `reach` en metros, mirando a +Z. El círculo de cerca va aparte.
static func watch_cone() -> Node3D:
	if _meshes.is_empty():
		_flat = StandardMaterial3D.new()
		_flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_flat.vertex_color_use_as_albedo = true
		_meshes["cone"] = _sector(WATCH_HALF, 0.17, 0.9, 0.03)
		_meshes["close"] = _sector(PI, 0.08, 0.5, 0.06)
	var root := Node3D.new()
	for key: String in ["cone", "close"]:
		var node := MeshInstance3D.new()
		node.name = key
		node.mesh = _meshes[key]
		node.material_override = _flat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
	(root.get_node("close") as Node3D).scale = Vector3(WATCH_CLOSE, 1.0, WATCH_CLOSE)
	return root


## Abanico de radio 1: relleno tenue (`inside`) y un filo de ancho `rim` que marca hasta dónde ven. La malla es plana.
static func _sector(half: float, inside: float, edge: float, rim: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var color := Color("ff8a1f")
	var steps := 32
	var put := func(at: Vector3, alpha: float) -> void:
		tool.set_color(Color(color.r, color.g, color.b, alpha))
		tool.add_vertex(at)
	for i in steps:
		var a := -half + 2.0 * half * i / steps
		var b := -half + 2.0 * half * (i + 1) / steps
		var p := Vector3(sin(a), 0, cos(a))
		var q := Vector3(sin(b), 0, cos(b))
		var p_in := p * (1.0 - rim)
		var q_in := q * (1.0 - rim)
		put.call(Vector3.ZERO, inside * 0.4)
		put.call(p_in, inside)
		put.call(q_in, inside)
		for corner: Vector3 in [p_in, p, q, p_in, q, q_in]:
			put.call(corner, edge)
	if half < PI:  # los dos costados
		for side: float in [-1.0, 1.0]:
			var out := Vector3(sin(half * side), 0, cos(half * side))
			var across := out.cross(Vector3.UP) * rim * 0.4
			for corner: Vector3 in [across, out + across, out - across, across, out - across, -across]:
				put.call(corner, edge)
	return tool.commit()


# ── Sigilo y brújula ─────────────────────────────────────────────────────

## Agacha al héroe encima de la pose que traiga: caderas abajo, rodillas dobladas y el tronco adelante.
class Crouch extends SkeletonModifier3D:
	var wanted := false
	var weight := 0.0
	## [hueso, giro (rad) alrededor del eje lateral del personaje; positivo = hacia delante]
	const BENDS := [["thigh_l", -0.85], ["calf_l", 1.5], ["foot_l", -0.65], ["thigh_r", -0.85], ["calf_r", 1.5],
			["foot_r", -0.65], ["spine_01", 0.34], ["spine_02", 0.24], ["neck_01", -0.22], ["Head", -0.18]]

	func _process(delta: float) -> void:
		weight = move_toward(weight, 1.0 if wanted else 0.0, delta * 7.0)

	func _process_modification() -> void:
		if weight <= 0.0:
			return
		var skeleton := get_skeleton()
		for bend: Array in BENDS:
			var bone := skeleton.find_bone(bend[0])
			if bone < 0:
				continue
			var parent := skeleton.get_bone_parent(bone)
			var axis := (skeleton.get_bone_global_rest(parent).basis.inverse() * Vector3.RIGHT).normalized()
			skeleton.set_bone_pose_rotation(bone, Quaternion(axis, float(bend[1]) * weight) * skeleton.get_bone_pose_rotation(bone))
		var pelvis := skeleton.find_bone("pelvis")
		var down := skeleton.get_bone_global_rest(skeleton.get_bone_parent(pelvis)).basis.inverse() * Vector3.DOWN
		skeleton.set_bone_pose_position(pelvis, skeleton.get_bone_pose_position(pelvis) + down * 0.27 * weight)


## La brújula encontrada: una caja de latón con su aguja, que señala en pantalla (`angle`, radianes, 0 = derecha).
class Needle extends Control:
	var angle := 0.0:
		set(value):
			angle = value
			queue_redraw()

	func _init() -> void:
		size = Vector2(76, 92)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var center := Vector2(38, 38)
		draw_circle(center, 38.0, ArtKit.PALETTE["leather"])
		draw_circle(center, 35.0, ArtKit.PALETTE["gold"])
		draw_circle(center, 29.0, ArtKit.PALETTE["flower_white"])
		for i in 8:
			var out := Vector2.from_angle(TAU * i / 8.0)
			draw_line(center + out * (21.0 if i % 2 == 0 else 24.0), center + out * 28.0, ArtKit.PALETTE["leather"], 2.0)
		var dir := Vector2.from_angle(angle)
		var side := dir.orthogonal() * 7.0
		draw_colored_polygon(PackedVector2Array([center + dir * 27.0, center + side, center - side]), ArtKit.PALETTE["accent"])
		draw_colored_polygon(PackedVector2Array([center - dir * 27.0, center - side, center + side]), ArtKit.PALETTE["metal_dark"])
		draw_circle(center, 4.0, ArtKit.PALETTE["gold"])
		var font := get_theme_default_font()
		draw_string_outline(font, Vector2(0, 90), "Brújula", HORIZONTAL_ALIGNMENT_CENTER, 76, 14, 5, ArtKit.PALETTE["pupil"])
		draw_string(font, Vector2(0, 90), "Brújula", HORIZONTAL_ALIGNMENT_CENTER, 76, 14, ArtKit.PALETTE["gold"])
