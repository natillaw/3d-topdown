class_name RunLog
extends RefCounted
## Registro de una partida de piso para que el servidor online valide lo jugado: cabecera (lo necesario para montar el
## mismo servidor) y las entradas de cada tick, guardando solo lo que cambia. La simulación no usa reloj ni azar global,
## así que repetir las entradas da el mismo final. Nada de lo registrado sale del reloj del PC.
## Uso: crear, pasar al servidor como opción `run_log`, llamar a `start(servidor)` antes del primer tick y guardar
## `to_bytes()`. Se usa var_to_bytes (no JSON) para conservar los números exactos.
## Límites conocidos: el ritmo (`pace`) solo se guarda al empezar (si cambia a mitad, la repetición diverge); el delta es
## fijo para toda la partida (el online debe simular siempre a 1/60); `from_bytes` valida la estructura, no los tipos de
## cada entrada: el servidor debe comprobarlos antes de repetir un registro que venga del cliente.

const VERSION := 1
const MAGIC := "PRUN"
const HEAD := 41  # magia (4) + versión (1) + tamaño sin comprimir (4) + sha256 de lo comprimido (32)
const MAX_SIZE := 64 * 1024 * 1024
## 4 horas a 60 ticks por segundo: más que eso no es una partida.
const MAX_TICKS := 4 * 60 * 60 * 60

var header: Dictionary = {}
## Ticks grabados (llamadas a `record`, no `world.tick`: con el ritmo frenado hay pasos que no lo avanzan).
var ticks := 0
var _entries: Array = []  # [tick, campos que cambian] o [tick, entrada entera, true] si desaparece algún campo
var _last: Dictionary = {}


## Toma la cabecera de un servidor de piso recién creado, con el ritmo ya puesto y antes de su primer tick.
func start(server: LocalServer, delta := 1.0 / 60.0) -> void:
	var player := server.world.player
	var number: int = server.get("floor_number")
	var save_path := String(server.get("save_path"))
	var saved := not save_path.is_empty()
	var tower: Dictionary = ProgressStore.load_tower(save_path).to_dict() if saved else {}
	header = {
		"format": VERSION,
		"data": data_hash(),
		"seed": server.world.rng.seed,
		"floor": number,
		"delta": delta,
		"pace": server.world.pace,
		"mission": (server.get("mission") as Dictionary).duplicate(true),
		"kit": (server.get("_kits")[0] as Dictionary).duplicate(true),
		"hero": player.export_state().duplicate(true),
		"tower": tower,
		"floor_state": ProgressStore.load_floor(number, save_path) if saved else {},
	}


func record(_tick: int, input: Dictionary) -> void:
	var now := input.duplicate(true)
	now.erase("tick")  # un contador del cliente cambiaría en cada entrada y la simulación no lo lee
	var changed := {}
	for key: Variant in now:
		if not _last.has(key) or var_to_bytes(_last[key]) != var_to_bytes(now[key]):
			changed[key] = now[key]
	if not now.has_all(_last.keys()):
		_entries.append([ticks, now, true])
	elif not changed.is_empty():
		_entries.append([ticks, changed])
	_last = now
	ticks += 1


func to_bytes() -> PackedByteArray:
	var raw := var_to_bytes({"header": header, "ticks": ticks, "entries": _entries})
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var out := MAGIC.to_ascii_buffer()
	out.resize(HEAD - 32)
	out.encode_u8(4, VERSION)
	out.encode_u32(5, raw.size())
	out.append_array(_sha256(packed))
	out.append_array(packed)
	return out


## null si no es un registro entero de esta versión. La suma evita descomprimir basura o un archivo cortado.
static func from_bytes(bytes: PackedByteArray) -> RunLog:
	if bytes.size() <= HEAD or bytes.slice(0, 4) != MAGIC.to_ascii_buffer() or bytes.decode_u8(4) != VERSION:
		return null
	var size := bytes.decode_u32(5)
	var packed := bytes.slice(HEAD)
	if size < 4 or size > MAX_SIZE or bytes.slice(9, HEAD) != _sha256(packed):
		return null
	var raw := packed.decompress(size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size:
		return null
	var data: Variant = bytes_to_var(raw)
	if not (data is Dictionary) or not (data.get("header") is Dictionary) or not (data.get("ticks") is int) \
			or not (data.get("entries") is Array) or data["ticks"] < 0 or data["ticks"] > MAX_TICKS:
		return null
	var previous := -1
	for entry: Variant in data["entries"]:
		if not (entry is Array) or entry.size() < 2 or not (entry[0] is int) or not (entry[1] is Dictionary) \
				or entry[0] <= previous or entry[0] >= data["ticks"]:
			return null
		previous = entry[0]
	var out := RunLog.new()
	out.header = data["header"]
	out.ticks = data["ticks"]
	out._entries = data["entries"]
	return out


## Monta un servidor con `make_server.call(header)`, le repite las entradas y lo devuelve; null si los datos del juego
## no son los de la grabación. Con partida guardada, `make_server` parte de header.hero, tower y floor_state.
func replay(make_server: Callable) -> Variant:
	if header.get("data") != data_hash() or not (header.get("delta") is float) or not (header.get("pace") is float):
		return null
	var server: Variant = make_server.call(header)
	if server == null:
		return null
	server.world.pace = header["pace"]
	var delta: float = header["delta"]
	var input := {}
	var next := 0
	for i in ticks:
		if next < _entries.size() and _entries[next][0] == i:
			var entry: Array = _entries[next]
			if entry.size() > 2:
				input = {}
			input.merge(entry[1], true)
			next += 1
		server.tick(input.duplicate(true), delta)
	return server


## Huella de todo lo que hay en res://data (balance, mapas, misiones). Sin "\r": igual en Windows y en Linux.
static func data_hash() -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	var folders: Array[String] = ["res://data"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub: String in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(sub))
		for file: String in DirAccess.get_files_at(folder):
			if file.get_extension() in ["json", "txt"]:
				var path := folder.path_join(file)
				context.update((path + "\n" + FileAccess.get_file_as_string(path).replace("\r", "")).to_utf8_buffer())
	return context.finish().hex_encode()


static func _sha256(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()
