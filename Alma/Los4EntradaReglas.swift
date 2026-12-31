import Foundation

/// Los 4 señalan bien en una página de entrar (Juan, 31-dic-2026: «abrí una pestaña de Facebook donde me pedía login y me
/// circuló donde dice forget my password… lo que debería haberse circulado es llena aquí tu usuario o llena aquí tu
/// contraseña y después solo indicar y se va»).
///  · Un paso a la vez: el usuario o correo si está vacío, luego la contraseña si está vacía, luego el botón de entrar.
///  · Nunca «¿olvidaste tu contraseña?», crear cuenta, ayuda ni entrar con otra red. Si no se sabe cuál es, no se señala nada.
///  · Se señala un momento y se quita solo, o en cuanto Juan pone el cursor. Mientras está, se vuelve a medir: si la página se
///    acomodó, el recuadro va con el campo, y si el campo ya no está, se quita (antes se quedaba quieto sobre lo que subía).
///  · De un campo solo se mira si está vacío: nunca lo escrito ni cuánto. Nada sale del teléfono.
/// Lógica pura: Pruebas/Los4Senalan; el JavaScript, en un navegador de verdad: Pruebas/Los4Senalan/entrada.mjs.
enum Los4EntradaReglas {
    /// Los pasos de entrar, en orden (el detalle de la marca).
    enum Paso: String, CaseIterable { case usuario, clave, entrar }

    /// Lo que se vio: si la página es de entrar, el paso que falta con su recuadro y si hay un campo con el cursor.
    struct Vista: Equatable {
        var es = false
        var marca: Los4SenalanReglas.Marca?
        var cursor = false
    }

    enum Num {
        /// Cada cuánto se vuelve a medir lo que se está señalando.
        static let sigue = 0.4
        /// Cada cuánto se mira si ya toca el paso siguiente, y por cuánto tiempo como mucho.
        static let mira = 1.5
        static let tope = 120.0
    }

    static func vista(_ json: String?) -> Vista {
        guard let d = json?.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return Vista() }
        var m = Los4SenalanReglas.marcas(json).first { $0.ayuda == .clave && Paso(rawValue: $0.detalle) != nil }
        m?.entrada = true
        return Vista(es: (o["e"] as? Bool) == true, marca: m, cursor: (o["f"] as? Bool) == true)
    }

    /// ¿Se señala ahora? Un paso, una vez por página (`ya`), y nunca con Juan escribiendo.
    static func toca(_ v: Vista, escribe: Bool, ya: Set<String>, pedido: Bool) -> Los4SenalanReglas.Marca? {
        guard v.es, !escribe, let m = v.marca, pedido || !ya.contains(m.detalle) else { return nil }
        return m
    }

    /// Lo que ya se señala, un momento después: el mismo paso donde esté ahora, o nil para quitarlo (lo tocó, ya lo llenó, se fue).
    static func sigue(_ antes: Los4SenalanReglas.Marca, _ v: Vista, escribe: Bool) -> Los4SenalanReglas.Marca? {
        guard v.es, !escribe, let m = v.marca, m.detalle == antes.detalle else { return nil }
        return m
    }

    static func frase(_ detalle: String, sitio: String) -> String? {
        switch Paso(rawValue: detalle) {
        case .usuario: return "Llena aquí tu usuario o correo de \(sitio)."
        case .clave: return "Llena aquí tu contraseña de \(sitio)."
        case .entrar: return "Toca aquí para entrar."
        case nil: return nil
        }
    }

    /// Mira la página y los marcos de su mismo sitio. Un marco de otro sitio no se puede medir: ahí no se señala nada.
    /// Devuelve { a: [un recuadro o ninguno], e: es de entrar, f: hay un campo con el cursor, t: false }.
    static let sondeo = #"""
    (function(){try{
      var NUNCA=/(olvid|forgot|forget|recuper|recover|restablec|reset|no puedo|can.?t |trouble|problem|crea|create|registr|sign ?up|\bjoin\b|[uú]nete|nuev[ao]|\bnew\b|ayuda|help|\b(con|with|usando|using) |google|facebook|apple|microsoft|github|passkey|llave de acceso|\bqr\b|\bsso\b)/i;
      var ENTRAR=/^(log ?in|sign ?in|iniciar sesi[oó]n|inicia sesi[oó]n|entrar|acceder|ingresar|continuar|continue|siguiente|next)$/i;
      var RUTA=/(^|[\/._-])(log-?in|sign-?in|iniciar-?sesion|inicia-?sesion|acceder|ingresar|authenticate|session\/new|identifier)([\/._?#-]|$)/i;
      var USUARIO=/(e-?mail|correo|user|usuario|login|phone|tel[eé]fono|m[oó]vil|celular|identifier|account.?name)/i;
      var OTRO=/(search|buscar|busca|\bq\b|query|newsletter|suscr|subscri|c[oó]digo|\bcode\b|\botp\b|cup[oó]n|coupon|nombre|first.?name|last.?name|full.?name)/i;
      function est(e){return e.ownerDocument.defaultView.getComputedStyle(e);}
      /* Se ve: en su pantalla, con su opacidad y la de sus padres, y sin nada ajeno encima en su centro (su etiqueta flotante sí). */
      function vis(e){var w=e.ownerDocument.defaultView,r=e.getBoundingClientRect();
        if(r.width<6||r.height<6||r.bottom<0||r.top>w.innerHeight||r.right<0||r.left>w.innerWidth)return null;
        var s=est(e);if(s.visibility!=='visible'||s.display==='none')return null;
        for(var o=1,p=e;p&&p.nodeType===1;p=p.parentElement){o*=+est(p).opacity;if(o<0.2)return null;}
        var q=e.ownerDocument.elementFromPoint(r.left+r.width/2,r.top+r.height/2);if(!q)return null;
        if(q===e||e.contains(q))return r;
        var l=q.closest('label');if(l&&(l.control===e||l.contains(e)))return r;
        var g=q.getBoundingClientRect();return q.contains(e)&&g.height<=r.height*1.8?r:null;}
      function pista(e){var l='';try{if(e.labels&&e.labels[0])l=e.labels[0].textContent;}catch(x){}
        return [e.name,e.id,e.placeholder,e.getAttribute('aria-label'),l].join(' ');}
      function dice(b){return String(b.innerText||b.getAttribute('aria-label')||(b.tagName==='INPUT'?b.value:'')||'').replace(/\s+/g,' ').trim();}
      function campos(raiz){return [].slice.call(raiz.querySelectorAll('input'),0,300).filter(function(e){
        return /^(text|email|tel|number|password|)$/.test((e.getAttribute('type')||'').toLowerCase())&&!e.disabled&&!e.readOnly&&vis(e);});}
      function esClave(e){return e.type==='password';}
      function nueva(e){return /new-password/.test(e.getAttribute('autocomplete')||'');}
      function esUsuario(e){var ac=(e.getAttribute('autocomplete')||'').toLowerCase(),p=pista(e);
        if(/username|email|tel/.test(ac))return true;if(OTRO.test(p)&&!USUARIO.test(p))return false;
        return e.type==='email'||e.type==='tel'||USUARIO.test(p);}
      function boton(raiz){var l=[].slice.call(raiz.querySelectorAll('button,input[type=submit],[role=button]'),0,200).filter(function(b){
          var t=dice(b);return !b.disabled&&b.getAttribute('aria-disabled')!=='true'&&t.length<30&&ENTRAR.test(t)&&!NUNCA.test(t)&&vis(b);});
        return l.length===1?l[0]:null;}   // dos que podrían ser: no se sabe cuál
      function mirar(doc,dx,dy){
        var c=campos(doc),k=c.filter(esClave),url=RUTA.test(doc.location.pathname+doc.location.hash);
        if(k.length>1||k.some(nueva))return null;   // crear una cuenta o cambiar la contraseña: no es entrar
        var u=c.filter(function(e){return !esClave(e)&&esUsuario(e);});
        if(!k.length&&!(url&&u.length===1&&c.length<=2))return null;
        /* Lo que rodea a esos campos: su formulario o, sin él, el antepasado más chico que tiene también el botón de entrar. */
        var base=k[0]||u[0],raiz=base.form;
        if(!raiz)for(raiz=base.parentElement;raiz&&raiz!==doc.body&&!boton(raiz);)raiz=raiz.parentElement;
        raiz=raiz||doc.body;
        if(k[0]){u=u.filter(function(e){return raiz.contains(e);});var n=u.length;
          if(campos(raiz).length>3)return null;   // un formulario largo es de registro
          if(u.length>1)u=u.filter(function(e){return /username/.test(e.getAttribute('autocomplete')||'');});
          if(u.length!==1&&n>1)return {e:true};}
        var s='',m=null;
        if(u[0]&&!u[0].value){s='usuario';m=u[0];}
        else if(k[0]&&!k[0].value){s='clave';m=k[0];}
        else{s='entrar';m=boton(raiz);}
        var r=m&&vis(m);
        return {e:true,s:s,r:r?{x:r.left+dx,y:r.top+dy,w:r.width,h:r.height}:null};}
      function cursor(doc){var a=doc.activeElement;return !!a&&/^(INPUT|TEXTAREA)$/.test(a.tagName)&&!/^(submit|button|checkbox|radio)$/.test(a.type||'');}
      var x=mirar(document,scrollX,scrollY),f=cursor(document);
      if(!x)[].slice.call(document.querySelectorAll('iframe'),0,20).some(function(fr){var d=null;try{d=fr.contentDocument;}catch(z){}
        if(!d||!d.body||!d.defaultView)return false;var r=vis(fr);if(!r)return false;
        x=mirar(d,r.left+fr.clientLeft+scrollX,r.top+fr.clientTop+scrollY);if(x)f=cursor(d);return !!x;});
      if(!x)return '{"a":[],"e":false,"f":false,"t":false}';
      return JSON.stringify({a:x.r?[{k:'clave',s:x.s,x:x.r.x,y:x.r.y,w:x.r.w,h:x.r.h}]:[],e:true,f:f,t:false});
    }catch(z){return '{"a":[],"e":false,"f":false,"t":false}';}})()
    """#
}
