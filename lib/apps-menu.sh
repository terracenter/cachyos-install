#!/usr/bin/env bash
# lib/apps-menu.sh — selección de aplicaciones opcionales a partir de lib/apps-catalogo.sh.
#
# Deja el resultado en APPS_SEL[<grupo>]="paquete paquete ..." (un grupo sin entrada = no elegido).
# Requiere que el script que la carga defina confirm, info y warn, y haya cargado el catálogo.
#
# Modos:
#   apps_seleccionar_texto   pregunta s/N grupo por grupo (sin TUI, sin terminal o con --no-tui)

# shellcheck disable=SC2034 # lo lee apps/install-apps.sh
declare -A APPS_SEL=()

apps_seleccionar_texto() {
    local g p
    local -a elegidos
    for g in "${APPS_GRUPOS[@]}"; do
        if [[ "${GRUPO_UNO_A_UNO[$g]:-}" == 1 ]]; then
            echo
            echo "${GRUPO_NOMBRE[$g]}:"
            elegidos=()
            for p in ${GRUPO_ITEMS[$g]}; do
                confirm "  Instalar $p" && elegidos+=("$p")
            done
            [[ ${#elegidos[@]} -eq 0 ]] || APPS_SEL[$g]="${elegidos[*]}"
        else
            confirm "${GRUPO_NOMBRE[$g]} (${GRUPO_DESC[$g]})" && APPS_SEL[$g]="$(apps_items_por_defecto "$g")"
        fi
    done
    return 0
}
