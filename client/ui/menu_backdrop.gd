extends Control
## Fondo del menú dibujado a mano: cielo nocturno, montañas y la Torre. Se dibuja una sola vez.


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var w := size.x
	var h := size.y
	_band(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
			Color(0.020, 0.030, 0.075), Color(0.11, 0.17, 0.31))
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for i in 110:
		var at := Vector2(random.randf() * w, random.randf() * h * 0.62)
		draw_circle(at, random.randf_range(0.6, 1.5), Color(1, 1, 1, random.randf_range(0.15, 0.65)), true, -1.0, true)
	var moon := Vector2(w * 0.83, h * 0.19)
	for i in 4:
		draw_circle(moon, 74.0 - i * 11.0, Color(1.0, 0.90, 0.66, 0.035), true, -1.0, true)
	draw_circle(moon, 34.0, Color(0.98, 0.92, 0.74), true, -1.0, true)
	_ridge(h * 0.66, 70.0, Color(0.075, 0.115, 0.22), 3)
	_tower(Vector2(w * 0.17, h * 0.86), h)
	_ridge(h * 0.80, 55.0, Color(0.045, 0.072, 0.135), 11)
	_ridge(h * 0.93, 30.0, Color(0.022, 0.037, 0.070), 29)


func _band(points: PackedVector2Array, top: Color, bottom: Color) -> void:
	draw_polygon(points, PackedColorArray([top, top, bottom, bottom]))


func _ridge(base: float, height: float, color: Color, seed_value: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var points := PackedVector2Array([Vector2(0, size.y)])
	for i in 17:
		points.append(Vector2(size.x * i / 16.0, base - (random.randf() if i % 2 == 1 else random.randf() * 0.25) * height))
	points.append(Vector2(size.x, size.y))
	draw_colored_polygon(points, color)


func _tower(foot: Vector2, h: float) -> void:
	var color := Color(0.040, 0.062, 0.120)
	var y := foot.y
	var half := 66.0
	for i in 6:
		var tall := h * 0.105
		draw_colored_polygon(PackedVector2Array([Vector2(foot.x - half, y), Vector2(foot.x - half * 0.86, y - tall),
				Vector2(foot.x + half * 0.86, y - tall), Vector2(foot.x + half, y)]), color)
		draw_rect(Rect2(foot.x - half * 0.98, y - tall - 5.0, half * 1.96, 7.0), color)
		if i > 0:
			draw_rect(Rect2(foot.x - 3.0 + (i % 3 - 1) * 14.0, y - tall * 0.62, 6.0, 12.0), Color(1.0, 0.72, 0.30, 0.85))
		y -= tall
		half *= 0.84
	draw_colored_polygon(PackedVector2Array([Vector2(foot.x - half, y - 4), Vector2(foot.x, y - h * 0.10),
			Vector2(foot.x + half, y - 4)]), color)
