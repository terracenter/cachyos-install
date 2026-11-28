#!/usr/bin/env bash
# Captura de un área: slurp elige, grim captura; la guarda/anota capturas_procesar (ver capturas-lib.sh).
set -uo pipefail
# shellcheck source=capturas-lib.sh
source "${CAPTURAS_LIB:-$HOME/.local/lib/capturas.sh}"

geom=$(capturas_area) || exit 0
capturas_espera
grim -g "$geom" - | capturas_procesar
