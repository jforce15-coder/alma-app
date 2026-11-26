#!/usr/bin/env python3
"""Revisar en local antes de subir (26-nov-2026, /verify de .claude/skills/verify).

Lee los pasos «Probar …» de .github/workflows/testflight.yml (un paso nuevo entra solo) y corre en silencio lo que se
puede correr aquí; al final dice «OK (…)» o solo lo que falló, con sus líneas de error.
  · En una Mac (hay xcrun): corre cada paso completo, igual que el PR (las pruebas Swift incluidas).
  · En Linux (las sesiones de Claude Code): corre las revisiones con grep y awk de cada paso y deja las líneas de xcrun,
    curl y shasum y el binario de la prueba para la Mac del PR. Además revisa que existan los .swift que compila cada
    paso, que cada Pruebas/<Nombre>/main.swift esté en un paso, y la sintaxis de los .sh, .py y .yml de .github.
    python3 .github/revisar-local.py
"""
import glob, os, re, shutil, subprocess, sys

import yaml

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
YML = os.path.join(RAIZ, '.github/workflows/testflight.yml')
MAC = shutil.which('xcrun') is not None
SOLO_MAC = re.compile(r'^\s*(xcrun\b|curl\b|tar\b|echo .*\|\s*shasum\b|shasum\b|/tmp/[\w.-]+(\s|$)|sudo\b|xcodebuild\b|brew\b)')
SUSTANCIA = re.compile(r'\b(grep|awk|test|\[)\b')
MAX_LINEAS = 20


def correr(script):
    r = subprocess.run(['bash', '--noprofile', '--norc', '-eo', 'pipefail', '-c', script], cwd=RAIZ,
                       capture_output=True, text=True, timeout=600)
    return r.returncode, (r.stdout + r.stderr)


def errores(salida):
    ls = [l.rstrip() for l in salida.splitlines() if l.strip()]
    err = [l for l in ls if re.search(r'::error|error:|FALL|✗', l, re.I)] or ls[-MAX_LINEAS:]
    return ['    ' + re.sub(r'^::error[^:]*::', '', l) for l in err[:MAX_LINEAS]]


def main():
    fallas, corridas, en_mac = [], 0, 0
    flujo = yaml.safe_load(open(YML, encoding='utf-8'))
    pasos = [p for j in flujo['jobs'].values() for p in j.get('steps', []) if str(p.get('name', '')).startswith('Probar')]
    nombrados = set()
    for p in pasos:
        run = p.get('run') or ''
        for f in re.findall(r'[\w./-]+\.swift', run):
            if f.startswith('Pruebas/'):
                nombrados.add(f)
            if not os.path.exists(os.path.join(RAIZ, f)):
                fallas.append((p['name'], ['    No existe ' + f + ': si lo renombraste o lo borraste, cámbialo también en testflight.yml.']))
        if MAC:
            script = run
        else:
            script = '\n'.join(l for l in run.splitlines() if not SOLO_MAC.match(l))
            if 'xcrun' in run:
                en_mac += 1
        if not SUSTANCIA.search('\n'.join(l for l in script.splitlines() if not l.strip().startswith('#'))):
            continue
        corridas += 1
        codigo, salida = correr(script)
        if codigo != 0:
            fallas.append((p['name'], errores(salida)))
    for m in sorted(glob.glob(os.path.join(RAIZ, 'Pruebas/*/main.swift'))):
        rel = os.path.relpath(m, RAIZ)
        if rel not in nombrados:
            fallas.append(('Pruebas sin paso', ['    ' + rel + ' no está en ningún paso «Probar …» de testflight.yml: agrégale su paso o bórrala.']))
    for f in glob.glob(os.path.join(RAIZ, '.github/*.sh')):
        codigo, salida = correr('bash -n ' + f)
        corridas += 1
        if codigo:
            fallas.append(('Sintaxis de ' + os.path.basename(f), errores(salida)))
    for f in glob.glob(os.path.join(RAIZ, '.github/*.py')):
        corridas += 1
        try:
            compile(open(f, encoding='utf-8').read(), f, 'exec')
        except SyntaxError as e:
            fallas.append(('Sintaxis de ' + os.path.basename(f), ['    ' + str(e)]))
    for f in glob.glob(os.path.join(RAIZ, '.github/workflows/*.yml')) + [os.path.join(RAIZ, 'project.yml')]:
        corridas += 1
        try:
            yaml.safe_load(open(f, encoding='utf-8'))
        except yaml.YAMLError as e:
            fallas.append(('YAML de ' + os.path.basename(f), ['    ' + str(e).splitlines()[0]]))
    if fallas:
        print('FALLA (%d de %d revisiones):' % (len(fallas), corridas))
        for nombre, ls in fallas:
            print('  ✗ ' + nombre)
            print('\n'.join(ls))
        return 1
    extra = '' if MAC else '; %d pruebas Swift corren solo en la Mac del PR' % en_mac
    print('OK (%d revisiones%s)' % (corridas, extra))
    return 0


if __name__ == '__main__':
    sys.exit(main())
