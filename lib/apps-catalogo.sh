#!/usr/bin/env bash
# lib/apps-catalogo.sh — catálogo de aplicaciones opcionales: grupos y aplicaciones como DATOS.
#
# Mismo enfoque que `tasksel` de Debian: los grupos se describen aquí y el menú (lib/apps-menu.sh)
# solo los muestra. Para agregar un grupo o una aplicación se edita este archivo, no el menú.
#
# Por grupo <id> (el id va en APPS_GRUPOS, en el orden en que se muestra y se instala):
#   GRUPO_NOMBRE[id]    título corto del grupo
#   GRUPO_DESC[id]      qué incluye y qué efectos tiene (se muestra en el menú)
#   GRUPO_ITEMS[id]     paquetes del grupo, separados por espacio (paru resuelve oficiales y AUR)
#   GRUPO_DEFAULT[id]   paquetes marcados al elegir el grupo (por defecto, todos)
#   GRUPO_UNO_A_UNO[id] 1 = en el modo texto se pregunta paquete por paquete
# Por paquete:
#   ITEM_DESC[paquete]  descripción corta (una línea) para la lista de selección
#
# Las acciones posteriores a la instalación (servicios, grupos, polkit) viven en
# apps/install-apps.sh como funciones post_<id>.

# shellcheck disable=SC2034 # las variables las consumen lib/apps-menu.sh y apps/install-apps.sh
APPS_GRUPOS=(dev qemu office print sync security guipkg rpi browsers)

declare -A GRUPO_NOMBRE=()
declare -A GRUPO_DESC=()
declare -A GRUPO_ITEMS=()
declare -A GRUPO_DEFAULT=()
declare -A GRUPO_UNO_A_UNO=()
declare -A ITEM_DESC=()

# ─── Desarrollo ──────────────────────────────────────────────────────────────
GRUPO_NOMBRE[dev]="Desarrollo"
GRUPO_DESC[dev]="neovim, VSCode, rust, docker, lazygit. Con docker: activa el servicio y te agrega al grupo docker."
GRUPO_ITEMS[dev]="neovim lazygit github-cli rust llvm clang dotnet-runtime-9.0 ruby luarocks mise tree-sitter-cli python-poetry-core python-terminaltexteffects python-gobject mariadb-libs postgresql-libs libqalculate libyaml libsecret docker docker-buildx docker-compose lazydocker ufw-docker visual-studio-code-bin"
ITEM_DESC[neovim]="Editor de texto modal"
ITEM_DESC[lazygit]="Interfaz de terminal para git"
ITEM_DESC[github-cli]="CLI de GitHub (gh)"
ITEM_DESC[rust]="Herramientas de Rust"
ITEM_DESC[llvm]="Infraestructura de compilador LLVM"
ITEM_DESC[clang]="Compilador C/C++"
ITEM_DESC[dotnet-runtime-9.0]="Runtime de .NET 9"
ITEM_DESC[ruby]="Lenguaje Ruby"
ITEM_DESC[luarocks]="Gestor de paquetes de Lua"
ITEM_DESC[mise]="Gestor de versiones de lenguajes"
ITEM_DESC[tree-sitter-cli]="CLI de tree-sitter"
ITEM_DESC[python-poetry-core]="Núcleo de Poetry (Python)"
ITEM_DESC[python-terminaltexteffects]="Efectos de texto para terminal"
ITEM_DESC[python-gobject]="Bindings de GTK para Python"
ITEM_DESC[mariadb-libs]="Librerías cliente de MariaDB"
ITEM_DESC[postgresql-libs]="Librerías cliente de PostgreSQL"
ITEM_DESC[libqalculate]="Librería de la calculadora Qalculate"
ITEM_DESC[libyaml]="Librería YAML"
ITEM_DESC[libsecret]="Librería de secretos (keyring)"
ITEM_DESC[docker]="Motor de contenedores (activa el servicio)"
ITEM_DESC[docker-buildx]="Docker: construcción con BuildKit"
ITEM_DESC[docker-compose]="Docker Compose V2"
ITEM_DESC[lazydocker]="Interfaz de terminal para Docker"
ITEM_DESC[ufw-docker]="Reglas UFW para Docker"
ITEM_DESC[visual-studio-code-bin]="Visual Studio Code (AUR)"

# ─── Virtualización ──────────────────────────────────────────────────────────
GRUPO_NOMBRE[qemu]="Virtualización QEMU/VMM"
GRUPO_DESC[qemu]="qemu-full, virt-manager, swtpm. Activa libvirtd y te agrega al grupo libvirt."
GRUPO_ITEMS[qemu]="qemu-full virt-manager swtpm"
ITEM_DESC[qemu-full]="Emulador y virtualizador QEMU completo"
ITEM_DESC[virt-manager]="Gestor gráfico de máquinas virtuales"
ITEM_DESC[swtpm]="TPM por software para las VM"

# ─── Ofimática ───────────────────────────────────────────────────────────────
GRUPO_NOMBRE[office]="Suite ofimática"
GRUPO_DESC[office]="LibreOffice, Obsidian, Typora, Evince y utilidades."
GRUPO_ITEMS[office]="libreoffice-fresh evince xournalpp pinta gnome-calculator obsidian typora"
ITEM_DESC[libreoffice-fresh]="Suite ofimática LibreOffice"
ITEM_DESC[evince]="Visor de PDF"
ITEM_DESC[xournalpp]="Notas y anotación de PDF a mano"
ITEM_DESC[pinta]="Editor de imágenes sencillo"
ITEM_DESC[gnome-calculator]="Calculadora de GNOME"
ITEM_DESC[obsidian]="Notas en Markdown (AUR)"
ITEM_DESC[typora]="Editor Markdown (AUR)"

# ─── Impresión ───────────────────────────────────────────────────────────────
GRUPO_NOMBRE[print]="Impresión (CUPS)"
GRUPO_DESC[print]="CUPS y system-config-printer. Activa cups.service y te agrega al grupo lp."
GRUPO_ITEMS[print]="cups cups-browsed cups-filters cups-pdf system-config-printer"
ITEM_DESC[cups]="Servidor de impresión CUPS"
ITEM_DESC[cups-browsed]="Descubre impresoras de la red"
ITEM_DESC[cups-filters]="Filtros de impresión"
ITEM_DESC[cups-pdf]="Impresora virtual a PDF"
ITEM_DESC[system-config-printer]="Configurador gráfico de impresoras"

# ─── Sincronización en la nube ───────────────────────────────────────────────
GRUPO_NOMBRE[sync]="Sincronización en la nube"
GRUPO_DESC[sync]="Dropbox y Megasync (AUR)."
GRUPO_ITEMS[sync]="dropbox megasync-bin"
ITEM_DESC[dropbox]="Dropbox (AUR)"
ITEM_DESC[megasync-bin]="MEGA sync (AUR)"

# ─── Seguridad ───────────────────────────────────────────────────────────────
GRUPO_NOMBRE[security]="Seguridad y hardening"
GRUPO_DESC[security]="nftables, lynis, nmap, wireshark, tcpdump. Activa nftables y te agrega al grupo wireshark."
GRUPO_ITEMS[security]="nftables lynis nmap wireshark-qt tcpdump netcat socat"
ITEM_DESC[nftables]="Firewall nativo del kernel (activa el servicio)"
ITEM_DESC[lynis]="Auditoría de seguridad del sistema"
ITEM_DESC[nmap]="Escáner de red"
ITEM_DESC[wireshark-qt]="Analizador de tráfico (te agrega al grupo)"
ITEM_DESC[tcpdump]="Captura de paquetes por consola"
ITEM_DESC[netcat]="Conexiones TCP/UDP desde consola"
ITEM_DESC[socat]="Relé bidireccional de datos"

# ─── Gestor de paquetes gráfico ──────────────────────────────────────────────
GRUPO_NOMBRE[guipkg]="Gestor de paquetes gráfico"
GRUPO_DESC[guipkg]="Bauh: tienda de aplicaciones con interfaz gráfica."
GRUPO_ITEMS[guipkg]="bauh"
ITEM_DESC[bauh]="Tienda de aplicaciones GUI (AUR)"

# ─── Raspberry Pi Imager ─────────────────────────────────────────────────────
GRUPO_NOMBRE[rpi]="Raspberry Pi Imager"
GRUPO_DESC[rpi]="Graba sistemas operativos. Abre sin pedir clave: crea una regla de polkit solo para tu usuario."
GRUPO_ITEMS[rpi]="rpi-imager xorg-xhost"
ITEM_DESC[rpi-imager]="Grabador de imágenes de Raspberry Pi"
ITEM_DESC[xorg-xhost]="xhost: rpi-imager lo usa para darle a root acceso a tu pantalla"

# ─── Navegadores ─────────────────────────────────────────────────────────────
GRUPO_NOMBRE[browsers]="Navegadores adicionales"
GRUPO_DESC[browsers]="Firefox, Chrome, Brave, Opera y Edge. Por defecto solo se marca Firefox."
GRUPO_ITEMS[browsers]="firefox google-chrome brave-bin opera microsoft-edge-stable-bin"
GRUPO_DEFAULT[browsers]="firefox"
GRUPO_UNO_A_UNO[browsers]=1
ITEM_DESC[firefox]="Firefox"
ITEM_DESC[google-chrome]="Google Chrome (AUR)"
ITEM_DESC[brave-bin]="Brave (AUR)"
ITEM_DESC[opera]="Opera (AUR)"
ITEM_DESC[microsoft-edge-stable-bin]="Microsoft Edge (AUR)"

# Paquetes marcados por defecto al elegir el grupo $1 (todos, salvo que GRUPO_DEFAULT diga otra cosa).
apps_items_por_defecto() {
    echo "${GRUPO_DEFAULT[$1]:-${GRUPO_ITEMS[$1]}}"
}
