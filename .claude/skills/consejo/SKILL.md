---
name: consejo
description: "Úsalo antes de entregar CUALQUIER trabajo de la app a Juan (antes de abrir el PR, antes de decir «listo» y antes de mandarle un resultado): reúne al Consejo de expertos del Hub (UI/UX, diseño y sistema de estilo de Alma, imágenes, interfaz por plataforma, funcionalidad, funciones de Alma, memoria, rendimiento, marketing, calidad) en paralelo con contexto limpio, y la presidencia dice qué arreglar. Deja el bloque «Consejo» para la Evidencia del PR."
argument-hint: "[tipo: app|backend|voz|imagen|marketing|documento] [lo que se entrega]"
---

# /consejo · el Consejo de expertos (en la app)

Es el mismo `/consejo` del Hub (Juan, 18-dic-2026; Decisión 114 del Hub, `docs/decisiones/114-consejo-de-expertos.md`).
Un solo modelo (Claude) que encarna a cada experto por separado; nada de otros proveedores.

1. **Lee el método y los miembros del Hub** (fuente única; no se copian aquí para que no se separen):
   - Si el Hub está en la sesión: `Hub-Spacioam/.claude/skills/consejo/SKILL.md` y `Hub-Spacioam/.claude/skills/consejo/miembros.json`.
   - Si no: `gh api repos/jforce15-coder/Hub-Spacioam/contents/.claude/skills/consejo/miembros.json -H 'Accept: application/vnd.github.raw' > <scratchpad>/miembros.json`
     (y lo mismo con `SKILL.md`).
2. **Tipo** `app` por omisión: siempre los de `siempre` (ids `funcionalidad`, `alma`, `calidad`), más los `suma` del tipo
   `app` (ids `ux`, `diseno`, `plataforma`, `rendimiento`). Como mucho 7 miembros y 2 rondas. Cada miembro se llama por su
   aporte: usa el `nombre` y el `aporte` de su ficha en `miembros.json`, nunca un nombre propio (Decisión 139 del Hub).
   Los nombres no se copian aquí: se leen del Hub.
3. Lanza un subagente `consejo-miembro` por miembro, **todos en un solo mensaje** (herramienta Agent), cada uno con su ficha
   del `miembros.json` (su `nombre`, su `aporte` y su lista), el pedido de Juan tal cual y el diff (`git diff origin/main...HEAD`).
   En la app, los de `plataforma` y `rendimiento` miran además: lógica en `Alma/<Algo>Reglas.swift` con su prueba en `Pruebas/` y su paso en `testflight.yml`, la roca
   `RocaAlma`, las áreas seguras y la Dynamic Island, iPhone y iPad, y que nada se trabe en el aparato.
4. **Presidencia:** junta, quita duplicados, arregla lo CRÍTICO y ALTO antes de entregar (MEDIO si es barato); si es visual
   o cambia lo que Juan ve o paga, es una pregunta para Juan. Ronda 2 solo con quienes marcaron CRÍTICO o ALTO.
5. **Bloque** para la Evidencia del PR (lo revisa `node <Hub-Spacioam>/.github/consejo.js --pr` desde `/verify`). Un renglón
   por miembro que se sentó, con su `nombre` de `miembros.json` y su `titulo`; un nombre propio («Marta · …») no pasa:

```
### Consejo
Consejo · app · <N> expertos · <R> ronda(s)
<nombre del id funcionalidad> · <su titulo>    OK
<nombre del id plataforma> · <su titulo>       ALTO arreglado: <qué>
Resultado                                      OK, listo para entregar | NO: <qué falta>
```

Un cambio chico donde todo es tinta: `Consejo: no aplica: <por qué>`.
