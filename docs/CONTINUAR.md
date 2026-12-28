# Continuar aquí (27 dic 2026)

Repositorio: `natillaw/3d-topdown` (público).

Para la sesión que siga este trabajo, en la nube o en el PC. Lee también `CLAUDE.md`, `docs/ROADMAP.md`, `docs/CLASES_KITS.md`,
`docs/MOVIMIENTO.md` y `docs/ESTILO.md`.

## Cómo trabaja el dueño
- Habla español: responderle siempre en español, corto y claro. Quiere que se le avise al terminar cada cosa, con clip o imagen.
- El hilo principal orquesta (Opus): escribe buenos encargos para subagentes Sonnet, revisa, une a `main`, prueba y enseña.
  El guerrero y las animaciones los lleva un subagente Opus.
- Su PC llegó a 97 °C y lo usa para jugar: el trabajo pesado va en la nube.

## Preparar la nube
`bash tools/nube.sh` instala Godot para Linux e importa el proyecto (probado el 28 dic: las 9 pruebas pasan). Después, todo con
`bash tools/godot.sh SEGUNDOS ...`. Para capturas hace falta pantalla virtual, por ejemplo
`xvfb-run bash tools/godot.sh 60 --rendering-method gl_compatibility ...`; sin GPU los FPS no sirven como medida y el aspecto puede variar.
Pruebas: mage, archer, kit, arena, pvp, flow, city, creator, warrior_anims. Tras unir ramas, `--import` primero.

## Lo que pidió en su última prueba (27 dic)
1. HECHO en `main`: mantener clic carga de una vez, sin golpe previo (`_read_input`, `_show_raise` en `player_sim.gd`; toque < 0,18 s = básico).
   Si el pesado está enfriándose o falta recurso, mantener da básicos. Falta verlo en pantalla. El pícaro lo hereda al unir `main`.
2. HECHO en `main`: destello de 3,8 a 5 m. Flechas rápidas de 1,08 a 2,06 s el combo, con más daño por flecha (0,6 / 0,6 / 0,5 x 2).
3. PENDIENTE, el **vórtice**: el personaje atrapado se ve "muy, muy feo", se desliza en guardia como una estatua. Darle una pose propia de
   arrastrado (cuerpo inclinado contra el tirón, pies que patinan, brazos buscando equilibrio, giro leve hacia el centro) y una
   entrada y salida suaves. Que sirva también para el gancho y otros tirones, en los dos sexos.
4. PENDIENTE: pulir mucho andar, atacar y moverse en TODAS las clases, y las transiciones entre ellos.
5. PENDIENTE: pulir los combos de todas. El del mago (Vórtice y luego Meteoro) le gustó mucho: es el ejemplo a seguir.
6. PENDIENTE: que tirar habilidades compense siempre más que solo básicos, en todas las clases. Medir qué parte del daño sale de los
   básicos jugando bien (objetivo: menos del 40 %) y que machacar solo el clic pierda contra el bandido. El arquero era "muy OP".

## Ramas a medias (sin revisar ni probar; se cortaron por el límite de uso)
| Rama | Qué es | Qué falta |
|---|---|---|
| `worktree-agent-aed06db6d3053e882` | Pícaro, última clase por llegar | Unir `main`, acabar equilibrio, revisar en imagen, unir a `main` |
| `worktree-agent-a8665b078d8da7254` | Pulido del mago: meteoro, dardos desde la mano, rayo, orbes, muñecas | Terminar, capturas, medir equilibrio con bots que rodeen columnas |
| `worktree-agent-acf3e6879a5e63b09` | Arquero: Concentración que se gasta, efectos | Terminar la unión con `main`, cepo y lluvia más legibles |
| `worktree-agent-abda308ea5a0f3ea5` | Arquero: animaciones nuevas de todo el cuerpo | Terminar, unir antes que la rama anterior |
| `worktree-agent-aeda77197152888b2` | Interfaz pintada, en pausa | Más adelante |

Al unir las dos del arquero habrá choques en la cadencia. **Mandan los tiempos de `main`** (0,65 / 0,65 / 0,76 entre flechas; las ramas traen
0,55 / 0,55 / 0,75), pero con los clips nuevos y el contacto que ellos traigan. Coste de Concentración: 10 por disparo.
El resto de ramas `worktree-agent-*` ya están unidas a `main`.

## Después
Duelos entre las cuatro clases (40-60 % por pareja), bandido que sepa acercarse a los que atacan de lejos y no sea tan fácil, arena con el nivel de la ciudad,
evoluciones de nivel 10 (guerrero: Berserker sin bloqueo y solo con parry, Muro, Caballero), interfaz pintada y sonido; luego inventario,
forja, enemigos y piso 1. No hay salto en el juego; Espacio queda reservado.
