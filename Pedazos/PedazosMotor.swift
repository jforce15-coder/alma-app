import Accelerate
import Darwin
import Foundation
import os

/// El motor de Pedazos (las reglas: PedazosReglas). Hace en el equipo lo mismo que haría un modelo grande por pedazos, con
/// un modelo de prueba de números inventados:
///   1. Escribe el modelo de prueba en el disco (en Cachés), del tamaño elegido.
///   2. Sube a la memoria las capas que caben (PedazosReglas.plan).
///   3. Por cada palabra pasa por las 32 capas: las de la memoria se calculan ahí; las demás se leen del disco, pedazo por
///      pedazo, en un solo búfer, sin la caché del sistema (F_NOCACHE: si no, la segunda vuelta saldría de la memoria y la
///      medida mentiría), y se calculan.
/// El cálculo es una suma de productos por número (vDSP): lo mínimo que hace un modelo con cada número. Por eso el informe
/// dice que es el mejor caso.
///   · Nada sale del equipo: sin red. El archivo se borra al terminar, al parar y al abrir la app.
///   · Corre en un hilo aparte: la pantalla nunca espera al disco. Se para con parar(), con «muy caliente» o al cumplir el
///     tiempo, y revisa entre pedazo y pedazo (16 MB): para en milisegundos.
final class PedazosMotor: @unchecked Sendable {
    typealias R = PedazosReglas

    struct Avance {
        enum Fase: Equatable { case preparando(Double), cargando(Double), midiendo }
        let fase: Fase
        /// Segundos desde que empezó a medir (en preparando y cargando, 0).
        let segundo: Double
        let procesados: Int64
        let leidos: Int64
        let memoria: Int64
    }

    struct Resultado {
        let fin: R.Fin
        /// Bytes por segundo que calcula este equipo (para estimar otros tamaños); 0 si no alcanzó a medir.
        let calculoBytesPorSegundo: Double
    }

    private let candado = NSLock()
    private var motivo: R.Fin?
    /// Lo guarda para que el compilador no se salte el cálculo.
    private(set) var suma: Float = 0

    func parar(_ por: R.Fin) {
        candado.lock(); if motivo == nil { motivo = por }; candado.unlock()
    }

    private var parada: R.Fin? {
        candado.lock(); defer { candado.unlock() }; return motivo
    }

    // MARK: - El equipo

    static var carpeta: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0] }
    static var archivo: URL { carpeta.appendingPathComponent("pedazos-modelo-de-prueba.bin") }
    static func borrarArchivo() { try? FileManager.default.removeItem(at: archivo) }

    /// La memoria que la app ocupa (la misma cifra con la que iOS decide cerrarla).
    static func memoriaUsada() -> Int64 {
        var info = task_vm_info_data_t()
        var cuenta = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(cuenta)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &cuenta)
            }
        }
        return r == KERN_SUCCESS ? Int64(info.phys_footprint) : 0
    }

    /// Lo que iOS todavía deja usar a la app (0 en la computadora: PedazosReglas.memoriaLibre lo resuelve).
    static func memoriaDisponible() -> Int64 { Int64(os_proc_available_memory()) }

    /// El disco libre (motivo declarado en PrivacyInfo: E174.1, revisar que hay lugar antes de escribir).
    static func discoLibre() -> Int64 {
        let v = try? carpeta.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return v?.volumeAvailableCapacityForImportantUsage ?? 0
    }

    static func calorAhora() -> R.Calor { R.Calor(estado: ProcessInfo.processInfo.thermalState.rawValue) }

    private static func motivoDisco(_ e: Int32) -> String {
        switch e {
        case ENOSPC: return "se llenó. Elige un tamaño más chico."
        case EACCES, EPERM: return "iOS no dejó escribir el archivo de prueba."
        default: return "falló con el código \(e). Intenta otra vez."
        }
    }

    // MARK: - Medir

    /// Corre la medida completa en el hilo que la llama (nunca el principal). `avance` se llama desde ese hilo.
    func correr(plan p: R.Plan, segundos: Double, avance: (Avance) -> Void) -> Resultado {
        Self.borrarArchivo()
        defer { Self.borrarArchivo() }
        let reloj = ContinuousClock()
        let inicio = reloj.now
        func ahora() -> Double {
            let d = inicio.duration(to: reloj.now).components
            return Double(d.seconds) + Double(d.attoseconds) / 1e18
        }

        let pieza = Int(R.pedazo)
        let numeros = pieza / MemoryLayout<Float>.size
        let bufer = UnsafeMutableRawPointer.allocate(byteCount: pieza, alignment: 16384)
        let vector = UnsafeMutablePointer<Float>.allocate(capacity: numeros)
        defer { bufer.deallocate(); vector.deallocate() }
        // Números inventados entre -1 y 1 (los de un modelo de verdad andan por ahí) y una entrada fija.
        let patron = bufer.bindMemory(to: Float.self, capacity: numeros)
        for i in 0..<numeros {
            patron[i] = Float((i &* 7919) % 2001) / 1000 - 1
            vector[i] = 1 / Float(i % 7 + 1)
        }

        // 1. El modelo de prueba en el disco.
        let fd = open(Self.archivo.path, O_CREAT | O_TRUNC | O_RDWR, 0o600)
        guard fd >= 0 else { return Resultado(fin: .disco(Self.motivoDisco(errno)), calculoBytesPorSegundo: 0) }
        defer { close(fd) }
        _ = fcntl(fd, F_NOCACHE, 1)
        var escrito: Int64 = 0
        var aviso = -1.0
        while escrito < p.tamano {
            if let f = parada { return Resultado(fin: f, calculoBytesPorSegundo: 0) }
            let n = Int(min(Int64(pieza), p.tamano - escrito))
            // Cada pedazo empieza distinto: ningún disco lo puede juntar con otro igual.
            patron[0] = Float(escrito / R.mb)
            let w = pwrite(fd, bufer, n, off_t(escrito))
            guard w == n else { return Resultado(fin: .disco(Self.motivoDisco(w < 0 ? errno : ENOSPC)), calculoBytesPorSegundo: 0) }
            escrito += Int64(n)
            if ahora() - aviso >= 0.25 {
                aviso = ahora()
                avance(Avance(fase: .preparando(Double(escrito) / Double(max(1, p.tamano))), segundo: 0, procesados: 0, leidos: 0,
                              memoria: Self.memoriaUsada()))
            }
        }
        _ = fsync(fd)

        // 2. Lo que cabe, a la memoria.
        let quieta = Int(p.memoriaQuieta)
        let residentes: UnsafeMutableRawPointer? = quieta > 0 ? UnsafeMutableRawPointer.allocate(byteCount: quieta, alignment: 16384) : nil
        defer { residentes?.deallocate() }
        if let res = residentes {
            var cargado = 0
            while cargado < quieta {
                if let f = parada { return Resultado(fin: f, calculoBytesPorSegundo: 0) }
                let n = min(pieza, quieta - cargado)
                guard pread(fd, res + cargado, n, off_t(cargado)) == n else {
                    return Resultado(fin: .disco(Self.motivoDisco(errno)), calculoBytesPorSegundo: 0)
                }
                cargado += n
                if ahora() - aviso >= 0.25 {
                    aviso = ahora()
                    avance(Avance(fase: .cargando(Double(cargado) / Double(quieta)), segundo: 0, procesados: 0, leidos: 0,
                                  memoria: Self.memoriaUsada()))
                }
            }
        }

        // 3. Medir: palabra tras palabra, hasta el tiempo, el calor o parar.
        var procesados: Int64 = 0, leidos: Int64 = 0, calculados: Int64 = 0
        var tCalculo = 0.0
        var parcial: Float = 0
        let t0 = ahora()
        var ultimo = t0
        avance(Avance(fase: .midiendo, segundo: 0, procesados: 0, leidos: 0, memoria: Self.memoriaUsada()))
        var fin: R.Fin = .completa
        medir: while true {
            for capa in 0..<p.capas {
                let base = Int64(capa) * p.capaBytes
                var hecho: Int64 = 0
                while hecho < p.capaBytes {
                    if let f = parada { fin = f; break medir }
                    let n = Int(min(Int64(pieza), p.capaBytes - hecho))
                    let datos: UnsafeRawPointer
                    if capa < p.residentes, let res = residentes {
                        datos = UnsafeRawPointer(res + Int(base + hecho))
                    } else {
                        guard pread(fd, bufer, n, off_t(base + hecho)) == n else { fin = .disco(Self.motivoDisco(errno)); break medir }
                        leidos += Int64(n)
                        datos = UnsafeRawPointer(bufer)
                    }
                    let c0 = ahora()
                    vDSP_dotpr(datos.bindMemory(to: Float.self, capacity: n / 4), 1, vector, 1, &parcial, vDSP_Length(n / 4))
                    tCalculo += ahora() - c0
                    calculados += Int64(n)
                    suma += parcial
                    procesados += Int64(n)
                    hecho += Int64(n)
                    let t = ahora()
                    if t - ultimo >= 1 {
                        ultimo = t
                        avance(Avance(fase: .midiendo, segundo: t - t0, procesados: procesados, leidos: leidos, memoria: Self.memoriaUsada()))
                        if R.debeParar(Self.calorAhora()) { fin = .calor; break medir }
                    }
                    if t - t0 >= segundos { fin = .completa; break medir }
                }
            }
        }
        return Resultado(fin: fin, calculoBytesPorSegundo: tCalculo > 0 ? Double(calculados) / tCalculo : 0)
    }
}
