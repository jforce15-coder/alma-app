#!/bin/bash
# Baja las piezas de afuera en su versión fija, las adapta y compila Alma con «Alma usa tu iPhone» dentro, SIN firmar. Lo usan
# igual el robot (.github/workflows/alma-control.yml) y una Mac propia. No usa secretos, no firma y no sube nada.
#   bash AlmaControl/Herramientas/compilar.sh              piezas + proyecto + Alma para iPhone sin firmar + revisión del binario
#   bash AlmaControl/Herramientas/compilar.sh --proyecto   piezas + proyecto (Alma.xcodeproj con project-mando.yml)
#   bash AlmaControl/Herramientas/compilar.sh --simulador  lo mismo para el simulador (arm64)
#   bash AlmaControl/Herramientas/compilar.sh --archivo <número> [versión]   el archivo sin firmar de la versión especial (build/Alma.xcarchive)
#   bash AlmaControl/Herramientas/compilar.sh --rust       solo el Rust ya adaptado, sin compilar (también en Linux)
set -euo pipefail
cd "$(dirname "$0")/../.."
MODO="${1:-}"
PIEZAS_URL=https://github.com/JuanQuenga/skydive-ios.git
PIEZAS_VERSION=10456012c84261a648005dc594c07bde4c5a5370   # v0.30.0. El commit dice también qué versión de DeviceHub e idevice.
C=AlmaControl; P=$C/.piezas/skydive-ios

[ "$MODO" = --rust ] || [ "$(uname -s)" = Darwin ] || { echo "Hace falta una Mac con Xcode 27." >&2; exit 1; }
for h in git python3 rsync patch $([ "$MODO" = --rust ] || echo rustup cargo rg xcodebuild); do
  command -v "$h" >/dev/null || { echo "Falta $h en esta máquina." >&2; exit 1; }
done
if [ "$MODO" != --rust ]; then
  XC="$(xcodebuild -version)"
  grep -qE '^Xcode 27(\.|$)' <<<"$XC" || { echo "Hace falta Xcode 27; aquí hay: $XC" >&2; exit 1; }
fi

# La señal lleva la versión y nuestros cambios: si algo cambió, las piezas se hacen de nuevo.
SENAL="$(cat $C/MandoApps.swift $C/Herramientas/{adaptar-piezas.py,preparar-rust.py,alma_preparar.rs} | shasum -a 256 | cut -d' ' -f1)-$PIEZAS_VERSION"
if [ "$(cat $C/.piezas/lista 2>/dev/null || true)" != "$SENAL" ]; then
  rm -rf $C/.piezas && mkdir -p $C/.piezas
  git clone -q --filter=blob:none --no-checkout "$PIEZAS_URL" "$P"
  git -C "$P" checkout -q --detach "$PIEZAS_VERSION"
  [ "$(git -C "$P" rev-parse HEAD)" = "$PIEZAS_VERSION" ] || { echo "Las piezas no son la versión fijada." >&2; exit 1; }
  # De aquí sale, en versiones fijas, lo que prepara el iPhone (preparar-rust.py).
  git clone -q --filter=blob:none --no-checkout https://github.com/jkcoxson/idevice.git $C/.piezas/idevice
  export ALMA_IDEVICE="$PWD/$C/.piezas/idevice" ALMA_PREPARAR_RUST="$PWD/$C/Herramientas/preparar-rust.py"
  python3 -I $C/Herramientas/adaptar-piezas.py "$P"
  if [ "$MODO" = --rust ]; then
    export ALMA_SOLO_RUST=1
  else
    export RUSTUP_TOOLCHAIN=1.95.0
    rustup toolchain install "$RUSTUP_TOOLCHAIN" --profile minimal
    rustup target add --toolchain "$RUSTUP_TOOLCHAIN" aarch64-apple-ios aarch64-apple-ios-sim
  fi
  (cd "$P" && python3 Scripts/bootstrap.py && bash Scripts/build-glide-pairing.sh)
  [ "$MODO" != --rust ] || exit 0
  python3 -I $C/Herramientas/adaptar-piezas.py "$P" --despues
  echo "$SENAL" > $C/.piezas/lista
fi

# El modelo del Modo calle va en toda Alma: el mismo y con las mismas sumas que en testflight.yml.
if [ ! -f Modelos/Calle/tokens.txt ]; then
  M=sherpa-onnx-kws-zipformer-zh-en-3M-2025-12-20; T="$(mktemp -d)"; mkdir -p "$T/listo"
  curl -fsSL --retry 3 -o "$T/kws.tar.bz2" "https://github.com/k2-fsa/sherpa-onnx/releases/download/kws-models/$M.tar.bz2"
  tar xjf "$T/kws.tar.bz2" -C "$T"
  sed -n "/<<'SUMAS'/,/^ *SUMAS$/p" .github/workflows/testflight.yml | sed '1d;$d' | while read -r SUMA N; do
    echo "$SUMA  $T/$M/$N" | shasum -a 256 -c - && cp "$T/$M/$N" "$T/listo/"
  done
  test -f "$T/listo/tokens.txt" && mkdir -p Modelos && rm -rf Modelos/Calle && mv "$T/listo" Modelos/Calle
fi
bash .github/xcodegen.sh --spec project-mando.yml
[ "$MODO" != --proyecto ] || { echo "Listo: Alma.xcodeproj lleva «Alma usa tu iPhone»."; exit 0; }
xcrun metal --version >/dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain
mkdir -p build
if [ "$MODO" = --simulador ]; then
  # Los permisos van en el programa, como en .github/abre-la-app.sh: sin ellos iOS cierra Alma al preguntar por Siri.
  E="$PWD/build/permisos"; cp Alma/Alma.entitlements "$E.xml"
  /usr/libexec/PlistBuddy -c 'Add :application-identifier string P873UDT96V.com.spacioam.alma' "$E.xml"
  plutil -convert xml1 "$E.xml"; derq query -f xml -i "$E.xml" -o "$E.der" --raw
  # Sin -sdk: con él, Xcode compila para el simulador los complementos de Swift que tienen que correr en la Mac.
  xcodebuild -project Alma.xcodeproj -scheme Alma -configuration Release -destination 'generic/platform=iOS Simulator' \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=NO -skipMacroValidation -IDEPackageEnablePrebuilts=NO -derivedDataPath build/mando-sim CODE_SIGNING_ALLOWED=NO DEBUG_INFORMATION_FORMAT=dwarf \
    "ALMA_PERMISOS_SIM=-Wl,-sectcreate,__TEXT,__entitlements,$E.xml -Wl,-sectcreate,__TEXT,__ents_der,$E.der" build
  exit 0
fi
if [ "$MODO" = --archivo ]; then
  [[ "${2:-}" =~ ^[0-9]+\.[0-9]+$ ]] || { echo "Falta el número de la versión." >&2; exit 1; }
  xcodebuild -project Alma.xcodeproj -scheme Alma -configuration Release -destination 'generic/platform=iOS' -archivePath build/Alma.xcarchive \
    -skipMacroValidation -derivedDataPath build/mando CODE_SIGNING_ALLOWED=NO CURRENT_PROJECT_VERSION="$2" MARKETING_VERSION="${3:-$2}" archive
  python3 -I $C/Herramientas/revisar-binario.py build/Alma.xcarchive/Products/Applications/Alma.app
  exit 0
fi
xcodebuild -project Alma.xcodeproj -scheme Alma -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -skipMacroValidation -derivedDataPath build/mando CODE_SIGNING_ALLOWED=NO DEBUG_INFORMATION_FORMAT=dwarf build
python3 -I $C/Herramientas/revisar-binario.py build/mando/Build/Products/Release-iphoneos/Alma.app
