import Foundation

var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }

vale(EscaneoReglas.aviso([]) == nil, "sin avisos, no se dice nada")
vale(EscaneoReglas.aviso([.pocaLuz, .muyRapido, .muyLejos]) == .muyRapido, "uno a la vez: primero el que detiene la captura")
vale(EscaneoReglas.aviso([.sinCaja, .muyOscuro]) == .muyOscuro, "sin luz manda sobre la caja")
vale(EscaneoReglas.freno(conLidar: false, camaraNegada: true, libre: 0)?.contains("LiDAR") == true, "sin LiDAR se dice primero y se ofrecen las fotos")
vale(EscaneoReglas.freno(conLidar: true, camaraNegada: true, libre: nil)?.contains("Ajustes") == true, "sin permiso manda a Ajustes")
vale(EscaneoReglas.freno(conLidar: true, camaraNegada: false, libre: 1_000)?.contains("espacio") == true, "sin espacio no empieza")
vale(EscaneoReglas.freno(conLidar: true, camaraNegada: false, libre: nil) == nil, "si no se sabe el espacio, no se frena")
vale(EscaneoReglas.freno(conLidar: true, camaraNegada: false, libre: EscaneoReglas.espacioMinimo) == nil, "con todo listo, adelante")
vale(!EscaneoReglas.puedeTerminar(vueltas: 1, fotos: 5), "una vuelta con pocas fotos no alcanza")
vale(EscaneoReglas.puedeTerminar(vueltas: 1, fotos: 20), "una vuelta completa alcanza")
vale(!EscaneoReglas.puedeTerminar(vueltas: 0, fotos: 40), "media vuelta no alcanza")
vale(EscaneoReglas.puedeTerminar(vueltas: 0, fotos: 60), "muchas fotos alcanzan aunque la vuelta no cierre")
vale(EscaneoReglas.progreso(0.999) == "99 %" && EscaneoReglas.progreso(.nan) == "0 %" && EscaneoReglas.progreso(2) == "100 %", "el avance nunca dice 100 antes de tiempo ni se rompe")
let carpetas = EscaneoParte.allCases.flatMap { p in [true, false].map { EscaneoReglas.carpeta(p, enCurso: $0) } }
vale(Set(carpetas).count == carpetas.count, "cara y cuerpo, viejo y nuevo, nunca comparten carpeta")
vale(EscaneoParte.allCases.allSatisfy { $0.antes.count == 4 && $0.vueltas > 1 }, "cada parte dice cómo prepararse")
print(fallas == 0 ? "Escaneo: todo bien" : "Escaneo: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
