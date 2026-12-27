class_name BladeTrail
extends RefCounted
## Estela pegada a la hoja de un Fighter. Lee la pose ya compuesta de cada cuadro y rellena el arco entre cuadros girando
## alrededor de la mano, así que un tajo de cinco cuadros se ve redondo. Se pinta con el material de ArtFx.

const KEEP := 0.1      # segundos que tarda en borrarse
const BASE := 0.45     # la cinta va de aquí (parte de la hoja) a la punta
const ARC_STEP := 0.12 # radianes entre dos cortes de la cinta

var left := 0.0
var _fighter: Fighter
var _node: MeshInstance3D
var _mesh := ImmediateMesh.new()
var _samples: Array = []  # [edad, mano, dirección, largo]


func _init(fighter: Fighter, art: ArtFx) -> void:
	_fighter = fighter
	_node = art._instance(_mesh)
	_node.custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 60, 400))


func start(art: ArtFx, ramp: Variant, seconds: float) -> void:
	left = seconds
	art._paint(_node, ramp, ArtFx.Shape.TRAIL, 0.0, 0.0, randf())


func advance(delta: float) -> void:
	for sample: Array in _samples:
		sample[0] += delta
	while not _samples.is_empty() and _samples[0][0] > KEEP:
		_samples.pop_front()
	if left > 0.0 and is_instance_valid(_fighter):
		left -= delta
		var blade := _fighter.blade()
		_samples.append([0.0, blade[0], blade[1].normalized(), blade[1].length()])
	_mesh.clear_surfaces()
	if _samples.size() < 2:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _samples.size() - 1:
		var from: Array = _samples[i]
		var to: Array = _samples[i + 1]
		var turn := (from[2] as Vector3).angle_to(to[2])
		var steps := 1 + int(turn / ARC_STEP)
		var last := i == _samples.size() - 2
		for step in steps + int(last):
			var f := float(step) / steps
			var hand: Vector3 = (from[1] as Vector3).lerp(to[1], f)
			var dir: Vector3 = (from[2] as Vector3).slerp(to[2], f) if turn < 3.1 else to[2]
			var reach: float = lerpf(from[3], to[3], f)
			var age: float = lerpf(from[0], to[0], f) / KEEP
			_mesh.surface_set_uv(Vector2(age, 0))
			_mesh.surface_add_vertex(hand + dir * reach * BASE)
			_mesh.surface_set_uv(Vector2(age, 1))
			_mesh.surface_add_vertex(hand + dir * reach * 1.05)
	_mesh.surface_end()
