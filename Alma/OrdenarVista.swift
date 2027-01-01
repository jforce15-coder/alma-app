import SwiftUI
import UIKit

extension Notification.Name {
    /// Ordenar el teléfono: Ajustes de Alma (Puente: accion "ordenar"), alma://ordenar o Siri («Ordena mi teléfono con Alma»).
    static let abrirOrdenar = Notification.Name("alma.ordenar.abrir")
    /// La hora de iOS en Ordenar (object: Bool, true = esconderla): mientras Los 4 están adentro de la isla grande, que se
    /// pinta sobre la barra de estado (LosCuatroIslaReglas.escondeHora). La escuchan OrdenarVista y ContentView (la hoja no
    /// siempre manda en la barra de estado: la manda quien la presenta).
    static let ordenarHora = Notification.Name("alma.ordenar.hora")
}

/// Ordenar el teléfono (Juan, 14-dic-2026: la memoria del iPhone está llena). Dos pestañas: Fotos y Archivos.
/// Fotos (C · Río, Juan 14-dic-2026; Los 4 trabajando, Juan 15-dic-2026): un solo botón «Ordenar» que analiza y ordena en
/// álbumes de una vez; Alma abajo comanda a Los 4, que salen de la isla: el Buscador vuelve cada foto luz de su tema, el
/// Coordinador crea las carpetas, el Navegador las llena y el Revisor cuida lo bonito y aparta a «Para revisar» lo que
/// sobra (OrdenarEscenaReglas). Al final, «Libera X GB» → Liberar espacio (grupos sugeridos: Clase › carpeta › año, con
/// muestra; Juan, 18-dic-2026) → Eliminar un grupo (pregunta Alma y luego iOS) → el recordatorio de vaciar Eliminado.
/// Archivos sigue como antes (el selector de carpeta). Alma nunca borra sola: las fotos van a «Eliminado» solo con el toque
/// de Juan y la confirmación de iOS; los archivos nunca se borran.
struct OrdenarVista: View {
    @ObservedObject private var fotos = OrdenarFotos.shared
    @ObservedObject private var archivos = OrdenarArchivos.shared
    @Environment(\.dismiss) private var cerrar
    @State private var pestana = 0
    @State private var revisando = false
    @State private var eligiendoCarpeta = false
    /// Liberar espacio: el grupo que el usuario tocó para eliminar (abre la pregunta de Alma; después iOS pregunta la suya).
    @State private var grupoAEliminar: LiberarEspacioReglas.Grupo?
    @State private var confirmarMover = false
    /// Cómo arranca cuando la abre la Carpeta de archivos («Ordenar ahora», B · Ordenar todo) o un aviso del Ritmo
    /// (OrdenarRitmo): ya ordenando, en Archivos con el selector o en Para revisar. Sin arranque, como siempre.
    var arranque: CarpetaReglas.Arranque? = nil
    @State private var arrancado: CarpetaReglas.Arranque?
    /// Adentro de la isla grande, la hora de iOS se esconde (LosCuatroIslaReglas.escondeHora; aviso .ordenarHora).
    @State private var horaOculta = false
    /// Dónde está la roca oficial del inicio en la pantalla (RocaOficialOrdenar): Los 4 reciben las órdenes de ahí.
    @State private var rocaEn: CGPoint?

    /// Fotos con el diseño de Lo que pienso (cielo de noche; Hub specs/2026-12-17-ordenar-por-carpetas, T1).
    private var noche: Bool { pestana == 0 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                cabeza
                Picker("Qué ordenar", selection: $pestana) {
                    Text("Fotos").tag(0)
                    Text("Archivos").tag(1)
                    Text("Categorías").tag(2)
                }
                .pickerStyle(.segmented)
                .environment(\.colorScheme, noche ? .dark : .light)
                .padding(.horizontal, 16).padding(.bottom, 6)
                if pestana == 0 {
                    // Alma propone las categorías y el usuario las guía con la voz o un toque; liberar espacio va al final.
                    FotosOrdenVista(revisar: { revisando = true }, rocaEn: rocaEn)
                } else if pestana == 2 {
                    CategoriasVista()   // Ordenar por categorías (Juan, 16-dic-2026): Lista de fábrica, con un cambio a Pilas
                } else {
                    List {
                        TarjetaArchivosOrdenar(eligiendoCarpeta: $eligiendoCarpeta, confirmarMover: $confirmarMover)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background { if noche { FondoNocheOrdenar() } else { FondoAtardecer() } }
            .foregroundStyle(noche ? Color(hex: 0xFFFDFB) : Tinta.tinta)
            // La Alma oficial (RocaAlma, la misma cara de toda la app), en las tres pestañas: un toque, una orden de voz.
            .overlay { RocaOficialOrdenar(centro: $rocaEn) }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $revisando) {
                RevisarFotosVista { grupoAEliminar = $0 }
            }
            .sheet(isPresented: $eligiendoCarpeta) {
                SelectorCarpeta { u in archivos.elegida(u) }.ignoresSafeArea()
            }
            .confirmationDialog("¿Ordenar \(archivos.plan.count) archivos?", isPresented: $confirmarMover, titleVisibility: .visible) {
                Button("Ordenar") { archivos.ordenar() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se mueven y se renombran dentro de «\(archivos.carpetaNombre ?? "la carpeta")». No se borra nada y lo puedes deshacer.")
            }
        }
        // El sí de Alma antes del de iOS, un grupo a la vez (Decisión 130 del Hub: Alma nunca borra sin permiso; sugiere grupos
        // y el usuario confirma). Va en el NavigationStack: se pide desde Liberar espacio, que está encima.
        .confirmationDialog(grupoAEliminar.map(LiberarEspacioReglas.pregunta) ?? "",
                            isPresented: Binding(get: { grupoAEliminar != nil }, set: { if !$0 { grupoAEliminar = nil } }),
                            titleVisibility: .visible, presenting: grupoAEliminar) { g in
            Button("Mover a eliminados (\(OrdenarReglas.texto(bytes: g.bytes)))", role: .destructive) { fotos.moverAEliminados(grupo: g) }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in
            Text(LiberarEspacioReglas.detallePregunta)
        }
        // Ya se movieron y no quedan grupos: de Liberar espacio vuelve al recordatorio de vaciar Eliminado.
        .onChange(of: fotos.eliminadas) { _, n in if n > 0 && fotos.grupos.isEmpty { revisando = false } }
        .onAppear { arrancar(arranque) }
        .onDisappear { OrdenVozEscucha.shared.soltar() }
        .onChange(of: arranque) { _, a in arrancar(a) }
        .tint(Tinta.peach)
        // La isla grande de «adentro» se pinta sobre la barra de estado: mientras dura, sin hora; al pasar a afuera vuelve
        // con animación (con «reducir movimiento», sin ella).
        .statusBarHidden(horaOculta)
        .onReceive(NotificationCenter.default.publisher(for: .ordenarHora)) { n in
            withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .easeInOut(duration: 0.35)) { horaOculta = (n.object as? Bool) ?? false }
        }
    }

    /// El mismo Ordenar de siempre, arrancado (CarpetaReglas.arranque): fotos con el río, archivos de una vez (sin borrar
    /// nada), el selector de carpeta una sola vez o Para revisar si ya hay algo sugerido.
    @MainActor private func arrancar(_ a: CarpetaReglas.Arranque?) {
        guard let a, a != arrancado else { return }
        arrancado = a
        pestana = a.pestana
        if a.ordenarFotos { fotos.ordenarTodo() }
        if a.ordenarArchivos { Task { _ = await archivos.ordenarSolo() } }
        if a.revisar && !fotos.aEliminar.isEmpty && !fotos.paso.trabajando { revisando = true }
        if a.elegirCarpeta {
            // La hoja de Ordenar todavía está subiendo: el selector de iOS va un momento después.
            Task { try? await Task.sleep(nanoseconds: 500_000_000); eligiendoCarpeta = true }
        }
    }

    private var cabeza: some View {
        HStack {
            Button { cerrar() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                    .background(Circle().fill(noche ? Color.white.opacity(0.18) : Tinta.tinta.opacity(0.06)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(noche ? 0.35 : 0), lineWidth: 0.5))
            }.buttonStyle(.plain).accessibilityLabel("Cerrar")
            Spacer()
            Text("Ordenar el teléfono").font(Tipo.serif(26)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
    }
}

// MARK: - Fotos · Los 4 trabajando

/// La pantalla de Fotos (Juan, 15-dic-2026): Alma abajo comanda a Los 4, que salen de la isla, trabajan y vuelven a ella
/// (OrdenarEscenaReglas). Un solo reloj: el TimelineView mueve todo (EscenaOrdenar.paso) y un Canvas lo dibuja; nada de un
/// timer por foto. Con «Reducir movimiento», Los 4 quedan quietos en fila (el que trabaja parpadea despacio) y hay una barra.
struct EscenaOrdenarVista: View {
    @ObservedObject private var f = OrdenarFotos.shared
    @StateObject private var escena = EscenaOrdenar()
    @Environment(\.accessibilityReduceMotion) private var quieto
    /// Cambió la Forma de ordenar: «¿Lo ordeno así ahora?» (Juan, 15-dic-2026).
    @State private var preguntarForma = false
    let revisar: () -> Void
    /// Sobre el cielo de noche (Ordenar › Fotos con el diseño de Lo que pienso): letra clara y «Libera X GB» va aparte, al
    /// final de las tarjetas (OrdenFotosVista).
    var nocturna = false
    /// Dónde está la roca oficial en la pantalla (RocaOficialOrdenar): Alma da las órdenes desde ahí.
    var rocaEn: CGPoint? = nil
    /// Arriba de las tarjetas (ya ordenado): la escena más baja, con una fila de carpetas.
    var compacta = false
    private var tinta: Color { nocturna ? Color(hex: 0xFFFDFB) : Tinta.tinta }
    private var suave: Color { nocturna ? Color(hex: 0xFFFDFB, opacity: 0.72) : Tinta.suave }
    typealias Rio = OrdenarRioReglas
    typealias R = OrdenarReglas
    typealias ER = OrdenarEscenaReglas

    /// Analizado ya cuenta como listo (Juan, 18-dic-2026): las carpetas se ven antes de crear los álbumes en Fotos.
    private var pantalla: Rio.Pantalla {
        Rio.pantalla(trabajando: f.paso.trabajando, ordenado: f.paso == .ordenado || (f.paso == .listo && f.analizado), eliminadas: f.eliminadas)
    }

    private var fase: Rio.Fase {
        switch f.paso {
        case .mirando: return .mirando
        case .ordenando: return .armando
        default: return .leyendo
        }
    }

    /// La fase de verdad mientras ordena (nil si no).
    private var faseViva: Rio.Fase? { pantalla == .ordenando ? fase : nil }

    var body: some View {
        VStack(spacing: 0) {
            escenaVista
            // Arriba de las tarjetas (compacta) lo de abajo lo dicen las tarjetas. De noche, lo de abajo queda encima de la roca
            // oficial (abajo a la derecha): ningún texto tapado (Juan, 18-dic-2026).
            if !compacta {
                abajo.padding(.horizontal, 20).padding(.bottom, nocturna ? RocaOficialOrdenar.diametro + 18 : 12)
            }
        }
        .onAppear { escena.preparar(f) }
        .onChange(of: f.version) { _, _ in escena.preparar(f) }
        .onDisappear { escena.soltarHora() }   // al irse de la escena (otra pestaña o cerrar), la hora vuelve
        .onChange(of: f.forma) { _, _ in escena.preparar(f) }
        .onChange(of: pantalla) { _, p in if p == .ordenando { escena.reiniciar() } }
        // La forma nueva ya quedó guardada; «Sí, ordénalo» rehace los álbumes de Alma con ella (nunca borra fotos) y
        // «Después» la deja para la próxima vez que se ordene.
        .confirmationDialog(R.preguntaForma, isPresented: $preguntarForma, titleVisibility: .visible) {
            Button(R.siForma) { f.ordenarTodo() }
            Button(R.despuesForma, role: .cancel) {}
        } message: {
            Text(R.mensajeForma(f.forma))
        }
    }

    // MARK: La Forma de ordenar de este usuario (se guarda en este iPhone)

    /// «No lo quiero así, lo quiero de esta otra forma»: un menú con las formas; al elegir otra se guarda y Alma pregunta.
    private var selectorForma: some View {
        VStack(spacing: 3) {
            Menu {
                Picker("Forma de ordenar", selection: Binding(get: { f.forma }, set: { if f.cambiarForma($0) { preguntarForma = true } })) {
                    ForEach(R.Forma.allCases, id: \.self) { m in Text(m.nombre).tag(m) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.stack.3d.up").font(.system(size: 12, weight: .medium))
                    Text(f.forma.nombre).font(Tipo.sans(13, .medium))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(tinta)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(tinta.opacity(0.06)))
            }
            .disabled(f.paso.trabajando)
            .accessibilityLabel("Forma de ordenar: \(f.forma.nombre)")
            .accessibilityHint("Elige cómo arma Alma tus álbumes. Queda guardada.")
            Text(f.forma.ejemplo).font(Tipo.sans(11.5)).foregroundStyle(suave).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: La escena: el carrete, la mesa, las carpetas, Alma y Los 4

    private var escenaVista: some View {
        GeometryReader { geo in
            // Los 4 salen de la isla, que está arriba de la escena: el lienzo sube hasta el borde de la pantalla. Dónde viven
            // es LosCuatroIslaReglas (en puntos de la pantalla).
            let marco = geo.frame(in: .global)
            let arriba = max(0, marco.minY)
            let v = Self.ventana
            let lugar = LosCuatroIslaReglas.lugar(ancho: Double(v?.bounds.width ?? geo.size.width), alto: Double(v?.bounds.height ?? 844),
                                                  arriba: Double(v?.safeAreaInsets.top ?? 0))
            let base = ER.Geometria(ancho: geo.size.width, alto: geo.size.height, origen: ER.P(Double(marco.minX), Double(marco.minY)), lugar: lugar)
            // La roca oficial (no un dibujo propio; Juan, 17-dic-2026): las órdenes salen de donde está, dentro de la escena.
            let g0 = ER.Geometria(ancho: geo.size.width, alto: geo.size.height, origen: base.origen, lugar: lugar,
                                  almaFuera: rocaEn.map { r in base.dentro(Double(r.x - marco.minX), Double(r.y - marco.minY)) })
            let p = pantalla
            let trabaja = p == .ordenando && !f.pausado
            let av = p == .ordenando ? f.avance : (p == .empezar ? 0 : 1)
            let viva = faseViva
            TimelineView(.animation(minimumInterval: quieto ? 1.0 / 8 : (trabaja ? 1.0 / 60 : 1.0 / 30), paused: p == .vaciar)) { ctx in
                // adentro o afuera, y de qué lado (Hub Decisión 062): lo decide la escena con su reloj, sin relojes aparte
                let g = escena.conReposo(g0, trabaja: trabaja, quieto: quieto)
                let _ = escena.tono(nocturna: nocturna)
                let _ = escena.paso(ctx.date, g: g, fase: viva, trabaja: trabaja, avance: av, quieto: quieto, listo: p == .listo)
                ZStack(alignment: .topLeading) {
                    Canvas { gc, _ in
                        gc.translateBy(x: 0, y: arriba)
                        escena.dibujar(&gc, g: g, avance: av, pantalla: p, quieto: quieto, trabaja: trabaja, fase: viva)
                    }
                    .frame(width: geo.size.width, height: geo.size.height + arriba)
                    .offset(y: -arriba)
                    .allowsHitTesting(false)
                    // Alma da las órdenes desde su roca oficial, abajo a la derecha de la hoja (RocaOficialOrdenar): aquí no
                    // se dibuja otra.
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
        }
        .frame(minHeight: compacta ? 250 : 380, maxHeight: compacta ? 250 : .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(etiquetaEscena)
    }

    private static var ventana: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }

    private var etiquetaEscena: String {
        let carpetas = escena.carpetasTexto(avance: pantalla == .ordenando ? f.avance : 1)
        switch pantalla {
        case .empezar: return "Alma abajo y Los 4 en la isla, listos para ordenar tus fotos."
        case .ordenando: return "Alma ordenando tus fotos con Los 4. " + ER.queHace(fase) + ". " + carpetas
        case .listo: return "Tus fotos en su lugar. " + carpetas
        case .vaciar: return "Alma te recuerda vaciar Eliminado."
        }
    }

    // MARK: Abajo: lo que dice Alma, quién hace qué y el botón

    @ViewBuilder private var abajo: some View {
        switch pantalla {
        case .empezar: empezar
        case .ordenando: ordenando
        case .listo: listo
        case .vaciar: vaciar
        }
    }

    private var empezar: some View {
        VStack(spacing: 8) {
            Text(f.analizado ? "\(ActividadReglas.miles(f.resumen.total.cantidad)) fotos · \(R.texto(bytes: f.resumen.total.bytes))" : "Tus fotos")
                .font(Tipo.serif(30)).multilineTextAlignment(.center)
            Text("Alma las ordena en álbumes \(f.forma.frase). Todo pasa en tu teléfono y nunca borra sin tu sí.")
                .font(Tipo.sans(13)).foregroundStyle(suave).multilineTextAlignment(.center)
            switch f.paso {
            case .sinPermiso:
                Text("Alma no tiene permiso para ver tus fotos.").font(Tipo.sans(13, .medium))
                Button("Abrir Ajustes › Alma › Fotos") { abrirAjustes() }.font(Tipo.sans(13, .medium))
            case .fallo(let t):
                Text(t).font(Tipo.sans(13)).foregroundStyle(.red).multilineTextAlignment(.center)
            default:
                EmptyView()
            }
            if f.limitado {
                Text("Alma solo ve las fotos que le diste. Para ordenarlas todas: Ajustes › Alma › Fotos › Acceso total.")
                    .font(Tipo.sans(12)).foregroundStyle(suave).multilineTextAlignment(.center)
            }
            // De noche la pantalla es de categorías (Juan, 18-dic-2026): sin el selector de formas viejas.
            if !nocturna { selectorForma.padding(.top, 2) }
            BotonRio(noche: nocturna, titulo: "Ordenar", oscuro: true) { f.ordenarTodo() }.padding(.top, 4)
        }
    }

    private var ordenando: some View {
        VStack(spacing: 6) {
            Text(f.pausado ? "En pausa" : "Ordenando…").font(Tipo.serif(30))
            if f.totalFotos > 0 {
                Text(Rio.contador(avance: f.avance, total: f.totalFotos) + " fotos")
                    .font(Tipo.sans(14, .medium)).foregroundStyle(suave).monospacedDigit()
                    .contentTransition(.numericText())
            }
            leyenda.padding(.top, 4)
            BotonRio(noche: nocturna, titulo: f.pausado ? "Seguir" : "Pausar", oscuro: f.pausado) {
                if f.pausado { f.seguir() } else { f.pausar() }
            }.padding(.top, 6)
            if f.pausado {
                Button("Parar") { f.cancelar() }.font(Tipo.sans(13, .medium)).foregroundStyle(suave)
            }
        }
    }

    /// Quién hace qué: Los 4 con su oficio; se resalta el que trabaja en esta fase (la de verdad de OrdenarFotos).
    private var leyenda: some View {
        let on = f.pausado ? [] : ER.trabajan(faseViva)
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6)], spacing: 6) {
            ForEach(ER.Oficio.allCases, id: \.self) { o in
                let activo = on.contains(o)
                HStack(spacing: 6) {
                    ChispaCuatro(rol: o.rol, lado: 16)
                    (Text(o.nombre).bold() + Text(" " + o.verbo)).font(Tipo.sans(11.5)).lineLimit(1)
                }
                .foregroundStyle(activo ? Tinta.tinta : suave)
                .padding(.horizontal, 9).padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Capsule().fill(activo ? Color.white : tinta.opacity(0.05)))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ER.queHace(fase))
    }

    private var listo: some View {
        Group {
            if nocturna { listoNoche } else { listoDia }
        }
    }

    /// De noche (Ordenar › Fotos con el diseño de Lo que pienso): el orden es lo primero; «Libera X GB» va al final de las
    /// tarjetas (OrdenFotosVista), como algo secundario.
    private var listoNoche: some View {
        VStack(spacing: 4) {
            Text("Todo en su lugar").font(Tipo.serif(26))
            Text(f.hayAlbumes ? "Tus álbumes están en Fotos › Álbumes › «\(R.carpetaCategorias)»." : "Alma no encontró fotos para agrupar todavía.")
                .font(Tipo.sans(12.5)).foregroundStyle(suave).multilineTextAlignment(.center)
            Button("Ordenar otra vez") { f.ordenarTodo() }.font(Tipo.sans(12, .medium)).foregroundStyle(tinta).padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
    }

    private var listoDia: some View {
        let sobra = !f.aEliminar.isEmpty
        return VStack(alignment: .leading, spacing: 6) {
            Text(sobra ? "LO QUE SOBRA" : "LISTO").font(Tema.rotulo(11)).tracking(1.6).foregroundStyle(Tinta.peach)
            Text(sobra ? Rio.libera(bytes: f.liberable) : "Todo en su lugar").font(Tipo.serif(32))
            Text(Rio.detalleSobra(f.sugerencias, sin: f.guardar)).font(Tipo.sans(13)).foregroundStyle(suave)
                .fixedSize(horizontal: false, vertical: true)
            if sobra {
                BotonRio(noche: nocturna, titulo: "Ver grupos para liberar", oscuro: true) { revisar() }.padding(.top, 6)
            }
            Text("Ya están en Fotos › Álbumes: \((f.formaArmada ?? f.forma).carpetas.joined(separator: " y "))")
                .font(Tipo.sans(11.5)).foregroundStyle(suave).frame(maxWidth: .infinity).multilineTextAlignment(.center)
            selectorForma.padding(.top, 2)
            Button("Ordenar otra vez") { f.ordenarTodo() }.font(Tipo.sans(12, .medium)).frame(maxWidth: .infinity)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.white)
            .shadow(color: Color.black.opacity(0.12), radius: 18, y: -4))
    }

    private var vaciar: some View {
        VStack(spacing: 8) {
            Text(Rio.tituloVaciar(cantidad: f.eliminadas)).font(Tipo.serif(30)).multilineTextAlignment(.center)
            Text(Rio.textoVaciar(bytes: f.bytesEliminados)).font(Tipo.sans(13)).foregroundStyle(suave)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ForEach(["Fotos", "Álbumes", "Eliminado", "Eliminar todo"], id: \.self) { p in
                    Text(p).font(Tipo.sans(11.5, .medium)).padding(.horizontal, 9).padding(.vertical, 5)
                        .background(Capsule().fill(p == "Eliminar todo" ? Tinta.peach.opacity(0.18) : tinta.opacity(0.06)))
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Fotos, Álbumes, Eliminado, Eliminar todo")
            BotonRio(noche: nocturna, titulo: "Abrir Fotos", oscuro: true) {
                if let u = URL(string: "photos-redirect://") { UIApplication.shared.open(u) }
            }.padding(.top, 6)
            Button("Ordenar otra vez") { f.ordenarTodo() }.font(Tipo.sans(12, .medium))
        }
    }

    private func abrirAjustes() {
        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
    }
}

/// El botón grande de la pantalla de Fotos (Ordenar · Pausar · Revisar · Abrir Fotos). De noche (Lo que pienso): el
/// principal es claro con letra oscura y el otro, de vidrio con letra clara.
struct BotonRio: View {
    var noche = false
    let titulo: String
    var oscuro = false
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            Text(titulo).font(Tipo.sans(16, .semibold))
                .frame(maxWidth: .infinity).frame(height: 54)
                .foregroundStyle(noche ? (oscuro ? Color(hex: 0x3E3F3F) : Color(hex: 0xFFFDFB)) : (oscuro ? Color.white : Tinta.tinta))
                .background(Capsule().fill(noche ? (oscuro ? Color(hex: 0xFAF8F6, opacity: 0.94) : Color.white.opacity(0.2))
                                                 : (oscuro ? Tinta.tinta : Tinta.tinta.opacity(0.07))))
                .overlay(Capsule().strokeBorder(Color.white.opacity(noche && !oscuro ? 0.45 : 0), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}

/// El estado de la escena: Los 4 (con resorte), las obras en curso, los puntos de luz, las chispas de Alma y las carpetas
/// ya creadas. Lo mueve el único reloj (TimelineView de EscenaOrdenarVista); quién hace qué, los tiempos y los topes son
/// OrdenarEscenaReglas. Solo unas pocas miniaturas de verdad (MiniaturasFotos, sin internet), de 144 px como mucho y nunca
/// más de 5 guardadas.
@MainActor
final class EscenaOrdenar: ObservableObject {
    typealias ER = OrdenarEscenaReglas
    typealias O = OrdenarReglas
    private(set) var empuje = 0.0
    private var fotos: [O.Foto] = []
    private var sobran: Set<String> = []
    private var motivos: [String: O.Motivo] = [:]
    private var forma: O.Forma = O.formaDeFabrica
    private var plan = ER.Plan()
    private var planCupo = 0
    private var sucio = true
    /// Los 4 (por OrdenarEscenaReglas.Oficio.rawValue): en casa (la isla), saliendo, trabajando o volviendo.
    private var d = [ER.Destello](repeating: ER.Destello(), count: 4)
    private var llamado = [false, false, false, false]
    private var latido4 = [0.0, 0.0, 0.0, 0.0]
    private var obras: [ER.Obra] = []
    private var k = 0
    private var prox = 0.0
    private var reloj = 0.0
    /// La semilla de la Espera viva de Los 4 en esta escena (otra cada vez que se abre).
    private let semilla4 = UInt32.random(in: 0 ... UInt32.max)
    private var parts: [ER.Particula] = []
    private var creadas: Set<String> = []
    private var latido: [String: Double] = [:]
    private var latRev = 0.0
    private var enRev = 0
    private var chispas: [(oficio: ER.Oficio, t: Double)] = []
    private var ultimo: Date?
    private var imagenes: [String: UIImage] = [:]
    private var guardadas: [String] = []
    /// Tu carrete de verdad (Juan, 18-dic-2026: se veía vacío, cuadros grises): las fotos más nuevas, en miniaturas de 48 px (ER.ladoCarrete).
    private var rollo: [String: UIImage] = [:]
    private var rolloIds: [String] = []
    /// El Coordinador, libre, ordena: toca una carpeta ya hecha.
    private var toque: (nombre: String, u: Double, hecho: Bool)?
    private var esperaToque = 0.0
    private var listoMarcado = false

    /// Adentro y afuera (Hub Decisión 062; Juan, 16-dic-2026: «estén en un lado o estén en el otro o estén abajo… no me
    /// gusta que estén 2 de un lado y 2 del otro»): cuando dejan de trabajar, 30 s adentro de la isla grande
    /// (LosCuatroIslaReglas.estado, creceIsla con el resorte de siempre); luego afuera, del lado de ladoAfuera (sin contexto
    /// en Ordenar: cambia con calma cada minuto), siempre los 4 juntos. Con «reducir movimiento», la isla no crece.
    private var terminoEn: Double?
    private var trabajaba4 = false
    /// Lo último que se avisó de la hora de iOS (LosCuatroIslaReglas.escondeHora): solo se avisa cuando cambia.
    private var horaOculta = false
    /// Avisa si la hora de iOS se esconde o vuelve, solo cuando cambia y fuera del cuadro (no se publica nada mientras se
    /// dibuja).
    private func avisarHora(_ oculta: Bool) {
        guard oculta != horaOculta else { return }
        horaOculta = oculta
        DispatchQueue.main.async { NotificationCenter.default.post(name: .ordenarHora, object: oculta) }
    }
    /// La escena se fue: la hora vuelve.
    func soltarHora() { avisarHora(false) }
    func conReposo(_ g0: ER.Geometria, trabaja: Bool, quieto: Bool) -> ER.Geometria {
        if trabajaba4 && !trabaja { terminoEn = reloj }
        if trabaja { terminoEn = nil }
        trabajaba4 = trabaja
        let I = LosCuatroIslaReglas.self, desde = terminoEn.map { reloj - $0 }
        var g = g0
        g.ladoIsla = I.ladoAfuera(semilla: semilla4, t: reloj)
        g.adentro = I.estado(desde: desde) == .adentro
        g.crece = quieto ? (g.adentro ? 1 : 0) : I.creceIsla(desde: desde)
        // adentro, la isla grande tapa la hora de iOS; afuera, en el iPhone la fila de los semáforos pasa por la señal y la
        // batería (Hub Decisión 087: LosCuatroIslaReglas.escondeHoraFila)
        let fila = g.enFila && I.mostrarEnReposo(trabajando: trabaja, teToca: false)
        avisarHora(I.escondeHora(g.adentro ? .adentro : .afuera, g.lugar) || I.escondeHoraFila(g.lugar, visible: fila))
        return g
    }

    /// Las fotos, lo que sobra y la Forma de ordenar (el plan se arma en el próximo cuadro, con el tamaño de la escena).
    func preparar(_ f: OrdenarFotos) {
        fotos = f.fotos
        forma = f.forma
        var m: [String: O.Motivo] = [:]
        for s in f.sugerencias { m[s.id] = s.motivo }
        motivos = m
        sobran = Set(m.keys)
        sucio = true
        pedirRollo()
    }

    /// Las miniaturas del carrete: las 28 fotos más nuevas (lo que cabe), una vez por cambio.
    private func pedirRollo() {
        let ids = fotos.sorted { ($0.fecha ?? .distantPast) > ($1.fecha ?? .distantPast) }.prefix(ER.rolloMax).map { $0.id }
        guard ids != rolloIds else { return }
        rolloIds = ids
        for v in Array(rollo.keys) where !ids.contains(v) { rollo[v] = nil }
        for id in ids where rollo[id] == nil {
            MiniaturasFotos.shared.pedir(id, lado: CGFloat(ER.ladoCarrete)) { [weak self] im in
                guard let self, let im, self.rolloIds.contains(id) else { return }
                self.rollo[id] = im
            }
        }
    }

    /// Empieza a ordenar: todo de nuevo, Los 4 en la isla hasta que Alma los llama.
    func reiniciar() {
        obras = []; parts = []; chispas = []; creadas = []; latido = [:]
        latRev = 0; enRev = 0; k = 0; prox = reloj; empuje = 0
        llamado = [false, false, false, false]
        toque = nil; esperaToque = 0; listoMarcado = false
    }

    func carpetasTexto(avance: Double) -> String {
        plan.carpetas.filter { creadas.contains($0.nombre) }
            .map { "\($0.nombre): \(ActividadReglas.miles(OrdenarRioReglas.lleno($0.total, avance: avance)))" }
            .joined(separator: ", ")
    }

    /// Un cuadro del reloj. Sin `ultimo` solo anota la hora (al volver, el primer cuadro no salta).
    func paso(_ ahora: Date, g: ER.Geometria, fase: ER.Fase?, trabaja: Bool, avance: Double, quieto: Bool, listo: Bool) {
        defer { ultimo = ahora }
        if sucio || g.cupo != planCupo {
            plan = ER.plan(fotos, forma: forma, sobran: sobran, cupo: g.cupo)
            planCupo = g.cupo; sucio = false
            // Si el plan cambió ya terminado (llegaron las fotos o cambió el cupo), sus carpetas se ven: antes quedaban
            // vacías y solo salía «+N carpetas más» (Juan, 18-dic-2026).
            if listoMarcado { creadas = Set(plan.carpetas.map { $0.nombre }) }
        }
        if listo && !listoMarcado { listoMarcado = true; creadas = Set(plan.carpetas.map { $0.nombre }); enRev = max(enRev, 6) }
        if !listo { listoMarcado = false }
        guard let u = ultimo else { return }
        let dt = min(0.05, max(0, ahora.timeIntervalSince(u)))
        guard dt > 0 else { return }
        reloj += dt
        if quieto {
            obras = []; parts = []; chispas = []
            for o in ER.Oficio.allCases { ER.mover(&d[o.rawValue], o, afuera: false, hacia: g.casa(o), g: g, dt: 10) }
            return
        }
        // Alma llama a los que la fase pide (salen de la isla); la obra siguiente espera a que lleguen.
        if trabaja {
            let nuevos = ER.necesarios(fase).filter { !llamado[$0.rawValue] }
            for o in nuevos { suceso(.manda(o)) }
            if !nuevos.isEmpty { prox = max(prox, reloj + ER.salidaCompleta) }
        }
        // Una obra nueva cada tanto, solo mientras trabajan.
        if trabaja && fase != nil {
            if reloj >= prox { prox = reloj + ER.cadencia; nuevaObra(g: g, fase: fase, avance: avance) }
        } else {
            prox = max(prox, reloj)
        }
        var objetivos: [ER.Oficio: ER.P] = [:]
        var vivas: [ER.Obra] = []
        vivas.reserveCapacity(obras.count)
        for var o in obras {
            var obj: [ER.Oficio: ER.P] = [:]
            for e in ER.avanzar(&o, dt: dt, g: g, plan: plan, objetivos: &obj) {
                if e == .lee { nacenParticulas(o, g: g) } else { suceso(e) }
            }
            for (of, p) in obj { objetivos[of] = p }
            if !o.termino { vivas.append(o) }
        }
        obras = vivas
        // Los 4: a su obra, a su puesto o a la isla (regla de Juan: salen de la isla y vuelven a ella). En casa otra vez,
        // hay que llamarlos de nuevo.
        for of in ER.Oficio.allCases {
            let i = of.rawValue
            let afuera = ER.afuera(llamado: llamado[i], trabajando: trabaja, ocupado: objetivos[of] != nil)
            let hacia = objetivos[of] ?? (afuera ? libre(of, g: g, dt: dt) : g.casa(of))
            ER.mover(&d[i], of, afuera: afuera, hacia: hacia, g: g, dt: dt)
            if !afuera && d[i].enCasa { llamado[i] = false }
            latido4[i] = ER.apaga(latido4[i], dt: dt, rapidez: 4)
        }
        var pv: [ER.Particula] = []
        pv.reserveCapacity(parts.count)
        for q0 in parts {
            var q = q0
            if ER.mover(&q, hacia: g.mesa, dt: dt) { pv.append(q) }
        }
        parts = pv
        chispas = chispas.compactMap { c -> (oficio: ER.Oficio, t: Double)? in
            let t = c.t + dt / ER.tOrden
            return t < 1 ? (oficio: c.oficio, t: t) : nil
        }
        empuje = ER.apaga(empuje, dt: dt, rapidez: 5)
        for (n, v) in latido { latido[n] = ER.apaga(v, dt: dt, rapidez: 4) }
        latRev = ER.apaga(latRev, dt: dt, rapidez: 4)
    }

    private func nuevaObra(g: ER.Geometria, fase: ER.Fase?, avance: Double) {
        let kk = k
        k += 1
        var foto: O.Foto? = nil
        if let i = ER.foto(plan: plan, k: kk, avance: avance), i >= 0, i < fotos.count { foto = fotos[i] }
        let reservadas = Set(obras.flatMap { $0.nuevas })
        let o = ER.obra(k: kk, f: foto, forma: forma, fase: fase, sobra: foto.map { sobran.contains($0.id) } ?? false,
                        motivo: foto.flatMap { motivos[$0.id] }, plan: plan, creadas: creadas, reservadas: reservadas, g: g)
        if o.real, let id = o.id { pedir(id) }
        obras.append(o)
    }

    private func suceso(_ e: ER.Suceso) {
        switch e {
        case .manda(let o):
            llamado[o.rawValue] = true
            empuje = 1
            latido4[o.rawValue] = 1
            chispas.append((oficio: o, t: 0))
        case .lee:
            break
        case .creada(let n):
            creadas.insert(n); latido[n] = 1
        case .llega(let n):
            creadas.insert(n); latido[n] = 1
        case .aparta:
            latRev = 1; enRev += 1
        case .aAlma:
            empuje = max(empuje, 0.5)
        }
    }

    /// La foto se deshace en puntos de luz del color de su tema (con tope: OrdenarEscenaReglas.maxParticulas).
    private func nacenParticulas(_ o: ER.Obra, g: ER.Geometria) {
        let n = ER.cuantasNacen(vivas: parts.count, pedidas: ER.particulas(real: o.real))
        for i in 0..<n {
            parts.append(ER.particula(i, de: n, en: g, color: o.color, a: .random(in: 0...1), b: .random(in: 0...1), c: .random(in: 0...1)))
        }
    }

    /// Adónde va uno que está afuera sin obra. El Coordinador, libre, toca una carpeta ya hecha (la ordena).
    private func libre(_ of: ER.Oficio, g: ER.Geometria, dt: Double) -> ER.P {
        var p = g.puesto(of, reloj: reloj)
        guard of == .carpetas else { return p }
        esperaToque -= dt
        let hechas = plan.carpetas.filter { creadas.contains($0.nombre) }
        if esperaToque <= 0, let c = hechas.randomElement() { esperaToque = 2.4; toque = (nombre: c.nombre, u: 0, hecho: false) }
        if var t = toque, t.u < 1 {
            t.u += dt / 0.9
            if let i = plan.indice(t.nombre) { let s = g.casilla(i); p = ER.P(s.x, s.y - 34 * g.esc) }
            if t.u >= 0.55 && !t.hecho { t.hecho = true; latido[t.nombre] = 0.5 }
            toque = t
        }
        return p
    }

    /// Pide la miniatura chica (48 pt: 144 px) y guarda solo las últimas 5.
    private func pedir(_ id: String) {
        guardadas = ER.guardar(guardadas, nueva: id)
        for v in Array(imagenes.keys) where !guardadas.contains(v) { imagenes[v] = nil }
        guard imagenes[id] == nil else { return }
        MiniaturasFotos.shared.pedir(id, lado: CGFloat(ER.ladoMiniatura)) { [weak self] im in
            guard let self, let im, self.guardadas.contains(id) else { return }
            self.imagenes[id] = im
        }
    }

    // MARK: Dibujar (un solo Canvas)

    private static let papel = Color(hex: 0xE9DFD3)
    private static let papelOscuro = Color(hex: 0xDED2C4)
    private static let coral = Color(hex: 0xE9826A)
    private static let tintaSuave = Color(hex: 0x8A847F)
    /// Sobre el cielo de noche de Ordenar › Fotos (el diseño de Lo que pienso; Juan, 17-dic-2026): la letra y los trazos
    /// claros. El dibujo y el movimiento no cambian.
    var nocturna = false
    func tono(nocturna n: Bool) { if nocturna != n { nocturna = n } }
    private var tintaE: Color { nocturna ? Color(hex: 0xFFFDFB) : Tinta.tinta }
    private var suaveE: Color { nocturna ? Color(hex: 0xFFFDFB, opacity: 0.72) : Tinta.suave }
    private var tintaSuaveE: Color { nocturna ? Color(hex: 0xFFFDFB, opacity: 0.6) : Self.tintaSuave }

    func dibujar(_ gc: inout GraphicsContext, g: ER.Geometria, avance: Double, pantalla: OrdenarRioReglas.Pantalla, quieto: Bool,
                 trabaja: Bool, fase: ER.Fase?) {
        guard pantalla != .vaciar else { return }
        carrete(&gc, g, listo: pantalla == .listo)
        cubeta(&gc, g, n: pantalla == .empezar ? nil : OrdenarRioReglas.lleno(sobran.count, avance: avance), listo: pantalla == .listo)
        carpetas(&gc, g, avance: avance, pantalla: pantalla, quieto: quieto)
        if quieto {
            if pantalla == .ordenando { barra(&gc, g, avance: avance) }
        } else {
            for o in obras { obra(&gc, g, o) }
            for q in parts where q.vida >= 0 {
                var c = gc
                c.opacity = max(0, 1 - max(0, q.vida - 0.6) / 0.5) * 0.9
                c.fill(circulo(ER.P(q.x, q.y), q.r), with: .color(q.blanca ? Color.white : Color(hex: q.color)))
            }
            for ch in chispas { chispa(&gc, g, ch.oficio, ch.t) }
        }
        let activos = ER.trabajan(fase)
        // la isla grande (recién terminaron): una forma negra pegada a la isla de verdad; Los 4 descansan encima, juntos
        if let r = g.islaGrande { gc.fill(Path(roundedRect: r, cornerRadius: r.height / 2), with: .color(.black)) }
        for of in ER.Oficio.allCases { los4(&gc, g, of, quieto: quieto, trabaja: trabaja, activo: activos.contains(of)) }
    }

    private func circulo(_ p: ER.P, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
    }

    private func texto(_ gc: inout GraphicsContext, _ t: String, _ p: ER.P, tam: Double, peso: Font.Weight, color: Color) {
        gc.draw(Text(t).font(.system(size: tam, weight: peso)).foregroundStyle(color), at: CGPoint(x: p.x, y: p.y), anchor: .top)
    }

    private func carrete(_ gc: inout GraphicsContext, _ g: ER.Geometria, listo: Bool) {
        var c = gc
        c.opacity = listo ? (rollo.isEmpty ? 0.35 : 0.75) : 1
        let r = CGRect(x: g.carreteX, y: g.carreteY, width: g.carreteAncho, height: g.carreteAlto)
        let forma = Path(roundedRect: r, cornerRadius: 12)
        c.fill(forma, with: .color(tintaE.opacity(0.05)))
        var k = c
        k.clip(to: forma)
        var x = r.minX + 4, j = 0
        while x < r.maxX {
            let celda = CGRect(x: x, y: r.minY + 5, width: 14, height: r.height - 10)
            let marco = Path(roundedRect: celda, cornerRadius: 3)
            if j < rolloIds.count, let im = rollo[rolloIds[j]], im.size.width > 0, im.size.height > 0 {
                // la foto de verdad, recortada a su tira (llena la tira sin deformarse)
                let e = max(celda.width / im.size.width, celda.height / im.size.height)
                let w = im.size.width * e, h = im.size.height * e
                var q = k
                q.clip(to: marco)
                q.draw(Image(uiImage: im), in: CGRect(x: celda.midX - w / 2, y: celda.midY - h / 2, width: w, height: h))
            } else {
                k.fill(marco, with: .color(tintaE.opacity(0.06 + Double(j % 3) * 0.015)))
            }
            x += 17; j += 1
        }
        texto(&c, "TU CARRETE", ER.P(r.midX, r.maxY + 4), tam: 10, peso: .semibold, color: tintaSuaveE)
    }

    /// «Para revisar»: una cubeta abierta con borde de rayas coral; lo apartado se queda a la vista (nada se destruye).
    private func cubeta(_ gc: inout GraphicsContext, _ g: ER.Geometria, n: Int?, listo: Bool) {
        let p = g.revisar, e = g.esc, w = 80 * e, h = 38 * e
        var c = gc
        c.translateBy(x: p.x, y: p.y)
        let s = 1 + 0.08 * latRev
        c.scaleBy(x: s, y: s)
        var borde = Path()
        borde.move(to: CGPoint(x: -w / 2, y: -h / 2))
        borde.addLine(to: CGPoint(x: -w / 2, y: h / 2 - 12))
        borde.addQuadCurve(to: CGPoint(x: -w / 2 + 14, y: h / 2), control: CGPoint(x: -w / 2, y: h / 2))
        borde.addLine(to: CGPoint(x: w / 2 - 14, y: h / 2))
        borde.addQuadCurve(to: CGPoint(x: w / 2, y: h / 2 - 12), control: CGPoint(x: w / 2, y: h / 2))
        borde.addLine(to: CGPoint(x: w / 2, y: -h / 2))
        c.fill(borde, with: .color(Self.coral.opacity(0.07)))
        c.stroke(borde, with: .color(Self.coral), style: StrokeStyle(lineWidth: 1.4, dash: [4, 3]))
        let apartadas = listo ? 6 : min(6, enRev)
        for i in 0..<apartadas {
            let r = CGRect(x: -w / 2 + 8 + Double(i) * 10 * e, y: h / 2 - 14 - Double(i % 2) * 3, width: 12 * e, height: 9)
            c.fill(Path(roundedRect: r, cornerRadius: 2.5), with: .color(Color(hex: i % 2 == 1 ? 0x9AA3B5 : 0xB9AFA6).opacity(0.8)))
        }
        texto(&gc, "Para revisar", ER.P(p.x, p.y + h / 2 + 5), tam: 11.5, peso: .bold, color: Self.coral)
        if let n { texto(&gc, ActividadReglas.miles(n), ER.P(p.x, p.y + h / 2 + 19), tam: 10.5, peso: .medium, color: tintaSuaveE) }
    }

    /// Las carpetas de verdad: aparecen cuando el Coordinador las dibuja (su trazo naranja y su nombre letra a letra).
    private func carpetas(_ gc: inout GraphicsContext, _ g: ER.Geometria, avance: Double, pantalla: OrdenarRioReglas.Pantalla, quieto: Bool) {
        let e = g.esc, te = min(1.15, e)
        for (i, cp) in plan.carpetas.prefix(g.cupo).enumerated() {
            let hecha = creadas.contains(cp.nombre) || (quieto && pantalla != .empezar)
            let haciendo = obras.first { $0.creando == cp.nombre }
            guard hecha || haciendo != nil else { continue }
            let p = haciendo?.crea ?? 1
            let s = g.casilla(i), w = 60 * e, h = 44 * e
            let pts = ER.contorno(s, esc: e)
            var forma = Path()
            forma.move(to: CGPoint(x: pts[0].x, y: pts[0].y))
            for q in pts.dropFirst() { forma.addLine(to: CGPoint(x: q.x, y: q.y)) }
            var c = gc
            let lat = 1 + 0.08 * (latido[cp.nombre] ?? 0)
            c.translateBy(x: s.x, y: s.y); c.scaleBy(x: lat, y: lat); c.translateBy(x: -s.x, y: -s.y)
            let relleno = hecha ? 1 : max(0, (p - 0.7) / 0.3)
            if relleno > 0 {
                var r = c
                r.opacity = relleno
                r.fill(forma, with: .color(Self.papel))
                r.fill(Path(roundedRect: CGRect(x: s.x - w / 2, y: s.y + h / 2 - 13 * e, width: w, height: 13 * e), cornerRadius: 6),
                       with: .color(Self.papelOscuro))
                r.fill(circulo(ER.P(s.x, s.y - 4 * e), 5 * e), with: .color(Color(hex: cp.color)))
            }
            if !hecha {
                c.stroke(forma.trimmedPath(from: 0, to: p), with: .color(Self.color(.carpetas)),
                         style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            let letras = hecha ? cp.nombre.count : Int(Double(cp.nombre.count) * max(0, (p - 0.45) / 0.55))
            if letras > 0 {
                texto(&gc, String(cp.nombre.prefix(letras)), ER.P(s.x, s.y + h / 2 + 6), tam: 11.5 * te, peso: .bold, color: tintaE)
            }
            if hecha && pantalla != .empezar {
                texto(&gc, ActividadReglas.miles(OrdenarRioReglas.lleno(cp.total, avance: avance)), ER.P(s.x, s.y + h / 2 + 21 * te),
                      tam: 10.5 * te, peso: .medium, color: tintaSuaveE)
            }
        }
        // Las que no caben: «+N carpetas más».
        if plan.mas > 0 && (pantalla == .listo || creadas.count >= g.cupo - 1 || (quieto && pantalla != .empezar)) {
            let s = g.casilla(g.cupo - 1)
            gc.fill(Path(roundedRect: CGRect(x: s.x - 30 * e, y: s.y - 22 * e, width: 60 * e, height: 44 * e), cornerRadius: 9),
                    with: .color(tintaE.opacity(0.06)))
            texto(&gc, "+\(plan.mas)", ER.P(s.x, s.y - 9), tam: 15, peso: .bold, color: suaveE)
            texto(&gc, "carpetas más", ER.P(s.x, s.y + 22 * e + 6), tam: 11.5 * te, peso: .bold, color: tintaE)
            if pantalla != .empezar {
                texto(&gc, ActividadReglas.miles(OrdenarRioReglas.lleno(plan.masTotal, avance: avance)), ER.P(s.x, s.y + 22 * e + 21 * te),
                      tam: 10.5 * te, peso: .medium, color: tintaSuaveE)
            }
        }
    }

    /// Con «Reducir movimiento»: una barra de avance bajo Los 4.
    private func barra(_ gc: inout GraphicsContext, _ g: ER.Geometria, avance: Double) {
        let w = min(g.ancho * 0.7, 360), x = (g.ancho - w) / 2, y = g.mesa.y + 44
        gc.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: 6), cornerRadius: 3), with: .color(Color(hex: 0xE9E3DD)))
        gc.fill(Path(roundedRect: CGRect(x: x, y: y, width: max(6, w * min(1, max(0, avance))), height: 6), cornerRadius: 3),
                with: .color(Tinta.peach))
    }

    /// Una obra: la foto (de verdad o luz) que el Buscador sube y lee, el anillo del Revisor, la luz que viaja y su etiqueta.
    private func obra(_ gc: inout GraphicsContext, _ g: ER.Geometria, _ o: ER.Obra) {
        let tL = ER.empiezaLee, tO = ER.mandaEnviar, L = g.lado
        if let pos = o.foto, o.t < tO {
            let u = o.t < tL ? 0 : (o.t - tL) / ER.tLee
            let a = 1 - ER.suave(min(1, u / 0.8))
            if a > 0.01 {
                let lado = L * (0.85 + 0.15 * a)
                var c = gc
                c.opacity = a
                c.translateBy(x: pos.x, y: pos.y)
                c.rotate(by: .degrees((o.k % 2 == 1 ? 1 : -1) * 3.4 * a))
                let r = CGRect(x: -lado / 2, y: -lado / 2, width: lado, height: lado)
                if o.real, let id = o.id, let im = imagenes[id] {
                    c.fill(Path(roundedRect: r.insetBy(dx: -2, dy: -2), cornerRadius: lado * 0.24), with: .color(Color.white))
                    var k = c
                    k.clip(to: Path(roundedRect: r, cornerRadius: lado * 0.22))
                    let t = im.size, esc = max(r.width / max(1, t.width), r.height / max(1, t.height))
                    let w = t.width * esc, h = t.height * esc
                    k.draw(Image(uiImage: im), in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
                } else {
                    var k = c
                    k.opacity = a * 0.55
                    k.fill(Path(roundedRect: r.insetBy(dx: lado * 0.1, dy: lado * 0.1), cornerRadius: lado * 0.2), with: .color(Color(hex: o.color)))
                }
                if u > 0 && u < 0.7 {   // la luz del Buscador que lee
                    let yy = -lado / 2 + lado * (u / 0.7)
                    var k = c
                    k.opacity = a * 0.85
                    k.fill(Path(CGRect(x: -lado / 2, y: yy - 1.2, width: lado, height: 2.4)), with: .color(Self.color(.clasifica)))
                }
            }
            if o.cuida && o.t >= tL {   // el anillo del Revisor
                let pc = min(1, (o.t - tL) / ER.tCuida)
                var anillo = Path()
                anillo.addArc(center: CGPoint(x: pos.x, y: pos.y), radius: L * 0.72, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * pc), clockwise: false)
                gc.stroke(anillo, with: .color(Self.color(.cuida)), lineWidth: 2)
            }
        }
        // La luz: nace en la mesa y viaja a su carpeta, a «Para revisar» o a Alma.
        let crece = o.t < tL ? 0 : min(1, (o.t - tL) / ER.tLee)
        let lp = (o.t >= tO ? o.luz : nil) ?? g.mesa
        var fin = 1.0
        if o.t >= tO && o.u1 >= 1 && (o.destinos.count < 2 || o.u2 >= 1) { fin = max(0, 1 - (o.t - tO - ER.tEnvia) / 0.25) }
        if o.sobra && o.aparto { fin = 0 }
        if crece > 0 && fin > 0 {
            luz(&gc, lp, 6.5 * crece * g.esc, Color(hex: o.color), fin)
            if o.cuida {
                var c = gc
                c.opacity = fin
                c.stroke(circulo(lp, 10 * g.esc * crece), with: .color(Self.color(.cuida)), lineWidth: 1.4)
            }
            if let l2 = o.luz2, o.u2 > 0, o.u2 < 1 { luz(&gc, l2, 4.5 * g.esc, Color(hex: ER.colorAnio), 1) }
        }
        // La etiqueta de su tema, bajo la mesa.
        if !o.etiqueta.isEmpty && o.t > tL + 0.25 && o.t < tO + 0.5 {
            var c = gc
            c.opacity = min(1, (o.t - tL - 0.25) / 0.2) * min(1, (tO + 0.5 - o.t) / 0.2)
            let te = min(1.15, g.esc)
            let t = c.resolve(Text(o.etiqueta).font(.system(size: 12 * te, weight: .semibold))
                .foregroundStyle(o.sobra ? Self.coral : Tinta.tinta))
            let tam = t.measure(in: CGSize(width: 320, height: 40))
            let y0 = g.mesa.y + L / 2 + 10
            c.fill(Path(roundedRect: CGRect(x: g.mesa.x - tam.width / 2 - 9, y: y0, width: tam.width + 18, height: tam.height + 9), cornerRadius: (tam.height + 9) / 2),
                   with: .color(Color.white))
            c.draw(t, at: CGPoint(x: g.mesa.x, y: y0 + 4.5), anchor: .top)
        }
    }

    private func luz(_ gc: inout GraphicsContext, _ p: ER.P, _ r: Double, _ color: Color, _ a: Double) {
        var c = gc
        c.opacity = 0.25 * a
        c.fill(circulo(p, r * 2.2), with: .color(color))
        c.opacity = a
        c.fill(circulo(p, r), with: .color(color))
        c.opacity = 0.8 * a
        c.fill(circulo(ER.P(p.x - r * 0.25, p.y - r * 0.25), r * 0.38), with: .color(Color.white))
    }

    /// La orden de Alma: una chispa que sale de su borde de arriba hacia el que manda.
    private func chispa(_ gc: inout GraphicsContext, _ g: ER.Geometria, _ of: ER.Oficio, _ t: Double) {
        let b = d[of.rawValue].pos, a = ER.P(g.alma.x, g.alma.y - g.radio * 1.02)
        let ctrl = ER.P((a.x + b.x) / 2 + (Double(of.rawValue) - 1.5) * 30, min(a.y, b.y) - 30)
        let u = ER.sale(t)
        let p = ER.bez(a, ctrl, b, u), q = ER.bez(a, ctrl, b, max(0, u - 0.18))
        let col = Self.color(of)
        var c = gc
        c.opacity = 1 - t * 0.5
        var linea = Path()
        linea.move(to: CGPoint(x: q.x, y: q.y))
        linea.addLine(to: CGPoint(x: p.x, y: p.y))
        c.stroke(linea, with: .color(col), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        c.fill(circulo(p, 2.6), with: .color(col))
    }

    /// El color de uno de Los 4 (el de LosCuatroIsla, la única fuente para pintarlos).
    private static func color(_ o: ER.Oficio) -> Color { Color(hex: LosCuatroIsla.colores[o.indice]) }

    /// La Espera viva de uno de Los 4 en su casa (LosCuatroIslaReglas.espera; Hub Decisión 062): cada uno a su manera y
    /// nunca dos a la vez, en la fila de su casa (siempre los 4 juntos: charlan los vecinos de la fila, también en el iPad).
    private func espera4(_ of: ER.Oficio, _ g: ER.Geometria, suave: Bool) -> LosCuatroIslaReglas.Espero {
        var ipad = false
        if case .isla(let ap) = g.lugar { ipad = ap.ipad }
        let N = LosCuatroIslaReglas.Num.self
        return LosCuatroIslaReglas.espera(of.indice, t: reloj, semilla: semilla4, suave: suave, paso: ipad && !g.adentro ? N.ipadPaso : N.orejaPaso)
    }

    /// Uno de Los 4 descansando en la fila de los semáforos, al lado de la isla (Hub Decisión 087): su mini universo con la
    /// chispa de siempre, con su nube de 12 pt (LosCuatroIsla.enFila), nítido, encendido y en su sitio, sin la Espera viva que
    /// lo encoge. Si la regla de reposo dice que no se ven (LosCuatroIslaReglas.mostrarEnReposo), no se pinta.
    private func fila4(_ gc: inout GraphicsContext, _ of: ER.Oficio, en p: ER.P, trabaja: Bool, quieto: Bool) {
        guard LosCuatroIslaReglas.mostrarEnReposo(trabajando: trabaja, teToca: false) else { return }
        LosCuatroIsla.enFila(&gc, of.indice, en: CGPoint(x: p.x, y: p.y), claro: true, t: reloj, quieto: quieto)
    }

    /// Uno de Los 4, pintado con la pieza común (LosCuatroIsla.punto): en casa chiquito (su tamaño de reposo) y con la Espera
    /// viva, afuera de su tamaño de trabajo, con una estela corta si va rápido y un latido cuando Alma le da una orden. Con
    /// «Reducir movimiento», quieto: en casa solo respira despacio y el que trabaja parpadea despacio (menos de 3 veces por segundo).
    private func los4(_ gc: inout GraphicsContext, _ g: ER.Geometria, _ of: ER.Oficio, quieto: Bool, trabaja: Bool, activo: Bool) {
        let i = of.rawValue, dd = d[i]
        if quieto {
            let p = trabaja ? g.puestoQuieto(of) : g.casa(of)
            var c = gc
            if trabaja && activo {
                c.opacity = 0.6 + 0.4 * (0.5 + 0.5 * sin(reloj * 2 * Double.pi * ER.parpadeo(trabaja: true) + Double(i)))
            } else if trabaja {
                c.opacity = 0.45
            }
            if !trabaja {
                if g.enFila { fila4(&gc, of, en: p, trabaja: trabaja, quieto: true); return }
                let e = espera4(of, g, suave: true)
                LosCuatroIsla.punto(&c, of.indice, en: CGPoint(x: p.x + e.x, y: p.y + e.y), escala: LosCuatroIslaReglas.Num.reposo * e.escala, estira: e.estira, rumbo: e.rumbo, claro: true, t: reloj, quieto: quieto)
                return
            }
            LosCuatroIsla.punto(&c, of.indice, en: CGPoint(x: p.x, y: p.y), escala: trabaja ? 1 : LosCuatroIslaReglas.Num.reposo, claro: true, t: reloj, quieto: quieto)
            if trabaja { texto(&gc, of.nombre, ER.P(p.x, p.y + 14), tam: 10, peso: .semibold, color: suaveE) }
            return
        }
        let v = hypot(dd.m.vx, dd.m.vy)
        if dd.modo == .trabaja && v > 40 {   // la estela
            let L = min(22, v * 0.05)
            var e = gc
            e.opacity = 0.3
            var linea = Path()
            linea.move(to: CGPoint(x: dd.m.x, y: dd.m.y))
            linea.addLine(to: CGPoint(x: dd.m.x - dd.m.vx / v * L, y: dd.m.y - dd.m.vy / v * L))
            e.stroke(linea, with: .color(Self.color(of)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
        if dd.enCasa {
            if g.enFila { fila4(&gc, of, en: ER.P(dd.m.x, dd.m.y), trabaja: trabaja, quieto: quieto); return }
            let e = espera4(of, g, suave: false)
            LosCuatroIsla.punto(&gc, of.indice, en: CGPoint(x: dd.m.x + e.x, y: dd.m.y + e.y), escala: dd.escala * e.escala, latido: latido4[i], estira: e.estira, rumbo: e.rumbo, claro: true, t: reloj, quieto: quieto)
            return
        }
        LosCuatroIsla.punto(&gc, of.indice, en: CGPoint(x: dd.m.x, y: dd.m.y), escala: dd.escala, latido: latido4[i], claro: true, t: reloj, quieto: quieto)
    }
}

/// Liberar espacio (Juan, 18-dic-2026): en lugar de fotos sueltas, grupos sugeridos (Clase › carpeta › subcarpeta › año). Se
/// ven como un mosaico de carpetas, igual que Fotos › Álbumes (Juan eligió C el 31-dic-2026; antes, A · Tarjetas con muestra):
/// cada celda con sus fotos, cuántas son, cuánto ocupan y su «Eliminar». Tocar la celda abre lo de adentro o sus fotos (ahí
/// tocar una la guarda); «Eliminar» pide el sí de Alma (el confirmationDialog de OrdenarVista) y después iOS pregunta el suyo.
/// Nunca mueve nada sola.
struct RevisarFotosVista: View {
    @ObservedObject private var f = OrdenarFotos.shared
    /// Abre la pregunta de Alma en OrdenarVista para ese grupo (nunca mueve nada por sí sola).
    let mover: (LiberarEspacioReglas.Grupo) -> Void
    typealias R = OrdenarReglas
    typealias L = LiberarEspacioReglas

    var body: some View {
        let total = R.texto(bytes: L.total(f.grupos).bytes)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Liberar espacio").font(Tipo.serif(30)).accessibilityAddTraits(.isHeader)
                Text((f.grupos.isEmpty ? "" : "Libera hasta \(total). ") + "Alma te sugiere grupos; tú decides cuál se va. Nunca entran fotos con personas, favoritas, Live Photos, las de tus álbumes ni las que tomaste con la cámara (salvo copias repetidas o borrosas).")
                    .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                if f.eliminadas > 0 {
                    // Lo que ya se movió: Alma dice que queda 30 días en Eliminado y cómo liberar el espacio ya.
                    Text(R.avisoEliminado(cantidad: f.eliminadas, bytes: f.bytesEliminados)).font(Tipo.sans(13, .medium))
                }
                MosaicoLiberar(celdas: L.celdas(f.grupos), nombre: L.corto, mover: mover)
                if f.grupos.isEmpty {
                    Text("No hay nada sugerido para eliminar.").font(Tipo.sans(14))
                }
            }
            .foregroundStyle(Tinta.tinta)
            .padding(16)
        }
        .background(FondoAtardecer())
        .navigationTitle(total)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { f.regrupar() }   // por si cambió una categoría desde la última vez
    }
}

/// El mosaico: dos columnas en el iPhone, más en el iPad; con la letra muy grande, una (para que nada se corte).
struct MosaicoLiberar: View {
    let celdas: [LiberarEspacioReglas.Grupo]
    let nombre: (LiberarEspacioReglas.Grupo) -> String
    let mover: (LiberarEspacioReglas.Grupo) -> Void
    @Environment(\.dynamicTypeSize) private var letra

    var body: some View {
        let columnas = letra.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 130), spacing: 8, alignment: .top)]
        LazyVGrid(columns: columnas, spacing: 8) {
            ForEach(celdas) { g in CeldaCarpetaLiberar(g: g, nombre: nombre(g), mover: mover) }
        }
    }
}

/// Una carpeta del mosaico: sus 4 fotos, su nombre, «120 fotos · 180 MB» y «Eliminar». Tocarla abre sus carpetas de adentro
/// (si hay más de una) o sus fotos.
struct CeldaCarpetaLiberar: View {
    let g: LiberarEspacioReglas.Grupo
    let nombre: String
    let mover: (LiberarEspacioReglas.Grupo) -> Void
    typealias L = LiberarEspacioReglas
    private static let rojo = Color(hex: 0xB43A27)
    /// Lo que oye VoiceOver: por qué se sugiere y qué abre.
    private var pista: String {
        let porQue = L.Clase.allCases.first { $0.titulo == g.ruta.first }?.porQue ?? ""
        return porQue + (L.adentro(g).isEmpty ? " Abre sus fotos." : " Abre sus carpetas.")
    }

    var body: some View {
        let m = g.muestra
        VStack(alignment: .leading, spacing: 2) {
            NavigationLink {
                if L.adentro(g).isEmpty { GrupoFotosVista(titulo: g.id, ids: g.ids) } else { CarpetaLiberarVista(id: g.id, mover: mover) }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 3), GridItem(.flexible())], spacing: 3) {
                        ForEach(0 ..< L.muestraCantidad, id: \.self) { i in
                            if i < m.count { MuestraFotoLiberar(id: m[i]).id(m[i]) } else { Color.black.opacity(0.04).aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 5)) }
                        }
                    }
                    .padding(.bottom, 4)
                    Text(nombre).font(Tipo.sans(13, .semibold)).foregroundStyle(Tinta.tinta).lineLimit(2)
                    Text(L.resumen(g)).font(Tipo.sans(11, .medium)).foregroundStyle(Tinta.suave)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(g.id), \(L.resumen(g))")
            .accessibilityHint(pista)
            // La píldora se ve baja, pero el dedo tiene 44 puntos.
            Button(role: .destructive) { mover(g) } label: {
                Text("Eliminar").font(Tipo.sans(12, .semibold)).foregroundStyle(Self.rojo)
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .overlay(Capsule().strokeBorder(Self.rojo, lineWidth: 1))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Eliminar \(L.resumen(g)) de \(g.id)")
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.72)))
    }
}

/// Lo de adentro de una carpeta (sus subcarpetas o años), con el mismo mosaico. Lee el grupo de ahora: si ya se movió, lo dice.
struct CarpetaLiberarVista: View {
    @ObservedObject private var f = OrdenarFotos.shared
    let id: String
    let mover: (LiberarEspacioReglas.Grupo) -> Void
    typealias L = LiberarEspacioReglas

    var body: some View {
        let g = L.buscar(id, en: f.grupos)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let g {
                    let hijos = L.adentro(g)
                    Text(L.resumen(g)).font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                    NavigationLink { GrupoFotosVista(titulo: g.id, ids: g.ids) } label: {
                        Text("Ver todas las fotos").font(Tipo.sans(13, .medium)).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    MosaicoLiberar(celdas: hijos.isEmpty ? [g] : hijos, nombre: { $0.titulo }, mover: mover)
                } else {
                    Text("Aquí ya no queda nada sugerido.").font(Tipo.sans(14))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Tinta.tinta)
            .padding(16)
        }
        .background(FondoAtardecer())
        .navigationTitle(id)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Una foto de la muestra (solo se ve; tocar abre la carpeta).
struct MuestraFotoLiberar: View {
    let id: String
    @State private var imagen: UIImage?

    var body: some View {
        Color.black.opacity(0.06)
            .overlay { if let i = imagen { Image(uiImage: i).resizable().scaledToFill() } }
            .clipped()
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            // la misma miniatura que la cuadrícula (lado 110): se reusa
            .onAppear { MiniaturasFotos.shared.pedir(id, lado: 110) { imagen = $0 } }
    }
}

/// Las fotos de un grupo: tocar una la guarda (corazón: sale del grupo y no se elimina), otro toque la vuelve a poner. Las
/// fotos son las del grupo al abrirlo (guardar una no la hace desaparecer de aquí).
struct GrupoFotosVista: View {
    @ObservedObject private var f = OrdenarFotos.shared
    let titulo: String
    let ids: [String]
    private let columnas = [GridItem(.adaptive(minimum: 96), spacing: 4)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Toca una foto para guardarla: sale del grupo y no se elimina.").font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                HStack {
                    Button("Guardar todas") { f.guardar.formUnion(ids) }
                    Spacer()
                    Button("Marcar todas") { f.guardar.subtract(ids) }
                }.font(Tipo.sans(13, .medium))
                LazyVGrid(columns: columnas, spacing: 4) {
                    ForEach(ids, id: \.self) { id in
                        CeldaFotoOrdenar(id: id, guardada: f.guardar.contains(id)) { f.alternar(id) }
                    }
                }
            }
            .padding(16)
        }
        .background(FondoAtardecer())
        .navigationTitle(titulo)
        .navigationBarTitleDisplayMode(.inline)
    }
}


struct CeldaFotoOrdenar: View {
    let id: String
    let guardada: Bool
    let tocar: () -> Void
    @State private var imagen: UIImage?

    var body: some View {
        Button(action: tocar) {
            ZStack(alignment: .topTrailing) {
                Color.black.opacity(0.06)
                    .overlay { if let i = imagen { Image(uiImage: i).resizable().scaledToFill() } }
                    .clipped()
                    .opacity(guardada ? 0.45 : 1)
                Image(systemName: guardada ? "heart.circle.fill" : "trash.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.white, guardada ? Tinta.peach : Color.black.opacity(0.55))
                    .padding(5)
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(guardada ? "Se guarda. Toca para eliminarla." : "Se elimina. Toca para guardarla.")
        .onAppear { MiniaturasFotos.shared.pedir(id, lado: 110) { imagen = $0 } }
    }
}

// MARK: - Archivos

struct TarjetaArchivosOrdenar: View {
    @ObservedObject private var a = OrdenarArchivos.shared
    @Binding var eligiendoCarpeta: Bool
    @Binding var confirmarMover: Bool
    typealias R = OrdenarReglas

    var body: some View {
        Section {
            Button { eligiendoCarpeta = true } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Label(a.carpetaNombre == nil ? "Elegir una carpeta" : "Carpeta: \(a.carpetaNombre!)", systemImage: "folder").font(Tipo.sans(15, .medium))
                    Text("El mismo selector de Archivos de cuando subes un archivo: iCloud Drive, En mi iPhone o la que quieras.")
                        .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                }
            }.disabled(a.paso.trabajando)
            if a.carpetaNombre != nil {
                Toggle("Incluir subcarpetas", isOn: $a.incluirSubcarpetas).font(Tipo.sans(14)).disabled(a.paso.trabajando)
                estado
                if !a.plan.isEmpty { planVista }
                botones
            }
            if let t = a.aviso { Text(t).font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
        } header: {
            Text("Archivos").font(Tipo.sans(12, .medium))
        } footer: {
            Text("Cada archivo va a la carpeta de su categoría, sin año (Documentos, Fotos, Contratos, Facturas, Capturas…), con un nombre claro: AAAA-MM-DD · nombre. Lo repetido, las capturas de más de 30 días y los comprimidos de más de un año van a «Para revisar · eliminar». Nada se borra.")
                .font(Tipo.sans(11))
        }
    }

    @ViewBuilder private var estado: some View {
        switch a.paso {
        case .inicio:
            EmptyView()
        case .analizando:
            HStack { ProgressView(); Text("Analizando la carpeta…").font(Tipo.sans(13)); Spacer(); Button("Cancelar") { a.cancelar() }.font(Tipo.sans(12)) }
        case .ordenando(let h, let t):
            VStack(alignment: .leading, spacing: 6) {
                Text("Moviendo: \(h) de \(t)").font(Tipo.sans(13))
                ProgressView(value: t > 0 ? Double(h) / Double(t) : 0)
            }
        case .listo:
            Label(a.plan.isEmpty ? "Todo está en su lugar (\(a.revisados) archivos)." : "\(a.revisados) archivos · \(a.plan.count) por mover",
                  systemImage: "checkmark.circle.fill").font(Tipo.sans(14, .medium))
            if a.enNube > 0 {
                Text("\(a.enNube) están solo en iCloud y no se tocan. Bájalos en Archivos si quieres ordenarlos.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
            }
        case .ordenado:
            EmptyView()
        case .fallo(let t):
            Text(t).font(Tipo.sans(13)).foregroundStyle(.red)
        }
    }

    @ViewBuilder private var planVista: some View {
        if !a.aOrdenar.isEmpty {
            DisclosureGroup {
                ForEach(Array(a.aOrdenar.prefix(300).enumerated()), id: \.offset) { _, m in filaMovimiento(m) }
                if a.aOrdenar.count > 300 { Text("y \(a.aOrdenar.count - 300) más").font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
            } label: {
                Text("Se ordenan \(a.aOrdenar.count)").font(Tipo.sans(14, .medium))
            }
        }
        if !a.aRevisar.isEmpty {
            DisclosureGroup {
                ForEach(Array(a.aRevisar.prefix(300).enumerated()), id: \.offset) { _, m in filaMovimiento(m) }
                if a.aRevisar.count > 300 { Text("y \(a.aRevisar.count - 300) más").font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
            } label: {
                Text("Para revisar · eliminar: \(a.aRevisar.count) · \(R.texto(bytes: a.bytesRevisar))").font(Tipo.sans(14, .medium))
            }
        }
    }

    private func filaMovimiento(_ m: R.Movimiento) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text((m.desde as NSString).lastPathComponent).font(Tipo.sans(13)).lineLimit(1)
            Text("→ " + m.hasta).font(Tipo.sans(11)).foregroundStyle(Tinta.suave).lineLimit(2)
            if let mo = m.motivo { Text(mo.texto).font(Tipo.sans(11, .medium)).foregroundStyle(Tinta.peach) }
        }
    }

    @ViewBuilder private var botones: some View {
        if !a.paso.trabajando {
            Button { a.analizar() } label: {
                Label(a.plan.isEmpty && a.paso != .listo ? "Analizar la carpeta" : "Analizar otra vez", systemImage: "magnifyingglass").font(Tipo.sans(15, .medium))
            }
            if !a.plan.isEmpty {
                Button { confirmarMover = true } label: {
                    Label("Ordenar (\(a.plan.count))", systemImage: "folder.badge.gearshape").font(Tipo.sans(15, .medium))
                }
            }
            if !a.hechos.isEmpty {
                Button { a.deshacer() } label: {
                    Label("Deshacer lo último", systemImage: "arrow.uturn.backward").font(Tipo.sans(15, .medium))
                }
            }
        }
    }
}
