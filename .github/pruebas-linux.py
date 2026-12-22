#!/usr/bin/env python3
"""Corre en Linux las pruebas de lógica de la app, antes de pedir una Mac (22-dic-2026: las Mac de GitHub no dan abasto y
una prueba con un error de una línea gastaba una entera).

Lee los pasos «xcrun swiftc … -o /tmp/x» de .github/workflows/testflight.yml: no hay una segunda lista. Compila y corre cada
uno con el Swift de Linux, varios a la vez. Las pruebas siguen corriendo también en la Mac: esto avisa antes, no la reemplaza.
Lo que usa algo que solo existe en Apple (SwiftUI, WebKit, CoreGraphics…) se salta y se dice.

Uso: python3 -I .github/pruebas-linux.py [--solo Nombre]"""
import concurrent.futures as cf, os, re, shlex, subprocess, sys, tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
YML = os.path.join(RAIZ, '.github', 'workflows', 'testflight.yml')
APPLE = re.compile(r'^\s*(?:@\w+ )?import (?:SwiftUI|UIKit|AppKit|WebKit|CoreGraphics|CoreText|JavaScriptCore|AVFoundation|AVFAudio|Accelerate|Vision|CryptoKit|CoreImage|Photos|Speech|simd|os|Security|MapKit|CoreLocation|UniformTypeIdentifiers)\b', re.M)
# Pasan en la Mac y aquí no, por diferencias del Foundation de Linux (comprobado el 22-dic-2026): siguen corriendo en la Mac.
SOLO_MAC = {
    'SesionGuardada': 'usa HTTPCookiePropertyKey',
    'VozPocket': 'los cortes de la voz salen distintos en Linux',
    'Ordenar': 'se cae dentro del Foundation de Linux',
}


def pasos():
    lineas = open(YML, encoding='utf8').read().split('\n')
    salida = []
    for i, l in enumerate(lineas):
        m = re.match(r'^\s*(?:run: )?xcrun swiftc ([^$*]+?) -o (/tmp/[\w.-]+)(?: && (/tmp/[\w.-]+.*))?\s*$', l)
        if not m:
            continue
        corre = m[3]
        for sig in ([] if corre else lineas[i + 1:i + 4]):
            if sig.strip().startswith(m[2]):
                corre = sig.strip()
                break
        salida.append((shlex.split(m[1]), m[2], corre))
    return salida


def uno(paso, dir_):
    fuentes, binario, corre = paso
    nombre = next((f.split('/')[1] for f in fuentes if f.startswith('Pruebas/')), os.path.basename(binario))
    if nombre in SOLO_MAC:
        return nombre, 'mac', SOLO_MAC[nombre]
    for f in fuentes:
        if f.endswith('.swift') and APPLE.search(open(os.path.join(RAIZ, f), encoding='utf8').read()):
            return nombre, 'mac', f
    if not corre or re.search(r'[$|<>;&]', corre):
        return nombre, 'mac', 'el paso hace algo más que correr la prueba'
    destino = os.path.join(dir_, os.path.basename(binario))
    try:
        c = subprocess.run(['swiftc', *fuentes, '-o', destino], cwd=RAIZ, capture_output=True, text=True, timeout=240)
        if c.returncode:
            return nombre, 'mal', 'no compila\n' + '\n'.join(x for x in c.stderr.split('\n') if 'error:' in x)[:900]
        r = subprocess.run([destino, *shlex.split(corre)[1:]], cwd=RAIZ, capture_output=True, text=True, timeout=120)
        if r.returncode:
            return nombre, 'mal', 'falla\n' + '\n'.join((r.stdout + r.stderr).strip().split('\n')[-12:])[:1200]
    except subprocess.TimeoutExpired:
        return nombre, 'mal', 'tardó demasiado'
    return nombre, 'ok', ''


def main():
    todos = pasos()
    if len(todos) < 100:
        print('::error::Solo encontré %d pasos de prueba en testflight.yml: ¿cambió su forma?' % len(todos))
        return 1
    if '--solo' in sys.argv:
        quien = sys.argv[sys.argv.index('--solo') + 1]
        todos = [p for p in todos if any(f.startswith('Pruebas/%s/' % quien) for f in p[0])]
    with tempfile.TemporaryDirectory() as d, cf.ThreadPoolExecutor(os.cpu_count() or 2) as ex:
        hechos = list(ex.map(lambda p: uno(p, d), todos))
    mal = [h for h in hechos if h[1] == 'mal']
    for n, _, por in mal:
        print('::error title=%s::%s' % (n, por.replace('%', '%25').replace('\n', '%0A')))
        print('✗ %s · %s' % (n, por))
    solo = [n for n, e, _ in hechos if e == 'mac']
    print('%d bien, %d mal, %d solo en la Mac: %s' % (sum(h[1] == 'ok' for h in hechos), len(mal), len(solo), ', '.join(solo)))
    return 1 if mal else 0


if __name__ == '__main__':
    sys.exit(main())
