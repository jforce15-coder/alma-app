import SwiftUI
#if canImport(Translation)
import Translation
#endif

extension Notification.Name {
    /// Abre el Modo Alice (Ajustes del Hub → Voz y modos o alma://alice, también desde un atajo de la app Atajos). Sin App Intent
    /// propio: con él Apple no procesaba la build (desaparecía de TestFlight; probado el 23-nov-2026 con las builds 406 a 426).
    static let abrirAlice = Notification.Name("alma.alice.abrir")
}

/// La pantalla del Modo Alice (Juan, 23-nov-2026, prototipos de Hub #988):
///   · B: la roca de Alma al centro, que crece cuando habla; arriba los idiomas («Te lo digo en»); abajo lo que oyó (chico)
///     y la traducción (grande), la ruta «Oye: iPhone → Habla: AirPods» y Pausar.
///   · A: deslizando hacia arriba, la lista tipo chat: lo que oyó en gris y la traducción en burbuja.
///   · C: solo oído. Al bloquear o guardar el teléfono, al volver se ve el botón de pausa grande con forma de roca:
///     «Te estoy traduciendo · sigo aunque lo bloquees». «Ver lo que va diciendo» vuelve a B.
/// La flecha de arriba apaga el Modo Alice y cierra. La lógica: ModoAlice.swift.
struct ModoAliceVista: View {
    @ObservedObject private var a = ModoAlice.shared
    @ObservedObject private var apple = ModoAlice.shared.apple
    @Environment(\.dismiss) private var cerrar
    @Environment(\.scenePhase) private var fase
    @State private var lista = false
    @State private var soloOido = false
    @State private var ajustes = false

    var body: some View {
        ZStack {
            Tinta.papel.ignoresSafeArea()
            traductores
            if soloOido { vistaC.transition(.opacity) } else { vistaB.transition(.opacity) }
        }
        .foregroundStyle(Tinta.tinta)
        .animation(.easeInOut(duration: 0.25), value: soloOido)
        .onAppear { if !a.activo { a.encender() }; a.mirarRuta() }
        // Bloqueado o guardado: al volver, solo oído (C).
        .onChange(of: fase) { _, f in if f == .background && a.activo { lista = false; ajustes = false; soloOido = true } }
        .sheet(isPresented: $lista) {
            ListaAlice(cerrar: { lista = false }).presentationDetents([.large]).presentationDragIndicator(.visible).presentationCornerRadius(28)
        }
        .sheet(isPresented: $ajustes) {
            AjustesAlice(soloOido: { ajustes = false; soloOido = true }, apagar: { ajustes = false; salir() })
                .presentationDetents([.medium, .large]).presentationDragIndicator(.visible).presentationCornerRadius(28)
        }
    }

    private func salir() { a.apagar(); cerrar() }

    /// Las sesiones de la traducción de Apple (iOS 18+): una vista invisible por par de idiomas.
    @ViewBuilder private var traductores: some View {
        #if canImport(Translation)
        if #available(iOS 18.0, *) {
            ForEach(apple.pares, id: \.self) { par in TraductorAppleVista(par: par, apple: apple) }
        }
        #endif
    }

    // MARK: - B

    private var ultima: ModoAlice.Linea? { a.lineas.last(where: { !$0.propia && $0.traducida != nil && $0.traducida != "" }) }

    private var vistaB: some View {
        VStack(spacing: 0) {
            barra(titulo: "Modo Alice", grande: true)
            Etiqueta("Te lo digo en").padding(.top, 6)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AliceReglas.idiomas, id: \.codigo) { i in
                        Button { a.destino = i.codigo } label: {
                            Text(i.nativo).font(Tipo.sans(15, .medium)).padding(.horizontal, 18).frame(height: 40)
                                .foregroundStyle(a.destino == i.codigo ? Color.white : Tinta.tinta.opacity(0.75))
                                .background(Capsule().fill(a.destino == i.codigo ? Tinta.tinta : Color.black.opacity(0.05)))
                        }
                        .buttonStyle(Presion())
                        .accessibilityAddTraits(a.destino == i.codigo ? .isSelected : [])
                    }
                }.padding(.horizontal, 16)
            }.padding(.top, 10)
            Spacer(minLength: 8)
            VStack(spacing: 26) {
                // Una sola roca (Hub #1067): la de siempre, sin aros propios alrededor; al centro su logo, también cuando Alma
                // habla (nunca el destello). Lo que está haciendo va debajo, sin tapar la piedra.
                RocaAlma(diametro: RocaTokens.Tam.inicioMin, nivel: a.nivel, enLlamada: a.hablando)
                VStack(spacing: 6) {
                    Image(systemName: a.estado == .pausado ? "pause" : a.hablando ? "waveform" : "ear")
                        .font(.system(size: 22, weight: .medium)).foregroundStyle(a.hablando ? Tinta.peach : Tinta.suave)
                    Text(a.estado == .pausado ? "En pausa" : a.hablando ? "Alma habla" : "Te escucho")
                        .font(Tipo.sans(11, .semibold)).tracking(1.6).textCase(.uppercase).foregroundStyle(Tinta.suave)
                }
            }
            .frame(height: 300)
            .contentShape(Rectangle())
            .onTapGesture { a.alternarPausa() }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(a.estado == .pausado ? "Toca para seguir" : "Toca para pausar")
            Spacer(minLength: 8)
            VStack(spacing: 10) {
                if let l = ultima {
                    Text("«" + l.original + "»").font(Tipo.sans(14)).foregroundStyle(Tinta.suave).multilineTextAlignment(.center).lineLimit(3)
                    Text(l.traducida ?? "").font(Tipo.sans(27, .semibold)).multilineTextAlignment(.center).lineLimit(5).minimumScaleFactor(0.6)
                } else if !a.oyendo.isEmpty {
                    Text("«" + a.oyendo + "»").font(Tipo.sans(14)).foregroundStyle(Tinta.suave).multilineTextAlignment(.center).lineLimit(3)
                } else {
                    Text(a.estado == .pausado ? "En pausa. Toca la roca para seguir." : esperando)
                        .font(Tipo.sans(15)).foregroundStyle(Tinta.suave).multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 26)
            .frame(minHeight: 130)
            .animation(.easeOut(duration: 0.2), value: ultima?.id)
            Spacer(minLength: 6)
            Button { lista = true } label: {
                VStack(spacing: 2) {
                    Image(systemName: "chevron.compact.up").font(.system(size: 22, weight: .medium))
                    Text("Desliza para ver todo").font(Tipo.sans(11))
                }.foregroundStyle(Tinta.suave.opacity(0.8)).frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.plain)
            avisos
            RutaAlice(a: a).padding(.horizontal, 16).padding(.top, 6)
            botonPausa.padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 30).onEnded { g in if g.translation.height < -60 { lista = true } })
    }

    private var esperando: String {
        a.detectar ? "Te escucho. Detecto el idioma solo." : "Te escucho. Oigo " + (AliceReglas.idioma(a.oigo)?.nombre ?? a.oigo) + "."
    }

    @ViewBuilder private var avisos: some View {
        if let t = a.aviso {
            Text(t).font(Tipo.sans(12)).foregroundStyle(Tinta.peach).multilineTextAlignment(.center).padding(.horizontal, 24).padding(.bottom, 4)
        }
    }

    private var botonPausa: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            if a.activo { a.alternarPausa() } else { a.encender() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: a.estado == .escuchando ? "pause.fill" : "play.fill")
                Text(a.estado == .escuchando ? "Pausar" : a.estado == .pausado ? "Seguir" : "Empezar")
            }
            .font(Tipo.sans(18, .semibold)).foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(Capsule().fill(Tinta.tinta))
        }
        .buttonStyle(Presion())
    }

    private func barra(titulo: String, grande: Bool) -> some View {
        HStack {
            Button { salir() } label: {
                Image(systemName: "chevron.left").font(.system(size: 18, weight: .medium)).frame(width: 44, height: 44)
            }.accessibilityLabel("Apagar el Modo Alice y volver")
            Spacer()
            if grande { Text(titulo).font(Tipo.sans(19, .semibold)) }
            else { Text(titulo).font(Tipo.sans(12.5, .medium)).tracking(1.8).textCase(.uppercase).foregroundStyle(Tinta.suave) }
            Spacer()
            Button { ajustes = true } label: {
                Image(systemName: "ellipsis").font(.system(size: 18, weight: .medium)).frame(width: 44, height: 44)
            }.accessibilityLabel("Ajustes del Modo Alice")
        }
        .padding(.horizontal, 8).padding(.top, 4)
    }

    // MARK: - C (solo oído)

    private var vistaC: some View {
        VStack(spacing: 0) {
            barra(titulo: "Modo Alice · solo oído", grande: false)
            Menu {
                ForEach(AliceReglas.idiomas, id: \.codigo) { i in Button(i.nativo) { a.destino = i.codigo } }
            } label: {
                HStack(spacing: 10) {
                    Text("Te lo digo en " + (AliceReglas.idioma(a.destino)?.nombre ?? a.destino)).font(Tipo.sans(17, .medium))
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(Tinta.tinta).padding(.horizontal, 22).frame(height: 48)
                .background(Capsule().fill(.white).shadow(color: .black.opacity(0.06), radius: 10, y: 4))
            }.padding(.top, 14)
            Spacer()
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                if a.activo { a.alternarPausa() } else { a.encender() }
            } label: {
                ZStack {
                    RocaAlma(diametro: RocaTokens.Tam.alice, nivel: a.nivel, enLlamada: a.hablando, glifo: false)
                    Image(systemName: a.estado == .escuchando ? "pause.fill" : "play.fill")
                        .font(.system(size: 76, weight: .heavy)).foregroundStyle(Tinta.tinta.opacity(0.92))
                }.frame(width: 280, height: 280)
            }
            .buttonStyle(Presion())
            .accessibilityLabel(a.estado == .escuchando ? "Pausar" : "Seguir")
            Text(a.estado == .pausado ? "En pausa" : a.activo ? "Te estoy traduciendo" : "Modo Alice apagado")
                .font(Tipo.sans(26, .semibold)).padding(.top, 26)
            Text(AliceReglas.lineaSoloOido(oigo: a.detectar ? a.oido : a.oigo, detectar: a.detectar))
                .font(Tipo.sans(15)).foregroundStyle(Tinta.suave).multilineTextAlignment(.center).padding(.horizontal, 40).padding(.top, 8)
            TimelineView(.periodic(from: .now, by: 20)) { ctx in
                HStack(spacing: 26) {
                    (Text("\(a.dichas)").bold() + Text(a.dichas == 1 ? " frase" : " frases").foregroundColor(Tinta.suave))
                    (Text("\(minutos(ctx.date))").bold() + Text(" min").foregroundColor(Tinta.suave))
                    Text(a.estado == .pausado ? "Toca para seguir" : "Toca para pausar").foregroundStyle(Tinta.suave)
                }.font(Tipo.sans(14))
            }.padding(.top, 22)
            Spacer()
            avisos
            RutaAlice(a: a, blanca: true).padding(.horizontal, 16)
            Button { soloOido = false } label: {
                Text("Ver lo que va diciendo ›").font(Tipo.sans(12.5, .medium)).tracking(1.8).textCase(.uppercase)
                    .foregroundStyle(Tinta.suave).frame(maxWidth: .infinity, minHeight: 48)
            }.buttonStyle(.plain).padding(.bottom, 6)
        }
    }

    private func minutos(_ ahora: Date) -> Int { a.inicio.map { max(0, Int(ahora.timeIntervalSince($0) / 60)) } ?? 0 }
}

/// «Oye: iPhone → Habla: AirPods»: por dónde oye y por dónde habla. Punto verde con el micrófono del teléfono; durazno si
/// los audífonos bajaron a calidad de llamada.
struct RutaAlice: View {
    @ObservedObject var a: ModoAlice
    var blanca = false
    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Circle().fill(a.calidadLlamada ? Tinta.peach : Color(red: 0.25, green: 0.62, blue: 0.43)).frame(width: 8, height: 8)
                Image(systemName: "mic")
                Text("Oye: ").foregroundColor(Tinta.suave) + Text(a.oye).bold()
                Image(systemName: "arrow.right").font(.system(size: 11)).foregroundStyle(Tinta.suave)
                Image(systemName: "headphones")
                Text("Habla: ").foregroundColor(Tinta.suave) + Text(a.habla).bold()
            }
            .font(Tipo.sans(14)).lineLimit(1).minimumScaleFactor(0.7)
            if a.calidadLlamada {
                Text("Tus audífonos están en calidad de llamada: desconéctalos y vuelve a conectarlos.").font(Tipo.sans(11)).foregroundStyle(Tinta.peach)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16).fill(blanca ? Color.white : Color.black.opacity(0.04)))
        .accessibilityElement(children: .combine)
    }
}

/// A: la lista tipo chat. Lo que oyó en gris; la traducción en burbuja (la última, más grande y blanca).
struct ListaAlice: View {
    @ObservedObject private var a = ModoAlice.shared
    let cerrar: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Group {
                    if a.detectar { Text("Detecto el idioma") } else { Text("Oigo ") + Text(AliceReglas.idioma(a.oigo)?.nombre ?? a.oigo).bold() }
                }
                Text("· te lo digo en").foregroundStyle(Tinta.suave)
                Spacer()
                Menu {
                    ForEach(AliceReglas.idiomas, id: \.codigo) { i in Button(i.nativo) { a.destino = i.codigo } }
                } label: {
                    HStack(spacing: 8) {
                        Text(AliceReglas.idioma(a.destino)?.nativo ?? a.destino).font(Tipo.sans(15, .medium))
                        Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                    }.foregroundStyle(Tinta.tinta).padding(.horizontal, 16).frame(height: 40).background(Capsule().fill(Color.black.opacity(0.06)))
                }
            }
            .font(Tipo.sans(14)).padding(.horizontal, 18).padding(.top, 22).padding(.bottom, 10)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(a.lineas) { l in fila(l, ultima: l.id == a.lineas.last?.id).id(l.id) }
                        if !a.oyendo.isEmpty {
                            (Text(a.oyendo) + Text("  •••").foregroundColor(Tinta.peach)).font(Tipo.sans(14)).id("oyendo")
                        }
                        if a.lineas.isEmpty && a.oyendo.isEmpty {
                            Text("Aquí va quedando lo que oigo y lo que te digo. No se guarda: al apagar, se borra.")
                                .font(Tipo.sans(13)).foregroundStyle(Tinta.suave).padding(.top, 30)
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 14)
                }
                .onChange(of: a.lineas.count) { _, _ in if let id = a.lineas.last?.id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } } }
                .onAppear { if let id = a.lineas.last?.id { proxy.scrollTo(id, anchor: .bottom) } }
            }
            RutaAlice(a: a).padding(.horizontal, 16).padding(.top, 8)
            HStack(spacing: 12) {
                Button(action: cerrar) {
                    Image(systemName: "chevron.down").font(.system(size: 18, weight: .medium)).frame(width: 58, height: 58)
                        .background(Circle().fill(Color.black.opacity(0.05)))
                }.accessibilityLabel("Volver a la roca")
                Button { a.alternarPausa() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: a.estado == .escuchando ? "waveform" : "play.fill")
                        Text(a.estado == .escuchando ? "Pausar" : "Seguir")
                    }
                    .font(Tipo.sans(18, .semibold)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 58)
                    .background(Capsule().fill(Tinta.tinta))
                }.buttonStyle(Presion())
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
        .foregroundStyle(Tinta.tinta)
        .background(Tinta.papel.ignoresSafeArea())
    }

    @ViewBuilder private func fila(_ l: ModoAlice.Linea, ultima: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(l.original).font(Tipo.sans(13.5)).foregroundStyle(Tinta.suave.opacity(l.propia ? 0.55 : 0.9))
            if l.propia {
                Text("En tu idioma: no te lo digo").font(Tipo.sans(11)).foregroundStyle(Tinta.suave.opacity(0.6))
            } else if let t = l.traducida, !t.isEmpty {
                Text(t).font(Tipo.sans(ultima ? 22 : 16, ultima ? .semibold : .regular))
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 22).fill(ultima ? Color.white : Color.black.opacity(0.05))
                        .shadow(color: .black.opacity(ultima ? 0.06 : 0), radius: 10, y: 3))
            } else if l.sinTraduccion {
                Text("No pude traducir esta frase").font(Tipo.sans(11)).foregroundStyle(Tinta.peach)
            } else {
                Text("•••").font(Tipo.sans(16)).foregroundStyle(Tinta.peach)
            }
        }
    }
}

/// «…»: el idioma que oye, Detectar solo, Voz de Alma, solo oído y apagar.
struct AjustesAlice: View {
    @ObservedObject private var a = ModoAlice.shared
    /// nil en el Modo Alice en línea (el inicio del Hub; AliceEnLinea.swift): ahí no hay pantalla de solo oído.
    let soloOido: (() -> Void)?
    let apagar: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Etiqueta("Modo Alice").padding(.top, 22)
                Text("Oigo").font(Tipo.sans(15, .semibold)).padding(.top, 6)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(AliceReglas.idiomas.filter { $0.codigo != a.destino }, id: \.codigo) { i in
                            Button { a.oigo = i.codigo } label: {
                                Text(i.nativo).font(Tipo.sans(14, .medium)).padding(.horizontal, 16).frame(height: 38)
                                    .foregroundStyle(a.oigo == i.codigo ? Color.white : Tinta.tinta.opacity(0.75))
                                    .background(Capsule().fill(a.oigo == i.codigo ? Tinta.tinta : Color.black.opacity(0.05)))
                            }.buttonStyle(Presion())
                        }
                    }
                }
                .opacity(a.detectar ? 0.4 : 1).disabled(a.detectar)
                Text("El dictado de tu iPhone oye ese idioma, gratis y en el teléfono.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                Toggle(isOn: $a.detectar) { Text("Detectar solo").font(Tipo.sans(15, .semibold)) }.tint(Tinta.peach).padding(.top, 8)
                Text("ElevenLabs reconoce el idioma que oye (sirve si hablan varios). Cobra por minuto mientras está encendido.")
                    .font(Tipo.sans(12)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true)
                Toggle(isOn: $a.vozAlma) { Text("Voz de Alma").font(Tipo.sans(15, .semibold)) }.tint(Tinta.peach).padding(.top, 8)
                Text("Encendida, te habla la voz de Alma (ElevenLabs, cobra por frase). Apagada, una voz gratis en tu teléfono: la local en español y la del iPhone en los demás idiomas.")
                    .font(Tipo.sans(12)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true)
                if !TraduccionApple.disponible {
                    Text("Con iOS 18 o más traduce tu iPhone sin internet; con este, traduce el Hub.").font(Tipo.sans(12)).foregroundStyle(Tinta.peach)
                }
                if let soloOido {
                    Button(action: soloOido) {
                        Label("Solo oído (para guardar el teléfono)", systemImage: "ear").font(Tipo.sans(15, .medium))
                            .frame(maxWidth: .infinity, minHeight: 50).background(RoundedRectangle(cornerRadius: 16).fill(.white))
                    }.buttonStyle(Presion()).padding(.top, 10)
                }
                Button(action: apagar) {
                    Text("Apagar el Modo Alice").font(Tipo.sans(15, .medium)).foregroundStyle(Tinta.peach)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }.buttonStyle(.plain)
                Text("Privado: no se guarda nada. Lo que se traduce o se dice con la voz de Alma pasa por el Hub y no queda ahí.")
                    .font(Tipo.sans(11)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 22).padding(.bottom, 24)
        }
        .foregroundStyle(Tinta.tinta)
        .background(Tinta.papel.ignoresSafeArea())
    }
}

#if canImport(Translation)
/// Una sesión de la traducción de Apple para un par de idiomas («en|es»). Si el idioma no está bajado, Apple pregunta si
/// bajarlo (con la app a la vista); mientras tanto, y si no se baja, traduce el Hub.
@available(iOS 18.0, *)
struct TraductorAppleVista: View {
    let par: String
    let apple: TraduccionApple
    @State private var config: TranslationSession.Configuration?

    var body: some View {
        Color.clear.frame(width: 1, height: 1).allowsHitTesting(false).accessibilityHidden(true)
            .translationTask(config) { session in
                let partes = par.split(separator: "|").map(String.init)
                guard partes.count == 2 else { return }
                let de = Locale.Language(identifier: partes[0]), a = Locale.Language(identifier: partes[1])
                let disponible = LanguageAvailability()
                var st = await disponible.status(from: de, to: a)
                if st == .supported {
                    try? await session.prepareTranslation()
                    st = await disponible.status(from: de, to: a)
                }
                guard st == .installed else { return }
                for await p in apple.flujo(par) {
                    let r = try? await session.translate(p.texto)
                    p.listo(r?.targetText)
                }
            }
            .onAppear {
                let partes = par.split(separator: "|").map(String.init)
                guard partes.count == 2 else { return }
                config = TranslationSession.Configuration(source: Locale.Language(identifier: partes[0]), target: Locale.Language(identifier: partes[1]))
            }
    }
}
#endif
