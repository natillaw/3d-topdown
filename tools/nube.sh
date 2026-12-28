#!/bin/bash
# Prepara una máquina Linux (sesión en la nube): instala Godot 4.7.2 e importa el proyecto. Uso: bash tools/nube.sh
set -e
cd "$(dirname "$0")/.."
bin=$HOME/.local/bin
mkdir -p "$bin"
if [ ! -x "$bin/godot" ]; then
	name=Godot_v4.7.2-stable_linux.x86_64
	tmp=$(mktemp -d)
	curl -fL -o "$tmp/godot.zip" "https://github.com/godotengine/godot/releases/download/4.7.2-stable/$name.zip"
	python3 -m zipfile -e "$tmp/godot.zip" "$tmp"
	install -m 755 "$tmp/$name" "$bin/godot"
fi
bash tools/godot.sh 240 --headless --path . --import
echo "Listo. Pruebas: bash tools/godot.sh 60 --headless --path . -s res://tests/test_arena.gd"
