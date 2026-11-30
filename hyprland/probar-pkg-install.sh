#!/usr/bin/env bash
# Prueba de que los módulos de apps de Hyprland y apps/install-apps.sh instalan por pkg_install
# (paquete + su paquete de idioma). Uso, desde la raíz del repositorio: bash hyprland/probar-pkg-install.sh
# Los módulos reales se cargan con `source`; solo se simulan sudo, pacman, paru, systemctl, lspci y groups.
# Imprime PASS o FAIL por caso y, al final, TOTAL con la cuenta.
set -u
export LC_ALL=C.UTF-8
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAIZ="$(cd "$AQUI/.." && pwd)"
DIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$DIR"' EXIT
LOG="$DIR/log"
HOME="$DIR/home"
mkdir -p "$HOME"

# ── Caso estático: no queda ninguna instalación directa en los módulos ───────
TOTAL=0
FALLOS=0
caso() { # nombre esperado obtenido
    TOTAL=$((TOTAL + 1))
    if [[ "$2" == "$3" ]]; then
        echo "PASS $1"
    else
        FALLOS=$((FALLOS + 1))
        echo "FAIL $1"
        echo "     esperado: $(printf '%s' "$2" | tr '\n' ' ')"
        echo "     obtenido: $(printf '%s' "$3" | tr '\n' ' ')"
    fi
}
# Módulos que instalan paquetes (firewall-nftable.sh no los instala el flujo; ver CHANGELOG).
MODULOS=(
    hyprland/install/basico/core.sh
    hyprland/install/configuracion/sddm.sh
    hyprland/install/configuracion/monitores.sh
    hyprland/install/configuracion/audio.sh
    hyprland/install/apps/guis.sh
    hyprland/install/apps/navegadores.sh
    hyprland/install/apps/shell-tools.sh
    hyprland/install/apps/gaming.sh
    hyprland/install/apps/vms-pdfs.sh
    hyprland/install/apps/dev-tools.sh
    hyprland/install/apps/terminal-neovim.sh
    hyprland/install/apps/yubikey.sh
    hyprland/install/apps/yubikey-login.sh
)
# yubikey-bloqueo no instala paquetes (solo una regla de udev): no entra en MODULOS, que exige pkg_install.
directas=""
for m in "${MODULOS[@]}"; do
    # una instalación directa es `pacman -S…` o `paru -S…` al inicio de línea o tras sudo (el -Sy de multilib no cuenta)
    if grep -Eq '^[[:space:]]*(sudo[[:space:]]+)?(pacman|paru|yay)[[:space:]]+-S([^y]|$)' "$RAIZ/$m"; then directas+="$m "; fi
done
caso "ningún módulo instala con pacman/paru directo" "" "$directas"
sin_lib=""
for m in "${MODULOS[@]}"; do
    grep -Eq 'pkg_install' "$RAIZ/$m" || sin_lib+="$m "
done
caso "todos los módulos usan pkg_install" "" "$sin_lib"
caso "install-hyprland-apps.sh carga helpers y la librería" "2" \
    "$(grep -cE '^source .*(helpers|paquetes)\.sh' "$RAIZ/hyprland/install-hyprland-apps.sh")"
caso "apps/install-apps.sh ya no tiene su propio paru -S" "0" "$(grep -cE '^[[:space:]]*paru -S' "$RAIZ/apps/install-apps.sh")"

# ── Lo simulado ──────────────────────────────────────────────────────────────
REPO=(
    firefox firefox-i18n-es-es libreoffice-fresh libreoffice-fresh-es hunspell hunspell-es_ve
    man-pages man-pages-es google-chrome zen-browser-bin ripgrep alacritty steam lutris
    github-cli neovim lazygit cups qemu-full evince evince-i18n-es
)
INSTALLED=()
sudo() { if [[ "$1" == pacman ]]; then "$@"; else echo "sudo $*" >> "$LOG"; fi; }
pacman() {
    echo "pacman $*" >> "$LOG"
    case "$1" in
        -Slq) printf '%s\n' "${REPO[@]}" ;;
        -Qq) ((${#INSTALLED[@]})) && printf '%s\n' "${INSTALLED[@]}"; return 0 ;;
        -S) local a; for a in "$@"; do [[ "$a" == -* || "$a" == -S ]] || INSTALLED+=("$a"); done ;;
    esac
    return 0
}
paru() {
    echo "paru $*" >> "$LOG"
    local a; for a in "$@"; do [[ "$a" == -* || "$a" == -S ]] || INSTALLED+=("$a"); done
    return 0
}
systemctl() { echo "systemctl $*" >> "$LOG"; }
lspci() { :; }
groups() { echo "gamemode"; }
export -f sudo pacman paru systemctl lspci groups 2> /dev/null

# shellcheck source=hyprland/install/basico/helpers.sh
source "$RAIZ/hyprland/install/basico/helpers.sh"
# shellcheck source=lib/paquetes.sh
source "$RAIZ/lib/paquetes.sh"
printf 'LANG=es_VE.UTF-8\n' > "$DIR/locale.conf"
export IDIOMA_LOCALE_CONF="$DIR/locale.conf"
# Usuario normal con paru instalado (lo que deja la base): se simula, así la prueba no depende del equipo ni de ser root.
_idioma_es_root() { return 1; }
_idioma_tiene_paru() { return 0; }

# Cada módulo se carga igual que install-hyprland-apps.sh: con `source`, dentro de una tubería.
for m in terminal-neovim shell-tools dev-tools navegadores guis vms-pdfs gaming yubikey; do
    : > "$LOG"
    INSTALLED=()
    # shellcheck disable=SC1090
    (source "$RAIZ/hyprland/install/apps/$m.sh") > "$DIR/salida-$m" 2>&1
    caso "apps/$m.sh: termina bien" 0 "$?"
    caso "apps/$m.sh: el instalador de paquetes se invocó con --needed" "ok" \
        "$(grep -Eq '^(pacman|paru) -S --needed --noconfirm' "$LOG" && echo ok || echo no)"
done

# YubiKey: paquetes de smartcard/FIDO, Authenticator desde el AUR, pcscd.socket y aviso de la copia manual
: > "$LOG"
INSTALLED=()
# shellcheck source=/dev/null
(source "$RAIZ/hyprland/install/apps/yubikey.sh") > "$DIR/salida-yubikey" 2>&1
caso "yubikey: paru instala smartcard, FIDO y ykman" \
    "paru -S --needed --noconfirm pcsclite ccid libfido2 yubikey-manager yubikey-personalization" \
    "$(grep -E '^paru .* pcsclite' "$LOG")"
caso "yubikey: Authenticator sale del AUR (yubico-authenticator-bin)" \
    "paru -S --needed --noconfirm yubico-authenticator-bin" "$(grep -E '^paru .* yubico-authenticator-bin' "$LOG")"
caso "yubikey: activa pcscd.socket (sin él Authenticator no ve la llave)" \
    "sudo systemctl enable --now pcscd.socket" "$(grep 'pcscd.socket' "$LOG")"
caso "yubikey: sin copia manual no avisa de ella" "0" "$(grep -c 'copia manual' "$DIR/salida-yubikey")"
mkdir -p "$HOME/.local/share/com.yubico.yubioath"
# shellcheck source=/dev/null
(source "$RAIZ/hyprland/install/apps/yubikey.sh") > "$DIR/salida-yubikey" 2>&1
caso "yubikey: con copia manual de Authenticator lo avisa" "1" "$(grep -c 'copia manual' "$DIR/salida-yubikey")"
rm -r "$HOME/.local/share/com.yubico.yubioath"

# YubiKey login (pam_u2f): se prueba contra una copia de /etc/pam.d con los archivos reales de le-fibex
# (sudo, hyprlock, sddm) y un pamu2fcfg simulado. sudo ejecuta de verdad (solo toca la copia temporal).
PAMD="$DIR/pam.d"
mkdir -p "$PAMD"
restaurar_pam() {
    printf '#%%PAM-1.0\nauth        include        system-auth\naccount        include        system-auth\nsession        include        system-auth\nsession        optional    pam_systemd.so class=none\n' > "$PAMD/sudo"
    printf '# PAM configuration file for hyprlock\n# the '"'"'login'"'"' configuration file (see /etc/pam.d/login)\n\nauth        include     login\n' > "$PAMD/hyprlock"
    printf '#%%PAM-1.0\n\nauth        include     system-login\n-auth       optional    pam_gnome_keyring.so\n-auth       optional    pam_kwallet5.so\n\naccount     include     system-login\n\nsession     optional    pam_keyinit.so          force revoke\n-session    optional    pam_gnome_keyring.so    auto_start\n' > "$PAMD/sddm"
    rm -f "$PAMD"/*.bak-cachyos-install "$HOME/.config/Yubico/u2f_keys"
}
pamu2fcfg() { echo "pamu2fcfg $*" >> "$LOG"; printf '%s:KEYHANDLE,PUBKEY,es256,+presence\n' "${USER:-prueba}"; }
export -f pamu2fcfg 2> /dev/null
sudo() { echo "sudo $*" >> "$LOG"; "$@"; }
export -f sudo 2> /dev/null
login() { (YUBIKEY_LOGIN_PAM_DIR="$PAMD" source "$RAIZ/hyprland/install/apps/yubikey-login.sh") > "$DIR/salida-login" 2>&1; }

USER=prueba
restaurar_pam; : > "$LOG"; INSTALLED=()
login
caso "yubikey-login: termina bien" "0" "$?"
caso "yubikey-login: instala pam-u2f" "1" "$(grep -c -E '^(pacman|paru) -S --needed --noconfirm pam-u2f' "$LOG")"
caso "yubikey-login: registra con el mismo origin/appid que usa PAM" \
    "pamu2fcfg -u prueba -o pam://cachyos-install -i pam://cachyos-install" "$(grep '^pamu2fcfg' "$LOG")"
caso "yubikey-login: u2f_keys con permisos 600" "600" "$(stat -c %a "$HOME/.config/Yubico/u2f_keys")"
caso "yubikey-login: u2f_keys guarda la llave del usuario" "1" "$(grep -c '^prueba:KEYHANDLE' "$HOME/.config/Yubico/u2f_keys")"
for s in sudo hyprlock sddm; do
    caso "yubikey-login: $s lleva pam_u2f una sola vez" "1" "$(grep -c 'pam_u2f.so' "$PAMD/$s")"
    caso "yubikey-login: $s tiene su copia .bak-cachyos-install" "1" "$([[ -e "$PAMD/$s.bak-cachyos-install" ]] && echo 1 || echo 0)"
    caso "yubikey-login: $s sigue con la contraseña (include) como respaldo" "1" \
        "$(grep -cE '^auth +include +(system-auth|login|system-login)$' "$PAMD/$s")"
done
caso "yubikey-login: en sudo la llave va antes del include (sufficient)" "auth        sufficient    pam_u2f.so cue origin=pam://cachyos-install appid=pam://cachyos-install" \
    "$(grep -B1 -m1 'include' "$PAMD/sudo" | head -1)"
caso "yubikey-login: sudo conserva el resto del archivo" "0" "$(diff <(grep -v pam_u2f "$PAMD/sudo") "$PAMD/sudo.bak-cachyos-install" > /dev/null; echo $?)"
caso "yubikey-login: sddm conserva las líneas -auth opcionales (keyring y kwallet) detrás de la llave" "2" "$(grep -c -E '^-auth       optional    pam_(gnome_keyring|kwallet5).so' "$PAMD/sddm")"
caso "yubikey-login: en sddm la llave va DESPUÉS de la contraseña y ANTES del keyring" "auth        include     system-login|auth        required    pam_u2f.so cue origin=pam://cachyos-install appid=pam://cachyos-install|-auth       optional    pam_gnome_keyring.so" \
    "$(grep -E '^-?auth' "$PAMD/sddm" | head -3 | paste -sd'|')"
caso "yubikey-login: en sudo la PRIMERA línea auth es la de la llave" "1" "$(awk '/^auth/ {print; exit}' "$PAMD/sudo" | grep -c 'pam_u2f.so')"
for s in hyprlock sddm; do
    caso "yubikey-login: en $s la ÚLTIMA línea auth (sin contar -auth) es la de la llave" "1" "$(grep '^auth' "$PAMD/$s" | tail -1 | grep -c 'pam_u2f.so')"
    caso "yubikey-login: $s lleva la llave en modo required" "1" "$(grep -c '^auth  *required  *pam_u2f.so' "$PAMD/$s")"
done
# Modo B: el bloqueo de pantalla y SDDM EXIGEN la llave (required); sudo la acepta como una vía más (sufficient)
caso "yubikey-login: hyprlock lleva la llave en modo required" "auth        required    pam_u2f.so cue origin=pam://cachyos-install appid=pam://cachyos-install" \
    "$(grep 'pam_u2f.so' "$PAMD/hyprlock")"
caso "yubikey-login: hyprlock pide la contraseña (include login) ANTES que la llave" "auth        include     login" \
    "$(grep -m1 '^auth' "$PAMD/hyprlock")"
caso "yubikey-login: sudo queda en sufficient" "1" "$(grep -c '^auth  *sufficient  *pam_u2f.so' "$PAMD/sudo")"
caso "yubikey-login: sudo no tiene required" "0" "$(grep -c 'required.*pam_u2f' "$PAMD/sudo")"
caso "yubikey-login: sddm no tiene sufficient (con solo la llave el keyring quedaría cerrado)" "0" "$(grep -c 'sufficient.*pam_u2f' "$PAMD/sddm")"
caso "yubikey-login: avisa del rescate por TTY en cada servicio que exige la llave (hyprlock y sddm)" "2" "$(grep -c 'Ctrl+Alt+F3' "$DIR/salida-login")"
caso "yubikey-login: el aviso de rescate nombra el script y ese script existe" "2 1" "$(grep -c 'bash .*/hyprland/rescate-yubikey.sh' "$DIR/salida-login") $([[ -f "$RAIZ/hyprland/rescate-yubikey.sh" ]] && echo 1 || echo 0)"

# Segunda corrida: idempotente (no duplica ni toca las copias ni vuelve a pedir la llave)
cp "$PAMD/sudo" "$DIR/sudo-1"
: > "$LOG"
login
caso "yubikey-login: segunda corrida termina bien" "0" "$?"
caso "yubikey-login: segunda corrida no cambia sudo" "0" "$(cmp -s "$PAMD/sudo" "$DIR/sudo-1"; echo $?)"
caso "yubikey-login: segunda corrida no vuelve a registrar la llave" "0" "$(grep -c '^pamu2fcfg' "$LOG")"
caso "yubikey-login: segunda corrida no sobrescribe la copia original" "0" "$(grep -c pam_u2f "$PAMD/sudo.bak-cachyos-install")"
caso "yubikey-login: segunda corrida no hace sudo install" "0" "$(grep -c '^sudo install' "$LOG")"

caso "yubikey-login: segunda corrida no cambia hyprlock (required)" "1" "$(grep -c '^auth  *required  *pam_u2f.so' "$PAMD/hyprlock")"

# Migración: hyprlock ya configurado por versiones anteriores (llave en sufficient, o en required pero ANTES
# de la contraseña, que pedía el toque primero) pasa a required DESPUÉS de la contraseña, sin duplicar
cp "$PAMD/hyprlock.bak-cachyos-install" "$DIR/hyprlock-original"
LLAVE_U2F='pam_u2f.so cue origin=pam://cachyos-install appid=pam://cachyos-install'
for previo in sufficient required; do
    printf '# PAM configuration file for hyprlock\n\nauth        %s    %s\nauth        include     login\n' "$previo" "$LLAVE_U2F" > "$PAMD/hyprlock"
    : > "$LOG"
    login
    caso "yubikey-login: migra hyprlock de $previo (llave primero) a required (llave al final)" "1 0 1" \
        "$(grep -c '^auth  *required  *pam_u2f.so' "$PAMD/hyprlock") $(grep -c '^auth  *sufficient  *pam_u2f.so' "$PAMD/hyprlock") $(grep '^auth' "$PAMD/hyprlock" | tail -1 | grep -c pam_u2f.so)"
    caso "yubikey-login: la migración desde $previo deja una sola línea pam_u2f" "1" "$(grep -c 'pam_u2f.so' "$PAMD/hyprlock")"
    caso "yubikey-login: la migración desde $previo conserva la copia original" "0" "$(cmp -s "$PAMD/hyprlock.bak-cachyos-install" "$DIR/hyprlock-original"; echo $?)"
    caso "yubikey-login: la migración desde $previo avisa del cambio" "1" "$(grep -c 'cambiando pam_u2f al modo required' "$DIR/salida-login")"
done

# Migración de sddm: si estuvo en sufficient pasa a required y la llave queda detrás de la contraseña
printf '#%%PAM-1.0\n\nauth        sufficient    %s\nauth        include     system-login\n-auth       optional    pam_gnome_keyring.so\n' "$LLAVE_U2F" > "$PAMD/sddm"
login
caso "yubikey-login: migra sddm de sufficient (llave primero) a required (llave tras la contraseña)" "1 0 1" \
    "$(grep -c '^auth  *required  *pam_u2f.so' "$PAMD/sddm") $(grep -c '^auth  *sufficient  *pam_u2f.so' "$PAMD/sddm") $(grep '^auth' "$PAMD/sddm" | tail -1 | grep -c pam_u2f.so)"

# PAMU2F_REQUERIDOS vacío: todo en sufficient (la llave nunca es obligatoria)
restaurar_pam; : > "$LOG"
(PAMU2F_REQUERIDOS="" YUBIKEY_LOGIN_PAM_DIR="$PAMD" source "$RAIZ/hyprland/install/apps/yubikey-login.sh") > "$DIR/salida-login" 2>&1
caso "yubikey-login: PAMU2F_REQUERIDOS vacío deja los tres en sufficient" "3" "$(cat "$PAMD/sudo" "$PAMD/hyprlock" "$PAMD/sddm" | grep -c '^auth  *sufficient  *pam_u2f.so')"
caso "yubikey-login: PAMU2F_REQUERIDOS vacío no avisa de rescate" "0" "$(grep -c 'Ctrl+Alt+F3' "$DIR/salida-login")"

# Solo un servicio (para validar de uno en uno en la laptop)
restaurar_pam; : > "$LOG"
(YUBIKEY_LOGIN_SERVICIOS="sudo" YUBIKEY_LOGIN_PAM_DIR="$PAMD" source "$RAIZ/hyprland/install/apps/yubikey-login.sh") > "$DIR/salida-login" 2>&1
caso "yubikey-login: YUBIKEY_LOGIN_SERVICIOS=sudo toca solo sudo" "1 0 0" \
    "$(grep -c pam_u2f "$PAMD/sudo") $(grep -c pam_u2f "$PAMD/hyprlock") $(grep -c pam_u2f "$PAMD/sddm")"

# Sin registro de la llave (no conectada o sin tocar): no toca PAM y falla con aviso
restaurar_pam; : > "$LOG"
pamu2fcfg() { echo "pamu2fcfg $*" >> "$LOG"; return 1; }
(YUBIKEY_LOGIN_PAM_DIR="$PAMD" source "$RAIZ/hyprland/install/apps/yubikey-login.sh") > "$DIR/salida-login" 2>&1
caso "yubikey-login: sin registro de la llave sale con error" "1" "$?"
caso "yubikey-login: sin registro no toca ningún archivo PAM" "0" "$(cat "$PAMD"/sudo "$PAMD"/hyprlock "$PAMD"/sddm | grep -c pam_u2f)"
caso "yubikey-login: sin registro avisa" "1" "$(grep -c 'No se obtuvo registro' "$DIR/salida-login")"
caso "yubikey-login: sin toque reintenta 3 veces" "3" "$(grep -c '^pamu2fcfg' "$LOG")"
caso "yubikey-login: avisa que hay que tocar la llave cuando parpadea" "3" "$(grep -c 'TÓCALA' "$DIR/salida-login")"

# Falla el primer toque y el segundo funciona (caso real de le-fibex): termina bien con 2 intentos
restaurar_pam; : > "$LOG"
pamu2fcfg() {
    echo "pamu2fcfg $*" >> "$LOG"
    (( $(grep -c '^pamu2fcfg' "$LOG") > 1 )) || return 1
    printf '%s:KH,PK,es256,+presence\n' "${USER:-prueba}"
}
(YUBIKEY_LOGIN_SERVICIOS="sudo" YUBIKEY_LOGIN_PAM_DIR="$PAMD" source "$RAIZ/hyprland/install/apps/yubikey-login.sh") > "$DIR/salida-login" 2>&1
caso "yubikey-login: si el segundo toque funciona termina bien" "0" "$?"
caso "yubikey-login: usó exactamente 2 intentos" "2" "$(grep -c '^pamu2fcfg' "$LOG")"
caso "yubikey-login: tras reintentar sí configura sudo" "1" "$(grep -c pam_u2f "$PAMD/sudo")"

# Servicio sin ninguna línea auth: se omite sin romper nada
restaurar_pam; : > "$LOG"
pamu2fcfg() { printf '%s:KH,PK,es256,+presence\n' "${USER:-prueba}"; }
printf 'account include system-auth\n' > "$PAMD/hyprlock"
(YUBIKEY_LOGIN_SERVICIOS="hyprlock" YUBIKEY_LOGIN_PAM_DIR="$PAMD" source "$RAIZ/hyprland/install/apps/yubikey-login.sh") > "$DIR/salida-login" 2>&1
caso "yubikey-login: archivo sin línea auth se omite con aviso" "1" "$(grep -c 'no tiene ninguna línea auth' "$DIR/salida-login")"
caso "yubikey-login: archivo sin línea auth queda intacto" "account include system-auth" "$(cat "$PAMD/hyprlock")"

# YubiKey rescate (rescate-yubikey.sh): devuelve hyprlock y sddm a su copia original. Se parte de los tres servicios
# ya configurados por el instalador; loginctl se simula con la salida real de le-fibex (sesión Wayland en el tty1).
loginctl() {
    case "$1" in
        list-sessions) printf '2 1000 freddy seat0 1347 user    tty1 no -\n3 1000 freddy -     1368 manager -    no -\n' ;;
        show-session) case "$2 $4" in "2 Type") echo wayland ;; "2 VTNr") echo 1 ;; *) echo manager ;; esac ;;
    esac
}
export -f loginctl 2> /dev/null
rescate() { LOG="$LOG" YUBIKEY_LOGIN_PAM_DIR="$PAMD" bash "$RAIZ/hyprland/rescate-yubikey.sh" > "$DIR/salida-rescate" 2>&1; }
restaurar_pam; : > "$LOG"; INSTALLED=()
login
rescate
caso "yubikey-rescate: termina bien" "0" "$?"
for s in hyprlock sddm; do
    caso "yubikey-rescate: $s queda igual a su copia original" "0" "$(cmp -s "$PAMD/$s.bak-cachyos-install" "$PAMD/$s"; echo $?)"
    caso "yubikey-rescate: $s ya no lleva pam_u2f (entra solo con la contraseña)" "0" "$(grep -c 'pam_u2f' "$PAMD/$s")"
done
caso "yubikey-rescate: sudo conserva la llave (no lo toca)" "1" "$(grep -c 'pam_u2f.so' "$PAMD/sudo")"
caso "yubikey-rescate: avisa de los dos restaurados" "2" "$(grep -c '✔ .*: restaurado$' "$DIR/salida-rescate")"
caso "yubikey-rescate: indica volver con Ctrl+Alt+F1 (la pantalla de la sesión gráfica)" "1" "$(grep -c '^=== VUELVE con Ctrl+Alt+F1$' "$DIR/salida-rescate")"
caso "yubikey-rescate: ninguna línea pasa de 32 caracteres (el TTY corta las largas)" "0" "$(awk 'length($0) > 32' "$DIR/salida-rescate" | wc -l)"
caso "yubikey-rescate: explica cómo volver a exigir la llave" "1" "$(grep -c 'módulo yubikey-login' "$DIR/salida-rescate")"

# Segunda corrida: ya restaurado, no copia nada
: > "$LOG"
rescate
caso "yubikey-rescate: segunda corrida termina bien" "0" "$?"
caso "yubikey-rescate: segunda corrida dice que ya estaban restaurados" "2" "$(grep -c 'ya estaba restaurado' "$DIR/salida-rescate")"
caso "yubikey-rescate: segunda corrida no hace sudo cp" "0" "$(grep -c '^sudo cp' "$LOG")"

# Sin copia: no toca el archivo y lo dice
printf 'auth include login\nauth required pam_u2f.so\n' > "$PAMD/hyprlock"; rm -f "$PAMD/hyprlock.bak-cachyos-install"
cp "$PAMD/hyprlock" "$DIR/hyprlock-sin-copia"
rescate
caso "yubikey-rescate: sin copia no toca el servicio" "0" "$(cmp -s "$DIR/hyprlock-sin-copia" "$PAMD/hyprlock"; echo $?)"
caso "yubikey-rescate: sin copia lo avisa" "1" "$(grep -c 'hyprlock: sin copia' "$DIR/salida-rescate")"

# Una vez más desde la configuración completa: si el cp falla, termina con error y lo dice
restaurar_pam; : > "$LOG"; INSTALLED=()
login
sudo() { echo "sudo $*" >> "$LOG"; return 1; }
export -f sudo 2> /dev/null
rescate
caso "yubikey-rescate: si sudo cp falla, termina con error" "1" "$?"
caso "yubikey-rescate: si falla, da el comando manual" "2" "$(grep -c 'NO se pudo restaurar' "$DIR/salida-rescate")"
sudo() { echo "sudo $*" >> "$LOG"; "$@"; }
export -f sudo 2> /dev/null

# Sin sesión gráfica visible (loginctl vacío): sugiere el F1 por defecto
loginctl() { :; }
export -f loginctl 2> /dev/null
rescate
caso "yubikey-rescate: sin sesión gráfica sugiere Ctrl+Alt+F1" "1" "$(grep -c '^=== VUELVE con Ctrl+Alt+F1 (o F2)$' "$DIR/salida-rescate")"

# YubiKey bloqueo: regla de udev que bloquea la sesión al SACAR la llave. Se prueba contra una carpeta temporal
# (sudo ejecuta de verdad sobre ella) y un udevadm simulado. El texto del evento sale de le-fibex (udevadm monitor).
UDEVD="$DIR/udev.d"
mkdir -p "$UDEVD"
udevadm() { echo "udevadm $*" >> "$LOG"; }
export -f udevadm 2> /dev/null
bloqueo() { (YUBIKEY_BLOQUEO_RULES_DIR="$UDEVD" source "$RAIZ/hyprland/install/apps/yubikey-bloqueo.sh") > "$DIR/salida-bloqueo" 2>&1; }
REGLA_YK="$UDEVD/90-yubikey-bloqueo.rules"
: > "$LOG"
bloqueo
caso "yubikey-bloqueo: termina bien" "0" "$?"
caso "yubikey-bloqueo: crea la regla con permisos 644" "644" "$(stat -c %a "$REGLA_YK")"
caso "yubikey-bloqueo: recarga udev" "1" "$(grep -c '^udevadm control --reload' "$LOG")"
caso "yubikey-bloqueo: la regla bloquea con loginctl lock-sessions" "1" "$(grep -c 'RUN+="/usr/bin/loginctl lock-sessions"' "$REGLA_YK")"
caso "yubikey-bloqueo: la regla actúa solo al SACAR la llave (ACTION remove)" "1" "$(grep -c '^ACTION=="remove"' "$REGLA_YK")"
caso "yubikey-bloqueo: la regla se dispara una vez por llave (solo usb_device)" "1" "$(grep -c 'ENV{DEVTYPE}=="usb_device"' "$REGLA_YK")"
caso "yubikey-bloqueo: la regla NO depende de ID_VENDOR_ID (no existe en el evento de retiro)" "0" "$(grep -c 'ID_VENDOR_ID\|ID_MODEL_ID' "$REGLA_YK")"
patron="$(sed -n 's/.*ENV{PRODUCT}=="\([^"]*\)".*/\1/p' "$REGLA_YK")"
# shellcheck disable=SC2053 # el patrón es un glob a propósito
caso "yubikey-bloqueo: el PRODUCT real de la YubiKey (1050/407/574) coincide" "si" "$([[ "1050/407/574" == $patron ]] && echo si || echo no)"
# shellcheck disable=SC2053
caso "yubikey-bloqueo: otro dispositivo USB (046d/c52b/1201) no coincide" "no" "$([[ "046d/c52b/1201" == $patron ]] && echo si || echo no)"
caso "yubikey-bloqueo: no emite avisos ni errores" "0" "$(grep -ci 'warn\|error' "$DIR/salida-bloqueo")"

# Segunda corrida: idempotente (no reescribe ni recarga udev)
: > "$LOG"
cp "$REGLA_YK" "$DIR/regla-1"
bloqueo
caso "yubikey-bloqueo: segunda corrida termina bien" "0" "$?"
caso "yubikey-bloqueo: segunda corrida no cambia la regla" "0" "$(cmp -s "$REGLA_YK" "$DIR/regla-1"; echo $?)"
caso "yubikey-bloqueo: segunda corrida no hace sudo install ni recarga udev" "0" "$(grep -c '^sudo install\|^udevadm' "$LOG")"
caso "yubikey-bloqueo: segunda corrida avisa que ya estaba" "1" "$(grep -c 'ya está en' "$DIR/salida-bloqueo")"

# Regla alterada a mano: se vuelve a dejar como la define el instalador
printf 'ACTION=="add", RUN+="/bin/true"\n' > "$REGLA_YK"
: > "$LOG"
bloqueo
caso "yubikey-bloqueo: una regla distinta se restaura" "1" "$(grep -c 'lock-sessions' "$REGLA_YK")"
caso "yubikey-bloqueo: al restaurar recarga udev" "1" "$(grep -c '^udevadm control --reload' "$LOG")"
# Se devuelve el sudo simulado original para el resto de la prueba
sudo() { if [[ "$1" == pacman ]]; then "$@"; else echo "sudo $*" >> "$LOG"; fi; }
export -f sudo 2> /dev/null

# Selección de módulos de install-hyprland-apps.sh: se copia el instalador real a un árbol de prueba
# cuyos módulos solo anotan su nombre, así se comprueba qué módulos corre cada llamada.
FAKE="$DIR/fake"
mkdir -p "$FAKE/hyprland/install/basico" "$FAKE/hyprland/install/apps" "$FAKE/lib"
cp "$RAIZ/hyprland/install-hyprland-apps.sh" "$FAKE/hyprland/"
: > "$FAKE/hyprland/install/basico/helpers.sh"
: > "$FAKE/lib/paquetes.sh"
for m in terminal-neovim shell-tools dev-tools ia navegadores guis vms-pdfs gaming yubikey yubikey-login yubikey-bloqueo; do
    printf 'echo "MODULO %s"\n' "$m" > "$FAKE/hyprland/install/apps/$m.sh"
done
apps() { bash "$FAKE/hyprland/install-hyprland-apps.sh" "$@" 2> /dev/null | grep '^MODULO ' | sed 's/^MODULO //' | tr '\n' ' '; }
caso "apps sin argumentos: instala los 7 módulos base" \
    "terminal-neovim shell-tools dev-tools ia navegadores guis vms-pdfs " "$(apps)"
caso "apps sin argumentos: no instala gaming" "0" "$(apps | grep -c gaming)"
caso "apps sin argumentos: no instala yubikey" "0" "$(apps | grep -c yubikey)"
caso "apps yubikey: instala solo yubikey" "yubikey " "$(apps yubikey)"
caso "apps gaming: instala solo gaming" "gaming " "$(apps gaming)"
caso "apps dev-tools yubikey: respeta el orden pedido" "dev-tools yubikey " "$(apps dev-tools yubikey)"
bash "$FAKE/hyprland/install-hyprland-apps.sh" yubikey nombre-mal > "$DIR/salida-apps" 2>&1
caso "apps con módulo desconocido: sale con código 2" "2" "$?"
caso "apps con módulo desconocido: no instala nada" "0" "$(grep -c '^MODULO ' "$DIR/salida-apps")"
printf 'false\n' > "$FAKE/hyprland/install/apps/dev-tools.sh"
caso "apps: si un módulo falla, aborta y no sigue con los demás" "terminal-neovim shell-tools " "$(apps)"

# Un módulo de punta a punta: instala el paquete y su idioma, en ese orden
: > "$LOG"
INSTALLED=()
(source "$RAIZ/hyprland/install/apps/navegadores.sh") > /dev/null 2>&1
caso "navegadores: paru instala google-chrome y zen-browser-bin" "paru -S --needed --noconfirm google-chrome zen-browser-bin" "$(grep '^paru' "$LOG")"

# El flujo de pkg_install que usan core, audio, sddm y monitores (sus módulos hacen más que instalar)
: > "$LOG"
INSTALLED=()
pkg_install pipewire firefox libreoffice-fresh > /dev/null
caso "pkg_install con locale es_VE: paquete + idioma de lo instalado" \
    "pipewire firefox libreoffice-fresh firefox-i18n-es-es libreoffice-fresh-es" "${INSTALLED[*]}"
caso "pkg_install instala con paru (el gestor tras la base), sin pacman -S" "0" "$(grep -c '^pacman -S ' "$LOG")"

# ── apps/install-apps.sh: su paru_install pasa por pkg_install con --skipreview ──
: > "$LOG"
INSTALLED=()
trozo=$(sed -n '/^paru_install() {/,/^}/p' "$RAIZ/apps/install-apps.sh")
eval "$trozo"
info() { :; }
paru_install firefox hunspell > /dev/null
caso "install-apps.sh: paru con --skipreview solo en lo principal; el idioma sin flags" \
    "paru -S --needed --noconfirm --skipreview firefox hunspell paru -S --needed --noconfirm firefox-i18n-es-es hunspell-es_ve" \
    "$(grep '^paru' "$LOG" | tr '\n' ' ' | sed 's/ $//')"
caso "install-apps.sh: no usa pacman -S" 0 "$(grep -c '^pacman -S ' "$LOG")"
caso "install-apps.sh: completa el idioma" "firefox hunspell firefox-i18n-es-es hunspell-es_ve" "${INSTALLED[*]}"
paru_install > /dev/null
caso "install-apps.sh: sin paquetes → 0" 0 "$?"

echo "TOTAL $TOTAL casos, $FALLOS fallos"
((FALLOS == 0))
