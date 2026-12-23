import AVFoundation
import Speech
import SwiftUI

extension Notification.Name {
    /// Ajustes → Voz y modos → «Voces locales» (Puente: accion "vocesLocales").
    static let abrirVocesLocales = Notification.Name("alma.voces.abrir")
}

/// Ajustes → Voz y modos → Voces locales (Juan, 17-nov-2026): con qué voz hablan Claudio local y Maricarmen. Por personaje:
/// Kokoro (en el teléfono, más natural) o la voz del iPhone; la voz de Kokoro, el acento y la velocidad. El modelo se baja
/// una vez (~92 MB) y queda guardado. Una voz nueva (de grabaciones propias) se agrega por enlace o llega por el catálogo,
/// sin otra versión de la app. «Escuchar las voces» (Hub #780): cada voz del catálogo se oye aquí mismo, sin llamada.
/// Arriba, «Qué puede este equipo»: lo que funciona aquí sin internet (EsteEquipoReglas) y la medición del modelo de Apple.
struct VocesLocalesVista: View {
    @ObservedObject private var v = VocesLocales.shared
    @ObservedObject private var llamada = VozNativa.shared
    @Environment(\.dismiss) private var cerrar
    @StateObject private var prueba = PruebaVoz()
    @StateObject private var muestra = MuestraVoces()
    @StateObject private var cerebro = CerebroLocal()
    @State private var enlace = ""
    @State private var nombre = ""
    @State private var avisoEnlace: String?
    @State private var dictado: EsteEquipoReglas.Dictado = .conInternet
    @State private var loDeHoy: EsteEquipoReglas.LoGuardado?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Etiqueta("Alma · Ajustes")
                            Spacer()
                            Button { cerrar() } label: {
                                Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                                    .background(Circle().fill(Tinta.tinta.opacity(0.06)))
                            }.buttonStyle(.plain).accessibilityLabel("Cerrar")
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Voces")
                            Text("locales").italic()
                        }.font(Tipo.serif(44)).lineSpacing(-4).accessibilityAddTraits(.isHeader)
                        Text("Con qué voz hablan Claudio local, Maricarmen y Alma cuando falla la señal o no hay créditos de ElevenLabs: voces neurales que trabajan en tu iPhone, sin internet ni créditos. Primero la voz gratis (Pocket); si una frase falla, Kokoro. La voz del iPhone solo si las dos fallan, y queda anotado por qué. Abajo, en «Escuchar las voces», las oyes todas y con «Usar» se la pones a quien quieras.")
                            .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                    }
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
                }
                Group {
                    EsteEquipoSeccion(renglones: EsteEquipoReglas.renglones(voz: vozSinInternet, dictado: dictado, modeloListo: cerebro.equipo == .puede,
                                                                            modelo: cerebro.equipo.frase, loDeHoy: loDeHoy),
                                      cerebro: cerebro, enLlamada: llamada.estado == .hablando || llamada.estado == .conectando)
                    estadoNeural
                }
                gratisSeccion
                Section {
                    Toggle(isOn: $v.tecleo) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sonido mientras piensa").font(Tipo.sans(15, .medium))
                            Text("Cuando Alma, Claudio o Maricarmen trabajan en tu pedido (buscan o hacen algo que tarda) suena un tecleo suave: así sabes que siguen trabajando. En la plática normal no suena. Para en cuanto te contestan.")
                                .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                        }
                    }
                    Toggle(isOn: $v.pausaNatural) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pausa natural").font(Tipo.sans(15, .medium))
                            Text("Contestan con el ritmo de una persona: nunca al instante en que callas y, antes de una respuesta larga o una búsqueda, una reacción corta («Mmm…», «A ver…»). Nunca mientras hablas.")
                                .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                        }
                    }
                } header: { Text("Conversación").font(Tipo.sans(12, .medium)) }
                Section {
                    Picker(selection: $v.hibrida) {
                        ForEach(VozHibridaReglas.Ajuste.allCases, id: \.self) { Text($0.nombre).tag($0) }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Voz híbrida").font(Tipo.sans(15, .medium))
                            Text("Alma te oye con el iPhone, piensa en el Hub y solo su voz es de ElevenLabs: gasta mucho menos. Automática: la enciende el Hub cuando pase la prueba de calidad. Si su voz no llega, sigue la voz local.")
                                .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                        }
                    }
                } header: { Text("Alma").font(Tipo.sans(12, .medium)) }
                modelo
                ForEach(VozKokoroReglas.Personaje.allCases, id: \.self) { p in personaje(p) }
                EscucharVocesSeccion(muestra: muestra, antes: { prueba.parar() })   // cada voz con su botón, sin llamada (Hub #780, EscucharVoces.swift)
                Section {
                    TextField("Enlace https a la voz (.bin o .npy)", text: $enlace)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).font(Tipo.sans(14))
                    TextField("Nombre (por ejemplo «Claudio propio»)", text: $nombre).font(Tipo.sans(14))
                    Button("Agregar la voz") {
                        avisoEnlace = v.agregarVoz(enlace: enlace, nombre: nombre, acento: .latino)
                        if avisoEnlace == nil { enlace = ""; nombre = "" }
                    }.font(Tipo.sans(15, .medium)).foregroundStyle(Tinta.peach).disabled(enlace.isEmpty)
                    if let a = avisoEnlace { Text(a).font(Tipo.sans(12)).foregroundStyle(.red) }
                } header: { Text("Una voz propia").font(Tipo.sans(12, .medium)) } footer: {
                    Text("Para las voces hechas con tus grabaciones: el archivo de estilo de Kokoro (510 × 256). Después aparece en la lista de cada personaje.")
                        .font(Tipo.sans(11))
                }
                if let e = v.errorVoz { Section { Text(e).font(Tipo.sans(12)).foregroundStyle(.red) } }
            }
            .scrollContentBackground(.hidden)
            .background(FondoAtardecer())
            .foregroundStyle(Tinta.tinta)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { v.actualizarCatalogo(); revisarEquipo() }
            .onDisappear { prueba.parar(); muestra.parar(); cerebro.parar("cerraste la pantalla") }
        }
        .tint(Tinta.peach)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in cerebro.parar("saliste de la app") }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in revisarEquipo() }
    }

    /// Mira el equipo otra vez: al abrir y al volver de Ajustes. Solo lee; no pide permisos ni baja nada.
    private func revisarEquipo() {
        cerebro.revisar()
        let permiso = SFSpeechRecognizer.authorizationStatus()
        dictado = .ver(permiso: permiso == .notDetermined ? nil : permiso == .authorized,
                       enElEquipo: SFSpeechRecognizer(locale: Locale(identifier: "es-MX"))?.supportsOnDeviceRecognition == true)
        loDeHoy = LoDeHoy.shared.guardado(de: EsteEquipoReglas.contesta.map { $0.parte }).map { .init(partes: $0.partes, cuando: LoDeHoyReglas.cuando($0.desde, ahora: Date(), cal: .current)) }
    }

    /// Con qué hablaría Alma ahora mismo sin internet (la misma cadena que VocesLocales.cadena, sin abrir ningún modelo).
    private var vozSinInternet: EsteEquipoReglas.Voz {
        if v.gratis == .listo || (v.modelo == .listo && v.vozLista(v.ajustes(.alma).voz)) { return .neural }
        if case .bajando(let f) = v.gratis { return .bajando(f) }
        return .iphone
    }

    /// Voz local conversacional: si la voz neural está lista para la próxima llamada y la última vez que habló la del iPhone.
    private var estadoNeural: some View {
        Section {
            switch v.gratis {
            case .listo:
                Label("Voz neural lista en tu iPhone" + (v.modelo == .listo ? " (con Kokoro de respaldo)" : ""), systemImage: "waveform.circle.fill")
                    .font(Tipo.sans(15, .medium))
            case .bajando(let f):
                VStack(alignment: .leading, spacing: 6) {
                    Text("Preparando la voz neural… \(Int(f * 100)) %").font(Tipo.sans(14))
                    ProgressView(value: f).tint(Tinta.peach)
                    Text("Se baja sola, una vez. Mientras, habla la voz del iPhone.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                }
            case .falta, .error:
                Label("La voz neural aún no está: se baja sola en cuanto haya internet", systemImage: "exclamationmark.circle").font(Tipo.sans(14))
                if case .error(let e) = v.gratis { Text("Último intento: " + e + ". Se vuelve a intentar sola.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
            }
            if let u = v.ultimoIphone {
                Text("Última vez que habló la voz del iPhone: " + u).font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
            }
        } header: { Text("Voz neural").font(Tipo.sans(12, .medium)) }
    }

    /// La voz gratis (Pocket): se baja sola al abrir la app (Voz local conversacional); aquí, a mano y para borrarla.
    private var gratisSeccion: some View {
        Section {
            switch v.gratis {
            case .listo:
                Label("La voz gratis está en tu iPhone", systemImage: "checkmark.circle.fill").font(Tipo.sans(15, .medium))
                Button("Borrar la voz gratis (libera \(VozPocketReglas.megas) MB)", role: .destructive) { v.borrarGratis() }.font(Tipo.sans(14))
            case .bajando(let f):
                VStack(alignment: .leading, spacing: 6) {
                    Text("Bajando la voz gratis… \(Int(f * 100)) %").font(Tipo.sans(14))
                    ProgressView(value: f).tint(Tinta.peach)
                }
            case .falta, .error:
                Button { v.descargarGratis(celular: true) } label: {
                    Label("Bajar la voz gratis (\(VozPocketReglas.megas) MB)", systemImage: "arrow.down.circle.fill").font(Tipo.sans(15, .medium))
                }.foregroundStyle(Tinta.peach)
                if case .error(let e) = v.gratis { Text("No se pudo: " + e).font(Tipo.sans(12)).foregroundStyle(.red) }
            }
        } header: { Text("Voz gratis (de prueba)").font(Tipo.sans(12, .medium)) } footer: {
            Text("Alma, Claudio y Maricarmen (gratis), cada uno con su voz. Se baja sola una vez; mientras no esté, habla Kokoro o la voz del iPhone. " + VozPocketReglas.credito)
                .font(Tipo.sans(11))
        }
    }

    private var modelo: some View {
        Section {
            switch v.modelo {
            case .listo:
                Label("Kokoro está en tu iPhone", systemImage: "checkmark.circle.fill").font(Tipo.sans(15, .medium))
                Button("Borrar Kokoro (libera 92 MB)", role: .destructive) { v.borrar() }.font(Tipo.sans(14))
            case .bajando(let f):
                VStack(alignment: .leading, spacing: 6) {
                    Text("Bajando Kokoro… \(Int(f * 100)) %").font(Tipo.sans(14))
                    ProgressView(value: f).tint(Tinta.peach)
                }
            case .falta, .error:
                Button { v.descargarModelo(celular: true) } label: {
                    Label("Bajar Kokoro (92 MB)", systemImage: "arrow.down.circle.fill").font(Tipo.sans(15, .medium))
                }.foregroundStyle(Tinta.peach)
                if case .error(let e) = v.modelo { Text("No se pudo: " + e).font(Tipo.sans(12)).foregroundStyle(.red) }
            }
        } header: { Text("Kokoro").font(Tipo.sans(12, .medium)) } footer: {
            Text("El respaldo de la voz gratis. Se baja solo con Wi-Fi, una vez, y queda guardado.")
                .font(Tipo.sans(11))
        }
    }

    /// «Voz de Alma» (Juan, 25-nov-2026: «grave con arreglo»): la más grave y pausada de fábrica, o neutral o más aguda.
    /// Tocar la fila la elige (para toda la voz local de Alma en este teléfono); el botón la deja escuchar sin elegirla.
    private var vozDeAlma: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Voz de Alma").font(Tipo.sans(15, .medium))
            ForEach(VozPocketReglas.VarianteAlma.allCases, id: \.self) { va in
                let g = VozPocketReglas.vozAlma(va)
                let elegida = v.varianteAlma == va
                let suena = muestra.sonando == g.id || muestra.esperando == g.id
                HStack(spacing: 12) {
                    Button { v.varianteAlma = va } label: {
                        HStack(spacing: 10) {
                            Image(systemName: elegida ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 20)).foregroundStyle(elegida ? Tinta.peach : Tinta.suave)
                            Text(va.nombre).font(Tipo.sans(14, elegida ? .medium : .regular)).foregroundStyle(Tinta.tinta)
                            Spacer(minLength: 4)
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Voz de Alma: " + va.nombre)
                    .accessibilityAddTraits(elegida ? .isSelected : [])
                    Button {
                        if suena { muestra.parar() } else { prueba.parar(); muestra.sonarGratis(g) }
                    } label: {
                        Image(systemName: suena ? "stop.circle.fill" : "play.circle.fill")
                            .font(.system(size: 28)).foregroundStyle(Tinta.peach).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.borderless)
                    .disabled(v.gratis != .listo || llamada.estado == .hablando || llamada.estado == .conectando)
                    .accessibilityLabel(suena ? "Parar " + va.nombre : "Escuchar " + va.nombre)
                }
            }
            Text(v.gratis == .listo ? "Tócala para elegirla; con ▶︎ la escuchas sin elegirla. Se guarda en este teléfono."
                 : "Para escucharlas, primero baja la voz gratis (arriba).")
                .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
        }
    }

    private func personaje(_ p: VozKokoroReglas.Personaje) -> some View {
        let a = v.ajustes(p)
        let poner = { (cambio: (inout VozKokoroReglas.Ajustes) -> Void) in var b = a; cambio(&b); v.poner(b, para: p) }
        return Section {
            if p == .maricarmen {   // su voz de ElevenLabs, a prueba (Juan, 19-nov-2026: «Maricarmen es 2»; MaricarmenReglas.vozElevenLabs)
                Toggle(isOn: $v.maricarmenElevenLabs) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Voz de ElevenLabs: " + MaricarmenReglas.vozElevenLabs).font(Tipo.sans(15, .medium))
                        Text("Apagada de fábrica: Maricarmen habla con su voz local, gratis. Encendida, usa internet y créditos de ElevenLabs; si falla, habla la de abajo.")
                            .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                    }
                }
            }
            if p == .alma { vozDeAlma }
            Picker("Motor", selection: Binding(get: { a.motor }, set: { m in poner { $0.motor = m } })) {
                ForEach(VozKokoroReglas.motores(p), id: \.self) { m in
                    Text(m == .pocket ? "Gratis" : "Kokoro").tag(m)
                }
            }.pickerStyle(.segmented)
            if a.motor == .pocket {
                Text("Habla con \(VozPocketReglas.voz(p).nombre). Si falla, sigue Kokoro con esta voz:").font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
            }
            if a.motor == .kokoro || a.motor == .pocket {
                Picker("Voz", selection: Binding(get: { a.voz }, set: { id in poner { $0.voz = id } })) {
                    ForEach(v.voces) { voz in
                        Text(voz.nombre + (v.bajandoVoz.contains(voz.id) ? " · bajando" : v.vozLista(voz.id) ? "" : " · sin bajar")).tag(voz.id)
                    }
                }.font(Tipo.sans(14))
                Picker("Acento", selection: Binding(get: { a.acento }, set: { c in poner { $0.acento = c } })) {
                    Text("Latino").tag(FonemasES.Acento.latino)
                    Text("España").tag(FonemasES.Acento.espana)
                }.pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(format: "Velocidad %.2f", a.velocidad)).font(Tipo.sans(13))
                    Slider(value: Binding(get: { Double(a.velocidad) }, set: { x in poner { $0.velocidad = Float((x * 20).rounded() / 20) } }),
                           in: Double(VozKokoroReglas.velocidades.lowerBound)...Double(VozKokoroReglas.velocidades.upperBound))
                }
            }
            Button {
                muestra.parar()
                prueba.probar(p)
            } label: {
                Label(prueba.sonando == p ? "Sonando…" : "Probar", systemImage: "play.circle.fill").font(Tipo.sans(15, .medium))
            }.foregroundStyle(Tinta.peach).disabled(llamada.estado == .hablando || llamada.estado == .conectando)
            if prueba.sonando == p, !prueba.nota.isEmpty { Text(prueba.nota).font(Tipo.sans(11)).foregroundStyle(Tinta.suave) }
        } header: { Text(VozKokoroReglas.nombre(p)).font(Tipo.sans(12, .medium)) } footer: {
            if p == .claudio && a.motor == .kokoro { Text("Provisional: Alex. Las voces definitivas se harán con grabaciones propias.").font(Tipo.sans(11)) }
            if p == .alma { Text("La voz con la que Alma sigue cuando falla la señal o se acaban los créditos de ElevenLabs (Respaldo de voz local): su propia voz gratis, distinta de la de Maricarmen. La del iPhone, solo si la neural falla. Con créditos y señal, su voz de siempre no cambia.").font(Tipo.sans(11)) }
        }
    }
}

/// «Qué puede este equipo» (Juan, 23-dic-2026): qué funciona aquí sin internet y, si el modelo de Apple está, su medición
/// (CerebroLocal), apagada de fábrica. Alma no usa ese modelo para contestar.
private struct EsteEquipoSeccion: View {
    let renglones: [EsteEquipoReglas.Renglon]
    @ObservedObject var cerebro: CerebroLocal
    let enLlamada: Bool
    @AppStorage("cerebro_local_prueba") private var encendido = false
    @State private var copiado = false

    var body: some View {
        Section {
            ForEach(renglones) { r in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: r.listo ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundStyle(r.listo ? Tinta.peach : Tinta.suave).accessibilityLabel(r.listo ? "Listo" : "Falta")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.titulo).font(Tipo.sans(15, .medium))
                        Text(r.frase).font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if cerebro.equipo == .puede || cerebro.midiendo || cerebro.informe != nil {
                Toggle(isOn: $encendido) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Probar el modelo de Apple").font(Tipo.sans(15, .medium))
                        Text("Le pasa 60 frases inventadas y cuenta cuántas entiende. Alma no lo usa todavía y nada sale de este equipo.")
                            .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                    }
                }
                .onChange(of: encendido) { _, si in if si { cerebro.revisar() } else { cerebro.parar("la apagaste") } }
                if encendido { medicion }
            }
        } header: { Text("Qué puede este equipo sin internet").font(Tipo.sans(12, .medium)) }
    }

    @ViewBuilder private var medicion: some View {
        if cerebro.midiendo {
            VStack(alignment: .leading, spacing: 6) {
                Text("Midiendo… \(cerebro.hechas) de \(cerebro.total)").font(Tipo.sans(14))
                ProgressView(value: Double(cerebro.hechas), total: Double(max(cerebro.total, 1))).tint(Tinta.peach)
                Text("Deja esta pantalla abierta hasta que termine.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
            }
            Button("Parar", role: .destructive) { cerebro.parar() }.font(Tipo.sans(15, .medium))
        } else if cerebro.equipo == .puede {
            Button { copiado = false; cerebro.medir() } label: {
                Label("Medir", systemImage: "gauge.with.needle").font(Tipo.sans(15, .medium))
            }.foregroundStyle(Tinta.peach).disabled(enLlamada)
            if enLlamada { Text("Cuelga la llamada para medir.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
        }
        if let i = cerebro.informe {
            Text(i).font(Tipo.sans(13)).textSelection(.enabled)
            Button { UIPasteboard.general.string = i; copiado = true } label: {
                Label(copiado ? "Copiado" : "Copiar resultado", systemImage: copiado ? "checkmark" : "doc.on.doc").font(Tipo.sans(15, .medium))
            }.foregroundStyle(Tinta.peach)
        }
    }
}

/// «Probar»: dice una frase del personaje con su voz de ahora (Kokoro si está listo; si no, la del iPhone).
final class PruebaVoz: ObservableObject {
    @Published var sonando: VozKokoroReglas.Personaje?
    @Published var nota = ""
    private var habla: HablaPorFrases?
    private var reproductor: AVAudioPlayer?
    private var pcm = Data()

    func probar(_ p: VozKokoroReglas.Personaje) {
        parar()
        sonando = p; nota = ""; pcm = Data()
        var a = ClaudioLocalReglas.Ajustes()
        if p == .maricarmen { a.hombre = false; a.idiomas = MaricarmenReglas.idiomas; a.tono = MaricarmenReglas.tono; a.velocidad = MaricarmenReglas.velocidad }
        if p == .alma { a.hombre = false; a.tono = 1 }
        let iphone = MotorIphone(voz: p == .claudio ? AVSpeechSynthesisVoice(language: "es-MX") : VozIphone.elegida, ajustes: a)
        let hz = ClaudioLocalReglas.hzIphone
        let h = HablaPorFrases(cadena: VocesLocales.shared.cadena(para: p), ultimo: iphone, hz: hz, informar: false)
        h.paso = { [weak self] t in self?.nota = t }
        habla = h
        let frase: String
        switch p {
        case .claudio: frase = "Listo, Juan. Ya subí el cambio y las pruebas están en verde. ¿Quieres que lo una?"
        case .maricarmen: frase = MaricarmenReglas.saludo
        case .alma: frase = "Aquí sigo, Juan. Se fue la señal, pero no te dejo. ¿En qué íbamos?"
        }
        h.decir(frase, trozo: { [weak self] d in self?.pcm.append(d) }, fin: { [weak self] in
            guard let self else { return }
            guard !self.pcm.isEmpty else { self.sonando = nil; return }
            // Como la Guía de camino: el audio se toma solo si nadie usa el micrófono (Modo calle, conferencia, escucha).
            let ocupado = ModoCalle.shared.ocupaMicrofono || Conferencia.shared.activa || EscuchaInicio.shared.escuchando
            if !ocupado {
                SesionAudio.tomar(.prueba, .playback, modo: .voicePrompt, opciones: [.duckOthers])
            }
            self.reproductor = try? AVAudioPlayer(data: VozKokoroReglas.wav(self.pcm, hz: hz))
            self.reproductor?.play()
            let dura = self.reproductor?.duration ?? 0
            DispatchQueue.main.asyncAfter(deadline: .now() + dura + 0.2) { [weak self] in
                if !ocupado { SesionAudio.soltar(.prueba) }
                if self?.sonando == p { self?.sonando = nil }
            }
        })
    }

    func parar() { habla?.cancelar(); habla = nil; reproductor?.stop(); reproductor = nil; sonando = nil }
}
