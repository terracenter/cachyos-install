#!/usr/bin/env bash
# lib/idioma.sh — paquetes de idioma para cualquier paquete que se instale.
#
# Se carga con `source`; no ejecuta nada al cargarse. Lo usan lib/paquetes.sh (pkg_install),
# el módulo de idioma de Hyprland y apps/install-apps.sh.
#
# Principio: el idioma lo decide el instalador base y queda en /etc/locale.conf. Aquí solo se LEE;
# nunca se pregunta de nuevo ni se mira el teclado (idioma y teclado son decisiones separadas).
# Nada está escrito a mano por idioma o por país: las etiquetas salen del LANG del sistema y los
# paquetes de idioma se descubren en los repos con `pacman -Slq`.
#
# Patrón tomado de Calamares (el instalador de CachyOS), módulo «packages»: nombres con el
# locale elegido, omitidos para inglés y sin abortar si uno falla. Arch no trae una herramienta
# equivalente, y Omarchy tampoco (su pkg-install es un pacman pelado).
#
# Variables de prueba: IDIOMA_LOCALE_CONF (ruta de locale.conf), IDIOMA_DRY_RUN (no instala).

: "${IDIOMA_LOCALE_CONF:=/etc/locale.conf}"

# Usa info/ok/warn del instalador que cargó la librería; si no existen, imprime simple.
_idioma_msg() {
    local nivel="$1"
    shift
    if declare -F "$nivel" > /dev/null 2>&1; then
        "$nivel" "$*"
    else
        printf '   [%s] %s\n' "$nivel" "$*"
    fi
}

# Las pruebas sustituyen estas dos funciones para simular root y la presencia de paru sin depender del equipo.
_idioma_es_root() { [[ "${EUID:-$(id -u)}" -eq 0 ]]; }
_idioma_tiene_paru() { command -v paru > /dev/null 2>&1; }

_idioma_sudo() {
    if _idioma_es_root; then "$@"; else sudo "$@"; fi
}

# Instala paquetes con el gestor estándar: paru si existe y no se es root (paru se niega a correr como root;
# la base lo instala), y pacman en el resto (p. ej. el chroot del instalador base, antes de que exista paru).
# Con --aur se exige paru. PKG_PARU_FLAGS (p. ej. --skipreview) solo aplica a paru.
_idioma_instalar() {
    local aur=0
    if [[ "${1:-}" == --aur ]]; then
        aur=1
        shift
    fi
    if ((aur)) || { ! _idioma_es_root && _idioma_tiene_paru; }; then
        # PKG_PARU_FLAGS se separa a propósito en palabras.
        # shellcheck disable=SC2086
        paru -S --needed --noconfirm ${PKG_PARU_FLAGS:-} "$@"
    else
        _idioma_sudo pacman -S --needed --noconfirm "$@"
    fi
}

# Imprime el locale del sistema (LANG de locale.conf; si falta, el LANG del entorno). No hace source del archivo.
idioma_locale() {
    local v=""
    if [[ -r "$IDIOMA_LOCALE_CONF" ]]; then
        v=$(sed -n 's/^[[:space:]]*LANG=//p' "$IDIOMA_LOCALE_CONF" | tail -n 1)
        v=${v//\"/}
        v=${v//\'/}
    fi
    [[ -n "$v" ]] || v="${LANG:-}"
    printf '%s\n' "$v"
}

# Devuelve 0 si el locale está generado en el sistema. locale -a escribe es_VE.utf8; se compara sin signos y en minúsculas.
idioma_locale_generado() {
    local quiero hay
    quiero=$(printf '%s' "$1" | tr -cd 'a-zA-Z0-9' | tr '[:upper:]' '[:lower:]')
    hay=" $(locale -a 2> /dev/null | tr -cd 'a-zA-Z0-9\n' | tr '[:upper:]' '[:lower:]' | tr '\n' ' ') "
    [[ "$hay" == *" $quiero "* ]]
}

# Deja IDIOMA_LL e IDIOMA_CC (minúsculas) a partir de un locale. Devuelve 1 si no hay nada que traducir
# (inglés, C, POSIX, vacío o un formato que no se reconoce).
# shellcheck disable=SC2120 # el argumento es opcional: sin él usa el locale del sistema
idioma_parse() {
    local loc="${1:-$(idioma_locale)}"
    IDIOMA_LL=""
    IDIOMA_CC=""
    loc=${loc%%.*}
    loc=${loc%%@*}
    [[ "$loc" =~ ^([A-Za-z]{2,3})(_([A-Za-z]{2}))?$ ]] || return 1
    IDIOMA_LL=${BASH_REMATCH[1],,}
    IDIOMA_CC=${BASH_REMATCH[3],,}
    [[ "$IDIOMA_LL" != en ]]
}

# Dados nombres de paquetes, imprime los paquetes de idioma que existen en los repos sincronizados.
# Un paquete de idioma es «<paquete>[-i18n|-l10n|-lang|-langpack|-langpacks|-locale|-locales]-<idioma>[-<país>]».
# Por cada paquete se elige una sola variante, en este orden:
#   1. la exacta del país (es_VE → es-ve, es_ve)        3. la propia del idioma (es-es)
#   2. la del idioma solo (es, es_any)                  4. otra del mismo idioma (la primera por nombre)
idioma_paquetes_para() {
    idioma_parse || return 0
    (($#)) || return 0
    awk -v ll="$IDIOMA_LL" -v cc="$IDIOMA_CC" '
        BEGIN {
            n = split("-i18n -l10n -lang -langpack -langpacks -locale -locales", con, " ")
            tag = "[-_]" ll "([-_][a-z0-9]+)?$"
        }
        FNR == NR { inst[tolower($0)] = 1; next }
        {
            ln = tolower($0)
            if (!match(ln, tag)) next
            fam = substr(ln, 1, RSTART - 1)
            var = substr(ln, RSTART + 1 + length(ll))
            sub(/^[-_]/, "", var)
            ok = (fam in inst)
            for (i = 1; !ok && i <= n; i++) {
                c = con[i]
                if (length(fam) > length(c) && substr(fam, length(fam) - length(c) + 1) == c &&
                    (substr(fam, 1, length(fam) - length(c)) in inst)) ok = 1
            }
            if (!ok) next
            if (cc != "" && var == cc) t = 1
            else if (var == "" || var == "any") t = 2
            else if (var == ll) t = 3
            else t = 4
            if (!(fam in bt) || t < bt[fam] || (t == bt[fam] && $0 < bn[fam])) { bt[fam] = t; bn[fam] = $0 }
        }
        END { for (f in bn) print bn[f] }
    ' <(printf '%s\n' "$@") <(pacman -Slq 2> /dev/null) | sort -u
}

# Lee nombres de paquetes de idioma (uno por línea), quita los que ya están instalados e instala el resto.
# Nunca falla: un paquete de idioma que no se instala avisa, pero no aborta al instalador (como try_install de Calamares).
_idioma_aplicar() {
    local lista="$1" p faltan=() instalados
    [[ -n "$lista" ]] || return 0
    instalados=$(pacman -Qq 2> /dev/null || true)
    while IFS= read -r p; do
        [[ -n "$p" ]] || continue
        grep -Fxq -- "$p" <<< "$instalados" || faltan+=("$p")
    done <<< "$lista"
    ((${#faltan[@]})) || return 0
    _idioma_msg info "Idioma ${IDIOMA_LL}_${IDIOMA_CC^^}: paquetes de idioma ${faltan[*]}"
    [[ -z "${IDIOMA_DRY_RUN:-}" ]] || return 0
    if PKG_PARU_FLAGS="" _idioma_instalar "${faltan[@]}" > /dev/null 2>&1; then
        _idioma_msg ok "Paquetes de idioma instalados: ${faltan[*]}"
    else
        _idioma_msg warn "No se pudieron instalar los paquetes de idioma: ${faltan[*]}"
    fi
    return 0
}

# Completa el idioma de los paquetes indicados que estén instalados.
idioma_instalar_para() {
    idioma_parse || return 0
    (($#)) || return 0
    local presentes
    presentes=$(printf '%s\n' "$@" | grep -Fxf - <(pacman -Qq 2> /dev/null) || true)
    [[ -n "$presentes" ]] || return 0
    local arr=()
    mapfile -t arr <<< "$presentes"
    _idioma_aplicar "$(idioma_paquetes_para "${arr[@]}")"
}

# Completa el idioma de TODO lo instalado: para equipos instalados antes de existir esta librería
# y para paquetes que se instalaron a mano.
idioma_barrido() {
    idioma_parse || return 0
    local arr=()
    mapfile -t arr < <(pacman -Qq 2> /dev/null)
    ((${#arr[@]})) || return 0
    _idioma_aplicar "$(idioma_paquetes_para "${arr[@]}")"
}
