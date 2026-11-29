#!/usr/bin/env bash
# Prueba de las capturas y grabaciones de pantalla de Hyprland (#51).
# Estática: no abre ventanas ni captura nada. Uso, desde la raíz del repositorio: bash hyprland/probar-capturas.sh
# Imprime PASS o FAIL por caso y, al final, TOTAL con la cuenta.
set -u
export LC_ALL=C.UTF-8
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="$AQUI/themes/bin"
CORE="$AQUI/install/basico/core.sh"
APPS="$AQUI/install/apps"
HOTKEYS="$AQUI/install/basico/hotkeys.sh"

TOTAL=0
FALLOS=0
caso() { # nombre esperado obtenido
    TOTAL=$((TOTAL + 1))
    if [[ "$2" == "$3" ]]; then
        echo "PASS $1"
    else
        FALLOS=$((FALLOS + 1))
        echo "FAIL $1"
        echo "     esperado: $(printf '%s' "$2" | tr '\n' ' ')"
        echo "     obtenido: $(printf '%s' "$3" | tr '\n' ' ')"
    fi
}

# Paquetes que instala la base (el arreglo packages=( … ) de core.sh).
base=$(awk '/^packages=\(/{d=1;next} d&&/^\)/{d=0} d{print $1}' "$CORE")
caso "core.sh declara su lista de paquetes" "1" "$([[ -n "$base" ]] && echo 1 || echo 0)"

# ── Todo programa que usan los scripts de captura lo instala la base ─────────
# binario → paquete que lo trae
declare -A PAQUETE=(
    [grim]=grim [slurp]=slurp [satty]=satty [wl-copy]=wl-clipboard
    [notify-send]=libnotify [jq]=jq [hyprctl]=hyprland
    [gpu-screen-recorder]=gpu-screen-recorder
)
faltan=""
for script in "$BIN"/screenshot-*.sh "$BIN"/screenrecord*.sh "$BIN"/capturas-lib.sh; do
    [[ -f "$script" ]] || continue
    sin_comentarios=$(sed 's/^[[:space:]]*#.*//' "$script")
    for bin in "${!PAQUETE[@]}"; do
        # el programa aparece como comando (inicio de palabra tras espacio o | ( & ;), no en un comentario
        if grep -qE "(^|[[:space:]|(&;])$bin([[:space:]]|\\)|\$)" <<<"$sin_comentarios" && ! grep -qx "${PAQUETE[$bin]}" <<<"$base"; then
            faltan+="$(basename "$script"):$bin(${PAQUETE[$bin]}) "
        fi
    done
done
caso "la base instala todos los programas que usan los scripts de captura" "" "$faltan"

# ── Un solo dueño: la base; el instalador de apps no repite grim, slurp ni satty ─
repetidos=$(grep -lwE 'grim|slurp|satty' "$APPS"/*.sh 2>/dev/null | tr '\n' ' ' || true)
caso "los instaladores de apps no instalan grim, slurp ni satty" "" "$repetidos"

# ── Cada atajo de captura apunta a un script que existe ─────────────────────
rotos=""
while IFS= read -r nombre; do
    [[ -f "$BIN/$nombre.sh" ]] || rotos+="$nombre "
done < <(grep -oE '\.local/bin/(screenshot|screenrecord)[a-z-]*' "$HOTKEYS" | sed 's|.*/||' | sort -u)
caso "cada atajo de captura apunta a un script de themes/bin" "" "$rotos"

# ── El instalador deja la librería y la configuración, sin pisar la del usuario ──
APARIENCIA="$AQUI/install/configuracion/apariencia.sh"
# shellcheck disable=SC2016  # $HOME va literal: se busca el texto tal cual en apariencia.sh
caso "apariencia.sh instala capturas-lib en ~/.local/lib/capturas.sh" "1" \
    "$(grep -cF 'bin/capturas-lib.sh" "$HOME/.local/lib/capturas.sh"' "$APARIENCIA")"
# shellcheck disable=SC2016
caso "apariencia.sh crea capturas.conf solo si no existe" "1" \
    "$(grep -cF '! -f "$HOME/.config/capturas/capturas.conf"' "$APARIENCIA")"
caso "existe la plantilla themes/capturas.conf" "1" "$([[ -f "$AQUI/themes/capturas.conf" ]] && echo 1 || echo 0)"

# ── Funcional: la librería y los scripts, con los programas simulados ────────
T="$(mktemp -d)" || exit 2
trap 'rm -rf "$T"' EXIT
LOG="$T/log"
: > "$LOG"
xdg-user-dir() { case "$1" in PICTURES) echo "$T/Imágenes" ;; VIDEOS) echo "$T/Vídeos" ;; esac; }
notify-send() { echo "notify $1 | $2" >> "$LOG"; }
wl-copy() { cat > /dev/null; echo "wl-copy" >> "$LOG"; }
grim() { echo "grim $*" >> "$LOG"; printf 'PNGDATA'; }
# slurp devuelve una geometría; con SLURP_RC=1 simula Esc
slurp() { [[ "${SLURP_RC:-0}" == 0 ]] || return 1; echo "10,20 300x200"; }
satty() { echo "satty $*" >> "$LOG"; local salida=""; while (($#)); do [[ "$1" == --output-filename ]] && salida="$2"; shift; done; cat > "$salida"; }
hyprctl() { if [[ -n "${HYPR_JSON:-}" ]]; then echo "$HYPR_JSON"; else echo '{}'; fi; }
# gpu-screen-recorder simulado: crea el archivo -o al recibir SIGINT, como el real
gpu-screen-recorder() {
    local salida=""
    echo "gsr $*" >> "$LOG"
    while (($#)); do [[ "$1" == -o ]] && salida="$2"; shift; done
    trap 'echo VIDEO > "$salida"; exit 0' INT
    while :; do sleep 0.1; done
}
export -f xdg-user-dir notify-send wl-copy grim slurp satty hyprctl gpu-screen-recorder
export T LOG
export CAPTURAS_CONF="$T/no-existe.conf" CAPTURAS_LIB="$BIN/capturas-lib.sh"

nuevo=$(bash -c 'source "$CAPTURAS_LIB"; capturas_archivo capturas png')
caso "capturas_archivo: Imágenes del idioma + subcarpeta + fecha y hora" "1" \
    "$([[ "$nuevo" =~ ^$T/Imágenes/Screenshots/screenshot-[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}\.png$ ]] && echo 1 || echo 0)"
caso "capturas_archivo: crea la subcarpeta" "1" "$([[ -d "$T/Imágenes/Screenshots" ]] && echo 1 || echo 0)"
grab=$(bash -c 'source "$CAPTURAS_LIB"; capturas_archivo grabaciones mp4')
caso "capturas_archivo: Vídeos del idioma + subcarpeta + fecha y hora" "1" \
    "$([[ "$grab" =~ ^$T/Vídeos/Recordings/recording-[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}\.mp4$ ]] && echo 1 || echo 0)"

printf 'CAPTURAS_SUBDIR="Pantallazos"\nCAPTURAS_PREFIJO="foto"\nCAPTURAS_FECHA="%%Y"\n' > "$T/mi.conf"
cambiado=$(CAPTURAS_CONF="$T/mi.conf" bash -c 'source "$CAPTURAS_LIB"; capturas_archivo capturas png')
caso "capturas.conf cambia subcarpeta, prefijo y formato de fecha" "$T/Imágenes/Pantallazos/foto-$(date +%Y).png" "$cambiado"

# Esc en slurp: sale sin error, sin capturar ni avisar
: > "$LOG"
SLURP_RC=1 bash "$BIN/screenshot-area.sh" > /dev/null 2>&1
caso "screenshot-area: Esc en slurp sale con 0" "0" "$?"
caso "screenshot-area: Esc en slurp no captura" "0" "$(grep -c '^grim' "$LOG")"

# Sin ventana activa: avisa y no captura
: > "$LOG"
bash "$BIN/screenshot-window.sh" > /dev/null 2>&1
caso "screenshot-window: sin ventana activa sale con 0" "0" "$?"
caso "screenshot-window: sin ventana activa avisa y no captura" "1 0" "$(grep -c '^notify.*No hay ventana activa' "$LOG") $(grep -c '^grim' "$LOG")"

# Ventana activa: grim recibe su geometría
: > "$LOG"
HYPR_JSON='{"at":[5,6],"size":[700,400]}' bash "$BIN/screenshot-window.sh" > /dev/null 2>&1
caso "screenshot-window: captura la geometría de la ventana activa" "1" "$(grep -c '^grim -g 5,6 700x400 -' "$LOG")"

# Con anotación (Satty): archivo con fecha, copia con wl-copy y aviso
: > "$LOG"
bash "$BIN/screenshot-area.sh" > /dev/null 2>&1
caso "screenshot-area: Satty guarda en --output-filename y copia con wl-copy" "1" \
    "$(grep -cE "^satty --filename - --output-filename $T/Imágenes/Screenshots/screenshot-.*\.png --copy-command wl-copy --save-after-copy --early-exit copy$" "$LOG")"
caso "screenshot-area: avisa con notify-send al guardar" "1" "$(grep -c '^notify.*Guardado en' "$LOG")"

# CAPTURAS_SATTY="" quita las opciones extra; otro valor las reemplaza
: > "$LOG"
CAPTURAS_SATTY="" bash "$BIN/screenshot-area.sh" > /dev/null 2>&1
caso "CAPTURAS_SATTY vacío: Satty sin opciones extra" "1" \
    "$(grep -cE "^satty --filename - --output-filename .*\.png --copy-command wl-copy$" "$LOG")"
: > "$LOG"
CAPTURAS_SATTY="--fullscreen" bash "$BIN/screenshot-area.sh" > /dev/null 2>&1
caso "CAPTURAS_SATTY=--fullscreen reemplaza las opciones por defecto" "1" \
    "$(grep -cE "^satty .*--copy-command wl-copy --fullscreen$" "$LOG")"

# Sin anotación: guarda directo y copia
: > "$LOG"
CAPTURAS_ANOTAR=0 bash "$BIN/screenshot-full.sh" > /dev/null 2>&1
archivo=$(find "$T/Imágenes/Screenshots" -name 'screenshot-*.png' -size +0 | head -1)
caso "screenshot-full con CAPTURAS_ANOTAR=0: guarda el PNG y copia al portapapeles" "PNGDATA 1" \
    "$(cat "$archivo" 2> /dev/null) $(grep -c '^wl-copy' "$LOG")"

# CAPTURAS_DESPUES recibe la ruta
# shellcheck disable=SC2016  # el $1 es del script generado, no de este
printf '#!/usr/bin/env bash\necho "$1" > "%s/despues"\n' "$T" > "$T/hook.sh"
chmod +x "$T/hook.sh"
: > "$LOG"
CAPTURAS_ANOTAR=0 CAPTURAS_DESPUES="$T/hook.sh" bash "$BIN/screenshot-full.sh" > /dev/null 2>&1
caso "CAPTURAS_DESPUES recibe la ruta del archivo guardado" "1" \
    "$([[ "$(cat "$T/despues" 2> /dev/null)" == "$T/Imágenes/Screenshots/screenshot-"*.png ]] && echo 1 || echo 0)"

# ── Grabación: la misma tecla inicia y detiene ──────────────────────────────
export XDG_RUNTIME_DIR="$T"
HYPR_MON='[{"name":"DP-1","focused":false},{"name":"eDP-1","focused":true}]'

: > "$LOG"
HYPR_JSON="$HYPR_MON" bash "$BIN/screenrecord.sh" > /dev/null 2>&1
caso "screenrecord: la primera pulsación arranca gpu-screen-recorder en el monitor enfocado" "1" \
    "$(grep -cE "^gsr -w eDP-1 -a default_output -f 60 -q very_high -c mp4 -o $T/Vídeos/Recordings/recording-.*\.mp4$" "$LOG")"
caso "screenrecord: avisa que está grabando" "1" "$(grep -c '^notify Grabación | Grabando' "$LOG")"
caso "screenrecord: deja el pid de la grabación" "1" "$([[ -s "$T/screenrecord.pid" ]] && kill -0 "$(cat "$T/screenrecord.pid")" 2> /dev/null && echo 1 || echo 0)"

: > "$LOG"
HYPR_JSON="$HYPR_MON" bash "$BIN/screenrecord.sh" > /dev/null 2>&1
caso "screenrecord: la segunda pulsación detiene y avisa dónde quedó el video" "1" \
    "$(grep -cE '^notify Capturas \| Guardado en .*/Vídeos/Recordings/recording-.*\.mp4$' "$LOG")"
caso "screenrecord: tras detener no quedan pid ni archivo de estado" "" "$(ls "$T"/screenrecord.pid "$T"/screenrecord.archivo 2> /dev/null)"
caso "screenrecord: el video guardado existe y tiene contenido" "VIDEO" "$(cat "$T"/Vídeos/Recordings/recording-*.mp4 2> /dev/null | head -1)"

: > "$LOG"
HYPR_JSON="$HYPR_MON" SLURP_RC=1 bash "$BIN/screenrecord.sh" area > /dev/null 2>&1
caso "screenrecord area: Esc en slurp sale con 0 sin grabar" "0 0" "$? $(grep -c '^gsr' "$LOG")"

: > "$LOG"
bash "$BIN/screenrecord.sh" area > /dev/null 2>&1
caso "screenrecord area: pasa la región de slurp a gpu-screen-recorder" "1" "$(grep -c '^gsr -w region -region 10,20 300x200 ' "$LOG")"
bash "$BIN/screenrecord.sh" > /dev/null 2>&1

: > "$LOG"
HYPR_JSON="$HYPR_MON" GRABACIONES_AUDIO="" GRABACIONES_FPS=30 GRABACIONES_FORMATO=mkv GRABACIONES_EXTRA="-cursor no" bash "$BIN/screenrecord.sh" > /dev/null 2>&1
caso "screenrecord: GRABACIONES_* cambian audio, fps, formato y opciones extra" "1" \
    "$(grep -cE '^gsr -w eDP-1 -f 30 -q very_high -c mkv -cursor no -o .*\.mkv$' "$LOG")"
HYPR_JSON="$HYPR_MON" bash "$BIN/screenrecord.sh" > /dev/null 2>&1

# ── Menú de combinaciones de teclas (rofi) ──────────────────────────────────
APARIENCIA="$AQUI/install/configuracion/apariencia.sh"
# shellcheck disable=SC2016  # las comillas simples son a propósito: se busca texto literal con $
caso "combinaciones-menu: apariencia.sh lo instala en ~/.local/bin" "1" \
    "$(grep -c 'install -Dm755 "$source_dir/bin/combinaciones-menu.sh" "$bin_dir/combinaciones-menu"' "$APARIENCIA")"
caso "combinaciones-menu: Super + F1 lo abre desde keybindings.lua" "1" \
    "$(grep -c 'F1", hl.dsp.exec_cmd("uwsm app -- ~/.local/bin/combinaciones-menu")' "$HOTKEYS")"
lista=$(bash "$BIN/combinaciones-menu.sh" --lista)
for esperado in \
    '[Capturas] Print — ' '[Capturas] Super + Print — ' '[Capturas] Super + Shift + Print — ' '[Capturas] Ctrl + Print — ' \
    '[Grabación] Super + Ctrl + R — Grabar la pantalla activa' '[Grabación] Super + Shift + R — Grabar un área'; do
    caso "combinaciones-menu: lista «${esperado% — *}»" "1" "$(grep -cF -- "$esperado" <<< "$lista")"
done
# Cada hl.bind de keybindings.lua (salvo el bucle de espacios de trabajo) debe estar en la lista.
# shellcheck disable=SC2016  # el patrón de sed lleva \$ literal
combos_lua=$(sed -n '/^cat > "\$modules_dir\/keybindings.lua"/,/^LUA$/p' "$HOTKEYS" | awk '
    /^hl\.bind\(/ {
        s = $0; sub(/^hl\.bind\(/, "", s); principal = 0
        if (sub(/^mainMod \.\. "/, "", s)) principal = 1; else sub(/^"/, "", s)
        sub(/".*/, "", s); if (s ~ /\+ $/) next
        print (principal ? "SUPER" : "") s }')
combos_menu=$(sed -E 's/^\[[^]]*\] (.*) — .*$/\1/' <<< "$lista" | awk -F/ '{
    pref = $1; sub(/[^ ]+$/, "", pref)
    for (i = 1; i <= NF; i++) print (i == 1 ? $i : pref $i) }' | tr '[:upper:]' '[:lower:]' | sed 's/^super + clic izquierdo$/super + mouse:272/; s/^super + clic derecho$/super + mouse:273/')
faltan=""
while IFS= read -r c; do
    [[ -n "$c" ]] || continue
    # Lua escribe "SUPER + SHIFT + Print"; la lista "Super + Shift + Print": se comparan sin distinguir mayúsculas.
    grep -qixF -- "$c" <<< "$combos_menu" || faltan+="$c; "
done <<< "$combos_lua"
caso "combinaciones-menu: toda combinación de keybindings.lua aparece en la lista" "" "$faltan"
caso "combinaciones-menu: keybindings.lua tiene combinaciones que comparar" "1" "$([[ $(wc -l <<< "$combos_lua") -ge 20 ]] && echo 1 || echo 0)"
# Cancelar con Esc en rofi no es un error.
rofi() { return 1; }
export -f rofi
caso "combinaciones-menu: Esc en rofi sale con 0" "0" "$(bash "$BIN/combinaciones-menu.sh" > /dev/null 2>&1; echo $?)"

echo "TOTAL $TOTAL casos, $FALLOS fallos"
((FALLOS == 0))
