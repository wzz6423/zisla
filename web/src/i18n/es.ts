import { createCatalog } from './createCatalog';

export const es = createCatalog({
  meta: {
    documentTitle: 'zisla · Espacio de trabajo dinámico',
    description:
      'zisla es un espacio nativo de macOS para tareas de IA, informes diarios y edición de grabaciones, con mascotas propias, capturas y permisos reunidos.',
    ogTitle: 'zisla · Pon lo que ocurre donde puedas verlo',
    ogDescription:
      'Mantén tus tareas de IA y tu día a la vista, graba y edita en Mac, importa tu mascota y gestiona los permisos en un lugar.',
  },
  tagline: 'Espacio de trabajo dinámico nativo para macOS',
  header: {
    navAriaLabel: 'Navegación principal',
    brandHomeAriaLabel: 'Inicio de zisla',
    menuOpenLabel: 'Abrir menú de navegación',
    menuCloseLabel: 'Cerrar navegación',
    menuButtonTitle: 'Abrir navegación',
    navItems: {
      help: "Ayuda",
      showcase: 'Funciones',
      ai: 'Flujo de IA',
      download: 'Descargar',
      changelog: 'Registro de cambios',
      faq: 'Preguntas frecuentes',
      developers: 'Desarrolladores',
    },
    downloadCta: 'Descargar',
    downloadCtaAriaLabel: 'Ir a la sección de descargas',
    languageLabel: 'Idioma de la interfaz',
    themeLabel: 'Apariencia',
    themeModes: { auto: 'Automático (sistema)', light: 'Modo claro', dark: 'Modo oscuro' },
  },
  hero: {
    eyebrow: 'ESPACIO DE TRABAJO NATIVO PARA MACOS',
    title: 'zisla<br><em>Lo que ocurre,<br>justo donde puedes verlo.</em>',
    lede:
      'Reúne tareas de IA, medios, archivos y agenda en la parte superior de la pantalla. Después de copiar algo, una barra de acciones rápidas independiente lo previsualiza arriba y sugiere el siguiente paso. Aparece cuando hace falta y se aparta al terminar.',
    downloadCta: 'Descargar',
    downloadCtaAriaLabel: 'Descargar',
    sourceCta: 'Ver código',
    sourceCtaAriaLabel: 'Ver el código fuente de zisla en GitHub',
    hints: [
      'Mueve el puntero a la parte superior para expandir, sin hacer clic',
      'Después de copiar, pulsa Command+N para el siguiente paso inteligente',
      'Se oculta sola sin interrumpir tu trabajo',
    ],
  },
  proof: {
    ariaLabel: 'Descripción del producto',
    items: {
      modules: { title: '{count} módulos superiores', desc: 'Activa los flujos que necesitas' },
      os: { title: 'macOS 14+', desc: 'Una experiencia de escritorio nativa' },
      displays: { title: 'Varias pantallas', desc: 'Funciona con notch y pantallas externas' },
      local: { title: 'Local primero', desc: 'El estado de IA nunca lee tus conversaciones' },
    },
  },
  showcase: {
    eyebrow: 'UN SOLO PUNTO DE ENTRADA / FLUJOS DIARIOS',
    title: 'Los flujos diarios, <span>en la parte superior de la pantalla.</span>',
    lede:
      'Desde tareas de IA hasta el portapapeles, la agenda y el estado del sistema, zisla reúne los flujos dispersos detrás de un único punto de entrada.',
    ariaLabel: 'Catálogo de funciones de zisla',
    summaryMono: '{modules} MÓDULOS / {groups} FLUJOS',
    summaryLede:
      "Estas funciones reflejan el código fuente actual e incluyen implementaciones aún no publicadas. Consulta las notas de tu versión instalada para comprobar su disponibilidad.",
    summaryNote:
      '{modules} módulos superiores y {features} funciones independientes, desde vistas previas de ventanas y capturas hasta gestión de IA y apps recomendadas.',
    groupNames: {
      island: 'Flujos superiores',
      ai: 'Flujo de IA',
      daily: 'Información diaria',
      tools: 'Utilidades',
    },
    groupCount: '{count} módulos',
    pointsAriaLabel: 'Puntos destacados de {name}',
    modules: {
      dashboard: {
        name: 'Inicio',
        caption:
          'Las tarjetas dinámicas solo aparecen durante una sesión de concentración, una tarea de IA, una descarga o una tarjeta de estado enviada; si no ocurre nada, no ocupan espacio. El inicio agrupa las tareas de IA en curso por aplicación y muestra directamente las tarjetas de estado enviadas con zislactl card-update junto con acciones rápidas opcionales.',
        points: ['Aparece cuando hace falta', 'Progreso en tiempo real', 'Diseño adaptable'],
      },
      shelf: {
        name: 'Bandeja',
        caption: "Guarda archivos en la bandeja para buscar, seleccionar y compartir. Crea ZIP o PDF, cambia tamaño o formato de imágenes y envía medios a notas o al estudio. Haz clic con el botón derecho en un elemento de la bandeja para fijarlo en el escritorio. «Conservar capturas editables» está activado de forma predeterminada. Elige «Seguir editando» en la tarjeta de la captura en la bandeja. Los Preajustes de arrastre copian o mueven archivos, crean ZIP, mueven originales a la papelera, cambian el tamaño o formato de las imágenes, convierten audio y abren Transferencia por red local. Comparte los archivos seleccionados mediante Transferencia por red local con un código QR o un enlace reutilizable que caduca entre 1 y 60 minutos. Para descargar, ambos dispositivos deben seguir en la misma red local.",
        points: ['Búsqueda, lotes y Preajustes de arrastre', 'Imágenes a PDF y Notas rápidas', 'Edición de vídeo en el estudio'],
      },
      clipboard: {
        name: 'Portapapeles',
        caption:
          "Busca en el historial local y en el texto de las imágenes. Filtra por tipo o aplicación, guarda favoritos y envía entradas a Notas rápidas. Activa Pegado secuencial para recopilar texto, imágenes y archivos en orden de copia y pegarlos uno a uno con atajos personalizables o desde la barra de menús.",
        points: ["Historial dentro de la isla", "Filtrado por tipo", "Cola de pegado secuencial"],
      },
      aiMonitor: {
        name: 'Monitor de IA',
        caption:
          'Reúne tareas y estados de CLI de IA, apps de escritorio e IDE. Los datos numéricos fiables alimentan las tendencias de tokens y el mapa de contribuciones; elige una fecha para ver tokens de entrada, salida y totales por proveedor y modelo. Consulta el historial en Ajustes, expórtalo completo como .xlsx o bórralo. Muestra cuotas reales, fechas de reinicio y avisos de cuota baja, incluidas las ventanas 5h/7d y los presupuestos de Grok Build en dólares cuando están disponibles. No lee el texto de prompts ni respuestas. Los diseños compactos también muestran la cuota restante en anillos. Elige las regiones de cada cuenta por separado; los registros diarios y los colores de la cuota restante coinciden en todos los diseños. Las cuotas Gemini y Claude/GPT de Antigravity tienen supervisión, visualización y avisos independientes. Las cuotas de conversación de Gemini App usan un Cookie web de la cuenta de Google elegida; Gemini CLI se supervisa por separado. El historial de tokens incluye el uso guardado en las bases de datos locales de conversaciones de Antigravity. Grok Build importa inicialmente hasta 168 días de uso y después lee los cambios con una superposición de 24 horas. Las cuotas mensuales de terceros de Google AI Ultra se muestran de forma independiente por agente como OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini y fx · Gemini; Amp · Gemini aparece como no compatible localmente.',
        points: ['Tareas de varias herramientas de IA', 'Historial por modelo y exportación .xlsx', 'Cuotas y fechas de reinicio'],
      },
      keyboardSound: {
        name: 'Sonidos del teclado',
        caption:
          'Reproduce 20 sonidos mecánicos integrados para las pulsaciones globales, con volumen ajustable y variación natural del tono, además de sonidos de liberación cuando están disponibles. Activa las estadísticas locales para ver el resumen, tendencias, historial, línea temporal de apps y mapa por tecla F1-F12. Los totales de voz, duración del dictado, velocidad y tiempo ahorrado aparecen en el panel del teclado. Las configuraciones nuevas activan sonidos y estadísticas, con controles separados.',
        points: ['20 sonidos integrados', 'Sonido al soltar y variación de tono', 'Estadísticas con control separado'],
      },
      download: {
        name: 'Descargador',
        caption:
          "Pega un enlace o deja que zisla lo detecte en el portapapeles al activarlo. Elige vídeo o audio y descarga en la carpeta predeterminada o en otra. Los enlaces compatibles muestran icono de origen, progreso en porcentaje y una animación de ondas al finalizar. Elige la carpeta de descargas en Ajustes → Ubicación de guardado, separada de capturas y grabaciones. Los enlaces Bilibili descargan la parte elegida. Gestiona los componentes en Ajustes → Componentes necesarios y, si quieres, actualiza a diario los ya instalados. El componente oficial yt-dlp incluye imitación del navegador. Zisla la comprueba sin conexión antes de instalarlo o sustituirlo; no hace falta instalar curl-impersonate por separado. Un proxy opcional admite descargas multimedia, solicitudes de CLI de IA y herramientas gestionadas.",
        points: ['Modos vídeo / audio', 'Carpeta predeterminada o propia', 'Origen y progreso en vivo'],
      },
      agenda: {
        name: 'Agenda y tiempo',
        caption:
          'Muestra el tiempo de tu ubicación y hasta seis lugares elegidos. Consulta, añade o elimina eventos y recordatorios y marca estos como completados. Los eventos con enlace de reunión muestran una cuenta atrás 10 minutos antes de empezar y permiten unirse con un clic. Crea una nota de reunión o vincula y desvincula notas contextuales existentes. La hora de actualización de la lista del tiempo aparece en la cabecera, a la izquierda del botón de actualizar. Si faltan datos del tiempo, otras fuentes completan el resultado más completo; los datos disponibles se conservan cuando no se puede obtener el resto.',
        points: ['Tiempo y calendario', 'Cuenta atrás de 10 minutos', 'Unirse y vincular notas'],
      },
      mail: {
        name: 'Correo',
        caption:
          'Lee las cuentas activadas en Mail. Consulta la bandeja de entrada, marca un mensaje o todos los mensajes que muestra la lista como leídos, responde, redacta y mueve mensajes a la Papelera desde la isla. Elige adjuntos al redactar; los permisos que faltan se explican con claridad. La bandeja de entrada se actualiza en segundo plano cada 5 minutos. La lista de correo solo se desplaza en vertical; los remitentes, asuntos y vistas previas largos se recortan al final de la línea. Si la lista se puede desplazar, la barra permanece visible sin cambiar el ancho de las filas. Al volver a abrir la isla, se muestra el mensaje seleccionado si aún está en la lista.',
        points: ['Cuentas de Mail', 'Responder y redactar en la isla', 'Permisos explicados'],
      },
      quickNotes: {
        name: 'Notas rápidas',
        caption:
          'Usa la app Notas del sistema para ver, editar, crear y eliminar notas con vista previa Markdown en vivo, y saltar directamente a las primeras nueve notas con Command+1 a 9. Los borradores se escriben de nuevo en Notas automáticamente. Previsualiza adjuntos manuscritos y edita el texto anterior o posterior conservando los originales. Navega entre notas con Command y las flechas. El texto pegado adopta la tipografía nativa del cuerpo de texto.',
        points: ['Datos en Notas', 'Editor Markdown', 'Borradores guardados automáticamente'],
      },
      volumeMixer: {
        name: 'Mezclador de volumen por app',
        caption: 'Ajusta el volumen y silencia por separado las apps que reproducen audio. Requiere macOS 14.4 o posterior y permiso para grabar audio del sistema. El volumen se recuerda por aplicación y las fuentes de audio obsoletas desaparecen cuando se detiene la reproducción. Ajusta el volumen de salida y el brillo de la pantalla uno al lado del otro en el mezclador de la isla, o silencia el micrófono predeterminado. Los avisos de uso de la cámara y el micrófono aparecen en la isla contraída. Cuando otra app usa el micrófono mientras está silenciado, la isla muestra brevemente su estado de silencio. Cada app muestra el icono, el nombre, el control de volumen y el botón de silencio en una fila. Las pantallas externas muestran el volumen a la izquierda y el brillo a la derecha en la misma fila.',
        points: ['Volumen por app', 'Silenciar por separado', 'macOS 14.4+'],
      },
      toolbox: {
        name: 'Utilidades',
        caption:
          'Temporizador de concentración, mantener la pantalla activa, limpieza de pantalla y teclado que bloquea también F1-F12, teleprónter, espejo y Papelera en una página. Pausa, reanuda o reinicia el Pomodoro y sigue su progreso en las vistas compactas horizontal y vertical. Inicia la limpieza de archivos innecesarios desde las utilidades con tus ajustes de limpieza del sistema y sigue el progreso y los resultados en la isla. El nombre del temporizador solo se aplica a la sesión actual y vuelve al predeterminado cuando termina o se cancela. En la isla contraída, el sol indica que la pantalla se mantiene encendida y el portátil que se impide el reposo por inactividad. Usa varias cuentas atrás con nombre junto al temporizador Pomodoro. Puedes pausar, reanudar o cancelar cada una. La muesca muestra la que acaba primero y la isla flotante, hasta dos filas. Al activar Mantener Pantalla Activa se desactiva el ajuste de reposo del sistema. Al apagar la función se vuelve a activar el ajuste si el temporizador «Mac y pantalla activos (temporizador)» está inactivo. El ajuste sigue activo al salir de zisla; vuelve a abrir zisla y desactiva la función directamente para restablecer el reposo normal. «Mac y pantalla activos (temporizador)» forma parte de la Caja de Herramientas sin interruptor independiente. Mantiene la pantalla encendida e impide el reposo por inactividad o con la tapa cerrada durante el tiempo elegido (30 minutos por defecto). Concede la autorización de administrador si se solicita. Puedes consultar el tiempo restante o cancelar antes. En la caja de herramientas con estilo esqueumórfico, los iconos de limpieza de pantalla, limpieza de teclado, limpieza de archivos y papelera son de color blanco puro en reposo. El interior de los iconos de pantalla, teclado y papelera permanece transparente hasta pasar el cursor, activarse o iniciar una animación.',
        points: ['Temporizador de concentración', 'Bloquea F1-F12 durante la limpieza', 'Teleprompter y espejo · cerrar con × arriba a la derecha · al cerrar, cambia de tamaño desde el centro y aparece el contenido de la isla'],
      },
      system: {
        name: 'Estado del sistema',
        caption:
          "Supervisa CPU, GPU, memoria, disco, red, ventiladores y temperatura NVMe SMART disponible. Consulta el historial por minuto para un intervalo de fechas, expórtalo en .xlsx o bórralo en Ajustes. Revisa salud, ciclos, temperatura y capacidad de la batería, carga de dispositivos cercanos e IPv4/IPv6 públicas. Elige modos automáticos de energía con corriente o batería y, si quieres, bajo consumo al 20 % o menos. Carga inmediatamente al 100 % cuando macOS lo permita. Revisa cachés, registros, preferencias residuales y espacios de IA huérfanos antes de moverlos a la Papelera; la limpieza opcional puede hacerse cada 7, 15 o 30 días. La limpieza programada está desactivada por defecto; elige solo elementos fiables o todos los procesables, incluidos los que requieren revisión. Ejecuta la limpieza en segundo plano y consulta el progreso y los resultados en la isla. Detecta instalaciones duplicadas y archivos residuales de actualizaciones. Los iconos de monitorización pueden mostrarse por separado, en dos filas o como un icono de estado combinado. Los gráficos cargan el intervalo de fechas elegido; las exportaciones conservan el historial completo. Configura el cambio automático de modo de energía en Ajustes → Estado del sistema y limpieza → Modo de energía.",
        points: ['Monitorización a nivel de chip', 'Gráficas de historial y exportación .xlsx', 'Revisa antes de mover a la Papelera'],
      },
    },
  },
  extensions: {
    eyebrow: 'DENTRO Y FUERA DE LA ISLA',
    title: 'Lejos de la isla, <span>sigue siendo una herramienta de escritorio.</span>',
    lede:
      'Capturas, herramientas de imagen y audio, dictado, medios, descargas del navegador y gestión de IA aparecen donde resultan fáciles de alcanzar.',
    ariaLabel: 'Capacidades de escritorio independientes',
    summaryMono: 'MÁS ALLÁ DE LA ISLA',
    summaryLede: 'Capacidades frecuentes, cada una en su lugar natural.',
    summaryNote:
      'Las vistas previas de ventanas, las capturas y las acciones rápidas están a mano; las apps recomendadas te ayudan a descubrir más herramientas de escritorio.',
    features: {
      floatingIsland: {
        title: 'Una isla flotante que se adapta',
        description: 'Usa la posición de la cámara o elige una posición en el borde de la pantalla. La posición propia se conserva al cambiar de modo. Los diseños compactos horizontales y verticales ajustan su longitud a iconos, tareas de IA, descargas y medios, con una opción para mostrar más información. Reordena los módulos arrastrándolos en Ajustes → Diseño de Dynamic Island o restaura el orden predeterminado. En la misma página puedes cambiar la prioridad de la información de estado compacta. Con varias pantallas conectadas, Ajustes → General → Modos de pantalla permite elegir para cada una el modo Dynamic Island (posición de cámara o personalizada), el modo muesca u ocultarla. Con una sola pantalla, este ajuste se oculta y se usa la apariencia global; al volver a conectarlas se recupera la configuración guardada de cada pantalla. La expansión, las acciones rápidas, la grabación y los mensajes temporales sustituyen solo la isla de su propia pantalla. Puedes elegir en qué pantallas se muestran las notificaciones de actividad. Elige por separado negro, vidrio esmerilado o Liquid Glass para la isla contraída de cada pantalla donde se muestre. Las pantallas sin una selección propia usan el material global. Con la isla desplegada, pulsa Comando+Flecha izquierda o Comando+Flecha derecha para recorrer los módulos visibles en bucle. «Islas flotantes en modo contraído» está desactivado de forma predeterminada. En la muesca o la posición de la cámara, los avisos temporales, las cuotas y el progreso de descargas aparecen en cápsulas laterales. Hay como máximo una cápsula por lado. El silencio del micrófono es un aviso temporal que sigue la prioridad de los recordatorios temporales y se retira automáticamente al terminar la duración de respuesta visual existente. No se muestra un icono permanente para un dispositivo silenciado. Todas las cápsulas tienen la misma altura que la de silencio. Las tareas de IA prolongadas y los medios permanecen en la isla principal. En ambos estilos de cuota, el icono del proveedor se sitúa en el centro del anillo. El estilo compacto muestra solo el anillo y el icono; el detallado añade los valores. La cápsula detallada ajusta su anchura al contenido. La mascota se desplaza hacia fuera en su propio lado. En la animación al estilo del iPhone, la cápsula se aleja de la isla principal y estira un puente más grueso junto a la isla principal y más fino hacia la cápsula, simétrico a izquierda y derecha, que termina estrechándose hasta romperse. En reposo, queda completamente separada. Al desaparecer, invierte el movimiento para volver a unirse a la isla principal. Las cápsulas siguen visibles en las capturas de pantalla. Todas las islas flotantes y los puentes temporales heredan el material contraído seleccionado —negro, vidrio esmerilado o Liquid Glass—, incluida la elección de cada pantalla. En Ajustes → General → Estilo de Dynamic Island, «Apariencia de Dynamic Island» ofrece «Esqueumórfico» o «Plano» (predeterminado); el modo esqueumórfico incluye un temporizador mecánico con tambor metálico graduado e indicador fijo, ajustable al arrastrar o desplazar con el scroll, manteniendo las formas limpias de los botones con sombreado vítreo sutil, acentos luminosos al pasar el cursor o activar y efecto de hundimiento al pulsar; los reflejos son discretos. El tambor no permite cambiar la duración mientras el temporizador está en marcha o en pausa. «Limpiar Pantalla» extiende el negro desde el clic hasta cubrir toda la pantalla (al instante con Reducir movimiento); «Mantener Pantalla Activa» esqueumórfico conserva el sol y el texto a la izquierda y un flujo luminoso dorado difuso a la derecha, con movimiento suave continuo solo mientras está activado y estático con Reducir movimiento. La isla expandida y las superficies de cristal compartidas (como la paleta de comandos y las acciones rápidas) siguen Ajustes → General → Apariencia tanto en modo Liquid Glass como en Vidrio Esmerilado: el modo Claro degrada hacia una parte inferior translúcida blanquecina y el modo Oscuro hacia un gris ahumado (con degradados opacos equivalentes cuando Reducir transparencia está activado). En Ajustes → General → Estilo de Dynamic Island, «Paisajes de estaciones, fiestas y ciudades» (desactivado por defecto) añade detalles compactos en las esquinas que siguen automáticamente la estación actual, festividades e idioma de la app (y efectos sutiles del clima actual en el campo de búsqueda y la cabecera de Ajustes al activar el clima); permanece estático con Reducir movimiento. «Duplicar notificaciones del sistema» (desactivado por defecto, en Ajustes → Funciones → Información y notificaciones) muestra los banners de macOS de otras apps en la isla dinámica mediante acceso de Accesibilidad basado en eventos, sin sondeo. Haz clic para abrir la app de origen o pulsa × para cerrarlo; las alertas propias de Zisla se excluyen.',
        detail: 'Posición propia · Iconos persistentes · Información adaptable · La nueva conexión sustituye el aviso anterior',
      },
      dailyBriefing: {
        title: 'Tu día en un informe diario',
        description: "Elige entre ocho plantillas, selecciona métricas de uso, escritura, sistema y actividad zisla, y revisa la vista previa. Exporta un PNG manualmente o a una hora diaria. El historial de Tiempo de Uso se incluye si está activado y disponible. Elige una carpeta de exportación independiente en Ajustes → Ubicación de guardado. También puedes incluir las cuotas reales de las cuentas y la hora de su consulta. La exportación automática se programa a la hora elegida y reutiliza las mediciones del sistema existentes.",
        detail: '8 plantillas · Contenido a elegir · Vista previa y exportación PNG programada',
      },
      userCare: {
        title: 'Recordatorios mientras trabajas',
        description: 'Ajusta el intervalo de descansos, agua, movimiento y reposo de la vista. Los mensajes varían según el tema y la hora del día. Las pausas naturales, el bloqueo y el reposo reinician el contador. Al terminar una sesión o editar notas puede aparecer una respuesta breve. Actívalo o desactívalo en Ajustes.',
        detail: 'Intervalo ajustable · Mensajes según la hora · Emojis y kaomojis aleatorios',
      },
      contextNotes: {
        title: 'Notas vinculadas a un lugar',
        description: 'Guarda una nota editable para una web, ventana o escritorio y recupérala al volver. Adjunta una captura de ventana, gestiona las notas en la bandeja y configura recordatorios recurrentes de una hora a tres días, o desactívalos.',
        detail: 'Notas de ubicación · Capturas de ventanas · Recordatorios recurrentes',
      },
      recording: {
        title: 'Graba y edita en el estudio',
        description: "Graba pantalla, ventana o región, edita pistas, subtítulos y efectos de retrato/voz y exporta. HDR en equipos compatibles e importación desde la bandeja. Puedes incluir la Isla dinámica al grabar la pantalla o una región. Esta opción está desactivada por defecto y no afecta a la grabación de una sola ventana. El teleprompter de la barra de grabación se mantiene en primer plano y se excluye del vídeo de forma predeterminada.",
        detail: 'Efectos de retrato y voz · Estelas de cursor en color · Reproducción y exportación multipista',
      },
      permissions: {
        title: 'Permisos del sistema en un lugar',
        description: "Consulta el estado en Ajustes → Permisos, inicia solicitudes compatibles o abre la página correspondiente del sistema. El estado de los permisos se actualiza al conceder acceso. Una ayuda para arrastrar la aplicación facilita los permisos que requieren añadirla. El anillo en Ajustes → Permisos muestra los permisos concedidos respecto al total.",
        detail: "Estado de permisos · Solicitudes y enlaces",
      },
      imageTools: {
        title: 'Herramientas de imagen',
        description: 'Nueve herramientas locales en Ajustes: comprimir; convertir PNG, JPEG, WebP, AVIF y JPEG XL; redimensionar y recortar; comparar el formato más pequeño; girar y reflejar; marcas de agua; mosaico y desenfoque; reconocer texto y tablas; quitar fondos. Exporta por lotes o en ZIP, con una carpeta propia en Ajustes → Ubicación de guardado. Coloca una marca de texto o imagen una sola vez o repetida en toda la página y ajusta color (solo texto), posición (colocación única), tamaño, opacidad, rotación y separación (repetición).',
        detail: '9 herramientas locales · Cinco formatos · Exportación por lotes y ZIP · Animaciones por operación',
      },
      audioTools: {
        title: 'Herramientas de audio',
        description: 'Veintisiete operaciones locales en Ajustes, como convertir, comprimir, recortar, dividir, unir y mezclar, extraer audio de vídeo, normalizar LUFS, fundidos, velocidad y tono, reducción de ruido y eliminación de silencios, EQ, dinámica, canales y etiquetas. Requiere FFmpeg y ffprobe; elige un archivo o una carpeta al exportar.',
        detail: '27 operaciones locales · Edición y mezcla · FFmpeg y ffprobe · Animaciones por operación',
      },
      pdf: {
        title: 'Herramientas PDF',
        description: "Disponible en Ajustes. 13 operaciones locales: unir, dividir, girar, recortar, convertir imágenes y Office, renderizar a imágenes, extraer texto, añadir marcas de agua y números de página, cifrar, quitar contraseñas y editar metadatos. Una sola página de marcas de agua reúne texto e imágenes, con colocación única o repetida en toda la página y ajustes de color (solo texto), posición (colocación única), tamaño, opacidad, rotación y separación (repetición). El texto del documento sigue siendo seleccionable. La exportación con marca de agua conserva la página de destino, la posición y el zoom de los enlaces internos del PDF.",
        detail: '13 herramientas en el dispositivo · Une en el orden que quieras · Nada sale de tu Mac · Animaciones por operación',
      },

      windowPreviews: {
        title: 'Mira la ventana y cambia con un clic',
        description:
          'Previsualiza ventanas desde el Dock o con Command-Tab y pulsa una tarjeta para activar su ventana. Se ordenan de la más antigua (izquierda) a la más reciente (derecha), y pasar el cursor sobre una tarjeta del Dock muestra una vista rápida temporal de la ventana antes de hacer clic. Las configuraciones nuevas activan esta función; gestiona la función y sus permisos en Ajustes. Se filtran las ventanas cerradas o duplicadas y las vistas previas del Dock se ocultan mientras hay un menú contextual abierto.',
        detail: 'Dock y Command-Tab · Cambiar de ventana con un clic · Configurable',
      },
      capture: {
        title: 'Capturas, capturas con desplazamiento y fijado',
        description: 'Con «Selección inteligente de regiones», «Rectángulo» y «Resaltador» siguen el texto y los enlaces entre líneas. Puedes ajustar el radio de las esquinas de «Rectángulo». ' +
          'Captura, fija o une capturas con desplazamiento usando atajos personalizables. Resalta, extrae zonas de imagen, redondea esquinas y conserva anotaciones al exportar. Reconoce y copia texto, tradúcelo y copia el resultado, o exporta tablas reconocidas como .xlsx. Guarda capturas en la bandeja. Los ajustes comprueban conflictos con voz y acciones rápidas. El diálogo se abre en la carpeta de capturas de Ajustes → Ubicación de guardado. Las capturas fijadas permanecen al volver a capturar. Las capturas largas admiten desplazamiento automático lento; los dispositivos compatibles pueden capturar HDR. La selección automática de ventanas incluye la ventana de ajustes de zisla. Las imágenes fijadas se ajustan a su marco al ampliar con la barra de herramientas o el trackpad, o al arrastrar una esquina. «Conservar capturas editables» está activado de forma predeterminada. Elige «Seguir editando» en la tarjeta de la captura en la bandeja. «Aplicar cambios» actualiza el mismo elemento y mantiene abierto el editor. Después de fijar una imagen, inicia otra captura y coloca el puntero sobre la imagen fijada para ajustar la selección a su ventana. La ocultación inteligente busca localmente el texto sensible que selecciones y lo cubre con desenfoque o mosaico. Puedes ajustar la intensidad; el desenfoque empieza en nivel medio. El mosaico sustituye el área cubierta por bloques sintéticos opacos sin muestrear los píxeles originales.',
        detail: 'Resaltar y extraer · Reconocer, traducir y copiar · Esquinas redondas y .xlsx',
      },
      voice: {
        title: 'Entrada de voz y limpieza',
        description:
'Activa con una tecla o mantén pulsado para hablar usando el reconocimiento del sistema, con vocabularios especializados y palabras personalizadas. Opcionalmente, usa Ollama, LM Studio o un modelo remoto para corregir la transcripción sin cambiar el sentido y dar formato a los elementos enumerados explícitamente. Ajustes → Monitor del Sistema y Limpieza puede borrar el audio guardado de más de 7, 15 o 30 días y conservar las transcripciones; la limpieza automática está desactivada por defecto. El complemento oficial opcional «LipSense» (dev.zisla.lip-reading, desactivado por defecto) descarga por separado modelos locales de lectura labial para inglés y mandarín y los descarga de la memoria cuando quedan inactivos. Configura el atajo y el modo de grabación en Ajustes → Entrada de voz. Activa LipSense una sola vez en Ajustes → Plugins. La página Entrada de voz muestra el estado de la combinación y el acceso al modelo. El reconocimiento de voz del sistema admite chino e inglés. LipSense ofrece modelos de lectura labial para ambos idiomas. El modelo chino ocupa unos 1,1 GB y solo se licencia para investigación no comercial. Para descargar el modelo de lectura labial y el vocabulario, zisla prueba primero con ModelScope si la región del Mac es China continental y con Hugging Face en las demás regiones. Si falla, prueba con la otra fuente. Descarga el modelo en Ajustes → Entrada de Voz. La descarga continúa al cerrar los ajustes. Sigue el progreso en una tarjeta independiente en Inicio de la Isla dinámica. En Ajustes → Entrada de voz, elige un idioma de reconocimiento o usa el del sistema. Descarga cada modelo de lectura labial por separado. Con el modelo correspondiente instalado y el acceso a la cámara concedido, LipSense combina audio y lectura labial en la entrada de voz global, Glider y Luma / Orbit. También añade en Entrada de voz el modo predeterminado y atajos opcionales para combinado, solo voz y solo lectura labial. Los pesos para mandarín son solo para investigación no comercial.',
        detail: 'Dos modos de grabación · Vocabularios y palabras clave · Limpieza opcional',
      },
      media: {
        title: 'Medios y sonidos ambientales del sistema',
        description:
          'Controla lo que se reproduce desde la parte superior de la isla o elige un sonido ambiental de macOS. Puede detenerse al bloquear la pantalla, iniciar el salvapantallas o dormir el monitor. Elige una onda o un brillo de portada; el progreso también aparece en los diseños compactos y flotantes. Consulta todos los artistas de la canción y sigue la letra al ritmo de la música. En estado contraído, el modo detallado vuelve automáticamente al modo compacto cuando no hay letra sincronizada o se reproduce un vídeo. Si faltan metadatos globales de MediaRemote o pertenecen a otra aplicación, zisla consulta la aplicación de audio activa por su identificador de paquete para mostrar el título del contenido antes de recurrir al nombre de la aplicación.',
        detail: 'Control de reproducción · Letras sincronizadas · Parada automática',
      },
      browserDownloads: {
        title: 'Progreso de descargas del navegador',
        description:
          'Detecta descargas de Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera y Arc, y muestra su origen y progreso en vivo arriba. El progreso muestra el nombre real del archivo de destino cuando el navegador lo facilita. Un archivo .crdownload en la carpeta temporal del sistema no basta para que aparezca una tarjeta de descarga. Los archivos .part de herramientas de línea de comandos no crean tarjetas de descarga del navegador. Cuando desaparece el archivo temporal, su tarjeta se oculta tras unos 0,5 segundos. Una transferencia confirmada más tarde sigue ofreciendo Abrir carpeta.',
        detail: '8 navegadores · Detección de origen · Aviso de finalización',
      },
      copyAssistant: {
        title: 'Acciones rápidas y siguientes pasos',
        description:
          "Al activarlo, previsualiza texto, enlaces, archivos o imágenes copiados en una barra independiente y propone abrir, mostrar en Finder, buscar, traducir, calcular o guardar, solo después de tu confirmación. Abre la carpeta del archivo mediante acciones rápidas tras una descarga del navegador o una transferencia AirDrop. Admite las carpetas de Chrome predeterminadas y elegidas, con un interruptor independiente del progreso de descarga. Las IP tienen acciones separadas para consultar y abrir el enlace. La conversión reconoce unidades monetarias menores y el catálogo incluye Emoji 18.0. El texto y las imágenes guardados usan la carpeta independiente de Acciones rápidas en Ajustes → Ubicación de guardado. Si una app no se abre, las acciones rápidas comprueban su integridad, firma y la política de seguridad de macOS. Tras superar las comprobaciones, pueden quitar los atributos de cuarentena y abrirla. Reordena las acciones de cada tipo reconocido en Ajustes → Acciones rápidas. Los importes admiten símbolos regionales y códigos de moneda con prefijo. La detección de comandos admite here-documents. Elige Búsqueda de Yuanbao u otro buscador en Ajustes → Acciones rápidas → Motor de búsqueda. También pueden buscar palabras copiadas en Notas rápidas y el historial del portapapeles (excluyendo coincidencias exactas) según la Prioridad de coincidencia (Primero Notas rápidas o Primero portapapeles) en Ajustes → Acciones rápidas, y copiar el contenido encontrado para que lo pegues. «Avisar cuando macOS no pueda abrir una app» está activado de forma predeterminada y requiere permiso de Accesibilidad. Una acción explícita ejecuta los comandos copiados en Terminal o iTerm, o en silencio en segundo plano.",
        detail: 'Reconocimiento local · Coincidencia en Notas y portapapeles · Command+N por defecto',
      },
      aiManagement: {
        title: 'Gestión de CLI de IA y Skills',
        description:
          "Detecta, instala, actualiza y elimina CLI de IA desde Ajustes, y revisa y gestiona Skills locales para cambiar menos entre terminales y herramientas. Configura actualizaciones automáticas para los CLI instalados compatibles con la comprobación de versiones y sincroniza Skills mediante enlaces simbólicos o copias.",
        detail: 'Detectar e instalar · Actualizar y eliminar · Skills locales',
      },
      pet: {
        title: 'Mascota de la isla',
        description: 'Las mascotas se muestran siempre en una cuadrícula de 6 columnas, con las importadas primero y desplazamiento vertical dentro de una zona de 300 puntos de alto. Importa mascotas desde la parte superior de esta zona y elimina las importadas desde sus tarjetas. Elige del catálogo ampliado de animales y personajes o importa una imagen, animación o vídeo compatible con un nombre propio. Previsualiza las mascotas y conserva una, o deja que zisla elija de tu lista a medianoche, según la hora local, o con el intervalo que indiques. Coloca la mascota a un lado de la isla y elimina las importadas en Ajustes. Las animaciones admiten hasta 30 segundos y los archivos hasta 100 MB. Al desplegar la isla en una pantalla, las mascotas de las demás pantallas permanecen en su sitio. Revisa la vista previa del primer fotograma antes de importar una mascota. Las tarjetas seleccionadas usan la misma superficie neutra Liquid Glass que los ajustes de apariencia. La barra de desplazamiento interna permanece visible y los bordes superior e inferior usan los mismos efectos de desvanecimiento y escala que la página de ajustes. En la rotación aleatoria, Intervalo de cambio aparece justo debajo de Modo de mascota, seguido del selector de lado. En la rotación aleatoria, Seleccionar Todo cambia a Deseleccionar Todo cuando se seleccionan todas las mascotas. Vaciar la selección oculta la mascota hasta que vuelvas a elegir una.',
        detail: 'Vista previa y rotación aleatoria · Importar imágenes y vídeos · Eliminar mascotas propias',
      },
      lockScreen: {
        title: 'Información de la pantalla bloqueada',
        description:
          "Muestra opcionalmente fecha, estado y reproducción en la pantalla bloqueada de macOS.",
        detail: "Activación voluntaria · No roba el foco",
      },
      agentChat: {
        title: "Luma · Chat de agente",
        description: "Complemento oficial desactivado por defecto. Actívalo en Ajustes → Complementos y ábrelo desde la página Luma en la Isla dinámica o desde la Paleta de comandos. Las herramientas se ejecutan automáticamente con una cronología desplegable de entradas y resultados; cuando una tarea necesite controlar el escritorio, `operate_mac` invoca Glider automáticamente si está activado y configurado, según los permisos del chat y ajustar por chat el esfuerzo de razonamiento (o desactivado), el tamaño de contexto y 3 modos de permiso (Preguntar siempre / Aprobar automáticamente / Acceso completo). Haz clic secundario para renombrar, agrupar por ruta de carpeta de Finder o archivar; restaura o elimina en «Chats archivados». Implementado íntegramente en Swift HTTP propio, con modelos locales, 4 protocolos remotos (Compatible con OpenAI, OpenAI Responses, Compatible con Anthropic, Compatible con Gemini) mediante un editor estilo Magpie (detección de protocolo, modelo de prueba, prueba por modelo, lista multimodelo, icono propio/obtenido, mostrar/ocultar clave API y ventanas de contexto detectadas) y puertas de enlace locales CC Switch (15721) y magpie (3425) sin copiar credenciales. Las automatizaciones (tareas programadas) están disponibles en la barra lateral de Luma: programación única, por intervalo (cada N minutos), diaria y semanal, con modelo, modo de permiso e interruptor por tarea, «Ejecutar ahora» e historial en hilo de chat dedicado (guardado en `Luma/sessions.sqlite`). Selecciona texto de un mensaje para comentarlo o responderlo, crea una bifurcación desde cualquier turno y pega o adjunta imágenes y archivos. El atajo de nuevo chat (⌃⇧N por defecto) expande la Isla dinámica y abre el nuevo chat en Luma. Elige el modelo debajo del campo de texto. Usa el + de la izquierda para adjuntar archivos, Captura de aplicación y Seleccionar captura (selector con ajuste al estilo de Glider), y el micrófono junto a Enviar para dictar (⌘D). Atajos predeterminados de Captura de aplicación: pulsar tres veces U para Luma y pulsar tres veces R para Orbit. Vuelve a grabarlos en los ajustes de Luma u Orbit (una sola tecla normal se activa con triple toque, una sola tecla modificadora con doble toque y una combinación de teclas al pulsar; los atajos de una sola tecla requieren Monitorización de entrada y las teclas pulsadas se siguen escribiendo en la app en primer plano). Las capturas requieren Grabación de pantalla y el texto de Accesibilidad (AX) requiere Accesibilidad. El campo crece de 1 a 5 líneas y después permite desplazarse por el texto. Incluye una trayectoria en vivo de razonamiento y ejecución al estilo nanobot (pensamiento en streaming, línea de tiempo vertical, duración por paso y tarjetas desplegables de pensamiento y entrada/salida de herramientas guardadas en SQLite).",
        detail: "Los chats y el archivo se guardan en este Mac.",
      },
      orbit: {
        title: "Orbit · Asistentes de escritorio (nombre provisional)",
        description: "Extensión oficial desactivada por defecto. Actívala en Ajustes → Extensiones y abre Orbit en la Dynamic Island para crear bots con plantillas oficiales (official.json sin conexión) o de terceros (third-party.json). Cada bot mantiene una conversación duradera, «Memoria a largo plazo» editable (también actualizable con `update_memory`) y un avatar integrado o de imagen/GIF personalizado (animado al trabajar, con grupos en la barra lateral (sin archivo; con página propia de ajustes de Orbit para el atajo de Captura de aplicación, creación/gestión/delegación de bots, habilidades compartidas, duplicar/ocultar, @ y ⌘K), respeta Reducir movimiento), además de voz, notas de reunión, adjuntos, Captura de aplicación / Seleccionar captura (selector con ajuste al estilo de Glider; predeterminado: pulsar tres veces U para Luma y R para Orbit; configurable en los ajustes de Luma u Orbit donde una sola tecla normal se activa con triple toque y una sola tecla modificadora con doble toque con Monitorización de entrada mientras las teclas se siguen escribiendo en la app en primer plano, y una combinación se activa al pulsar; se aplican los permisos de Grabación de pantalla y Accesibilidad) y tareas programadas. Se guarda localmente en SQLite en Orbit/bots.sqlite, separado de Luma. Cada bot ofrece nivel de razonamiento, ventana de contexto y 3 modos de permisos, e invoca `operate_mac` automáticamente mediante Glider si está activo y configurado, o Computer Use integrado si Glider está desactivado. La memoria ahora usa un sistema de 3 capas (Memoria del Bot, Memoria compartida y Registro diario) con `manage_memory`, memoria automática, deduplicación, retención de 30 días, citas con olvido en un clic y Modo privado.",
        detail: "Gestiona bots, memoria a largo plazo, avatares GIF, voz y tareas programadas en la Dynamic Island.",
      },
      localPlugins: {
        title: "Catálogo de complementos",
        description: "En Ajustes → Complementos, busca enlaces oficiales y de terceros por nombre, ID o URL. Importa una carpeta o un ZIP. Selecciona Probar para ver el mensaje del manifiesto o Eliminar para quitar el registro local. Activa en la misma página el complemento oficial Glider (nombre provisional, desactivado por defecto) para guiar u operar tu Mac con voz o texto mediante un modelo compatible con imágenes. El modelo solo recibe imágenes de la ventana de destino. Las acciones sensibles esperan confirmación. Los atajos predeterminados son ⌃⇧A para voz, ⌃⇧B para texto y ⌃⇧C para seleccionar un objetivo. El campo de texto aparece centrado debajo de la Isla dinámica. El campo de texto predice tu siguiente acción a partir del contexto local y el historial; pulsa Tab para rellenarlo. En un Mac con chip de Apple y macOS 27 o posterior, descarga Qwen3-VL 2B en Ajustes → Glider. La página Inicio de la Isla dinámica muestra una tarjeta de progreso por descarga. Glider abre la app que indiques y comprueba la imagen y los controles de accesibilidad de la ventana de destino antes de cada paso. Consulta el estado de Glider en Info de IA → Ejecutar la tarea. Esc cierra Glider y detiene la tarea solo cuando el panel de Glider tiene el foco del teclado. Los complementos activos con ajustes aparecen en el grupo Complementos debajo de Otros. En «Aprobación de acciones», elige «Aprobación inteligente» (opción predeterminada) o «Actuar directamente». «Mostrar cursor de acción» (`showCursor`) está activado de forma predeterminada e indica el objetivo. El indicador se excluye de las capturas y desaparece al detener la tarea, pulsar Esc o iniciar la entrada segura. Esc solo detiene la tarea cuando el panel de Glider tiene el foco del teclado. Glider puede trabajar en segundo plano en las apps compatibles. Envía la entrada únicamente al destino verificado sin mover el puntero del ratón. Si no puede verificar el destino, se detiene. En los ajustes de Glider, pulsa «Importar skill» y elige un archivo (`.md`/`.markdown`/`.txt`) o una carpeta. Puedes activar, desactivar o eliminar cada skill por separado. En la cabecera YAML opcional, indica en `apps` los nombres de las apps o sus identificadores de paquete. Si lo dejas en blanco, la skill se aplica a todas. Las skills solo aportan sugerencias. Se mantienen las reglas de seguridad, privacidad y confirmación. Las órdenes de voz esperan una breve pausa para completar la transcripción antes de enviarse y siguen escuchando la siguiente orden al terminar hasta que detengas o cierres Glider. Selecciona un objetivo y escribe «click here 10 times» o «keep clicking here». Durante los clics, puedes dar otra instrucción o usar «pause», «resume» o «stop». Si empiezas por voz, Glider sigue escuchando mientras hace clic. Haz clic en el micrófono para dejar de escuchar. Los complementos de terceros enlazados a repositorios de GitHub, Gitee, GitLab, Codeberg, Bitbucket o GitCode muestran un botón de Star junto a sus acciones para abrir el enlace del complemento. En los ajustes de Glider, añade paquetes .app en «Aplicaciones bloqueadas» para impedir que Glider los capture, abra o controle (coincidencia por Bundle ID sin distinguir mayúsculas).",
        detail: "Código fuente · Licencias · Importación local",
      },
      recommendedTools: {
        title: 'Apps recomendadas',
        description:
          'Descubre OpenScreen para grabar y editar vídeo, DockDoor para previsualizar ventanas y cambiar de app, Zshell como espacio de terminal nativo para macOS, CC Switch para configuración y proxies de herramientas de código IA, y Magpie para agregación de cuentas IA y enrutado local. Son apps de terceros que se instalan por separado.',
        detail: 'Descubre herramientas de escritorio · Apps de terceros · Instalación aparte',
      },
      commandPalette: {
        title: 'Paleta de comandos',
        description:
          "Busca con el teclado módulos de la isla, interruptores, ajustes y herramientas para abrir el destino o cambiar el estado al instante. Admite búsqueda en cualquier idioma compatible, así como en pinyin chino e iniciales. Activa Atajos de Apple en Otros para ejecutar los atajos de este Mac, o envía solicitudes mediante un perfil de inicio de sesión importado de la CLI de IA y consulta las respuestas en la paleta. La paleta de comandos está activada de forma predeterminada. Su interruptor está en Ajustes → Funciones → Ventana. Configura su atajo y Atajos de Apple en Ajustes → Información → Otros, la última página del grupo Información. Se conservan las opciones y los atajos guardados. Se abre con ⇧⌘S por defecto o con el atajo global que prefieras. La paleta sigue el ajuste de vidrio esmerilado o Liquid Glass de la isla, con la parte superior negra y la inferior translúcida.",
        detail: 'Búsqueda multilingüe y pinyin · Atajos de Apple y CLI de IA · ⇧⌘S por defecto',
      },
    },
  },
  ai: {
    eyebrow: "FLUJO DE IA",
    title: "Sigue las tareas de IA, <span>el uso y las cuotas.</span>",
    lede:
      "Consulta tareas por aplicación, uso de modelos por fecha y cuotas restantes de tus cuentas.",
    summaryMono: "TAREAS / USO / CUOTAS",
    summaryLede: "Tareas de IA, uso y cuotas en un solo lugar.",
    toolsHeading: 'Herramientas de IA compatibles',
    toolsLede: "Detecta tareas de las CLI, aplicaciones de escritorio e IDE compatibles.",
    toolsAriaLabel: 'Herramientas de IA compatibles',
    boundariesHeading: "Privacidad",
    privacyPoints: [
      "El estado de las tareas y el uso quedan en tu Mac",
      "No se leen los prompts ni las respuestas",
      "No se suben conversaciones",
    ],
    bridgeHeading: 'Conecta tus propias tareas',
    bridgeLede: "Usa zislactl para mostrar tus scripts y tareas de compilación en la barra de estado.",
    zislactlTaskTitle: 'Compilación y publicación',
    copyZislactlAriaLabel: 'Copiar el comando zislactl',
  },
  flow: {
    eyebrow: 'RITMO DE INTERACCIÓN',
    title: 'Sube, <span>mira y déjalo ir.</span>',
    lede: 'Nunca roba el foco y se repliega cuando terminas de mirar.',
    ariaLabel: 'Ritmo de interacción superior',
    summaryMono: 'BARRA DE ESTADO / 3 PASOS',
    summaryLede: 'Se expande cuando la necesitas y se repliega al terminar.',
    summaryNote: 'Se activa por la posición del puntero, no ocupa espacio cuando está vacía y nunca roba el foco.',
    steps: {
      trigger: {
        phase: 'Activar',
        title: 'Mueve el puntero al centro superior',
        desc: "Funciona en pantallas con notch y pantallas externas.",
      },
      review: {
        phase: 'Revisar',
        title: 'Echa un vistazo al estado actual',
        desc: 'Medios, archivos, IA, agenda y herramientas del sistema están en el mismo lugar.',
      },
      dismiss: {
        phase: 'Cerrar',
        title: 'Vuelve a lo que estabas haciendo',
        desc: 'Aleja el puntero y se repliega; expandir nunca activa la app ni toma el foco.',
      },
    },
  },
  help: {
    "title": "Empieza con zisla",
    "lede": "Elige una tarea y sigue su acceso, pasos, permisos y destino. Estas funciones reflejan el código fuente actual e incluyen implementaciones aún no publicadas. Consulta las notas de tu versión instalada para comprobar su disponibilidad.",
    "labels": {
      "entry": "Acceso",
      "shortcuts": "Atajos",
      "permissions": "Permisos",
      "output": "Resultado y almacenamiento"
    },
    "guides": {
      "command-palette": {
        "title": "Paleta de comandos",
        "summary": "Busca con el teclado módulos de la isla, interruptores, ajustes y herramientas.",
        "entry": "La paleta de comandos está activada de forma predeterminada. Su interruptor está en Ajustes → Funciones → Ventana. Configura su atajo y Atajos de Apple en Ajustes → Información → Otros, la última página del grupo Información. Se conservan las opciones y los atajos guardados.",
        "steps": [
          "Abre la paleta y escribe todo o parte del nombre. Selecciona el resultado para abrir su destino o cambiar el interruptor. Puedes buscar en cualquier idioma compatible o usar pinyin chino, como baochiliangping, bao chi liang ping o las iniciales bclp. Haz clic en × para borrar la búsqueda y volver a la lista completa. El botón × sigue visible cuando la búsqueda está vacía. Al borrarla, el campo de búsqueda conserva el foco.",
          "La paleta sigue el ajuste de vidrio esmerilado o Liquid Glass de la isla, con la parte superior negra y la inferior translúcida. Para incluir la paleta abierta en una captura, pulsa el atajo de captura de Zisla y arrastra para abarcarla.",
          "En Ajustes → Información → Otros, activa Atajos de Apple para ver los atajos que ya están en este Mac. Selecciona un atajo para ejecutarlo.",
          "Elige un perfil de inicio de sesión de la CLI de IA que hayas importado, escribe una solicitud y selecciona Ejecutar. La CLI debe estar disponible y el seguimiento de progreso y uso de IA debe estar activado."
        ],
        "shortcuts": "Usa ⇧⌘S de forma predeterminada o registra otro atajo global, como ⌘K. Vuelve a pulsar este atajo o pulsa Esc para cerrar la paleta de comandos. Usa ↑ y ↓ para desplazarte y Retorno para seleccionar.",
        "permissions": "Atajos de Apple y la CLI de IA configurada aplican sus propios permisos y requisitos de inicio de sesión.",
        "output": "macOS ejecuta el atajo seleccionado. Las respuestas de la CLI se muestran en la paleta."
      },
      "clipboard": {
        "title": "Reutiliza lo que copiaste",
        "summary": "Busca un elemento o elige una acción después de copiar.",
        "entry": "Isla → Portapapeles; Ajustes → Acciones rápidas.",
        "steps": [
          "Activa el historial o las acciones rápidas y copia un texto o enlace de ejemplo.",
          "Abre el portapapeles, filtra o busca y haz doble clic en el contenido de un elemento para copiarlo. Al cargar más entradas, la barra de desplazamiento se superpone a la lista sin reservar una columna vacía. Al cambiar de página, la lista vuelve al principio. Al eliminar una entrada, esta se desvanece; con «Reducir movimiento», desaparece de inmediato.",
          "Copia una imagen de ejemplo con texto legible, espera el reconocimiento local en segundo plano y busca una palabra de la imagen para encontrar el original.",
          "Haz clic derecho en la imagen para reconocer o copiar su texto; puedes cancelar mientras se reconoce. El reconocimiento en segundo plano no copia el texto automáticamente.",
          "Pega en la aplicación de destino; con una copia nueva, elige la siguiente acción en la ventana rápida.",
          "Elige el motor en Ajustes → Acciones rápidas → Motor de búsqueda. Si la región de macOS es China continental, el motor predeterminado es Búsqueda de Yuanbao. En las demás regiones se usa Google. Las actualizaciones conservan el motor guardado.",
          "En Ajustes → Acciones rápidas, activa «Coincidencia en Notas rápidas y portapapeles» y define la Prioridad de coincidencia (Primero Notas rápidas o Primero portapapeles). Al copiar una palabra clave aparece la primera coincidencia (excluyendo texto idéntico); confirmar la copia al portapapeles para pegarla manualmente.",
          "Tras copiar un comando de shell, elige “Ejecutar en primer plano” para ejecutarlo en Terminal o iTerm, o “Ejecutar en segundo plano” para una ejecución silenciosa. Copiarlo no lo ejecuta. La ejecución en primer plano puede solicitar permiso de Automatización."
        ],
        "shortcuts": "Command+1…9 y Command+0 siguen el orden de acciones. Las configuraciones nuevas añaden Command+N para la primera; Command+Delete cierra. Se conservan los atajos guardados y borrados.",
        "permissions": "Historial y reconocimiento son locales. Los disparadores de modificador/ratón necesitan Monitorización de entrada; el gesto opcional de copia necesita Accesibilidad. Traducir usa el servicio elegido.",
        "output": "Historial en datos locales. Guardar texto/imagen usa Ajustes → Ubicación de guardado → Acciones rápidas; nuevo valor: ~/Downloads/quick."
      },
      "clipboard-paste-queue": {
        "title": "Pegado secuencial",
        "summary": "Recopila texto, imágenes y archivos, incluidos los duplicados, y pégalos uno a uno en el orden de copia. El pegado secuencial está desactivado de forma predeterminada. Al terminar la recopilación y después de cada pegado, la Isla dinámica muestra una vista previa del siguiente elemento y cuántos quedan.",
        "entry": "Activa Pegado secuencial en Ajustes → Funciones → Medios y archivos. Personaliza los atajos en Ajustes → Información → Otros.",
        "steps": [
          "Pulsa una vez el atajo «Iniciar o detener la recopilación» o elige «Empezar a recopilar» desde el icono de zisla en la barra de menús.",
          "Copia los elementos en orden y vuelve a pulsar el mismo atajo o finaliza la recopilación desde la barra de menús. La Isla dinámica avisa al iniciar o detener la recopilación y cada vez que se añade un elemento a la cola.",
          "Enfoca un destino que admita pegar y elige «Pegar siguiente elemento» en la barra de menús o pulsa su atajo una vez por elemento. Usa la barra de menús o tu atajo de «Vaciar cola» para borrar los elementos restantes."
        ],
        "shortcuts": "Los atajos predeterminados son ⌃⇧⌘D para «Iniciar o detener la recopilación», ⌃⇧⌘P para «Pegar siguiente elemento» y ⌃⇧⌘R para «Vaciar cola». Cada atajo requiere Control, Mayúsculas, Comando y una letra disponible, y puede borrarse en cualquier momento. Los atajos no válidos, en conflicto o no disponibles se borran automáticamente y se notifican en la Isla dinámica. Comando+V sigue siendo el atajo de pegado del sistema.",
        "permissions": "Pegar requiere permiso de Accesibilidad de macOS. Command+V pega en el campo actual, incluidos los campos de contraseña y los editores personalizados. La recopilación omite las apps de origen excluidas en Acciones rápidas y las copias marcadas como privadas o temporales.",
        "output": "Las Acciones rápidas para el contenido copiado se pausan durante la recopilación y se reanudan con la primera copia posterior. La cola se guarda en memoria y se vacía al desactivar la función. Si el destino o el portapapeles cambian antes del envío, o si el envío falla, el elemento sigue en la cola. Se conserva cualquier copia posterior. No se recuperan las copias sobrescritas entre dos comprobaciones del portapapeles."
      },
      "capture": {
        "title": "Captura y edita la pantalla",
        "summary": "Edita una captura o grabación y exporta el resultado.",
        "entry": "Barra de menús → Captura/Grabación; Ajustes → Grabación → Estudio.",
        "steps": [
          "Captura una región o ventana; edita, copia, guarda o deposita en la bandeja. Las flechas usan «Cónico» de forma predeterminada. El selector de estilo muestra «Cónico» a la izquierda y «Línea» a la derecha. Los resultados del reconocimiento de texto dejan espacio debajo del icono y a ambos lados, y ajustan las líneas largas. El diálogo tiene una altura máxima; los resultados largos se desplazan verticalmente dentro de él. La copia conserva el texto completo. El icono del resultado tiene esquinas redondeadas. Los bordes de desplazamiento de los resultados de reconocimiento y de los ajustes se desenfocan gradualmente; al llegar al principio o al final, la primera o la última línea se ve con claridad. Las listas de correo y de notas y los editores de notas de la Isla Dinámica usan los mismos bordes de desplazamiento suaves. El texto desenfocado también se desvanece suavemente hacia el fondo, sin una línea divisoria visible ni cortes bruscos. La transición es más amplia en los editores de notas y también cubre la parte superior de cada página de la Isla Dinámica y ambos paneles de ajustes. Las ventanas de resultados del reconocimiento de texto se abren centradas en el área útil de la pantalla actual. El ajuste de capturas a ventanas también incluye la ventana de ajustes de zisla.",
          "«Conservar capturas editables» está activado de forma predeterminada. Elige «Seguir editando» en la tarjeta de la captura en la bandeja. «Aplicar cambios» actualiza el mismo elemento y mantiene abierto el editor. Al activar la opción, la imagen original y las anotaciones se guardan en este Mac. Al eliminar la captura guardada también se eliminan esos datos. La copia y la exportación usan el PNG final. Si desactivas la opción, las nuevas capturas se guardan solo en PNG y se conservan los originales anteriores. Usa «Cuentagotas» para elegir un color y copiar su código HEX. Al copiar la imagen o un color, la Isla dinámica muestra «Copiado en el portapapeles».",
          "Elige pantalla, ventana o región y activa solo las fuentes de audio/cámara necesarias. Activa «Grabar la Isla dinámica de Zisla» en los ajustes de grabación o en la barra de captura para incluir la isla al grabar pantalla o región.",
          "Abre el teleprompter en la barra de grabación y escribe o pega el guion. Arrastra el asa superior para moverlo y los bordes para ajustar el tamaño. Al pasar el puntero, puedes ajustar la velocidad, el tamaño de letra, el interlineado y la opacidad del texto y del fondo, centrar el texto o reflejarlo horizontalmente. Se excluye de forma predeterminada. Marca «Grabar el teleprompter» antes de empezar para incluirlo en esta grabación de pantalla o región.",
          "Detén la grabación, edita y previsualiza en el estudio, y exporta el formato elegido.",
          "Después de fijar una imagen, inicia otra captura y coloca el puntero sobre la imagen fijada para ajustar la selección a su ventana.",
          "En el editor de capturas o imágenes, elige «Rectángulo» o «Resaltador». Pulsa Control+C para activar o desactivar «Selección inteligente de regiones». Pasa el puntero para previsualizar texto, enlaces o áreas rectangulares que el Mac detecta de forma local. Haz clic en un resultado. Arrastra de una línea a otra para seguir los saltos de línea. Si no seleccionas texto, puedes dibujar un rectángulo a mano. «Radio de las esquinas» aparece en la misma fila que el color y el grosor en las opciones de «Rectángulo». Por defecto, las esquinas son rectas. La forma se conserva al exportar a PNG y al guardar para volver a editar. Después de seleccionar texto con la selección inteligente, arrastra los dos tiradores de los extremos para ajustar el rango; se ajustan automáticamente a los límites del texto. Los rectángulos y las elipses tienen por defecto el borde rojo y el relleno transparente. Elige el borde o el relleno y usa un color predefinido, la paleta o el cuentagotas. También puedes ajustar el radio arrastrando el control directamente sobre el rectángulo seleccionado. Puedes girar las elipses con el control de rotación. Al seleccionar una flecha, el control muestra su grosor actual y aplica los cambios al instante.",
          "Abre «Desenfoque» en la barra de herramientas del editor de capturas y elige «Ocultación inteligente». El análisis comienza de inmediato. Si no hay coincidencias, «Ocultación inteligente» sigue seleccionada y la captura no cambia. Filtra los resultados en Categorías a la derecha. Puedes mover o eliminar cada área por separado. Selecciona correo, teléfono, dirección IP, dirección web, tarjeta de pago o clave de acceso. Elige Desenfoque o Mosaico y ajusta la intensidad. El análisis rápido de texto se ejecuta en este Mac y solo cuando lo inicias. El reconocimiento puede omitir contenido; revisa cada marca antes de compartir. Copiar y exportar utilizan la imagen procesada. Si mantienes editables las capturas guardadas, la imagen original y las anotaciones permanecen en este Mac. El mosaico sustituye el área cubierta por bloques sintéticos opacos sin muestrear los píxeles originales."
        ],
        "shortcuts": "Control+1 captura; Control+2 captura larga. Control+Shift+1/2/3 graban pantalla/ventana/región; Control+Shift+6 abre el estudio. Se cambian en Ajustes. Al seleccionar una captura, sitúa el puntero sobre un color y pulsa C para copiar su valor HEX; el indicador de color muestra el atajo. Al copiar, «Copiado» sustituye brevemente el aviso y después este vuelve a aparecer. En la línea de tiempo del estudio, Delete/Forward Delete/Command+Delete elimina los clips seleccionados; Command+A selecciona todo, Command+C copia, Command+X corta, Command+V pega, Command+Z deshace y Command+Shift+Z rehace. Command+S guarda el proyecto. Cuando un campo de texto tiene el foco, los atajos de edición actúan sobre el texto. Haz clic con Command para alternar la selección de un clip.",
        "permissions": "Grabación de pantalla requerida. Micrófono y cámara necesitan sus permisos; también la vista previa de cámara.",
        "output": "Nuevos destinos: ~/Downloads/picture para capturas y ~/Downloads/video para grabaciones/proyectos. Configúralos por separado. Algunos formatos requieren FFmpeg. La exportación MP4 se completa aunque el audio termine antes que el vídeo, conservando toda la duración editada y los intervalos de silencio."
      },
      "shelf": {
        "title": "Pasa archivos por la bandeja",
        "summary": "Prepara archivos para otra app sin copiar los originales.",
        "entry": "Isla → Bandeja; arrastra al activador superior.",
        "steps": [
          "Arrastra un archivo de ejemplo arriba o agita al arrastrar si el gesto está activo.",
          "Abre la bandeja y elige una categoría o los elementos necesarios.",
          "Arrastra al destino, muestra en Finder o comparte; una captura guardada se puede exportar como PNG.",
          "Selecciona archivos o carpetas y elige comprimir a ZIP en el menú contextual; el archivo vuelve a la bandeja.",
          "Selecciona imágenes de la bandeja y elige cambiar su tamaño o convertir su formato; ejecuta las herramientas de imagen y los resultados correctos vuelven a la bandeja.",
          "Selecciona imágenes, vídeo o audio e impórtalos a la biblioteca del estudio de grabación; se conservan el proyecto y la línea de tiempo actuales.",
          "Transferencia por red local está activada de forma predeterminada. Puedes desactivarla en Ajustes → Información → Otros → Estante. En la bandeja, haz clic con el botón derecho en un archivo, carpeta o captura guardada, o abre Acciones tras seleccionar varios elementos. Elige Transferencia por red local, introduce la validez del enlace, entre 1 y 60 minutos (10 por defecto) y pulsa Iniciar la transferencia. La ventana para compartir se abre centrada en la pantalla donde está el puntero y permanece centrada cuando cambia el tamaño de su contenido.",
          "Pulsa Copiar enlace para compartir la URL. Usa un iPhone, un dispositivo Android o un PC con Windows en la misma red local de confianza. Escanea el código QR o abre el enlace copiado en el navegador y pulsa Descargar. Las carpetas y las selecciones múltiples se descargan en ZIP.",
          "Puedes volver a usar el enlace hasta que caduque. Si un dispositivo se desconecta de la red local, el enlace queda inaccesible. Si ambos dispositivos se reconectan antes de la caducidad y el Mac conserva su dirección, el enlace puede volver a funcionar. Haz clic en el botón de cierre de la barra de título, pulsa Esc o desactiva la función para revocar el enlace. Los archivos se transfieren mediante HTTP sin cifrar.",
          "Pulsa «Vaciar el estante» en su barra de herramientas y confirma para eliminar todos los elementos. Los archivos originales se conservan en Finder.",
          "Los Preajustes de arrastre están activados de forma predeterminada. Configúralos en Ajustes → Información → Otros → Estante. Asigna un nombre y elige copiar a una carpeta, mover a una carpeta, mover a la papelera, ZIP, conversión de imágenes, cambio de tamaño de imágenes, conversión de audio o Transferencia por red local. Elige una carpeta de destino para las operaciones que generan archivos. Suelta archivos en el preajuste del estante o de la ventana que aparece al agitar, o selecciona archivos del estante y haz clic en el preajuste. Mover y Papelera solo admiten archivos originales. Se pide confirmación antes de mover a la papelera y se eliminan las referencias del estante tras mover los archivos correctamente. Las imágenes se reducen proporcionalmente según el lado más largo elegido, las imágenes pequeñas mantienen su tamaño y se guardan en PNG. El audio se convierte al formato elegido, M4A de forma predeterminada. Transferencia por red local abre su ventana de uso compartido. Pulsa Iniciar la transferencia para crear el enlace. Los archivos existentes se conservan y los nombres nuevos reciben un número. La conversión y el cambio de tamaño de imágenes requieren libvips de Componentes de dependencias. La conversión de audio requiere FFmpeg y ffprobe."
        ],
        "shortcuts": "Arrastra con el puntero. El gesto de agitar se configura por separado; no requiere atajo fijo.",
        "permissions": "El selector y los marcadores seguros dan acceso a archivos elegidos. Las capturas requieren Grabación de pantalla.",
        "output": "Las referencias del estante y las capturas guardadas se conservan localmente. Los resultados de los preajustes usan el destino elegido. Mover cambia la ubicación del archivo original y Papelera mueve los originales a la papelera. Los ZIP del menú contextual y los resultados correctos de las herramientas de imagen vuelven al estante. Los medios importados se añaden a la biblioteca del proyecto de grabación."
      },
      "weather": {
        "title": "Ver el tiempo más completo disponible",
        "summary": "Consulta el tiempo de tu ubicación o lugares guardados y completa los datos que faltan.",
        "entry": "Isla → Agenda; Ajustes → Tiempo.",
        "steps": [
          "Activa Tiempo en Ajustes → Funciones; busca y guarda otros lugares en los ajustes del tiempo.",
          "Abre Agenda o actualiza el tiempo. Si faltan datos, otras fuentes completan el resultado más completo.",
          "Si las fuentes adicionales no están disponibles, conserva los datos obtenidos y oculta las medidas que faltan.",
          "Consulta los enlaces bajo la lista del tiempo para ver las fuentes utilizadas; las alertas oficiales se obtienen por separado."
        ],
        "shortcuts": "Usa el botón de actualización en Agenda; no hay un atajo global fijo.",
        "permissions": "La ubicación actual necesita permiso de ubicación; los lugares añadidos manualmente no. El tiempo y las alertas usan la red.",
        "output": "El tiempo se mantiene en memoria y los lugares guardados permanecen localmente. Se muestran los datos parciales cuando no se pueden completar; las previsiones de más de una hora se ocultan."
      },
      "meeting": {
        "title": "Únete a una reunión y guarda notas",
        "summary": "Vincula una reunión del calendario con una nota de contexto.",
        "entry": "Isla → Agenda; activa calendario y notas de contexto en Ajustes.",
        "steps": [
          "Crea o abre un evento con enlace de reunión compatible e inicio/final válidos.",
          "Pulsa Unirse; la cuenta atrás aparece 10 minutos antes.",
          "Crea, guarda o vincula una nota desde el evento y vuelve a abrirla desde la agenda o bandeja."
        ],
        "shortcuts": "Unirse y notas son botones. En otros lugares, mantén la tecla configurada y agita; por defecto, Command.",
        "permissions": "Se requiere acceso al calendario. Las notas de ventana pueden necesitar Accesibilidad; las capturas adjuntas necesitan Grabación de pantalla.",
        "output": "Las notas de reunión se guardan en la bandeja local. Notas rápidas es otra función que usa Notas de Apple."
      },
      "ai": {
        "title": "Conecta IA y revisa las cuotas",
        "summary": "Sigue tareas, uso registrado y cuotas de cuenta.",
        "entry": "Ajustes → IA; isla → Monitor IA.",
        "steps": [
          "Ajustes → AI → Supervisión de actividad y uso solo muestra agentes detectados y lee sus rutas locales existentes. Cada interruptor controla la actividad y el uso de tokens del proveedor; las cuotas de las cuentas se configuran por separado. Desactivar la supervisión de IA detiene su trabajo en segundo plano.",
          "Los interruptores de cuota se pueden cambiar aunque falten credenciales. El estado del proveedor indica si se necesita iniciar sesión o usar una cuenta conectada para la facturación. Instala la aplicación o CLI antes de activar la supervisión. Guarda las Cookies del sitio antes de activar la cuota correspondiente. La supervisión y visualización de Gemini y Claude/GPT en Antigravity siguen separadas. Para Gemini App, guarda la Cookie de gemini.google.com/usage de cualquier cuenta de Google que quieras supervisar; Gemini CLI es independiente. Delta y Zed comparten el presupuesto de los modelos alojados. En «Zed / Delta», guarda la Cookie de dashboard.zed.dev de la cuenta que usas en Delta. La nueva Cookie sustituye a la anterior y determina qué cuenta se supervisa en Zed y Delta. Con la supervisión de cuotas desactivada, Ajustes muestra el estado de inicio de sesión detectado. GPT y Codex usan el proxy de Ajustes → Red si está activado. Cursor aparece como Grok Build y conserva sus ajustes. Instala o actualiza Antigravity CLI (agy) por separado de Gemini CLI. Consulta la cuota de agy en Antigravity. Copilot CLI y Qoder pueden usar las sesiones locales. Haz clic en el icono de la llave para autorizar el acceso a la cuenta o región seleccionada. Antigravity.app tiene prioridad sobre Gemini.app cuando ambas están abiertas, y solo recurre a Gemini.app o la CLI agy si Antigravity.app no está disponible. Las cuotas mensuales de terceros de Google AI Ultra conectadas se muestran por separado como OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini y fx · Gemini (icono de llave para autorizar el llavero de fx); Amp · Gemini no tiene un punto de consulta local verificado. Las conversaciones activas de Antigravity (conversation_summaries.db, agrupando subagentes activos en su chat raíz) y las sesiones de OpenCode v2 (session_v2) se supervisan directamente desde bases SQLite locales de solo lectura.",
          "Consulta muestreo, reinicio y avisos de cuota; revisa el historial o exporta .xlsx. En la misma fila de Qoder puedes marcar «Internacional» y «China» por separado. El título, el campo de entrada y los botones de cada credencial web se mantienen en una sola línea. Al desplazarte, las filas desplegadas se reducen ligeramente en el borde superior y se amplían en el inferior. «Reducir movimiento» desactiva este efecto.",
          "La supervisión de IA muestra los bots de Rakazo Desktop en ejecución. Zisla importa el historial de tokens de la instalación nativa en Pi incluso con la aplicación de escritorio cerrada. Grok Build importa turnos completados desde ~/.grok/sessions. Se conservan las fechas y los modelos originales sin duplicar el uso al volver a analizarlo.",
          "Las tarjetas de estado enviadas con zislactl aparecen directamente en Inicio de la isla, con una acción rápida opcional. Usa card-update para actualizar la tarjeta con el mismo ID, card-list para listar las tarjetas activas y card-remove para retirar una tarjeta. Cada tarjeta se muestra hasta que vence o se retira.",
          "En Ajustes → AI → CLI y Skills, activa según necesites las actualizaciones automáticas de los CLI instalados compatibles con la comprobación de versiones. En Skills, selecciona destinos y “Enlace simbólico” o “Copia de archivos”; usa “Sincronizar Skills Ahora” para actualizar las copias. Las actualizaciones automáticas y los destinos están desactivados en configuraciones nuevas. Los interruptores de los destinos de sincronización y los Skills encontrados están al final de cada fila.",
          "Los destinos de sincronización de Skills cubren el directorio de usuario predeterminado de cada Agent administrado y permanecen desactivados por defecto. GLM Coding comparte Claude Code (~/.claude/skills). Grok usa ~/.grok/skills; OpenCode usa ~/.config/opencode/skills; Pi usa ~/.pi/agent/skills.",
          "Las “Alertas de cuota baja” son temporales y se cierran automáticamente. Para mantener visible la cuota, activa “Información permanente de cuota” en Ajustes → AI. Esta opción está disponible para islas en una posición personalizada y para Modo muesca o Posición de la cámara con “Islas flotantes en modo contraído” activado. La cuota permanente sigue activada cuando terminan las tareas de IA.",
          "La opción «Aprobación y respuesta rápida de IA en la isla» (Ajustes → IA) está desactivada por defecto. Al activarla, las tareas de IA en espera (`blocked`) muestran controles de Permitir, Rechazar y respuesta rápida que encolan respuestas estructuradas en local para hooks de `zislactl`, sin leer prompts ni respuestas. Usa response-poll con --consume para leer las decisiones, response-wait --id <id> --timeout <1-3600> en un hook y response-clear para limpiar entradas antiguas."
        ],
        "shortcuts": "Usa el monitor o Ajustes, sin atajo global fijo. zislactl acepta los argumentos documentados.",
        "permissions": "La detección local lee estados estructurados. Las cuotas consultan al proveedor; la edición IA opcional usa el modelo o CLI elegido.",
        "output": "Tareas/uso: ~/Library/Application Support/zisla/ai-state.sqlite. Las cuotas son muestras del proveedor, no estimaciones por token; lo ausente sigue no disponible."
      },
      "orbit": {
        "title": "Orbit · Asistentes de escritorio (nombre provisional)",
        "summary": "Crea bots con conversaciones duraderas, memoria persistente, avatares de imagen/GIF, voz, adjuntos, tareas programadas y control automático del escritorio.",
        "entry": "Activa Orbit en Ajustes → Complementos (desactivado por defecto) y abre la página Orbit en la Isla dinámica o desde la Paleta de comandos.",
        "steps": [
          "Abre el editor de bots. El archivo official.json incluido ofrece plantillas oficiales sin conexión con vista previa de origen, avatar e instrucciones antes de guardar.",
          "Añade rutas relativas o enlaces HTTPS directos a archivos .md en ~/Library/Application Support/zisla/Orbit/bots/third-party.json y pulsa Actualizar en el editor. Los .md remotos solo se cargan al seleccionarlos sin redirecciones.",
          "Personaliza el nombre, las instrucciones, la «Memoria a largo plazo» y un avatar integrado o de imagen/GIF personalizado. El avatar se anima al trabajar, duerme al archivarse y respeta Reducir movimiento; la memoria se envía con cada mensaje y puede actualizarse con `update_memory`.",
          "Escribe una «Tarea programada» y hora, activa «Cada día» para repetirla a diario y deja Zisla abierto. Archivar pausa su programación.",
          "Usa + para «Añadir adjunto» (imágenes, PDF o texto UTF-8), «Captura de aplicación» (imagen de la ventana frontal y texto de Accesibilidad), «Seleccionar captura» (selector con ajuste al estilo de Glider), iniciar «Chat de voz» (envía tras una pausa) o crear «Notas de reunión» (la transcripción queda en el borrador).",
          "Elige el modelo debajo del campo de texto. Usa el + de la izquierda para adjuntar archivos, Captura de aplicación y Seleccionar captura (selector con ajuste al estilo de Glider), y el micrófono junto a Enviar para dictar (⌘D). Atajos predeterminados de Captura de aplicación: pulsar tres veces U para Luma y pulsar tres veces R para Orbit. Vuelve a grabarlos en los ajustes de Luma u Orbit (una sola tecla normal se activa con triple toque, una sola tecla modificadora con doble toque y una combinación de teclas al pulsar; los atajos de una sola tecla requieren Monitorización de entrada y las teclas pulsadas se siguen escribiendo en la app en primer plano). Las capturas requieren Grabación de pantalla y el texto de Accesibilidad (AX) requiere Accesibilidad. El campo crece de 1 a 5 líneas y después permite desplazarse por el texto.",
          "Cuando una tarea requiere controlar el escritorio, el bot llama automáticamente a `operate_mac` según su modo de permisos: usando Glider si está activado y configurado, o Computer Use integrado con el modelo del bot si Glider está desactivado.",
          "Modelos y controles: Luma y Orbit funcionan íntegramente con Swift HTTP propio y admiten modelos locales y 4 protocolos remotos (Compatible con OpenAI, OpenAI Responses, Compatible con Anthropic, Compatible con Gemini). El editor estilo Magpie ofrece detección de protocolo, modelo de prueba, verificación por modelo, lista multimodelo, icono propio/obtenido, mostrar/ocultar clave API y detección de ventanas de contexto; cada chat ajusta esfuerzo de razonamiento (o desactivado), contexto y 3 modos de permiso. En «Puerta de enlace local», elige CC Switch (15721) o magpie (3425), actualiza la lista o escribe el modelo (Zisla no copia credenciales)."
        ],
        "shortcuts": "⌘D alterna Entrada de voz; ⌘N Nuevo bot; ⌘Return envía; Esc detiene la generación.",
        "permissions": "La voz requiere micrófono y reconocimiento de voz. Captura de aplicación, Seleccionar captura, Glider y Computer Use integrado (`operate_mac`) requieren Grabación de pantalla y Accesibilidad; los atajos de Captura de aplicación con una sola tecla también requieren Monitorización de entrada. Los mensajes, la memoria y los adjuntos se envían al modelo seleccionado.",
        "output": "Los bots, conversaciones, avatares y memoria se guardan en SQLite en ~/Library/Application Support/zisla/Orbit/bots.sqlite, aparte de Luma/sessions.sqlite. Las plantillas personalizadas están en ~/Library/Application Support/zisla/Orbit/bots/third-party.json. Orbit no tiene archivo; Ajustes → Orbit configura el atajo de Captura de aplicación y eliminar un grupo mueve sus bots a Sin grupo."
      },
      "media-tools": {
        "title": "Procesa imágenes, audio y PDF",
        "summary": "Usa las herramientas locales independientes con un ejemplo.",
        "entry": "Ajustes → Herramientas de imagen / Audio / PDF.",
        "steps": [
          "Añade una imagen, elige operación y opciones, ejecuta y exporta resultado o ZIP.",
          "Selecciona imágenes de la bandeja y elige cambiar su tamaño o convertir su formato; ejecuta las herramientas de imagen y los resultados correctos vuelven a la bandeja.",
          "Instala FFmpeg y ffprobe en Componentes, añade audio, elige recorte o mezcla y selecciona archivo o carpeta de salida. Al desplazarte por la lista, las etiquetas e iconos se reducen arriba y se amplían abajo.",
          "Añade PDF en el orden necesario, ejecuta la operación y guarda. Convertir Office requiere LibreOffice u OpenOffice."
        ],
        "shortcuts": "Botones de herramientas; sin atajo global fijo.",
        "permissions": "El selector permite acceder a archivos y carpetas elegidos. Procesamiento local; instalar componentes descarga archivos.",
        "output": "Nuevos destinos: imágenes ~/Downloads/picture, PDF ~/Downloads/pdf, configurables por separado. Audio usa el diálogo de exportación."
      },
      "daily-briefing": {
        "title": "Crea un resumen diario",
        "summary": "Revisa las estadísticas antes de exportar PNG.",
        "entry": "Ajustes → Resumen diario.",
        "steps": [
          "Elige plantilla y estadísticas.",
          "Abre la vista previa, revisa datos disponibles y elige la carpeta de salida.",
          "Exporta hoy o activa exportación diaria y fija la hora."
        ],
        "shortcuts": "Botones Vista previa y Exportar; sin atajo fijo.",
        "permissions": "Activa las funciones de estadísticas relacionadas. Tiempo de uso puede necesitar Acceso total al disco; las cuotas consultan al proveedor.",
        "output": "PNG en la carpeta de resumen; nuevo valor ~/Downloads/daily. Los datos ausentes no son un cero medido."
      },
      "desktop": {
        "title": "Previsualiza ventanas y crea notas de contexto",
        "summary": "Cambia de ventana y deja una nota para ese lugar.",
        "entry": "Ajustes → Vista previa de ventanas / Notas de contexto; Dock, Command+Tab y bandeja.",
        "steps": [
          "Activa las vistas y sus permisos, pasa por una app del Dock o usa Command+Tab y pulsa la tarjeta.",
          "En una página, ventana o escritorio de ejemplo, mantén la tecla configurada y agita; escribe y guarda la nota.",
          "Vuelve al lugar o abre desde la bandeja; añade un recordatorio recurrente o una captura si lo necesitas."
        ],
        "shortcuts": "Command+Tab cambia de app. Las notas usan Command mantenido por defecto, configurable en Ajustes.",
        "permissions": "Vistas: Accesibilidad y Grabación de pantalla. Detectar ventanas usa Accesibilidad; capturas adjuntas Grabación de pantalla.",
        "output": "Notas y capturas en datos locales de bandeja bajo ~/Library/Application Support/zisla."
      },
      "timed-idle-sleep": {
        "title": "Mac y pantalla activos (temporizador)",
        "summary": "Mantén la pantalla encendida e impide el reposo por inactividad o con la tapa cerrada durante el tiempo que elijas.",
        "entry": "Ajustes → Funciones → Herramientas y monitorización",
        "steps": [
          "Activa «Caja de Herramientas» para usar «Mac y pantalla activos (temporizador)»; no tiene un interruptor independiente.",
          "Abre la Caja de Herramientas y pulsa «Mac y pantalla activos (temporizador)». Elige la duración y pulsa «Iniciar». La duración por defecto es de 30 minutos.",
          "Consulta el tiempo restante en la Caja de Herramientas. El temporizador mantiene la pantalla encendida e impide el reposo por inactividad o con la tapa cerrada aunque desactives «Mantener Pantalla Activa». Pulsa × para terminar antes o espera a que se agote el tiempo."
        ],
        "shortcuts": "Pulsa Retorno en un campo de duración para iniciar el temporizador.",
        "permissions": "Concede la autorización de administrador si se solicita. La pantalla integrada puede apagarse al cerrar la tapa.",
        "output": "El temporizador revierte los cambios que hizo en el ajuste de reposo al vencer el plazo, al cancelarlo, al desactivar la función o al salir de zisla si «Mantener Pantalla Activa» está desactivado. Las demás solicitudes de energía activas siguen vigentes mientras la app esté abierta. «Mantener Pantalla Activa» puede dejar desactivado el ajuste de reposo del sistema al salir."
      },
      "desktop-pins": {
        "title": "Elementos fijados al escritorio",
        "summary": "Mantén en el escritorio elementos del estante, del portapapeles, de las notas rápidas y del calendario.",
        "entry": "Ajustes → Funciones → Ventana → Elementos fijados al escritorio",
        "steps": [
          "Haz clic derecho en un elemento de «Estante», «Historial del portapapeles», «Notas Rápidas» o «Eventos de Calendario» y elige «Fijar al escritorio».",
          "Arrastra la tarjeta desde el encabezado. Arrastra el tirador de la esquina inferior derecha o un borde de la tarjeta para cambiar su tamaño. Las imágenes mantienen sus proporciones originales. Arrastra la vista previa de un archivo fijado al Finder o a otra app. Selecciona texto en la tarjeta y pulsa Command+C para copiarlo. Haz clic en una tarjeta para resaltarla. Haz clic en una zona vacía del escritorio para resaltar todas las tarjetas. Si la transparencia está activada, al volver a la ventana de una app las tarjetas usan Liquid Glass en macOS 26 o posterior y cristal esmerilado en versiones anteriores. Las vistas previas abreviadas muestran el principio y el final del texto. Haz clic en la tarjeta y desplázate por ella para leer todo el texto. Elige «Editar» para editar el contenido completo.",
          "Elige «Siempre delante» para mantener la tarjeta delante de las ventanas de las apps. Elige «Dejar de mantener arriba» para devolverla al escritorio. Elige «Cerrar» para quitar una tarjeta. Desactiva «Elementos fijados al escritorio» para ocultarlas todas y vuelve a activarlo para recuperarlas."
        ],
        "shortcuts": "Al editar texto en una tarjeta, pulsa Comando+S o Comando+Retorno para guardar o Esc para cancelar. Copia con Command+C y pega con Command+V. Deshaz con Command+Z y rehace con Command+Shift+Z. Pulsa Command+W para cerrar la tarjeta.",
        "permissions": "Usa los permisos existentes de Notas, Calendario y Recordatorios.",
        "output": "Al guardar los cambios de una tarjeta del portapapeles, se actualiza la tarjeta y se añade una entrada al historial. Los del texto del estante, las notas y la agenda se guardan en el elemento original. Las imágenes, los vídeos y los demás archivos son de solo lectura."
      },
      "playback": {
        "title": "Elige reproducción y mezcla el volumen de apps",
        "summary": "Selecciona salida y ajusta aplicaciones en reproducción.",
        "entry": "Zona multimedia → Salida; Ajustes → Fuente multimedia; isla → Mezclador.",
        "steps": [
          "Reproduce audio de ejemplo y elige una salida disponible.",
          "Selecciona fuente automática o reproductor preferido, ajusta el intervalo de salto (5, 10, 15, 30, 60 s o desactivado; 15 s por defecto) y prueba los botones de reproducción y salto.",
          "En macOS 14.4+, abre el mezclador, concede Grabación de audio del sistema y ajusta o silencia una app."
        ],
        "shortcuts": "Botones y deslizadores; sin atajo fijo.",
        "permissions": "Mezclador: macOS 14.4+ y Grabación de audio del sistema. Los dispositivos dependen de conexiones; Bluetooth puede requerir permiso.",
        "output": "La salida es la selección del sistema. El volumen por app se guarda localmente; no se exportan archivos."
      },
      "system-av": {
        "title": "Controles de audio y vídeo del sistema",
        "summary": "Ajusta el volumen de salida y el brillo de la pantalla uno al lado del otro en el mezclador de la isla, o silencia el micrófono predeterminado. Los avisos de uso de la cámara y el micrófono aparecen en la isla contraída. Cuando otra app usa el micrófono mientras está silenciado, la isla muestra brevemente su estado de silencio. Cada app muestra el icono, el nombre, el control de volumen y el botón de silencio en una fila. Las pantallas externas muestran el volumen a la izquierda y el brillo a la derecha en la misma fila.",
        "entry": "Ajustes → Ajustes de audio y vídeo del sistema",
        "steps": [
          "Los interruptores están activados de forma predeterminada. Usa «Ajustes → Funciones → Mezclador de volumen de apps» para activar o desactivar toda la función. Ajusta cada control en esta página, incluido el volumen de las aplicaciones.",
          "Activa DDC/CI en el menú de la pantalla externa. El mezclador solo muestra los controles de brillo y volumen que admiten la pantalla y su conexión.",
          "En «Estilo de visualización», elige «Plegado» o «Desplegado compacto» para el indicador de volumen y brillo. La retroiluminación del teclado y el bloqueo de mayúsculas tienen interruptores separados. Si la isla no puede mostrar el indicador, macOS gestiona las teclas. Al ajustar la retroiluminación del teclado, la isla muestra el brillo. Requiere un teclado cuyo nivel se pueda leer. Al alternar Caps Lock, la isla muestra si está activado o desactivado. Los indicadores de volumen y brillo siguen la prioridad «Aviso temporal». Sustituyen temporalmente el contenido plegado de menor prioridad en la pantalla correspondiente y lo restauran al terminar. Se admiten tanto el Modo muesca como el Modo Dynamic Island."
        ],
        "shortcuts": "Pulsa Control–Option–Command–X para silenciar o reactivar el micrófono. Puedes grabar otro atajo en la misma sección. Los atajos guardados se conservan.",
        "permissions": "Sustituir el indicador de volumen y brillo requiere Monitorización de entrada y Accesibilidad. Los indicadores del teclado solo requieren Monitorización de entrada. El mezclador por aplicación usa Grabación de audio del sistema. Consulta los permisos y abre Ajustes del Sistema desde Ajustes → Permisos.",
        "output": "Los avisos solo leen el estado de actividad. Un micrófono rojo tachado confirma que la entrada predeterminada está silenciada. Con el mezclador abierto y el control de silencio del micrófono activado, el permiso de micrófono ya concedido permite ver un medidor horizontal que se ilumina según el volumen de la voz y mantiene grises las marcas no alcanzadas. La captura se detiene al cerrar la página, desactivar el control, silenciar el micrófono, bloquear la pantalla o revocar el permiso. No se guarda audio. El medidor llena el ancho disponible de la fila con marcas estrechas. Usa el icono del micrófono para silenciarlo o reactivarlo. El aviso de uso del micrófono muestra un icono blanco a la izquierda y solo «En uso» a la derecha, sin botón de cierre. Las interrupciones breves del estado de actividad no repiten el aviso. Cuando la isla está desplegada, la confirmación de silencio o reactivación aparece dentro de ella. El indicador del micrófono muestra el estado de la entrada: apagada al silenciarla y encendida al reactivarla."
      }
    },
    "workflowsTitle": "Demostraciones breves",
    "workflows": {
      "copy-next": {
        "title": "Busca, copia y reutiliza",
        "steps": [
          "Busca la palabra de ejemplo «brew» en el historial.",
          "Copia el elemento coincidente.",
          "Pega en la app destino. El fragmento muestra búsqueda y copia; una nueva copia tiene acciones rápidas aparte."
        ]
      },
      "drop-output": {
        "title": "Suelta un archivo y prepara su salida",
        "steps": [
          "Arrastra una imagen de ejemplo desde Finder hasta la bandeja superior.",
          "Abre la bandeja y selecciona la imagen.",
          "Arrastra al destino o guarda una captura como PNG. El fragmento muestra el arrastre a la bandeja."
        ]
      },
      "meeting-note": {
        "title": "De la reunión a la nota",
        "steps": [
          "Abre la reunión con su enlace para unirse.",
          "Elige Nueva nota o Vincular nota existente.",
          "Guarda y abre desde el evento o la bandeja. El fragmento muestra creación y vínculo."
        ]
      }
    },
    "excerptLabel": "Reproducir fragmento",
    "guideLinkLabel": "Leer guía",
    "videoNotice": "Fragmentos de la presentación existente con datos de demostración. Los subtítulos del vídeo están en inglés; los pasos usan tu idioma. La presentación completa de 2:40 y los créditos musicales están abajo.",
    "preferencesTitle": "Preferencias útiles",
    "preferences": [
      "En Ajustes → Notificaciones y bienestar, activa «Mostrar la isla cuando está inactiva» para ver una isla con el material elegido para el estado contraído en el modo muesca o en la posición de la cámara cuando no haya actividad. Desactiva la opción para ocultarla en reposo. Las islas en posiciones personalizadas permanecen visibles. Si las pantallas usan distintos modos, el ajuste indica a cuáles se aplica.",
      "En Ajustes → Mascota puedes previsualizar las mascotas integradas e importadas. «Mascota fija» mantiene una sola mascota. «Rotación aleatoria» incluye todas por defecto. Limita la lista en «Mascotas para el sorteo». El cambio se hace a medianoche según la hora local. En «Intervalo de cambio», elige «Personalizado» para indicar una duración entre 1 segundo y 99:59:59. El valor inicial es de 1 hora. Revisa la vista previa del primer fotograma antes de importar una mascota. Las mascotas se muestran siempre en una cuadrícula de 6 columnas, con las importadas primero y desplazamiento vertical dentro de una zona de 300 puntos de alto. Importa mascotas desde la parte superior de esta zona y elimina las importadas desde sus tarjetas. Las tarjetas seleccionadas usan la misma superficie neutra Liquid Glass que los ajustes de apariencia. La barra de desplazamiento interna permanece visible y los bordes superior e inferior usan los mismos efectos de desvanecimiento y escala que la página de ajustes. En la rotación aleatoria, Intervalo de cambio aparece justo debajo de Modo de mascota, seguido del selector de lado. En la rotación aleatoria, Seleccionar Todo cambia a Deseleccionar Todo cuando se seleccionan todas las mascotas. Vaciar la selección oculta la mascota hasta que vuelvas a elegir una.",
      "Activa agitar al arrastrar para mostrar la bandeja. Las notas de contexto tienen su propia tecla mantenida.",
      "Elige salida de audio en la zona multimedia y fuente automática o reproductor preferido en Ajustes. Esta opción no asigna dispositivos distintos por app.",
      "Sonidos y estadísticas de teclado son independientes y usan Monitorización de entrada. El mezclador necesita macOS 14.4+ y Grabación de audio del sistema.",
      "El resumen diario ofrece 8 plantillas, vista previa y exportación PNG manual o diaria con carpeta independiente.",
      "En Ajustes → Información del sistema, activa “Separado”, “Combinado” (dos filas) o ambos. “Icono de estado combinado” reúne batería, Wi-Fi y una métrica en directo; al pulsarlo se abre la monitorización del sistema. Las islas con posición personalizada también pueden mostrar estos iconos.",
      "En Ajustes → Red, activa un proxy http, https, socks5 o socks5h para comandos y comprobaciones de actualizaciones de CLI de IA, gestión de dependencias y herramientas recomendadas, y descargas multimedia. El estado de conexión comprueba el host y el puerto del proxy. Al activarlo, las consultas de cuotas de GPT y Codex también usan este proxy.",
      "Al abrir Ajustes, aparece una barra de desplazamiento fina si el contenido de la barra lateral supera el área visible. Permanece oculta cuando todo el contenido cabe en ella. Elige Salir en la parte inferior de la barra lateral de Ajustes. Las estadísticas de escritura y la actividad del informe diario pendientes se guardan antes de cerrar. Si el guardado falla, la app permanece abierta para que puedas reintentarlo.",
      "La supervisión de actividad de IA libera la memoria temporal tras cada ejecución de un detector, incluso si falla. Desactivar la animación de tapa detiene el sondeo del sensor; la detección multimedia y el mezclador comparten la supervisión de reproducción. Las baterías de accesorios, el catálogo de aplicaciones y los calendarios se actualizan cada 180 segundos en horarios escalonados. Los recordatorios siguen el intervalo elegido, 45 minutos por defecto, y responden a la activación y al bloqueo.",
      "La limpieza omite elementos cuya ausencia está confirmada y reintenta un traslado interrumpido a la papelera una vez tras las comprobaciones de seguridad. Los errores de acceso siguen visibles.",
      "La limpieza excluye elementos protegidos contra el borrado, archivos de comunicación como sockets y directorios inaccesibles de otras cuentas. El acceso total al disco no elimina estas restricciones. Los directorios protegidos no se vacían recursivamente; los errores de acceso reales siguen visibles.",
      "Si la limpieza encuentra un error de acceso, comprueba el estado actual del acceso total al disco antes de mostrar el asistente de autorización. Un permiso ya concedido no genera otra solicitud; los errores de archivos siguen visibles en los resultados.",
      "Al salir se guardan las estadísticas de escritura y las actividades del informe diario sin esperar una detención bloqueada del hardware del mezclador. Si se desactiva la mezcla mientras zisla sigue abierto, la reproducción se restaura antes de finalizar la operación.",
      "Haz doble clic en el contenido de un elemento del historial del portapapeles para copiarlo; aparece brevemente una marca de verificación en su fila. Un trackpad Force Touch también puede dar una respuesta háptica suave. Añadir o quitar un favorito muestra una breve confirmación arriba, incluso cuando desaparece el último favorito. Notas rápidas usa la misma selección de cristal móvil que la barra lateral de Ajustes. Los botones de acción planos muestran un fondo y se reducen al pulsarlos; los porcentajes de volumen no silenciados del mezclador tienen más contraste. Los filtros del portapapeles están centrados en la barra de título. En el modo Liquid Glass, al arrastrarlos se ve la misma refracción de colores que en Ajustes. La página aparece al expandir la isla y los cambios de módulo conservan el deslizamiento y el fundido. Una suave onda de color indica la dirección del flujo de energía en el panel de la batería. Con «Reducir movimiento», el flujo queda estático mientras se actualizan las lecturas y los botones conservan el fondo de pulsación sin cambiar de tamaño. Si falla la búsqueda del nombre del lugar después de localizarlo, el tiempo conserva las coordenadas; cancelar sigue deteniendo la solicitud."
    ]
  },
  download: {
    eyebrow: 'LISTO CUANDO TÚ LO ESTÉS',
    title: 'Descargar zisla',
    copy:
      'Para Mac con Apple Silicon. Las versiones, otras arquitecturas y las sumas de comprobación están en la página de versiones. Tras instalar, Sparkle verifica primero la firma y luego descarga, instala y reinicia manual o automáticamente según tus ajustes, y las actualizaciones conservan los permisos ya concedidos. Ajustes → Comentarios y actualizaciones reúne los comentarios, los enlaces a GitHub y Gitee, la política de actualización, la información de versión y las acciones de actualización. La cronología de notas de esta página muestra 3 versiones por página y el texto sigue el idioma seleccionado entre los 17 idiomas. Al completar una actualización solo aparece un aviso breve; abre esta página para leer las notas, cuya ventana ya no se abre automáticamente al iniciar. Pulsa × para cancelar la descarga. Cuando la actualización esté lista, elige «Reiniciar para completar la actualización». Elige «Comprobar Actualizaciones» en el control compacto de esta página y, si hay una versión nueva, «Descargar actualización»; la búsqueda, el progreso de descarga y el reinicio permanecen aquí, sin ventanas de actualización independientes.',
    primaryCta: 'Descargar',
    primaryCtaAriaLabel: 'Descargar zisla',
    releaseCta: 'Ver versión',
    releaseCtaAriaLabel: 'Ver los detalles de la versión en GitHub',
    brewMono: 'HOMEBREW / UN COMANDO',
    brewNote: 'Sparkle mantiene zisla actualizada, así que brew upgrade solo la reemplaza cuando la copia instalada es realmente anterior a la del tap: desde Homebrew 5.1.6 se lee la versión de la propia app. Nombrar el cask, como en brew upgrade --cask zisla, se basa en los registros de instalación de Homebrew y puede devolverte a la versión del tap después de una actualización de Sparkle. El tap solo sirve versiones estables. Es un tap de terceros y la app no está notarizada, por lo que el primer arranque necesita «Abrir de todos modos» en Ajustes del Sistema → Privacidad y seguridad.',
    copyBrewCommandAriaLabel: 'Copiar el comando de instalación de Homebrew',
    notes: {
      system: { term: 'Sistema', value: 'macOS 14 o posterior · Configuración compatible actual: Mac con Apple Silicon' },
      install: { term: 'Instalar', value: 'Monta el DMG y arrástralo a Aplicaciones' },
      package: { term: 'Paquete', value: 'Apple Silicon (arm64) · DMG' },
      architectures: { term: 'Otras arquitecturas', value: 'Página de versiones' },
      mirror: { term: 'Espejo', value: 'Gitee Releases' },
    },
  },
  changelog: {
    releaseNotes: {
      'v0.1.28': [
        "Abre un teleprónter siempre visible desde la barra de captura. Muévelo, cambia su tamaño y ajusta la velocidad, el tamaño del texto, el interlineado y la opacidad, o refleja el texto. Su grabación está desactivada de forma predeterminada.",
        "El ocultamiento inteligente detecta en este Mac los tipos de texto confidencial seleccionados y los cubre con desenfoque o mosaico de intensidad ajustable. Revisa las marcas antes de compartir la captura.",
        "La Dynamic Island muestra el siguiente elemento de la cola de pegado y cuántos quedan. El historial del portapapeles usa barras superpuestas, vuelve arriba al cambiar de página y anima la eliminación de una entrada.",
        "Supervisa las cuotas de Delta mediante el presupuesto compartido con Zed. Guarda la Cookie de la cuenta de dashboard.zed.dev en Zed / Delta; al sustituirla cambia la cuenta supervisada para ambas aplicaciones.",
        "Los selectores usan controles Liquid Glass compactos y arrastrables. Copiar muestra una marca y respuesta háptica en trackpads compatibles; los favoritos muestran confirmación. La selección de notas desplaza su efecto de cristal, y los botones y el flujo de energía respetan Reducir movimiento.",
        "Las herramientas de imagen y audio animan la operación seleccionada. Amplía las comparaciones de imágenes para ver detalles y recorre las operaciones de audio sin recortar la última.",
        "Los elementos temporales del portapapeles tienen un nombre más claro y se conservan las copias Unicode cuyos bytes difieren. Los títulos de notas rápidas seleccionadas permanecen blancos. Shelf corrige cierres inesperados y carpetas duplicadas al recargar marcadores.",
        "Las exportaciones de grabaciones terminan al final del medio y respetan la cancelación. Las descargas conservan sus archivos durante la multiplexación. Mejora la gestión de tiempos multimedia, la alternativa de ubicación meteorológica y los diagnósticos traducidos.",
        "La supervisión en reposo, la caché de iconos y las cuentas atrás reducen el trabajo en segundo plano. Los resúmenes diarios conservan el tiempo de pantalla anidado; las estadísticas de escritura y los archivos parciales de sesiones de IA mantienen sus reintentos.",
        "La web pausa las partículas fuera de pantalla y respeta Reducir movimiento. La navegación de ayuda sigue la guía visible y la introducción en pausa se redibuja al cambiar el tamaño.",
      ],
      'v0.1.27': [
        'Pulsa ⇧⌘S para buscar módulos, ajustes y herramientas. La paleta de comandos también ejecuta atajos de Apple y envía preguntas a una CLI de IA configurada.',
        'Comparte archivos de la bandeja en la misma red con un código QR o un enlace válido de 1 a 60 minutos. Arrastra archivos a un preajuste para moverlos, comprimirlos o convertirlos.',
        'Pega texto, imágenes y archivos en el orden de copia, incluidos los duplicados. Las acciones rápidas buscan las palabras copiadas en las notas rápidas y el historial del portapapeles.',
        'Elige el material de la isla contraída en cada pantalla. Junto a la muesca o la cámara, oculta la isla inactiva o muestra las descargas y cuotas a los lados. El estilo esceuomórfico incluye un temporizador mecánico.',
        'Sigue editando capturas guardadas o ajusta el área a una imagen fijada. Usa flechas de grosor variable o pulsa Control+C con el rectángulo o el resaltador para seleccionar varias líneas. El cuentagotas muestra el atajo de copia.',
        'Repite marcas de agua de texto o imagen en fotos y PDF. Los enlaces internos del PDF conservan su destino. Las grabaciones de pantalla o de una zona pueden incluir la isla.',
        'Ajusta el volumen y el brillo o silencia el micrófono predeterminado desde el mezclador. Mantén el Mac activo por un tiempo. El reproductor muestra todos los artistas y la letra sincronizada.',
        'Instala complementos locales desde carpetas o ZIP. Publica tarjetas de estado con acciones en Inicio mediante zislactl. Sincroniza Skills con todos los agentes gestionados.',
        'Elige si las cuotas permanecen visibles. El monitor de IA recupera el consumo de Rakazo y Grok Build y deja más espacio para las tareas.',
        'La primera vez verás las funciones bajo un cielo que cambia del amanecer a la noche. Los recordatorios varían según la hora. Hay un historial multilingüe y un breve aviso tras actualizar.',
        'La isla se abre y se cierra con mayor fluidez. Se reducen las consultas en segundo plano y el uso de memoria. Los desarrolladores pueden guardar métricas de CPU, memoria, disco, red e hilos en JSONL.',
      ],
      'v0.1.26': [
        'Fija en el escritorio elementos de la bandeja, del historial del portapapeles, de las notas rápidas o del calendario. Mueve o redimensiona las tarjetas, edita el texto compatible o mantén una tarjeta por encima de las ventanas.',
        'Encuentra imágenes del portapapeles por el texto que reconoce tu Mac. Comprime los elementos seleccionados de la bandeja en un ZIP, cambia el tamaño o formato de las imágenes o envía archivos multimedia al estudio de grabación.',
        'Elige el modo y la posición de la isla para cada pantalla, u ocúltala en una pantalla. Comando+Flecha izquierda y Comando+Flecha derecha recorren los módulos visibles. Las transiciones usan un fundido si Reducir movimiento está desactivado. En las notas rápidas, Comando+Flecha arriba salta de la primera nota a la última, y Comando+Flecha abajo salta de la última a la primera.',
        'Usa varias cuentas atrás con nombre junto a Pomodoro y pausa, reanuda o cancela cada una por separado. Con la isla plegada, el sol indica que la pantalla sigue encendida y el portátil indica que se evita el reposo por inactividad.',
        'Previsualiza las mascotas, conserva una fija o elige un grupo para alternar al azar a medianoche, hora local, o con un intervalo personalizado.',
        'Consulta por separado las cuotas de Gemini y Claude/GPT en Antigravity. Los límites del chat de Gemini App son independientes de Gemini CLI. El historial de tokens recupera el uso de Antigravity, los registros locales de Gemini CLI y las sesiones archivadas de Codex.',
        'Las acciones rápidas incorporan Búsqueda de Yuanbao. Una configuración nueva usa Búsqueda de Yuanbao por defecto si la región de macOS es China continental y Google en el resto. Las actualizaciones conservan el buscador guardado.',
        'El tiempo completa los datos que faltan con otras fuentes y muestra la hora junto al botón de actualización. Mail sigue disponible mientras se actualiza en segundo plano y la isla responde al poner QQ Music en pausa.',
        'Las tarjetas de descarga ignoran los eventos caducados y los archivos temporales del sistema. La isla se abre en el espacio activo a pantalla completa. La limpieza del disco detecta más copias de tareas de agentes y duplicados ocultos. Las estadísticas de escritura hacen menos trabajo con cada pulsación.',
        'La web añade ayuda paso a paso en los 17 idiomas y un vídeo de presentación actualizado de dos minutos.',
      ],
      'v0.1.25': [
        'Inicia la limpieza de archivos innecesarios desde las utilidades con tus ajustes actuales. El progreso y los resultados aparecen en la isla; los mensajes de resultados de IA se mantienen legibles antes de volver a mostrar la limpieza.',
        'El contenido de las capturas fijadas cambia de tamaño junto con el marco al usar la barra de herramientas, el trackpad o las esquinas, también con imágenes HDR.',
        'El tiempo de actualización del tiempo meteorológico aparece una sola vez para la lista y las fuentes se agrupan sin duplicados.',
        'Las estadísticas de escritura recuperan la barra de desplazamiento vertical y el panel se mantiene dentro del área visible.',
        'Las herramientas de audio se ajustan al área visible de los ajustes, con desplazamiento independiente para la lista de operaciones y el panel de edición.',
        'El mezclador de volumen oculta las fuentes de audio inactivas, conserva los controles de volumen y silencio guardados y permite reintentar la detección de audio si falla.',
      ],
      'v0.1.24': [
        'El historial del portapapeles permite buscar y agrupar por aplicación de origen. Las acciones rápidas reconocen comandos que contienen here-documents.',
        'La limpieza del sistema puede ejecutarse en segundo plano con progreso y resultados en la isla. La limpieza del disco detecta instalaciones duplicadas y residuos de actualizaciones de aplicaciones.',
        'Todas las carpetas de salida se pueden restaurar a sus valores predeterminados con una acción. Se reorganizan los grupos y el orden de las páginas de ajustes.',
        'Los dispositivos compatibles pueden grabar en HDR. Se recuperan el reconocimiento de texto, la traducción y las vistas previas HDR de capturas; la selección de ventanas incluye los ajustes de zisla.',
        'Las notas rápidas admiten navegación con Command y las flechas. El texto pegado conserva la tipografía nativa del cuerpo de texto.',
        'Los ajustes de cuota de IA admiten regiones independientes. El historial diario y los colores de cuota restante coinciden entre tarjetas expandidas y avisos compactos. Cancelar un turno de Kimi borra sus errores; una actualización de suscripción cancelada no lee credenciales.',
        'Las vistas previas filtran ventanas cerradas y duplicadas, respetan su identidad al usar métodos alternativos y se ocultan mientras están abiertos los menús contextuales del Dock.',
        'La monitorización de medios actualiza fuentes obsoletas y finaliza la actividad de audio cuando dejan de llegar muestras. Se conserva el volumen por aplicación y los fundidos siguen el tiempo de las muestras decodificadas. Los sonidos y estadísticas del teclado gestionan la ausencia de reproducción y los datos vacíos.',
        'Los permisos se actualizan al conceder acceso, con una ayuda para arrastrar la aplicación durante la configuración. Los errores de las herramientas recomendadas siguen siendo legibles.',
      ],
      'v0.1.23': [
        'Las herramientas de imagen añaden nueve operaciones locales: compresión, conversión entre cinco formatos, tamaño y recorte, comparación del formato más pequeño, giro y reflejo, marcas de agua, mosaico y desenfoque, reconocimiento de texto y tablas, y eliminación de fondo. Admiten exportación por lotes o ZIP y carpetas independientes para PDF e imagen.',
        'Las herramientas de audio añaden 27 operaciones locales de conversión, edición, división, unión, mezcla, extracción, normalización LUFS, efectos, canales y etiquetas. Requieren FFmpeg y ffprobe; elige un archivo o carpeta de exportación.',
        'El seguimiento de cuentas de IA añade anillos de cuota restante, horas de reinicio y avisos de cuota baja en los diseños de la isla, incluidas ventanas 5h/7d y presupuestos USD de Cursor cuando están disponibles. Los resúmenes diarios pueden incluir cuotas reales y su hora de consulta.',
        'Selecciona una fecha en la tendencia de uso de IA o el mapa térmico para ver tokens de entrada, salida y totales por proveedor y modelo. Consulta, exporta todo el historial como .xlsx o bórralo en Ajustes. Inicio agrupa los trabajos de IA por aplicación y muestra el resultado de exportar resúmenes en la isla.',
        'Los eventos con enlace de reunión muestran una cuenta atrás desde 10 minutos antes del inicio y permiten unirse con un clic. Crea notas de reunión o vincula y desvincula notas contextuales. Mail añade marcar toda la bandeja de entrada como leída.',
        'La bandeja añade búsqueda, filtros y selección múltiple para copiar, compartir o enviar a notas rápidas. Convierte imágenes a PDF, reconoce su texto para notas y abre los vídeos seleccionados en el estudio de grabación.',
        'Elige modos de energía automáticos para corriente y batería, con la opción de mantener el bajo consumo al 20% o menos. Carga de inmediato al 100% cuando macOS lo permita. En Ajustes puedes ver el historial del sistema, exportarlo como .xlsx y borrarlo.',
        'Los diseños Pomodoro compactos horizontales y verticales añaden progreso, pausa, reanudación y reinicio. Pasar el puntero por los controles mantiene la isla contraída, también en el diseño vertical con más información.',
        'Las capturas largas añaden desplazamiento automático lento en la ventana elegida. La captura HDR está disponible en dispositivos compatibles y la edición conserva los ajustes de renderizado y exportación de imágenes.',
        'Las acciones rápidas pueden reparar una app que no abre tras verificar su integridad, firma y política de seguridad de macOS. Reordena las acciones por tipo, consulta más ejemplos y usa símbolos monetarios regionales o códigos con prefijo. Las búsquedas de vuelos, trenes y paquetes tienen prioridad.',
        'Ajustes separa el diseño de Dynamic Island, el resumen diario, las notificaciones y cuidados, y el flujo de trabajo en páginas propias. Reordena las prioridades compactas y activa las actualizaciones diarias de componentes instalados. La limpieza de grabaciones pasa a Monitor del Sistema y Limpieza y conserva las transcripciones.',
        'Las descargas muestran nombres reales de destino cuando están disponibles. El renderizado en reposo, los escaneos de IA, la carga del historial y la reproducción del estudio consumen menos recursos. Se ajustan los logos compactos de IA, tarjetas de cuota y animaciones, y se corrigen el desplazamiento del tiempo, las entregas a la bandeja, las escrituras de Mail y la conservación del portapapeles.',
        'La página de inicio añade un recorrido de 160 segundos que se reproduce al hacer clic y un enlace al vídeo original. El sitio sigue siendo utilizable sin WebGL y las apps recomendadas incluyen el espacio de trabajo de terminal Zshell.',
      ],
      'v0.1.22': [
        'El estudio añade suavizado de piel, brillo, afinamiento de cara y cuerpo, preajustes de voz regulables y monitorización opcional del micrófono. Ajusta los efectos antes de grabar y durante la edición.',
        'Las estelas suaves del cursor permiten elegir el color. La reproducción en el estudio muestra el resultado editado con sus pistas, efectos y audio.',
        'Ajustes → Ubicación de guardado separa descargas, capturas, grabaciones, Acciones rápidas y resúmenes diarios. La actualización conserva las ubicaciones anteriores y luego cada carpeta se cambia de forma independiente.',
        'La limpieza opcional mueve elementos a la Papelera cada 7, 15 o 30 días. Elige elementos fiables o todos los procesables, incluidos los que requieren revisión; viene desactivada. La limpieza de disco añade revisión de carpetas de IA sin sesiones conservadas, protegiendo sesiones guardadas y carpetas nuevas.',
        'El historial del portapapeles puede borrar automáticamente entradas de más de 7, 15 o 30 días conservando favoritos. El borrado automático viene desactivado.',
        'Notas rápidas previsualiza adjuntos manuscritos y permite editar el texto anterior o posterior mediante Notas, conservando los adjuntos originales.',
        'El monitor de IA oculta las cuotas restantes y conserva el uso diario, con mejoras en el desplazamiento de gráficos y etiquetas de meses. Los ajustes de batería se reúnen en Estado del sistema.',
        'Quiet.md se incorpora a las apps recomendadas para notas locales, con instalación y gestión desde Ajustes.',
        'Bilibili respeta la parte de vídeo elegida y admite más formatos de enlace. La eliminación del calendario afecta a la ocurrencia recurrente seleccionada. Las capturas fijadas permanecen entre capturas, con etiquetas de herramientas más claras e indicadores de tamaño más fiables.',
      ],
      'v0.1.21': [
        'La monitorización del sistema conserva de forma predeterminada todo el historial por minuto, tanto existente como nuevo, hasta que lo borres. Siguen disponibles las gráficas por periodo y la exportación .xlsx.',
        'Descargas, grabaciones y capturas comparten una ubicación. Los diálogos para guardar capturas se abren en la carpeta de descarga actual; se ha eliminado el ajuste duplicado de ubicación de las grabaciones.',
        'La ubicación de los indicadores de estado y su entrada de búsqueda solo aparecen en las píldoras con posición personalizada. La fila se oculta en diseños con muesca o píldoras junto a la cámara cuando solo pueden usar la barra de menús.',
        'La cuenta atrás de las acciones rápidas usa una barra de progreso inferior en los diseños con muesca. Las píldoras conservan el progreso en todo el contorno.',
      ],
      'v0.1.20': [
        'Elige entre ocho plantillas, selecciona métricas de uso, escritura, sistema y actividad zisla, y revisa la vista previa. Exporta un PNG manualmente o a una hora diaria. El historial de Tiempo de Uso se incluye si está activado y disponible; los datos ausentes no se presentan como un cero medido.',
        'Ajusta el intervalo de descansos, agua, movimiento y reposo de la vista. Los mensajes se adaptan a la hora del día. Las pausas naturales, el bloqueo y el reposo reinician el contador. Al terminar una sesión o editar notas puede aparecer una respuesta breve. Actívalo o desactívalo en Ajustes. Guarda una nota editable para una web, ventana o escritorio y recupérala al volver. Adjunta una captura de ventana, gestiona las notas en la bandeja y configura recordatorios recurrentes de una hora a tres días, o desactívalos.',
        'Usa la posición de la cámara o elige una posición en el borde de la pantalla. La posición propia se conserva al cambiar de modo. Los diseños compactos horizontales y verticales ajustan su longitud a iconos, tareas de IA, descargas y medios, con una opción para mostrar más información. Elige una onda o un brillo de portada; el progreso también aparece en los diseños compactos y flotantes.',
        'Elige del catálogo ampliado de animales y personajes o importa una imagen, animación o vídeo compatible con un nombre propio. Coloca la mascota a un lado de la isla y elimina las importadas en Ajustes. Las animaciones admiten hasta 30 segundos y los archivos hasta 100 MB.',
        'Graba pantalla, ventana o región con audio del sistema, micrófono y cámara opcionales. Edita vídeo, audio, imágenes y texto en varias pistas, añade animaciones, zooms y subtítulos y revisa una vista previa nítida. Elige proporción original, 16:9, 9:16, 1:1 o 4:3. Exporta vídeo, GIF, Live Photo o audio; algunos formatos requieren FFmpeg. Las propuestas de IA opcionales se revisan antes de aplicarlas.',
        'Captura, fija o une capturas con desplazamiento usando atajos personalizables. Resalta, extrae zonas de imagen, redondea esquinas y conserva anotaciones al exportar. Reconoce y copia texto, tradúcelo y copia el resultado, o exporta tablas reconocidas como .xlsx. Guarda capturas en la bandeja. Los ajustes comprueban conflictos con voz y acciones rápidas.',
        'Se añade detección de tareas de Cursor, junto con uso numérico y cuotas de suscripción disponibles de Cursor y Muse Code; las ejecuciones largas de herramientas en Cursor siguen visibles. Las IP tienen acciones separadas para consultar y abrir el enlace. La conversión reconoce unidades monetarias menores y el catálogo incluye Emoji 18.0.',
        'Ajusta el volumen y silencia por separado las apps que reproducen audio. Requiere macOS 14.4 o posterior y permiso para grabar audio del sistema. Disponible en Ajustes, fuera del carrusel de módulos de la isla. Consulta el estado en Ajustes → Permisos, inicia solicitudes compatibles o abre la página correspondiente del sistema. La bienvenida inicial usa la misma lista y marca los permisos que se configuran manualmente. Los totales de voz, duración del dictado, velocidad y tiempo ahorrado aparecen en el panel del teclado. Las configuraciones nuevas activan sonidos y estadísticas, con controles separados. Selecciona archivos al redactar para adjuntarlos al mensaje. Consulta las notas de versión antes de instalar y después de reiniciar.',
      ],
    },
    eyebrow: 'Registro de cambios',
    title: 'Qué cambió en cada versión de zisla: funciones nuevas, mejoras y correcciones.',
    lede: 'Qué cambió en cada versión de zisla: funciones nuevas, mejoras y correcciones.',
    ariaLabel: 'historial de versiones de zisla',
    releaseCountLabel: 'versiones',
    latestLabel: 'última',
    shippedLabel: 'publicado',
    latestBadge: 'Última',
    noteLabel: 'versión',
    pagerAriaLabel: 'Páginas del registro de cambios',
    pageLabel: 'Página {page}',
    prevPageLabel: 'Anterior',
    nextPageLabel: 'Siguiente',
  },
  faq: {
    eyebrow: 'RESPUESTAS DIRECTAS',
    title: 'Preguntas frecuentes.',
    lede: 'Permisos, privacidad y compatibilidad.',
    items: {
      audience: {
        question: '¿Para quién es zisla?',
        answer: 'Para usuarios de Mac que quieren IA, medios, archivos y agenda en un solo lugar. También funciona sin notch.',
      },
      aiPrivacy: {
        question: '¿zisla lee mis conversaciones de IA?',
        answer: 'No. El monitor de IA solo lee el estado de las tareas, nunca el texto de prompts o respuestas.',
      },
      copyAssistant: {
        question: '¿Las acciones rápidas abren o suben lo que copio?',
        answer: 'No. El reconocimiento y la vista previa ocurren en tu Mac, y el siguiente paso solo se ejecuta después de que lo confirmes.',
      },
      permissions: {
        question: '¿Qué permisos del sistema necesita zisla?',
        answer: '<p>Ajustes → Permisos reúne estados, solicitudes y enlaces a Ajustes del Sistema. Algunos permisos necesitan configuración manual. Tú eliges qué solicitudes iniciar; la bienvenida inicial también ofrece estos controles.</p><p>Grabación de pantalla y audio del sistema, micrófono y cámara sirven a captura, grabación, mezclador y espejo según la función. El dictado usa además reconocimiento de voz. Calendarios, Recordatorios, Ubicación, Bluetooth y Automatización sirven a sus funciones. Añadir una ciudad del tiempo manualmente no requiere ubicación.</p><p>Las configuraciones nuevas activan sonidos de teclado y estadísticas, desactivables por separado. Los eventos globales requieren monitorización de entrada. Las estadísticas guardan cantidades, códigos de tecla, horas y nombres de apps, nunca el texto escrito. Accesibilidad permite inserción, gestos, limpieza y control de ventanas.</p><p>El acceso total al disco puede ser necesario para el índice local de correo y el historial de Tiempo de Uso de los informes diarios. El selector de archivos concede acceso a la carpeta elegida. Desactiva funciones en zisla o revoca permisos en Ajustes del Sistema → Privacidad y seguridad.</p>',
      },
      localVoice: {
        question: '¿Cómo uso un modelo local para corregir una transcripción de voz?',
        answer: `
      <p>Se admiten Ollama, LM Studio y otros servicios locales compatibles con OpenAI.</p>
      <ol>
        <li>Descarga o carga el modelo que quieras en tu aplicación de modelos locales y, después, inicia su servicio.</li>
        <li>Abre Ajustes → Voz → Modelos Locales, añade y activa una configuración, elige Ollama o LM Studio e introduce la URL del servicio. Para otros servicios compatibles con OpenAI, elige también LM Studio. Deja API Key vacío si el servicio no exige autenticación.</li>
        <li>Selecciona uno de los modelos detectados automáticamente y elige esa configuración en Modelo de Organización de Voz → Usar Modelo.</li>
      </ol>
      <p>zisla recomienda un modelo Gemma 4 QAT según el chip y la memoria RAM total. No descarga ni carga automáticamente el modelo recomendado.</p>
    `.trim(),
      },
      network: {
        question: '¿zisla se conecta a Internet?',
        answer: 'El tiempo, las actualizaciones firmadas, las descargas que inicias y la limpieza de voz remota opcional usan la red cuando hace falta. Si faltan letras sincronizadas, se envían el título y el artista actuales a LRCLIB; si no hay coincidencias, también se consulta NetEase Cloud Music, Kuwo Music, Kugou Music y QQ Music para obtener letras y los créditos completos de artistas. La detección de enlaces es local. El modelo local corrige el texto después de la transcripción; el reconocimiento de voz de Apple puede seguir usando la red, según el idioma y la compatibilidad del sistema. Al activar el seguimiento de cuotas de IA también se consultan los servicios de los proveedores elegidos.',
      },
      multiDisplay: {
        question: '¿zisla admite varias pantallas?',
        answer: 'Sí: varias pantallas, Spaces y apps normales a pantalla completa; al expandirse nunca roba el foco. Con el navegador a pantalla completa, pasa el puntero sobre la isla para expandirla en el mismo espacio. Con varias pantallas conectadas, Ajustes → General → Modos de pantalla permite elegir para cada una el modo Dynamic Island (posición de cámara o personalizada), el modo muesca u ocultarla. Con una sola pantalla, este ajuste se oculta y se usa la apariencia global; al volver a conectarlas se recupera la configuración guardada de cada pantalla. La expansión, las acciones rápidas, la grabación y los mensajes temporales sustituyen solo la isla de su propia pantalla. Puedes elegir en qué pantallas se muestran las notificaciones de actividad. Elige por separado negro, vidrio esmerilado o Liquid Glass para la isla contraída de cada pantalla donde se muestre. Las pantallas sin una selección propia usan el material global.',
      },
      intel: {
        question: '¿Puedo usarlo en un Mac Intel?',
        answer: 'Puede existir una compilación para Intel, pero no se garantiza la compatibilidad. La configuración compatible actual es Apple Silicon.',
      },
      storage: {
        question: '¿Dónde guarda zisla sus datos?',
        answer: 'Los datos locales están en ~/Library/Application Support/zisla/. Las estadísticas de escritura se guardan aparte en ~/Library/Application Support/zisla/typing-stats.sqlite3. Las notas rápidas usan la app Notas del sistema. Ajustes → Ubicación de guardado ofrece carpetas independientes para descargas, herramientas PDF e imagen, capturas, grabaciones, acciones rápidas y resúmenes diarios. La actualización conserva las ubicaciones elegidas y luego permite cambiar cada carpeta por separado. Restaura todas las carpetas de guardado predeterminadas con una sola acción.',
      },
    },
  },
  developers: {
    eyebrow: 'CÓDIGO ABIERTO POR DEFECTO',
    title: 'Recursos para desarrolladores.',
    lede: 'Con licencia PolyForm Noncommercial 1.0.0: solo uso no comercial, tal cual o compilado desde el código fuente.',
    docs: {
      macos: { title: 'Guía de desarrollo para macOS', description: 'Funciones, compilación, pruebas y registro CPU/CPI, memoria, red, disco e hilos en JSONL para depuración/versión oficial' },
      architecture: { title: 'Arquitectura y rendimiento', description: 'Activación superior, ventanas y diseño de rendimiento' },
      cli: { title: 'Integración CLI', description: 'Comandos y campos de zislactl' },
      releasing: { title: 'Firma y publicación', description: 'Firma, notarización y proceso de publicación' },
      contributing: { title: 'Guía de contribución', description: 'Entorno, ramas, commits y requisitos de pull request' },
    },
    quickStartMono: 'INICIO RÁPIDO / CÓDIGO FUENTE',
    quickStartHeading: 'Ejecútalo desde el código o conecta tus propias tareas.',
    copyRunCommandAriaLabel: 'Copiar el comando para ejecutar desde el código fuente',
    githubRepoLabel: 'Repositorio de GitHub',
    giteeRepoLabel: 'Repositorio de Gitee',
    checksumLabel: 'SHA-256',
    performancePoints: [
      'Admite varias pantallas, Spaces y apps normales a pantalla completa; expandirse nunca activa la app ni roba el foco',
      "Usa un fondo opaco cuando está activado Reducir transparencia",
      'Liquid Glass en macOS 26+, con retorno automático a materiales nativos en macOS 14 y 15',
    ],
  },
  film: {
    title: "Vídeo de presentación",
    videoAriaLabel: "Vídeo de presentación de zisla",
    openVideoLabel: "Abrir el vídeo",
    playbackError: "No se puede reproducir el vídeo.",
    musicLabel: "Música",
    excerptLabel: "Fragmento",
  },
  footer: {
    brandHomeAriaLabel: 'Volver al inicio de zisla',
    previewChannelLabel: 'Canal Preview',
    tagline: 'Código abierto, nativo y bajo tu control.',
  },
  pageLoadError: { message: "No se pudo cargar esta página. Vuelve a cargarla para intentarlo de nuevo.", reloadLabel: "Recargar" },
  common: {
    copyCommandTitle: 'Copiar comando',
    copiedAriaLabel: 'Copiado',
  },
  toast: {
    runCommandCopied: 'Comando para ejecutar desde el código copiado',
    zislactlCopied: 'Comando zislactl copiado',
    brewCommandCopied: 'Comando de instalación de Homebrew copiado',
  },
});
