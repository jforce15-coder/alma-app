#!/usr/bin/env python3
"""Corre en Linux las pruebas de lógica de la app, antes de pedir una Mac (22-dic-2026: las Mac de GitHub no dan abasto y
una prueba con un error de una línea gastaba una entera).

Lee los pasos «xcrun swiftc … -o /tmp/x» de .github/workflows/testflight.yml: no hay una segunda lista. Compila y corre cada
uno con el Swift de Linux, varios a la vez. Las pruebas siguen corriendo también en la Mac: esto avisa antes, no la reemplaza.
Lo que usa algo que solo existe en Apple (SwiftUI, WebKit, CoreGraphics…) se salta y se dice.

En la Mac del PR (25-dic-2026, «Compilaciones más rápidas»: los 177 pasos «Probar …» compilaban uno tras otro, 17 de
53 minutos): con --mac compila a la vez, con xcrun swiftc, todas las pruebas que lee (también las que solo son de Apple) y
guarda cada binario según sus fuentes. Después, el atajo de xcrun (--ya) le da a cada paso su binario ya compilado si
nada cambió; si no está, el paso compila como siempre. Cada paso sigue corriendo su prueba y diciendo si pasó.

Uso: python3 -I .github/pruebas-linux.py [--solo Nombre]
     python3 -I .github/pruebas-linux.py --mac          (Mac: compilar todas a la vez, sin correrlas)
     python3 -I .github/pruebas-linux.py --ya <args>    (lo llama el atajo de xcrun: 0 = binario listo)"""
import concurrent.futures as cf, hashlib, json, os, re, shlex, shutil, subprocess, sys, tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
YML = os.path.join(RAIZ, '.github', 'workflows', 'testflight.yml')
APPLE = re.compile(r'^\s*(?:@\w+ )?import (?:SwiftUI|UIKit|AppKit|WebKit|CoreGraphics|CoreText|JavaScriptCore|AVFoundation|AVFAudio|Accelerate|Vision|CryptoKit|CoreImage|Photos|Speech|simd|os|Security|MapKit|CoreLocation|UniformTypeIdentifiers|SceneKit)\b', re.M)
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


# Donde --mac deja los binarios: uno por cada juego de fuentes (dos pasos con el mismo -o no chocan).
YA = os.path.join(os.environ.get('RUNNER_TEMP') or tempfile.gettempdir(), 'pruebas-ya')


def llave(fuentes):
    """La huella de un paso: sus argumentos y el contenido de cada archivo que compila."""
    h = hashlib.sha256(json.dumps(fuentes).encode())
    for f in fuentes:
        ruta = os.path.join(RAIZ, f)
        if os.path.isfile(ruta):
            h.update(open(ruta, 'rb').read())
    return h.hexdigest()


def compilar_mac(paso):
    fuentes, binario, _ = paso
    destino = os.path.join(YA, llave(fuentes))
    if os.path.exists(destino):
        return 'ok'
    c = subprocess.run(['xcrun', 'swiftc', *fuentes, '-o', destino + '.tmp'], cwd=RAIZ, capture_output=True, text=True)
    if c.returncode:
        return 'mal'
    os.replace(destino + '.tmp', destino)
    return 'ok'


def mac():
    todos = pasos()
    os.makedirs(YA, exist_ok=True)
    with cf.ThreadPoolExecutor(os.cpu_count() or 2) as ex:
        hechos = list(ex.map(compilar_mac, todos))
    # Lo que no compiló aquí lo compila su paso, que muestra el error en su lugar: este paso no se cae.
    print('Compiladas a la vez: %d de %d (las demás las compila su paso).' % (hechos.count('ok'), len(todos)))
    return 0


def ya(args):
    """El atajo de xcrun: «swiftc <fuentes> -o /tmp/x». Copia el binario si --mac lo dejó con estas mismas fuentes."""
    if len(args) < 3 or args[-2] != '-o' or not args[-1].startswith('/tmp/'):
        return 1
    hecho = os.path.join(YA, llave(args[:-2]))
    if not os.path.isfile(hecho):
        return 1
    shutil.copy2(hecho, args[-1])
    print('(ya compilado a la vez en «Compilar las pruebas a la vez»)')
    return 0


def main():
    if '--mac' in sys.argv:
        return mac()
    if '--ya' in sys.argv:
        return ya(sys.argv[sys.argv.index('--ya') + 1:])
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
