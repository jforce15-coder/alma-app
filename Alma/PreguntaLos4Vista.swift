import SwiftUI

/// La Pregunta de Los 4 (Hub docs/GLOSARIO.md): tocar Los 4 quietos abre una pestaña nueva del Navegador con «¿Qué quieres
/// buscar o ver?», sugerencias, un campo y, abajo, siempre «Navega con la voz» (BotonNavegaVoz, en la barra de abajo
/// del navegador). Las reglas (adónde lleva el toque, navegar o tarea, las sugerencias, lo que va al Hub) están en
/// Los4ToqueReglas.swift; aquí solo se dibuja. Una tarea va a Los 4 con SesionesAgentes.pedirDesdePagina (modo tarea).
/// Find by ALMA (IntencionReglas, TramitePlanReglas): un trámite primero muestra su Plan del trámite (los pasos, que Juan
/// cambia) con «Empezar» y «Cancelar»; nada corre antes de «Empezar». Cada tarea en curso se puede cancelar sola.
final class PreguntaLos4: ObservableObject {
    static let shared = PreguntaLos4()
    @Published var abierta = false
    /// Un trámite dicho en «Navega con la voz»: la pregunta se abre y calcula su plan.
    @Published var tramite: String?
    /// El ejemplo del banner de Los 4: queda escrito en el campo; lo manda la persona.
    @Published var ejemplo: String?
    func abrir(ejemplo e: String) { ejemplo = e; abrir() }
    func abrir() { withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) { abierta = true } }
    func planear(_ que: String) { tramite = que; abrir() }
    func cerrar() { withAnimation(.easeOut(duration: 0.2)) { abierta = false } }
}

struct PreguntaLos4Vista: View {
    @EnvironmentObject private var nav: Navegador
    @ObservedObject private var pregunta = PreguntaLos4.shared
    @State private var texto = ""
    @State private var enviando = false
    @State private var respuesta: (ok: Bool, frase: String)?
    @FocusState private var enCampo: Bool
    @State private var tareas: [R.Tarea]?          // las Tareas anteriores (nil: cargando o sin conexión)
    @State private var verTareas = R.tareasEstilo == .seccion
    @State private var abierta: String?            // la tarea con su paso a paso a la vista
    @State private var plan: TramitePlanReglas.Plan?   // el Plan del trámite, mientras Juan lo revisa
    @State private var calculando: String?         // el trámite cuyo plan se está calculando
    @State private var sinPlan: String?            // si el plan no salió: mandarlo a Los 4 sin plan
    @State private var cancelar: R.Tarea?          // la tarea que Juan quiere cancelar (pide confirmación)
    var abrirSesiones: () -> Void

    private typealias R = Los4ToqueReglas
    private var estilo: R.Estilo { R.estilo }
    /// Los sitios abiertos hace poco (las pestañas de navegar): sus nombres, nada más.
    private var sugerencias: [R.Sugerencia] {
        R.sugerencias(recientes: nav.pestanas.dropFirst().reversed().compactMap { URL(string: $0.url)?.host })
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color(.systemBackground).opacity(0.97).ignoresSafeArea()
                .onTapGesture { enCampo = false }
            ScrollView { VStack(spacing: 18) {
                HStack {
                    Button { pregunta.cerrar() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).frame(width: 36, height: 36)
                            .background(Circle().fill(Color(.secondarySystemBackground)))
                    }
                    .accessibilityLabel("Cerrar la pregunta")
                    Spacer()
                    if R.tareasEstilo == .boton {
                        botonTareas
                        Spacer()
                    }
                    ChispasLos4()
                }
                .padding(.top, 8)
                cabeza
                campo
                if let r = respuesta { aviso(r) }
                if let q = calculando { calculandoVista(q) }
                if plan != nil { planVista }
                if plan == nil && calculando == nil { sugerenciasVista }
                if R.tareasEstilo == .seccion { tareasVista }
                Spacer(minLength: 24)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity) }
            .scrollDismissesKeyboard(.interactively)
            if R.tareasEstilo == .boton && verTareas { listaArriba }
        }
        .onAppear { cargarTareas(); tomarTramite(); tomarEjemplo() }
        .onChange(of: pregunta.ejemplo) { _, _ in tomarEjemplo() }
        .onChange(of: pregunta.tramite) { _, _ in tomarTramite() }
        .confirmationDialog(R.cancelarTitulo, isPresented: Binding(get: { cancelar != nil }, set: { if !$0 { cancelar = nil } }), titleVisibility: .visible) {
            Button("Cancelar la tarea", role: .destructive) { if let t = cancelar { cancelarTarea(t) }; cancelar = nil }
            Button("No, que siga", role: .cancel) { cancelar = nil }
        } message: { Text(R.cancelarMensaje) }
        .transition(.opacity.combined(with: .move(edge: .bottom)))
        .onDisappear { pregunta.abierta = false }   // al volver al inicio se cierra: no reaparece en la próxima pestaña
    }

    @ViewBuilder private var cabeza: some View {
        if estilo == .conversacion {
            HStack(alignment: .top, spacing: 10) {
                ChispasLos4()
                Text("Hola. ¿Qué quieres buscar o ver? También puedo hacer algo de varios pasos por ti.")
                    .font(.system(size: 19, weight: .medium))
                    .padding(14).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(.secondarySystemBackground)))
                Spacer(minLength: 0)
            }
        } else {
            VStack(spacing: 6) {
                // Su nombre arriba (Hub Decisión 180: Find by ALMA, el único nombre del navegador de Alma).
                Text("Find by ALMA").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                Text("¿Qué quieres buscar o ver?").font(.system(size: estilo == .centro ? 30 : 24, weight: .semibold)).multilineTextAlignment(.center)
                Text("Escribe, toca una idea o usa «Navega con la voz». Si es un trámite, Los 4 lo hacen por pasos.")
                    .font(.system(size: 15)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, alignment: estilo == .centro ? .center : .leading)
            .padding(.top, estilo == .centro ? 40 : 8)
        }
    }

    private var campo: some View {
        HStack(spacing: 8) {
            TextField("Un sitio, una búsqueda o «quiero hacer…»", text: $texto)
                .focused($enCampo).submitLabel(.go).onSubmit { mandar(texto) }
                .font(.system(size: 17)).padding(.horizontal, 14).frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.secondarySystemBackground)))
            Button { mandar(texto) } label: {
                Image(systemName: enviando ? "ellipsis" : "arrow.up").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 48, height: 48).background(Circle().fill(Color.accentColor))
            }
            .disabled(enviando || texto.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel("Ir")
        }
    }

    @ViewBuilder private var sugerenciasVista: some View {
        if estilo == .tarjetas {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(sugerencias, id: \.texto) { s in
                    Button { tocar(s) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: s.tarea ? "checklist" : "globe").font(.system(size: 18))
                            Text(s.texto.trimmingCharacters(in: .whitespaces)).font(.system(size: 15, weight: .medium)).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading).padding(12)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemBackground)))
                    }
                    .buttonStyle(.plain)
                }
            }
        } else {
            FilaQueSeAcomoda(espacio: 8) {
                ForEach(sugerencias, id: \.texto) { s in
                    Button { tocar(s) } label: {
                        Label(s.texto.trimmingCharacters(in: .whitespaces), systemImage: s.tarea ? "checklist" : "magnifyingglass")
                            .font(.system(size: 15, weight: .medium)).padding(.horizontal, 12).frame(height: 36)
                            .background(Capsule().fill(Color(.secondarySystemBackground)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: estilo == .centro ? .center : .leading)
        }
    }

    // MARK: Tareas anteriores (Los4ToqueReglas.tareas; Hub cuatrotareas.js)

    private func cargarTareas() {
        SesionesAgentes.shared.tareasAnteriores { L in tareas = L ?? tareas ?? [] }
    }

    @ViewBuilder private var tareasVista: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { verTareas.toggle() } } label: {
                HStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath").font(.system(size: 16, weight: .semibold))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Tareas anteriores").font(.system(size: 16, weight: .semibold))
                        Text(tareas.map { R.resumen($0) } ?? "Cargando…").font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: verTareas ? "chevron.up" : "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.secondarySystemBackground)))
            }
            .buttonStyle(.plain)
            if verTareas, let L = tareas {
                ForEach(L.prefix(6)) { t in tarjeta(t) }
            }
        }
    }

    /// B · Botón arriba (Juan, 17-dic-2026): en la barra de arriba, entre la X y Los 4; al tocarlo abre la lista encima.
    private var botonTareas: some View {
        Button { withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { verTareas.toggle() } } label: {
            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 14, weight: .semibold))
                Text("Tareas anteriores").font(.system(size: 14, weight: .semibold))
                Image(systemName: verTareas ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).frame(height: 36)
            .background(Capsule().fill(Color(.secondarySystemBackground)))
        }
        .buttonStyle(.plain)
        .accessibilityValue(tareas.map { R.resumen($0) } ?? "Cargando")
    }

    /// La lista del botón: una tarjeta que cae debajo de la barra, encima de la pregunta; tocar afuera la cierra.
    private var listaArriba: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.001).ignoresSafeArea()
                .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { verTareas = false } }
            ViewThatFits(in: .vertical) {   // del alto de sus tareas; si no caben, se desliza
                listaTareas
                ScrollView { listaTareas }
            }
            .frame(maxHeight: 440)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.22), radius: 18, y: 10))
            .padding(.horizontal, 20).padding(.top, 52)
            .frame(maxWidth: 560)
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private var listaTareas: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tareas.map { R.resumen($0) } ?? "Cargando…").font(.system(size: 13)).foregroundStyle(.secondary)
            if let L = tareas { ForEach(L.prefix(6)) { t in tarjeta(t) } }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tarjeta(_ t: R.Tarea) -> some View {
        let abiertaYa = abierta == t.id
        return VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.easeOut(duration: 0.2)) { abierta = abiertaYa ? nil : t.id } } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: t.quedo.icono).foregroundStyle(color(t.quedo)).font(.system(size: 17))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.que).font(.system(size: 15, weight: .medium)).lineLimit(abiertaYa ? nil : 2).multilineTextAlignment(.leading)
                        Text(t.quedo.texto).font(.system(size: 13, weight: .semibold)).foregroundStyle(color(t.quedo))
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            if abiertaYa {
                ForEach(Array(t.pasos.enumerated()), id: \.offset) { _, p in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: p.falta ? "circle" : (p.ok ? "checkmark" : "xmark")).font(.system(size: 11, weight: .bold))
                            .foregroundStyle(p.falta ? Color.secondary : (p.ok ? Color.green : Color.orange)).frame(width: 14).padding(.top, 3)
                        Text(p.texto).font(.system(size: 14)).foregroundStyle(p.falta ? .secondary : .primary)
                    }
                }
                if !t.porque.isEmpty { Text(t.porque).font(.system(size: 14, weight: .medium)) }
                if !t.necesita.isEmpty { Text("Necesita: " + t.necesita).font(.system(size: 14)).foregroundStyle(.secondary) }
                if let b = t.boton {
                    Button(b) { accion(t) }.font(.system(size: 15, weight: .semibold)).disabled(enviando)
                }
                if t.cancelable {
                    Button("Cancelar esta tarea", role: .destructive) { cancelar = t }.font(.system(size: 15, weight: .semibold)).disabled(enviando)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(.separator), lineWidth: 0.5))
    }

    private func color(_ q: R.Quedo) -> Color {
        switch q {
        case .terminada: return .green
        case .trabajando: return .blue
        case .espera: return .orange
        case .parada: return .gray
        case .fallo: return .red
        }
    }

    private func accion(_ t: R.Tarea) {
        switch t.accion {
        case .responder: pregunta.cerrar(); abrirSesiones()
        case .otraVez:
            guard let p = R.otraVez(t, pareceSecreto: Los4AyudaReglas.pareceSecreto), !enviando else { return }
            enviando = true
            SesionesAgentes.shared.pedirDesdePagina(p) { ok, frase in
                enviando = false; respuesta = (ok, frase)
                if ok { cargarTareas() }
            }
        case .ninguna: break
        }
    }

    private func aviso(_ r: (ok: Bool, frase: String)) -> some View {
        HStack(spacing: 10) {
            Image(systemName: r.ok ? "checkmark.circle.fill" : "exclamationmark.circle").foregroundStyle(r.ok ? .green : .orange)
            Text(r.frase).font(.system(size: 15)).frame(maxWidth: .infinity, alignment: .leading)
            if r.ok { Button("Ver a Los 4") { pregunta.cerrar(); abrirSesiones() }.font(.system(size: 15, weight: .semibold)) }
            else if let q = sinPlan { Button("Mandarlo sin plan") { mandarSinPlan(q) }.font(.system(size: 15, weight: .semibold)).disabled(enviando) }
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.secondarySystemBackground)))
    }

    private func tocar(_ s: R.Sugerencia) {
        if s.completa { mandar(s.texto) } else { texto = s.texto; enCampo = true }
    }

    /// Las cuatro intenciones de Find by ALMA (IntencionReglas): un trámite, primero su plan; las mejores opciones, una
    /// sección o una página, el Navegador; varios pasos que no son trámite, a Los 4 como antes.
    private func mandar(_ t: String) {
        let pedido = R.clasificar(t, pareceSecreto: Los4AyudaReglas.pareceSecreto)
        switch IntencionReglas.intencion(t, pedido: pedido, voz: false) {
        case .nada: return
        case .secreto:
            respuesta = (false, IntencionReglas.fraseSecreto)
        case .pagina(let x), .seccion(let x):
            enCampo = false; pregunta.cerrar(); nav.abrir(texto: x, persona: true)
        case .mejores(let q, _):
            enCampo = false; pregunta.cerrar(); nav.abrir(texto: q.isEmpty ? t : q, persona: true)
        case .tramite(let x):
            enCampo = false; calcular(x)
        case .tarea(let x):
            mandarSinPlan(x)
        }
    }

    /// A Los 4 sin plan (como antes): una tarea que no es trámite, o un trámite cuyo plan no salió.
    private func mandarSinPlan(_ x: String) {
        guard let p = R.pedido(x, pareceSecreto: Los4AyudaReglas.pareceSecreto), !enviando else { return }
        enCampo = false; enviando = true
        SesionesAgentes.shared.pedirDesdePagina(p) { ok, frase in
            enviando = false
            respuesta = (ok, frase)
            if ok { texto = ""; sinPlan = nil; cargarTareas() }
        }
    }

    // MARK: Find by ALMA: el Plan del trámite (TramitePlanReglas; Hub tramiteplan.js)

    private func tomarEjemplo() {
        guard let e = pregunta.ejemplo else { return }
        pregunta.ejemplo = nil
        texto = e; respuesta = nil; plan = nil; sinPlan = nil
    }

    private func tomarTramite() {
        guard let q = pregunta.tramite else { return }
        pregunta.tramite = nil
        texto = q; calcular(q)
    }

    private func calcular(_ que: String) {
        guard calculando == nil else { return }
        respuesta = nil; plan = nil; sinPlan = nil; calculando = que
        SesionesAgentes.shared.planTramite(que) { p, frase in
            calculando = nil
            if let p { withAnimation(.easeOut(duration: 0.2)) { plan = p } }
            else { respuesta = (false, frase); sinPlan = que }
        }
    }

    private func calculandoVista(_ q: String) -> some View {
        HStack(spacing: 10) {
            ProgressView()
            VStack(alignment: .leading, spacing: 2) {
                Text(TramitePlanReglas.fraseCalculando).font(.system(size: 16, weight: .semibold))
                Text(q).font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.secondarySystemBackground)))
    }

    @ViewBuilder private var planVista: some View {
        if let p = plan {
            VStack(alignment: .leading, spacing: 12) {
                Text("Los pasos").font(.system(size: 20, weight: .semibold))
                Text(p.queSigue.isEmpty ? "Revisa los pasos: puedes quitar, cambiar o agregar." : p.queSigue)
                    .font(.system(size: 14)).foregroundStyle(.secondary)
                ForEach(Array(p.pasos.enumerated()), id: \.element.id) { i, paso in pasoVista(i, paso) }
                if p.pasos.count < TramitePlanReglas.pasosMax {
                    Button { plan = TramitePlanReglas.agregar(p).plan } label: {
                        Label("Agregar un paso", systemImage: "plus").font(.system(size: 15, weight: .medium))
                    }
                }
                Text(TramitePlanReglas.fraseSigue).font(.system(size: 13)).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Button(role: .cancel) { withAnimation(.easeOut(duration: 0.2)) { plan = nil } } label: {
                        Text("Cancelar").font(.system(size: 16, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 46)
                    }
                    .buttonStyle(.bordered)
                    Button { empezar(p) } label: {
                        Text(enviando ? "Empezando…" : "Empezar").font(.system(size: 16, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 46)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(enviando || !TramitePlanReglas.listo(p))
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemBackground)))
        }
    }

    private func pasoVista(_ i: Int, _ paso: TramitePlanReglas.Paso) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(i + 1)").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                .frame(width: 24, height: 24).background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 4) {
                TextField("Escribe el paso", text: Binding(
                    get: { plan?.pasos.first { $0.id == paso.id }?.texto ?? "" },
                    set: { nuevo in if let p = plan, let k = p.pasos.firstIndex(where: { $0.id == paso.id }) { plan?.pasos[k].texto = String(nuevo.prefix(TramitePlanReglas.pasoMax)) } }
                ), axis: .vertical)
                .font(.system(size: 15))
                if !paso.sitio.isEmpty { Text(paso.sitio).font(.system(size: 12)).foregroundStyle(.secondary) }
                let marca = TramitePlanReglas.marca(paso)
                if !marca.isEmpty {
                    Text(marca).font(.system(size: 12, weight: .semibold)).foregroundStyle(paso.nivel == "no_seguro" ? Color.orange : Color.green)
                }
                if paso.toca != .nadie {
                    Label(paso.toca.texto, systemImage: "hand.raised.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
            Button { plan = plan.map { TramitePlanReglas.quitar($0, id: paso.id) } } label: {
                Image(systemName: "minus.circle").font(.system(size: 18)).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Quitar el paso \(i + 1)")
        }
    }

    private func empezar(_ p: TramitePlanReglas.Plan) {
        guard !enviando else { return }
        if let n = TramitePlanReglas.pasoConSecreto(p, pareceSecreto: Los4AyudaReglas.pareceSecreto) {
            respuesta = (false, TramitePlanReglas.fraseSecreto(n)); return
        }
        guard let pg = TramitePlanReglas.pagina(p, pareceSecreto: Los4AyudaReglas.pareceSecreto) else { return }
        enviando = true
        SesionesAgentes.shared.pedirDesdePagina(pg) { ok, frase in
            enviando = false
            respuesta = (ok, frase)
            if ok { plan = nil; texto = ""; cargarTareas() }
        }
    }

    private func cancelarTarea(_ t: R.Tarea) {
        enviando = true
        SesionesAgentes.shared.cancelarTarea(t.id) { ok, frase in
            enviando = false; respuesta = (ok, frase)
            cargarTareas()
        }
    }
}

/// Los 4 en chiquito (sus colores), como firma de la pregunta.
private struct ChispasLos4: View {
    var body: some View {
        HStack(spacing: 2) {
            ForEach(SesionesReglas.Rol.allCases) { r in ChispaCuatro(rol: r, lado: 16) }   // la misma pieza de la isla y del Mapa
        }
        .accessibilityHidden(true)
    }
}

/// Una fila que baja de renglón cuando no cabe (las sugerencias).
private struct FilaQueSeAcomoda: Layout {
    var espacio: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ancho = proposal.width ?? 360
        var x: CGFloat = 0, y: CGFloat = 0, alto: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let t = v.sizeThatFits(.unspecified)
            if x > 0, x + t.width > ancho { x = 0; y += alto + espacio; alto = 0 }
            x += t.width + espacio; alto = max(alto, t.height); maxX = max(maxX, x - espacio)
        }
        return CGSize(width: maxX, height: y + alto)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = b.minX, y = b.minY, alto: CGFloat = 0
        for v in subviews {
            let t = v.sizeThatFits(.unspecified)
            if x > b.minX, x + t.width > b.maxX { x = b.minX; y += alto + espacio; alto = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(t))
            x += t.width + espacio; alto = max(alto, t.height)
        }
    }
}
