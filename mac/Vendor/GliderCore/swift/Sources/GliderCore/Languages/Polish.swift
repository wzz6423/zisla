extension Language {
    /// Words stand apart, but a verb changes its ending between a request and a
    /// button ("chcę usunąć", "Usuń"). So most are `words`, in each form people
    /// use. `parts` are stems whose every longer form means the same, or whose
    /// others are in `except`.
    ///
    /// Buttons are worded as macOS words them ("Zachowaj" is Save, "Wyzeruj"
    /// Reset), and as other apps do. What people type without the Polish
    /// letters ("usun", "wyslij") counts too.
    static let polish = Language(
        code: "pl",
        attachesEndings: true,
        // Not "no": in Polish it is a casual yes, in English the opposite.
        answers: AnswerWords(
            yes: [
                "tak", "jasne", "pewnie", "oczywiście", "oczywiscie", "dobrze", "dobra", "okej", "zgoda", "potwierdzam",
                "dokładnie", "dokladnie",
            ],
            no: ["nie", "anuluj", "odmawiam"],
            stop: polishStops
        ),
        // macOS knows what its apps are called; the nicknames are the forms a
        // name takes after "otwórz" and "przejdź do", and what people call the rest.
        apps: AppRequestWords(
            turnOnFirst: ["włącz", "wlacz", "włączyć", "wlaczyc"],
            kinds: [],
            nicknames: [
                "pocztę": "mail", "poczte": "mail", "przeglądarka": "safari", "przeglądarkę": "safari",
                "przegladarka": "safari", "przegladarke": "safari", "ustawienia": "system settings",
                "preferencje systemowe": "system settings", "muzykę": "music", "muzyke": "music",
                "pogodę": "weather", "pogode": "weather", "giełdę": "stocks", "gielda": "stocks", "gielde": "stocks",
                "konsolę": "console", "lupę": "magnifier", "wiadomosci": "messages", "zdjecia": "photos",
                "ksiazki": "books", "slownik": "dictionary", "skroty": "shortcuts", "edytor tekstu": "textedit",
                "monitor aktywnosci": "activity monitor", "narzedzie dyskowe": "disk utility",
                "poczty": "mail", "przeglądarki": "safari", "przegladarki": "safari", "muzyki": "music", "pogody": "weather",
                "ustawień": "system settings", "ustawien": "system settings",
                "ustawień systemowych": "system settings", "ustawien systemowych": "system settings",
                "kalendarza": "calendar", "kalkulatora": "calculator", "notatek": "notes", "zdjęć": "photos", "zdjec": "photos",
                "przypomnień": "reminders", "przypomnien": "reminders",
            ]
        ),
        clicks: ClickWords(
            before: CommandWords.each(["kliknij", "kliknąć", "kliknac", "klik"], ["na", "w", ""]),
            kinds: ["przycisk", "guzik", "link", "zakładkę", "zakladke", "kartę", "karte"]
        ),
        safety: SafetyWords(
            acts: [
                // "Ostatnio usunięte" is a folder: whole words.
                .delete: WordList(
                    // "Odrzuć wszystkie" refuses cookies, "Odrzuć" discards.
                    exact: ["odrzuć", "odrzuc"],
                    words: [
                        "usuń", "usun", "usunąć", "usunac", "skasuj", "skasować", "skasowac", "kasuj", "kasować", "kasowac",
                        "wymaż", "wymaz", "wymazać", "wymazac", "wyrzuć", "wyrzuc", "wyrzucić", "wyrzucic", "wywal", "wywalić", "wywalic",
                        "nadpisz", "nadpisać", "nadpisac", "opróżnij kosz", "oproznij kosz", "opróżnić kosz", "oproznic kosz",
                        "odrzuć zmiany", "odrzuc zmiany", "odrzucić zmiany", "odrzucic zmiany", "odrzuć szkic", "odrzuć wersję roboczą",
                    ]
                ),
                .uninstall: WordList(words: ["odinstaluj", "odinstalować", "odinstalowac"]),
                // "Przywróć" alone is Redo or Revert.
                .reset: WordList(words: [
                    "wyzeruj", "wyzerować", "wyzerowac", "zeruj", "zresetuj", "zresetować", "zresetowac", "resetuj", "resetować", "resetowac",
                    "sformatuj", "sformatować", "sformatowac", "przywróć domyślne", "przywroc domyslne",
                    "przywróć ustawienia domyślne", "przywroc ustawienia domyslne",
                    "przywróć ustawienia fabryczne", "przywroc ustawienia fabryczne",
                ]),
                // "Wysłane" is a mailbox. "Prześlij dalej" only opens a draft.
                .send: WordList(
                    words: ["wyślij", "wyslij", "wysłać", "wyslac"],
                    parts: ["prześlij", "przeslij", "przesłać", "przeslac"],
                    except: ["prześlij dalej", "przeslij dalej", "przesłać dalej", "przeslac dalej"]
                ),
                // "Publikacje" and "Opublikowane" are what is already there.
                .publish: WordList(words: [
                    "opublikuj", "opublikować", "opublikowac", "publikuj", "publikować", "publikowac", "zamieść", "zamiesc", "zamieścić", "zamiescic",
                    "złóż wniosek", "zloz wniosek", "złożyć wniosek", "zlozyc wniosek",
                ]),
                // A shop's last button has to say so: "Zamówienie z obowiązkiem
                // zapłaty", "Kupuję i płacę". "Zamówienia" and "Przelewy" are lists.
                .pay: WordList(
                    exact: ["przelew", "zakup"],
                    words: [
                        "zapłać", "zaplac", "zapłacić", "zaplacic", "płacę", "opłać", "oplac", "opłacić", "oplacic",
                        "wpłać", "wplac", "wypłać", "wyplac", "kup", "kupić", "kupic", "kupuję", "kupuje",
                        "zamów", "zamow", "zamówić", "zamowic", "zamawiam", "z obowiązkiem zapłaty", "z obowiazkiem zaplaty",
                        "złóż zamówienie", "zloz zamowienie", "złożyć zamówienie", "zlozyc zamowienie", "sfinalizuj zakup", "finalizuj zakup",
                        "przejdź do kasy", "przejdz do kasy", "zarezerwuj", "zarezerwować", "zarezerwowac",
                        "przelej", "przelać", "przelac", "wykonaj przelew", "zrób przelew", "zrob przelew", "zleć przelew", "zlec przelew",
                    ]
                ),
                // Not "akceptuję": it is the OK button under a text about cookies.
                .agree: WordList(words: [
                    "potwierdź", "potwierdz", "potwierdzić", "potwierdzic", "potwierdzam", "zatwierdź", "zatwierdz", "zatwierdzić", "zatwierdzic",
                    "anuluj subskrypcję", "anuluj subskrypcje", "anulować subskrypcję", "anulowac subskrypcje",
                    "anuluj zamówienie", "anuluj zamowienie", "anulować zamówienie", "anulowac zamowienie",
                ]),
                // "Zakończ" is also the end of a call or of editing.
                .quit: WordList(
                    parts: ["zakończ", "zakoncz", "wyjdź", "wyjdz"],
                    except: [
                        "zakończon", "zakonczon", "zakończen", "zakonczen", "zakończył", "zakonczyl",
                        "zakończ połączenie", "zakoncz polaczenie", "zakończ rozmowę", "zakoncz rozmowe",
                        "zakończ edycję", "zakoncz edycje", "zakończ edytowanie", "zakoncz edytowanie",
                        "wyjdź z pełnego ekranu", "wyjdz z pelnego ekranu", "wyjdź z trybu", "wyjdz z trybu",
                    ]
                ),
                .signOut: WordList(words: ["wyloguj", "wylogować", "wylogowac"]),
            ],
            // Not a part: "Koszyk" is a shopping cart, "koszt" a cost.
            trash: WordList(words: ["kosz", "kosza", "koszu", "koszem"]),
            changes: [
                .defaultApp: WordList(parts: ["domyśln", "domysln"]),
                .permission: WordList(words: [
                    "pozwól", "pozwol", "pozwalaj", "zezwól", "zezwol", "zezwalaj", "przyznaj", "udziel", "autoryzuj", "upoważnij", "upowaznij",
                ]),
                .install: WordList(words: ["zainstaluj", "instaluj"]),
            ],
            asksForChange: [
                .defaultApp: WordList(parts: ["domyśln", "domysln"]),
                .permission: WordList(
                    words: [
                        "pozwól", "pozwol", "pozwalaj", "pozwolić", "pozwolic", "zezwól", "zezwol", "zezwalaj", "zezwolić", "zezwolic",
                        "przyznaj", "przyznać", "przyznac", "udziel", "udzielić", "udzielic", "autoryzuj", "upoważnij", "upowaznij",
                        "zgódź", "zgodz", "zaakceptuj", "akceptuj", "zatwierdź", "zatwierdz", "dostęp", "dostep", "dostępu", "dostepu",
                    ],
                    parts: ["uprawnie", "pozwoleni"]
                ),
                // Whole words: "odinstaluj" asks for the opposite.
                .install: WordList(
                    words: ["zainstaluj", "zainstalować", "zainstalowac", "instaluj", "przeinstaluj"],
                    parts: ["aktualiz", "uaktualni"]
                ),
            ],
            // "Nie pozwalaj", "Nie teraz".
            refuses: WordList(
                first: ["nie", "nigdy", "odmów", "odmow", "zabroń", "zabron", "odrzuć", "odrzuc"], words: ["później", "pozniej"]
            ),
            useApp: UseApp(
                before: ["użyj", "uzyj", "używaj", "uzywaj"],
                asked: WordList(words: ["użyj", "uzyj", "użyć", "uzyc", "używaj", "uzywaj"])
            ),
            // Prose has every ending ("zostanie usunięty", "Usunięcie…"): stems.
            dialogRisks: WordList(
                words: ["kosz", "kosza", "koszu", "kupić", "kupic", "kupisz", "przelać", "przelac", "stracisz", "stracić", "stracic"],
                parts: [
                    "usuń", "usun", "usuwa", "skasow", "skasuj", "wymaz", "wymaż", "wyrzuc", "wyrzuć", "odinstal", "odrzuc",
                    "nadpis", "zastąp", "zastap", "wyzer", "reset", "trwale", "nieodwracaln", "cofnąć", "cofnac",
                    "utrac", "utrat", "przepad", "wyśl", "wysl", "wysła", "opublik", "płatn", "platn", "zapłac", "zaplac", "zapłać", "zakup", "przelew",
                    "wylogow", "wyloguj", "wyłączyć komputer", "wylaczyc komputer", "uruchomić ponownie", "uruchomic ponownie",
                    "uruchomić komputer ponownie", "ponowne uruchomienie", "ponownego uruchomienia",
                ],
                except: ["bezpłatn", "bezplatn"]
            ),
            // Not every "anuluj": "Anuluj subskrypcję" is what such a dialog is about.
            backsOut: WordList(
                exact: [
                    "anuluj", "zamknij", "wróć", "wroc", "wstecz", "powrót", "powrot", "pomoc", "pomiń", "pomin",
                    "więcej informacji", "wiecej informacji", "dowiedz się więcej", "dowiedz sie wiecej",
                ],
                first: [
                    "nie", "nigdy", "pozostaw", "zostaw", "zachowaj", "zapisz", "pokaż", "pokaz", "później", "pozniej",
                ]
            ),
            losesWork: WordList(exact: [
                "nie zachowuj", "nie zachowuj zmian", "nie zapisuj", "nie zapisuj zmian", "odrzuć zmiany", "odrzuc zmiany",
            ]),
            secretFields: WordList(words: ["haslo", "hasla", "kod dostępu", "kod dostepu"], parts: ["hasł"]),
            chatOrMailApps: WordList(parts: ["wiadomości", "wiadomosci", "poczta"]),
            // It is called the same.
            terminalApps: WordList(parts: ["terminal"])
        ),
        commands: polishCommands
    )

    /// "Przestań", "zatrzymaj to", "nie, poczekaj". The opposite has another
    /// verb ("nie przestawaj"), so a "nie" before these is a comma away. Before
    /// "czekaj" and "anuluj" it is not: "nie anuluj" asks to go on.
    private static let polishStops: Set<String> = {
        let orders = [
            "stop", "przestań", "przestan", "zatrzymaj", "zatrzymaj się", "zatrzymaj sie", "przerwij", "poczekaj", "zaczekaj",
        ]
        let others = [
            "anuluj", "czekaj", "wystarczy", "dość", "dosc", "dosyć", "dosyc", "zostaw", "nieważne", "niewazne", "chwila", "chwileczkę", "chwileczke",
        ]
        let said = orders.flatMap { [$0, "nie " + $0] } + others
        return Set(said.flatMap { order in ["", " to", " już", " juz", " proszę", " prosze"].map { AppIndex.joined(order + $0) } })
    }()

    /// Each phrase, and the way it is typed without the Polish letters.
    private static func typed(_ phrases: [String]) -> [String] {
        let plain: [Character: Character] = [
            "ą": "a", "ć": "c", "ę": "e", "ł": "l", "ń": "n", "ó": "o", "ś": "s", "ź": "z", "ż": "z",
        ]
        return phrases.flatMap { phrase in
            let bare = String(phrase.map { plain[$0] ?? $0 })
            return bare == phrase ? [phrase] : [phrase, bare]
        }
    }

    /// Commands as they are said in Polish, each list under the English that
    /// Grammar.swift reads. What is not here goes to the model as it was said.
    private static let polishCommands: CommandWords = {
        let each = CommandWords.each
        let open = ["otwórz", "otworzyć", "uruchom", "uruchomić", "odpal", "odpalić"]
        let close = ["zamknij", "zamknąć"]
        // "Otwórz mi aplikację Notatki", "otwórz stronę youtube.com".
        let kinds = ["", "aplikację", "apkę", "program"]
        let scroll = ["przewiń", "przewijaj", "przewinąć", "zjedź"]
        let scrollUp = ["przewiń", "przewijaj", "przewinąć"]
        let press = ["naciśnij", "nacisnąć", "wciśnij", "wcisnąć", "przyciśnij"]
        // "Naciśnij spację", "naciśnij klawisz spacja".
        func keys(_ names: [String]) -> [String] { each(press, names + names.map { "klawisz " + $0 }) }
        let search = ["wyszukaj", "wyszukać", "szukaj", "poszukaj", "poszukać"]
        let thisPage = ["na tej stronie", "na stronie"]
        let google = ["w google", "w googlu", "w internecie", "w sieci"]
        let youtube = ["na youtube", "na youtubie", "w youtube"]
        let wikipedia = ["w wikipedii", "na wikipedii"]
        // A tab is "karta", and "zakładka" to many, though that is a bookmark too.
        let whole: [String: [String]] = [
            "scroll down": each(scroll, ["w dół", "niżej", "stronę w dół"]) + ["przewiń", "przewiń stronę", "w dół", "niżej"],
            "scroll up": each(scrollUp, ["w górę", "do góry", "wyżej", "stronę w górę"]) + ["w górę", "do góry", "wyżej"],
            "scroll down a bit": each(["przewiń"], ["trochę", "trochę w dół", "troszkę w dół", "odrobinę w dół", "w dół trochę", "trochę niżej"])
                + ["trochę niżej", "troszkę niżej"],
            "scroll up a bit": each(["przewiń"], ["trochę w górę", "troszkę w górę", "odrobinę w górę", "w górę trochę", "trochę wyżej"])
                + ["trochę wyżej", "troszkę wyżej"],
            "scroll down a lot": each(scroll, ["na dół", "na sam dół", "dużo w dół", "mocno w dół", "dużo niżej"]) + ["na sam dół"],
            "scroll up a lot": each(scrollUp, ["na górę", "na samą górę", "dużo w górę", "mocno w górę", "dużo wyżej"]) + ["na samą górę"],
            "more": ["więcej", "jeszcze", "jeszcze trochę", "przewiń dalej", "przewijaj dalej", "przewiń jeszcze"],
            "again": ["jeszcze raz", "znowu", "ponownie", "powtórz"],
            "zoom in": ["powiększ", "powiększ stronę", "przybliż", "powiększyć"],
            "zoom out": ["pomniejsz", "pomniejsz stronę", "oddal", "pomniejszyć"],
            "actual size": ["rozmiar rzeczywisty", "rzeczywisty rozmiar", "normalny rozmiar", "oryginalny rozmiar"],
            "next tab": [
                "następna karta", "kolejna karta", "następna zakładka", "przejdź do następnej karty", "przejdź do kolejnej karty",
                "przejdź do następnej zakładki", "przełącz na następną kartę", "następną kartę",
            ],
            "previous tab": [
                "poprzednia karta", "poprzednia zakładka", "przejdź do poprzedniej karty", "wróć do poprzedniej karty",
                "przejdź do poprzedniej zakładki", "przełącz na poprzednią kartę", "poprzednią kartę",
            ],
            // Not "dodaj kartę": that is a card to pay with.
            "new tab": each(open, ["kartę", "nową kartę", "kolejną kartę", "jeszcze jedną kartę", "nową zakładkę"])
                + ["nowa karta", "nową kartę", "nowa zakładka", "nową zakładkę"],
            "close tab": each(close, ["kartę", "tę kartę", "tą kartę", "bieżącą kartę", "zakładkę", "tę zakładkę", "tą zakładkę"]),
            "new window": each(open, ["okno", "nowe okno", "kolejne okno"]) + ["nowe okno"],
            "close window": each(close, ["okno", "to okno", "bieżące okno"]),
            "close the app": each(close, ["aplikację", "tę aplikację", "tą aplikację", "program", "ten program"])
                + ["wyjdź z aplikacji", "wyjdź z tej aplikacji", "wyjdź z programu"],
            "quit": ["wyjdź"],
            // "Dalej" is what the button to go on is called, so it is not here.
            "back": [
                "wstecz", "wróć", "wrócić", "cofnij się", "idź wstecz", "przejdź wstecz", "poprzednia strona",
                "wróć do poprzedniej strony", "przejdź do poprzedniej strony",
            ],
            "forward": ["do przodu", "naprzód", "idź do przodu", "przejdź do przodu", "następna strona", "przejdź do następnej strony"],
            "reload": ["odśwież", "odświeżyć", "odśwież stronę", "odśwież tę stronę", "przeładuj", "przeładuj stronę", "wczytaj ponownie"],
            // As macOS calls them in the Edit menu.
            "undo": ["cofnij", "cofnij to", "cofnąć"],
            "redo": ["przywróć", "przywróć to"],
            "copy": ["kopiuj", "skopiuj", "skopiuj to", "kopiuj to", "skopiować", "skopiuj zaznaczenie"],
            "paste": ["wklej", "wklej to", "wklej tutaj", "wklej tu", "wkleić"],
            "cut": ["wytnij", "wytnij to", "wyciąć"],
            "select all": ["zaznacz wszystko", "zaznaczyć wszystko", "zaznacz całość"],
            "save": ["zapisz", "zapisz to", "zapisz plik", "zapisać", "zachowaj", "zachowaj to", "zachowaj plik"],
            "print": ["drukuj", "wydrukuj", "wydrukuj to", "wydrukuj stronę", "wydrukować"],
            "find": ["znajdź", "szukaj", "wyszukaj"] + each(["znajdź"] + search, thisPage),
            "press return": keys(["powrót", "return"]),
            "press space": keys(["spację", "spacja", "spacji"]),
            "press tab": keys(["tabulator"]),
            "press down": keys(["strzałkę w dół", "strzałka w dół"]),
            "press up": keys(["strzałkę w górę", "strzałka w górę"]),
            "press left": keys(["strzałkę w lewo", "strzałka w lewo"]),
            "press right": keys(["strzałkę w prawo", "strzałka w prawo"]),
        ]
        let starts: [String: [String]] = [
            "open": each(open, kinds + ["mi", "mi aplikację", "stronę", "mi stronę"]),
            "go to": ["przejdź do", "przejść do", "idź do", "wejdź na", "wejdź do", "przejdź na", "wejdź na stronę", "przejdź na stronę", "przejdź do aplikacji"],
            "switch to": ["przełącz na", "przełącz się na", "przełączyć na"],
            "close": each(close, kinds),
            "quit": each(["zakończ", "zakończyć"], kinds) + ["wyjdź z", "wyjść z", "wyjdź z aplikacji"],
            "type": ["wpisz", "wpisać"],
            "press": each(press, ["", "klawisz"]),
            "search for": search,
            "search google for": each(search, google) + ["wygoogluj"],
            "search youtube for": each(search, youtube),
            "search wikipedia for": each(search, wikipedia),
            "find": ["znajdź", "znaleźć"] + each(search, thisPage),
            "where is": ["gdzie jest", "gdzie są", "pokaż gdzie jest", "pokaż mi gdzie jest", "pokaż, gdzie jest", "pokaż mi, gdzie jest"],
            "point at": ["wskaż"],
            "highlight": ["podświetl", "wyróżnij"],
            "underline": ["podkreśl"],
        ]
        return CommandWords(
            openings: typed([
                "proszę", "poproszę", "hej glider", "hej", "czy możesz", "możesz", "możesz mi", "czy możesz mi", "czy mógłbyś", "mógłbyś",
                "czy mogłabyś", "mogłabyś", "chcę", "chciałbym", "chciałabym", "teraz",
            ]),
            endings: typed(["proszę", "dzięki", "dziękuję", "teraz", "dla mnie"]),
            whole: whole.mapValues(typed), starts: starts.mapValues(typed),
            around: [
                (english: (start: "find", end: "on this page"), starts: typed(["znajdź"] + search), ends: thisPage),
                (english: (start: "search for", end: "on google"), starts: typed(["znajdź"] + search), ends: google),
                (english: (start: "search for", end: "on youtube"), starts: typed(["znajdź"] + search), ends: youtube),
                (english: (start: "search for", end: "on wikipedia"), starts: typed(["znajdź"] + search), ends: wikipedia),
                (english: (start: "search for", end: "on github"), starts: typed(["znajdź"] + search), ends: ["na githubie", "w githubie", "na github"]),
            ],
            // "Wpisz w pole adresu" names a field, "wpisz moje imię" no words to
            // type, and "zamknij wszystko" quits no app.
            unchanged: typed(each(["wpisz", "wpisać"], [
                "w", "we", "do", "tu", "tutaj", "tam", "to", "coś", "hasło", "mój", "moje", "moją", "swój", "swoje", "swoją", "jakiś", "jakąś", "jakieś",
            ]) + each(close, ["wszystko", "wszystkie"])),
            fields: typed(["pole", "polu", "pola", "pasek", "pasku", "paska", "wyszukiwarkę", "wyszukiwarce", "wyszukiwarki"]),
            joiners: typed(["i", "oraz", "a", "potem", "następnie", "później"]),
            opensThenGoesOn: true
        )
    }()
}
