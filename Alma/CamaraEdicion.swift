import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// Cerrar el rollo → el video (Cámara de Alma, rebanada 1; reglas en CamaraReglas.swift, el video en CamaraVideo.swift).
/// Arriba la vista previa, que se reproduce con todo puesto (look, gancho, subtítulos, título); abajo, un paso a la vez:
/// MOOD · LOOK · GANCHO · VOZ · TÍTULO. La música queda en «Sin sonido» (la música es la rebanada 4): el video sale sin sonido
/// salvo la voz. «Guardar video» lo exporta a 1080 × 1920 y deja guardarlo en Fotos o compartirlo.
struct EdicionCamaraVista: View {
    typealias R = CamaraReglas
    let id: UUID

    enum Paso: String, CaseIterable { case mood = "MOOD", look = "LOOK", gancho = "GANCHO", voz = "VOZ", titulo = "TÍTULO" }

    @ObservedObject private var rollos = RollosCamara.shared
    @ObservedObject private var voz = VozCamara.shared
    @StateObject private var rep = ReproductorCamara()
    @State private var paso: Paso = .mood
    @State private var duracion: Double = 0
    @State private var falla: String?
    @State private var exportando = false
    @State private var listo: VideoListoCamara?
    @State private var traerAudio = false

    private var rollo: R.Rollo? { rollos.rollo(id) }

    var body: some View {
        GeometryReader { g in
            let horizontal = g.size.width > g.size.height
            Group {
                if horizontal {
                    HStack(spacing: 14) {
                        visor.frame(maxWidth: g.size.width * 0.4)
                        VStack(spacing: 10) { pasos; panel; botones }
                    }
                } else {
                    VStack(spacing: 10) { visor; pasos; panel.frame(height: min(300, g.size.height * 0.38)); botones }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 10)
        }
        .background(EstiloCamara.negro.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(rollo.map { "CERRAR " + R.nombre($0).uppercased() } ?? "").font(EstiloCamara.mono(15)).foregroundStyle(EstiloCamara.tinta)
            }
        }
        .toolbarBackground(EstiloCamara.negro, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task(id: rollo) { await rearmar() }
        .onAppear { MomentsGuardado.shared.editar(true) }
        .onDisappear {
            MomentsGuardado.shared.editar(false)
            rep.pause()
            if voz.grabando { Task { await voz.terminar() } }
        }
        .fileImporter(isPresented: $traerAudio, allowedContentTypes: [.audio]) { res in
            if case .success(let u) = res { Task { await voz.importar(u, a: id) } }
        }
        .sheet(item: $listo) { v in VideoListoVista(video: v) }
    }

    // MARK: - La vista previa

    private func rearmar() async {
        guard let r = rollo else { return }
        // Un respiro: escribir el gancho o mover las manijas no rearma el video en cada letra.
        try? await Task.sleep(nanoseconds: 350_000_000)
        if Task.isCancelled || voz.grabando { return }
        do {
            let t = rep.tiempo
            let sonaba = rep.sonando
            let (item, d) = try await CamaraVideo.vistaPrevia(r)
            if Task.isCancelled { return }
            duracion = d
            rep.poner(item, desde: 0, mudo: false)
            if t > 0, t < d { rep.irA(t) }
            if sonaba { rep.play() }
            falla = nil
        } catch {
            falla = error.localizedDescription
        }
    }

    private var visor: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 26).fill(EstiloCamara.cuerpo)
            CapaVideo(player: rep.player).clipShape(RoundedRectangle(cornerRadius: 20)).padding(8)
                .contentShape(Rectangle())
                .onTapGesture { rep.alternar() }
                .accessibilityLabel(rep.sonando ? "Pausar la vista previa" : "Ver la vista previa")
                .accessibilityAddTraits(.isButton)
            Text(rollo?.voz == nil ? "SIN SONIDO" : "SIN SONIDO + VOZ")
                .font(EstiloCamara.mono(13)).foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().fill(.black.opacity(0.55))).padding(18)
            VStack {
                if let a = falla ?? voz.aviso {
                    Text(a).font(EstiloCamara.texto(14, .semibold)).foregroundStyle(EstiloCamara.tinta).multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 10).background(Capsule().fill(.black.opacity(0.8)))
                        .onTapGesture { voz.aviso = nil }
                        .padding(.top, 56)
                }
                Spacer()
                if !rep.sonando && !voz.grabando {
                    Image(systemName: "play.fill").font(.system(size: 34)).foregroundStyle(.white.opacity(0.9))
                        .frame(width: 76, height: 76).background(Circle().fill(.black.opacity(0.45)))
                        .allowsHitTesting(false)
                }
                Spacer()
                Text(R.segundos(rep.tiempo) + " / " + R.segundos(duracion)).font(EstiloCamara.mono(12)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(.black.opacity(0.55))).padding(.bottom, 18)
                    .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity)
            if voz.grabando {
                Text("● GRABANDO TU VOZ").font(EstiloCamara.mono(13)).foregroundStyle(EstiloCamara.rojo)
                    .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().fill(.black.opacity(0.7)))
                    .frame(maxWidth: .infinity, alignment: .trailing).padding(18)
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Los pasos

    private var pasos: some View {
        HStack(spacing: 2) {
            ForEach(Paso.allCases, id: \.self) { p in
                Button { paso = p } label: {
                    Text(p.rawValue).font(EstiloCamara.texto(12, .bold)).tracking(1.2)
                        .foregroundStyle(paso == p ? EstiloCamara.tinta : EstiloCamara.gris)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Capsule().fill(paso == p ? EstiloCamara.boton : .clear))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(paso == p ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(.black))
    }

    @ViewBuilder private var panel: some View {
        if let r = rollo {
            ScrollView {
                VStack(spacing: 12) {
                    switch paso {
                    case .mood: panelMood(r)
                    case .look: panelLook(r)
                    case .gancho: PanelGancho(rollo: r)
                    case .voz: panelVoz(r)
                    case .titulo: PanelTitulo(rollo: r)
                    }
                }
                .padding(.top, 6)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func nota(_ t: String) -> some View {
        Text(t).font(EstiloCamara.texto(13)).foregroundStyle(EstiloCamara.gris).multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }

    private func panelMood(_ r: R.Rollo) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                ForEach(R.Mood.allCases, id: \.self) { m in
                    BotonCamara(titulo: m.nombre, detalle: m.detalle, elegido: r.mood == m) {
                        rollos.guardar(R.aplicarMood(r, m))
                    }
                }
            }
            nota("Un mood pone el look y lo largo de los cortes de un toque. Después afinas lo que quieras.")
        }
    }

    private func panelLook(_ r: R.Rollo) -> some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(R.Look.allCases, id: \.self) { l in
                    BotonCamara(titulo: l.nombre, elegido: r.look == l) { rollos.cambiar(id) { $0.look = l } }
                }
            }
            nota(r.look == .cine ? "Color de cine que se adapta solo a la luz de cada toma."
                : r.look == .editorial ? "Luz de tarde, sombras café y grano fino." : "De película clásica, con grano suave.")
            RetoqueCamara(retoque: r.retoque ?? R.Retoque()) { q in rollos.cambiar(id) { $0.retoque = q.nada ? nil : q } }
                .id(r.id)
        }
    }

    private func panelVoz(_ r: R.Rollo) -> some View {
        VStack(spacing: 12) {
            if voz.grabando {
                BotonPrincipalCamara(titulo: "Listo", icono: "stop.fill") { rep.pause(); Task { await voz.terminar() } }
                nota("Habla mientras corre el video. Se detiene sola al final.")
            } else {
                HStack(spacing: 10) {
                    BotonCamara(titulo: r.voz == nil ? "Grabar mi voz" : "Grabar otra vez", detalle: "mientras corre el video") { grabar(r) }
                    BotonCamara(titulo: "Traer un audio", detalle: "desde Archivos") { traerAudio = true }
                }
                if voz.transcribiendo {
                    HStack(spacing: 8) { ProgressView(); Text("Escribiendo los subtítulos en tu teléfono…").font(EstiloCamara.texto(13)) }
                        .foregroundStyle(EstiloCamara.gris)
                }
                if let v = r.voz {
                    SubtitulosCamara(rollo: r, voz: v)
                    Button("Quitar la voz", role: .destructive) { RollosCamara.shared.quitarVoz(id) }
                        .font(EstiloCamara.texto(14, .semibold)).padding(.top, 4)
                } else {
                    nota("Tu voz se graba y se transcribe aquí, en tu teléfono. Nada se sube.")
                }
            }
        }
    }

    private func grabar(_ r: R.Rollo) {
        Task {
            guard await voz.empezar(r) else { return }
            rep.mudo = true
            rep.irA(0)
            rep.alTerminar = { Task { @MainActor in await VozCamara.shared.terminar() } }
            rep.play()
        }
    }

    // MARK: - Guardar

    private var ganchoMal: Bool {
        guard let r = rollo else { return false }
        return R.validarGancho(R.textoGancho(r.gancho)) != nil
    }

    private var botones: some View {
        VStack(spacing: 6) {
            if ganchoMal { Text("Arregla el gancho para guardar el video.").font(EstiloCamara.texto(12)).foregroundStyle(EstiloCamara.rojo) }
            BotonPrincipalCamara(titulo: exportando ? "Armando el video…" : "Guardar video", icono: exportando ? nil : "square.and.arrow.down",
                                 activo: !exportando && !voz.grabando && !ganchoMal && duracion > 0) { exportar() }
        }
    }

    private func exportar() {
        guard let r = rollo else { return }
        rep.pause()
        exportando = true
        Task {
            defer { exportando = false }
            do { let u = try await CamaraVideo.exportar(r); listo = VideoListoCamara(url: u, nombre: R.nombre(r)) }
            catch { falla = error.localizedDescription }
        }
    }
}

// MARK: - El gancho

struct PanelGancho: View {
    typealias R = CamaraReglas
    let rollo: R.Rollo
    @ObservedObject private var rollos = RollosCamara.shared

    var body: some View {
        let texto = R.textoGancho(rollo.gancho)
        let problema = R.validarGancho(texto)
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach(R.FormaGancho.allCases, id: \.self) { f in
                    BotonCamara(titulo: f.nombre, detalle: f.detalle, elegido: rollo.gancho.forma == f) {
                        rollos.cambiar(rollo.id) { r in
                            // Si el texto era la sugerencia de la forma anterior, pasa a la de la nueva.
                            if r.gancho.texto == nil || r.gancho.texto == r.gancho.forma.sugerencia { r.gancho.texto = nil }
                            r.gancho.forma = f
                        }
                    }
                }
            }
            TextField("Sin gancho", text: Binding(get: { texto }, set: { t in rollos.cambiar(rollo.id) { $0.gancho.texto = t } }), axis: .vertical)
                .lineLimit(1 ... 3)
                .font(EstiloCamara.texto(17, .semibold))
                .foregroundStyle(EstiloCamara.tinta)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(EstiloCamara.boton))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(problema == nil ? EstiloCamara.raya : EstiloCamara.rojo))
            HStack {
                Text("\(R.palabras(texto).count) / \(R.ganchoMaxPalabras) PALABRAS · DE 0 A 6 S").font(EstiloCamara.mono(11))
                    .foregroundStyle(problema == nil ? EstiloCamara.gris : EstiloCamara.rojo)
                Spacer()
                if !texto.isEmpty {
                    Button("Sin gancho") { rollos.cambiar(rollo.id) { $0.gancho.texto = "" } }.font(EstiloCamara.texto(13, .semibold))
                } else {
                    Button("Usar la sugerencia") { rollos.cambiar(rollo.id) { $0.gancho.texto = nil } }.font(EstiloCamara.texto(13, .semibold))
                }
            }
            if let p = problema { Text(p.texto).font(EstiloCamara.texto(13, .semibold)).foregroundStyle(EstiloCamara.rojo) }
            else { Text("Pon a quien mira dentro de la escena. Sin opciones A, B o C ni «comenta».").font(EstiloCamara.texto(13)).foregroundStyle(EstiloCamara.gris).multilineTextAlignment(.center) }
        }
    }
}

// MARK: - Subtítulos

/// Las líneas de subtítulos de la voz, cada una corregible a mano. Sin palabras (no se pudo transcribir), un cuadro para
/// escribir lo que dice la voz: se reparte en su tiempo.
struct SubtitulosCamara: View {
    typealias R = CamaraReglas
    let rollo: R.Rollo
    let voz: R.Voz
    @State private var escrito = ""

    var body: some View {
        let ls = R.lineas(voz.palabras)
        VStack(alignment: .leading, spacing: 8) {
            Text("VOZ · " + R.segundos(voz.duracion).uppercased() + (ls.isEmpty ? "" : " · SUBTÍTULOS (TOCA PARA CORREGIR)"))
                .font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.gris)
            if ls.isEmpty {
                TextField("Escribe lo que dice tu voz", text: $escrito, axis: .vertical)
                    .lineLimit(2 ... 5).font(EstiloCamara.texto(15)).padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(EstiloCamara.boton))
                    .onSubmit { poner() }
                Button("Poner subtítulos") { poner() }.font(EstiloCamara.texto(14, .semibold))
                    .disabled(escrito.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } else {
                ForEach(Array(ls.enumerated()), id: \.offset) { _, l in
                    LineaSubCamara(rollo: rollo, linea: l, texto: R.texto(l, voz.palabras))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func poner() {
        let t = escrito
        RollosCamara.shared.cambiar(rollo.id) { r in
            guard let v = r.voz else { return }
            r.voz?.palabras = R.repartir(t, desde: 0, hasta: v.duracion)
        }
        escrito = ""
    }
}

struct LineaSubCamara: View {
    typealias R = CamaraReglas
    let rollo: R.Rollo
    let linea: R.LineaSub
    let texto: String
    @State private var editado: String?

    var body: some View {
        HStack(spacing: 10) {
            Text(R.segundos(linea.inicio)).font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.gris).frame(width: 44, alignment: .leading)
            TextField("", text: Binding(get: { editado ?? texto }, set: { editado = $0 }))
                .font(EstiloCamara.texto(15)).foregroundStyle(EstiloCamara.tinta)
                .submitLabel(.done)
                .onSubmit { guardar() }
                .onChange(of: texto) { _, _ in editado = nil }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(EstiloCamara.boton))
    }

    private func guardar() {
        guard let e = editado, e != texto else { editado = nil; return }
        let l = linea
        RollosCamara.shared.cambiar(rollo.id) { r in
            guard let ps = r.voz?.palabras else { return }
            r.voz?.palabras = R.corregir(ps, linea: l, texto: e)
        }
        editado = nil
    }
}

// MARK: - El título

struct PanelTitulo: View {
    typealias R = CamaraReglas
    let rollo: R.Rollo
    @ObservedObject private var rollos = RollosCamara.shared

    var body: some View {
        VStack(spacing: 10) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(R.Plantilla.allCases, id: \.self) { p in
                    BotonCamara(titulo: p.nombre, detalle: p.detalle, elegido: rollo.titulo.plantilla == p) {
                        rollos.cambiar(rollo.id) { $0.titulo.plantilla = p }
                    }
                }
            }
            ForEach(R.campos(rollo.titulo.plantilla), id: \.self) { c in
                TextField(ejemplo(c), text: campo(c))
                    .font(c == .chica ? EstiloCamara.texto(14, .semibold) : EstiloCamara.serif(24))
                    .foregroundStyle(EstiloCamara.tinta)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(EstiloCamara.boton))
            }
            Text(nota).font(EstiloCamara.texto(13)).foregroundStyle(EstiloCamara.gris).multilineTextAlignment(.center)
        }
    }

    private var nota: String {
        switch rollo.titulo.plantilla {
        case .sinTitulo: return "El video sale sin título."
        case .editorial: return "Portada al empezar y firma pequeña al final. Con gancho, la portada no sale."
        case .fecha: return "Sale el sello " + R.sello(numero: rollo.numero, fecha: rollo.creado) + " al final."
        default: return "Sale en los últimos 3 s, nunca encima del gancho."
        }
    }

    private func ejemplo(_ c: R.CampoTitulo) -> String {
        switch c {
        case .grande: return rollo.titulo.plantilla == .cartel ? "BICI" : "Domingo"
        case .cursiva: return rollo.titulo.plantilla == .diario ? "Hoy aprendió a soltarse." : "en familia"
        case .chica: return R.lineaChica(numero: rollo.numero, fecha: rollo.creado)
        }
    }

    private func campo(_ c: R.CampoTitulo) -> Binding<String> {
        Binding(get: {
            switch c {
            case .grande: return rollo.titulo.grande
            case .cursiva: return rollo.titulo.cursiva
            case .chica: return rollo.titulo.chica
            }
        }, set: { t in
            rollos.cambiar(rollo.id) { r in
                switch c {
                case .grande: r.titulo.grande = t
                case .cursiva: r.titulo.cursiva = t
                case .chica: r.titulo.chica = t
                }
            }
        })
    }
}

// MARK: - El video listo

struct VideoListoCamara: Identifiable {
    let id = UUID()
    let url: URL
    let nombre: String
}

struct VideoListoVista: View {
    let video: VideoListoCamara
    @Environment(\.dismiss) private var cerrar
    @State private var guardado = false
    @State private var guardando = false
    @State private var falla: String?
    @StateObject private var rep = ReproductorCamara()

    var body: some View {
        VStack(spacing: 14) {
            Text("Listo · " + video.nombre).font(EstiloCamara.serif(32)).foregroundStyle(EstiloCamara.tinta).padding(.top, 22)
            CapaVideo(player: rep.player).aspectRatio(9 / 16, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 18))
                .frame(maxHeight: .infinity)
                .onTapGesture { rep.alternar() }
            Text("1080 × 1920 · 30 CUADROS · SIN SONIDO SALVO TU VOZ").font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.gris)
            if let falla { Text(falla).font(EstiloCamara.texto(13, .semibold)).foregroundStyle(EstiloCamara.rojo).multilineTextAlignment(.center) }
            BotonPrincipalCamara(titulo: guardado ? "Guardado en Fotos" : (guardando ? "Guardando…" : "Guardar en Fotos"),
                                 icono: guardado ? "checkmark" : "photo.on.rectangle", activo: !guardado && !guardando) {
                guardando = true
                Task {
                    defer { guardando = false }
                    do { try await CamaraVideo.guardarEnFotos(video.url); guardado = true; falla = nil }
                    catch { falla = error.localizedDescription }
                }
            }
            HStack(spacing: 10) {
                ShareLink(item: video.url) {
                    Label("Compartir", systemImage: "square.and.arrow.up").font(EstiloCamara.texto(16, .semibold))
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(EstiloCamara.tinta)
                        .background(RoundedRectangle(cornerRadius: 16).fill(EstiloCamara.boton))
                }
                Button { cerrar() } label: {
                    Text("Cerrar").font(EstiloCamara.texto(16, .semibold)).frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(EstiloCamara.tinta)
                        .background(RoundedRectangle(cornerRadius: 16).fill(EstiloCamara.boton))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18).padding(.bottom, 14)
        .background(EstiloCamara.negro.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { rep.poner(AVPlayerItem(url: video.url), mudo: false); rep.play() }
        .onDisappear { rep.pause() }
    }
}

/// El retoque a mano del look (Juan, 24-dic-2026: «después ya el usuario puede decidir si le cambia el color, el detalle, las
/// luces»): tres perillas deslizantes; en el centro, lo automático. El video se vuelve a armar al soltar.
private struct RetoqueCamara: View {
    typealias R = CamaraReglas
    @State var retoque: R.Retoque
    let cambio: (R.Retoque) -> Void

    var body: some View {
        VStack(spacing: 6) {
            fila("Color", $retoque.color)
            fila("Detalle", $retoque.detalle)
            fila("Luces", $retoque.luces)
            if !retoque.nada {
                Button("Volver a lo automático") { retoque = R.Retoque(); cambio(retoque) }
                    .font(EstiloCamara.texto(14, .semibold)).foregroundStyle(EstiloCamara.ambar).frame(minHeight: 44)
            }
        }
    }

    private func fila(_ nombre: String, _ v: Binding<Double>) -> some View {
        HStack(spacing: 12) {
            Text(nombre).font(EstiloCamara.texto(14, .semibold)).foregroundStyle(EstiloCamara.tinta).frame(width: 64, alignment: .leading)
            Slider(value: v, in: -1 ... 1, step: 0.05, onEditingChanged: { tocando in if !tocando { cambio(retoque) } })
                .tint(EstiloCamara.ambar)
                .accessibilityLabel(nombre)
        }
        .frame(minHeight: 44)
    }
}
