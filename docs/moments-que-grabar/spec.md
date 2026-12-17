# Moments: Alma te dice qué grabar (v2: marcas y tomas guiadas)

Kit **construir**. Registro de proyectos: `pjmxq25inf812`. Viene de la T6 de Moments v3 (#360: el consejo en la isla) y de la
«otra versión» que Juan eligió en Pruebas el 17-dic-2026:

> «Solo texto en island bar, pero también debería reconocer objetos visualmente y marcarlos en pantalla y recomendar tomas
> cinematográficas con orientación en pantalla guiada de los movimientos de la cámara.»

## Árbol de decisiones

| Rama | Estado | Qué quedó |
|---|---|---|
| La línea de la isla | **tinta** (Juan: A · Solo texto) | Se queda como está: la isla de siempre, forma acompaña, una frase corta. Sin icono ni letra por letra. |
| Reconocer y marcar | **tinta** (Juan: «marcarlos en pantalla») | Esquinas finas sobre la imagen en vivo con el nombre en español; hasta 3 cosas. |
| Qué se reconoce | hecho (el código responde) | Lo que Vision da en el teléfono sin modelos nuevos: personas, animales (perro, gato), lo que resalta y, para nombrarlo, las etiquetas del consejo. |
| Dónde corre | **tinta** (T6, hay check) | Todo en el teléfono; nada sale ni se guarda. Los mismos 2 cuadros por segundo del consejo. |
| Mientras se graba | **tinta** (T6: «Alma calla y no mira») | Las marcas se van con el consejo; no hay cuadros mientras se graba. |
| En el iPad o sin isla | **tinta** (T6: sin isla Alma no aconseja) | Igual que el consejo: hoy solo con isla. Si Juan las quiere en el iPad, es otro ticket. |
| Tomas cinematográficas | niebla chica | Lista fija de tomas según lo marcado (acercarse, rodear, barrido, de abajo); la frase en la isla y una flecha en la imagen. |
| Guía del movimiento | niebla chica | La flecha sigue el giroscopio: se pone verde cuando el movimiento va bien, y se va si te paras. |

Las dos ramas en niebla no cambian lo que Juan paga ni lo que ya vio; se deciden mirando el banco de la T3.

## Historias de usuario

1. Como administrador, con la Cámara en Moments y sin grabar, veo en la isla una frase corta de qué grabar, solo texto.
2. Como administrador, veo marcadas en la imagen hasta 3 cosas que Alma reconoce (personas, animales, lo que resalta), con
   su nombre en español cuando lo sabe.
3. Como administrador, las marcas siguen a lo marcado sin temblar y se van cuando ya no está.
4. Como administrador, al grabar las marcas y el consejo desaparecen; al soltar, vuelven.
5. Como administrador, Alma me recomienda una toma de cine según lo que marcó («Rodéalo despacio», «Acércate lento»).
6. Como administrador, una guía en la pantalla me muestra hacia dónde mover el teléfono y me dice si lo hago bien.
7. Como administrador con VoiceOver, escucho lo que Alma marca.

## Tickets (rebanadas verticales)

- **T1 · Marcas en la imagen** (historias 1–4 y 7). `MomentsMarcasReglas` + `MomentsMarcas` + el paso «Probar Alma marca
  lo que ve en Moments». Lista en este PR.
- **T2 · Tomas de cine** (historia 5): lista fija de tomas por tema y por lo marcado (`MomentsTomaReglas`), la frase en la
  isla en lugar del consejo cuando hay algo marcado.
- **T3 · Guía del movimiento** (historia 6): flecha sobre la marca principal y el giroscopio (CoreMotion) que dice «así» o
  «más despacio». Banco con 2–3 formas de flecha antes de construir.
