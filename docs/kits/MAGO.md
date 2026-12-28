# Mago

Controla la distancia y el terreno con un bastón. Vive de preparar el golpe: orbes, abrir y rematar. Sin salto.
Reglas en `game/sim/kits/mage_kit.gd`, datos en `data/skills/mage.json`, efectos en `client/fx/mage_fx.gd`,
animaciones en `tools/anim/mage_clips.gd` (se regeneran con `tools/build_warrior_anims.sh class=mage`).

## Recurso: Maná
100 de máximo y 5 por segundo (antes 8). Los dardos son gratis; el tercero de un combo acertado devuelve 6.
Gastando todo en cuanto vuelve, falta maná hacia los 10 s (medido en la prueba: 9,6 s). Por debajo de 20 aparece
«SIN MANÁ» sobre la cabeza, visible también para el rival.

## Habilidades
Daño = multiplicador sobre el ataque del personaje.

| Tecla | Habilidad | Coste | Espera | Qué hace |
|---|---|---|---|---|
| Clic | Dardos arcanos | 0 | — | Tres dardos (0,5 · 0,5 · 0,78 con salpicadura), 7 m; lanzados retrocediendo pegan ×0,22 |
| Clic mantenido | Rayo de orbes | 12 | 3 s | 3,4 (+44 % a carga completa, +2,1 por orbe); con 3 orbes atraviesa y abre |
| Clic der. | Destello | 15 | 5,5 s | Teletransporte de 5 m; deja una copia de hielo que abre a quien la golpee |
| Q · A | Nova de escarcha | 25 | 9 s | 2,0; empuja, ralentiza y a quemarropa congela y abre |
| Q · B | Muro de hielo | 20 | 11 s | Pared de 3,2 m, 2,5 s; al salir, las púas pegan 4,5 y abren a quien pillen; corta paso y disparos; quien choca queda abierto |
| E · A | Vórtice | 30 | 12 s | Atrae 1,1 s, pega 2,5 y abre a quien siga dentro; se sale andando a tiempo o con la movilidad |
| E · B | Escudo arcano | 25 | 15 s | Absorbe el 12 % de la vida durante 4 s; al romperse o acabar estalla: pega 4,0, abre, empuja y da orbes |
| R · A | Meteoro | 35 | 9 s | 9,5 (+60 % al abierto) a los 0,85 s; brasas 2 s |
| R · B | Cadena de rayos | 30 | 7 s | 5,5 al instante; 3 saltos (+2 por abiertos) que pegan el 60 % del anterior; +80 % a los abiertos |

Contra jugadores, Muro, Escudo y Cadena pegan menos (`rival_mult`: 0,4 · 0,6 · 0,3): caen sin aviso que leer.

El juego B se juega abriendo primero (Muro sobre el rival, Escudo pegado o Rayo de tres orbes) y rematando con la Cadena.

Orbes: hasta 3, duran 12 s; uno por hechizo lanzado y uno por combo de dardos entero.

## Cómo se ve
- Los dardos salen de la palma (1.º) o del cristal del bastón (2.º y 3.º); el 3.º es un orbe grande con esquirlas.
- Los dardos flojos (lanzados retrocediendo) son una mota gris sin cola.
- Los orbes se apartan de la cabeza y del sombrero.
- El rayo engorda, dura y sacude más con cada orbe gastado (0 a 3).
- Meteoro: un aro amarillo se cierra sobre la marca mientras cae la roca; las brasas son suelo chamuscado con borde
  naranja y llamas, y parpadean antes de apagarse.

## Cambios respecto a `docs/CLASES_KITS.md`
- El daño está en los hechizos (dardos 0,5): los básicos hacen un 14 % del daño jugando bien.
- Los dardos pierden casi toda la fuerza si se lanzan retrocediendo: «huir y solo clic» ganaba 45 de 100.
- La Cadena decae en cada salto y premia abrir; Muro y Escudo hacen daño propio y abren.
- Maná 8/s → 5/s y el Rayo cuesta 12, para que se note.
- Escudo 20 % → 12 % y 13 s → 15 s: dominaba contra el guerrero.
- Vórtice: atracción 130 → 100 px/s, para poder salir andando ahora que no hay salto.
- PvP: daño del mago 1,15 → 1,55 (`data/rules.json`).

## Equilibrio (solo bots, `tools/sim_mage.gd`)
`bash tools/godot.sh 200 --headless --path . -s res://tools/sim_mage.gd -- all|group|pvp 100 a|b`
El bot que juega bien reacciona en 0,22 s, rodea las columnas, busca línea de tiro y combina Vórtice y Meteoro.
Juego A = Nova, Vórtice, Meteoro. Juego B = Muro, Escudo, Cadena. 100 peleas por fila.

| Contra el espadachín | Victorias | Mediana al ganar | Daño de dardos | Objetivo |
|---|---|---|---|---|
| Juega bien, A | 100/100 | 18,9 s | 13 % | 14-20 s, < 40 % |
| Juega bien, B | 100/100 | 17,8 s | 14 % | 14-20 s, < 40 % |
| Solo clic, casi quieto | 0/100 | — (muere hacia los 18 s) | 100 % | pierde la mayoría |
| Huir y solo clic | 23/100 | 72,7 s | 100 % | 25 como mucho |

| Contra 3 espadachines, 1 min (20 semillas, nadie muere) | A | B | Objetivo |
|---|---|---|---|
| Daño total | 2743 | 3376 (×1,23) | B como mucho ×1,5 de A |

| Duelo contra el guerrero | Victorias del mago | Objetivo |
|---|---|---|
| A | 43/100 | 40-60 % |
| B | 55/100 | 40-60 % |

Falta jugarlo a mano.
