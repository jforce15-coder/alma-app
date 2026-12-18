import Foundation

/// EL ARRANQUE DE LA APP (Juan, 17-dic-2026: «Antes de que cargue todo, aparecen los ojitos de Alma en una pantalla negra.
/// Luego esa pantalla negra se transforma en un círculo que se esconde en la pantalla de inicio o se desvanece. El problema
/// es que ese círculo no está alineado: debería estar alineado con la posición de Alma en la pantalla de inicio, para que
/// al momento de esa animación esté conectado… Esa animación completa del inicio antes estaba muy bien, aparecía
/// desvanecido»). Hub, Decisión 103 (docs/decisiones/103-arranque-aterriza-en-la-roca.md).
///
/// Lo que pasaba: desde la Transición de página (#309) el Portal tapa también la carga del inicio, con un círculo negro (el
/// cielo de noche) y las dos Λ al centro (otra cara), y al terminar se encogía hacia un punto fijo (abajo al centro, a
/// 150 pt del borde), lejos de la roca del inicio (arriba del centro).
///
/// Ahora el círculo NACE Y TERMINA EN LA ROCA DEL INICIO: su centro y su diámetro son los que la página dice de su roca
/// (alma/inicio.html manda { accion: "arranque", que: "listo", roca: { x, y, d } } en el cuadro en que empieza su fundido;
/// Puente.swift), guardados por tamaño de pantalla para la próxima vez. Mientras carga, encima va la roca oficial (RocaAlma),
/// lisa como empieza la del inicio. Al abrirse la página, el círculo se encoge hasta ser la roca y se desvanece (aterriza)
/// en lo que dura el fundido de la página, y la roca del portal se cruza con la de la página en el mismo lugar.
/// Lógica pura (sin UIKit): la prueba es Pruebas/Arranque/main.swift (testflight.yml, «Probar el arranque»).
enum ArranqueReglas {
    /// El color con que se tapa la carga del inicio.
    enum Fundido: String, CaseIterable { case cielo, negro, blanco }

    /// El fundido de fábrica: el cielo del inicio según la hora (ni negro ni blanco). Juan elige mirando el banco «Arranque
    /// de Alma» (A · cielo, B · negro, C · blanco): cambiar de opción es cambiar solo esta línea.
    static let fundido: Fundido = .cielo

    /// Los tiempos son los de ROCA.arranque (ds/tokens/roca.json del Hub, Decisión 105; los compara «Probar el arranque»).
    /// El círculo vuelve a la roca y se desvanece (s, aterriza_ms): lo mismo que dura el fundido con que aparece el inicio,
    /// para que la roca del portal y la de la página se crucen al mismo paso.
    static let aterriza = 0.5
    /// Con «Reducir movimiento», solo el fundido corto de la página (quieto_ms), sin encogerse.
    static let aterrizaQuieto = 0.25
    /// (cruce_ms) Ya sin círculo, la roca del portal se funde con la de la página, que ya está quieta debajo en el mismo lugar (s). Hasta
    /// entonces la del portal queda entera: si las dos se fundieran mientras el círculo todavía la cubre, la roca se vería
    /// teñida del color del fundido a mitad de camino.
    static let cruce = 0.25
    /// Si la página no avisa (su tope es de 2,5 s), se destapa igual, hacia la roca guardada (s después de cargar).
    static let espera = 3.0
    /// Dónde se guarda la roca del inicio que dijo la página («ancho x alto=x,y,d», lo último al final).
    static let claveGuardada = "arranque_roca"
    /// Cuántos tamaños de pantalla se recuerdan (de pie, acostado, el iPad en ventana…).
    static let tope = 12

    /// La roca en la pantalla: su centro (pt) y el diámetro de su piedra (sin el halo). d = 0: solo un punto (sin roca).
    struct Roca: Equatable {
        var x: Double
        var y: Double
        var d: Double
    }

    /// Lo que mandó la página ({ x, y, d } en px de la página, que son puntos): nil si falta algo o no es un número de verdad.
    static func roca(_ crudo: Any?) -> Roca? {
        guard let o = crudo as? [String: Any], let x = numero(o["x"]), let y = numero(o["y"]), let d = numero(o["d"]),
              x >= 0, y >= 0, d >= 20, d <= 2000 else { return nil }
        return Roca(x: x, y: y, d: d)
    }

    /// Un número de verdad y finito (los de la página llegan como NSNumber); un texto no vale.
    static func numero(_ v: Any?) -> Double? {
        guard let v, !(v is String), let n = (v as? NSNumber)?.doubleValue, n.isFinite else { return nil }
        return n
    }

    // MARK: - La roca guardada (la misma fuente: lo que dijo la página)

    static func clave(ancho: Double, alto: Double) -> String { "\(Int(ancho.rounded()))x\(Int(alto.rounded()))" }

    static func guardar(_ lista: [String], ancho: Double, alto: Double, roca r: Roca) -> [String] {
        let k = clave(ancho: ancho, alto: alto)
        var l = lista.filter { !$0.hasPrefix(k + "=") }
        l.append(k + "=" + [r.x, r.y, r.d].map { String(format: "%.1f", $0) }.joined(separator: ","))
        if l.count > tope { l.removeFirst(l.count - tope) }
        return l
    }

    static func buscar(_ lista: [String], ancho: Double, alto: Double) -> Roca? {
        let k = clave(ancho: ancho, alto: alto)
        guard let e = lista.last(where: { $0.hasPrefix(k + "=") }) else { return nil }
        let n = e.dropFirst(k.count + 1).split(separator: ",").compactMap { Double($0) }
        guard n.count == 3, n.allSatisfy({ $0.isFinite }), n[2] > 0 else { return nil }
        return Roca(x: n[0], y: n[1], d: n[2])
    }

    // MARK: - El círculo

    /// El lado del círculo que tapa toda la pantalla saliendo de la roca: el doble de la distancia a la esquina más lejana
    /// (y un poco más, para que el borde nunca se asome).
    static func lado(ancho: Double, alto: Double, desde r: Roca) -> Double {
        let dx = max(r.x, ancho - r.x), dy = max(r.y, alto - r.y)
        return 2 * (dx * dx + dy * dy).squareRoot() + 4
    }

    /// La escala del círculo: tapando, 1; al nacer y al aterrizar, la de la roca (su diámetro exacto; sin roca, un punto).
    static func escala(cubierto: Bool, lado: Double, roca r: Roca) -> Double {
        cubierto ? 1 : max(0.001, r.d / max(lado, 1))
    }

    /// El círculo como queda en la pantalla (centro y diámetro): con Reducir movimiento no se encoge, solo se desvanece.
    static func circulo(cubierto: Bool, roca r: Roca, ancho: Double, alto: Double, quieto: Bool) -> Roca {
        let l = lado(ancho: ancho, alto: alto, desde: r)
        return Roca(x: r.x, y: r.y, d: l * (quieto ? 1 : escala(cubierto: cubierto, lado: l, roca: r)))
    }

    /// ¿El círculo y la roca del inicio son la misma? (mismo centro y mismo diámetro, medio punto de tolerancia)
    static func coincide(_ a: Roca, _ b: Roca, tolerancia: Double = 0.5) -> Bool {
        abs(a.x - b.x) <= tolerancia && abs(a.y - b.y) <= tolerancia && abs(a.d - b.d) <= tolerancia
    }

    // MARK: - El color

    /// El color con que se tapa (0xRRGGBB): el cielo de la hora que dijo la página (giro_cielo, «#RRGGBB»); si todavía no lo
    /// dijo, el tono del inicio (negro de noche, blanco de día). Negro y blanco, tal cual.
    static func color(_ f: Fundido, cielo: String?, oscuro: Bool) -> UInt32 {
        switch f {
        case .negro: return 0x000000
        case .blanco: return 0xFFFFFF
        case .cielo:
            if let c = cielo?.trimmingCharacters(in: .whitespaces), c.count == 7, c.hasPrefix("#"), let v = UInt32(c.dropFirst(), radix: 16) { return v }
            return oscuro ? 0x000000 : 0xFFFFFF
        }
    }
}
