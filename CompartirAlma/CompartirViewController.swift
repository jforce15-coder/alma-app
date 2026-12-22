import UIKit
import UniformTypeIdentifiers

/// «Alma» en la hoja de Compartir (CompartirReglas): toma el texto o el enlace, lo deja en el llavero compartido, dice que
/// quedó guardada y se cierra sola. Un toque. Sin internet, sin la sesión del Hub y sin pedir nada.
@objc(CompartirViewController)
final class CompartirViewController: UIViewController {
    private let letrero = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        let caja = UIView()
        caja.backgroundColor = .secondarySystemBackground
        caja.layer.cornerRadius = 26
        caja.layer.cornerCurve = .continuous
        letrero.font = .preferredFont(forTextStyle: .headline)
        letrero.adjustsFontForContentSizeCategory = true
        letrero.numberOfLines = 0
        letrero.textAlignment = .center
        letrero.text = "Guardando en Notas"
        for v in [caja, letrero] { v.translatesAutoresizingMaskIntoConstraints = false }
        view.addSubview(caja)
        caja.addSubview(letrero)
        NSLayoutConstraint.activate([
            caja.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            caja.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            caja.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -48),
            letrero.topAnchor.constraint(equalTo: caja.topAnchor, constant: 24),
            letrero.bottomAnchor.constraint(equalTo: caja.bottomAnchor, constant: -24),
            letrero.leadingAnchor.constraint(equalTo: caja.leadingAnchor, constant: 28),
            letrero.trailingAnchor.constraint(equalTo: caja.trailingAnchor, constant: -28)
        ])
        Task { await guardar() }
    }

    private func guardar() async {
        let entradas = (extensionContext?.inputItems ?? []).compactMap { $0 as? NSExtensionItem }
        var partes: [String] = [], enlace: String?, sinLeer = 0
        for p in entradas.flatMap({ $0.attachments ?? [] }) {
            if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                if let t = await cargar(p, .plainText) { partes.append(t) } else { sinLeer += 1 }
            } else if p.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                enlace = await cargar(p, .url) ?? enlace
            } else if p.hasItemConformingToTypeIdentifier(UTType.rtf.identifier) {
                if let t = await cargar(p, .rtf) { partes.append(t) } else { sinLeer += 1 }
            } else { sinLeer += 1 }
        }
        if partes.isEmpty { partes = entradas.compactMap { $0.attributedContentText?.string } }
        if CompartirReglas.faltaLaNota(partes, enlace: enlace) { return terminar(CompartirReglas.soloEnlace, segundos: 5) }
        guard let texto = CompartirReglas.texto(partes, enlace: enlace) else { return terminar(CompartirReglas.vacia, segundos: 2.5) }
        guard CompartirLlavero.guardar(texto) else { return terminar(CompartirReglas.noPude, segundos: 4) }
        if sinLeer > 0 { terminar(CompartirReglas.sinAdjuntos, segundos: 3.5) } else { terminar(CompartirReglas.guardada, segundos: 0.9) }
    }

    /// Una app puede dar el texto como String, como datos, como archivo .txt o con formato: todo sale como texto.
    private func cargar(_ p: NSItemProvider, _ tipo: UTType) async -> String? {
        await withCheckedContinuation { listo in
            p.loadItem(forTypeIdentifier: tipo.identifier, options: nil) { v, _ in
                switch v {
                case let s as String: listo.resume(returning: s)
                case let a as NSAttributedString: listo.resume(returning: a.string)
                case let u as URL: listo.resume(returning: u.isFileURL ? (try? String(contentsOf: u, encoding: .utf8)) : u.absoluteString)
                case let d as Data where tipo == .rtf:
                    listo.resume(returning: (try? NSAttributedString(data: d, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil))?.string)
                case let d as Data: listo.resume(returning: String(data: d, encoding: .utf8))
                default: listo.resume(returning: nil)
                }
            }
        }
    }

    private func terminar(_ aviso: String, segundos: Double) {
        letrero.text = aviso
        UIAccessibility.post(notification: .announcement, argument: aviso)
        DispatchQueue.main.asyncAfter(deadline: .now() + segundos) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }
}
