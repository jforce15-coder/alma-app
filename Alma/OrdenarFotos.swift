import CoreLocation
import Foundation
import Photos
import UIKit
import Vision

/// Ordenar el teléfono · Fotos (OrdenarVista.swift; Juan, 14-dic-2026). Todo pasa en el teléfono: PhotoKit lee cada foto
/// (fecha, tamaño, si es captura, ráfaga, selfie, Live) y Vision mira una miniatura para saber de qué es. Nada sale del
/// teléfono: ni fotos, ni etiquetas, ni números. La lógica (tipo, año, qué sobra, espacio) es OrdenarReglas.swift.
///   0) Ordenar (C · Río, Juan 14-dic-2026): un solo botón que hace 1 y 2 de una vez, con una sola barra (avance), Pausar
///      y la Actividad en vivo de limpieza en la isla (IslaActividades.ordenar) mientras trabaja.
///   1) Analizar: no cambia nada. Cuenta y pesa por tipo y por año, y arma lo sugerido para eliminar.
///   2) Ordenar: las carpetas de álbumes de la Forma de ordenar de este usuario (OrdenarReglas.Forma, guardada en este iPhone;
///      de fábrica, desde el 16-dic-2026, Por categorías: «Alma · Categorías» › un álbum por categoría, sin años) y el álbum
///      «Alma · Para revisar · eliminar». Agregar a un álbum no
///      ocupa espacio ni mueve el original.
///   Rápido (Juan, 15-dic-2026: «que la lectura de fotos y la organización sea muy rápido»): leer no le pregunta el peso a
///   cada foto (PHAssetResource, una consulta lenta por foto): usa el peso ya guardado o uno por cálculo, y pesa de verdad,
///   varias a la vez, solo lo que se puede sugerir (OrdenarReglas.porPesar); el resto se pesa después, sin que nadie espere.
///   Vision mira varias a la vez (OrdenarReglas.tareasMirar), de la más nueva a la más vieja, y guarda lo visto cada
///   2 000 fotos; con una forma sin tipo (Por año, Por año y mes) solo mira lo que podría sugerir (OrdenarReglas.porMirar).
///   Limpieza segura (Juan, 15-dic-2026): en la misma pasada cuenta las caras y, desde iOS 18, la nota de estética, y lo
///   guarda en el índice de fotos (Application Support, fuera del respaldo de iCloud). Así OrdenarReglas.protegida sabe qué
///   nunca se sugiere: personas, paisajes, arte, fotos bonitas, favoritas. Solo se sugieren capturas y descargas viejas,
///   repetidas y ráfagas que sobran, y nada sin mirar.
///   3) Mover a eliminados: SOLO con el toque de Juan en la confirmación de la pantalla, y además iOS pide la suya
///      (PHAssetChangeRequest.deleteAssets). Va a «Eliminado» 30 días. Es el único lugar de la app que borra fotos (hay un
///      check en testflight.yml, «Probar Ordenar el teléfono»).
@MainActor
final class OrdenarFotos: ObservableObject {
    static let shared = OrdenarFotos()
    typealias R = OrdenarReglas

    enum Paso: Equatable {
        case inicio, sinPermiso
        case leyendo(Int, Int)      // hechas, total
        case mirando(Int, Int)      // Vision: hechas, total
        case listo
        case ordenando(Int, Int)
        case ordenado
        case fallo(String)

        var trabajando: Bool {
            switch self {
            case .leyendo, .mirando, .ordenando: return true
            default: return false
            }
        }
    }

    @Published private(set) var paso: Paso = .inicio { didSet { marcarAvance() } }
    /// Acceso limitado: Alma solo ve las fotos que Juan eligió.
    @Published private(set) var limitado = false
    @Published private(set) var resumen = R.Resumen()
    @Published private(set) var sugerencias: [R.Sugerencia] = []
    /// Las que Juan quitó del plan para guardarlas.
    @Published var guardar: Set<String> = [] { didSet { regrupar() } }
    /// Liberar espacio (Juan, 18-dic-2026): lo que sobra en grupos (Clase › carpeta › subcarpeta › año) para confirmar uno a
    /// la vez (LiberarEspacioReglas). Se rearma cuando cambian las fotos, lo sugerido, lo guardado o el sistema elegido.
    @Published private(set) var grupos: [LiberarEspacioReglas.Grupo] = []
    @Published private(set) var aviso: String?
    /// Ordenar de una vez (C · Río): la barra de las tres fases (0…1, solo sube), cuántas fotos son, si está en pausa y lo
    /// que se movió a Eliminado (la pantalla pasa al recordatorio de vaciarlo).
    @Published private(set) var avance = 0.0
    @Published private(set) var totalFotos = 0
    @Published private(set) var pausado = false
    @Published private(set) var eliminadas = 0
    @Published private(set) var bytesEliminados: Int64 = 0
    /// Sube cada vez que cambian las fotos o lo sugerido (el río vuelve a repartir).
    @Published private(set) var version = 0
    /// La Forma de ordenar de este usuario (Juan, 15-dic-2026). Vive en este iPhone (UserDefaults) y sobrevive a cerrar la
    /// app; cada orden la usa: con el botón, desde la Carpeta, un aviso o de noche.
    @Published private(set) var forma: R.Forma = OrdenarFotos.formaAlAbrir()
    /// El usuario ya dijo «Crear álbumes» (Juan, 18-dic-2026): desde entonces cada orden (el botón, un aviso o de noche) los
    /// pone al día sin volver a preguntar. «Quitar los álbumes de Alma» lo apaga.
    @Published private(set) var hayAlbumes = UserDefaults.standard.bool(forKey: R.claveAlbumesSi)
    /// Con qué forma quedaron armados los álbumes la última vez (si eligió otra y dijo «Después», todavía es la de antes).
    @Published private(set) var formaArmada: R.Forma?
    private(set) var fotos: [R.Foto] = []
    private var conMirar = false
    private var conIsla = false
    private var islaAntes: Double?
    private var islaUltima: Date?
    typealias Rio = OrdenarRioReglas
    private var tarea: Task<Void, Never>?
    /// Task.detached no hereda la cancelación: el trabajo largo mira esta bandera.
    private var parar = BanderaParar()

    var liberable: Int64 { R.bytes(sugerencias, sin: guardar) }

    /// Una sola vez: la forma vieja pasa a Por categorías (OrdenarReglas.formaAlAbrir); se guarda en este iPhone.
    nonisolated static func formaAlAbrir() -> R.Forma {
        let d = UserDefaults.standard
        let f = R.formaAlAbrir(d.string(forKey: R.claveForma), yaPaso: d.bool(forKey: R.clavePasoCategorias))
        d.set(f.rawValue, forKey: R.claveForma)
        d.set(true, forKey: R.clavePasoCategorias)
        return f
    }

    /// «No lo quiero así, lo quiero de esta otra forma»: la guarda para siempre en este iPhone. true si hay que preguntar
    /// «¿Lo ordeno así ahora?» (cambió y no está ordenando). Con «Después» queda guardada para la próxima vez.
    @discardableResult func cambiarForma(_ f: R.Forma) -> Bool {
        let antes = forma
        guard f != antes else { return false }
        forma = f
        UserDefaults.standard.set(f.rawValue, forKey: R.claveForma)
        regrupar()
        return R.preguntar(antes: antes, ahora: f, trabajando: paso.trabajando)
    }
    var aEliminar: [String] { sugerencias.map { $0.id }.filter { !guardar.contains($0) } }
    var analizado: Bool { !fotos.isEmpty }

    // MARK: - Analizar (no cambia nada)

    func analizar() {
        tarea?.cancel(); parar.on = true
        parar = BanderaParar()
        aviso = nil
        tarea = Task { await self.correrAnalisis() }
    }

    func cancelar() {
        tarea?.cancel(); tarea = nil; parar.on = true
        pausado = false
        paso = fotos.isEmpty ? .inicio : .listo
        terminaIsla()
    }

    // MARK: - Ordenar de una vez (C · Río): analizar y armar los álbumes con un solo botón

    /// `isla: false` (de noche, OrdenarRitmo): iOS no deja empezar la Actividad en vivo en segundo plano.
    /// `crear`: armar también los álbumes en Fotos. Sin decirlo, solo si el usuario ya dijo «Crear álbumes» una vez
    /// (hayAlbumes); si no, Alma analiza y agrupa, y la pantalla pregunta antes de crear (Juan, 18-dic-2026).
    func ordenarTodo(isla: Bool = true, crear: Bool? = nil) {
        let armar = crear ?? hayAlbumes
        guard !paso.trabajando else { return }
        tarea?.cancel(); parar.on = true
        parar = BanderaParar()
        aviso = nil
        eliminadas = 0; bytesEliminados = 0
        avance = 0; totalFotos = 0; conMirar = false; pausado = false
        conIsla = isla; islaAntes = nil; islaUltima = nil
        tarea = Task {
            await self.correrAnalisis()
            guard !Task.isCancelled else { return }
            if armar && self.paso == .listo && self.analizado { await self.correrOrdenar() }
            guard !Task.isCancelled else { return }
            self.terminaIsla()
        }
    }

    /// De noche (OrdenarRitmo, Carpeta de archivos · Ritmo): lo mismo que el botón Ordenar, sin la isla y sin pedir permiso
    /// (OrdenarRitmo solo la llama con el permiso ya dado). Nunca borra: solo analiza y arma los álbumes. true si terminó.
    func ordenarSola() async -> Bool {
        let armar = hayAlbumes
        ordenarTodo(isla: false)
        await tarea?.value
        return paso == (armar ? .ordenado : .listo)
    }

    /// Pausar: el trabajo largo espera (BanderaParar.esperar) hasta Seguir. La isla dice «En pausa».
    func pausar() {
        guard paso.trabajando, !pausado else { return }
        parar.pausa = true; pausado = true
        contarIsla(forzar: true)
    }

    func seguir() {
        guard pausado else { return }
        parar.pausa = false; pausado = false
        contarIsla(forzar: true)
    }

    /// La barra de las tres fases (OrdenarRioReglas.avance): solo sube.
    private func marcarAvance() {
        let a: Double
        switch paso {
        case .leyendo(let h, let t):
            if t > 0 { totalFotos = t }
            a = Rio.avance(.leyendo, hechos: h, total: t, conMirar: conMirar)
        case .mirando(let h, let t):
            conMirar = true
            a = Rio.avance(.mirando, hechos: h, total: t, conMirar: true)
        case .ordenando(let h, let t):
            a = Rio.avance(.armando, hechos: h, total: t, conMirar: conMirar)
        case .ordenado:
            a = 1
        default:
            return
        }
        if a > avance { avance = a }
        contarIsla()
    }

    /// La Actividad en vivo de limpieza (Los 4 · n de m y la barra), sin pasarse de lo que iOS deja (islaToca).
    private func contarIsla(forzar: Bool = false) {
        guard conIsla, paso.trabajando, totalFotos > 0 else { return }
        let ahora = Date()
        guard forzar || Rio.islaToca(antes: islaAntes, ahora: avance, ultima: islaUltima, reloj: ahora) else { return }
        islaAntes = avance; islaUltima = ahora
        IslaActividades.shared.ordenar(hechos: Rio.hechos(avance: avance, total: totalFotos), total: totalFotos, pausado: pausado)
    }

    /// Al terminar (o al parar), la isla se quita.
    private func terminaIsla() {
        guard conIsla else { return }
        conIsla = false
        IslaActividades.shared.ordenarTermina()
    }

    private func correrAnalisis() async {
        let st = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard st == .authorized || st == .limited else { paso = .sinPermiso; return }
        limitado = st == .limited
        paso = .leyendo(0, 0)
        let b = parar, hoy = Date(), almaExtra = Array(CategoriasGuardadas.shared.estado.albumes.values)
        // 1) Leer: fecha, forma, captura, ráfaga y selfie de cada foto, sin preguntarle el peso a cada una.
        var leidas = await Task.detached(priority: .userInitiated) {
            OrdenarFotos.leer(parar: b, almaExtra: almaExtra) { h, t in Task { @MainActor in OrdenarFotos.shared.avanza(.leyendo(h, t)) } }
        }.value
        guard !Task.isCancelled else { return }
        // 2) El peso de verdad solo de lo que se puede sugerir (repetidas, capturas viejas, ráfagas), varias a la vez.
        let porPesar = Array(R.porPesar(leidas, hoy: hoy))
        if !porPesar.isEmpty {
            let pesos = await Task.detached(priority: .userInitiated) { OrdenarFotos.pesar(porPesar, parar: b) }.value
            guard !Task.isCancelled else { return }
            OrdenarFotos.aplicar(pesos, a: &leidas)
        }
        fotos = leidas
        if !leidas.isEmpty { totalFotos = leidas.count }
        guardar = guardar.intersection(Set(leidas.map { $0.id }))
        recalcular()
        // 3) Vision: lo que podría sugerirse y aún no se miró (para protegerlo: caras, paisaje, arte, nota) y, si la forma
        //    va por tipo, las que no tienen tipo de antes; de la más nueva a la más vieja. Lo visto se guarda por partes en el
        //    índice de fotos: si se para o se cierra la app, no se pierde.
        let porMirar = R.porMirar(leidas, forma: forma, hoy: hoy)
        if !porMirar.isEmpty {
            paso = .mirando(0, porMirar.count)
            let vistos = await Task.detached(priority: .userInitiated) {
                OrdenarFotos.mirar(porMirar, parar: b) { h, t in Task { @MainActor in OrdenarFotos.shared.avanza(.mirando(h, t)) } }
            }.value
            for i in fotos.indices { if let v = vistos[fotos[i].id] { R.aplicar(v, a: &fotos[i]) } }
            guard !Task.isCancelled else { return }
            recalcular()
        }
        // Por categorías (Juan, 16 y 18-dic-2026): lo nuevo entra a su categoría al analizar, así las tarjetas y las carpetas
        // se ven antes de crear nada en Fotos; los álbumes salen después, con el sí del usuario (crearAlbumes).
        if forma == .categorias { let fs = fotos; CategoriasGuardadas.shared.meter(fs, todas: !limitado) }
        paso = .listo
    }

    private func avanza(_ p: Paso) { if paso.trabajando && !Task.isCancelled { paso = p } }

    private func recalcular() {
        resumen = R.resumen(fotos)
        sugerencias = R.sugerencias(fotos, hoy: Date())
        regrupar()
        version += 1
    }

    /// Los grupos de Liberar espacio con las carpetas del sistema que eligió el usuario (sus categorías y subcategorías, o su tipo).
    func regrupar() {
        let fm = forma
        let cats = fm == .categorias ? OrdenarFotos.categoriaDe(CategoriasGuardadas.shared.estado) : [:]
        grupos = LiberarEspacioReglas.grupos(sugerencias, fotos: fotos, sin: guardar) {
            LiberarEspacioReglas.carpetas($0, forma: fm, categoriaDe: cats)
        }
    }

    /// Foto → [categoría, subcategoría] (nombres), de lo que el usuario dejó en Categorías. Una foto en varias: la primera por nombre.
    static func categoriaDe(_ e: CategoriasReglas.Estado) -> [String: [String]] {
        var porId: [String: CategoriasReglas.Categoria] = [:]
        for c in e.categorias { porId[c.id] = c }
        func ruta(_ id: String) -> [String] {
            guard let c = porId[id] else { return [] }
            if let p = c.padre, let pc = porId[p] { return [pc.nombre, c.nombre] }
            return [c.nombre]
        }
        var r: [String: [String]] = [:]
        for p in e.piezas.values where p.clase != .archivo {
            let rs = p.en.map(ruta).filter { !$0.isEmpty }.sorted { $0.joined() < $1.joined() }
            if let primera = rs.first { r[p.id] = primera }
        }
        return r
    }

    func sugerencia(_ id: String) -> R.Sugerencia? { sugerencias.first { $0.id == id } }

    func alternar(_ id: String) {
        if guardar.contains(id) { guardar.remove(id) } else { guardar.insert(id) }
    }

    // MARK: - Ordenar en álbumes (no borra nada)

    func ordenar() {
        guard analizado, !paso.trabajando else { return }
        tarea = Task { await self.correrOrdenar() }
    }

    /// «Crear álbumes» (Juan, 18-dic-2026: «no estamos creando nuevas carpetas ni nuevos álbumes»): después de la pregunta de
    /// la pantalla (cuántos álbumes, carpetas y fotos), arma en Fotos › Álbumes «Alma · Categorías» › una carpeta por
    /// categoría › un álbum por año (o por lo que el usuario dividió) y les agrega las fotos. Agregar a un álbum no mueve ni
    /// copia la foto; si un álbum ya está, lo usa. Desde aquí, cada orden los pone al día solo.
    func crearAlbumes() {
        guard analizado, !paso.trabajando else { return }
        UserDefaults.standard.set(true, forKey: R.claveAlbumesSi)
        hayAlbumes = true
        tarea?.cancel()
        parar = BanderaParar()
        tarea = Task { await self.correrOrdenar() }
    }

    /// «Quitar los álbumes de Alma» (deshacer, Juan 18-dic-2026): borra SOLO lo que Alma armó en Fotos (las carpetas y álbumes
    /// que anotó al crearlos, los de sus categorías y las carpetas «Alma · …» con lo de adentro). Nunca una foto: siguen en la
    /// fototeca y en tus otros álbumes. iOS pide su propia confirmación. La llama solo la confirmación de FotosOrdenVista.
    /// Es la única excepción a «nunca borra» de Ordenar (Juan la pidió el 18-dic-2026): crear, rehacer y ordenar solo agregan.
    /// Decisión 126 (docs/decisiones/126-quitar-los-albumes-de-alma.md, en Hub-Spacioam)
    func quitarAlbumesDeAlma() {
        guard !paso.trabajando else { return }
        let extra = Array(CategoriasGuardadas.shared.estado.albumes.values)
        Task {
            let (albs, listas) = await Task.detached(priority: .userInitiated) { OrdenarFotos.deAlma(extra: extra) }.value
            guard !albs.isEmpty || !listas.isEmpty else { self.olvidarAlbumes(); self.aviso = "No hay álbumes de Alma en Fotos."; return }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    if !albs.isEmpty {
                        PHAssetCollectionChangeRequest.deleteAssetCollections(PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: albs, options: nil))
                    }
                    if !listas.isEmpty {
                        PHCollectionListChangeRequest.deleteCollectionLists(PHCollectionList.fetchCollectionLists(withLocalIdentifiers: listas, options: nil))
                    }
                }
                self.olvidarAlbumes()
                self.aviso = R.avisoQuitados(albumes: albs.count, carpetas: listas.count)
            } catch {
                // Dijo «No permitir» en la pregunta de iOS (o iOS no pudo): no se quitó nada.
                self.aviso = "No se quitó nada de Fotos."
            }
        }
    }

    private func olvidarAlbumes() {
        AlbumesDeAlma.olvidar()
        UserDefaults.standard.removeObject(forKey: R.claveAlbumesSi)
        UserDefaults.standard.removeObject(forKey: R.claveFormaArmada)
        hayAlbumes = false
        formaArmada = nil
        CategoriasGuardadas.shared.albumesQuitados()
        if paso == .ordenado { paso = .listo }
    }

    /// Lo de Alma en Fotos: lo anotado en AlbumesDeAlma, los álbumes de sus categorías (`extra`) y las carpetas y álbumes de
    /// primer nivel con los nombres de Alma (los de antes de anotar), con todo lo que llevan adentro. Solo ids.
    nonisolated static func deAlma(extra: [String]) -> (albumes: [String], carpetas: [String]) {
        var albs = Set<String>(), listas = Set<String>()
        func anotar(_ c: PHCollection) {
            if let l = c as? PHCollectionList {
                guard listas.insert(l.localIdentifier).inserted else { return }
                PHCollection.fetchCollections(in: l, options: nil).enumerateObjects { x, _, _ in anotar(x) }
            } else if c is PHAssetCollection {
                albs.insert(c.localIdentifier)
            }
        }
        let nombres = Set(R.Forma.allCases.flatMap { $0.carpetas } + [R.albumParaRevisar])
        PHCollectionList.fetchTopLevelUserCollections(with: nil).enumerateObjects { c, _, _ in
            if let t = c.localizedTitle, nombres.contains(t) { anotar(c) }
        }
        let ids = AlbumesDeAlma.creados() + Array(AlbumesDeAlma.carpetas().values) + extra
        if !ids.isEmpty {
            PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: ids, options: nil).enumerateObjects { a, _, _ in anotar(a) }
            PHCollectionList.fetchCollectionLists(withLocalIdentifiers: ids, options: nil).enumerateObjects { l, _, _ in anotar(l) }
        }
        return (Array(albs), Array(listas))
    }

    private func correrOrdenar() async {
        guard analizado else { return }
        let fs = fotos, fm = forma, revisar = aEliminar, quitar = Array(guardar), b = parar
        // Con qué forma se armaron los álbumes antes (para avisar una vez que los viejos ya no se llenan).
        let antes = R.formaAntes(guardada: UserDefaults.standard.string(forKey: R.claveFormaArmada), yaOrdeno: OrdenarRitmo.shared.ultimoFotos != nil)
        aviso = nil
        paso = .ordenando(0, fs.count)
        // Por categorías (Juan, 16-dic-2026): lo nuevo ya entró a su categoría al analizar (CategoriasGuardadas) y los
        // álbumes de «Alma · Categorías» salen de ahí, con lo que el usuario cambió a mano; Alma los reconoce por su id.
        let cats = fm == .categorias ? CategoriasGuardadas.shared.albumesParaFotos() : []
        let guardados = fm == .categorias ? CategoriasGuardadas.shared.estado.albumes : [:]
        do {
            let armados = try await Task.detached(priority: .userInitiated) { () throws -> [String: String] in
                let ids = try OrdenarFotos.armarCategorias(cats, guardados: guardados, parar: b) { h, t in
                    Task { @MainActor in OrdenarFotos.shared.avanza(.ordenando(h, t)) }
                }
                try OrdenarFotos.armarAlbumes(fs, forma: fm, revisar: revisar, quitarDeRevisar: quitar, parar: b) { h, t in
                    Task { @MainActor in OrdenarFotos.shared.avanza(.ordenando(h, t)) }
                }
                return ids
            }.value
            CategoriasGuardadas.shared.albumesArmados(armados)
            guard !Task.isCancelled else { return }
            paso = .ordenado
            OrdenarRitmo.shared.ordenado(fotos: true)   // el Ritmo cuenta desde aquí y el aviso de respaldo se corre
            formaArmada = fm
            UserDefaults.standard.set(fm.rawValue, forKey: R.claveFormaArmada)
            aviso = R.avisoOrdenado(fm, antes: antes)
            pesarResto()
        } catch {
            guard !Task.isCancelled, !b.on else { return }
            paso = .fallo("No pude armar los álbumes: \(error.localizedDescription)")
        }
    }

    /// Después de ordenar, sin que nadie espere: pesa de verdad las que quedaron por cálculo (para que «X GB» sea exacto) y
    /// lo guarda por partes. Las sugerencias ya tenían su peso de verdad. Se para si empieza otro orden (BanderaParar).
    private func pesarResto() {
        let ids = fotos.filter { !$0.pesoExacto }.map { $0.id }, b = parar
        guard !ids.isEmpty else { return }
        Task {
            let pesos = await Task.detached(priority: .utility) { () -> [String: Int64] in
                var r: [String: Int64] = [:]
                var i = 0
                while i < ids.count && !b.on {
                    r.merge(OrdenarFotos.pesar(Array(ids[i..<min(i + 4000, ids.count)]), parar: b)) { $1 }
                    i += 4000
                }
                return r
            }.value
            guard !b.on, !self.paso.trabajando, !pesos.isEmpty else { return }
            OrdenarFotos.aplicar(pesos, a: &self.fotos)
            self.resumen = R.resumen(self.fotos)
        }
    }

    // MARK: - Mover a eliminados (solo con el sí de Juan; iOS confirma otra vez)

    /// Mueve UN grupo de Liberar espacio a «Eliminado» (Decisión 130 del Hub: Alma nunca borra sin permiso; sugiere grupos y el
    /// usuario confirma). La llama SOLO el botón de confirmación de OrdenarVista, que muestra el grupo, cuántas fotos son y
    /// cuánto ocupan. Justo antes se vuelve a preguntar qué se puede borrar (LiberarEspacioReglas.aBorrar: sigue sugerida,
    /// no guardada y no protegida). iOS muestra su propia pregunta antes de mover nada.
    /// Decisión 130 (docs/decisiones/130-alma-nunca-borra-sin-permiso.md, en Hub-Spacioam)
    func moverAEliminados(grupo g: LiberarEspacioReglas.Grupo) {
        let ids = LiberarEspacioReglas.aBorrar(g, sugerencias: sugerencias, fotos: fotos, sin: guardar)
        let pesos = Dictionary(sugerencias.map { ($0.id, $0.bytes) }, uniquingKeysWith: { a, _ in a })
        let b = ids.reduce(Int64(0)) { $0 + (pesos[$1] ?? 0) }
        guard !ids.isEmpty, !paso.trabajando else { return }
        Task {
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.deleteAssets(PHAsset.fetchAssets(withLocalIdentifiers: ids, options: OrdenarFotos.todas()))
                }
                let fuera = Set(ids)
                self.fotos.removeAll { fuera.contains($0.id) }
                self.guardar.subtract(fuera)
                self.recalcular()
                self.eliminadas = ids.count; self.bytesEliminados = b
                self.aviso = R.avisoEliminado(cantidad: ids.count, bytes: b)
            } catch {
                // Juan dijo «No permitir» en la pregunta de iOS (o iOS no pudo): no se movió nada.
                self.aviso = "No se movió nada a Eliminado."
            }
        }
    }

    // MARK: - Lectura (fuera del hilo principal)

    nonisolated static func todas() -> PHFetchOptions {
        let o = PHFetchOptions()
        o.includeAllBurstAssets = true
        return o
    }

    nonisolated static func leer(parar: BanderaParar, almaExtra: [String] = [], progreso: @escaping (Int, Int) -> Void) -> [R.Foto] {
        let op = todas()
        op.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let todos = PHAsset.fetchAssets(with: op)
        var selfies = Set<String>()
        PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumSelfPortraits, options: nil).enumerateObjects { c, _, _ in
            PHAsset.fetchAssets(in: c, options: OrdenarFotos.todas()).enumerateObjects { a, _, _ in selfies.insert(a.localIdentifier) }
        }
        // Liberar espacio (Juan, 18-dic-2026): lo que está en un álbum que armó la persona queda protegido; lo que está en el
        // álbum de una app (WhatsApp, Descargas…) se guardó, no se tomó. Los álbumes de Alma no cuentan como de la persona.
        let idsDeAlma = Set(OrdenarFotos.deAlma(extra: almaExtra).albumes)
        var enUsuario = Set<String>(), enApp = Set<String>()
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil).enumerateObjects { c, _, _ in
            guard !idsDeAlma.contains(c.localIdentifier) else { return }
            let app = LiberarEspacioReglas.esAlbumDeApp(c.localizedTitle ?? "")
            PHAsset.fetchAssets(in: c, options: nil).enumerateObjects { a, _, _ in
                if app { enApp.insert(a.localIdentifier) } else { enUsuario.insert(a.localIdentifier) }
            }
        }
        let indice = leerIndice(), pesos = leerPesos()
        let total = todos.count
        var r: [R.Foto] = []
        r.reserveCapacity(total)
        progreso(0, total)
        todos.enumerateObjects { a, i, alto in
            if !parar.esperar() { alto.pointee = true; return }
            // Sin PHAssetResource aquí (lo lento): el peso guardado de antes o uno por cálculo (pesar lo afina después).
            let real = pesos[a.localIdentifier]
            let peso = real ?? R.pesoEstimado(esVideo: a.mediaType == .video, ancho: a.pixelWidth, alto: a.pixelHeight, duracion: a.duration)
            var f = R.Foto(id: a.localIdentifier, fecha: a.creationDate, bytes: peso, ancho: a.pixelWidth, alto: a.pixelHeight)
            f.pesoExacto = real != nil
            f.esVideo = a.mediaType == .video
            f.duracion = a.duration
            f.lugar = a.location.map { R.lugar(lat: $0.coordinate.latitude, lng: $0.coordinate.longitude) }
            f.esCaptura = a.mediaSubtypes.contains(.photoScreenshot)
            f.esLive = a.mediaSubtypes.contains(.photoLive)
            f.esFavorita = a.isFavorite
            f.esSelfie = selfies.contains(a.localIdentifier)
            f.conUbicacion = a.location != nil
            f.enAlbumUsuario = enUsuario.contains(a.localIdentifier)
            f.deApp = enApp.contains(a.localIdentifier)
            if let b = a.burstIdentifier {
                f.rafaga = b
                // Se queda la que Juan eligió o la que Fotos muestra de la ráfaga (mejor guardar de más que de menos).
                f.elegidaRafaga = a.burstSelectionTypes.contains(.userPick) || a.representsBurst
            }
            if let v = indice[a.localIdentifier] { R.aplicar(v, a: &f) }
            r.append(f)
            if i % 1000 == 0 { progreso(i, total) }
        }
        progreso(total, total)
        return r
    }

    /// Lo que ocupa de verdad una foto o un video en la fototeca: la suma de sus recursos (original, editado, el video de una
    /// Live). PhotoKit no da el tamaño por API pública; «fileSize» de PHAssetResource se lee solo si existe. nil si no se
    /// pudo: se queda el peso por cálculo (OrdenarReglas.pesoEstimado), que nunca cuenta para llamar repetida a una foto.
    /// Es una consulta lenta por foto: solo la usa `pesar`, para pocas y varias a la vez.
    nonisolated static func pesoReal(_ a: PHAsset) -> Int64? {
        let sel = NSSelectorFromString("fileSize")
        var total: Int64 = 0
        for rec in PHAssetResource.assetResources(for: a) where rec.responds(to: sel) {
            if let n = rec.value(forKey: "fileSize") as? NSNumber { total += n.int64Value }
        }
        return total > 0 ? total : nil
    }

    /// El peso de verdad de estas fotos, varias a la vez (OrdenarReglas.tareasMirar), y lo guarda en Caches para la próxima.
    nonisolated static func pesar(_ ids: [String], parar: BanderaParar) -> [String: Int64] {
        var assets: [PHAsset] = []
        assets.reserveCapacity(ids.count)
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: todas()).enumerateObjects { a, _, _ in assets.append(a) }
        guard !assets.isEmpty else { return [:] }
        let reparto = Reparto<Int64>()
        DispatchQueue.concurrentPerform(iterations: R.tareasMirar(nucleos: ProcessInfo.processInfo.activeProcessorCount)) { _ in
            while parar.esperar() {
                let i = reparto.siguiente()
                guard i < assets.count else { break }
                let a = assets[i]
                _ = reparto.anotar(a.localIdentifier, autoreleasepool(invoking: { pesoReal(a) }))
            }
        }
        let r = reparto.todo
        if !r.isEmpty {
            var todo = leerPesos()
            todo.merge(r) { $1 }
            guardarPesos(todo)
        }
        return r
    }

    /// Pone el peso de verdad en las fotos que lo tienen.
    nonisolated static func aplicar(_ pesos: [String: Int64], a fotos: inout [R.Foto]) {
        for i in fotos.indices {
            if let b = pesos[fotos[i].id] { fotos[i].bytes = b; fotos[i].pesoExacto = true }
        }
    }

    /// Vision en el teléfono sobre una miniatura chica de cada foto, varias a la vez (una tarea por núcleo menos uno, como
    /// mucho 4: OrdenarReglas.tareasMirar), en el orden que llegan (de la más nueva a la más vieja). En una sola pasada:
    /// etiquetas (VNClassifyImageRequest), caras (VNDetectFaceRectanglesRequest) y, desde iOS 18, la nota de estética
    /// (VNCalculateImageAestheticsScoresRequest) y, solo en capturas y documentos, su texto (OrdenarReglas.leerTexto). Sin
    /// internet: una foto que solo está en iCloud sin miniatura en el teléfono queda como «Otros» y sin caras sabidas
    /// (protegida). Guarda lo visto en el índice de fotos cada
    /// OrdenarReglas.guardarCada fotos y al final, aunque se pare. Devuelve lo visto por foto.
    nonisolated static func mirar(_ ids: [String], parar: BanderaParar,
                                  progreso: @escaping (Int, Int) -> Void) -> [String: R.Vista] {
        var porId: [String: PHAsset] = [:]
        porId.reserveCapacity(ids.count)
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: todas()).enumerateObjects { a, _, _ in porId[a.localIdentifier] = a }
        let lista = ids.compactMap { porId[$0] }
        let total = lista.count
        let base = leerIndice()
        let reparto = Reparto<R.Vista>()
        progreso(0, total)
        DispatchQueue.concurrentPerform(iterations: R.tareasMirar(nucleos: ProcessInfo.processInfo.activeProcessorCount)) { _ in
            // Cada tarea con sus pedidos de Vision y sus opciones (se reusan foto tras foto).
            let gestor = PHImageManager.default()
            let op = PHImageRequestOptions()
            op.isSynchronous = true
            op.deliveryMode = .fastFormat
            op.resizeMode = .fast
            op.isNetworkAccessAllowed = false
            let pedidos = PedidosVision()
            while parar.esperar() {
                let i = reparto.siguiente()
                guard i < total else { break }
                let a = lista[i]
                let v = autoreleasepool(invoking: { ver(a, gestor: gestor, op: op, pedidos: pedidos) })
                let (h, copia) = reparto.anotar(a.localIdentifier, v, cada: R.guardarCada)
                if h % 50 == 0 { progreso(h, total) }
                if let copia { guardarIndice(base.merging(copia) { $1 }) }
            }
        }
        let r = reparto.todo
        if !r.isEmpty { guardarIndice(base.merging(r) { $1 }) }
        if !parar.on { progreso(total, total) }
        return r
    }

    /// Lo que Vision ve de una foto, con una miniatura de 299 px: el tipo, las etiquetas principales, cuántas caras, la nota
    /// de estética (iOS 18) y el lugar redondeado. Si no hay miniatura o Vision falla: «Otros» y sin caras (protegida).
    nonisolated private static func ver(_ a: PHAsset, gestor: PHImageManager, op: PHImageRequestOptions,
                                        pedidos: PedidosVision) -> R.Vista {
        let lugar = a.location.map { R.lugar(lat: $0.coordinate.latitude, lng: $0.coordinate.longitude) }
        var imagen: CGImage?
        gestor.requestImage(for: a, targetSize: CGSize(width: 299, height: 299), contentMode: .aspectFit, options: op) { im, _ in
            imagen = im?.cgImage
        }
        guard let cg = imagen else { return R.Vista(tipo: .otros, lugar: lugar) }
        let mano = VNImageRequestHandler(cgImage: cg, options: [:])
        guard (try? mano.perform([pedidos.clasificar, pedidos.caras])) != nil, let obs = pedidos.clasificar.results else {
            return R.Vista(tipo: .otros, lugar: lugar)
        }
        let et = obs.prefix(12).map { R.EtiquetaVision($0.identifier, Double($0.confidence)) }
        let caras = pedidos.caras.results?.count ?? 0
        let (estetica, utilitaria) = pedidos.estetica(mano)
        // Buscar con palabras (T4): en la misma pasada, solo si es captura o documento, se lee su texto.
        let leer = R.leerTexto(esCaptura: a.mediaSubtypes.contains(.photoScreenshot), tipo: R.tipo(etiquetas: Array(et)))
        let palabras = leer ? leerPalabras(a, gestor: gestor, chica: cg, pedidos: pedidos) : nil
        return R.vista(etiquetas: Array(et), caras: caras, estetica: estetica, utilitaria: utilitaria, lugar: lugar, palabras: palabras)
    }

    /// El texto de una captura o un documento (VNRecognizeTextRequest rápido, en español e inglés, en el teléfono), sobre una
    /// imagen de 1 000 px (en la de 299 px la letra no se lee; si no hay otra en el teléfono, la chica). Devuelve las
    /// palabras normalizadas (OrdenarReglas.palabrasLeidas, como mucho 40); vacío si no hay texto o Vision falla.
    nonisolated private static func leerPalabras(_ a: PHAsset, gestor: PHImageManager, chica: CGImage, pedidos: PedidosVision) -> [String] {
        let op = PHImageRequestOptions()
        op.isSynchronous = true
        op.deliveryMode = .highQualityFormat
        op.resizeMode = .fast
        op.isNetworkAccessAllowed = false
        var grande: CGImage?
        gestor.requestImage(for: a, targetSize: CGSize(width: R.ladoTexto, height: R.ladoTexto), contentMode: .aspectFit, options: op) { im, _ in
            grande = im?.cgImage
        }
        let mano = VNImageRequestHandler(cgImage: grande ?? chica, options: [:])
        guard (try? mano.perform([pedidos.texto])) != nil, let obs = pedidos.texto.results else { return [] }
        return R.palabrasLeidas(obs.compactMap { $0.topCandidates(1).first?.string })
    }

    // MARK: - El índice de fotos (solo en este teléfono: Application Support, fuera del respaldo de iCloud; no va al Hub)

    /// Application Support/Ordenar, marcada fuera del respaldo (isExcludedFromBackup) y con protección hasta el primer
    /// desbloqueo (no «complete»): de noche, con el iPhone bloqueado, el orden sola (OrdenarRitmo) también la lee.
    nonisolated private static var carpetaIndice: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        var dir = base.appendingPathComponent("Ordenar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var rv = URLResourceValues()
        rv.isExcludedFromBackup = true
        try? dir.setResourceValues(rv)
        return dir
    }

    nonisolated private static var archivoIndice: URL? { carpetaIndice?.appendingPathComponent("ordenar-indice.json") }

    /// Lo de antes del índice: solo el tipo, en Caches. Se lee una vez para pasarlo al índice.
    nonisolated private static var archivoTiposViejo: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("ordenar-tipos.json")
    }

    nonisolated static func leerIndice() -> [String: R.Vista] {
        if let u = archivoIndice, let d = try? Data(contentsOf: u), let m = try? JSONDecoder().decode([String: R.Vista].self, from: d) {
            return m
        }
        guard let u = archivoTiposViejo, let d = try? Data(contentsOf: u),
              let t = try? JSONDecoder().decode([String: R.TipoFoto].self, from: d) else { return [:] }
        let m = R.indice(deTipos: t)
        guardarIndice(m)
        return m
    }

    /// Solo ids de PhotoKit con etiquetas y números: ninguna foto. Cada escritura vuelve a marcar el archivo fuera del respaldo
    /// (escribir de una vez lo reemplaza).
    nonisolated static func guardarIndice(_ m: [String: R.Vista]) {
        guard var u = archivoIndice, let d = try? JSONEncoder().encode(m) else { return }
        try? d.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var rv = URLResourceValues()
        rv.isExcludedFromBackup = true
        try? u.setResourceValues(rv)
    }

    /// El peso de verdad ya medido de cada foto (solo en este teléfono, en Caches). Si una foto se edita, su peso puede quedar
    /// un poco viejo hasta que se borre la caché: solo cambia la cuenta de «X GB», nunca qué se sugiere de más.
    nonisolated private static var archivoPesos: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("ordenar-pesos.json")
    }

    nonisolated static func leerPesos() -> [String: Int64] {
        guard let u = archivoPesos, let d = try? Data(contentsOf: u),
              let m = try? JSONDecoder().decode([String: Int64].self, from: d) else { return [:] }
        return m
    }

    nonisolated static func guardarPesos(_ m: [String: Int64]) {
        guard let u = archivoPesos, let d = try? JSONEncoder().encode(m) else { return }
        try? d.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    // MARK: - Álbumes

    enum Fallo: LocalizedError {
        case noSeCreo(String)
        var errorDescription: String? {
            switch self { case .noSeCreo(let t): return "Fotos no creó «\(t)»." }
        }
    }

    /// Arma los álbumes de la forma (OrdenarReglas.albumes: carpeta › … › álbum; las carpetas se buscan o se crean una vez)
    /// y el álbum «Para revisar». Nunca borra fotos ni álbumes: solo agrega lo que falta. Por categorías los arma antes
    /// armarCategorias (con lo que el usuario cambió a mano), así que aquí solo va «Para revisar».
    nonisolated static func armarAlbumes(_ fotos: [R.Foto], forma: R.Forma, revisar: [String], quitarDeRevisar: [String],
                                         parar: BanderaParar, progreso: @escaping (Int, Int) -> Void) throws {
        let albumes: [(ruta: [String], ids: [String])] = forma == .categorias ? [] : R.albumes(fotos, forma: forma)
        let total = albumes.reduce(0) { $0 + $1.ids.count } + revisar.count
        var hechas = 0
        var carpetas: [[String]: PHCollectionList] = [:]
        for (ruta, ids) in albumes {
            guard parar.esperar() else { throw CancellationError() }
            var lista: PHCollectionList? = nil
            for k in 1..<ruta.count {
                let r = Array(ruta[0..<k])
                if let c = carpetas[r] { lista = c; continue }
                let c = try carpeta(ruta[k - 1], en: lista)
                carpetas[r] = c; lista = c
            }
            try agregar(ids, a: try album(ruta[ruta.count - 1], en: lista))
            hechas += ids.count; progreso(hechas, total)
        }
        let rev = try album(R.albumParaRevisar, en: nil)
        try agregar(revisar, a: rev)
        if !quitarDeRevisar.isEmpty {
            let fuera = PHAsset.fetchAssets(withLocalIdentifiers: quitarDeRevisar, options: todas())
            try PHPhotoLibrary.shared().performChangesAndWait { PHAssetCollectionChangeRequest(for: rev)?.removeAssets(fuera) }
        }
        progreso(total, total)
    }

    /// La carpeta de álbumes con ese título dentro de otra (o de primer nivel si `en` es nil); si no está, la crea ahí.
    nonisolated private static func carpeta(_ titulo: String, en lista: PHCollectionList?) throws -> PHCollectionList {
        let hijos: PHFetchResult<PHCollection> = lista.map { PHCollection.fetchCollections(in: $0, options: nil) } ?? PHCollectionList.fetchTopLevelUserCollections(with: nil)
        var hallada: PHCollectionList?
        hijos.enumerateObjects { c, _, alto in
            if let l = c as? PHCollectionList, l.localizedTitle == titulo { hallada = l; alto.pointee = true }
        }
        if let l = hallada { return l }
        var id: String?
        try PHPhotoLibrary.shared().performChangesAndWait {
            let ph = PHCollectionListChangeRequest.creationRequestForCollectionList(withTitle: titulo).placeholderForCreatedCollectionList
            id = ph.localIdentifier
            if let l = lista { PHCollectionListChangeRequest(for: l)?.addChildCollections([ph] as NSArray) }
        }
        guard let id, let l = PHCollectionList.fetchCollectionLists(withLocalIdentifiers: [id], options: nil).firstObject else { throw Fallo.noSeCreo(titulo) }
        AlbumesDeAlma.anotar(id)
        return l
    }

    /// El álbum con ese título dentro de la carpeta (o suelto si `en` es nil); si no está, lo crea ahí.
    nonisolated private static func album(_ titulo: String, en lista: PHCollectionList?) throws -> PHAssetCollection {
        let hijos: PHFetchResult<PHCollection> = lista.map { PHCollection.fetchCollections(in: $0, options: nil) } ?? PHCollectionList.fetchTopLevelUserCollections(with: nil)
        var hallado: PHAssetCollection?
        hijos.enumerateObjects { c, _, alto in
            if let a = c as? PHAssetCollection, a.localizedTitle == titulo { hallado = a; alto.pointee = true }
        }
        if let a = hallado { return a }
        var id: String?
        try PHPhotoLibrary.shared().performChangesAndWait {
            let ph = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: titulo).placeholderForCreatedAssetCollection
            id = ph.localIdentifier
            if let l = lista { PHCollectionListChangeRequest(for: l)?.addChildCollections([ph] as NSArray) }
        }
        guard let id, let a = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject else { throw Fallo.noSeCreo(titulo) }
        AlbumesDeAlma.anotar(id)
        return a
    }

    /// Agrega las fotos que faltan en el álbum, de 1 000 en 1 000 (agregar no copia ni mueve la foto; antes de 400 en 400:
    /// menos cambios a la fototeca, cada uno con su espera).
    nonisolated private static func agregar(_ ids: [String], a album: PHAssetCollection) throws {
        var ya = Set<String>()
        PHAsset.fetchAssets(in: album, options: todas()).enumerateObjects { a, _, _ in ya.insert(a.localIdentifier) }
        let faltan = ids.filter { !ya.contains($0) }
        var i = 0
        while i < faltan.count {
            let parte = Array(faltan[i..<min(i + 1000, faltan.count)])
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: parte, options: todas())
            try PHPhotoLibrary.shared().performChangesAndWait { PHAssetCollectionChangeRequest(for: album)?.addAssets(assets) }
            i += 1000
        }
    }
}

// MARK: - Categorías en Fotos (Ordenar por categorías, Juan 16-dic-2026): «Alma · Categorías» › un álbum por categoría.

extension OrdenarFotos {
    /// Arma «Alma · Categorías» con un álbum por categoría y le agrega las fotos que faltan. Cada álbum se busca primero por
    /// el identificador guardado (si el usuario renombró la categoría, el álbum toma su nombre) y, si no está, por su título
    /// dentro de la carpeta o se crea. Nunca borra fotos ni álbumes. Devuelve el identificador del álbum de cada categoría.
    nonisolated static func armarCategorias(_ cats: [CategoriasReglas.AlbumCategoria], guardados: [String: String],
                                            parar: BanderaParar, progreso: @escaping (Int, Int) -> Void) throws -> [String: String] {
        guard !cats.isEmpty else { return [:] }
        let total = cats.reduce(0) { $0 + $1.ids.count }
        var hechas = 0
        var r: [String: String] = [:]
        let raiz = try carpeta(R.carpetaCategorias, en: nil)
        var listas: [String: PHCollectionList] = [:]
        for c in cats {
            guard parar.esperar() else { throw CancellationError() }
            let dentro = try carpetaDeRuta(c.ruta, raiz: raiz, hechas: &listas)
            let a = try albumCategoria(c.id, nombre: c.hoja.isEmpty ? c.nombre : c.hoja, guardados: guardados, en: dentro)
            try agregar(c.ids, a: a)
            r[c.id] = a.localIdentifier
            hechas += c.ids.count; progreso(hechas, total)
        }
        return r
    }

    /// Un cambio a mano en Categorías (T3), en Fotos: agregar o quitar fotos del álbum de una categoría o renombrarlo. Quitar
    /// de un álbum no borra la foto (sigue en la fototeca y en sus otros álbumes); nunca se borra un álbum. Sin permiso de
    /// Fotos no hace nada. Devuelve los identificadores de los álbumes que tocó (o creó).
    func categoriasEnFotos(_ acciones: [CategoriasReglas.AccionFotos], lugares: [String: CategoriasReglas.LugarFotos],
                           guardados: [String: String]) async -> [String: String] {
        let st = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard st == .authorized || st == .limited else { return [:] }
        return await Task.detached(priority: .userInitiated) { () -> [String: String] in
            (try? OrdenarFotos.cambiarAlbumesCategorias(acciones, lugares: lugares, guardados: guardados)) ?? [:]
        }.value
    }

    /// Cada cambio deja el álbum en su lugar de ahora (su carpeta y su nombre: CategoriasReglas.lugaresFotos). Renombrar o
    /// quitar solo toca álbumes que ya existen; agregar lo crea si falta.
    nonisolated static func cambiarAlbumesCategorias(_ acciones: [CategoriasReglas.AccionFotos], lugares: [String: CategoriasReglas.LugarFotos],
                                                     guardados: [String: String]) throws -> [String: String] {
        let raiz = try carpeta(R.carpetaCategorias, en: nil)
        var listas: [String: PHCollectionList] = [:]
        var r: [String: String] = [:]
        func albumDe(_ id: String, crear: Bool) throws -> PHAssetCollection? {
            let l = lugares[id] ?? CategoriasReglas.LugarFotos(hoja: id, ruta: [], esCarpeta: false)
            let g = guardados.merging(r) { $1 }
            guard crear || g[id] != nil else { return nil }
            let dentro = try carpetaDeRuta(l.ruta, raiz: raiz, hechas: &listas)
            let a = try albumCategoria(id, nombre: l.hoja, guardados: g, en: dentro)
            r[id] = a.localIdentifier
            return a
        }
        for ac in acciones {
            switch ac {
            case .renombrar(let id, _):
                // una categoría con subcategorías es carpeta: su carpeta toma el nombre nuevo (carpetaDeRuta)
                if let l = lugares[id], l.esCarpeta { _ = try carpetaDeRuta(l.ruta, raiz: raiz, hechas: &listas) }
                _ = try albumDe(id, crear: false)
            case .agregar(let id, let ids):
                if let a = try albumDe(id, crear: true) { try agregar(ids, a: a) }
            case .quitar(let id, let ids):
                if let a = try albumDe(id, crear: false) {
                    let fuera = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: todas())
                    try PHPhotoLibrary.shared().performChangesAndWait { PHAssetCollectionChangeRequest(for: a)?.removeAssets(fuera) }
                }
            }
        }
        return r
    }

    /// Las carpetas de una ruta de categorías dentro de «Alma · Categorías»: cada una por su id anotado (AlbumesDeAlma, con el
    /// nombre al día y en su lugar) o, si no está, por título o nueva. `hechas`: las ya buscadas en esta pasada.
    nonisolated static func carpetaDeRuta(_ ruta: [CategoriasReglas.CarpetaFotos], raiz: PHCollectionList,
                                          hechas: inout [String: PHCollectionList]) throws -> PHCollectionList {
        var padre = raiz
        for t in ruta {
            if let x = hechas[t.id] { padre = x; continue }
            let x: PHCollectionList
            if let lid = AlbumesDeAlma.carpetas()[t.id], let l = PHCollectionList.fetchCollectionLists(withLocalIdentifiers: [lid], options: nil).firstObject {
                if l.localizedTitle != t.nombre {
                    try PHPhotoLibrary.shared().performChangesAndWait { PHCollectionListChangeRequest(for: l)?.title = t.nombre }
                }
                try ponerEn(l, padre)
                x = l
            } else {
                x = try carpeta(t.nombre, en: padre)
                AlbumesDeAlma.carpeta(t.id, x.localIdentifier)
            }
            hechas[t.id] = x
            padre = x
        }
        return padre
    }

    /// Lleva un álbum o una carpeta de Alma a su carpeta de ahora (si la categoría se movió o se dividió). Mover no borra:
    /// sale de la carpeta de antes y entra a la nueva, con sus fotos.
    nonisolated static func ponerEn(_ c: PHCollection, _ padre: PHCollectionList) throws {
        var yaEsta = false
        var otros: [PHCollectionList] = []
        PHCollectionList.fetchCollectionListsContaining(c, options: nil).enumerateObjects { l, _, _ in
            if l.localIdentifier == padre.localIdentifier { yaEsta = true } else { otros.append(l) }
        }
        guard !yaEsta else { return }
        try PHPhotoLibrary.shared().performChangesAndWait {
            for o in otros { PHCollectionListChangeRequest(for: o)?.removeChildCollections([c] as NSArray) }
            PHCollectionListChangeRequest(for: padre)?.addChildCollections([c] as NSArray)
        }
    }

    /// El álbum de una categoría: por su identificador guardado (con el nombre al día y en su carpeta de ahora) o, si no
    /// está, por título dentro de su carpeta o nuevo.
    nonisolated static func albumCategoria(_ id: String, nombre: String, guardados: [String: String],
                                           en carpetaCat: PHCollectionList) throws -> PHAssetCollection {
        if let lid = guardados[id], let a = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [lid], options: nil).firstObject {
            if a.localizedTitle != nombre {
                try PHPhotoLibrary.shared().performChangesAndWait { PHAssetCollectionChangeRequest(for: a)?.title = nombre }
            }
            try ponerEn(a, carpetaCat)
            return a
        }
        return try album(nombre, en: carpetaCat)
    }
}

/// La miniatura de una foto en la cuadrícula de «Revisar antes de eliminar» (solo en el teléfono, sin internet).
final class MiniaturasFotos {
    static let shared = MiniaturasFotos()
    private let gestor = PHCachingImageManager()

    func pedir(_ id: String, lado: CGFloat, _ listo: @escaping (UIImage?) -> Void) {
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: OrdenarFotos.todas()).firstObject else { listo(nil); return }
        let op = PHImageRequestOptions()
        op.deliveryMode = .opportunistic
        op.resizeMode = .fast
        op.isNetworkAccessAllowed = false
        gestor.requestImage(for: a, targetSize: CGSize(width: lado * 3, height: lado * 3), contentMode: .aspectFill, options: op) { im, _ in
            DispatchQueue.main.async { listo(im) }
        }
    }
}

/// Los pedidos de Vision de una tarea de OrdenarFotos.mirar (se reusan foto tras foto; uno por tarea, nunca compartidos).
/// La nota de estética solo existe desde iOS 18: en iOS 17 no hay nota y la foto se protege por lo demás (de más).
final class PedidosVision {
    let clasificar = VNClassifyImageRequest()
    let caras = VNDetectFaceRectanglesRequest()
    /// Buscar con palabras (T4): el texto de capturas y documentos, rápido y sin corregir (solo para encontrarlas).
    let texto: VNRecognizeTextRequest = {
        let t = VNRecognizeTextRequest()
        t.recognitionLevel = .fast
        t.recognitionLanguages = ["es-ES", "en-US"]
        t.usesLanguageCorrection = false
        return t
    }()
    private let notaPedido: VNRequest?

    init() {
        if #available(iOS 18.0, *) { notaPedido = VNCalculateImageAestheticsScoresRequest() } else { notaPedido = nil }
    }

    /// (nota de −1 a 1, utilitaria) o (nil, nil) si no hay o falló. Aparte de las etiquetas: si falla, no se pierde lo demás.
    func estetica(_ mano: VNImageRequestHandler) -> (Double?, Bool?) {
        guard #available(iOS 18.0, *), let p = notaPedido as? VNCalculateImageAestheticsScoresRequest,
              (try? mano.perform([p])) != nil, let o = p.results?.first else { return (nil, nil) }
        return (Double(o.overallScore), o.isUtility)
    }
}

/// El trabajo repartido entre varias tareas a la vez (OrdenarFotos.pesar y OrdenarFotos.mirar): cuál foto sigue (cada una
/// sale una sola vez) y lo que ya salió. Un candado para todo: las tareas nunca escriben a la vez.
final class Reparto<V>: @unchecked Sendable {
    private let candado = NSLock()
    private var proxima = 0
    private var hechas = 0
    private var valores: [String: V] = [:]

    func siguiente() -> Int {
        candado.lock(); defer { candado.unlock() }
        proxima += 1
        return proxima - 1
    }

    /// Anota lo de una foto (nil: solo la cuenta). Devuelve cuántas van y, cada `cada` fotos, una copia de lo anotado.
    func anotar(_ id: String, _ v: V?, cada: Int = 0) -> (hechas: Int, copia: [String: V]?) {
        candado.lock(); defer { candado.unlock() }
        if let v { valores[id] = v }
        hechas += 1
        return (hechas, cada > 0 && hechas % cada == 0 ? valores : nil)
    }

    var todo: [String: V] {
        candado.lock(); defer { candado.unlock() }
        return valores
    }
}

/// Para cortar un trabajo largo fuera del hilo principal (Task.detached no hereda la cancelación). Lo usa también OrdenarArchivos.
final class BanderaParar: @unchecked Sendable {
    private let candado = NSLock()
    private var valor = false
    private var quieta = false
    var on: Bool {
        get { candado.lock(); defer { candado.unlock() }; return valor }
        set { candado.lock(); valor = newValue; candado.unlock() }
    }
    /// Pausar (Ordenar de una vez): el trabajo largo espera en `esperar()` hasta que se quite.
    var pausa: Bool {
        get { candado.lock(); defer { candado.unlock() }; return quieta }
        set { candado.lock(); quieta = newValue; candado.unlock() }
    }

    /// Espera mientras está en pausa (fuera del hilo principal). false: hay que parar.
    func esperar() -> Bool {
        while pausa && !on { Thread.sleep(forTimeInterval: 0.2) }
        return !on
    }
}

/// Lo que Alma creó en Fotos (solo identificadores de PhotoKit, en este iPhone; nada sale del teléfono): para reusar cada
/// carpeta de categoría aunque se renombre y para que «Quitar los álbumes de Alma» quite solo lo suyo.
enum AlbumesDeAlma {
    static let claveCreados = "ordenar_albumes_alma"
    static let claveCarpetas = "ordenar_carpetas_categoria"
    private static let candado = NSLock()

    static func creados() -> [String] { UserDefaults.standard.stringArray(forKey: claveCreados) ?? [] }

    static func anotar(_ id: String) {
        candado.lock(); defer { candado.unlock() }
        var a = creados()
        guard !a.contains(id) else { return }
        a.append(id)
        UserDefaults.standard.set(a, forKey: claveCreados)
    }

    /// La carpeta de cada categoría (id de la categoría → id de la carpeta en Fotos).
    static func carpetas() -> [String: String] {
        (UserDefaults.standard.dictionary(forKey: claveCarpetas) as? [String: String]) ?? [:]
    }

    static func carpeta(_ categoria: String, _ id: String) {
        candado.lock(); defer { candado.unlock() }
        var m = carpetas()
        m[categoria] = id
        UserDefaults.standard.set(m, forKey: claveCarpetas)
    }

    static func olvidar() {
        candado.lock(); defer { candado.unlock() }
        UserDefaults.standard.removeObject(forKey: claveCreados)
        UserDefaults.standard.removeObject(forKey: claveCarpetas)
    }
}
