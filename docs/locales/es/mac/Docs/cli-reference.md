# Referencia de integración de `zislactl`

**Español** | [Idiomas de la documentación](../../../README.md)

`zislactl` es el protocolo local compartido de estado de herramientas IA, scripts y tareas CI integradas con zisla. Escribe estado, uso y notificaciones como datos estructurados y los persiste mediante transacciones SQLite para evitar escrituras parciales. Aquí se definen proveedores, comandos y restricciones estables.

## Principios de diseño

- El estado se escribe localmente y nunca sube instrucciones, respuestas ni credenciales.
- Actualizaciones del mismo ID son idempotentes; los lectores ven el estado completo confirmado.
- Los nombres admiten alias compatibles pero se guardan en su forma canónica.

## Persistencia local y límites JSON

Tareas, uso y avisos viven en `~/Library/Application Support/zisla/ai-state.sqlite`. Las escrituras usan transacciones; el protocolo actual no escribe `ai-state.json`. Borrar tareas conserva uso.

`zislactl` acepta opciones documentadas y `list` imprime texto por líneas. Integraciones y configuración siguen usando JSON estructurado, incluidas sesiones JSON/JSONL externas y codificación/decodificación de ajustes, con sus propias reglas. La CLI usa argumentos, salida de texto y SQLite.

## Proveedores

| Valor | Alias |
| --- | --- |
| `claude` | `claude-code`, `claude-cli`, `claude-desktop` |
| `codex` | `openai-codex`, `codex-cli`, `codex-desktop` |
| `gemini` | `google-gemini`, `gemini-cli`, `gemini-code-assist` |
| `grok` | `grok-cli`, `xai` |
| `gpt` | `openai`, `chatgpt`, `openai-gpt` |
| `copilot` | `github-copilot`, `copilot-cli`, `copilot-chat` |
| `kimi` | `kimi-code`, `kimi-code-cli`, `kimi-vscode` |
| `qwen` | `tongyi`, `qwen-code`, `qwen-code-cli`, `qwen-vscode` |
| `coder` | `qoder`, `qoder-cli`, `qoderwork`, `qoderwork-cn`, `qoderwake`, `qwen-coder` |
| `zcode` | `z-code`, `zcode-cli`, `zcode-desktop`, `glm`, `glm-coding`, `z-ai`, `z.ai` |
| `trae` | `trae-work`, `traework`, `trae-solo`, `trae-cn` |
| `opencode` | `open-code`, `open_code` |
| `pi` | `pi-coding`, `pi-coding-agent`, `pi-cli`, `pi-agent` |
| `harness` | `harnext`, `harnext-cli`, `harness-cli` |
| `doubao` | `豆包` |
| `delta` | `delta-app`, `delta-desktop`, `zed-delta` |
| `orca` | `orca-desktop`, `orca-ide` |
| `workbuddy` | `workbuddy-desktop` |
| `workbuddy-ai` | `workbuddyai`, `workbuddy ai` |

WorkBuddy y WorkBuddy AI son productos distintos para los mercados nacional/internacional,
no versiones antigua/nueva de un cliente. Proveedores canónicos, almacenes, iconos y enlaces profundos
deben permanecer separados. Los registros históricos WorkBuddy con `harness` siguen legibles;
el proveedor no se renombra ni migra globalmente. Los ID de aviso de actividad usan
un límite explícito proveedor/tarea (`ai-active-workbuddy:<id>` o `ai-active-workbuddy-ai:<id>`),
para no confundir una tarea manual WorkBuddy con ID que empieza `ai-` con WorkBuddy AI.

La supervisión de IA muestra los bots de Rakazo Desktop en ejecución. Zisla lee los metadatos de tokens guardados en la base de datos PostgreSQL nativa de `~/Library/Application Support/Rakazo/stack` incluso con la aplicación de escritorio cerrada. El uso se atribuye a `pi`, incluye lecturas y escrituras de caché y cuenta los tokens medidos aunque el coste sea estimado. Grok Build: lee `turn_completed` desde `~/.grok/sessions/**/updates.jsonl` como uso por turno y mantiene la compatibilidad con los informes acumulativos antiguos. Conserva las fechas y los modelos originales sin duplicar el uso tras nuevos análisis o reinicios.

### Detección automática de Delta, Orca, WorkBuddy y WorkBuddy AI

- Delta lee metadatos indexados de hilos en streaming de `Library/Application Support/Delta/user_*/data.sqlite`
  y la base raíz antigua. Excluye hilos archivados, inactivos y obsoletos. El uso numérico viene
  del registro `app_model_usage_daily`, incluidas lecturas y escrituras de caché. Sin ese registro,
  la versión no informa uso automático ni calcula cifras a partir de conversaciones.
- Orca lee instantáneas locales `agent-hooks/last-status.json` y estado actual de turnos estructurados
  de `agent-session-journal.db`, incluidos perfiles y registros de turnos v1/v2/v3.
  Respeta revisiones más altas y orden original. Excluye sesiones completas, vencidas, remotas
  y de solo identidad. Rutas autoritativas de transcripción y directorios fijados de cuentas Claude/Codex
  también contribuyen tokens. Esas muestras conservan proveedor CLI y
  identidad del evento, evitando doble conteo del detector habitual. Las cachés de uso de Orca
  para toda la máquina no se importan deliberadamente como uso adicional.
- WorkBuddy lee su propia `~/.workbuddy/workbuddy.db` con proveedor `workbuddy`,
  icono WorkBuddy y enlaces `workbuddy://chat/<id>`. No inspecciona WorkBuddy AI.
- WorkBuddy AI lee estado, títulos, modelo y marcas de tiempo desde
  `~/.workbuddy-ai/workbuddy.db`, independientemente de `~/.workbuddy/workbuddy.db`.
  Excluye sesiones terminadas, eliminadas y obsoletas; el valor más reciente de `updated_at` y
  `last_activity_at` mantiene visibles las sesiones largas. Usa proveedor `workbuddy-ai`,
  icono WorkBuddy AI y enlaces `workbuddy-ai://chat/<id>`. Solo detecta sesiones:
  `session_usage.used` es ocupación de contexto y créditos no son USD/tokens, por lo que ninguno
  se importa como tokens facturados. El uso numérico manual se informa con `zislactl usage`.
- Todas las integraciones son de solo lectura y según disponibilidad; almacenes ausentes o incompatibles no aportan datos.
  No consultan cuerpos replicados de Delta ni mensajes del diario Orca. Usa `zislactl usage`
  para versiones o herramientas sin uso numérico registrado.

## Sintaxis de opciones

- Escribe `--key value` o `--key=value`. Cada opción aparece una vez por comando; repetirla produce error de uso, código 64.
- Un valor puede empezar con `--`, como `--detail --verbose`. Excepto indicadores del propio comando: `--failed` de `finish` y `--queued` de `update` nunca son valores. Así una variable vacía sin comillas en `--detail $DETAIL --failed` aún marca fallo. Pasa el literal como `--detail=--failed`.
- `--failed` y `--queued` son indicadores. Solos significan verdadero; `--failed=false` o `--failed false`, igual con `--queued`, los apagan. Otro valor es error de uso.

## `update`

Crea o sustituye una tarea con el mismo `id`.

```text
zislactl update --id <id> --provider <provider> --title <title>
  [--progress <0-100>] [--detail <text>] [--pid <process PID>]
  [--status <running|queued|blocked|error>] [--queued]
```

- Sin `--progress`, la interfaz muestra progreso indeterminado.
- `--pid` es opcional y solo se proporciona si el llamante identifica el proceso.
- `--status` informa ejecución, cola, espera de usuario o error durante ejecución.
- `--queued` equivale a `--status queued`; sin estado explícito, la tarea está en ejecución. Un `--status` explícito tiene prioridad sobre `--queued`.

## `finish`

```text
zislactl finish --id <id> [--failed] [--detail <text>]
```

Tareas correctas pasan a 100 %; las fallidas conservan su último progreso.

## `remove`

```text
zislactl remove --id <id>
```

Sale con código 65 si no existe la tarea.

## `clear`

```text
zislactl clear
```

Borra tareas y conserva historial y notificaciones.

## `list`

```text
zislactl list
```

Imprime estado, proveedor, título y porcentaje una línea cada vez.

## `usage`

```text
zislactl usage --provider <provider>
  --input-tokens <n> --output-tokens <n>
  [--cost <USD>] [--model <model>] [--timestamp <Unix seconds>]
```

El uso alimenta el gráfico de 12 horas y mapa 7x24.

## `notify`

```text
zislactl notify --title <title>
  [--detail <text>]
  [--kind <info|success|warning|error>]
  [--side <left|right>]
```

El aviso aparece del lado elegido y pausa el cierre al pasar el puntero.

## `message`

Envía un aviso a ambos lados: izquierda muestra logo y remitente, derecha desplaza el cuerpo.

```text
zislactl message --app <app> --sender <sender> --content <content>
  [--app-bundle-id <bundle id>]
```

Ejemplo:

```bash
zislactl message \
  --app "Messages" \
  --sender "Alice" \
  --content "Meet in the conference room at 7 PM" \
  --app-bundle-id com.apple.MobileSMS
```

- `--app`, `--sender` y `--content` son obligatorios; `--app-bundle-id` es opcional y ayuda a resolver el icono instalado.
- Se colapsan saltos y espacios sobrantes y se trunca a unos 48 caracteres con puntos suspensivos.
- Una transacción SQLite guarda ambas entradas `IslandNotice` sin cambiar `notify`.

## `card-update` / `card-list` / `card-remove`

Las tarjetas de estado enviadas con zislactl aparecen directamente en Inicio de la isla, con una acción rápida opcional.

```text
zislactl card-update --id <id> --title <title> --value <value>
  [--status <text>] [--ttl <1-604800 seconds>]
  [--open-https <URL> | --copy-ssh-target <[user@]host> |
   --copy-ssh-command <[user@]host> | --stop-tcp-port <1-65535>]
zislactl card-list
zislactl card-remove --id <id>
```

Cada actualización sustituye todos los campos del mismo ID. El ID empieza por una letra o un dígito ASCII y admite `.`, `_` y `-`, con un máximo de 64 bytes. El título y el valor ocupan una sola línea y tienen un máximo de 256 bytes cada uno. El estado opcional admite hasta 128 bytes. El límite es de 32 tarjetas activas. `--ttl` indica la duración desde la actualización en segundos enteros. Si no se indica, la tarjeta permanece hasta que se retira. `card-list` imprime un objeto JSON por tarjeta activa, con `expiresAt` en segundos Unix si existe. `card-remove` devuelve 65 si el ID no existe.

Cada tarjeta admite una acción opcional. Al pulsar su botón se abre un enlace HTTPS en el navegador predeterminado o se copia `[user@]host` o `ssh [user@]host` al portapapeles. La acción de TCP muestra el proceso y solicita confirmación. Zisla envía `SIGTERM` solo si comprueba que un único proceso escucha en ese momento, que pertenece a tu cuenta y que conserva la misma identidad. Ejecuta `zislactl` en el Mac donde esté abierto Zisla.

El ejemplo muestra una comprobación pendiente de un PR de GitHub. Sustituye OWNER y REPO por el propietario y el nombre del repositorio.

```bash
zislactl card-update --id github-pr-53 --title "GitHub PR #53" \
  --value "2/3" --status "Checks pending" --ttl 600 \
  --open-https https://github.com/OWNER/REPO/pull/53/checks
```

## `live-activity` (SDK local de actividades en vivo)

Las actividades en vivo usan el esquema JSON versionado `schemaVersion: 1` (máximo 16 KiB por solicitud, máximo 32 registros activos) y se muestran en la pestaña Inicio de la isla, con proyección opcional en la isla contraída (`--show-in-collapsed`).

```text
zislactl live-activity push|update --id <id> --source <source> --title <title> --value <value>
  [--subtitle <text>] [--symbol <SF Symbol>] [--progress <0-1>]
  [--tone <neutral|info|success|warning|error>] [--ttl <1-604800>]
  [--priority <-1000..1000>] [--show-in-collapsed] [--action-url <URL>]
zislactl live-activity remove --id <id>
zislactl live-activity list
```

- `zislactl` se conecta primero a `~/Library/Application Support/zisla/live-activity.sock` (`0600`, protegido contra enlaces simbólicos) y recurre limpiamente a SQLite cuando Zisla no está en ejecución. `zislactl` viene integrado en `Contents/Helpers/zislactl`: invocarlo desde `zisla-debug.app` apunta automáticamente a `~/Library/Application Support/zisla-debug/`; define `ZISLA_DEBUG=1` si usas un binario independiente.
- `push` crea o reemplaza la actividad; `update` actualiza un ID existente (código `65` si falta); `remove` elimina un ID existente (código `65` si falta); `list` imprime JSON Lines ordenado por prioridad y fecha.
- `actionURL` permite solo `https`, `http` o rutas `zisla://` autorizadas (`home`, `dashboard`, `settings`, `plugins`, `module`, `open`) sin credenciales, barras invertidas, espacios, traversal ni caracteres de control.
- El complemento oficial **Actividad en vivo** (`dev.zisla.live-activity`, categoría Desarrollo) está **desactivado por defecto** y debe activarse en Ajustes → Complementos antes de iniciar el socket o el servidor HTTP. La API HTTP JSON opcional en loopback (`127.0.0.1`) también está **desactivada por defecto** y puede activarse en Ajustes → Complementos → Actividad en vivo. Todas las rutas (`GET /v1/live-activities`, `POST /v1/live-activities`, `PUT /v1/live-activities/<id>`, `DELETE /v1/live-activities/<id>`) requieren `Authorization: Bearer <token>` comparado en tiempo constante con el token rotable `0600` de `~/Library/Application Support/zisla/live-activity.token`, validan el encabezado `Host`, limitan el cuerpo a 16 KiB (`413` para chunked o exceso) y aplican límites de concurrencia y frecuencia.

## `response-poll` / `response-wait` / `response-clear`

La opción «Aprobación y respuesta rápida de IA en la isla» (Ajustes → IA) está desactivada por defecto. Al activarla, las tareas de IA en espera (`blocked`) muestran controles de Permitir, Rechazar y respuesta rápida que encolan respuestas estructuradas en local para hooks de `zislactl`, sin leer prompts ni respuestas.

```text
zislactl response-poll [--id <id>] [--provider <provider>] [--since <Unix seconds>] [--consume]
zislactl response-wait (--id <id> | --provider <provider>) [--timeout <1-3600>] [--since <Unix seconds>]
zislactl response-clear [--id <id>] [--provider <provider>]
```

Las respuestas se guardan en SQLite (`task_responses`, límite de las 256 más recientes) y se imprimen como JSON Lines con `createdAt` en segundos Unix, `decision` (`allow|deny|reply`) y un `message` opcional de hasta 4096 bytes. `--consume` elimina las filas leídas de forma atómica; `response-wait` sale con código `75` si se agota el tiempo.

```bash
zislactl update --id build-42 --provider gemini --title "Deploy" --status blocked
zislactl response-wait --id build-42 --timeout 120
zislactl response-wait --provider cursor --timeout 120
```

## Códigos de salida

| Código | Significado |
| --- | --- |
| `0` | Éxito |
| `64` | Argumento o subcomando inválido |
| `65` | Error de datos, tarea ausente o base corrupta |
| `70` | Error del sistema de archivos u otro error de ejecución |
| `75` | Tiempo agotado esperando la respuesta de una tarea |
