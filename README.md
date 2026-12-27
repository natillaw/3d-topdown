# PixelCombat 3D

Diseño: `docs/DISENO.md`.

- Menú (escena principal): `client/menu.tscn`
- Ciudad: `client/city.tscn` (E para hablar); creador: `client/creator.tscn`
- Práctica contra el bot: `client/arena.tscn`
- Duelo 1 contra 1: `.\tools\duelo_local.ps1 -Lag 80` (dos ventanas). Entre dos PC: uno crea la partida y el otro pone su IP; puerto UDP 24565.
- Creador de personaje: `godot --path . res://tools/preview_lowpoly.tscn`
- Pruebas: `godot --headless --path . -s res://tests/test_arena.gd` `test_pvp.gd`, `test_city.gd` y `test_creator.gd`
- Modelos: `bash tools/build_lowpoly.sh`

El cliente (`client/`) solo habla con `net/local_server.gd` mediante diccionarios.
Ritmo del combate: `LocalServer.TEMPO`. La simulación viene de `pixelcombat-2`, con salto y altura añadidos.
