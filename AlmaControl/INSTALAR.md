# «Alma usa tu iPhone»: cómo se instala sin computadora

Es una función dentro de Alma, apagada de fábrica. Para que exista hacen falta un iPhone con **iOS 27** (27.0.1 sirve según el código) y una compilación especial de
Alma (`project-mando.yml`). La Alma de TestFlight no la trae y no cambia.

> **Nadie la ha probado en un iPhone de verdad.** Esta guía sale del código, de la documentación de Apple y de lo que cuentan otros
> proyectos. Lo que falta comprobar está marcado con **(sin comprobar)**.

## Lo que hay que decidir antes (cuenta de Apple; nada de esto está hecho)

La Mac de GitHub hace de computadora: compila y firma. Para eso hace falta el sí de Juan a:

1. **Registrar su iPhone** en la cuenta de desarrollador. Apple cuenta los aparatos por año y no se borran hasta renovar.
2. **Una firma «ad hoc»**, la que se instala desde un enlace. TestFlight no hace aparecer el Modo de desarrollador.
3. **Un lugar privado** para el enlace de instalación. No puede ser este repo, que es público.
4. **El camino de red**, una de dos:
   - **LocalDevVPN**, una app gratis de la App Store. No pide permisos nuevos a Apple. Es la más corta para la primera prueba.
   - **El camino propio de Alma** (`MandoTunel`). Pide el identificador `com.spacioam.alma.tunel` y el permiso Network Extensions en
     él y en `com.spacioam.alma`.

Instalarla reemplaza a la Alma de TestFlight, con el mismo identificador. Para volver, se instala otra vez desde TestFlight.

## En el iPhone

1. Abre el enlace de instalación en Safari y toca **Instalar**.
2. Abre Alma. Si iOS dice que hace falta el Modo de desarrollador, ve a Ajustes › Privacidad y seguridad › **Modo de
   desarrollador**, préndelo y deja que se reinicie. **(Sin comprobar en iOS 27: es el paso del que depende todo.)**
3. Con LocalDevVPN: instálala de la App Store y préndela.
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
