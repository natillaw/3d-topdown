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
| Clic | Dardos arcanos | 0 | — | Tres dardos (0,78 · 0,78 · 1,2 con salpicadura), 7 m |
| Clic mantenido | Rayo de orbes | 12 | 3 s | 2,1 (+44 % a carga completa, +1,2 por orbe); con 3 orbes atraviesa y abre |
| Clic der. | Destello | 15 | 5,5 s | Teletransporte de 3,8 m; deja una copia de hielo que abre a quien la golpee |
| Q · A | Nova de escarcha | 25 | 9 s | 1,2; empuja, ralentiza y a quemarropa congela y abre |
| Q · B | Muro de hielo | 20 | 11 s | Pared de 3,2 m, 2,5 s; corta paso y disparos; quien choca queda abierto |
| E · A | Vórtice | 30 | 12 s | Atrae 1,1 s y abre a quien siga dentro; se sale andando a tiempo o con la movilidad |
| E · B | Escudo arcano | 25 | 15 s | Absorbe el 12 % de la vida durante 4 s; al acabar empuja y da orbes |
| R · A | Meteoro | 35 | 9 s | 4,6 (+60 % al abierto) a los 0,85 s; brasas 2 s |
| R · B | Cadena de rayos | 30 | 7 s | 2,0 al instante, 3 saltos (+2 y +50 % por abiertos) |

Orbes: hasta 3, duran 12 s; uno por hechizo lanzado y uno por combo de dardos entero.

## Cambios respecto a `docs/CLASES_KITS.md`
- Daños subidos (dardos 0,42 → 0,78; Meteoro 2,6 → 4,6; Cadena 0,95 → 2,0): con los del diseño el bot tardaba 48 s
  en matar al espadachín.
- Maná 8/s → 5/s y el Rayo cuesta 12, para que se note.
- Escudo 20 % → 12 % y 13 s → 15 s: dominaba contra el guerrero.
- Vórtice: atracción 130 → 100 px/s, para poder salir andando ahora que no hay salto.
- PvP: daño del mago 0,98 → 1,15 (`data/rules.json`).

## Equilibrio (provisional: solo bots, `tools/sim_mage.gd`)
Juego A = Nova, Vórtice, Meteoro. Juego B = Muro, Escudo, Cadena.

| Medida | A | B | Objetivo |
|---|---|---|---|
| Matar al espadachín jugando bien (30 peleas) | gana 30/30, mediana 26,6 s | gana 30/30, mediana 47,3 s | 14-20 s |
| Solo aporrear el clic (30 peleas) | gana 1/30, muere a los 18,3 s | — | por los pelos |
| Contra el guerrero (40 duelos) | 13/40 (33 %) | 25/40 (63 %) | 40-60 % |

El bot del mago no busca línea de tiro detrás de las columnas y apenas rota sus hechizos; el del guerrero rodea mal
el muro. Estas cifras sirven para detectar extremos, no para afinar: falta jugarlo a mano.
