#!/usr/bin/env bash
# Funciones comunes de las capturas y grabaciones de pantalla (#51).
# El instalador la deja en ~/.local/lib/capturas.sh; los scripts screenshot-* la cargan con `source`.
#
# La carpeta base sale de xdg-user-dir (sigue el idioma del sistema). Lo demás se cambia en
# ~/.config/capturas/capturas.conf (se carga después de los valores por defecto):
#   CAPTURAS_SUBDIR    subcarpeta de Imágenes para las capturas       (Screenshots)
#   GRABACIONES_SUBDIR subcarpeta de Vídeos para las grabaciones      (Recordings)
#   CAPTURAS_PREFIJO   inicio del nombre del archivo                  (screenshot)
#   GRABACIONES_PREFIJO inicio del nombre de las grabaciones          (recording)
#   CAPTURAS_FECHA     formato de date para el nombre                 (%Y-%m-%d_%H-%M-%S)
#   CAPTURAS_ANOTAR    1 abre Satty para anotar; 0 guarda directo     (1)
#   CAPTURAS_SATTY     opciones extra de Satty (copiar también guarda y cierra)  (--save-after-copy --early-exit copy)
#   CAPTURAS_NOTIFICAR 1 avisa con notify-send                        (1)
#   CAPTURAS_RETRASO   segundos de espera antes de capturar           (0)
#   CAPTURAS_DESPUES   comando opcional; recibe la ruta del archivo   (vacío)
#   GRABACIONES_AUDIO  fuente de audio de gpu-screen-recorder         (default_output; "" sin audio)
#   GRABACIONES_FPS / GRABACIONES_CALIDAD / GRABACIONES_FORMATO       (60 / very_high / mp4)
#   GRABACIONES_EXTRA  opciones extra para gpu-screen-recorder        (vacío)

# Valores por defecto; una variable de entorno ya definida los reemplaza (útil para una captura puntual).
: "${CAPTURAS_SUBDIR:=Screenshots}"
: "${GRABACIONES_SUBDIR:=Recordings}"
: "${CAPTURAS_PREFIJO:=screenshot}"
: "${GRABACIONES_PREFIJO:=recording}"
: "${CAPTURAS_FECHA:=%Y-%m-%d_%H-%M-%S}"
: "${CAPTURAS_ANOTAR:=1}"
# Satty: copiar (Enter o botón) también guarda el archivo y cierra; sin los dos, cerrar sin Ctrl+S no deja nada. "" = sin opciones.
: "${CAPTURAS_SATTY=--save-after-copy --early-exit copy}"
: "${CAPTURAS_NOTIFICAR:=1}"
: "${CAPTURAS_RETRASO:=0}"
: "${CAPTURAS_DESPUES:=}"
# Grabación (gpu-screen-recorder): audio del sistema por defecto; "default_output|default_input" suma el micrófono; "" = sin audio.
: "${GRABACIONES_AUDIO=default_output}"
: "${GRABACIONES_FPS:=60}"
: "${GRABACIONES_CALIDAD:=very_high}"
: "${GRABACIONES_FORMATO:=mp4}"
: "${GRABACIONES_EXTRA:=}"

CAPTURAS_CONF="${CAPTURAS_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/capturas/capturas.conf}"
# shellcheck source=/dev/null
[[ -f "$CAPTURAS_CONF" ]] && source "$CAPTURAS_CONF"

# capturas_aviso "texto": notify-send si está activado; nunca falla.
capturas_aviso() {
    [[ "$CAPTURAS_NOTIFICAR" == 1 ]] || return 0
    notify-send "${2:-Capturas}" "$1" -t 2500 || true
}

# capturas_archivo capturas|grabaciones extensión: crea la carpeta e imprime la ruta nueva.
capturas_archivo() {
    local tipo="$1" ext="$2" base sub prefijo dir
    if [[ "$tipo" == grabaciones ]]; then
        base=$(xdg-user-dir VIDEOS 2>/dev/null || printf '%s\n' "$HOME")
        sub="$GRABACIONES_SUBDIR"
        prefijo="$GRABACIONES_PREFIJO"
    else
        base=$(xdg-user-dir PICTURES 2>/dev/null || printf '%s\n' "$HOME")
        sub="$CAPTURAS_SUBDIR"
        prefijo="$CAPTURAS_PREFIJO"
    fi
    dir="$base${sub:+/$sub}"
    mkdir -p "$dir"
    printf '%s/%s-%s.%s\n' "$dir" "$prefijo" "$(date +"$CAPTURAS_FECHA")" "$ext"
}

# capturas_listo ruta: avisa y corre CAPTURAS_DESPUES con la ruta del archivo guardado.
capturas_listo() {
    capturas_aviso "Guardado en $1"
    if [[ -n "$CAPTURAS_DESPUES" ]]; then
        # shellcheck disable=SC2086  # el comando puede llevar argumentos
        $CAPTURAS_DESPUES "$1" || true
    fi
}

# capturas_area: imprime la geometría elegida con slurp; devuelve 1 si se cancela (Esc).
# Uso en los scripts: geom=$(capturas_area) || exit 0
capturas_area() {
    local geom
    geom=$(slurp) || return 1
    [[ -n "$geom" ]] || return 1
    printf '%s\n' "$geom"
}

# capturas_espera: pausa CAPTURAS_RETRASO segundos antes de capturar (menús, tooltips).
capturas_espera() {
    [[ "$CAPTURAS_RETRASO" =~ ^[0-9]+$ && "$CAPTURAS_RETRASO" -gt 0 ]] || return 0
    capturas_aviso "Capturando en ${CAPTURAS_RETRASO} s"
    sleep "$CAPTURAS_RETRASO"
}

# capturas_procesar: lee un PNG por la entrada estándar y lo guarda, anota o copia según la configuración.
capturas_procesar() {
    local archivo
    archivo=$(capturas_archivo capturas png)
    if [[ "$CAPTURAS_ANOTAR" == 1 ]]; then
        # CAPTURAS_SATTY se separa a propósito en palabras (opciones adicionales de Satty).
        # shellcheck disable=SC2086
        satty --filename - --output-filename "$archivo" --copy-command wl-copy $CAPTURAS_SATTY
    else
        tee "$archivo" | wl-copy
    fi
    # Satty no crea el archivo si se cierra sin guardar: entonces no hay nada que avisar.
    if [[ -s "$archivo" ]]; then
        capturas_listo "$archivo"
    fi
}
