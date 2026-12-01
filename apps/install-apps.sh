#!/usr/bin/env bash
# ┌─────────────────────────────────────────────────────────────────────────────┐
# │ apps/install-apps.sh                                                        │
# │ Suite de Aplicaciones Opcionales (Desarrollo, QEMU, Ofimática, CUPS, Sync, RPi) │
# │ Los grupos y paquetes viven en lib/apps-catalogo.sh; el menú, en lib/apps-menu.sh │
# └─────────────────────────────────────────────────────────────────────────────┘
#
# Uso:  bash apps/install-apps.sh [--no-tui]
#   --no-tui   preguntas s/N una por una, sin menú de pantalla

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=../lib/paquetes.sh
source "$SCRIPT_DIR/../lib/paquetes.sh"
# shellcheck source=../lib/polkit.sh
source "$SCRIPT_DIR/../lib/polkit.sh"
# shellcheck source=../lib/apps-catalogo.sh
source "$SCRIPT_DIR/../lib/apps-catalogo.sh"
# shellcheck source=../lib/apps-menu.sh
source "$SCRIPT_DIR/../lib/apps-menu.sh"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

header() {
    echo -e "\n${BOLD}${BLUE}╔══════════════════════════════════════════════════════╗${NC}"
    printf "${BOLD}${BLUE}║  %-52s║${NC}\n" "$1"
    echo -e "${BOLD}${BLUE}╚══════════════════════════════════════════════════════╝${NC}"
}

step()  { echo -e "\n${BOLD}▶  $1${NC}"; }
ok()    { echo -e "   ${GREEN}✓  $1${NC}"; }
warn()  { echo -e "   ${YELLOW}⚠  $1${NC}"; }
info()  { echo -e "   ${CYAN}ℹ  $1${NC}"; }
die()   { echo -e "\n   ${RED}✗  $1${NC}\n" >&2; exit 1; }

confirm() {
    printf "\n${CYAN}   %s [s/N]: ${NC}" "$1"
    read -r _resp < /dev/tty || _resp=""
    [[ "$_resp" =~ ^[sS]$ ]]
}

# Instala con paru (oficiales y AUR) y completa el idioma del sistema (lib/paquetes.sh → lib/idioma.sh).
paru_install() {
    [[ $# -gt 0 ]] || return 0
    info "Instalando paquetes: $*"
    PKG_PARU_FLAGS=--skipreview pkg_install --aur "$@"
}

# ─── Acciones posteriores a la instalación (una función post_<grupo> por grupo) ───
# Reciben los paquetes realmente instalados del grupo. Actúan solo sobre lo que se eligió.

_elegido() { # paquete lista... → 0 si el paquete está en la lista
    local x="$1"
    shift
    [[ " $* " == *" $x "* ]]
}

post_dev() {
    if _elegido docker "$@"; then
        sudo systemctl enable --now docker.service 2>/dev/null || true
        sudo usermod -aG docker "$USER" 2>/dev/null || true
        ok "Docker activo; tu usuario queda en el grupo docker (vuelve a iniciar sesión)"
    fi
}

post_qemu() {
    sudo systemctl enable --now libvirtd.service 2>/dev/null || true
    sudo usermod -aG libvirt "$USER" 2>/dev/null || true
    ok "libvirtd configurado"
}

post_print() {
    if _elegido cups "$@"; then
        sudo systemctl enable --now cups.service 2>/dev/null || true
        sudo usermod -aG lp "$USER" 2>/dev/null || true
        ok "CUPS habilitado"
    fi
}

post_security() {
    if _elegido nftables "$@"; then
        sudo systemctl enable --now nftables.service 2>/dev/null || true
    fi
    if _elegido wireshark-qt "$@"; then
        sudo usermod -aG wireshark "$USER" 2>/dev/null || true
    fi
    local smng_path="/home/freddy/Workspace/Desarrollo/Security-Manager-NG"
    if [[ -d "$smng_path" ]]; then
        info "Security-Manager-NG detectado en $smng_path (en desarrollo activo)"
    else
        info "Security-Manager-NG se integrará cuando finalice su fase de desarrollo"
    fi
}

post_rpi() {
    # rpi-imager se eleva solo con pkexec y su política exige clave de administrador:
    # esta regla la autoriza únicamente para el usuario que instala, en su sesión local.
    polkit_permitir_accion com.raspberrypi.rpi-imager.run 49-rpi-imager.rules "$USER" \
        || warn "rpi-imager quedó instalado, pero sin la regla de polkit: pedirá clave al abrir"
}

# ─── Principal ────────────────────────────────────────────────────────────────

main() {
    local g usar_tui=true modo_tui=false
    local -a items

    case "${1:-}" in
        "") ;;
        --no-tui) usar_tui=false ;;
        *) die "Opción desconocida: $1 (usa --no-tui o ninguna)" ;;
    esac

    header "Suite de Aplicaciones Opcionales"

    [[ $EUID -ne 0 ]] || die "No ejecutes este script como root. Usa tu usuario normal."
    command -v paru &>/dev/null || die "paru no está disponible. Instala primero el escritorio."

    if $usar_tui && apps_tui_disponible; then
        modo_tui=true
        apps_seleccionar_tui || die "Selección cancelada: no se instaló nada."
    else
        if $usar_tui && [[ -t 0 && -t 1 ]]; then
            info "Menú de pantalla no disponible (falta whiptail: paquete libnewt); se usan preguntas s/N."
        fi
        apps_seleccionar_texto
    fi

    if [[ ${#APPS_SEL[@]} -eq 0 ]]; then
        info "No elegiste nada: no se instala ninguna aplicación."
        return 0
    fi

    if $modo_tui; then
        apps_confirmar_tui || die "Instalación de aplicaciones cancelada."
    else
        echo -e "\n${BOLD}Resumen de Selección:${NC}"
        for g in "${APPS_GRUPOS[@]}"; do
            if [[ -n "${APPS_SEL[$g]:-}" ]]; then info "✓ ${GRUPO_NOMBRE[$g]}: ${APPS_SEL[$g]}"; fi
        done
        if [[ -n "${APPS_SEL[rpi]:-}" ]]; then info "  (Raspberry Pi Imager lleva una regla de polkit para $USER)"; fi
        confirm "¿Proceder con la instalación de los paquetes seleccionados?" || die "Instalación de aplicaciones cancelada."
    fi

    step "Instalando paquetes seleccionados..."
    for g in "${APPS_GRUPOS[@]}"; do
        [[ -n "${APPS_SEL[$g]:-}" ]] || continue
        read -ra items <<< "${APPS_SEL[$g]}"
        step "Instalando ${GRUPO_NOMBRE[$g]}..."
        paru_install "${items[@]}"
        if declare -F "post_$g" > /dev/null; then
            "post_$g" "${items[@]}"
        fi
        ok "${GRUPO_NOMBRE[$g]} instalado"
    done

    ok "Suite de aplicaciones completada exitosamente."
}

main "$@"
