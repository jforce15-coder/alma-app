set -euo pipefail
X="$(ls -d /Applications/Xcode_27.2*.app 2>/dev/null | tail -1 || true)"; [ -n "$X" ] || X="$(ls -d /Applications/Xcode_*.app | sort -V | tail -1)"
sudo xcode-select -s "$X"; xcodebuild -version
python3 - <<'P'
import re,glob
v=open('Alma/TarjetaTelefonoVista.swift',encoding='utf8').read()
def pieza(s,ini):
    i=s.index(ini); n=0; j=s.index('{',i)
    for k in range(j,len(s)):
        n+= (s[k]=='{')-(s[k]=='}')
        if n==0: return s[i:k+1]
out='import SwiftUI\n'+pieza(v,'struct TarjetaColores')+'\n'+pieza(v,'struct TarjetaBoton: View')+'\n'
w=open('Alma/Wearables.swift',encoding='utf8').read()
out+=pieza(w,'enum Tipo')+'\n'
for f in glob.glob('Alma/*.swift'):
    s=open(f,encoding='utf8').read()
    m=re.search(r'(?m)^extension Color \{',s)
    if m and 'init(hex' in pieza(s,'extension Color {'):
        out+=pieza(s,'extension Color {')+'\n'; break
open('captura/Piezas.swift','w',encoding='utf8').write(out)
P
A=Captura.app; mkdir -p $A; cp Alma/Recursos/Fuentes/CormorantGaramond.ttf Alma/Recursos/Fuentes/Montserrat.ttf $A/
cat > $A/Info.plist <<'I'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.prueba.captura</string><key>CFBundleExecutable</key><string>Captura</string><key>CFBundleName</key><string>Captura</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>1</string>
<key>UILaunchScreen</key><dict/><key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array><key>LSRequiresIPhoneOS</key><true/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
<key>UIAppFonts</key><array><string>CormorantGaramond.ttf</string><string>Montserrat.ttf</string></array></dict></plist>
I
xcrun -sdk iphonesimulator swiftc -parse-as-library -target "$(uname -m)-apple-ios18.0-simulator" captura/App.swift captura/Piezas.swift Alma/TarjetaLlenarVista.swift Alma/TarjetaTelefonoReglas.swift Alma/TarjetaReglas.swift Alma/TarjetaCampos.swift Alma/SesionesReglas.swift -o $A/Captura
codesign -s - --force $A
mkdir -p fotos
for q in "iPhone.*Pro" "iPad.*"; do
  U=$(xcrun simctl list devices available -j | Q="$q" python3 -c "import json,sys,os,re;d=json.load(sys.stdin)['devices'];print([x['udid'] for k in sorted(d) for x in d[k] if re.match(os.environ['Q'],x['name'])][-1])")
  n=$(echo "$q" | cut -c1-4 | tr -d '.'); xcrun simctl boot "$U"; xcrun simctl bootstatus "$U" -b >/dev/null; xcrun simctl install "$U" $A
  for t in light dark; do for c in corto largo; do
    xcrun simctl ui "$U" appearance $t; xcrun simctl launch --terminate-running-process "$U" com.prueba.captura $c; sleep 8; xcrun simctl io "$U" screenshot "fotos/$n-$t-$c.png"
  done; done
  xcrun simctl shutdown "$U"
done
