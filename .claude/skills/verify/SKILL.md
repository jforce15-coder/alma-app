---
name: verify
description: "Úsalo antes de abrir o actualizar un PR de alma-app y antes de decir «listo»: corre las revisiones de testflight.yml que se pueden correr aquí (python3 .github/revisar-local.py), revisa el cuerpo del PR, repasa el diff contra el pedido y las reglas del Hub, y espera el «TestFlight» del PR (pruebas Swift y compilación). Responde OK o solo lo que falla."
argument-hint: "[número del PR | archivo con el borrador del cuerpo]"
---

# /verify · la revisión antes del PR de la app

El mismo método que el `/verify` del Hub (CLAUDE.md §6 del Hub: solo lo que tarda segundos antes del PR), con lo de la app:
las pruebas Swift y la compilación corren en la Mac de GitHub (`.github/workflows/testflight.yml`). Idea tomada del
verification-loop de everything-claude-code (ver `.claude/NOTICE.md`).

## Pasos

Trabaja en tu worktree (`git rev-parse --show-toplevel`), nunca en el repo compartido.

1. **Base al día.** `git fetch -q origin main`; haz commit de lo que tengas en tu rama (nunca en `main`).
2. **Revisiones locales.** `python3 -I .github/revisar-local.py`. Lee los pasos «Probar …» de `testflight.yml` (un paso
   nuevo entra solo). En Linux corre sus revisiones con grep y awk, revisa que existan los `.swift` que compila cada paso, que
   cada `Pruebas/<Nombre>/main.swift` tenga su paso y la sintaxis de `.github`; en una Mac corre además las pruebas Swift.
   Dice «OK (…)» o solo lo que falla.
3. **Regla nueva con su prueba.** Si el cambio agrega lógica pura (`Alma/<Algo>Reglas.swift`), lleva su
   `Pruebas/<Algo>/main.swift` y su paso «Probar …» en `testflight.yml` (`xcrun swiftc <archivos> Pruebas/<Algo>/main.swift`).
   Si quitaste o renombraste un `.swift`, que el paso 2 no diga «No existe».
4. **Mensajes de commit.** `git log origin/main..HEAD --format=%B`: en español, sin acentos graves y sin identificadores de
   modelo; terminan con las líneas de atribución de la sesión.
5. **Cuerpo del PR.** Con el número: `gh api repos/jforce15-coder/alma-app/pulls/<n> --jq .body > <scratchpad>/pr-cuerpo.md`
   (o escribe ahí el borrador). Revísalo con la revisión del Hub (Pruebas guiadas):
   `CUERPO="$(cat <scratchpad>/pr-cuerpo.md)" node <Hub-Spacioam>/.github/como-probarlo.js`: «Cómo probarlo» de 2 a 6 pasos
   numerados, cada uno con «Debería…» (Alma se los lee a Juan como prueba guiada), o «Nada que probar: <por qué>». Si el Hub
   no está en la sesión: `gh api repos/jforce15-coder/Hub-Spacioam/contents/.github/como-probarlo.js -H 'Accept: application/vnd.github.raw' > <scratchpad>/como-probarlo.js`.
   Y que estén las secciones Resumen · Evidencia antes y después · Peligros al unir
   (`grep -ciE '^##+ *(resumen|evidencia|peligros)' <scratchpad>/pr-cuerpo.md` da 3).
   Y el bloque del **Consejo de expertos** (`/consejo`, Decisión 114 del Hub; córrelo antes de este skill):
   `CUERPO="$(cat <scratchpad>/pr-cuerpo.md)" node <Hub-Spacioam>/.github/consejo.js <Hub-Spacioam> --pr` (el bloque
   con sus guías: «Guías · app» y un renglón por guía, con su «Resultado» OK, o «Consejo: no aplica: <por qué>»; es lo mismo
   que revisa el check «Consejo» del PR). Sin el Hub en la sesión, baja `.github/consejo.js` y
   `.claude/skills/consejo/miembros.json` con `gh api … -H 'Accept: application/vnd.github.raw'` a una carpeta del
   scratchpad con esas mismas rutas y pásala como primer argumento.
6. **Repaso propio del diff** (`git diff origin/main...HEAD`):
   - **Contra el pedido:** cada cosa pedida, hecha o no; nada de más.
   - **Reglas:** las de la app en `docs/PIRAMIDE.md` y `ESTANDARES.md` del Hub (una sola roca `RocaAlma`, `TapSeguro` para el
     micrófono, `arrancarRespaldo` para la voz local, `VozNeuralReglas.sereno`…). Las palabras que ve Juan salen del glosario
     del Hub (`docs/GLOSARIO.md`), nunca de su columna «Evitar».
   - **Voz y ElevenLabs:** nada de cambiar end_call, protecciones, LLM ni voz de ElevenLabs sin una llamada real.
   - **Repo público:** nada de llaves (van en los secretos: `ASC_*`, `GOOGLE_MAPS_IOS_KEY`), tokens, teléfonos, correos ni
     datos de huéspedes. Si tocas sesión, llaves, permisos o lo que se manda al Hub, corre el agente `revisor-seguridad`.
7. **Después de subir.** Espera el check «TestFlight» del PR (las pruebas Swift y «Compilar sin firmar»):
   `gh api repos/jforce15-coder/alma-app/commits/<sha>/check-runs --jq '.check_runs[] | "\(.name) \(.status) \(.conclusion)"'`.
   Si sale rojo, lee el paso que falló y arréglalo; no digas OK antes.

## Respuesta

```
/verify · alma-app · <rama> · <commit corto>
Revisiones locales OK (N; M pruebas Swift en la Mac) | FALLA: <paso>: <primera línea>
Pruebas nuevas     OK | Falta Pruebas/<Algo> o su paso
Commits            OK | <qué>
Cuerpo del PR      OK | FALLA: <lo que falta>
Consejo            OK (guías) | NO: <qué falta> | falta correr /consejo
Contra el pedido   OK | Falta: <qué>
TestFlight del PR  verde | rojo: <paso> | aún corre
Resultado          OK, listo para unir | NO: arregla lo de arriba
```
