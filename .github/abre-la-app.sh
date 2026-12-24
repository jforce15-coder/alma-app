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
U=$(xcrun simctl list devices available -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print([x['udid'] for k in sorted(d) for x in d[k] if 'iPhone' in x['name'] and 'Pro' in x['name']][-1])")
xcrun simctl boot "$U"; xcrun simctl bootstatus "$U" -b >/dev/null
APP=build/dd/Build/Products/Release-iphonesimulator/Alma.app
xcrun simctl install "$U" "$APP"; ID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")
mal=0
for i in 1 2 3; do
  P=$(xcrun simctl launch "$U" "$ID" | awk '{print $2}'); sleep 20
  if kill -0 "$P" 2>/dev/null; then echo "Vuelta $i (pila $PILA): abierta"; else echo "Vuelta $i (pila $PILA): se cerró"; mal=1; fi
  if [ "$i" = 1 ]; then xcrun simctl io "$U" screenshot abre.png >/dev/null 2>&1 || true; fi
  xcrun simctl terminate "$U" "$ID" 2>/dev/null || true; sleep 1
done
[ "$mal" = 0 ] && { echo "OK: Alma abre y sigue abierta."; exit 0; }
sleep 8
f=$(ls -t ~/Library/Logs/DiagnosticReports/Alma*.ips 2>/dev/null | head -1 || true)
[ -z "$f" ] || python3 - "$f" <<'P'
import json, sys
d = json.loads(open(sys.argv[1]).read().split("\n", 1)[1]); im = d.get("usedImages", [])
print(d.get("exception"), d.get("asi"), d.get("exceptionReason"))
for th in d.get("threads", []):
    if th.get("triggered"):
        for x in th["frames"][:60]: print(" ", im[x["imageIndex"]].get("name"), x.get("symbol"), x.get("sourceFile", ""), x.get("sourceLine", ""))
P
echo "::error::Alma se cierra al abrir. Si arriba dice EXC_BAD_ACCESS y se repiten vistas de SwiftUI, el tipo de una pantalla creció de más: pártela y que cada parte devuelva AnyView (ver body en Alma/ContentView.swift)."
exit 1
