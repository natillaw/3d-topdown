# Ideas y opciones: la torre, el pueblo y el multijugador

1 ene 2027. Todo es **propuesta** hasta que lo apruebes. Donde dice ★ está lo que yo elegiría.

## Decidido por el dueño (1 ene 2027)
Esto manda sobre las propuestas de más abajo.

- **NPC:** con mucha vida, al estilo Overgeared. Lo que haces y decides en la torre tiene valor y provoca eventos encadenados, hasta cambios grandes (quién gobierna, por ejemplo).
  *(Propuesta)* 8 NPC profundos y 3 cadenas largas en los pisos 1-10; cada cadena guarda la decisión y avanza por etapas al cumplirse condiciones.
- **Pisos:** híbridos. Trozos a mano unidos distinto para cada jugador; muros y jefes a mano.
- **Duración:** unos 30 min por piso: 20 si deduces qué hacer y tomas el buen camino, 40 si exploras todo o no sabes cómo cumplir.
- **Misiones:** 4-6 posibles por piso, sin anunciar, fija hasta completarla. Muchos tipos, con objetivos concretos, secundarias y secretas; no solo matar.
  *(Propuesta)* Armarlas por piezas: llegada, 2-3 objetivos de una biblioteca, giro y final. Escribir cada una entera serían unas 500 aventuras.
- **Jefes:** en los pisos 10, 20, 30, etc. Pisos 5, 15, 25, etc.: pico de dificultad con una misión difícil; el minijefe no es obligatorio.
- **Oficios:** los hacen los NPC, no el jugador. Así cambiar de clase (p. ej. a una rara que no use tela) no deja inútil lo subido.
- **Crafteo:** avanza con el juego cerrado, como en Clash of Clans. Cambiar la hora del PC no debe adelantarlo.
- **Coop:** hasta 3.
- **Arenas:** 1v1 y 2v2, cada una con su leaderboard.
- **Conexión:** la versión final es siempre online. Se desarrolla primero offline, con el código preparado para el cambio.

### Cómo cumplirlo (propuesta)
- **Reloj:** el tiempo lo da un servidor, no el PC. Se guarda cuándo empezó cada encargo; sin conexión no se cobra hasta volver a verificar la hora.
  Con la partida guardada en el PC se puede editar el archivo: para que sea seguro de verdad (y para el ranking), los encargos y el inventario van en el servidor.
- **Oficios de NPC:** traes materiales y pagas; el maestro mejora con su afinidad, su taller y tus encargos. Los eventos pueden cerrarle el taller o traer un maestro mejor.
- **Arenas:** servidor dedicado (si hospeda un jugador, puede hacer trampa), equipo y nivel normalizados, puntuación tipo Elo o Glicko, temporadas.
  Con pocos jugadores habrá colas largas: empezar con duelos por invitación.

## 0. Lo que ya tienes (y choca o encaja)
| Pides | En el repo | Nota |
|---|---|---|
| 100 pisos, cada uno más difícil | TORRE.md ya lo fija | Encaja |
| Misiones al azar, distintas por jugador | `mission_gen.gd` sortea por semilla y visita; no vi que el juego 3D lo llame | Hay base, falta conectarla |
| 3 ramas por clase | CLASES.md: 3 evoluciones por clase | Ya decidido |
| Árbol gigante | Diseño: ~45 nodos por clase | Cambia |
| Profesiones | OFICIOS.md: un oficio por clase | Se puede ampliar |
| Pisos | TORRE.md/REGION_1.md: a mano, historia fija | Choca con "no saber la misión" (ver 2) |
| NPC vivos | 26 habitantes con memoria ya en main | Ya lo tienes |

## 1. ¿Mundo vivo como Overgeared?
★ **Sí, pero no lo hagas más grande todavía.** Con el pueblo como único hub, los NPC son lo que hace que volver valga la pena. Ya hay sistema.
- 8 habitantes profundos (maestros, tabernero, niño, guardia, rival); el resto, ligeros.
- Cada uno: un deseo, memoria de 2-3 actos tuyos, un encargo secreto.
- No crecer hasta que 5 pisos sean divertidos: cada NPC profundo es mucho texto.
- En multijugador, la opinión es personal de cada jugador; el pueblo solo comparte eventos.

## 2. Diseñar 100 pisos
| Opción | A favor | En contra |
|---|---|---|
| A. 100 a mano | Calidad e historia | Enorme para una persona; se aprende con guías |
| B. 100 procedurales | Rejugable, barato por piso | Todos se sienten iguales |
| ★ C. Híbrido | Historia y sorpresa | Hay que hacer bien las piezas |

**C:** cada región de 10 pisos tiene 20-30 **trozos** de mapa hechos a mano (campamento, puente, cueva, ruina). La semilla del jugador los une.
Los pisos X5 y X0 (muro y jefe) son a mano. La región 1 puede quedarse a mano para enseñar y sortear solo las misiones.

## 3. Misiones al azar sin perder la emoción
- `semilla = jugador + piso`. Cada piso tiene una **bolsa** de 4-6 misiones principales; te toca una y **no cambia** hasta completarla (si cambiara en cada entrada, se saldría y entraría hasta que saliera la fácil).
- Al entrar no se anuncia el objetivo: se descubre (un herido, una huella, un cuerno).
- 1-2 secundarias por piso, más 1 secreta rara sin marcador.
- El hilo de la historia es fijo; cambia **cómo** lo consigues. Ejemplo piso 1: rescatar a los artesanos infiltrándote, escoltándolos, negociando su rescate o defendiendo la caravana.
- Regla: no repetir la familia de misión del piso anterior, y solo sortear lo que el mapa permite cumplir (ya lo hace `mission_gen`).
- Las guías podrán explicar cada misión, pero no cuál te toca.

Familias: limpiar, cazar, escoltar, rescatar, defender, investigar, robar sin ser visto, puzle, supervivencia, duelo, dilema moral, regla rara (sin luz, sin curas).

## 4. Dificultad en 100 pisos
- Sube por enemigos más listos, combinaciones y reglas nuevas; los números acompañan.
- Nivel máximo por tramos (30 tras la región 3, y subiendo). Con 30 fijo no alcanza para 100.
- Muro en X5 que pide equipo; jefe en X0.
- Muerte: pierdes parte de los materiales, no el equipo ni el piso ganado.

## 5. Clases, ramas, árbol y ocultas
- 4 bases → al nivel 10, 3 ramas (ya están nombradas en CLASES.md) → maestría de rama hacia el piso 30.
- Árbol gigante en 3 capas: tronco común de la clase + una rama grande por evolución + "llaves" que cambian reglas. Objetivo final ~120-150 nodos por clase; ★ lanzar con 45 y crecer por región. Más nodos = más que equilibrar en PvP.
- Reinicio de talentos con coste.
- **Ocultas:** se desbloquean por conducta, no por nivel. Ej.: terminar 5 pisos sin curarte (penitente), perdonar a todos los jefes (juramentado), no ser visto (espectro), ganarte a un NPC hostil. Solo dan pistas los NPC. Deben ser distintas, no más fuertes. Para multijugador, condiciones variadas por semilla.

## 6. El pueblo: en qué pasa el tiempo
1. Oficio de tu clase (minijuego corto + tiempo de espera).
2. Cocina y alquimia para todos: buffs para el próximo piso.
3. Construir y mejorar edificios.
4. Entrenar: muñeco, coliseo, retos con tiempo.
5. Encargos, afinidad con NPC, rumores que dan pistas del piso.
6. Huerto, pesca o minas (pocos; elige uno al principio).
7. Códice, trofeos, decorar tu casa.
8. Tablero de clasificación y plaza para ver a otros.

**Construcción (tipo la base de Pick Me Up, sin gacha):** edificios en parcelas fijas, niveles 1-5, materiales de la torre + plano de jefe.
Forja, cocina, enfermería, campo de entrenamiento, almacén, biblioteca (pistas), muralla, santuario (reinicio de talentos).
NPC rescatados en la torre se vuelven trabajadores: esa es tu "recompensa de gacha" sin azar de pago.

**Tiempos:** colas de minutos a pocas horas, que avanzan también sin jugar, con tope. ★ Nunca bloquear la torre por un temporizador.

## 7. Leaderboard
- Orden: piso más alto; desempate, quién llegó antes. Tabla aparte para hardcore (una vida) y por clase.
- Temporadas, y un reto semanal con **la misma semilla para todos** (la comparación justa).
- Trampas: si el PC del jugador manda el resultado, se falsifica. Tu servidor ya es autoritativo y la simulación determinista: se puede subir semilla + entradas y **repetir la partida en un servidor** para validar los récords altos. Guarda ese formato desde ahora.

| Herramienta | Sirve para | Coste |
|---|---|---|
| Nakama (Apache 2.0, cliente Godot 4) | cuentas, tablas, emparejamiento, chat | gratis el software; pagas el servidor |
| GodotSteam | tablas, salas y relay de Steam | publicar en Steam (cuota por juego, US$100; confírmala) |
| Talo | tablas y guardado, más simple | autoalojable |

★ Steam (salas y relay) para coop; Nakama o un backend propio pequeño para el ranking validado.
Fuentes: github.com/heroiclabs/nakama-godot · github.com/GodotSteam/GodotSteam · github.com/TaloDev/godot

## 8. Multijugador
Orden: ranking → coop 2-4 → coliseo 1v1 → invasiones o visitas (quizá nunca).
- Coop: en el piso manda la semilla del anfitrión; el invitado recibe botín, pero el piso solo le cuenta si ya llegó ahí.
- La vida enemiga y las mecánicas escalan con jugadores.
- PvP: nivel y equipo normalizados (ya está en `rules.json`).
- Falta predicción en el cliente; hoy el retraso se nota. Probar con lag cada sistema nuevo.
- MMO abierto: no. Pueblo compartido pequeño, como mucho.

## 9. Preparar el código para online (reglas al programar)
- Ya ayuda: el cliente y el servidor están separados (`local_server.gd`) y `GameClock` admite la hora del servidor (`set_server_offset`).
- Inventario, oro, crafteo y progreso solo los cambia el servidor, mediante órdenes (como `inventory_api.gd`).
- El guardado pasa por una sola puerta (`ProgressStore`), para cambiar el archivo por una base de datos sin tocar el juego.
- Cada encargo guarda cuándo empezó según `GameClock.now()`, nunca un contador que lleve el cliente.
- Guardar la semilla y las entradas de cada partida de piso, para validar récords.
