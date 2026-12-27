# Inventario, equipo, botín y guardado: notas para retomarlo

En pausa desde el 27 dic hasta que el combate del guerrero convenza. Es solo análisis: no hay código escrito.
Releer antes `player_sim.gd`, `combat_world.gd` y `local_server.gd`, que habrán cambiado con el pulido del combate.

## Trampas encontradas
- `CharacterSave.save_character` reescribe todo el archivo: el creador borraría el progreso. Tiene que fusionar.
- Si la arena crea el archivo, `CharacterSave.exists()` da verdadero y «Jugar» se salta el creador. Debe mirar si hay aspecto guardado.
- `PlayerSim.can_change_gear` responde «busy» los primeros 4 s de una arena nueva (`last_combat_tick = 0`).
- `_activate_class` e `is_valid_item` pueden fallar con tipos mal guardados.
- `ItemGen.roll_item` con filtro de clase falla si una ranura no tiene objetos de esa clase: hacen falta guantes sin clase.
- `loot.gold_per_xp` vale 0: las muertes no dan oro.
- `test_creator` escribe en la partida real (la restaura después). Mejor ejecutar las pruebas con `APPDATA` en una carpeta temporal.

## Diseño previsto
- **Ranuras:** añadir `hands`; `feet` se muestra como `boots`. Anillo, espalda y mano izquierda siguen en las reglas.
- **Equilibrio:** petos -2 de armadura, piernas -1, guantes sobre 3.
- **Objetos:** las armaduras llevan `"model": "knight"` y tinte opcional. `starter_sword` sin stats: no cae, no se vende ni se tira, solo la recibe un personaje nuevo.
- **Práctica:** nivel real para stats y experiencia, y nivel mínimo 10 solo para desbloquear habilidades.
- **Guardado:** un `character.json` con aspecto, `save_version` y `state`. Escritura con `.tmp` y `.bak`; un archivo dañado se aparta, no se borra. Se guarda en el tick en que algo cambia y al salir.
- **Opcional:** el cliente conecta un `ProgressStore`; sin él no se guarda nada (duelos y pruebas).
- **Órdenes:** `input["command"]` = `equip`, `unequip`, `discard`, `sort`, `pickup`. Respuesta: `{"t": "inventory_result", "ok", "command", "reason"}`. `inventory` solo va en el estado cuando cambia su revisión, con diferencias frente a lo equipado.
- **Botín:** objeto, material u oro; se recoge al pasar cerca. Bandido nuevo a los 4 s, en `enemies[0]`.
