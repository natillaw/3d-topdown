# Guerrero: habilidades, subclases y talentos

Aprobado por el dueño el 27 dic 2026. Lo marcado como **(propuesta)** todavía no lo ha decidido.
Es el modelo para las demás clases. No se programa hasta que el combate base (tarea 1b) convenza.

## Un trabajo por capa
| Capa | Su único trabajo |
|---|---|
| Habilidades | Qué botones tienes |
| Subclase | Transforma esas mismas habilidades; nunca las quita ni las sustituye |
| Talentos | Cómo juegas |
| Objetos | El poder y lo raro, al estilo Overgeared; un arma legendaria podrá cambiar una habilidad |

Si algo nuevo no encaja en una sola capa, no entra. No hay versiones elegibles por habilidad.

## Habilidades
Combo (clic izquierdo) más cinco: golpe pesado, tres elegidas y la definitiva (Descenso).
Las tres se eligen **con total libertad** entre nueve. El papel es solo una etiqueta de ayuda.

| Papel | Habilidades | id |
|---|---|---|
| Entrar | Carga · Estocada · Hacha arrojadiza | `charge`, `piercing_thrust`, `throwing_axe` |
| Controlar | Onda · Pisotón · Contraataque | `shockwave`, `ground_stomp`, `iron_counter` |
| Rematar | Torbellino · Remate · Grito de guerra | `whirlwind`, `execute`, `war_cry` |

Fuera: Tajo (`cleaving_strike`), Demoler (`crushing_blow`), Desgarro (`rend`) y Aliento (`second_wind`).

- **Curación:** ligada a pelear (robo de vida, curarse tras un parry). Ningún botón que cure por sí solo.
- **Aturdir:** en PvP, Carga baja de 2 s a unos 0,6 s. Referencia: el combo completo dura 1,1 s.

## Subclases
Se eligen una vez, a nivel 10 y tras vencer a Garrick. Transforman las nueve habilidades y la definitiva.

| Subclase | Idea | Ejemplo con Carga |
|---|---|---|
| Berserker | Dos armas, sangrado y robo de vida | Hace sangrar |
| Protector | Escudos, paradas y control | Da un escudo |
| Caballero | Lanza, primer golpe fuerte y ejecución | Atraviesa a los enemigos |

Los datos heredados (`data/skills/subclasses.json`) sustituyen tres habilidades: hay que rehacerlos como transformaciones.

## Talentos
- Grafo estilo Path of Exile de unos **45 nodos**, en vez de los 295 heredados. Casi todos con un efecto que se vea al pelear.
- Tres ramas: Furia (arriesgar vida para pegar más), Baluarte (bloquear, parry y castigar) y Honor (abrir fuerte y rematar).
- No hay puntos para todo. Se reinician pagando oro.
- Ejemplo: tras un parry, el siguiente golpe pesado sale cargado al máximo.

## Niveles
Máximo **30** al principio, no 100, con algo nuevo casi cada nivel. Después, el poder viene del equipo.

## Primera versión jugable
Las 9 habilidades, **una** subclase y unos 15 talentos. Se juega y solo se amplía si engancha.
- **(propuesta)** Empezar por Berserker: es la que más se nota en un combate rápido.
