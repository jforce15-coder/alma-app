#!/bin/bash
# Baja las piezas de afuera en su versión fija, las adapta y compila Alma Control SIN firmar. Lo usan igual el robot
# (.github/workflows/alma-control.yml) y una Mac propia. No usa secretos, no firma y no sube nada.
#   bash AlmaControl/Herramientas/compilar.sh             piezas + proyecto + app para iPhone sin firmar (.ipa)
#   bash AlmaControl/Herramientas/compilar.sh --proyecto  piezas + proyecto, para abrirlo en Xcode y firmarlo ahí
set -euo pipefail
cd "$(dirname "$0")/.."
PIEZAS_URL=https://github.com/JuanQuenga/skydive-ios.git
PIEZAS_VERSION=10456012c84261a648005dc594c07bde4c5a5370   # v0.30.0. El commit dice también qué versión de DeviceHub e idevice.
P=.piezas/skydive-ios

[ "$(uname -s)" = Darwin ] || { echo "Hace falta una Mac con Xcode 27." >&2; exit 1; }
for h in git python3 rustup cargo rg xcodebuild; do
  command -v "$h" >/dev/null || { echo "Falta $h en esta Mac (está en INSTALAR.md, paso 1)." >&2; exit 1; }
done
XC="$(xcodebuild -version)"
grep -qE '^Xcode 27(\.|$)' <<<"$XC" || { echo "Hace falta Xcode 27; aquí hay: $XC" >&2; exit 1; }

# La señal lleva la versión y nuestros cambios: si algo cambió, las piezas se hacen de nuevo.
SENAL="$(cat MandoApps.swift Herramientas/adaptar-piezas.py | shasum -a 256 | cut -d' ' -f1)-$PIEZAS_VERSION"
if [ "$(cat .piezas/lista 2>/dev/null || true)" != "$SENAL" ]; then
  rm -rf .piezas && mkdir -p .piezas
  git clone -q --filter=blob:none --no-checkout "$PIEZAS_URL" "$P"
  git -C "$P" checkout -q --detach "$PIEZAS_VERSION"
  [ "$(git -C "$P" rev-parse HEAD)" = "$PIEZAS_VERSION" ] || { echo "Las piezas no son la versión fijada." >&2; exit 1; }
  python3 -I Herramientas/adaptar-piezas.py "$P"
  export RUSTUP_TOOLCHAIN=1.95.0
  rustup toolchain install "$RUSTUP_TOOLCHAIN" --profile minimal
  rustup target add --toolchain "$RUSTUP_TOOLCHAIN" aarch64-apple-ios aarch64-apple-ios-sim
  (cd "$P" && python3 Scripts/bootstrap.py && bash Scripts/build-glide-pairing.sh)
  echo "$SENAL" > .piezas/lista
fi

bash ../.github/xcodegen.sh
[ "${1:-}" != --proyecto ] || { echo "Listo: abre AlmaControl/AlmaControl.xcodeproj en Xcode."; exit 0; }

xcodebuild -project AlmaControl.xcodeproj -scheme AlmaControl -configuration Release -skipMacroValidation \
  -destination 'generic/platform=iOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build
python3 -I Herramientas/empacar.py build/dd/Build/Products/Release-iphoneos/AlmaControl.app build/AlmaControl.ipa
