#!/bin/bash
# Las revisiones de Health que miran el código, una por paso de testflight.yml: escena · cuenta · figura. Viven aquí y no en el flujo porque
# GitHub rechaza entero un flujo de más de 512.000 bytes (lo cuida .github/revisar-local.py). Cada paso corre además sus pruebas Swift.
# Uso, desde la raíz: bash .github/salud-revisa.sh escena|cuenta|figura
# Sin pipefail a propósito: un «grep | grep .» que encontró algo sigue fallando aunque otra carpeta no esté; y si falta una, se dice.
set -e
for d in Alma/Health Alma/Recursos/Cuerpo Clubs Moments; do [ -d "$d" ] || { echo "::error::Falta la carpeta $d: si la moviste, cámbiala en .github/salud-revisa.sh."; exit 1; }; done
case "${1:-}" in
escena)
  E=Alma/Health/EscenaSalud.swift; V=Alma/Health/SaludVista.swift
  grep -qF 'nonisolated static var prendida: Bool { UserDefaults.standard.bool(forKey: llave) }' "$E" && grep -qF 'nonisolated static var encendida: Bool { prendida && SaludCuenta.puede }' "$E" || { echo "::error file=$E::La escena nace apagada: se prende con alma://salud-escena mientras se prueba en un iPhone y un iPad."; exit 1; }
  grep -qF 'isReduceMotionEnabled' "$E" || { echo "::error file=$E::Con «Reducir movimiento» no hay viaje."; exit 1; }
  if sed -E 's#(^|[[:space:]])//.*$##' "$E" | grep -nE 'EscaneoGuardado|CuerpoPropioModelo|evaluateJavaScript|fullScreenCover|\.repeatForever'; then echo "::error file=$E::La escena solo mueve: no lee la figura, no se la da a la página y no abre otra pantalla."; exit 1; fi
  if [ "$(grep -oE '\.(sube|llega)\(escena' "$V" | wc -l)" -lt 6 ]; then echo "::error file=$V::La figura, la firma, los signos y los botones cuelgan de la cámara (.sube y .llega)."; exit 1; fi
  # Body es la misma figura en la misma vista, más cerca (Decisión 263 del Hub, que amplía la 247 sin quitarle nada): una sola silueta
  # y una sola figura propia, con su tapa, y las medidas del cuerpo sin salir de su archivo, tapadas y sin el peso.
  [ "$(grep -oE 'EscaneoAvatar\(\)' "$V" | wc -l)" -eq 1 ] && [ "$(grep -oE 'CuerpoPropioCubo\(' "$V" | wc -l)" -eq 1 ] || { echo "::error file=$V::Body no dibuja otra figura: es la de la portada, con su tapa, y la cámara se le acerca."; exit 1; }
  if grep -rnwE 'CuerpoPropioCubo|MiCuerpoTarjetas' Alma Clubs Moments --include='*.swift' | grep -vE '^Alma/Health/(CuerpoPropioVista|MiCuerpoVista|SaludVista)\.swift:' | grep .; then echo "::error::La figura propia y las medidas junto a ella solo van en la portada de Health. Para otro lado hace falta una decisión y revisar la privacidad."; exit 1; fi
  T=$(awk '/^struct MiCuerpoTarjetas: View/{d=1} d{print} d&&/^}/{exit}' Alma/Health/MiCuerpoVista.swift)
  for q in '@StateObject private var m = MiCuerpoModelo()' 'if tapada {' '.modifier(MiCuerpoVigia(tapada: $tapada))' '.onDisappear { m.sale() }' 'BodySkillsReglas.tarjetas('; do
    grep -qF -- "$q" <<< "$T" || { echo "::error file=Alma/Health/MiCuerpoVista.swift::Falta «$q» en MiCuerpoTarjetas: las medidas junto a la figura se tapan igual que en Mi cuerpo, se sueltan al salir y salen de BodySkillsReglas.tarjetas (sin el peso)."; exit 1; }
  done
  ;;
cuenta)
  falta() { echo "::error file=$1::Health es solo de Juan, también en la app: falta «$2». Todas las entradas preguntan a SaludCuenta.puede."; exit 1; }
  pide() { grep -qF -- "$2" "$1" || falta "$1" "$2"; }
  trozo() { awk -v de="$2" -v a="$3" 'index($0,de){d=1;n=0} d&&n&&index($0,a){exit} d{print;n++}' "$1"; }
  P=Alma/Puente.swift
  for c in health camara_salud salud anillo anilloBle; do
    T=$(trozo "$P" "case \"$c\":" '        case "' | head -3); grep -qF 'guard m.frameInfo.isMainFrame, SaludCuenta.puede else' <<< "$T" || falta "$P" "guard m.frameInfo.isMainFrame, SaludCuenta.puede else en case \"$c\""
  done
  [ "$(trozo Alma/AlmaApp.swift 'CuerpoPropioReglas.esFigura(' '        else if' | grep -cF 'guard SaludCuenta.puede else')" = 1 ] || falta Alma/AlmaApp.swift 'guard SaludCuenta.puede else (una figura que llega)'
  [ "$(trozo Alma/AlmaApp.swift '"salud-escena"' '        else if' | grep -cF 'guard SaludCuenta.puede else')" = 1 ] || falta Alma/AlmaApp.swift 'guard SaludCuenta.puede else (salud-escena)'
  pide Alma/ContentView.swift 'publisher(for: .abrirSalud)) { _ in if SaludCuenta.puede, '
  pide Alma/Health/EscenaSalud.swift 'guard EscenaSalud.encendida, let meta'
  pide Alma/VozNativa.swift 'SaludCuenta.cambio(desde: salud)'; pide "$P" 'LoDeHoy.shared.salir(); SaludCuenta.cambio(desde: salud)'
  pide Alma/Health/SaludVista.swift 'publisher(for: .cerrarSalud)) { _ in bajaTodo(); revisar = nil; cierra() }'
  pide Alma/Health/SaludCuenta.swift 'CuerpoPropioModelo.shared.cierra()'; pide Alma/Health/SaludCuenta.swift 'guard !SaludCuentaReglas.sigue(antes, quien) else { return }'
  # Los signos y las páginas de datos llevan la misma tapa de la figura: Alma no está al frente o la pantalla se graba.
  pide Alma/Health/SaludVista.swift '.modifier(CuerpoPropioTapa(tapada: $tapada))'; trozo Alma/Health/SaludVista.swift 'private func dato(' 'private func resuelve(' | tr -d '\n' | grep -qE '\{ +if tapada \{ +Vidrio \{ Text\("Oculto"\)[^}]*\}.*\} else \{ +Vidrio \{ SignoVitalDentro\(' || falta Alma/Health/SaludVista.swift 'if tapada { … Oculto … } en dato()'; pide Alma/Health/SaludMasDatos.swift '.modifier(SaludTapa())'
  [ "$(trozo Alma/Health/SaludVista.swift 'struct DetalleVista: View {' '@ViewBuilder private func contenido' | grep -cF '.modifier(SaludTapa())')" = 1 ] || falta Alma/Health/SaludVista.swift '.modifier(SaludTapa()) en DetalleVista'
  # Las lecturas del anillo siguen la misma cuenta: se guardan con ella, cifradas, se borran con ella y solo ella las abre, las pide o las sube.
  A=Alma/AnilloAlma.swift; pide Alma/Health/SaludCuenta.swift 'AnilloAlma.shared.cambioLaCuenta()'; pide "$P" 'if SaludCuenta.puede { self?.responder("AlmaAnillo.evento"'
  pide Alma/VozNativa.swift 'if esAlma, SaludCuenta.puede, let fa = AnilloAlma.shared.ficha'
  trozo Alma/VozNativa.swift 'if AnilloAlma.herramientas.contains(nombre) {' 'AnilloAlma.shared.correr(' | grep -qF 'guard SaludCuenta.puede else' || falta Alma/VozNativa.swift 'guard SaludCuenta.puede else en las herramientas del anillo'
  for q in 'options: [.atomic, .completeFileProtection]' 'isExcludedFromBackup = true' 'var memoria: AnilloDatos.Memoria { caja.para(SaludCuenta.quien) }' 'guard SaludCuenta.puede, Anillo.hayGuardado, Anillo.shared.listo, !sincronizando' 'if caja.anota(yo, pidio: pidio ?? yo, cambio) { guardar() }' 'if !caja.abre(d, SaludCuenta.quien) { AnilloGuardado.borra() }' 'caja.esDe(SaludCuentaReglas.quien(sesion: sesion, cerrada: LoDeHoy.yo() == nil))' 'caja = .init(); aviso = ""; abierto = true; falta = false'; do pide "$A" "$q"; done
  # Lo que quedó de antes, sin su cuenta, se quita siempre al abrir la app, antes de preguntar si hay un anillo; y el diagnóstico lo manda solo ella.
  trozo "$A" 'static func quitaLoDeAntes()' 'private init()' | grep -qF 'removeObject(forKey: "anillo_memoria")' || falta "$A" 'quitaLoDeAntes() quita anillo_memoria'
  trozo Alma/AlmaApp.swift '    init() {' 'if Anillo.hayGuardado' | grep -qE '^        AnilloAlma\.quitaLoDeAntes\(\)' || falta Alma/AlmaApp.swift 'AnilloAlma.quitaLoDeAntes() en el init, antes de if Anillo.hayGuardado'
  trozo Alma/DiagnosticoAnillo.swift 'func mandar() {' 'Llave.leer(' | grep -qF 'guard SaludCuenta.puede else' || falta Alma/DiagnosticoAnillo.swift 'guard SaludCuenta.puede else en mandar()'
  if grep -nE 'UserDefaults\.standard\.(set|data)\(' "$A" | grep -vF 'UserDefaults.standard.set(ahora, forKey: claveSubida)' | grep .; then falta "$A" 'las lecturas van en AnilloGuardado, no en UserDefaults'; fi
  if grep -rnE '[^A-Za-z]SaludVista\(' Alma Clubs Moments --include='*.swift' | grep -vE '^Alma/(ContentView|Health/EscenaSalud)\.swift:' | grep .; then falta Alma/Health/SaludVista.swift 'SaludVista solo se abre desde ContentView y la escena'; fi
  ;;
figura)
  R=Alma/Health/CuerpoPropioReglas.swift; M=Alma/Health/CuerpoPropioModelo.swift; V=Alma/Health/CuerpoPropioVista.swift; W=Alma/Recursos/Cuerpo
  limpio() { sed -E 's#(^|[[:space:]])//.*$##' "$1"; }
  LM=$(limpio "$M"); LV=$(limpio "$V"); LA=$(limpio Alma/AlmaApp.swift)
  if git ls-files | grep -iE '[.]almafigura$' | grep .; then echo "::error::La figura de una persona nunca entra al repo (es público)."; exit 1; fi
  for f in "$W"/*; do case "$f" in */cuerpo-visor.html|*/cuerpo-visor.js|*/cuerpo-motor.js) ;; *) echo "::error file=$f::En Recursos/Cuerpo solo va el visor y el motor genérico, sin el cuerpo de nadie."; exit 1;; esac; done
  if printf '%s\n%s\n%s\n' "$LM" "$LV" "$(limpio "$R")" | grep -nE 'URLSession|https?:|Puente|NWConnection|Pasteboard|UIActivity|ShareLink|PHPhoto|PHAsset|SavedPhotos|[^.[:alnum:]]print\(|debugPrint|dump\(|NSLog|os_log|Logger|fileExporter|draggable|onDrag|Transferable|UIDocument|temporaryDirectory|cachesDirectory|documentDirectory|copyItem|UserDefaults|takeSnapshot|drawHierarchy|ImageRenderer|UIGraphics|isInspectable' | grep .; then
    echo "::error file=$V::La figura propia se queda en el teléfono: sin red, puente, Fotos, portapapeles, compartir, registros ni capturas."; exit 1
  fi
  if grep -nE 'https?:|eval\(|new Function|WebSocket|sendBeacon|XMLHttpRequest|localStorage|indexedDB|import\(|window[.]open' "$W"/cuerpo-visor.*; then echo "::error file=$W/cuerpo-visor.js::El visor no tiene red, no guarda nada y no corre código que llegue de afuera."; exit 1; fi
  for q in 'private enum CuerpoPropioGuardado' 'isExcludedFromBackup = true' 'FileProtectionType.complete' '.completeFileProtection' 'try R.lee(d, huella: huella)' 'd.count <= R.maxArchivo' 'foto: try foto(d.subdata(' 'if try R.cuida(&px, ancho: a, alto: h) == .entero { return UIImage(cgImage: i) }' 'guard mio == turno else { CuerpoPropioGuardado.borra(.nueva); return }' 'private init() { CuerpoPropioGuardado.borra(.nueva) }' 'func cierra() { turno += 1; trayendo = false; aviso = nil; descarta(); suelta() }'; do
    grep -qF -- "$q" <<< "$LM" || { echo "::error file=$M::Falta «$q»: la figura va cifrada, fuera de iCloud, con tope de tamaño y revisada al traerla y al abrirla; su foto pasa por la regla de la ropa (R.cuida) y, si la cuenta cambia, lo que se traía se cancela y se borra."; exit 1; }
  done
  for q in 'websiteDataStore = .nonPersistent()' 'R.pedido(a.request.url) == .pagina && a.targetFrame?.isMainFrame == true ? .allow : .cancel' '"Content-Security-Policy": R.candado' 'EscaneoReglas.tapada(' 'willResignActiveNotification)) { _ in tapada = true }' 'capturedDidChangeNotification' 'if tapada {' 'coordinator.suelta()' 'didReceiveMemoryWarningNotification' 'Pildora("Usar esta") { m.usa() }' 'BodyParts3D, © The Database Center for Life Science'; do
    grep -qF -- "$q" <<< "$LV" || { echo "::error file=$V::Falta «$q»: la página no sale de la app, el cuerpo se tapa y se suelta, nada reemplaza a la figura sin verla y el crédito se ve."; exit 1; }
  done
  [ "$(grep -c 'CuerpoPropioGuardado.acepta()' <<< "$LM")" = 1 ] || { echo "::error file=$M::Una figura nueva solo queda guardada desde usa(), el botón «Usar esta»."; exit 1; }
  awk '/CuerpoPropioReglas.esFigura\(/{a=NR} /AlmaApp.recibirArchivo\(u/{if(!b)b=NR} END{exit (a&&b&&a<b)?0:1}' <<< "$LA" || { echo "::error file=Alma/AlmaApp.swift::Una figura se reconoce antes de recibirArchivo: el chat manda al Hub lo que recibe."; exit 1; }
  grep -qF '_ = CuerpoPropioModelo.shared' <<< "$LA" || { echo "::error file=Alma/AlmaApp.swift::Una figura que se trajo y nadie aceptó se borra al abrir la app (CuerpoPropioModelo.shared en el init)."; exit 1; }
  grep -qF "default-src 'none'; script-src alma-cuerpo:; connect-src alma-cuerpo:" "$W/cuerpo-visor.html" || { echo "::error file=$W/cuerpo-visor.html::La página del cuerpo lleva su candado (Content-Security-Policy)."; exit 1; }
  ;;
*) echo "::error::salud-revisa.sh: escena, cuenta o figura."; exit 1 ;;
esac
