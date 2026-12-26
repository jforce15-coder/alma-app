import SwiftUI
import WebKit

/// La pantalla de las Sesiones de los 4 (Juan, 12-dic-2026; banco en Alma › Pruebas), con el diseño de Lo que pienso
/// (Juan, 17-dic-2026: «las burbujas flotando y el background de la pantalla de inicio de fondo»):
/// · El fondo es el del inicio, que queda detrás, velado como en Lo que pienso (FondoLos4); si Los 4 se abrieron desde otra
///   página, el cielo de la fase que dijo el inicio (GiroPagina.cielo).
/// · El Mapa del Coordinador (Hub Decisión 079; Juan eligió «C · Carril» el 14-dic-2026) en burbujas (Los4MapaVista): el
///   Coordinador arriba y el Buscador, el Navegador y el Revisor con las miniaturas de sus páginas. Un toque abre esa
///   pestaña a pantalla completa y se vuelve con la flecha, deslizando hacia arriba o con el botón de minimizar.
/// · Dentro de una pestaña: la barra de direcciones (Juan escribe y navega él: «Navegar a mano», el agente espera) y el
///   micrófono (la «Corrección de Juan»: lo dicho llega a ese agente y, si nombra un sitio, la pestaña va ahí). El
///   Coordinador, que no navega, muestra lo que reparte y lo que juntó, y también se le habla.
/// · «Te toca a ti» (pantalla privada): Juan lo hace en la pestaña y toca «Listo». «¿Borro…?»: Sí o No de Juan. Un pago:
///   qué, cuánto y dónde; con la Tarjeta de Alma, Sí o No; sin ella, Juan paga él.
struct SesionesVista: View {
    /// Lo de atrás es el inicio (ContentView: nav.enInicio): se ve su cielo, velado.
    var inicioDetras = true
    @ObservedObject private var agentes = SesionesAgentes.shared
    @ObservedObject private var giro = GiroPagina.shared
    @ObservedObject private var dictado = DictadoLos4.shared
    @Environment(\.dismiss) private var cerrar
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var abierta: SesionesReglas.Rol?
    @State private var arrastre: CGFloat = 0
    @State private var borrar: SesionesReglas.Rol?
    @State private var vaciar = false
    @State private var parar = false              // «Parar» a Los 4 (pide confirmación)
    @State private var paro: String?              // lo que dijo el Hub al parar
    @State private var nota: String?              // lo que pasó con la voz, la barra o la compra
    @State private var bandeja = Bandeja.shared.archivos.count
    private let esPad = UIDevice.current.userInterfaceIdiom == .pad
    /// Las miniaturas se renuevan mientras la pantalla está a la vista (PestanaAgente.fotografiar; la de cada página nueva
    /// sale sola al terminar de cargar).
    private let fotos = Timer.publish(every: 5, on: .main, in: .common).autoconnect()
    private typealias P = Los4PantallaReglas

    var body: some View {
        ZStack {
            FondoLos4(inicioDetras: inicioDetras, cielo: giro.cielo)
            if let rol = abierta { completa(rol) } else {
                VStack(spacing: 6) {
                    arriba.padding(.horizontal, 16)
                    Los4MapaVista(vista: agentes.vista, esPad: esPad, abrir: abrir)
                }
            }
        }
        // El teclado sube encima: la página no se encoge y WebKit deja el campo a la vista él solo (EntrarReglas).
        .ignoresSafeArea(.keyboard)
        .presentationBackground(.clear)
        .onAppear { agentes.refrescar(); TeToca.shared.panelAbierto = true; fotografiar() }
        .onDisappear {
            for t in agentes.pestanas.values where t.lugar == .completa { t.ir(.tarjeta) }
            for r in agentes.aMano { agentes.mano(r, false, url: sitioURL(r)) }   // Juan se fue: su agente sigue
            dictado.cancelar()
            TeToca.shared.panelAbierto = false   // «Te toca a ti» vuelve a salir como ventanita fuera de esta pantalla
        }
        .onReceive(fotos) { _ in fotografiar() }
        .onReceive(NotificationCenter.default.publisher(for: Bandeja.cambio)) { _ in bandeja = Bandeja.shared.archivos.count }
        .confirmationDialog("¿Borrar la sesión de las pestañas?", isPresented: Binding(get: { borrar != nil }, set: { if !$0 { borrar = nil } }), titleVisibility: .visible) {
            Button("Borrar la sesión", role: .destructive) { if let r = borrar { agentes.pestana(r)?.borrarSesion {} }; borrar = nil }
        } message: { Text("Las pestañas de Alma comparten la sesión: se olvidan los inicios de sesión de todas (tendrás que volver a entrar una vez).") }
        .confirmationDialog("¿Vaciar la bandeja del aparato?", isPresented: $vaciar, titleVisibility: .visible) {
            Button("Vaciar bandeja", role: .destructive) { Bandeja.shared.vaciar() }
        } message: { Text("Se borran los archivos que bajaron las pestañas (se vacía sola a las 24 h).") }
        .confirmationDialog(Los4ToqueReglas.pararTitulo, isPresented: $parar, titleVisibility: .visible) {
            Button("Parar a Los 4", role: .destructive) { agentes.parar { _, frase in paro = frase } }
        } message: { Text(Los4ToqueReglas.pararMensaje) }
    }

    private func fotografiar() { for t in agentes.pestanas.values { t.fotografiar() } }
    /// Al soltar la pestaña al Hub solo va el sitio, nunca la dirección completa.
    private func sitioURL(_ r: SesionesReglas.Rol) -> String {
        let s = P.sitio(agentes.pestanas[r]?.direccion ?? "")
        return s.isEmpty ? "" : "https://" + s
    }

    // MARK: - Arriba: el título de Lo que pienso, Parar y la bandeja

    private var arriba: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                BotonCirculoLos4(icono: "chevron.left") { cerrar() }.accessibilityLabel("Cerrar Los 4")
                Spacer()
                // «Parar» siempre a la vista mientras Los 4 trabajan (Find by ALMA; Los4ToqueReglas.puedeParar).
                if Los4ToqueReglas.puedeParar(agentes.vista) {
                    Button { paro = nil; parar = true } label: {
                        Text("PARAR").font(Los4Estilo.letra(11, .semibold)).kerning(1.6).foregroundStyle(.white)
                            .padding(.horizontal, 16).frame(height: 40).background(Capsule().fill(Color.white.opacity(0.18)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 0.5))
                    }
                    .accessibilityLabel("Parar a Los 4")
                }
                if bandeja > 0 {
                    Button { vaciar = true } label: {
                        Label("\(bandeja)", systemImage: "tray.full").font(Los4Estilo.letra(13, .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 14).frame(height: 40).background(Capsule().fill(Color.white.opacity(0.18)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 0.5))
                    }
                    .accessibilityLabel("Bandeja del aparato: \(bandeja) archivos")
                }
            }
            Text("Los 4").font(Los4Estilo.titulo(esPad ? 46 : 40)).foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            Text((paro ?? SesionesReglas.textoConexion(agentes.conexion, trabajando: agentes.vista["trabajando"] as? String ?? "", error: agentes.errorHub)).uppercased())
                .font(Los4Estilo.letra(10, .semibold)).kerning(1.8).foregroundStyle(Color.white.opacity(0.8))
                .multilineTextAlignment(.center).lineLimit(2)
        }
        .padding(.top, 6).padding(.bottom, 4)
    }

    private func abrir(_ rol: SesionesReglas.Rol) {
        if leToca(rol) { TeToca.shared.abrir(rol); return }   // le toca a Juan: directo a la página grande, sin paso intermedio
        agentes.pestana(rol)?.ir(.completa)   // la pestaña viva pasa a la pantalla completa (y solo ahí se toca)
        nota = nil
        withAnimation(quieto ? nil : .spring(response: 0.38, dampingFraction: 0.86)) { arrastre = 0; abierta = rol }
    }
    private func leToca(_ rol: SesionesReglas.Rol) -> Bool { !rol.pasos.isEmpty && pausaTexto(rol, datos(rol)) != nil }
    /// Le tocó mientras miraba esta pestaña: pasa sola a la página grande, salvo que ya la esté usando.
    private func aLaGrande(_ rol: SesionesReglas.Rol) {
        guard abierta == rol, leToca(rol), !agentes.aMano.contains(rol), agentes.pestanas[rol]?.enSusManos != true else { return }
        abierta = nil; arrastre = 0
        TeToca.shared.abrir(rol)
    }
    private func minimizar() {
        if let r = abierta {
            agentes.pestanas[r]?.ir(.tarjeta)
            if agentes.aMano.contains(r) { agentes.mano(r, false, url: sitioURL(r)) }
        }
        dictado.cancelar()
        nota = nil
        fotografiar()
        withAnimation(quieto ? nil : .spring(response: 0.38, dampingFraction: 0.86)) { abierta = nil; arrastre = 0 }
    }

    private func datos(_ rol: SesionesReglas.Rol) -> [String: Any] {
        ((agentes.vista["agentes"] as? [[String: Any]]) ?? []).first { ($0["rol"] as? String) == rol.rawValue } ?? [:]
    }

    /// Su color (para teñir su tarjeta); a él se lo dibuja con PiezaLos4 (Hub Decisión 136).
    private func color(_ rol: SesionesReglas.Rol) -> Color { rol.color }

    // MARK: - La voz y la barra (Navegar a mano y la Corrección de Juan)

    /// La barra: Juan navega él. El agente espera (Hub op mano) hasta «Que siga» o hasta salir de la pestaña.
    private func navegarAMano(_ rol: SesionesReglas.Rol, _ tab: PestanaAgente, _ texto: String) {
        guard let u = P.direccion(texto, pareceSecreto: Los4AyudaReglas.pareceSecreto) else {
            if Los4AyudaReglas.pareceSecreto(texto) { nota = P.fraseSecreto }
            return
        }
        nota = nil
        agentes.mano(rol, true)
        tab.navegar(u, por: .juan)
    }

    /// El micrófono: lo dicho llega a ese agente como Corrección de Juan; si nombra un sitio, la pestaña va ahí ya.
    private func voz(_ rol: SesionesReglas.Rol) {
        dictado.alternar(rol, listo: { dicho in
            let z = P.voz(dicho, conPestana: !rol.pasos.isEmpty, pareceSecreto: Los4AyudaReglas.pareceSecreto)
            if z.secreto { nota = P.fraseSecreto; return }
            if let u = z.ir, let tab = agentes.pestanas[rol] { tab.navegar(u, por: .juan) }
            guard let c = z.corregir else { return }
            nota = "«" + c + "»"
            agentes.corregir(rol, c) { _, frase in nota = "«" + c + "» · " + frase }
        }, nota: { n in nota = n })
    }

    // MARK: - La historia del agente

    /// La historia del agente (Juan, 13-dic-2026): arriba una sola fila «Ahora» (necesita tu sí · te toca · lo que hace ·
    /// libre) y debajo «Lo que hizo», del más nuevo al más viejo, con la hora de reloj y la marca «Último» en el primero,
    /// unidos por una línea de puntos. Las reglas: SesionesReglas.ahora y SesionesReglas.lineaDeTiempo (las mismas de Los 4).
    private func historia(_ rol: SesionesReglas.Rol, _ d: [String: Any]) -> some View {
        let h = SesionesReglas.hist(d["hist"])
        let ultimoTs = max(h.map { $0.ts }.max() ?? 0, ((d["ultimo"] as? [String: Any])?["ts"] as? NSNumber)?.doubleValue ?? 0)
        let ahora = SesionesReglas.ahora(pide: (d["pide"] as? [String: Any]).map { $0["que"] as? String ?? "" },
                                         pausa: pausaTexto(rol, d), paso: d["paso"] as? String ?? "",
                                         trabajando: (d["estado"] as? String) == "trabajando" || (d["corriendo"] as? Bool) == true,
                                         ultimo: ultimoTs > 0 ? ultimoTs : nil)
        let filas = Array(SesionesReglas.lineaDeTiempo(h).prefix(esPad ? 5 : 3))
        let letra: CGFloat = 13
        return VStack(alignment: .leading, spacing: 8) {
            FilaAhoraVista(fila: ahora, rol: rol, color: color(rol), letra: letra + 1)
                .accessibilitySortPriority(2)   // la fila Ahora se lee primero
            VStack(alignment: .leading, spacing: 0) {
                Text(SesionesReglas.tituloHistoria.uppercased()).font(Los4Estilo.letra(10, .semibold)).kerning(1.6)
                    .foregroundStyle(Los4Estilo.suave).padding(.bottom, 3)
                    .accessibilityAddTraits(.isHeader)
                if filas.isEmpty {
                    Text(SesionesReglas.sinHistoria).font(.system(size: letra)).foregroundStyle(Color.almaTinta.opacity(0.5))
                }
                ForEach(Array(filas.enumerated()), id: \.offset) { i, f in
                    FilaHecha(paso: f, arriba: i > 0, abajo: i < filas.count - 1, letra: letra)
                }
            }
            .accessibilityElement(children: .contain)
        }
        .modifier(Burbuja(borde: nil))
    }

    /// El aviso de «te toca a ti»: el del Hub o, si no, lo que ve la pestaña de este aparato, con la frase del modo enfoque
    /// (EnfoqueReglas.frase: la misma del Hub y de Safari).
    private func pausaTexto(_ rol: SesionesReglas.Rol, _ d: [String: Any]) -> String? {
        let tab = agentes.pestanas[rol]
        if let b = TeToca.boton(tab?.toca, d["pausa"] as? [String: Any]) { return (b.isEmpty ? "El botón marcado en la página" : b) + ". Tócalo tú y, al terminar, toca «Listo»." }
        let local = (tab?.privada?.rawValue ?? tab?.deJuan).flatMap(EnfoqueReglas.Motivo.init(rawValue:))
            .map { EnfoqueReglas.frase($0, sitio: SesionesReglas.sitio(tab?.direccion ?? "")) + "." }
        return (d["pausa"] as? [String: Any])?["aviso"] as? String ?? local
    }

    /// «Te toca a ti», «¿Borro…?» y el pago encima de la pestaña.
    @ViewBuilder
    private func avisos(_ rol: SesionesReglas.Rol, _ d: [String: Any]) -> some View {
        let pausa = pausaTexto(rol, d)
        let pide = d["pide"] as? [String: Any]
        let pago = P.pago(d)
        VStack {
            Spacer()
            if let pago {
                aviso(color: .almaCoral) {
                    Text("Necesita tu sí para pagar").font(.system(size: 14, weight: .semibold))
                    Text(P.detallePago(pago)).font(.system(size: 13))
                    if pago.tarjeta {
                        CompraBotones(si: { compra(rol, true) }, no: { compra(rol, false) })
                    } else {
                        Text("Los agentes nunca pagan: si quieres, págalo tú en esta pestaña.").font(.system(size: 13))
                    }
                }
            } else if let pausa {
                aviso(color: .almaCoral) {
                    Text("Te toca a ti").font(.system(size: 14, weight: .semibold))
                    Text(pausa + (TeToca.boton(agentes.pestanas[rol]?.toca, d["pausa"] as? [String: Any]) == nil ? " Los agentes no miran." : "")).font(.system(size: 13))
                    HStack(spacing: 10) {
                        Button("Listo, sigue") { agentes.listo(rol) }.buttonStyle(.borderedProminent).tint(Tema.color(TemaReglas.rellenoConLetra(TemaReglas.coral)))
                        if agentes.pestanas[rol] != nil {
                            Button("Pantalla completa") { abierta = nil; arrastre = 0; TeToca.shared.abrir(rol) }.buttonStyle(.bordered).tint(.almaTinta)
                        }
                    }
                }
            } else if let pide {
                let n = { (k: String) in (pide[k] as? NSNumber)?.intValue ?? 0 }
                aviso(color: color(rol)) {
                    Text("¿Le doy permiso?").font(.system(size: 14, weight: .semibold))
                    // Lo que vio la app (el botón y su fila, o la ruta), y aparte lo que dice el agente (Hub, Decisión 189).
                    Text(pide["que"] as? String ?? "").font(.system(size: 13, weight: .medium))
                    if let dice = pide["anuncio"] as? String, !dice.isEmpty { Text(dice).font(.system(size: 13)).opacity(0.8) }
                    if n("borrar") > 0 { Text("Borra \(n("borrar")) viejas · ya quedaron \(n("nuevas")) nuevas").font(.system(size: 13, weight: .medium)) }
                    PermisoBotones(si: { agentes.permiso(rol, si: true) }, no: { agentes.permiso(rol, si: false) })
                }
            }
        }
        .padding(8)
    }
    private func compra(_ rol: SesionesReglas.Rol, _ si: Bool) {
        agentes.compra(rol, si: si) { error in nota = error }
    }
    private func aviso<C: View>(color: Color, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6, content: c)
            .foregroundStyle(Color.almaTinta)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.96)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(color.opacity(0.7), lineWidth: 1.5))
            // Fondo claro fijo: con el iPhone en modo oscuro el vidrio del sistema se oscurecía y la letra tinta no se leía
            // (Juan, 13-dic-2026: «no logra leer el permiso»).
            .environment(\.colorScheme, .light)
    }

    /// «Navegas tú»: Juan tiene la pestaña; el agente espera hasta que la suelte.
    private func manoBanda(_ rol: SesionesReglas.Rol) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.point.up.left.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(color(rol))
            VStack(alignment: .leading, spacing: 1) {
                Text("Navegas tú").font(Los4Estilo.letra(13.5, .semibold))
                Text("El \(rol.nombre) espera hasta que se la sueltes.").font(Los4Estilo.letra(12, .medium)).foregroundStyle(Los4Estilo.suave)
            }
            Spacer(minLength: 4)
            Button { agentes.mano(rol, false, url: sitioURL(rol)) } label: {
                Text("Que siga").font(Los4Estilo.letra(13, .semibold)).foregroundStyle(.white).fixedSize()
                    .padding(.horizontal, 14).frame(height: 36).background(Capsule().fill(Color.almaTinta))
            }
            .accessibilityLabel("Que siga el \(rol.nombre)")
        }
        .foregroundStyle(Color.almaTinta)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(color(rol).opacity(0.7), lineWidth: 1.5))
        .environment(\.colorScheme, .light)
        .padding(8)
    }

    // MARK: - A pantalla completa

    private func completa(_ rol: SesionesReglas.Rol) -> some View {
        let d = datos(rol)
        let tab = agentes.pestana(rol)
        let mano = agentes.aMano.contains(rol) || (d["mano"] as? Bool) == true
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                BotonCirculoLos4(icono: "chevron.left") { minimizar() }.accessibilityLabel("Volver a Los 4")
                HStack(spacing: 10) {
                    ChispaCuatro(rol: rol, lado: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(rol.nombre).font(Los4Estilo.letra(15, .semibold)).lineLimit(1)
                        Text(Los4MapaReglas.ahora(d.isEmpty ? nil : d)).font(Los4Estilo.letra(11.5, .medium)).foregroundStyle(Los4Estilo.suave).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    ChipLos4(chip: P.chip(d.isEmpty ? nil : d))
                }
                .foregroundStyle(Color.almaTinta)
                .padding(.horizontal, 12).frame(height: 52)
                .background(Capsule().fill(Color(red: 0xFA / 255, green: 0xF8 / 255, blue: 0xF6 / 255).opacity(0.92)))
                .environment(\.colorScheme, .light)
                if tab != nil || SesionesReglas.puedeReiniciar(rol, estado: d["estado"] as? String ?? "") {
                    Menu {
                        // «Reiniciar» (Hub Decisión 083): guarda lo que tenía, su pestaña va a la Base y su carril queda libre.
                        if SesionesReglas.puedeReiniciar(rol, estado: d["estado"] as? String ?? "") {
                            Button("Reiniciar a \(rol.nombre)") { agentes.reiniciar(rol) }
                        }
                        if tab != nil { Button("Borrar la sesión", role: .destructive) { borrar = rol } }
                    } label: { BotonCirculoLos4.cara(icono: "ellipsis") }
                    .accessibilityLabel("Más")
                }
            }
            if let tab {
                BarraPestana(tab: tab, escuchando: dictado.escuchando && dictado.rol == rol,
                             ir: { navegarAMano(rol, tab, $0) }, voz: { voz(rol) })
                ZStack {
                    PestanaViva(tab: tab, lugar: .completa).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .onAppear { tab.recuperar(hub: d["url"] as? String) }
                    VStack(spacing: 0) {
                        avisos(rol, d)
                        if mano { manoBanda(rol) }
                    }
                }
                .shadow(color: Color.black.opacity(0.25), radius: 18, y: 10)
            } else {
                ZStack {
                    resumenCoordinador
                    avisos(rol, d)
                }
                botonVoz(rol)
            }
            if let t = notaVisible(rol) {
                Text(t).font(Los4Estilo.letra(12.5, .medium)).foregroundStyle(Color.almaTinta).lineLimit(3)
                    .padding(.horizontal, 14).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.94)))
                    .environment(\.colorScheme, .light)
                    .onTapGesture { nota = nil }
                    .accessibilityAddTraits(.updatesFrequently)
            }
            historia(rol, d)
            // La agarradera: deslizar hacia arriba minimiza (como el selector de apps).
            Capsule().fill(Color.white.opacity(0.5)).frame(width: 120, height: 5).padding(.vertical, 6)
                .frame(maxWidth: .infinity).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 8)
                    .onChanged { v in arrastre = min(0, v.translation.height) }
                    .onEnded { v in
                        let vel = v.predictedEndTranslation.height - v.translation.height
                        if SesionesReglas.minimiza(arrastre: Double(v.translation.height), velocidad: Double(vel) * 4) { minimizar() }
                        else { withAnimation(.spring()) { arrastre = 0 } }
                    })
                .accessibilityLabel("Desliza hacia arriba para minimizar")
        }
        .padding(.horizontal, 16).padding(.top, 8)
        .frame(maxWidth: esPad ? 900 : .infinity)
        .scaleEffect(1 + max(-0.12, arrastre / 1500), anchor: .bottom)
        .offset(y: arrastre / 3)
        .transition(.scale(scale: 0.86).combined(with: .opacity))
        .onChange(of: leToca(rol)) { _, si in if si { aLaGrande(rol) } }
    }

    /// Lo que se oye mientras escucha; si no, lo último que pasó.
    private func notaVisible(_ rol: SesionesReglas.Rol) -> String? {
        if dictado.escuchando && dictado.rol == rol { return dictado.oido.isEmpty ? "Te escucho: dile qué cambiar…" : "«" + dictado.oido + "»" }
        return nota
    }

    /// El micrófono del Coordinador (no tiene barra: no navega).
    private func botonVoz(_ rol: SesionesReglas.Rol) -> some View {
        let oye = dictado.escuchando && dictado.rol == rol
        return Button { voz(rol) } label: {
            Label(oye ? "Termina y se lo mando" : "Dile algo al \(rol.nombre)", systemImage: oye ? "waveform" : "mic.fill")
                .font(Los4Estilo.letra(14, .semibold)).foregroundStyle(oye ? Color.white : Color.almaTinta)
                .frame(maxWidth: .infinity).frame(height: 48)
                .background(Capsule().fill(oye ? Tema.color(TemaReglas.rellenoConLetra(TemaReglas.coral)) : Color(red: 0xFA / 255, green: 0xF8 / 255, blue: 0xF6 / 255).opacity(0.94)))
        }
        .environment(\.colorScheme, .light)
    }

    /// El Coordinador por dentro (antes, un panel blanco vacío): el trámite, lo que reparte a cada uno y lo que ya juntó.
    private var resumenCoordinador: some View {
        let r = P.resumen(agentes.vista)
        let dec = Los4MapaReglas.decisiones(agentes.vista, esPad: true)
        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                if r.vacio {
                    Text("Ahora no tiene un trámite. Cuando le pidas algo a Los 4, aquí verás cómo lo reparte y lo que junta.")
                        .font(Los4Estilo.letra(14, .medium)).foregroundStyle(Los4Estilo.suave)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        etiqueta("El trámite")
                        Text(r.tramite).font(Los4Estilo.titulo(24)).foregroundStyle(Color.almaTinta)
                        if !r.plan.isEmpty { Text(r.plan).font(Los4Estilo.letra(13, .medium)).foregroundStyle(Los4Estilo.suave) }
                    }
                    if !r.reparte.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            etiqueta("Lo que reparte")
                            ForEach(Array(r.reparte.enumerated()), id: \.offset) { _, p in parteCoordinador(p) }
                        }
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        etiqueta("Lo que juntó")
                        if r.junto.isEmpty {
                            Text("Todavía nadie le entregó su parte.").font(Los4Estilo.letra(13, .medium)).foregroundStyle(Los4Estilo.suave)
                        }
                        ForEach(Array(r.junto.enumerated()), id: \.offset) { _, p in parteCoordinador(p) }
                    }
                }
                if !dec.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        etiqueta("Sus decisiones")
                        ForEach(Array(dec.enumerated()), id: \.offset) { _, x in
                            Text((x.alma ? "De Alma · " : "") + x.t).font(Los4Estilo.letra(12.5, .medium)).foregroundStyle(Color.almaTinta.opacity(0.8)).lineLimit(2)
                        }
                    }
                }
            }
            .modifier(Burbuja(borde: nil))
            .padding(.bottom, 4)
        }
    }
    private func etiqueta(_ t: String) -> some View {
        Text(t.uppercased()).font(Los4Estilo.letra(10, .semibold)).kerning(1.6).foregroundStyle(Los4Estilo.suave).accessibilityAddTraits(.isHeader)
    }
    private func parteCoordinador(_ p: P.Parte) -> some View {
        let r = SesionesReglas.Rol(rawValue: p.rol) ?? .buscador
        return HStack(spacing: 10) {
            ChispaCuatro(rol: r, lado: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(r.nombre).font(Los4Estilo.letra(11, .semibold)).foregroundStyle(Los4Estilo.suave)
                Text(p.que).font(Los4Estilo.letra(13.5, .medium)).foregroundStyle(Color.almaTinta).lineLimit(2)
            }
            Spacer(minLength: 4)
            ChipLos4(chip: p.hecha ? P.Chip(texto: "LISTO", tono: .listo) : p.trabaja ? P.Chip(texto: "EN CURSO", tono: .curso) : P.Chip(texto: "EN COLA", tono: .quieto))
        }
    }
}

/// El fondo de Los 4: el del inicio. Con el inicio detrás (la pantalla se abre encima, transparente), su cielo velado como
/// en Lo que pienso (vidrio y un velo cálido); si no, el cielo de la fase que dijo el inicio (GiroPagina.cielo).
struct FondoLos4: View {
    let inicioDetras: Bool
    let cielo: UIColor?
    var body: some View {
        let velo = Color(red: 60 / 255, green: 42 / 255, blue: 44 / 255)
        ZStack {
            if !inicioDetras {
                Color(uiColor: cielo ?? UIColor(red: 0.13, green: 0.14, blue: 0.27, alpha: 1))
                LinearGradient(colors: [Color.black.opacity(0.25), Color.clear, Color.almaCoral.opacity(0.22)], startPoint: .top, endPoint: .bottom)
            }
            Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
            LinearGradient(stops: [.init(color: velo.opacity(0.28), location: 0), .init(color: velo.opacity(0.12), location: 0.4),
                                   .init(color: velo.opacity(0.34), location: 1)], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// El botón redondo de vidrio de Lo que pienso (la flecha de volver, el menú).
struct BotonCirculoLos4: View {
    let icono: String
    let accion: () -> Void
    var body: some View { Button(action: accion) { BotonCirculoLos4.cara(icono: icono) } }
    static func cara(icono: String) -> some View {
        Image(systemName: icono).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 40, height: 40).background(Circle().fill(Color.white.opacity(0.18)))
            .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 0.5))
    }
}

/// La barra de direcciones de la pestaña de un agente (Navegar a mano): muestra el sitio; al tocarla, la dirección completa
/// para escribir otra o buscar. El micrófono a la derecha es la Corrección de Juan con la voz.
struct BarraPestana: View {
    @ObservedObject var tab: PestanaAgente
    let escuchando: Bool
    let ir: (String) -> Void
    let voz: () -> Void
    @State private var texto = ""
    @FocusState private var foco: Bool
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: tab.direccion.hasPrefix("https://") ? "lock.fill" : "globe")
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(Los4Estilo.suave)
            TextField("Escribe una dirección o búscala", text: $texto)
                .font(Los4Estilo.letra(14, .medium)).foregroundStyle(Color.almaTinta)
                .keyboardType(.webSearch).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.go)
                .focused($foco)
                .onSubmit { ir(texto); foco = false }
                .accessibilityLabel("Dirección de la pestaña")
            if tab.cargando { ProgressView().controlSize(.small) }
            Button(action: voz) {
                Image(systemName: escuchando ? "waveform" : "mic.fill").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(escuchando ? Color.white : Color.almaTinta)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(escuchando ? Tema.color(TemaReglas.rellenoConLetra(TemaReglas.coral)) : Color.almaTinta.opacity(0.08)))
            }
            .accessibilityLabel(escuchando ? "Termina y se lo mando" : "Dile con la voz a dónde ir o qué cambiar")
        }
        .padding(.leading, 14).padding(.trailing, 5).frame(height: 46)
        .background(Capsule().fill(Color(red: 0xFA / 255, green: 0xF8 / 255, blue: 0xF6 / 255).opacity(0.94)))
        .environment(\.colorScheme, .light)
        .onAppear { texto = Los4PantallaReglas.sitio(tab.direccion) }
        .onChange(of: tab.direccion) { _, d in if !foco { texto = Los4PantallaReglas.sitio(d) } }
        .onChange(of: foco) { _, f in texto = f ? tab.direccion : Los4PantallaReglas.sitio(tab.direccion) }
    }
}

/// La fila «Ahora» de un agente: una sola, bien marcada. Necesita tu sí o te toca a ti: en coral; trabajando: él mismo, su
/// pieza (PiezaLos4 trabajando; quieta si el aparato pide menos movimiento; Hub Decisión 136); libre: tenue.
struct FilaAhoraVista: View {
    let fila: SesionesReglas.FilaAhora
    let rol: SesionesReglas.Rol
    let color: Color
    let letra: CGFloat
    private var deJuan: Bool { fila.tipo == .permiso || fila.tipo == .teToca }
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            ZStack {
                if fila.tipo == .trabaja {
                    PiezaLos4(rol: rol, tam: .pequeno, estado: .trabaja)
                } else if deJuan {
                    Image(systemName: fila.tipo == .permiso ? "hand.raised.fill" : "person.fill")
                        .font(.system(size: letra - 2, weight: .semibold)).foregroundStyle(Color.almaCoral)
                } else {
                    Circle().stroke(Color.almaTinta.opacity(0.4), lineWidth: 1.2).frame(width: 8, height: 8)
                }
            }
            .frame(width: 16, height: 16)
            Text(fila.texto).font(.system(size: letra, weight: fila.tipo == .libre ? .regular : .semibold))
                .foregroundStyle(Color.almaTinta.opacity(fila.tipo == .libre ? 0.6 : 1)).lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(deJuan ? Color.almaCoral.opacity(0.16) : Color.white.opacity(fila.tipo == .libre ? 0.45 : 0.85)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(deJuan ? Color.almaCoral.opacity(0.75) : color.opacity(fila.tipo == .trabaja ? 0.6 : 0.25), lineWidth: deJuan ? 1.5 : 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(fila.texto)
    }
}

/// Un paso de «Lo que hizo»: la hora a la izquierda, el riel de puntos y el texto. El de arriba lleva «Último» y tinta fuerte.
struct FilaHecha: View {
    let paso: SesionesReglas.PasoHecho
    let arriba: Bool
    let abajo: Bool
    let letra: CGFloat
    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Text(paso.hora).font(.system(size: letra - 1, weight: paso.esUltimo ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(Color.almaTinta.opacity(paso.esUltimo ? 0.9 : 0.5)).lineLimit(1)
                .frame(width: letra * 6, alignment: .leading)
            ZStack {
                Riel(arriba: arriba, abajo: abajo).stroke(Color.almaTinta.opacity(0.3), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [1, 3]))
                Circle().fill(paso.esUltimo ? Color.almaTinta : Color.almaFondo).frame(width: 6, height: 6)
                    .overlay(Circle().stroke(Color.almaTinta.opacity(paso.esUltimo ? 0 : 0.4), lineWidth: 1))
            }
            .frame(width: 10)
            if paso.esUltimo {
                Text(SesionesReglas.marcaUltimo).font(.system(size: letra - 2, weight: .semibold)).foregroundStyle(Color.almaTinta)
                    .padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(Color.almaTinta.opacity(0.1)))
            }
            Text(paso.texto).font(.system(size: letra, weight: paso.esUltimo ? .medium : .regular))
                .foregroundStyle(Color.almaTinta.opacity(paso.esUltimo ? 0.95 : 0.55)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((paso.esUltimo ? SesionesReglas.marcaUltimo + ", " : "") + (paso.hora.isEmpty ? "" : paso.hora + ": ") + paso.texto)
    }
}

/// El riel vertical de puntos que une los pasos: media línea hacia arriba y media hacia abajo (sin cola en los extremos).
struct Riel: Shape {
    let arriba: Bool
    let abajo: Bool
    func path(in r: CGRect) -> Path {
        var p = Path()
        if arriba { p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.midY)) }
        if abajo { p.move(to: CGPoint(x: r.midX, y: r.midY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY)) }
        return p
    }
}

/// La pestaña viva de un agente en un lugar (tarjeta o pantalla completa) y, si está en blanco, lo dice.
struct PestanaViva: View {
    @ObservedObject var tab: PestanaAgente
    let lugar: SesionesReglas.Lugar
    var body: some View {
        ZStack {
            WebDeAgente(tab: tab, lugar: lugar)
            if tab.cayo != nil {
                VStack(spacing: 14) {
                    Text(EntrarReglas.fraseMuerte).font(.system(size: 16)).foregroundStyle(Color.almaTinta).multilineTextAlignment(.center)
                    Button("Abrirla otra vez") { tab.reabrir() }.buttonStyle(.borderedProminent).tint(.almaTinta).controlSize(.large)
                }
                .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.white)
                .environment(\.colorScheme, .light)
            } else if tab.enBlanco {
                VStack(spacing: 6) {
                    if tab.cargando { ProgressView() }
                    Text(tab.cargando ? "Abriendo la pestaña…" : "Pestaña en blanco: el agente todavía no abrió nada aquí.")
                        .font(.system(size: 14)).foregroundStyle(Color.almaTinta.opacity(0.6)).multilineTextAlignment(.center)
                }
                .padding(16).allowsHitTesting(false)
            }
        }
    }
}

/// La pestaña de un agente dentro de SwiftUI. El mismo WKWebView vive en una sola vista a la vez y el lugar lo decide la
/// pestaña (PestanaAgente.ir, SesionesReglas.dondeVive): este contenedor nunca se lo quita a otro. Antes, la tarjeta que se
/// iba se lo llevaba de vuelta y la pantalla completa quedaba en blanco y sin nada que tocar (Juan, 13-dic-2026).
struct WebDeAgente: UIViewRepresentable {
    let tab: PestanaAgente
    let lugar: SesionesReglas.Lugar
    func makeUIView(context: Context) -> CasaDeWeb {
        let v = CasaDeWeb(); v.backgroundColor = .white; v.clipsToBounds = true
        v.tab = tab; v.lugar = lugar
        return v
    }
    func updateUIView(_ v: CasaDeWeb, context: Context) { v.tab = tab; v.lugar = lugar; tab.casa(v, en: lugar) }
    static func dismantleUIView(_ v: CasaDeWeb, coordinator: ()) { v.tab?.soltar(v) }
}

/// El contenedor: avisa a la pestaña cuando entra o sale de la pantalla y ajusta la web a su tamaño.
final class CasaDeWeb: UIView {
    weak var tab: PestanaAgente?
    var lugar: SesionesReglas.Lugar = .tarjeta
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { tab?.casa(self, en: lugar) } else { tab?.soltar(self) }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        for s in subviews { PestanaAgente.ajustar(s, a: self) }
    }
}
