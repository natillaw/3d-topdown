#!/usr/bin/env bash
# Regenera las animaciones propias del guerrero y sus metadatos. Con "check" solo imprime el diagnóstico.
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/c/Users/natha/AppData/Local/Programs/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe}"
LOG="$(mktemp)"
timeout 110 nice -n 10 "$GODOT" --headless --path . -s res://tools/anim/bake_warrior.gd -- "$@" > "$LOG" 2>&1
grep -E "hoja-cuerpo|BAKE|SCRIPT ERROR|Parse|at: .*res://" "$LOG"
grep -q "BAKE OK" "$LOG"
