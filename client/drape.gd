class_name Drape
extends Node3D
## Tela que cuelga y sigue el movimiento, en `SPANS` tramos que se abren hacia abajo: capas y colas. Es la capa del
## capitán de los bandidos (rama `bandido`, BanditLook.Cape) como pieza suelta, para que la usen los dos.
## Se crea con quien la lleva y su largo, y se cuelga de un hueso con su borde de arriba en el origen del nodo.

const SPANS := 3

var wearer: Node3D
var lift := 0.05  # cuánto se separa de la espalda en reposo (más si hay falda debajo)
var span := 0.0  # largo de cada tramo, en metros del personaje en reposo
var _parts: Array[MeshInstance3D] = []
var _bend: Array[float] = []
var _last := Vector3.INF
var _velocity := Vector3.ZERO
var _time := 0.0

func _init(of: Node3D, cloth: Material, top: float, bottom: float, length: float) -> void:
	wearer = of
	span = length / SPANS
	process_priority = 100  # con la pose del cuadro ya puesta
	for i in SPANS:
		var part := MeshInstance3D.new()
		part.mesh = _panel(lerpf(top, bottom, i / float(SPANS)), lerpf(top, bottom, (i + 1.0) / SPANS))
		part.material_override = cloth
		part.top_level = true
		add_child(part)
		_parts.append(part)
		_bend.append(0.12)

## Un tramo de dos caras, colgando desde su borde de arriba, con tres pliegues para que no parezca una tabla.
func _panel(upper: float, lower: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)  # caras planas: cada pliegue coge la luz a su manera
	var folds := [[-0.5, 0.05], [-0.22, -0.035], [0.0, 0.025], [0.24, -0.04], [0.5, 0.05]]
	for f in folds.size() - 1:
		var left: Array = folds[f]
		var right: Array = folds[f + 1]
		var quad := [Vector3(left[0] * upper, 0.012, left[1] * upper), Vector3(right[0] * upper, 0.012, right[1] * upper),
				Vector3(right[0] * lower, -span, right[1] * lower), Vector3(left[0] * lower, -span, left[1] * lower)]
		for order: Array in [[0, 1, 2, 0, 2, 3], [2, 1, 0, 3, 2, 0]]:
			for i: int in order:
				tool.set_color(Color.WHITE)
				tool.set_uv(Vector2(quad[i].x, quad[i].y))
				tool.add_vertex(quad[i])
	tool.generate_normals()
	return tool.commit()

func _process(delta: float) -> void:
	if delta <= 0.0 or not is_inside_tree():
		return
	var at := global_position
	var moved := (at - _last) / delta if _last != Vector3.INF else Vector3.ZERO
	if moved.length() > 25.0:  # reaparece en otro sitio
		moved = Vector3.ZERO
	_last = at
	_velocity = _velocity.lerp(moved, minf(1.0, 8.0 * delta))
	_time += delta
	var ahead := global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length() > 0.01 else wearer.global_basis.z.normalized()
	var yaw := Basis.looking_at(-ahead)
	var grow := wearer.global_basis.get_scale()
	var speed := _velocity.dot(ahead)
	# Si lo que cuelga no cabe hasta el suelo (agachado), la capa se tiende hacia atrás.
	var room := clampf((at.y - wearer.global_position.y - 0.04) / (span * SPANS * grow.y), 0.0, 1.0)
	var floor_bend := acos(room)
	var joint := at
	for i in SPANS:
		var share := (i + 1.0) / SPANS
		var flutter := sin(_time * 7.0 - i * 1.4) * (0.02 + 0.03 * minf(absf(speed), 4.0)) * share
		var target := lift + i * 0.13 + clampf(speed * 0.24, -0.1, 1.1) * share + clampf(-_velocity.y * 0.1, 0.0, 0.8) * share + flutter
		target = clampf(maxf(target, floor_bend * (0.75 + 0.25 * i)), 0.04, 1.5)
		# Cada tramo llega con retraso respecto al de arriba: así ondea.
		_bend[i] = lerpf(_bend[i], target, minf(1.0, (13.0 - i * 3.5) * delta))
		var turn := yaw * Basis(Vector3.RIGHT, _bend[i])
		_parts[i].global_transform = Transform3D(turn.scaled_local(grow), joint)
		joint += turn * Vector3(0, -span * grow.y, 0)
