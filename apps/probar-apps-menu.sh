#!/usr/bin/env bash
# Prueba de lib/apps-menu.sh (selección de aplicaciones) y de su cableado en apps/install-apps.sh.
# Uso, desde la raiz del repositorio:   bash apps/probar-apps-menu.sh
# confirm se simula con respuestas fijas: no usa terminal, no instala nada, no toca el sistema.
# Imprime PASS o FAIL por caso y, al final, TOTAL con la cuenta.
set -u
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAIZ="$(cd "$AQUI/.." && pwd)"

info() { :; }
warn() { :; }
# Respuestas simuladas: RESP es una lista separada por | ; una pregunta se acepta si contiene alguna.
RESP=""
confirm() {
    local r
    local -a lista
    IFS='|' read -ra lista <<< "$RESP"
    for r in "${lista[@]}"; do [[ -n "$r" && "$1" == *"$r"* ]] && return 0; done
    return 1
}
# shellcheck source=../lib/apps-catalogo.sh
source "$RAIZ/lib/apps-catalogo.sh"
# shellcheck source=../lib/apps-menu.sh
source "$RAIZ/lib/apps-menu.sh"

TOTAL=0 FALLOS=0
caso() { # descripcion esperado obtenido
    TOTAL=$((TOTAL + 1))
    if [[ "$2" == "$3" ]]; then
        echo "PASS: $1"
    else
        FALLOS=$((FALLOS + 1))
        echo "FAIL: $1"
        echo "      esperado: [$2]"
        echo "      obtenido: [$3]"
    fi
}
resumen() { local g; for g in "${APPS_GRUPOS[@]}"; do [[ -n "${APPS_SEL[$g]:-}" ]] && echo -n "$g=${APPS_SEL[$g]};"; done; echo -n; }

# ── Modo texto ───────────────────────────────────────────────────────────────
APPS_SEL=(); RESP=""
apps_seleccionar_texto
caso "texto: responder N a todo no elige nada" 0 "${#APPS_SEL[@]}"

APPS_SEL=(); RESP="Raspberry"
apps_seleccionar_texto
caso "texto: solo Raspberry Pi Imager" "rpi=rpi-imager;" "$(resumen)"

APPS_SEL=(); RESP="Desarrollo"
apps_seleccionar_texto
caso "texto: Desarrollo trae todos sus paquetes" "dev=${GRUPO_ITEMS[dev]};" "$(resumen)"

APPS_SEL=(); RESP="Instalar firefox|Instalar brave-bin"
apps_seleccionar_texto
caso "texto: navegadores se eligen uno a uno" "browsers=firefox brave-bin;" "$(resumen)"

APPS_SEL=(); RESP="Instalar opera"
apps_seleccionar_texto
caso "texto: un solo navegador" "browsers=opera;" "$(resumen)"

APPS_SEL=(); RESP="Desarrollo|Impresión|Raspberry|Instalar firefox"
apps_seleccionar_texto
caso "texto: varios grupos a la vez" "dev=${GRUPO_ITEMS[dev]};print=${GRUPO_ITEMS[print]};rpi=rpi-imager;browsers=firefox;" "$(resumen)"

# ── Cableado en install-apps.sh ──────────────────────────────────────────────
APPS="$RAIZ/apps/install-apps.sh"
caso "install-apps.sh carga el catálogo" 1 "$(grep -c 'lib/apps-catalogo.sh"$' "$APPS")"
caso "install-apps.sh carga el menú" 1 "$(grep -c 'lib/apps-menu.sh"$' "$APPS")"
caso "install-apps.sh ya no trae listas PKGS_ sueltas" 0 "$(grep -c '^PKGS_' "$APPS")"
caso "toda función post_<id> corresponde a un grupo" "" "$(for f in $(grep -o '^post_[a-z]*' "$APPS" | sort -u); do id="${f#post_}"; [[ " ${APPS_GRUPOS[*]} " == *" $id "* ]] || echo -n "$id "; done)"
caso "opción desconocida se rechaza (código 1)" 1 "$(bash "$APPS" --opcion-falsa > /dev/null 2>&1; echo $?)"
caso "el rechazo nombra la opción" 1 "$(bash "$APPS" --opcion-falsa 2>&1 | grep -c 'Opción desconocida: --opcion-falsa')"
caso "bash -n sin errores" 0 "$(bash -n "$APPS" "$RAIZ/lib/apps-menu.sh"; echo $?)"

echo "TOTAL: $TOTAL casos, $FALLOS fallos"
[[ "$FALLOS" -eq 0 ]]
