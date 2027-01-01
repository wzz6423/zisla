extension Language {
    /// Words stand apart, but a verb changes its ending between a request and a
    /// button ("supprime", "Supprimer"). A pronoun after it is a word of its own
    /// ("supprime-le"), so whole `words` are enough, in each form people use.
    ///
    /// Buttons are worded as macOS words them ("Fermer la session" is Log Out,
    /// "Annuler les modifications" is Discard Changes), and as other apps do.
    /// What people type without the accent ("reinitialise") counts too.
    static let french = Language(
        code: "fr",
        attachesEndings: true,
        // Not "bon" or "bien": they are also hesitations.
        answers: AnswerWords(
            yes: ["oui", "ouais", "ouaip", "exactement", "absolument", "affirmatif", "confirme", "confirmé", "valide"],
            no: ["non", "nan", "négatif", "negatif", "annule", "annuler", "annulez"],
            stop: frenchStops
        ),
        // The verb comes first, as in English: Grammar.swift. macOS knows what
        // its apps are called; these are what people call them.
        apps: AppRequestWords(
            kinds: [],
            nicknames: [
                "réglages": "system settings", "reglages": "system settings", "reglages systeme": "system settings",
                "paramètres": "system settings", "parametres": "system settings",
                "préférences système": "system settings", "preferences systeme": "system settings",
                // Not "agenda": it is an English word.
                "courrier": "mail", "navigateur": "safari", "calculette": "calculator", "meteo": "weather",
            ]
        ),
        clicks: ClickWords(
            before: CommandWords.each(
                ["clique", "cliquez", "cliquer", "clic", "fais un clic", "faites un clic"], ["sur le", "sur la", "sur", ""]
            ),
            kinds: ["bouton", "lien", "onglet"]
        ),
        pointing: PointWords(
            before: CommandWords.each(
                ["montre-moi", "montre moi", "montrez-moi", "montrez moi"],
                ["le bouton", "mon", "ma", "mes", "le", "la", "les"]
            ),
            endings: ["s'il te plaît", "s'il te plait", "s'il vous plaît", "s'il vous plait", "stp", "merci"],
            joiners: ["et", "puis", "ensuite", "then", "and"]
        ),
        safety: SafetyWords(
            acts: [
                // "Supprimés récemment" is a folder: whole words. Not
                // "retire" alone: it is an English word.
                .delete: WordList(
                    words: [
                        "supprimer", "supprime", "supprimes", "supprimez", "supprimons", "suppr",
                        "effacer", "efface", "effaces", "effacez", "effaçons",
                        "éliminer", "eliminer", "élimine", "elimine", "élimines", "éliminez", "enlever", "enlève", "enleve", "enlèves", "enlevez",
                        "retirer", "retirez", "jetez", "écraser", "ecraser", "écrase", "ecrase", "écrasez",
                        "vider la corbeille", "vide la corbeille", "videz la corbeille", "vider corbeille",
                        "à la corbeille", "a la corbeille", "vers la corbeille", "à la poubelle", "a la poubelle",
                    ] + CommandWords.each(["retire"], objects) + changesLost,
                    // To throw away, not a glance ("jeter un œil") or a
                    // longer word; into the Trash, not what is in it.
                    parts: ["jeter", "jette", "dans la corbeille"],
                    except: [
                        "projeter", "projette", "rejeter", "rejette", "jeter un œil", "jeter un oeil", "jeter un coup d", "jette un œil",
                        "jette un oeil", "jette un coup d", "y a dans la corbeille", "va dans la corbeille", "regarde dans la corbeille",
                    ]
                ),
                .uninstall: WordList(words: [
                    "désinstaller", "desinstaller", "désinstalle", "desinstalle", "désinstalles", "désinstallez", "desinstallez",
                ]),
                // "Rétablir" alone is Redo or Revert, "Restaurer" brings back.
                .reset: WordList(words: [
                    "réinitialiser", "reinitialiser", "réinitialise", "reinitialise", "réinitialises", "réinitialisez", "reinitialisez",
                    "formater", "formate", "formatez", "remettre à zéro", "remettre a zero", "remets à zéro", "remets a zero",
                    "à zéro", "remise a zero", "paramètres d usine", "réglages d usine",
                    "rétablir les valeurs par défaut", "retablir les valeurs par defaut",
                    "rétablir les réglages par défaut", "retablir les reglages par defaut",
                ]),
                // "Envoyés" is a mailbox, "Annuler l'envoi" takes it back.
                .send: WordList(words: [
                    "envoyer", "envoie", "envoies", "envoyez", "envoyons", "expédier", "expedier", "expédie", "expedie", "expédiez",
                    "poursuivre l envoi",
                ]),
                // Not "poster" or "poste" alone: an English word, and a job.
                .publish: WordList(
                    words: ["publier", "publie", "publies", "publiez", "publions", "soumettre", "soumets", "soumettez"]
                        + CommandWords.each(["poster", "poste", "postez"], objects)
                ),
                // "Commandes" and "Achats" are lists and "commande" is a noun.
                // "Transférer" forwards a mail and "Régler" adjusts: only
                // with what makes them about money. "Payer" is an English
                // noun too, but as a button it is too common to leave out.
                .pay: WordList(
                    exact: ["virement", "nouveau virement", "virement bancaire", "régler", "régler maintenant"],
                    first: ["commander", "commandez", "précommander", "precommander", "paie"],
                    words: [
                        "payer", "paye", "payes", "payez", "payons", "tu paies", "acheter", "achète", "achete", "achètes", "achetez",
                        "je commande", "tu commandes", "passer au paiement", "procéder au paiement", "proceder au paiement",
                        "réserver", "reserver", "réservez", "régler le solde", "faire un don", "fais un don",
                        "transférer de l argent", "transfère de l argent",
                    ] + CommandWords.each(["commander", "commande", "réserve", "reserve", "paie"], objects + ["des", "deux", "trois"])
                        + CommandWords.each(["passer", "passe", "passez"], ["commande"])
                        + CommandWords.each(
                            ["passer", "passe", "passez", "finaliser", "finalise", "finalisez", "régler", "règle", "regle", "réglez", "annuler", "annule", "annulez"],
                            ["la commande", "ma commande", "votre commande", "une commande", "cette commande"]
                        )
                        + CommandWords.each(["régler", "règle", "regle", "réglez"], ["la facture", "ma facture", "votre facture", "cette facture", "l addition"])
                        + CommandWords.each(["finaliser", "finalise", "finalisez"], ["l achat", "mon achat", "votre achat"])
                        + CommandWords.each(["faire", "fais", "effectuer", "effectue"], ["un virement", "le virement"])
                ),
                // Not "accepter": it is about cookies. "Une adresse valide" is
                // a valid one, so the short form needs what it is about.
                // "Validez" is Spanish for validity: the same.
                .agree: WordList(
                    exact: ["valide", "validez"],
                    words: [
                        "confirmer", "confirme", "confirmez", "valider", "résilier", "resilier", "résilie", "resilie", "résiliez",
                        "désabonner", "desabonner", "désabonne", "desabonne", "désabonnez", "désinscrire", "desinscrire", "désinscris",
                    ] + CommandWords.each(["valide", "validez"], objects)
                        + CommandWords.each(["annuler", "annule", "annulez"], ["l abonnement", "mon abonnement", "votre abonnement", "cet abonnement"])
                ),
                // Leaving a mode or full screen leaves nothing behind.
                .quit: WordList(
                    parts: ["quitte"],
                    except: [
                        "quitter le mode", "quitte le mode", "quitter le plein écran", "quitter le plein ecran",
                        "quitte le plein écran", "quitte le plein ecran",
                        "acquitte",
                    ]
                ),
                // "Déconnecter" with an object may be a headset or a drive.
                .signOut: WordList(
                    exact: ["déconnecter", "deconnecter", "déconnecte", "deconnecte"],
                    words: [
                        "fermer la session", "ferme la session", "fermez la session", "fermer ma session", "ferme ma session",
                        "se déconnecter", "se deconnecter", "me déconnecter", "me deconnecter", "déconnecte moi", "deconnecte moi",
                        "déconnexion", "deconnexion", "déconnecte toi", "deconnecte toi", "déconnectez vous",
                    ] + CommandWords.each(["déconnecter", "déconnecte"], ["le compte", "mon compte", "ce compte", "votre compte"])
                ),
            ],
            controls: WordList(words: ["éteindre", "redémarrer"]),
            trash: WordList(parts: ["corbeille"]),
            changes: [
                .defaultApp: WordList(words: ["par défaut", "par defaut"]),
                .permission: WordList(words: ["autoriser", "permettre", "accorder"]),
                // Not anywhere: "Download the installer" is English.
                .install: WordList(first: ["installer"], words: ["et installer", "tout installer"]),
            ],
            asksForChange: [
                .defaultApp: WordList(words: ["par défaut", "par defaut"]),
                .permission: WordList(words: [
                    "autoriser", "autorise", "autorisez", "permettre", "permets", "permettez", "accorder", "accorde", "accordez",
                    "accepter", "accepte", "acceptez", "approuver", "approuve", "autorisation", "autorisations", "accès", "acces",
                ]),
                .install: WordList(words: [
                    "installer", "installe", "installez", "réinstaller", "reinstaller", "réinstalle", "reinstalle",
                    "mettre à jour", "mettre a jour", "mets à jour", "mets a jour", "mise à jour", "mise a jour", "mises à jour",
                ]),
            ],
            // "Ne pas autoriser", "Plus tard" (Not Now).
            // Not "non" as a first word: "Non-refundable" is English.
            refuses: WordList(
                exact: ["non"],
                first: ["ne", "jamais", "refuser", "interdire"],
                words: ["plus tard", "pas maintenant", "non merci"]
            ),
            useApp: UseApp(before: ["utiliser"], asked: WordList(words: ["utiliser", "utilise", "utilisez"])),
            dialogRisks: WordList(words: [
                "supprimer", "supprime", "supprimé", "supprimée", "supprimés", "supprimées", "supprimera", "suppression",
                "effacer", "efface", "effacé", "effacée", "effacés", "effacées", "effacera", "effacement", "éliminer", "éliminera",
                "retirer", "retiré", "retirée", "retirés", "retirées", "retirera", "enlever", "enlevé", "enlevée", "enlevés", "enlevées",
                "corbeille", "désinstaller", "désinstallé", "désinstallée", "désinstallés", "désinstallées", "désinstallera", "abandonner", "écraser", "écrasé", "écrasée", "écrasés", "écrasées",
                "remplacer", "remplacé", "remplacée", "remplacés", "remplacées", "remplacera", "réinitialiser", "réinitialisé", "réinitialisée",
                "réinitialisés", "réinitialisées", "réinitialisera", "réinitialisation",
                "définitivement", "définitif", "définitive", "permanente", "irréversible", "irréversibles",
                "impossible d annuler", "ne pouvez pas annuler", "ne pourrez pas annuler", "ne peut pas être annulé",
                "ne peut pas être annulée", "ne peut être annulée", "ne pourra pas être annulée",
                "pas être récupéré", "pas être récupérée", "pas être récupérés", "pas être récupérées",
                "perdre", "perdrez", "perdu", "perdue", "perdus", "perdues",
                "envoyer", "payer", "paiement", "acheter", "achat", "virement", "publier", "soumettre", "résilier", "résilié", "résiliée",
                // Not "envoyé" alone: "Le message a été envoyé" is done.
                "sera envoyé", "sera envoyée", "seront envoyés", "seront envoyées",
                "sera publié", "sera publiée", "seront publiés", "seront publiées",
                "fermer la session", "déconnecter", "déconnexion", "sera déconnecté", "serez déconnecté", "serez déconnectée",
                "éteindre", "redémarrer",
            ] + changesLost),
            // Not every "annuler": "Annuler l'abonnement" is what such a dialog
            // is about, and "Annuler les modifications" loses them.
            backsOut: WordList(
                exact: [
                    "annuler", "non", "non merci", "fermer", "retour", "plus tard", "pas maintenant", "aide", "passer", "en savoir plus", "plus d infos",
                ],
                first: ["ne", "jamais", "conserver", "garder", "enregistrer", "sauvegarder", "afficher"]
            ),
            losesWork: WordList(words: ["ne pas enregistrer", "ne pas sauvegarder", "ne pas conserver"] + changesLost),
            secretFields: WordList(words: [
                "mot de passe", "code d accès", "code d acces", "code secret", "code confidentiel", "code pin",
                "code de vérification", "code de verification",
            ]),
            // "Messages" is called the same.
            chatOrMailApps: WordList(parts: ["courrier", "messagerie"]),
            terminalApps: WordList(parts: ["terminal"])
        )
    )

    /// What follows a verb that is a noun, or a word of another language, when
    /// it stands alone: "poste-le", "commande une pizza".
    private static let objects = [
        "le", "la", "les", "l", "un", "une", "ce", "cet", "cette", "ces", "ça", "ca", "mon", "ma", "mes", "votre", "vos", "moi", "nous",
        "tout",
    ]

    /// Discard Changes, which starts like a mere "Annuler".
    private static let changesLost = CommandWords.each(
        ["annuler", "annule", "annulez", "éliminer", "ignorer", "ignore", "abandonner", "abandonne"],
        ["les modifications", "mes modifications", "vos modifications", "les changements", "mes changements", "vos changements"]
    )

    /// "Arrête", "non, attends", "annule ça, s'il te plaît". Only the whole
    /// phrase: "arrête la musique" and "annule l'envoi" ask for something.
    private static let frenchStops: Set<String> = {
        let orders = [
            "stop", "arrête", "arrete", "arrêtez", "arretez", "annule", "annulez", "attends", "attendez",
            "laisse tomber", "laissez tomber", "oublie", "oubliez",
        ]
        let polite = ["", " stp", " s il te plaît", " s il te plait", " s il vous plaît", " s il vous plait"]
        let after = ["", " ça", " ca", " tout", " maintenant", " tout de suite"].flatMap { what in polite.map { what + $0 } }
        let said = ["", "non "].flatMap { before in
            orders.flatMap { order in after.map { before + order + $0 } }
        }
        let others = [
            "arrêter", "arreter", "annuler", "ça suffit", "ca suffit", "un instant", "un moment", "une seconde",
            "attends un instant", "attends un moment", "attends une seconde", "attendez un instant",
            "peu importe", "tant pis",
        ]
        return Set((said + others).map(AppIndex.joined))
    }()
}
