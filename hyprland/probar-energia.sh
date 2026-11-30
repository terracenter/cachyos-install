#!/usr/bin/env bash
# Prueba de idle-settings (--render) y screensaver. Uso, desde la raiz del repositorio:
#   bash hyprland/probar-energia.sh
# Corre los scripts reales como subprocesos. idle-settings escribe en un HYPR_DIR temporal y lee un
# backlight falso; screensaver corre con alacritty, cmatrix, hyprlock, pidof y pgrep falsos en el PATH.
# Imprime PASS o FAIL por caso y, al final, TOTAL con la cuenta.
set -u
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IDLE="$AQUI/configs/idle-settings.sh"
SAVER="$AQUI/configs/screensaver.sh"
DIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$DIR"' EXIT
BIN="$DIR/bin"
mkdir -p "$BIN"

# ── Ejecutables falsos para screensaver ──────────────────────────────────────
for cmd in alacritty cmatrix hyprlock; do
    cat > "$BIN/$cmd" << 'EOF'
#!/usr/bin/env bash
echo "$(basename "$0")${*:+ $*}" >> "$PRUEBA_DIR/log"
EOF
done
# pidof y pgrep responden segun los archivos que cree el escenario (hyprlock_activo, cmatrix_activo).
cat > "$BIN/pidof" << 'EOF'
#!/usr/bin/env bash
[[ -e "$PRUEBA_DIR/${1}_activo" ]]
EOF
cat > "$BIN/pgrep" << 'EOF'
#!/usr/bin/env bash
[[ -e "$PRUEBA_DIR/${2}_activo" ]]
EOF
chmod +x "$BIN"/*

export PRUEBA_DIR="$DIR"
export PATH="$BIN:$PATH"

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

# ── idle-settings --render ───────────────────────────────────────────────────
export IDLE_HYPR_DIR="$DIR/hypr"
export IDLE_BACKLIGHT_DIR="$DIR/backlight"
CONF="$IDLE_HYPR_DIR/hypridle.conf"

# escenario_idle dim saver lock accion accion_min con_brillo — deja el estado y el backlight listos y genera el conf.
escenario_idle() {
    rm -rf "$IDLE_HYPR_DIR" "$IDLE_BACKLIGHT_DIR"
    mkdir -p "$IDLE_HYPR_DIR/idle" "$IDLE_BACKLIGHT_DIR"
    printf '%s\n' "$1" > "$IDLE_HYPR_DIR/idle/dim_min"
    printf '%s\n' "$2" > "$IDLE_HYPR_DIR/idle/saver_min"
    printf '%s\n' "$3" > "$IDLE_HYPR_DIR/idle/lock_min"
    printf '%s\n' "$4" > "$IDLE_HYPR_DIR/idle/action"
    printf '%s\n' "$5" > "$IDLE_HYPR_DIR/idle/action_min"
    if [[ $6 == si ]]; then mkdir "$IDLE_BACKLIGHT_DIR/intel_backlight"; fi
    bash "$IDLE" --render > /dev/null 2>&1
}
render() { bash "$IDLE" --render > "$DIR/salida" 2>&1; echo $?; }
timeouts() { grep -E '^ +timeout' "$CONF" | tr -d ' ' | tr '\n' ' '; }
tiene() { grep -qF -- "$1" "$CONF" && echo si || echo no; }

# Valores por defecto (sin estado guardado): brillo 2, protector 4, bloqueo 10, DPMS 15 min.
rm -rf "$IDLE_HYPR_DIR" "$IDLE_BACKLIGHT_DIR"
mkdir -p "$IDLE_BACKLIGHT_DIR/amdgpu_bl1"
caso "defecto: render termina bien" 0 "$(render)"
caso "defecto: orden brillo 2, protector 4, bloqueo 10, DPMS 15 min" "timeout=120 timeout=240 timeout=600 timeout=900 " "$(timeouts)"
caso "defecto: el protector bloquea al cerrar" si "$(tiene 'on-timeout = screensaver --bloquear')"
caso "defecto: la marca de archivo propio esta" si "$(tiene 'Generado por idle-settings')"
caso "defecto: guarda el estado" 10 "$(cat "$IDLE_HYPR_DIR/idle/lock_min")"

# Bloqueo Nunca: el protector cierra sin contrasena y no hay listeners de bloqueo ni DPMS.
escenario_idle 2 4 0 Ninguna 30 si
caso "bloqueo Nunca: render termina bien" 0 "$(render)"
caso "bloqueo Nunca: solo brillo y protector" "timeout=120 timeout=240 " "$(timeouts)"
caso "bloqueo Nunca: protector sin --bloquear" no "$(tiene '--bloquear')"
caso "bloqueo Nunca: sin loginctl lock-session" no "$(tiene 'loginctl lock-session')"

# Sin backlight (escritorio): no hay listener de brillo.
escenario_idle 2 4 10 Ninguna 30 no
caso "sin backlight: render termina bien" 0 "$(render)"
caso "sin backlight: no hay brightnessctl" no "$(tiene 'brightnessctl')"
caso "sin backlight: protector, bloqueo y DPMS" "timeout=240 timeout=600 timeout=900 " "$(timeouts)"

# Protector igual o posterior al bloqueo: se omite (el menu avisa al elegirlo).
escenario_idle 2 10 10 Ninguna 30 si
caso "protector = bloqueo: render termina bien" 0 "$(render)"
caso "protector = bloqueo: se omite el protector" no "$(tiene 'screensaver')"
caso "protector = bloqueo: brillo, bloqueo y DPMS" "timeout=120 timeout=600 timeout=900 " "$(timeouts)"

# Brillo igual o posterior al protector: se omite el brillo.
escenario_idle 5 4 10 Ninguna 30 si
caso "brillo >= protector: se omite el brillo" no "$(tiene 'brightnessctl')"

# Protector Nunca (0): no hay listener de protector.
escenario_idle 2 0 10 Ninguna 30 si
caso "protector Nunca: no hay screensaver" no "$(tiene 'screensaver')"

# Accion de energia: suspender a los 30 min, tras el DPMS (15 min).
escenario_idle 2 4 10 Suspender 30 si
caso "suspender: listener a 1800 s" si "$(tiene 'on-timeout = systemctl suspend')"
caso "suspender: orden creciente" "timeout=120 timeout=240 timeout=600 timeout=900 timeout=1800 " "$(timeouts)"

# Accion que llega antes que el protector: el protector se omite (limite = accion).
escenario_idle 2 4 0 Suspender 3 si
caso "accion antes del protector: se omite el protector" no "$(tiene 'screensaver')"

# hypridle.conf propio: se conserva y no se toca.
escenario_idle 2 4 10 Ninguna 30 si
printf 'mi config propia\n' > "$CONF"
caso "conf propio: render termina bien" 0 "$(render)"
caso "conf propio: no se sobrescribe" "mi config propia" "$(cat "$CONF")"

# Idempotencia: dos renders seguidos dan el mismo archivo.
escenario_idle 2 4 10 Suspender 30 si
render > /dev/null
primero="$(cksum < "$CONF")"
render > /dev/null
caso "idempotente: dos renders, mismo hypridle.conf" "$primero" "$(cksum < "$CONF")"

# Estado corrupto: cae a los valores por defecto.
escenario_idle abc xyz -3 Basura 9x si
caso "estado corrupto: render termina bien" 0 "$(render)"
caso "estado corrupto: usa los defecto" "timeout=120 timeout=240 timeout=600 timeout=900 " "$(timeouts)"

# ── screensaver ──────────────────────────────────────────────────────────────
# DESACOPLADO=1 salta el setsid para correr en el mismo proceso y poder medir.
saver() { # args... — devuelve el codigo; el log queda en $DIR/log
    SCREENSAVER_DESACOPLADO=1 bash "$SAVER" "$@" > "$DIR/salida" 2>&1
    echo $?
}
escenario_saver() { rm -f "$DIR"/*_activo; : > "$DIR/log"; }
log_lineas() { tr '\n' '|' < "$DIR/log"; }

escenario_saver
caso "--bloquear: termina bien" 0 "$(saver --bloquear)"
caso "--bloquear: terminal con cmatrix y luego hyprlock" \
    "alacritty --class org.cachyos.screensaver,org.cachyos.screensaver -o window.startup_mode=\"Fullscreen\" -o window.decorations=\"None\" -o window.opacity=1 -e cmatrix -s -b|hyprlock|" \
    "$(log_lineas)"

escenario_saver
caso "sin --bloquear: termina bien" 0 "$(saver)"
caso "sin --bloquear: no abre hyprlock" 0 "$(grep -c '^hyprlock' "$DIR/log")"
caso "sin --bloquear: abre la terminal" 1 "$(grep -c '^alacritty' "$DIR/log")"

escenario_saver
touch "$DIR/hyprlock_activo"
caso "ya bloqueada: termina bien" 0 "$(saver --bloquear)"
caso "ya bloqueada: no hace nada" "" "$(log_lineas)"

escenario_saver
touch "$DIR/cmatrix_activo"
caso "ya con protector: termina bien" 0 "$(saver --bloquear)"
caso "ya con protector: no abre otro" "" "$(log_lineas)"

# Sin cmatrix: con --bloquear la pantalla se bloquea igual; sin la opcion no pasa nada.
mv "$BIN/cmatrix" "$DIR/cmatrix.guardado"
# PATH reducido a BIN y a los comandos base: command -v cmatrix debe fallar.
escenario_saver
caso "sin cmatrix --bloquear: termina bien" 0 "$(PATH="$BIN:/usr/bin:/bin" saver --bloquear)"
caso "sin cmatrix --bloquear: bloquea igual" "hyprlock|" "$(log_lineas)"
escenario_saver
caso "sin cmatrix sin opcion: termina bien" 0 "$(PATH="$BIN:/usr/bin:/bin" saver)"
caso "sin cmatrix sin opcion: no hace nada" "" "$(log_lineas)"
mv "$DIR/cmatrix.guardado" "$BIN/cmatrix"

# Desacople: sin la variable el script devuelve el control de inmediato y relanza el protector.
escenario_saver
inicio=$SECONDS
bash "$SAVER" --bloquear > /dev/null 2>&1
rc=$?
caso "desacoplado: devuelve el control" 0 "$rc"
caso "desacoplado: tarda menos de 3 s" 1 "$(( (SECONDS - inicio) < 3 ? 1 : 0 ))"
sleep 1
caso "desacoplado: el hijo abrio la terminal y luego hyprlock" "2" "$(grep -cE '^(alacritty|hyprlock)' "$DIR/log")"

echo
echo "TOTAL: $TOTAL casos, $FALLOS fallos"
[[ $FALLOS -eq 0 ]]
