#!/bin/bash
# Instalador de Aplicaciones para Hyprland (CachyOS)
# Estructura modular inspirada en Omarchy

set -e

CACHY_INSTALL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export CACHY_INSTALL
export CACHY_LOG="$CACHY_INSTALL/install-hyprland-apps.log"

# Los modulos de apps usan step/ok/warn (helpers) y pkg_install (paquete + su paquete de idioma).
# shellcheck source=install/basico/helpers.sh
source "$CACHY_INSTALL/install/basico/helpers.sh"
# shellcheck source=../lib/paquetes.sh
source "$CACHY_INSTALL/../lib/paquetes.sh"

run_logged() {
  local script_path="$1"
  if [[ ! -f "$script_path" ]]; then
    echo "ERROR: Módulo de app no encontrado: $script_path" | tee -a "$CACHY_LOG"
    exit 1
  fi
  echo "==> Instalando paquete de apps: $(basename "$script_path")" | tee -a "$CACHY_LOG"
  # shellcheck source=/dev/null
  source "$script_path" 2>&1 | tee -a "$CACHY_LOG"
  if (( PIPESTATUS[0] != 0 )); then
    echo "ERROR: Falló la instalación del módulo $(basename "$script_path")" | tee -a "$CACHY_LOG"
    exit 1
  fi
}

# Módulos de apps. Los base se instalan siempre que no pidas otros; los opcionales solo si los nombras.
MODULOS_BASE=(terminal-neovim shell-tools dev-tools ia navegadores guis vms-pdfs)
MODULOS_OPCIONALES=(gaming yubikey yubikey-login yubikey-bloqueo)

uso() {
  cat << USO
Uso: bash hyprland/install-hyprland-apps.sh [módulo ...]
  Sin argumentos instala los módulos base: ${MODULOS_BASE[*]}
  Con nombres instala solo esos módulos (base u opcionales), en el orden que los escribas.
  Opcionales (solo se instalan si los nombras): ${MODULOS_OPCIONALES[*]}
  Ejemplos:
    bash hyprland/install-hyprland-apps.sh yubikey
    bash hyprland/install-hyprland-apps.sh dev-tools yubikey
    bash hyprland/install-hyprland-apps.sh yubikey yubikey-login yubikey-bloqueo
USO
}

es_modulo() {
  local m
  for m in "${MODULOS_BASE[@]}" "${MODULOS_OPCIONALES[@]}"; do
    [[ "$1" == "$m" ]] && return 0
  done
  return 1
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  uso
  exit 0
fi

SELECCION=("$@")
(( ${#SELECCION[@]} > 0 )) || SELECCION=("${MODULOS_BASE[@]}")

# Se valida todo antes de instalar nada: un nombre mal escrito no debe dejar la instalación a medias.
for m in "${SELECCION[@]}"; do
  if ! es_modulo "$m"; then
    echo "ERROR: módulo desconocido: $m" >&2
    uso >&2
    exit 2
  fi
done

echo "Iniciando instalación de aplicaciones secundarias: ${SELECCION[*]}" | tee -a "$CACHY_LOG"

for m in "${SELECCION[@]}"; do
  run_logged "$CACHY_INSTALL/install/apps/$m.sh"
done

echo "Instalación de aplicaciones completada con éxito." | tee -a "$CACHY_LOG"
