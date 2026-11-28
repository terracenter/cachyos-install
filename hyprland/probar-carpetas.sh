#!/usr/bin/env bash
# Prueba del módulo hyprland/install/configuracion/carpetas-usuario.sh. Uso, desde la raíz del repositorio:
#   bash hyprland/probar-carpetas.sh
# Corre el módulo real como subproceso. Solo se simulan locale y xdg-user-dirs-update (ejecutables
# falsos en el PATH); locale.conf y el HOME son archivos temporales.
# Imprime PASS o FAIL por caso y, al final, TOTAL con la cuenta.
# shellcheck disable=SC2016 # los "$HOME" de user-dirs.dirs son texto literal, no se expanden
set -u
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULO="$AQUI/install/configuracion/carpetas-usuario.sh"
DIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$DIR"' EXIT
BIN="$DIR/bin"
mkdir -p "$BIN"

# ── Ejecutables falsos ───────────────────────────────────────────────────────
# locale -a lista lo que haya en $DIR/generados.
cat > "$BIN/locale" << 'EOF'
#!/usr/bin/env bash
cat "$PRUEBA_DIR/generados" 2> /dev/null
EOF
# xdg-user-dirs-update: --dummy-output escribe los nombres según LC_ALL (es, fr; el resto, inglés);
# sin argumentos solo deja constancia de la llamada.
cat > "$BIN/xdg-user-dirs-update" << 'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" != --dummy-output ]]; then
    echo "xdg-user-dirs-update LC_ALL=${LC_ALL:-}" >> "$PRUEBA_DIR/log"
    exit 0
fi
case "${LC_ALL:-}" in
    es_*) n=(Escritorio Descargas Plantillas Público Documentos Música Imágenes Vídeos Proyectos) ;;
    fr_*) n=(Bureau Téléchargements Modèles Public Documents Musique Images Vidéos Projets) ;;
    *) n=(Desktop Downloads Templates Public Documents Music Pictures Videos Projects) ;;
esac
k=(DESKTOP DOWNLOAD TEMPLATES PUBLICSHARE DOCUMENTS MUSIC PICTURES VIDEOS PROJECTS)
{
    echo '# Format is XDG_xxx_DIR="$HOME/yyy", where yyy is a shell-escaped'
    for i in "${!k[@]}"; do echo "XDG_${k[$i]}_DIR=\"\$HOME/${n[$i]}\""; done
} > "$2"
EOF
chmod +x "$BIN"/*

export PRUEBA_DIR="$DIR"
export PATH="$BIN:$PATH"
export IDIOMA_LOCALE_CONF="$DIR/locale.conf"
export HOME="$DIR/home"
export XDG_CONFIG_HOME="$HOME/.config"
export LC_ALL=C.UTF-8
unset LANG LANGUAGE CARPETAS_DRY_RUN
CFG="$XDG_CONFIG_HOME/user-dirs.dirs"
LOC="$XDG_CONFIG_HOME/user-dirs.locale"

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
# escenario LANG [generados...] — home limpio con las carpetas en inglés y su user-dirs.dirs.
escenario() {
    local lang="$1"
    shift
    rm -rf "$HOME"
    mkdir -p "$XDG_CONFIG_HOME"
    : > "$DIR/log"
    if [[ -n "$lang" ]]; then printf 'LANG=%s\n' "$lang" > "$IDIOMA_LOCALE_CONF"; else : > "$IDIOMA_LOCALE_CONF"; fi
    printf '%s\n' "$@" > "$DIR/generados"
    [[ $# -gt 0 ]] || : > "$DIR/generados"
    cat > "$CFG" << 'EOF'
# Format is XDG_xxx_DIR="$HOME/yyy", where yyy is a shell-escaped
XDG_DESKTOP_DIR="$HOME/Desktop"
XDG_DOWNLOAD_DIR="$HOME/Downloads"
XDG_TEMPLATES_DIR="$HOME/Templates"
XDG_PUBLICSHARE_DIR="$HOME/Public"
XDG_DOCUMENTS_DIR="$HOME/Documents"
XDG_MUSIC_DIR="$HOME/Music"
XDG_PICTURES_DIR="$HOME/Pictures"
XDG_VIDEOS_DIR="$HOME/Videos"
XDG_PROJECTS_DIR="$HOME/Projects"
EOF
    printf 'en_US' > "$LOC"
    mkdir -p "$HOME"/{Desktop,Downloads,Templates,Public,Documents,Music,Pictures,Videos,Projects}
}
modulo() { bash "$MODULO" > "$DIR/salida" 2>&1; echo $?; }
carpetas() { (cd "$HOME" && find . -maxdepth 1 -mindepth 1 -type d ! -name '.*' | sed 's|^\./||' | sort | tr '\n' ' '); }
dir_de() { grep "^XDG_${1}_DIR=" "$CFG"; }

# ── es_VE con contenido en las carpetas viejas: se mueven enteras ────────────
escenario 'es_VE.UTF-8' 'es_VE.utf8'
echo contenido > "$HOME/Documents/prueba.txt"
echo bajado > "$HOME/Downloads/archivo con espacios.iso"
echo oculto > "$HOME/Pictures/.oculto"
mkdir -p "$HOME/Videos/sub/dir" && echo v > "$HOME/Videos/sub/dir/clip.mp4"
caso "es_VE: el módulo termina bien" 0 "$(modulo)"
caso "es_VE: quedan solo las carpetas en español" \
    "Descargas Documentos Escritorio Imágenes Música Plantillas Proyectos Público Vídeos " "$(carpetas)"
caso "es_VE: el archivo viaja con Documents -> Documentos" "contenido" "$(cat "$HOME/Documentos/prueba.txt" 2> /dev/null)"
caso "es_VE: nombre con espacios intacto" "bajado" "$(cat "$HOME/Descargas/archivo con espacios.iso" 2> /dev/null)"
caso "es_VE: archivo oculto intacto" "oculto" "$(cat "$HOME/Imágenes/.oculto" 2> /dev/null)"
caso "es_VE: subcarpetas intactas" "v" "$(cat "$HOME/Vídeos/sub/dir/clip.mp4" 2> /dev/null)"
caso "es_VE: user-dirs.dirs apunta a Documentos" 'XDG_DOCUMENTS_DIR="$HOME/Documentos"' "$(dir_de DOCUMENTS)"
caso "es_VE: user-dirs.dirs apunta a Escritorio" 'XDG_DESKTOP_DIR="$HOME/Escritorio"' "$(dir_de DESKTOP)"
caso "es_VE: user-dirs.dirs conserva el comentario" 1 "$(grep -c '^# Format is' "$CFG")"
caso "es_VE: user-dirs.locale = es_VE" "es_VE" "$(cat "$LOC")"

# ── Idempotencia ─────────────────────────────────────────────────────────────
antes=$(stat -c %Y "$CFG"); sleep 1.1
caso "segunda corrida: termina bien" 0 "$(modulo)"
caso "segunda corrida: no reescribe user-dirs.dirs" "$antes" "$(stat -c %Y "$CFG")"
caso "segunda corrida: lo dice" "ok" "$(grep -q 'ya esta al dia' "$DIR/salida" && echo ok || echo no)"
caso "segunda corrida: el contenido sigue ahí" "contenido" "$(cat "$HOME/Documentos/prueba.txt")"

# ── Otro idioma y otro país: nada atado a es_VE ──────────────────────────────
escenario 'fr_FR.UTF-8' 'fr_FR.utf8'
echo doc > "$HOME/Documents/a.txt"
caso "fr_FR: termina bien" 0 "$(modulo)"
caso "fr_FR: Desktop -> Bureau" 'XDG_DESKTOP_DIR="$HOME/Bureau"' "$(dir_de DESKTOP)"
caso "fr_FR: Documents ya se llama igual, no se toca" "doc" "$(cat "$HOME/Documents/a.txt" 2> /dev/null)"
caso "fr_FR: Downloads -> Téléchargements" "ok" "$([[ -d "$HOME/Téléchargements" && ! -e "$HOME/Downloads" ]] && echo ok || echo no)"
caso "fr_FR: user-dirs.locale = fr_FR" "fr_FR" "$(cat "$LOC")"

# ── Destino ya existente ─────────────────────────────────────────────────────
escenario 'es_VE.UTF-8' 'es_VE.utf8'
mkdir -p "$HOME/Documentos" "$HOME/Descargas"
echo viejo > "$HOME/Downloads/x.txt"
caso "destino vacío: termina bien" 0 "$(modulo)"
caso "destino vacío: se reemplaza por la carpeta vieja con su contenido" "viejo" "$(cat "$HOME/Descargas/x.txt" 2> /dev/null)"
caso "destino vacío: la vieja ya no existe" "no" "$([[ -e "$HOME/Downloads" ]] && echo si || echo no)"

escenario 'es_VE.UTF-8' 'es_VE.utf8'
mkdir -p "$HOME/Documentos"
echo viejo > "$HOME/Documents/viejo.txt"
echo nuevo > "$HOME/Documentos/nuevo.txt"
caso "conflicto (las dos con contenido): el módulo termina bien" 0 "$(modulo)"
caso "conflicto: la vieja intacta" "viejo" "$(cat "$HOME/Documents/viejo.txt" 2> /dev/null)"
caso "conflicto: la nueva intacta" "nuevo" "$(cat "$HOME/Documentos/nuevo.txt" 2> /dev/null)"
caso "conflicto: user-dirs.dirs sigue apuntando a la que tiene el contenido viejo" 'XDG_DOCUMENTS_DIR="$HOME/Documents"' "$(dir_de DOCUMENTS)"
caso "conflicto: avisa" "ok" "$(grep -q 'no se toca nada' "$DIR/salida" && echo ok || echo no)"
caso "conflicto: el resto sí se mueve" 'XDG_DESKTOP_DIR="$HOME/Escritorio"' "$(dir_de DESKTOP)"
caso "conflicto: user-dirs.locale sin tocar" "en_US" "$(cat "$LOC")"

# ── Carpeta vieja ausente → se crea la nueva ─────────────────────────────────
escenario 'es_VE.UTF-8' 'es_VE.utf8'
rmdir "$HOME/Videos"
caso "sin la carpeta vieja: termina bien" 0 "$(modulo)"
caso "sin la carpeta vieja: se crea Vídeos y se actualiza" "ok" \
    "$([[ -d "$HOME/Vídeos" ]] && [[ "$(dir_de VIDEOS)" == 'XDG_VIDEOS_DIR="$HOME/Vídeos"' ]] && echo ok || echo no)"

# ── Rutas personalizadas ─────────────────────────────────────────────────────
escenario 'es_VE.UTF-8' 'es_VE.utf8'
sed -i 's|^XDG_MUSIC_DIR=.*|XDG_MUSIC_DIR="/datos/musica"|' "$CFG"
caso "ruta personalizada: termina bien" 0 "$(modulo)"
caso "ruta personalizada: se respeta" 'XDG_MUSIC_DIR="/datos/musica"' "$(dir_de MUSIC)"
caso "ruta personalizada: la carpeta Music del home no se toca" "ok" "$([[ -d "$HOME/Music" ]] && echo ok || echo no)"

# ── Simulación ───────────────────────────────────────────────────────────────
escenario 'es_VE.UTF-8' 'es_VE.utf8'
echo c > "$HOME/Documents/p.txt"
caso "simulación: termina bien" 0 "$(CARPETAS_DRY_RUN=1 modulo)"
caso "simulación: lista el movimiento" "ok" "$(grep -q 'simulacion\] mover: .*/Documents -> .*/Documentos' "$DIR/salida" && echo ok || echo no)"
caso "simulación: no mueve nada" "ok" "$([[ -f "$HOME/Documents/p.txt" && ! -e "$HOME/Documentos" ]] && echo ok || echo no)"
caso "simulación: no toca user-dirs.dirs ni user-dirs.locale" 'XDG_DOCUMENTS_DIR="$HOME/Documents"/en_US' "$(dir_de DOCUMENTS)/$(cat "$LOC")"

# ── Inglés, C y locale sin generar ───────────────────────────────────────────
escenario 'en_US.UTF-8' 'en_US.utf8'
caso "en_US con carpetas en inglés: termina bien" 0 "$(modulo)"
caso "en_US: no cambia nada" "Desktop Documents Downloads Music Pictures Projects Public Templates Videos " "$(carpetas)"
for l in C POSIX ''; do
    escenario "$l" 'C.utf8'
    caso "'${l:-vacío}': termina bien" 0 "$(modulo)"
    caso "'${l:-vacío}': no toca las carpetas" "Desktop Documents Downloads Music Pictures Projects Public Templates Videos " "$(carpetas)"
done
escenario 'es_VE.UTF-8' 'C.utf8'
caso "locale sin generar: termina bien" 0 "$(modulo)"
caso "locale sin generar: no toca nada y avisa" "ok" \
    "$([[ -d "$HOME/Documents" ]] && grep -q 'no esta generado' "$DIR/salida" && echo ok || echo no)"

# ── Instalación nueva: sin user-dirs.dirs ────────────────────────────────────
escenario 'es_VE.UTF-8' 'es_VE.utf8'
rm -f "$CFG"
caso "sin user-dirs.dirs: termina bien" 0 "$(modulo)"
caso "sin user-dirs.dirs: deja crear las carpetas a la herramienta oficial con el idioma del sistema" \
    "xdg-user-dirs-update LC_ALL=es_VE.UTF-8" "$(grep '^xdg-user-dirs-update' "$DIR/log")"

# ── Falta xdg-user-dirs: se instala con paru (el gestor tras la base) y sigue ─
escenario 'es_VE.UTF-8' 'es_VE.utf8'
mkdir -p "$DIR/guardado"
mv "$BIN/xdg-user-dirs-update" "$DIR/guardado/"
printf '#!/usr/bin/env bash\necho "paru $*" >> "$PRUEBA_DIR/log"\nmv "$PRUEBA_DIR/guardado/xdg-user-dirs-update" "$PRUEBA_DIR/bin/"\n' > "$BIN/paru"
printf '#!/usr/bin/env bash\nexit 0\n' > "$BIN/pacman"
chmod +x "$BIN/paru" "$BIN/pacman"
echo c > "$HOME/Documents/p.txt"
caso "sin xdg-user-dirs: termina bien" 0 "$(modulo)"
caso "sin xdg-user-dirs: lo instala con paru --needed" "paru -S --needed --noconfirm xdg-user-dirs" "$(grep '^paru' "$DIR/log")"
caso "sin xdg-user-dirs: después mueve las carpetas" "c" "$(cat "$HOME/Documentos/p.txt" 2> /dev/null)"
mv "$DIR/guardado/xdg-user-dirs-update" "$BIN/" 2> /dev/null || true
escenario 'es_VE.UTF-8' 'es_VE.utf8'
mv "$BIN/xdg-user-dirs-update" "$DIR/guardado/"
caso "sin xdg-user-dirs en simulación: no instala nada y termina bien" 0 "$(CARPETAS_DRY_RUN=1 modulo)"
caso "sin xdg-user-dirs en simulación: paru no se llamó" 0 "$(grep -c '^paru' "$DIR/log")"
mv "$DIR/guardado/xdg-user-dirs-update" "$BIN/"
rm -f "$BIN/paru" "$BIN/pacman"

# ── Root: se niega ───────────────────────────────────────────────────────────
if [[ $EUID -eq 0 ]]; then
    escenario 'es_VE.UTF-8' 'es_VE.utf8'
    caso "root: el módulo falla" 1 "$(modulo)"
fi

# ── Cableado: el instalador de escritorio lo corre justo después de idioma.sh ─
orden=$(grep -oE 'CONFIG_DIR/(idioma|carpetas-usuario)\.sh' "$AQUI/install-hyprland-desktop.sh" | tr '\n' ' ')
caso "install-hyprland-desktop.sh: idioma.sh y luego carpetas-usuario.sh" "CONFIG_DIR/idioma.sh CONFIG_DIR/carpetas-usuario.sh " "$orden"

# ── Auditoría: ningún script escribe a mano una carpeta del home (solo el respaldo de xdg-user-dir) ──
RAIZ="$(cd "$AQUI/.." && pwd)"
literales=$(grep -rnIE '(~|\$HOME|\$\{HOME\})/(Desktop|Downloads|Documents|Music|Pictures|Videos|Templates|Public|Projects)\b' \
    --include='*.sh' --include='*.lua' --include='*.conf' --exclude='probar-*' --exclude-dir=.git --exclude-dir=qtile "$RAIZ" |
    grep -v 'xdg-user-dir' || true)
caso "ninguna ruta literal de carpetas del home fuera del respaldo de xdg-user-dir" "" "$literales"
sin_xdg=""
LIB="$RAIZ/hyprland/themes/bin/capturas-lib.sh"
grep -q 'xdg-user-dir PICTURES' "$LIB" || sin_xdg+="capturas-lib(PICTURES) "
grep -q 'xdg-user-dir VIDEOS' "$LIB" || sin_xdg+="capturas-lib(VIDEOS) "
# los scripts de captura guardan por la librería (capturas_procesar), no con una ruta propia
for f in screenshot-area screenshot-full screenshot-window; do
    grep -q 'capturas_procesar' "$RAIZ/hyprland/themes/bin/$f.sh" || sin_xdg+="$f "
done
caso "las capturas y grabaciones leen sus carpetas con xdg-user-dir (por capturas-lib)" "" "$sin_xdg"

echo "TOTAL $TOTAL casos, $FALLOS fallos"
((FALLOS == 0))
