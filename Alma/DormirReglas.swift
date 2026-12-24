import Foundation

/// Pestañas dormidas del Navegador de Alma (Juan, 23-dic-2026, con el navegador Search; specs/2026-12-23-navegador-search).
/// Una pestaña de navegar que lleva rato sin verse suelta su página (la memoria) y guarda lo que hace falta para volver al
/// mismo lugar: su historial con el punto donde iba, su sesión de pestaña y su miniatura. Las de la vez pasada ya se abrían
/// sin cargar; esto es lo mismo mientras la app sigue abierta. Lógica pura: se prueba sola (Pruebas/Dormir).
///
/// Nunca se duerme: la de Alma, la que se ve, una llamada, algo sonando, algo escrito sin enviar, una página con pausa de
/// privacidad, la respuesta de un formulario enviado, ni nada mientras corre una Macro. Las de Los 4 no pasan por aquí: viven
/// en SesionAgente.swift, fuera de Navegador.pestanas.
enum DormirReglas {

    /// Lo que se sabe de una pestaña sin preguntarle a la página.
    struct Afuera: Equatable {
        var deAlma = false
        var aLaVista = false
        var cargando = false
        var enLlamada = false      // la cámara o el micrófono, prendidos o en silencio
        var macro = false          // una Macro corre, está en pausa o se está enseñando
        var envio = false          // la página salió de un formulario enviado: volver a pedirla lo enviaría otra vez
        var escribioEnMarco = false
        var hace: TimeInterval = 0 // desde que se dejó de ver
    }
    enum Sonido: Equatable { case nada, sonando, enPausa }
    /// Lo que contestó la página (jsEstado).
    struct Adentro: Equatable {
        var escrito = false
        var privada = false
        var sesionGrande = false
        var sonido = Sonido.nada
    }
    enum Porque: String, Equatable { case deAlma, aLaVista, reciente, cargando, enLlamada, macro, envio, escrito, privada, sesionGrande, sonando, enPausa }

    /// Media hora; diez minutos en Modo de bajo consumo o en un aparato con poca memoria.
    static func espera(ahorro: Bool, memoriaGB: Double) -> TimeInterval { ahorro || memoriaGB < 4 ? 600 : 1800 }
    /// Despertar falló: ¿se le pregunta a Juan si la abre otra vez? No si la carga se canceló (otra la reemplazó) o si era una
    /// descarga o algo que no se muestra (WebKit, 102). La pestaña sigue dormida en todos los casos.
    static func ofrecerOtraVez(dominio: String, codigo: Int) -> Bool {
        !(dominio == NSURLErrorDomain && codigo == NSURLErrorCancelled) && !(dominio == "WebKitErrorDomain" && codigo == 102)
    }
    /// Lo que se anota en el registro del aparato (Consola de la Mac): tiempos y cuántas pestañas, nunca qué sitio.
    static func medida(desperto: Bool, entro: TimeInterval, fin: TimeInterval, vivas: Int, dormidas: Int) -> String {
        "\(desperto ? "despertar" : "abrir") · empieza a verse \(Int((entro * 1000).rounded())) ms · completa \(Int((fin * 1000).rounded())) ms · vivas \(vivas) · dormidas \(dormidas)"
    }
    /// Un video o un audio en pausa espera más: al volver, la página empezaría de cero.
    static let esperaEnPausa: TimeInterval = 7200

    /// nil = puede dormir. `aprieto`: iOS avisó que falta memoria; ya no cuenta el tiempo, lo demás sí.
    static func porqueNo(_ a: Afuera, espera: TimeInterval, aprieto: Bool) -> Porque? {
        if a.deAlma { return .deAlma }
        if a.aLaVista { return .aLaVista }
        if a.enLlamada { return .enLlamada }
        if a.macro { return .macro }
        if a.cargando { return .cargando }
        if a.envio { return .envio }
        if a.escribioEnMarco { return .escrito }
        if !aprieto && a.hace < espera { return .reciente }
        return nil
    }
    static func porqueNo(_ d: Adentro, hace: TimeInterval, aprieto: Bool) -> Porque? {
        if d.privada { return .privada }
        if d.escrito { return .escrito }
        if d.sonido == .sonando { return .sonando }
        if d.sonido == .enPausa && !aprieto && hace < esperaEnPausa { return .enPausa }
        if d.sesionGrande { return .sesionGrande }
        return nil
    }

    /// ¿La página que se ve salió de un envío? Volver a pedirla podría enviarlo otra vez. Se decide antes de cargar, pero solo
    /// cuenta cuando la página entra de verdad: si la carga falla, se cancela o era una descarga, sigue la de antes.
    struct Envio: Equatable {
        private(set) var pagina = false
        private(set) var pendiente: Bool?
        /// Una navegación del marco principal que se dejó pasar. Moverse a un #ancla no trae página nueva: no cambia nada.
        mutating func sale(metodo: String?, reenvio: Bool, desde: URL?, hacia: URL) {
            let envia = reenvio || !["GET", "HEAD"].contains((metodo ?? "GET").uppercased())
            let sin = { (u: URL) in u.absoluteString.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? "" }
            if !envia, hacia.fragment != nil, let d = desde, sin(d) == sin(hacia) { return }
            pendiente = envia
        }
        /// La página nueva entró. Si no se supo de dónde salió, se trata como un envío: se queda despierta.
        mutating func entra() { pagina = pendiente ?? true; pendiente = nil }
        mutating func descarta() { pendiente = nil }
    }

    // MARK: - La sesión de pestaña (sessionStorage)

    static let sesionTope = 256 * 1024
    /// Antes de los scripts de la página que despierta, y solo si es el mismo sitio y su sesión está vacía. Solo en memoria.
    static func jsDevolver(_ sesion: String?) -> String? {
        guard let s = sesion, !s.isEmpty, s.count <= sesionTope + 200, let d = s.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [Any], o.count == 2, o[0] is String, o[1] is [[String]] else { return nil }
        return "(function(){try{var d=" + s + ";if(location.origin!==d[0]||sessionStorage.length)return;"
            + "for(var i=0;i<d[1].length;i++)sessionStorage.setItem(d[1][i][0],d[1][i][1])}catch(e){}})();"
    }

    // MARK: - En la página (WKContentWorld.defaultClient)

    /// Anota qué campos tocó la persona o escribió Alma (no qué dicen) y contesta el estado. En la duda, hay algo escrito: un
    /// campo tocado y no vacío cuenta aunque el sitio diga que ese es su valor de fábrica (React lo copia ahí), y uno tocado
    /// que desaparece, también. Lo que la página finge (eventos sin isTrusted) no cuenta; lo que escribe Alma lo dicen sus
    /// manos por __almaEscribi, en el mundo de la app. En un marco solo avisa que se escribió ahí.
    static let js = #"""
(function(){
  if (window.__almaDormir) return;
  var tocados = [], seguro = false, avisado = false;
  function anotar(e) { if (!tocados.some(function (r) { return r.deref() === e; })) tocados.push(new WeakRef(e)); }
  addEventListener('input', function (ev) {
    if (!ev.isTrusted) return;
    if (window !== top) { if (!avisado) { avisado = true; try { webkit.messageHandlers.almaEscribio.postMessage(true); } catch (x) {} } return; }
    anotar(ev.composedPath()[0]);
  }, true);
  /* Alma escribió: en ese campo o, sin decir cuál, en la página. */
  window.__almaEscribi = function (e) { if (e && e.nodeType === 1) anotar(e); else seguro = true; };
  function lleno(e) {
    if (e.isContentEditable) return !!(e.textContent || '').trim() || !!e.querySelector('img,video');
    if (/^(INPUT|TEXTAREA)$/.test(e.tagName) && !/^(checkbox|radio)$/.test(e.type)) return !!(e.value || '').trim();
    return true;
  }
  window.__almaDormir = function (tope) {
    tocados = tocados.filter(function (r) { var e = r.deref(); if (e && e.isConnected) return true; seguro = true; return false; });
    var o = { escrito: seguro || tocados.some(function (r) { return lleno(r.deref()); }), privada: !window.__almaPrivada || __almaPrivada().motivo !== '', grande: false, sesion: '' };
    try {
      var l = []; for (var i = 0; i < sessionStorage.length; i++) { var k = sessionStorage.key(i); l.push([k, sessionStorage.getItem(k)]); }
      if (l.length) { var s = JSON.stringify([location.origin, l]); if (s.length > tope) o.grande = true; else o.sesion = s; }
    } catch (x) {}
    return o;
  };
})();
"""#
    /// Alma escribió en el campo activo desde el mundo de la página (Navegador.ponerEnCampo): se anota desde el de la app.
    static let jsEscribi = "window.__almaEscribi && __almaEscribi()"
    static let jsEstado = "window.__almaDormir ? __almaDormir(\(sesionTope)) : null"
}
