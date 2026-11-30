#!/usr/bin/env bash
# lib/pam-u2f.sh — funciones para poner pam_u2f (YubiKey) en los archivos de /etc/pam.d.
#
# Hay dos modos, y la POSICIÓN de la línea depende del modo (PAM ejecuta las líneas en orden):
#   sufficient  llave O contraseña. La línea va ANTES de la primera línea `auth`: si la llave está y la
#               tocas, entras; si no, PAM sigue con la contraseña. Es el modo de sudo: nunca te deja fuera.
#   required    contraseña Y llave. La línea va DESPUÉS de la última línea `auth`: primero se pide la
#               contraseña (si falla, la pila de Arch se detiene ahí) y luego la llave; sin la llave conectada
#               y tocada NO se entra, aunque la contraseña sea correcta. Es el modo del bloqueo de pantalla
#               (hyprlock) y de SDDM. La entrada de rescate es el TTY (Ctrl+Alt+F3): usa `login`, que no lleva la llave.
#               Requiere que la pila anterior no termine en un `sufficient` (en hyprlock: include login).
#               En SDDM además conserva el keyring: la contraseña se escribe siempre, así que el keyring
#               (`-auth optional pam_gnome_keyring.so`, que queda DESPUÉS de la llave) la recibe y se abre.
# Qué servicios van en `required` lo decide PAMU2F_REQUERIDOS (por defecto: hyprlock sddm).
#
# origin/appid se fijan a un valor propio porque pam_u2f usa por defecto `pam://$HOSTNAME`, y el hostname
# de esta laptop está vacío/cambia (la llave quedaría atada a un nombre que no se puede repetir).
# El MISMO valor se usa al registrar la llave (pamu2fcfg) y en la línea de PAM: si difieren, no autentica.

PAMU2F_ORIGEN="${PAMU2F_ORIGEN:-pam://cachyos-install}"
PAMU2F_REQUERIDOS="${PAMU2F_REQUERIDOS-hyprlock sddm}"

# pamu2f_modo SERVICIO — imprime `required` o `sufficient` según PAMU2F_REQUERIDOS.
pamu2f_modo() {
    local s
    for s in $PAMU2F_REQUERIDOS; do
        [[ "$s" == "$1" ]] && { echo required; return; }
    done
    echo sufficient
}

# pamu2f_linea MODO — línea de PAM que se agrega.
pamu2f_linea() {
    printf 'auth        %s    pam_u2f.so cue origin=%s appid=%s\n' "$1" "$PAMU2F_ORIGEN" "$PAMU2F_ORIGEN"
}

# pamu2f_tiene ARCHIVO — 0 si el archivo tiene alguna línea auth con pam_u2f.so, en cualquier modo o posición.
pamu2f_tiene() {
    grep -Eq '^[[:space:]]*auth[[:space:]].*pam_u2f\.so' "$1"
}

# pamu2f_insertar ORIGEN DESTINO MODO — escribe en DESTINO el contenido de ORIGEN con la línea de pam_u2f
# en ese modo y en su posición (sufficient: antes de la primera `auth`; required: después de la última).
# Si ORIGEN ya traía una línea de pam_u2f (otro modo u otra posición) se reemplaza: nunca queda duplicada.
# Devuelve 1 si ORIGEN no tiene ninguna otra línea `auth` (no toca nada). Las líneas `-auth` no cuentan.
pamu2f_insertar() {
    awk -v linea="$(pamu2f_linea "$3")" -v modo="$3" '
        /^[[:space:]]*auth[[:space:]].*pam_u2f\.so/ { next }
        { l[++n] = $0 }
        /^[[:space:]]*auth[[:space:]]/ { if (!primera) primera = n; ultima = n }
        END {
            if (!primera) exit 1
            pos = (modo == "required") ? ultima + 1 : primera
            for (i = 1; i <= n; i++) { if (i == pos) print linea; print l[i] }
            if (pos > n) print linea
        }
    ' "$1" > "$2"
}

# pamu2f_configurado ARCHIVO MODO — 0 si el archivo YA está tal como lo dejaría pamu2f_insertar (mismo modo,
# misma posición, misma línea): es la idempotencia, y migra solo lo que quedó en otro modo o posición.
pamu2f_configurado() {
    pamu2f_insertar "$1" /dev/stdout "$2" 2> /dev/null | cmp -s - "$1"
}
