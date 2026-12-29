import CoreBluetooth
import Foundation
import Security
import UIKit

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
/// La cocción en curso (Juan, 12-dic-2026) vive en CoccionJoule.swift: aquí solo se le cuenta lo que pasa (Iniciar aceptado,
/// la comida entró, cada dato del feed, la conexión, Parar). Para que siga hablando con el Joule con la app en segundo plano:
/// el modo de fondo bluetooth-central (project.yml) y la restauración de CoreBluetooth (JouleReglas.restaurar; si iOS cierra
/// la app, la vuelve a abrir con el Joule y AlmaDelegado lo retoma). El registro va al Hub con «Mandar el registro a Claude»
/// y solo al cortarse una conexión con error (mandarRegistro, action jouleRegistro; sin la llave, el número de serie ni el
/// nombre del Joule); Claude lo lee con el robot (joule_registro_ver).
/// Un Joule, dos aparatos (Juan, 12-dic-2026: el Joule acepta una sola conexión): el aparato conectado es el dueño y late al
/// Hub (jouleLatido) con el estado; el otro no intenta conectar mientras ese latido tenga menos de 20 s, muestra el estado
/// del Hub («Conectado por el iPhone») y manda lo que se toca como orden (jouleOrden) que el dueño ejecuta y responde. Si
/// el dueño deja de latir 20 s, el otro lo releva; «Soltar el Joule» desconecta a propósito. Las reglas (quién es dueño,
/// cuándo relevar, cuándo caduca una orden) están en JouleReglas.swift; aquí, la red («Un Joule, dos aparatos», abajo).
/// El paro forzado (Juan, 29-dic-2026: «ya lo apagué, pero Alma se quedó trabada todavía en cocinando… un force stop… Eso es
/// algo que el usuario va a decidir»): si «Parar» no llega al Joule (sin conexión, no contesta, o el otro aparato no responde
/// en 10 s) y hay una cocción en curso, la página pregunta («cierre_pregunta»); nunca se cierra sola. «Cerrar de todos modos»
/// (cerrarForzado) acaba la cocción aquí, le avisa al Hub (jouleCierre: el otro aparato también la cierra) y deja un paro
/// pendiente: si el Joule vuelve y sigue calentando, se le manda el «parar» de verdad y se dice (revisarParo). Las reglas
/// (cuándo se pregunta, cuándo vence o se cancela el paro pendiente) están en JouleReglas.swift («El paro forzado»).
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
    /// La receta con la que se tocó Iniciar ("" = cocción libre): va a la cocción en curso cuando el Joule acepta.
    private var recetaPedida = ""
    /// El último registro que salió solo al Hub por un corte con error (como mucho uno cada 10 min).
    private var ultimoEnvioCorte: Date?

    // Un Joule, dos aparatos (el dueño late al Hub; el otro manda órdenes)
    /// El id de esta instalación de la app (al azar, nunca un número de serie): así el Hub sabe cuál aparato es el dueño.
    private lazy var miId: String = {
        if let s = UserDefaults.standard.string(forKey: "joule_aparato_id"), !s.isEmpty { return s }
        let s = UUID().uuidString; UserDefaults.standard.set(s, forKey: "joule_aparato_id"); return s
    }()
    private let miAparato = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
    private var dueno: JouleReglas.Dueno?
    /// El estado que late el dueño (cuando el Joule es del otro aparato).
    private var remoto: [String: Any]?
    /// Lo soltaste a propósito: no se conecta solo hasta que toques «Conectar otra vez».
    private var solte = false
    private var reloj: Timer?
    private var ultimoLatido: Date?
    private var latiendo = false
    private var consultando = false
    private var ultimaConsulta: Date?
    /// El Hub dijo en el latido que el otro aparato está mirando (cocina abierta o esperando una orden): latir rápido.
    private var otroMiraHasta: Date?
    /// Las respuestas del dueño a las órdenes del otro, para el próximo latido.
    private var respuestas: [[String: Any]] = []
    private var ordenEnCurso: (orden: JouleReglas.OrdenRemota, desde: Date)?
    /// La orden que este aparato le mandó al dueño y espera (como mucho 10 s).
    private var esperandoRemota: (id: String, que: String, desde: Date)?
    /// La última vez que la página de cocina habló con el Joule (la cocina está abierta si fue hace menos de 30 s).
    private var cocinaVista: Date?

    // El paro forzado («Cerrar de todos modos»; el paro pendiente lo guarda CoccionJoule)
    /// La pregunta «¿Cerrar la cocción aquí?» que la app hizo: cuándo y para qué cocción. Se apaga con «Esperar», con un
    /// «Parar» que sí llega, al reconectar, con otra cocción y al cerrar; además vence sola a los 2 min.
    private var oferta: JouleReglas.OfertaCierre?
    /// Solo con esa pregunta vigente y para esta misma cocción vale «cerrar» (lo decide la persona).
    private var cierreOfrecido: Bool { R.ofertaVale(oferta, coccionEmpezo: CoccionJoule.shared.coccion?.empezo, ahora: Date()) }
    /// El paso que dijo el feed de ESTA conexión (nil hasta que un dato lo traiga): de aquí salen «sigue calentando» y «quieto».
    private var pasoVisto: JouleReglas.Paso?
    /// El paro pendiente y el Hub, en esta conexión: nació aquí o el Hub ya contestó si hay otra cocción (paroConElHub).
    private var paroVerificado = false
    private var paroPreguntado: Date?
    private var parandoPendiente = false
    private var ultimoIntentoParo: Date?
    /// Desde cuándo el feed de esta conexión dice que el Joule no calienta (para quitar un paro pendiente que ya no hace falta).
    private var quietoDesde: Date?
    private var ultimoAvisoCierre: Date?
    private var intentosAviso = 0
    /// El último cierre del Hub que ya se aplicó aquí (su id, al azar): no se aplica dos veces.
    private let claveCierreVisto = "joule_cierre_visto"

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
        // Con la restauración, iOS vuelve a abrir la app con el Joule aunque la haya cerrado (willRestoreState).
        central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionRestoreIdentifierKey: JouleReglas.restaurar])
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tic() }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        reloj = t
    }

    // MARK: - Lo que pide la página

    private var paso: JouleReglas.Paso { R.pasoVisible(pasoJoule, tiempoPendiente: tiempoPendiente > 0, temporizadorEmpezo: temporizadorEmpezo) }

    var estado: [String: Any] {
        var e: [String: Any] = [
            "bluetooth": central.state == .poweredOn, "permiso": CBManager.authorization != .denied && CBManager.authorization != .restricted,
            "conectado": joule?.state == .connected, "listo": listo, "buscando": buscando,
            "nombre": nombreVisible,
            "guardado": Joule.hayGuardado, "emparejado": LlaveJoule.hay,
            "paso": paso.rawValue, "pasoTexto": paso.texto, "activo": paso.activo, "error": conError,
            "objetivo": objetivo, "minutos": (tiempoPendiente > 0 ? tiempoPendiente : tiempoPedido) / 60, "temporizador": temporizadorEmpezo
        ]
        if let a = agua { e["agua"] = a }
        if let r = restante, temporizadorEmpezo || r > 0 { e["restante"] = r; e["restanteTexto"] = R.tiempo(segundos: r) }
        if let id = identidad { e["firmware"] = id.firmware }
        e["solte"] = solte
        e["coccion"] = CoccionJoule.shared.estado   // qué estamos cocinando, para el encabezado de Ajustes del Joule
        e["paroPendiente"] = R.paroVigente(CoccionJoule.shared.paro, ahora: Date())   // si el Joule vuelve y sigue encendido, se para
        // El Joule es del otro aparato: lo que se ve es lo que late el dueño, y lo que se toca va como orden.
        if remotoActivo, let d = dueno {
            e["remoto"] = true; e["dueno"] = R.nombreAparato(d.aparato); e["duenoTexto"] = R.textoDueno(d.aparato)
            e["listo"] = true
            for k in ["agua", "paso", "pasoTexto", "activo", "objetivo", "minutos", "temporizador", "restante", "restanteTexto", "nombre"] {
                if let v = (remoto?["joule"] as? [String: Any])?[k] { e[k] = v }
            }
        }
        return e
    }

    private var nombreVisible: String {
        if let n = identidad?.nombre, !n.isEmpty { return n }
        return joule?.name ?? UserDefaults.standard.string(forKey: claveNombre) ?? ""
    }

    func pedirEstado() { emitirEstado() }

    /// Emparejar: se reconecta al guardado o busca el Joule cercano y se conecta al primero que aparece.
    func emparejar() {
        solte = false
        // Antes de conectar: si el Joule lo tiene el otro aparato (latió hace menos de 20 s), no se le quita.
        verificarDueno { [weak self] puede in
            guard let self else { return }
            if puede { self.emparejarYa() }
            else { self.emitirEstado(); self.emitir(["tipo": "orden", "que": "emparejar", "ok": true, "mensaje": self.textoRemoto()]) }
        }
    }

    private func emparejarYa() {
        quiereEmparejar = !LlaveJoule.hay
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
        LlaveJoule.borrar()
        emitirEstado()
    }

    /// Iniciar con temperatura y tiempo. Como el Joule original: calienta con la temperatura (MANUAL, sin tiempo) y el
    /// tiempo empieza a correr cuando Juan dice que la comida entró (`comida`).
    func iniciar(tempC: Double, minutos: Int, receta: String? = nil) {
        if remotoActivo { ordenRemota("iniciar", temp: R.acotarTemp(tempC), minutos: R.acotarMinutos(minutos), receta: R.recetaLimpia(receta)); return }
        guard listo else { fallo("iniciar", "Conecta el Joule primero."); return }
        CoccionJoule.shared.quitarParo()   // la persona inicia otra cocción: el paro pendiente de la anterior se cancela
        oferta = nil                       // y la pregunta de la anterior ya no vale
        recetaPedida = R.recetaLimpia(receta)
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
        if remotoActivo { ordenRemota("temperatura", temp: R.acotarTemp(t)); return }
        objetivo = R.acotarTemp(t)
        guard listo, pasoJoule.activo else { emitirEstado(); return }
        ordenar(R.cambiarTemperatura(tempC: objetivo, manija: R.manijaAlAzar()), espera: R.Campo.cambiarR) { [weak self] l in
            self?.resultado("temperatura", l?.respuestas[R.Campo.cambiarR], bien: "Temperatura cambiada.")
        }
        emitirEstado()
    }

    /// El tiempo, mientras todavía no corre.
    func tiempo(minutos: Int) {
        if remotoActivo { ordenRemota("tiempo", minutos: R.acotarMinutos(minutos)); return }
        if !temporizadorEmpezo {
            tiempoPedido = R.acotarMinutos(minutos) * 60
            if pasoJoule.activo { tiempoPendiente = tiempoPedido }
        }
        emitirEstado()
    }

    /// La comida entró: con tiempo, UpdateProgram con el tiempo (el temporizador empieza); sin tiempo, DropFood.
    func comida() {
        if remotoActivo { ordenRemota("comida"); return }
        guard listo else { fallo("comida", "Conecta el Joule primero."); return }
        if tiempoPendiente > 0 {
            let s = tiempoPendiente
            ordenar(R.ponerTiempo(segundos: UInt32(s), tempC: objetivo, manija: R.manijaAlAzar()), espera: R.Campo.cambiarR) { [weak self] l in
                guard let self else { return }
                if let r = l?.respuestas[R.Campo.cambiarR], r == R.resultadoBien {
                    self.tiempoPendiente = 0; self.temporizadorEmpezo = true; self.restante = s; self.pasoJoule = .cocinando
                    CoccionJoule.shared.tiempoCorre(segundos: s)   // el tiempo corre: queda programada la alarma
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
        if remotoActivo { ordenRemota("parar"); return }
        guard listo else {
            // Sin conexión, «Parar» no llega al Joule. Con una cocción en curso se pregunta (el paro forzado); nunca se cierra sola.
            if R.ofrecerCierre(coccionActiva: CoccionJoule.shared.activa, llego: false) { fallo("parar", "El Joule no está conectado."); preguntarCierre() }
            else { fallo("parar", "Conecta el Joule primero.") }
            return
        }
        let delOtro = ordenEnCurso?.orden.que == "parar"   // la orden vino del otro aparato: la pregunta se hace allá
        pararJoule { [weak self] r in
            self?.resultado("parar", r, bien: "Joule parado.")
            if r != nil { self?.oferta = nil }                  // «Parar» sí llegó al Joule: la pregunta de antes ya no vale
            if r == nil, !delOtro { self?.preguntarCierre() }   // conectado pero no contestó
        }
    }

    // MARK: - El paro forzado

    /// «Parar» no llegó al Joule y hay una cocción en curso: la página pregunta «El Joule no responde. ¿Cerrar la cocción
    /// aquí?» con «Cerrar de todos modos» y «Esperar». Lo decide la persona; aquí nunca se cierra sola.
    private func preguntarCierre() {
        guard R.ofrecerCierre(coccionActiva: CoccionJoule.shared.activa, llego: false), let c = CoccionJoule.shared.coccion else { return }
        oferta = R.OfertaCierre(desde: Date(), empezo: c.empezo.timeIntervalSince1970)
        emitir(["tipo": "cierre_pregunta", "mensaje": R.textoCierrePregunta, "si": R.textoCierreSi, "no": R.textoCierreNo])
    }

    /// «Cerrar de todos modos» (solo tras la pregunta): la cocción se acaba en este aparato (tiempo, alarma, notificaciones y
    /// la píldora del inicio), el Hub se entera para que el otro aparato también la cierre, y queda el paro pendiente.
    func cerrarForzado() {
        guard cierreOfrecido, CoccionJoule.shared.activa else {
            // La pregunta venció (2 min), se contestó «Esperar», el Joule volvió o es otra cocción: no se cierra nada.
            if CoccionJoule.shared.activa { fallo("cerrar", "No cerré la cocción. Toca «Parar» otra vez.") }
            emitirEstado(); return
        }
        oferta = nil
        anotar("cierre", "cocción cerrada de todos modos (el Joule no respondió): queda el paro pendiente")
        CoccionJoule.shared.cerrarForzada(desde: Date(), empezo: nil, avisado: false)
        alCerrarForzado()
        avisarCierre()
        emitir(["tipo": "orden", "que": "cerrar", "ok": true, "mensaje": R.textoCierreHecho])
        emitirEstado()
        revisarParo()   // si sigue conectado y calentando, el «parar» se intenta otra vez
    }

    /// El paro pendiente se quitó porque el Hub sabe de otra cocción más nueva: se le dice a la persona en la misma caja
    /// del paro forzado («Hay otra cocción en curso: no la paré»), y con una notificación si la app no está a la vista.
    private func decirParoOtra() {
        CoccionJoule.shared.avisarParoOtra()
        emitir(["tipo": "orden", "que": "paro_pendiente", "ok": true, "mensaje": R.textoParoOtra])
        emitirEstado()
    }

    /// «Esperar» en la pregunta: la persona decidió no cerrar. Para cerrar después hay que tocar «Parar» y que se pregunte otra vez.
    func esperarCierre() { oferta = nil }

    /// Lo de este archivo tras un cierre forzado: sin conexión no se sabe qué hace el Joule (al volver lo dice el feed).
    private func alCerrarForzado() {
        if !listo { pasoJoule = .reposo; tiempoPendiente = 0; temporizadorEmpezo = false; restante = nil }
        ultimoIntentoParo = nil; quietoDesde = nil; intentosAviso = 0
        // Con el Joule conectado, el paro nace en esta conexión: es de la cocción que este aparato tenía delante.
        paroVerificado = listo; paroPreguntado = nil
    }

    /// Al reconectar: la pregunta de antes ya no vale (ahora «Parar» sí puede llegar), el feed todavía no dijo el paso y un
    /// paro pendiente de antes se revisa con el Hub antes de mandarlo.
    private func paroConexionNueva() {
        oferta = nil
        paroSinConexion()
    }

    /// Sin conexión, lo que el feed dijo ya no cuenta (la pregunta sí sigue valiendo: «Parar» sigue sin llegar).
    private func paroSinConexion() {
        pasoVisto = nil; quietoDesde = nil; paroVerificado = false; paroPreguntado = nil
    }

    /// ¿Se puede latir y mandar el paro pendiente? Si el paro no nació en esta conexión, primero se le pregunta al Hub una
    /// vez si hay otra cocción en curso (la inició la persona desde el otro aparato y este no lo sabe): esa cancela el paro.
    /// Va antes del primer latido, que pisa lo que el Hub sabe del dueño. Sin respuesta en 4 s, se sigue (se para igual).
    private func paroConElHub() -> Bool {
        guard listo, CoccionJoule.shared.paro != nil else { return true }
        switch R.paroConElHub(verificado: paroVerificado, preguntado: paroPreguntado, hayHub: hayHub, ahora: Date()) {
        case .seguir: return true
        case .esperar: return false
        case .preguntar:
            paroPreguntado = Date()
            hub("jouleEstado", ["id": miId]) { [weak self] j in
                guard let self, let j, (j["ok"] as? Bool) == true else { return }   // sin respuesta: a los 4 s se sigue
                self.paroVerificado = true
                // La cocción más nueva que el Hub conoce: la que late el dueño o la que latía cuando soltaron el Joule.
                if R.otraCoccionCancela(CoccionJoule.shared.paro, empezo: R.coccionDelHub(j)) {
                    self.anotar("paro", "el Hub sabe de otra cocción en curso: el paro pendiente de la anterior se cancela")
                    CoccionJoule.shared.quitarParo()
                    self.decirParoOtra()
                }
                self.revisarParo()
            }
            return false
        }
    }

    /// Le avisa al Hub del cierre (jouleCierre { id, aparato, empezo }): solo el inicio de la cocción cerrada y qué aparato
    /// lo decidió. Sin internet se repite (tic) cada vez más espaciado, de 30 s a 30 min, hasta que el Hub lo sepa o el paro
    /// pendiente se acabe.
    private func avisarCierre() {
        ultimoAvisoCierre = Date()
        guard let p = CoccionJoule.shared.paro, !p.avisado, let empezo = p.empezo, hayHub else { return }
        intentosAviso += 1
        hub("jouleCierre", ["id": miId, "aparato": miAparato, "empezo": empezo]) { [weak self] j in
            switch R.avisoCierre(j) {
            case .avisado: CoccionJoule.shared.paroAvisado()
            case .otra:   // el Hub ya sabe de una cocción más nueva: el paro pendiente de la anterior no la para
                self?.anotar("paro", "el Hub sabe de una cocción más nueva: el paro pendiente se cancela")
                CoccionJoule.shared.quitarParo(); self?.decirParoOtra()
            case .reintentar: break
            }
        }
    }

    /// El Hub cuenta que la persona cerró la cocción de todos modos en el otro aparato: aquí también se cierra (si es la
    /// misma) y queda el paro pendiente desde que lo decidió; si este aparato tiene el Joule y sigue calentando, lo para.
    private func cierreDelHub(_ j: [String: Any]?) {
        let visto = UserDefaults.standard.string(forKey: claveCierreVisto)
        guard let c = R.cierreDelHub(j?["cierre"] as? [String: Any], miId: miId, visto: visto) else { return }
        UserDefaults.standard.set(c.id, forKey: claveCierreVisto)
        guard R.cierreAplica(c, coccionEmpezo: CoccionJoule.shared.coccion?.empezo) else { return }
        anotar("cierre", "el otro aparato cerró la cocción de todos modos: aquí también")
        CoccionJoule.shared.cerrarForzada(desde: Date().addingTimeInterval(-c.hace), empezo: c.empezo, avisado: true)
        alCerrarForzado()
        revisarParo()
    }

    /// El paro pendiente: con el Joule conectado otra vez y un dato del feed de esta conexión, si sigue calentando se le
    /// manda el «parar» de verdad y se dice («El Joule seguía encendido: ya lo paré»). Vencido, con otra cocción o si el
    /// Joule volvió y lleva 15 s quieto, se quita.
    private func revisarParo() {
        guard let p = CoccionJoule.shared.paro, !parandoPendiente else { return }
        let ahora = Date()
        // Quieto solo si un dato de esta conexión trajo el paso y dice reposo o error; sin paso o «desconocido», el paro se conserva.
        if listo, datosFeed, R.jouleQuieto(pasoVisto: pasoVisto) { if quietoDesde == nil { quietoDesde = ahora } } else { quietoDesde = nil }
        let que = R.paroAlVolver(p, pasoJoule: pasoVisto ?? .desconocido, coccionEmpezo: CoccionJoule.shared.coccion?.empezo, quietoDesde: quietoDesde,
                                 ultimoIntento: ultimoIntentoParo, ahora: ahora)
        if que == .quitar { CoccionJoule.shared.quitarParo(); return }
        guard que == .mandar, listo, datosFeed else { return }
        guard paroConElHub() else { return }   // un paro que no nació en esta conexión: primero, si el Hub sabe de otra cocción
        parandoPendiente = true; ultimoIntentoParo = ahora
        anotar("paro", "paro pendiente: el Joule volvió y sigue encendido, le mando «parar»")
        pararJoule { [weak self] r in
            guard let self else { return }
            self.parandoPendiente = false
            guard r == R.resultadoBien else { self.anotar("paro", "el paro pendiente no llegó: se intenta otra vez"); return }
            CoccionJoule.shared.avisarParoHecho()
            self.emitir(["tipo": "orden", "que": "paro_pendiente", "ok": true, "mensaje": R.textoParoHecho])
            self.emitirEstado()
        }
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
                // La cocción sigue viva fuera de la página de cocina (CoccionJoule.swift).
                CoccionJoule.shared.empezar(receta: self.recetaPedida, objetivo: self.objetivo, minutos: self.tiempoPedido / 60)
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
                CoccionJoule.shared.terminarPorParar()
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
        if let n = p.paso { pasoJoule = R.paso(n); pasoVisto = pasoJoule }
        if let e = p.error { conError = e != 0 }
        if esperas[R.Campo.iniciarR] != nil, paso.activo { resolverPorFeed(R.Campo.iniciarR) }
        if esperas[R.Campo.pararR] != nil, !paso.activo { resolverPorFeed(R.Campo.pararR) }
        if esperas[R.Campo.soltarComidaR] != nil, paso == .cocinando { resolverPorFeed(R.Campo.soltarComidaR) }
        if esperas[R.Campo.cambiarR] != nil, (p.restante ?? 0) > 0 { resolverPorFeed(R.Campo.cambiarR) }
        // La cocción en curso: el paso, el agua y lo que falta (el fin previsto lo manda el Joule).
        CoccionJoule.shared.dato(paso: pasoJoule, agua: agua, restante: p.restante)
        revisarParo()   // el paro pendiente: si el Joule volvió y sigue encendido, se para de verdad
        tic()   // en segundo plano el reloj no corre, pero el feed despierta la app: el latido sale igual
        var e = estado; e["tipo"] = "vivo"; emitir(e)
    }

    // MARK: - Al conectar (client.py, _setup_services)

    private func preparar() {
        leerCanal()
        let seguir: () -> Void = { [weak self] in self?.identificar(R.candidatos(delAnuncio: self?.destinoAnuncio)) }
        if let k = LlaveJoule.leer() {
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
        paroConexionNueva()
        listo = true
        CoccionJoule.shared.conexion(true)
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
            emitir(["tipo": "error", "mensaje": "El Joule se conectó pero no manda la temperatura. Toca «Mandar el registro a Claude»."])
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
        guard !LlaveJoule.hay else { emitir(["tipo": "emparejado", "llave": true]); return }
        emitir(["tipo": "emparejando"])
        esperar(R.Campo.empezarLlaveR, segundos: R.esperaEmparejar) { [weak self] l in
            guard let self else { return }
            if let k = l?.llave, !k.isEmpty, l?.respuestas[R.Campo.empezarLlaveR] == R.resultadoBien {
                LlaveJoule.guardar(k)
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
        guard c.state == .poweredOn else { return }
        if let p = joule, !listo, canalEscribir == nil {
            // El que volvió con la restauración: conectado, se prepara otra vez (servicios → avisos → «¿quién eres?» → feed →
            // KeepAlive); si no, se queda esperándolo (se reconecta solo cuando esté cerca), salvo que sea del otro aparato.
            if p.state == .connected { reiniciarDiagnostico(); p.discoverServices([Joule.servicio]) }
            else if p.state == .disconnected { verificarDueno { [weak self] puede in if puede, self?.joule?.state == .disconnected { self?.central.connect(p, options: nil) } } }
        } else if joule == nil, Joule.hayGuardado { verificarDueno { [weak self] puede in if puede { self?.reconectarGuardado() } } }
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
        mandarSiSeCorto(conError: error != nil)
    }

    /// iOS volvió a abrir la app por el Joule (la restauración): se retoma el que estaba, sin buscar otro.
    func centralManager(_ c: CBCentralManager, willRestoreState dict: [String: Any]) {
        let guardado = UserDefaults.standard.string(forKey: claveGuardado)
        let restaurados = (dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral]) ?? []
        guard let p = restaurados.first(where: { $0.identifier.uuidString == guardado }) ?? restaurados.first else { return }
        joule = p; p.delegate = self
        anotar("restaurado", "iOS volvió a abrir la app con el Joule (\(p.state == .connected ? "conectado" : "sin conectar"))")
        // Lo demás, cuando el Bluetooth diga que está prendido (centralManagerDidUpdateState).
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
        CoccionJoule.shared.conexion(false)   // sin señal: la cocción sigue contando con el último fin previsto
        paroSinConexion()
        if CoccionJoule.shared.paro != nil { pasoJoule = .reposo }   // con un paro pendiente, el paso de antes no cuenta: al volver lo dice el feed
        emitir(["tipo": "desconectado"])
        emitirEstado()
        mandarSiSeCorto(conError: error != nil)
        // Se queda esperando: cuando el Joule vuelva a estar cerca, se reconecta solo. El Joule sigue cocinando sin el iPhone.
        // Si lo tomó el otro aparato (o lo soltaste), no se le quita: verificarDueno.
        if UserDefaults.standard.string(forKey: claveGuardado) == p.identifier.uuidString {
            verificarDueno { [weak self] puede in if puede, self?.joule?.state == .disconnected { self?.central.connect(p, options: nil) } }
        }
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

    // MARK: - El registro al Hub (en vez de copiarlo y pegarlo)

    /// Se cortó la conexión: con error, el registro va solo al Hub (como mucho uno cada 10 min).
    private func mandarSiSeCorto(conError: Bool) {
        let ahora = Date()
        guard R.mandarAlCortar(conError: conError, ultimoEnvio: ultimoEnvioCorte, ahora: ahora) else { return }
        ultimoEnvioCorte = ahora
        mandarRegistro(motivo: "corte")
    }

    /// «Mandar el registro a Claude» (y el corte con error): al Hub con la sesión que la app guardó en su llavero, por el
    /// mismo canal que el diagnóstico del anillo. El Hub lo guarda privado (solo el administrador principal) y Claude lo lee
    /// con el robot (joule_registro_ver). Va sin la llave, sin el número de serie y sin el nombre del Joule.
    func mandarRegistro(motivo: String) {
        let lineas = tomarRegistro().map {
            R.LineaRegistro(t: ($0["t"] as? Double) ?? 0, que: ($0["que"] as? String) ?? "", texto: ($0["texto"] as? String) ?? "")
        }
        let nombres = [identidad?.nombre, joule?.name, UserDefaults.standard.string(forKey: claveNombre)].compactMap { $0 }
        let limpio = R.registroParaHub(lineas, nombres: nombres)
        let avisar: (Bool, String) -> Void = { [weak self] ok, m in
            self?.emitir(["tipo": "registro_enviado", "motivo": motivo, "ok": ok, "mensaje": m])
        }
        guard !limpio.isEmpty else { avisar(false, "Todavía no hay nada en el registro."); return }
        guard hayHub else { avisar(false, "Abre el inicio de Alma con tu sesión y vuelve a intentar."); return }
        let v = Bundle.main.infoDictionary
        let app = (v?["CFBundleShortVersionString"] as? String ?? "") + " (" + (v?["CFBundleVersion"] as? String ?? "") + ")"
        let registro: [String: Any] = ["motivo": motivo, "app": app, "firmware": identidad?.firmware ?? "", "aparato": miAparato,
                                       "lineas": limpio.map { ["t": $0.t, "que": $0.que, "texto": $0.texto] }]
        hub("jouleRegistro", ["registro": registro]) { j in
            if (j?["ok"] as? Bool) == true { avisar(true, "Listo: Claude ya lo puede leer.") }
            else { avisar(false, "No se pudo mandar: " + ((j?["error"] as? String) ?? "sin respuesta del Hub")) }
        }
    }

    // MARK: - El Hub (con la sesión que la app guardó en su llavero, como el diagnóstico del anillo)

    private var hayHub: Bool {
        guard let url = Llave.leer("voz_url") else { return false }
        return VozChicoReglas.valida(url) && Llave.leer("voz_token") != nil && Llave.leer("voz_sesion") != nil
    }

    /// Una acción del Hub; `fin` recibe la respuesta (nil sin sesión, sin internet o si no se pudo leer), en el hilo principal.
    private func hub(_ accion: String, _ extra: [String: Any], _ fin: @escaping ([String: Any]?) -> Void) {
        guard let url = Llave.leer("voz_url"), VozChicoReglas.valida(url), let u = URL(string: url),
              let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion") else { fin(nil); return }
        var cuerpo = extra
        cuerpo["hub"] = 1; cuerpo["action"] = accion; cuerpo["token"] = token; cuerpo["session"] = sesion
        guard JSONSerialization.isValidJSONObject(cuerpo), let datos = try? JSONSerialization.data(withJSONObject: cuerpo) else { fin(nil); return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 20
        r.httpBody = datos
        // jouleEstado (solo lee) se pide otra vez si Google no lo corrió; registro, latido y órdenes salen una vez (HubReintentoReglas).
        HubReintento.pedir(r) { data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { fin(j) }
        }
    }

    // MARK: - Un Joule, dos aparatos

    /// El Joule lo tiene el otro aparato ahora (latió hace menos de 20 s) y este no está conectado.
    private var remotoActivo: Bool { !listo && R.esDeOtro(miId: miId, dueno: dueno) }

    private func textoRemoto() -> String {
        guard let d = dueno else { return "" }
        return R.textoDueno(d.aparato) + ". Lo que hagas aquí se le manda al " + R.nombreAparato(d.aparato) + "."
    }

    /// La página de cocina habló (cualquier mensaje «joule»): mientras esté abierta, el estado del Hub va cada 2 s.
    func vistaCocina() { cocinaVista = Date() }

    /// Cada segundo: el dueño late cuando toca (2 o 5 s); el otro aparato pregunta al Hub cada 2 s con la cocina abierta,
    /// una cocción o una orden en espera. Las esperas vencidas se cierran.
    private func tic() {
        let ahora = Date()
        let cocina = cocinaVista.map { ahora.timeIntervalSince($0) < 30 } ?? false
        let coc = CoccionJoule.shared.activa
        if listo {
            let cada = R.cadaLatido(cocinaAbierta: cocina, coccion: coc, otroMira: (otroMiraHasta.map { $0 > ahora }) ?? false)
            if !respuestas.isEmpty || (ultimoLatido.map { ahora.timeIntervalSince($0) >= cada - 0.3 } ?? true) { latir() }
        } else if let cada = R.cadaConsulta(cocinaAbierta: cocina, esperando: esperandoRemota != nil, coccion: coc, hayDueno: dueno != nil),
                  ultimaConsulta.map({ ahora.timeIntervalSince($0) >= cada - 0.3 }) ?? true {
            consultar()
        }
        if let o = ordenEnCurso, ahora.timeIntervalSince(o.desde) > R.ordenEspera + 2 { responderOrden(o.orden.id, ok: false, "El Joule no respondió.") }
        if let w = esperandoRemota, R.dejarDeEsperar(desde: w.desde, ahora: ahora) {
            esperandoRemota = nil
            fallo(w.que, "El " + R.nombreAparato(dueno?.aparato ?? "iphone") + " no respondió a tiempo. Revisa que tenga la app abierta y vuelve a intentar.")
            if w.que == "parar" { preguntarCierre() }   // el dueño no respondió en 10 s: «Parar» no llegó al Joule
        }
        // El paro pendiente: vencido se quita; si el Hub todavía no sabe del cierre, se le vuelve a avisar (de 30 s a 30 min).
        if let p = CoccionJoule.shared.paro {
            if !R.paroVigente(p, ahora: ahora) { CoccionJoule.shared.quitarParo() }
            else if !p.avisado, ultimoAvisoCierre.map({ ahora.timeIntervalSince($0) >= R.esperaAvisoCierre(intentos: self.intentosAviso) }) ?? true { avisarCierre() }
        }
    }

    /// El dueño late al Hub: el estado (la cocción y lo que dice el Joule) y las respuestas; el Hub le devuelve las órdenes.
    private func latir(soltar: Bool = false) {
        guard !latiendo || soltar, hayHub else { return }
        if !soltar, !paroConElHub() { return }   // con un paro pendiente de antes, primero se le pregunta al Hub (el latido pisa al dueño)
        latiendo = true; ultimoLatido = Date()
        let r = respuestas; respuestas = []
        var j: [String: Any] = ["paso": paso.rawValue, "pasoTexto": paso.texto, "activo": paso.activo, "objetivo": objetivo,
                                "minutos": (tiempoPendiente > 0 ? tiempoPendiente : tiempoPedido) / 60, "temporizador": temporizadorEmpezo,
                                "nombre": "Joule"]
        if let a = agua { j["agua"] = a }
        if let x = restante, temporizadorEmpezo || x > 0 { j["restante"] = x; j["restanteTexto"] = R.tiempo(segundos: x) }
        var e = CoccionJoule.shared.estado
        e["joule"] = j
        hub("jouleLatido", ["id": miId, "aparato": miAparato, "estado": e, "respuestas": r, "soltar": soltar]) { [weak self] res in
            guard let self else { return }
            if !soltar { self.latiendo = false }
            if res == nil { self.respuestas = r + self.respuestas; return }   // sin internet: van en el próximo
            if (res?["otro_mira"] as? Bool) == true { self.otroMiraHasta = Date().addingTimeInterval(R.otroMiraDura) }
            self.cierreDelHub(res)   // la persona cerró la cocción de todos modos en el otro aparato
            guard !soltar, self.listo else { return }
            for o in (res?["ordenes"] as? [[String: Any]]) ?? [] { self.ejecutar(o) }
        }
        if soltar { latiendo = false }
    }

    /// Una orden del otro aparato: se revisa otra vez (lista cerrada, límites, 30 s) y se ejecuta con el Joule.
    private func ejecutar(_ d: [String: Any]) {
        guard let o = R.ordenValida(d) else {
            if let id = d["id"] as? String, !id.isEmpty { responderOrden(String(id.prefix(64)), ok: false, "Orden no válida o caducada.") }
            return
        }
        guard ordenEnCurso == nil else { responderOrden(o.id, ok: false, "El Joule está ocupado con otra orden. Vuelve a intentar."); return }
        anotar("orden", "del otro aparato: \(o.que)")
        switch o.que {
        case "iniciar": ordenEnCurso = (o, Date()); iniciar(tempC: o.tempC ?? objetivo, minutos: o.minutos ?? tiempoPedido / 60, receta: o.receta)
        case "comida": ordenEnCurso = (o, Date()); comida()
        case "parar": ordenEnCurso = (o, Date()); parar()
        case "temperatura":
            if pasoJoule.activo { ordenEnCurso = (o, Date()) }
            temperatura(o.tempC ?? objetivo)
            if !pasoJoule.activo { responderOrden(o.id, ok: true, "Temperatura guardada: \(R.grados(objetivo)) °C.") }
        case "tiempo":
            tiempo(minutos: o.minutos ?? tiempoPedido / 60)
            responderOrden(o.id, ok: true, "Tiempo guardado.")
        default: responderOrden(o.id, ok: false, "Orden no válida.")
        }
    }

    private func responderOrden(_ id: String, ok: Bool, _ m: String) {
        if ordenEnCurso?.orden.id == id { ordenEnCurso = nil }
        respuestas.append(["id": id, "ok": ok, "mensaje": String(m.prefix(200))])
        latir()
    }

    /// El otro aparato: lo que se toca va como orden al dueño (el Hub le pone el id) y se espera su respuesta hasta 10 s.
    private func ordenRemota(_ que: String, temp: Double? = nil, minutos: Int? = nil, receta: String? = nil) {
        let quien = R.nombreAparato(dueno?.aparato ?? "iphone")
        guard esperandoRemota == nil else { fallo(que, "Espera: el \(quien) todavía no responde la orden anterior."); return }
        var o: [String: Any] = ["que": que]
        if let temp { o["temp_c"] = temp }
        if let minutos { o["minutos"] = minutos }
        if let receta { o["receta"] = receta }
        emitir(["tipo": "orden_enviada", "que": que, "mensaje": "Se lo mando al \(quien)…"])
        hub("jouleOrden", ["id": miId, "aparato": miAparato, "orden": o]) { [weak self] j in
            guard let self else { return }
            guard let j, (j["ok"] as? Bool) == true, let id = j["id"] as? String else {
                self.fallo(que, "No se pudo mandar al \(quien): " + ((j?["error"] as? String) ?? "sin respuesta del Hub"))
                if que == "parar" { self.preguntarCierre() }   // «Parar» no llegó al Joule
                return
            }
            self.esperandoRemota = (id, que, Date())
            self.consultar()
        }
    }

    /// Pregunta al Hub quién es el dueño (y si ya respondió la orden en espera) y deja todo al día.
    private func consultar() {
        guard !consultando, hayHub else { return }
        consultando = true; ultimaConsulta = Date()
        var extra: [String: Any] = ["id": miId]
        if let w = esperandoRemota { extra["orden"] = w.id }
        hub("jouleEstado", extra) { [weak self] j in
            guard let self else { return }
            self.consultando = false
            guard let j, (j["ok"] as? Bool) == true else { return }
            self.alHub(j, relevar: true)
        }
    }

    /// Antes de conectar: ¿el Joule es del otro aparato? Sin respuesta del Hub se intenta (salvo que lo hayas soltado).
    private func verificarDueno(_ fin: @escaping (Bool) -> Void) {
        guard hayHub else { fin(!solte); return }
        hub("jouleEstado", ["id": miId]) { [weak self] j in
            guard let self else { return }
            if let j, (j["ok"] as? Bool) == true { self.alHub(j, relevar: false) }
            fin(R.puedoConectar(miId: self.miId, dueno: self.dueno, solte: self.solte))
        }
    }

    private func alHub(_ j: [String: Any], relevar: Bool) {
        let d = j["dueno"] as? [String: Any]
        dueno = R.duenoDelHub(d)
        cierreDelHub(j)   // la persona cerró la cocción de todos modos en el otro aparato
        // El Hub sabe de otra cocción en curso (aunque el dueño ya no lata): el paro pendiente de la anterior se cancela.
        if R.otraCoccionCancela(CoccionJoule.shared.paro, empezo: R.coccionDelHub(j)) { CoccionJoule.shared.quitarParo() }
        if !listo, R.esDeOtro(miId: miId, dueno: dueno) {
            remoto = d?["estado"] as? [String: Any]
            // No se le disputa: una conexión pendiente de antes se cancela.
            if let p = joule, p.state == .connecting { central.cancelPeripheralConnection(p) }
            CoccionJoule.shared.desdeHub(remoto, fresco: true)
        } else if remoto != nil {
            CoccionJoule.shared.desdeHub(remoto, fresco: false)   // el dueño dejó de latir: sigue contando con el fin del Hub
            remoto = nil
        }
        if let o = j["orden"] as? [String: Any], let w = esperandoRemota, (o["id"] as? String) == w.id,
           let est = o["estado"] as? String, est == "ok" || est == "error" {
            esperandoRemota = nil
            if w.que == "parar", est == "ok" { oferta = nil }   // «Parar» sí llegó al Joule (por el otro aparato): la pregunta ya no vale
            emitir(["tipo": "orden", "que": w.que, "ok": est == "ok", "remoto": true, "mensaje": (o["mensaje"] as? String) ?? (est == "ok" ? "Listo." : "No se pudo.")])
        }
        // Relevo: el dueño dejó de latir 20 s (o no hay): este aparato intenta conectar y queda como dueño.
        if relevar, !listo, joule?.state != .connected, joule?.state != .connecting, Joule.hayGuardado,
           R.puedoConectar(miId: miId, dueno: dueno, solte: solte), d != nil || CoccionJoule.shared.activa {
            anotar("relevo", dueno.map { "el \(R.nombreAparato($0.aparato)) dejó de latir hace \(Int($0.hace)) s: lo tomo" } ?? "sin dueño: lo tomo")
            if let p = joule, p.state == .disconnected { central.connect(p, options: nil) } else { reconectarGuardado() }
        }
        emitirEstado()
    }

    /// «Soltar el Joule»: el dueño desconecta a propósito y le avisa al Hub, para que el otro aparato lo tome.
    func soltar() {
        guard let p = joule, p.state == .connected || listo else { emitirEstado(); return }
        solte = true
        latir(soltar: true)
        central.cancelPeripheralConnection(p)
        emitir(["tipo": "orden", "que": "soltar", "ok": true, "mensaje": "Soltaste el Joule: ahora lo puede tomar el otro aparato."])
    }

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

    private func emitir(_ e: [String: Any]) {
        var e = e
        // La respuesta de una orden del otro aparato: va al Hub con su id (el próximo latido, ya). La página de aquí la ve
        // marcada «delOtro» para no irse al inicio por algo que no tocó aquí.
        if (e["tipo"] as? String) == "orden", e["remoto"] == nil, let o = ordenEnCurso, (e["que"] as? String) == o.orden.que {
            responderOrden(o.orden.id, ok: (e["ok"] as? Bool) == true, (e["mensaje"] as? String) ?? "")
            e["delOtro"] = true
        }
        alEvento?(e)
    }
    private func emitirEstado() { var e = estado; e["tipo"] = "estado"; emitir(e) }

    // MARK: - La llave en el Llavero (solo este iPhone)

    private enum LlaveJoule {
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
