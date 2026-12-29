import Foundation

/// Qué es el VALOR de una llave (API key, token, secreto) y qué no. Una sola lista para la app y para la página: el detector
/// de la pausa (Navegador.jsPrivada), lo que se puede ocultar y lo que sale del aparato (Direcciones) preguntan aquí.
///  · `formas`: las que se conocen por cómo empiezan.
///  · Suelta: una cadena larga al azar con «API key», «token», «secreto», «clave» o «llave» al lado, en español o en inglés.
/// La palabra sola no es una llave (Hub, Decisión 116): «Create API Key», un ejemplo («sk-tu-llave…»), un número de pedido,
/// el sello de una factura, un commit o un enlace no pausan. Solo contesta sí o no, o tapa: nunca guarda ni manda un valor.
/// Sin iOS: se prueba sola (Pruebas/Llaves); los mismos casos corren en la página (Pruebas/Navegador/pagina.mjs).
enum LlavesReglas {

    /// Una forma por renglón. Mismo texto en Swift y en JavaScript: nada que solo entienda uno de los dos.
    static let formas = #"""
sk-[A-Za-z0-9_-]{20,}
(?:sk|rk)_(?:live|test|prod)_[A-Za-z0-9]{16,}
sk_[A-Za-z0-9]{32,}
whsec_[A-Za-z0-9+/=_-]{20,}
AIza[0-9A-Za-z_-]{30,}
GOCSPX-[A-Za-z0-9_-]{20,}
ya29\.[A-Za-z0-9_-]{30,}
gh[pousr]_[A-Za-z0-9]{30,}
github_pat_[A-Za-z0-9_]{30,}
glpat-[A-Za-z0-9_.-]{20,}
xox[abeprs]-[A-Za-z0-9-]{20,}
xapp-[A-Za-z0-9-]{20,}
EAA[A-Za-z0-9]{40,}
eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}
os_v2_(?:app|org)_[A-Za-z0-9]{30,}
(?:AKIA|ASIA)[A-Z0-9]{16}
(?:npm|hf|gsk|r8|sbp|re|shpat|shpss|dop_v1)_[A-Za-z0-9]{24,}
(?:xai|pplx|tvly)-[A-Za-z0-9-]{24,}
SG\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{30,}
[0-9]{8,10}:AA[A-Za-z0-9_-]{32,}
hooks\.slack\.com/services/T[A-Z0-9]+/B[A-Z0-9]+/[A-Za-z0-9]{20,}
-----BEGIN [A-Z ]*PRIVATE KEY-----
"""#
    /// Lo que se escribe en un ejemplo, no en una llave.
    static let ejemplo = #"(.)\1{5,}|x{4,}|your|example|ejemplo|placeholder|insert|redacted"#
    /// Una cadena larga sin espacios: la candidata a llave suelta.
    static let candidata = #"[A-Za-z0-9][A-Za-z0-9_+/=-]{22,}[A-Za-z0-9=]"#
    /// Lo que la hace una llave, si es lo más cercano antes de ella (o viene justo después).
    static let nombra = #"api[ _-]?keys?|access[ _-]?keys?|private[ _-]?key|signing[ _-]?key|secret|token|credencial|credential|bearer|service[ _-]role|contrase|password|passphrase|\bkeys?\b|\bllaves?\b|\bclaves?\b"#
    /// Lo que dice que es otra cosa: un pedido, una factura, un commit, una huella.
    static let otraCosa = #"palabras?[ -]claves?|claves? (?:de|del) (?:producto|unidad|servicio|rastreo|elector|pa[ií]s)|clave prod|clave unidad|\bkey (?:points|features|takeaways)|\bpedidos?\b|\borden(?:es)?\b|\borders?\b|factura|invoice|folio|\bsello\b|cadena original|rastreo|tracking|\bgu[ií]a\b|\bcommits?\b|\bsha-?(?:1|256|512)?\b|checksum|\bhash\b|digest|\bmd5\b|transacci|transaction|request[ _-]?id|\breservas?\b|booking|confirmaci|confirmation|recibo|receipt|referencia|reference|n[uú]mero de serie|serial number|contrato|contract"#
    static let enlace = #"[A-Za-z][A-Za-z0-9+.-]*://[^\s<>"'`]+"#
    static let antes = 120, despues = 40

    static let tapada = "«llave tapada»"

    // MARK: - En la app

    private static func re(_ p: String, _ o: NSRegularExpression.Options = []) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: o) }
    private static let reFormas = re("(^|[^A-Za-z0-9])(" + formas.split(separator: "\n").joined(separator: "|") + ")")
    private static let reEjemplo = re(ejemplo, .caseInsensitive)
    private static let reCandidata = re(candidata)
    private static let reNombra = re(nombra, .caseInsensitive)
    private static let reOtra = re(otraCosa, .caseInsensitive)
    private static let reEnlace = re(enlace)

    static func hay(_ t: String) -> Bool { !tramos(t).isEmpty }
    /// El texto con cada llave tapada. Lo demás queda igual.
    static func tapar(_ t: String) -> String {
        guard t.utf16.count >= 20 else { return t }
        var o = t as NSString
        for r in tramos(t).sorted(by: { $0.location > $1.location }) { o = o.replacingCharacters(in: r, with: tapada) as NSString }
        return o as String
    }

    private static func tramos(_ t: String) -> [NSRange] {
        let s = t as NSString, todo = NSRange(location: 0, length: s.length)
        guard s.length >= 20 else { return [] }
        var l: [NSRange] = []
        for m in reFormas.matches(in: t, range: todo) {
            let r = m.range(at: 2)
            if !esEjemplo(s.substring(with: r)) { l.append(r) }
        }
        let enlaces = reEnlace.matches(in: t, range: todo).map(\.range)
        for m in reCandidata.matches(in: t, range: todo) {
            let r = m.range
            if l.contains(where: { NSIntersectionRange($0, r).length > 0 }) || enlaces.contains(where: { NSIntersectionRange($0, r).length > 0 }) { continue }
            let c = s.substring(with: r)
            guard azar(c), !esEjemplo(c) else { continue }
            let a = max(0, r.location - antes), z = r.location + r.length
            if laNombran(antes: s.substring(with: NSRange(location: a, length: r.location - a)),
                         despues: s.substring(with: NSRange(location: z, length: min(despues, s.length - z)))) { l.append(r) }
        }
        return l
    }

    private static func laNombran(antes: String, despues: String) -> Bool {
        func ultima(_ x: NSRegularExpression, _ t: String) -> Int {
            x.matches(in: t, range: NSRange(location: 0, length: (t as NSString).length)).last.map { $0.range.location + $0.range.length } ?? -1
        }
        let si = ultima(reNombra, antes), no = ultima(reOtra, antes)
        if si >= 0 || no >= 0 { return si > no }
        return ultima(reNombra, despues) >= 0
    }

    private static func pedazos(_ c: String) -> [String] { c.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.map(String.init) }
    /// Palabras y números cortos con guiones («sk-loading-spinner-2»): se lee, no es una llave.
    private static func seLee(_ c: String) -> Bool {
        pedazos(c).allSatisfy { p in p.allSatisfy(\.isNumber) ? p.count <= 4 : p.count <= 14 && p.allSatisfy(\.isLetter) }
    }
    static func esEjemplo(_ c: String) -> Bool {
        if c.hasPrefix("-----") { return false }
        return seLee(c) || reEjemplo.firstMatch(in: c, range: NSRange(location: 0, length: (c as NSString).length)) != nil
    }
    /// ¿Hecha al azar? Mezcla letras y números y cambia seguido entre minúscula, mayúscula y número.
    static func azar(_ c: String) -> Bool {
        if c.hasPrefix("0x"), c.count <= 42 { return false }   // la dirección de un contrato o una cartera
        let u = Array(pedazos(c).joined().utf8)
        func clase(_ b: UInt8) -> Int { b < 58 ? 0 : b < 91 ? 1 : 2 }
        let numeros = u.filter { clase($0) == 0 }.count
        guard u.count >= 20, numeros >= 2, u.count - numeros >= 3, !seLee(c) else { return false }
        var cambios = 0
        for i in 1..<u.count where clase(u[i]) != clase(u[i - 1]) { cambios += 1 }
        return cambios * 4 >= u.count
    }

    // MARK: - En la página

    /// Lo mismo, en el mundo de la app dentro de la página: window.__almaLlaves.hay(texto). `__X__` son las listas de arriba.
    static var js: String {
        func texto(_ s: String) -> String {
            (try? JSONEncoder().encode(s)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
        }
        return [("FORMAS", formas.split(separator: "\n").joined(separator: "|")), ("EJEMPLO", ejemplo), ("CANDIDATA", candidata), ("NOMBRA", nombra),
                ("OTRA", otraCosa), ("ENLACE", enlace), ("ANTES", String(antes)), ("DESPUES", String(despues))]
            .reduce(jsMolde) { $0.replacingOccurrences(of: "__" + $1.0 + "__", with: texto($1.1)) }
    }
    static let jsMolde = #"""
(function(){
  if (window.__almaLlaves) return;
  var FORMAS = new RegExp('(^|[^A-Za-z0-9])(' + __FORMAS__ + ')', 'g'), EJEMPLO = new RegExp(__EJEMPLO__, 'i'), CANDIDATA = new RegExp(__CANDIDATA__, 'g'),
      NOMBRA = new RegExp(__NOMBRA__, 'gi'), OTRA = new RegExp(__OTRA__, 'gi'), ENLACE = new RegExp(__ENLACE__, 'g'), ANTES = +__ANTES__, DESPUES = +__DESPUES__;
  function pedazos(c) { return c.split(/[^A-Za-z0-9]+/).filter(Boolean); }
  function seLee(c) { return pedazos(c).every(function (p) { return /^(\d{1,4}|[A-Za-z]{1,14})$/.test(p); }); }
  function esEjemplo(c) { return c.slice(0, 5) !== '-----' && (seLee(c) || EJEMPLO.test(c)); }
  function clase(x) { return x < 58 ? 0 : x < 91 ? 1 : 2; }
  function azar(c) {
    if (c.slice(0, 2) === '0x' && c.length <= 42) return false;
    var u = pedazos(c).join(''), numeros = u.replace(/\D/g, '').length, cambios = 0;
    if (u.length < 20 || numeros < 2 || u.length - numeros < 3 || seLee(c)) return false;
    for (var i = 1; i < u.length; i++) if (clase(u.charCodeAt(i)) !== clase(u.charCodeAt(i - 1))) cambios++;
    return cambios * 4 >= u.length;
  }
  function ultima(re, t) { var m, f = -1; re.lastIndex = 0; while ((m = re.exec(t))) f = m.index + m[0].length; return f; }
  function laNombran(antes, despues) {
    var si = ultima(NOMBRA, antes), no = ultima(OTRA, antes);
    return si >= 0 || no >= 0 ? si > no : ultima(NOMBRA, despues) >= 0;
  }
  window.__almaLlaves = {
    /* ¿Hay algo largo que mirar? Para no pedir el texto de alrededor de cada campo. */
    quiza: function (t) { t = String(t || ''); return t.length >= 20 && /[^\s]{20}/.test(t); },
    hay: function (t) {
      t = String(t || ''); if (t.length < 20) return false;
      var m; FORMAS.lastIndex = 0;
      while ((m = FORMAS.exec(t))) if (!esEjemplo(m[2])) return true;
      t = t.replace(ENLACE, function (u) { return u.replace(/[^]/g, ' '); });
      CANDIDATA.lastIndex = 0;
      while ((m = CANDIDATA.exec(t))) {
        var z = m.index + m[0].length;
        if (azar(m[0]) && !esEjemplo(m[0]) && laNombran(t.slice(Math.max(0, m.index - ANTES), m.index), t.slice(z, z + DESPUES))) return true;
      }
      return false;
    }
  };
})();
"""#
}
