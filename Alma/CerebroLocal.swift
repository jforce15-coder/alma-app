import Combine
import Foundation
import UIKit
#if canImport(FoundationModels)
import FoundationModels
#endif

/// La medición del cerebro local (Juan, 23-dic-2026; CerebroLocalReglas): le pasa al modelo de Apple que vive en el teléfono las
/// 60 frases inventadas y cuenta qué elige. Solo la usa la sección «Qué puede este equipo» de Voces locales: ni las llamadas ni
/// el chat pasan por aquí (hay un check). Sin red: nada se baja y nada sale del teléfono.
@MainActor
final class CerebroLocal: ObservableObject {
    typealias R = CerebroLocalReglas

    @Published private(set) var equipo: R.Equipo = .otro
    @Published private(set) var midiendo = false
    @Published private(set) var hechas = 0
    @Published private(set) var total = 0
    @Published private(set) var informe: String?

    private var tarea: Task<Void, Never>?
    private var motivoParada: String?

    // MARK: - Si este equipo puede

    func revisar() { equipo = Self.verEquipo() }

    private static func verEquipo() -> R.Equipo {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *) else { return .iosViejo }
        let modelo = SystemLanguageModel.default
        switch modelo.availability {
        case .available:
            return R.Idioma.allCases.contains(where: { trabaja($0, modelo) }) ? .puede : .sinIdioma
        case .unavailable(let motivo):
            switch motivo {
            case .deviceNotEligible: return .noCompatible
            case .appleIntelligenceNotEnabled: return .apagada
            case .modelNotReady: return .preparando
            @unknown default: return .otro
            }
        @unknown default: return .otro
        }
        #else
        return .iosViejo
        #endif
    }

    // MARK: - Medir y parar

    private static var enLlamada: Bool { VozNativa.shared.estado == .hablando || VozNativa.shared.estado == .conectando }

    func medir() {
        guard !midiendo else { return }
        revisar()
        guard equipo == .puede, !Self.enLlamada else { return }
        midiendo = true; informe = nil; hechas = 0; total = 0; motivoParada = nil
        tarea = Task { await correr() }
    }

    func parar(_ motivo: String = "la paraste") {
        guard midiendo, motivoParada == nil else { return }
        motivoParada = motivo
        tarea?.cancel()
    }

    private func correr() async {
        defer { midiendo = false; tarea = nil }
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *) else { return }
        // La pantalla no se apaga mientras mide. Al terminar manda lo que pidan las demás partes en ese momento, no lo de antes.
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = Self.otraParteDespierta }

        let modelo = SystemLanguageModel.default
        let sinIdioma = R.Idioma.allCases.filter { !Self.trabaja($0, modelo) }
        let frases = R.frases.filter { !sinIdioma.contains($0.idioma) }
        total = frases.count
        let antes = Self.foto()
        var medidas: [R.Medida] = [], primerError: String?
        for f in frases {
            if Self.enLlamada { parar("empezó una llamada") }
            if Task.isCancelled { break }
            let desde = ProcessInfo.processInfo.systemUptime
            let salida = await Self.preguntar(f)
            let tardo = ProcessInfo.processInfo.systemUptime - desde
            if Task.isCancelled { break }   // la frase cortada a la mitad no se cuenta
            switch salida {
            case .dijo(let t): medidas.append(R.Medida(f, salida: t, segundos: tardo))
            case .filtro: medidas.append(R.Medida(f, sin: .filtro, segundos: tardo))
            case .demora:
                medidas.append(R.Medida(f, sin: .demora, segundos: tardo))
                try? await Task.sleep(nanoseconds: 1_000_000_000)   // que la frase cancelada suelte el modelo antes de la otra
            case .error(let e):
                medidas.append(R.Medida(f, sin: .error, segundos: tardo))
                if primerError == nil { primerError = e }
            }
            hechas = medidas.count
        }
        let parada = motivoParada.map { "\($0) en la frase \(medidas.count) de \(frases.count)" }
        informe = R.informe(R.resumir(medidas), antes: antes, despues: Self.foto(), ios: UIDevice.current.systemVersion, equipo: Self.modeloDelEquipo(),
                            sinIdioma: sinIdioma, parada: parada, primerError: primerError)
        #endif
    }

    /// Quién más pide la pantalla despierta ahora mismo. Si otra parte empieza a pedirla, se suma aquí (hay un check).
    private static var otraParteDespierta: Bool {
        Conferencia.shared.activa || GuiaCamino.shared.activa || SesionesAgentes.shared.desperte || VentanaTarjeta.shared.ventana?.isHidden == false
            || Macro.shared.estado == .corriendo || Macro.shared.estado == .teToca
            || AlmaExpandida.shared.despierta || Aprender.shared.despierta || EscaneoModelo.despierta || CoachModelo.despierta
            || SessionMoments.shared.despierta
    }

    /// El lector de batería se prende solo para esta lectura y vuelve en el acto: nunca le cambia nada al Modo calle.
    private static func foto() -> R.Foto {
        let d = UIDevice.current, leia = d.isBatteryMonitoringEnabled
        d.isBatteryMonitoringEnabled = true
        defer { d.isBatteryMonitoringEnabled = leia }
        let nivel = d.batteryLevel
        return R.Foto(memoriaMB: MemoriaApp.huella().map { $0 / 1_048_576 },
                      bateria: nivel < 0 ? nil : Int((nivel * 100).rounded()),
                      cargando: d.batteryState == .charging || d.batteryState == .full,
                      calor: ProcessInfo.processInfo.thermalState.rawValue)
    }

    /// «iPhone17,1»: el tipo de aparato, no quién lo tiene.
    private static func modeloDelEquipo() -> String {
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
    }

    // MARK: - El modelo de Apple

    fileprivate enum Salida { case dijo(String), filtro, error(String), demora }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func trabaja(_ i: R.Idioma, _ modelo: SystemLanguageModel) -> Bool {
        modelo.supportsLocale(Locale(identifier: i.region))
    }

    /// Una frase, con su sesión nueva: ninguna se entera de la anterior. Gana lo primero: la respuesta, el límite o «Parar».
    /// El límite no espera a que el modelo obedezca la cancelación.
    @available(iOS 26.0, *)
    private static func preguntar(_ f: R.Frase) async -> Salida {
        let carrera = Carrera()
        let trabajo = Task.detached(priority: .userInitiated) { carrera.gana(await elegir(f)) }
        let reloj = Task.detached {
            try? await Task.sleep(nanoseconds: UInt64(R.limite * 1_000_000_000))
            carrera.gana(.demora)
        }
        let salida = await withTaskCancellationHandler {
            await withCheckedContinuation { carrera.esperar($0) }
        } onCancel: {
            carrera.gana(.demora)   // correr() ve la cancelación y no la cuenta
        }
        trabajo.cancel(); reloj.cancel()
        return salida
    }

    /// Salida guiada: el modelo solo puede devolver uno de los temas de la lista. Sin azar: la misma frase, la misma respuesta.
    @available(iOS 26.0, *)
    nonisolated private static func elegir(_ f: R.Frase) async -> Salida {
        do {
            let lista = DynamicGenerationSchema(name: "Tema", description: "El tema de lo que dijo la persona", anyOf: R.temas)
            let esquema = try GenerationSchema(root: lista, dependencies: [])
            let sesion = LanguageModelSession(model: SystemLanguageModel.default, instructions: R.instrucciones(f.idioma))
            let r = try await sesion.respond(to: f.texto, schema: esquema, includeSchemaInPrompt: true,
                                             options: GenerationOptions(sampling: .greedy))
            return .dijo(try r.content.value(String.self))
        } catch {
            let e = String(describing: error)
            return R.esFiltro(e) ? .filtro : .error(e)
        }
    }
    #endif

    /// La primera salida gana; las demás se ignoran.
    private final class Carrera: @unchecked Sendable {
        private let candado = NSLock()
        private var salida: Salida?
        private var espera: CheckedContinuation<Salida, Never>?

        func esperar(_ c: CheckedContinuation<Salida, Never>) {
            candado.lock()
            if let s = salida { candado.unlock(); c.resume(returning: s); return }
            espera = c
            candado.unlock()
        }
        func gana(_ s: Salida) {
            candado.lock()
            guard salida == nil else { candado.unlock(); return }
            salida = s
            let c = espera
            espera = nil
            candado.unlock()
            c?.resume(returning: s)
        }
    }
}
