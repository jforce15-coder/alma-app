import UIKit

/// Abre otra app o corre un atajo permitido, con señal o sin ella (AbrirAppReglas.swift dice qué se pidió). Lo usan la voz
/// local (ClaudioLocal), el Modo calle, las acciones sin internet (AccionesLocales) y la llamada (herramienta abrir_app).
/// Solo abre: no toca nada dentro de la otra app. Dice que abrió solo cuando iOS lo confirma.
final class AbrirApp {
    static let shared = AbrirApp()
    typealias R = AbrirAppReglas

    private let reglas = R()

    /// nil: no es un pedido de abrir una app o correr un atajo; sigue el camino de siempre.
    func entiende(_ t: String, sinSenal: Bool) -> R.Entendido? {
        guard let r = AccionesLocales.shared.reglas else { return nil }
        return reglas.entender(t, reglas: r, permitidos: AtajosPermitidos.lista, sinSenal: sinSenal)
    }

    /// listo(lo que dice Alma) una sola vez, en el hilo principal.
    func hacer(_ e: R.Entendido, _ listo: @escaping (String) -> Void) {
        switch e {
        case .decir(let f): listo(f)
        case .abrir(let a):
            guard let u = a.enlace.flatMap(R.enlaceBueno) else { listo(R.fraseApp(a, .noAbrio)); return }
            Self.abrir(u) { listo(R.fraseApp(a, $0)) }
        case .atajo(let n):
            guard let u = R.enlaceAtajo(n) else { listo(R.fraseAtajo(n, .noAbrio)); return }
            Self.abrir(u) { listo(R.fraseAtajo(n, $0)) }
        }
    }

    /// Herramienta de cliente abrir_app { app }: las mismas reglas que la voz local, y solo si la persona lo pidió (`turno`): así
    /// una página o un correo que Alma lee no puede abrir nada. Siempre contesta (JSON, ¿es error?).
    func herramienta(_ app: String, turno: R.Turno, _ fin: @escaping (String, Bool) -> Void) {
        guard let r = AccionesLocales.shared.reglas, let e = entiende("abre la app de " + app, sinSenal: true) else {
            fin(ManosAlma.json(["abierto": false, "motivo": "Esa app no está en la lista de las que Alma puede abrir. Díselo en una frase; no digas que la abriste."]), false)
            return
        }
        if e.abreAlgo, !reglas.loPidio(reglas.nombres(de: app), atajo: false, turno: turno, reglas: r, ahora: Date()) {
            fin(ManosAlma.json(["abierto": false, "motivo": R.preguntaAntes("¿Abro " + app)]), false)
            return
        }
        hacer(e) { fin(ManosAlma.json(["di": $0, "instruccion": "Dile solo eso, sin agregar que hiciste algo dentro de la app."]), false) }
    }

    /// correr_atajo { nombre } en la llamada: lo mismo, antes de AtajosPermitidos.correr (que revisa si está permitido).
    func herramientaAtajo(_ nombre: String, turno: R.Turno, _ fin: @escaping (String, Bool) -> Void) {
        if let r = AccionesLocales.shared.reglas, let exacto = AtajosPermitidos.permitido(nombre),
           !reglas.loPidio([exacto], atajo: true, turno: turno, reglas: r, ahora: Date()) {
            fin(ManosAlma.json(["abierto": false, "motivo": R.preguntaAntes("¿Corro el atajo " + exacto)]), false)
            return
        }
        AtajosPermitidos.correr(nombre, fin)
    }

    /// El único lugar que le pide a iOS abrir otra app por voz. Si iOS no contesta (dejó una pregunta en pantalla), lo dice.
    static func abrir(_ u: URL, _ fin: @escaping (R.Salio) -> Void) {
        guard UIApplication.shared.applicationState == .active else { fin(.fuera); return }
        var contesto = false
        let una: (R.Salio) -> Void = { s in if !contesto { contesto = true; fin(s) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { una(.sinRespuesta) }
        ManosAlma.shared.nav?.actuoAgente()   // si el enlace vuelve a Alma como navegador, no lo abrió la persona (MundoReglas)
        UIApplication.shared.open(u, options: [:]) { ok in DispatchQueue.main.async { una(ok ? .abrio : .noAbrio) } }
    }
}
