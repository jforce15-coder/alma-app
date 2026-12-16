import SwiftUI
import UIKit
import WebKit

/// La pantalla Sala (Juan, 15-dic-2026: «que se vea en pantalla completa»): la Sala de Alma del Hub a pantalla completa, sin
/// barras ni hora (las reglas: SalaReglas.swift). La abre ContentView con .abrirSala: alma://sala?s=…, el Compartir de iOS
/// (alma://abrir?u=…) o una página de la app que va a hub.spacioam.com/sala (Navegador.decidir).
///   · La página sabe que está aquí por el agente («AlmaSala»): sin la hora, la isla de Alma crece con la nota adentro encima
///     de la isla del iPhone (Decisión 061 del Hub) y «Salir» le avisa a la app por «sala», que cierra la pantalla.
///   · Video y audio en la página, sin pantalla completa de iOS y sin toque previo; cámara y micrófono solo para la Sala del Hub.
///   · El WKWebView es el de PaginaCompleta.swift (el mismo de las apps aparte que son una página del Hub, Decisión 065 del
///     Hub); aquí solo van las reglas de la Sala (SalaReglas) y lo que la página le dice a la app por «sala».
///   · En la entrada (antes de unirse) hay un botón chico para cerrar; en la llamada no se ve nada de la app.
extension Notification.Name {
    /// Abre la pantalla Sala; userInfo["url"] es la dirección de la Sala (SalaReglas.desdeEnlace).
    static let abrirSala = Notification.Name("alma.sala.abrir")
}

struct SalaVista: View {
    let direccion: URL
    @Environment(\.dismiss) private var cerrar
    @State private var enLlamada = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0x0E / 255, green: 0x0E / 255, blue: 0x0D / 255).ignoresSafeArea()
            PaginaCompleta(direccion: direccion, reglas: SalaVista.reglas, alMensaje: { cuerpo in
                switch SalaReglas.mensaje(cuerpo) {
                case .salir: cerrar()
                case .entrada: enLlamada = false
                case .enLlamada: enLlamada = true
                case .otro: break
                }
            })
            .ignoresSafeArea()
            if !enLlamada {
                Button { cerrar() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }
                .accessibilityLabel("Cerrar la Sala")
                .padding(.leading, 16)
                .padding(.top, 8)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: enLlamada)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }

    /// Las reglas de la Sala para la página completa: todo sale de SalaReglas. Se queda en la Sala; lo demás, fuera (Safari u
    /// otra app); la cámara y el micrófono, solo para la Sala del Hub; el prompt() pide un enlace (Canva).
    static var reglas: PaginaCompleta.Reglas {
        PaginaCompleta.Reglas(
            agente: SalaReglas.agente,
            mensajes: SalaReglas.mensajes,
            dominio: SalaReglas.dominio,
            navegacion: { u, principal in SalaReglas.navegacion(u, principal: principal) == .sigue ? .sigue : .fuera },
            concedeMedios: { protocolo, host, principal, _ in SalaReglas.concedeMedios(protocolo: protocolo, host: host, principal: principal) },
            tecladoDePregunta: .URL)
    }
}
