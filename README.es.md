![Sparekey permite que tu agente de IA desbloquee tu Mac, haga el trabajo y lo vuelva a bloquear](docs/assets/banner.png)

Sparekey es una CLI de macOS que permite a un agente de IA desbloquear tu propio Mac con la sesión iniciada, ocultar la pantalla mientras trabaja y volver a bloquear el Mac al terminar la tarea.

[English](README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-CN.md) · Español

## Cómo funciona

1. El agente ejecuta `sparekey unlock`. Un helper firmado que se ejecuta como tu usuario verifica la pantalla de bloqueo, introduce la contraseña guardada en tu llavero de inicio de sesión y cubre tus pantallas.
2. El agente trabaja bajo la cubierta. Sus capturas de pantalla ven el escritorio; quien esté frente al Mac ve la cubierta.
3. El agente ejecuta `sparekey lock` con el token de su desbloqueo. Si vuelves antes, elige **Take Control** y confirma con Touch ID o tu contraseña. Recuperas la pantalla y el agente ya no puede volver a bloquear el Mac.

![La cubierta de Sparekey mientras trabaja un agente](docs/assets/cover.png)

## Requisitos

- macOS 13 o posterior, con tu propia cuenta ya iniciada. Sparekey no puede desbloquear FileVault al arrancar, iniciar sesión por nadie ni desbloquear otra cuenta.
- Xcode Command Line Tools con Swift 5.9 o posterior. Homebrew compila Sparekey desde el código fuente.
- Una terminal local en el Mac desbloqueado para setup. Ejecútalo como tu usuario normal, sin `sudo`.

## Instalación

```sh
brew install yoonpooh/tap/sparekey
sparekey setup
sparekey doctor
```

Setup firma una copia del helper, guarda tu contraseña en el llavero de inicio de sesión, inicia un LaunchAgent por usuario y pregunta qué skills de agente instalar. Añade `--skill codex`, `--skill claude`, `--skill claude,codex` o `--no-skill` para omitir la pregunta.
Escribe la contraseña solo en las solicitudes ocultas de setup. Si macOS pide usar la clave de firma, elige **Permitir**, no **Permitir siempre**. Cuando setup lo indique, activa el helper en Ajustes del Sistema > Privacidad y seguridad > Accesibilidad.

Cuando `sparekey doctor` termina con `All checks passed.`, el agente puede usar Sparekey. Inicia una conversación nueva con el agente para que cargue la skill.

Para compilar desde el código fuente, clona este repositorio y ejecuta `swift build -c release` y después `.build/release/sparekey setup`. Setup instala el helper en `~/Library/Application Support/sparekey/bin/sparekey`; enlázalo en un directorio de tu `PATH` para ejecutar `sparekey` por su nombre.

## Actualizar desde 0.3.17

```sh
brew upgrade sparekey
sparekey setup
sparekey doctor
sparekey --version
```

Hasta que ejecutes setup, los comandos fallan con `helper_version_mismatch` porque el helper en segundo plano sigue siendo 0.3.17. Setup lo reemplaza firmado con la misma identidad que antes; si lo configuraste con `--identity NAME`, vuelve a pasar esa opción.
Si el helper aún puede leer la contraseña guardada, setup no la vuelve a pedir. Si setup indica que Accesibilidad no está activada, sigue sus instrucciones.
Las skills que instaló 0.3.17 se actualizan sin preguntar. Una skill que editaste pide confirmación y conserva `SKILL.md.bak`.
La actualización termina cuando doctor acaba con `All checks passed.` y la versión muestra `sparekey 2.0.0`. Después, inicia una conversación nueva con el agente.

## Uso

La skill instalada indica al agente cuándo desbloquear y cómo terminar. Para hacerlo a mano en un Mac bloqueado:

```sh
sparekey probe --json
sparekey unlock --json
sparekey lock --lock-token "$TASK_LOCK_TOKEN" --json
```

`probe` activa la pantalla y comprueba el campo de inicio de sesión sin tocar la contraseña. Un `unlock` correcto devuelve un `lockToken`; mantenlo en privado y pásalo a `lock` al terminar la tarea. Si `probe` ya devuelve `state: "unlocked"` con un token, omite `unlock`.
`TASK_LOCK_TOKEN` es un marcador para ese token, no un ajuste. No vuelvas a bloquear un Mac que encontraste desbloqueado, nunca uses `--force` para terminar una tarea y, ante `relock_revoked`, deja el Mac como está.

La [referencia de la CLI](docs/CLI.md) enumera todos los comandos, opciones, campos JSON y códigos de salida. Las opciones sustituyen a un archivo de configuración: `unlock --no-cover` omite la cubierta una vez, `setup --reset-password` reemplaza la contraseña guardada y `sparekey skill install --agent codex` añade una skill más tarde.

## Seguridad

Lee la [política de seguridad](SECURITY.md) antes de instalar.

- Cualquier proceso que se ejecute como tu usuario puede pedir al helper que desbloquee, así que usa Sparekey solo en una cuenta personal de confianza. Escucha en un socket local privado, nunca en la red.
- El helper comprueba la sesión de consola, el `loginwindow` firmado por Apple, el nombre de la cuenta y el campo seguro de contraseña antes de leer la contraseña, y la envía como máximo una vez por intento. Un límite de 30 segundos y un cortacircuitos detienen los intentos repetidos.
- La cubierta oculta tus pantallas, pero no es un bloqueo; alguien frente al Mac aún puede escribir a ciegas. Los tokens también caducan cuando termina la retención de pantalla de 60 minutos, el Mac se bloquea o el helper se reinicia.
- Nunca pongas tu contraseña en el chat, en argumentos de comandos ni en variables de entorno, y mantén los tokens fuera de los registros.

## Solución de problemas

Empieza con `sparekey doctor`. Comprueba la instalación y los permisos, no si la pantalla de bloqueo actual se puede desbloquear.

| Código | Qué hacer |
| --- | --- |
| `not_set_up`, `helper_not_running`, `helper_version_mismatch` | Ejecuta `sparekey setup` en una terminal local. |
| `accessibility_missing` | Activa el helper en Privacidad y seguridad > Accesibilidad. Si ya está activado, quítalo, añádelo de nuevo y vuelve a ejecutar setup. |
| `credential_unavailable` | Vuelve a ejecutar setup localmente e introduce la contraseña si la pide. |
| `breaker_tripped`, `unlock_not_confirmed` | Detente. Si cambiaste la contraseña, ejecuta `sparekey setup --reset-password` localmente. |
| `rate_limited` | Espera 30 segundos. No reintentes en bucle. |
| `login_account_mismatch`, `login_window_unsupported`, `field_not_ready` | Detente y lee el error. No se escribe nada en un campo no verificado. |
| `relock_revoked` | Tomaste el control. Deja el Mac como está. |
| `display_sleep_not_confirmed` | El Mac puede estar ya bloqueado. Consulta `sparekey status` antes de hacer nada más. |

La [skill del agente](skills/sparekey/SKILL.md) describe la recuperación limitada de diálogos que el agente puede intentar. Un probe fallido nunca envía una contraseña.

## Desinstalación

Ejecuta `sparekey uninstall` en una terminal local y después `brew uninstall sparekey`. La desinstalación elimina el helper, la contraseña guardada, el LaunchAgent, los archivos de ejecución y las skills que instaló Sparekey. Conserva la identidad de firma, la entrada de Accesibilidad y las skills que editaste.

## Desarrollo

```sh
scripts/check.sh
python3 scripts/render-assets.py
```

`scripts/check.sh` ejecuta todas las comprobaciones de CI sin tocar el helper instalado ni el estado de bloqueo. Vuelve a ejecutar `scripts/render-assets.py` después de cambiar la marca de la llave, la cubierta o el banner; redibuja las imágenes de `docs/assets` con el mismo código que usa el helper. El [renderizador del brillo](scripts/render-shimmer/README.md) muestrea la animación de la cubierta fuera de pantalla. El [experimento de firma](scripts/spike/README.md) cambia el estado local del llavero y del LaunchAgent, así que ejecútalo solo a propósito.

Consulta el [registro de cambios](CHANGELOG.md) para ver el historial de versiones. El enfoque de la pantalla de bloqueo se inspiró en [Cindy](https://github.com/makecindy/cindy); Sparekey es una implementación independiente.

## Licencia

[MIT](LICENSE), copyright yoonpooh.
