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

echo "=== Rescate YubiKey"
for servicio in "${SERVICIOS[@]}"; do
    archivo="$PAM_DIR/$servicio"
    copia="$archivo.bak-cachyos-install"
    if [[ ! -e "$copia" ]]; then
        echo "  - $servicio: sin copia, no se toca"
        continue
    fi
    if cmp -s "$copia" "$archivo"; then
        echo "  - $servicio: ya estaba restaurado"
        continue
    fi
    if sudo cp -p "$copia" "$archivo" && cmp -s "$copia" "$archivo"; then
        echo "  ✔ $servicio: restaurado"
        restaurados=$((restaurados + 1))
    else
        echo "  ✘ $servicio: NO se pudo restaurar"
        echo "    Corre a mano:"
        echo "    sudo cp -p \\"
        echo "      $copia \\"
        echo "      $archivo"
        fallos=$((fallos + 1))
    fi
done

# La sesión gráfica vive en una pantalla (VT) concreta; se busca para decirte con qué tecla volver.
# Los mensajes son cortos y con lo importante al principio: la consola de texto (TTY) corta las líneas largas.
vt=""
for id in $(loginctl list-sessions --no-legend 2> /dev/null | awk '{print $1}'); do
    tipo="$(loginctl show-session "$id" -p Type --value 2> /dev/null)"
    if [[ "$tipo" == wayland || "$tipo" == x11 ]]; then
        vt="$(loginctl show-session "$id" -p VTNr --value 2> /dev/null)"
        break
    fi
done
if [[ "$vt" =~ ^[1-9][0-9]*$ ]]; then
    echo "=== VUELVE con Ctrl+Alt+F$vt"
else
    echo "=== VUELVE con Ctrl+Alt+F1 (o F2)"
    echo "    No se halló la sesión gráfica"
fi
echo "    y escribe tu contraseña"
echo "=== Para exigir la llave:"
echo "    módulo yubikey-login"
((fallos == 0))
