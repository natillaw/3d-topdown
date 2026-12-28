# Mago

Controla la distancia y el terreno con un bastón. Vive de preparar el golpe: orbes, abrir y rematar. Sin salto.
Reglas en `game/sim/kits/mage_kit.gd`, datos en `data/skills/mage.json`, efectos en `client/fx/mage_fx.gd`,
animaciones en `tools/anim/mage_clips.gd` (se regeneran con `tools/build_warrior_anims.sh class=mage`).

## Recurso: Maná
100 de máximo y 5 por segundo (antes 8). Los dardos son gratis y jugar bien da maná: 1,5 por dardo acertado (los flojos
de retroceso no dan), 6 más al acertar el combo entero y 18 por cada abierto que remata el Meteoro.
Gastando todo en cuanto vuelve sin acertar, falta maná hacia los 10 s (medido en la prueba: 9,6 s). Por debajo de 20 aparece
«SIN MANÁ» sobre la cabeza, visible también para el rival.

## Habilidades
Daño = multiplicador sobre el ataque del personaje.

| Tecla | Habilidad | Coste | Espera | Qué hace |
|---|---|---|---|---|
| Clic | Dardos arcanos | 0 | — | Tres dardos (0,5 · 0,5 · 0,78 con salpicadura), 7 m; lanzados retrocediendo pegan ×0,65 |
| Clic mantenido | Rayo de orbes | 12 | 3 s | 3,4 (+44 % a carga completa, +2,1 por orbe); con 3 orbes atraviesa y abre |
| Clic der. | Destello | 15 | 5,5 s | Teletransporte de 5 m; deja una copia de hielo que abre a quien la golpee |
| Q · A | Nova de escarcha | 25 | 9 s | 2,0; empuja, ralentiza y a quemarropa congela y abre |
| Q · B | Muro de hielo | 25 | 11 s | Pared de 3,2 m, 2,5 s; al salir, las púas pegan 4,5 y abren a quien pillen; corta paso y disparos; quien choca queda abierto |
| E · A | Vórtice | 25 | 12 s | Atrae 1,1 s, pega 3,5 y abre a quien siga dentro; se sale andando a tiempo o con la movilidad |
| E · B | Escudo arcano | 25 | 15 s | Absorbe el 12 % de la vida durante 4 s; al romperse o acabar estalla: pega 4,0, abre, empuja y da orbes |
| R · A | Meteoro | 35 | 9 s | 13 (+60 % al abierto) a los 0,85 s; brasas 2 s; rematar devuelve 18 de maná |
| R · B | Cadena de rayos | 45 | 7 s | 10 al instante; 3 saltos (+2 por abiertos) que pegan el 60 % del anterior; +80 % a los abiertos |

Contra jugadores, Muro, Escudo y Cadena pegan menos (`rival_mult`: 0,4 · 0,6 · 0,24): caen sin aviso que leer.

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
- El daño está en los hechizos (dardos 0,5): los dardos hacen un 21-22 % del daño jugando bien.
- Los dardos pegan menos retrocediendo (×0,65). Era ×0,22, puesto contra un bandido que no alcanzaba a nadie; el
  espadachín sí alcanza y «huir y solo clic» gana 0 de 100 también sin casi castigo (probado con ×1).
- La Cadena decae en cada salto y premia abrir; Muro y Escudo hacen daño propio y abren.
- Maná 8/s → 5/s y el Rayo cuesta 12, para que se note.
- Escudo 20 % → 12 % y 13 s → 15 s: dominaba contra el guerrero.
- Vórtice: atracción 130 → 100 px/s, para poder salir andando ahora que no hay salto.
- PvP: daño del mago 1,1 (`data/rules.json`; fue 1,15 y 1,55 antes del bandido espadachín).

## Equilibrio (solo bots, `tools/sim_mage.gd`)
`bash tools/godot.sh 200 --headless --path . -s res://tools/sim_mage.gd -- all|group|pvp 100 a|b`
El bot que juega bien reacciona en 0,22 s, rodea las columnas, busca línea de tiro y combina Vórtice y Meteoro.
Juego A = Nova, Vórtice, Meteoro. Juego B = Muro, Escudo, Cadena. 100 peleas por fila.

| Contra el espadachín | Victorias | Mediana al ganar | Vida perdida | Dardos | Objetivo |
|---|---|---|---|---|---|
| Juega bien, A | 83/100 | 23,2 s | 54 % | 21 % | 75-95 %, 15-24 s, 25-65 % |
| Juega bien, B | 96/100 | 25,7 s | 45 % | 22 % | igual |
| Solo clic, casi quieto (A y B) | 0/100 | — | 100 % | 100 % | < 10 % |
| Huir y solo clic (A y B) | 0/100 | — | 100 % | 100 % | < 10 % |

Con 200 semillas: A 167/200 en 19,7 s y B 194/200 en 25,3 s. **El juego B queda un punto por encima** de las victorias
y algo lento: contra este bandido, acortar sus peleas sube las victorias, y alargarlas las baja.

| Contra 3 espadachines, 1 min (20 semillas, nadie muere) | A | B | Objetivo |
|---|---|---|---|
| Daño total | 2964 | 2904 (×0,98) | B como mucho ×1,5 de A |

| Duelo contra el guerrero | Victorias del mago | Objetivo |
|---|---|---|
| A | 60/100 | 40-60 % |
| B | 52/100 | 40-60 % |

Falta jugarlo a mano.

## Piso 1 (nivel 2, piezas de inicio)
A nivel 2 todas las clases llevan solo la Q: la E llega en el nivel 4 y la R en el 8. El mago se quedaba corto de daño
contra el capitán (24/40, 111 s, 91 % de vida perdida). Se arregla solo en el equipo de mago (`data/items.json`), que no
cuenta en la arena: los seis bastones y varitas
suman +9/+12 de daño de arma (el mago pega por el arma y el Intelecto apenas suma; la armadura no se toca).

| `tests/sim_enemies.gd` | Antes | Ahora | Las otras tres |
|---|---|---|---|
| Capitán: gana | 24/40 | 107/120 | 36-40/40 |
| Capitán: mediana | 111 s | 81 s | 66-85 s |
| Capitán: vida perdida | 91 % | 70 % | 54-70 % |
| Trío | 26,4 s | 21,6 s | 16-23 s |
