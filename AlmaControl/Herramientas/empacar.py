#!/usr/bin/env python3
"""Revisa la app ya compilada y la guarda como .ipa sin firmar, en dos copias:
  · <salida>.ipa          completa, con su túnel (para firmar con una cuenta de desarrollador de pago).
  · <salida>-windows.ipa  sin el túnel (una cuenta gratis no puede firmarlo): usa LocalDevVPN de la App Store.
    python3 -I empacar.py <AlmaControl.app> <salida.ipa>"""
import hashlib, os, plistlib, stat, struct, sys, zipfile
from pathlib import Path

app, salida = Path(sys.argv[1]), Path(sys.argv[2])


def exige(bien, que):
    if not bien:
        sys.exit('::error::Alma Control: ' + que)


def plist(d):
    return plistlib.loads((d / 'Info.plist').read_bytes())


info = plist(app)
partes = list((app / 'PlugIns').glob('*.appex'))
exige(info['CFBundleIdentifier'] == 'com.spacioam.almacontrol', 'el identificador no es el suyo (¿se mezcló con Alma?).')
exige(len(partes) == 1, 'tiene que llevar una sola extensión: el túnel.')
tunel = plist(partes[0])
exige(tunel['CFBundleIdentifier'] == info['CFBundleIdentifier'] + '.tunel', 'el túnel no cuelga de la app.')
exige(tunel['NSExtension']['NSExtensionPrincipalClass'].endswith('.PacketTunnelProvider'), 'el túnel no dice su clase.')
exige(info['BGTaskSchedulerPermittedIdentifiers'] == [info['CFBundleIdentifier'] + '.turno.*'], 'falta el permiso del turno largo.')
for pide in ('NSMicrophoneUsageDescription', 'NSCameraUsageDescription', 'NSLocationWhenInUseUsageDescription', 'NSContactsUsageDescription'):
    exige(pide not in info, f'pide {pide} y no lo necesita.')
for d, i in [(app, info), (partes[0], tunel)]:
    b = (d / i['CFBundleExecutable']).read_bytes()
    exige(struct.unpack_from('<II', b) == (0xFEEDFACF, 0x0100000C), f'{d.name} no es para iPhone (arm64).')
    # El receptor privado de Apple que deja mudo al micrófono (README de skydive-ios): nuestra versión no lo lleva.
    exige(b'AVConference.framework/' not in b, f'{d.name} trae el receptor de video privado.')
for n in ('AVISOS-DE-TERCEROS.md', 'cell-use-Apache-2.0.txt', 'cell-use-NOTICE.txt', 'DeviceHub-MIT.txt', 'Licenses/idevice-MIT.txt'):
    exige((app / n).is_file() and (app / n).stat().st_size > 0, f'falta la licencia {n}.')
exige(not list(app.rglob('embedded.mobileprovision')), 'trae un perfil de firma: esta copia es pública y va sin firmar.')

salida.parent.mkdir(parents=True, exist_ok=True)
for destino, con_tunel in [(salida, True), (salida.with_name(salida.stem + '-windows.ipa'), False)]:
    with zipfile.ZipFile(destino, 'w', compression=zipfile.ZIP_DEFLATED) as z:
        for p in sorted(app.rglob('*')):
            dentro = p.relative_to(app)
            if not con_tunel and dentro.parts[0] == 'PlugIns':
                continue
            nombre = f'Payload/{app.name}/' + dentro.as_posix()
            if p.is_symlink():
                i = zipfile.ZipInfo(nombre)
                i.create_system, i.external_attr = 3, (stat.S_IFLNK | 0o777) << 16
                z.writestr(i, os.readlink(p))
            elif p.is_file():
                z.write(p, nombre)
    print(f"OK: {destino.name} · iOS {info['MinimumOSVersion']} · {destino.stat().st_size // 1024} KB · sha256 {hashlib.sha256(destino.read_bytes()).hexdigest()}")
