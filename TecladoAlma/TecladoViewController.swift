import GameController
import SwiftUI
import UIKit

/// El Teclado de Alma (Hub specs/2026-12-17-alma-teclado, T1): la Barrita de Alma (la roca, una línea de estado, Deshacer,
/// Mejora, mostrar u ocultar las letras y el globo) y, debajo, unas letras simples para escribir sin teclado físico.
/// La lógica está en TecladoAlmaReglas (con su prueba). Reglas de la casa:
///   · Nada sale del teclado sin un toque: la única llamada a la red es pedirAlHub, y solo la abre tocoMejora.
///   · No se guarda el texto: la sesión de red es efímera (sin caché en disco) y lo único que queda es, en memoria, el último
///     cambio para Deshacer. En el llavero compartido solo hay números (la medida).
///   · Sin teclas físicas ni reuso de teclas (regla 4.4.1 de Apple): los comandos son botones, nunca atajos de teclado.
///     Sin portapapeles en T1.
final class TecladoViewController: UIInputViewController {
    private let barrita = UIStackView()
    private let estado = UILabel()
    private let botonMejora = UIButton(type: .system)
    private let botonDeshacer = UIButton(type: .system)
    private let botonLetras = UIButton(type: .system)
    private let botonGlobo = UIButton(type: .system)
    private let letras = UIStackView()
    private var teclasLetra: [Tecla] = []
    private var botonMayus: Tecla?
    private var botonNumeros: Tecla?
    private var alto: NSLayoutConstraint?
    private var mayus = false
    private var numeros = false
    private var pensando = false
    private var cambio: TecladoAlmaReglas.Cambio?
    private var borrador: Timer?
    private let claveLetras = "teclado_letras"

    private var fisico: Bool { GCKeyboard.coalesced != nil }
    /// Las teclas como las del sistema: blancas en claro, grises en oscuro.
    private static let colorTecla = UIColor(dynamicProvider: { t in t.userInterfaceStyle == .dark ? UIColor(white: 0.42, alpha: 1) : UIColor.white })

    // MARK: - Armar

    override func viewDidLoad() {
        super.viewDidLoad()
        inputView?.allowsSelfSizing = true
        armarBarrita()
        armarLetras()
        let raiz = UIStackView(arrangedSubviews: [barrita, letras])
        raiz.axis = .vertical
        raiz.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(raiz)
        NSLayoutConstraint.activate([
            raiz.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            raiz.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            raiz.topAnchor.constraint(equalTo: view.topAnchor),
            raiz.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor),
            barrita.heightAnchor.constraint(equalToConstant: CGFloat(TecladoAlmaReglas.altoBarrita))
        ])
        let a = view.heightAnchor.constraint(equalToConstant: CGFloat(TecladoAlmaReglas.alto(letras: true)))
        a.priority = UILayoutPriority(999)
        a.isActive = true
        alto = a
        ponerLetras()
        refrescar()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        botonGlobo.isHidden = !needsInputModeSwitchKey
    }

    /// Cada vez que sale la barrita se anota la medida (números, sin texto y sin red): ¿salió con el teclado físico puesto?
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        ponerLetras()
        refrescar()
        let m = TecladoAlmaReglas.anotar(TecladoLlavero.medida(), fisico: fisico, alto: Int(view.bounds.height), ahora: Date().timeIntervalSince1970)
        TecladoLlavero.guardarMedida(m)
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        refrescar()
    }

    private func armarBarrita() {
        barrita.axis = .horizontal
        barrita.alignment = .center
        barrita.spacing = 8
        barrita.isLayoutMarginsRelativeArrangement = true
        barrita.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)

        // La Alma oficial (una sola roca: RocaAlma), quieta y sin reloj de animación.
        let roca = UIHostingController(rootView: RocaAlma(diametro: 26, fija: true))
        roca.view.backgroundColor = .clear
        roca.view.isUserInteractionEnabled = false
        roca.view.accessibilityLabel = "Alma"
        addChild(roca)
        roca.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            roca.view.widthAnchor.constraint(equalToConstant: 32),
            roca.view.heightAnchor.constraint(equalToConstant: 32)
        ])

        estado.font = .preferredFont(forTextStyle: .footnote)
        estado.textColor = .secondaryLabel
        estado.numberOfLines = 2
        estado.adjustsFontSizeToFitWidth = true
        estado.minimumScaleFactor = 0.8
        estado.setContentHuggingPriority(.defaultLow, for: .horizontal)
        estado.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        var cd = UIButton.Configuration.gray()
        cd.title = "Deshacer"
        cd.image = UIImage(systemName: "arrow.uturn.backward")
        cd.imagePadding = 4
        cd.cornerStyle = .capsule
        botonDeshacer.configuration = cd
        botonDeshacer.addTarget(self, action: #selector(tocoDeshacer), for: .touchUpInside)

        var cm = UIButton.Configuration.filled()
        cm.title = "Mejora"
        cm.baseBackgroundColor = .label
        cm.baseForegroundColor = .systemBackground
        cm.cornerStyle = .capsule
        botonMejora.configuration = cm
        botonMejora.accessibilityHint = "Alma mejora lo escrito en tu tono"
        botonMejora.addTarget(self, action: #selector(tocoMejora), for: .touchUpInside)

        botonLetras.setImage(UIImage(systemName: "keyboard"), for: .normal)
        botonLetras.accessibilityLabel = "Mostrar u ocultar las letras"
        botonLetras.addTarget(self, action: #selector(tocoLetras), for: .touchUpInside)

        botonGlobo.setImage(UIImage(systemName: "globe"), for: .normal)
        botonGlobo.accessibilityLabel = "Siguiente teclado"
        botonGlobo.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)

        [roca.view, estado, botonDeshacer, botonMejora, botonLetras, botonGlobo].forEach { barrita.addArrangedSubview($0) }
        roca.didMove(toParent: self)
        [botonDeshacer, botonMejora, botonLetras, botonGlobo].forEach { $0.setContentHuggingPriority(.required, for: .horizontal) }
    }

    private func armarLetras() {
        letras.axis = .vertical
        letras.distribution = .fillEqually
        letras.spacing = 8
        letras.isLayoutMarginsRelativeArrangement = true
        letras.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 6, trailing: 4)
        for (i, teclas) in TecladoAlmaReglas.filasLetras.enumerated() {
            var fs: [UIView] = teclas.map { t -> UIView in
                let b = tecla(t) { [weak self] x in self?.escribir(b: x) }
                teclasLetra.append(b)
                return b
            }
            if i == 2 {
                let m = tecla("⇧") { [weak self] _ in self?.alternarMayus() }
                m.accessibilityLabel = "Mayúscula"
                botonMayus = m
                let borrar = tecla("⌫") { _ in }
                borrar.accessibilityLabel = "Borrar"
                borrar.addTarget(self, action: #selector(empiezaBorrar), for: .touchDown)
                borrar.addTarget(self, action: #selector(terminaBorrar), for: [.touchUpInside, .touchUpOutside, .touchCancel])
                fs.insert(m, at: 0)
                fs.append(borrar)
            }
            letras.addArrangedSubview(hilera(fs))
        }
        let num = tecla("123") { [weak self] _ in self?.alternarNumeros() }
        num.accessibilityLabel = "Números"
        botonNumeros = num
        let espacio = tecla("espacio") { [weak self] _ in self?.textDocumentProxy.insertText(" ") }
        let punto = tecla(".") { [weak self] _ in self?.textDocumentProxy.insertText(".") }
        let coma = tecla(",") { [weak self] _ in self?.textDocumentProxy.insertText(",") }
        let salto = tecla("↵") { [weak self] _ in self?.textDocumentProxy.insertText("\n") }
        salto.accessibilityLabel = "Intro"
        let abajo = UIStackView(arrangedSubviews: [num, coma, espacio, punto, salto])
        abajo.spacing = 6
        abajo.distribution = .fill
        for v in [num, coma, punto, salto] { v.widthAnchor.constraint(equalTo: abajo.widthAnchor, multiplier: 0.11).isActive = true }
        letras.addArrangedSubview(abajo)
    }

    private func hilera(_ vs: [UIView]) -> UIStackView {
        let s = UIStackView(arrangedSubviews: vs)
        s.spacing = 6
        s.distribution = .fillEqually
        return s
    }

    private func tecla(_ t: String, _ accion: @escaping (Tecla) -> Void) -> Tecla {
        let b = Tecla(type: .system)
        b.valor = t
        b.accion = accion
        b.setTitle(t, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: t.count > 1 ? 16 : 22)
        b.setTitleColor(.label, for: .normal)
        b.backgroundColor = TecladoViewController.colorTecla
        b.layer.cornerRadius = 6
        b.addTarget(self, action: #selector(tocoTecla(_:)), for: .touchUpInside)
        return b
    }

    // MARK: - Escribir

    @objc private func tocoTecla(_ b: Tecla) { b.accion?(b) }

    private func escribir(b: Tecla) {
        textDocumentProxy.insertText(TecladoAlmaReglas.tecla(b.valor, mayus: mayus && !numeros))
        if mayus { mayus = false; retitular() }
    }

    private func alternarMayus() { mayus.toggle(); retitular() }
    private func alternarNumeros() { numeros.toggle(); mayus = false; retitular() }

    private func retitular() {
        let filas = numeros ? TecladoAlmaReglas.filasNumeros : TecladoAlmaReglas.filasLetras
        let todas = filas.flatMap { $0 }
        for (i, b) in teclasLetra.enumerated() where i < todas.count {
            b.valor = todas[i]
            b.setTitle(TecladoAlmaReglas.tecla(todas[i], mayus: mayus && !numeros), for: .normal)
        }
        botonNumeros?.setTitle(numeros ? "abc" : "123", for: .normal)
        botonMayus?.backgroundColor = mayus ? UIColor.systemGray3 : TecladoViewController.colorTecla
    }

    @objc private func empiezaBorrar() {
        textDocumentProxy.deleteBackward()
        borrador?.invalidate()
        borrador = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.borrador = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in self?.textDocumentProxy.deleteBackward() }
        }
    }

    @objc private func terminaBorrar() { borrador?.invalidate(); borrador = nil }

    @objc private func tocoLetras() {
        let ahora = !TecladoAlmaReglas.mostrarLetras(fisico: fisico, eleccion: eleccionLetras)
        UserDefaults.standard.set(ahora, forKey: claveLetras)
        ponerLetras()
    }

    private var eleccionLetras: Bool? { UserDefaults.standard.object(forKey: claveLetras) as? Bool }

    private func ponerLetras() {
        let ver = TecladoAlmaReglas.mostrarLetras(fisico: fisico, eleccion: eleccionLetras)
        letras.isHidden = !ver
        alto?.constant = CGFloat(TecladoAlmaReglas.alto(letras: ver))
        botonLetras.setImage(UIImage(systemName: ver ? "keyboard.chevron.compact.down" : "keyboard"), for: .normal)
    }

    // MARK: - Mejora y Deshacer

    private var campoPermitido: Bool {
        let p = textDocumentProxy
        let seguro = p.isSecureTextEntry ?? false
        let tipo: UITextContentType? = p.textContentType ?? nil
        let sensibles: [UITextContentType] = [.password, .newPassword, .oneTimeCode, .creditCardNumber]
        return TecladoAlmaReglas.campoPermitido(seguro: seguro, sensible: tipo.map { sensibles.contains($0) } ?? false)
    }

    private func estadoBase() -> (texto: String, mejora: Bool) {
        let permitido = campoPermitido
        let acceso = hasFullAccess
        let ficha = acceso && permitido && TecladoAlmaReglas.fichaValida(TecladoLlavero.leer("ficha"))
        return TecladoAlmaReglas.estado(acceso: acceso, ficha: ficha, permitido: permitido)
    }

    private func refrescar() {
        guard !pensando else { return }
        let e = estadoBase()
        if !e.mejora || estado.text == nil || estado.text == TecladoAlmaReglas.avisoInicio { estado.text = e.texto }
        botonMejora.isEnabled = e.mejora
        botonDeshacer.isHidden = !TecladoAlmaReglas.puedeDeshacer(cambio, antesAhora: textDocumentProxy.documentContextBeforeInput)
    }

    private func decir(_ t: String) { estado.text = t }

    @objc private func tocoMejora() {
        guard !pensando else { return }
        let e = estadoBase()
        guard e.mejora else { decir(e.texto); return }
        planear(yaMovi: false)
    }

    private func planear(yaMovi: Bool) {
        let p = textDocumentProxy
        let plan = TecladoAlmaReglas.plan(antes: p.documentContextBeforeInput, despues: p.documentContextAfterInput, seleccion: p.selectedText, yaMovi: yaMovi)
        switch plan {
        case .alFinal(let n):
            p.adjustTextPosition(byCharacterOffset: n)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.planear(yaMovi: true) }
        case .nada(let aviso):
            decir(aviso)
        case .seleccion, .antes:
            pedirAlHub(plan)
        }
    }

    private func pedirAlHub(_ plan: TecladoAlmaReglas.Plan) {
        guard let texto = TecladoAlmaReglas.textoDe(plan), let url = TecladoAlmaReglas.urlValida(TecladoLlavero.leer("url")),
              let cuerpo = TecladoAlmaReglas.pedido(ficha: TecladoLlavero.leer("ficha"), comando: .mejora, texto: texto, fisico: fisico,
                                                    ipad: UIDevice.current.userInterfaceIdiom == .pad, alto: Int(view.bounds.height)),
              let datos = try? JSONSerialization.data(withJSONObject: cuerpo) else { decir(TecladoAlmaReglas.avisoSinFicha); return }
        pensando = true
        botonMejora.isEnabled = false
        decir(TecladoAlmaReglas.avisoPensando)
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.timeoutInterval = TecladoAlmaReglas.espera
        r.cachePolicy = .reloadIgnoringLocalCacheData
        r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        r.httpBody = datos
        let red = URLSession(configuration: .ephemeral)
        red.dataTask(with: r) { [weak self] d, _, _ in
            let j = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { self?.llego(TecladoAlmaReglas.respuesta(j), plan: plan) }
        }.resume()
        red.finishTasksAndInvalidate()
    }

    private func llego(_ r: TecladoAlmaReglas.Respuesta, plan: TecladoAlmaReglas.Plan) {
        pensando = false
        defer { refrescar() }
        let mejorado: String
        switch r {
        case .aviso(let a): decir(a); return
        case .texto(let t): mejorado = t
        }
        let p = textDocumentProxy
        guard TecladoAlmaReglas.sigueIgual(plan, antesAhora: p.documentContextBeforeInput, seleccionAhora: p.selectedText),
              let original = TecladoAlmaReglas.textoDe(plan) else { decir(TecladoAlmaReglas.avisoCambio); return }
        let nuevo = TecladoAlmaReglas.armar(original: original, mejorado: mejorado)
        if nuevo == original { decir(TecladoAlmaReglas.avisoIgual); return }
        if case .seleccion = plan { p.insertText(nuevo) } else { aplicar(TecladoAlmaReglas.edicion(de: original, a: nuevo)) }
        cambio = TecladoAlmaReglas.Cambio(antes: original, despues: nuevo)
        TecladoLlavero.guardarMedida(TecladoAlmaReglas.anotarMejora(TecladoLlavero.medida()))
        decir(TecladoAlmaReglas.avisoListo)
    }

    private func aplicar(_ e: TecladoAlmaReglas.Edicion) {
        for _ in 0..<e.borrar { textDocumentProxy.deleteBackward() }
        if !e.poner.isEmpty { textDocumentProxy.insertText(e.poner) }
    }

    @objc private func tocoDeshacer() {
        defer { refrescar() }
        guard let c = cambio, TecladoAlmaReglas.puedeDeshacer(c, antesAhora: textDocumentProxy.documentContextBeforeInput) else { cambio = nil; return }
        aplicar(TecladoAlmaReglas.edicion(de: c.despues, a: c.antes))
        cambio = nil
        decir(TecladoAlmaReglas.avisoDeshecho)
    }
}

/// Una tecla de las letras: lo que escribe y qué hace al tocarla.
final class Tecla: UIButton {
    var valor = ""
    var accion: ((Tecla) -> Void)?
}
