# Roadmap

Actualizado el 28 dic 2026. El diseño está en [DISENO.md](DISENO.md).

**Prioridades:** P0 = ahora · P1 = siguiente · P2 = después · P3 = más adelante.
**Estados:** ✅ hecho · 🔨 en marcha · ⏸️ en pausa · ⬜ pendiente · ❓ necesita una decisión tuya.

La meta final son 100 pisos de unos 30 minutos: el diseño está en [TORRE.md](TORRE.md).

## Orden de trabajo (28 dic, el dueño pidió la lista y seguir)
Manda sobre las tablas de abajo. Se cierra una vuelta jugable pequeña y luego se ensancha. Casi todas las reglas y datos existen
(heredados del juego 2D: 20 pisos en `data/floors`, 152 objetos, 181 recetas, talentos, orbes, aldeas); lo que falta es servirlos y dibujarlos en 3D.

| Orden | Qué | Queda hecho cuando… | Estado |
|---|---|---|---|
| 1 | **Combate cerrado**: bandido nuevo, cuatro clases equilibradas contra él y entre ellas | Jugar bien gana el 75-95 % y duelos 40-60 % | 🔨 |
| 2 | **Progreso, inventario y equipo**: guardar, nivel y XP, mochila, ponerse piezas y verlas | Cierras el juego y al volver sigues igual | ✅ falta que lo juegues |
| 3 | **Torre, piso 1** (Bosque del Cuervo) en cuatro actos, según [TORRE.md](TORRE.md) | Dura unos 30 minutos y no es solo matar | 🔨 bosque jugable; faltan mapa grande y actos (`piso1`) |
| 4 | **Habitantes vivos**: deseos, memoria, opinión y rumores, según [HABITANTES.md](HABITANTES.md) | Vuelves de un piso y alguien te lo comenta, para bien o para mal | ✅ falta que lo juegues |
| 5 | **Objetos y oficios**: grados con efectos y oficios de NPC (cambio del 1 ene, ver [IDEAS_TORRE.md](IDEAS_TORRE.md)) | Con lo del piso 1 fabricas algo mejor de tu clase y lo ves puesto | ✅ falta que lo juegues |
| 6 | **Pueblo que cambia**: se abre con lo que haces en la torre; habitantes que recuerdan, tienda, banco y encargos | Vuelves de un piso y algo es distinto | 🔨 encargos y sucesos hechos; tienda en `progreso` |
| 7 | **Armaduras y armas**: tres sets por clase y armas por grado | Se sabe de un vistazo quién va mejor equipado | 🔨 tela y cuero en `progreso` |
| 8 | **Enemigos del piso 1** (arquero, matón, limo, araña) y **primer jefe** | Cada uno pide jugar distinto | 🔨 humanos en `bandido` |
| 9 | **Niveles 1-10 y evoluciones** de las cuatro clases | Al 10 eliges y tu forma de jugar cambia | 🔨 niveles hechos; faltan evoluciones |
| 10 | **Talentos**: grafo de unos 45 nodos por clase, con efectos visibles | Dos personajes iguales juegan distinto | 🔨 `progreso` |
| 11 | **Skills raras**, orbes y definitiva (Espacio) | Caen de jefes y secretos, y cambian un combo | ⬜ |
| 12 | **Pisos 2 a 10**, según [REGION_1.md](REGION_1.md). Se van haciendo desde que el 1 convenza, a la par que 5-11 | Cinco horas seguidas con una historia cerrada | ⬜ |
| 13 | **Eventos de mundo, clases y misiones ocultas, objetos que crecen** | El mundo se mueve sin ti | ⬜ |
| 14 | **Mundo compartido**: ciudad y pisos con más jugadores, coliseo | Dos personas suben juntas | ⬜ |

A la vez, por tandas entre paso y paso: interfaz pintada (rama `worktree-agent-aeda77197152888b2`), sonido y rendimiento.

## Nuevas metas (1 ene 2027)
Pedidas por el dueño; las opciones están en [IDEAS_TORRE.md](IDEAS_TORRE.md). Van **después** de cerrar la [alpha](ALPHA.md) y siguen este orden.
El "Orden de trabajo" de arriba se mantiene; la columna "Con" dice con qué paso se junta cada cosa.

| Fase | Qué | Con | Queda hecho cuando… | Estado |
|---|---|---|---|---|
| A | **Misiones al azar por jugador**: bolsa por piso, semilla jugador + piso, objetivo oculto, piezas combinables, 20-40 min, probado en el piso 1 | 3 | Dos partidas nuevas reciben misiones distintas y ambas se completan | 🔨 piso 1 construido; falta la partida cronometrada del dueño |
| B | **Secundarias y una secreta** por piso | 3 | El piso 1 tiene principal, secundarias y secreta | ✅ falta que lo juegues |
| C | **Pueblo como hub**: los NPC fabrican por encargo, con tiempo que corre con el juego cerrado y hora verificada por servidor | 5, 6 | Dejas un encargo, cierras y al volver está; cambiar la hora del PC no lo adelanta | ⬜ |
| D | **Construcción del pueblo**: parcelas, niveles, materiales y NPC rescatados como trabajadores | 6 | Un edificio mejorado cambia lo que puedes hacer y se ve | ⬜ |
| E | **3 ramas al nivel 10** | 9 | Las cuatro clases eligen rama y juegan distinto | ⬜ |
| F | **Pisos híbridos**: trozos a mano unidos por semilla; X0 (jefe) y X5 (pico de dificultad, misión difícil) a mano | 12 | Pisos 2-10 jugables y dos semillas dan recorridos distintos | ⬜ |
| G | **Árbol de talentos grande**: de 45 nodos hacia ~120-150 por clase, por región | 10 | El árbol crece sin romper el equilibrio | ⬜ |
| H | **Clases ocultas** por conducta | 13 | Se descubre una jugando, sin que el juego la anuncie | ⬜ |
| I | **Leaderboard**: piso más alto, temporadas, récords validados en servidor | 14 | Un resultado falsificado no entra | ⬜ |
| J | **Coop** hasta 3 con predicción en el cliente | 14 | Dos PC completan un piso con lag normal | ⬜ |
| K | **Arenas 1v1 y 2v2** con equipo normalizado y un leaderboard cada una | 14 | 1v1 y 2v2 por internet se sienten justos y puntúan | ⬜ |

**Habitantes (con A y B):** cadenas de eventos según tus decisiones; 3 largas en los pisos 1-10.

**Conexión:** la versión final es siempre online; se desarrolla offline siguiendo las reglas del punto 9 de [IDEAS_TORRE.md](IDEAS_TORRE.md).

Siguiente: la partida cronometrada del dueño en el [piso 1](pisos/PISO_01_MISIONES.md) y, después, los pisos 2-10 basados en [LORE.md](LORE.md) (sus cuatro decisiones están aplazadas).

Desde ya: guardar la semilla y las entradas de cada partida de piso, porque A, I y J dependen de eso.

## Meta actual
Una vuelta completa y divertida: crear personaje → ciudad → subir al piso 1 → conseguir materiales → fabricar → volver más fuerte.

## Hecho
- ✅ Personajes modulares: hombre y mujer, caras, pelos, barbas y armadura en 6 piezas
- ✅ Creador de personaje con guardado (se empieza en ropa interior)
- ✅ Arena contra un bot, con columnas y muros bajos (sin salto)
- ✅ Ciudad con 18 edificios, habitantes, diálogos y horarios
- ✅ Duelo 1 contra 1 en red (prototipo)

## P0 · Que se vea y se sienta como el video
| # | Tarea | Estado | Listo cuando… |
|---|---|---|---|
| **0** | **Definir el estilo de arte** y escribir una guía que siga todo lo nuevo | ✅ guía en [ESTILO.md](ESTILO.md) | Hay un estilo elegido y una guía con paleta, materiales y proporciones |
| 1 | Combate rápido | ✅ falta que lo juegues | Moverse y atacar responde al instante y los combos fluyen |
| **1b** | **Pulir el combate del guerrero**: animación, peso de cada golpe, defensa, un rival digno y equilibrio | 🔨 | Te diviertes cinco minutos seguidos contra el bot |
| **1c** | **[Guerrero](CLASES.md) completo**: kit base con variantes, animación propia por habilidad, muñeco de práctica y tres evoluciones | 🔨 | Cada habilidad y cada evolución se sienten y se ven distintas |
| **1d** | **Todo con el estilo elegido**: personajes, arena, ciudad, habilidades, efectos e interfaz | 🔨 | Nada en pantalla desentona con `docs/ESTILO.md` |
| **1e** | **Rediseñar el maniquí**: cuerpo, manos, caras, pelo y armadura, con el mismo esqueleto | 🔨 | El personaje desnudo ya se ve bien por sí solo |
| **1f** | **[Movimiento fluido y espada larga a dos manos](MOVIMIENTO.md)**: arranques, frenadas, giros, enlace de moverse a atacar y vida en los PNJ | 🔨 | Correr, golpear, frenar y girar se siente como un solo movimiento |
| **1h** | **[Pícaro, mago y arquero](CLASES_KITS.md)**: kit base con variantes, animaciones, arma y efectos propios | 🔨 | Cada clase se juega distinta y ninguna pareja pasa de 60-40 |
| **1g** | **Optimizar**: sin tirones, ligero a 1080p y calidad gráfica baja, media y alta | 🔨 | 60 FPS a pantalla completa sin tirones ni calentar el PC |
| 2 | Efectos de golpe: estelas, chispas, números grandes, contador de golpes | 🔨 funcionan; el aspecto final espera al 0 | Cada habilidad se reconoce por su efecto |
| 3 | Luz cálida, agua viva y vegetación en la ciudad | ⏸️ espera al 0 | Una captura de la ciudad recuerda al video y mantiene 60 FPS |
| 4 | Interfaz de MMO: retrato, barras, habilidades con icono, minimapa | ⏸️ espera al 0 | Se entiende sin leer la ayuda |
| 5 | Sonido básico: golpes, pasos, ambiente | ⬜ | Cada golpe suena |

## P1 · El juego de verdad
Empezado el 28 dic por encargo del dueño; ver el orden de arriba.

| # | Tarea | Depende de | Estado |
|---|---|---|---|
| 6 | Inventario y equipo: ponerse piezas y verlas en el personaje | 4 | 🔨 rama `progreso` |
| 7 | Oficios de NPC: materiales, grados de calidad, encargos | 6 | ⬜ decidido, ver [OFICIOS.md](OFICIOS.md) |
| 8 | Piso 1 hecho a mano: río, cascadas, rocas, enemigos y una misión | 1, 3 | 🔨 rama `piso1` |
| 9 | Tres enemigos y un jefe | 1 | ⬜ |
| 10 | Botín, recolección y muerte (volver a la ciudad perdiendo parte) | 6, 8 | ❓ B |
| 11 | Guardar todo el progreso | 6 | 🔨 rama `progreso` |

## P2 · Profundidad
| # | Tarea | Estado |
|---|---|---|
| 12 | Más sets de armadura y armas, con piezas sueltas | ⬜ |
| 13 | Talentos en grafo, definitivas y habilidades raras | ⬜ |
| 14 | Misiones de la ciudad, y habitantes que recuerdan cómo los tratas | ⬜ |
| 15 | Clases y misiones ocultas | ⬜ |
| 16 | Interiores, tiendas y banco | ⬜ |
| 17 | Pisos 2 y 3 | ⬜ |

## P3 · Más adelante
| # | Tarea | Estado |
|---|---|---|
| 18 | Mundo compartido: varios jugadores en ciudad y pisos | ❓ C |
| 19 | Pulir el PvP: movimiento sin retraso, coliseo | ⬜ |
| 20 | Pícaro, mago y arquero con el modelo del guerrero; después, nigromante | ⬜ |
| 21 | Mando, versión de Linux, instalador | ⬜ |

## Decisiones tuyas
- **A.** ✅ Todos fabrican, cada uno lo de su clase; sin clase ni camino de herrero (28 dic).
- **B.** ¿Qué se pierde al morir? *Bloquea la tarea 10.*
  Propuesta: solo parte de los materiales de esa salida, nunca el equipo puesto. Se empieza así, en un dato fácil de cambiar.
- **C.** ¿Cuántos jugadores a la vez, y los pisos son compartidos o de cada grupo? *No urge.*

## Cómo se trabaja
Opus planifica, reparte, revisa e integra. Subagentes de Sonnet 5.6 ejecutan, cada uno en su rama y con sus archivos.
Nada entra en `main` sin que las pruebas pasen y Opus haya mirado las capturas.
