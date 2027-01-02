# Integrationsreferenz für `zislactl`

**Deutsch** | [Dokumentationssprachen](../../../README.md)

`zislactl` ist das gemeinsame lokale Statusprotokoll für in zisla integrierte KI-Werkzeuge, Skripte und CI-Aufgaben. Es schreibt Aufgabenstatus, Nutzung und Mitteilungen als strukturierte Daten und speichert sie in SQLite-Transaktionen, um Teilzustände zu verhindern. Dieses Dokument definiert stabile Anbieter, Befehle und Feldgrenzen.

## Entwurfsgrundsätze

- Der Status wird lokal geschrieben; Prompts, Antwortinhalte und Zugangsdaten werden niemals hochgeladen.
- Updates derselben Aufgaben-ID sind idempotent; Leser sehen den vollständigen bestätigten Datenbankzustand.
- Anbieternamen akzeptieren kompatible Aliase, werden aber unter ihrem kanonischen Wert gespeichert.

## Lokale Persistenz und JSON-Grenzen

Aufgaben, Nutzung und Mitteilungen liegen in `~/Library/Application Support/zisla/ai-state.sqlite`. Schreibvorgänge verwenden SQLite-Transaktionen; das aktuelle Protokoll schreibt kein `ai-state.json`. Das Leeren von Aufgaben behält den Nutzungsverlauf.

`zislactl` akzeptiert die dokumentierten Befehlsoptionen, und `list` gibt zeilenweisen Text aus. Integrationen und Konfiguration nutzen weiterhin strukturiertes JSON, darunter JSON/JSONL-Sitzungseingaben externer Werkzeuge und JSON-Kodierung/-Dekodierung der Einstellungen, mit eigenen Parsingregeln. Die CLI selbst verwendet Argumente, Textausgabe und SQLite-Persistenz.

## Anbieter

| Wert | Aliase |
| --- | --- |
| `claude` | `claude-code`, `claude-cli`, `claude-desktop` |
| `codex` | `openai-codex`, `codex-cli`, `codex-desktop` |
| `gemini` | `google-gemini`, `gemini-cli`, `gemini-code-assist` |
| `grok` | `grok-cli`, `xai` |
| `gpt` | `openai`, `chatgpt`, `openai-gpt` |
| `copilot` | `github-copilot`, `copilot-cli`, `copilot-chat` |
| `kimi` | `kimi-code`, `kimi-code-cli`, `kimi-vscode` |
| `qwen` | `tongyi`, `qwen-code`, `qwen-code-cli`, `qwen-vscode` |
| `coder` | `qoder`, `qoder-cli`, `qoderwork`, `qoderwork-cn`, `qoderwake`, `qwen-coder` |
| `zcode` | `z-code`, `zcode-cli`, `zcode-desktop`, `glm`, `glm-coding`, `z-ai`, `z.ai` |
| `trae` | `trae-work`, `traework`, `trae-solo`, `trae-cn` |
| `opencode` | `open-code`, `open_code` |
| `pi` | `pi-coding`, `pi-coding-agent`, `pi-cli`, `pi-agent` |
| `harness` | `harnext`, `harnext-cli`, `harness-cli` |
| `doubao` | `豆包` |
| `delta` | `delta-app`, `delta-desktop`, `zed-delta` |
| `orca` | `orca-desktop`, `orca-ide` |
| `workbuddy` | `workbuddy-desktop` |
| `workbuddy-ai` | `workbuddyai`, `workbuddy ai` |

WorkBuddy und WorkBuddy AI sind getrennte Produkte für den nationalen/internationalen Markt,
keine ältere/neuere Version desselben Clients. Kanonische Anbieter, Datenspeicher, Symbole und Deep Links
müssen getrennt bleiben. Historische WorkBuddy-Einträge mit `harness` bleiben lesbar;
dieser Anbieter wird nicht global umbenannt oder migriert. WorkBuddy-Aktivitätsmitteilungs-IDs verwenden
eine ausdrückliche Anbieter/Aufgaben-Grenze (`ai-active-workbuddy:<id>` oder `ai-active-workbuddy-ai:<id>`),
damit eine manuelle WorkBuddy-Aufgabe mit `ai-` am ID-Anfang nicht als WorkBuddy AI erkannt wird.

Die KI-Überwachung zeigt laufende Bots von Rakazo Desktop. Zisla liest gespeicherte Token-Metadaten aus der nativen PostgreSQL-Datenbank unter `~/Library/Application Support/Rakazo/stack`, auch wenn die Desktop-App geschlossen ist. Die Nutzung wird `pi` zugeordnet, enthält Cache-Lese- und Schreibvorgänge und berücksichtigt gemessene Tokens unabhängig von geschätzten Kosten. Grok Build: liest `turn_completed` aus `~/.grok/sessions/**/updates.jsonl` als Nutzung je Runde und unterstützt weiterhin ältere kumulative Berichte. Ursprüngliche Datums- und Modellangaben bleiben erhalten; erneute Scans und Neustarts zählen die Nutzung nicht doppelt.

### Automatische Erkennung von Delta, Orca, WorkBuddy und WorkBuddy AI

- Delta liest indexierte Streaming-Thread-Metadaten aus `Library/Application Support/Delta/user_*/data.sqlite`
  und der älteren Wurzeldatenbank. Archivierte, inaktive und veraltete Threads sind ausgeschlossen. Numerische Nutzung stammt
  aus Deltas `app_model_usage_daily`-Ledger einschließlich Cache-Lese- und Schreibvorgängen. Fehlt dieser Ledger
  in einem Release, wird keine automatische Nutzung gemeldet; Zahlen werden nicht aus Gesprächsinhalten geschätzt.
- Orca liest lokale `agent-hooks/last-status.json`-Snapshots und aktuellen strukturierten Gesprächsrundenstatus
  aus `agent-session-journal.db`, einschließlich Profilordnern und v1/v2/v3-Rundeneinträgen.
  Höchste Revisionen und ursprüngliche Rundenreihenfolge werden beachtet. Abgeschlossene, abgelaufene, entfernte
  und reine Identitätssitzungen sind ausgeschlossen. Maßgebliche Transkriptpfade und festgelegte Claude/Codex-
  Konto-Home-Verzeichnisse tragen ebenfalls Token-Nutzung bei. Diese Stichproben behalten CLI-Anbieter und
  Ereignisidentität, damit der normale CLI-Detektor sie nicht erneut zählt. Orcas maschinenweite Nutzungscaches
  werden bewusst nicht als zusätzliche Nutzung importiert.
- WorkBuddy liest seine eigene `~/.workbuddy/workbuddy.db` mit Anbieter `workbuddy`,
  WorkBuddy-Symbol und `workbuddy://chat/<id>`-Links. Der WorkBuddy-AI-Speicher wird nicht geprüft.
- WorkBuddy AI liest Sitzungsstatus, Titel, Modell und Zeitstempel aus
  `~/.workbuddy-ai/workbuddy.db`, unabhängig von WorkBuddys `~/.workbuddy/workbuddy.db`.
  Abgeschlossene, gelöschte und veraltete Sitzungen sind ausgeschlossen; der aktuellere Wert aus `updated_at` und
  `last_activity_at` hält lange Sitzungen sichtbar. Aufgaben nutzen Anbieter `workbuddy-ai`,
  WorkBuddy-AI-Symbol und `workbuddy-ai://chat/<id>`-Links. Die Integration erkennt nur Sitzungen:
  `session_usage.used` ist Kontextbelegung, und Credits sind keine USD-/Token-Nutzung; beides wird
  deshalb nicht als abgerechnete Tokens importiert. Manuelle numerische Nutzung meldet `zislactl usage`.
- Alle Integrationen sind schreibgeschützt und arbeiten nach verfügbaren Daten; fehlende oder inkompatible Speicher liefern keine Daten.
  Replizierte Delta-Thread-Inhalte und Orca-Journalnachrichten werden nicht abgefragt. Verwenden Sie `zislactl usage`
  für Werkzeuge oder Versionen ohne aufgezeichnete numerische Nutzung.

## Optionssyntax

- Schreiben Sie Optionen als `--key value` oder `--key=value`. Jede Option darf pro Befehl nur einmal vorkommen; Wiederholung ist ein Nutzungsfehler mit Exit-Code 64.
- Werte dürfen mit `--` beginnen, etwa `--detail --verbose`. Ausnahme sind Flags desselben Befehls: `--failed` bei `finish`, `--queued` bei `update`. Sie werden niemals als Wert gelesen, sodass ein leeres unquotiertes `--detail $DETAIL --failed` die Aufgabe weiterhin als fehlgeschlagen markiert. Solche Literalwerte übergeben Sie als `--detail=--failed`.
- `--failed` und `--queued` sind Flags. Allein bedeuten sie wahr; `--failed=false` oder `--failed false`, entsprechend auch `--queued`, schalten sie aus. Jeder andere Wert ist ein Nutzungsfehler.

## `update`

Erstellt oder ersetzt eine Aufgabe mit derselben `id`.

```text
zislactl update --id <id> --provider <provider> --title <title>
  [--progress <0-100>] [--detail <text>] [--pid <process PID>]
  [--status <running|queued|blocked|error>] [--queued]
```

- Ohne `--progress` zeigt die Oberfläche unbestimmten Fortschritt.
- `--pid` ist optional und sollte nur gesetzt werden, wenn der Aufrufer den Aufgabenprozess kennt.
- `--status` meldet ausdrücklich laufend, eingereiht, wartend auf Benutzeraktion oder Fehler während der Ausführung.
- `--queued` ist ein Alias für `--status queued`; ohne ausdrücklichen Status läuft die Aufgabe. Ein ausdrücklicher `--status` hat Vorrang vor `--queued`.

## `finish`

```text
zislactl finish --id <id> [--failed] [--detail <text>]
```

Erfolgreiche Aufgaben werden auf 100 % gesetzt; fehlgeschlagene behalten ihren letzten Fortschritt.

## `remove`

```text
zislactl remove --id <id>
```

Beendet mit Code 65, wenn die Aufgabe nicht existiert.

## `clear`

```text
zislactl clear
```

Leert Aufgaben und behält Nutzungsverlauf sowie Mitteilungen.

## `list`

```text
zislactl list
```

Gibt aktuellen Aufgabenstatus, Anbieter, Titel und Prozentsatz zeilenweise aus.

## `usage`

```text
zislactl usage --provider <provider>
  --input-tokens <n> --output-tokens <n>
  [--cost <USD>] [--model <model>] [--timestamp <Unix seconds>]
```

Die Nutzung speist das 12-Stunden-Diagramm und die 7x24-Heatmap.

## `notify`

```text
zislactl notify --title <title>
  [--detail <text>]
  [--kind <info|success|warning|error>]
  [--side <left|right>]
```

Die neue Mitteilung erscheint auf der gewählten Seite und pausiert das automatische Schließen beim Darüberfahren.

## `message`

Sendet eine Nachrichtenmitteilung an beide Inselseiten: links erscheinen App-Logo und Absender, rechts läuft der Inhalt.

```text
zislactl message --app <app> --sender <sender> --content <content>
  [--app-bundle-id <bundle id>]
```

Beispiel:

```bash
zislactl message \
  --app "Messages" \
  --sender "Alice" \
  --content "Meet in the conference room at 7 PM" \
  --app-bundle-id com.apple.MobileSMS
```

- `--app`, `--sender` und `--content` sind erforderlich; `--app-bundle-id` ist optional und hilft bei der Zuordnung des installierten App-Symbols.
- Zeilenumbrüche und überschüssiger Leerraum werden zusammengefasst; der Inhalt wird auf etwa 48 Zeichen mit Auslassungszeichen gekürzt.
- Eine SQLite-Transaktion speichert beide `IslandNotice`-Einträge ohne Änderung am bestehenden `notify`-Verhalten.

## `card-update` / `card-list` / `card-remove`

Über zislactl gesendete Statuskarten erscheinen direkt unter „Start“ auf der Insel, optional mit einer Schnellaktion.

```text
zislactl card-update --id <id> --title <title> --value <value>
  [--status <text>] [--ttl <1-604800 seconds>]
  [--open-https <URL> | --copy-ssh-target <[user@]host> |
   --copy-ssh-command <[user@]host> | --stop-tcp-port <1-65535>]
zislactl card-list
zislactl card-remove --id <id>
```

Eine Aktualisierung ersetzt alle Felder derselben ID. Die ID beginnt mit einem ASCII-Buchstaben oder einer Ziffer und kann `.`, `_` und `-` enthalten. Sie ist höchstens 64 Byte lang. Titel und Wert sind einzeilig und jeweils höchstens 256 Byte lang. Das optionale Statusfeld ist höchstens 128 Byte lang. Es sind bis zu 32 aktive Karten möglich. `--ttl` legt die Lebensdauer ab der Aktualisierung in ganzen Sekunden fest. Ohne Angabe bleibt die Karte bis zum Entfernen sichtbar. `card-list` gibt pro aktiver Karte ein JSON-Objekt aus. Falls vorhanden, enthält `expiresAt` Unix-Sekunden. Bei einer unbekannten ID gibt `card-remove` den Code 65 zurück.

Jede Karte kann eine Aktion enthalten. Ein Klick öffnet einen HTTPS-Link im Standardbrowser oder kopiert `[user@]host` oder `ssh [user@]host` in die Zwischenablage. Eine TCP-Aktion zeigt den Prozess an und bittet um Bestätigung. Zisla sendet `SIGTERM` nur, wenn genau ein Prozess aktuell lauscht, er deinem Konto gehört und seine Identität noch übereinstimmt. Führe `zislactl` auf dem Mac aus, auf dem Zisla läuft.

Das Beispiel zeigt eine ausstehende Prüfung für einen GitHub-PR. Ersetze OWNER und REPO durch den Eigentümer und Namen des Repositorys.

```bash
zislactl card-update --id github-pr-53 --title "GitHub PR #53" \
  --value "2/3" --status "Checks pending" --ttl 600 \
  --open-https https://github.com/OWNER/REPO/pull/53/checks
```

## `live-activity` (Lokales Live-Aktivität-SDK)

Live-Aktivitäten nutzen das versionierte JSON-Schema `schemaVersion: 1` (max. 16 KiB pro Anfrage, max. 32 aktive Einträge) und erscheinen auf dem Start-Tab der Insel sowie optional auf der eingeklappten Insel (`--show-in-collapsed`).

```text
zislactl live-activity push|update --id <id> --source <source> --title <title> --value <value>
  [--subtitle <text>] [--symbol <SF Symbol>] [--progress <0-1>]
  [--tone <neutral|info|success|warning|error>] [--ttl <1-604800>]
  [--priority <-1000..1000>] [--show-in-collapsed] [--action-url <URL>]
zislactl live-activity remove --id <id>
zislactl live-activity list
```

- `zislactl` verbindet sich zuerst mit `~/Library/Application Support/zisla/live-activity.sock` (`0600`, vor Symlinks geschützt) und fällt sauber auf SQLite zurück, wenn Zisla nicht läuft. `zislactl` ist unter `Contents/Helpers/zislactl` in der App gebündelt: Aufrufe aus `zisla-debug.app` zielen automatisch auf `~/Library/Application Support/zisla-debug/`, bei einer eigenständigen Binärdatei setzen Sie `ZISLA_DEBUG=1`.
- `push` erstellt oder ersetzt die Aktivität; `update` ersetzt eine vorhandene ID (Exit-Code `65`, falls fehlend); `remove` löscht eine vorhandene ID (Exit-Code `65`, falls fehlend); `list` gibt JSON Lines sortiert nach Priorität und Aktualität aus.
- `actionURL` erlaubt nur `https`, `http` oder freigegebene `zisla://`-Routen (`home`, `dashboard`, `settings`, `plugins`, `module`, `open`) ohne Zugangsdaten, Backslashes, Leerzeichen, Pfadtraversal oder Steuerzeichen.
- Das offizielle Plug-in **Live-Aktivität** (`dev.zisla.live-activity`, Kategorie Entwicklung) ist **standardmäßig deaktiviert** und muss unter Einstellungen → Plug-ins aktiviert werden, bevor Socket oder HTTP-Server starten. Die optionale Loopback-HTTP-JSON-API (`127.0.0.1`) ist ebenfalls **standardmäßig deaktiviert** und lässt sich unter Einstellungen → Plug-ins → Live-Aktivität einschalten. Alle Routen (`GET /v1/live-activities`, `POST /v1/live-activities`, `PUT /v1/live-activities/<id>`, `DELETE /v1/live-activities/<id>`) erfordern `Authorization: Bearer <token>` per zeitkonstantem Vergleich gegen das rotierbare `0600`-Token unter `~/Library/Application Support/zisla/live-activity.token`, prüfen den Loopback-`Host`-Header, begrenzen Payloads auf 16 KiB (Chunked/Übergröße → `413`) und setzen Parallelitäts- und Ratenlimits durch.

## `response-poll` / `response-wait` / `response-clear`

Die optionale Funktion „KI-Freigabe und Schnellantwort in der Island“ (Einstellungen → KI) ist standardmäßig deaktiviert. Nach dem Aktivieren zeigen wartende (`blocked`) KI-Aufgabenzeilen Erlauben-, Ablehnen- und Schnellantwort-Steuerelemente, die strukturierte Antworten lokal für `zislactl`-Hooks einreihen, ohne Prompts oder Antworttexte zu lesen.

```text
zislactl response-poll [--id <id>] [--provider <provider>] [--since <Unix seconds>] [--consume]
zislactl response-wait (--id <id> | --provider <provider>) [--timeout <1-3600>] [--since <Unix seconds>]
zislactl response-clear [--id <id>] [--provider <provider>]
```

Antworten werden in SQLite (`task_responses`, maximal die neuesten 256 Einträge) gespeichert und als JSON Lines mit `createdAt` in Unix-Sekunden, `decision` (`allow|deny|reply`) und optionaler `message` bis 4096 Byte ausgegeben. `--consume` entfernt gelesene Einträge atomar; `response-wait` beendet sich bei Zeitüberschreitung mit Code `75`.

```bash
zislactl update --id build-42 --provider gemini --title "Deploy" --status blocked
zislactl response-wait --id build-42 --timeout 120
zislactl response-wait --provider cursor --timeout 120
```

## Exit-Codes

| Code | Bedeutung |
| --- | --- |
| `0` | Erfolg |
| `64` | Ungültiges Argument oder Unterbefehl |
| `65` | Datenfehler, fehlende Aufgabe oder beschädigte Datenbank |
| `70` | Dateisystem- oder anderer Laufzeitfehler |
| `75` | Zeitüberschreitung beim Warten auf eine Aufgabenantwort |
