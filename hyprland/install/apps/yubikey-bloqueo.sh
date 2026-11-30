#!/bin/bash
# Bloqueo de pantalla al sacar la YubiKey.
# Opcional: solo se instala si lo nombras (`bash hyprland/install-hyprland-apps.sh yubikey-bloqueo`).
# Qué hace: crea una regla de udev que, cuando el sistema detecta que se SACÓ una YubiKey (fabricante 1050),
# ejecuta `loginctl lock-sessions`. hypridle recibe esa orden y lanza hyprlock (lock_cmd), igual que el
# bloqueo por tiempo de inactividad. No toca PAM ni la configuración de hypridle.
# Dato verificado en le-fibex (udevadm monitor): al sacar la llave llega UN evento `remove` del tipo
# usb_device con PRODUCT=1050/407/574. ID_VENDOR_ID/ID_MODEL_ID solo existen al conectar, no al sacar:
# por eso la regla busca en PRODUCT, que sí viaja en el evento de retiro.
# Si la llave se saca con la sesión ya bloqueada, no pasa nada (hyprlock sigue donde estaba).
# Para revertir: sudo rm /etc/udev/rules.d/90-yubikey-bloqueo.rules && sudo udevadm control --reload
RULES_DIR="${YUBIKEY_BLOQUEO_RULES_DIR:-/etc/udev/rules.d}"
REGLA="$RULES_DIR/90-yubikey-bloqueo.rules"
REGLA_TEXTO='# Generado por cachyos-install (yubikey-bloqueo). Al sacar una YubiKey (fabricante 1050) se bloquea la sesión.
ACTION=="remove", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ENV{PRODUCT}=="1050/*", RUN+="/usr/bin/loginctl lock-sessions"'

step "Configurando el bloqueo de pantalla al sacar la YubiKey"

if [[ "$(cat "$REGLA" 2> /dev/null)" == "$REGLA_TEXTO" ]]; then
  ok "La regla ya está en $REGLA"
  return 0
fi

nuevo="$(mktemp)"
printf '%s\n' "$REGLA_TEXTO" > "$nuevo"
sudo install -m 644 "$nuevo" "$REGLA"
rm -f "$nuevo"
sudo udevadm control --reload

if [[ "$(cat "$REGLA" 2> /dev/null)" == "$REGLA_TEXTO" ]]; then
  ok "Regla instalada en $REGLA: al sacar la YubiKey se bloquea la pantalla"
else
  warn "No se pudo comprobar la regla en $REGLA"
  return 1
fi
