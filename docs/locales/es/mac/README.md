# zisla para macOS

Las tareas de imagen, PDF y audio muestran animaciones por operación: un candado que se cierra al cifrar, un sello para las marcas de agua, contenido que se contrae al comprimir y ondas que cambian al editar audio. Los contadores siguen visibles. Reducir movimiento muestra una ilustración estática. Ejecuta `ZISLA_DEBUG_MOTION=processing make update` desde la raíz del repositorio para abrir Ajustes en Herramientas de imagen. Cada página de operación muestra su animación de procesamiento. Cambia entre herramientas de imagen, PDF y audio en la barra lateral para ver las 49 animaciones. Este modo no procesa archivos. Ejecuta `make update` sin la variable para volver al funcionamiento normal.

**Español** | [Idiomas de la documentación](../../README.md)

Este directorio contiene la implementación macOS de zisla. Mueve el puntero al centro superior para desplegar la isla y aléjalo para ocultarla. La aplicación usa AppKit `NSPanel`, SwiftUI y servicios por eventos, sin ventana transparente permanente de activación ni bucle de fotogramas mientras está oculta.

Estas funciones reflejan el código fuente actual e incluyen implementaciones aún no publicadas. Consulta las notas de tu versión instalada para comprobar su disponibilidad.

Los destinos Swift, el identificador del paquete, el directorio local y `zislactl` usan el identificador zisla. Las actualizaciones migran automáticamente datos y preferencias de versiones anteriores.

Se admite macOS 14 y posteriores. macOS 26 usa Liquid Glass; macOS 14/15 recurren al material nativo del sistema.

Al abrir Ajustes, aparece una barra de desplazamiento fina si el contenido de la barra lateral supera el área visible. Permanece oculta cuando todo el contenido cabe en ella. Elige Salir en la parte inferior de la barra lateral de Ajustes. Las estadísticas de escritura y la actividad del informe diario pendientes se guardan antes de cerrar. Si el guardado falla, la app permanece abierta para que puedas reintentarlo.

## Funciones

### 12 módulos de la isla

Cuando otra app usa el micrófono mientras está silenciado, la isla muestra brevemente su estado de silencio.

En la misma fila de Qoder puedes marcar «Internacional» y «China» por separado. El título, el campo de entrada y los botones de cada credencial web se mantienen en una sola línea. Al desplazarte, las filas desplegadas se reducen ligeramente en el borde superior y se amplían en el inferior. «Reducir movimiento» desactiva este efecto.

| Módulo | Funciones implementadas |
| --- | --- |
| Inicio | Resume a demanda el Pomodoro actual, la primera tarea activa de IA, descargas nativas y progreso de varias descargas del navegador. |
| Sonidos y estadísticas del teclado | 20 sonidos integrados; interruptores independientes para estadísticas locales, tendencias, cronología por aplicación y mapa de calor por tecla. |
| Transferencia | Arrastra archivos, contenido multimedia o enlaces a la zona superior para guardarlos en la bandeja, mostrarlos en Finder o abrir compartir. Las capturas guardadas tienen tarjetas azules de doble anchura y categoría propia, con copia de imagen, exportación PNG y eliminación. Comprime archivos y carpetas seleccionados en ZIP, redimensiona o convierte imágenes seleccionadas en Herramientas de imagen y devuelve los resultados correctos a la bandeja, o importa imágenes, vídeo y audio seleccionados a la biblioteca del estudio manteniendo proyecto y cronología actuales. La ocultación inteligente busca localmente el texto sensible que selecciones y lo cubre con desenfoque o mosaico. Puedes ajustar la intensidad; el desenfoque empieza en nivel medio. El mosaico sustituye el área cubierta por bloques sintéticos opacos sin muestrear los píxeles originales. |
| Portapapeles | Guarda historial local buscable, filtra imágenes, URL y archivos y marca favoritos; historial y Acciones rápidas (incluida la detección local de enlaces) son independientes. Las nuevas imágenes se ponen en cola para reconocimiento de texto en el dispositivo; busca su texto para encontrar la imagen original o haz clic derecho para reconocerlo o copiarlo. Puedes cancelar el reconocimiento en curso; el reconocimiento de fondo no copia texto automáticamente. |
| Supervisión de IA | Agrupa tareas, estados, tendencias de tokens, mapas de calor de contribuciones y avisos de CLI, aplicaciones e IDE compatibles. |
| Descargas | Usa `yt-dlp` para vídeo y audio; sin `ffmpeg`, AVFoundation empaqueta pistas compatibles y existe una alternativa de Bilibili de solo lectura. Las descargas muestran el progreso en porcentaje y una animación de ondas al finalizar. |
| Agenda | Muestra tiempo actual y hasta seis ubicaciones guardadas; consulta, crea y elimina eventos y recordatorios y marca los recordatorios como completados. La hora de actualización de la lista del tiempo aparece en la cabecera, a la izquierda del botón de actualizar. Si faltan datos del tiempo, otras fuentes completan el resultado más completo; los datos disponibles se conservan cuando no se puede obtener el resto. |
| Correo | Lee cuentas de Mail.app seleccionadas para ver entradas, marcar leído, responder, redactar y mover mensajes a la papelera. La bandeja de entrada se actualiza en segundo plano cada 5 minutos. El marcado en bloque se aplica a los mensajes ya mostrados en la lista actual. La lista de correo solo se desplaza en vertical; los remitentes, asuntos y vistas previas largos se recortan al final de la línea. Si la lista se puede desplazar, la barra permanece visible sin cambiar el ancho de las filas. Al volver a abrir la isla, se muestra el mensaje seleccionado si aún está en la lista. |
| Notas | Usa Notas de Apple como única fuente para consultar, editar, crear y eliminar Markdown con vista previa en directo y escritura automática. |
| Mezclador de volumen de aplicaciones | En macOS 14.4+, ajusta volumen y silencio de cada aplicación en reproducción y recuerda su volumen; requiere grabación de audio del sistema. |
| Utilidades | Pomodoro con un aviso sonoro y notificación local al finalizar, mantener despierto, prevenir reposo por inactividad, limpiar pantalla y teclado, teleprompter, espejo de cámara y vaciado confirmado de papelera. El nombre del temporizador solo se aplica a la sesión actual y vuelve al predeterminado cuando termina o se cancela. En la isla contraída, el sol indica que la pantalla se mantiene encendida y el portátil que se impide el reposo por inactividad. Al activar Mantener Pantalla Activa se desactiva el ajuste de reposo del sistema. Al apagar la función se vuelve a activar el ajuste si el temporizador «Mac y pantalla activos (temporizador)» está inactivo. El ajuste sigue activo al salir de zisla; vuelve a abrir zisla y desactiva la función directamente para restablecer el reposo normal. Ajustes → Funciones → Herramientas y monitorización. Activa «Caja de Herramientas» para usar «Mac y pantalla activos (temporizador)»; no tiene un interruptor independiente. Abre la Caja de Herramientas y pulsa «Mac y pantalla activos (temporizador)». Elige la duración y pulsa «Iniciar». La duración por defecto es de 30 minutos. Consulta el tiempo restante en la Caja de Herramientas. El temporizador mantiene la pantalla encendida e impide el reposo por inactividad o con la tapa cerrada aunque desactives «Mantener Pantalla Activa». Pulsa × para terminar antes o espera a que se agote el tiempo. Concede la autorización de administrador si se solicita. La pantalla integrada puede apagarse al cerrar la tapa. El temporizador revierte los cambios que hizo en el ajuste de reposo al vencer el plazo, al cancelarlo, al desactivar la función o al salir de zisla si «Mantener Pantalla Activa» está desactivado. |
| Sistema | CPU, GPU, memoria, disco, red, temperatura y ventiladores; libera memoria y analiza cachés, registros y temporales seguros de eliminar; incluye salud de batería y niveles de accesorios. | Los gráficos cargan el intervalo de fechas elegido; las exportaciones conservan el historial completo. Configura el cambio automático de modo de energía en Ajustes → Estado del sistema y limpieza → Modo de energía. |

Al igual que el espejo, el teleprompter se cierra con el botón × de la esquina superior derecha. Al cerrar el espejo o el teleprompter, el contenido de la herramienta se desvanece y aparece gradualmente el de la isla. La superficie permanece centrada horizontalmente mientras cambian su ancho y su alto. Con Reducir movimiento activado, el contenido cambia al instante.

**Controles de audio y vídeo del sistema**

Ajustes → Ajustes de audio y vídeo del sistema

Los interruptores están activados de forma predeterminada. Usa «Ajustes → Funciones → Mezclador de volumen de apps» para activar o desactivar toda la función. Ajusta cada control en esta página, incluido el volumen de las aplicaciones. Activa DDC/CI en el menú de la pantalla externa. El mezclador solo muestra los controles de brillo y volumen que admiten la pantalla y su conexión. En «Estilo de visualización», elige «Plegado» o «Desplegado compacto» para el indicador de volumen y brillo. La retroiluminación del teclado y el bloqueo de mayúsculas tienen interruptores separados. Si la isla no puede mostrar el indicador, macOS gestiona las teclas. Cada app muestra el icono, el nombre, el control de volumen y el botón de silencio en una fila. Las pantallas externas muestran el volumen a la izquierda y el brillo a la derecha en la misma fila. Los indicadores de volumen y brillo siguen la prioridad «Aviso temporal». Sustituyen temporalmente el contenido plegado de menor prioridad en la pantalla correspondiente y lo restauran al terminar. Se admiten tanto el Modo muesca como el Modo Dynamic Island.

Pulsa Control–Option–Command–X para silenciar o reactivar el micrófono. Puedes grabar otro atajo en la misma sección. Los atajos guardados se conservan. Sustituir el indicador de volumen y brillo requiere Monitorización de entrada y Accesibilidad. Los indicadores del teclado solo requieren Monitorización de entrada. El mezclador por aplicación usa Grabación de audio del sistema. Consulta los permisos y abre Ajustes del Sistema desde Ajustes → Permisos. El anillo en Ajustes → Permisos muestra los permisos concedidos respecto al total. Los avisos de uso de la cámara y el micrófono aparecen en la isla contraída. Los avisos solo leen el estado de actividad. Un micrófono rojo tachado confirma que la entrada predeterminada está silenciada. Con el mezclador abierto y el control de silencio del micrófono activado, el permiso de micrófono ya concedido permite ver un medidor horizontal que se ilumina según el volumen de la voz y mantiene grises las marcas no alcanzadas. La captura se detiene al cerrar la página, desactivar el control, silenciar el micrófono, bloquear la pantalla o revocar el permiso. No se guarda audio. El medidor llena el ancho disponible de la fila con marcas estrechas. Usa el icono del micrófono para silenciarlo o reactivarlo. El aviso de uso del micrófono muestra un icono blanco a la izquierda y solo «En uso» a la derecha, sin botón de cierre. Las interrupciones breves del estado de actividad no repiten el aviso. Cuando la isla está desplegada, la confirmación de silencio o reactivación aparece dentro de ella. El indicador del micrófono muestra el estado de la entrada: apagada al silenciarla y encendida al reactivarla.

Al ajustar la retroiluminación del teclado, la isla muestra el brillo. Requiere un teclado cuyo nivel se pueda leer. Al alternar Caps Lock, la isla muestra si está activado o desactivado.
- «Duplicar notificaciones del sistema» (desactivado por defecto, en Ajustes → Información → Otros) muestra los banners de macOS de otras apps en la isla dinámica mediante acceso de Accesibilidad basado en eventos, sin sondeo. Haz clic para abrir la app de origen o pulsa × para cerrarlo; las alertas propias de Zisla se excluyen. La página Inicio expandida conserva las notificaciones recientes durante 30 minutos (en pausa mientras está abierta), apila y despliega las del mismo origen y añade un botón para borrarlas todas en la barra de Inicio.

### Transferencia por red local

1. Transferencia por red local está activada de forma predeterminada. Puedes desactivarla en Ajustes → Información → Otros → Estante. En la bandeja, haz clic con el botón derecho en un archivo, carpeta o captura guardada, o abre Acciones tras seleccionar varios elementos. Elige Transferencia por red local, introduce la validez del enlace, entre 1 y 60 minutos (10 por defecto) y pulsa Iniciar la transferencia. La ventana para compartir se abre centrada en la pantalla donde está el puntero y permanece centrada cuando cambia el tamaño de su contenido.
2. Pulsa Copiar enlace para compartir la URL. Usa un iPhone, un dispositivo Android o un PC con Windows en la misma red local de confianza. Escanea el código QR o abre el enlace copiado en el navegador y pulsa Descargar. Las carpetas y las selecciones múltiples se descargan en ZIP.

Puedes volver a usar el enlace hasta que caduque. Si un dispositivo se desconecta de la red local, el enlace queda inaccesible. Si ambos dispositivos se reconectan antes de la caducidad y el Mac conserva su dirección, el enlace puede volver a funcionar. Haz clic en el botón de cierre de la barra de título, pulsa Esc o desactiva la función para revocar el enlace. Los archivos se transfieren mediante HTTP sin cifrar.

### Pegado secuencial

Recopila texto, imágenes y archivos, incluidos los duplicados, y pégalos uno a uno en el orden de copia. El pegado secuencial está desactivado de forma predeterminada. Al terminar la recopilación y después de cada pegado, la Isla dinámica muestra una vista previa del siguiente elemento y cuántos quedan.

Activa Pegado secuencial en Ajustes → Funciones → Medios y archivos. Personaliza los atajos en Ajustes → Información → Otros.

1. Pulsa una vez el atajo «Iniciar o detener la recopilación» o elige «Empezar a recopilar» desde el icono de zisla en la barra de menús.
2. Copia los elementos en orden y vuelve a pulsar el mismo atajo o finaliza la recopilación desde la barra de menús. La Isla dinámica avisa al iniciar o detener la recopilación y cada vez que se añade un elemento a la cola.
3. Enfoca un destino que admita pegar y elige «Pegar siguiente elemento» en la barra de menús o pulsa su atajo una vez por elemento. Usa la barra de menús o tu atajo de «Vaciar cola» para borrar los elementos restantes.

Los atajos predeterminados son ⌃⇧⌘D para «Iniciar o detener la recopilación», ⌃⇧⌘P para «Pegar siguiente elemento» y ⌃⇧⌘R para «Vaciar cola». Cada atajo requiere Control, Mayúsculas, Comando y una letra disponible, y puede borrarse en cualquier momento. Los atajos no válidos, en conflicto o no disponibles se borran automáticamente y se notifican en la Isla dinámica. Comando+V sigue siendo el atajo de pegado del sistema. Pegar requiere permiso de Accesibilidad de macOS. Command+V pega en el campo actual, incluidos los campos de contraseña y los editores personalizados. La recopilación omite las apps de origen excluidas en Acciones rápidas y las copias marcadas como privadas o temporales.

Las Acciones rápidas para el contenido copiado se pausan durante la recopilación y se reanudan con la primera copia posterior. La cola se guarda en memoria y se vacía al desactivar la función. Si el destino o el portapapeles cambian antes del envío, o si el envío falla, el elemento sigue en la cola. Se conserva cualquier copia posterior. No se recuperan las copias sobrescritas entre dos comprobaciones del portapapeles.

### Funciones entre módulos

- **Elementos fijados al escritorio** — Ajustes → Funciones → Ventana → Elementos fijados al escritorio. Haz clic derecho en un elemento de «Estante», «Historial del portapapeles», «Notas Rápidas» o «Eventos de Calendario» y elige «Fijar al escritorio». Arrastra la tarjeta desde el encabezado. Arrastra el tirador de la esquina inferior derecha o un borde de la tarjeta para cambiar su tamaño. Las imágenes mantienen sus proporciones originales. Arrastra la vista previa de un archivo fijado al Finder o a otra app. Selecciona texto en la tarjeta y pulsa Command+C para copiarlo. Haz clic en una tarjeta para resaltarla. Haz clic en una zona vacía del escritorio para resaltar todas las tarjetas. Si la transparencia está activada, al volver a la ventana de una app las tarjetas usan Liquid Glass en macOS 26 o posterior y cristal esmerilado en versiones anteriores. Las vistas previas abreviadas muestran el principio y el final del texto. Haz clic en la tarjeta y desplázate por ella para leer todo el texto. Elige «Editar» para editar el contenido completo. Al editar texto en una tarjeta, pulsa Comando+S o Comando+Retorno para guardar o Esc para cancelar. Copia con Command+C y pega con Command+V. Deshaz con Command+Z y rehace con Command+Shift+Z. Elige «Siempre delante» para mantener la tarjeta delante de las ventanas de las apps. Elige «Dejar de mantener arriba» para devolverla al escritorio. Elige «Cerrar» para quitar una tarjeta. Desactiva «Elementos fijados al escritorio» para ocultarlas todas y vuelve a activarlo para recuperarlas. Pulsa Command+W para cerrar la tarjeta. Al guardar los cambios de una tarjeta del portapapeles, se actualiza la tarjeta y se añade una entrada al historial. Los del texto del estante, las notas y la agenda se guardan en el elemento original. Las imágenes, los vídeos y los demás archivos son de solo lectura.
- **Reproducción actual:** MediaRemote muestra carátula, título, progreso, letra desplazable y controles, incluidos botones de retroceso y avance (15 s por defecto; 5, 10, 15, 30, 60 s o desactivado en Ajustes → Información del sistema → Intervalo de salto); Core Audio identifica la fuente real como alternativa. Las fuentes pausadas, detenidas o silenciadas se ocultan. En estado contraído, el modo detallado vuelve automáticamente al modo compacto cuando no hay letra sincronizada o se reproduce un vídeo. Si faltan metadatos globales de MediaRemote o pertenecen a otra aplicación, zisla consulta la aplicación de audio activa por su identificador de paquete para mostrar el título del contenido antes de recurrir al nombre de la aplicación.
- **Descargas del navegador:** Muestra fuente y progreso de Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera y Arc en Inicio, estado contraído y avisos laterales. Un archivo `.crdownload` en la carpeta temporal del sistema no basta para que aparezca una tarjeta de descarga.
- **Entrada de voz:** Atajos con alternancia o pulsar para hablar, atajos globales personalizados, reconocimiento del sistema, organización local o remota e historial local. El complemento oficial opcional «LipSense» (`dev.zisla.lip-reading`, desactivado por defecto) ejecuta modelos locales de lectura labial en inglés y mandarín que se descargan por separado. LipSense ejecuta la inferencia INT8 ONNX localmente y descarga automáticamente el modelo inactivo. Configura el atajo y el modo de grabación en Ajustes → Entrada de voz. Activa LipSense una sola vez en Ajustes → Plugins. La página Entrada de voz muestra el estado de la combinación y el acceso al modelo. El reconocimiento de voz del sistema admite chino e inglés. LipSense ofrece modelos de lectura labial para ambos idiomas. El modelo chino ocupa unos 1,1 GB y solo se licencia para investigación no comercial. Para descargar el modelo de lectura labial y el vocabulario, zisla prueba primero con ModelScope si la región del Mac es China continental y con Hugging Face en las demás regiones. Si falla, prueba con la otra fuente. Descarga el modelo en Ajustes → Entrada de Voz. La descarga continúa al cerrar los ajustes. Sigue el progreso en una tarjeta independiente en Inicio de la Isla dinámica En Ajustes → Entrada de voz, elige un idioma de reconocimiento o usa el del sistema. Descarga cada modelo de lectura labial por separado. Con el modelo correspondiente instalado y el acceso a la cámara concedido, LipSense combina audio y lectura labial en la entrada de voz global, Glider y Luma / Orbit. También añade en Entrada de voz el modo predeterminado y atajos opcionales para combinado, solo voz y solo lectura labial. Los pesos para mandarín son solo para investigación no comercial.
- **Acciones rápidas:** Tras cada copia, un pequeño aviso de la isla ofrece vista previa enriquecida y acciones: abrir enlaces, mostrar archivos en Finder, buscar con motor elegible, traducir, calcular, crear eventos desde fechas y guardar textos largos o imágenes. Tras una descarga o AirDrop, el mismo atajo abre la carpeta; lo controla Acciones rápidas independientemente del progreso del navegador. Reconoce URL, rutas, correos, teléfonos, colores CSS con muestra en vivo, aritmética, fechas y horas, texto de idioma distinto al sistema, código, texto con recuentos, miniaturas de imagen y referencias de archivos. Se activa por botones, el atajo adicional predeterminado Command+N o modificador/botón lateral configurado. Incluye gesto de copia manteniendo botón izquierdo y clic derecho, desactivado por defecto, lista de aplicaciones excluidas, interruptores por tipo y modo ligero de recordatorio.
  «Avisar cuando macOS no pueda abrir una app» está activado de forma predeterminada y requiere permiso de Accesibilidad.
  Elige el motor en Ajustes → Acciones rápidas → Motor de búsqueda. Si la región de macOS es China continental, el motor predeterminado es Búsqueda de Yuanbao. En las demás regiones se usa Google. Las actualizaciones conservan el motor guardado.
  Acciones rápidas incluye «Coincidencia en Notas rápidas y portapapeles»: al copiar una palabra clave, busca entradas que contengan ese texto en Notas rápidas y el historial del portapapeles (excluyendo coincidencias exactas) según la Prioridad de coincidencia configurada en Ajustes → Acciones rápidas (Primero Notas rápidas o Primero portapapeles). La acción predeterminada copia el resultado al portapapeles sin volver a disparar Acciones rápidas para que lo pegues donde necesites.
- **Gestión de CLI y Skills:** Detecta, instala, actualiza y elimina CLI de IA habituales y gestiona Skills locales en Ajustes.
- **Mascotas de escritorio:** En Ajustes → Mascota puedes previsualizar las mascotas integradas e importadas. «Mascota fija» mantiene una sola mascota. «Rotación aleatoria» incluye todas por defecto. Limita la lista en «Mascotas para el sorteo». El cambio se hace a medianoche según la hora local. En «Intervalo de cambio», elige «Personalizado» para indicar una duración entre 1 segundo y 99:59:59. El valor inicial es de 1 hora. Coloca la mascota a cualquier lado de la isla. Al desplegar la isla en una pantalla, las mascotas de las demás pantallas permanecen en su sitio. Revisa la vista previa del primer fotograma antes de importar una mascota. Las mascotas se muestran siempre en una cuadrícula de 6 columnas, con las importadas primero y desplazamiento vertical dentro de una zona de 300 puntos de alto. Importa mascotas desde la parte superior de esta zona y elimina las importadas desde sus tarjetas. Las tarjetas seleccionadas usan la misma superficie neutra Liquid Glass que los ajustes de apariencia. La barra de desplazamiento interna permanece visible y los bordes superior e inferior usan los mismos efectos de desvanecimiento y escala que la página de ajustes. En la rotación aleatoria, Intervalo de cambio aparece justo debajo de Modo de mascota, seguido del selector de lado. En la rotación aleatoria, Seleccionar Todo cambia a Deseleccionar Todo cuando se seleccionan todas las mascotas. Vaciar la selección oculta la mascota hasta que vuelvas a elegir una.
- **Actualizaciones:** El canal Release o Preview resuelve una vez por ejecución el código de país de salida pública. `CN` consulta primero el appcast firmado de Gitee y reintenta GitHub una vez; otros códigos consultan GitHub y reintentan Gitee una vez. Si la consulta no está disponible, Gitee sigue primero. Sparkle descarga, verifica, instala y reinicia. Cambiar canal afecta comprobaciones automáticas y manuales. Las comprobaciones automáticas de versiones de la app y los CLI son diarias; los CLI comparten un horario. Las comprobaciones manuales siguen disponibles. Ajustes → Comentarios y actualizaciones reúne los comentarios, los enlaces a GitHub y Gitee, la política de actualización, la información de versión y las acciones de actualización. La cronología de notas de esta página muestra 3 versiones por página y el texto sigue el idioma seleccionado entre los 17 idiomas. Al completar una actualización solo aparece un aviso breve; abre esta página para leer las notas, cuya ventana ya no se abre automáticamente al iniciar. Pulsa × para cancelar la descarga. Cuando la actualización esté lista, elige «Reiniciar para completar la actualización». Elige «Comprobar Actualizaciones» en el control compacto de esta página y, si hay una versión nueva, «Descargar actualización»; la búsqueda, el progreso de descarga y el reinicio permanecen aquí, sin ventanas de actualización independientes.
- **Apariencia e interacción:** Ajustes sigue el sistema o usa tema claro u oscuro. La isla admite superficies transparentes o esmeriladas, expansión fijada, varios monitores, Spaces y pantallas externas sin muesca. Con el navegador a pantalla completa, pasa el puntero sobre la isla para expandirla en el mismo espacio. «Islas flotantes en modo contraído» está desactivado de forma predeterminada. En la muesca o la posición de la cámara, los avisos temporales, las cuotas y el progreso de descargas aparecen en cápsulas laterales. Hay como máximo una cápsula por lado. El silencio del micrófono es un aviso temporal que sigue la prioridad de los recordatorios temporales y se retira automáticamente al terminar la duración de respuesta visual existente. No se muestra un icono permanente para un dispositivo silenciado. Las tareas de IA prolongadas y los medios permanecen en la isla principal. En ambos estilos de cuota, el icono del proveedor se sitúa en el centro del anillo. El estilo compacto muestra solo el anillo y el icono; el detallado añade los valores. La mascota se desplaza hacia fuera en su propio lado. Las cápsulas se separan y fusionan al estilo del iPhone con puentes que se afinan desde la isla principal hacia la cápsula, simétricos a ambos lados, y permanecen visibles en las capturas. Todas las islas flotantes y los puentes temporales heredan el material contraído seleccionado —negro, vidrio esmerilado o Liquid Glass—, incluida la elección de cada pantalla.
- En Ajustes → General → Estilo de Dynamic Island, «Apariencia de Dynamic Island» ofrece «Esqueumórfico» o «Plano» (predeterminado); el modo esqueumórfico incluye un temporizador mecánico con tambor metálico graduado e indicador fijo, ajustable al arrastrar o desplazar con el scroll, manteniendo las formas limpias de los botones con sombreado vítreo sutil, acentos luminosos al pasar el cursor o activar y efecto de hundimiento al pulsar; los reflejos son discretos. El tambor no permite cambiar la duración mientras el temporizador está en marcha o en pausa. «Limpiar Pantalla» extiende el negro desde el clic hasta cubrir toda la pantalla (al instante con Reducir movimiento); «Mantener Pantalla Activa» esqueumórfico conserva el sol y el texto a la izquierda y un flujo luminoso dorado difuso a la derecha, con movimiento suave continuo solo mientras está activado y estático con Reducir movimiento. En la caja de herramientas con estilo esqueumórfico, los iconos de limpieza de pantalla, limpieza de teclado, limpieza de archivos y papelera son de color blanco puro en reposo. El interior de los iconos de pantalla, teclado y papelera permanece transparente hasta pasar el cursor, activarse o iniciar una animación.
- **Valores predeterminados:** Las instalaciones nuevas habilitan los módulos. Cada función, indicador contraído, aviso lateral, métrica de menú y comportamiento de actualización se ajusta independientemente; las instalaciones anteriores conservan su configuración.
- Con varias pantallas conectadas, Ajustes → General → Modos de pantalla permite elegir para cada una el modo Dynamic Island (posición de cámara o personalizada), el modo muesca u ocultarla. Con una sola pantalla, este ajuste se oculta y se usa la apariencia global; al volver a conectarlas se recupera la configuración guardada de cada pantalla. La expansión, las acciones rápidas, la grabación y los mensajes temporales sustituyen solo la isla de su propia pantalla. Puedes elegir en qué pantallas se muestran las notificaciones de actividad. Elige por separado negro, vidrio esmerilado o Liquid Glass para la isla contraída de cada pantalla donde se muestre. Las pantallas sin una selección propia usan el material global.
- En Ajustes → Notificaciones y bienestar, activa «Mostrar la isla cuando está inactiva» para ver una isla con el material elegido para el estado contraído en el modo muesca o en la posición de la cámara cuando no haya actividad. Desactiva la opción para ocultarla en reposo. Las islas en posiciones personalizadas permanecen visibles. Si las pantallas usan distintos modos, el ajuste indica a cuáles se aplica.

### Herramientas independientes y flujos

- **Catálogo de complementos:** En Ajustes → Complementos, busca enlaces oficiales y de terceros por nombre, ID o URL. El catálogo está en `mac/Resources/PluginDirectory.json`. Importa una carpeta o un ZIP. Selecciona Probar para ver el mensaje del manifiesto o Eliminar para quitar el registro local. Coloca `plugin.json` en la raíz de la carpeta. El ZIP puede contener el manifiesto en su raíz o dentro de una sola carpeta. Los complementos de terceros enlazados a repositorios de GitHub, Gitee, GitLab, Codeberg, Bitbucket o GitCode muestran un botón de Star junto a sus acciones para abrir el enlace del complemento.
- **Glider (complemento oficial, desactivado por defecto):** Activa Glider (nombre provisional) en Ajustes → Complementos. Los atajos predeterminados son ⌃⇧A para voz, ⌃⇧B para texto y ⌃⇧C para seleccionar un objetivo. El campo de texto aparece centrado debajo de la Isla dinámica. El campo de texto predice tu siguiente acción a partir del contexto local y el historial; pulsa Tab para rellenarlo. En un Mac con chip de Apple y macOS 27 o posterior, descarga Qwen3-VL 2B en Ajustes → Glider. La página Inicio de la Isla dinámica muestra una tarjeta de progreso por descarga. Glider abre la app que indiques y comprueba la imagen y los controles de accesibilidad de la ventana de destino antes de cada paso. Consulta el estado de Glider en Info de IA → Ejecutar la tarea. Elige un modelo local o un canal con clave API compatible con imágenes para guiar u operar tu Mac por texto o voz (`⌘D` con el panel enfocado). Requiere permisos de Grabación de pantalla y Accesibilidad. El modelo solo recibe imágenes de la ventana de destino. Las solicitudes de imagen bloquean redirecciones HTTP, las acciones sensibles requieren confirmación de forma predeterminada y pulsar Esc una vez cierra Glider y detiene la tarea solo cuando el panel de Glider tiene el foco del teclado. Desactivado por defecto. Usa el ID oficial `dev.wzz.zisla.desktop-assistant`, que no puede sobrescribir un manifiesto local. La velocidad de acción admite Lento, Equilibrado (predeterminado) y Rápido. Glider sigue funcionando mientras usas otras aplicaciones. Esc solo detiene la tarea cuando el panel de Glider tiene el foco del teclado. La entrada de voz solo transcribe sin guardar archivos de audio. Admite protocolos Compatible con OpenAI, OpenAI Responses, Compatible con Anthropic y Compatible con Gemini. Las acciones sensibles (enviar, entregar, eliminar, comprar, compartir, Terminal/Ajustes/Contraseñas, teclas Intro/Borrar/Guardar/Cerrar, arrastres o pasos marcados por el modelo) esperan confirmación. También se detiene ante entrada segura, bloqueo de pantalla, reposo o cambios de pantalla, excluyendo a Zisla de la captura. Los complementos activos con ajustes aparecen en el grupo Complementos debajo de Otros. En «Aprobación de acciones», elige «Aprobación inteligente» (opción predeterminada) o «Actuar directamente». Las órdenes de voz esperan una breve pausa para completar la transcripción antes de enviarse y siguen escuchando la siguiente orden al terminar hasta que detengas o cierres Glider.
  - «Mostrar cursor de acción» (`showCursor`) está activado de forma predeterminada e indica el objetivo y el paso actual. El indicador se excluye de las capturas y desaparece al detener la tarea, pulsar Esc o iniciar la entrada segura.
  - Glider puede trabajar en segundo plano en las apps compatibles. Envía la entrada únicamente al destino verificado sin mover el puntero del ratón. Si no puede verificar el destino, se detiene.
  - Selecciona un objetivo y escribe «click here 10 times» o «keep clicking here». Durante los clics, puedes dar otra instrucción o usar «pause», «resume» o «stop». Si empiezas por voz, Glider sigue escuchando mientras hace clic. Contrae el panel para silenciar el micrófono.
  - En los ajustes de Glider, pulsa «Importar skill» y elige un archivo (`.md`/`.markdown`/`.txt`) o una carpeta. Puedes activar, desactivar o eliminar cada skill por separado. En la cabecera YAML opcional, indica en `apps` los nombres de las apps o sus identificadores de paquete. Si lo dejas en blanco, la skill se aplica a todas. Las skills solo aportan sugerencias. Se mantienen las reglas de seguridad, privacidad y confirmación.
  - En los ajustes de Glider, añade paquetes `.app` en «Aplicaciones bloqueadas» para impedir que Glider los capture, abra o controle (coincidencia por Bundle ID sin distinguir mayúsculas).
- **Luma · Chat de agente** (`dev.zisla.agent-chat`) Complemento oficial desactivado por defecto. Actívalo en Ajustes → Complementos y ábrelo desde la página Luma en la Isla dinámica o desde la Paleta de comandos. Las herramientas se ejecutan automáticamente con una cronología desplegable de entradas y resultados; cuando una tarea necesite controlar el escritorio, `operate_mac` invoca Glider automáticamente si está activado y configurado, según los permisos del chat y ajustar por chat el esfuerzo de razonamiento (o desactivado), el tamaño de contexto y 3 modos de permiso (Preguntar siempre / Aprobar automáticamente / Acceso completo). Haz clic secundario para renombrar, agrupar por ruta de carpeta de Finder o archivar; restaura o elimina en «Chats archivados». Implementado íntegramente en Swift HTTP propio, con modelos locales, 4 protocolos remotos (Compatible con OpenAI, OpenAI Responses, Compatible con Anthropic, Compatible con Gemini) mediante un editor estilo Magpie (detección de protocolo, modelo de prueba, prueba por modelo, lista multimodelo, icono propio/obtenido, mostrar/ocultar clave API y ventanas de contexto detectadas) y puertas de enlace locales CC Switch (15721) y magpie (3425) sin copiar credenciales. Las automatizaciones (tareas programadas) están disponibles en la barra lateral de Luma: programación única, por intervalo (cada N minutos), diaria y semanal, con modelo, modo de permiso e interruptor por tarea, «Ejecutar ahora» e historial en hilo de chat dedicado (guardado en `Luma/sessions.json`). Los chats y el archivo se guardan en este Mac. Selecciona texto de un mensaje para comentarlo o responderlo, crea una bifurcación desde cualquier turno y pega o adjunta imágenes y archivos. El atajo de nuevo chat (⌃⇧N por defecto) expande la Isla dinámica y abre el nuevo chat en Luma. Elige el modelo debajo del campo de texto. Usa el + de la izquierda para adjuntar archivos, Captura de aplicación y Seleccionar captura (selector con ajuste al estilo de Glider), y el micrófono junto a Enviar para dictar (⌘D). Atajos predeterminados de Captura de aplicación: pulsar tres veces U para Luma y pulsar tres veces R para Orbit. Vuelve a grabarlos en los ajustes de Luma u Orbit (una sola tecla normal se activa con triple toque, una sola tecla modificadora con doble toque y una combinación de teclas al pulsar; los atajos de una sola tecla requieren Monitorización de entrada y las teclas pulsadas se siguen escribiendo en la app en primer plano). Las capturas requieren Grabación de pantalla y el texto de Accesibilidad (AX) requiere Accesibilidad. El campo crece de 1 a 5 líneas y después permite desplazarse por el texto.
- **Orbit · Asistentes de escritorio (nombre provisional)** (`dev.zisla.orbit`) Extensión oficial desactivada por defecto. Actívala en Ajustes → Extensiones y abre Orbit en la Dynamic Island para crear bots con plantillas oficiales (official.json sin conexión) o de terceros (third-party.json). Cada bot mantiene una conversación duradera, «Memoria a largo plazo» editable (también actualizable con `update_memory`) y un avatar integrado o de imagen/GIF personalizado (animado al trabajar, con grupos en la barra lateral (sin archivo ni página de ajustes separada), respeta Reducir movimiento), además de voz, notas de reunión, adjuntos, Captura de aplicación / Seleccionar captura (selector con ajuste al estilo de Glider; predeterminado: pulsar tres veces U para Luma y R para Orbit; configurable en los ajustes de Luma u Orbit donde una sola tecla normal se activa con triple toque y una sola tecla modificadora con doble toque con Monitorización de entrada mientras las teclas se siguen escribiendo en la app en primer plano, y una combinación se activa al pulsar; se aplican los permisos de Grabación de pantalla y Accesibilidad) y tareas programadas. Se guarda localmente en SQLite en Orbit/bots.sqlite, separado de Luma. Cada bot ofrece nivel de razonamiento, ventana de contexto y 3 modos de permisos, e invoca `operate_mac` automáticamente mediante Glider si está activo y configurado, o Computer Use integrado si Glider está desactivado. Añade plantillas en ~/Library/Application Support/zisla/Orbit/bots/third-party.json con rutas relativas o enlaces HTTPS directos a .md y pulsa Actualizar en el editor. [Guía](https://wzz6423.github.io/zisla/help.html?lang=es#guide-orbit)
- **Beam** (`dev.zisla.cloud-share`) Complemento oficial, desactivado de forma predeterminada. Actívalo en Ajustes → Complementos para mostrar la acción Beam junto a Transferencia LAN en los menús contextual y de selección múltiple de la Bandeja. Sube archivos (o archivos ZIP temporales limpiados automáticamente para carpetas o selecciones múltiples) a tu propio bucket S3 / Cloudflare R2 mediante AWS SigV4 en Swift puro (solo HTTPS, redirecciones bloqueadas, Secret Access Key almacenada únicamente en el Llavero de macOS, URL de CDN opcional o enlaces GET prefirmados de 15 min/1 h/24 h/7 d — que incluyen el Access Key ID no secreto en el historial local cuando no hay CDN personalizado — y eliminación remota), luego copia el enlace o escanea el código QR. Sin servidor central. Las subidas PUT únicas admiten hasta 5 GiB y las credenciales S3 / R2 se guardan de forma atómica en un solo elemento del Llavero.
- **Estudio de grabación:** Ábrelo en barra de menús o Ajustes. Graba pantalla, ventana o región con audio del sistema, micrófono y cámara opcionales. Edita vídeo, audio, imágenes y texto en varias pistas, incluidos subtítulos, zooms, animaciones y efectos de retrato y voz; previsualiza antes de exportar vídeo, GIF, Live Photo o audio. Algunos formatos necesitan FFmpeg; HDR depende del dispositivo. Importa imágenes, vídeo y audio desde la estantería a la biblioteca manteniendo proyecto y cronología actuales. En la línea de tiempo del estudio, Delete/Forward Delete/Command+Delete elimina los clips seleccionados; Command+A selecciona todo, Command+C copia, Command+X corta, Command+V pega, Command+Z deshace y Command+Shift+Z rehace. Command+S guarda el proyecto. Cuando un campo de texto tiene el foco, los atajos de edición actúan sobre el texto. Haz clic con Command para alternar la selección de un clip.
  Abre el teleprompter en la barra de grabación y escribe o pega el guion. Arrastra el asa superior para moverlo y los bordes para ajustar el tamaño. Al pasar el puntero, puedes ajustar la velocidad, el tamaño de letra, el interlineado y la opacidad del texto y del fondo, centrar el texto o reflejarlo horizontalmente. Se excluye de forma predeterminada. Marca «Grabar el teleprompter» antes de empezar para incluirlo en esta grabación de pantalla o región.
- **Herramientas de imagen, audio y PDF:** Ábrelas desde Ajustes. Imagen tiene 9 operaciones locales y exportación por lotes/ZIP. Audio tiene 27 operaciones, incluidas mezcla, normalización LUFS y tratamiento de ruido, y requiere FFmpeg y ffprobe. Al desplazarte por la lista de operaciones de audio, las etiquetas e iconos se reducen arriba y se amplían abajo. PDF tiene 13 operaciones; Office necesita LibreOffice u OpenOffice. En las herramientas de imagen o PDF, abre Añadir marca de agua, elige texto o imagen y una posición única o repetida en toda la página. Ajusta color (solo texto), posición (colocación única), tamaño, opacidad, rotación y separación (repetición) y exporta un archivo independiente; el texto del PDF sigue siendo seleccionable. La exportación con marca de agua conserva la página de destino, la posición y el zoom de los enlaces internos del PDF.
- **Resumen diario:** Elige entre 8 plantillas y selecciona métricas en Ajustes, previsualiza y exporta PNG manualmente o a una hora diaria. Las métricas no disponibles no se presentan como cero medido. La exportación automática se programa a la hora elegida y reutiliza las mediciones del sistema existentes.
- **Vistas previas de ventanas:** Pasa por Dock o cambia con Command+Tab y haz clic en una vista previa para activar su ventana. Se ordenan de la más antigua (izquierda) a la más reciente (derecha), y al pasar el cursor sobre una tarjeta del Dock se muestra una vista rápida temporal de la ventana. Gestiona función y permisos en Ajustes.
- **Notas contextuales y reuniones:** Mantén el atajo de nota y agita el puntero para adjuntar una nota a página, ventana o escritorio. Los eventos con enlaces muestran cuenta atrás 10 minutos antes; entra, crea una nota o vincula una existente. Gestiona las notas en la estantería.
- **Agitar para soltar:** Agita el puntero al arrastrar archivos para revelar el destino; activa el gesto de forma independiente.
- **Salida de audio y preferencias:** Elige dispositivo en el área multimedia. Ajustes selecciona fuente automática o reproductor preferido, diseño compacto y condiciones de parada del sonido ambiental.
- **Cuotas y reinicios de IA:** Supervisión y Ajustes muestran cuotas, horas de muestreo y reinicio y avisos de cuota baja, incluidas ventanas 5h/7d y presupuestos Grok Build USD disponibles. Son distintos del historial local de tokens. Las cuotas Gemini y Claude/GPT de Antigravity tienen supervisión, visualización y avisos independientes. Las cuotas de conversación de Gemini App usan un Cookie web de la cuenta de Google elegida; Gemini CLI se supervisa por separado. El historial de tokens incluye el uso guardado en las bases de datos locales de conversaciones de Antigravity. La supervisión de IA muestra los bots de Rakazo Desktop en ejecución. Zisla importa el historial de tokens de la instalación nativa en Pi incluso con la aplicación de escritorio cerrada. Grok Build importa turnos completados desde ~/.grok/sessions. Se conservan las fechas y los modelos originales sin duplicar el uso al volver a analizarlo. Grok Build importa inicialmente hasta 168 días de uso y después lee los cambios con una superposición de 24 horas. Las “Alertas de cuota baja” son temporales y se cierran automáticamente. Para mantener visible la cuota, activa “Información permanente de cuota” en Ajustes → AI. Esta opción está disponible para islas en una posición personalizada y para Modo muesca o Posición de la cámara con “Islas flotantes en modo contraído” activado. La cuota permanente sigue activada cuando terminan las tareas de IA. Los interruptores de cuota se pueden cambiar aunque falten credenciales. El estado del proveedor indica si se necesita iniciar sesión o usar una cuenta conectada para la facturación. Instala la aplicación o CLI antes de activar la supervisión. Guarda las Cookies del sitio antes de activar la cuota correspondiente. La supervisión y visualización de Gemini y Claude/GPT en Antigravity siguen separadas. Para Gemini App, guarda la Cookie de gemini.google.com/usage de cualquier cuenta de Google que quieras supervisar; Gemini CLI es independiente. Delta y Zed comparten el presupuesto de los modelos alojados. En «Zed / Delta», guarda la Cookie de dashboard.zed.dev de la cuenta que usas en Delta. La nueva Cookie sustituye a la anterior y determina qué cuenta se supervisa en Zed y Delta. Con la supervisión de cuotas desactivada, Ajustes muestra el estado de inicio de sesión detectado. GPT y Codex usan el proxy de Ajustes → Red si está activado. Cursor aparece como Grok Build y conserva sus ajustes. Instala o actualiza Antigravity CLI (agy) por separado de Gemini CLI. Consulta la cuota de agy en Antigravity. Copilot CLI y Qoder pueden usar las sesiones locales. Haz clic en el icono de la llave para autorizar el acceso a la cuenta o región seleccionada. Antigravity.app tiene prioridad sobre Gemini.app cuando ambas están abiertas, y solo recurre a Gemini.app o la CLI agy si Antigravity.app no está disponible. Las cuotas mensuales de terceros de Google AI Ultra conectadas se muestran por separado como OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini y fx · Gemini (icono de llave para autorizar el llavero de fx); Amp · Gemini no tiene un punto de consulta local verificado. Las conversaciones activas de Antigravity (conversation_summaries.db, agrupando subagentes activos en su chat raíz) y las sesiones de OpenCode v2 (session_v2) se supervisan directamente desde bases SQLite locales de solo lectura.
- **Preajustes de arrastre** — Los Preajustes de arrastre están activados de forma predeterminada. Configúralos en Ajustes → Información → Otros → Estante. Asigna un nombre y elige copiar a una carpeta, mover a una carpeta, mover a la papelera, ZIP, conversión de imágenes, cambio de tamaño de imágenes, conversión de audio o Transferencia por red local. Elige una carpeta de destino para las operaciones que generan archivos. Suelta archivos en el preajuste del estante o de la ventana que aparece al agitar, o selecciona archivos del estante y haz clic en el preajuste. Mover y Papelera solo admiten archivos originales. Se pide confirmación antes de mover a la papelera y se eliminan las referencias del estante tras mover los archivos correctamente. Las imágenes se reducen proporcionalmente según el lado más largo elegido, las imágenes pequeñas mantienen su tamaño y se guardan en PNG. El audio se convierte al formato elegido, M4A de forma predeterminada. Transferencia por red local abre su ventana de uso compartido. Pulsa Iniciar la transferencia para crear el enlace. Los archivos existentes se conservan y los nombres nuevos reciben un número. La conversión y el cambio de tamaño de imágenes requieren libvips de Componentes de dependencias. La conversión de audio requiere FFmpeg y ffprobe.
- Pulsa «Vaciar el estante» en su barra de herramientas y confirma para eliminar todos los elementos. Los archivos originales se conservan en Finder.

- La paleta de comandos está activada de forma predeterminada. Su interruptor está en Ajustes → Funciones → Ventana. Configura su atajo y Atajos de Apple en Ajustes → Información → Otros, la última página del grupo Información. Se conservan las opciones y los atajos guardados. Usa ⇧⌘S de forma predeterminada o registra otro atajo global, como ⌘K. Vuelve a pulsar este atajo o pulsa Esc para cerrar la paleta de comandos. Usa ↑ y ↓ para desplazarte y Retorno para seleccionar. Puedes buscar en cualquier idioma compatible o usar pinyin chino, como baochiliangping, bao chi liang ping o las iniciales bclp. Selecciona Mantener Pantalla Activa para abrir su interruptor en la Caja de Herramientas. Haz clic en × para borrar la búsqueda y volver a la lista completa. La paleta sigue el ajuste de vidrio esmerilado o Liquid Glass de la isla, con la parte superior negra y la inferior translúcida. Para incluir la paleta abierta en una captura, pulsa el atajo de captura de Zisla y arrastra para abarcarla. [Paleta de comandos](https://wzz6423.github.io/zisla/help.html?lang=es#guide-command-palette) El botón × sigue visible cuando la búsqueda está vacía. Al borrarla, el campo de búsqueda conserva el foco. En Ajustes → Información → Otros, activa Atajos de Apple para ver los atajos que ya están en este Mac. Selecciona un atajo para ejecutarlo.

- La isla expandida y las superficies de cristal compartidas (como la paleta de comandos y las acciones rápidas) siguen Ajustes → General → Apariencia tanto en modo Liquid Glass como en Vidrio Esmerilado: el modo Claro degrada hacia una parte inferior translúcida blanquecina y el modo Oscuro hacia un gris ahumado (con degradados opacos equivalentes cuando Reducir transparencia está activado).
- En Ajustes → General → Estilo de Dynamic Island, «Paisajes de estaciones, fiestas y ciudades» (desactivado por defecto) añade detalles compactos en las esquinas que siguen automáticamente la estación actual, festividades e idioma de la app (y efectos sutiles del clima actual en el campo de búsqueda y la cabecera de Ajustes al activar el clima); permanece estático con Reducir movimiento.
- En Ajustes → General → Gestos del trackpad, los tres gestos con dos dedos están activados por defecto y se pueden ajustar por separado: deslizar horizontalmente en el encabezado para cambiar de módulo habilitado (compatible con RTL), horizontalmente en la cápsula multimedia contraída para cambiar de pista y horizontalmente en un aviso temporal o HUD contraído para cerrarlo al instante. Nunca interceptan listas desplazables, controles deslizantes ni diales mecánicos, y respetan Reducir movimiento.

- En Ajustes → AI → CLI y Skills, activa según necesites las actualizaciones automáticas de los CLI instalados compatibles con la comprobación de versiones. En Skills, selecciona destinos y “Enlace simbólico” o “Copia de archivos”; usa “Sincronizar Skills Ahora” para actualizar las copias. Las actualizaciones automáticas y los destinos están desactivados en configuraciones nuevas. Los interruptores de los destinos de sincronización y los Skills encontrados están al final de cada fila.
- Los destinos de sincronización de Skills cubren el directorio de usuario predeterminado de cada Agent administrado y permanecen desactivados por defecto. GLM Coding comparte Claude Code (~/.claude/skills). Grok usa ~/.grok/skills; OpenCode usa ~/.config/opencode/skills; Pi usa ~/.pi/agent/skills.
- En Ajustes → Información del sistema, activa “Separado”, “Combinado” (dos filas) o ambos. “Icono de estado combinado” reúne batería, Wi-Fi y una métrica en directo; al pulsarlo se abre la monitorización del sistema. Las islas con posición personalizada también pueden mostrar estos iconos.
- En Ajustes → Red, activa un proxy http, https, socks5 o socks5h para comandos y comprobaciones de actualizaciones de CLI de IA, gestión de dependencias y herramientas recomendadas, y descargas multimedia. El estado de conexión comprueba el host y el puerto del proxy. Al activarlo, las consultas de cuotas de GPT y Codex también usan este proxy.
- Tras copiar un comando de shell, elige “Ejecutar en primer plano” para ejecutarlo en Terminal o iTerm, o “Ejecutar en segundo plano” para una ejecución silenciosa. Copiarlo no lo ejecuta. La ejecución en primer plano puede solicitar permiso de Automatización.

### Orden de teclado de acciones rápidas

El aviso asigna `Command+1` a `Command+9` y después `Command+0` según el orden de las acciones. El activador adicional predeterminado de configuraciones nuevas es `Command+N`, que ejecuta la primera acción; `Command+Delete` cierra el aviso. Configura activador, botón lateral y orden en Ajustes. Las actualizaciones conservan cada combinación guardada explícitamente, incluido el antiguo `Command+1`, atajos propios y activadores borrados; solo configuraciones nuevas o sin campo de activador adoptan `Command+N`.

### Ubicaciones de guardado

Ajustes → Ubicación de guardado elige carpetas independientes para descargas, capturas, herramientas de imagen, grabaciones, PDF, acciones rápidas y resúmenes. Las configuraciones nuevas usan subcarpetas de `~/Downloads`: `picture` para capturas/imágenes, `video` para grabaciones, `pdf`, `quick` y `daily`. Audio usa un diálogo de exportación para elegir archivo o carpeta. La estantería mantiene referencias a originales; capturas guardadas y estado de notas contextuales se gestionan en `~/Library/Application Support/zisla`, mientras los proyectos usan la carpeta de grabación. El texto de notas rápidas vive en Notas de Apple.

[ayuda y guías paso a paso](https://wzz6423.github.io/zisla/help.html?lang=es#help) — La ayuda detalla los puntos de acceso, los pasos, los permisos y las ubicaciones de guardado.

### Atajos y almacenamiento de capturas

Después de fijar una imagen, inicia otra captura y coloca el puntero sobre la imagen fijada para ajustar la selección a su ventana.

Los resultados del reconocimiento de texto dejan espacio debajo del icono y a ambos lados, y ajustan las líneas largas. El diálogo tiene una altura máxima; los resultados largos se desplazan verticalmente dentro de él. La copia conserva el texto completo. El icono del resultado tiene esquinas redondeadas. Los bordes de desplazamiento de los resultados de reconocimiento y de los ajustes se desenfocan gradualmente; al llegar al principio o al final, la primera o la última línea se ve con claridad. Las listas de correo y de notas y los editores de notas de la Isla Dinámica usan los mismos bordes de desplazamiento suaves. El texto desenfocado también se desvanece suavemente hacia el fondo, sin una línea divisoria visible ni cortes bruscos. La transición es más amplia en los editores de notas y también cubre la parte superior de cada página de la Isla Dinámica y ambos paneles de ajustes. Las ventanas de resultados del reconocimiento de texto se abren centradas en el área útil de la pantalla actual. El ajuste de capturas a ventanas también incluye la ventana de ajustes de zisla.

Las flechas usan «Cónico» de forma predeterminada. El selector de estilo muestra «Cónico» a la izquierda y «Línea» a la derecha.

La acción **Guardar en bandeja** está entre **Fijar** y **Copiar**. Conserva la imagen final editada, incluidas anotaciones y capturas con desplazamiento completas, en Transferencia sin copiarla al portapapeles. PNG y metadatos, incluidos aplicación original y hora, se guardan localmente en SQLite y sobreviven al reinicio. **Capturas guardadas** solo muestra esas tarjetas.

«Conservar capturas editables» está activado de forma predeterminada. Elige «Seguir editando» en la tarjeta de la captura en la bandeja. «Aplicar cambios» actualiza el mismo elemento y mantiene abierto el editor. Al activar la opción, la imagen original y las anotaciones se guardan en este Mac. Al eliminar la captura guardada también se eliminan esos datos. La copia y la exportación usan el PNG final. Si desactivas la opción, las nuevas capturas se guardan solo en PNG y se conservan los originales anteriores. Usa «Cuentagotas» para elegir un color y copiar su código HEX. Al copiar la imagen o un color, la Isla dinámica muestra «Copiado en el portapapeles».

**Resaltador** sigue a **Pincel** y dibuja resaltado translúcido; conserva líneas finales y marcadores circulares por defecto, desactivables en su menú. **Extraer** sigue a **Desenfocar** y admite extracción de sujeto o fondo de macOS y selección libre de cualquier zona. Varios contornos conservan su unión, con Seleccionar todo y Borrar; los píxeles no elegidos quedan transparentes y se puede deshacer. Las esquinas tienen radio 0 por defecto. Arrastra el control encima de la selección o usa **Radio de esquina**; la etiqueta muestra `r`. PNG tiene esquinas transparentes y volver a 0 restaura los píxeles originales.

Al seleccionar una captura, sitúa el puntero sobre un color y pulsa `C` para copiar su valor HEX; el indicador de color muestra el atajo. Al copiar, «Copiado» sustituye brevemente el aviso y después este vuelve a aparecer.

En el editor de capturas o imágenes, elige «Rectángulo» o «Resaltador». Pulsa `Control+C` para activar o desactivar «Selección inteligente de regiones». Pasa el puntero para previsualizar texto, enlaces o áreas rectangulares que el Mac detecta de forma local. Haz clic en un resultado. Arrastra de una línea a otra para seguir los saltos de línea. Si no seleccionas texto, puedes dibujar un rectángulo a mano. «Radio de las esquinas» aparece en la misma fila que el color y el grosor en las opciones de «Rectángulo». Por defecto, las esquinas son rectas. La forma se conserva al exportar a PNG y al guardar para volver a editar. Después de seleccionar texto con la selección inteligente, arrastra los dos tiradores de los extremos para ajustar el rango; se ajustan automáticamente a los límites del texto. Los rectángulos y las elipses tienen por defecto el borde rojo y el relleno transparente. Elige el borde o el relleno y usa un color predefinido, la paleta o el cuentagotas. También puedes ajustar el radio arrastrando el control directamente sobre el rectángulo seleccionado. Puedes girar las elipses con el control de rotación. Al seleccionar una flecha, el control muestra su grosor actual y aplica los cambios al instante.

Abre «Desenfoque» en la barra de herramientas del editor de capturas y elige «Ocultación inteligente». El análisis comienza de inmediato. Si no hay coincidencias, «Ocultación inteligente» sigue seleccionada y la captura no cambia. Filtra los resultados en Categorías a la derecha. Puedes mover o eliminar cada área por separado. Selecciona correo, teléfono, dirección IP, dirección web, tarjeta de pago o clave de acceso. Elige Desenfoque o Mosaico y ajusta la intensidad. El análisis rápido de texto se ejecuta en este Mac y solo cuando lo inicias. El reconocimiento puede omitir contenido; revisa cada marca antes de compartir. Copiar y exportar utilizan la imagen procesada. Si mantienes editables las capturas guardadas, la imagen original y las anotaciones permanecen en este Mac. El mosaico sustituye el área cubierta por bloques sintéticos opacos sin muestrear los píxeles originales.

| Contexto | Acción | Atajo predeterminado |
| --- | --- | --- |
| Global | Captura de pantalla | `Control+1` |
| Global | Captura con desplazamiento | `Control+2` |
| Editor de captura | Fijar | `Control+1` |
| Editor de captura | Guardar en bandeja | `Control+2` |
| Editor de captura | Rectángulo | `Control+3` |
| Editor de captura | Elipse | `Control+4` |
| Editor de captura | Pincel | `Control+5` |
| Editor de captura | Resaltador | `Control+6` |
| Editor de captura | Flecha | `Control+7` |
| Editor de captura | Número | `Control+8` |
| Editor de captura | Texto | `Control+9` |
| Editor de captura | Desenfocar | `Control+0` |
| Editor de captura | Extracción | `Control+A` |
| Editor de captura | Captura con desplazamiento | `Control+B` |
| Editor de captura | Selección inteligente de regiones | `Control+C` |
| Editor de captura | Copiar | `Enter` |
| Editor de captura | Guardar | `Command+S` |
| Editor de captura | Deshacer | `Command+Z` |
| Editor de captura | Rehacer | `Command+Shift+Z` |

Los ajustes muestran y registran atajos globales y del editor. Copiar, Guardar, Deshacer y Rehacer se muestran pero no se regraban. Los atajos del usuario se conservan al actualizar; Fijar es una acción del editor, no un atajo global independiente, y su menú sigue disponible.

Los atajos del editor siguen el orden de herramientas: `Control+1` a `Control+9`, `Control+0`, `Control+A`, `Control+B` y letras siguientes. La asignación omite `Q`, `M`, `N` y `W`: pulsar Command por error podría salir, minimizar, abrir o cerrar ventanas. Las combinaciones del usuario siguen permitidas.

Al actualizar, disposiciones antiguas intactas, incluida Fijar/Guardar en bandeja, pasan una vez a los valores anteriores. Si se personalizó cualquier atajo, se conserva la disposición; las acciones nuevas eligen una combinación Control libre en el mismo orden seguro si hay conflicto. Estas combinaciones iniciales también se pueden regrabar.


Las baterías de accesorios, el catálogo de aplicaciones y los calendarios se actualizan cada 180 segundos en horarios escalonados. Los recordatorios siguen el intervalo elegido, 45 minutos por defecto, y responden a la activación y al bloqueo.

### Movimiento y respuesta háptica

Haz doble clic en el contenido de un elemento del historial del portapapeles para copiarlo; aparece brevemente una marca de verificación en su fila. Un trackpad Force Touch también puede dar una respuesta háptica suave. Añadir o quitar un favorito muestra una breve confirmación arriba, incluso cuando desaparece el último favorito. Notas rápidas usa la misma selección de cristal móvil que la barra lateral de Ajustes. Los botones de acción planos muestran un fondo y se reducen al pulsarlos; los porcentajes de volumen no silenciados del mezclador tienen más contraste. Los filtros del portapapeles están centrados en la barra de título. En el modo Liquid Glass, al arrastrarlos se ve la misma refracción de colores que en Ajustes. La página aparece al expandir la isla y los cambios de módulo conservan el deslizamiento y el fundido. Una suave onda de color indica la dirección del flujo de energía en el panel de la batería. Con «Reducir movimiento», el flujo queda estático mientras se actualizan las lecturas y los botones conservan el fondo de pulsación sin cambiar de tamaño. Si falla la búsqueda del nombre del lugar después de localizarlo, el tiempo conserva las coordenadas; cancelar sigue deteniendo la solicitud. Al cargar más entradas, la barra de desplazamiento se superpone a la lista sin reservar una columna vacía. Al cambiar de página, la lista vuelve al principio. Al eliminar una entrada, esta se desvanece; con «Reducir movimiento», desaparece de inmediato.

## Inicio rápido

Salvo que se indique lo contrario, ejecuta los comandos de SwiftPM y `Scripts/` siguientes desde el directorio `mac/`.

### Entorno

- macOS 14 o posterior para ejecutar la aplicación
- Usa Xcode 27.2 (Swift 6.4.2 y SDK de macOS 27.2) con Metal Toolchain en un Mac con chip de Apple para compilar y probar en el mismo entorno que CI.
- Opcional: `yt-dlp` y `ffmpeg`; Office a PDF también necesita LibreOffice u OpenOffice

Si `xcrun --find metal` no encuentra el compilador, ejecuta `xcodebuild -downloadComponent MetalToolchain`.

Con Homebrew:

```bash
brew install yt-dlp ffmpeg
brew install --cask libreoffice
```

### Ejecutar desde el código fuente

```bash
swift run zisla
```

La aplicación inicia como accesorio de la barra de menús. Mueve el puntero a los 6 px del centro superior de la pantalla actual para desplegar o elige «Mostrar isla» en el icono de menú.

Para probar un intervalo de 5 segundos en la versión de depuración, ejecuta `ZISLA_DEBUG_PET_ROTATION_SECONDS=5 make run` desde la raíz del repositorio. Activa «Rotación aleatoria» y selecciona al menos dos mascotas. Ejecuta `make update` sin la variable para recuperar el intervalo guardado.

### Registrar el rendimiento

Ejecuta desde la raíz del repositorio en macOS con Python 3. Inicia la versión de depuración con `make run` o abre la versión oficial instalada. Si no hay procesos coincidentes, se registra `waiting` y se siguen los inicios y reinicios posteriores.

```bash
python3 -B mac/Scripts/monitor-performance.py --variant debug --output ~/Desktop/zisla-debug.jsonl
python3 -B mac/Scripts/monitor-performance.py --variant release --interval 2 --samples 60 --output ~/Desktop/zisla-release.jsonl
```

Omite `--variant` para registrar ambas versiones. Solo la selección por versión sigue los reinicios. `--pid 12345` registra un proceso en ejecución cuyos datos se pueden leer y sus descendientes. La captura se detiene cuando ese proceso termina o se reutiliza su PID. El intervalo predeterminado es un segundo; `--samples` limita las ventanas. `Ctrl+C` o `SIGTERM` detiene la captura. Se crean las carpetas superiores, se rechazan los archivos existentes y los nuevos registros tienen permisos exclusivos del propietario (`0600`).

El campo `total_fields` de los metadatos enumera las métricas agregadas en `totals`.

JSONL contiene metadatos y muestras con fecha y hora, escritas inmediatamente, con datos por proceso y totales: uso de CPU (100 % = un núcleo), tiempo de CPU, ciclos, instrucciones, CPI del intervalo (ciclos por instrucción), memoria residente/física/bloqueada/virtual/máxima, totales y velocidades de lectura/escritura de disco, escrituras lógicas, incrementos y velocidades TCP/UDP, hilos/hilos activos, prioridad, fallos de página/entradas de páginas, cambios de contexto, llamadas Mach/Unix, mensajes IPC y despertares. `libproc` proporciona las métricas del proceso y convierte los ticks CPU Mach a segundos; `nettop` proporciona los incrementos de red durante el intervalo configurado.

Los contadores no disponibles, las filas de red ausentes y los totales incompletos son `null`; se conservan los errores. CPI depende del hardware y macOS. Los descendientes se descubren en cada intervalo; los servicios separados/XPC y los procesos que terminan entre muestras no se atribuyen por completo. GPU, FPS y potencia en vatios no están disponibles. La captura añade carga. Los registros incluyen rutas ejecutables, sin argumentos ni direcciones de red.

### Compilar una `.app`

```bash
Scripts/generate-icon.sh
Scripts/build-app.sh
open "dist/zisla.app"
```

Para incluir el auxiliar oficial `yt-dlp`:

```bash
Scripts/fetch-yt-dlp.sh
Scripts/build-app.sh
```

`fetch-yt-dlp.sh` descarga una versión autónoma oficial fija de `yt-dlp_macos`, verifica el archivo oficial `SHA2-256SUMS` y comprueba sin conexión la imitación del navegador antes de instalarla en `Tools/yt-dlp`. Esta versión incluye `curl_cffi` y curl-impersonate; Homebrew instala curl-impersonate como dependencia de su fórmula yt-dlp. Zisla comprueba esta capacidad antes de sustituir un Helper gestionado y conserva la versión existente si falla la validación.

## Integración de herramientas de IA

### Detección automática

zisla lee estado de sesiones público o local estable y extrae solo eventos estructurados y metadatos necesarios para determinar las tareas. No lee instrucciones ni contenidos de respuestas.

| Entorno | Detección automática |
| --- | --- |
| OpenAI / Anthropic | Codex CLI y Desktop, Claude Code y sus entornos anfitriones |
| GitHub / Google / xAI | GitHub Copilot CLI y VS Code, Gemini CLI y Desktop y Grok CLI |
| Herramientas independientes y regionales | Pi, Kimi Code, Qwen Code, Qoder, ZCode Desktop y CLI, TRAE, OpenCode, Harnext/Harness y WorkBuddy |

Esperar aprobación o respuesta es amarillo, errores de herramientas o comandos rojo y ejecución normal verde; las fuentes simultáneas se agrupan rojo, amarillo, verde. El sidecar Qwen solo está activo mientras vive su PID, evitando informes obsoletos al salir.

Si una aplicación de chat no persiste eventos estructurados, no se distingue de forma fiable entre aplicación abierta inactiva y modelo generando. Esas herramientas, incluido ChatGPT, deben usar el hook `zislactl` siguiente; zisla no simula actividad con procesos residentes.

### Protocolo local `zislactl`

`zislactl` escribe estado e historial de uso en SQLite:

```text
~/Library/Application Support/zisla/ai-state.sqlite
```

El historial sobrevive a reinicios, actualizaciones por sustitución y limpieza de tareas. Solo se pierde al borrar datos de la aplicación manualmente.

Ejemplo:

```bash
swift run zislactl update \
  --id build-42 \
  --provider claude \
  --title "Refactor index" \
  --progress 68 \
  --detail "17/25"

swift run zislactl usage \
  --provider claude \
  --input-tokens 12400 \
  --output-tokens 2100 \
  --model claude-opus-4-8

swift run zislactl finish --id build-42 --detail "Complete"
```

Los proveedores canónicos incluyen `claude`, `codex`, `gemini`, `grok`, `gpt`, `copilot`, `kimi`, `qwen`, `coder`, `zcode`, `trae`, `opencode`, `pi`, `harness` y `doubao`; los alias habituales se normalizan automáticamente. Llámalo desde hooks, wrappers de shell o scripts.

La lista de tareas y el estado contraído usan el logotipo oficial de cada herramienta para identificar la fuente.

Consulta la [referencia de integración CLI](Docs/cli-reference.md) para el protocolo.

Las tarjetas de estado enviadas con zislactl aparecen directamente en Inicio de la isla, con una acción rápida opcional.

La opción «Aprobación y respuesta rápida de IA en la isla» (Ajustes → IA) está desactivada por defecto. Al activarla, las tareas de IA en espera (`blocked`) muestran controles de Permitir, Rechazar y respuesta rápida que encolan respuestas estructuradas en local para hooks de `zislactl`, sin leer prompts ni respuestas.

## Progreso de descargas del navegador

zisla escucha progreso público de archivos macOS en Descargas y combina extensiones temporales, atributos extendidos de origen y navegadores activos para identificar la fuente. No lee historial ni solicita red para conocer progreso; el indicador final permanece unos tres segundos. Acciones rápidas usa el mismo origen y ofrece Abrir carpeta cuando una transferencia correcta llega al destino final. La duración sigue sus ajustes y el aviso de copia o transferencia más reciente sustituye al anterior.

La extensión compartida .part se atribuye a Firefox tras comprobar en segundo plano los identificadores de archivo abiertos para escritura. Si no se pueden inspeccionar los procesos, Firefox debe estar abierto. Cuando desaparece el archivo temporal, la tarjeta se oculta tras unos 0,5 segundos y conserva los datos para una confirmación de éxito posterior.

## Descargador

Los ejecutables se resuelven en este orden:

1. `zisla.app/Contents/Helpers/yt-dlp`
2. `/opt/homebrew/bin/yt-dlp`
3. `/usr/local/bin/yt-dlp`
4. `~/.local/bin/yt-dlp`

La URL pasa a `Process` como argv independiente y no mediante shell. Se ignoran configuración y plugins, se desactiva `--exec`, se limita a un elemento y se verifica que el archivo final quede en el directorio autorizado.

Sin `ffmpeg`:

- Vídeo prefiere pistas AVC/MP4 y M4A y las empaqueta en MP4 con AVFoundation; el formato de un archivo se conserva.
- Audio prefiere M4A o conserva el formato original.
- Si yt-dlp recibe HTTP 412, no encuentra formato o no está disponible, Bilibili obtiene pistas DASH con API de solo lectura y sigue el empaquetado nativo sin otra herramienta.

## Notas

Las notas Markdown usan Notas de Apple como única fuente. Puedes crear, consultar, editar y eliminar notas existentes, no solo añadir nuevas.

- **Lista:** Al entrar, JXA (`osascript -l JavaScript`) lee títulos y fechas de notas no eliminadas y ordena por modificación reciente. Volver de Notas actualiza; Eliminadas recientemente se oculta. Elige para editar, actualiza, crea o elimina desde el menú contextual.
- **Consulta y edición:** AppleScript lee `plaintext`, fuente Markdown, en el editor. `TextEditor` escribe tras unos 0,8 segundos de inactividad para evitar una llamada por tecla. Las notas nuevas se crean en Notas de Apple y se seleccionan.
- **Vista previa:** El analizador de bloques renderiza títulos, listas sin orden/ordenadas/de tareas, citas, bloques de código, separadores, negrita, cursiva, código en línea, tachado y enlaces como `AttributedString`.
- **Almacenamiento:** La fuente se guarda como texto en `body`, escapando HTML y conservando líneas vacías. Leer `plaintext` restaura la fuente; Notas de Apple muestra texto plano, no Markdown renderizado.
- **Permisos:** La primera lectura o escritura solicita automatización macOS para Notas; un rechazo muestra fallo en lista o editor.

Notas no conserva segunda copia local; Notas de Apple es el almacenamiento.

## Permisos y privacidad

- **Calendario:** Calendario y Recordatorios se solicitan por separado al entrar; se actualizan tras crear, eliminar o completar.
- **Ubicación:** Tiempo solicita una vez la ubicación sin rastreo continuo; otras ubicaciones se buscan, guardan y eliminan en Ajustes.
- **Archivos y descargas:** Directorios elegidos usan marcadores de seguridad; Transferencia no copia originales.
- **Portapapeles:** Instalaciones nuevas habilitan historial y Acciones rápidas (que controlan la detección local de enlaces) con interruptores independientes. Cada `changeCount` reconoce como máximo un enlace local; no registra parámetros ni llama API de borrar, declarar tipos o escribir, por lo que no sustituye el portapapeles universal.
- **Acciones rápidas:** Habilitadas, se ejecutan localmente cada `changeCount` y gestionan descargas terminadas y AirDrop. Modificadores solos y botones laterales pueden requerir monitorización; el gesto opcional envía ⌘C sintético y requiere Accesibilidad. Reconocimiento nunca usa red; abrir, buscar, traducir y guardar requiere clic o activador explícito. Exclusiones y tipos controlan avisos de copia; el interruptor controla también transferencias terminadas.
- **Estado de IA:** Solo lee eventos y metadatos necesarios para determinar las tareas.
- **Voz:** Micrófono y reconocimiento solo se acceden tras acción explícita. Grabaciones, transcripciones y texto organizado se gestionan localmente; este se envía solo al modelo, proveedor o perfil elegido, y credenciales remotas se guardan en base privada.
- **Bluetooth y dispositivos:** La batería de accesorios y dispositivos móviles Apple confiables se lee solo al abrir Batería bajo Sistema.
- **Cámara y monitorización:** Espejo y vista previa/grabación solicitan cámara. Gestiona el acceso de LipSense a la cámara en Ajustes → Permisos. Sonidos, estadísticas, limpieza y activadores modificadores/laterales usan monitorización; estadísticas locales e interruptores independientes.
- **Pantalla y audio del sistema:** Capturas, grabaciones y vistas previas leen pantalla con permiso de grabación. Graba fuentes seleccionadas localmente; micrófono/cámara se solicita solo si se habilitan. El mezclador necesita macOS 14.4+ y grabación del sistema, con taps Core Audio locales.
- **Descargas del navegador:** Se consultan el progreso público de archivos, los archivos temporales de descarga y la información de procesos locales con identificadores de archivo abiertos para escritura. Las consultas usan las API libproc de macOS en segundo plano. No se leen el historial del navegador ni el contenido de las páginas.
- **Multimedia:** MediaRemote da metadatos y salida Core Audio confirma reproducción. Es un framework privado, así que esta compilación no sirve para envío directo al Mac App Store; sin metadatos se usa la aplicación de audio activa. La búsqueda de letras y créditos completos envía el título y el artista a LRCLIB, NetEase Cloud Music, Kuwo Music, Kugou Music y QQ Music cuando hace falta.
- **Red:** Las previsiones consultan China Weather, Open-Meteo y MET Norway según la región, con fuentes adicionales cuando faltan datos. Las alertas oficiales se obtienen por separado de China Weather o WeatherKit. El canal resuelve una vez por ejecución el país vía `ipinfo.io/country`: `CN` Gitee→GitHub, otros GitHub→Gitee y fallo Gitee primero. Bilibili usa información de vídeo de lectura, URL y CDN; reconocer enlaces no conecta. Cuotas contactan proveedores; traducción, edición IA y limpieza opcionales contactan modelo o CLI elegido. Voz puede usar Apple según sistema/idioma. Instalar/actualizar dependencias y CLI, consultar IP y acciones de red explícitas también hacen peticiones.
- **Automatización:** Notas usa AppleScript/JXA para listar, ver, editar, crear y eliminar. Necesita autorización, no red y guarda en Notas de Apple.

## Pruebas

```bash
swift test
```

## Documentación

- [Diseño de arquitectura y rendimiento](Docs/architecture.md)
- [Referencia de integración CLI](Docs/cli-reference.md)
- [Diseño de firmas y publicaciones](Docs/releasing.md)
- [Dependencias incluidas en el repositorio (inglés)](../../../../mac/Vendor/README.md)
- [Avisos de terceros (inglés)](../../../../mac/Resources/ThirdPartyLicenses/README.md)

## Limitaciones del sistema

- macOS no tiene API pública Dynamic Island; la muesca se deduce de `safeAreaInsets` y área auxiliar superior, y pantallas sin muesca usan la misma simulación propia.
- Vídeo DRM, inicio de sesión, bloqueo y algunas aplicaciones exclusivas a pantalla completa pueden no exponer datos o permitir superposición.
- Aplicaciones sin integración multimedia pueden exponer fuente pero no garantizar título, carátula o progreso; vídeo pausado, parado o silenciado se oculta deliberadamente.
- El navegador debe publicar progreso macOS o usar temporales reconocibles en Descargas para mostrar porcentaje.
- Salud de batería, temperatura, potencia actual y accesorios dependen de hardware, conexión y datos macOS; campos ausentes aparecen no disponibles.
- Office a PDF necesita LibreOffice u OpenOffice; otras operaciones son locales.
- Paquetes no notarizados pueden exigir **Abrir igualmente**. Versiones estables usan un certificado autofirmado para mantener permisos tras actualizar; Sparkle verifica cada actualización con clave pública EdDSA antes de extraer, sustituir y reiniciar.

## Licencia

[PolyForm Noncommercial License 1.0.0](../../../../LICENSE.md). Se permite uso no comercial; vender o usar comercialmente este software está prohibido.
