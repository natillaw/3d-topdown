# Continuar aquí (27 dic 2026)

Repositorio: `natillaw/3d-topdown` (público).

Para la sesión que siga este trabajo, en la nube o en el PC. Lee también `CLAUDE.md`, `docs/ROADMAP.md`, `docs/CLASES_KITS.md`,
`docs/MOVIMIENTO.md` y `docs/ESTILO.md`.

**Prioridad actual: la alpha jugable, [ALPHA.md](ALPHA.md). No se añade nada fuera de ella.**

## Piso 1: misiones al azar (1 ene 2027, rama `claude/adoring-allen-aad6e9`)
Construidas: cinco misiones (`rastro`, `fiebre`, `trato`, `fuga`, `sombra`) sorteadas por partida, secundarias, secreta y consecuencias en Albor.
Detalle, formato de datos y cómo forzar una misión: [pisos/PISO_01_MISIONES.md](pisos/PISO_01_MISIONES.md). `main` no tiene esto.
Pruebas nuevas: `test_missions`, `test_floor_steps`, `test_floor_missions`, `test_run_log`.
**Sigue:** 1) partida cronometrada del dueño (calibra la duración); 2) pisos 2-10 basados en [LORE.md](LORE.md), sin dar por ciertas sus cuatro decisiones (aplazadas).
Pendiente: el cliente aún no graba el registro de partida; los saltos de enemigos podrían cruzar el río; `kept_deal` en el piso 2 solo deja la marca.

## Cómo trabaja el dueño
- Habla español: responderle siempre en español, corto y claro. Quiere que se le avise al terminar cada cosa, con clip o imagen.
- El hilo principal orquesta (Opus): escribe buenos encargos para subagentes Sonnet, revisa, une a `main`, prueba y enseña.
  El guerrero y las animaciones los lleva un subagente Opus.
- Su PC llegó a 97 °C y lo usa para jugar: el trabajo pesado va en la nube.

## Preparar la nube
`bash tools/nube.sh` instala Godot para Linux e importa el proyecto (probado el 28 dic: las 9 pruebas pasan). Después, todo con
`bash tools/godot.sh SEGUNDOS ...`. Para capturas hace falta pantalla virtual, por ejemplo
`xvfb-run bash tools/godot.sh 60 --rendering-method gl_compatibility ...`; sin GPU los FPS no sirven como medida y el aspecto puede variar.
Pruebas: progress, mage, archer, rogue, kit, arena, pvp, flow, city, creator, warrior_anims, town, craft, enemies, floor, compile, shop, talents, story, missions, floor_steps, floor_missions, run_log. La crónica del pueblo se lee con `-s res://tools/sim_town.gd`. Tras unir ramas, `--import` primero.

## Lo que pidió en su última prueba (27 dic)
1. HECHO en `main`: mantener clic carga de una vez, sin golpe previo (`_read_input`, `_show_raise` en `player_sim.gd`; toque < 0,18 s = básico).
   Si el pesado está enfriándose o falta recurso, mantener da básicos. Falta verlo en pantalla. El pícaro lo hereda al unir `main`.
2. HECHO en `main`: destello de 3,8 a 5 m. Flechas rápidas de 1,08 a 2,06 s el combo, con más daño por flecha (0,6 / 0,6 / 0,5 x 2).
3. HECHO en `main`: el atrapado por el **vórtice** o el gancho tiene pose de arrastrado (marca `DragMark` en el servidor, capa `_dragged` en
   `client/fighter.gd`). Por mejorar: se ve algo quieto cuando ya está en el centro, y en el gancho manda la reacción al golpe.
4. PENDIENTE: pulir mucho andar, atacar y moverse en TODAS las clases, y las transiciones entre ellos.
5. PENDIENTE: pulir los combos de todas. El del mago (Vórtice y luego Meteoro) le gustó mucho: es el ejemplo a seguir.
6. PENDIENTE: que tirar habilidades compense siempre más que solo básicos, en todas las clases. Medir qué parte del daño sale de los
   básicos jugando bien (objetivo: menos del 40 %) y que machacar solo el clic pierda contra el bandido. El arquero era "muy OP".

## Pulido de movimiento (28 dic)
En `main`: primera vuelta común a las cuatro clases (pies, brazos, salida de los golpes) y remates grandes sobre un abierto en guerrero y pícaro.
Se mide con `tools/fluidez.tscn -- class=rogue sex=female` (patinaje, giros bruscos, pies bajo el suelo, poses congeladas).
Segunda y tercera vuelta en `main`: combos encadenados, revés del guerrero en barrido, pies que no patinan, codos del arquero, grito con llamas bajas. Falta: el reposo del pícaro mirando abajo a la izquierda. Las evoluciones del guerrero tienen clips, pero `evolutions` está vacío en `warrior.json`: aún no se eligen.

## Habitantes con memoria: HECHO en `main` (28 dic)
26 habitantes, rumores, diálogo con respuestas y talleres cerrados hasta `artisans_rescued`. Mentes en `data/npc_minds.json`, reglas en `game/world/npc_mind.gd` y `town_mind.gd`, crónicas con `tools/sim_town.gd`.
Los pisos apuntan actos con `tower.memory.record(acto, piso, etiquetas)` y `tower.complete(n)`. El capitán del piso 1: `spared_captain` o `delivered_captain`.
Encargos (8, dos a la vez, J para verlos) y sucesos del pueblo (4) en `data/town_jobs.json` y `game/world/town_jobs.gd`; dos encargos esperan las marcas `vado_water` y `vigia_whistle`, que deben poner los pisos 2 y 7. El maestro se consulta con `TownMind.master_opinion(torre, clase)`.
La historia escrita del piso 1 está en `data/floors/floor_01_story.json` (se lee con `FloorStory`; el piso debe mostrarla: `tower.memory.record(opción.deed, 1)` y `tower.complete(1)`; las frases de vuelta ya las dice el pueblo). Ropa del pueblo en `data/town_clothes.json`. El precio del pueblo ya se aplica a los encargos de fabricación.

## Enemigos humanos del piso 1: HECHO en `main` (28 dic)
Matón, arquero, Capitán del Cuervo y grupos (dos atacan a la vez). Números del piso en `floors.1` de `data/enemies/bandits.json`. Falta colocarlos en el piso y ajustar al capitán con el mago (138 s) y el arquero (demasiado fácil).

## Piso 1: se juega entero (rama `piso1`)
Es hoy la misión `clasico`: la que conservan las partidas que ya lo habían empezado.
Mapa de 160x120 (`tools/make_floor_01.py` genera `floor_01.txt`), cuatro actos como datos (`floor_01.json` `acts`, textos en `floor_01_story.json`, motor en `net/floor_acts.gd` y `net/floor_server.gd`), decisión sobre Ivo, `tower.complete(1)`, vuelta a Albor, guardado en disco, hogueras que se activan al pasar, limos y arañas, y red de seguridad (-12 % de vida de Ivo por derrota, hasta la mitad). Completado, se puede volver a por materiales.
Prueba: `tests/test_floor.gd -- warrior|rogue|mage|archer` (un proceso por clase, ~2 min en paralelo). Capturas: `tools/capture_floor.tscn`.
Simplificado: el puente son tres oleadas y queda arreglado; que el otro campamento esté alertado solo cambia el diálogo; no hay escolta.
Falta: medir la duración con una persona (estimación 20-30 min) y la reacción del pueblo más allá de lo que ya hace `habitantes`.

## Progreso, inventario y equipo: HECHO en `main` (28 dic)
Guardado en `user://progress.json` (`net/progress_store.gd`), órdenes en `net/inventory_api.gd`, pantalla con la tecla I. Solo existe un set 3D (`knight`), teñido.
Elegir clase, prendas, armas a la vista y oficios (`docs/OFICIOS.md`, `net/craft_api.gd`): en `main`.
Unido a `main` el 28 dic (en marcha en `progreso`: talentos que cambien el juego y armaduras de tela y cuero):
- `game/lore.gd` y `tests/test_compile.gd`; pelo oculto bajo las prendas; la arena entra con tu clase.
- Economía: bolsa de los bandidos (`items.json loot.humanoid_gold`, ~65 de oro por vuelta al piso 1), Tienda con compra y venta
  (`net/shop_api.gd`, F junto a la puerta) y azul al 2,5 % como mucho al fabricar antes del piso 5.
- Niveles 1-10: un talento en los niveles 2, 4, 6, 8 y 10 (tecla T en la ciudad). El piso aún no avisa de la subida ni abre talentos.
  `tower.json completion_xp` no lo da nadie; si se conecta, hay que rebajar `kill_xp` o se llegará muy por encima del 10.

## Bandido espadachín: HECHO en `main` (28 dic)
Persigue, desvía, finta, castiga el machaque y se enfurece. Números y medidas en `docs/kits/BANDIDO.md`. Solo clic pierde con las cuatro clases.
El mago ya está ajustado: A 83 %, B 96 % (`docs/kits/MAGO.md`). En marcha en `mago`: duelos entre las cuatro clases.

## Pícaro: HECHO en `main` (28 dic)
Jugable, con sus 10 habilidades; números en `docs/kits/PICARO.md`. Para el pulido: en reposo parece ir a la pata coja vista de lado, en la Danza
se solapa con el enemigo y corriendo de espaldas se distingue poco. Duelo contra el guerrero: 38 % (juego A) y 62 % (juego B), justo en el borde.

## Mago: HECHO en `main` (28 dic)
Meteoro, dardos, rayo por orbes, orbes que no atraviesan el sombrero, Cadena que premia abrir antes. Números en `docs/kits/MAGO.md`.
Por revisar: el dardo lanzado retrocediendo pega x0,22 (quizá demasiado poco cuando esté el bandido nuevo).

## Arquero: HECHO en `main` (28 dic)
Concentración 10 por disparo, castigo al quedarse sin ella, animaciones nuevas, cepo, lluvia y perfecto legibles. Números en `docs/kits/ARQUERO.md`.
Segunda vuelta también en `main`: verde propio, retrocede mirando al blanco, pies que no patinan y remate grande.

## Ramas a medias (sin revisar ni probar; se cortaron por el límite de uso)
| Rama | Qué es | Qué falta |
|---|---|---|
| `worktree-agent-aeda77197152888b2` | Interfaz pintada, en pausa | Más adelante |

El resto de ramas `worktree-agent-*` ya están unidas a `main`.

## Después
Duelos entre las cuatro clases (40-60 % por pareja), bandido que sepa acercarse a los que atacan de lejos y no sea tan fácil, arena con el nivel de la ciudad,
evoluciones de nivel 10 (guerrero: Berserker sin bloqueo y solo con parry, Muro, Caballero), interfaz pintada y sonido; luego inventario,
forja, enemigos y piso 1. No hay salto en el juego; Espacio queda reservado.
