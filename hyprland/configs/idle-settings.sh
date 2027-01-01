#!/usr/bin/env bash
# Menu Rofi "Pantalla y energia" para Hyprland.
# Escribe ~/.config/hypr/hypridle.conf y reinicia hypridle. Orden de lo que pasa al estar inactivo:
# baja el brillo -> protector de pantalla (screensaver, cmatrix) -> bloqueo -> pantalla apagada -> suspender.
# El protector no pide la contrasena: se pide solo al cumplirse el tiempo de bloqueo elegido.
# Sin argumentos abre el menu; con --render solo escribe la configuracion
# (lo usa el instalador, que corre sin sesion grafica).
set -Eeuo pipefail

hypr_dir="${IDLE_HYPR_DIR:-$HOME/.config/hypr}"
state_dir="$hypr_dir/idle"
conf="$hypr_dir/hypridle.conf"
power_state="${IDLE_POWER_STATE:-/sys/power/state}"
backlight_dir="${IDLE_BACKLIGHT_DIR:-/sys/class/backlight}"
mark='# Generado por idle-settings. Para cambiarlo usa el menu Pantalla y energia.'

dim_min=2
saver_min=4
lock_min=10
action=Ninguna
action_min=30

read_value() {
    local file=$1 default=$2 value
    if [[ -r $file ]]; then value=$(<"$file"); else value=$default; fi
    printf '%s' "$value"
}

load_state() {
    dim_min=$(read_value "$state_dir/dim_min" 2)
    [[ $dim_min =~ ^[0-9]+$ ]] || dim_min=2
    saver_min=$(read_value "$state_dir/saver_min" 4)
    [[ $saver_min =~ ^[0-9]+$ ]] || saver_min=4
    lock_min=$(read_value "$state_dir/lock_min" 10)
    [[ $lock_min =~ ^[0-9]+$ ]] || lock_min=10
    action=$(read_value "$state_dir/action" Ninguna)
    [[ $action == Suspender || $action == Hibernar ]] || action=Ninguna
    action_min=$(read_value "$state_dir/action_min" 30)
    [[ $action_min =~ ^[0-9]+$ ]] || action_min=30
}

save_state() {
    mkdir -p "$state_dir"
    printf '%s\n' "$dim_min" > "$state_dir/dim_min"
    printf '%s\n' "$saver_min" > "$state_dir/saver_min"
    printf '%s\n' "$lock_min" > "$state_dir/lock_min"
    printf '%s\n' "$action" > "$state_dir/action"
    printf '%s\n' "$action_min" > "$state_dir/action_min"
}

conf_is_ours() {
    [[ ! -e $conf ]] || grep -qxF "$mark" "$conf"
}

# Listener que Hyprland no reinicia al abrirse una ventana: segundos, on-timeout y on-resume opcional.
listener_fijo() {
    printf '\nlistener {\n    timeout = %s\n    ignore_inhibit = true\n    on-timeout = %s\n' "$1" "$2"
    if [[ -n ${3:-} ]]; then printf '    on-resume = %s\n' "$3"; fi
    printf '}\n'
}

render_conf() {
    local lock_sec=$(( lock_min * 60 )) action_sec=0 dpms_sec=0 action_cmd=''
    local dim_sec=0 saver_sec=0 limit=0
    case "$action" in
        Suspender) action_cmd='systemctl suspend' ;;
        Hibernar) action_cmd='systemctl hibernate' ;;
    esac
    if [[ -n $action_cmd && $action_min -gt 0 ]]; then
        action_sec=$(( action_min * 60 ))
    fi
    if [[ $lock_sec -gt 0 ]]; then
        dpms_sec=$(( lock_sec + 300 ))
        if [[ $action_sec -gt 0 && $dpms_sec -ge $action_sec ]]; then
            dpms_sec=0
        fi
    fi

    # El protector y el brillo reducido van antes que el bloqueo y que la acción de energía, en orden
    # creciente. Un tiempo que no cumple ese orden se omite (el menú avisa al elegirlo).
    for limit_candidate in $lock_sec $action_sec; do
        if [[ $limit_candidate -gt 0 && ( $limit -eq 0 || $limit_candidate -lt $limit ) ]]; then
            limit=$limit_candidate
        fi
    done
    if [[ $saver_min -gt 0 ]]; then
        saver_sec=$(( saver_min * 60 ))
        if [[ $limit -gt 0 && $saver_sec -ge $limit ]]; then saver_sec=0; fi
    fi
    if [[ $dim_min -gt 0 && -n $(ls -A "$backlight_dir" 2>/dev/null) ]]; then
        dim_sec=$(( dim_min * 60 ))
        if [[ $saver_sec -gt 0 ]]; then
            if [[ $dim_sec -ge $saver_sec ]]; then dim_sec=0; fi
        elif [[ $limit -gt 0 && $dim_sec -ge $limit ]]; then
            dim_sec=0
        fi
    fi
    mkdir -p "$hypr_dir"
    {
        printf '%s\n\n' "$mark"
        printf 'general {\n'
        printf '    lock_cmd = pidof hyprlock || hyprlock\n'
        if [[ $lock_sec -gt 0 ]]; then
            printf '    before_sleep_cmd = loginctl lock-session\n'
        fi
        cat <<'EOF_GENERAL'
    after_sleep_cmd = hyprctl dispatch 'hl.dsp.dpms({action = "on"})'
}
EOF_GENERAL
        if [[ $dim_sec -gt 0 ]]; then
            printf '\nlistener {\n    timeout = %s\n    on-timeout = brightnessctl -s set 10%%\n    on-resume = brightnessctl -r\n}\n' "$dim_sec"
        fi
        # Ruta completa: el PATH de hypridle no incluye ~/.local/bin.
        if [[ $saver_sec -gt 0 ]]; then
            printf '\nlistener {\n    timeout = %s\n    on-timeout = %s\n}\n' "$saver_sec" "$HOME/.local/bin/screensaver"
        fi
        if [[ $lock_sec -gt 0 ]]; then
            printf '\nlistener {\n    timeout = %s\n    on-timeout = loginctl lock-session\n}\n' "$lock_sec"
        fi
        if [[ $dpms_sec -gt 0 ]]; then
            printf '\nlistener {\n    timeout = %s\n' "$dpms_sec"
            cat <<'EOF_DPMS'
    on-timeout = hyprctl dispatch 'hl.dsp.dpms({action = "off"})'
    on-resume = hyprctl dispatch 'hl.dsp.dpms({action = "on"})'
}
EOF_DPMS
        fi
        if [[ $action_sec -gt 0 ]]; then
            printf '\nlistener {\n    timeout = %s\n    on-timeout = %s\n}\n' "$action_sec" "$action_cmd"
        fi
        # Al abrirse la ventana del protector, Hyprland reinicia los contadores de arriba (como si
        # hubiera actividad). Estos no se reinician y solo actuan si el protector esta abierto: sin
        # protector (video o reunion que inhiben la inactividad) no hacen nada.
        if [[ $saver_sec -gt 0 ]]; then
            listener_fijo "$saver_sec" true 'pkill -x cmatrix'
            local con_protector='pgrep -x cmatrix > /dev/null &&'
            if [[ $lock_sec -gt 0 ]]; then
                listener_fijo "$lock_sec" "$con_protector loginctl lock-session"
            fi
            if [[ $dpms_sec -gt 0 ]]; then
                listener_fijo "$dpms_sec" "$con_protector hyprctl dispatch 'hl.dsp.dpms({action = \"off\"})'" \
                    "hyprctl dispatch 'hl.dsp.dpms({action = \"on\"})'"
            fi
            if [[ $action_sec -gt 0 ]]; then
                listener_fijo "$action_sec" "$con_protector $action_cmd"
            fi
        fi
    } > "$conf.new"
    mv -f "$conf.new" "$conf"
}

hibernate_supported() {
    grep -qw disk "$power_state" 2>/dev/null || return 1
    [[ -n "$(swapon --noheadings --show=NAME 2>/dev/null)" ]]
}

to_minutes() {
    case "$1" in
        '1 minuto') echo 1 ;;
        '2 minutos') echo 2 ;;
        '3 minutos') echo 3 ;;
        '4 minutos') echo 4 ;;
        '5 minutos') echo 5 ;;
        '10 minutos') echo 10 ;;
        '15 minutos') echo 15 ;;
        '20 minutos') echo 20 ;;
        '30 minutos') echo 30 ;;
        '60 minutos') echo 60 ;;
        '120 minutos') echo 120 ;;
        Nunca) echo 0 ;;
        *) echo -1 ;;
    esac
}

# pick_time titulo [menor_que] [mayor_que] — ofrece solo los tiempos validos (0 = sin limite).
# 'Nunca' se ofrece siempre.
pick_time() {
    local label value max=${2:-0} min=${3:-0}
    for label in '1 minuto' '2 minutos' '3 minutos' '4 minutos' '5 minutos' '10 minutos' '15 minutos' '20 minutos' '30 minutos' '60 minutos' '120 minutos' 'Nunca'; do
        value=$(to_minutes "$label")
        if ((value > 0)); then
            ((max == 0 || value < max)) || continue
            ((value > min)) || continue
        fi
        printf '%s\n' "$label"
    done | rofi -dmenu -i -p "$1" -theme-str 'window {width: 300px;} listview {lines: 12;}'
}

pick_action() {
    if hibernate_supported; then
        printf '%s\n' 'Suspender' 'Hibernar' 'Ninguna'
    else
        printf '%s\n' 'Suspender' 'Ninguna'
    fi | rofi -dmenu -i -p "$1" -theme-str 'window {width: 300px;} listview {lines: 3;}'
}

restart_hypridle() {
    pkill -x hypridle 2>/dev/null || true
    nohup uwsm app -- hypridle >/dev/null 2>&1 &
}

if [[ ${1:-} == --render ]]; then
    if ! conf_is_ours; then
        printf 'hypridle.conf propio conservado: %s\n' "$conf"
        exit 0
    fi
    load_state
    save_state
    render_conf
    printf 'hypridle.conf escrito: %s\n' "$conf"
    # hypridle solo lee su configuracion al arrancar.
    if pgrep -x hypridle >/dev/null 2>&1; then
        if [[ -n ${WAYLAND_DISPLAY:-} ]]; then
            restart_hypridle
            printf 'hypridle reiniciado\n'
        else
            printf 'hypridle sigue con la configuracion anterior: cierra sesion y vuelve a entrar\n'
        fi
    fi
    exit 0
fi

if ! conf_is_ours; then
    notify-send -u critical 'Pantalla y energia' \
        "Existe un hypridle.conf propio en $conf. Renombralo para usar este menu."
    exit 1
fi

load_state

lock_choice=$(pick_time "Bloquear pantalla [actual: ${lock_min} min]") || exit 0
new_lock=$(to_minutes "$lock_choice")
[[ $new_lock -ge 0 ]] || exit 1

saver_choice=$(pick_time "Protector de pantalla [actual: ${saver_min} min]" "$new_lock") || exit 0
new_saver=$(to_minutes "$saver_choice")
[[ $new_saver -ge 0 ]] || exit 1
if [[ $new_lock -gt 0 && $new_saver -ge $new_lock ]]; then
    notify-send -u critical 'Pantalla y energia' \
        "El protector de pantalla debe activarse antes del bloqueo (${new_lock} min)."
    exit 1
fi

dim_limit=$new_saver
[[ $dim_limit -gt 0 ]] || dim_limit=$new_lock
dim_choice=$(pick_time "Bajar el brillo [actual: ${dim_min} min]" "$dim_limit") || exit 0
new_dim=$(to_minutes "$dim_choice")
[[ $new_dim -ge 0 ]] || exit 1
if [[ $new_dim -gt 0 ]]; then
    if [[ $dim_limit -gt 0 && $new_dim -ge $dim_limit ]]; then
        notify-send -u critical 'Pantalla y energia' \
            "El brillo debe bajar antes del protector de pantalla o del bloqueo (${dim_limit} min)."
        exit 1
    fi
fi

action_choice=$(pick_action "Accion de energia [actual: ${action}]") || exit 0
new_action=Ninguna
new_action_min=0
case "$action_choice" in
    Suspender|Hibernar) new_action=$action_choice ;;
    Ninguna) ;;
    *) exit 1 ;;
esac

if [[ $new_action != Ninguna ]]; then
    time_choice=$(pick_time "${new_action} [actual: ${action_min} min]" 0 "$new_lock") || exit 0
    new_action_min=$(to_minutes "$time_choice")
    [[ $new_action_min -ge 0 ]] || exit 1
    if [[ $new_lock -gt 0 && $new_action_min -gt 0 && $new_action_min -le $new_lock ]]; then
        notify-send -u critical 'Pantalla y energia' \
            "El tiempo de ${new_action,,} debe ser mayor que el de bloqueo."
        exit 1
    fi
    if [[ $new_action_min -eq 0 ]]; then
        new_action=Ninguna
    fi
fi

dim_min=$new_dim
saver_min=$new_saver
lock_min=$new_lock
action=$new_action
action_min=$new_action_min
save_state
render_conf
restart_hypridle

if [[ $lock_min -gt 0 ]]; then
    summary="Bloqueo a los ${lock_min} min."
else
    summary='Bloqueo automatico desactivado.'
fi
if [[ $action != Ninguna ]]; then
    summary="$summary ${action} a los ${action_min} min."
fi
if [[ $saver_min -gt 0 ]]; then
    summary="$summary Protector a los ${saver_min} min."
fi
if [[ $dim_min -gt 0 ]]; then
    summary="$summary Brillo reducido a los ${dim_min} min."
fi
notify-send 'Pantalla y energia' "$summary"
