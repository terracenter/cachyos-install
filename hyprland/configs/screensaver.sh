#!/usr/bin/env bash
# Protector de pantalla de Hyprland: lluvia de cmatrix a pantalla completa en TODOS los monitores.
# Lo lanza hypridle (ver idle-settings) sin opciones: cierra sin contrasena, y el bloqueo lo hace
# hypridle al cumplirse su tiempo. Con --bloquear (uso manual), al cerrarse abre hyprlock.
# Se cierra con una tecla (cmatrix -s): al cerrarse una ventana se cierran las demas.
# El movimiento del mouse lo cierra hypridle: listener con ignore_inhibit y on-resume = pkill -x cmatrix,
# porque al abrir esta ventana Hyprland da por reanudados los listeners normales.
# hyprlock usa el protocolo ext-session-lock: no se puede dibujar nada encima, por eso el
# protector corre ANTES del bloqueo, como ventanas normales.
# Un monitor: una ventana. Varios: se enfoca cada monitor (hl.dsp.focus, Hyprland 0.57 Lua), se abre
# alli una terminal a pantalla completa y al final se devuelve el foco al monitor original.
# Sin hyprctl o sin jq no se puede recorrer los monitores: queda una sola ventana.
set -Eeuo pipefail

CLASE=org.cachyos.screensaver
# Espera maxima, en decimas de segundo, a que aparezca cada ventana antes de pasar al monitor siguiente.
ESPERA_DS=${SCREENSAVER_ESPERA:-50}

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

pids=()

lanzar_terminal() {
    alacritty --class "$CLASE,$CLASE" \
        -o 'window.startup_mode="Fullscreen"' \
        -o 'window.decorations="None"' \
        -o 'window.opacity=1' \
        -e cmatrix -s -b &
    pids+=("$!")
}

# Nombres de monitor de hyprctl (solo caracteres seguros para el dispatcher). Vacio si no hay hyprctl o jq.
listar_monitores() {
    command -v hyprctl > /dev/null 2>&1 && command -v jq > /dev/null 2>&1 || return 0
    hyprctl monitors -j 2> /dev/null | jq -r '.[].name' 2> /dev/null | grep -E '^[A-Za-z0-9_.:-]+$' || true
}

monitor_enfocado() {
    hyprctl monitors -j 2> /dev/null | jq -r '.[] | select(.focused) | .name' 2> /dev/null | head -n 1 || true
}

enfocar() {
    hyprctl dispatch "hl.dsp.focus({ monitor = \"$1\" })" > /dev/null 2>&1 || true
}

ventanas() {
    local n
    n=$(hyprctl clients -j 2> /dev/null | jq "[.[] | select(.class == \"$CLASE\")] | length" 2> /dev/null || true)
    [[ $n =~ ^[0-9]+$ ]] && echo "$n" || echo 0
}

# Espera a que haya al menos $1 ventanas del protector: sin esto dos terminales saldrian en el mismo monitor.
esperar_ventanas() {
    local i
    for ((i = 0; i < ESPERA_DS; i++)); do
        (($(ventanas) >= $1)) && return 0
        sleep 0.1
    done
    return 0
}

mapfile -t monitores < <(listar_monitores)

if ((${#monitores[@]} < 2)); then
    lanzar_terminal
else
    original=$(monitor_enfocado)
    for m in "${monitores[@]}"; do
        enfocar "$m"
        previas=$(ventanas)
        lanzar_terminal
        esperar_ventanas $((previas + 1))
    done
    [[ -n $original ]] && enfocar "$original"
fi

# Con una ventana que se cierre, se cierran todas.
wait -n || true
kill "${pids[@]}" > /dev/null 2>&1 || true
wait > /dev/null 2>&1 || true

[[ $bloquear -eq 1 ]] && bloquear_pantalla
exit 0
