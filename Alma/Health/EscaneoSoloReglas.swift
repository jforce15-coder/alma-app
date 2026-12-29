import Foundation

/// «Lo hago solo» (Juan, 29-dic-2026: «para mí me es imposible ver si estoy en el cuadro… deberíamos usar la cámara de
/// selfie»): el escaneo con la cámara de enfrente, guiado por voz y en pantalla. El teléfono se queda quieto y la persona
/// gira. Aquí va lo que se decide sin cámara: qué se le dice según lo que se ve, el ritmo de las fotos, cuándo la vuelta
/// está completa y los límites de tiempo (nada espera para siempre). La pantalla: EscaneoSoloVista. Prueba: Pruebas/EscaneoSolo.

/// Lo que la cámara ve de la persona, sin los nombres de Apple: así la regla se prueba sin teléfono. Todo en fracción del
/// cuadro ya derecho: 0 abajo y 1 arriba; 0 a un lado y 1 al otro. nil = esa parte no se ve.
struct EscaneoSoloVisto: Equatable {
    /// Qué tan claro está el cuadro: 0 negro, 1 blanco.
    var luz: Double
    /// La coronilla (en la cara, el borde de arriba de la cara).
    var arriba: Double?
    /// Los tobillos (en la cara, la barbilla).
    var abajo: Double?
    /// El centro de la persona, de lado a lado. nil = no hay nadie.
    var centro: Double?
}

/// Lo que se le dice mientras se acomoda. Uno a la vez.
enum EscaneoSoloAviso: Equatable, CaseIterable { case pocaLuz, sinPersona, alejate, acercate, subelo, bajalo, alCentro, completo }

enum EscaneoSoloReglas {
    // MARK: Lo que se dice

    /// La primera frase: cómo poner el teléfono.
    static func apoya(_ p: EscaneoParte) -> String {
        p == .cuerpo ? "Apoya el teléfono derecho, a la altura del pecho, y aléjate hasta verte completo." : "Sostén el teléfono frente a tu cara, con el brazo casi estirado."
    }
    static func texto(_ a: EscaneoSoloAviso, _ p: EscaneoParte) -> String {
        let cuerpo = p == .cuerpo
        switch a {
        case .pocaLuz: return "Falta luz. Enciende otra lámpara."
        case .sinPersona: return cuerpo ? "No te veo. Ponte frente al teléfono." : "No veo tu cara. Ponla frente al teléfono."
        case .alejate: return cuerpo ? "Aléjate un paso." : "Aleja un poco el teléfono."
        case .acercate: return cuerpo ? "Acércate un paso." : "Acerca un poco el teléfono."
        case .subelo: return "Sube un poco el teléfono."
        case .bajalo: return "Baja un poco el teléfono."
        case .alCentro: return cuerpo ? "Ponte al centro." : "Centra tu cara."
        case .completo: return cuerpo ? "Ya te veo completo." : "Así. Quédate ahí."
        }
    }
    static func fin(_ p: EscaneoParte) -> String { p == .cuerpo ? "Listo, ya puedes acercarte." : "Listo." }
    /// Cuando se rinde de esperar el encuadre: dice qué faltó.
    static func noTeVi(_ p: EscaneoParte, _ a: EscaneoSoloAviso) -> String {
        if a == .pocaLuz { return "Falta luz para escanear. Enciende otra lámpara y prueba otra vez." }
        return p == .cuerpo ? "No logré verte completo, de la cabeza a los pies. Acomoda el teléfono y prueba otra vez." : "No logré ver bien tu cara. Acomoda el teléfono y prueba otra vez."
    }
    static let tePerdi = "Te perdí de vista. Prueba otra vez."
    static let seDetuvo = "La cámara se detuvo antes de terminar. Prueba otra vez."
    static let seInterrumpio = "Se interrumpió el escaneo. Prueba otra vez."
    static let sinCamara = "No se pudo abrir la cámara de enfrente. Prueba otra vez."

    // MARK: El encuadre

    /// Con menos luz que esto el modelo no sale.
    static let luzMinima = 0.13
    /// Aire que debe quedar arriba de la cabeza y abajo de los pies (los tobillos quedan un poco arriba del piso).
    static func margen(_ p: EscaneoParte) -> (arriba: Double, abajo: Double) { p == .cuerpo ? (arriba: 0.03, abajo: 0.06) : (arriba: 0.04, abajo: 0.04) }
    /// Si de un lado se corta y del otro sobra más que esto, se arregla moviendo el teléfono y no alejándose.
    static let holgura = 0.15
    /// Cuánto del alto del cuadro ocupa la persona: muy chica no sirve, muy grande se corta.
    static func medida(_ p: EscaneoParte) -> (min: Double, max: Double) { p == .cuerpo ? (min: 0.45, max: 0.94) : (min: 0.22, max: 0.6) }
    /// Qué tan lejos del centro puede estar, de lado a lado.
    static let desvio = 0.22

    /// La coronilla queda arriba de la nariz: un poco menos de la décima parte de la estatura.
    static func coronilla(nariz: Double, tobillo: Double?) -> Double {
        guard let t = tobillo, t.isFinite, nariz > t else { return nariz + 0.06 }
        return nariz + (nariz - t) * 0.09
    }

    /// Qué decir según lo que se ve. Primero lo que impide todo (luz, nadie), luego lo que se corta, luego el tamaño.
    static func aviso(_ p: EscaneoParte, _ v: EscaneoSoloVisto) -> EscaneoSoloAviso {
        guard v.luz.isFinite, v.luz >= luzMinima else { return .pocaLuz }
        guard let c = v.centro, c.isFinite else { return .sinPersona }
        let arriba = v.arriba.flatMap { $0.isFinite ? $0 : nil }, abajo = v.abajo.flatMap { $0.isFinite ? $0 : nil }
        let m = margen(p)
        let cabezaFuera = arriba.map { $0 > 1 - m.arriba } ?? true
        let piesFuera = abajo.map { $0 < m.abajo } ?? true
        if cabezaFuera && piesFuera { return .alejate }
        if piesFuera { return (arriba ?? 1) < 1 - holgura ? .bajalo : .alejate }
        if cabezaFuera { return (abajo ?? 0) > holgura ? .subelo : .alejate }
        let alto = (arriba ?? 0) - (abajo ?? 0), tam = medida(p)
        if alto > tam.max { return .alejate }
        if alto < tam.min { return .acercate }
        if abs(c - 0.5) > desvio { return .alCentro }
        return .completo
    }

    // MARK: Los tiempos (segundos)

    /// Al abrir se dice cómo poner el teléfono: los avisos esperan a que esa frase termine.
    static let gracia = 5.0
    /// Tiene que verse completo este rato seguido antes de la cuenta atrás.
    static let firme = 1.5
    static func empiezaCuenta(bienHace: Double) -> Bool { bienHace.isFinite && bienHace >= firme }
    /// Antes de contar se dice «Ya te veo completo»: la cuenta espera a que esa frase termine.
    static let antesDeContar = 1.8
    /// La cuenta atrás: 3, 2, 1. nil = ya.
    static let cuenta = 3
    static func cuentaAtras(pasaron: Double) -> Int? {
        guard pasaron.isFinite, pasaron >= 0 else { return cuenta }
        let n = cuenta - Int(pasaron.rounded(.down))
        return n > 0 ? n : nil
    }
    /// La cuenta sigue aunque se mueva un poco; si se va o se apaga la luz, se vuelve a encuadrar.
    static func sigueCuenta(_ a: EscaneoSoloAviso) -> Bool { a != .sinPersona && a != .pocaLuz }

    /// Si se ve a alguien pero no completo (o falta luz) este rato, se rinde, lo dice y deja reintentar. Y con nadie
    /// enfrente, el encuadre tampoco espera para siempre.
    static let sinCompleto = 20.0, topeEncuadre = 90.0
    static func seRindeEncuadre(incompletoHace: Double?, pasaron: Double) -> Bool {
        if let i = incompletoHace, i.isFinite, i >= sinCompleto { return true }
        return !pasaron.isFinite || pasaron >= topeEncuadre
    }
    /// La cámara que no abre, la pantalla de reintentar y la despedida tampoco esperan para siempre.
    static let topeAbrir = 12.0, topePausa = 120.0, despedida = 2.5

    /// La misma frase no se repite enseguida, y una frase nueva no pisa a la anterior antes de que se entienda.
    static let repite = 6.0, entreFrases = 1.8
    static func debeDecir(_ nuevo: String, ultimo: String?, hace: Double) -> Bool {
        guard hace.isFinite else { return true }
        return hace >= (nuevo == ultimo ? repite : entreFrases)
    }

    // MARK: La vuelta

    /// Un tramo de la vuelta: lo que se dice al empezarlo y cuántas fotos dura.
    struct Tramo: Equatable { let texto: String; let fotos: Int }
    /// Cuerpo: una vuelta entera en cuatro cuartos; la voz avisa por dónde debería ir, porque de espaldas no se ve la
    /// pantalla. Cara: al frente, a un lado, al otro, arriba y abajo.
    static func tramos(_ p: EscaneoParte) -> [Tramo] {
        p == .cuerpo
            ? [Tramo(texto: "Gira despacio sobre tu lugar, con los brazos un poco separados.", fotos: 12),
               Tramo(texto: "Ya vas de lado. Sigue despacio.", fotos: 12),
               Tramo(texto: "Ya vas de espaldas. Sigue despacio.", fotos: 12),
               Tramo(texto: "Ya casi. Termina la vuelta.", fotos: 12)]
            : [Tramo(texto: "Mira al frente, sin moverte.", fotos: 4),
               Tramo(texto: "Gira la cabeza despacio a la izquierda.", fotos: 7),
               Tramo(texto: "Ahora despacio a la derecha.", fotos: 10),
               Tramo(texto: "Vuelve al frente y sube la barbilla despacio.", fotos: 6),
               Tramo(texto: "Ahora baja la barbilla despacio.", fotos: 6)]
    }
    static func total(_ p: EscaneoParte) -> Int { tramos(p).reduce(0) { $0 + $1.fotos } }
    /// Cada cuánto sale una foto. Cuerpo: 48 fotos en 48 s de vuelta.
    static func cada(_ p: EscaneoParte) -> Double { p == .cuerpo ? 1.0 : 0.8 }
    /// Entre «gira» y la primera foto: da tiempo a oír la frase y empezar a moverse.
    static let arranque = 2.5
    static func duracion(_ p: EscaneoParte) -> Double { arranque + Double(total(p)) * cada(p) }

    /// ¿Toca tomar la foto que sigue? A ritmo fijo, una a la vez, y nunca más de las que lleva la vuelta.
    static func tocaFoto(_ p: EscaneoParte, fotos: Int, enVuelo: Bool, pasaron: Double) -> Bool {
        guard !enVuelo, fotos >= 0, fotos < total(p), pasaron.isFinite else { return false }
        return pasaron >= arranque + Double(fotos) * cada(p)
    }
    /// En qué tramo va con esas fotos.
    static func tramo(_ p: EscaneoParte, fotos: Int) -> Int {
        let ts = tramos(p)
        var suma = 0
        for (i, t) in ts.enumerated() {
            suma += t.fotos
            if fotos < suma { return i }
        }
        return max(0, ts.count - 1)
    }
    static func completa(_ p: EscaneoParte, fotos: Int) -> Bool { fotos >= total(p) }
    static func avance(_ p: EscaneoParte, fotos: Int) -> Double { min(1, max(0, Double(fotos) / Double(max(1, total(p))))) }

    /// Durante la vuelta: si no se ve a nadie (o no hay luz) este rato seguido, o la vuelta tarda mucho más de lo que
    /// debería (las fotos no están saliendo), se detiene y deja reintentar. De perfil la cara se pierde un momento: más aire.
    static func perdido(_ p: EscaneoParte) -> Double { p == .cuerpo ? 10 : 15 }
    static func topeVuelta(_ p: EscaneoParte) -> Double { duracion(p) * 2 + 10 }
    static func seRindeVuelta(_ p: EscaneoParte, sinVerHace: Double, pasaron: Double) -> Bool {
        guard sinVerHace.isFinite, pasaron.isFinite else { return true }
        return sinVerHace >= perdido(p) || pasaron >= topeVuelta(p)
    }

    /// El nombre de cada foto dentro de su carpeta: en orden, para que el armado las lea seguidas.
    static func foto(_ n: Int, heic: Bool) -> String { "foto-" + String(repeating: "0", count: max(0, 3 - String(n).count)) + String(n) + (heic ? ".heic" : ".jpg") }
}
