import Foundation

/// El inicio vivo (Juan, 18-dic-2026: «regresé de la pantalla de ver el avance de Los 4 a la pantalla de inicio… no se mira
/// fluida… se queda con una pantalla en blanco y Alma hasta abajo, y después aparece la animación»).
/// Antes, la pestaña de Alma tenía una sola página: ir del inicio a otra página de Spacio AM (Progreso, Pendientes, el chat…)
/// tiraba el inicio, y volver («‹», el enlace «Volver al inicio» o deslizar) lo cargaba de cero: ~750 KB de página, el
/// círculo del Portal tapando, la roca esperando su «arranque» y la apertura de Alma otra vez.
/// Ahora el inicio queda estacionado, vivo, detrás de la página nueva (su propio WKWebView) y volver lo destapa tal como
/// lo dejaste, en el mismo cuadro: sin carga, sin Portal y sin repetir la apertura. La página nueva va en otra vista.
/// Lógica pura (sin UIKit): Navegador.swift la usa en decidePolicyFor; la prueba es Pruebas/InicioVivo/main.swift.
/// Hub Decisión 138 (docs/decisiones/138-el-inicio-queda-vivo.md).
enum InicioVivoReglas {
    enum Que: Equatable {
        /// Seguir como siempre.
        case nada
        /// Salir del inicio: el inicio se estaciona vivo y la página nueva se abre en otra vista encima.
        case estacionar
        /// Volver al inicio con uno estacionado: se destapa el vivo (instantáneo) y la vista de encima se suelta.
        case revelar
        /// Volver al inicio pidiendo algo (?conv=…, ?prueba=…): se carga ese inicio y el estacionado se suelta.
        case soltar
    }

    /// ¿Es el inicio de Alma (hub.spacioam.com/alma/inicio[.html])? El #fragmento no cuenta.
    static func esInicio(_ u: URL?, inicio: URL) -> Bool {
        guard let u, let h = u.host?.lowercased(), h == inicio.host?.lowercased() else { return false }
        return NavegadorReglas.mismaRuta(inicio.path, u.path)
    }

    /// Lo que hace la pestaña de Alma con una navegación de su página principal.
    /// - desde: la página a la vista · hacia: a dónde va · hayVivo: hay un inicio estacionado.
    /// - pestanaAlma: es la pestaña de Alma (las de navegar no estacionan nada) · marcoPrincipal: no es un iframe.
    /// - metodo: un POST (un formulario) no se mueve de vista · atrasAdelante: el historial de la misma vista se respeta.
    static func decidir(desde: URL?, hacia: URL, inicio: URL, hayVivo: Bool, pestanaAlma: Bool, marcoPrincipal: Bool,
                        metodo: String?, atrasAdelante: Bool) -> Que {
        guard pestanaAlma, marcoPrincipal, let s = hacia.scheme?.lowercased(), s == "http" || s == "https" else { return .nada }
        let haciaInicio = esInicio(hacia, inicio: inicio)
        if hayVivo {
            guard haciaInicio else { return .nada }
            // Volver «tal como lo dejaste» vale para el inicio a secas; un inicio con encargo (?conv=, ?prueba=) se carga.
            return (hacia.query ?? "").isEmpty ? .revelar : .soltar
        }
        guard esInicio(desde, inicio: inicio), !haciaInicio, !atrasAdelante,
              (metodo ?? "GET").uppercased() == "GET" else { return .nada }
        return .estacionar
    }

    /// «‹» en la vista de encima: si ya no tiene historial propio, atrás es el inicio estacionado.
    static func atrasEsInicio(puedeAtras: Bool, hayVivo: Bool) -> Bool { !puedeAtras && hayVivo }

    /// Cuánto dura el fundido neutro al volver (Juan, 18-dic-2026: «que volver al inicio sea inmediato, pero… que no solo
    /// sea ¡pum!»): la página de encima se desvanece sobre el inicio vivo, con las barras quietas. El morph de las barras y la
    /// roca lo diseña Physics and Motion sobre el gancho «alma:volver-inicio» y se decide en banco A/B/C antes de construirse.
    static let fundido = 0.22

    /// Al destapar el inicio estacionado: para la página es volver de la memoria del navegador (bfcache), así que recibe
    /// el mismo «pageshow» con persisted. sa-nav ya sabe qué hacer con él: deshace el portal de salida que dejó
    /// (SANav irA), quita portales colgados, acomoda la roca y revisa si hay versión nueva (SAVersion). Nada repite la apertura.
    /// Antes, el gancho para el morph: «alma:volver-inicio» con de dónde vuelve (desde), dónde estaba la roca de la app
    /// (roca, en puntos de pantalla) y cuánto dura el fundido (ms). La página lo escucha con
    /// addEventListener("alma:volver-inicio", e => e.detail…); hoy nadie lo escucha y no cambia nada a la vista.
    static func jsVolvio(desde: URL?, roca: (x: Double, y: Double)?) -> String {
        var d: [String: Any] = ["desde": desde?.absoluteString ?? "", "ms": Int(fundido * 1000)]
        if let r = roca { d["roca"] = ["x": r.x, "y": r.y] }
        let detalle = (try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        return "(function(){try{window.__almaVolvio=Date.now();"
            + "try{window.dispatchEvent(new CustomEvent(\"alma:volver-inicio\",{detail:" + detalle + "}));}catch(q){}"
            + "var e;try{e=new PageTransitionEvent(\"pageshow\",{persisted:true});}catch(x){e=new Event(\"pageshow\");"
            + "try{Object.defineProperty(e,\"persisted\",{value:true});}catch(y){}}window.dispatchEvent(e);}catch(z){}})();"
    }
}
