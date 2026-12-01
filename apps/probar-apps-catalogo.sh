#!/usr/bin/env bash
# Prueba de lib/apps-catalogo.sh: cada grupo y cada paquete del catálogo está completo y coherente.
# Uso, desde la raiz del repositorio:   bash apps/probar-apps-catalogo.sh
# Imprime PASS o FAIL por caso y, al final, TOTAL con la cuenta.
set -u
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAIZ="$(cd "$AQUI/.." && pwd)"
# shellcheck source=../lib/apps-catalogo.sh
source "$RAIZ/lib/apps-catalogo.sh"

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

# ── Cada grupo está completo ─────────────────────────────────────────────────
caso "hay 9 grupos" 9 "${#APPS_GRUPOS[@]}"
for g in "${APPS_GRUPOS[@]}"; do
    caso "[$g] tiene nombre" 1 "$([[ -n "${GRUPO_NOMBRE[$g]:-}" ]] && echo 1 || echo 0)"
    caso "[$g] tiene descripción" 1 "$([[ -n "${GRUPO_DESC[$g]:-}" ]] && echo 1 || echo 0)"
    caso "[$g] tiene paquetes" 1 "$([[ -n "${GRUPO_ITEMS[$g]:-}" ]] && echo 1 || echo 0)"
    sin_desc=""
    for p in ${GRUPO_ITEMS[$g]}; do [[ -n "${ITEM_DESC[$p]:-}" ]] || sin_desc+="$p "; done
    caso "[$g] todos sus paquetes tienen descripción" "" "$sin_desc"
    fuera=""
    for p in $(apps_items_por_defecto "$g"); do [[ " ${GRUPO_ITEMS[$g]} " == *" $p "* ]] || fuera+="$p "; done
    caso "[$g] los marcados por defecto pertenecen al grupo" "" "$fuera"
done

# ── Coherencia global ────────────────────────────────────────────────────────
todos="$(for g in "${APPS_GRUPOS[@]}"; do tr ' ' '\n' <<< "${GRUPO_ITEMS[$g]}"; done | sort)"
caso "ningún paquete se repite entre grupos" "" "$(uniq -d <<< "$todos")"
caso "no hay descripciones de paquetes que no estén en el catálogo" "" "$(comm -13 <(echo "$todos") <(printf '%s\n' "${!ITEM_DESC[@]}" | sort))"
caso "ids de grupo sin espacios ni mayúsculas" 0 "$(printf '%s\n' "${APPS_GRUPOS[@]}" | grep -c '[^a-z]')"
caso "ningún campo lleva comillas ni saltos (rompería whiptail)" 0 "$(for g in "${APPS_GRUPOS[@]}"; do echo "${GRUPO_NOMBRE[$g]}|${GRUPO_DESC[$g]}"; done | grep -c '["`$\\]')"

# ── No se perdió ningún paquete respecto al instalador anterior ──────────────
esperados="neovim lazygit github-cli rust llvm clang dotnet-runtime-9.0 ruby luarocks mise tree-sitter-cli python-poetry-core python-terminaltexteffects python-gobject mariadb-libs postgresql-libs libqalculate libyaml libsecret docker docker-buildx docker-compose lazydocker ufw-docker visual-studio-code-bin qemu-full virt-manager swtpm libreoffice-fresh evince xournalpp pinta gnome-calculator obsidian typora cups cups-browsed cups-filters cups-pdf system-config-printer dropbox megasync-bin nftables lynis nmap wireshark-qt tcpdump netcat socat bauh rpi-imager xorg-xhost firefox google-chrome brave-bin opera microsoft-edge-stable-bin"
faltan=""
for p in $esperados; do grep -qx "$p" <<< "$todos" || faltan+="$p "; done
caso "están todos los paquetes del instalador anterior" "" "$faltan"
caso "total de paquetes del catálogo" "$(wc -w <<< "$esperados")" "$(wc -l <<< "$todos")"
caso "navegadores: solo firefox por defecto" firefox "$(apps_items_por_defecto browsers)"
caso "dev: por defecto trae todos sus paquetes" "${GRUPO_ITEMS[dev]}" "$(apps_items_por_defecto dev)"

echo "TOTAL: $TOTAL casos, $FALLOS fallos"
[[ "$FALLOS" -eq 0 ]]
