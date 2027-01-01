import Charts
import SwiftUI
import UIKit

/// Health, nativo. La portada es el 3D (Juan, 29-dic-2026: «la página principal de Health ya no va a ser la que teníamos
/// antes. Sino que va a ser el 3D», «Lo que tenemos actualmente va a permanecer, pero como opciones secundarias. Si la persona
/// quiere ver más datos… los redirige a esas pantallas»): el cubo a pantalla completa, con fondo claro y neblina, y dentro la
/// silueta en sombra (EscaneoAvatar: tu figura; si no hay, tu escaneo; si no, tu avatar estándar). Junto a ella, los
/// signos vitales, siempre los seis, con su hora o con lo que falta (SignosVitalesModelo; SaludPortadaReglas: en qué orden y si van a los
/// lados o abajo) y «Ver más datos», que abre la página de antes completa
/// (SaludMasDatos); a su lado, «Mi cuerpo» (MiCuerpoVista: las medidas del gimnasio). Aquí no hay página que baje: un dedo de
/// lado gira la silueta y nada más se mueve.
struct SaludVista: View {
    /// Dentro del inicio, cuando la cámara baja (EscenaSalud); nil en su pantalla de siempre.
    var escena: EscenaSalud? = nil
    /// Cuánto sube la figura al llegar: la pantalla entera (la escena deja libre el menú de la página).
    var viaje: CGFloat = 0
    /// En la escena: la cámara está en Body o va para allá, y sus datos ya están puestos (EscenaSalud.meta y enCuerpo).
    var enBody = false, conCuerpo = false
    /// La cuenta cambió: quien la puso la quita (en la escena lo hace EscenaSalud.corta).
    var cierra: () -> Void = {}
    @StateObject private var m = SaludModelo()
    @StateObject private var vitales = SignosVitalesModelo()
    /// La figura propia de la persona, si la trajo (CuerpoPropioModelo).
    @ObservedObject private var propia = CuerpoPropioModelo.shared
    @State private var miFigura = false
    @Environment(\.dismiss) private var cerrar
    @Environment(\.scenePhase) private var fase
    @State private var revisar: SaludPortadaReglas.Dato?
    @State private var masDatos = false
    @State private var miCuerpo = false
    @State private var detalle: Medida?
    @State private var conexion = false
    /// Alma no está al frente o la pantalla se graba: los signos se tapan con la figura.
    @State private var tapada = UIScreen.main.isCaptured
    @Environment(\.accessibilityReduceMotion) private var quieto

    var body: some View {
        GeometryReader { g in
            let s = g.safeAreaInsets, filas = SaludPortadaReglas.filas(vitales.signos(m))
            let ancho = g.size.width + s.leading + s.trailing, alto = g.size.height + s.top + s.bottom
            let alLado = SaludPortadaReglas.alLado(ancho: Double(ancho), alto: Double(alto), orilla: Double(max(s.leading, s.trailing)),
                                                    arriba: Double(s.top), abajo: Double(s.bottom),
                                                    silueta: escena != nil && ancho > alto ? SaludPortadaReglas.siluetaEscena : SaludPortadaReglas.silueta)
            let margen = CGFloat(SaludPortadaReglas.margen), columna = CGFloat(SaludPortadaReglas.columna)
            // De pie, los datos y el botón van en una franja centrada (en el iPad no se estiran de lado a lado).
            let franja = max(0, min(g.size.width - margen * 2, 560)), lado = alLado ? margen : (g.size.width - franja) / 2
            let abajo = max(s.bottom, CGFloat(SaludPortadaReglas.pie))
            let altoFilas = alLado ? 0 : CGFloat(filas.count) * CGFloat(SaludPortadaReglas.altoDato + SaludPortadaReglas.hueco)
            ZStack {
                // El cubo llena la pantalla; sus botones y su invitación se quedan dentro de lo que la portada deja libre.
                let aire = EdgeInsets(top: s.top + CGFloat(SaludPortadaReglas.firma), leading: s.leading + (alLado ? margen + columna : lado - 12),
                                      bottom: abajo + 52 + altoFilas, trailing: s.trailing + (alLado ? margen + columna : lado - 12))
                // Quien trajo su figura se ve a sí mismo; quien no, su escaneo o el avatar estándar.
                Group { if let f = propia.figura {
                    CuerpoPropioCubo(leida: f, latido: vitales.latido(m), detenido: masDatos || miCuerpo || miFigura, aire: aire,
                                    giro: enBody && !quieto ? EscenaSaludReglas.giro : 0).id(f.id)
                } else if !propia.buscando, !propia.trayendo || EscaneoModelo.despierta {   // con un escaneo en curso no se toca
                    EscaneoAvatar()
                        .aire(aire)
                        .pausa(masDatos)
                        .pausa(miCuerpo)
                } }
                .sube(escena, alto: viaje, pie: aire.bottom + 60).ignoresSafeArea()   // en este orden: la neblina se junta con la orilla de arriba del cubo, no con la de la hora
                HStack { Spacer(minLength: 0); BotonMiFigura { miFigura = true } }
                    .padding(12).padding(aire).frame(maxHeight: .infinity, alignment: .bottom).ignoresSafeArea().llega(escena, 5)
                VStack(spacing: CGFloat(SaludPortadaReglas.hueco)) {
                    firma.padding(.horizontal, margen).llega(escena, 0, siempre: true)
                    Spacer(minLength: 0)
                    if !alLado {
                        VStack(spacing: CGFloat(SaludPortadaReglas.hueco)) {
                            ForEach(filas.indices, id: \.self) { i in
                                HStack(spacing: CGFloat(SaludPortadaReglas.hueco)) { ForEach(filas[i]) { c in dato(c) } }.frame(width: franja).llega(escena, i + 1)
                            }
                        }
                        .overlay { if let escena, conCuerpo { MiCuerpoTarjetas(escena: escena, alLado: false) { abrirCuerpo() } } }
                    }
                    botones.llega(escena, 5)
                        .overlay { if let escena, conCuerpo { BotonClaro("Ver mi cuerpo") { abrirCuerpo() }.accessibilityHint("Abre todas tus medidas y tu flexibilidad").llegaCuerpo(escena, 5) } }
                        .frame(width: alLado ? max(180, min(320, g.size.width - (margen + columna + 12) * 2)) : franja)
                }
                .padding(.top, 4)
                .padding(.bottom, abajo - s.bottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // La portada no baja: con letra muy grande, las cifras se achican antes que cortarse.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                if alLado {
                    // Acostado: una columna a cada lado de la silueta, entre la firma y el borde de abajo.
                    HStack(spacing: 0) {
                        ForEach(filas.indices, id: \.self) { i in
                            if i > 0 { Spacer(minLength: 0) }
                            VStack(spacing: CGFloat(SaludPortadaReglas.hueco)) { ForEach(filas[i]) { c in dato(c) } }.frame(width: columna).llega(escena, i + 1)
                        }
                    }
                    .overlay { if let escena, conCuerpo { MiCuerpoTarjetas(escena: escena, alLado: true) { abrirCuerpo() } } }
                    .padding(.horizontal, margen)
                    .padding(.top, CGFloat(SaludPortadaReglas.firma))
                    .padding(.bottom, abajo - s.bottom)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
            }
        }
        .foregroundStyle(Tinta.tinta)
        .enSuPantalla(escena == nil)
        .modifier(CuerpoPropioTapa(tapada: $tapada))
        .onAppear { m.cargar(); vitales.leer() }
        .onAppear { if (ProcessInfo.processInfo.environment["CAPTURA"] ?? "").hasPrefix("cuenta") { DispatchQueue.main.asyncAfter(deadline: .now() + 4) { miCuerpo = true } } }
        .onChange(of: fase) { _, f in if f == .active { m.cargar() } }
        // Al frente, los signos se leen al llegar y cada minuto; detrás, nada.
        .task(id: fase) {
            guard fase == .active else { return }
            while !Task.isCancelled { vitales.leer(); try? await Task.sleep(for: .seconds(60)) }
        }
        .sheet(item: $detalle) { k in
            DetalleVista(m: m, medida: k, conectar: { detalle = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { abrirConexion() } },
                         signo: vitales.signos(m).first { $0.dato.rawValue == k.rawValue })
        }
        .alert(revisar.map { SignosVitalesReglas.revisar($0).titulo } ?? "", isPresented: Binding(get: { revisar != nil }, set: { if !$0 { revisar = nil } }), presenting: revisar) { _ in
            Button("Abrir Salud") { if let u = URL(string: "x-apple-health://") { UIApplication.shared.open(u) } }
            Button("Cerrar", role: .cancel) {}
        } message: { Text(SignosVitalesReglas.revisar($0).texto) }
        .alert("No se pudo medir", isPresented: Binding(get: { vitales.aviso != nil }, set: { if !$0 { vitales.aviso = nil } })) {
            Button("Entendido", role: .cancel) {}
        } message: { Text(vitales.aviso ?? "") }
        .fullScreenCover(isPresented: $conexion, onDismiss: { vitales.leer() }) { ConexionVista(m: m) }
        .fullScreenCover(isPresented: $masDatos) { SaludMasDatos(m: m) }
        .fullScreenCover(isPresented: $miCuerpo) { MiCuerpoVista() }
        .modifier(CuerpoPropioEnHealth(abierta: $miFigura))
        // Llegó una figura con otra pantalla encima: se baja para poder verla.
        .onChange(of: propia.trayendo) { _, t in if t { bajaTodo() } }
        // Health es solo de Juan: si la cuenta cambia, se baja todo lo suyo (SaludCuenta).
        .onReceive(NotificationCenter.default.publisher(for: .cerrarSalud)) { _ in bajaTodo(); revisar = nil; cierra() }
    }

    private func bajaTodo() { masDatos = false; miCuerpo = false; conexion = false; detalle = nil; miFigura = false }

    /// Mi cuerpo entero, su pantalla de siempre: las capturas del gimnasio, el peso y el avance viven ahí.
    private func abrirCuerpo() { Portal.shared.pasar(tono: .claro) { miCuerpo = true } }
    private func abrirConexion() { m.reiniciarConexion(); Portal.shared.pasar(tono: .claro) { conexion = true } }

    /// Abajo: «Ver más datos» y la entrada a Mi cuerpo, en el mismo renglón para no quitarle alto a la silueta.
    private var botones: some View {
        HStack(spacing: CGFloat(SaludPortadaReglas.hueco)) {
            BotonClaro("Ver más datos") { Portal.shared.pasar(tono: .claro) { masDatos = true } }
                .accessibilityHint("Abre la página de Health con todos tus datos")
            BotonClaro("Mi cuerpo") { if let escena { escena.aCuerpo() } else { abrirCuerpo() } }
                .accessibilityHint("Abre tus medidas y tu flexibilidad")
                .frame(width: 128)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
    }

    /// La firma del deck: «ALMA» cierra Health; a la derecha, dónde estás.
    private var firma: some View {
        HStack {
            Button { if let escena { escena.volver() } else { Portal.shared.pasar(tono: Navegador.tonoActual) { cerrar() } } } label: {
                HStack(spacing: 8) { Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold)); Text("ALMA").tracking(3.5) }
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Volver a Alma")
            Spacer()
            Text(enBody ? "BODY" : "HEALTH").tracking(3.5).accessibilityAddTraits(.isHeader).contentTransition(.opacity).animation(.easeInOut(duration: 0.4), value: enBody)
        }
        .font(Tipo.sans(11, .medium))
        .frame(height: CGFloat(SaludPortadaReglas.firma) - 4)
    }

    /// Un signo junto a la silueta: grande y legible, sobre vidrio para que se lea con la neblina o el cuerpo detrás. Con cifra,
    /// abre su detalle; si falta, el toque lo resuelve.
    @ViewBuilder private func dato(_ c: SignosVitalesReglas.Signo) -> some View {
        if tapada {
            Vidrio { Text("Oculto").font(Tipo.sans(14)).foregroundStyle(Tinta.suave).frame(maxWidth: .infinity, maxHeight: .infinity) }
                .frame(height: CGFloat(SaludPortadaReglas.altoDato))
                .accessibilityLabel("Signo oculto: Alma no está al frente o se graba la pantalla")
        } else {
            Vidrio { SignoVitalDentro(s: c, latido: vitales.latido(m)) }
                .frame(height: CGFloat(SaludPortadaReglas.altoDato))
                .boton { resuelve(c) }
                .disabled(c.accion == .nada)
                .accessibilityLabel(c.voz)
                .accessibilityHint(pista(c.accion))
        }
    }
    private func resuelve(_ c: SignosVitalesReglas.Signo) {
        switch c.accion {
        case .nada: break
        case .permiso: vitales.pedirPermiso { m.cargar() }
        case .anillo: abrirConexion()
        case .medir: vitales.medir(c.dato, m)
        case .revisar: revisar = c.dato
        case .detalle: detalle = Medida(rawValue: c.dato.rawValue)
        }
    }
    private func pista(_ a: SignosVitalesReglas.Accion) -> String {
        switch a {
        case .nada: return ""
        case .permiso: return "Pide el permiso de Apple Salud"
        case .anillo: return "Abre la conexión del anillo"
        case .medir: return "Lo mide con tu anillo"
        case .revisar: return "Dice cómo arreglarlo"
        case .detalle: return "Abre su detalle"
        }
    }
}

// MARK: - Piezas

enum Tinta {
    static let tinta = Color(hex: 0x2F3030)
    static let suave = Color(hex: 0x6F6867)
    static let peach = Color(hex: 0xE9826A)
    static let papel = Color(hex: 0xF7F2EC)
}

enum Tipo {
    static func serif(_ t: CGFloat, _ w: Font.Weight = .regular) -> Font { .custom("Cormorant Garamond", size: t).weight(w) }
    static func sans(_ t: CGFloat, _ w: Font.Weight = .regular) -> Font { .custom("Montserrat", size: t).weight(w) }
}

enum Formato {
    static func n(_ v: Double?, _ dec: Int = 0) -> String {
        guard let v else { return "—" }
        return dec > 0 ? String(format: "%.\(dec)f", v) : "\(Int(v.rounded()))"
    }
    static func miles(_ v: Double?) -> String {
        guard let v else { return "—" }
        let f = NumberFormatter(); f.numberStyle = .decimal; f.groupingSeparator = " "; f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v))"
    }
    static func hm(_ min: Double) -> String { let n = Int(min.rounded()); return "\(n / 60) h " + String(format: "%02d", n % 60) }
    static func hrv(_ v: Double?) -> String { guard let v else { return "HRV" }; return v < 30 ? "Baja" : v <= 60 ? "Normal" : v <= 101 ? "Buena" : "Excelente" }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// Las fotos de los capítulos viven en la app (Recursos/Salud, en WebP).
enum Foto {
    static func imagen(_ nombre: String) -> UIImage? {
        guard let p = Bundle.main.path(forResource: nombre, ofType: "webp") else { return nil }
        return UIImage(contentsOfFile: p)
    }
}

struct PosCapitulo: PreferenceKey {
    static var defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) { value.merge(nextValue()) { $1 } }
}

private struct VistoClave: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues { var visto: Bool { get { self[VistoClave.self] } set { self[VistoClave.self] = newValue } } }

/// Aparecer en orden: titular, bajada, tarjetas (sube 22 pt y aparece, 85 ms entre uno y otro).
struct Aparece: ViewModifier {
    let i: Int
    @Environment(\.visto) private var visto
    @Environment(\.accessibilityReduceMotion) private var quieto
    func body(content: Content) -> some View {
        content.opacity(visto ? 1 : 0).offset(y: visto || quieto ? 0 : 22)
            .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.9).delay(Double(i) * 0.085 + 0.12), value: visto)
    }
}
extension View {
    func aparece(_ i: Int) -> some View { modifier(Aparece(i: i)) }
    func boton(_ accion: @escaping () -> Void) -> some View {
        Button(action: { UIImpactFeedbackGenerator(style: .soft).impactOccurred(); accion() }) { self }.buttonStyle(Presion())
    }
}
struct Presion: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? 0.97 : 1).animation(.spring(response: 0.25, dampingFraction: 1), value: c.isPressed)
    }
}

/// Un capítulo: foto 9:16 arriba (se acerca despacio al llegar), texto encima y tarjetas al pie.
struct Capitulo<Arriba: View, Abajo: View>: View {
    let nombre: String, foto: String, pie: Color, ancho: CGFloat, arriba: CGFloat
    var oscuro = false
    @ViewBuilder let texto: () -> Arriba
    @ViewBuilder let tarjetas: () -> Abajo
    @State private var visto = false
    @Environment(\.accessibilityReduceMotion) private var quieto

    init(nombre: String, foto: String, pie: Color, ancho: CGFloat, arriba: CGFloat, oscuro: Bool = false,
         @ViewBuilder _ texto: @escaping () -> Arriba, @ViewBuilder tarjetas: @escaping () -> Abajo) {
        self.nombre = nombre; self.foto = foto; self.pie = pie; self.ancho = ancho; self.arriba = arriba; self.oscuro = oscuro
        self.texto = texto; self.tarjetas = tarjetas
    }

    var body: some View {
        let altoFoto = ancho * 16 / 9
        VStack(alignment: .leading, spacing: 0) {
            texto()
            Spacer(minLength: 22)
            VStack(alignment: .leading, spacing: 10) { tarjetas() }
        }
        .foregroundStyle(oscuro ? Color(hex: 0xF7F1EA) : Tinta.tinta)
        .padding(.horizontal, 24)
        .padding(.top, max(arriba, 16) + 86)
        .padding(.bottom, 36)
        .frame(width: ancho, alignment: .leading)
        .frame(minHeight: altoFoto + max(arriba, 16) + 86, alignment: .top)
        .background(alignment: .top) {
            ZStack(alignment: .bottom) {
                if let img = Foto.imagen(foto) {
                    Image(uiImage: img).resizable().scaledToFill()
                        .frame(width: ancho, height: altoFoto).clipped()
                        .scaleEffect(visto || quieto ? 1 : 1.07)
                        .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 2.6), value: visto)
                }
                LinearGradient(colors: [pie.opacity(0), pie], startPoint: .top, endPoint: .bottom).frame(height: altoFoto * 0.22)
            }
            .frame(width: ancho, height: altoFoto).clipped()
            .accessibilityHidden(true)
        }
        .background(pie)
        .environment(\.visto, visto)
        .background(GeometryReader { g in Color.clear.preference(key: PosCapitulo.self, value: [nombre: g.frame(in: .named("salud")).minY]) })
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { visto = true } }
    }
}

struct Titulo: View {
    let a: String, b: String
    init(_ a: String, _ b: String) { self.a = a; self.b = b }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(a)
            Text(b).italic()
        }
        .font(Tipo.serif(min(58, max(42, UIScreen.main.bounds.width * 0.116))))
        .lineSpacing(-4)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct Etiqueta: View {
    let t: String; var color: Color? = nil; var punto = false
    init(_ t: String, color: Color? = nil, punto: Bool = false) { self.t = t; self.color = color; self.punto = punto }
    @Environment(\.colorScheme) private var esquema
    var body: some View {
        HStack(spacing: 7) {
            if punto { Circle().fill(Tinta.peach).frame(width: 6, height: 6) }
            Text(t.uppercased()).tracking(1.7)
        }
        .font(Tipo.sans(10.5, .medium))
        .foregroundStyle(color ?? (esquema == .dark ? Color.white.opacity(0.72) : Tinta.suave))
    }
}

/// Vidrio: material translúcido con borde de luz (como las tarjetas del deck).
struct Vidrio<C: View>: View {
    var oscuro = false
    @ViewBuilder let contenido: () -> C
    init(oscuro: Bool = false, @ViewBuilder _ c: @escaping () -> C) { self.oscuro = oscuro; contenido = c }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { contenido() }
            .padding(.horizontal, 14).padding(.top, 13).padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(oscuro ? 0.03 : 0.3)))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(oscuro ? 0.2 : 0.7), lineWidth: 1))
            }
            .foregroundStyle(oscuro ? Color(hex: 0xF7F1EA) : Tinta.tinta)
            .environment(\.colorScheme, oscuro ? .dark : .light)
    }
}

struct TarjetaCifra: View {
    let et: String, valor: String; var unidad: String? = nil; var punto = false; var pie: String? = nil; var oscuro = false
    init(_ et: String, _ valor: String, _ unidad: String? = nil, punto: Bool = false, pie: String? = nil, oscuro: Bool = false) {
        self.et = et; self.valor = valor; self.unidad = unidad; self.punto = punto; self.pie = pie; self.oscuro = oscuro
    }
    var body: some View {
        Vidrio(oscuro: oscuro) {
            Etiqueta(et, punto: punto)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(valor).font(Tipo.serif(30, .medium)).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
                if let unidad, valor != "—" { Text(unidad).font(Tipo.sans(12)).opacity(0.7) }
            }.padding(.top, 4)
            if let pie { Text(pie).font(Tipo.sans(12)).opacity(0.7).padding(.top, 2) }
        }
    }
}

struct Rejilla<C: View>: View {
    let columnas: Int
    @ViewBuilder let c: () -> C
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columnas), spacing: 10) { c() }
    }
}

struct Chip: View {
    let t: String; let claro: Bool
    init(_ t: String, claro: Bool) { self.t = t; self.claro = claro }
    var body: some View {
        Text(t.uppercased()).tracking(1.5).font(Tipo.sans(11, .semibold))
            .padding(.horizontal, 16).frame(height: 38)
            .background(Capsule().fill(claro ? Tinta.tinta.opacity(0.08) : Tinta.tinta))
            .foregroundStyle(claro ? Tinta.suave : Color(hex: 0xF7F1EA))
    }
}

/// El botón del deck: píldora tinta con el punto peach.
struct Pildora: View {
    let t: String; let accion: () -> Void
    init(_ t: String, _ accion: @escaping () -> Void) { self.t = t; self.accion = accion }
    var body: some View { PildoraDibujo(t: t).boton(accion) }
}
/// Solo su dibujo, para los botones que no son nuestros (el selector de fotos del sistema).
struct PildoraDibujo: View {
    let t: String
    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(Tinta.peach).frame(width: 7, height: 7)
            Text(t.uppercased()).tracking(2.4).font(Tipo.sans(12, .semibold))
        }
        .padding(.leading, 22).padding(.trailing, 26).frame(height: 54)
        .background(Capsule().fill(Tinta.tinta)).foregroundStyle(Color(hex: 0xF7F1EA))
    }
}

struct Hipnograma: View {
    let fases: [SaludModelo.Fase]
    @Environment(\.visto) private var visto
    static let color: [String: Color] = ["p": Color(hex: 0x3F5677), "l": Color(hex: 0x7F93B0), "r": Color(hex: 0xB9C5D6), "d": Color(hex: 0xE9A58E)]
    static let alto: [String: CGFloat] = ["d": 1, "r": 0.72, "l": 0.5, "p": 0.28]
    var body: some View {
        GeometryReader { g in
            let tot = max(1, fases.reduce(0) { $0 + $1.min }), hueco = CGFloat(max(0, fases.count - 1)) * 2
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(fases) { f in
                    RoundedRectangle(cornerRadius: 2).fill(Hipnograma.color[f.c] ?? .gray)
                        .frame(width: max(1, (g.size.width - hueco) * CGFloat(f.min / tot)), height: g.size.height * (Hipnograma.alto[f.c] ?? 0.5))
                        .scaleEffect(y: visto ? 1 : 0, anchor: .bottom)
                        .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.9).delay(Double(f.id) * 0.035), value: visto)
                }
            }.frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

struct BarrasHora: View {
    let valores: [Double]
    @Environment(\.visto) private var visto
    var body: some View {
        let v = valores.isEmpty ? Array(repeating: 0.0, count: 24) : valores
        let mx = max(1, v.max() ?? 1), pico = v.firstIndex(of: v.max() ?? 0), hora = Calendar.current.component(.hour, from: Date())
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Array(v.enumerated()), id: \.offset) { i, n in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(n == 0 ? Tinta.tinta.opacity(0.16) : i == pico ? Tinta.peach : Tinta.tinta.opacity(0.82))
                        .frame(height: max(3, g.size.height * CGFloat(n / mx)))
                        .opacity(i > hora ? 0.35 : 1)
                        .scaleEffect(y: visto ? 1 : 0, anchor: .bottom)
                        .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 1).delay(Double(i) * 0.022), value: visto)
                }
            }.frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// Una línea del día (sin ejes), la del capítulo de Pulso.
struct LineaDia: View {
    let puntos: [SaludModelo.Punto]; let color: Color
    var body: some View {
        if puntos.count < 2 { Color.clear } else {
            Chart(puntos) { p in
                LineMark(x: .value("t", p.t), y: .value("v", p.v)).interpolationMethod(.catmullRom).foregroundStyle(color).lineStyle(StrokeStyle(lineWidth: 1.6))
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
            .chartYScale(domain: (puntos.map(\.v).min() ?? 0) - 3 ... (puntos.map(\.v).max() ?? 1) + 3)
        }
    }
}

struct SemanaDeporte: View {
    let ejercicios: [SaludModelo.Ejercicio]
    static let dias = ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"]
    var body: some View {
        let hoy = Calendar.current.component(.weekday, from: Date()) - 1
        var mins = Array(repeating: 0.0, count: 7)
        for e in ejercicios { mins[min(6, max(0, e.dia))] += e.min }
        let mx = max(1, mins.max() ?? 1), top = mins.firstIndex(of: mins.max() ?? 0)
        return VStack(spacing: 6) {
            GeometryReader { g in
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(0..<7, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2).fill(mins[i] == 0 ? Tinta.tinta.opacity(0.16) : i == top ? Tinta.peach : Tinta.tinta.opacity(0.82))
                            .frame(height: max(4, g.size.height * CGFloat(mins[i] / mx)))
                    }
                }.frame(maxHeight: .infinity, alignment: .bottom)
            }
            HStack { ForEach(0..<7, id: \.self) { i in Text(SemanaDeporte.dias[(hoy - 6 + i + 7) % 7]).frame(maxWidth: .infinity) } }
                .font(Tipo.sans(10)).foregroundStyle(Tinta.suave)
        }
    }
}

struct FilaSesion: View {
    let x: SaludModelo.Ejercicio
    var body: some View {
        let hoy = Calendar.current.component(.weekday, from: Date()) - 1
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(x.tipo).font(Tipo.serif(21, .medium))
                Text("\(SemanaDeporte.dias[(hoy - 6 + x.dia + 7) % 7]) · \(Int(x.min)) min").font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
            }
            Spacer()
            Text("\(Int(x.kcal))").font(Tipo.serif(21, .medium)) + Text(" kcal").font(Tipo.sans(11)).foregroundColor(Tinta.suave)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Rectangle().fill(Tinta.tinta.opacity(0.08)).frame(height: 1) }
    }
}

// MARK: - Detalle de cada medida

enum Medida: String, Identifiable {
    case sueno, ritmo, oxigeno, hrv, temperatura, pasos, deporte
    var id: String { rawValue }
}

/// Una página de datos de Health con la misma tapa de la figura (CuerpoPropioTapa): tapada, no se ve, no se toca y no se lee en voz alta.
struct SaludTapa: ViewModifier {
    @State private var tapada = UIScreen.main.isCaptured
    func body(content: Content) -> some View {
        content
            .opacity(tapada ? 0 : 1).allowsHitTesting(!tapada).accessibilityHidden(tapada)
            .overlay {
                if tapada {
                    Text("Tus datos se ocultan si sales de Alma o se graba la pantalla.").font(Tipo.sans(16)).multilineTextAlignment(.center)
                        .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity).background(Tinta.papel.ignoresSafeArea())
                }
            }
            .modifier(CuerpoPropioTapa(tapada: $tapada))
    }
}

struct DetalleVista: View {
    @ObservedObject var m: SaludModelo
    let medida: Medida
    let conectar: () -> Void
    /// El signo de la portada que se tocó: su cifra y su hora son las mismas aquí, aunque la lectura no sea de hoy.
    var signo: SignosVitalesReglas.Signo?
    @State private var anio = false

    /// La cifra de la portada con su hora, si se llegó desde ella y tiene dato.
    private var tocado: (valor: String, cuando: String)? {
        if case .cifra(let v, _, let c)? = signo?.estado { return (v, c) }
        return nil
    }

    private var info: (t1: String, t2: String, unidad: String, serie: String?, hist: String?, foto: String, dec: Int) {
        switch medida {
        case .ritmo: return ("Ritmo", " cardíaco", "lpm", "ritmo", "ritmo", "cap-pulso", 0)
        case .oxigeno: return ("Oxígeno", " en sangre", "%", "oxigeno", "oxigeno", "cap-cuerpo", 0)
        case .hrv: return ("Variabilidad", " del pulso", "ms", "hrv", "hrv", "cap-pulso", 0)
        case .temperatura: return ("Temperatura", "", "°C", "temp", nil, "cap-cuerpo", 1)
        case .sueno: return ("Tu", " noche", "", nil, "sueno", "cap-noche", 0)
        case .pasos: return ("Movi", "miento", "pasos", nil, "pasos", "cap-movimiento", 0)
        case .deporte: return ("Deporte", "", "", nil, nil, "cap-deporte", 0)
        }
    }

    var body: some View {
        let i = info
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let img = Foto.imagen(i.foto) {
                    Image(uiImage: img).resizable().scaledToFill().frame(height: 210).frame(maxWidth: .infinity).clipped()
                }
                VStack(alignment: .leading, spacing: 0) {
                    Etiqueta(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "es"))))
                    (Text(i.t1) + Text(i.t2).italic()).font(Tipo.serif(40)).padding(.top, 6)
                    contenido(i)
                }
                .padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 30)
            }
        }
        .modifier(SaludTapa())
        .foregroundStyle(Tinta.tinta)
        .background(Tinta.papel)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    @ViewBuilder private func contenido(_ i: (t1: String, t2: String, unidad: String, serie: String?, hist: String?, foto: String, dec: Int)) -> some View {
        switch medida {
        case .sueno: sueno
        case .pasos: pasos
        case .deporte: deporte
        default:
            if let k = i.serie {
                let st = m.estadisticas(k)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(m.vivo[k].map { Formato.n($0, i.dec) } ?? tocado?.valor ?? Formato.n(m.ultimo(k), i.dec)).font(Tipo.serif(64, .medium)).contentTransition(.numericText())
                    Text(i.unidad).font(Tipo.sans(15)).foregroundStyle(Tinta.suave)
                }.padding(.top, 14)
                if let tocado, m.vivo[k] == nil { Text((signo?.muneca == true ? "En la muñeca, al dormir · " : "") + tocado.cuando).font(Tipo.sans(13)).foregroundStyle(Tinta.suave) }
                GraficaDia(puntos: m.serie(k), color: medida == .ritmo ? Tinta.peach : Tinta.tinta, dec: i.dec)
                Tres([(Formato.n(st?.prom, i.dec), "Promedio"), (Formato.n(st?.min, i.dec), "Mínimo"), (Formato.n(st?.max, i.dec), "Máximo")])
                if let z = zonas(k), !z.isEmpty { Zonas(filas: z) }
            }
            if let h = i.hist { historial(h, unidad: i.unidad, dec: i.dec) }
            if medida == .ritmo || medida == .oxigeno {
                Button {
                    if m.conectado { m.medir(medida == .ritmo ? "ritmo" : "oxigeno") } else { conectar() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "heart.fill").foregroundStyle(Tinta.peach).symbolEffect(.pulse, isActive: m.midiendo != nil)
                        Text(m.midiendo != nil ? "Midiendo…" : m.conectado ? "Medir ahora" : "Conecta tu anillo").tracking(1.9)
                    }
                    .font(Tipo.sans(12, .semibold)).frame(maxWidth: .infinity).frame(height: 52)
                    .background(Capsule().fill(Tinta.tinta)).foregroundStyle(Color(hex: 0xF7F1EA))
                }
                .disabled(m.midiendo != nil).padding(.top, 18)
            }
        }
    }

    private func zonas(_ k: String) -> [(String, String, Double, Color)]? {
        let s = m.serie(k).map(\.v); guard !s.isEmpty else { return nil }
        let def: [(String, Double, Double)]
        switch k {
        case "ritmo": def = [("Calentamiento", 0, 109), ("Quema de grasa", 110, 129), ("Aeróbico", 130, 149), ("Anaeróbico", 150, 169), ("Límite", 170, 250)]
        case "oxigeno": def = [("Menos de 95 %", 0, 94), ("95–97 %", 95, 97), ("98 % o más", 98, 100)]
        case "hrv": def = [("Baja · menos de 30", 0, 29), ("Normal · 30–60", 30, 60), ("Buena · 61–101", 61, 101), ("Excelente · más de 101", 102, 400)]
        default: return nil
        }
        let tonos = [0xD9CFC3, 0xBCAE9F, 0x8F8175, 0xE9A58E, 0xE9826A].map { Color(hex: UInt32($0)) }
        return def.enumerated().map { (j: Int, z: (String, Double, Double)) -> (String, String, Double, Color) in
            let p = Double(s.filter { $0 >= z.1 && $0 <= z.2 }.count) / Double(s.count) * 100
            return (z.0, "\(Int(p.rounded())) %", p, tonos[min(tonos.count - 1, j + (def.count < 5 ? 1 : 0))])
        }
    }

    private var sueno: some View {
        Group {
            if m.sueno == nil, let tocado {
                Etiqueta("Despertaste · \(tocado.cuando)").padding(.top, 10)
                Text(tocado.valor).font(Tipo.serif(64, .medium)).padding(.top, 6)
            }
            if let s = m.sueno {
                Etiqueta("Anoche · \(tocado?.cuando ?? "\(s.inicio) – \(s.fin)")").padding(.top, 10)
                Text(tocado?.valor ?? Formato.hm(s.minutos)).font(Tipo.serif(64, .medium)).padding(.top, 6)
                let tot = max(1, s.fases.reduce(0) { $0 + $1.min })
                Zonas(filas: [("p", "Profundo"), ("l", "Ligero"), ("r", "REM"), ("d", "Despierto")].map { (c: String, n: String) -> (String, String, Double, Color) in
                    let v = m.suma(c), p = v / tot * 100
                    return (n, "\(Formato.hm(v)) · \(Int(p.rounded())) %", p, Hipnograma.color[c] ?? .gray)
                })
                Tres([("\(Int(((tot - m.suma("d")) / tot * 100).rounded())) %", "Eficiencia"), ("\(Int((m.suma("p") / tot * 100).rounded())) %", "Profundo"), ("\(Int((m.suma("r") / tot * 100).rounded())) %", "REM")])
            } else if tocado == nil {
                Text("Duerme con tu anillo o tu reloj y aquí verás tus fases y cómo descansaste.").font(Tipo.sans(15)).foregroundStyle(Tinta.suave).padding(.top, 12)
            }
            historial("sueno", unidad: "", dec: 0, horas: true)
        }
    }

    private var pasos: some View {
        Group {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(tocado?.valor ?? Formato.miles(m.pasos)).font(Tipo.serif(64, .medium))
                Text("pasos").font(Tipo.sans(15)).foregroundStyle(Tinta.suave)
            }.padding(.top, 14)
            BarrasHora(valores: m.pasosHora).frame(height: 150).padding(14).background(RoundedRectangle(cornerRadius: 20).fill(.white)).padding(.top, 14)
            Tres([(Formato.n(m.km, 1), "km"), (Formato.n(m.kcal), "kcal"), (m.pasos.map { "\(Int(min(100, $0 / 100))) %" } ?? "—", "de la meta")])
            historial("pasos", unidad: "pasos", dec: 0)
        }
    }

    private var deporte: some View {
        Group {
            Etiqueta("Últimos 7 días").padding(.top, 10)
            if m.ejercicios.isEmpty {
                Text("Aún no hay entrenamientos esta semana. Entrena con tu reloj o tu anillo y Alma los guarda aquí.").font(Tipo.sans(15)).foregroundStyle(Tinta.suave).padding(.top, 12)
            } else {
                VStack(spacing: 0) { ForEach(m.ejercicios.reversed()) { x in FilaSesion(x: x) } }
                    .padding(.horizontal, 16).padding(.vertical, 4).background(RoundedRectangle(cornerRadius: 20).fill(.white)).padding(.top, 12)
            }
        }
    }

    /// 30 días o el año (un promedio por mes).
    @ViewBuilder private func historial(_ campo: String, unidad: String, dec: Int, horas: Bool = false) -> some View {
        let h = m.historia(campo, anio: anio), con = h.compactMap { $0.valor }
        if con.count >= 2 {
            let f: (Double) -> String = { horas ? Formato.hm($0) : campo == "pasos" ? Formato.miles($0) : Formato.n($0, dec) }
            HStack {
                Etiqueta(anio ? "Tu año, mes a mes" : "Últimos 30 días")
                Spacer()
                Picker("", selection: $anio.animation(.easeInOut(duration: 0.3))) { Text("30 días").tag(false); Text("Año").tag(true) }
                    .pickerStyle(.segmented).frame(width: 150)
            }.padding(.top, 24)
            Chart(Array(h.enumerated()), id: \.offset) { i, x in
                if let v = x.valor {
                    BarMark(x: .value("fecha", x.fecha, unit: anio ? .month : .day), y: .value("v", v))
                        .foregroundStyle(i == h.count - 1 ? Tinta.peach : Tinta.tinta.opacity(0.82))
                        .cornerRadius(2)
                }
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: anio ? .month : .day, count: anio ? 3 : 10)) { _ in
                    AxisValueLabel(format: anio ? .dateTime.month(.abbreviated) : .dateTime.day().month(.abbreviated)).font(Tipo.sans(10))
                }
            }
            .environment(\.locale, Locale(identifier: "es"))
            .frame(height: 130).padding(14).background(RoundedRectangle(cornerRadius: 20).fill(.white)).padding(.top, 10)
            Tres([(f(con.reduce(0, +) / Double(con.count)), "Promedio"), (f(con.min() ?? 0), "Mínimo"), (f(con.max() ?? 0), "Máximo")])
        }
    }
}

struct GraficaDia: View {
    let puntos: [SaludModelo.Punto]; let color: Color; let dec: Int
    var body: some View {
        Group {
            if puntos.count < 2 {
                Text("Todavía no hay datos de hoy").font(Tipo.sans(14)).foregroundStyle(Tinta.suave).frame(maxWidth: .infinity).frame(height: 170)
            } else {
                Chart(puntos) { p in
                    AreaMark(x: .value("t", p.t), y: .value("v", p.v)).interpolationMethod(.catmullRom).foregroundStyle(color.opacity(0.07))
                    LineMark(x: .value("t", p.t), y: .value("v", p.v)).interpolationMethod(.catmullRom).foregroundStyle(color).lineStyle(StrokeStyle(lineWidth: 1.6))
                    if p.t == puntos.last?.t {
                        PointMark(x: .value("t", p.t), y: .value("v", p.v)).foregroundStyle(Tinta.peach).symbolSize(60)
                    }
                }
                .chartXScale(domain: 0...1440)
                .chartYScale(domain: (puntos.map(\.v).min() ?? 0) - 4 ... (puntos.map(\.v).max() ?? 1) + 4)
                .chartXAxis {
                    AxisMarks(values: [0.0, 360, 720, 1080, 1440]) { v in
                        AxisValueLabel { Text("\(Int(v.as(Double.self) ?? 0) / 60) h").font(Tipo.sans(10)) }
                    }
                }
                .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in AxisValueLabel().font(Tipo.sans(10)) } }
                .frame(height: 170)
            }
        }
        .padding(14).background(RoundedRectangle(cornerRadius: 20).fill(.white)).padding(.top, 14)
    }
}

struct Tres: View {
    let v: [(String, String)]
    init(_ v: [(String, String)]) { self.v = v }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(v.enumerated()), id: \.offset) { i, x in
                VStack(spacing: 2) { Text(x.0).font(Tipo.serif(28, .medium)); Text(x.1).font(Tipo.sans(11)).foregroundStyle(Tinta.suave) }
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                if i < v.count - 1 { Rectangle().fill(Tinta.tinta.opacity(0.07)).frame(width: 1) }
            }
        }
        .background(RoundedRectangle(cornerRadius: 20).fill(.white)).padding(.top, 12)
    }
}

struct Zonas: View {
    let filas: [(String, String, Double, Color)]
    @State private var lleno = false
    var body: some View {
        VStack(spacing: 12) {
            ForEach(Array(filas.enumerated()), id: \.offset) { _, z in
                VStack(spacing: 5) {
                    HStack { Text(z.0); Spacer(); Text(z.1).fontWeight(.semibold) }.font(Tipo.sans(13))
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Tinta.tinta.opacity(0.08))
                            Capsule().fill(z.3).frame(width: lleno ? g.size.width * CGFloat(z.2 / 100) : 0)
                        }
                    }.frame(height: 4)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20).fill(.white)).padding(.top, 12)
        .onAppear { withAnimation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 1.2).delay(0.25)) { lleno = true } }
    }
}

// MARK: - Anillo: ajustes y conexión

struct AjustesAnillo: View {
    @ObservedObject var m: SaludModelo
    @Environment(\.dismiss) private var cerrar
    @State private var nota = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let img = Foto.imagen("cap-anillo") { Image(uiImage: img).resizable().scaledToFill().frame(height: 200).frame(maxWidth: .infinity).clipped().padding(.horizontal, -24) }
                Etiqueta("Tu anillo").padding(.top, 8)
                Text(m.nombreAnillo.isEmpty ? "Anillo" : m.nombreAnillo).font(Tipo.serif(40))
                Fila("Batería", m.cargando ? "Cargando" : "Conectado") { Text(m.bateria.map { "\($0) %" } ?? "—").font(Tipo.serif(24, .medium)) }
                Fila("Medir el ritmo solo", "Lo guarda el anillo: es el mismo ajuste que en QRing") {
                    Toggle("", isOn: $m.auto).labelsHidden().tint(Tinta.tinta).onChange(of: m.auto) { _, _ in m.guardarRitmo() }
                }
                Fila("Cada", nil) {
                    Picker("", selection: $m.minutos) { ForEach([5, 10, 15, 30, 60], id: \.self) { Text("\($0) min").tag($0) } }
                        .tint(Tinta.tinta).onChange(of: m.minutos) { _, _ in m.guardarRitmo() }
                }
                HStack(spacing: 10) {
                    BotonClaro("Encontrar") { m.encontrarAnillo(); nota = "Tu anillo está parpadeando." }
                    BotonClaro("Igualar hora") { m.igualarHora(); nota = "Listo: el anillo tiene la hora del teléfono." }
                }.padding(.top, 6)
                BotonClaro("Olvidar este anillo", rojo: true) { m.olvidar(); cerrar() }
                if !nota.isEmpty { Text(nota).font(Tipo.sans(12)).foregroundStyle(Tinta.suave).frame(maxWidth: .infinity).padding(.top, 6) }
            }
            .padding(.horizontal, 24).padding(.bottom, 30)
        }
        .foregroundStyle(Tinta.tinta).background(Tinta.papel)
        .presentationDragIndicator(.visible).presentationCornerRadius(28)
    }
}

struct Fila<D: View>: View {
    let t: String; let sub: String?; @ViewBuilder let d: () -> D
    init(_ t: String, _ sub: String?, @ViewBuilder _ d: @escaping () -> D) { self.t = t; self.sub = sub; self.d = d }
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(Tipo.sans(14.5))
                if let sub { Text(sub).font(Tipo.sans(11.5)).foregroundStyle(Tinta.suave) }
            }
            Spacer(); d()
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 18).fill(.white))
    }
}

struct BotonClaro: View {
    let t: String; var rojo = false; let accion: () -> Void
    init(_ t: String, rojo: Bool = false, _ accion: @escaping () -> Void) { self.t = t; self.rojo = rojo; self.accion = accion }
    var body: some View {
        Text(t.uppercased()).tracking(1.9).font(Tipo.sans(12, .semibold))
            .frame(maxWidth: .infinity).frame(height: 52)
            .background(Capsule().fill(.white)).foregroundStyle(rojo ? Color(hex: 0xB5624E) : Tinta.tinta)
            .boton(accion)
    }
}

/// Conectar el anillo: los dibujos de línea, uno tras otro (mano → anillo con ondas → toque → Alma).
struct ConexionVista: View {
    @ObservedObject var m: SaludModelo
    @Environment(\.dismiss) private var cerrar
    @State private var onda = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { Portal.shared.pasar(tono: .claro) { cerrar() } } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40).background(Circle().fill(Tinta.tinta.opacity(0.06))) }
                Spacer()
            }
            ZStack {
                if m.pasoConexion == 1 {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().stroke(Color(hex: 0xF2B39E), lineWidth: 1).frame(width: 230, height: 230)
                            .scaleEffect(onda ? 1.55 : 0.6).opacity(onda ? 0 : 0.9)
                            .animation(.easeOut(duration: 2.6).repeatForever(autoreverses: false).delay(Double(i) * 0.85), value: onda)
                    }
                }
                lamina("linea-mano", visible: m.pasoConexion == 0)
                lamina("linea-anillo", visible: m.pasoConexion == 1 || m.pasoConexion == 2)
                lamina("linea-toque", visible: m.pasoConexion == 3)
                // UNA ROCA: la de Alma (RocaAlma), no una esfera propia; aparece cuando el anillo quedó conectado.
                RocaAlma(diametro: RocaTokens.Tam.salud)
                    .scaleEffect(m.pasoConexion == 4 ? 1 : 0.5).opacity(m.pasoConexion == 4 ? 1 : 0)
                    .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 1.2).delay(0.3), value: m.pasoConexion)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 8) {
                Text(m.textoConexion.0).font(Tipo.serif(36))
                Text(m.textoConexion.1).font(Tipo.sans(14)).foregroundStyle(Tinta.suave).multilineTextAlignment(.center)
                HStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { i in Capsule().fill(i == min(3, m.pasoConexion) ? Tinta.peach : Tinta.tinta.opacity(0.14)).frame(width: i == min(3, m.pasoConexion) ? 20 : 6, height: 6) }
                }.padding(.top, 10).animation(.easeInOut(duration: 0.4), value: m.pasoConexion)
            }
            .frame(maxWidth: 340, minHeight: 130, alignment: .top)
            VStack(spacing: 8) {
                ForEach(m.encontrados) { e in
                    HStack { Text(e.nombre).font(Tipo.serif(20, .medium)); Spacer(); Text(e.detalle).font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
                        .padding(.horizontal, 18).padding(.vertical, 15).background(RoundedRectangle(cornerRadius: 18).fill(.white))
                        .boton { m.elegir(e) }
                }
            }.frame(maxWidth: 380).padding(.top, 10)
            if m.pasoConexion == 0 || m.pasoConexion == 4 {
                Text(m.pasoConexion == 4 ? "LISTO" : "BUSCAR MI ANILLO").tracking(1.9).font(Tipo.sans(12, .semibold))
                    .frame(maxWidth: 380).frame(height: 54).background(Capsule().fill(Tinta.tinta)).foregroundStyle(Color(hex: 0xF7F1EA))
                    .boton { if m.pasoConexion == 4 { Portal.shared.pasar(tono: .claro) { cerrar() } } else { m.buscar() } }
                    .padding(.top, 14)
            }
        }
        .foregroundStyle(Tinta.tinta)
        .padding(.horizontal, 24).padding(.vertical, 18)
        .background(Color(hex: 0xFBF9F6).ignoresSafeArea())
        .onAppear { onda = true }
        .onChange(of: m.pasoConexion) { _, p in if p == 4 { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    }

    private func lamina(_ n: String, visible: Bool) -> some View {
        Group { if let img = Foto.imagen(n) { Image(uiImage: img).resizable().scaledToFit() } }
            .frame(width: min(UIScreen.main.bounds.width * 0.82, 340), height: min(UIScreen.main.bounds.width * 0.82, 340))
            .blendMode(.multiply)
            .opacity(visible ? 1 : 0).scaleEffect(visible ? 1 : 0.96)
            .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.8), value: visible)
    }
}

/// Respira con Alma (4 · 4 · 6), cuatro vueltas con la roca de Alma (la misma de todas las pantallas).
struct RespiraVista: View {
    @Environment(\.dismiss) private var cerrar
    @State private var fase = ("Inhala", "4 segundos")
    @State private var escala: CGFloat = 1
    @State private var tarea: Task<Void, Never>?
    var body: some View {
        ZStack {
            if let img = Foto.imagen("cap-respira") { Image(uiImage: img).resizable().scaledToFill().ignoresSafeArea() }
            Color(hex: 0x3C2C22, opacity: 0.28).ignoresSafeArea()
            VStack(spacing: 0) {
                // UNA ROCA: la de Alma (RocaAlma). Inhala/exhala agranda el contenedor; su pulso sigue por dentro.
                RocaAlma(diametro: RocaTokens.Tam.salud)
                    .scaleEffect(escala).padding(.bottom, 36)
                Text(fase.0).font(Tipo.serif(44)).contentTransition(.opacity)
                Text(fase.1.uppercased()).tracking(2.6).font(Tipo.sans(13)).opacity(0.85).padding(.top, 10)
            }.foregroundStyle(Color(hex: 0xFBF6F0))
            VStack {
                HStack {
                    Button { tarea?.cancel(); Portal.shared.pasar(tono: .claro) { cerrar() } } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40).background(Circle().fill(.white.opacity(0.16))).foregroundStyle(.white) }
                    Spacer()
                }
                Spacer()
            }.padding(18)
        }
        .onAppear { tarea = Task { await respirar() } }
        .onDisappear { tarea?.cancel() }
    }

    @MainActor private func respirar() async {
        let fases: [(String, String, CGFloat, Double)] = [("Inhala", "4 segundos", 1.45, 4), ("Sostén", "4 segundos", 1.45, 4), ("Exhala", "6 segundos", 1, 6)]
        for _ in 0..<4 {
            for f in fases {
                if Task.isCancelled { return }
                fase = (f.0, f.1)
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                withAnimation(.timingCurve(0.45, 0, 0.55, 1, duration: f.3)) { escala = f.2 }
                try? await Task.sleep(nanoseconds: UInt64(f.3 * 1_000_000_000))
            }
        }
        fase = ("Bien hecho", "Un minuto para ti")
        withAnimation(.easeInOut(duration: 1)) { escala = 1 }
    }
}
