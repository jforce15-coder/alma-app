---
name: consejo
description: "Úsalo al EMPEZAR cualquier trabajo de la app que se le entrega a Juan (carga las guías del Consejo de expertos del Hub para la app: funcionalidad, funciones de Alma, calidad, plataforma, UI/UX, diseño, rendimiento, memoria) y al TERMINAR, antes del PR o de decir «listo» (compruebas con ellas y dejas el bloque «Consejo» de la Evidencia)."
argument-hint: "[tipo: app|backend|voz|imagen|marketing|documento] | auditoria | expertos"
---

# /consejo · las guías de los expertos (en la app)

Es el mismo `/consejo` del Hub (Juan, 22-dic-2026; Decisión 114 del Hub, `docs/decisiones/114-consejo-de-expertos.md`). Las guías
viven solo allá; aquí no se copian.

1. **Al empezar, carga tus guías** (tipo `app` por omisión) y trabaja con ellas,
   siempre desde el `main` del Hub recién traído, sin cambiar ningún archivo de la copia compartida (puede ser vieja):

   ```
   H=<carpeta de Hub-Spacioam>; T=<scratchpad>/guias-main; mkdir -p "$T"
   git -C "$H" fetch -q origin main && git -C "$H" archive origin/main .github .claude/skills/consejo | tar -x -C "$T" && node "$T/.github/consejo.js" --guias=app
   ```

   Sin el Hub en la sesión, antes: `git clone -q --depth 1 https://github.com/jforce15-coder/Hub-Spacioam.git <scratchpad>/hub` y `H` es esa carpeta.
   **Si no ves «# Guía · Funcionalidad», no cargó.** A un subagente que construye, su encargo le manda correr ese comando primero.
2. **En la app, además:** lógica en `Alma/<Algo>Reglas.swift` con su prueba en `Pruebas/` y su paso en `testflight.yml`; la roca
   `RocaAlma`; las áreas seguras y la Dynamic Island; iPhone y iPad; y que nada se trabe en el aparato.
3. **Al terminar, compruébalo tú:** cada guía contra tu diff, una vez. Lo CRÍTICO y ALTO se arregla antes de entregar. Las guías
   orientan, no frenan: ninguna quita una función.
4. **Seguridad, siempre en el momento:** con llaves, dinero, envíos, datos privados, sesiones o roles, corre `revisor-seguridad`.
5. **Bloque** para la Evidencia del PR, un renglón por guía con qué comprobaste y cómo (la forma exacta está en el `/consejo` del
   Hub). Lo revisa `/verify`. Un cambio chico donde todo es tinta: `Consejo: no aplica: <por qué>`.

`/consejo auditoria` y `/consejo expertos` se hacen como dice el del Hub (`.claude/skills/consejo/SKILL.md`); el revisor es el
agente `consejo-miembro`.
