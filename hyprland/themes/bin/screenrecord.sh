#!/usr/bin/env bash
# Grabación de pantalla con gpu-screen-recorder; la misma tecla empieza y detiene (toggle).
#   screenrecord [pantalla]   graba el monitor enfocado
#   screenrecord area         graba un área elegida con slurp
# Carpeta, nombre y opciones: ver capturas-lib.sh y ~/.config/capturas/capturas.conf (GRABACIONES_*).
set -uo pipefail
# shellcheck source=capturas-lib.sh
source "${CAPTURAS_LIB:-$HOME/.local/lib/capturas.sh}"

ESTADO="${XDG_RUNTIME_DIR:-/tmp}/screenrecord"
PIDF="$ESTADO.pid"
ARCHIVOF="$ESTADO.archivo"
LOGF="$ESTADO.log"

# ── Detener si ya hay una grabación en curso ────────────────────────────────
if [[ -f "$PIDF" ]] && pid=$(<"$PIDF") && kill -0 "$pid" 2> /dev/null; then
    kill -INT "$pid"
    for _ in $(seq 1 50); do
        kill -0 "$pid" 2> /dev/null || break
        sleep 0.1
    done
    archivo=$(<"$ARCHIVOF")
    rm -f "$PIDF" "$ARCHIVOF"
    if [[ -s "$archivo" ]]; then
        capturas_listo "$archivo"
    else
        capturas_aviso "La grabación no generó archivo" "Grabación"
    fi
    exit 0
fi
rm -f "$PIDF" "$ARCHIVOF"

# ── Empezar ─────────────────────────────────────────────────────────────────
args=()
case "${1:-pantalla}" in
    area)
        geom=$(slurp -f '%wx%h+%x+%y') || exit 0
        [[ -n "$geom" ]] || exit 0
        args+=(-w region -region "$geom")
        ;;
    pantalla)
        monitor=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name')
        [[ -n "$monitor" ]] || {
            capturas_aviso "No se encontró el monitor enfocado" "Grabación"
            exit 1
        }
        args+=(-w "$monitor")
        ;;
    *)
        echo "Uso: screenrecord [pantalla|area]" >&2
        exit 2
        ;;
esac
[[ -z "$GRABACIONES_AUDIO" ]] || args+=(-a "$GRABACIONES_AUDIO")
# GRABACIONES_EXTRA se separa a propósito en palabras (opciones adicionales de gpu-screen-recorder).
# shellcheck disable=SC2206
args+=(-f "$GRABACIONES_FPS" -q "$GRABACIONES_CALIDAD" -c "$GRABACIONES_FORMATO" $GRABACIONES_EXTRA)

archivo=$(capturas_archivo grabaciones "$GRABACIONES_FORMATO")
capturas_espera
gpu-screen-recorder "${args[@]}" -o "$archivo" > "$LOGF" 2>&1 &
pid=$!
disown "$pid"
printf '%s\n' "$pid" > "$PIDF"
printf '%s\n' "$archivo" > "$ARCHIVOF"

# Si el programa muere al arrancar (opción inválida, región no soportada), se avisa con su último mensaje.
sleep 1
if ! kill -0 "$pid" 2> /dev/null; then
    rm -f "$PIDF" "$ARCHIVOF"
    capturas_aviso "No se pudo grabar: $(tail -n 1 "$LOGF")" "Grabación"
    exit 1
fi
capturas_aviso "Grabando… pulsa la misma tecla para detener" "Grabación"
