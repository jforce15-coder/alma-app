# Avisos de terceros de Alma Control

Alma Control usa piezas de otros proyectos. No están copiadas en este repo: `Herramientas/compilar.sh` las baja en una versión
fija, y sus licencias van dentro de la función.

| Pieza | Versión | Licencia | Para qué |
|---|---|---|---|
| CellUse, CellUseRuntime y CellUseTunnel, de [skydive-ios](https://github.com/JuanQuenga/skydive-ios), basado en [cell-use](https://github.com/Raynan00/cell-use) (© 2026 Raynan Wuyep and cell-use contributors) | `10456012c84261a648005dc594c07bde4c5a5370` | Apache 2.0 | Ver la pantalla, tocar y el camino dentro del teléfono |
| [Device Hub iOS](https://github.com/JaviSoto/device-hub-ios) (© 2026 Javier Soto), con los parches de skydive-ios | `1fcdfb0a6799b62f05625d0cbb359bec57256b94` | MIT | La conexión con los servicios de desarrollador del iPhone |
| [idevice](https://github.com/jkcoxson/idevice) (© Jackson Coxson and contributors) | la que fija Device Hub; de `b15a9d092c2dd71c1933498a89aacca11d2360bf`, el servicio `cryptexd` y su saludo RSD | MIT | El protocolo y preparar el iPhone |
| Paquetes de Swift de Point-Free y Apple | las que fija `Runtime/Package.swift` | MIT y Apache 2.0 | Los usa Device Hub |

## Qué cambiamos (Apache 2.0, sección 4b)

`Herramientas/adaptar-piezas.py` cambia cuatro archivos y les pone la marca «Modificado por Spacio AM»: `Patches/quick-launch.rs` (la
lista de apps que se pueden abrir), `Runtime/Sources/CellUseRuntime/CellUseConnection.swift` (leer la sesión y usar un túnel de otra
app), `Scripts/build-glide-pairing.sh` (corre lo de abajo) y, de Device Hub, `DeviceHubCurrentDeviceName.swift` (sin consultas privadas).
`Herramientas/preparar-rust.py` suma a Device Hub lo de idevice y `alma_preparar.rs`. `Modulo/MandoTurno.swift` y la función `abrir` de
`Modulo/MandoManos.swift` están adaptados de la app de ejemplo de skydive-ios.

## Lo que se baja en el iPhone

Al tocar «Preparar este iPhone», cinco archivos de **Apple** (su imagen de apoyo para desarrolladores), desde el repositorio público
[DeveloperDiskImage](https://github.com/doronz88/DeveloperDiskImage) en una versión fija. No van en este repo ni en la app.

## Qué no usamos

Ni la marca, el nombre, el ícono o los dibujos de Skydive (son de OpenAI y su licencia no los cubre), ni su inicio de sesión de
ChatGPT, ni WebRTC. Alma Control no está afiliada a OpenAI, a Apple ni a esos proyectos.
