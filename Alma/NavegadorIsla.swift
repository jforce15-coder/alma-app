import SwiftUI
import WebKit

/// El navegador con Alma en la isla (Juan, 23-dic-2026; forma «A · Una frase y se va»). Las decisiones están en
/// NavegadorIslaReglas; la píldora la pinta AlmaEnIslaVista (modo navega). Aquí viven lo que dice la isla, el panel que
/// cuelga de ella y la barra de abajo con su cuadro. El panel y el cuadro son dos puertas de lo mismo: un solo texto
/// (NavegadorIsla.texto), un solo campo (CampoNavegador) y unas solas opciones (OpcionesNavegador).
final class NavegadorIsla: ObservableObject {
    static let shared = NavegadorIsla()
    typealias R = NavegadorIslaReglas

    @Published private(set) var dice = R.Dice.nada
    @Published var abierta = false
    @Published var texto = ""
    /// Se está escribiendo en el cuadro de la barra de abajo.
    @Published private(set) var abajo = false
    /// La dirección que puso el cuadro al tocarlo, para reemplazarla (vacía: ninguna).
    @Published private(set) var puesto = ""
    /// El sitio que Juan tenía delante al abrir el campo.
    private var sitioAlAbrir = ""
    var escrito: String { R.escrito(texto, puesto: puesto) }
    @Published private(set) var pagina = R.Pagina.nueva
    @Published private(set) var enviando = false
    /// Por qué no se pudo mandar el pedido.
    @Published var error: String?
    /// Cuánto espera el teclado: una pestaña nueva deja primero que se cierre la cuadrícula.
    private(set) var retraso = 0.1
    /// Sube cuando una sugerencia por terminar pide el teclado.
    @Published var enfocar = 0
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
        abajo = false; puesto = ""; sitioAlAbrir = nav.sitio
        texto = s ?? ""; error = nil; retraso = vacia ? 0.4 : 0.1; abierta = true
    }
    /// El cuadro de abajo: sale la dirección de la página, seleccionada.
    func escribirAbajo(_ nav: Navegador) {
        guard !abierta, !abajo else { return }
        calla(); mirar(nav)
        puesto = nav.recien ? "" : nav.direccion; sitioAlAbrir = nav.sitio
        texto = puesto; error = nil; retraso = 0.05; abajo = true
    }
    func cerrar() { abierta = false; abajo = false; texto = ""; puesto = ""; error = nil }
    /// La × del campo: borra lo escrito; sin nada escrito, cierra.
    func borrar() { if escrito.isEmpty { cerrar() } else { texto = ""; puesto = ""; error = nil } }

    /// Lo que se puede hacer con lo escrito; con una página que le toca a Juan, sin Alma.
    func lecturas(_ nav: Navegador) -> [R.Que] { R.lecturas(escrito).filter { $0 != .alma || nav.privada == nil } }

    /// Hace lo que Juan eligió. `alTrabajar`: el pedido ya está con Los 4 (se abren sus ventanas).
    func hacer(_ que: R.Que, _ t0: String, modo: String = "trabajar", _ nav: Navegador, alTrabajar: @escaping () -> Void) {
        // Lo que va al buscador o a Alma sale sin la dirección puesta y con las demás limpias (Direcciones).
        let t = que == .ir ? t0.trimmingCharacters(in: .whitespacesAndNewlines) : Direcciones.texto(R.escrito(t0, puesto: puesto).trimmingCharacters(in: .whitespacesAndNewlines))
        switch que {
        case .nada, .secreto: return
        case .ir: cerrar(); nav.abrir(texto: t, persona: true)
        case .buscar: cerrar(); nav.buscar(t)
        case .alma: pedir(t, modo, nav, alTrabajar)
        }
    }

    private func pedir(_ t: String, _ modo: String, _ nav: Navegador, _ alTrabajar: @escaping () -> Void) {
        guard !enviando, nav.privada == nil else { return }
        guard R.cabe(t) else { error = R.fraseLargo; return }
        let url = nav.direccion, conPagina = pagina != .nueva && Los4AyudaReglas.disponible(url: url)
        if conPagina, !R.mismoSitio(alAbrir: sitioAlAbrir, ahora: nav.sitio) { sitioAlAbrir = nav.sitio; error = R.fraseCambio(nav.sitio); return }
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
            // En esta pestaña, sus pasos salen a la derecha (PasosPedido); en las de Los 4, se abren sus ventanas.
            if ok { self.cerrar(); if !(conPagina && PasosPedido.shared.en(nav.web)) { alTrabajar() } } else { self.error = frase }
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
    let ancho: CGFloat
    let deLado: Bool
    /// Hay una llamada abajo: aquí se vuelve a ella.
    let volverALaLlamada: (() -> Void)?
    let salir: () -> Void
    let alTrabajar: () -> Void
    @ViewBuilder let macros: () -> Macros

    private typealias R = NavegadorIslaReglas

    var body: some View {
        VStack(spacing: 8) {
            CampoNavegador(tono: .isla, invitacion: R.invitacion, alTrabajar: alTrabajar)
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
    }

    private var resto: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !nav.sitio.isEmpty {
                Label("Estás en " + nav.sitio, systemImage: nav.segura ? "lock.fill" : "lock.open")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(ColorPanel.suave).lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 12)
            }
            if let volverALaLlamada {
                Button { isla.cerrar(); volverALaLlamada() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "phone.fill").font(.system(size: 16, weight: .medium)).foregroundStyle(Color.almaCoral).frame(width: 26).accessibilityHidden(true)
                        Text("Volver a la llamada").font(.system(size: 15, weight: .semibold))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            OpcionesNavegador(tono: .isla, deLado: deLado, alTrabajar: alTrabajar)
            acciones
        }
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
            accion("Pestañas", "square.on.square") { isla.cerrar(); nav.mostrarPestanas() }
            accion("Inicio", BotonInicio.simbolo) { isla.cerrar(); salir() }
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

// MARK: - El campo y sus opciones (los mismos en la isla y en la barra de abajo)

struct TonoNavegador {
    let campo: Color, borde: Color, suave: Color, letra: Color
    static let isla = TonoNavegador(campo: ColorPanel.campo, borde: ColorPanel.borde, suave: ColorPanel.suave, letra: .almaFondo)
    static let abajo = TonoNavegador(campo: .white, borde: .almaBorde, suave: Color.almaTinta.opacity(0.72), letra: .almaTinta)
}

/// Donde se escribe: crece hasta cinco renglones y acepta un texto pegado. «Ir» hace la primera lectura.
struct CampoNavegador: View {
    @EnvironmentObject private var nav: Navegador
    @ObservedObject private var isla = NavegadorIsla.shared
    @FocusState private var enfocado: Bool
    let tono: TonoNavegador
    let invitacion: String
    let alTrabajar: () -> Void

    private typealias R = NavegadorIslaReglas

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            TextField("", text: $isla.texto, prompt: Text(invitacion).foregroundStyle(tono.suave), axis: .vertical)
                .lineLimit(isla.escrito.isEmpty ? 1...1 : 1...5)
                .focused($enfocado)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .keyboardType(.webSearch).submitLabel(.go)
                .onSubmit { ir() }
                .font(.system(size: 16)).foregroundStyle(tono.letra)
                .padding(.leading, 16).padding(.vertical, 12)
                .frame(minHeight: 46)
                .accessibilityLabel(invitacion)
            Button { isla.borrar() } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).frame(width: 46, height: 46).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isla.escrito.isEmpty ? "Cerrar" : "Borrar")
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(tono.campo))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(tono.borde, lineWidth: 1))
        .onChange(of: isla.texto) { antes, ahora in
            if R.esIr(antes: antes, ahora: ahora) { isla.texto = antes; ir() }
        }
        .onChange(of: enfocado) { _, f in
            nav.escribiendo = f
            if f { seleccionar() } else if isla.abajo, isla.escrito.isEmpty { isla.cerrar() }   // bajó el teclado sin escribir nada
        }
        .onChange(of: isla.enfocar) { _, _ in enfocado = true }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + isla.retraso) { enfocado = true } }
        .onDisappear { nav.escribiendo = false }
    }

    /// La dirección que ya estaba queda seleccionada: escribir la reemplaza.
    private func seleccionar() {
        guard !isla.puesto.isEmpty, isla.texto == isla.puesto else { return }
        DispatchQueue.main.async { UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil) }
    }
    private func ir() {
        if let q = isla.lecturas(nav).first { isla.hacer(q, isla.escrito, nav, alTrabajar: alTrabajar) }
        else if !isla.puesto.isEmpty, isla.texto == isla.puesto { isla.cerrar() }   // la misma página: ya está ahí
    }
}

/// Lo que se puede hacer con lo escrito o, sin escribir, tres sugerencias.
struct OpcionesNavegador: View {
    @EnvironmentObject private var nav: Navegador
    @ObservedObject private var isla = NavegadorIsla.shared
    @ObservedObject private var los4 = SesionesAgentes.shared
    let tono: TonoNavegador
    let deLado: Bool
    let alTrabajar: () -> Void

    private typealias R = NavegadorIslaReglas

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let e = isla.error { nota(e) }
            if R.que(isla.escrito) == .secreto { nota(IntencionReglas.fraseSecreto) }
            else if isla.escrito.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { sugerencias }
            else {
                let l = isla.lecturas(nav)
                ForEach(l, id: \.self) { q in lectura(q, principal: q == l.first) }
            }
        }
    }

    private func nota(_ t: String) -> some View {
        Text(t).font(.system(size: 13, weight: .medium)).foregroundStyle(tono.suave).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12)
    }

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
            if s.completa { isla.hacer(.alma, s.texto, modo: s.modo, nav, alTrabajar: alTrabajar) } else { isla.enfocar += 1 }
        }
        .disabled(isla.enviando)
        .accessibilityHint(s.completa ? "Se lo pide a Alma y Los 4" : "La escribe para que la termines")
    }

    @ViewBuilder private func lectura(_ q: R.Que, principal: Bool) -> some View {
        let t = isla.escrito.trimmingCharacters(in: .whitespacesAndNewlines)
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
    private func hacer(_ q: R.Que) { isla.hacer(q, isla.escrito, nav, alTrabajar: alTrabajar) }

    private var roca: some View { RocaAlma(diametro: 22).frame(width: 22, height: 22) }

    private func fila<I: View>(_ titulo: String, _ detalle: String?, principal: Bool, @ViewBuilder icono: () -> I, accion: @escaping () -> Void) -> some View {
        let i = icono()
        return Button(action: accion) {
            HStack(spacing: 12) {
                i.font(.system(size: 16, weight: .medium)).frame(width: 26).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titulo).font(.system(size: 15, weight: .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                    if let detalle { Text(detalle).font(.system(size: 12)).foregroundStyle(tono.suave).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(principal ? tono.campo : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - La barra de abajo

/// El cuadro de texto siempre a la vista (Juan, 24-dic-2026: «En la parte de abajo debe estar el botón de "navega con voz" y un
/// cuadro de texto») y, debajo, regresar, «Navega con la voz» y las pestañas; acostado y en iPad, un solo renglón. Va en su
/// propio espacio: la página termina donde ella empieza. Al escribir, sube encima del teclado con sus opciones. Al bajar la
/// página se encoge a una línea con el sitio; vuelve al subir o al tocarla. Deslizar los botones cambia de pestaña.
struct BarraNavegador: View {
    @EnvironmentObject private var nav: Navegador
    @ObservedObject private var isla = NavegadorIsla.shared
    @ObservedObject private var voz = NavegadorVoz.shared
    @ObservedObject private var arrastre = ArrastrePestanas.shared
    @ObservedObject private var pasos = PasosPedido.shared
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    let ancho: CGFloat
    /// La zona segura de abajo: parte de ella cuenta para tocar la línea encogida.
    let abajo: CGFloat
    let deLado: Bool
    /// La casita: siempre a la izquierda, con la barra entera o encogida.
    let alInicio: () -> Void
    let alTrabajar: () -> Void

    private typealias R = NavegadorIslaReglas
    /// Mientras la voz trabaja, la barra se queda entera.
    private var enLinea: Bool { nav.encogida && voz.fase == .quieta && !isla.abajo }
    private var renglon: Bool { R.enRenglon(ancho: Double(ancho)) }

    var body: some View {
        VStack(spacing: 0) {
            if !isla.abajo, pasos.en(nav.web) { AvisoPasos() }
            if isla.abajo { escribiendo }
            else if enLinea { linea }
            else {
                if let t = BotonNavegaVoz.frase(voz) {
                    Text(t).font(.subheadline.weight(.medium)).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .multilineTextAlignment(.center).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 20).padding(.top, 8)
                        .accessibilityHidden(true)   // el botón ya lo dice
                }
                if !renglon {
                    cuadro.padding(.horizontal, CGFloat(R.Medida.lados))
                        .frame(maxWidth: CGFloat(R.Medida.abajoAncho))
                        .frame(height: CGFloat(R.altoCuadro), alignment: .bottom)
                }
                botones
            }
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

    /// Con el teclado arriba: las opciones y, pegado al teclado, el campo.
    private var escribiendo: some View {
        VStack(spacing: 6) {
            ViewThatFits(in: .vertical) {
                OpcionesNavegador(tono: .abajo, deLado: deLado, alTrabajar: alTrabajar)
                ScrollView { OpcionesNavegador(tono: .abajo, deLado: deLado, alTrabajar: alTrabajar) }.scrollBounceBehavior(.basedOnSize)
            }
            CampoNavegador(tono: .abajo, invitacion: R.invitacionAbajo, alTrabajar: alTrabajar).layoutPriority(1)
        }
        .padding(.horizontal, CGFloat(R.Medida.lados)).padding(.vertical, 8)
        .frame(maxWidth: CGFloat(R.anchoBarra(ancho: Double(ancho))))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { isla.cerrar() }
    }

    /// En reposo dice el sitio (o invita a escribir). Una página sin cifrar lo avisa; que es segura lo dice el panel de la isla.
    private var cuadro: some View {
        let sitio = nav.recien ? "" : nav.sitio, avisa = !sitio.isEmpty && !nav.segura
        return Button { isla.escribirAbajo(nav) } label: {
            HStack(spacing: 8) {
                Image(systemName: avisa ? "exclamationmark.triangle.fill" : "magnifyingglass").font(.system(size: 14, weight: .semibold))
                Text(sitio.isEmpty ? R.invitacionAbajo : avisa ? sitio + " · no segura" : sitio)
                    .font(.system(size: 16)).lineLimit(1).minimumScaleFactor(0.8).truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .foregroundStyle(sitio.isEmpty || avisa ? TonoNavegador.abajo.suave : Color.almaTinta)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity).frame(height: CGFloat(R.Medida.tocar))
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.almaBorde, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(R.invitacionAbajo)
        .accessibilityValue(sitio.isEmpty ? "" : "Estás en " + sitio + (avisa ? ". Página no segura" : ""))
    }

    private var botones: some View {
        HStack(spacing: 0) {
            BotonInicio(accion: alInicio)
            Button { nav.atras() } label: { Image(systemName: "chevron.left").font(.system(size: 19, weight: .medium)).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).disabled(!nav.puedeAtras).opacity(nav.puedeAtras ? 1 : 0.35)
                .accessibilityLabel("Regresar")
            Spacer(minLength: CGFloat(R.Medida.hueco))
            if renglon {
                cuadro.frame(width: CGFloat(R.anchoCuadro(ancho: Double(ancho))))
                Spacer(minLength: CGFloat(R.Medida.hueco))
            }
            BotonNavegaVoz(ancho: CGFloat(R.anchoVoz(ancho: Double(ancho))))
            Spacer(minLength: CGFloat(R.Medida.hueco))
            BotonPestanas()
        }
        .padding(.horizontal, CGFloat(R.Medida.lados))
        .frame(maxWidth: CGFloat(R.anchoBarra(ancho: Double(ancho))))
        .frame(height: CGFloat(R.alto))
        .frame(maxWidth: .infinity)
        .offset(x: arrastre.activo ? arrastre.dx : 0)
        .overlay { BarraVecina() }
        .modifier(GestoPestanas(apagado: false))
        .clipped()
    }

    private var linea: some View {
        Button { nav.desencoger() } label: {
            HStack(spacing: 6) {
                if !nav.segura { Image(systemName: "exclamationmark.triangle.fill") }
                Text(nav.sitio).lineLimit(1).truncationMode(.middle)
            }
            .font(.system(size: 12, weight: .semibold))
            .frame(maxWidth: ancho * 0.66)
            .frame(maxWidth: .infinity).frame(height: CGFloat(R.altoLinea(abajo: Double(abajo))))
            .padding(.bottom, abajo).contentShape(Rectangle()).padding(.bottom, -abajo)   // se toca también en la franja de abajo
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mostrar los botones de abajo. Estás en " + nav.sitio + (nav.segura ? "" : ". Página no segura"))
        // La casita no se va con la barra encogida: el mismo lado, en el alto de la línea.
        .overlay(alignment: .leading) {
            Button(action: alInicio) {
                Image(systemName: BotonInicio.simbolo).font(.system(size: 14, weight: .semibold))
                    .frame(width: 58, height: CGFloat(R.altoLinea(abajo: Double(abajo))))
                    .padding(.bottom, abajo).contentShape(Rectangle()).padding(.bottom, -abajo)
            }
            .buttonStyle(.plain).accessibilityLabel(BotonInicio.nombre)
        }
    }
}
