# Roadmap

Actualizado el 27 dic 2026. El diseño está en [DISENO.md](DISENO.md).

**Prioridades:** P0 = ahora · P1 = siguiente · P2 = después · P3 = más adelante.
**Estados:** ✅ hecho · 🔨 en marcha · ⏸️ en pausa · ⬜ pendiente · ❓ necesita una decisión tuya.

## Meta actual
Una vuelta completa y divertida: crear personaje → ciudad → subir al piso 1 → conseguir materiales → forjar → volver más fuerte.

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
No empieza hasta que el combate del guerrero (1b) te convenza.

| # | Tarea | Depende de | Estado |
|---|---|---|---|
| 6 | Inventario y equipo: ponerse piezas y verlas en el personaje | 4 | ⏸️ espera al 1b |
| 7 | Forja estilo Overgeared: materiales, grados de calidad, crear objetos | 6 | ❓ A |
| 8 | Piso 1 hecho a mano: río, cascadas, rocas, enemigos y una misión | 1, 3 | ⬜ |
| 9 | Tres enemigos y un jefe | 1 | ⬜ |
| 10 | Botín, recolección y muerte (volver a la ciudad perdiendo parte) | 6, 8 | ❓ B |
| 11 | Guardar todo el progreso | 6 | ⏸️ espera al 1b |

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
- **A.** ¿Todos pueden forjar o ser herrero es una clase o camino especial? *Bloquea la tarea 7.*
  Propuesta: todos forjan lo básico, y un camino de herrero difícil de conseguir llega a legendario.
- **B.** ¿Qué se pierde al morir? *Bloquea la tarea 10.*
  Propuesta: solo parte de los materiales de esa salida, nunca el equipo puesto.
- **C.** ¿Cuántos jugadores a la vez, y los pisos son compartidos o de cada grupo? *No urge.*

## Cómo se trabaja
Opus planifica, reparte, revisa e integra. Subagentes de Sonnet 5.6 ejecutan, cada uno en su rama y con sus archivos.
Nada entra en `main` sin que las pruebas pasen y Opus haya mirado las capturas.
