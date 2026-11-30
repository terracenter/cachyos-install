#!/usr/bin/env bash
# Protector de pantalla de Hyprland: lluvia de cmatrix a pantalla completa.
# Lo lanza hypridle (ver idle-settings). Con --bloquear, al cerrarse pide la contrasena
# (abre hyprlock, igual que Super+L); sin la opcion, cierra sin contrasena.
# Se cierra con una tecla (cmatrix -s). El movimiento del mouse lo cierra hypridle (on-resume).
# hyprlock usa el protocolo ext-session-lock: no se puede dibujar nada encima, por eso el
# protector corre ANTES del bloqueo, como ventana normal.
set -Eeuo pipefail

bloquear=0
[[ ${1:-} == --bloquear ]] && bloquear=1

# hypridle no debe quedar esperando: el protector se relanza desacoplado.
if [[ -z ${SCREENSAVER_DESACOPLADO:-} ]]; then
    SCREENSAVER_DESACOPLADO=1 setsid -f "$0" "$@" > /dev/null 2>&1
    exit 0
fi

bloquear_pantalla() {
    pidof hyprlock > /dev/null 2>&1 || hyprlock
}

# Ya bloqueada o ya con protector: no hacer nada.
if pidof hyprlock > /dev/null 2>&1 || pgrep -x cmatrix > /dev/null 2>&1; then
    exit 0
fi

# Sin cmatrix o sin terminal el bloqueo igual se aplica: nunca queda la pantalla abierta.
if ! command -v cmatrix > /dev/null 2>&1 || ! command -v alacritty > /dev/null 2>&1; then
    [[ $bloquear -eq 1 ]] && bloquear_pantalla
    exit 0
fi

alacritty --class org.cachyos.screensaver,org.cachyos.screensaver \
    -o 'window.startup_mode="Fullscreen"' \
    -o 'window.decorations="None"' \
    -o 'window.opacity=1' \
    -e cmatrix -s -b || true

[[ $bloquear -eq 1 ]] && bloquear_pantalla
exit 0
