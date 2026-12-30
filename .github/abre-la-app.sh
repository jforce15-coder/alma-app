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
echo "== fotos"; xcrun swiftc -O Alma/RocaTokens.swift Alma/RocaPulso.swift Alma/Health/EscaneoReglas.swift $F $R /tmp/EscenaAbierta.swift .github/cine-foto/main.swift -o /tmp/foto && /tmp/foto capturas
ls -la capturas
exit 0
