#!/usr/bin/env bash
# Regenera cuerpos, armaduras y espadas low poly (los dos géneros).
set -e
cd "$(dirname "$0")/.."
BLENDER="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.2/blender.exe}"
BASE="${BASE:-C:/dev/combat/assets/models/creator/body}"
OUT="$(pwd -W 2>/dev/null || pwd)/assets/models/lowpoly"
run() { "$BLENDER" -b --factory-startup --python tools/blender/make_lowpoly.py -- "$@" | grep -E '^OK|Error|Traceback|line '; }
run "$BASE/Superhero_Male_FullBody.gltf" "$OUT/lowpoly_male.glb"
run "$BASE/Superhero_Male_FullBody.gltf" "$OUT/lowpoly_female.glb" "$BASE/Superhero_Female_FullBody.gltf"
run "$BASE/Superhero_Male_FullBody.gltf" "$OUT/lowpoly_male.glb" --longsword  # solo longsword.glb
