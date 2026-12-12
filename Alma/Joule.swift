import CoreBluetooth
import Foundation
import Security

/// El sous vide Joule original de ChefSteps (CS10001, blanco con tapa de acero) conectado directo a la app, sin la app ni la
/// nube de Breville. La lógica pura (los bytes de cada mensaje, leer lo que manda, qué paso se muestra) está en
/// JouleReglas.swift, portada de joule-ble (Apache-2.0, ver su encabezado). Aquí va lo de Bluetooth, en el orden de su
/// client.py para el perfil ChefSteps:
///   1. Conectar, suscribirse a los avisos (4325) y esperar 0,5 s a que el radio se asiente.
///   2. Leer lo pendiente (4323). Si hay llave guardada, mandarla (SubmitKey).
///   3. Preguntar «¿quién eres?» (Identify) a cada destinatario candidato hasta que uno conteste.
///   4. Pedir el feed de la cocina (describeFeed + beginLiveFeed): la temperatura del agua y el paso, en vivo.
///   5. Un KeepAlive cada 3 s, o el Joule corta.
/// Con el Joule real (firmware 123, 12-dic-2026) contestaba «¿quién eres?» y luego nada, y cortaba a los ~30 s. Por eso,
/// sin adivinar una sola causa: (H1) si en 4 s el feed no da datos, se pide a otro destinatario (anuncio → "0" → vacío →
/// remitente de la identificación) y se queda el primero que dé datos, también para el KeepAlive; (H2) tras cada aviso se
/// lee 4323 hasta que venga vacío o repetido, y tras cada orden se sondea 3 s; (H3) Iniciar espera hasta 6 s un dato del
/// feed. El registro dice las lecturas vacías, los KeepAlive (cada 5), las respuestas del canal por su nombre, el motivo
/// de la desconexión y una línea final de diagnóstico.
/// Cada aviso de 4325 = hay un mensaje (o varios) para leer en 4323. Se escribe el mensaje entero con respuesta (iOS parte solo lo
/// largo). Emparejar: el ChefSteps original no lo necesita (PROTOCOL.md); si nunca se emparejó, se intenta una vez la
/// llave (StartKeyExchange, 30 s): si el Joule la da, se guarda en el Llavero (nunca en UserDefaults ni en el registro).
/// Todo lo que entra y sale queda en el registro crudo (sin la llave ni el número de serie): la página lo copia para
/// diagnosticar con el aparato real. La página es hub.spacioam.com/alma/cocina.html, por Puente.swift → accion "joule".
final class Joule: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let shared = Joule()
    static var hayGuardado: Bool { UserDefaults.standard.string(forKey: "joule_uuid") != nil }

    static let servicio = CBUUID(string: JouleReglas.servicio)
    static let escribir = CBUUID(string: JouleReglas.escribir)
    static let leer = CBUUID(string: JouleReglas.leer)
    static let avisa = CBUUID(string: JouleReglas.avisa)

    /// Quien escucha (la página de cocina): cada evento como diccionario listo para JSON.
    var alEvento: (([String: Any]) -> Void)?

    private typealias R = JouleReglas
    private let claveGuardado = "joule_uuid"
    private let claveNombre = "joule_nombre"
    private var central: CBCentralManager!
    private var joule: CBPeripheral?
    private var canalEscribir: CBCharacteristic?
    private var canalLeer: CBCharacteristic?
    private var canalAvisa: CBCharacteristic?
    private var buscando = false
    private var listo = false
    private var quiereEmparejar = false
    private var destino: [UInt8] = JouleReglas.destinoFijo
    private var destinoAnuncio: [UInt8]?
    private var identidad: JouleReglas.Identidad?

    // Lo que dice el feed
    private var feed: UInt32 = 0
    private var secuencia: UInt32 = 0
    private var agua: Double?
    private var pasoJoule: JouleReglas.Paso = .reposo
    private var restante: Int?
    private var conError = false
    // Lo que pidió Juan
    private var objetivo: Double = 56
    private var tiempoPendiente = 0
    /// Lo que Juan pidió al tocar Iniciar: pasa a pendiente cuando el Joule acepta (parar antes lo borraría).
    private var tiempoPedido = 0
    private var temporizadorEmpezo = false

    // Para elegir destinatario y diagnosticar (H1, H2, H3)
    private var identificado = false
    private var remitenteIdentidad: [UInt8]?
    private var destinoIdentidad: [UInt8] = JouleReglas.destinoFijo
    private var listaFeed: [[UInt8]] = []
    private var probadosFeed: [[UInt8]] = []
    private var destinoConDatos: [UInt8]?
    private var datosFeed = false
    private var vueltaFeed = 0
    private var vueltaSondeo = 0
    private var vistos: Set<Int> = []
    private var avisos = 0
    private var lecturasVacias = 0
    private var cuentaKeepAlive = 0
    private var conectadoEn: Date?
    private var ultimaEntrada: Date?
    /// El último mensaje procesado de 4323 y si llegó un aviso después (si no, una lectura igual es la misma de antes).
    private var ultimoLeido: [UInt8]?
    private var huboAviso = false
    /// Lecturas seguidas de la tanda en curso tras un aviso (0 = no hay tanda) y la lectura anterior de esa tanda.
    private var leyendo = 0
    private var anteriorTanda: [UInt8]?

    private var keepAlive: Timer?
    private var esperas: [Int: (id: Int, fin: (JouleReglas.Lectura?) -> Void)] = [:]
    private var siguienteEspera = 0
    private var registro: [[String: Any]] = []

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Lo que pide la página

    private var paso: JouleReglas.Paso { R.pasoVisible(pasoJoule, tiempoPendiente: tiempoPendiente > 0, temporizadorEmpezo: temporizadorEmpezo) }

    var estado: [String: Any] {
        var e: [String: Any] = [
            "bluetooth": central.state == .poweredOn, "permiso": CBManager.authorization != .denied && CBManager.authorization != .restricted,
            "conectado": joule?.state == .connected, "listo": listo, "buscando": buscando,
            "nombre": nombreVisible,
            "guardado": Joule.hayGuardado, "emparejado": Llave.hay,
            "paso": paso.rawValue, "pasoTexto": paso.texto, "activo": paso.activo, "error": conError,
            "objetivo": objetivo, "minutos": (tiempoPendiente > 0 ? tiempoPendiente : tiempoPedido) / 60, "temporizador": temporizadorEmpezo
        ]
        if let a = agua { e["agua"] = a }
        if let r = restante, temporizadorEmpezo || r > 0 { e["restante"] = r; e["restanteTexto"] = R.tiempo(segundos: r) }
        if let id = identidad { e["firmware"] = id.firmware }
        return e
    }

    private var nombreVisible: String {
        if let n = identidad?.nombre, !n.isEmpty { return n }
        return joule?.name ?? UserDefaults.standard.string(forKey: claveNombre) ?? ""
    }

    func pedirEstado() { emitirEstado() }

    /// Emparejar: se reconecta al guardado o busca el Joule cercano y se conecta al primero que aparece.
    func emparejar() {
        quiereEmparejar = !Llave.hay
        guard central.state == .poweredOn else { emitirEstado(); return }
        if let p = joule, p.state == .connected { if listo { intentarLlave() }; emitirEstado(); return }
        if reconectarGuardado() { return }
        buscando = true
        // Si el iPhone ya lo tiene conectado (otra app), no se anuncia: se pide la lista de los conectados.
        if let p = central.retrieveConnectedPeripherals(withServices: [Joule.servicio]).first { conectar(p); return }
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        emitir(["tipo": "buscando"])
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            guard let self, self.buscando else { return }
            self.central.stopScan(); self.buscando = false; self.emitir(["tipo": "busqueda_fin"])
        }
    }

    func olvidar() {
        pararKeepAlive()
        if let p = joule { central.cancelPeripheralConnection(p) }
        joule = nil; canalEscribir = nil; canalLeer = nil; canalAvisa = nil; listo = false
        UserDefaults.standard.removeObject(forKey: claveGuardado); UserDefaults.standard.removeObject(forKey: claveNombre)
        Llave.borrar()
        emitirEstado()
    }

    /// Iniciar con temperatura y tiempo. Como el Joule original: calienta con la temperatura (MANUAL, sin tiempo) y el
    /// tiempo empieza a correr cuando Juan dice que la comida entró (`comida`).
    func iniciar(tempC: Double, minutos: Int) {
        guard listo else { fallo("iniciar", "Conecta el Joule primero."); return }
        objetivo = R.acotarTemp(tempC)
        tiempoPedido = R.acotarMinutos(minutos) * 60
        // Antes de iniciar (client.py): si ya está cocinando, se para; si tiene un error, se borra.
        let seguir: () -> Void = { [weak self] in self?.esperarFeed { self?.mandarInicio(reintento: true) } }
        if pasoJoule.activo { pararJoule { _ in seguir() } }
        else if pasoJoule == .error || conError { ordenar(R.borrarError(manija: R.manijaAlAzar()), espera: R.Campo.borrarErrorR) { _ in seguir() } }
        else { seguir() }
        emitirEstado()
    }

    /// Cambiar la temperatura: si está calentando o cocinando, se manda ya; si no, queda para Iniciar.
    func temperatura(_ t: Double) {
        objetivo = R.acotarTemp(t)
        guard listo, pasoJoule.activo else { emitirEstado(); return }
        ordenar(R.cambiarTemperatura(tempC: objetivo, manija: R.manijaAlAzar()), espera: R.Campo.cambiarR) { [weak self] l in
            self?.resultado("temperatura", l?.respuestas[R.Campo.cambiarR], bien: "Temperatura cambiada.")
        }
        emitirEstado()
    }

    /// El tiempo, mientras todavía no corre.
    func tiempo(minutos: Int) {
        if !temporizadorEmpezo {
            tiempoPedido = R.acotarMinutos(minutos) * 60
            if pasoJoule.activo { tiempoPendiente = tiempoPedido }
        }
        emitirEstado()
    }

    /// La comida entró: con tiempo, UpdateProgram con el tiempo (el temporizador empieza); sin tiempo, DropFood.
    func comida() {
        guard listo else { fallo("comida", "Conecta el Joule primero."); return }
        if tiempoPendiente > 0 {
            let s = tiempoPendiente
            ordenar(R.ponerTiempo(segundos: UInt32(s), tempC: objetivo, manija: R.manijaAlAzar()), espera: R.Campo.cambiarR) { [weak self] l in
                guard let self else { return }
                if let r = l?.respuestas[R.Campo.cambiarR], r == R.resultadoBien {
                    self.tiempoPendiente = 0; self.temporizadorEmpezo = true; self.restante = s; self.pasoJoule = .cocinando
                }
                self.resultado("comida", l?.respuestas[R.Campo.cambiarR], bien: "El tiempo empezó a correr.")
            }
        } else {
            ordenar(R.soltarComida(manija: R.manijaAlAzar()), espera: R.Campo.soltarComidaR) { [weak self] l in
                self?.resultado("comida", l?.respuestas[R.Campo.soltarComidaR], bien: "Listo: cocinando.")
            }
        }
    }

    func parar() {
        guard listo else { fallo("parar", "Conecta el Joule primero."); return }
        pararJoule { [weak self] r in self?.resultado("parar", r, bien: "Joule parado.") }
    }

    /// Lo que entró y salió desde la última vez (sin la llave ni el número de serie), con el diagnóstico de ahora al final.
    func tomarRegistro() -> [[String: Any]] {
        guard conectadoEn != nil else { return registro }
        let ahora: [String: Any] = ["t": Date().timeIntervalSince1970, "que": "diagnóstico", "texto": R.diagnostico(diagnostico)]
        return registro + [ahora]
    }

    private var diagnostico: JouleReglas.Diagnostico {
        R.Diagnostico(identificado: identificado, probados: probadosFeed,
                      quedan: listaFeed.filter { !probadosFeed.contains($0) }.count,
                      conDatos: destinoConDatos, datos: datosFeed, vistos: vistos, avisos: avisos, lecturasVacias: lecturasVacias)
    }

    // MARK: - Órdenes

    private func mandarInicio(reintento: Bool) {
        ordenar(R.iniciar(tempC: objetivo, feed: feed, secuencia: secuencia, manija: R.manijaAlAzar()), espera: R.Campo.iniciarR) { [weak self] l in
            guard let self else { return }
            let r = l?.respuestas[R.Campo.iniciarR]
            if r == R.estadoInvalido, reintento {
                // Estado inválido: se para y se intenta una vez más (client.py).
                self.pararJoule { _ in self.mandarInicio(reintento: false) }
                return
            }
            if r == R.resultadoBien {
                self.tiempoPendiente = self.tiempoPedido; self.temporizadorEmpezo = false
                if self.pasoJoule != .esperandoComida, self.pasoJoule != .cocinando { self.pasoJoule = .precalentando }
            }
            self.resultado("iniciar", r, bien: "Calentando el agua a \(R.grados(self.objetivo)) °C.")
        }
    }

    /// Parar: 0 (bien) u 8 (ya estaba parado) cuentan como parado y `fin` recibe 0; otro código, ese código; nil si no respondió.
    private func pararJoule(_ fin: @escaping (Int?) -> Void) {
        ordenar(R.parar(feed: feed, secuencia: secuencia, manija: R.manijaAlAzar()), espera: R.Campo.pararR) { [weak self] l in
            guard let self else { return }
            let r = l?.respuestas[R.Campo.pararR]
            if r == R.resultadoBien || r == R.estadoInvalido {
                self.tiempoPendiente = 0; self.temporizadorEmpezo = false; self.pasoJoule = .reposo; self.restante = nil
                fin(R.resultadoBien)
            } else { fin(r) }
        }
    }

    /// H3: antes de iniciar, el feed tiene que haber dado al menos un dato (feedId y secuencia reales): se vuelve a pedir y
    /// se espera hasta 6 s. Si no llega, se manda igual y queda anotado «sin datos del feed».
    private func esperarFeed(_ seguir: @escaping () -> Void) {
        if datosFeed { seguir(); return }
        mandar(R.describirFeed(destino: destino)); mandar(R.empezarFeed(destino: destino))
        esperarDatos(hasta: Date().addingTimeInterval(R.esperaFeedParaIniciar), seguir)
    }

    private func esperarDatos(hasta fin: Date, _ seguir: @escaping () -> Void) {
        if datosFeed { seguir(); return }
        guard Date() < fin, joule?.state == .connected else {
            anotar("aviso", "iniciar sin datos del feed: va sin feedId ni secuencia reales")
            seguir(); return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.esperarDatos(hasta: fin, seguir) }
    }

    private func ordenar(_ bytes: [UInt8], espera campo: Int, segundos: TimeInterval = JouleReglas.esperaOrden, _ fin: @escaping (JouleReglas.Lectura?) -> Void) {
        esperar(campo, segundos: segundos, fin)
        mandar(bytes)
    }

    private func resultado(_ que: String, _ r: Int?, bien: String) {
        if r == R.resultadoBien { emitir(["tipo": "orden", "que": que, "ok": true, "mensaje": bien]) }
        else if let r { fallo(que, "El Joule dijo que no (código \(r)).") }
        else { fallo(que, "El Joule no respondió. Revisa que esté enchufado y cerca, y vuelve a intentar.") }
        emitirEstado()
    }

    private func fallo(_ que: String, _ mensaje: String) { emitir(["tipo": "orden", "que": que, "ok": false, "mensaje": mensaje]) }

    // MARK: - Respuestas

    /// Espera la respuesta `campo`. Si no llega a tiempo, se lee 4323 una vez más (por si el aviso se perdió) y si sigue
    /// sin llegar, `fin(nil)`.
    private func esperar(_ campo: Int, segundos: TimeInterval, _ fin: @escaping (JouleReglas.Lectura?) -> Void) {
        if let vieja = esperas.removeValue(forKey: campo) { vieja.fin(nil) }
        siguienteEspera += 1
        let id = siguienteEspera
        esperas[campo] = (id, fin)
        DispatchQueue.main.asyncAfter(deadline: .now() + segundos) { [weak self] in
            guard let self, self.esperas[campo]?.id == id else { return }
            self.leerCanal()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self, let e = self.esperas[campo], e.id == id else { return }
                self.esperas.removeValue(forKey: campo); e.fin(nil)
            }
        }
    }

    private func resolver(_ campo: Int, _ l: JouleReglas.Lectura) {
        guard let e = esperas.removeValue(forKey: campo) else { return }
        e.fin(l)
    }

    /// Como client.py: el Joule original a veces no manda la respuesta y solo cambia de paso en el feed.
    private func resolverPorFeed(_ campo: Int) {
        var l = JouleReglas.Lectura(); l.respuestas[campo] = R.resultadoBien
        resolver(campo, l)
    }

    private func procesar(_ l: JouleReglas.Lectura) {
        vistos.formUnion(l.campos.filter { ![R.Campo.manija, R.Campo.fin, R.Campo.remitente, R.Campo.destino].contains($0) })
        // El remitente pasa a ser el destinatario solo antes de probar el feed; después manda el que dio datos (H1).
        if let r = l.remitente, !r.isEmpty, listaFeed.isEmpty { destino = r }
        if l.punto != nil || l.respuestas[R.Campo.empezarFeedR] != nil || l.respuestas[R.Campo.describirFeedR] != nil {
            feedContesto(l.punto != nil ? "datos del feed" : "respuesta al feed")
        }
        if l.punto != nil { datosFeed = true }
        if let id = l.identidad {
            identidad = id
            if !id.nombre.isEmpty { UserDefaults.standard.set(String(id.nombre.prefix(40)), forKey: claveNombre) }
            emitir(["tipo": "identidad", "nombre": id.nombre, "firmware": id.firmware, "hardware": id.hardware])
        }
        if let p = l.punto { actualizar(p) }
        for (campo, _) in l.respuestas { resolver(campo, l) }
    }

    private func actualizar(_ p: JouleReglas.Punto) {
        if let f = p.feed { feed = f }
        if let s = p.secuencia { secuencia = s }
        if let a = p.aguaC { agua = a }
        if let r = p.restante {
            restante = r
            if r > 0 { temporizadorEmpezo = true; tiempoPendiente = 0 }
        }
        if let n = p.paso { pasoJoule = R.paso(n) }
        if let e = p.error { conError = e != 0 }
        if esperas[R.Campo.iniciarR] != nil, paso.activo { resolverPorFeed(R.Campo.iniciarR) }
        if esperas[R.Campo.pararR] != nil, !paso.activo { resolverPorFeed(R.Campo.pararR) }
        if esperas[R.Campo.soltarComidaR] != nil, paso == .cocinando { resolverPorFeed(R.Campo.soltarComidaR) }
        if esperas[R.Campo.cambiarR] != nil, (p.restante ?? 0) > 0 { resolverPorFeed(R.Campo.cambiarR) }
        var e = estado; e["tipo"] = "vivo"; emitir(e)
    }

    // MARK: - Al conectar (client.py, _setup_services)

    private func preparar() {
        leerCanal()
        let seguir: () -> Void = { [weak self] in self?.identificar(R.candidatos(delAnuncio: self?.destinoAnuncio)) }
        if let k = Llave.leer() {
            mandarSinRegistro(R.mandarLlave(k, destino: destino))
            esperar(R.Campo.mandarLlaveR, segundos: 5) { _ in seguir() }
        } else { seguir() }
    }

    /// «¿Quién eres?» a cada candidato, 2,5 s cada uno; el que contesta queda de destinatario. Luego el feed y el KeepAlive.
    private func identificar(_ quedan: [[UInt8]]) {
        guard joule?.state == .connected else { return }   // se desconectó a medio camino: empieza de nuevo al reconectar
        guard let c = quedan.first else {
            anotar("identificación", "ningún destinatario contestó a «¿quién eres?»")
            arrancar(); return
        }
        esperar(R.Campo.identificarR, segundos: R.esperaIdentificar) { [weak self] l in
            guard let self else { return }
            if let l {
                self.identificado = true
                let r = l.remitente
                self.remitenteIdentidad = (r?.isEmpty == false) ? r : nil
                self.destinoIdentidad = self.remitenteIdentidad ?? c
                self.destino = self.destinoIdentidad
                self.anotar("identificación", "contestó al destinatario \(R.nombreDestino(c)); remitente de la respuesta: "
                            + (r.map { $0.isEmpty ? "vacío" : R.hex($0) } ?? "ninguno"))
                self.arrancar()
            } else { self.identificar(Array(quedan.dropFirst())) }
        }
        mandar(R.identificar(destino: c))
    }

    private func arrancar() {
        guard joule?.state == .connected else { return }
        listaFeed = R.candidatosFeed(delAnuncio: destinoAnuncio, remitenteIdentidad: remitenteIdentidad)
        probadosFeed = []
        probarFeed()
        pararKeepAlive()
        keepAlive = Timer.scheduledTimer(withTimeInterval: R.cadaKeepAlive, repeats: true) { [weak self] _ in
            guard let self, self.joule?.state == .connected else { return }
            self.cuentaKeepAlive += 1
            self.mandar(R.keepAlive(destino: self.destino), anotar: false)
            if R.anotarKeepAlive(self.cuentaKeepAlive) {
                self.anotar("keepalive", "\(self.cuentaKeepAlive) enviados (destinatario \(R.nombreDestino(self.destino)))")
            }
        }
        listo = true
        emitir(["tipo": "listo", "nombre": joule?.name ?? ""])
        emitirEstado()
        if quiereEmparejar { intentarLlave() }
    }

    /// H1: pide el feed (describeFeed + beginLiveFeed) al siguiente destinatario candidato; si en 4 s no llega ningún dato
    /// ni respuesta al feed, prueba el siguiente. El primero que contesta se queda (también para el KeepAlive).
    private func probarFeed() {
        guard joule?.state == .connected, destinoConDatos == nil else { return }
        guard let c = R.siguienteCandidato(listaFeed, probados: probadosFeed) else {
            destino = destinoIdentidad
            anotar("diagnóstico", R.diagnostico(diagnostico))
            emitir(["tipo": "error", "mensaje": "El Joule se conectó pero no manda la temperatura. Toca «Copiar el registro» y pásamelo."])
            return
        }
        probadosFeed.append(c)
        destino = c
        anotar("feed", "lo pido al destinatario \(R.nombreDestino(c)) (\(probadosFeed.count) de \(listaFeed.count))")
        mandar(R.describirFeed(destino: c))
        mandar(R.empezarFeed(destino: c))
        vueltaFeed += 1
        let v = vueltaFeed
        DispatchQueue.main.asyncAfter(deadline: .now() + R.esperaDatosFeed) { [weak self] in
            guard let self, self.vueltaFeed == v, self.destinoConDatos == nil else { return }
            self.probarFeed()
        }
    }

    private func feedContesto(_ como: String) {
        guard destinoConDatos == nil, !listaFeed.isEmpty else { return }
        let c = probadosFeed.last ?? destino
        destinoConDatos = c
        destino = c
        vueltaFeed += 1   // ya no se prueba el siguiente
        anotar("feed", "\(como) con el destinatario \(R.nombreDestino(c)): me quedo con ese")
    }

    private func reiniciarDiagnostico() {
        identificado = false; remitenteIdentidad = nil; destinoIdentidad = R.destinoFijo
        listaFeed = []; probadosFeed = []; destinoConDatos = nil; datosFeed = false
        vistos = []; avisos = 0; lecturasVacias = 0; cuentaKeepAlive = 0
        conectadoEn = Date(); ultimaEntrada = nil; ultimoLeido = nil; huboAviso = false; leyendo = 0; anteriorTanda = nil
        vueltaFeed += 1; vueltaSondeo += 1
    }

    /// La llave (StartKeyExchange): el Joule original no la pide; se intenta una vez si nunca se emparejó. Si el Joule
    /// la da, va al Llavero y se manda de vuelta (SubmitKey), como pair_or_authenticate de joule-ble.
    private func intentarLlave() {
        quiereEmparejar = false
        guard !Llave.hay else { emitir(["tipo": "emparejado", "llave": true]); return }
        emitir(["tipo": "emparejando"])
        esperar(R.Campo.empezarLlaveR, segundos: R.esperaEmparejar) { [weak self] l in
            guard let self else { return }
            if let k = l?.llave, !k.isEmpty, l?.respuestas[R.Campo.empezarLlaveR] == R.resultadoBien {
                Llave.guardar(k)
                self.mandarSinRegistro(R.mandarLlave(k, destino: self.destino))
                self.emitir(["tipo": "emparejado", "llave": true])
            } else {
                self.emitir(["tipo": "emparejado", "llave": false])
            }
            self.emitirEstado()
        }
        mandar(R.empezarLlave(destino: destino))
    }

    // MARK: - Bluetooth

    @discardableResult
    private func reconectarGuardado() -> Bool {
        guard let s = UserDefaults.standard.string(forKey: claveGuardado), let u = UUID(uuidString: s),
              let p = central.retrievePeripherals(withIdentifiers: [u]).first else { return false }
        conectar(p); return true
    }

    private func conectar(_ p: CBPeripheral) {
        central.stopScan(); buscando = false
        joule = p; p.delegate = self
        central.connect(p, options: nil)
        emitir(["tipo": "conectando", "nombre": p.name ?? ""])
    }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        emitirEstado()
        if c.state == .poweredOn, joule == nil, Joule.hayGuardado { reconectarGuardado() }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        let nombre = p.name ?? (ad[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        let servicios = ((ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []).map { $0.uuidString }
        let fab = (ad[CBAdvertisementDataManufacturerDataKey] as? Data).map { [UInt8]($0) }
        guard buscando, R.pareceJoule(nombre: nombre, servicios: servicios, fabricante: fab) else { return }
        destinoAnuncio = R.destinoDelAnuncio(fab)
        anotar("anuncio", "\(nombre) · señal \(rssi.intValue)")
        emitir(["tipo": "encontrado", "nombre": nombre.isEmpty ? "Joule" : nombre])
        conectar(p)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        reiniciarDiagnostico()
        UserDefaults.standard.set(p.identifier.uuidString, forKey: claveGuardado)
        if let n = p.name, !n.isEmpty { UserDefaults.standard.set(n, forKey: claveNombre) }
        p.discoverServices([Joule.servicio])
        emitir(["tipo": "conectado", "nombre": p.name ?? ""])
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        anotar("error", error?.localizedDescription ?? "No se pudo conectar")
        emitir(["tipo": "error", "mensaje": "No se pudo conectar con el Joule. Revisa que esté enchufado y cerca."])
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        pararKeepAlive()
        listo = false; canalEscribir = nil; canalLeer = nil; canalAvisa = nil; feed = 0; secuencia = 0
        let pendientes = esperas; esperas = [:]
        pendientes.values.forEach { $0.fin(nil) }
        let ahora = Date()
        anotar("desconectado", R.motivoDesconexion(error: error?.localizedDescription, codigo: error.map { ($0 as NSError).code },
                                                   segundos: conectadoEn.map { ahora.timeIntervalSince($0) } ?? 0,
                                                   desdeUltimaEntrada: ultimaEntrada.map { ahora.timeIntervalSince($0) },
                                                   conDatos: datosFeed))
        if conectadoEn != nil { anotar("diagnóstico", R.diagnostico(diagnostico)) }
        leyendo = 0; vueltaFeed += 1; vueltaSondeo += 1
        emitir(["tipo": "desconectado"])
        emitirEstado()
        // Se queda esperando: cuando el Joule vuelva a estar cerca, se reconecta solo. El Joule sigue cocinando sin el iPhone.
        if UserDefaults.standard.string(forKey: claveGuardado) == p.identifier.uuidString { central.connect(p, options: nil) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == Joule.servicio }) else {
            anotar("error", "Sin el servicio de ChefSteps (700b4321)")
            emitir(["tipo": "error", "mensaje": "Ese aparato no parece un Joule original de ChefSteps."])
            return
        }
        p.discoverCharacteristics([Joule.escribir, Joule.leer, Joule.avisa], for: s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] {
            switch ch.uuid {
            case Joule.escribir: canalEscribir = ch
            case Joule.leer: canalLeer = ch
            case Joule.avisa: canalAvisa = ch
            default: break
            }
        }
        guard canalEscribir != nil, canalLeer != nil, let av = canalAvisa else {
            anotar("error", "Faltan canales: escribir \(canalEscribir != nil) · leer \(canalLeer != nil) · avisa \(canalAvisa != nil)")
            emitir(["tipo": "error", "mensaje": "El Joule no mostró sus canales. Apágalo y préndelo, y vuelve a intentar."])
            return
        }
        p.setNotifyValue(true, for: av)
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
        guard ch.uuid == Joule.avisa else { return }
        if let error { anotar("error", "Avisos: " + error.localizedDescription) }
        DispatchQueue.main.asyncAfter(deadline: .now() + R.esperaRadio) { [weak self] in self?.preparar() }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        if ch.uuid == Joule.avisa {
            guard let v = ch.value, !v.isEmpty else { return }
            let b = [UInt8](v)
            avisos += 1
            anotar("aviso", R.hex(b))
            // A veces el aviso trae el mensaje entero (client.py lo intenta si tiene más de 2 bytes); siempre se lee 4323.
            if b.count > 2, let l = R.lectura(b), !l.campos.isEmpty, l.punto != nil || !l.respuestas.isEmpty { procesar(l) }
            leerTanda()
            return
        }
        guard ch.uuid == Joule.leer else { return }
        if let error { anotar("error", "Al leer 4323: " + error.localizedDescription); leyendo = 0; return }
        let b = [UInt8](ch.value ?? Data())
        if b.isEmpty {
            lecturasVacias += 1
            anotar("lee", "vacío")
        } else if !R.esNuevo(b, ultimo: ultimoLeido, huboAviso: huboAviso) {
            anotar("lee", "repetido")
        } else {
            huboAviso = false; ultimoLeido = b; ultimaEntrada = Date()
            let l = R.lectura(b)
            anotar("entra", R.paraRegistro(b) + " · " + (l.map(R.resumen) ?? "no se pudo leer como mensaje"))
            if let l { procesar(l) }
        }
        // H2: tras un aviso puede haber varios mensajes en cola: se sigue leyendo mientras traiga algo nuevo.
        guard leyendo > 0 else { return }
        if R.seguirLeyendo(b, anterior: anteriorTanda, seguidas: leyendo) {
            anteriorTanda = b; leyendo += 1; leerCanal()
        } else {
            if leyendo >= R.maxLecturasSeguidas, !b.isEmpty, b != anteriorTanda { anotar("lee", "tope de \(R.maxLecturasSeguidas) lecturas seguidas") }
            leyendo = 0; anteriorTanda = nil
        }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
        if let error { anotar("error", "Al escribir: " + error.localizedDescription) }
    }

    // MARK: - Escribir y leer

    private func leerCanal() {
        guard let p = joule, p.state == .connected, let ch = canalLeer else { leyendo = 0; return }
        p.readValue(for: ch)
    }

    /// H2: tras un aviso, leer 4323 hasta que venga vacío o repetido (máx. 8 seguidas). Si ya hay una tanda, esa sigue.
    private func leerTanda() {
        huboAviso = true
        guard leyendo == 0 else { return }
        leyendo = 1; anteriorTanda = nil
        leerCanal()
    }

    /// H2: tras cada orden, sondear 4323 cada 0,5 s durante 3 s, por si el aviso no llega. Una orden nueva reinicia el sondeo.
    private func sondear() {
        vueltaSondeo += 1
        let v = vueltaSondeo
        let veces = Int((R.sondeoDura / R.sondeoCada).rounded())
        for i in 1...veces {
            DispatchQueue.main.asyncAfter(deadline: .now() + R.sondeoCada * Double(i)) { [weak self] in
                guard let self, self.vueltaSondeo == v, self.leyendo == 0 else { return }
                self.leerCanal()
            }
        }
    }

    private func mandar(_ bytes: [UInt8], anotar anota: Bool = true) {
        guard let p = joule, p.state == .connected, let ch = canalEscribir else { emitir(["tipo": "sin_conexion"]); return }
        let tipo: CBCharacteristicWriteType = ch.properties.contains(.write) ? .withResponse : .withoutResponse
        if tipo == .withoutResponse, bytes.count > p.maximumWriteValueLength(for: .withoutResponse) {
            anotar("error", "Mensaje de \(bytes.count) bytes, más largo que lo que acepta sin respuesta")
        }
        if anota { anotar("sale", R.paraRegistro(bytes)) }
        p.writeValue(Data(bytes), for: ch, type: tipo)
        if anota { sondear() }
    }

    /// La llave nunca va al registro (paraRegistro la oculta igual; esto es por si acaso).
    private func mandarSinRegistro(_ bytes: [UInt8]) {
        anotar("sale", "(mensaje con la llave: oculto)")
        mandar(bytes, anotar: false)
        sondear()
    }

    private func pararKeepAlive() { keepAlive?.invalidate(); keepAlive = nil }

    private func anotar(_ que: String, _ texto: String) {
        // Las lecturas iguales seguidas se juntan en una línea («vacío ×6»): el sondeo no llena el registro.
        if que == "lee", let u = registro.last, (u["que"] as? String) == que, let tu = u["texto"] as? String, let junto = R.juntarRepetido(tu, texto) {
            registro[registro.count - 1]["texto"] = junto
            registro[registro.count - 1]["t"] = Date().timeIntervalSince1970
            return
        }
        registro.append(["t": Date().timeIntervalSince1970, "que": que, "texto": texto])
        if registro.count > 400 { registro.removeFirst(registro.count - 400) }
    }

    private func emitir(_ e: [String: Any]) { alEvento?(e) }
    private func emitirEstado() { var e = estado; e["tipo"] = "estado"; emitir(e) }

    // MARK: - La llave en el Llavero (solo este iPhone)

    private enum Llave {
        private static let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.spacioam.alma.joule",
            kSecAttrAccount as String: "llave"
        ]
        static var hay: Bool { leer() != nil }
        static func leer() -> [UInt8]? {
            var q = base; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
            var r: CFTypeRef?
            guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data, !d.isEmpty else { return nil }
            return [UInt8](d)
        }
        static func guardar(_ k: [UInt8]) {
            borrar()
            var q = base
            q[kSecValueData as String] = Data(k)
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(q as CFDictionary, nil)
        }
        static func borrar() { SecItemDelete(base as CFDictionary) }
    }
}
