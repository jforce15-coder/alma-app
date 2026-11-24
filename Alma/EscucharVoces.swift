import AVFoundation
import Combine
import SwiftUI

/// «Escuchar las voces» (Hub #780; Juan, 18-nov-2026: «no solo para escuchar los audios contigo»): en Ajustes → Voz y modos →
/// Voces locales, cada voz del catálogo (las de Kokoro y las propias) con su botón para oírla aquí mismo, sin llamada y sin
/// elegirla para un personaje. Siempre con su propia voz (Kokoro o la voz gratis): una muestra con la voz del iPhone engañaría.
/// Si la voz no está en el teléfono, se baja al tocar y suena al terminar.
/// Hub #966 (Juan, 21-nov-2026: «escuchar las voces que tenemos de muestra por el app, para seleccionar o empezar a
/// aplicarlas»): también las dos voces gratis (Claudio y Maricarmen), y cada fila con «Usar» para ponérsela a Claudio
/// local, Maricarmen o Alma (voz de respaldo) sin buscarla en otro lado.
struct EscucharVocesSeccion: View {
    @ObservedObject private var v = VocesLocales.shared
    @ObservedObject private var llamada = VozNativa.shared
    @ObservedObject var muestra: MuestraVoces
    /// Lo que se para antes de sonar (el «Probar» de un personaje).
    var antes: () -> Void = {}

    private var enLlamada: Bool { llamada.estado == .hablando || llamada.estado == .conectando }

    var body: some View {
        Section {
            ForEach([VozPocketReglas.vozAlma(v.varianteAlma), VozPocketReglas.claudio, VozPocketReglas.maricarmen], id: \.id) { g in filaGratis(g) }
            ForEach(v.voces) { voz in fila(voz) }
            if !muestra.nota.isEmpty { Text(muestra.nota).font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
        } header: { Text("Escuchar las voces").font(Tipo.sans(12, .medium)) } footer: {
            Text(v.modelo == .listo || v.gratis == .listo
                 ? "Cada voz dice una frase corta, aquí mismo y sin llamada. Con «Usar» se la pones a Claudio local, Maricarmen o Alma (voz de respaldo)."
                 : "Para escucharlas, primero baja la voz gratis o Kokoro (arriba).")
                .font(Tipo.sans(11))
        }
    }

    /// Quién habla hoy con esta voz (para el detalle de la fila y la palomita de «Usar»).
    private func usan(kokoro id: String) -> [VozKokoroReglas.Personaje] {
        VozKokoroReglas.Personaje.allCases.filter { let a = v.ajustes($0); return a.motor == .kokoro && a.voz == id }
    }
    private func usa(gratis g: VozPocketReglas.Voz) -> Bool { v.ajustes(g.personaje).motor == .pocket }
    private func quien(_ ps: [VozKokoroReglas.Personaje]) -> String {
        ps.isEmpty ? "" : " · la usa " + ps.map { VozKokoroReglas.nombre($0) }.joined(separator: " y ")
    }

    private func boton(id: String, nombre: String, detalle: String, listo: Bool, tocar: @escaping () -> Void) -> some View {
        let suena = muestra.sonando == id, espera = muestra.esperando == id
        return Button {
            if suena || espera { muestra.parar() } else { antes(); tocar() }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: suena || espera ? "stop.circle.fill" : "play.circle.fill")
                    .font(.system(size: 28)).foregroundStyle(Tinta.peach)
                VStack(alignment: .leading, spacing: 2) {
                    Text(nombre).font(Tipo.sans(15, .medium)).foregroundStyle(Tinta.tinta)
                    Text(suena ? "Sonando…" : detalle).font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                }
                Spacer(minLength: 4)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!listo || enLlamada)
        .accessibilityLabel(suena || espera ? "Parar \(nombre)" : "Escuchar \(nombre)")
    }

    private func usar<C: View>(_ marcada: Bool, @ViewBuilder _ cuerpo: () -> C) -> some View {
        let c = cuerpo()
        return Menu { c } label: {
            Text(marcada ? "En uso" : "Usar").font(Tipo.sans(13, .medium)).foregroundStyle(Tinta.peach)
                .padding(.horizontal, 12).frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
    }

    /// La voz gratis (Pocket) de Claudio o de Maricarmen: solo para su personaje (es un clon de su voz diseñada).
    private func filaGratis(_ g: VozPocketReglas.Voz) -> some View {
        let enUso = usa(gratis: g)
        let detalle = (v.gratis == .listo ? "Voz gratis · en tu iPhone" : "Voz gratis · bájala arriba") + (enUso ? " · la usa " + VozKokoroReglas.nombre(g.personaje) : "")
        return HStack(spacing: 0) {
            boton(id: g.id, nombre: g.nombre, detalle: detalle, listo: v.gratis == .listo) { muestra.sonarGratis(g) }
            usar(enUso) {
                Button {
                    var a = v.ajustes(g.personaje); a.motor = .pocket; v.poner(a, para: g.personaje)
                } label: {
                    if enUso { Label("Para " + VozKokoroReglas.nombre(g.personaje), systemImage: "checkmark") } else { Text("Para " + VozKokoroReglas.nombre(g.personaje)) }
                }
            }
        }
    }

    /// Una voz de Kokoro (de fábrica, del catálogo o propia): se puede poner a cualquier personaje.
    private func fila(_ voz: VozKokoroReglas.Voz) -> some View {
        let ps = usan(kokoro: voz.id)
        let detalle = VozKokoroReglas.detalleMuestra(voz, lista: v.vozLista(voz.id), bajando: v.bajandoVoz.contains(voz.id)) + quien(ps)
        return HStack(spacing: 0) {
            boton(id: voz.id, nombre: voz.nombre, detalle: detalle, listo: v.modelo == .listo) { muestra.sonar(voz) }
            usar(!ps.isEmpty) {
                ForEach(VozKokoroReglas.Personaje.allCases, id: \.self) { p in
                    Button {
                        var a = v.ajustes(p); a.motor = .kokoro; a.voz = voz.id; v.poner(a, para: p)
                    } label: {
                        if ps.contains(p) { Label("Para " + VozKokoroReglas.nombre(p), systemImage: "checkmark") } else { Text("Para " + VozKokoroReglas.nombre(p)) }
                    }
                }
            }
        }
    }
}

/// Dice la muestra de una voz (Kokoro o la voz gratis) y la toca. Una a la vez: tocar otra para la anterior.
final class MuestraVoces: ObservableObject {
    @Published private(set) var sonando: String?
    /// La voz que se está bajando para sonar en cuanto llegue.
    @Published private(set) var esperando: String?
    @Published private(set) var nota = ""
    private var motor: MotorKokoro?
    /// La voz gratis habla por frases (como «Probar»), a la frecuencia de la voz del iPhone.
    private var habla: HablaPorFrases?
    private var reproductor: AVAudioPlayer?
    private var espera: AnyCancellable?
    private var vuelta = 0
    private let hz = VozKokoroReglas.hzModelo

    func sonar(_ voz: VozKokoroReglas.Voz) {
        parar()
        let v = VocesLocales.shared
        guard v.modeloListo else { nota = "Primero baja Kokoro (arriba)."; return }
        guard v.vozLista(voz.id) else {
            esperando = voz.id
            v.descargarVoz(voz.id, celular: true)
            // Cuando deja de bajarse: si quedó en el teléfono suena; si no, el error ya sale en la pantalla (errorVoz).
            espera = v.$bajandoVoz.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] b in
                guard let self, self.esperando == voz.id, !b.contains(voz.id) else { return }
                self.espera = nil; self.esperando = nil
                if v.vozLista(voz.id) { self.sonar(voz) } else { self.nota = "No se pudo bajar \(voz.nombre)." }
            }
            return
        }
        guard let tabla = v.tabla(voz.id) else { nota = "La voz \(voz.nombre) no se pudo leer."; return }
        vuelta += 1
        let mia = vuelta
        sonando = voz.id
        let m = MotorKokoro(ajustes: VozKokoroReglas.ajustesMuestra(voz), tabla: tabla, excepciones: v.pronunciaciones)
        motor = m
        var pcm = Data()
        var frases = VozKokoroReglas.frases(VozKokoroReglas.muestra(voz))
        func siguiente() {
            guard mia == vuelta else { return }
            guard !frases.isEmpty else { tocar(pcm, mia); return }
            m.sintetizar(frases.removeFirst(), hz: hz, trozo: { pcm.append($0) }, fin: { [weak self] ok in
                guard let self, mia == self.vuelta else { return }
                if ok { siguiente() } else { self.nota = "Kokoro no pudo decir la muestra."; self.sonando = nil }
            })
        }
        siguiente()
    }

    /// La voz gratis de Claudio, de Maricarmen o de Alma (cualquiera de sus tres; Hub #966): sin respaldo, para que no suene
    /// otra voz en su lugar.
    func sonarGratis(_ g: VozPocketReglas.Voz) {
        parar()
        let v = VocesLocales.shared
        guard let m = v.motorGratis(g.personaje, voz: g, respaldo: nil) else { nota = "Primero baja la voz gratis (arriba)."; v.descargarGratis(celular: true); return }
        vuelta += 1
        let mia = vuelta, hzG = ClaudioLocalReglas.hzIphone
        sonando = g.id
        let h = HablaPorFrases(principal: nil, respaldo: m, hz: hzG)
        habla = h
        var pcm = Data()
        let frase = g.personaje == .claudio ? "Hola, Juan. Soy Claudio, con mi voz gratis. ¿Te gusta cómo sueno?"
            : g.personaje == .alma ? "Hola, Juan. Soy Alma, con mi voz del teléfono. ¿Cómo me escuchas?" : "Hola, Juan. Soy Maricarmen, con mi voz gratis. ¿Qué tal sueno?"
        h.decir(frase, trozo: { pcm.append($0) }, fin: { [weak self] in
            guard let self, mia == self.vuelta else { return }
            self.habla = nil
            if pcm.isEmpty { self.nota = "La voz gratis no pudo decir la muestra."; self.sonando = nil; return }
            self.tocar(pcm, mia, hz: hzG)
        })
    }

    private func tocar(_ pcm: Data, _ mia: Int, hz: Int? = nil) {
        guard !pcm.isEmpty else { sonando = nil; return }
        // Como «Probar»: el audio se toma solo si nadie usa el micrófono (Modo calle, conferencia, escucha del inicio).
        let ocupado = ModoCalle.shared.ocupaMicrofono || Conferencia.shared.activa || EscuchaInicio.shared.escuchando
        if !ocupado {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        reproductor = try? AVAudioPlayer(data: VozKokoroReglas.wav(pcm, hz: hz ?? self.hz))
        reproductor?.play()
        let dura = reproductor?.duration ?? 0
        DispatchQueue.main.asyncAfter(deadline: .now() + dura + 0.2) { [weak self] in
            if !ocupado { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
            guard let self, mia == self.vuelta else { return }
            self.sonando = nil
        }
    }

    func parar() {
        vuelta += 1
        motor?.cancelar(); motor = nil
        habla?.cancelar(); habla = nil
        reproductor?.stop(); reproductor = nil
        espera = nil; esperando = nil; sonando = nil; nota = ""
    }
}
