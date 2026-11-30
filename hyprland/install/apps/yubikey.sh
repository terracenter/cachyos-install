#!/bin/bash
# YubiKey 4/5 (OTP + FIDO2/U2F + CCID/smartcard) y Yubico Authenticator.
# Qué deja funcionando:
#   - pcscd (smartcard): lo necesitan Yubico Authenticator, ykman (OATH/PIV/OpenPGP) y NFC. Se activa
#     por socket: arranca solo cuando una aplicación pide hablar con la llave.
#   - ccid: el controlador que permite a pcscd leer la YubiKey como lector de tarjetas.
#   - libfido2: FIDO2/U2F (el navegador y ssh-keygen -t ed25519-sk la usan sin más).
#   - yubikey-manager: `ykman`, la herramienta de línea de comandos (ykman info, ykman list).
#   - yubikey-personalization: la regla udev 69-yubikey.rules (interfaz OTP) y ykpersonalize.
#   - yubico-authenticator-bin (AUR): la aplicación gráfica con los códigos TOTP.
# El permiso de FIDO/U2F sobre /dev/hidraw* lo da systemd (60-fido-id.rules, uaccess): no hace falta regla extra.
step "Instalando YubiKey (pcscd, ccid, libfido2, ykman) y Yubico Authenticator..."

pkg_install pcsclite ccid libfido2 yubikey-manager yubikey-personalization > /dev/null 2>&1 || warn "Falló la instalación de los paquetes de la YubiKey"

# Authenticator no está en los repositorios oficiales: viene del AUR (misma versión que el tarball de Yubico).
pkg_install --aur yubico-authenticator-bin > /dev/null 2>&1 || warn "Falló yubico-authenticator-bin (AUR)"

# Sin pcscd.socket activo Authenticator abre pero no ve la llave.
if sudo systemctl enable --now pcscd.socket > /dev/null 2>&1; then
  ok "pcscd.socket activo (smartcard para Authenticator y ykman)"
else
  warn "No se pudo activar pcscd.socket: Yubico Authenticator no verá la llave"
fi

# Una copia instalada a mano (tarball de Yubico) duplicaría el lanzador y no se actualiza con pacman.
if [[ -d "$HOME/.local/share/com.yubico.yubioath" ]]; then
  warn "Hay una copia manual de Yubico Authenticator en ~/.local/share/com.yubico.yubioath; bórrala con: rm -r ~/.local/share/com.yubico.yubioath (y su .desktop en ~/.local/share/applications si existe). Las credenciales viven en la llave, no ahí."
fi

# Authenticator guarda la contraseña OATH (opcional) en el Secret Service; sin proveedor no la recuerda.
if ! pacman -Qq gnome-keyring > /dev/null 2>&1 && ! pacman -Qq keepassxc > /dev/null 2>&1; then
  warn "Sin Secret Service (gnome-keyring o keepassxc): Authenticator no recordará la contraseña OATH si la configuras"
fi

ok "YubiKey lista: comprueba con 'ykman info' y abre Yubico Authenticator"
