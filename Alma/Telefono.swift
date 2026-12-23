import Contacts
import UIKit

/// Hace lo que se entendió en TelefonoReglas.swift (maneja el teléfono con la voz) y devuelve la frase, que siempre sale de cómo
/// quedó. Igual con señal y sin señal. Lo usan la voz local (ClaudioLocal), el Modo calle y AccionesLocales.
/// · Nunca llama ni manda sola: abre la llamada (iOS pregunta) o deja el mensaje escrito (la persona toca Enviar).
/// · Contactos se lee aquí, en el teléfono, solo para el nombre que dijo: no se guarda, no sale al Hub ni a las trazas. Las
///   frases solo repiten el nombre que dijo la persona, nunca uno de la agenda (pueden ir al Hub o a una notificación).
/// · Los enlaces salen solo de TelefonoReglas; se abren con AbrirApp.abrir (dice que abrió solo si iOS lo confirma).
final class Telefono {
    static let shared = Telefono()
    typealias R = TelefonoReglas

    private let reglas = R()
    private let store = CNContactStore()

    /// nil: no es de aquí; sigue el camino de siempre.
    func entiende(_ t: String) -> R.Entendido? {
        guard let r = AccionesLocales.shared.reglas else { return nil }
        return reglas.entender(t, reglas: r)
    }

    /// listo(lo que dice Alma) una sola vez, en el hilo principal.
    func hacer(_ e: R.Entendido, _ listo: @escaping (String) -> Void) {
        let decir: (String) -> Void = { f in DispatchQueue.main.async { listo(f) } }
        switch e {
        case .decir(let f): decir(f)
        case .hacer(.brillo(let b)):
            DispatchQueue.main.async {
                let v = R.brilloNuevo(b, actual: Double(UIScreen.main.brightness))
                UIScreen.main.brightness = CGFloat(v)
                listo(R.fraseBrillo(v))
            }
        case .hacer(.ir(let d, let m)):
            guard let u = R.enlaceIr(d, m) else { decir(R.noArme); return }
            DispatchQueue.main.async { AbrirApp.abrir(u) { listo(R.fraseIr(d, m, Self.salio($0))) } }
        case .hacer(.llamar(let n, let video)):
            contacto(n, decir) { _, numero in
                guard let u = R.enlaceLlamar(numero, video: video) else { listo(R.noArme); return }
                AbrirApp.abrir(u) { listo(R.fraseLlamar(n, video: video, Self.salio($0))) }
            }
        case .hacer(.mensaje(let n, let texto, let whatsapp)):
            contacto(n, decir) { _, numero in
                let pais = Locale.current.region?.identifier
                guard let u = R.enlaceMensaje(numero, texto: texto, whatsapp: whatsapp, pais: pais) else { listo(R.noArme); return }
                let conNumero = !whatsapp || R.numeroInternacional(numero, pais: pais) != nil
                AbrirApp.abrir(u) { listo(R.fraseMensaje(n, whatsapp: whatsapp, conNumero: conNumero, Self.salio($0))) }
            }
        }
    }

    private static func salio(_ s: AbrirAppReglas.Salio) -> R.Salio {
        switch s { case .abrio: return .abrio; case .noAbrio: return .noAbrio; case .fuera: return .fuera; case .sinRespuesta: return .sinRespuesta }
    }

    /// Busca el nombre en Contactos (fuera del hilo principal) y sigue en el principal con el nombre y el número; si no, dice por qué.
    private func contacto(_ dicho: String, _ decir: @escaping (String) -> Void, _ seguir: @escaping (String, String) -> Void) {
        switch FotosContactos.permiso(estado: CNContactStore.authorizationStatus(for: .contacts).rawValue) {
        case .negado: decir(R.sinPermiso)
        case .pedir:
            store.requestAccess(for: .contacts) { [weak self] ok, _ in
                guard ok, let self else { decir(R.sinPermiso); return }
                self.buscar(dicho, decir, seguir)
            }
        case .leer: buscar(dicho, decir, seguir)
        }
    }

    private func buscar(_ dicho: String, _ decir: @escaping (String) -> Void, _ seguir: @escaping (String, String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [store] in
            let llaves = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactMiddleNameKey, CNContactNicknameKey, CNContactPhoneNumbersKey] as [CNKeyDescriptor]
            var todos: [R.Contacto] = []
            try? store.enumerateContacts(with: CNContactFetchRequest(keysToFetch: llaves)) { c, _ in
                guard !c.phoneNumbers.isEmpty || !c.givenName.isEmpty else { return }
                let nombre = [c.givenName, c.middleName, c.familyName].filter { !$0.isEmpty }.joined(separator: " ")
                todos.append(R.Contacto(nombre: nombre, pila: c.givenName, apodo: c.nickname,
                                        telefonos: c.phoneNumbers.map { ($0.label ?? "", $0.value.stringValue) }))
            }
            let e = R.elegir(dicho, en: todos)
            if case .uno(let nombre, let numero) = e { DispatchQueue.main.async { seguir(nombre, numero) }; return }
            decir(R.fraseEleccion(e, dicho: dicho) ?? R.noArme)
        }
    }
}
