#!/usr/bin/env python3
"""Probar que un módulo no importa a otro (Hub: Decisión 065, «Cómo se cuida»).

Lee Ecosistema.json (el Núcleo común con nombre y cada Módulo con su carpeta y su app aparte) y revisa:
  1. Que el Núcleo común y cada carpeta existan, y que un módulo solo use archivos del Núcleo común.
  2. Que toda app de project.yml sea de Alma (Alma, el App Clip) o la app aparte declarada de un módulo: una app aparte no
     nace sin declararse en Ecosistema.json.
  3. Que el target de una app aparte nombre SOLO la carpeta de su módulo y lo suyo del Núcleo común, y no vaya dentro de
     otro target ni lleve paquetes, SDK ni permisos de Apple; que la carpeta de un módulo (o un archivo suyo) solo la
     nombren Alma (si vive dentro) y su app aparte; que Alma no nombre una carpeta de código que no sea un módulo
     declarado; y que el robot de una app aparte vigile su carpeta y lo suyo del Núcleo común.
  4. Que un módulo no nombre a otro módulo, y que el Núcleo común no nombre a ningún módulo (sin contar comentarios).
  5. Con --compilar (en la Mac del PR): la prueba de verdad. El Núcleo común compila solo, y cada módulo compila solo con
     lo suyo del Núcleo común (y su Ventanilla de prueba). Si un módulo ya se compila así en su propio paso («compila_en»),
     aquí se revisa que ese paso lo haga con la misma lista.
Sin xcrun (Linux), --compilar solo hace lo que no necesita compilar. Si algo falla: «pídelo por la Ventanilla o bájalo al
Núcleo común (y anótalo en Ecosistema.json)».
    python3 .github/ecosistema.py [--compilar]
"""
import glob, json, os, re, shutil, subprocess, sys

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
PISTA = 'pídelo por la Ventanilla o bájalo al Núcleo común y anótalo en Ecosistema.json (Hub Decisión 065)'
fallas = []


def falla(msg, archivo='Ecosistema.json'):
    fallas.append(f'::error file={archivo}::{msg}')


def leer(rel):
    with open(os.path.join(RAIZ, rel), encoding='utf-8') as f:
        return f.read()


TOKEN = re.compile(r'"""(?:.|\n)*?"""|"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*(?:.|\n)*?\*/')


def sin_comentarios(texto):
    """El código sin comentarios ni textos entre comillas, en una sola pasada (un «/*» dentro de un texto no se come el
    código, y lo que se nombra en un comentario o en un texto no es una dependencia). Conserva los saltos de línea."""
    return TOKEN.sub(lambda m: '\n' * m.group(0).count('\n'), texto)


def targets():
    """{nombre: {'type', 'sources', 'deps'}} de project.yml, sin PyYAML (la Mac del robot no lo trae)."""
    lineas = leer('project.yml').split('\n')
    out, dentro, actual, seccion = {}, False, None, None
    for l in lineas:
        if re.match(r'^(include|targetTemplates):', l):
            falla(f'project.yml usa «{l.strip()}»: esta revisión no lo entiende; escribe los targets completos.', 'project.yml')
        if re.match(r'^targets:\s*$', l):
            dentro = True
            continue
        if dentro and re.match(r'^\S', l):
            break
        if not dentro:
            continue
        m = re.match(r'^  ([A-Za-z][\w-]*):\s*$', l)
        if m:
            actual = out.setdefault(m.group(1), {'type': '', 'sources': [], 'deps': [], 'pesados': [], 'recursos': set()})
            seccion = None
            continue
        if actual is None:
            continue
        m = re.match(r'^    (\w[\w-]*):\s*(.*)$', l)
        if m:
            seccion = m.group(1)
            if seccion == 'type':
                actual['type'] = m.group(2).strip()
            elif seccion == 'entitlements':
                actual['pesados'].append('entitlements')
            elif seccion in ('sources', 'dependencies') and m.group(2).strip():
                falla(f'No entiendo esta línea de project.yml: «{l.strip()}» (escribe {seccion} como lista, una por renglón).', 'project.yml')
            continue
        if not l.strip() or l.lstrip().startswith('#'):
            continue
        if seccion == 'sources':
            m = re.match(r'^      - (?:path:\s*)?["\']?([^"\'\s]+)["\']?\s*$', l)
            if m:
                actual['sources'].append(m.group(1))
            elif re.match(r'^        type:\s*folder\s*$', l) and actual['sources']:
                actual['recursos'].add(actual['sources'][-1])
            elif not re.match(r'^        \w+:', l):
                falla(f'No entiendo esta línea de las fuentes en project.yml: «{l.strip()}».', 'project.yml')
        elif seccion == 'dependencies':
            m = re.match(r'^      - (target|package|sdk|framework|carthage|bundle):\s*(\S+)\s*$', l)
            if m and m.group(1) == 'target':
                actual['deps'].append(m.group(2))
            elif m:
                actual['pesados'].append(f'{m.group(1)}: {m.group(2)}')
    return out


def main():
    compilar = '--compilar' in sys.argv
    try:
        eco = json.loads(leer('Ecosistema.json'))
    except Exception as e:  # noqa: BLE001
        print(f'::error file=Ecosistema.json::No se pudo leer: {e}')
        return 1
    nucleo = eco.get('nucleo') or []
    modulos = eco.get('modulos') or []
    apps_alma = set(eco.get('apps_de_alma') or [])

    # 1. Lo declarado existe.
    for f in nucleo:
        if not os.path.isfile(os.path.join(RAIZ, f)):
            falla(f'Falta {f}, del Núcleo común.')
    nombres = [m.get('carpeta') for m in modulos]
    if len(set(nombres)) != len(nombres):
        falla('Dos módulos con la misma carpeta.')
    for m in modulos:
        c = m.get('carpeta') or ''
        if not c or not os.path.isdir(os.path.join(RAIZ, c)):
            falla(f'El módulo {m.get("nombre")} no tiene su carpeta ({c}).')
        if not re.match(r'^[A-Z][A-Za-z]+$', m.get('prefijo') or ''):
            falla(f'El módulo {m.get("nombre")} necesita su prefijo (con él se nombran sus tipos).')
        for f in m.get('nucleo') or []:
            if f not in nucleo:
                falla(f'{m.get("nombre")} usa {f}, que no es del Núcleo común: {PISTA}.')
        v = m.get('ventanilla_de_prueba')
        if v and not os.path.isfile(os.path.join(RAIZ, v)):
            falla(f'Falta la Ventanilla de prueba de {m.get("nombre")}: {v}.')

    # 2 y 3. Las apps y los targets.
    t = targets()
    if 'Alma' not in t:
        falla('No encontré el target Alma en project.yml.', 'project.yml')
    aparte = {m['app_aparte']: m for m in modulos if m.get('app_aparte')}
    for nombre, d in t.items():
        if d['type'].startswith('application') and nombre not in apps_alma and nombre not in aparte:
            falla(f'El target {nombre} es una app y no está en Ecosistema.json: una app aparte se declara ahí primero, con su '
                  'módulo, su carpeta y lo que usa del Núcleo común (Hub Decisión 065).', 'project.yml')
    for app, m in aparte.items():
        d = t.get(app)
        if not d:
            falla(f'Falta el target {app}, la app aparte de {m["nombre"]}.', 'project.yml')
            continue
        quiere = sorted([m['carpeta']] + list(m.get('nucleo') or []))
        tiene = sorted(d['sources'])
        if tiene != quiere:
            falla(f'La app aparte {app} solo nombra su carpeta ({m["carpeta"]}) y lo suyo del Núcleo común '
                  f'({", ".join(m.get("nucleo") or []) or "nada"}). Tiene: {", ".join(tiene)}. {PISTA}.', 'project.yml')
        if d['pesados']:
            falla(f'La app aparte {app} no lleva paquetes, SDK ni permisos de Apple de Alma ({", ".join(d["pesados"])}): '
                  'una app aparte es solo su módulo, sin las llaves ni los paquetes pesados de Alma (Hub Decisión 065).', 'project.yml')
        robot = m.get('robot')
        if robot:
            try:
                texto = leer(robot)
            except OSError:
                falla(f'Falta el robot de {app}: {robot}.')
            else:
                rutas = set(re.findall(r"^\s+- '([^']+)'\s*$", texto, re.M))
                for f in [m['carpeta'] + '/**'] + list(m.get('nucleo') or []):
                    if f not in rutas:
                        falla(f'El robot de {app} no vigila {f}: sus «paths» llevan la carpeta y lo suyo del Núcleo común de Ecosistema.json.', robot)
        for otro, dd in t.items():
            if app in dd['deps']:
                falla(f'{app} va dentro de {otro}: una app aparte no va dentro de otro target.', 'project.yml')
    for m in modulos:
        c = m['carpeta']
        dueños = {n for n, d in t.items() if any(s == c or s.startswith(c + '/') for s in d['sources'])}
        permitidos = ({'Alma'} if m.get('dentro_de_alma') else set()) | ({m['app_aparte']} if m.get('app_aparte') else set())
        for n in sorted(dueños - permitidos):
            falla(f'El target {n} nombra la carpeta {c}: un módulo solo va en Alma y en su app aparte.', 'project.yml')
        if m.get('dentro_de_alma') and 'Alma' not in dueños:
            falla(f'{m["nombre"]} vive dentro de Alma (dentro_de_alma) pero el target Alma no nombra {c}.', 'project.yml')

    # Ninguna carpeta de código entra a Alma sin declararse como módulo (un módulo nuevo se declara primero).
    carpetas = {m['carpeta'] for m in modulos}
    for s_ in t.get('Alma', {}).get('sources', []):
        if '/' in s_ or s_ == 'Alma' or s_ in carpetas or s_ in t['Alma']['recursos']:
            continue
        if os.path.isdir(os.path.join(RAIZ, s_)):
            falla(f'El target Alma nombra la carpeta {s_}, que no es un módulo declarado: decláralo en «modulos» de Ecosistema.json.', 'project.yml')
    for n in eco.get('sin_carpeta_todavia') or []:
        c = n.replace(' ', '')
        if c not in carpetas and os.path.isdir(os.path.join(RAIZ, c)):
            falla(f'Ya existe la carpeta {c}: pasa {n} de «sin_carpeta_todavia» a «modulos».')

    # 4. Nadie nombra a otro módulo; el Núcleo común no nombra a ninguno.
    def nombra(rel, prefijos):
        codigo = sin_comentarios(leer(rel))
        for i, l in enumerate(codigo.split('\n'), 1):
            for p in prefijos:
                if re.search(r'\b' + p + r'[A-Z]\w*', l):
                    return i, p
        return None
    todos = {m['prefijo']: m for m in modulos if m.get('prefijo')}
    for m in modulos:
        otros = [p for p in todos if p != m.get('prefijo')]
        for rel in sorted(glob.glob(os.path.join(RAIZ, m['carpeta'], '**', '*.swift'), recursive=True)):
            rel = os.path.relpath(rel, RAIZ)
            r = nombra(rel, otros)
            if r:
                falla(f'{m["nombre"]} nombra a {todos[r[1]]["nombre"]} (línea {r[0]}): un módulo nunca usa a otro; {PISTA}.', rel)
    for rel in nucleo:
        if os.path.isfile(os.path.join(RAIZ, rel)):
            r = nombra(rel, list(todos))
            if r:
                falla(f'El Núcleo común nombra a {todos[r[1]]["nombre"]} (línea {r[0]}): el Núcleo común nunca usa a un módulo.', rel)

    # 5. La prueba de verdad: compilar.
    if compilar:
        yml = leer('.github/workflows/testflight.yml')
        xcrun = shutil.which('xcrun')
        base = ['xcrun', '--sdk', 'iphonesimulator', 'swiftc', '-typecheck', '-target', 'arm64-apple-ios17.0-simulator']
        tandas = [('el Núcleo común', ['-parse-as-library'] + nucleo, 'Ecosistema.json')]
        for m in modulos:
            paso = m.get('compila_en')
            if paso:
                bloque = re.search(r'- name: ' + re.escape(paso) + r'\n(.*?)(?=\n      - name: |\Z)', yml, re.S)
                linea = bloque and re.search(r'NUCLEO="([^"]*)"', bloque.group(1))
                if not bloque or not linea or 'swiftc -typecheck' not in bloque.group(1) or f'{m["carpeta"]}/*.swift $NUCLEO' not in bloque.group(1):
                    falla(f'«{paso}» ya no compila {m["carpeta"]}/ solo con su Núcleo común (swiftc -typecheck … $NUCLEO).', '.github/workflows/testflight.yml')
                elif sorted(linea.group(1).split()) != sorted(m.get('nucleo') or []):
                    falla(f'La lista NUCLEO de «{paso}» no es la de {m["nombre"]} en Ecosistema.json: que digan lo mismo.', '.github/workflows/testflight.yml')
                continue
            swift = sorted(os.path.relpath(p, RAIZ) for p in glob.glob(os.path.join(RAIZ, m['carpeta'], '**', '*.swift'), recursive=True))
            extra = [m['ventanilla_de_prueba']] if m.get('ventanilla_de_prueba') else ['-parse-as-library']
            tandas.append((m['nombre'], extra + swift + list(m.get('nucleo') or []), m['carpeta']))
        if not xcrun:
            print('ecosistema: sin xcrun, la compilación queda para la Mac del PR.')
        else:
            for nombre, args, donde in tandas:
                r = subprocess.run(base + args, cwd=RAIZ, capture_output=True, text=True)
                if r.returncode != 0:
                    print((r.stdout + r.stderr)[-4000:])
                    falla(f'{nombre} no compila solo con el Núcleo común (arriba, el error): {PISTA}.', donde)

    for f in fallas:
        print(f)
    if fallas:
        return 1
    print(f'ecosistema: OK ({len(modulos)} módulos, {len(nucleo)} archivos del Núcleo común'
          + (', compilado' if compilar and shutil.which('xcrun') else '') + ').')
    return 0


if __name__ == '__main__':
    sys.exit(main())
