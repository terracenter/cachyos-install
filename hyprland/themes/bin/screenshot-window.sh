#!/usr/bin/env bash
# Captura de la ventana activa; la guarda/anota capturas_procesar (ver capturas-lib.sh).
set -uo pipefail
# shellcheck source=capturas-lib.sh
source "${CAPTURAS_LIB:-$HOME/.local/lib/capturas.sh}"

capturas_espera
# Sin ventana activa hyprctl devuelve {} y jq no imprime nada.
geom=$(hyprctl activewindow -j | jq -r 'select(.at != null) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')
if [[ -z "$geom" ]]; then
    capturas_aviso "No hay ventana activa"
    exit 0
fi
grim -g "$geom" - | capturas_procesar
