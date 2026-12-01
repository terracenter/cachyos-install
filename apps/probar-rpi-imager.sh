#!/usr/bin/env bash
# Prueba de lib/polkit.sh (polkit_permitir_accion) y de la categoría rpi-imager de apps/install-apps.sh.
# Uso, desde la raiz del repositorio:   bash apps/probar-rpi-imager.sh
# La función corre real, con POLKIT_RULES_DIR temporal y POLKIT_SUDO vacío (no toca /etc ni pide clave).
# La autorización efectiva de polkit (pkcheck) solo se puede comprobar en el equipo real: ver el final.
# Imprime PASS o FAIL por caso y, al final, TOTAL con la cuenta.
set -u
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAIZ="$(cd "$AQUI/.." && pwd)"
DIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$DIR"' EXIT

ok() { :; }
warn() { echo "WARN: $*" >> "$DIR/avisos"; }
info() { :; }
# shellcheck source=../lib/polkit.sh
source "$RAIZ/lib/polkit.sh"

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

export POLKIT_RULES_DIR="$DIR/rules.d" POLKIT_SUDO=""
mkdir -p "$POLKIT_RULES_DIR"
ACCION=com.raspberrypi.rpi-imager.run
REGLA="$POLKIT_RULES_DIR/49-rpi-imager.rules"

# ── Creación ─────────────────────────────────────────────────────────────────
polkit_permitir_accion "$ACCION" 49-rpi-imager.rules freddy
caso "crea la regla (código 0)" 0 "$?"
caso "la regla existe" 1 "$([[ -f "$REGLA" ]] && echo 1 || echo 0)"
caso "permisos 644" 644 "$(stat -c %a "$REGLA")"
caso "nombra la acción exacta" 1 "$(grep -c "action.id == \"$ACCION\"" "$REGLA")"
caso "nombra al usuario exacto" 1 "$(grep -c 'subject.user == "freddy"' "$REGLA")"
caso "exige sesión local y activa" 1 "$(grep -c 'subject.local && subject.active' "$REGLA")"
caso "autoriza con un solo YES" 1 "$(grep -c 'polkit.Result.YES' "$REGLA")"
caso "no menciona el grupo wheel (no es regla de grupo)" 0 "$(grep -c 'wheel\|isInGroup' "$REGLA")"
caso "no usa addAdminRule (no cambia quién es admin)" 0 "$(grep -c 'addAdminRule' "$REGLA")"
caso "llaves y paréntesis balanceados" "$(tr -cd '{' < "$REGLA" | wc -c)/$(tr -cd '(' < "$REGLA" | wc -c)" "$(tr -cd '}' < "$REGLA" | wc -c)/$(tr -cd ')' < "$REGLA" | wc -c)"

# ── Idempotencia ─────────────────────────────────────────────────────────────
inodo1="$(stat -c '%i %Y' "$REGLA")"
sleep 1.1
polkit_permitir_accion "$ACCION" 49-rpi-imager.rules freddy
caso "segunda corrida: código 0" 0 "$?"
caso "segunda corrida: no reescribe el archivo" "$inodo1" "$(stat -c '%i %Y' "$REGLA")"

# ── Reparación de una regla distinta ─────────────────────────────────────────
echo "// basura" > "$REGLA"
polkit_permitir_accion "$ACCION" 49-rpi-imager.rules freddy
caso "regla distinta: se corrige" 1 "$(grep -c 'subject.user == "freddy"' "$REGLA")"

# ── Otro usuario: la regla sale con ese usuario, no con uno fijo ─────────────
polkit_permitir_accion "$ACCION" 49-otro.rules maria
caso "usuario distinto: lleva su nombre" 1 "$(grep -c 'subject.user == "maria"' "$POLKIT_RULES_DIR/49-otro.rules")"
caso "usuario distinto: no arrastra freddy" 0 "$(grep -c freddy "$POLKIT_RULES_DIR/49-otro.rules")"
USER=lucia polkit_permitir_accion "$ACCION" 49-env.rules
caso "sin 3er argumento usa \$USER" 1 "$(grep -c 'subject.user == "lucia"' "$POLKIT_RULES_DIR/49-env.rules")"

# ── Entradas peligrosas: se rechazan y no escriben nada ──────────────────────
rm -f "$POLKIT_RULES_DIR"/*
rechaza() { # descripcion accion archivo usuario
    polkit_permitir_accion "$2" "$3" "$4" 2> /dev/null
    local rc=$?
    caso "rechaza $1 (código 1)" 1 "$rc"
    caso "rechaza $1 (no escribe)" 0 "$(find "$POLKIT_RULES_DIR" -type f | wc -l)"
}
rechaza "usuario root" "$ACCION" 49-x.rules root
rechaza "usuario con comillas" "$ACCION" 49-x.rules 'a"||true||"'
rechaza "usuario con espacio" "$ACCION" 49-x.rules 'a b'
rechaza "usuario vacío con mayúsculas" "$ACCION" 49-x.rules 'Freddy'
rechaza "acción con comillas" 'x"||true||"' 49-x.rules freddy
rechaza "acción vacía" "" 49-x.rules freddy
rechaza "archivo sin .rules" "$ACCION" 49-x.conf freddy
rechaza "archivo con ruta" "$ACCION" ../49-x.rules freddy

# ── Instalador: el grupo rpi está cableado (catálogo + install-apps.sh) ──────
APPS="$RAIZ/apps/install-apps.sh"
CAT="$RAIZ/lib/apps-catalogo.sh"
caso "el catálogo trae rpi-imager en el grupo rpi" 1 "$(grep -c '^GRUPO_ITEMS\[rpi\]="rpi-imager xorg-xhost"$' "$CAT")"
caso "el grupo rpi está en APPS_GRUPOS" 1 "$(grep -c '^APPS_GRUPOS=(.* rpi .*)$' "$CAT")"
caso "el grupo avisa que abre sin pedir clave" 1 "$(grep -c '^GRUPO_DESC\[rpi\]=.*sin pedir clave' "$CAT")"
caso "install-apps.sh instala con paru_install por grupo" 1 "$(grep -c 'paru_install "${items\[@\]}"' "$APPS")"
caso "post_rpi pide la regla para \$USER y la acción real" 1 "$(grep -c 'polkit_permitir_accion com.raspberrypi.rpi-imager.run 49-rpi-imager.rules "\$USER"' "$APPS")"
caso "install-apps.sh carga lib/polkit.sh" 1 "$(grep -c 'lib/polkit.sh"$' "$APPS")"
caso "la acción coincide con la política del paquete" "$ACCION" "$(grep -o 'com.raspberrypi.rpi-imager.run' "$APPS" | head -1)"

echo "TOTAL: $TOTAL casos, $FALLOS fallos"
echo "Falta (solo en el equipo real): pkcheck --action-id $ACCION --process \$\$   # debe terminar en 0 sin pedir clave"
[[ "$FALLOS" -eq 0 ]]
