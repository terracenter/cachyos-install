#!/usr/bin/env bash
# lib/pam-u2f.sh — funciones para poner pam_u2f (YubiKey) en los archivos de /etc/pam.d.
#
# La línea de la llave va ANTES de la primera línea `auth`. Hay dos modos:
#   sufficient  llave O contraseña: si la llave está y la tocas entras; si no, PAM sigue con la contraseña.
#               Es el modo de sudo y sddm: nunca te deja fuera.
#   required    llave Y contraseña: sin la llave conectada y tocada NO se entra, aunque la contraseña sea
#               correcta. Es el modo del bloqueo de pantalla (hyprlock). La entrada de rescate es el TTY
#               (Ctrl+Alt+F3), que usa el servicio `login` y no lleva la llave.
# Qué servicios van en `required` lo decide PAMU2F_REQUERIDOS (por defecto: hyprlock).
#
# origin/appid se fijan a un valor propio porque pam_u2f usa por defecto `pam://$HOSTNAME`, y el hostname
# de esta laptop está vacío/cambia (la llave quedaría atada a un nombre que no se puede repetir).
# El MISMO valor se usa al registrar la llave (pamu2fcfg) y en la línea de PAM: si difieren, no autentica.

PAMU2F_ORIGEN="${PAMU2F_ORIGEN:-pam://cachyos-install}"
PAMU2F_REQUERIDOS="${PAMU2F_REQUERIDOS-hyprlock}"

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

# pamu2f_tiene ARCHIVO — 0 si el archivo tiene alguna línea auth con pam_u2f.so, en cualquier modo.
pamu2f_tiene() {
    grep -Eq '^[[:space:]]*auth[[:space:]].*pam_u2f\.so' "$1"
}

# pamu2f_configurado ARCHIVO MODO — 0 si la línea de pam_u2f ya está en ese modo (idempotencia).
pamu2f_configurado() {
    grep -Eq "^[[:space:]]*auth[[:space:]]+$2[[:space:]]+pam_u2f\.so" "$1"
}

# pamu2f_insertar ORIGEN DESTINO MODO — escribe en DESTINO el contenido de ORIGEN con la línea de pam_u2f
# en ese modo, antes de la primera línea `auth`. Si ORIGEN ya traía una línea de pam_u2f (otro modo), se
# reemplaza: nunca queda duplicada. Devuelve 1 si ORIGEN no tiene ninguna otra línea `auth` (no toca nada).
# Las líneas `-auth` (módulos opcionales) no cuentan.
pamu2f_insertar() {
    awk -v linea="$(pamu2f_linea "$3")" '
        /^[[:space:]]*auth[[:space:]].*pam_u2f\.so/ { next }
        !hecho && /^[[:space:]]*auth[[:space:]]/ { print linea; hecho = 1 }
        { print }
        END { exit !hecho }
    ' "$1" > "$2"
}
