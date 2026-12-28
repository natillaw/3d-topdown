#!/bin/bash
# Godot por turnos: como mucho DOS procesos a la vez (cuatro en la nube) entre todas las copias de trabajo, en baja prioridad.
# (El PC del dueño llegó a 97 °C.)  Uso: tools/godot.sh SEGUNDOS argumentos-de-godot...
# SEGUNDOS es el límite del proceso; la espera del turno no cuenta. Sale con el código de Godot, 124 si se pasa.
# Fuera del PC del dueño (la nube) usa el Godot de Linux que instala tools/nube.sh, o el de la variable GODOT.
GODOT=${GODOT:-/c/Users/natha/AppData/Local/Programs/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe}
LOCKS=/c/Users/natha/AppData/Local/Temp/pixelcombat-godot
if [ ! -x "$GODOT" ]; then
	GODOT=$HOME/.local/bin/godot
	LOCKS=/tmp/pixelcombat-godot
	slots="1 2 3 4"
fi
slots=${slots:-1 2}
limit=$1
shift
mkdir -p "$LOCKS"
while :; do
	for slot in $slots; do
		dir=$LOCKS/$slot
		# Un turno de hace más de 5 minutos es de un proceso que murió sin soltarlo.
		[ -n "$(find "$dir" -maxdepth 0 -mmin +5 2>/dev/null)" ] && rmdir "$dir" 2>/dev/null
		if mkdir "$dir" 2>/dev/null; then
			trap 'rmdir "$dir" 2>/dev/null' EXIT
			timeout "$((limit < 240 ? limit : 240))" nice -n 10 "$GODOT" "$@"
			code=$?
			sleep 2
			exit $code
		fi
	done
	sleep 2
done
