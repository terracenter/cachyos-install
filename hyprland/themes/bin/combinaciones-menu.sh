#!/usr/bin/env bash
# Menú de rofi con las combinaciones de teclas de Hyprland (#51). Es informativo: escribe para filtrar
# (por ejemplo "grabar" o "captura") y Esc o Enter lo cierran.
#   combinaciones-menu           abre el menú de rofi
#   combinaciones-menu --lista   imprime la lista en la terminal
# La lista debe coincidir con ~/.config/hypr/modules/keybindings.lua (lo escribe hyprland/install/basico/hotkeys.sh);
# hyprland/probar-capturas.sh comprueba que cada combinación de ese archivo aparezca aquí.
set -uo pipefail

# combinación | categoría | qué hace. Varias teclas de una misma combinación se separan con "/".
lista() {
    local combo categoria texto
    while IFS='|' read -r combo categoria texto; do
        [[ -n "$combo" ]] || continue
        printf '[%s] %s — %s\n' "$categoria" "$combo" "$texto"
    done << 'LISTA'
Super + Return|Aplicaciones|Abrir la terminal (Alacritty)
Super + E|Aplicaciones|Abrir el administrador de archivos (Nautilus)
Super + Space|Aplicaciones|Lanzador de aplicaciones (rofi)
Super + F1|Aplicaciones|Mostrar esta lista de combinaciones de teclas
Super + Shift + T|Aplicaciones|Cambiar el tema
Super + W|Ventanas|Cerrar la ventana activa (pide confirmación)
Super + F|Ventanas|Pantalla completa de la ventana activa
Super + T|Ventanas|Alternar ventana flotante o en mosaico
Super + left/right/up/down|Ventanas|Mover el foco entre ventanas
Super + Shift + left/right/up/down|Ventanas|Intercambiar la ventana activa de lugar
Super + J|Ventanas|Alternar la orientación de la próxima división
Super + clic izquierdo|Ventanas|Arrastrar para mover una ventana
Super + clic derecho|Ventanas|Arrastrar para cambiar el tamaño de una ventana
Super + 1 … 0|Espacios|Ir al espacio de trabajo del 1 al 10
Super + Shift + 1 … 0|Espacios|Llevar la ventana activa al espacio de trabajo del 1 al 10
Super + L|Sesión|Bloquear la pantalla
Super + M|Sesión|Menú de sesión (bloquear, cerrar sesión, suspender, reiniciar, apagar)
Print|Capturas|Captura de un área: eliges con el mouse, anotas y guardas (Satty)
Super + Print|Capturas|Captura de la pantalla completa
Super + Shift + Print|Capturas|Captura de la ventana activa
Ctrl + Print|Capturas|Copiar un área al portapapeles sin guardar archivo
Super + Ctrl + R|Grabación|Grabar la pantalla activa (monitor enfocado); la misma combinación detiene
Super + Shift + R|Grabación|Grabar un área elegida con el mouse; la misma combinación detiene
XF86AudioRaiseVolume/XF86AudioLowerVolume/XF86AudioMute|Sistema|Subir, bajar y silenciar el volumen
XF86MonBrightnessUp/XF86MonBrightnessDown|Sistema|Subir y bajar el brillo de la pantalla
LISTA
}

if [[ "${1:-}" == "--lista" ]]; then
    lista
    exit 0
fi

lista | rofi -dmenu -i -p 'Combinaciones de teclas' > /dev/null || exit 0
