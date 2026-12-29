#!/usr/bin/env bash
# Crea la actualización automática: juego.zip (contenido) + update.json (manifiesto firmado).
#   tools/pack_update.sh <binario godot> <proyecto> <carpeta salida> <clave privada PEM> <url base de descarga>
# La versión sale de project.godot: config/version, config/build y config/min_shell
# (min_shell = build del APK mínimo; súbelo cuando cambien motor, permisos, icono o ajustes del proyecto).
set -euo pipefail
GODOT=$1 PROJ=$2 OUT=$3 KEY=$4 BASE=$5
get() { sed -n "s/^config\/$1=\"\{0,1\}\([^\"]*\)\"\{0,1\}\$/\1/p" "$PROJ/project.godot"; }
BUILD=$(get build) VERSION=$(get version) SHELL_MIN=$(get min_shell)
CODE=$(sed -n 's/^version\/code=//p' "$PROJ/export_presets.cfg"); NAME=$(sed -n 's/^version\/name="\(.*\)"/\1/p' "$PROJ/export_presets.cfg")
[ "$BUILD" = "$CODE" ] && [ "$VERSION" = "$NAME" ] || { echo "ERROR: project.godot ($VERSION/$BUILD) y export_presets.cfg ($NAME/$CODE) no coinciden"; exit 1; }
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd); rm -f "$OUT/juego.zip" "$OUT/update.json"
"$GODOT" --headless --path "$PROJ" --export-pack Android "$OUT/juego.zip" > "$OUT/pack.log" 2>&1 || true
[ -s "$OUT/juego.zip" ] || { tail -20 "$OUT/pack.log"; exit 1; }
SHA=$(sha256sum "$OUT/juego.zip" | cut -d' ' -f1); SIZE=$(stat -c %s "$OUT/juego.zip")
printf '{"build":%s,"version":"%s","shell":%s,"url":"%s/juego.zip","sha256":"%s","size":%s}' "$BUILD" "$VERSION" "$SHELL_MIN" "$BASE" "$SHA" "$SIZE" > "$OUT/payload"
SIG=$(openssl dgst -sha256 -sign "$KEY" "$OUT/payload" | base64 -w0)
python3 - "$OUT" "$SIG" <<'PY'
import json, sys
o, sig = sys.argv[1:]
json.dump({"payload": open(o + "/payload").read(), "sig": sig}, open(o + "/update.json", "w"))
PY
rm -f "$OUT/payload" "$OUT/pack.log"
echo "Actualización $VERSION ($BUILD): $SIZE bytes, sha256 $SHA, APK mínimo $SHELL_MIN"
