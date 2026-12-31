#!/usr/bin/env python3
"""Toda dirección que sale del aparato (al Hub o al modelo) pasa por Direcciones (Alma/DireccionReglas.swift).

Cuenta, por archivo, las líneas que toman la dirección completa de una página (location.href, absoluteString, la de la
pestaña) o un pedazo (search, pathname, hash) sin pasar por Direcciones. Una nueva falla aquí: si va al Hub o al modelo, pásala por Direcciones.limpia, .texto o
.salida; si de verdad se queda en el aparato, sube el número de ese archivo en LOCALES.  python3 -I .github/direcciones-limpias.py"""
import glob, os, re, sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CRUDA = re.compile(r'\babsoluteString\b|\blocation\.href\b|\bdocument\.URL\b|\b(?:location|u|url|a|e|enlace)\.(?:search|pathname|hash)\b(?!\()|\b(?:nav|tab|navegador|self|padre)\??\.direccion\b(?!\()')
# Las que se quedan en el aparato, o que salen por una puerta que ya limpia (PUERTAS).
LOCALES = {
    'Alma/AlmaApp.swift': 1,
    'Alma/ContentView.swift': 13,
    'Alma/DormirReglas.swift': 1,
    'Alma/EnfoqueReglas.swift': 8,
    'Alma/GiroVista.swift': 2,
    'Alma/GuiaPagina.swift': 4,   # si esta página es la de la guía: se compara en el aparato y no sale
    'Alma/InicioVivoReglas.swift': 1,
    'Alma/Los4AyudaReglas.swift': 1,
    'Alma/EntrarReglas.swift': 1,   # el marco mira si su propia ruta es de entrar: solo sale un sí o un no
    'Alma/Los4EntradaReglas.swift': 1,   # la página mira si su propia ruta es de entrar: solo sale qué paso falta y su recuadro
    'Alma/LlaveAccesoReglas.swift': 1,   # para saber si el aviso es de la página de ahora: solo en memoria
    'Alma/Macro.swift': 9,
    'Alma/ManosAlma.swift': 21,
    'Alma/Navegador.swift': 14,   # la 13.ª y la 14.ª van a MundosGuardados: solo en el teléfono, protegidas con su código
    'Alma/NavegadorIsla.swift': 5,   # la 5.ª: el cuadro de abajo enseña la dirección para reemplazarla
    'Alma/NavegadorVoz.swift': 10,
    'Alma/NotifPush.swift': 2,
    'Alma/PaginaCompleta.swift': 2,
    'Alma/PanelAlma.swift': 1,
    'Alma/PrestamoReglas.swift': 1,
    'Alma/ProcesoMuertoReglas.swift': 2,
    'Alma/PasosPedido.swift': 3,   # la página de cada paso, para volver a pedirla: solo en memoria
    'Alma/PasosPedidoReglas.swift': 1,   # compara dos direcciones sin su ancla: no sale de ahí
    'Alma/SesionAgente.swift': 11,   # la 11.ª (detener) entra a mano(), que la limpia
    'Alma/SesionesVista.swift': 6,   # la 6.ª: el aviso de la llave de acceso compara si es de esta página
    'Alma/TeToca.swift': 1,
    'Alma/TecladoFicha.swift': 1,
    'Alma/TransicionReglas.swift': 1,
    'Alma/VozChicoReglas.swift': 1,
    'Alma/XboxReglas.swift': 3,   # la 3.ª: la página de Xbox a la que se vuelve, dentro de la salida del mismo Xbox
}
# Las puertas: cada salida que ya existe, con su limpieza.
PUERTAS = [
    ('Alma/ManosAlma.swift', 'JSONSerialization.data(withJSONObject: Direcciones.salida(o))'),
    ('Alma/ManosAlma.swift', 'let limpia = Direcciones.texto(donde)'),
    ('Alma/ManosAlma.swift', 'Direcciones.completa(t0.'),
    ('Alma/SesionAgente.swift', 'r = Direcciones.salida(SesionesReglas.conPedidos('),
    ('Alma/SesionAgente.swift', 'Direcciones.completa(t("url"))'),
    ('Alma/SesionAgente.swift', 'Direcciones.limpia(url)])'),
    ('Alma/Macro.swift', 'avisarMacro(Direcciones.texto(t))'),
    ('Alma/Macro.swift', 'pedidos.map { Direcciones.salida($0) }'),
    ('Alma/Macro.swift', 'leccion.map(Direcciones.texto)'),
    ('Alma/VozNativa.swift', 'lectura.map(Direcciones.texto), direccion = Direcciones.limpia(direccion)'),
    ('Alma/PanelAlma.swift', 'Direcciones.limpia(desde)'),
    ('Alma/Mejora.swift', '"url": Direcciones.limpia(url)'),
    ('Alma/NavegadorIsla.swift', 'Los4AyudaReglas.pedido(R.opcion(modo), url: Direcciones.limpia(url)'),
    ('Alma/NavegadorVoz.swift', 'R.paraHub(ops, direccion: Direcciones.limpia, texto: Direcciones.texto)'),
    ('Alma/NavegadorVoz.swift', 'Direcciones.texto(titulo)'),
    ('Alma/NavegadorVozReglas.swift', 'let r = direccion('),
    ('Alma/LecturaPagina.swift', 'let r = Direcciones.salida(r)'),
    ('Alma/Macro.swift', 'enlace: Direcciones.limpia('),
    ('Alma/Navegador.swift', 'jsVolvio(desde: Direcciones.limpia(desde)'),
]


def main():
    malas, cuenta = [], {}
    for ruta in sorted(glob.glob(os.path.join(RAIZ, 'Alma', '**', '*.swift'), recursive=True)):
        rel = os.path.relpath(ruta, RAIZ).replace(os.sep, '/')
        if rel == 'Alma/DireccionReglas.swift':
            continue
        lineas = [(i, l.strip()) for i, l in enumerate(open(ruta, encoding='utf-8'), 1)
                  if CRUDA.search(l) and 'Direcciones.' not in l and not l.strip().startswith(('//', '/*'))]
        if lineas:
            cuenta[rel] = len(lineas)
        if len(lineas) > LOCALES.get(rel, 0):
            malas.append('::error file=%s::Toma la dirección completa en %d líneas y solo %d están revisadas (.github/direcciones-limpias.py). Si va al Hub o al modelo, pásala por Direcciones (DireccionReglas.swift).' % (rel, len(lineas), LOCALES.get(rel, 0)))
            malas += ['    %d: %s' % (i, l[:140]) for i, l in lineas]
    if '--contar' in sys.argv:
        print('\n'.join("    '%s': %d," % x for x in sorted(cuenta.items()))); return 0
    for rel, trozo in PUERTAS:
        if trozo not in open(os.path.join(RAIZ, rel), encoding='utf-8').read():
            malas.append('::error file=%s::Falta «%s»: esa salida limpia sus direcciones (DireccionReglas.swift).' % (rel, trozo))
    print('\n'.join(malas) or 'OK: las direcciones salen limpias')
    return 1 if malas else 0


sys.exit(main())
