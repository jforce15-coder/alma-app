# Ficha: el navegador Search y el Navegador de Alma

Search (Office Commun, licencia MIT, solo Mac) se leyó como texto; no se compiló ni se corrió. **Todo lo construido es nuestro,
escrito desde esta ficha: no hay ningún trozo copiado**, así que no viaja ningún aviso. Marcas: **[O]** observado en el código ·
**[I]** inferido · **[D]** desconocido. Los archivos de Search están en `Sources/Search/`; los nuestros, en `Alma/`.

## En orden de provecho para Juan (iPhone y iPad) contra lo que cuesta

| # | Función | Cómo lo hace Search | Nosotros | Qué hacemos |
|---|---|---|---|---|
| 1 | Bloqueo de anuncios | Lista propia corta, `Shield.swift:183` [O]; se apaga por sitio [O] | **Ya estaba**, más completo: EasyList y EasyPrivacy, `BloqueoReglas.swift` [O]. Faltaba apagarlo en un solo sitio | **Construida** la parte que faltaba |
| 2 | Ocultar algo para siempre | Se señala, se guarda por sitio y se reconoce por su lugar y su parecido, `Curtain.swift:296,348` [O] | No había | **Construida** |
| 3 | Pestañas dormidas | A los 30 min sueltan la página, `Sleep.swift:75`; vuelven con su historial, `Tab.swift:2993,3255` [O] | Las de la vez pasada ya se abrían sin cargar; las de hoy quedaban vivas, `Navegador.swift` [O] | **Construida** |
| 4 | Direcciones más limpias para los agentes | Acorta la dirección antes de pasarla | `DireccionReglas.swift` | **Construida** |
| 5 | Modo lectura | Prosa por párrafos menos enlaces, `Reader.swift` [O] | Alma ya saca el texto principal, `LecturaPagina.swift` [O]; falta la vista | Después: hay que elegir cómo se ve |
| 6 | Un solo campo para dirección, búsqueda y pestañas | `Omnibox.swift`, `Address.swift` [O] | Dirección y búsqueda sí; no ofrece las pestañas abiertas [O] | Después |
| 7 | Vista rápida de un enlace | `Peek.swift` [O] | iOS trae una al dejar apretado un enlace [I] | Después, si la de iOS no alcanza |
| 8 | Video flotante | `webkitSetPresentationMode`, `NativePiP.swift:148` [O] | El botón del propio video ya lo da en iOS [I]; si nuestro visor lo deja en cada sitio [D] | Después: probarlo en el aparato |
| 9 | Espacios y perfiles | Un almacén por perfil, `Spaces.swift:245` [O] | Los 4 ya tienen el suyo, `SesionAgente.swift` [O] | No: con 8 pestañas no hace falta |
| 10 | Extensiones | `WKWebExtension`, `Extensions.swift:8` [O] | iOS 18.4 o más nuevo trae la misma pieza [I]; la app llega hasta iOS 17 [O] | No: varias semanas, permisos, y cada extensión puede leer lo que se ve [I] |

**Sus agentes contra Los 4** [O]: los dos usan una lista cerrada de pasos y pestañas propias. Los 4 ya tienen almacén aparte, pausa
de privacidad y confirmaciones. Se tomó la 4; más adelante, que lo señalado en una lectura vieja ya no sirva.

## Lo construido

- **Bloqueo por sitio.** Antes de cada página se mira a qué sitio va y se ponen o se quitan las listas. Vale para el sitio y sus
  subdominios. Los sitios de trabajo siguen sin bloqueo.
- **Ocultar.** Un velo recibe el toque (la página no se entera), un marco enseña qué se eligió, y «Más grande», «Ocultar»,
  «Deshacer» y «Listo». Se guarda su sitio en la página, qué tipo de cosa es con su número («Aviso 2») y una huella de palabras
  revueltas con una sal de este aparato; nada del texto. Si se parece menos de 60 %, no se oculta. Si sin ella no quedaría nada a la
  vista, tampoco. Va en un archivo propio, fuera de la copia de iCloud y cerrado con el teléfono bloqueado.
- **Dormidas.** Media hora sin verse (10 min con bajo consumo o poca memoria; en el acto si iOS pide memoria). Nunca: la de Alma, la
  que se ve, una llamada, algo sonando, algo escrito sin enviar (por Juan o por Alma), una pausa de privacidad, un formulario enviado,
  ni durante una Macro. En la duda, despierta. Al volver: su historial, su punto y su sesión. Sin internet no se pierde: sigue dormida.
- **Direcciones más limpias para los agentes.**
- **Pide el sí antes de cambiar una cuenta.**
- **Campos personales tapados.**

**Lo que nunca se toca:** las páginas de Spacio AM (`OcultarReglas.sitio`). Con la pausa de privacidad, todo lo oculto vuelve a verse
y no se puede señalar; una caja con contraseña, código, tarjeta o captcha no se oculta. Lo dice la misma lista del detector de la pausa (`__almaPrivadaEn`).
La página no puede leer ni llamar lo nuestro, pero sí notar que algo dejó de verse [I].

**Peso.** Las listas no cambian: 1 081 659 bytes (EasyList y EasyPrivacy, CC BY-SA 3.0, ya con su aviso). No se tomó la de Search.
Con 40 cosas ocultas y 3 000 cajas, cada repaso tarda unos 2,5 ms en Chromium de escritorio.

## Memoria y velocidad: qué se puede medir

- **La app sola no puede medir cuánta memoria gasta cada página.** WebKit corre las páginas en otros procesos; la app solo ve la
  suya y cuánta le queda a ella [I]. Por eso no hay ninguna cifra de ahorro aquí: [D].
- **Lo que sí mide, ya puesto:** cuánto tarda una pestaña en empezar a verse y en quedar completa, si abrió o despertó, y cuántas hay
  vivas y dormidas. Solo en el registro del aparato (Consola de la Mac, categoría «pestanas»); nunca qué sitio es.
- **Cómo medir la memoria con 1, 4 y 8 pestañas:** iPhone conectado a la Mac, Instruments › Activity Monitor, todos los procesos [I].
  1. Abrir la app con 1 pestaña de navegar, esperar 1 minuto y sumar la memoria de Alma y de cada «com.apple.WebKit.WebContent».
  2. Repetir con 4 y con 8, siempre los mismos sitios y en el mismo orden.
  3. Con bajo consumo, esperar 12 minutos en la última y sumar otra vez: la resta es lo que ahorran las dormidas.
  4. Tres vueltas de cada una y quedarse con la del medio; anotar modelo y versión de iOS. Repetir con la versión anterior de la app.

## Para que Juan elija mirando

Dónde se encuentra «Ocultar algo de esta página»: **A** (construida) al dejar apretado el botón de pestañas · **B** un botón propio
en la barra de dirección · **C** en la cuadrícula de pestañas, en cada una. La recomendada es A: no suma nada a la pantalla.
Y si una pestaña dormida se distingue en la cuadrícula: **A** (construida) se ve igual · **B** una luna chica · **C** la miniatura más tenue.
