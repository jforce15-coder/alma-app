import UIKit
import WebKit

extension Notification.Name {
    /// Alma usó sus manos en el navegador (ManosAlma): la pantalla de la llamada se baja para que Juan vea la página.
    static let manosAlma = Notification.Name("alma.manos")
}

/// Manos de Alma (navegador), #396 T3: durante la llamada, Alma maneja el navegador de la app con herramientas de cliente
/// (VozNativa.herramientaCliente): leer_pagina, senalar, tocar, escribir, bajar y abrir. Idea de Atticus («Draw on screen»
/// y el trabajo web en su propia ventana): se lee la página como una lista de elementos con número (que vive en el mundo de la app, no en la página), se
/// marca dónde tocar con un círculo durazno, paso a paso, y se actúa dentro del navegador de Alma, nunca en otra app.
/// · Lo que compra, paga, envía, borra o confirma no se toca: vuelve { necesita_permiso, que } y Alma le pregunta a Juan.
///   El sí vale solo para ese elemento, en esa página y por 2 minutos (la segunda llamada trae confirmado: true).
/// · Contraseñas y tarjetas: nunca se escriben; las escribe Juan.
/// · Después de actuar se dice qué cambió (página, título, aviso) o «no pude confirmar el resultado».
/// El JS corre en su propio mundo (WKContentWorld.defaultClient): la página no lo ve ni lo puede cambiar. Los números de
/// los elementos viven en ese mundo (no en la página): un sitio no ve marcas de Alma en su HTML.
/// Modos (Hub #773; reglas puras en NavegadorReglas.swift):
/// · Guiado: senalar un paso a la vez y mostrar_dato (la tarjeta de datos para copiar, que se queda aunque se cuelgue).
/// · Control: tocar, escribir y bajar, una acción a la vez, con una pausa humana antes de cada una y un tope por sitio.
/// · Pausa de privacidad: con una contraseña, un código, una tarjeta o un captcha a la vista, nada lee ni actúa; responde
///   te_toca y Alma le dice a Juan «te toca a ti».
/// Ideas de Obscura (24-nov-2026, LecturaPagina.swift): leer_pagina trae el texto principal tipo Readability y los formularios;
/// abrir ya trae el comienzo del texto; antes de tocar o escribir, y después, se espera a que la página esté de verdad lista.
final class ManosAlma {
    static let shared = ManosAlma()
    weak var nav: Navegador?
    static let herramientas: Set<String> = ["leer_pagina", "senalar", "tocar", "escribir", "bajar", "abrir", "mostrar_dato", "macro"]
    /// Modo control: una acción a la vez y un tope por sitio (NavegadorReglas.Tope), para que ninguna página vea una ráfaga.
    private var ocupada = false
    private var tope = NavegadorReglas.Tope()
    /// El permiso que Alma pidió (necesita_permiso): vale para ese elemento, en esa página, por 2 minutos.
    private var permiso: (id: String, url: String, sello: String, hasta: Date)?

    /// Para la ficha de la llamada: qué tiene abierto el navegador (las reglas de Alma están en el Hub, voz.js).
    var ficha: String {
        guard let nav, UIApplication.shared.applicationState == .active else { return "" }
        if nav.enInicio { return "NAVEGADOR DE ALMA: está en el inicio, sin página abierta. Si Juan te pide abrir o buscar algo en una página, usa abrir." }
        let ve = nav.dondeVe
        let donde = ve.titulo.isEmpty ? ve.direccion : "«" + ve.titulo + "» (" + ve.direccion + ")"
        let limpia = Direcciones.texto(donde)
        let ahora: String = nav.privada.map { " AHORA: " + $0.paraAlma } ?? ""
        let manos = "NAVEGADOR DE ALMA: Juan tiene abierta " + limpia + ". Tus manos (leer_pagina, senalar, tocar, escribir, bajar, abrir, mostrar_dato) trabajan ahí. "
        return manos + ManosAlma.modos + ahora + (Macro.shared.ensenando ? " " + MacroReglas.fichaEnsenar : "")
    }

    /// Los modos del navegador, para la ficha (solo cuando hay navegador; no gasta el prompt fijo de la voz).
    static let modos: String = "MODOS: GUIADO si Juan pregunta cómo hacer algo o está perdido: senalar un paso a la vez y, si tiene que poner un dato "
        + "(un número de reserva, un correo, una dirección), mostrar_dato para que lo copie y pegue; la tarjeta y la marca se quedan aunque la llamada termine. "
        + "CONTROL si te pide hacerlo tú: tocar, escribir y bajar, una cosa a la vez, y narra en corto. "
        + "Si una herramienta responde te_toca (contraseña, código, tarjeta o «soy humano»), tú no ves esa pantalla: dile «te toca a ti» y espera su «listo». "
        + "Si responde pausa_sitio, la página no quiere prisa: dile que vas despacio para que no lo bloqueen."
        // Hub #908: Alma decía «ahora lo veo» sin ninguna lectura de la pantalla (con Juan pagando en su banco).
        // La Macro (Macro.swift; Juan, 7-dic-2026): el recorrido repetido sigue sin llamada.
        + " MACRO si Juan te pide repetir lo mismo en muchas páginas (todos los pedidos de un mes): pídele que baje la lista hasta ver todo lo que hay que "
        + "recorrer y toque el botón Macro de Find by ALMA; él te enseña haciéndolo una vez y tú miras («JUAN TOCÓ…»; macro con accion: leccion te lo repite). "
        + "Al terminar llamas macro con accion: empezar; la app sigue sola aunque cuelgue y guarda cada página."
        + " Solo VES la página con lo que devuelve leer_pagina o con «LO QUE SE VE EN LA PANTALLA»: sin una de las dos, nunca digas que la ves ni lo que hay en ella."

    /// Corre una herramienta y siempre contesta (texto JSON, ¿es error?): Alma nunca se queda esperando.
    func correr(_ nombre: String, _ p: [String: Any], _ fin: @escaping (String, Bool) -> Void) {
        guard UIApplication.shared.applicationState == .active else {
            fin(ManosAlma.json(["error": "Juan no tiene la pantalla a la vista (teléfono bloqueado): no puedo usar Find by ALMA. Díselo por voz."]), true); return
        }
        guard let nav else { fin(ManosAlma.json(["error": "Find by ALMA no está listo."]), true); return }
        NotificationCenter.default.post(name: .manosAlma, object: nil)
        if nombre == "mostrar_dato" { mostrarDato(p, fin); return }
        // La Macro (Macro.swift): Alma la empieza en la llamada y la app sigue sola, aunque Juan cuelgue.
        if nombre == "macro" { Macro.shared.herramienta(p, fin); return }
        if Macro.shared.ensenando, NavegadorReglas.actuan.contains(nombre) || nombre == "abrir" {
            fin(ManosAlma.json(["espera": true, "instruccion": "Juan te está enseñando la macro: no toques la página, él la maneja. Mira y escucha; puedes usar leer_pagina."]), false); return
        }
        if Macro.shared.estado == .corriendo, nombre != "leer_pagina" {
            fin(ManosAlma.json(["espera": true, "instruccion": "Hay un recorrido (macro) en marcha en Find by ALMA: no toco la página mientras tanto. Dile a Juan cómo va (macro con accion: estado) o páralo (accion: parar)."]), false); return
        }
        // Pausa de privacidad: con una contraseña, un código, una tarjeta o un captcha a la vista, nada lee ni actúa.
        if let m = nav.privada { fin(ManosAlma.teToca(m), false); return }
        if nombre == "abrir" {
            // Cambiar de página puede perder una llave que se enseña una sola vez: se le pregunta a la página en el momento.
            nav.siDejaSalir { sale in
                if sale { self.abrir(ManosAlma.texto(p["url"]), fin) } else { fin(ManosAlma.teToca(.llave), false) }
            }
            return
        }
        guard !nav.enInicio else {
            fin(ManosAlma.json(["sin_pagina": true, "motivo": "Find by ALMA está en el inicio, sin página abierta. Usa abrir con la dirección o con lo que hay que buscar."]), false); return
        }
        if NavegadorReglas.actuan.contains(nombre) { conRitmo(nombre, p, fin); return }
        hacer(nombre, p, fin)
    }

    /// Modo control: una acción a la vez, el tope por sitio y una pausa al azar antes de actuar (como una persona).
    /// Las páginas de Spacio AM no tienen tope.
    private func conRitmo(_ nombre: String, _ p: [String: Any], _ fin: @escaping (String, Bool) -> Void) {
        guard !ocupada else {
            fin(ManosAlma.json(["espera": true, "instruccion": "Todavía estoy terminando lo anterior en la página. Espera un momento y vuelve a intentar."]), false); return
        }
        let host = nav?.web.url?.host?.lowercased() ?? ""
        if !(host == "spacioam.com" || host.hasSuffix(".spacioam.com")), let falta = tope.pedir(host, ahora: Date()) {
            let s = Int(falta.rounded(.up))
            fin(ManosAlma.json(["pausa_sitio": true, "segundos": s,
                                "instruccion": "Voy despacio en esta página para que no bloqueen a Juan (muchas acciones seguidas). Díselo en una frase y vuelve a intentar en \(s) segundos."]), false)
            return
        }
        ocupada = true
        DispatchQueue.main.asyncAfter(deadline: .now() + NavegadorReglas.pausa(nombre, azar: Double.random(in: 0...1))) { [weak self] in
            guard let self else { return }
            // Antes de actuar, la página tiene que estar de verdad lista (idea de Obscura, LecturaPagina.swift): red quieta,
            // DOM quieto y sin ruedas de «cargando». Al tope se actúa igual y la respuesta lo dice.
            self.esperarLista(tope: NavegadorReglas.topeActuar) { [weak self] lista in
                guard let self else { return }
                // Durante la pausa (o la espera) pudo aparecer una contraseña o un captcha.
                if let m = self.nav?.privada { self.ocupada = false; fin(ManosAlma.teToca(m), false); return }
                self.hacer(nombre, p) { [weak self] r, e in self?.ocupada = false; fin(ManosAlma.conNota(r, lista), e) }
            }
        }
    }

    private func hacer(_ nombre: String, _ p: [String: Any], _ fin0: @escaping (String, Bool) -> Void) {
        // Si el JS ve una contraseña, un código o un captcha que la app aún no sabía, responde te_toca: se completa aquí.
        let fin: (String, Bool) -> Void = { r, e in
            if r.contains("\"te_toca\""), let d = r.data(using: .utf8), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
               let m = NavegadorReglas.Motivo(rawValue: o["motivo"] as? String ?? "") { fin0(ManosAlma.teToca(m), false); return }
            fin0(r, e)
        }
        let id = ManosAlma.texto(p["id"])
        switch nombre {
        case "leer_pagina":   // si la página todavía carga, un momento (hasta 3 s) para no leerla a medias
            esperarLista(tope: 3) { [weak self] _ in
                self?.js("leer", ["para": ManosAlma.texto(p["para"])]) { r in fin(r.map(ManosAlma.json) ?? ManosAlma.sinRespuesta, r == nil) }
            }
        case "senalar":
            js("senalar", ["id": id, "texto": ManosAlma.texto(p["texto"])]) { r in fin(r.map(ManosAlma.json) ?? ManosAlma.sinRespuesta, r == nil || r?["error"] != nil) }
        case "escribir":
            let enter = ManosAlma.si(p["enter"])
            js("escribir", ["id": id, "texto": ManosAlma.texto(p["texto"]), "enter": enter]) { [weak self] r in
                guard let r else { fin(ManosAlma.sinRespuesta, true); return }
                // Con Enter puede cambiar la página (una búsqueda): se espera y se dice qué cambió.
                if enter, (r["ok"] as? Bool) == true, r["nota"] == nil, let self { self.resultado(r, fin); return }
                fin(ManosAlma.json(r), r["error"] != nil)
            }
        case "bajar":
            js("bajar", ["cuanto": ManosAlma.texto(p["cuanto"])]) { r in fin(r.map(ManosAlma.json) ?? ManosAlma.sinRespuesta, r == nil) }
        case "tocar":
            tocar(id, confirmado: ManosAlma.si(p["confirmado"]), fin)
        default:
            fin(ManosAlma.json(["error": "Esta herramienta no existe en la app."]), true)
        }
    }

    /// Te toca a ti: la respuesta de la pausa de privacidad (sin nada de la pantalla).
    static func teToca(_ m: NavegadorReglas.Motivo) -> String {
        json(["te_toca": true, "motivo": m.rawValue, "instruccion": m.paraAlma])
    }

    /// Modo guiado: el dato para copiar y pegar va a la tarjeta de datos, encima del navegador (GuiaNavegador.swift). Se queda
    /// aunque la llamada termine; Juan la cierra. Nunca contraseñas, códigos ni tarjetas.
    private func mostrarDato(_ p: [String: Any], _ fin: @escaping (String, Bool) -> Void) {
        let etiqueta = ManosAlma.texto(p["etiqueta"]).trimmingCharacters(in: .whitespacesAndNewlines)
        let valor = ManosAlma.texto(p["valor"]).trimmingCharacters(in: .whitespacesAndNewlines)
        if LlavesReglas.hay(etiqueta + ": " + valor) {
            fin(ManosAlma.json(["rechazado": true, "motivo": "Parece una llave: no va en la tarjeta. Que Juan la copie de la página."]), false); return
        }
        if let no = TarjetaDatos.shared.mostrar(etiqueta: etiqueta.isEmpty ? "Dato" : etiqueta, valor: valor) {
            fin(ManosAlma.json(["rechazado": true, "motivo": no]), false); return
        }
        fin(ManosAlma.json(["ok": true, "que": "Puse «" + (etiqueta.isEmpty ? "Dato" : etiqueta) + "» en la tarjeta para copiar: Juan la toca y se copia. Se queda aunque cuelgues."]), false)
    }

    private func tocar(_ id: String, confirmado: Bool, cerrados: [String] = [], _ fin: @escaping (String, Bool) -> Void) {
        let url = nav?.direccion ?? ""
        let vale = confirmado && permiso.map { $0.id == id && $0.url == url && $0.hasta > Date() } == true
        js("tocar", ["id": id, "confirmado": vale, "sello": vale ? permiso?.sello ?? "" : ""]) { [weak self] r in
            guard let self else { return }
            guard var r else { fin(ManosAlma.sinRespuesta, true); return }
            // Un aviso tapaba y se saltó solo (AvisosReglas): se espera a que se vaya y se vuelve a tocar.
            if let c = r["aviso_cerrado"] as? String, cerrados.count < AvisosReglas.reintentosMax {
                DispatchQueue.main.asyncAfter(deadline: .now() + AvisosReglas.esperaS) {
                    self.tocar(id, confirmado: confirmado, cerrados: cerrados + [c], fin)
                }
                return
            }
            let ya = AvisosReglas.frase(cerrados)
            if !ya.isEmpty { r["que"] = ya + " " + ((r["que"] as? String) ?? "") }
            if (r["necesita_permiso"] as? Bool) == true {
                self.permiso = (id, url, r["sello"] as? String ?? "", Date().addingTimeInterval(120)); r["sello"] = nil
                r["instruccion"] = (confirmado ? "Ese sí no vale para esto (otro elemento, otra página o pasó mucho tiempo). " : "No lo toqué. ")
                    + "Pregúntale a Juan por voz, en una frase, si lo haces (di qué es y en qué fila). Solo si dice que sí, llama tocar con el mismo id y confirmado: true."
                fin(ManosAlma.json(r), false); return
            }
            self.permiso = nil
            guard (r["ok"] as? Bool) == true else { fin(ManosAlma.json(r), true); return }
            self.resultado(r, fin)
        }
    }

    /// Después de tocar (o de Enter): espera a que la página reaccione y esté lista, y dice qué cambió, o que no se pudo confirmar.
    /// El primer segundo siempre se espera: lo que la página pide al tocar todavía no se ve como petición hasta que termina.
    private func resultado(_ r: [String: Any], _ fin: @escaping (String, Bool) -> Void) {
        let inicio = Date()
        var o = r; o["antes"] = nil
        let antes = r["antes"] as? [String: Any] ?? [:]
        esperarLista(tope: NavegadorReglas.topeDespues, minimo: 1) { [weak self] lista in
            if case .tope(let porque) = lista { o["nota_pagina"] = "La página no terminó de estar lista (" + porque + ")." }
            guard let self else { return }
            self.js("estado", [:]) { e in
                // Lo que siguió es de Juan: de esa pantalla no sale ni el título.
                if let m = self.nav?.privada ?? NavegadorReglas.motivo(de: e) {
                    fin(ManosAlma.teToca(m), false); return
                }
                let (titulo, url) = NavegadorReglas.donde(e, titulo: e?["titulo"] as? String, url: e?["url"] as? String ?? self.nav?.web.url?.absoluteString)
                guard NavegadorReglas.comprobada(e) else {
                    o["resultado"] = NavegadorReglas.fraseSinComprobar + " Díselo a Juan así."
                    o["ahora"] = ["titulo": titulo, "url": url]
                    fin(ManosAlma.json(o), false); return
                }
                let aviso = e?["aviso"] as? String ?? ""
                var cambio: [String] = []
                if let u0 = antes["url"] as? String, u0 != url { cambio.append("La página cambió a «" + titulo + "» (" + url + ").") }
                else if let t0 = antes["titulo"] as? String, t0 != titulo { cambio.append("El título ahora es «" + titulo + "».") }
                if !aviso.isEmpty && aviso != (antes["aviso"] as? String ?? "") { cambio.append("Aviso en la página: «" + aviso + "».") }
                if let l = r["luego"] as? String { cambio.append("El elemento " + l + ".") }
                // La página quiso abrir su propia app y el Navegador la frenó: Alma se entera (Juan, 7-dic-2026, PedidosYa).
                if let f = Navegador.frenada, f.t >= inicio.addingTimeInterval(-1), Date().timeIntervalSince(f.t) <= 4 + NavegadorReglas.topeDespues {
                    cambio.append(NavegadorReglas.fraseFrenada(esquema: f.esquema)); Navegador.frenada = nil
                }
                if cambio.isEmpty, let f = e?["firma"] as? String, let f0 = antes["firma"] as? String, f != f0 {
                    cambio.append("Algo cambió en la página (apareció o se movió algo); usa leer_pagina si necesitas saber qué.")
                }
                o["resultado"] = cambio.isEmpty ? "No pude confirmar el resultado: la página se ve igual. Díselo a Juan así." : cambio.joined(separator: " ")
                o["ahora"] = ["titulo": titulo, "url": url]
                fin(ManosAlma.json(o), false)
            }
        }
    }

    /// Abre una dirección (o busca en Google) en el navegador de Alma. Solo páginas web: nada de javascript:, file: ni data:.
    private func abrir(_ t0: String, _ fin: @escaping (String, Bool) -> Void) {
        guard let t = Direcciones.completa(t0.trimmingCharacters(in: .whitespacesAndNewlines)) else { fin(ManosAlma.json(["error": Direcciones.noLaTengo]), true); return }
        guard !t.isEmpty else { fin(ManosAlma.json(["error": "Falta la dirección o lo que hay que buscar."]), true); return }
        if let s = URL(string: t)?.scheme?.lowercased(), t.contains("://") || ["javascript", "data", "file", "blob", "about"].contains(s), !["http", "https"].contains(s) {
            fin(ManosAlma.json(["error": "Solo abro páginas web (http o https)."]), true); return
        }
        guard let nav else { fin(ManosAlma.sinRespuesta, true); return }
        permiso = nil
        nav.abrir(texto: t)
        // Se espera a que esté de verdad lista (hasta 10 s) y se manda ya lo principal de la página: Alma no tiene que pedir
        // leer_pagina para saber qué abrió (con la pausa de privacidad no va nada de la página).
        esperarLista(tope: NavegadorReglas.topeAbrir, minimo: 0.6) { [weak self] lista in
            guard let self else { return }
            let web = self.nav?.web
            var o: [String: Any] = ["ok": true, "que": "Abrí la página en Find by ALMA.",
                                    "ahora": ["titulo": "", "url": ""]]
            if case .tope(let porque) = lista { o["nota"] = "No terminó de cargar (" + porque + "); espera un momento antes de leer_pagina." }
            let teToca: (NavegadorReglas.Motivo) -> Void = { m in
                o["ahora"] = ["url": self.nav?.sitio ?? ""]; o["te_toca"] = true; o["motivo"] = m.rawValue; o["instruccion"] = m.paraAlma
                fin(ManosAlma.json(o), false)
            }
            if let m = self.nav?.privada { teToca(m); return }
            self.js("leer", ["para": ""]) { r in
                if let m = NavegadorReglas.motivo(de: r) { teToca(m); return }
                let ve = NavegadorReglas.donde(r, titulo: web?.title, url: web?.url?.absoluteString)
                o["ahora"] = ["titulo": ve.titulo, "url": ve.url]
                if !NavegadorReglas.comprobada(r) { o["nota_lectura"] = NavegadorReglas.fraseSinComprobar }
                if let r, r["te_toca"] == nil, r["error"] == nil {
                    let x = (r["texto"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !x.isEmpty { o["resumen"] = String(x.prefix(700)) + (x.count > 700 ? "…" : "") }
                    o["elementos"] = r["total"]
                    o["nota_lectura"] = "Es solo el comienzo del texto. Para botones, campos y números, usa leer_pagina."
                }
                fin(ManosAlma.json(o), false)
            }
        }
    }

    /// Corre el JS de las manos en la página (su propio mundo) y devuelve lo que contestó.
    func js(_ cmd: String, _ args: [String: Any], intento: Int = 0, _ fin: @escaping ([String: Any]?) -> Void) {
        var args = args; args["libre"] = nav?.privadaLiberada ?? false   // «Listo» en «Te toca a ti» (solo esa página)
        guard let web = nav?.web, let d = try? JSONSerialization.data(withJSONObject: args), let a = String(data: d, encoding: .utf8) else { fin(nil); return }
        if !MundoReglas.soloMiran.contains(cmd) { nav?.actuoAgente() }   // lo que abra esta orden no es de la persona
        let codigo = ManosAlma.prologo + ManosAlma.script + "\n;window.__almaManos('" + cmd + "', " + a + ");"
        web.evaluateJavaScript(codigo, in: nil, in: .defaultClient) { r in
            var o: [String: Any]?
            if case .success(let v) = r, let s = v as? String, let d = s.data(using: .utf8) {
                o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
            }
            if NavegadorReglas.reintentaDetector(o, intento: intento) {
                DispatchQueue.main.asyncAfter(deadline: .now() + NavegadorReglas.esperaDetector) { self.js(cmd, args, intento: intento + 1, fin) }
                return
            }
            fin(o)
        }
    }

    static let sinRespuesta = json(["error": "La página no contestó (quizá está cargando). No pude confirmar el resultado."])
    /// Todo lo que contestan las manos y la Macro sale por aquí, con las direcciones ya limpias (DireccionReglas).
    static func json(_ o: [String: Any]) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: Direcciones.salida(o)), let s = String(data: d, encoding: .utf8) else { return "{}" }
        return s
    }
    /// ElevenLabs puede mandar un número como número o como texto.
    static func texto(_ v: Any?) -> String {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }
    static func si(_ v: Any?) -> Bool {
        if let b = v as? Bool { return b }
        if let s = v as? String { return ["true", "si", "sí", "1"].contains(s.lowercased()) }
        return false
    }

    /// El JS de las manos (probado aparte con una página de ejemplo): leer, senalar, tocar, escribir, bajar, estado.
    /// Lo que va antes del script de las manos, en el mismo mundo: el detector de privacidad y el que salta avisos (con la
    /// instrucción para el agente, de una sola fuente: AvisosReglas).
    static var prologo: String {
        Navegador.jsPrivada + DelicadoReglas.js + AvisosReglas.js + "\n;var AVISO_INSTRUCCION = " + ManosAlma.json(["t": AvisosReglas.instruccion]) + ".t;\n"
    }
    static let script = #"""
(function(){
  if (window.__almaManos) return;
  var CORAL = '#E9826A';
  /* Lo que compra, paga, envía, borra o confirma: nunca se toca sin el sí de Juan. */
  var RIESGO = /\b(comprar|compra|compralo|cómpralo|pagar|pago|paga|enviar|envíar|envía|envialo|envíalo|mandar|send|submit|checkout|check out|order|ordenar|delete|borrar|eliminar|quitar cuenta|confirmar|confirm|buy|purchase|pay|payment|transferir|transfer|donar|donate|publicar|publish|reservar|book now|suscribirme|subscribe|place order|finalizar compra)\b/i;
  /* Ver un pedido, una factura o un recibo solo lee (Juan, 7-dic-2026: PedidosYa «order-details» salía con ⚠ y Alma no tocaba los pedidos). */
  var LEER_URL = /(order-?details?|orders?-?history|my-?orders|mis-?pedidos|\/orders?\/?(\?|#|$)|\/orders?\/\d+\/?(\?|#|$)|invoice|factura|receipt|recibo)/i;
  var SENSIBLE = /(card|tarjeta|cvv|cvc|csc|cc-?num|cc-?exp|security.?code|c[oó]digo de seguridad|contraseña|password|passwd|\bclave\b|\bpin\b|iban|routing|one.?time|\botp\b|2fa|verification.?code|c[oó]digo de verificaci[oó]n|passcode)/i;
  /* Un código que llega o que recupera, y las palabras de una billetera (las del pedido del Hub: PIDE_CODIGO_ en pideclaro.js). Sobre voces(). */
  var DE_UNA_VEZ = new RegExp('\\b(?:' + [
    'otc|otp\\w*|totp|2fa|mfa|two ?(?:factor|step)|2 ?step|(?:dos|doble|segundo) (?:factor|factores|pasos)|autenticador|authenticator|one ?time|(?:un )?solo uso|uso unico|single use',
    'codigos? (?:(?:de|del|por|para|en|el|la|tu|su|un|que|te|se|me) ){0,3}(?:verific\\w*|segur\\w*|acces\\w*|confirm\\w*|autentic\\w*|recuper\\w*|respaldo|entra\\w*|ingres\\w*|inici\\w*|unico|temporal|whatsapp|correo|email|telefono|celular|dispositivo|lleg\\w*|envi\\w*|mand\\w*|recib\\w*|[4-9]|cuatro|seis|ocho)',
    '(?:verification|verify|security|log ?in|sign ?in|access|authentication|auth|confirmation|recovery|backup|reset|temporary|device|text(?:ed)?|emailed|sms) (?:codes?|pins?)|(?:recovery|backup|reset) keys?|(?:llaves?|claves?) de (?:recuperacion|respaldo)|magic link|enlace magico',
    '(?:[4-9]|cuatro|seis|ocho|four|six|eight) (?:digitos?|cifras?|numeros|digits?)',
    '(?:seed|recovery|secret|backup|mnemonic|wallet) (?:phrases?|words?)|mnemonics?|mnemonic[oa]s?|passphrases?|semillas?|seeds?|frases? (?:de |tu )?(?:semilla|secreta|recuperacion|respaldo|seguridad|billetera)|palabras? (?:de )?(?:recuperacion|secretas?|respaldo|semilla|seguridad)|(?:12|24|doce|veinticuatro|twelve) (?:palabras|words)|private ?keys?|(?:claves?|llaves?) privadas?'
  ].join('|') + ')\\b');
  /* «Código» a secas, en un campo de un renglón: es de los de arriba, salvo que algo del campo diga que es de otra cosa. */
  var CODIGO_SOLO = /\b(?:codigos?|codes?)\b/, POR_SMS = /\b(?:sms|mensaje de texto|text message)\b/, NO_ENTRA = '(?:postal(?:es)?|zip|area|lada|pais|country|ciudad|city|producto|product|articulo|item|barras|bar|reserva|reservacion|booking|reservation|pedido|order|seguimiento|tracking|vuelo|flight|aeropuerto|airport|moneda|currency|idioma|language|referid[oa]s?|referral|cliente|customer|tarifa|fare|rate|tariff|busqueda|search)';
  var CODIGO_DE_OTRA = new RegExp('\\b(?:postal|zip|postcode|cep|cupon(?:es)?|coupons?|promo\\w*|descuentos?|discounts?|(?:buscar?|search) (?:\\w+ )?(?:codigos?|codes?)|(?:codigos?|codes?) (?:(?:de|del|la|el|tu|su) ){0,2}' + NO_ENTRA + '|' + NO_ENTRA + ' codes?)\\b');
  /* Un campo que no dice qué es («000000», «1.», «Digit 1», nada): lo dice el texto de al lado o el de la página. */
  var SIN_NOMBRE = /^(?:(?:digits?|digitos?|cifras?|inputs?|fields?|campos?|cajas?|box|words?|palabras?|char|character|text|texto|value|valor|id|of|de|escribe|aqui|enter|here|type|ingresa|ingresalo|required|obligatorio|x+|(?:[a-z]{0,2}|word|palabra|input|digit|box|field)\d+)(?: |$))*$/;
  var FRASE = /\b(?:(?:seed|recovery|secret|backup|mnemonic|wallet) (?:phrases?|words?)|mnemonics?|passphrases?|frases? (?:de |tu )?(?:semilla|secreta|recuperacion|respaldo|seguridad|billetera)|palabras? (?:de )?(?:recuperacion|secretas?|respaldo|semilla)|(?:12|24|doce|veinticuatro|twelve) (?:palabras|words)|private ?keys?|(?:claves?|llaves?) privadas?)\b/;
  var DE_BILLETERA = /\b(?:wallets?|billeteras?|monederos?|metamask|frases?|phrases?)\b/;
  var ENVIARON = /\b(?:enviamos|enviado|enviaron|se envio|te envio|mandamos|mandado|te llego|recibiste|recibido|sent|texted|emailed|received)\b.{0,80}\b(?:codigos?|codes?|digitos?|digits?|pin)\b|\b(?:codigos?|codes?|digitos?|digits?|pin)\b.{0,80}\b(?:enviamos|enviado|enviaron|se envio|te envio|mandamos|mandado|te llego|recibiste|recibido|sent|texted|emailed|received)\b/;
  var PIDE_CODIGO = /\b(?:ingresa|ingrese|introduce|introduzca|escribe|escriba|pon|digita|teclea|enter|type|input)\b.{0,30}\b(?:codigos?|codes?)\b/;
  /* Los textos alrededor de un campo, del más cercano al más amplio (hasta 900 letras), sin los códigos que son de otra cosa. */
  function alrededor(e) {
    var v = [], otra = new RegExp('(?:\\b(?:codigos?|codes?) (?:del? )?)?' + CODIGO_DE_OTRA.source + '(?: codes?\\b)?', 'g');
    for (var x = e.parentElement, i = 0; x && i < 8; x = x.parentElement, i++) { var t = x.innerText || ''; if (t.length > 900) break; t = voces(t).replace(otra, ' '); if (t && v[v.length - 1] !== t) v.push(t); }
    return v;
  }
  /* Lo que dice su propio pedazo de la página: donde él es el único campo. */
  function deAlLado(e) {
    for (var x = e.parentElement, i = 0; x && i < 3 && x.querySelectorAll(CAMPOS).length === 1; x = x.parentElement, i++) { var t = voces(x.innerText || ''); if (t) return t; }
    return '';
  }
  /* Lo que se lee como nombre de un campo que no es <input> (un cuadro hecho con contenteditable o un <textarea>). */
  function nombreCuadro(e) {
    var d = (e.getAttribute('aria-labelledby') || '').split(/\s+/).map(function (i) { var x = i && document.getElementById(i); return x ? x.textContent : ''; }).join(' ');
    return voces(e.getAttribute('aria-label') || limpio(d) || e.getAttribute('aria-placeholder') || e.getAttribute('data-placeholder') || e.getAttribute('placeholder') || (e.labels && e.labels[0] && sinControl(e.labels[0], e)) || '');
  }
  /* Uno de esos es una casilla si se llama solo con un número («1.», «Digit 1», «000000») o si hay cuatro o más juntos sin nombre.
     El cuadro donde se escribe en un chat es uno solo: no lo es. */
  var DE_NUMERO = /^(?:(?:digit|digito|cifra|word|palabra|box|casilla) )?\d+(?: (?:of|de) \d+)?$/, CUADROS = 'textarea,[contenteditable=""],[contenteditable=true],[contenteditable=plaintext-only]';
  function esCasilla(e) {
    var n = nombreCuadro(e); if (DE_NUMERO.test(n)) return true; if (n) return false;
    if (DE_NUMERO.test(deAlLado(e))) return true;
    for (var x = e.parentElement, i = 0; x && i < 4; x = x.parentElement, i++) if (Array.prototype.filter.call(x.querySelectorAll(CUADROS), function (c) { return !nombreCuadro(c); }).length >= 4) return true;
    return false;
  }
  function deRenglon(e) {
    if (e.tagName !== 'INPUT') return (e.tagName === 'TEXTAREA' || e.isContentEditable) && esCasilla(e);
    return !/^(submit|button|image|reset|checkbox|radio|file|email|range|color|date)$/.test((e.type || '').toLowerCase());
  }
  function pistaCorta(e) { return e.tagName !== 'INPUT' ? nombreCuadro(e) : voces([e.name, e.id, e.placeholder, e.getAttribute('aria-label'), e.labels && e.labels[0] && sinControl(e.labels[0], e)].join(' ')); }
  function numerado(e, v) { return SIN_NOMBRE.test(v) && (/\d/.test(v) || /^(?:palabra |word )?\d{1,2}$/.test(deAlLado(e))); }
  var cajas = null;   /* lo que dice la página entera, una vez por orden */
  function deFrase(e, v) {
    if (!SIN_NOMBRE.test(v)) return false;
    if (!cajas) {
      var t = voces(document.title + ' ' + (document.body ? document.body.innerText || '' : '').slice(0, 20000)); cajas = { frase: FRASE.test(t), n: 0 };
      if (cajas.frase || DE_BILLETERA.test(t)) cajas.n = Array.prototype.filter.call(document.querySelectorAll(CAMPOS), function (x) { var p = pistaCorta(x); return deRenglon(x) && visible(x) && SIN_NOMBRE.test(p) && (/\d/.test(p) || /^(?:(?:palabra |word )?\d{1,2})?$/.test(deAlLado(x))); }).length;
    }
    return cajas.n >= 12 || (cajas.frase && numerado(e, v));
  }
  function deUnaVez(e, v) {
    if (DE_UNA_VEZ.test(v)) return true;
    var w = e.tagName === 'INPUT' ? v : pistaCorta(e);
    if (SIN_NOMBRE.test(w) && deRenglon(e)) {
      if (deFrase(e, w)) return true;
      var l = deAlLado(e);
      if (!DOMICILIO.test(l) && ((l.length <= 30 && CODIGO_SOLO.test(l) && !CODIGO_DE_OTRA.test(l)) || alrededor(e).some(function (t) { return ENVIARON.test(t) || PIDE_CODIGO.test(t); }))) return true;
    }
    if (e.tagName === 'TEXTAREA' || e.tagName === 'SELECT' || e.tagName === 'BUTTON' || /^(submit|button|image|reset|checkbox|radio|file)$/.test((e.type || '').toLowerCase())) return false;
    return (CODIGO_SOLO.test(v) && !CODIGO_DE_OTRA.test(v)) || (POR_SMS.test(v) && !/\b(?:telefono|celular|movil|phone|mobile)\b/.test(v));
  }
  /* Lo que guarda o cambia algo de una cuenta (es, en, pt, fr; sin acentos): pide el sí aunque no haya ningún campo cerca. */
  var GUARDA = /\b(guardar|guarda|guarde|save|salvar|salve|salva|gravar|enregistrer|enregistrez|sauvegarder|confirmar|confirma|confirme|confirm|confirmer|confirmez|valider|validez)\b/;
  var CAMBIA = new RegExp('\\b(' + [
    'actualizar|actualiza|actualice|update|atualizar|atualize|atualiza|actualiser|mettre a jour|mettez a jour',
    'cambiar|cambia|cambie|change|alterar|altere|altera|mudar|mude|trocar|troque|changer|changez|modificar|modifica|modifique|modify|modifier|modifiez',
    'verificar|verifica|verifique|verify|verifier|verifiez|agregar|agrega|agregue|anadir|anade|anada|add|adicionar|adicione|adiciona|ajouter|ajoutez',
    'aplicar|aplica|aplique|apply|appliquer|appliquez|aceptar|acepto|acepta|acepte|accept|agree|aceitar|aceito|aceite|accepter|j.accepte',
    'continuar|continua|continue|continuer|continuez|quitar|quita|quite|remove|remover|retirar|retirer|supprimer|supprimez|excluir',
    'desactivar|desactiva|desactive|deactivate|disable|turn off|desativar|desative|desactiver|desactivez|activar|activa|activate|enable|turn on|ativar|ative|activer|activez',
    'vincular|vincula|vincule|desvincular|unlink|link (?:my|your|this|account|phone|number|device)|lier|associer|associar|dissocier',
    'sign(?![- ]?(?:in|up|on|out|off)\\b)|firmar|firma|firme|assinar|assine|signer|signez',
    'grant|(?:dar|da|give) (?:el |un |tu |full )?(?:acceso|permisos?|access|permissions?)|conceder|concede|otorgar|otorga|connect to|conectar(?:me|se)? a|metamask|walletconnect|coinbase wallet|trust wallet|(?:connect|conectar?)(?: (?:with|con|your|tu|my|mi|the|la))* (?:[a-z]+ )?(?:phantom|coinbase|trust|ledger|trezor|rabby|rainbow|solflare|backpack|okx|binance|exodus|keplr|argent|zerion|uniswap|safepal|wallet|billetera)',
    '(?:sign|log)[- ]?in (?:with|using) (?:your )?(?:ethereum|solana|bitcoin|polygon|crypto|wallet|phantom|coinbase|metamask)|(?:inici\\w* sesion|entrar|entra|ingresar|ingresa|acceder|accede|continuar|continua|continue) (?:with|con) (?:tu |your )?(?:ethereum|solana|bitcoin|polygon|crypto|wallet|billetera|phantom|coinbase|metamask)',
    'autorizar|autoriza|autorice|autorize|authorize|authorise|allow|autoriser|autorisez|permitir|permite',
    'registrar|registrarse|registra|registre|registrate|register|sign up|registar|inscrire|inscrivez|reemplazar|reemplaza|reemplace|replace|substituir|substitua|remplacer|remplacez',
    'crear|crea|cree|create|criar|crie|creer|creez|grabar|graba|grabe|record|subir|sube|suba|upload|carregar|carregue|enviar arquivo|televerser|televersez',
    'speichern|sichern|aktualisieren|andern|hinzufugen|entfernen|loschen|bestatigen|registrieren|ersetzen|erstellen|hochladen'].join('|') + ')\\b');
  var LISTO = /^(listo|hecho|done|finish|finalizar|terminar|pronto|concluir|termine|terminer|link|ok|okay|si|yes|sim|oui)$/;
  /* Lo único que se toca sin preguntar cerca de un dato: buscar, filtrar, cerrar y volver (menús y pestañas, por su rol). */
  var SEGURO = /^((buscar|busca|search|pesquisar|procurar|rechercher|chercher|filtrar|filter|filtrer|filtros?|filters?|filtres?|limpiar filtros|clear filters|limpar filtros)( [a-z ]{1,30})?|cerrar|close|fechar|fermer|cerrar (ventana|dialogo|menu)|close (window|dialog|modal|menu)|volver|atras|regresar|back|go back|voltar|retour|x|×|✕|✖)$/;
  /* Lo que solo cambia lo que se ve: un filtro, una búsqueda, los resultados. */
  var DE_VER = /\b(filtros?|filters?|filtres?|busquedas?|search|searches|pesquisas?|buscas?|recherches?|resultados?|results?|resultats?|vista|view|mapa|map)\b/;
  /* Lo que solo mueve lo que se lee: páginas, orden, precio, resultados, seguir leyendo. El nombre entero, o lo que sigue
     sin ningún verbo que guarde, cambie o compre (deLeer). */
  var PASO = /^(\d{1,4}|(ir a (la )?)?(pagina|page) \d{1,4}|(pagina|page) (siguiente|anterior|suivante|precedente|seguinte)|(siguiente|proxima|proximo|anterior|next|previous) (pagina|page|mes|month)|precio|price|destinos?( populares)?|mapa|lista)$/;
  var LEER_MAS = /^(continuar leyendo|seguir leyendo|continue reading|keep reading|read more|leer mas|ler mais|continuar lendo|lire la suite|(ver|mostrar|cargar) mas|ver todos?|ver todas|(see|show|load|view) more|(ver|mostrar|show) (los |las )?[\d.,]+ (resultados?|results?|alojamientos|hoteles|productos|stays|hotels|products)|precio:? (de |mas |menor|mayor|bajo|alto)|price:? (low|high)|sort( by)?)(?![a-z])/;
  var ORDENAR = /\b(ordenar por|order by|trier par)(?=\s*:?\s*$|:? (el |la |lo )?(precio|fecha|nombre|relevancia|puntuaci|valoraci|popularidad|distancia|novedad|recientes|m[aá]s |menor|mayor|price|date|name|rating|relevance|popularity|distance|newest|prix))/i;
  var COOKIES = /^(aceptar|acepto|permitir|rechazar|accept|allow|reject|decline|aceitar|rejeitar|accepter|refuser)( (todas?|todos|all|las|los|les|the|as|os|tous|toutes|solo|only|necesarias|necessary)){0,3} cookies( (necesarias|esenciales|opcionales))?$/;
  /* Un destino de viaje: buscador solo si a su lado hay un botón «Buscar» y nada que guarde (zonaDestino). */
  var DESTINO = /^(¿ ?)?(a ?donde|donde|destinos?|ciudad|where|destination|city|cidade|onde|ville)(?![a-z])/, DESTINO_NO = /(nacimiento|birth|residencia|residence|nascimento|naissance)/;
  var BUSCAR = /^(buscar|busca|search|pesquisar|procurar|rechercher|chercher)( (vuelos?|hotel(es)?|alojamientos?|viajes?|destinos?|disponibilidad|stays?|hotels?|flights?|homes?|trips?|availability|voos|hoteis|vols|hotels))?$/;
  var CERRAR = /^(cerrar|close|fechar|fermer|limpiar|clear|limpar|effacer|x|×|✕|✖)$/;
  var DOMICILIO = /\b(calle|street|direccion|address|adresse|endereco|domicilio|nombres?|name|nome|nom|apellidos?|surname|postal|zip|cep|rua|rue|colonia|barrio|piso|portal|provincia|departamento)\b/;
  var SIGUE = /^(siguiente|anterior|next|previous|proximo|proxima|seguinte|suivant|precedent)$/;
  /* Lo único que se acepta con un «sí» hablado, y lo que nunca: ni en el botón ni en la página donde se pregunta. */
  var CON_VOZ = /^(guardar|guarda|save|salvar|salve|gravar|enregistrer|enregistrez|sauvegarder|actualizar|actualiza|update|atualizar|actualiser|mettre a jour|cambiar|cambia|change|alterar|mudar|modificar|modify|changer|modifier)( [a-z ]{1,40})?$/;
  var SIN_VOZ = /\b(borr|elimin|delet|remov|eras|quitar|quita\b|quite\b|pag(ar|o|os|a|as|ue|amentos?)\b|pay|compr|buy|purchas|carrito|cart\b|basket|cesta|sacola|carrinho|panier|envi|send|submit|mandar|manda\b|desactiv|disabl|deactiv|turn off|apagar|cancel|excluir|exclu|suprim|supprim|effac|retir|desativ|achet|envoy|orders?\b|checkout|tarjeta|credit|card\b|cartao|carte\b|transfer|suscri|subscri|dar de baja|cerrar (la |tu |mi )?cuenta|close (your |my )?account|reservar|publicar|publish)/;
  var SOLO_FILTRO = /^((mas|todos los|all|more|mais|todos os|tous les|plus de) )?(filtros?|filters?|filtres?|busqueda|search|pesquisa|buscar|recherche)([-_ ]?(form|panel|modal|dialog))?$/;
  var TELEFONO = /(telefono|telefone|telephone|phone|celular|whatsapp)/, TEL_QUIZA = /(\bmovil\b|\bmobile\b|\btel\b)/, CORREO = /(correo|e-?mail|courriel)/;
  /* Campos donde un número largo es normal: se siguen viendo. */
  var NORMAL = /(presupuesto|budget|orcamento|monto|importe|amount|montant|valor|precio|price|preco|prix|total|costo|\bcost\b|reserva|booking|reservation|pedido|order|commande|encomenda|postal|\bzip\b|\bcep\b|factura|invoice|fatura|facture|referencia|reference|cantidad|quantity|codigo|\bcode\b|seguimiento|tracking|buscar|search|pesquisar|recherche)/;
  var CORREOS = /[^\s@<>()"',;:]+@[^\s@<>()"',;:]+\.[^\s@<>()"',;:]+/g;
  /* Un teléfono sin que nada lo diga: con + o con separadores. */
  var TELEFONOS = /\+\s?\(?\d[\d\s().-]{6,20}\d|\(\d{2,4}\)\s?\d{3,4}[\s.-]?\d{3,4}|(?:\b\d{1,3}[\s.-])?\b\d{2,4}[\s.-]\d{3,4}[\s.-]\d{3,4}\b|\b\d{4}[\s-]\d{4}\b/g;
  var n = 0;
  var reducido = function () { try { return matchMedia('(prefers-reduced-motion: reduce)').matches; } catch (e) { return false; } };
  var limpio = function (s, max) { s = String(s == null ? '' : s).replace(/\s+/g, ' ').trim(); return max && s.length > max ? s.slice(0, max - 1) + '…' : s; };
  var res = function (o) { return JSON.stringify(tapar(o)); };

  function visible(e) {
    var r = e.getBoundingClientRect(); if (r.width < 2 || r.height < 2) return false;
    var s = getComputedStyle(e); if (s.visibility === 'hidden' || s.display === 'none' || +s.opacity < 0.05) return false;
    return true;
  }
  function enPantalla(r) { return r.bottom > 0 && r.top < innerHeight && r.right > 0 && r.left < innerWidth; }
  function rol(e) {
    var t = e.tagName, ty = (e.getAttribute('type') || '').toLowerCase(), ro = (e.getAttribute('role') || '').toLowerCase();
    if (t === 'SELECT') return 'lista';   /* una lista nativa lo es aunque el sitio le ponga otro rol: se elige con escribir */
    if (ro === 'button') return 'botón'; if (ro === 'link') return 'enlace'; if (ro === 'checkbox') return 'casilla'; if (ro === 'switch') return 'interruptor';
    if (ro === 'tab') return 'pestaña'; if (ro === 'menuitem') return 'menú'; if (ro === 'option') return 'opción'; if (ro === 'radio') return 'opción';
    if (ro === 'textbox' || ro === 'searchbox' || ro === 'combobox') return 'campo';
    if (t === 'A') return 'enlace'; if (t === 'BUTTON' || t === 'SUMMARY') return 'botón'; if (t === 'SELECT') return 'lista'; if (t === 'TEXTAREA') return 'campo';
    if (t === 'INPUT') {
      if (ty === 'checkbox') return 'casilla'; if (ty === 'radio') return 'opción';
      if (ty === 'submit' || ty === 'button' || ty === 'reset' || ty === 'image') return 'botón';
      if (ty === 'password') return 'contraseña';
      return 'campo';
    }
    if (e.isContentEditable) return 'campo';
    if (clicPorEstilo.has(e)) return 'tarjeta';
    return 'botón';
  }
  /* El texto de una etiqueta que envuelve al control, sin el texto del control (las opciones de una lista). */
  function sinControl(nodo, e) {
    if (nodo === e) return '';
    if (nodo.nodeType === 3) return nodo.nodeValue;
    var t = ''; for (var i = 0; i < nodo.childNodes.length; i++) t += ' ' + sinControl(nodo.childNodes[i], e);
    return t;
  }
  function etiqueta(e) {
    var l = e.getAttribute('aria-label') || '';
    if (!l && e.getAttribute('aria-labelledby')) { var x = document.getElementById(e.getAttribute('aria-labelledby')); if (x) l = x.innerText; }
    if (!l && e.labels && e.labels.length) l = sinControl(e.labels[0], e);
    var t = e.tagName;
    if (!l && (t === 'INPUT' || t === 'TEXTAREA' || t === 'SELECT')) {
      var ty = (e.type || '').toLowerCase();
      if (ty === 'submit' || ty === 'button' || ty === 'reset') l = e.value;
      if (!l) l = e.placeholder || e.title || e.name || e.id || '';
    }
    if (!l) l = e.innerText || e.textContent || '';
    if (l && e.isContentEditable && l === (e.innerText || e.textContent)) l = verValor(e, 70);
    if (!l) { var im = e.querySelector && e.querySelector('img[alt]'); if (im) l = im.alt; }
    if (!l) l = e.title || '';
    return limpio(l, 70);
  }
  function sensible(e) {
    if ((e.type || '').toLowerCase() === 'password') return 'es una contraseña';
    var ac = (e.getAttribute('autocomplete') || '').toLowerCase();
    if (/cc-|current-password|new-password/.test(ac)) return 'es un dato de tarjeta o una contraseña';
    if (/one-time-code/.test(ac)) return 'es un código de verificación';
    if (typeof window.__almaCampoTarjeta === 'function' && window.__almaCampoTarjeta(e)) return 'es un dato de tarjeta o una contraseña';
    var pista = [e.name, e.id, e.placeholder, e.getAttribute('aria-label'), e.labels && e.labels[0] && sinControl(e.labels[0], e)].join(' ');
    var dicho = voces(pista);
    if (SENSIBLE.test(pista) || CAMPO.test(dicho) || deUnaVez(e, dicho)) return 'parece un dato de tarjeta o una contraseña';
    return '';
  }
  /* Campos personales tapados: de un teléfono o un correo ya escrito sale que hay uno (y las 2 últimas cifras del teléfono).
     El valor completo se queda en el aparato, y aquí mismo se comprueba si quedó bien escrito. */
  function valorDe(e) { return String((e.isContentEditable ? e.innerText : e.tagName === 'SELECT' ? (e.selectedIndex >= 0 ? e.options[e.selectedIndex].text : '') : e.value) || '').trim(); }
  function cifras(v) { return String(v).replace(/\D/g, ''); }
  function pistaDe(e) {
    var p = [e.name, e.id, e.placeholder, e.getAttribute('aria-label'), e.labels && e.labels[0] && sinControl(e.labels[0], e), (document.getElementById(e.getAttribute('aria-labelledby') || '') || {}).innerText].join(' ');
    return llano(p.replace(/(i|head|micro|ear|mega|smart)phones?/gi, '').replace(/([a-z])([A-Z])/g, '$1 $2').replace(/_/g, ' '));
  }
  /* Un buscador reconocido: por su tipo, su nombre o su etiqueta, y nunca un campo de teléfono o de correo. */
  function esBuscador(e) {
    if (!e || !/^(INPUT|TEXTAREA)$/.test(e.tagName) && !e.isContentEditable) return false;
    var ty = (e.getAttribute('type') || '').toLowerCase(), ac = (e.getAttribute('autocomplete') || '').toLowerCase();
    if (/^(tel|email|password|checkbox|radio|file)$/.test(ty) || /\b(tel|email)\b/.test(ac)) return false;
    if (ty === 'search' || (e.getAttribute('role') || '') === 'searchbox' || /^(q|query|search|buscar|busqueda|k|s)$/i.test(e.name || '')) return true;
    var l = llano(limpio(e.getAttribute('aria-label') || e.placeholder || (e.labels && e.labels[0] && sinControl(e.labels[0], e)) || ''));
    return /^(buscar|busca|busqueda|buscador|search|pesquisar|pesquisa|procurar|rechercher|recherche)\b/.test(l) || !!zonaDestino(e);
  }
  function nombres(e) { return [e.getAttribute('aria-label'), e.innerText, e.tagName === 'INPUT' ? e.value : '', e.title, etiqueta(e)].map(function (x) { return llano(limpio(claro(x || ''), 200)); }).filter(Boolean); }
  function botones(c) { return Array.prototype.slice.call(c.querySelectorAll(BOTONES)).filter(visible); }
  function soloBuscar(e) { var n = nombres(e); return !!n.length && n.every(function (x) { return BUSCAR.test(x); }); }
  function soloCerrar(e) { var n = nombres(e); return !!n.length && n.every(function (x) { return CERRAR.test(x); }); }
  function campoDeAlguien(x) {
    var p = pistaDe(x), ac = (x.getAttribute('autocomplete') || '').toLowerCase();
    return !!sensible(x) || /^(tel|email|file)$/.test(x.type || '') || /(tel|email|address|street|postal|name|organization)/.test(ac) || TELEFONO.test(p) || TEL_QUIZA.test(p) || CORREO.test(p) || DOMICILIO.test(p) || tapaSuelto(valorDe(x)) !== valorDe(x);
  }
  /* Lo más chico alrededor de un destino que tiene su «Buscar». Es de búsqueda solo si todos sus botones buscan, cierran o
     abren un menú, y ni ahí ni justo alrededor se pide el nombre o la dirección de alguien. En la duda, null. Solo perdona
     al botón «Buscar» y al Enter: lo demás de la zona se juzga como en cualquier otra parte. */
  function zonaDestino(e) {
    if (e.tagName !== 'INPUT' || !/^(text|search|)$/.test((e.getAttribute('type') || '').toLowerCase())) return null;
    var l = llano(limpio(e.getAttribute('aria-label') || (e.labels && e.labels[0] && sinControl(e.labels[0], e)) || e.placeholder || e.name || ''));
    if (!DESTINO.test(l) || DESTINO_NO.test(pistaDe(e))) return null;
    var f = e.form; if (f && ((f.method || 'get').toLowerCase() !== 'get' || vaA(f.getAttribute('action')))) return null;
    var c = f || e.parentElement;
    for (var i = 0; c && c !== document.body && c !== document.documentElement && i < 5; i++, c = c.parentElement) {
      var b = botones(c);
      if (b.some(soloBuscar)) {
        if (!b.every(function (x) { return !x.hasAttribute('formaction') && (soloBuscar(x) || soloCerrar(x) || (esMenu(x) && nombres(x).length && !nombres(x).some(function (n) { return GUARDA.test(n) || CAMBIA.test(n) || LISTO.test(n) || RIESGO.test(n); }))); })) return null;
        var fuera = [c, e.closest('fieldset,section,dialog,[role=dialog],[role=group]'), /^(BODY|MAIN)$/.test((c.parentElement || {}).tagName || 'BODY') ? null : c.parentElement].filter(Boolean);
        return fuera.some(function (z) { return Array.prototype.slice.call(z.querySelectorAll(CAMPOS)).some(campoDeAlguien); }) ? null : c;
      }
      if (c === f) return null;
    }
    return null;
  }
  function busquedaDestino(f) { return !!f && Array.prototype.slice.call(f.querySelectorAll('input')).some(zonaDestino); }
  function esTelefono(t) { var c = cifras(t); return c.length >= 8 && c.length <= 15 && !/^\d{1,4}[-. ]\d{1,2}[-. ]\d{1,4}$/.test(t) && !/^(19|20)\d\d[\s-](19|20)\d\d$/.test(t) && !/^\d{1,3}(\.\d{3})+$/.test(t); }
  function personal(e) {
    if (esBuscador(e)) return '';
    var v = valorDe(e), ty = (e.getAttribute('type') || '').toLowerCase(), c = cifras(v), pista = pistaDe(e);
    if (/^(date|time|datetime-local|month|week|range|color|checkbox|radio|file|submit|button|reset|image)$/.test(ty)) return '';
    var ac = (e.getAttribute('autocomplete') || '').toLowerCase(), normal = NORMAL.test(pista);
    if (e.tagName === 'SELECT') return v.match(CORREOS) ? 'correo' : c.length >= 7 && (TELEFONO.test(pista) || esTelefono(v)) ? 'teléfono' : '';
    if (ty === 'email' || /\bemail\b/.test(ac)) return 'correo';
    var tel = /\btel\b/.test(ac) || TELEFONO.test(pista) || (!normal && (ty === 'tel' || e.getAttribute('inputmode') === 'tel' || TEL_QUIZA.test(pista)));
    /* «Correo o teléfono»: por lo que tiene escrito. «Teléfono» con una palabra sin ninguna cifra no es un teléfono. */
    if (tel && CORREO.test(pista)) return c.length > 3 && v.indexOf('@') < 0 ? 'teléfono' : 'correo';
    if (tel) return v && !c ? (v.indexOf('@') >= 0 ? 'correo' : '') : 'teléfono';
    if (CORREO.test(pista) && !/correos|codigo postal/.test(pista)) return 'correo';
    return '';
  }
  function tapado2(que, v) { var c = cifras(v); return que + ' tapado' + (que === 'teléfono' && c.length >= 7 ? ', termina en ' + c.slice(-2) : ''); }
  function tapada(e) { return tapado2(personal(e), valorDe(e)); }
  /* Un correo o un teléfono dentro de otro texto («Ana, 600 111 222»): solo ese pedazo. */
  function tapaSuelto(t, normal) {
    t = String(t).replace(CORREOS, '(correo tapado)');
    return t.replace(TELEFONOS, function (x) { return (normal && x.charAt(0) !== '+') || !esTelefono(x) ? x : '(' + tapado2('teléfono', x) + ')'; });
  }
  /* Lo que se cuenta de lo escrito en un campo. Se tapa antes de cortar. */
  function verValor(e, max) {
    var v = valorDe(e); if (!v || esBuscador(e)) return limpio(v, max);
    return personal(e) ? '(' + tapada(e) + ')' : limpio(tapaSuelto(v, NORMAL.test(pistaDe(e))), max);
  }
  function verOpcion(e, o) {
    var t = limpio(o.text) || limpio(o.value), c = cifras(t);
    if (TELEFONO.test(pistaDe(e)) && c.length >= 7) return tapaSuelto(t).replace(/\+?\d[\d\s().-]{5,}\d/g, function (x) { return cifras(x).length >= 7 ? '(' + tapado2('teléfono', x) + ')' : x; });
    return tapaSuelto(t, NORMAL.test(pistaDe(e)));
  }
  var CAMPOS = 'input:not([type=hidden]),textarea,select,[contenteditable=""],[contenteditable=true],[contenteditable=plaintext-only]';
  /* Lo escrito en un campo tampoco sale por otro lado (el texto de la página, un aviso, un título): se busca con cualquier
     separador en todo lo que se contesta. Las direcciones y claves que usa la app se quedan completas: las limpia al salir. */
  function deCampos() {
    var l = [], ya = {};
    function suma(v, por, tel) {
      v = String(v || '').trim(); var c = cifras(v), k = tel ? c : v; if ((tel ? c.length < 7 : v.length < 4) || ya[k]) return; ya[k] = 1;
      var p = tel ? c.split('').join('[\\s().\\u00a0-]*') : v.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/\s+/g, '\\s+');
      /* Con borde de cifra a los dos lados: «1234567» no se busca dentro de un número más largo. Con o sin su prefijo de país. */
      l.push({ re: new RegExp(tel ? '(^|[^\\d+])(?:\\+\\d{1,3}[\\s.-]?|\\+)?' + p + '(?!\\d)' : '()' + p, 'gi'), por: '$1(' + por + ')', n: k.length });
    }
    document.querySelectorAll(CAMPOS).forEach(function (e) {
      if (esBuscador(e) || /^(password|checkbox|radio|file|submit|button|reset|image)$/.test(e.type || '')) return;
      var normal = NORMAL.test(pistaDe(e));
      (e.tagName === 'SELECT' ? Array.prototype.slice.call(e.options, 0, 300).map(function (o) { return o.text; }) : [valorDe(e)]).forEach(function (v) {
        (v.match(CORREOS) || []).forEach(function (x) { suma(x, 'correo tapado'); });
        (v.match(TELEFONOS) || []).forEach(function (x) { if (esTelefono(x) && !(normal && x.charAt(0) !== '+')) suma(x, tapado2('teléfono', x), true); });
        if (e.tagName === 'SELECT' && TELEFONO.test(pistaDe(e)) && cifras(v).length >= 7) (v.match(/\+?\d[\d\s().-]{5,}\d/g) || []).forEach(function (x) { suma(x, tapado2('teléfono', x), true); });
      });
      var que = e.tagName === 'SELECT' ? '' : personal(e);
      if (que) { var v = valorDe(e), solo = que === 'teléfono' && !/[a-z]/i.test(v);
        /* Un correo, solo con su @; un teléfono, solo con 7 cifras: una palabra o un número corto siguen legibles en la página. */
        if (que === 'correo' ? v.indexOf('@') > 0 : cifras(v).length >= 7) suma(v, tapada(e), solo); }
    });
    return l.sort(function (a, b) { return b.n - a.n; });
  }
  var ENTEROS = { url: 1, enlaces: 1, ruta: 1, camino: 1, dominio: 1, clave: 1, id: 1, id_tapa: 1, firma: 1, sello: 1, motivo: 1 };
  var tapas = null;
  function tapar(o) {
    if (typeof o === 'string') { (tapas || (tapas = deCampos())).forEach(function (x) { o = o.replace(x.re, x.por); }); return o; }
    if (Array.isArray(o)) return o.map(tapar);
    if (o && typeof o === 'object') { var r = {}; Object.keys(o).forEach(function (k) { r[k] = ENTEROS[k] ? o[k] : tapar(o[k]); }); return r; }
    return o;
  }
  function quedo(e, texto) {
    var v = valorDe(e), t = String(texto).trim();
    if (v === t) return true;
    var que = personal(e);
    if (que === 'correo') return v.toLowerCase() === t.toLowerCase();
    /* El sitio le pone espacios o guiones al teléfono: cuentan las cifras. */
    return que === 'teléfono' && !/[a-z@]/i.test(v + t) && cifras(v) !== '' && cifras(v) === cifras(t);
  }
  /* Una dirección para contarla: entera y sin cortar (la app la limpia y eso necesita verla completa). */
  function dir(h) {
    if (/^\s*(javascript|data|blob):/i.test(h)) return 'un guion de la página';
    try { var u = new URL(h, location.href); return u.href.length > 4000 ? u.origin : u.href; } catch (x) { return 'una dirección rara'; }
  }
  function busqueda(f) {
    if (!f) return false;
    if ((f.getAttribute('role') || '') === 'search') return true;
    if ((f.method || 'get').toLowerCase() !== 'get') return false;
    return !!f.querySelector('input[type=search],input[name=q],input[name=query],input[name=search],input[name=s],input[name=k],input[name=buscar]');
  }
  /* ¿Está en el panel de un filtro o en una búsqueda? Solo si se llama así y no tiene datos de nadie: en la duda, no. */
  function deFiltro(e) {
    var c = e.closest('form,dialog,[role=dialog],[role=search]') || e.form || e.closest('aside,section,fieldset,[role=region],[role=group]'); if (!c) return false;
    var campos = Array.prototype.slice.call(c.querySelectorAll('input:not([type=hidden]),textarea,select,[contenteditable=true]'));
    if (campos.some(function (x) { return (x.type || '') === 'password' || sensible(x) || personal(x) || conDato(x); })) return false;
    if ((c.getAttribute('role') || '') === 'search' || (c.tagName === 'FORM' && busqueda(c))) return true;
    var h = c.querySelector('legend,h1,h2,h3,h4,[role=heading]'), porId = document.getElementById(c.getAttribute('aria-labelledby') || '');
    return [c.getAttribute('aria-label'), porId && porId.innerText, h && h.innerText, c.id].some(function (x) { return SOLO_FILTRO.test(llano(limpio(x || ''))); });
  }
  /* Tiene adentro un correo o un teléfono, aunque el campo no lo diga. */
  function conDato(e) { return !esBuscador(e) && tapaSuelto(valorDe(e), NORMAL.test(pistaDe(e))) !== valorDe(e); }
  /* Pide el sí antes de cambiar una cuenta. Al revés de una lista de palabras: cerca de un campo editado o personal, todo
     botón pide, tenga nombre o no, salvo lo reconocido (SEGURO, deLeer, menús y pestañas). Lejos de uno, solo lo que se llama así. */
  var editados = new WeakSet(), tocados = null;
  ['input', 'change'].forEach(function (t) { document.addEventListener(t, function (ev) { var e = ev.composedPath ? ev.composedPath()[0] : ev.target; if (e && e.nodeType === 1) editados.add(e); }, true); });
  function editado(e) {
    if (editados.has(e) || (e.files && e.files.length)) return true;
    if (e.tagName === 'SELECT') { var o = Array.prototype.slice.call(e.options), fab = o.some(function (x) { return x.defaultSelected; }); return fab && o.some(function (x) { return x.selected !== x.defaultSelected; }); }
    if (/^(checkbox|radio)$/.test(e.type || '')) return e.checked !== e.defaultChecked;
    return typeof e.defaultValue === 'string' && e.value !== e.defaultValue;
  }
  function calientes() {
    if (tocados) return tocados;
    var tam = new Map();   /* lo que ya se contó de cada bloque */
    function pocos(b) { if (!tam.has(b)) tam.set(b, botones(b).length <= 12); return tam.get(b); }
    tocados = Array.prototype.slice.call(document.querySelectorAll(CAMPOS)).filter(function (e) {
      if (/^(submit|button|reset|image)$/.test(e.type || '') || esBuscador(e)) return false;
      /* Lo que no se ve no cuenta, salvo un archivo o una casilla editados: los sitios esconden el de verdad y dibujan otro. */
      if (!visible(e) && !(/^(file|checkbox|radio)$/.test(e.type || '') && editado(e))) return false;
      return (valorDe(e) && !/^(file|checkbox|radio)$/.test(e.type || '') && (personal(e) || conDato(e))) || (editado(e) && !deFiltro(e));   /* uno vacío (un boletín) no cuenta */
    }).map(function (e) {
      var b = bloque(e);
      return { e: e, b: b, chico: /^(FORM|DIALOG)$/.test(b.tagName) || /dialog$/.test(b.getAttribute('role') || '') || (b !== document.body && pocos(b)) };
    });
    return tocados;
  }
  var BOTONES = 'button,input[type=submit],input[type=button],input[type=image],[role=button],[role=switch],[onclick],a[href^="#"],a:not([href])';
  /* El bloque de un campo: su formulario o su ventana; si no, lo más chico a su alrededor que ya tiene un botón. */
  function bloque(e) {
    var c = e.closest('form,dialog,[role=dialog],[role=alertdialog]'); if (c) return c;
    for (var x = e.parentElement; x && x !== document.body && x !== document.documentElement; x = x.parentElement) {
      if (Array.prototype.slice.call(x.querySelectorAll(BOTONES)).some(function (b) { return visible(b) && !esMenu(b) && !e.contains(b); })) return x;
    }
    return document.body;
  }
  function esMenu(e) {
    return e.hasAttribute('aria-expanded') || /^(true|menu|listbox)$/.test(e.getAttribute('aria-haspopup') || '') || /^(tab|option)$/.test(e.getAttribute('role') || '');
  }
  /* Junto a un dato: su formulario, su ventana o su bloque chico. En un bloque grande o en una barra fija también, salvo
     «Siguiente» y las tarjetas de una lista de resultados. */
  function cercaDeUnDato(e) {
    var l = calientes(); if (!l.length) return false;
    var pegado = fijo(e), lejos = false, chico = l.some(function (c) {
      if (c.e === e || c.e.contains(e)) return false;
      if (e.form && e.form === c.e.form) return true;
      var ahi = c.b.contains(e); if (ahi || pegado) lejos = true;
      return ahi && c.chico;
    });
    if (chico || !lejos) return chico;
    var n = nombres(e); return !((n.length && n.every(function (x) { return SIGUE.test(x); })) || esResultado(e));
  }
  /* Una tarjeta de una lista (tres o más iguales, con foto o título y sin campos). */
  function esResultado(e) {
    var c = e.closest('li,article,[role=listitem]'), p = c && c.parentElement; if (!p || c.querySelector(CAMPOS)) return false;
    return Array.prototype.slice.call(p.children).filter(function (x) { return x.tagName === c.tagName; }).length >= 3 && !!e.querySelector('img,picture,h1,h2,h3,h4,h5,h6,[role=heading]');
  }
  function deLeer(x) {
    if (PASO.test(x) || COOKIES.test(x)) return true;
    var m = x.match(LEER_MAS) || x.match(ORDENAR); if (!m || m.index) return false;
    var resto = x.slice(m[0].length); return !GUARDA.test(resto) && !CAMBIA.test(resto) && !RIESGO.test(resto);
  }
  function cambiaCuenta(e, aOtraPagina) {
    var R = rol(e); if (/^(campo|contraseña|lista|pestaña|casilla|opción)$/.test(R)) return false;
    var textos = nombres(e); if (textos.length && textos.every(deLeer)) return false;
    var cortos = textos.filter(function (x) { return x.length <= 80; });
    var guarda = cortos.some(function (x) { return GUARDA.test(x) && !/\d ?%/.test(x); });
    if (!guarda && (aOtraPagina || esMenu(e))) return false;
    var nombrado = guarda || cortos.some(function (x) { return CAMBIA.test(x) || LISTO.test(x); }), cerca = cercaDeUnDato(e);
    /* Reconocido: todos sus nombres lo dicen («Buscar» con otro nombre que dice «Guardar», no). */
    if (!nombrado) return cerca && !(textos.length && textos.every(function (x) { return SEGURO.test(x); }));
    /* «Guardar búsqueda», «Aplicar filtros»: no, si no hay un dato al lado. */
    return cerca || !(deFiltro(e) || cortos.some(function (x) { return DE_VER.test(x); }));
  }
  /* RIESGO, sin tomar «Ordenar por precio» (o un menú «Ordenar») por una compra. */
  function compra(e, x) { x = claro(x); return !(esMenu(e) && /^\s*ordenar\s*$/i.test(x)) && RIESGO.test(x.replace(ORDENAR, '')); }
  var DE_CUENTA = ' (puede cambiar algo de la cuenta)';
  /* ¿Basta un «sí» hablado? Solo guardar, actualizar o cambiar, y si donde se pregunta no se habla de borrar, pagar, comprar,
     enviar ni desactivar: la ventana abierta, el formulario, los títulos y, si la página es corta, toda. */
  function conVoz(e) {
    var n = nombres(e); if (!n.length || !n.every(function (x) { return CON_VOZ.test(x) && !SIN_VOZ.test(x); })) return false;
    var f = e.form || e.closest('form'), t = [document.title, location.pathname.replace(/[-_\/]/g, ' '), f && String(f.getAttribute('action') || '').replace(/[-_\/]/g, ' ')];
    var cerca = [f, e.closest('section,article,fieldset,li'), e.parentElement === document.body ? null : e.parentElement];
    document.querySelectorAll('dialog[open],[role=dialog],[role=alertdialog],[aria-modal=true],h1,h2,[role=alert]').forEach(function (x) { if (visible(x)) cerca.push(x); });
    for (var x = e; x && x !== document.body; x = x.parentElement) if (getComputedStyle(x).position === 'fixed') cerca.push(x);   /* una ventana que no dice que lo es */
    var todo = document.body.innerText || ''; if (todo.length <= 600) t.push(todo);
    cerca.forEach(function (x) { if (x) t.push(x.innerText, Array.prototype.slice.call(x.querySelectorAll('button,input[type=submit],input[type=button],[aria-label]')).map(function (b) { return (b.getAttribute('aria-label') || '') + ' ' + (b.tagName === 'INPUT' && /^(submit|button)$/.test(b.type) ? b.value : ''); }).join(' ')); });
    return !SIN_VOZ.test(llano(t.filter(Boolean).join(' \n ')));
  }
  /* Lo delicado: una sola lista (DelicadoReglas), para el texto del botón y para la dirección de un enlace. */
  var ACCION = new RegExp('\\b(?:' + DELICADO.accion + ')\\b'), RUTA = new RegExp('\\b(?:' + DELICADO.accion + '|' + DELICADO.ruta + ')\\b'), CAMPO = new RegExp('\\b(?:' + DELICADO.campo + ')\\b'), LECTURA = new RegExp(DELICADO.lectura), BUSCA = new RegExp(DELICADO.busca), SIEMPRE = new RegExp(DELICADO.siempre, 'i'), OCULTAS = new RegExp(DELICADO.ocultas, 'g');
  /* Un texto como se ve: sin letras ocultas y con las de otro alfabeto cambiadas por las nuestras. */
  var PARES = {}; Array.from(DELICADO.letras).forEach(function (c, i, l) { if (!(i % 2)) PARES[c] = l[i + 1]; });
  function claro(s) {
    return Array.from(String(s == null ? '' : s).replace(OCULTAS, '').normalize('NFKC')).map(function (c) { var m = c.toLowerCase(); return PARES[c] || (PARES[m] ? PARES[m].toUpperCase() : c); }).join('');
  }
  function voces(s) { return llano(claro(s).replace(/([a-z])([A-Z])/g, '$1 $2')).replace(/[^a-z0-9]+/g, ' ').trim(); }
  function descifra(s) {
    for (var i = 0; i < 2; i++) { try { s = decodeURIComponent(s); } catch (x) { s = s.replace(/%([2-7][0-9a-f])/gi, function (m, h) { return String.fromCharCode(parseInt(h, 16)); }); } }
    return s;
  }
  function trozos(r) {
    var i = r.indexOf('?'), v = descifra(i < 0 ? r : r.slice(0, i)).split('/').map(voces).filter(function (x) { return x && !LECTURA.test(x); });
    return i < 0 ? v : v.concat(r.slice(i + 1).split(/[&;]/).filter(function (x) { return !BUSCA.test(voces(descifra(x.split('=')[0]))); }).map(function (x) { return voces(descifra(x)); }));
  }
  function enRuta(u) {
    var r = String(u).replace(/^[a-z]+:\/\/[^\/?#]*/i, ''), i = r.indexOf('#'), a = i < 0 ? '' : r.slice(i + 1), v = trozos(i < 0 ? r : r.slice(0, i));
    if (/^[\/!]/.test(a)) v = v.concat(trozos(a));
    var m = v.join(' ').match(RUTA); return m ? m[0] : '';
  }
  function vaA(h) {
    if (!h) return '';
    var m = String(h).match(SIEMPRE); if (m) return m[0];
    if (/^\s*javascript:/i.test(h)) { var g = voces(descifra(String(h)).replace(/^\s*javascript:/i, '')); m = g.match(ACCION); return m && !DE_PASO.test(g.slice(m.index + m[0].length)) ? m[0] : ''; }
    var u; try { u = new URL(h, location.href).href; } catch (x) { return ''; }
    return /^\s*#(?![\/!])/.test(h) || !/^https?:/i.test(u) ? '' : enRuta(u);
  }
  /* Lo que cancela, acepta o rechaza sin decir qué: cuenta si lo que lo rodea es una reserva, una suscripción o algo así. */
  var SIN_QUE = /^(cancelar|cancela|cancel|annuler|anular|anula|rechazar|rechaza|reject|decline|aceptar|acepta|accept)$/;
  var COSA = /\b(reservas?|reservaciones|reservacion|reservations?|bookings?|suscripciones|suscripcion|subscriptions?|membresias?|memberships?|plan|pedidos?|orders?|citas?|appointments?|viajes?|trips?|vuelos?|flights?|estancias?|entregas?|delivery|deliveries|solicitud|solicitudes|requests?|compras?)\b/;
  /* Lo que solo cierra o cambia lo que se ve. */
  var DE_PASO = /^ (?:(?:el|la|los|las|the|this|de|del|mi|mis|my|all|todos?|todas?|un|una|a) )*(?:busqueda|search|filtros?|filters?|seleccion|selection|edicion|editar|edit|editing|cambios|changes|carga|upload|descarga|download|respuesta|reply|comentario|comment|mascotas|pets|ninos|children|pantalla completa|full ?screen|modo|mode|vista|view|mapa|map|galeria|gallery|tour|preview|cookies|anytime|cuando|gratis|free)\b/;
  var GUARDA_YA = /^(guardar|save|salvar|enviar|send|submit|aplicar|apply|ok|continuar|continue|publicar|buscar|search|listo|done|crear|create|anadir|agregar|add|confirmar|confirm|subir|upload|seleccionar|select|elegir|choose)\b/;
  function deQue(e) {
    var v = e.closest('dialog,[role=dialog],[role=alertdialog],[aria-modal=true]');
    if (v) return new RegExp('\\b(?:cancel|anul|rechaz|reject|declin|acept|accept)\\w* (?:\\w+ ){0,4}' + COSA.source).test(voces(v.innerText));
    var f = e.closest('li,tr,article,[role=row],[role=listitem]'), en = !!f && COSA.test(voces(f.innerText)), z = e.form || e.parentElement;
    var guarda = !!z && Array.prototype.slice.call(z.querySelectorAll(BOTONES)).some(function (b) { return b !== e && visible(b) && nombres(b).some(function (x) { return GUARDA_YA.test(voces(x)); }); });
    if (guarda && (!en || z.querySelector('input:not([type=hidden]),textarea,select'))) return false;   /* el «Cancelar» de un formulario: lo cierra */
    if (en) return true;
    return [document.title, location.pathname].concat(Array.prototype.slice.call(document.querySelectorAll('h1,h2')).filter(visible).map(function (h) { return h.innerText; })).some(function (x) { return COSA.test(voces(x)); });
  }
  var DESEO = /^(?:please |por favor )?(?:(?:i|we) (?:want|wish|need|would like|d like) to|(?:yo )?(?:quiero|deseo|necesito|quisiera)|(?:click|tap|press)(?: here)? to|(?:haz|haga) clic para|(?:pulsa|toca) para) /;
  function actuaTexto(e, x) {
    /* «No, cancelar mi suscripción» y «Quiero cancelar…» también lo hacen: se juzga lo que sigue. */
    var no = /^\s*no\s*[,.:;!–—-]/i.test(claro(x)), v = voces(x).replace(no ? /^no / : /^(?:si|yes|ok) /, '').replace(DESEO, ''), c = v.split(' ').length; if (!v || v.length > 60 || deLeer(llano(x))) return false;
    if (SIN_QUE.test(no ? v : voces(x))) return deQue(e);
    var m = v.match(ACCION); if (!m || DE_PASO.test(v.slice(m.index + m[0].length))) return false;
    if (!m.index) return true;
    return c <= 5 && !/^(como|how|what|why|when|cuando|que|por|politica|ver|view|see|ayuda|help|sin|no|not)\b/.test(v) && !/\b(sin|por|para|no|not|never)$/.test(v.slice(0, m.index).trim());
  }
  function actua(e) {
    var R = rol(e); if (/^(campo|contraseña|lista)$/.test(R) && (/^(INPUT|TEXTAREA|SELECT)$/.test(e.tagName) || e.isContentEditable)) return false;
    if (/^(casilla|opción|pestaña)$/.test(R) && deFiltro(e)) return false;
    if (galletas(e)) return false;
    return nombres(e).concat(dibujos(e), limpio(e.innerText, 200).length < 200 ? textoDe(e) : '').some(function (x) { return actuaTexto(e, x); });
  }
  /* Lo que dicen sus íconos y fotos. */
  function dibujos(e) { return Array.prototype.slice.call(e.querySelectorAll('img[alt],svg title')).map(function (x) { return x.alt || x.textContent; }); }
  /* Cómo se llama para Juan: lo que se lee en voz alta y, si es otra cosa, también lo que se ve. */
  function nombrado(e) {
    var n = limpio(etiqueta(e).replace(OCULTAS, ''), 70), v = voces(n), R = rol(e);
    var o = (R === 'campo' || R === 'lista' ? [] : [e.innerText, e.tagName === 'INPUT' && R === 'botón' ? e.value : '']).concat(e.title, dibujos(e)).map(function (x) { return limpio(String(x || '').replace(OCULTAS, ''), 70); })
      .filter(function (x, i, l) { return voces(x) && v.indexOf(voces(x)) < 0 && l.indexOf(x) === i; });
    o.sort(function (a, b) { return compra(e, b) + ACCION.test(voces(b)) - compra(e, a) - ACCION.test(voces(a)); });
    return '«' + n + '»' + (o.length ? ' (también dice «' + limpio(o.join(' · '), 60) + '»)' : '');
  }
  function envio(e) { var t = e.tagName, ty = (e.type || '').toLowerCase(); return (t === 'BUTTON' && (ty === 'submit' || !e.getAttribute('type')) && e.form) || (t === 'INPUT' && (ty === 'submit' || ty === 'image')); }
  /* La dirección delicada a la que envía ese botón. */
  function aDonde(e) {
    var f = e.form || e.closest('form');
    return f && envio(e) && [e.getAttribute('formaction'), f.getAttribute('action')].filter(function (x) { return x && (vaA(x) || RIESGO.test(x)); })[0] || '';
  }
  /* La ventana de la página donde está e, también una que no dice que lo es: tapa el centro, tiene un telón detrás o es una
     caja encima de la página que pregunta algo delicado. Una barra fija o una página entera fija no lo son. */
  var VENTANA = 'dialog,[role=dialog],[role=alertdialog],[aria-modal=true]';
  function ventana(e) {
    var v = e.closest(VENTANA), W = innerWidth, H = innerHeight; if (v) return v;
    var sobre = function (x) { return limpio(document.body.innerText).length > limpio(x.innerText).length + 10; };
    var telon = function () {
      for (var b = document.elementFromPoint(W / 2, 4); b && b !== document.body; b = b.parentElement) { var r = b.getBoundingClientRect(); if (getComputedStyle(b).position === 'fixed' && r.width >= W * 0.9 && r.height >= H * 0.9) return sobre(b); }
      return false;
    };
    for (var x = e.parentElement; x && x !== document.body; x = x.parentElement) {
      var p = getComputedStyle(x).position; if (p !== 'fixed' && p !== 'absolute') continue;
      var r = x.getBoundingClientRect(), medio = r.left <= W / 2 && r.right >= W / 2 && r.top <= H / 2 && r.bottom >= H / 2;
      if (((p === 'fixed' && medio) || telon() || (r.height <= H * 0.75 && preguntaAlgo(x))) && sobre(x)) v = x;
    }
    return v;
  }
  function preguntaAlgo(x) { var t = textoDe(x, null); return /\?/.test(t) && !!delicado(t); }
  /* Lo que solo cierra, con la palabra exacta. En la pestaña de un agente, también lo que vuelve o dice que no. */
  var SOLO_X = /^\s*[x×✕✖✗╳]\s*$/i, CIERRA = /^(?:cerrar|close)$/, VUELVE = /^(?:volver|regresar|atras|(?:go )?back|not now|ahora no)$/, NIEGA = /^(?:no(?: (?:gracias|thanks|thank you|volver|cancelar|cancel))?|cancelar|cancela|cancel)$/;
  var GRAVE = /\b(?:est[ae]s? segur[oa]s?|are you sure|deshacer|undone|undo|permanentemente|permanently|irreversible)\b/, RESPONDE = new RegExp('^(?:' + DELICADO.responde + ')\\b');
  /* Lo que pregunta un texto, si es algo delicado: esa frase (primero la de dinero). */
  function delicado(t) {
    var galletas = /cookies/i.test(t);
    return t.split(/[.?!\n]+/).map(function (x) { return limpio(x); }).filter(function (x) {
      var v = voces(x), re = new RegExp(ACCION.source, 'g'), m; if (GRAVE.test(v) || (!galletas && RIESGO.test(claro(x)))) return true;
      while ((m = re.exec(v))) if (!DE_PASO.test(v.slice(re.lastIndex)) && !(galletas && /^(?:acep|accept|recha|reject|decl)/.test(m[0]))) return true;
      return false;
    }).sort(function (a, b) { return RIESGO.test(claro(b)) - RIESGO.test(claro(a)); })[0] || '';
  }
  /* «Rechazar todas» de un aviso de cookies: solo lo cierra. */
  var AVISO_COOKIES = /\b(?:usa|usamos|utiliza|utilizamos|uso de|use|uses|using|politica de|aceptar|acepta|acepto|accept|gestionar|manage) (?:\w+ ){0,3}cookies\b|\bcookies (?:policy|settings|preferences|propias|de terceros|necesarias|esenciales|tecnicas)\b/;
  function galletas(e) {
    var n = nombres(e).concat(dibujos(e)); if (!n.length || !n.every(function (x) { return /^(?:rechazar|reject|decline)(?: (?:todo|todas?|todos|all|las|los|the|cookies|opcionales|optional))*$/.test(voces(x)); })) return false;
    var f = ventana(e) || filaDe(e, [e]), t = f ? textoDe(f, e) : ''; return AVISO_COOKIES.test(voces(t)) && !COSA.test(voces(t)) && !delicado(t) &&
      (!prestada || n.every(function (x) { return /\bcookies\b/.test(voces(x)); }) || soloCookies(f));
  }
  /* Las frases de siempre de un aviso de cookies: hablan de uno de estos temas y no traen ninguna palabra de fuera de la lista. */
  var TEMA_AVISO = /\b(?:preferencias?|preferences?|consentimiento|consent|experiencia|experience|trafico|traffic|analisis|analiticas?|analytics|publicidad|advertising|socios|partners|privacidad|privacy|al (?:continuar|hacer clic|pulsar|aceptar)|by (?:clicking|continuing|accepting))\b/;
  var FRASE_AVISO = new RegExp('^(?:(?:(?:nuestros|our) (?:\\d+ )?(?:socios|partners)|' +
    'privacidad|politica|valoramos|respetamos|importa|privacy|policy|value|respect|preferencias?|consentimiento|experiencia|trafico|analisis|analiticas?|publicidad|anuncios|personalizad[oa]s?|contenidos?|navegacion|sitio|web|pagina|uso|momento|clic|terceros|' +
    'al|continuar|continuas|navegando|hacer|pulsar|aceptar|aceptas|rechazar|rechazarlas|aceptarlas|cambiar|cambiarlas|modificar|gestionar|configurar|retirar|personalizar|mejorar|analizar|medir|mostrar|mostrarte|ofrecer|ofrecerte|recordar|usar|usamos|utilizamos|ayudan?|puedes|puede|das|nos|' +
    'tus?|sus?|nuestr[oa]s?|el|la|los|las|lo|un|una|de|del|en|con|para|por|y|o|e|que|a|cualquier|todo|todas?|este|esta|mas|mejor|tambien|cuando|quieras|' +
    'preferences?|consent|experience|traffic|analytics|advertising|ads|personali[sz]ed?|content|browsing|site|website|use|time|settings|third|party|parties|' +
    'by|clicking|continuing|accepting|accept|reject|agree|continue|browse|change|manage|update|customi[sz]e|improve|enhance|analy[sz]e|measure|show|provide|offer|remember|help|helps|you|we|us|can|may|' +
    'your|our|the|this|these|they|them|it|an?|of|in|on|with|for|to|and|or|that|at|any|all|more|better|also|how|is|are)(?: |$))+$');
  /* Todo lo que dice, título y cada frase, nombra las cookies o es de las de siempre en esos avisos. */
  function soloCookies(f) {
    var w = document.createTreeWalker(f, NodeFilter.SHOW_TEXT), b = new Map(), n, x;
    while ((n = w.nextNode())) {
      x = n.parentElement; if (!limpio(n.nodeValue) || !visible(x) || (x.closest(CONTROL) && f.contains(x.closest(CONTROL)))) continue;
      while (x !== f && /^inline/.test(getComputedStyle(x).display)) x = x.parentElement;
      b.set(x, (b.get(x) || '') + n.nodeValue);
    }
    return Array.from(b.values()).concat(f.getAttribute('aria-label') || [], dibujos(f)).every(function (t) { return t.split(/[.?!]+/).every(function (y) { y = voces(y); return !y || /\bcookies\b/.test(y) || (TEMA_AVISO.test(y) && FRASE_AVISO.test(y)); }); });
  }
  /* ¿Hay en la ventana otro botón que cierra, vuelve o dice que no? Entonces no se sabe cuál es solo cerrar. */
  function otroCierra(v, e) {
    return lista(SEL).concat(tarjetas(true)).some(function (o) {
      return o !== e && v.contains(o) && !o.contains(e) && !e.contains(o) && nombres(o).concat(dibujos(o)).some(function (x) { var y = voces(x); return SOLO_X.test(x) || CIERRA.test(y) || VUELVE.test(y) || NIEGA.test(y); });
    });
  }
  /* Un botón de una ventana, o un «Sí, claro» junto a su pregunta. En la pestaña prestada el agente solo cierra la ventana, si
     un solo botón la cierra; lo
     demás es de Juan, diga lo que diga. En la de un agente piden su sí los de una que pregunta algo delicado, y el «No» o el
     «Cancelar» de una que habla de una reserva, un plan o un pedido, si no es el de un formulario. */
  function confirma(e) {
    var campo = e.isContentEditable || (/^(INPUT|TEXTAREA|SELECT)$/.test(e.tagName) && rol(e) !== 'botón'), n = nombres(e).concat(dibujos(e)), v = ventana(e);
    if (campo && !(v && prestada && /^(checkbox|radio)$/.test(e.type))) return '';
    var son = function (re) { return n.length && n.every(function (x) { return SOLO_X.test(x) || re.test(voces(x)); }); };
    var f = v || (n.some(function (x) { return RESPONDE.test(voces(x)); }) ? filaDe(e, [e]) : null); if (!f) return '';
    var t = (f.getAttribute('aria-label') || '') + '. ' + textoDe(f, e), d = delicado(t), y = voces(t);
    if (v) {
      if (galletas(e) || (son(CIERRA) && !/\b(?:cerrar|close)\b/.test(y) && !(prestada && otroCierra(v, e)))) return '';
      if (prestada) return 'Tocar ' + nombrado(e);
      if (son(VUELVE)) return '';
      if (son(NIEGA)) return COSA.test(y) && !(son(/^cancel/) && deFormulario(v)) ? 'Tocar ' + nombrado(e) + ' (en «' + limpio(t.replace(/^[. ]+/, ''), 90) + '»)' : '';
    }
    return d ? 'Tocar ' + nombrado(e) + ' (contesta «' + limpio(d, 90) + '»)' : '';
  }
  function deFormulario(v) {
    return Array.prototype.slice.call(v.querySelectorAll('input:not([type=hidden]),textarea,select')).some(visible) && botones(v).some(function (b) { return nombres(b).some(function (x) { return /^(?:guardar|save|salvar|actualizar|update|aplicar|apply)\b/.test(voces(x)); }); });
  }
  /* ¿Este toque compra, paga, envía, borra, cancela, sale o confirma? Devuelve qué haría, o "" si es seguro. */
  function riesgo(e) {
    var texto = etiqueta(e), dicho = nombrado(e), t = e.tagName, ty = (e.type || '').toLowerCase();
    var href0 = t === 'A' ? (e.getAttribute('href') || '') : '';
    /* Un botón dentro de un enlace también va a su dirección. */
    var enlace = t === 'A' ? e : e.closest('a[href]'), va = enlace ? enlace.getAttribute('href') : '';
    if (vaA(va)) return 'Abrir ' + dicho + ' (' + dir(va) + ')';
    if (actua(e)) return 'Tocar ' + dicho + '';
    if (agente) { var c = confirma(e); if (c) return c; }
    /* Un enlace es ir a otra página: se juzga por su dirección. El texto solo cuenta si es corto (un botón «Pagar ahora»), no una tarjeta entera. */
    if (href0 && !/^\s*javascript:/i.test(href0)) {
      if (LEER_URL.test(href0)) return '';
      var corto = limpio(e.getAttribute('aria-label') || e.innerText || '', 200);
      if (corto.length <= 30 && compra(e, corto)) return 'Tocar ' + dicho + '';
      var otra = !/^\s*#/.test(href0);
      if ((!otra || corto.length <= 60) && cambiaCuenta(e, otra)) return 'Tocar ' + dicho + '' + DE_CUENTA;
      return '';
    }
    /* Una tarjeta sin enlace (un pedido entero): su texto largo no cuenta; solo su nombre y sus botones de adentro. */
    var largo = limpio(e.innerText || '', 200).length > 60;
    if (largo && t !== 'A' && t !== 'BUTTON' && t !== 'INPUT') {
      var hijos = Array.prototype.slice.call(e.children || []).filter(function (h) { return h.tagName === 'BUTTON' || (h.getAttribute('role') || '') === 'button'; });
      var nombres = [e.getAttribute('aria-label') || '', e.title || ''].concat(hijos.map(function (h) { return limpio(h.innerText || h.getAttribute('aria-label') || '', 60); }));
      if (nombres.some(function (x) { return x && compra(e, x); }) || hijos.some(actua)) return 'Tocar ' + dicho + '';
    } else if (compra(e, texto) || compra(e, e.value) || compra(e, e.title) || (/^(botón|menú)$/.test(rol(e)) && [e.innerText].concat(dibujos(e)).some(function (x) { return compra(e, x); }))) return 'Tocar ' + dicho + '';
    var f = e.form || (e.closest && e.closest('form'));
    var envia = envio(e);
    if (f) {
      var clave = f.querySelector('input[type=password]');
      if (envia && clave) return 'Enviar el formulario con contraseña (' + dicho + ')';
      var a0 = aDonde(e);
      if (a0) return 'Enviar el formulario a ' + dir(a0);
      var ver = (f.method || 'get').toLowerCase() === 'get' && deFiltro(e) && GUARDA.test(llano(texto));   // «Guardar» de un filtro
      var campos = Array.prototype.slice.call(f.querySelectorAll(CAMPOS)), galletas = COOKIES.test(llano(texto)) && !campos.some(function (x) { return !/^(checkbox|radio|submit|button)$/.test(x.type || ''); });
      if (envia && !busqueda(f) && !(soloBuscar(e) && busquedaDestino(f)) && !ver && !galletas) return 'Enviar el formulario (' + dicho + ')' + (GUARDA.test(llano(texto)) && !campos.some(sensible) ? DE_CUENTA : '');
    }
    var hijosQue = largo && t !== 'A' && t !== 'BUTTON' && t !== 'INPUT' ? hijos : [];
    if (cambiaCuenta(e, false) || hijosQue.some(function (h) { return cambiaCuenta(h, false); })) return 'Tocar ' + dicho + '' + DE_CUENTA;
    return '';
  }
  /* Una lista nativa (<select>) se lee como lo que es, con sus opciones (13-dic-2026): tocarla abriría el selector del
     aparato, que nadie puede usar desde aquí; se elige con escribir. `cabe` = letras que caben (el Hub guarda 110 por línea). */
  function opciones(e, cabe) {
    var out = [], n = e.options.length, largo = 0;
    for (var i = 0; i < n; i++) {
      var o = e.options[i], t0 = limpio(o.text) || limpio(o.value), t = verOpcion(e, o); if (!t || o.disabled) continue;
      if (t === t0) t = limpio(t, 24);
      if (out.length && largo + t.length + 2 > cabe) return out.join(', ') + ' +' + (n - i);
      out.push(t); largo += t.length + 2;
    }
    return out.join(', ');
  }
  /* La pestaña de un agente (a.agente; SesionAgente.swift): ahí nadie ve ni puede usar lo nativo del aparato. El selector de
     archivos no se abre: ni al tocar el campo, ni cuando la página lo dispara con input.click() hasta 3 s después de un
     toque del agente (el clic se frena aquí; los eventos son los mismos en todos los mundos). Fuera de esa ventana no se
     frena nada: si Juan usa la pestaña con el dedo, su selector abre como siempre. Los archivos van con adjuntar. */
  var agente = false, prestada = false, toqueAgente = 0, avisoNativo = '';
  var ARCHIVOS = 'Eso abre el selector de archivos del aparato y un agente no lo puede usar: no se abrió. Los archivos van con adjuntar (los de la bandeja), con este número o el del campo de archivos.';
  function esArchivos(e) { return !!e && e.tagName === 'INPUT' && (e.type || '').toLowerCase() === 'file'; }
  window.addEventListener('click', function (ev) {
    if (!esArchivos(ev.target) || Date.now() - toqueAgente > 3000) return;
    ev.preventDefault(); avisoNativo = ARCHIVOS;
  }, true);
  /* Los números viven aquí (el mundo de la app), no en el HTML: la página no ve marcas de Alma. */
  var ids = new Map(), deEl = new WeakMap();
  function marcar(e) { var id = deEl.get(e); if (!id) { id = String(++n); deEl.set(e, id); ids.set(id, e); } return id; }
  function buscar(id) { var e = ids.get(String(id).replace(/[^0-9]/g, '')); return e && e.isConnected ? e : null; }
  function olvidar() { ids.forEach(function (e, id) { if (!e.isConnected) ids.delete(id); }); }
  /* Pausa de privacidad: el detector (Navegador.jsPrivada) corre en este mismo mundo. */
  /* Con «Listo» (libre) la página se puede leer aunque el campo siga ahí, salvo que tenga el cursor o sea un captcha o una llave. */
  /* Sin la respuesta del detector no se lee ni se toca nada: «falta», todavía no cargó (la app vuelve a intentar); «fallo», se dice. */
  var libre = false;
  function privada() {
    var hay = typeof window.__almaPrivada === 'function', p = null;
    try { p = hay ? window.__almaPrivada() : null; } catch (x) {}
    if (!p || typeof p.motivo !== 'string') return { ok: false, sin_detector: hay ? 'fallo' : 'falta',
      error: 'No pude comprobar si esta página muestra algo privado, así que no la leí ni la toqué. Prueba otra vez en un momento o sigue con otra página.' };
    if (!p.motivo || (libre && p.motivo !== 'captcha' && p.motivo !== 'llave' && !p.enfocado)) return null;
    return { te_toca: true, motivo: p.motivo };
  }
  /* Lo único que corre sin preguntarle al detector: no saca nada de la página ni la cambia. */
  var SIN_PREGUNTAR = /^(medir|bajar|limpiar)$/;
  /* Tarjetas que se tocan enteras sin ser enlace ni botón (un div con el clic de React): se ven por su cursor de mano. */
  var clicPorEstilo = new WeakSet();
  function tarjetas(todas) {
    var out = [], todos = document.querySelectorAll('div,li,article,section'), solo = !todas && todos.length > 400, tope = todas ? 400 : 40;
    for (var i = 0; i < todos.length && out.length < tope; i++) {
      var e = todos[i];
      if (solo && !enPantalla(e.getBoundingClientRect())) continue;
      if (e.closest('#__alma_senal') || e.matches(SEL) || (e.parentElement && e.parentElement.closest(SEL))) continue;
      if (getComputedStyle(e).cursor !== 'pointer') continue;
      if (e.parentElement && getComputedStyle(e.parentElement).cursor === 'pointer') continue;   // el más externo
      if (!visible(e) || !limpio(e.innerText || '')) continue;
      var b = e.getBoundingClientRect(), area = Math.max(1, b.width * b.height), tapa = false;
      e.querySelectorAll(SEL).forEach(function (h) { var c = h.getBoundingClientRect(); if (c.width * c.height / area >= 0.8) tapa = true; });
      if (tapa) continue;   // ya lo cubre un enlace o botón de adentro
      clicPorEstilo.add(e); out.push(e);
    }
    return out;
  }
  /* El toque como el de un dedo: en el centro del elemento, con coordenadas. Antes, ¿algo lo tapa (un aviso, un banner)? */
  function bajoElDedo(e) {
    var b = e.getBoundingClientRect(), x = b.left + b.width / 2, y = b.top + Math.min(b.height / 2, 40), arriba = document.elementFromPoint(x, y);
    return { x: x, y: y, arriba: arriba, tapa: !!arriba && arriba !== e && !e.contains(arriba) && !arriba.contains(e) && arriba.control !== e };
  }
  function tapado(e) {
    var p = bajoElDedo(e), arriba = p.arriba;
    if (p.tapa) {
      var cosa = arriba.closest(SEL) || arriba;
      /* Un aviso o un anuncio que tapa (Juan, 13-dic-2026: «que no frene el progreso»): se salta solo (AvisosReglas.js) y
         quien llama vuelve a tocar. Nunca pagos, cuentas ni borrar; nunca se acepta lo que ofrece. */
      var cerro = window.__almaAvisos ? window.__almaAvisos(arriba, e) : '';
      if (cerro) return { ok: false, tapado: true, aviso_cerrado: cerro, tapado_por: rol(cosa) + ' · aviso cerrado (' + cerro + ')' };
      return { ok: false, tapado: true, tapado_por: rol(cosa) + ' · ' + (etiqueta(arriba.closest('div,section,aside,dialog') || arriba) || arriba.tagName.toLowerCase()) + ' (pantalla de ' + innerWidth + ' × ' + innerHeight + ')', id_tapa: marcar(cosa),
        instruccion: typeof AVISO_INSTRUCCION === 'string' ? AVISO_INSTRUCCION : 'Algo tapa ese elemento (un aviso o un banner). Ciérralo (el id_tapa si es una X o «ahora no») y vuelve a leer_pagina.' };
    }
    return p;
  }
  /* Antes de rendirse: una barra fija (la de abajo del sitio, un encabezado) puede tapar el centro de la pantalla. Se
     acomoda el elemento arriba, abajo o lo más cerca y se vuelve a mirar. Si igual queda tapado, lo dice. */
  function alcanzar(e) {
    var pto = tapado(e); if (!pto.tapado || pto.aviso_cerrado) return pto;
    var modos = ['start', 'end', 'nearest'];
    for (var i = 0; i < modos.length; i++) {
      try { e.scrollIntoView({ block: modos[i], inline: 'nearest' }); } catch (x) {}
      var otro = tapado(e); if (!otro.tapado || otro.aviso_cerrado) return otro;
    }
    return pto;
  }
  /* El botón que tapa a e y se llama igual (la copia visible del mismo botón), o null. Nunca una lista ni algo delicado. */
  function gemelo(e) {
    var a = bajoElDedo(e).arriba, g = a && a.closest ? a.closest(SEL) : null, n = voces(nombrado(e));
    if (!g || g === e || g.tagName === 'SELECT' || !n || !visible(g) || riesgo(g) || esArchivos(g) || sensible(g)) return null;
    return voces(nombrado(g)) === n ? g : null;
  }
  function despachar(e, p) {
    var d = p.arriba && e.contains(p.arriba) ? p.arriba : e;
    var o = { bubbles: true, cancelable: true, view: window, clientX: p.x, clientY: p.y, pointerType: 'touch', isPrimary: true, pointerId: 1, button: 0 };
    var toque = function (tipo) { try { var tt = new Touch({ identifier: 1, target: d, clientX: p.x, clientY: p.y }); d.dispatchEvent(new TouchEvent(tipo, { bubbles: true, cancelable: true, touches: tipo === 'touchend' ? [] : [tt], changedTouches: [tt] })); } catch (x) {} };
    toque('touchstart');
    try { d.dispatchEvent(new PointerEvent('pointerdown', o)); } catch (x) {}
    d.dispatchEvent(new MouseEvent('mousedown', o));
    try { d.dispatchEvent(new PointerEvent('pointerup', o)); } catch (x) {}
    toque('touchend');
    d.dispatchEvent(new MouseEvent('mouseup', o));
    if (e.focus) try { e.focus({ preventScroll: true }); } catch (x) {}
    e.click();
  }
  var SEL = 'a[href],button,input:not([type=hidden]),select,textarea,summary,[role=button],[role=link],[role=checkbox],[role=switch],[role=tab],[role=menuitem],[role=option],[role=radio],[role=textbox],[role=searchbox],[role=combobox],[contenteditable=""],[contenteditable=true],[onclick]';

  function estado() {
    var avisos = [];
    document.querySelectorAll('[role=alert],[role=status],[aria-live=assertive],[aria-live=polite],.toast,.snackbar,.alert,.notification,.flash,.notice').forEach(function (a) {
      if (a.closest('#__alma_senal')) return;
      var t = limpio(a.innerText, 160); if (t && visible(a) && avisos.indexOf(t) < 0) avisos.push(t);
    });
    var b = document.body ? document.body.innerText || '' : '';
    return { url: location.href, titulo: document.title, firma: b.length + ':' + document.getElementsByTagName('*').length, aviso: limpio(avisos.join(' · '), 300) };
  }

  /* Sin acentos y en minúsculas, para buscar lo que Alma pide (para). */
  function llano(s) { return String(s || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, ''); }
  /* ── Leer rápido (idea de Obscura): el texto principal tipo Readability, sin esperar al dibujo completo ── */
  var FUERA = 'nav,header,footer,aside,[role=navigation],[role=banner],[role=contentinfo],[role=complementary],[aria-hidden=true],script,style,noscript,template';
  /* Puntos como Readability: cada párrafo suma a su contenedor (y la mitad al de arriba); muchos enlaces restan. */
  function principal() {
    var puntos = new Map(), mejor = null, max = 0;
    document.querySelectorAll('p,pre,li,td,blockquote,dd,h2,h3').forEach(function (e) {
      if (e.closest(FUERA) || e.closest('#__alma_senal')) return;
      var t = limpio(e.textContent); if (t.length < 25) return;
      var s = 1 + (t.split(/[,،、]/).length - 1) + Math.min(3, Math.floor(t.length / 100));
      var a = e.parentElement, b = a && a.parentElement;
      if (a) puntos.set(a, (puntos.get(a) || 0) + s);
      if (b) puntos.set(b, (puntos.get(b) || 0) + s / 2);
    });
    puntos.forEach(function (s, e) {
      if (e === document.documentElement) return;
      var total = limpio(e.textContent).length || 1, enl = 0;
      e.querySelectorAll('a').forEach(function (a) { enl += limpio(a.textContent).length; });
      var f = s * (1 - Math.min(1, enl / total));
      if (f > max) { max = f; mejor = e; }
    });
    var raiz = mejor || document.querySelector('main,[role=main],article') || document.body;
    var texto = raiz ? String(raiz.innerText || '') : '';
    if (texto.replace(/\s+/g, '').length < 200) { raiz = document.querySelector('main,[role=main],article') || document.body; texto = raiz ? String(raiz.innerText || '') : ''; }
    var h1 = document.querySelector('h1');
    if (h1 && raiz && !raiz.contains(h1) && visible(h1)) texto = limpio(h1.innerText, 200) + '\n' + texto;
    return texto.replace(/[ \t]+/g, ' ').replace(/\n\s*\n+/g, '\n').trim();
  }
  /* Los formularios a la vista: sus campos y su botón de enviar, con los mismos números de la lista. */
  function formularios() {
    var out = [];
    document.querySelectorAll('form').forEach(function (f) {
      if (out.length >= 6 || f.closest('#__alma_senal') || !visible(f)) return;
      var campos = [], boton = '';
      f.querySelectorAll(SEL).forEach(function (e) {
        if (e.disabled || !visible(e)) return;
        var R = rol(e), ty = (e.getAttribute('type') || '').toLowerCase();
        if (R === 'botón') { if (!boton && (ty === 'submit' || ty === 'image' || (e.tagName === 'BUTTON' && !ty))) boton = marcar(e) + ' · ' + (etiqueta(e) || 'Enviar'); return; }
        if (R === 'enlace') return;
        campos.push(marcar(e) + ' · ' + (etiqueta(e) || 'sin nombre') + (R === 'contraseña' || sensible(e) ? ' (lo escribe Juan)' : ''));
      });
      if (!campos.length) return;
      var nom = f.getAttribute('aria-label') || '';
      if (!nom) { var h = f.querySelector('legend,h1,h2,h3,h4'); if (h) nom = h.innerText; }
      var o = { nombre: limpio(nom, 60) || (busqueda(f) ? 'Búsqueda' : 'Formulario'), campos: campos.slice(0, 12) };
      if (boton) o.enviar = boton + (busqueda(f) ? '' : ' ⚠');
      out.push(o);
    });
    return out;
  }
  /* Fotos, videos, mapas o lienzos grandes a la vista: lo que el texto no cuenta (entonces va la captura). */
  function medios() {
    var n = 0, area = 0, A = innerWidth * innerHeight || 1;
    document.querySelectorAll('img,video,canvas,iframe,svg,picture,[style*="background-image"]').forEach(function (e) {
      if (e.closest('#__alma_senal')) return;
      var r = e.getBoundingClientRect(); if (!enPantalla(r)) return;
      var w = Math.min(r.right, innerWidth) - Math.max(r.left, 0), h = Math.min(r.bottom, innerHeight) - Math.max(r.top, 0);
      if (w <= 0 || h <= 0 || w * h < A * 0.08 || !visible(e)) return;
      n++; area += w * h;
    });
    return { medios: n, pantalla: Math.min(1, Math.round(100 * area / A) / 100) };
  }
  /* ¿Está lista? Lo mide el vigía (LecturaPagina.jsVigia); sin él, las peticiones ya terminadas de la página. */
  var RUEDAS = '[aria-busy=true],[role=progressbar],progress,.spinner,.loader,.loading,.skeleton,.shimmer,[class*=spinner],[class*=Spinner],[class*=loader],[class*=Loader],[class*=skeleton],[class*=Skeleton],[class*=shimmer],[class*=Shimmer]';
  function ruedas() {
    var n = 0;
    document.querySelectorAll(RUEDAS).forEach(function (e) {
      if (n > 20 || e === document.body || e === document.documentElement || e.closest('#__alma_senal')) return;
      if (e.getAttribute('role') === 'progressbar' && e.getAttribute('aria-valuenow') && e.getAttribute('aria-valuenow') === e.getAttribute('aria-valuemax')) return;
      var r = e.getBoundingClientRect(); if (r.width < 8 || r.height < 8 || !enPantalla(r) || !visible(e)) return;
      n++;
    });
    return n;
  }
  function medir() {
    var v = window.__almaVigia, ahora = performance.now(), ult = 0;
    try {
      performance.getEntriesByType('resource').forEach(function (x) { if (x.responseEnd > ult) ult = x.responseEnd; });
      var nv = performance.getEntriesByType('navigation')[0]; if (nv && nv.responseEnd > ult) ult = nv.responseEnd;
    } catch (x) {}
    if (v && v.red > ult) ult = v.red;
    return { estado: document.readyState, red: Math.round(ahora - ult), dom: v ? Math.round(ahora - v.dom) : 10000, ruedas: ruedas() };
  }

  function leer(para, conMedida) {
    limpiarSenal(); olvidar();
    var palabras = llano(para).split(/[^a-z0-9ñ]+/).filter(function (w) { return w.length > 2; });
    var importa = function (l) { var x = llano(l); for (var i = 0; i < palabras.length; i++) if (x.indexOf(palabras[i]) >= 0) return true; return false; };
    var dentro = [], fuera = [], vistos = {};
    Array.prototype.slice.call(document.querySelectorAll(SEL)).concat(tarjetas()).forEach(function (e) {
      if (e.closest('#__alma_senal') || e.disabled || !visible(e)) return;
      var r = e.getBoundingClientRect(), R = rol(e), txt = etiqueta(e);
      if (!txt && R !== 'campo' && R !== 'contraseña') return;
      var l = marcar(e) + ' · ' + R + ' · ' + (txt || 'sin nombre');
      if (R === 'casilla' || (R === 'opción' && e.tagName === 'INPUT')) l += e.checked ? ' (marcada)' : ' (sin marcar)';
      else if (R === 'contraseña') l += ' (la escribe Juan)';
      else if (R === 'lista') {
        if (e.selectedIndex >= 0) l += ' = «' + limpio(verOpcion(e, e.options[e.selectedIndex]), 60) + '»';
        var cabe = 108 - l.length - 13, op = cabe >= 12 ? opciones(e, cabe) : ''; if (op) l += ' (opciones: ' + op + ')';
      }
      else if (R === 'campo' && e.tagName !== 'A' && !sensible(e)) { var v = limpio(e.isContentEditable ? e.innerText : e.value, 40); if (v) l += personal(e) ? ' = ' + verValor(e, 40) : ' = «' + verValor(e, 40) + '»'; }
      else if (R === 'campo' && sensible(e)) l += ' (dato sensible: lo escribe Juan)';
      if (riesgo(e)) l += ' ⚠';
      var clave = R + '|' + txt; if (vistos[clave] > 2) return; vistos[clave] = (vistos[clave] || 0) + 1;   // «Ver más» ×40: solo 3
      var p = palabras.length && importa(txt) ? -1e6 : 0;   // lo que Alma busca va primero
      if (enPantalla(r)) dentro.push({ y: r.top + p, l: l }); else fuera.push({ y: p ? p : Math.abs(r.top), l: l + (r.top < 0 ? ' (más arriba)' : ' (más abajo)') });
    });
    dentro.sort(function (a, b) { return a.y - b.y; });
    fuera.sort(function (a, b) { return a.y - b.y; });
    /* Barato (lección de agent-browser): la lista numerada y poco texto. Con «para», solo las líneas que importan. */
    var lista = dentro.slice(0, 50).concat(fuera.slice(0, Math.max(10, 70 - Math.min(50, dentro.length)))).map(function (x) { return x.l; });
    /* Sin «para», el texto principal (tipo Readability); con «para», las líneas de toda la página que importan. */
    var texto = principal();
    if (palabras.length) {
      var todo = document.body ? String(document.body.innerText || '') : '';
      var hay = todo.split('\n').map(function (x) { return limpio(x); }).filter(function (x) { return x && importa(x); });
      if (hay.length) texto = hay.slice(0, 60).join('\n');
    }
    var max = palabras.length ? 1500 : 2500;
    var sc = document.scrollingElement || document.documentElement;
    var pos = sc.scrollHeight > innerHeight ? Math.round(100 * sc.scrollTop / Math.max(1, sc.scrollHeight - innerHeight)) : 100;
    var out = { titulo: document.title, url: location.href, elementos: lista, total: dentro.length + fuera.length,
      texto: texto.length > max ? texto.slice(0, max - 1) + '…' : texto, bajado: pos + '%', nota: '⚠ = compra, paga, envía, borra, confirma o cambia algo de una cuenta: pide permiso antes de tocarlo. «tarjeta» = un bloque que se toca entero (un pedido, una reserva).' };
    var fs = formularios(); if (fs.length) out.formularios = fs;
    if (conMedida) { var md = medios(); out.medida = { caracteres: texto.length, elementos: dentro.length, medios: md.medios, pantalla: md.pantalla }; }
    if (agente && avisoNativo) { out.aviso_nativo = avisoNativo; avisoNativo = ''; }   /* la página quiso abrir el selector después del toque */
    return out;
  }

  /* ── El señalador: un círculo durazno con su etiqueta y una flechita, encima de todo, sin tapar los toques ── */
  var senal = null, reloj = 0;
  /* El botón que solo toca Juan (teToca). Su marca no se va con otro toque y se esconde mientras algo lo tape. */
  var suyo = null;
  function limpiarSenal() { suyo = null; cancelAnimationFrame(reloj); if (senal) { senal.host.remove(); senal = null; } }
  document.addEventListener('pointerdown', function (ev) { if (senal && (!suyo || ev.composedPath().indexOf(suyo) >= 0)) limpiarSenal(); }, true);
  /* ya: teToca la dejó a la vista. */
  function senalar(id, texto, ya) {
    limpiarSenal();
    var e = buscar(id); if (!e) return { error: 'No encuentro ese elemento. Vuelve a leer la página (leer_pagina).' };
    var quieto = reducido();
    if (!ya) try { e.scrollIntoView({ block: 'center', inline: 'nearest', behavior: quieto ? 'auto' : 'smooth' }); } catch (x) { e.scrollIntoView(); }
    var host = document.createElement('div'); host.id = '__alma_senal';
    host.style.cssText = 'all:initial;position:fixed;inset:0;pointer-events:none;z-index:2147483647';
    var sh = host.attachShadow ? host.attachShadow({ mode: 'closed' }) : host;
    sh.innerHTML = '<style>' +
      '.aro{position:fixed;border:3px solid ' + CORAL + ';border-radius:16px;box-shadow:0 0 0 4px rgba(233,130,106,.25),0 6px 18px rgba(0,0,0,.18);box-sizing:border-box}' +
      '.pulso{animation:p 1.6s ease-out infinite}@keyframes p{0%{box-shadow:0 0 0 0 rgba(233,130,106,.55),0 6px 18px rgba(0,0,0,.18)}100%{box-shadow:0 0 0 16px rgba(233,130,106,0),0 6px 18px rgba(0,0,0,.18)}}' +
      '.et{position:fixed;max-width:min(78vw,320px);background:' + CORAL + ';color:#fff;font:600 15px/1.3 -apple-system,system-ui,Montserrat,sans-serif;padding:9px 13px;border-radius:14px;box-shadow:0 6px 18px rgba(0,0,0,.22);box-sizing:border-box}' +
      '.fl{position:fixed;width:0;height:0;border-left:9px solid transparent;border-right:9px solid transparent}' +
      '.ab{border-top:10px solid ' + CORAL + '}.ar{border-bottom:10px solid ' + CORAL + '}' +
      '</style><div class="aro' + (quieto ? '' : ' pulso') + '"></div><div class="fl"></div><div class="et"></div>';
    var aro = sh.querySelector('.aro'), et = sh.querySelector('.et'), fl = sh.querySelector('.fl');
    et.textContent = limpio(texto, 90) || 'Aquí';
    (document.body || document.documentElement).appendChild(host);
    senal = { host: host };
    function pintar() {
      if (!senal || !e.isConnected) { limpiarSenal(); return; }
      if (suyo) host.style.visibility = bajoElDedo(e).tapa ? 'hidden' : '';
      var r = e.getBoundingClientRect(), m = 6;
      var x = Math.max(2, r.left - m), y = r.top - m, w = Math.min(innerWidth - 4, r.width + 2 * m), h = r.height + 2 * m;
      if (r.width < 40 && r.height < 40) { var c = Math.max(r.width, r.height) + 2 * m + 8; x = r.left + r.width / 2 - c / 2; y = r.top + r.height / 2 - c / 2; w = h = c; aro.style.borderRadius = '50%'; }
      aro.style.left = x + 'px'; aro.style.top = y + 'px'; aro.style.width = w + 'px'; aro.style.height = h + 'px';
      var eh = et.offsetHeight, ew = et.offsetWidth, arriba = y - eh - 14 > 8;
      var ex = Math.min(Math.max(8, x + w / 2 - ew / 2), innerWidth - ew - 8);
      var ey = arriba ? y - eh - 12 : y + h + 12;
      et.style.left = ex + 'px'; et.style.top = ey + 'px';
      var fx = Math.min(Math.max(ex + 12, x + w / 2 - 9), ex + ew - 30);
      fl.className = 'fl ' + (arriba ? 'ab' : 'ar');
      fl.style.left = fx + 'px'; fl.style.top = (arriba ? ey + eh - 1 : ey - 9) + 'px';
      reloj = requestAnimationFrame(pintar);
    }
    pintar();
    return { ok: true, que: 'Marqué «' + etiqueta(e) + '» en la pantalla de Juan.', riesgo: riesgo(e) || undefined };
  }

  /* La fila de un botón: lo más cercano que se repite (una fila, una tarjeta), su ventana o lo que lo rodea, si dice algo suyo
     y no tiene adentro otro botón igual. Lo que dicen los otros botones, sus íconos y los enlaces de acción no es de la fila. */
  var FILA = 'li,tr,article,[role=row],[role=listitem],dialog,[role=dialog],[role=alertdialog],[aria-modal=true]';
  var CONTROL = 'button,input,select,textarea,summary,[role=button],[role=menuitem],[role=tab],[role=switch],[role=checkbox],[role=combobox]';
  function lista(sel) { return Array.prototype.slice.call(document.querySelectorAll(sel)).filter(visible); }
  /* Un enlace que hace algo («Editar» en cada fila), no uno que nombra la fila. */
  function deAccion(a) {
    var h = a.getAttribute('href') || '', t = limpio(a.innerText); if (/^\s*(#|javascript:|$)/i.test(h)) return true;
    return !!t && lista('a[href]').some(function (x) { return x !== a && x.getAttribute('href') !== h && limpio(x.innerText) === t; });
  }
  /* El texto que se ve de verdad en f, sin `e` ni los otros controles. La hora que corre («hace 3 min») no es otra fila. */
  function textoDe(f, e) {
    var v = [];
    (function baja(n) {
      if (n === e || (e && e.labels && Array.prototype.indexOf.call(e.labels, n) >= 0)) return;
      if (n.nodeType === 3) {
        if (!limpio(n.nodeValue)) return;
        var g = document.createRange(); g.selectNodeContents(n); var r = g.getBoundingClientRect(), s = n.parentElement ? getComputedStyle(n.parentElement) : null;
        if (r.width > 1 && r.height > 1 && r.right + scrollX > 0 && r.bottom + scrollY > 0 && !(s && (s.visibility === 'hidden' || +s.opacity < 0.05))) v.push(n.nodeValue);
        return;
      }
      if (n.nodeType !== 1) return;
      if (n !== f && (n.matches(CONTROL) || (e && n.tagName === 'A' && !n.contains(e) && deAccion(n)))) return;
      if (n.tagName === 'IMG') { if (n.alt && visible(n)) v.push(n.alt); return; }
      for (var i = 0; i < n.childNodes.length; i++) baja(n.childNodes[i]);
    })(f);
    return limpio(sinHora(v.join(' ')));
  }
  function sinHora(t) { return t.replace(/\bhace \d+ [a-zñ]+\.?|\b\d+ ?[a-z]+ ago\b|\b(ahora mismo|just now)\b/gi, ' '); }
  /* Todo lo de la fila, sin recortar: si algo cambia, es otra. Sin fila, el título de la página y los de adentro. */
  function firmaDe(f) {
    if (!f) return [document.title].concat(lista('h1,h2,h3').map(function (h) { return limpio(h.innerText); })).join('\n');
    var v = [limpio(sinHora(String(f.innerText || ''))), f.id, f.getAttribute('data-id') || '', f.getAttribute('data-key') || ''];
    f.querySelectorAll('img,a[href],input[type=hidden],[data-id]').forEach(function (x) { v.push(x.tagName === 'IMG' ? (x.getAttribute('src') || '') + '|' + (x.alt || '') : x.tagName === 'A' ? x.getAttribute('href') : x.value || x.getAttribute('data-id') || ''); });
    return v.join('\n');
  }
  function filaDe(e, otros) {
    var libre = function (f) { return !otros.some(function (x) { return x !== e && f.contains(x); }) && textoDe(f, e); }, f;
    for (f = e.closest(FILA); f; f = f.parentElement && f.parentElement.closest(FILA)) if (libre(f)) return f;
    for (f = e.parentElement; f && f !== document.body; f = f.parentElement) { if (libre(f)) return f; if (otros.some(function (x) { return x !== e && f.contains(x); })) return null; }
    return null;
  }
  /* De quién es un botón: { f, dice, firma, clara }. clara: Juan puede saber cuál es, porque no hay otro igual o porque su fila
     dice algo que las demás no. Lo de un menú abierto es de la fila del que lo abrió. */
  function deQuien(e) {
    var mio = function (x, otros) { var f = filaDe(x, otros), d = f ? limpio(textoDe(f, x), 120) : ''; return { f: f, dice: d, firma: firmaDe(f), clara: f ? !otros.some(function (o) { var g = o !== x && filaDe(o, otros); return !!g && limpio(textoDe(g, o), 120) === d; }) : otros.length < 2 }; };
    var como = function (x) { var t = nombrado(x); return voces(t) || t; }, n = como(e), q = mio(e, lista(SEL).filter(function (x) { return x === e || (!x.contains(e) && !e.contains(x) && como(x) === n); }));
    var ab = lista('[aria-expanded=true]').filter(function (x) { return x !== e && !x.contains(e); }), menu = !!e.closest('[role=menu],[role=menuitem],[role=listbox]');
    if (ab.length === 1 && !e.closest('dialog,[role=dialog],[role=alertdialog]')) {
      var a = mio(ab[0], lista('[aria-expanded],[aria-haspopup]'));
      if (menu || !q.f) return a.f || !a.clara ? a : { f: null, dice: '', firma: a.firma, clara: menu || q.clara };
      q.firma += '\n' + a.firma;
    } else if (menu && !q.f) q.clara = false;
    return q;
  }
  /* Un botón que solo toca Juan: queda a la vista y resaltado, y lo que sale de aquí es cuál es. */
  function teToca(e, que) {
    try { e.scrollIntoView({ block: 'center', inline: 'nearest' }); } catch (x) {}
    var pto = alcanzar(e); if (pto.tapado) return pto;   // no se marca lo que su dedo no alcanza
    var q = deQuien(e), d = limpio((que || nombrado(e)).replace(/^«([^«»]*)»$/, '$1') + porDonde(e) + (q.dice ? ' · ' + q.dice : ''), 120);
    senalar(marcar(e), 'Te toca a ti: ' + d, true); suyo = e;
    return { te_toca: true, motivo: 'boton', que: d };
  }
  /* Si lo delicado es a dónde va, se dice, sin lo que sigue a «?». */
  function porDonde(e) {
    var a = e.closest('a[href]'), va = a ? a.getAttribute('href') : '', f = vaA(va) ? '' : aDonde(e), h = f || va, w = vaA(h), p = '';
    if (!w && !f) return '';
    if (/^\s*javascript:/i.test(h)) p = dir(h); else try { var u = new URL(h, location.href); p = (u.host !== location.host ? u.host : '') + u.pathname; } catch (x) {}
    return ' · ' + (f ? 'envía a ' : 'abre ') + (p.length > 44 ? '…' + p.slice(-43) : p) + (w && voces(p).indexOf(voces(w)) < 0 ? ' («' + voces(w) + '»)' : '');
  }
  function sinSi(e) { return agente ? teToca(e) : { ok: false, error: 'Hay más de un botón así y no se sabe cuál es el que Juan quiere: señálaselo (senalar) y que lo toque él.' }; }
  /* Una dirección delicada en la pestaña prestada: si la página tiene su enlace, ese es el que toca Juan. */
  function dejar(u) {
    var a = lista('a[href]').filter(function (x) { return x.href === u; })[0];
    return a ? teToca(a) : { te_toca: true, motivo: 'boton' };
  }
  /* Lo delicado se detiene: en la pestaña prestada siempre lo toca Juan; en la del agente hace falta su sí, y que se sepa a cuál. */
  function frena(e, r, sello) {
    if (!r) return null;
    if (prestada) return teToca(e);
    var q = deQuien(e); if (!q.clara) return sinSi(e);
    return vale(sello, e, r, q) ? null : pregunta(e, r, q);
  }
  /* Lo que se le preguntó a Juan, por su sello: vive en esta carga de la página, así que en otra ninguno vale. */
  var preguntas = new Map();
  function pregunta(e, r, q) {
    var sello = 'q' + Math.random().toString(36).slice(2) + Date.now().toString(36);
    if (preguntas.size > 40) preguntas.clear();
    preguntas.set(sello, { e: e, que: r, fila: q.f, firma: q.firma });
    return { necesita_permiso: true, que: r, fila: q.dice || undefined, sello: sello };
  }
  /* ¿Ese sí es para esto? El mismo elemento, con el mismo texto y en la misma fila, en esta carga de la página. */
  function vale(sello, e, r, q) {
    var p = preguntas.get(String(sello || ''));
    return !!p && p.e === e && p.que === r && p.fila === q.f && p.firma === q.firma;
  }
  /* Lo delicado que queda de verdad bajo el dedo, adentro de lo que se toca. */
  function debajo(e, pto) {
    for (var x = pto.arriba && e.contains(pto.arriba) ? pto.arriba : e; x && x !== e; x = x.parentElement) {
      var r = x.matches(SEL) ? riesgo(x) : (x.hasAttribute('aria-label') || x.hasAttribute('role')) && actua(x) ? 'Tocar ' + nombrado(x) : '';
      if (r) return { e: x, r: r };
    }
    return null;
  }
  /* sello: el de la pregunta que Juan contestó con un sí. ya: lo comprobó `ir` en esta misma pasada. */
  function tocar(id, sello, ya) {
    var e = buscar(id); if (!e) return { error: 'No encuentro ese elemento. Vuelve a leer la página (leer_pagina).' };
    /* Una lista nativa no se toca (abriría el selector del aparato): se elige con escribir, por el texto de la opción. */
    if (e.tagName === 'SELECT') return { ok: false, lista: true, error: 'Es una lista: no se toca. Elige con escribir, con este número y el texto de la opción. Opciones: ' + opciones(e, 220) };
    var r = riesgo(e), no = ya ? null : frena(e, r, sello); if (no) return no;
    if (sensible(e) && (e.tagName === 'INPUT')) { /* tocar un campo sensible solo lo enfoca */ }
    if (agente && esArchivos(e)) return { ok: false, error: ARCHIVOS };
    limpiarSenal();
    var antes = estado();
    try { e.scrollIntoView({ block: 'center', inline: 'nearest' }); } catch (x) {}
    var pto = alcanzar(e);
    /* El gemelo (Mejora de navegación, 28-dic-2026: 16 de 17 errores del día fueron «botón · New App» tapado en App Store
       Connect): lo que tapa es otro botón con el mismo nombre (la copia visible del menú encima de la escondida). Se toca ese,
       que es el que tocaría un dedo; nunca si el toque es delicado o si el gemelo lo es. */
    if (pto.tapado && !pto.aviso_cerrado && !r) { var g = gemelo(e); if (g) { var pg = alcanzar(g); if (!pg.tapado) { e = g; pto = pg; } } }
    if (pto.tapado) return pto;
    var b = debajo(e, pto);
    if (b && !(r && voces(nombrado(b.e)) === voces(nombrado(e)))) {   // el dedo cae en otra cosa delicada
      no = ya ? { necesita_permiso: true, que: b.r } : r ? sinSi(b.e) : frena(b.e, b.r, sello); if (no) return no;
    }
    avisoNativo = ''; if (agente) toqueAgente = Date.now();
    preguntas.delete(String(sello || ''));   // un sí, un toque
    despachar(e, pto);
    if (agente && avisoNativo) { avisoNativo = ''; return { ok: false, error: ARCHIVOS }; }
    var luego = '';
    if (e.tagName === 'INPUT' && /checkbox|radio/.test(e.type)) luego = e.checked ? 'quedó marcada' : 'quedó sin marcar';
    else if (e.getAttribute('aria-expanded')) luego = e.getAttribute('aria-expanded') === 'true' ? 'se abrió' : 'se cerró';
    else if (e.getAttribute('aria-checked')) luego = e.getAttribute('aria-checked') === 'true' ? 'quedó activado' : 'quedó apagado';
    return { ok: true, que: 'Toqué «' + etiqueta(e) + '»', como: 'toque en el centro', luego: luego || undefined, antes: antes };
  }

  function escribir(id, texto, enter) {
    var e = buscar(id); if (!e) return { error: 'No encuentro ese elemento. Vuelve a leer la página (leer_pagina).' };
    texto = String(texto == null ? '' : texto);
    editados.add(e);
    var s = sensible(e);
    if (s) return { rechazado: true, motivo: 'No escribo ahí: ' + s + '. Que Juan lo escriba él mismo.' };
    if (/^[\d\s-]{13,23}$/.test(texto.trim()) && texto.replace(/\D/g, '').length >= 13) return { rechazado: true, motivo: 'Parece un número de tarjeta: no lo escribo. Que Juan lo escriba él mismo.' };
    limpiarSenal();
    try { e.scrollIntoView({ block: 'center', inline: 'nearest' }); } catch (x) {}
    var t = e.tagName, nombre = etiqueta(e);
    if (t === 'SELECT') {
      var q = limpio(texto).toLowerCase(), elegida = -1;
      for (var i = 0; i < e.options.length; i++) {
        if (e.options[i].disabled) continue;
        var ot = limpio(e.options[i].text).toLowerCase(), ov = limpio(e.options[i].value).toLowerCase();
        if (ot === q || ov === q || limpio(verOpcion(e, e.options[i])).toLowerCase() === q) { elegida = i; break; }
        if (elegida < 0 && ot.indexOf(q) >= 0) elegida = i;
      }
      if (elegida < 0) return { error: 'Esa lista no tiene «' + limpio(texto, 40) + '». Opciones: ' + opciones(e, 220) };
      if (actuaTexto(e, e.options[elegida].text)) return agente ? teToca(e, '«' + limpio(verOpcion(e, e.options[elegida]), 60) + '» en ' + nombrado(e)) : { ok: false, error: 'Esa opción hace algo delicado: que Juan la elija él mismo.' };
      e.selectedIndex = elegida; window.__almaEscribi && __almaEscribi(e); e.dispatchEvent(new Event('input', { bubbles: true })); e.dispatchEvent(new Event('change', { bubbles: true }));
      return { ok: true, que: 'Elegí «' + limpio(verOpcion(e, e.options[elegida]), 60) + '» en «' + nombre + '»', confirmado: true };
    }
    if (t === 'INPUT' && /checkbox|radio/.test(e.type)) {
      var quiere = !/^(no|false|0|desmarcar|quitar|apagar)$/i.test(limpio(texto));
      if (e.checked !== quiere && riesgo(e)) return { ok: false, error: 'Marcar eso hace algo delicado: usa tocar, con este número.' };
      if (e.checked !== quiere) e.click(); window.__almaEscribi && __almaEscribi(e);
      return { ok: true, que: (e.checked ? 'Marqué' : 'Desmarqué') + ' «' + nombre + '»', confirmado: e.checked === quiere };
    }
    if (e.focus) try { e.focus({ preventScroll: true }); } catch (x) {}
    if (e.isContentEditable) {
      var sel = getSelection(), rg = document.createRange(); rg.selectNodeContents(e); sel.removeAllRanges(); sel.addRange(rg);
      document.execCommand('insertText', false, texto); window.__almaEscribi && __almaEscribi(e);   // para no dormir la pestaña (DormirReglas)
      return { ok: true, que: 'Escribí en «' + nombre + '»', confirmado: limpio(e.innerText) === limpio(texto) || quedo(e, texto) };
    }
    if (t !== 'INPUT' && t !== 'TEXTAREA') return { error: 'Ahí no se escribe (es un ' + rol(e) + '). Usa tocar.' };
    var p = t === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
    Object.getOwnPropertyDescriptor(p, 'value').set.call(e, texto); window.__almaEscribi && __almaEscribi(e);
    e.dispatchEvent(new Event('input', { bubbles: true })); e.dispatchEvent(new Event('change', { bubbles: true }));
    var out = { ok: true, que: 'Escribí en «' + nombre + '»', confirmado: quedo(e, texto) };
    if (!out.confirmado) out.valor = verValor(e, 60);
    if (enter) {   // «búscame…»: Enter solo en una búsqueda; un formulario de verdad se envía con su botón (y pide permiso)
      var f = e.form || e.closest('form');
      /* Solo en un buscador reconocido (y su formulario, si tiene, también lo es y no lleva datos de nadie). */
      var otros = f && Array.prototype.slice.call(f.querySelectorAll(CAMPOS)).some(function (x) { return x !== e && (personal(x) || sensible(x)); });
      if (!esBuscador(e) || (f && !busqueda(f) && !zonaDestino(e)) || otros) { out.nota = 'No di Enter: aquí puede guardar o enviar algo. Toca su botón (pide permiso).'; return out; }
      out.antes = estado();   // para decir después qué cambió
      var k = { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true, cancelable: true };
      var sigue = e.dispatchEvent(new KeyboardEvent('keydown', k)); e.dispatchEvent(new KeyboardEvent('keyup', k));
      if (f && sigue) { if (f.requestSubmit) f.requestSubmit(); else f.submit(); }
      out.que += ' y di Enter';
    }
    return out;
  }

  function bajar(cuanto) {
    limpiarSenal();
    var sc = document.scrollingElement || document.documentElement, caja = null;
    if (sc.scrollHeight <= innerHeight + 4) {   // la página no se mueve: se busca la caja que sí (apps de una sola pantalla)
      var mejor = 0;
      document.querySelectorAll('body *').forEach(function (x) {
        if (x.scrollHeight > x.clientHeight + 20 && x.clientHeight > 150) { var oy = getComputedStyle(x).overflowY; if ((oy === 'auto' || oy === 'scroll') && x.clientHeight > mejor) { mejor = x.clientHeight; caja = x; } }
      });
    }
    var el = caja || sc, alto = caja ? caja.clientHeight : innerHeight, c = String(cuanto || 'pantalla').toLowerCase(), dy;
    if (c === 'inicio' || c === 'arriba del todo') dy = -el.scrollHeight;
    else if (c === 'final' || c === 'fin' || c === 'abajo del todo') dy = el.scrollHeight;
    else if (c === 'subir' || c === 'arriba') dy = -alto * 0.85;
    else if (c === 'poco' || c === 'un poco') dy = alto * 0.4;
    else if (!isNaN(parseFloat(c))) dy = alto * Math.max(-5, Math.min(5, parseFloat(c)));
    else dy = alto * 0.85;
    var y0 = el.scrollTop;
    el.scrollBy({ top: dy, behavior: 'auto' });
    var max = Math.max(1, el.scrollHeight - alto), y1 = el.scrollTop;
    return { ok: true, que: Math.abs(y1 - y0) < 2 ? (dy > 0 ? 'Ya está hasta abajo' : 'Ya está hasta arriba') : (dy > 0 ? 'Bajé' : 'Subí'),
      bajado: Math.round(100 * y1 / max) + '%', al_final: y1 >= max - 2 };
  }

  /* ── Macro (Macro.swift): los enlaces de la página, tocar por su texto y leer el texto. Solo lee: nada que compre o envíe. ── */
  function enlaces(filtro) {
    var f = llano(filtro), out = [], v = {};
    function suma(h) { try { h = new URL(h, location.href).href; } catch (x) { return; } if (/^https?:/.test(h) && !v[h] && (!f || llano(h).indexOf(f) >= 0)) { v[h] = 1; out.push(h); } }
    document.querySelectorAll('a[href]').forEach(function (a) { suma(a.getAttribute('href')); });
    if (f) {   /* lo que no es un enlace de verdad (una tarjeta con onclick): la dirección escrita en el HTML */
      var m, re = /["'](https?:\/\/[^"'\s<>]{8,300}|\/[^"'\s<>]{4,300})["']/g, html = document.documentElement.innerHTML;
      while ((m = re.exec(html)) && out.length < 400) { if (llano(m[1]).indexOf(f) >= 0) suma(m[1].replace(/&amp;/g, '&')); }
    }
    return { ok: true, enlaces: out.slice(0, 400), url: location.href };
  }
  function tocarTexto(texto) {
    var q = llano(texto).trim(); if (!q) return { error: 'Falta el texto de lo que hay que tocar.' };
    var mejor = null, largo = 1e9;
    Array.prototype.slice.call(document.querySelectorAll(SEL + ',[aria-expanded]')).concat(tarjetas()).forEach(function (e) {
      if (e.disabled || !visible(e) || e.closest('#__alma_senal')) return;
      var t = llano(etiqueta(e)); if (t.indexOf(q) < 0) return;
      if (t.length < largo) { largo = t.length; mejor = e; }
    });
    if (!mejor) {   /* un título suelto que abre una sección (sin rol de botón) */
      document.querySelectorAll('h1,h2,h3,h4,h5,span,div,p,li,label').forEach(function (e) {
        if (e.children.length > 2 || !visible(e)) return;
        var t = llano(limpio(e.innerText || '', 90)); if (!t || t.length > 80 || t.indexOf(q) < 0) return;
        if (t.length < largo) { largo = t.length; mejor = e; }
      });
    }
    if (!mejor) return { ok: false, falta: true };
    if (riesgo(mejor)) return { ok: false, riesgo: true };
    if (mejor.getAttribute('aria-expanded') === 'true') return { ok: true, ya: true };
    try { mejor.scrollIntoView({ block: 'center', inline: 'nearest' }); } catch (x) {}
    var pto = tapado(mejor); if (pto.tapado) return { ok: false, tapado: true, tapado_por: pto.tapado_por };
    despachar(mejor, pto);
    return { ok: true };
  }
  /* Listas sin enlaces (PedidosYa «Mis pedidos»): cada pedido es una tarjeta que se toca entera. El Macro las cuenta y las
     toca por su orden; `filtro` deja solo las que traen ese texto («de nov»). Si la que toca aún no cargó, baja y avisa. */
  function tarjetasDe(filtro, anio, todas) {
    var f = llano(filtro).trim(); anio = Number(anio) || 0;
    return (todas || tarjetas(true)).filter(function (e) {
      var t = llano(limpio(e.innerText || '', 300));
      if (f && t.indexOf(f) < 0) return false;
      var a = anio ? anioEscrito(t) : 0;
      return !a || a === anio;
    });
  }
  /* Atado al año (Juan, 8-dic-2026: «terminó 2026 y empezó a buscar en 2025»). El año escrito junto a un mes o una
     fecha (igual que MacroReglas.anioExplicito); una tarjeta que dice otro año no calza. 0 = no lo dice. */
  function anioEscrito(t) {
    var m = t.match(/\b(?:ene|feb|mar|abr|may|jun|jul|ago|sep|set|oct|nov|dic)[a-z]*\.?,?\s+(?:del?\s+)?((?:19|20)\d\d)\b/) ||
      t.match(/\b\d{1,2}[\/.\-]\d{1,2}[\/.\-]((?:19|20)\d\d)\b/) || t.match(/\b((?:19|20)\d\d)-\d{1,2}-\d{1,2}\b/);
    return m ? Number(m[1]) : 0;
  }
  /* El bloque del filtro ya pasó: debajo de la última tarjeta que calza hay al menos dos que no (los pedidos van del más
     nuevo al más viejo; después de noviembre viene octubre). El recorrido no baja más (MacroReglas.trasFalta, corte). */
  function bloquePasado(todas, l) {
    var ultima = -1;
    todas.forEach(function (e, i) { if (l.indexOf(e) >= 0) ultima = i; });
    return ultima >= 0 && todas.length - 1 - ultima >= 2;
  }
  function contarTarjetas(filtro) {
    var l = tarjetasDe(filtro);
    return { ok: true, cuantas: l.length, muestra: l.slice(0, 3).map(function (e) { return limpio(e.innerText || '', 90); }), url: location.href };
  }
  function tocarTarjeta(filtro, n) {
    var l = tarjetasDe(filtro); n = Number(n) || 0;
    if (n >= l.length) { try { var tt = tarjetas(true), u = tt[tt.length - 1]; if (u) u.scrollIntoView({ block: 'end' }); window.scrollTo(0, document.documentElement.scrollHeight); } catch (x) {} return { ok: false, falta: true, hay: l.length }; }
    var e = l[n];
    if (riesgo(e)) return { ok: false, riesgo: true };
    try { e.scrollIntoView({ block: 'center', inline: 'nearest' }); } catch (x) {}
    var pto = tapado(e); if (pto.tapado) return { ok: false, tapado: true, tapado_por: pto.tapado_por };
    var t = limpio(e.innerText || '', 300);
    despachar(e, pto);
    return { ok: true, texto: t, hay: l.length };
  }
  /* Listas largas (PedidosYa, 7-dic-2026): la página solo deja el tramo que se ve y, al volver de un pedido, empieza otra
     vez arriba; contar por posición se quedaba en 16. Cada tarjeta se reconoce por su texto: se toca la primera que no
     está en «hechas»; si en la página no queda ninguna nueva, baja la lista (o toca «ver más») y dice si se movió. */
  function claveTarjeta(e) { return llano(limpio(e.innerText || '', 300)); }
  function scrollerDe(e) {
    for (var p = e && e.parentElement; p && p !== document.body && p !== document.documentElement; p = p.parentElement) {
      var o = getComputedStyle(p).overflowY;
      if ((o === 'auto' || o === 'scroll') && p.scrollHeight > p.clientHeight + 4) return p;
    }
    return document.scrollingElement || document.documentElement;
  }
  /* Al cargar más, el navegador «ancla» la vista y puede saltar varias pantallas de golpe: las tarjetas del medio nunca se
     pintan y el recorrido se las brinca. Mientras recorre, la lista no se ancla (solo cambia cómo se desplaza, nada más). */
  function sinAncla(sc) {
    [document.documentElement, document.body, sc].forEach(function (e) { try { if (e && e.style) e.style.overflowAnchor = 'none'; } catch (x) {} });
  }
  function bajarLista() {
    var mas = Array.prototype.filter.call(document.querySelectorAll('button,a,[role=button]'), function (b) {
      return visible(b) && /^(ver|cargar|mostrar) m[aá]s( pedidos)?$/i.test(limpio(b.innerText || '')) && !riesgo(b);
    })[0];
    if (mas) { try { mas.scrollIntoView({ block: 'center' }); } catch (x) {} mas.click(); return true; }
    /* De a una pantalla, como un dedo: un salto grande se brinca las tarjetas que la lista solo pinta al pasar. */
    var todas = tarjetas(true), u = todas[todas.length - 1], sc = scrollerDe(u), antes = sc.scrollTop, antesW = window.scrollY;
    sinAncla(sc);
    var paso = Math.max(200, Math.min(sc.clientHeight || innerHeight, innerHeight) * 0.8);
    if (sc === document.scrollingElement || sc === document.documentElement) { try { window.scrollBy(0, paso); } catch (x) {} }
    else { try { sc.scrollTop = antes + paso; } catch (x) {} if (sc.scrollTop === antes) try { window.scrollBy(0, paso); } catch (x) {} }
    return sc.scrollTop !== antes || window.scrollY !== antesW;
  }
  function arribaDelTodo() {
    var todas = tarjetas(true), sc = scrollerDe(todas[0]);
    try { sc.scrollTop = 0; } catch (x) {} try { window.scrollTo(0, 0); } catch (x) {}
  }
  function tocarNueva(filtro, hechas, desdeArriba, anio) {
    if (desdeArriba) { arribaDelTodo(); return { ok: false, falta: true, movio: true, arriba: true }; }
    var ya = {}; (Array.isArray(hechas) ? hechas : []).forEach(function (k) { k = String(k); ya[k] = (ya[k] || 0) + 1; });
    var todas = tarjetas(true), l = tarjetasDe(filtro, anio, todas), cuenta = {}, nuevas = [];
    l.forEach(function (e) { var k = claveTarjeta(e); cuenta[k] = (cuenta[k] || 0) + 1; if (cuenta[k] > (ya[k] || 0)) nuevas.push({ e: e, k: k }); });
    if (!nuevas.length) {
      if (llano(filtro).trim() && bloquePasado(todas, l)) return { ok: false, falta: true, hay: l.length, corte: true, movio: false };
      return { ok: false, falta: true, hay: l.length, movio: bajarLista() };
    }
    var e = nuevas[0].e;
    if (riesgo(e)) return { ok: false, riesgo: true, clave: nuevas[0].k, texto: limpio(e.innerText || '', 300) };
    try { e.scrollIntoView({ block: 'center', inline: 'nearest' }); } catch (x) {}
    var pto = tapado(e); if (pto.tapado) return { ok: false, tapado: true, tapado_por: pto.tapado_por, clave: nuevas[0].k, texto: limpio(e.innerText || '', 300) };
    var t = limpio(e.innerText || '', 300);
    despachar(e, pto);
    return { ok: true, texto: t, clave: nuevas[0].k, quedan: nuevas.length - 1, hay: l.length };
  }
  function textoPagina() {
    var t = String(document.body ? document.body.innerText || '' : '').replace(/[ \t]+/g, ' ').replace(/\n\s*\n+/g, '\n').trim();
    return { ok: true, url: location.href, titulo: document.title, texto: t.slice(0, 6000) };
  }

  /* Sesiones de los 4 (SesionAgente.swift, Hub sesiones.js): pone archivos de la bandeja del aparato en un campo de archivos
     o los suelta en una zona de soltar. Los File los arma la app antes en este mismo mundo (window.__almaAdjuntos); nunca se
     abre el selector de archivos ni se lee nada del aparato desde la página. */
  function adjuntar(id) {
    var fs = Array.isArray(window.__almaAdjuntos) ? window.__almaAdjuntos : [];
    window.__almaAdjuntos = [];
    if (!fs.length) return { error: 'No llegaron los archivos de la bandeja.' };
    var e = id ? buscar(id) : null;
    if (id && !e) return { error: 'No encuentro ese elemento. Vuelve a leer la página.' };
    var campo = null;
    if (e && e.tagName === 'INPUT' && (e.type || '').toLowerCase() === 'file') campo = e;
    else if (e && e.tagName === 'LABEL' && e.control && e.control.type === 'file') campo = e.control;
    else if (e && e.querySelector) campo = e.querySelector('input[type=file]');
    if (!e) {
      var todos = Array.prototype.slice.call(document.querySelectorAll('input[type=file]')).filter(function (x) { return !x.disabled; });
      campo = todos.filter(function (x) { return fs.length < 2 || x.multiple; })[0] || todos[0] || null;
    }
    var dt = new DataTransfer(); fs.forEach(function (f) { dt.items.add(f); });
    if (campo) {
      if (fs.length > 1 && !campo.multiple) return { error: 'Ese campo acepta un solo archivo: adjunta de a uno.' };
      campo.files = dt.files; window.__almaEscribi && __almaEscribi(campo);
      campo.dispatchEvent(new Event('input', { bubbles: true }));
      campo.dispatchEvent(new Event('change', { bubbles: true }));
      var donde = limpio(campo.getAttribute('aria-label') || campo.name || campo.id || '', 40), n = document.querySelectorAll('input[type=file]').length;
      return { ok: true, que: 'Adjunté ' + fs.length + (fs.length === 1 ? ' archivo' : ' archivos') + ' al campo de archivos' + (donde ? ' «' + donde + '»' : '') +
        ' (acepta ' + (limpio(campo.accept || '', 60) || 'todo') + (campo.multiple ? ', varios' : ', uno') + '; campos de archivos en la página: ' + n + ')', como: 'campo', cuantos: campo.files ? campo.files.length : fs.length };
    }
    if (!e) return { error: 'No hay campo de archivos en la página: lee la página y usa el número de la zona donde se sueltan los archivos.' };
    window.__almaEscribi && __almaEscribi();
    try { e.scrollIntoView({ block: 'center' }); } catch (x) {}
    ['dragenter', 'dragover', 'drop'].forEach(function (t) {
      var ev;
      try { ev = new DragEvent(t, { bubbles: true, cancelable: true, dataTransfer: dt }); }
      catch (x) { ev = new Event(t, { bubbles: true, cancelable: true }); try { Object.defineProperty(ev, 'dataTransfer', { value: dt }); } catch (y) {} }
      e.dispatchEvent(ev);
    });
    return { ok: true, que: 'Solté ' + fs.length + (fs.length === 1 ? ' archivo' : ' archivos') + ' en «' + etiqueta(e) + '»', como: 'soltar', cuantos: fs.length };
  }

  /* ── Navegación por voz (NavegadorVoz.swift, Decisión 084 del Hub): la tabla de elementos y el «ir» comprobado ──
     Idea de Freefall (github.com/walidboulanouar/freefall, MIT), adaptada: una tabla numerada con rol, nombre y zona (lo de
     un modal o un menú abierto va primero) y, justo antes de tocar, volver a mirar que el elemento sea el mismo
     (stale_target). Usa rol, etiqueta, riesgo y sensible de aquí mismo: una sola forma de nombrar y de juzgar un elemento. */
  var ZONA_MODAL = 'dialog[open],[role=dialog],[role=alertdialog],[aria-modal=true]';
  var ZONA_NAV = 'nav,header,[role=navigation],[role=banner]';
  function zona(e) {
    if (e.closest(ZONA_MODAL)) return 'modal';
    if (e.closest('[role=menu],[role=menubar]')) return 'menu';
    if (e.closest(ZONA_NAV)) return 'nav';
    return '';
  }
  /* La ruta de un enlace web (sin dominio): dice mucho de a dónde lleva («/facturacion»). `ruta` es para comparar aquí; al Hub
     va `camino`, entero, y la app lo limpia antes de cortarlo (NavegadorVozReglas.paraHub). */
  function caminoDe(e) {
    if (e.tagName !== 'A') return '';
    try { var u = new URL(e.getAttribute('href') || '', location.href), r = u.pathname + u.search; return /^https?:$/.test(u.protocol) && r.length <= 4000 ? r : ''; } catch (x) { return ''; }
  }
  function rutaDe(e) {
    if (e.tagName !== 'A') return '';
    try {
      var u = new URL(e.getAttribute('href') || '', location.href);
      if (!/^https?:$/.test(u.protocol)) return '';
      var r = u.pathname + u.search; try { r = decodeURIComponent(r); } catch (x) {}
      return limpio(r, 80);
    } catch (x) { return ''; }
  }
  /* Fijo o pegado arriba: su posición en el documento cambia al bajar la página (no cuenta para «se movió»). */
  function fijo(e) {
    for (var x = e; x && x !== document.body && x !== document.documentElement; x = x.parentElement) {
      var p = getComputedStyle(x).position; if (p === 'fixed' || p === 'sticky') return true;
    }
    return false;
  }
  function docY(e) { return Math.round(e.getBoundingClientRect().top + scrollY); }
  /* El sitio al que lleva un enlace, si es otro (sin «www.»): en los resultados de un buscador, cada sitio. Los enlaces
     envueltos del buscador (/url?q=…) dicen el sitio de adentro. */
  function dominioDe(e) {
    if (e.tagName !== 'A') return '';
    try {
      var u = new URL(e.getAttribute('href') || '', location.href);
      if (!/^https?:$/.test(u.protocol)) return '';
      var q = u.pathname === '/url' ? (u.searchParams.get('q') || u.searchParams.get('url')) : '';
      if (q && /^https?:/i.test(q)) u = new URL(q);
      var h = u.hostname.replace(/^www\./, '').toLowerCase(), aqui = location.hostname.replace(/^www\./, '').toLowerCase();
      return h && h !== aqui ? h : '';
    } catch (x) { return ''; }
  }
  function visibleDe(sel) {
    var hay = false;
    document.querySelectorAll(sel).forEach(function (e) { if (!hay && visible(e)) hay = true; });
    return hay;
  }
  function tabla(a) {
    if (!(a && a.conservar)) limpiarSenal();   /* conservar: el círculo que ya marcó lo dicho a medias */
    olvidar();
    var filas = [], vistos = new Set();
    function poner(e, oculto) {
      if (filas.length >= 400 || vistos.has(e) || e.closest('#__alma_senal') || e.disabled) return;
      var R = rol(e), txt = etiqueta(e);
      if (!txt && R !== 'campo') return;
      vistos.add(e);
      var z = oculto ? 'oculto' : zona(e);
      filas.push({ id: marcar(e), rol: R, nombre: txt, zona: z, ruta: rutaDe(e), camino: caminoDe(e), dominio: dominioDe(e), riesgo: !!riesgo(e), sensible: R === 'contraseña' || !!sensible(e),
        y: oculto ? -1 : docY(e), _o: z === 'modal' ? 0 : z === 'menu' ? 1 : z === 'nav' ? 2 : z === 'oculto' ? 4 : 3 });
    }
    Array.prototype.slice.call(document.querySelectorAll(SEL)).concat(tarjetas()).forEach(function (e) { if (visible(e)) poner(e, false); });
    /* Los enlaces de un menú cerrado (la hamburguesa, el que se abre al pasar el ratón): no se ven, pero tienen su dirección. */
    document.querySelectorAll('nav a[href],header a[href],[role=navigation] a[href],[role=menu] a[href],[role=menubar] a[href]').forEach(function (e) {
      if (!visible(e) && rutaDe(e)) poner(e, true);
    });
    filas.sort(function (a, b) { return a._o - b._o || a.y - b.y; });
    filas = filas.slice(0, 150);
    filas.forEach(function (f) { delete f._o; });
    var titulos = [document.title];
    document.querySelectorAll('h1,[role=heading][aria-level="1"],legend').forEach(function (h) { if (titulos.length < 4 && visible(h)) titulos.push(limpio(h.innerText, 120)); });
    return { url: location.href, titulo: document.title, elementos: filas, titulos: limpio(titulos.join(' · '), 300),
      clave: visibleDe('input[type=password]'), codigo: visibleDe('input[autocomplete="one-time-code"]') };
  }
  /* Ir al elemento que eligió la voz, solo si sigue siendo el mismo: mismo rol, mismo nombre y, si no es fijo, casi en el
     mismo lugar. Si no, stale_target y la voz vuelve a leer la tabla. Lo que compra, paga, envía o borra nunca se toca;
     lo que cambia la cuenta, solo con el sí a esa misma pregunta (a.confirmado es lo que se preguntó, entero). */
  function ir(a) {
    var e = buscar(a.id);
    if (!e) return { stale_target: true, motivo: 'ya no está en la página' };
    if (rol(e) !== a.rol || tapar(etiqueta(e)) !== a.nombre) return { stale_target: true, motivo: 'cambió' };
    var oculto = !visible(e);
    if (!oculto && typeof a.y === 'number' && a.y >= 0 && !fijo(e) && Math.abs(docY(e) - a.y) > 160) return { stale_target: true, motivo: 'se movió' };
    var r = riesgo(e), voz = !!r && !oculto && r.slice(-DE_CUENTA.length) === DE_CUENTA && conVoz(e), si = voz && a.confirmado === tapar(r);
    if (r && !si) return { necesita_permiso: true, que: r, con_voz: voz };
    if (a.preguntar) return { stale_target: true, motivo: 'ya no pide el sí' };   /* solo se preguntaba: no toca */
    if (oculto) {
      var dir = e.tagName === 'A' ? e.href : '';
      if (!/^https?:/i.test(dir)) return { ok: false, error: 'Está en un menú cerrado y no tiene dirección.' };
      var antes = estado();
      location.assign(dir);
      return { ok: true, que: 'Abrí «' + etiqueta(e) + '», que estaba en un menú cerrado', como: 'dirección', antes: antes };
    }
    return tocar(a.id, '', si);
  }

  window.__almaManos = function (cmd, a) {
    a = a || {}; tapas = null; tocados = null; cajas = null;
    libre = a.libre === true;
    agente = a.agente === true; prestada = a.prestada === true;
    try {
      if (!SIN_PREGUNTAR.test(cmd)) { var pv = privada(); if (pv) return res(pv); }   /* la única puerta: ninguna orden la salta */
      if (cmd === 'leer') return res(leer(a.para, a.medir === true));
      if (cmd === 'medir') return res(medir());
      if (cmd === 'senalar') return res(senalar(a.id, a.texto));
      if (cmd === 'tocar') return res(tocar(a.id, a.confirmado === true ? a.sello : ''));
      if (cmd === 'escribir') return res(escribir(a.id, a.texto, a.enter === true));
      if (cmd === 'bajar') return res(bajar(a.cuanto));
      if (cmd === 'estado') return res(estado());
      if (cmd === 'enlaces') return res(enlaces(a.filtro));
      if (cmd === 'tocar_texto') return res(tocarTexto(a.texto));
      if (cmd === 'tarjetas') return res(contarTarjetas(a.filtro));
      if (cmd === 'tocar_tarjeta') return res(tocarTarjeta(a.filtro, a.n));
      if (cmd === 'tocar_nueva') return res(tocarNueva(a.filtro, a.hechas, a.desde_arriba === true, a.anio));
      if (cmd === 'texto') return res(textoPagina());
      if (cmd === 'adjuntar') return res(adjuntar(a.id));
      if (cmd === 'tabla') return res(tabla(a));
      if (cmd === 'ir') return res(ir(a));
      if (cmd === 'limpiar') { limpiarSenal(); return res({ ok: true }); }
      if (cmd === 'dejar') return res(dejar(a.url));
      return res({ error: 'No sé hacer «' + cmd + '».' });
    } catch (x) { return res({ error: 'La página no me dejó: ' + String(x && x.message || x).slice(0, 160) }); }
  };
})();
"""#
}
