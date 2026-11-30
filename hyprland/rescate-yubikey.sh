#!/usr/bin/env bash
# Rescate de la YubiKey: devuelve el bloqueo de pantalla (hyprlock) y SDDM a como estaban ANTES de exigir la llave.
# Úsalo cuando perdiste la llave, se dañó o no está a mano. Después de correrlo entras solo con la contraseña.
#
# Cómo se llega aquí si estás bloqueado (la llave NO se pide en el TTY):
#   1. Ctrl+Alt+F3 (pantalla de texto) → escribe tu usuario y tu contraseña.
#   2. bash ~/cachyos-install/hyprland/rescate-yubikey.sh     (pide tu contraseña de sudo)
#   3. Vuelve a la pantalla bloqueada con la tecla F que el script te indique al final (normalmente Ctrl+Alt+F1)
#      y escribe solo tu contraseña.
# Para volver a exigir la llave: bash hyprland/install-hyprland-apps.sh yubikey-login
#
# Qué hace: por cada servicio copia /etc/pam.d/<servicio>.bak-cachyos-install sobre /etc/pam.d/<servicio>.
# Si no hay copia, o el servicio ya estaba restaurado, lo dice y sigue. No toca sudo (sudo acepta llave O contraseña).
# Variables (para pruebas): YUBIKEY_LOGIN_PAM_DIR (por defecto /etc/pam.d) y YUBIKEY_RESCATE_SERVICIOS (por defecto "hyprlock sddm").
set -u

PAM_DIR="${YUBIKEY_LOGIN_PAM_DIR:-/etc/pam.d}"
read -r -a SERVICIOS <<< "${YUBIKEY_RESCATE_SERVICIOS:-hyprlock sddm}"
restaurados=0
fallos=0

echo "=== Rescate de la YubiKey: ${SERVICIOS[*]}"
for servicio in "${SERVICIOS[@]}"; do
    archivo="$PAM_DIR/$servicio"
    copia="$archivo.bak-cachyos-install"
    if [[ ! -e "$copia" ]]; then
        echo "  - $servicio: no hay copia ($copia). No se toca."
        continue
    fi
    if cmp -s "$copia" "$archivo"; then
        echo "  - $servicio: ya estaba restaurado."
        continue
    fi
    if sudo cp -p "$copia" "$archivo" && cmp -s "$copia" "$archivo"; then
        echo "  ✔ $servicio: restaurado desde la copia."
        restaurados=$((restaurados + 1))
    else
        echo "  ✘ $servicio: NO se pudo restaurar. Corre a mano: sudo cp $copia $archivo"
        fallos=$((fallos + 1))
    fi
done

# La sesión gráfica vive en una pantalla (VT) concreta; se busca para decirte con qué tecla volver.
vt=""
for id in $(loginctl list-sessions --no-legend 2> /dev/null | awk '{print $1}'); do
    tipo="$(loginctl show-session "$id" -p Type --value 2> /dev/null)"
    if [[ "$tipo" == wayland || "$tipo" == x11 ]]; then
        vt="$(loginctl show-session "$id" -p VTNr --value 2> /dev/null)"
        break
    fi
done
if [[ "$vt" =~ ^[1-9][0-9]*$ ]]; then
    echo "=== Tu sesión gráfica está en la pantalla $vt: vuelve con Ctrl+Alt+F$vt y escribe solo tu contraseña."
else
    echo "=== No se encontró la sesión gráfica: prueba Ctrl+Alt+F1 (o F2) y escribe solo tu contraseña."
fi
echo "=== Para volver a exigir la llave: bash hyprland/install-hyprland-apps.sh yubikey-login"
((fallos == 0))
