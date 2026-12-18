import AVFoundation
import Speech
import SwiftUI
import UIKit

// Ordenar › Fotos con el diseño de Lo que pienso (Hub specs/2026-12-17-ordenar-por-carpetas, T1). Juan, 17-dic-2026: «usa la
// segunda foto de referencia para que usemos ese mismo diseño en la página de las fotos… el objetivo no es eliminar
// fotografías; eso va a ser una consecuencia del orden». Cielo de noche con burbujas que flotan (el fondo del inicio), título
// serif, tarjetas claras con su punto y su chip (Propuesta · Tuya), botones de vidrio y la Alma oficial (RocaAlma tal cual,
// abajo a la derecha), nunca un dibujo propio. Los 4 siguen ordenando arriba (EscenaOrdenarVista).
// Los cambios entran solo por CategoriasGuardadas.cambiar; la voz se escucha en el teléfono y se entiende con OrdenVozReglas.

/// El cielo de noche de Lo que pienso con sus burbujas que flotan despacio (sin reloj propio: una animación de SwiftUI que se
/// repite). Con «Reducir movimiento», quietas.
struct FondoNocheOrdenar: View {
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var flota = false

    private struct Burbuja {
        var x: CGFloat, y: CGFloat, r: CGFloat, color: UInt32, dx: CGFloat, dy: CGFloat, dura: Double
    }

    private static let burbujas: [Burbuja] = [
        Burbuja(x: 0.18, y: 0.16, r: 150, color: 0x3B3A6E, dx: 18, dy: 12, dura: 13),
        Burbuja(x: 0.86, y: 0.30, r: 120, color: 0x4A3D6B, dx: -14, dy: 16, dura: 17),
        Burbuja(x: 0.30, y: 0.62, r: 170, color: 0x5A4560, dx: 16, dy: -10, dura: 19),
        Burbuja(x: 0.78, y: 0.86, r: 190, color: 0x7A5560, dx: -12, dy: -14, dura: 15),
        Burbuja(x: 0.12, y: 0.92, r: 120, color: 0x6B5A78, dx: 10, dy: -8, dura: 21),
    ]

    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Color(hex: 0x1E1C2A), Color(hex: 0x1B1D3B), Color(hex: 0x23223F), Color(hex: 0x2E2740)],
                               startPoint: .top, endPoint: .bottom)
                ForEach(0 ..< Self.burbujas.count, id: \.self) { i in
                    let b = Self.burbujas[i]
                    // una mancha de color difuminada (no una esfera: la única roca es la oficial)
                    Circle()
                        .fill(Color(hex: b.color, opacity: 0.55))
                        .frame(width: b.r * 1.3, height: b.r * 1.3)
                        .blur(radius: b.r * 0.35)
                        .position(x: g.size.width * b.x + (flota ? b.dx : -b.dx), y: g.size.height * b.y + (flota ? b.dy : -b.dy))
                        .animation(quieto ? nil : .easeInOut(duration: b.dura).repeatForever(autoreverses: true), value: flota)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { if !quieto { flota = true } }
    }
}

/// Lo que el usuario le dice a Alma en Ordenar (glosario: Órdenes de voz de Ordenar). Escucha en el teléfono (dictado sin
/// internet cuando se puede), entiende con OrdenVozReglas, aplica por la única puerta (CategoriasGuardadas.cambiar) y dice
/// qué hizo. Nunca borra. Si Alma preguntó los nombres de las partes, la frase siguiente los trae (`pendiente`).
@MainActor
final class OrdenVozEscucha: ObservableObject {
    static let shared = OrdenVozEscucha()
    enum Estado { case quieta, escuchando, diciendo }
    @Published private(set) var estado = Estado.quieta
    /// Lo que va oyendo mientras habla el usuario.
    @Published private(set) var oido = ""
    /// Lo último que Alma dijo (se ve junto a las tarjetas).
    @Published private(set) var respuesta = ""
    private(set) var pendiente: OrdenVozReglas.Pendiente?

    private let reconocedor = SFSpeechRecognizer(locale: Locale(identifier: "es-MX"))
    private let motor = AVAudioEngine()
    private var pedido: SFSpeechAudioBufferRecognitionRequest?
    private var tarea: SFSpeechRecognitionTask?
    private var reloj: Timer?
    private var desde = Date(), ultimoCambio = Date()
    private let sintetizador = AVSpeechSynthesizer()
    private var reproductor: AVAudioPlayer?
    /// Al cambiar algo por voz (para mover la roca o avisar).
    var alCambiar: (() -> Void)?

    /// Un toque a la roca o «Dímelo con tu voz»: empieza a escuchar (o, si ya escucha, termina).
    func alternar() {
        if estado == .escuchando { terminar(oido) } else { empezar() }
    }

    func empezar() {
        guard estado != .escuchando, VozNativa.shared.estado != .hablando, VozNativa.shared.estado != .conectando else { return }
        reproductor?.stop()
        sintetizador.stopSpeaking(at: .immediate)
        SFSpeechRecognizer.requestAuthorization { st in
            AVAudioSession.sharedInstance().requestRecordPermission { mic in
                Task { @MainActor in
                    guard st == .authorized, mic, self.reconocedor?.isAvailable == true else {
                        self.decir("Para dictarme, activa el micrófono y el reconocimiento de voz para Alma en Ajustes.")
                        return
                    }
                    self.escuchar()
                }
            }
        }
    }

    private func escuchar(otraVez: Bool = false) {
        VozNativa.sesionEscucha()   // se mezcla: las otras apps siguen sonando
        let p = SFSpeechAudioBufferRecognitionRequest()
        p.shouldReportPartialResults = true
        if reconocedor?.supportsOnDeviceRecognition == true { p.requiresOnDeviceRecognition = true }   // la voz no sale del teléfono
        pedido = p
        let entrada = motor.inputNode, formato = entrada.outputFormat(forBus: 0)
        guard formato.sampleRate > 0 else { terminar(nil); return }
        guard TapSeguro.instalar(en: entrada, buffer: 1024, formato: formato, bloque: { [weak p] b, _ in p?.append(b) }) else {
            if otraVez { terminar(nil) } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + TapSeguro.espera) { [weak self] in
                    Task { @MainActor in self?.escuchar(otraVez: true) }
                }
            }
            return
        }
        motor.prepare()
        do { try motor.start() } catch { terminar(nil); return }
        tarea = reconocedor?.recognitionTask(with: p) { [weak self] r, _ in
            guard let r else { return }
            let t = r.bestTranscription.formattedString
            Task { @MainActor in
                guard let self, self.estado == .escuchando else { return }
                if t != self.oido { self.oido = t; self.ultimoCambio = Date() }
            }
        }
        oido = ""
        respuesta = ""
        estado = .escuchando
        desde = Date(); ultimoCambio = Date()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        reloj?.invalidate()
        reloj = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.revisar() }
        }
    }

    /// ¿Ya terminó de hablar (1,6 s sin cambios)? ¿Lleva 8 s sin decir nada?
    private func revisar() {
        guard estado == .escuchando else { return }
        let ahora = Date()
        if !oido.isEmpty {
            if ahora.timeIntervalSince(ultimoCambio) > 1.6 { terminar(oido) }
        } else if ahora.timeIntervalSince(desde) > 8 {
            terminar(nil)
        }
    }

    private func detener() {
        reloj?.invalidate(); reloj = nil
        if motor.isRunning { motor.stop() }
        motor.inputNode.removeTap(onBus: 0)
        pedido?.endAudio(); tarea?.cancel(); pedido = nil; tarea = nil
    }

    private func terminar(_ dicho: String?) {
        detener()
        estado = .quieta
        guard let dicho, !dicho.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            oido = ""
            VozNativa.soltarAudio()
            return
        }
        atender(dicho)
    }

    /// Entiende la frase y la hace (o pregunta); siempre dice qué pasó.
    func atender(_ dicho: String) {
        let g = CategoriasGuardadas.shared
        switch OrdenVozReglas.entender(dicho, g.estado, pendiente: pendiente) {
        case .cambio(let c):
            pendiente = nil
            if let no = g.cambiar(c) { decir(no) } else {
                // tras dividir en N, Alma pregunta si quiere cambiar algún nombre y escucha la respuesta (Juan, 18-dic-2026)
                pendiente = OrdenVozReglas.despues(c)
                alCambiar?()
                decir(g.aviso ?? "Listo.")
            }
        case .deshacer:
            pendiente = nil
            if g.historial.isEmpty { decir("No hay nada que deshacer.") } else { g.deshacer(); decir("Deshecho: quedó como antes.") }
        case .pregunta(let t, let p):
            pendiente = p
            decir(t)
        case .nada(let t):
            if pendiente?.renombrar == true { pendiente = nil }
            decir(t)
        }
    }

    /// Alma lo dice con su voz del teléfono (la de mujer si no está la neural) y se ve escrito junto a las tarjetas.
    func decir(_ t: String) {
        respuesta = t
        oido = ""
        estado = .diciendo
        VocesLocales.shared.decirEntera(t, .alma, espera: 2.5) { [weak self] w in
            Task { @MainActor in
                guard let self, self.respuesta == t else { return }
                VozNativa.sesionEscucha()
                if let w, let pl = try? AVAudioPlayer(data: w) {
                    self.reproductor = pl; pl.volume = 1; pl.play()
                    self.callar(t, en: pl.duration + 0.6)
                } else {
                    let u = AVSpeechUtterance(string: t)
                    u.voice = VozIphone.elegida
                    self.sintetizador.speak(u)
                    self.callar(t, en: max(2.5, Double(t.count) / 13))
                }
            }
        }
    }

    private func callar(_ t: String, en s: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in
            Task { @MainActor in
                guard let self, self.estado == .diciendo, self.respuesta == t else { return }
                self.estado = .quieta
                if self.pendiente == nil { VozNativa.soltarAudio() } else { self.empezar() }   // preguntó: escucha la respuesta
            }
        }
    }

    /// Al cerrar Ordenar: deja de escuchar y de hablar.
    func soltar() {
        if estado == .escuchando { detener() }
        reproductor?.stop()
        sintetizador.stopSpeaking(at: .immediate)
        estado = .quieta; oido = ""; pendiente = nil
        VozNativa.soltarAudio()
    }
}

/// La pestaña de Fotos: Los 4 ordenan arriba; al terminar, las categorías que Alma propone como tarjetas de Lo que pienso,
/// que el usuario guía con la voz o con un toque; «Liberar espacio» queda al final, secundario.
struct FotosOrdenVista: View {
    @ObservedObject private var f = OrdenarFotos.shared
    @ObservedObject private var g = CategoriasGuardadas.shared
    @ObservedObject private var voz = OrdenVozEscucha.shared
    let revisar: () -> Void
    /// Dónde está la roca oficial en la pantalla (para que Los 4 reciban las órdenes de ahí).
    var rocaEn: CGPoint?
    @State private var renombrando: CategoriasReglas.Categoria?
    @State private var dividiendo: CategoriasReglas.Categoria?
    @State private var nombreEscrito = ""
    @State private var noSePudo: String?
    /// Tras dividir en N con un toque: «Así quedó: … ¿Quieres cambiar algún nombre?».
    @State private var asiQuedo: String?
    /// Recorrer tus categorías como carpetas, en árbol, sin fotos (Juan, 18-dic-2026).
    @State private var carpetas = false
    /// Tocar una tarjeta o una carpeta entra (CarpetaAdentroVista; Juan, 18-dic-2026: «no se pueden meter a las carpetas»).
    @State private var entrar: String?
    /// Las dos preguntas de los álbumes en Fotos: antes de crear y antes de quitarlos.
    @State private var confirmarCrear = false
    @State private var confirmarQuitar = false
    @State private var cerradas: Set<String> = []
    typealias C = CategoriasReglas
    typealias Rio = OrdenarRioReglas

    static let claro = Color(hex: 0xFFFDFB)
    static let tinta = Color(hex: 0x3E3F3F)
    static let gris = Color(hex: 0x6F6867)

    private var pantalla: Rio.Pantalla {
        Rio.pantalla(trabajando: f.paso.trabajando, ordenado: f.paso == .ordenado || (f.paso == .listo && f.analizado), eliminadas: f.eliminadas)
    }

    /// Las tarjetas se ven cuando Los 4 no están trabajando y ya hay algo agrupado.
    private var conTarjetas: Bool { pantalla != .ordenando && !g.estado.piezas.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            Text("ALMA PROPONE · TÚ GUÍAS CON TU VOZ")
                .font(Tipo.sans(10, .semibold)).tracking(1.6).foregroundStyle(Self.claro.opacity(0.8))
                .padding(.top, 4).padding(.bottom, 2)
            if conTarjetas {
                EscenaOrdenarVista(revisar: revisar, nocturna: true, rocaEn: rocaEn, compacta: true)
                ScrollView { lista.padding(.horizontal, 16).padding(.top, 6) }
                    .scrollIndicators(.hidden)
            } else {
                EscenaOrdenarVista(revisar: revisar, nocturna: true, rocaEn: rocaEn)
            }
        }
        .foregroundStyle(Self.claro)
        .navigationDestination(item: $entrar) { CarpetaAdentroVista(id: $0) }
        // Antes de crear (Juan, 18-dic-2026): cuántos álbumes, carpetas y fotos; nada se mueve ni se borra.
        .confirmationDialog("¿\(C.textoCrear(g.estado))?", isPresented: $confirmarCrear, titleVisibility: .visible) {
            Button("Crear álbumes") { f.crearAlbumes() }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Alma los arma en Fotos › Álbumes › «\(OrdenarReglas.carpetaCategorias)», una carpeta por categoría. Ninguna foto se mueve ni se borra: un álbum solo las junta. Los puedes quitar cuando quieras.")
        }
        // Deshacer: solo lo que Alma armó en Fotos; iOS pregunta otra vez.
        .confirmationDialog("¿Quitar los álbumes de Alma?", isPresented: $confirmarQuitar, titleVisibility: .visible) {
            Button("Quitar los álbumes", role: .destructive) { f.quitarAlbumesDeAlma() }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Se quitan solo las carpetas y álbumes que Alma armó en Fotos. Tus fotos no se tocan: siguen en tu fototeca. iOS te va a preguntar otra vez.")
        }
        .alert("Renombrar", isPresented: Binding(get: { renombrando != nil }, set: { if !$0 { renombrando = nil } })) {
            TextField("Nombre", text: $nombreEscrito)
            Button("Guardar") { if let c = renombrando { probar(.renombrar(categoria: c.id, nombre: nombreEscrito)) } }
            Button("Cancelar", role: .cancel) {}
        }
        .alert("Dividir en…", isPresented: Binding(get: { dividiendo != nil }, set: { if !$0 { dividiendo = nil } })) {
            TextField("Grow, Epi, Casa", text: $nombreEscrito)
            Button("Dividir así") {
                if let c = dividiendo {
                    let ns = OrdenVozReglas.nombres(OrdenVozReglas.palabras(nombreEscrito), esperadas: nil)
                    probar(.dividirEn(categoria: c.id, nombres: ns))
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Escribe los nombres separados por comas: Alma usa exactamente esos. Las fotos se quedan arriba hasta que las muevas.")
        }
        .alert("Así quedó", isPresented: Binding(get: { asiQuedo != nil }, set: { if !$0 { asiQuedo = nil } })) {
            Button("Cambiar un nombre") { withAnimation(.easeInOut(duration: 0.3)) { carpetas = true } }
            Button("Así está bien", role: .cancel) {}
        } message: {
            Text(asiQuedo ?? "")
        }
        .alert("No se pudo", isPresented: Binding(get: { noSePudo != nil }, set: { if !$0 { noSePudo = nil } })) {
            Button("Bien", role: .cancel) {}
        } message: {
            Text(noSePudo ?? "")
        }
    }

    private func probar(_ c: C.Cambio) {
        if let e = g.cambiar(c) { noSePudo = e; return }
        if OrdenVozReglas.despues(c) != nil { asiQuedo = g.aviso }
    }

    // MARK: Las tarjetas

    private var lista: some View {
        let ts = C.tarjetas(g.estado)
        let todas = C.visibles(g.estado)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("TUS CATEGORÍAS").font(Tipo.sans(10, .semibold)).tracking(1.6).foregroundStyle(Self.claro.opacity(0.86))
                Spacer()
                Button(carpetas ? "Ver tarjetas" : "Recorrer carpetas") { withAnimation(.easeInOut(duration: 0.3)) { carpetas.toggle() } }
                    .font(Tipo.sans(12, .semibold)).foregroundStyle(Self.claro)
                    .padding(.trailing, 8)
                if !g.historial.isEmpty {
                    Button("Deshacer") { g.deshacer() }.font(Tipo.sans(12, .semibold)).foregroundStyle(Self.claro)
                }
            }
            .padding(.horizontal, 6)
            enFotos
            if let t = lineaVoz {
                Text(t).font(Tipo.sans(13.5, .medium)).foregroundStyle(Self.claro).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.16)))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
                    .transition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            if carpetas {
                arbolVista(todas: todas).transition(.opacity)
            } else {
                ForEach(ts) { t in
                    Button { entrar = t.id } label: { TarjetaOrden(t: t) }
                        .buttonStyle(.plain)
                        .contextMenu { acciones(t.categoria, todas: todas) }
                        .accessibilityHint("Toca para entrar y ver sus fotos. Mantén para renombrar, dividir, mover o juntar. También puedes decírselo a Alma.")
                }
            }
            HStack(spacing: 10) {
                BotonRio(noche: true, titulo: voz.estado == .escuchando ? "Te escucho…" : "Dímelo con tu voz") { voz.alternar() }
                BotonRio(noche: true, titulo: "Ordenar otra vez") { f.ordenarTodo() }
            }
            .padding(.top, 4)
            liberar.padding(.top, 10)
            Color.clear.frame(height: 120)   // la roca vive abajo a la derecha: nada queda tapado
        }
    }

    /// Lo que se ve de la voz: lo que oye, lo que Alma contestó o el aviso del último cambio a mano.
    private var lineaVoz: String? {
        switch voz.estado {
        case .escuchando: return voz.oido.isEmpty ? "Te escucho… dime, por ejemplo, «a Comida llámala Restaurantes»." : voz.oido
        case .diciendo: return voz.respuesta
        case .quieta: return g.aviso ?? (voz.respuesta.isEmpty ? nil : voz.respuesta)
        }
    }

    /// Recorrer tus categorías: carpetas en árbol, sin fotos (solo nombres, cuántas y de cuándo). Cada carpeta abre lo mismo
    /// que su tarjeta; la flecha abre o cierra sus subcategorías.
    @ViewBuilder private func arbolVista(todas: [C.Categoria]) -> some View {
        let ramas = C.arbol(g.estado)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(ramas.filter { r in !C.ancestros(r.id, g.estado).contains { cerradas.contains($0) } }) { r in
                HStack(spacing: 6) {
                    if r.subcategorias > 0 {
                        Button {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                if cerradas.contains(r.id) { cerradas.remove(r.id) } else { cerradas.insert(r.id) }
                            }
                        } label: {
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                                .rotationEffect(.degrees(cerradas.contains(r.id) ? 0 : 90))
                                .frame(width: 28, height: 44)
                        }
                        .foregroundStyle(Self.claro)
                        .accessibilityLabel(cerradas.contains(r.id) ? "Abrir \(r.categoria.nombre)" : "Cerrar \(r.categoria.nombre)")
                    } else {
                        Color.clear.frame(width: 28, height: 44)
                    }
                    Button { entrar = r.id } label: { CarpetaOrden(r: r, color: TarjetaOrden.color(C.raiz(r.id, g.estado))) }
                        .buttonStyle(.plain)
                        .contextMenu { acciones(r.categoria, todas: todas) }
                        .accessibilityHint("Toca para entrar. Mantén para renombrar, dividir, mover o juntar.")
                }
                .padding(.leading, CGFloat(r.nivel) * 18)
            }
        }
    }

    /// Renombrar · Dividir (por años, por meses, que Alma la divida o con tus nombres) · No dividir · Mover a… · Juntar con…
    /// (lo mismo que se puede decir).
    @ViewBuilder private func acciones(_ c: C.Categoria, todas: [C.Categoria]) -> some View {
        Button { nombreEscrito = c.nombre; renombrando = c } label: { Label("Renombrar", systemImage: "pencil") }
        let porTiempo = c.reparto == .anios || c.reparto == .meses
        if c.reparto == nil || porTiempo {
            Menu {
                if c.reparto != .anios {
                    Button { probar(.dividirPorAnios(categoria: c.id)) } label: { Label("Por años", systemImage: "calendar") }
                }
                if c.reparto != .meses {
                    Button { probar(.dividirPorMeses(categoria: c.id)) } label: { Label("Por meses", systemImage: "calendar.day.timeline.left") }
                }
                Menu {
                    Button("Alma elige cuántas") { probar(.dividirSola(categoria: c.id, partes: 0)) }
                    ForEach(2 ..< 7, id: \.self) { n in
                        Button("En \(n)") { probar(.dividirSola(categoria: c.id, partes: n)) }
                    }
                } label: { Label("Que Alma la divida", systemImage: "sparkles") }
                Button { nombreEscrito = ""; dividiendo = c } label: { Label("Con tus nombres…", systemImage: "square.split.2x2") }
            } label: { Label("Dividir", systemImage: "square.split.2x2") }
            if porTiempo {
                Button { probar(.sinDividir(categoria: c.id)) } label: { Label("No dividir", systemImage: "rectangle.compress.vertical") }
            }
        }
        Menu {
            if c.padre != nil {
                Button("Al primer nivel") { probar(.moverA(categoria: c.id, dentroDe: nil)) }
            }
            ForEach(C.destinosMover(c.id, g.estado)) { otra in
                Button(C.nombreCompleto(otra, g.estado)) { probar(.moverA(categoria: c.id, dentroDe: otra.id)) }
            }
        } label: { Label("Mover a…", systemImage: "folder") }
        Menu {
            ForEach(todas.filter { $0.id != c.id && !C.ancestros($0.id, g.estado).contains(c.id) }) { otra in
                Button(C.nombreCompleto(otra, g.estado)) { probar(.juntar(c.id, en: otra.id)) }
            }
        } label: { Label("Juntar con…", systemImage: "arrow.triangle.merge") }
    }

    // MARK: Los álbumes en tu app Fotos (Juan, 18-dic-2026: «no estamos creando nuevas carpetas ni nuevos álbumes»)

    /// Antes: cuántos álbumes se van a crear y el botón «Crear álbumes» (con su pregunta). Después: dónde están, Abrir Fotos,
    /// Poner al día y Quitar los álbumes de Alma (deshacer, con su pregunta y la de iOS).
    private var enFotos: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("EN TU APP FOTOS").font(Tipo.sans(10, .semibold)).tracking(1.6).foregroundStyle(Self.claro.opacity(0.7))
            Text(f.hayAlbumes ? "Tus álbumes están en Fotos" : C.textoCrear(g.estado)).font(Tipo.sans(15, .semibold))
            Text(f.hayAlbumes
                 ? "Fotos › Álbumes › «\(OrdenarReglas.carpetaCategorias)». Lo que cambies aquí se pasa solo a tus álbumes."
                 : "En Fotos › Álbumes, una carpeta por categoría y adentro un álbum por año. Tus fotos no se mueven ni se borran.")
                .font(Tipo.sans(12.5)).foregroundStyle(Self.claro.opacity(0.78)).fixedSize(horizontal: false, vertical: true)
            if case .fallo(let t) = f.paso {
                Text(t).font(Tipo.sans(12.5, .medium)).foregroundStyle(Color(hex: 0xF2B08F)).fixedSize(horizontal: false, vertical: true)
            }
            if let a = f.aviso {
                Text(a).font(Tipo.sans(12.5, .medium)).foregroundStyle(Self.claro).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                if f.hayAlbumes {
                    botonVidrio("Abrir Fotos", fuerte: true) { if let u = URL(string: "photos-redirect://") { UIApplication.shared.open(u) } }
                    botonVidrio("Poner al día") { f.crearAlbumes() }
                } else {
                    botonVidrio("Crear álbumes", fuerte: true) { confirmarCrear = true }
                }
            }
            .padding(.top, 2)
            if f.hayAlbumes {
                Button("Quitar los álbumes de Alma") { confirmarQuitar = true }
                    .font(Tipo.sans(12, .medium)).foregroundStyle(Self.claro.opacity(0.8)).padding(.top, 2)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5))
    }

    private func botonVidrio(_ t: String, fuerte: Bool = false, _ accion: @escaping () -> Void) -> some View {
        Button(t, action: accion).font(Tipo.sans(13, .semibold))
            .foregroundStyle(fuerte ? Self.tinta : Self.claro)
            .padding(.horizontal, 16).frame(height: 40)
            .background(Capsule().fill(fuerte ? Self.claro : Color.white.opacity(0.2)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.5))
            .disabled(f.paso.trabajando)
    }

    // MARK: Liberar espacio (al final, secundario: nada se borra sin tu sí y el de iOS)

    /// Solo lo que sobra; el recordatorio de vaciar Eliminado ya lo muestra la escena (EscenaOrdenarVista.vaciar).
    @ViewBuilder private var liberar: some View {
        if pantalla != .vaciar && !f.aEliminar.isEmpty {
            tarjetaSecundaria(arriba: "LIBERAR ESPACIO · CUANDO QUIERAS", titulo: Rio.libera(bytes: f.liberable),
                              texto: Rio.detalleSobra(f.sugerencias, sin: f.guardar), boton: "Ver grupos para liberar", accion: revisar)
        }
    }

    private func tarjetaSecundaria(arriba: String, titulo: String, texto: String, boton: String, accion: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(arriba).font(Tipo.sans(10, .semibold)).tracking(1.6).foregroundStyle(Self.claro.opacity(0.7))
            Text(titulo).font(Tipo.sans(15, .semibold)).foregroundStyle(Self.claro)
            Text(texto).font(Tipo.sans(12.5)).foregroundStyle(Self.claro.opacity(0.78)).fixedSize(horizontal: false, vertical: true)
            Button(boton, action: accion).font(Tipo.sans(13, .semibold)).foregroundStyle(Self.claro)
                .padding(.horizontal, 16).frame(height: 40)
                .background(Capsule().fill(Color.white.opacity(0.2)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.5))
                .padding(.top, 2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
    }
}

/// Una tarjeta de Lo que pienso: el punto de su color a la izquierda, el nombre, cuántas fotos y de cuándo, sus subcategorías
/// y el chip Propuesta · Tuya a la derecha.
struct TarjetaOrden: View {
    let t: CategoriasReglas.Tarjeta
    typealias C = CategoriasReglas

    private static let colores: [UInt32] = [0xE9826A, 0x9DB0D6, 0xF2C46B, 0x7DA383, 0xB79AD1, 0xF2B08F, 0x9AA3B5, 0xE3A47F]

    /// Siempre el mismo color para la misma categoría (por su id, que no cambia al renombrar).
    static func color(_ id: String) -> Color {
        let n = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFF_FFFF }
        return Color(hex: colores[n % colores.count])
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Circle().fill(Self.color(t.id)).frame(width: 14, height: 14)
                .padding(3).background(Circle().fill(Color.white.opacity(0.8)))
            VStack(alignment: .leading, spacing: 3) {
                Text(t.categoria.nombre).font(Tipo.sans(14.5, .semibold)).foregroundStyle(FotosOrdenVista.tinta)
                    .lineLimit(2).multilineTextAlignment(.leading)
                Text(([C.textoTarjeta(t)] + [C.textoArriba(t)].compactMap { $0 }).joined(separator: " · "))
                    .font(Tipo.sans(12, .medium)).foregroundStyle(FotosOrdenVista.gris).lineLimit(2)
                if !t.hijas.isEmpty {
                    Text(t.hijas.prefix(6).map { "\($0.categoria.nombre) · \(C.miles($0.total))" }.joined(separator: "   ")
                         + (t.hijas.count > 6 ? "   +\(t.hijas.count - 6)" : ""))
                        .font(Tipo.sans(11.5, .semibold)).foregroundStyle(Color(hex: 0x9A4A22)).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            Text(C.chip(t).uppercased()).font(Tipo.sans(9.5, .semibold)).tracking(1.1)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(t.tuya ? Color(hex: 0xF7E3D4) : Color(hex: 0xEFEAE4)))
                .foregroundStyle(t.tuya ? Color(hex: 0x9A4A22) : Color(hex: 0x55524F))
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: 0xFAF8F6, opacity: 0.86)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.7), lineWidth: 0.5))
        .shadow(color: Color(hex: 0x321E1E, opacity: 0.35), radius: 14, y: 10)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Una carpeta del árbol de Recorrer tus categorías: el ícono de carpeta con el color de su categoría de arriba, el nombre,
/// cuántas fotos y de cuándo (nunca las fotos) y el chip Propuesta · Tuya.
struct CarpetaOrden: View {
    let r: CategoriasReglas.Rama
    let color: Color
    typealias C = CategoriasReglas

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: r.subcategorias > 0 ? "folder.fill" : "folder").font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(r.categoria.nombre).font(Tipo.sans(14, .semibold)).foregroundStyle(FotosOrdenVista.tinta)
                    .lineLimit(2).multilineTextAlignment(.leading)
                Text(C.textoRama(r)).font(Tipo.sans(11.5, .medium)).foregroundStyle(FotosOrdenVista.gris).lineLimit(1)
            }
            Spacer(minLength: 6)
            Text((r.tuya ? "Tuya" : "Propuesta").uppercased()).font(Tipo.sans(9, .semibold)).tracking(1)
                .padding(.horizontal, 7).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(r.tuya ? Color(hex: 0xF7E3D4) : Color(hex: 0xEFEAE4)))
                .foregroundStyle(r.tuya ? Color(hex: 0x9A4A22) : Color(hex: 0x55524F))
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xFAF8F6, opacity: r.nivel == 0 ? 0.88 : 0.74)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.6), lineWidth: 0.5))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// La Alma oficial (RocaAlma, la misma cara de toda la app: Hub #1846 «una sola cara»; Juan, 17-dic-2026: «no podemos
/// tener pantallas con un Alma distinta»), encima de toda la hoja de Ordenar, abajo a la derecha como en Lo que pienso. Un
/// toque escucha una orden de voz; mientras escucha, se enciende como en una llamada.
struct RocaOficialOrdenar: View {
    @ObservedObject private var voz = OrdenVozEscucha.shared
    /// El centro de la roca en la pantalla (Los 4 reciben las órdenes de ahí).
    @Binding var centro: CGPoint?
    static let diametro = RocaTokens.Tam.boton

    var body: some View {
        GeometryReader { geo in
            let d = Self.diametro
            let aqui = CGPoint(x: geo.size.width - 20 - d / 2, y: geo.size.height - 12 - d / 2)
            let o = geo.frame(in: .global).origin
            Button { voz.alternar() } label: {
                RocaAlma(diametro: d, enLlamada: voz.estado != .quieta)
            }
            .buttonStyle(.plain)
            .frame(width: d, height: d)
            .position(aqui)
            .accessibilityLabel("Alma")
            .accessibilityHint(voz.estado == .escuchando ? "Te está escuchando. Toca para terminar." : "Toca y dile cómo quieres tus categorías.")
            .onAppear { centro = CGPoint(x: o.x + aqui.x, y: o.y + aqui.y) }
            .onChange(of: geo.size) { _, _ in centro = CGPoint(x: o.x + aqui.x, y: o.y + aqui.y) }
        }
    }
}

/// Adentro de una carpeta (Juan, 18-dic-2026: «nos muestra las carpetas, no se pueden meter a las carpetas, no se puede hacer
/// cambios»). Tocar una tarjeta o una carpeta de Ordenar › Fotos entra aquí: su nombre, sus subcarpetas (tocar entra otra
/// vez) y sus fotos. Tocar fotos las elige y «Mover a…» las lleva a otra carpeta (CategoriasReglas.Cambio.moverVarias, un
/// solo Deshacer). «…» renombra, divide, mueve, junta o quita la carpeta, lo mismo que se le puede decir a Alma (la roca
/// oficial sigue abajo a la derecha). Todo entra por CategoriasGuardadas.cambiar; si los álbumes ya están en Fotos, se ponen al
/// día solos. Nunca se borra una foto.
struct CarpetaAdentroVista: View {
    let id: String
    @ObservedObject private var g = CategoriasGuardadas.shared
    @ObservedObject private var voz = OrdenVozEscucha.shared
    @Environment(\.dismiss) private var volver
    @State private var elegidas: Set<String> = []
    @State private var entrar: String?
    @State private var renombrando = false
    @State private var nombreEscrito = ""
    @State private var noSePudo: String?
    /// Cuántas fotos se ven (de a poco: una carpeta puede tener miles).
    @State private var cuantas = 180
    /// Sus subcarpetas y sus fotos, calculadas solo cuando cambian las categorías (no en cada toque al elegir: una carpeta
    /// puede tener miles de fotos y el teléfono decenas de miles).
    @State private var subs: [C.Rama] = []
    @State private var ps: [C.Pieza] = []
    typealias C = CategoriasReglas
    private let claro = FotosOrdenVista.claro

    private var cat: C.Categoria? { g.estado.categorias.first { $0.id == id } }

    var body: some View {
        let e = g.estado
        VStack(spacing: 0) {
            cabeza(total: ps.count, subs: subs.count)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let t = linea {
                        Text(t).font(Tipo.sans(13, .medium)).fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.16)))
                    }
                    if !subs.isEmpty {
                        Text("CARPETAS").font(Tipo.sans(10, .semibold)).tracking(1.6).foregroundStyle(claro.opacity(0.8))
                        ForEach(subs) { r in
                            Button { entrar = r.id } label: { CarpetaOrden(r: r, color: TarjetaOrden.color(C.raiz(r.id, e))) }
                                .buttonStyle(.plain)
                                .accessibilityHint("Toca para entrar.")
                        }
                    }
                    if !ps.isEmpty {
                        Text("FOTOS · \(C.miles(ps.count)) · TOCA PARA ELEGIR").font(Tipo.sans(10, .semibold)).tracking(1.4)
                            .foregroundStyle(claro.opacity(0.8)).padding(.top, subs.isEmpty ? 0 : 6)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 78, maximum: 110), spacing: 6)], spacing: 6) {
                            ForEach(Array(ps.prefix(cuantas))) { p in celda(p) }
                        }
                        if ps.count > cuantas {
                            Button("Ver más fotos") { cuantas += 360 }.font(Tipo.sans(13, .semibold)).frame(maxWidth: .infinity).padding(.vertical, 8)
                        }
                    }
                    if subs.isEmpty && ps.isEmpty {
                        Text("Esta carpeta está vacía. Mueve fotos aquí desde otra carpeta o díselo a Alma.")
                            .font(Tipo.sans(13)).foregroundStyle(claro.opacity(0.8))
                    }
                    Color.clear.frame(height: 150)   // la barra de mover y la roca viven abajo: nada queda tapado
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(claro)
        .background { FondoNocheOrdenar() }
        .overlay(alignment: .bottomLeading) { barra }
        .overlay { RocaOficialOrdenar(centro: .constant(nil)) }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $entrar) { CarpetaAdentroVista(id: $0) }
        .onReceive(g.$estado) { e in
            // si se juntó con otra (ya no se ve), vuelve; las elegidas que ya no están aquí se sueltan
            if !ps.isEmpty || !subs.isEmpty, !C.visibles(e).contains(where: { $0.id == id }) { volver(); return }
            subs = C.arbol(e).filter { $0.categoria.padre == id }
            ps = C.piezas(de: id, e, fecha: .todo, hoy: Date()).filter { $0.clase != .archivo }
            elegidas = elegidas.intersection(Set(ps.map { $0.id }))
        }
        .alert("Renombrar", isPresented: $renombrando) {
            TextField("Nombre", text: $nombreEscrito)
            Button("Guardar") { probar(.renombrar(categoria: id, nombre: nombreEscrito)) }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Su álbum en Fotos también cambia de nombre.") }
        .alert("No se pudo", isPresented: Binding(get: { noSePudo != nil }, set: { if !$0 { noSePudo = nil } })) {
            Button("Bien", role: .cancel) {}
        } message: { Text(noSePudo ?? "") }
    }

    /// Lo que dice Alma (voz) o el aviso del último cambio.
    private var linea: String? {
        switch voz.estado {
        case .escuchando: return voz.oido.isEmpty ? "Te escucho… dime, por ejemplo, «a esta llámala Viajes»." : voz.oido
        case .diciendo: return voz.respuesta
        case .quieta: return g.aviso
        }
    }

    private func cabeza(total: Int, subs: Int) -> some View {
        HStack(spacing: 10) {
            Button { volver() } label: {
                Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold)).frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.18)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
            }
            .buttonStyle(.plain).accessibilityLabel("Volver")
            VStack(alignment: .leading, spacing: 1) {
                Text(cat?.nombre ?? "").font(Tipo.serif(24)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                Text(subtitulo(total: total, subs: subs))
                    .font(Tipo.sans(11.5, .medium)).foregroundStyle(claro.opacity(0.75)).lineLimit(1)
            }
            Spacer(minLength: 4)
            if let c = cat {
                Menu { acciones(c) } label: {
                    Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).frame(width: 40, height: 40)
                        .background(Circle().fill(Color.white.opacity(0.18)))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
                }
                .accessibilityLabel("Cambiar esta carpeta")
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
    }

    /// «Personas y familia › 2024 · 312 fotos» (la ruta solo si está dentro de otra).
    private func subtitulo(total: Int, subs: Int) -> String {
        var partes: [String] = []
        if let c = cat, c.padre != nil { partes.append(C.nombreCompleto(c, g.estado)) }
        if subs > 0 { partes.append(subs == 1 ? "1 carpeta" : "\(subs) carpetas") }
        if total > 0 || subs == 0 { partes.append(total == 1 ? "1 foto" : "\(C.miles(total)) fotos") }
        return partes.joined(separator: " · ")
    }

    private func celda(_ p: C.Pieza) -> some View {
        let si = elegidas.contains(p.id)
        return Button {
            if si { elegidas.remove(p.id) } else { elegidas.insert(p.id) }
        } label: {
            MiniaturaPieza(pieza: p, lado: 78)
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(si ? Tinta.peach : Color.clear, lineWidth: 3))
                .overlay(alignment: .topTrailing) {
                    if si {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 18)).foregroundStyle(Color.white, Tinta.peach)
                            .padding(4)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(si ? "Foto elegida" : "Foto")
        .accessibilityAddTraits(si ? .isSelected : [])
    }

    /// Con fotos elegidas: «Mover a…» (las carpetas que no se reparten solas por fecha; si la otra se divide por años, cada
    /// foto cae en su año) y «Listo». A la izquierda: la roca queda libre a la derecha.
    @ViewBuilder private var barra: some View {
        if !elegidas.isEmpty {
            HStack(spacing: 8) {
                Text("\(C.miles(elegidas.count)) elegidas").font(Tipo.sans(13, .semibold)).foregroundStyle(FotosOrdenVista.tinta)
                Menu {
                    ForEach(destinos) { otra in
                        Button(C.nombreCompleto(otra, g.estado)) { probar(.moverVarias(piezas: Array(elegidas), de: id, a: otra.id)) }
                    }
                } label: {
                    Text("Mover a…").font(Tipo.sans(13, .semibold)).foregroundStyle(claro)
                        .padding(.horizontal, 14).frame(height: 36)
                        .background(Capsule().fill(FotosOrdenVista.tinta))
                }
                Button("Listo") { elegidas = [] }.font(Tipo.sans(13, .medium)).foregroundStyle(FotosOrdenVista.tinta)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Capsule().fill(Color(hex: 0xFAF8F6, opacity: 0.95)))
            .shadow(color: Color.black.opacity(0.25), radius: 14, y: 6)
            .padding(.leading, 16).padding(.trailing, RocaOficialOrdenar.diametro + 32).padding(.bottom, 22)
        }
    }

    /// A dónde se pueden mover fotos: toda carpeta que se ve, menos esta y las de año o mes (esas las reparte la fecha).
    private var destinos: [C.Categoria] {
        C.visibles(g.estado).filter { c in c.id != id && !(c.padre.map(porFecha) ?? false) }
    }

    /// Si esa categoría reparte sus fotos solas por fecha (años o meses).
    private func porFecha(_ id: String) -> Bool {
        guard let rep = g.estado.categorias.first(where: { $0.id == id })?.reparto else { return false }
        return rep == .anios || rep == .meses
    }

    private func probar(_ c: C.Cambio) {
        if let e = g.cambiar(c) { noSePudo = e; return }
        if case .moverVarias = c { elegidas = [] }
    }

    /// Lo mismo que se le puede decir a Alma: Renombrar · Dividir · No dividir · Mover a… · Juntar con… · Quitar esta carpeta
    /// (sus fotos vuelven a la de arriba; nunca se borra una foto).
    @ViewBuilder private func acciones(_ c: C.Categoria) -> some View {
        Button { nombreEscrito = c.nombre; renombrando = true } label: { Label("Renombrar", systemImage: "pencil") }
        let porTiempo = c.reparto == .anios || c.reparto == .meses
        if c.reparto == nil || porTiempo {
            Menu {
                if c.reparto != .anios { Button("Por años") { probar(.dividirPorAnios(categoria: c.id)) } }
                if c.reparto != .meses { Button("Por meses") { probar(.dividirPorMeses(categoria: c.id)) } }
                Button("Que Alma la divida") { probar(.dividirSola(categoria: c.id, partes: 0)) }
            } label: { Label("Dividir", systemImage: "square.split.2x2") }
            if porTiempo {
                Button { probar(.sinDividir(categoria: c.id)) } label: { Label("No dividir", systemImage: "rectangle.compress.vertical") }
            }
        }
        Menu {
            if c.padre != nil { Button("Al primer nivel") { probar(.moverA(categoria: c.id, dentroDe: nil)) } }
            ForEach(C.destinosMover(c.id, g.estado)) { otra in
                Button(C.nombreCompleto(otra, g.estado)) { probar(.moverA(categoria: c.id, dentroDe: otra.id)) }
            }
        } label: { Label("Mover a…", systemImage: "folder") }
        Menu {
            ForEach(C.visibles(g.estado).filter { $0.id != c.id && !C.ancestros($0.id, g.estado).contains(c.id) }) { otra in
                Button(C.nombreCompleto(otra, g.estado)) { probar(.juntar(c.id, en: otra.id)) }
            }
        } label: { Label("Juntar con…", systemImage: "arrow.triangle.merge") }
        if let p = c.padre, !porFecha(p) {
            Button(role: .destructive) { probar(.juntar(c.id, en: p)) } label: {
                Label("Quitar esta carpeta", systemImage: "folder.badge.minus")
            }
        }
    }
}
