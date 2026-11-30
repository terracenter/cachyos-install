#!/usr/bin/env bash
# Carpetas del home (Escritorio, Descargas, Documentos...) en el idioma del sistema.
#
#   1. Lee el idioma del sistema (/etc/locale.conf, lib/idioma.sh); no pregunta.
#   2. Calcula los nombres con la herramienta oficial: xdg-user-dirs-update --dummy-output en un
#      HOME temporal. Nada de nombres escritos a mano por idioma.
#   3. Por cada carpeta cuyo nombre cambia, mueve la vieja ENTERA (con su contenido) a la nueva.
#      xdg-user-dirs-gtk-update, la pieza de Mate/GNOME, deja atrás las carpetas con contenido.
#   4. Actualiza ~/.config/user-dirs.dirs y user-dirs.locale.
#
# Reglas por carpeta: la vieja no existe -> se crea la nueva; la nueva no existe -> se mueve;
# la nueva existe vacía -> se reemplaza; las dos con contenido -> no se toca nada y se avisa.
# Las rutas fuera del home (personalizadas) se respetan. Idempotente.
# Variables de prueba: IDIOMA_LOCALE_CONF (locale.conf), XDG_CONFIG_HOME, CARPETAS_DRY_RUN=1 (solo lista).
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=../basico/helpers.sh
source "$SCRIPT_DIR/../basico/helpers.sh"
# shellcheck source=../../../lib/idioma.sh
source "$SCRIPT_DIR/../../../lib/idioma.sh"
# shellcheck source=../../../lib/paquetes.sh
source "$SCRIPT_DIR/../../../lib/paquetes.sh"

show_script_version "Carpetas del usuario en el idioma del sistema" "${BASH_SOURCE[0]}"

[[ $EUID -ne 0 ]] || die "Ejecuta este modulo como usuario normal."
# La herramienta oficial; si falta se instala con el instalador estándar (paru tras la base).
if ! command -v xdg-user-dirs-update > /dev/null 2>&1; then
    if [[ -n "${CARPETAS_DRY_RUN:-}" ]]; then
        info "[simulacion] se instalaria xdg-user-dirs"
        exit 0
    else
        pkg_install xdg-user-dirs
    fi
fi
require_command xdg-user-dirs-update

CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
CFG="$CFG_DIR/user-dirs.dirs"
CFG_LOCALE="$CFG_DIR/user-dirs.locale"
SIMULAR="${CARPETAS_DRY_RUN:-}"

# CLAVE<TAB>valor de cada línea XDG_<CLAVE>_DIR="valor".
leer_dirs() {
    sed -nE 's/^[[:space:]]*XDG_([A-Z]+)_DIR="(.*)"[[:space:]]*$/\1\t\2/p' "$1"
}

# Ruta relativa al home de un valor "$HOME/xxx"; falla si es otra cosa (ruta personalizada, "$HOME/" o ".." ).
ruta_rel() {
    local v="$1"
    # shellcheck disable=SC2016 # "$HOME" literal: así lo escribe user-dirs.dirs
    [[ "$v" == '$HOME/'* ]] || return 1
    v="${v#\$HOME/}"
    v="${v%/}"
    v="$(printf '%s' "$v" | sed -E 's/\\(.)/\1/g')"
    [[ -n "$v" && "$v" != /* && "/$v/" != *"/../"* ]] || return 1
    printf '%s' "$v"
}

vacia() { [[ -d "$1" && ! -L "$1" && -z "$(find "$1" -mindepth 1 -print -quit)" ]]; }
existe() { [[ -e "$1" || -L "$1" ]]; }

step "Carpetas del usuario"

loc="$(idioma_locale)"
case "${loc%%.*}" in
    "" | C | POSIX)
        info "El sistema no tiene idioma definido (${loc:-vacio}); se dejan las carpetas como estan."
        exit 0
        ;;
esac
idioma_locale_generado "$loc" || {
    warn "El locale $loc no esta generado: no se pueden calcular los nombres. Corre antes idioma.sh."
    exit 0
}

# Instalación nueva: sin user-dirs.dirs, la herramienta oficial crea las carpetas con el idioma del sistema.
if [[ ! -f "$CFG" ]]; then
    if [[ -n "$SIMULAR" ]]; then
        info "[simulacion] sin $CFG: se crearian las carpetas en el idioma $loc"
    else
        LANG="$loc" LANGUAGE="" LC_ALL="$loc" xdg-user-dirs-update
        ok "Carpetas creadas en el idioma $loc"
    fi
    exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
HOME="$tmp" XDG_CONFIG_HOME="$tmp/.config" LANGUAGE="" LC_ALL="$loc" \
    xdg-user-dirs-update --dummy-output "$tmp/dirs"
[[ -s "$tmp/dirs" ]] || die "xdg-user-dirs-update no calculo los nombres para $loc."

declare -A nuevo viejo
while IFS=$'\t' read -r k v; do nuevo[$k]="$v"; done < <(leer_dirs "$tmp/dirs")
while IFS=$'\t' read -r k v; do viejo[$k]="$v"; done < <(leer_dirs "$CFG")

: > "$tmp/cambios"
conflictos=0
movidas=0
while IFS= read -r k; do
    [[ -n "$k" ]] || continue
    nv="${nuevo[$k]:-}"
    ov="${viejo[$k]}"
    [[ -n "$nv" && "$nv" != "$ov" ]] || continue
    orel="$(ruta_rel "$ov")" || {
        info "$k: ruta personalizada ($ov); se respeta."
        continue
    }
    nrel="$(ruta_rel "$nv")" || continue
    old="$HOME/$orel"
    new="$HOME/$nrel"

    if ! existe "$old"; then
        accion="crear"
    elif ! existe "$new"; then
        accion="mover"
    elif vacia "$new"; then
        accion="reemplazar"
    else
        warn "$k: existen $old y $new con contenido; no se toca nada. Unelas a mano."
        conflictos=$((conflictos + 1))
        continue
    fi

    if [[ -n "$SIMULAR" ]]; then
        info "[simulacion] $accion: $old -> $new"
        continue
    fi
    case "$accion" in
        crear) mkdir -p -- "$new" ;;
        mover | reemplazar)
            [[ "$accion" == reemplazar ]] && rmdir -- "$new"
            mkdir -p -- "$(dirname -- "$new")"
            if ! mv -- "$old" "$new"; then
                warn "$k: no se pudo mover $old a $new; se deja como estaba."
                conflictos=$((conflictos + 1))
                continue
            fi
            ;;
    esac
    printf '%s\t%s\n' "$k" "$nv" >> "$tmp/cambios"
    movidas=$((movidas + 1))
    ok "$k: $orel -> $nrel"
done < <(printf '%s\n' "${!viejo[@]}" | sort)

[[ -z "$SIMULAR" ]] || exit 0

if ((movidas)); then
    awk -F'\t' '
        NR == FNR { m[$1] = $2; next }
        {
            if (match($0, /^[[:space:]]*XDG_[A-Z]+_DIR=/)) {
                s = $0
                sub(/^[[:space:]]*XDG_/, "", s)
                sub(/_DIR=.*/, "", s)
                if (s in m) { print "XDG_" s "_DIR=\"" m[s] "\""; next }
            }
            print
        }' "$tmp/cambios" "$CFG" > "$tmp/nuevo.dirs"
    cat "$tmp/nuevo.dirs" > "$CFG"
fi

# El archivo user-dirs.locale evita que xdg-user-dirs-gtk-update vuelva a preguntar; solo se actualiza sin conflictos.
if ((conflictos == 0)); then
    if [[ "$(cat "$CFG_LOCALE" 2> /dev/null || true)" != "${loc%%.*}" ]]; then
        printf '%s' "${loc%%.*}" > "$CFG_LOCALE"
        ok "user-dirs.locale: ${loc%%.*}"
    fi
    ((movidas)) || info "Las carpetas ya estan en el idioma $loc (ya esta al dia)."
else
    warn "Quedaron $conflictos carpeta(s) por resolver a mano; user-dirs.locale no se toco."
fi
ok "Carpetas del usuario listas (las aplicaciones abiertas ven los nombres nuevos al volver a iniciar sesion)"
