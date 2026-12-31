import Charts
import PhotosUI
import SwiftUI

/// «Mi cuerpo», la primera pantalla de Body Skills dentro de Alma (Juan, 29-dic-2026: «Estos son mis stats para que podamos
/// actualizarlo en los stats de alma en mi body»). Arriba, la edad por componente; luego la flexibilidad con cada lado y su
/// diferencia; lo de Apple Salud, que llega solo; los ejercicios con la app que los guardó; y el avance por fecha. Lo que Salud
/// no guarda entra con «Traer una captura», que se lee en el teléfono y la persona revisa antes de guardar. El peso sale oculto
/// y se puede apagar. Se abre desde la portada de Health y se vuelve a ella con la flecha. Las cuentas: BodySkillsReglas y
/// BodySkillsCapturaReglas; lo guardado, MiCuerpoModelo.
struct MiCuerpoVista: View {
    /// Lo que se puede ver en el avance: un componente, o los dos lados de una zona.
    enum Serie: Hashable { case componente(BodySkillsComponente), zona(BodySkillsZona) }
    private struct Punto: Identifiable { let lado: String; let fecha: Date; let valor: Int; var id: String { "\(lado)\(fecha.timeIntervalSince1970)" } }

    @StateObject private var m = MiCuerpoModelo()
    @Environment(\.dismiss) private var cerrar
    @Environment(\.scenePhase) private var fase
    @State private var elegidas: [PhotosPickerItem] = []
    @State private var pesoVisible = false
    @State private var borrarTodo = false
    @State private var borrarDia: String?
    @State private var serie: Serie?
    @State private var tapada = UIScreen.main.isCaptured

    private var hoy: String { BodySkillsReglas.dia(Date()) }
    private var mediciones: [BodySkillsMedicion] { m.guardado.mediciones }

    var body: some View {
        VStack(spacing: 0) {
            // La firma queda fuera de la tapa: siempre se puede salir.
            firma
            ZStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 30) {
                        titulo
                        componentes
                        flexibilidad
                        salud
                        ejercicios
                        avance
                        pie
                    }
                    .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 40)
                    .frame(maxWidth: 640).frame(maxWidth: .infinity)
                }
                if tapada { MiCuerpoTapa() }
            }
        }
        .foregroundStyle(Tinta.tinta)
        .background(Tinta.papel.ignoresSafeArea())
        .statusBarHidden(false)
        .preferredColorScheme(.light)
        .modifier(MiCuerpoVigia(tapada: $tapada))
        .onAppear { m.refresca() }
        .onDisappear { m.sale() }
        // Al volver a Alma se lee otra vez; al salir, el peso vuelve a quedar oculto.
        .onChange(of: fase) { _, f in if f == .active { m.refresca() } else { pesoVisible = false } }
        .onChange(of: elegidas) { _, n in
            guard !n.isEmpty else { return }
            m.trae(n); elegidas = []
        }
        .sheet(item: $m.revision) { r in MiCuerpoRevision(r: r) { m.guarda($0, fecha: $1) } }
    }

    private var firma: some View {
        HStack {
            Button { Portal.shared.pasar(tono: .claro) { cerrar() } } label: {
                HStack(spacing: 8) { Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold)); Text("HEALTH").tracking(3.5) }
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Volver a Health")
            Spacer()
            Text("MI CUERPO").tracking(3.5).accessibilityHidden(true)
        }
        .font(Tipo.sans(11, .medium)).lineLimit(1).minimumScaleFactor(0.7)
        .padding(.horizontal, 24).padding(.top, 4)
    }

    // MARK: - Arriba

    private var titulo: some View {
        VStack(alignment: .leading, spacing: 14) {
            Titulo("Mi cuerpo,", "a mi ritmo.")
            Text("\(BodySkillsReglas.aviso) \(BodySkillsReglas.privado)").font(Tipo.sans(14)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true)
            if m.leyendo {
                HStack(spacing: 12) { ProgressView().tint(Tinta.tinta); Text("Leyendo tu captura…").font(Tipo.sans(14)) }.frame(height: 54)
            } else {
                PhotosPicker(selection: $elegidas, maxSelectionCount: BodySkillsCapturaReglas.maximas, matching: .images) { PildoraDibujo(t: "Traer una captura") }
                    .buttonStyle(Presion())
                    .accessibilityHint("Elige una o varias capturas de la app de tu gimnasio. Se leen en tu teléfono y las revisas antes de guardar")
            }
            if let a = m.roto ? BodySkillsReglas.noSeAbre : m.aviso {
                Text(a).font(Tipo.sans(14, .medium)).fixedSize(horizontal: false, vertical: true)
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 20).fill(.white))
            }
        }
        // Lo que cambia se anuncia desde aquí: leer una captura o un aviso.
        .onChange(of: m.aviso) { _, a in if let a { UIAccessibility.post(notification: .announcement, argument: a) } }
    }

    private func seccion<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t).font(Tipo.serif(30, .medium)).accessibilityAddTraits(.isHeader)
            c()
        }
    }
    private func hoja<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) { c() }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(.white))
    }
    private func nota(_ t: String) -> some View { Text(t).font(Tipo.sans(13)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true) }

    // MARK: - Componentes

    private var componentes: some View {
        let edad = BodySkillsReglas.componente(.edad, mediciones)
        return seccion("Tu edad por componente") {
            Rejilla(columnas: 2) {
                ForEach(BodySkillsComponente.principales + (edad.isEmpty ? [] : [.edad])) { c in componente(c) }
            }
            if mediciones.allSatisfy({ $0.componentes.isEmpty }) { nota("Trae una captura de los componentes de la app de tu gimnasio y aquí verás cada uno.") }
        }
    }
    private func componente(_ c: BodySkillsComponente) -> some View {
        let d = BodySkillsReglas.componente(c, mediciones)
        return hoja {
            Etiqueta(c.nombre)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(d.last.map { "\($0.valor)" } ?? "—").font(Tipo.serif(40, .medium)).contentTransition(.numericText())
                if !d.isEmpty { Text("años").font(Tipo.sans(13)).foregroundStyle(Tinta.suave) }
            }
            nota(BodySkillsReglas.avance(d, unidad: (" año", " años"), hoy: hoy) ?? d.last.map { BodySkillsReglas.corta($0.dia, hoy: hoy) } ?? "Sin dato")
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Flexibilidad

    private var flexibilidad: some View {
        let hay = BodySkillsZona.allCases.filter { BodySkillsReglas.ultima($0, mediciones) != nil }
        return seccion("Flexibilidad") {
            if hay.isEmpty {
                hoja { nota("Trae una captura de la flexibilidad y aquí verás tu lado izquierdo, tu lado derecho y la diferencia.") }
            } else {
                ForEach(hay) { z in zona(z) }
            }
        }
    }
    @ViewBuilder private func zona(_ z: BodySkillsZona) -> some View {
        if let u = BodySkillsReglas.ultima(z, mediciones) {
            hoja {
                HStack(alignment: .firstTextBaseline) {
                    Text(z.nombre).font(Tipo.serif(24, .medium))
                    Spacer()
                    if let n = u.flex.nivel { Text(n.nombre).font(Tipo.sans(13, .semibold)) }
                }
                lado(z, .izq, u.flex).padding(.top, 10)
                lado(z, .der, u.flex).padding(.top, 10)
                nota([BodySkillsReglas.lados(u.flex), BodySkillsReglas.corta(u.dia, hoy: hoy)].compactMap { $0 }.joined(separator: " · ")).padding(.top, 10)
            }
            .accessibilityElement(children: .combine)
        }
    }
    private func lado(_ z: BodySkillsZona, _ l: BodySkillsLado, _ f: BodySkillsFlex) -> some View {
        let v = f.grados(l), tope = Double(max(f.izq ?? 0, f.der ?? 0, 1))
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(l.nombre).font(Tipo.sans(14))
                Spacer()
                Text(v.map { "\($0)°" } ?? "Sin dato").font(v == nil ? Tipo.sans(13) : Tipo.serif(26, .medium))
            }
            // Las dos barras van contra el lado que llega más: se ve la diferencia, no una nota.
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Tinta.tinta.opacity(0.08))
                    Capsule().fill(l == .izq ? Tinta.tinta : Tinta.peach).frame(width: g.size.width * CGFloat(Double(v ?? 0) / tope))
                }
            }.frame(height: 4).accessibilityHidden(true)
            if v != nil, v == BodySkillsReglas.zona(z, l, mediciones).last?.valor, let a = BodySkillsReglas.avance(BodySkillsReglas.zona(z, l, mediciones), unidad: ("°", "°"), hoy: hoy) { nota(a) }
        }
    }

    // MARK: - Apple Salud

    private var salud: some View {
        seccion("De Apple Salud") {
            switch m.salud {
            case .leyendo: hoja { nota("Leyendo Apple Salud…") }
            case .noHay: hoja { nota("Apple Salud no está disponible en este equipo.") }
            case .sinPermiso:
                hoja {
                    nota("Conecta Apple Salud para ver aquí tus medidas y tus ejercicios, también los que guarda la app de tu gimnasio. Alma solo lee.")
                    Pildora("Conectar") { m.conecta() }.padding(.top, 12)
                }
            case .lista(let d): medidas(d)
            }
            Fila("Usar mi peso", BodySkillsReglas.notaPeso(usa: m.guardado.usaPeso)) {
                Toggle("Usar mi peso", isOn: Binding(get: { m.guardado.usaPeso }, set: { pesoVisible = false; m.usaPeso($0) })).labelsHidden().tint(Tinta.tinta).disabled(m.roto)
            }
        }
    }
    @ViewBuilder private func medidas(_ d: SaludCuerpo.Datos) -> some View {
        let hay = BodySkillsReglas.medidas(usaPeso: m.guardado.usaPeso).filter { !(d.lecturas[$0] ?? []).isEmpty }
        if hay.isEmpty {
            hoja { nota("Apple Salud todavía no tiene estas medidas, o Alma no tiene permiso para verlas. El permiso se cambia en la app Salud: tu foto › Apps › Alma.") }
        } else {
            Rejilla(columnas: 2) { ForEach(hay) { x in medida(x, d) } }
        }
    }
    @ViewBuilder private func medida(_ x: BodySkillsReglas.Medida, _ d: SaludCuerpo.Datos) -> some View {
        let l = d.lecturas[x] ?? [], u = l.max { $0.fecha < $1.fecha }
        let c = u.flatMap { BodySkillsReglas.cifra(x, $0.valor, libras: d.libras, pulgadas: d.pulgadas) }
        // El peso y lo que deja sacarlo (la masa magra) van juntos: qué se tapa lo dice BodySkillsReglas, nunca esta pantalla.
        if BodySkillsReglas.oculta(x, pesoVisible: pesoVisible) {
            hoja {
                Etiqueta(x.nombre)
                Text("Mostrar").font(Tipo.serif(30, .medium)).frame(minHeight: 44)
                nota(BodySkillsReglas.notaOculta(x))
            }
            .boton { pesoVisible = true }
            .accessibilityElement(children: .ignore).accessibilityLabel("\(x.nombre), sin mostrar").accessibilityHint("Toca para ver tu peso y tu masa magra").accessibilityAddTraits(.isButton)
            .accessibilityAction { pesoVisible = true }
        } else {
            hoja {
                HStack {
                    Etiqueta(x.nombre)
                    Spacer(minLength: 4)
                    if BodySkillsReglas.dicePeso(x) { Button("Ocultar") { pesoVisible = false }.font(Tipo.sans(12, .semibold)).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()).padding(.vertical, -14) }
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(c?.valor ?? "—").font(Tipo.serif(34, .medium)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(c?.unidad ?? "").font(Tipo.sans(12)).foregroundStyle(Tinta.suave).lineLimit(1).minimumScaleFactor(0.7)
                }.frame(minHeight: 44)
                nota(BodySkillsReglas.avance(x, l, libras: d.libras, pulgadas: d.pulgadas, hoy: hoy) ?? u.map { BodySkillsReglas.corta(BodySkillsReglas.dia($0.fecha), hoy: hoy) } ?? "")
            }
        }
    }

    // MARK: - Ejercicios

    @ViewBuilder private var ejercicios: some View {
        if case .lista(let d) = m.salud {
            seccion("Ejercicios recientes") {
                hoja {
                    if d.ejercicios.isEmpty { nota("Cuando la app de tu gimnasio o tu reloj guarden un ejercicio en Apple Salud, saldrá aquí.") }
                    ForEach(d.ejercicios) { e in
                        if e.id != d.ejercicios.first?.id { Rectangle().fill(Tinta.tinta.opacity(0.08)).frame(height: 1).padding(.vertical, 10) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.tipo).font(Tipo.serif(21, .medium))
                            nota(e.detalle(hoy: hoy))
                            nota("Lo guardó \(e.quien)")
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    // MARK: - Avance

    private func puntos(_ s: Serie) -> [Punto] {
        func p(_ l: [BodySkillsReglas.Dato], _ lado: String) -> [Punto] { l.compactMap { d in BodySkillsReglas.fecha(d.dia).map { Punto(lado: lado, fecha: $0, valor: d.valor) } } }
        switch s {
        case .componente(let c): return p(BodySkillsReglas.componente(c, mediciones), c.nombre)
        case .zona(let z): return BodySkillsLado.allCases.flatMap { p(BodySkillsReglas.zona(z, $0, mediciones), $0.nombre) }
        }
    }
    private func nombre(_ s: Serie) -> String { switch s { case .componente(let c): return c.nombre; case .zona(let z): return z.nombre } }

    @ViewBuilder private var avance: some View {
        let series = (BodySkillsComponente.allCases.map(Serie.componente) + BodySkillsZona.allCases.map(Serie.zona)).filter { Set(puntos($0).map(\.fecha)).count > 1 }
        if !mediciones.isEmpty {
            seccion("Tu avance") {
                if let primera = series.first {
                    let s = serie.flatMap { series.contains($0) ? $0 : nil } ?? primera
                    hoja {
                        Picker("Qué ver", selection: Binding(get: { s }, set: { serie = $0 })) { ForEach(series, id: \.self) { Text(nombre($0)).tag($0) } }
                            .pickerStyle(.menu).tint(Tinta.tinta).padding(.leading, -12)
                        grafica(s)
                    }
                } else {
                    nota("Con dos fechas guardadas verás aquí cómo vas.")
                }
                hoja {
                    ForEach(mediciones.reversed()) { x in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(BodySkillsReglas.corta(x.dia, hoy: hoy)).font(Tipo.serif(21, .medium))
                                nota(BodySkillsReglas.resumen(x))
                            }
                            Spacer()
                            Button { borrarDia = x.dia } label: { Image(systemName: "trash").font(.system(size: 14)).frame(width: 44, height: 44).contentShape(Rectangle()) }
                                .accessibilityLabel("Borrar lo del \(BodySkillsReglas.corta(x.dia, hoy: hoy))")
                        }
                    }
                }
                .confirmationDialog("¿Borrar lo de esta fecha?", isPresented: Binding(get: { borrarDia != nil }, set: { if !$0 { borrarDia = nil } }), titleVisibility: .visible, presenting: borrarDia) { d in
                    Button("Borrar lo del \(BodySkillsReglas.corta(d, hoy: hoy))", role: .destructive) { m.borra(dia: d) }
                    Button("Cancelar", role: .cancel) {}
                }
            }
        }
    }
    private func grafica(_ s: Serie) -> some View {
        let p = puntos(s), v = p.map(\.valor)
        // Una zona lleva sus dos lados con los colores de su tarjeta; un componente, uno solo.
        let nombres = BodySkillsLado.allCases.map(\.nombre), esZona = p.contains { nombres.contains($0.lado) }
        return Chart(p) { x in
            LineMark(x: .value("Fecha", x.fecha), y: .value("Valor", x.valor)).foregroundStyle(by: .value("Lado", x.lado)).lineStyle(StrokeStyle(lineWidth: 1.6))
            PointMark(x: .value("Fecha", x.fecha), y: .value("Valor", x.valor)).foregroundStyle(by: .value("Lado", x.lado))
        }
        .chartForegroundStyleScale(domain: esZona ? nombres : [nombre(s)], range: esZona ? [Tinta.tinta, Tinta.peach] : [Tinta.tinta])
        .chartLegend(esZona ? .visible : .hidden)
        .chartYScale(domain: (v.min() ?? 0) - 3 ... (v.max() ?? 1) + 3)
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)).font(Tipo.sans(11)) } }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in AxisValueLabel().font(Tipo.sans(11)) } }
        .environment(\.locale, Locale(identifier: "es"))
        .frame(height: 170)
    }

    // MARK: - Abajo

    @ViewBuilder private var pie: some View {
        if !mediciones.isEmpty || m.roto {
            VStack(alignment: .leading, spacing: 10) {
                BotonClaro("Borrar lo guardado", rojo: true) { borrarTodo = true }
                nota("Borra las medidas que guardaste aquí. Apple Salud y la app de tu gimnasio no cambian.")
            }
            .confirmationDialog("¿Borrar todas tus medidas guardadas?", isPresented: $borrarTodo, titleVisibility: .visible) {
                Button("Borrar todo", role: .destructive) { m.borraTodo() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se borran de este teléfono y no se pueden recuperar.")
            }
        }
    }
}

/// Lo que se leyó, casilla por casilla: la persona corrige lo que haga falta y solo entonces se guarda.
private struct MiCuerpoRevision: View {
    let r: MiCuerpoModelo.Revision
    /// nil si quedó guardado; si no, qué pasó.
    let guardar: (BodySkillsBorrador, Date) -> String?
    @Environment(\.dismiss) private var cerrar
    @State private var b: BodySkillsBorrador
    @State private var fecha = Date()
    @State private var falla: String?
    @State private var tapada = UIScreen.main.isCaptured
    @FocusState private var foco: BodySkillsCampo?

    init(r: MiCuerpoModelo.Revision, guardar: @escaping (BodySkillsBorrador, Date) -> String?) {
        self.r = r; self.guardar = guardar
        _b = State(initialValue: r.borrador)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancelar") { cerrar() }.font(Tipo.sans(15)).frame(minHeight: 44).contentShape(Rectangle())
                Spacer()
                if foco != nil { Button("Listo") { foco = nil }.font(Tipo.sans(15, .semibold)).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
            }.padding(.horizontal, 24).padding(.top, 10)
            ZStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) { contenido }
                        .padding(.horizontal, 24).padding(.bottom, 24)
                        .frame(maxWidth: 640).frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                if tapada { MiCuerpoTapa() }
            }
            if !tapada { abajo }
        }
        .foregroundStyle(Tinta.tinta).background(Tinta.papel.ignoresSafeArea())
        .preferredColorScheme(.light)
        .interactiveDismissDisabled()
        .presentationCornerRadius(28)
        .modifier(MiCuerpoVigia(tapada: $tapada))
    }

    @ViewBuilder private var contenido: some View {
        Text("Revisa antes de guardar").font(Tipo.serif(36)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        Text("Compara con tu captura y corrige lo que haga falta. Lo vacío no se guarda.").font(Tipo.sans(14)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true)
        if let n = r.nota { Text(n).font(Tipo.sans(14, .medium)).fixedSize(horizontal: false, vertical: true) }
        if !r.minis.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(Array(r.minis.enumerated()), id: \.offset) { i, x in
                        Image(uiImage: x).resizable().scaledToFit().frame(height: 320).clipShape(RoundedRectangle(cornerRadius: 14)).accessibilityLabel("Tu captura \(i + 1)")
                    }
                }
            }.scrollIndicators(.hidden)
        }
        DatePicker("Fecha de la medida", selection: $fecha, in: ...Date(), displayedComponents: .date)
            .font(Tipo.sans(15)).tint(Tinta.tinta).environment(\.locale, Locale(identifier: "es"))
            .padding(.horizontal, 16).padding(.vertical, 10).background(RoundedRectangle(cornerRadius: 18).fill(.white))
        Etiqueta("Edad por componente, en años").padding(.top, 8)
        VStack(spacing: 12) {
            ForEach(BodySkillsComponente.allCases) { c in casilla(c.nombre, .componente(c), voz: "\(c.nombre), en años") }
        }.padding(16).background(RoundedRectangle(cornerRadius: 20).fill(.white))
        Etiqueta("Flexibilidad, en grados").padding(.top, 8)
        ForEach(BodySkillsZona.allCases) { z in
            VStack(spacing: 12) {
                HStack {
                    Text(z.nombre).font(Tipo.serif(24, .medium)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Picker("Nivel de \(z.nombre)", selection: Binding(get: { b.niveles[z] }, set: { b.niveles[z] = $0 })) {
                        Text("Sin nivel").tag(BodySkillsNivel?.none)
                        ForEach(BodySkillsNivel.allCases) { Text($0.nombre).tag(BodySkillsNivel?.some($0)) }
                    }.pickerStyle(.menu).tint(Tinta.tinta)
                }
                ForEach(BodySkillsLado.allCases, id: \.self) { l in casilla(l.nombre, .grados(z, l), voz: "\(z.nombre), \(l.nombre.lowercased()), en grados") }
            }.padding(16).background(RoundedRectangle(cornerRadius: 20).fill(.white))
        }
    }

    private func casilla(_ t: String, _ c: BodySkillsCampo, voz: String) -> some View {
        let texto = b.textos[c] ?? "", mal = BodySkillsReglas.casilla(texto, c) == .mal, duda = b.dudas.contains(c)
        let dice = mal ? BodySkillsReglas.ayuda(c) : duda ? "Revisa esta cifra: no se leyó bien." : nil
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(t).font(Tipo.sans(15)).accessibilityHidden(true)
                Spacer()
                TextField("—", text: Binding(get: { b.textos[c] ?? "" }, set: { b.escribe(c, $0); falla = nil }))
                    .keyboardType(.numberPad).multilineTextAlignment(.center).font(Tipo.sans(18, .semibold)).focused($foco, equals: c)
                    .frame(width: 84, height: 44)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Tinta.papel))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(dice == nil ? Tinta.tinta.opacity(0.12) : Color(hex: 0xB5624E), lineWidth: dice == nil ? 1 : 1.5))
                    .accessibilityLabel(voz).accessibilityHint(dice ?? "")
            }
            if let dice { Text(dice).font(Tipo.sans(13)).foregroundStyle(Color(hex: 0x9A4A38)).accessibilityHidden(true) }
        }
    }

    private var abajo: some View {
        let lista = BodySkillsReglas.medicion(b, dia: BodySkillsReglas.dia(fecha)) != nil
        let mal = b.textos.contains { BodySkillsReglas.casilla($1, $0) == .mal }
        return VStack(spacing: 8) {
            if let t = falla ?? (mal ? "Corrige las casillas marcadas para guardar." : lista ? nil : "Escribe al menos una cifra para guardar.") {
                Text(t).font(Tipo.sans(13)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            Pildora("Guardar") {
                falla = guardar(b, fecha)
                if falla == nil { UINotificationFeedbackGenerator().notificationOccurred(.success); cerrar() }
            }
            .disabled(!lista).opacity(lista ? 1 : 0.4)
        }
        .padding(.horizontal, 24).padding(.vertical, 12).frame(maxWidth: .infinity)
    }
}

/// Los datos de Body en la escena de Health (Decisión 263 del Hub): la figura es la misma y en los mismos lugares de los signos van los de
/// Mi cuerpo. Vive en este archivo para que las medidas sigan sin salir de aquí: la portada solo dice dónde van. El peso y lo que
/// deja sacarlo no salen nunca en las tarjetas; se ven en Mi cuerpo. Con su misma tapa si Alma no está al frente o la pantalla se graba.
struct MiCuerpoTarjetas: View {
    let escena: EscenaSalud
    /// Acostado, una columna a cada lado de la figura; de pie, dos filas abajo.
    let alLado: Bool
    let abre: () -> Void
    @StateObject private var m = MiCuerpoModelo()
    @Environment(\.scenePhase) private var fase
    @State private var tapada = UIScreen.main.isCaptured

    var body: some View {
        let hueco = CGFloat(SaludPortadaReglas.hueco), filas = SaludPortadaReglas.filas(BodySkillsReglas.tarjetas(m.guardado.mediciones, vo2: vo2, hoy: BodySkillsReglas.dia(Date())))
        ZStack {
            if tapada {
                Vidrio { Text("Tus medidas se ocultan si sales de Alma o se graba la pantalla.").font(Tipo.sans(14)).multilineTextAlignment(.center).frame(maxWidth: .infinity) }
                    .frame(maxWidth: 340).llegaCuerpo(escena, 1)
            } else if alLado {
                HStack(spacing: 0) {
                    ForEach(filas.indices, id: \.self) { i in
                        if i > 0 { Spacer(minLength: 0) }
                        VStack(spacing: hueco) { ForEach(filas[i]) { tarjeta($0) } }.frame(width: CGFloat(SaludPortadaReglas.columna)).llegaCuerpo(escena, i + 1)
                    }
                }
            } else {
                VStack(spacing: hueco) { ForEach(filas.indices, id: \.self) { i in HStack(spacing: hueco) { ForEach(filas[i]) { tarjeta($0) } }.llegaCuerpo(escena, i + 1) } }
            }
        }
        .modifier(MiCuerpoVigia(tapada: $tapada))
        .onAppear { m.refresca() }
        .onDisappear { m.sale() }
        .onChange(of: fase) { _, f in if f == .active { m.refresca() } }
    }
    private var vo2: BodySkillsReglas.Lectura? {
        guard case .lista(let d) = m.salud else { return nil }
        return d.lecturas[.vo2]?.max { $0.fecha < $1.fecha }
    }
    private func tarjeta(_ t: BodySkillsReglas.Tarjeta) -> some View {
        Vidrio {
            VStack(alignment: .leading, spacing: 0) {
                Text(t.nombre).font(Tipo.sans(12, .medium)).foregroundStyle(Tinta.suave).lineLimit(1).minimumScaleFactor(0.7)
                if let v = t.valor {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(v).font(Tipo.serif(30, .medium)).lineLimit(1).minimumScaleFactor(0.5)
                        Text(t.unidad).font(Tipo.sans(12)).foregroundStyle(Tinta.suave).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    Spacer(minLength: 0)
                    Text(t.cuando).font(Tipo.sans(11)).foregroundStyle(Tinta.suave).lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Spacer(minLength: 2)
                    Text("Sin dato").font(Tipo.sans(13, .medium)).lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(height: CGFloat(SaludPortadaReglas.altoDato))
        .boton(abre)
        .accessibilityElement(children: .ignore).accessibilityLabel(t.voz).accessibilityHint("Abre Mi cuerpo").accessibilityAddTraits(.isButton)
        .accessibilityAction { abre() }
    }
}

/// La tapa de privacidad: ni la vista previa de apps, ni una grabación, ni Alma mirando la pantalla alcanzan estas cifras.
private struct MiCuerpoTapa: View {
    var body: some View {
        Text("Tus medidas se ocultan si sales de Alma o se graba la pantalla.").font(Tipo.sans(16)).multilineTextAlignment(.center)
            .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity).background(Tinta.papel.ignoresSafeArea())
    }
}
/// Cuándo se tapa: la misma cuenta del escaneo (EscaneoReglas.tapada), mirando esta ventana y no solo la app.
private struct MiCuerpoVigia: ViewModifier {
    @Binding var tapada: Bool
    @Environment(\.scenePhase) private var fase

    init(tapada: Binding<Bool>) { _tapada = tapada }

    private func cuenta(_ f: ScenePhase) -> Bool {
        EscaneoReglas.tapada(ventanaAlFrente: f == .active, appAlFrente: UIApplication.shared.applicationState == .active,
                             ventanas: UIApplication.shared.connectedScenes.count, grabando: UIScreen.main.isCaptured)
    }
    func body(content: Content) -> some View {
        content
            .onAppear { tapada = cuenta(fase) }
            .onChange(of: fase) { _, f in tapada = f != .active || cuenta(f) }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in tapada = true }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in tapada = cuenta(fase) }
            .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in tapada = cuenta(fase) }
    }
}
