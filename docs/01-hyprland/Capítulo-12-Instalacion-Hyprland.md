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
