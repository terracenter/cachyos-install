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
caso "texto: solo Raspberry Pi Imager" "rpi=rpi-imager xorg-xhost;" "$(resumen)"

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
caso "texto: varios grupos a la vez" "dev=${GRUPO_ITEMS[dev]};print=${GRUPO_ITEMS[print]};rpi=rpi-imager xorg-xhost;browsers=firefox;" "$(resumen)"

# ── Modo pantalla (whiptail simulado con una cola de respuestas) ─────────────
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/whiptail-falso" <<'EOF'
#!/usr/bin/env bash
# Registra los argumentos y responde según la primera línea de la cola:
#   CANCEL | NO -> código 1;  YES -> código 0;  OK a b c -> imprime a, b, c (stderr) y código 0
echo "$*" >> "$STUB_LOG"
linea="$(head -n1 "$STUB_QUEUE")"
sed -i '1d' "$STUB_QUEUE"
case "$linea" in
    CANCEL | NO) exit 1 ;;
    YES) exit 0 ;;
    OK*) for t in ${linea#OK}; do echo "$t" >&2; done; exit 0 ;;
esac
exit 3
EOF
chmod +x "$TMP/whiptail-falso"
export STUB_QUEUE="$TMP/cola" STUB_LOG="$TMP/log" APPS_TUI_CMD="$TMP/whiptail-falso"
cola() { printf '%s\n' "$@" > "$STUB_QUEUE"; : > "$STUB_LOG"; }
tui() { APPS_SEL=(); apps_seleccionar_tui; RC=$?; }

cola "CANCEL"; tui
caso "tui: Esc en la pantalla de grupos devuelve 2" 2 "$RC"
caso "tui: cancelar no elige nada" "" "$(resumen)"

cola "OK"; tui
caso "tui: aceptar sin marcar nada devuelve 0" 0 "$RC"
caso "tui: sin grupos no elige nada ni pregunta más" "" "$(resumen)"
caso "tui: sin grupos solo se mostró una pantalla" 1 "$(wc -l < "$STUB_LOG")"

cola "OK rpi dev"; tui
caso "tui: grupos sin personalizar traen sus valores por defecto" "dev=${GRUPO_ITEMS[dev]};rpi=rpi-imager xorg-xhost;" "$(resumen)"

cola "OK dev personalizar" "OK neovim docker"; tui
caso "tui: personalizar elige aplicaciones del grupo" "dev=neovim docker;" "$(resumen)"

cola "OK dev qemu personalizar" "OK neovim" "OK qemu-full virt-manager"; tui
caso "tui: personalizar recorre cada grupo marcado" "dev=neovim;qemu=qemu-full virt-manager;" "$(resumen)"

cola "OK dev personalizar" "CANCEL"; tui
caso "tui: Esc en un grupo lo omite" "" "$(resumen)"

cola "OK dev personalizar" "OK"; tui
caso "tui: grupo sin marcar nada se omite" "" "$(resumen)"

cola "OK browsers" "OK opera"; tui
caso "tui: navegadores piden elegir aunque no se personalice" "browsers=opera;" "$(resumen)"

cola "OK browsers" "OK"; tui
caso "tui: navegadores sin marcar no instalan nada" "" "$(resumen)"

cola "OK browsers" "OK firefox"; tui
caso "tui: en navegadores solo firefox viene marcado" 1 "$(sed -n '2p' "$STUB_LOG" | grep -c 'firefox Firefox ON')"
caso "tui: en navegadores los demás vienen sin marcar" 4 "$(sed -n '2p' "$STUB_LOG" | grep -o ' OFF' | wc -l)"

cola "OK dev rpi"; tui
caso "tui: pantalla de grupos con --checklist y --separate-output" 1 "$(sed -n '1p' "$STUB_LOG" | grep -c -e '--separate-output --checklist')"
caso "tui: los 9 grupos y «personalizar» aparecen sin marcar" 10 "$(sed -n '1p' "$STUB_LOG" | grep -o ' OFF' | wc -l)"

cola "OK personalizar" "OK neovim" CANCEL CANCEL CANCEL CANCEL CANCEL CANCEL CANCEL CANCEL; tui
caso "tui: personalizar sin grupos recorre los 9 grupos" "dev=neovim;" "$(resumen)"
caso "tui: personalizar sin grupos muestra 10 pantallas" 10 "$(wc -l < "$STUB_LOG")"
cola "OK qemu personalizar" "OK swtpm"; tui
caso "tui: personalizar con grupos marcados solo recorre esos" "qemu=swtpm;" "$(resumen)"
caso "tui: nunca hay pregunta --yesno al elegir" 0 "$(grep -c -e '--yesno' "$STUB_LOG")"
caso "tui: personalizar no queda como grupo elegido" 0 "$([[ -n "${APPS_SEL[personalizar]:-}" ]] && echo 1 || echo 0)"

APPS_SEL=([rpi]="rpi-imager xorg-xhost" [dev]="neovim docker")
cola "YES"; apps_confirmar_tui; RC=$?
caso "confirmar tui: Sí devuelve 0" 0 "$RC"
caso "confirmar tui: el resumen lleva los grupos y la nota de polkit" 3 "$(grep -o 'Desarrollo: neovim docker\|Raspberry Pi Imager: rpi-imager\|regla de polkit' "$STUB_LOG" | wc -l)"
caso "confirmar tui: es una pantalla --yesno" 1 "$(grep -c -e '--yesno' "$STUB_LOG")"
cola "NO"; apps_confirmar_tui; RC=$?
caso "confirmar tui: No devuelve 1" 1 "$RC"

apps_tui_disponible < /dev/null
caso "tui no disponible sin terminal" 1 "$?"

# ── Cableado en install-apps.sh ──────────────────────────────────────────────
APPS="$RAIZ/apps/install-apps.sh"
caso "install-apps.sh carga el catálogo" 1 "$(grep -c 'lib/apps-catalogo.sh"$' "$APPS")"
caso "install-apps.sh carga el menú" 1 "$(grep -c 'lib/apps-menu.sh"$' "$APPS")"
caso "install-apps.sh elige pantalla si hay TUI" 1 "$(grep -c 'apps_tui_disponible; then' "$APPS")"
caso "install-apps.sh cae a texto si no hay TUI" 1 "$(grep -c '^        apps_seleccionar_texto$' "$APPS")"
caso "install-apps.sh confirma por pantalla en modo TUI" 1 "$(grep -c 'apps_confirmar_tui ||' "$APPS")"
caso "install-apps.sh cancelar en pantalla no instala" 1 "$(grep -c 'Selección cancelada' "$APPS")"
caso "install-apps.sh ya no trae listas PKGS_ sueltas" 0 "$(grep -c '^PKGS_' "$APPS")"
caso "toda función post_<id> corresponde a un grupo" "" "$(for f in $(grep -o '^post_[a-z]*' "$APPS" | sort -u); do id="${f#post_}"; [[ " ${APPS_GRUPOS[*]} " == *" $id "* ]] || echo -n "$id "; done)"
caso "opción desconocida se rechaza (código 1)" 1 "$(bash "$APPS" --opcion-falsa > /dev/null 2>&1; echo $?)"
caso "el rechazo nombra la opción" 1 "$(bash "$APPS" --opcion-falsa 2>&1 | grep -c 'Opción desconocida: --opcion-falsa')"
caso "bash -n sin errores" 0 "$(bash -n "$APPS" "$RAIZ/lib/apps-menu.sh"; echo $?)"

echo "TOTAL: $TOTAL casos, $FALLOS fallos"
[[ "$FALLOS" -eq 0 ]]
