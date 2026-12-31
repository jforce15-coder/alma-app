#!/bin/bash
# Firma la Alma especial ya compilada (build/Alma.xcarchive) y deja el .ipa en build/especial. Aquí no se sube nada a Apple.
#   version-especial.sh desarrollo   para el iPhone registrado, por el enlace privado
#   version-especial.sh testflight   para TestFlight, solo grupos internos (ni App Store ni probadores de afuera)
# CAMINO=no la firma SIN MandoTunel, solo para preguntarle a Apple si la recibiría (paso «validar»). Firmar con el permiso
# Network Extensions lo PRENDE solo en la cuenta de Apple (-allowProvisioningUpdates): por eso antes se revisa que ya esté.
# Si a esta máquina le falta un certificado, Xcode crea uno nuevo; nunca revoca ni borra los que hay.
# El registro es público: lo que dice Xcode va a un archivo y solo se muestran sus errores, sin identificadores.
set -euo pipefail
COMO="${1:-}"; CAMINO="${CAMINO:-si}"
case "$COMO" in desarrollo|testflight) ;; *) echo "Falta decir cómo: desarrollo o testflight."; exit 1 ;; esac
[ "$CAMINO" = no ] || python3 -I .github/version-especial.py permisos --exige
unset ASC_KEY_P8
A=build/Alma.xcarchive/Products/Applications/Alma.app
plista() { /usr/libexec/PlistBuddy -c "$2" "$1"; }

rm -rf "$A/AppClips"   # el App Clip de la Sala no hace falta en la prueba
if [ "$CAMINO" = no ]; then rm -rf "$A/PlugIns/MandoTunel.appex"; else test -d "$A/PlugIns/MandoTunel.appex"; fi
test -d "$A/Frameworks/AlmaMando.framework"
[ -z "${GMAPS:-}" ] || plista "$A/Info.plist" "Set :GoogleMapsKey $GMAPS" 2>/dev/null || plista "$A/Info.plist" "Add :GoogleMapsKey string $GMAPS"

bash .github/quitar-frameworks-estaticos.sh "$A"
# Apple exige que cada marco diga el mismo iOS mínimo con que se compiló (ITMS-90208), igual que en testflight.yml.
for f in "$A"/Frameworks/*.framework; do
  B="$f/$(plista "$f/Info.plist" 'Print :CFBundleExecutable')"
  M="$(otool -l "$B" | awk '/LC_BUILD_VERSION/{b=1} /LC_VERSION_MIN_IPHONEOS/{v=1} b && $1=="minos" && m==""{m=$2} v && $1=="version" && m==""{m=$2} END{print m}')"
  [ -z "$M" ] || plista "$f/Info.plist" "Set :MinimumOSVersion $M" 2>/dev/null || plista "$f/Info.plist" "Add :MinimumOSVersion string $M"
done
# Los permisos salen de project.yml (git), no de lo que trajo la compilación. El único de más es el camino (MandoTunel).
python3 -I - "$COMO" "$CAMINO" <<'P'
import plistlib, re, sys
como, camino = sys.argv[1], sys.argv[2] != 'no'
RED = {'com.apple.developer.networking.networkextension': ['packet-tunnel-provider']}
t = open('project.yml', encoding='utf-8').read()
def de(objetivo):
    b = re.search(rf'(?ms)^  {objetivo}:\n(.*?)(?=^  \S|\Z)', t).group(1)
    return re.search(r'(?ms)^    entitlements:\n.*?^      properties:\n(.*?)(?=^    \S|\Z)', b).group(1)
def leer(s):
    d, clave = {}, None
    for l in s.splitlines():
        l = l.strip()
        if not l or l.startswith('#'): continue
        if l.startswith('- '): d[clave].append(l[2:]); continue
        clave, v = re.match(r'([\w.-]+):\s*(.*)$', l).groups()
        d[clave] = {'true': True, '': [], '[]': []}.get(v, v)
    return d
for o in ('Alma', 'NotifAlma', 'TecladoAlma', 'CompartirAlma'):
    d = leer(de(o))
    if o == 'Alma':
        assert d['keychain-access-groups'][0] == 'P873UDT96V.com.spacioam.alma' and 'com.apple.developer.networking.networkextension' not in d
    if 'aps-environment' in d: d['aps-environment'] = 'development'
    if o == 'Alma' and camino: d.update(RED)
    if como == 'desarrollo': d['get-task-allow'] = True
    plistlib.dump(d, open(f'build/{o}.entitlements', 'wb'))
if camino:
    plistlib.dump(RED, open('build/MandoTunel.entitlements', 'wb'))
P
for f in "$A"/Frameworks/*.framework; do codesign --force --sign - "$f"; done
for x in "$A"/PlugIns/*.appex; do
  E="build/$(basename "$x" .appex).entitlements"
  if [ -f "$E" ]; then codesign --force --sign - --entitlements "$E" "$x"; else codesign --force --sign - "$x"; fi
done
codesign --force --sign - --entitlements build/Alma.entitlements "$A"
[ "$COMO" != testflight ] || bash .github/revisar-frameworks.sh "$A"

plutil -create xml1 build/opciones.plist
[ "$COMO" = testflight ] && METODO=app-store-connect || METODO=debugging
for k in "method $METODO" 'destination export' 'teamID P873UDT96V' 'signingStyle automatic'; do plutil -insert "${k% *}" -string "${k#* }" build/opciones.plist; done
plutil -insert manageAppVersionAndBuildNumber -bool NO build/opciones.plist
# Solo para grupos internos: ni probadores de afuera ni App Store, aunque alguien quisiera.
[ "$COMO" != testflight ] || plutil -insert testFlightInternalTestingOnly -bool YES build/opciones.plist
if ! xcodebuild -exportArchive -archivePath build/Alma.xcarchive -exportOptionsPlist build/opciones.plist -exportPath build/especial \
  -allowProvisioningUpdates -authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID" > "$RUNNER_TEMP/firma.log" 2>&1; then
  grep -E 'error:' "$RUNNER_TEMP/firma.log" | sed -E 's/[0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}|[0-9a-fA-F]{40}/(identificador)/g; s/[[:alnum:]._%+-]+@[[:alnum:].-]+/(correo)/g' | sort -u | head -10
  echo "::error::Apple no dejó firmar la versión especial. Si dice que se llegó al tope de certificados, no se borra ninguno: lo decide Juan."; exit 1
fi

# Lo firmado tiene que ser la misma Alma para el iPhone: mismo equipo, identificador y llavero. Si no, perdería la sesión.
T="$(mktemp -d)"; unzip -q build/especial/*.ipa -d "$T"; F="$T/Payload/Alma.app"
codesign --verify --deep --strict "$F"
codesign -d --entitlements - --xml "$F" 2>/dev/null > "$T/e.plist"
security cms -D -i "$F/embedded.mobileprovision" > "$T/p.plist" 2>/dev/null
python3 -I - "$T/e.plist" "$T/p.plist" "$F/Info.plist" "$COMO" "$CAMINO" <<'P'
import plistlib, sys
e, p, i = (plistlib.load(open(x, 'rb')) for x in sys.argv[1:4])
testflight, camino = sys.argv[4] == 'testflight', sys.argv[5] != 'no'
bien = {
    'la app entera pide iOS 27': i['MinimumOSVersion'].startswith('27'),
    'el permiso de red, solo si va el camino': ('com.apple.developer.networking.networkextension' in e) == camino,
    'mismo identificador y equipo': e['application-identifier'] == 'P873UDT96V.com.spacioam.alma',
    'mismo llavero': e['keychain-access-groups'] == ['P873UDT96V.com.spacioam.alma', 'P873UDT96V.com.spacioam.alma.compartido'],
}
bien.update({
    'avisos como en la de siempre': e.get('aps-environment') == 'production',
    'firma de TestFlight': not e.get('get-task-allow') and e.get('beta-reports-active') is True and 'ProvisionedDevices' not in p,
} if testflight else {
    'avisos por el camino de desarrollo': e.get('aps-environment') == 'development',
    'firma de desarrollo': e.get('get-task-allow') is True and p['Entitlements'].get('get-task-allow') is True,
    'solo para un aparato': len(p.get('ProvisionedDevices', [])) == 1 and not p.get('ProvisionsAllDevices'),
})
for k, v in bien.items(): print(('OK    ' if v else 'FALLA ') + k)
print(f"Vale hasta {p['ExpirationDate']:%Y-%m-%d}")
sys.exit(not all(bien.values()))
P
