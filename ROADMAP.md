# Roadmap — cachyos-install

## Objetivo general

Instalador reproducible basado en CachyOS + Omarchy + personalizaciones propias: funcional, fácil de operar y de mantener, y visualmente coherente (UEFI → GRUB → SDDM → wallpaper → Waybar → GTK → aplicaciones).

## Estado actual

- Estado: activo.
- Próxima acción: validar la instalación completa (base + Hyprland) en la laptop de pruebas.
- Próxima tarea de desarrollo (al retomarlo): estandarizar en todos los scripts el menú TUI estilo tasksel de `apps/install-apps.sh` (ver Fase 6).

## Fase 1 — Sistema base (`base/install-base.sh`)

- [x] Particionado BTRFS con subvolúmenes, pacstrap y repositorios CachyOS.
- [x] Snapper, grub-btrfs y rollback (`btrfs-rollback`).
- [x] GRUB y mkinitcpio.
- [x] El selector de disco responde al teclado cuando se lanza desde `install.sh`.
- [x] El asistente pide el nombre completo del usuario.
- [x] Cada pregunta del asistente tiene opción de regresar, y Cancelar nunca asigna un valor por defecto.
- [x] La zona horaria se detecta por IP y queda marcada como recomendada.
- [x] El idioma del sistema queda recomendado según el país detectado por IP.
- [x] El teclado queda recomendado según el idioma elegido.
- [x] Segunda confirmación, explícita, antes de borrar el disco.
- [x] El repositorio queda descargado en la carpeta del usuario y el primer inicio de sesión avisa cómo continuar.
- [ ] Instalación base validada en hardware real.

## Fase 2 — Escritorio Hyprland (`hyprland/`)

- [x] Instalador base modular: `install-hyprland-desktop.sh` con `install/basico`, `install/configuracion` e `install/rest`.
- [x] Instalador de aplicaciones separado: `install-hyprland-apps.sh`.
- [x] Monitoreo de cambios de Omarchy: `check-omarchy-updates.sh`.
- [x] Waybar, audio por aplicación, capturas de pantalla y monitores persistentes.
- [x] El instalador de aplicaciones escribe su log sin requerir root.
- [x] La sesión Hyprland, las aplicaciones y las carpetas del home siguen el idioma que dejó la instalación base (#50): módulos `idioma.sh` y `carpetas-usuario.sh`, `lib/idioma.sh` y `lib/paquetes.sh`. Validado en la laptop `le-fibex`; falta validarlo en una instalación limpia (base + Hyprland).
- [x] Login con YubiKey (módulos opcionales `yubikey`, `yubikey-login`, `yubikey-bloqueo`): `sudo` con llave o contraseña; bloqueo de pantalla y SDDM con contraseña y toque de la llave; bloqueo al sacarla; modo rescate desde el TTY (`rescate-yubikey.sh`). Validado en la laptop `le-fibex`; falta validarlo en una instalación limpia.
- [ ] YubiKey pendiente: SSH con la llave (#52); segunda llave, PIN y huella real (#53); mensajes propios en el bloqueo («pulsa la llave» / «debes tener la llave»).
- [ ] Escritorio y aplicaciones validados en hardware real.
- [ ] Issues abiertos: #2 (volumen), #3 (menú Pantalla y Energía), #4 (mover ventanas en dwindle).
- [ ] Protector de pantalla tipo matrix (`screensaver`, `cmatrix`) que se cierra sin clave; la clave se pide al cumplirse el tiempo de bloqueo (#3): abre una ventana por monitor y bloquea ambos (probado con `hyprland/probar-energia.sh` y en `le-fibex`, AMD, 2 monitores), pero en hardware las ventanas no quedan a pantalla completa (#57); falta corregirlo, comprobar el salto por inactividad (4 min protector, 5 min bloqueo) y validarlo en un equipo Intel (`le`).

## Fase 3 — Temas y experiencia visual

- [x] Sistema de temas, SDDM Astronaut y GRUB Astronaut.
- [ ] Auditoría completa de todos los temas.
- [ ] Revisión de los mapas SDDM y GRUB.
- [ ] Validación visual tema por tema.

## Fase 4 — Aplicaciones compartidas y Eww

- [x] kb-switch: se adopta la solución nativa de Omarchy.
- [x] cycle-window-size: descartado (sin implementación ni necesidad concreta).
- [ ] show-keys: Hyprland migra a la solución de Omarchy; Qtile mantiene la suya.
- [x] idle-settings: Qtile mantiene la suya; Hyprland usa hypridle/hyprlock con el menú «Pantalla y energía» (`idle-settings`).
- [ ] pomodoro: sin implementación; posible desarrollo futuro.
- [ ] Eww: migrar desde Qtile y convertirlo en aplicación compartida.

## Fase 5 — Qtile (X11)

- [x] Instalador y desinstalador de Qtile.
- Se mantiene como entorno alternativo; sin trabajo nuevo planificado.

## Fase 6 — Más adelante

- [ ] **Próxima tarea al retomar el desarrollo:** estandarizar en todos los scripts el menú TUI estilo tasksel de `apps/install-apps.sh` (`whiptail`, lista de grupos con casilla «personalizar», sin preguntas aparte). Hoy solo lo usa el instalador de aplicaciones: inventariar los scripts que piden selección, llevar el catálogo a datos como `lib/apps-catalogo.sh` y reutilizar `lib/apps-menu.sh`. Referencia: cómo lo resuelve Debian (`tasksel` dentro del debian-installer).
- [ ] Instalador en Rust: respaldo más seguro para la zona horaria, sin enviar la IP a un servicio de geolocalización (la IP con `ifconfig.me` y la zona desde una base de datos local; por validar).
- [ ] Telemetría del instalador: al terminar todos los issues actuales, evaluar cómo hacerla usando GitHub y si genera costos.
- [ ] Instalador multidioma (en el instalador en Rust): español e inglés, cada uno con sus variantes; el idioma se elige o se detecta al inicio, antes de la zona horaria. Hoy el instalador está solo en español de Venezuela. La primera pantalla debe ser bilingüe y dejar elegir, porque el idioma detectado por IP es solo una recomendación.

## Regla de calidad

Rama → desarrollo → validación → documentación → commit → push → PR → merge a `main` → borrar la rama.

## Bloqueos

- Ninguno en el código. La validación en hardware depende de la laptop de pruebas.
