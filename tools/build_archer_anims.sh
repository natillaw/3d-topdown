#!/usr/bin/env bash
# Regenera las animaciones del arquero y sus metadatos. Con "-- check" solo imprime el diagnóstico.
cd "$(dirname "$0")/.."
LOG="$(mktemp)"
tools/godot.sh 110 --headless --path . -s res://tools/anim/bake_archer.gd -- "$@" > "$LOG" 2>&1
grep -E "hoja-cuerpo|BAKE|SCRIPT ERROR|Parse|at: .*res://|arc_" "$LOG"
grep -q "BAKE OK" "$LOG"
