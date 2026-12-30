#!/bin/bash
# RAMA DESECHABLE (no se une): compila las pruebas de la imagen de cine en la Mac y dibuja las escenas para afinar la receta.
set -uo pipefail
X="$(ls -d /Applications/Xcode_27.2*.app 2>/dev/null | tail -1 || true)"; [ -n "$X" ] || X="$(ls -d /Applications/Xcode_*.app | sort -V | tail -1)"
sudo xcode-select -s "$X"; xcodebuild -version; sw_vers | tr '\n' ' '; echo
mkdir -p capturas
R="Alma/Health/ImagenCineReglas.swift"; E="Alma/Health/ImagenCineEscena.swift"; F="Alma/Health/FiguraReglas.swift Alma/Health/FiguraEscena.swift"
echo "== reglas"; xcrun swiftc $R Pruebas/ImagenCine/main.swift -o /tmp/ic && /tmp/ic | tail -2
echo "== escena (macOS)"; xcrun swiftc $F $R $E Pruebas/ImagenCineEscena/main.swift -o /tmp/ice && /tmp/ice
echo "== tipos en iOS"; xcrun -sdk iphonesimulator swiftc -typecheck -target "$(uname -m)-apple-ios17.0-simulator" $R $E $F && echo "iOS: compila"
sed -e 's/private(set) var receta/var receta/' -e 's/private func aplica()/func aplica()/' -e 's/private let escena: SCNScene, medida/let escena: SCNScene, medida/' $E > /tmp/EscenaAbierta.swift
echo "== fotos (ya vistas: esta vuelta solo mira los tipos)"; false && xcrun swiftc -O Alma/RocaTokens.swift Alma/RocaPulso.swift Alma/Health/EscaneoReglas.swift $F $R /tmp/EscenaAbierta.swift .github/cine-foto/main.swift -o /tmp/foto && /tmp/foto capturas
ls -la capturas
echo "== tipos de la app entera (solo se enseñan los errores de lo que toca este cambio)"
xcrun -sdk iphonesimulator swiftc -typecheck -target "$(uname -m)-apple-ios17.0-simulator" -import-objc-header Alma/Alma-Bridging-Header.h -I Alma $(find Alma Clubs Moments BodySkills -name '*.swift' | xargs grep -LE '^import (SherpaOnnx|OneSignalFramework|GoogleMaps|SpotifyiOS|onnxruntime)') > /tmp/tipos.log 2>&1
echo "errores en total: $(grep -c ' error: ' /tmp/tipos.log)  ·  de este cambio: $(grep -cE 'Alma/Health/(EscaneoVista|CoachFigura|CoachVista|ImagenCine[A-Za-z]*)\.swift:[0-9]+:[0-9]+: error' /tmp/tipos.log)"
grep -E 'Alma/Health/(EscaneoVista|CoachFigura|CoachVista|ImagenCine[A-Za-z]*)\.swift:[0-9]+:[0-9]+: error' -A4 /tmp/tipos.log | cut -c1-300 | head -80
grep ' error: ' /tmp/tipos.log | sed -E 's/^.*error: //' | sort | uniq -c | sort -rn | head -8
echo "== fin de tipos"
exit 0
