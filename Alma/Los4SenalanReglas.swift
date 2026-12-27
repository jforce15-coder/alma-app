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
/// Lo que se lee de la página es solo DÓNDE está cada cosa y de qué tipo es (sondeo): nunca lo escrito, ni las etiquetas,
/// ni nada que salga del teléfono. Lógica pura: Pruebas/Los4Senalan. La vista: Alma/Los4Senalan.swift.
enum Los4SenalanReglas {
    /// La función de cada uno (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor). Hub docs/GLOSARIO.md («Los 4 te ayudan»).
    enum Ayuda: String, CaseIterable {
        /// Revisor: el recuadro de la contraseña, el código o la tarjeta (eso lo escribe Juan, nunca Los 4).
        case clave
        /// Coordinador: lo que falta llenar (un campo obligatorio vacío).
        case falta
        /// Navegador: dónde enfocar para seguir (el botón principal: Continuar, Siguiente, Entrar, Enviar).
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
        /// La misma cosa en la misma página (redondeada: un reacomodo de un punto no la vuelve nueva).
        var llave: String { "\(ayuda.rawValue):\(Int((x / 24).rounded())):\(Int((y / 24).rounded()))" }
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
        /// Lo mínimo que se ve de la cosa en pantalla para señalarla.
        static let minimo = 12.0
    }

    /// Lo que dice el que señala. Corto, en simple y de tú.
    static func frase(_ m: Marca) -> String {
        switch m.ayuda {
        case .clave:
            switch m.detalle {
            case "codigo": return "Aquí va el código. Lo escribes tú."
            case "tarjeta": return "Aquí va tu tarjeta. La escribes tú."
            default: return "Aquí va tu contraseña. La escribes tú."
            }
        case .falta: return "Aquí falta llenar."
        case .sigue: return "Aquí sigues."
        case .busca: return "Aquí buscas en el sitio."
        }
    }

    /// Lee lo que devolvió el sondeo ({"a":[{k,s,x,y,w,h}]}); lo que no se entiende se ignora.
    static func marcas(_ json: String?) -> [Marca] {
        guard let d = json?.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let a = o["a"] as? [[String: Any]] else { return [] }
        return a.compactMap { x in
            guard let k = x["k"] as? String, let ay = Ayuda(rawValue: k) else { return nil }
            let n = { (c: String) in (x[c] as? NSNumber)?.doubleValue ?? .nan }
            let m = Marca(ayuda: ay, detalle: x["s"] as? String ?? "", x: n("x"), y: n("y"), w: n("w"), h: n("h"))
            guard [m.x, m.y, m.w, m.h].allSatisfy({ $0.isFinite }), m.w >= 4, m.h >= 4 else { return nil }
            return m
        }
    }

    /// A quiénes les toca, en orden: una cosa por función (la primera que la página dio), sin las ya señaladas en esta
    /// página y, si salen solos, como mucho `tope`. Una búsqueda no se señala si hay algo más importante en la página.
    static func turno(_ m: [Marca], vistas: Set<String>, pedido: Bool) -> [Marca] {
        var una: [Ayuda: Marca] = [:]
        for x in m where una[x.ayuda] == nil && (pedido || !vistas.contains(x.llave)) { una[x.ayuda] = x }
        var L = una.values.sorted { $0.ayuda.orden < $1.ayuda.orden }
        if !pedido && L.count > 1 { L.removeAll { $0.ayuda == .busca } }
        return pedido ? L : Array(L.prefix(Num.tope))
    }

    /// En una página sin candado (sin https) no se señala la contraseña ni el botón de seguir: parecería que Alma respalda
    /// una página que podría ser falsa (revisor-seguridad, BAJO). Lo demás sí.
    static func seguras(_ m: [Marca], segura: Bool) -> [Marca] {
        segura ? m : m.filter { $0.ayuda != .clave && $0.ayuda != .sigue }
    }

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
    static func frasePunto(_ r: CGRect, ancho: Double, en visible: CGRect) -> CGPoint {
        let h = Num.frase, a = Num.fraseAire
        let arriba = Double(r.minY) - a - h / 2, abajo = Double(r.maxY) + a + h / 2
        let y = arriba - h / 2 >= Double(visible.minY) ? arriba : abajo
        let medio = ancho / 2 + 8
        let x = min(max(Double(r.midX), Double(visible.minX) + medio), Double(visible.maxX) - medio)
        return CGPoint(x: x, y: y)
    }

    /// Dónde se para el que señala: en la esquina de arriba a la izquierda del recuadro (no tapa lo que marca).
    static func puesto(_ r: CGRect) -> LosCuatroIslaReglas.P { .init(Double(r.minX), Double(r.minY)) }

    /// ¿Se ve la fila de Los 4 en el navegador? Nunca encima del texto de la isla (o Los 4 o el texto, Decisión 142 del Hub),
    /// del panel o del cuadro de abajo, de un video a pantalla completa, de los Pasos del pedido (ahí ya están trabajando) ni
    /// de una pantalla propia de Spacio AM o el inicio (esas pintan su propia isla).
    static func filaVisible(navega: Bool, enInicio: Bool, propia: Bool, frase: Bool, panel: Bool, video: Bool, pasos: Bool, pregunta: Bool) -> Bool {
        navega && !enInicio && !propia && !frase && !panel && !video && !pasos && !pregunta
    }

    /// El sondeo: corre en la página y devuelve solo tipo y recuadro de lo que se ve (nunca valores ni textos).
    static let sondeo = """
    (function(){try{
      var vw=innerWidth,vh=innerHeight,out=[];
      function vis(e){var r=e.getBoundingClientRect();if(r.width<6||r.height<6)return null;
        if(r.bottom<0||r.top>vh||r.right<0||r.left>vw)return null;var s=getComputedStyle(e);
        if(s.visibility==='hidden'||s.display==='none'||+s.opacity===0)return null;return r;}
      function add(k,e,sub){var r=vis(e);if(!r)return;out.push({k:k,s:sub||'',x:r.left+scrollX,y:r.top+scrollY,w:r.width,h:r.height});}
      function attr(e){return [e.name,e.id,e.getAttribute('autocomplete'),e.getAttribute('placeholder'),e.getAttribute('aria-label')].join(' ').toLowerCase();}
      var CODIGO=/(one.?time|otp|2fa|mfa|verification|c[oó]digo|passcode|\\bpin\\b)/, TARJETA=/(cc-|card|tarjeta|cvv|cvc|csc)/;
      var ins=[].slice.call(document.querySelectorAll('input,textarea,select')).slice(0,300);
      ins.forEach(function(e){var t=(e.type||'text').toLowerCase();if(t==='hidden'||e.disabled||e.readOnly)return;var a=attr(e);
        if(t==='password'||/current-password|new-password/.test(a))add('clave',e,'clave');
        else if(/one-time-code/.test(a)||CODIGO.test(a))add('clave',e,'codigo');
        else if(TARJETA.test(a))add('clave',e,'tarjeta');
        else if((e.required||e.getAttribute('aria-required')==='true')&&!e.value&&['checkbox','radio','submit','button'].indexOf(t)<0)add('falta',e);
        else if(t==='search'||e.closest('[role=search]')||/(^|\\s)(q|query|search|buscar)(\\s|$)/.test(a))add('busca',e);});
      var B=/^(continuar|siguiente|seguir|entrar|iniciar sesi[oó]n|acceder|ingresar|enviar|confirmar|aceptar|next|continue|sign in|log ?in|submit|confirm)\\b/i;
      var bs=[].slice.call(document.querySelectorAll('button,input[type=submit],[role=button],a.button,a.btn')).slice(0,200);
      for(var i=0;i<bs.length;i++){var b=bs[i];if(b.disabled)continue;var tx=(b.innerText||b.value||b.getAttribute('aria-label')||'').trim();
        if(tx.length<40&&B.test(tx)){add('sigue',b);if(out.length&&out[out.length-1].k==='sigue')break;}}
      return JSON.stringify({a:out.slice(0,16)});
    }catch(x){return '{"a":[]}';}})()
    """
}
