import SwiftUI
import UniformTypeIdentifiers

/// Modo guiado del Navegador de Alma: la tarjeta de datos (lo que Juan copia y pega) y el aviso «Te toca a ti» de la pausa
/// de privacidad. Las reglas están en NavegadorReglas.swift (se prueban solas); aquí solo se dibujan.

/// La tarjeta de datos: Alma pone ahí (mostrar_dato) lo que Juan tiene que escribir en la página, y con un toque se copia.
/// No depende de la llamada: si Alma cuelga, la tarjeta sigue igual hasta que Juan la cierra.
final class TarjetaDatos: ObservableObject {
    static let shared = TarjetaDatos()
    @Published private(set) var datos: [NavegadorReglas.Dato] = []
    @Published var plegada = false

    /// Pone un dato (o lo cambia si ya hay uno con esa etiqueta). Devuelve por qué no, si es privado.
    func mostrar(etiqueta: String, valor: String) -> String? {
        if let no = NavegadorReglas.rechazoDato(etiqueta: etiqueta, valor: valor) { return no }
        let d = NavegadorReglas.Dato(etiqueta: String(etiqueta.prefix(60)), valor: valor.trimmingCharacters(in: .whitespacesAndNewlines))
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                self.datos = NavegadorReglas.agregar(d, a: self.datos); self.plegada = false
            }
        }
        return nil
    }

    func cerrar() { withAnimation(.easeOut(duration: 0.2)) { datos = [] } }

    /// Se copia solo en este teléfono (no pasa a la Mac ni al iPad) y se borra del portapapeles en 10 minutos.
    static func copiar(_ valor: String) {
        UIPasteboard.general.setItems([[UTType.plainText.identifier: valor]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)])
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

struct TarjetaDatosVista: View {
    @ObservedObject var tarjeta = TarjetaDatos.shared
    @State private var copiado: String?

    var body: some View {
        AvisoTema { t in
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "doc.on.doc").font(.system(size: 12, weight: .semibold)).foregroundStyle(t.acento)
                    Text(tarjeta.plegada ? "Para copiar · \(tarjeta.datos.count)" : "Para copiar")
                        .font(Tema.letra(TemaReglas.nota, .seminegrita)).foregroundStyle(t.principal)
                    Spacer(minLength: 8)
                    Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { tarjeta.plegada.toggle() } } label: {
                        Image(systemName: tarjeta.plegada ? "chevron.down" : "chevron.up").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(t.suave).frame(width: 30, height: 30).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(tarjeta.plegada ? "Abrir la tarjeta" : "Plegar la tarjeta")
                    Button { tarjeta.cerrar() } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(t.suave).frame(width: 30, height: 30).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Cerrar la tarjeta para copiar")
                }
                .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 4)
                if !tarjeta.plegada {
                    ForEach(tarjeta.datos) { d in
                        Divider().overlay(t.suave.opacity(0.3))
                        Button {
                            TarjetaDatos.copiar(d.valor)
                            withAnimation(.easeOut(duration: 0.15)) { copiado = d.id }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if copiado == d.id { withAnimation { copiado = nil } } }
                        } label: {
                            HStack(alignment: .center, spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(d.etiqueta).font(Tema.letra(TemaReglas.etiqueta)).foregroundStyle(t.suave)
                                    Text(d.valor).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(t.principal)
                                        .lineLimit(3).multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 6)
                                // «Copiar»: tinte y borde coral con la letra del aviso (Hub: el CTA cálido); «Copiado», lleno
                                // (el coral lleno pasa a su coral de letra). Antes, letra coral sobre su tinte (2,2:1).
                                Text(copiado == d.id ? "Copiado" : "Copiar")
                                    .font(Tema.letra(TemaReglas.nota, .seminegrita))
                                    .foregroundStyle(copiado == d.id ? Tema.color(TemaReglas.tintaSobre(copiadoFondo)) : t.principal)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Capsule().fill(copiado == d.id ? Tema.color(copiadoFondo) : Color.almaCoral.opacity(0.12)))
                                    .overlay(Capsule().stroke(Color.almaCoral.opacity(copiado == d.id ? 0 : 0.7), lineWidth: 1))
                            }
                            .padding(.horizontal, 14).padding(.vertical, 9).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(d.etiqueta): \(d.valor). Toca para copiar")
                    }
                }
            }
        }
        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        .frame(maxWidth: 360)
        .padding(.horizontal, 12)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var copiadoFondo: UInt32 { TemaReglas.rellenoConLetra(TemaReglas.coral) }
}

/// Pausa de privacidad: arriba del navegador, «Te toca a ti» con un candado y «Listo». Mientras se ve, Alma no ve la página.
struct AvisoTeToca: View {
    var motivo: NavegadorReglas.Motivo?
    /// Un botón que toca Juan con su dedo en la pestaña prestada: «Eliminar · Ana».
    var boton = ""
    /// Dónde está, cómo es y qué no tocar (el pedido específico del Hub).
    var explica = ""
    @State private var abierta = false
    let listo: () -> Void
    /// El coral lleno no lleva letra: el aviso va en su coral de letra (Hub --color-attention-text) y la letra sale de
    /// tintaSobre. Antes, letra blanca sobre coral (2,7:1).
    private var fondo: UInt32 { TemaReglas.rellenoConLetra(TemaReglas.coral) }
    /// Se lee entera con un toque, ahí mismo: abrirla no sale de la página ni pierde el ingreso (InstruccionReglas).
    private var texto: InstruccionReglas.Texto {
        if let m = motivo { return InstruccionReglas.de(m.aviso, detalle: m == .clave || m == .codigo ? "Escríbelo tú: los agentes no miran. Si no ves dónde, se señala el campo por un momento." : "") }
        return InstruccionReglas.de(explica.isEmpty ? "Te toca a ti: " + boton : boton, detalle: explica + (explica.isEmpty ? "" : " ") + "Lo haces tú: los agentes no lo tocan. Al terminar, toca «Listo».")
    }
    var body: some View {
        AvisoTema(fondo: fondo) { t in
            HStack(spacing: 10) {
                Image(systemName: motivo == nil ? "hand.tap.fill" : motivo == .captcha ? "hand.raised.fill" : "lock.fill")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(t.principal)
                    .frame(width: 30, height: 30).background(Circle().fill(t.principal.opacity(0.22)))
                InstruccionLos4(texto: texto, tinta: t.principal, suave: t.principal, abierta: $abierta)
                Spacer(minLength: 4)
                if motivo != .captcha && motivo != .llave {   // la llave sigue al cerrar su cuadro (Hub, Decisión 104)
                    Button(action: listo) {
                        Text("Listo").font(Tema.letra(TemaReglas.nota, .negrita)).foregroundStyle(Tema.acento(TemaReglas.coral, sobre: TemaReglas.blanco))
                            .padding(.horizontal, 12).padding(.vertical, 7).background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(.plain).accessibilityLabel(motivo == nil ? "Listo: Los 4 siguen" : "Listo: Alma puede volver a ver la página")
                }
            }
            .padding(.leading, 10).padding(.trailing, 10).padding(.vertical, 8)
        }
        .shadow(color: .black.opacity(0.15), radius: 12, y: 5)
        .frame(maxWidth: 380)
        .padding(.horizontal, 12)
        .transition(.move(edge: .top).combined(with: .opacity))
        .accessibilityElement(children: .contain)
        .onChange(of: boton) { _, _ in abierta = false }
        .onChange(of: motivo) { _, _ in abierta = false }
    }
}
