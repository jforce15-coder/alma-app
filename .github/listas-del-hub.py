#!/usr/bin/env python3
"""Las listas de lo delicado son las mismas en la app y en el Hub (una sola lista, dos copias).

App: Alma/DelicadoReglas.swift (accion, campo) y Alma/EntrarReglas.swift (entradaRE).
Hub: apps-script/pideclaro.js (PIDE_ACCION_, PIDE_CAMPO_) y apps-script/sesiones.js (SES_ENTRADA_RE_), con su prueba .github/pide-claro.js.
Las dos pruebas guardan la misma huella: quien cambia una lista cambia la otra y pone la huella nueva en los dos repos.
"""
import hashlib
import re
import sys

HUELLA = "0b3435d7bf0a20ea"


def bloque(texto, nombre):
    m = re.search(r'static let ' + nombre + r' = #"""\n(.*?)\n"""#', texto, re.S)
    return "|".join(m.group(1).split("\n")) if m else ""


reglas = open("Alma/DelicadoReglas.swift", encoding="utf-8").read()
entrada = re.search(r'static let entradaRE = "(.*)"\n', open("Alma/EntrarReglas.swift", encoding="utf-8").read())
listas = [bloque(reglas, "accion"), bloque(reglas, "campo"), entrada.group(1).replace("\\\\", "\\") if entrada else ""]
huella = hashlib.sha256("\n".join(listas).encode()).hexdigest()[:16]
if not all(listas) or huella != HUELLA:
    print("::error file=Alma/DelicadoReglas.swift::Cambió una lista de lo delicado (accion, campo o entradaRE): haz el mismo cambio en el Hub "
          "(pideclaro.js, sesiones.js) y pon la huella nueva, " + huella + ", aquí y en su .github/pide-claro.js.")
    sys.exit(1)
print("✓ las listas de lo delicado son las del Hub")
