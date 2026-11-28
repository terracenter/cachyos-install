#!/usr/bin/env bash
# Idioma de la sesión Hyprland: respeta el que dejó el instalador base (/etc/locale.conf).
#
#   1. Lee el idioma del sistema; no pregunta y no lo cambia.
#   2. Si el locale no está generado (locale -a), lo genera.
#   3. Se lo entrega a la sesión por dos vías: ~/.config/uwsm/env.d/50-idioma (uwsm lo carga al iniciar
#      sesión) y ~/.config/hypr/modules/idioma.lua (hl.env, para una sesión Hyprland sin uwsm).
#   4. Completa los paquetes de idioma de todo lo ya instalado (lib/idioma.sh).
#
# Un idioma C/POSIX (sin UTF-8) solo se repara a C.UTF-8: no se inventa ningún idioma.
# Variables de prueba: IDIOMA_LOCALE_CONF (locale.conf), IDIOMA_LOCALE_GEN (locale.gen), XDG_CONFIG_HOME.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=../basico/helpers.sh
source "$SCRIPT_DIR/../basico/helpers.sh"
# shellcheck source=../../../lib/paquetes.sh
source "$SCRIPT_DIR/../../../lib/paquetes.sh"

show_script_version "Idioma de la sesion Hyprland" "${BASH_SOURCE[0]}"

[[ $EUID -ne 0 ]] || die "Ejecuta este modulo como usuario normal."
require_command sudo

LOCALE_GEN="${IDIOMA_LOCALE_GEN:-/etc/locale.gen}"
ENV_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/uwsm/env.d/50-idioma"
HYPR_DIR="$HOME/.config/hypr"
LUA_FILE="$HYPR_DIR/modules/idioma.lua"

# locale -a escribe es_VE.utf8; se compara sin signos y en minúsculas.
locale_generado() {
    local quiero hay
    quiero=$(printf '%s' "$1" | tr -cd 'a-zA-Z0-9' | tr '[:upper:]' '[:lower:]')
    hay=" $(locale -a 2> /dev/null | tr -cd 'a-zA-Z0-9\n' | tr '[:upper:]' '[:lower:]' | tr '\n' ' ') "
    [[ "$hay" == *" $quiero "* ]]
}

# Activa la línea del locale en locale.gen (o la agrega) y corre locale-gen.
generar_locale() {
    local loc="$1" charset re
    charset="${loc#*.}"
    charset="${charset%%@*}"
    [[ "$loc" == *.* && -n "$charset" ]] || die "El locale '$loc' no indica codificacion (esperado, por ejemplo, xx_XX.UTF-8); no se puede generar."
    re="${loc//./\\.}"
    if grep -Eq "^[[:space:]]*#[[:space:]]*${re}[[:space:]]" "$LOCALE_GEN" 2> /dev/null; then
        sudo sed -i -E "s/^[[:space:]]*#[[:space:]]*(${re}[[:space:]])/\1/" "$LOCALE_GEN"
    elif ! grep -Eq "^[[:space:]]*${re}[[:space:]]" "$LOCALE_GEN" 2> /dev/null; then
        printf '%s %s\n' "$loc" "$charset" | sudo tee -a "$LOCALE_GEN" > /dev/null
    fi
    sudo locale-gen > /dev/null || die "locale-gen fallo; no se entrega a la sesion un locale que no existe."
}

step "Idioma de la sesion"

loc="$(idioma_locale)"
case "${loc%%.*}" in
    "" | C | POSIX)
        info "El sistema no tiene idioma definido (${loc:-vacio}); la sesion usara C.UTF-8."
        loc="C.UTF-8"
        ;;
esac

if locale_generado "$loc"; then
    info "Locale $loc ya generado."
else
    info "Generando el locale $loc."
    generar_locale "$loc"
    locale_generado "$loc" || die "El locale $loc no aparece en 'locale -a' tras generarlo."
    ok "Locale $loc generado"
fi

contenido="# Idioma de la sesion: lo escribe hyprland/install/configuracion/idioma.sh desde /etc/locale.conf.
export LANG=$loc"
if [[ -f "$ENV_FILE" && "$(< "$ENV_FILE")" == "$contenido" ]]; then
    info "$ENV_FILE ya esta al dia."
else
    mkdir -p "$(dirname "$ENV_FILE")"
    printf '%s\n' "$contenido" > "$ENV_FILE"
    ok "Idioma de la sesion: LANG=$loc en $ENV_FILE"
fi

# Segunda vía: hl.env en la configuración Lua de Hyprland. Cubre la sesión que SDDM arranque sin uwsm
# (el instalador no puede forzar la sesión: SDDM solo la fija con autologin).
lua="-- Idioma de la sesion: lo escribe hyprland/install/configuracion/idioma.sh desde /etc/locale.conf.
hl.env(\"LANG\", \"$loc\")"
if [[ -f "$LUA_FILE" && "$(< "$LUA_FILE")" == "$lua" ]]; then
    info "$LUA_FILE ya esta al dia."
else
    mkdir -p "$(dirname "$LUA_FILE")"
    printf '%s\n' "$lua" > "$LUA_FILE"
    ok "Idioma de la sesion: hl.env LANG=$loc en $LUA_FILE"
fi
# hotkeys.sh ya carga el modulo; esta linea cubre las instalaciones hechas antes de existir idioma.lua.
if [[ -f "$HYPR_DIR/hyprland.lua" ]]; then
    if ! grep -Fq 'modules/idioma' "$HYPR_DIR/hyprland.lua"; then
        printf 'pcall(require, "modules/idioma")\n' >> "$HYPR_DIR/hyprland.lua"
        ok "hyprland.lua ahora carga modules/idioma"
    fi
else
    warn "No existe $HYPR_DIR/hyprland.lua; corre antes hotkeys.sh para que Hyprland cargue el idioma."
fi

idioma_barrido
ok "Idioma de la sesion listo (el cambio se ve al volver a iniciar sesion)"
