import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

/// GRABAR EN EL GRUPO PRIVADO (T3; banco v2 que Juan aprobó). Abajo, de izquierda a derecha: Carpeta (T18), Cámara (abre la
/// bandeja: Moment, lo destacado, y Foto, aparte), el botón de grabar, el interruptor «Solo audio» y, a un lado, el teclado chico para un texto corto (la última opción). Lo que pasa al tocar vive en
/// ClubsGrabarControl; las reglas, en ClubsGrabarReglas (lo revisa Pruebas/ClubsGrabar).
///   · El botón no es un Button: lo toca una vista de UIKit (TactoClubs) que lee cada UITouch: apretar, el dedo que sube 56 pt
///     («Suelta para cancelar») y soltar. Mantener y soltar manda; un toque deja grabando y otro toque manda; al tope corta.
///   · Goma: crece 8 % al grabar y se encoge en «Suelta para cancelar» (resorte de 0,28 s); el aro se llena en 30 s; háptica al
///     tocar, al entrar a cancelar, al mandar y al tope.
///   · Cinco seguidas (ClubsGrabarReglas.puedePoner): con 5 cosas tuyas seguidas, el botón, la foto y el teclado quedan apagados
///     (se encogen y se aclaran con el resorte suave) y la línea dice «Ya pusiste 5 seguidas…» hasta que otra persona ponga algo.
///   · Foto: con la misma cámara de Clubs (ClubsFotoVista) o del carrete con PhotosPicker (no lee el resto de tus fotos).
struct ClubsGrabarVista: View {
    @ObservedObject var estado: ClubsGrupoEstado

    var body: some View {
        ClubsGrabarBarra(control: estado.grabar, apagado: !estado.puedoPoner)
    }
}

struct ClubsGrabarBarra: View {
    typealias G = ClubsGrabarReglas
    @ObservedObject var control: ClubsGrabarControl
    /// Ya pusiste 5 seguidas: todo queda apagado hasta que otra persona ponga algo (no mientras grabas: esa nota se termina).
    var apagado = false
    @Environment(\.colorScheme) private var esquema
    @State private var eligeFoto = false
    @State private var carrete = false
    @State private var elegida: PhotosPickerItem?
    /// La bandeja de la cámara: Moment (destacado) y Foto.
    @State private var bandeja = false
    @FocusState private var enTexto: Bool

    var body: some View {
        let oscuro = esquema == .dark
        let fondo = ClubsTema.fondo(oscuro)
        let t = Tema.tintas(sobre: fondo)
        ZStack(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: 12) {
                // La Carpeta del grupo (T18), al lado de la cámara (Juan, 16-dic-2026); nunca se apaga: mirar no es poner.
                carpeta(t: t, fondo: fondo, oscuro: oscuro)
                // La cámara del grupo: un Moment (lo destacado) o una foto, como opción aparte (ClubsCarpetaReglas.opcionesCamara).
                lado(icono: "camera", nombre: "Cámara", t: t, fondo: fondo, oscuro: oscuro) { if control.puedoPoner() { bandeja.toggle() } }
                    .accessibilityLabel("Cámara: un Moment o una foto")
                ClubsObturador(control: control, fondo: fondo, tintas: t, apagado: apagadoAhora)
                interruptor(t: t, fondo: fondo, oscuro: oscuro)
            }
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottomTrailing) {
                Button { control.abrirTeclado() } label: {
                    Image(systemName: "keyboard")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(t.suave)
                        .frame(width: 36, height: 36)
                        .overlay(Circle().stroke(t.suave.opacity(0.4), lineWidth: 1))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 8)
                .opacity(apagadoAhora ? G.opacidadApagado : 1)
                .disabled(control.grabando || control.enviando)
                .accessibilityLabel("Escribir un texto")
            }
            if control.escribiendo {
                escribir(t: t, fondo: fondo, oscuro: oscuro)
            }
        }
        .overlay(alignment: .top) {
            if bandeja && !apagadoAhora {
                bandejaCamara(t: t, fondo: fondo, oscuro: oscuro)
                    .offset(y: -56)
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: bandeja)
        .overlay(alignment: .top) {
            if let p = control.pista ?? (apagadoAhora ? G.yaPusiste : nil) {
                Text(p)
                    .font(Tema.letra(TemaReglas.nota, .seminegrita))
                    .foregroundStyle(Tema.color(fondo))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(t.principal))
                    .offset(y: -34)
                    .allowsHitTesting(false)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .confirmationDialog("Foto para el grupo", isPresented: $eligeFoto, titleVisibility: .hidden) {
            Button("Tomar una foto") { control.abrirFoto() }
            Button("Elegir del carrete") { carrete = true }
            Button("Cancelar", role: .cancel) {}
        }
        .photosPicker(isPresented: $carrete, selection: $elegida, matching: .images)
        .onChange(of: elegida) { _, item in
            guard let item else { return }
            elegida = nil
            Task { @MainActor in
                if let datos = try? await item.loadTransferable(type: Data.self) {
                    control.subirFoto(datos: datos)
                } else {
                    control.mostrar("No se pudo abrir esa foto", por: 2.4)
                }
            }
        }
        .fullScreenCover(isPresented: $control.tomandoFoto) { ClubsPrivado { ClubsFotoVista(control: control) }.ignoresSafeArea() }
        .onChange(of: control.escribiendo) { _, si in enTexto = si }
        .onDisappear { control.cerrar() }
    }

    /// Apagado solo si no estás grabando ni mandando (la nota que empezaste se termina y se manda).
    private var apagadoAhora: Bool { apagado && !control.grabando && !control.enviando }

    /// La Carpeta del grupo (T18): abre la carpeta encima del grupo, en la vista B.
    private func carpeta(t: Tema.Tintas, fondo: UInt32, oscuro: Bool) -> some View {
        Button { bandeja = false; control.abrirCarpeta() } label: {
            VStack(spacing: 2) {
                Image(systemName: "folder")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(t.principal)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Tema.color(ClubsTema.tarjeta(fondo, oscuro: oscuro))))
                    .overlay(Circle().stroke(t.suave.opacity(0.35), lineWidth: 1))
                Text("Carpeta")
                    .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
                    .foregroundStyle(t.suave)
            }
            .frame(width: 56)
        }
        .buttonStyle(.plain)
        .disabled(control.grabando)
        .accessibilityLabel("Abrir la carpeta del grupo")
    }

    /// La bandeja de la cámara: el Moment grande y en coral (lo que Juan quiere resaltar) y la Foto al lado, más chica.
    private func bandejaCamara(t: Tema.Tintas, fondo: UInt32, oscuro: Bool) -> some View {
        HStack(spacing: 8) {
            ForEach(ClubsCarpetaReglas.opcionesCamara, id: \.self) { o in
                let grande = o == ClubsCarpetaReglas.destacada
                Button {
                    bandeja = false
                    if o == .moment { control.grabarMoment() } else { eligeFoto = true }
                } label: {
                    Label(o.nombre, systemImage: o.icono)
                        .font(Tema.letra(grande ? TemaReglas.cuerpo : TemaReglas.nota, .seminegrita))
                        .foregroundStyle(grande ? Tema.color(TemaReglas.blanco) : t.principal)
                        .padding(.horizontal, grande ? 18 : 12)
                        .frame(height: grande ? 44 : 36)
                        .background(Capsule().fill(grande ? Tema.color(TemaReglas.coral) : Tema.color(ClubsTema.tarjeta(fondo, oscuro: oscuro))))
                        .overlay(Capsule().stroke(t.suave.opacity(grande ? 0 : 0.35), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(grande ? "Grabar un Moment para el grupo" : "Mandar una foto")
            }
        }
    }

    /// Un botón de los lados (Foto): círculo de 42 pt con su nombre debajo.
    private func lado(icono: String, nombre: String, t: Tema.Tintas, fondo: UInt32, oscuro: Bool, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            VStack(spacing: 2) {
                Image(systemName: icono)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(t.principal)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Tema.color(ClubsTema.tarjeta(fondo, oscuro: oscuro))))
                    .overlay(Circle().stroke(t.suave.opacity(0.35), lineWidth: 1))
                Text(nombre)
                    .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
                    .foregroundStyle(t.suave)
            }
            .frame(width: 56)
        }
        .buttonStyle(.plain)
        .opacity(apagadoAhora ? G.opacidadApagado : 1)
        .disabled(control.grabando || control.enviando)
    }

    /// «Solo audio»: el interruptor que pasa de cámara (de fábrica) a solo voz.
    private func interruptor(t: Tema.Tintas, fondo: UInt32, oscuro: Bool) -> some View {
        Button { control.cambiarModo() } label: {
            VStack(spacing: 10) {
                ZStack(alignment: control.soloAudio ? .trailing : .leading) {
                    Capsule().fill(Tema.color(ClubsTema.tarjeta(fondo, oscuro: oscuro)))
                    Capsule().stroke(t.suave.opacity(0.35), lineWidth: 1)
                    Image(systemName: control.soloAudio ? "mic.fill" : "video.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Tema.color(fondo))
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(t.principal))
                        .padding(2)
                }
                .frame(width: 44, height: 26)
                .animation(.spring(response: G.resorteRespuesta, dampingFraction: G.resorteAmortiguacion), value: control.soloAudio)
                Text("Solo audio")
                    .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
                    .foregroundStyle(t.suave)
            }
            .frame(width: 62)
        }
        .buttonStyle(.plain)
        .disabled(control.grabando)
        .accessibilityLabel("Solo audio")
        .accessibilityValue(control.soloAudio ? "Encendido" : "Apagado")
        .accessibilityAddTraits(.isToggle)
    }

    /// El teclado chico: un texto corto, la última opción.
    private func escribir(t: Tema.Tintas, fondo: UInt32, oscuro: Bool) -> some View {
        HStack(spacing: 6) {
            TextField("Escribe un texto corto", text: $control.texto)
                .font(Tema.letra(TemaReglas.cuerpo))
                .foregroundStyle(t.principal)
                .focused($enTexto)
                .submitLabel(.send)
                .onSubmit { control.enviarTexto() }
                .onChange(of: control.texto) { _, nuevo in
                    if nuevo.count > G.largoTexto { control.texto = String(nuevo.prefix(G.largoTexto)) }
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tema.color(ClubsTema.tarjeta(fondo, oscuro: oscuro))))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(t.suave.opacity(0.4), lineWidth: 1))
                .accessibilityLabel("Texto para el grupo")
            Button("Enviar") { control.enviarTexto() }
                .font(Tema.letra(TemaReglas.nota, .seminegrita))
                .foregroundStyle(Tema.color(fondo))
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(Capsule().fill(t.principal))
                .buttonStyle(.plain)
            Button { control.cerrarTeclado() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(t.principal)
                    .frame(width: 34, height: 34)
                    .overlay(Circle().stroke(t.suave.opacity(0.4), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar el teclado")
        }
        .frame(maxHeight: .infinity)
        .background(Tema.color(fondo))
    }
}

// MARK: - El botón de grabar

/// El botón de grabar (66 pt, como el del banco): el aro que se llena hasta el tope y, adentro, el botón con su ícono (cámara o
/// micrófono) que al grabar se vuelve un cuadrito coral. No es un Button: lo toca TactoClubs.
struct ClubsObturador: View {
    typealias G = ClubsGrabarReglas
    @ObservedObject var control: ClubsGrabarControl
    let fondo: UInt32
    let tintas: Tema.Tintas
    /// Ya pusiste 5 seguidas: se encoge y se aclara con el resorte suave; tocarlo solo dice por qué.
    var apagado = false
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    var body: some View {
        let lado: CGFloat = 66
        let grabando = control.grabando
        let coral = Tema.color(TemaReglas.coral)
        let modo = grabando ? control.modo : G.modo(soloAudio: control.soloAudio)
        ZStack {
            Circle().stroke(tintas.suave.opacity(0.35), lineWidth: 3)
            Circle().trim(from: 0, to: CGFloat(grabando ? G.avance(control.segundos) : 0))
                .stroke(coral, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            RoundedRectangle(cornerRadius: grabando ? 7 : (lado - 14) / 2, style: .continuous)
                .fill(grabando ? coral : tintas.principal)
                .frame(width: grabando ? lado - 40 : lado - 14, height: grabando ? lado - 40 : lado - 14)
                .animation(.spring(response: G.resorteRespuesta, dampingFraction: G.resorteAmortiguacion), value: grabando)
            if !grabando {
                Image(systemName: modo == .audio ? "mic.fill" : "video.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Tema.color(fondo))
            }
        }
        .frame(width: lado, height: lado)
        .scaleEffect(CGFloat(sinMovimiento ? 1 : (apagado ? G.escalaApagado : G.escala(control.boton.fase))))
        .animation(.spring(response: G.resorteRespuesta, dampingFraction: G.resorteAmortiguacion), value: control.boton.fase)
        .opacity(control.enviando ? 0.5 : (apagado ? G.opacidadApagado : 1))
        .animation(.spring(response: G.resorteRespuesta, dampingFraction: G.resorteAmortiguacion), value: apagado)
        .overlay(
            TactoClubs(apretar: { control.apretar() },
                       mover: { control.mover(arriba: $0) },
                       soltar: { control.soltar() },
                       interrumpir: { control.interrumpir() })
                .clipShape(Circle())
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(apagado ? G.nombreApagado : G.nombreBoton(modo, grabando: grabando))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { control.alternar() }
    }
}

/// Lee cada UITouch del botón de grabar: apretar, cuánto sube el dedo (para «Suelta para cancelar»), soltar, y si iOS cortó el
/// toque. El dedo puede salir del botón: UIKit sigue mandando su toque a esta vista.
struct TactoClubs: UIViewRepresentable {
    let apretar: () -> Void
    let mover: (Double) -> Void
    let soltar: () -> Void
    let interrumpir: () -> Void

    func makeUIView(context: Context) -> Vista {
        let v = Vista()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = false
        poner(v)
        return v
    }

    func updateUIView(_ v: Vista, context: Context) { poner(v) }

    private func poner(_ v: Vista) {
        v.alApretar = apretar
        v.alMover = mover
        v.alSoltar = soltar
        v.alInterrumpir = interrumpir
    }

    final class Vista: UIView {
        var alApretar: () -> Void = {}
        var alMover: (Double) -> Void = { _ in }
        var alSoltar: () -> Void = {}
        var alInterrumpir: () -> Void = {}
        private var dedo: UITouch?
        private var inicioY: CGFloat = 0

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard dedo == nil, let t = touches.first else { return }
            dedo = t
            inicioY = t.location(in: window).y
            alApretar()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let d = dedo, touches.contains(d) else { return }
            alMover(Double(inicioY - d.location(in: window).y))
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let d = dedo, touches.contains(d) else { return }
            dedo = nil
            alSoltar()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let d = dedo, touches.contains(d) else { return }
            dedo = nil
            alInterrumpir()
        }
    }
}

// MARK: - El centro mientras grabas

/// Encima de la escena del grupo, solo mientras grabas: ClubsGrabarCentro en el mismo lugar y del mismo tamaño que el centro
/// (ClubsOrbitasReglas.geometria). Debajo, el centro de la roca sigue: su halo y su luz reaccionan a tu voz (ClubsGrabarControl
/// le pone tu nivel con movimiento.ponVoz).
struct ClubsGrabarEncima: View {
    @ObservedObject var control: ClubsGrabarControl
    let yo: ClubsPersona?

    var body: some View {
        if control.grabando {
            GeometryReader { g in
                let geo = ClubsOrbitasReglas.geometria(ancho: Double(g.size.width), alto: Double(g.size.height))
                ClubsGrabarCentro(control: control, yo: yo, diametro: CGFloat(geo.centro))
                    .position(x: g.size.width / 2, y: g.size.height / 2)
            }
        }
    }
}

/// Encima del centro, mientras grabas: tu cámara (o tu cara si es solo audio) en el círculo, «REC», «Tú 0:03 / 30 s» debajo y
/// el botón para girar la cámara. El círculo crece un poco con tu voz (el nivel de la envolvente, sin reloj propio).
struct ClubsGrabarCentro: View {
    typealias G = ClubsGrabarReglas
    @ObservedObject var control: ClubsGrabarControl
    let yo: ClubsPersona?
    let diametro: CGFloat
    @Environment(\.colorScheme) private var esquema
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    var body: some View {
        if control.grabando {
            let oscuro = esquema == .dark
            let fondo = ClubsTema.fondo(oscuro)
            let t = Tema.tintas(sobre: fondo)
            let d = diametro
            let coral = Tema.color(TemaReglas.coral)
            ZStack {
                Group {
                    if control.modo == .camara {
                        ClubsVistaCamara(sesion: control.grabador.sesion)
                    } else if let yo {
                        ClubsCaraVista(persona: yo, tam: d)
                    } else {
                        Circle().fill(Tema.color(ClubsTema.tarjeta(fondo, oscuro: oscuro)))
                            .overlay(Text("Tú").font(Tema.letra(TemaReglas.titulo)).foregroundStyle(t.principal))
                    }
                }
                .frame(width: d, height: d)
                .clipShape(Circle())
                .overlay(Circle().stroke(coral, lineWidth: 3))
                .scaleEffect(sinMovimiento ? 1 : 1 + 0.06 * CGFloat(control.nivel))
                .animation(.spring(response: 0.18, dampingFraction: 0.6), value: control.nivel)
                HStack(spacing: 4) {
                    Circle().fill(coral).frame(width: 7, height: 7)
                    Text("REC").font(Tema.letra(TemaReglas.etiqueta, .negrita)).tracking(1)
                }
                .foregroundStyle(Tema.color(TemaReglas.blanco))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Tema.color(TemaReglas.negro, 0.55)))
                .offset(y: -d / 2 + 18)
                if control.modo == .camara {
                    Button { control.grabador.girar() } label: {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(t.principal)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Tema.color(ClubsTema.tarjeta(fondo, oscuro: oscuro))))
                            .overlay(Circle().stroke(t.suave.opacity(0.4), lineWidth: 1))
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: d / 2 + 6, y: -d / 2 + 10)
                    .accessibilityLabel("Girar la cámara")
                }
                HStack(spacing: 5) {
                    Image(systemName: control.modo == .camara ? "video.fill" : "mic.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text(G.etiquetaCentro(control.segundos))
                        .font(Tema.letra(TemaReglas.nota, .seminegrita))
                        .monospacedDigit()
                }
                .foregroundStyle(t.principal)
                .offset(y: d / 2 + 16)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Grabando tu nota")
        }
    }
}

/// Lo que ve la cámara de Clubs, en vertical (la capa de vista previa de la única sesión de Clubs).
struct ClubsVistaCamara: UIViewRepresentable {
    let sesion: AVCaptureSession

    func makeUIView(context: Context) -> Vista {
        let v = Vista()
        v.capa.session = sesion
        v.capa.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ v: Vista, context: Context) {}

    final class Vista: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var capa: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        override func layoutSubviews() {
            super.layoutSubviews()
            if let c = capa.connection, c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        }
    }
}

// MARK: - La foto con la cámara de Clubs

/// La cámara de la foto, a pantalla completa: lo que ve, Cancelar, el disparador y girar. Con la misma sesión de Clubs (sin
/// micrófono); al cerrar se apaga.
struct ClubsFotoVista: View {
    @ObservedObject var control: ClubsGrabarControl
    @State private var lista = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ClubsVistaCamara(sesion: control.grabador.sesion)
                .ignoresSafeArea()
                .opacity(lista ? 1 : 0)
            VStack {
                Spacer()
                HStack {
                    Button("Cancelar") { control.cerrarFoto() }
                        .font(Tema.letra(TemaReglas.cuerpo, .seminegrita))
                        .foregroundStyle(Tema.color(TemaReglas.blanco))
                        .frame(width: 96, height: 44)
                    Spacer()
                    Button { control.disparar() } label: {
                        ZStack {
                            Circle().stroke(Tema.color(TemaReglas.blanco), lineWidth: 4).frame(width: 74, height: 74)
                            Circle().fill(Tema.color(TemaReglas.blanco)).frame(width: 60, height: 60)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(!lista)
                    .accessibilityLabel("Tomar la foto")
                    Spacer()
                    Button { control.grabador.girar() } label: {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Tema.color(TemaReglas.blanco))
                            .frame(width: 96, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Girar la cámara")
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 24)
            }
        }
        .onAppear {
            control.encenderFoto { ok in
                if ok { lista = true } else { control.cerrarFoto(); control.mostrar("No se pudo abrir la cámara", por: 2.4) }
            }
        }
        .onDisappear { control.grabador.apagarFoto() }
    }
}
