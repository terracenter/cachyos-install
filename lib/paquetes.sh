#!/usr/bin/env bash
# lib/paquetes.sh — punto único para instalar paquetes en los instaladores.
#
# Uso:  pkg_install paquete...          (repos oficiales, con sudo pacman)
#       pkg_install --aur paquete...    (paru; flags extra en PKG_PARU_FLAGS, p. ej. --skipreview)
#
# Instala con --needed y --noconfirm y, después, completa los paquetes de idioma de lo pedido
# según el locale que dejó el instalador base (lib/idioma.sh). Devuelve el resultado de la
# instalación principal: el idioma nunca hace fallar al instalador.

_PAQUETES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/idioma.sh
source "$_PAQUETES_DIR/idioma.sh"

pkg_install() {
    local aur=0 rc=0
    if [[ "${1:-}" == --aur ]]; then
        aur=1
        shift
    fi
    (($#)) || return 0
    if ((aur)); then
        # PKG_PARU_FLAGS se separa a propósito en palabras.
        # shellcheck disable=SC2086
        paru -S --needed --noconfirm ${PKG_PARU_FLAGS:-} "$@" || rc=$?
    else
        _idioma_sudo pacman -S --needed --noconfirm "$@" || rc=$?
    fi
    idioma_instalar_para "$@"
    return "$rc"
}
