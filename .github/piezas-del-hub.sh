#!/usr/bin/env bash
# Piezas del Hub (PiezasTokens, RocaTokens): la compilación las genera sola desde el main del Hub.
# 22-dic-2026: un cambio de ds/tokens/piezas.json o ds/tokens/roca.json del Hub trababa todas las compilaciones de la app
# hasta copiarlo a mano. Ahora se generan al compilar (en un PR y al unir, así lo que sube a TestFlight es lo que se probó).
# La copia del repo queda de respaldo: si el Hub no responde o la forma de las piezas cambió, se compila con ella y avisa.
# Nunca tumba la compilación. En local: bash .github/piezas-del-hub.sh (sin HUB_LECTURA usa el raw público).
set -euo pipefail

RAW=https://raw.githubusercontent.com/jforce15-coder/Hub-Spacioam/main
HUB="${PIEZAS_HUB_RAW:-$RAW}"   # PIEZAS_HUB_RAW solo para probar (p. ej. file://…); la llave nunca va a otro lado
DEST=/tmp/piezas-hub
RESPALDO=/tmp/piezas-respaldo
SWIFT=(Alma/Piezas/PiezasTokens.swift Alma/RocaTokens.swift)

cd "$(git rev-parse --show-toplevel)"
mkdir -p "$DEST/ds/tokens" "$DEST/tools" "$RESPALDO"

# Hub privado (Juan, 3-dic-2026): con la llave HUB_LECTURA si está; si no, raw público y, al final, hub.spacioam.com.
# La llave nunca se imprime (curl -s, sin set -x).
bajar() {   # $1 = ruta dentro del Hub
  if [ -n "${HUB_LECTURA:-}" ] && [ "$HUB" = "$RAW" ] && curl -sfL -H "Authorization: Bearer $HUB_LECTURA" "$RAW/$1" -o "$DEST/$1"; then return 0; fi
  curl -sfL "$HUB/$1" -o "$DEST/$1" || curl -sfL "https://hub.spacioam.com/$1" -o "$DEST/$1"
}

for r in ds/tokens/piezas.json ds/tokens/roca.json tools/piezas-generar.js tools/roca-generar.js; do
  if ! bajar "$r"; then
    echo "::warning::No pude leer las piezas del Hub: la app compila con su copia del repo."
    exit 0
  fi
done

restaurar() { cp "$RESPALDO/PiezasTokens.swift" Alma/Piezas/PiezasTokens.swift; cp "$RESPALDO/RocaTokens.swift" Alma/RocaTokens.swift; }
cp Alma/Piezas/PiezasTokens.swift "$RESPALDO/PiezasTokens.swift"
cp Alma/RocaTokens.swift "$RESPALDO/RocaTokens.swift"

if ! node "$DEST/tools/piezas-generar.js" --swift Alma/Piezas/PiezasTokens.swift \
   || ! node "$DEST/tools/roca-generar.js" --swift Alma/RocaTokens.swift; then
  restaurar
  echo "::warning::No pude generar las piezas del Hub: la app compila con su copia del repo."
  exit 0
fi

# Que encajen con la app: si el Hub cambió su forma (un campo que la app usa), se vuelve a la copia del repo.
if command -v xcrun >/dev/null 2>&1; then
  if ! xcrun swiftc -typecheck Alma/Piezas/PiezasTokens.swift Alma/Piezas/PiezasReglas.swift Alma/SesionesReglas.swift Alma/RocaTokens.swift; then
    restaurar
    echo "::warning::Las piezas nuevas del Hub no encajan con la app (cambió su forma): compilo con la copia del repo; hay que ponerla al día a mano."
    exit 0
  fi
fi

if git diff --quiet -- "${SWIFT[@]}"; then
  echo "✓ piezas del Hub al día"
else
  echo "::notice::La app tomó las piezas nuevas del Hub al compilar. Para dejar la copia del repo al día: bash .github/piezas-del-hub.sh y súbela en tu PR."
  git diff --stat -- "${SWIFT[@]}"
fi
