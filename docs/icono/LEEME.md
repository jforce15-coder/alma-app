# El ícono de Alma (Alma/AlmaRoca.icon)

Juan, 16-dic-2026: «el botón roca, el oficial… y su destello a las 2 p.m.» y «fondo transparente la mayor cantidad
posible». Juan, 17-dic-2026, en la prueba del icono: **A · Cielo de noche** con los ojos **Λ Λ** de la roca chica y un
círculo grande que llena casi todo el cuadro. El dibujo es `icono-grande.js` (el mismo de la prueba). El ícono es un
archivo de Icon Composer (Xcode 26 o más nuevo; la Mac del PR usa Xcode 27) con sus capas, de adelante hacia atrás:

| Capa | Qué es |
|---|---|
| destello | el destello de la hora a las 2 en punto (la chispa blanca y su resplandor dorado), sobre el borde de la piedra |
| piedra | alabastro, grano, manchas, luz y los dos ojos Λ grabados (luz abajo, sombra arriba, el trazo) |
| anillo | la sombra de la piedra y el aro de Alma (azul arriba, coral y durazno abajo) |
| halo | el brillo suave del aro (se esconde en Tintado y Transparente) |

- **El destello a las 2**: 60° desde las 12 en el sentido del reloj, con su centro sobre el borde de la piedra.
- **Los ojos**: las dos Λ del monograma (`logo.monograma` de ds/tokens/roca.json del Hub), un poco más grandes y más al
  centro que en la roca chica.
- **Fondo**: en el modo normal iOS pide un ícono opaco. En icon.json va como `linear-gradient` de arriba hacia abajo con el
  primero y el último color del cielo de noche (#0E1430 → #2F3550; Icon Composer usa 2 colores); en Oscuro, #0A0E20. En
  Claro/Oscuro Transparente y en Tintado iOS 26 quita el relleno y deja la roca en vidrio.
- El App Clip y Jam Studio siguen con su AppIcon (se deciden aparte).
- La foto de perfil animada (`animada.js`, con `icono-svg.js` y `fondos.json`) sigue con la roca del Hub.

## Volver a generarlo

Con Playwright:

    node docs/icono/capas.js salida       # salida/capas/*.png → Alma/AlmaRoca.icon/Assets/ (y salida/plano-*.png para mirar)
    node docs/icono/animada.js ../Hub-Spacioam salida A 240 12 3   # la foto de perfil animada (GIF y APNG)

Si cambia el dibujo (icono-grande.js), se generan de nuevo las capas y se copian tal cual.
