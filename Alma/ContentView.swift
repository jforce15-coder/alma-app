import Combine
import SwiftUI
import WebKit

/// Pantalla principal: barra de dirección arriba, la página en medio y la burbuja de Alma flotando.
struct ContentView: View {
    @EnvironmentObject var nav: Navegador
    @State private var almaAbierta = false
    /// Los 4 en la isla: la página pidió esconder la hora de iOS (un aviso hace crecer la isla sobre ella; FranjaReglas.ocultaHora).
    @State private var horaIsla = false
    /// Ordenar: Los 4 adentro de la isla grande, que tapa la hora de iOS (LosCuatroIslaReglas.escondeHora; aviso .ordenarHora).
    @State private var horaOrdenar = false
    /// Triple toque a Alma en el navegador: captura de la pantalla que va como contexto de la conversación.
    @State private var captura: String?
    @State private var destello = false
    @State private var salud = false
    /// Diagnóstico del anillo (Bluetooth): Ajustes → Alma con el anillo (DiagnosticoAnillo.swift).
    @State private var diagAnillo = false
    /// Explorador del estabilizador (DJI Osmo Mobile 3): ahora en Wearables → Estabilizador → Avanzado; esta hoja queda para el Hub de antes.
    @State private var estabilizador = false
    /// Wearables (Wearables.swift): a pantalla completa; `wearableInicial` abre uno directo («anillo», «lentes», «agregar»).
    @State private var wearables = false
    @State private var wearableInicial: String?
    /// Guía de camino (GuiaCamino.swift): el mapa sube cuando la guía empieza con la pantalla a la vista.
    @State private var mapaCamino = false
    /// Ajustes → «Tarjetas de clubes» (TarjetasClub.swift).
    @State private var tarjetasClub = false
    /// Ajustes → Voz y modos → «Voces locales» (VocesLocalesVista.swift).
    @State private var vocesLocales = false
    @State private var vozID = false
    @State private var miVoz = false
    /// Ajustes → Música → «Spotify en la app» (SpotifyVista.swift).
    @State private var spotify = false
    /// Modo Alice (ModoAliceVista.swift, Hub #988): la traducción en vivo al oído, a pantalla completa.
    @State private var alice = false
    /// Modo Alice en línea (AliceEnLinea.swift): la lista tipo chat y los ajustes como hojas encima del inicio.
    @State private var listaAlice = false
    @State private var ajustesAlice = false
    /// Modo Creator (Creator.swift, Hub #770): a pantalla completa cuando Claudio cambia el diseño; la llamada sigue abajo.
    @State private var creator = false
    @State private var sesiones = false   // Sesiones de los 4 (SesionesVista.swift)
    @State private var camara = false   // Cámara de Alma (CamaraVista.swift, alma://camara): los rollos y el video
    /// El Morph (Moments v3, T8): el botón de la Cámara del menú del que sale el círculo (MorphCamaraReglas); nil = abre como siempre.
    @State private var camaraMorph: MorphCamaraReglas.Marco?
    @State private var clubs = false   // Clubs a pantalla completa (Clubs/ClubsVista.swift, alma://clubs; Hub Decisión 067)
    @State private var sala = false   // La Sala de Alma a pantalla completa (SalaVista.swift, alma://sala)
    @State private var salaDireccion = SalaReglas.direccion(codigo: nil)
    @State private var ordenar = false   // Ordenar el teléfono (OrdenarVista.swift, alma://ordenar): fotos y archivos
    @State private var ordenarArranque: CarpetaReglas.Arranque?   // la Carpeta de archivos o un aviso del Ritmo: ya ordenando (OrdenarRitmo.swift)
    @ObservedObject private var voz = VozNativa.shared
    /// El Giro sin cortes (GiroVista.swift): el color del cielo que dijo la página, para el fondo detrás de ella.
    @ObservedObject private var giro = GiroPagina.shared
    @ObservedObject private var mejora = MejoraCampo.shared
    /// Modo guiado: la tarjeta de datos para copiar (GuiaNavegador.swift); sigue aunque la llamada termine.
    @ObservedObject private var tarjeta = TarjetaDatos.shared
    /// La Macro (Macro.swift): la franja del recorrido, arriba del navegador; sigue aunque la llamada termine.
    @ObservedObject private var macro = Macro.shared
    @ObservedObject private var llaveAcceso = LlaveAcceso.shared
    @ObservedObject private var pregunta = PreguntaLos4.shared   // la Pregunta de Los 4 (PreguntaLos4Vista.swift)
    /// La roca de Alma del navegador: la misma de las web apps, en una capa encima de la página.
    @StateObject private var roca = RocaNavegador()
    @ObservedObject private var isla = NavegadorIsla.shared
    @ObservedObject private var video = VideoCompleto.shared   // un video a pantalla completa (VideoCompletoReglas)
    @Environment(\.accessibilityVoiceOverEnabled) private var conVoiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var conInterruptores
    @ObservedObject private var pasos = PasosPedido.shared   // los Pasos del pedido, a la derecha (PasosPedido.swift)
    /// El ancho a la vista: al girar o cambiar la ventana del iPad, la isla y la barra del navegador se miden otra vez.
    @State private var anchoVisto: CGFloat = 0
    /// Y lo que mide la zona de la hora: cambia al esconderla con un video y al traerla de vuelta.
    @State private var horaVista: CGFloat = 0
    /// Lo que mide la barra de abajo del navegador: su lugar debajo de la página.
    @State private var altoAbajo = CGFloat(NavegadorIslaReglas.alto(renglon: false))
    @State private var llamadaOculta = false
    /// El modo conferencia está encendido (Conferencia.emitir): en el navegador, Alma escucha desde la isla.
    @State private var conferencia = Conferencia.shared.activa
    /// «Reducir movimiento»: Alma llega a la isla sin viaje (solo aparece).
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    /// «Mostrar en el chat»: lo que Alma puso en pantalla en la llamada (mostrar_en_chat). Con esto el chat se abrió desde la
    /// voz: la llamada sigue mientras lo ves y, al cerrarlo, cuelga y la app vuelve al inicio.
    @State private var chatDeVoz: VozNativa.Mostrado?
    /// El chat se abrió lanzando a Alma hacia abajo: al cerrarlo se vuelve a la llamada, que nunca se cortó.
    @State private var volverALlamada = false
    /// La conversación del modo anillo sigue en pantalla al abrir la app (y se puede terminar aquí).
    private var llamada: Binding<Bool> {
        // En el inicio la conversación vive en la roca de la página (sa-nav), no en esta pantalla.
        Binding(get: { (voz.estado == .hablando || voz.estado == .conectando) && !llamadaOculta && !(nav.enInicio && nav.esSpacio) && !macro.ensenando },
                set: { if !$0 { llamadaOculta = true } })
    }

    /// Las pantallas de ContentView que tapan el inicio (Hub Decisión 142, IslaTapada): hojas y pantallas completas. Una nueva
    /// se agrega aquí; las de otro archivo se anotan en PantallasEncima (Progreso, el Xbox).
    private var pantallasPropias: [Bool] {
        [almaAbierta, salud, diagAnillo, estabilizador, wearables, mapaCamino, tarjetasClub, vocesLocales, vozID, miVoz, spotify, alice, listaAlice,
         ajustesAlice, creator, sesiones, camara, clubs, sala, ordenar, llamada.wrappedValue, nav.verPestanas]
    }

    /// Pantalla propia (toda página de Spacio AM, no una lista; Juan, 12-dic-2026): sin barra de dirección, sin pestañita,
    /// como la app. Deslizar desde arriba muestra la barra (nav.barraPedida). Fuera de Spacio AM, la barra como siempre.
    private var limpio: Bool { !PantallaPropiaReglas.conBarra(direccion: nav.direccion, pedida: nav.barraPedida) }
    /// El inicio y la prueba sin barra: la página llega hasta arriba (la hora encima, sobre el fondo de la página). Las demás
    /// pantallas propias quedan bajo la hora, como estaban (varias páginas del Hub no manejan safe-area-inset-top).
    private var hastaArriba: Bool { PantallaPropiaReglas.hastaArriba(direccion: nav.direccion, enInicio: nav.enInicio, pedida: nav.barraPedida) }

    /// Alto de la zona de la hora (barra de estado) de la ventana: ahí vive la franja de deslizar del inicio.
    private var arribaVentana: CGFloat {
        _ = horaVista
        return UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets.top ?? 0
    }

    // (dividido en partes: todo junto era demasiado para el compilador)
    // Cada parte devuelve AnyView, no «some View» (24-dic-2026): con «some View» el tipo de una parte lleva adentro el de todas
    // las de abajo, y armarlo al abrir pasaba de 1 MB, la pila del hilo principal del iPhone: Alma se cerraba al abrir. En el
    // simulador no se ve, su pila es de 8 MB. Lo cuida «Abre la app» (.github/workflows/abre-la-app.yml).
    var body: some View {
        conHojas
            // Los 4 en la isla (Hub Decisión 058): en el iPhone, mientras la isla crece con un aviso, la hora de iOS se esconde.
            // Alma en la isla (Hub Decisión 059): en el iPhone, acompañando una página, la línea llega a la hora y se esconde.
            .statusBarHidden(FranjaReglas.ocultaHora(pedida: horaIsla, enInicio: nav.enInicio, esIpad: UIDevice.current.userInterfaceIdiom == .pad)
                             || AlmaEnIslaReglas.ocultaHora(islaModo, islaAparato) || sinArriba || horaOrdenar)   // Ordenar: Los 4 adentro (escondeHora)
            .onReceive(NotificationCenter.default.publisher(for: .islaHora)) { n in horaIsla = !((n.object as? Bool) ?? true) }
            // Una pantalla de la app encima del inicio apaga la isla de la página (Hub Decisión 142; Puente.swift, IslaTapada)
            .modifier(IslaTapada(web: nav.webDelInicio, enInicio: nav.enInicio, propias: pantallasPropias))
            // Ordenar va en una hoja: quien la presenta manda en la barra de estado. Vuelve con animación al pasar a afuera.
            .onReceive(NotificationCenter.default.publisher(for: .ordenarHora)) { n in
                withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .easeInOut(duration: 0.35)) { horaOrdenar = (n.object as? Bool) ?? false }
            }
            // Alma se llevó hacia un lado en el inicio: el navegador, con la barra lista para buscar. "" = volvió al centro.
            .onReceive(NotificationCenter.default.publisher(for: .modoNavegador)) { n in
                let pos = n.object as? String ?? ""
                // El botón Navegador del inicio (Juan, 7-dic-2026): abre el navegador en su pestaña (Google, si no hay ninguna).
                if pos == "abrir" { nav.pedirBusqueda = false; nav.barraPedida = false; nav.abrirNavegador(); return }
                else if Navegador.posiciones.contains(pos) { nav.guardarPosicion(pos); nav.barraPedida = true; nav.pedirBusqueda = true }
                else { nav.pedirBusqueda = false; nav.barraPedida = false }
            }
            // El fondo: en la página que gira sola, el cielo de la fase (el Giro sin cortes, GiroVista.swift); si no, el de siempre.
            .background(Color(uiColor: (nav.esSpacio ? giro.cielo : nil) ?? UIColor(Color.almaFondo)).ignoresSafeArea())
            // El volumen casi en cero a media llamada (guardia 5-dic-2026): también con la llamada en la roca del inicio.
            .overlay(alignment: .top) { if voz.volumenBajo { AvisoVolumenVista().padding(.top, 6).transition(.opacity) } }
            // Alma te sigue (Juan, 11-dic-2026): el iconito de la cámara arriba, chiquito, con el estabilizador conectado.
            // Un toque apaga o prende «Seguirme»; mantener presionado abre la cámara con el recuadro (CamaraSeguimiento.swift).
            .overlay(alignment: .topLeading) { IconitoCamara().padding(.leading, 6) }
            .animation(.easeInOut(duration: 0.3), value: voz.volumenBajo)
            .fullScreenCover(isPresented: $salud) { SaludVista() }
            .background { Color.clear.fullScreenCover(isPresented: llamada) { LlamadaVista(voz: voz) { llamadaOculta = true } } }
            .onChange(of: voz.estado) { _, e in
                let viva = e == .hablando || e == .conectando
                if !viva { llamadaOculta = false }
                AlmaExpandida.shared.llamada(viva: viva)
            }
            .onReceive(NotificationCenter.default.publisher(for: .abrirSalud)) { _ in Portal.shared.pasar(tono: .claro) { salud = true } }
            // Manos de Alma (navegador): Alma lee o actúa en la página; la pantalla de la llamada se baja para que la veas.
            .onReceive(NotificationCenter.default.publisher(for: .manosAlma)) { _ in llamadaOculta = true }
            // Tarjeta de la llamada: «Abrir conversación» baja la pantalla de la llamada (sigue en la roca) y abre el Hub.
            .onReceive(NotificationCenter.default.publisher(for: .abrirDesdeTarjeta)) { n in
                guard let u = n.object as? URL else { return }
                llamadaOculta = true
                nav.cargarEnAlma(u)
            }
            // Alma lanzada hacia abajo en la llamada (AlmaExpandida.swift; Hub Decisión 227): el chat escrito, y la llamada sigue.
            .onReceive(NotificationCenter.default.publisher(for: AlmaExpandida.escribir)) { _ in escribirEnLlamada() }
            // Alma cerrada por la Llave del anillo (LlaveAnillo.swift): una ventana encima de todo, oculta si la llave está apagada.
            .onAppear { Portal.shared.instalar(); LlaveAnillo.shared.instalar() }
            .sheet(isPresented: $almaAbierta, onDismiss: chatCerrado) { chatConLlamada }
    }

    /// El chat de Alma encima de la página y, con la llamada en curso, el botón «Solo texto» / «Con voz» (SoloTextoReglas;
    /// Juan, 2-dic-2026: «en llamada y entramos al chat deberíamos de poder silenciar la voz y continuar solo con texto, o
    /// viceversa»). Dónde va el botón es provisional: arriba a la derecha del chat, hasta que Juan elija mirando.
    private var chatConLlamada: some View {
        PanelAlma(titulo: chatDeVoz == nil ? nav.dondeVe.titulo : "", desde: chatDeVoz == nil ? nav.dondeVe.direccion : "", captura: captura, mostrar: chatDeVoz)
            .overlay(alignment: .topTrailing) { botonSoloTexto }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
    }

    @ViewBuilder private var botonSoloTexto: some View {
        if SoloTextoReglas.disponible(estado: voz.estado.rawValue) {
            Button { voz.alternarSoloTexto() } label: {
                Label(SoloTextoReglas.boton(voz.modoTexto), systemImage: SoloTextoReglas.icono(voz.modoTexto))
                    .font(.custom("Montserrat", size: 12.5).weight(.semibold))
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .background(Capsule().fill(Color.almaTinta.opacity(0.88)))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .padding(.top, 14).padding(.trailing, 14)
            .accessibilityLabel(SoloTextoReglas.accesible(voz.modoTexto))
        }
    }

    /// Las hojas que suben sobre la pantalla (anillo, Wearables, Guía de camino, tarjetas de clubes), aparte del body
    /// para que el compilador no se tarde de más.
    private var conHojas: AnyView {
        AnyView(
        conVozID
            // Wearables (el anillo, los lentes y los audífonos): desde Ajustes o cuando Alma la abre (anillo_estado con mostrar);
            // a pantalla completa en iPhone y iPad (nada de hojas chicas); la llamada se baja.
            .background { Color.clear.fullScreenCover(isPresented: $wearables) { WearablesVista(inicial: wearableInicial) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirWearables)) { n in
                llamadaOculta = true; wearableInicial = n.object as? String; wearables = true
            }
            // Guía de camino: la pantalla de dos paneles a pantalla completa (se baja con la flecha; la guía sigue por voz); la llamada se baja.
            .background { Color.clear.fullScreenCover(isPresented: $mapaCamino) { MapaCaminoVista() } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirGuiaCamino)) { _ in abrirGuiaCamino() }
            .background { Color.clear.sheet(isPresented: $tarjetasClub) { TarjetasClubVista().presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirTarjetasClub)) { _ in llamadaOculta = true; tarjetasClub = true }
            .modifier(TarjetaTelefonoHoja { llamadaOculta = true })   // Ajustes → Tarjeta de Alma → «Tu tarjeta» (Hub Decisión 071)
            .background { Color.clear.sheet(isPresented: $vocesLocales) { VocesLocalesVista().presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirVocesLocales)) { _ in vocesLocales = true }
            .background { Color.clear.fullScreenCover(isPresented: $creator) { CreatorVista() } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirCreator)) { _ in
                guard !CreatorReglas.esCreator(nav.web.url) else { llamadaOculta = true; return }   // ya lo ve en el navegador
                llamadaOculta = true; creator = true
            }
            // Sesiones de los 4 (SesionesVista.swift): Los 4 en burbujas sobre el inicio, que queda detrás velado (Lo que pienso).
            .background { Color.clear.fullScreenCover(isPresented: $sesiones) { SesionesVista(inicioDetras: nav.enInicio) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirSesiones)) { n in abrirLos4(n) }
        )
    }

    /// Voice ID (VozID.swift, Hub #2011): aparte, para que el compilador no se tarde de más con conHojas.
    private var conVozID: AnyView {
        AnyView(
        conDiagnostico
            .background { Color.clear.sheet(isPresented: $vozID) { VozIDVista().presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirVozID)) { _ in vozID = true }
            // Mi voz (MiVoz.swift): la primera grabación guiada, junto a Voice ID.
            .background { Color.clear.sheet(isPresented: $miVoz) { MiVozVista().presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirMiVoz)) { _ in miVoz = true }
        )
    }

    /// Diagnóstico: el del anillo y el Explorador del estabilizador (Estabilizador.swift); aparte para que el compilador no se tarde de más.
    private var conDiagnostico: AnyView {
        AnyView(
        conProgreso
            .background { Color.clear.sheet(isPresented: $diagAnillo) { DiagnosticoAnilloVista().presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirDiagnosticoAnillo)) { _ in diagAnillo = true }
            .background { Color.clear.sheet(isPresented: $estabilizador) { EstabilizadorVista().presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirEstabilizador)) { _ in llamadaOculta = true; estabilizador = true }
            // Cámara de Alma (CamaraVista.swift): a pantalla completa, con alma://camara.
            .background { Color.clear.fullScreenCover(isPresented: $camara, onDismiss: { ContextoMomento.shared.marcarCamara() }) { CamaraVista().environment(\.morphCamara, camaraMorph) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirCamara)) { n in abrirCamara(n.object as? MorphCamaraReglas.Marco) }
            // Clubs (Hub Decisión 067): el módulo a pantalla completa con la Ventanilla de Alma (ClubsEnAlma); la llamada se baja.
            .background { Color.clear.fullScreenCover(isPresented: $clubs) { ClubsVista(ventanilla: ClubsEnAlma.shared) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirClubs)) { _ in llamadaOculta = true; clubs = true }
            // Xbox de Entretenimiento (XboxVista.swift): a pantalla completa con Better xCloud; la llamada se baja.
            .modifier(XboxCubierta(llamadaOculta: $llamadaOculta))
            // La Sala de Alma (SalaVista.swift): a pantalla completa, sin barras ni hora; la llamada de Alma se baja.
            .background { Color.clear.fullScreenCover(isPresented: $sala) { SalaVista(direccion: salaDireccion).id(salaDireccion) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirSala)) { n in
                guard let u = n.userInfo?["url"] as? URL else { return }
                salaDireccion = u; llamadaOculta = true; sala = true
            }
            // Ordenar el teléfono (OrdenarVista.swift): Ajustes, alma://ordenar o Siri; la llamada se baja.
            // La Carpeta de archivos («Ordenar ahora») y los avisos del Ritmo llegan con su arranque (CarpetaReglas.Arranque).
            .background { Color.clear.sheet(isPresented: $ordenar) { OrdenarVista(arranque: ordenarArranque).presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirOrdenar)) { n in
                ordenarArranque = n.userInfo?["arranque"] as? CarpetaReglas.Arranque; llamadaOculta = true; ordenar = true
            }
        )
    }

    /// Abre la Cámara. Con el botón del menú de dónde salir (el Morph: Moments v3, T8; Puente.swift), sin la subida de
    /// siempre: la Cámara aparece detrás del botón, que viaja y se convierte en el obturador (MorphCamaraCapa, CamaraVista.swift).
    /// Con la Cámara ya abierta no cambia nada (CamaraEnVivoVista toma el tipo pedido).
    private func abrirCamara(_ morph: MorphCamaraReglas.Marco?) {
        llamadaOculta = true
        guard !camara else { return }
        camaraMorph = morph
        guard morph != nil else { camara = true; return }
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { camara = true }
    }

    /// La cámara del grupo de Clubs pidió un Moment (T18): Clubs se cierra primero (dos pantallas completas no se presentan a la
    /// vez) y la Cámara abre en Moments; el Moment se comparte al grupo con «Compartir en un grupo» (T5).
    private func momentDesdeClubs() {
        CamaraEnVivo.tipoAlAbrir = .moments
        guard clubs else { abrirCamara(nil); return }
        clubs = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { abrirCamara(nil) }
    }

    /// La Guía de camino sube su mapa. Si Clubs está abierto (la Reunión del grupo pidió «Guíame con el Mapa de Alma», T6),
    /// Clubs se cierra primero: dos pantallas completas no se presentan a la vez y el mapa se quedaría sin salir.
    private func abrirGuiaCamino() {
        llamadaOculta = true
        guard clubs else { mapaCamino = true; return }
        clubs = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { mapaCamino = true }
    }

    /// Progreso de cada pedido (ProgresoVista.swift): alma://progreso o el toque en un fijado de la isla; la llamada se baja.
    /// Aparte y no en conDiagnostico, que ya llega al tope del compilador.
    private var conProgreso: AnyView {
        AnyView(
        conAlice.modifier(ProgresoHoja(llamadaOculta: $llamadaOculta))
        )
    }

    /// Modo Alice (ModoAliceVista.swift, Hub #988): a pantalla completa; aparte para que el compilador no se tarde de más.
    private var conAlice: AnyView {
        AnyView(
        conAliceEnLinea
            .background { Color.clear.fullScreenCover(isPresented: $alice) { ModoAliceVista() } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirAlice)) { _ in llamadaOculta = true; listaAlice = false; ajustesAlice = false; alice = true }
            // La cámara del grupo de Clubs pidió un Moment (T18); aquí y no en conDiagnostico, que ya llega al tope del compilador.
            .onReceive(NotificationCenter.default.publisher(for: .clubsPideMoment)) { _ in momentDesdeClubs() }
            .onChange(of: alice) { _, on in AliceEnLinea.shared.pantallaAbierta = on }
            // Ajustes → Música → «Spotify en la app» (SpotifyVista.swift)
            .background { Color.clear.sheet(isPresented: $spotify) { SpotifyVista().presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirSpotify)) { _ in spotify = true }
        )
    }

    /// Modo Alice en línea (AliceEnLinea.swift): el inicio del Hub se vuelve Modo Alice; aparte para que el compilador no se tarde de más.
    private var conAliceEnLinea: AnyView {
        AnyView(
        conRoca
            // En línea (el inicio se vuelve Modo Alice): los traductores de Apple aquí, salvo con la pantalla nativa abierta (monta los suyos).
            .background { TraductoresAlice(oculto: alice) }
            .background { Color.clear.sheet(isPresented: $listaAlice) {
                ListaAlice(cerrar: { listaAlice = false }).presentationDetents([.large]).presentationDragIndicator(.visible).presentationCornerRadius(28)
            } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirListaAlice)) { _ in guard !alice else { return }; ajustesAlice = false; listaAlice = true }
            .background { Color.clear.sheet(isPresented: $ajustesAlice) {
                AjustesAlice(soloOido: nil, apagar: { ajustesAlice = false; ModoAlice.shared.apagar() })
                    .presentationDetents([.medium, .large]).presentationDragIndicator(.visible).presentationCornerRadius(28)
            } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirAjustesAlice)) { _ in guard !alice else { return }; listaAlice = false; ajustesAlice = true }
        )
    }

    /// La roca del navegador: se aparta de los cuadros de texto, brilla mientras escucha y cuenta los toques.
    private var conRoca: AnyView {
        AnyView(
        conIsla
            .overlay { karaokeMinimizado }   // la llamada con su pantalla abajo: el karaoke sigue junto a la roca
            .onChange(of: nav.enInicio) { _, en in nav.mostrarBarra(); if !en { nav.barraPedida = false; macro.pedirMejoras() } }   // al abrir el navegador: las directas a prueba (mejora continua T5)   // cada pantalla empieza con la barra a la vista
            .onChange(of: nav.esSpacio) { _, s in roca.web.isHidden = s || islaModo != nil; if !s { roca.abajo(textoActivo) } }   // al salir: a tu lugar (por si la moviste en el inicio)
            // Con el teclado arriba (un cuadro de texto de la página o la barra), Alma va abajo al centro; al terminar, vuelve a su lugar.
            .onChange(of: textoActivo) { _, on in alma(abajo: on) }
            .onChange(of: mejora.estado) { _, _ in brilloRoca() }
            .onChange(of: voz.estado) { _, _ in brilloRoca() }   // la roca brilla durante la llamada de los tres toques
            // La llamada es con Claudio (la rueda, el Modo calle o Alma lo pasó): la roca de la capa y la de la página lo saben
            // (data-voz-agente, RuedaReglas.jsAgente; Hub #1209 T6) y viajan como Claudio; al volver Alma, se quita.
            .onChange(of: voz.agente) { _, a in
                let c = a == .claudio
                roca.agente(c)
                if RuedaReglas.esHub(nav.web.url) { nav.web.evaluateJavaScript(RuedaReglas.jsAgente(claudio: c)) }   // solo a páginas del Hub
            }
            .onChange(of: voz.mostrado) { _, m in if let m { ponerEnChat(m) } }
            // Pausa de privacidad: Alma sabe en la llamada que ya no ve (y cuándo vuelve a ver). Nunca va lo de la pantalla.
            .onChange(of: nav.privada) { _, m in voz.avisarPrivacidad(m) }
            .onAppear {
                roca.web.isHidden = nav.esSpacio || islaModo != nil
                roca.alToques = { n in tocaron(n) }
                nav.puntoRoca = { puntoRoca() }
                nav.rocaPortal = { rocaPortal() }
                abrirChatOrbita()   // la app se abrió tocando una notificación
            }
            .onReceive(NotificationCenter.default.publisher(for: .abrirChatOrbita)) { _ in abrirChatOrbita() }
            // Dentro de la app, los mensajes de Alma llegan solo por la isla (Hub Decisión 099): el inicio los vuelve a pedir.
            .onReceive(NotificationCenter.default.publisher(for: .mensajeALaIsla)) { _ in if nav.esDominioSpacio { nav.web.evaluateJavaScript(AjustesNotif.jsALaIsla) } }
        )
    }

    private var textoActivo: Bool { nav.campo != nil || nav.escribiendo }

    /// Alma en la isla (Hub Decisión 059 (docs/decisiones/059-alma-vive-en-la-isla.md)): fuera del inicio, leyendo una página
    /// (acompaña) o con la llamada minimizada o la conferencia (escucha), Alma vive arriba, en la isla, y la roca de la capa
    /// (o la de la página del Hub) se esconde: una sola Alma. Aparte para que el compilador no se tarde de más.
    private var conIsla: AnyView {
        AnyView(
        pantalla
            .onReceive(NotificationCenter.default.publisher(for: .conferenciaCambio)) { n in conferencia = (n.object as? Bool) ?? false }
            .onChange(of: islaModo) { _, m in roca.web.isHidden = nav.esSpacio || m != nil; islaEnPagina(m) }
            // Una página nueva del Hub vuelve a traer su roca (sa-nav se monta un poco después de cargar: se mira dos veces).
            .onChange(of: nav.cargando) { _, c in
                guard !c else { return }
                islaEnPagina(islaModo)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { islaEnPagina(islaModo) }
            }
        )
    }

    /// Dónde vive la isla: la de verdad (iPhone con Dynamic Island) o la simulada (Hub Decisión 069: iPad, iPhone con muesca,
    /// acostado, iPad en ventana); nil: la roca de siempre.
    private var islaAparato: AlmaEnIslaReglas.Aparato? {
        guard let v = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return nil }
        return AlmaEnIslaReglas.isla(ancho: v.bounds.width, alto: v.bounds.height, arriba: v.safeAreaInsets.top, pantalla: v.screen.bounds.size)
    }
    /// La Isla simulada libre fuera del inicio: la página baja lo que ella ocupa arriba (AlmaEnIslaReglas.banda), nunca la tapa.
    private var bandaIsla: CGFloat {
        if navega { return AlmaEnIslaReglas.bandaNavega(AlmaEnIslaReglas.siempre(islaAparato, ancho: ventana.width, arriba: arribaVentana)) }
        return barritaNativa ? AlmaEnIslaReglas.banda(islaAparato, islaModo) : 0
    }
    /// Fuera del inicio y de las páginas que pintan su propia isla (la Sala, Pagar), la Isla simulada la pone la app.
    /// Tocar Los 4 (Juan, 17-dic-2026): quietos → una pestaña nueva con la Pregunta de Los 4; si no, sus pestañas.
    /// Sin «toque» (un botón «Sesiones» explícito o la isla de iOS), siempre sus pestañas.
    private func abrirLos4(_ n: Notification) {
        llamadaOculta = true
        let toque = (n.userInfo?["toque"] as? Bool) == true
        // El ejemplo del banner va siempre a la Pregunta, también si Los 4 trabajan: se tocó para ver ese ejemplo escrito.
        if toque, let e = n.userInfo?["ejemplo"] as? String { nav.nuevaPestana(); pregunta.abrir(ejemplo: e); return }
        // Le toca entrar en una página: el toque la abre grande, sin pasar por las pestañas (EntrarReglas).
        if toque, let a = TeToca.shared.aviso, a.abreGrande, let rol = SesionesReglas.Rol(rawValue: a.rol) { TeToca.shared.abrir(rol); return }
        if toque && Los4ToqueReglas.destino(SesionesAgentes.shared.vista, teToca: TeToca.shared.aviso != nil) == .pregunta {
            nav.nuevaPestana(); pregunta.abrir()
        } else { sesiones = true }
    }

    private var barritaNativa: Bool { !nav.enInicio && !AlmaEnIslaReglas.paginaConIsla(nav.direccion) }

    /// De qué tamaño vive Alma en la isla ahora (nil: no vive ahí).
    private var islaModo: AlmaEnIslaReglas.Modo? {
        if navega { return .navega }
        guard islaAparato != nil else { return nil }
        let enLlamada = voz.estado == .hablando || voz.estado == .conectando
        return AlmaEnIslaReglas.modo(enInicio: nav.enInicio, propia: nav.esSpacio, conferencia: conferencia, llamada: enLlamada,
                                     pantallaLlamada: llamada.wrappedValue, chat: AlmaEnIslaReglas.paginaChat(nav.direccion), navega: navega, conLinea: AlmaEnIslaReglas.conLinea(islaAparato))
    }

    /// La página del Hub esconde su botón roca mientras Alma vive en la isla de la app (SANav.enIsla).
    private func islaEnPagina(_ m: AlmaEnIslaReglas.Modo?) {
        guard nav.esDominioSpacio else { return }
        nav.web.evaluateJavaScript(AlmaEnIslaReglas.jsEnIsla(m != nil && !nav.enInicio))
    }

    /// El karaoke con Alma minimizada (Juan, 4-dic-2026: «cuando Alma está minimizada… el cuadro de subtítulos no se ve en la
    /// pantalla»): con la pantalla de la llamada abajo, la caja chica del karaoke (la misma KaraokeCaja, en vidrio oscuro para
    /// que se lea sobre cualquier página) va junto a la roca, hacia el centro, sin tocarla (KaraokeReglas.minimizadaLugar).
    /// Con la voz local, lo último que dijo Alma mientras habla. No recibe toques: la página de abajo sigue igual.
    @ViewBuilder private var karaokeMinimizado: some View {
        let enLlamada = voz.estado == .hablando || voz.estado == .conectando
        if KaraokeReglas.minimizadaVisible(llamada: enLlamada, pantallaArriba: llamada.wrappedValue, inicioSpacio: nav.enInicio && nav.esSpacio, chat: almaAbierta) {
            GeometryReader { g in
                let alto = Double(g.size.height), p = puntoRoca()
                let lugar = KaraokeReglas.minimizadaLugar(pos: nav.esSpacio ? nav.posAlma : "br", centroY: nav.esSpacio ? nil : p.map { Double($0.y) }, alto: alto)
                TimelineView(.animation(minimumInterval: 0.05, paused: voz.karaoke.isEmpty)) { ctx in
                    let k = voz.conKaraoke ? KaraokeReglas.vista(voz.karaoke, ahora: ctx.date.timeIntervalSinceReferenceDate) : nil
                    let local = !voz.conKaraoke && voz.almaHabla ? voz.lineas.last(where: { $0.alma })?.texto : nil
                    VStack {
                        if !lugar.arriba { Spacer(minLength: 0) }
                        Group {
                            if let k { KaraokeCaja(vista: k, chica: true, oscura: true) }
                            else if let t = local {
                                Text(t).lineLimit(2).truncationMode(.head).font(.custom("Cormorant Garamond", size: 19)).foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 10)
                                    .background(KaraokeCaja.fondoOscuro)
                            }
                        }
                        .frame(maxWidth: 360).padding(.horizontal, 16)
                        .transition(.opacity.combined(with: .move(edge: lugar.arriba ? .top : .bottom)))
                        if lugar.arriba { Spacer(minLength: 0) }
                    }
                    .padding(lugar.arriba ? .top : .bottom, lugar.margen)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .animation(.easeOut(duration: 0.3), value: k == nil && local == nil)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    /// En las páginas de Spacio AM Alma es la de la página (sa-nav); en las demás, la de la capa de la app.
    private func alma(abajo on: Bool) {
        if nav.esSpacio {
            if !on && nav.enInicio { return }   // en el inicio, al cerrar la búsqueda Alma vuelve al centro (almaAlCentro)
            nav.web.evaluateJavaScript(on ? "window.SANav && SANav.ir && SANav.ir('bc')" : "window.SANav && SANav.volver && SANav.volver()")
        } else { roca.abajo(on) }
    }

    /// 1 toque: al inicio (en el navegador no hay menú que abrir; con la llamada abierta, muestra la llamada) · 2: escribe
    /// en el cuadro de texto activo, o Alma sobre la página · 3: captura y Alma por voz
    private func tocaron(_ n: Int) {
        if n >= 3 { capturar() }
        else if n == 2 { if let c = nav.campo, !c.clave { mejorar() } else { captura = nil; almaAbierta = true } }
        else if voz.estado == .hablando || voz.estado == .conectando { llamadaOculta = false }
        else { cerrarNavegador() }
    }

    /// ✕ (y un toque a la roca): cierra el navegador y vuelve al inicio de Alma, con su transición de siempre.
    private func cerrarNavegador() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        nav.irAlInicio()
    }

    /// La roca de la capa brilla mientras Alma escucha: al mejorar un cuadro de texto o en una llamada.
    private func brilloRoca() {
        roca.escuchar(mejora.estado == .escuchando || mejora.estado == .pensando || voz.estado == .hablando || voz.estado == .conectando)
    }

    /// Alma puso algo en pantalla (mostrar_en_chat): el chat se abre con eso y la llamada sigue. Si la pantalla de la llamada
    /// está encima, primero se baja (no se pueden mostrar las dos). Con el chat ya abierto, la página recibe lo nuevo.
    /// Con Alma llena en la llamada el chat no la tapa si nadie lo pidió: su título va al Cuadrito y se abre con Ver.
    private func ponerEnChat(_ m: VozNativa.Mostrado, pedido: Bool = false) {
        if !pedido, !almaAbierta, AlmaExpandida.shared.llega(m.titulo, pidio: voz.pideVer != .no, enInicio: nav.enInicio && nav.esSpacio, ver: { ponerEnChat(m, pedido: true) }) { return }
        chatDeVoz = m
        guard !almaAbierta else { return }
        let tapada = llamada.wrappedValue
        llamadaOculta = true; captura = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + (tapada ? 0.5 : 0.05)) { almaAbierta = true }
    }

    /// El chat escrito durante la llamada. No es «chatDeVoz»: al cerrarlo la llamada no cuelga, vuelve a su pantalla.
    private func escribirEnLlamada() {
        guard !almaAbierta else { return }
        llamadaOculta = true; captura = nil; volverALlamada = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { almaAbierta = true }
    }

    /// Tocaron una notificación (Juan, 27-nov-2026: «directamente a la conversación o al ítem que se está notificando para
    /// tomar acción»): la conversación del huésped en el Hub, la tarjeta abierta en Pendientes, el chat del pedido (SANav.chat
    /// con orbita, Hub #583) o su renglón en Notificaciones. La pantalla de la llamada se baja para que se vea.
    private func abrirChatOrbita() {
        guard let p = Notificaciones.porAbrir else { return }
        Notificaciones.porAbrir = nil
        llamadaOculta = true
        nav.alInicio(NotifPush.destinoJS(p.destino, texto: p.texto, previo: p.previo), temprano: NotifPush.entraTemprano(p.destino))   // primero el inicio completo (SADestino.inicio), luego su destino
    }

    /// Se cerró el chat. Si lo abrió la voz, la llamada cuelga y la app queda en el inicio (escuchando como siempre).
    private func chatCerrado() {
        if volverALlamada { volverALlamada = false; llamadaOculta = false; return }
        guard chatDeVoz != nil else { return }
        chatDeVoz = nil
        voz.colgar()
        if !nav.enInicio { nav.irAlInicio() }
    }

    /// Lo que hace un gesto en la franja de arriba: deslizar hacia abajo trae la barra; un toque corto, en una página que llega
    /// hasta arriba (el inicio, la prueba), llega a la página en ese mismo punto (la página empieza en el borde de la pantalla: mismas coordenadas).
    private func franjaGesto(_ g: DragGesture.Value) {
        let gesto = FranjaReglas.gesto(dx: g.translation.width, dy: g.translation.height)
        if gesto == .barra { pedirBarra(); return }
        if FranjaReglas.pasaToque(gesto, hastaArriba: hastaArriba) {
            nav.web.evaluateJavaScript(FranjaReglas.jsToque(x: g.location.x, y: g.location.y), completionHandler: nil)
        }
    }

    /// Deslizar desde arriba en una pantalla propia: la barra sale (en el inicio, como siempre; fuera, ya lista para escribir).
    private func pedirBarra() {
        nav.barraPedida = true
        nav.mostrarBarra(esconder: false)
        if !nav.enInicio { nav.pedirBusqueda = true }
    }

    /// La barra de dirección está a la vista (flota abajo, encima de la página).
    private var barraVisible: Bool { !limpio && !navega && !nav.barraOculta }
    /// El navegador con Alma en la isla (NavegadorIsla): nada flota encima de la página.
    private var navega: Bool { PantallaPropiaReglas.navega(direccion: nav.direccion, enInicio: nav.enInicio) }
    /// Los controles de abajo; con el teclado de la página o de la isla arriba no estorban (un cursor puesto por la página, sin
    /// teclado, no los quita: SalidaReglas). Con el de su propio cuadro, suben encima de él y la página se queda detrás.
    private var conAbajo: Bool { SalidaReglas.barra(salida) }
    /// Lo que hay en la pantalla, para que siempre haya cómo volver al inicio y ver las pestañas (SalidaReglas).
    private var salida: SalidaReglas.Pantalla {
        SalidaReglas.Pantalla(direccion: nav.direccion, deAlma: nav.actual == 0, motivo: nav.noAbrio, casita: nav.casita,
                              campo: nav.campo != nil, escribiendo: nav.escribiendo, teclado: nav.teclado, cuadro: isla.abajo, panel: isla.abierta)
    }
    /// Alma ya está en otra cosa: la isla no dice su frase.
    private var ocupado: Bool {
        enOtraCosa || nav.encogida || nav.verPestanas || NavegadorVoz.shared.fase != .quieta || SesionesAgentes.shared.prestamo != nil
    }
    /// La página pide una llave de acceso que aquí no funciona (LlaveAcceso). Si la página no abrió, manda ese aviso (NoAbrioAqui).
    private var avisoLlave: Bool { !nav.enInicio && nav.noAbrio == nil && !macro.aLaVista && llaveAcceso.texto(nav.web, nav.direccion) != nil }
    private var enOtraCosa: Bool {
        nav.privada != nil || avisoLlave || textoActivo || macro.aLaVista || pregunta.abierta || !tarjeta.datos.isEmpty || islaEscucha || mejora.estado != .apagada
    }
    /// La pantalla está libre para un video; lo de la página lo sabe VideoCompleto.permiso.
    private var videoCabe: Bool {
        navega && !enOtraCosa && !isla.abierta && !isla.abajo && anchoPasos == 0 && nav.noAbrio == nil && nav.tocaTuya == nil && !pantallasPropias.contains(true)
    }
    /// Corre un video y las barras se quitan: la página ocupa toda la pantalla. Cada barra vuelve con su orilla. Con VoiceOver o los
    /// controles por botón se quedan: ahí no hay cómo tocar una orilla.
    private var aTodaPantalla: Bool { video.corre && video.permiso(videoCabe) && !conVoiceOver && !conInterruptores }
    private var sinArriba: Bool { aTodaPantalla && !video.arriba }
    private var pantallaDelVideo: PantallaDelVideo {
        PantallaDelVideo(activo: aTodaPantalla, lugar: videoCabe, sitio: nav.sitio, quieto: sinMovimiento,
                         seguraArriba: arribaVentana, seguraAbajo: abajoVentana, barraArriba: arribaVentana + arribaPagina, barraAbajo: abajoVentana + altoAbajo)
    }
    private var barraDeArriba: BarraDelVideo { BarraDelVideo(escondida: sinArriba, borde: .arriba, alto: arribaVentana + arribaPagina + 60, quieto: sinMovimiento) }
    private var islaEscucha: Bool { conferencia || voz.estado == .hablando || voz.estado == .conectando }
    /// Lo que la página le deja a la línea de los Pasos del pedido; sin pedido en esta pestaña, nada.
    private var anchoPasos: CGFloat {
        guard navega, pasos.en(nav.web) else { return 0 }
        return CGFloat(PasosPedidoReglas.ancho(pasos.estilo, pantalla: Double(ventana.width), alto: Double(ventana.height)))
    }
    /// A la derecha y en su propio espacio: la página le cede el ancho.
    @ViewBuilder private var capaPasos: some View {
        if anchoPasos > 0 {
            HStack(spacing: 0) {
                ZStack { PasoAbierto().transition(.opacity) }.frame(maxWidth: .infinity, maxHeight: .infinity)
                LineaPasos(ancho: anchoPasos)
            }
            .padding(.top, arribaPagina)
            .animation(sinMovimiento ? nil : .easeOut(duration: 0.2), value: pasos.abierto)
            .transition(sinMovimiento ? .opacity : .move(edge: .trailing))
        }
    }
    /// Lo que va arriba de la página: la isla que no cabe junto a la hora y las pestañas del iPad.
    private var arribaPagina: CGFloat { bandaIsla + (filaPestanas ? 46 : 0) }

    /// Tocar la isla del navegador abre el campo; dejarla apretada, lo de los tres toques de la roca (con un cuadro de texto
    /// de la página activo, lo de dos: Alma escribe en él).
    private func tocaronIsla(_ n: Int) {
        if n == 1 { withAnimation(sinMovimiento ? nil : .easeOut(duration: 0.18)) { isla.abrir(nav) } }
        else { isla.calla(); tocaron(nav.campo.map { !$0.clave } == true ? 2 : 3) }
    }

    private var capaIsla: some View {
        ZStack { islaDelNavegador }
            .onChange(of: nav.cargando) { _, c in if c { isla.calla(); Los4Senalan.shared.calla() } else { isla.llego(nav) { ocupado }; Los4Senalan.shared.llego(nav) } }
            .onChange(of: ocupado) { _, o in if o { isla.calla() } }
            .onChange(of: presenciaLos4, initial: true) { _, p in Los4Senalan.shared.cambia(p, nav) }
            .onChange(of: nav.actual) { _, _ in isla.calla(); isla.cerrar(); Los4Senalan.shared.calla() }
            // Una pestaña nueva pide escribir: el campo de la isla (en el inicio, la barra de siempre).
            .onChange(of: nav.pedirBusqueda) { _, b in if b { DispatchQueue.main.async { nav.pedirBusqueda = false; isla.abrir(nav, vacia: true) } } }
            .onAppear {   // desde el inicio: solo si la pestaña es nueva (una búsqueda ya hecha en la barra no lo abre)
                guard nav.pedirBusqueda else { return }
                DispatchQueue.main.async { nav.pedirBusqueda = false; if nav.recien { isla.abrir(nav, vacia: true) } }
            }
            .onDisappear { isla.cerrar(); isla.calla(); Los4Senalan.shared.cambia(.nadie, nav) }
    }
    /// Lo que dice la isla del navegador ahora (vacío: nada): con texto, la fila de Los 4 se esconde (Decisión 142 del Hub).
    private var fraseIsla: String { mejora.estado == .apagada ? isla.frase : mejora.textoAviso }
    /// Quién de Los 4 puede salir a señalar: los 4 en su fila, solo el Revisor (con «Te toca a ti») o nadie.
    private var presenciaLos4: Los4SenalanReglas.Presencia {
        Los4SenalanReglas.presencia(navega: navega, enInicio: nav.enInicio, propia: nav.pantallaPropia || nav.esSpacio,
                                    frase: !fraseIsla.isEmpty, panel: isla.abierta || isla.abajo || avisoLlave || nav.noAbrio != nil, video: aTodaPantalla,
                                    pasos: anchoPasos > 0, pregunta: pregunta.abierta, privada: nav.privada?.rawValue)
    }

    @ViewBuilder private var islaDelNavegador: some View {
        let v = ventana, enLlamada = voz.estado == .hablando || voz.estado == .conectando
        let volver: (() -> Void)? = enLlamada ? { llamadaOculta = false } : nil
        let ap = AlmaEnIslaReglas.siempre(islaAparato, ancho: v.width, arriba: arribaVentana)
        if AlmaEnIslaReglas.puertaArriba(ap) {   // un toque que iOS entrega como «subir al inicio», con la página ya arriba
            PuertaDeArriba(pagina: nav.web.scrollView, enTope: nav.enTope) {
                if AlmaEnIslaReglas.abreArriba(enTope: nav.enTope, hace: Date().timeIntervalSince(nav.topeDesde), ocupado: isla.abierta || isla.abajo || textoActivo || nav.verPestanas) { tocaronIsla(1) }
            }
            .frame(height: ap.arriba)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
        }
        if !(isla.abierta && AlmaEnIslaReglas.enTira(ap)) {   // la tira queda debajo del panel
            AlmaEnIslaVista(modo: .navega, ap: ap, titulo: nav.sitio,
                            navegando: .init(frase: fraseIsla, segura: nav.segura, escucha: islaEscucha)) { n in tocaronIsla(n) }
        }
        if isla.abierta || isla.abajo {
            Color(red: 30 / 255, green: 28 / 255, blue: 28 / 255).opacity(0.28).ignoresSafeArea()
                .onTapGesture { cerrarIsla() }
                .accessibilityHidden(true)
                .transition(.opacity)
        }
        if isla.abierta {
            PanelIslaNavegador(ancho: CGFloat(NavegadorIslaReglas.anchoPanel(ancho: Double(v.width), alto: Double(v.height))),
                               deLado: NavegadorIslaReglas.deLado(ancho: Double(v.width), alto: Double(v.height)),
                               volverALaLlamada: volver,
                               salir: { cerrarNavegador() }, alTrabajar: { sesiones = true }) {
                BotonMacro(recetas: macro.recetas, alElegir: { cerrarIsla() }, ensenar: { macro.ensenar(); capturar() }, recorrer: { macro.recorrerTarjetas(filtro: $0) },
                           repetir: { macro.repetir($0) }, olvidar: { macro.olvidar($0) },
                           originales: macro.originales, probar: { macro.probarDirecta($0) }, deshacer: { macro.deshacer($0) })
                    .disabled(nav.privada != nil || macro.aLaVista)
            }
            .padding(.top, 4).padding(.bottom, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(sinMovimiento ? .opacity : .opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
        }
    }
    private func cerrarIsla() { withAnimation(sinMovimiento ? nil : .easeOut(duration: 0.18)) { isla.cerrar() } }
    private var ventana: CGSize {
        _ = anchoVisto
        return UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.bounds.size ?? UIScreen.main.bounds.size
    }
    private var abajoVentana: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets.bottom ?? 0
    }

    /// iPad: la fila de pestañas arriba (como Safari de iPad), fuera de las pantallas propias de Spacio AM.
    private var filaPestanas: Bool { UIDevice.current.userInterfaceIdiom == .pad && !limpio && !nav.pantallaPropia }
    /// Con la barra escondida: la pestañita abajo al centro (no con el teclado arriba).
    private var conPestanita: Bool { !limpio && !navega && nav.barraOculta && !textoActivo }
    /// Si la roca está abajo al centro en una página de Spacio AM (la de la página no se puede subir), la pestañita se corre.
    private var pestanitaCorrida: Bool { nav.esSpacio && nav.posAlma == "bc" }
    /// La roca arriba a la izquierda: el ✕ se corre a su derecha para no taparla.
    private var cerrarCorrido: Bool {
        if nav.esSpacio { return nav.posAlma == "tl" }
        return roca.zona.width > 0 && roca.zona.minX < 64 && roca.zona.minY < 64
    }

    /// Dónde está la roca en la pantalla: en el navegador, la de la capa (a la derecha); en el inicio, la que dijo la página
    /// (Portal.rocaInicio; El arranque, Hub Decisión 103): nunca un número fijo (el de antes, abajo al centro, ya no era la
    /// roca del inicio y el círculo del arranque se escondía lejos de Alma).
    private func puntoRoca() -> CGPoint? {
        let v = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        let arriba = v?.safeAreaInsets.top ?? 0, tam = v?.bounds.size ?? .zero
        if navega {
            let ap = AlmaEnIslaReglas.siempre(islaAparato, ancho: tam.width, arriba: arriba)
            return AlmaEnIslaReglas.rocaNavega(AlmaEnIslaReglas.formaNavega(ap, frase: false), ap).centro
        }
        if let ap = islaAparato, let m = islaModo {   // Alma en la isla: ahí está la roca
            return AlmaEnIslaReglas.rocaEn(AlmaEnIslaReglas.forma(m, ap, texto: 0), ap, m).centro
        }
        if !nav.esSpacio, roca.zona.width > 0 { return CGPoint(x: roca.zona.midX, y: roca.zona.midY + arriba) }
        if nav.enInicio, let r = Portal.rocaInicio(tam) { return CGPoint(x: r.x, y: r.y) }
        return nil
    }

    /// La roca para el portal: en el inicio (sin la isla), la que dijo la página, con su centro y su diámetro (el círculo del
    /// arranque nace y termina en ella); en otro lado, solo el punto de puntoRoca.
    private func rocaPortal() -> ArranqueReglas.Roca? {
        let tam = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.bounds.size ?? .zero
        if islaModo == nil, nav.enInicio, let r = Portal.rocaInicio(tam) { return r }
        return puntoRoca().map { ArranqueReglas.Roca(x: Double($0.x), y: Double($0.y), d: 0) }
    }

    /// Lo que va encima de la página, en capas (la primera es la página). Aparte de pantalla por la pila del iPhone (ver body).
    private var capas: AnyView {
        AnyView(
            ZStack {
                // Deslizar la barra cambia de pestaña: la página sigue al dedo y la vecina entra por el lado (PestanasVista.swift).
                DeslizaPestanas {
                    WebVista(web: nav.web, cede: anchoPasos)
                        .padding(.top, aTodaPantalla ? 0 : arribaPagina)
                        // la página llega hasta abajo (la barra va encima) y, si lo declara, hasta los costados en horizontal
                        .ignoresSafeArea(.container, edges: hastaArriba || aTodaPantalla ? .all : (nav.bordeCompleto ? Edge.Set([.bottom, .horizontal]) : .bottom))
                        .ignoresSafeArea(.keyboard, edges: nav.escribiendo && !nav.enInicio ? .bottom : [])
                }
                capaPasos
                // Los 4 te ayudan (Los4SenalanReglas): juntos debajo de la isla; el que sabe sale a señalar lo importante.
                if presenciaLos4 != .nadie {
                    Los4SenalanCapa(ap: AlmaEnIslaReglas.siempre(islaAparato, ancho: ventana.width, arriba: arribaVentana),
                                    abajo: altoAbajo + abajoVentana, solo: presenciaLos4 != .fila) { Los4Senalan.shared.pedir(nav) }
                        .transition(.opacity)
                }
                // Sobre un video, las barras de arriba llevan su fondo: la hora y las pestañas se leen.
                if aTodaPantalla {
                    Color.almaFondo.frame(height: max(1, arribaPagina))
                        .background(Color.almaFondo.ignoresSafeArea(edges: [.top, .horizontal]))
                        .frame(maxHeight: .infinity, alignment: .top)
                        .modifier(barraDeArriba)
                }
                // iPad: la fila de pestañas arriba, como Safari de iPad, en su propio lugar.
                if filaPestanas {
                    FilaPestanas()
                        .padding(.horizontal, 12).padding(.top, bandaIsla + 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .modifier(barraDeArriba)
                        .transition(.opacity)
                }
                if limpio {
                    // franja invisible en la zona de la hora: deslizar hacia abajo trae la barra para escribir una dirección.
                    // Nunca encima de los botones de arriba de la página (les robaba el toque): FranjaReglas.
                    // En toda pantalla propia; fuera del inicio la barra sale lista para escribir y, si no se escribe, se va.
                    Color.clear.contentShape(Rectangle()).frame(maxWidth: .infinity).frame(height: FranjaReglas.alto(arriba: arribaVentana))
                        // Los 4 en la isla (Hub Decisión 058): el toque corto pasa a la página (los avisos de la isla viven aquí arriba);
                        // solo el deslizar hacia abajo trae la barra (FranjaReglas.gesto).
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global).onEnded { g in franjaGesto(g) })
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .ignoresSafeArea(edges: .top)
                }
                // Fuera de Spacio AM: la roca de Alma (en las páginas de Spacio AM ya vive en la página: no se duplica).
                RocaVista(web: roca.web)
                    .padding(.bottom, conPestanita ? 40 : (barraVisible ? 76 : 0))   // la roca de abajo queda encima de la pestañita y de la barra, nunca sobre ellas
                    .opacity(nav.esSpacio || islaModo != nil ? 0 : 1)
                    .allowsHitTesting(!nav.esSpacio && islaModo == nil)
                // La Pregunta de Los 4 (Los4ToqueReglas): encima de la página nueva; la isla y la barra de abajo siguen a la vista.
                if pregunta.abierta && !nav.enInicio {
                    PreguntaLos4Vista { sesiones = true }
                        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: bandaIsla) }
                        .zIndex(1)
                }
                // Alma en la isla (Hub Decisión 059): arriba, encima de la franja; tocarla es tocar la roca.
                if navega {
                    capaIsla.modifier(barraDeArriba).zIndex(3)
                } else if let ap = islaAparato, let m = islaModo {
                    AlmaEnIslaVista(modo: m, ap: ap, titulo: nav.titulo) { n in tocaron(n) }
                        .transition(sinMovimiento ? .opacity : .opacity.combined(with: .scale(scale: 0.86, anchor: .top)))
                } else if let ap = islaAparato, ap.simulada, barritaNativa {
                    // La Isla simulada (Hub Decisión 069): sin Alma adentro, la barrita arriba al centro (en el inicio la pinta la página)
                    IslaSimuladaVista(ap: ap)
                        .transition(sinMovimiento ? .opacity : .opacity.combined(with: .scale(scale: 0.6, anchor: .top)))
                }
                if !nav.esSpacio && !navega && mejora.estado != .apagada {
                    AvisoMejora(zona: roca.zona, texto: mejora.textoAviso)
                }
                // La página que no abrió lo dice, con cómo cerrarla y probarla otra vez.
                NoAbrioAqui { cerrarNavegador() }
                // La salida de una página de Spacio AM que no trae la suya (SalidaReglas.flota): volver al inicio y las pestañas.
                if SalidaReglas.flota(salida) {
                    HStack(spacing: 0) {
                        BotonInicio(flota: true) { cerrarNavegador() }
                        BotonPestanas(flota: true)
                    }
                        .padding(.leading, cerrarCorrido ? 76 : 6).padding(.top, 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .transition(.opacity)
                }
                // Pausa de privacidad («Te toca a ti»): arriba. La tarjeta de datos para copiar: abajo, encima de
                // la roca (senalar deja lo que se marca al centro, así no lo tapa).
                // «Te toca a ti» y su «Listo» siempre quedan arriba; el aviso de la llave de acceso va debajo, nunca encima.
                if !nav.enInicio {
                    VStack(spacing: 8) {
                        if let m = nav.privada {
                            AvisoTeToca(motivo: m) { nav.listoPrivada() }.modifier(MideAvisoTeToca())
                        } else if let q = nav.tocaTuya, SesionesAgentes.shared.esPrestada(nav.web), anchoPasos == 0 {   // con los pasos, lo dice su renglón de abajo
                            AvisoTeToca(boton: q, explica: SesionesAgentes.shared.pedido(.navegador).flatMap { $0.que == q ? $0.detalle : nil } ?? "") { SesionesAgentes.shared.listo(.navegador) }
                        }
                        if avisoLlave {
                            AvisoLlaveAcceso(web: nav.web, url: nav.direccion).transition(.move(edge: .top).combined(with: .opacity))
                        }
                    }
                    .padding(.top, navega ? arribaPagina + 8 : 52)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                // Lo que hay que buscar en la página que abrió desde Ajustes › Llaves, sin volver a leerlo allá.
                if !nav.enInicio { GuiaPaginaCapa(nav: nav, calla: avisoLlave).padding(.top, navega ? arribaPagina + 8 : 52) }
                if !nav.enInicio && macro.aLaVista {
                    MacroFranja()
                        .padding(.top, (navega ? arribaPagina + 8 : 52) + (nav.privada == nil ? 0 : 60))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                if !nav.enInicio && !tarjeta.datos.isEmpty {
                    TarjetaDatosVista()
                        .padding(.bottom, navega ? 10 : conPestanita ? 150 : 110)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                if conPestanita {
                    Pestanita { nav.mostrarBarra() }
                        .offset(x: pestanitaCorrida ? -84 : 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                // destello de la captura
                Color.white.opacity(destello ? 0.55 : 0).allowsHitTesting(false).ignoresSafeArea()
            }
            .animation(sinMovimiento ? nil : .timingCurve(0.32, 0.72, 0, 1, duration: 0.34), value: anchoPasos)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: nav.esSpacio)
            .animation(sinMovimiento ? .easeOut(duration: 0.2) : (islaAparato?.simulada == true ? IslaSimuladaVista.muelle : Animation.spring(response: 0.42, dampingFraction: 0.84)), value: islaModo)
            .animation(.spring(response: 0.38, dampingFraction: 0.86), value: nav.privada)
            .animation(.spring(response: 0.38, dampingFraction: 0.86), value: nav.tocaTuya)
            .animation(sinMovimiento ? nil : .spring(response: 0.38, dampingFraction: 0.86), value: avisoLlave)
        )
    }

    private var pantalla: AnyView {
        AnyView(
        // La barra de dirección va abajo (al alcance del pulgar), flotando encima de la página (Juan, 7-dic-2026: «mueve todo
        // el contenido hacia arriba. Debe subir desde abajo»). La página ya no se encoge ni se corre: ni al salir la barra ni
        // con su teclado. En el inicio de Alma sí se acomoda con el teclado, porque ahí la roca baja a hacerle lugar.
        VStack(spacing: 0) {
            capas
            // La barra del navegador va debajo de la página, en su propio espacio.
            if !aTodaPantalla {   // con un video a pantalla completa, la página también usa ese espacio
                if conAbajo && !isla.abajo { Color.clear.frame(height: altoAbajo) }
            }
        }
        .background(GeometryReader { g in Color.clear.onChange(of: g.size.width, initial: true) { _, w in anchoVisto = w }
            .onChange(of: g.safeAreaInsets.top, initial: true) { _, t in horaVista = t } })
        .overlay(alignment: .bottom) {
            if barraVisible { BarraDireccion().transition(.move(edge: .bottom).combined(with: .opacity)) }
            // Una pantalla de Spacio AM no lleva barra: su línea de progreso va sola, en el mismo borde de abajo.
            else if nav.pantallaPropia && !nav.enInicio { LineaCarga().allowsHitTesting(false).accessibilityHidden(true) }
            if conAbajo { BarraNavegador(ancho: ventana.width, abajo: abajoVentana, deLado: NavegadorIslaReglas.deLado(ancho: Double(ventana.width), alto: Double(ventana.height)), alInicio: { cerrarNavegador() }, alTrabajar: { sesiones = true })
                .background(GeometryReader { g in Color.clear.onChange(of: g.size.height, initial: true) { _, h in if !isla.abajo { altoAbajo = h } } })
                .modifier(BarraDelVideo(escondida: aTodaPantalla && !video.abajo, borde: .abajo, alto: altoAbajo + abajoVentana + 20, quieto: sinMovimiento)) }
        }
        .modifier(pantallaDelVideo)
        // La cuadrícula de pestañas cuelga de la pantalla (no de la barra, que se esconde sola), a pantalla completa como Safari.
        .fullScreenCover(isPresented: $nav.verPestanas) {
            PestanasVista().environmentObject(nav)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: limpio)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: nav.barraOculta)
        )
    }
}

extension ContentView {
    /// Dos toques con un cuadro de texto activo: Alma escucha lo que le pides y escribe en el cuadro
    /// (sin pedido, mejora lo que ya dice; con el cuadro vacío y sin pedido, pregunta «¿En qué te ayudo?»).
    /// Va con la dirección de la página y, con el cuadro vacío, una captura de la pantalla: Alma ayuda con ese contexto
    /// (y la conversación queda con las demás, en su área de vida).
    func mejorar() {
        guard let c = nav.campo else { return }
        guard nav.privada != .llave else {   // con una llave a la vista, nada de la página sale
            if mejora.estado == .apagada { mejora.listo(decir: MejoraCampoReglas.fraseLlave) }
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        var foto: String?
        let vacio = c.texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if vacio { nav.captura { foto = $0 } }   // se toma ya, mientras escucha
        mejora.empezar(textoCampo: c.texto) { pedido in
            guard let pedido else { return }
            nav.comprobar { ahora in
                let texto = nav.campo?.texto ?? c.texto, ve = nav.dondeVe
                mejora.escribir(texto: texto, pedido: pedido, pagina: ve.titulo, url: ve.direccion, etiqueta: nav.campo?.etiqueta ?? c.etiqueta, captura: foto,
                                ahora: ahora, deAlma: nav.enInicio) { campo, decir, audio in
                    if let campo { nav.ponerEnCampo(campo) }
                    mejora.listo(decir: decir, audio: audio)
                    UINotificationFeedbackGenerator().notificationOccurred(campo != nil || decir != nil ? .success : .error)
                }
            }
        }
    }

    /// Triple toque: destello, la captura de lo que se ve, y Alma por voz (solo la voz, sin el chat) con esa captura de
    /// contexto. La página queda a la vista mientras hablan (un toque a la roca muestra la llamada). Si la app todavía no
    /// tiene cómo llamar (nunca se abrió el inicio con sesión), se abre el chat con la captura, como antes.
    func capturar() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let (titulo, direccion) = nav.dondeVe, privada = nav.privada != nil
        // Leer en vez de capturar (idea de Obscura, LecturaPagina.swift): si el texto de la página basta, Alma lo tiene al
        // momento y no se manda una foto a la IA. Con fotos, mapas o videos llenando la pantalla, la captura como antes.
        guard voz.puedeHablar, !privada else { capturarFoto(titulo: titulo, direccion: direccion, privada: privada); return }
        ManosAlma.shared.lecturaPantalla { lectura in
            DispatchQueue.main.async {
                guard let lectura else { capturarFoto(titulo: titulo, direccion: direccion, privada: privada); return }
                withAnimation(.easeOut(duration: 0.08)) { destello = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { withAnimation(.easeOut(duration: 0.35)) { destello = false } }
                llamadaOculta = true
                voz.hablarSobrePantalla(captura: nil, lectura: lectura, titulo: titulo, direccion: direccion, privada: false)
            }
        }
    }

    /// La captura de lo que se ve (cuando el texto no basta o todavía no hay cómo llamar).
    private func capturarFoto(titulo: String, direccion: String, privada: Bool) {
        nav.captura { du in   // con la pausa de privacidad no hay captura (du = nil) y Alma lo sabe por la ficha
            // La página pudo mostrar algo privado entre el toque y la foto.
            let ahora = nav.privada != nil, privada = privada || ahora, soloSitio = ahora || du == nil
            let titulo = soloSitio ? "" : titulo, direccion = soloSitio ? nav.sitio : direccion
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.08)) { destello = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { withAnimation(.easeOut(duration: 0.35)) { destello = false } }
                if voz.puedeHablar {
                    llamadaOculta = true
                    voz.hablarSobrePantalla(captura: du, titulo: titulo, direccion: direccion, privada: privada)
                } else {
                    // Mientras Juan enseña la Macro, el chat no tapa la página (Juan, 7-dic-2026: «no me deja presionar los pedidos»).
                    if !macro.ensenando {
                        captura = du
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { almaAbierta = true }
                    }
                }
            }
        }
    }
}

/// La línea coral de progreso, mientras carga.
struct LineaCarga: View {
    @EnvironmentObject var nav: Navegador
    var body: some View {
        GeometryReader { g in
            Rectangle().fill(Color.almaCoral)
                .frame(width: g.size.width * CGFloat(nav.progreso), height: 2)
                .opacity(nav.cargando ? 1 : 0)
                .animation(.easeOut(duration: 0.2), value: nav.progreso)
        }
        .frame(height: 2)
    }
}

/// ‹ › · dirección o búsqueda · compartir · (× para detener mientras carga). Línea coral de progreso debajo mientras carga.
/// Para actualizar se desliza la página hacia abajo (Navegador.alTirar); ya no hay botón de recargar.
struct BarraDireccion: View {
    @EnvironmentObject var nav: Navegador
    @ObservedObject private var arrastre = ArrastrePestanas.shared
    @State private var texto = ""
    @FocusState private var enfocado: Bool

    var body: some View {
        VStack(spacing: 0) {
            LineaCarga()
            // Al tocar la barra: acceso directo al home de Spacio AM (arriba del campo, que está abajo).
            if enfocado { atajoHome }
            HStack(spacing: 6) {
                Boton(simbolo: "chevron.left", activo: nav.puedeAtras) { nav.atras() }   // sin historial, el inicio vivo (Hub Decisión 138)
                Boton(simbolo: "chevron.right", activo: nav.puedeAdelante) { nav.web.goForward() }
                if !enfocado { BotonPestanas() }
                TextField("Dirección o búsqueda", text: $texto)
                    .focused($enfocado)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.webSearch)
                    .submitLabel(.go)
                    .onSubmit { nav.abrir(texto: texto, persona: true); enfocado = false }
                    .font(.system(size: 15))
                    .foregroundStyle(Color.almaTinta)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Capsule().fill(Color.white.opacity(0.85)))
                    .overlay(Capsule().stroke(Color.almaBorde, lineWidth: 1))
                if !enfocado, let u = URL(string: nav.direccion), u.scheme != nil {
                    ShareLink(item: u) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .medium)).frame(width: 36, height: 38)
                    }
                    .tint(Color.almaTinta)
                }
                if nav.cargando {
                    Boton(simbolo: "xmark", activo: true) { nav.web.stopLoading() }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            // Deslizar la barra a un lado cambia de pestaña, como Safari (PestanasVista.swift): la barra sigue al dedo y entra
            // el nombre de la vecina.
            .offset(x: arrastre.activo ? arrastre.dx : 0)
            .overlay { BarraVecina() }
            .modifier(GestoPestanas(apagado: enfocado))
        }
        .clipped()
        // Una tarjeta que flota abajo (como el cuadro de anotar de las pruebas): la página sigue entera detrás.
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(red: 250 / 255, green: 248 / 255, blue: 246 / 255).opacity(0.96)))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.almaBorde, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.16), radius: 16, y: 6)
        .frame(maxWidth: 560)
        .padding(.horizontal, 10).padding(.bottom, 8)
        .animation(.easeOut(duration: 0.15), value: enfocado)
        .onChange(of: nav.direccion) { _, nueva in if !enfocado { texto = nueva } }
        .onChange(of: enfocado) { _, foco in
            nav.escribiendo = foco
            if !foco { texto = nav.direccion }
            // Se abrió para buscar desde el inicio (o desde otra pantalla propia) y se cerró sin buscar: Alma vuelve al centro.
            if !foco, nav.pedirBusqueda {
                nav.pedirBusqueda = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    if nav.enInicio && !nav.cargando { nav.almaAlCentro(); NotificationCenter.default.post(name: .modoNavegador, object: "") }
                    // En otra pantalla propia (la Cocina, Los 4…) la barra pedida se va: vuelve a verse como la app.
                    else if nav.pantallaPropia && !nav.cargando { nav.barraPedida = false }
                }
            }
        }
        .onChange(of: nav.pedirBusqueda) { _, b in if b { texto = ""; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { enfocado = true } } }
        .onAppear {
            texto = nav.direccion
            if nav.pedirBusqueda { texto = ""; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { enfocado = true } }
        }
    }
}

extension BarraDireccion {
    var atajoHome: some View {
        Button {
            nav.abrir(texto: Navegador.homeSpacio.absoluteString)
            enfocado = false
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "house").font(.system(size: 14, weight: .medium))
                Text("Home de Spacio AM").font(.system(size: 15))
                Spacer()
                Text("hub.spacioam.com").font(.system(size: 12)).foregroundStyle(Color.almaTinta.opacity(0.5))
            }
            .foregroundStyle(Color.almaTinta)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .transition(.opacity)
    }

}

/// Las pestañas: un cuadrito con cuántas hay abiertas (como en Chrome); abre la lista. En la barra de abajo del navegador y en
/// la de dirección.
struct BotonPestanas: View {
    @EnvironmentObject private var nav: Navegador
    /// Encima de una página, junto a la casita: con su mismo fondo.
    var flota = false
    var body: some View {
        Button { nav.mostrarPestanas() } label: {
            Text("\(max(nav.deNavegar, 1))")
                .font(.system(size: flota ? 11 : 12, weight: .bold)).foregroundStyle(flota ? Color.white : Color.almaTinta)
                .frame(width: flota ? 18 : 22, height: flota ? 18 : 22)
                .overlay(RoundedRectangle(cornerRadius: flota ? 5 : 6, style: .continuous).stroke(flota ? Color.white : Color.almaTinta, lineWidth: 1.6))
                .frame(width: 36, height: 36)
                .background { if flota { Circle().fill(Color.black.opacity(0.45)) } }
                .overlay { if flota { Circle().stroke(Color.white.opacity(0.18), lineWidth: 0.5) } }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Dejarlo apretado, como en Safari: nueva pestaña o cerrar esta.
        .contextMenu {
            Button { nav.nuevaPestana(); nav.pedirBusqueda = true } label: { Label("Nueva pestaña", systemImage: "plus.square.on.square") }
                .disabled(nav.deNavegar >= NavegadorReglas.pestanasTope)
            if let sitio = nav.sitioDelMenu { deEsteSitio(sitio) }
            if nav.actual > 0 {
                Button(role: .destructive) { nav.cerrarPestana(nav.actual) } label: { Label("Cerrar esta pestaña", systemImage: "xmark") }
            }
        }
        .accessibilityLabel("Pestañas: \(nav.deNavegar) abiertas")
    }

    /// Lo de este sitio (specs/2026-12-23-navegador-search): ocultar algo de la página y apagar el bloqueo si algo se rompe.
    @ViewBuilder private func deEsteSitio(_ sitio: String) -> some View {
        let ocultas = nav.ocultasAqui
        Section(sitio) {
            Button { nav.ocultarAlgo() } label: { Label("Ocultar algo de esta página", systemImage: "eye.slash") }
            if !ocultas.isEmpty {
                Menu {
                    ForEach(ocultas) { c in Button("Mostrar «\(c.nombre)»") { nav.mostrarOculto(c.selector) } }
                    Button { nav.mostrarTodoLoOculto() } label: { Label("Mostrar todo", systemImage: "eye") }
                } label: { Label("Lo oculto aquí (\(ocultas.count))", systemImage: "eye") }
            }
            if let va = nav.bloqueoAqui {
                Button { nav.alternarBloqueo() } label: {
                    Label(va ? "Apagar el bloqueo de anuncios aquí" : "Prender el bloqueo de anuncios aquí", systemImage: va ? "shield.slash" : "shield")
                }
            }
        }
    }
}

/// Las Macros, en el panel de la isla del navegador: enseñarle a Alma un recorrido repetido (Macro.swift).
/// Con macros ya guardadas, el botón abre un menú: repetir una (sin llamada ni explicación), enseñar una nueva o borrar.
struct BotonMacro: View {
    let recetas: [MacroReglas.Receta]
    /// Al elegir algo que pasa en la página, el panel se quita.
    let alElegir: () -> Void
    let ensenar: () -> Void
    /// Recorrer las tarjetas de la lista abierta (sin llamada): el texto que deben traer, o vacío para todas.
    let recorrer: (String) -> Void
    let repetir: (MacroReglas.Receta) -> Void
    let olvidar: (MacroReglas.Receta) -> Void
    /// Mejora continua (Hub specs/2026-12-08-mejora-continua, T5): la versión directa a prueba va al lado de su Macro y,
    /// cuando la reemplaza, la original queda 30 días para Deshacer.
    let originales: [MacroReglas.Respaldo]
    let probar: (MacroReglas.Receta) -> Void
    let deshacer: (MacroReglas.Respaldo) -> Void

    @State private var pedirTarjetas = false
    @State private var textoTarjetas = ""

    var body: some View {
        Menu {
            if !recetas.isEmpty {
                Section("Repetir una macro guardada") {
                    ForEach(recetas) { r in
                        Button { alElegir(); repetir(r) } label: { Label(r.nombre, systemImage: "play.fill") }
                        if r.candidata != nil {
                            Button { alElegir(); probar(r) } label: { Label(r.nombre + " · directa (a prueba)", systemImage: "bolt.fill") }
                        }
                    }
                }
            }
            if !originales.isEmpty {
                Section("Deshacer (30 días)") {
                    ForEach(originales, id: \.original.id) { o in
                        Button { deshacer(o) } label: { Label("Volver a la original de «\(o.original.nombre)»", systemImage: "arrow.uturn.backward") }
                    }
                }
            }
            Button { textoTarjetas = ""; pedirTarjetas = true } label: { Label("Recorrer las tarjetas de esta lista", systemImage: "rectangle.stack") }
            Button { alElegir(); ensenar() } label: { Label("Enseñarle una a Alma (con llamada)", systemImage: "plus") }
            if !recetas.isEmpty {
                Menu {
                    ForEach(recetas) { r in
                        Button(role: .destructive) { olvidar(r) } label: { Label(r.nombre, systemImage: "trash") }
                    }
                } label: { Label("Borrar una guardada", systemImage: "trash") }
            }
        } label: { RotuloAccion(texto: "Macros", simbolo: "repeat") }
        .accessibilityLabel("Macro: recorrer una lista, repetir un recorrido guardado o enseñar uno nuevo")
        .alert("Recorrer las tarjetas", isPresented: $pedirTarjetas) {
            TextField("Texto que deben traer (ej. de nov)", text: $textoTarjetas)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Empezar") { let t = textoTarjetas; alElegir(); recorrer(t) }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Alma abre una por una las tarjetas de esta lista (pedidos, reservas), guarda fecha, monto y dirección, y vuelve. Solo lee. Deja el texto vacío para recorrerlas todas.")
        }
    }
}

/// La pestañita de la barra: con la barra escondida, queda abajo al centro (70 × 22, oscura translúcida, con su raya blanca).
/// Un toque o deslizar hacia arriba trae la barra. Se toca en 44 px de alto.
struct Pestanita: View {
    let mostrar: () -> Void
    var body: some View {
        Capsule().fill(Color.black.opacity(0.55))
            .overlay(Capsule().fill(Color.white.opacity(0.9)).frame(width: 26, height: 3))
            .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 0.5))
            .frame(width: 70, height: 22)
            .shadow(color: Color.black.opacity(0.18), radius: 6, y: 2)
            .frame(width: 100, height: 44)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onEnded { g in
                let dx = g.translation.width, dy = g.translation.height
                if dy < -8 || (abs(dx) < 12 && abs(dy) < 12) { mostrar() }   // deslizar hacia arriba o un toque
            })
            .accessibilityElement()
            .accessibilityLabel("Mostrar la barra")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { mostrar() }
    }
}

struct Boton: View {
    let simbolo: String
    let activo: Bool
    let accion: () -> Void
    var body: some View {
        Button(action: accion) {
            Image(systemName: simbolo).font(.system(size: 16, weight: .medium)).frame(width: 34, height: 38)
        }
        .disabled(!activo)
        .tint(Color.almaTinta)
    }
}

/// El WKWebView del navegador dentro de SwiftUI: WebVista vive en GiroVista.swift (en su controlador, para el Giro sin cortes).

/// La cuadrícula de pestañas (PestanasVista), la fila del iPad (FilaPestanas) y el gesto de la barra viven en PestanasVista.swift.
