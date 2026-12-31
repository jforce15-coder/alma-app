import Foundation
import ImageIO
import PhotosUI
import SwiftUI
import Vision

/// Dónde vive lo de «Mi cuerpo»: el mismo camino del escaneo (EscaneoVista). Solo en este teléfono, cifrado con el bloqueo del
/// iPhone y fuera de la copia de iCloud. Es privado a este archivo a propósito: nadie más de la app puede leer estas cifras.
/// Nada de aquí usa la red, el Hub, la voz ni registros: lo cuida «Probar Mi cuerpo» (testflight.yml).
private enum MiCuerpoGuardado {
    static var carpeta: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MiCuerpo", isDirectory: true) }
    static var archivo: URL { carpeta.appendingPathComponent("medidas.json") }
    static var nuevo: URL { carpeta.appendingPathComponent("medidas-nuevo.json") }

    /// Sin archivo, vacío. Si lo hay y no se puede abrir, falla: así nunca se escribe encima de algo que no se leyó.
    static func lee() throws -> BodySkillsGuardado {
        guard FileManager.default.fileExists(atPath: archivo.path) else { return BodySkillsGuardado() }
        return try JSONDecoder().decode(BodySkillsGuardado.self, from: Data(contentsOf: archivo))
    }
    /// El nuevo reemplaza al anterior solo cuando ya está entero y cifrado.
    static func escribe(_ g: BodySkillsGuardado) throws {
        let f = FileManager.default
        try f.createDirectory(at: carpeta, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var c = carpeta, v = URLResourceValues()
        v.isExcludedFromBackup = true
        try c.setResourceValues(v)
        defer { try? f.removeItem(at: nuevo) }
        try JSONEncoder().encode(g).write(to: nuevo, options: [.completeFileProtection])
        // Se pone y se lee de vuelta: si no queda cifrado, no se guarda. (El simulador no cifra.)
        try f.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: nuevo.path)
#if !targetEnvironment(simulator)
        guard try f.attributesOfItem(atPath: nuevo.path)[.protectionKey] as? FileProtectionType == .complete else { throw CocoaError(.fileWriteNoPermission) }
#endif
        if f.fileExists(atPath: archivo.path) { _ = try f.replaceItemAt(archivo, withItemAt: nuevo) } else { try f.moveItem(at: nuevo, to: archivo) }
    }
    /// Borra la carpeta entera y dice si de verdad ya no está.
    static func borra() -> Bool {
        try? FileManager.default.removeItem(at: carpeta)
        return !FileManager.default.fileExists(atPath: carpeta.path)
    }
}

/// Leer el texto de una captura en el teléfono (Vision, sin red). La imagen vive solo en memoria y se suelta al terminar.
private enum MiCuerpoCaptura {
    static func lee(_ d: Data) -> (captura: BodySkillsCaptura, mini: UIImage?) {
        autoreleasepool {
            // Una captura larga puede medir miles de puntos: con este tope las letras se siguen leyendo y la memoria alcanza.
            guard let f = CGImageSourceCreateWithData(d as CFData, nil), let img = reducida(f, 6000) else { return (BodySkillsCaptura(), nil) }
            let p = VNRecognizeTextRequest()
            p.recognitionLevel = .accurate
            p.recognitionLanguages = ["es-ES", "en-US"]
            p.usesLanguageCorrection = false
            try? VNImageRequestHandler(cgImage: img, options: [:]).perform([p])
            let w = Double(img.width), h = Double(img.height)
            let renglones = (p.results ?? []).compactMap { o -> BodySkillsRenglon? in
                guard let t = o.topCandidates(1).first else { return nil }
                let b = o.boundingBox
                return BodySkillsRenglon(t.string, x: Double(b.minX) * w, y: (1 - Double(b.maxY)) * h, ancho: Double(b.width) * w, alto: Double(b.height) * h, confianza: Double(t.confidence))
            }
            return (BodySkillsCapturaReglas.leer(renglones), reducida(f, 1200).map { UIImage(cgImage: $0) })
        }
    }
    private static func reducida(_ f: CGImageSource, _ lado: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(f, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                   kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: lado] as CFDictionary)
    }
}

/// Lo que muestra «Mi cuerpo»: lo guardado en el teléfono y lo que Apple Salud dice ahora (que no se copia: se lee cada vez).
@MainActor final class MiCuerpoModelo: ObservableObject {
    enum DeSalud { case leyendo, noHay, sinPermiso, lista(SaludCuerpo.Datos) }
    /// Lo leído de las capturas, a la espera de que la persona lo revise. Sin su «Guardar» no se guarda nada.
    struct Revision: Identifiable { let id = UUID(); let borrador: BodySkillsBorrador; let nota: String?; let minis: [UIImage] }

    @Published private(set) var guardado = BodySkillsGuardado()
    /// Lo guardado no se pudo abrir: se dice y no se escribe encima.
    @Published private(set) var roto = false
    @Published private(set) var salud = DeSalud.leyendo
    @Published private(set) var leyendo = false
    @Published var aviso: String?
    @Published var revision: Revision?

    private let fuente = SaludCuerpo()
    private var tarea: Task<Void, Never>?
    /// Cada lectura de Apple Salud lleva su número: una que llega tarde no pisa a la nueva (ni devuelve un peso que se apagó).
    private var vuelta = 0

    /// Al abrir la pantalla y cada vez que Alma vuelve al frente.
    func refresca() {
        do { guardado = try MiCuerpoGuardado.lee(); roto = false } catch { guardado = BodySkillsGuardado(usaPeso: false); roto = true }
        // Solo en la rama de capturas: medidas de ejemplo, de nadie.
        if ProcessInfo.processInfo.environment["CAPTURA_CON"] == "1" { let h = BodySkillsReglas.dia(Date().addingTimeInterval(-9 * 86400)); guardado = BodySkillsGuardado(usaPeso: false); guardado.mediciones = [BodySkillsMedicion(dia: h, componentes: [.fuerza: 31, .flexibilidad: 44, .cardio: 38, .edad: 40])] }
        leeSalud()
    }
    private func leeSalud() { vuelta += 1; let v = vuelta; fuente.leer(usaPeso: guardado.usaPeso) { [weak self] r in self?.llega(r, v) } }
    /// Se lee después de que la persona contestó: la hoja del permiso saca a Alma del frente y al volver ya se leyó una vez, sin él.
    func conecta() { fuente.pedir(usaPeso: guardado.usaPeso) { [weak self] in self?.leeSalud() } }
    private func llega(_ r: SaludCuerpo.Respuesta, _ v: Int) {
        guard v == vuelta else { return }
        switch r {
        case .noHay: salud = .noHay
        case .sinPermiso: salud = .sinPermiso
        case .datos(let d): salud = .lista(d)
        }
    }

    /// Escribe y solo entonces cambia lo que se ve: «guardado» sale de lo que quedó en el archivo.
    @discardableResult private func escribe(_ g: BodySkillsGuardado) -> Bool {
        guard !roto else { aviso = BodySkillsReglas.noSeAbre; return false }
        do { try MiCuerpoGuardado.escribe(g) } catch { aviso = BodySkillsReglas.noSeGuardo; return false }
        guardado = g; aviso = nil
        return true
    }

    func usaPeso(_ si: Bool) {
        var g = guardado; g.usaPeso = si
        guard escribe(g) else { return }
        guard case .lista(var d) = salud else { leeSalud(); return }
        // Al apagarlo, el peso y lo que deja sacarlo (la masa magra) se sueltan ya. Al prenderlo con Salud conectada, iOS
        // pregunta solo por lo que nunca preguntó.
        if si { conecta() } else { d.lecturas = BodySkillsReglas.sinPeso(d.lecturas); salud = .lista(d); leeSalud() }
    }

    /// nil si quedó guardado; si no, qué pasó.
    func guarda(_ b: BodySkillsBorrador, fecha: Date) -> String? {
        guard let m = BodySkillsReglas.medicion(b, dia: BodySkillsReglas.dia(fecha)) else { return "Escribe al menos una cifra." }
        guard let l = BodySkillsReglas.guardar(m, en: guardado.mediciones) else { return "Ya hay \(BodySkillsReglas.tope) fechas guardadas. Borra alguna y prueba otra vez." }
        var g = guardado; g.mediciones = l
        guard escribe(g) else { return aviso }
        return nil
    }
    func borra(dia: String) { var g = guardado; g.mediciones.removeAll { $0.dia == dia }; escribe(g) }
    /// Borra todas las medidas guardadas. Lo que la persona eligió sobre su peso se respeta. Apple Salud no cambia.
    func borraTodo() {
        let sinPeso = !guardado.usaPeso   // si no se pudo abrir, tampoco se sabe: el peso se queda apagado
        guard MiCuerpoGuardado.borra() else { aviso = BodySkillsReglas.noSeBorro; return }
        roto = false; guardado = BodySkillsGuardado(); aviso = nil
        if sinPeso { escribe(BodySkillsGuardado(usaPeso: false)) }
        leeSalud()
    }

    // MARK: Traer capturas

    func trae(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty, !leyendo else { return }
        guard !roto else { aviso = BodySkillsReglas.noSeAbre; return }
        leyendo = true; aviso = nil
        tarea = Task { [weak self] in
            var leidas: [BodySkillsCaptura] = [], minis: [UIImage] = []
            for i in items.prefix(BodySkillsCapturaReglas.maximas) {
                if Task.isCancelled { return }
                guard let d = try? await i.loadTransferable(type: Data.self) else { leidas.append(BodySkillsCaptura()); continue }
                let r = await Task.detached(priority: .userInitiated) { MiCuerpoCaptura.lee(d) }.value
                leidas.append(r.captura)
                if r.captura.entendida, let m = r.mini { minis.append(m) }
            }
            if Task.isCancelled { return }
            self?.termina(leidas, minis)
        }
    }
    private func termina(_ l: [BodySkillsCaptura], _ minis: [UIImage]) {
        leyendo = false
        let c = BodySkillsCapturaReglas.juntar(l)
        if let m = BodySkillsCapturaReglas.motivo(c, capturas: l.count) { aviso = m; return }
        revision = Revision(borrador: BodySkillsCapturaReglas.borrador(c), nota: BodySkillsCapturaReglas.nota(sinEntender: l.filter { !$0.entendida }.count, choques: c.choques.count), minis: minis)
    }
    /// Al cerrar la pantalla: se corta la lectura a medias y se sueltan las imágenes.
    func sale() { tarea?.cancel(); tarea = nil; leyendo = false; revision = nil }
}
