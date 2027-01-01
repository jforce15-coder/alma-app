import AuthenticationServices
import LocalAuthentication
import Security
import SwiftUI
import UIKit
import WebKit

/// Lo que la página de inicio (hub.spacioam.com/alma/inicio.html) le pide a la app para entrar:
///   { accion: "estado" }                     → AlmaLogin.estado({ faceID, guardado })
///   { accion: "google" }                     → hoja segura de Safari con Google → AlmaLogin.google(cred)
///   { accion: "faceGuardar", email, llave }  → guarda la llave del login en el llavero, protegida con Face ID
///   { accion: "faceEntrar" }                 → pide Face ID y devuelve la llave → AlmaLogin.face(email, llave)
///   { accion: "faceBorrar" }                 (también borra la copia de la Llave del anillo)
///   Llave del anillo (LlaveAnillo.swift): con el anillo emparejado cerca, «faceEntrar» no pide Face ID y { accion: "estado",
///   entrar: true } (la pantalla de entrar) entra sola una vez por apertura → AlmaLogin.face(email, llave)
///   { accion: "escucha", que, on }          → «Inicio con escucha activa» → AlmaEscucha.evento({ activada, escuchando })
///   { accion: "calle", que }                → Modo calle (que: on · off · estado · ahora · calibrar · probar) (ModoCalle.swift) → AlmaCalle.evento({ activa, fase, … })
///   { accion: "avisos", que, tipo, nivel, por } → niveles de las notificaciones → AlmaAvisos.evento({ hablado, telefono })
///   { accion: "navegador", pos, abrir }      → (con abrir: true abre Google en el navegador)
///   { accion: "navegador", pos }             → Alma se llevó a una de las 8 posiciones: barra de búsqueda lista ("" = volvió al centro)
///   { accion: "atajos", que, nombre, on }   → Atajos permitidos (AtajosIOS.swift) → AlmaAtajos.evento({ lista, todos })
///   { accion: "bloqueo", que, on }          → Bloqueo de rastreadores y anuncios del navegador (que: estado · poner · medir) (Bloqueo.swift)
///                                              → AlmaBloqueo.evento({ on, listo, reglas, error, midiendo, medida })
///   { accion: "notif", que: "probarSiri" }  → «Probar con Siri» (NotifArmar.swift) → AlmaNotif.evento({ tipo: "prueba", ok, en, error })
///   { accion: "fotosContactos", numeros }   → la foto de los Contactos del iPhone solo de esos números (FotosContactosIOS.swift, Hub #567 T4) → AlmaFotosCt.evento({ permiso, fotos })
///   { accion: "joule", que, temp_c, minutos, receta } → el sous vide Joule original por Bluetooth (Joule.swift, alma/cocina.html):
///                                              estado · emparejar · iniciar (con la receta, si viene de una) · temperatura · tiempo ·
///                                              comida · parar · cerrar («Cerrar de todos modos», el paro forzado: solo tras la
///                                              pregunta «cierre_pregunta») · olvidar · soltar (para el otro aparato) · registro ·
///                                              mandarRegistro (al Hub, para Claude). Con el Joule en el otro aparato, lo que se toca
///                                              va como orden al dueño por el Hub (Joule.swift, «Un Joule, dos aparatos»)
///                                              → AlmaJoule.evento({ tipo, agua, paso, … }) · AlmaJoule.registro(lista)
///   { accion: "coccion", que }              → la cocción en curso del Joule para cualquier página (CoccionJoule.swift): estado · parar
///                                              (la alarma) → AlmaCoccion.evento(estado); y solo, cada vez que cambia (js/sa-nav.js lo
///                                              pone en AlmaJoule.estado y el evento «alma-coccion»). No prende el Bluetooth.
///   { accion: "transporte", que, minutos, on } → el Mandado de transporte (TransporteEnCurso.swift, Hub js/alma-transporte.js):
///                                              estado · llega_en (minutos) · recogido · cancelar · musica (on)
///                                              → AlmaTransporte.evento(estado); y solo, cada vez que cambia.
///   { accion: "contexto" }                  → Alma guía (Hub js/alma-guia.js, Decisión 121): el Contexto del momento
///                                              → AlmaGuia.contexto({ contexto, disponible }) al pedirlo y en cada cambio (ContextoMomento.swift)
///   { accion: "temporizador", que, reclamar } → los Temporizadores con Alma (Temporizadores.swift): sincronizar (con reclamar:
///                                              la página acaba de pedir uno por chat) · parar (la alarma) · estado
///                                              → AlmaTemporizador.evento({ lista, sonando }); y solo, cada vez que cambia (el halo).
///   { accion: "anilloBle" }                  → abre el Diagnóstico del anillo (Bluetooth) (DiagnosticoAnillo.swift)
///   { accion: "estabilizador" }              → abre el Explorador del estabilizador (DJI Osmo Mobile 3 por Bluetooth) (Estabilizador.swift);
///                                               desde el 11-dic-2026 el Hub abre Wearables con id "estabilizador" si la app dice estabWear
///   { accion: "dispositivos", id? }          → abre Wearables: el anillo, los lentes y los audífonos (Wearables.swift); con id, ese
///   { accion: "tarjetas" }                   → abre Tarjetas de clubes (TarjetasClub.swift)
///   { accion: "tarjetaAlma", que: "abrir" | "estado" } → «Tu tarjeta» (TarjetaTelefonoVista.swift) → AlmaTuTarjeta.evento(estado, sin el número)
///   { accion: "alice" }                      → abre el Modo Alice: traducción en vivo al oído (ModoAliceVista.swift, Hub #988)
///   { accion: "alice", que, destino? }       → el Modo Alice en línea, dentro del inicio (AliceEnLinea.swift; la app avisa
///                                              aliceEnLinea): encender · apagar · pausa · destino · estado · lista · ajustes
///                                              → AlmaAlice.evento({ tipo: estado | linea | oyendo | nivel, … })
///   { accion: "spotify" }                    → abre Spotify en la app: qué suena, pausa/sigue y cómo conectarlo (SpotifyVista.swift)
///   { accion: "vozId" }                      → abre Voice ID: la huella de voz que frena enviar, pagar o abrir puertas si no es tu voz (VozID.swift)
///   { accion: "miVoz" }                      → abre Mi voz: la primera grabación guiada y el Archivo de voz, solo en este aparato (MiVoz.swift)
///   { accion: "vocesLocales" }               → abre Voces locales: Kokoro o la voz del iPhone para Claudio y Maricarmen (VocesLocalesVista.swift)
///   { accion: "ordenar" }                    → abre Ordenar el teléfono: fotos y archivos por tipo y año, todo en el teléfono (OrdenarVista.swift)
///   { accion: "ordenar", que, … }            → la Carpeta de archivos (B · Ordenar todo): estado · todo · ritmo · fuentes… (OrdenarRitmo.swift)
///   { accion: "companero", on, otra }        → Modo compañero de este dispositivo y si la llamada está en el otro (Companero.swift);
///                                              con él encendido, la voz de la llamada del otro suena aquí (Retransmision.swift)
///   { accion: "modoVoz", que: "poner", modo } → Modo conversación o Modo instrucción (copia del ajuste del Hub; ModoVozReglas.swift);
///   { accion: "archivos", que: "nuevo" }      → entró un archivo en órbita: la ficha de la voz se pide otra vez (Alma ya lo sabe)
///   { accion: "rueda", que }                → la rueda de la roca (Hub #1209 T6, RuedaReglas.swift): que = alma · claudio · maricarmen ·
///                                              creator → la llamada directa (sin pasar por Alma) o el Modo Creator
///   { accion: "teclado" }                    → si hay un teclado físico (Teclado.swift) → AlmaEscritorio.teclado(on); la página decide el
///                                              Modo tableta o el Modo escritorio (modoDe, js/alma-escritorio.js) y la app le avisa cada cambio
///   { accion: "arranque", que: "listo", roca } → El arranque (ArranqueReglas.swift, Hub Decisión 103): el inicio se abrió y dice
///                                              dónde quedó su roca ({ x, y, d }); el portal se encoge hasta ella y se desvanece
///   { accion: "giro", que, cielo, color }    → el Giro sin cortes (GiroVista.swift): la página gira sola («sabe»), el color del cielo
///                                              de la fase («cielo») y «listo» (ya pintó su primer cuadro: la cubierta se va)
///   { accion: "gestos", que: "pantalla", on } → Gestos en la pantalla (Hub, Decisión 051): la página tiene una pantalla de niveles a la
///                                              vista (Tu equipo); con los gestos activos (el estabilizador) la app le pasa los puntos
///                                              de la mano en cada cuadro → SAGestos.mano(puntos | null, aspecto) (GestosMano.swift)
///   { accion: "prueba", que, texto, id }     → Prueba guiada (PruebaGuiada.swift, Hub #1063): hola · decir · escuchar · callar
///                                              → AlmaPruebaGuiada.evento({ tipo: hola | empieza | va | dicho | oido, id, texto })
///   { accion: "actividad", que, tipo, … }  → Actividades en vivo (IslaActividades.swift): que = poner · quitar · estado; tipo = moment ·
///                                              musica · jam · limpieza → AlmaActividad.evento({ habilitadas, activas, aviso })
///   { accion: "isla", hora, golpe }        → Los 4 en la isla (Hub js/alma-isla.js): hora false esconde la hora de iOS mientras la isla
///                                              crece con un aviso (solo iPhone, en el inicio: FranjaReglas.ocultaHora); true la vuelve a mostrar
///                                              { aparato: "?" }: la página cargó y pide la batería y la señal (IslaAparato →
///                                              AlmaIsla.aparato; Hub Decisión 157: la isla ancha del inicio las muestra adentro)
///   { accion: "camara", tipo, desde }      → la Cámara de Alma a pantalla completa (CamaraVista.swift). Con tipo "moments" y
///                                              desde { x, y, r, w, h } (mantener la Cámara de la Barra del inicio o deslizarla
///                                              hacia arriba; Hub Decisión 064), abre en Moments con el Morph: el botón se
///                                              convierte en el obturador (MorphCamaraReglas.swift). Sin eso, abre como siempre.
///   { accion: "clubs" }                    → Clubs a pantalla completa (Clubs/ClubsVista.swift con la Ventanilla de Alma,
///                                              Alma/ClubsEnAlma.swift; Hub Decisión 067)
///   { accion: "entretenimiento", servicio } → un cuadro de Entretenimiento (EntretenimientoReglas): xbox abre Xbox con Better
///                                              xCloud (XboxVista.swift); netflix, disneyplus y rightnow, su app (o la App Store o la web);
///                                              moments, Clubs; iptv dice qué falta
///   { accion: "archivar", tareas, resto }  → Archivar en la isla (Hub Decisión 061): un destello llegó a la isla de Los 4; el iPhone lo
///                                              siente con un toque suave por destello (Archivar.swift, ArchivarReglas)
/// Solo responde a páginas de hub.spacioam.com.
final class Puente: NSObject, WKScriptMessageHandler, ASWebAuthenticationPresentationContextProviding {
    static let nombre = "alma"
    /// La página a la vista (Navegador.atar). Al volver a una página del Hub (otra pestaña, el inicio), sabe si hay teclado.
    weak var web: WKWebView? { didSet { if web !== oldValue { responder(TecladoReglas.funcion, [Teclado.shared.conectado]) } } }
    private var sesionGoogle: ASWebAuthenticationSession?

    override init() {
        super.init()
        // El teclado del iPad se conecta o se quita: la página pasa al Modo escritorio o al Modo tableta (TecladoReglas.swift).
        _ = Teclado.shared
        NotificationCenter.default.addObserver(forName: Teclado.cambio, object: nil, queue: .main) { [weak self] n in
            self?.responder(TecladoReglas.funcion, [(n.object as? Bool) ?? Teclado.shared.conectado])
        }
        // La cocción del Joule cambió (CoccionJoule.swift): a la página que esté a la vista, sea cual sea.
        NotificationCenter.default.addObserver(forName: CoccionJoule.cambio, object: nil, queue: .main) { [weak self] n in
            guard let e = n.object as? [String: Any] else { return }
            self?.responder("AlmaCoccion.evento", [e], seguro: true)
        }
        // El Mandado de transporte cambió (TransporteEnCurso.swift): a la página que esté a la vista (la Pantalla del transporte).
        NotificationCenter.default.addObserver(forName: TransporteEnCurso.cambio, object: nil, queue: .main) { [weak self] n in
            guard let e = n.object as? [String: Any] else { return }
            self?.responder(TransporteReglas.funcionPagina, [e], seguro: true)
        }
        // Los Temporizadores con Alma cambiaron (Temporizadores.swift): a la página que esté a la vista, para el halo.
        NotificationCenter.default.addObserver(forName: Temporizadores.cambio, object: nil, queue: .main) { [weak self] n in
            guard let e = n.object as? [String: Any] else { return }
            self?.responder(TemporizadorReglas.funcionPagina, [e], seguro: true)
        }
        // Se guardó, se cambió o se quitó «Tu tarjeta», o cambiaron sus montos (TarjetaTelefono.swift, TarjetaMontos.swift): la fila de Ajustes, al día.
        NotificationCenter.default.addObserver(forName: TarjetaTelefono.cambio, object: nil, queue: .main) { [weak self] _ in
            self?.responder("AlmaTuTarjeta.evento", [TarjetaTelefonoReglas.paraPagina(TarjetaTelefono.shared.resumen, montos: TarjetaMontos.shared.delHub, ajena: TarjetaTelefono.shared.ajena)], seguro: true)
        }
        // El giro que Alma acaba de decir, para el Cuadrito de Alma expandida en el inicio (AlmaExpandida.swift; Hub Decisión 227).
        NotificationCenter.default.addObserver(forName: AlmaExpandida.paraPagina, object: nil, queue: .main) { [weak self] n in
            guard let e = n.object as? [String: Any] else { return }
            self?.responder(AlmaExpandidaReglas.funcionCuadrito, [e], seguro: true)
        }
        _ = Temporizadores.shared   // despierta: revisa los que terminaron y retoma el reloj
        // La isla con señal y batería (Hub Decisión 157): lo que cambia se manda a la página a la vista (AlmaIsla.aparato).
        NotificationCenter.default.addObserver(forName: IslaAparato.cambio, object: nil, queue: .main) { [weak self] n in
            guard let e = n.object as? [String: Any] else { return }
            self?.responder(IslaAparatoReglas.funcion, [e], seguro: true)
        }
        // Gestos con la mano (GestosMano.swift): mientras dura el pellizco la roca escucha (SANav.escuchar, la misma de «escuchando»)
        // y se mueve con tu voz (AlmaVozFuera, el canal de los avisos y del Modo instrucción).
        NotificationCenter.default.addObserver(forName: GestosMano.cambio, object: nil, queue: .main) { [weak self] n in
            self?.responder("SANav.escuchar", [(n.object as? Bool) ?? false], seguro: true)
        }
        NotificationCenter.default.addObserver(forName: GestosMano.nivelVoz, object: nil, queue: .main) { [weak self] n in
            self?.responder("AlmaVozFuera", [(n.object as? Double) ?? 0])
        }
        // Gestos en la pantalla: los 15 puntos de la mano (solo números, nunca la imagen) a la página, que decide con sus reglas.
        NotificationCenter.default.addObserver(forName: GestosMano.manoPantalla, object: nil, queue: .main) { [weak self] n in
            guard let o = n.object as? [String: Any] else { return }
            self?.responder("SAGestos.mano", [o["p"] ?? NSNull(), o["a"] ?? 0.75], seguro: true)
        }
    }

    func userContentController(_ uc: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.frameInfo.securityOrigin.host.lowercased() == "hub.spacioam.com",
              let d = m.body as? [String: Any], let accion = d["accion"] as? String else { return }
        switch accion {
        case "arranque":   // El arranque (ArranqueReglas.swift; Hub Decisión 103): el inicio se abrió y dice dónde quedó su roca
            // (en puntos de su página): el portal aterriza ahí, en el mismo lugar y del mismo tamaño. Solo la página principal.
            guard m.frameInfo.isMainFrame, d["que"] as? String == "listo", let r = ArranqueReglas.roca(d["roca"]),
                  let p = Puente.enPantalla(MorphCamaraReglas.Marco(x: r.x, y: r.y, w: r.d, h: r.d, r: r.d / 2), de: m.webView) else { break }
            Portal.shared.aterrizar(en: ArranqueReglas.Roca(x: p.x, y: p.y, d: r.d))
        case "aviso":   // Juan revisa la notificación que tocó (Hub js/sa-destino.js, SADestino.revisar; Decisión 150): la voz espera
            guard m.frameInfo.isMainFrame, d["que"] as? String == "revisando" else { return }
            ModoCalle.shared.revisando((d["on"] as? Bool) == true)
        case "giro":   // El Giro sin cortes (GiroReglas.swift, GiroVista.swift): { que: "sabe", cielo } · { que: "cielo", color } · { que: "listo" }
            GiroPagina.shared.recibir(d, de: m.webView)
        case "estado":
            responder("AlmaLogin.estado", [["faceID": Llavero.hayFaceID, "guardado": Llavero.hayGuardado]])
            // Llave del anillo (LlaveAnillo.swift): recién abierta con el anillo cerca, la pantalla de entrar (entrar: true)
            // entra sola, una vez por apertura; cualquier otro pedido de estado (Ajustes) gasta esa vez.
            if LlaveAnillo.encendidaGuardada,
               LlaveAnillo.shared.tomarEntradaSola(pantallaEntrar: m.frameInfo.isMainFrame && (d["entrar"] as? Bool) == true),
               let par = LlaveAnilloLlavero.login {
                responder("AlmaLogin.face", [par.email, par.llave])
            }
        case "google":
            google()
        case "faceGuardar":
            if let e = d["email"] as? String, let l = d["llave"] as? String {
                Llavero.guardar(email: e, llave: l)
                if LlaveAnillo.encendidaGuardada { LlaveAnillo.shared.guardoLogin(Llavero.Par(email: e, llave: l)) }
            }
        case "faceEntrar":
            // Con la llave del anillo encendida y el anillo emparejado cerca ahora: sin Face ID (LlaveAnilloReglas.llaveSinFaceID).
            // Solo la página principal: un marco de adentro (un banco de prueba) nunca recibe la llave sin Face ID.
            if m.frameInfo.isMainFrame, LlaveAnillo.encendidaGuardada, LlaveAnillo.shared.puedeSinFaceID, let par = LlaveAnilloLlavero.login {
                responder("AlmaLogin.face", [par.email, par.llave]); return
            }
            Llavero.leer { par in
                if let par { self.responder("AlmaLogin.face", [par.email, par.llave]) }
                else { self.responder("AlmaLogin.cancelado", [""]) }
            }
        case "faceBorrar":
            Llavero.borrar(); LlaveAnilloLlavero.borrarLogin()
        case "gestos":   // Gestos en la pantalla: la página avisa si tiene una pantalla de niveles a la vista (solo la página principal)
            guard m.frameInfo.isMainFrame, (d["que"] as? String) == "pantalla" else { return }
            GestosMano.shared.ponerPantalla((d["on"] as? Bool) ?? false)
        case TecladoReglas.accion:   // la página del inicio al cargar: ¿hay un teclado físico? (Modo tableta o Modo escritorio)
            responder(TecladoReglas.funcion, [Teclado.shared.conectado])
        case CompartirReglas.accion:   // Notas (Hub Decisión 148): el inicio pide lo que quedó de «Compartir»; solo la página principal
            guard m.frameInfo.isMainFrame else { return }
            NotasCompartidas.entregar(a: m.webView)
        case "anillo":   // las lecturas del anillo en la página de Health: la misma regla que Health, solo desde la página principal
            guard m.frameInfo.isMainFrame, SaludCuenta.puede else { return }
            anillo(d)
        case "joule":   // Ajustes → Cocina (alma/cocina.html): el Joule por Bluetooth; calienta agua, así que solo desde la página principal
            guard m.frameInfo.isMainFrame else { return }
            joule(d)
        case "coccion":   // la cocción en curso del Joule, desde cualquier página (js/sa-nav.js): sin crear el Joule ni prender el Bluetooth
            guard m.frameInfo.isMainFrame else { return }
            if (d["que"] as? String) == "parar" { CoccionJoule.shared.pararAlarma() }
            responder("AlmaCoccion.evento", [CoccionJoule.shared.estado], seguro: true)
        case "transporte":   // el Mandado de transporte desde la Pantalla del transporte (js/alma-transporte.js): solo la página principal
            guard m.frameInfo.isMainFrame else { return }
            let t = TransporteEnCurso.shared
            switch d["que"] as? String ?? "" {
            case "llega_en": if let n = TransporteReglas.minutos(d) { t.llegaEn(n) }
            case "recogido": t.recogido()
            case "cancelar": t.cancelar()
            case "musica": t.musica((d["on"] as? Bool) ?? true)
            default: break
            }
            responder(TransporteReglas.funcionPagina, [t.estado], seguro: true)
        case AlmaExpandidaReglas.accionPuente:   // Alma expandida en el inicio (Hub js/alma-expandida.js): el toquecito, la pantalla despierta y el brillo
            guard m.frameInfo.isMainFrame else { return }
            AlmaExpandida.shared.pagina(d)
        case "contexto":   // Alma guía en el inicio (Hub js/alma-guia.js): el Contexto del momento, calculado aquí y solo para la página
            guard m.frameInfo.isMainFrame else { return }
            let c = ContextoMomento.shared
            c.empezar { [weak self] d in self?.responder(ContextoReglas.funcionPagina, [d], seguro: true) }
            responder(ContextoReglas.funcionPagina, [c.estado], seguro: true)
        case TemporizadorReglas.accionPuente:   // Temporizadores con Alma, desde cualquier página (js/sa-nav.js, AlmaTemporizador)
            guard m.frameInfo.isMainFrame else { return }
            let t = Temporizadores.shared
            switch d["que"] as? String ?? "" {
            case "parar": t.pararAlarma()
            case "sincronizar": t.sincronizar(reclamar: TemporizadorReglas.reclamar(pagina: (d["reclamar"] as? Bool) == true, aparato: t.aparato))
            default: break
            }
            responder(TemporizadorReglas.funcionPagina, [t.estadoParaPagina()], seguro: true)
        case "dispositivos", "wearables":   // Ajustes → «Wearables» (Wearables.swift): pantalla nativa; con id abre uno directo
            NotificationCenter.default.post(name: .abrirWearables, object: d["id"] as? String)
        case "tarjetas":   // Ajustes → «Tarjetas de clubes» (TarjetasClub.swift): pantalla nativa, guardadas solo en este iPhone
            NotificationCenter.default.post(name: .abrirTarjetasClub, object: nil)
        case "tarjetaAlma":   // Ajustes → Tarjeta de Alma → «Tu tarjeta» (TarjetaTelefonoVista.swift, Hub Decisión 071): { que: "abrir" | "estado" }
            // → AlmaTuTarjeta.evento({ hay, ultimos4, vencida, ajena?, dia?, mes? }); solo la página principal, nunca un iframe
            guard m.frameInfo.isMainFrame else { return }
            if (d["que"] as? String) == "abrir", !TarjetaTelefono.shared.ajena { NotificationCenter.default.post(name: .abrirTarjetaTelefono, object: nil) }
            responder("AlmaTuTarjeta.evento", [TarjetaTelefonoReglas.paraPagina(TarjetaTelefono.shared.resumen, montos: TarjetaMontos.shared.delHub, ajena: TarjetaTelefono.shared.ajena)], seguro: true)
        case "alice":   // Ajustes → Voz y modos → «Modo Alice» (ModoAlice.swift, Hub #988): la traducción en vivo al oído, pantalla nativa
            let p = AliceReglas.pedidoWeb(d)
            if p == .pantalla { NotificationCenter.default.post(name: .abrirAlice, object: nil); return }
            // En línea (el inicio se vuelve Modo Alice): abre el micrófono, así que solo desde la página principal, nunca un iframe.
            guard !AliceReglas.soloMarcoPrincipal(p) || m.frameInfo.isMainFrame else { return }
            let al = AliceEnLinea.shared
            al.alEvento = { [weak self] e in self?.responder("AlmaAlice.evento", [e], seguro: true) }
            al.manejar(p)
        case "actividad":   // Actividades en vivo con la app cerrada (IslaActividades.swift): solo la página principal, nunca un iframe
            guard m.frameInfo.isMainFrame else { return }
            let ia = IslaActividades.shared
            ia.alEvento = { [weak self] e in self?.responder("AlmaActividad.evento", [e], seguro: true) }
            responder("AlmaActividad.evento", [ia.desdePagina(d)], seguro: true)
        case "archivar":   // Archivar en la isla (Hub Decisión 061): solo la página principal (el inicio), nunca un iframe
            guard m.frameInfo.isMainFrame else { return }
            Archivar.shared.recibir(d)
        case "isla":   // Los 4 en la isla (Hub js/alma-isla.js, Decisión 058): { hora: false } mientras la isla crece con un aviso en el iPhone; { hora: true } al recogerse
            // La Isla simulada (Hub Decisión 069): { golpe: "aviso" | "vuelve" } es el golpe háptico de cada morph (sin tocar la hora)
            if let g = AlmaEnIslaReglas.golpe(d["golpe"] as? String) {
                let gen = UIImpactFeedbackGenerator(style: g.firme ? .rigid : .soft)
                gen.impactOccurred(intensity: CGFloat(g.fuerza))
            }
            if let h = d["hora"] as? Bool { NotificationCenter.default.post(name: .islaHora, object: h) }
            if (d["tapada"] as? String) == "?", m.frameInfo.isMainFrame { NotificationCenter.default.post(name: .islaPreguntaTapada, object: nil) }   // Hub Decisión 142
            if (d["aparato"] as? String) == "?", m.frameInfo.isMainFrame { IslaAparato.shared.avisar(forzar: true) }   // la batería y la señal ya (Hub Decisión 157)
        case "sesiones":   // Los 4 → «Sesiones de los 4» (SesionesVista.swift): las cuatro pestañas de agente, pantalla nativa
            // toque = 1: los tocaron en la barra o en la isla; ContentView decide con Los4ToqueReglas.destino (quietos → la
            // Pregunta de Los 4). Sin toque (un botón «Sesiones» explícito), siempre sus pestañas.
            // que = "latir": la página acaba de mandarles un pedido; la app late ya y no abre nada.
            if d["que"] as? String == "latir" { SesionesAgentes.shared.refrescar(); return }
            let toque = (d["toque"] as? NSNumber)?.intValue == 1
            // texto: el ejemplo del banner de Los 4 (solo desde la página): llega escrito a la Pregunta, sin mandarse.
            var info: [String: Any]? = toque ? ["toque": true] : nil
            if toque, m.frameInfo.isMainFrame, let e = Los4ToqueReglas.ejemplo(d["texto"], pareceSecreto: Los4AyudaReglas.pareceSecreto) { info?["ejemplo"] = e }
            NotificationCenter.default.post(name: .abrirSesiones, object: nil, userInfo: info)
        case "spotify":   // Ajustes → Música → «Spotify en la app» (SpotifyVista.swift): qué suena, los mandos y cómo conectarlo
            NotificationCenter.default.post(name: .abrirSpotify, object: nil)
        case "ordenar":   // Ajustes → «Ordenar el teléfono» (OrdenarVista.swift): fotos y archivos; nada sale del teléfono.
                          // La Carpeta de archivos (B · Ordenar todo; CarpetaReglas, OrdenarRitmo): { que: "estado" | "todo" | "fotos" |
                          // "archivos" | "carpeta" | "revisar" | "ritmo", ritmo | "fuentes", fotos, archivos } → AlmaOrdenar.evento (solo números)
            let p = CarpetaReglas.pedido(d)
            Task { @MainActor [weak self] in
                let r = OrdenarRitmo.shared
                switch p {
                case .abrir: NotificationCenter.default.post(name: .abrirOrdenar, object: nil); return
                case .estado: break
                case .ritmo(let x): r.poner(ritmo: x)
                case .fuentes(let f, let a): r.poner(fotos: f, archivos: a)
                default: r.abrir(p)
                }
                let e = await r.estado()
                self?.responder("AlmaOrdenar.evento", [e])
            }
        case "camara":   // menú de Alma → «Cámara» y Ajustes → Tú → «Cámara y Moments» (CamaraVista.swift): la Cámara a pantalla completa
            // El Morph (Moments v3, T8; Hub Decisión 064): mantener la Cámara de la Barra del inicio o deslizarla hacia arriba
            // manda { tipo: "moments", desde: { x, y, r, w, h } } (el botón en puntos). La Cámara abre en Moments y, con un
            // «desde» bueno, el botón se convierte en el obturador; si falta o es raro, abre como siempre (MorphCamaraReglas).
            var morph: MorphCamaraReglas.Marco?
            if case .moments(let desde) = MorphCamaraReglas.pedido(d, principal: m.frameInfo.isMainFrame) {
                CamaraEnVivo.tipoAlAbrir = .moments
                morph = desde.flatMap { Puente.enPantalla($0, de: m.webView) }
                UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.8)   // el golpecito lo da la app al recibirlo
            }
            NotificationCenter.default.post(name: .abrirCamara, object: morph)
        case AprenderReglas.accion:   // Aprender piano (Hub js/aprender.js, Decisión 229): { que: "hola" | "adios" | "midi" | "despierta" | "pared" }
            if m.frameInfo.isMainFrame { Aprender.shared.recibir(d, de: m.webView) }
        case "clubs":   // menú de Alma → «Clubs» (Hub Decisión 067): el módulo Clubs a pantalla completa (Alma/ClubsEnAlma.swift)
            NotificationCenter.default.post(name: .abrirClubs, object: nil)
        case "entretenimiento":   // menú de Alma → «Entretenimiento» (Hub js/alma-tablero.js): un cuadro del bento (EntretenimientoReglas)
            // un título del buscador: ese enlace del servicio, en su app y, si no está, en Safari (EntretenimientoReglas.busqueda)
            if let u = EntretenimientoReglas.busqueda(d["servicio"] as? String ?? "", d["url"] as? String ?? "") {
                UIApplication.shared.open(u, options: [.universalLinksOnly: true]) { ok in if !ok { UIApplication.shared.open(u) } }
                break
            }
            switch EntretenimientoReglas.hacer(d["servicio"] as? String ?? "") {
            case .xbox: NotificationCenter.default.post(name: .abrirXbox, object: nil)
            case .moments: NotificationCenter.default.post(name: .abrirClubs, object: nil)
            case .abrir(let app, let siNo):
                UIApplication.shared.open(app, options: [.universalLinksOnly: true]) { ok in if !ok { UIApplication.shared.open(siNo) } }
            case .falta(let texto): Avisos.alerta(texto) {}
            case nil: break
            }
        case "vozId":   // Ajustes → Voz y modos → «Voice ID» (VozID.swift, Hub #2011): grabar o borrar la huella de voz
            NotificationCenter.default.post(name: .abrirVozID, object: nil)
        case "miVoz":   // Ajustes → Voz y modos → «Mi voz» (MiVoz.swift): la primera grabación guiada; la voz no sale del aparato
            guard m.frameInfo.isMainFrame else { return }   // solo la página, no un marco dentro de ella
            NotificationCenter.default.post(name: .abrirMiVoz, object: nil)
        case "vocesLocales":   // Ajustes → Voz y modos → «Voces locales» (VocesLocalesVista.swift): Kokoro o el iPhone para Claudio y Maricarmen
            NotificationCenter.default.post(name: .abrirVocesLocales, object: nil)
        case "anilloBle":   // Ajustes → Alma con el anillo → «Diagnóstico del anillo (Bluetooth)» (DiagnosticoAnillo.swift): pantalla nativa, con la misma regla que Health
            guard m.frameInfo.isMainFrame, SaludCuenta.puede else { return }
            NotificationCenter.default.post(name: .abrirDiagnosticoAnillo, object: nil)
        case "estabilizador":   // el Hub de antes (Ajustes → Diagnóstico); ahora vive en Wearables → Estabilizador → Avanzado (Estabilizador.swift): pantalla nativa; el Hub solo la muestra al principal
            NotificationCenter.default.post(name: .abrirEstabilizador, object: nil)
        case "conferencia":   // Ajustes → «Modo conferencia» (Conferencia.swift): { que: "on" | "off" | "estado" } · { que: "mudo", on }
            let c = Conferencia.shared
            c.alEvento = { [weak self] e in self?.responder("AlmaConf.evento", [e]) }
            switch d["que"] as? String ?? "" {
            case "on": if m.frameInfo.isMainFrame { c.poner(true) }   // el micrófono y lo que se dijo, solo la página principal
            case "off": c.poner(false)
            case "vivo": if m.frameInfo.isMainFrame { c.verVivo = (d["on"] as? Bool) ?? false }   // el panel de las notas: manda la transcripción mientras está abierto
            case "mudo": c.silenciar((d["on"] as? Bool) ?? false)   // el botón del micrófono: deja de oír sin apagar el modo
            case "musica": UserDefaults.standard.set((d["on"] as? Bool) ?? false, forKey: AudioCalle.claveConferencia)   // «Bajar la música cuando Alma hable»
            default: break
            }
            responder("AlmaConf.evento", [c.resumen])
        case "escucha":   // Inicio con escucha activa (EscuchaInicio.swift): { que: "pagina", on } · { que: "activar", on } · { que: "estado" }
            let e = EscuchaInicio.shared
            e.alEvento = { [weak self] x in self?.responder("AlmaEscucha.evento", [x]) }
            switch d["que"] as? String ?? "" { case "pagina": e.poner(pagina: (d["on"] as? Bool) ?? false); case "activar": e.activar((d["on"] as? Bool) ?? true); default: break }
            responder("AlmaEscucha.evento", [e.resumen])
        case "calle":   // Modo calle (ModoCalle.swift): { que: "on" | "off" | "estado" } · { que: "ahora" } (el botón del caminante: escucha ya,
                        // sin «Alma») · { que: "calibrar", linea, umbral, puntaje } · { que: "probar", on }
            let m = ModoCalle.shared
            m.alEvento = { [weak self] e in self?.responder("AlmaCalle.evento", [e]) }
            m.alNivel = { [weak self] v in self?.responder("AlmaVozFuera", [v]) }   // la voz del aviso mueve la roca (Hub #1308, js/sa-nav.js)
            switch d["que"] as? String ?? "" {
            case "on": m.poner(true)    // Ajustes → «Modo calle encendido»: queda guardado (EstadoCalle)
            case "off": m.poner(false)  // apaga de verdad: detector, micrófono, audio de fondo y el aviso que se está diciendo
            case "ahora": m.escucharAhora()
            case "probar": m.probar((d["on"] as? Bool) ?? false)   // «Probar el Modo calle»: el estado y la fuerza del detector cada segundo
            case "musica": UserDefaults.standard.set((d["on"] as? Bool) ?? true, forKey: AudioCalle.claveCalle)   // «Bajar la música cuando Alma hable» (AudioCalle)
            case "calibrar": m.calibrar(linea: d["linea"] as? String, umbral: (d["umbral"] as? NSNumber)?.doubleValue, puntaje: (d["puntaje"] as? NSNumber)?.doubleValue)
            default: m.retomarAlAbrir()   // «estado» al cargar la página: si Juan lo dejó encendido, vuelve; si no, queda apagado
            }
            responder("AlmaCalle.evento", [m.resumen])
        case "modoVoz":   // Modo conversación o Modo instrucción (Hub apps-script/vozmodo.js; ModoVozReglas.swift): { que: "poner", modo } · { que: "estado" }
            // El ajuste vive en el Hub; aquí queda una copia para el Modo calle, la conferencia y el Modo Inicio.
            if (d["que"] as? String) == "poner" { UserDefaults.standard.set(ModoVozReglas.desde(d["modo"]).rawValue, forKey: ModoVozReglas.clave) }
            responder("AlmaModoVoz.evento", [["modo": ModoCalle.modoVoz.rawValue]])
        case "avisos":   // Ajustes → «Notificaciones habladas» y «Notificaciones del teléfono» (NivelAvisos, ModoCalle.swift):
            // { que: "poner", tipo: "hablado" | "telefono", nivel: 0…3, por: "1h" | "4h" | "manana" } · { que: "estado" }
            if (d["que"] as? String) == "poner", let t = d["tipo"] as? String, let n = d["nivel"] as? NSNumber {
                NivelAvisos.poner(t, nivel: n.intValue, por: d["por"] as? String ?? "4h")
            }
            responder("AlmaAvisos.evento", [NivelAvisos.resumen])
        case "companero":   // Modo compañero (alma/inicio.html): { on, otra, sonido, tel } → una sola llamada (UnaLlamada, ColaVivo.swift)
            Companero.shared.pagina(on: (d["on"] as? Bool) ?? false, otra: d["otra"] as? String ?? "", tel: (d["tel"] as? Bool) ?? false)   // tel: el iPhone está activo (una voz a la vez)
            // Una sola voz (Juan, 19-nov-2026): la voz del otro suena aquí solo con «Sonido de la llamada aquí» (Hub #727)
            Retransmision.shared.poner(companero: (d["on"] as? Bool) ?? false, sonido: (d["sonido"] as? Bool) ?? false)
            Retransmision.shared.alCerca = { [weak self] e in self?.responder("AlmaCompanero.cerca", [e]) }   // y lo que se ve, al momento (19-nov-2026)
        case "voz":
            guard m.frameInfo.isMainFrame else { return }   // la llamada solo desde la página principal, nunca desde un iframe (revisión de seguridad, Hub #1209 T6)
            voz(d)
        case "prueba":   // Prueba guiada (Hub #1063, PruebaGuiada.swift): la voz local dice cada paso y escucha «funcionó», «no» o «algo raro»
            let pg = PruebaGuiada.shared
            pg.alEvento = { [weak self] e in self?.responder("AlmaPruebaGuiada.evento", [e]) }
            pg.alNivel = { [weak self] v in self?.responder("AlmaVozFuera", [v]) }   // la voz del paso mueve la roca de la prueba (Hub #1411)
            pg.manejar(d)
        case "rueda":   // la rueda de la roca (Hub #1209 T6): lo que elegiste se abre directo
            guard m.frameInfo.isMainFrame else { return }   // nunca desde un iframe: una página de afuera no puede taparla y abrir el micrófono
            let v = VozNativa.shared
            v.alEvento = { [weak self] e in self?.responder("AlmaVoz.evento", [e]) }   // como «voz»: la llamada se ve en esta página
            Puente.rueda(d["que"])
        case "archivos":   // un archivo nuevo en órbita (Hub archivosorbita.js): la próxima llamada lleva la ficha con él
            if d["que"] as? String == "nuevo" { VozNativa.shared.fichaVieja() }
        case "navegador":   // llevaste a Alma hacia un lado en el inicio: se abre el navegador con la búsqueda lista
            // Con abrir: true (el icono del navegador): se abre Google de una vez. En el iPad la barra sola no llegaba a
            // tomar el teclado y se cerraba: el icono «no hacía nada» (Juan, 7-dic-2026); con pestañas, ContentView lo manda a nav.abrirNavegador().
            if (d["abrir"] as? Bool) == true { NotificationCenter.default.post(name: .modoNavegador, object: "abrir") }
            else { NotificationCenter.default.post(name: .modoNavegador, object: d["pos"] as? String ?? "") }
        case "atajos":   // Ajustes → «Atajos permitidos» (AtajosIOS.swift): { que: "estado" | "agregar" | "quitar" | "todos", nombre, on }
            switch d["que"] as? String ?? "" {
            case "agregar": AtajosPermitidos.agregar(d["nombre"] as? String ?? "")
            case "quitar": AtajosPermitidos.quitar(d["nombre"] as? String ?? "")
            case "todos": AtajosPermitidos.ponerTodos((d["on"] as? Bool) ?? false)
            default: break
            }
            responder("AlmaAtajos.evento", [AtajosPermitidos.resumen])
        case "bloqueo":   // Ajustes → Voz y modos → «Navegador de Alma» (Bloqueo.swift): { que: "estado" | "poner" | "medir", on }
            let b = Bloqueo.shared
            switch d["que"] as? String ?? "" {
            case "poner": b.poner((d["on"] as? Bool) ?? true)
            case "medir": b.medir { [weak self] in self?.responder("AlmaBloqueo.evento", [Bloqueo.shared.estado]) }
            default: break
            }
            responder("AlmaBloqueo.evento", [b.estado])   // al momento y, si todavía se prepara, otra vez al estar lista
            if !b.listo { b.cuandoListo { [weak self] in self?.responder("AlmaBloqueo.evento", [Bloqueo.shared.estado]) } }
        case "notif":   // Ajustes → Notificaciones → «Probar con Siri»: a los 15 s, como mensaje de Alma, para oír si Siri la anuncia
            guard (d["que"] as? String) == "probarSiri" else { return }
            Notificaciones.shared.probarSiri { [weak self] ok, error in
                self?.responder("AlmaNotif.evento", [["tipo": "prueba", "ok": ok, "en": Int(AjustesNotif.pruebaEn), "error": error ?? ""]])
            }
        case "fotosContactos":   // la bandeja del Hub: los números sin foto → la foto del contacto que coincide (FotosContactosIOS.swift, Hub #567 T4)
            FotosContactosLector.shared.buscar(d["numeros"] as? [Any] ?? []) { [weak self] r in self?.responder("AlmaFotosCt.evento", [r]) }
        case "health":   // Health es nativo (Health/SaludVista.swift): se abre encima de la página
            guard m.frameInfo.isMainFrame, SaludCuenta.puede else { return }   // Health es solo de Juan, también en la app; como camara_salud: solo la página principal
            NotificationCenter.default.post(name: .abrirSalud, object: nil)
            responder("AlmaHealth.abierto", [true])
        case "camara_salud":   // La cámara baja a Health dentro del inicio (Health/EscenaSalud.swift): { meta: 0 | 1 | 2, banda, lado } · { que: "carga" }
            guard m.frameInfo.isMainFrame, SaludCuenta.puede else { return }
            if d["que"] as? String == "carga" { EscenaSalud.shared.corta(); return }
            EscenaSalud.shared.avisa = { [weak self] t in self?.responder("AlmaSaludEscena.tramo", [t], seguro: true) }
            EscenaSalud.shared.avisaCorte = { [weak self] in self?.responder("AlmaSaludEscena.corta", [true], seguro: true) }
            if !EscenaSalud.shared.pedir(d["meta"], banda: d["banda"], lado: d["lado"]) { responder("AlmaSaludEscena.no", [true], seguro: true) }
        case "salud":
            guard m.frameInfo.isMainFrame, SaludCuenta.puede else { responder("AlmaSalud.datos", [["permiso": false]]); return }   // como camara_salud: solo la página principal
            Salud.shared.manejar(d["que"] as? String ?? "leer") { [weak self] datos in self?.responder("AlmaSalud.datos", [datos]) }
        default: break
        }
    }

    /// El botón que mandó la página (en puntos de su ventana, MorphCamaraReglas.desde), en puntos de la pantalla, o nil si no
    /// se puede saber dónde está o no cabe entero en ella (sin Morph: la Cámara abre como siempre). La página mide desde la
    /// esquina de lo que se ve de ella: con la página bajo la hora (sin «viewport-fit=cover»), eso empieza donde termina el
    /// margen que el sistema le pone a su vista.
    static func enPantalla(_ b: MorphCamaraReglas.Marco, de web: WKWebView?) -> MorphCamaraReglas.Marco? {
        guard let web, let ventana = web.window else { return nil }
        let s = web.scrollView
        guard MorphCamaraReglas.sinZoom(Double(s.zoomScale)) else { return nil }
        let margen = CGPoint(x: s.adjustedContentInset.left - s.contentInset.left, y: s.adjustedContentInset.top - s.contentInset.top)
        let p = web.convert(CGPoint(x: CGFloat(b.x) + margen.x, y: CGFloat(b.y) + margen.y), to: nil)
        var c = b
        c.x = Double(p.x)
        c.y = Double(p.y)
        return MorphCamaraReglas.cabe(c, ancho: Double(ventana.bounds.width), alto: Double(ventana.bounds.height)) ? c : nil
    }

    /// La rueda de la roca (Hub #1209 T6, RuedaReglas.swift), de las páginas del Hub («alma») y de la roca del navegador
    /// («almaRoca», RocaNavegador.swift): Alma abre la llamada de siempre; Claudio y Maricarmen, su llamada directa sin pasar
    /// por Alma; Creator, el Modo Creator. Mover no llega (lo hace la roca). En una llamada no se abre otra.
    static func rueda(_ que: Any?) {
        guard let d = RuedaReglas.destino(que) else { return }
        let v = VozNativa.shared
        switch RuedaReglas.accion(d, estado: v.estado.rawValue) {
        case .creator: NotificationCenter.default.post(name: .abrirCreator, object: nil)
        case .llamada(.alma): v.hablarDesdePantalla()
        case .llamada(.claudio): v.hablarConClaudioDesdeRueda()
        case .llamada(.maricarmen): v.hablarConMaricarmen()
        case .llamada(.creator): NotificationCenter.default.post(name: .abrirCreator, object: nil)
        case .nada: break
        }
    }

    /// El anillo por Bluetooth (Anillo.swift): { accion: "anillo", que: "estado" | "buscar" | "elegir" | "olvidar" | "comando" | "registro", … }
    /// Lo que llega del anillo va a la página como AlmaAnillo.evento({ tipo, … }).
    private func anillo(_ d: [String: Any]) {
        let a = Anillo.shared
        a.alEvento = { [weak self] e in if SaludCuenta.puede { self?.responder("AlmaAnillo.evento", [e]) } }
        switch d["que"] as? String ?? "" {
        case "buscar": a.buscar()
        case "elegir": if let id = d["id"] as? String { a.elegir(id) }
        case "olvidar": a.olvidar()
        case "comando": a.comando(d["nombre"] as? String ?? "", d)
        case "registro": responder("AlmaAnillo.registro", [a.tomarRegistro()])
        default: var e = a.estado; e["tipo"] = "estado"; responder("AlmaAnillo.evento", [e])
        }
    }

    /// El sous vide Joule (Joule.swift): { accion: "joule", que: "estado" | "emparejar" | "iniciar" | "temperatura" | "tiempo" |
    /// "comida" | "parar" | "cerrar" | "esperar" | "olvidar" | "soltar" | "registro" | "mandarRegistro", temp_c, minutos, receta }. Lo que pasa va a la página como AlmaJoule.evento({ tipo, … }).
    private func joule(_ d: [String: Any]) {
        let j = Joule.shared
        // seguro: tras Iniciar la página pasa al inicio, que no tiene AlmaJoule.evento (los datos del feed siguen llegando).
        j.alEvento = { [weak self] e in self?.responder("AlmaJoule.evento", [e], seguro: true) }
        j.vistaCocina()   // la cocina está abierta: con el Joule en el otro aparato, el estado del Hub va cada 2 s
        let temp = (d["temp_c"] as? NSNumber)?.doubleValue
        let minutos = (d["minutos"] as? NSNumber)?.intValue
        switch d["que"] as? String ?? "" {
        case "emparejar", "buscar": j.emparejar()
        case "iniciar": j.iniciar(tempC: temp ?? 56, minutos: minutos ?? 60, receta: d["receta"] as? String)
        case "temperatura": if let t = temp { j.temperatura(t) }
        case "tiempo": j.tiempo(minutos: minutos ?? 60)
        case "comida": j.comida()
        case "parar": j.parar()
        case "cerrar": j.cerrarForzado()   // «Cerrar de todos modos» (el paro forzado): solo vale tras la pregunta «cierre_pregunta»; lo decide la persona
        case "esperar": j.esperarCierre()  // «Esperar» en esa pregunta: «cerrar» deja de valer hasta que se pregunte otra vez
        case "olvidar": j.olvidar()
        case "registro": responder("AlmaJoule.registro", [j.tomarRegistro()])
        case "soltar": j.soltar()   // «Soltar el Joule»: el dueño desconecta para que el otro aparato lo tome
        case "mandarRegistro": j.mandarRegistro(motivo: "boton")   // «Mandar el registro a Claude» → AlmaJoule.evento({ tipo: "registro_enviado", ok, mensaje })
        default: j.pedirEstado()
        }
    }

    /// Alma con el teléfono bloqueado (VozNativa.swift): { accion: "voz", que: "configurar" | "anillo" | "alternar" | "hablar" | "colgar" | "texto" | "mudo" | "solotexto" | "silencio" | "personalidad" | "tarjeta" | "claudioPanel" | "estado" | "salir", … }
    /// Lo que pasa (estado, lo que dices, lo que responde Alma) va a la página como AlmaVoz.evento({ tipo, … }).
    private func voz(_ d: [String: Any]) {
        let v = VozNativa.shared
        v.alEvento = { [weak self] e in self?.responder("AlmaVoz.evento", [e]) }
        switch d["que"] as? String ?? "" {
        case "configurar":
            if let u = d["url"] as? String, let t = d["token"] as? String, let s = d["sesion"] as? String { v.configurar(url: u, token: t, sesion: s) }
        case "salir": let salud = SaludCuenta.quien; LoDeHoy.shared.salir(); SaludCuenta.cambio(desde: salud); MundosGuardados.cambioLaCuenta(); Task { @MainActor in ProgresoPedidos.shared.salir() }   // cerrar sesión (Hub alma/inicio.html): lo de hoy guardado se borra (Decisión 173) y la copia del Progreso también (Decisión 195)
        case "anillo": v.ponerModoAnillo((d["on"] as? Bool) ?? false)
        case "alternar": v.alternar()
        case "hablar":   // la roca del inicio abre la conversación; la de la Cocina también, con lo que se ve (Hub js/alma-cocina.js)
            // La llamada en silencio (Juan, 18-dic-2026; SoloTextoReglas.silencio): Alma oye y ejecuta, su voz no suena
            if (d["silencio"] as? Bool) == true {
                if SoloTextoReglas.disponible(estado: v.estado.rawValue) { v.ponerSoloTexto(.silencio) } else { v.silencioAlEmpezar = true }
            }
            v.hablarDesdePantalla()
            v.contextoPagina(d["contexto"], quedarse: (d["quedarse"] as? Bool) ?? false)
        case "contexto":   // la Cocina cambió de pantalla o volvió con la llamada abierta: Alma lo sabe y la pantalla de la llamada se baja
            v.contextoPagina(d["texto"], quedarse: (d["quedarse"] as? Bool) ?? false)
        case "colgar": v.colgar()
        case "texto": v.escribir(d["texto"] as? String ?? "")
        case "mudo": v.silenciar((d["on"] as? Bool) ?? false, motivo: d["motivo"] as? String ?? "")   // motivo: qué lo pausó (Hub #1550)
        case "sinvoz": v.sinVoz((d["on"] as? Bool) ?? false)   // modo chat: Alma oye pero no habla
        case "silencio": v.ponerSoloTexto(SoloTextoReglas.pedidoSilencio(d, ahora: v.modoTexto))   // En silencio ⇄ con voz dentro de la llamada (Juan, 18-dic-2026)
        case "solotexto": v.ponerSoloTexto(SoloTextoReglas.pedido(d, ahora: v.modoTexto))   // Solo texto (Juan, 2-dic-2026): la voz calla y Alma no escucha; sin «on», alterna
        case "sonido": v.sonar(d["n"] as? String ?? ""); return   // la señal de la voz de las páginas (alma-voz.js) y los Sonidos de Alma de las páginas (SonidosReglas)
        // Coro «Alma está trabajando» de la voz de las páginas (alma-voz.js): la página dice a qué volumen y en cuánto tiempo.
        case "coro": CoroPagina.shared.poner((d["v"] as? NSNumber)?.floatValue ?? 0, en: (d["t"] as? NSNumber)?.doubleValue ?? 0.4, cancion: (d["c"] as? NSNumber)?.intValue); return
        // Medidor de personalidad (#410): Juan cambió el Modo Weebo en la hoja de la llamada; Alma se entera en la misma llamada.
        case "personalidad": v.ajustarWeebo(modo: d["modo"] as? String ?? "auto", nivel: (d["nivel"] as? NSNumber)?.intValue ?? 1)
        // Tarjeta de la llamada (#446 T2): lo que Juan toca en la tarjeta de la roca del inicio (alma/inicio.html)
        case "tarjeta": v.tarjetaAccion(d["hacer"] as? String ?? ""); return
        // Panel de Claudio (Hub #550): Juan respondió una pregunta tocando una opción del panel en la roca del inicio
        case "claudioPanel": v.panelClaudio(d); return
        default: break
        }
        responder("AlmaVoz.evento", [v.resumen])
    }

    /// Google no deja entrar dentro de un visor: la hoja segura de Safari va directo a elegir la cuenta de Google.
    /// Google vuelve a hub.spacioam.com/alma/google.html, que la devuelve al instante con alma://google?cred=…
    private func google() {
        var c = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        c.queryItems = [
            URLQueryItem(name: "client_id", value: "946315464909-i0uptgcvbpqnspnjp5a0o4a7dnpi0ngi.apps.googleusercontent.com"),
            URLQueryItem(name: "response_type", value: "id_token"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "prompt", value: "select_account"),
            URLQueryItem(name: "redirect_uri", value: "https://hub.spacioam.com/alma/google.html"),
            URLQueryItem(name: "nonce", value: UUID().uuidString)
        ]
        let u = c.url!
        let s = ASWebAuthenticationSession(url: u, callbackURLScheme: "alma") { [weak self] url, error in
            DispatchQueue.main.async {
                self?.sesionGoogle = nil
                let q = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems }
                if let cred = q?.first(where: { $0.name == "cred" })?.value, !cred.isEmpty {
                    self?.responder("AlmaLogin.google", [cred])
                } else {
                    let cancelo = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
                    self?.responder("AlmaLogin.cancelado", [cancelo ? "" : "No pudimos entrar con Google. Intenta de nuevo o usa tu correo."])
                }
            }
        }
        s.presentationContextProvider = self
        s.prefersEphemeralWebBrowserSession = false
        sesionGoogle = s
        if !s.start() { responder("AlmaLogin.cancelado", ["No pudimos abrir Google."]) }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        web?.window ?? UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }

    /// Llama a una función de la página con argumentos en JSON (nada de texto armado a mano). `seguro`: dentro de try/catch
    /// (un error de la página no se vuelve un error de la app).
    private func responder(_ funcion: String, _ args: [Any], seguro: Bool = false) {
        guard let data = try? JSONSerialization.data(withJSONObject: args), let json = String(data: data, encoding: .utf8) else { return }
        let llamada = "window.\(funcion.split(separator: ".").first ?? "") && \(funcion).apply(null, \(json))"
        let js = seguro ? "try { " + llamada + " } catch (e) {}" : llamada
        DispatchQueue.main.async {
            // Solo a páginas del Hub: si el Navegador ya pasó a otra página, lo de la llamada (lo que dices y lo que responde) no le llega.
            guard let w = self.web, RuedaReglas.esHub(w.url) else { return }
            w.evaluateJavaScript(js)
        }
    }
}

/// La llave de «Entrar con Face ID»: en el llavero de este equipo, solo se lee después de pasar Face ID
/// (si cambian las caras registradas, se invalida sola).
enum Llavero {
    private static let base: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.spacioam.alma.faceid",
        kSecAttrAccount as String: "login"
    ]
    struct Par: Codable { let email: String; let llave: String }

    static var hayFaceID: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) }

    /// ¿Hay una llave guardada? Sin pedir Face ID: si existe, el llavero responde «necesita autenticación».
    static var hayGuardado: Bool {
        let c = LAContext(); c.interactionNotAllowed = true
        var q = base; q[kSecUseAuthenticationContext as String] = c; q[kSecReturnData as String] = false
        let s = SecItemCopyMatching(q as CFDictionary, nil)
        return s == errSecSuccess || s == errSecInteractionNotAllowed
    }

    static func guardar(email: String, llave: String) {
        guard hayFaceID, let datos = try? JSONEncoder().encode(Par(email: email, llave: llave)),
              let ac = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, nil) else { return }
        borrar()
        var q = base; q[kSecValueData as String] = datos; q[kSecAttrAccessControl as String] = ac
        SecItemAdd(q as CFDictionary, nil)
    }

    static func leer(motivo: String = "Entrar a Alma", _ fin: @escaping (Par?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let c = LAContext(); c.localizedReason = motivo
            var q = base; q[kSecUseAuthenticationContext as String] = c; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
            var r: CFTypeRef?
            let s = SecItemCopyMatching(q as CFDictionary, &r)
            let par = s == errSecSuccess ? (r as? Data).flatMap { try? JSONDecoder().decode(Par.self, from: $0) } : nil
            DispatchQueue.main.async { fin(par) }
        }
    }

    static func borrar() { SecItemDelete(base as CFDictionary) }
}

/// WKUserContentController retiene a quien recibe los mensajes: este intermediario evita que el visor nunca se libere.
final class PuenteDebil: NSObject, WKScriptMessageHandler {
    weak var destino: WKScriptMessageHandler?
    init(_ d: WKScriptMessageHandler) { destino = d }
    func userContentController(_ uc: WKUserContentController, didReceive m: WKScriptMessage) { destino?.userContentController(uc, didReceive: m) }
}

extension Notification.Name {
    /// La página de inicio pide esconder (false) o mostrar (true) la hora de iOS: Los 4 en la isla (FranjaReglas.ocultaHora).
    static let islaHora = Notification.Name("alma.isla.hora")
    /// La página del inicio cargó y pregunta si está tapada (Hub Decisión 142): IslaTapada le vuelve a decir el valor actual.
    static let islaPreguntaTapada = Notification.Name("alma.isla.preguntaTapada")
}

/// Las pantallas de la app que tapan el inicio y no viven en ContentView (Progreso, el Xbox): cada una se anota al abrirse y
/// se borra al cerrarse (Hub Decisión 142). Una sola fuente de verdad junto con las de ContentView (FranjaReglas.encima).
final class PantallasEncima: ObservableObject {
    static let shared = PantallasEncima()
    @Published private(set) var otras: Set<String> = []
    func poner(_ quien: String, _ abierta: Bool) {
        if abierta { otras.insert(quien) } else { otras.remove(quien) }
    }
}

/// La isla de la página, tapada (Puente «isla», Hub Decisión 142: docs/decisiones/142-o-los-4-o-el-texto.md): mientras una
/// pantalla de la app (una hoja, una pantalla de vidrio) está encima del inicio, la página apaga su isla y Los 4 (si no, se
/// veían borrosos por el vidrio o atrás con la hoja, con la hora de iOS encima); al cerrarse, vuelven y la página manda la
/// hora otra vez. Sin sondeo: cambia con lo que la app presenta (propias, de ContentView, y PantallasEncima) y se vuelve a
/// mandar cuando la página del inicio carga y lo pregunta ({ accion: "isla", tapada: "?" }).
/// Con el inicio vivo (alma-app #434, Hub Decisión 138), nav.web es la vista de ENCIMA y el inicio estacionado vive en
/// inicioVivo: por eso ContentView pasa nav.webDelInicio (inicioVivo ?? web), no nav.web.
struct IslaTapada: ViewModifier {
    let web: WKWebView
    let enInicio: Bool
    let propias: [Bool]
    @ObservedObject private var encima = PantallasEncima.shared
    @State private var dicha: Bool?

    private var tapada: Bool { FranjaReglas.tapada(presentada: FranjaReglas.encima(propias: propias, otras: encima.otras), enInicio: enInicio) }

    func body(content: Content) -> some View {
        content
            .onChange(of: tapada) { _, t in decir(t) }
            .onReceive(NotificationCenter.default.publisher(for: .islaPreguntaTapada)) { _ in decir(tapada, otraVez: true) }
    }

    private func decir(_ t: Bool, otraVez: Bool = false) {
        guard otraVez || t != dicha else { return }
        dicha = t
        web.evaluateJavaScript(FranjaReglas.jsTapada(t), completionHandler: nil)
    }
}
