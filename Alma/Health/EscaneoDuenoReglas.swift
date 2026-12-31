import Foundation

/// De quién es un escaneo (Juan, 31-dic-2026): cada cuenta de Alma tiene su carpeta en este aparato, con la huella de su correo en
/// el nombre (nunca el correo), como Tus mundos (MundosGuardados). Sin cuenta, o con otra, lo guardado no se enseña, no se le suma
/// nada y no se borra: salir de la cuenta no borra lo suyo, y al volver a entrar está igual.
/// Lo que se guardó cuando todavía no había dueño no se pierde. La primera vez que Alma abre con esta versión:
///  · con una cuenta abierta, pasa a esa cuenta;
///  · sin cuenta, se aparta en `deAntes`. Desde ahí solo entra a una cuenta si la persona dice que es suyo.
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

    /// La mudanza de la primera vez. true = algo cambió de lugar.
    @discardableResult static func reparte(_ raiz: URL, huella: String?) -> Bool {
        let s = sueltas(raiz)
        guard !s.isEmpty else { return false }
        return muda(s, de: raiz, a: raiz.appendingPathComponent(huellaSana(huella) ? carpeta(huella) : deAntes, isDirectory: true))
    }
    /// Lo apartado que esta cuenta podría tomar: lo que no choca con algo que ya tiene.
    static func porTomar(_ raiz: URL, huella: String?) -> [String] {
        guard huellaSana(huella) else { return [] }
        let suyas = Set(carpetas(raiz.appendingPathComponent(carpeta(huella), isDirectory: true)))
        return carpetas(raiz.appendingPathComponent(deAntes, isDirectory: true)).filter { !suyas.contains($0) && !$0.hasSuffix(aMedias) }
    }
    /// La persona dijo que es suyo.
    static func toma(_ raiz: URL, huella: String?) -> Bool {
        let s = porTomar(raiz, huella: huella)
        guard !s.isEmpty else { return false }
        return muda(s, de: raiz.appendingPathComponent(deAntes, isDirectory: true), a: raiz.appendingPathComponent(carpeta(huella), isDirectory: true))
    }
    private static func muda(_ nombres: [String], de: URL, a: URL) -> Bool {
        let f = FileManager.default
        guard (try? f.createDirectory(at: a, withIntermediateDirectories: true)) != nil else { return false }
        var hubo = false
        for n in nombres {
            let va = a.appendingPathComponent(n, isDirectory: true)
            guard !f.fileExists(atPath: va.path) else { continue }
            if (try? f.moveItem(at: de.appendingPathComponent(n, isDirectory: true), to: va)) != nil { hubo = true }
        }
        return hubo
    }
}
