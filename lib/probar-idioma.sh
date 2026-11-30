#!/usr/bin/env bash
# Prueba de lib/idioma.sh y lib/paquetes.sh. Uso, desde la raíz del repositorio: bash lib/probar-idioma.sh
# No instala nada ni necesita pacman: lo único simulado es pacman, sudo y paru (con nombres de paquete
# reales de Arch). Lo demás es el código de la librería tal cual.
# Imprime una línea PASS o FAIL por caso y, al final, TOTAL con la cuenta.
set -u
export LC_ALL=C.UTF-8
# idioma_locale cae al LANG del entorno: la prueba no debe depender del equipo donde corre.
unset LANG LANGUAGE
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$DIR"' EXIT
LOG="$DIR/log"
# shellcheck source=lib/paquetes.sh
source "$AQUI/paquetes.sh"

# ── Lo simulado ──────────────────────────────────────────────────────────────
REPO=(
    firefox firefox-i18n-es-es firefox-i18n-es-ar firefox-i18n-es-mx firefox-i18n-fr firefox-i18n-en-gb
    firefox-developer-edition firefox-developer-edition-i18n-es-es
    libreoffice-fresh libreoffice-fresh-es libreoffice-fresh-fr libreoffice-still-es
    hunspell hunspell-es_any hunspell-es_ve hunspell-es_es hunspell-es_mx hunspell-fr
    man-pages man-pages-es man-pages-fr
    thunderbird thunderbird-i18n-es-es thunderbird-i18n-fr
    vim ttf-dejavu pt-tools
)
INSTALLED=()
FALLA_S=0
sudo() { "$@"; }
paru() {
    echo "paru $*" >> "$LOG"
    ((${FALLA_PARU:-0})) && return "$FALLA_PARU"
    local a
    for a in "$@"; do [[ "$a" == -* || "$a" == -S ]] || INSTALLED+=("$a"); done
    return 0
}
# paru existe o no, y se es root o no: se simula, nunca se usan el paru ni el usuario reales del equipo.
con_paru() { _idioma_tiene_paru() { return 0; }; }
sin_paru() { _idioma_tiene_paru() { return 1; }; }
como_root() { _idioma_es_root() { return 0; }; }
como_usuario() { _idioma_es_root() { return 1; }; }
pacman() {
    echo "pacman $*" >> "$LOG"
    case "$1" in
        -Slq) printf '%s\n' "${REPO[@]}" ;;
        -Qq) ((${#INSTALLED[@]})) && printf '%s\n' "${INSTALLED[@]}"; return 0 ;;
        -S)
            ((FALLA_S)) && return 1
            local a
            for a in "$@"; do [[ "$a" == -* || "$a" == -S ]] || INSTALLED+=("$a"); done
            ;;
    esac
    return 0
}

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
locale_en() { printf 'LANG=%s\n' "$1" > "$DIR/locale.conf"; IDIOMA_LOCALE_CONF="$DIR/locale.conf"; }
# Por defecto: usuario normal y sin paru, así que se instala con sudo pacman (el respaldo). La sección
# «paru como gestor» prueba el camino principal.
reset() { INSTALLED=("$@"); FALLA_S=0; FALLA_PARU=0; : > "$LOG"; unset IDIOMA_DRY_RUN; sin_paru; como_usuario; }

# ── idioma_locale / idioma_parse ─────────────────────────────────────────────
locale_en 'es_VE.UTF-8'
caso "locale.conf manda sobre el entorno" "es_VE.UTF-8" "$(LANG=en_US.UTF-8 idioma_locale)"
printf 'LANG="es_MX.UTF-8"\n' > "$DIR/locale.conf"
caso "quita las comillas de LANG" "es_MX.UTF-8" "$(idioma_locale)"
# shellcheck disable=SC2034 # lo lee lib/idioma.sh, cargada con source
IDIOMA_LOCALE_CONF="$DIR/no-existe"
caso "sin locale.conf usa el LANG del entorno" "fr_FR.UTF-8" "$(LANG=fr_FR.UTF-8 idioma_locale)"
idioma_parse 'es_VE.UTF-8@euro'; caso "parse es_VE → es/ve" "es ve" "$IDIOMA_LL $IDIOMA_CC"
idioma_parse 'pt_BR.UTF-8'; caso "parse pt_BR → pt/br" "pt br" "$IDIOMA_LL $IDIOMA_CC"
idioma_parse 'ast_ES.UTF-8'; caso "parse idioma de 3 letras" "ast es" "$IDIOMA_LL $IDIOMA_CC"
idioma_parse 'es'; caso "parse solo idioma" "es -" "$IDIOMA_LL ${IDIOMA_CC:--}"
for l in en_US.UTF-8 en_GB.UTF-8 C C.UTF-8 POSIX ''; do
    idioma_parse "$l" && r=hay || r=nada
    caso "sin traducción para '${l:-vacío}'" nada "$r"
done

# ── idioma_paquetes_para: el descubrimiento ──────────────────────────────────
locale_en 'es_VE.UTF-8'
caso "es_VE: lo de tu laptop (exacto > idioma > propia > otra)" \
    "firefox-i18n-es-es
hunspell-es_ve
libreoffice-fresh-es
man-pages-es
thunderbird-i18n-es-es" \
    "$(idioma_paquetes_para firefox libreoffice-fresh hunspell man-pages thunderbird vim)"
caso "no confunde firefox con firefox-developer-edition" "firefox-i18n-es-es" "$(idioma_paquetes_para firefox)"
caso "no mezcla libreoffice-fresh con libreoffice-still" "libreoffice-fresh-es" "$(idioma_paquetes_para libreoffice-fresh)"
caso "paquete sin paquete de idioma → nada" "" "$(idioma_paquetes_para vim ttf-dejavu pt-tools)"
caso "sin argumentos → nada" "" "$(idioma_paquetes_para)"
locale_en 'es_MX.UTF-8'
caso "es_MX: gana la variante exacta del país" "firefox-i18n-es-mx
hunspell-es_mx" "$(idioma_paquetes_para firefox hunspell)"
locale_en 'fr_FR.UTF-8'
caso "fr_FR: idioma solo (fr) y no otro idioma" "firefox-i18n-fr
hunspell-fr
libreoffice-fresh-fr
man-pages-fr" "$(idioma_paquetes_para firefox hunspell libreoffice-fresh man-pages)"
locale_en 'en_US.UTF-8'
caso "en_US: no hay paquetes de idioma" "" "$(idioma_paquetes_para firefox hunspell)"
locale_en 'es_VE.UTF-8'
pacman_orig=$(declare -f pacman)
pacman() { return 1; }
caso "pacman -Slq falla → nada y sin error" "" "$(idioma_paquetes_para firefox)"
eval "$pacman_orig"

# ── idioma_instalar_para / idioma_barrido ────────────────────────────────────
reset firefox hunspell
idioma_instalar_para firefox hunspell vim
caso "instala el idioma de lo instalado" "firefox hunspell firefox-i18n-es-es hunspell-es_ve" "${INSTALLED[*]}"
reset firefox
idioma_instalar_para firefox thunderbird
caso "no instala idioma de un paquete que no está instalado" "firefox firefox-i18n-es-es" "${INSTALLED[*]}"
reset firefox firefox-i18n-es-es
idioma_instalar_para firefox
caso "ya instalado → no llama a pacman -S" "0" "$(grep -c 'pacman -S ' "$LOG")"
locale_en 'en_US.UTF-8'
reset firefox
idioma_instalar_para firefox
caso "en_US → ni siquiera consulta los repos" "0" "$(grep -c -e '-Slq' -e 'pacman -S ' "$LOG")"
locale_en 'es_VE.UTF-8'
reset firefox libreoffice-fresh man-pages vim
idioma_barrido
caso "barrido completa lo ya instalado" "firefox libreoffice-fresh man-pages vim firefox-i18n-es-es libreoffice-fresh-es man-pages-es" "${INSTALLED[*]}"
n=$(grep -c 'pacman -S ' "$LOG")
idioma_barrido
caso "barrido idempotente: la segunda vez no instala nada" "$n" "$(grep -c 'pacman -S ' "$LOG")"
reset firefox
IDIOMA_DRY_RUN=1 idioma_barrido
caso "dry-run no instala" "firefox" "${INSTALLED[*]}"
reset firefox
FALLA_S=1
salida=$(idioma_instalar_para firefox; echo "rc=$?")
caso "si el paquete de idioma falla: avisa y devuelve 0" "ok" "$([[ "$salida" == *'No se pudieron instalar'*'rc=0' ]] && echo ok || echo "$salida")"

# ── pkg_install ──────────────────────────────────────────────────────────────
reset
pkg_install firefox hunspell
caso "pkg_install pacman: paquete + idioma, en ese orden" \
    "pacman -S --needed --noconfirm firefox hunspell" "$(grep 'pacman -S ' "$LOG" | head -n 1)"
caso "pkg_install pacman: quedó instalado el idioma" "firefox hunspell firefox-i18n-es-es hunspell-es_ve" "${INSTALLED[*]}"
reset
con_paru
PKG_PARU_FLAGS='--skipreview' pkg_install --aur google-chrome
caso "pkg_install --aur usa paru con sus flags" "paru -S --needed --noconfirm --skipreview google-chrome" "$(grep '^paru' "$LOG")"
reset
pkg_install firefox > /dev/null; caso "pkg_install devuelve 0 si todo sale bien" 0 $?
reset
pacman() {
    echo "pacman $*" >> "$LOG"
    case "$1" in -Slq) printf '%s\n' "${REPO[@]}" ;; -S) [[ "$*" == *firefox-i18n* ]] && return 1 ;; esac
    return 0
}
pkg_install firefox > /dev/null; caso "idioma que falla no hace fallar a pkg_install" 0 $?
reset
pacman() { echo "pacman $*" >> "$LOG"; case "$1" in -Slq) printf '%s\n' "${REPO[@]}" ;; -S) return 100 ;; esac; return 0; }
pkg_install firefox > /dev/null; caso "si la instalación principal falla, devuelve ese código" 100 $?
caso "…y no instala idioma de lo que no quedó instalado" "0" "$(grep -c 'firefox-i18n' "$LOG")"
pkg_install > /dev/null; caso "pkg_install sin paquetes → 0" 0 $?

# ── paru como gestor: usuario normal con paru instalado (lo que deja la base) ──
eval "$pacman_orig" # la sección anterior dejó un pacman que siempre falla
reset
con_paru
pkg_install firefox hunspell
caso "paru: instala el paquete con paru, no con pacman" \
    "paru -S --needed --noconfirm firefox hunspell" "$(grep -E '^(paru|pacman) -S ' "$LOG" | head -n 1)"
caso "paru: el idioma también se instala con paru" \
    "paru -S --needed --noconfirm firefox-i18n-es-es hunspell-es_ve" "$(grep -E '^(paru|pacman) -S ' "$LOG" | tail -n 1)"
caso "paru: no queda ningún pacman -S" "0" "$(grep -c '^pacman -S ' "$LOG")"
caso "paru: quedaron instalados paquete e idioma" "firefox hunspell firefox-i18n-es-es hunspell-es_ve" "${INSTALLED[*]}"
reset
con_paru
PKG_PARU_FLAGS='--skipreview' pkg_install firefox
caso "paru: --skipreview solo va en la instalación principal" \
    "paru -S --needed --noconfirm --skipreview firefox
paru -S --needed --noconfirm firefox-i18n-es-es" "$(grep '^paru -S' "$LOG")"
reset firefox
con_paru
FALLA_PARU=1
salida=$(idioma_instalar_para firefox; echo "rc=$?")
caso "paru: si el idioma falla, avisa y devuelve 0" "ok" "$([[ "$salida" == *'No se pudieron instalar'*'rc=0' ]] && echo ok || echo "$salida")"
reset
con_paru
FALLA_PARU=7
pkg_install firefox > /dev/null 2>&1; caso "paru: si la instalación principal falla, devuelve ese código" 7 $?
caso "paru: …y no instala idioma de lo que no quedó instalado" "0" "$(grep -c 'firefox-i18n' "$LOG")"
reset
con_paru
como_root
pkg_install firefox
caso "root con paru: usa pacman, porque paru no corre como root" \
    "pacman -S --needed --noconfirm firefox" "$(grep -E '^(paru|pacman) -S ' "$LOG" | head -n 1)"
caso "root con paru: paru no se invoca" "0" "$(grep -c '^paru' "$LOG")"
reset
con_paru
como_root
pkg_install --aur google-chrome
caso "root con --aur: se exige paru, no se cambia a pacman" "paru -S --needed --noconfirm google-chrome" "$(grep '^paru' "$LOG")"
reset
pkg_install firefox
caso "usuario sin paru: respaldo con sudo pacman" "pacman -S --needed --noconfirm firefox" "$(grep -E '^(paru|pacman) -S ' "$LOG" | head -n 1)"
caso "usuario sin paru: paru no se invoca" "0" "$(grep -c '^paru' "$LOG")"
reset

# ── Compatibilidad con los instaladores (set -euo pipefail) ──────────────────
res=$(bash -c "set -euo pipefail; source '$AQUI/paquetes.sh'; idioma_parse 'en_US.UTF-8' || true; echo vivo" 2>&1)
caso "cargar la librería con set -euo pipefail no mata al instalador" "vivo" "$res"

echo "TOTAL $TOTAL casos, $FALLOS fallos"
((FALLOS == 0))
