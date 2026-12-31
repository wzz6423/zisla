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
        clicks: ClickWords(
            before: ["click on the", "click the", "click on", "click", "tap on the", "tap the", "tap on", "tap"],
            kinds: ["button", "link", "tab"]
        ),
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
            // Many go on harmlessly: "Check out our blog", "Block quote",
            // "Merge cells". Names that often only open a sheet or an editor
            // ("Reply All", "Share", "Archive") are left out.
            controls: WordList(
                exact: [
                    "check out", "merge", "block", "restart", "shut down", "revoke", "terminate", "deactivate",
                    "subscribe", "unsubscribe", "donate", "deploy", "wipe", "book", "reserve",
                ],
                openings: [
                    "merge pull request", "squash and merge", "rebase and merge", "merge when ready", "force push",
                    "deploy to", "deploy now", "redeploy", "roll back", "promote to production",
                    "move to bin", "empty bin", "clear history", "clear all", "clear data", "wipe",
                    "close account", "close my account", "deactivate account", "terminate",
                    "cancel subscription", "cancel my subscription", "cancel membership", "cancel plan",
                    "cancel booking", "cancel reservation", "end subscription",
                    "shut down", "restart now", "restart computer", "revoke",
                    "subscribe now", "subscribe and", "unsubscribe", "donate", "upgrade plan", "upgrade now",
                    "book now", "reserve now", "rent now", "place bid", "start free trial", "start trial",
                    "block user", "block contact", "block caller", "block sender", "block this", "block and report",
                ]
            ),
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
            terminalApps: WordList(
                exact: ["ghostty", "wezterm", "hyper", "tabby", "rio"],
                parts: ["terminal", "iterm", "warp", "kitty", "alacritty"]
            )
        )
    )
}
