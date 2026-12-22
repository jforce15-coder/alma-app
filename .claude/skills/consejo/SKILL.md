---
name: consejo
description: "Úsalo al EMPEZAR cualquier trabajo de la app que se le entrega a Juan (carga las guías del Consejo de expertos del Hub para la app: funcionalidad, funciones de Alma, calidad, UI/UX, diseño, interfaz por plataforma, rendimiento, memoria) y al TERMINAR, antes del PR o de decir «listo» (compruebas con ellas y dejas el bloque «Consejo» de la Evidencia; lo revisa el check «Consejo»). Con «expertos», revisan este trabajo solo si Juan lo pide."
argument-hint: "[tipo: app|backend|voz|imagen|marketing|documento] | expertos"
---

# /consejo · trabajar con las guías de los expertos (en la app)

Es el mismo `/consejo` del Hub (Decisión 114 del Hub, `docs/decisiones/114-consejo-de-expertos.md`, con su enmienda del 22-dic-2026):
se trabaja con las **guías** de los expertos y ellos auditan después lo unido. Las guías y los miembros viven solo en el Hub; aquí
no se copian.

## 1. Al empezar: carga tus guías

Siempre del `main` del Hub (tipo `app` por omisión; dos tipos: `--guias=app,backend`):

```
H=<carpeta de Hub-Spacioam>; T=<scratchpad>/guias-main; mkdir -p "$T"
git -C "$H" fetch -q origin main && git -C "$H" archive origin/main .github/consejo.js .claude/skills/consejo | tar -x -C "$T" && node "$T/.github/consejo.js" --guias=app
```

Sin el Hub en la sesión, baja con `gh api repos/jforce15-coder/Hub-Spacioam/contents/<ruta> -H 'Accept: application/vnd.github.raw'`
`.github/consejo.js`, `.claude/skills/consejo/miembros.json` y cada `.claude/skills/consejo/guias/<id>.md` a `$T` con esas mismas
rutas, y corre el mismo `node "$T/.github/consejo.js" --guias=app`.

**Si no ves «# Guía · Funcionalidad», no cargó:** no sigas como si las hubieras leído. A un subagente que construye, su encargo se
las manda leer con este mismo comando. Las guías orientan, no frenan: si una empeora el resultado, haz lo mejor y dilo en su renglón.

## 2. Al terminar: compruébalo tú

Pasa cada guía contra tu diff, una vez. En la app, Interfaz por plataforma y Rendimiento miran además: lógica en
`Alma/<Algo>Reglas.swift` con su prueba en `Pruebas/` y su paso en `testflight.yml`, la roca `RocaAlma`, las áreas seguras y la
Dynamic Island, iPhone y iPad, y que nada se trabe en el aparato. Lo CRÍTICO o ALTO se arregla antes de entregar.

**Seguridad revisa siempre en el momento:** si tocas llaves, la sesión, permisos o lo que se manda al Hub, lanza `revisor-seguridad`.

## 3. El bloque «Consejo» de la Evidencia

Un renglón por guía de tu tipo, con lo que comprobaste y cómo (los nombres salen de `--guias=app`). Lo exige el check «Consejo»
del PR (`.github/workflows/consejo.yml`, que llama a `consejo-pr.yml` del Hub); un renglón vacío, copiado o con solo «OK» no pasa.

```
### Consejo
Guías · app
UI/UX               <qué comprobaste y cómo>
Diseño              <…>
Plataforma          <iPhone y iPad, áreas seguras, Dynamic Island>
Funcionalidad       <las cosas del pedido, y el caso raro que probaste>
Funciones de Alma   <qué ya existía y usaste>
Memoria             <qué se guarda y quién lo ve | no aplica: por qué>
Rendimiento         <qué mediste o contaste>
Calidad             <la prueba Swift, y que falla sin el arreglo>
Toca                nada delicado | llaves, sesiones…
Seguridad           OK: <qué miró revisor-seguridad> (solo si toca algo)
Resultado           OK, listo para entregar | NO: <qué falta>
```

Un cambio chico donde todo es tinta: `Consejo: no aplica: <por qué>`.

## /consejo expertos

Solo si Juan pide que los expertos revisen este trabajo: 2 personas, 1 ronda, como dice `/consejo expertos` del Hub.
