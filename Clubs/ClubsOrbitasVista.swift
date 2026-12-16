import SwiftUI

/// LA ESCENA DEL GRUPO PRIVADO (banco v2): las tres órbitas de personas alrededor del centro. Un solo bucle de animación
/// (el TimelineView de aquí, el único de Clubs) mueve a las personas y la reacción del centro, y se apaga en reposo: en
/// silencio el centro respira sin bucle (ClubsCentroVista). Cada persona viaja con dos resortes a la vez (ángulo y órbita
/// continua; el tamaño sale de la órbita: RocaTokens.Resortes.seguir), así el camino es una curva y se puede interrumpir;
/// quien sube a la 1ª empuja al último de la 1ª, que baja a la 2ª con el mismo resorte. Con «Reducir movimiento», todo en su
/// lugar, sin viajes ni gelatina. El orden y los lugares: ClubsOrbitasReglas.
struct ClubsEscena: View {
    @ObservedObject var estado: ClubsGrupoEstado
    @ObservedObject var mov: ClubsMovimiento
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var tam: CGSize = .zero

    var body: some View {
        GeometryReader { g in
            let G = ClubsOrbitasReglas.geometria(ancho: Double(g.size.width), alto: Double(g.size.height))
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !mov.vivo)) { ctx in
                let _ = mov.paso(ctx.date.timeIntervalSinceReferenceDate, quieto: quieto)
                ZStack {
                    ClubsOrbitasVista(estado: estado, mov: mov, geometria: G)
                    ClubsCentroVista(estado: estado, diametro: CGFloat(G.centro), voz: mov.centro)
                        .position(x: g.size.width / 2, y: g.size.height / 2)
                        .zIndex(60)
                }
                .frame(width: g.size.width, height: g.size.height)
            }
            .onAppear { tam = g.size; ordenar(animar: false, en: g.size) }
            .onChange(of: g.size) { _, s in tam = s; ordenar(animar: false, en: s) }
        }
        .onChange(of: estado.cargando) { _, c in if !c { ordenar(animar: false) } }
        .onChange(of: estado.notas) { _, _ in ordenar(animar: true) }
        .onChange(of: estado.grupo.personas) { _, _ in ordenar(animar: true) }
        .onChange(of: quieto) { _, q in mov.reducir(q) }
    }

    /// Cada quien a su órbita y a su lugar (ClubsOrbitasReglas). Al abrir y al cambiar de tamaño, sin viaje.
    private func ordenar(animar: Bool, en medida: CGSize? = nil) {
        let tam = medida ?? self.tam
        guard !estado.cargando, tam.width > 40, tam.height > 40 else { return }
        let O = ClubsOrbitasReglas.self
        let a = O.actividad(personas: estado.grupo.personas, notas: estado.notas, ahora: Date())
        mov.ordenar(O.orden(a), nuevos: Set(a.filter(\.nuevo).map(\.id)),
                    geometria: O.geometria(ancho: Double(tam.width), alto: Double(tam.height)),
                    animar: animar && !quieto && !mov.viajes.isEmpty)
    }
}

/// Las tres órbitas: sus líneas guía y cada persona en su lugar de ese instante (lo que diga ClubsMovimiento), con el
/// circulito de sus Moments si compartió alguno (T5, ClubsCirculitoMoments).
struct ClubsOrbitasVista: View {
    @ObservedObject var estado: ClubsGrupoEstado
    @ObservedObject var mov: ClubsMovimiento
    let geometria: ClubsOrbitasReglas.Geometria
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        let fondo = ClubsTema.fondo(esquema == .dark)
        let t = Tema.tintas(sobre: fondo)
        let G = geometria
        let cx = G.ancho / 2, cy = G.alto / 2
        ZStack {
            ClubsGuias(geometria: G, color: t.suave)
            ForEach(estado.grupo.personas) { p in
                if let v = mov.viajes[p.id] {
                    let r = ClubsOrbitasReglas.radios(G, v.ro.x)
                    let pt = ClubsOrbitasReglas.punto(r, v.th.x)
                    let cir = ClubsMomentsGrupoReglas.circulito(estado.moments, de: p.id, ahora: Date())
                    ClubsPersonaEnOrbita(persona: p, tam: CGFloat(r.p), nuevo: mov.nuevos.contains(p.id),
                                         orbita: mov.orbita[p.id] ?? 3, tintas: t, fondo: fondo)
                        .background {
                            // La Carpeta (T18): detrás de cada persona, las últimas 3 cosas que subió; tocarlo abre lo suyo.
                            ClubsAbanicoDePersona(estado: estado, persona: p, tam: CGFloat(r.p), tintas: t, fondo: fondo)
                        }
                        .overlay {
                            // El circulito de sus Moments (T5), del lado de afuera: tocarlo abre la hoja sin cortar la nota.
                            if let cir {
                                let l = ClubsMomentsGrupoReglas.lugarCirculito(x: pt.x, y: pt.y, tam: r.p)
                                ClubsCirculitoMoments(circulito: cir, persona: p, diametro: CGFloat(l.diametro), fondo: fondo,
                                                      oscuro: esquema == .dark) { estado.abrirMoments(p) }
                                    .offset(x: CGFloat(l.dx), y: CGFloat(l.dy))
                            }
                        }
                        .opacity(min(1, max(0, 4 - v.ro.x)))
                        .position(x: CGFloat(cx + pt.x), y: CGFloat(cy + pt.y))
                        .zIndex(40 - v.ro.x * 8 + (abs(v.ro.x - v.ro.meta) > 0.05 ? 12 : 0))
                }
            }
        }
        .frame(width: CGFloat(G.ancho), height: CGFloat(G.alto))
    }
}

/// Las tres órbitas, apenas dibujadas (se lee quién está más cerca del centro); la 3ª punteada.
struct ClubsGuias: View {
    let geometria: ClubsOrbitasReglas.Geometria
    let color: Color

    var body: some View {
        let G = geometria
        let cx = G.ancho / 2, cy = G.alto / 2
        ZStack {
            ForEach(0..<3, id: \.self) { k in
                Path { camino in
                    for tramo in ClubsOrbitasReglas.guia(G, orbita: k) {
                        for (i, q) in tramo.enumerated() {
                            let pt = CGPoint(x: cx + q.x, y: cy + q.y)
                            if i == 0 { camino.move(to: pt) } else { camino.addLine(to: pt) }
                        }
                    }
                }
                .stroke(color.opacity(k == 2 ? 0.4 : 0.25),
                        style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: k == 2 ? [2, 4] : []))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Una persona en su órbita: su cara (ClubsCaraVista) con su aro y, si acaba de entrar, «Nuevo» o «Nueva».
struct ClubsPersonaEnOrbita: View {
    let persona: ClubsPersona
    let tam: CGFloat
    let nuevo: Bool
    let orbita: Int
    let tintas: Tema.Tintas
    let fondo: UInt32

    var body: some View {
        ZStack {
            Circle().fill(Tema.color(fondo))
            ClubsCaraVista(persona: persona, tam: max(1, tam - 6))
            Circle().stroke(tintas.suave.opacity(0.3), lineWidth: 1.5)
        }
        .frame(width: tam, height: tam)
        .overlay(alignment: .bottom) {
            if nuevo {
                Text(ClubsOrbitasReglas.etiquetaNuevo(persona.nombre))
                    .font(Tema.letra(TemaReglas.etiqueta, .negrita))
                    .foregroundStyle(Tema.color(fondo))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(tintas.principal))
                    .fixedSize()
                    .offset(y: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(persona.nombre + (persona.esAnfitrion ? ", Anfitrión" : "") + ", órbita \(orbita)"
                            + (nuevo ? ": recién llega" : ""))
    }
}

/// EL ÚNICO BUCLE DE CLUBS: los viajes de las personas (dos resortes cada una) y la reacción del centro a la voz (la
/// gelatina de la roca, RocaPulso.Gelatina, con sus resortes q, luz y halo). Lo avanza el TimelineView de ClubsEscena, que
/// solo corre mientras `vivo`; cuando todo llega y no hay voz, se apaga solo.
/// La voz la pone quien suena (T3: la tuya mientras grabas; T4: la envolvente de la nota) con ponVoz.
final class ClubsMovimiento: ObservableObject {
    typealias Resorte = ClubsOrbitasReglas.Resorte
    /// El viaje de una persona: su ángulo y su órbita continua (1, 2, 3 y 4 = afuera).
    struct Viaje: Equatable {
        var th: Resorte
        var ro: Resorte
    }

    @Published private(set) var vivo = false
    private(set) var viajes: [String: Viaje] = [:]
    /// La órbita (1, 2 o 3) a la que va cada uno y quiénes son nuevos (la etiqueta).
    private(set) var orbita: [String: Int] = [:]
    private(set) var nuevos: Set<String> = []
    /// La gelatina de la roca: la única cuenta de la voz (nunca otra).
    let gelatina = RocaPulso.Gelatina()
    private var q = Resorte(0, respuesta: ClubsCentroReglas.resorteEntra[0], amortiguacion: ClubsCentroReglas.resorteEntra[1], eps: 0.001)
    private var luz = Resorte(ClubsCentroReglas.luzQuieta, respuesta: ClubsCentroReglas.resorteBase[0],
                              amortiguacion: ClubsCentroReglas.resorteBase[1], eps: 0.001)
    private var halo = Resorte(ClubsCentroReglas.haloQuieto, respuesta: ClubsCentroReglas.resorteBase[0],
                               amortiguacion: ClubsCentroReglas.resorteBase[1], eps: 0.001)
    private var voz: (() -> Double)?
    private var quieto = false
    private var ultimo = 0.0
    private var llegadas = 0

    /// Lo que la voz le hace al centro en este instante.
    var centro: ClubsCentroReglas.Voz { ClubsCentroReglas.voz(de: gelatina, q: q.x, luzBase: luz.x, haloBase: halo.x) }

    /// Cada quien a su órbita (ids de adentro hacia afuera) y a su lugar sin cruces. Con `animar`, viajan (quien llega, desde
    /// afuera); sin `animar`, ya están ahí.
    func ordenar(_ orbitas: [[String]], nuevos: Set<String>, geometria g: ClubsOrbitasReglas.Geometria, animar: Bool) {
        let O = ClubsOrbitasReglas.self
        let todos = Set(orbitas.joined())
        for id in Array(viajes.keys) where !todos.contains(id) { viajes[id] = nil; orbita[id] = nil }
        for (k, ids) in orbitas.enumerated() where !ids.isEmpty {
            if animar {
                for id in ids where viajes[id] == nil {   // quien llega entra desde afuera
                    llegadas += 1
                    viajes[id] = Viaje(th: .seguir(-Double.pi / 2 + Double(llegadas) * 2.1, eps: 0.0015), ro: .seguir(4, eps: 0.002))
                }
            }
            let metas = O.metas(huecos: O.huecos(g, orbita: k, cuantos: ids.count), desde: ids.map { viajes[$0]?.th.x ?? .nan })
            for (i, id) in ids.enumerated() where i < metas.count {
                var v = viajes[id] ?? Viaje(th: .seguir(metas[i], eps: 0.0015), ro: .seguir(Double(k + 1), eps: 0.002))
                if animar { v.th.a(metas[i]); v.ro.a(Double(k + 1)) } else { v.th.pon(metas[i]); v.ro.pon(Double(k + 1)) }
                viajes[id] = v
                orbita[id] = k + 1
            }
        }
        self.nuevos = nuevos
        objectWillChange.send()
        if animar { despierta() }
    }

    /// La voz que mueve el centro, de 0 a 1 (la envolvente de una nota o tu nivel al grabar); nil = silencio.
    func ponVoz(_ fuente: (() -> Double)?) {
        let C = ClubsCentroReglas.self
        voz = fuente
        if fuente != nil {
            q.cfg(respuesta: C.resorteEntra[0], amortiguacion: C.resorteEntra[1]); q.a(1)
            luz.cfg(respuesta: C.resorteBase[0], amortiguacion: C.resorteBase[1]); luz.a(C.luzSonando)
            halo.cfg(respuesta: C.resorteBase[0], amortiguacion: C.resorteBase[1]); halo.a(C.haloSonando)
        } else {
            q.cfg(respuesta: C.resorteSale[0], amortiguacion: C.resorteSale[1]); q.a(0)
            luz.cfg(respuesta: C.resorteSale[0], amortiguacion: C.resorteSale[1]); luz.a(C.luzQuieta)
            halo.cfg(respuesta: C.resorteSale[0], amortiguacion: C.resorteSale[1]); halo.a(C.haloQuieto)
        }
        despierta()
    }

    /// «Reducir movimiento»: todos a su lugar, sin gelatina.
    func reducir(_ siNo: Bool) {
        quieto = siNo
        guard siNo else { return }
        llegar()
        objectWillChange.send()
    }

    /// Un cuadro del bucle (lo llama el TimelineView). `t` en segundos.
    func paso(_ t: Double, quieto: Bool) {
        guard vivo, t.isFinite else { return }
        self.quieto = quieto
        if quieto { llegar(); dormir(); return }
        let dt = ultimo > 0 ? min(0.034, max(0, t - ultimo)) : 0.016
        ultimo = t
        var sigue = false
        for id in Array(viajes.keys) {
            guard var v = viajes[id] else { continue }
            let a = v.th.paso(dt), b = v.ro.paso(dt)
            viajes[id] = v
            sigue = sigue || a || b
        }
        gelatina.paso(t, nivel: voz?() ?? 0)
        let a = q.paso(dt), b = luz.paso(dt), c = halo.paso(dt)
        sigue = sigue || a || b || c || voz != nil || !ClubsCentroReglas.enReposo(gelatina, q: q.x)
        if !sigue { dormir() }
    }

    private var seMueve: Bool {
        if quieto { return false }
        return voz != nil || !q.enReposo || !luz.enReposo || !halo.enReposo || !ClubsCentroReglas.enReposo(gelatina, q: q.x)
            || viajes.values.contains(where: { !$0.th.enReposo || !$0.ro.enReposo })
    }

    private func llegar() {
        for id in Array(viajes.keys) {
            guard var v = viajes[id] else { continue }
            v.th.pon(v.th.meta); v.ro.pon(v.ro.meta)
            viajes[id] = v
        }
        q.pon(q.meta); luz.pon(luz.meta); halo.pon(halo.meta)
        gelatina.reiniciar()
    }

    private func despierta() {
        guard !vivo else { return }
        ultimo = 0
        if ClubsCentroReglas.enReposo(gelatina, q: q.x) { gelatina.reiniciar() }
        vivo = true
    }

    /// Apaga el bucle (fuera del cuadro: no se cambia el estado mientras se dibuja) si de verdad ya nada se mueve.
    private func dormir() {
        DispatchQueue.main.async { [weak self] in
            guard let s = self, s.vivo, !s.seMueve else { return }
            s.vivo = false
        }
    }
}

/// «Simular» (solo el grupo de ejemplo, como el banco): «Habla alguien callado» deja una nota de alguien de la 3ª órbita, que
/// sube a la 1ª; «Entra alguien nuevo» trae a una persona inventada, que llega a la 1ª con «Nuevo».
struct ClubsSimular: View {
    @ObservedObject var estado: ClubsGrupoEstado
    @State private var vez = 0
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        if let ejemplo = estado.servidor as? ClubsServidorEjemplo {
            let t = Tema.tintas(sobre: ClubsTema.fondo(esquema == .dark))
            Menu {
                Button("Habla alguien callado") { habla(ejemplo) }
                Button("Entra alguien nuevo") { entra(ejemplo) }
            } label: {
                Text("Simular")
                    .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
                    .foregroundStyle(t.suave)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .overlay(Capsule().stroke(t.suave.opacity(0.4), lineWidth: 1))
                    .contentShape(Capsule())
            }
            .accessibilityLabel("Simular, solo en el grupo de ejemplo")
        }
    }

    private func habla(_ ej: ClubsServidorEjemplo) {
        let O = ClubsOrbitasReglas.self
        let a = O.actividad(personas: estado.grupo.personas, notas: estado.notas, ahora: Date())
        var fuera = Set(a.filter(\.nuevo).map(\.id))
        if let yo = estado.grupo.yo?.id { fuera.insert(yo) }
        guard let id = O.callado(O.orden(a), excluir: fuera, vez: vez), ej.hablaAhora(id) != nil else { return }
        vez += 1
        estado.notas = ej.historiasAhora(desde: nil)
    }

    private func entra(_ ej: ClubsServidorEjemplo) {
        guard ej.entrarAhora() != nil else { estado.aviso = "Ya entraron todas las personas del ejemplo."; return }
        estado.grupo = ej.grupo
    }
}
