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
    python3 .github/revisar-local.py --letra    (solo Una sola letra; la corre «Probar Tema»)
    python3 .github/revisar-local.py --piezas   (solo Una pieza por cosa; la corre «Probar las piezas»)
"""
import glob, os, re, shutil, subprocess, sys

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
YML = os.path.join(RAIZ, '.github/workflows/testflight.yml')
MAC = shutil.which('xcrun') is not None
SOLO_MAC = re.compile(r'^\s*(xcrun\b|curl\b|tar\b|echo .*\|\s*shasum\b|shasum\b|/tmp/[\w.-]+(\s|$)|sudo\b|xcodebuild\b|brew\b)')
# El paso del Ecosistema (.github/ecosistema.py) también tiene sustancia: corre aquí sin lo que pide la Mac.
SUSTANCIA = re.compile(r'\b(grep|awk|test|\[)\b|\.github/ecosistema\.py\b')
MAX_LINEAS = 20

# Avisos legibles (Juan, 15-dic-2026: avisos de Los 4 negros con letra negra). Dentro de estas vistas de aviso la letra
# nunca lleva un color fijo: sale de las tintas de AvisoTema o de Tema.tintas(sobre:) / Isla.acento (TemaReglas.tintaSobre),
# y el vidrio solo lo pinta AvisoTema. Si agregas una vista de aviso, agrégala aquí.
VISTAS_AVISO = {
    'Alma/Tema.swift': ['AvisoTema', 'PildoraTitulo'],
    'Alma/Macro.swift': ['MacroFranja'],
    'Alma/GuiaNavegador.swift': ['TarjetaDatosVista', 'AvisoTeToca'],
    'Alma/RocaNavegador.swift': ['AvisoMejora'],
    'Alma/SalidaVista.swift': ['TarjetaNoAbrio'],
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


# Una pieza por cosa (Hub Decisión 136; Juan, 18-dic-2026: «Los mismos Cuatro Fantásticos… exactamente los mismos en todas
# las pantallas»). A Los 4 se los dibuja solo con su pieza: PiezaLos4 / PildoraLos4 (Alma/Piezas), LosCuatroIsla.punto,
# ChispaCuatro o ChispaIsla. Nadie pinta un Circle con el color de uno de Los 4, ni repite la cuenta hex → Color, ni vuelve
# el punto que late (PuntoQueLate) ni el ícono de destellos del botón «Los 4». PIEZAS_DONDE son los únicos que pueden.
PIEZAS_DONDE = {'Alma/Piezas/PiezaLos4.swift', 'Alma/LosCuatroIsla.swift'}
COPIA_LOS4 = [
    (re.compile(r'Circle\(\)\s*\.fill\([^)\n]*(?:colorHex|rol\.color|\.color\(\.(?:coordinador|buscador|navegador|revisor)\)|LosCuatroIsla\.colores|Isla\.color\(p\.color\)|color\(rol\))'),
     'un Circle con el color de uno de Los 4: dibújalo con PiezaLos4(rol:tam:estado:) (o ChispaIsla en la isla)'),
    (re.compile(r'let h = (?:rol\.)?colorHex\b'), 'la cuenta hex → Color de Los 4 repetida: usa rol.color (Alma/Piezas/PiezaLos4.swift)'),
    (re.compile(r'\bPuntoQueLate\b'), 'el punto que late volvió: usa PiezaLos4(rol:, estado: .trabaja)'),
    (re.compile(r'Label\("Los 4",\s*systemImage:'), 'el botón «Los 4» con un ícono: usa PildoraLos4() (los 4 en pequeño y «Los 4»)'),
]
# Las dobles: una copia de mentira tiene que fallar y la pieza tiene que pasar (si la regla se rompe, falla esto).
DOBLES_PIEZAS = [
    ('Circle().fill(color(rol)).frame(width: 8, height: 8)', True),
    ('Circle().fill(Isla.color(p.color).opacity(1))', True),
    ('let h = rol.colorHex', True),
    ('return Color(red: Double((h >> 16) & 0xFF) / 255, green: 0, blue: 0)', False),
    ('PuntoQueLate(color: c)', True),
    ('Label("Los 4", systemImage: "sparkles")', True),
    ('PiezaLos4(rol: rol, tam: .pequeno, estado: .trabaja)', False),
    ('Circle().fill(Color.almaCoral)', False),
]


def piezas_unicas():
    malos = []
    for linea, copia in DOBLES_PIEZAS:
        if any(r.search(linea) for r, _ in COPIA_LOS4) != copia:
            malos.append('    la regla de las piezas no reconoce su doble: %s' % linea)
    for ruta in sorted(glob.glob(os.path.join(RAIZ, '**/*.swift'), recursive=True)):
        rel = os.path.relpath(ruta, RAIZ)
        if rel in PIEZAS_DONDE or rel.startswith('Pruebas/') or rel.startswith('Clubs/'):
            continue
        for n, linea in enumerate(open(ruta, encoding='utf-8').read().splitlines(), 1):
            if linea.strip().startswith('//'):
                continue
            for r, que in COPIA_LOS4:
                if r.search(linea):
                    malos.append('    %s:%d: %s (Hub Decisión 136).' % (rel, n, que))
    return malos


def correr(script):
    r = subprocess.run(['bash', '--noprofile', '--norc', '-eo', 'pipefail', '-c', script], cwd=RAIZ,
                       capture_output=True, text=True, timeout=600)
    return r.returncode, (r.stdout + r.stderr)


def errores(salida):
    ls = [l.rstrip() for l in salida.splitlines() if l.strip()]
    err = [l for l in ls if re.search(r'::error|error:|FALL|✗', l, re.I)] or ls[-MAX_LINEAS:]
    return ['    ' + re.sub(r'^::error[^:]*::', '', l) for l in err[:MAX_LINEAS]]


# Una sola letra (Juan, 31-dic-2026: «la tipografía que tenemos que usar es la misma que utilizamos para el logo de Alma»).
# El nombre de una letra se escribe solo en Alma/TemaReglas.swift; en las pantallas, Tema.titular, Tema.numero, Tema.letra o
# las ayudas de cada parte. Sin cursivas: Montserrat va sin ella en la app. Jam Studio y el App Clip no llevan letras propias.
LETRA_DONDE = {'Alma/TemaReglas.swift'}
LETRA_FUERA = ('Pruebas/', 'JamStudio/', 'AlmaClip/')
LETRA_SUELTA = [
    (re.compile(r'cormorant', re.I), 'volvió Cormorant'),
    (re.compile(r'\.custom\(\s*"|UIFont\(\s*name:\s*"|\.family:\s*"|CTFontCreateWithName\(\s*"'), 'una letra con su nombre escrito a mano'),
    (re.compile(r'design:\s*\.serif\b|\.fontDesign\(\s*\.serif'), 'una letra con serifa del sistema'),
    (re.compile(r'"[^"]*Λ'), 'el signo Λ escrito en un texto (VoiceOver, copiar y buscar no leerían «A»): escribe «ALMA» con Tema.rotulo'),
    (re.compile(r'^(?=.*(?:Text\([^\n]*(?<!prefix\(1\))\.uppercased\(\)|\.textCase\(\.uppercase\)|Text\("[A-ZÁÉÍÓÚÑ]{3,}[A-ZÁÉÍÓÚÑ ·]*"\))).*(?:Tipo\.sans\(|Los4Estilo\.letra\(|TemaReglas\.letraTexto|TemaReglas\.etiqueta)'), 'un rótulo en mayúsculas sin la A del logo: usa Tema.rotulo'),
    (re.compile(r'\.italic\(|\.traitItalic\b|\.italicSystemFont\('), 'una cursiva'),
]
DOBLES_LETRA = [
    ('.font(.custom("Cormorant Garamond", size: 20))', True), ('.custom("Montserrat", size: 12)', True),
    ('UIFont(name: "Georgia", size: t)', True), ('UIFontDescriptor(fontAttributes: [.family: "Montserrat"])', True),
    ('.system(size: 30, design: .serif)', True), ('Text("voz").italic()', True),
    ('Text("ΛLMΛ")', True), ('Text(t.uppercased()).font(Tipo.sans(11, .semibold))', True),
    ('Text("HEALTH").font(.custom(TemaReglas.letraTexto, size: 11))', True), ('Text(t.uppercased()).font(Tema.rotulo(11))', False),
    ('Text("iPad").font(Tipo.sans(11))', False), ('Text(s.prefix(1).uppercased() + s.dropFirst()).font(Tipo.sans(16))', False),
    ('.font(Tema.titular(34))', False), ('.font(Tipo.serif(40))', False), ('.custom(TemaReglas.letraTexto, size: 12)', False),
    ('.system(size: 12, design: .monospaced)', False),
]


def familias(ruta):
    """Los nombres de familia (1 y 16) que trae un .ttf."""
    import struct
    d = open(ruta, 'rb').read()
    tablas = {d[12 + 16 * i:16 + 16 * i]: struct.unpack('>II', d[20 + 16 * i:28 + 16 * i]) for i in range(struct.unpack('>H', d[4:6])[0])}
    ini = tablas[b'name'][0]
    cuantos, textos = struct.unpack('>HH', d[ini + 2:ini + 6])
    out = set()
    for i in range(cuantos):
        plat, _, _, que, largo, pos = struct.unpack('>6H', d[ini + 6 + 12 * i:ini + 18 + 12 * i])
        if plat == 3 and que in (1, 16):
            out.add(d[ini + textos + pos:ini + textos + pos + largo].decode('utf-16-be'))
    return out


def una_letra():
    malos = []
    for linea, suelta in DOBLES_LETRA:
        if any(r.search(linea) for r, _ in LETRA_SUELTA) != suelta:
            malos.append('    la regla de la letra no reconoce su doble: %s' % linea)
    for ruta in sorted(glob.glob(os.path.join(RAIZ, '**/*.swift'), recursive=True)):
        rel = os.path.relpath(ruta, RAIZ)
        if rel in LETRA_DONDE or rel.startswith(LETRA_FUERA):
            continue
        for n, linea in enumerate(open(ruta, encoding='utf-8').read().splitlines(), 1):
            if linea.strip().startswith('//'):
                continue
            for r, que in LETRA_SUELTA:
                if r.search(linea):
                    malos.append('    %s:%d: %s. Usa Tema.titular, Tema.numero, Tema.rotulo o Tema.letra (la letra se elige solo en '
                                 'TemaReglas.aDeTitulos).' % (rel, n, que))
    # Lo que TemaReglas nombra tiene que venir en la app: si no, iOS pone la letra del sistema sin avisar.
    carpeta = os.path.join(RAIZ, 'Alma/Recursos/Fuentes')
    lista = re.search(r'UIAppFonts:\n((?:\s+- \S+\.ttf\n)+)', open(os.path.join(RAIZ, 'project.yml'), encoding='utf-8').read())
    lista = re.findall(r'- (\S+\.ttf)', lista.group(1)) if lista else []
    traidas = set()
    for f in lista:
        if os.path.exists(os.path.join(carpeta, f)):
            traidas |= familias(os.path.join(carpeta, f))
        else:
            malos.append('    project.yml: UIAppFonts nombra %s y no está en Alma/Recursos/Fuentes.' % f)
    for f in sorted(set(os.path.basename(x) for x in glob.glob(carpeta + '/*.ttf')) - set(lista)):
        malos.append('    Alma/Recursos/Fuentes/%s pesa en la app y no está en UIAppFonts: agrégala o bórrala.' % f)
    reglas = open(os.path.join(RAIZ, 'Alma/TemaReglas.swift'), encoding='utf-8').read()
    caso = re.search(r'enum A: String, CaseIterable \{([^}]*)\}', reglas)
    nombradas = re.findall(r'"([^"]+)"', caso.group(1)) if caso else []
    if len(nombradas) != 2:
        malos.append('    Alma/TemaReglas.swift: no encuentro las dos letras de «enum A» (si la renombraste, cámbiala en una_letra).')
    for f in nombradas:
        if f not in traidas:
            malos.append('    Alma/TemaReglas.swift nombra la letra «%s» y ningún archivo de UIAppFonts la trae.' % f)
    return malos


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
    corridas += 1
    malos = piezas_unicas()
    if malos:
        fallas.append(('Una pieza por cosa', malos))
    corridas += 1
    malos = una_letra()
    if malos:
        fallas.append(('Una sola letra', malos))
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
    if '--letra' in sys.argv:
        malos = una_letra()
        print('\n'.join(['::error::Una sola letra'] + malos) if malos else 'OK (una sola letra)')
        sys.exit(1 if malos else 0)
    if '--piezas' in sys.argv:
        malos = piezas_unicas()
        print('\n'.join(['::error::Una pieza por cosa'] + malos) if malos else 'OK (una pieza por cosa)')
        sys.exit(1 if malos else 0)
    sys.exit(main())
