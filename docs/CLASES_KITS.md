# Pícaro, mago y arquero: kits base

Diseño del 27 dic 2026 para las tres clases que faltan, sobre el modelo de [CLASES.md](CLASES.md) y
[GUERRERO_KIT.md](GUERRERO_KIT.md). **Todos los números son un punto de partida (propuesta)**: se ajustan probando.
Las evoluciones de nivel 10 vienen después; aquí solo el kit base.

## Qué hace única a cada clase
Cada una responde a una pregunta distinta y tiene **una** regla propia que se ve en pantalla sin leer un número.

| Clase | Pregunta que se hace el jugador | Regla propia | Distancia | Defensa |
|---|---|---|---|---|
| **Guerrero** | ¿Aguanto el golpe o lo devuelvo? | Furia: pegar y parar golpes da para gastar | 1,5 m | Bloqueo y parry |
| **Pícaro** | ¿Cómo llego a su espalda? | **Espalda**: por detrás todo es crítico | 1,2 m, entra y sale | Voltereta que atraviesa |
| **Mago** | ¿Dónde va a estar dentro de un segundo? | **Orbes**: cada hechizo deja uno girando; tres cargan el gran rayo | 5-7 m, elige el sitio | Destello |
| **Arquero** | ¿Disparo ya o espero al momento justo? | **Tensado perfecto**: soltar en el destello del arco | 5-8 m, siempre moviéndose | Salto con disparo |

Las cuatro comparten la regla del combo: algo **abre** al enemigo y la R lo **remata**. Cambia cómo se abre:
el guerrero por choque, el pícaro por posición, el mago por terreno y el arquero por puntería.

## Reglas de equilibrio (para todas)
- **No hay salto** (decidido por el dueño el 27 dic): el juego es isométrico y plano. Se esquiva con la posición y la defensa de cada clase.
- **Presupuesto.** Con guerrero = 100: vida efectiva pícaro 78, arquero 75, mago 70. Daño sostenido contra uno solo:
  pícaro 115 (por delante 90), mago 100, arquero 100 (a menos de 2 m, 75). Matar al espadachín de práctica
  jugando bien: 14-20 s en las cuatro.
- **Machacar un botón** pierde o gana por los pelos contra el espadachín, en las cuatro.
- **Toda ventaja tiene su hueco**: cada habilidad tiene un aviso visible y un castigo si falla. Ninguna combina a la vez
  distancia, área, control y poco riesgo.
- **PvP:** abierto 0,5 s con 6 s de inmunidad; ningún control pasa de 0,6 s; ralentizar como mucho 30 % y 1,5 s, y no se
  renueva hasta 3 s después de acabar. Aparecer junto a alguien deja 0,2 s de margen antes de poder pegar.
- **Ni huir sin fin ni quedar pegado sin fin:** quien dispara se mueve más lento mientras dispara; los de lejos tienen una
  sola salida cada 5-7 s; los de cerca, una entrada cada 7-9 s.
- **Alcance máximo 8 m**: lo que cabe en pantalla. Nada pega desde fuera de la vista.
- Duelos entre clases con bots buenos: cada pareja entre 40 y 60 %. Ventaja suave buscada: pícaro > mago > guerrero >
  arquero > pícaro, nunca más de 60-40.

---

## Pícaro · dos dagas · prefijo `rog_`
**Fantasía:** nunca está donde le pegan. Entra, corta tres veces, y cuando te giras ya no está.
**Ritmo:** el más rápido. Golpes de 0,07-0,09 s de aviso que se dan **sin dejar de andar** (80 %).
**Recurso:** Energía 100, se recupera sola (14/s). Sin energía no hay defensa: gastarla toda es el error que se castiga.
**Regla propia, la Espalda:** pegar desde el arco trasero de 140° es crítico y devuelve 6 de energía. Se ve: un arco fino en el
suelo tras el enemigo cuando el pícaro está cerca, que se enciende al entrar en él.

| Botón | Habilidad | Qué hace |
|---|---|---|
| Clic | **Cuatro colmillos** | Cuatro cortes alternando manos en 0,95 s, 1,5 m; 0,28 cada uno y el cuarto, doble, 0,55 |
| Mantener | **Cruce** | Cargado hasta 0,5 s: atraviesa al enemigo cortando en cruz y **acaba a su espalda**, mirándolo. 1,5-2,4; 20 de energía, 3 s |
| Clic der. | **Voltereta** | 2,6 m hacia donde se mueve, atraviesa cuerpos, intocable 0,2 s; 25 de energía. Esquivar un golpe en el último instante (0,15 s) lo **abre** |
| Q · A | **Paso sombrío** | Aparece detrás del enemigo apuntado (5,5 m) tras un aviso de humo de 0,15 s. No pega: regala la posición. 8 s |
| Q · B | **Daga ancla** | Lanza una daga que se clava en enemigo o suelo (7 m). Q otra vez antes de 2,5 s: vuela hasta ella cortando lo que cruza. 8 s |
| E · A | **Filo envenenado** | Los 4 golpes siguientes ponen una carga de veneno (hasta 4). Con 4 cargas el enemigo queda **abierto**. 12 s |
| E · B | **Bomba de humo** | Nube de 2,2 m durante 2,5 s: dentro no se le puede apuntar. El primer golpe al salir **abre**. 13 s |
| R · A | **Garganta** | Un solo tajo, corto y brutal: 1,5; al abierto +70 %, y otro +30 % por la espalda. Si mata, vuelve al instante. 6 s |
| R · B | **Danza de filos** | Salta entre enemigos cercanos dando 4 cortes (0,45 cada uno, intocable solo en el salto); cada abierto, un salto más (máximo 3). Revienta el veneno. 9 s |

**Combos:** Paso sombrío → colmillos por la espalda → Garganta · Filo envenenado → 4 colmillos → Danza · Cruce → ya está detrás.
**Se le gana:** no dando la espalda a una pared libre, pegando cuando se queda sin energía y con ataques en círculo.
**Animación:** bajo, sobre las puntas, dagas en agarre inverso la izquierda; todo sale de la cadera y no hay pausas en guardia.
**Color:** violeta oscuro y acero frío. Huella: dos cortes finos cruzados y un jirón de humo.

---

## Mago · bastón · prefijo `mag_`
**Fantasía:** manda en el terreno. No te persigue: te hace estar donde él quiere.
**Ritmo:** el más pausado y el más vistoso. Anda al 45 % mientras lanza; sus hechizos se ven venir, y por eso pegan tanto.
**Recurso:** Maná 100, 8/s. Los básicos no gastan.
**Regla propia, los Orbes:** cada habilidad lanzada deja un orbe girando a su alrededor (máximo 3, duran 12 s); el tercer dardo de un
combo que acierta entero, también. Mantener clic los gasta todos en un rayo. Los ve él y los ve el rival: con tres orbes, cuidado.

| Botón | Habilidad | Qué hace |
|---|---|---|
| Clic | **Dardos arcanos** | Tres proyectiles en 1,2 s, 7 m; 0,42, 0,42 y el tercero, mayor y con salpicadura de 0,8 m, 0,65 |
| Mantener | **Rayo de orbes** | Carga 0,7 s y dispara una línea de 7 m: 1,3 más 0,75 por orbe gastado. Con 3, atraviesa y **abre**. 3 s |
| Clic der. | **Destello** | Se teletransporta 5 m hacia donde se mueve; 15 de maná, 5,5 s. Si evita un golpe por poco (0,15 s) deja una copia de hielo que estalla y **abre** a quien la golpeó |
| Q · A | **Nova de escarcha** | A su alrededor, 2,6 m: empuja 1,2 m y ralentiza. A quien estaba a menos de 1,3 m lo congela: **abierto**. 9 s |
| Q · B | **Muro de hielo** | Pared de 3,2 m donde apunta, 2,5 s: corta paso y proyectiles. Quien choca contra ella empujado o corriendo queda **abierto**. 11 s |
| E · A | **Vórtice** | Círculo de 2,2 m a distancia: atrae 1 s y al cerrarse **abre** a quien siga dentro. Se escapa con movilidad o saliendo antes de que cierre. 12 s |
| E · B | **Escudo arcano** | 4 s absorbiendo hasta el 20 % de la vida. Al romperse o acabar estalla empujando y da un orbe por cada tercio absorbido. 13 s |
| R · A | **Meteoro** | Marca en el suelo y cae a los 0,85 s en 2 m: 2,6; al abierto +60 %. Deja brasas 2 s. 9 s |
| R · B | **Cadena de rayos** | Al instante sobre uno (6 m) y salta a otros 3 (0,95 cada uno). Cada abierto que toca, +50 % y dos saltos más. 7 s |

**Combos:** Vórtice → Meteoro que cae justo al cerrarse · tres hechizos → Rayo de tres orbes → Cadena · Muro detrás del enemigo → Nova.
**Se le gana:** entrando justo después del Destello, saliendo de los círculos y castigando la carga del Rayo.
**Animación:** el bastón dirige y el cuerpo acompaña; mano libre muy expresiva, túnica quieta y gestos amplios. Cada hechizo, un gesto que
se reconoce de lejos: clavar el bastón, tirar hacia sí, bajar el brazo del cielo.
**Color:** azul arcano y hielo; el fuego solo en el Meteoro. Huella: escarcha, brasas o runa que se apaga.

---

## Arquero · arco · prefijo `arc_`
**Fantasía:** siempre a un paso de más. Dispara corriendo, y cuando se planta, tiembla el que está delante.
**Ritmo:** dos marchas. Disparo rápido al 75 % de velocidad; tensado al 35 %, con toda la recompensa.
**Recurso:** Concentración, el **pulso** del arquero (rehecho el 27 dic: antes solo subía y nunca se acababa). Empieza llena, 100.
- **Gastan:** cada disparo rápido 10 (el combo entero, 30), tensar 10 y las habilidades lo suyo. Recibir un golpe quita 10.
- **Devuelve:** el Tensado perfecto da 30: se paga solo y sobra. Es la forma de no parar nunca de disparar.
- **Respirar:** tras 0,6 s sin disparar ni tensar vuelve a 25/s; moverse no la frena.
- **Sin pulso (0):** la flecha rápida sale floja, al 15 % del daño, se anda un 35 % más despacio y no hay Tensado perfecto hasta volver a 20. Se nota sin mirar la barra:
  le tiembla el arco, el anillo del cursor sale roto y jadea.
- El ritmo que se busca: ráfaga, respirar corriendo, tensado perfecto. Machacar el clic la vacía en unos 6,6 s.

**Regla propia, el Tensado perfecto:** al mantener clic, el arco destella 0,18 s cuando llega al punto (0,55 s). Soltar ahí es perfecto:
atraviesa, crítico y **abre**. Antes, flojo; después, normal. Un círculo que se cierra sobre el cursor lo enseña.

| Botón | Habilidad | Qué hace |
|---|---|---|
| Clic | **Flechas rápidas** | Tres en 2,06 s (0,65 + 0,65 + 0,76; antes 1,1 s, al dueño le parecían demasiado rápidas), 7 m; 0,6, 0,6 y la tercera, doble, 0,5 × 2. A menos de 2 m, -25 % |
| Mantener | **Tensado** | 0,9 flojo, 1,7 normal, 2,6 perfecto; 8 m; 1,5 s |
| Clic der. | **Salto con disparo** | Voltereta de 2,8 m hacia donde se mueve, intocable 0,15 s; 5,5 s. El siguiente Tensado llega al punto en la mitad de tiempo. Esquivar por poco: llega ya perfecto |
| Q · A | **Flecha gancho** | Se clava en suelo, muro o columna (6,5 m) y tira de él. Sobre un enemigo, tira de los dos hasta la mitad. 8 s |
| Q · B | **Flecha de rebufo** | Dispara al suelo a sus pies: él sale 3 m hacia atrás y los de cerca (1,8 m) 1,5 m hacia el otro lado. Contra un muro quedan **abiertos**. 9 s |
| E · A | **Marca de presa** | 6 s sobre uno: cada flecha que acierta crece un 10 %; la quinta lo **abre** y consume la marca. 25 de concentración, 12 s |
| E · B | **Cepo** | Lo lanza a 5 m, se arma en 0,7 s y dura 12 s (máximo 2). Quien lo pisa queda **abierto**. En PvP se ve un brillo. 10 s |
| R · A | **Flecha perforante** | Línea de 8 m que atraviesa todo: 1,9; al abierto +60 %. El retroceso lo echa 0,8 m atrás. 30 de concentración, 6 s |
| R · B | **Lluvia de flechas** | Zona de 2,2 m durante 1,4 s: 7 impactos de 0,3. Los abiertos atraen flechas: +60 %. 35 de concentración, 9 s |

**Combos:** Tensado perfecto → Perforante · Cepo en la puerta → Lluvia encima · Marca → flechas → salto → Tensado instantáneo.
Abren la marca, el cepo y el perfecto; rematan la Perforante (+60 %) y la Lluvia (+60 %), con un remate que se ve grande:
pausa, sacudida, estallido de oro, esquirlas de flecha y el número dorado o «¡Remate!».
**Se le gana:** pegándose después de su salto, moviéndose de lado (sus flechas viajan) y cortándole la concentración a golpes.
**Al disparar** (y 0,5 s después) sigue mirando a la puntería y anda de lado o hacia atrás.
**Animación:** postura de tiro de perfil, la cuerda de verdad va a la mejilla y el arco se dobla; carcaj a la espalda, saca flecha cada vez.
**Color:** verde bosque con cuero y un acento naranja en la ropa; oro claro en los efectos. Huella: flechas que quedan clavadas 3 s y una estela fina.

---

## Contrato técnico (para que no se pisen)
- **Nombres de clip** con prefijo de clase. Base obligatoria por clase: `idle`, `run`, `walk_side`, `walk_back`, `block` o la defensa,
  `flinch_l`, `flinch_r`, `stagger`, `opened` y `death`, más un clip por golpe y habilidad.
- **Archivos propios de cada clase** (solo los toca su agente): `data/classes/<clase>.json`, `data/skills/<clase>.json`,
  `data/anims/<clase>.json`, `assets/models/anims/<clase>_<sexo>.res`, `tools/anim/<clase>_clips.gd`, `game/sim/kits/<clase>_kit.gd`,
  `client/fx/<clase>_fx.gd`, `tests/test_<clase>.gd`, `docs/kits/<CLASE>.md` y su arma en `assets/models/lowpoly/`.
- **Compartidos:** `player_sim.gd`, `local_server.gd`, `skill_form.gd`, `fighter.gd`, `combat_fx.gd`, `arena.gd`, `hud.gd`, `kit_panel.gd`. La lógica
  de cada clase vive en su `<clase>_kit.gd`; en los compartidos, como mucho una línea que llame a ella. Primero mirar si el motor ya
  lo hace (proyectiles, zonas, destello, sigilo, venenos y escudos ya existen).
- **Selector de clase:** lo hace el agente del pícaro como primer paso; los demás lo reciben al fusionar `main`.
- **Godot siempre con `tools/godot.sh`**, que reparte los turnos.
