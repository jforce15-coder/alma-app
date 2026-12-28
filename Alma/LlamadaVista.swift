import SwiftUI

/// La conversación del modo anillo, en pantalla: si hablas con Alma con el teléfono bloqueado y abres la app,
/// aquí sigue la misma llamada (no se corta), con la roca latiendo con la voz, lo último que se dijo y «Terminar».
struct LlamadaVista: View {
    @ObservedObject var voz: VozNativa
    let ocultar: () -> Void
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    @ObservedObject private var audio = AudioLlamada.shared
    @State private var verAudio = false
    /// Alma expandida (Decisión 227 del Hub; AlmaExpandida.swift): aquí solo si está prendida; lo que cambia en cada cuadro lo
    /// miran RocaQueCrece y CapaExpandida, no toda la llamada.
    @State private var expandida = false
    /// Tarjeta de la llamada abierta (#446 T2): la roca se achica a 96 px y la tarjeta sube desde abajo.
    private var conTarjeta: Bool { voz.tarjeta != nil && (voz.tarjetaVista == .abierta || voz.tarjetaVista == .detalle) }
    private var conPestana: Bool { voz.tarjeta != nil && voz.tarjetaVista == .pestana }

    private var estadoTexto: String {
        switch voz.estado {
        case .conectando: return "Conectando…"
        case .hablando: return voz.pausada ? "En pausa" : voz.agente.estadoTexto(habla: voz.almaHabla)
        default: return "En pausa"
        }
    }

    /// La voz local espera la respuesta (VozNativa.pensandoLocal), con la llamada en curso y sin pausa.
    private var pensandoAhora: VozFluidaReglas.Pantalla? {
        voz.estado == .hablando && !voz.pausada ? voz.pensandoLocal : nil
    }

    var body: some View {
        ZStack {
            // el mismo atardecer del inicio de Alma
            LinearGradient(stops: [.init(color: Color(red: 0.36, green: 0.42, blue: 0.53), location: 0),
                                   .init(color: Color(red: 0.62, green: 0.57, blue: 0.62), location: 0.32),
                                   .init(color: Color(red: 0.95, green: 0.70, blue: 0.58), location: 0.62),
                                   .init(color: Color(red: 0.98, green: 0.65, blue: 0.50), location: 1)],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Button(action: ocultar) {
                        Image(systemName: "chevron.down").font(.system(size: 15, weight: .semibold))
                            .frame(width: 40, height: 40).background(Circle().fill(.white.opacity(0.16)))
                    }
                    // Alma te sigue (Juan, 11-dic-2026): el iconito de la cámara, chiquito, solo con el estabilizador conectado.
                    IconitoCamara()
                    Spacer()
                    Text(voz.agente == .claudio ? "CLAUDIO" : "ALMA").tracking(3.5).font(.custom("Montserrat", size: 11).weight(.medium))
                    Spacer()
                    // Audio de la llamada (Juan, 17-nov-2026): el micrófono y la salida (AudioLlamada.swift).
                    Button { verAudio = true } label: {
                        Image(systemName: audio.iconoAhora).font(.system(size: 15, weight: .semibold))
                            .frame(width: 40, height: 40).background(Circle().fill(.white.opacity(0.16)))
                    }
                    .accessibilityLabel("Audio de la llamada: micrófono y salida")
                }
                .foregroundStyle(.white)
                if voz.volumenBajo { AvisoVolumenVista().padding(.top, 10).transition(.opacity) }   // guardia 5-dic-2026
                if conPestana, let t = voz.tarjeta { pestana(t).padding(.top, 10).transition(.opacity) }
                Spacer(minLength: conTarjeta ? 4 : 8)
                roca.zIndex(expandida ? 1 : 0)   // al crecer tapa lo demás; en reposo, su lugar de siempre
                // El karaoke B (Juan, 2-dic-2026): lo que Alma dice sale a tiempo con su voz, en dos renglones, con la palabra
                // que suena en coral (KaraokeReglas). Sin él (la voz local), lo último como antes.
                // El estado y la caja del karaoke comparten su lugar (Juan, 4-dic-2026: «te escucho… sigue apareciendo aún
                // con la caja de subtítulos»): mientras se ve la caja, «Alma habla» o «Te escucho» se esconde (sin dejar
                // hueco que mueva la caja); vuelve cuando la caja se va. Lo revisa testflight.yml.
                TimelineView(.animation(minimumInterval: 0.05, paused: voz.karaoke.isEmpty)) { ctx in
                    let k = voz.conKaraoke ? KaraokeReglas.vista(voz.karaoke, ahora: ctx.date.timeIntervalSinceReferenceDate) : nil
                    VStack(spacing: 0) {
                        Group {
                            // Voz local esperando al Hub: «Pensando…» con los puntos que avanzan y, pasados 8 s, «Sigo en eso…».
                            if let p = pensandoAhora { PensandoTexto(texto: p.texto, quieto: sinMovimiento) } else { Text(estadoTexto) }
                        }
                            .font(.custom("Cormorant Garamond", size: conTarjeta ? 26 : 34).italic())
                            .foregroundStyle(.white)
                            .contentTransition(.opacity)
                            .animation(.easeInOut(duration: 0.3), value: estadoTexto)
                            .animation(.easeInOut(duration: 0.3), value: pensandoAhora)
                            .opacity(k == nil ? 1 : 0).accessibilityHidden(k != nil)
                            .padding(.top, conTarjeta ? 6 : 44)
                        lineasOKaraoke(k)
                            .animation(.easeOut(duration: 0.35), value: voz.lineas.count)
                            .frame(maxWidth: 420, minHeight: conTarjeta ? 0 : 96, alignment: .bottom)
                            .padding(.top, conTarjeta ? 6 : 24)
                    }
                    .animation(.easeOut(duration: 0.25), value: k == nil)
                }
                Spacer(minLength: conTarjeta ? 10 : 8)
                if conTarjeta, let t = voz.tarjeta {
                    TarjetaVozVista(t: t, detalle: voz.tarjetaVista == .detalle) { voz.tarjetaAccion($0) }
                        .id(t.id)
                        .transition(sinMovimiento ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        .padding(.bottom, 14)
                }
                // La Adaptación y el Modo Weebo se ven solo en Ajustes → Personalidad de Alma (Juan, 6-nov-2026), no aquí.
                HStack(spacing: 14) {
                    Button { voz.colgar() } label: {
                        HStack(spacing: 12) {
                            Circle().fill(Color.almaCoral).frame(width: 7, height: 7)
                            Text("TERMINAR").tracking(2.4).font(.custom("Montserrat", size: 12).weight(.semibold))
                        }
                        .padding(.leading, 22).padding(.trailing, 26).frame(height: 54)
                        .background(Capsule().fill(Color(red: 0.18, green: 0.19, blue: 0.19)))
                        .foregroundStyle(.white)
                    }
                    Button { AlmaExpandida.shared.abrir() } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 17, weight: .semibold))
                            .frame(width: 54, height: 54).background(Circle().fill(.white.opacity(0.2))).foregroundStyle(.white)
                    }
                    .accessibilityLabel("Expandir a Alma a pantalla completa")
                }
                .buttonStyle(.plain)
                Text(conTarjeta ? "Toca la tarjeta para ver más · la llamada sigue" : "Dos toques en tu anillo: pausa · otros dos: sigue")
                    .font(.custom("Montserrat", size: 11)).foregroundStyle(.white.opacity(0.7)).padding(.top, conTarjeta ? 8 : 12)
            }
            .padding(.horizontal, conTarjeta ? 12 : 24).padding(.vertical, 18)
            .animation(sinMovimiento ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.86), value: voz.tarjetaVista)
            .animation(.easeInOut(duration: 0.3), value: voz.volumenBajo)
            .accessibilityHidden(expandida)
        }
        .overlay { capaExpandida }
        .onReceive(AlmaExpandida.shared.$on) { expandida = $0 }
        .onAppear { AlmaExpandida.shared.aparece() }   // volvió la misma llamada (del chat escrito, de un corte): sigue llena
        .onDisappear { AlmaExpandida.shared.fuera() }
        // Lo que tapa al crecer sale en el Cuadrito: el volumen en cero y el título de la tarjeta.
        .onChange(of: voz.volumenBajo) { _, b in if b { AlmaExpandida.shared.cuadrito(.dato, grande: LlamadaContinua.textoVolumenBajo) } }
        .onChange(of: voz.tarjeta?.id) { _, _ in if let t = voz.tarjeta { _ = AlmaExpandida.shared.llega(t.titulo, pidio: voz.pideVer != .no, ver: {}) } }
        // «Muéstrame más»: con una tarjeta en la llamada, sale para que se vea entera.
        .onChange(of: voz.lineas.last?.id) { _, _ in if voz.lineas.last?.alma == false, voz.pideVer == .ya, voz.tarjeta != nil { AlmaExpandida.shared.cerrar(.ver) } }
        .sheet(isPresented: $verAudio) { AudioLlamadaVista().presentationDetents([.large]).presentationDragIndicator(.visible).presentationCornerRadius(28) }
    }

    /// Con el karaoke, la caja B mientras Alma habla; si no, lo último que se dijo. Con ElevenLabs la línea de Alma nunca se
    /// ve entera de golpe (salía antes de que la dijera y no cabía): solo por el karaoke.
    @ViewBuilder private func lineasOKaraoke(_ k: KaraokeReglas.Vista?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let k {
                KaraokeCaja(vista: k, chica: conTarjeta).transition(.opacity)
            } else {
                // Solo lo último: dos frases, de dos líneas como mucho (la conversación completa queda en el chat).
                // Con la tarjeta, una sola frase de una línea: lo demás ya se ve en la tarjeta.
                ForEach(Array(voz.lineas.filter { !$0.alma || !voz.conKaraoke }.suffix(conTarjeta ? 1 : 2))) { l in
                    Text(l.texto).lineLimit(conTarjeta ? 1 : 2).truncationMode(.head)
                        .font(l.alma ? .custom("Cormorant Garamond", size: 20) : .custom("Montserrat", size: 14))
                        .foregroundStyle(.white.opacity(l.alma ? 0.95 : 0.7))
                        .frame(maxWidth: .infinity, alignment: l.alma ? .leading : .trailing)
                        .multilineTextAlignment(l.alma ? .leading : .trailing)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
        }
        .animation(.easeOut(duration: 0.25), value: k == nil)
    }

    /// La pestañita de la tarjeta: arriba, bajo «ALMA». Tocarla la abre otra vez.
    private func pestana(_ t: TarjetaVoz) -> some View {
        Button { voz.tarjetaAccion("abrir") } label: {
            // La píldora de título única (Tema.swift): al centro, se encoge antes de cortar con «…».
            PildoraTitulo(texto: TarjetaVozVista.nombre(t.tipo) + " · " + t.titulo, fondo: TemaReglas.blanco, alfa: 0.92,
                          estilo: TemaReglas.nota, punto: TemaReglas.coral, icono: "chevron.up")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Abrir la tarjeta de la llamada: " + TarjetaVozVista.nombre(t.tipo) + " " + t.titulo)
    }


    /// La roca de Alma (UNA ROCA, Alma/RocaAlma.swift): la misma de todas las pantallas. Respira siempre y crece con la voz
    /// (la tuya, la de Alma o la de Claudio, con su halo naranja). Con la tarjeta se achica a 96 px con un resorte (el morph).
    private var roca: some View {
        RocaQueCrece(nivel: voz.nivel, claudio: voz.agente == .claudio, escala: conTarjeta ? 96.0 / 180.0 : 1)
            .scaleEffect(conTarjeta ? 96.0 / 180.0 : 1)
            .animation(sinMovimiento ? nil : .spring(response: 0.5, dampingFraction: 0.68), value: conTarjeta)
            .frame(height: conTarjeta ? 120 : 260)
            .opacity(voz.estado == .conectando ? 0.7 : 1)
            .background {   // dónde está la roca chica, para crecer desde ahí y volver ahí
                GeometryReader { g in
                    let f = g.frame(in: .global)
                    Color.clear.onAppear { lugarRoca(f) }.onChange(of: f) { _, n in lugarRoca(n) }
                }
            }
            .overlay { DedosAlma() }
    }
    private func lugarRoca(_ f: CGRect) {
        AlmaExpandida.shared.chica = .init(d: Double(RocaTokens.Tam.llamada) * (conTarjeta ? 96.0 / 180.0 : 1), x: Double(f.midX), y: Double(f.midY))
    }

    /// Encima de todo y hasta los bordes: el brillo, el Cuadrito, Volver, Escribir y Terminar.
    private var capaExpandida: some View {
        GeometryReader { g in
            CapaExpandida(nivel: voz.nivel, claudio: voz.agente == .claudio) { AlmaExpandida.shared.cerrar(); voz.colgar() }
                .onAppear { AlmaExpandida.shared.pantalla = g.size }
                .onChange(of: g.size) { _, n in AlmaExpandida.shared.pantalla = n }
        }
        .ignoresSafeArea()
    }
}

extension Notification.Name {
    /// La tarjeta de la llamada: «Abrir conversación» abre el Hub en el navegador de la app y la llamada sigue (ContentView).
    static let abrirDesdeTarjeta = Notification.Name("alma.tarjeta.abrir")
}

/// El volumen del teléfono casi en cero a media llamada (guardia 5-dic-2026: Alma hablaba al 5 % y no se oía): una píldora de
/// vidrio oscuro arriba, en la llamada y en el inicio, mientras siga bajo. Se quita sola al subir el volumen (VozNativa).
struct AvisoVolumenVista: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.slash.fill").foregroundStyle(Color.almaCoral)
            Text(LlamadaContinua.textoVolumenBajo).font(.custom("Montserrat", size: 13).weight(.medium)).foregroundStyle(.white)
            Image(systemName: "arrow.up").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.8))
        }
        .padding(.horizontal, 18).frame(height: 44)
        .background {
            Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                .overlay(Capsule().fill(Color(red: 0.18, green: 0.165, blue: 0.157).opacity(0.62)))
                .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LlamadaContinua.textoVolumenBajo + " con los botones del costado")
    }
}

/// «Pensando…» con los puntos que avanzan (con «Reducir movimiento», los tres puntos quietos). El ancho no cambia: los puntos
/// que faltan están, pero transparentes.
private struct PensandoTexto: View {
    let texto: String, quieto: Bool
    var body: some View {
        if quieto {
            Text(texto + "…")
        } else {
            TimelineView(.periodic(from: .now, by: 0.45)) { ctx in
                let n = Int(ctx.date.timeIntervalSinceReferenceDate / 0.45) % 4
                Text(texto + String(repeating: ".", count: n)) + Text(String(repeating: ".", count: 3 - n)).foregroundColor(.clear)
            }
            .accessibilityLabel(texto)
        }
    }
}

/// El karaoke B (Juan, 2-dic-2026): la caja de vidrio con dos renglones. El de antes, tenue; en el de ahora, lo dicho en
/// blanco, la palabra que suena en coral y lo que falta tenue. Nunca más de un renglón cada uno (KaraokeReglas reparte).
struct KaraokeCaja: View {
    let vista: KaraokeReglas.Vista
    var chica = false
    /// En vidrio oscuro: la caja chica con Alma minimizada (ContentView.karaokeMinimizado) va sobre cualquier página.
    var oscura = false
    static var fondoOscuro: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(red: 0.18, green: 0.165, blue: 0.157).opacity(0.62)))
            .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !vista.antes.isEmpty && !chica {
                Text(vista.antes).foregroundStyle(.white.opacity(0.45)).lineLimit(1).minimumScaleFactor(0.8)
            }
            Text(renglon).lineLimit(1).minimumScaleFactor(0.8)
        }
        .font(.custom("Cormorant Garamond", size: chica ? 19 : 22))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.vertical, chica ? 10 : 16)
        .background { if oscura { KaraokeCaja.fondoOscuro } else { RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white.opacity(0.14)) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(vista.antes + " " + vista.dicho + vista.ahora + vista.falta)
    }
    private var renglon: AttributedString {
        var d = AttributedString(vista.dicho); d.foregroundColor = .white
        var a = AttributedString(vista.ahora); a.foregroundColor = .white; a.backgroundColor = Color.almaCoral.opacity(0.85)
        var f = AttributedString(vista.falta); f.foregroundColor = .white.opacity(0.45)
        return d + a + f
    }
}
