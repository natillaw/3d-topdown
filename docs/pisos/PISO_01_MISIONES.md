# Piso 1 · Misiones al azar (la linde del Cuervo)

**Aprobado por el dueño el 1 ene 2027; construido en la rama `claude/adoring-allen-aad6e9`, falta su prueba con cronómetro.**
Primera mitad: qué vas a jugar. Segunda mitad (desde «Para los agentes»): cómo está construido y cómo se prueba.

## La idea
- La historia no cambia: los artesanos vuelven a Albor (`artisans_rescued`) y Ivo Salas acaba libre o entregado (`spared_captain` o `delivered_captain`). Los pisos 2 y 3 dependen de eso.
- Cambia **cómo** ocurre. Mismo mapa de 160x120 (`floor_01.txt` no se toca).
- Al entrar no se anuncia nada. El objetivo dice: «Averigua qué ha pasado en la linde».
- El juego nunca enseña el nombre de la misión ni dice que hay cinco.
- El servidor no manda al cliente cuál es la misión ni lo que aún no se puede ver. `floor_view` solo manda lo que está a la vista.

## 20 o 40 minutos
- Cada misión tiene **una deducción**: la respuesta está en uno de tres sitios y tu semilla decide en cuál. Una guía no te la destripa.
- Tres pistas en la llegada y el camino señalan el sitio bueno. Si aciertas, te ahorras los otros dos.
- Equivocarse no es fallar: cuesta una pelea y un rodeo, y deja material y otra pista. Tras dos errores, un personaje te dice con palabras dónde es el tercero.
- Nunca hay flecha de guía, ni deduciendo ni después. Te orientas con el texto del objetivo, que nombra lugares («al norte, pasado el arroyo»), con lo que dicen los personajes y con lo que ves (humo, luz, huellas).
- La única excepción es un artefacto brújula encontrado en una misión (en el piso 1, solo en `fuga`).

| Parte | Minutos (estimación) |
|---|---|
| Ruta directa: llegada 4 · objetivos 8 · giro 4 · final 4 | 20 |
| Extra explorando: dos sitios equivocados 7 · dos secundarias 6 · secreta 4 · cofres, vetas y notas 3 | +20 |
| Explorándolo todo | 40 |

Medido hoy con bots (1 ene 2027, piso actual; las cuatro clases lo completan):

| Clase | Total (min) | Peleando (min) | Andando (m) | Muertes |
|---|---|---|---|---|
| Guerrero | 6,3 | 4,9 | 787 | 0 |
| Pícaro | 6,0 | 4,6 | 1311 | 0 |
| Mago | 7,7 | 6,0 | 1150 | 0 |
| Arquero | 10,7 | 8,8 | 1371 | 3 |

Los bots no leen ni dudan. Fórmula provisional para una persona: pelea x2 + (metros / 4,25 m/s) x1,3 + 3-4 min de leer y mirar.
Da unos 17 min para el guerrero y unos 28 para el arquero. **Es una suposición:** hay que calibrarla con una partida tuya cronometrada.

Las cinco misiones nuevas, en minutos **estimados** para una persona a partir de los bots (sin calibrar):

| Misión | Directo, guerrero (6 variantes) | Explorador, guerrero / pícaro |
|---|---|---|
| `rastro` | 15-19 | 30 / 33 |
| `fiebre` | 14-15 | 26 / 28 |
| `trato` | 12-21 | 34 / 31 |
| `fuga` | 13-20 | 29 / 29 |
| `sombra` | 10-17 | 29 / 32 |

El bot directo ya sabe el sitio bueno y no lee: una persona tardará más. Entre semillas varía 3-4 min.
La más corta es `sombra` con el silbato en la boca del puente y el giro `relevo`.
Los bots completaron todas las partidas: las 30 variantes con guerrero y las cuatro clases en una variante de cada misión.
Para alargar, hay pasos nuevos sin pelea en `trato` (frasco de prueba), `fuga` (hierbas) y `sombra` (aceite de Beno y hierbas).
Cruzar el mapa andando es cosa de un minuto: la duración sale de peleas, pistas y decisiones, no de caminar.

## Las piezas
Misión = llegada + objetivos + giro + final. Siempre son cuatro actos, así la experiencia por acto no cambia. Las misiones con menos peleas (`fiebre`, `fuga`, `sombra`, `trato`) pagan la diferencia al cumplir objetivos.
Hay cinco llegadas (una por misión), cinco giros compartidos y cinco finales.
Cada misión admite dos giros y la semilla elige uno: 5 misiones x 2 giros x 3 sitios = **30 variantes**; con 3 parejas de secundarias, **90**.
El puente está cortado hasta el acto 3 en todas (no se puede saltar el orden). El giro decide cómo se abre.

| Giro | Qué pasa |
|---|---|
| `puente_roto` | Tablones y oleadas (ya existe) |
| `enfermeria` | Gente de Garrick viene a quemar la tienda de los enfermos; la defiendes. Después Ivo baja el puente |
| `traicion` | El canje era la trampa de un tercero: alcánzalo antes de que corte la cuerda del puente |
| `relevo` | El cambio de guardia llega antes de tiempo: sal sin que te vean o ábrete paso |
| `persecucion` | Los Cuervos os siguen: lleva al grupo de un punto a otro con emboscadas y cruza |

## Las cinco misiones
Las pistas son un **ejemplo de tono** para un solo sitio. Se escribe un juego de tres por cada sitio (tres por misión).

### 1. `rastro` · «Las rodadas» (rastrear y liberar)
Es la versión nueva del piso actual: añade la búsqueda de las llaves y el giro `relevo`.

| | |
|---|---|
| Llegada | Nuno herido y el carro volcado |
| Deducción | ¿Quién lleva las llaves de las jaulas? Carro del campamento sur · tienda de las brasas · puesto de la boca del puente |
| Pistas (brasas) | «El de las llaves cojea del frío: no se aparta de un fuego.» · «Una anilla rota: las pisadas dejan el carro y van a las brasas.» · «Trapo con grasa de cerradura y ceniza aún tibia.» |
| Objetivos | Liberar a los cuatro (norte) y recuperar las herramientas (sur), en cualquier orden. Con llaves, las jaulas se abren en silencio; sin ellas, forzarlas: ruido y refuerzos |
| Giro | `puente_roto` o `relevo` |
| Final | Duelo con Ivo y decisión (ya existe) |
| Decisiones | Ivo libre o entregado |

### 2. `fiebre` · «Once toses» (investigar y curar)
| | |
|---|---|
| Llegada | Un chico del Cuervo con fiebre suelta el cuchillo y pide ayuda junto al arroyo |
| Deducción | ¿Qué agua los enferma? Fundición de la cueva · arroyo de la cuesta sur · charca del soto |
| Pistas (cueva) | «Los enfermos llenan el odre donde gotea la piedra.» · «En el arroyo saltan ranas: esta agua está sana.» · «Un odre tirado huele a metal quemado y tiene polvo gris en la boca.» |
| Objetivos | Cortar la causa, juntar tres hierbas y llevárselas a Mira. Con el remedio en la mano, el campamento norte no te ataca si no atacas (tregua) |
| Giro | `enfermeria` o `puente_roto` |
| Final | Sin duelo: Ivo entrega las llaves |
| Decisiones | Sobre Ivo, y sobre el remedio: compartirlo o traerlo a Albor |

### 3. `trato` · «El trato» (negociar y descubrir quién miente)
| | |
|---|---|
| Llegada | Un mensajero con trapo blanco: los artesanos a cambio de la caja de medicinas |
| Deducción | Tres dicen hablar por Ivo (brasas · cuesta norte · boca del puente). Solo uno dice la verdad |
| Pistas (puente) | «El trapo del mensajero tiene musgo de río.» · «Sus huellas vuelven hacia el agua, no hacia las cuestas.» · «Nota: “Quien hable por mí pedirá medicinas, no monedas”.» |
| Objetivos | Recuperar la caja de medicinas (sur) y cerrar el trato con el verdadero. Los falsos te emboscan |
| Giro | `traicion` o `puente_roto` |
| Final | Canje cara a cara en el claro. Cumplir, o romper el trato: solo entonces hay duelo |
| Decisiones | Cumplir: Ivo queda libre. Romper: duelo e Ivo entregado |

### 4. `fuga` · «Cuatro huellas» (buscar y escoltar)
| | |
|---|---|
| Llegada | Jaula rota y cuerdas cortadas: no hay nadie. Los artesanos se han escapado y se esconden |
| Deducción | Tomás deja muescas, Mira hierbas ordenadas, Brann hace ruido. Lena, que sabe salir, no deja rastro (y hay uno falso): cueva · soto · cruce del oeste |
| Pistas (soto) | «El rastro a la cueva pisa con todo el pie. Lena no pisa así.» · «Preguntó dónde no se ve el humo entre los árboles.» · «Helecho en su manga: solo crece al noroeste.» |
| Objetivos | Reunirlos y llevarlos al puente. Te siguen; no mueren: si hay pelea se agachan y esperan |
| Giro | `persecucion` o `puente_roto` |
| Final | Sin duelo: Ivo cuelga del puente. Subirlo y dejarlo ir, o subirlo atado para la guardia |
| Decisiones | Sobre Ivo, y volver por las herramientas durante la huida o dejarlas |
| Brújula | La «brújula del contramaestre», escondida y opcional. Marca `has_compass`. Mientras dura el piso, señala al artesano perdido más cercano. A Lena no la señala nunca: dónde está es la deducción |

### 5. `sombra` · «Sin un grito» (infiltrarse)
| | |
|---|---|
| Llegada | Un cuerno y una voz: «al primer ruido, uno menos». Nuno, escondido, susurra |
| Deducción | ¿Dónde está el silbato con la contraseña? Brasas · cuesta sur · boca del puente |
| Pistas (cuesta sur) | «El del silbato no duerme al fuego: vigila por donde bajan al carro.» · «Un cordel roto en el camino que baja.» · «Dos notas cortas suenan abajo, lejos del río.» |
| Objetivos | Abrir las cuatro jaulas sin alarma y cortar la cuerda del cuerno. Si te ven no pierdes: salta la alarma, se llevan a uno al claro y hay que ir a por él (camino largo) |
| Giro | `relevo` o `persecucion` |
| Final | Ivo, solo y agotado junto al fuego: irte con su sello y dejarlo dormir (libre), o despertarlo, duelo y a la guardia (entregado) |
| Decisiones | Sobre Ivo, y sobre el desertor de la quinta jaula |

## Secundarias y secreta
No se anuncian: se encuentran. Salen dos de tres, según la semilla. Ninguna pide matar.

| Secundaria | Qué haces | Acto |
|---|---|---|
| La bolsa de Orla | Encontrarla y devolverla (ya tiene eco en el piso 12) | `found_orla_pouch` (en los datos heredados) |
| Las riendas de Beno | Enterrar al mayoral con tres piedras y sus riendas | `buried_beno` |
| Los cepos | Desarmar tres cepos y soltar al animal atrapado | `freed_animal` |

**Secreta, «Los cuatro mojones»** (en las cinco misiones, sin marcador): las muescas de la cueva dan un orden (según la semilla). En el santuario viejo hay cuatro piedras que se tocan en ese orden; el bosque canta y se abre el cofre épico que hoy está a la vista allí. Acto `sang_to_forest`. Si te equivocas, la serie empieza otra vez, sin castigo. La cueva se puede ver desde el acto 2, pero el santuario está al otro lado del puente: se completa a partir del acto 3. La nota de Garrick del soto (`garrick_name_1`) sigue igual.

## Consecuencias en Albor
Cada acto nuevo deja al menos tres frases de vecinos, una cosa visible en la plaza y un efecto de juego. El sistema ya existe (actos, marcas, opiniones, recargos, encargos por marca y objetos al volver). Precios: cada punto de cariño baja 1 % (hasta 15 %); un recargo suma 25 %. Ninguna opción es la buena: cada una da y quita.

| Misión | Decisión | Acto | Efecto de juego | Se ve en la plaza |
|---|---|---|---|---|
| Todas | Ivo libre o entregado | `spared_captain` / `delivered_captain` | Ya hecho | Ya hecho |
| `rastro` | Ninguna más | | | |
| `fiebre` | Compartir el remedio | `shared_remedy` | Mira te aprecia y fía, pero falta medicina: la alquimista cobra +25 % | Cuencos y trapos vacíos en la puerta de Mira |
| `fiebre` | Traerlo a Albor | `kept_remedy` | Sin recargo; Mira te lo reprocha; el cazador ya no oye toses | Estante de frascos lleno |
| `trato` | Cumplir | `kept_deal` | El gremio desconfía; los Cuervos te dejarán hablar en el piso 2 (solo deja la marca) | Trapo blanco atado a la puerta de la muralla |
| `trato` | Romper | `broke_deal` | El gremio paga recompensa; nadie del Cuervo vuelve a negociar contigo (marca) | Cartel de recompensa pagada en el gremio |
| `fuga` | Volver por las herramientas | `saved_tools` | Una oleada más; los talleres abren con un encargo de regalo o rebajado | El carro de herramientas junto a la fragua |
| `fuga` | Dejarlas | `left_tools` | Salís antes; los talleres abren igual, pero cobran +25 % hasta completar el piso 2 | Bancos de taller vacíos |
| `sombra` | Liberar al desertor de la quinta jaula | `freed_deserter` | Vecino nuevo en Albor con un encargo | El vecino nuevo junto al pozo |
| `sombra` | Dejarlo | `left_deserter` | Rumor y miedo; no aparece | Una capa del Cuervo colgada en la muralla |
| Secundaria | Devolver la bolsa | `found_orla_pouch` | Orla te hace precio de amigo (cariño) | Puesto de muestras de Orla |
| Secundaria | Enterrar a Beno | `buried_beno` | Ottis te invita: una comida gratis | Flores en la taberna |
| Secundaria | Desarmar los cepos | `freed_animal` | El cazador te ofrece un encargo | Un corzo manso en la plaza |
| Secreta | Los cuatro mojones | `sang_to_forest` | Perrin o la vidente te dan una pista del piso 2 (además del cofre épico) | Campanillas de viento en casa de Perrin |

Los modelos de la plaza son sencillos (`client/town_props.gd`).

---

# Para los agentes

## Qué se reutiliza y qué no
- `net/floor_acts.gd`: entero. El montador produce el mismo formato `acts`; se añaden `only` (paso según una elección o resultado anterior; también lo pide PISO_02.md) y los pasos laterales.
- `game/world/mission_gen.gd`: solo en parte. Es para mapas generados y produce un `mission_plan` que nadie ejecuta en el juego 3D (no existe la clase `Mission`). Se reutilizan el sorteo con pesos (`_pick_template`), los puntos con nombre (anchors) y la regla de no sortear nada que no se pueda cumplir, con un `check()` propio.
- `game/quests/seed_manager.gd` (`SeedManager`): sí. `QuestManager`: no; es del juego 2D y sobra.

## Semilla y guardado
- `TowerState.world_seed` vale 20261110 para todos: «semilla jugador + piso» daría hoy la misma misión a todo el mundo. Se añade `player_seed`, creada una vez por el servidor al crear la partida (en `ProgressStore`, fuera de la simulación). `world_seed` no se toca.
- Misión: `SeedManager.rng([player_seed, piso, "mission"])`; las variantes, con otra clave.
- Se guarda lo resuelto en la torre: `missions: {"1": {id, version, picks, flags}}`. Ampliar la bolsa no cambia una misión empezada.
- Los `acts` y grupos de `floor_01.json` no se tocan: son la misión `clasico`, fuera del sorteo.
- Partidas con el piso 1 empezado o completado siguen en `clasico`, con su guardado por números, sin convertir nada.
- El dato `pool` de `floor_01_missions.json` dice qué misiones se sortean; permite dejar solo `clasico`.
- Morir, salir o cerrar no cambia la misión. Completada, no se sortea otra: se vuelve a por materiales para fabricar, pero rinde menos (ver «Repetir el piso»).
- En las misiones nuevas, las cosas se guardan por id de texto, no por número de orden.
- Cada acto se apunta una sola vez por piso; decisión y avance se guardan en **una sola escritura** (hoy van separadas: un corte entre ellas duplicaría el acto).

## Repetir el piso
La primera vez da más de todo. Los números son propuesta del arquitecto y van como datos: `repeat_yield` en la ficha del piso (`data/floors/floor_01.json`).

| Al repetir | Rinde |
|---|---|
| Materiales, oro y experiencia | 40 % (nunca menos de 1 material por veta) |
| Probabilidad de que caiga equipo | 40 % |
| Cofres, premios de misión y lote de material de la primera pieza | Nada: solo la primera vez |

Ya está hecho (`repeat_yield` en `floor_01.json`).

## Preparado para online (punto 9 de IDEAS_TORRE.md)
| Regla | Cómo se cumple |
|---|---|
| El servidor manda | Elige la misión y guarda. `FloorServer` recibe la misión por opciones (en coop, la del anfitrión) |
| El cliente no decide | Solo manda entradas y respuestas (`choose`) y no recibe spoilers |
| Un solo guardado | Todo pasa por `ProgressStore` |
| Sin reloj del PC | Los tiempos de misión se cuentan en ticks |
| Validar partidas | `net/run_log.gd`: cabecera (versión de datos, semillas, misión, héroe inicial) y entradas por tick comprimidas; una prueba repite el registro y obtiene el mismo final. Objetivo: menos de 1 MB por 40 min. Medido: hasta 2,7 MB en el peor caso. El cliente aún no lo graba |

## Formato de datos (contrato real)
Lo montan `game/world/floor_missions.gd` (sorteo, montador y revisión) y `net/floor_steps.gd` (lo que hace cada paso).

**Archivos**
- `data/floors/floor_01_missions.json`: `{version, pool:[5 ids], anchors:{nombre:[col,fila]}, twists:{id: {acts:[acto 3], groups}}, sides:{id: lateral}, secret}`.
- `data/floors/floor_01/<id>.json`: `{"mission": misión, + textos}`. `shared.json`: textos de giros, secundarias y secreta.
- Textos: `floor_01_story.json`, encima `shared.json`, encima `<id>.json`, sección a sección y clave a clave (gana el último).
- `floor_01.json` (mapa, hogueras, cofres, vetas, notas, campamentos) vale para todas. Sus `acts` y `groups` son la misión `clasico`.

**Misión:** `{id, weight, family, places:[3 anchors], twists:[2], base_groups:[ids de floor_01.json], groups, acts:[a1, a2, "@twist", a4], extras}`.
- Lateral: `{from_act, steps (en orden), groups, deed, tags}`. Va en paralelo y no sale en el objetivo.
- Secreta: como la lateral, más `orders:[3 órdenes]` y `chest:[col,fila]` (ese cofre no se ve hasta acabarla).
- Acto: `{id, parallel?, objective? (si es parallel), steps}`.
- Extra: `{id, at, look, clue?, flag?, reward?, compass_skip?}`. Solo se ve al acercarse.

**Sustituciones al montar**
- Posición: `[col,fila]`, `"@nombre"`, `"@answer"`, `"@wrong_1"`, `"@wrong_2"`, con desplazamiento opcional (`"@linde+4,-1"`).
- En cualquier texto: `{answer}`, `{wrong_1}`, `{wrong_2}` (nombre del sitio) y `{order}` (0-2).

Anchors reales (columna, fila): linde [16,104] · cruce_oeste [22,75] · brasas [47,72] · alto [55,56] · norte [57,20] · sur [68,98] · cuesta_norte [48,40] · cuesta_sur [64,78] · boca_puente [79,60] · puente [83,56] · orilla_este [112,59] · subida [118,35] · claro [136,29] · arco [151,11] · cueva [92,9] · soto [11,15] · santuario [149,101].

**Grupo:** `{id, at, kinds}` y, si hace falta: `calm` (`true` o `{"flag":x}`; no ataca hasta que lo provocas), `watch:{notice, to}` (solo ve hacia delante), `spawn_on:"id de paso"`.

**Paso, campos comunes:** `id`, `type`, `objective`, `dialog`, `dialog_start`, `only:{"flag"|"not_flag": x}`, `optional`, `flag`, `deeds:[{deed,tags}]`, `xp` (0-0,15 por paso; 0,3 como mucho por misión), `reward:{materials,gold}`, `mends` (abre el puente; `defend` lo lleva), `spawns:[{at,kinds}]`, `guard:[grupos]`, `complete` (cierra el piso).

| `type` | Propio |
|---|---|
| `talk` | `who`, `at`, `look`, `dialog`, `again` |
| `collect` | `items:[{at, look, who?, clue?, flag?}]`, `quiet:{groups, needs?, dialog_alarm, spawns?}`: sin que te ataquen, se coge sin vencerlos; si no, pone la marca `alarm` |
| `search` | Tres `items` con el mismo `look`, uno `good` en `@answer`; `dialog_wrong:{"1","2"}`, `dialog_hint`, `wrong_spawns:[kinds]` (no se guardan) |
| `sequence` | `items:[{id, at, look, clue?}]`, `order`, `dialog_wrong` (vuelve a empezar) |
| `reach` | `at`, `radius` (casillas) |
| `defend` | `at`, `waves`, `spawn` |
| `boss` | `group`, `leader` (por defecto `crow_captain`; solo él tiene sus frases y la misericordia) |
| `choice` | `choice`, `who`, `at` (si falta, donde cayó el jefe), `outcomes` (2 o 3: `deeds`, `flag?`). La respuesta la dice `who` |
| `escort` | `who:[ids]`, `from`, `to`, `radius`, `ambushes:[{at, radius, kinds}]`. Siguen tu rastro y no mueren |

Los `look` y `who` permitidos son las listas `LOOKS` y `WHO` de `floor_missions.gd`. `FloorMissions.check(1)` revisa todas las variantes.
Toda misión acaba con un solo acto sobre Ivo (`spared_captain` + `mercy` o `delivered_captain` + `justice`) y el paso `leave` (`reach` en `[151,11]`, radio 3). El puente queda abierto antes del acto 4.

**Guardado.** `TowerState.player_seed` y `TowerState.missions["1"] = {id, version, picks:{twist, answer, wrong, sides, order}, flags}`.
`FloorMissions.ensure` devuelve la guardada; con el piso empezado o completado, `clasico`; si no, la sortea.
Avance del piso en misiones nuevas: lo de antes más `"v":2`, `mission`, `skipped`, `sides`, `alarmed`, `joined`, `mission_done`; `dead:["grupo:i"]` y `used` por id de texto.
`ProgressStore.save_parts` escribe todo de una vez.

**Servidor y cliente.** Opciones de `FloorServer`: `mission` (id para forzar o misión guardada), `save_path`, `run_log`. Sin partida ni `mission`: `clasico`.
El cliente solo recibe los objetos visibles (evento `objects` con `add` y `gone`), `followers`, y `calm` y `watch` en cada enemigo.
`objective.at` va vacío salvo con brújula (marca `has_compass`). Las preguntas llegan con 2 o 3 opciones y se responden con `choose`.
Nunca salen el id de la misión, el sitio bueno ni las marcas. `objective_target()` es solo para los bots.
Al repetir, `repeat_yield` (0,4) baja materiales, oro, experiencia y equipo; cofres y premios no dan nada.

## Cómo probar una misión
**Aviso:** quien ya tenga el piso 1 empezado o completado en su partida juega la misión `clasico`. Para las nuevas hace falta una partida nueva.

`PIXELCOMBAT_MISSION` = `rastro`, `fiebre`, `trato`, `fuga`, `sombra` o `clasico`. Solo funciona en compilación de depuración (el Godot del editor, no el paquete).
La misión forzada **se guarda en la partida**: usa siempre `PIXELCOMBAT_PROGRESS` con un archivo aparte, uno nuevo por prueba.
`res://client/floor.tscn` entra directo al piso como guerrero. Sin esa ruta arranca `res://client/menu.tscn` y se llega por la ciudad (así eliges clase).
Con un archivo nuevo, entrando directo, sale siempre la misma variante (semilla 0).

PowerShell, desde la carpeta del juego:
```powershell
$env:PIXELCOMBAT_MISSION = "fuga"
$env:PIXELCOMBAT_PROGRESS = "user://prueba_fuga.json"
& "C:\Users\natha\AppData\Local\Programs\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe" --path . res://client/floor.tscn
Remove-Item Env:PIXELCOMBAT_MISSION, Env:PIXELCOMBAT_PROGRESS
```
Bash:
```bash
PIXELCOMBAT_MISSION=fuga PIXELCOMBAT_PROGRESS=user://prueba_fuga.json \
  /c/Users/natha/AppData/Local/Programs/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --path . res://client/floor.tscn
```
No uses `tools/godot.sh` para jugar: corta a los 240 s.
Pruebas automáticas: `test_missions`, `test_floor_steps`, `test_floor_missions`, `test_run_log`.

## Comprobaciones automáticas
- 10.000 semillas reparten las cinco misiones (ninguna por debajo del 15 %).
- Misma semilla, misma misión tras guardar, morir y recargar.
- Las 30 variantes se montan; todo se alcanza andando; el sitio bueno tiene sus tres pistas; todo texto existe y cabe.
- Cada misión acaba con `artisans_rescued` y **un** acto sobre Ivo.
- Lo que se envía al cliente no contiene el id de la misión ni el sitio bueno.
- Sin brújula, el cliente no recibe el punto del objetivo.
- Repetir da el 40 %; la primera vez, todo.
- Un bot «directo» y otro «explorador» completan cada misión; con la fórmula: directo 17-24 min, explorador 33-43.
- La experiencia de cada misión queda a menos del 15 % de la actual (contando lo que pagan los objetivos).
- Repetir el registro da el mismo final, y siguen pasando todas las pruebas actuales.

## Plan de la fase 2
**Hecho:** sorteo, montador y guardado; motor de pasos; datos y textos de las cinco misiones, secundarias y secreta; cliente; pueblo; registro de partida; bots.
**Falta:** la partida cronometrada del dueño y, con ella, calibrar la duración.

## Riesgos
- La duración no está medida con personas; la estimación con bots está sin calibrar.
- El registro de partida llega a 2,7 MB por 40 min en el peor caso medido.
- `kept_deal` en el piso 2 solo deja la marca.
- Los saltos de enemigos podrían cruzar el río.
- `net/floor_server.gd` es largo: los pasos van en `net/floor_steps.gd`.
- Escolta y sigilo son lo más nuevo: van en versión sencilla.
- Mucho texto: cinco misiones por cuatro clases.
- El piso 1 es la alpha: si algo falla, el dato `pool` deja solo `clasico`, que es el piso actual.

## Decidido por el dueño (1 ene 2027)
- **Repetir un piso completado:** se vuelve a por materiales para fabricar, pero rinde menos. La primera vez da más de todo. Los números (40 %) son propuesta del arquitecto.
- **Flecha de guía:** nunca, salvo con un artefacto brújula encontrado en una misión. La flecha de Albor que lleva al recién llegado hasta la puerta de la Torre no se toca.
- **Sigilo (Ctrl):** solo el pícaro. Las demás clases se cuelan por distancia y por detrás.
- **Ivo Salas:** siempre acaba libre o preso, porque los pisos 2 y 3 dependen de eso.
