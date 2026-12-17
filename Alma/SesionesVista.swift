import SwiftUI
import WebKit

/// La pantalla de las Sesiones de los 4 (Juan, 12-dic-2026; banco en Alma › Pruebas):
/// · iPad: las cuatro a la vez, mosaico 2 × 2.
/// · iPhone: tarjetas que se recorren de lado, como el selector de apps; un toque la abre a pantalla completa y se vuelve
///   deslizando hacia arriba o con el botón de minimizar.
/// · Cada tarjeta: el color y el nombre del agente, en qué está, su pestaña en vivo y las últimas 5 cosas que hizo.
/// · «Te toca a ti» (pantalla privada): Juan lo hace en la pestaña y toca «Listo». «¿Borro…?»: Sí o No de Juan.
struct SesionesVista: View {
    @ObservedObject private var agentes = SesionesAgentes.shared
    @Environment(\.dismiss) private var cerrar
    @State private var abierta: SesionesReglas.Rol?
    @State private var arrastre: CGFloat = 0
    @State private var borrar: SesionesReglas.Rol?
    @State private var vaciar = false
    @State private var bandeja = Bandeja.shared.archivos.count
    private var disposicion: SesionesReglas.Disposicion { SesionesReglas.disposicion(esPad: UIDevice.current.userInterfaceIdiom == .pad) }

    var body: some View {
        ZStack {
            Color.almaFondo.ignoresSafeArea()
            if let rol = abierta { completa(rol) } else {
                VStack(spacing: 10) {
                    arriba
                    if disposicion == .mosaico { mosaico } else { tarjetas }
                }
                .padding(.horizontal, 16)
            }
        }
        .onAppear { agentes.refrescar(); TeToca.shared.panelAbierto = true }
        .onDisappear {
            for t in agentes.pestanas.values where t.lugar == .completa { t.ir(.tarjeta) }
            TeToca.shared.panelAbierto = false   // «Te toca a ti» vuelve a salir como ventanita fuera de esta pantalla
        }
        .onReceive(NotificationCenter.default.publisher(for: Bandeja.cambio)) { _ in bandeja = Bandeja.shared.archivos.count }
        .confirmationDialog("¿Borrar la sesión de las pestañas?", isPresented: Binding(get: { borrar != nil }, set: { if !$0 { borrar = nil } }), titleVisibility: .visible) {
            Button("Borrar la sesión", role: .destructive) { if let r = borrar { agentes.pestana(r)?.borrarSesion {} }; borrar = nil }
        } message: { Text("Las pestañas de Alma comparten la sesión: se olvidan los inicios de sesión de todas (tendrás que volver a entrar una vez).") }
        .confirmationDialog("¿Vaciar la bandeja del aparato?", isPresented: $vaciar, titleVisibility: .visible) {
            Button("Vaciar bandeja", role: .destructive) { Bandeja.shared.vaciar() }
        } message: { Text("Se borran los archivos que bajaron las pestañas (se vacía sola a las 24 h).") }
    }

    // MARK: - Arriba: el turno y la bandeja

    private var arriba: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Los 4").font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.almaTinta)
                Text(SesionesReglas.textoConexion(agentes.conexion, trabajando: agentes.vista["trabajando"] as? String ?? "", error: agentes.errorHub))
                    .font(.system(size: 13)).foregroundStyle(Color.almaTinta.opacity(0.65)).lineLimit(1)
            }
            Spacer()
            Button { vaciar = true } label: {
                Label("\(bandeja)", systemImage: "tray.full").font(.system(size: 14, weight: .medium))
                    .padding(.horizontal, 12).padding(.vertical, 8).background(Capsule().fill(Color.white.opacity(0.7)))
            }
            .disabled(bandeja == 0).accessibilityLabel("Bandeja del aparato: \(bandeja) archivos")
            Button { cerrar() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).frame(width: 36, height: 36).background(Circle().fill(Color.white.opacity(0.7)))
            }
            .accessibilityLabel("Cerrar")
        }
        .foregroundStyle(Color.almaTinta)
        .padding(.top, 8)
    }

    // MARK: - iPad: mosaico 2 × 2

    private var mosaico: some View {
        let columnas = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return GeometryReader { g in
            LazyVGrid(columns: columnas, spacing: 12) {
                ForEach(SesionesReglas.Rol.allCases) { rol in
                    tarjeta(rol).frame(height: max(220, (g.size.height - 12) / 2))
                        .onTapGesture { abrir(rol) }
                }
            }
        }
        .padding(.bottom, 12)
    }

    // MARK: - iPhone: tarjetas tipo selector de apps

    private var tarjetas: some View {
        TabView {
            ForEach(SesionesReglas.Rol.allCases) { rol in
                tarjeta(rol).padding(.horizontal, 6).padding(.bottom, 34)
                    .onTapGesture { abrir(rol) }
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
    }

    private func abrir(_ rol: SesionesReglas.Rol) {
        agentes.pestana(rol)?.ir(.completa)   // la pestaña viva pasa a la pantalla completa (y solo ahí se toca)
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { arrastre = 0; abierta = rol }
    }
    private func minimizar() {
        if let r = abierta { agentes.pestanas[r]?.ir(.tarjeta) }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { abierta = nil; arrastre = 0 }
    }

    // MARK: - Una tarjeta

    private func datos(_ rol: SesionesReglas.Rol) -> [String: Any] {
        ((agentes.vista["agentes"] as? [[String: Any]]) ?? []).first { ($0["rol"] as? String) == rol.rawValue } ?? [:]
    }

    @ViewBuilder
    private func tarjeta(_ rol: SesionesReglas.Rol) -> some View {
        let d = datos(rol)
        VStack(alignment: .leading, spacing: 8) {
            cabeza(rol, d)
            ZStack {
                if let tab = agentes.pestana(rol) {
                    PestanaViva(tab: tab, lugar: .tarjeta).allowsHitTesting(false)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.6))
                        .overlay(Text((d["paso"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Reparte el trabajo a los otros tres")
                            .font(.system(size: 15)).foregroundStyle(Color.almaTinta.opacity(0.75)).multilineTextAlignment(.center).padding(16))
                }
                avisos(rol, d, chico: true)
            }
            historia(rol, d, chico: true)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(color(rol).opacity(0.55), lineWidth: 1.5))
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(rol.nombre)
    }

    private func color(_ rol: SesionesReglas.Rol) -> Color {
        let h = rol.colorHex
        return Color(red: Double((h >> 16) & 0xFF) / 255, green: Double((h >> 8) & 0xFF) / 255, blue: Double(h & 0xFF) / 255)
    }

    private func cabeza(_ rol: SesionesReglas.Rol, _ d: [String: Any]) -> some View {
        let estado = SesionesReglas.estado(d["estado"] as? String ?? "", espera: d["espera"] as? String ?? "", pausa: d["pausa"] is [String: Any] || agentes.pestanas[rol]?.privada != nil)
        let sitio = (d["sitio"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (rol.pasos.isEmpty ? "Sin pestaña" : "Pestaña en blanco")
        return HStack(spacing: 8) {
            ChispaCuatro(rol: rol, lado: 18)
            Text(rol.nombre).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.almaTinta)
            Text(sitio).font(.system(size: 13)).foregroundStyle(Color.almaTinta.opacity(0.6)).lineLimit(1)
            Spacer(minLength: 4)
            Text(estado).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(color(rol).opacity(0.22))).foregroundStyle(Color.almaTinta)
            // «Reiniciar» (Hub Decisión 081): guarda lo que tenía, su pestaña va a la Base y su carril queda libre.
            if SesionesReglas.puedeReiniciar(rol, estado: d["estado"] as? String ?? "") {
                Button { agentes.reiniciar(rol) } label: {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 13, weight: .semibold)).frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white.opacity(0.8))).foregroundStyle(Color.almaTinta)
                }
                .accessibilityLabel("Reiniciar a \(rol.nombre)")
            }
        }
    }

    /// La historia del agente (Juan, 13-dic-2026): arriba una sola fila «Ahora» (necesita tu sí · te toca · lo que hace ·
    /// libre) y debajo «Lo que hizo», del más nuevo al más viejo, con la hora de reloj y la marca «Último» en el primero,
    /// unidos por una línea de puntos. Las reglas: SesionesReglas.ahora y SesionesReglas.lineaDeTiempo (las mismas de Los 4).
    private func historia(_ rol: SesionesReglas.Rol, _ d: [String: Any], chico: Bool) -> some View {
        let h = SesionesReglas.hist(d["hist"])
        let ultimoTs = max(h.map { $0.ts }.max() ?? 0, ((d["ultimo"] as? [String: Any])?["ts"] as? NSNumber)?.doubleValue ?? 0)
        let ahora = SesionesReglas.ahora(pide: (d["pide"] as? [String: Any]).map { $0["que"] as? String ?? "" },
                                         pausa: pausaTexto(rol, d), paso: d["paso"] as? String ?? "",
                                         trabajando: (d["estado"] as? String) == "trabajando" || (d["corriendo"] as? Bool) == true,
                                         ultimo: ultimoTs > 0 ? ultimoTs : nil)
        let filas = SesionesReglas.lineaDeTiempo(h)
        let letra: CGFloat = chico ? 12 : 13
        return VStack(alignment: .leading, spacing: chico ? 6 : 8) {
            FilaAhoraVista(fila: ahora, color: color(rol), letra: letra + 1)
                .accessibilitySortPriority(2)   // la fila Ahora se lee primero
            VStack(alignment: .leading, spacing: 0) {
                Text(SesionesReglas.tituloHistoria).font(.system(size: letra - 1, weight: .semibold))
                    .foregroundStyle(Color.almaTinta.opacity(0.5)).padding(.bottom, 2)
                    .accessibilityAddTraits(.isHeader)
                if filas.isEmpty {
                    Text(SesionesReglas.sinHistoria).font(.system(size: letra)).foregroundStyle(Color.almaTinta.opacity(0.5))
                }
                ForEach(Array(filas.enumerated()), id: \.offset) { i, f in
                    FilaHecha(paso: f, arriba: i > 0, abajo: i < filas.count - 1, letra: letra)
                }
            }
            .accessibilityElement(children: .contain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// El aviso de «te toca a ti»: el del Hub o, si no, lo que ve la pestaña de este aparato, con la frase del modo enfoque
    /// (EnfoqueReglas.frase: la misma del Hub y de Safari).
    private func pausaTexto(_ rol: SesionesReglas.Rol, _ d: [String: Any]) -> String? {
        let tab = agentes.pestanas[rol]
        let local = (tab?.privada?.rawValue ?? tab?.deJuan).flatMap(EnfoqueReglas.Motivo.init(rawValue:))
            .map { EnfoqueReglas.frase($0, sitio: SesionesReglas.sitio(tab?.direccion ?? "")) + "." }
        return (d["pausa"] as? [String: Any])?["aviso"] as? String ?? local
    }

    /// «Te toca a ti» y «¿Borro…?» encima de la pestaña.
    @ViewBuilder
    private func avisos(_ rol: SesionesReglas.Rol, _ d: [String: Any], chico: Bool) -> some View {
        let pausa = pausaTexto(rol, d)
        let pide = d["pide"] as? [String: Any]
        VStack {
            Spacer()
            if let pausa {
                aviso(color: .almaCoral) {
                    Text("Te toca a ti").font(.system(size: 14, weight: .semibold))
                    Text(pausa + (chico ? " Toca para abrir la pestaña." : " Los agentes no miran.")).font(.system(size: 13))
                    if !chico { Button("Listo, sigue") { agentes.listo(rol) }.buttonStyle(.borderedProminent).tint(Tema.color(TemaReglas.rellenoConLetra(TemaReglas.coral))) }
                }
            } else if let pide {
                let n = { (k: String) in (pide[k] as? NSNumber)?.intValue ?? 0 }
                aviso(color: color(rol)) {
                    Text("¿Le doy permiso?").font(.system(size: 14, weight: .semibold))
                    Text((pide["que"] as? String ?? "") + ((pide["anuncio"] as? String).map { " · " + $0 } ?? "")).font(.system(size: 13))
                    if n("borrar") > 0 { Text("Borra \(n("borrar")) viejas · ya quedaron \(n("nuevas")) nuevas").font(.system(size: 13, weight: .medium)) }
                    PermisoBotones(si: { agentes.permiso(rol, si: true) }, no: { agentes.permiso(rol, si: false) })
                }
            }
        }
        .padding(8)
    }
    private func aviso<C: View>(color: Color, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6, content: c)
            .foregroundStyle(Color.almaTinta)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.96)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(color.opacity(0.7), lineWidth: 1.5))
            // Fondo claro fijo: con el iPhone en modo oscuro el vidrio del sistema se oscurecía y la letra tinta no se leía
            // (Juan, 13-dic-2026: «no logra leer el permiso»).
            .environment(\.colorScheme, .light)
    }

    // MARK: - A pantalla completa

    private func completa(_ rol: SesionesReglas.Rol) -> some View {
        let d = datos(rol)
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                cabeza(rol, d)
                if !rol.pasos.isEmpty {
                    Menu {
                        Button("Borrar la sesión", role: .destructive) { borrar = rol }
                    } label: { Image(systemName: "ellipsis.circle").font(.system(size: 20)) }
                }
                Button { minimizar() } label: {
                    Image(systemName: "rectangle.on.rectangle").font(.system(size: 17, weight: .semibold)).frame(width: 36, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.7)))
                }
                .accessibilityLabel("Minimizar")
            }
            .foregroundStyle(Color.almaTinta)
            ZStack {
                if let tab = agentes.pestana(rol) {
                    PestanaViva(tab: tab, lugar: .completa).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .onAppear { tab.recuperar(hub: d["url"] as? String) }
                } else {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.6))
                        .overlay(Text("El Coordinador no navega: reparte el trabajo y junta lo que entregan los otros tres.")
                            .font(.system(size: 16)).multilineTextAlignment(.center).padding(24).foregroundStyle(Color.almaTinta.opacity(0.75)))
                }
                avisos(rol, d, chico: false)
            }
            historia(rol, d, chico: false)
            // La agarradera: deslizar hacia arriba minimiza (como el selector de apps).
            Capsule().fill(Color.almaTinta.opacity(0.35)).frame(width: 120, height: 5).padding(.vertical, 8)
                .frame(maxWidth: .infinity).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 8)
                    .onChanged { v in arrastre = min(0, v.translation.height) }
                    .onEnded { v in
                        let vel = v.predictedEndTranslation.height - v.translation.height
                        if SesionesReglas.minimiza(arrastre: Double(v.translation.height), velocidad: Double(vel) * 4) { minimizar() }
                        else { withAnimation(.spring()) { arrastre = 0 } }
                    })
                .accessibilityLabel("Desliza hacia arriba para minimizar")
        }
        .padding(.horizontal, 16).padding(.top, 8)
        .scaleEffect(1 + max(-0.12, arrastre / 1500), anchor: .bottom)
        .offset(y: arrastre / 3)
        .transition(.scale(scale: 0.86).combined(with: .opacity))
    }
}

/// La fila «Ahora» de un agente: una sola, bien marcada. Necesita tu sí o te toca a ti: en coral; trabajando: un punto
/// que late suave (quieto si el aparato pide menos movimiento); libre: tenue.
struct FilaAhoraVista: View {
    let fila: SesionesReglas.FilaAhora
    let color: Color
    let letra: CGFloat
    private var deJuan: Bool { fila.tipo == .permiso || fila.tipo == .teToca }
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            ZStack {
                if fila.tipo == .trabaja {
                    PuntoQueLate(color: color)
                } else if deJuan {
                    Image(systemName: fila.tipo == .permiso ? "hand.raised.fill" : "person.fill")
                        .font(.system(size: letra - 2, weight: .semibold)).foregroundStyle(Color.almaCoral)
                } else {
                    Circle().stroke(Color.almaTinta.opacity(0.4), lineWidth: 1.2).frame(width: 8, height: 8)
                }
            }
            .frame(width: 16, height: 16)
            Text(fila.texto).font(.system(size: letra, weight: fila.tipo == .libre ? .regular : .semibold))
                .foregroundStyle(Color.almaTinta.opacity(fila.tipo == .libre ? 0.6 : 1)).lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(deJuan ? Color.almaCoral.opacity(0.16) : Color.white.opacity(fila.tipo == .libre ? 0.45 : 0.85)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(deJuan ? Color.almaCoral.opacity(0.75) : color.opacity(fila.tipo == .trabaja ? 0.6 : 0.25), lineWidth: deJuan ? 1.5 : 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(fila.texto)
    }
}

/// El punto de «Ahora: …»: un halo que crece y se apaga cada 1,6 s; quieto si el aparato pide menos movimiento.
struct PuntoQueLate: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var late = false
    var body: some View {
        ZStack {
            Circle().fill(color.opacity(0.35)).frame(width: 14, height: 14)
                .scaleEffect(quieto ? 1 : (late ? 1.3 : 0.6)).opacity(quieto ? 0.5 : (late ? 0 : 0.9))
            Circle().fill(color).frame(width: 8, height: 8).overlay(Circle().stroke(Color.almaTinta.opacity(0.25), lineWidth: 0.5))
        }
        .onAppear {
            guard !quieto else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { late = true }
        }
    }
}

/// Un paso de «Lo que hizo»: la hora a la izquierda, el riel de puntos y el texto. El de arriba lleva «Último» y tinta fuerte.
struct FilaHecha: View {
    let paso: SesionesReglas.PasoHecho
    let arriba: Bool
    let abajo: Bool
    let letra: CGFloat
    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Text(paso.hora).font(.system(size: letra - 1, weight: paso.esUltimo ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(Color.almaTinta.opacity(paso.esUltimo ? 0.9 : 0.5)).lineLimit(1)
                .frame(width: letra * 6, alignment: .leading)
            ZStack {
                Riel(arriba: arriba, abajo: abajo).stroke(Color.almaTinta.opacity(0.3), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [1, 3]))
                Circle().fill(paso.esUltimo ? Color.almaTinta : Color.almaFondo).frame(width: 6, height: 6)
                    .overlay(Circle().stroke(Color.almaTinta.opacity(paso.esUltimo ? 0 : 0.4), lineWidth: 1))
            }
            .frame(width: 10)
            if paso.esUltimo {
                Text(SesionesReglas.marcaUltimo).font(.system(size: letra - 2, weight: .semibold)).foregroundStyle(Color.almaTinta)
                    .padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(Color.almaTinta.opacity(0.1)))
            }
            Text(paso.texto).font(.system(size: letra, weight: paso.esUltimo ? .medium : .regular))
                .foregroundStyle(Color.almaTinta.opacity(paso.esUltimo ? 0.95 : 0.55)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((paso.esUltimo ? SesionesReglas.marcaUltimo + ", " : "") + (paso.hora.isEmpty ? "" : paso.hora + ": ") + paso.texto)
    }
}

/// El riel vertical de puntos que une los pasos: media línea hacia arriba y media hacia abajo (sin cola en los extremos).
struct Riel: Shape {
    let arriba: Bool
    let abajo: Bool
    func path(in r: CGRect) -> Path {
        var p = Path()
        if arriba { p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.midY)) }
        if abajo { p.move(to: CGPoint(x: r.midX, y: r.midY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY)) }
        return p
    }
}

/// La pestaña viva de un agente en un lugar (tarjeta o pantalla completa) y, si está en blanco, lo dice.
struct PestanaViva: View {
    @ObservedObject var tab: PestanaAgente
    let lugar: SesionesReglas.Lugar
    var body: some View {
        ZStack {
            WebDeAgente(tab: tab, lugar: lugar)
            if tab.enBlanco {
                VStack(spacing: 6) {
                    if tab.cargando { ProgressView() }
                    Text(tab.cargando ? "Abriendo la pestaña…" : "Pestaña en blanco: el agente todavía no abrió nada aquí.")
                        .font(.system(size: 14)).foregroundStyle(Color.almaTinta.opacity(0.6)).multilineTextAlignment(.center)
                }
                .padding(16).allowsHitTesting(false)
            }
        }
    }
}

/// La pestaña de un agente dentro de SwiftUI. El mismo WKWebView vive en una sola vista a la vez y el lugar lo decide la
/// pestaña (PestanaAgente.ir, SesionesReglas.dondeVive): este contenedor nunca se lo quita a otro. Antes, la tarjeta que se
/// iba se lo llevaba de vuelta y la pantalla completa quedaba en blanco y sin nada que tocar (Juan, 13-dic-2026).
struct WebDeAgente: UIViewRepresentable {
    let tab: PestanaAgente
    let lugar: SesionesReglas.Lugar
    func makeUIView(context: Context) -> CasaDeWeb {
        let v = CasaDeWeb(); v.backgroundColor = .white; v.clipsToBounds = true
        v.tab = tab; v.lugar = lugar
        return v
    }
    func updateUIView(_ v: CasaDeWeb, context: Context) { v.tab = tab; v.lugar = lugar; tab.casa(v, en: lugar) }
    static func dismantleUIView(_ v: CasaDeWeb, coordinator: ()) { v.tab?.soltar(v) }
}

/// El contenedor: avisa a la pestaña cuando entra o sale de la pantalla y ajusta la web a su tamaño.
final class CasaDeWeb: UIView {
    weak var tab: PestanaAgente?
    var lugar: SesionesReglas.Lugar = .tarjeta
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { tab?.casa(self, en: lugar) } else { tab?.soltar(self) }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        for s in subviews { PestanaAgente.ajustar(s, a: self) }
    }
}
