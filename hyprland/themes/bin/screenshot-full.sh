#!/usr/bin/env bash
# Captura de toda la pantalla; la guarda/anota capturas_procesar (ver capturas-lib.sh).
set -uo pipefail
# shellcheck source=capturas-lib.sh
source "${CAPTURAS_LIB:-$HOME/.local/lib/capturas.sh}"

capturas_espera
grim - | capturas_procesar
