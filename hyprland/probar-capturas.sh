#!/usr/bin/env bash
# Prueba de las capturas y grabaciones de pantalla de Hyprland (#51).
# Estática: no abre ventanas ni captura nada. Uso, desde la raíz del repositorio: bash hyprland/probar-capturas.sh
# Imprime PASS o FAIL por caso y, al final, TOTAL con la cuenta.
set -u
export LC_ALL=C.UTF-8
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="$AQUI/themes/bin"
CORE="$AQUI/install/basico/core.sh"
APPS="$AQUI/install/apps"
HOTKEYS="$AQUI/install/basico/hotkeys.sh"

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

# Paquetes que instala la base (el arreglo packages=( … ) de core.sh).
base=$(awk '/^packages=\(/{d=1;next} d&&/^\)/{d=0} d{print $1}' "$CORE")
caso "core.sh declara su lista de paquetes" "1" "$([[ -n "$base" ]] && echo 1 || echo 0)"

# ── Todo programa que usan los scripts de captura lo instala la base ─────────
# binario → paquete que lo trae
declare -A PAQUETE=(
    [grim]=grim [slurp]=slurp [satty]=satty [wl-copy]=wl-clipboard
    [notify-send]=libnotify [jq]=jq [hyprctl]=hyprland
    [gpu-screen-recorder]=gpu-screen-recorder
)
faltan=""
for script in "$BIN"/screenshot-*.sh "$BIN"/screenrecord*.sh; do
    [[ -f "$script" ]] || continue
    for bin in "${!PAQUETE[@]}"; do
        # el programa aparece como comando (inicio de línea o tras | ( & ;), no como texto
        if grep -qE "(^|[|(&;] *)$bin( |\$)" "$script" && ! grep -qx "${PAQUETE[$bin]}" <<<"$base"; then
            faltan+="$(basename "$script"):$bin(${PAQUETE[$bin]}) "
        fi
    done
done
caso "la base instala todos los programas que usan los scripts de captura" "" "$faltan"

# ── Un solo dueño: la base; el instalador de apps no repite grim, slurp ni satty ─
repetidos=$(grep -lwE 'grim|slurp|satty' "$APPS"/*.sh 2>/dev/null | tr '\n' ' ' || true)
caso "los instaladores de apps no instalan grim, slurp ni satty" "" "$repetidos"

# ── Cada atajo de captura apunta a un script que existe ─────────────────────
rotos=""
while IFS= read -r nombre; do
    [[ -f "$BIN/$nombre.sh" ]] || rotos+="$nombre "
done < <(grep -oE '\.local/bin/(screenshot|screenrecord)[a-z-]*' "$HOTKEYS" | sed 's|.*/||' | sort -u)
caso "cada atajo de captura apunta a un script de themes/bin" "" "$rotos"

echo "TOTAL $TOTAL casos, $FALLOS fallos"
((FALLOS == 0))
