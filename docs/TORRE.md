# La Torre: 100 pisos

Decidido por el dueño (28 dic 2026): el juego es **subir una torre de 100 pisos**; cada piso dura **unos 30 minutos**, es más difícil que el
anterior y tiene **objetivos variados**, no solo entrar y matar. Mundo vivo, habitantes que recuerdan, eventos de mundo y un pueblo que cambia.
Inspiración: *Pick Me Up! Infinite Gacha* (la torre como prueba, pisos con reglas distintas, la base que crece) y *Overgeared* (habitantes
que parecen vivos, misiones y clases ocultas; no su historia de herrero). Se toman ideas, nunca nombres, personajes ni historia.
Lo demás de este documento es **(propuesta)** del arquitecto y se puede cambiar.

## Cómo se llega a 30 minutos
Un piso no es una sala con enemigos: es una pequeña aventura en cuatro actos sobre un solo mapa grande (unos 130 x 95 m).

| Acto | Minutos | Qué pasa |
|---|---|---|
| 1. Llegada | 5 | Un sitio que se presenta solo, alguien con un problema, primeras peleas |
| 2. Dos caminos | 12 | Dos o tres objetivos en el orden que quieras; hacer uno cambia el otro |
| 3. Giro | 6 | Algo sale distinto: defensa, huida, tormenta, traición, puente roto |
| 4. Prueba | 5 | Guardián, duelo, decisión o acertijo. No siempre es un jefe |
| Extra | +5-10 | Secretos, vetas, notas, un evento de mundo |

- **Hogueras**: una por acto. Guardan el avance del piso, así que se puede dejar a medias. Al morir vuelves a la última; si te rindes, a la ciudad.
- Más de un tercio del tiempo es sin pelear: explorar, hablar, decidir, recoger.
- Duración medida, no supuesta: el bot y una partida real tienen que dar 25-35 minutos.

## Objetivos variados
Regla: **dos pisos seguidos nunca comparten objetivo principal**, y cada piso mezcla al menos tres familias.

| Familia | Ejemplos (plantillas que ya existen en `data/missions.json`) |
|---|---|
| Pelear | limpieza, cacería, estandartes, capitán |
| Proteger | resistir, rescatar; nuevas: escoltar, defender una aldea, reparar bajo ataque |
| Investigar | pistas, interrogar, balizas; nuevas: quién miente, seguir huellas |
| Llevar o robar | reliquia que quema, cargamento; nueva: entrar sin ser visto |
| Decidir | eventos con dos salidas que cierran la otra para siempre |
| Prueba de la torre | nueva: una regla rara por piso (sin luz, sin curas, el suelo se hunde, solo un golpe) |
| Duelo | otro Despierto que sube la torre |

## Los 100 pisos
Diez regiones de diez pisos, cada una con su paisaje, enemigos y materiales.

| Pisos | Papel |
|---|---|
| X1 | Presenta la región: tranquilo y bonito |
| X2-X4 | Una idea nueva por piso |
| X5 | **Muro**: prueba dura; pide mejorar el equipo |
| X6-X8 | Aldea, facciones y consecuencias |
| X9 | La antesala: usa todo lo aprendido |
| X0 | **Guardián**: jefe grande; vencerlo cambia el pueblo y abre la región siguiente |

- Dificultad: sube por enemigos más listos, grupos mejor pensados y reglas nuevas; los números acompañan, no mandan.
- El equipo de un piso se nota en el siguiente. Sin mejorarlo, el muro de X5 casi no se pasa.
- **Decidido (28 dic):** se hacen de diez en diez, cada tanda con su tema, ambiente e historia. La primera: [REGION_1.md](REGION_1.md).

## Un mundo que recuerda
- **Actos** (`game/world/world_memory.gd`): liberar, robar, perdonar o mentir queda apuntado con su piso.
- **Ecos** (`data/echoes.json`): vuelven pisos después. Quien salvaste te abre una puerta; a quien robaste te tiende una emboscada.
- **Habitantes** (ver [HABITANTES.md](HABITANTES.md)): cambian saludo, precio y encargos según tus actos, y hablan de tu último piso y de lo que llevas puesto.
- **Rivales**: otros Despiertos suben a su ritmo; te adelantan, te piden ayuda o te retan.

## El pueblo cambia
El pueblo empieza medio cerrado y **se abre con lo que haces en la torre**:

| Al completar | En el pueblo |
|---|---|
| Piso 1 (rescatar la caravana de artesanos) | Abren los cuatro talleres, uno por clase |
| Piso 2 | El mercader trae género; aparece el tablón de encargos |
| Piso 3 (prisioneros) | Llegan vecinos nuevos y abre la taberna de noche |
| Piso 5 | Muralla y guardia; abre el coliseo |
| Piso 10 | Fiesta, plaza nueva y estatua del guardián |

**Eventos de mundo** en ciudad y pisos: noche de cuervos, caravana, plaga, eclipse, asalto al pueblo si dejaste vivo al capitán.
Compartidos y con hora del servidor cuando haya varios jugadores.

## Objetos y equipo
- **Ranuras**: arma, mano izquierda, casco, hombreras, peto, guantes, piernas, botas, capa y anillo.
- **Grados**: normal, raro, épico, único, legendario y mítico. Suben los números, pero lo que importa es el efecto: cambia cómo juegas.
- **De dónde sale lo mejor**: mitad guardianes, mitad oficios. La tienda solo vende lo básico.
- **Oficios** (ver [OFICIOS.md](OFICIOS.md)): material, receta y maestría dan el grado, con un mejor resultado raro que se celebra. El objeto guarda
  quién lo hizo y su historia ("venció al guardián del piso 10").
- **Objetos que crecen**: unos pocos suben contigo al cumplir condiciones propias.
- **Sets**: 2 y 4 piezas dan un efecto. Las piezas sueltas siguen siendo una opción buena.
- **Objetos únicos**: uno por mundo, con pasos secretos (`data/uniques.json`).
- Todo lo que te pones **se ve**.

## Piso 1 · Bosque del Cuervo
Hoy el piso 1 sortea una de cinco misiones por partida: [pisos/PISO_01_MISIONES.md](pisos/PISO_01_MISIONES.md). Lo de abajo es la misión `clasico`.
Los pisos 2-10 se harán basados en [LORE.md](LORE.md).

Enseña el juego sin parecer un tutorial. Objetivo principal: **encontrar a los artesanos de la caravana que se llevaron los Cuervos, con Brann el herrero al frente**.

1. **La linde.** Un guía herido junto a una hoguera cuenta que asaltaron la caravana. Huellas y tres pistas llevan río arriba.
2. **Dos caminos.** El campamento del norte tiene a los prisioneros; el del sur, el cargamento con sus herramientas. El primero que ataques pone en
   alerta al otro: más guardia si fuiste por la fuerza, menos si entraste con cuidado.
3. **El puente roto.** Hay que repararlo mientras llegan oleadas; los prisioneros que salvaste ayudan.
4. **El capitán del Cuervo.** Duelo en el claro alto. Al vencerlo eliges: perdonarlo o entregarlo. La torre lo recuerda.

Opcionales: primeros materiales, la bolsa de Orla, una cueva con cofre tras la cascada, dos notas.
Al volver, los cuatro maestros abren taller: ahí empiezan los oficios.
