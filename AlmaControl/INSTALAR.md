# «Alma usa tu iPhone»: cómo se instala sin computadora

Es una función dentro de Alma, apagada de fábrica. Para que exista hacen falta un iPhone con **iOS 27** (27.0.1 sirve según el código) y una compilación especial de
Alma (`project-mando.yml`). La Alma de TestFlight no la trae y no cambia.

> **Nadie la ha probado en un iPhone de verdad.** Esta guía sale del código, de la documentación de Apple y de lo que cuentan otros
> proyectos. Lo que falta comprobar está marcado con **(sin comprobar)**.

## De dónde sale la versión

La Mac de GitHub hace de computadora: `.github/workflows/version-especial.yml`, solo a mano. Registra el iPhone en la cuenta de Apple,
firma de desarrollo solo para ese iPhone y la deja en la puerta de entrega, que da un enlace privado que caduca. No sube nada a
TestFlight. Juan dio su sí para su iPhone el 26-dic-2026; otro aparato pide otro sí.

- **Quiere reemplazar a la Alma de TestFlight**: mismo identificador, equipo y llavero, y el número de la última de TestFlight con «.1»
  (1281 → 1281.1), igual en la app y en el enlace. La primera (ad hoc, 1.0 · 1267) no entró: iOS dijo que Alma ya estaba instalada.
  **Subir el número puede no bastar**: desde iOS 8.4 hay reportes de que iOS no pone una app de enlace encima de la que vino de Apple, con
  cualquier número (foros de Apple 7790 y 15691; Apple no lo documenta). Entonces hay que quitar antes la de TestFlight, y se pierde lo
  guardado solo en el iPhone.
- **Avisos.** Con firma de desarrollo van por el entorno de pruebas de Apple. OneSignal lo detecta solo; llegan si su llave de Apple es
  una `.p8` de los dos entornos **(sin comprobar)**.
- **Firma de desarrollo, no ad hoc**: la documentación de Apple habla de apps «con firma de desarrollo» para el Modo de desarrollador; con ad hoc los
  reportes se contradicen.
- **Antes de instalar**, en TestFlight › Alma, apaga las actualizaciones automáticas. Para volver, instala Alma otra vez desde TestFlight,
  sin borrarla: borrarla sí borra lo guardado en el iPhone.
- **Sin camino propio.** Va sin `MandoTunel` para no pedirle a Apple un identificador y un permiso nuevos: se usa **LocalDevVPN**, una app de la
  App Store. Tampoco lleva el App Clip de la Sala.

## En el iPhone

1. Abre el enlace de instalación en Safari y toca **Instalar**.
   Para saber si quedó: `alma://control` en Safari abre «Alma usa tu iPhone» y dice **Versión especial** con su número.
2. Abre Alma. Si iOS dice que hace falta el Modo de desarrollador, ve a Ajustes › Privacidad y seguridad › **Modo de
   desarrollador**, préndelo y deja que se reinicie. **(Sin comprobar en iOS 27: es el paso del que depende todo.)**
3. Instala **LocalDevVPN** de la App Store y préndela.
4. En Safari escribe `alma://control` y acepta abrir Alma. Lee lo que dice y toca **Encender**.
5. Wi-Fi prendido, el iPhone derecho y otra VPN apagada. Toca **Conectar** y acepta lo que pide iOS.
6. Toca **Vincular**. Salen seis números: apréndetelos, ve a Ajustes › Privacidad y seguridad › Modo de desarrollador, elige **Alma** y
   escríbelos. Vuelve.
7. Si dice que falta preparar el iPhone, toca **Preparar este iPhone**. Baja 20 MB y los instala. **(Sin comprobar en un iPhone.)**
   Después de reiniciar se preparan solas al conectar.
8. Cuando diga **Conectado**, prueba en este orden: `abre Reloj` · `abre Reloj, toca Alarmas, baja` ·
   `abre Reloj, toca Alarmas, baja y vuelve al inicio`.

**Para pararla:** toca **Parar** en la isla o vuelve a Alma.

## Si algo no sale

| Dice | Haz esto |
|---|---|
| No se abrió el camino | Acepta la VPN y apaga otra que tengas. Con LocalDevVPN, préndela y activa su opción |
| Apple no firmó las piezas, o el iPhone no las aceptó | Tu versión de iOS puede pedir unas más nuevas: se cambian en `MandoPreparar.swift` |
| La app no se abrió | Tiene que estar instalada y en la lista de `MandoApps.swift` |

## Para quitarla

Apaga el **Modo de desarrollador**: con él prendido el iPhone queda menos protegido. Borra «Alma» en Ajustes › General › VPN y gestión de
dispositivos, e instala otra vez Alma desde TestFlight.
