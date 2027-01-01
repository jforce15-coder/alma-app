import PhotosUI
import SwiftUI
import UIKit

/// LA HOJA «TU FOTO» (Hub specs/2026-12-17-foto-que-habla, T1: H1, H2, H3, H4 y H8). La persona pone su foto de perfil, una
/// general y, si quiere, una distinta por escenario (Clubs, Música, Body Skills, Cocina, Negocio); donde no puso una, sale la
/// general. Todo se queda en el teléfono (FotoHablaAlmacen): nada sube al Hub ni a nadie.
///   · De dónde: el carrete (PhotosPicker, sin pedir acceso a toda la fototeca) o una selfie con la cámara de adelante.
///   · Al ponerla, el teléfono la lee (FotoHablaLectura, unas décimas, fuera del hilo principal) y dice en una línea si «Tu
///     foto va a hablar», «se mueve, sin labios» o «Hablarán los ojos de Alma» (H3). La vista previa ya se mueve con el estilo
///     que Juan eligió (A · Sutil, FotoHablaReglas.estiloElegido).
///   · Con varias caras, pregunta «¿Cuál eres tú?» y la persona toca la suya (H4); Alma nunca la elige sola.
///   · «Mi foto habla» se apaga en un toque (H8): la foto se queda quieta en todas partes.
///   · Quitar la foto borra también su mapa.
struct FotoHablaHoja: View {
    /// El escenario con que abre (desde Clubs, «clubs»).
    var escenario = "general"
    /// Se cambió algo (la foto, «soy yo» o el interruptor): quien la abrió vuelve a leer la suya.
    var alCambiar: () -> Void = {}

    @Environment(\.dismiss) private var cerrar
    @State private var elegido = "general"
    @State private var foto: UIImage?
    @State private var mapa: FotoHablaReglas.Mapa?
    @State private var propia = false
    @State private var carrete: PhotosPickerItem?
    @State private var camara = false
    @State private var leyendo = false
    @State private var aviso: String?
    @State private var quitar = false
    @State private var encendida = FotoHablaAlmacen.encendida

    private let lado: CGFloat = 220

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("Dónde", selection: $elegido) {
                        ForEach(FotoHablaAlmacen.escenarios, id: \.self) { e in Text(FotoHablaAlmacen.nombre(e)).tag(e) }
                    }
                    .pickerStyle(.menu)
                    .accessibilityLabel("Escenario de la foto")

                    vistaPrevia
                    linea

                    VStack(spacing: 10) {
                        PhotosPicker(selection: $carrete, matching: .images) {
                            Label("Elegir del carrete", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { camara = true } label: {
                                Label("Tomarme una foto", systemImage: "camera").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                        if propia {
                            Button(role: .destructive) { quitar = true } label: {
                                Label("Quitar esta foto", systemImage: "trash").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .font(Tema.letra(TemaReglas.cuerpo, .medio))
                    .disabled(leyendo)

                    Toggle(isOn: $encendida) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Mi foto habla").font(Tema.letra(TemaReglas.cuerpo, .medio))
                            Text("Cuando mandas solo tu voz, tu foto mueve la boca con lo que dijiste.")
                                .font(Tema.letra(TemaReglas.nota)).foregroundStyle(.secondary)
                        }
                    }
                    Text("Tu foto se queda en este teléfono.")
                        .font(Tema.letra(TemaReglas.nota)).foregroundStyle(.secondary)
                }
                .padding(20)
            }
            .navigationTitle("Tu foto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { cerrar() } } }
        }
        .onAppear { elegido = escenario; cargar() }
        .onChange(of: elegido) { _, _ in cargar() }
        .onChange(of: encendida) { _, v in FotoHablaAlmacen.encendida = v; alCambiar() }
        .onChange(of: carrete) { _, item in
            guard let item else { return }
            carrete = nil
            Task {
                if let d = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: d) {
                    poner(img)
                } else {
                    aviso = "No pude abrir esa foto. Prueba con otra."
                }
            }
        }
        .sheet(isPresented: $camara) {
            FotoHablaSelfie { img in camara = false; if let img { poner(img) } }.ignoresSafeArea()
        }
        .confirmationDialog("¿Quitar tu foto de \(FotoHablaAlmacen.nombre(elegido))?", isPresented: $quitar, titleVisibility: .visible) {
            Button("Quitar", role: .destructive) {
                FotoHablaAlmacen.borrar(escenario: elegido)
                cargar()
                alCambiar()
            }
        }
    }

    // MARK: - Partes

    @ViewBuilder private var vistaPrevia: some View {
        ZStack {
            Circle().fill(Color.secondary.opacity(0.15))
            if let foto, let mapa {
                if FotoHablaReglas.faltaSoyYo(mapa) {
                    elegirCara(foto, mapa)
                } else {
                    FotoHablaVista(imagen: foto, mapa: mapa, encendida: encendida)
                        .clipShape(Circle())
                }
            } else if let foto {
                Image(uiImage: foto).resizable().scaledToFill().frame(width: lado, height: lado).clipShape(Circle())
            } else {
                Image(systemName: "person.crop.circle").font(.system(size: 72, weight: .light)).foregroundStyle(.secondary)
            }
            if leyendo { ProgressView().controlSize(.large) }
        }
        .frame(width: lado, height: lado)
        .opacity(propia || elegido == "general" ? 1 : 0.6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(foto == nil ? "Sin foto" : "Tu foto de \(FotoHablaAlmacen.nombre(elegido))")
    }

    /// Lo que dice debajo: si habla (H3), si falta «soy yo», si sale la general, o el aviso de algo que falló.
    @ViewBuilder private var linea: some View {
        let texto: String = {
            if let aviso { return aviso }
            if leyendo { return "Leyendo tu foto…" }
            guard foto != nil else { return "Todavía no tienes foto aquí." }
            if !propia && elegido != "general" { return "Aquí sale tu foto general. Pon una para \(FotoHablaAlmacen.nombre(elegido))." }
            guard let mapa else { return "Vuelve a ponerla para que pueda hablar." }
            if FotoHablaReglas.faltaSoyYo(mapa) { return "¿Cuál eres tú? Toca tu cara." }
            return FotoHablaReglas.clasificar(mapa).linea
        }()
        Text(texto)
            .font(Tema.letra(TemaReglas.subtitulo))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }

    /// La foto con un aro en cada cara: tocar la tuya la marca «soy yo» (H4).
    private func elegirCara(_ img: UIImage, _ m: FotoHablaReglas.Mapa) -> some View {
        GeometryReader { g in
            let marco = Self.relleno(img.size, en: g.size)
            ZStack(alignment: .topLeading) {
                Image(uiImage: img).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height)
                ForEach(m.caras.indices, id: \.self) { i in
                    let c = m.caras[i].caja
                    Circle()
                        .stroke(Color.white, lineWidth: 3)
                        .frame(width: c.ancho * marco.width, height: c.alto * marco.height)
                        .position(x: marco.minX + c.centro.x * marco.width, y: marco.minY + c.centro.y * marco.height)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { p in
                let q = FotoHablaReglas.Punto(Double((p.x - marco.minX) / marco.width), Double((p.y - marco.minY) / marco.height))
                guard let i = FotoHablaReglas.caraTocada(m, en: q) else { return }
                UISelectionFeedbackGenerator().selectionChanged()
                if let nuevo = FotoHablaAlmacen.marcarSoyYo(i, escenario: elegido) { mapa = nuevo; alCambiar() }
            }
        }
        .clipShape(Circle())
    }

    /// La foto llena el círculo sin deformarse (como .scaledToFill), centrada.
    static func relleno(_ img: CGSize, en tam: CGSize) -> CGRect {
        guard img.width > 0, img.height > 0 else { return CGRect(origin: .zero, size: tam) }
        let e = max(tam.width / img.width, tam.height / img.height)
        return CGRect(x: (tam.width - img.width * e) / 2, y: (tam.height - img.height * e) / 2,
                      width: img.width * e, height: img.height * e)
    }

    // MARK: - Acciones

    private func cargar() {
        aviso = nil
        propia = FotoHablaAlmacen.tienePropia(elegido)
        if let a = FotoHablaAlmacen.abierta(escenario: elegido) {
            foto = a.imagen; mapa = a.mapa
        } else {
            foto = nil; mapa = nil
        }
    }

    /// La pone en el escenario elegido: la achica, la lee y la guarda con su mapa (fuera del hilo principal).
    private func poner(_ img: UIImage) {
        let e = elegido
        aviso = nil
        leyendo = true
        DispatchQueue.global(qos: .userInitiated).async {
            let m = FotoHablaAlmacen.poner(img, escenario: e)
            DispatchQueue.main.async {
                leyendo = false
                if m == nil { aviso = "No pude guardar esa foto. Prueba otra vez." }
                if e == elegido { cargar() }
                if m != nil { UINotificationFeedbackGenerator().notificationOccurred(.success); alCambiar() }
            }
        }
    }
}

/// La selfie: la cámara de adelante del sistema (UIImagePickerController), solo para tomarse la foto. No guarda nada en Fotos.
struct FotoHablaSelfie: UIViewControllerRepresentable {
    let listo: (UIImage?) -> Void

    func makeCoordinator() -> Coordinador { Coordinador(listo: listo) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        if UIImagePickerController.isCameraDeviceAvailable(.front) { p.cameraDevice = .front }
        p.allowsEditing = true
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinador: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let listo: (UIImage?) -> Void
        init(listo: @escaping (UIImage?) -> Void) { self.listo = listo }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            listo((info[.editedImage] ?? info[.originalImage]) as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { listo(nil) }
    }
}
