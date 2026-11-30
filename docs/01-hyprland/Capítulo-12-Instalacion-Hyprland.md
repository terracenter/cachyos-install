# Capítulo 12 - Instalación Hyprland (Actualización)

## Gestión visual de monitores

El proyecto utiliza `nwg-displays` para la administración visual y persistente de monitores.

A diferencia de versiones anteriores, ya no se utiliza `hypr-monitor-workspaces` ni se asignan automáticamente grupos fijos de espacios de trabajo según la cantidad de pantallas conectadas.

### Capacidades

- Organización visual de monitores.
- Selección del monitor principal.
- Soporte para laptops, estaciones de trabajo y configuraciones multi-monitor.
- Persistencia de la distribución entre reinicios.
- Conservación de la configuración cuando las mismas pantallas vuelven a detectarse.

### Abrir el configurador de monitores

```bash
nwg-displays
```

### Validar instalación

```bash
which nwg-displays
```

Resultado esperado:

```text
/usr/bin/nwg-displays
```

### Archivos utilizados por Hyprland

```text
~/.config/hypr/monitors.lua
~/.config/hypr/workspaces.lua
```

Estos archivos son creados por el instalador para permitir configuraciones persistentes de monitores y espacios de trabajo.

### Flujo recomendado

1. Abrir `nwg-displays`.
2. Organizar visualmente los monitores.
3. Seleccionar el monitor principal.
4. Aplicar y guardar la configuración.
5. Reiniciar sesión o reiniciar el equipo.
6. Verificar que la distribución se conserve.

### Configuración de workspaces

La asignación de espacios de trabajo es responsabilidad del usuario.

El instalador no impone rangos fijos de workspaces por monitor y no realiza reasignaciones automáticas cuando se conectan o desconectan pantallas.

La distribución queda asociada a la configuración guardada mediante `nwg-displays`.

## Capturas de pantalla

El instalador incluye herramientas de captura integradas para Hyprland.

### Dependencias

Las capturas utilizan:

- grim
- slurp
- satty

### Atajos disponibles

#### Captura de área

```text
Print
```

## Idioma de la sesión, de las aplicaciones y de las carpetas

El idioma lo elige la instalación base (`/etc/locale.conf`; el menú recomienda uno según el país detectado por IP y se puede cambiar). El instalador de Hyprland **no pregunta ni fija ningún idioma**: lee el del sistema y lo lleva a la sesión, a las aplicaciones y a las carpetas del home. Ningún idioma está escrito a mano en los scripts, así que sirve para cualquiera (`es_VE`, `en_US`, `pt_BR`, `fr_FR`…).

### Qué hace cada módulo

| Módulo | Qué hace |
|---|---|
| `install/configuracion/idioma.sh` | Genera el locale si falta y escribe `LANG` para la sesión por dos vías: `~/.config/uwsm/env.d/50-idioma` (lo carga `uwsm`) y `~/.config/hypr/modules/idioma.lua` con `hl.env("LANG", …)` (cubre el arranque sin `uwsm`). Luego completa los paquetes de idioma de lo ya instalado. |
| `install/configuracion/carpetas-usuario.sh` | Renombra las carpetas del home (Escritorio, Documentos, Descargas…) al idioma del sistema y mueve su contenido. |
| `lib/paquetes.sh` (`pkg_install`) | Instala con `paru` (instalador estándar tras la base; `pacman` solo de respaldo) y después instala los paquetes de idioma del locale del sistema. Lo usan los instaladores de aplicaciones. |
| `lib/idioma.sh` | Descubre los paquetes de idioma con `pacman -Slq` (`*-i18n-<idioma>`, `*-l10n-<idioma>`, `*-langpack-<idioma>`…), con preferencia por la variante exacta del país. Nunca hace fallar al instalador. |

`idioma.sh` y `carpetas-usuario.sh` se ejecutan al final de `install-hyprland-desktop.sh`. Son idempotentes: una segunda corrida no cambia nada.

### Carpetas del home

Los nombres no se escriben a mano: los calcula la herramienta oficial `xdg-user-dirs-update --dummy-output`. Por cada carpeta que cambia de nombre:

- la carpeta vieja no existe: se crea la nueva;
- la nueva no existe: se **mueve** la vieja entera, con su contenido;
- la nueva existe y está vacía: se reemplaza;
- las dos tienen contenido: no se toca nada y el módulo avisa para unirlas a mano.

Las rutas personalizadas (fuera del home) se respetan. `xdg-user-dirs-gtk-update` (la pieza de Mate/GNOME) no mueve las carpetas que tienen contenido; por eso este módulo existe.

Para ver qué haría sin tocar nada:

```bash
CARPETAS_DRY_RUN=1 bash hyprland/install/configuracion/carpetas-usuario.sh
```

### Validar

```bash
echo "$LANG"; xdg-user-dir DOCUMENTS; cat ~/.config/user-dirs.locale; cat ~/.config/uwsm/env.d/50-idioma
```

Resultado esperado con `es_VE.UTF-8` (los valores cambian con el idioma):

```text
es_VE.UTF-8
/home/<usuario>/Documentos
es_VE
export LANG=es_VE.UTF-8
```

### Error común: una aplicación sigue en inglés

Las aplicaciones que ya estaban abiertas conservan el entorno y las rutas con las que arrancaron. Cierra sesión y vuelve a entrar. En la validación en la laptop `le-fibex`, Firefox apareció en inglés tras iniciar sesión y pasó a español al cerrarlo por completo (todas las pestañas) y abrirlo de nuevo.

## Login con YubiKey (módulos opcionales)

Los módulos de la YubiKey no se instalan solos: hay que nombrarlos.

| Módulo | Qué hace |
|---|---|
| `yubikey` | Instala `pcscd`, `ccid`, `libfido2`, `ykman` y Yubico Authenticator, y activa `pcscd.socket`. |
| `yubikey-login` | Instala `pam-u2f`, registra la llave y agrega `pam_u2f` a `sudo`, `hyprlock` y `sddm`. |
| `yubikey-bloqueo` | Crea la regla de udev que bloquea la pantalla al sacar la llave. |

```bash
bash hyprland/install-hyprland-apps.sh yubikey yubikey-login yubikey-bloqueo
```

### Cómo agrega la llave a PAM

`lib/pam-u2f.sh` escribe una línea `auth ... pam_u2f.so cue origin=pam://cachyos-install appid=pam://cachyos-install`. La posición depende del modo, porque PAM ejecuta las líneas en orden:

| Modo | Servicios | Posición | Resultado |
|---|---|---|---|
| `sufficient` | `sudo` | Antes de la primera línea `auth` | Llave **o** contraseña |
| `required` | `hyprlock`, `sddm` | Después de la última línea `auth` (las `-auth` no cuentan) | Contraseña **y** llave |

- Qué servicios van en `required` lo decide `PAMU2F_REQUERIDOS` (por defecto `hyprlock sddm`; vacío = todos en `sufficient`).
- El `origin` y el `appid` son fijos porque `pam_u2f` usaría `pam://$HOSTNAME` y la laptop no tiene hostname estable. Deben ser los mismos al registrar (`pamu2fcfg`) y en PAM; si difieren, no autentica.
- El registro queda en `~/.config/Yubico/u2f_keys`. Sin registro el módulo **no toca PAM**.
- Antes de cambiar un archivo se guarda `/etc/pam.d/<servicio>.bak-cachyos-install` (una sola vez: la copia original se conserva).
- Es idempotente: si el archivo ya está como lo dejaría el instalador, dice `ya tiene pam_u2f (<modo>)` y no escribe. Si un servicio estaba en otro modo, lo migra.
- En SDDM las líneas `-auth optional` del llavero (`pam_gnome_keyring`, `pam_kwallet5`) quedan **después** de la llave.

Al dejar un servicio en `required`, el instalador avisa cómo rescatarse: TTY (`Ctrl+Alt+F3`) y `bash hyprland/rescate-yubikey.sh`. El procedimiento completo está en el Capítulo 14, «Llave YubiKey: sudo, bloqueo y SDDM».

### Validar

```bash
grep -c pam_u2f /etc/pam.d/sudo /etc/pam.d/hyprlock /etc/pam.d/sddm
ls -l ~/.config/Yubico/u2f_keys /etc/udev/rules.d/90-yubikey-bloqueo.rules
```

Resultado esperado: `1` en cada archivo de PAM y los dos archivos listados.

### Pruebas automáticas

`hyprland/probar-pkg-install.sh` prueba los módulos con `/etc/pam.d` simulado, sin tocar el sistema: el orden de las líneas, los modos, la migración de `sufficient` a `required`, la idempotencia, el llavero de SDDM, el aviso de rescate y el script de rescate (restaura, no repite, sin copia, `sudo` que falla, sin sesión gráfica, líneas de 32 caracteres o menos).

```bash
bash hyprland/probar-pkg-install.sh
```
