# PixelCombat 3D: guía para agentes

Godot 4.7.2, GDScript. ARPG isométrico low poly. Diseño: `docs/DISENO.md`. Prioridades: `docs/ROADMAP.md`.
Código en inglés; comentarios, textos de pantalla y commits en español con tildes.

## Arquitectura
- Servidor autoritativo (`net/`, `game/sim/`) y cliente (`client/`) separados. El cliente manda un Dictionary de entrada y
  dibuja el Dictionary de estado que recibe; nunca lee ni cambia objetos de la simulación. Las reglas van en el servidor.
- Simulación en 2D con altura `z`, en px: 40 px = 1 m. Mundo 3D = (x/40, z/40, y/40).
- Determinismo: la simulación no usa reloj, nodos ni `randf()` global.
- Cámara fija ortogonal: pitch -35.264°, yaw 45°, size 9.75. Es igual para todos por el PvP; no cambiarla.
- Personajes: `LowpolyCharacter` (poner `sex` antes de `build()`), `client/fighter.gd` para combate.

## Reglas
- Toca solo los archivos que tu encargo te asigna. Si necesitas otro, dilo en el informe en vez de editarlo.
- El cambio más pequeño que lo resuelva bien. Sin dependencias nuevas ni descargas.
- Todo lo visible sigue `docs/ESTILO.md` y usa `client/art/` (`ArtKit`, `ArtFx`). Contorno solo en personajes.
- Arte y nombres propios: el video y Overgeared son inspiración, no material para copiar.
- Objetivo: 60 FPS en una GPU integrada a 1280x720. Comparte mallas y materiales, usa MultiMesh para lo repetido.

## Estado del trabajo
Lee `docs/CONTINUAR.md` primero: qué está hecho, a medias y pendiente. En la nube (Linux), prepara la máquina con `bash tools/nube.sh`.

## Godot en esta máquina
Ejecutable: `/c/Users/natha/AppData/Local/Programs/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe`
- SIEMPRE con `timeout` y salida a un archivo: un error de parseo en un script `-s` deja Godot colgado.
- Primera vez en una carpeta, o tras crear un `class_name`: `--headless --path <carpeta> --import`.
- Pruebas: `--headless --path <carpeta> -s res://tests/test_X.gd` (arena, pvp, city, creator, flow).
- Capturas: `--position 12000,12000 --audio-driver Dummy`, para no molestar al dueño con ventanas. Nunca en pantalla.
  Ejemplos en `tools/capture_*.gd` (usan la variable CAPTURE_DIR).
- No toques `user://character.json`: es la partida del dueño. Las fugas al salir ("resources still in use") son conocidas.
- **Todo Godot se lanza con `tools/godot.sh SEGUNDOS argumentos...`**: reparte turnos entre agentes para no sobrecalentar el PC.
- Cierra solo los procesos que hayas abierto tú.
- El PC del dueño llegó a 97 °C: UN solo proceso de Godot o Blender a la vez, con `nice -n 10`, `--max-fps 60` al dibujar
  y tandas de 60 s como mucho, con descanso entre ellas.
