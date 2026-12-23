import AVFoundation
import Speech
import SwiftUI
import UIKit

/// Navegación por voz en el Navegador de Alma (Juan, 17-dic-2026; Decisión 084 del Hub). Juan toca **«Navega con la voz»**
/// (en el lugar del obturador de la Cámara) y dice a dónde quiere ir: «muéstrame seguridad social de España», «llévame a
/// precios». Alma escucha en el teléfono (la voz no sale de él cuando se puede) y va:
///   1. Atajos sin modelo: atrás, adelante, recargar, arriba, abajo, al principio, al final, buscar en la página, cancelar.
///   2. Sin página (pestaña nueva, el buscador): lo busca en la web, elige el sitio que más se parece (gana el oficial, como
///      .gob.es) y lo abre; si pidió algo de adentro («la vida laboral»), sigue dentro del sitio.
///   3. Con página: la tabla de elementos (JS de las manos, «tabla») y el puntaje local, sin red. Solo si duda entre varias,
///      una llamada corta al Hub (navVozElegir, el modelo rápido) con las opciones numeradas y «ninguna»; si no contesta a
///      tiempo, va la mejor por puntaje. Si nada se parece: el buscador del sitio (si lo pidió ahí) o la web.
/// Empieza a ir antes de que Juan termine: con lo dicho a medias ya marca la opción clara y acorta la espera; la frase final
/// manda (si cambió, marca la nueva). Antes de tocar, el JS comprueba que el elemento sigue siendo el mismo (stale_target).
/// En un inicio de sesión se detiene: «Te toca a ti». Lo que paga, envía o borra lo marca, pero no lo toca.
/// Ideas de Freefall (github.com/walidboulanouar/freefall, MIT), adaptadas. Fuera de la llamada: en la llamada, Alma ya
/// maneja el navegador con sus manos (ManosAlma.swift).
final class NavegadorVoz: NSObject, ObservableObject {
    static let shared = NavegadorVoz()
    typealias R = NavegadorVozReglas

    /// quieta · escuchando (la onda) · yendo (el progreso) · dijo (listo, o lo que pasó).
    enum Fase: Equatable { case quieta, escuchando, yendo, dijo(String) }
    /// Cómo terminó lo último que dijo: llegó, te toca a ti (inicio de sesión, pagar) o no lo encontró.
    enum Tono: Equatable { case llego, tuTurno, nada }
    @Published private(set) var fase: Fase = .quieta
    @Published private(set) var tono: Tono = .llego
    /// Lo que va oyendo, en vivo (para que Juan vea que sí lo oye).
    @Published private(set) var oido = ""
    /// Mientras va: qué está haciendo («Lo busco en la web…»), si no basta lo que oyó.
    @Published private(set) var nota = ""

    private let reconocedor = SFSpeechRecognizer(locale: Locale(identifier: "es-MX"))
    private var motor = AVAudioEngine()
    private var pedido: SFSpeechAudioBufferRecognitionRequest?
    private var tarea: SFSpeechRecognitionTask?
    private var reloj: Timer?
    private var desde = Date(), ultimoCambio = Date()
    private var vuelta = 0                 // cada escucha nueva; los avisos de una vieja se ignoran
    private let sintetizador = AVSpeechSynthesizer()
    private var reproductor: AVAudioPlayer?
    private var borrarFrase: DispatchWorkItem?
    /// La tabla de la página, leída al empezar a escuchar: con ella lo dicho a medias ya puede marcar a dónde va.
    private var tablaViva: Tabla?
    /// Lo dicho a medias ya apunta a algo seguro: basta una pausa corta para cerrar.
    private var pronto = false
    /// La opción que ya se marcó con lo dicho a medias (su número en la tabla).
    private var marcadoAntes: String?
    /// Las mejores opciones que Alma acaba de decir (Find by ALMA): «abre la 2» abre la segunda.
    private var mejoresDichas: [R.Elemento] = []

    /// Lo que se acaba de preguntar («¿lo toco?») y todavía no se contesta.
    private var pregunta: R.Pregunta?

    private var nav: Navegador? { ManosAlma.shared.nav }

    /// ¿Se puede usar aquí? En el navegador (también en una pestaña nueva), sin llamada con Alma y sin el teclado abierto.
    var disponible: Bool {
        guard let nav else { return false }
        return !nav.enInicio && !nav.pantallaPropia && !nav.escribiendo && !VozNativa.enLlamadaAhora
    }

    // MARK: - Escuchar

    func alternar() {
        switch fase {
        case .escuchando: terminar(usar: true)
        case .yendo: break   // ya va: el segundo toque no empieza otra búsqueda encima
        default: escuchar()
        }
    }

    func escuchar() {
        guard fase != .escuchando, disponible else { return }
        if ModoCalle.shared.ocupaMicrofono || Conferencia.shared.activa || ModoAlice.shared.activo || GestosMano.shared.dictando {
            mostrar(R.fraseMicOcupado, .nada); return
        }
        guard let reconocedor, reconocedor.isAvailable else { mostrar(R.fraseSinDictado, .nada); return }
        SFSpeechRecognizer.requestAuthorization { st in
            AVAudioSession.sharedInstance().requestRecordPermission { mic in
                DispatchQueue.main.async {
                    guard st == .authorized, mic else { self.mostrar(R.frasePermisos, .nada); return }
                    self.empezar(reconocedor)
                }
            }
        }
    }

    private func empezar(_ rec: SFSpeechRecognizer, intento: Int = 0) {
        callar()
        vuelta += 1; let v = vuelta
        oido = ""; nota = ""; desde = Date(); ultimoCambio = Date(); pronto = false; marcadoAntes = nil; tablaViva = nil
        EscuchaInicio.shared.detener()   // un solo micrófono a la vez
        SesionAudio.tomar(.navegador, .playAndRecord, modo: .measurement, opciones: [.defaultToSpeaker, .allowBluetoothA2DP, .duckOthers])
        let p = SFSpeechAudioBufferRecognitionRequest()
        p.shouldReportPartialResults = true
        p.requiresOnDeviceRecognition = rec.supportsOnDeviceRecognition   // la voz no sale del teléfono cuando se puede
        p.taskHint = .search
        pedido = p
        motor = AVAudioEngine()
        // iOS cambiando la ruta del audio (Bluetooth, otra app): un reintento en un momento, sin cerrar la app.
        guard TapSeguro.instalar(en: motor.inputNode, buffer: 1024, bloque: { [weak p] b, _ in p?.append(b) }) else {
            pedido = nil
            if intento == 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + TapSeguro.espera) { [weak self] in self?.empezar(rec, intento: 1) }
            } else { SesionAudio.soltar(.navegador); mostrar(R.fraseMicNo, .nada) }
            return
        }
        do { motor.prepare(); try motor.start() } catch { soltar(); mostrar(R.fraseMicNo, .nada); return }
        fase = .escuchando
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        // Mientras habla, se lee la página: lo dicho a medias ya puede marcar a dónde va (y el dictado espera sus palabras).
        if let nav, !R.sinPagina(nav.direccion) {
            leerTabla(conservar: false) { [weak self] t in
                guard let self, v == self.vuelta, let t, !t.login else { return }
                self.tablaViva = t
                p.contextualStrings = Array(t.elementos.map(\.nombre).filter { !$0.isEmpty && $0.count <= 40 }.prefix(80))
            }
        }
        tarea = rec.recognitionTask(with: p) { [weak self] r, err in
            DispatchQueue.main.async {
                guard let self, v == self.vuelta, self.fase == .escuchando else { return }
                if let r {
                    let t = r.bestTranscription.formattedString
                    if t != self.oido { self.oido = t; self.ultimoCambio = Date(); self.anticipar(t) }
                    if r.isFinal { self.terminar(usar: true) }
                } else if err != nil { self.terminar(usar: true) }
            }
        }
        reloj?.invalidate()
        reloj = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            guard let self, self.fase == .escuchando else { return }
            let ahora = Date(), pausa = self.pronto ? R.silencioPronto : R.silencioFin
            if !self.oido.isEmpty && ahora.timeIntervalSince(self.ultimoCambio) >= pausa { self.terminar(usar: true) }
            else if ahora.timeIntervalSince(self.desde) >= R.escuchaMax { self.terminar(usar: true) }
        }
    }

    /// Lo dicho a medias: si ya es un atajo o una opción clara de la página, marca a dónde va y acorta la espera. La frase
    /// final manda (hacer): si cambió, se marca la nueva.
    private func anticipar(_ t: String) {
        if R.atajo(t) != nil { pronto = true; return }
        guard let tabla = tablaViva, case .ir(let e) = R.decidir(t, tabla.elementos), !e.riesgo, e.zona != "oculto" else { pronto = false; return }
        pronto = true
        guard marcadoAntes != e.id else { return }
        marcadoAntes = e.id
        ManosAlma.shared.js("senalar", ["id": e.id, "texto": R.corto(e.nombre, 32)]) { _ in }
    }

    /// Cierra el micrófono y, si `usar`, hace lo que se dijo.
    private func terminar(usar: Bool) {
        guard fase == .escuchando else { return }
        let dicho = oido.trimmingCharacters(in: .whitespacesAndNewlines)
        soltar()
        guard usar else { fase = .quieta; return }
        guard !dicho.isEmpty else { decir(R.fraseNoOi, .nada); return }
        hacer(dicho)
    }

    private func soltar() {
        reloj?.invalidate(); reloj = nil
        tarea?.cancel(); tarea = nil
        pedido?.endAudio(); pedido = nil
        if motor.isRunning { motor.stop() }
        motor.inputNode.removeTap(onBus: 0)
        SesionAudio.soltar(.navegador)
    }

    // MARK: - Hacer lo dicho

    func hacer(_ dicho: String) {
        guard let nav else { fase = .quieta; return }
        fase = .yendo
        let antes = pregunta; pregunta = nil   // vale una sola vez, se conteste lo que se conteste
        if let p = antes, let si = R.contesta(dicho) {
            guard si else { ManosAlma.shared.js("limpiar", [:]) { _ in }; decir(R.fraseNoLoToco, .llego); return }
            if nav.privada != nil && !nav.privadaLiberada { decir(R.fraseLogin, .tuTurno); return }
            guard R.sigueValiendo(p, direccion: nav.direccion, ahora: Date()) else { decir(R.fraseCambio, .nada); return }
            ir(p.elemento, dicho, reintento: true, enSitio: false, confirmado: p.que)
            return
        }
        if let a = R.atajo(dicho) { atajo(a, nav); return }
        if nav.privada != nil && !nav.privadaLiberada { decir(R.fraseLogin, .tuTurno); return }
        // Find by ALMA: las cuatro intenciones (IntencionReglas). Un trámite abre su plan; las mejores opciones se dicen
        // numeradas y «abre la 2» abre esa. Lo demás (una sección, una página) sigue como siempre.
        if !mejoresDichas.isEmpty, let n = IntencionReglas.elegida(dicho) {
            if n >= 1, n <= mejoresDichas.count { abrirMejor(mejoresDichas[n - 1], nav) } else { decir(IntencionReglas.fraseMejores(mejoresDichas), .nada) }
            return
        }
        mejoresDichas = []   // pidió otra cosa: la lista de antes ya no vale
        switch IntencionReglas.intencion(dicho, pedido: Los4ToqueReglas.clasificar(dicho, pareceSecreto: Los4AyudaReglas.pareceSecreto), voz: true) {
        case .secreto: decir(IntencionReglas.fraseSecreto, .nada); return
        case .tramite(let q): PreguntaLos4.shared.planear(q); decir(IntencionReglas.fraseTramite, .llego); return
        case .mejores(let q, let n): mejores(q, n, nav); return
        default: break
        }
        if R.sinPagina(nav.direccion) { enResultados(dicho, nav); return }
        leerTabla(conservar: marcadoAntes != nil) { [weak self] t in
            guard let self else { return }
            guard let t else { self.decir(R.fraseSinRespuesta, .nada); return }
            if t.login && !R.pideLogin(dicho) { self.decir(R.fraseLogin, .tuTurno); return }
            if R.yaAqui(dicho, titulo: t.titulo, host: t.host) { self.decir(R.fraseYaAqui(t.titulo), .llego); return }
            self.decidir(dicho, t, reintento: false, enSitio: false)
        }
    }

    private func atajo(_ a: R.Atajo, _ nav: Navegador) {
        switch a {
        case .atras: if nav.puedeAtras { nav.atras(); listo() } else { decir(R.fraseSinAtras, .nada) }
        case .adelante: if nav.puedeAdelante { nav.web.goForward(); listo() } else { decir(R.fraseSinAdelante, .nada) }
        case .recargar: nav.recargar(); listo()
        case .arriba: ManosAlma.shared.js("bajar", ["cuanto": "subir"]) { [weak self] _ in self?.listo() }
        case .abajo: ManosAlma.shared.js("bajar", ["cuanto": "pantalla"]) { [weak self] _ in self?.listo() }
        case .principio: ManosAlma.shared.js("bajar", ["cuanto": "inicio"]) { [weak self] _ in self?.listo() }
        case .final: ManosAlma.shared.js("bajar", ["cuanto": "final"]) { [weak self] _ in self?.listo() }
        case .cancelar: ManosAlma.shared.js("limpiar", [:]) { _ in }; listo()
        case .buscarEnPagina(let q):
            nav.web.isFindInteractionEnabled = true
            if let f = nav.web.findInteraction {
                f.searchText = q
                f.presentFindNavigator(showingReplace: false)
                f.findNext()
                listo()
            } else { decir(R.fraseNoBusca, .nada) }
        }
    }

    /// Lo que devuelve la tabla del JS, ya en reglas.
    struct Tabla { var elementos: [R.Elemento]; var titulo: String; var host: String; var login: Bool }

    /// `conservar`: no borra el círculo que ya marcó lo dicho a medias.
    private func leerTabla(conservar: Bool, _ fin: @escaping (Tabla?) -> Void) {
        ManosAlma.shared.esperarLista(tope: 3) { _ in
            ManosAlma.shared.js("tabla", ["conservar": conservar]) { r in
                guard let r, r["error"] == nil else { fin(nil); return }
                if r["te_toca"] != nil { fin(Tabla(elementos: [], titulo: "", host: "", login: true)); return }
                let filas = r["elementos"] as? [[String: Any]] ?? []
                let els = filas.map { f in
                    R.Elemento(id: ManosAlma.texto(f["id"]), rol: f["rol"] as? String ?? "", nombre: f["nombre"] as? String ?? "",
                               zona: f["zona"] as? String ?? "", ruta: f["ruta"] as? String ?? "", camino: f["camino"] as? String ?? "",
                               riesgo: f["riesgo"] as? Bool ?? false, sensible: f["sensible"] as? Bool ?? false,
                               y: (f["y"] as? NSNumber)?.doubleValue ?? -1, dominio: f["dominio"] as? String ?? "")
                }
                let login = R.esLogin(clave: r["clave"] as? Bool ?? false, codigo: r["codigo"] as? Bool ?? false, titulos: r["titulos"] as? String ?? "")
                let host = URL(string: r["url"] as? String ?? "")?.host ?? ""
                fin(Tabla(elementos: els, titulo: r["titulo"] as? String ?? "", host: host, login: login))
            }
        }
    }

    /// `enSitio`: ya se abrió el sitio desde la web y se busca adentro; si no está, no se vuelve a la web.
    private func decidir(_ dicho: String, _ t: Tabla, reintento: Bool, enSitio: Bool, sitio: String = "") {
        let d = R.decidir(dicho, t.elementos)
        // Lo dicho a medias marcó otra cosa y la frase final no la confirma: se borra ese círculo antes de seguir.
        if let antes = marcadoAntes {
            if case .ir(let e) = d, e.id == antes {} else {
                ManosAlma.shared.js("limpiar", [:]) { _ in }
                marcadoAntes = nil
            }
        }
        switch d {
        case .ir(let e): ir(e, dicho, reintento: reintento, enSitio: enSitio)
        case .dudar(let ops): elegirEnHub(dicho, ops, t.titulo, reintento: reintento, enSitio: enSitio)
        case .ninguna:
            if enSitio { decir(R.fraseSitioSinResto(sitio: sitio.isEmpty ? t.titulo : sitio, resto: R.consulta(dicho)), .nada) }
            else if R.enEsteSitio(dicho), let b = R.buscador(t.elementos) { buscarEnSitio(dicho, b) }
            else { buscarEnWeb(dicho) }
        }
    }

    /// Duda entre varias: una pregunta corta al Hub con las opciones numeradas. Sin respuesta a tiempo, la mejor por puntaje.
    private func elegirEnHub(_ dicho: String, _ ops: [R.Elemento], _ titulo: String, reintento: Bool, enSitio: Bool) {
        var hecho = false
        let porPuntaje = { [weak self] in
            guard let self, !hecho else { return }
            hecho = true
            if let e = ops.first { self.ir(e, dicho, reintento: reintento, enSitio: enSitio) } else { self.decir(R.fraseNinguna(dicho), .nada) }
        }
        let q = R.consulta(dicho)
        let cuerpo: [String: Any] = ["pedido": q.isEmpty ? dicho : q, "titulo": String(Direcciones.texto(titulo).prefix(120)),
                                     "opciones": R.paraHub(ops, direccion: Direcciones.limpia, texto: Direcciones.texto)]
        ModoCalle.shared.llamarHub(cuerpo, accion: "navVozElegir", timeout: R.esperaHub) { [weak self] j in
            guard let self, !hecho else { return }
            guard let j, j["error"] == nil, let n = (j["n"] as? NSNumber)?.intValue else { porPuntaje(); return }
            hecho = true
            if let e = R.elegido(n, de: ops) { self.ir(e, dicho, reintento: reintento, enSitio: enSitio) }
            else if enSitio { self.decir(R.fraseNinguna(dicho), .nada) }
            else { self.buscarEnWeb(dicho) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + R.esperaHub + 0.3) { porPuntaje() }
    }

    /// «Busca horarios en esta página»: el buscador del sitio.
    private func buscarEnSitio(_ dicho: String, _ b: R.Elemento) {
        let q = R.consulta(dicho)
        guard !q.isEmpty else { decir(R.fraseNinguna(dicho), .nada); return }
        ManosAlma.shared.js("escribir", ["id": b.id, "texto": q, "enter": true]) { [weak self] r in
            guard let self else { return }
            if r?["te_toca"] != nil { self.decir(R.fraseLogin, .tuTurno); return }
            guard (r?["ok"] as? Bool) == true else { self.decir(R.fraseNinguna(dicho), .nada); return }
            ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeDespues, minimo: 1) { _ in self.decir(R.fraseBuscador, .llego) }
        }
    }

    /// Sin página, o nada parecido aquí: lo busca en la web (el buscador de la barra), abre el sitio que más se parece (gana
    /// el oficial) y, si pidió algo de adentro, sigue dentro del sitio.
    private func buscarEnWeb(_ dicho: String) {
        guard let nav else { return }
        let q = R.consulta(dicho)
        guard !q.isEmpty else { decir(R.fraseNoOi, .nada); return }
        nota = R.fraseBuscandoWeb
        fase = .yendo
        let antes = nav.direccion
        nav.abrir(texto: q)
        cuandoCambie(de: antes) { [weak self] in
            ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeAbrir, minimo: 0.5) { _ in
                guard let self else { return }
                self.leerTabla(conservar: false) { t in
                    guard let t else { self.decir(R.fraseSinResultados, .nada); return }
                    if t.login { self.decir(R.fraseLogin, .tuTurno); return }
                    guard R.hayResultados(t.elementos) else { self.decir(R.fraseSinResultados, .nada); return }
                    guard let sitio = R.elegirSitio(dicho, t.elementos) else { self.decir(R.fraseSinSitio(dicho), .nada); return }
                    self.ir(sitio, dicho, reintento: true, enSitio: false, luego: R.resto(dicho, sitio: sitio), sitio: sitio.nombre)
                }
            }
        }
    }

    /// Las N mejores opciones (Find by ALMA): sin búsqueda dicha, las de los resultados que ya están abiertos; si no, busca.
    /// Las dice numeradas (los primeros sitios distintos, en el orden del buscador) y espera «abre la 2».
    private func mejores(_ q: String, _ n: Int, _ nav: Navegador) {
        let host = URL(string: nav.direccion)?.host ?? ""
        let enResultados = !host.isEmpty && R.esBuscador(host)
        guard !q.isEmpty || enResultados else { decir(IntencionReglas.fraseMejoresDeQue, .nada); return }
        if q.isEmpty { leerMejores(n); return }
        nota = R.fraseBuscandoWeb
        let antes = nav.direccion
        nav.abrir(texto: q)
        cuandoCambie(de: antes) { [weak self] in
            ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeAbrir, minimo: 0.5) { _ in self?.leerMejores(n) }
        }
    }

    private func leerMejores(_ n: Int) {
        leerTabla(conservar: false) { [weak self] t in
            guard let self else { return }
            guard let t, R.hayResultados(t.elementos) else { self.decir(R.fraseSinResultados, .nada); return }
            let L = IntencionReglas.mejores(t.elementos, n)
            self.mejoresDichas = L
            self.decir(IntencionReglas.fraseMejores(L), L.isEmpty ? .nada : .llego)
        }
    }

    /// «abre la 2»: la abre por su dirección (si no es segura, el Navegador pide el sí de Juan antes, SitioSeguroReglas).
    private func abrirMejor(_ e: R.Elemento, _ nav: Navegador) {
        mejoresDichas = []
        nav.abrir(texto: IntencionReglas.direccion(e))
        decir(IntencionReglas.fraseAbro(e), .llego)
    }

    /// Sin página: si ya hay resultados del buscador abiertos y uno trae todo lo pedido, se abre ese; si no, se busca.
    private func enResultados(_ dicho: String, _ nav: Navegador) {
        guard let h = URL(string: nav.direccion)?.host, R.esBuscador(h) else { buscarEnWeb(dicho); return }
        leerTabla(conservar: false) { [weak self] t in
            guard let self else { return }
            if let t, let s = R.elegirSitio(dicho, t.elementos, todas: true) {
                self.ir(s, dicho, reintento: true, enSitio: false, luego: R.resto(dicho, sitio: s), sitio: s.nombre)
            } else { self.buscarEnWeb(dicho) }
        }
    }

    /// Espera (hasta 4 s) a que la dirección cambie: la página de antes no cuenta como «lista».
    private func cuandoCambie(de antes: String, _ fin: @escaping () -> Void) {
        func mirar(_ n: Int) {
            if n >= 20 || nav?.direccion != antes { fin(); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { mirar(n + 1) }
        }
        mirar(0)
    }

    /// Marca el elemento, espera un instante (que Juan vea a dónde va) y va. Si ya no es el mismo, se lee la tabla otra vez.
    /// `luego`: lo que falta buscar dentro del sitio al llegar (desde la web).
    private func ir(_ e: R.Elemento, _ dicho: String, reintento: Bool, enSitio: Bool, luego: String = "", sitio: String = "", confirmado: String = "") {
        let yaMarcado = marcadoAntes == e.id
        let marcar = e.zona != "oculto" && (!e.riesgo || !confirmado.isEmpty)   // lo que pide el sí se marca al preguntar
        if marcar { ManosAlma.shared.js("senalar", ["id": e.id, "texto": R.corto(e.nombre, 32)]) { _ in } }
        marcadoAntes = nil
        let pausa = !marcar ? 0.1 : (yaMarcado ? 0.35 : 0.9)
        DispatchQueue.main.asyncAfter(deadline: .now() + pausa) { [weak self] in
            guard let self else { return }
            var a: [String: Any] = ["id": e.id, "rol": e.rol, "nombre": e.nombre]
            if e.y >= 0 { a["y"] = e.y }
            if !confirmado.isEmpty { a["confirmado"] = confirmado }   // el sí a esa misma pregunta; si cambió, se pregunta otra vez
            else if e.riesgo { a["preguntar"] = true }   // ya venía marcado: solo dice qué haría, nunca toca
            ManosAlma.shared.js("ir", a) { [weak self] r in
                guard let self else { return }
                guard let r else { self.decir(R.fraseSinRespuesta, .nada); return }
                if r["te_toca"] != nil { self.decir(R.fraseLogin, .tuTurno); return }
                if r["stale_target"] != nil {
                    guard !reintento else { self.decir(R.fraseCambio, .nada); return }
                    self.leerTabla(conservar: false) { t in
                        guard let t else { self.decir(R.fraseSinRespuesta, .nada); return }
                        self.decidir(dicho, t, reintento: true, enSitio: enSitio)
                    }
                    return
                }
                if (r["necesita_permiso"] as? Bool) == true { self.preguntar(e, r); return }
                if (r["tapado"] as? Bool) == true { self.decir(R.fraseTapado, .nada); return }
                guard (r["ok"] as? Bool) == true else { self.decir(R.fraseNinguna(dicho), .nada); return }
                self.llegada(e, antes: r["antes"] as? [String: Any] ?? [:], luego: luego, sitio: sitio)
            }
        }
    }

    /// Lo que cambia la cuenta se pregunta y se espera el «sí»; lo que paga, envía o borra lo toca la persona.
    private func preguntar(_ e: R.Elemento, _ r: [String: Any]) {
        let direccion = nav?.direccion ?? ""
        guard (r["con_voz"] as? Bool) == true, let que = r["que"] as? String, !direccion.isEmpty else {
            ManosAlma.shared.js("senalar", ["id": e.id, "texto": "Tócalo tú si quieres"]) { _ in }
            decir(R.fraseRiesgo(e.nombre), .tuTurno); return
        }
        ManosAlma.shared.js("senalar", ["id": e.id, "texto": "¿Lo toco?"]) { _ in }
        pregunta = R.Pregunta(elemento: e, que: que, direccion: direccion, hasta: Date().addingTimeInterval(R.preguntaVale))
        decir(R.frasePregunta(e.nombre), .tuTurno)
    }

    /// Después de ir: espera a que la página esté lista y dice a dónde llegó (o que es un inicio de sesión, o que no cambió).
    /// Con `luego`, sigue dentro del sitio hacia eso.
    private func llegada(_ e: R.Elemento, antes: [String: Any], luego: String, sitio: String) {
        ManosAlma.shared.esperarLista(tope: NavegadorReglas.topeDespues, minimo: 1) { [weak self] _ in
            guard let self, let nav = self.nav else { return }
            if nav.privada != nil && !nav.privadaLiberada { self.decir(R.fraseLogin, .tuTurno); return }
            self.leerTabla(conservar: false) { t in
                guard let t else { self.decir(R.fraseLlegada(nombre: e.nombre, titulo: nav.titulo), .llego); return }
                if t.login { self.decir(R.fraseLogin, .tuTurno); return }
                if !luego.isEmpty { self.decidir(luego, t, reintento: true, enSitio: true, sitio: sitio); return }
                let cambio = (antes["url"] as? String).map { $0 != nav.direccion } ?? true
                    || (antes["titulo"] as? String).map { $0 != t.titulo } ?? false
                self.decir(cambio ? R.fraseLlegada(nombre: e.nombre, titulo: t.titulo) : R.fraseIgual(e.nombre), cambio ? .llego : .nada)
            }
        }
    }

    // MARK: - Decir

    private func listo() { fase = .quieta }

    /// Dice la frase con la voz local de Alma (la del iPhone si no está lista) y la deja escrita unos segundos. Al terminar
    /// suelta el audio (la música de otras apps vuelve a su volumen).
    private func decir(_ t: String, _ tono: Tono) {
        mostrar(t, tono)
        callar()
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(tono == .llego ? .success : .warning)
        VocesLocales.shared.decirEntera(t, .alma, espera: 4) { [weak self] wav in
            DispatchQueue.main.async {
                guard let self, self.fase == .dijo(t) else { return }
                SesionAudio.tomar(.navegador, .playback, modo: .voicePrompt, opciones: [.duckOthers])
                if let wav, let p = try? AVAudioPlayer(data: wav) {
                    p.delegate = self
                    if p.play() { self.reproductor = p; return }
                }
                let u = AVSpeechUtterance(string: t); u.voice = VozIphone.elegida
                self.sintetizador.delegate = self
                self.sintetizador.speak(u)
            }
        }
    }

    /// La frase en pantalla junto al botón, unos segundos.
    private func mostrar(_ t: String, _ tono: Tono) {
        fase = .dijo(t); self.tono = tono; nota = ""
        borrarFrase?.cancel()
        let w = DispatchWorkItem { [weak self] in if self?.fase == .dijo(t) { self?.fase = .quieta } }
        borrarFrase = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: w)
    }

    private func callar() {
        reproductor?.stop(); reproductor = nil
        if sintetizador.isSpeaking { sintetizador.stopSpeaking(at: .immediate) }
    }
}

extension NavegadorVoz: AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { if self.fase != .escuchando { SesionAudio.soltar(.navegador) } }
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { if self.fase != .escuchando { SesionAudio.soltar(.navegador) } }
    }
}

// MARK: - El botón «Navega con la voz», en el lugar del obturador

/// Juan (17-dic-2026): «en la misma posición donde estamos poniendo el botón de obturador de la cámara, tanto en vertical
/// como en horizontal, ahí mismo en el navegador… un botón… va a decir navega con la voz». El lugar y el tamaño salen de
/// ObturadorReglas.lugar y ObturadorReglas.lado (los mismos de la Cámara): si el obturador se mueve, este también.
/// Encima de la página, en toda la pantalla del navegador; lo dibuja ContentView.
struct BotonNavegaVoz: View {
    @ObservedObject private var voz = NavegadorVoz.shared
    @EnvironmentObject private var nav: Navegador
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    private var aparato: ObturadorReglas.Aparato { UIDevice.current.userInterfaceIdiom == .pad ? .ipad : .iphone }

    var body: some View {
        GeometryReader { g in
            let ancho = Double(g.size.width), alto = Double(g.size.height)
            if voz.disponible, ancho > 0, alto > 0 {
                let l = ObturadorReglas.lugar(ancho: ancho, alto: alto, aparato: aparato)
                let lado = CGFloat(ObturadorReglas.lado)
                frase(lado: l.lado)
                    .position(l.lado == .abajoAlCentro
                              ? CGPoint(x: l.x, y: l.y - Double(lado) / 2 - 36)
                              : CGPoint(x: l.x - Double(lado) / 2 - 12 - 120, y: l.y))
                boton(lado)
                    .position(x: l.x, y: l.y)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: voz.fase)
    }

    /// La frase de lo que oye o de lo que pasó, arriba del botón (vertical) o a su izquierda (de lado).
    @ViewBuilder private func frase(lado: ObturadorReglas.Lado) -> some View {
        let t: String? = {
            switch voz.fase {
            case .quieta: return nil
            case .escuchando: return voz.oido.isEmpty ? "Te escucho…" : "«" + NavegadorVozReglas.corto(voz.oido, 60) + "»"
            case .yendo: return !voz.nota.isEmpty ? voz.nota : voz.oido.isEmpty ? nil : "«" + NavegadorVozReglas.corto(voz.oido, 60) + "»"
            case .dijo(let s): return s
            }
        }()
        if let t {
            Text(t)
                .font(.subheadline.weight(.medium))
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)   // crece con la letra de Juan, sin salirse de la burbuja
                .foregroundStyle(Color.almaTinta)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(red: 250 / 255, green: 248 / 255, blue: 246 / 255).opacity(0.97)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.almaBorde, lineWidth: 0.5))
                .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                .frame(maxWidth: 240, alignment: lado == .abajoAlCentro ? .center : .trailing)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private func boton(_ lado: CGFloat) -> some View {
        let vivo = voz.fase == .escuchando || voz.fase == .yendo
        return Button { voz.alternar() } label: {
            ZStack {
                Circle().fill(vivo ? Color.almaCoral : Color(red: 250 / 255, green: 248 / 255, blue: 246 / 255))
                Circle().stroke(Color.almaCoral.opacity(vivo ? 0 : 0.55), lineWidth: 2.5).padding(1.5)
                // yendo: el progreso que gira alrededor
                // (el ángulo sale del reloj: no depende de un onAppear que SwiftUI puede juntar con el cambio de fase)
                if voz.fase == .yendo {
                    TimelineView(.animation(paused: sinMovimiento)) { tl in
                        let vuelta = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9
                        Circle().trim(from: 0, to: 0.28)
                            .stroke(Color.white, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                            .padding(5)
                            .rotationEffect(.degrees(sinMovimiento ? 0 : vuelta * 360))
                    }
                }
                VStack(spacing: 3) {
                    Image(systemName: icono)
                        .font(.system(size: 22, weight: .semibold))
                        .symbolEffect(.variableColor.iterative, isActive: voz.fase == .escuchando && !sinMovimiento)
                    Text(texto)
                        .font(.system(size: 11, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(vivo ? Color.white : Color.almaTinta)
                .padding(.horizontal, 10)
            }
            .frame(width: lado, height: lado)
            .shadow(color: .black.opacity(0.18), radius: 12, y: 5)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voz.fase == .escuchando ? "Te escucho. Toca para terminar." : "Navega con la voz")
        .accessibilityValue(valorAccesible)
        .accessibilityHint("Di a dónde quieres ir, por ejemplo: muéstrame seguridad social de España")
    }

    /// Para VoiceOver: lo que pasó (la burbuja), sin repetir la voz de Alma mientras habla.
    private var valorAccesible: String {
        switch voz.fase {
        case .quieta: return ""
        case .escuchando: return voz.oido
        case .yendo: return voz.nota.isEmpty ? "Voy" : voz.nota
        case .dijo(let s): return s
        }
    }

    private var icono: String {
        switch voz.fase {
        case .quieta: return "mic.fill"
        case .escuchando: return "waveform"
        case .yendo: return "arrow.forward"
        case .dijo:
            switch voz.tono { case .llego: return "checkmark"; case .tuTurno: return "hand.raised.fill"; case .nada: return "questionmark" }
        }
    }
    private var texto: String {
        switch voz.fase {
        case .quieta: return "Navega con la voz"
        case .escuchando: return "Te escucho"
        case .yendo: return "Voy…"
        case .dijo:
            switch voz.tono { case .llego: return "Listo"; case .tuTurno: return "Te toca"; case .nada: return "Otra vez" }
        }
    }
}
