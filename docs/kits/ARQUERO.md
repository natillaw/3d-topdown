# Arquero

El arquero gana por puntería: dispara corriendo y, cuando se planta, busca el punto perfecto.
Reglas en `game/sim/kits/archer_kit.gd`; números en `data/classes/archer.json` y `data/skills/archer.json`.

## Botones
| Botón | Habilidad | Números |
|---|---|---|
| Clic (soltar antes de 0,2 s) | Flechas | 0,6 + 0,6 + 2 × 0,5; 0,65 / 0,65 / 0,76 s entre flechas (combo 2,06 s), sale a 0,30 / 0,30 / 0,38 s; 760 px/s, alcance 7 m; se anda al 75 % |
| Clic mantenido | Tensado (espera 1,5 s) | flojo 0,9 · normal 1,7 · **perfecto 2,6**; 620 / 820 / 1150 px/s, alcance 8 m; se anda al 35 % |
| Clic der. | Salto con disparo (5,5 s) | 2,8 m hacia donde se mueve, intocable 0,15 s; el siguiente punto llega en la mitad |
| Q | Gancho (8 s) / Rebufo (9 s) | 6,5 m de flecha; sobre un enemigo tira de los dos · 3 m atrás, aparta 1,5 m, contra un muro abre |
| E | Marca (25, 12 s) / Cepo (10 s, máx. 2) | +10 % por flecha, la 5.ª abre · lanzado a 5 m, se arma en 0,7 s, dura 12 s, quien lo pisa queda abierto |
| R | Perforante (30, 6 s) / Lluvia (35, 9 s) | 1,9, +60 % a un abierto, retrocede 0,8 m · zona de 2,2 m, 7 × 0,3 (cada 0,2 s desde 0,35 s), +60 % a los abiertos |

**Punto perfecto:** de 0,52 a 0,80 s desde que se pulsa (0,55 + 0,18 de ventana, −0,03 / +0,04 de margen). Lo juzga
el servidor contando ticks. Atraviesa, es crítico (el 2,6 ya lo cuenta) y abre. El anillo del cursor se cierra y
al tocar el interior se suelta; en la punta de la flecha se enciende una estrella blanca que dura toda la ventana.
Esquivar por poco con el salto deja el siguiente tensado perfecto de 0,2 a 0,75 s.

**Remate:** la marca, el cepo y el perfecto abren; la Perforante y la Lluvia rematan (+60 %). Se celebra con pausa,
sacudida, estallido de oro, esquirlas de flecha y el número dorado o «¡Remate!» (la Lluvia, una sola vez, en su primer impacto sobre un abierto).

**Orientación:** mientras dispara y 0,5 s después sigue mirando a la puntería; las piernas andan de lado o hacia atrás.
Es solo visual (`client/arena.gd`, `AIM_HOLD`).

El evento del cepo que salta lleva `prey` (jugador, enemigo o muñeco): el cliente cierra la trampa sobre ese.

A menos de 2 m las flechas pegan un 25 % menos.

## Concentración (el pulso)
Empieza en 100, máximo 100.

- **Gasta:** 10 cada disparo (rápido o tensado), 25 la marca, 30 la perforante, 35 la lluvia. Recibir un golpe, 10.
- **Devuelve:** el perfecto, 30. Tras 0,6 s sin disparar ni tensar vuelve a 25 por segundo, también andando.
- **Sin pulso** (al llegar a 0, hasta volver a 20): la flecha rápida pega al **15 %**, se anda un **35 % más despacio**
  y no hay perfecto. Se puede seguir haciendo todo lo que no cueste concentración: saltar, gancho, rebufo, cepo,
  tensar (normal) o dejar de disparar un momento y respirar. Se ve: tiembla el arco, el anillo del cursor sale roto,
  parpadea la barra, el icono de lentitud y, la primera vez, «Sin pulso: respira».

Machacar el clic la vacía en unos 6,6 s.

## Medidas
`tools/godot.sh 220 --headless --path . -s res://tests/sim_archer.gd -- 30 pve,mash,flee` (y `warrior,pvp`; el cuarto
argumento cambia el kit: `arc_blast,arc_snare,arc_rain`). Con bots; kit gancho + marca + perforante salvo que se diga.

| Pelea contra el espadachín | Gana | Mediana | % del daño por básicos | Vida perdida |
|---|---|---|---|---|
| Juega bien | 30/30 | 17,8 s | 14 % | 0 % |
| Juega bien, rebufo + cepo + lluvia | 30/30 | 20 s | 18 % | 1 % |
| Solo clic | 0/30 | muere a los 19 s | 100 % | 100 % |
| Huye y solo clic (rodea la arena y salta) | 0/30 en 90 s | — | 100 % | 52 % |
| Huye y solo clic, sin límite útil (300 s, 20 peleas) | 8/20 | 162 s | 100 % | 85 % |
| Guerrero (referencia) | 30/30 | 15,1 s | — | 28 % |

En la arena contra el guerrero: 32/60 (53 %), mediana 61 s.

Vida: 312 en aventura. En la arena, `class_tuning` en `data/rules.json`: vida 2,3, daño 0,6.

## Lo que no cuadra todavía
- El espadachín anda a 78 px/s y el arquero a 200: quien guarda la distancia y juega bien casi no recibe daño. No se ha
  tocado al bandido (es de todos).
- Huir haciendo solo clic aún puede ganar tras más de dos minutos, ya casi sin vida.
- El bot que huye no para a respirar; uno que alternara ráfaga y carrera ganaría antes (es gestionar el recurso).
- Con rebufo + cepo + lluvia se tarda lo justo del límite alto (20 s).
- Los duelos contra mago y pícaro no se han medido.

## Arte y herramientas
- `tools/blender/make_weapon_archer.py`: arco, flecha y carcaj. `game/actors3d/archer_gear.gd`: palas, cuerda, flecha y
  el giro del torso que deja la flecha cargada apuntando donde se mira.
- `tools/anim/archer_clips.gd` y `archer_solver.gd`; se hornean con `tools/build_archer_anims.sh`. `leave`: segundo desde
  el que, andando, el torso suelta el disparo.
- Ropa: `arena_look.paint` en `data/classes/archer.json` (color por material, o por pieza y material).
- `client/fx/archer_fx.gd`: efectos. Las flechas clavadas duran 3 s (28 como mucho).
- `tools/archer_shots.tscn` + `tools/archer_sheets.py`: hojas de cuadros y clip en la arena (`SEX=female`, `CLOSE=1`).
