#if canImport(CellUseRuntime)
import CellUse
import SwiftUI
import UserNotifications

struct MandoVista: View {
    @Bindable var motor: MandoMotor
    @AppStorage("mando.minutos") private var minutos = 3
    @State private var orden = ""
    @FocusState private var escribiendo: Bool

    var body: some View {
        Group {
            switch motor.estado {
            case .trabaja(let que): Trabajando(que: que, hecho: motor.hecho) { motor.parar() }
            case .pideSi(let pregunta): PideSi(pregunta: pregunta, foto: motor.fotoDelSi) { motor.contestar($0) } parar: { motor.parar() }
            default: inicio
            }
        }
        .animation(.default, value: motor.estado.activa)
    }

    private var inicio: some View {
        NavigationStack {
            Form {
                resultado
                Section("Tu iPhone") { ConexionVista(motor: motor) }
                Section { DiagnosticoVista(d: motor.diagnostico) } header: { Text("Diagnóstico") } footer: {
                    Text("Si algo no sale, manda una captura de esta parte.")
                }
                Section {
                    TextField("abre Reloj, toca Alarmas, baja y vuelve al inicio", text: $orden, axis: .vertical)
                        .lineLimit(2...5).focused($escribiendo).font(.body)
                        .accessibilityLabel("Qué quieres que haga")
                    Button {
                        escribiendo = false
                        motor.hazlo(orden, minutos: minutos)
                    } label: { Text("Hazlo").font(.headline).frame(maxWidth: .infinity, minHeight: 44) }
                        .buttonStyle(.borderedProminent)
                        .disabled(!motor.conexion.isReady || orden.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: { Text("Qué hago") } footer: {
                    Text(motor.conexion.isReady
                         ? "También puedes dictar con el micrófono del teclado. Entiendo: abre, toca, baja, sube, desliza, escribe, espera y vuelve al inicio."
                         : "Conecta tu iPhone para poder empezar.")
                }
                Section {
                    Stepper("Paro sola a los \(minutos) min", value: $minutos, in: 1...5)
                } footer: {
                    Text("Para detenerme antes: toca Parar en la isla o vuelve a Alma.")
                }
                Section("Lo que nunca hago") {
                    Text("Tocar pantallas de contraseñas, pagos, bancos o llaves.")
                    Text("Enviar, llamar, comprar o borrar sin tu sí.")
                    Text("Mandar tu pantalla a otro lado: la leo aquí, en tu iPhone.")
                }
                Section {
                    LabeledContent("Versión especial", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "")
                    NavigationLink("Avisos de terceros") { Avisos() }
                }
            }
            .navigationTitle("Alma usa tu iPhone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { motor.ventanilla?.mandoCierra() } }
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    @ViewBuilder private var resultado: some View {
        switch motor.estado {
        case .termino(let t): Section { Label(t, systemImage: "checkmark.circle") }
        case .paro(let t): Section { Label(t, systemImage: "hand.raised") }
        default: if let f = motor.falloAlArmar { Section { Label(f, systemImage: "exclamationmark.triangle") } }
        }
    }
}

/// Mientras trabaja, casi toda la pantalla es el botón de parar.
private struct Trabajando: View {
    let que: String
    let hecho: [String]
    let parar: () -> Void
    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Text("Alma está usando tu teléfono").font(.title2.bold()).multilineTextAlignment(.center)
                Text(que).foregroundStyle(.secondary)
                ForEach(Array(hecho.suffix(4).enumerated()), id: \.offset) { _, h in
                    Label(h, systemImage: "checkmark").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            BotonParar(parar: parar)
        }.padding(24)
    }
}

private struct BotonParar: View {
    let parar: () -> Void
    var body: some View {
        Button(action: parar) {
            Text("Parar").font(.system(.largeTitle, weight: .bold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 160, maxHeight: 320)
                .background(Color(red: 0.75, green: 0.11, blue: 0.11), in: .rect(cornerRadius: 36))
        }
        .buttonStyle(.plain).accessibilityHint("Alma suelta tu teléfono ahora mismo")
    }
}

private struct PideSi: View {
    let pregunta: String
    let foto: UIImage?
    let contestar: (Bool) -> Void
    let parar: () -> Void
    var body: some View {
        VStack(spacing: 20) {
            Text(pregunta).font(.title2.bold()).multilineTextAlignment(.center)
            if let foto {
                Image(uiImage: foto).resizable().scaledToFit().clipShape(.rect(cornerRadius: 18))
                    .accessibilityLabel("La pantalla donde haría ese toque")
            }
            Text("Si no contestas en un minuto, no lo hago.").font(.footnote).foregroundStyle(.secondary)
            Button { contestar(true) } label: { Text("Sí, hazlo").font(.headline).frame(maxWidth: .infinity, minHeight: 44) }
                .buttonStyle(.borderedProminent)
            Button { contestar(false) } label: { Text("No").font(.headline).frame(maxWidth: .infinity, minHeight: 44) }
                .buttonStyle(.bordered)
            Button("Parar todo", role: .destructive, action: parar).frame(minHeight: 44)
        }.padding(24)
    }
}

private struct ConexionVista: View {
    let motor: MandoMotor

    var body: some View {
        switch motor.conexion {
        case .idle:
            Text("Alma se conecta a este mismo teléfono. iOS te va a pedir permiso para la red local y para una VPN: es un camino dentro del teléfono, no sale a internet. Mientras está conectada apaga otra VPN que uses.")
                .font(.subheadline).foregroundStyle(.secondary)
            boton("Conectar") {
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                motor.conectar()
            }
        case .startingTunnel: espera("Abriendo el camino")
        case .pairingRequired:
            Text("Falta vincular este iPhone una sola vez. Te voy a dar un código de seis números. Apréndetelo y ve a Ajustes › Privacidad y seguridad › Modo de desarrollador (al final): ahí sale Alma.")
            boton("Vincular") { motor.vincular() }
        case .pairing(let codigo):
            if let codigo {
                Text(codigo).font(.system(size: 40, weight: .bold, design: .monospaced)).privacySensitive().frame(maxWidth: .infinity)
                    .accessibilityLabel("Código \(codigo.map(String.init).joined(separator: " "))")
                Text("Ve ya a Ajustes › Privacidad y seguridad › Modo de desarrollador, toca Alma, escríbelo y vuelve. No se lo des a nadie.")
                Text("¿No ves «Modo de desarrollador»? Está al final de la lista y puede salir solo mientras este código está a la vista. Cierra Ajustes y ábrelo otra vez.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else { espera("Preparando el código") }
            boton("Cancelar") { motor.desconectar() }
        case .chooseDevice(let aparatos):
            Text("¿Cuál es este iPhone?")
            ForEach(aparatos) { a in boton(a.name) { motor.conectar(aparato: a.id) } }
        case .connecting: espera("Buscando este iPhone (la primera vez tarda más)")
        case .checkingReadiness:
            if motor.preparado { espera("Revisando la pantalla y los toques") } else {
                espera("Preparando este iPhone")
                Text("Puede tardar unos minutos. Deja Alma abierta.").font(.subheadline).foregroundStyle(.secondary)
            }
        case .ready:
            Label("Conectado", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            boton("Desconectar") { motor.desconectar() }
        case .needsAction(let cual):
            if cual == .prepareServices {
                Text(motor.falloAlPreparar ?? MandoPreparar.fallo ?? Self.explica(cual))
                if motor.preparando { espera("Bajando las piezas de apoyo") } else { boton("Preparar este iPhone") { motor.preparar() } }
            } else {
                Text(Self.explica(cual))
                boton(cual == .pairing ? "Vincular" : "Reintentar") {
                    if cual == .pairing { motor.vincular() } else { motor.conectar() }
                }
            }
        case .stopping: espera("Desconectando")
        }
    }

    private func espera(_ t: String) -> some View { HStack(spacing: 12) { ProgressView(); Text(t) } }
    private func boton(_ t: String, _ hacer: @escaping @MainActor () async -> Void) -> some View {
        Button { Task { await hacer() } } label: { Text(t).frame(maxWidth: .infinity, minHeight: 44) }
    }

    static func explica(_ i: PhoneSetupIssue) -> String {
        switch i {
        case .tunnel: "No se abrió el camino. Acepta la VPN de Alma, apaga otra que tengas y reintenta."
        case .pairing: "El vínculo no quedó. Vincula otra vez y escribe el código en Ajustes."
        case .developerMode: "Prende el Modo de desarrollador en Ajustes › Privacidad y seguridad. El iPhone se reinicia; al volver, confirma."
        case .unlockPhone: "Desbloquea el iPhone y reintenta."
        case .prepareServices: "Falta preparar este iPhone. Bajo unas piezas de Apple para desarrolladores (20 MB) y las instalo aquí mismo. Hazlo con Wi-Fi."
        case .localNetwork: "Da permiso de Red local en Ajustes › Apps › Alma."
        case .unreachable: "No encontré este iPhone. Déjalo prendido, con Wi-Fi, y reintenta."
        case .anotherSession: "Otro programa está controlando este iPhone. Ciérralo y reintenta."
        case .incompatibleRuntime: "Esta versión de Alma no es para la versión de iOS que tienes."
        case .screenUnavailable: "No llegó la foto de la pantalla. Deja el iPhone prendido y reintenta."
        case .inputUnavailable: "Veo la pantalla, pero los toques no están listos. Reintenta."
        case .portraitRequired: "Pon el iPhone derecho y bloquea el giro."
        case .connectionLost: "Se cortó la conexión. Reintenta."
        case .invalidSelection: "Ese iPhone ya no está vinculado. Vincula otra vez."
        case .failed: "No se pudo conectar. Reintenta."
        }
    }
}

/// Cada paso y dónde se detuvo (MandoDiagnostico), con lo que hace falta para leer una captura.
private struct DiagnosticoVista: View {
    let d: MandoDiagnostico
    var body: some View {
        ForEach(MandoDiagnostico.Paso.allCases, id: \.self) { p in
            HStack(spacing: 8) {
                Text(p.nombre)
                Spacer(minLength: 8)
                Image(systemName: Self.dibujo(d.marca(p))).accessibilityHidden(true)
                Text(d.marca(p).rawValue)
            }
            .foregroundStyle(d.marca(p) == .mal ? .primary : .secondary)
            .accessibilityElement(children: .combine)
        }
        LabeledContent("iOS", value: UIDevice.current.systemVersion)
        if let c = d.cuando { LabeledContent("Último intento", value: c.formatted(date: .abbreviated, time: .standard)) }
        if !d.codigo.isEmpty { LabeledContent("Código", value: d.codigo).textSelection(.enabled) }
    }
    private static func dibujo(_ m: MandoDiagnostico.Marca) -> String {
        switch m { case .falta: "circle"; case .va: "ellipsis.circle"; case .bien: "checkmark.circle"; case .mal: "exclamationmark.triangle" }
    }
}

private struct Avisos: View {
    var body: some View {
        ScrollView { Text(Self.texto).font(.footnote.monospaced()).textSelection(.enabled).padding() }
            .navigationTitle("Avisos de terceros").navigationBarTitleDisplayMode(.inline)
    }
    private static var texto: String {
        ["AVISOS-DE-TERCEROS.md", "cell-use-NOTICE.txt", "cell-use-Apache-2.0.txt", "DeviceHub-MIT.txt", "Licenses/idevice-MIT.txt", "Licenses/Swift.md"]
            .compactMap { Bundle(for: MandoPuerta.self).url(forResource: $0, withExtension: nil).flatMap { try? String(contentsOf: $0, encoding: .utf8) } }
            .joined(separator: "\n\n———\n\n")
    }
}
#endif
