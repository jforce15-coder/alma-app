#!/usr/bin/env python3
"""Mira por dentro la Alma ya compilada con «Alma usa tu iPhone»: que cada parte pida la versión de iOS que le toca, que lleve sus
licencias y, sobre todo, qué enlaza y qué nombres privados de Apple trae (lo que App Store Connect revisa solo al subir una
versión). Falla con los que Apple rechaza por nombre; lo demás lo escribe para leerlo.
    python3 -I revisar-binario.py <Alma.app>   (en una Mac: usa nm, otool y strings)"""
import plistlib, re, subprocess, sys
from pathlib import Path

app = Path(sys.argv[1])
fallas = []


def exige(bien, que):
    print(('OK    ' if bien else 'FALLA ') + que)
    if not bien:
        fallas.append(que)


def corre(*a):
    return subprocess.run(a, check=True, capture_output=True, text=True, errors='replace').stdout


def info(d):
    return plistlib.loads((d / 'Info.plist').read_bytes())


alma, marco, tunel = info(app), app / 'Frameworks/AlmaMando.framework', app / 'PlugIns/MandoTunel.appex'
exige(alma['CFBundleIdentifier'] == 'com.spacioam.alma' and alma['MinimumOSVersion'].startswith('27'), f"esta Alma pide iOS {alma['MinimumOSVersion']} entera (ITMS-90208)")
exige(info(marco)['MinimumOSVersion'].startswith('27') and info(tunel)['MinimumOSVersion'].startswith('27'), 'la pieza y su túnel piden iOS 27')
exige('AlmaMando' not in corre('otool', '-L', str(app / alma['CFBundleExecutable'])), 'Alma no enlaza la pieza (la carga al abrirla)')
exige(info(tunel)['CFBundleIdentifier'] == 'com.spacioam.alma.tunel', 'el túnel cuelga de Alma')
exige('com.spacioam.alma.turno.*' in alma['BGTaskSchedulerPermittedIdentifiers'] and 'com.spacioam.alma.ordenar.noche' in alma['BGTaskSchedulerPermittedIdentifiers'],
      'el turno largo se suma a las tareas de siempre')
exige('_googlecast._tcp' in alma['NSBonjourServices'] and '_remotepairing._tcp' in alma['NSBonjourServices'], 'la red local suma lo suyo')
for n in ('AVISOS-DE-TERCEROS.md', 'cell-use-Apache-2.0.txt', 'cell-use-NOTICE.txt', 'DeviceHub-MIT.txt', 'Licenses/idevice-MIT.txt'):
    exige((marco / n).is_file(), f'lleva la licencia {n}')
exige(not list(app.rglob('embedded.mobileprovision')), 'va sin firmar')

for d, b in ((marco, marco / 'AlmaMando'), (tunel, tunel / 'MandoTunel')):
    print(f'\n== {d.name} · {b.stat().st_size // 1024} KB')
    enlaza = [l.split(' (')[0].strip() for l in corre('otool', '-L', str(b)).splitlines()[1:]]
    textos = corre('strings', '-a', '-', str(b))
    faltan = corre('nm', '-u', str(b)).split()
    print('Enlaza: ' + ', '.join(sorted({x.rsplit('/', 1)[-1] for x in enlaza})))
    exige(not [x for x in enlaza if '/PrivateFrameworks/' in x], 'no enlaza marcos privados')
    malos = sorted({m for m in re.findall(r'PrivateFrameworks/\S+|MGCopyAnswer|libMobileGestalt\S*|_deviceInfoForKey:|AVConference\.framework\S*', textos)})
    exige(not malos, 'sin los nombres privados que Apple rechaza' + (': ' + ', '.join(malos) if malos else ''))
    print('Carga cosas por su nombre: ' + (', '.join(x for x in ('_dlopen', '_dlsym', '_NSClassFromString', '_NSSelectorFromString') if x in faltan) or 'nada'))
    print('Servicios de Apple que nombra: ' + (', '.join(sorted(set(re.findall(r'com\.apple\.[A-Za-z0-9._-]+', textos)))) or 'ninguno'))
sys.exit(1 if fallas else 0)
