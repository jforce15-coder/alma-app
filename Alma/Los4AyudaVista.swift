import SwiftUI
import WebKit

/// Los 4 desde el navegador (Juan, 17-dic-2026: «activar a los 4 fantásticos se puede hacer desde el navegador… botón en la
/// esquina superior derecha» y «que pregunten el tipo de ayuda, pero que sea una tarjeta inteligente»). El botón mira la
/// página (Los4AyudaReglas.sondeo: solo cuenta campos, pasos y texto; nunca lee lo escrito) y abre la Tarjeta de ayuda con
/// la opción que mejor cabe primero y marcada. El toque de Juan en su app es su canal; el Hub (cuatroPaginaPedir_) revisa
/// que no vayan claves ni tarjetas y Los 4 nunca envían ni pagan sin su sí. Decisión 079 (docs/decisiones/079-mapa-del-coordinador.md, Hub)
struct BotonLos4: View {
    let web: WKWebView
    @State private var senales: Los4AyudaReglas.Senales?
    @State private var mirando = false

    var body: some View {
        // La píldora de Los 4 (Una pieza por cosa, Hub Decisión 136): los 4 en pequeño y «Los 4», no un ícono de destellos.
        Button(action: mirar) {
            PildoraLos4()
        }
        .disabled(mirando)
        .accessibilityLabel("Pedirle ayuda a Los 4 en esta página")
        .sheet(item: Binding(get: { senales.map { Hoja(s: $0) } }, set: { if $0 == nil { senales = nil } })) { h in
            TarjetaLos4(url: Direcciones.limpia(web.url?.absoluteString ?? ""), titulo: Direcciones.texto(web.title ?? ""), senales: h.s)
                .presentationDetents([.medium, .large])
        }
    }

    private struct Hoja: Identifiable { let s: Los4AyudaReglas.Senales; var id: Int { 1 } }

    /// Mira la página con tope: si no contesta en 1,5 s, la tarjeta sale igual (con navegar primero).
    private func mirar() {
        mirando = true
        var listo = false
        let fin: (Los4AyudaReglas.Senales) -> Void = { s in
            guard !listo else { return }
            listo = true; mirando = false; senales = s
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { fin(Los4AyudaReglas.Senales()) }
        web.evaluateJavaScript(Los4AyudaReglas.sondeo) { r, _ in
            DispatchQueue.main.async { fin(Los4AyudaReglas.senales(r as? String)) }
        }
    }
}

/// La Tarjeta de ayuda: las opciones (la recomendada primero), lo que Juan les quiere decir y «Dárselo a Los 4».
struct TarjetaLos4: View {
    let url: String
    let titulo: String
    let senales: Los4AyudaReglas.Senales
    @Environment(\.dismiss) private var cerrar
    @State private var elegida: String?
    @State private var texto = ""
    @State private var enviando = false
    @State private var respuesta: (ok: Bool, frase: String)?
    /// La situación que Juan eligió en la fila de arriba (nil = la que la tarjeta leyó en la página).
    @State private var cambiada: Los4AyudaReglas.Situacion?

    private var situacion: Los4AyudaReglas.Situacion { cambiada ?? Los4AyudaReglas.situacion(senales) }
    private var opciones: [Los4AyudaReglas.Opcion] { Los4AyudaReglas.opciones(senales, situacion: situacion) }
    private var opcion: Los4AyudaReglas.Opcion? { opciones.first { $0.modo == (elegida ?? opciones.first?.modo) } }
    private var sitio: String { URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "") ?? "" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ChispaCuatro(rol: .coordinador, lado: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(situacion.frase).font(.system(size: 19, weight: .semibold))
                        Text(sitio).font(.system(size: 13)).foregroundStyle(Color.almaTinta.opacity(0.7)).lineLimit(1)
                    }
                }
                filaSituacion
                ForEach(opciones) { o in fila(o) }
                if let o = opcion, respuesta?.ok != true {
                    if o.pideTexto || !o.pista.isEmpty {
                        TextField(o.pista, text: $texto, axis: .vertical)
                            .lineLimit(1...4)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.almaBorde, lineWidth: 1))
                    }
                    if senales.secretos > 0 {
                        Text("Contraseñas, códigos y tarjeta los escribes tú: Los 4 no los tocan.").font(.system(size: 12))
                            .foregroundStyle(Color.almaTinta.opacity(0.75))
                    }
                    Button { dar(o) } label: {
                        Text(enviando ? "Dándoselo…" : "Dárselo a Los 4").font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity).frame(height: 44)
                    }
                    .buttonStyle(.borderedProminent).tint(Tema.color(TemaReglas.rellenoConLetra(TemaReglas.coral)))
                    .disabled(enviando || Los4AyudaReglas.pedido(o, url: url, titulo: titulo, texto: texto) == nil)
                }
                if let r = respuesta {
                    Text(r.frase).font(.system(size: 14, weight: .medium))
                        .foregroundStyle(r.ok ? Color.almaTinta : Color(red: 0.69, green: 0.23, blue: 0.18))
                    if r.ok { Button("Listo") { cerrar() }.buttonStyle(.bordered).tint(Color.almaTinta) }
                }
                Text("Nada se envía ni se paga sin tu sí.").font(.system(size: 12)).foregroundStyle(Color.almaTinta.opacity(0.7))
            }
            .padding(18)
        }
        .foregroundStyle(Color.almaTinta)
        .background(Color.almaFondo.ignoresSafeArea())
        .environment(\.colorScheme, .light)
    }

    /// «¿No es eso?»: Juan cambia la situación si la tarjeta no la leyó bien y las opciones cambian con ella.
    private var filaSituacion: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Los4AyudaReglas.Situacion.allCases) { x in
                    let si = x == situacion
                    Button { cambiada = x; elegida = nil; respuesta = nil } label: {
                        Text(x.nombre).font(.system(size: 13, weight: si ? .semibold : .regular))
                            .padding(.horizontal, 11).frame(minHeight: 32)
                            .background(Capsule().fill(si ? Color.almaCoral.opacity(0.18) : Color.white.opacity(0.7)))
                            .overlay(Capsule().stroke(si ? Color.almaCoral.opacity(0.6) : Color.almaBorde, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Situación: " + x.nombre)
                    .accessibilityAddTraits(si ? .isSelected : [])
                }
            }
        }
    }

    private func fila(_ o: Los4AyudaReglas.Opcion) -> some View {
        let si = o.modo == opcion?.modo
        return Button { elegida = o.modo; respuesta = nil } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: si ? "largecircle.fill.circle" : "circle").font(.system(size: 18))
                    .foregroundStyle(si ? Color.almaCoral : Color.almaTinta.opacity(0.4))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(o.titulo).font(.system(size: 15, weight: .semibold))
                        if o.recomendada {
                            Text("Recomendada").font(.system(size: 11, weight: .semibold)).padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Capsule().fill(Color.almaCoral.opacity(0.18)))
                        }
                    }
                    Text(o.detalle).font(.system(size: 13)).foregroundStyle(Color.almaTinta.opacity(0.75)).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(si ? 1 : 0.7)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(si ? Color.almaCoral.opacity(0.6) : Color.almaBorde, lineWidth: si ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(si ? .isSelected : [])
    }

    private func dar(_ o: Los4AyudaReglas.Opcion) {
        guard let p = Los4AyudaReglas.pedido(o, url: url, titulo: titulo, texto: texto) else {
            respuesta = (false, Los4AyudaReglas.pareceSecreto(texto) ? "Eso parece una clave o una tarjeta: escríbelo tú en la página." : "Dime qué buscas o qué quieres que hagan.")
            return
        }
        enviando = true
        SesionesAgentes.shared.pedirDesdePagina(p) { ok, frase in
            enviando = false
            respuesta = (ok, frase)
        }
    }
}
