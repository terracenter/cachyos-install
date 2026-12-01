#!/usr/bin/env bash
# lib/apps-menu.sh — selección de aplicaciones opcionales a partir de lib/apps-catalogo.sh.
#
# Deja el resultado en APPS_SEL[<grupo>]="paquete paquete ..." (un grupo sin entrada = no elegido).
# Requiere que el script que la carga defina confirm, info y warn, y haya cargado el catálogo.
#
# Modos:
#   apps_seleccionar_tui     menú de pantalla con whiptail (como tasksel): 1) grupos con casillas,
#                            2) opcional (casilla «personalizar»), las aplicaciones de cada grupo.
#                            Código 0 = listo (puede no haber elegido nada), 2 = canceló.
#   apps_seleccionar_texto   pregunta s/N grupo por grupo (sin TUI, sin terminal o con --no-tui)
#
# Variable para pruebas:
#   APPS_TUI_CMD   programa de pantalla (por defecto whiptail)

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

# 0 si se puede mostrar el menú de pantalla: terminal real, TERM útil y whiptail instalado.
apps_tui_disponible() {
    [[ -t 0 && -t 1 ]] && [[ "${TERM:-dumb}" != dumb ]] && command -v "${APPS_TUI_CMD:-whiptail}" &> /dev/null
}

# Lista de casillas: imprime en stdout las etiquetas marcadas, una por línea.
# Uso: _apps_checklist <titulo> <mensaje> <tag> <texto> <ON|OFF> [<tag> <texto> <ON|OFF> ...]
# Código 0 = aceptó, otro = canceló (Esc o Cancelar).
_apps_checklist() {
    local titulo="$1" mensaje="$2"
    shift 2
    local n=$(($# / 3)) filas cols alto ancho lista
    filas="$(tput lines 2> /dev/null || echo 24)"
    cols="$(tput cols 2> /dev/null || echo 80)"
    ancho=$((cols - 4))
    [[ $ancho -le 100 ]] || ancho=100
    [[ $ancho -ge 60 ]] || ancho=60
    alto=$((n + 9))
    [[ $alto -le $((filas - 2)) ]] || alto=$((filas - 2))
    lista=$((alto - 8))
    [[ $lista -ge 3 ]] || lista=3
    [[ $lista -le $n ]] || lista=$n
    "${APPS_TUI_CMD:-whiptail}" --title "$titulo" --separate-output --checklist "$mensaje" \
        "$alto" "$ancho" "$lista" "$@" 3>&1 1>&2 2>&3
}

apps_seleccionar_tui() {
    local g p estado salida personalizar=false
    local -a args marcados grupos elegidos

    # Como tasksel: una entrada más en la misma lista abre la selección una por una.
    args=()
    for g in "${APPS_GRUPOS[@]}"; do
        args+=("$g" "${GRUPO_NOMBRE[$g]} - ${GRUPO_DESC[$g]}" OFF)
    done
    args+=(personalizar "Elegir aplicaciones una por una (de los grupos marcados, o de todos si no marcas ninguno)" OFF)
    salida="$(_apps_checklist "Aplicaciones opcionales" \
        "Elige los grupos. Espacio marca, Enter acepta, Esc cancela." "${args[@]}")" || return 2
    mapfile -t marcados <<< "$salida"

    grupos=()
    for g in "${marcados[@]}"; do
        if [[ "$g" == personalizar ]]; then personalizar=true; elif [[ -n "$g" ]]; then grupos+=("$g"); fi
    done
    if $personalizar && [[ ${#grupos[@]} -eq 0 ]]; then grupos=("${APPS_GRUPOS[@]}"); fi
    [[ ${#grupos[@]} -gt 0 ]] || return 0

    for g in "${grupos[@]}"; do
        if $personalizar || [[ "${GRUPO_UNO_A_UNO[$g]:-}" == 1 ]]; then
            args=()
            for p in ${GRUPO_ITEMS[$g]}; do
                estado=OFF
                [[ " $(apps_items_por_defecto "$g") " == *" $p "* ]] && estado=ON
                args+=("$p" "${ITEM_DESC[$p]}" "$estado")
            done
            salida="$(_apps_checklist "${GRUPO_NOMBRE[$g]}" \
                "Aplicaciones de este grupo. Esc omite el grupo." "${args[@]}")" || continue
            mapfile -t elegidos <<< "$salida"
            [[ -n "${elegidos[0]:-}" ]] || continue
            APPS_SEL[$g]="${elegidos[*]}"
        else
            APPS_SEL[$g]="$(apps_items_por_defecto "$g")"
        fi
    done
    return 0
}

# Pantalla final de confirmación con el resumen de lo elegido. 0 = proceder, otro = cancelar.
apps_confirmar_tui() {
    local g texto="" lineas=0 filas alto
    for g in "${APPS_GRUPOS[@]}"; do
        [[ -n "${APPS_SEL[$g]:-}" ]] || continue
        texto+="* ${GRUPO_NOMBRE[$g]}: ${APPS_SEL[$g]}\n\n"
        lineas=$((lineas + 2))
    done
    [[ -z "${APPS_SEL[rpi]:-}" ]] || { texto+="Raspberry Pi Imager abrirá sin pedir clave: se crea una regla de polkit solo para tu usuario.\n\n"; lineas=$((lineas + 3)); }
    filas="$(tput lines 2> /dev/null || echo 24)"
    alto=$((lineas + 9))
    [[ $alto -le $((filas - 2)) ]] || alto=$((filas - 2))
    "${APPS_TUI_CMD:-whiptail}" --title "Confirmar instalación" --scrolltext \
        --yesno "Se instalará lo siguiente:\n\n${texto}¿Proceder con la instalación?" "$alto" 78
}
