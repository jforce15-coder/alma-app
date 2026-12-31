import Foundation

/// EL GRUPO DE EJEMPLO (fase 1 de Clubs; Hub Decisión 067, supuesto S2 del spec): el grupo «Boxeo de los martes» del banco v2
/// que Juan aprobó, con sus 18 personas dibujadas y sus nombres inventados, sus notas, sus Moments y la reunión que acordaron.
/// Vive solo en el teléfono, en memoria: nada va a la red. Lo que grabes en él va a una carpeta privada, protegida y fuera de
/// iCloud (carpetaLista) y se borra al salir de Clubs (cerrar). Nada de personas reales: la prueba (Pruebas/ClubsModelo) revisa que
/// todo nombre esté en nombresInventados y que no haya correos ni teléfonos.
/// Lo de adentro es sincrónico (…Ahora) y se prueba solo; lo de ClubsServidor lo envuelve.
final class ClubsServidorEjemplo: ClubsServidor {
    static let grupoId = "ejemplo-boxeo"
    static let nombreGrupo = "Boxeo de los martes"
    /// Todos los nombres que pueden salir en el ejemplo (inventados, del banco v2).
    static let nombresInventados: Set<String> = [
        "Tomás", "Lucía", "Emilio", "Abril", "Tú", "Nico", "Vera", "Santi", "Marta", "Joel", "Iván", "Paula", "Hugo", "Elsa",
        "Teo", "Noa", "Dani", "Lola", "Mara", "Gael", "Inés"
    ]

    let esEjemplo = true
    private(set) var grupo: ClubsGrupo
    private(set) var notas: [ClubsNota]
    private(set) var listaMoments: [ClubsMoment]
    private(set) var laReunion: ClubsReunion?
    /// La Carpeta del grupo (T18): lo del banco de la carpeta (9 fotos del grupo, 8 compartidas, 9 archivos) y lo que subas.
    private(set) var piezas: [ClubsPieza] = []
    /// Personas inventadas que pueden entrar al grupo (el «Simular › Entra alguien nuevo» del banco).
    let porEntrar: [ClubsPersona]
    let resumenLineas: [String]
    /// Donde queda lo que grabas en el ejemplo (protegida y fuera de iCloud); se borra al cerrar.
    let carpeta: URL
    /// La carpeta es la de fábrica (Application Support/Clubs/Ejemplo), no la de una prueba.
    private let deFabrica: Bool
    private var cuenta = 0
    private var simuladas = 0

    init(ahora: Date = Date(), carpeta: URL? = nil) {
        self.carpeta = carpeta ?? ClubsDisco.raiz.appendingPathComponent("Ejemplo", isDirectory: true)
        deFabrica = carpeta == nil
        let entro = ahora.addingTimeInterval(-30 * 86400)
        let personas = Self.semillas.map { $0.persona(entro: entro) }
        grupo = ClubsGrupo(id: Self.grupoId, nombre: Self.nombreGrupo, anfitrion: "tomas", personas: personas, esEjemplo: true,
                           version: ClubsModelo.version)
        porEntrar = Self.nuevos.map { $0.persona(entro: ahora) }
        notas = Self.notasSemilla.enumerated().map { i, n in n.nota(numero: i + 1, ahora: ahora) }
        listaMoments = Self.momentsSemilla.enumerated().map { i, m in
            ClubsMoment(id: String(format: "m%02d", i + 1), de: m.de, titulo: m.titulo, creado: ahora.addingTimeInterval(-m.horas * 3600),
                        dibujo: m.dibujo, archivo: nil, visto: m.visto)
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: ClubsReunionReglas.zonaDeFabrica) ?? TimeZone.current
        let martes = cal.nextDate(after: ahora, matching: DateComponents(hour: 19, minute: 0, weekday: 3), matchingPolicy: .nextTime)
        laReunion = ClubsReunion(titulo: "Entrenamiento de boxeo", lugar: "Gimnasio del parque",
                                 cuando: martes ?? ahora.addingTimeInterval(2 * 86400), zona: ClubsReunionReglas.zonaDeFabrica)
        resumenLineas = [
            "Entrenan el martes a las 7:00 pm, en el gimnasio del parque.",
            "Van Tomás, Lucía, Emilio, Abril y Santi. Faltan Nico y Vera.",
            "Lucía lleva el saco nuevo, Vera las vendas y Emilio el agua.",
            "Tomás, Lucía, Abril, Paula y Hugo tienen Moments que no has visto."
        ]
        piezas = Self.carpetaSemilla(ahora: ahora)
    }

    // MARK: - Lo de adentro (sincrónico, se prueba solo)

    func fichasAhora() -> [ClubsFicha] { [ClubsFicha(grupo: grupo, nuevas: notas.filter { !$0.vista }.count)] }

    func historiasAhora(desde: Date?) -> [ClubsNota] {
        let todas = notas.sorted { $0.creada < $1.creada }
        guard let d = desde else { return todas }
        return todas.filter { $0.creada > d }
    }

    /// Mi nota entra al grupo como mía, ya oída, con un id nuevo y nunca más larga que el tope de grabar.
    func mandarAhora(_ nota: ClubsNota, ahora: Date = Date()) -> ClubsNota {
        cuenta += 1
        var n = nota
        n.id = "yo-\(cuenta)"
        n.de = grupo.yo?.id ?? "tu"
        n.creada = ahora
        n.duracion = min(ClubsGrabarReglas.tope, max(0, n.duracion))
        n.vista = true
        notas.append(n)
        return n
    }

    func borrarAhora(_ id: String) throws {
        guard let i = notas.firstIndex(where: { $0.id == id }) else { throw ClubsFallo.noExiste }
        let yo = grupo.yo
        guard notas[i].de == yo?.id || yo?.esAnfitrion == true else { throw ClubsFallo.noTeToca }
        notas.remove(at: i)
    }

    func marcarOidasAhora(_ ids: [String]) {
        for i in notas.indices where ids.contains(notas[i].id) { notas[i].vista = true }
    }

    func marcarVistoAhora(_ id: String) {
        for i in listaMoments.indices where listaMoments[i].id == id { listaMoments[i].visto = true }
    }

    /// «Simular › Entra alguien nuevo» (solo el ejemplo, como el banco): la siguiente persona inventada de porEntrar entra
    /// ahora al grupo. nil cuando ya entraron todas.
    @discardableResult
    func entrarAhora(ahora: Date = Date()) -> ClubsPersona? {
        guard var p = porEntrar.first(where: { q in !grupo.personas.contains { $0.id == q.id } }) else { return nil }
        p.entro = ahora
        grupo.personas.append(p)
        return p
    }

    /// «Simular › Habla alguien callado» (solo el ejemplo): una nota de voz nueva de esa persona, sin oír, con su envolvente.
    @discardableResult
    func hablaAhora(_ id: String, ahora: Date = Date()) -> ClubsNota? {
        guard grupo.persona(id) != nil else { return nil }
        simuladas += 1
        let texto = Self.callados[(simuladas - 1) % Self.callados.count]
        let dur = Self.duracion(texto)
        let n = ClubsNota(id: "sim-\(simuladas)", de: id, tipo: .voz, creada: ahora, duracion: dur,
                          envolvente: Self.envolvente(duracion: dur, semilla: 100 + simuladas), texto: texto, archivo: nil,
                          dibujo: nil, vista: false)
        notas.append(n)
        return n
    }

    /// La carpeta privada para lo que grabes en el ejemplo (Application Support/Clubs/Ejemplo), creada, con protección
    /// completa y fuera de la copia de iCloud (ClubsDisco, T12).
    func carpetaLista() throws -> URL {
        try ClubsDisco.preparar(carpeta)
        return carpeta
    }

    // MARK: - La Carpeta del grupo (T18)

    func carpetaAhora() -> [ClubsPieza] { ClubsCarpetaReglas.ordenadas(piezas) }

    /// Mi pieza entra como mía, con un id nuevo; sus datos van a la carpeta privada (se borran al salir del ejemplo).
    func subirAhora(_ pieza: ClubsPieza, datos: Data?, ahora: Date = Date()) throws -> ClubsPieza {
        cuenta += 1
        var p = pieza
        p.id = "pieza-yo-\(cuenta)"
        p.de = grupo.yo?.id ?? "tu"
        p.fecha = ahora
        if let d = datos {
            let dir = try carpetaLista().appendingPathComponent("Carpeta", isDirectory: true)
            try ClubsDisco.preparar(dir)
            let ext = (pieza.nombre as NSString).pathExtension
            let u = dir.appendingPathComponent(ext.isEmpty ? p.id : p.id + "." + ext)
            #if os(iOS)
            try d.write(to: u, options: [.atomic, .completeFileProtection])
            #else
            try d.write(to: u, options: [.atomic])
            #endif
            p.archivo = u.path
            p.bytes = Int64(d.count)
        }
        piezas.append(p)
        return p
    }

    /// Borra una pieza: la mía, o cualquiera si soy el anfitrión.
    func borrarPiezaAhora(_ id: String) throws {
        guard let i = piezas.firstIndex(where: { $0.id == id }) else { throw ClubsFallo.noExiste }
        let yo = grupo.yo
        guard piezas[i].de == yo?.id || yo?.esAnfitrion == true else { throw ClubsFallo.noTeToca }
        if let a = piezas[i].archivo { try? FileManager.default.removeItem(atPath: a) }
        piezas.remove(at: i)
    }

    // MARK: - ClubsServidor

    func carpeta(grupo id: String) async throws -> [ClubsPieza] {
        try revisar(id)
        return carpetaAhora()
    }

    func subir(pieza: ClubsPieza, datos: Data?, grupo id: String) async throws -> ClubsPieza {
        try revisar(id)
        return try subirAhora(pieza, datos: datos)
    }

    func borrar(pieza: String, grupo id: String) async throws {
        try revisar(id)
        try borrarPiezaAhora(pieza)
    }

    func grupos() async throws -> [ClubsFicha] { fichasAhora() }

    func historias(grupo id: String, desde: Date?) async throws -> [ClubsNota] {
        try revisar(id)
        return historiasAhora(desde: desde)
    }

    func mandar(nota: ClubsNota, grupo id: String) async throws -> ClubsNota {
        try revisar(id)
        return mandarAhora(nota)
    }

    func borrar(nota: String, grupo id: String) async throws {
        try revisar(id)
        try borrarAhora(nota)
    }

    func marcarOidas(_ ids: [String], grupo id: String) async throws {
        try revisar(id)
        marcarOidasAhora(ids)
    }

    func moments(grupo id: String) async throws -> [ClubsMoment] {
        try revisar(id)
        return listaMoments
    }

    func marcarVisto(moment: String, grupo id: String) async throws {
        try revisar(id)
        marcarVistoAhora(moment)
    }

    func reunion(grupo id: String) async throws -> ClubsReunion? {
        try revisar(id)
        return laReunion
    }

    func invitar(grupo: String) async throws -> URL { throw ClubsFallo.soloConServidor }
    func unirse(enlace: URL) async throws -> ClubsGrupo { throw ClubsFallo.soloConServidor }
    func salir(grupo: String, borrarLoMio: Bool) async throws { throw ClubsFallo.soloConServidor }

    func sacar(persona: String, grupo id: String) async throws {
        try revisar(id)
        throw grupo.yo?.esAnfitrion == true ? ClubsFallo.soloConServidor : ClubsFallo.noTeToca
    }

    func resumen(grupo id: String, desde: Date?) async throws -> ClubsResumen {
        try revisar(id)
        return ClubsResumen(lineas: resumenLineas, reunion: laReunion)
    }

    // MARK: - Descubre

    func descubre() async throws -> [ClubsClub] { Self.clubsEjemplo }

    func pedirEntrar(club: String) async throws { try pedirEntrarAhora(club: club) }

    /// Pedir entrar en el ejemplo: entrar a un club de verdad necesita el servidor (fase 2).
    func pedirEntrarAhora(club: String) throws {
        guard Self.clubsEjemplo.contains(where: { $0.id == club }) else { throw ClubsFallo.noExiste }
        throw ClubsFallo.soloConServidor
    }

    /// Los clubes de ejemplo de Descubre: inventados, sin personas ni datos de nadie (Pruebas/ClubsDescubre lo revisa).
    static let clubsEjemplo: [ClubsClub] = [
        ClubsClub(id: "ej-correr-rio", nombre: "Correr por el río", categoria: .bodySkills, lema: "Diez kilómetros los domingos, a tu ritmo.", personas: 42, notasSemana: 31, lugar: "Al aire libre", esEjemplo: true),
        ClubsClub(id: "ej-boxeo-abierto", nombre: "Boxeo abierto", categoria: .bodySkills, lema: "Guantes, cuerda y técnica para empezar.", personas: 18, notasSemana: 12, lugar: "Gimnasio", esEjemplo: true),
        ClubsClub(id: "ej-yoga-temprano", nombre: "Yoga temprano", categoria: .bodySkills, lema: "Media hora antes del trabajo.", personas: 27, notasSemana: 9, lugar: "En línea", esEjemplo: true),
        ClubsClub(id: "ej-escalar", nombre: "Escalada en bloque", categoria: .bodySkills, lema: "Rutas nuevas cada semana.", personas: 15, notasSemana: 6, lugar: nil, esEjemplo: true),
        ClubsClub(id: "ej-conciertos", nombre: "Conciertos chicos", categoria: .moments, lema: "Salas pequeñas, música en vivo.", personas: 64, notasSemana: 40, lugar: "En la ciudad", esEjemplo: true),
        ClubsClub(id: "ej-cine-jueves", nombre: "Cine de los jueves", categoria: .moments, lema: "Una película y una charla después.", personas: 23, notasSemana: 14, lugar: nil, esEjemplo: true),
        ClubsClub(id: "ej-ferias", nombre: "Ferias y mercados", categoria: .moments, lema: "Lo que se arma cada fin de semana.", personas: 38, notasSemana: 11, lugar: nil, esEjemplo: true),
        ClubsClub(id: "ej-jam-domingo", nombre: "Jam del domingo", categoria: .musica, lema: "Trae tu instrumento o tu voz.", personas: 21, notasSemana: 19, lugar: nil, esEjemplo: true),
        ClubsClub(id: "ej-vinilos", nombre: "Vinilos y café", categoria: .musica, lema: "Un disco por semana, de lado A a lado B.", personas: 33, notasSemana: 8, lugar: nil, esEjemplo: true),
        ClubsClub(id: "ej-pan-casa", nombre: "Pan en casa", categoria: .cocina, lema: "Masa madre sin miedo.", personas: 51, notasSemana: 22, lugar: "En línea", esEjemplo: true),
        ClubsClub(id: "ej-mesa-larga", nombre: "Mesa larga", categoria: .cocina, lema: "Cada quien trae un plato.", personas: 17, notasSemana: 7, lugar: nil, esEjemplo: true),
        ClubsClub(id: "ej-anfitriones", nombre: "Anfitriones de renta corta", categoria: .negocio, lema: "Limpieza, reseñas y precios del día.", personas: 46, notasSemana: 25, lugar: "En línea", esEjemplo: true),
        ClubsClub(id: "ej-diseno", nombre: "Diseño y oficio", categoria: .negocio, lema: "Muestra lo que haces, pide opinión.", personas: 29, notasSemana: 10, lugar: nil, esEjemplo: true)
    ]

    func cerrar() {
        try? FileManager.default.removeItem(at: carpeta)
        // La carpeta de antes de T12 (Application Support/ClubsEjemplo), por si quedó algo de una versión anterior.
        if deFabrica { try? FileManager.default.removeItem(at: ClubsDisco.raiz.deletingLastPathComponent().appendingPathComponent("ClubsEjemplo")) }
    }

    private func revisar(_ id: String) throws {
        guard id == grupo.id else { throw ClubsFallo.noExiste }
    }

    // MARK: - Los datos inventados (del banco v2)

    private struct Semilla {
        let id: String, nombre: String
        let piel: UInt32, pelo: UInt32, ropa: UInt32, fondo: UInt32
        let peinado: ClubsCara.Peinado
        var anfitrion = false
        var yo = false

        func persona(entro: Date) -> ClubsPersona {
            ClubsPersona(id: id, nombre: nombre, color: ropa,
                         cara: ClubsCara(piel: piel, pelo: pelo, ropa: ropa, fondo: fondo, peinado: peinado),
                         entro: entro, esAnfitrion: anfitrion, soyYo: yo)
        }
    }

    private static let semillas: [Semilla] = [
        Semilla(id: "tomas", nombre: "Tomás", piel: 0xC68F6E, pelo: 0x3E3F3F, ropa: 0x3E3F3F, fondo: 0xE6D3C5, peinado: .barba, anfitrion: true),
        Semilla(id: "lucia", nombre: "Lucía", piel: 0xF0CFB4, pelo: 0x5A4034, ropa: 0xE9826A, fondo: 0xEFDCCB, peinado: .largo),
        Semilla(id: "emilio", nombre: "Emilio", piel: 0xA8704F, pelo: 0x2E2C2B, ropa: 0xF5F3F0, fondo: 0xD8D4CE, peinado: .rizos),
        Semilla(id: "abril", nombre: "Abril", piel: 0xE0B091, pelo: 0x2E2C2B, ropa: 0x6F6867, fondo: 0xE3C9B8, peinado: .mono),
        Semilla(id: "tu", nombre: "Tú", piel: 0xE0B091, pelo: 0x5A4034, ropa: 0x3E3F3F, fondo: 0xF5F3F0, peinado: .corto, yo: true),
        Semilla(id: "nico", nombre: "Nico", piel: 0xF0CFB4, pelo: 0xB08A5E, ropa: 0x938B8A, fondo: 0xEAD9C6, peinado: .gorra),
        Semilla(id: "vera", nombre: "Vera", piel: 0x8A5A3F, pelo: 0x2E2C2B, ropa: 0xF5F3F0, fondo: 0xD9C2B4, peinado: .rizos),
        Semilla(id: "santi", nombre: "Santi", piel: 0xC68F6E, pelo: 0x6F6867, ropa: 0xE9826A, fondo: 0xCFC6BD, peinado: .corto),
        Semilla(id: "marta", nombre: "Marta", piel: 0xF0CFB4, pelo: 0x8A5A3F, ropa: 0x8FA5C8, fondo: 0xE6D8CB, peinado: .largo),
        Semilla(id: "joel", nombre: "Joel", piel: 0x8A5A3F, pelo: 0x2E2C2B, ropa: 0xE3A47F, fondo: 0xDCD3C9, peinado: .corto),
        Semilla(id: "ivan", nombre: "Iván", piel: 0xE0B091, pelo: 0x3E3F3F, ropa: 0x5F7BA8, fondo: 0xE9DED2, peinado: .barba),
        Semilla(id: "paula", nombre: "Paula", piel: 0xC68F6E, pelo: 0x2E2C2B, ropa: 0xD99AA0, fondo: 0xEFDCCB, peinado: .mono),
        Semilla(id: "hugo", nombre: "Hugo", piel: 0xA8704F, pelo: 0x2E2C2B, ropa: 0xF5F3F0, fondo: 0xCFC6BD, peinado: .rizos),
        Semilla(id: "elsa", nombre: "Elsa", piel: 0xE0B091, pelo: 0x5A4034, ropa: 0x6F6867, fondo: 0xE6D3C5, peinado: .mono),
        Semilla(id: "teo", nombre: "Teo", piel: 0xE0B091, pelo: 0x6F6867, ropa: 0x938B8A, fondo: 0xEAD9C6, peinado: .corto),
        Semilla(id: "noa", nombre: "Noa", piel: 0xF0CFB4, pelo: 0x8A5A3F, ropa: 0xE9826A, fondo: 0xD8D4CE, peinado: .rizos),
        Semilla(id: "dani", nombre: "Dani", piel: 0xC68F6E, pelo: 0x3E3F3F, ropa: 0x938B8A, fondo: 0xEAD9C6, peinado: .gorra),
        Semilla(id: "lola", nombre: "Lola", piel: 0x8A5A3F, pelo: 0x2E2C2B, ropa: 0xF5F3F0, fondo: 0xE3C9B8, peinado: .largo)
    ]

    private static let nuevos: [Semilla] = [
        Semilla(id: "mara", nombre: "Mara", piel: 0xE0B091, pelo: 0xB08A5E, ropa: 0x8FB38C, fondo: 0xEFDCCB, peinado: .largo),
        Semilla(id: "gael", nombre: "Gael", piel: 0xA8704F, pelo: 0x2E2C2B, ropa: 0xC9705E, fondo: 0xDCD3C9, peinado: .corto),
        Semilla(id: "ines", nombre: "Inés", piel: 0xF0CFB4, pelo: 0x3E3F3F, ropa: 0xA9A4CC, fondo: 0xE6D3C5, peinado: .mono)
    ]

    private struct NotaSemilla {
        let de: String
        let minutos: Double
        let tipo: ClubsTipoNota
        let texto: String
        var dibujo: String? = nil
        var vista = true

        func nota(numero: Int, ahora: Date) -> ClubsNota {
            let dur = tipo.suena ? ClubsServidorEjemplo.duracion(texto) : 0
            return ClubsNota(id: String(format: "n%02d", numero), de: de, tipo: tipo, creada: ahora.addingTimeInterval(-minutos * 60),
                             duracion: dur, envolvente: tipo.suena ? ClubsServidorEjemplo.envolvente(duracion: dur, semilla: numero) : [],
                             texto: texto, archivo: nil, dibujo: dibujo, vista: vista)
        }
    }

    private static let notasSemilla: [NotaSemilla] = [
        NotaSemilla(de: "paula", minutos: 8000, tipo: .video, texto: "Hola a todos. Soy nueva en el boxeo y me encantaría aprender con ustedes."),
        NotaSemilla(de: "ivan", minutos: 7000, tipo: .video, texto: "Bienvenidos al grupo. Aquí nos ponemos de acuerdo para entrenar cada semana."),
        NotaSemilla(de: "joel", minutos: 6000, tipo: .voz, texto: "¿Alguien tiene vendas de sobra? Las mías ya no aguantan otro entrenamiento."),
        NotaSemilla(de: "marta", minutos: 5000, tipo: .video, texto: "Esta semana no puedo, pero el próximo martes cuenten conmigo."),
        NotaSemilla(de: "tomas", minutos: 4400, tipo: .video, texto: "Buenas. ¿Quién se apunta a entrenar esta semana? Yo puedo casi todos los días."),
        NotaSemilla(de: "lucia", minutos: 4300, tipo: .video, texto: "Yo sí. Ya me llegó el saco nuevo, lo llevo para que lo probemos todos."),
        NotaSemilla(de: "lucia", minutos: 4200, tipo: .moment, texto: "El saco nuevo", dibujo: "saco"),
        NotaSemilla(de: "emilio", minutos: 1500, tipo: .voz, texto: "Cuenten conmigo. Solo díganme la hora y ahí estoy, con los guantes listos."),
        NotaSemilla(de: "nico", minutos: 1400, tipo: .foto, texto: "Mis guantes, ya secos", dibujo: "guantes"),
        NotaSemilla(de: "vera", minutos: 1300, tipo: .texto, texto: "Yo llevo las vendas."),
        NotaSemilla(de: "abril", minutos: 300, tipo: .video, texto: "Yo puedo martes o jueves, después de las seis. Antes salgo tarde del trabajo.", vista: false),
        NotaSemilla(de: "santi", minutos: 180, tipo: .voz, texto: "El martes me queda perfecto. ¿En el gimnasio del parque, como la otra vez?", vista: false),
        NotaSemilla(de: "santi", minutos: 175, tipo: .foto, texto: "Así está el gimnasio hoy", dibujo: "gimnasio", vista: false),
        NotaSemilla(de: "tomas", minutos: 120, tipo: .video, texto: "Entonces queda así: martes a las siete, en el gimnasio del parque. ¡Nos vemos!", vista: false),
        NotaSemilla(de: "emilio", minutos: 40, tipo: .voz, texto: "Listo, ahí estaré. Llevo agua para todos y una cuerda extra.", vista: false)
    ]

    /// Lo que dice alguien callado cuando habla (el «Simular» del banco).
    static let callados = [
        "Hola a todos. Yo también voy el martes, llevo mis guantes nuevos.",
        "¿Hay lugar para uno más? Llevo a un amigo que quiere empezar.",
        "Yo llego a las siete y cuarto, salgo del trabajo un poco tarde."
    ]

    private static let momentsSemilla: [(de: String, dibujo: String, titulo: String, horas: Double, visto: Bool)] = [
        ("tomas", "gimnasio", "Así quedó el gimnasio", 3, false), ("tomas", "guantes", "Guantes para prestar", 2, false),
        ("lucia", "saco", "El saco nuevo, colgado", 6, false), ("lucia", "botella", "Lista para el martes", 1, false),
        ("abril", "cuerda", "Calentando con la cuerda", 5, false), ("nico", "guantes", "Mis guantes, ya secos", 20, true),
        ("paula", "corre", "Corrida de la mañana", 4, false), ("marta", "pesas", "Pesas antes del trabajo", 20, true),
        ("hugo", "sombra", "Mi sombra de hoy", 2, false), ("teo", "botella", "Agua y a dormir", 20, true)
    ]

    /// Cuánto dura una nota dicha en voz alta (unas 2,6 palabras por segundo), nunca más que el tope de grabar.
    static func duracion(_ texto: String) -> Double {
        let palabras = texto.split(separator: " ").count
        return min(ClubsGrabarReglas.tope, max(1.2, Double(palabras) * 0.38 + 0.6))
    }

    /// Una envolvente inventada pero con forma de voz: unas 4 sílabas por segundo, frases que suben y bajan, entra y sale suave.
    static func envolvente(duracion: Double, semilla: Int) -> [Float] {
        let porSegundo = Double(ClubsModelo.envolventePorSegundo)
        let n = max(0, Int((duracion * porSegundo).rounded()))
        let s = Double(semilla)
        var e: [Float] = []
        e.reserveCapacity(n)
        for k in 0..<n {
            let t = Double(k) / porSegundo
            let silaba = 0.5 + 0.5 * sin(t * 2 * Double.pi * 4.2 + s)
            let frase = 0.75 + 0.25 * sin(t * 2 * Double.pi * 0.45 + s * 0.7)
            let entra = min(1, t / 0.15)
            let sale = min(1, max(0, duracion - t) / 0.25)
            let nivel = min(1, max(0, 0.12 + 0.78 * silaba * frase)) * entra * sale
            e.append(Float(nivel))
        }
        return e
    }
}

// MARK: - La carpeta dibujada del ejemplo (la del banco de la carpeta; todo inventado)

extension ClubsServidorEjemplo {
    /// Cómo contestaría Ordenar (la Ventanilla dentro de Alma) por cada pieza dibujada.
    private static func foto(_ caras: Int, _ cat: String, _ nombre: String, palabras: Int = 0, captura: Bool = false) -> ClubsClase {
        ClubsClase(tipo: .foto, caras: caras, palabras: palabras, captura: captura, categoria: cat, nombreCategoria: nombre)
    }

    private static func archivo(_ cat: String, _ nombre: String) -> ClubsClase {
        ClubsClase(tipo: .archivo, caras: 0, palabras: 0, captura: false, categoria: cat, nombreCategoria: nombre)
    }

    static func carpetaSemilla(ahora: Date) -> [ClubsPieza] {
        func p(_ id: String, _ de: String, _ c: ClubsClase, _ nombre: String, kb: Int64, dias: Double, dibujo: String? = nil,
               gente: [String]? = nil) -> ClubsPieza {
            ClubsPieza(id: id, de: de, clase: c, nombre: nombre, bytes: kb * 1000, fecha: ahora.addingTimeInterval(-dias * 86400 - 3600),
                       archivo: nil, dibujo: dibujo, gente: gente, movidaAMano: false)
        }
        let per = foto(1, "personas", "Personas y familia")
        func g(_ n: Int) -> ClubsClase { var c = per; c.caras = n; return c }
        return [
            p("g1", "tomas", g(5), "Después del martes", kb: 2400, dias: 1, dibujo: "gim", gente: ["tomas", "lucia", "emilio", "abril", "santi"]),
            p("g2", "lucia", g(2), "Sparring", kb: 2100, dias: 2, dibujo: "ring", gente: ["lucia", "abril"]),
            p("g3", "abril", g(3), "Corrida del domingo", kb: 2600, dias: 4, dibujo: "parque", gente: ["abril", "nico", "paula"]),
            p("g4", "lucia", g(4), "Cena de fin de mes", kb: 2300, dias: 6, dibujo: "noche", gente: ["lucia", "tomas", "marta", "joel"]),
            p("g5", "nico", g(3), "Selfie en el ring", kb: 1900, dias: 9, dibujo: "ring", gente: ["nico", "emilio", "vera"]),
            p("g6", "tomas", g(4), "Primer torneo", kb: 2800, dias: 24, dibujo: "gim", gente: ["tomas", "ivan", "santi", "lucia"]),
            p("g7", "paula", g(2), "Calentando", kb: 2000, dias: 30, dibujo: "parque", gente: ["paula", "marta"]),
            p("g8", "lucia", g(5), "Cumple de Abril", kb: 3100, dias: 45, dibujo: "casa", gente: ["abril", "lucia", "tomas", "hugo", "elsa"]),
            p("g9", "emilio", g(2), "Primera clase", kb: 1700, dias: 120, dibujo: "gim", gente: ["emilio", "santi"]),
            p("s1", "lucia", foto(0, "otros", "Otros"), "El saco nuevo", kb: 1500, dias: 3, dibujo: "saco"),
            p("s2", "nico", foto(0, "otros", "Otros"), "Guantes para prestar", kb: 1400, dias: 5, dibujo: "guantes"),
            p("s3", "tomas", foto(0, "casa", "Casa y diseño"), "Así quedó el gimnasio", kb: 1800, dias: 8, dibujo: "gimnasio"),
            p("s4", "abril", foto(0, "capturas", "Capturas", palabras: 12, captura: true), "Captura del horario", kb: 400, dias: 2, dibujo: "horario"),
            p("s5", "tomas", foto(0, "documentos", "Documentos", palabras: 20), "Precios de la cafetería", kb: 900, dias: 12, dibujo: "menu"),
            p("s6", "paula", foto(0, "comida", "Comida"), "Batido de después", kb: 1300, dias: 7, dibujo: "batido"),
            p("s7", "marta", foto(0, "paisajes", "Paisajes"), "Saliendo del parque", kb: 1600, dias: 20, dibujo: "atardecer"),
            p("s8", "nico", foto(0, "otros", "Otros"), "Pesas nuevas", kb: 1200, dias: 40, dibujo: "pesas"),
            p("f1", "tomas", archivo("documentos", "Documentos"), "Reglamento del torneo.pdf", kb: 820, dias: 3),
            p("f2", "lucia", archivo("facturas", "Facturas"), "Factura guantes nuevos.pdf", kb: 140, dias: 5),
            p("f3", "tomas", archivo("hojas", "Hojas de cálculo"), "Horario de diciembre.xlsx", kb: 36, dias: 2),
            p("f4", "abril", archivo("documentos", "Documentos"), "Rutina de 4 semanas.pdf", kb: 410, dias: 10),
            p("f5", "tomas", archivo("contratos", "Contratos"), "Contrato del local.pdf", kb: 1240, dias: 380),
            p("f6", "nico", archivo("audio", "Audio"), "Música para calentar.m4a", kb: 5300, dias: 15),
            p("f7", "emilio", archivo("facturas", "Facturas"), "Recibo inscripción torneo.pdf", kb: 95, dias: 22),
            p("f8", "paula", archivo("documentos", "Documentos"), "Plan de comidas.docx", kb: 64, dias: 33),
            p("f9", "lucia", archivo("documentos", "Documentos"), "Lista para el viaje.pdf", kb: 52, dias: 60)
        ]
    }
}
