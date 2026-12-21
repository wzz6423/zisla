# zisla

**Español** | [Idiomas de la documentación](../README.md)

**zisla es un espacio de trabajo nativo de macOS que aparece cuando lo necesitas y luego se aparta.** Mueve el puntero al centro superior de la pantalla para abrir un lugar ligero que reúne tareas de IA activas, contenido multimedia, transferencia de archivos, descargas y utilidades del escritorio. Las pantallas sin muesca utilizan la misma zona de estado simulada.

Estas funciones reflejan el código fuente actual e incluyen implementaciones aún no publicadas. Consulta las notas de tu versión instalada para comprobar su disponibilidad.

Implementación actual: **macOS 14+**. Apple Silicon es la configuración compatible; los paquetes para Intel pueden funcionar, pero no se garantiza su compatibilidad.

[Ver el recorrido completo de funciones — 2:40 · 1080p / 60 fps](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

[![Ver el vídeo de presentación de zisla](../../../web/public/media/zisla-launch-poster.webp)](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

Música: «Funkorama» de Kevin MacLeod · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) · [Fuente](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474).

## Por qué encaja en la parte superior de tu pantalla

- **Cuando lo necesitas, sin quitar el foco.** Despliégalo desde el borde superior, fíjalo cuando haga falta y sigue trabajando en la aplicación actual. «Islas flotantes en modo contraído» está desactivado de forma predeterminada y, al activarlo, muestra avisos temporales, cuotas y progreso de descargas a ambos lados de la muesca o la cámara.
- **Un lugar para el trabajo en curso.** Consulta reproducción, tareas de IA, descargas, temporizadores, correo, estado del sistema y batería sin abrir un panel completo.
- **Actividad de IA sin acceso a las conversaciones.** zisla solo lee eventos estructurados y metadatos locales necesarios para determinar el estado de las tareas. Nunca lee instrucciones ni el contenido de las respuestas.
- **El control permanece local.** Los módulos, el historial del portapapeles y Acciones rápidas tienen interruptores independientes; los permisos se solicitan al usar una función por primera vez.

## Qué puede hacer

Al igual que el espejo, el teleprompter se cierra con el botón × de la esquina superior derecha. Al cerrar el espejo o el teleprompter, el contenido de la herramienta se desvanece y aparece gradualmente el de la isla. La superficie permanece centrada horizontalmente mientras cambian su ancho y su alto. Con Reducir movimiento activado, el contenido cambia al instante.

### Mantener en marcha el trabajo del escritorio

| Función | Descripción |
| --- | --- |
| Reproducción actual | Muestra carátula, título, progreso, letra y controles de reproducción; Core Audio puede identificar la aplicación que realmente emite audio cuando faltan metadatos. |
| Transferencia y uso compartido | Suelta archivos, contenido multimedia o enlaces en la zona superior para conservarlos en la bandeja de transferencia, mostrarlos en Finder o abrir el menú de compartir de macOS. Comprime los archivos y carpetas seleccionados en ZIP, redimensiona o convierte las imágenes seleccionadas en Herramientas de imagen y devuelve los resultados correctos a la bandeja, o importa imágenes, vídeo y audio seleccionados a la biblioteca multimedia del estudio manteniendo su proyecto y cronología actuales. «Conservar capturas editables» está activado de forma predeterminada. Elige «Seguir editando» en la tarjeta de la captura en la bandeja. La transferencia por red local permite compartir los archivos seleccionados con un enlace de navegador reutilizable hasta que caduque. Después de fijar una imagen, inicia otra captura y coloca el puntero sobre la imagen fijada para ajustar la selección a su ventana. La ocultación inteligente busca localmente el texto sensible que selecciones y lo cubre con desenfoque o mosaico. Puedes ajustar la intensidad; el desenfoque empieza en nivel medio. |
| Portapapeles y notificaciones | Registra opcionalmente el historial local del portapapeles, reconoce enlaces nuevos de forma local y muestra contenido multimedia, actividad de IA, descargas del navegador, temporizadores, correo y actualizaciones en el estado contraído. Las acciones rápidas opcionales muestran tras cada copia un pequeño aviso de la isla con una vista previa enriquecida y acciones inteligentes: abrir, mostrar en Finder, buscar, traducir, calcular y guardar. Tras finalizar una descarga del navegador o recibir un archivo por AirDrop, el mismo atajo puede abrir su carpeta. Las nuevas imágenes del historial se ponen en cola para reconocer texto en el dispositivo; busca su texto para encontrar la imagen original o haz clic derecho en una imagen para reconocer o copiar su texto. Acciones rápidas también puede buscar palabras copiadas en Notas rápidas y el historial del portapapeles según tu prioridad y copiar la coincidencia para que la pegues. |
| Pegado secuencial | Recopila texto, imágenes y archivos, incluidos los duplicados, y pégalos uno a uno en el orden de copia. El pegado secuencial está desactivado de forma predeterminada. Al terminar la recopilación y después de cada pegado, la Isla dinámica muestra una vista previa del siguiente elemento y cuántos quedan. |
| Espacio de trabajo diario | Incluye tiempo, calendario, recordatorios, Mail.app, notas Markdown almacenadas en Notas de Apple, información de la pantalla bloqueada y mascotas de escritorio opcionales. Revisa la vista previa del primer fotograma antes de importar una mascota. Previsualiza las mascotas y conserva una, o deja que zisla elija de tu lista a medianoche, según la hora local, o con el intervalo que indiques. Las mascotas se muestran siempre en una cuadrícula de 6 columnas, con las importadas primero y desplazamiento vertical dentro de una zona de 300 puntos de alto. Importa mascotas desde la parte superior de esta zona y elimina las importadas desde sus tarjetas. Si faltan datos del tiempo, otras fuentes completan el resultado más completo; los datos disponibles se conservan cuando no se puede obtener el resto. Las tarjetas seleccionadas usan la misma superficie neutra Liquid Glass que los ajustes de apariencia. La barra de desplazamiento interna permanece visible y los bordes superior e inferior usan los mismos efectos de desvanecimiento y escala que la página de ajustes. En la rotación aleatoria, Intervalo de cambio aparece justo debajo de Modo de mascota, seguido del selector de lado. En la rotación aleatoria, Seleccionar Todo cambia a Deseleccionar Todo cuando se seleccionan todas las mascotas. Vaciar la selección oculta la mascota hasta que vuelvas a elegir una. |
| Elementos fijados al escritorio | Mantén en el escritorio elementos del estante, del portapapeles, de las notas rápidas y del calendario. |

### Hacer visible el trabajo de la IA

En la misma fila de Qoder puedes marcar «Internacional» y «China» por separado. El título, el campo de entrada y los botones de cada credencial web se mantienen en una sola línea. Al desplazarte, las filas desplegadas se reducen ligeramente en el borde superior y se amplían en el inferior. «Reducir movimiento» desactiva este efecto.

zisla supervisa actividad local de Codex, Claude Code, Pi, Rakazo, GitHub Copilot, Gemini, Grok, Kimi Code, Qwen Code, Qoder, ZCode, Zed Agent, Delta, Orca, TRAE, OpenCode, Harnext, WorkBuddy, WorkBuddy AI y otras fuentes compatibles. Muestra tareas, estado, tendencias de tokens, mapas de calor de contribuciones y avisos laterales. Los controles de actividad y uso por proveedor solo se aplican a agentes locales detectados. Al desactivar un proveedor se detienen su actividad y su uso; al desactivar la supervisión de IA se detiene el trabajo en segundo plano. El uso de Grok Build se lee de forma incremental con una superposición de 24 horas y las cachés acotadas liberan datos temporales. Los interruptores de cuota se pueden cambiar aunque falten credenciales. El estado del proveedor indica si se necesita iniciar sesión o usar una cuenta conectada para la facturación. Instala la aplicación o CLI antes de activar la supervisión. Guarda las Cookies del sitio antes de activar la cuota correspondiente. La supervisión y visualización de Gemini y Claude/GPT en Antigravity siguen separadas. Para Gemini App, guarda la Cookie de gemini.google.com/usage de cualquier cuenta de Google que quieras supervisar; Gemini CLI es independiente. Delta y Zed comparten el presupuesto de los modelos alojados. En «Zed / Delta», guarda la Cookie de dashboard.zed.dev de la cuenta que usas en Delta. La nueva Cookie sustituye a la anterior y determina qué cuenta se supervisa en Zed y Delta. Con la supervisión de cuotas desactivada, Ajustes muestra el estado de inicio de sesión detectado. GPT y Codex usan el proxy de Ajustes → Red si está activado. Cursor aparece como Grok Build y conserva sus ajustes. Instala o actualiza Antigravity CLI (agy) por separado de Gemini CLI. Consulta la cuota de agy en Antigravity. Copilot CLI y Qoder pueden usar las sesiones locales. Haz clic en el icono de la llave para autorizar el acceso a la cuenta o región seleccionada.

Para herramientas sin una fuente local estable, `zislactl` permite a scripts, CI y hooks informar de progreso, uso y notificaciones, manteniendo el estado del protocolo en este Mac. Ajustes también detecta, instala, actualiza y elimina CLI de IA habituales y gestiona Skills locales. Consulta la [referencia de integración CLI](mac/Docs/cli-reference.md) para proveedores y comandos.

Las tarjetas de estado enviadas con zislactl aparecen directamente en Inicio de la isla, con una acción rápida opcional.

### Resolver las pequeñas tareas útiles

| Área | Herramientas incluidas |
| --- | --- |
| Descargas y documentos | Descargas de vídeo y audio mediante `yt-dlp`; combinación, división, rotación, recorte, conversión, renderizado, exportación de texto, marcas de agua, números de página, cifrado, desbloqueo y edición de metadatos PDF en local. Las marcas de texto o imagen en imágenes y PDF admiten colocación única o repetida en toda la página, con ajustes de color (solo texto), posición (colocación única), tamaño, opacidad, rotación y separación (repetición). descargas muestran el progreso en porcentaje y una animación de ondas al finalizar. |
| Concentración y presentación | Temporizador Pomodoro con un aviso sonoro y una notificación local al acabar una sesión, modo de mantener despierto, prevención del reposo por inactividad, limpieza de pantalla y teclado, teleprompter y espejo de cámara. El nombre del temporizador solo se aplica a la sesión actual y vuelve al predeterminado cuando termina o se cancela. En la isla contraída, el sol indica que la pantalla se mantiene encendida y el portátil que se impide el reposo por inactividad. Al activar Mantener Pantalla Activa se desactiva el ajuste de reposo del sistema. Al apagar la función se vuelve a activar el ajuste si el temporizador «Mac y pantalla activos (temporizador)» está inactivo. Si sales de zisla con la función activada, el reposo del sistema sigue desactivado. Para restablecerlo, vuelve a abrir zisla, activa la función y desactívala. Ajustes → Funciones → Herramientas y monitorización. Activa «Caja de Herramientas» para usar «Mac y pantalla activos (temporizador)»; no tiene un interruptor independiente. Abre la Caja de Herramientas y pulsa «Mac y pantalla activos (temporizador)». Elige la duración y pulsa «Iniciar». La duración por defecto es de 30 minutos. Consulta el tiempo restante en la Caja de Herramientas. El temporizador mantiene la pantalla encendida e impide el reposo por inactividad o con la tapa cerrada aunque desactives «Mantener Pantalla Activa». Pulsa × para terminar antes o espera a que se agote el tiempo. Concede la autorización de administrador si se solicita. La pantalla integrada puede apagarse al cerrar la tapa. El temporizador revierte los cambios que hizo en el ajuste de reposo al vencer el plazo, al cancelarlo, al desactivar la función o al salir de zisla si «Mantener Pantalla Activa» está desactivado. |
| Sistema y batería | Información de CPU, GPU, memoria, disco, red, ventilador y batería, además de limpieza de cachés y registros que se pueden eliminar de forma segura.  El historial del sistema solo lee el intervalo de fechas elegido; las exportaciones siguen incluyendo todo el archivo. Los recuentos de categorías del portapapeles usan un solo escaneo y desactivar Mail libera los mensajes y cuentas cargados.  Configura el cambio automático de modo de energía en Ajustes → Estado del sistema y limpieza → Modo de energía. |
| Entrada de voz | Atajos globales de grabación y transcripción, organización opcional de transcripciones en local o a distancia e historial de voz local. |

### Accesos y flujos actuales

Cuando otra app usa el micrófono mientras está silenciado, la isla muestra brevemente su estado de silencio. Requiere macOS 14.4+.

La isla tiene 12 módulos: Inicio, Transferencia, Portapapeles, Supervisión de IA, Sonidos del teclado, Descargas, Agenda, Correo, Notas, Mezclador de volumen de aplicaciones, Utilidades y Sistema. Los detalles de batería están en Sistema; la presentación de la pantalla bloqueada es independiente. Abre las herramientas PDF, de imagen y de audio desde Ajustes; abre el estudio de grabación desde Ajustes o la barra de menús. Ajusta el volumen de salida y el brillo de la pantalla uno al lado del otro en el mezclador de la isla, o silencia el micrófono predeterminado. Los avisos de uso de la cámara y el micrófono aparecen en la isla contraída. Cada app muestra el icono, el nombre, el control de volumen y el botón de silencio en una fila. Las pantallas externas muestran el volumen a la izquierda y el brillo a la derecha en la misma fila.

- **Grabación y creación:** Graba una pantalla, ventana o región con audio del sistema, micrófono y cámara opcionales. Edita subtítulos, zooms y efectos de retrato y voz en varias pistas, previsualiza y exporta vídeo, GIF, Live Photo o audio. Las herramientas de imagen ofrecen 9 operaciones locales; las de audio, 27.
  El teleprompter de la barra de grabación se mantiene en primer plano y se excluye del vídeo de forma predeterminada.
- **Mezcla y reproducción:** macOS 14.4+ permite ajustar volumen y silencio por aplicación. Elige la salida de audio en el área multimedia y las preferencias del reproductor en Ajustes.
- **Escritorio y reuniones:** Vistas previas de ventanas del Dock y Command+Tab, notas contextuales de páginas/ventanas/escritorio, cuenta atrás de reuniones de 10 minutos, acceso a reuniones y notas vinculadas. Agita el puntero al arrastrar archivos para mostrar el destino de la estantería.
- **Resumen diario:** 8 plantillas, vista previa, exportación PNG manual o programada, métricas seleccionadas y carpeta de guardado independiente. El informe diario solo se exporta a la hora configurada y reutiliza los eventos de muestreo del sistema existentes.
- **Cuentas de IA:** Consulta cuotas disponibles de cuentas compatibles, horas de reinicio, avisos de cuota baja y horas de muestreo; exporta el historial local de tokens como `.xlsx`. Las cuotas Gemini y Claude/GPT de Antigravity tienen supervisión, visualización y avisos independientes. Las cuotas de conversación de Gemini App usan un Cookie web de la cuenta de Google elegida; Gemini CLI se supervisa por separado. La supervisión de IA muestra los bots de Rakazo Desktop en ejecución. Zisla importa el historial de tokens de la instalación nativa en Pi incluso con la aplicación de escritorio cerrada. Grok Build importa turnos completados desde ~/.grok/sessions. Se conservan las fechas y los modelos originales sin duplicar el uso al volver a analizarlo. Las “Alertas de cuota baja” son temporales y se cierran automáticamente. Para mantener visible la cuota, activa “Información permanente de cuota” en Ajustes → AI. Esta opción está disponible para islas en una posición personalizada y para Modo muesca o Posición de la cámara con “Islas flotantes en modo contraído” activado. La cuota permanente sigue activada cuando terminan las tareas de IA.
- **Acciones rápidas:** Las acciones del aviso usan `Command+1` a `Command+0` en orden. El activador adicional predeterminado para configuraciones nuevas es `Command+N` para la primera acción. Las actualizaciones conservan atajos guardados y activadores borrados. Si la región de macOS es China continental, el motor predeterminado es Búsqueda de Yuanbao. En las demás regiones se usa Google. «Avisar cuando macOS no pueda abrir una app» está activado de forma predeterminada y requiere permiso de Accesibilidad.
- **Preajustes de arrastre** — Los Preajustes de arrastre están activados de forma predeterminada. Configúralos en Ajustes → Información → Otros → Estante. Asigna un nombre y elige copiar a una carpeta, mover a una carpeta, mover a la papelera, ZIP, conversión de imágenes, cambio de tamaño de imágenes, conversión de audio o Transferencia por red local. Elige una carpeta de destino para las operaciones que generan archivos. Suelta archivos en el preajuste del estante o de la ventana que aparece al agitar, o selecciona archivos del estante y haz clic en el preajuste. Mover y Papelera solo admiten archivos originales. Se pide confirmación antes de mover a la papelera y se eliminan las referencias del estante tras mover los archivos correctamente. Las imágenes se reducen proporcionalmente según el lado más largo elegido, las imágenes pequeñas mantienen su tamaño y se guardan en PNG. El audio se convierte al formato elegido, M4A de forma predeterminada. Transferencia por red local abre su ventana de uso compartido. Pulsa Iniciar la transferencia para crear el enlace. Los archivos existentes se conservan y los nombres nuevos reciben un número. La conversión y el cambio de tamaño de imágenes requieren libvips de Componentes de dependencias. La conversión de audio requiere FFmpeg y ffprobe.
- Pulsa «Vaciar el estante» en su barra de herramientas y confirma para eliminar todos los elementos. Los archivos originales se conservan en Finder.

- **Catálogo de complementos:** En Ajustes → Complementos, busca enlaces oficiales y de terceros por nombre, ID o URL. El catálogo está en `mac/Resources/PluginDirectory.json`. Importa una carpeta o un ZIP. Selecciona Probar para ver el mensaje del manifiesto o Eliminar para quitar el registro local.
- **Glider (complemento oficial, desactivado por defecto):** Activa Glider (nombre provisional) en Ajustes → Complementos. Mantén pulsado el atajo 1 segundo para hablar o 2 segundos para escribir o hablar. Glider puede abrir apps y reproducir música localmente. Para reproducir la lista diaria de QQ Music, escribe «打开QQ音乐并播放每日30首». Consulta el estado de Glider en Info de IA → Ejecutar la tarea. Elige un modelo local o un canal con clave API compatible con imágenes para guiar u operar tu Mac por texto o voz (`⌘D` con el panel enfocado). Requiere permisos de Grabación de pantalla y Accesibilidad. El modelo solo recibe imágenes de la ventana de destino. Las solicitudes de imagen bloquean redirecciones HTTP, las acciones sensibles se pausan para confirmación y Pulsar Esc una vez cierra Glider y detiene la tarea solo cuando el panel de Glider tiene el foco del teclado. Los complementos activos con ajustes aparecen en el grupo Complementos debajo de Otros. Mientras suena música, escribe «把当前播放的歌曲加入我喜欢，暂停播放，最小化播放器，然后百度搜索周杰伦»: Glider marca la canción como favorita, pausa y minimiza el reproductor localmente y pide confirmación antes de buscar en Baidu.
  - «Mostrar cursor de acción» (`showCursor`) está activado de forma predeterminada e indica el objetivo y el paso actual. El indicador se excluye de las capturas y desaparece al detener la tarea, pulsar Esc o iniciar la entrada segura.
  - Glider puede trabajar en segundo plano en las apps compatibles. Envía la entrada únicamente al destino verificado sin mover el puntero del ratón. Si no puede verificar el destino, se detiene.
  - En los ajustes de Glider, pulsa «Importar skill» y elige un archivo (`.md`/`.markdown`/`.txt`) o una carpeta. Puedes activar, desactivar o eliminar cada skill por separado. En la cabecera YAML opcional, indica en `apps` los nombres de las apps o sus identificadores de paquete. Si lo dejas en blanco, la skill se aplica a todas. Las skills solo aportan sugerencias. Se mantienen las reglas de seguridad, privacidad y confirmación.
- **Luma · Chat de agente** (`dev.zisla.agent-chat`) Complemento oficial desactivado por defecto. Actívalo en Ajustes → Complementos y ábrelo desde la página Luma en la Isla dinámica o desde la Paleta de comandos. Las herramientas se ejecutan automáticamente con una cronología desplegable de entradas y resultados; permite invocar Glider mediante `operate_mac` o «Enviar a Glider» y ajustar por chat el esfuerzo de razonamiento (o desactivado), el tamaño de contexto y 3 modos de permiso (Preguntar siempre / Aprobar automáticamente / Acceso completo). Haz clic secundario para renombrar, agrupar por ruta de carpeta de Finder o archivar; restaura o elimina en «Chats archivados», al final de los ajustes de Luma. Implementado íntegramente en Swift HTTP propio, con modelos locales, 4 protocolos remotos (Compatible con OpenAI, OpenAI Responses, Compatible con Anthropic, Compatible con Gemini) mediante un editor estilo Magpie (detección de protocolo, modelo de prueba, prueba por modelo, lista multimodelo, icono propio/obtenido, mostrar/ocultar clave API y ventanas de contexto detectadas) y puertas de enlace locales CC Switch (15721) y magpie (3425) sin copiar credenciales. Las automatizaciones (tareas programadas) están disponibles en la barra lateral de Luma y en Ajustes → Luma: programación única, por intervalo (cada N minutos), diaria y semanal, con modelo, modo de permiso e interruptor por tarea, «Ejecutar ahora» e historial en hilo de chat dedicado (guardado en `Luma/sessions.json`). Los chats y el archivo se guardan en este Mac.
- **Orbit · Asistentes de escritorio (nombre provisional)** (`dev.zisla.orbit`) Complemento oficial desactivado por defecto. Actívalo en Ajustes → Complementos y ábrelo en la Isla dinámica para elegir un asistente oficial (official.json sin conexión) o de terceros (third-party.json) por chat, con avatar animado (respeta Reducir movimiento), instrucciones, chat de voz, borrador de reunión, adjuntos, tareas puntuales o diarias y envío con vista previa a Glider. Guardado en Orbit/sessions.json, separado de Luma. Cada chat incluye esfuerzo de razonamiento (o desactivado), tamaño de contexto, 3 modos de permiso (Preguntar siempre / Aprobar automáticamente / Acceso completo) y llamadas a Glider mediante `operate_mac`. [Guía](https://wzz6423.github.io/zisla/help.html?lang=es#guide-orbit)

- Busca con el teclado módulos de la isla, interruptores, ajustes y herramientas. La paleta de comandos está activada de forma predeterminada. Su interruptor está en Ajustes → Funciones → Ventana. Configura su atajo y Atajos de Apple en Ajustes → Información → Otros, la última página del grupo Información. Se conservan las opciones y los atajos guardados. La paleta sigue el ajuste de vidrio esmerilado o Liquid Glass de la isla, con la parte superior negra y la inferior translúcida. [Paleta de comandos](https://wzz6423.github.io/zisla/help.html?lang=es#guide-command-palette)

- En Ajustes → AI → CLI y Skills, activa según necesites las actualizaciones automáticas de los CLI instalados compatibles con la comprobación de versiones. En Skills, selecciona destinos y “Enlace simbólico” o “Copia de archivos”; usa “Sincronizar Skills Ahora” para actualizar las copias. Las actualizaciones automáticas y los destinos están desactivados en configuraciones nuevas. Los interruptores de los destinos de sincronización y los Skills encontrados están al final de cada fila.
- Los destinos de sincronización de Skills cubren el directorio de usuario predeterminado de cada Agent administrado y permanecen desactivados por defecto. GLM Coding comparte Claude Code (~/.claude/skills). Grok usa ~/.grok/skills; OpenCode usa ~/.config/opencode/skills; Pi usa ~/.pi/agent/skills.
- En Ajustes → Información del sistema, activa “Separado”, “Combinado” (dos filas) o ambos. “Icono de estado combinado” reúne batería, Wi-Fi y una métrica en directo; al pulsarlo se abre la monitorización del sistema. Las islas con posición personalizada también pueden mostrar estos iconos.
- En Ajustes → Red, activa un proxy http, https, socks5 o socks5h para comandos y comprobaciones de actualizaciones de CLI de IA, gestión de dependencias y herramientas recomendadas, y descargas multimedia. El estado de conexión comprueba el host y el puerto del proxy. Al activarlo, las consultas de cuotas de GPT y Codex también usan este proxy.
- Tras copiar un comando de shell, elige “Ejecutar en primer plano” para ejecutarlo en Terminal o iTerm, o “Ejecutar en segundo plano” para una ejecución silenciosa. Copiarlo no lo ejecuta. La ejecución en primer plano puede solicitar permiso de Automatización.

[ayuda para usuarios](https://wzz6423.github.io/zisla/help.html?lang=es#help) — La ayuda detalla los puntos de acceso, los pasos, los permisos y las ubicaciones de guardado. La [guía de macOS](mac/README.md) enumera las carpetas de guardado y dependencias de las herramientas.

## Primeros pasos

### Instalar la aplicación

Descarga el último DMG de [GitHub Releases](https://github.com/wzz6423/zisla/releases) o [Gitee Releases](https://gitee.com/wzz6423/zisla/releases), móntalo y arrastra `zisla.app` a `Applications`.

También puedes instalarla con Homebrew:

```bash
brew install --cask wzz6423/tap/zisla
```

Homebrew obtiene la compilación correspondiente a tu chip, por lo que cada Mac Apple Silicon o Intel descarga solo su arquitectura. El cask proviene del tap de terceros `wzz6423/tap` y no del repositorio propio de Homebrew; instalarlo implica confiar en ese tap.

Tras iniciar, mueve el puntero al centro superior de la pantalla actual o elige **Mostrar isla** en el icono de la barra de menús. Los paquetes no están notarizados: sea cual sea la instalación, el primer inicio requiere **Abrir igualmente** en **Ajustes del Sistema > Privacidad y seguridad**, o eliminar manualmente el atributo de cuarentena:

```bash
xattr -d com.apple.quarantine /Applications/zisla.app
```

### Actualizar la aplicación

Ajustes → Comentarios y actualizaciones reúne los comentarios, los enlaces a GitHub y Gitee, la política de actualización, la información de versión y las acciones de actualización. La cronología de notas de esta página muestra 3 versiones por página y el texto sigue el idioma seleccionado entre los 17 idiomas. Al completar una actualización solo aparece un aviso breve; abre esta página para leer las notas, cuya ventana ya no se abre automáticamente al iniciar. Pulsa × para cancelar la descarga. Cuando la actualización esté lista, elige «Reiniciar para completar la actualización». Elige «Comprobar Actualizaciones» en el control compacto de esta página y, si hay una versión nueva, «Descargar actualización»; la búsqueda, el progreso de descarga y el reinicio permanecen aquí, sin ventanas de actualización independientes. zisla se actualiza mediante Sparkle independientemente del método de instalación. Homebrew merece una aclaración: `brew upgrade` sustituye la aplicación solo si la copia instalada es realmente más antigua que la del tap, porque Homebrew 5.1.6 y posteriores leen la versión del paquete. Así no interfiere con Sparkle ni deja una instalación obsoleta. Al nombrar el cask se usan, en cambio, los registros de instalación de Homebrew, lo que puede devolver una aplicación actualizada por Sparkle a la versión del tap:  Las comprobaciones de actualizaciones y versiones de CLI se ejecutan como máximo una vez al día y fusionan los bucles de CLI duplicados.

```bash
brew upgrade --cask zisla
```

El tap solo ofrece versiones estables; las Preview permanecen en Releases, por lo que `brew upgrade` nunca cambia a una versión preliminar. Nombrar el cask mientras usas Preview la sustituye por la versión estable actual. Sparkle nunca retrocede de versión, así que volver a Release conserva Preview hasta que una estable la supere. `brew uninstall --cask zisla` elimina la aplicación y `brew uninstall --zap --cask zisla` también elimina sus datos locales.

### Ejecutar desde el código fuente

Usa Xcode 27.2 (Swift 6.4.2 y SDK de macOS 27.2) con Metal Toolchain en un Mac con chip de Apple para compilar y probar en el mismo entorno que CI.

```bash
cd mac
swift run zisla
```

El descargador requiere `yt-dlp`; `ffmpeg` es opcional. La conversión Office a PDF necesita LibreOffice u OpenOffice. Las instrucciones de compilación, pruebas y empaquetado están en la [guía de desarrollo macOS](mac/README.md).

## Diseñado para no interrumpir

Las baterías de accesorios, el catálogo de aplicaciones y los calendarios se actualizan cada 180 segundos con horarios escalonados. Los recordatorios siguen el intervalo elegido, 45 minutos por defecto, y eventos de activación y bloqueo en lugar de sondeos cada 30 segundos.

- En Ajustes → General → Estilo de Dynamic Island, «Apariencia de Dynamic Island» ofrece «Esqueumórfico» o «Plano» (predeterminado); el modo esqueumórfico incluye un temporizador mecánico con tambor metálico graduado e indicador fijo, ajustable al arrastrar o desplazar con el scroll, manteniendo las formas limpias de los botones con sombreado vítreo sutil, acentos luminosos al pasar el cursor o activar y efecto de hundimiento al pulsar; los reflejos son discretos. El tambor no permite cambiar la duración mientras el temporizador está en marcha o en pausa. «Limpiar Pantalla» extiende el negro desde el clic hasta cubrir toda la pantalla (al instante con Reducir movimiento); «Mantener Pantalla Activa» esqueumórfico conserva el sol y el texto a la izquierda y un flujo luminoso dorado difuso a la derecha, con movimiento suave continuo solo mientras está activado y estático con Reducir movimiento.
- Haz doble clic en el contenido de un elemento del historial del portapapeles para copiarlo; aparece brevemente una marca de verificación en su fila. Un trackpad Force Touch también puede dar una respuesta háptica suave. Añadir o quitar un favorito muestra una breve confirmación arriba, incluso cuando desaparece el último favorito. Notas rápidas usa la misma selección de cristal móvil que la barra lateral de Ajustes. Los botones de acción planos muestran un fondo y se reducen al pulsarlos; los porcentajes de volumen no silenciados del mezclador tienen más contraste. Los filtros del portapapeles están centrados en la barra de título. En el modo Liquid Glass, al arrastrarlos se ve la misma refracción de colores que en Ajustes. La página aparece al expandir la isla y los cambios de módulo conservan el deslizamiento y el fundido. Una suave onda de color indica la dirección del flujo de energía en el panel de la batería. Con «Reducir movimiento», el flujo queda estático mientras se actualizan las lecturas y los botones conservan el fondo de pulsación sin cambiar de tamaño. Si falla la búsqueda del nombre del lugar después de localizarlo, el tiempo conserva las coordenadas; cancelar sigue deteniendo la solicitud. Al cargar más entradas, la barra de desplazamiento se superpone a la lista sin reservar una columna vacía. Al cambiar de página, la lista vuelve al principio. Al eliminar una entrada, esta se desvanece; con «Reducir movimiento», desaparece de inmediato.
- Admite varias pantallas, Spaces y aplicaciones normales a pantalla completa sin activar ni quitar el foco a la aplicación actual.
- Con varias pantallas conectadas, Ajustes → General → Modos de pantalla permite elegir para cada una el modo Dynamic Island (posición de cámara o personalizada), el modo muesca u ocultarla. Con una sola pantalla, este ajuste se oculta y se usa la apariencia global; al volver a conectarlas se recupera la configuración guardada de cada pantalla. La expansión, las acciones rápidas, la grabación y los mensajes temporales sustituyen solo la isla de su propia pantalla. Puedes elegir en qué pantallas se muestran las notificaciones de actividad. Elige por separado negro, vidrio esmerilado o Liquid Glass para la isla contraída de cada pantalla donde se muestre. Las pantallas sin una selección propia usan el material global.
- En Ajustes → Notificaciones y bienestar, activa «Mostrar la isla cuando está inactiva» para ver una isla con el material elegido para el estado contraído en el modo muesca o en la posición de la cámara cuando no haya actividad. Desactiva la opción para ocultarla en reposo. Las islas en posiciones personalizadas permanecen visibles. Si las pantallas usan distintos modos, el ajuste indica a cuáles se aplica.
- El estado oculto no tiene una ventana transparente permanente de activación ni ejecuta un bucle de fotogramas; los eventos globales y comprobaciones geométricas disparan la expansión.
- Usa un solo material del sistema y pasa a un fondo opaco cuando se activa Reducir transparencia.
- Detecta la muesca física a partir del área segura del sistema; las pantallas externas sin muesca usan una superposición con el mismo contorno.

Consulta el [diseño de arquitectura y rendimiento](mac/Docs/architecture.md) para las decisiones de implementación.

## Privacidad y permisos

zisla solicita un permiso cuando una función habilitada lo necesita por primera vez. Puedes desactivar módulos en Ajustes y revocar autorizaciones en los ajustes de macOS en cualquier momento. El anillo en Ajustes → Permisos muestra los permisos concedidos respecto al total.

| Ámbito | Límite |
| --- | --- |
| Actividad de IA | Solo lee eventos estructurados y metadatos de actividad local. Nunca lee instrucciones ni contenidos de respuesta. |
| Portapapeles y archivos | Historial y Acciones rápidas tienen interruptores locales separados; Acciones rápidas gestiona la detección local de enlaces del portapapeles, además de descargas terminadas y archivos AirDrop, independientemente del progreso de descargas. Todo reconocimiento se ejecuta en el dispositivo; abrir enlaces o ejecutar acciones requiere un clic o activador explícito. Transferencia usa marcadores con ámbito de seguridad y no copia el archivo original. |
| Notas, correo y voz | Notas y correo usan AppleScript/JXA con autorización de automatización. La voz se graba solo mientras está activa; la organización envía texto únicamente al modelo local, proveedor remoto o perfil CLI elegido. |
| Descargas del navegador y multimedia | Usa información pública de progreso de archivos de macOS, metadatos MediaRemote y estado de salida Core Audio. No lee bases de historial de navegadores. Si faltan letras sincronizadas, envía el título y el artista actuales a LRCLIB; si no encuentra una coincidencia, también consulta NetEase Cloud Music, Kuwo Music, Kugou Music y QQ Music para obtener letras y los créditos completos de artistas. Las formas de onda del sistema y la mezcla procesan audio localmente; la grabación lo guarda solo con la fuente correspondiente habilitada. |
| Red | Tiempo, consulta de IP pública, selección de espejo de actualización, descargas, comprobaciones habilitadas de cuotas e instalación de dependencias/CLI contactan sus servicios. Traducción, limpieza de voz y edición IA de grabaciones opcionales usan el proveedor o CLI elegido. El reconocimiento de Apple puede usar la red según sistema e idioma. |

### Permisos por función

zisla solicita la autorización necesaria al usar una función por primera vez. Si antes denegaste el acceso, abre el elemento correspondiente en **Ajustes del Sistema > Privacidad y seguridad** y permite `zisla`; los nombres varían entre versiones de macOS.

| Permiso o ajuste del sistema | Cuándo hace falta | Ámbito autorizado |
| --- | --- | --- |
| Control del dispositivo y acceso a datos (Accesibilidad en algunas versiones) | Insertar transcripciones automáticamente en el campo de texto de la aplicación actual | Lee y localiza campos que no son de contraseña y entrega la transcripción mediante API de accesibilidad o `Cmd+V`. Sin permiso, la transcripción se sigue copiando al portapapeles. |
| Micrófono | Entrada de voz o micrófono del estudio habilitado | Captura el micrófono seleccionado para grabación o monitorización habilitada. |
| Reconocimiento de voz | Convertir voz grabada a texto | Procesa solo la voz grabada activamente. La entrada de voz necesita permisos de micrófono y reconocimiento. |
| Acceso total al disco | Consultar correo sin Mail.app en ejecución | Lee el índice local de `~/Library/Mail` para cuentas, remitentes, asuntos, resúmenes, marcas de tiempo y estado leído. Esta ruta de acceso al índice Mail necesita autorización. |
| Automatización | Leer, redactar, responder, marcar o eliminar mensajes de Mail.app; leer y escribir Notas de Apple | Permite controlar las aplicaciones del sistema correspondientes. Los permisos de Mail y Notas se revocan por separado. |
| Calendarios; Recordatorios | Usar Agenda | Lee y gestiona eventos y recordatorios con autorizaciones independientes. |
| Localización | Tiempo en la ubicación actual | Solicita una vez la posición, sin seguimiento continuo. Las ubicaciones añadidas manualmente no necesitan acceso. |
| Cámara | Abrir el espejo o habilitar vista previa/grabación del estudio | Usa la cámara elegida mientras la función correspondiente está activa. |
| Monitorización de entrada | Sonidos, estadísticas y limpieza del teclado, atajos solo de modificadores o botones laterales | Observa los eventos de la función habilitada; las estadísticas permanecen locales. Los atajos globales normales no requieren este permiso. |
| Bluetooth | Ver batería de accesorios en Sistema → Batería | Solo lee información pública de batería de dispositivos conectados o enlazados. |
| Grabación de pantalla y audio del sistema (Grabación de pantalla en macOS antiguo) | Capturas, vistas previas, grabación, formas de onda del sistema y mezclador | Lee imágenes de pantalla y fuentes de audio elegidas. La grabación guarda las fuentes habilitadas localmente; el mezclador requiere macOS 14.4+. |
| Notificaciones | Alertas Pomodoro | Emite un aviso sonoro y una notificación local al terminar el temporizador. |
| Carpetas elegidas por el usuario (sin autorización manual) | Transferencia, importación/exportación o elegir descargas | El selector del sistema concede acceso a la carpeta elegida. Estas funciones no necesitan acceso total al disco. |

Revocar un permiso desactiva solo la función correspondiente. Si sigue sin estar disponible tras cambiar un ajuste, cierra y vuelve a abrir zisla e inténtalo de nuevo.

La [guía de macOS](mac/README.md) documenta todos los permisos y el comportamiento de red.

## Documentación

| Documento | Propósito |
| --- | --- |
| [Guía de desarrollo macOS](mac/README.md) | Módulos, IA, compilación, pruebas, registro de rendimiento en JSONL para depuración/versión oficial, permisos y límites. |
| [Guía del sitio web (inglés)](../../../web/README.md) | Desarrollo local, compilación de producción y enlaces de descarga actuales. |
| [Guía del vídeo de presentación (inglés)](../../../promo/README.md) | Vista previa Remotion, renderizado, composiciones, música y licencias. |
| [Diseño de arquitectura y rendimiento](mac/Docs/architecture.md) | Activación superior, comportamiento de ventanas, concurrencia, multimedia y seguridad de descargas. |
| [Referencia de integración CLI](mac/Docs/cli-reference.md) | Proveedores, comandos, campos y códigos de salida de `zislactl`. |
| [Diseño de firmas y publicaciones](mac/Docs/releasing.md) | Firma, notarización, DMG, canales de actualización y aceptación de publicaciones. |
| [Guía de contribución](CONTRIBUTING.md) | Entorno de desarrollo, ramas, commits y requisitos de pull requests. |

## Contribuir

Las issues y pull requests son bienvenidas. Lee primero la [guía de contribución](CONTRIBUTING.md). Informa de problemas de seguridad en privado mediante [GitHub Security Advisories](https://github.com/wzz6423/zisla/security/advisories/new), en lugar de abrir una issue pública.

## Licencia

[PolyForm Noncommercial License 1.0.0](../../../LICENSE.md). Se permite uso no comercial; vender este software o cualquier otro uso comercial está prohibido.
