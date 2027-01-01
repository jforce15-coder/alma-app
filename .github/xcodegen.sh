#!/bin/bash
# XcodeGen ya compilado (25-dic-2026, «Compilaciones más rápidas»): «brew install xcodegen» lo compilaba desde cero en la Mac
# Intel de los PR (no hay botella para macOS 26 Intel): 8 minutos de 53 en cada compilación. Aquí se baja el binario
# universal que publica XcodeGen y solo se usa si coincide con su suma de comprobación; si no se puede bajar, vuelve a brew
# (más lento, pero la compilación no se cae). Una sola copia: la usan testflight.yml, jam-studio.yml y find-by-alma.yml.
# Para subir de versión: cambia VERSION y SUMA (shasum -a 256 de xcodegen.zip de esa versión). Hace falta 2.45.1 o más nuevo
# (el ícono de Icon Composer; lo revisa testflight.yml).
#   bash .github/xcodegen.sh   (deja el proyecto generado con «xcodegen generate»; lo que le pases va a XcodeGen: --spec otro.yml)
set -euo pipefail
VERSION=2.49.1
SUMA=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
DESTINO="${RUNNER_TEMP:-/tmp}/xcodegen-$VERSION"
ZIP="$DESTINO.zip"

if [ ! -x "$DESTINO/xcodegen/bin/xcodegen" ]; then
  rm -rf "$DESTINO" "$ZIP"
  if curl -fsSL --retry 3 -o "$ZIP" "https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip" \
     && echo "$SUMA  $ZIP" | shasum -a 256 -c - ; then
    mkdir -p "$DESTINO" && unzip -q "$ZIP" -d "$DESTINO"
  else
    echo "::warning file=.github/xcodegen.sh::No pude bajar XcodeGen $VERSION o su suma no coincide: uso brew (tarda unos 8 minutos más)."
    brew install xcodegen
    XG="$(command -v xcodegen)"
  fi
fi
XG="${XG:-$DESTINO/xcodegen/bin/xcodegen}"
"$XG" --version
"$XG" generate "$@"
