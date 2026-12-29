import SwiftUI

/// Tus mundos: las páginas que abrió la persona, ordenadas por Mundo › Carpeta (MundoReglas; specs/2026-12-26-un-solo-orden).
/// Tres formas de ver lo mismo, y arriba se cambia (Juan, 26-dic-2026): Carpetas (de fábrica), Barra o Estantes. Se entra desde la
/// cuadrícula de pestañas. Solo se enseña lo que ya está conectado: hoy, las páginas.
final class MundosPantalla: ObservableObject {
    typealias M = MundoReglas
    @Published private(set) var tablero: M.Tablero?
    /// Por qué no hay nada que enseñar: nadie entró con su cuenta, o el teléfono no dejó leer.
    @Published private(set) var falta: String?
    @Published var aviso: String?

    func cargar() { MundosGuardados.shared.mirar { [weak self] t, r in self?.poner(t, r) } }
    func aplicar(_ c: M.Cambio) { MundosGuardados.shared.aplicar(c) { [weak self] t, r in self?.poner(t, r) } }
    func quitar(_ f: M.Ficha) { MundosGuardados.shared.quitarPagina(f.pieza.ref) { [weak self] t, r in self?.poner(t, r) } }
    func borrar() { MundosGuardados.shared.borrarPaginas { [weak self] t, r in self?.poner(t, r) } }
    func permitir(_ si: Bool) { MundosGuardados.shared.permitir(si) { [weak self] t, r in self?.poner(t, r) } }
    /// Cambió la cuenta: lo que había en la pantalla se quita antes de volver a preguntar.
    func otraCuenta() { tablero = nil; falta = nil; aviso = nil; cargar() }

    private func poner(_ t: M.Tablero?, _ r: M.Rechazo?) {
        tablero = t
        falta = nil
        switch r {
        case .sinCuenta?: falta = "Entra a Alma con tu cuenta para ver tus mundos."
        case .noSeLeyo?: falta = "No pude abrir tus mundos. Desbloquea el teléfono y vuelve a entrar."
        case .noSeGuardo?: aviso = "No se pudo guardar el cambio en tu teléfono. Lo intento otra vez en un momento."
        case .sinNombre?: aviso = "Escribe un nombre."
        case .repetido?: aviso = "Ya hay uno con ese nombre."
        case .noExiste?: aviso = "Eso ya no está aquí."
        case nil: break
        }
    }
}

/// «¿Guardo las páginas que abres?»: empieza sin guardar nada. Sale la primera vez en Tus mundos y una sola vez en la cuadrícula.
struct PreguntaMundos: View {
    let contestar: (Bool) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("¿Guardo las páginas que abres para ordenártelas? Se quedan en tu teléfono.")
                .font(Tema.letra(TemaReglas.cuerpo, .medio)).foregroundStyle(Tema.color(TemaReglas.tinta)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button { contestar(true) } label: {
                    Text("Sí").font(Tema.letra(TemaReglas.cuerpo, .medio)).foregroundStyle(.white)
                        .padding(.horizontal, 24).frame(minHeight: 44).background(Capsule().fill(Tema.color(TemaReglas.tinta)))
                }
                Button { contestar(false) } label: {
                    Text("Ahora no").font(Tema.letra(TemaReglas.cuerpo, .medio)).foregroundStyle(Tema.color(TemaReglas.tinta))
                        .padding(.horizontal, 18).frame(minHeight: 44).overlay(Capsule().stroke(Color.almaBorde, lineWidth: 1)).contentShape(Capsule())
                }
            }
            .buttonStyle(.plain)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.almaBorde, lineWidth: 0.5))
    }
}

struct MundosVista: View {
    typealias M = MundoReglas
    let volver: () -> Void
    @EnvironmentObject private var nav: Navegador
    @StateObject private var p = MundosPantalla()
    @AppStorage("mundos.vista") private var vistaGuardada = M.Vista.deFabrica.rawValue

    private enum Donde: Equatable { case inicio, mundo(String), carpeta(String), confirmar }
    @State private var donde: Donde = .inicio
    /// El mundo elegido en Barra y en Estantes.
    @State private var elegido = ""
    @State private var abiertas: Set<String> = []
    @State private var consulta = ""

    private enum Pide: Equatable { case mundo, carpeta(String), renombrar(String) }
    @State private var pide: Pide?
    @State private var nombre = ""
    @State private var preguntaBorrar = false
    /// Acaba de apagarlo y hay páginas guardadas: ¿se borran también?
    @State private var ofreceBorrar = false

    init(volver: @escaping () -> Void) { self.volver = volver }

    private var vista: M.Vista { M.Vista.guardada(vistaGuardada) }

    var body: some View {
        VStack(spacing: 0) {
            arriba
            if let t = p.tablero {
                ScrollView {
                    contenido(t)
                        .frame(maxWidth: 760, alignment: .leading)
                        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 32)
                        .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .background(fondo(t).ignoresSafeArea(edges: .bottom))
            } else {
                Spacer()
                if let f = p.falta {
                    Text(f)
                        .font(Tema.letra(TemaReglas.cuerpo)).multilineTextAlignment(.center).padding(32)
                }
                Spacer()
            }
        }
        .foregroundStyle(tinta)
        .background(Color.almaFondo.ignoresSafeArea())
        .environment(\.colorScheme, .light)   // como la cuadrícula de pestañas, que es siempre clara
        .onAppear { p.cargar() }
        .onReceive(NotificationCenter.default.publisher(for: MundosGuardados.cuentaNueva)) { _ in donde = .inicio; consulta = ""; p.otraCuenta() }
        .alert(tituloPide, isPresented: Binding(get: { pide != nil }, set: { if !$0 { pide = nil } })) {
            TextField("Nombre", text: $nombre)
            Button("Guardar") { guardarNombre() }
            Button("Cancelar", role: .cancel) {}
        }
        .alert(p.aviso ?? "", isPresented: Binding(get: { p.aviso != nil }, set: { if !$0 { p.aviso = nil } })) {
            Button("Bien", role: .cancel) {}
        }
        .confirmationDialog("¿Borrar todas tus páginas guardadas?", isPresented: $preguntaBorrar, titleVisibility: .visible) {
            Button("Borrar mis páginas", role: .destructive) { p.borrar(); donde = .inicio }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Tus mundos y carpetas se quedan. Las pestañas abiertas también. No se puede deshacer.") }
        .alert("Ya no guardo las páginas que abres", isPresented: $ofreceBorrar) {
            Button("Borrar lo guardado", role: .destructive) { p.borrar(); donde = .inicio }
            Button("Dejarlo", role: .cancel) {}
        } message: { Text("¿Borro también las que ya estaban guardadas? No se puede deshacer.") }
    }

    // MARK: - Arriba

    private var arriba: some View {
        VStack(spacing: 8) {
            HStack {
                Button { atras() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                        Text(donde == .inicio ? "Pestañas" : textoAtras).font(Tema.letra(TemaReglas.cuerpo, .medio)).lineLimit(1)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                menu
            }
            Picker("Cómo se ve", selection: Binding(get: { vista }, set: { v in vistaGuardada = v.rawValue; donde = .inicio; consulta = "" })) {
                ForEach(M.Vista.allCases) { v in Text(v.nombre).tag(v) }
            }
            .pickerStyle(.segmented)
        }
        .frame(maxWidth: 760)
        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 10)
    }

    private var textoAtras: String {
        if case .carpeta(let c) = donde, let t = p.tablero, vista == .carpetas, let x = t.estado.carpetas.first(where: { $0.id == c }) {
            return t.mundos.first { $0.id == x.mundo }?.nombre ?? "Tus mundos"
        }
        return "Tus mundos"
    }

    private func atras() {
        switch donde {
        case .inicio: volver()
        case .mundo, .confirmar: donde = .inicio
        case .carpeta(let c):
            let m = p.tablero?.estado.carpetas.first { $0.id == c }?.mundo
            donde = vista == .carpetas ? m.map { Donde.mundo($0) } ?? .inicio : .inicio
        }
    }

    /// El mundo que se está viendo, para crear una carpeta en él o cambiarle el nombre.
    private var aqui: M.Mundo? {
        guard let t = p.tablero else { return nil }
        var id: String?
        switch donde {
        case .mundo(let m): id = m
        case .carpeta(let c): id = t.estado.carpetas.first { $0.id == c }?.mundo
        case .inicio: id = vista == .carpetas ? nil : actual(t)?.id
        case .confirmar: id = nil
        }
        return id.flatMap { i in i == M.porOrdenar.id ? nil : t.mundos.first { $0.id == i } }
    }

    private var menu: some View {
        Menu {
            Button { pedir(.mundo) } label: { Label("Nuevo mundo", systemImage: "plus") }
            if let m = aqui {
                Button { pedir(.carpeta(m.id)) } label: { Label("Nueva carpeta en \(m.nombre)", systemImage: "folder.badge.plus") }
                Button { pedir(.renombrar(m.id), m.nombre) } label: { Label("Cambiar el nombre de \(m.nombre)", systemImage: "pencil") }
            }
            Divider()
            Toggle("Guardar las páginas que abro", isOn: Binding(get: { guarda }, set: { si in p.permitir(si); if !si && hayPaginas { ofreceBorrar = true } }))
            if hayPaginas {
                Button(role: .destructive) { preguntaBorrar = true } label: { Label("Borrar mis páginas…", systemImage: "trash") }
            }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .disabled(p.tablero == nil)
        .accessibilityLabel("Más")
    }

    private var guarda: Bool { p.tablero?.estado.permiso == .si }
    private var hayPaginas: Bool { p.tablero?.estado.piezas.isEmpty == false }

    private func pedir(_ q: Pide, _ como: String = "") { nombre = como; pide = q }
    private var tituloPide: String {
        switch pide {
        case .carpeta?: return "Nueva carpeta"
        case .renombrar?: return "Cambiar el nombre"
        default: return "Nuevo mundo"
        }
    }
    private func guardarNombre() {
        switch pide {
        case .mundo?: p.aplicar(.nuevoMundo(id: UUID().uuidString, nombre: nombre))
        case .carpeta(let m)?: p.aplicar(.nuevaCarpeta(id: UUID().uuidString, nombre: nombre, mundo: m))
        case .renombrar(let m)?: p.aplicar(.renombrarMundo(m, nombre: nombre))
        case nil: break
        }
    }

    // MARK: - Lo de en medio

    /// En Barra, el mundo pinta toda la pantalla: la letra va clara.
    private func pintado(_ t: M.Tablero) -> M.Mundo? {
        guard vista == .barra, donde == .inicio else { return nil }
        return actual(t)
    }
    private func fondo(_ t: M.Tablero) -> Color { pintado(t).map { Tema.color(M.color($0.id)) } ?? Color.almaFondo }
    private let tinta = Tema.color(TemaReglas.tinta)
    private let suave = Tema.color(TemaReglas.tintaSuave)

    private func actual(_ t: M.Tablero) -> M.Mundo? { t.mundos.first { $0.id == elegido } ?? t.mundos.first }

    @ViewBuilder private func contenido(_ t: M.Tablero) -> some View {
        switch donde {
        case .confirmar: confirmar(t)
        case .mundo(let m): dentroDeMundo(t, m)
        case .carpeta(let c): dentroDeCarpeta(t, c)
        case .inicio:
            if t.estado.permiso == .sinPreguntar { PreguntaMundos { p.permitir($0) }.padding(.vertical, 8) }
            if t.mundos.isEmpty {
                vacio(t)
            } else {
                switch vista {
                case .carpetas: carpetas(t)
                case .barra: barra(t)
                case .estantes: estantes(t)
                }
            }
        }
    }

    private func vacio(_ t: M.Tablero) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            titulo("Tus mundos")
            Text(t.estado.permiso == .no ? "No se guarda ninguna página. Si cambias de idea, enciéndelo en el menú de arriba."
                 : "Aquí quedan las páginas que abras tú, ya ordenadas. Lo que abren Los 4 no entra, y Alma deja fuera bancos, contraseñas y pagos. Todo se queda en este teléfono, protegido con el código de tu iPhone.")
                .font(Tema.letra(TemaReglas.cuerpo)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 12)
    }

    private func titulo(_ s: String) -> some View {
        Text(s).font(Tema.letra(TemaReglas.titulo)).accessibilityAddTraits(.isHeader)
    }

    private func buscador(claro: Bool = false) -> some View {
        TextField("", text: $consulta, prompt: Text("Buscar en tus mundos").foregroundColor(claro ? Color.white.opacity(0.85) : suave))
            .font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(claro ? Color.white : tinta)
            .autocorrectionDisabled().submitLabel(.search)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .background(Capsule().fill(claro ? Color.white.opacity(0.14) : Color.white))
            .overlay(Capsule().stroke(claro ? Color.white.opacity(0.25) : Color.almaBorde, lineWidth: 0.5))
            .accessibilityLabel("Buscar en tus mundos")
    }

    private var buscando: Bool { !M.palabras(consulta).isEmpty }

    @ViewBuilder private func resultados(_ t: M.Tablero, claro: Bool = false) -> some View {
        let r = t.buscar(consulta)
        if r.isEmpty {
            Text("Nada con esas palabras.").font(Tema.letra(TemaReglas.cuerpo)).padding(.vertical, 12)
        } else {
            filas(r, t, claro: claro, conLugar: true)
        }
    }

    @ViewBuilder private func avisoConfirmar(_ t: M.Tablero) -> some View {
        let n = t.porConfirmar.count
        if n > 0 {
            Button { donde = .confirmar } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Por confirmar").font(Tema.letra(TemaReglas.cuerpo, .seminegrita))
                        Text(n == 1 ? "1 página espera que digas dónde va" : "\(n) páginas esperan que digas dónde van")
                            .font(Tema.letra(TemaReglas.nota)).foregroundStyle(suave)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(suave)
                }
                .foregroundStyle(tinta)
                .padding(16)
                .background(tarjeta)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var tarjeta: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.almaBorde, lineWidth: 0.5))
    }

    private static func cuantas(_ n: Int) -> String { n == 0 ? "Nada todavía" : n == 1 ? "1 página" : "\(n) páginas" }

    // MARK: - Carpetas (de fábrica)

    private func carpetas(_ t: M.Tablero) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            titulo("Tus mundos")
            buscador()
            if buscando { resultados(t) } else {
                avisoConfirmar(t)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 20) {
                    ForEach(t.mundos) { m in carpetaDe(m, t) }
                }
                .padding(.top, 8)
            }
        }
    }

    private func carpetaDe(_ m: M.Mundo, _ t: M.Tablero) -> some View {
        let nombres = t.carpetas(m.id).prefix(3).map { $0.nombre }.joined(separator: ", ")
        let color = Tema.color(M.color(m.id))
        return Button { donde = .mundo(m.id) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: M.simbolo(m.id)).font(.system(size: 24, weight: .medium))
                Spacer(minLength: 12)
                Text(m.nombre).font(Tema.letra(TemaReglas.subtitulo, .seminegrita)).lineLimit(2).multilineTextAlignment(.leading)
                Text(nombres.isEmpty ? MundosVista.cuantas(t.todo(m.id).count) : nombres).font(Tema.letra(TemaReglas.nota)).lineLimit(2).multilineTextAlignment(.leading)
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
            .background(FormaCarpeta().fill(color).padding(.top, -10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func dentroDeMundo(_ t: M.Tablero, _ id: String) -> some View {
        let cs = t.carpetas(id), sueltas = t.sueltas(id)
        return VStack(alignment: .leading, spacing: 14) {
            titulo(t.estado.mundos.first { $0.id == id }?.nombre ?? "")
            if !cs.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(cs) { c in
                        Button { donde = .carpeta(c.id) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(c.nombre).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).lineLimit(2).multilineTextAlignment(.leading)
                                Text(MundosVista.cuantas(t.dentro(c).count)).font(Tema.letra(TemaReglas.nota)).foregroundStyle(suave)
                            }
                            .padding(14).frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                            .background(tarjeta).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if sueltas.isEmpty && cs.isEmpty { nadaAqui } else { filas(sueltas, t) }
        }
    }

    private func dentroDeCarpeta(_ t: M.Tablero, _ id: String) -> some View {
        let c = t.estado.carpetas.first { $0.id == id }
        let fs = c.map { t.dentro($0) } ?? []
        return VStack(alignment: .leading, spacing: 14) {
            titulo(c?.nombre ?? "")
            if fs.isEmpty { nadaAqui } else { filas(fs, t) }
        }
    }

    private var nadaAqui: some View {
        Text("Todavía no hay nada aquí. Mueve una página con su botón de tres puntos.")
            .font(Tema.letra(TemaReglas.cuerpo)).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Barra

    @ViewBuilder private func barra(_ t: M.Tablero) -> some View {
        if let m = actual(t) {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(t.mundos) { x in
                            Button { elegido = x.id } label: {
                                Image(systemName: M.simbolo(x.id)).font(.system(size: 18, weight: .medium)).frame(width: 48, height: 44)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(x.id == m.id ? 0.24 : 0)))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(x.nombre)
                            .accessibilityAddTraits(x.id == m.id ? .isSelected : [])
                        }
                    }
                    .padding(4)
                }
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.2)))
                titulo(m.nombre)
                buscador(claro: true)
                if buscando { resultados(t, claro: true) } else {
                    ForEach(t.carpetas(m.id)) { c in carpetaEnBarra(c, t) }
                    filas(t.sueltas(m.id), t, claro: true)
                }
            }
            .foregroundStyle(.white)
        }
    }

    @ViewBuilder private func carpetaEnBarra(_ c: M.Carpeta, _ t: M.Tablero) -> some View {
        let abierta = abiertas.contains(c.id)
        let fs = t.dentro(c)
        Button { if abierta { abiertas.remove(c.id) } else { abiertas.insert(c.id) } } label: {
            HStack(spacing: 12) {
                Image(systemName: abierta ? "folder.fill" : "folder").font(.system(size: 18, weight: .medium)).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.nombre).font(Tema.letra(TemaReglas.cuerpo, .medio)).lineLimit(1)
                    Text(MundosVista.cuantas(fs.count)).font(Tema.letra(TemaReglas.nota))
                }
                Spacer(minLength: 0)
                Image(systemName: abierta ? "chevron.down" : "chevron.right").font(.system(size: 13, weight: .semibold))
            }
            .frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(abierta ? "Abierta" : "Cerrada")
        if abierta { filas(fs, t, claro: true).padding(.leading, 20) }
    }

    // MARK: - Estantes

    @ViewBuilder private func estantes(_ t: M.Tablero) -> some View {
        if let m = actual(t) {
            VStack(alignment: .leading, spacing: 14) {
                titulo("Tus mundos")
                buscador()
                if buscando { resultados(t) } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(t.mundos) { x in
                                Button { elegido = x.id } label: {
                                    Label(x.nombre, systemImage: M.simbolo(x.id)).font(Tema.letra(TemaReglas.cuerpo, .medio))
                                        .foregroundStyle(x.id == m.id ? Color.white : tinta)
                                        .padding(.horizontal, 16).frame(minHeight: 44)
                                        .background(Capsule().fill(x.id == m.id ? Tema.color(M.color(x.id)) : Color.white))
                                        .overlay(Capsule().stroke(Color.almaBorde, lineWidth: x.id == m.id ? 0 : 0.5))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(x.id == m.id ? .isSelected : [])
                            }
                        }
                    }
                    avisoConfirmar(t)
                    ForEach(t.carpetas(m.id)) { c in estante(c.nombre, t.dentro(c), t, m) }
                    estante(t.carpetas(m.id).isEmpty ? "Páginas" : "Sin carpeta", t.sueltas(m.id), t, m)
                    if t.todo(m.id).isEmpty { nadaAqui }
                }
            }
        }
    }

    @ViewBuilder private func estante(_ nombre: String, _ fs: [M.Ficha], _ t: M.Tablero, _ m: M.Mundo) -> some View {
        if !fs.isEmpty {
            Text(nombre).font(Tema.letra(TemaReglas.subtitulo)).accessibilityAddTraits(.isHeader).padding(.top, 6)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(fs, id: \.pieza.id) { f in
                        Button { abrir(f) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tema.color(M.color(m.id)))
                                    Text(inicial(f)).font(Tema.letra(TemaReglas.titulo)).foregroundStyle(.white)
                                }
                                .frame(width: 148, height: 104)
                                Text(f.pieza.titulo).font(Tema.letra(TemaReglas.cuerpo, .medio)).lineLimit(2).multilineTextAlignment(.leading)
                                Text(sitio(f)).font(Tema.letra(TemaReglas.nota)).foregroundStyle(suave).lineLimit(1)
                            }
                            .frame(width: 148, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .contextMenu { acciones(f, t) }
                    }
                }
            }
        }
    }

    // MARK: - Una página

    private func sitio(_ f: M.Ficha) -> String { NavegadorReglas.sitioPestana(f.pieza.ref) }
    private func inicial(_ f: M.Ficha) -> String { String(sitio(f).prefix(1)).uppercased() }

    private func abrir(_ f: M.Ficha) { nav.abrirDeMundos(f.pieza.ref) }

    private func filas(_ fs: [M.Ficha], _ t: M.Tablero, claro: Bool = false, conLugar: Bool = false) -> some View {
        LazyVStack(alignment: .leading, spacing: 4) {
            ForEach(fs, id: \.pieza.id) { f in fila(f, t, claro: claro, conLugar: conLugar) }
        }
    }

    private func fila(_ f: M.Ficha, _ t: M.Tablero, claro: Bool, conLugar: Bool) -> some View {
        HStack(spacing: 4) {
            Button { abrir(f) } label: {
                HStack(spacing: 12) {
                    Text(inicial(f)).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).frame(width: 36, height: 36)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(claro ? Color.white.opacity(0.16) : Color.white))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.pieza.titulo).font(Tema.letra(TemaReglas.cuerpo, .medio)).lineLimit(1)
                        Text(conLugar ? M.ruta(f.lugar, t.estado) : sitio(f)).font(Tema.letra(TemaReglas.nota)).foregroundStyle(claro ? Color.white : suave).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 52).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            Menu { acciones(f, t) } label: {
                Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Mover o quitar \(f.pieza.titulo)")
        }
        .foregroundStyle(claro ? Color.white : tinta)
    }

    @ViewBuilder private func acciones(_ f: M.Ficha, _ t: M.Tablero) -> some View {
        Menu("Mover a") { lugares(f, t) }
        Button(role: .destructive) { p.quitar(f) } label: { Label("Quitar de tus mundos", systemImage: "trash") }
    }

    /// Todos los mundos, también los que todavía no se ven porque están vacíos, y las carpetas de cada uno.
    @ViewBuilder private func lugares(_ f: M.Ficha, _ t: M.Tablero) -> some View {
        ForEach(t.estado.mundos.filter { $0.id != M.porOrdenar.id }) { m in
            let cs = t.carpetas(m.id)
            if cs.isEmpty {
                Button(m.nombre) { p.aplicar(.mover(pieza: f.pieza.id, a: .mundo(m.id))) }
            } else {
                Menu(m.nombre) {
                    Button("Sin carpeta") { p.aplicar(.mover(pieza: f.pieza.id, a: .mundo(m.id))) }
                    ForEach(cs) { c in Button(c.nombre) { p.aplicar(.mover(pieza: f.pieza.id, a: .carpeta(c.id))) } }
                }
            }
        }
    }

    // MARK: - Por confirmar

    private func confirmar(_ t: M.Tablero) -> some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            titulo("Por confirmar")
            Text(t.porConfirmar.isEmpty ? "Todo quedó en su lugar." : "Alma no está segura de estas. Lo que digas lo recuerda para la próxima.")
                .font(Tema.letra(TemaReglas.cuerpo)).fixedSize(horizontal: false, vertical: true)
            ForEach(t.porConfirmar, id: \.pieza.id) { f in
                VStack(alignment: .leading, spacing: 10) {
                    Button { abrir(f) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.pieza.titulo).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).lineLimit(2).multilineTextAlignment(.leading)
                            Text(sitio(f)).font(Tema.letra(TemaReglas.nota)).foregroundStyle(suave).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if let l = f.sugerido {
                        Text("Iría en " + M.ruta(l, t.estado)).font(Tema.letra(TemaReglas.cuerpo))
                    }
                    HStack(spacing: 8) {
                        if let l = f.sugerido {
                            Button { p.aplicar(.mover(pieza: f.pieza.id, a: l)) } label: {
                                Text("Está bien").font(Tema.letra(TemaReglas.cuerpo, .medio)).foregroundStyle(.white)
                                    .padding(.horizontal, 18).frame(minHeight: 44).background(Capsule().fill(tinta))
                            }
                            .buttonStyle(.plain)
                        }
                        Menu { lugares(f, t) } label: {
                            Text(f.sugerido == nil ? "Elegir lugar" : "Otro lugar").font(Tema.letra(TemaReglas.cuerpo, .medio)).foregroundStyle(tinta)
                                .padding(.horizontal, 18).frame(minHeight: 44).overlay(Capsule().stroke(Color.almaBorde, lineWidth: 1))
                        }
                    }
                }
                .padding(16).background(tarjeta)
            }
        }
    }
}

/// Una carpeta con su pestaña arriba a la izquierda.
private struct FormaCarpeta: Shape {
    func path(in r: CGRect) -> Path {
        let ceja: CGFloat = 10
        var p = Path()
        p.addRoundedRect(in: CGRect(x: r.minX, y: r.minY, width: r.width * 0.46, height: ceja * 3), cornerSize: CGSize(width: 9, height: 9))
        p.addRoundedRect(in: CGRect(x: r.minX, y: r.minY + ceja, width: r.width, height: r.height - ceja), cornerSize: CGSize(width: 18, height: 18))
        return p
    }
}
