import Foundation

/// El reloj de la conexión ya adaptado (AlmaControl/Herramientas/adaptar-piezas.py). La sesión se abre antes de instalar las piezas
/// de Apple: esos minutos no cuentan como «no llegó la foto» (iPhone de Juan, 1-ene-2027).
@MainActor final class Chofer: PhoneConnectionDriver {
    var onEvent: ((PhoneConnectionEvent) -> Void)?
    func startTunnel() async throws {}
    func savedDevices() async throws -> [PhonePairedDevice] { [PhonePairedDevice(id: "a", name: "iPhone")] }
    func pair(onCode: @escaping @MainActor (String) -> Void) async throws -> PhonePairedDevice { throw PhoneSetupIssue.pairing }
    func open(deviceID: String) async throws {}
    func close() async {}
}

@main @MainActor struct Prueba {
    static var ahora = 0.0, pruebas = 0, fallas = 0
    static func revisa(_ ok: Bool, _ que: String) { pruebas += 1; if !ok { fallas += 1; print("FALLA: \(que)") } }

    static func abierta() async -> (Chofer, PhoneConnectionSetup) {
        ahora = 0
        let c = Chofer()
        let s = PhoneConnectionSetup(driver: c, now: { ahora }, maximumFrameAge: 5, preparationTimeout: 420)
        s.connect()
        for _ in 0..<2000 where s.state != .checkingReadiness { await Task.yield() }
        revisa(s.state == .checkingReadiness, "la conexión se abre")
        return (c, s)
    }

    static func main() async {
        var (c, s) = await abierta()
        ahora = 200; s.tick()
        revisa(s.state == .checkingReadiness, "a los 200 s sigue instalando, no se corta")
        c.onEvent?(.inputReady(true))
        ahora = 229; s.tick()
        revisa(s.state == .checkingReadiness, "la foto tiene sus 30 s desde que el iPhone está preparado")
        c.onEvent?(.frame(capturedAt: 229, portrait: true))
        revisa(s.state == .ready, "con la foto queda lista")
        ahora = 233; s.tick()
        revisa(s.state == .ready, "una foto de 4 s no la apaga")
        c.onEvent?(.inputReady(false))
        ahora = 264; s.tick()
        revisa(s.state.isReady == false && s.state != .checkingReadiness, "si después se pierden los toques, avisa a los 30 s")

        (c, s) = await abierta()
        c.onEvent?(.inputReady(true))
        ahora = 31; s.tick()
        revisa(s.state == .needsAction(.screenUnavailable), "preparado y sin foto, se detuvo en la pantalla")

        (c, s) = await abierta()
        ahora = 421; s.tick()
        revisa(s.state == .needsAction(.connectionLost), "si nunca termina de prepararse, también se detiene")

        print(fallas == 0 ? "Reloj de la conexión: OK (\(pruebas) pruebas)" : "Reloj de la conexión: \(fallas) de \(pruebas) fallan")
        exit(fallas == 0 ? 0 : 1)
    }
}
