# alma-app (Claude, léelo antes de empezar)

**Primero lee completos `claudio/CLAUDIO.md` (quién eres y cómo trabajas: la única copia, igual en todo cerebro; Decisión 149 del Hub) y
`claudio/puertas/sesion.md` (cómo entra y sale el trabajo) de Hub-Spacioam**, si este pedido no llegó ya con ellos. Si algo de aquí
los contradice, mandan ellos.

La app de iPhone y iPad de Alma. El método y las reglas son los del Hub: lee también el CLAUDE.md, ESTANDARES.md, docs/GLOSARIO.md y
docs/PIRAMIDE.md de Hub-Spacioam (si no está en la sesión, en GitHub: jforce15-coder/Hub-Spacioam). Este repo es **público**.

- Cada PR se compila y prueba en una Mac de GitHub (`.github/workflows/testflight.yml`); al unir sube a TestFlight. La lógica
  va en `Alma/<Algo>Reglas.swift` con su prueba `Pruebas/<Algo>/main.swift` y su paso «Probar …» en `testflight.yml`.
- **Piezas compartidas del Hub** (`PiezasTokens.swift`, `RocaTokens.swift`; Decisión 136 del Hub): la compilación las genera sola
  desde el main del Hub (`.github/piezas-del-hub.sh`, paso «Traer las piezas del Hub»); la copia del repo es el respaldo. Nunca
  las edites a mano: para dejar la copia al día, corre `bash .github/piezas-del-hub.sh` y súbela en tu PR.
- **Herramientas de la sesión** (`.claude/`): `/checkpoint` al empezar, antes de un cambio grande y al terminar (estado al
  registro de proyectos del Hub); el agente `planificador` antes de construir algo con niebla o grande; `revisor-seguridad`
  si tocas llaves, la sesión, permisos o lo que se manda al Hub; `actualizador-docs` si cambia una función o un concepto;
  `/consejo` al empezar (tus guías, del Hub; Decisión 114) y antes de entregar (su bloque en la Evidencia; lo revisa el
  check «Consejo»); `/verify` antes de abrir el PR (`python3 -I .github/revisar-local.py` y el check «TestFlight»; pega su bloque en la
  Evidencia); `/learn` al cerrar una corrección de Juan.
- **Módulos que también son apps aparte** (Decisión 065 y 067 del Hub): Clubs vive en `Clubs/` y no importa nada de `Alma/`
  fuera del núcleo común (tema, roca, audio); habla con Alma solo por `ClubsVentanilla` (en Alma: `Alma/ClubsEnAlma.swift`) y
  con los datos solo por `ClubsServidor` (fase 1: `ClubsServidorEjemplo`, grupo de ejemplo sin red). Lo cuida «Probar Clubs».
- **El Ecosistema en un solo lugar** (Decisión 065 del Hub): el Núcleo común con nombre, cada módulo con su carpeta y su app
  aparte, y los que todavía no tienen carpeta, viven en `Ecosistema.json`. Un módulo o una app aparte nueva se declara ahí primero; lo cuida
  «Probar que un módulo no importa a otro» (`.github/ecosistema.py`: un módulo no nombra a otro, la app aparte solo lleva lo
  suyo y cada módulo compila solo con su parte del Núcleo común).
