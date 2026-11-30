#!/bin/bash
# Login con YubiKey (pam_u2f): sudo, bloqueo de pantalla (hyprlock) y SDDM.
# Opcional: solo se instala si lo nombras (`bash hyprland/install-hyprland-apps.sh yubikey-login`).
# Qué hace, en orden:
#   1. Instala pam-u2f.
#   2. Registra tu llave (hay que TOCARLA cuando parpadee; hasta 3 intentos) en ~/.config/Yubico/u2f_keys. Sin registro NO toca PAM.
#   3. Agrega pam_u2f a los servicios de PAM, con copia previa (*.bak-cachyos-install). Dos modos:
#        sufficient (sudo):          llave O contraseña. Nunca te deja fuera.
#        required (hyprlock, sddm):  contraseña Y llave conectada y tocada (primero la contraseña, luego el toque). Sin la llave no se entra.
#                                    En sddm la contraseña se escribe siempre, así que el keyring se abre (con solo la llave quedaría cerrado).
#      Qué servicios van en required: PAMU2F_REQUERIDOS (por defecto "hyprlock sddm"; vacío = todos sufficient).
# Rescate si la llave se pierde o se daña (hyprlock, sddm): el TTY (Ctrl+Alt+F3) usa `login`, que no lleva la llave.
#   En el TTY: bash hyprland/rescate-yubikey.sh (restaura las copias y dice con qué tecla volver).
# Servicios por defecto: sudo hyprlock sddm. Para ir de uno en uno: YUBIKEY_LOGIN_SERVICIOS="sudo".
# Para revertir un servicio: sudo cp /etc/pam.d/<servicio>.bak-cachyos-install /etc/pam.d/<servicio>
# shellcheck source=lib/pam-u2f.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/pam-u2f.sh"

PAM_DIR="${YUBIKEY_LOGIN_PAM_DIR:-/etc/pam.d}"
read -r -a SERVICIOS_PAM <<< "${YUBIKEY_LOGIN_SERVICIOS:-sudo hyprlock sddm}"
AUTHFILE="${XDG_CONFIG_HOME:-$HOME/.config}/Yubico/u2f_keys"
USUARIO="${USER:-$(id -un)}"
INTENTOS="${YUBIKEY_LOGIN_INTENTOS:-3}"
RESCATE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/rescate-yubikey.sh"

step "Configurando el login con YubiKey (pam_u2f): ${SERVICIOS_PAM[*]}"

if ! pkg_install pam-u2f > /dev/null 2>&1; then
  warn "Falló la instalación de pam-u2f: no se toca PAM"
  return 1
fi

# ── Registro de la llave ─────────────────────────────────────────────────────
if grep -q "^${USUARIO}:" "$AUTHFILE" 2> /dev/null; then
  ok "La llave ya está registrada en $AUTHFILE"
else
  step "Registrando la YubiKey (conéctala; NO tiene huella: solo se toca el sensor)"
  registro=""
  for ((intento = 1; intento <= INTENTOS; intento++)); do
    echo "  >>> Intento $intento de $INTENTOS: cuando la luz de la llave PARPADEE, TÓCALA con el dedo (tienes unos segundos)."
    # Si hay terminal, se espera a que estés con la mano en la llave: el toque tiene límite de tiempo.
    if [[ -t 0 ]]; then read -r -p "  Presiona Enter y toca la llave cuando parpadee... "; fi
    registro="$(pamu2fcfg -u "$USUARIO" -o "$PAMU2F_ORIGEN" -i "$PAMU2F_ORIGEN")" && [[ -n "$registro" ]] && break
    registro=""
    warn "No se recibió el toque a tiempo."
  done
  if [[ -z "$registro" ]]; then
    warn "No se obtuvo registro de la llave tras $INTENTOS intentos (¿conectada y tocada cuando parpadea?). No se toca PAM."
    return 1
  fi
  mkdir -p "$(dirname "$AUTHFILE")"
  (umask 077 && printf '%s\n' "$registro" >> "$AUTHFILE")
  chmod 600 "$AUTHFILE"
  ok "Llave registrada en $AUTHFILE"
fi

# ── PAM ──────────────────────────────────────────────────────────────────────
for servicio in "${SERVICIOS_PAM[@]}"; do
  archivo="$PAM_DIR/$servicio"
  modo="$(pamu2f_modo "$servicio")"
  if [[ ! -f "$archivo" ]]; then
    warn "No existe $archivo: se omite $servicio"
    continue
  fi
  if pamu2f_configurado "$archivo" "$modo"; then
    ok "$servicio ya tiene pam_u2f ($modo)"
    continue
  fi
  if pamu2f_tiene "$archivo"; then
    step "$servicio: cambiando pam_u2f al modo $modo"
  fi
  nuevo="$(mktemp)"
  if ! pamu2f_insertar "$archivo" "$nuevo" "$modo"; then
    warn "$archivo no tiene ninguna línea auth: se omite $servicio"
    rm -f "$nuevo"
    continue
  fi
  # La copia se hace una sola vez: si ya existe se conserva la original.
  [[ -e "$archivo.bak-cachyos-install" ]] || sudo cp -p "$archivo" "$archivo.bak-cachyos-install"
  sudo install -m 644 "$nuevo" "$archivo"
  rm -f "$nuevo"
  if pamu2f_configurado "$archivo" "$modo"; then
    ok "$servicio: pam_u2f en modo $modo (copia en $archivo.bak-cachyos-install)"
    if [[ "$modo" == required ]]; then
      warn "$servicio exige la llave conectada Y tocada. Si la pierdes: TTY (Ctrl+Alt+F3), entra con tu contraseña y corre: bash $RESCATE"
    fi
  else
    warn "$servicio: no se pudo comprobar pam_u2f ($modo) en $archivo"
  fi
done

ok "Login con YubiKey configurado. Prueba: sudo -k && sudo true (conectada, te pide tocarla)"
