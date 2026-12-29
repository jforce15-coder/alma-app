# Spec: Moments, su propio módulo dentro de Alma
**Proyecto:** Alma App › Apps independientes · «Cada función, su propia app dentro de Alma» (rebanada de Moments).
**Kit:** construir. **Decisiones:** 065 y 067 del Hub (cada módulo también es app aparte; Clubs, el primero), 207 (el Kindle, la
excepción: repo abierto, no va nativo en Alma).

## Problema
Cada función de Alma va a ser una app independiente, integrada de forma nativa en Alma como Clubs. El orden es: Kindle y Tablero
fuera del Hub (Kindle hecho en Hub #2226; el Tablero se queda en Alma), luego Moments, Cocina, Jam Studio, Mapas y al final el
Navegador. Moments hoy vive revuelto dentro de `Alma/` (unos 33 archivos de Cámara, Moment y Obturador, ~11 000 líneas): nada
impide que use cualquier cosa de Alma, así que nunca podría compilar ni salir solo.

## Solución
Moments se muda a su carpeta `Moments/` por rebanadas, como Clubs: cada rebanada compila sola y la cuida
`.github/ecosistema.py` (paso «Probar que un módulo no importa a otro», con `--compilar` en la Mac del PR).

1. Como quien construye, cuando agrego algo a Moments que depende de Alma, la revisión me frena y me dice: pídelo por la
   Ventanilla o bájalo al Núcleo común.
2. Como Juan, la Cámara, los rollos y Moments funcionan igual que antes después de cada rebanada.
3. Como quien construye, cada revisión que mira «todo Alma» mira también `Moments/` (nada se escapa al mudarlo).
4. Como Juan, al final Moments puede salir como su propia app, igual que Jam Studio y Find by ALMA.

## Rebanadas
| # | Qué | Estado |
|---|---|---|
| 1 | La lógica pura (11 reglas, solo Foundation): `MomentsReglas`, `MomentsMarcasReglas`, `MomentsConsejoReglas`, `EncabezadoMomentsReglas`, `MomentoEfectosReglas`, `MomentoImagenReglas`, `CamaraReglas`, `CamaraGiroReglas`, `CreadorCamaraReglas`, `GuiasCamaraReglas`, `MorphCamaraReglas`. Módulo declarado en `Ecosistema.json` (sin Núcleo común) y las revisiones de «todo Alma» suman `Moments/`. | este PR |
| 2 | Las reglas de la toma que hoy usan otras reglas de Alma: `ObturadorReglas`, `GuiaTomaReglas`, `GuiaMovimientoReglas`, `ElegirSujetoReglas`, `RecopiladoReglas`, `CapturaReglas`. Primero se mira cuáles son de Moments y cuáles del Modo creador o de la isla; lo compartido baja al Núcleo común o se pide por la Ventanilla. | sigue |
| 3 | Las vistas (`CamaraVista`, `CamaraEnVivo`, rollos, edición, video, obturador, efectos, sonido, marcas, consejo). Nace `MomentsVentanilla` (en Alma: `Alma/MomentsEnAlma.swift`) para lo que hoy toman de Alma: la voz, la isla, la sesión de audio, el cerebro local, el estabilizador y el Puente. | sigue |
| 4 | La app aparte de Moments (target propio, su robot), como Find by ALMA. | sigue |

## Por qué así
- **Sin renombrar tipos** en la rebanada 1: los tipos siguen como están (`CamaraReglas`…) para no tocar los ~40 archivos de Alma que
  los usan. El prefijo `Moments` cuida que otro módulo no nombre a Moments; renombrar va con la rebanada 3, cuando nazca la Ventanilla.
- **Mover y no copiar:** una pieza vive en un solo lugar.
