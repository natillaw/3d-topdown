extends RefCounted
## Iconos de objetos dibujados por código: la silueta dice qué es; el color, de qué está hecho.

const GearLook := preload("res://client/gear_look.gd")

## Siluetas en una cuadrícula de 0 a 100. Cada icono es una lista de [color, puntos]: "m" material, "d" su sombra,
## "h" acero, "w" madera, "g" oro.
const SHAPES := {
	"head": [["m", [22,70, 22,38, 34,20, 50,15, 66,20, 78,38, 78,70, 64,82, 36,82]], ["d", [30,46, 70,46, 70,58, 55,58, 55,76, 45,76, 45,58, 30,58]]],
	"hood": [["m", [18,84, 24,44, 38,20, 56,12, 72,28, 82,52, 84,84, 66,76, 34,76]], ["d", [34,74, 36,48, 50,34, 64,48, 66,74]]],
	"shoulders": [["m", [6,66, 10,40, 26,28, 44,34, 46,58, 28,54]], ["m", [94,66, 90,40, 74,28, 56,34, 54,58, 72,54]], ["d", [10,66, 28,56, 46,60, 44,70, 28,66, 12,76]], ["d", [90,66, 72,56, 54,60, 56,70, 72,66, 88,76]]],
	"chest": [["m", [14,30, 34,14, 42,24, 58,24, 66,14, 86,30, 76,48, 70,42, 70,86, 30,86, 30,42, 24,48]], ["d", [30,68, 70,68, 70,76, 30,76]]],
	"robe": [["m", [14,34, 36,12, 50,26, 64,12, 86,34, 76,46, 68,40, 82,90, 18,90, 32,40, 24,46]], ["d", [46,30, 54,30, 58,90, 42,90]]],
	"legs": [["m", [28,14, 72,14, 78,88, 58,88, 50,42, 42,88, 22,88]], ["d", [28,14, 72,14, 73,26, 27,26]]],
	"skirt": [["m", [34,16, 66,16, 84,86, 16,86]], ["d", [34,16, 66,16, 68,28, 32,28]]],
	"feet": [["m", [20,16, 42,16, 42,60, 56,68, 58,84, 18,84]], ["m", [54,16, 76,16, 76,60, 90,68, 92,84, 52,84, 52,64, 54,60]], ["d", [18,76, 58,76, 58,84, 18,84]], ["d", [52,76, 92,76, 92,84, 52,84]]],
	"sword": [["h", [74,8, 90,10, 92,26, 42,76, 24,58]], ["g", [14,54, 22,46, 54,78, 46,86]], ["w", [28,64, 36,72, 18,90, 10,82]]],
	"dagger": [["h", [68,18, 82,18, 82,32, 46,68, 32,54]], ["g", [22,52, 30,44, 56,70, 48,78]], ["w", [32,60, 40,68, 22,86, 14,78]]],
	"mace": [["w", [54,38, 62,46, 22,90, 12,80]], ["h", [58,12, 74,8, 92,26, 88,42, 72,52, 48,28]]],
	"staff": [["w", [68,26, 76,34, 24,92, 14,84]], ["g", [60,14, 76,6, 94,22, 86,40, 72,42, 58,28]], ["m", [68,18, 82,18, 82,32, 68,32]]],
	"bow": [["w", [30,8, 66,20, 84,48, 72,76, 34,94, 38,84, 64,70, 72,48, 58,28, 28,18]], ["h", [28,10, 33,10, 39,90, 34,92]]],
	"shield": [["m", [18,16, 50,10, 82,16, 80,54, 50,92, 20,54]], ["g", [44,22, 56,22, 56,70, 50,78, 44,70]]],
	"tome": [["m", [20,14, 78,14, 78,86, 20,86]], ["d", [20,14, 32,14, 32,86, 20,86]], ["g", [46,38, 62,38, 62,56, 46,56]]],
	"quiver": [["m", [34,34, 66,34, 58,92, 42,92]], ["w", [38,10, 43,10, 46,34, 41,34]], ["w", [50,6, 55,6, 54,34, 49,34]], ["w", [62,12, 67,13, 60,34, 55,34]]],
	"back": [["m", [34,12, 66,12, 76,40, 88,88, 62,80, 50,90, 36,80, 12,88, 24,40]], ["g", [34,12, 66,12, 66,22, 34,22]]],
}
const DYES := {"ring": Color("e8b136"), "back": Color("8c3a3a"), "weapon": Color("a9b5c8"), "offhand": Color("7a4829")}
const GLYPHS := {"sword": ["sword", "cleaver", "claymore", "tajanombres"], "dagger": ["dagger", "knife", "stiletto", "colmillo", "gauche"],
	"mace": ["mace", "hammer"], "staff": ["staff", "wand"], "bow": ["bow"], "tome": ["tome"], "quiver": ["quiver"],
	"hood": ["hood", "veil", "bandana", "kerchief", "band", "tie", "hat", "cap"], "robe": ["robe", "dress", "kimono", "tunic", "blouse"], "skirt": ["skirt"]}


static func glyph(id: String, slot: String) -> String:
	var wanted: Array = {"weapon": ["sword", "dagger", "mace", "staff", "bow"], "offhand": ["dagger", "tome", "quiver"],
			"head": ["hood"], "chest": ["robe"], "legs": ["skirt"]}.get(slot, [])
	for name: String in wanted:
		for word: String in GLYPHS[name]:
			if id.contains(word):
				return name
	return {"weapon": "sword", "offhand": "shield"}.get(slot, slot)


static func color(id: String, slot: String) -> Color:
	var material := GearLook.material_of(id)
	if not material.is_empty():
		return Color(String(GearLook.data()["materials"][material]["paint"]["acero"]))
	if slot == "ring":
		var tint := ItemCatalog.tint(id)
		return tint if tint != Color.WHITE else DYES["ring"]
	return DYES.get(slot, Color("a9b5c8"))


static func draw(on: CanvasItem, rect: Rect2, id: String, slot: String, alpha := 1.0) -> void:
	var main := color(id, slot)
	var tones := {"m": main, "d": main.darkened(0.4), "h": Color("c3ccdc"), "w": Color("8a5530"), "g": Color("e8b136")}
	var shape := glyph(id, slot)
	if shape == "ring":
		var center := rect.get_center() + Vector2(0, rect.size.y * 0.06)
		var radius := rect.size.x * 0.27
		on.draw_arc(center, radius, 0.0, TAU, 32, Color("2e141c", alpha), rect.size.x * 0.17, true)
		on.draw_arc(center, radius, 0.0, TAU, 32, Color(Color("e8b136"), alpha), rect.size.x * 0.11, true)
		on.draw_circle(center + Vector2(0, -radius), rect.size.x * 0.12, Color(main, alpha))
		return
	for part: Array in SHAPES[shape]:
		var points := PackedVector2Array()
		var raw: Array = part[1]
		for i in range(0, raw.size(), 2):
			points.append(rect.position + Vector2(raw[i], raw[i + 1]) / 100.0 * rect.size)
		on.draw_colored_polygon(points, Color(tones[part[0]], alpha))
		points.append(points[0])
		on.draw_polyline(points, Color(Color("2e141c"), alpha), 1.5, true)
