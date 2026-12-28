# Alpha jugable

**Pedido del dueño (28 dic):** algo jugable hoy, en uno o dos reinicios de uso. Terminar lo pendiente y hacerlo bien. **No se añade nada nuevo.**

## Lo que tiene que poder hacer una persona, sin ayuda y sin errores
1. Abrir el juego, crear personaje (cuatro clases) y entrar en Albor.
2. Entender adónde ir: la Torre. Los talleres están cerrados y los vecinos dicen por qué.
3. Subir al piso 1 y completar sus cuatro actos: rastro, artesanos y cargamento, puente, capitán y decisión. Unos 25-35 minutos.
4. Morir sin frustrarse, volver a la hoguera, cerrar el juego y seguir donde estaba.
5. Subir al nivel 2, elegir un talento que se note y ponerse mejor equipo.
6. Volver a Albor: los maestros abren, la gente comenta lo que hizo, fabrica una pieza de su clase y compra pociones.
7. Volver al piso 1 a por más materiales, o ir a la arena.

## Ritmo
**Decidido (28 dic):** el combate va **algo más lento**; se retira lo de "rápido como el video". Un solo mando, `combat.pace` en
`data/rules.json`, ralentiza todo el reloj del combate por igual: andar, golpes, enemigos, recargas y proyectiles. Así el equilibrio medido no
cambia y hay más tiempo para leer los avisos. Valor inicial 0,85. Se puede probar otro desde el menú de Esc.

## Fuera de la alpha
Pisos 2 en adelante (solo su guion), evoluciones, orbes, clases ocultas, más jugadores en la torre.

## Orden si falta tiempo
Primero que se pueda completar; luego que no tenga errores; luego que se vea bien.

## Estado (28 dic, tarde)
- En `main`: piso 1 completo, ritmo a 0,85, ropa con forma propia, economía, capitán ajustado.
- Fallo conocido: los bots de arquero y mago no vencen a Ivo en el piso (`tests/test_floor.gd -- archer` y `-- mage`). Se arregla en `piso1` y `mago`.
- Faltan: talentos de los niveles 2 y 4, gorros de inicio, limo y araña, y la partida entera de prueba (`habitantes`).
- Empaquetar: `bash tools/alpha.sh CARPETA`.
