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
| Clic | Dardos arcanos | 0 | — | Tres dardos (0,4 · 0,4 · 0,62 con salpicadura), 7 m |
| Clic mantenido | Rayo de orbes | 12 | 3 s | 3,4 (+44 % a carga completa, +1,8 por orbe); con 3 orbes atraviesa y abre |
| Clic der. | Destello | 15 | 5,5 s | Teletransporte de 5 m; deja una copia de hielo que abre a quien la golpee |
| Q · A | Nova de escarcha | 25 | 9 s | 2,0; empuja, ralentiza y a quemarropa congela y abre |
| Q · B | Muro de hielo | 20 | 11 s | Pared de 3,2 m, 2,5 s; corta paso y disparos; quien choca queda abierto |
| E · A | Vórtice | 30 | 12 s | Atrae 1,1 s, pega 1,8 y abre a quien siga dentro; se sale andando a tiempo o con la movilidad |
| E · B | Escudo arcano | 25 | 15 s | Absorbe el 12 % de la vida durante 4 s; al acabar empuja y da orbes |
| R · A | Meteoro | 35 | 9 s | 8,2 (+60 % al abierto) a los 0,85 s; brasas 2 s |
| R · B | Cadena de rayos | 30 | 7 s | 11 al instante (contra jugadores ×0,29), 3 saltos (+2 y +50 % por abiertos) |

Orbes: hasta 3, duran 12 s; uno por hechizo lanzado y uno por combo de dardos entero.

## Cómo se ve
- Los dardos salen de la palma (1.º) o del cristal del bastón (2.º y 3.º); el 3.º es un orbe grande con esquirlas.
- El rayo engorda, dura y sacude más con cada orbe gastado (0 a 3).
- Meteoro: un aro amarillo se cierra sobre la marca mientras cae la roca; las brasas son suelo chamuscado con borde
  naranja y llamas, y parpadean antes de apagarse.

## Cambios respecto a `docs/CLASES_KITS.md`
- Dardos 0,42 → 0,4 (tercero 0,62) y el daño en los hechizos: los básicos hacen un cuarto del daño jugando bien.
- Maná 8/s → 5/s y el Rayo cuesta 12, para que se note.
- Escudo 20 % → 12 % y 13 s → 15 s: dominaba contra el guerrero.
- Vórtice: atracción 130 → 100 px/s, para poder salir andando ahora que no hay salto.
- PvP: daño del mago 1,15 → 1,35 (`data/rules.json`) y la Cadena pega ×0,29 contra jugadores (`rival_mult`).

## Equilibrio (solo bots, `tools/sim_mage.gd`)
`bash tools/godot.sh 200 --headless --path . -s res://tools/sim_mage.gd -- all|pvp 100 a|b`
El bot que juega bien reacciona en 0,22 s, rodea las columnas, busca línea de tiro y combina Vórtice y Meteoro.
Juego A = Nova, Vórtice, Meteoro. Juego B = Muro, Escudo, Cadena. 100 peleas por fila.

| Contra el espadachín | Victorias | Mediana al ganar | Daño de dardos | Objetivo |
|---|---|---|---|---|
| Juega bien, A | 100/100 | 18,8 s | 24 % | 14-20 s, < 40 % |
| Juega bien, B | 100/100 | 18,5 s | 25 % | 14-20 s, < 40 % |
| Solo clic, casi quieto | 0/100 | — (muere hacia los 18 s) | 100 % | pierde la mayoría |
| Huir y solo clic | 45/100 | 53,1 s | 100 % | pierde la mayoría |

| Duelo contra el guerrero | Victorias del mago | Objetivo |
|---|---|---|
| A | 50/100 | 40-60 % |
| B | 59/100 | 40-60 % |

Falta jugarlo a mano. La Cadena (11 contra enemigos) es muy fuerte contra grupos y no se ha medido en los pisos.
