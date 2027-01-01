extension Language {
    /// Words stand apart, but a verb changes its ending between a request and
    /// a button ("elimina", "Eliminar") and takes a pronoun at its end
    /// ("elimínalo"). So most are `words`, in each form people use, and only
    /// the forms with a pronoun are `parts`.
    ///
    /// macOS words its buttons one way in Spain and another in Latin America
    /// ("Papelera", "Basurero"; "Por omisión", "Predeterminado"): both are
    /// here. So is what people type without the accent ("envia", "sesion").
    static let spanish = Language(
        code: "es",
        attachesEndings: true,
        // Not "bueno": it is also a hesitation. "Adelante" is "go ahead": an
        // answer is only read while a question waits for one.
        answers: AnswerWords(
            yes: [
                "sí", "si", "claro", "vale", "dale", "okey", "adelante", "correcto", "exacto", "confirmo", "confirmado",
                "afirmativo", "hazlo",
            ],
            no: ["nop", "nel", "negativo", "cancela", "cancelar", "cancélalo", "cancelalo"],
            stop: spanishStops
        ),
        // The verb comes first, as in English: Grammar.swift. macOS knows the
        // names its apps have in Spain; these are the ones that differ in
        // Latin America, and what people call the rest.
        apps: AppRequestWords(
            kinds: [],
            nicknames: [
                "clima": "weather", "encontrar": "find my", "editor de texto": "textedit",
                "configuración del sistema": "system settings", "configuracion del sistema": "system settings",
                "configuración": "system settings", "configuracion": "system settings", "ajustes": "system settings",
                "preferencias del sistema": "system settings", "preferencias": "system settings",
                "correo": "mail", "navegador": "safari",
            ]
        ),
        clicks: ClickWords(
            before: CommandWords.each(
                ["haz clic", "haz click", "hacer clic", "haga clic", "da clic", "dar clic", "clic", "click", "clica", "cliquea", "pincha"],
                ["en el", "en la", "en", "sobre", ""]
            ),
            kinds: ["botón", "boton", "enlace", "pestaña"]
        ),
        safety: SafetyWords(
            acts: [
                // "Borradores" are drafts and "Eliminados" is a folder: whole
                // words. Not "quite", which is an English word.
                .delete: WordList(
                    words: [
                        "eliminar", "elimina", "elimine", "eliminen", "eliminá", "elimines",
                        "borrar", "borra", "borre", "borren", "borrá", "borres", "suprimir", "suprime",
                        "quitar", "quita", "descartar", "descarta", "descarte",
                        "sobrescribir", "sobrescribe", "sobreescribir", "sobreescribe",
                        "vaciar papelera", "vaciar la papelera", "vacía la papelera", "vacia la papelera",
                        "vaciar basurero", "vaciar el basurero", "vacía el basurero", "vacia el basurero",
                    ],
                    parts: ["elimínal", "eliminal", "eliminarl", "bórral", "borral", "borrarl", "quítal", "quital", "quitarl"]
                ),
                .uninstall: WordList(
                    words: ["desinstalar", "desinstala", "desinstale", "desinstalen", "desinstalá"],
                    parts: ["desinstálal", "desinstalal", "desinstalarl"]
                ),
                // "Formato" is the Format menu, and "Restaurar" brings back,
                // but in Latin America it also resets the settings.
                .reset: WordList(words: [
                    "restablecer", "restablece", "restablezca", "reestablecer", "resetear", "resetea",
                    "formatear", "formatea", "formatee",
                    "restaurar configuración", "restaurar configuracion",
                    "restaurar la configuración", "restaurar la configuracion",
                ]),
                // "Enviados" is a mailbox and "envío" the shipping. Not
                // "mandal": a mandala is a drawing.
                .send: WordList(
                    words: [
                        "enviar", "envía", "envia", "envíe", "envie", "envíen", "envien", "enviá",
                        "mandar", "manda", "mandá", "mandalo",
                    ],
                    parts: [
                        "envíal", "envial", "enviarl", "envías", "enviasel", "enviárs", "enviars",
                        "mándal", "mándas", "mandarl", "mandárs", "mandars",
                    ]
                ),
                // "Publicaciones" are what is already there.
                .publish: WordList(
                    words: ["publicar", "publica", "publique", "publiquen", "publicá", "postear", "postea", "entregar"],
                    parts: ["publícal", "publical", "publicarl"]
                ),
                // Not "ordenar" or "pedir" alone: "Ordenar por" sorts and
                // "pedir" asks. "Compras" and "Pedidos" are lists, and a
                // "transferencia de archivos" moves no money.
                .pay: WordList(
                    exact: ["transferencia", "nueva transferencia", "transferencia bancaria"],
                    words: [
                        "pagar", "paga", "pague", "paguen", "pagá", "comprar", "compra", "compre", "compren", "comprá",
                        "realizar pedido", "realizar el pedido", "hacer pedido", "hacer el pedido", "tramitar pedido",
                        "finalizar compra", "finalizar pedido", "completar compra", "pedir ahora", "ordenar ahora",
                        "proceder al pago", "transferir", "transfiere", "transfiera",
                        "hacer transferencia", "hacer una transferencia", "hacer la transferencia", "haz una transferencia", "haz la transferencia",
                        "realizar transferencia", "realizar una transferencia", "realizar la transferencia",
                        "realiza una transferencia", "realiza la transferencia",
                    ],
                    parts: ["págal", "pagal", "pagarl", "cómpral", "compral", "comprarl", "transferirl"]
                ),
                // Not "aceptar": it is the OK button.
                .agree: WordList(words: ["confirmar", "confirma", "confirme"]),
                // "Salir de pantalla completa" leaves nothing behind.
                .quit: WordList(
                    words: ["forzar salida"],
                    parts: ["salir"],
                    except: ["salir de pantalla completa", "salir de la pantalla completa", "salir del modo"]
                ),
                .signOut: WordList(words: [
                    "cerrar sesión", "cerrar sesion", "cerrar la sesión", "cerrar la sesion",
                    "cierra sesión", "cierra sesion", "cierra la sesión", "cierra la sesion", "desconectarse",
                ]),
            ],
            controls: spanishControls,
            // "Papelera" in Spain, "Basurero" in Latin America.
            trash: WordList(parts: ["papelera", "basurero"]),
            changes: [
                // "Por omisión" in Spain, "Predeterminado" in Latin America.
                .defaultApp: WordList(words: [
                    "predeterminado", "predeterminada", "predeterminar", "por omisión", "por omision", "por defecto",
                ]),
                .permission: WordList(words: ["permitir", "autorizar", "conceder", "otorgar"]),
                .install: WordList(words: ["instalar"]),
            ],
            asksForChange: [
                .defaultApp: WordList(words: [
                    "predeterminado", "predeterminada", "predeterminar", "por omisión", "por omision", "por defecto",
                ]),
                .permission: WordList(words: [
                    "permitir", "permite", "permita", "autorizar", "autoriza", "conceder", "concede", "otorgar", "otorga",
                    "aceptar", "acepta", "aprobar", "aprueba", "permiso", "permisos", "acceso",
                ]),
                .install: WordList(words: [
                    "instalar", "instala", "instale", "reinstalar", "reinstala", "actualizar", "actualiza", "actualice",
                ]),
            ],
            // "No permitir", "Ahora no". Not "no" alone: it starts English labels too.
            refuses: WordList(
                first: ["nunca", "denegar", "rechazar"],
                words: [
                    "no permitir", "no autorizar", "no conceder", "no otorgar", "no instalar", "no usar",
                    "ahora no", "más tarde", "mas tarde",
                ]
            ),
            useApp: UseApp(before: ["usar", "utilizar"], asked: WordList(words: ["usar", "usa", "utilizar", "utiliza"])),
            dialogRisks: WordList(words: [
                "eliminar", "elimina", "eliminan", "eliminará", "eliminarán", "eliminarse",
                "borrar", "borra", "borran", "borrará", "borrarán", "borrarse", "quitar", "quitará",
                "papelera", "basurero", "desinstalar", "desinstalará", "descartar", "descartará", "descartarán",
                "sobrescribir", "sobrescribirá", "reemplazar", "reemplazará", "reemplazarán", "restablecer", "restablecerá",
                "definitivamente", "permanentemente", "permanente",
                "no se puede deshacer", "no se pueden deshacer", "no puede deshacerse", "no se podrá deshacer", "no podrás deshacer",
                "perder", "perderás", "perderá", "perderán", "se pierden",
                "enviar", "enviará", "pagar", "pago", "comprar", "compra", "transferir", "publicar", "publicará",
                "cerrar sesión", "cerrar sesion", "apagar", "reiniciar",
            ]),
            // Not every "cancelar": "Cancelar suscripción" is what such a
            // dialog is about.
            backsOut: WordList(
                exact: [
                    "cancelar", "cerrar", "atrás", "atras", "volver", "ahora no", "más tarde", "mas tarde", "ayuda", "omitir",
                    "más información", "mas informacion", "obtén detalles", "obtener detalles",
                ],
                first: ["no", "nunca", "conservar", "mantener", "guardar", "mostrar"]
            ),
            losesWork: WordList(exact: ["no guardar", "no guardar cambios", "descartar cambios", "eliminar cambios"]),
            // Not "clave" alone: "Palabras clave" are keywords.
            secretFields: WordList(words: ["contraseña", "contrasena", "clave de acceso", "código de acceso", "codigo de acceso"]),
            chatOrMailApps: WordList(parts: ["mensajes", "correo"]),
            // It is called the same.
            terminalApps: WordList(parts: ["terminal"])
        ),
        commands: spanishCommands
    )

    /// The buttons English has in `controls`: "Anular suscripción" in Spain,
    /// "Cancelar suscripción" in Latin America. Not "bloquear", "desactivar"
    /// or "desplegar" alone: they are also Lock, Turn Off and Expand. Only a
    /// person takes an "a": "Bloquear a Ana". "Reservar libro" and "Pedido
    /// anticipado" are Pre-Order in Books.
    private static let spanishControls: WordList = {
        let each = CommandWords.each
        // "Suscripción", "la suscripción", "mi suscripción", "tu suscripción".
        func its(_ article: String, _ nouns: [String]) -> [String] { nouns + each([article, "mi", "tu"], nouns) }
        let subscription = its("la", ["suscripción", "suscripcion", "membresía", "membresia"])
        let unsubscribe = each(["cancelar", "cancela", "anular", "anula"], subscription)
            + ["darse de baja", "darme de baja", "dar de baja", "desuscribirse", "desuscribirme"]
        let subscribe = ["suscribirse", "suscribirme", "suscríbete", "suscribete", "suscribite"]
        let trial = each(["prueba", "la prueba", "mi prueba", "tu prueba"], ["gratis", "gratuita"])
            + its("el", ["periodo de prueba", "período de prueba"])
        let computer = ["equipo", "el equipo", "mac", "el mac", "la mac", "ordenador", "el ordenador", "computadora", "la computadora"]
        return WordList(
            exact: unsubscribe + subscribe + [
                "fusionar", "combinar", "reiniciar", "apagar", "revocar", "donar", "implementar", "reservar", "pujar",
                "pedido anticipado", "pedir libro",
            ],
            openings: unsubscribe
                + each(["finalizar"], subscription)
                + each(["cancelar", "cancela", "anular", "anula"],
                       its("la", ["reserva", "reservación", "reservacion"]) + its("el", ["plan", "pedido"]))
                + each(["cerrar", "cancelar", "desactivar"], its("la", ["cuenta"]))
                + each(["mejorar", "mejora", "actualizar", "actualiza"], its("el", ["plan"]))
                + each(subscribe, ["ahora", "y", "e"])
                + each(["iniciar", "inicia", "empezar", "empieza", "comenzar", "comienza"], trial)
                + each(["bloquear"], [
                    "a", "al", "contacto", "este contacto", "persona", "esta persona", "remitente", "este remitente",
                    "usuario", "este usuario", "número", "este número", "y reportar", "y denunciar", "e informar",
                ])
                + each(["reiniciar", "apagar"], ["ahora"] + computer)
                + each(["limpiar"], ["historial", "el historial", "todo", "datos", "los datos"])
                + each(["reservar", "reserva", "alquilar", "alquila", "rentar", "renta", "pujar"], ["ahora"])
                + each(["implementar", "desplegar"], ["ahora", "en producción", "a producción"])
                + ["revocar", "donar", "dona ahora", "hacer una donación", "haz una donación", "reservar libro", "reservar el libro"]
        )
    }()

    /// "Para", "ya para", "detente, por favor", "no, espera". A "no" before one
    /// of these is a comma away from it: the opposite is "no pares". Before
    /// "cancelar" it is not: "no cancelar" asks to go on.
    private static let spanishStops: Set<String> = {
        let orders = [
            "para", "detente", "detén", "deten", "cancela", "espera", "espérate", "esperate", "basta", "alto",
            "déjalo", "dejalo", "olvídalo", "olvidalo",
        ]
        let said = ["", "no ", "ya "].flatMap { before in
            orders.flatMap { order in ["", " ya", " por favor", " eso"].map { before + order + $0 } }
        }
        let others = [
            "parar", "detener", "cancelar", "cancélalo", "cancelalo", "alto ahí", "alto ahi", "un momento",
            "espera un momento", "no importa",
        ]
        return Set((said + others).map(AppIndex.joined))
    }()

    /// Commands as they are said in Spanish, each list under the English that
    /// Grammar.swift reads. What is not here goes to the model as it was said.
    private static let spanishCommands: CommandWords = {
        let each = CommandWords.each
        let open = ["abre", "abrir", "abra", "ábreme", "abreme", "inicia", "iniciar", "lanza", "lanzar"]
        let close = ["cierra", "cerrar", "cierre"]
        // "Abre la app de Notas", "cierra el navegador".
        let articles = [
            "", "el", "la", "los", "las", "la app", "la app de", "la aplicación", "la aplicación de",
            "la aplicacion", "la aplicacion de", "el programa",
        ]
        let press = ["presiona", "presionar", "pulsa", "pulsar", "oprime", "oprimir", "aprieta", "apretar"]
        // "Pulsa Intro", "pulsa la tecla Intro".
        func keys(_ names: [String]) -> [String] { each(press, names + names.map { "la tecla " + $0 }) }
        let search = ["busca", "buscar", "búscame", "buscame"]
        let find = ["encuentra", "encontrar"]
        let thisPage = ["en esta página", "en esta pagina", "en la página", "en la pagina"]
        let starts: [String: [String]] = [
            "open": each(open, articles),
            "open my": each(["abre", "abrir"], ["mi", "mis"]),
            "go to": ["ve a", "ir a", "vete a", "llévame a", "llevame a"],
            "switch to": ["cambia a", "cambiar a", "cámbiate a", "cambiate a", "pasa a"],
            "close": each(close, articles),
            "quit": ["sal de", "salir de", "salte de"],
            // The words after it are typed as they are: see `unchanged`.
            "type": ["escribe", "escribir", "teclea", "teclear"],
            "press": each(press, ["", "la tecla"]),
            "search for": search,
            "search google for": each(search, ["en google"]),
            "search youtube for": each(search, ["en youtube"]),
            "search wikipedia for": each(search, ["en wikipedia"]),
            "find": find + each(search, thisPage),
            "where is": ["dónde está", "donde está", "dónde esta", "donde esta"],
            "point at": ["señala", "senala"],
            "highlight": ["resalta", "resaltar"],
            "underline": ["subraya", "subrayar"],
        ]
        return CommandWords(
            openings: [
                "por favor", "porfa", "porfis", "oye glider", "oye", "hola", "puedes", "podrías", "podrias",
                "me puedes", "me podrías", "me podrias", "quiero", "necesito", "quisiera", "me gustaría", "me gustaria",
                "vamos a", "ayúdame a", "ayudame a",
            ],
            endings: ["por favor", "porfa", "porfis", "gracias", "ahora", "ya"],
            whole: [
                "scroll down": [
                    "baja", "bajar", "baja la página", "baja la pagina", "desplázate hacia abajo", "desplazate hacia abajo",
                    "desplaza hacia abajo", "desplazar hacia abajo", "desplázate abajo", "desplazate abajo", "ve hacia abajo",
                    "hacia abajo",
                ],
                "scroll up": [
                    "sube", "subir", "sube la página", "sube la pagina", "desplázate hacia arriba", "desplazate hacia arriba",
                    "desplaza hacia arriba", "desplazar hacia arriba", "desplázate arriba", "desplazate arriba", "ve hacia arriba",
                    "hacia arriba",
                ],
                "scroll down a bit": ["baja un poco", "baja un poquito"],
                "scroll up a bit": ["sube un poco", "sube un poquito"],
                "scroll down a lot": ["baja mucho", "baja bastante"],
                "scroll up a lot": ["sube mucho", "sube bastante"],
                "scroll down more": ["baja más", "baja mas", "sigue bajando"],
                "scroll up more": ["sube más", "sube mas", "sigue subiendo"],
                "more": ["más", "mas", "un poco más", "un poco mas", "otro poco"],
                "again": ["otra vez", "de nuevo", "repite"],
                "keep going": ["sigue", "sigue así", "sigue asi"],
                "zoom in": ["acerca", "acercar", "aumenta el zoom", "amplía", "amplia", "ampliar", "más grande", "mas grande"],
                "zoom out": [
                    "aleja", "alejar", "reduce el zoom", "más pequeño", "mas pequeño", "más chico", "mas chico",
                ],
                "actual size": ["tamaño real", "tamaño original", "tamaño normal"],
                "next tab": [
                    "siguiente pestaña", "pestaña siguiente", "la siguiente pestaña", "ve a la siguiente pestaña",
                    "cambia a la siguiente pestaña",
                ],
                "previous tab": [
                    "pestaña anterior", "la pestaña anterior", "ve a la pestaña anterior", "cambia a la pestaña anterior",
                ],
                "new tab": [
                    "nueva pestaña", "pestaña nueva", "una pestaña nueva", "abre una pestaña", "abre una pestaña nueva",
                    "abre una nueva pestaña", "abre otra pestaña", "abre nueva pestaña", "abrir una pestaña nueva",
                    "abrir nueva pestaña",
                ],
                "close tab": each(close, ["la pestaña", "esta pestaña", "pestaña"]),
                "new window": [
                    "nueva ventana", "ventana nueva", "una ventana nueva", "abre una ventana", "abre una ventana nueva",
                    "abre una nueva ventana", "abre otra ventana", "abre nueva ventana", "abrir una ventana nueva",
                ],
                "close window": each(close, ["la ventana", "esta ventana", "ventana"]),
                "close the app": each(close + ["sal de", "salir de"], [
                    "la app", "esta app", "la aplicación", "esta aplicación", "la aplicacion", "esta aplicacion",
                ]),
                "quit": ["salir"],
                "back": [
                    "atrás", "atras", "regresa", "regresar", "vuelve", "volver", "vuelve atrás", "vuelve atras",
                    "ve atrás", "ve atras", "página anterior", "pagina anterior",
                ],
                // "Adelante" is what Safari calls it.
                "forward": [
                    "adelante", "avanza", "avanzar", "ve adelante", "página siguiente", "pagina siguiente",
                    "siguiente página", "siguiente pagina",
                ],
                "reload": [
                    "recarga", "recargar", "recarga la página", "recarga la pagina", "recarga esta página", "recargar la página",
                    "actualiza", "actualizar", "actualiza la página", "actualiza la pagina", "actualizar la página",
                    "refresca", "refrescar", "refresca la página",
                ],
                "undo": ["deshacer", "deshaz", "deshazlo", "deshaz eso", "deshacer eso"],
                "redo": ["rehacer", "rehaz", "rehazlo", "rehaz eso"],
                "copy": ["copiar", "copia", "copia esto", "copia eso", "cópialo", "copialo", "copia la selección", "copia la seleccion"],
                "paste": ["pegar", "pega", "pégalo", "pegalo", "pega eso", "pega aquí", "pega aqui"],
                "cut": ["cortar", "corta", "córtalo", "cortalo", "corta esto", "corta eso"],
                "select all": ["seleccionar todo", "selecciona todo", "selecciónalo todo", "seleccionalo todo"],
                "save": ["guardar", "guarda", "guárdalo", "guardalo", "guarda esto", "guarda el archivo", "guardar el archivo"],
                "print": ["imprimir", "imprime", "imprímelo", "imprimelo", "imprime esto", "imprime la página", "imprime la pagina"],
                "find": search + each(search, thisPage),
                // A key by its Spanish name; one named as in English ("Escape") is under "press".
                "press return": keys(["intro", "retorno"]),
                "press space": keys(["espacio", "la barra espaciadora", "barra espaciadora"]),
                "press tab": keys(["tabulador"]),
                "press delete": keys(["borrar", "retroceso", "suprimir"]),
                "press up": keys(["arriba", "flecha arriba", "la flecha arriba"]),
                "press down": keys(["abajo", "flecha abajo", "la flecha abajo"]),
                "press left": keys(["izquierda", "flecha izquierda", "la flecha izquierda"]),
                "press right": keys(["derecha", "flecha derecha", "la flecha derecha"]),
            ],
            starts: starts,
            around: [
                (english: (start: "find", end: "on this page"), starts: search + find, ends: thisPage),
                (english: (start: "search for", end: "on google"), starts: search, ends: ["en google"]),
                (english: (start: "search for", end: "on youtube"), starts: search, ends: ["en youtube"]),
                (english: (start: "search for", end: "on wikipedia"), starts: search, ends: ["en wikipedia"]),
                (english: (start: "search for", end: "on github"), starts: search, ends: ["en github"]),
                (english: (start: "search for", end: "on the web"), starts: search, ends: ["en la web", "en internet", "en línea", "en linea"]),
            ],
            // "Escribe en la barra" names a field, and "escribe un correo a
            // Ana" asks for a mail, not for those words: the model reads both.
            // So does "escribe algo gracioso": it is "write" as well as "type".
            // "Inicia sesión" opens no app, and "cierra todo" quits none.
            unchanged: each(["escribe", "escribir", "teclea", "teclear"], [
                "en", "dentro de", "un", "una", "el", "la", "los", "las", "a", "al", "le", "sobre",
                "algo", "unos", "unas", "que", "mi", "mis", "tu", "tus", "su", "sus", "otro", "otra", "otros", "otras",
            ]) + each(["inicia", "iniciar"] + close, ["sesión", "sesion", "la sesión", "la sesion"])
                + each(close, ["todo", "todos", "todas"]),
            fields: [
                "campo", "cuadro", "casilla", "caja", "barra", "buscador", "url", "dirección", "direccion",
                "búsqueda", "busqueda",
            ],
            joiners: ["y", "e", "luego", "después", "despues"]
        )
    }()
}
