import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// La isla de Alma con la app cerrada (Juan, 14-dic-2026; Hub «Isla › Avisos del día», T2): cómo se ven las Actividades en
/// vivo de Alma en la isla del iPhone (pastilla compacta, mínima y expandida al tocarla) y en la pantalla bloqueada. Qué dicen
/// lo decide ActividadReglas; las empieza y las cambia solo la app (IslaActividades.swift).
///
/// El lenguaje (referencia de Juan, sin copiar marcas ni diseños): colores vivos sobre negro con la paleta de Alma; la
/// pastilla con un ícono a la izquierda (la roca con sus ojos Λ, el disco holográfico o el símbolo del tema) y un dato a la
/// derecha (avance, ecualizador, cuenta atrás o reloj); expandida, la barra de la salida a la meta de Los 4 y la limpieza,
/// el ecualizador de barras de colores de la música y la Jam, y un botón que lleva directo a donde se actúa.
///
/// Movimiento (Apple): la isla no corre bucles propios. Se mueve al cambiar el contenido (las barras suben y bajan, el disco
/// gira un trecho, la línea entra empujando y los números cambian con su transición; cada animación dura 2 s como mucho) y
/// con los relojes del sistema (la cuenta del Moment y el tiempo de la llamada), que sí avanzan solos.
/// Alma en segundo plano (IslaFondoReglas; Juan, 16-dic-2026): a la izquierda Alma viva (la roca con su aro, un
/// ProgressView(timerInterval:) que da la vuelta solo, y su respiro en cada vuelta) y a la derecha Los 4 con su dibujo de
/// siempre (LosCuatroIsla.punto, la única pieza): en fila descansando; trabajando, girando en un círculo del tamaño de la roca
/// (la app avanza un cuarto de vuelta cada 3 s y la isla lo anima, con una estela que da la vuelta sola entre paso y paso).
/// Los controles de Alma en el Centro de control (ControlesAlma.swift) van aquí también, solo desde iOS 18.
@main
struct IslaAlmaPaquete: WidgetBundle {
    var body: some Widget {
        IslaAlmaActividad()
        if #available(iOS 18.0, *) {
            ControlesAlmaUno().body
            ControlesAlmaDos().body
        }
    }
}

struct IslaAlmaActividad: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ActividadAlma.self) { ctx in
            let e = ActividadReglas.alVer(ctx.attributes.clase, AvisoFormaReglas.enLaIsla(ctx.state, vieja: ctx.isStale, ahora: Date()), vieja: ctx.isStale)
            Group {
                // Un mensaje de Alma con la app fuera de la vista (Hub Decisión 103): el banner B en la pantalla bloqueada.
                if let av = e.aviso { AvisoBloqueada(av: AvisoFormaReglas.bloqueado(av), e: e) } else { Bloqueada(tipo: ctx.attributes.clase, e: e) }
            }
            .activityBackgroundTint(Tema.color(TemaReglas.isla, TemaReglas.islaVelo))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: e.aviso.map(AvisoFormaReglas.enlace) ?? e.enlace))
        } dynamicIsland: { ctx in
            let t = ctx.attributes.clase, e = ActividadReglas.alVer(ctx.attributes.clase, AvisoFormaReglas.enLaIsla(ctx.state, vieja: ctx.isStale, ahora: Date()), vieja: ctx.isStale)
            // Un mensaje de Alma con la app fuera de la vista: su texto va en la forma media (AvisoIsla, Hub Decisión 103).
            if let av = e.aviso { return AvisoIsla.isla(av, t, e) }
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Icono(tipo: t, e: e, lado: 36).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Dato(tipo: t, e: e, grande: true).padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    Cabeza(e: e)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Abajo(tipo: t, e: e).padding(.horizontal, 4)
                }
            } compactLeading: {
                ChicaIzquierda(tipo: t, e: e)
            } compactTrailing: {
                ChicaDerecha(tipo: t, e: e)
            } minimal: {
                Minima(tipo: t, e: e)
            }
            .widgetURL(URL(string: e.enlace))
            .keylineTint(Isla.color(e.color))
        }
    }
}

// MARK: - La forma chica (AvisoFormaReglas.chica): un ícono y una palabra que cabe entera, o Los 4

/// A la izquierda: el ícono del aviso que entra o lo de siempre (Alma, el paso del pedido, el ícono del tema).
struct ChicaIzquierda: View {
    let tipo: ActividadReglas.Tipo
    let e: ActividadReglas.Estado
    var body: some View {
        switch AvisoFormaReglas.chica(e) {
        case .aviso(let p):
            Image(systemName: AvisoFormaReglas.simbolo(p)).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Isla.acento(ActividadReglas.coral)).frame(width: 22, height: 22)
                .accessibilityHidden(true)
        case .reposo(let n):
            if tipo == .progreso {
                Dato(tipo: tipo, e: e, grande: false)
            } else if AvisoFormaReglas.conLos4(tipo) {
                Icono(tipo: tipo, e: quieto, lado: 22)
            } else {
                Icono(tipo: tipo, e: e, lado: 22).overlay(alignment: .topTrailing) { Contador(n: n).offset(x: 6, y: -4) }
            }
        }
    }
    /// El punto de «Te toca» va con Los 4 (Contador), no también en la roca.
    private var quieto: ActividadReglas.Estado { var x = e; x.teToca = false; return x }
}

/// A la derecha: la palabra del aviso que entra, o Los 4 (nunca los dos: Hub Decisión 142) con el número de pendientes.
struct ChicaDerecha: View {
    let tipo: ActividadReglas.Tipo
    let e: ActividadReglas.Estado
    var body: some View {
        switch AvisoFormaReglas.chica(e) {
        case .aviso(let p):
            Text(p.rawValue).font(.system(size: CGFloat(AvisoFormaReglas.letraPalabra), weight: .semibold)).foregroundStyle(Isla.tinta.principal)
                .lineLimit(1).fixedSize()
                .accessibilityLabel(e.aviso?.titulo ?? p.rawValue)
        case .reposo(let n):
            if AvisoFormaReglas.conLos4(tipo) {
                let k = CGFloat(AvisoFormaReglas.escalaLos4(pendientes: n))
                HStack(spacing: CGFloat(AvisoFormaReglas.aireNumero)) {
                    Los4Isla(tipo: tipo, e: e, p: .compacta)
                        .scaleEffect(k).frame(width: CGFloat(IslaFondoReglas.ancho(.compacta)) * k)
                    Contador(n: n)
                }
            } else {
                Dato(tipo: tipo, e: e, grande: false)
            }
        }
    }
}

/// Cuántas cosas esperan a Juan: un círculo coral con su número. Sin nada, no hay círculo.
struct Contador: View {
    let n: Int
    var body: some View {
        if n > 0 {
            let lado = CGFloat(AvisoFormaReglas.circuloNumero)
            Text(AvisoFormaReglas.numero(n)).font(.system(size: CGFloat(AvisoFormaReglas.letraNumero), weight: .bold).monospacedDigit())
                .foregroundStyle(Tema.tintas(sobre: ActividadReglas.coral).principal)
                .lineLimit(1).fixedSize()
                .frame(width: lado, height: lado)
                .background(Circle().fill(Isla.color(ActividadReglas.coral)))
                .contentTransition(.numericText())
                .accessibilityLabel(n == 1 ? "1 pendiente" : "\(n) pendientes")
        }
    }
}

// MARK: - Piezas

enum Isla {
    static func color(_ h: UInt32) -> Color { RocaAlma.rgb(h) }
    /// La paleta del atardecer de Alma (la del halo de la roca): las barras y el disco.
    static let paleta: [Color] = RocaAlma.atardecer
    /// La letra sobre la isla negra (TemaReglas.tintaSobre): nunca un color fijo. La suave es la de antes (blanco al 62 %).
    static let tinta = Tema.tintas(sobre: TemaReglas.isla)
    static let tenue = tinta.suave
    /// Un acento como letra o símbolo sobre la isla: el del agente si se lee; si no (un color oscuro), la letra de la isla.
    static func acento(_ h: UInt32) -> Color { Tema.acento(h, sobre: TemaReglas.isla) }
    /// Animaciones cortas (Apple: 2 s como mucho).
    static let resorte = Animation.spring(response: 0.55, dampingFraction: 0.68)
}

/// Lo de la izquierda: la roca de Alma (ojos Λ), el disco holográfico o el símbolo del tema.
struct Icono: View {
    let tipo: ActividadReglas.Tipo
    let e: ActividadReglas.Estado
    let lado: CGFloat
    var body: some View {
        switch ActividadReglas.icono(tipo) {
        case "roca":
            // La roca de siempre (una sola roca), quieta: nada encima de ella; el punto coral de «Te toca» va a su lado.
            ZStack(alignment: .topTrailing) {
                RocaAlma(diametro: lado * 0.72, fija: true)
                    .frame(width: lado, height: lado)
                if e.teToca { Circle().fill(Isla.color(ActividadReglas.coral)).frame(width: lado * 0.28, height: lado * 0.28) }
            }
        case "almaViva":
            AlmaViva(f: e.fondo, lado: lado)
        case "disco":
            DiscoHolo(giro: e.giro, lado: lado)
        case "los4uno":
            // Progreso de cada pedido (ProgresoReglas): el mini universo del de Los 4 que hace la etapa del fijado que toca.
            ChispaIsla(i: e.progreso?.actual?.rol ?? 0, radio: Double(lado) / 4.4, trabaja: !e.listo)
                .frame(width: lado, height: lado)
        default:
            Image(systemName: ActividadReglas.icono(tipo))
                .font(.system(size: lado * 0.62, weight: .semibold))
                .foregroundStyle(Isla.acento(e.color))
                .symbolRenderingMode(.hierarchical)
                .frame(width: lado, height: lado)
        }
    }
}

/// El dato de la derecha de la pastilla.
struct Dato: View {
    let tipo: ActividadReglas.Tipo
    let e: ActividadReglas.Estado
    let grande: Bool
    var body: some View {
        switch ActividadReglas.dato(tipo) {
        case .progreso:
            if e.teToca {
                Text("Te toca").font(Tema.letra(grande ? TemaReglas.cuerpo : TemaReglas.nota, .negrita)).foregroundStyle(Isla.acento(ActividadReglas.coral))
                    .lineLimit(1).minimumScaleFactor(0.8)
            } else if e.listo {
                Image(systemName: "checkmark.circle.fill").font(.system(size: grande ? 22 : 16)).foregroundStyle(Isla.acento(e.color))
            } else if grande {
                Text(ActividadReglas.textoPaso(hechos: e.hechos, total: e.total, listo: e.listo))
                    .font(Tema.letra(TemaReglas.nota, .seminegrita)).foregroundStyle(Isla.acento(e.color))
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .contentTransition(.numericText())
            } else {
                AnilloAvance(avance: ActividadReglas.avance(hechos: e.hechos, total: e.total, listo: e.listo), color: Isla.color(e.color))
                    .frame(width: 18, height: 18)
            }
        case .ecualizador:
            Ecualizador(niveles: Array(e.niveles.prefix(grande ? 7 : 4)), alto: grande ? 26 : 14, ancho: grande ? 4 : 3)
        case .cuenta:
            let ahora = Date()
            Text(timerInterval: ActividadReglas.rango(desde: ahora, hasta: e.fin ?? ahora), countsDown: true)
                .font(.system(size: grande ? 17 : 14, weight: .semibold).monospacedDigit())
                .foregroundStyle(Isla.acento(e.color))
                .multilineTextAlignment(.trailing)
                .frame(width: grande ? 56 : 42)
        case .reloj where e.listo:
            Image(systemName: "mic.slash.fill").font(.system(size: grande ? 17 : 14, weight: .semibold)).foregroundStyle(Isla.tenue)
        case .reloj:
            let desde = e.desde ?? Date()
            Text(timerInterval: desde...Date.distantFuture, countsDown: false)
                .font(.system(size: grande ? 17 : 14, weight: .semibold).monospacedDigit())
                .foregroundStyle(Isla.acento(e.color))
                .multilineTextAlignment(.trailing)
                .frame(width: grande ? 56 : 42)
        case .los4:
            Los4Isla(tipo: tipo, e: e, p: grande ? .expandida : .compacta)
        case .etapas:
            if e.listo {
                Image(systemName: "checkmark.circle.fill").font(.system(size: grande ? 22 : 16)).foregroundStyle(Isla.acento(e.color))
            } else if grande {
                Text(e.progreso?.actual?.etapa ?? "")
                    .font(Tema.letra(TemaReglas.nota, .seminegrita)).foregroundStyle(Isla.acento(e.teToca ? ActividadReglas.coral : e.color))
                    .lineLimit(1).minimumScaleFactor(0.8)
            } else {
                Text(ProgresoReglas.marcador(hechos: e.hechos, total: e.total, tramite: ProgresoReglas.actividadDeTramite(e))).font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Isla.acento(e.teToca ? ActividadReglas.coral : e.color))
                    .contentTransition(.numericText())
            }
        }
    }
}

/// La mínima (cuando hay otra app en la isla): un dato vivo, no solo un logo (HIG).
struct Minima: View {
    let tipo: ActividadReglas.Tipo
    let e: ActividadReglas.Estado
    var body: some View {
        switch ActividadReglas.dato(tipo) {
        case .cuenta:
            let ahora = Date()
            ProgressView(timerInterval: ActividadReglas.rango(desde: ahora, hasta: e.fin ?? ahora), countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                .progressViewStyle(.circular)
                .tint(Isla.color(e.color))
        case .ecualizador:
            Ecualizador(niveles: Array(e.niveles.prefix(3)), alto: 12, ancho: 3)
        case .progreso:
            if e.teToca {
                Circle().fill(Isla.color(ActividadReglas.coral)).frame(width: 12, height: 12)
            } else {
                AnilloAvance(avance: ActividadReglas.avance(hechos: e.hechos, total: e.total, listo: e.listo), color: Isla.color(e.color))
                    .frame(width: 18, height: 18)
            }
        case .reloj where tipo == .notas:
            Icono(tipo: tipo, e: e, lado: 20)
        case .reloj:
            RocaAlma(diametro: 16, fija: true).frame(width: 22, height: 22)
        case .etapas:
            Icono(tipo: tipo, e: e, lado: 20)
        case .los4:
            // Un solo círculo: Los 4 girando si trabajan; si descansan, Alma viva (IslaFondoReglas.piezas).
            if IslaFondoReglas.piezas(.minima, e.fondo?.modo ?? .reposo).derecha == .los4 {
                Los4Isla(tipo: tipo, e: e, p: .minima)
            } else {
                AlmaViva(f: e.fondo, lado: CGFloat(IslaFondoReglas.ladoAlma(.minima)))
            }
        }
    }
}

/// Arriba, al centro: quién o qué, y su línea.
struct Cabeza: View {
    let e: ActividadReglas.Estado
    var body: some View {
        VStack(spacing: 1) {
            Text(e.titulo).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(Isla.tinta.principal)
                .lineLimit(1).minimumScaleFactor(0.85)
            Text(e.linea).font(Tema.letra(TemaReglas.nota, .medio)).foregroundStyle(Isla.tenue).lineLimit(1)
                .id(e.linea)
                .transition(.push(from: .bottom))
        }
        .animation(Isla.resorte, value: e.linea)
    }
}

/// Lo de abajo de la expandida: la barra, el ecualizador o la cuenta, y el botón que lleva a donde se actúa.
struct Abajo: View {
    let tipo: ActividadReglas.Tipo
    let e: ActividadReglas.Estado
    var body: some View {
        VStack(spacing: 8) {
            switch ActividadReglas.dato(tipo) {
            case .progreso:
                Camino(tipo: tipo, e: e)
            case .ecualizador:
                HStack(alignment: .bottom, spacing: 10) {
                    Ecualizador(niveles: e.niveles, alto: 30, ancho: 6)
                    if e.gente > 0 {
                        Label("\(e.gente)", systemImage: "person.2.fill").font(Tema.letra(TemaReglas.nota, .seminegrita))
                            .foregroundStyle(Isla.tinta.principal).contentTransition(.numericText())
                    }
                    if tipo == .jam, let d = e.desde {
                        Text(timerInterval: d...Date.distantFuture, countsDown: false)
                            .font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(Isla.acento(e.color))
                            .frame(width: 52)
                    }
                }
            case .cuenta:
                let ahora = Date()
                ProgressView(timerInterval: ActividadReglas.rango(desde: ahora, hasta: e.fin ?? ahora), countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(Isla.color(e.color))
            case .reloj, .los4:
                EmptyView()
            case .etapas:
                if let p = e.progreso {
                    let r = ProgresoReglas.renglonesTramite(p.actual?.pasos ?? [], max: ProgresoReglas.renglonesMax(conBoton: boton != nil))
                    if r.isEmpty { EtapasIsla(p: p) } else { PasosTramite(renglones: r) }
                }
            }
            if tipo == .notas, !e.listo { BotonesNotas(e: e) }
            if let u = URL(string: e.enlace), let b = boton {
                Link(destination: u) {
                    // La píldora de título única: al centro, en una línea, y la letra de tintaSobre(su color), no negro fijo.
                    PildoraTitulo(texto: b, fondo: e.teToca ? ActividadReglas.coral : e.color, ancha: true, alto: 31)
                }
            }
        }
    }

    private var boton: String? {
        if e.teToca { return ProgresoReglas.actividadDeTramite(e) ? "Abrir" : "Abrir su pestaña" }
        if e.listo { return "Ver lo que hicieron" }
        switch tipo {
        case .encargo: return "Ver Los 4"
        case .moment: return "Tomar mi Moment"
        case .jam: return "Volver a Jam Studio"
        case .musica: return "Abrir la música"
        case .llamada: return "Volver a la llamada"
        case .fondo: return e.fondo?.modo == .trabajando ? "Ver Los 4" : "Volver a Alma"
        case .limpieza, .notas: return nil
        case .progreso:
            // Un trámite (Hub Decisión 124): tocar abre la hoja con todos sus pasos.
            if ProgresoReglas.atorado(e) { return "Ver qué se atoró" }
            // Con sus pasos escritos no hace falta un botón: toda la tarjeta abre la hoja.
            if ProgresoReglas.actividadDeTramite(e) { return (e.progreso?.actual?.pasos ?? []).allSatisfy { $0.t != nil } ? nil : "Ver sus pasos" }
            return "Ver su línea de tiempo"
        }
    }
}

/// Alma escuchando: «Terminar» siempre y, si las notas las pidieron hablando, «Seguir tomando notas» (NotasIntent).
struct BotonesNotas: View {
    let e: ActividadReglas.Estado
    var body: some View {
        HStack(spacing: 8) {
            if e.seguir {
                Button(intent: SeguirNotasIntent()) {
                    PildoraTitulo(texto: NotasReunionReglas.botonSeguir, fondo: e.color, estilo: TemaReglas.nota, ancha: true, alto: 34)
                }
                .buttonStyle(.plain)
            }
            Button(intent: TerminarNotasIntent()) {
                PildoraTitulo(texto: NotasReunionReglas.botonTerminar, fondo: e.seguir ? TemaReglas.blanco : e.color, estilo: TemaReglas.nota, ancha: true, alto: 34)
            }
            .buttonStyle(.plain)
        }
    }
}

/// La pantalla bloqueada (y el banner del iPad): lo mismo que la expandida, en una tarjeta negra.
struct Bloqueada: View {
    let tipo: ActividadReglas.Tipo
    let e: ActividadReglas.Estado
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Icono(tipo: tipo, e: e, lado: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.titulo).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(Isla.tinta.principal)
                        .lineLimit(1).minimumScaleFactor(0.85)
                    Text(e.linea).font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(Isla.tenue).lineLimit(2)
                        .id(e.linea).transition(.push(from: .bottom))
                }
                .animation(Isla.resorte, value: e.linea)
                Spacer(minLength: 6)
                if ProgresoReglas.actividadDeTramite(e) {
                    // Un trámite (Hub Decisión 124, B · Línea de pasos): en qué paso va ya lo dice su línea; aquí, si está fijo.
                    if e.progreso?.actual?.fijo == true {
                        Label("Fijo", systemImage: "pin.fill").font(Tema.letra(TemaReglas.nota, .seminegrita)).foregroundStyle(Isla.tenue).lineLimit(1)
                    }
                } else {
                    Dato(tipo: tipo, e: e, grande: true)
                }
            }
            if ActividadReglas.dato(tipo) != .reloj || tipo == .notas { Abajo(tipo: tipo, e: e) }
        }
        .padding(16)
        // La tarjeta es negra en modo claro y oscuro: lo que el sistema pinta solo (la barra de la cuenta) también va oscuro.
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Lo que se mueve

/// De la salida a la meta: la roca sale, la barra avanza con el color del agente y llega a la bandera. Debajo, el paso y
/// Los 4 (quién tiene el encargo abierto).
struct Camino: View {
    let tipo: ActividadReglas.Tipo
    let e: ActividadReglas.Estado
    var body: some View {
        let avance = ActividadReglas.avance(hechos: e.hechos, total: e.total, listo: e.listo)
        let c = Isla.acento(e.teToca ? ActividadReglas.coral : e.color)
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: tipo == .limpieza ? "bubbles.and.sparkles" : "circle.dotted").font(.system(size: 13, weight: .semibold)).foregroundStyle(c)
                GeometryReader { g in
                    let w = g.size.width
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.16)).frame(height: 6)
                        Capsule().fill(LinearGradient(colors: [c.opacity(0.75), c], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(6, w * avance), height: 6)
                        Circle().fill(.white).frame(width: 12, height: 12).shadow(color: c, radius: 4)
                            .offset(x: max(0, min(w - 12, w * avance - 6)))
                    }
                    .frame(height: 12)
                    .frame(maxHeight: .infinity)
                    .animation(Isla.resorte, value: avance)
                }
                .frame(height: 14)
                Image(systemName: "flag.checkered").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(e.listo ? c : Isla.tenue)
            }
            HStack {
                Text(ActividadReglas.textoPaso(hechos: e.hechos, total: e.total, listo: e.listo))
                    .font(Tema.letra(TemaReglas.nota, .seminegrita)).foregroundStyle(Isla.tenue)
                    .contentTransition(.numericText())
                Spacer()
                if !e.puntos.isEmpty {
                    // Los 4 con su pieza de siempre (ChispaIsla, quieta; Hub Decisión 136), no un punto de su color
                    HStack(spacing: -2) {
                        ForEach(Array(e.puntos.enumerated()), id: \.offset) { _, p in
                            if let k = PiezasReglas.rol(deColor: p.color) {
                                ChispaIsla(i: k, radio: 3.4, trabaja: p.on).opacity(p.on ? 1 : 0.45)
                            }
                        }
                    }
                    .animation(Isla.resorte, value: e.puntos)
                }
            }
        }
    }
}

/// La pastilla de avance (compacta y mínima): un anillo que se llena.
struct AnilloAvance: View {
    let avance: Double
    let color: Color
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.2), lineWidth: 3)
            Circle().trim(from: 0, to: max(0.04, avance)).stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(Isla.resorte, value: avance)
    }
}

/// El ecualizador: barras de colores (el atardecer de Alma) que suben y bajan en cada actualización.
struct Ecualizador: View {
    let niveles: [Double]
    let alto: CGFloat
    let ancho: CGFloat
    @Environment(\.isLuminanceReduced) private var tenue
    var body: some View {
        HStack(alignment: .center, spacing: ancho * 0.6) {
            ForEach(Array(niveles.enumerated()), id: \.offset) { i, n in
                Capsule()
                    .fill(Isla.paleta[i % Isla.paleta.count])
                    .frame(width: ancho, height: max(ancho, alto * CGFloat(tenue ? 0.3 : n)))
            }
        }
        .frame(height: alto)
        .animation(tenue ? nil : Isla.resorte, value: niveles)
    }
}

/// El disco holográfico (banco «holo», opción A): el atardecer de Alma en un disco que gira un trecho en cada actualización.
struct DiscoHolo: View {
    let giro: Double
    let lado: CGFloat
    var body: some View {
        ZStack {
            Circle().fill(AngularGradient(colors: Isla.paleta + [Isla.paleta[0]], center: .center))
            Circle().stroke(Color.white.opacity(0.35), lineWidth: 0.8).padding(lado * 0.16)
            Circle().fill(Color.black).frame(width: lado * 0.22, height: lado * 0.22)
            Circle().stroke(Color.white.opacity(0.5), lineWidth: 0.6).frame(width: lado * 0.22, height: lado * 0.22)
        }
        .rotationEffect(.degrees(giro))
        .animation(Isla.resorte, value: giro)
        .frame(width: lado, height: lado)
    }
}

// MARK: - Alma en segundo plano (IslaFondoReglas)

/// Alma viva: la roca de siempre (quieta, fija) con su aro alrededor, que da la vuelta solo con el reloj del sistema
/// (ProgressView(timerInterval:): se llena en una vuelta y se vacía en la siguiente, nunca salta), y respira un poco en cada
/// vuelta (la app manda la vuelta nueva y la isla anima el cambio). El aro va por fuera de la roca: nada encima de ella.
struct AlmaViva: View {
    let f: IslaFondoReglas.Fondo?
    let lado: CGFloat
    var body: some View {
        ZStack {
            if let f {
                ProgressView(timerInterval: ActividadReglas.rango(desde: f.aroDesde, hasta: f.aroHasta), countsDown: f.aroVacia) { EmptyView() } currentValueLabel: { EmptyView() }
                    .progressViewStyle(.circular)
                    .tint(Isla.color(ActividadReglas.coral))
                    .frame(width: lado, height: lado)
            }
            RocaAlma(diametro: lado * CGFloat(IslaFondoReglas.rocaEnLado), fija: true)
                .scaleEffect(CGFloat(IslaFondoReglas.escalaAlma(vuelta: f?.vuelta ?? 1)))
                .animation(Isla.resorte, value: f?.vuelta)
        }
        .frame(width: lado, height: lado)
        .accessibilityHidden(true)
    }
}

/// Los 4 en la isla: en fila y juntos descansando; trabajando, en círculo del tamaño de la roca de Alma, girando en su mismo
/// lugar (la caja entera gira con rotationEffect, así la isla los lleva por el arco; cada uno se contragira para que su
/// estrella quede derecha). La estela (ProgressView(timerInterval:) en el color del Coordinador) da la vuelta sola delante
/// de él, al mismo ritmo de los pasos. Dónde va cada uno y cuánto mide: IslaFondoReglas.
/// En un encargo y en el avance de un pedido, la app no manda pasos de giro: se mueven con cada avance (AvisoFormaReglas.los4).
struct Los4Isla: View {
    let tipo: ActividadReglas.Tipo
    let e: ActividadReglas.Estado
    let p: IslaFondoReglas.Presentacion
    var body: some View {
        let F = IslaFondoReglas.self
        let f = e.fondo, los4 = AvisoFormaReglas.los4(tipo, e)
        let m = los4.modo, giro = los4.giro
        let forma = F.forma(m)
        let d = CGFloat(F.diametroRoca(p))
        ZStack {
            if m == .trabajando, let a = f?.estelaDesde, let b = f?.estelaHasta {
                ProgressView(timerInterval: ActividadReglas.rango(desde: a, hasta: b), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .progressViewStyle(.circular)
                    .tint(Isla.color(LosCuatroIsla.colores[0]))
                    .frame(width: d * 1.18, height: d * 1.18)
                    .opacity(0.6)
            }
            ZStack {
                ForEach(0 ..< 4, id: \.self) { i in
                    let pos = F.posicion(i, forma, p)
                    let on = los4.encendidos[i]
                    ChispaIsla(i: i, radio: F.radio(forma, p) * (on && m == .reposo ? 1.25 : 1), trabaja: on || m == .trabajando)
                        .rotationEffect(.degrees(-giro))
                        .offset(x: CGFloat(pos.x), y: CGFloat(pos.y))
                }
            }
            .rotationEffect(.degrees(giro))
        }
        .frame(width: CGFloat(F.ancho(p)), height: CGFloat(max(F.alto(p), F.ladoAlma(p))))
        .animation(Isla.resorte, value: giro)
        .animation(Isla.resorte, value: m)
        .accessibilityHidden(true)
    }
}

/// Uno de Los 4 con la única pieza que los dibuja (LosCuatroIsla.punto, su dibujo de la app), quieto: en la isla no hay
/// reloj de animación. Descansando, con su pose de reposo (más tenue); trabajando, entero. El tamaño lo pone la caja.
struct ChispaIsla: View {
    let i: Int
    let radio: Double
    let trabaja: Bool
    var body: some View {
        Canvas { gc, size in
            let pose = trabaja ? 1.0 : 0.85
            let k = radio / (5.5 * LosCuatroIslaReglas.Num.tamano * pose)
            var g = gc
            g.translateBy(x: size.width / 2, y: size.height / 2)
            g.scaleBy(x: k, y: k)
            LosCuatroIsla.punto(&g, i, en: .zero, escala: pose)
        }
        .frame(width: CGFloat(radio * 4.4), height: CGFloat(radio * 4.4))
    }
}

/// Progreso de cada pedido (ProgresoReglas; Hub Decisión 100): los fijados, cada uno con su línea de 7 puntos. Cada punto es
/// el mini universo del de Los 4 que hace esa etapa (ChispaIsla, quieto: en la isla no hay reloj de animación); el que
/// trabaja ahora es más grande, los que vienen son un aro tenue. El que toca en la rotación va resaltado.
struct EtapasIsla: View {
    let p: ProgresoReglas.Isla
    var body: some View {
        VStack(spacing: 6) {
            ForEach(Array(p.items.enumerated()), id: \.offset) { k, it in
                HStack(spacing: 8) {
                    Text(it.corto).font(Tema.letra(TemaReglas.nota, k == p.turno ? .seminegrita : .medio))
                        .foregroundStyle(k == p.turno ? Isla.tinta.principal : Isla.tenue).lineLimit(1).frame(width: 92, alignment: .leading)
                    if let ps = it.pasos, !ps.isEmpty {
                        TramiteIsla(pasos: ps).frame(height: 16)
                    } else {
                        HStack(spacing: 0) {
                            ForEach(Array(ProgresoReglas.puntos(n: it.n, hecho: it.hecho, desvio: it.desvio).enumerated()), id: \.offset) { i, q in
                                ZStack {
                                    switch q {
                                    case .hecho: ChispaIsla(i: p.rol(i), radio: 2.2, trabaja: false)
                                    case .ahora: ChispaIsla(i: it.rol, radio: 3.6, trabaja: true)
                                    case .futuro: Circle().stroke(Isla.color(LosCuatroIsla.colores[p.rol(i)]).opacity(0.45), lineWidth: 1.2).frame(width: 6, height: 6)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .frame(height: 16)
                    }
                }
                .opacity(k == p.turno ? 1 : 0.7)
            }
        }
        .animation(Isla.resorte, value: p)
        .accessibilityElement(children: .combine)
    }
}

/// Los pasos de un trámite con sus palabras (Hub Decisión 124; Juan, 29-dic-2026, «B · Línea de pasos»): en la pantalla
/// bloqueada y al mantener la isla, en vez de la barra. Cuáles caben lo decide ProgresoReglas.renglonesTramite.
struct PasosTramite: View {
    let renglones: [ProgresoReglas.RenglonTramite]
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(renglones.enumerated()), id: \.offset) { _, r in
                HStack(spacing: 8) {
                    marca(r.punto).frame(width: 14, height: 14)
                    Text(r.texto).font(Tema.letra(TemaReglas.nota, r.ahora ? .seminegrita : .medio))
                        .foregroundStyle(r.ahora ? Isla.tinta.principal : Isla.tenue).lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(r.texto + ". " + dicho(r.punto))
            }
        }
        .animation(Isla.resorte, value: renglones)
    }
    @ViewBuilder private func marca(_ p: ProgresoReglas.PuntoTramite) -> some View {
        switch p {
        case .hecho: Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Isla.tenue)
        case .ahora(let r): ChispaIsla(i: r, radio: 3.2, trabaja: true)
        case .teToca: Circle().fill(Isla.acento(ProgresoReglas.lila)).frame(width: 9, height: 9)
        case .atorado: Image(systemName: "exclamationmark.circle.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(Isla.acento(ProgresoReglas.rojo))
        case .futuro: Circle().stroke(Isla.tenue, lineWidth: 1.2).frame(width: 8, height: 8)
        }
    }
    /// Lo que el color y la forma dicen, en palabras (VoiceOver).
    private func dicho(_ p: ProgresoReglas.PuntoTramite) -> String {
        switch p {
        case .hecho: return "Listo"
        case .ahora: return "Va en este"
        case .teToca: return "Te toca a ti"
        case .atorado: return "Atorado"
        case .futuro: return "Por venir"
        }
    }
}

/// La línea de un trámite en la isla (Hub Decisión 124; Juan, 18-dic-2026: los pasos con el mismo estilo de Progreso): un
/// punto por paso, de ProgresoReglas.puntosTramite (la única). Hecho = su mini universo chico; el que trabaja = grande;
/// te toca = lila; atorado = rojo con su aro; por venir = aro tenue.
struct TramiteIsla: View {
    let pasos: [ProgresoReglas.PasoIsla]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(ProgresoReglas.puntosTramite(pasos).enumerated()), id: \.offset) { _, q in
                ZStack {
                    switch q {
                    case .hecho(let r): ChispaIsla(i: r, radio: 2.2, trabaja: false)
                    case .ahora(let r): ChispaIsla(i: r, radio: 3.6, trabaja: true)
                    // Sobre la isla negra, el lila y el rojo van con su acento (contraste de 3:1 o más), como el número chico.
                    case .teToca: Circle().fill(Isla.acento(ProgresoReglas.lila)).frame(width: 7, height: 7)
                    case .atorado:
                        Circle().fill(Isla.acento(ProgresoReglas.rojo)).frame(width: 7, height: 7)
                            .overlay(Circle().stroke(Isla.acento(ProgresoReglas.rojo), lineWidth: 1).frame(width: 11, height: 11))
                    case .futuro(let r): Circle().stroke(Isla.color(LosCuatroIsla.colores[r]).opacity(0.45), lineWidth: 1.2).frame(width: 6, height: 6)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// Los colores en 0xRRGGBB (LosCuatroIsla los pinta así). En la app vive en Health/SaludVista.swift, que la extensión no
/// compila.
extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

// MARK: - El aviso de Alma en la isla (Hub Decisión 103, AvisoFormaReglas)

/// Fuera de la app, la notificación de Alma en la isla con la forma B que eligió Juan (17-dic-2026: «en la isla,
/// notificaciones así, arriba, y Alma va a aparecer del otro lado de la isla animada, moviéndose. Y si es posible, poner a
/// Los 4 presentes»). La chica nunca lleva la frase (24-dic-2026: «el texto no sale completo, se mira cortado»): su ícono y su
/// palabra unos segundos, y luego Los 4 con el número (ChicaIzquierda y ChicaDerecha). La media (mantenerla apretada, o la
/// pantalla bloqueada) lleva el texto a todo el ancho, con Alma viva y Los 4 arriba. Tocar abre la app en ESE mensaje.
enum AvisoIsla {
    static func isla(_ av: ActividadReglas.Aviso, _ t: ActividadReglas.Tipo, _ e: ActividadReglas.Estado) -> DynamicIsland {
        DynamicIsland {
            DynamicIslandExpandedRegion(.leading) {
                AlmaViva(f: e.fondo, lado: 30).padding(.leading, 4)
            }
            DynamicIslandExpandedRegion(.trailing) {
                AvisoLos4(rol: av.rol).frame(height: 30).padding(.trailing, 4)
            }
            DynamicIslandExpandedRegion(.bottom) {
                VStack(spacing: 6) {
                    AvisoTexto(av: av)
                    AvisoAbajo(av: av, conLos4: false)
                }
                .padding(.horizontal, 4)
            }
        } compactLeading: {
            ChicaIzquierda(tipo: t, e: e)
        } compactTrailing: {
            ChicaDerecha(tipo: t, e: e)
        } minimal: {
            if case .aviso(let p) = AvisoFormaReglas.chica(e) {
                Image(systemName: AvisoFormaReglas.simbolo(p)).font(.system(size: 17, weight: .semibold)).foregroundStyle(Isla.acento(ActividadReglas.coral))
                    .accessibilityLabel(av.titulo)
            } else {
                Minima(tipo: t, e: e)
            }
        }
        .widgetURL(URL(string: AvisoFormaReglas.enlace(av)))
        .keylineTint(Isla.color(ActividadReglas.coral))
    }
}

/// El título y la línea enteros, hasta dos renglones cada uno (AvisoFormaReglas.tituloMax y lineaMax están medidos para eso).
struct AvisoTexto: View {
    let av: ActividadReglas.Aviso
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if av.pildora || av.cuantos > 1 {
                Text("\(av.cuantos) por leer").font(Tema.letra(TemaReglas.nota, .seminegrita))
                    .foregroundStyle(Isla.acento(ActividadReglas.coral)).lineLimit(1)
            }
            Text(av.titulo).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(Isla.tinta.principal)
                .lineLimit(2).minimumScaleFactor(0.85)
                .id(av.titulo).transition(.push(from: .bottom))
            if !av.linea.isEmpty {
                Text(av.linea).font(Tema.letra(TemaReglas.nota, .medio)).foregroundStyle(Isla.tenue).lineLimit(2).minimumScaleFactor(0.9)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(Isla.resorte, value: av.titulo)
    }
}

/// Abajo de la expandida: Los 4 si es de un trámite suyo (con el que lo lleva resaltado) y el botón que abre ese mensaje.
struct AvisoAbajo: View {
    let av: ActividadReglas.Aviso
    var conLos4 = true
    var body: some View {
        VStack(spacing: 8) {
            if av.los4 && conLos4 { AvisoLos4(rol: av.rol) }
            if let u = URL(string: AvisoFormaReglas.enlace(av)) {
                Link(destination: u) {
                    PildoraTitulo(texto: av.decide ? "Decidir" : "Ver el mensaje", fondo: ActividadReglas.coral, ancha: true, alto: 31)
                }
            }
        }
    }
}

/// Los 4 con su dibujo de siempre (la única pieza, ChispaIsla → LosCuatroIsla.punto): el que lleva el trámite, entero y más
/// grande; los otros, en reposo.
struct AvisoLos4: View {
    let rol: Int?
    var body: some View {
        HStack(spacing: 10) {
            ForEach(0 ..< 4, id: \.self) { i in
                ChispaIsla(i: i, radio: rol == i ? 3.6 : 2.6, trabaja: rol == nil || rol == i)
                    .opacity(rol == nil || rol == i ? 1 : 0.7)
            }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}

/// La pantalla bloqueada con un mensaje de Alma: el banner B en una tarjeta negra (el mensaje a la izquierda, Alma viva a la
/// derecha) y, debajo, Los 4 y el botón.
struct AvisoBloqueada: View {
    let av: ActividadReglas.Aviso
    let e: ActividadReglas.Estado
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                AvisoTexto(av: av)
                AlmaViva(f: e.fondo, lado: 44)
            }
            AvisoAbajo(av: av)
        }
        .padding(16)
        .environment(\.colorScheme, .dark)
    }
}
