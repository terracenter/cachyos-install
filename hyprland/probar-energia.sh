#!/usr/bin/env bash
# Prueba de idle-settings (--render) y screensaver. Uso, desde la raiz del repositorio:
#   bash hyprland/probar-energia.sh
# Corre los scripts reales como subprocesos. idle-settings escribe en un HYPR_DIR temporal y lee un
# backlight falso; screensaver corre con alacritty, cmatrix, hyprlock, hyprctl, pidof y pgrep falsos
# en el PATH (jq es el real: la prueba lo necesita).
# Imprime PASS o FAIL por caso y, al final, TOTAL con la cuenta.
set -u
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IDLE="$AQUI/configs/idle-settings.sh"
SAVER="$AQUI/configs/screensaver.sh"
DIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$DIR"' EXIT
BIN="$DIR/bin"
mkdir -p "$BIN"
JQ_REAL="$(command -v jq)" || { echo "Falta jq: instalalo para correr esta prueba."; exit 2; }
export JQ_REAL

# ── Ejecutables falsos para screensaver ──────────────────────────────────────
for cmd in cmatrix hyprlock; do
    cat > "$BIN/$cmd" << 'EOF'
#!/usr/bin/env bash
echo "$(basename "$0")${*:+ $*}" >> "$PRUEBA_DIR/log"
EOF
done
# alacritty: anota el pid; con alacritty_dura, desde la segunda ventana queda viva (sleep) hasta que la maten.
cat > "$BIN/alacritty" << 'EOF'
#!/usr/bin/env bash
# alacritty_lento: la ventana tarda en aparecer, como en Hyprland real.
[[ -e "$PRUEBA_DIR/alacritty_lento" ]] && sleep 0.3
echo "alacritty${*:+ $*}" >> "$PRUEBA_DIR/log"
echo "$$" >> "$PRUEBA_DIR/pids"
if [[ -e "$PRUEBA_DIR/alacritty_dura" ]] && (($(grep -c '^alacritty' "$PRUEBA_DIR/log") >= 2)); then
    exec sleep 30
fi
EOF
# hyprctl: monitors lee monitores.json; clients devuelve una ventana del protector por cada alacritty
# lanzado (o ninguna con sin_ventanas); dispatch se anota; hyprctl_falla lo hace fallar.
cat > "$BIN/hyprctl" << 'EOF'
#!/usr/bin/env bash
[[ -e "$PRUEBA_DIR/hyprctl_falla" ]] && exit 1
case "$1" in
    monitors) cat "$PRUEBA_DIR/monitores.json" ;;
    clients)
        n=$(grep -c '^alacritty' "$PRUEBA_DIR/log" || true)
        [[ -e "$PRUEBA_DIR/sin_ventanas" ]] && n=0
        printf '['
        for ((i = 0; i < n; i++)); do ((i > 0)) && printf ','; printf '{"class":"org.cachyos.screensaver"}'; done
        printf ']\n'
        ;;
    dispatch) echo "hyprctl $*" >> "$PRUEBA_DIR/log"; echo ok ;;
esac
EOF
# jq: el real, salvo con jq_falla.
cat > "$BIN/jq" << 'EOF'
#!/usr/bin/env bash
[[ -e "$PRUEBA_DIR/jq_falla" ]] && exit 127
exec "$JQ_REAL" "$@"
EOF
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
# timeouts: listeners normales. fijos: "segundos|on-timeout|on-resume" de los que llevan ignore_inhibit.
bloques() { awk -v quiero="$1" '
    /^listener \{/ { t = ""; a = ""; r = ""; f = 0; next }
    /^ +timeout = / { sub(/^ +timeout = /, ""); t = $0; next }
    /^ +ignore_inhibit = true/ { f = 1; next }
    /^ +on-timeout = / { sub(/^ +on-timeout = /, ""); a = $0; next }
    /^ +on-resume = / { sub(/^ +on-resume = /, ""); r = $0; next }
    /^\}/ && t != "" { if (f == quiero) print (f ? t "|" a "|" r : "timeout=" t); t = "" }
' "$CONF"; }
timeouts() { bloques 0 | tr '\n' ' '; }
fijos() { bloques 1; }
tiene() { grep -qF -- "$1" "$CONF" && echo si || echo no; }

# Valores por defecto (sin estado guardado): brillo 2, protector 4, bloqueo 10, DPMS 15 min.
rm -rf "$IDLE_HYPR_DIR" "$IDLE_BACKLIGHT_DIR"
mkdir -p "$IDLE_BACKLIGHT_DIR/amdgpu_bl1"
caso "defecto: render termina bien" 0 "$(render)"
caso "defecto: orden brillo 2, protector 4, bloqueo 10, DPMS 15 min" "timeout=120 timeout=240 timeout=600 timeout=900 " "$(timeouts)"
caso "defecto: el protector no bloquea al cerrar" no "$(tiene '--bloquear')"
caso "defecto: la marca de archivo propio esta" si "$(tiene 'Generado por idle-settings')"
caso "defecto: guarda el estado" 10 "$(cat "$IDLE_HYPR_DIR/idle/lock_min")"

# Bloqueo Nunca: el protector cierra sin contrasena y no hay listeners de bloqueo ni DPMS.
escenario_idle 2 4 0 Ninguna 30 si
caso "bloqueo Nunca: render termina bien" 0 "$(render)"
caso "bloqueo Nunca: solo brillo y protector" "timeout=120 timeout=240 " "$(timeouts)"
caso "bloqueo Nunca: protector sin --bloquear" no "$(tiene '--bloquear')"
caso "bloqueo Nunca: sin loginctl lock-session" no "$(tiene 'loginctl lock-session')"

# Bloqueo a 60 min: el protector a los 4 min no pide contrasena; la pide el listener de bloqueo a los 60.
escenario_idle 2 4 60 Ninguna 30 si
caso "bloqueo 60: render termina bien" 0 "$(render)"
caso "bloqueo 60: protector sin --bloquear" no "$(tiene '--bloquear')"
caso "bloqueo 60: el protector se lanza con ruta completa (hypridle no tiene ~/.local/bin en PATH)" si "$(tiene "on-timeout = $HOME/.local/bin/screensaver")"
caso "bloqueo 60: bloquea con loginctl" si "$(tiene 'on-timeout = loginctl lock-session')"
caso "bloqueo 60: orden brillo, protector, bloqueo y DPMS" "timeout=120 timeout=240 timeout=3600 timeout=3900 " "$(timeouts)"

# Issue #65: la ventana del protector reinicia los listeners normales; los de ignore_inhibit no.
dpms_off="hyprctl dispatch 'hl.dsp.dpms({action = \"off\"})'"
dpms_on="hyprctl dispatch 'hl.dsp.dpms({action = \"on\"})'"
si_protector='pgrep -x cmatrix > /dev/null &&'
escenario_idle 2 2 10 Suspender 30 si
caso "fijos: cierre por actividad, bloqueo, DPMS y suspension a su hora" "120|true|pkill -x cmatrix
600|$si_protector loginctl lock-session|
900|$si_protector $dpms_off|$dpms_on
1800|$si_protector systemctl suspend|" "$(fijos)"
caso "fijos: el cierre del protector solo esta en el listener con ignore_inhibit" 1 "$(grep -c 'pkill -x cmatrix' "$CONF")"
escenario_idle 2 4 0 Ninguna 30 si
caso "fijos con bloqueo Nunca: solo el cierre por actividad" "240|true|pkill -x cmatrix" "$(fijos)"
escenario_idle 2 0 10 Suspender 30 si
caso "fijos sin protector: ninguno" "" "$(fijos)"
# Los comandos condicionados no actuan sin cmatrix (video o reunion) y si actuan con el.
cond() { PATH="$1:$PATH" sh -c "$si_protector echo actua"; }
mkdir -p "$DIR/con" "$DIR/sin"
printf '#!/bin/sh\nexit 0\n' > "$DIR/con/pgrep"
printf '#!/bin/sh\nexit 1\n' > "$DIR/sin/pgrep"
chmod +x "$DIR/con/pgrep" "$DIR/sin/pgrep"
caso "fijos: con protector abierto actuan" actua "$(cond "$DIR/con")"
caso "fijos: sin protector no actuan" "" "$(cond "$DIR/sin")"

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

# ── idle-settings: reinicio de hypridle y menu ───────────────────────────────
# pkill, uwsm, rofi, notify-send y swapon falsos: la prueba nunca toca el hypridle real.
for cmd in pkill uwsm notify-send; do
    cat > "$BIN/$cmd" << 'EOF'
#!/usr/bin/env bash
echo "$(basename "$0")${*:+ $*}" >> "$PRUEBA_DIR/log_idle"
EOF
done
printf '#!/usr/bin/env bash\nexit 0\n' > "$BIN/swapon"
# rofi: anota titulo y opciones ofrecidas; responde la siguiente linea de "respuestas".
cat > "$BIN/rofi" << 'EOF'
#!/usr/bin/env bash
titulo=''
while (($#)); do [[ $1 == -p ]] && titulo=$2; shift; done
echo "${titulo%% \[*}|$(tr '\n' ',')" >> "$PRUEBA_DIR/ofrecido"
head -n 1 "$PRUEBA_DIR/respuestas"
sed -i 1d "$PRUEBA_DIR/respuestas"
EOF
chmod +x "$BIN"/*

# uwsm se lanza en segundo plano: espera hasta 2 s a que quede anotado.
relanzado() {
    local i
    for ((i = 0; i < 20; i++)); do
        [[ $'\n'$(cat "$DIR/log_idle")$'\n' == *$'\nuwsm app -- hypridle\n'* ]] && { echo si; return; }
        sleep 0.1
    done
    echo no
}
# render_sesion wayland hypridle_activo
render_sesion() {
    escenario_idle 2 4 10 Ninguna 30 si
    : > "$DIR/log_idle"
    rm -f "$DIR/hypridle_activo"
    [[ $2 == si ]] && touch "$DIR/hypridle_activo"
    WAYLAND_DISPLAY="$1" bash "$IDLE" --render > "$DIR/salida" 2>&1
}
render_sesion wayland-1 si
caso "render con hypridle activo: lo reinicia" si "$(relanzado)"
render_sesion wayland-1 no
caso "render sin hypridle activo: no lo lanza" no "$(relanzado)"
render_sesion '' si
caso "render sin sesion grafica: no mata hypridle" "" "$(cat "$DIR/log_idle")"
caso "render sin sesion grafica: avisa que falta reiniciar" si "$([[ $(cat "$DIR/salida") == *'cierra sesion'* ]] && echo si || echo no)"

# menu respuestas... — corre el menu con esas elecciones.
menu() {
    : > "$DIR/ofrecido"
    : > "$DIR/log_idle"
    printf '%s\n' "$@" > "$DIR/respuestas"
    bash "$IDLE" > "$DIR/salida" 2>&1
}
ofrecido() { sed -n "s/^$1|//p" "$DIR/ofrecido"; }

# El caso real: brillo guardado en 3 y el usuario pide protector a los 2 min.
escenario_idle 3 4 5 Ninguna 0 si
menu '5 minutos' '2 minutos' '1 minuto' 'Ninguna'
caso "menu: protector solo ofrece tiempos antes del bloqueo" "1 minuto,2 minutos,3 minutos,4 minutos,Nunca," "$(ofrecido 'Protector de pantalla')"
caso "menu: brillo solo ofrece tiempos antes del protector" "1 minuto,Nunca," "$(ofrecido 'Bajar el brillo')"
caso "menu: guarda el protector elegido" 2 "$(cat "$IDLE_HYPR_DIR/idle/saver_min")"
caso "menu: escribe los tiempos elegidos" "timeout=60 timeout=120 timeout=300 timeout=600 " "$(timeouts)"

# Sin protector, el limite del brillo es el bloqueo.
escenario_idle 3 4 5 Ninguna 0 si
menu '5 minutos' 'Nunca' '4 minutos' 'Ninguna'
caso "menu sin protector: brillo antes del bloqueo" "1 minuto,2 minutos,3 minutos,4 minutos,Nunca," "$(ofrecido 'Bajar el brillo')"

# Bloqueo Nunca: sin limite. Suspender: el tiempo debe superar al bloqueo.
escenario_idle 3 4 5 Ninguna 0 si
menu 'Nunca' '120 minutos' '60 minutos' 'Suspender' '120 minutos'
caso "menu bloqueo Nunca: protector sin limite" 120 "$(cat "$IDLE_HYPR_DIR/idle/saver_min")"
escenario_idle 3 4 5 Ninguna 0 si
menu '60 minutos' '4 minutos' '1 minuto' 'Suspender' '120 minutos'
caso "menu suspender: solo tiempos mayores que el bloqueo" "120 minutos,Nunca," "$(ofrecido 'Suspender')"

# ── screensaver ──────────────────────────────────────────────────────────────
# DESACOPLADO=1 salta el setsid para correr en el mismo proceso y poder medir.
saver() { # args... — devuelve el codigo; el log queda en $DIR/log
    SCREENSAVER_DESACOPLADO=1 bash "$SAVER" "$@" > "$DIR/salida" 2>&1
    echo $?
}
# monitores_json nombre[:f]... — escribe monitores.json con esos monitores (el marcado con :f es el enfocado).
monitores_json() {
    local m partes=() foco
    for m in "$@"; do
        foco=false
        [[ $m == *:f ]] && foco=true
        partes+=("{\"name\":\"${m%:f}\",\"focused\":$foco}")
    done
    (IFS=,; printf '[%s]\n' "${partes[*]}") > "$DIR/monitores.json"
}
# Cada escenario parte con un solo monitor: el comportamiento de una ventana no cambia.
escenario_saver() {
    rm -f "$DIR"/*_activo "$DIR/pids" "$DIR/alacritty_dura" "$DIR/alacritty_lento" "$DIR/sin_ventanas" "$DIR/hyprctl_falla" "$DIR/jq_falla"
    : > "$DIR/log"
    monitores_json eDP-1:f
}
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

# ── screensaver: varios monitores ────────────────────────────────────────────
ALAC='alacritty --class org.cachyos.screensaver,org.cachyos.screensaver -o window.startup_mode="Fullscreen" -o window.decorations="None" -o window.opacity=1 -e cmatrix -s -b'
foco() { printf 'hyprctl dispatch hl.dsp.focus({ monitor = "%s" })' "$1"; }

# Dos monitores, foco en eDP-1: se enfoca cada uno, se abre una terminal en cada uno y se devuelve el foco.
# Con la ventana lenta: si no se espera a que aparezca, el segundo foco llega antes que la primera ventana.
escenario_saver
monitores_json eDP-1:f HDMI-A-1
touch "$DIR/alacritty_lento"
caso "2 monitores: termina bien" 0 "$(saver --bloquear)"
caso "2 monitores: foco, terminal por monitor, foco devuelto y luego hyprlock" \
    "$(foco eDP-1)|$ALAC|$(foco HDMI-A-1)|$ALAC|$(foco eDP-1)|hyprlock|" "$(log_lineas)"

# El foco que se restaura es el original, no el primero de la lista.
escenario_saver
monitores_json eDP-1 HDMI-A-1:f
saver --bloquear > /dev/null
caso "2 monitores, foco original en el segundo: se restaura ese" "$(foco HDMI-A-1)" "$(grep '^hyprctl' "$DIR/log" | tail -n 1)"

escenario_saver
monitores_json eDP-1:f HDMI-A-1 DP-3
saver --bloquear > /dev/null
caso "3 monitores: una terminal en cada uno" 3 "$(grep -c '^alacritty' "$DIR/log")"

# Sin --bloquear: terminales en todos los monitores y sin hyprlock.
escenario_saver
monitores_json eDP-1:f HDMI-A-1
saver > /dev/null
caso "2 monitores sin --bloquear: 2 terminales" 2 "$(grep -c '^alacritty' "$DIR/log")"
caso "2 monitores sin --bloquear: no abre hyprlock" 0 "$(grep -c '^hyprlock' "$DIR/log")"

# Al cerrarse una ventana se cierran las demas y recien entonces se bloquea.
escenario_saver
monitores_json eDP-1:f HDMI-A-1
touch "$DIR/alacritty_dura"
inicio=$SECONDS
caso "cierra una: termina bien" 0 "$(saver --bloquear)"
caso "cierra una: no espera a la otra (menos de 10 s)" 1 "$(( (SECONDS - inicio) < 10 ? 1 : 0 ))"
vivos=0
while read -r pid; do kill -0 "$pid" 2> /dev/null && vivos=$((vivos + 1)); done < "$DIR/pids"
caso "cierra una: no queda ninguna terminal viva" 0 "$vivos"
caso "cierra una: bloquea al final" "hyprlock" "$(tail -n 1 "$DIR/log")"
while read -r pid; do kill "$pid" 2> /dev/null; done < "$DIR/pids"

# Un solo monitor: una ventana y sin tocar el foco.
escenario_saver
saver --bloquear > /dev/null
caso "1 monitor: una terminal" 1 "$(grep -c '^alacritty' "$DIR/log")"
caso "1 monitor: no cambia el foco" 0 "$(grep -c '^hyprctl' "$DIR/log")"

# Sin lista de monitores (hyprctl o jq fallan): una ventana y, con --bloquear, bloquea igual.
escenario_saver
monitores_json eDP-1:f HDMI-A-1
touch "$DIR/hyprctl_falla"
caso "hyprctl falla: termina bien" 0 "$(saver --bloquear)"
caso "hyprctl falla: una terminal y hyprlock" "$ALAC|hyprlock|" "$(log_lineas)"
escenario_saver
monitores_json eDP-1:f HDMI-A-1
touch "$DIR/jq_falla"
caso "jq falla: termina bien" 0 "$(saver --bloquear)"
caso "jq falla: una terminal y hyprlock" "$ALAC|hyprlock|" "$(log_lineas)"

# La ventana nunca aparece en hyprctl clients: tras la espera maxima sigue con el monitor siguiente.
escenario_saver
monitores_json eDP-1:f HDMI-A-1
touch "$DIR/sin_ventanas"
caso "ventana sin registrar: termina bien" 0 "$(SCREENSAVER_ESPERA=2 saver --bloquear)"
caso "ventana sin registrar: abre las 2 y bloquea" "2 1" "$(grep -c '^alacritty' "$DIR/log") $(grep -c '^hyprlock' "$DIR/log")"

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
