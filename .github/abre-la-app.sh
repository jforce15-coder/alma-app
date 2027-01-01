#!/bin/bash
# Compila Alma como la que va a TestFlight, la abre en un iPhone simulado y mira que siga viva (24-dic-2026: la 1221 se cerraba
# al abrir y ninguna revisión la abría). El hilo principal del iPhone tiene 1 MB de pila y el del simulador 8: se le da PILA,
# menos que al iPhone, para que falle aquí antes de llegar al teléfono.  Uso: bash .github/abre-la-app.sh [PILA en hexadecimal]
set -euo pipefail
PILA="${1:-0xC0000}"
X="$(ls -d /Applications/Xcode_27.2*.app 2>/dev/null | tail -1 || true)"; [ -n "$X" ] || X="$(ls -d /Applications/Xcode_*.app | sort -V | tail -1)"
sudo xcode-select -s "$X"; xcodebuild -version
xcrun metal --version >/dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain
M=sherpa-onnx-kws-zipformer-zh-en-3M-2025-12-20
if [ ! -f Modelos/Calle/tokens.txt ]; then
  mkdir -p Modelos/Calle
  curl -fsSL --retry 3 -o /tmp/kws.tar.bz2 "https://github.com/k2-fsa/sherpa-onnx/releases/download/kws-models/$M.tar.bz2"; tar xjf /tmp/kws.tar.bz2 -C /tmp
  for f in encoder-epoch-13-avg-2-chunk-16-left-64.int8.onnx decoder-epoch-13-avg-2-chunk-16-left-64.onnx joiner-epoch-13-avg-2-chunk-16-left-64.int8.onnx tokens.txt; do cp "/tmp/$M/$f" Modelos/Calle/; done
fi
command -v xcodegen >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install xcodegen >/dev/null
xcodegen generate
# Los permisos de la app (Siri, llavero, Salud) van en el programa, como los pone Xcode al firmar para el simulador. Sin ellos iOS
# la cierra al preguntar por Siri, y eso no le pasa al iPhone.
E="$PWD/build/permisos"; mkdir -p build; cp Alma/Alma.entitlements "$E.xml"
/usr/libexec/PlistBuddy -c 'Add :application-identifier string P873UDT96V.com.spacioam.alma' "$E.xml"
plutil -convert xml1 "$E.xml"; derq query -f xml -i "$E.xml" -o "$E.der" --raw
xcodebuild -project Alma.xcodeproj -scheme Alma -configuration Release -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' ARCHS="$(uname -m)" ONLY_ACTIVE_ARCH=NO \
  -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO DEBUG_INFORMATION_FORMAT=dwarf STRIP_INSTALLED_PRODUCT=NO \
  OTHER_LDFLAGS="\$(inherited) -Wl,-stack_size,$PILA -Wl,-sectcreate,__TEXT,__entitlements,$E.xml -Wl,-sectcreate,__TEXT,__ents_der,$E.der" build > build.log 2>&1 || { grep -E "error:" -A3 build.log | head -60; tail -15 build.log; exit 1; }
APP=build/dd/Build/Products/Release-iphonesimulator/Alma.app; ID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")
mkdir -p capturas
elige() { xcrun simctl list devices available -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print([x['udid'] for k in sorted(d) for x in d[k] if sys.argv[1] in x['name'] and 'Pro' in x['name']][-1])" "$1"; }
saca() {   # aparato, nombre, pantalla, avatar elegido (vacío = primera vez)
  D="$(xcrun simctl get_app_container "$U" "$ID" data)/Library/Application Support/Escaneo"; mkdir -p "$D"; rm -f "$D/estandar"
  [ -z "$4" ] || printf %s "$4" > "$D/estandar"
  P=$(SIMCTL_CHILD_CAPTURA_FIGURA="$PWD/${6:-juguete.almafigura}" SIMCTL_CHILD_CAPTURA_USA="${7:-0}" SIMCTL_CHILD_CAPTURA_TAPA="${8:-0}" SIMCTL_CHILD_CAPTURA_CON="${5:-0}" SIMCTL_CHILD_CAPTURA="$3" xcrun simctl launch --terminate-running-process "$U" "$ID" | awk '{print $2}'); sleep 45
  # Una Mac lenta tarda en dibujar el primer cuadro: si la captura sale lisa (pesa menos de 150 KB), se espera y se repite.
  for v in 1 2 3 4 5; do
    xcrun simctl io "$U" screenshot "capturas/$1-$2.png" >/dev/null 2>&1 || echo "sin captura: $1-$2"
    [ "$(stat -f %z "capturas/$1-$2.png" 2>/dev/null || echo 0)" -lt 150000 ] || break
    echo "$1-$2: lisa, vuelta $v"; sleep 30
  done
  kill -0 "$P" 2>/dev/null && echo "$1-$2: abierta" || echo "$1-$2: se cerró"
  xcrun simctl terminate "$U" "$ID" 2>/dev/null || true; sleep 1
}
python3 .github/juguete.py juguete.almafigura; python3 .github/juguete.py sin-short.almafigura sin
for a in iPad iPhone; do
  if [ "$a" = SE ]; then U=$(xcrun simctl create chico com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation 2>/dev/null) || { echo "sin SE"; continue; }; else U=$(elige "$a"); fi
  xcrun simctl boot "$U" || { echo "$a no prende"; continue; }; xcrun simctl bootstatus "$U" -b >/dev/null
  xcrun simctl status_bar "$U" override --time 9:41 --batteryState charged --batteryLevel 100 || true
  xcrun simctl install "$U" "$APP"
  F=juguete.almafigura
  saca "$a" 0-figura figura mujer 1 $F 1
  if [ "$a" = iPad ]; then
    saca "$a" 1-health escena mujer 1 $F 1
    saca "$a" 2-body escena mujer 1 $F 2
    saca "$a" 3-health-acostado escena-acostado mujer 1 $F 1
    saca "$a" 4-body-acostado escena-acostado mujer 1 $F 2
  else
    saca "$a" 1-health escena mujer 1 $F 1
    saca "$a" 2-body escena mujer 1 $F 2
    saca "$a" 3-tapa salud mujer 1 $F 0 1
    saca "$a" 4-tapa-masdatos masdatos mujer 1 $F 0 1
    saca "$a" 5-tapa-detalle detalle mujer 1 $F 0 1
    saca "$a" 6-cuenta cuenta mujer 1 $F 1
    saca "$a" 7-sin-short figura mujer 1 sin-short.almafigura 0
  fi
  xcrun simctl shutdown "$U" || true
done
ls -la capturas
