# Bandido espadachín (arena)

El rival `bandit_swordsman`. Su cabeza está en `game/sim/duelist.gd` (modo `ai.duelist`) y todos sus números en
`data/enemies/bandits.json`; la vida y el daño de la arena, en `net/local_server.gd` (`ARENA_FOE_*`: vida ×9, daño ×5,2).

## Conducta

- **Ronda** de lado y alterna tajo, tajo doble, finta y estocada. No repite el mismo tres veces seguidas.
- **Persigue** si llevas 1 s a más de 3 m, o si te escapas: corre en zigzag, corta hacia donde vas y cierra con la
  estocada a la carrera o el salto. Aprieta más mientras disparas. Rodea las columnas o las salta.
- **Se defiende:** paso lateral ante un proyectil (reacciona en 0,25 s y falla a menudo) o guardia de 0,8 s contra básicos.
  Un básico (M1) parado hace el 20 %; una habilidad o un pesado le rompe la guardia y entra entero.
- **Aguanta** los básicos de cerca (×0,5) mientras avisa o pega, y al tercer golpe seguido contesta con un tajo en redondo.
- **Lee el suelo:** sale de meteoro, lluvia y vórtice (0,35 s, a veces falla) y bordea el cepo que ha visto.
- **Furia** una vez, por debajo del 40 % de vida: grito, más rápido y con menos pausas. Aro rojo y brasas a los pies.
- **Abierto, aturdido o arrastrado** no se aparta ni desvía: abrir y rematar siempre funciona.
- Quien falla queda vendido más rato; golpeado o recuperándose sufre un 25 % más.

## Avisos

| Ataque | Aviso | Forma | Cómo se responde |
| --- | --- | --- | --- |
| Tajo / revés encadenado | 0,55 / 0,42 s | cono | salir, bloquear o parry |
| Finta | 0,85 s: amaga a los 0,4 y destella 0,3 s antes | cono | esperar al destello |
| Estocada | 0,65 s | línea | de lado |
| Estocada a la carrera | 0,4 s | línea | de lado |
| Salto | 0,55 s + 0,4 s de vuelo | círculo donde cae | salir del círculo |
| Castigo en redondo | 0,45 s | círculo | alejarse o bloquear |

Fijado el rumbo al avisar, no gira. Ningún golpe avisa menos de 0,4 s y ninguno aturde.

## Medidas (100 semillas por fila, bots con reacción de 0,2 s)

Los bots no ven a tiempo uno de cada seis avisos y se creen la mitad de las fintas. Metas: gana el 75-95 %, en 15-24 s,
perdiendo el 25-65 % de la vida.

| Juego | Gana | Mediana al ganar (p10-p90) | Vida perdida |
| --- | --- | --- | --- |
| Guerrero A | 93 % | 17,2 s (15,5-19,1) | 63 % |
| Guerrero B | 94 % | 19,4 s (18,1-21,2) | 56 % |
| Arquero A | 93 % | 21,5 s (17,4-29,3) | 46 % |
| Arquero B | 93 % | 25,2 s (20,6-31,5) | 58 % |
| Pícaro A | 97 % | 21,7 s (19,6-24,7) | 45 % |
| Pícaro B | 91 % | 21,8 s (20,3-25,2) | 57 % |
| **Mago A** | **51 %** | **35,8 s (23,6-47,0)** | **83 %** |
| Mago B | 96 % | 27,7 s (18,2-39,8) | 48 % |

Mago A está sin maná (menos de 15) el 44 % del tiempo y por debajo de 25 el 76 %; el 64 % de sus dardos salen flojos
por tirarlos retrocediendo. Mago B: 15 %, 28 % y 61 %. Es asunto de la clase; el bandido no se ha suavizado por ella.

Solo clic (40 semillas): guerrero, arquero (quieto y huyendo), mago (quieto y huyendo) y pícaro ganan el 0 %.
Contra un arquero que huye disparando (10 semillas, sin morir) pega un golpe cada 5,0 s.

Kits B: guerrero Contragolpe + Pisotón + Torbellino; arquero Explosiva + Cepo + Lluvia.

## Ver

- Jugadas sueltas: `tools/capture_arena.gd` (`bandido_acercarse`, `bandido_guardia`, `bandido_paso`, `bandido_finta`,
  `bandido_furia`).
- Pelea entera con los bots: `tools/record_bandit.gd` (`-- guerrero|arquero|mago|picaro`, `SEED`, `DRY=1`).

## Los demás bandidos del piso 1

- **Matón** (`bandit_thug`): lento y ancho, maza. Mazazo (0,95 s de aviso, tira y aturde), barrido de 220° y carga con el
  hombro. Recupera 1-1,15 s: se le gana entrando y saliendo.
- **Arquero** (`bandit_archer`): dispara de lejos con una línea de puntería (0,85 s); la andanada marca un abanico. Si te
  acercas a menos de 75 px huye. No pega cuerpo a cuerpo.
- **Capitán del Cuervo** (`crow_captain`, jefe menor): espadachín duelista con tajo encadenado, estocada, finta y salto. A
  media vida llama a dos matones y gana su triple picado (tres saltos seguidos; tras el tercero queda 2 s abierto).
- **Pandilla** (`ai.pack`): como mucho atacan dos a la vez (`max_melee_attackers`), el resto rodea; nunca dos avisos a
  menos de 0,35 s ni un segundo golpe mientras estás aturdido.
- **Números por piso**: `floors.<n>` en los datos (`health` y `damage` multiplican, `speed` sustituye); la arena no cambia.
- **Aspecto**: `client/bandit_look.gd` (`BanditLook.dress`, `telegraph`, `strike`), usado por la arena y disponible para el piso.
- **Comprobar**: `tests/test_enemies.gd`; `tests/sim_enemies.gd -- semillas grupos clases [clic]`; hojas con
  `tools/capture_bandits.tscn`.
