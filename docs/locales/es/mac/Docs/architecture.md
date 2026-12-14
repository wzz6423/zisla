# Diseño de arquitectura y rendimiento

**Español** | [Idiomas de la documentación](../../../README.md)

## Activación en el borde superior

El estado oculto no tiene ventana transparente. `PointerEdgeMonitor` instala observadores globales y locales `NSEvent` para movimiento y arrastre; `ScreenLayoutEngine` usa solo geometría para detectar entrada en los 6 px centrales superiores de cada pantalla.

Cada pantalla tiene identidad estable al combinar `NSScreenNumber` y `CGDirectDisplayID`. El diseño se ancla en `screen.frame.maxY`, admitiendo coordenadas negativas, monitores apilados verticalmente y pantallas externas sin muesca.

Con varias pantallas conectadas, Ajustes → General → Modos de pantalla permite elegir para cada una el modo Dynamic Island (posición de cámara o personalizada), el modo muesca u ocultarla. Con una sola pantalla, este ajuste se oculta y se usa la apariencia global; al volver a conectarlas se recupera la configuración guardada de cada pantalla. La expansión, las acciones rápidas, la grabación y los mensajes temporales sustituyen solo la isla de su propia pantalla. Puedes elegir en qué pantallas se muestran las notificaciones de actividad. Elige por separado negro, vidrio esmerilado o Liquid Glass para la isla contraída de cada pantalla donde se muestre. Las pantallas sin una selección propia usan el material global.

En Ajustes → Notificaciones y bienestar, activa «Mostrar la isla cuando está inactiva» para ver una isla con el material elegido para el estado contraído en el modo muesca o en la posición de la cámara cuando no haya actividad. Desactiva la opción para ocultarla en reposo. Las islas en posiciones personalizadas permanecen visibles. Si las pantallas usan distintos modos, el ajuste indica a cuáles se aplica.

«Islas flotantes en modo contraído» está desactivado de forma predeterminada. En la muesca o la posición de la cámara, los avisos temporales, las cuotas y el progreso de descargas aparecen en cápsulas laterales. Hay como máximo una cápsula por lado. El silencio del micrófono es un aviso temporal que sigue la prioridad de los recordatorios temporales y se retira automáticamente al terminar la duración de respuesta visual existente. No se muestra un icono permanente para un dispositivo silenciado. Todas las cápsulas tienen la misma altura que la de silencio. Las tareas de IA prolongadas y los medios permanecen en la isla principal. En ambos estilos de cuota, el icono del proveedor se sitúa en el centro del anillo. El estilo compacto muestra solo el anillo y el icono; el detallado añade los valores. La cápsula detallada ajusta su anchura al contenido. La mascota se desplaza hacia fuera en su propio lado. En la animación al estilo del iPhone, la cápsula se aleja de la isla principal y estira un puente más grueso junto a la isla principal y más fino hacia la cápsula, simétrico a izquierda y derecha, que termina estrechándose hasta romperse. En reposo, queda completamente separada. Al desaparecer, invierte el movimiento para volver a unirse a la isla principal. Las cápsulas siguen visibles en las capturas de pantalla. Todas las islas flotantes y los puentes temporales heredan el material contraído seleccionado —negro, vidrio esmerilado o Liquid Glass—, incluida la elección de cada pantalla.

En versiones de depuración, `ZISLA_DEBUG_COLLAPSED_BUBBLES=1 make run` inyecta actividad simulada de IA, cuotas y descargas. Usa `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed make update` para ver los valores detallados de las cuotas. `make run` y `make update` pasan esta variable de entorno solo a las versiones de depuración. Usa `ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1 make update` para repetir la misma secuencia de entrada y salida, con una pausa entre fases. Puedes combinarlo con `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed` para mostrar los valores de las cuotas. Esta animación no cambia el ajuste Reducir movimiento de macOS.

Ejecuta `ZISLA_DEBUG_DOWNLOAD_PROGRESS=1 make update` para simular una descarga en el modo de muesca o en la posición de la cámara. La línea de progreso parte de la izquierda y recorre el contorno en sentido horario en 4 segundos. El contorno permanece completo durante 1 segundo y el ciclo se repite. Ejecuta `make update` para cerrar la vista previa.

## Ventana

La isla principal mantiene un único `.borderless + .nonactivatingPanel`:

- Usa nivel `.statusBar` y no cubre pantalla bloqueada ni menú del sistema.
- `.canJoinAllSpaces + .fullScreenAuxiliary` admite Spaces y aplicaciones normales a pantalla completa.
- La expansión al pasar el puntero nunca llama `NSApp.activate`, así que no quita el foco a la aplicación actual.
- El estado oculto usa `orderOut` para que ninguna ventana transparente ocupe la barra de menús.

Los paneles izquierdo y derecho se crean a demanda y se ocultan en cuanto sus colas quedan vacías.

Las tarjetas usan paneles que no activan la app. De forma predeterminada, aparecen sobre los iconos del escritorio y debajo de las ventanas normales. Zisla guarda los elementos fijados en desktop-pins, dentro de su carpeta de datos. Las tarjetas del estante, las notas y el calendario hacen referencia al original. Las del portapapeles guardan una copia local.

La paleta usa un panel independiente que conserva la aplicación activa. Recibe el foco al abrirlo de forma explícita. Si la integración está activa, envía el UUID seleccionado a `/usr/bin/shortcuts` como argumento independiente. Zisla captura la paleta en las imágenes de las pantallas y cierra el panel antes de mostrar la selección de captura.

## Transferencia por red local

La bandeja abre la escucha HTTP al iniciar el uso compartido. Vincula una dirección IPv4 de Wi-Fi o Ethernet y comprueba la subred del receptor. El enlace aleatorio autoriza varias descargas de la selección hasta que caduca. Cada descarga cierra su propia conexión. La escucha y el descriptor del archivo se liberan al caducar el enlace, cancelar la transferencia, fallar la escucha o la lectura, o salir de la aplicación. La entrada del ZIP temporal se elimina del directorio después de abrir el archivo.

## Estado y concurrencia

En la misma fila de Qoder puedes marcar «Internacional» y «China» por separado. El título, el campo de entrada y los botones de cada credencial web se mantienen en una sola línea. Al desplazarte, las filas desplegadas se reducen ligeramente en el borde superior y se amplían en el inferior. «Reducir movimiento» desactiva este efecto.

- AppKit, estado SwiftUI y control de ventanas permanecen en `MainActor`.
- La limpieza excluye elementos protegidos contra el borrado, archivos de comunicación como sockets y directorios inaccesibles de otras cuentas. El acceso total al disco no elimina estas restricciones. Los directorios protegidos no se vacían recursivamente; los errores de acceso reales siguen visibles.
- Al salir se guardan las estadísticas de escritura y las actividades del informe diario sin esperar una detención bloqueada del hardware del mezclador. Si se desactiva la mezcla mientras zisla sigue abierto, la reproducción se restaura antes de finalizar la operación.
- La supervisión en segundo plano abre el sensor de tapa y crea la capa de animación solo cuando la animación está activada; desactivarla o suspender la sesión detiene el sondeo. La detección multimedia y la mezcla de aplicaciones comparten un monitor de reproducción. Los procesos de audio inactivos omiten las consultas PID del micrófono.
- La limpieza registra los elementos cuya ausencia está confirmada sin aumentar el número de elementos movidos ni los bytes liberados. Un traslado interrumpido a la papelera se reintenta una sola vez después de verificar la identidad original del archivo y su elegibilidad. Los errores de permisos siguen siendo errores.
- El LaunchAgent de depuración se inicia con `make run` o `make update`, reinicia tras salidas anormales y permanece detenido tras una salida correcta. `make stop` sigue eliminando los recursos administrados.
- `CodexSessionActivityDetector` consulta cada proceso antecesor compartido una vez por análisis. Los resultados no pasan al siguiente análisis, que vuelve a comprobar los cambios de procesos.
- Tras un fallo de acceso a un archivo, la limpieza comprueba el acceso total al disco actual. Solo un permiso denegado o aún no solicitado abre el asistente; los permisos concedidos y los estados desconocidos conservan el error sin otra solicitud.
- `AIStateMonitor` libera los objetos temporales de Foundation tras cada ejecución de un detector de actividad, incluso si falla. Los resultados y las rutas vigiladas siguen disponibles después.
- Descargas, tiempo y solicitudes GitHub usan actors.
- `VideoDownloadFaviconStore` comparte la solicitud en curso por host normalizado. Cancelar una espera no cancela la solicitud compartida; al finalizar se elimina su registro, manteniendo la caché y el orden de alternativas existentes.
- `FocusModeStatusStore.Reader` reutiliza el JSON analizado mientras no cambien la identidad, el tamaño ni las marcas de modificación y cambio de estado del archivo. Cada consulta sigue evaluando la caducidad con la hora actual. Durante las consultas, la disponibilidad solo se publica cuando cambia, por lo que las consultas sin cambios no provocan actualizaciones de las vistas de la aplicación.
- El estado IA de hooks se supervisa con eventos del sistema de archivos del directorio. Cada fuente compara mtime y tamaño del último archivo local de sesión o actividad y reutiliza la caché de análisis si no cambió.
- La detección automática lee solo eventos estructurados, marcadores fijos y metadatos necesarios para determinar tareas. No lee instrucciones ni respuestas y un fallo de un proveedor no bloquea otros.
- Las cuotas de cuentas de IA se consultan por proveedor. Las cuotas Gemini y Claude/GPT de Antigravity mantienen ventanas de reinicio y avisos propios. La cuota de conversación normal de Gemini App usa el Cookie web guardado de la cuenta de Google elegida; Gemini CLI conserva su OAuth local. Nunca se estiman cuotas ausentes. Las “Alertas de cuota baja” son temporales y se cierran automáticamente. Para mantener visible la cuota, activa “Información permanente de cuota” en Ajustes → AI. Esta opción está disponible para islas en una posición personalizada y para Modo muesca o Posición de la cámara con “Islas flotantes en modo contraído” activado. La cuota permanente sigue activada cuando terminan las tareas de IA. Los interruptores de cuota permanecen apagados sin credenciales de acceso válidas. Instala la aplicación o CLI antes de activar la supervisión. Guarda las Cookies del sitio antes de activar la cuota correspondiente. La supervisión y visualización de Gemini y Claude/GPT en Antigravity siguen separadas. Para Gemini App, guarda la Cookie de gemini.google.com/usage de cualquier cuenta de Google que quieras supervisar; Gemini CLI es independiente. Configura el cambio automático de modo de energía en Ajustes → Estado del sistema y limpieza → Modo de energía.
- Los retardos de contracción usan `Task` cancelables y un token de generación para que una tarea antigua no oculte una isla ya reabierta.
- El estado oculto no tiene `TimelineView`, temporizador de 60 Hz ni envío continuo de animación.
- La coincidencia de contenido guardado de Acciones rápidas (`ClipboardAssistantSavedContentMatcher`) solo se ejecuta de forma diferida cuando ningún detector más específico reclama el texto copiado, consulta Notas rápidas y el historial SQLite en el orden de prioridad configurado excluyendo autocoincidencias exactas, comprueba el permiso de Automatización antes de acceder silenciosamente a Notas de Apple para evitar diálogos o aperturas involuntarias y evita bucles mediante el `changeCount` del portapapeles al copiar el resultado.

## Detección multimedia

MediaRemote aporta título, carátula, progreso y controles. Las propiedades de objetos de proceso de Core Audio 14.4+ confirman flujo activo y dan una aplicación alternativa si faltan metadatos. Las listas de procesos y el estado de salida usan observadores de propiedades más verificación periódica acotada; nunca se captura audio ni se solicita grabación de pantalla o Accesibilidad. Fuentes pausadas, detenidas o silenciadas no permanecen en el área multimedia. Los observadores de Core Audio para la lista de procesos y la salida se registran y eliminan en serie fuera del hilo principal, y se descartan los resultados de sesiones obsoletas.

## Grabación y mezcla de aplicaciones

Grabación y mezclador son independientes de la detección de metadatos. Grabar solicita pantalla y permisos de micrófono/cámara habilitados, conserva medios localmente y gestiona proyectos en la carpeta elegida. El mezclador usa taps Core Audio en macOS 14.4+ y requiere grabación de audio del sistema.

Las exportaciones GIF de una o varias pistas usan `RecordingExportFrameProviding` para leer y componer fotogramas. `RecordingExportGIFWriter` comparte el bucle, el progreso y la finalización; las reglas de salida y guardado no cambian. La compresión GIF usa una tabla de consulta fija de 32 KiB para sus códigos limitados a 12 bits y conserva la paleta, los tiempos y las comprobaciones de cancelación existentes.

La exportación MP4 se completa aunque el audio termine antes que el vídeo, conservando toda la duración editada y los intervalos de silencio.

Sustituir el indicador de volumen y brillo requiere Monitorización de entrada y Accesibilidad. Los indicadores del teclado solo requieren Monitorización de entrada. El mezclador por aplicación usa Grabación de audio del sistema. Consulta los permisos y abre Ajustes del Sistema desde Ajustes → Permisos. Los avisos de uso de la cámara y el micrófono aparecen en la isla contraída. Los avisos solo leen el estado de actividad. Un micrófono rojo tachado confirma que la entrada predeterminada está silenciada. Con el mezclador abierto y el control de silencio del micrófono activado, el permiso de micrófono ya concedido permite ver un medidor horizontal que se ilumina según el volumen de la voz y mantiene grises las marcas no alcanzadas. La captura se detiene al cerrar la página, desactivar el control, silenciar el micrófono, bloquear la pantalla o revocar el permiso. No se guarda audio. El medidor llena el ancho disponible de la fila con marcas estrechas. Usa el icono del micrófono para silenciarlo o reactivarlo. El aviso de uso del micrófono muestra un icono blanco a la izquierda y solo «En uso» a la derecha, sin botón de cierre. Las interrupciones breves del estado de actividad no repiten el aviso. Cuando la isla está desplegada, la confirmación de silencio o reactivación aparece dentro de ella. El indicador del micrófono muestra el estado de la entrada: apagada al silenciarla y encendida al reactivarla.

## Materiales

En Ajustes → General → Estilo de Dynamic Island, «Apariencia de Dynamic Island» ofrece «Esqueumórfico» o «Plano» (predeterminado); el modo esqueumórfico incluye un temporizador mecánico con tambor metálico graduado e indicador fijo, ajustable al arrastrar o desplazar con el scroll, manteniendo las formas limpias de los botones con sombreado vítreo sutil, acentos luminosos al pasar el cursor o activar y efecto de hundimiento al pulsar; los reflejos son discretos. El tambor no permite cambiar la duración mientras el temporizador está en marcha o en pausa. «Limpiar Pantalla» extiende el negro desde el clic hasta cubrir toda la pantalla (al instante con Reducir movimiento); «Mantener Pantalla Activa» esqueumórfico conserva el sol y el texto a la izquierda y un flujo luminoso dorado difuso a la derecha, con movimiento suave continuo solo mientras está activado y estático con Reducir movimiento.

macOS 26 usa una capa SwiftUI `glassEffect`; macOS 14/15 una `NSVisualEffectView`. Reducir transparencia cambia a fondo opaco. La isla no apila múltiples capas de desenfoque o material.

## Límite de seguridad de descargas

Swift inicia `yt-dlp` mediante `Process.executableURL` y argumentos en array; la URL siempre es un argv independiente después de `--`. Configuración, plugins y exec están desactivados, las salidas se vacían en paralelo y el progreso se analiza mediante centinela JSON.

Una tarea solo tiene éxito con código 0, ruta existente y ruta resuelta dentro del directorio autorizado. Cada tarea limpia solo su propio directorio temporal nombrado con UUID.

## Comprobación y descarga de actualizaciones

El canal resuelve una vez por ejecución el país de salida pública y usa Sparkle para obtener el appcast firmado de la compilación instalada, descargar ZIP por HTTPS, verificar firmas EdDSA del archivo y feed antes de extraer, sustituir y reiniciar. `CN` empieza en Gitee, `update-release` para Release y `preview` para Preview, y reintenta GitHub una vez; otros países empiezan GitHub y reintentan Gitee una vez. Si falla la consulta se mantiene Gitee primero; cada feed apunta a un ZIP firmado en su propio servidor. Cada publicación ofrece appcast por arquitectura junto a `appcast.xml`; una instalación de arquitectura única solicita su variante, y una x86_64 traducida solicita `arm64`, por lo que no se sustituye por universal. Una universal cuenta variantes en su ejecutable y conserva `appcast.xml`, que sirve también a versiones previas a actualizaciones por arquitectura. Cambiar el ajuste afecta consultas automáticas y manuales y reinicia el ciclo Sparkle siguiente. La clave pública no contiene cuentas; la privada permanece en el llavero macOS del responsable o en archivo privado protegido por separado.
