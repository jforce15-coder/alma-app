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
                Text(agentes.conectado ? (agentes.vista["trabajando"] as? String ?? "…") : "Sin conexión con el Hub")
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
            historial(d)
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
            Circle().fill(color(rol)).frame(width: 12, height: 12).overlay(Circle().stroke(Color.almaTinta.opacity(0.25), lineWidth: rol == .revisor ? 1 : 0))
            Text(rol.nombre).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.almaTinta)
            Text(sitio).font(.system(size: 13)).foregroundStyle(Color.almaTinta.opacity(0.6)).lineLimit(1)
            Spacer(minLength: 4)
            Text(estado).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(color(rol).opacity(0.22))).foregroundStyle(Color.almaTinta)
        }
    }

    private func historial(_ d: [String: Any]) -> some View {
        let h = SesionesReglas.historial(((d["hist"] as? [[String: Any]]) ?? []).compactMap { $0["que"] as? String })
        return VStack(alignment: .leading, spacing: 3) {
            if h.isEmpty { Text("Todavía no hizo nada.").font(.system(size: 12)).foregroundStyle(Color.almaTinta.opacity(0.5)) }
            ForEach(Array(h.enumerated()), id: \.offset) { i, t in
                Text(t).font(.system(size: 12)).foregroundStyle(Color.almaTinta.opacity(i == 0 ? 0.9 : 0.55)).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// «Te toca a ti» y «¿Borro…?» encima de la pestaña.
    @ViewBuilder
    private func avisos(_ rol: SesionesReglas.Rol, _ d: [String: Any], chico: Bool) -> some View {
        // Lo que ve la pestaña de este aparato, con la frase del modo enfoque (EnfoqueReglas.frase: la misma del Hub y de Safari).
        let tab = agentes.pestanas[rol]
        let local = (tab?.privada?.rawValue ?? tab?.deJuan).flatMap(EnfoqueReglas.Motivo.init(rawValue:))
            .map { EnfoqueReglas.frase($0, sitio: SesionesReglas.sitio(tab?.direccion ?? "")) + "." }
        let pausa = (d["pausa"] as? [String: Any])?["aviso"] as? String ?? local
        let pide = d["pide"] as? [String: Any]
        VStack {
            Spacer()
            if let pausa {
                aviso(color: .almaCoral) {
                    Text("Te toca a ti").font(.system(size: 14, weight: .semibold))
                    Text(pausa + (chico ? " Toca para abrir la pestaña." : " Los agentes no miran.")).font(.system(size: 13))
                    if !chico { Button("Listo, sigue") { agentes.listo(rol) }.buttonStyle(.borderedProminent).tint(.almaCoral) }
                }
            } else if let pide {
                let n = { (k: String) in (pide[k] as? NSNumber)?.intValue ?? 0 }
                aviso(color: color(rol)) {
                    Text("¿Le doy permiso?").font(.system(size: 14, weight: .semibold))
                    Text((pide["que"] as? String ?? "") + ((pide["anuncio"] as? String).map { " · " + $0 } ?? "")).font(.system(size: 13))
                    if n("borrar") > 0 { Text("Borra \(n("borrar")) viejas · ya quedaron \(n("nuevas")) nuevas").font(.system(size: 13, weight: .medium)) }
                    HStack {
                        Button("Sí") { agentes.permiso(rol, si: true) }.buttonStyle(.borderedProminent).tint(.almaTinta)
                        Button("No") { agentes.permiso(rol, si: false) }.buttonStyle(.bordered)
                    }
                }
            }
        }
        .padding(8)
    }
    private func aviso<C: View>(color: Color, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6, content: c)
            .foregroundStyle(Color.almaTinta)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.regularMaterial))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(color.opacity(0.7), lineWidth: 1.5))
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
            historial(d)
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
        for s in subviews where s.frame != bounds { s.frame = bounds }
    }
}
