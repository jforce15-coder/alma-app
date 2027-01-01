import Foundation

/// De quién es un escaneo (Juan, 31-dic-2026): cada cuenta de Alma tiene su carpeta en este aparato, con la huella de su correo en
/// el nombre (nunca el correo), como Tus mundos (MundosGuardados). Sin cuenta, o con otra, lo guardado no se enseña, no se le suma
/// nada y no se borra: salir de la cuenta no borra lo suyo, y al volver a entrar está igual.
/// El 3D de antes de que hubiera dueños no se pierde y siempre pregunta de quién es: se aparta en `deAntes`, y de ahí solo entra a
/// una cuenta si la persona dice que es suyo y lo confirma con Face ID o el código del aparato (EscaneoEresTu). Igual para borrarlo.
/// Se mueve carpeta por carpeta y nunca encima de otra: si se corta a la mitad, la próxima vez sigue.
/// Solo nombres y mudanzas; las carpetas se las da EscaneoVista (EscaneoGuardado). Prueba: Pruebas/EscaneoDueno.
enum EscaneoDuenoReglas {
    static let prefijo = "de-", deAntes = "de-antes", nadie = "de-nadie"
    /// Lo que quedó a medias no es de nadie todavía: se borra, no se muda. Es el final de esos nombres.
    static let aMedias = "-nuevo"
    static let hayUno = "Hay un 3D de antes en este aparato"

    static func huellaSana(_ h: String?) -> Bool { h.map { $0.count == 64 && $0.allSatisfy { "0123456789abcdef".contains($0) } } ?? false }
    /// La carpeta de esa cuenta. Sin cuenta, una que nunca se crea: ahí no hay nada que leer.
    static func carpeta(_ huella: String?) -> String { huella.flatMap { huellaSana($0) ? prefijo + $0 : nil } ?? nadie }

    private static func carpetas(_ u: URL) -> [String] {
        let us = (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        return us.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }.map(\.lastPathComponent).sorted()
    }
    /// Todas las cuentas que han guardado algo aquí, para borrar lo que quedó a medias en cualquiera.
    static func deTodos(_ raiz: URL) -> [URL] { carpetas(raiz).filter { $0.hasPrefix(prefijo) }.map { raiz.appendingPathComponent($0, isDirectory: true) } }
    /// Lo guardado antes de que hubiera dueños.
    static func sueltas(_ raiz: URL) -> [String] { carpetas(raiz).filter { !$0.hasPrefix(prefijo) && !$0.hasSuffix(aMedias) } }

    /// Donde está lo apartado: `deAntes` y, si algo ya tenía ese nombre ahí, `deAntes-2`, `deAntes-3`… Nada se queda suelto ni se pisa.
    private static func apartados(_ raiz: URL) -> [URL] { deTodos(raiz).filter { $0.lastPathComponent == deAntes || $0.lastPathComponent.hasPrefix(deAntes + "-") } }

    /// Lo suelto se aparta, sea cual sea la cuenta abierta. true = algo cambió de lugar.
    @discardableResult static func aparta(_ raiz: URL) -> Bool {
        var hubo = false
        for n in sueltas(raiz) {
            var k = 1, va = raiz.appendingPathComponent(deAntes, isDirectory: true)
            while FileManager.default.fileExists(atPath: va.appendingPathComponent(n, isDirectory: true).path) {
                k += 1
                va = raiz.appendingPathComponent(deAntes + "-" + String(k), isDirectory: true)
            }
            if muda(n, de: raiz, a: va) { hubo = true }
        }
        return hubo
    }
    /// Lo apartado que esta cuenta podría tomar: lo que no choca con algo que ya tiene. Lo demás sigue apartado.
    static func porTomar(_ raiz: URL, huella: String?) -> [String] { quePuede(raiz, huella).map(\.nombre) }
    private static func quePuede(_ raiz: URL, _ huella: String?) -> [(de: URL, nombre: String)] {
        guard huellaSana(huella) else { return [] }
        var tiene = Set(carpetas(raiz.appendingPathComponent(carpeta(huella), isDirectory: true))), r: [(de: URL, nombre: String)] = []
        for u in apartados(raiz) {
            for n in carpetas(u) where !n.hasSuffix(aMedias) && !tiene.contains(n) { tiene.insert(n); r.append((de: u, nombre: n)) }
        }
        return r
    }
    /// La persona dijo que es suyo, y lo confirmó.
    static func toma(_ raiz: URL, huella: String?) -> Bool {
        let a = raiz.appendingPathComponent(carpeta(huella), isDirectory: true)
        var hubo = false
        for x in quePuede(raiz, huella) where muda(x.nombre, de: x.de, a: a) { hubo = true }
        return hubo
    }
    /// Las carpetas que se borran si la persona pide borrar también lo de antes. Vacío = no hay nada apartado.
    static func porBorrar(_ raiz: URL) -> [URL] { apartados(raiz).filter { u in carpetas(u).contains { !$0.hasSuffix(aMedias) } } }

    private static func muda(_ n: String, de: URL, a: URL) -> Bool {
        let f = FileManager.default, va = a.appendingPathComponent(n, isDirectory: true)
        guard (try? f.createDirectory(at: a, withIntermediateDirectories: true)) != nil, !f.fileExists(atPath: va.path) else { return false }
        return (try? f.moveItem(at: de.appendingPathComponent(n, isDirectory: true), to: va)) != nil
    }

    // MARK: Lo que se dice

    static let motivoTomar = "Para guardar en tu cuenta el 3D de antes", motivoBorrar = "Para borrar el 3D de antes"
    static let sinCodigo = "Para esto hace falta Face ID o un código en este aparato. Ponlo en Ajustes y vuelve a intentarlo. No se cambió nada."
    /// Al borrar siempre se dice si hay algo apartado: lo de la cuenta y lo de antes se borran con botones distintos.
    static func alBorrar(hayMio: Bool, hayDeAntes: Bool) -> String {
        let mio = "Se borran tu figura, la anterior y tus escaneos. No se pueden recuperar. Health vuelve al avatar estándar."
        let antes = hayUno + ", apartado y sin dueño. Para borrarlo se pide Face ID o el código, y tampoco se puede recuperar."
        return hayMio ? hayDeAntes ? mio + " " + antes : mio : antes
    }
    static func botonDeAntes(hayMio: Bool) -> String { hayMio ? "Borrar todo, también el de antes" : "Borrar el 3D de antes" }
}
