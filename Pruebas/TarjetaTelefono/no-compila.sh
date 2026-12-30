#!/bin/bash
# El orden usada → campos → hoja → leer no se puede escribir mal: cada bandera de no-compila.swift tiene que dar SU error.
# Uso, desde la raíz: bash Pruebas/TarjetaTelefono/no-compila.sh   (en la Mac, xcrun swiftc; en Linux, swiftc si está)
set -u
if command -v xcrun >/dev/null; then set -- xcrun swiftc
elif command -v swiftc >/dev/null; then set -- swiftc
else echo "Sin Swift aquí: lo revisa la Mac del PR."; exit 0; fi
f=(Alma/TarjetaTelefonoReglas.swift Alma/TarjetaReglas.swift Alma/TarjetaCampos.swift Alma/SesionesReglas.swift Pruebas/TarjetaTelefono/no-compila.swift)
"$@" -typecheck "${f[@]}" || { echo "::error::el control de no-compila.swift tiene que compilar"; exit 1; }
niega() {   # bandera, lo que dice el compilador
  local s; if s=$("$@" 2>&1); then return 1; fi; printf '%s' "$s"
}
for caso in "SI_SIN_HOJA|SiLlenar' initializer is inaccessible" "FICHA_SIN_MIRAR|Lista' initializer is inaccessible" "HOJA_SIN_FICHA|cannot convert value of type 'TarjetaReglas.Permiso'" "GRABANDO_SIN_MIRAR|missing argument for parameter 'grabando'"; do
  b=${caso%%|*}; dice=${caso#*|}
  s=$(niega "$@" -typecheck -D "$b" "${f[@]}") || { echo "::error::$b compila, y no debería"; exit 1; }
  grep -qF "$dice" <<<"$s" || { echo "::error::$b no compila, pero por otra cosa:"; echo "$s"; exit 1; }
  echo "✓ no se puede escribir: $b"
done
