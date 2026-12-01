#!/usr/bin/env bash
# lib/polkit.sh — reglas de polkit para que una aplicación instalada abra sin pedir clave.
#
# Uso:  polkit_permitir_accion <id-de-accion> <nombre-de-archivo.rules> [usuario]
#
# Crea /etc/polkit-1/rules.d/<archivo> con una regla que autoriza SOLO esa acción, SOLO al
# usuario indicado (por defecto, quien ejecuta el instalador) y SOLO desde su sesión local y
# activa. No toca el resto de las acciones ni al grupo wheel. Es idempotente: si la regla ya
# está idéntica no escribe nada. Al terminar comprueba con `pkcheck` que polkit autoriza la
# acción sin pedir clave.
#
# Variables para pruebas:
#   POLKIT_RULES_DIR  carpeta de reglas (por defecto /etc/polkit-1/rules.d)
#   POLKIT_SUDO       prefijo de elevación (por defecto "sudo"; vacío = sin elevar)
# Requiere que el script que la carga defina ok, warn e info.
#
# Para revertir: sudo rm /etc/polkit-1/rules.d/<archivo>

polkit_permitir_accion() {
    local accion="${1:-}" archivo="${2:-}" usuario="${3:-${USER:-$(id -un)}}"
    local dir="${POLKIT_RULES_DIR:-/etc/polkit-1/rules.d}"
    local -a elevar=()
    if [[ -n "${POLKIT_SUDO-sudo}" ]]; then
        # shellcheck disable=SC2206 # el prefijo puede llevar argumentos
        elevar=(${POLKIT_SUDO-sudo})
    fi

    [[ "$accion" =~ ^[a-zA-Z0-9._-]+$ ]] || { warn "polkit: identificador de acción inválido: '$accion'"; return 1; }
    [[ "$archivo" =~ ^[a-zA-Z0-9._-]+\.rules$ ]] || { warn "polkit: nombre de archivo inválido: '$archivo'"; return 1; }
    [[ "$usuario" =~ ^[a-z_][a-z0-9_-]*$ && "$usuario" != root ]] || { warn "polkit: usuario inválido para la regla: '$usuario'"; return 1; }

    local regla="$dir/$archivo"
    local texto
    texto="// Generado por cachyos-install. Autoriza solo la acción $accion al usuario $usuario (sesión local y activa).
polkit.addRule(function(action, subject) {
    if (action.id == \"$accion\" &&
        subject.user == \"$usuario\" &&
        subject.local && subject.active) {
        return polkit.Result.YES;
    }
});"

    if [[ "$("${elevar[@]}" cat "$regla" 2> /dev/null)" == "$texto" ]]; then
        ok "La regla de polkit ya está en $regla"
    else
        local nuevo
        nuevo="$(mktemp)" || return 1
        printf '%s\n' "$texto" > "$nuevo"
        "${elevar[@]}" install -m 644 "$nuevo" "$regla" || { rm -f "$nuevo"; warn "No se pudo escribir $regla"; return 1; }
        rm -f "$nuevo"
        if [[ "$("${elevar[@]}" cat "$regla" 2> /dev/null)" == "$texto" ]]; then
            ok "Regla de polkit instalada en $regla"
        else
            warn "No se pudo comprobar la regla en $regla"
            return 1
        fi
    fi

    # Comprobación real: polkit debe autorizar la acción sin pedir interacción.
    if [[ "$dir" != /etc/polkit-1/rules.d ]] || ! command -v pkcheck &> /dev/null; then
        return 0
    fi
    sleep 1 # polkitd recarga la carpeta de reglas por su cuenta
    if pkcheck --action-id "$accion" --process "$$" &> /dev/null; then
        ok "polkit autoriza $accion sin pedir clave a $usuario"
    else
        warn "polkit aún pide autenticación para $accion; cierra y abre sesión, o corre: pkcheck --action-id $accion --process \$\$"
        return 1
    fi
}
