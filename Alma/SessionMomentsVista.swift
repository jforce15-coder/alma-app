import SwiftUI
import UIKit

/// El encabezado de una Session entre todos los Moments (RecopiladoVista): su nombre, cuántos Moments y cuánto duró, «Hacer el
/// video» y el menú para corregirla. Reglas en SessionMomentsReglas.swift.
struct EncabezadoSession: View {
    let titulo: String
    let detalle: String
    let tieneVideo: Bool
    let haciendo: Bool
    /// Hay otro video haciéndose: espera.
    let activo: Bool
    /// Pasa a escoger Moments, donde se separan o se quitan; nil si ya está ahí.
    let corregir: (() -> Void)?
    let hacer: () -> Void
    let ver: () -> Void
    let nombrar: () -> Void
    /// nil en la más vieja: no hay con quién unirla.
    let unir: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(titulo).font(EstiloCamara.serif(28)).foregroundStyle(EstiloCamara.tinta)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detalle).font(EstiloCamara.texto(13)).foregroundStyle(EstiloCamara.gris)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Menu {
                    if tieneVideo { Button("Hacer otro video", systemImage: "film.stack", action: hacer).disabled(!activo) }
                    Button("Cambiar el nombre", systemImage: "pencil", action: nombrar)
                    if let corregir { Button("Separar o quitar Moments", systemImage: "scissors", action: corregir) }
                    if let unir { Button("Unir con la anterior", systemImage: "arrow.triangle.merge", action: unir) }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 17, weight: .bold)).foregroundStyle(EstiloCamara.tinta)
                        .frame(width: 44, height: 44).background(Circle().fill(EstiloCamara.boton))
                }
                .accessibilityLabel("Opciones de " + titulo)
            }
            Button(action: tieneVideo ? ver : hacer) {
                HStack(spacing: 8) {
                    if haciendo { ProgressView().tint(EstiloCamara.negro) } else { Image(systemName: tieneVideo ? "play.fill" : "film.stack") }
                    Text(haciendo ? "Escogiendo los Moments…" : (tieneVideo ? "Ver el video" : "Hacer el video"))
                }
                .font(EstiloCamara.texto(16, .semibold)).foregroundStyle(EstiloCamara.negro)
                .padding(.horizontal, 20).frame(minHeight: 48)
                .background(Capsule().fill(EstiloCamara.crema))
                .opacity(activo || haciendo ? 1 : 0.4)
            }
            .buttonStyle(.plain)
            .disabled(!activo)
            .accessibilityLabel((haciendo ? "Haciendo" : (tieneVideo ? "Ver" : "Hacer")) + " el video de " + titulo)
        }
        .padding(.top, 20).padding(.bottom, 6)
    }
}

/// El video de una Session, ya armado: se ve solo, y deja guardarlo en Fotos, compartirlo o afinarlo con la edición de siempre.
/// La vista previa es la misma que sale en el archivo (CamaraVideo); el archivo se hace una vez, al guardar o compartir.
struct SessionVideoVista: View {
    typealias R = CamaraReglas
    let video: VideoDeSession

    private enum Hace { case guardar, compartir }

    @Environment(\.dismiss) private var volver
    @ObservedObject private var rollos = RollosCamara.shared
    @StateObject private var rep = ReproductorCamara()
    /// El rollo tal como se armó la vista previa: si cambió (se afinó), se arma otra vez.
    @State private var armado: R.Rollo?
    @State private var archivo: URL?
    @State private var duracion = 0.0
    @State private var haciendo: Hace?
    @State private var guardado = false
    @State private var compartir = false
    @State private var afinar = false
    @State private var falla: String?

    /// El rollo, sin lo que no cambia el video (que un Moment llegue a Fotos no lo arma otra vez).
    private var rollo: R.Rollo? {
        guard var r = rollos.rollo(video.id) else { return nil }
        for i in r.tomas.indices { r.tomas[i].enFotos = nil }
        return r
    }

    private var nombre: String {
        let n = rollo.map { R.firma($0.titulo) } ?? ""
        return n.isEmpty ? "Tu video" : n
    }

    var body: some View {
        GeometryReader { g in
            Group {
                if g.size.width > g.size.height {
                    HStack(spacing: 20) { visor; VStack(spacing: 12) { encabezado; Spacer(minLength: 0); textos; botones }.frame(maxWidth: 420) }
                } else {
                    VStack(spacing: 12) { encabezado; visor; textos; botones }.frame(maxWidth: 620).frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
        }
        .background(EstiloCamara.negro.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task(id: rollo) { await armar() }
        .onAppear { MomentsGuardado.shared.editar(true) }
        .onDisappear {
            MomentsGuardado.shared.editar(false)
            rep.pause()
        }
        .navigationDestination(isPresented: $afinar) { EdicionCamaraVista(id: video.id) }
        .sheet(isPresented: $compartir) { if let archivo { HojaCompartir(archivo: archivo).presentationDetents([.medium, .large]) } }
        .sensoryFeedback(.success, trigger: guardado) { _, si in si }
    }

    private var encabezado: some View {
        HStack(spacing: 12) {
            Button { volver() } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold)).foregroundStyle(EstiloCamara.tinta)
                    .frame(width: 44, height: 44).background(Circle().fill(EstiloCamara.boton))
            }
            .buttonStyle(.plain).accessibilityLabel("Volver a los Moments")
            VStack(alignment: .leading, spacing: 2) {
                Text(nombre).font(EstiloCamara.serif(28)).foregroundStyle(EstiloCamara.tinta)
                    .lineLimit(1).minimumScaleFactor(0.6)
                if duracion > 0 { Text(R.segundos(duracion) + " · sin sonido").font(EstiloCamara.texto(13)).foregroundStyle(EstiloCamara.gris) }
            }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
    }

    private var visor: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18).fill(EstiloCamara.cuerpo)
            if armado != nil {
                CapaVideo(player: rep.player)
                if !rep.sonando {
                    Image(systemName: "play.fill").font(.system(size: 30)).foregroundStyle(.white.opacity(0.9))
                        .frame(width: 72, height: 72).background(Circle().fill(.black.opacity(0.45)))
                }
            } else if falla == nil {
                VStack(spacing: 10) {
                    ProgressView().tint(EstiloCamara.ambar)
                    Text("Armando tu video…").font(EstiloCamara.texto(15)).foregroundStyle(EstiloCamara.gris)
                }
            }
        }
        .aspectRatio(9 / 16, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .contentShape(Rectangle())
        .onTapGesture { alternar() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(armado == nil ? "Armando tu video" : (rep.sonando ? "Pausar el video" : "Ver el video"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { alternar() }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var textos: some View {
        if let falla {
            VStack(spacing: 4) {
                Text(falla).font(EstiloCamara.texto(14, .semibold)).foregroundStyle(EstiloCamara.tinta).multilineTextAlignment(.center)
                if armado == nil {
                    Button("Intentar otra vez") { Task { await armar() } }
                        .font(EstiloCamara.texto(15, .semibold)).foregroundStyle(EstiloCamara.ambar).frame(minHeight: 44)
                }
            }
        } else if let aviso = video.aviso {
            Text(aviso).font(EstiloCamara.texto(13)).foregroundStyle(EstiloCamara.gris).multilineTextAlignment(.center)
        }
    }

    private var botones: some View {
        let libre = armado != nil && haciendo == nil
        return VStack(spacing: 10) {
            BotonPrincipalCamara(titulo: haciendo == .guardar ? "Guardando…" : (guardado ? "Guardado en Fotos" : "Guardar en Fotos"),
                                 icono: guardado ? "checkmark" : "photo.on.rectangle", activo: libre && !guardado) { hacer(.guardar) }
            HStack(spacing: 10) {
                BotonCamara(titulo: haciendo == .compartir ? "Preparando…" : "Compartir") { hacer(.compartir) }
                BotonCamara(titulo: "Afinar") { afinar = true }
            }
            .disabled(!libre).opacity(libre ? 1 : 0.5)
        }
    }

    // MARK: - Armar, guardar, compartir

    private func alternar() { if armado != nil { rep.alternar() } }

    private func armar() async {
        guard let r = rollo, r != armado else { return }
        falla = nil
        do {
            let (item, d) = try await CamaraVideo.vistaPrevia(r)
            if Task.isCancelled { return }
            duracion = d
            archivo = nil
            guardado = false
            armado = r
            rep.poner(item, desde: 0, mudo: false)
            rep.play()
            AccessibilityNotification.Announcement("Tu video está listo").post()
        } catch {
            if !Task.isCancelled { falla = error.localizedDescription }
        }
    }

    private func hacer(_ que: Hace) {
        guard let r = armado, haciendo == nil else { return }
        haciendo = que
        falla = nil
        rep.pause()
        SessionMoments.shared.ponerDespierta(true)
        Task { @MainActor in
            defer { haciendo = nil; SessionMoments.shared.ponerDespierta(false) }
            do {
                let u: URL
                if let archivo { u = archivo } else { u = try await CamaraVideo.exportar(r) }
                guard r == armado else { return }   // se afinó mientras tanto: este archivo ya no es
                archivo = u
                switch que {
                case .guardar: try await CamaraVideo.guardarEnFotos(u); guardado = true
                case .compartir: compartir = true
                }
            } catch { falla = error.localizedDescription }
        }
    }
}

/// La hoja de compartir del sistema, con el archivo ya hecho.
private struct HojaCompartir: UIViewControllerRepresentable {
    let archivo: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [archivo], applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
