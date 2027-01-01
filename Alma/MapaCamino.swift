import CoreLocation
import MapKit
import SwiftUI

/// La pantalla de la Guía de camino (GuiaCamino.swift) con la 3D (prototipo aprobado por Juan el 23-nov-2026: «el 3D de
/// navegación y sus diferentes pantallas están bien»). Cuatro vistas, con el selector siempre a la vista:
///   · 3D + minimapa: la 3D a pantalla completa (Guia3D.swift) y un minimapa redondo abajo a la izquierda, con los bordes
///     difuminados, que gira con tu rumbo y lleva la roca al centro; tocarlo abre Mapa.
///   · Dividida: en vertical, la 3D arriba (55 %) y el mapa abajo (45 %) con la tarjeta del giro sobre la unión; con el
///     teléfono acostado y en el iPad, lado a lado (el mapa a la izquierda, 42 %, y la 3D a la derecha).
///   · Mapa: el mapa entero. · 3D: la 3D entera, sin minimapa.
///   Por defecto: teléfono vertical → 3D + minimapa; teléfono acostado e iPad → Dividida. Lo que eliges se queda para esa
///   orientación mientras dura la guía.
///   · Arriba la tarjeta del giro (su punto de referencia y el «Luego») y el selector del medio; la velocidad en grande
///     sobre la 3D; abajo la llegada (hora, minutos, distancia y «Terminar»).
///   · En el mapa, tu punto es la roca de Alma (RocaAlma, con su halo y su pulso) y de ella sale la luz de rumbo: un cono
///     de 90° que apunta hacia donde mira el teléfono. «Ver ruta» muestra la ruta entera en 2D; «Centrar», o 10 s sin
///     tocar, vuelve a seguirte (GuiaPantalla.margenMapa: la roca al centro de lo que se ve y un poco abajo).
/// El mapa es de Google Maps (MapaGoogle.swift); sin su llave, el de Apple con la misma pantalla.
struct MapaCaminoVista: View {
    @ObservedObject var guia = GuiaCamino.shared
    @Environment(\.dismiss) private var cerrar
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var camara: MapCameraPosition = .userLocation(followsHeading: true, fallback: .automatic)
    @State private var siguiendo = true
    /// «Ver ruta»: la ruta entera en el mapa (2D) hasta «Centrar» o unos segundos sin tocar.
    @State private var verRuta = false
    /// Cuenta cada vez que tocas el mapa o pides «Ver ruta»: desde el último, a los 10 s vuelve a seguir a la roca.
    @State private var toque = 0
    /// El alto de la tarjeta del giro (para dejarle lugar al mapa).
    @State private var altoGiro: CGFloat = 104
    /// La vista que elegiste, una para vertical y otra para acostado (nil = la de por defecto).
    @State private var elegidaVertical: GuiaPantalla.Vista?
    @State private var elegidaAcostada: GuiaPantalla.Vista?
    /// La fase del día de los mapas (Decisión 118 del Hub): se revisa al abrir y cada minuto, con el sol de donde estás.
    @State private var faseMapa = EstiloMapa.fase
    private let cadaMinuto = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    private var puntos: [CLLocationCoordinate2D] { guia.linea.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) } }
    private var fin: CLLocationCoordinate2D? { guia.fin.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) } }

    var body: some View {
        GeometryReader { geo in
            let f = GuiaPantalla.forma(ancho: Double(geo.size.width), alto: Double(geo.size.height))
            let v = GuiaPantalla.vista(elegida: f == .vertical ? elegidaVertical : elegidaAcostada, forma: f)
            let pn = GuiaPantalla.paneles(v, f, ancho: Double(geo.size.width), alto: Double(geo.size.height))
            let i = geo.safeAreaInsets
            ZStack(alignment: .topLeading) {
                if v.conTres {
                    Guia3DVista(activa: true)
                        .frame(width: CGFloat(pn.tres.ancho), height: CGFloat(pn.tres.alto))
                        .offset(x: CGFloat(pn.tres.x), y: CGFloat(pn.tres.y))
                        .transition(.opacity)
                }
                if v.conMapa {
                    mapa(margen: margen(v, f, geo.size, i, pn.mapa))
                        .overlay { if MapaGoogle.listo { RocaSobreMapa() } }
                        .frame(width: CGFloat(pn.mapa.ancho), height: CGFloat(pn.mapa.alto))
                        .clipped()
                        .overlay(alignment: f == .vertical ? .top : .trailing) {
                            Rectangle().fill(GuiaColor.sombra.opacity(0.1)).frame(width: f == .vertical ? nil : 1, height: f == .vertical ? 1 : nil)
                        }
                        .offset(x: CGFloat(pn.mapa.x), y: CGFloat(pn.mapa.y))
                        .transition(.opacity)
                }
                capas(v, f, geo.size, i, pn)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .animation(quieto ? nil : .smooth(duration: 0.35), value: v)
            .animation(quieto ? nil : .smooth(duration: 0.4), value: f)
            .onAppear { orientar() }
            .onChange(of: f) { _, _ in orientar() }
            .onPreferenceChange(AltoGiroClave.self) { h in
                if h > 20, abs(h - altoGiro) > 0.5 { altoGiro = h }
            }
        }
        .ignoresSafeArea()
        .background(GuiaColor.fondo)
        .preferredColorScheme(.light)
        .onAppear { guia.rumbo(true); refrescarFase(); alimentar() }
        .onReceive(cadaMinuto) { _ in refrescarFase() }
        .onDisappear { guia.rumbo(false); RumboGuia.shared.apagar() }
        .onChange(of: guia.activa) { _, a in if !a { MotorGuia3D.shared.reiniciar(); cerrar() } }
        .onChange(of: guia.posicion) { _, _ in alimentar() }
        .onChange(of: guia.linea) { _, _ in alimentar() }
        .onChange(of: guia.medio) { _, _ in alimentar() }
        .onReceive(RumboGuia.shared.$grados) { _ in alimentar(soloRumbo: true) }
        .task(id: toque) {
            // Tras «Ver ruta» o mover el mapa con el dedo: unos segundos sin tocar y vuelve a seguir a la roca.
            guard toque > 0, !siguiendo else { return }
            try? await Task.sleep(nanoseconds: UInt64(GuiaPantalla.volverASeguir * 1_000_000_000))
            if !Task.isCancelled, !siguiendo { centrar() }
        }
    }

    /// La fase del día con tu ubicación; si cambió, el mapa 2D se repinta (la 3D la revisa sola en datos()).
    private func refrescarFase() {
        EstiloMapa.refrescar(Date(), lat: guia.posicion?.coordinate.latitude, lon: guia.posicion?.coordinate.longitude)
        if faseMapa != EstiloMapa.fase { faseMapa = EstiloMapa.fase }
    }

    /// Le pasa a la 3D la ruta, tu ubicación, el medio y el rumbo del teléfono.
    private func alimentar(soloRumbo: Bool = false) {
        let medio = guia.medio.isEmpty ? GuiaPantalla.medioVisto(hub: guia.modo, elegido: "") : guia.medio
        let r = RumboGuia.shared
        MotorGuia3D.shared.datos(linea: guia.linea, posicion: soloRumbo ? nil : guia.posicion, medio: medio,
                                 rumbo: r.hay ? Double(r.grados) : nil, reducir: quieto)
    }

    private func elegir(_ v: GuiaPantalla.Vista, _ f: GuiaPantalla.Forma) {
        if f == .vertical { elegidaVertical = v } else { elegidaAcostada = v }
        if v.conMapa { verRuta = false }
    }

    private func orientar() {
        let o = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.interfaceOrientation ?? .portrait
        guia.orientarRumbo(o)
    }

    // MARK: - Lo que va encima, según la vista

    @ViewBuilder
    private func capas(_ v: GuiaPantalla.Vista, _ f: GuiaPantalla.Forma, _ s: CGSize, _ i: EdgeInsets, _ pn: (tres: GuiaPantalla.Recuadro, mapa: GuiaPantalla.Recuadro)) -> some View {
        let gut: CGFloat = f == .grande ? 20 : (f == .horizontal ? 10 : 12)
        let arriba = i.top + (f == .vertical ? 6 : gut)
        let abajo = max(i.bottom, gut) + (f == .vertical ? 4 : 0)
        let selector = SelectorVista(actual: v, forma: f) { elegir($0, f) }
        let medios = SelectorMedio(guia: guia, nombres: true, fila: f != .vertical, bajar: { cerrar() })
        let vel: CGFloat = f == .grande ? 84 : (f == .horizontal ? 50 : 64)
        if f == .vertical {
            switch v {
            case .mini, .tres:
                VStack(alignment: .leading, spacing: 10) {
                    tarjetaGiro(grande: true, luego: true).medirGiro()
                    medios
                    HStack(alignment: .top) {
                        VelocidadGuia(guia: guia, grande: vel).padding(.leading, 8)
                        Spacer(minLength: 8)
                        selector
                    }
                    Spacer(minLength: 0)
                    if v == .mini {
                        VStack(alignment: .leading, spacing: 6) {
                            FuenteChip()
                            MinimapaGuia3D(tam: 184) { elegir(.mapa, f) }.padding(.leading, -gut + 2)
                        }
                    } else {
                        FuenteChip()
                    }
                    llegadaVista.frame(maxWidth: 560)
                }
                .padding(.top, arriba).padding(.bottom, abajo)
                .padding(.leading, gut + i.leading).padding(.trailing, gut + i.trailing)
                .frame(width: s.width, height: s.height, alignment: .topLeading)
            case .dividida:
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 10) {
                        medios
                        HStack(alignment: .top) {
                            VelocidadGuia(guia: guia, grande: vel).padding(.leading, 8)
                            Spacer(minLength: 8)
                            selector
                        }
                        Spacer(minLength: 0)
                        HStack { Spacer(minLength: 0); botonesMapa }
                        llegadaVista.frame(maxWidth: 560)
                    }
                    .padding(.top, arriba).padding(.bottom, abajo)
                    .padding(.leading, gut + i.leading).padding(.trailing, gut + i.trailing)
                    .frame(width: s.width, height: s.height, alignment: .topLeading)
                    // La tarjeta del giro sobre la unión de la 3D y el mapa.
                    tarjetaGiro(grande: true, luego: true).medirGiro()
                        .frame(maxWidth: min(s.width - 2 * gut, 560))
                        .position(x: s.width / 2, y: CGFloat(pn.tres.alto))
                }
            case .mapa:
                VStack(alignment: .leading, spacing: 10) {
                    tarjetaGiro(grande: true, luego: true).medirGiro()
                    medios
                    Spacer(minLength: 0)
                    HStack(alignment: .bottom) { selector; Spacer(minLength: 8); botonesMapa }
                    llegadaVista.frame(maxWidth: 560)
                }
                .padding(.top, arriba).padding(.bottom, abajo)
                .padding(.leading, gut + i.leading).padding(.trailing, gut + i.trailing)
                .frame(width: s.width, height: s.height, alignment: .topLeading)
            }
        } else {
            // Acostado o iPad: la columna de la guía a la izquierda (sobre el mapa en Dividida).
            let col = v == .dividida ? CGFloat(pn.mapa.ancho) : min(CGFloat(pn.tres.ancho > 0 ? pn.tres.ancho : pn.mapa.ancho) * 0.42, 480)
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: f == .horizontal ? 8 : 10) {
                    tarjetaGiro(grande: f == .grande, luego: f == .grande).medirGiro()
                    medios
                    Spacer(minLength: 0)
                    if v == .mini {
                        MinimapaGuia3D(tam: f == .grande ? 220 : 150) { elegir(.mapa, f) }.padding(.leading, -gut + 2)
                    }
                    if v.conMapa { HStack { Spacer(minLength: 0); botonesMapa } }
                    llegadaVista
                }
                .frame(maxWidth: 480, alignment: .leading)
                .padding(.top, arriba).padding(.bottom, abajo)
                .padding(.leading, gut + i.leading).padding(.trailing, gut)
                .frame(width: col, height: s.height, alignment: .topLeading)

                // Sobre la 3D: la velocidad arriba a la derecha y el selector (arriba en Dividida; abajo si la 3D va entera).
                if v.conTres {
                    VelocidadGuia(guia: guia, grande: vel, aLaDerecha: true)
                        .padding(.top, arriba).padding(.trailing, gut + 8 + i.trailing)
                        .frame(width: s.width, height: s.height, alignment: .topTrailing)
                        .allowsHitTesting(false)
                }
                if v == .dividida {
                    selector
                        .padding(.top, arriba).padding(.leading, CGFloat(pn.tres.x) + gut)
                        .frame(width: s.width, height: s.height, alignment: .topLeading)
                    FuenteChip()
                        .padding(.bottom, abajo).padding(.leading, CGFloat(pn.tres.x) + gut)
                        .frame(width: s.width, height: s.height, alignment: .bottomLeading)
                } else if v == .mapa {
                    selector
                        .padding(.top, arriba).padding(.trailing, gut + i.trailing)
                        .frame(width: s.width, height: s.height, alignment: .topTrailing)
                } else {
                    VStack(alignment: .trailing, spacing: 8) { FuenteChip(); selector }
                        .padding(.bottom, abajo).padding(.trailing, gut + i.trailing)
                        .frame(width: s.width, height: s.height, alignment: .bottomTrailing)
                }
            }
        }
    }

    /// Lo que tapan las tarjetas sobre el mapa (Google centra la cámara —la roca— en lo que queda libre).
    private func margen(_ v: GuiaPantalla.Vista, _ f: GuiaPantalla.Forma, _ s: CGSize, _ i: EdgeInsets, _ m: GuiaPantalla.Recuadro) -> UIEdgeInsets {
        let bajo = Double(max(i.bottom, 12) + 4), giro = Double(altoGiro)
        if f == .vertical {
            let arriba = v == .dividida ? giro / 2 + 8 : Double(i.top) + 6 + giro + 10 + 64
            let b = GuiaPantalla.margenMapa(ancho: m.ancho, alto: m.alto, tapaArriba: arriba, tapaAbajo: 76 + bajo + 50,
                                            derecha: Double(i.trailing), izquierda: Double(i.leading))
            return UIEdgeInsets(top: b.arriba, left: b.izquierda, bottom: b.abajo, right: b.derecha)
        }
        if v == .dividida {
            let b = GuiaPantalla.margenMapa(ancho: m.ancho, alto: m.alto, tapaArriba: Double(i.top) + 12 + giro + 54, tapaAbajo: 70 + 50 + Double(i.bottom),
                                            derecha: 0, izquierda: Double(i.leading))
            return UIEdgeInsets(top: b.arriba, left: b.izquierda, bottom: b.abajo, right: b.derecha)
        }
        let col = min(m.ancho * 0.42, 480)
        return UIEdgeInsets(top: 20 + i.top, left: col + 24, bottom: 20 + i.bottom, right: 20 + i.trailing)
    }

    // MARK: - El mapa

    @ViewBuilder private func mapa(margen: UIEdgeInsets) -> some View {
        if MapaGoogle.listo {
            MapaGoogleVista(puntos: puntos, fin: fin, destino: guia.destino, posicion: guia.posicion, modo: guia.modo, margen: margen,
                            verRuta: verRuta, siguiendo: $siguiendo, tocaste: { verRuta = false; toque += 1 }, fase: faseMapa)
        } else {
            Map(position: $camara) {
                if puntos.count >= 2 {
                    MapPolyline(coordinates: puntos).stroke(EstiloMapa.halo.color.opacity(EstiloMapa.haloAlfa), style: StrokeStyle(lineWidth: 13, lineCap: .round, lineJoin: .round))
                    MapPolyline(coordinates: puntos).stroke(GuiaColor.azul, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                }
                if let f = fin { Marker(guia.destino, systemImage: "flag.checkered", coordinate: f).tint(GuiaColor.meta) }
                UserAnnotation()
                if let p = guia.posicion {
                    Annotation("", coordinate: p.coordinate, anchor: .center) { RocaGuia() }
                        .annotationTitles(.hidden)
                }
            }
            .mapStyle(.standard(elevation: .realistic, emphasis: .muted))
            // El de Apple no acepta colores propios: con la ciudad oscura (EstiloMapaReglas) va en su modo oscuro y apagado,
            // lo más cercano al estilo sin costo. El resto de la pantalla sigue en claro.
            .environment(\.colorScheme, EstiloMapa.oscuro ? .dark : .light)
            .safeAreaPadding(EdgeInsets(top: margen.top, leading: margen.left, bottom: margen.bottom, trailing: margen.right))
            .onMapCameraChange(frequency: .continuous) { ctx in
                RumboGuia.shared.mapa(giro: ctx.camera.heading)
                if !camara.followsUserLocation, !verRuta {
                    siguiendo = false
                    toque += 1
                }
            }
        }
    }

    private func centrar() {
        verRuta = false
        siguiendo = true
        camara = .userLocation(followsHeading: true, fallback: .automatic)
    }

    /// «Ver ruta»: la ruta entera (y tu punto) en 2D, con margen. Google lo hace en MapaGoogleVista; Apple aquí.
    private func mostrarRuta() {
        var todos = guia.linea
        if let f = guia.fin { todos.append(f) }
        if let p = guia.posicion { todos.append(GuiaPunto(lat: p.coordinate.latitude, lng: p.coordinate.longitude)) }
        guard let k = GuiaPantalla.cajaRuta(todos) else { return }
        siguiendo = false
        verRuta = true
        toque += 1
        if !MapaGoogle.listo {
            let a = MKMapPoint(CLLocationCoordinate2D(latitude: k.norte, longitude: k.oeste))
            let b = MKMapPoint(CLLocationCoordinate2D(latitude: k.sur, longitude: k.este))
            let r = MKMapRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            withAnimation(quieto ? nil : .smooth(duration: 0.6)) { camara = .rect(r) }
        }
    }

    // MARK: - La tarjeta del giro

    private func tarjetaGiro(grande: Bool, luego: Bool) -> some View {
        let t = GuiaPantalla.tarjeta(faltan: guia.faltan, proximo: guia.proximo, luego: luego ? guia.luego : "", llego: guia.llego)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: guia.llego ? "checkmark" : GuiaCaminoReglas.simbolo(guia.giro))
                    .font(.system(size: grande ? 30 : 26, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: grande ? 56 : 48, height: grande ? 56 : 48)
                    .background(guia.llego ? GuiaColor.coral : GuiaColor.azul, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.titulo).font(.custom(TemaReglas.letraTexto, size: grande ? 26 : 22).weight(.bold)).foregroundStyle(GuiaColor.tinta)
                        .monospacedDigit().contentTransition(.numericText())
                    Text(t.frase).font(.custom(TemaReglas.letraTexto, size: grande ? 18 : 14).weight(.medium)).foregroundStyle(GuiaColor.tinta2)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    if !t.luego.isEmpty {
                        Text(t.luego).font(.custom(TemaReglas.letraTexto, size: 13).weight(.medium)).foregroundStyle(GuiaColor.tinta3).lineLimit(1).padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).padding(.vertical, grande ? 16 : 12)
            if !guia.aviso.isEmpty {
                Text(guia.aviso).font(.custom(TemaReglas.letraTexto, size: 12).weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(GuiaColor.coral, in: Capsule())
                    .padding(.leading, 16).padding(.bottom, 10)
            }
        }
        .background(GuiaColor.tarjeta, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: GuiaColor.sombra.opacity(0.22), radius: 16, y: 8)
        .accessibilityElement(children: .combine)
        .animation(quieto ? nil : .snappy, value: guia.proximo)
    }

    // MARK: - La brújula (y «Centrar» si moviste el mapa)

    private var brujula: some View {
        BrujulaGuia(siguiendo: siguiendo, centrar: centrar)
    }

    /// «Ver ruta» y la brújula (que dice «Centrar» si el mapa no te sigue).
    private var botonesMapa: some View {
        HStack(spacing: 8) {
            if !verRuta && guia.linea.count >= 2 {
                Button(action: mostrarRuta) {
                    HStack(spacing: 6) {
                        Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").font(.system(size: 15, weight: .medium)).foregroundStyle(GuiaColor.azul)
                        Text("Ver ruta").font(.custom(TemaReglas.letraTexto, size: 13).weight(.semibold)).foregroundStyle(GuiaColor.tinta2)
                    }
                    .padding(.leading, 10).padding(.trailing, 13).frame(height: 40)
                    .background(GuiaColor.tarjeta, in: Capsule())
                    .shadow(color: GuiaColor.sombra.opacity(0.2), radius: 10, y: 4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ver toda la ruta en el mapa")
                .transition(.opacity)
            }
            brujula
        }
        .animation(quieto ? nil : .easeOut(duration: 0.2), value: verRuta)
    }

    // MARK: - La llegada

    private var llegadaVista: some View {
        HStack(spacing: 14) {
            if guia.llego {
                Text("Llegaste a " + guia.destino).font(.custom(TemaReglas.letraTexto, size: 16).weight(.bold)).foregroundStyle(GuiaColor.tinta).lineLimit(2)
            } else {
                HStack(spacing: 18) {
                    dato(guia.llegada, "llegada")
                    dato("\(guia.minutosFaltan) min", "faltan")
                    if !guia.restante.isEmpty { dato(guia.restante, "distancia") }
                }
            }
            Spacer(minLength: 0)
            Button { guia.terminar() } label: {
                Text("Terminar").font(.custom(TemaReglas.letraTexto, size: 16).weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 20).padding(.vertical, 13)
                    .background(GuiaColor.coral, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 18).padding(.trailing, 12).padding(.vertical, 12)
        .background(GuiaColor.tarjeta, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: GuiaColor.sombra.opacity(0.22), radius: 16, y: 8)
    }

    private func dato(_ grande: String, _ chico: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(grande).font(.custom(TemaReglas.letraTexto, size: 19).weight(.bold)).foregroundStyle(GuiaColor.tinta).monospacedDigit().lineLimit(1)
            Text(chico).font(.custom(TemaReglas.letraTexto, size: 11).weight(.medium)).foregroundStyle(GuiaColor.tinta3).lineLimit(1)
        }
    }
}

/// El alto de la tarjeta del giro (para dejarle lugar al mapa).
private struct AltoGiroClave: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private extension View {
    func medirGiro() -> some View {
        background { GeometryReader { g in Color.clear.preference(key: AltoGiroClave.self, value: g.size.height) } }
    }
}

// MARK: - La brújula

/// La píldora de la brújula: el rumbo del teléfono en grados; si moviste el mapa con el dedo, «Centrar».
private struct BrujulaGuia: View {
    var siguiendo: Bool
    var centrar: () -> Void
    @ObservedObject private var rumbo = RumboGuia.shared

    var body: some View {
        Button(action: centrar) {
            HStack(spacing: 6) {
                Image(systemName: siguiendo ? "safari" : "location.north.line.fill").font(.system(size: 17, weight: .medium)).foregroundStyle(GuiaColor.azul)
                Text(siguiendo ? (rumbo.hay ? "\(rumbo.grados)°" : "Norte") : "Centrar")
                    .font(.custom(TemaReglas.letraTexto, size: 13).weight(.semibold)).foregroundStyle(GuiaColor.tinta2).monospacedDigit()
            }
            .padding(.leading, 10).padding(.trailing, 13).frame(height: 40)
            .background(GuiaColor.tarjeta, in: Capsule())
            .shadow(color: GuiaColor.sombra.opacity(0.2), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(siguiendo ? "Rumbo del teléfono" : "Centrar el mapa en ti")
    }
}

// MARK: - El rumbo y la roca

/// El rumbo del teléfono para la luz de la roca (Luz de rumbo): la brújula de iOS (GuiaCamino.rumbo) menos lo que va
/// girado el mapa, suavizado 30 veces por segundo por el camino corto (GuiaPantalla.suavizar). Es su propio objeto para
/// que solo la roca se vuelva a dibujar, no toda la pantalla.
final class RumboGuia: ObservableObject {
    static let shared = RumboGuia()

    /// Hacia dónde apunta la luz en la pantalla (grados, sin normalizar: nunca da la vuelta entera).
    @Published private(set) var angulo: Double = .nan
    /// El rumbo del teléfono (0…359), para la brújula.
    @Published private(set) var grados = 0
    @Published private(set) var hay = false
    /// Dónde va la roca sobre el mapa de Google (en puntos del mapa); nil = no se sabe todavía.
    @Published private(set) var punto: CGPoint?

    private var rumbo = 0.0
    private var giroMapa = 0.0
    private var reloj: Timer?

    func brujula(_ r: Double) {
        rumbo = r
        if !hay { hay = true }
        let g = Int(r.rounded()) % 360
        if g != grados { grados = g }
        guard reloj == nil else { return }
        reloj = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.paso() }
    }

    func mapa(giro: Double) { giroMapa = giro }

    func roca(_ p: CGPoint?) { if p != punto { punto = p } }

    func apagar() {
        reloj?.invalidate(); reloj = nil
        hay = false; angulo = .nan; punto = nil
    }

    private func paso() {
        let objetivo = GuiaPantalla.luzEnPantalla(rumbo: rumbo, mapa: giroMapa)
        let n = GuiaPantalla.suavizar(angulo, hacia: objetivo, k: 0.2)
        if !angulo.isFinite || abs(n - angulo) > 0.05 { angulo = n }
    }
}

/// Sobre el mapa de Google: la roca va donde el mapa dice que estás.
private struct RocaSobreMapa: View {
    @ObservedObject private var rumbo = RumboGuia.shared

    var body: some View {
        GeometryReader { _ in
            if let p = rumbo.punto {
                RocaGuia().position(p)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Tu punto en el mapa: la roca de Alma (la misma de toda la app, con su halo y su pulso) y, debajo, su luz de rumbo.
struct RocaGuia: View {
    @ObservedObject private var rumbo = RumboGuia.shared
    static let diametro: CGFloat = RocaTokens.Tam.mapa
    static let radioLuz: CGFloat = 120

    var body: some View {
        ZStack {
            if rumbo.hay, rumbo.angulo.isFinite {
                LuzDeRumbo(radio: RocaGuia.radioLuz)
                    .rotationEffect(.degrees(rumbo.angulo))
            }
            RocaAlma(diametro: RocaGuia.diametro)
        }
        .frame(width: RocaGuia.radioLuz * 2, height: RocaGuia.radioLuz * 2)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("Tú estás aquí. La luz de la roca apunta hacia donde mira tu teléfono.")
    }
}

/// La luz de rumbo: un cono de 90° (GuiaPantalla.apertura) con los colores del halo (azul, lavanda, coral, durazno),
/// más fuerte al centro y cerca de la roca, con el borde difuminado. Apunta hacia arriba; quien lo usa lo gira.
struct LuzDeRumbo: View {
    var radio: CGFloat

    var body: some View {
        let mitad = GuiaPantalla.apertura / 2
        let c = RocaAlma.atardecer
        Sector(apertura: GuiaPantalla.apertura)
            .fill(AngularGradient(stops: [
                .init(color: c[0].opacity(0.22), location: 0),
                .init(color: c[1].opacity(0.45), location: 0.24),
                .init(color: c[2].opacity(0.66), location: 0.5),
                .init(color: c[3].opacity(0.45), location: 0.76),
                .init(color: c[4].opacity(0.22), location: 1),
            ], center: .center, startAngle: .degrees(-90 - mitad), endAngle: .degrees(-90 + mitad)))
            .mask {
                EllipticalGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .clear, location: 0.1),
                .init(color: .black, location: 0.17),
                .init(color: .black.opacity(0.75), location: 0.45),
                .init(color: .black.opacity(0.25), location: 0.75),
                .init(color: .clear, location: 1),
                ], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            }
            .blur(radius: radio * 0.05)
            .frame(width: radio * 2, height: radio * 2)
            .allowsHitTesting(false)
    }
}

/// Un sector de círculo centrado hacia arriba.
struct Sector: Shape {
    var apertura: Double

    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), radio = min(r.width, r.height) / 2
        var p = Path()
        p.move(to: c)
        p.addArc(center: c, radius: radio, startAngle: .degrees(-90 - apertura / 2), endAngle: .degrees(-90 + apertura / 2), clockwise: false)
        p.closeSubpath()
        return p
    }
}
