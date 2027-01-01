# «Alma usa tu iPhone»: cómo se instala sin computadora

Es una función dentro de Alma, apagada de fábrica. Hacen falta un iPhone con **iOS 27** y la **versión especial** de Alma (`project-mando.yml`),
que llega por **TestFlight** encima de la de siempre, sin borrarla. La Alma de siempre no la trae y no cambia.

> **Probada en un iPhone de verdad (iOS 27.0.1, 1-ene-2027) hasta el Modo de desarrollador:** la conexión y el vínculo funcionan. Ese día la foto
> de la pantalla no llegó: la conexión se cortaba a los 30 s, con las piezas de Apple a medio instalar. Ahora preparar tiene 7 min. Lo que falta
> comprobar está marcado con **(sin comprobar)**.

## De dónde sale la versión

`.github/workflows/version-especial.yml`, solo a mano, con un `paso`:

| Paso | Qué hace | Cambia algo afuera |
|---|---|---|
| `revisar` | Mira permisos, perfiles y a cuántas personas les llega TestFlight | No |
| `validar` | La compila, la firma para TestFlight y le pregunta a Apple si la recibiría | No publica nada |
| `activar` | Prende **Network Extensions** en Alma y crea el identificador de su camino (`com.spacioam.alma.tunel`) | La cuenta de Apple: con el sí de Juan |
| `testflight` | Lo mismo que `validar` y la sube. Se niega si falta `activar` o si le llegaría a alguien más que al titular | TestFlight, solo para él |
| `entregar` | Firma de desarrollo para el iPhone registrado, por el enlace privado | El enlace |

- **Por qué por TestFlight ahora sí:** Apple no recibe una app de iOS 17 con un marco de iOS 27 (ITMS-90208). Aquí la app **entera** pide iOS 27.
- **Número:** el de la última de main con «.1» (1384 → 1384.1). La próxima de main queda por encima, así que hay que apagar las
  actualizaciones automáticas mientras se prueba. Un aparato con iOS anterior no puede instalarla y sigue con la de main.
- **Por el enlace privado no entró dos veces** (iOS dijo «ya instalada»). `entregar` queda por si hace falta.

## Activar el permiso de red, y cómo se deshace

- Solo Network Extensions, en `com.spacioam.alma` y en `com.spacioam.alma.tunel`. Sin App Groups: el camino recibe lo suyo por la configuración de la VPN.
- **Qué le hace a la Alma de siempre:** Apple dice que cambiar un identificador deja **inválidos** los perfiles que lo usan y hay que
  regenerarlos. Main firma con `-allowProvisioningUpdates`: Xcode los hace de nuevo al subir, como pasó con Salud, Siri y el App Clip.
  Después de activar, se comprueba corriendo «TestFlight» en main sin cambios, **antes** de subir la especial.
- Ojo: firmar con ese permiso lo prende solo en la cuenta. Por eso `version-especial.sh` se niega si no está activado antes.
- **Deshacerlo:** developer.apple.com › Certificates, Identifiers & Profiles › Identifiers › `com.spacioam.alma` › quita Network Extensions ›
  Save; lo mismo en `com.spacioam.alma.tunel`, o bórralo (Apple puede no dejar borrar uno que ya se subió). La próxima subida de main rehace su perfil.

## En el iPhone

1. En TestFlight › Alma, apaga **Actualizaciones automáticas** y toca **Actualizar**. En Safari, `alma://control` abre «Alma usa tu iPhone» con su número.
2. Toca **Encender** y después **Conectar**. Acepta la VPN de Alma y la red local. Es un camino dentro del teléfono, no sale a internet.
3. Toca **Vincular**. Salen seis números: apréndetelos y, sin cerrar Alma, ve a Ajustes › Privacidad y seguridad › **Modo de desarrollador** (al final).
   Toca **Alma** y escríbelos.
4. Ahí mismo prende el **Modo de desarrollador**. El iPhone se reinicia; al volver, confirma y pon tu clave.
5. Abre Alma, toca **Conectar** y, si lo pide, **Preparar este iPhone** (20 MB, con Wi-Fi). **(Sin comprobar en un iPhone.)**
6. Cuando diga **Conectado**, prueba: `abre Reloj` · `abre Reloj, toca Alarmas, baja y vuelve al inicio`.

**Para pararla:** toca **Parar** en la isla o vuelve a Alma.

## Si algo no sale

Manda una captura de **Diagnóstico**, en esa misma pantalla: dice en qué paso se detuvo y el código del error.

| Se detuvo en | Qué suele ser |
|---|---|
| Camino dentro del iPhone | No se aceptó la VPN, o hay otra prendida |
| Vínculo | Se acabó el tiempo o el código no coincidió: vincula otra vez |
| Modo de desarrollador | Está apagado. Si no aparece en Ajustes: ciérralo y ábrelo con el código a la vista en Alma |
| Piezas de Apple | El Código dice en qué quedó (`piezas`), qué falta (`falta`: 1 pantalla · 2 toques · 4 teclas · 8 giro) y el error; los números están en `alma_preparar.rs`. Si iOS pide unas más nuevas, se cambian en `MandoPreparar.swift` |
| Pantalla y toques | El iPhone ya está preparado y no llegó la foto en 30 s. El Código dice el error de la conexión. Bloquea el giro, déjalo derecho y reintenta |

## Para quitarla

Apaga el **Modo de desarrollador** (con él prendido el iPhone queda menos protegido), quita «Alma» en Ajustes › General › VPN y gestión de
dispositivos, e instala la última de siempre desde TestFlight, sin borrar Alma.
