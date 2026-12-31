#!/bin/bash
# Le pregunta a App Store Connect por build/especial/*.ipa, o la sube.
#   version-especial-apple.sh validar   Apple la revisa y NO la publica
#   version-especial-apple.sh subir     la sube a TestFlight
# El registro es público: se muestra lo que dijo Apple (mensaje y código), sin correos ni identificadores.
set -euo pipefail
case "${1:-}" in validar) HACE=--validate-app ;; subir) HACE=--upload-app ;; *) echo "Falta decir: validar o subir."; exit 1 ;; esac
export API_PRIVATE_KEYS_DIR="$(dirname "$ASC_KEY_PATH")"
L="$RUNNER_TEMP/apple.log"; BIEN=1
xcrun altool "$HACE" -f build/especial/*.ipa -t ios --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" --output-format json > "$L" 2>&1 || BIEN=0
grep -q '"product-errors"' "$L" && BIEN=0
sed -E 's/[0-9a-fA-F]{8}-[0-9a-fA-F-]{16,}|[0-9a-fA-F]{40}/(identificador)/g; s/[[:alnum:]._%+-]+@[[:alnum:].-]+/(correo)/g' "$L" | grep -vE '"(os-version|tool-path|tool-version)"' | cut -c1-1500 | head -80
[ $BIEN = 1 ] || { echo "::error::Apple no la aceptó: su mensaje está arriba, tal cual."; exit 1; }
[ "$1" = validar ] && echo "Apple la revisó sin errores. No se publicó nada." || echo "Subida a TestFlight."
