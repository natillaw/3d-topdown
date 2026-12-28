# Pícaro

Nunca está donde le pegan: entra, corta y ya no está. Dos dagas (la izquierda en agarre inverso). Sin salto.
Reglas en `game/sim/kits/rogue_kit.gd`, datos en `data/skills/rogue.json` y `data/classes/rogue.json`, efectos en
`client/fx/rogue_fx.gd`, animaciones en `tools/anim/rogue_clips.gd` (se hornean con
`tools/godot.sh 100 --headless --path . -s res://tools/anim/bake_warrior.gd -- rogue`).
Pruebas en `tests/test_rogue.gd`, equilibrio en `tests/sim_rogue.gd`, capturas en `tools/capture_rogue.gd`.

## Recurso: Energía
100 de máximo y 14 por segundo. La voltereta cuesta 25: sin energía no hay defensa.

## La Espalda
Pegar desde el arco trasero de 140° es crítico y devuelve 6 de energía. Cerca de un enemigo (3,5 m) se ve un arco
fino en el suelo a su espalda, que se enciende y se rellena al entrar en él.

## Habilidades
Daño = multiplicador sobre el ataque del personaje.

| Tecla | Habilidad | Coste | Espera | Qué hace |
|---|---|---|---|---|
| Clic | Cuatro colmillos | 0 | — | Cuatro cortes alternando manos, 1,5 m (0,25 · 0,25 · 0,25 · 0,5), andando al 80 % |
| Clic mantenido | Cruce | 20 | 3 s | Carga hasta 0,5 s; atraviesa cortando en cruz y acaba a su espalda, mirándolo. 1,65-2,64 |
| Clic der. | Voltereta | 25 | 0,8 s | 2,6 m, atraviesa cuerpos, intocable 0,2 s; esquivar en los primeros 0,15 s abre al atacante |
| Q · A | Paso sombrío | 0 | 8 s | Aparece a la espalda del enemigo apuntado (5,5 m) tras un aviso de humo. No pega |
| Q · B | Daga ancla | 0 | 8 s | Daga que se clava (7 m, 0,4); Q otra vez antes de 2,5 s: vuela hasta ella cortando (1,3) |
| E · A | Filo envenenado | 0 | 12 s | 4 golpes ponen veneno (3 de daño por segundo y carga, 5 s); con 4 cargas queda abierto |
| E · B | Bomba de humo | 0 | 13 s | Nube de 2,2 m, 2,5 s: dentro no se le puede apuntar; el primer golpe al salir abre |
| R · A | Garganta | 15 | 6 s | Un tajo (1,5); al abierto +70 %, por la espalda +30 %. Si mata, vuelve al instante |
| R · B | Danza de filos | 20 | 9 s | 4 cortes saltando (0,7), intocable en el salto; cada abierto, un salto más (máx. 3). Revienta el veneno |

## Cambios respecto a `docs/CLASES_KITS.md`
- Colmillos 0,28/0,55 → 0,25/0,5 y Cruce 1,5-2,4 → 1,65-2,64: los básicos pasaban del 40 % del daño.
- Danza 0,45 → 0,7 por corte: con 0,45 el juego B se quedaba corto.
- Garganta cuesta 15 y la Danza 20 (el diseño no decía coste).
- PvP: daño del pícaro 0,8 → 0,87 con vida 2,2 (`data/rules.json`).

## Equilibrio (solo bots, `tests/sim_rogue.gd`)
Juego A = Paso, Veneno, Garganta. Juego B = Ancla, Humo, Danza. El bot que juega bien ve los avisos a los 0,22 s y
rueda con un margen al azar (0,04-0,34 s antes del golpe): no siempre esquiva.

| Medida (40 peleas) | A | B | Objetivo |
|---|---|---|---|
| Matar al espadachín jugando bien | gana 40/40, mediana 18,8 s | gana 40/40, mediana 19,5 s | 14-20 s |
| Daño de los básicos jugando bien | 36 % | 32 % | menos del 40 % |
| Vida perdida de media | 17 % | 9 % | — |
| Solo aporrear el clic | gana 0/40, muere a los 17,1 s | — | perder casi siempre |
| Contra el guerrero (60 duelos) | 23/60 (38 %) | 37/60 (62 %) | 40-60 % |

El bot gana siempre: una persona fallará bastante más. El duelo contra el guerrero es muy sensible al daño en PvP
(con 0,84 gana 27 % / 48 %; con 0,9, 52 % / 73 %). En el juego B el humo casi no se usa (el bot solo lo tira con
el enemigo descubierto). Falta jugarlo a mano.
