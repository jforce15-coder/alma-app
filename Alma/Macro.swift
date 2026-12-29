import SwiftUI
import UIKit

/// La Macro del Navegador de Alma (glosario del Hub: «Macro»; Juan, 7-dic-2026): Juan le enseña a Alma un recorrido en la
/// llamada, cuelga, y la app lo repite sola en el navegador: abre cada página, toca lo que haya que abrir, lee y guarda la
/// fecha, el monto, la dirección y el enlace. Las reglas puras están en MacroReglas.swift (Pruebas/Macro).
///  · Sin llamada: no depende de la voz. Necesita la app abierta y a la vista; al salir de la app se pausa y al volver sigue.
///    Mientras corre, la pantalla no se apaga.
///  · Ritmo humano: una página a la vez, espera a que esté lista y una pausa al azar antes de la siguiente.
///  · Pausa de privacidad: con una contraseña, un código, una tarjeta o un «soy humano» a la vista, se detiene («te toca a
///    ti») y sigue sola cuando Juan termina. Nunca resuelve un captcha.
///  · Solo lee: no toca nada que compre, pague, envíe, borre o confirme.
///  · Lo guardado vive en este teléfono (Application Support) hasta que Juan lo comparte o lo borra. Al Hub solo va la forma
///    de cada Macro guardada y el recibo de cada corrida, sin nada de lo leído (MacroReglas.paraHub y reciboCorrida; mejora
///    continua, Hub specs/2026-12-08-mejora-continua).
final class Macro: ObservableObject {
    static let shared = Macro()

    @Published private(set) var plan = MacroReglas.Plan()
    @Published private(set) var hallazgos: [MacroReglas.Hallazgo] = []
    @Published private(set) var estado: MacroReglas.Estado = .quieta
    /// Juan tocó el botón Macro y está enseñando el recorrido (lo hace una vez él mismo, con Alma mirando).
    @Published private(set) var ensenando = false
    /// Lo que Juan ha tocado mientras enseña, en orden (para Alma).
    @Published private(set) var leccion: [String] = []
    /// Las macros que Juan ya enseñó (macros.json): se repiten sin volver a explicarlas.
    @Published private(set) var recetas: [MacroReglas.Receta] = []
    /// Las originales que su versión directa reemplazó: 30 días para Deshacer (macros-originales.json; mejora continua T5).
    @Published private(set) var originales: [MacroReglas.Respaldo] = []
    /// Algo que Juan tiene que saber de una macro guardada que no pudo empezar (se ve en la franja).
    @Published private(set) var aviso = ""
    /// Las páginas que Juan abrió al enseñar y lo que tocó dentro de un pedido: con eso el botón Listo empieza sin que Alma adivine.
    private var abiertas: [String] = []
    private var dentro: [String] = []
    /// Cómo va la entrega a la hoja de gastos (se ve en la franja): "" = nada que decir.
    @Published private(set) var hoja = ""
    @Published private(set) var enviandoHoja = false
    /// ¿Hay pedidos que van a la hoja?
    var vaAHoja: Bool { !MacroReglas.paraHoja(hallazgos).isEmpty }
    /// Dónde empezó a enseñar (la lista) y los enlaces que tenía a la vista en ese momento.
    private var lista = ""
    private var enlacesLista: [String] = []
    /// Se pausó sola porque Juan salió de la app (al volver, sigue).
    private var pausaSola = false
    /// Cada vuelta tiene su número: una vuelta vieja (antes de una pausa) no sigue.
    private var vuelta = 0
    /// Cuántas veces seguidas no pudo empezar (para que Alma no insista sola).
    private var fallos = 0
    /// La corrida en marcha, para su recibo: cuándo empezó, cuántas veces esperó a Juan y cómo va a terminar.
    private var inicioCorrida: Date?
    private var esperas = 0
    private var finCorrida: MacroReglas.FinCorrida = .termino
    /// Qué versión corre: la original o su directa a prueba (va en el recibo para que el Hub las compare).
    private var versionCorrida = "original"
    /// Cuándo se pidieron las mejoras por última vez (al abrir el navegador, no más de una vez cada 5 min).
    private var ultimasMejoras = Date.distantPast
    private func falla(_ motivo: String, _ fin: @escaping (String, Bool) -> Void) {
        fallos += 1
        // Hub #1444: con un error no quedó nada guardado ni empezó; Alma lo dice así (nunca «quedó anotado»).
        fin(ManosAlma.json(["error": MacroReglas.noPude(motivo, intentos: fallos), "guardada": false,
                            "que": "No se hizo y no quedó nada guardado: dile a Juan en una frase que no pudiste y por qué."]), true)
    }

    private struct Guardado: Codable { var plan: MacroReglas.Plan; var hallazgos: [MacroReglas.Hallazgo]; var estado: MacroReglas.Estado }

    private init() {
        if let d = try? Data(contentsOf: Macro.archivo), let g = try? JSONDecoder().decode(Guardado.self, from: d) {
            plan = g.plan; hallazgos = g.hallazgos
            // Al abrir la app, un recorrido a medias queda en pausa: Juan decide si sigue.
            estado = g.estado == .terminada || MacroReglas.total(g.plan) == 0 ? g.estado : .pausada
        }
        if let d = try? Data(contentsOf: Macro.archivoRecetas), let r = try? JSONDecoder().decode([MacroReglas.Receta].self, from: d) { recetas = r }
        if let d = try? Data(contentsOf: Macro.archivoOriginales), let o = try? JSONDecoder().decode([MacroReglas.Respaldo].self, from: d) {
            originales = MacroReglas.vigentes(o, ahora: Date())
        }
        let c = NotificationCenter.default
        c.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.estado == .corriendo || self.estado == .teToca else { return }
            self.pausaSola = true; self.poner(.pausada)
        }
        c.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.pausaSola, self.estado == .pausada else { return }
            self.seguir()
        }
    }

    var hechas: Int { hallazgos.count }
    var total: Int { MacroReglas.total(plan) }
    var incompletas: Int { hallazgos.filter { !$0.nota.isEmpty && $0.datos["estado"] != "cancelado" }.count }
    var cancelados: Int { hallazgos.filter { $0.datos["estado"] == "cancelado" }.count }
    var aLaVista: Bool { estado != .quieta || ensenando || !aviso.isEmpty }
    func quitarAviso() { aviso = "" }

    // MARK: - Enseñar (el botón Macro)

    /// Juan toca el botón Macro con la lista abierta: desde aquí la app anota lo que él toca y se lo cuenta a Alma.
    func ensenar() {
        guard estado != .corriendo && estado != .teToca, let nav = ManosAlma.shared.nav, !nav.enInicio else { return }
        ensenando = true; leccion = []; enlacesLista = []; aviso = ""; abiertas = []; dentro = []; fallos = 0
        lista = nav.web.url?.absoluteString ?? ""
        ManosAlma.shared.js("enlaces", ["filtro": ""]) { [weak self] r in self?.enlacesLista = r?["enlaces"] as? [String] ?? [] }
    }
    func dejarDeEnsenar() { ensenando = false; leccion = []; abiertas = []; dentro = [] }

    /// Un toque de Juan en la página mientras enseña (el JS de jsEnsenar): se anota y Alma lo sabe, con lo que quedó a la vista.
    func vioToque(_ d: [String: Any]) {
        guard ensenando, ManosAlma.shared.nav?.privada == nil else { return }
        // Limpios antes de cortarlos.
        let paso = MacroReglas.paso(texto: Direcciones.texto(d["texto"] as? String ?? ""), enlace: Direcciones.limpia(d["enlace"] as? String ?? ""))
        if leccion.count < 40 { leccion.append(paso) }
        let donde = d["url"] as? String ?? "", enlace = d["enlace"] as? String ?? ""
        func sinBarra(_ u: String) -> String { var t = u; while t.hasSuffix("/") { t.removeLast() }; return t }
        if !enlace.isEmpty { if abiertas.count < 40 { abiertas.append(enlace) } }
        else if sinBarra(donde) != sinBarra(lista), dentro.count < 20 { dentro.append(d["texto"] as? String ?? "") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self, self.ensenando else { return }
            ManosAlma.shared.js("texto", [:]) { r in
                var t = "JUAN TOCÓ (te está enseñando la macro): " + paso + "."
                if r?["te_toca"] != nil { t += " Ahora hay una pantalla privada: no la ves." }
                else if let r {
                    if let u = r["url"] as? String, !u.isEmpty, self.abiertas.count < 40 { self.abiertas.append(u) }
                    let x = Direcciones.texto(r["texto"] as? String ?? "").replacingOccurrences(of: "\n", with: " · ")
                    t += " AHORA SE VE «" + (r["titulo"] as? String ?? "") + "» (" + (r["url"] as? String ?? "") + "): " + String(x.prefix(900))
                }
                VozNativa.shared.avisarMacro(Direcciones.texto(t))
            }
        }
    }

    /// El JS que avisa cada toque de Juan (corre en el mundo de la app; la página no lo ve). Solo qué se tocó: nunca lo que
    /// se escribe, y nada con una contraseña, un código, una tarjeta o un captcha a la vista. La app lo ignora si no enseña.
    static let jsEnsenar = #"""
(function(){
  if (window.__almaToque) return; window.__almaToque = 1;
  document.addEventListener('click', function (ev) {
    try {
      var p = window.__almaPrivada && window.__almaPrivada(); if (!p || p.motivo !== '') return;
      var e = ev.target; if (!e || !e.closest) return;
      if (e.closest('input,textarea,select,[contenteditable],#__alma_senal')) return;
      var c = e.closest('a[href],button,summary,[role=button],[role=link],[role=tab],[role=menuitem],[aria-expanded],[onclick]') || e;
      var t = String(c.getAttribute('aria-label') || c.innerText || c.textContent || '').replace(/\s+/g, ' ').trim().slice(0, 80);
      var h = '', a = c.closest('a[href]'); if (a) { try { h = new URL(a.getAttribute('href'), location.href).href; } catch (x) {} }
      webkit.messageHandlers.almaToque.postMessage({ texto: t, enlace: h.length > 4000 ? '' : h, url: location.href });
    } catch (x) {}
  }, true);
})();
"""#

    // MARK: - La herramienta de la voz (macro)

    /// accion: leccion · empezar · guardadas · olvidar · estado · pausar · seguir · parar. Siempre contesta.
    func herramienta(_ p: [String: Any], _ fin: @escaping (String, Bool) -> Void) {
        let accion = ManosAlma.texto(p["accion"]).lowercased()
        switch accion {
        case "empezar": empezar(p, fin)
        case "pausar": pausar(); fin(responde(), false)
        case "seguir": seguir(); fin(responde(), false)
        case "leccion":
            fin(ManosAlma.json(["ok": true, "ensenando": ensenando, "lista": lista, "pasos": leccion,
                                "que": ensenando ? "Esto es lo que Juan ha tocado mientras te enseña." : "Juan no está enseñando ahora (el botón Macro de Find by ALMA)."]), false)
        case "guardar": guardarGuia(p, fin)
        case "guardadas":
            fin(ManosAlma.json(["ok": true, "guardadas": recetas.map { ["nombre": $0.nombre, "sitio": $0.sitio, "tipo": $0.esGuia ? "guía de pasos" : "recorrido",
                                                                         "saca": $0.datos.map { $0.nombre }.joined(separator: ", ")] },
                                "que": recetas.isEmpty ? "Todavía no hay macros guardadas. Juan enseña una con el botón Macro de Find by ALMA."
                                    : "Estas son las macros que Juan ya enseñó. Para repetir una: accion empezar con su nombre, sin volver a explicarla."]), false)
        case "olvidar":
            guard let r = MacroReglas.buscar(ManosAlma.texto(p["nombre"]), en: recetas) else {
                fin(ManosAlma.json(["error": "No encontré esa macro guardada. Mira los nombres con accion guardadas."]), true); return
            }
            olvidar(r)
            fin(ManosAlma.json(["ok": true, "que": "Borré la macro «\(r.nombre)»."]), false)
        case "parar":
            let n = hechas; parar()
            fin(ManosAlma.json(["ok": true, "que": "Paré el recorrido. Quedaron guardadas \(n) páginas; Juan las ve y las comparte desde la franja del recorrido."]), false)
        default: fin(responde(), false)
        }
    }

    private func responde() -> String {
        ManosAlma.json(["ok": true, "estado": estado.rawValue, "hechas": hechas, "total": total,
                        "que": MacroReglas.resumen(plan, hechas: hechas, incompletas: incompletas, estado: estado)])
    }

    private func empezar(_ p: [String: Any], _ fin: @escaping (String, Bool) -> Void) {
        guard estado != .corriendo && estado != .teToca else {
            falla("Ya hay un recorrido en marcha. " + MacroReglas.resumen(plan, hechas: hechas, incompletas: incompletas, estado: estado), fin); return
        }
        // Sin enlaces y con el nombre de una guardada: se repite tal como Juan la enseñó.
        if ManosAlma.texto(p["enlaces"]).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !ensenando, let r = MacroReglas.buscar(ManosAlma.texto(p["nombre"]), en: recetas) {
            if r.esGuia { guiar(r, fin); return }
            repetir(r) { n, error in
                if let error { self.falla(error, fin); return }
                fin(ManosAlma.json(["ok": true, "paginas": n, "que": "Empecé la macro guardada «\(r.nombre)»: \(n) páginas, \(MacroReglas.falta(n, toques: r.toques.count)). "
                    + "Dile a Juan cuántas son y que ya puede colgar."]), false)
            }
            return
        }
        // Lista sin enlaces (cada pedido es una tarjeta que se toca): se recorre por tarjetas.
        if p["tarjetas"] != nil, !ManosAlma.texto(p["tarjetas"]).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let pedido = Int(ManosAlma.texto(p["maximo"])) ?? MacroReglas.maximo
            empezarTarjetas(filtro: MacroReglas.filtroTarjetas(ManosAlma.texto(p["tarjetas"])), nombre: ManosAlma.texto(p["nombre"]),
                            datos: MacroReglas.campos(ManosAlma.texto(p["datos"])), cuidados: ManosAlma.texto(p["cuidados"]), tope: pedido) { n, error in
                if let error { self.falla(error, fin); return }
                fin(ManosAlma.json(["ok": true, "paginas": n, "que": "Empecé el recorrido por tarjetas: \(n), \(MacroReglas.falta(n, toques: 0)). "
                    + "Toco cada una, leo su página y vuelvo a la lista. Dile a Juan cuántas son y que ya puede colgar: sigo sola con la app abierta."]), false)
            }
            return
        }
        guard let nav = ManosAlma.shared.nav, !nav.enInicio, let sitio = URL(string: lista)?.host ?? nav.web.url?.host else {
            falla("No hay una página abierta. Abre primero la lista (por ejemplo, la de pedidos) y baja hasta que se vean todos los que hay que recorrer.", fin); return
        }
        if let m = nav.privada { fin(ManosAlma.teToca(m), false); return }
        var filtro = ManosAlma.texto(p["enlaces"]).trimmingCharacters(in: .whitespacesAndNewlines)
        // Sin enlaces, la app los saca de los pedidos que Juan abrió al enseñar (botón Listo; Juan, 7-dic-2026).
        if filtro.count < 3, ensenando { filtro = MacroReglas.filtroDe(abiertas, lista: lista) }
        guard filtro.count >= 3 else {
            falla("No vi qué pedidos abrió Juan. Pídele que toque un pedido de la lista para abrirlo y después toque Listo (o pasa enlaces: el pedazo de dirección que comparten). Si es una macro que Juan ya enseñó, pasa su nombre (accion guardadas las lista).", fin); return
        }
        let pedido = Int(ManosAlma.texto(p["maximo"])) ?? MacroReglas.maximo
        let tope = min(max(pedido, 1), MacroReglas.maximo)
        reunir(filtro: filtro, sitio: sitio, tope: tope, volver: true) { [weak self] urls in
            guard let self else { return }
            guard !urls.isEmpty else {
                falla("En esta página no encontré enlaces con «\(filtro)». Si la lista no tiene enlaces y cada elemento es una tarjeta que se toca (en leer_pagina salen como «tarjeta»), usa empezar con tarjetas en vez de enlaces: el texto que deben traer (por ejemplo «de nov») o «todas». Si Juan enseñó un formulario de varios pasos (no una lista), usa accion guardar con nombre.", fin); return
            }
            var plan = MacroReglas.Plan()
            plan.nombre = String(ManosAlma.texto(p["nombre"]).trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
            if plan.nombre.isEmpty {
                let c = Calendar.current.dateComponents([.year, .month], from: Date())
                plan.nombre = MacroReglas.nombrePorDefecto(sitio: sitio, hoy: (c.year ?? 2026, c.month ?? 1))
            }
            plan.filtro = filtro
            let tocar = ManosAlma.texto(p["tocar"])
            plan.toques = tocar.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && self.ensenando ? MacroReglas.toquesDe(self.dentro) : MacroReglas.toques(tocar)
            plan.urls = urls
            plan.datos = MacroReglas.campos(ManosAlma.texto(p["datos"]))
            plan.cuidados = String(ManosAlma.texto(p["cuidados"]).prefix(600))
            // Queda guardada para la próxima vez (Juan, 7-dic-2026: no repetir la explicación).
            let receta = MacroReglas.receta(plan, lista: self.lista.isEmpty ? (nav.web.url?.absoluteString ?? "") : self.lista, sitio: sitio)
            plan.nombre = receta.nombre
            let antes = self.recetas.first { $0.id == receta.id }
            self.recetas = MacroReglas.guardar(receta, en: self.recetas); self.guardarRecetas()
            self.mandarForma(receta, antes: antes)
            self.arrancar(plan)
            fin(ManosAlma.json(["ok": true, "paginas": urls.count, "guardada": receta.nombre,
                                "que": "Empecé el recorrido: \(urls.count) páginas, \(MacroReglas.falta(urls.count, toques: plan.toques.count)). "
                                    + "Quedó guardada como «\(receta.nombre)» para repetirla sin volver a explicarla. "
                                    + "Dile a Juan cuántas son y que ya puede colgar: sigo sola mientras la app esté abierta y a la vista, "
                                    + "y si la página pide «soy humano» lo espero. El avance se ve arriba de Find by ALMA."]), false)
        }
    }

    // MARK: - Guía de pasos (formularios; Hub #1444)

    /// Juan enseñó un formulario de varios pasos (una transferencia del banco), no una lista: se guarda lo que tocó como
    /// guía. No corre sola (un formulario escribe y envía, y la Macro solo lee): al repetirla, Alma lo guía con senalar.
    private func guardarGuia(_ p: [String: Any], _ fin: @escaping (String, Bool) -> Void) {
        let nombre = ManosAlma.texto(p["nombre"])
        guard !nombre.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { falla("Falta nombre: cómo se llama la guía (por ejemplo «Transferencia del banco»).", fin); return }
        guard !leccion.isEmpty else {
            falla(ensenando ? "Juan todavía no ha tocado nada en la página: no hay pasos que guardar."
                  : "No hay una lección: Juan enseña con el botón Macro de Find by ALMA y hace el formulario una vez.", fin); return
        }
        let sitio = URL(string: lista)?.host ?? ManosAlma.shared.nav?.web.url?.host ?? ""
        guard let r = MacroReglas.guia(nombre: nombre, pasos: leccion, lista: lista, sitio: sitio) else { falla("No pude armar la guía con lo que Juan tocó.", fin); return }
        let antes = recetas.first { $0.id == r.id }
        recetas = MacroReglas.guardar(r, en: recetas); guardarRecetas()
        mandarForma(r, antes: antes)
        let n = r.pasos?.count ?? 0
        dejarDeEnsenar(); fallos = 0
        fin(ManosAlma.json(["ok": true, "guardada": r.nombre, "pasos": n,
                            "que": "Quedó guardada la guía «\(r.nombre)» con \(n) pasos. No corre sola: es un formulario. Para repetirla, macro con accion "
                                + "empezar y su nombre: te devuelvo los pasos y guías a Juan con senalar, uno a la vez. Díselo en una frase."]), false)
    }

    /// Repetir una guía: abre su página si hace falta y le da a Alma los pasos para guiar a Juan (modo guiado).
    private func guiar(_ r: MacroReglas.Receta, _ fin: @escaping (String, Bool) -> Void) {
        let pasos = r.pasos ?? []
        let responde = { fin(ManosAlma.json(["ok": true, "guia": r.nombre, "pasos": pasos,
                                             "que": "Es una guía de pasos, no corre sola. Guía a Juan con senalar, UN paso a la vez, y espera su «listo». "
                                                + "Contraseñas, códigos y tarjetas los escribe él. Antes de enviar o confirmar, pregúntale."]), false) }
        if ManosAlma.shared.nav?.llaveALaVista == true { fin(ManosAlma.teToca(.llave), false); return }
        if let nav = ManosAlma.shared.nav, !r.lista.isEmpty, (nav.enInicio ? "" : NavegadorReglasSitio.base(nav.web.url?.host ?? "")) != r.sitio {
            nav.abrir(texto: r.lista)
            ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeAbrir, minimo: 1.5) { _ in responde() }
        } else { responde() }
    }

    private func arrancar(_ plan: MacroReglas.Plan, version: String = "original") {
        self.plan = plan; hallazgos = []; pausaSola = false
        ensenando = false; leccion = []; aviso = ""; abiertas = []; dentro = []; fallos = 0
        inicioCorrida = Date(); esperas = 0; finCorrida = .termino; versionCorrida = version
        poner(.corriendo)
        correr()
    }

    /// El botón Listo de la franja (Juan, 7-dic-2026: «no sé cómo terminar, no veo el botón de empezar»): termina de enseñar
    /// y empieza el recorrido sin depender de Alma.
    func terminarDeEnsenar() {
        guard ensenando else { return }
        aviso = ""
        empezar(["accion": "empezar"]) { [weak self] texto, error in
            DispatchQueue.main.async {
                guard let self else { return }
                let o = (try? JSONSerialization.jsonObject(with: Data(texto.utf8))) as? [String: Any]
                if error || o?["error"] != nil {
                    self.aviso = o?["error"] as? String ?? "No pude empezar. Abre un pedido de la lista y vuelve a tocar Listo."
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                    return
                }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                VozNativa.shared.avisarMacro("JUAN TOCÓ LISTO EN LA FRANJA: el recorrido ya empezó solo. " + (o?["que"] as? String ?? "")
                    + " No llames macro empezar otra vez; dile en una frase que ya empezó y que puede colgar.")
            }
        }
    }

    // MARK: - Las macros guardadas

    /// Repetir una macro guardada, sin llamada y sin explicación: recorre lo que la lista muestre ahora. Si Juan ya está
    /// en ese sitio, usa la página abierta (bajó hasta donde quiere); si no, abre la lista guardada.
    func repetir(_ original: MacroReglas.Receta, directa: Bool = false, _ fin: ((Int, String?) -> Void)? = nil) {
        func falla(_ t: String) { if fin == nil { aviso = t }; fin?(0, t) }
        // La directa a prueba (mejora continua T5): corre una vez como su versión directa; la receta guardada no cambia.
        let r: MacroReglas.Receta
        if directa {
            guard let f = original.candidata, let d = MacroReglas.directa(original, f) else { falla("La versión directa de «\(original.nombre)» ya no está a prueba."); return }
            if d.esGuia { falla("«\(original.nombre)» es una guía de pasos: no corre sola. Sus pasos de ahora están en Centro de mando › Pruebas."); return }
            r = d
        } else { r = original }
        let version = directa ? "directa" : "original"
        if r.esGuia { falla("«\(r.nombre)» es una guía de pasos (un formulario): no corre sola. Llama a Alma y pídele que te guíe con ella."); return }
        guard estado != .corriendo && estado != .teToca else { falla("Ya hay un recorrido en marcha."); return }
        guard let nav = ManosAlma.shared.nav else { falla("Find by ALMA no está abierto."); return }
        if nav.privada != nil { falla("La página pide algo tuyo. Termina eso y vuelve a tocar la macro."); return }
        if let t = r.tarjeta {
            let va: () -> Void = { [weak self] in
                self?.empezarTarjetas(filtro: t, nombre: r.nombre, datos: r.datos, cuidados: r.cuidados, tope: MacroReglas.maximo, version: version) { n, error in
                    if let error { falla(error) } else { fin?(n, nil) }
                }
            }
            let aquiT = nav.enInicio ? "" : NavegadorReglasSitio.base(nav.web.url?.host ?? "")
            if aquiT == r.sitio { va() }
            else {
                guard !r.lista.isEmpty else { falla("Abre primero la lista de «\(r.nombre)» y vuelve a tocarla."); return }
                nav.abrir(texto: r.lista)
                ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeAbrir, minimo: 1.5) { _ in va() }
            }
            return
        }
        ensenando = false; leccion = []; aviso = ""; enlacesLista = []; lista = r.lista
        let listo: ([String]) -> Void = { [weak self] urls in
            guard let self else { return }
            guard !urls.isEmpty else { falla("No encontré páginas para «\(r.nombre)» en esta lista. Baja hasta que se vean y vuelve a tocarla."); return }
            var plan = MacroReglas.Plan()
            plan.nombre = r.nombre; plan.filtro = r.filtro; plan.toques = r.toques; plan.urls = urls; plan.datos = r.datos; plan.cuidados = r.cuidados
            self.arrancar(plan, version: version)
            fin?(urls.count, nil)
        }
        let aqui = nav.enInicio ? "" : NavegadorReglasSitio.base(nav.web.url?.host ?? "")
        if aqui == r.sitio {
            reunir(filtro: r.filtro, sitio: r.sitio, tope: MacroReglas.maximo, volver: true, listo)
        } else {
            guard !r.lista.isEmpty else { falla("Abre primero la lista de «\(r.nombre)» y vuelve a tocarla."); return }
            nav.abrir(texto: r.lista)
            ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeAbrir, minimo: 1.5) { [weak self] _ in
                self?.reunir(filtro: r.filtro, sitio: r.sitio, tope: MacroReglas.maximo, volver: false, listo)
            }
        }
    }

    // MARK: - Listas sin enlaces: el recorrido por tarjetas

    /// El botón «Recorrer las tarjetas de esta lista»: sin llamada. Si no puede empezar, lo dice en la franja.
    func recorrerTarjetas(filtro: String) {
        empezarTarjetas(filtro: MacroReglas.filtroTarjetas(filtro), nombre: "", datos: [], cuidados: "", tope: MacroReglas.maximo) { [weak self] _, error in
            if let error { self?.aviso = error }
        }
    }

    /// Cuenta las tarjetas de la lista abierta que traen `filtro` y empieza: toca una, lee su página, vuelve y sigue.
    private func empezarTarjetas(filtro: String, nombre: String, datos: [MacroReglas.Campo], cuidados: String, tope: Int, version: String = "original",
                                 _ fin: @escaping (Int, String?) -> Void) {
        guard estado != .corriendo && estado != .teToca else { fin(0, "Ya hay un recorrido en marcha."); return }
        guard let nav = ManosAlma.shared.nav, !nav.enInicio, let u = nav.web.url, let sitio = u.host else {
            fin(0, "No hay una página abierta. Abre primero la lista y baja hasta que se vean todas las tarjetas a recorrer."); return
        }
        if nav.privada != nil { fin(0, "La página pide algo tuyo. Termina eso y vuelve a empezar."); return }
        ManosAlma.shared.js("tarjetas", ["filtro": filtro]) { [weak self] r in
            guard let self else { return }
            let limite = min(max(tope, 1), MacroReglas.maximo)
            let n = min((r?["cuantas"] as? NSNumber)?.intValue ?? 0, limite)
            guard n > 0 else {
                fin(0, filtro.isEmpty ? "En esta página no veo tarjetas que se toquen. Abre la lista y baja hasta que carguen."
                    : "En esta lista no veo tarjetas con «\(filtro)». Baja hasta que carguen o prueba con otro texto."); return
            }
            var plan = MacroReglas.Plan()
            plan.nombre = String(nombre.prefix(60)); plan.datos = datos; plan.cuidados = String(cuidados.prefix(600))
            plan.tarjeta = filtro; plan.cuantas = n; plan.topeTarjetas = limite; plan.lista = u.absoluteString
            let receta = MacroReglas.receta(plan, lista: u.absoluteString, sitio: sitio)
            plan.nombre = receta.nombre
            // La directa a prueba corre sin guardarse: la receta guardada sigue siendo la original hasta que la reemplace.
            if version != "directa" {
                let antes = self.recetas.first { $0.id == receta.id }
                self.recetas = MacroReglas.guardar(receta, en: self.recetas); self.guardarRecetas()
                self.mandarForma(receta, antes: antes)
            }
            self.arrancar(plan, version: version)
            fin(n, nil)
        }
    }

    /// Una tarjeta: de vuelta en la lista, se toca la primera que aún no se tocó (por su texto: en listas largas que se
    /// repintan, la posición no sirve), se lee su página y se vuelve. Si en la página no queda ninguna nueva, baja la lista;
    /// cuando deja de moverse, la repasa UNA vez desde arriba y, si ni así aparece otra, termina (MacroReglas.trasFalta).
    /// Atada al año: al pasar el bloque del filtro (debajo vienen tarjetas de otro mes) no baja más (corte).
    private func correrTarjeta(_ intento: Int = 0, quieta: Int = 0, repasada: Bool = false, bajadas: Int = 0, arriba: Bool = false) {
        let v = vuelta
        guard estado == .corriendo, let nav = ManosAlma.shared.nav, let filtro = plan.tarjeta else { return }
        let lista = plan.lista ?? ""
        let numero = hechas + 1
        func anotar(_ h: MacroReglas.Hallazgo, volver: Bool) {
            var h = h
            if h.nota.isEmpty, hallazgos.contains(where: { $0.url == h.url }) { h.nota = "Salió repetida: revisa el enlace." }
            hallazgos.append(h); guardar()
            if volver { nav.siDejaSalir { if $0 { nav.web.goBack() } } }   // si no deja, «correr» espera a Juan
            DispatchQueue.main.asyncAfter(deadline: .now() + MacroReglas.pausaEntre(azar: Double.random(in: 0...1))) { [weak self] in
                guard let self, self.vuelta == v else { return }
                self.correr()
            }
        }
        if !lista.isEmpty, !MacroReglas.mismaPagina(nav.web.url?.absoluteString ?? "", lista) {   // quedó dentro de un pedido: a la lista
            guard !nav.llaveALaVista else { esperarAJuan(); return }
            guard intento < 3 else { plan.cuantas = hechas; finCorrida = .fallo; poner(.terminada); return }
            nav.abrir(texto: lista)
            ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeAbrir, minimo: 1) { [weak self] _ in
                guard let self, self.vuelta == v else { return }
                self.correrTarjeta(intento + 1, quieta: quieta, repasada: repasada, bajadas: bajadas)
            }
            return
        }
        if nav.privada != nil { esperarAJuan(); return }
        let c = Calendar.current.dateComponents([.year, .month], from: Date())
        let hoy = (anio: c.year ?? 2026, mes: c.month ?? 1)
        let antes = Date()
        // Atado al año: el del filtro, o el de la primera tarjeta tocada (si no lo dice, el de hoy). 0 = aún no se sabe.
        let anio = MacroReglas.anioRecorrido(filtro: filtro, primera: plan.claves?.first, hoy: hoy.anio) ?? 0
        ManosAlma.shared.js("tocar_nueva", ["filtro": filtro, "hechas": plan.claves ?? [], "desde_arriba": arriba, "anio": anio]) { [weak self] r in
            guard let self, self.vuelta == v else { return }
            if r?["te_toca"] != nil { self.esperarAJuan(); return }
            if let k = r?["clave"] as? String, !k.isEmpty {   // tocada (o descartada): no se vuelve a tocar
                self.plan.claves = (self.plan.claves ?? []) + [k]
                let quedan = (r?["quedan"] as? NSNumber)?.intValue ?? 0
                self.plan.cuantas = MacroReglas.cuantasVistas(hay: self.hechas + 1 + quedan, hechas: self.hechas + 1, tope: self.plan.topeTarjetas)
            }
            if (r?["falta"] as? Bool) == true {   // en la página no queda ninguna nueva: bajar, esperar o repasar desde arriba
                let paso = MacroReglas.trasFalta(movio: (r?["movio"] as? Bool) == true, quieta: quieta, repasada: repasada, bajadas: bajadas,
                                                 corte: (r?["corte"] as? Bool) == true)
                let que = paso.0, q = paso.quieta, rep = paso.repasada
                guard que != .terminar else {
                    self.plan.cuantas = self.hechas; self.poner(self.hallazgos.isEmpty ? .quieta : .terminada)
                    UINotificationFeedbackGenerator().notificationOccurred(.success); return
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + (q == 0 ? 0.9 : 1.5)) { [weak self] in
                    guard let self, self.vuelta == v else { return }
                    self.correrTarjeta(intento, quieta: q, repasada: rep, bajadas: bajadas + 1, arriba: que == .desdeArriba)
                }
                return
            }
            let tarjeta = r?["texto"] as? String ?? ""
            guard (r?["ok"] as? Bool) == true else {
                let motivo = r?["tapado"] != nil ? "Algo tapaba esta tarjeta (un aviso); solo tengo lo que dice la lista."
                    : r?["riesgo"] != nil ? "No la toqué: su botón compra, paga o envía." : "La página no contestó; solo tengo lo que dice la lista."
                anotar(MacroReglas.hallazgoTarjeta(url: lista, texto: "", tarjeta: tarjeta, numero: numero, abrio: false, hoy: hoy, datos: self.plan.datos, motivo: motivo), volver: false)
                return
            }
            ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeDespues, minimo: 1.2) { [weak self] _ in
                guard let self, self.vuelta == v else { return }
                ManosAlma.shared.js("texto", [:]) { [weak self] t in
                    guard let self, self.vuelta == v else { return }
                    if t?["te_toca"] != nil || ManosAlma.shared.nav?.privada != nil { self.esperarAJuan(); return }
                    let url = t?["url"] as? String ?? nav.web.url?.absoluteString ?? ""
                    let abrio = !url.isEmpty && !MacroReglas.mismaPagina(url, lista)
                    var motivo = ""
                    if !abrio, let f = Navegador.frenada, f.t >= antes {   // la web quiso mandar a su app en vez de mostrar el pedido
                        motivo = "Al tocarla, la página quiso abrir su app (\(f.esquema)://) en vez de mostrar el pedido; solo tengo lo que dice la lista."
                        Navegador.frenada = nil
                    }
                    anotar(MacroReglas.hallazgoTarjeta(url: abrio ? url : lista, texto: t?["texto"] as? String ?? "", tarjeta: tarjeta, numero: numero,
                                                       abrio: abrio, hoy: hoy, datos: self.plan.datos, motivo: motivo), volver: abrio)
                }
            }
        }
    }

    func olvidar(_ r: MacroReglas.Receta) { recetas.removeAll { $0.id == r.id }; guardarRecetas() }

    private static var archivoRecetas: URL { archivo.deletingLastPathComponent().appendingPathComponent("macros.json") }
    private static var archivoOriginales: URL { archivo.deletingLastPathComponent().appendingPathComponent("macros-originales.json") }
    private func guardarRecetas() {
        if let d = try? JSONEncoder().encode(recetas) {
            try? d.write(to: Macro.archivoRecetas, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    /// Los enlaces a recorrer: los de la página abierta; si Juan quedó dentro de una página al enseñar, los que tenía la
    /// lista cuando tocó el botón Macro; y si tampoco, se vuelve a abrir la lista y se mira otra vez.
    private func reunir(filtro: String, sitio: String, tope: Int, volver: Bool, _ fin: @escaping ([String]) -> Void) {
        ManosAlma.shared.js("enlaces", ["filtro": filtro]) { [weak self] r in
            guard let self else { return }
            var urls = MacroReglas.elegir(r?["enlaces"] as? [String] ?? [], filtro: filtro, sitio: sitio, tope: tope)
            // Dentro de un pedido puede haber un enlace suelto que calza: la lista manda si trae más.
            let deLista = MacroReglas.elegir(self.enlacesLista, filtro: filtro, sitio: sitio, tope: tope)
            if deLista.count > urls.count { urls = deLista }
            let aqui = ManosAlma.shared.nav?.web.url?.absoluteString ?? ""
            if urls.count <= 1, volver, !self.lista.isEmpty, aqui != self.lista, let nav = ManosAlma.shared.nav, !nav.llaveALaVista {
                nav.abrir(texto: self.lista)
                ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeAbrir, minimo: 1) { [weak self] _ in
                    guard let self else { return }
                    self.reunir(filtro: filtro, sitio: sitio, tope: tope, volver: false, fin)
                }
                return
            }
            fin(urls)
        }
    }

    // MARK: - Los botones de la franja

    func pausar() { guard estado == .corriendo || estado == .teToca else { return }; pausaSola = false; poner(.pausada) }
    func seguir() {
        guard estado == .pausada else { return }
        guard MacroReglas.sigue(plan, hechas: hechas) else { plan.cuantas = plan.tarjeta != nil ? hechas : plan.cuantas; poner(.terminada); return }
        pausaSola = false; poner(.corriendo); correr()
    }
    func parar() { if estado != .terminada && estado != .quieta { finCorrida = .paro }; poner(hallazgos.isEmpty ? .quieta : .terminada) }
    /// Juan cierra la franja: se borra lo guardado.
    func borrar() {
        plan = MacroReglas.Plan(); hallazgos = []; poner(.quieta)
        try? FileManager.default.removeItem(at: Macro.archivo)
    }

    /// El archivo para compartir (JSON), con lo que lleva hasta ahora.
    var paraCompartir: String {
        let f = ISO8601DateFormatter()
        return MacroReglas.archivo(plan, hallazgos, cuando: f.string(from: Date()))
    }

    // MARK: - El recorrido

    private func poner(_ e: MacroReglas.Estado) {
        vuelta += 1
        estado = e
        UIApplication.shared.isIdleTimerDisabled = e == .corriendo || e == .teToca
        guardar()
        if e == .terminada { enviarAHoja() } else if e == .quieta || e == .corriendo { hoja = "" }
        if e == .terminada || e == .quieta, let ini = inicioCorrida { inicioCorrida = nil; mandarRecibo(desde: ini) }
    }

    // MARK: - Mejora continua (Hub: specs/2026-12-08-mejora-continua)

    /// La forma de una Macro recién guardada va al Hub una vez, solo si es nueva o cambió (repetirla no la vuelve a mandar).
    private func mandarForma(_ r: MacroReglas.Receta, antes: MacroReglas.Receta?) {
        guard antes.map(MacroReglas.sinCandidata) != MacroReglas.sinCandidata(r), recetas.contains(where: { $0.id == r.id }) else { return }
        let leccion = leccion.map(Direcciones.texto)
        var r = r
        r.lista = Direcciones.limpia(r.lista); r.pasos = r.pasos?.map(Direcciones.texto)
        alHub("macroGuardada", "forma", MacroReglas.paraHub(r, leccion: leccion))
    }
    /// El recibo de la corrida que acaba de terminar, parar o fallar: solo conteos (nunca enlaces, montos ni textos).
    private func mandarRecibo(desde ini: Date) {
        let r = MacroReglas.reciboCorrida(plan, hallazgos, sitio: MacroReglas.sitioDe(plan), inicio: ini, fin: Date(), esperoJuan: esperas, como: finCorrida,
                                          version: versionCorrida)
        finCorrida = .termino; versionCorrida = "original"
        guard !r.nombre.isEmpty, !r.sitio.isEmpty else { return }
        alHub("macroCorrida", "recibo", r)
    }
    /// Al abrir el navegador (no más de una vez cada 5 min): las directas a prueba y las decisiones del Hub (T5). Lo que
    /// reemplaza lo vuelve a comprobar MacroReglas.reemplaza (Funcionó y una corrida igual o mejor); la original queda 30 días.
    func pedirMejoras(deshacer: String = "") {
        guard !deshacer.isEmpty || Date().timeIntervalSince(ultimasMejoras) > 300 else { return }
        ultimasMejoras = Date()
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        var cuerpo: [String: Any] = ["hub": 1, "action": "macroMejoras", "app": "alma", "token": token, "session": sesion]
        if !deshacer.isEmpty { cuerpo["deshacer"] = deshacer }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 30
        r.httpBody = try? JSONSerialization.data(withJSONObject: cuerpo)
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            guard let data, let m = try? JSONDecoder().decode(MacroReglas.Mejoras.self, from: data), m.ok == true else { return }
            DispatchQueue.main.async {
                guard let self, self.estado != .corriendo, self.estado != .teToca else { return }
                let x = MacroReglas.mejoras(self.recetas, respaldos: self.originales, m, ahora: Date())
                if x.recetas != self.recetas { self.recetas = x.recetas; self.guardarRecetas() }
                if x.respaldos != self.originales { self.originales = x.respaldos; self.guardarOriginales() }
            }
        }.resume()
    }
    /// Correr una vez la versión directa a prueba (el botón «<nombre> · directa (a prueba)»).
    func probarDirecta(_ r: MacroReglas.Receta) { repetir(r, directa: true) }
    /// Deshacer (30 días): vuelve la original y el Hub lo anota.
    func deshacer(_ o: MacroReglas.Respaldo) {
        guard estado != .corriendo, estado != .teToca,
              let x = MacroReglas.deshacer(o.original.id, recetas: recetas, respaldos: originales, ahora: Date()) else { return }
        recetas = x.recetas; guardarRecetas()
        originales = x.respaldos; guardarOriginales()
        pedirMejoras(deshacer: x.hubId)
    }
    private func guardarOriginales() {
        if let d = try? JSONEncoder().encode(originales) {
            try? d.write(to: Macro.archivoOriginales, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    /// Al Hub sin esperar ni reintentar: un recibo que no sale nunca frena ni rompe el recorrido. Sin sesión, no pasa nada.
    private func alHub<T: Encodable>(_ accion: String, _ clave: String, _ valor: T) {
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url),
              let d = try? JSONEncoder().encode(valor), let objeto = try? JSONSerialization.jsonObject(with: d) else { return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 30
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["hub": 1, "action": accion, "app": "alma", "token": token, "session": sesion, clave: objeto])
        URLSession.shared.dataTask(with: r) { _, _, _ in }.resume()
    }

    /// Los pedidos del recorrido, a la hoja «insumos & gastos»: la app los entrega al Hub y Mi escribe una fila por pedido,
    /// sin duplicar. Sola al terminar; con la tabla de la franja, cuando Juan quiera (también en pausa).
    func enviarAHoja(_ intento: Int = 0) {
        let pedidos = MacroReglas.paraHoja(hallazgos)
        guard !pedidos.isEmpty, !enviandoHoja || intento > 0 else { return }
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            hoja = MacroReglas.fraseHoja(ok: false, frase: nil, error: "session", sinRed: false); return
        }
        enviandoHoja = true; hoja = "Escribiendo \(pedidos.count) en la hoja…"
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 60
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["hub": 1, "action": "recorridoHoja", "app": "alma", "token": token, "session": sesion, "pedidos": pedidos.map { Direcciones.salida($0) }])
        URLSession.shared.dataTask(with: r) { [weak self] data, _, err in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async {
                guard let self else { return }
                if (j?["ocupada"] as? Bool) == true, intento < 2 {   // la hoja estaba ocupada: otro intento en unos segundos
                    DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.enviarAHoja(intento + 1) }
                    return
                }
                self.enviandoHoja = false
                self.hoja = MacroReglas.fraseHoja(ok: (j?["ok"] as? Bool) == true, frase: j?["frase"] as? String, error: j?["error"] as? String, sinRed: j == nil && err != nil)
                if (j?["ok"] as? Bool) == true { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            }
        }.resume()
    }

    private func correr() {
        let v = vuelta
        guard estado == .corriendo else { return }
        guard MacroReglas.sigue(plan, hechas: hechas) else { plan.cuantas = plan.tarjeta != nil ? hechas : plan.cuantas; poner(.terminada); UINotificationFeedbackGenerator().notificationOccurred(.success); return }
        guard let nav = ManosAlma.shared.nav, UIApplication.shared.applicationState == .active else { pausaSola = true; poner(.pausada); return }
        // Juan volvió al inicio de Alma: el recorrido espera en pausa (no abre pestañas por su cuenta).
        guard nav.actual != 0 else { pausaSola = false; poner(.pausada); return }
        // La página que se deja no puede tener una llave a la vista (NavegadorReglas.corre): esa la guarda Juan primero.
        nav.siDejaSalir { [weak self] sale in
            guard let self, self.vuelta == v, self.estado == .corriendo else { return }
            if sale { self.seguirCon(nav, v) } else { self.esperarAJuan() }
        }
    }
    private func seguirCon(_ nav: Navegador, _ v: Int) {
        if plan.tarjeta != nil { correrTarjeta(); return }
        let url = plan.urls[hechas]
        nav.abrir(texto: url)
        ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeAbrir, minimo: 0.8) { [weak self] _ in
            guard let self, self.vuelta == v else { return }
            self.tocar(0, v) { [weak self] in
                guard let self, self.vuelta == v else { return }
                ManosAlma.shared.js("texto", [:]) { [weak self] r in
                    guard let self, self.vuelta == v else { return }
                    if r?["te_toca"] != nil || ManosAlma.shared.nav?.privada != nil { self.esperarAJuan(); return }
                    let c = Calendar.current.dateComponents([.year, .month], from: Date())
                    var h = MacroReglas.hallazgo(url: url, texto: r?["texto"] as? String ?? "", hoy: (c.year ?? 2026, c.month ?? 1), datos: self.plan.datos)
                    if r == nil { h.nota = "La página no contestó; revisa el enlace." }
                    self.hallazgos.append(h)
                    self.guardar()
                    DispatchQueue.main.asyncAfter(deadline: .now() + MacroReglas.pausaEntre(azar: Double.random(in: 0...1))) { [weak self] in
                        guard let self, self.vuelta == v else { return }
                        self.correr()
                    }
                }
            }
        }
    }

    /// Los toques de la página, uno a la vez, con su pausa y esperando a que la página reaccione.
    private func tocar(_ i: Int, _ v: Int, _ fin: @escaping () -> Void) {
        guard i < plan.toques.count else { fin(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + MacroReglas.pausaToque(azar: Double.random(in: 0...1))) { [weak self] in
            guard let self, self.vuelta == v else { return }
            if ManosAlma.shared.nav?.privada != nil { self.esperarAJuan(); return }
            ManosAlma.shared.js("tocar_texto", ["texto": self.plan.toques[i]]) { [weak self] r in
                guard let self, self.vuelta == v else { return }
                if r?["te_toca"] != nil { self.esperarAJuan(); return }
                let toco = (r?["ok"] as? Bool) == true && r?["ya"] == nil
                ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeDespues, minimo: toco ? 0.8 : 0) { [weak self] _ in
                    guard let self, self.vuelta == v else { return }
                    self.tocar(i + 1, v, fin)
                }
            }
        }
    }

    /// Te toca a ti: se espera a que Juan termine (la pausa de privacidad se quita) y se vuelve a abrir la misma página.
    private func esperarAJuan() {
        esperas += 1
        poner(.teToca)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        let v = vuelta
        func mirar() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self, self.vuelta == v, self.estado == .teToca else { return }
                if ManosAlma.shared.nav?.privada != nil { mirar(); return }
                // La app ya no ve nada privado: se confirma con la página antes de volver a abrirla (no recargar un captcha).
                ManosAlma.shared.js("texto", [:]) { [weak self] r in
                    guard let self, self.vuelta == v, self.estado == .teToca else { return }
                    if r?["te_toca"] != nil { mirar() } else { self.poner(.corriendo); self.correr() }
                }
            }
        }
        mirar()
    }

    // MARK: - Guardar

    private static var archivo: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("macro.json")
    }

    private func guardar() {
        guard estado != .quieta else { return }
        if let d = try? JSONEncoder().encode(Guardado(plan: plan, hallazgos: hallazgos, estado: estado)) {
            try? d.write(to: Macro.archivo, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}

/// La franja del recorrido, arriba del navegador: cómo va, pausa, seguir, parar y compartir lo guardado.
struct MacroFranja: View {
    @ObservedObject var macro = Macro.shared

    private var titulo: String {
        if macro.ensenando { return "Enseñando a Alma" + (macro.leccion.isEmpty ? "" : " · \(macro.leccion.count) toques") }
        if !macro.aviso.isEmpty && macro.estado == .quieta { return "La macro no empezó" }
        switch macro.estado {
        case .corriendo: return "Recorrido · \(macro.hechas) de \(macro.total)"
        case .pausada: return "En pausa · \(macro.hechas) de \(macro.total)"
        case .teToca: return "Te toca a ti · \(macro.hechas) de \(macro.total)"
        case .terminada: return "Recorrido listo · \(macro.hechas) de \(macro.total)"
        case .quieta: return ""
        }
    }
    private var detalle: String {
        if macro.ensenando { return macro.aviso.isEmpty ? "Abre un pedido como lo harías tú. Cuando termines, toca Listo." : macro.aviso }
        if !macro.aviso.isEmpty && macro.estado == .quieta { return macro.aviso }
        switch macro.estado {
        case .corriendo: return "Faltan " + MacroReglas.falta(macro.total - macro.hechas, toques: macro.plan.toques.count) + ". Deja la app abierta."
        case .pausada: return macro.hoja.isEmpty ? "Toca seguir para continuar." : macro.hoja
        case .teToca: return "La página pide algo tuyo. Al terminar, sigo sola."
        case .terminada:
            if !macro.hoja.isEmpty { return macro.hoja }
            return (macro.incompletas > 0 ? "\(macro.incompletas) con datos por revisar. Compártelo para cargarlo." : "Compártelo para cargarlo.")
                + (macro.cancelados > 0 ? " · \(macro.cancelados) cancelados fuera" : "")
        case .quieta: return ""
        }
    }

    /// Las tintas del aviso de vidrio (las mismas que AvisoTema le pasa a su contenido).
    @Environment(\.colorScheme) private var esquema
    private var tintas: Tema.Tintas { Tema.tintas(sobre: TemaReglas.fondoAviso(oscuro: esquema == .dark)) }
    /// «Listo»: el coral lleno no lleva letra (pasa a su coral de letra) y la letra sale de tintaSobre.
    private var listoFondo: UInt32 { TemaReglas.rellenoConLetra(TemaReglas.coral) }

    var body: some View {
        AvisoTema { t in
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(titulo).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(t.principal)
                            .lineLimit(1).minimumScaleFactor(0.85)
                        Text(detalle).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    if macro.ensenando {
                        Button { macro.terminarDeEnsenar() } label: {
                            Text("Listo").font(Tema.letra(TemaReglas.cuerpo, .seminegrita))
                                .foregroundStyle(Tema.color(TemaReglas.tintaSobre(listoFondo)))
                                .padding(.horizontal, 14).frame(minHeight: 44)
                                .background(Capsule().fill(Tema.color(listoFondo))).contentShape(Capsule())
                        }.buttonStyle(.plain).accessibilityLabel("Listo: terminar de enseñar y empezar el recorrido")
                        boton("xmark", "Dejar de enseñar") { macro.dejarDeEnsenar() }
                    } else if !macro.aviso.isEmpty && macro.estado == .quieta {
                        boton("xmark", "Cerrar el aviso") { macro.quitarAviso() }
                    }
                    if macro.estado == .corriendo || macro.estado == .teToca {
                        boton("pause.fill", "Pausar el recorrido") { macro.pausar() }
                    }
                    if macro.estado == .pausada {
                        boton("play.fill", "Seguir el recorrido") { macro.seguir() }
                        boton("stop.fill", "Parar el recorrido") { macro.parar() }
                    }
                    if macro.estado == .terminada || macro.estado == .pausada, macro.vaAHoja, !macro.enviandoHoja {
                        boton("tablecells", "Escribir los pedidos en la hoja de gastos") { macro.enviarAHoja() }
                    }
                    if macro.estado == .terminada || macro.estado == .pausada, macro.hechas > 0 {
                        ShareLink(item: macro.paraCompartir, subject: Text("Recorrido de Alma")) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: 14, weight: .semibold)).foregroundStyle(t.acento)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }.accessibilityLabel("Compartir lo guardado del recorrido")
                    }
                    if macro.estado == .terminada {
                        boton("xmark", "Cerrar y borrar el recorrido") { macro.borrar() }
                    }
                }
                if macro.total > 0 && macro.estado != .terminada && !macro.ensenando {
                    ProgressView(value: Double(macro.hechas), total: Double(max(macro.total, 1))).tint(Color.almaCoral)
                }
            }
            .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 8)
        }
        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        .frame(maxWidth: 380)
        .padding(.horizontal, 12)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func boton(_ icono: String, _ nombre: String, _ accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Image(systemName: icono).font(.system(size: 14, weight: .semibold)).foregroundStyle(tintas.suave)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(nombre)
    }
}
