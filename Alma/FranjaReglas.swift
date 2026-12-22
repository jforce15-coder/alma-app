import CoreGraphics

/// La franja invisible del inicio: deslizar hacia abajo desde arriba trae la barra para escribir una dirección.
/// Vive en la zona de la hora (la barra de estado), nunca encima de los botones de arriba de la página (Pendientes,
/// Notificaciones, Archivos, Navegador, Ajustes). La página los pone en top = max(14, arriba + 6) y su zona de toque empieza
/// 2 pt antes (alma/inicio.html, js/sa-nav.js del Hub). Antes la franja iba debajo de la hora y tapaba la mitad de arriba de
/// esos botones: el toque se perdía (Juan, 3-dic-2026: «esa sección es difícil de presionar»).
/// Los 4 en la isla (Hub specs/2026-12-14-los-4-en-la-isla; Juan eligió «B · Isla anfitriona» el 14-dic-2026): en esta
/// misma zona viven Los 4 y sus avisos (la isla de Alma, js/alma-isla.js del Hub). La franja ya no se queda con todo: un
/// toque corto pasa a la página (gesto → .toque) y solo el deslizar hacia abajo trae la barra. En el iPhone, mientras la
/// isla está crecida con un aviso, la página pide esconder la hora de iOS (Puente «isla»; ocultaHora). Decisión 058 del Hub
/// (docs/decisiones/058-los-4-en-la-isla.md).
/// Lógica pura: la prueba Pruebas/FranjaArriba.
enum FranjaReglas {
    /// Dónde empieza (desde el borde de la pantalla) la zona de toque de los botones de arriba de la página.
    static func botonesDesde(arriba: CGFloat) -> CGFloat { max(14, arriba + 6) - 2 }

    /// Alto de la franja, medido desde el borde de la pantalla: toda la zona de la hora, con 4 pt de aire antes de los botones.
    static func alto(arriba: CGFloat) -> CGFloat { max(0, min(max(arriba, 20), botonesDesde(arriba: arriba) - 4)) }

    /// Lo que hace un gesto que empezó en la franja.
    enum Gesto: Equatable { case barra, toque, nada }

    /// Hasta cuánto se puede mover el dedo y seguir siendo un toque (pt).
    static let toqueMax: CGFloat = 10
    /// Cuánto hay que bajar para traer la barra (pt): lo de siempre.
    static let barraMin: CGFloat = 30

    /// Deslizar hacia abajo (más abajo que de lado) trae la barra; un toque corto (casi sin moverse) pasa a la página;
    /// cualquier otra cosa no hace nada.
    static func gesto(dx: CGFloat, dy: CGFloat) -> Gesto {
        if dy > barraMin && dy >= abs(dx) { return .barra }
        if (dx * dx + dy * dy).squareRoot() <= toqueMax { return .toque }
        return .nada
    }

    /// El toque llega a la página solo si la página llega hasta arriba (el inicio y la prueba, PantallaPropiaReglas.hastaArriba:
    /// ahí empieza en el borde de la pantalla y sus coordenadas son las de la franja). En las demás empieza debajo de la hora.
    static func pasaToque(_ g: Gesto, hastaArriba: Bool) -> Bool { g == .toque && hastaArriba }

    /// El JavaScript que hace el toque en la página: el elemento que está en ese punto recibe un click que sube a sus padres
    /// (también si es un dibujo SVG, que no tiene .click()); si no hay nada ahí, nada.
    static func jsToque(x: CGFloat, y: CGFloat) -> String {
        let fx = Double(x).isFinite ? Double(x) : 0, fy = Double(y).isFinite ? Double(y) : 0
        return "(function(x,y){var e=document.elementFromPoint(x,y);if(e)e.dispatchEvent(new MouseEvent('click',{bubbles:true,cancelable:true,clientX:x,clientY:y,view:window}));})(\(Int(fx.rounded())),\(Int(fy.rounded())))"
    }

    /// Esconder la hora de iOS: solo si la página lo pide, en el inicio y en el iPhone. En el iPad nunca (allí la isla cabe en
    /// la franja y esconder la barra de estado cambiaría la zona segura y movería toda la página).
    static func ocultaHora(pedida: Bool, enInicio: Bool, esIpad: Bool) -> Bool { pedida && enInicio && !esIpad }

    /// Una pantalla de la app tapa el inicio (Hub Decisión 142, docs/decisiones/142-o-los-4-o-el-texto.md; Juan, 18-dic-2026:
    /// «la isla se puso de repente borrosa… Los 4 pasaron como a un layer atrás… quedaban atrás de la hora»). Una hoja
    /// (Progreso) o una pantalla de vidrio (Sesiones de Los 4) deja la página debajo: su isla y Los 4 se veían borrosos o
    /// se iban atrás con la hoja, con la hora de iOS encima. Tapada, la página apaga su isla (AlmaIsla.tapada) y al
    /// destaparse la vuelve a poner y manda la hora otra vez. Solo en el inicio (donde vive la isla de la página).
    static func tapada(presentada: Bool, enInicio: Bool) -> Bool { presentada && enInicio }

    /// El JavaScript que se lo dice a la página (sin la isla, no hace nada).
    static func jsTapada(_ t: Bool) -> String { "window.AlmaIsla&&AlmaIsla.tapada&&AlmaIsla.tapada(\(t ? "true" : "false"))" }

    /// Las pantallas propias de la app que tapan el inicio (sin sondeo: sale de lo que la app ya presenta, Hub Decisión 142).
    /// propias: las de ContentView; otras: las que anotan las demás (PantallasEncima: Progreso, el Xbox). Una alerta, el menú
    /// de compartir o un menú contextual no cuentan (no son pantallas: no se anotan).
    static func encima(propias: [Bool], otras: Set<String>) -> Bool { propias.contains(true) || !otras.isEmpty }
}
