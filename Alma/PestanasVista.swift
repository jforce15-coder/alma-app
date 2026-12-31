import SwiftUI
import UIKit

/// Las pestañas del Navegador de Alma como las de Safari (Juan, 17-dic-2026). Las reglas, en PestanasReglas.swift.
///  · iPhone (y iPad): deslizar la barra de dirección a un lado cambia de pestaña; la vecina entra con su resorte, y más
///    allá de la última entra una pestaña nueva lista para escribir.
///  · iPad: además, la fila de pestañas arriba (FilaPestanas).
///  · Los dos: el botón de pestañas abre la cuadrícula con miniaturas (cerrar deslizando a la izquierda o con ✕, «+» para
///    una nueva y «Listo»).

/// Lo que va el dedo al deslizar la barra. Aparte del Navegador para que, mientras se desliza, solo se vuelvan a dibujar la
/// página y la barra (no toda la pantalla).
final class ArrastrePestanas: ObservableObject {
    static let shared = ArrastrePestanas()
    /// Lo que se movió la página (ya con la resistencia del borde).
    @Published var dx: CGFloat = 0
    /// La pestaña que entra por el lado (o una nueva).
    @Published var vecina: PestanasReglas.Soltar = .quedarse
    @Published var activo = false
    /// El ancho de la página (lo mide DeslizaPestanas).
    var ancho: CGFloat = 390
    /// Lo que separa la página de la vecina.
    static let separacion: CGFloat = 12
    /// Mientras termina el resorte no se empieza otro arrastre.
    private var terminando = false

    func mover(_ nav: Navegador, dx: CGFloat, dy: CGFloat) {
        guard !terminando else { return }
        if !activo {
            guard PestanasReglas.esDeLado(dx: Double(dx), dy: Double(dy)) else { return }
            activo = true
            UISelectionFeedbackGenerator().selectionChanged()
        }
        let v = PestanasReglas.vecina(actual: nav.actual, cuantas: nav.pestanas.count, dx: Double(dx), deNavegarTope: NavegadorReglas.pestanasTope)
        vecina = v
        self.dx = CGFloat(PestanasReglas.desplazo(dx: Double(dx), hayVecina: v != .quedarse))
    }

    func soltar(_ nav: Navegador, dx: CGFloat, velocidad: CGFloat) {
        guard activo, !terminando else { return }
        let s = PestanasReglas.alSoltar(actual: nav.actual, cuantas: nav.pestanas.count, dx: Double(dx), velocidad: Double(velocidad),
                                         ancho: Double(ancho), deNavegarTope: NavegadorReglas.pestanasTope)
        let muelle = UIAccessibility.isReduceMotionEnabled ? Animation.easeOut(duration: 0.18) : Animation.spring(response: 0.34, dampingFraction: 0.86)
        guard s != .quedarse else {
            withAnimation(muelle) { self.dx = 0 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.activo = false; self.vecina = .quedarse }
            return
        }
        terminando = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(muelle) { self.dx = dx < 0 ? -ancho : ancho }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.27) {
            nav.ir(s)
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { self.dx = 0; self.activo = false; self.vecina = .quedarse }
            self.terminando = false
        }
    }
}

/// El gesto de la barra: deslizar de lado cambia de pestaña (no le quita el toque a los botones ni al cuadro de texto).
struct GestoPestanas: ViewModifier {
    @EnvironmentObject var nav: Navegador
    let apagado: Bool
    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 12, coordinateSpace: .global)
                .onChanged { g in if !apagado { ArrastrePestanas.shared.mover(nav, dx: g.translation.width, dy: g.translation.height) } }
                .onEnded { g in
                    let v = (g.predictedEndTranslation.width - g.translation.width) * 4   // aprox. puntos por segundo
                    ArrastrePestanas.shared.soltar(nav, dx: g.translation.width, velocidad: v)
                },
            including: apagado ? .subviews : .all)
    }
}

/// La página que se ve, que sigue al dedo, con la vecina entrando por el lado (su miniatura o, sin ella, su nombre).
struct DeslizaPestanas<Pagina: View>: View {
    @EnvironmentObject var nav: Navegador
    @ObservedObject private var arrastre = ArrastrePestanas.shared
    @ViewBuilder let pagina: () -> Pagina

    var body: some View {
        pagina()
            .offset(x: arrastre.dx)
            .overlay {
                GeometryReader { g in
                    Color.clear.onAppear { arrastre.ancho = g.size.width }.onChange(of: g.size.width) { _, w in arrastre.ancho = w }
                    if arrastre.activo && arrastre.vecina != .quedarse {
                        TarjetaVecina(vecina: arrastre.vecina)
                            .frame(width: g.size.width, height: g.size.height)
                            .offset(x: arrastre.dx + (arrastre.dx < 0 ? g.size.width + ArrastrePestanas.separacion : -g.size.width - ArrastrePestanas.separacion))
                    }
                }
                .allowsHitTesting(false)
            }
    }
}

/// La vecina mientras entra: su foto de la última vez; si no hay, su sitio (o «Pestaña nueva»).
private struct TarjetaVecina: View {
    @EnvironmentObject var nav: Navegador
    let vecina: PestanasReglas.Soltar
    var body: some View {
        ZStack(alignment: .top) {
            Color.almaFondo
            switch vecina {
            case .ir(let i) where nav.pestanas.indices.contains(i):
                let p = nav.pestanas[i]
                if let f = nav.fotos[p.id] {
                    Image(uiImage: f).resizable().scaledToFill().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).clipped()
                } else {
                    Rotulo(simbolo: i == 0 ? "house.fill" : "globe", titulo: i == 0 ? "Alma" : p.nombre, sitio: i == 0 ? "" : NavegadorReglas.sitioPestana(p.url))
                }
            default:
                Rotulo(simbolo: "plus", titulo: "Pestaña nueva", sitio: "")
            }
        }
        .shadow(color: .black.opacity(0.18), radius: 14)
    }
}

private struct Rotulo: View {
    let simbolo: String, titulo: String, sitio: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: simbolo).font(.system(size: 30, weight: .medium)).foregroundStyle(Color.almaCoral)
            Text(titulo).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.almaTinta).lineLimit(2).multilineTextAlignment(.center)
            if !sitio.isEmpty { Text(sitio).font(.system(size: 13)).foregroundStyle(Color.almaTinta.opacity(0.6)) }
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// El nombre de la vecina en la barra, entrando por el lado mientras se desliza (como el campo de dirección de Safari).
struct BarraVecina: View {
    @EnvironmentObject var nav: Navegador
    @ObservedObject private var arrastre = ArrastrePestanas.shared
    var body: some View {
        GeometryReader { g in
            if arrastre.activo && arrastre.vecina != .quedarse {
                Text(nombre).font(.system(size: 15)).foregroundStyle(Color.almaTinta).lineLimit(1)
                    .padding(.horizontal, 14).frame(height: 34).frame(maxWidth: .infinity)
                    .background(Capsule().fill(Color.white.opacity(0.85)))
                    .overlay(Capsule().stroke(Color.almaBorde, lineWidth: 1))
                    .padding(.horizontal, 10)
                    .frame(width: g.size.width, height: g.size.height)
                    .offset(x: arrastre.dx + (arrastre.dx < 0 ? g.size.width : -g.size.width))
            }
        }
        .allowsHitTesting(false)
    }
    private var nombre: String {
        if case .ir(let i) = arrastre.vecina, nav.pestanas.indices.contains(i) {
            return i == 0 ? "Alma" : NavegadorReglas.sitioPestana(nav.pestanas[i].url).isEmpty ? nav.pestanas[i].nombre : NavegadorReglas.sitioPestana(nav.pestanas[i].url)
        }
        return "Pestaña nueva"
    }
}

// MARK: - La cuadrícula (el botón de pestañas)

/// Todas las pestañas en tarjetas con su miniatura, como la vista de pestañas de Safari. Tocar una la abre; ✕ o deslizarla
/// a la izquierda la cierra (la de Alma no se cierra); «+» abre una nueva; «Listo» vuelve a la que estaba.
struct PestanasVista: View {
    @EnvironmentObject var nav: Navegador
    @Environment(\.dismiss) private var cerrar
    @State private var arrastres: [UUID: CGFloat] = [:]
    /// Tus mundos (MundosVista): todas las páginas que abrió la persona, ordenadas. Se entra desde aquí y se vuelve aquí.
    @State private var enMundos = false
    @StateObject private var mundos = MundosPantalla()
    /// La pregunta de Tus mundos, una sola vez aquí.
    @State private var pregunta = false

    var body: some View {
        if enMundos { MundosVista { enMundos = false } } else {
            cuadricula
                .onAppear { mundos.cargar() }
                .alert(mundos.aviso ?? "", isPresented: Binding(get: { mundos.aviso != nil }, set: { if !$0 { mundos.aviso = nil } })) {
                    Button("Bien", role: .cancel) {}
                }
                .onReceive(NotificationCenter.default.publisher(for: MundosGuardados.cuentaNueva)) { _ in pregunta = false; mundos.otraCuenta() }
                .onChange(of: mundos.tablero) { _, t in
                    guard let e = t?.estado, e.permiso == .sinPreguntar, !e.invitada, !pregunta else { return }
                    pregunta = true
                    MundosGuardados.shared.invitada()
                }
        }
    }

    private var aMundos: some View {
        Button { pregunta = false; enMundos = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "folder").font(.system(size: 20, weight: .medium)).foregroundStyle(Color.almaCoral)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tus mundos").font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(Color.almaTinta)
                    Text("Lo que abriste, ya ordenado").font(Tema.letra(TemaReglas.nota)).foregroundStyle(Tema.color(TemaReglas.tintaSuave))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Tema.color(TemaReglas.tintaSuave))
            }
            .padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.almaBorde, lineWidth: 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 16).padding(.top, 10)
    }

    private var cuadricula: some View {
        GeometryReader { g in
            let cols = PestanasReglas.columnas(ancho: Double(g.size.width))
            let alto = min(g.size.height * 0.36, 300)
            VStack(spacing: 0) {
                NoAbrioEnLista { cerrar() }
                aMundos
                if pregunta { PreguntaMundos { si in mundos.permitir(si); pregunta = false }.padding(.horizontal, 16).padding(.top, 8) }
                ScrollViewReader { sv in
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: cols), spacing: 18) {
                            ForEach(Array(nav.pestanas.enumerated()), id: \.element.id) { i, p in
                                tarjeta(i, p, alto: alto).id(p.id)
                            }
                        }
                        .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 24)
                    }
                    .onAppear { if nav.pestanas.indices.contains(nav.actual) { sv.scrollTo(nav.pestanas[nav.actual].id, anchor: .center) } }
                }
                abajo
            }
        }
        .background(Color.almaFondo.ignoresSafeArea())
    }

    /// Abajo, como Safari: «+» a la izquierda, cuántas hay al centro, «Listo» a la derecha.
    private var abajo: some View {
        let lleno = nav.deNavegar >= NavegadorReglas.pestanasTope
        return HStack {
            Button { nav.nuevaPestana(); nav.pedirBusqueda = true; cerrar() } label: {
                Image(systemName: "plus").font(.system(size: 20, weight: .medium)).frame(width: 44, height: 44)
            }
            .disabled(lleno).opacity(lleno ? 0.35 : 1)
            .accessibilityLabel("Nueva pestaña")
            Spacer()
            Text(lleno ? "Caben \(NavegadorReglas.pestanasTope). Cierra una para abrir otra." : (nav.deNavegar == 1 ? "1 pestaña" : "\(nav.deNavegar) pestañas"))
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.almaTinta.opacity(0.75)).lineLimit(1)
            Spacer()
            Button("Listo") { cerrar() }.font(.system(size: 17, weight: .semibold)).frame(minWidth: 44, minHeight: 44)
        }
        .tint(Color.almaTinta)
        .padding(.horizontal, 14).padding(.vertical, 4)
        .background(Color.almaFondo.opacity(0.96).ignoresSafeArea(edges: .bottom))
    }

    private func tarjeta(_ i: Int, _ p: Navegador.Pestana, alto: CGFloat) -> some View {
        let esta = i == nav.actual
        let d = arrastres[p.id] ?? 0
        return VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                miniatura(i, p)
                    .frame(height: alto).frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(esta ? Color.almaCoral : Color.almaBorde, lineWidth: esta ? 3 : 0.5))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                if i > 0 {
                    Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { nav.cerrarPestana(i) } } label: {
                        Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 24, height: 24).background(Circle().fill(Color.black.opacity(0.55)))
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("Cerrar la pestaña \(p.nombre)")
                }
            }
            HStack(spacing: 5) {
                Image(systemName: i == 0 ? "house.fill" : "globe").font(.system(size: 11, weight: .medium)).foregroundStyle(esta ? Color.almaCoral : Color.almaTinta.opacity(0.55))
                Text(i == 0 ? "Alma" : p.nombre).font(.system(size: 13, weight: esta ? .semibold : .regular)).foregroundStyle(Color.almaTinta).lineLimit(1)
            }
        }
        .offset(x: d)
        .opacity(1 - min(0.7, Double(abs(d) / 300)))
        .contentShape(Rectangle())
        .onTapGesture { if i == 0 { nav.irAlInicio() } else { nav.elegir(i) }; cerrar() }
        .simultaneousGesture(DragGesture(minimumDistance: 14)
            .onChanged { g in if PestanasReglas.esDeLado(dx: Double(g.translation.width), dy: Double(g.translation.height)) || d != 0 { arrastres[p.id] = min(0, g.translation.width) } }
            .onEnded { g in
                let v = (g.predictedEndTranslation.width - g.translation.width) * 4
                if PestanasReglas.cierraDeslizando(indice: i, dx: Double(g.translation.width), velocidad: Double(v), ancho: 170) {
                    withAnimation(.easeOut(duration: 0.2)) { arrastres[p.id] = -500 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        if let j = nav.pestanas.firstIndex(where: { $0.id == p.id }) { withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { nav.cerrarPestana(j) } }
                        arrastres[p.id] = nil
                    }
                } else { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { arrastres[p.id] = 0 } }
            }, including: i == 0 ? .subviews : .all)   // la de Alma no se cierra
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(i == 0 ? "Alma" : p.nombre)
        .accessibilityAction(named: "Cerrar") { if i > 0 { nav.cerrarPestana(i) } }
    }

    @ViewBuilder private func miniatura(_ i: Int, _ p: Navegador.Pestana) -> some View {
        if let f = nav.fotos[p.id] {
            Image(uiImage: f).resizable().scaledToFill().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).clipped()
        } else {
            ZStack {
                (i == 0 ? Color.almaCoral.opacity(0.14) : Color.white)
                Rotulo(simbolo: i == 0 ? "house.fill" : "globe", titulo: i == 0 ? "Alma" : p.nombre, sitio: i == 0 ? "Inicio y apps de Spacio AM" : NavegadorReglas.sitioPestana(p.url))
            }
        }
    }
}

// MARK: - La fila de pestañas (iPad)

/// Arriba en el iPad, como Safari de iPad: una pestaña por cada una, la que se ve en blanco con su borde coral, ✕ en las de
/// navegar y «+» al final. Si no caben, la fila se desliza.
struct FilaPestanas: View {
    @EnvironmentObject var nav: Navegador
    var body: some View {
        GeometryReader { g in
            let ancho = PestanasReglas.anchoEnFila(disponible: Double(g.size.width) - 50, cuantas: nav.pestanas.count)
            HStack(spacing: 6) {
                ScrollViewReader { sv in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(nav.pestanas.enumerated()), id: \.element.id) { i, p in
                                chip(i, p).frame(width: CGFloat(ancho)).id(p.id)
                            }
                        }
                    }
                    .onChange(of: nav.actual) { _, a in if nav.pestanas.indices.contains(a) { withAnimation { sv.scrollTo(nav.pestanas[a].id) } } }
                }
                Button { nav.nuevaPestana(); nav.pedirBusqueda = true } label: {
                    Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 34)
                }
                .tint(Color.almaTinta)
                .disabled(nav.deNavegar >= NavegadorReglas.pestanasTope)
                .accessibilityLabel("Nueva pestaña")
            }
            .frame(height: g.size.height)
        }
        .frame(height: 40)
    }

    private func chip(_ i: Int, _ p: Navegador.Pestana) -> some View {
        let esta = i == nav.actual
        return HStack(spacing: 6) {
            Image(systemName: i == 0 ? "house.fill" : "globe").font(.system(size: 11, weight: .medium))
                .foregroundStyle(esta ? Color.almaCoral : Color.almaTinta.opacity(0.55))
            Text(i == 0 ? "Alma" : p.nombre).font(.system(size: 13, weight: esta ? .semibold : .regular)).foregroundStyle(Color.almaTinta).lineLimit(1)
            Spacer(minLength: 0)
            if i > 0 {
                Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { nav.cerrarPestana(i) } } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.almaTinta.opacity(0.6))
                        .frame(width: 28, height: 34).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Cerrar la pestaña \(p.nombre)")
            }
        }
        .padding(.leading, 10).padding(.trailing, i > 0 ? 2 : 10).frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(esta ? 0.97 : 0.6)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(esta ? Color.almaCoral : Color.almaBorde, lineWidth: esta ? 1.5 : 0.5))
        .contentShape(Rectangle())
        .onTapGesture { if i == 0 { nav.irAlInicio() } else { nav.elegir(i) } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
