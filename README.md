# Alma · app para iPhone y iPad

Navegador con Alma integrada: abre cualquier página (las apps de Spacio AM, GitHub, Google…) y tiene a Alma a un toque, con la página como contexto.

- **Visor** (`WKWebView`) con la misma sesión siempre: entras una vez a Spacio AM y queda.
- **Burbuja de Alma** abajo a la derecha: abre `hub.spacioam.com/alma/` (chat y voz) con la página que estás viendo. En las páginas de Spacio AM no sale, porque ahí Alma ya vive en la roca.
- **«Abrir en Alma»**: `alma://abrir?u=<enlace>` (atajo de Compartir de iOS).
- **Guardar en Notas desde Compartir** (`CompartirAlma/`): en cualquier app (Notas del iPhone, Safari), Compartir («Enviar copia») → Alma guarda el
  texto o el enlace, sin internet y sin abrir la app; al volver a Alma aparece en Notas, por temas (Hub, Decisión 148).
- **Lo de hoy en el teléfono** (Hub, Decisión 173): al volver al frente, como mucho cada 30 min, la app pide al Hub la agenda, las reservas, las
  decisiones y lo demás de `hojita`, y lo guarda cifrado en el equipo (`Alma/LoDeHoy.swift`, reglas en `Alma/LoDeHoyReglas.swift`). Sin señal, Alma
  contesta «¿qué tengo hoy?», «¿quién llega o sale?», «¿quién está hospedado?» y «¿qué decisiones tengo?». Se borra al cerrar sesión y a las 72 h.
- **Maneja el teléfono con la voz** (parte 1): «quiero llamar a Gabriel», «márcale a Flor desde mi teléfono», «FaceTime a mi mamá», «mándale un
  mensaje desde mi teléfono a Gabriel que voy tarde», «llévame a la oficina en Waze», «sube el brillo». Con señal y sin ella, en la voz local, el
  Modo calle y sin internet (`Alma/Telefono.swift`, reglas en `Alma/TelefonoReglas.swift`). Alma nunca llama ni manda sola: iOS pregunta «¿Llamar?» y el
  mensaje queda escrito para que la persona toque Enviar. «Llama a Gabriel» o «mándale un WhatsApp a Flor» sin «desde mi teléfono» siguen al Hub.
- **Vibración del menú**: la página del Hub pide un tic suave por cada opción que pasa y un golpe firme al elegir (`Alma/Tactil.swift`, reglas en
  `Alma/TactilReglas.swift`). Como mucho 24 por segundo, se apaga sola, respeta la vibración del iPhone y no toca el audio.
- **Controles de Alma** en el Centro de control (iOS 18): Alma, Moment, Jam Studio, Navegador, Mensajes, Modo calle, Traducir, Sala, Ordenar y Nota rápida. Qué abre cada uno: `Alma/ControlesReglas.swift`; los botones: `IslaAlma/ControlesAlma.swift`.
- En la pantalla de inicio se llama **Alma**; la ficha de App Store Connect es «Alma by Spacio AM».

## Cómo se publica
No hace falta Mac. Cada PR se compila en una Mac de GitHub; al dar **Merge** a `main`, el robot (`.github/workflows/testflight.yml`) firma con la llave de App Store Connect y sube la versión a **TestFlight**.

Secretos del repo: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (contenido del archivo `.p8`).

## Apps aparte (Ecosistema de Alma)
Cada módulo vive dentro de Alma y también es una app aparte (Hub: Decisión 065). La primera es **Jam Studio**:
- Target `JamStudio` (`project.yml`), identificador `com.spacioam.jamstudio`. Es una **Cáscara**: abre la página de Jam Studio del Hub a pantalla completa con la misma pantalla de la Sala (`Alma/PaginaCompleta.swift`). Sus reglas: `JamStudio/JamReglas.swift` (solo esa dirección y sus recursos, el micrófono solo para ella, nada de Alma), con su prueba en `Pruebas/Jam`.
- Cada PR la compila sin firmar (`testflight.yml`: «Probar Jam Studio» y «Compilar Jam Studio sin firmar»).
- Sube a TestFlight con su propio robot (`.github/workflows/jam-studio.yml`), **apagado** hasta que exista su ficha en App Store Connect: se enciende con la variable del repo `JAM_STUDIO_TESTFLIGHT` = `si`. Alma nunca espera ni falla por Jam Studio.

**Pedazos** mide el **modelo por pedazos**: un modelo grande que no cabe en la memoria se parte en capas; las que caben se quedan en la memoria y las demás se leen del disco cada vez que escribe una palabra. La app mide en el iPhone, el iPad y la computadora (app de iPad en una Mac con chip de Apple) qué tan rápido lee el disco, cuánta memoria deja y cuánto aguanta antes de calentarse, con un modelo de prueba de números inventados que se borra al terminar, y dice cuántas palabras por segundo daría un modelo de verdad.
- Target `Pedazos`, identificador `com.spacioam.pedazos`; en la App Store, «Pedazos by Alma». Reglas: `Pedazos/PedazosReglas.swift`, con su prueba en `Pruebas/Pedazos`; el que mide: `Pedazos/PedazosMotor.swift`. Sin red, sin llaves y sin permisos de iOS.
- Cada PR la compila sin firmar («Probar Pedazos» y «Compilar Pedazos sin firmar»). Su robot (`.github/workflows/pedazos.yml`) está **apagado** hasta que exista su ficha en App Store Connect: se enciende con la variable `PEDAZOS_TESTFLIGHT` = `si`.

El proyecto de Xcode se genera con [XcodeGen](https://github.com/yonaskolb/XcodeGen) desde `project.yml`. Los robots lo bajan ya compilado y con su suma de comprobación (`.github/xcodegen.sh`).
