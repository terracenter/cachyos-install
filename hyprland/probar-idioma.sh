#!/usr/bin/env bash
# Prueba del módulo hyprland/install/configuracion/idioma.sh. Uso, desde la raíz del repositorio:
#   bash hyprland/probar-idioma.sh
# Corre el módulo real como subproceso. Solo se simulan sudo, locale, locale-gen y pacman
# (con ejecutables falsos en el PATH); locale.conf, locale.gen y el HOME son archivos temporales.
# Imprime PASS o FAIL por caso y, al final, TOTAL con la cuenta.
set -u
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULO="$AQUI/install/configuracion/idioma.sh"
DIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$DIR"' EXIT
BIN="$DIR/bin"
mkdir -p "$BIN"

# ── Ejecutables falsos ───────────────────────────────────────────────────────
cat > "$BIN/sudo" << 'EOF'
#!/usr/bin/env bash
exec "$@"
EOF
# locale -a lista lo que haya en $DIR/generados; locale-gen genera lo activo en locale.gen.
cat > "$BIN/locale" << 'EOF'
#!/usr/bin/env bash
cat "$PRUEBA_DIR/generados" 2> /dev/null
EOF
cat > "$BIN/locale-gen" << 'EOF'
#!/usr/bin/env bash
echo "locale-gen" >> "$PRUEBA_DIR/log"
[[ -n "${FALLA_LOCALE_GEN:-}" ]] && exit 1
grep -E '^[^#].* ' "$IDIOMA_LOCALE_GEN" | while read -r l cs; do
    n="${l%%.*}"
    [[ "$l" == *@* ]] && m="@${l#*@}" || m=""
    echo "$n.$(echo "${cs//-/}" | tr 'A-Z' 'a-z')$m"
done > "$PRUEBA_DIR/generados"
EOF
cat > "$BIN/pacman" << 'EOF'
#!/usr/bin/env bash
echo "pacman $*" >> "$PRUEBA_DIR/log"
case "$1" in
    -Slq) printf '%s\n' firefox firefox-i18n-es-es firefox-i18n-fr hunspell hunspell-es_ve ;;
    -Qq) cat "$PRUEBA_DIR/instalados" 2> /dev/null ;;
    -S) shift; for a in "$@"; do [[ "$a" == -* ]] || echo "$a" >> "$PRUEBA_DIR/instalados"; done ;;
esac
exit 0
EOF
# paru falso: el módulo debe usarlo en vez de pacman, y el paru real del equipo nunca se ejecuta (BIN va primero en el PATH).
cat > "$BIN/paru" << 'EOF'
#!/usr/bin/env bash
echo "paru $*" >> "$PRUEBA_DIR/log"
[[ "$1" == -S ]] || exit 0
shift
for a in "$@"; do [[ "$a" == -* ]] || echo "$a" >> "$PRUEBA_DIR/instalados"; done
exit 0
EOF
chmod +x "$BIN"/*

export PRUEBA_DIR="$DIR"
export PATH="$BIN:$PATH"
export IDIOMA_LOCALE_CONF="$DIR/locale.conf"
export IDIOMA_LOCALE_GEN="$DIR/locale.gen"
export HOME="$DIR/home"
export XDG_CONFIG_HOME="$HOME/.config"
export LC_ALL=C.UTF-8
# idioma_locale cae al LANG del entorno si locale.conf está vacío: la prueba no debe depender del equipo donde corre.
unset LANG LANGUAGE
ENV_FILE="$XDG_CONFIG_HOME/uwsm/env.d/50-idioma"
LUA_FILE="$HOME/.config/hypr/modules/idioma.lua"
HYPR_LUA="$HOME/.config/hypr/hyprland.lua"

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
# escenario LANG [generados...] — deja locale.conf, locale.gen (todo comentado salvo lo generado) y el HOME limpios.
escenario() {
    local lang="$1"
    shift
    rm -rf "$HOME"
    mkdir -p "$HOME"
    : > "$DIR/log"
    : > "$DIR/instalados"
    unset FALLA_LOCALE_GEN
    [[ -n "$lang" ]] && printf 'LANG=%s\n' "$lang" > "$IDIOMA_LOCALE_CONF" || : > "$IDIOMA_LOCALE_CONF"
    printf '#es_VE.UTF-8 UTF-8\n#es_ES.UTF-8 UTF-8\n#fr_FR.UTF-8 UTF-8\n#en_US.UTF-8 UTF-8\n' > "$IDIOMA_LOCALE_GEN"
    printf '%s\n' "$@" > "$DIR/generados"
    [[ $# -gt 0 ]] || : > "$DIR/generados"
}
modulo() { bash "$MODULO" > "$DIR/salida" 2>&1; echo $?; }
env_lang() { grep -E '^export LANG=' "$ENV_FILE" 2> /dev/null; }
lua_lang() { grep -E '^hl\.env\("LANG"' "$LUA_FILE" 2> /dev/null; }
gen_activas() { grep -Ev '^#' "$IDIOMA_LOCALE_GEN" | tr '\n' ',' ; }

# ── Locale del sistema sin generar → lo genera y lo entrega a la sesión ───────
escenario 'es_VE.UTF-8' 'C' 'POSIX'
caso "es_VE sin generar: el módulo termina bien" 0 "$(modulo)"
caso "activa la línea de locale.gen, solo esa" "es_VE.UTF-8 UTF-8," "$(gen_activas)"
caso "corre locale-gen una vez" 1 "$(grep -c '^locale-gen' "$DIR/log")"
caso "escribe LANG=es_VE.UTF-8 para la sesión" "export LANG=es_VE.UTF-8" "$(env_lang)"

# ── hl.env: segunda vía para una sesión sin uwsm ─────────────────────────────
escenario 'es_VE.UTF-8' 'es_VE.utf8'
mkdir -p "$HOME/.config/hypr"
printf 'require("monitors")\n' > "$HYPR_LUA"
modulo > /dev/null
caso "hl.env: escribe modules/idioma.lua con el LANG del sistema" 'hl.env("LANG", "es_VE.UTF-8")' "$(lua_lang)"
caso "hyprland.lua pasa a cargar modules/idioma" 1 "$(grep -c 'pcall(require, "modules/idioma")' "$HYPR_LUA")"
modulo > /dev/null
caso "segunda corrida: no duplica la línea en hyprland.lua" 1 "$(grep -c 'modules/idioma' "$HYPR_LUA")"
printf 'LANG=fr_FR.UTF-8\n' > "$IDIOMA_LOCALE_CONF"; printf 'fr_FR.utf8\n' >> "$DIR/generados"
modulo > /dev/null
caso "hl.env sigue al sistema si cambia el idioma" 'hl.env("LANG", "fr_FR.UTF-8")' "$(lua_lang)"
escenario 'es_VE.UTF-8' 'es_VE.utf8'
caso "sin hyprland.lua: el módulo termina bien" 0 "$(modulo)"
caso "…y avisa que falta correr hotkeys.sh" "ok" "$(grep -q 'corre antes hotkeys.sh' "$DIR/salida" && echo ok || echo no)"

# ── Ya generado → no toca locale.gen ni corre locale-gen ─────────────────────
escenario 'es_VE.UTF-8' 'es_VE.utf8'
caso "es_VE ya generado: termina bien" 0 "$(modulo)"
caso "ya generado: no corre locale-gen" 0 "$(grep -c '^locale-gen' "$DIR/log")"
caso "ya generado: locale.gen intacto" "" "$(gen_activas)"
caso "ya generado: entrega LANG" "export LANG=es_VE.UTF-8" "$(env_lang)"

# ── Idempotencia ─────────────────────────────────────────────────────────────
escenario 'es_VE.UTF-8' 'es_VE.utf8'
modulo > /dev/null
antes=$(stat -c %Y "$ENV_FILE"); sleep 1.1
caso "segunda corrida: termina bien" 0 "$(modulo)"
caso "segunda corrida: no reescribe el archivo de la sesión" "$antes" "$(stat -c %Y "$ENV_FILE")"
caso "segunda corrida: lo dice" "ok" "$(grep -q 'ya esta al dia' "$DIR/salida" && echo ok || echo no)"

# ── Cambió el idioma del sistema → el archivo se actualiza ───────────────────
escenario 'es_VE.UTF-8' 'es_VE.utf8' 'fr_FR.utf8'
modulo > /dev/null
printf 'LANG=fr_FR.UTF-8\n' > "$IDIOMA_LOCALE_CONF"
modulo > /dev/null
caso "si locale.conf cambia, la sesión sigue al sistema" "export LANG=fr_FR.UTF-8" "$(env_lang)"

# ── Otro idioma y otro país: nada atado a es_VE ──────────────────────────────
escenario 'fr_FR.UTF-8'
caso "fr_FR sin generar: termina bien" 0 "$(modulo)"
caso "fr_FR: activa solo su línea" "fr_FR.UTF-8 UTF-8," "$(gen_activas)"
caso "fr_FR: entrega LANG=fr_FR.UTF-8" "export LANG=fr_FR.UTF-8" "$(env_lang)"

# ── Locale ausente de locale.gen → se agrega ─────────────────────────────────
escenario 'pt_BR.UTF-8'
modulo > /dev/null
caso "locale que no estaba en locale.gen: se agrega activo" "pt_BR.UTF-8 UTF-8," "$(gen_activas)"

# ── Inglés: no cambia nada del comportamiento, sin paquetes de idioma ────────
escenario 'en_US.UTF-8' 'en_US.utf8'
printf 'firefox\n' > "$DIR/instalados"
caso "en_US: termina bien" 0 "$(modulo)"
caso "en_US: entrega LANG=en_US.UTF-8" "export LANG=en_US.UTF-8" "$(env_lang)"
caso "en_US: no consulta repos ni instala idioma" 0 "$(grep -c -e '-Slq' -e 'pacman -S ' -e 'paru -S ' "$DIR/log")"

# ── C / POSIX / vacío → solo se repara la codificación ───────────────────────
for l in C POSIX ''; do
    escenario "$l" 'C.utf8'
    caso "'${l:-vacío}': termina bien" 0 "$(modulo)"
    caso "'${l:-vacío}': LANG=C.UTF-8, sin inventar idioma" "export LANG=C.UTF-8" "$(env_lang)"
done

# ── Paquetes de idioma: barrido de lo ya instalado ───────────────────────────
escenario 'es_VE.UTF-8' 'es_VE.utf8'
printf 'firefox\nhunspell\n' > "$DIR/instalados"
modulo > /dev/null
caso "barrido instala el idioma de lo instalado" "firefox hunspell firefox-i18n-es-es hunspell-es_ve" "$(tr '\n' ' ' < "$DIR/instalados" | sed 's/ $//')"
caso "barrido instala con paru (el gestor tras la base), no con pacman" "paru -S --needed --noconfirm firefox-i18n-es-es hunspell-es_ve" "$(grep -E '^(paru|pacman) -S ' "$DIR/log")"
# ── Fallos ───────────────────────────────────────────────────────────────────
escenario 'es_VE.UTF-8'
FALLA_LOCALE_GEN=1 modulo > "$DIR/rc"; rc=$(< "$DIR/rc")
caso "si locale-gen falla, el módulo falla" 1 "$rc"
caso "…y no entrega a la sesión un locale que no existe" "" "$(env_lang)"
escenario 'esVE'
caso "locale sin codificación: el módulo falla" 1 "$(modulo)"
caso "…y no escribe nada" "" "$(env_lang)"

echo "TOTAL $TOTAL casos, $FALLOS fallos"
((FALLOS == 0))
