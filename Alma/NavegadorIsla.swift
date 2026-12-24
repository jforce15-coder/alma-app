import SwiftUI
import WebKit

/// El navegador con Alma en la isla (Juan, 23-dic-2026; forma «A · Una frase y se va»). Las decisiones están en
/// NavegadorIslaReglas; la píldora la pinta AlmaEnIslaVista (modo navega). Aquí viven lo que dice la isla, el panel que
/// cuelga de ella y la barra de abajo. Nada de esto flota encima de la página.
final class NavegadorIsla: ObservableObject {
    static let shared = NavegadorIsla()
    typealias R = NavegadorIslaReglas

    @Published private(set) var dice = R.Dice.nada
    @Published var abierta = false
    @Published var texto = ""
    @Published private(set) var pagina = R.Pagina.nueva
    @Published private(set) var enviando = false
    /// Por qué no se pudo mandar el pedido.
    @Published var error: String?
    /// Cuánto espera el teclado: una pestaña nueva deja primero que se cierre la cuadrícula.
    private(set) var retraso = 0.1
    private var dichos = Set<String>()
    private var reloj: DispatchWorkItem?

    var sugerencias: [R.Sugerencia] { R.sugerencias(pagina) }
    var frase: String {
        switch dice {
        case .nada: return ""
        case .invita: return R.invitacion
        case .sugiere: return sugerencias.first.map(R.rotulo) ?? ""
        }
    }

    // MARK: La frase

    /// La página terminó de cargar: se mira de qué tipo es (solo cuenta, Los4AyudaReglas.sondeo) y la isla dice su frase.
    func llego(_ nav: Navegador, ocupado: @escaping () -> Bool) {
        calla()
        mirar(nav)
        let sitio = nav.sitio
        guard R.habla(sitio: sitio, dichos: dichos, ocupado: ocupado()) else { return }
        luego(R.respiro) { [weak self, weak nav] in
            guard let self, let nav, nav.sitio == sitio, !ocupado(), !self.abierta else { return }
            self.dichos.insert(sitio)
            self.avanza()
        }
    }
    private func avanza() {
        let (d, s) = R.sigue(dice)
        dice = d
        if d != .nada { luego(s) { [weak self] in self?.avanza() } }
    }
    func calla() { reloj?.cancel(); reloj = nil; if dice != .nada { dice = .nada } }
    private func luego(_ s: TimeInterval, _ hacer: @escaping () -> Void) {
        let w = DispatchWorkItem(block: hacer)
        reloj = w
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }

    private func mirar(_ nav: Navegador) {
        let web = nav.web, url = nav.direccion, titulo = nav.titulo
        pagina = R.pagina(url: url, titulo: titulo, Los4AyudaReglas.Senales())
        guard nav.privada == nil, Los4AyudaReglas.disponible(url: url) else { return }
        web.evaluateJavaScript(Los4AyudaReglas.sondeo) { [weak self, weak nav] r, _ in
            DispatchQueue.main.async {
                guard let self, let nav, nav.web === web, nav.direccion == url else { return }
                self.pagina = R.pagina(url: url, titulo: nav.titulo, Los4AyudaReglas.senales(r as? String))
            }
        }
    }

    // MARK: El panel

    /// Con la sugerencia a la vista, el campo abre con ella escrita.
    func abrir(_ nav: Navegador, vacia: Bool = false) {
        let s = !vacia && dice == .sugiere ? sugerencias.first?.texto : nil
        calla(); mirar(nav)
        texto = s ?? ""; error = nil; retraso = vacia ? 0.4 : 0.1; abierta = true
    }
    func cerrar() { abierta = false; texto = ""; error = nil }

    /// Hace lo que Juan eligió. `alTrabajar`: el pedido ya está con Los 4 (se abren sus ventanas).
    func hacer(_ que: R.Que, _ t0: String, modo: String = "trabajar", _ nav: Navegador, alTrabajar: @escaping () -> Void) {
        let t = t0.trimmingCharacters(in: .whitespacesAndNewlines)
        switch que {
        case .nada, .secreto: return
        case .ir: cerrar(); nav.abrir(texto: t)
        case .buscar: cerrar(); nav.buscar(t)
        case .alma: pedir(t, modo, nav, alTrabajar)
        }
    }

    private func pedir(_ t: String, _ modo: String, _ nav: Navegador, _ alTrabajar: @escaping () -> Void) {
        guard !enviando, nav.privada == nil else { return }
        let url = nav.direccion, conPagina = pagina != .nueva && Los4AyudaReglas.disponible(url: url)
        // Sin una página de por medio, un trámite primero enseña su plan, como dicho con la voz.
        if !conPagina, IntencionReglas.esTramite(t, voz: true) { cerrar(); PreguntaLos4.shared.planear(t); return }
        let pedido: [String: Any]? = conPagina
            ? Los4AyudaReglas.pedido(R.opcion(modo), url: Direcciones.limpia(url), titulo: Direcciones.texto(nav.titulo), texto: t)
            : Los4ToqueReglas.pedido(t, pareceSecreto: Los4AyudaReglas.pareceSecreto).map { $0 as [String: Any] }
        guard let pedido else { error = "Dime un poco más de lo que necesitas."; return }
        enviando = true; error = nil
        SesionesAgentes.shared.pedirDesdePagina(pedido, en: conPagina ? nav.web : nil) { [weak self] ok, frase in
            guard let self else { return }
            self.enviando = false
            if ok { self.cerrar(); alTrabajar() } else { self.error = frase }
        }
    }
}

// MARK: - El panel que cuelga de la isla

private enum ColorPanel {
    static let fondo = Color(red: 0x1B / 255, green: 0x1A / 255, blue: 0x1A / 255)
    static let campo = Color(red: 0x38 / 255, green: 0x36 / 255, blue: 0x35 / 255)
    static let borde = Color(red: 0x5D / 255, green: 0x59 / 255, blue: 0x56 / 255)
    static let suave = Color(red: 0xCF / 255, green: 0xCA / 255, blue: 0xC4 / 255)
}

struct PanelIslaNavegador<Macros: View>: View {
    @EnvironmentObject private var nav: Navegador
    @ObservedObject private var isla = NavegadorIsla.shared
    @ObservedObject private var los4 = SesionesAgentes.shared
    @FocusState private var enfocado: Bool
    let ancho: CGFloat
    let deLado: Bool
    /// Hay una llamada abajo: aquí se vuelve a ella.
    let volverALaLlamada: (() -> Void)?
    let salir: () -> Void
    let alTrabajar: () -> Void
    @ViewBuilder let macros: () -> Macros

    private typealias R = NavegadorIslaReglas

    private var lecturas: [R.Que] { R.lecturas(isla.texto).filter { $0 != .alma || nav.privada == nil } }

    var body: some View {
        VStack(spacing: 8) {
            campo
            ViewThatFits(in: .vertical) {   // con el teclado y de lado, lo demás se desliza; el campo se queda
                resto
                ScrollView { resto }.scrollBounceBehavior(.basedOnSize)
            }
        }
        .padding(8)
        .foregroundStyle(Color.almaFondo)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(ColorPanel.fondo))
        .frame(width: ancho)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(R.invitacion)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { isla.cerrar() }
        .onChange(of: enfocado) { _, f in nav.escribiendo = f }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + isla.retraso) { enfocado = true } }
        .onDisappear { nav.escribiendo = false }
    }

    private var campo: some View {
        HStack(spacing: 0) {
            TextField("", text: $isla.texto, prompt: Text(R.invitacion).foregroundStyle(ColorPanel.suave))
                .focused($enfocado)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .keyboardType(.webSearch).submitLabel(.go)
                .onSubmit { if let q = lecturas.first { hacer(q) } }
                .font(.system(size: 16))
                .padding(.leading, 16)
                .frame(minHeight: 46)
                .accessibilityLabel(R.invitacion)
            Button { if isla.texto.isEmpty { isla.cerrar() } else { isla.texto = ""; isla.error = nil } } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).frame(width: 46, height: 46).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isla.texto.isEmpty ? "Cerrar" : "Borrar")
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(ColorPanel.campo))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(ColorPanel.borde, lineWidth: 1))
    }

    private var resto: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !nav.sitio.isEmpty {
                Label("Estás en " + nav.sitio, systemImage: nav.segura ? "lock.fill" : "lock.open")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(ColorPanel.suave).lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 12)
            }
            if let volverALaLlamada {
                fila("Volver a la llamada", nil, principal: false, icono: { Image(systemName: "phone.fill").foregroundStyle(Color.almaCoral) }) { isla.cerrar(); volverALaLlamada() }
            }
            if let e = isla.error { nota(e) }
            if R.que(isla.texto) == .secreto { nota(IntencionReglas.fraseSecreto) }
            else if isla.texto.trimmingCharacters(in: .whitespaces).isEmpty { sugerencias }
            else { ForEach(lecturas, id: \.self) { q in lectura(q, principal: q == lecturas.first) } }
            acciones
        }
    }

    private func nota(_ t: String) -> some View {
        Text(t).font(.system(size: 13, weight: .medium)).foregroundStyle(ColorPanel.suave).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12)
    }

    // MARK: Sugerencias y lecturas

    @ViewBuilder private var sugerencias: some View {
        if nav.privada != nil {
            nota("Esta página te toca a ti: Alma no la ve hasta que toques «Listo».")
        } else if deLado {
            HStack(spacing: 6) { ForEach(isla.sugerencias, id: \.texto) { s in sugerencia(s) } }
        } else {
            ForEach(isla.sugerencias, id: \.texto) { s in sugerencia(s) }
        }
    }
    private func sugerencia(_ s: R.Sugerencia) -> some View {
        fila(R.rotulo(s), nil, principal: false, icono: { roca }) {
            isla.texto = s.texto
            if s.completa { isla.hacer(.alma, s.texto, modo: s.modo, nav, alTrabajar: alTrabajar) } else { enfocado = true }
        }
        .disabled(isla.enviando)
        .accessibilityHint(s.completa ? "Se lo pide a Alma y Los 4" : "La escribe para que la termines")
    }

    @ViewBuilder private func lectura(_ q: R.Que, principal: Bool) -> some View {
        let t = isla.texto.trimmingCharacters(in: .whitespacesAndNewlines)
        switch q {
        case .alma:
            fila("«" + t + "»", isla.enviando ? "Dándoselo a Los 4…" : quienLoHace, principal: principal, icono: { roca }) { hacer(.alma) }
                .disabled(isla.enviando)
        case .buscar: fila(t, "Buscar en la web", principal: principal, icono: { Image(systemName: "magnifyingglass") }) { hacer(.buscar) }
        case .ir: fila(t, "Ir a esta dirección", principal: principal, icono: { Image(systemName: "globe") }) { hacer(.ir) }
        case .nada, .secreto: EmptyView()
        }
    }
    /// Dónde va a trabajar, dicho antes de mandarlo.
    private var quienLoHace: String {
        guard isla.pagina != .nueva, nav.sePresta(nav.web) else { return "Lo hacen Alma y Los 4 · nada se envía ni se paga sin tu sí" }
        return (los4.puedePrestar ? "Lo hacen Alma y Los 4 en esta pestaña" : "Los 4 están ocupados: lo hacen después, en su pestaña") + " · nada se envía ni se paga sin tu sí"
    }
    private func hacer(_ q: R.Que) { isla.hacer(q, isla.texto, nav, alTrabajar: alTrabajar) }

    private var roca: some View { RocaAlma(diametro: 22).frame(width: 22, height: 22) }

    private func fila<I: View>(_ titulo: String, _ detalle: String?, principal: Bool, @ViewBuilder icono: () -> I, accion: @escaping () -> Void) -> some View {
        let i = icono()
        return Button(action: accion) {
            HStack(spacing: 12) {
                i.font(.system(size: 16, weight: .medium)).frame(width: 26).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titulo).font(.system(size: 15, weight: .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                    if let detalle { Text(detalle).font(.system(size: 12)).foregroundStyle(ColorPanel.suave).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(principal ? ColorPanel.campo : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Las acciones

    private var acciones: some View {
        HStack(spacing: 0) {
            accion("Adelante", "chevron.right", activa: nav.puedeAdelante) { isla.cerrar(); nav.web.goForward() }
            if nav.cargando { accion("Detener", "xmark") { nav.web.stopLoading() } } else { accion("Recargar", "arrow.clockwise") { isla.cerrar(); nav.recargar() } }
            if let u = URL(string: nav.direccion), ["http", "https"].contains(u.scheme ?? "") {
                ShareLink(item: u) { RotuloAccion(texto: "Compartir", simbolo: "square.and.arrow.up", bajo: deLado) }.buttonStyle(.plain)
            } else { accion("Compartir", "square.and.arrow.up", activa: false) {} }
            macros()
            accion("Salir", "rectangle.portrait.and.arrow.right") { isla.cerrar(); salir() }
                .accessibilityHint("Vuelve al inicio. Tus pestañas quedan abiertas.")
        }
        .overlay(alignment: .top) { Rectangle().fill(ColorPanel.borde.opacity(0.6)).frame(height: 0.5) }
    }
    private func accion(_ t: String, _ s: String, activa: Bool = true, _ hacer: @escaping () -> Void) -> some View {
        Button(action: hacer) { RotuloAccion(texto: t, simbolo: s, bajo: deLado) }
            .buttonStyle(.plain).disabled(!activa).opacity(activa ? 1 : 0.45)
    }
}

/// Un botón del panel: su ícono y su nombre, de 44 o más.
struct RotuloAccion: View {
    let texto: String
    let simbolo: String
    var bajo = false
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: simbolo).font(.system(size: 17, weight: .medium)).frame(height: 20)
            Text(texto).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(Color.almaFondo)
        .frame(maxWidth: .infinity, minHeight: bajo ? 44 : 52)
        .contentShape(Rectangle())
    }
}

// MARK: - La barra de abajo

/// Regresar, «Navega con la voz» y las pestañas, en su propio espacio: la página termina donde ella empieza. Al bajar la
/// página se encoge a una línea con el sitio; vuelve al subir o al tocarla. Deslizarla cambia de pestaña, como antes.
struct BarraNavegador: View {
    @EnvironmentObject private var nav: Navegador
    @ObservedObject private var voz = NavegadorVoz.shared
    @ObservedObject private var arrastre = ArrastrePestanas.shared
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    let ancho: CGFloat
    /// La zona segura de abajo: parte de ella cuenta para tocar la línea encogida.
    let abajo: CGFloat

    private typealias R = NavegadorIslaReglas
    /// Mientras la voz trabaja, la barra se queda entera.
    private var enLinea: Bool { nav.encogida && voz.fase == .quieta }

    var body: some View {
        VStack(spacing: 0) {
            if !enLinea, let t = BotonNavegaVoz.frase(voz) {
                Text(t).font(.subheadline.weight(.medium)).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .multilineTextAlignment(.center).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20).padding(.top, 8)
                    .accessibilityHidden(true)   // el botón ya lo dice
            }
            if enLinea { linea } else { botones }
        }
        .foregroundStyle(Color.almaTinta)
        .frame(maxWidth: .infinity)
        .background(Color.almaFondo.ignoresSafeArea(edges: [.bottom, .horizontal]))
        .overlay(alignment: .top) {
            GeometryReader { g in
                Rectangle().fill(Color.almaCoral).frame(width: g.size.width * CGFloat(nav.progreso), height: 2)
                    .opacity(nav.cargando ? 1 : 0)
            }
            .frame(height: 2).accessibilityHidden(true)
        }
        .environment(\.colorScheme, .light)
        .animation(sinMovimiento ? nil : .easeOut(duration: 0.2), value: enLinea)
        .animation(sinMovimiento ? nil : .easeOut(duration: 0.2), value: voz.fase)
        .onChange(of: voz.fase) { _, f in if f != .quieta { NavegadorIsla.shared.calla() } }
    }

    private var botones: some View {
        HStack(spacing: 0) {
            Button { nav.atras() } label: { Image(systemName: "chevron.left").font(.system(size: 19, weight: .medium)).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).disabled(!nav.puedeAtras).opacity(nav.puedeAtras ? 1 : 0.35)
                .accessibilityLabel("Regresar")
            Spacer(minLength: CGFloat(R.Medida.hueco))
            BotonNavegaVoz(ancho: CGFloat(R.anchoVoz(ancho: Double(ancho))))
            Spacer(minLength: CGFloat(R.Medida.hueco))
            BotonPestanas()
        }
        .padding(.horizontal, CGFloat(R.Medida.lados))
        .frame(maxWidth: CGFloat(R.Medida.abajoAncho))
        .frame(height: CGFloat(R.alto))
        .frame(maxWidth: .infinity)
        .offset(x: arrastre.activo ? arrastre.dx : 0)
        .overlay { BarraVecina() }
        .modifier(GestoPestanas(apagado: false))
        .clipped()
    }

    private var linea: some View {
        Button { nav.desencoger() } label: {
            Label(nav.sitio, systemImage: nav.segura ? "lock.fill" : "lock.open")
                .font(.system(size: 12, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: ancho * 0.78)
                .frame(maxWidth: .infinity).frame(height: CGFloat(R.altoLinea(abajo: Double(abajo))))
                .padding(.bottom, abajo).contentShape(Rectangle()).padding(.bottom, -abajo)   // se toca también en la franja de abajo
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mostrar los botones de abajo. Estás en " + nav.sitio)
    }
}
