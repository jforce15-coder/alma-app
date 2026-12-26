# Spec: un solo orden para todo lo de la persona
**Proyecto:** Alma App › Un solo orden. **Kit:** construir. **Decisiones del Hub que toca:** 018 (el trabajo se nombra por Proyecto ›
Subproyecto), 065 (módulos y Núcleo común), 126 y 130 (Alma nunca borra sin permiso), 202 (Find by ALMA).

## Problema
La persona tiene sus cosas en muchos lados y cada lado con su propio orden. Hoy en Alma hay tres que no se hablan: las fotos van por
**Categoría** (`CategoriasReglas`), los archivos por otra lista (`OrdenarReglas.Categoria`) y el trabajo por **Proyecto ›
Subproyecto** (Hub). Las páginas que abre no tienen ninguno, y Google Drive, iCloud Drive, los correos y las conversaciones con
otros asistentes no están. Para encontrar algo hay que acordarse de en qué app quedó.

Juan (26-dic-2026): «un solo sistema de clasificación que abarque todo lo de la persona… que se adapte a la persona… los álbumes ya
creados se respeten y se metan dentro… excluir todo aquello que ejecutan los agentes… con el browser vamos a hacer lo mismo». Y el
orden importa: primero clasificar, después (si acaso) borrar. La idea viene de los Spaces de Arc y de Crest: entrar a un espacio y
ver ahí todo lo suyo.

## Solución
Un orden de **dos niveles y nada más: Mundo › Carpeta**. Un mundo es una parte de la vida de la persona. Adentro están juntas sus
páginas, fotos, archivos, correos y conversaciones, sin importar de dónde vienen.

- **Se adapta a cada quien.** Alma propone mundos con lo que la persona ya tiene: un nombre que se repite en dos lugares (un álbum y
  una carpeta de Drive) o un proyecto. De fábrica solo hay mundos neutros, y se ven cuando tienen algo adentro.
- **Se respeta lo que ya existe.** Un álbum o una carpeta entra entero, con su nombre y lo de adentro: solo gana un lugar. El
  original no se mueve, no se renombra y no se borra.
- **Si no está claro, pregunta.** Queda en «Por ordenar» con una sugerencia, por confirmar. No se inventa un lugar.
- **La persona manda.** Lo que corrige gana siempre, se recuerda y enseña para lo parecido.
- **Solo lo de la persona.** Lo que abren Los 4, las manos, la Macro o la voz no entra: el código no lo deja escribir.
- **Se queda en el teléfono**, cifrado y fuera del respaldo.

Los tres órdenes de hoy no se borran: la Categoría sigue diciendo **qué es** una foto o un archivo, y Proyecto › Subproyecto sigue
nombrando **el trabajo**. El mundo dice **de qué parte de su vida** es.

## Historias
1. Como persona, abro una página en el navegador y ya queda en su mundo, sin hacer nada.
2. Como persona, lo que hacen Los 4 por mí nunca aparece mezclado con lo mío.
3. Como persona, mis páginas de banco, contraseñas y pagos nunca quedan guardadas.
4. Como persona, encuentro mis álbumes como los dejé, dentro del mundo que les toca.
5. Como persona, al conectar una fuente nueva (Fotos, iCloud Drive, Google Drive, correo) Alma me sugiere mis mundos antes de ordenar.
6. Como persona, entro a un mundo y veo juntas sus páginas, fotos, archivos, correos y conversaciones.
7. Como persona, muevo algo de lugar una vez y Alma aprende.
8. Como persona, veo lo que está por confirmar y lo resuelvo con un toque.
9. Como persona, puedo apagar que se guarden mis páginas y borrar las guardadas.

## Tickets (cada uno se prueba solo)
| # | Qué | Estado |
|---|---|---|
| 1 | La base y las páginas: `MundoReglas` (Núcleo común), `MundosGuardados` y las páginas que abre la persona en el navegador de Alma. | este PR |
| 2 | Fotos y álbumes: cada álbum de la persona es una carpeta (los «Alma · …» no cuentan: los armó Alma); las fotos sueltas, por su Categoría y lo que Vision vio. Primeros mundos propuestos. | sigue |
| 3 | Archivos e iCloud Drive: la carpeta que la persona eligió, con sus carpetas tal cual. | sigue |
| 4 | Google Drive y correos: por el Hub, que ya tiene la conexión. Pide antes la respuesta a P4. | sigue |
| 5 | Conversaciones: las de Alma con su tema y proyecto; las de otros asistentes, con el archivo que la persona exporta. | sigue |
| 6 | La pantalla **Tus mundos** en Alma, con las páginas: carpetas, barra o estantes, «por confirmar», apagar y borrar. | este PR |
| 7 | Lo mismo en la app aparte del navegador (P5). | sigue |

## Cómo funciona el ticket 1
- **Quién abrió la página.** Una `Pieza` pide un sello, `DeLaPersona`, que no se puede crear fuera de `MundoReglas`: hacerlo no
  compila, y hay una prueba de eso. El sello lo da `Rastro` con una prueba: un dedo de verdad en la página (un clic de JavaScript no
  pasa por ahí), lo escrito en la barra, o un enlace tocado en otra app. Sin prueba, o con un agente cerca, no hay sello.
- **Qué no entra nunca:** bancos, entrar, contraseñas, códigos, pagos, correo web, páginas de Spacio AM, aparatos de la casa, resultados
  del buscador y toda página donde el detector de la pausa de privacidad vea algo. Si aparece después, la página sale.
- **Qué se guarda:** la dirección sin usuario, sin `?` y sin `#`, el título sin correos ni números largos, la fecha y su lugar.
  Tope de 1000 páginas y 180 días; las que la persona acomodó no vencen.
- **Pestañas privadas:** el navegador hoy no tiene. Si nacen, no entran: una sesión que no se guarda no da páginas.

## La pantalla (ticket 6)
Tinta de Juan (26-dic-2026): «A mí me gustan carpetas, pero yo creo que esto es una opción que deberíamos dejar abierta para que el
usuario pueda escoger. Que tal vez el default sea carpetas, pero que también haya un toggle… en la parte de arriba donde el usuario
pueda cambiar de vista.»

- **Vista** = carpetas (de fábrica), barra o estantes. Se elige arriba y se recuerda en el teléfono (`MundoReglas.Vista`). Es solo una
  forma de ver: el orden de abajo es el mismo en las tres.
- **Dónde:** en la cuadrícula de pestañas del navegador, arriba. La cuadrícula sigue igual.
- **Por confirmar:** cada página con el lugar que Alma sugiere: «Está bien» u otro lugar.
- **Apagar y borrar** las páginas guardadas, desde el menú.
- Lo que aún no se conecta (fotos, archivos, correos, conversaciones, lo que abrieron Los 4) no se enseña.

## Lo que falta decidir (niebla)
- **P1 · Lo que se busca.** Juan pidió clasificar «las búsquedas». Hoy entran las páginas que se abren desde una búsqueda, pero no las
  palabras buscadas, porque van después del `?`. Recomendado: dejarlo así; las palabras dicen más de alguien que las páginas.
- **P2 · Lo que la persona pide por voz.** «Abre tal página» lo hace Alma con sus manos, así que hoy no entra. Recomendado: que
  entre solo la página que la persona nombró, no los pasos de en medio.
- **P3 · Los nombres de los álbumes.** Juan dijo que se respeten, y también que «a veces las modificaciones van a ser necesarias».
  Recomendado: Alma nunca renombra sola; lo sugiere y la persona dice que sí.
- **P4 · Google Drive y correos.** Vienen por el Hub. ¿El orden sigue viviendo solo en el teléfono (el Hub manda nombres y olvida), o se
  guarda también en el Hub para verlo en la computadora? Recomendado: solo en el teléfono, por ahora.
- **P5 · La app aparte del navegador** no comparte lo guardado con Alma. Recomendado: que cada una tenga el suyo hasta el ticket 7.
- **P6 · Las páginas que son su «?»** (un video de YouTube). Sin lo de después del `?` ya no abren, así que hoy no entran.
  Recomendado: aceptar solo el número del video en una lista corta de sitios conocidos.

## Borrador para el Hub (no está escrito allá)
**Decisión 215 · Un solo orden: Mundo › Carpeta para todo lo de la persona.** Dos niveles como máximo. Los mundos salen de lo que la
persona ya tiene y nunca van fijos en el código. Un álbum o carpeta existente se respeta entero. Lo que corrige la persona gana
siempre. Lo que abren los agentes no entra. Se queda en el teléfono. La Categoría (qué es) y Proyecto › Subproyecto (el trabajo, 018)
siguen; ninguna de las dos se vuelve un tercer nivel. Dónde vive: alma-app, `Alma/MundoReglas.swift` y `Alma/MundosGuardados.swift`.

**Glosario:**
- **Mundo:** una parte de la vida de la persona, con todo lo suyo adentro, venga de donde venga. Evitar: espacio, space, esfera, categoría.
  No es **Mundo con IA** (el fondo de un Video de artista).
- **Carpeta de un mundo:** el segundo y último nivel; puede ser un álbum o una carpeta que ya existía. No es la **Carpeta** de la Bandeja.
- **Por ordenar:** el mundo de lo que todavía no está claro. Evitar: otros, varios, sin clasificar.
