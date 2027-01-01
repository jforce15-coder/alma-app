#!/usr/bin/env python3
"""Los únicos cambios que Alma Control le hace a las piezas de skydive-ios (Apache 2.0, sección 4b: los cambios se dicen).

Antes de armarlas:
  1. Patches/quick-launch.rs: la lista de apps que se pueden abrir sale de MandoApps.swift (allá eran tres).
  2. CellUseConnection.swift: la sesión se puede leer (para el botón de inicio) y queda el nombre del último error (diagnóstico).
     Además avisa cuando ya se puede tocar: hasta ahí, lo que tarda es preparar el iPhone.
  3. PhoneConnectionSetup.swift: el reloj de 30 s empieza cuando el iPhone ya está preparado (preparar tiene el suyo).
  4. Scripts/build-glide-pairing.sh: corre preparar-rust.py (preparar el iPhone sin computadora) antes de compilar el Rust.
Después (--despues), en la copia de Device Hub:
  5. DeviceHubCurrentDeviceName.swift: fuera las dos consultas privadas del nombre del iPhone (UIKit y MobileGestalt), que
     App Store Connect rechaza. Queda el nombre público.
  6. DeviceHubClientLive+Mapping.swift: queda el código del error que dio la conexión (de una lista fija, sin datos).
Cada cambio busca su texto exacto y, si no está una sola vez, se detiene: nunca adivina.
    python3 -I adaptar-piezas.py <carpeta de skydive-ios> [--despues]
"""
import os, re, sys

AQUI = os.path.dirname(os.path.abspath(__file__))
MARCA = '// Modificado por Spacio AM para Alma Control (AlmaControl/Herramientas/adaptar-piezas.py).\n'


def cambiar(ruta, cambios):
    with open(ruta, encoding='utf-8') as f:
        s = f.read()
    if s.startswith(MARCA):
        sys.exit(f'{ruta} ya estaba cambiado: borra la carpeta .piezas y empieza de nuevo.')
    for antes, despues in cambios:
        if s.count(antes) != 1:
            sys.exit(f'{ruta}: esperaba una sola vez este texto y está {s.count(antes)}:\n{antes}')
        s = s.replace(antes, despues)
    with open(ruta, 'w', encoding='utf-8') as f:
        f.write(MARCA + s)


def apps():
    with open(os.path.join(AQUI, '..', 'MandoApps.swift'), encoding='utf-8') as f:
        s = f.read()
    lista = re.findall(r'^\s+MandoApp\(numero: (\d+), paquete: "([A-Za-z0-9.-]+)", nombres: \[', s, re.M)
    if not lista or len(lista) != s.count('MandoApp(numero:'):
        sys.exit('MandoApps.swift: un renglón por app, con la forma de los demás.')
    if len({n for n, _ in lista}) != len(lista) or len({p for _, p in lista}) != len(lista):
        sys.exit('MandoApps.swift: hay una app repetida.')
    return lista


def sin_privadas(ruta):
    with open(ruta, encoding='utf-8') as f:
        s = f.read()
    desde, hasta = '    @MainActor\n    private static func privateUIKitName()', '    private static func normalized('
    alias = re.findall(r'    private typealias MobileGestaltCopyAnswer =\n.*\n', s)
    if s.count(desde) != 1 or s.count(hasta) != 1 or len(alias) != 1:
        sys.exit(f'{ruta}: cambió; no sé cómo quitarle las consultas privadas.')
    quitar = s[s.index(desde):s.index(hasta)]
    cambiar(ruta, [(quitar, ''), (alias[0], ''),
                   ('privateName: privateUIKitName() ?? mobileGestaltName(),', 'privateName: nil,')])
    print('Device Hub sin consultas privadas del nombre.')


def con_codigo(ruta):
    # Device Hub junta casi todos los errores en cuatro nombres; para saber qué falló hace falta el de origen.
    cambiar(ruta, [
        ('import DeviceHubPersistence\n', 'import DeviceHubPersistence\nimport os\n\n'
         '/// El código del último error de la conexión: para el diagnóstico de Alma.\n'
         'public enum AlmaCodigo {\n'
         '    private static let guardado = OSAllocatedUnfairLock(initialState: "")\n'
         '    public static var ultimo: String {\n'
         '        get { guardado.withLock { $0 } }\n'
         '        set { guardado.withLock { $0 = newValue } }\n'
         '    }\n'
         '}\n'),
        (') -> DeviceHubError {\n    switch failure.code {\n',
         ') -> DeviceHubError {\n    AlmaCodigo.ultimo = failure.code\n    return switch failure.code {\n'),
    ])
    print('Device Hub dice el código del error.')


def main():
    if len(sys.argv) not in (2, 3) or not os.path.isdir(sys.argv[1]) or sys.argv[2:] not in ([], ['--despues']):
        sys.exit(__doc__)
    if sys.argv[2:]:
        hub = os.path.join(sys.argv[1], '.build/devicehub')
        con_codigo(os.path.join(hub, 'Packages/DeviceHubKit/Sources/DeviceHubTransport/DeviceHubClientLive+Mapping.swift'))
        return sin_privadas(os.path.join(hub, 'Sources/DeviceHubLive/DeviceHubCurrentDeviceName.swift'))
    raiz, lista = sys.argv[1], apps()
    armar = os.path.join(raiz, 'Scripts/build-glide-pairing.sh')
    antes = 'python3 ../../Scripts/enable-quick-launch.py\n'
    with open(armar, encoding='utf-8') as f:
        guion = f.read()
    if guion.count(antes) != 1:
        sys.exit(f'{armar}: cambió; no sé dónde sumar lo nuestro.')
    with open(armar, 'w', encoding='utf-8') as f:
        f.write(guion.replace(antes, antes + '# Modificado por Spacio AM para Alma Control.\n'
                              'python3 -I "$ALMA_PREPARAR_RUST"\n[ -z "${ALMA_SOLO_RUST:-}" ] || exit 0\n'))
    cambiar(os.path.join(raiz, 'Patches/quick-launch.rs'), [
        ('            1 => "com.apple.mobiletimer",\n            2 => "com.spotify.client",\n            3 => "com.apple.Maps",\n',
         ''.join(f'            {n} => "{p}",\n' for n, p in lista)),
        ('assert_eq!(skydive_launch_begin(4), 0);', 'assert_eq!(skydive_launch_begin(9999), 0);'),
    ])
    cambiar(os.path.join(raiz, 'Runtime/Sources/CellUseRuntime/CellUseConnection.swift'), [
        ('    public var state: PhoneConnectionState { setup.state }\n',
         '    public var state: PhoneConnectionState { setup.state }\n'
         '    /// La sesión viva, solo con la pantalla y los toques listos.\n'
         '    public var almaSession: DeviceSession? { setup.state.isReady ? driver.session : nil }\n'
         '    /// El nombre del último error, sin sus datos: para el diagnóstico de Alma.\n'
         '    public static var almaError = ""\n'
         '    public static func almaBorrarError() { almaError = ""; AlmaCodigo.ultimo = "" }\n'
         '    /// El iPhone ya está preparado: lo que sigue es la foto de la pantalla.\n'
         '    public var almaPreparado: (() -> Void)? {\n'
         '        get { driver.almaPreparado }\n'
         '        set { driver.almaPreparado = newValue }\n'
         '    }\n'),
        ('        setup = PhoneConnectionSetup(driver: driver)\n',
         '        setup = PhoneConnectionSetup(driver: driver, maximumFrameAge: 5, preparationTimeout: 420)\n'),
        ('    var onFrame: ((RemoteDisplayFrame) -> Void)?\n    private(set) var session: DeviceSession?\n',
         '    var onFrame: ((RemoteDisplayFrame) -> Void)?\n    var almaPreparado: (() -> Void)?\n    private(set) var session: DeviceSession?\n'),
        ('                        emit?(.inputReady(self.inputReady))\n',
         '                        emit?(.inputReady(self.inputReady))\n'
         '                        if self.inputReady { self.almaPreparado?() }\n'),
        ('        catch { throw PhoneSetupIssue.tunnel }\n',
         '        catch {\n'
         '            let e = error as NSError\n'
         '            CellUseConnection.almaError = "\\(e.domain) \\(e.code)"\n'
         '            throw PhoneSetupIssue.tunnel\n'
         '        }\n'),
        ('        guard let failure = error as? DeviceHubError else { return .failed }\n',
         '        guard let failure = error as? DeviceHubError else {\n'
         '            CellUseConnection.almaError = "\\((error as NSError).domain) \\((error as NSError).code)"\n'
         '            return .failed\n'
         '        }\n'
         '        CellUseConnection.almaError = [Mirror(reflecting: failure).children.first?.label ?? String(describing: failure), AlmaCodigo.ultimo]\n'
         '            .filter { !$0.isEmpty }.joined(separator: " · ")\n'),
    ])
    # La sesión se da por abierta antes de instalar las piezas de Apple (hasta 3 min): con un solo reloj de 30 s se cortaba a la
    # mitad y decía «screenUnavailable» (iPhone de Juan, 1-ene-2027). Lo cuida Pruebas/MandoReloj.
    cambiar(os.path.join(raiz, 'Sources/CellUse/PhoneConnectionSetup.swift'), [
        ('    private let readinessTimeout: Double\n',
         '    private let readinessTimeout: Double\n    private let preparationTimeout: Double\n    private var prepared = false\n'),
        ('                readinessTimeout: Double = 30) {\n', '                readinessTimeout: Double = 30, preparationTimeout: Double = 30) {\n'),
        ('        self.readinessTimeout = readinessTimeout\n',
         '        self.readinessTimeout = readinessTimeout\n        self.preparationTimeout = preparationTimeout\n'),
        ('         maximumFrameAge: Double = 2, readinessTimeout: Double = 30) {\n',
         '         maximumFrameAge: Double = 2, readinessTimeout: Double = 30, preparationTimeout: Double = 30) {\n'),
        ('self.readinessTimeout = readinessTimeout\n    }\n\n    /// Starts the tunnel',
         'self.readinessTimeout = readinessTimeout\n        self.preparationTimeout = preparationTimeout\n    }\n\n    /// Starts the tunnel'),
        ('        frame = nil; inputReady = false; waitingSince = nil\n        publish(.startingTunnel)\n',
         '        frame = nil; inputReady = false; waitingSince = nil; prepared = false\n        publish(.startingTunnel)\n'),
        ('        case .inputReady(let ready): inputReady = ready\n',
         '        case .inputReady(let ready):\n            inputReady = ready\n'
         '            if ready, !prepared { prepared = true; waitingSince = nil }\n'),
        ('            if now() - (waitingSince ?? now()) >= readinessTimeout {\n'
         '                fail(!fresh ? .screenUnavailable',
         '            if now() - (waitingSince ?? now()) >= (prepared ? readinessTimeout : preparationTimeout) {\n'
         '                fail(!prepared ? .connectionLost : !fresh ? .screenUnavailable'),
    ])
    print(f'Piezas adaptadas: {len(lista)} apps.')


if __name__ == '__main__':
    main()
