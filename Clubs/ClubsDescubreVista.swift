import SwiftUI

/// DESCUBRE: los clubes abiertos de Clubs, como una revista (Juan eligió «C · Revista» en la prueba «Clubs, la red»,
/// 30-dic-2026). Arriba la búsqueda y las categorías; luego la portada (un club grande que cambia cada 3 h) y una sección
/// por categoría: su club más vivo a lo ancho y los demás en dos columnas. Tocar un club abre su ficha con «Pedir entrar».
/// Las reglas (orden, portada, búsqueda) viven en ClubsDescubreReglas; los clubes los da el servidor (fase 1: de ejemplo).
struct ClubsDescubreVista: View {
    let servidor: ClubsServidor
    let fondo: UInt32
    let oscuro: Bool
    @State private var clubs: [ClubsClub] = []
    @State private var cargando = true
    @State private var categoria: ClubsCategoria?
    @State private var busqueda = ""
    @State private var abierto: ClubsClub?

    /// La letra grande de la revista: la serif del título, más grande en la portada y en el club a lo ancho.
    static let letraPortada = TemaReglas.Estilo(nombre: "portada", tam: 34, familia: .titulos, peso: .medio)
    static let letraPrincipal = TemaReglas.Estilo(nombre: "principal", tam: 26, familia: .titulos, peso: .medio)

    var body: some View {
        let t = Tema.tintas(sobre: fondo)
        let secciones = ClubsDescubreReglas.secciones(clubs, categoria: categoria, busqueda: busqueda)
        let conPortada = categoria == nil && ClubsDescubreReglas.plano(busqueda).isEmpty
        VStack(alignment: .leading, spacing: 18) {
            buscador(t)
            categorias(t)
            if conPortada, let p = ClubsDescubreReglas.portada(clubs, ahora: Date()) {
                Button { abierto = p } label: { portada(p) }.buttonStyle(.plain)
            }
            ForEach(secciones) { s in seccion(s, t) }
            if !cargando && secciones.isEmpty {
                Text(ClubsDescubreReglas.vacio(busqueda: busqueda))
                    .font(Tema.letra(TemaReglas.cuerpo))
                    .foregroundStyle(t.suave)
                    .padding(.top, 8)
            }
        }
        .navigationDestination(item: $abierto) { c in
            ClubsFichaClub(club: c, servidor: servidor, fondo: fondo, oscuro: oscuro)
        }
        .task { await cargar() }
    }

    // MARK: - Arriba

    private func buscador(_ t: Tema.Tintas) -> some View {
        let tarjeta = ClubsTema.tarjeta(fondo, oscuro: oscuro)
        let tt = Tema.tintas(sobre: tarjeta)
        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(tt.suave).accessibilityHidden(true)
            TextField("Buscar clubes", text: $busqueda)
                .font(Tema.letra(TemaReglas.cuerpo))
                .foregroundStyle(tt.principal)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !busqueda.isEmpty {
                Button { busqueda = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(tt.suave)
                        .frame(minWidth: 32, minHeight: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Borrar la búsqueda")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Tema.color(tarjeta)))
    }

    private func categorias(_ t: Tema.Tintas) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                boton(nil, "Todas", t)
                ForEach(ClubsDescubreReglas.categorias(clubs), id: \.categoria) { c in
                    boton(c.categoria, c.categoria.nombre, t)
                }
            }
        }
    }

    private func boton(_ c: ClubsCategoria?, _ texto: String, _ t: Tema.Tintas) -> some View {
        let elegida = categoria == c
        let relleno = elegida ? TemaReglas.tintaSobre(fondo) : fondo
        return Button {
            withAnimation(.easeOut(duration: 0.2)) { categoria = c }
        } label: {
            Text(texto.uppercased())
                .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
                .tracking(1.2)
                .foregroundStyle(elegida ? Tema.color(TemaReglas.tintaSobre(relleno)) : t.principal)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(Capsule().fill(Tema.color(relleno)))
                .overlay(Capsule().stroke(t.suave.opacity(elegida ? 0 : 0.5), lineWidth: 1))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(elegida ? .isSelected : [])
    }

    // MARK: - La revista

    /// La portada: la categoría en versalitas, el nombre grande en serif, el lema y su línea, con el símbolo de fondo.
    private func portada(_ c: ClubsClub) -> some View {
        let tarjeta = ClubsTema.tarjeta(fondo, oscuro: oscuro)
        let tt = Tema.tintas(sobre: tarjeta)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("PORTADA · " + c.categoria.nombre.uppercased())
                    .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
                    .tracking(1.6)
                    .foregroundStyle(tt.acento)
                if c.esEjemplo { ClubsChip(texto: "Ejemplo", tintas: tt) }
            }
            Text(c.nombre)
                .font(Tema.letra(Self.letraPortada))
                .foregroundStyle(tt.principal)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
            Text(c.lema)
                .font(Tema.letra(TemaReglas.cuerpo))
                .foregroundStyle(tt.principal)
            Text(ClubsDescubreReglas.linea(c))
                .font(Tema.letra(TemaReglas.nota))
                .foregroundStyle(tt.suave)
        }
        .padding(.horizontal, 20)
        .padding(.top, 72)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            Image(systemName: c.categoria.simbolo)
                .font(.system(size: 96, weight: .ultraLight))
                .foregroundStyle(tt.suave.opacity(0.22))
                .padding(16)
                .accessibilityHidden(true)
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Tema.color(tarjeta)))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Portada. " + ClubsDescubreReglas.etiqueta(c))
        .accessibilityAddTraits(.isButton)
    }

    /// Una sección: el nombre de la categoría con su raya, el club más vivo a lo ancho y los demás en dos columnas.
    private func seccion(_ s: ClubsDescubreReglas.Seccion, _ t: Tema.Tintas) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Rectangle().fill(t.principal).frame(height: 1).padding(.bottom, 8)
                HStack(alignment: .firstTextBaseline) {
                    Text(s.categoria.nombre.uppercased())
                        .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
                        .tracking(1.6)
                        .foregroundStyle(t.principal)
                    Spacer()
                    Text(s.cuantos == 1 ? "1 club" : "\(s.cuantos) clubes")
                        .font(Tema.letra(TemaReglas.nota))
                        .foregroundStyle(t.suave)
                }
                Text(s.categoria.bajada)
                    .font(Tema.letra(TemaReglas.titulo))
                    .foregroundStyle(t.principal)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Button { abierto = s.principal } label: { principal(s.principal) }.buttonStyle(.plain)
            if !s.resto.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12, alignment: .top), GridItem(.flexible(), spacing: 12, alignment: .top)],
                          alignment: .leading, spacing: 12) {
                    ForEach(s.resto) { c in
                        Button { abierto = c } label: { chico(c) }.buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.top, 6)
    }

    /// El club a lo ancho de una sección: símbolo, nombre en serif, lema y línea.
    private func principal(_ c: ClubsClub) -> some View {
        let tarjeta = ClubsTema.tarjeta(fondo, oscuro: oscuro)
        let tt = Tema.tintas(sobre: tarjeta)
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: c.categoria.simbolo)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(tt.acento)
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(c.nombre)
                    .font(Tema.letra(Self.letraPrincipal))
                    .foregroundStyle(tt.principal)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(c.lema)
                    .font(Tema.letra(TemaReglas.cuerpo))
                    .foregroundStyle(tt.principal)
                Text(ClubsDescubreReglas.linea(c))
                    .font(Tema.letra(TemaReglas.nota))
                    .foregroundStyle(tt.suave)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Tema.color(tarjeta)))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ClubsDescubreReglas.etiqueta(c))
        .accessibilityAddTraits(.isButton)
    }

    /// Un club chico (las dos columnas): nombre en serif, lema y cuántas personas.
    private func chico(_ c: ClubsClub) -> some View {
        let tt = Tema.tintas(sobre: fondo)
        return VStack(alignment: .leading, spacing: 4) {
            Text(c.nombre)
                .font(Tema.letra(TemaReglas.subtitulo))
                .foregroundStyle(tt.principal)
                .lineLimit(2)
            Text(c.lema)
                .font(Tema.letra(TemaReglas.nota))
                .foregroundStyle(tt.principal)
                .lineLimit(3)
            Text(ClubsDescubreReglas.personas(c.personas))
                .font(Tema.letra(TemaReglas.nota))
                .foregroundStyle(tt.suave)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
        .overlay(alignment: .top) { Rectangle().fill(tt.suave.opacity(0.35)).frame(height: 1) }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ClubsDescubreReglas.etiqueta(c))
        .accessibilityAddTraits(.isButton)
    }

    @MainActor
    private func cargar() async {
        clubs = (try? await servidor.descubre()) ?? []
        cargando = false
    }
}

/// La ficha de un club de Descubre: su categoría, nombre, lema, su línea y «Pedir entrar». En la fase 1 (ejemplo) pedir
/// entrar dice que llega con el servidor (ClubsFallo.soloConServidor), sin red.
struct ClubsFichaClub: View {
    let club: ClubsClub
    let servidor: ClubsServidor
    let fondo: UInt32
    let oscuro: Bool
    @State private var aviso: String?
    @State private var pidiendo = false
    @Environment(\.dismiss) private var cerrar

    var body: some View {
        let t = Tema.tintas(sobre: fondo)
        let lleno = TemaReglas.tintaSobre(fondo)
        VStack(alignment: .leading, spacing: 0) {
            ClubsCabecera(volver: "DESCUBRE", titulo: club.nombre, etiqueta: club.esEjemplo ? "Ejemplo" : nil,
                          detalle: club.categoria.nombre, tintas: t) { cerrar() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: club.categoria.simbolo)
                        .font(.system(size: 44, weight: .ultraLight))
                        .foregroundStyle(t.acento)
                        .accessibilityHidden(true)
                    Text(club.lema)
                        .font(Tema.letra(TemaReglas.titulo))
                        .foregroundStyle(t.principal)
                    Text(ClubsDescubreReglas.linea(club))
                        .font(Tema.letra(TemaReglas.cuerpo))
                        .foregroundStyle(t.suave)
                    Button {
                        Task { await pedir() }
                    } label: {
                        Text("Pedir entrar")
                            .font(Tema.letra(TemaReglas.cuerpo, .seminegrita))
                            .foregroundStyle(Tema.color(TemaReglas.tintaSobre(lleno)))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Capsule().fill(Tema.color(lleno)))
                    }
                    .buttonStyle(.plain)
                    .disabled(pidiendo)
                    .padding(.top, 8)
                    if let a = aviso {
                        Text(a)
                            .font(Tema.letra(TemaReglas.nota))
                            .foregroundStyle(t.suave)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 40)
            }
        }
        .background(Tema.color(fondo).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    @MainActor
    private func pedir() async {
        pidiendo = true
        defer { pidiendo = false }
        do {
            try await servidor.pedirEntrar(club: club.id)
            aviso = "Listo: le avisamos al club."
        } catch let f as ClubsFallo {
            aviso = ClubsDescubreReglas.aviso(f)
        } catch {
            aviso = "No se pudo pedir. Prueba otra vez."
        }
    }
}
