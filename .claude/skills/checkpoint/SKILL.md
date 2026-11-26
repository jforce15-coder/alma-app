---
name: checkpoint
description: "Úsalo antes de un cambio grande o riesgoso en la app, al empezar y al terminar un trabajo, o cuando la sesión puede cortarse: anota el estado (rama, último commit, PRs abiertos, build de TestFlight, qué falta) en el registro de proyectos del Hub con el robot proyecto_upsert y deja un commit WIP en la rama de trabajo si hace falta."
argument-hint: "[nombre del proyecto o id pj…] [nota]"
---

# /checkpoint · el estado queda anotado antes de seguir

Igual que el `/checkpoint` del Hub: el estado va al **registro de proyectos** (Hub `apps-script/registro.js`, vista
https://hub.spacioam.com/alma/proyectos.html), que leen Juan, Claudio de la app y las demás sesiones. Lo que la sesión guarda
para sí misma sigue siendo de `/handoff-save`. Idea tomada del /checkpoint de everything-claude-code (ver `.claude/NOTICE.md`).

## 1. Junta los hechos (solo leer)

- Rama y último commit: `git branch --show-current`, `git log -1 --format='%h %s'`, `git status --short | wc -l`.
- PRs abiertos de la rama: `gh api 'repos/jforce15-coder/alma-app/pulls?state=open&head=jforce15-coder:<rama>' --jq '.[] | "#\(.number) \(.title)"'`.
- El check «TestFlight» del último commit (verde, rojo o corriendo) y, si ya se unió, si Apple dejó el build VALID.
- Qué falta, en una línea simple.

## 2. Commit WIP, solo si hace falta

Si hay cambios sin commit y lo que viene puede romperlos: commit en **tu rama de trabajo**, nunca en `main` ni en el repo
compartido. Mensaje en español, sin acentos graves ni modelos: `WIP · <qué quedó a medias>` y las líneas de atribución de la
sesión. Antes de subirlo, `python3 -I .github/revisar-local.py`; si falla, queda local y se dice en la nota.

## 3. Anótalo en el registro

La llave del robot **no se escribe nunca** (ni en el chat, ni en un archivo, ni en el comando): sale de la variable de entorno
`ROBOT_TOKEN` de la sesión, y el script no la imprime.

```
node .claude/skills/checkpoint/robot.js proyecto_upsert '{"nombre":"<proyecto>","esfera":"Propósito","area":"Spacio AM","estado":"en trabajo","que_falta":"<qué falta>","quien_espera":"sesión","donde":"alma-app #<pr o issue>","nota":"Punto de control · rama <rama> · <commit corto> · TestFlight <verde|rojo|corre>"}'
```

- Antes, busca si ya existe (`proyectos_listar` con `{"abiertos":true,"origen":"sesion_claude_code"}`) y usa su `id`; lee
  también `{"quien_espera":"sesión"}` para ver las respuestas de Juan.
- Estados, esferas y reglas de los campos: los mismos del `/checkpoint` del Hub. Nada personal en ningún campo.
- Si lo único que falta es que Juan lo pruebe en el iPhone: estado «por probar» con su `guion` (2 a 6 pasos: haces, deberia,
  donde, senal; necesita, minutos y el `build` de TestFlight), nunca «espera a Juan» ni «listo» (el robot se niega).
- Si falta `ROBOT_TOKEN`, no la pidas en el chat: deja el estado en tu respuesta y sigue.

## Respuesta

```
/checkpoint · <proyecto>
Rama        <rama> · <commit corto> · <N sin commit | limpio>
PRs         <#n título | ninguno>
TestFlight  <verde | rojo: paso | corre | build VALID>
Falta       <qué falta>
Registro    <id pj… creado | actualizado | sin llave: no anotado>
WIP         <commit hecho y subido | local | no hizo falta>
```
