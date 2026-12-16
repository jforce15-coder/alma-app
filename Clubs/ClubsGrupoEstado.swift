import SwiftUI

/// Lo que se sabe de un Grupo privado abierto: sus notas, sus Moments y su reunión. Lo comparten las piezas de la pantalla
/// del grupo (el centro, las órbitas, la cola, grabar, los Moments, la reunión). Lo que cambia la pantalla pasa en el hilo
/// principal (los métodos @MainActor).
final class ClubsGrupoEstado: ObservableObject {
    let servidor: ClubsServidor
    let ventanilla: ClubsVentanilla
    @Published var grupo: ClubsGrupo
    /// Las historias del grupo, de lo más viejo a lo más nuevo.
    @Published var notas: [ClubsNota] = []
    @Published var moments: [ClubsMoment] = []
    @Published var reunion: ClubsReunion?
    @Published var cargando = true
    /// Un aviso de una línea (algo no se pudo).
    @Published var aviso: String?
    /// La persona cuyos Moments se están mirando (T5): la hoja va encima del grupo, dentro de él (ClubsPrivado), y la nota
    /// del grupo sigue sonando. Se abre y se cierra con abrirMoments / cerrarMoments.
    @Published private(set) var momentsDe: ClubsPersona?
    /// Las líneas de captura de las historias (T12, supuesto S13): quién intentó tomar una captura dentro del grupo.
    @Published private(set) var capturas: [ClubsCaptura] = []
    private var avisosCaptura = ClubsPrivadoReglas.Avisos()
    /// La nota que suena ahora en el centro (la pone quien reproduce, T4); la hoja de Moments la muestra en chico arriba.
    @Published var suena: ClubsNota?
    /// El único bucle de la escena: los viajes por las órbitas y la reacción del centro a la voz (ponVoz) (T2).
    let movimiento = ClubsMovimiento()
    /// Grabar una nota (T3): el botón, la cámara con voz, la foto y el texto. Lo que mandas entra a `notas`; mientras grabas,
    /// tu voz mueve el centro (movimiento.ponVoz).
    lazy var grabar = ClubsGrabarControl(estado: self)
    /// Escuchar (T4): la cola de lo nuevo y de «Últimas 10», la nota del centro y quién habla (reproductor.habla). Mientras
    /// suena, la envolvente de la nota mueve el centro (movimiento.ponVoz).
    lazy var reproductor = ClubsReproductor(estado: self)

    init(grupo: ClubsGrupo, servidor: ClubsServidor, ventanilla: ClubsVentanilla) {
        self.grupo = grupo
        self.servidor = servidor
        self.ventanilla = ventanilla
    }

    var nuevas: Int { notas.filter { !$0.vista }.count }

    /// ¿Puedo poner algo? No con 5 seguidas mías hasta que otra persona ponga algo (ClubsGrabarReglas.puedePoner). La única
    /// pregunta de Clubs: la usan el botón de grabar, la foto y el texto (ClubsGrabarControl y ClubsGrabarVista).
    var puedoPoner: Bool { ClubsGrabarReglas.puedePoner(notas, yo: grupo.yo?.id) }

    @MainActor
    func cargar() async {
        do {
            notas = try await servidor.historias(grupo: grupo.id, desde: nil)
            moments = try await servidor.moments(grupo: grupo.id)
            // En el ejemplo, lo que compartiste desde Moments (la Puerta a Clubs) vive solo en tu teléfono (T5).
            if servidor.esEjemplo, let yo = grupo.yo?.id { moments += ClubsPuerta.compartida.moments(de: yo) }
            reunion = try await servidor.reunion(grupo: grupo.id)
        } catch let f as ClubsFallo {
            aviso = f.texto
        } catch {
            aviso = "No se pudo abrir el grupo."
        }
        cargando = false
    }

    // MARK: - La Capa privada (T12)

    /// Alguien (en la fase 1, tú) tomó una captura dentro del grupo: salió en negro (ClubsPrivado) y el grupo lo ve en sus
    /// historias, como mucho una vez por persona por minuto (S13), con un aviso corto por la Ventanilla. Lo llama ClubsPrivado
    /// de la pantalla del grupo, en el hilo principal. Nada de red: el aviso a todo el grupo es T15.
    func capturaron(ahora: Date = Date()) {
        guard let yo = grupo.yo, avisosCaptura.toca(yo.id, ahora: ahora) else { return }
        capturas.append(ClubsCaptura(id: "captura-\(yo.id)-\(Int(ahora.timeIntervalSince1970))", de: yo.id, creada: ahora))
        ventanilla.avisar(ClubsPrivadoReglas.lineaCaptura(nombre: yo.nombre, soyYo: true))
    }

    // MARK: - Los Moments de una persona (T5)

    /// Abre la hoja con sus Moments vigentes (si no compartió ninguno, no tiene circulito y no se abre).
    @MainActor
    func abrirMoments(_ p: ClubsPersona) {
        guard ClubsMomentsGrupoReglas.circulito(moments, de: p.id, ahora: Date()) != nil else { return }
        if let otra = momentsDe, otra.id != p.id { cerrarMoments() }   // los de la otra persona quedan vistos
        momentsDe = p
    }

    /// Cierra la hoja: sus vigentes quedan vistos (el circulito queda sin anillo, como el banco v2).
    @MainActor
    func cerrarMoments() {
        guard let p = momentsDe else { return }
        let R = ClubsMomentsGrupoReglas.self
        let ids = R.vistosAlCerrar(R.vigentes(moments, de: p.id, ahora: Date()))
        momentsDe = nil
        guard !ids.isEmpty else { return }
        moments = R.marcar(moments, vistos: ids)
        let srv = servidor, gid = grupo.id
        Task { for id in ids { try? await srv.marcarVisto(moment: id, grupo: gid) } }
    }
}
