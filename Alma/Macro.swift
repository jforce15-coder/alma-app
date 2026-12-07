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
///  · Lo guardado vive en este teléfono (Application Support) hasta que Juan lo comparte o lo borra; no se manda a ningún lado.
final class Macro: ObservableObject {
    static let shared = Macro()

    @Published private(set) var plan = MacroReglas.Plan()
    @Published private(set) var hallazgos: [MacroReglas.Hallazgo] = []
    @Published private(set) var estado: MacroReglas.Estado = .quieta
    /// Se pausó sola porque Juan salió de la app (al volver, sigue).
    private var pausaSola = false
    /// Cada vuelta tiene su número: una vuelta vieja (antes de una pausa) no sigue.
    private var vuelta = 0

    private struct Guardado: Codable { var plan: MacroReglas.Plan; var hallazgos: [MacroReglas.Hallazgo]; var estado: MacroReglas.Estado }

    private init() {
        if let d = try? Data(contentsOf: Macro.archivo), let g = try? JSONDecoder().decode(Guardado.self, from: d) {
            plan = g.plan; hallazgos = g.hallazgos
            // Al abrir la app, un recorrido a medias queda en pausa: Juan decide si sigue.
            estado = g.estado == .terminada || g.plan.urls.isEmpty ? g.estado : .pausada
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
    var total: Int { plan.urls.count }
    var incompletas: Int { hallazgos.filter { !$0.nota.isEmpty }.count }
    var aLaVista: Bool { estado != .quieta }

    // MARK: - La herramienta de la voz (macro)

    /// accion: empezar · estado · pausar · seguir · parar. Siempre contesta.
    func herramienta(_ p: [String: Any], _ fin: @escaping (String, Bool) -> Void) {
        let accion = ManosAlma.texto(p["accion"]).lowercased()
        switch accion {
        case "empezar": empezar(p, fin)
        case "pausar": pausar(); fin(responde(), false)
        case "seguir": seguir(); fin(responde(), false)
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
            fin(ManosAlma.json(["error": "Ya hay un recorrido en marcha. " + MacroReglas.resumen(plan, hechas: hechas, incompletas: incompletas, estado: estado)]), true); return
        }
        guard let nav = ManosAlma.shared.nav, !nav.enInicio, let sitio = nav.web.url?.host else {
            fin(ManosAlma.json(["error": "No hay una página abierta. Abre primero la lista (por ejemplo, la de pedidos) y baja hasta que se vean todos los que hay que recorrer."]), true); return
        }
        if let m = nav.privada { fin(ManosAlma.teToca(m), false); return }
        let filtro = ManosAlma.texto(p["enlaces"]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard filtro.count >= 3 else {
            fin(ManosAlma.json(["error": "Falta enlaces: el pedazo de dirección que tienen las páginas a abrir (míralo con leer_pagina en uno de los enlaces de la lista)."]), true); return
        }
        let pedido = Int(ManosAlma.texto(p["maximo"])) ?? MacroReglas.maximo
        let tope = min(max(pedido, 1), MacroReglas.maximo)
        ManosAlma.shared.js("enlaces", ["filtro": filtro]) { [weak self] r in
            guard let self else { return }
            guard let r else { fin(ManosAlma.sinRespuesta, true); return }
            if r["te_toca"] != nil, let m = NavegadorReglas.Motivo(rawValue: r["motivo"] as? String ?? "") { fin(ManosAlma.teToca(m), false); return }
            let urls = MacroReglas.elegir(r["enlaces"] as? [String] ?? [], filtro: filtro, sitio: sitio, tope: tope)
            guard !urls.isEmpty else {
                fin(ManosAlma.json(["error": "En esta página no encontré enlaces con «\(filtro)». Revisa con leer_pagina cómo son los enlaces de la lista, o baja para que carguen."]), true); return
            }
            var plan = MacroReglas.Plan()
            plan.nombre = String(ManosAlma.texto(p["nombre"]).prefix(60))
            plan.filtro = filtro
            plan.toques = MacroReglas.toques(ManosAlma.texto(p["tocar"]))
            plan.urls = urls
            self.plan = plan; self.hallazgos = []; self.pausaSola = false
            self.poner(.corriendo)
            self.correr()
            fin(ManosAlma.json(["ok": true, "paginas": urls.count,
                                "que": "Empecé el recorrido: \(urls.count) páginas, \(MacroReglas.falta(urls.count, toques: plan.toques.count)). "
                                    + "Dile a Juan cuántas son y que ya puede colgar: sigo sola mientras la app esté abierta y a la vista, "
                                    + "y si la página pide «soy humano» lo espero. El avance se ve arriba del navegador."]), false)
        }
    }

    // MARK: - Los botones de la franja

    func pausar() { guard estado == .corriendo || estado == .teToca else { return }; pausaSola = false; poner(.pausada) }
    func seguir() {
        guard estado == .pausada else { return }
        guard hechas < total else { poner(.terminada); return }
        pausaSola = false; poner(.corriendo); correr()
    }
    func parar() { poner(hallazgos.isEmpty ? .quieta : .terminada) }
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
    }

    private func correr() {
        let v = vuelta
        guard estado == .corriendo else { return }
        guard hechas < total else { poner(.terminada); UINotificationFeedbackGenerator().notificationOccurred(.success); return }
        guard let nav = ManosAlma.shared.nav, UIApplication.shared.applicationState == .active else { pausaSola = true; poner(.pausada); return }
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
                    var h = MacroReglas.hallazgo(url: url, texto: r?["texto"] as? String ?? "", hoy: (c.year ?? 2026, c.month ?? 1))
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
        switch macro.estado {
        case .corriendo: return "Recorrido · \(macro.hechas) de \(macro.total)"
        case .pausada: return "En pausa · \(macro.hechas) de \(macro.total)"
        case .teToca: return "Te toca a ti · \(macro.hechas) de \(macro.total)"
        case .terminada: return "Recorrido listo · \(macro.hechas) de \(macro.total)"
        case .quieta: return ""
        }
    }
    private var detalle: String {
        switch macro.estado {
        case .corriendo: return "Faltan " + MacroReglas.falta(macro.total - macro.hechas, toques: macro.plan.toques.count) + ". Deja la app abierta."
        case .pausada: return "Toca seguir para continuar."
        case .teToca: return "La página pide algo tuyo. Al terminar, sigo sola."
        case .terminada: return macro.incompletas > 0 ? "\(macro.incompletas) con datos por revisar. Compártelo para cargarlo." : "Compártelo para cargarlo."
        case .quieta: return ""
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titulo).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.almaTinta)
                    Text(detalle).font(.system(size: 12)).foregroundStyle(Color.almaTinta.opacity(0.65))
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                if macro.estado == .corriendo || macro.estado == .teToca {
                    boton("pause.fill", "Pausar el recorrido") { macro.pausar() }
                }
                if macro.estado == .pausada {
                    boton("play.fill", "Seguir el recorrido") { macro.seguir() }
                    boton("stop.fill", "Parar el recorrido") { macro.parar() }
                }
                if macro.estado == .terminada || macro.estado == .pausada, macro.hechas > 0 {
                    ShareLink(item: macro.paraCompartir, subject: Text("Recorrido de Alma")) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.almaCoral)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }.accessibilityLabel("Compartir lo guardado del recorrido")
                }
                if macro.estado == .terminada {
                    boton("xmark", "Cerrar y borrar el recorrido") { macro.borrar() }
                }
            }
            if macro.total > 0 && macro.estado != .terminada {
                ProgressView(value: Double(macro.hechas), total: Double(max(macro.total, 1))).tint(Color.almaCoral)
            }
        }
        .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.ultraThinMaterial))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.almaBorde, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        .frame(maxWidth: 380)
        .padding(.horizontal, 12)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func boton(_ icono: String, _ nombre: String, _ accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Image(systemName: icono).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.almaTinta.opacity(0.75))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(nombre)
    }
}
