class_name ArtFx
extends Node3D
## Efectos pintados de combate. Uso:  var fx := ArtFx.new(); add_child(fx); fx.impact(punto, "berserker")
##
## Un solo material y una sola malla para todos; las piezas se reciclan (solo se crean al crecer la reserva).
## `ramp`: nombre de RAMPS o un Array [núcleo, medio, borde] de Color. Posiciones y radios en metros;
## `dir` es un vector en el plano del suelo. Las funciones que duran devuelven un identificador para stop().

const SHADER := preload("res://client/art/fx/fx.gdshader")
const MAX_PIECES := 160
const MAX_TRAILS := 8
const GROUND := 0.04  # altura de las marcas sobre el suelo

enum Shape { SLASH, TRAIL, IMPACT, DUST, CRACKS, RING, AURA, BLOOD, BLOCK, PARRY, VULNERABLE,
		CIRCLE, CONE, LINE, DROP, THRUST }

## Rampas [núcleo, medio, borde], con roles de ArtKit.PALETTE.
const RAMPS := {
	"steel": ["foam", "metal", "metal_dark"],       # golpe normal del guerrero
	"berserker": ["flower_red", "blood", "blood_dark"],
	"muro": ["fx_core", "gold", "metal_dark"],      # acero y oro
	"knight": ["eye_white", "holy", "holy_deep"],
	"gold": ["fx_core", "gold", "leather"],          # remate, crítico, mejora
	"fire": ["fx_core", "fx", "accent"],
	"hurt": ["flower_red", "accent", "blood_dark"],
	"danger": ["flower_yellow", "fx", "accent"],     # avisos de ataque enemigo
	"dust": ["wall", "dirt", "wood"],
	"ground": ["fx", "leather", "wood"],            # grietas
	"blood": ["accent", "blood", "blood_dark"],
}

class Piece:
	var node: MeshInstance3D
	var id := 0
	var age := 0.0
	var life := 0.0          # 0 = libre
	var shape := 0
	var arg := 0.0
	var seed := 0.0
	var velocity := Vector3.ZERO
	var gravity := 0.0
	var follow: Node3D
	var offset := Vector3.ZERO
	var animate_arg := false  # el argumento es el tiempo transcurrido (aura, marca)


class Trail:
	var node: MeshInstance3D
	var mesh := ImmediateMesh.new()
	var id := 0
	var segment: Callable     # devuelve [base, punta] en coordenadas del mundo
	var left := 0.0
	var samples: Array = []   # [edad, base, punta]


var _pieces: Array[Piece] = []
var _trails: Array[Trail] = []
var _next := 0
var _next_id := 1
var _quad := QuadMesh.new()
var _material := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()  # solo presentación
## Base de la cámara fija del juego: hacia ella miran los efectos "de pie".
var view_basis := Basis(Vector3.UP, deg_to_rad(45.0)) * Basis(Vector3.RIGHT, deg_to_rad(-35.264))


func _init() -> void:
	process_priority = 900  # después de que las animaciones muevan la espada
	_quad.size = Vector2(2, 2)
	_material.shader = SHADER
	_material.set_shader_parameter("brush_tex", ArtKit.brush_texture())
	_material.render_priority = 1


# --- Efectos ---------------------------------------------------------------

## Media luna a la altura de `center` que barre `arc` grados hacia `dir`. `reverse`: de derecha a
## izquierda. `tilt` inclina el plano (radianes). arc = 360 para el torbellino.
func slash(center: Vector3, dir: Vector3, radius: float, arc := 120.0, ramp: Variant = "steel",
		reverse := false, tilt := 0.0, seconds := 0.28) -> int:
	var basis := _flat(dir) * Basis(Vector3.FORWARD, tilt)
	if reverse:
		basis = basis * Basis.from_scale(Vector3(-1, 1, 1))
	return _spawn(Shape.SLASH, center, basis, radius, seconds, ramp, deg_to_rad(arc)).id


## Estocada: punta pintada desde `from` hasta `reach` metros en `dir`.
func thrust(from: Vector3, dir: Vector3, reach: float, ramp: Variant = "steel", width := 0.45, seconds := 0.25) -> int:
	var basis := _flat(dir)
	var piece := _spawn(Shape.THRUST, from + dir.normalized() * reach * 0.5, basis, 1.0, seconds, ramp)
	piece.node.basis = basis * Basis.from_scale(Vector3(width, reach * 0.5, 1))
	return piece.id


## Impacto de golpe: estrella y esquirlas. `scale` 1 = golpe normal, 1.6 = crítico.
func impact(at: Vector3, ramp: Variant = "gold", scale := 1.0) -> void:
	var near := at + view_basis.z * 0.6  # por delante del cuerpo (cámara ortogonal: no cambia de tamaño)
	_spawn(Shape.IMPACT, near, view_basis, 0.6 * scale, 0.22 * sqrt(scale), ramp)
	_drops(near, ramp, int(7 * scale), 4.0 * scale, 0.09 * scale, 0.28, 9.0)


## Polvo a ras de suelo (pisada, aterrizaje, embestida).
func dust(at: Vector3, scale := 1.0, ramp: Variant = "dust", count := 4) -> void:
	for i in count:
		var side := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU)
		var piece := _spawn(Shape.DUST, at + side * 0.25 * scale + Vector3.UP * 0.18 * scale + view_basis.z * 0.2,
				view_basis, _rng.randf_range(0.22, 0.38) * scale, _rng.randf_range(0.35, 0.6), ramp)
		piece.velocity = side * 1.1 * scale + Vector3.UP * 0.35


## Suelo agrietado de `radius` metros (pisotón, remate pesado).
func cracks(at: Vector3, radius: float, ramp: Variant = "ground", seconds := 1.6) -> void:
	_spawn(Shape.CRACKS, Vector3(at.x, at.y + GROUND, at.z), _flat_random(), radius, seconds, ramp)


## Onda que crece hasta `radius` metros, con polvo si se pide.
func shockwave(at: Vector3, radius: float, ramp: Variant = "gold", seconds := 0.4, with_dust := true) -> void:
	_spawn(Shape.RING, Vector3(at.x, at.y + GROUND * 2.0, at.z), _flat_random(), radius, seconds, ramp)
	if with_dust:
		for i in 8:
			var side := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0 + _rng.randf() * 0.4)
			dust(at + side * radius * 0.7, 0.8, "dust", 1)


## Aura de mejora: llamaradas a los lados y un anillo a los pies. Sigue a `target`. Con `low`, llamas bajas, finas y
## por detrás: para mejoras largas, que no tapen las piernas.
func aura(target: Node3D, ramp: Variant = "gold", seconds := 2.0, scale := 1.0, low := false) -> int:
	var piece := _spawn(Shape.AURA, target.global_position, view_basis, 1.0, seconds, ramp)
	piece.node.basis = view_basis * Basis.from_scale((Vector3(0.95, 0.7, 1) if low else Vector3(0.8, 1.25, 1)) * scale)
	piece.follow = target
	piece.offset = Vector3.UP * (0.6 if low else 1.05) * scale + view_basis.z * (-0.3 if low else 0.5)
	piece.animate_arg = true
	var ring := _spawn(Shape.RING, target.global_position, _flat_random(), 0.9 * scale, 0.5, ramp)
	ring.follow = target
	ring.offset = Vector3.UP * GROUND
	ring.id = piece.id
	_place(piece)
	return piece.id


## Sangre: gotas y una mancha en el suelo que dura `seconds`.
func blood(at: Vector3, ramp: Variant = "blood", scale := 1.0, ground_y := 0.0, seconds := 4.0) -> void:
	_spawn(Shape.BLOOD, Vector3(at.x + _rng.randf_range(-0.2, 0.2), ground_y + GROUND * 0.5,
			at.z + _rng.randf_range(-0.2, 0.2)), _flat_random(), 0.7 * scale, seconds, ramp)
	_drops(at + view_basis.z * 0.5, ramp, int(8 * scale), 2.6 * scale, 0.1 * scale, 0.4, 12.0)


## Golpe parado: escudo pintado en el lado `dir` (hacia el atacante).
func block(at: Vector3, dir: Vector3, ramp: Variant = "knight", scale := 1.0) -> void:
	var near := at + dir.normalized() * 0.55 + view_basis.z * 0.5
	_spawn(Shape.BLOCK, near, view_basis, 0.7 * scale, 0.35, ramp)
	_drops(near, ramp, 8, 3.5, 0.08 * scale, 0.3, 9.0)


## Parry: destello en cruz, anillo y lluvia de chispas.
func parry(at: Vector3, dir: Vector3, ramp: Variant = "gold", scale := 1.0) -> void:
	var near := at + dir.normalized() * 0.55 + view_basis.z * 0.8
	_spawn(Shape.PARRY, near, view_basis, 1.25 * scale, 0.4, ramp)
	_drops(near, ramp, 16, 6.5, 0.1 * scale, 0.4, 9.0)


## Marca de "enemigo abierto": sobre la cabeza y en el suelo, hasta `seconds` o stop().
func vulnerable(target: Node3D, seconds := 2.0, ramp: Variant = "danger", height := 2.25) -> int:
	var mark := _spawn(Shape.VULNERABLE, target.global_position, view_basis, 0.42, seconds, ramp)
	mark.follow = target
	mark.offset = Vector3.UP * height + view_basis.z * 0.6
	mark.animate_arg = true
	var floor_mark := _spawn(Shape.VULNERABLE, target.global_position, _flat(Vector3.FORWARD), 0.85, seconds, ramp)
	floor_mark.follow = target
	floor_mark.offset = Vector3.UP * GROUND
	floor_mark.animate_arg = true
	floor_mark.id = mark.id
	_place(mark)
	_place(floor_mark)
	return mark.id


## Aviso en el suelo; se llena en `seconds`.
func telegraph_circle(center: Vector3, radius: float, seconds: float, ramp: Variant = "danger") -> int:
	return _spawn(Shape.CIRCLE, center + Vector3.UP * GROUND, _flat(Vector3.FORWARD), radius, seconds, ramp).id


func telegraph_cone(apex: Vector3, dir: Vector3, reach: float, arc: float, seconds: float, ramp: Variant = "danger") -> int:
	return _spawn(Shape.CONE, apex + Vector3.UP * GROUND, _flat(dir), reach, seconds, ramp, deg_to_rad(arc)).id


func telegraph_line(from: Vector3, dir: Vector3, length: float, width: float, seconds: float, ramp: Variant = "danger") -> int:
	var basis := _flat(dir)
	var center := from + dir.normalized() * length * 0.5 + Vector3.UP * GROUND
	var piece := _spawn(Shape.LINE, center, basis, 1.0, seconds, ramp, width * 0.5)
	piece.node.basis = basis * Basis.from_scale(Vector3(width * 0.5, length * 0.5, 1))
	return piece.id


## Estela que sigue un filo durante `seconds`. `segment` devuelve [base, punta] en el mundo.
func trail(segment: Callable, ramp: Variant = "steel", seconds := 0.3) -> int:
	var found: Trail = null
	for candidate in _trails:
		if candidate.left <= 0.0 and candidate.samples.is_empty():
			found = candidate
			break
	if found == null and _trails.size() < MAX_TRAILS:
		found = Trail.new()
		found.node = _instance(found.mesh)
		found.node.custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 60, 400))
		_trails.append(found)
	if found == null:
		found = _trails[0]
		found.samples.clear()
	found.segment = segment
	found.left = seconds
	found.id = _id()
	_paint(found.node, ramp, Shape.TRAIL, 0.0, 0.0, _rng.randf())
	return found.id


## Estela del arma que `fighter` lleva en la mano (la de arm()). Devuelve 0 si no lleva.
func sword_trail(fighter: HumanoidRig, ramp: Variant = "steel", seconds := 0.3, length := 1.0) -> int:
	for child in fighter.skeleton.get_children():
		if child is BoneAttachment3D:
			for blade: MeshInstance3D in child.find_children("*", "MeshInstance3D", true, false):
				var box := blade.mesh.get_aabb()
				var axis := box.get_longest_axis_index()
				var tip := box.get_center()
				tip[axis] = box.end[axis] if absf(box.end[axis]) > absf(box.position[axis]) else box.position[axis]
				var base := tip * 0.45
				return trail(func() -> Array:
						if not is_instance_valid(blade):
							return []
						var xf := blade.global_transform
						var from := xf * base
						return [from, from.lerp(xf * tip, length * 1.1)], ramp, seconds)
	return 0


## Termina un efecto antes de tiempo.
func stop(id: int) -> void:
	for piece in _pieces:
		if piece.id == id and piece.life > 0.0:
			_free_piece(piece)
	for item in _trails:
		if item.id == id:
			item.left = 0.0


# --- Interior ----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(delta)


## Avanza los efectos `delta` segundos (normalmente solo; las láminas lo llaman a mano).
func advance(delta: float) -> void:
	for piece in _pieces:
		if piece.life <= 0.0:
			continue
		piece.age += delta
		if piece.age >= piece.life or (piece.follow != null and not is_instance_valid(piece.follow)):
			_free_piece(piece)
			continue
		if piece.velocity != Vector3.ZERO or piece.gravity != 0.0:
			piece.velocity.y -= piece.gravity * delta
			piece.node.position += piece.velocity * delta
			if piece.shape == Shape.DUST:
				piece.velocity *= pow(0.04, delta)
		if piece.follow != null:
			_place(piece)
		var t := piece.age / piece.life
		# El anillo de un aura dura poco aunque el aura siga.
		piece.node.set_instance_shader_parameter("data", Vector4(piece.shape, t,
				piece.age if piece.animate_arg else piece.arg, piece.seed))
	for item in _trails:
		_update_trail(item, delta)


func _update_trail(item: Trail, delta: float) -> void:
	const KEEP := 0.1
	for sample: Array in item.samples:
		sample[0] += delta
	while not item.samples.is_empty() and item.samples[0][0] > KEEP:
		item.samples.pop_front()
	if item.left > 0.0:
		item.left -= delta
		var ends: Array = item.segment.call()
		if not ends.is_empty():
			# Un salto grande es un cambio de animación, no un barrido: no se une.
			if not item.samples.is_empty() and (item.samples[-1][2] as Vector3).distance_to(ends[1]) > 1.9:
				item.samples.clear()
			item.samples.append([0.0, ends[0], ends[1]])
	item.mesh.clear_surfaces()
	if item.samples.size() < 2:
		if item.left <= 0.0:
			item.samples.clear()
		return
	item.mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var count := item.samples.size()
	for i in count - 1:
		# Curva suave entre fotogramas: un tajo rápido da pocas muestras.
		var a: Array = item.samples[maxi(i - 1, 0)]
		var b: Array = item.samples[i]
		var c: Array = item.samples[i + 1]
		var d: Array = item.samples[mini(i + 2, count - 1)]
		for step in (5 if i == count - 2 else 4):
			var f := step / 4.0
			var age: float = lerpf(b[0], c[0], f) / KEEP
			for end in [1, 2]:
				item.mesh.surface_set_uv(Vector2(age, end - 1))
				item.mesh.surface_add_vertex((b[end] as Vector3).cubic_interpolate(c[end], a[end], d[end], f))
	item.mesh.surface_end()


func _drops(at: Vector3, ramp: Variant, count: int, speed: float, size: float, life: float, gravity: float) -> void:
	for i in count:
		var dir := (view_basis.x * _rng.randf_range(-1, 1) + view_basis.y * _rng.randf_range(-0.4, 1)).normalized()
		var basis := Basis(view_basis.z, atan2(dir.dot(view_basis.y), dir.dot(view_basis.x))) * view_basis
		var piece := _spawn(Shape.DROP, at, basis, 1.0, life * _rng.randf_range(0.7, 1.2), ramp)
		piece.node.basis = basis * Basis.from_scale(Vector3(size * _rng.randf_range(1.2, 2.2), size * 0.6, 1))
		piece.velocity = dir * speed * _rng.randf_range(0.5, 1.0)
		piece.gravity = gravity


func _spawn(shape: int, at: Vector3, basis: Basis, radius: float, life: float, ramp: Variant, arg := 0.0) -> Piece:
	var piece: Piece = null
	for candidate in _pieces:
		if candidate.life <= 0.0:
			piece = candidate
			break
	if piece == null and _pieces.size() < MAX_PIECES:
		piece = Piece.new()
		piece.node = _instance(_quad)
		_pieces.append(piece)
	if piece == null:  # reserva llena: se reutiliza en orden
		piece = _pieces[_next % MAX_PIECES]
		_next += 1
	piece.id = _id()
	piece.age = 0.0
	piece.life = maxf(life, 0.01)
	piece.shape = shape
	piece.arg = arg
	piece.seed = _rng.randf()
	piece.velocity = Vector3.ZERO
	piece.gravity = 0.0
	piece.follow = null
	piece.animate_arg = false
	piece.node.transform = Transform3D(basis * Basis.from_scale(Vector3.ONE * radius), at)
	piece.node.visible = true
	_paint(piece.node, ramp, shape, 0.0, arg, piece.seed)
	return piece


func _instance(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.top_level = true
	return node


func _paint(node: MeshInstance3D, ramp: Variant, shape: int, t: float, arg: float, seed: float) -> void:
	var colors: Array = RAMPS[ramp] if ramp is String else ramp
	var names := ["core_color", "mid_color", "edge_color"]
	for i in 3:
		var color: Color = ArtKit.PALETTE[colors[i]] if colors[i] is String else colors[i]
		var linear := color.srgb_to_linear()
		node.set_instance_shader_parameter(names[i], Vector4(linear.r, linear.g, linear.b, 1.0))
	node.set_instance_shader_parameter("data", Vector4(shape, t, arg, seed))


func _place(piece: Piece) -> void:
	piece.node.position = piece.follow.global_position + piece.offset


func _free_piece(piece: Piece) -> void:
	piece.life = 0.0
	piece.follow = null
	piece.node.visible = false


func _id() -> int:
	_next_id += 1
	return _next_id


## Plano tumbado con +y del dibujo mirando hacia `dir`.
func _flat(dir: Vector3) -> Basis:
	var forward := Vector3(dir.x, 0, dir.z)
	forward = Vector3.FORWARD if forward.length_squared() < 0.0001 else forward.normalized()
	return Basis(forward.cross(Vector3.UP), forward, Vector3.UP)


func _flat_random() -> Basis:
	return _flat(Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU))
