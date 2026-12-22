# alma-app (Claude, léelo antes de empezar)

La app de iPhone y iPad de Alma. El método y las reglas son los del Hub: lee el CLAUDE.md, ESTANDARES.md, docs/GLOSARIO.md y
docs/PIRAMIDE.md de Hub-Spacioam (si no está en la sesión, en GitHub: jforce15-coder/Hub-Spacioam). Este repo es **público**.

- Cada PR se compila y prueba en una Mac de GitHub (`.github/workflows/testflight.yml`); al unir sube a TestFlight. La lógica
  va en `Alma/<Algo>Reglas.swift` con su prueba `Pruebas/<Algo>/main.swift` y su paso «Probar …» en `testflight.yml`.
- **Herramientas de la sesión** (`.claude/`): `/checkpoint` al empezar, antes de un cambio grande y al terminar (estado al
  registro de proyectos del Hub); el agente `planificador` antes de construir algo con niebla o grande; `revisor-seguridad`
  si tocas llaves, la sesión, permisos o lo que se manda al Hub; `actualizador-docs` si cambia una función o un concepto;
  `/consejo` antes de entregar (el Consejo de expertos del Hub, Decisión 114: 2 personas revisan en paralelo, en 1 ronda; su
  bloque va en la Evidencia); `/verify` antes de abrir el PR (`python3 -I .github/revisar-local.py` y el check «TestFlight»; pega su bloque en la
  Evidencia); `/learn` al cerrar una corrección de Juan.
- **Módulos que también son apps aparte** (Decisión 065 y 067 del Hub): Clubs vive en `Clubs/` y no importa nada de `Alma/`
  fuera del núcleo común (tema, roca, audio); habla con Alma solo por `ClubsVentanilla` (en Alma: `Alma/ClubsEnAlma.swift`) y
  con los datos solo por `ClubsServidor` (fase 1: `ClubsServidorEjemplo`, grupo de ejemplo sin red). Lo cuida «Probar Clubs».
