#!/usr/bin/env bash
# Regenera las animaciones propias del guerrero y sus metadatos. Con "check" solo imprime el diagnóstico.
cd "$(dirname "$0")/.."
LOG="$(mktemp)"
bash tools/godot.sh 60 --headless --path . -s res://tools/anim/bake_warrior.gd -- "$@" > "$LOG" 2>&1
grep -E "hoja-cuerpo|BAKE|SCRIPT ERROR|Parse|at: .*res://" "$LOG"
grep -q "BAKE OK" "$LOG"
