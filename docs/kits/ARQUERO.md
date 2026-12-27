# Arquero

El arquero gana por puntería: dispara corriendo y, cuando se planta, busca el punto perfecto.
Reglas en `game/sim/kits/archer_kit.gd`; números en `data/classes/archer.json` y `data/skills/archer.json`.

## Botones
| Botón | Habilidad | Números |
|---|---|---|
| Clic (soltar antes de 0,2 s) | Flechas | 0,38 + 0,38 + 2 × 0,34; alcance 7 m; se anda al 75 % |
| Clic mantenido | Tensado (espera 1,5 s) | flojo 0,9 · normal 1,7 · **perfecto 2,6**; alcance 8 m; se anda al 35 % |
| Clic der. | Salto con disparo (5,5 s) | 2,8 m hacia donde se mueve, intocable 0,15 s; el siguiente punto llega en la mitad |
| Q | Gancho (8 s) / Rebufo (9 s) | 6,5 m de flecha; sobre un enemigo tira de los dos · 3 m atrás, aparta 1,5 m, contra un muro abre |
| E | Marca (25, 12 s) / Cepo (10 s, máx. 2) | +10 % por flecha, la 5.ª abre · lanzado a 5 m, se arma, quien lo pisa queda abierto |
| R | Perforante (30, 6 s) / Lluvia (35, 9 s) | 1,9, +60 % a un abierto, retrocede 0,8 m · 7 × 0,3, +60 % a los abiertos |

**Punto perfecto:** de 0,52 a 0,80 s desde que se pulsa (0,55 + 0,18 de ventana, −0,03 / +0,04 de margen). Lo juzga
el servidor contando ticks. Atraviesa, es crítico (el 2,6 ya lo cuenta) y abre. El anillo del cursor se cierra y
al tocar el interior se suelta. Esquivar por poco con el salto deja el siguiente tensado perfecto de 0,2 a 0,75 s.

**Concentración:** empieza en 40, máximo 100. +8 por acierto a 4 m o más, +20 por perfecto, −15 al recibir un golpe.
No sube sola.

A menos de 2 m las flechas pegan un 25 % menos.

## Medidas (provisionales)
`tools/godot.sh 60 --headless --path . -s res://tests/sim_archer.gd -- 30 pve,mash` (y `warrior`, `pvp`). 30 peleas
cada una, kit gancho + marca + perforante, con bots.

| Pelea | Resultado |
|---|---|
| Arquero contra el espadachín | 30/30, mediana 16,9 s, 61 de daño por segundo, pierde un 2 % de vida |
| Guerrero contra el espadachín | 30/30, mediana 17,2 s, 61 de daño por segundo, pierde un 29 % |
| Arquero que solo aporrea | 0/30 (muere a los 17 s) |
| Arquero contra guerrero (arena) | 45/90 (16, 14 y 15 de 30), mediana unos 60 s |

Vida: 312 en aventura; en la arena, efectiva al 74 % de la del guerrero (`class_tuning`: vida 2,3, daño 0,5).

## Lo que no cuadra todavía
- El espadachín anda a 78 px/s y el arquero a 200: quien guarda la distancia casi no recibe daño contra él. No se ha
  tocado al bandido (es de todos).
- Aporrear pierde con más claridad de la que pide el diseño («por los pelos»).
- Rebufo, cepo y lluvia tienen pruebas de reglas, pero no se han medido con bots.

## Arte y herramientas
- `tools/blender/make_weapon_archer.py`: arco, flecha y carcaj. `game/actors3d/archer_gear.gd`: palas, cuerda y flecha.
- `tools/anim/archer_clips.gd` y `archer_solver.gd`; se hornean con `tools/build_archer_anims.sh`.
- `client/fx/archer_fx.gd`: efectos. Las flechas clavadas duran 3 s (28 como mucho).
- `tools/archer_shots.tscn` + `tools/archer_sheets.py`: hojas de cuadros y clip en la arena.
