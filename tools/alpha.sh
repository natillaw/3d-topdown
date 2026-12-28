#!/bin/bash
# Empaqueta la alpha para Windows desde la nube.  Uso: tools/alpha.sh CARPETA_DE_SALIDA
# Pide las plantillas de Godot 4.7.2 en ~/.local/share/godot/export_templates/4.7.2.stable (version.txt y windows_*_x86_64.exe).
set -e
cd "$(dirname "$0")/.."
name="Albor-alpha-$(date +%Y%m%d)-$(git rev-parse --short HEAD)"
out=$(realpath -m "$1")/$name
rm -rf "$out"
mkdir -p "$out"
bash tools/godot.sh 240 --headless --path . --import >/dev/null 2>&1
bash tools/godot.sh 240 --headless --path . --export-release Windows "$out/Albor.exe"
# El paquete puede fallar aunque el proyecto vaya bien (archivos sin incluir): se abre cada pantalla con una partida vacía.
check=$(mktemp -d)
for scene in menu creator city floor arena; do
	(cd "$check" && XDG_DATA_HOME="$check/$scene" xvfb-run -a bash "$OLDPWD/tools/godot.sh" 150 --main-pack "$out/Albor.pck" \
		--rendering-method gl_compatibility --quit-after 60 "res://client/$scene.tscn" >"$check/$scene.log" 2>&1 && touch "$check/$scene.ok") || true &
done
wait
if [ "$(ls "$check"/*.ok 2>/dev/null | wc -l)" != 5 ] || grep -HE "SCRIPT ERROR|Parse Error|Failed loading|Can't open" "$check"/*.log; then
	echo "EL PAQUETE TIENE ERRORES (registros en $check)"
	exit 1
fi
echo "Paquete comprobado: cinco pantallas sin errores"
cat > "$out/LEEME.txt" <<'T'
ALBOR (alpha)
Descomprime la carpeta entera y abre Albor.exe. Los dos archivos tienen que ir juntos.
Windows puede avisar de que no conoce el programa: Más información > Ejecutar de todas formas.
T
cd "$(dirname "$out")"
python3 -c "import shutil,sys; shutil.make_archive(sys.argv[1],'zip','.',sys.argv[1])" "$name"
ls -la "$name.zip"
