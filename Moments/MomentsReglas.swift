import Foundation

/// La Cámara de Alma, rebanada 2: la cámara en vivo con Moments (Juan, 13-dic-2026, banco «Cámara de Alma»). Lógica pura, sin
/// iOS: se prueba sola en Pruebas/Moments (testflight.yml, «Probar la cámara en vivo y Moments»). La usa CamaraEnVivo.swift.
///   · Tres tipos, en palabras arriba: **Foto · Video · Moments**. Cada foto, video o Moment entra como toma al rollo abierto,
///     igual que las importadas (CamaraRollos.agregar).
///   · Lo que Juan eligió en el banco (tinta): en vertical, **B · Perillas al pulgar** (las perillas abajo, junto al botón); en
///     horizontal, **A · Placa clásica** (las perillas arriba en las esquinas y el botón a la derecha).
///   · Zoom: deslizar el dedo arriba y abajo sobre la imagen acerca y aleja (también mientras graba), con las marcas ×0,5 · ×1 ·
///     ×2 (×0,5 solo si el teléfono tiene gran angular).
///   · **Moment**: mantener el Obturador de goma (ObturadorReglas) graba hasta 5 s a la mayor velocidad de cuadros que dé la
///     cámara (hasta 240 por segundo). Lo que se ve y se guarda es **solo el tramo en cámara lenta** (Juan, 16-dic-2026: «el usuario no mira el video en tiempo real. Solo se
///     reproduce y se guarda lo que se guarde como moment»), en bucle al revisarlo y a 30 cuadros fijos, y **siempre dura 5 s**
///     (si lo grabado es poco, se estira más lento; nunca se acelera). El tramo lo elige la app (el de más movimiento; si no se
///     mueve nada, el del centro) y se arrastra en una barrita. El lento se arma
///     con AVMutableComposition y scaleTimeRange (MomentoArmado.swift) y sin parpadeo (MomentoImagenReglas).
enum MomentsReglas {

    // MARK: - Los tipos

    enum Tipo: String, CaseIterable, Codable {
        case foto, video, moments

        var nombre: String {
            switch self {
            case .foto: return "Foto"
            case .video: return "Video"
            case .moments: return "Moments"
            }
        }
    }

    // MARK: - El acomodo (lo que Juan eligió en el banco)

    enum Acomodo: Equatable {
        /// Vertical, B: las perillas abajo, junto al botón, al alcance del pulgar.
        case perillasAlPulgar
        /// Horizontal, A: las perillas arriba en las esquinas, el botón a la derecha.
        case placaClasica
    }

    static func acomodo(ancho: Double, alto: Double) -> Acomodo { ancho > alto ? .placaClasica : .perillasAlPulgar }

    // MARK: - Zoom

    /// Lo que hay que deslizar para doblar (o partir a la mitad) el zoom.
    static let puntosPorDoble = 220.0
    /// Hasta dónde acerca (×10: más allá la imagen se deshace).
    static let zoomVisibleMaximo = 10.0

    /// El zoom que se ve («×1» es la cámara normal) a partir del factor del dispositivo. `base` es el factor del dispositivo que
    /// equivale a ×1: 2 en un iPhone con gran angular (su factor 1 es el gran angular, ×0,5); 1 si no tiene.
    static func visible(_ dispositivo: Double, base: Double) -> Double { base > 0 ? dispositivo / base : dispositivo }
    static func dispositivo(_ visible: Double, base: Double) -> Double { visible * max(base, 0.0001) }

    /// Deslizar sobre la imagen: hacia arriba acerca y hacia abajo aleja, parejo (cada `puntosPorDoble` dobla el zoom).
    /// `dy` es lo que se movió el dedo desde que tocó (negativo = hacia arriba). Se queda dentro de lo que da la cámara.
    static func zoomArrastre(inicial: Double, dy: Double, minimo: Double, maximo: Double) -> Double {
        let z = inicial * pow(2, -dy / puntosPorDoble)
        return max(minimo, min(maximo, z))
    }

    /// En Moments el zoom va de ×0,5 a ×3 (Juan, 15-dic-2026: «deberíamos poder hacer zoom hasta 3X y salir hasta 0.5X»):
    /// a 240 cuadros más allá de ×3 la imagen se deshace.
    static let zoomMaximoMoments = 3.0

    /// Lo más que se ve con ese tipo: ×3 en Moments, ×10 en Foto y Video.
    static func topeVisible(_ t: Tipo) -> Double { t == .moments ? zoomMaximoMoments : zoomVisibleMaximo }

    /// Lo más que acerca el dispositivo (su máximo, sin pasar del tope visible: ×10, o ×3 en Moments).
    static func maximoDispositivo(maximo: Double, base: Double, tope: Double = zoomVisibleMaximo) -> Double {
        min(maximo, dispositivo(tope, base: base))
    }

    /// Las marcas: ×0,5 (si hay gran angular) · ×1 · ×2, las que quepan; en Moments también ×3 (su tope).
    static func marcas(base: Double, maximoVisible: Double, tipo: Tipo = .foto) -> [Double] {
        var m: [Double] = base > 1.01 ? [1 / base, 1, 2] : [1, 2]
        if tipo == .moments { m.append(zoomMaximoMoments) }
        m = m.filter { $0 <= maximoVisible + 0.001 }
        return m.isEmpty ? [1] : m
    }

    /// La marca que se cruzó al deslizar (para el toquecito en la mano), o nil.
    static func marcaCruzada(antes: Double, despues: Double, marcas: [Double]) -> Double? {
        let cruzadas = marcas.filter { (antes < $0 && despues >= $0) || (antes > $0 && despues <= $0) }
        return cruzadas.min { abs($0 - despues) < abs($1 - despues) }
    }

    /// «×0,5», «×1», «×2», «×3,4».
    static func etiqueta(_ visible: Double) -> String {
        let d = (visible * 10).rounded() / 10
        if d == d.rounded() { return "×\(Int(d))" }
        return "×" + String(format: "%.1f", d).replacingOccurrences(of: ".", with: ",")
    }

    /// La marca elegida (la más cercana al zoom de ahora), para pintarla en ámbar.
    static func marcaCercana(_ visible: Double, marcas: [Double]) -> Double? {
        marcas.min(by: { abs(log($0 / visible)) < abs(log($1 / visible)) }).flatMap { abs(log($0 / visible)) < 0.08 ? $0 : nil }
    }

    // MARK: - El formato de Moments

    /// Un formato de la cámara: su tamaño y lo más rápido que graba.
    struct Formato: Equatable {
        var ancho: Int
        var alto: Int
        var fps: Double
        /// Lo que desempata entre formatos del mismo tamaño y velocidad (iOS da varios iguales por fuera): si el teléfono lo
        /// estabiliza y si junta puntos del sensor.
        var estabiliza = false
        var binado = false

        /// Más es mejor: primero la mano quieta y luego el detalle de verdad (sin juntar puntos).
        var desempate: Int { (estabiliza ? 2 : 0) + (binado ? 0 : 1) }
    }

    /// Un Moment graba 5 s.
    static let segundos = 5.0
    /// Lo más rápido que se pide (la cámara del iPhone llega a 240 cuadros por segundo).
    static let fpsMaximo = 240.0
    /// Lo más grande que conviene para un Moment (1080p): más grande no da más velocidad.
    static let pixelesIdeales = 1920 * 1080

    /// Con zoom, la calidad (Juan, 18-dic-2026: «mejorar la calidad cuando hacemos zoom»): el zoom digital recorta el
    /// formato (a ×3, 1080p queda en 640×360 estirado). Desde ×1,3 se elige el formato que deja más píxeles de verdad en lo
    /// que se ve (4K a 120 en vez de 1080p a 240), sin bajar de 120 cuadros si hay alguno así.
    static let zoomCalidad = 1.3
    static let fpsZoomMinimo = 120.0

    /// El mejor formato para un Moment: el más rápido (hasta 240); entre iguales, el más grande sin pasar de 1080p; si todos
    /// pasan, el más chico. Con zoom mayor a ×1,3 (`zoomCalidad`), primero la calidad y luego la velocidad: los píxeles que
    /// quedan tras el recorte (hasta 1080p) y entre iguales el más rápido. nil si no hay formatos.
    static func mejorFormato(_ fs: [Formato], zoom: Double = 1) -> Int? {
        guard !fs.isEmpty else { return nil }
        if zoom > zoomCalidad {
            let rapidos = fs.indices.filter { fs[$0].fps >= fpsZoomMinimo - 0.01 }
            let candidatos = rapidos.isEmpty ? Array(fs.indices) : rapidos
            func calidad(_ f: Formato) -> (Double, Double) {
                let utiles = (Double(f.ancho) / zoom) * (Double(f.alto) / zoom)
                return (min(utiles, Double(pixelesIdeales)), min(f.fps, fpsMaximo))
            }
            return candidatos.max { a, b in
                let pa = calidad(fs[a]), pb = calidad(fs[b])
                if pa.0 != pb.0 { return pa.0 < pb.0 }
                if pa.1 != pb.1 { return pa.1 < pb.1 }
                let xa = fs[a].ancho * fs[a].alto, xb = fs[b].ancho * fs[b].alto
                if xa != xb { return xa > xb }   // entre iguales, el más chico (menos trabajo)
                return fs[a].desempate < fs[b].desempate
            }
        }
        func puntos(_ f: Formato) -> (Double, Int) {
            let px = f.ancho * f.alto
            return (min(f.fps, fpsMaximo), px <= pixelesIdeales ? px : -px)
        }
        return fs.indices.max { a, b in
            let pa = puntos(fs[a]), pb = puntos(fs[b])
            if pa.0 != pb.0 { return pa.0 < pb.0 }
            return pa.1 != pb.1 ? pa.1 < pb.1 : fs[a].desempate < fs[b].desempate
        }
    }

    /// Los cuadros por segundo que graba un Moment con ese formato.
    static func fpsMoment(_ f: Formato) -> Double { min(f.fps, fpsMaximo) }

    // MARK: - El tramo lento

    /// El video final va a 30 cuadros: el lento se estira hasta que cada cuadro grabado se vea (240 → 8 veces más lento).
    static let cuadrosSalida = 30.0
    static let lentoMaximo = 8.0
    /// **Lo que dura un Moment al verse: siempre 5 s** (Juan, 16-dic-2026: «siempre la reproducción tiene que ser de 5
    /// segundos. Si no, tenemos que alargar el video»).
    static let duracionMoment = segundos
    /// Lo largo del tramo lento a 240 cuadros: lo que, estirado ×8, dura los 5 s (0,625 s). Con menos cuadros el tramo es más
    /// largo (MomentsReglas.largoTramo).
    static let tramoLento = duracionMoment / lentoMaximo
    /// Debajo de esto (diferencia media entre cuadros, de 0 a 1) no hay movimiento que elegir: va el tramo del centro.
    static let movimientoMinimo = 0.004

    /// Cuántas veces más lento va el tramo: 240 → 8, 120 → 4, 60 → 2, 30 → 1. La toma dice a veces 239,9 en vez de 240: con
    /// un pelo de holgura sigue siendo 8 (con 7 saldrían cuadros de más y el lento no iría parejo a 30).
    static func factorLento(fps: Double) -> Double {
        max(1, min(lentoMaximo, (fps / cuadrosSalida + 0.05).rounded(.down)))
    }

    // MARK: - La cadencia: un cuadro grabado por cuadro del Moment (Juan, 24-dic-2026: «el slow motion nativo funciona casi
    // perfecto; el de Moments no, a pesar de que es el mismo celular»)
    //
    // Tres cosas rompían el paso parejo de los cuadros:
    //   · Los cuadros por segundo salían del promedio del archivo: si la cámara soltaba unos pocos (232 en vez de 240), el
    //     lento pasaba de ×8 a ×7 y 1 de cada 7 cuadros grabados no se veía (`fpsParejo`).
    //   · El tramo empezaba justo en el borde entre dos cuadros y los tiempos se redondeaban a 1/600 s (1/240 s son 2,5
    //     marcas): cada cuadro del Moment podía caer en el de antes o en el de después (`alinear`: ahora cae en medio).
    //   · Con poca luz (120 o 60 cuadros) una toma de 1 s no alcanza para 5 s y se repetían cuadros (`minimoGrabado`).

    /// Las marcas de tiempo por segundo al armar: 24 000 da exacto 1/240, 1/120, 1/60, 1/30 y sus mitades.
    static let escalaTiempo: Int32 = 24_000

    /// Los cuadros por segundo de verdad: los que pidió la cámara, aunque el promedio del archivo diga algo menos porque se
    /// soltó alguno. Si el archivo dice otra cosa muy distinta (o no se sabe la cámara), manda el archivo, redondeado a la
    /// velocidad conocida más cercana.
    static func fpsParejo(archivo: Double, camara: Double) -> Double {
        let a = archivo.isFinite ? archivo : 0, c = camara.isFinite ? camara : 0
        guard a > 1 else { return c > 1 ? c : cuadrosSalida }
        if c > 1, abs(a - c) / c <= 0.2 { return c }
        for k in [240.0, 120, 60, 30] where abs(a - k) / k <= 0.05 { return k }
        return a
    }

    /// Lo menos que hay que grabar para que 5 s de lento no repitan cuadros, con una décima de margen: 0,73 s a 240, 1,35 s
    /// a 120 y 2,6 s a 60. Nunca más de los 5 s de un Moment.
    static func minimoGrabado(fps: Double) -> Double {
        guard fps > 1 else { return 0 }
        return min(segundos, duracionMoment / factorLento(fps: fps) + 0.1)
    }

    /// Hasta dónde sirve la toma: donde se soltó o, si eso no alcanza para el lento, lo que la cámara siguió grabando por
    /// debajo (`minimoGrabado`). nil (llegó a los 5 s) se queda igual.
    static func corteUtil(_ corte: Double?, fps: Double) -> Double? { corte.map { max($0, minimoGrabado(fps: fps)) } }

    /// El cuadro que se ve en el segundo `t`: el último que ya empezó (así lo elige iOS). `tiempos` va en orden.
    static func cuadroEn(_ t: Double, tiempos: [Double]) -> Int {
        var lo = 0, hi = tiempos.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if tiempos[mid] <= t { lo = mid + 1 } else { hi = mid }
        }
        return max(0, lo - 1)
    }

    /// Cuántos cuadros del Moment repiten el de antes y cuántos cuadros grabados se saltan, si empieza en `inicio` y va a
    /// `factor` veces más lento.
    static func cadencia(inicio: Double, factor: Double, tiempos: [Double]) -> (repetidos: Int, saltados: Int) {
        guard tiempos.count > 1, factor > 0 else { return (0, 0) }
        let n = Int((duracionMoment * cuadrosSalida).rounded()), paso = 1 / (cuadrosSalida * factor)
        var antes = cuadroEn(inicio, tiempos: tiempos), rep = 0, sal = 0
        for j in 1 ..< n {
            let k = cuadroEn(inicio + Double(j) * paso, tiempos: tiempos)
            if k == antes { rep += 1 } else { sal += k - antes - 1 }
            antes = k
        }
        return (rep, sal)
    }

    /// Lo más que se corre el tramo para esquivar un cuadro que la cámara soltó (0,05 s de la toma: no se nota al elegir).
    static let holguraTramo = 0.05

    /// El principio del tramo, puesto **en medio** de un cuadro grabado (así ningún redondeo cambia de cuadro) y, si la cámara
    /// soltó alguno por ahí, corrido hasta `holguraTramo` a donde haya menos repetidos. Sin medidas, se queda como está.
    static func alinear(inicio: Double, largo: Double, factor: Double, fps: Double, duracion: Double, tiempos: [Double]) -> Double {
        guard tiempos.count > 1, fps > 1 else { return inicio }
        let medio = 0.5 / fps
        let base = cuadroEn(max(tiempos[0], inicio), tiempos: tiempos)
        let alcance = max(1, Int((holguraTramo * fps).rounded()))
        var mejor: (inicio: Double, malos: Int, lejos: Double)?
        for k in max(0, base - alcance) ... min(tiempos.count - 1, base + alcance) {
            let i = tiempos[k] + medio
            guard i + largo <= duracion + 1e-9 else { break }
            let c = cadencia(inicio: i, factor: factor, tiempos: tiempos)
            let malos = c.repetidos + c.saltados, lejos = abs(i - medio - inicio)
            if mejor == nil || malos < mejor!.malos || (malos == mejor!.malos && lejos < mejor!.lejos - 1e-9) { mejor = (i, malos, lejos) }
        }
        return mejor?.inicio ?? inicio
    }

    struct Tramo: Equatable {
        var inicio: Double
        var fin: Double
        var largo: Double { fin - inicio }
    }

    /// Lo largo del tramo que, en cámara lenta, dura justo los 5 s: lo que da `factorLento` (un cuadro grabado por cuadro del
    /// Moment: 0,625 s a 240, 1,25 s a 120, 2,5 s a 60). Si la toma es más corta, la toma entera: se estira más lento hasta
    /// los 5 s; nunca se acelera.
    static func largoTramo(duracion: Double, fps: Double) -> Double {
        min(max(0, duracion), duracionMoment / factorLento(fps: fps))
    }

    /// El tramo del centro, de `largo` (o la toma entera si es más corta).
    static func tramoCentral(duracion: Double, largo: Double = tramoLento) -> Tramo {
        let d = max(0, duracion), l = min(largo, d)
        let i = (d - l) / 2
        return Tramo(inicio: i, fin: i + l)
    }

    /// Mover el tramo (arrastrarlo en la barrita): mismo largo, dentro de la toma.
    static func moverTramo(inicio: Double, largo: Double = tramoLento, duracion: Double) -> Tramo {
        let d = max(0, duracion), l = min(largo, d)
        let i = max(0, min(inicio, d - l))
        return Tramo(inicio: i, fin: i + l)
    }

    /// El tramo que elige la app: la ventana de `largo` con más movimiento. `movimiento[k]` es cuánto cambia la imagen entre
    /// `k·paso` y `(k+1)·paso` (de 0 a 1). Si casi no se mueve nada, el tramo del centro.
    static func tramoPorDefecto(movimiento: [Double], paso: Double, duracion: Double, largo: Double = tramoLento) -> Tramo {
        let d = max(0, duracion)
        guard paso > 0, !movimiento.isEmpty, d > largo else { return tramoCentral(duracion: d, largo: largo) }
        let w = max(1, min(movimiento.count, Int((largo / paso).rounded())))
        var suma = movimiento[0 ..< w].reduce(0, +)
        var mejor = suma, primero = 0, ultimo = 0
        if movimiento.count > w {
            for k in 1 ... (movimiento.count - w) {
                suma += movimiento[k + w - 1] - movimiento[k - 1]
                if suma > mejor + 1e-9 { mejor = suma; primero = k; ultimo = k }
                else if abs(suma - mejor) <= 1e-9 && ultimo == k - 1 { ultimo = k }
            }
        }
        guard mejor / Double(w) >= movimientoMinimo else { return tramoCentral(duracion: d, largo: largo) }
        // Entre ventanas empatadas, la del medio (el movimiento queda al centro del lento). La ventana de muestras puede no
        // medir justo `largo`: se centra el tramo en ella.
        let k0 = Double(primero + ultimo) / 2
        let centro = (k0 + Double(w) / 2) * paso
        return moverTramo(inicio: centro - largo / 2, largo: largo, duracion: d)
    }

    /// El tramo del **Marcador del Moment** (Moments v3, T2; Juan, 16-dic-2026: «si mientras está presionado hace esa presión
    /// más fuerte, ese es el Moment que queremos: queda como marcador, y un poco antes y un poco después de ese punto es lo que se
    /// muestra primero»): centrado en la marca (`marca`, segundos desde que empezó la toma) y dentro de la toma.
    static func tramoPorMarcador(marca: Double, duracion: Double, largo: Double = tramoLento) -> Tramo {
        moverTramo(inicio: marca - largo / 2, largo: largo, duracion: duracion)
    }

    /// Cuánto cambió la imagen entre dos cuadros chiquitos en gris (bytes de 0 a 255): la diferencia media, de 0 a 1.
    static func diferencia(_ a: [UInt8], _ b: [UInt8]) -> Double {
        let n = min(a.count, b.count)
        guard n > 0 else { return 0 }
        var s = 0
        for i in 0 ..< n { s += abs(Int(a[i]) - Int(b[i])) }
        return Double(s) / Double(n) / 255
    }

    // MARK: - El Moment armado

    /// El plan del Moment: **solo el tramo**, estirado en cámara lenta hasta durar **siempre 5 s** (Juan, 16-dic-2026: «solo
    /// se deben ver los momentos en slow motion»; «siempre la reproducción tiene que ser de 5 segundos»). `duracion` es lo
    /// que dura la toma grabada (la barrita), no el Moment.
    struct Plan: Equatable {
        var duracion: Double
        var tramo: Tramo
        /// Cuántas veces más lento va (siempre 1 o más: nunca se acelera).
        var factor: Double
        /// Lo que dura el Moment ya armado: el tramo estirado, nada más (5 s).
        var duracionFinal: Double { lentoFinal }
        /// Lo que dura el tramo lento ya estirado (lo que se le pide a scaleTimeRange).
        var lentoFinal: Double { tramo.largo * factor }
    }

    /// El tramo toma el largo que da 5 s en lento (largoTramo), con el mismo centro que traía y dentro de la toma; el factor
    /// es lo que falta para llegar a los 5 s (×8 a 240; más si la toma es corta). Con `tiempos` (el segundo de cada cuadro
    /// grabado) empieza en medio de un cuadro (`alinear`): cada cuadro del Moment es un cuadro grabado, sin repetir.
    static func plan(duracion: Double, tramo: Tramo, fps: Double, tiempos: [Double] = []) -> Plan {
        let d = max(0, duracion)
        let l = largoTramo(duracion: d, fps: fps)
        let centro = (tramo.inicio + tramo.fin) / 2
        var t = moverTramo(inicio: centro - l / 2, largo: l, duracion: d)
        let factor = t.largo > 0 ? max(1, duracionMoment / t.largo) : 1
        let i = alinear(inicio: t.inicio, largo: t.largo, factor: factor, fps: fps, duracion: d, tiempos: tiempos)
        t = Tramo(inicio: i, fin: i + t.largo)
        return Plan(duracion: d, tramo: t, factor: factor)
    }

    /// Un segundo del Moment armado → el segundo de la toma grabada (para la marca que corre en la barrita y para saber qué
    /// cuadro grabado se ve en cada cuadro del Moment): el Moment entero cae dentro del tramo.
    static func tiempoGrabado(enFinal t: Double, _ p: Plan) -> Double {
        let t = max(0, min(t, p.duracionFinal))
        return p.tramo.inicio + t / max(1, p.factor)
    }

    // MARK: - Grabando

    /// El reloj de la grabación: «00:03», «01:12».
    static func reloj(_ s: Double) -> String {
        let t = max(0, Int(s.rounded(.down)))
        let m = t / 60, x = t % 60
        return (m < 10 ? "0\(m)" : "\(m)") + ":" + (x < 10 ? "0\(x)" : "\(x)")
    }

    /// Lo que va de un Moment (de 0 a 1), para el anillo del botón.
    static func avance(_ s: Double) -> Double { max(0, min(1, s / segundos)) }

    // MARK: - Cómo se usa (la línea chiquita debajo del visor)

    /// Juan, 15-dic-2026: «tiene que tener en algún lado, en pequeño, una explicación: presiona, graba cinco segundos y
    /// después escoge tu Moment». Desde el 16-dic-2026 el Obturador de goma tiene dos modos (ObturadorReglas): un toque graba
    /// 5 s solo; dejar presionado graba hasta soltar. Solo en Moments y sin grabar (mientras graba manda el reloj).
    static func comoSeUsa(_ t: Tipo, grabando: Bool) -> String? {
        guard t == .moments, !grabando else { return nil }
        return "Toca: 5 s · o mantén y suelta · luego escoge tu Moment"
    }

    /// El tipo con que abre la Cámara si nadie pidió otro: Moments (Juan, 15-dic-2026: «cuando abrimos cámara lo primero que
    /// vemos es Moments»).
    static let tipoDeFabrica: Tipo = .moments

    // MARK: - Los botones de volumen

    // Los botones de volumen son el obturador (Juan, 15-dic-2026: «igual que en la app de cámara del iPhone»). Desde Moments
    // v3, T2, lo que hace cada uno lo dice ObturadorReglas.volumen: en Foto y Video disparan al apretar; en Moments, apretar
    // graba y soltar para (y con el dedo grabando, marcan).

    // MARK: - Escoger el Moment: el tiempo se detiene bajo el dedo

    /// Juan, 15-dic-2026: «mientras el usuario mueve, como que tiene el tiempo; y cuando suelta se empieza a reproducir en
    /// slow motion el fragmento que seleccionó». Mientras el dedo arrastra el tramo, la toma queda quieta en el cuadro donde
    /// empieza el tramo (lo que el dedo «tiene»: sale de la tira de cuadros chicos, sin buscar en el archivo de 240); al
    /// soltar, el Moment armado arranca justo ahí, en lento.
    static func cuadroQuieto(_ t: Tramo) -> Double { t.inicio }
    /// Al soltar, desde dónde suena el Moment armado: desde su principio, que ya es el principio del tramo (es solo el lento).
    static func arranqueAlSoltar(_ p: Plan) -> Double { 0 }

    /// La tira de cuadros chicos para el tiempo detenido: cuántos por segundo y de qué tamaño (el lado largo, en puntos de
    /// imagen). 20 por segundo × 5 s a 400 puntos ≈ 36 MB: liviano y de sobra para la imagen quieta bajo el dedo.
    static let tiraPorSegundo = 20.0
    static let tiraLado = 400.0
    /// Los segundos de la tira para una toma de `duracion`.
    static func tiemposTira(duracion: Double) -> [Double] {
        let d = max(0, duracion)
        guard d > 0 else { return [] }
        let n = max(1, Int((d * tiraPorSegundo).rounded(.down)))
        return (0 ..< n).map { Double($0) / tiraPorSegundo }
    }
    /// El cuadro de la tira más cercano a `t` (nil sin tira).
    static func cuadroDeTira(_ t: Double, cuantos: Int) -> Int? {
        guard cuantos > 0 else { return nil }
        return max(0, min(cuantos - 1, Int((t * tiraPorSegundo).rounded())))
    }
    /// **Elegir el tramo** (Juan, 16-dic-2026: «el usuario debería de poder seleccionar entre diferentes fragmentos del video
    /// para el slow motion (a pesar de que solo puede visualizar los 5 segundos de slow motion)»): debajo de la vista previa,
    /// una tira de cuadros de la toma con la ventana ámbar que se arrastra. Cuántos cuadros caben (uno cada ~`anchoMiniatura`
    /// puntos, entre 5 y 14) y de qué segundo de la toma sale cada uno (el centro de su casilla). Salen de la misma tira de
    /// cuadros chicos del tiempo detenido: nada nuevo se lee del archivo.
    static let anchoMiniatura = 34.0
    static func cuantasMiniaturas(ancho: Double) -> Int {
        guard ancho.isFinite, ancho > 0 else { return 0 }
        return max(5, min(14, Int((ancho / anchoMiniatura).rounded(.down))))
    }
    static func tiemposMiniaturas(cuantas: Int, duracion: Double) -> [Double] {
        let d = max(0, duracion)
        guard cuantas > 0, d > 0 else { return [] }
        return (0 ..< cuantas).map { (Double($0) + 0.5) / Double(cuantas) * d }
    }

    /// Cuánto se apaga el color mientras el tiempo está detenido (1 = igual) y lo que tarda en volver al soltar.
    static let colorDetenido = 0.35
    static let vuelveElTiempo = 0.6

    // MARK: - Escoger el Moment, mágico (Moments v3, T4)

    // Juan, 16-dic-2026: «El momento en que se selecciona el Moment en la línea del tiempo tiene que verse mágico… Tiene que
    // intervenir Alma y los cuatro fantásticos. Se tiene que sentir como que el tiempo se va deteniendo con el dedo del
    // usuario: mientras el usuario mueve tiene el tiempo, y cuando suelta se empieza a reproducir en slow motion el fragmento
    // que seleccionó». Los 4 ya sostienen el tramo (LosCuatroIslaReglas); aquí va lo que siente la mano y lo que hace Alma
    // desde la isla (AlmaEnIslaVista: una sola roca, una sola isla).

    /// El dedo se siente como una perilla: un tic en la mano por cada décima de segundo de la toma que cruza el tramo.
    static let pasoTic = 0.1

    /// Los tics del dedo. `antes` es donde cayó el último tic (al tomar el tramo, donde estaba su principio) y `despues`,
    /// donde está ahora: cada `paso` segundos de la toma que se aleja de ahí es un tic, y el ancla avanza con ellos. Un dedo
    /// que tiembla en el mismo punto no zumba: para otro tic tiene que cruzar otra décima entera, hacia cualquier lado.
    static func ticks(antes: Double, despues: Double, paso: Double = pasoTic) -> (cuantos: Int, ancla: Double) {
        guard paso > 0, antes.isFinite, despues.isFinite else { return (0, antes) }
        let n = Int((abs(despues - antes) / paso + 1e-9).rounded(.down))
        guard n > 0 else { return (0, antes) }
        return (n, antes + (despues > antes ? 1 : -1) * Double(n) * paso)
    }

    /// Lo que hace Alma desde la isla mientras se escoge el Moment: acompaña (reposo), el dedo tiene el tiempo (detenido) o
    /// lo acaba de soltar (soltado).
    enum FaseAlma: Equatable {
        case reposo, detenido, soltado
    }

    /// La línea de Alma en la isla (una sola línea). `ancha` es la isla del iPad, donde cabe la frase entera; la del iPhone
    /// crece poco hacia los lados (Hub Decisión 059) y lleva la corta, para que nunca salga cortada. Que cada una cabe en su
    /// isla lo mide la prueba Pruebas/MomentoEscoger.
    static func lineaAlma(_ f: FaseAlma, ancha: Bool) -> String {
        switch f {
        case .reposo: return ancha ? "Escoge tu Moment" : "Tu Moment"
        case .detenido: return ancha ? "El tiempo se detiene…" : "Se detiene…"
        case .soltado: return "Mira…"
        }
    }

    /// Cuánto se queda «Mira…» tras soltar, antes de volver al reposo (s).
    static let miraDura = 2.4

    /// El brillo de Alma en la isla (de 0 a 1: el nivel de su roca) según lo rápido que el dedo mueve el tramo (`velocidad`,
    /// en segundos de la toma por segundo). Con el dedo quieto ya brilla un poco (tiene el tiempo) y sube con el movimiento;
    /// al soltar, un destello corto; en reposo, su respiración de siempre.
    static let brilloQuieto = 0.25
    static let brilloAlSoltar = 0.7
    static let velocidadTope = 2.5
    /// Sin movimiento del dedo durante este rato (s), el brillo vuelve a su base.
    static let brilloCalma = 0.18
    static func brilloAlma(_ f: FaseAlma, velocidad: Double = 0) -> Double {
        switch f {
        case .reposo: return 0
        case .soltado: return brilloAlSoltar
        case .detenido:
            let v = velocidad.isFinite ? max(0, velocidad) : 0
            return min(1, brilloQuieto + (1 - brilloQuieto) * min(1, v / velocidadTope))
        }
    }

    /// Lo rápido que va el tramo (segundos de la toma por segundo) entre dos avisos del dedo. Dos avisos pegados (menos de un
    /// cuadro de 120) cuentan como un cuadro: un salto no se vuelve una velocidad enorme.
    static func velocidadTramo(antes: Double, despues: Double, segundos: Double) -> Double {
        guard antes.isFinite, despues.isFinite, segundos.isFinite else { return 0 }
        return abs(despues - antes) / max(1.0 / 120, segundos)
    }

    /// Lo que dice el botón para quien no ve (VoiceOver).
    static func etiquetaBoton(_ t: Tipo, grabando: Bool) -> String {
        switch (t, grabando) {
        case (.foto, _): return "Tomar foto"
        case (.video, false): return "Grabar video"
        case (.video, true): return "Parar y guardar el video"
        case (.moments, false): return "Grabar un Moment: mantén presionado, hasta 5 segundos"
        case (.moments, true): return "Grabando el Moment"
        }
    }
}
