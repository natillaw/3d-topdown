# Movimiento y combate fluido

Decidido el 27 dic 2026: el guerrero base usa una **espada larga a dos manos**, y el movimiento se pule antes de
hacer las evoluciones. Todo lo que pasa de moverse a atacar y al revés debe sentirse continuo.

## Espada larga
- `assets/models/lowpoly/longsword.glb`, unos 1,35 m en total. El origen es la mano derecha, igual que en `sword.glb`.
- La izquierda agarra cerca del pomo (canal `two` y `along` de `tools/anim/pose_solver.gd`).
- La mano izquierda **no se despega nunca** del mango, salvo en gestos que la sueltan a propósito. Las mezclas entre
  clips la separan, así que se corrige con IK al final de `Fighter._compose()`, con entrada y salida suaves.
- Más peso que la espada corta: anticipación clara, el cuerpo tira de la hoja y la hoja llega tarde. El ritmo
  general lo marca `combat.pace` ([ALPHA.md](ALPHA.md)): el peso sale del cuerpo y de la pausa del golpe, no de alargar las esperas.
- Alcance algo mayor; el servidor y la animación usan el mismo número.
- Las evoluciones cambian de arma: Berserker dos espadas, Muro escudo, Caballero esgrima.

## Locomoción
- Arranque: el cuerpo se inclina hacia donde va y el primer paso empuja (0,12-0,18 s).
- Frenada: un paso de freno con el peso atrás, según la velocidad que traía (0,15-0,25 s).
- Giro de más de 120° corriendo: planta un pie y pivota. Girar parado mueve los pies, no patina.
- Trote propio a dos manos: hoja apoyada atrás o baja, hombros que contragiran. Andar de lado y hacia atrás con sus pasos.
- La inclinación sale de la aceleración, suavizada. Los pies no patinan: el ritmo del paso sigue a la velocidad real.
- Nada de esto retrasa la respuesta: el personaje se mueve en el mismo cuadro en que se pulsa. Solo cambia la pose.

## De moverse a atacar
- El ataque hereda la inercia: si venía corriendo, el primer golpe entra con un paso largo y el pie que toca.
- El siguiente golpe sale de la pose en que quedó el anterior, sin pasar por la guardia.
- Botón guardado (unos 0,15 s): pulsar un poco antes nunca se pierde.
- Tras el contacto, la recuperación se corta con moverse, defender o una habilidad, y las piernas salen primero.
- Mezclas por inercia (conservan la velocidad de cada hueso) en lugar de fundidos fijos de 0,05 s.

## Vida en los PNJ
- Reposos distintos y desfasados; mirar al héroe cuando pasa cerca; gestos del oficio (martillar, barrer, beber).
- Paseantes con arranque, parada y giro andando; de vez en cuando se paran a charlar.
- Solo para los que se ven.

## Cómo se comprueba
Hojas de cuadros seguidos y un clip: parado → correr → golpe → combo → correr → frenar → girar → bloquear → golpe.
Medir la distancia de la mano izquierda al mango (menos de 2 cm), el patinaje de los pies apoyados y el salto máximo
de giro por hueso entre dos cuadros en cada enlace.
