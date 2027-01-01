# PixelCombat 3D

Diseño: `docs/DISENO.md`.

## Descargar y probar en el PC

Hace falta Godot 4.7.2. Con git: `git checkout main`, `git pull` y doble clic en `PROBAR_PISO_1.bat` (partida de prueba nueva, misión al azar) o en `JUGAR.bat` (tu partida normal). Sin git: en GitHub, **Code > Download ZIP**, descomprime y haz el mismo doble clic.

## Escenas y pruebas

- Menú (escena principal): `client/menu.tscn`
- Ciudad: `client/city.tscn` (E para hablar); creador: `client/creator.tscn`
- Práctica contra el bot: `client/arena.tscn`
- Duelo 1 contra 1: `.\tools\duelo_local.ps1 -Lag 80` (dos ventanas). Entre dos PC: uno crea la partida y el otro pone su IP; puerto UDP 24565.
- Creador de personaje: `godot --path . res://tools/preview_lowpoly.tscn`
- Pruebas: `godot --headless --path . -s res://tests/test_arena.gd` `test_pvp.gd`, `test_city.gd` y `test_creator.gd`
- Modelos: `bash tools/build_lowpoly.sh`

El cliente (`client/`) solo habla con `net/local_server.gd` mediante diccionarios.
Ritmo del combate: `LocalServer.TEMPO`. La simulación viene de `pixelcombat-2`.
