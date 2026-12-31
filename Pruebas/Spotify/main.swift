// Pruebas de Spotify en la app (Alma/SpotifyReglas.swift, Juan, 24-nov-2026): configuración, estado, cuándo conectar y la
// decisión de pausar o retomar la música.
//   swiftc Alma/AudioCalle.swift Alma/SesionAudioReglas.swift Alma/SpotifyReglas.swift Pruebas/Spotify/main.swift -o /tmp/spotify && /tmp/spotify
// Las corre el robot en cada PR (testflight.yml, «Probar Spotify en la app»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias S = SpotifyReglas
let t0 = Date(timeIntervalSince1970: 1_000_000)
func en(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }
let id = "0123456789abcdef0123456789abcdef"

// MARK: - Configuración (nada inventado)

revisa(S.clientIDFabrica.isEmpty, "el Client ID de fábrica va vacío hasta que Juan registre la app")
revisa(S.clientIDValido(id) == id, "32 hexadecimales: sirve")
revisa(S.clientIDValido("  " + id.uppercased() + "\n") == id, "con espacios o en mayúsculas: se limpia")
revisa(S.clientIDValido("123") == nil, "corto: no sirve")
revisa(S.clientIDValido(String(repeating: "z", count: 32)) == nil, "con letras que no son hexadecimales: no sirve")
revisa(S.clientIDValido(nil) == nil, "sin nada: no hay")
revisa(S.clientID(pegado: nil, hub: id) == id, "sin pegar nada: el del Hub")
revisa(S.clientID(pegado: "ffffffffffffffffffffffffffffffff", hub: id) == "ffffffffffffffffffffffffffffffff", "el que pegó Juan manda")
revisa(S.clientID(pegado: "mal", hub: id) == id, "lo pegado no sirve: el del Hub")
revisa(S.clientID(pegado: nil, hub: nil) == nil, "sin Client ID: la app sigue sin Spotify, como antes")
revisa(S.redirect == "alma://spotify-login", "el Redirect URI que Juan copia")
revisa(S.bundle == "com.spacioam.alma", "el Bundle ID que Juan copia")
revisa(S.esRedirect(URL(string: "alma://spotify-login?code=abc&state=x")!), "la vuelta de Spotify se reconoce")
revisa(!S.esRedirect(URL(string: "alma://abrir?u=https://spotify.com")!), "«Abrir en Alma» no es la vuelta de Spotify")
revisa(S.esPantalla(URL(string: "alma://spotify")!), "alma://spotify abre la pantalla")
revisa(S.permisos.contains("app-remote-control"), "pide controlar la app de Spotify")

// MARK: - Estado

revisa(S.estado(clientID: false, sesion: true, conectado: true, conectando: false) == .sinConfigurar, "sin Client ID: sin configurar")
revisa(S.estado(clientID: true, sesion: false, conectado: false, conectando: false) == .sinPermiso, "falta el permiso")
revisa(S.estado(clientID: true, sesion: true, conectado: false, conectando: false) == .desconectado, "con permiso y Spotify dormido")
revisa(S.estado(clientID: true, sesion: true, conectado: false, conectando: true) == .conectando, "conectando")
revisa(S.estado(clientID: true, sesion: true, conectado: true, conectando: false) == .conectado, "conectada")
for e in [S.Estado.sinConfigurar, .sinPermiso, .desconectado, .conectando, .conectado] { revisa(!S.texto(e).isEmpty, "texto para " + e.rawValue) }

// MARK: - ¿Se intenta conectar?

revisa(S.intentar(.desconectado, appActiva: true, otraSuena: false, ultimo: .distantPast, ahora: en(0)), "app a la vista: se intenta")
revisa(!S.intentar(.desconectado, appActiva: true, otraSuena: false, ultimo: en(0), ahora: en(10)), "no seguido (20 s)")
revisa(S.intentar(.desconectado, appActiva: true, otraSuena: false, ultimo: en(0), ahora: en(21)), "a los 20 s, otra vez")
revisa(!S.intentar(.desconectado, appActiva: false, otraSuena: false, ultimo: .distantPast, ahora: en(0)), "en segundo plano sin música: no (Spotify no acepta)")
revisa(S.intentar(.desconectado, appActiva: false, otraSuena: true, ultimo: .distantPast, ahora: en(0)), "en segundo plano con música sonando: sí")
revisa(!S.intentar(.desconectado, appActiva: false, otraSuena: true, ultimo: en(0), ahora: en(30)), "en segundo plano, cada 60 s como mucho")
revisa(S.intentar(.desconectado, appActiva: false, otraSuena: false, ultimo: en(0), ahora: en(5), forzado: true), "para retomar la música: se intenta ya")
revisa(!S.intentar(.conectado, appActiva: true, otraSuena: true, ultimo: .distantPast, ahora: en(0)), "ya conectada: nada")
revisa(!S.intentar(.sinConfigurar, appActiva: true, otraSuena: true, ultimo: .distantPast, ahora: en(0), forzado: true), "sin configurar: nunca")
revisa(S.renovar(vence: en(60), ahora: en(0)), "el permiso vence en 1 min: se renueva antes")
revisa(!S.renovar(vence: en(3600), ahora: en(0)), "le queda 1 h: no")
revisa(S.renovar(vence: nil, ahora: en(0)), "sin fecha: se renueva")

// MARK: - Pausar y retomar

revisa(S.pausarAntes(.pausarSpotify, suena: true, conectado: true), "Juan eligió que la llamada la pause: la pausa Alma")
revisa(!S.pausarAntes(.bajar, suena: true, conectado: true), "si solo baja: no la pausa")
revisa(!S.pausarAntes(.pausarSpotify, suena: false, conectado: true), "no suena: nada que pausar")
revisa(!S.pausarAntes(.pausarSpotify, suena: true, conectado: false), "sin Spotify en la app: la pausa iOS")

// El registro del 24-nov, 12:21: «La música no volvió: Spotify ya no aparece (ábrelo y dale play)».
revisa(S.retomarEnApp(hub: ["ok": true, "hecho": false, "motivo": "sin_dispositivo"], listo: true), "Spotify dormido para el Hub: la retoma la app")
revisa(S.retomarEnApp(hub: nil, listo: true), "el Hub no contestó (sin internet): la retoma la app")
revisa(S.retomarEnApp(hub: ["ok": true, "hecho": false, "motivo": "sin_spotify"], listo: true), "el Hub sin Spotify: la retoma la app")
revisa(S.retomarEnApp(hub: ["ok": true, "hecho": false, "motivo": "error", "error": "x"], listo: true), "error del Hub: la retoma la app")
revisa(!S.retomarEnApp(hub: ["ok": true, "hecho": true], listo: true), "el Hub ya la retomó: nada")
revisa(!S.retomarEnApp(hub: ["ok": true, "hecho": false, "motivo": "la_pauso_alma"], listo: true), "Juan le pidió a Alma pausarla: se respeta")
revisa(!S.retomarEnApp(hub: ["ok": true, "hecho": false, "motivo": "ya_suena"], listo: true), "ya suena: nada")
revisa(!S.retomarEnApp(hub: ["ok": true, "hecho": false, "motivo": "otro_dispositivo"], listo: true), "suena en otro dispositivo (la bocina): no se toca el teléfono")
revisa(!S.retomarEnApp(hub: ["ok": true, "hecho": false, "motivo": "reciente"], listo: true), "se pidió hace un momento: nada")
revisa(S.retomarEnApp(hub: ["ok": false, "error": "usuario"], listo: true), "el Hub no la dejó (sesión): la app lo intenta")
revisa(!S.retomarEnApp(hub: nil, listo: false), "sin Spotify en la app: como antes, solo el Hub")
revisa(S.textoRetomo(true).contains("retomó"), "texto: la retomó")
revisa(S.textoRetomo(false, error: "sin conexión").contains("no pudo"), "texto: no pudo")

// MARK: - Lo que va al registro

revisa(S.textoCambio(sonaba: nil, suena: true, almaOcupada: false, ultimoAudio: nil) == nil, "primera lectura: nada")
revisa(S.textoCambio(sonaba: true, suena: true, almaOcupada: false, ultimoAudio: nil) == nil, "sin cambio: nada")
revisa(S.textoCambio(sonaba: false, suena: true, almaOcupada: false, ultimoAudio: nil) == "Spotify: sonando", "empezó a sonar")
let pausa = S.textoCambio(sonaba: true, suena: false, almaOcupada: true, ultimoAudio: "la llamada (no se mezcla)") ?? ""
revisa(pausa.contains("en pausa") && pausa.contains("Alma atendía") && pausa.contains("la llamada"), "se pausó: dice qué hacía Alma y quién tomó el audio")
revisa(S.textoCambio(sonaba: true, suena: false, almaOcupada: false, ultimoAudio: nil, sinRegistro: true) == nil
       && S.textoCambio(sonaba: false, suena: true, almaOcupada: true, ultimoAudio: "la llamada (no se mezcla)", sinRegistro: true) == nil,
       "con el audio en manos de quien no anota (Mi voz), el cambio de la música no se anota")
revisa(S.textoCambio(sonaba: true, suena: false, almaOcupada: false, ultimoAudio: nil, sinRegistro: false) == "Spotify: en pausa", "sin eso, se anota como siempre")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
