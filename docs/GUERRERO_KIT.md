# Guerrero: kit base y evoluciones en números

Desarrolla [CLASES.md](CLASES.md). El kit base ya se juega (Practicar y Duelo). **El equilibrio es provisional**: sale de bots, falta gente jugando.
Sin tocar: combate rápido, golpes sin cancelar, skillshots, sin barra de postura, aturdir en PvP ≤ 0,6 s, curarse solo peleando.
Tiempos en segundos (aviso / golpe / recuperación), distancias en metros (1 m = 40 px), daño en × del ataque.

## La regla del combo: abrir y rematar
- **Abierto:** el enemigo cae sobre una rodilla, colgado de su arma y con la cabeza gacha (clip `opened`), con un aro roto a los pies.
  No puede actuar. Dura **0,9 en PvE y 0,5 en PvP**. Después no se le puede volver a abrir en 4 s (6 s en PvP).
- **Abren:** Carga, Pisotón, la respuesta del Contraataque, el parry y el pesado a carga completa.
- **Rematan:** Estocada y Torbellino. El primer remate que acierta gasta el estado: destello, número dorado y su premio.
- Los demás golpes hacen daño normal a un abierto y no gastan el estado.
- Jefes: no se arrodillan. Quedan abiertos 0,9 s solo para el premio, con el mismo aro.

## Kit base
| Habilidad | Tiempos | Alcance | Coste / espera | Daño | Qué hace al enemigo |
|---|---|---|---|---|---|
| **Básico 1** revés ascendente | 0,10 / 0,05 / 0,19 | 2,05 · 110° | +8 Furia | 0,5 | Respingo |
| **Básico 2** tajo descendente | 0,10 / 0,05 / 0,20 | 2,05 · 110° | +8 Furia | 0,5 | Respingo al otro lado |
| **Básico 3** remate vertical | 0,14 / 0,05 / 0,23 | 2,2 · 70° | +8 Furia | 0,8 | Empuja 0,6 m y tambalea 0,3 |
| **Pesado** (mantener clic) | 0,34 a 1,14 / 0,06 / 0,36 | 2,0 a 2,5 · 80° | 20 Furia / 3 | 2,6 a 4,9 | Empuja 1 m; a carga completa **abre** |
| **Bloqueo / parry** (clic derecho) | parry en los primeros 0,18 | frente 160° | parar gasta 0,8 de Furia por punto de daño / 0,35 | — | El parry **abre** y da 20 de Furia |
| **Q · Carga** | 0,14 / corre hasta 0,55 / 0,30 | 4,2 en línea | gratis / 9 | 0,9 | Choca con el primero, se para a 0,95 m y lo **abre** (empujón de 0,25 m) |
| **Q · Contraataque** | 0,08 / postura 0,6 / 0,35 | frente 160°; corta 2,4 | 20 Furia / 10 | 1,9 | Anula el golpe; la respuesta **abre** |
| **E · Grito de guerra** | 0,20 / 0,06 / 0,30 | 3,0 alrededor | gratis / 14 | 0 | +30 Furia y +20 % de daño 6 s; empuja 0,5 m |
| **E · Pisotón** | 0,26 / 0,06 / 0,24 | 2,2 alrededor | 20 Furia / 9 | 1,45 | **Abre** a todos los de alrededor |
| **R · Estocada** | 0,13 / 0,07 / 0,26 | 3,1 en línea, 0,65 de ancho | 15 Furia / 6 | 1,6 | A un abierto: **+60 %** y la espera baja a la mitad |
| **R · Torbellino** | 0,16 / 3 vueltas de 0,34 / 0,36 | 2,0 alrededor | 25 Furia / 9 | 1,3 por vuelta | Cada abierto que toca: **+1 vuelta** (máximo 3) |

El combo completo dura 1,11 s. Durante el Torbellino se anda al 60 %; en el resto de habilidades el avance lo pone la animación.

Se empieza cada pelea con 30 de Furia, para poder rematar la primera apertura.

**Espada larga y distancia.** El guerrero base lleva `longsword.glb` a dos manos. Un golpe deja de avanzar a 1,45 m del rival, así que
se pelea a la distancia de la hoja y no cuerpo con cuerpo.

**Enlaces.** Un golpe nunca se corta antes del contacto. Después, pasado el 35 % de la recuperación (`recovery_cut` en `data/rules.json`):
- Andar suelta las piernas a velocidad plena. En el combo básico, siempre; en los golpes fuertes, solo si han dado.
- El bloqueo o una habilidad entran ya, solo si el golpe ha dado. Fallar un golpe fuerte se paga entero.
- El siguiente tajo del combo guarda su ritmo de siempre.

**Medido con bots** (`tests/sim_combat.gd`, provisional):
- Contra el espadachín: jugar bien gana 60 de 60 (17 s, 44 % de vida perdida); aporrear el clic gana 19 de 60 y acaba casi muerto.
- Dos guerreros iguales, cambiando de sitio: el primero de la lista gana el 57 % de 120. Antes ganaba siempre.
- Cambiar una variante frente a Carga + Grito + Estocada: Contraataque 43 % (140 duelos), Pisotón 63 % (30), Torbellino 45 % (29);
  Pisotón + Torbellino 47 % y Contraataque + Pisotón + Torbellino 52 % (140 cada uno, antes del último ajuste de daño).
  El Pisotón va algo fuerte: si jugando se confirma, bajarle primero el daño.

**Combos previstos**
1. *Duelo:* Carga → Estocada. Corto y seguro; gasta las dos esperas.
2. *Grupo:* Carga al centro → Pisotón (o Grito) → Torbellino largo.
3. *Paciente:* parry o Contraataque → Pesado, que el enemigo arrodillado no puede evitar, y Estocada para salir.
4. *Sin habilidades:* básico 1-2-3; el empujón del 3 deja la distancia justa del Pesado.

**Cómo se le gana:** la Carga va recta y si falla deja 0,30 s vendido; del Pisotón se sale andando; el Contraataque se espera (no pegar 0,6 s)
o se rodea por detrás; la Estocada es estrecha: un paso de lado basta; el Torbellino no pega a distancia; el Pesado cargado se ve a la legua.

## Rastro y color
Meta: estelas anchas y brillantes que duran 3 a 5 fotogramas, impactos con peso y **siempre una huella**, sin tapar nunca a los personajes.
La estela sigue el recorrido real de la hoja. Total del combo en dorado encima de los golpes, en blanco y más pequeños.
Rojo de suelo queda reservado para avisos enemigos.

| | Color | Huella propia |
|---|---|---|
| Base | Acero y oro pálido | Surco corto en el suelo y polvo |
| **Berserker** | Carmesí | Tajos abiertos que gotean: quedan en el enemigo mientras sangra |
| **Muro** | Bronce y piedra | Suelo agrietado y losas levantadas 2 s |
| **Caballero** | Blanco azulado | Línea de luz fina, recta, que marca por dónde pasó la hoja |

## Evoluciones: qué cambia en cada botón (nivel 10)
| | **Berserker** · dos espadas | **Muro** · escudo | **Caballero** · esgrima |
|---|---|---|---|
| Idea | Cuanta menos vida, más pega. Sangrar al rival le cura | Quien le pega lo paga | Un golpe bueno vale más que tres |
| Básico | Alterna manos y sigue hasta fallar: cada vuelta acelera un 5 % (máx. 20 %) | 1 es golpe de escudo, 3 clava el escudo y tapa el frente 0,4 s | 3 es una estocada; con la **punta** (último 0,5 m) crítico seguro |
| Pesado | Cargar cuesta vida en vez de Furia | Se carga con el escudo arriba: bloquea mientras tanto | Sin mantener: si es el primer golpe a ese rival, pega como cargado |
| Defensa | Sin bloqueo: cruza las espadas, solo para parry | Bloqueo completo; aguantar llena el escudo y el siguiente Pisotón lo suelta | El parry devuelve la punta y marca el hueco 1 s |
| Carga | Salta y cae con las dos espadas; hace sangrar a todos donde cae | Con el escudo por delante, arrastra a los que pilla y abre contra una pared | Paso relámpago que **atraviesa** y acaba a la espalda |
| Contraataque | Recibe el golpe (la mitad) y devuelve cuatro tajos | Para también proyectiles y los devuelve | Si acierta el momento justo, no gasta espera |
| Grito | Se quita un 10 % de vida y gana robo de vida 6 s | Provoca: los enemigos le atacan a él y los aliados reciben menos | Desafía a uno solo: +40 % contra ese, nada contra el resto |
| Pisotón | Dos pisotones seguidos; el segundo solo si el primero acertó | Clava el escudo: deja un muro que corta el paso 2 s (en PvP 1 s) | Línea al frente en vez de círculo; abre a más distancia |
| Estocada | Doble, una por mano; al abierto le arranca el sangrado de golpe y cura | Por encima del escudo, bloqueando; al abierto lo clava en el sitio | Más larga (4 m) y atraviesa; remata a un abierto con menos del 25 % |
| Torbellino | Se mueve a toda velocidad y no para mientras siga cortando abiertos | Escudo fuera: gira lento, empuja y rechaza proyectiles | Un solo giro perfecto: todo el daño en una vuelta |

El sangrado es la única curación nueva del Berserker y exige pegar. En PvP nadie muere por el «remate»: hace +50 % en vez de ejecutar.

## Metadatos de animación (`data/anims/warrior.json`)
Lo genera `tools/build_warrior_anims.sh` desde `tools/anim/warrior_clips.gd`; no se edita a mano. Por clip:
`length`, `loop`, `contact` [inicio, fin], `chain` (desde cuándo puede empezar lo siguiente; hasta ahí no se cancela), `upper` (vale encima de
las piernas de andar), `travel` [[s, m]] (avance que las reglas deben aplicar para que los pies no patinen), `speed` (m/s de la carrera),
`stop` (distancia a la que se frena) y `reach` (m hasta la punta en el contacto). Las reglas leen de aquí aviso y recuperación:
aviso = `contact[0]`, recuperación = `chain` − `contact[1]`.
`grip` (número o [[s, 0-1]]) dice cuánto agarra la mano izquierda; `Fighter` la pega al mango después de cada mezcla.
Clips de andar: `run`, `step_f/b/l/r`, `push` (arranque y media vuelta) y `brake`. `basic_1_run` es solo dibujo: el mismo tajo entrando a la
carrera. Otra clase los sustituye con su prefijo; el arma sale de `Fighter.WEAPONS` y el segundo agarre, de `Fighter.GRIPS`.
`tools/fluidez.tscn` mide saltos, patinaje de pies y distancia de la mano al mango.

## Por decidir (dueño)
1. ¿El bono del Grito es para el grupo o solo para uno mismo? Mientras tanto, solo uno mismo.

## Decidido por el dueño
- **El Berserker no bloquea: solo tiene parry** (fase 2B). La clase base conserva bloqueo y parry; la defensa del clic derecho es un dato
  que cada evolución puede sustituir.
