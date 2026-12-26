# Alma Control: Alma usa el iPhone por ti

**Pedido (Juan, dic-2026):** una versión nuestra de Skydive para celulares: le hablas al teléfono y él abre apps, toca, escribe y
navega por ti. Que lo controle, no que se meta en él. Proyecto que pasó: github.com/JuanQuenga/skydive-ios.

## Diseño
- **App aparte, «Alma Control»**, módulo del Ecosistema con carpeta `AlmaControl/`. No cabe en Alma ni en TestFlight: usa los
  servicios de desarrollador del iPhone. Por eso tiene su propio proyecto y su propio robot, sin llaves.
- **Piezas de afuera, en versión fija** (`Herramientas/compilar.sh`): CellUse (gestos), CellUseRuntime (sesión y fotos de la
  pantalla) y CellUseTunnel (el camino dentro del teléfono). Se bajan, no se copian. Solo `MandoManos`, `MandoTurno` y
  `Tunel/` las conocen. No se usa su app, su inicio de sesión de ChatGPT, WebRTC ni la marca Skydive.
- **El cerebro va detrás de `MandoCerebro`**, nuestro y sin proveedor: ve los textos de la pantalla y propone una acción. El
  primero (`MandoCerebroLocal`) no usa IA ni internet: sigue la orden escrita y encuentra los botones por su texto.
- **Las reglas mandan** (`MandoReglas`): revisan cada pantalla antes que el cerebro y cada acción antes que las manos.

```
orden → cerebro propone → MandoReglas decide → manos → foto nueva → ojos (Vision, en el teléfono) → …
```

## Rebanadas
1. **Esta.** Conectar, ver la pantalla, y una orden escrita (o dictada con el teclado) que abre una app, toca, desliza, escribe y
   vuelve al inicio. Parar siempre a la vista. Tope de 1 a 5 minutos.
2. Probarla en el iPhone de Juan y corregir lo que salga. Nada más avanza antes.
3. El cerebro de Alma por el Hub: órdenes libres («busca el correo de Ana»). **Niebla:** qué sale del teléfono (solo textos o
   también la foto) y su costo: lo decide Juan.
4. La voz de Alma y un botón para empezar desde donde sea.

## Decidido aquí
- Toca solo dentro de una app que abrió ella, de una lista sin bancos, pagos, Ajustes, App Store, Teléfono ni Atajos.
- El sí se da en Alma Control viendo la pantalla; vale una vez, para ese botón, esa app y esa misma pantalla.
- Volver a Alma Control la detiene.

## Límites que se saben
- Una pantalla privada se reconoce por sus palabras, leídas de una foto. Si no trae ninguna de la lista, no se reconoce: es una
  prueba para usar mirando.
- Un botón con solo un dibujo no se puede pedir por su nombre todavía.
- Escribe sin tildes ni ñ.
- Si iOS o el proyecto de afuera cambian sus servicios de desarrollador, puede dejar de conectar.
