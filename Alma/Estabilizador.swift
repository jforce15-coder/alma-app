import CoreBluetooth
import SwiftUI
import UIKit

/// Explorador del estabilizador (Juan, 11-dic-2026: opción B, usar SU DJI Osmo Mobile 3). Ajustes → Diagnóstico →
/// «Explorador del estabilizador» abre esta pantalla (Puente: accion "estabilizador"; el Hub solo la muestra al
/// administrador principal). Antes de construir el modo escritorio (girar hacia quien habla) hay que saber si el motor del
/// OM3 obedece a la app. Esto solo prueba y anota; nada más de Alma cambia.
///   1. Busca el estabilizador: lo que ya está conectado al iPhone con el servicio de DJI (FFF0) y lo que se anuncia cerca.
///      Los que parecen Osmo (nombre DJI, OM, Osmo o FFF0) salen primero. La app Mimo tiene que estar cerrada.
///   2. Se conecta, descubre servicios y características, se suscribe a lo que avisa y lee lo legible (menos el nombre del
///      aparato y el número de serie). Lo que llega por FFF4 se arma en paquetes DUML (EstabilizadorReglas.swift) y se ve en
///      vivo, con cuántas veces llegó cada comando: así se ve qué cambia al mover el joystick o tocar un botón.
///   3. Los botones de giro mandan por FFF5 los comandos públicos de om-research (despacio: 15° o 15°/s). Al cerrar la
///      pantalla se manda «Parar» antes de soltar la conexión.
///   4. «Mandar al Hub»: el registro sin datos personales (mismo formato que el del anillo) va al Hub (action
///      estabilizadorBle), que guarda solo el último en ESTAB_BLE_<clave>; Claude lo lee con el robot («anillo», campo
///      estabilizador).
///   5. Fase 1b (Juan, 11-dic-2026): lo que llega pasa por el Filtro (sin repetidos: el latido 04·57 de 20 veces por segundo
///      sale una vez y luego solo cuando cambia), y el registro guarda siempre ±3 s alrededor de cada marca. En vivo se ven
///      la actitud y qué byte de 04·57 cambia con cada botón. «Centrar» usa 04·4C 01 01, y están los candidatos de la segunda
///      vuelta (dormir, vertical ↔ horizontal, modo) con su fuente. Al encontrar el canal de DJI guarda el Osmo para el
///      Servicio del estabilizador (EstabilizadorServicio.swift), que se hace a un lado mientras esta pantalla está abierta.
final class Estabilizador: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    struct Visto: Identifiable {
        let id: UUID
        var nombre: String
        var senal: Int
        var osmo: Bool
        let p: CBPeripheral
    }
    enum Fase: Equatable { case inicio, buscando, elegir, conectando, leyendo, listo, desconectado, error(String) }
    /// Cuántas veces llegó un comando («05·06 batería (probable)» → 12).
    struct Conteo: Identifiable {
        let id: String
        let nombre: String
        let n: Int
    }

    @Published var fase: Fase = .inicio
    @Published var vistos: [Visto] = []
    @Published var lineas: [String] = []
    @Published var veredicto: Estab.Veredicto?
    @Published var textoVeredicto = ""
    @Published var envio = ""
    @Published var enviando = false
    @Published var nombre = ""
    @Published var cuantos = 0          // paquetes DUML que mandó el estabilizador solo
    @Published var bateria = ""
    @Published var puedeGirar = false
    @Published var conteo: [Conteo] = []
    @Published var actitud = ""

    private var central: CBCentralManager?
    private var elegido: CBPeripheral?
    private var escribir: CBCharacteristic?
    private var lector = Estab.Lector()
    private var porComando: [String: Int] = [:]
    private var nombres: [String: String] = [:]
    private var inicio = Date()
    private var disp = DiagAnillo.Dispositivo()
    private var servicios: [DiagAnillo.Servicio] = []
    private var eventos: [DiagAnillo.Evento] = []
    private var marcas: [DiagAnillo.Marca] = []
    private var porLeer = Set<String>()
    private var serviciosPendientes = 0
    private var finBusqueda: DispatchWorkItem?
    private var filtro = Estab.Filtro()
    private var ultimosBotones: [UInt8] = []
    private var seq: UInt16 = 1

    static let fff0 = CBUUID(string: Estab.servicio)
    static let hid = CBUUID(string: "1812")

    // MARK: - Lo que pide la pantalla

    func empezar() {
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) }   // su propio gestor: no toca el del anillo
        else { buscar() }
    }

    func buscar() {
        guard let c = central, c.state == .poweredOn else { return }
        if elegido != nil { soltar() }
        vistos = []; fase = .buscando
        // Lo que ya está conectado al iPhone no se anuncia: se pide al sistema (el canal de DJI, o como control HID si se llama Osmo).
        for p in c.retrieveConnectedPeripherals(withServices: [Estabilizador.fff0]) { agregar(p, nombre: p.name ?? "", senal: 0, osmo: true) }
        for p in c.retrieveConnectedPeripherals(withServices: [Estabilizador.hid]) {
            let n = p.name ?? ""
            if Estab.pareceOsmo(nombre: n, servicios: []) { agregar(p, nombre: n, senal: 0, osmo: true) }
        }
        c.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        finBusqueda?.cancel()
        let fin = DispatchWorkItem { [weak self] in
            guard let self, self.fase == .buscando else { return }
            self.central?.stopScan(); self.fase = .elegir
        }
        finBusqueda = fin
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: fin)
    }

    func elegir(_ v: Visto) {
        guard let c = central else { return }
        finBusqueda?.cancel(); c.stopScan()
        elegido = v.p; v.p.delegate = self; escribir = nil; puedeGirar = false
        disp = DiagAnillo.Dispositivo(); disp.nombre = v.nombre; disp.senal = v.senal
        servicios = []; eventos = []; marcas = []; porLeer = []; lineas = []; cuantos = 0; bateria = ""
        lector = Estab.Lector(); porComando = [:]; nombres = [:]; conteo = []
        filtro = Estab.Filtro(); ultimosBotones = []; actitud = ""
        veredicto = nil; textoVeredicto = ""; envio = ""
        nombre = v.nombre.isEmpty ? "Sin nombre" : v.nombre
        inicio = Date(); fase = .conectando
        anotar("Conectando con " + nombre + "…")
        c.connect(v.p, options: nil)
    }

    /// Un botón: los bytes de EstabilizadorReglas por FFF5, en pedazos del tamaño que acepta el teléfono.
    func mandar(_ o: Estab.Orden) {
        guard let p = elegido, let ch = escribir else { return }
        let b = o.paquete(seq: seq)
        seq = Estab.siguiente(seq)
        let tipo: CBCharacteristicWriteType = ch.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        for pedazo in Estab.pedazos(b, de: p.maximumWriteValueLength(for: tipo)) { p.writeValue(Data(pedazo), for: ch, type: tipo) }
        let t = Date().timeIntervalSince(inicio)
        eventos.append(DiagAnillo.Evento(t: t, servicio: Estab.servicio, caracteristica: Estab.escribe, hex: Estab.hex(b)))
        recortarEventos()
        anotar("→ " + o.titulo + " · " + DiagAnillo.hexEspaciado(Estab.hex(b)))
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func marcar(_ gesto: String) {
        guard elegido != nil else { return }
        let t = Date().timeIntervalSince(inicio)
        marcas.append(DiagAnillo.Marca(t: t, gesto: gesto))
        anotar("— Marca: " + gesto + " —")
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// Al cerrar la pantalla o elegir otro: deja de buscar, manda «Parar» (por si quedó girando) y suelta su conexión.
    func soltar() {
        finBusqueda?.cancel()
        central?.stopScan()
        guard let p = elegido, let c = central else { elegido = nil; return }
        if escribir != nil, p.state == .connected { mandar(.parar) }
        elegido = nil; escribir = nil; puedeGirar = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { c.cancelPeripheralConnection(p) }
    }

    var registro: [String: Any] {
        let v = Bundle.main.infoDictionary
        let app = (v?["CFBundleShortVersionString"] as? String ?? "") + " (" + (v?["CFBundleVersion"] as? String ?? "") + ")"
        return Estab.registro(disp, servicios: servicios, eventos: eventos, marcas: marcas, repetidos: filtro.repetidos, fecha: Date(), app: app)
    }

    /// «Mandar al Hub»: por el mismo canal que el diagnóstico del anillo (la sesión que la app guardó en su llavero).
    func mandarAlHub() {
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            envio = "Abre el inicio de Alma con tu sesión y vuelve a intentar."; return
        }
        enviando = true; envio = "Mandando…"
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 30
        let cuerpo: [String: Any] = ["hub": 1, "action": "estabilizadorBle", "token": token, "session": sesion, "diagnostico": registro]
        r.httpBody = try? JSONSerialization.data(withJSONObject: cuerpo)
        URLSession.shared.dataTask(with: r) { [weak self] data, _, error in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async {
                guard let self else { return }
                self.enviando = false
                if (j?["ok"] as? Bool) == true { self.envio = "Listo: el Hub lo guardó. Claude ya lo puede leer." }
                else { self.envio = "No se pudo mandar: " + ((j?["error"] as? String) ?? error?.localizedDescription ?? "sin respuesta") }
            }
        }.resume()
    }

    // MARK: - Bluetooth

    private func agregar(_ p: CBPeripheral, nombre: String, senal: Int, osmo: Bool) {
        if let i = vistos.firstIndex(where: { $0.id == p.identifier }) {
            if osmo { vistos[i].osmo = true }
            if senal != 0 { vistos[i].senal = senal }
            if vistos[i].nombre.isEmpty { vistos[i].nombre = nombre }
        } else {
            vistos.append(Visto(id: p.identifier, nombre: nombre, senal: senal, osmo: osmo, p: p))
        }
        // Los que parecen Osmo primero; luego lo conectado al iPhone; luego lo más cerca.
        vistos.sort { a, b in
            if a.osmo != b.osmo { return a.osmo }
            if (a.senal == 0) != (b.senal == 0) { return a.senal == 0 }
            return a.senal > b.senal
        }
    }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn: if fase == .inicio || fase == .buscando { buscar() }
        case .unauthorized: fase = .error("Alma no tiene permiso de Bluetooth. Ábrelo en Ajustes del iPhone → Alma → Bluetooth.")
        case .poweredOff: fase = .error("El Bluetooth está apagado. Enciéndelo y vuelve a intentar.")
        case .unsupported: fase = .error("Este teléfono no tiene Bluetooth para esto.")
        default: break
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        let nombre = p.name ?? (ad[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        let servs = ((ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []).map { $0.uuidString }
        let osmo = Estab.pareceOsmo(nombre: nombre, servicios: servs)
        guard !nombre.isEmpty || osmo else { return }   // sin nombre y sin FFF0 son decenas: no se listan
        let r = rssi.intValue
        agregar(p, nombre: nombre, senal: r == 127 ? 0 : r, osmo: osmo)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        guard p == elegido else { return }
        fase = .leyendo
        anotar("Conectado. Buscando sus servicios…")
        p.readRSSI()
        p.discoverServices(nil)
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        guard p == elegido else { return }
        fase = .error("No se pudo conectar: " + (error?.localizedDescription ?? "sin motivo") + ". ¿Está cerrada la app Mimo?")
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard p == elegido else { return }
        anotar("Se desconectó" + (error.map { ": " + $0.localizedDescription } ?? "."))
        escribir = nil; puedeGirar = false
        fase = .desconectado
    }

    func peripheral(_ p: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        if error == nil { disp.senal = RSSI.intValue }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        let ss = p.services ?? []
        anotar("Servicios: " + (ss.isEmpty ? "ninguno a la vista" : ss.map { DiagAnillo.corto($0.uuid.uuidString) }.joined(separator: ", ")))
        serviciosPendientes = ss.count
        if ss.isEmpty { decidir(); return }
        for s in ss {
            servicios.append(DiagAnillo.Servicio(uuid: s.uuid.uuidString))
            p.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        let su = s.uuid.uuidString
        var cars: [DiagAnillo.Caracteristica] = []
        for ch in s.characteristics ?? [] {
            let props = DiagnosticoAnillo.props(ch.properties)
            let cu = DiagAnillo.corto(ch.uuid.uuidString)
            cars.append(DiagAnillo.Caracteristica(uuid: ch.uuid.uuidString, props: props))
            if props.contains("notify") || props.contains("indicate") { p.setNotifyValue(true, for: ch) }
            if DiagAnillo.corto(su) == Estab.servicio, cu == Estab.escribe, props.contains("write") || props.contains("writeNR") { escribir = ch }
            // Se lee lo legible, menos el nombre del aparato (2A00, puede llevar el de una persona) y el número de serie (2A25).
            if props.contains("read"), cu != "2A00", cu != "2A25" { porLeer.insert(su + "|" + ch.uuid.uuidString); p.readValue(for: ch) }
        }
        if let i = servicios.firstIndex(where: { $0.uuid == su }) { servicios[i].caracteristicas = cars }
        anotar(DiagAnillo.corto(su) + " (" + DiagAnillo.nombreServicio(su) + "): " + (cars.isEmpty ? "sin características" : cars.map { DiagAnillo.corto($0.uuid) + " " + $0.props.joined(separator: "/") }.joined(separator: ", ")))
        serviciosPendientes -= 1
        if serviciosPendientes <= 0 { decidir() }
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
        if let e = error { anotar("No avisa " + DiagAnillo.corto(ch.uuid.uuidString) + ": " + e.localizedDescription) }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
        if let e = error { anotar("No se pudo mandar: " + e.localizedDescription) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let su = ch.service?.uuid.uuidString, let v = ch.value else { return }
        let b = [UInt8](v), h = DiagAnillo.hex(b), clave = su + "|" + ch.uuid.uuidString, cu = DiagAnillo.corto(ch.uuid.uuidString)
        if porLeer.remove(clave) != nil {
            if let i = servicios.firstIndex(where: { $0.uuid == su }), let k = servicios[i].caracteristicas.firstIndex(where: { $0.uuid == ch.uuid.uuidString }) {
                servicios[i].caracteristicas[k].valor = h
            }
            switch cu {
            case "2A29": disp.fabricante = DiagAnillo.texto(b) ?? ""
            case "2A24": disp.modelo = DiagAnillo.texto(b) ?? ""
            case "2A26", "2A28": if disp.firmware.isEmpty { disp.firmware = DiagAnillo.texto(b) ?? "" }
            case "2A19": if let x = b.first, x <= 100 { bateria = "\(x) %" }
            default: break
            }
            anotar("Leído " + cu + ": " + (DiagAnillo.texto(b) ?? DiagAnillo.hexEspaciado(h)))
            return
        }
        // Lo que mandó solo.
        let t = Date().timeIntervalSince(inicio)
        if cu == "2A19", let x = b.first, x <= 100 { bateria = "\(x) %" }
        guard DiagAnillo.corto(su) == Estab.servicio, cu == Estab.escucha else {
            eventos.append(DiagAnillo.Evento(t: t, servicio: su, caracteristica: ch.uuid.uuidString, hex: h))
            recortarEventos()
            anotar(DiagAnillo.linea(hora: Date(), servicio: su, caracteristica: ch.uuid.uuidString, hex: h), hora: false)
            return
        }
        // Por FFF4: paquete por paquete, y al registro solo lo que dice algo nuevo (el Filtro quita los repetidos).
        for paq in lector.meter(b) {
            cuantos += 1
            let k = Estab.hx(paq.conjunto) + "·" + Estab.hx(paq.cmd)
            porComando[k, default: 0] += 1
            nombres[k] = Estab.nombre(conjunto: paq.conjunto, cmd: paq.cmd)
            if let bt = Estab.bateria(paq) { bateria = "\(bt.porcentaje) %" + (bt.cargando ? " · cargando" : "") + " (probable)" }
            if let a0 = Estab.actitud(paq) {
                // Con la calibración del nivelador, desde el cero calibrado (así se ve si «Centrar» lo dejó a nivel).
                let cal = EstabilizadorServicio.shared.calibracion, a = Nivelador.corregida(a0, cal)
                actitud = Estab.textoActitud(a) + (cal != nil ? " · desde tu cero" : "") + (Estab.despierto(a) == false ? " · dormido" : "")
            }
            if Estab.esBotones(paq), paq.datos != ultimosBotones {
                if !ultimosBotones.isEmpty { anotar("Botones · " + Estab.cambios(ultimosBotones, paq.datos)) }
                ultimosBotones = paq.datos
            }
            guard filtro.nuevo(paq) else { continue }
            eventos.append(DiagAnillo.Evento(t: t, servicio: su, caracteristica: ch.uuid.uuidString, hex: Estab.hex(paq.crudo)))
            recortarEventos()
            anotar(Estab.describir(paq))
        }
        conteo = porComando.map { Conteo(id: $0.key, nombre: nombres[$0.key] ?? "", n: $0.value) }.sorted { $0.n > $1.n }
    }

    private func decidir() {
        let v = Estab.veredicto(servicios)
        veredicto = v; textoVeredicto = Estab.textoVeredicto(v)
        puedeGirar = v == .listo && escribir != nil
        anotar("Veredicto: " + textoVeredicto)
        // El Servicio del estabilizador lo buscará solo desde ahora (con esta pantalla cerrada).
        if puedeGirar, let p = elegido { EstabilizadorServicio.recordar(p.identifier) }
        fase = .listo
    }

    private func recortarEventos() {
        if eventos.count > Estab.maxEventos { eventos.removeFirst(eventos.count - Estab.maxEventos) }
    }

    private func anotar(_ s: String, hora: Bool = true) {
        lineas.insert(hora ? DiagAnillo.reloj.string(from: Date()) + " · " + s : s, at: 0)
        if lineas.count > 150 { lineas.removeLast(lineas.count - 150) }
    }
}

extension Notification.Name {
    /// Ajustes → Diagnóstico → «Explorador del estabilizador» (Puente: accion "estabilizador").
    static let abrirEstabilizador = Notification.Name("alma.estabilizador.explorador")
}

// MARK: - Pantalla (el estilo del Diagnóstico del anillo)

struct EstabilizadorVista: View {
    @StateObject private var d = Estabilizador()
    @ObservedObject private var servicio = EstabilizadorServicio.shared
    @Environment(\.dismiss) private var cerrar

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Etiqueta("Wearables · Avanzado")
                    Spacer()
                    Button { d.soltar(); cerrar() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                            .background(Circle().fill(Tinta.tinta.opacity(0.06)))
                    }.accessibilityLabel("Cerrar")
                }.padding(.top, 14)
                Text("Explorador del estabilizador").font(Tipo.serif(34))
                Text("Prueba si Alma puede mover tu DJI Osmo Mobile 3. Antes cierra la app Mimo: solo una app a la vez.")
                    .font(Tipo.sans(13)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true)
                switch d.fase {
                case .inicio, .buscando, .elegir: lista
                case .error(let m):
                    aviso(m)
                    BotonClaro("Buscar otra vez") { d.buscar() }
                default: conectado
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 30)
        }
        .foregroundStyle(Tinta.tinta).background(Tinta.papel.ignoresSafeArea())
        // El Servicio del estabilizador se hace a un lado mientras esta pantalla usa la conexión.
        .onAppear { servicio.pausar(); d.empezar() }
        .onDisappear { d.soltar(); servicio.seguir() }
    }

    @ViewBuilder private var lista: some View {
        Etiqueta(d.fase == .elegir ? "Toca el tuyo" : "Buscando…", punto: d.fase != .elegir).padding(.top, 10)
        if d.vistos.isEmpty && d.fase == .elegir {
            aviso("No apareció nada. Enciende el estabilizador, cierra Mimo y vuelve a buscar.")
        }
        ForEach(d.vistos) { v in
            Fila(v.nombre.isEmpty ? "Sin nombre" : v.nombre, DiagAnillo.senal(v.senal) + (v.osmo ? " · parece un Osmo" : "")) {
                Text("›").font(Tipo.sans(18)).foregroundStyle(Tinta.suave)
            }.boton { d.elegir(v) }
        }
        if d.fase == .elegir { BotonClaro("Buscar otra vez") { d.buscar() }.padding(.top, 6) }
    }

    private let dos = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    @ViewBuilder private var conectado: some View {
        Fila(d.nombre, estado) { Text("\(d.cuantos)").font(Tipo.serif(24, .medium)).accessibilityLabel("\(d.cuantos) paquetes") }
        if !d.bateria.isEmpty { Fila("Batería", nil) { Text(d.bateria).font(Tipo.sans(13.5, .medium)) } }
        if !d.actitud.isEmpty { Fila("Actitud (probable)", d.actitud) { EmptyView() } }
        if !d.textoVeredicto.isEmpty { aviso(d.textoVeredicto, fuerte: d.veredicto != .listo) }

        controles
        Etiqueta("Marcar").padding(.top, 8)
        Text("Haz el gesto (botón M, gatillo, joystick o con la mano) y márcalo justo después: se guardan 3 s antes y 3 s después.")
            .font(Tipo.sans(13.5)).fixedSize(horizontal: false, vertical: true)
        LazyVGrid(columns: dos, spacing: 8) {
            ForEach(Estab.gestos, id: \.self) { g in BotonClaro(g) { d.marcar(g) } }
        }

        if !d.conteo.isEmpty {
            Etiqueta("Lo que llega, por comando").padding(.top, 8)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(d.conteo) { c in Text(c.id + (c.nombre.isEmpty ? "" : " " + c.nombre) + " · \(c.n)") }
            }
            .font(.system(size: 12, design: .monospaced))
            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
            .background(RoundedRectangle(cornerRadius: 18).fill(.white))
        }

        Etiqueta("Registro en vivo").padding(.top, 8)
        VStack(alignment: .leading, spacing: 4) {
            if d.lineas.isEmpty { Text("Todavía nada.").foregroundStyle(Tinta.suave) }
            ForEach(Array(d.lineas.prefix(80).enumerated()), id: \.offset) { _, l in Text(l).fixedSize(horizontal: false, vertical: true) }
        }
        .font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(RoundedRectangle(cornerRadius: 18).fill(.white))
        BotonClaro(d.enviando ? "Mandando…" : "Mandar al Hub") { if !d.enviando { d.mandarAlHub() } }.padding(.top, 6)
        if !d.envio.isEmpty { Text(d.envio).font(Tipo.sans(12)).foregroundStyle(Tinta.suave).frame(maxWidth: .infinity) }
        BotonClaro("Elegir otro") { d.buscar() }
        servicioVista
    }

    /// Los botones de giro y los candidatos de la segunda vuelta (aparte para que el compilador no se tarde de más).
    @ViewBuilder private var controles: some View {
        Etiqueta("Girar").padding(.top, 8)
        Text("Pon el teléfono en el estabilizador. Toca un botón y mira si se mueve; después márcalo abajo.")
            .font(Tipo.sans(13.5)).fixedSize(horizontal: false, vertical: true)
        LazyVGrid(columns: dos, spacing: 8) {
            ForEach(Estab.Orden.giros, id: \.self) { o in BotonClaro(o.titulo, rojo: o == .parar) { d.mandar(o) } }
        }
        .disabled(!d.puedeGirar).opacity(d.puedeGirar ? 1 : 0.45)
        Text("«Centrar» ahora es el recentrado de DJI (04·4C 01 01), no el ángulo 0.")
            .font(Tipo.sans(12)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true)

        Etiqueta("Segunda vuelta").padding(.top, 8)
        Text("Comandos públicos que nadie probó en tu OM3. Toca uno, mira qué hace y márcalo abajo.")
            .font(Tipo.sans(13.5)).fixedSize(horizontal: false, vertical: true)
        LazyVGrid(columns: dos, spacing: 8) {
            ForEach(Estab.Orden.candidatos, id: \.self) { o in BotonClaro(o.titulo) { d.mandar(o) } }
        }
        .disabled(!d.puedeGirar).opacity(d.puedeGirar ? 1 : 0.45)
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Estab.Orden.candidatos, id: \.self) { o in Text(o.titulo + ": " + o.fuente) }
            Text("Sport: no hay comando público. Hazlo tú con el gatillo (×2 y mantener) y márcalo.")
        }
        .font(Tipo.sans(11.5)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true)

    }

    /// El Servicio del estabilizador (EstabilizadorServicio.swift): encenderlo o apagarlo y lo último que hizo.
    @ViewBuilder private var servicioVista: some View {
        Etiqueta("Servicio del estabilizador").padding(.top, 12)
        Toggle(isOn: Binding(get: { servicio.activo }, set: { servicio.ponerActivo($0) })) {
            Text("Con Alma abierta: reposo a los \(Int(Estab.Reposo.tras / 60)) min sin uso, Sport al moverse mucho y la pantalla gira con M ×2.")
                .font(Tipo.sans(13.5)).fixedSize(horizontal: false, vertical: true)
        }
        .tint(Tinta.peach)
        Text(EstabilizadorServicio.hayGuardado ? "En pausa mientras esta pantalla está abierta." : "Se activa al encontrar el canal de DJI.")
            .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
        if !servicio.notas.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(servicio.notas.prefix(12).enumerated()), id: \.offset) { _, n in Text(n).fixedSize(horizontal: false, vertical: true) }
            }
            .font(.system(size: 11, design: .monospaced))
            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
            .background(RoundedRectangle(cornerRadius: 18).fill(.white))
        }
    }

    private var estado: String {
        switch d.fase {
        case .conectando: return "Conectando…"
        case .leyendo: return "Leyendo sus servicios…"
        case .listo: return "Conectado · paquetes que mandó solo"
        case .desconectado: return "Se desconectó"
        default: return ""
        }
    }

    private func aviso(_ t: String, fuerte: Bool = false) -> some View {
        Text(t).font(Tipo.sans(13.5, fuerte ? .semibold : .regular))
            .foregroundStyle(fuerte ? Color(hex: 0xB5624E) : Tinta.tinta)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .background(RoundedRectangle(cornerRadius: 18).fill(.white))
    }
}
