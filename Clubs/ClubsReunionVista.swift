import EventKit
import EventKitUI
import SwiftUI

/// La tarjeta de la Reunión del grupo (banco v2: «Reunión acordada · Martes · 7:00 pm · Gimnasio del parque»), entre las
/// órbitas y el botón de grabar. Sale según ClubsReunionReglas.sale y se va sola 2 h después de la hora (la vista despierta
/// a esa hora con una espera; nada de otro bucle de animación). Dos botones:
///   · «Guíame con el Mapa de Alma»: lo pide por la Ventanilla (guiar(lugar:listo:)); dentro de Alma abre la Guía de camino.
///     Si no se pudo, la razón sale en el aviso del grupo.
///   · «Agregar a mi calendario»: la hoja del calendario del iPhone ya llena (EKEventEditViewController). Desde iOS 17 esa
///     hoja corre fuera de la app y no pide permiso de leer el calendario: Clubs nunca lo pide (hay un check).
struct ClubsReunionVista: View {
    @ObservedObject var estado: ClubsGrupoEstado
    @Environment(\.colorScheme) private var esquema
    @State private var ahora = Date()
    @State private var hoja = false
    @State private var enCalendario = false
    @State private var abriendo = false

    var body: some View {
        Group {
            if let r = estado.reunion, ClubsReunionReglas.sale(r, ahora: ahora) {
                tarjeta(r)
                    .task(id: r) { await esperarQueSeVaya(r) }
                    .sheet(isPresented: $hoja) {
                        ClubsPrivado {
                            ClubsHojaCalendario(evento: ClubsReunionReglas.evento(r, grupo: estado.grupo.nombre)) { guardado in
                                if guardado { enCalendario = true }
                                hoja = false
                            }
                            .ignoresSafeArea()
                        }
                        .ignoresSafeArea()
                    }
            }
        }
        // Al volver a la app, la hora de nuevo. Con la notificación de UIKit y no con scenePhase: dentro de la Capa privada
        // (ClubsPrivado, T12) la tarjeta vive en su propio UIHostingController, que no recibe la fase de la escena.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in ahora = Date() }
    }

    private func tarjeta(_ r: ClubsReunion) -> some View {
        let oscuro = esquema == .dark
        let fondo = ClubsTema.fondo(oscuro)
        let sup = ClubsTema.tarjeta(fondo, oscuro: oscuro)
        let t = Tema.tintas(sobre: sup)
        let linea = Tema.color(TemaReglas.bordeAviso(oscuro: oscuro))
        let solido = TemaReglas.tintaSobre(sup)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "calendar")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(t.acento)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Tema.color(TemaReglas.mezcla(TemaReglas.coral, sobre: sup, alfa: 0.2))))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Reunión acordada")
                        .font(Tema.letra(TemaReglas.etiqueta))
                        .foregroundStyle(t.suave)
                    Text(ClubsReunionReglas.linea(r, ahora: ahora, aqui: .current))
                        .font(Tema.letra(TemaReglas.nota, .seminegrita))
                        .foregroundStyle(t.principal)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(ClubsReunionReglas.etiqueta(r, ahora: ahora, aqui: .current))
            HStack(spacing: 8) {
                ClubsBotonReunion(icono: abriendo ? "hourglass" : "location.fill",
                                  texto: abriendo ? "Abriendo el Mapa…" : "Guíame con el Mapa de Alma",
                                  relleno: Tema.color(solido), letra: Tema.color(TemaReglas.tintaSobre(solido)), borde: .clear) {
                    guiar(r)
                }
                .disabled(abriendo)
                ClubsBotonReunion(icono: enCalendario ? "checkmark" : "calendar.badge.plus",
                                  texto: enCalendario ? "En tu calendario" : "Agregar a mi calendario",
                                  relleno: Tema.color(sup), letra: t.principal, borde: linea) {
                    hoja = true
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Tema.color(sup)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(linea, lineWidth: 1))
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private func guiar(_ r: ClubsReunion) {
        abriendo = true
        estado.aviso = nil
        estado.ventanilla.guiar(lugar: r.lugar) { problema in
            DispatchQueue.main.async {
                abriendo = false
                if let problema { estado.aviso = problema }
            }
        }
    }

    /// Duerme hasta que la tarjeta se va y entonces la quita (una espera, no un bucle).
    private func esperarQueSeVaya(_ r: ClubsReunion) async {
        let s = ClubsReunionReglas.seVa(r).timeIntervalSinceNow
        if s > 0 { try? await Task.sleep(nanoseconds: UInt64(min(s, 30 * 86400) * 1_000_000_000)) }
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.25)) { ahora = Date() }
    }
}

/// Un botón de la tarjeta de la Reunión (píldora con su ícono, como el banco).
private struct ClubsBotonReunion: View {
    let icono: String
    let texto: String
    let relleno: Color
    let letra: Color
    let borde: Color
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            HStack(spacing: 6) {
                Image(systemName: icono)
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityHidden(true)
                Text(texto)
                    .font(Tema.letra(TemaReglas.nota, .seminegrita))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(letra)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Capsule().fill(relleno))
            .overlay(Capsule().stroke(borde, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// La hoja del calendario del iPhone con el evento ya lleno (EventKitUI). No pide permiso: desde iOS 17 corre fuera de la
/// app y la persona decide si lo guarda. listo(true) = lo guardó.
struct ClubsHojaCalendario: UIViewControllerRepresentable {
    let evento: ClubsEventoReunion
    let listo: (Bool) -> Void

    func makeCoordinator() -> Coordinador { Coordinador(listo) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let tienda = EKEventStore()
        let e = EKEvent(eventStore: tienda)
        e.title = evento.titulo
        e.location = evento.lugar
        e.startDate = evento.inicio
        e.endDate = evento.fin
        e.timeZone = TimeZone(identifier: evento.zona)
        e.notes = evento.notas
        let vc = EKEventEditViewController()
        vc.eventStore = tienda
        vc.event = e
        vc.editViewDelegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: EKEventEditViewController, context: Context) {}

    final class Coordinador: NSObject, EKEventEditViewDelegate {
        let listo: (Bool) -> Void
        init(_ listo: @escaping (Bool) -> Void) { self.listo = listo }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            listo(action == .saved)
        }
    }
}
