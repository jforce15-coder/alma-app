import SwiftUI
import UIKit

extension Notification.Name {
    /// Ajustes → Música → «Spotify en la app» (Puente: accion "spotify") o alma://spotify.
    static let abrirSpotify = Notification.Name("alma.spotify.abrir")
}

/// Ajustes → Música → Spotify en la app (SpotifyAlma.swift, Juan, 24-nov-2026): qué suena, los mandos y el estado de la
/// conexión. Sin Client ID, los pasos para registrar a Alma en Spotify (con lo que hay que copiar) y dónde pegarlo.
struct SpotifyVista: View {
    @ObservedObject private var s = SpotifyAlma.shared
    @Environment(\.dismiss) private var cerrar
    @State private var pegado = SpotifyAlma.shared.clientIDPegado
    @State private var copiado: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Etiqueta("Alma · Ajustes · Música")
                            Spacer()
                            Button { cerrar() } label: {
                                Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                                    .background(Circle().fill(Tinta.tinta.opacity(0.06)))
                            }.buttonStyle(.plain).accessibilityLabel("Cerrar")
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Spotify")
                            Text("en la app").italic()
                        }.font(Tipo.serif(44)).lineSpacing(-4).accessibilityAddTraits(.isHeader)
                        Text("Alma se conecta a Spotify en este iPhone: sabe si suena, la pausa o la sigue, y si ella la pausó, la retoma cuando termina de hablar. Si Spotify se durmió y el Hub ya no lo ve, la retoma desde aquí.")
                            .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                    }
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
                }
                Section {
                    Label(SpotifyReglas.texto(s.estado), systemImage: s.estado == .conectado ? "checkmark.circle.fill" : "music.note")
                        .font(Tipo.sans(14, .medium))
                    if let a = s.aviso { Text(a).font(Tipo.sans(12)).foregroundStyle(.red) }
                    if let u = s.ultimo { Text(u).font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
                } header: { Text("Estado").font(Tipo.sans(12, .medium)) }
                if s.estado == .conectado { suena }
                if s.estado == .sinConfigurar || s.estado == .sinPermiso { pasos }
                if s.estado == .desconectado || s.estado == .conectando {
                    Section {
                        Button { s.quizaConectar(forzado: true) } label: {
                            Label("Conectar ahora", systemImage: "arrow.triangle.2.circlepath").font(Tipo.sans(15, .medium))
                        }.foregroundStyle(Tinta.peach).disabled(s.estado == .conectando)
                    } footer: { Text("Spotify tiene que estar abierto (sonando o recién usado) para que Alma se conecte.").font(Tipo.sans(11)) }
                }
                clientIDSeccion
                if s.estado != .sinConfigurar && s.estado != .sinPermiso {
                    Section {
                        Button("Olvidar Spotify en este iPhone", role: .destructive) { s.olvidar() }.font(Tipo.sans(14))
                    } footer: { Text("Para quitarle el permiso del todo: spotify.com/account/apps.").font(Tipo.sans(11)) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(FondoAtardecer())
            .foregroundStyle(Tinta.tinta)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { s.arrancar(); s.quizaConectar() }
        }
        .tint(Tinta.peach)
    }

    /// Qué suena: portada, canción, artista y los mandos.
    private var suena: some View {
        Section {
            HStack(spacing: 14) {
                Group {
                    if let p = s.portada { Image(uiImage: p).resizable().scaledToFill() }
                    else { Image(systemName: "music.note").font(.system(size: 26)).foregroundStyle(Tinta.suave) }
                }
                .frame(width: 72, height: 72).background(Tinta.tinta.opacity(0.06)).clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.cancion.isEmpty ? "Nada sonando" : s.cancion).font(Tipo.sans(15, .medium)).lineLimit(2)
                    if !s.artista.isEmpty { Text(s.artista).font(Tipo.sans(13)).foregroundStyle(Tinta.suave).lineLimit(1) }
                    Text(s.enPausa ? "En pausa" : "Sonando").font(Tipo.sans(11)).foregroundStyle(Tinta.suave)
                }
            }
            HStack {
                Spacer()
                Button { s.anterior() } label: { Image(systemName: "backward.fill").font(.system(size: 22)).frame(width: 56, height: 48) }
                    .accessibilityLabel("Anterior")
                Button { s.alternar() } label: { Image(systemName: s.enPausa ? "play.circle.fill" : "pause.circle.fill").font(.system(size: 44)).frame(width: 72, height: 56) }
                    .accessibilityLabel(s.enPausa ? "Seguir" : "Pausar")
                Button { s.siguiente() } label: { Image(systemName: "forward.fill").font(.system(size: 22)).frame(width: 56, height: 48) }
                    .accessibilityLabel("Siguiente")
                Spacer()
            }
            .buttonStyle(.plain).foregroundStyle(Tinta.peach)
        } header: { Text("Suena en este iPhone").font(Tipo.sans(12, .medium)) }
    }

    /// Los pasos para registrar a Alma en Spotify (una sola vez, en la compu o en el teléfono).
    private var pasos: some View {
        Section {
            if s.estado == .sinConfigurar {
                paso(1, "Abre developer.spotify.com/dashboard con tu cuenta de Spotify y entra a la app que ya usa Alma para poner música (o crea una).")
                paso(2, "En Settings → Edit, en «Redirect URIs» agrega:")
                copiar(SpotifyReglas.redirect)
                paso(3, "En «Which API/SDKs are you planning to use?» marca iOS y, en «iOS app bundles», agrega:")
                copiar(SpotifyReglas.bundle)
                paso(4, "Guarda. Alma toma el Client ID del Hub sola; si no aparece en un minuto, cópialo de esa página y pégalo abajo.")
                Link(destination: URL(string: SpotifyReglas.panel)!) {
                    Label("Abrir el panel de Spotify", systemImage: "arrow.up.right.square").font(Tipo.sans(15, .medium))
                }
            } else {
                Text("Spotify se abre, te pide permiso una vez y sigue lo último que sonaba. Después vuelves aquí solo.")
                    .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                Button { s.pedirPermiso() } label: {
                    Label("Conectar Spotify", systemImage: "link").font(Tipo.sans(15, .medium))
                }.foregroundStyle(Tinta.peach)
            }
        } header: { Text(s.estado == .sinConfigurar ? "Conectar Spotify · una sola vez" : "Conectar Spotify").font(Tipo.sans(12, .medium)) } footer: {
            Text("Hace falta Spotify Premium y la app de Spotify en este iPhone. Mientras no esté conectado, Alma funciona igual que siempre.")
                .font(Tipo.sans(11))
        }
    }

    private var clientIDSeccion: some View {
        Section {
            TextField("Client ID (32 letras y números)", text: $pegado)
                .textInputAutocapitalization(.never).autocorrectionDisabled().font(Tipo.sans(14))
            Button("Guardar") { if s.guardarClientID(pegado) { pegado = SpotifyAlma.shared.clientIDPegado } }
                .font(Tipo.sans(15, .medium)).foregroundStyle(Tinta.peach)
        } header: { Text("Client ID").font(Tipo.sans(12, .medium)) } footer: {
            Text(s.clientID == nil ? "Vacío: Alma usa el del Hub en cuanto esté." : "En uso: " + String((s.clientID ?? "").prefix(6)) + "… Déjalo vacío para usar el del Hub.")
                .font(Tipo.sans(11))
        }
    }

    private func paso(_ n: Int, _ t: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(Tipo.sans(13, .medium)).frame(width: 22, height: 22).background(Circle().fill(Tinta.peach.opacity(0.18)))
            Text(t).font(Tipo.sans(13))
        }
    }

    private func copiar(_ t: String) -> some View {
        Button {
            UIPasteboard.general.string = t; copiado = t
        } label: {
            HStack {
                Text(t).font(.system(size: 14, design: .monospaced))
                Spacer()
                Image(systemName: copiado == t ? "checkmark" : "doc.on.doc")
            }
        }.foregroundStyle(Tinta.tinta).accessibilityLabel("Copiar " + t)
    }
}
