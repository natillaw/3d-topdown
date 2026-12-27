extends RefCounted
## Los cinco estilos: paleta por rol, parámetros de material, luz y posproceso.

## Paleta base (sRGB). Cada estilo la transforma y cambia lo que necesite.
const BASE := {
	"skin": "e7a87c", "skin_shadow": "b97055", "lip": "b35b52", "hair": "6b3a1f", "iris": "2f78a8", "pupil": "17121a",
	"eye_white": "f1ece2", "cloth": "2f4478", "underwear": "8c4a5e", "leather": "7a4a2b", "metal": "aab6c8",
	"metal_dark": "5d6880", "accent": "c22f2a", "gold": "e8b23c",
	"grass": "5da832", "grass_light": "8fca3c", "dirt": "c49a5e", "tuft": "74bd35", "rock": "8b919c",
	"moss": "7fae2a", "foliage": "3f8a3a", "leaves": "5fae3c", "foliage_red": "b32c28", "leaves_red": "e2493a",
	"wood": "6f4429", "wall": "e6d3a8", "roof": "b4492f", "stone": "8b919c", "hair_alt": "dbae55", "water": "3fd3cf", "water_deep": "146f9e",
	"foam": "e4fbf7", "glow": "ffc85e", "flower_red": "e8443f", "flower_white": "f4f1e6", "flower_yellow": "f7c531",
	"fx": "ffb03a", "fx_core": "fff6d8", "sky": "8fc7e8",
}

## Nombre de cada muestra en las láminas.
const SWATCHES := [["skin", "Piel"], ["hair", "Pelo"], ["metal", "Metal"], ["cloth", "Tela"], ["leather", "Cuero"],
	["gold", "Oro"], ["grass", "Hierba"], ["dirt", "Tierra"], ["rock", "Roca"], ["moss", "Musgo"],
	["leaves", "Follaje"], ["leaves_red", "Árbol rojo"], ["water", "Agua"], ["wood", "Madera"], ["wall", "Muro"],
	["roof", "Tejado"], ["fx", "Efectos"]]

const STYLES := [
	{
		"name": "Facetado actual", "note": "Low poly de caras planas, como hoy, con buena luz y paleta.",
		"geo": "flat", "sat": 0.97, "val": 1.0,
		"params": {"band_mode": 0, "light_tint": Vector3(1.12, 1.05, 0.9), "shade_tint": Vector3(0.36, 0.42, 0.6),
			"wrap": 0.1, "patches": 0.75, "facets": 0.2},
		"metal": {"spec": 0.35, "spec_power": 18.0, "sheen": 0.22},
		"sun": Vector3(-0.62, 0.72, 0.32), "msaa": 2,
	},
	{
		"name": "Liso y suave", "note": "Normales suaves, degradados limpios y luz de contorno: MMO móvil moderno.",
		"geo": "round", "sat": 1.0, "val": 1.07, "leaves": false,
		"override": {"grass": "5cba55", "grass_light": "7fd05c", "tuft": "6cc85a", "foliage": "2f9462",
			"leaves_red": "e8503f", "foliage_red": "d63a3c", "rock": "98a0b4", "moss": "74c04a", "water": "4fd8e0",
			"water_deep": "1b7fc0", "dirt": "d6ac72", "skin": "f4ae82"},
		"params": {"band_mode": 0, "light_tint": Vector3(1.08, 1.04, 0.95), "shade_tint": Vector3(0.45, 0.5, 0.72),
			"wrap": 0.55, "rim": 0.55, "rim_color": Vector3(0.45, 0.72, 1.0), "spec": 0.1, "spec_power": 14.0,
			"top_light": 0.28, "ground_grad": 0.4, "patches": 0.3, "ragged_edge": 0.12, "foam_amount": 0.75},
		"metal": {"spec": 0.55, "spec_power": 40.0, "sheen": 0.38},
		"sun": Vector3(-0.55, 0.75, 0.38), "msaa": 2, "glow": 0.5, "softness": 3.5,
		"grade": {"saturation": 1.08, "contrast": 1.04, "vignette": 0.1},
	},
	{
		"name": "Anime / cel", "note": "Bandas de luz duras, sombras de color, contorno fino y brillos dibujados.",
		"geo": "smooth", "sat": 1.18, "val": 1.02,
		"params": {"band_mode": 1, "light_tint": Vector3(1.08, 1.03, 0.95), "shade_tint": Vector3(0.45, 0.33, 0.66),
			"rim": 0.22, "rim_color": Vector3(0.7, 0.85, 1.0), "patches": 0.9, "ragged_edge": 0.4},
		"metal": {"spec": 0.75, "spec_power": 36.0, "spec_hard": 1.0, "sheen": 0.3},
		"hair": {"spec": 0.28, "spec_power": 9.0, "spec_hard": 1.0},
		"outline": {"width": 1.5, "close": 2.6, "color": "2a1430"},
		"override": {"skin": "ffc59c", "skin_shadow": "d9806a", "hair": "8a4422", "eye_white": "ffffff",
			"grass": "57a82a", "grass_light": "7cc234"},
		"sun": Vector3(-0.6, 0.7, 0.4), "msaa": 2, "glow": 0.3,
	},
	{
		"name": "Pixel 3D", "note": "Render a 427×240, paleta limitada, trama ordenada y contornos de 1 píxel.",
		"geo": "flat", "sat": 1.08, "val": 1.02, "pixel": 3, "post": "pixel",
		"params": {"band_mode": 0, "light_tint": Vector3(1.14, 1.06, 0.9), "shade_tint": Vector3(0.35, 0.36, 0.64),
			"wrap": 0.2, "patches": 0.6, "ground_grad": 0.15, "rim": 0.3, "rim_color": Vector3(1.0, 0.85, 0.6)},
		"metal": {"spec": 0.5, "spec_power": 16.0, "sheen": 0.3},
		"override": {"skin_shadow": "a8604e", "skin": "f6b486"},
		"skin": {"wrap": 0.8, "shade_tint": Vector3(0.66, 0.54, 0.7)},
		"rim_characters_only": true,
		"sun": Vector3(-0.66, 0.66, 0.3), "msaa": 0, "solid_fx": true,
	},
	{
		"name": "Pintado a mano", "note": "Formas suaves con pinceladas, degradados pintados, luz cálida y sombra fría.",
		"geo": "round", "sat": 1.04, "val": 1.0,
		"params": {"band_mode": 2, "light_tint": Vector3(1.22, 1.06, 0.8), "shade_tint": Vector3(0.3, 0.37, 0.66),
			"brush": 0.46, "ground_grad": 0.42, "top_light": 0.42, "rim": 0.3, "rim_color": Vector3(1.0, 0.72, 0.4),
			"patches": 0.9},
		"metal": {"spec": 0.5, "spec_power": 22.0, "sheen": 0.34, "brush": 0.32},
		"face": {"brush": 0.08, "ground_grad": 0.0},
		"sun": Vector3(-0.6, 0.68, 0.34), "msaa": 2, "glow": 0.4, "softness": 1.5,
		"grade": {"vignette": 0.28, "contrast": 1.05, "saturation": 1.05},
	},
]


static func palette(index: int) -> Dictionary:
	var style: Dictionary = STYLES[index]
	var out := {}
	var override: Dictionary = style.get("override", {})
	for role: String in BASE:
		if override.has(role):
			out[role] = Color(override[role])
			continue
		var c := Color(BASE[role])
		out[role] = Color.from_hsv(c.h, clampf(c.s * float(style.sat), 0.0, 1.0),
				clampf(c.v * float(style.val), 0.0, 1.0))
	return out


## Rampa de cada color (sombra fría, medio, luz cálida) para la paleta limitada del estilo píxel.
static func ramp(colors: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	var add := func(c: Color) -> void:
		var v := Vector3(c.r, c.g, c.b)
		for other in out:
			if other.distance_to(v) < 0.085:
				return
		if out.size() < 96:
			out.append(v)
	for role: String in ["skin", "hair_alt", "grass_light", "metal", "grass", "hair", "cloth", "leaves_red", "water", "rock", "dirt", "wood",
			"leaves", "wall", "roof", "gold", "accent", "moss", "water_deep", "leather"]:
		var c: Color = colors[role]
		add.call(c)
		add.call(Color(c.r * 0.62, c.g * 0.62, c.b * 0.78))
		add.call(Color(c.r * 0.38, c.g * 0.36, c.b * 0.58))
		add.call(Color(minf(c.r * 1.2 + 0.06, 1.0), minf(c.g * 1.15 + 0.05, 1.0), c.b * 1.05))
	var roof: Color = colors.roof  # el faldón al sol: sin este tono cae al color de la tierra
	add.call(Color(minf(roof.r * 1.35, 1.0), roof.g * 1.45, roof.b * 1.6))
	for role: String in ["foam", "pupil", "flower_white", "flower_yellow", "fx_core", "fx", "glow", "eye_white"]:
		add.call(colors[role])
	return out
