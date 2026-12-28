# Piso 3 · La colina de los estandartes (viento)

Objetivo principal: **sacar de la fortaleza a la gente de la colina sin que la vean salir**. Familias: llevar o robar (entrar sin ser visto),
pelear (estandartes), huir y decidir. REGION_1 pide liberar presos; aquí no se abren jaulas una a una como en el piso 1: se entra a
escondidas y se sale por una polea donde **alguien tiene que ir antes**.
Textos en `data/floors/floor_03_story.json`. Regla del piso: **el viento lleva el ruido**; a favor del viento te oyen antes, y aviva el fuego.

## Lugar y ambiente
Colina pelada de hierba amarilla, empalizada, estandartes granate que dicen hacia dónde sopla, un molino con la vieja polea de sacos
sobre el barranco. Luz de tarde con nubes rápidas; todo se mueve: banderas, hierba, humo.

## Enemigo nuevo: escudero del Cuervo (`bandit_shieldman`)
Para de frente. Enseña a **rodearlo** o a abrirle la guardia con el pesado. Los estandartes plantados (`crow_standard`) animan a los que
tienen cerca: enseñan a elegir objetivo.

## Los cuatro actos (≈30 min)
| Acto | min | Objetivo jugable | Hoguera |
|---|---|---|---|
| 1. Con el viento en contra | 6 | **Llegar al portillo sin que te vean** (si te ven, se pelea, no se pierde) | La aldea de abajo |
| 2. Dentro (en cualquier orden) | 12 | **Tumbar tres estandartes** para que no se reúnan · **robar el libro de la cárcel** del pabellón | El granero |
| 3. El fuego | 6 | **Huir colina arriba** con el incendio detrás hasta el molino | El molino |
| 4. La polea | 6 | **Cargar el contrapeso**, decidir quién baja primero y bajar tú por la cuerda | (la del molino) |

## Decisiones
- `freed_children_first` / `freed_apothecary_first`: quién baja primero. Los dos grupos se salvan; el segundo baja peor.
- `freed_prisoner` / `left_prisoner` (oculta): un desertor del Cuervo en el calabozo del sótano.

## Lo que cambia según Ivo Salas
| | Perdonado | Entregado |
|---|---|---|
| Quién aparece | Nela en el portillo | Gil el Tuerto, su lugarteniente, con los suyos |
| Ayuda / peligro | Deja el portillo abierto y el horario de la ronda (un centinela menos) | **Emboscada** en la subida del acto 3 (REGION_1: «sus hombres te emboscan en el 3») |
| Precio | La aldea no te fía: el fuelle del granero cuesta 60 de oro | La aldea te abre la despensa: tres pociones |

## Rincones ocultos y recompensa
1. Calabozo del sótano (el desertor) y su cofre.
2. Tejado del granero, subiendo por los sacos: cofre raro.
3. Aspa del molino parada: nota de Garrick (tercer nombre, `garrick_name_3`).
Recompensa: materiales t1, insignia, pieza rara y un estandarte para la plaza.

## Actos como datos
```json
[
 {"id": "a1", "steps": [
  {"id": "sabela", "type": "talk", "objective": "a1_village", "who": "sabela", "dialog": "sabela_intro", "again": "sabela_again"},
  {"id": "wind", "type": "collect", "objective": "a1_wind", "items": [{"clue": "sign_banner"}, {"clue": "sign_dogs"}]},
  {"id": "postern", "type": "sneak", "objective": "a1_postern", "dialog": "inside"}]},
 {"id": "a2", "parallel": true, "objective": "a2_choose", "steps": [
  {"id": "banners", "type": "destroy", "objective": "a2_banners", "dialog": "banners_down"},
  {"id": "ledger", "type": "collect", "objective": "a2_ledger", "guard": ["pavilion"], "items": [{"clue": "ledger"}], "dialog": "ledger_read"}]},
 {"id": "a3", "steps": [
  {"id": "flight", "type": "flee", "objective": "a3_flee", "dialog": "fire_starts"},
  {"id": "mill", "type": "reach", "objective": "a3_mill", "dialog": "at_mill"}]},
 {"id": "a4", "steps": [
  {"id": "sacks", "type": "balance", "objective": "a4_sacks", "items": [{}, {}, {}], "dialog": "basket_ready"},
  {"id": "first", "type": "choice", "objective": "a4_first", "choice": "first", "dialog": "who_first",
   "outcomes": {"children": {"deed": "freed_children_first", "tags": ["rescue", "mercy"]}, "apothecary": {"deed": "freed_apothecary_first", "tags": ["rescue"]}}},
  {"id": "leave", "type": "reach", "objective": "a4_exit", "dialog": "exit_open", "complete": true}]}
]
```
Paso suelto (fuera de los actos, en el calabozo):
`{"type": "choice", "choice": "cell", "outcomes": {"free": "freed_prisoner", "leave": "left_prisoner"}, "dialog": "cell_found"}`.

## Al volver a Albor (ya hecho)
El estandarte capturado en la plaza, farol en la puerta de la taberna (abre de noche), y vecinos nuevos: dos críos jugando o el
puesto de Aurel, según quién bajó primero. Frases de Ottis, Pip, Mira, Bram y quien se entere del desertor.

## Hay que fabricar
| Qué | Estado |
|---|---|
| `talk`, `collect`, `guard`, `reach`, hogueras, cofres, notas | **Existe** |
| `choice`, `only`, textos `_spared` / `_delivered` | Igual que en el piso 2 |
| `sneak` (conos de vista y ruido con viento), `destroy` (romper un objeto), `flee` (frente de fuego que avanza), `balance` (llevar sacos hasta que la cesta queda a nivel) | **Nuevo** |
| Viento visible (estandartes, hierba, humo) | **Nuevo** |
| `bandit_shieldman`, `crow_standard`: números en `data/enemies/bandits.json` | **Existe**; falta su aspecto 3D y el bloqueo frontal |
| Fuego en el suelo | Las zonas de efecto **existen**; falta el frente que avanza |
| Objetos: portillo, pabellón, libro, molino, polea y cesta, sacos, calabozo, fuelle | **Nuevo** (modelos) |
