#!/usr/bin/env bash
# lib/pam-u2f.sh — funciones para poner pam_u2f (YubiKey) en los archivos de /etc/pam.d.
#
# Cómo queda un servicio (sudo, hyprlock, sddm): la línea de la llave va ANTES de la primera línea `auth`:
#   auth  sufficient  pam_u2f.so cue origin=... appid=...
# `sufficient` = si la llave está conectada y la tocas, entras; si no está, falla o no está registrada,
# PAM sigue con la contraseña de siempre. Por eso no hay riesgo de quedarse fuera.
#
# origin/appid se fijan a un valor propio porque pam_u2f usa por defecto `pam://$HOSTNAME`, y el hostname
# de esta laptop está vacío/cambia (la llave quedaría atada a un nombre que no se puede repetir).
# El MISMO valor se usa al registrar la llave (pamu2fcfg) y en la línea de PAM: si difieren, no autentica.

PAMU2F_ORIGEN="${PAMU2F_ORIGEN:-pam://cachyos-install}"

# Línea de PAM que se agrega.
pamu2f_linea() {
    printf 'auth        sufficient    pam_u2f.so cue origin=%s appid=%s\n' "$PAMU2F_ORIGEN" "$PAMU2F_ORIGEN"
}

# 0 si el archivo ya tiene una línea auth con pam_u2f.so (idempotencia).
pamu2f_configurado() {
    grep -Eq '^[[:space:]]*auth[[:space:]].*pam_u2f\.so' "$1"
}

# pamu2f_insertar ORIGEN DESTINO — escribe en DESTINO el contenido de ORIGEN con la línea de pam_u2f
# antes de la primera línea `auth`. Devuelve 1 si ORIGEN no tiene ninguna línea `auth` (no toca nada).
# Las líneas `-auth` (módulos opcionales) no cuentan.
pamu2f_insertar() {
    awk -v linea="$(pamu2f_linea)" '
        !hecho && /^[[:space:]]*auth[[:space:]]/ { print linea; hecho = 1 }
        { print }
        END { exit !hecho }
    ' "$1" > "$2"
}
