# Alma Control: «Alma usa tu iPhone»

**Pedido (Juan, dic-2026):** una versión nuestra de Skydive para celulares: le hablas al teléfono y él abre apps, toca, escribe y
navega por ti. Que lo controle, no que se meta en él. Proyecto que pasó: github.com/JuanQuenga/skydive-ios.
**Cambio (Juan, 26-dic-2026):** tiene que ser una función **dentro de Alma**, en su propio iPhone, no una app aparte. Y Juan no tiene
computadora ahora: solo su iPad.

## Diseño
- **Dentro de Alma sin mover a Alma.** Las piezas piden iOS 27 y Alma sigue en iOS 17. Lo que mira y toca va en un marco (`AlmaMando`)
  metido en la app **sin enlazarlo**: Alma lo carga al abrir la función (`Alma/MandoEnAlma.swift`) y se hablan por la Ventanilla
  (`MandoVentanilla`).
- **Una compilación aparte.** `project-mando.yml` = `project.yml` + la pieza + su camino de red, con iOS 27 de mínimo. Main sube con `project.yml` solo, así
  que no lleva la función y para los demás no cambia nada.
- **Apagada de fábrica, solo para el principal:** la pieza solo va en la compilación especial, firmada para un aparato registrado; el Hub
  la ofrecerá solo al principal (pendiente, en el repo del Hub); y la persona la enciende.
- **La experiencia, como Los 4 cuando navegan:** la isla dice «Navegador» y cada paso, con **Parar** siempre a la vista. Al pedir el sí,
  «Te toca a ti» alerta sin decir de qué es.
- **Piezas de afuera, en versión fija** (`Herramientas/compilar.sh`): se bajan, no se copian. Solo `MandoManos`, `MandoTurno`,
  `MandoPreparar` y `Tunel/` las conocen. No se usa su app, su inicio de sesión de ChatGPT, WebRTC ni la marca Skydive.
- **El cerebro va detrás de `MandoCerebro`.** El primero (`MandoCerebroLocal`) no usa IA ni internet.
- **Las reglas mandan** (`MandoReglas`): revisan cada pantalla antes que el cerebro y cada acción antes que las manos.

```
orden → cerebro propone → MandoReglas decide → manos → foto nueva → ojos (Vision, en el teléfono) → …
```

## Sin computadora: qué eslabones hay (al 31-dic-2026)
| Paso | Quién lo hace | Estado |
|---|---|---|
| Que llegue al iPhone | TestFlight, con la app **entera** en iOS 27 (`version-especial.yml`). Las dos por enlace no entraron: «ya instalada» | Apple la validó sin errores el 31-dic («No errors validating archive»), sin `MandoTunel` porque faltaba el permiso. Sin subir todavía |
| El motor con firma de TestFlight | No usa `get-task-allow`: habla con el iPhone por red, como lo haría una Mac. StikDebug, que usa el mismo camino, estuvo en la App Store | Sin probar con Alma |
| El camino dentro del teléfono | `MandoTunel`, dentro de Alma (Juan, 31-dic-2026: todo dentro de Alma). Pide Network Extensions (paso `activar`) | Sin probar en un iPhone |
| Que aparezca «Modo de desarrollador» | Apple: «solo aparece si inicias el vínculo». En iOS 27 el vínculo es por la red y lo inicia nuestro botón «Vincular» | **Sin comprobar** que sirva cuando quien vincula es el mismo iPhone y nunca se conectó a una Mac |
| Vincular con seis números | El mismo iPhone (iOS 27) | Lo hacen skydive-ios, PhonePair y StikDebug; sin probar con Alma |
| Las piezas de Apple para desarrolladores | `alma_preparar.rs`, con `cryptexd` de idevice | Escrito; sin probar en un iPhone |

Si el ajuste no aparece ni con el código a la vista: una app desechable con firma de desarrollo y otro identificador (lo que cuentan guías
de terceros, no Apple), o una Mac prestada una vez.

## Rebanadas
1. **Esta.** Conectar, preparar, ver la pantalla, y una orden escrita (o dictada con el teclado) que abre una app, toca, desliza, escribe
   y vuelve al inicio. Tope de 1 a 5 minutos.
2. Probarla en el iPhone de Juan y corregir lo que salga. Nada más avanza antes.
3. El cerebro de Alma por el Hub: órdenes libres. **Niebla:** qué sale del teléfono (solo textos o también la foto) y su costo.
4. La voz de Alma y un botón para empezar desde donde sea.

## Decidido aquí
- Toca solo dentro de una app que abrió ella, de una lista sin bancos, pagos, Ajustes, App Store, Teléfono ni Atajos.
- El sí se da en Alma viendo la pantalla; vale una vez, para ese botón, esa app y esa misma pantalla. Volver a Alma la detiene.

## Límites que se saben
- Una pantalla privada se reconoce por sus palabras, leídas de una foto. Si no trae ninguna de la lista, no se reconoce: es para usar
  mirando.
- Un botón con solo un dibujo no se puede pedir por su nombre todavía. Escribe sin tildes ni ñ.
- Las piezas de Apple se bajan de un repositorio de la comunidad, con su suma fija. Una versión nueva de iOS puede pedir otras.
- Si iOS o los proyectos de afuera cambian, puede dejar de conectar.
- Una app de iOS 17 con este marco no la recibe App Store Connect (ITMS-90208): por eso no puede ir en la de siempre mientras Alma acepte iOS 17.
