# Piso 2 · El Vado (río y colmenas, mediodía)

Objetivo principal: **llevar a la aldea al otro lado del río**. Familias: investigar, cazar, llevar y decidir.
Textos en `data/floors/floor_02_story.json`. Regla del piso: **en el agua se anda lento** (como el fango) y las avispas se calman con humo.

## Lugar y ambiente
Río ancho de agua clara con fondo de piedras, juncos altos, una barcaza amarrada, casas de la aldea en la orilla oeste y un árbol
enorme con la colmena madre en la orilla este. Luz de mediodía, dorada; zumbido de fondo que sube cerca de las colmenas.

## Enemigo nuevo: avispa
Dispara a distancia y se aparta. Enseña a **acercarse esquivando** y a cortar su disparo con el pesado. Junto a una hoguera de humo verde
no atacan. Además, falsos leñadores del Cuervo (`bandit_thug`, `bandit_archer`) que **huyen a avisar**.

## Los cuatro actos (≈30 min)
| Acto | min | Objetivo jugable | Hoguera |
|---|---|---|---|
| 1. El vado no se deja | 6 | Leer tres señales y **sondear el paso** piedra a piedra (quien falla vuelve a la orilla) | El embarcadero |
| 2. Dos orillas (en cualquier orden) | 12 | **Dar caza** a los falsos leñadores antes de que lleguen al cuerno · **conseguir la pértiga** del carro varado de Orla | La isla de juncos |
| 3. La crecida | 6 | **Gobernar la barcaza** con la aldea a bordo: esquivar troncos y espantar avispas; en el agua flota alguien herido | La orilla este |
| 4. El árbol de la reina | 6 | Ahumar (mantener tres braseros mientras la reina baja) o quemar (subir con la tea y vencerla) | El pie del árbol |

## Decisiones (actos que apunta `tower.memory.record(acto, 2)`)
- `smoked_hives` / `burned_hives`: la del piso. Ahumar es más largo y sin muertes; quemar es un combate corto y el vado queda limpio.
- `paid_merchant` / `robbed_merchant`: la pértiga de Orla.
- `helped_scout` / `ignored_scout`: el explorador de la Vigía que arrastra la corriente.
- Marca `vado_water`: si llenas el frasco en el manantial oculto (abre el encargo «Agua del Vado»). `vigia_whistle` **no** toca aquí: es del piso 7.

## Lo que cambia según Ivo Salas
| | Perdonado (`captain_spared`) | Entregado (`captain_delivered`) |
|---|---|---|
| Quién aparece | Nela, su hermana, en el embarcadero | Hombres suyos sin mando haciendo de leñadores |
| Ayuda / peligro | Marca las piedras buenas: la mitad del sondeo ya hecha | Dos corredores más en la caza; traen hambre, no órdenes |
| Precio | El barquero no lleva gratis a quien suelta salteadores: 40 de oro o un frente a pie | El barquero te da la pértiga de repuesto (ayuda), sin cobrar |

## Rincones ocultos y recompensa
1. Manantial tras los juncos altos: frasco del Vado (`vado_water`) y 6 hierbas.
2. Pila hundida de la barcaza vieja: cofre raro (mineral y madera).
3. Cara trasera del árbol: nota de Garrick (segundo nombre, marca `garrick_name_2`).
Recompensa al salir: materiales t1, insignia, una pieza rara y la miel (si ahumaste) o resina negra (si quemaste).

## Actos como datos (formato de `floor_01.json`; faltan las casillas, que pone el mapa)
```json
[
 {"id": "a1", "steps": [
  {"id": "ferryman", "type": "talk", "objective": "a1_ferryman", "who": "ferryman", "dialog": "ferry_intro", "again": "ferry_again"},
  {"id": "signs", "type": "collect", "objective": "a1_signs", "items": [{"clue": "sign_stones"}, {"clue": "sign_rope"}, {"clue": "sign_wax"}]},
  {"id": "ford", "type": "path", "objective": "a1_ford", "dialog": "ford_found"}]},
 {"id": "a2", "parallel": true, "objective": "a2_choose", "steps": [
  {"id": "runners", "type": "hunt", "objective": "a2_runners", "dialog": "runners_down"},
  {"id": "cart", "type": "choice", "objective": "a2_pole", "choice": "merchant", "dialog": "cart_found",
   "outcomes": {"pay": {"deed": "paid_merchant", "tags": ["generous"]}, "take": {"deed": "robbed_merchant", "tags": ["theft", "cruel"]}}}]},
 {"id": "a3", "steps": [
  {"id": "ride", "type": "ride", "objective": "a3_ride", "dialog": "ride_start"},
  {"id": "drift", "type": "choice", "objective": "a3_drift", "choice": "scout", "dialog": "scout_drifting",
   "outcomes": {"help": {"deed": "helped_scout", "tags": ["mercy"]}, "leave": {"deed": "ignored_scout", "tags": ["coward"]}}},
  {"id": "land", "type": "reach", "objective": "a3_land", "dialog": "landed"}]},
 {"id": "a4", "steps": [
  {"id": "tree", "type": "choice", "objective": "a4_decide", "choice": "hives", "dialog": "queen_tree",
   "outcomes": {"smoke": {"deed": "smoked_hives", "tags": ["care", "mercy"]}, "burn": {"deed": "burned_hives", "tags": ["cruel", "brave"]}}},
  {"id": "smoke", "type": "kindle", "objective": "a4_smoke", "only": "smoke", "dialog": "smoke_done"},
  {"id": "queen", "type": "boss", "objective": "a4_queen", "only": "burn", "group": "queen", "dialog": "burn_done"},
  {"id": "leave", "type": "reach", "objective": "a4_exit", "dialog": "exit_open", "complete": true}]}
]
```

## Al volver a Albor (ya hecho: sale de `return` en el archivo de textos)
Tablón de encargos en la plaza y cajas de género de Orla; puesto de miel o colmenas tiznadas según lo que hiciste; frases de Orla, Mira,
Maren, el abuelo y quien se entere de lo del carro y del explorador.

## Hay que fabricar
| Qué | Estado |
|---|---|
| `talk`, `collect` (con `guard`), `reach`, hogueras, cofres, vetas, notas | **Existe** (`net/floor_server.gd`, rama `piso1`) |
| `choice`, `boss` | Descrito en `floor_acts.gd`, sin jugar (lo pide el piso 1) |
| `path` (sondeo de piedras), `hunt` (enemigos que huyen a un punto), `ride` (barcaza que avanza sola), `kindle` (braseros que se apagan) | **Nuevo** |
| Claves de paso `only` (según la elección anterior) y textos `<clave>_spared` / `_delivered` según marca | **Nuevo** |
| Avispa y reina: números en `data/enemies/tier1.json` | **Existe**; falta el modelo 3D y el vuelo |
| Agua que frena (como `mud` de `data/hazards.json`) | Peligro **existe**; falta ponerlo en el río |
| Objetos: pértiga, tea, haz de ramas verdes, frasco del Vado, carro de Orla, barcaza, árbol colmena, braseros | **Nuevo** (modelos) |
