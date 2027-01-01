# Piso 1 · Misiones al azar (la linde del Cuervo)

**Propuesta pendiente de tu visto bueno para empezar.** No hay código escrito. Las decisiones 1 (repetir), 3 (flecha) y 4 (sigilo) están cerradas; falta la de Ivo. Están al final.
Primera mitad: qué vas a jugar. Segunda mitad (desde «Para los agentes»): cómo se construye.

## La idea
- La historia no cambia: los artesanos vuelven a Albor (`artisans_rescued`) y Ivo Salas acaba libre o entregado (`spared_captain` o `delivered_captain`). Los pisos 2 y 3 dependen de eso.
- Cambia **cómo** ocurre. Mismo mapa de 160x120 (`floor_01.txt` no se toca).
- Al entrar no se anuncia nada. El objetivo dice: «Averigua qué ha pasado en la linde».
- El juego nunca enseña el nombre de la misión ni dice que hay cinco.
- El servidor no manda al cliente cuál es la misión ni lo que aún no se puede ver. Hoy `floor_view` manda todos los objetos: se corrige.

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

Hoy el juego da lo mismo al repetir (salvo cofres y lote): hay que cambiarlo.

## Preparado para online (punto 9 de IDEAS_TORRE.md)
| Regla | Cómo se cumple |
|---|---|
| El servidor manda | Elige la misión y guarda. `FloorServer` recibe la misión por opciones (en coop, la del anfitrión) |
| El cliente no decide | Solo manda entradas y respuestas (`choose`) y no recibe spoilers |
| Un solo guardado | Todo pasa por `ProgressStore` |
| Sin reloj del PC | Los tiempos de misión se cuentan en ticks |
| Validar partidas | `net/run_log.gd`: cabecera (versión de datos, semillas, misión, héroe inicial) y entradas por tick comprimidas; una prueba repite el registro y obtiene el mismo final. Objetivo: menos de 1 MB por 40 min (por medir) |

## Formato de datos (contrato entre tareas)
Ejemplo de `data/floors/floor_01_missions.json`. Las posiciones son `"@nombre"`, `"@answer"`, `"@wrong_1"` o `"@wrong_2"`.
```json
{"version": 1, "pool": ["rastro"],
 "anchors": {"linde": [16, 104], "brasas": [47, 72], "sur": [68, 98], "boca_puente": [79, 60]},
 "pieces": {
  "arrivals": {"carro": {"steps": [{"id": "guide", "type": "talk", "objective": "a1_guide", "who": "guide", "at": "@linde", "dialog": "guide_intro"}], "groups": []}},
  "objectives": {"llaves": {"steps": [{"id": "keys", "type": "search", "objective": "a2_keys", "items": [{"at": "@answer", "look": "keys"}, {"at": "@wrong_1"}, {"at": "@wrong_2"}]}],
    "groups": [{"id": "llaves_1", "at": "@wrong_1", "kinds": ["bandit_thug"]}]}},
  "twists": {}, "finals": {}},
 "missions": [{"id": "rastro", "weight": 1, "family": "rastrear", "arrival": "carro", "objectives": ["llaves"],
   "twists": ["puente_roto", "relevo"], "final": "duelo", "answer": {"places": ["sur", "brasas", "boca_puente"]}, "calm": []}],
 "sides": {}, "secret": {}}
```
Anchors reales (columna, fila): linde [16,104] · cruce_oeste [22,75] · brasas [47,72] · alto [55,56] · norte [57,20] · sur [68,98] · cuesta_norte [48,40] · cuesta_sur [64,78] · boca_puente [79,60] · puente [83,56] · orilla_este [112,59] · subida [118,35] · claro [136,29] · arco [151,11] · cueva [92,9] · soto [11,15] · santuario [149,101].

- `FloorMissions.assemble(piso, misión guardada)` devuelve `{acts, groups, sides, secret}`, con el formato de `acts` de `floor_01.json`.
- Textos: un archivo por misión en `data/floors/floor_01/<id>.json`, con las secciones de `floor_01_story.json`, superpuesto a la historia base.

| Paso nuevo | Qué hace | Quién lo usa |
|---|---|---|
| `search` | Tres sitios, uno bueno; los otros dan pelea, material y pista | Las cinco |
| `quiet` (en `collect`) | Cumplir sin alertar a ciertos grupos; si alertan, pone la marca `alarm` y sigue por el camino largo. Sus grupos llevan `notice` (multiplica la distancia a la que te ven; inicial 0,55), solo ven hacia donde miran y se ve hacia dónde | `sombra`, `rastro` |
| `escort` | Acompañantes que siguen el rastro del héroe (como `_follower` en `net/city_server.gd`) hasta un punto | `fuga`, giro `persecucion` |
| `calm` (en grupos) | No atacan hasta que los atacas | `fiebre`, `trato` |
| `sequence` | Tocar cosas en orden | Secreta |
| `boss`, `choice` | Dejan de ser solo para Ivo: cualquier grupo, hasta tres opciones, actos distintos | Varias |
| `only` | El paso existe según una elección o marca anterior | Varias |

Sigilo: sigue siendo cosa del pícaro (no se toca `data/classes`). Las otras clases se cuelan por distancia y por detrás. `PlayerSim.sneaking` ya reduce a 0,45 más la distancia, pero el cliente 3D no lo usa: se añade Ctrl. Hoy `game/sim/enemy_sim.gd` solo mira la distancia, no hacia dónde mira el enemigo: se añade.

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

## Plan de la fase 2 (Sonnet)
Nadie toca archivos de otra tarea.

| Ola | Id | Encargo | Archivos propios | Depende de | Listo cuando |
|---|---|---|---|---|---|
| 1 | T1 | Sorteo, montador y guardado | `game/world/floor_missions.gd`, `data/floors/floor_01_missions.json` (solo `rastro`), `game/world/tower_state.gd`, `net/progress_store.gd`, `tests/test_missions.gd` | | Semillas, guardado y `rastro` montado pasan la prueba |
| 1 | T2 | Motor de pasos; no enviar el punto del objetivo al cliente salvo con brújula; rendimiento al repetir (`repeat_yield`) | `net/floor_acts.gd`, `net/floor_steps.gd` (nuevo), `net/floor_server.gd`, `data/floors/floor_01.json` (solo `repeat_yield`), `game/sim/enemy_sim.gd`, `tests/test_floor_steps.gd` (con datos de prueba propios que siguen el contrato) | | Cada paso nuevo tiene su prueba; sin brújula no llega el punto; repetir da el 40 % |
| 1 | T3 | Textos: cinco misiones, secundarias y secreta | `data/floors/floor_01/*.json` | | Todo texto cabe (140 letras por frase) |
| 2 | T4 | Datos de las otras cuatro misiones, secundarias y secreta | `data/floors/floor_01_missions.json`, `tests/test_missions.gd` | Ola 1 | Las 30 variantes se montan y se alcanzan |
| 2 | T5 | Cliente: objetivo sin anunciar, quitar la flecha (solo se dibuja con brújula; la de Albor hasta la puerta de la Torre no se toca), varios personajes, acompañantes, tres respuestas, sigilo, objetos según `docs/ESTILO.md` | `client/floor.gd`, `client/world/forest_scenery.gd`, `tools/capture_floor.gd` | Ola 1 | Se ve en capturas |
| 2 | T6 | Pueblo; crea los `deeds` de Orla y de los demás actos nuevos | `data/npc_minds.json`, `data/town_jobs.json`, `game/world/floor_story.gd`, `data/floors/floor_01_story.json` (solo `return`), `game/world/town_mind.gd` (solo quitar el recargo de `left_tools` al completar el piso 2), `client/town_props.gd`, `tests/test_story.gd`, `tests/test_town.gd` | Ola 1 | Cada acto nuevo: tres frases, una cosa visible y un efecto |
| 2 | T7 | Registro de partida (el enganche en `floor_server.gd` lo pone T2) | `net/run_log.gd`, `tests/test_run_log.gd` | Ola 1 | Repetir da el mismo final |
| 3 | T8 | Bots directo y explorador (leen el objetivo del servidor, no de la flecha), duración y experiencia | `tests/test_floor.gd`; solo números en `floor_01_missions.json` | Ola 2 | Tiempos y experiencia en rango |
| 3 | T9 | Capturas de las cinco llegadas y repaso de docs | Capturas, `docs/CONTINUAR.md`, `docs/ROADMAP.md` (fases A y B), `docs/TORRE.md` | Ola 2 | Capturas y docs al día |

T1 y T2 van en paralelo; el arquitecto los une entre olas. Tras cada ola revisa el diff, pasa las pruebas y mira capturas. Todo en la rama `claude/adoring-allen-aad6e9`; `main` no se toca.
Si falta tiempo: primero `rastro`, `fiebre` y `sombra` jugables; luego `trato` y `fuga`. El guardado y las pruebas no se recortan.

## Riesgos
- La duración no está medida con personas.
- `net/floor_server.gd` ya tiene 791 líneas: los pasos nuevos van en archivo aparte.
- Escolta y sigilo son lo más nuevo: van en versión sencilla.
- Mucho texto: cinco misiones por cuatro clases.
- El piso 1 es la alpha: si algo falla, el dato `pool` deja solo `clasico`, que es el piso actual.

## Decidido por el dueño (1 ene 2027)
- **Repetir un piso completado:** se vuelve a por materiales para fabricar, pero rinde menos. La primera vez da más de todo. Los números (40 %) son propuesta del arquitecto.
- **Flecha de guía:** nunca, salvo con un artefacto brújula encontrado en una misión. La flecha de Albor que lleva al recién llegado hasta la puerta de la Torre no se toca.
- **Sigilo (Ctrl):** solo el pícaro. Las demás clases se cuelan por distancia y por detrás.

## Decisiones para ti
2. **Pendiente.** Ivo Salas es el jefe de los bandidos del piso 1. Cada misión se cuenta distinta, pero todas terminan contigo decidiendo qué haces con él: dejarlo ir o llevarlo preso a Albor.
   ★ Sí, siempre una de las dos, porque los pisos 2 y 3 cambian según lo que elijas.
   · O que en alguna misión pueda pasar otra cosa (morir, escaparse), y habría que escribir esa tercera versión también en los pisos 2 y 3.
