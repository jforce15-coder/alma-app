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

    /// Un inicio estacionado más de esto ya no se destapa: se suelta y el inicio se carga como antes (lo tapa el Portal).
    static let vence: TimeInterval = 20 * 60
    /// Con menos memoria física que esto (GB) no se estaciona: dos páginas vivas no caben bien.
    static let memoriaMinimaGB = 3.0
    /// Lo de la sesión de pestaña (sessionStorage) que la vista nueva hereda del inicio. Sin esto, sa-nav (saNavAbre) cree
    /// que se entra de otra app: pone la roca en «bc» y pisa la cookie sa_nav_pos.
    static let claves = ["sa_nav_app", "sa_nav_state", "sa_relogin"]
    static let hostSesion = "hub.spacioam.com"

    /// ¿Es el inicio de Alma (hub.spacioam.com/alma/inicio[.html])? El #fragmento no cuenta.
    static func esInicio(_ u: URL?, inicio: URL) -> Bool {
        guard let u, let h = u.host?.lowercased(), h == inicio.host?.lowercased() else { return false }
        return NavegadorReglas.mismaRuta(inicio.path, u.path)
    }

    /// Un inicio que pide algo: ?conv=… o ?prueba=… en la dirección.
    static func conEncargo(_ u: URL?) -> Bool {
        guard let u, let q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems else { return false }
        return q.contains { $0.name == "conv" || $0.name == "prueba" }
    }

    /// Un #fragmento que abre algo del inicio (#reportes, #ajustes, #ajustes-llaves, #tablero-musica, …-demo). El del portal
    /// de sa-nav («sa_portal=…») no cuenta.
    static func fragmentoConEncargo(_ u: URL) -> Bool {
        let f = u.fragment ?? ""
        return f.split(separator: "&").contains { !$0.isEmpty && !$0.hasPrefix("sa_portal=") }
    }

    /// Lo que hace la pestaña de Alma con una navegación de su página principal.
    /// - desde: la página a la vista · hacia: a dónde va · hayVivo: hay un inicio estacionado (hace estacionadoHace s).
    /// - pestanaAlma: es la pestaña de Alma (las de navegar no estacionan nada) · marcoPrincipal: no es un iframe.
    /// - metodo: un POST (un formulario) no se mueve de vista · atrasAdelante: el historial de la misma vista se respeta.
    /// - cargando: el inicio todavía no terminó de cargar (no se estaciona a medias) · memoriaGB: la del aparato.
    static func decidir(desde: URL?, hacia: URL, inicio: URL, hayVivo: Bool, pestanaAlma: Bool, marcoPrincipal: Bool,
                        metodo: String?, atrasAdelante: Bool, cargando: Bool = false, memoriaGB: Double = 8,
                        estacionadoHace: TimeInterval = 0) -> Que {
        guard pestanaAlma, marcoPrincipal, let s = hacia.scheme?.lowercased(), s == "http" || s == "https" else { return .nada }
        let haciaInicio = esInicio(hacia, inicio: inicio)
        if hayVivo {
            guard haciaInicio else { return .nada }
            // «Tal como lo dejaste» vale para el inicio a secas y reciente; un inicio con encargo, o viejo, se carga.
            if !(hacia.query ?? "").isEmpty || fragmentoConEncargo(hacia) || estacionadoHace > vence { return .soltar }
            return .revelar
        }
        guard esInicio(desde, inicio: inicio), !conEncargo(desde), !haciaInicio, !atrasAdelante, !cargando,
              memoriaGB >= memoriaMinimaGB, (metodo ?? "GET").uppercased() == "GET" else { return .nada }
        return .estacionar
    }

    /// Volver al inicio sin una navegación («‹», deslizar, irAlInicio): destapar, o cargar si el estacionado venció.
    static func volverDestapa(estacionadoHace: TimeInterval) -> Bool { estacionadoHace <= vence }

    /// «‹» en la vista de encima: si ya no tiene historial propio, atrás es el inicio estacionado.
    static func atrasEsInicio(puedeAtras: Bool, hayVivo: Bool) -> Bool { !puedeAtras && hayVivo }

    /// Deslizar desde el borde izquierdo: largo, o corto pero rápido.
    static func bordeVuelve(dx: Double, velocidad: Double) -> Bool { dx > 60 || (dx > 16 && velocidad > 500) }

    /// Cuánto dura el fundido neutro al volver (Juan, 18-dic-2026: «que volver al inicio sea inmediato, pero… que no solo
    /// sea ¡pum!»): la página de encima se desvanece sobre el inicio vivo, con las barras quietas. En el banco A/B/C Juan
    /// eligió B «Quietas, cae»: el fundido sigue para la página de encima y, en el inicio, la roca cae a su lugar (sa-nav,
    /// rocaVuelveCae, con cae: true). Hub Decisión 156 (docs/decisiones/156-volver-quietas-cae.md).
    static let fundido = 0.22

    /// Antes de volver se le pregunta a la página de encima dónde está su roca: en la foto del fundido se le abre un hueco ahí,
    /// para que solo se vea la del inicio, que cae (nunca dos rocas). → JSON {x,y,w,h} en puntos, o null.
    /// La primera roca de sa-nav que se ve (en Progreso va dentro del botón flotante; la conversación tiene la suya), en puntos
    /// de la vista: con zoom de pellizco se corrige con visualViewport. Sin roca: "no".
    static let jsRocaRect = "(function(){try{var L=document.querySelectorAll('#sa-nav-root .san-rock'),v=window.visualViewport,"
        + "k=v?v.scale:1,ox=v?v.offsetLeft:0,oy=v?v.offsetTop:0;for(var i=0;i<L.length;i++){var r=L[i].getBoundingClientRect(),"
        + "s=getComputedStyle(L[i]);if(r.width>0&&r.height>0&&s.visibility!=='hidden'&&+s.opacity>0.05)"
        + "return JSON.stringify({x:(r.left-ox)*k,y:(r.top-oy)*k,w:r.width*k,h:r.height*k});}return 'no';}catch(z){return null;}})()"

    /// Lo que se sabe de la roca de la página de encima.
    enum Roca: Equatable {
        /// Respondió con su lugar (ya agrandado, ver hueco).
        case en(Hueco)
        /// Respondió que no tiene roca: no puede haber dos, la del inicio cae igual.
        case sinRoca
        /// No respondió a tiempo, o falló: la foto va entera y la del inicio no cae.
        case sinRespuesta
    }
    struct Hueco: Equatable { let x: Double, y: Double, w: Double, h: Double }

    /// La respuesta de jsRocaRect (o su error) → Roca.
    static func roca(_ r: Any?, error: Bool = false) -> Roca {
        if error { return .sinRespuesta }
        if let t = r as? String, t == "no" { return .sinRoca }
        if let h = hueco(r) { return .en(Hueco(x: h.x, y: h.y, w: h.w, h: h.h)) }
        return .sinRespuesta
    }

    /// ¿Cae la roca del inicio? Solo si se sabe que la de encima no se va a ver: hay foto con su hueco, o no había roca.
    static func cae(_ r: Roca, conFoto: Bool) -> Bool {
        switch r {
        case .en: return conFoto
        case .sinRoca: return true
        case .sinRespuesta: return false
        }
    }
    /// Cuánto espera volver la respuesta de jsRocaRect (la vista de encima sigue en la ventana: suele tardar unos ms). Si no
    /// llega, se vuelve igual, sin hueco y sin caída.
    static let esperaRoca = 0.08

    /// Lo que respondió jsRocaRect, agrandado para que entren el halo y la sombra de la roca (ROCA.sombras.lejos llega a ~0,3
    /// del diámetro hacia abajo): margen o 0,32 del ancho, lo que sea mayor, y la sombra de más hacia abajo. nil si no vale.
    static func hueco(_ r: Any?, margen: Double = 6) -> (x: Double, y: Double, w: Double, h: Double)? {
        guard let t = r as? String, let d = t.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let x = (o["x"] as? NSNumber)?.doubleValue, let y = (o["y"] as? NSNumber)?.doubleValue,
              let w = (o["w"] as? NSNumber)?.doubleValue, let h = (o["h"] as? NSNumber)?.doubleValue,
              w > 0, h > 0, x.isFinite, y.isFinite, w.isFinite, h.isFinite else { return nil }
        let m = max(margen, 0.32 * w), abajo = 0.12 * h
        return (x - m, y - m, w + 2 * m, h + 2 * m + abajo)
    }

    /// Antes de estacionar se le pregunta al inicio: ¿hay una llamada en la página (AlmaVozAqui)? y su sesión de pestaña.
    static let jsLeer = "(function(){var o={voz:false,ses:{}};try{o.voz=!!(window.AlmaVozAqui&&window.AlmaVozAqui());}catch(e){}"
        + "try{" + (try! String(data: JSONSerialization.data(withJSONObject: claves), encoding: .utf8)!)
        + ".forEach(function(k){var v=sessionStorage.getItem(k);if(v!==null)o.ses[k]=v;});}catch(e){}return JSON.stringify(o);})()"

    /// Lo que respondió jsLeer: con llamada no se estaciona; la sesión, solo las claves conocidas.
    static func leer(_ r: Any?) -> (voz: Bool, ses: [String: String]) {
        guard let t = r as? String, let d = t.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return (false, [:]) }
        let voz = (o["voz"] as? Bool) ?? false
        var ses: [String: String] = [:]
        for (k, v) in (o["ses"] as? [String: Any]) ?? [:] where claves.contains(k) { if let v = v as? String { ses[k] = v } }
        return (voz, ses)
    }

    /// La marca de llegada desde el inicio: sa-nav (saNavAbre) la acepta como «misma app» aunque la carga llegue sin Referer.
    static let marcaDesdeInicio = "sa_nav_desde_inicio"

    /// El guion que la vista nueva corre al empezar cada página: solo en el Hub, y solo si su sesión de pestaña no la tiene.
    /// Siempre deja la marca de llegada desde el inicio.
    static func jsSesion(_ ses: [String: String]) -> String? {
        var l = ses.filter { claves.contains($0.key) }
        l[marcaDesdeInicio] = "1"
        guard !l.isEmpty, let d = try? JSONSerialization.data(withJSONObject: l, options: [.sortedKeys]), let j = String(data: d, encoding: .utf8),
              let h = try? JSONSerialization.data(withJSONObject: [hostSesion]), let hs = String(data: h, encoding: .utf8) else { return nil }
        return "(function(){try{if(" + hs + "[0]!==location.hostname)return;var s=" + j
            + ";for(var k in s)if(sessionStorage.getItem(k)===null)sessionStorage.setItem(k,s[k]);}catch(e){}})();"
    }

    /// Al estacionarse: el inicio se entera (alma-isla devuelve la hora de iOS, la escucha se apaga como al irse).
    static let jsEstacionado = "try{window.dispatchEvent(new CustomEvent(\"alma:estacionado\"));}catch(e){}"

    /// Al destapar el inicio estacionado: el evento propio «alma:volver-inicio» (nunca un pageshow falso: haría que
    /// SAVersion bajara el inicio entero en cada vuelta). sa-nav lo escucha: deshace su portal de salida, acomoda la roca,
    /// pide Pendientes y Notificaciones ya y revisa la versión con su tope de 3 min; la isla y Los 4 se ponen al día.
    /// Es también el gancho del morph: de dónde vuelve (desde), dónde estaba la roca de la app (roca, en puntos) y cuánto
    /// dura el fundido (ms). cae: la foto ya tapa la roca de la página de encima; la del inicio cae a su lugar (B «Quietas,
    /// cae», Hub Decisión 156). Sin cae, la roca del inicio queda quieta.
    static func jsVolvio(desde: URL?, roca: (x: Double, y: Double)?, cae: Bool = false) -> String {
        var d: [String: Any] = ["desde": desde?.absoluteString ?? "", "ms": Int(fundido * 1000)]
        if let r = roca { d["roca"] = ["x": r.x, "y": r.y] }
        if cae { d["cae"] = true }
        let detalle = (try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        return "(function(){try{window.__almaVolvio=Date.now();"
            + "window.dispatchEvent(new CustomEvent(\"alma:volver-inicio\",{detail:" + detalle + "}));}catch(z){}})();"
    }
}
