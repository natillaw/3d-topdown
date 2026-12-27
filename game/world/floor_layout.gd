## FloorLayout — descripcion de un escenario jugable: el patio de entrenamiento,
## la ciudad o un piso de la torre.
##
## Es solo datos (limites, obstaculos, enemigos, portales, edificios, tema de
## color). Lo producen `Layouts` (patio y ciudad) y `TowerGenerator` (pisos); lo
## consume `CombatWorld.load_layout()` para simular y `Arena` para dibujar. Todo
## lo que ve el jugador de un piso sale de aqui, por eso es determinista: la misma
## semilla da el mismo layout.
class_name FloorLayout
extends RefCounted

const KIND_TRAINING := "training"
const KIND_CITY := "city"
const KIND_FLOOR := "floor"
## El Coliseo (PvP): duelos contra un rival con las reglas normalizadas de data/rules.json.
const KIND_ARENA := "arena"

var id: String = ""
var kind: String = KIND_TRAINING
var title: String = ""
## Tamaño total del mapa, muros incluidos.
var size: Vector2 = Vector2(960.0, 640.0)
var wall: float = 40.0
## Holgura de colision contra los muros de arboles (px); la fija el generador segun el bioma.
var wall_margin: float = 0.0
## Zona jugable si no es "todo menos los muros" (la ciudad reserva arriba el borde
## de los edificios). Rect2() vacio = usar size menos muros.
var play_area: Rect2 = Rect2()
var theme: Dictionary = {}
## [{position: Vector2, radius: float}]
var obstacles: Array = []
## [{position: Vector2, auto_attack: bool}]
var dummies: Array = []
## [{id: StringName, position: Vector2, required: bool}]
var enemies: Array = []
## Puntos de interaccion: [{id, position, radius, label, action, requires_complete}]
## action: "to_city", "to_training", "to_floor:N", "next_floor" o "building:id".
var portals: Array = []
## Fachadas decorativas (ciudad): [{id, rect, label, color}]
var buildings: Array = []
var torches: Array = []
## Peligros fijos del suelo: [{kind: "mud"|"spikes"|"poison_pool", position, radius}] (ver data/hazards.json).
var hazards: Array = []
## Campamentos y patrullas del piso: [{position, group, kind: "camp"|"pack", size}] (los props van en `props`).
var camps: Array = []
## Aldea refugio del piso: {position, radius, name} o {} (ver VillageGen). Dentro: zona segura, los enemigos no entran.
var village: Dictionary = {}
## Puntos de diseno de un piso hecho a mano (AuthoredFloor): clave -> [Vector2]. Vacio en la sala de relleno (pisos sin mapa).
var authored_anchors: Dictionary = {}
## Contenido extra del piso (data/floor_features.json) tal como se aplico; vacio si no hay.
var features: Dictionary = {}
## Modificador del piso (data/floor_modifiers.json) o {}.
var modifier: Dictionary = {}
## Nodos de recoleccion: [{kind: "ore"|"herb"|"wood", position: Vector2}]
var resources: Array = []
## Mapa de casillas (pisos grandes y ciudad); null = escenario plano de siempre.
var grid: TileGrid = null
## Objetos de mision: [{kind, position, group, channel, requires, label}]
var interactables: Array = []
## Decorado con colision ya reservada en el mapa (arboles, barriles...): [{kind, position}].
var decor: Array = []
## Props de la ciudad dibujados en codigo (CityProp): [{kind, position (pie), variant}].
var props: Array = []
## Personajes no jugadores: [{id, name, station, position, look, equipment}].
var npcs: Array = []
## Casillas de edificio (se dibujan como suelo pavimentado): [Vector2i].
var footprints: Array = []
## Elementos gigantes de fondo (la Torre): [{kind, position (pie), width}].
var landmarks: Array = []
## Enemigos que aparecen despues (oleadas, jefe tras la prueba): mismas claves que `enemies`.
var deferred_enemies: Array = []
## Plan de misiones del piso (ver MissionGen): {missions: [..], time_limit: s}.
var mission_plan: Dictionary = {}
## Heroe rival del piso (mision "duel"): {id, position}. Vacio si no hay. Lo crea RivalDirector al entrar al piso.
var rival: Dictionary = {}
## Coliseo: muros rectos [{from, to}] (su colision va en `obstacles`, ocultos) y los dos puntos de salida.
var walls: Array = []
var arena_spawns: Array = []
var player_spawn: Vector2 = Vector2.ZERO
var floor_number: int = 0
var tier: int = 0
## Bioma (clave del tileset: forest, cave, ruins...) y estilo de mapa (field, caves...).
var biome: String = "forest"
var style: String = ""
## Escala de vida/dano/XP de los enemigos del piso (1 = base).
var enemy_scale: float = 1.0
## Pared de equipo del piso: {health, damage} extra sobre los enemigos (ver TowerCatalog.gear_wall).
var enemy_wall: Dictionary = {"health": 1.0, "damage": 1.0}
## {type: "clear"|"boss", label: String}
var objective: Dictionary = {}
var seed_value: int = 0


## Zona jugable (donde se mueve el jugador).
func bounds() -> Rect2:
	if play_area.size.x > 0.0 and play_area.size.y > 0.0:
		return play_area
	return Rect2(wall, wall, size.x - wall * 2.0, size.y - wall * 2.0)


## Tema por defecto: la piedra azulada del patio de entrenamiento.
static func default_theme() -> Dictionary:
	return {
		"name": "Patio",
		"background": Color(0.045, 0.05, 0.07),
		"floor": Color(0.13, 0.14, 0.18),
		"floor_dark": Color(0.10, 0.11, 0.145),
		"floor_light": Color(0.165, 0.175, 0.215),
		"wall": Color(0.17, 0.18, 0.23),
		"wall_dark": Color(0.11, 0.12, 0.155),
		"wall_light": Color(0.24, 0.25, 0.31),
		"accent": Color(0.78, 0.60, 0.28),
		"emblem": false,
	}


## Completa un tema parcial (por ejemplo de data/tower.json, con colores en listas
## [r, g, b]) con los valores por defecto y convierte las listas en Color.
static func make_theme(partial: Dictionary) -> Dictionary:
	var theme := default_theme()
	for key: String in partial:
		var value: Variant = partial[key]
		if value is Array and (value as Array).size() >= 3:
			var color: Array = value
			theme[key] = Color(float(color[0]), float(color[1]), float(color[2]), float(color[3]) if color.size() > 3 else 1.0)
		else:
			theme[key] = value
	return theme


## Volcado a diccionario (tests de determinismo y depuracion).
func to_dict() -> Dictionary:
	return {
		"id": id,
		"kind": kind,
		"size": [size.x, size.y],
		"bounds": [bounds().position.x, bounds().position.y, bounds().size.x, bounds().size.y],
		"floor": floor_number,
		"tier": tier,
		"scale": enemy_scale,
		"style": style,
		"biome": biome,
		"spawn": [player_spawn.x, player_spawn.y],
		"obstacles": obstacles.map(func(o: Dictionary) -> Array: return [o["position"].x, o["position"].y, o["radius"]]),
		"enemies": enemies.map(func(e: Dictionary) -> Array: return [String(e["id"]), e["position"].x, e["position"].y, bool(e.get("required", true))]),
		"resources": resources.map(func(r: Dictionary) -> Array: return [String(r["kind"]), r["position"].x, r["position"].y, bool(r.get("rich", false))]),
		"interactables": interactables.map(func(o: Dictionary) -> Array: return [String(o["kind"]), o["position"].x, o["position"].y, String(o.get("group", ""))]),
		"missions": mission_plan,
		"rival": [] if rival.is_empty() else [String(rival["id"]), rival["position"].x, rival["position"].y],
		"portals": portals.map(func(p: Dictionary) -> Array: return [String(p["id"]), p["position"].x, p["position"].y, String(p["action"])]),
		"objective": objective,
	}


## Colision de los props dibujados por arena.gd en los pisos y aldeas: [desplazamiento en x, radio] de cada circulo oculto
## (el centro queda 4 px sobre el pie del sprite; bancos y carretas llevan dos circulos). La ciudad (`KIND_CITY`) no usa esta
## tabla para sus props de calle: los vistio `Layouts._dress_city` con sus propios circulos. Planos (camastro, parterre,
## anillo de la plaza), el estandarte de campamento (un palo) y bancos y maceteros de aldea (cerraban su plaza) no bloquean.
const PROP_COLLISION := {
	"camp_fire": [[0.0, 11.0]], "camp_tent": [[0.0, 20.0]], "camp_crate": [[0.0, 11.0]], "camp_barrel": [[0.0, 10.0]],
	"camp_armory": [[0.0, 15.0]], "camp_watchtower": [[0.0, 18.0]], "camp_sack": [[0.0, 9.0]], "camp_palisade": [[0.0, 13.0]],
	"lamppost": [[0.0, 7.0]], "wagon": [[-12.0, 17.0], [12.0, 17.0]],
	"banner": [[0.0, 8.0]], "brazier": [[0.0, 12.0]], "statue": [[0.0, 12.0]], "stall": [[-18.0, 18.0], [18.0, 18.0]],
}


## Obstaculos ocultos de un prop (lista vacia si no bloquea, o si esta en un paso estrecho y se pasa `grid`: ahi un
## circulo solido podia cerrar la entrada de un fuerte o una estancia, asi que se deja decorativo).
static func prop_obstacles(kind: String, foot: Vector2, grid: TileGrid = null, layout_kind: String = KIND_FLOOR) -> Array:
	var out: Array = []
	if not PROP_COLLISION.has(kind):
		return out
	if layout_kind == KIND_CITY and not kind.begins_with("camp_"):
		return out
	if grid != null and not _roomy(grid, foot):
		return out
	for circle: Array in PROP_COLLISION[kind]:
		out.append({"position": foot + Vector2(float(circle[0]), -4.0), "radius": float(circle[1]), "hidden": true})
	return out


## true si algun enemigo o punto de uso (suministros, notas, cofres...) de `layout` queda dentro o pegado al circulo `blocker`:
## el prop se queda decorativo para no enterrar al enemigo ni dejar un objeto sin sitio donde usarlo (los campamentos ponen
## a su guardia sobre la hoguera y los suministros junto a las cajas).
static func occupied(layout: FloorLayout, blocker: Dictionary) -> bool:
	var reach := float(blocker["radius"]) + 26.0
	for enemy_value: Variant in layout.enemies:
		if ((enemy_value as Dictionary)["position"] as Vector2).distance_to(blocker["position"]) < reach:
			return true
	for object_value: Variant in layout.interactables:
		if ((object_value as Dictionary)["position"] as Vector2).distance_to(blocker["position"]) < reach + 6.0:
			return true
	return false


## Hueco amplio: la casilla del pie, sus 8 vecinas y 2 casillas en cruz son transitables.
static func _roomy(grid: TileGrid, foot: Vector2) -> bool:
	var cell := grid.world_to_cell(foot)
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if grid.blocks_move(cell.x + dx, cell.y + dy):
				return false
	for dir: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
		if grid.blocks_move(cell.x + dir.x, cell.y + dir.y):
			return false
	return true


## Obstaculo de una hoguera de descanso (objeto interactuable "campfire", tambien la que coloca el jugador).
static func campfire_obstacle(at: Vector2) -> Dictionary:
	return {"position": at + Vector2(0.0, -4.0), "radius": 8.0, "hidden": true}
