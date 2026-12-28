extends ClassFx
## Efectos del mago: los orbes que giran a su alrededor, el muro de hielo, el vórtice, el meteoro, el rayo y la cadena.
## Azul arcano y hielo; el fuego, solo en el meteoro. Solo dibuja lo que cuenta el servidor (view["kit"]).
## Pocas piezas y materiales compartidos: nada de nubes de partículas.

const PX := 1.0 / 40.0
const DRY_BELOW := 20.0
const CHAIN_WIDTH := 0.34   # tronco del primer salto, en metros (la capa oscura mide el doble)
const CHAIN_OPEN := 1.6     # sobre un abierto
const CHAIN_SECONDS := 0.4
## [ancho, color, hacia la cámara, orden de pintado]
const BOLT_LAYERS := [[2.1, Color(0.07, 0.12, 0.55, 0.85), 0.0, 1], [1.15, Color(0.33, 0.72, 1.0, 0.95), 0.01, 2],
		[0.5, Color(1.0, 1.0, 1.0, 1.0), 0.02, 3]]
const ORB_HEIGHT := 1.2
const ORB_RADIUS := 0.62
const ARCANE := [Color("f2fdff"), Color("63c8ff"), Color("2b4fc4")]  # núcleo, medio, borde
const FADED := [Color("c3ccd8"), Color("7d8aa0"), Color("4a5468")]  # dardo flojo
const FROST := [Color("ffffff"), Color("a9dcff"), Color("4b86c9")]
const RAY_CHARGE := 0.84  # segundos desde que alza el bastón hasta la carga completa
const CRYSTAL := 0.83     # dónde está el cristal, como parte del largo del bastón desde la mano
const EMERGE := 0.14      # segundos en que un dardo pasa de la mano al camino que dice el servidor
## Rayo según los orbes gastados (0, 1, 2, 3): grosor en m, segundos, fogonazo y sacudida.
const RAY_WIDTH := [0.24, 0.46, 0.76, 1.15]
const RAY_SECONDS := [0.24, 0.3, 0.38, 0.48]
const RAY_FLASH := [0.55, 0.85, 1.2, 1.7]
const RAY_SHAKE := [0.03, 0.06, 0.1, 0.17]

## Lo plano y pintado del mago (llama, mancha, rayo, orbe): una malla cuadrada y un solo material.
const PAINT_CODE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D brush_tex : filter_linear_mipmap, repeat_enable;
instance uniform vec4 core : source_color = vec4(1.0);
instance uniform vec4 mid : source_color = vec4(1.0);
instance uniform vec4 edge : source_color = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 data = vec4(0.0); // x forma, y opacidad, z largo/ancho del rayo, w semilla
instance uniform float melt = 0.0; // metros sobre el suelo en los que se funde; 0: sin fundido
varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	int shape = int(data.x + 0.5);
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float n = texture(brush_tex, UV * 0.6 + vec2(data.w, -TIME * 0.5)).r - 0.5;
	float heat = 0.0;
	float alpha = 0.0;
	if (shape == 0) { // llama: gota que sube y se deshilacha
		float h = (p.y + 1.0) * 0.5;
		float lick = texture(brush_tex, vec2(p.x * 0.9 + data.w * 3.1, h * 0.7 - TIME * 1.9)).r - 0.5;
		float width = 0.85 * sqrt(max(h, 0.0)) * (1.0 - h) * 1.7;
		float body = width + lick * 0.75 * h - abs(p.x + lick * 0.5 * h);
		alpha = smoothstep(-0.02, 0.05, body) * (1.0 - smoothstep(0.82, 1.0, h));
		heat = body * 1.5 + (0.45 - h) * 0.7;
	} else if (shape == 1) { // mancha suave: sombra, chamusco
		float r = length(p) + n * 0.45;
		alpha = 1.0 - smoothstep(0.35, 1.0, r);
		heat = 1.0 - r * 1.3;
	} else if (shape == 2) { // rayo: núcleo vivo, borde que se funde y puntas redondas
		float along = UV.x * (data.z + 2.0) - 1.0; // en semianchos, desde el origen
		float across = p.y;
		float d = length(vec2(max(max(-along, along - data.z), 0.0), across));
		float wave = texture(brush_tex, vec2(along * 0.09 - TIME * 3.0, across * 0.35 + data.w)).r - 0.5;
		d += wave * 0.32;
		alpha = 1.0 - smoothstep(0.45, 1.0, d);
		heat = 1.0 - d * 1.55;
	} else { // orbe: bola con brillo arriba a la izquierda, canto claro y halo
		float r = length(p);
		float ball = 1.0 - smoothstep(0.52, 0.58, r);
		float halo = (1.0 - smoothstep(0.55, 1.0, r)) * 0.4;
		alpha = max(ball, halo);
		float light = 1.0 - smoothstep(0.0, 0.3, length(p - vec2(-0.18, 0.2)));
		heat = ball * (0.3 + light * 1.2 + smoothstep(0.34, 0.56, r) * 0.25 + n * 0.3);
	}
	vec3 color = mix(edge.rgb, mid.rgb, smoothstep(0.08, 0.3, heat));
	ALBEDO = mix(color, core.rgb, smoothstep(0.55, 0.75, heat));
	ALPHA = alpha * data.y * edge.a * (melt > 0.0 ? smoothstep(0.02, melt, height) : 1.0);
}
"""
## Roca del meteoro: oscura, pintada a caras y con grietas al rojo.
const ROCK_CODE := """shader_type spatial;
render_mode unshaded;
uniform sampler2D brush_tex : filter_linear_mipmap, repeat_enable;
varying vec3 at;
varying vec3 face;

void vertex() {
	at = VERTEX;
	face = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n = texture(brush_tex, at.xy * 0.45 + at.zz * 0.25).r;
	float m = texture(brush_tex, at.zy * 0.4 + 0.37).r;
	float crack = 1.0 - smoothstep(0.02, 0.07, abs(n - m));
	float light = clamp(dot(face, normalize(vec3(-0.3, 0.9, 0.3))) * 0.5 + 0.5, 0.0, 1.0);
	vec3 stone = mix(vec3(0.05, 0.022, 0.018), vec3(0.34, 0.16, 0.09), smoothstep(0.35, 0.8, light + (n - 0.5) * 0.5));
	stone += vec3(0.55, 0.18, 0.02) * smoothstep(0.55, 0.15, light);  // el canto de abajo, al rojo
	vec3 glow = mix(vec3(1.0, 0.13, 0.01), vec3(1.0, 0.72, 0.18), smoothstep(0.6, 1.0, crack));
	ALBEDO = mix(stone, glow, crack);
}
"""
static var _paint_material: ShaderMaterial
static var _rock_material: ShaderMaterial
static var _ember_material: ShaderMaterial

static var _materials := {}
static var _meshes := {}

var _orbs: Array[Node3D] = []
var _nodes := {}   # "muro:3" -> Node3D vivo mientras el servidor lo cuente
var _seen := {}    # destellos ya dibujados
var _time := 0.0
var _shield: Node3D
var _dry: Label3D
var _charge := 0.0      # segundos cargando el rayo (0 = no carga)
var _released := 0.0    # segundos desde que soltó
var _gather: Node3D     # la luz que se junta en la punta del bastón
var _trail: Array = [[], [], []]  # sitios por los que pasó cada orbe
var _spin := 0.0                  # giro acumulado de los orbes
var _slots := [0.0, 0.0, 0.0]     # sitio de cada orbe en la rueda; se reparten sin saltar
var _born := [9.0, 9.0, 9.0]      # segundos desde que apareció cada uno
var _flying: Array = []           # dardos en el aire


func _ready() -> void:
	process_priority = 910  # después de la pose: los dardos salen de donde está la mano en este cuadro
	for i in 3:
		# El orbe y tres copias menguantes que lo siguen.
		var orb := Node3D.new()
		for j in 4:
			var ball := _quad(3.0, ARCANE, 1.0 if j == 0 else 0.5 - 0.13 * j)
			ball.top_level = true
			orb.add_child(ball)
		orb.visible = false
		add_child(orb)
		_orbs.append(orb)
	_dry = Label3D.new()
	_dry.text = "SIN MANÁ"
	_dry.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_dry.no_depth_test = true
	_dry.pixel_size = 0.005
	_dry.font_size = 44
	_dry.outline_size = 14
	_dry.modulate = Color("8fc4ff")
	_dry.outline_modulate = Color("0d1433")
	_dry.visible = false
	add_child(_dry)
	if fighter != null:
		_dress()


## Lo que lo distingue de lejos: sombrero de pico, esclavina y faldón. Cuelgan de sus huesos.
func _dress() -> void:
	var blue := ArtKit.material("holy_deep", Color(0.75, 0.75, 0.95), true)
	var dark := ArtKit.material("holy_deep", Color(0.45, 0.45, 0.68), true)
	var gold := ArtKit.material("gold", Color.WHITE, true)
	_hang("Head", hat_pieces())
	_hang("spine_03", [[_tube(0.11, 0.3, 0.19), dark, Vector3(0, 0.13, -0.01), 0.0]])
	_hang("pelvis", [[_tube(0.165, 0.3, 0.5), blue, Vector3(0, -0.19, 0), 0.0], [_tube(0.297, 0.31, 0.05), gold, Vector3(0, -0.43, 0), 0.0],
			[_tube(0.18, 0.185, 0.07), gold, Vector3(0, 0.07, 0), 0.0]])


## El sombrero del mago, también el de sus sombreros de equipo (client/wearables.gd).
static func hat_pieces() -> Array:
	var blue := ArtKit.material("holy_deep", Color(0.75, 0.75, 0.95), true)
	var dark := ArtKit.material("holy_deep", Color(0.45, 0.45, 0.68), true)
	var gold := ArtKit.material("gold", Color.WHITE, true)
	# El ala va alta y echada atrás: que no tape los ojos con la cámara desde arriba.
	return [[_tube(0.3, 0.3, 0.025), dark, Vector3(0, 0.215, -0.005), -0.16], [_tube(0.125, 0.165, 0.07), gold, Vector3(0, 0.243, -0.008), -0.16],
			[_tube(0.055, 0.14, 0.24), blue, Vector3(0, 0.382, -0.035), -0.2], [_tube(0.0, 0.058, 0.2), blue, Vector3(0, 0.567, -0.125), -0.65]]


## `pieces`: [malla, material, sitio desde el hueso en reposo, inclinación].
func _hang(bone: String, pieces: Array) -> void:
	var skeleton := fighter.skeleton
	var id := skeleton.find_bone(bone)
	if id < 0:
		return
	var holder := BoneAttachment3D.new()
	holder.bone_name = bone
	skeleton.add_child(holder)
	var rest := skeleton.get_bone_global_rest(id)
	for piece: Array in pieces:
		var node := MeshInstance3D.new()
		node.mesh = piece[0]
		node.material_override = piece[1]
		node.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, piece[3]), rest.origin + piece[2])
		holder.add_child(node)


static func _tube(top: float, bottom: float, height: float) -> Mesh:
	var key := "tube %.3f %.3f %.3f" % [top, bottom, height]
	if not _meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = top
		mesh.bottom_radius = bottom
		mesh.height = height
		mesh.radial_segments = 9
		mesh.rings = 0
		mesh.cap_top = top > 0.01 and height < 0.08
		mesh.cap_bottom = height < 0.08
		_meshes[key] = mesh
	return _meshes[key]


func event(e: Dictionary) -> bool:
	# Sus golpes no dejan estela ni tajo: los dibuja este guion.
	if e["t"] == "clip":
		return true
	if e["t"] == "charged":
		fx.art.impact(_tip(), ARCANE, 0.8)
		return true
	return e["t"] == "strike"


func tick(view: Dictionary, _foe: Dictionary, delta: float) -> void:
	_time += delta
	if fighter == null or fx == null:
		return
	var kit: Dictionary = view.get("kit", {})
	var count := int(kit.get("orbs", 0))
	var charging := fighter._clip.contains("mag_ray_raise") or fighter._clip.contains("mag_ray_hold")
	# Al soltar, los orbes siguen en el cristal hasta que el servidor los gasta con el disparo (un instante).
	_released = _released + delta if not charging and fighter._clip.contains("mag_ray_release") else 0.0
	if charging:
		_charge += delta
	elif _released == 0.0 or _released > 0.12:
		_charge = 0.0
	_draw_charge(count)
	_draw_orbs(count, delta)
	# Por debajo de lo que cuesta el hechizo más barato: se lee sin mirar la barra, también en el rival.
	_dry.visible = float(view.get("resource", 100.0)) < DRY_BELOW
	_dry.global_position = fighter.global_position + Vector3.UP * (2.75 + 0.04 * sin(_time * 5.0))
	var alive := {}
	for wall: Dictionary in kit.get("walls", []):
		_draw_wall(wall, alive)
	for vortex: Dictionary in kit.get("vortices", []):
		_draw_vortex(vortex, alive)
	for meteor: Dictionary in kit.get("meteors", []):
		_draw_meteor(meteor, alive)
	_draw_casting(kit.get("casting", {}), alive)
	_draw_ghost(kit.get("ghost", {}), alive)
	_draw_shield(float(kit.get("shield", 0.0)))
	for effect: Dictionary in kit.get("effects", []):
		if not _seen.has(int(effect["id"])):
			_seen[int(effect["id"])] = true
			_burst(effect)
	for key: String in _nodes.keys():
		if not alive.has(key):
			var node: Node3D = _nodes[key]
			_nodes.erase(key)
			if key.begins_with("wall:"):
				_shatter(node)
			else:
				node.queue_free()


## Los tres dardos se distinguen: chispa redonda desde la palma, lanza larga desde el cristal y, el tercero, un astro
## grande con esquirlas girando. Solo dibujo: en `EMERGE` alcanza el camino del servidor.
func make_projectile(data: Dictionary) -> Node3D:
	if not String(data["visual"]).begins_with("arcane"):
		return null
	var step := 3 if String(data["visual"]).begins_with("arcane_dart_big") else 1 if fighter._clip.ends_with("bolt_1") else 2
	var weak := String(data["visual"]).ends_with("_weak")  # lanzado retrocediendo
	var node := Node3D.new()
	var body := Node3D.new()
	body.top_level = true
	body.visible = false
	node.add_child(body)
	var glow: Array = []  # [cuadrado de cara a la cámara, tamaño]
	if weak:  # flojo: una mota gris, sin cola ni esquirlas
		glow = [[_quad(3.0, FADED, 0.85), 0.34]]
	elif step == 1:
		glow = [[_quad(3.0, ARCANE, 1.0), 0.46]]
		_part(body, "tail", "tail", Color(0.3, 0.68, 1.0, 0.55), Vector3(1.2, 1.2, 0.75))
	elif step == 2:
		glow = [[_quad(3.0, FROST, 1.0), 0.28]]
		_part(body, "dart", "dart", Color("eafcff"), Vector3(1.1, 1.1, 2.2))
		_part(body, "tail", "tail_lance", Color(0.45, 0.35, 1.0, 0.75), Vector3(1.0, 1.0, 1.9))
	else:
		glow = [[_quad(3.0, ARCANE, 1.0), 1.05]]
		_part(body, "tail", "tail", Color(0.3, 0.68, 1.0, 0.55), Vector3(3.4, 3.4, 1.7))
		for i in 3:
			_part(body, "dart", "dart", Color("eafcff"), Vector3.ONE * 0.85).name = "shard%d" % i
	for pair: Array in glow:
		body.add_child(pair[0])
	var dart := {"node": node, "body": body, "step": step, "glow": glow, "age": 0.0, "weak": weak}
	_flying.append(dart)
	node.tree_exiting.connect(func() -> void:
		# Aquí los hijos ya salieron del árbol: vale el último sitio donde se dibujó.
		if not is_instance_valid(fx) or not is_inside_tree() or not dart.has("at"):
			return
		var at: Vector3 = dart["at"]
		fx.art.impact(at, ARCANE, 0.3 if weak else [0.6, 0.85, 1.6][step - 1])
		if step == 3 and not weak:
			_flash(at, 1.5, 0.25)
			fx.art.shockwave(Vector3(at.x, 0.0, at.z), 0.8, ARCANE, 0.35, false))
	return node


func _part(body: Node3D, mesh: String, paint: String, color: Color, size: Vector3) -> MeshInstance3D:
	var part := _mesh(mesh, _material(paint, color, color.a < 1.0))
	part.scale = size
	body.add_child(part)
	return part


func _process(delta: float) -> void:
	for dart: Dictionary in _flying.duplicate():
		if not is_instance_valid(dart["node"]) or (dart["node"] as Node).is_queued_for_deletion():
			_flying.erase(dart)
			continue
		var node: Node3D = dart["node"]
		var body: Node3D = dart["body"]
		var step: int = dart["step"]
		if not dart.has("offset"):
			var from := _palm() if step == 1 else _tip()
			dart["offset"] = from - node.global_position
			var strength := 0.5 if dart["weak"] else 1.0
			fx.art.impact(from, ARCANE, float([0.35, 0.45, 0.9][step - 1]) * strength)
			_flash(from, float([0.45, 0.6, 1.2][step - 1]) * strength, 0.14)
		dart["age"] += delta
		var left := 1.0 - clampf(float(dart["age"]) / EMERGE, 0.0, 1.0)
		body.global_transform = Transform3D(node.global_basis, node.global_position + (dart["offset"] as Vector3) * left * left)
		body.visible = true
		dart["at"] = body.global_position
		for pair: Array in dart["glow"]:
			_face(pair[0], body.global_position, Vector2.ONE * float(pair[1]) * (1.0 + 0.1 * sin(_time * 40.0)))
		if step == 3 and not dart["weak"]:
			for i in 3:
				var shard: Node3D = body.get_node("shard%d" % i)
				var angle := _time * 14.0 + i * TAU / 3.0
				shard.position = Vector3(cos(angle), sin(angle), 0.0) * 0.36


# --- Lo que sigue vivo -----------------------------------------------------------

func _draw_orbs(count: int, delta: float) -> void:
	var centre := fighter.position + Vector3.UP * ORB_HEIGHT
	var pull := clampf(_charge / RAY_CHARGE, 0.0, 1.0)
	_spin += delta * (2.2 + 7.0 * pull)
	for i in 3:
		var orb := _orbs[i]
		var was := orb.visible
		orb.visible = i < count
		if not orb.visible:
			# Gastado o apagado: se ve dónde estaba.
			if was:
				fx.art.impact(orb.position, ARCANE, 0.5)
				_flash(orb.position, 0.7, 0.2)
			continue
		var slot := TAU * float(i) / float(maxi(count, 1))
		if not was:
			_slots[i] = slot
			_born[i] = 0.0
		else:
			_slots[i] = rotate_toward(_slots[i], slot, delta * 4.0)
			_born[i] += delta
		var angle: float = _spin + float(_slots[i])
		var out := ORB_RADIUS * (1.0 - 0.85 * pull * pull)
		var home := centre.lerp(_tip(), pull * pull) if _charge > 0.0 else centre
		var target := home + Vector3(cos(angle) * out, sin(_time * 2.4 + i * 2.0) * 0.07 * (1.0 - pull), sin(angle) * out)
		if not was:
			orb.position = target
			_trail[i] = []
			_flash(target, 0.7, 0.25)
		orb.position = target if orb.position.distance_to(target) > 1.5 else orb.position.lerp(target, minf(delta * 22.0, 1.0))
		# Nace grande y se asienta.
		var pop := 1.0 + 1.1 * maxf(0.0, 1.0 - float(_born[i]) / 0.28)
		var size := 0.34 * pop * (1.0 + sin(_time * 5.0 + i * 2.1) * 0.08 + (0.14 if count == 3 else 0.0))
		orb.position = _clear_of_head(orb.position, size * 0.5)
		var past: Array = _trail[i]
		past.push_front(orb.position)
		past.resize(mini(past.size(), 10))
		for j in 4:
			_face(orb.get_child(j), past[mini(j * 3, past.size() - 1)], Vector2.ONE * size * (1.0 - 0.2 * j))


## Aparta un orbe de la cabeza y del sombrero: el ala llega a 31 cm del eje de la cabeza y la copa sube hasta 61 cm.
func _clear_of_head(at: Vector3, radius: float) -> Vector3:
	var skeleton: Skeleton3D = fighter.skeleton
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head"))
	var axis := head.basis.y.normalized()
	var rel := at - head.origin
	var height := rel.dot(axis)
	if height < -0.08 - radius or height > 0.63 + radius:
		return at
	var out := rel - axis * height
	var room := (0.32 if height < 0.27 + radius * 0.5 else 0.18) + radius
	if out.length() >= room:
		return at
	if out.length_squared() < 0.0001:
		out = head.basis.x
	return head.origin + axis * height + out.normalized() * room


## Cargando el rayo: una luz que crece en la punta y motas que entran en espiral; más orbes, más luz.
func _draw_charge(orbs: int) -> void:
	if _charge <= 0.0:
		if _gather != null:
			_gather.visible = false
		return
	if _gather == null:
		_gather = Node3D.new()
		for i in 7:
			var mote := _quad(3.0, ARCANE, 1.0)
			mote.top_level = true
			_gather.add_child(mote)
		add_child(_gather)
	_gather.visible = true
	var full := clampf(_charge / RAY_CHARGE, 0.0, 1.0)
	var tip := _tip()
	var power := 1.0 + 0.3 * orbs * full
	_face(_gather.get_child(0), tip, Vector2.ONE * (0.18 + 0.3 * full) * power * (1.0 + 0.12 * sin(_time * (20.0 + 20.0 * full))))
	var view := fx.art.view_basis
	for i in range(1, 7):
		var phase := fposmod(_time * (1.1 + 1.2 * full) + i / 6.0, 1.0)
		var angle := i * TAU / 6.0 + phase * 4.0 + _time
		var away := (view.x * cos(angle) + view.y * sin(angle)) * (1.0 - phase) * (0.55 + 0.45 * full)
		_face(_gather.get_child(i), tip + away, Vector2.ONE * (0.07 + 0.11 * phase) * power)


## El cristal del bastón en este cuadro, en el mundo.
func _tip() -> Vector3:
	var blade := fighter.blade()
	return blade[0] + blade[1] * CRYSTAL


## La palma de la mano libre (el hueso de la mano es la muñeca: se adelanta hasta el nudillo).
func _palm() -> Vector3:
	var skeleton := fighter.skeleton
	var id := skeleton.find_bone("middle_01_l")
	if id < 0:
		id = skeleton.find_bone("hand_l")
	return (skeleton.global_transform * skeleton.get_bone_global_pose(id)).origin


func _keep(key: String, alive: Dictionary, build: Callable) -> Node3D:
	alive[key] = true
	if not _nodes.has(key):
		var node: Node3D = build.call()
		add_child(node)
		_nodes[key] = node
	return _nodes[key]


## Una fila de cristales que brotan del suelo; cada uno donde el servidor puso un obstáculo.
func _draw_wall(wall: Dictionary, alive: Dictionary) -> void:
	var key := "wall:%d" % int(wall["id"])
	var node := _keep(key, alive, func() -> Node3D:
		var holder := Node3D.new()
		var i := 0
		for block: Array in wall["blocks"]:
			var at := _at(block)
			var shard := _mesh("shard", _material("ice", Color(0.66, 0.86, 1.0, 0.9), false, true))
			shard.position = at + Vector3(0, -1.4, 0)
			shard.rotation = Vector3(sin(i * 2.3) * 0.12, i * 1.7, cos(i * 1.9) * 0.12)
			var tall := 1.0 + 0.28 * absf(sin(i * 1.37))
			shard.scale = Vector3(1.15, tall, 1.15)
			holder.add_child(shard)
			var rise := shard.create_tween()
			rise.tween_property(shard, "position:y", 0.0, 0.14).set_delay(i * 0.012).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			if i % 3 == 1:
				fx.art.dust(at, 0.8, FROST, 2)
			i += 1
		var a := _at(wall["a"])
		var b := _at(wall["b"])
		var frost := _mesh("strip", _material("frost_floor", Color(0.75, 0.93, 1.0, 0.5), true))
		frost.position = (a + b) * 0.5 + Vector3.UP * 0.035
		frost.rotation.y = atan2(-(b.z - a.z), b.x - a.x)
		frost.scale = Vector3(a.distance_to(b) + 0.3, 1.0, 0.75)
		holder.add_child(frost)
		return holder)
	# Avisa de que se va a romper.
	var left: float = float(wall["duration"]) - float(wall["age"])
	node.position.x = sin(_time * 55.0) * 0.015 if left < 0.45 else 0.0


func _shatter(node: Node3D) -> void:
	var i := 0
	for shard in node.get_children():
		var sink := create_tween().set_parallel()
		sink.tween_property(shard, "scale", Vector3(0.05, 0.05, 0.05), 0.22).set_delay(i * 0.008)
		sink.tween_property(shard, "position:y", -0.3, 0.22).set_delay(i * 0.008)
		if i % 2 == 0:
			fx.art.impact((shard as Node3D).position + Vector3.UP * 0.7, FROST, 0.45)
		i += 1
	get_tree().create_timer(0.45).timeout.connect(node.queue_free)


func _draw_vortex(vortex: Dictionary, alive: Dictionary) -> void:
	var at := _at(vortex["at"])
	var radius: float = float(vortex["radius"]) * PX
	var node := _keep("vortex:%d" % int(vortex["id"]), alive, func() -> Node3D:
		var holder := Node3D.new()
		holder.position = at
		var ring := _mesh("ring", _material("mark", Color(0.45, 0.75, 1.0, 0.95), true))
		ring.scale = Vector3(radius, 1.0, radius)
		ring.position.y = 0.045
		holder.add_child(ring)
		var swirl := _mesh("spiral", _material("swirl", Color(0.3, 0.55, 1.0, 0.75), true))
		swirl.name = "swirl"
		swirl.position.y = 0.06
		holder.add_child(swirl)
		var inner := _mesh("spiral", _material("swirl_light", Color(0.75, 0.95, 1.0, 0.7), true))
		inner.name = "inner"
		inner.position.y = 0.09
		holder.add_child(inner)
		return holder)
	var t: float = clampf(float(vortex["age"]) / float(vortex["duration"]), 0.0, 1.0)
	var swirl: Node3D = node.get_node("swirl")
	var inner: Node3D = node.get_node("inner")
	swirl.rotation.y = _time * 7.0
	inner.rotation.y = _time * 11.0 + 1.0
	# Se cierra: el remolino se aprieta, y eso es el reloj que se lee.
	var size := radius * (1.0 - 0.45 * t)
	swirl.scale = Vector3(size, 1.0, size)
	inner.scale = Vector3(size * 0.6, 1.0, size * 0.6)


## La marca se cierra sobre la zona mientras cae la roca; al tocar, golpe seco y brasas que duran lo que dura el daño.
func _draw_meteor(meteor: Dictionary, alive: Dictionary) -> void:
	var at := _at(meteor["at"])
	var radius: float = float(meteor["radius"]) * PX
	var age: float = meteor["age"]
	var delay: float = meteor["delay"]
	var key := "meteor:%d" % int(meteor["id"])
	var node := _keep(key, alive, func() -> Node3D:
		var holder := Node3D.new()
		holder.position = at
		var mark := _mesh("ring", _material("fire_mark", Color(1.0, 0.45, 0.15, 0.95), true))
		mark.name = "mark"
		mark.scale = Vector3(radius, 1.0, radius)
		mark.position.y = 0.05
		holder.add_child(mark)
		var closing := _mesh("ring", _material("fire_closing", Color(1.0, 0.82, 0.25, 0.95), true))
		closing.name = "closing"
		closing.position.y = 0.065
		# Los filos se dibujan por encima de la sombra y el chamusco: son los que dicen dónde quema.
		for edge: MeshInstance3D in [mark, closing]:
			(edge.material_override as StandardMaterial3D).render_priority = 2
		holder.add_child(closing)
		var fill := _mesh("disc", _material("fire_fill", Color(1.0, 0.35, 0.1, 0.34), true))
		fill.name = "fill"
		fill.position.y = 0.04
		holder.add_child(fill)
		var shadow := _ground(Color(0.08, 0.03, 0.05), 0.0)
		shadow.name = "shadow"
		holder.add_child(shadow)
		# Estela en tres capas: roja ancha, naranja y corazón amarillo.
		for layer: Array in [["trail0", ["e8531f", "b8231c", "6d0f14"]], ["trail1", ["ffc23a", "f4761e", "c9321a"]],
				["trail2", ["fff6c8", "ffd24a", "f4761e"]]]:
			var flame := _quad(0.0, layer[1].map(func(c: String) -> Color: return Color(c)), 0.95)
			flame.name = layer[0]
			flame.top_level = true
			flame.visible = false
			holder.add_child(flame)
		var rock := MeshInstance3D.new()
		rock.name = "rock"
		rock.mesh = _rock()
		rock.material_override = _rock_paint()
		rock.visible = false
		holder.add_child(rock)
		# Cascotes que lo acompañan en la caída.
		for i in 3:
			var chip := MeshInstance3D.new()
			chip.mesh = _rock()
			chip.material_override = _rock_paint()
			chip.scale = Vector3.ONE * (0.3 - 0.06 * i)
			chip.position = Vector3(-0.55 - 0.3 * i, 0.55 + 0.5 * i, 0.3 - 0.35 * i)
			rock.add_child(chip)
		return holder)
	var rock: Node3D = node.get_node("rock")
	var fill: Node3D = node.get_node("fill")
	var mark: Node3D = node.get_node("mark")
	var closing: Node3D = node.get_node("closing")
	var shadow: MeshInstance3D = node.get_node("shadow")
	if age < delay:
		var t := age / delay
		fill.scale = Vector3(radius * t, 1.0, radius * t)
		var ring := radius * lerpf(2.0, 1.0, t)
		closing.scale = Vector3(ring, 1.0, ring)
		# La sombra crece y se oscurece: es la altura a la que viene.
		shadow.scale = Vector3.ONE * radius * (0.35 + 0.85 * t * t)
		shadow.set_instance_shader_parameter("data", Vector4(1, 0.25 + 0.55 * t, 0, 0.3))
		var falling := age > delay - 0.55
		var fall := clampf((age - (delay - 0.55)) / 0.55, 0.0, 1.0)
		var start := Vector3(-1.8, 5.0, -0.6)
		rock.visible = falling
		rock.position = start.lerp(Vector3(0, 0.45, 0), fall * fall)
		rock.rotation = Vector3(_time * 2.0, _time * 3.0, 0.4)
		rock.scale = Vector3.ONE * 1.25
		var view := fx.art.view_basis
		var up := start - Vector3(0, 0.45, 0)
		up = (up - view.z * up.dot(view.z)).normalized()
		var basis := Basis(up.cross(view.z), up, view.z)
		for i in 3:
			var flame: MeshInstance3D = node.get_node("trail%d" % i)
			flame.visible = falling
			var long: float = [3.4, 2.5, 1.5][i] * (0.45 + 0.55 * fall) * (1.0 + 0.08 * sin(_time * 30.0 + i * 2.0))
			var wide: float = [1.8, 1.35, 0.85][i]
			# La boca ancha de la llama abraza la roca y la cola queda atrás.
			flame.global_transform = Transform3D(basis * Basis.from_scale(Vector3(wide, long, 1.0)),
					at + rock.position + up * (long * 0.5 - 0.5) + view.z * (0.02 * i - 0.6))
		return
	if not node.has_node("flame0"):
		rock.visible = false
		for i in 3:
			(node.get_node("trail%d" % i) as Node3D).visible = false
		_land_meteor(node, at, radius)
	# Brasas: borde vivo en el radio exacto del daño, fondo al rojo y llamas; todo se apaga con él.
	var left := float(meteor["duration"]) - age
	var out: float = clampf(left / 0.35, 0.0, 1.0)
	var beat := 0.5 + 0.5 * sin(_time * 9.0)
	shadow.set_instance_shader_parameter("data", Vector4(1, 0.9 * out, 0, 0.3))
	mark.scale = Vector3(radius, 1.0, radius) * (1.0 + 0.025 * beat)
	mark.visible = left > 0.35 or fmod(left, 0.12) < 0.07
	# El filo amarillo por dentro del naranja: hasta aquí quema.
	closing.visible = mark.visible
	closing.scale = Vector3(radius, 1.0, radius) * (0.96 + 0.02 * beat)
	fill.visible = false
	for i in 12:
		var flame: MeshInstance3D = node.get_node("flame%d" % i)
		var angle := i * 2.4
		var spot := Vector3(cos(angle), 0.0, sin(angle)) * radius * (0.58 + 0.38 * fmod(i * 0.37, 1.0))
		var tall := (0.45 + 0.3 * fmod(i * 0.61, 1.0)) * (1.0 + 0.3 * sin(_time * 14.0 + i * 2.0)) * out
		flame.transform = Transform3D(fx.art.view_basis * Basis.from_scale(Vector3(0.42 * out, tall, 1.0)), spot + Vector3.UP * tall * 0.45)


func _land_meteor(node: Node3D, at: Vector3, radius: float) -> void:
	var shadow: MeshInstance3D = node.get_node("shadow")
	shadow.scale = Vector3.ONE * radius * 1.5
	shadow.set_instance_shader_parameter("core", Color(0.5, 0.13, 0.03))
	shadow.set_instance_shader_parameter("mid", Color(0.26, 0.07, 0.03))
	shadow.set_instance_shader_parameter("edge", Color(0.12, 0.05, 0.04))
	_flash(at + Vector3.UP * 0.5, radius * 2.2, 0.16, [Color("fff6d0"), Color("ffb02e"), Color("c9321a")], 0.9)
	fx.art.cracks(at, radius * 0.85, "fire", 0.9)
	fx.art.shockwave(at, radius * 1.15, "fire", 0.45)
	fx.art.dust(at, 2.2, "dust", 8)
	# El estallido va en la corona: en el centro se ve a quién le ha dado.
	for i in 8:
		var side := Vector3(cos(i * TAU / 8.0), 0.0, sin(i * TAU / 8.0))
		fx.art.impact(at + side * radius * 0.95 + Vector3.UP * 0.2, "fire", 0.9)
		# Cascotes que saltan y caen.
		var chip := MeshInstance3D.new()
		chip.mesh = _rock()
		chip.material_override = _rock_paint()
		chip.scale = Vector3.ONE * (0.2 + 0.08 * (i % 3))
		chip.position = side * radius * 0.3 + Vector3.UP * 0.2
		node.add_child(chip)
		var end := side * radius * (1.0 + 0.2 * (i % 2))
		var throw := chip.create_tween()
		throw.tween_method(func(t: float) -> void:
			chip.position = (side * radius * 0.3).lerp(end, t) + Vector3.UP * (0.1 + sin(PI * t) * (0.9 + 0.35 * (i % 3)))
			chip.rotation = Vector3(t * 7.0, t * 5.0, 0.0), 0.0, 1.0, 0.42)
		throw.tween_property(chip, "scale", Vector3.ONE * 0.02, 0.3).set_delay(0.15)
		throw.tween_callback(chip.queue_free)
	fx.shake(0.18)
	for i in 12:
		var flame := _quad(0.0, [Color("fffbe0"), Color("ffc22e"), Color("e0441a")], 1.0)
		flame.name = "flame%d" % i
		flame.material_override = _over_paint()  # por delante del chamusco
		node.add_child(flame)


## Dónde va a caer lo que está lanzando (para él y para el rival).
func _draw_casting(casting: Dictionary, alive: Dictionary) -> void:
	if casting.is_empty():
		return
	var id := String(casting["id"])
	var at := _at(casting["at"])
	var fire := id == "sky_meteor"
	var material := _material("fire_mark", Color(1.0, 0.45, 0.15, 0.95), true) if fire else _material("mark", Color(0.45, 0.75, 1.0, 0.95), true)
	var radius: float = float(casting["radius"]) * PX
	var length: float = float(casting["length"]) * PX
	var node := _keep("cast:" + id, alive, func() -> Node3D:
		var mesh := _mesh("strip" if length > 0.0 else "ring",
				_material("wall_mark", Color(0.45, 0.75, 1.0, 0.5), true) if length > 0.0 else material)
		return mesh)
	node.position = at + Vector3.UP * 0.045
	if length > 0.0:
		var aim: Array = casting["aim"]
		node.rotation.y = atan2(-aim[0], -aim[1])
		node.scale = Vector3(length, 1.0, 0.18 + 0.25 * float(casting["progress"]))
	else:
		var size := maxf(radius, 0.45)
		node.scale = Vector3(size, 1.0, size)


## Copia de hielo donde estaba al destellar.
func _draw_ghost(ghost: Dictionary, alive: Dictionary) -> void:
	if ghost.is_empty():
		return
	var key := "ghost:%d" % int(ghost["id"])
	var node := _keep(key, alive, func() -> Node3D:
		var holder := Node3D.new()
		holder.position = _at(ghost["at"])
		var copy := fighter.skeleton.duplicate() as Node3D
		copy.transform = Transform3D(fighter.global_basis, Vector3.ZERO) * fighter.global_transform.affine_inverse() * fighter.skeleton.global_transform
		copy.position = fighter.skeleton.global_position - fighter.global_position
		var ice := _material("ghost", Color(0.62, 0.85, 1.0, 0.6), false, true)
		for mesh: MeshInstance3D in copy.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = ice
		holder.add_child(copy)
		fx.art.dust(holder.position, 1.1, FROST, 5)
		return holder)
	var age: float = ghost["age"]
	node.visible = float(ghost["burst"]) < 0.0 and (age < 0.7 or fmod(age, 0.1) < 0.06)


func _draw_shield(left: float) -> void:
	if left <= 0.0:
		if _shield != null:
			_shield.visible = false
		return
	if _shield == null:
		_shield = Node3D.new()
		for i in 6:
			var plate := _mesh("plate", _material("plate", Color(0.55, 0.82, 1.0, 0.55), true))
			var angle := TAU * i / 6.0
			plate.position = Vector3(cos(angle), 0.0, sin(angle)) * 0.68
			plate.rotation.y = -angle + PI / 2.0
			_shield.add_child(plate)
		var ring := _mesh("ring", _material("mark", Color(0.45, 0.75, 1.0, 0.95), true))
		ring.scale = Vector3(0.72, 1.0, 0.72)
		ring.position.y = -0.95
		_shield.add_child(ring)
		add_child(_shield)
	_shield.visible = true
	_shield.position = fighter.position + Vector3.UP * 1.0
	_shield.rotation.y = _time * 2.2
	# Cada placa que falta es escudo gastado.
	for i in 6:
		(_shield.get_child(i) as Node3D).visible = float(i) < left * 6.0


# --- Destellos de un solo uso ----------------------------------------------------

func _burst(effect: Dictionary) -> void:
	var at := _at(effect["at"])
	match String(effect["kind"]):
		"nova":
			var radius: float = float(effect["radius"]) * PX
			fx.art.shockwave(at, radius, FROST, 0.45, false)
			fx.art.shockwave(at, radius * 0.6, ARCANE, 0.35, false)
			_crown(at, radius * 0.8, 14, 0.55)
			fx.shake(0.06)
		"ray":
			_ray(at, _at(effect["to"]), int(effect["orbs"]), bool(effect["full"]))
		"chain":
			_chain(effect["points"], effect.get("open", []))
		"spikes":
			_spikes(_at(effect["from"]), at, _at(effect["side"]) / PX)
		"implosion":
			var size: float = float(effect["radius"]) * PX
			fx.art.shockwave(at, size * 0.7, ARCANE, 0.3, false)
			fx.art.impact(at + Vector3.UP * 0.6, ARCANE, 1.7)
			_crown(at, size * 0.35, 7, 0.4)
			fx.shake(0.06)
		"burst":
			if effect.has("power"):
				_shield_burst(at, float(effect["radius"]) * PX, float(effect["power"]))
			else:
				fx.art.shockwave(at, float(effect["radius"]) * PX, ARCANE, 0.35)
				fx.art.impact(at + Vector3.UP, ARCANE, 1.3)
		"shatter":
			for i in 5:
				fx.art.impact(at + Vector3(sin(i * 2.1) * 0.35, 0.3 + i * 0.3, cos(i * 2.1) * 0.35), FROST, 0.9)
			fx.art.shockwave(at, 1.2, FROST, 0.35, false)
		"crash":
			fx.art.impact(at + Vector3.UP * 1.0, FROST, 1.4)


## Anillo de puntas de hielo que brotan y se hunden.
func _crown(at: Vector3, radius: float, count: int, size: float) -> void:
	for i in count:
		var angle := TAU * i / count
		var shard := _mesh("shard", _material("ice", Color(0.66, 0.86, 1.0, 0.9), false, true))
		var out := Vector3(cos(angle), 0.0, sin(angle))
		shard.position = at + out * radius
		shard.rotation = Vector3(out.z, 0.0, -out.x) * 0.55  # inclinadas hacia fuera
		shard.scale = Vector3(size, 0.02, size)
		add_child(shard)
		var grow := shard.create_tween()
		grow.tween_property(shard, "scale:y", size * (0.8 + 0.3 * (i % 2)), 0.09)
		grow.tween_interval(0.22)
		grow.tween_property(shard, "scale", Vector3(0.02, 0.02, 0.02), 0.2)
		grow.tween_callback(shard.queue_free)


## Grosor, duración, fogonazos y sacudida suben con cada orbe gastado; un hilo quebrado por orbe.
func _ray(_from: Vector3, to: Vector3, orbs: int, full: bool) -> void:
	var start := _tip()
	var end := to + Vector3.UP * 1.15
	var n := clampi(orbs, 0, 3)
	var width: float = RAY_WIDTH[n] + (0.06 if full and n == 0 else 0.0)
	var seconds: float = RAY_SECONDS[n]
	_shaft(start, end, width, seconds)
	for i in n:
		_beam([start, end], 0.05 + 0.012 * n, Color(0.62, 0.92, 1.0, 0.95), seconds * 0.85, 0.16 + 0.09 * i)
	_flash(start, RAY_FLASH[n], seconds * 0.7)
	_flash(end, RAY_FLASH[n] * 1.25, seconds)
	fx.art.impact(end, ARCANE, 0.8 + 0.45 * n)
	fx.art.impact(start, FROST, 0.6 + 0.2 * n)
	if n >= 2:
		fx.art.shockwave(Vector3(end.x, 0.0, end.z), 0.45 * n, ARCANE, 0.35, false)
	if n == 3:
		# El grande: corazón blanco, nudos a lo largo y el suelo marcado.
		_shaft(start, end, width * 0.4, seconds * 1.1, FROST)
		var knots := int(start.distance_to(end) / 1.3)
		for i in knots:
			_flash(start.lerp(end, (i + 1.0) / (knots + 1.0)), 1.05, seconds * 0.8)
		fx.art.cracks(Vector3(end.x, 0.0, end.z), 1.3, "knight", 1.2)
	fx.shake(RAY_SHAKE[n])


## Haz pintado entre dos puntos, de cara a la cámara.
func _shaft(a: Vector3, b: Vector3, width: float, seconds: float, colors := ARCANE) -> void:
	var view := fx.art.view_basis
	var along := b - a
	along -= view.z * along.dot(view.z)
	var length := along.length()
	if length < 0.01:
		return
	var x := along / length
	var node := _quad(2.0, colors, 1.0)
	add_child(node)
	node.global_transform = Transform3D(Basis(x * (length + width), view.z.cross(x) * width, view.z), (a + b) * 0.5)
	var span := length / (width * 0.5)
	var fade := node.create_tween()
	fade.tween_method(func(t: float) -> void:
		node.set_instance_shader_parameter("data", Vector4(2, 1.0 - t * t, span, 0.2))
		node.scale.y = width * (1.0 - 0.6 * t), 0.0, 1.0, seconds)  # la escala sustituye al grosor de la base
	fade.tween_callback(node.queue_free)


## Fogonazo redondo que se apaga.
func _flash(at: Vector3, size: float, seconds: float, colors := ARCANE, melt := 0.0) -> void:
	var node := _quad(3.0, colors, 1.0)
	node.set_instance_shader_parameter("melt", melt)  # grande y bajo: sin esto el suelo lo corta en recto
	add_child(node)
	_face(node, at + fx.art.view_basis.z * 0.3, Vector2.ONE * size)
	var fade := node.create_tween().set_parallel()
	fade.tween_property(node, "scale", node.scale * 0.2, seconds).set_ease(Tween.EASE_IN)
	fade.chain().tween_callback(node.queue_free)


## Cuadrado pintado con PAINT_CODE. `shape`: 0 llama, 1 mancha, 2 rayo, 3 orbe.
func _quad(shape: float, colors: Array, alpha: float) -> MeshInstance3D:
	if _paint_material == null:
		var shader := Shader.new()
		shader.code = PAINT_CODE
		_paint_material = ShaderMaterial.new()
		_paint_material.shader = shader
		_paint_material.set_shader_parameter("brush_tex", ArtKit.brush_texture())
		_paint_material.render_priority = 1
		_meshes["quad"] = QuadMesh.new()
	var node := MeshInstance3D.new()
	node.mesh = _meshes["quad"]
	node.material_override = _paint_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 3:
		node.set_instance_shader_parameter(["core", "mid", "edge"][i], colors[i])
	node.set_instance_shader_parameter("data", Vector4(shape, alpha, 0.0, randf()))
	return node


## Mancha redonda pegada al suelo, de radio 1 al escalarla.
func _ground(color: Color, alpha: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	if not _meshes.has("floor"):
		var plane := PlaneMesh.new()
		plane.size = Vector2(2, 2)
		_meshes["floor"] = plane
	var painted := _quad(1.0, [color, color, color], alpha)
	painted.mesh = _meshes["floor"]
	painted.position.y = 0.03
	return painted


func _face(node: Node3D, at: Vector3, size: Vector2) -> void:
	node.global_transform = Transform3D(fx.art.view_basis * Basis.from_scale(Vector3(size.x, size.y, 1.0)), at)


static func _over_paint() -> ShaderMaterial:
	if _ember_material == null:
		_ember_material = _paint_material.duplicate() as ShaderMaterial
		_ember_material.render_priority = 3
	return _ember_material


static func _rock_paint() -> ShaderMaterial:
	if _rock_material == null:
		var shader := Shader.new()
		shader.code = ROCK_CODE
		_rock_material = ShaderMaterial.new()
		_rock_material.shader = shader
		_rock_material.set_shader_parameter("brush_tex", ArtKit.brush_texture())
	return _rock_material


## Peñasco de caras planas: una esfera basta con cada vértice movido por su sitio.
static func _rock() -> Mesh:
	if not _meshes.has("boulder"):
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 8
		sphere.rings = 4
		var arrays := sphere.get_mesh_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			var point := points[index]
			var bump := sin(snappedf(point.x, 0.01) * 23.0) * sin(snappedf(point.y, 0.01) * 17.0 + 1.0) + sin(snappedf(point.z, 0.01) * 29.0 + 2.0)
			tool.add_vertex(point * (1.0 + 0.16 * bump))
		tool.generate_normals()
		_meshes["boulder"] = tool.commit()
	return _meshes["boulder"]


## El rayo sale de la mano y salta de uno a otro, cada tramo más fino; el que da a un abierto es aún mayor.
func _chain(points: Array, opened: Array) -> void:
	if points.size() < 2:
		return
	var thick := 1.0
	for i in range(1, points.size()):
		var a := _palm() if i == 1 else _at(points[i - 1]) + Vector3.UP * 1.1
		var b := _at(points[i]) + Vector3.UP * 1.1
		var open: bool = i - 1 < opened.size() and bool(opened[i - 1])
		var width := CHAIN_WIDTH * thick * (CHAIN_OPEN if open else 1.0)
		_bolt(a, b, width, CHAIN_SECONDS, i)
		# En cada enemigo: fogonazo y chispas que saltan.
		_flash(b, 1.5 * thick * (1.35 if open else 1.0), 0.24)
		_sparks(b, 7, 0.85 * thick * (1.3 if open else 1.0), width * 0.4)
		fx.art.impact(b, ARCANE, 1.1 * thick)
		fx.art.shockwave(Vector3(b.x, 0.0, b.z), 0.8 * thick, ARCANE, 0.3, false)
		thick = maxf(thick * 0.72, 0.4)
	# Chispazo en la mano.
	_flash(_palm(), 1.25, 0.22)
	_sparks(_palm(), 6, 0.6, 0.07)
	# Y el cielo responde sobre el primero.
	var first := _at(points[1])
	_bolt(first + Vector3(-0.5, 4.6, 0.3), first + Vector3.UP * 1.1, CHAIN_WIDTH * 0.55, CHAIN_SECONDS * 0.7, 9)
	fx.shake(0.12 if opened.has(true) else 0.07)


## Rayo de verdad: tronco quebrado con borde azul oscuro, cuerpo celeste y núcleo blanco, y ramas. A media vida
## cambia de quiebros, como la electricidad.
func _bolt(a: Vector3, b: Vector3, width: float, seconds: float, salt: int) -> void:
	for flick in 2:
		var path := _jagged(a, b, 0.42, 0.34, salt * 7 + flick * 31)
		var holder := Node3D.new()
		add_child(holder)
		_layers(holder, path, width, seconds * (0.55 if flick == 0 else 0.8), 0.6, true)
		var along := (b - a).normalized()
		var side := along.cross(fx.art.view_basis.z).normalized()
		for i in range(1, path.size() - 1, 2):
			var way := 1.0 if (i / 2 + flick) % 2 == 0 else -1.0
			var from: Vector3 = path[i]
			var tip := from + along * (0.3 + 0.15 * (i % 3)) + side * way * (0.45 + 0.2 * ((i + salt) % 3))
			_layers(holder, _jagged(from, tip, 0.18, 0.12, salt + i), width * 0.42, seconds * 0.5, 0.15)
		holder.visible = flick == 0
		var turn := holder.create_tween()
		if flick == 0:
			turn.tween_interval(seconds * 0.3)
			turn.tween_callback(func() -> void: holder.visible = false)
		else:
			turn.tween_interval(seconds * 0.3)
			turn.tween_callback(func() -> void: holder.visible = true)
		turn.tween_interval(seconds)
		turn.tween_callback(holder.queue_free)


## Las tres capas de un rayo sobre el mismo camino. `end` es el grosor de la punta respecto al del arranque; `pointed`
## lo hace nacer en punta y engordar en los primeros quiebros (si no, el arranque es un corte ancho).
func _layers(into: Node3D, path: PackedVector3Array, width: float, seconds: float, end: float, pointed := false) -> void:
	var toward := fx.art.view_basis.z
	for layer: Array in BOLT_LAYERS:
		var mesh := ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in path.size():
			var t := float(i) / (path.size() - 1)
			var side := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).cross(toward).normalized()
			var half := width * float(layer[0]) * 0.5 * lerpf(1.0, end, t)
			if pointed and i < 2:
				# El borde oscuro tarda más en abrirse: ancho desde el principio parecía una caja.
				half *= 0.0 if i == 0 else (0.35 if int(layer[3]) == 1 else 0.6)
			var point := path[i] + toward * float(layer[2])
			mesh.surface_add_vertex(point + side * half)
			mesh.surface_add_vertex(point - side * half)
		mesh.surface_end()
		var node := MeshInstance3D.new()
		node.mesh = mesh
		var material := _material("bolt" + (layer[1] as Color).to_html(), layer[1], true).duplicate() as StandardMaterial3D
		material.render_priority = int(layer[3])
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		into.add_child(node)
		var fade := node.create_tween()
		fade.tween_interval(seconds * 0.55)
		fade.tween_property(material, "albedo_color:a", 0.0, seconds * 0.45)


## Camino quebrado de `a` a `b`: un quiebro cada `step` m, hasta `spread` m a un lado, en el plano de la pantalla.
func _jagged(a: Vector3, b: Vector3, step: float, spread: float, salt: int) -> PackedVector3Array:
	var side := (b - a).cross(fx.art.view_basis.z).normalized()
	var steps := maxi(2, int(a.distance_to(b) / step))
	var path := PackedVector3Array()
	for i in steps + 1:
		# Quiebros desiguales en largo y en ancho: una sierra regular no parece un rayo.
		var bend := 0.0
		var slide := 0.0
		if i > 0 and i < steps:
			var one := fposmod(sin(i * 12.9898 + salt * 3.7) * 43758.5453, 1.0)
			var two := fposmod(sin(i * 78.233 + salt * 1.3) * 24634.6345, 1.0)
			bend = (0.15 + 1.05 * one * one) * (1.0 if (i + salt) % 2 == 0 else -1.0)
			slide = (two - 0.5) * 0.75
		path.append(a.lerp(b, (i + slide) / steps) + side * bend * spread)
	return path


## Chispas quebradas que saltan en redondo desde un punto.
func _sparks(at: Vector3, count: int, reach: float, width: float) -> void:
	var holder := Node3D.new()
	add_child(holder)
	for i in count:
		var angle := TAU * i / count + 0.6
		var out := fx.art.view_basis.x * cos(angle) + fx.art.view_basis.y * sin(angle)
		var far := reach * (0.7 + 0.3 * (i % 2))
		_layers(holder, _jagged(at + out * far * 0.2, at + out * far, 0.16, 0.09, i), maxf(width, 0.05), 0.24, 0.1)
	var life := holder.create_tween()
	life.tween_interval(0.26)
	life.tween_callback(holder.queue_free)


## Las púas del muro salen disparadas contra quien pilla. Si está en plena línea, le entran por los dos lados.
func _spikes(from: Vector3, to: Vector3, side: Vector3) -> void:
	if Vector2(to.x - from.x, to.z - from.z).length() < 0.45:
		_spike_fan(to - side * 0.9, to)
		_spike_fan(to + side * 0.9, to)
	else:
		_spike_fan(from, to)


## Un abanico de púas: se clavan, sueltan esquirlas y destellan al tocar.
func _spike_fan(from: Vector3, to: Vector3) -> void:
	var out := Vector3(to.x - from.x, 0.0, to.z - from.z)
	out = out.normalized() if out.length() > 0.05 else Vector3.FORWARD
	var side := out.cross(Vector3.UP)
	var contact := to - out * 0.25 + Vector3.UP * 0.95
	var ice := _material("ice_spike", Color(0.9, 0.97, 1.0, 1.0), false, true)
	for i in 5:
		var spread := (i - 2) * 0.2
		var base := from + side * spread * 1.6 + Vector3.UP * (0.15 + 0.1 * (i % 2))
		var tip := contact + side * spread * 0.45 + Vector3.UP * (0.35 * sin(i * 2.4))
		var along := tip - base
		var y := along.normalized()
		var x := y.cross(Vector3.UP).normalized()
		var thick := 1.5 - 0.18 * absf(i - 2)
		var spike := _mesh("shard", ice)
		add_child(spike)
		spike.transform = Transform3D(Basis(x * thick, y * 0.05, x.cross(y) * thick), base)
		var full := Transform3D(Basis(x * thick, y * (along.length() / 1.28), x.cross(y) * thick), base)
		var shoot := spike.create_tween()
		shoot.tween_property(spike, "transform", full, 0.07).set_delay(i % 3 * 0.015)
		shoot.tween_interval(0.42)
		shoot.tween_property(spike, "scale", Vector3(0.02, 0.02, 0.02), 0.16)
		shoot.tween_callback(spike.queue_free)
	_splinters(contact, out, 12, 1.3)
	# El destello es chico y corto para no tapar las púas que lo causan.
	_flash(contact, 0.9, 0.14, FROST)
	fx.art.impact(contact, FROST, 0.8)
	fx.art.shockwave(Vector3(to.x, 0.0, to.z), 1.0, FROST, 0.3, false)
	fx.shake(0.08)


## Esquirlas de hielo que saltan y caen; con `out` cero van en redondo.
func _splinters(at: Vector3, out: Vector3, count: int, reach: float, size := 0.28) -> void:
	var ice := _material("ice", Color(0.66, 0.86, 1.0, 0.9), false, true)
	for i in count:
		var angle := TAU * i / count + 0.35
		var round := Vector3(cos(angle), 0.0, sin(angle))
		var way := (round * 0.8 + out).normalized() if out != Vector3.ZERO else round
		var far := way * reach * (0.6 + 0.4 * fposmod(i * 0.618, 1.0))
		var chip := _mesh("shard", ice)
		add_child(chip)
		var high := 0.25 + 0.5 * fposmod(i * 0.37, 1.0)
		chip.position = at
		chip.rotation = Vector3(i * 1.3, i * 0.7, i * 2.1)
		chip.scale = Vector3.ONE * size * (0.7 + 0.6 * fposmod(i * 0.7, 1.0))
		var fly := chip.create_tween()
		fly.tween_method(func(t: float) -> void:
			chip.position = at + far * t + Vector3.UP * (high * 4.0 * t * (1.0 - t) - at.y * t * t * 0.8)
			chip.rotation.x = i * 1.3 + t * 9.0, 0.0, 1.0, 0.36)
		fly.tween_property(chip, "scale", Vector3.ONE * 0.01, 0.08)
		fly.tween_callback(chip.queue_free)


## El escudo estalla: las placas salen volando, onda hasta donde pega y, cuanto más paró, más grande todo.
func _shield_burst(at: Vector3, radius: float, power: float) -> void:
	var core := at + Vector3.UP * 1.0
	fx.art.shockwave(at, radius, ARCANE, 0.4, false)
	_flash(core, 1.4 + 2.2 * power, 0.24 + 0.1 * power)
	fx.art.impact(core, ARCANE, 0.9 + 1.0 * power)
	var plate := _material("plate_break", Color(0.62, 0.88, 1.0, 0.85), true)
	for i in 6 + int(8.0 * power):
		var angle := TAU * i / (6 + int(8.0 * power))
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var piece := _mesh("plate", plate)
		add_child(piece)
		var size := (0.6 + 0.6 * power) * (0.75 + 0.25 * (i % 2))
		piece.position = core + out * 0.6
		piece.rotation.y = -angle + PI / 2.0
		piece.scale = Vector3.ONE * size
		var fly := piece.create_tween().set_parallel()
		fly.tween_property(piece, "position", core + out * radius * (0.65 + 0.35 * power) + Vector3.UP * (0.5 * sin(i * 2.7)), 0.3) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		fly.tween_property(piece, "rotation:x", 3.0 + i % 3, 0.36)
		fly.tween_property(piece, "scale", Vector3.ONE * 0.01, 0.16).set_delay(0.24)
		fly.chain().tween_callback(piece.queue_free)
	if power > 0.3:
		_splinters(core, Vector3.ZERO, int(8 + 10 * power), radius * 0.9)
		fx.art.shockwave(at, radius * 0.6, FROST, 0.3, false)
	if power > 0.6:
		_sparks(core, 10, radius * 0.75, 0.11)
		fx.art.cracks(at, radius * 0.8, "knight", 1.0)
	fx.shake(0.04 + 0.1 * power)


## Cinta entre dos puntos, de cara a la cámara; con `jitter` hace quiebros de rayo. Se apaga en `seconds`.
func _beam(ends: Array, width: float, color: Color, seconds: float, jitter: float) -> void:
	var a: Vector3 = ends[0]
	var b: Vector3 = ends[1]
	var toward := Basis(Vector3.UP, deg_to_rad(45.0)) * Basis(Vector3.RIGHT, deg_to_rad(-35.264))
	var side := (b - a).cross(toward.z).normalized()
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var steps := maxi(2, int(a.distance_to(b) / 0.4))
	for i in steps + 1:
		var t := float(i) / steps
		var bend := 0.0
		if jitter > 0.0 and i > 0 and i < steps:
			# Quiebros secos, no una onda: es un rayo.
			bend = (fposmod(sin(i * 12.9898 + _time * 7.0 + width * 3.0) * 43758.5453, 1.0) - 0.5) * 2.0 * jitter
		var point := a.lerp(b, t) + side * bend
		var half := width * 0.5 * (0.45 + 0.55 * sin(PI * clampf(t * 0.9 + 0.05, 0.0, 1.0)))
		mesh.surface_add_vertex(point + side * half)
		mesh.surface_add_vertex(point - side * half)
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var material := _material("beam" + color.to_html(), color, true).duplicate() as StandardMaterial3D
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var fade := node.create_tween()
	fade.tween_interval(seconds * 0.35)
	fade.tween_property(material, "albedo_color:a", 0.0, seconds * 0.65)
	fade.tween_callback(node.queue_free)


# --- Mallas y materiales compartidos ---------------------------------------------

func _at(pair: Array) -> Vector3:
	return Vector3(float(pair[0]) * PX, 0.0, float(pair[1]) * PX)


static func _material(name: String, color: Color, clear := false, lit := false) -> StandardMaterial3D:
	if not _materials.has(name):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if not lit:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			material.roughness = 0.25
			material.emission_enabled = true
			material.emission = Color(color.r, color.g, color.b) * 0.35
		if clear or color.a < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[name] = material
	return _materials[name]


static func _mesh(name: String, material: Material) -> MeshInstance3D:
	if not _meshes.has(name):
		_meshes[name] = _build(name)
	var node := MeshInstance3D.new()
	node.mesh = _meshes[name]
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Formas pequeñas hechas a mano. Las planas miran arriba con radio o lado 1, para escalarlas.
static func _build(name: String) -> Mesh:
	match name:
		"plate":
			var plate := CylinderMesh.new()
			plate.top_radius = 0.23
			plate.bottom_radius = 0.23
			plate.height = 0.035
			plate.radial_segments = 6
			plate.rings = 0
			var turned := SurfaceTool.new()
			turned.append_from(plate, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO))
			turned.generate_normals()
			return turned.commit()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	match name:
		"dart":  # punta alargada hacia +Z
			_spike(tool, Vector3(0, 0, 0.3), Vector3(0, 0, -0.14), 0.085, 4)
		"tail":  # estela hacia -Z
			_spike(tool, Vector3(0, 0, -0.75), Vector3(0, 0, -0.02), 0.075, 5)
		"shard":  # cristal: cuerpo de seis caras y punta
			for i in 6:
				var a := TAU * i / 6.0
				var b := TAU * (i + 1) / 6.0
				var low_a := Vector3(cos(a) * 0.2, 0.0, sin(a) * 0.2)
				var low_b := Vector3(cos(b) * 0.2, 0.0, sin(b) * 0.2)
				var high_a := Vector3(cos(a) * 0.15, 0.82, sin(a) * 0.15)
				var high_b := Vector3(cos(b) * 0.15, 0.82, sin(b) * 0.15)
				for point: Vector3 in [low_a, low_b, high_b, low_a, high_b, high_a, high_a, high_b, Vector3(0.03, 1.28, 0.02)]:
					tool.add_vertex(point)
		"strip":
			for point: Vector3 in [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5),
					Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]:
				tool.add_vertex(point)
		"disc", "ring":
			var inner := 0.0 if name == "disc" else 0.9
			for i in 40:
				var a := Vector3(cos(TAU * i / 40.0), 0, sin(TAU * i / 40.0))
				var b := Vector3(cos(TAU * (i + 1) / 40.0), 0, sin(TAU * (i + 1) / 40.0))
				for point: Vector3 in [a * inner, a, b, a * inner, b, b * inner]:
					tool.add_vertex(point)
		"spiral":  # tres brazos que se enroscan hacia el centro
			for arm in 3:
				for i in 16:
					var quad: Array[Vector3] = []
					for j in [i, i + 1]:
						var t: float = j / 16.0
						var angle := TAU * arm / 3.0 + t * 3.4
						var out := Vector3(cos(angle), 0, sin(angle))
						var width := 0.16 * t + 0.01
						quad.append(out * (0.08 + 0.92 * t))
						quad.append(out * maxf(0.08 + 0.92 * t - width, 0.0))
					for point: int in [0, 1, 2, 1, 3, 2]:
						tool.add_vertex(quad[point])
	tool.generate_normals()
	return tool.commit()


## Pirámide de `sides` caras desde una base de radio `radius` en `base` hasta `tip`.
static func _spike(tool: SurfaceTool, tip: Vector3, base: Vector3, radius: float, sides: int) -> void:
	var axis := (tip - base).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	for i in sides:
		var a := base + (u * cos(TAU * i / sides) + v * sin(TAU * i / sides)) * radius
		var b := base + (u * cos(TAU * (i + 1) / sides) + v * sin(TAU * (i + 1) / sides)) * radius
		for point: Vector3 in [a, b, tip]:
			tool.add_vertex(point)
