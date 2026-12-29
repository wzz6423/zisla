extension Language {
    static let english = Language(
        code: "en",
        attachesEndings: false,
        answers: AnswerWords(
            yes: ["yes", "yeah", "yep", "yup", "ok", "okay", "sure", "confirm", "confirmed", "approve", "approved", "correct"],
            no: ["no", "nope", "nah"]
        ),
        // The verbs come first: Grammar.swift. The other names: AppIndex.aliases.
        apps: AppRequestWords(kinds: ["app", "application", "browser"]),
        safety: SafetyWords(
            acts: [
                .delete: WordList(words: ["delete", "remove", "erase", "empty trash", "discard", "overwrite"]),
                .uninstall: WordList(words: ["uninstall"]),
                .reset: WordList(words: ["reset", "format"]),
                .send: WordList(words: ["send"]),
                .publish: WordList(words: ["submit", "publish", "post"]),
                .pay: WordList(words: ["pay", "buy", "purchase", "order", "checkout", "transfer"]),
                .agree: WordList(words: ["confirm"]),
                .quit: WordList(words: ["quit"]),
                .signOut: WordList(words: ["sign out", "log out"]),
            ],
            trash: WordList(parts: ["trash"]),
            changes: [
                .defaultApp: WordList(words: ["default"]),
                .permission: WordList(words: ["allow", "grant", "authorize", "authorise", "permit"]),
                .install: WordList(words: ["install"]),
            ],
            asksForChange: [
                .defaultApp: WordList(words: ["default"]),
                .permission: WordList(words: [
                    "allow", "grant", "authorize", "authorise", "permit", "accept", "approve", "permission", "access",
                ]),
                .install: WordList(words: ["install", "reinstall", "update", "upgrade"]),
            ],
            refuses: WordList(first: ["don", "dont", "not", "never", "deny"]),
            useApp: UseApp(before: ["use"], asked: WordList(words: ["use"])),
            dialogRisks: WordList(words: [
                "delete", "deletes", "deleted", "deleting", "remove", "removes", "removed", "removing",
                "erase", "erases", "erased", "erasing", "trash", "bin", "uninstall", "discard", "discarded",
                "overwrite", "overwritten", "replace", "replaced", "replacing", "reset", "permanently",
                "can t undo", "cannot undo", "can t be undone", "cannot be undone", "be lost", "lose",
                "send", "pay", "payment", "purchase", "buy", "transfer", "publish", "submit",
                "sign out", "log out", "shut down", "restart",
            ]),
            backsOut: WordList(exact: ["close"], first: [
                "cancel", "no", "don", "dont", "not", "never", "keep", "back",
                "dismiss", "later", "save", "help", "learn", "show",
            ]),
            losesWork: WordList(exact: ["don t save", "dont save"]),
            secretFields: WordList(words: ["password", "passcode"]),
            chatOrMailApps: WordList(parts: [
                "mail", "outlook", "messages", "teams", "slack", "discord", "telegram", "whatsapp", "signal",
            ]),
            terminalApps: WordList(parts: ["terminal", "iterm", "warp", "kitty", "alacritty"])
        )
    )
}
