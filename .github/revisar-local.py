#!/usr/bin/env python3
"""Revisar en local antes de subir (26-nov-2026, /verify de .claude/skills/verify).

Lee los pasos «Probar …» de .github/workflows/testflight.yml (un paso nuevo entra solo) y corre en silencio lo que se
puede correr aquí; al final dice «OK (…)» o solo lo que falló, con sus líneas de error.
  · En una Mac (hay xcrun): corre cada paso completo, igual que el PR (las pruebas Swift incluidas).
  · En Linux (las sesiones de Claude Code): corre las revisiones con grep y awk de cada paso y deja las líneas de xcrun,
    curl y shasum y el binario de la prueba para la Mac del PR. Además revisa que existan los .swift que compila cada
    paso, que cada Pruebas/<Nombre>/main.swift esté en un paso, y la sintaxis de los .sh, .py y .yml de .github.
    python3 .github/revisar-local.py
    python3 .github/revisar-local.py --avisos   (solo la regla de los avisos legibles; la corre «Probar Tema»)
"""
import glob, os, re, shutil, subprocess, sys

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
YML = os.path.join(RAIZ, '.github/workflows/testflight.yml')
MAC = shutil.which('xcrun') is not None
SOLO_MAC = re.compile(r'^\s*(xcrun\b|curl\b|tar\b|echo .*\|\s*shasum\b|shasum\b|/tmp/[\w.-]+(\s|$)|sudo\b|xcodebuild\b|brew\b)')
SUSTANCIA = re.compile(r'\b(grep|awk|test|\[)\b')
MAX_LINEAS = 20

# Avisos legibles (Juan, 15-dic-2026: avisos de Los 4 negros con letra negra). Dentro de estas vistas de aviso la letra
# nunca lleva un color fijo: sale de las tintas de AvisoTema o de Tema.tintas(sobre:) / Isla.acento (TemaReglas.tintaSobre),
# y el vidrio solo lo pinta AvisoTema. Si agregas una vista de aviso, agrégala aquí.
VISTAS_AVISO = {
    'Alma/Tema.swift': ['AvisoTema', 'PildoraTitulo'],
    'Alma/Macro.swift': ['MacroFranja'],
    'Alma/GuiaNavegador.swift': ['TarjetaDatosVista', 'AvisoTeToca'],
    'Alma/RocaNavegador.swift': ['AvisoMejora'],
    'Alma/TeToca.swift': ['CapaTeToca'],
    'IslaAlma/IslaAlma.swift': ['Dato', 'Cabeza', 'Abajo', 'Bloqueada', 'Camino'],
}
LETRA_FIJA = re.compile(r'\.foreground(?:Style|Color)\(\s*(?:Color\s*)?\.(?:black|white|almaTinta|almaCoral)\b|\.foreground(?:Style|Color)\(\s*Isla\.color\(')
VIDRIO = re.compile(r'\.(?:ultraThin|thin|regular|thick|ultraThick)Material\b')


def cuerpo_de(texto, nombre):
    """El cuerpo de `struct nombre` (de su { a su }) y la línea donde empieza, o None."""
    m = re.search(r'^[ \t]*(?:private |fileprivate )?struct\s+' + re.escape(nombre) + r'\b[^{]*\{', texto, re.M)
    if not m:
        return None
    i, nivel = m.end(), 1
    while i < len(texto) and nivel:
        nivel += {'{': 1, '}': -1}.get(texto[i], 0)
        i += 1
    return texto[m.start():i], texto.count('\n', 0, m.start()) + 1


def avisos_legibles():
    malos = []
    for rel, vistas in VISTAS_AVISO.items():
        ruta = os.path.join(RAIZ, rel)
        if not os.path.exists(ruta):
            malos.append('    No existe %s: si lo moviste, cámbialo en VISTAS_AVISO de .github/revisar-local.py.' % rel)
            continue
        texto = open(ruta, encoding='utf-8').read()
        for v in vistas:
            hallado = cuerpo_de(texto, v)
            if not hallado:
                malos.append('    %s: no está struct %s (si la renombraste, cámbiala en VISTAS_AVISO).' % (rel, v))
                continue
            cuerpo, desde = hallado
            for n, linea in enumerate(cuerpo.splitlines()):
                if linea.strip().startswith('//'):
                    continue
                if LETRA_FIJA.search(linea):
                    malos.append('    %s:%d (%s): letra de color fijo en un aviso. Usa las tintas de AvisoTema { t in … } '
                                 '(t.principal, t.suave, t.acento), Tema.tintas(sobre:) o Isla.acento: salen de '
                                 'TemaReglas.tintaSobre y se leen sobre cualquier fondo.' % (rel, desde + n, v))
                if v != 'AvisoTema' and VIDRIO.search(linea):
                    malos.append('    %s:%d (%s): vidrio suelto en un aviso. Envuélvelo en AvisoTema (pone el velo y la '
                                 'letra legible en modo claro y oscuro).' % (rel, desde + n, v))
    return malos


def correr(script):
    r = subprocess.run(['bash', '--noprofile', '--norc', '-eo', 'pipefail', '-c', script], cwd=RAIZ,
                       capture_output=True, text=True, timeout=600)
    return r.returncode, (r.stdout + r.stderr)


def errores(salida):
    ls = [l.rstrip() for l in salida.splitlines() if l.strip()]
    err = [l for l in ls if re.search(r'::error|error:|FALL|✗', l, re.I)] or ls[-MAX_LINEAS:]
    return ['    ' + re.sub(r'^::error[^:]*::', '', l) for l in err[:MAX_LINEAS]]


def main():
    import yaml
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
    corridas += 1
    malos = avisos_legibles()
    if malos:
        fallas.append(('Avisos legibles', malos))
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
    if '--avisos' in sys.argv:
        malos = avisos_legibles()
        print('\n'.join(['::error::Avisos legibles'] + malos) if malos else 'OK (avisos legibles)')
        sys.exit(1 if malos else 0)
    sys.exit(main())
