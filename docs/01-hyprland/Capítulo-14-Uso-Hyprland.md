# Capítulo 14: Uso de Hyprland

[← Cap. 13: Configuración de Waybar](Capítulo-13-Configuracion-Waybar.md) · [Índice](../_index.md) · [Cap. 15: Gestión de paquetes →](../02-aplicaciones/Capítulo-15-Gestion-Paquetes.md)

## Introducción

Esta referencia describe los atajos implementados y validados por el proyecto. La tecla modificadora principal es **Super**, normalmente identificada con el logotipo de Windows.

Los atajos se generan desde:

```text
hyprland/install/basico/hotkeys.sh
```

La configuración instalada se encuentra en:

```text
~/.config/hypr/modules/keybindings.lua
```

Después de cambiar el archivo generado:

```bash
hyprctl reload
hyprctl configerrors
```

## Aplicaciones

| Atajo | Acción |
|---|---|
| `Super + Enter` | Abrir Alacritty |
| `Super + E` | Abrir Nautilus |
| `Super + Space` | Abrir Rofi |

El selector de temas está disponible con `Super + Shift + T` o mediante el comando:

```bash
theme-switcher
```

Si se añade un atajo para esta función, debe documentarse únicamente después de implementarlo y validarlo.

## Gestión de ventanas

| Atajo | Acción |
|---|---|
| `Super + W` | Solicitar confirmación y cerrar la ventana activa |
| `Super + T` | Alternar entre mosaico y ventana flotante centrada |
| `Super + F` | Alternar pantalla completa |
| `Super + J` | Alternar la orientación del nodo Dwindle |
| `Super + clic izquierdo` | Arrastrar una ventana |
| `Super + clic derecho` | Redimensionar una ventana |

### Cierre seguro

`Super + W` abre un diálogo de Rofi con las opciones **No** y **Sí**. La acción usa el dispatcher Lua:

```lua
hl.dsp.window.close()
```

Esto evita el uso de la sintaxis histórica `killactive`, incompatible con la configuración Lua actual.

### Mosaico y flotante

`Super + T` ejecuta el helper:

```text
~/.local/bin/toggle-window-float
```

Comportamiento:

```text
Ventana en mosaico
→ activa modo flotante
→ establece un tamaño de 1100 × 700
→ centra la ventana

Ventana flotante
→ vuelve al mosaico
```

El tamaño se establece con `relative = false` para evitar un crecimiento acumulativo.

### Orientación Dwindle

`Super + J` cambia la orientación horizontal o vertical del nodo Dwindle. El proyecto habilita:

```lua
preserve_split = true
```

Sin esa opción, Hyprland puede recalcular la división y ocultar visualmente el efecto.

## Foco e intercambio de ventanas

| Atajo | Acción |
|---|---|
| `Super + ←` | Enfocar ventana a la izquierda |
| `Super + →` | Enfocar ventana a la derecha |
| `Super + ↑` | Enfocar ventana superior |
| `Super + ↓` | Enfocar ventana inferior |
| `Super + Shift + ←` | Intercambiar con la ventana de la izquierda |
| `Super + Shift + →` | Intercambiar con la ventana de la derecha |
| `Super + Shift + ↑` | Intercambiar con la ventana superior |
| `Super + Shift + ↓` | Intercambiar con la ventana inferior |

Las combinaciones con `Shift` reorganizan el árbol Dwindle. No representan mitades fijas de la pantalla.

## Espacios de trabajo

| Atajo | Acción |
|---|---|
| `Super + 1` a `Super + 9` | Ir al espacio 1 a 9 |
| `Super + 0` | Ir al espacio 10 |
| `Super + Shift + 1` a `Super + Shift + 9` | Mover la ventana al espacio 1 a 9 |
| `Super + Shift + 0` | Mover la ventana al espacio 10 |

El instalador asigna cinco espacios de trabajo por monitor. La asignación se actualiza cuando cambia la lista de monitores.

## Bloqueo y sesión

| Atajo | Acción |
|---|---|
| `Super + L` | Bloquear con Hyprlock |
| `Super + M` | Abrir menú de energía y sesión |

### Menú de energía

El menú contiene:

- Bloquear.
- Cerrar sesión.
- Suspender.
- Hibernar.
- Reiniciar.
- Apagar.
- Cancelar.

Las acciones que interrumpen el trabajo piden confirmación.

En equipos de producción, evita cerrar sesión o reiniciar salvo que sea imprescindible. Para aplicar cambios de Hyprland usa primero:

```bash
hyprctl reload
```

## Pantalla y energía

El brillo reducido, el protector de pantalla, el bloqueo por inactividad, el apagado de pantalla y la suspensión los ejecuta `hypridle`, que lee `~/.config/hypr/hypridle.conf`. El instalador escribe ese archivo con valores iniciales: brillo reducido a los 2 minutos (solo en equipos con pantalla con brillo regulable, como una laptop), protector de pantalla a los 4, bloqueo a los 10, apagado de pantalla a los 15 y ninguna suspensión automática.

Para cambiarlos abre «Pantalla y energía» desde el lanzador de aplicaciones (`Super + Espacio`) o con:

```bash
~/.local/bin/idle-settings
```

El menú pregunta, en este orden:

- Tiempo de bloqueo: 1 a 5, 10, 15, 20, 30, 60 o 120 minutos, o Nunca.
- Tiempo del protector de pantalla (mismas opciones): debe activarse antes del bloqueo; con Nunca no hay protector.
- Tiempo del brillo reducido (mismas opciones): debe ser menor que el del protector, o que el del bloqueo si no hay protector. Baja el brillo al 10 % y lo restaura al mover el mouse o pulsar una tecla.
- Acción de energía: Suspender, Hibernar (solo si el equipo tiene swap y soporta hibernación) o Ninguna.
- Tiempo de la acción, que debe ser mayor que el de bloqueo.

La pantalla se apaga 5 minutos después del bloqueo; si ese momento coincide o pasa de la hora de la acción de energía, no se apaga aparte. Con el bloqueo en Nunca tampoco se bloquea antes de suspender. Al terminar, el menú reescribe `hypridle.conf`, reinicia `hypridle` y guarda los valores en `~/.config/hypr/idle/` para conservarlos entre sesiones.

### Protector de pantalla

El protector es una lluvia de `cmatrix` en una terminal `alacritty` (clase `org.cachyos.screensaver`) abierta en **cada monitor**. El objetivo es pantalla completa, pero hoy en `le-fibex` las ventanas salen más pequeñas que el monitor (issue #57); el bloqueo sí cubre todos los monitores. Se cierra con una tecla o al mover el mouse, y al cerrarse una ventana se cierran todas. Al abrirse la ventana del protector, Hyprland da por reiniciada la inactividad; por eso `hypridle.conf` lleva además unos listeners con `ignore_inhibit` que cierran el protector cuando hay actividad real y que, mientras está abierto, bloquean, apagan la pantalla y suspenden a la hora elegida. Cerrar el protector no pide contraseña: se pide solo cuando pasa el tiempo de bloqueo que elegiste, y con el bloqueo en Nunca no se pide por inactividad. Mientras no llegue ese tiempo, cualquiera puede volver al escritorio; si te vas a levantar, bloquea con `Super + L`. Para probar el protector sin esperar (con `--bloquear` pide la contraseña al cerrarlo):

```bash
~/.local/bin/screensaver --bloquear
```

Limitaciones: para recorrer los monitores necesita `hyprctl` y `jq` (sin ellos abre una sola ventana en el monitor activo); y el cursor del mouse sigue visible. `hyprlock` no admite dibujar nada encima de la pantalla de bloqueo (protocolo `ext-session-lock`), por eso el protector corre antes del bloqueo y no sobre él.

Si ya tienes un `hypridle.conf` propio (sin la primera línea «Generado por idle-settings»), ni el instalador ni el menú lo tocan. Para usar el menú, renombra tu archivo.

## Pantalla de bloqueo

El bloqueo muestra hora, fecha y un campo de contraseña. La firma es configurable desde:

```bash
~/.local/bin/lockscreen-settings
```

Modos disponibles:

- Firma gráfica privada.
- Firma gráfica más Fortune.
- Firma de texto.
- Firma de texto más Fortune.
- Fortune solamente.
- Ocultar contenido adicional.

La firma gráfica privada se busca en:

```text
~/.local/share/hyprlock/company-signature.png
```

No se almacena en Git.

## Llave YubiKey: sudo, bloqueo y SDDM

Esta sección aplica solo si instalaste los módulos opcionales `yubikey-login` y `yubikey-bloqueo` (ver el Capítulo 12). Con ellos, la YubiKey queda como segundo paso del bloqueo de pantalla y de SDDM.

### Qué es la llave y qué no es

- La YubiKey 5C NFC **no tiene lector de huella**. El «toque» es un sensor que detecta que hay un dedo encima: sirve cualquier dedo y solo prueba que una persona está presente.
- Una huella real exigiría una YubiKey Bio o `fprintd` en la laptop. No está en este instalador.

### Cómo se entra en cada servicio

| Servicio | Qué pide | Si falta la llave |
|---|---|---|
| `sudo` | La llave **o** la contraseña | Entras con la contraseña |
| Bloqueo de pantalla (`hyprlock`) | La contraseña **y** tocar la llave | No entras |
| SDDM (pantalla de inicio de sesión) | La contraseña **y** tocar la llave | No entras |

El orden es siempre el mismo: **primero escribes la contraseña y luego tocas la llave**. Tras la contraseña, en el bloqueo de pantalla aparece `Please touch the FIDO authenticator` y la luz de la llave parpadea: ahí la tocas. Ese texto lo pone `pam_u2f` (opción `cue`); cambiarlo o avisar «no hay llave» no está hecho todavía.

En SDDM la contraseña se escribe siempre. Por eso el llavero de GNOME (`gnome-keyring`) se abre igual que antes: recibe esa contraseña. Con «solo la llave» quedaría cerrado.

### Bloqueo al sacar la llave

Si sacas la YubiKey con la sesión abierta, la pantalla se bloquea sola. Para volver a entrar necesitas la contraseña y la llave conectada. Si ya estaba bloqueada, no pasa nada.

Cómo funciona: una regla de udev (`/etc/udev/rules.d/90-yubikey-bloqueo.rules`) ejecuta `loginctl lock-sessions` al detectar que se retiró un dispositivo USB del fabricante `1050` (Yubico). `hypridle` recibe la orden y lanza `hyprlock`, igual que el bloqueo por inactividad. La regla busca en `PRODUCT` porque `ID_VENDOR_ID` e `ID_MODEL_ID` solo existen al conectar, no al sacar.

### Modo rescate: perdí la llave o no la tengo

Con la llave exigida, si la pierdes o se daña no podrías pasar el bloqueo. La salida es la consola de texto (TTY), que usa `login` y **no pide la llave**.

1. En la pantalla bloqueada pulsa `Ctrl + Alt + F3`. Aparece una pantalla de texto con `login:`.
2. Escribe tu usuario y tu contraseña.
3. Corre el script de rescate (te pide la contraseña de `sudo`):

   ```bash
   bash ~/cachyos-install/hyprland/rescate-yubikey.sh
   ```

4. Anota la tecla que el script indica al final y vuelve con ella. En la laptop `le-fibex` es `Ctrl + Alt + F1`.
5. En la pantalla bloqueada escribe **solo la contraseña**. Ya no pide la llave.

El script restaura `hyprlock` y `sddm` desde las copias `/etc/pam.d/<servicio>.bak-cachyos-install` que hizo el instalador. No toca `sudo`.

Salida de ejemplo, cuando restaura (las líneas son cortas porque la consola de texto de la laptop mide unos 32 caracteres y corta las largas):

```text
=== Rescate YubiKey
  ✔ hyprlock: restaurado
  ✔ sddm: restaurado
=== VUELVE con Ctrl+Alt+F1
    y escribe tu contraseña
=== Para exigir la llave:
    módulo yubikey-login
```

Si un servicio no tiene copia dice `sin copia, no se toca`; si ya estaba restaurado dice `ya estaba restaurado`. Si no encuentra la sesión gráfica, sugiere `Ctrl + Alt + F1 (o F2)`.

Si el script falla (`✘ ... NO se pudo restaurar`) imprime el comando manual, que son tres líneas:

```bash
sudo cp -p \
  /etc/pam.d/hyprlock.bak-cachyos-install \
  /etc/pam.d/hyprlock
```

Para volver a exigir la llave después del rescate:

```bash
bash ~/cachyos-install/hyprland/install-hyprland-apps.sh yubikey-login
```

### Límites de seguridad (leer)

- La consola de texto y SSH aceptan la contraseña sin la llave. Es la puerta de rescate y también la deja abierta a quien conozca la contraseña.
- La laptop `le-fibex` no tiene cifrado de disco (LUKS). La llave protege contra alguien que sabe tu contraseña y se sienta frente al equipo; no protege contra el robo del equipo.
- Hay una sola llave registrada. Si se pierde, el rescate de arriba es la salida. Registrar una segunda llave está en la investigación pendiente (issue #53).

### Error común: `FIDO_ERR_OPERATION_DENIED` al registrar

Al registrar la llave, el instalador pide tocarla cuando parpadee. Si el toque no llega a tiempo, `pamu2fcfg` termina con `FIDO_ERR_OPERATION_DENIED`. No es un daño: el instalador reintenta hasta 3 veces. Pulsa Enter, espera el parpadeo y toca la llave con el dedo.

## Teclas multimedia

| Tecla | Acción |
|---|---|
| Subir volumen | Aumentar 5 % con límite de 100 % |
| Bajar volumen | Reducir 5 % |
| Silenciar | Alternar silencio del dispositivo de salida |
| Subir brillo | Aumentar 5 % |
| Bajar brillo | Reducir 5 % |

Estas teclas usan `wpctl` y `brightnessctl`. Algunas se mantienen activas con la pantalla bloqueada mediante `locked = true`.

## Temas

Abre el selector:

```bash
theme-switcher
```

El selector muestra únicamente temas cuya paleta tiene todos los colores obligatorios. Al elegir uno:

- se actualizan colores;
- se actualiza el fondo;
- se guarda el tema activo;
- se recarga Hyprland;
- Waybar recarga su CSS automáticamente.

Comprueba el estado:

```bash
cat ~/.config/omarchy/current/theme
pgrep -af swaybg
pgrep -af waybar
```

Debe existir una instancia de `swaybg` y una de Waybar.

## Referencia rápida

```text
Aplicaciones
  Super + Enter              Terminal
  Super + E                  Archivos
  Super + Space              Rofi

Ventanas
  Super + W                  Cerrar con confirmación
  Super + T                  Flotante centrado / mosaico
  Super + F                  Pantalla completa
  Super + J                  Alternar división Dwindle
  Super + Flechas            Cambiar foco
  Super + Shift + Flechas    Intercambiar ventanas
  Super + clic izquierdo     Mover
  Super + clic derecho       Redimensionar

Espacios de trabajo
  Super + 1...0              Cambiar de espacio
  Super + Shift + 1...0      Mover ventana a espacio

Sesión
  Super + L                  Bloquear
  Super + M                  Menú de energía
```

## Diagnóstico

### Un atajo no responde

```bash
grep -n 'hl.bind' ~/.config/hypr/modules/keybindings.lua
hyprctl configerrors
```

### La combinación llega a la aplicación

Si una terminal imprime caracteres al pulsar una combinación, normalmente el atajo no fue cargado. Regenera el módulo y recarga:

```bash
cd ~/cachyos-install
bash hyprland/install/basico/hotkeys.sh
hyprctl reload
hyprctl configerrors
```

### `Super + J` no muestra cambios

Comprueba:

```bash
hyprctl getoption dwindle:preserve_split
```

Debe indicar que la opción está activada.

### `Super + T` aumenta demasiado la ventana

Comprueba que el helper use:

```lua
relative = false
```

No uses un incremento relativo para establecer el tamaño absoluto.

## Referencias

- Hyprland Wiki, dispatchers: <https://wiki.hypr.land/0.56.0/Configuring/Dispatchers/>
- Hyprland Wiki, Dwindle: <https://wiki.hypr.land/0.56.0/Configuring/Layouts/Dwindle-Layout/>
- Omarchy Manual, hotkeys: <https://learn.omacom.io/2/the-omarchy-manual/53/hotkeys>
