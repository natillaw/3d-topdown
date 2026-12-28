# PixelCombat 3D — Documento de diseño

Versión 1 · 27 dic 2026 · sale del [cuestionario](cuestionario.html).
Marcado como **(propuesta)** lo que el dueño no ha decidido todavía.

## 1. La idea
Action RPG con cámara isométrica, low poly, en un mundo compartido pequeño. El jugador sube una torre
dominando un combate difícil. Referencias: Battlerite (skillshots), WoW, Souls, Albion.
Mismos sistemas que el pixel art, rediseñando lo que no funcione en 3D.

- 100 pisos; cada uno es una zona de unos 30 minutos dentro de un mundo persistente, con objetivos variados. Ver [TORRE.md](TORRE.md).
- Tono: aventura heroica con toques de fantasía oscura y humor, al estilo WoW.
- PC Windows y Linux. Objetivo: 60 FPS en el equipo actual del dueño (GPU integrada).

## 2. Cámara y controles
- Cámara isométrica única (sin perspectiva, girada 45°), elegida el 27 dic pensando en el PvP.
- Zoom fijo y la misma vista en cualquier monitor (16:9 con bandas), para que nadie vea más que otro.
- WASD según la pantalla y apuntado con el cursor. Mando más adelante.

## 3. Combate
- Todo son skillshots, sin fijar objetivo.
- Vistoso, con un ritmo algo más pausado que el video de referencia. Los ataques siguen sin cancelarse, pero son cortos y se encadenan.
- Peso de los golpes medio. Sin barra de postura.
- Kit base de cinco botones por clase: básico, golpe fuerte, movilidad o defensa, mejora o aturdimiento, y remate de combo.
  **Decidido (27 dic)**, ver [CLASES.md](CLASES.md). Definitivas y habilidades raras, después.
- Curación además con pociones compradas o fabricadas.
- La defensa depende de la clase. **(propuesta)** Guerrero: bloqueo, parry y un paso corto.

## 4. Clases y progresión
- Solo guerrero hasta que quede bien. Después las otras tres y luego el nigromante.
- Cuatro clases base. Al nivel 10 evolucionan (guerrero: Berserker, Muro o Caballero) y cambian sus habilidades. Ver [CLASES.md](CLASES.md).
- Talentos en grafo de unos 45 nodos, más adelante. Nivel máximo 30 al principio.
- Cada clase usa sus armas fijas.
- Durante el desarrollo, varios personajes (uno por clase). En el juego final, uno por jugador.

## 5. Equipo y economía
- Cada pieza se ve en el personaje. Muchos sets únicos y además piezas sueltas.
- Seis ranuras: casco, hombreras, peto, guanteletes, piernas y botas.
- Los objetos raros dan mejores números y efectos que cambian cómo juegas.
- El mejor equipo sale mitad de jefes y mitad de crafteo.
- Oficios y recolección simplificados. El crafteo tarda, para dar razones de estar en la ciudad.
- Al morir vuelves a la ciudad y pierdes parte del botín.

## 6. Mundo
- Pisos hechos a mano, con misiones variadas y cobertura; terreno plano, sin salto.
- Ciudad caminable con NPC y horarios.
- "La Torre recuerda" (aldeas, rivales, objetos únicos) es un pilar.
- Historia con peso alto: diálogos y decisiones.

## 7. Arte y sonido
- **Decidido (27 dic):** estilo **pintado a mano** (el 5 de `docs/estilos/`), sin cambios, más un **contorno fino solo en los personajes**. Escenario y objetos, sin contorno. Nada de proporciones chibi.
- Escenarios: packs mezclados con piezas propias. Audio: packs gratuitos por ahora.

## 8. Multijugador
- Mundo compartido tipo MMO pequeño. Coliseo PvP contra bots por ahora.

## 9. Lo que condiciona el código
| Tema | Situación | Qué hay que hacer |
|---|---|---|
| Cámara alta | Las caras casi no se ven en combate | **(propuesta)** Acercarla en ciudad, creador y diálogos |
| Red | Hay una base ENet dormida en `pixelcombat-2/net` | **(propuesta)** Separar servidor y cliente desde el principio: el servidor manda y el juego en solitario es un servidor local |
| Altura | La simulación es plana (`Vector2`) | Añadir altura a posiciones, golpes y proyectiles antes de portar mapas |
| Mundo persistente | El guardado es un archivo local | El servidor tendrá que guardar personajes y estado del mundo; más adelante, alojamiento |
| Decisiones de historia | Pensadas para un jugador | Decidir qué es personal y qué cambia para todos |

## 10. Orden de construcción (propuesta)
Las tres metas elegidas (arena, ciudad con creador y piso 1), en este orden:

1. **Arena de combate:** guerrero en cámara isométrica con sus 5 habilidades, un enemigo y cobertura,
   sobre un servidor local. Meta: que pelear se sienta bien.
2. **Ciudad y creador de personaje:** el creador ya existe en `tools/preview_lowpoly.tscn`.
3. **Piso 1 completo:** mapa a mano, misiones, botín.
4. **Jugar de a dos:** primera prueba real en red, antes de seguir con más pisos.

## 11. Preguntas abiertas
- ¿Cuántos jugadores a la vez en la ciudad y en un piso?
- ¿Los pisos son compartidos o cada grupo tiene su copia?
- ¿Qué parte exacta del botín se pierde al morir?
- ¿Las decisiones de historia afectan solo a tu personaje o al mundo?

## Duelo en red (prototipo, 27 dic)

Servidor autoritativo en el PC del anfitrión (ENet). Sin predicción en el cliente: el retraso se nota tal cual.
Reglas PvP de `data/rules.json`: nivel fijo y sin equipo.

## Referencias (27 dic)

**Video** https://youtu.be/Lf4aW5To9Ko — "Gunslinger Gameplay & River Map Showcase" (ReOriginX, Three.js). Así se quiere ver y sentir:
- Mundo exuberante y con color: agua con brillo, cascadas, rocas con musgo, flores, árboles rojos, luz cálida con sombras.
- Combate vistoso y legible: números de daño grandes, contador de golpes, efectos en cada habilidad.
- Interfaz de MMO: retrato con vida y maná, menú lateral, minimapa, barra de habilidades, chat.
- Cámara 3/4 alta que parece tener algo de perspectiva (la actual es isométrica sin perspectiva).
- **Decidido (28 dic):** el combate va algo más lento que en el video (antes se quería rápido). Mando único: ver [ALPHA.md](ALPHA.md).
- **Decidido (27 dic):** el arte se acerca al video paso a paso: luz, agua, vegetación y efectos de golpe.

**Reels del mismo creador** https://www.facebook.com/wachrphl.chiy.rach/reels/ (vistos cinco el 27 dic: río, playa, mago, hielo, caballero de fuego). Se toma el método, no sus diseños:
- **Suelo tranquilo, bordes ricos:** el centro donde se pelea está despejado; árboles, rocas y flores enmarcan la pantalla.
- **Luz con manchas:** sombras de hojas sobre el suelo, zonas claras y oscuras, agua transparente con fondo, espuma y hojas flotando.
- **Un tema por mapa:** playa, río y aldea se distinguen por la paleta de un vistazo.
- **Un color por estilo de juego:** fuego naranja, hielo celeste, viento verde. En el nuestro, un color por evolución.
- **El golpe deja huella:** suelo que se rompe, polvo, enemigos envueltos en hielo o ardiendo.
- **Números:** total del combo en dorado y grande, golpes sueltos en blanco, daño recibido en rojo.
- **No se toma:** cabeza grande (chibi), diez o más habilidades en la barra, ni tantos efectos que tapen a los personajes.

**Overgeared** (novela y manhwa) como base de ideas; nombres, personajes e historia serán propios.
- **Decidido (28 dic):** interesan sus habitantes vivos, sus misiones y sus clases, no la historia del herrero. Cada clase tiene su oficio: [OFICIOS.md](OFICIOS.md).
- **(propuesta)** Cada objeto sale con un grado (normal, raro, épico, único, legendario, mítico) según materiales y habilidad.
- **(propuesta)** El poder viene sobre todo del equipo; se empieza sin nada (en ropa interior).
- **(propuesta)** Clases y misiones ocultas, y habitantes que recuerdan cómo los tratas.

## Estado al 27 dic (para quien retome)

- Hecho: arena contra bot, duelo en red (prototipo, no prioritario), creador de personaje, ciudad con habitantes.
- Las 5 pruebas de `tests/` pasan (arena, pvp, city, creator, flow). Sin comprobar: jugar la ciudad con teclado real y verla de noche.
