import Foundation

/// Ordenar el teléfono · Los 4 trabajando (Juan, 15-dic-2026: «Estamos perdiendo mucho tiempo en mostrar las fotografías.
/// Vale la pena que mostremos una u otra foto como para hacerle referencia al usuario que sí son sus fotos. Pero todo lo
/// demás debería ser animación… un blend entre la foto y una animación… lo que debería verse es Alma comandando a los 4
/// fantásticos… Uno está creando carpetas, el otro clasificando fotos y el otro las está enviando.»).
/// Regla de Juan (15-dic-2026; Hub Decisión 061): Los 4 salen siempre de la isla, trabajan y, al terminar o en pausa, vuelven
/// a la isla y descansan ahí, a la vista; si se les llama otra vez, salen de nuevo. Por dónde salen, a dónde vuelven y su
/// tamaño en casa son LosCuatroIslaReglas (casa, salir, volver); se pintan con LosCuatroIsla.punto.
///
/// Lo que hace cada uno (sus nombres son los de SesionesReglas.Rol, la historia de Los 4 de alma-app #320):
///   · Buscador (clasifica): toma una foto del carrete, la lee y la vuelve luz del color de su tema, con su etiqueta.
///   · Coordinador (crea carpetas): dibuja cada carpeta nueva con su nombre (la ruta de la Forma de ordenar, 2 niveles).
///   · Navegador (envía): lleva la luz clasificada a su carpeta (con «Por año y por tipo», a sus dos carpetas).
///   · Revisor (cuida y aparta): pone un anillo a lo bonito y aparta lo que sobra a «Para revisar». Se aparta, nunca se
///     destruye: Alma nunca borra sola.
///   · Alma, abajo, da cada orden: asiente y suelta una chispa del color de a quién manda (su roca no cambia).
/// Solo unas pocas fotos de verdad (las 3 primeras obras y una cada 6), de 144 px como mucho y 5 a la vez; lo demás es luz.
/// Lógica pura, sin iOS (Pruebas/OrdenarEscena). La pantalla es EscenaOrdenarVista (OrdenarVista.swift): un solo reloj
/// (TimelineView + Canvas). El banco web que la imita (mismas reglas y tiempos) es la prueba «Ordenar el teléfono › Los 4
/// trabajando» de Alma › Pruebas.
enum OrdenarEscenaReglas {
    typealias O = OrdenarReglas
    typealias Fase = OrdenarRioReglas.Fase
    typealias Isla = LosCuatroIslaReglas

    // MARK: - Los 4 y su oficio

    enum Oficio: Int, CaseIterable {
        case clasifica, carpetas, envia, cuida

        var rol: SesionesReglas.Rol {
            switch self {
            case .clasifica: return .buscador
            case .carpetas: return .coordinador
            case .envia: return .navegador
            case .cuida: return .revisor
            }
        }
        var nombre: String { rol.nombre }
        /// Su número en Los 4 (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor): el de LosCuatroIsla y LosCuatroIslaReglas.
        var indice: Int { SesionesReglas.Rol.allCases.firstIndex(of: rol) ?? 0 }
        var verbo: String {
            switch self {
            case .clasifica: return "clasifica"
            case .carpetas: return "crea carpetas"
            case .envia: return "envía"
            case .cuida: return "cuida y aparta"
            }
        }
    }

    /// Quiénes tienen que estar afuera en cada fase: leyendo, solo el Buscador; mirando y armando, los cuatro. Cuando
    /// la fase pide a otro, Alma lo llama y la obra siguiente espera a que llegue (salidaCompleta).
    static func necesarios(_ f: Fase?) -> [Oficio] {
        guard let f = f else { return [] }
        return f == .leyendo ? [.clasifica] : Oficio.allCases
    }
    /// Lo que tarda en salir de la isla el último de los que se llaman juntos (LosCuatroIslaReglas: viaje y escalón).
    static var salidaCompleta: Double { Isla.total(Isla.Num.sale) }

    // MARK: - Los tiempos de una obra (segundos a velocidad 1): un solo lugar

    static let tBusca = 0.5      // el Buscador va al carrete
    static let tSube = 0.45      // sube la foto a la mesa
    static let tLee = 0.65       // la lee: la foto se vuelve luz
    static let tEnvia = 0.9      // el Navegador la lleva a su carpeta
    static let tCrea = 0.8       // el Coordinador dibuja una carpeta
    static let tCuida = 0.65     // el Revisor da una vuelta con su anillo
    static let tOrden = 0.35     // la chispa de una orden de Alma
    static let tAparta = 0.65    // el Revisor lleva lo que sobra hasta arriba de «Para revisar» (y ahí cae)
    static let tGemela = 0.12    // la segunda luz (su otra carpeta) sale un poco después
    static let cadencia = 1.6    // una obra nueva cada tanto (el ciclo del Buscador)
    static let vida = 3.4        // lo más que dura una obra
    static var empiezaLee: Double { tBusca + tSube }
    static var mandaEnviar: Double { empiezaLee + tLee }

    // MARK: - Lo que pesa (que no se caiga en el iPhone)

    /// Puntos de luz a la vez, como mucho.
    static let maxParticulas = 120
    static func particulas(real: Bool) -> Int { real ? 40 : 24 }
    /// Cuántas nacen: las pedidas, sin pasar el tope.
    static func cuantasNacen(vivas: Int, pedidas: Int) -> Int { max(0, min(pedidas, maxParticulas - max(0, vivas))) }

    /// Fotos de verdad: las 3 primeras obras y una cada 6 (para que se vea que son tus fotos); lo demás es luz.
    static func esReal(_ k: Int) -> Bool { k < 3 || k % 6 == 0 }
    /// Miniaturas guardadas a la vez, como mucho.
    static let maxMiniaturas = 5
    /// El lado que se le pide a MiniaturasFotos (puntos); pide `lado × escalaPedido` píxeles.
    static let ladoMiniatura = 48.0
    /// Tu carrete (Juan, 18-dic-2026: se veía vacío): tiras de 14 pt con las fotos más nuevas, pedidas de 16 pt (48 px) y
    /// como mucho las que caben (rolloMax).
    static let ladoCarrete = 16.0
    static let rolloMax = 28
    static let escalaPedido = 3.0
    static let maxPixeles = 160.0
    static func pixelesPedidos(lado: Double) -> Double { lado * escalaPedido }
    /// Las miniaturas que se quedan: las últimas `maxMiniaturas` pedidas (la más vieja se suelta).
    static func guardar(_ ids: [String], nueva: String) -> [String] {
        var r = ids.filter { $0 != nueva }
        r.append(nueva)
        return Array(r.suffix(maxMiniaturas))
    }

    // MARK: - El color de cada tema

    static func color(_ t: O.TipoFoto) -> UInt32 {
        switch t {
        case .capturas: return 0x8E99B0
        case .videos: return 0x8B7BF0
        case .documentos: return 0x7FA3C9
        case .casa: return 0xD9A066
        case .comida: return 0xF2A65A
        case .personas: return 0xF07C8C
        case .paisajes: return 0x4FB394
        case .otros: return 0xB9AFA6
        }
    }
    static let colorAnio: UInt32 = 0xD7A58C
    static let colorSobra: UInt32 = 0x9AA3B5

    /// El color de una carpeta por su nombre: el de su tema si lo lleva («2026 › Comida»), si no el del año.
    static func color(carpeta n: String) -> UInt32 {
        for t in O.TipoFoto.allCases where n.hasSuffix(t.album) { return color(t) }
        return colorAnio
    }

    // MARK: - Las carpetas que se ven (las de verdad, de la Forma de ordenar)

    /// El nombre visible de una ruta de OrdenarReglas.rutas: sin la carpeta de Alma, el mes sin su número («12 · Diciembre»
    /// → «Diciembre»), máximo 2 niveles: «2026 › Comida».
    static func nombre(ruta: [String]) -> String {
        let partes = ruta.dropFirst().map { p -> String in
            let c = Array(p)
            if c.count > 5, c[0].isNumber, c[1].isNumber, String(c[2...4]) == " · " { return String(c[5...]) }
            return p
        }
        return partes.suffix(2).joined(separator: " › ")
    }

    static func destinos(_ f: O.Foto, forma: O.Forma) -> [String] { O.rutas(f, forma: forma).map { nombre(ruta: $0) } }

    /// Lo que el Revisor cuida (un anillo): lo bonito que nunca se sugiere (OrdenarReglas.protegida, Limpieza segura). Solo
    /// lo que Vision ya miró (o una favorita o selfie): lo que aún no se mira también está protegido, pero no se sabe si es
    /// bonito.
    static func cuida(_ f: O.Foto, sobra: Bool) -> Bool {
        guard !sobra else { return false }
        if f.esFavorita || f.esSelfie { return true }
        return f.caras != nil && O.protegida(f)
    }

    /// Cuántas carpetas caben a lo ancho: 3 en el teléfono, 4 en el iPad (en 2 filas); con más, la última dice «+N».
    static func columnas(ancho: Double) -> Int { ancho < 600 ? 3 : 4 }

    struct Carpeta: Equatable {
        var nombre: String
        var total: Int
        var color: UInt32
    }

    struct Plan: Equatable {
        /// Las carpetas que se ven (de más a menos fotos).
        var carpetas: [Carpeta] = []
        /// Las que no caben (la última casilla: «+N carpetas más») y cuántas fotos llevan.
        var mas = 0
        var masTotal = 0
        /// Las primeras obras (índices de fotos): una por carpeta, una que sobra y una que se cuida, para que cada uno de
        /// Los 4 se vea trabajar al empezar.
        var primeras: [Int] = []
        var total = 0

        func indice(_ n: String) -> Int? { carpetas.firstIndex { $0.nombre == n } }
    }

    static func plan(_ fotos: [O.Foto], forma: O.Forma, sobran: Set<String>, cupo: Int) -> Plan {
        var cuenta: [String: Int] = [:], primera: [String: Int] = [:], orden: [String] = []
        var sobra = -1, cuidada = -1
        for (i, f) in fotos.enumerated() {
            for n in destinos(f, forma: forma) {
                if cuenta[n] == nil { cuenta[n] = 0; primera[n] = i; orden.append(n) }
                cuenta[n, default: 0] += 1
            }
            let s = sobran.contains(f.id)
            if sobra < 0 && s { sobra = i }
            if cuidada < 0 && cuida(f, sobra: s) { cuidada = i }
        }
        orden.sort { (cuenta[$0] ?? 0) != (cuenta[$1] ?? 0) ? (cuenta[$0] ?? 0) > (cuenta[$1] ?? 0) : $0 > $1 }
        let c = max(1, cupo)
        let visibles = orden.count > c ? Array(orden.prefix(c - 1)) : orden
        var p = Plan()
        p.total = fotos.count
        p.carpetas = visibles.map { Carpeta(nombre: $0, total: cuenta[$0] ?? 0, color: color(carpeta: $0)) }
        p.mas = orden.count - visibles.count
        p.masTotal = orden.dropFirst(visibles.count).reduce(0) { $0 + (cuenta[$1] ?? 0) }
        func pon(_ i: Int) { if i >= 0 && !p.primeras.contains(i) { p.primeras.append(i) } }
        for (x, n) in visibles.enumerated() {
            if x == 2 { pon(sobra) }
            if x == 3 { pon(cuidada) }
            pon(primera[n] ?? -1)
        }
        pon(sobra); pon(cuidada)
        return p
    }

    /// Qué foto toca en la obra k: primero las del plan; después, la que va por el avance, con un salto para que no
    /// salgan siempre vecinas.
    static func foto(plan: Plan, k: Int, avance: Double) -> Int? {
        guard plan.total > 0 else { return nil }
        if k >= 0 && k < plan.primeras.count { return plan.primeras[k] }
        let base = OrdenarRioReglas.lleno(plan.total, avance: avance)
        return (base + (max(0, k) * 7) % 37) % plan.total
    }

    // MARK: - Quién trabaja (los eventos reales de OrdenarFotos)

    /// Lo que pasa al ordenar y a quién le toca. Listo: nadie (todos a la isla).
    enum Evento: Equatable { case leer, mirar, crearCarpeta, llenarAlbum, cuidar, apartar, listo }

    static func quien(_ e: Evento) -> Oficio? {
        switch e {
        case .leer, .mirar: return .clasifica
        case .crearCarpeta: return .carpetas
        case .llenarAlbum: return .envia
        case .cuidar, .apartar: return .cuida
        case .listo: return nil
        }
    }

    /// Lo que se resalta abajo (la leyenda de Los 4) en cada fase de OrdenarFotos: leyendo, el Buscador; mirando con
    /// Vision, el Buscador y el Revisor; armando los álbumes, el Coordinador, el Navegador y el Revisor.
    static func trabajan(_ f: Fase?) -> [Oficio] {
        guard let f = f else { return [] }
        switch f {
        case .leyendo: return [.clasifica]
        case .mirando: return [.clasifica, .cuida]
        case .armando: return [.carpetas, .envia, .cuida]
        }
    }

    static func queHace(_ f: Fase) -> String {
        switch f {
        case .leyendo: return "El Buscador lee tus fotos"
        case .mirando: return "El Buscador mira de qué es cada foto y el Revisor cuida lo bonito"
        case .armando: return "El Coordinador arma las carpetas y el Navegador las llena"
        }
    }

    /// Mientras lee, solo el Buscador: lo leído va a Alma (todavía no se sabe de qué es).
    static func soloLee(_ f: Fase?) -> Bool { f == .leyendo }

    /// Si un destello está afuera: lo llamaron y siguen trabajando (o termina lo que tiene en las manos). Si no, a la isla.
    static func afuera(llamado: Bool, trabajando: Bool, ocupado: Bool) -> Bool { llamado && (trabajando || ocupado) }

    /// El parpadeo de Los 4 (veces por segundo): siempre menos de 3.
    static func parpadeo(trabaja: Bool) -> Double { trabaja ? 1.2 : 0.5 }

    // MARK: - Dónde está cada cosa

    struct P: Equatable {
        var x: Double
        var y: Double
        init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    }

    /// La escena en un lienzo de `ancho` × `alto` puntos (el origen es su esquina de arriba). `origen`: dónde empieza la
    /// escena en la pantalla (LosCuatroIslaReglas va en puntos de la pantalla); `lugar`: dónde viven Los 4.
    struct Geometria: Equatable {
        var ancho: Double
        var alto: Double
        var origen: P
        var lugar: LosCuatroIslaReglas.Lugar
        /// Adentro y afuera (Hub Decisión 062): de qué lado de la isla esperan afuera, si están adentro de la isla grande
        /// (recién terminaron) y cuánto creció la isla (0…1). Los pone EscenaOrdenar.conReposo.
        var ladoIsla: LosCuatroIslaReglas.Lado = .izquierda
        var adentro = false
        var crece = 0.0

        init(ancho: Double, alto: Double, origen: P = P(0, 150), lugar: LosCuatroIslaReglas.Lugar? = nil, almaFuera: P? = nil) {
            self.ancho = max(1, ancho)
            self.alto = max(1, alto)
            self.origen = origen
            self.lugar = lugar ?? .arriba(ancho: max(1, ancho))
            self.almaFuera = almaFuera
        }

        /// Un punto llevado adentro de la escena (a un radio de Alma del borde): si la roca está más abajo, las órdenes salen
        /// del borde más cercano a ella.
        func dentro(_ x: Double, _ y: Double) -> P {
            P(min(max(x, radio), ancho - radio), min(max(y, radio), alto - radio))
        }

        var esc: Double { ancho >= 600 ? 1.25 : 1 }
        /// El lado de la foto en la mesa.
        var lado: Double { ancho >= 600 ? 64 : 52 }
        var carreteAncho: Double { min(ancho * 0.84, 460) }
        var carreteX: Double { (ancho - carreteAncho) / 2 }
        var carreteY: Double { 6 }
        var carreteAlto: Double { 40 }
        /// Donde el Buscador lee: la mesa, bajo el carrete.
        var mesa: P { P(ancho / 2, carreteY + carreteAlto + 16 + lado / 2 + max(16, alto * 0.04)) }
        /// «Para revisar», a la derecha de la mesa.
        var revisar: P { P(ancho - min(70, ancho * 0.16) * esc, mesa.y + 4) }
        var radio: Double { min(52, max(34, min(ancho, alto) * 0.1)) }
        /// Dónde está la roca oficial (RocaAlma, abajo a la derecha de la hoja; en la escena), si está: desde ahí da las órdenes (Juan,
        /// 17-dic-2026: «siempre hay que usar la Alma Roca oficial»). nil: abajo al centro, como antes.
        var almaFuera: P? = nil
        /// Abajo al centro: el lugar de siempre (con él se reparten las filas de carpetas, esté donde esté la roca).
        var almaCentro: P { P(ancho / 2, alto - radio - 8) }
        /// Alma: desde ahí da las órdenes.
        var alma: P { almaFuera ?? almaCentro }
        var columnas: Int { OrdenarEscenaReglas.columnas(ancho: ancho) }
        /// Dos filas de carpetas; en una escena baja (menos de 420), una sola, para no tapar a Alma.
        var filas: Int { alto >= 420 ? 2 : 1 }
        var cupo: Int { columnas * filas }
        var paso: Double { min(ancho * 0.29, 150) }
        var fila0: Double { mesa.y + lado / 2 + 40 + 22 * esc + max(0, alto * 0.2 - 100) }
        var filaPaso: Double { min(130, max(70, almaCentro.y - radio - 16 - 52 - fila0)) }
        /// La gravedad de lo que se aparta (la de la web, CAE.g, suavizada para una luz).
        var gravedad: Double { 1190 * esc }

        /// El centro de la casilla i de las carpetas (2 filas).
        func casilla(_ i: Int) -> P {
            let c = i % columnas, f = i / columnas
            return P(ancho / 2 + (Double(c) - Double(columnas - 1) / 2) * paso, fila0 + Double(f) * filaPaso)
        }

        /// De dónde del carrete sale la foto de la obra k (repartidas, sin azar).
        func carrete(_ k: Int) -> Double {
            let a = (Double(k) * 0.618034).truncatingRemainder(dividingBy: 1)
            return carreteX + 20 + a * max(0, carreteAncho - 40)
        }

        /// De la pantalla a la escena y de vuelta.
        func enEscena(_ p: LosCuatroIslaReglas.P) -> P { P(p.x - origen.x, p.y - origen.y) }
        func enPantalla(_ p: P) -> LosCuatroIslaReglas.P { LosCuatroIslaReglas.P(p.x + origen.x, p.y + origen.y) }

        /// Su casa en la isla, en la escena: arriba de ella (y negativa). Siempre los 4 juntos, nunca 2 y 2. Adentro de la
        /// isla grande, casaAdentro; afuera, la fila del tamaño de los semáforos pegada a la derecha de la isla (Hub Decisión
        /// 087: LosCuatroIslaReglas.casaReposo; si no cabe, su casa de siempre del lado que toca).
        func casa(_ o: Oficio) -> P {
            if adentro, let p = LosCuatroIslaReglas.casaAdentro(o.indice, lugar, lado: ladoIsla) { return enEscena(p) }
            return enEscena(LosCuatroIslaReglas.casaReposo(o.indice, lugar, lado: ladoIsla))
        }
        /// ¿Descansan en la fila de los semáforos? (afuera y con la fila en este ancho; Hub Decisión 087)
        var enFila: Bool {
            guard !adentro, case .isla(let ap) = lugar else { return false }
            return LosCuatroIslaReglas.fila(ap) != nil
        }
        /// La isla grande (en la escena) mientras crece o está adentro; nil si no creció.
        var islaGrande: CGRect? {
            guard crece > 0.001, let r = LosCuatroIslaReglas.islaAdentro(lugar, crece: crece) else { return nil }
            return r.offsetBy(dx: -CGFloat(origen.x), dy: -CGFloat(origen.y))
        }

        /// Dónde espera cada uno cuando no tiene obra (el Coordinador pasea sobre las carpetas).
        func puesto(_ o: Oficio, reloj: Double) -> P {
            switch o {
            case .clasifica: return P(mesa.x - 70 * esc, mesa.y - 30)
            case .carpetas: return P(ancho / 2 + sin(reloj * 0.7) * paso * 0.9, fila0 - 46)
            case .envia: return P(mesa.x - 54 * esc, mesa.y + 44)
            case .cuida: return P(revisar.x - 8, revisar.y - 44)
            }
        }

        /// Con «Reducir movimiento»: quietos, en fila sobre la mesa (en su orden de Los 4).
        func puestoQuieto(_ o: Oficio) -> P {
            P(ancho / 2 + (Double(o.indice) - 1.5) * min(80, ancho * 0.2), mesa.y + 6)
        }

        /// Adonde llega la luz: arriba de su carpeta (o de la casilla «+N») o al fondo de «Para revisar».
        func destino(_ n: String, plan: Plan) -> P {
            let i = min(plan.indice(n) ?? plan.carpetas.count, cupo - 1)
            let s = casilla(i)
            return P(s.x, s.y - 12 * esc)
        }
    }

    // MARK: - Moverse con peso

    /// Un destello (o lo que se mueve con resorte).
    struct Movil: Equatable {
        var x: Double
        var y: Double
        var vx = 0.0
        var vy = 0.0
    }

    /// El resorte de Los 4 (amortiguado crítico): se mueven con peso y nunca rebotan de más.
    static let omega = 10.0
    static func resorte(_ m: inout Movil, hacia p: P, dt: Double) {
        let d = min(0.05, max(0, dt)), w = omega
        m.vx += (w * w * (p.x - m.x) - 2 * w * m.vx) * d
        m.vy += (w * w * (p.y - m.y) - 2 * w * m.vy) * d
        m.x += m.vx * d
        m.y += m.vy * d
    }

    /// Uno de Los 4 en la escena: en casa (la isla), saliendo, trabajando (con resorte) o volviendo. Salir y volver son
    /// LosCuatroIslaReglas.salir / volver (curva, escalón y tamaño de reposo a trabajo).
    struct Destello: Equatable {
        enum Modo: Equatable { case casa, sale, trabaja, vuelve }
        var modo: Modo = .casa
        var t = 0.0
        var desde = P(0, 0)
        var m = Movil(x: 0, y: 0)
        var escala = Isla.Num.reposo
        /// Desde qué tamaño vuelve y si ya se sentó una vez (la primera vez aparece en su casa; después, si su casa se
        /// mueve, viaja con el vuelo Weebo).
        var escalaDesde = 1.0
        var sentado = false
        var pos: P { P(m.x, m.y) }
        var enCasa: Bool { modo == .casa }
    }

    /// Un cuadro de un destello: afuera va (o sigue) hacia `hacia`; si no, vuelve a su casa.
    static func mover(_ d: inout Destello, _ o: Oficio, afuera: Bool, hacia: P, g: Geometria, dt: Double) {
        let i = o.indice, paso = min(0.05, max(0, dt))
        if afuera {
            if d.modo == .casa || d.modo == .vuelve { d.modo = .sale; d.t = 0 }
            if d.modo == .sale {
                d.t += paso
                let pose = Isla.salir(i, g.lugar, a: g.enPantalla(hacia), t: d.t)
                let p = g.enEscena(pose.pos)
                d.m = Movil(x: p.x, y: p.y)
                d.escala = pose.escala
                if pose.u >= 1 { d.modo = .trabaja }
            } else {
                resorte(&d.m, hacia: hacia, dt: paso)
                d.escala = 1
            }
        } else {
            if d.modo == .sale || d.modo == .trabaja { d.modo = .vuelve; d.t = 0; d.desde = d.pos; d.escalaDesde = d.escala }
            // su casa cambió de lado (o entra o sale de la isla grande): viaja hasta allá, nunca salta
            let c0 = g.casa(o)
            if d.modo == .casa && d.sentado && hypot(c0.x - d.m.x, c0.y - d.m.y) > 0.5 { d.modo = .vuelve; d.t = 0; d.desde = d.pos; d.escalaDesde = d.escala }
            if d.modo == .vuelve {
                d.t += paso
                let pose = Isla.volverA(i, desde: g.enPantalla(d.desde), a: g.enPantalla(c0), t: d.t, desdeEscala: d.escalaDesde, techo: Isla.techo(g.lugar))
                let p = g.enEscena(pose.pos)
                d.m = Movil(x: p.x, y: p.y)
                d.escala = pose.escala
                if pose.u >= 1 { d.modo = .casa }
            } else {
                d.m = Movil(x: c0.x, y: c0.y)
                d.escala = Isla.Num.reposo
                d.sentado = true
            }
        }
    }

    static func bez(_ a: P, _ c: P, _ b: P, _ u: Double) -> P {
        let v = 1 - u
        return P(v * v * a.x + 2 * v * u * c.x + u * u * b.x, v * v * a.y + 2 * v * u * c.y + u * u * b.y)
    }
    static func suave(_ u: Double) -> Double { u < 0.5 ? 4 * u * u * u : 1 - pow(-2 * u + 2, 3) / 2 }
    static func sale(_ u: Double) -> Double { 1 - pow(1 - u, 3) }
    static func apaga(_ v: Double, dt: Double, rapidez: Double = 3.5) -> Double { max(0, v - max(0, dt) * rapidez) }

    /// El contorno de una carpeta (cuerpo y pestaña), que el Coordinador recorre de 0 a 1 al dibujarla.
    static func contorno(_ s: P, esc: Double) -> [P] {
        let w = 60 * esc, h = 44 * esc, x = s.x - w / 2, y = s.y - h / 2
        return [P(x, y + h), P(x, y), P(x + w * 0.38, y), P(x + w * 0.46, y + 6 * esc), P(x + w, y + 6 * esc), P(x + w, y + h), P(x, y + h)]
    }
    static func punto(contorno pts: [P], _ p: Double) -> P {
        guard pts.count > 1 else { return pts.first ?? P(0, 0) }
        var largos: [Double] = [], total = 0.0
        for i in 1..<pts.count { let l = hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y); largos.append(l); total += l }
        var falta = min(1, max(0, p)) * total
        for j in 0..<largos.count {
            if falta <= largos[j] {
                let u = largos[j] > 0 ? falta / largos[j] : 0
                return P(pts[j].x + (pts[j + 1].x - pts[j].x) * u, pts[j].y + (pts[j + 1].y - pts[j].y) * u)
            }
            falta -= largos[j]
        }
        return pts[pts.count - 1]
    }

    // MARK: - Una obra: una foto que pasa por Los 4

    struct Obra: Equatable {
        var k: Int
        var id: String?
        var real: Bool
        var sobra: Bool
        var cuida: Bool
        /// Sus carpetas (1 o 2); vacío mientras lee (va a Alma).
        var destinos: [String]
        /// Las que el Coordinador crea con esta obra, una tras otra.
        var nuevas: [String]
        var etiqueta: String
        var color: UInt32
        var desdeX: Double
        var t = 0.0
        /// Dónde está la foto (subiendo y en la mesa), la luz y su gemela.
        var foto: P? = nil
        var luz: P? = nil
        var luz2: P? = nil
        var u1 = 0.0
        var u2 = 0.0
        /// Cuánto lleva la carpeta que se está creando (0…1), o nil.
        var crea: Double? = nil
        var creando: String? = nil
        var llego1 = false
        var llego2 = false
        var aparto = false
        var aAlma = false
        var termino: Bool { t >= OrdenarEscenaReglas.vida }
    }

    /// La etiqueta del tema bajo la mesa: «Comida · 2025», «2026 › Junio», «Captura vieja»…
    static func etiqueta(_ f: O.Foto, forma: O.Forma, sobra: Bool, motivo: O.Motivo?) -> String {
        if sobra { return motivo == .capturaVieja || f.esCaptura ? "Captura vieja" : "Repetida" }
        switch forma {
        case .anio, .anioMes: return destinos(f, forma: forma).first ?? ""
        case .anioYTipo: return O.tipo(f).album + " · " + O.album(anio: f.fecha)
        default: return destinos(f, forma: forma).first ?? O.tipo(f).album
        }
    }

    /// Lo que pasa en un cuadro de una obra (la vista lo convierte en latidos, partículas, chispas y números).
    enum Suceso: Equatable {
        case manda(Oficio)        // Alma da una orden (asiente y suelta su chispa)
        case lee                  // la foto se vuelve luz (nacen las partículas)
        case creada(String)       // el Coordinador terminó una carpeta
        case llega(String)        // el Navegador dejó la luz en su carpeta
        case aparta               // el Revisor la dejó en «Para revisar»
        case aAlma                // lo leído llegó a Alma
    }

    /// Avanza una obra `dt` segundos. Devuelve lo que pasó y, en `objetivos`, adónde va cada uno de Los 4 que la trabaja.
    static func avanzar(_ o: inout Obra, dt: Double, g: Geometria, plan: Plan, objetivos: inout [Oficio: P]) -> [Suceso] {
        var ev: [Suceso] = []
        let t0 = o.t
        o.t += max(0, dt)
        let t = o.t, tL = empiezaLee, tO = mandaEnviar
        func cruza(_ x: Double) -> Bool { t0 < x && t >= x }
        let mesa = g.mesa
        // 1) El Buscador va al carrete, sube la foto a la mesa y la lee.
        if t < tBusca {
            objetivos[.clasifica] = P(o.desdeX, g.carreteY + g.carreteAlto / 2 - 4)
        } else if t < tL {
            let u = suave((t - tBusca) / tSube)
            let p = bez(P(o.desdeX, g.carreteY + g.carreteAlto / 2), P((o.desdeX + mesa.x) / 2, g.carreteY - 10), mesa, u)
            o.foto = p
            objetivos[.clasifica] = P(p.x, p.y - g.lado * 0.62)
        } else if t < tO {
            o.foto = mesa
            objetivos[.clasifica] = P(mesa.x + cos((t - tL) * 9) * g.lado * 0.55, mesa.y - g.lado * 0.62)
        }
        // 2) Lee: nace la luz. Alma manda al Coordinador (carpeta nueva) y al Revisor (algo bonito).
        if cruza(tL) {
            ev.append(.lee)
            if !o.nuevas.isEmpty { ev.append(.manda(.carpetas)) }
            if o.cuida { ev.append(.manda(.cuida)) }
        }
        o.crea = nil; o.creando = nil
        for (j, n) in o.nuevas.enumerated() {
            let c0 = tL + Double(j) * tCrea
            if t >= c0 && t < c0 + tCrea, let i = plan.indice(n) {
                let p = (t - c0) / tCrea
                o.crea = p; o.creando = n
                objetivos[.carpetas] = punto(contorno: contorno(g.casilla(i), esc: g.esc), p)
            }
        }
        if o.cuida && t >= tL && t < tL + tCuida {
            let a = (t - tL) / tCuida * Double.pi * 2 - Double.pi / 2, r = g.lado * 0.72
            objetivos[.cuida] = P(mesa.x + cos(a) * r, mesa.y + sin(a) * r)
        }
        // 3) Alma manda a apartar (Revisor) o a enviar (Navegador).
        if cruza(tO) {
            if o.sobra { ev.append(.manda(.cuida)) } else if !o.destinos.isEmpty { ev.append(.manda(.envia)) }
        }
        if t >= tO {
            let u = min(1, (t - tO) / tEnvia)
            o.u1 = u
            if o.destinos.isEmpty {
                o.luz = bez(mesa, P(mesa.x + 30, (mesa.y + g.alma.y) / 2), P(g.alma.x, g.alma.y - g.radio * 0.8), suave(u))
                if u >= 1 && !o.aAlma { o.aAlma = true; ev.append(.aAlma) }
            } else if o.sobra {
                let arriba = P(g.revisar.x, g.revisar.y - 52)
                if t < tO + tAparta {
                    let p = bez(mesa, P((mesa.x + arriba.x) / 2, mesa.y - 60), arriba, sale((t - tO) / tAparta))
                    o.luz = p
                    objetivos[.cuida] = P(p.x, p.y - 14)
                } else {
                    // Cae con peso a «Para revisar»: se aparta, no se destruye.
                    let tc = t - tO - tAparta, suelo = g.revisar.y + 8
                    o.luz = P(arriba.x, min(suelo, arriba.y + 0.5 * g.gravedad * tc * tc))
                    if tc < 0.55 { objetivos[.cuida] = P(arriba.x - 16, arriba.y - 8) }
                    if (o.luz?.y ?? 0) >= suelo && !o.aparto { o.aparto = true; ev.append(.aparta) }
                }
            } else {
                let d = g.destino(o.destinos[0], plan: plan)
                let c = P((mesa.x + d.x) / 2, min(mesa.y, d.y) - 50)
                o.luz = bez(mesa, c, d, sale(u))
                if u < 1 { let a = bez(mesa, c, d, sale(min(1, u + 0.08))); objetivos[.envia] = P(a.x, a.y - 10) }
                if u >= 1 && !o.llego1 { o.llego1 = true; ev.append(.llega(o.destinos[0])) }
                if o.destinos.count > 1 {
                    let d2 = g.destino(o.destinos[1], plan: plan)
                    let u2 = max(0, min(1, (t - tO - tGemela) / tEnvia))
                    o.u2 = u2
                    o.luz2 = bez(mesa, P((mesa.x + d2.x) / 2 + 30, min(mesa.y, d2.y) - 70), d2, sale(u2))
                    if u2 >= 1 && !o.llego2 { o.llego2 = true; ev.append(.llega(o.destinos[1])) }
                }
            }
        }
        // Las carpetas nuevas quedan hechas al terminar su trazo.
        for (j, n) in o.nuevas.enumerated() where cruza(tL + Double(j + 1) * tCrea) { ev.append(.creada(n)) }
        return ev
    }

    /// Una obra nueva para la foto `f` (nil: todavía no hay fotos leídas: solo luz que va a Alma). `reservadas`: las carpetas
    /// que otra obra ya está creando (nunca se crea una carpeta dos veces).
    static func obra(k: Int, f: O.Foto?, forma: O.Forma, fase: Fase?, sobra: Bool, motivo: O.Motivo?, plan: Plan,
                     creadas: Set<String>, reservadas: Set<String>, g: Geometria) -> Obra {
        let lee = soloLee(fase) || f == nil
        let s = !lee && sobra
        let cu = !lee && f.map { cuida($0, sobra: s) } == true
        let dest: [String] = lee || s ? [] : Array(destinos(f!, forma: forma).prefix(2))
        let nuevas = dest.filter { !creadas.contains($0) && !reservadas.contains($0) && plan.indice($0) != nil }
        let col: UInt32 = f.map { color(O.tipo($0)) } ?? colorAnio
        return Obra(k: k, id: f?.id, real: esReal(k) && f != nil, sobra: s, cuida: cu, destinos: s ? ["__revisar"] : dest,
                    nuevas: nuevas, etiqueta: lee || f == nil ? "" : etiqueta(f!, forma: forma, sobra: s, motivo: motivo),
                    color: s ? colorSobra : col, desdeX: g.carrete(k))
    }

    // MARK: - Los puntos de luz (el blend: la foto se deshace en puntos del color de su tema)

    struct Particula: Equatable {
        var x: Double
        var y: Double
        var vx: Double
        var vy: Double
        /// Negativa: todavía no nace (nacen escalonadas mientras la foto se deshace).
        var vida: Double
        var r: Double
        var blanca: Bool
        var color: UInt32
    }

    /// Una partícula nueva dentro de la foto (a = 0…1 de azar para dónde y hacia dónde).
    static func particula(_ i: Int, de n: Int, en g: Geometria, color: UInt32, a: Double, b: Double, c: Double) -> Particula {
        let ang = a * Double.pi * 2, L = g.lado
        return Particula(x: g.mesa.x + (b - 0.5) * L, y: g.mesa.y + (c - 0.5) * L, vx: cos(ang) * 60, vy: sin(ang) * 60 - 20,
                         vida: -(Double(i) / Double(max(1, n))) * 0.35, r: 1.2 + a * 1.4, blanca: i % 4 == 0, color: color)
    }

    /// Mueve una partícula hacia la luz de la mesa; false cuando ya llegó (o se acabó su vida).
    static func mover(_ q: inout Particula, hacia p: P, dt: Double) -> Bool {
        let d = min(0.05, max(0, dt))
        q.vida += d
        let dx = p.x - q.x, dy = p.y - q.y
        q.vx += (dx * 28 - q.vx * 5.5) * d
        q.vy += (dy * 28 - q.vy * 5.5) * d
        q.x += q.vx * d
        q.y += q.vy * d
        return q.vida < 1.1 && !(q.vida > 0.45 && dx * dx + dy * dy < 9)
    }
}
