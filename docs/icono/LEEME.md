# El ícono de Alma (Alma/AlmaRoca.icon)

Juan, 16-dic-2026: «el botón roca, el oficial… con los ojos circulares de Alma y su destello a las 2 p.m.» y «fondo
transparente la mayor cantidad posible». El ícono es un archivo de Icon Composer (Xcode 26 o más nuevo; la Mac del PR
usa Xcode 27) con sus capas, de adelante hacia atrás:

| Capa | Qué es | De dónde sale |
|---|---|---|
| destello | el astro de día a las 14:00 (la chispa blanca y su resplandor dorado) | `ROCA.astro` y `astroPon` de js/sa-nav.js |
| piedra | sombra, alabastro, grano, borde y los ojos redondos (grabados como el logo) | docs/plantillas/roca-quieta.svg y `ROCA.cara.robot` |
| anillo | el anillo del halo | roca-quieta.svg |
| halo | el brillo de afuera (se esconde en Tintado y Transparente) | roca-quieta.svg |

- **El destello a las 2 p. m.**: como `astroPon`, grados = ((h · 60 + m) mod 720) / 720 · 360 desde las 12, en el
  sentido del reloj; a las 14:00 son **60°**. Su centro va a (0,5 + `astro.orbita`) = 0,64 diámetros del centro de Alma.
  La chispa va 3 veces más grande que en el inicio (`astro.sol` × 3) para que se lea a 60 pt; el resplandor es el oficial.
- **Los ojos**: donde los deja `rocaCaraPose` (cx = 51 o 491 + `cara.ojos.dx`, cy = 50,25 + `cara.ojos.dy`, en unidades
  del logo), círculos de `cara.robot.w` = 80 unidades: en la roca de radio 50, a (±13,5; −15,5) con radio 4,43.
- **Fondo**: en el modo normal iOS pide un ícono opaco. Juan eligió **B · Cielo de Alma** (16-dic-2026): en icon.json va como
  `linear-gradient` de arriba hacia abajo con el primero y el último color de `fondos.json` (Icon Composer usa 2 colores);
  en Oscuro, el oscuro (C). En Claro/Oscuro Transparente y en Tintado iOS 26 quita el relleno y deja la roca en vidrio.
- El App Clip y Jam Studio siguen con su AppIcon (se deciden aparte).

## Volver a generarlo

Con el Hub al lado (Hub-Spacioam) y Playwright:

    node docs/icono/capas.js ../Hub-Spacioam salida       # salida/capas/*.png → Alma/AlmaRoca.icon/Assets/
    node docs/icono/animada.js ../Hub-Spacioam salida A 240 12 3   # la foto de perfil animada (GIF y APNG)

Si cambia la roca (roca.json o roca-quieta.svg), se generan de nuevo las capas y se copian tal cual.
