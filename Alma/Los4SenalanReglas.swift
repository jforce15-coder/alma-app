import CoreGraphics
import Foundation

/// Los 4 te ayudan mientras navegas (proyecto «Alma App › Navegador: Los 4 presentes mientras navegas»; Juan, 24-dic-2026,
/// sobre «¿Dónde viven al navegar?»: «me gustaría que no estuvieran separados, que estuviesen juntos. Cada uno debe tener…
/// una función… de apoyo al usuario. Deben marcar el recuadro o indicar en dónde está la sección de cuando se desea una
/// contraseña. Deben indicar en pantalla cuando quieran enfocar algo»; 27-dic-2026 eligió «A · Salen a señalar» en «¿Cómo te
/// señalan?»).
///
/// En el navegador Los 4 descansan juntos, en fila debajo de la isla (LosCuatroIslaReglas.casa, lado .debajo: la misma fila
/// de la Decisión 211 del Hub). Cuando la página tiene algo que conviene ver, el que sabe de eso sale de la fila
/// (LosCuatroIslaReglas.salir), marca el recuadro con su color y una frase corta, se queda un momento y vuelve
/// (LosCuatroIslaReglas.volver). Uno a la vez; cada cosa una sola vez por página; tocar la fila los hace señalar otra vez.
///
/// Lo que la página entrega es solo DÓNDE está cada cosa y de qué tipo es (sondeo): nunca lo escrito ni las etiquetas, y
/// nada sale del teléfono. El sitio que dice la frase lo pone la app, no la página. Lógica pura: Pruebas/Los4Senalan. La vista: Alma/Los4Senalan.swift.
enum Los4SenalanReglas {
    /// La función de cada uno (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor). Hub docs/GLOSARIO.md («Los 4 te ayudan»).
    enum Ayuda: String, CaseIterable {
        /// Revisor: el recuadro de la contraseña, el código o la tarjeta (eso lo escribe Juan, nunca Los 4).
        case clave
        /// Coordinador: lo que falta llenar (un campo obligatorio vacío).
        case falta
        /// Navegador: dónde enfocar para seguir (el botón principal: Continuar, Siguiente, Entrar).
        case sigue
        /// Buscador: el cuadro para buscar en el sitio.
        case busca

        var quien: Int { ["clave": 3, "falta": 0, "sigue": 2, "busca": 1][rawValue]! }
        /// El orden en que salen: primero lo delicado, luego lo que falta, dónde seguir y dónde buscar.
        var orden: Int { Ayuda.allCases.firstIndex(of: self)! }
    }

    /// Lo que la página dijo de una cosa: su tipo (k), su detalle (s: «clave», «codigo», «tarjeta» para la clave) y su
    /// recuadro en puntos CSS del documento (no de la pantalla: así sigue a la página cuando se mueve).
    struct Marca: Equatable {
        var ayuda: Ayuda
        var detalle: String
        var x: Double, y: Double, w: Double, h: Double
        /// Un paso de una página de entrar (Los4EntradaReglas): su frase y cuándo se quita son los de ahí.
        var entrada = false
        /// La misma cosa en la misma página (redondeada: un reacomodo de un punto no la vuelve nueva).
        var llave: String { "\(ayuda.rawValue):\(Marca.casilla(x)):\(Marca.casilla(y))" }
        private static func casilla(_ v: Double) -> Int {
            v.isFinite ? Int((min(max(v, -Num.lejos), Num.lejos) / 24).rounded()) : 0
        }
        /// ¿Es la misma cosa, un momento después? (mismo tipo y casi en el mismo lugar)
        func es(_ o: Marca) -> Bool { ayuda == o.ayuda && detalle == o.detalle && abs(x - o.x) <= 24 && abs(y - o.y) <= 24 }
    }

    /// Los tiempos y medidas (segundos y puntos).
    enum Num {
        /// Después de cargar, la página respira antes de que salga el primero.
        static let respiro = 1.4
        /// Lo que se queda marcando (ya llegó).
        static let queda = 3.2
        /// Entre uno y el siguiente.
        static let entre = 0.6
        /// Como mucho, cuántas cosas señalan solos en una página (tocar la fila no tiene tope).
        static let tope = 2
        /// El aire del recuadro alrededor de la cosa y su esquina.
        static let aire = 5.0
        static let radio = 10.0
        /// La frase: su alto y la separación del recuadro.
        static let frase = 26.0
        static let fraseAire = 6.0
        /// Lo más ancha que es la frase y lo que suma cada renglón de más.
        static let fraseAncho = 300.0
        static let renglon = 17.0
        /// Lo mínimo que se ve de la cosa en pantalla para señalarla.
        static let minimo = 12.0
        /// Lo más lejos y lo más grande que puede estar una cosa (puntos CSS): lo demás no es de una página de verdad.
        static let lejos = 1_000_000.0
        static let grande = 20_000.0
        /// El aire entre el aviso «Te toca a ti» y lo que marca el Revisor (cabe su círculo).
        static let bajoAviso = 16.0
    }

    /// El sitio de verdad, puesto por la app («ejemplo.com»; MundoReglas.raiz). Vacío si no hay un dominio claro (un aparato de
    /// la casa, letras de otro alfabeto sin convertir): entonces no se señala nada delicado.
    static func sitio(_ host: String?) -> String {
        guard let h = host, h.allSatisfy({ $0.isASCII }), !h.contains(":") else { return "" }
        let p = h.split(separator: ".")
        guard p.count >= 2, p.last?.contains(where: { $0.isLetter }) == true else { return "" }
        let raiz = MundoReglas.raiz(h)
        return deVarios.contains(raiz) || raiz == "google.com" && h.lowercased() == "sites.google.com" ? "" : raiz
    }
    /// Servicios donde cada quien publica lo suyo: su nombre no dice de quién es la página, así que cuentan como sin sitio claro.
    static let deVarios: Set<String> = ["windows.net", "azurewebsites.net", "amazonaws.com", "cloudfront.net", "sharepoint.com", "firebaseapp.com",
                                        "googleusercontent.com", "googleapis.com", "appspot.com", "run.app", "r2.dev", "workers.dev", "weebly.com",
                                        "wixsite.com", "webflow.io", "framer.app", "onrender.com", "glitch.me", "replit.app"]

    /// Lo que dice el que señala. Corto, en simple y de tú; en lo delicado, para qué sitio es (completo: nunca se recorta).
    static func frase(_ m: Marca, sitio: String) -> String {
        switch m.ayuda {
        case .clave:
            // En una página de entrar, el paso que falta (Los4EntradaReglas): «Llena aquí tu usuario…», nunca otra cosa.
            if m.entrada, let f = Los4EntradaReglas.frase(m.detalle, sitio: sitio) { return f }
            switch m.detalle {
            case "codigo": return "Código para \(sitio). Lo escribes tú."
            case "tarjeta": return "Tarjeta para \(sitio). La escribes tú."
            default: return "Contraseña para \(sitio). La escribes tú."
            }
        case .falta: return "Aquí falta llenar."
        case .sigue: return "Aquí sigues."
        case .busca: return "Aquí buscas en el sitio."
        }
    }

    /// Lo que ocupa la frase: en un renglón si cabe; si no, en los que hagan falta (nunca se corta).
    static func fraseMedida(_ texto: String, en visible: CGRect) -> CGSize {
        let n = Double(texto.count), tope = max(80, min(Num.fraseAncho, Double(visible.width) - 16))
        guard n * 7.4 + 28 > tope else { return CGSize(width: n * 7.4 + 28, height: Num.frase) }
        let renglones = max(2, (n * 8.2 / (tope - 28)).rounded(.up))
        return CGSize(width: tope, height: Num.frase + (renglones - 1) * Num.renglon)
    }

    /// Lee lo que devolvió el sondeo ({"a":[{k,s,x,y,w,h}],"t":…}); lo que no se entiende o no cabe en una
    /// página de verdad se ignora.
    static func marcas(_ json: String?) -> [Marca] {
        guard let d = json?.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let a = o["a"] as? [[String: Any]] else { return [] }
        return a.compactMap { x in
            guard let k = x["k"] as? String, let ay = Ayuda(rawValue: k) else { return nil }
            let n = { (c: String) in (x[c] as? NSNumber)?.doubleValue ?? .nan }
            let m = Marca(ayuda: ay, detalle: x["s"] as? String ?? "", x: n("x"), y: n("y"), w: n("w"), h: n("h"))
            guard [m.x, m.y, m.w, m.h].allSatisfy({ $0.isFinite }), m.w >= 4, m.h >= 4,
                  abs(m.x) <= Num.lejos, abs(m.y) <= Num.lejos, m.w <= Num.grande, m.h <= Num.grande else { return nil }
            return m
        }
    }

    /// ¿La página tiene un campo de tarjeta, se vea o no ahora? Si no se entiende lo que dijo, cuenta como que sí.
    static func hayTarjeta(_ json: String?) -> Bool {
        guard let d = json?.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let t = o["t"] as? Bool else { return true }
        return t || marcas(json).contains { $0.ayuda == .clave && $0.detalle == "tarjeta" }
    }

    /// A quiénes les toca, en orden: una cosa por función (la primera que la página dio), sin las ya señaladas en esta
    /// página y, si salen solos, como mucho `tope` por página (`ya`: los que ya salieron solos). Una búsqueda no se señala si hay algo más importante en la página.
    static func turno(_ m: [Marca], vistas: Set<String>, pedido: Bool, ya: Int = 0) -> [Marca] {
        var una: [Ayuda: Marca] = [:]
        for x in m where una[x.ayuda] == nil && (pedido || !vistas.contains(x.llave)) { una[x.ayuda] = x }
        var L = una.values.sorted { $0.ayuda.orden < $1.ayuda.orden }
        if !pedido && L.count > 1 { L.removeAll { $0.ayuda == .busca } }
        return pedido ? L : Array(L.prefix(max(0, Num.tope - ya)))
    }

    /// Lo que se puede señalar aquí. Sin candado (https) o sin un sitio claro, ni la contraseña ni el botón de seguir. El botón
    /// de seguir tampoco en una página privada (MundoReglas.esPrivada: banco, pago, cuenta) ni donde se pide una tarjeta: ahí
    /// el paso lo decide Juan solo.
    static func seguras(_ m: [Marca], segura: Bool, sitio: String, privada: Bool, tarjeta: Bool) -> [Marca] {
        let clara = segura && !sitio.isEmpty
        return m.filter { x in
            switch x.ayuda {
            case .clave: return clara
            case .sigue: return clara && !privada && !tarjeta
            case .falta, .busca: return true
            }
        }
    }

    /// La cosa que iba a señalar, como está ahora en la página (nil: ya no está o ya no se puede señalar).
    static func sigueAhi(_ m: Marca, en ahora: [Marca]) -> Marca? { ahora.first { $0.es(m) } }

    /// El recuadro de la cosa en la vista de la página (puntos): el documento por el zoom, menos lo que se movió.
    static func enVista(_ m: Marca, zoom: Double, corrido: CGPoint) -> CGRect {
        let z = zoom.isFinite && zoom > 0 ? zoom : 1
        return CGRect(x: m.x * z - Double(corrido.x), y: m.y * z - Double(corrido.y), width: m.w * z, height: m.h * z)
    }

    /// ¿Se ve lo bastante de la cosa dentro de lo visible?
    static func seVe(_ r: CGRect, en visible: CGRect) -> Bool {
        let i = r.intersection(visible)
        return !i.isNull && i.width >= Num.minimo && i.height >= Num.minimo
    }

    /// El recuadro que se pinta: la cosa con su aire, sin salirse de lo visible.
    static func recuadro(_ r: CGRect, en visible: CGRect) -> CGRect {
        let a = r.insetBy(dx: -Num.aire, dy: -Num.aire).intersection(visible.insetBy(dx: 2, dy: 2))
        return a.isNull ? r : a
    }

    /// Dónde va la frase: encima del recuadro si cabe; si no, debajo. Centrada en la cosa y dentro de la pantalla.
    static func frasePunto(_ r: CGRect, ancho: Double, alto: Double = Num.frase, en visible: CGRect) -> CGPoint {
        let h = alto, a = Num.fraseAire
        let arriba = Double(r.minY) - a - h / 2, abajo = Double(r.maxY) + a + h / 2
        let y = arriba - h / 2 >= Double(visible.minY) ? arriba : abajo
        let medio = ancho / 2 + 8
        let x = min(max(Double(r.midX), Double(visible.minX) + medio), Double(visible.maxX) - medio)
        return CGPoint(x: x, y: y)
    }

    /// Dónde se para el que señala: en la esquina de arriba a la izquierda del recuadro (no tapa lo que marca).
    static func puesto(_ r: CGRect) -> LosCuatroIslaReglas.P { .init(Double(r.minX), Double(r.minY)) }

    /// ¿Se ve la fila de Los 4 en el navegador? Nunca encima del texto de la isla (o Los 4 o el texto, Decisión 142 del Hub),
    /// del panel o del cuadro de abajo, de un video a pantalla completa, de los Pasos del pedido (ahí ya están trabajando),
    /// de una pantalla propia de Spacio AM o el inicio (esas pintan su propia isla) ni con la pausa de privacidad (ahí habla
    /// el aviso «Te toca a ti»; al tocar «Listo» vuelven). Quién sale con la fila escondida: `presencia`.
    static func filaVisible(navega: Bool, enInicio: Bool, propia: Bool, frase: Bool, panel: Bool, video: Bool, pasos: Bool, pregunta: Bool, privada: Bool) -> Bool {
        navega && !enInicio && !propia && !frase && !panel && !video && !pasos && !pregunta && !privada
    }

    /// Quién puede salir ahora: `fila`, los 4 en su fila; `solo`, la fila escondida y únicamente el Revisor, a marcar el campo de
    /// ese motivo; `nadie`, ninguno.
    enum Presencia: Equatable { case nadie, fila, solo(String) }

    /// Con la pausa de privacidad por una contraseña, un código o una tarjeta, el Revisor sale a marcar ese campo sin esperar el
    /// «Listo» (Juan, 24-dic-2026: «Deben marcar el recuadro… de cuando se desea una contraseña»). Con un captcha o una llave,
    /// nadie. Si la fila se esconde por otra cosa (la frase, el panel, un video, los Pasos, la Pregunta), tampoco sale nadie.
    static func presencia(navega: Bool, enInicio: Bool, propia: Bool, frase: Bool, panel: Bool, video: Bool, pasos: Bool, pregunta: Bool,
                          privada: String?) -> Presencia {
        let ve = { (p: Bool) in filaVisible(navega: navega, enInicio: enInicio, propia: propia, frase: frase, panel: panel, video: video,
                                            pasos: pasos, pregunta: pregunta, privada: p) }
        guard let motivo = privada else { return ve(false) ? .fila : .nadie }
        return ve(false) && ["clave", "codigo", "tarjeta"].contains(motivo) ? .solo(motivo) : .nadie
    }

    /// Lo que marca el Revisor solo: el primer campo de ese motivo, una vez en la página (`ya`: los motivos que ya marcó).
    static func delMotivo(_ m: [Marca], _ motivo: String, ya: Set<String>) -> [Marca] {
        guard !ya.contains(motivo), let x = m.first(where: { $0.ayuda == .clave && $0.detalle == motivo }) else { return [] }
        return [x]
    }

    /// ¿Se dice la frase por VoiceOver? Nunca con el aviso «Te toca a ti» (ya habla él); una contraseña, solo si tocaron la fila.
    static func seDice(_ m: Marca, _ p: Presencia, pedido: Bool) -> Bool { p == .fila && (pedido || m.ayuda != .clave) }

    /// Lo visible debajo del aviso «Te toca a ti» (`abajo`: su orilla de abajo): nada se marca ni se escribe encima de él.
    /// Sin saber dónde termina el aviso, nada (nil).
    static func bajoAviso(_ visible: CGRect, abajo: Double) -> CGRect? {
        guard abajo.isFinite, abajo > 0 else { return nil }
        let y = max(Double(visible.minY), abajo + Num.bajoAviso)
        guard Double(visible.maxY) - y >= Num.minimo else { return nil }
        return CGRect(x: Double(visible.minX), y: y, width: Double(visible.width), height: Double(visible.maxY) - y)
    }

    /// El sondeo para el Revisor solo: únicamente dónde está el campo; ni los otros campos ni los botones se miran.
    static let sondeoClave = sondeo.replacingOccurrences(of: "SOLO=false", with: "SOLO=true")

    /// El sondeo: corre en la página y devuelve solo tipo y recuadro de lo que de verdad se ve (nunca valores ni textos), y si
    /// hay un campo de tarjeta. Qué es una contraseña, un código o una tarjeta lo dicen las mismas reglas del detector de
    /// privacidad (Navegador.jsDetector: CODIGO, TARJETA, PAGO_SRC, pista y tipo, iguales; lo revisa testflight.yml).
    /// Probado en un navegador de verdad: Pruebas/Los4Senalan/pagina.mjs.
    static let sondeo = #"""
    (function(){try{
      var vw=innerWidth,vh=innerHeight,out=[],conTarjeta=false,SOLO=false;
      var CODIGO = /(one.?time|\botp\b|2fa|mfa|verification.?code|verify.?code|c[oó]digo de verificaci[oó]n|c[oó]digo de acceso|c[oó]digo enviado|c[oó]digo sms|sms.?code|security.?code|totp|passcode|authenticator)/i;
      var TARJETA = /(card.?number|cardnumber|cc-?num|cc-?csc|cc-?exp|\bcvv\b|\bcvc\b|\bcsc\b|n[uú]mero de (la )?tarjeta|c[oó]digo de seguridad|fecha de vencimiento)/i;
      var PAGO_SRC = /(js\.stripe\.com|stripe\.network|braintreegateway|adyen|checkoutshopper|secure\.checkout|paypal\.com\/.*(card|checkout)|mercadopago|recurly|chargify)/i;
      function pista(e) {
        var l = ''; try { if (e.labels && e.labels[0]) l = e.labels[0].textContent; } catch (x) {}
        return [e.name, e.id, e.placeholder, e.getAttribute('aria-label'), l].join(' ');
      }
      function tipo(e) {
        var ty = (e.type || '').toLowerCase(), ac = (e.getAttribute('autocomplete') || '').toLowerCase();
        if (ty === 'password' || /current-password|new-password/.test(ac)) return 'clave';
        if (/one-time-code/.test(ac)) return 'codigo';
        if (/cc-(number|csc|exp)/.test(ac)) return 'tarjeta';
        if (ty === 'hidden' || ty === 'checkbox' || ty === 'radio' || ty === 'submit' || ty === 'button') return '';
        var p = pista(e);
        if (TARJETA.test(p)) return 'tarjeta';
        if (CODIGO.test(p)) return 'codigo';
        return '';
      }
      /* Se ve: en la pantalla, con su opacidad y la de sus padres, y sin nada encima en su centro. */
      function vis(e){var r=e.getBoundingClientRect();if(r.width<6||r.height<6)return null;
        if(r.bottom<0||r.top>vh||r.right<0||r.left>vw)return null;var s=getComputedStyle(e);
        if(s.visibility!=='visible'||s.display==='none')return null;
        var o=1;for(var p=e;p&&p.nodeType===1;p=p.parentElement){o*=+getComputedStyle(p).opacity;if(o<0.2)return null;}
        var q=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);
        return q&&(q===e||e.contains(q))?r:null;}
      function add(k,e,sub){var r=vis(e);if(!r)return false;out.push({k:k,s:sub||'',x:r.left+scrollX,y:r.top+scrollY,w:r.width,h:r.height});return true;}
      function attr(e){return [e.name,e.id,e.getAttribute('autocomplete'),e.getAttribute('placeholder'),e.getAttribute('aria-label')].join(' ').toLowerCase();}
      var ins=[].slice.call(document.querySelectorAll('input,textarea,select')).slice(0,300);
      ins.forEach(function(e){var t=(e.type||'text').toLowerCase(),c=tipo(e);if(c==='tarjeta')conTarjeta=true;
        if(t==='hidden'||e.disabled||e.readOnly)return;
        if(c)add('clave',e,c);else if(SOLO)return;
        else if((e.required||e.getAttribute('aria-required')==='true')&&!e.value&&['checkbox','radio','submit','button'].indexOf(t)<0)add('falta',e);
        else if(t==='search'||e.closest('[role=search]')||/(^|\s)(q|query|search|buscar)(\s|$)/.test(attr(e)))add('busca',e);});
      [].forEach.call(document.querySelectorAll('iframe'),function(f){if(PAGO_SRC.test(f.getAttribute('src')||'')&&f.getBoundingClientRect().width>=6)conTarjeta=true;});
      if(SOLO)return JSON.stringify({a:out.slice(0,16),t:conTarjeta});
      var B=/^(continuar|siguiente|seguir|entrar|iniciar sesi[oó]n|acceder|ingresar|next|continue|sign in|log ?in)\b/i;
      /* Entrar con otra red, la contraseña olvidada, crear cuenta o la ayuda nunca es «Aquí sigues». */
      var NO=/(olvid|forgot|recuper|crea|create|registr|sign ?up|ayuda|help|\b(con|with|usando|using) |google|facebook|apple|microsoft|passkey|llave de acceso)/i;
      var bs=[].slice.call(document.querySelectorAll('button,input[type=submit],[role=button],a.button,a.btn')).slice(0,200);
      for(var i=0;i<bs.length;i++){var b=bs[i];if(b.disabled)continue;var tx=(b.innerText||b.value||b.getAttribute('aria-label')||'').trim();
        if(tx.length<40&&B.test(tx)&&!NO.test(tx)&&add('sigue',b))break;}
      return JSON.stringify({a:out.slice(0,16),t:conTarjeta});
    }catch(x){return '{"a":[],"t":true}';}})()
    """#
}
