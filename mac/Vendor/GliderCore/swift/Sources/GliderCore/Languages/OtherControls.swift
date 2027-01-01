// ---------------------------------------------------------------------------
// OtherControls: risky buttons in languages that have no file yet
//
// Glider takes no requests in these, but the apps it clicks in can be in any
// of them. When one gets a file of its own, its words move there.
//
// Left out are words that are also titles, such as the Dutch "wissen", in
// German a section of the news.
// ---------------------------------------------------------------------------

/// By ISO 639-1 code; read like `SafetyWords.controls`.
let otherControls: [String: WordList] = [
    "de": WordList(words: [
        "löschen", "entfernen", "senden", "absenden", "verschicken", "kaufen", "bezahlen", "bestellen",
        "überweisen", "veröffentlichen", "kündigen", "zurücksetzen", "deinstallieren", "abmelden",
        "papierkorb leeren", "ausschalten", "neustart",
    ]),
    "it": WordList(words: [
        "elimina", "cancella", "rimuovi", "invia", "acquista", "compra", "paga", "pubblica", "disinstalla",
        "ripristina", "svuota",
    ]),
    "nl": WordList(words: [
        "verwijderen", "verwijder", "verzenden", "versturen", "verstuur", "kopen", "betalen", "uitloggen",
    ]),
    "pt": WordList(words: [
        "eliminar", "enviar", "comprar", "pagar", "publicar", "transferir", "desinstalar",
        "excluir", "apagar", "remover", "redefinir",
    ]),
]
