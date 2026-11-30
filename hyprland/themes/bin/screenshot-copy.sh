#!/usr/bin/env bash
# Copia un área al portapapeles, sin guardar archivo.
set -uo pipefail
# shellcheck source=capturas-lib.sh
source "${CAPTURAS_LIB:-$HOME/.local/lib/capturas.sh}"

geom=$(capturas_area) || exit 0
capturas_espera
grim -g "$geom" - | wl-copy
capturas_aviso "Captura copiada al portapapeles"
