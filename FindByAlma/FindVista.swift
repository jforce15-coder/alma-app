import SwiftUI
import UIKit
import WebKit

/// Lo que se ve en Find by ALMA: la página, y abajo la barra como en Safari (atrás, adelante, la dirección y las pestañas).
/// En el iPhone se cambia de pestaña deslizando la barra; en el iPad, además, con la fila de pestañas de arriba; en los dos,
/// con la cuadrícula del botón de pestañas. Las medidas y los umbrales son los del Navegador de Alma (PestanasReglas).
struct FindVista: View {
    @EnvironmentObject private var nav: FindNavegador
    @Environment(\.horizontalSizeClass) private var ancho

    var body: some View {
        VStack(spacing: 0) {
            if ancho == .regular { FilaFind() }
            ZStack {
                PaginaFind(web: nav.web).ignoresSafeArea(edges: .horizontal)
                if nav.enBlanco { PortadaFind() }
            }
            BarraFind()
        }
        .background(Color(uiColor: .systemBackground))
        .fullScreenCover(isPresented: $nav.verPestanas) { CuadriculaFind().environmentObject(nav) }
        .background(
            Color.clear.fullScreenCover(item: $nav.aviso) { a in
                PaginaNoSeguraVista(juicio: a.juicio, volver: { nav.volverDelAviso() }, entrar: { nav.entrarDelAviso() })
            }
        )
    }
}

/// La página de la pestaña a la vista. La caja es siempre la misma; adentro se cambia la página al cambiar de pestaña.
struct PaginaFind: UIViewRepresentable {
    let web: WKWebView?

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .systemBackground
        return v
    }

    func updateUIView(_ caja: UIView, context: Context) {
        guard let web else { caja.subviews.forEach { $0.removeFromSuperview() }; return }
        if web.superview === caja { return }
        caja.subviews.forEach { $0.removeFromSuperview() }
        web.translatesAutoresizingMaskIntoConstraints = false
        caja.addSubview(web)
        NSLayoutConstraint.activate([
            web.leadingAnchor.constraint(equalTo: caja.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: caja.trailingAnchor),
            web.topAnchor.constraint(equalTo: caja.topAnchor),
            web.bottomAnchor.constraint(equalTo: caja.bottomAnchor),
        ])
    }
}

/// Una pestaña en blanco: el nombre y la roca, quietos. La barra de abajo ya pide la dirección o la búsqueda.
struct PortadaFind: View {
    var body: some View {
        VStack(spacing: 14) {
            RocaAlma(diametro: 44, glifo: false, fija: true).frame(width: 44, height: 44)
            Text(FindReglas.nombre)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.primary)
            Text("Escribe una dirección o lo que buscas.")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
        .accessibilityElement(children: .combine)
    }
}

struct BarraFind: View {
    @EnvironmentObject private var nav: FindNavegador
    @FocusState private var escribiendo: Bool
    @State private var texto = ""
    @State private var arrastre: CGFloat = 0
    private let acento = Color(red: 0xE9 / 255, green: 0x82 / 255, blue: 0x6A / 255)

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { g in
                Rectangle().fill(acento)
                    .frame(width: nav.cargando ? g.size.width * nav.progreso : 0, height: 2)
                    .animation(.easeOut(duration: 0.2), value: nav.progreso)
            }
            .frame(height: 2)
            HStack(spacing: 14) {
                if !escribiendo {
                    Button { nav.atras() } label: { Image(systemName: "chevron.left") }
                        .disabled(!nav.puedeAtras).accessibilityLabel("Atrás")
                    Button { nav.adelante() } label: { Image(systemName: "chevron.right") }
                        .disabled(!nav.puedeAdelante).accessibilityLabel("Adelante")
                }
                campo
                if escribiendo {
                    Button("Cancelar") { escribiendo = false }
                } else {
                    Button { nav.fotografiar(); nav.verPestanas = true } label: { Image(systemName: "square.on.square") }
                        .accessibilityLabel("Pestañas, \(nav.pestanas.count) abiertas")
                }
            }
            .font(.system(size: 19, weight: .medium))
            .tint(Color.primary)
            .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 6)
        }
        .background(.bar)
        .onChange(of: nav.pedirTeclado) { _, pide in
            if pide { texto = ""; escribiendo = true; nav.pedirTeclado = false }
        }
        .onAppear { if nav.enBlanco { escribiendo = true } }
    }

    private var campo: some View {
        HStack(spacing: 6) {
            if !escribiendo, nav.direccion.lowercased().hasPrefix("https://") {
                Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            TextField("Buscar o escribir dirección", text: $texto)
                .focused($escribiendo)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .multilineTextAlignment(escribiendo ? .leading : .center)
                .font(.system(size: 16))
                .onSubmit { nav.abrir(texto: texto); escribiendo = false }
            if !escribiendo, !nav.enBlanco {
                Button { nav.cargando ? nav.parar() : nav.recargar() } label: {
                    Image(systemName: nav.cargando ? "xmark" : "arrow.clockwise").font(.system(size: 13, weight: .semibold))
                }
                .accessibilityLabel(nav.cargando ? "Parar" : "Volver a cargar")
            }
        }
        .padding(.horizontal, 12).frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(uiColor: .secondarySystemFill)))
        .offset(x: arrastre)
        .onChange(of: escribiendo) { _, si in texto = si ? nav.direccion : FindReglas.enBarra(nav.direccion) }
        .onChange(of: nav.direccion) { _, d in if !escribiendo { texto = FindReglas.enBarra(d) } }
        .onAppear { texto = FindReglas.enBarra(nav.direccion) }
        // Deslizar la barra cambia de pestaña, como en Safari (PestanasReglas, con la cuenta de Find).
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { v in
                    guard !escribiendo, PestanasReglas.esDeLado(dx: v.translation.width, dy: v.translation.height) else { return }
                    let hay = FindReglas.vecina(actual: nav.actual, cuantas: nav.pestanas.count, dx: v.translation.width) != .quedarse
                    arrastre = PestanasReglas.desplazo(dx: v.translation.width, hayVecina: hay)
                }
                .onEnded { v in
                    guard !escribiendo else { return }
                    let ancho = UIScreen.main.bounds.width
                    let s = FindReglas.alSoltar(actual: nav.actual, cuantas: nav.pestanas.count, dx: v.translation.width,
                                                velocidad: v.velocity.width, ancho: ancho)
                    nav.ir(s)
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { arrastre = 0 }
                }
        )
    }
}

/// La fila de pestañas de arriba (iPad), como en Safari.
struct FilaFind: View {
    @EnvironmentObject private var nav: FindNavegador

    var body: some View {
        GeometryReader { g in
            let w = PestanasReglas.anchoEnFila(disponible: g.size.width - 52, cuantas: nav.pestanas.count)
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(nav.pestanas.enumerated()), id: \.element.id) { i, p in
                            HStack(spacing: 6) {
                                Text(p.nombre).font(.system(size: 13, weight: i == nav.actual ? .semibold : .regular)).lineLimit(1)
                                Spacer(minLength: 0)
                                Button { nav.cerrar(p.id) } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                                    .accessibilityLabel("Cerrar \(p.nombre)")
                            }
                            .padding(.horizontal, 10)
                            .frame(width: w, height: 30)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(i == nav.actual ? Color(uiColor: .secondarySystemFill) : Color.clear))
                            .contentShape(Rectangle())
                            .onTapGesture { nav.irA(i) }
                        }
                    }
                }
                Button { nav.nueva() } label: { Image(systemName: "plus").font(.system(size: 15, weight: .semibold)) }
                    .disabled(nav.pestanas.count >= FindReglas.tope)
                    .frame(width: 40, height: 30)
                    .accessibilityLabel("Pestaña nueva")
            }
            .padding(.horizontal, 6)
        }
        .frame(height: 38)
        .tint(Color.primary)
        .background(.bar)
    }
}

/// La cuadrícula de pestañas con su miniatura (como Safari). Una tarjeta se cierra con ✕ o deslizándola a la izquierda.
struct CuadriculaFind: View {
    @EnvironmentObject private var nav: FindNavegador
    @State private var deslizando: [UUID: CGFloat] = [:]

    var body: some View {
        GeometryReader { g in
            let cols = PestanasReglas.columnas(ancho: Double(g.size.width))
            let anchoTarjeta = (g.size.width - 16 * CGFloat(cols + 1)) / CGFloat(cols)
            VStack(spacing: 0) {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: cols), spacing: 16) {
                        ForEach(Array(nav.pestanas.enumerated()), id: \.element.id) { i, p in
                            tarjeta(p, i: i, ancho: anchoTarjeta)
                        }
                    }
                    .padding(16)
                }
                HStack {
                    Button { nav.nueva(); nav.verPestanas = false } label: { Image(systemName: "plus") }
                        .disabled(nav.pestanas.count >= FindReglas.tope)
                        .accessibilityLabel("Pestaña nueva")
                    Spacer()
                    Text("\(nav.pestanas.count) de \(FindReglas.tope)").font(.system(size: 14)).foregroundStyle(.secondary)
                    Spacer()
                    Button("Listo") { nav.verPestanas = false }.fontWeight(.semibold)
                }
                .font(.system(size: 18))
                .tint(Color.primary)
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(.bar)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func tarjeta(_ p: FindNavegador.Pestana, i: Int, ancho: CGFloat) -> some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let f = nav.fotos[p.id] {
                        Image(uiImage: f).resizable().scaledToFill()
                    } else {
                        Color(uiColor: .secondarySystemBackground)
                            .overlay(Text(p.enBlanco ? "Pestaña nueva" : NavegadorReglas.sitioPestana(p.url))
                                .font(.system(size: 13)).foregroundStyle(.secondary))
                    }
                }
                .frame(width: ancho, height: ancho * 1.3)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(i == nav.actual ? Color(red: 0xE9 / 255, green: 0x82 / 255, blue: 0x6A / 255) : .clear, lineWidth: 3))
                Button { nav.cerrar(p.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.primary)
                        .frame(width: 26, height: 26).background(Circle().fill(.regularMaterial))
                }
                .padding(8)
                .accessibilityLabel("Cerrar \(p.nombre)")
            }
            Text(p.nombre).font(.system(size: 13)).lineLimit(1).frame(width: ancho)
        }
        .offset(x: deslizando[p.id] ?? 0)
        .contentShape(Rectangle())
        .onTapGesture { nav.irA(i); nav.verPestanas = false }
        .gesture(
            DragGesture(minimumDistance: 14)
                .onChanged { v in if v.translation.width < 0 { deslizando[p.id] = v.translation.width } }
                .onEnded { v in
                    if FindReglas.cierraDeslizando(indice: i, dx: v.translation.width, velocidad: v.velocity.width, ancho: ancho) {
                        nav.cerrar(p.id)
                    }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { deslizando[p.id] = nil }
                }
        )
    }
}
