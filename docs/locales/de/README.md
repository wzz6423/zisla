# zisla

**Deutsch** | [Dokumentationssprachen](../README.md)

**zisla ist ein nativer macOS-Arbeitsbereich, der erscheint, wenn Sie ihn brauchen, und sich danach zurückzieht.** Bewegen Sie den Zeiger zur oberen Bildschirmmitte, um einen schlanken Bereich für laufende KI-Arbeit, Medien, Dateiübergabe, Downloads und Desktop-Werkzeuge zu öffnen. Displays ohne Notch nutzen denselben simulierten Statusbereich.

Diese Funktionen entsprechen dem aktuellen Quellcode und umfassen noch nicht veröffentlichte Entwicklungen. Die Versionshinweise Ihrer installierten Version nennen die verfügbaren Funktionen.

Aktuelle Implementierung: **macOS 14+**. Apple Silicon ist die unterstützte Konfiguration; Intel-Veröffentlichungspakete können funktionieren, ihre Kompatibilität ist jedoch nicht garantiert.

[Vollständige Funktionsvorstellung ansehen — 2:40 · 1080p / 60 fps](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

[![zisla-Einführungsfilm ansehen](../../../web/public/media/zisla-launch-poster.webp)](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

Musik: „Funkorama“ von Kevin MacLeod · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) · [Quelle](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474).

## Warum es an den oberen Bildschirmrand gehört

- **Bei Bedarf, ohne den Fokus zu übernehmen.** Klappen Sie den Bereich vom oberen Rand aus auf, heften Sie ihn bei Bedarf an und arbeiten Sie in der aktuellen App weiter. „Schwebende Inseln im eingeklappten Zustand“ ist standardmäßig deaktiviert und zeigt nach dem Einschalten kurzzeitige Hinweise, Kontingente und Downloadfortschritt neben Notch oder Kamera.
- **Ein Ort für laufende Arbeit.** Sehen Sie Wiedergabe, KI-Aufgaben, Downloads, Timer, E-Mails, Systemstatus und Batteriedetails, ohne ein vollständiges Dashboard zu öffnen.
- **KI-Aktivität ohne Zugriff auf Gespräche.** zisla liest ausschließlich strukturierte Ereignisse und lokale Aktivitätsmetadaten, die zur Ermittlung des Aufgabenstatus nötig sind. Prompts und Antwortinhalte werden niemals gelesen.
- **Die Steuerung bleibt lokal.** Module, Zwischenablageverlauf und Schnellaktionen besitzen unabhängige Schalter; Berechtigungen werden erst bei der ersten Nutzung einer Funktion angefordert.

## Was es kann

Wie der Spiegel lässt sich der Teleprompter über die Schaltfläche × oben rechts schließen. Beim Schließen des Spiegels oder Teleprompters wird der Werkzeuginhalt aus- und der Inselinhalt eingeblendet. Die Oberfläche bleibt bei Änderungen von Breite und Höhe horizontal zentriert. Bei aktivierter Option „Bewegung reduzieren“ wechselt der Inhalt sofort.

### Desktop-Arbeit in Bewegung halten

| Funktion | Beschreibung |
| --- | --- |
| Aktuelle Wiedergabe | Zeigt Cover, Titel, Fortschritt, Liedtext und Wiedergabesteuerung; fehlen Metadaten, kann Core Audio die tatsächlich Audio ausgebende App erkennen. |
| Übergabe und Teilen | Legen Sie Dateien, Medien oder Links im oberen Auslösebereich ab, um sie in der Übergabeablage zu behalten, im Finder anzuzeigen oder das macOS-Teilen-Menü zu öffnen. Komprimieren Sie ausgewählte Dateien und Ordner zu ZIP, ändern Sie die Größe ausgewählter Bilder oder konvertieren Sie sie in den Bildwerkzeugen und legen Sie erfolgreiche Ergebnisse wieder in die Ablage, oder importieren Sie ausgewählte Bilder, Videos und Audiodateien in die Medienbibliothek des Aufnahmestudios, während dessen aktuelles Projekt und Zeitleiste erhalten bleiben. „Zwischengelagerte Screenshots bearbeitbar halten“ ist standardmäßig aktiviert. Wählen Sie auf der Screenshotkarte in der Ablage „Weiter bearbeiten“. Per LAN-Übertragung lassen sich ausgewählte Dateien im selben lokalen Netzwerk über einen Browser-Link teilen, der bis zum Ablauf mehrfach verwendet werden kann. Starten Sie nach dem Anheften eines Bildes eine weitere Bildschirmaufnahme und bewegen Sie den Zeiger über das angeheftete Bild, damit sich die Auswahl an dessen Fenster ausrichtet. Intelligentes Schwärzen erkennt ausgewählte sensible Texte lokal auf diesem Mac und deckt sie mit Weichzeichnen oder Mosaik ab. Die Stärke ist einstellbar; Weichzeichnen startet mittel. |
| Zwischenablage und Mitteilungen | Zeichnet optional den lokalen Zwischenablageverlauf auf, erkennt neue Links lokal und zeigt Medien, KI-Aktivität, Browserdownloads, Timer, E-Mails und Updates im eingeklappten Zustand. Optionale Schnellaktionen zeigen nach jedem Kopieren eine kleine Inselmitteilung mit ausführlicher Vorschau und passenden Aktionen: öffnen, im Finder anzeigen, suchen, übersetzen, berechnen und speichern. Nach einem abgeschlossenen Browserdownload oder empfangenen AirDrop-Datei kann derselbe Kurzbefehl den Ordner öffnen. Neue Verlaufsbilder werden zur Texterkennung auf dem Gerät eingereiht; suchen Sie ihren Text, um das Originalbild zu finden, oder klicken Sie mit der rechten Maustaste auf ein Bild, um seinen Text zu erkennen oder zu kopieren. Schnellaktionen können kopierte Begriffe zudem in der gewählten Reihenfolge mit Schnellnotizen und dem Zwischenablageverlauf abgleichen und den Treffer zum Einfügen kopieren. |
| Einfügen in Kopierreihenfolge | Sammle Text, Bilder und Dateien samt Duplikaten. Füge dann jedes Element in der Kopierreihenfolge ein. Die Funktion ist standardmäßig aus. Nach dem Sammeln und nach jedem Einfügen zeigt die Dynamic Island eine Vorschau des nächsten Elements und die Anzahl der verbleibenden Elemente. |
| Täglicher Arbeitsbereich | Enthält Wetter, Kalender, Erinnerungen, Mail.app, in Apple Notizen gespeicherte Markdown-Notizen, Sperrbildschirminformationen und optionale Desktop-Haustiere. Prüfen Sie vor dem Import eines Haustiers die Vorschau des ersten Bildes. Sehen Sie sich die Tiere in der Vorschau an. Behalten Sie eines oder lassen Sie zisla um Mitternacht nach Ortszeit oder in einem eigenen Intervall ein Tier aus Ihrer Auswahl auslosen. Die Tiere bleiben in einem Raster mit 6 Spalten sichtbar; importierte Tiere stehen zuerst, und der 300 Punkte hohe Bereich lässt sich vertikal scrollen. Importieren Sie Tiere oben in diesem Bereich und entfernen Sie importierte Tiere über ihre Karten. Bei unvollständigen Wetterdaten ergänzen weitere Quellen das vollständigste Ergebnis. Verfügbare Teilinformationen bleiben erhalten, wenn die übrigen Daten nicht abrufbar sind. Ausgewählte Karten verwenden dieselbe neutrale Liquid-Glass-Oberfläche wie die Darstellungseinstellungen. Die innere Bildlaufleiste bleibt sichtbar; oben und unten gelten dieselben Ausblend- und Skalierungseffekte wie auf der Einstellungsseite. Bei der Zufallsrotation steht Wechselintervall direkt unter Haustiermodus, gefolgt von der Seitenwahl. Bei der Zufallsrotation wird Alle auswählen zu Alle abwählen, sobald alle Tiere ausgewählt sind. Eine leere Auswahl blendet das Tier aus, bis Sie wieder eines auswählen. |
| Desktop-Anheftungen | Elemente aus der Ablage, dem Verlauf der Zwischenablage, den Schnellnotizen und dem Kalender bleiben auf dem Desktop sichtbar. |

### KI-Arbeit sichtbar machen

In derselben Qoder-Zeile lassen sich „International“ und „China“ getrennt auswählen. Titel, Eingabefeld und Aktionen jeder Website-Anmeldung bleiben in einer Zeile. Beim Scrollen werden aufgeklappte Einträge am oberen Rand etwas kleiner und am unteren Rand etwas größer. „Bewegung reduzieren“ deaktiviert diesen Effekt.

zisla überwacht lokale Aktivität von Codex, Claude Code, Pi, Rakazo, GitHub Copilot, Gemini, Grok, Kimi Code, Qwen Code, Qoder, ZCode, Zed Agent, Delta, Orca, TRAE, OpenCode, Harnext, WorkBuddy, WorkBuddy AI und weiteren unterstützten Quellen. Es zeigt Aufgaben, Status, Token-Trends, Beitrags-Heatmaps und seitliche Mitteilungen. Die Schalter für Provider-Aktivität und -Nutzung gelten nur für erkannte lokale Agents. Das Deaktivieren eines Providers beendet seine Aktivitäts- und Nutzungserfassung; das Deaktivieren der KI-Überwachung beendet die Hintergrundarbeit. Grok Build-Nutzung wird inkrementell mit 24-Stunden-Überlappung gelesen; begrenzte Caches geben temporäre Daten frei. Kontingentschalter lassen sich auch ohne Zugangsdaten bedienen. Der Anbieterstatus zeigt an, ob eine Anmeldung oder eine Abrechnung über das verbundene Konto erforderlich ist. Installiere die App oder CLI, bevor du die Überwachung aktivierst. Speichere Website-Cookies vor dem Aktivieren des jeweiligen Kontingentschalters. Überwachung und Anzeige für Antigravity Gemini und Claude/GPT bleiben getrennt. Für Gemini App kannst du das Cookie eines beliebigen zu überwachenden Google-Kontos von gemini.google.com/usage speichern; Gemini CLI ist unabhängig. Delta und Zed nutzen dasselbe Budget für gehostete Modelle. Speichere unter „Zed / Delta“ das Cookie von dashboard.zed.dev für dein Delta-Konto. Das neue Cookie ersetzt das gespeicherte Cookie und legt das überwachte Konto für Zed und Delta fest. Auch bei ausgeschalteter Kontingentüberwachung zeigen die Einstellungen den erkannten Anmeldestatus. GPT und Codex nutzen den Proxy unter Einstellungen → Netzwerk, wenn er aktiviert ist. Cursor erscheint als Grok Build und behält seine bisherigen Einstellungen. Installiere und aktualisiere Antigravity CLI (agy) unabhängig von Gemini CLI. Das Kontingent für agy findest du unter Antigravity. Copilot CLI und Qoder können lokal angemeldete Konten nutzen. Klicke auf das Schlüsselsymbol, um den Zugriff für das gewählte Konto oder die gewählte Region zu erlauben.

Bei Werkzeugen ohne stabile lokale Aktivitätsquelle können Skripte, CI und Werkzeug-Hooks über `zislactl` Fortschritt, Nutzung und Mitteilungen melden; der Protokollstatus bleibt auf diesem Mac. Die Einstellungen können außerdem verbreitete KI-CLIs erkennen, installieren, aktualisieren und entfernen sowie lokale Skills verwalten. Anbieter und Befehle stehen in der [CLI-Integrationsreferenz](mac/Docs/cli-reference.md).

Über zislactl gesendete Statuskarten erscheinen direkt unter „Start“ auf der Insel, optional mit einer Schnellaktion.

### Nützliche kleine Aufgaben erledigen

| Bereich | Enthaltene Werkzeuge |
| --- | --- |
| Downloads und Dokumente | Video- und Audiodownloads mit `yt-dlp`; lokale PDF-Zusammenführung, Aufteilung, Drehung, Zuschnitt, Konvertierung, Darstellung, Textexport, Wasserzeichen, Seitenzahlen, Verschlüsselung, Entsperrung und Metadatenbearbeitung. Text- und Bildwasserzeichen in Bildern und PDFs lassen sich einzeln oder wiederholt auf der ganzen Seite platzieren; Farbe (nur Text), Position (Einzelplatzierung), Größe, Deckkraft, Drehwinkel und Abstand (Kacheln) sind einstellbar. Downloads zeigen den Fortschritt in Prozent und beim Abschluss eine Wellenanimation. |
| Konzentration und Präsentation | Pomodoro-Timer mit einem Signalton und einer lokalen Mitteilung bei Sitzungsende, Wachhaltemodus, Verhinderung des Ruhezustands bei Inaktivität, Bildschirm- und Tastaturreinigung, Teleprompter und Kameraspiegel. Der Timername gilt nur für die aktuelle Sitzung und wird nach deren Ende oder Abbruch auf den Standardnamen zurückgesetzt. In der eingeklappten Insel zeigt eine Sonne an, dass das Display eingeschaltet bleibt. Ein Laptop zeigt an, dass der Mac bei Inaktivität nicht in den Ruhezustand wechselt. Beim Einschalten von „Display aktiv halten“ wird die Einstellung für den Systemruhezustand deaktiviert. Beim Ausschalten wird sie wieder aktiviert, sofern der Timer zum Wachhalten gerade nicht läuft. Wenn Sie zisla bei eingeschalteter Funktion beenden, bleibt der Systemruhezustand deaktiviert. Um ihn wieder zuzulassen, öffnen Sie zisla erneut und schalten Sie die Funktion erst ein und dann aus. Einstellungen → Funktionen → Werkzeuge und Überwachung. Aktiviere „Toolbox“, um „Mac und Display wach (Timer)“ zu verwenden; es gibt keinen separaten Schalter. Öffne die Toolbox und klicke auf „Mac und Display wach (Timer)“. Wähle die Dauer und klicke auf „Start“. Voreingestellt sind 30 Minuten. Die verbleibende Zeit steht in der Toolbox. Der Timer hält das Display eingeschaltet und verhindert den Ruhezustand bei Inaktivität oder geschlossenem Deckel, wenn du „Display aktiv halten“ ausschaltest. Klicke auf ×, um ihn vorzeitig zu beenden, oder warte, bis er abläuft. Bestätige die Administratoranfrage, wenn sie erscheint. Das eingebaute Display kann sich bei geschlossenem Deckel ausschalten. Nach Ablauf, beim Abbrechen, beim Deaktivieren der Funktion oder beim Beenden von zisla macht der Timer seine Änderungen am Ruhezustand rückgängig, sofern „Display aktiv halten“ ausgeschaltet ist. |
| System und Batterie | Informationen zu CPU, GPU, Arbeitsspeicher, Datenträger, Netzwerk, Lüfter und Batterie sowie Bereinigung sicher entfernbarer Caches und Protokolle.  Der Systemverlauf liest nur den gewählten Datumsbereich; Exporte enthalten weiterhin das vollständige Archiv. Zwischenablage-Kategorie zählen mit einem Scan; deaktiviertes Mail gibt geladene Nachrichten und Konten frei.  Konfiguriere den automatischen Wechsel des Energiemodus unter Einstellungen → Systemstatus und Bereinigung → Energiemodus. |
| Spracheingabe | Globale Kurzbefehle zum Aufnehmen und Transkribieren, optionale lokale oder entfernte Aufbereitung von Transkripten und lokaler Sprachverlauf. |

### Aktuelle Zugänge und Abläufe

Wenn eine andere App das Mikrofon verwendet, während es stummgeschaltet ist, zeigt die Insel kurz den Stummschaltungsstatus an. Erfordert macOS 14.4+.

Die Insel hat 12 Module: Startseite, Übergabe, Zwischenablage, KI-Überwachung, Tastaturklänge, Downloads, Terminplan, E-Mail, Notizen, Anwendungslautstärkemixer, Werkzeuge und System. Batteriedetails stehen unter System; die Sperrbildschirmdarstellung ist separat. Öffnen Sie PDF-, Bild- und Audiowerkzeuge in den Einstellungen und das Aufnahmestudio dort oder über die Menüleiste. Regle im Mixer der Insel Ausgabelautstärke und Bildschirmhelligkeit nebeneinander oder schalte das Standardmikrofon stumm. Hinweise zur Kamera- und Mikrofonnutzung erscheinen in der eingeklappten Insel. Jede App zeigt Symbol, Name, Lautstärkeregler und Stummschalttaste in einer Zeile. Externe Displays zeigen links die Lautstärke und rechts die Helligkeit in derselben Zeile.

- **Aufnahme und Gestaltung:** Nehmen Sie ein Display, Fenster oder einen Bereich auf, optional mit Systemaudio, Mikrofon und Kamera. Bearbeiten Sie Untertitel, Zooms, Porträt- und Stimmeffekte über mehrere Spuren, sehen Sie eine Vorschau an und exportieren Sie Video, GIF, Live Photo oder Audio. Bildwerkzeuge bieten 9 lokale Vorgänge, Audiowerkzeuge 27.
  Der Teleprompter in der Aufnahmeleiste bleibt im Vordergrund und wird standardmäßig nicht aufgenommen.
- **Mischen und Wiedergabe:** macOS 14.4+ unterstützt Lautstärke und Stummschaltung pro App. Wählen Sie die Audioausgabe im Medienbereich und Player-Präferenzen in den Einstellungen.
- **Desktop und Besprechungen:** Fenstervorschauen im Dock und mit Command+Tab, Kontextnotizen für Webseiten/Fenster/Desktop, ein 10-minütiger Besprechungs-Countdown, Beitritt und verknüpfte Notizen. Schütteln Sie den Zeiger beim Ziehen von Dateien, um das Ablageziel einzublenden.
- **Tagesbericht:** 8 Vorlagen, Vorschau, manueller oder geplanter PNG-Export, ausgewählte Messwerte und eigener Speicherordner. Der automatische Export erfolgt zur eingestellten Zeit und verwendet vorhandene System-Abtastereignisse erneut. Das tägliche Briefing wird nur zur eingestellten Zeit exportiert und verwendet vorhandene System-Abtastereignisse erneut.
- **KI-Konten:** Zeigt verfügbare Kontingente unterstützter Konten, Zurücksetzungszeiten, Hinweise bei geringem Kontingent und Stichprobenzeiten; exportiert den lokalen Token-Verlauf als `.xlsx`. Die Gemini- und Claude/GPT-Kontingente von Antigravity werden unabhängig überwacht, angezeigt und gemeldet. Gemini App nutzt für Chat-Kontingente ein Web-Cookie eines ausgewählten Google-Kontos; Gemini CLI bleibt getrennt. Die KI-Überwachung zeigt laufende Bots von Rakazo Desktop. Zisla importiert den gespeicherten Token-Verlauf der nativen Installation unter Pi, auch wenn die Desktop-App geschlossen ist. Grok Build importiert abgeschlossene Runden aus ~/.grok/sessions. Datum und Modell bleiben erhalten; erneute Scans zählen die Nutzung nicht doppelt. „Warnung bei niedrigem Kontingent“ erscheint vorübergehend und schließt sich automatisch. Aktiviere „Dauerhafte Kontingentinformationen“ unter Einstellungen → AI, damit das Kontingent sichtbar bleibt. Diese Option ist für Inseln an einer benutzerdefinierten Position sowie im Aussparungsmodus oder an der Kameraposition verfügbar, wenn „Schwebende Inseln im eingeklappten Zustand“ aktiviert ist. Die dauerhafte Anzeige bleibt nach dem Ende von KI-Aufgaben aktiviert.
- **Schnellaktionen:** Popup-Aktionen verwenden `Command+1` bis `Command+0` in ihrer Reihenfolge. Der zusätzliche Standardauslöser für neue Konfigurationen ist `Command+N` für die erste Aktion. Aktualisierungen behalten gespeicherte Kurzbefehle und gelöschte Auslöser bei. Wenn macOS auf die Region Festlandchina eingestellt ist, ist die Yuanbao-Suche der Standard. In anderen Regionen ist es Google. „Hinweis, wenn macOS eine App nicht öffnen kann“ ist standardmäßig aktiviert und benötigt Zugriff auf die Bedienungshilfen.
- **Ablagevorgaben** — Die Ablagevorgaben sind standardmäßig aktiviert. Konfiguriere sie unter Einstellungen → Info → Sonstige → Ablage. Benenne eine Vorgabe und wähle Kopieren, Verschieben, Papierkorb, ZIP, Bildkonvertierung, Bildskalierung, Audiokonvertierung oder LAN-Übertragung. Wähle für Dateiausgaben einen Zielordner. Ziehe Dateien auf die Vorgabe in der Ablage oder im Schüttelfenster, oder wähle Dateien in der Ablage aus und klicke auf die Vorgabe. Verschieben und Papierkorb akzeptieren nur Originaldateien. Der Papierkorb erfordert eine Bestätigung. Nach erfolgreichem Verschieben oder Ablegen im Papierkorb werden die Ablagereferenzen entfernt. Bilder werden proportional auf die gewählte längste Seite verkleinert, kleinere Bilder behalten ihre Größe, und das Ergebnis wird als PNG gespeichert. Audio wird in das gewählte Format konvertiert, standardmäßig M4A. Die LAN-Übertragung öffnet ihr Freigabefenster. Klicke dort auf Teilen starten, um den Link zu erstellen. Vorhandene Zieldateien bleiben erhalten, neue Dateinamen werden nummeriert. Bildkonvertierung und Skalierung benötigen libvips aus den Abhängigkeitskomponenten. Audiokonvertierung benötigt FFmpeg und ffprobe.
- Wähle in der Symbolleiste „Ablage leeren“ und bestätige, um alle Einträge zu entfernen. Die Originaldateien bleiben im Finder erhalten.

- **Plug-in-Verzeichnis:** Unter Einstellungen → Plug-ins können Sie offizielle Plug-ins und Plug-ins von Drittanbietern nach Name, ID oder URL suchen. Der Katalog liegt in `mac/Resources/PluginDirectory.json`. Importieren Sie einen Ordner oder eine ZIP-Datei. „Ausprobieren“ zeigt die Meldung aus dem Manifest an. „Löschen“ entfernt den lokalen Eintrag.
- **Glider (offizielles Plug-in, standardmäßig aus):** Aktivieren Sie Glider (vorläufiger Name) unter Einstellungen → Plug-ins. Halten Sie das Tastenkürzel 1 Sekunde lang gedrückt, um zu sprechen, oder 2 Sekunden, um zu tippen oder zu sprechen. Glider kann lokal Apps öffnen und Musik abspielen. Geben Sie „打开QQ音乐并播放每日30首“ ein, um die Tagesplaylist von QQ Music abzuspielen. Den Status von Glider sehen Sie unter KI-Info → Aufgabe ausführen. Wählen Sie ein bildfähiges lokales Modell oder einen API-Key-Kanal, um Ihren Mac per Text oder Sprache (`⌘D` bei fokussiertem Fenster) anzuleiten oder zu steuern. Erfordert Bildschirmaufnahme- und Bedienungshilfen-Rechte. Pro Schritt wird nur das aktuelle Bildschirmbild gesendet, Bildanfragen blockieren HTTP-Weiterleitungen, sensible Aktionen warten auf Bestätigung und einmaliges Drücken von Esc schließt Glider und stoppt die Aufgabe. Aktivierte Plug-ins mit eigener Seite erscheinen in der Gruppe Plug-ins unter Sonstige. Gib bei laufender Musik „把当前播放的歌曲加入我喜欢，暂停播放，最小化播放器，然后百度搜索周杰伦“ ein: Glider favorisiert den Titel lokal, pausiert und minimiert den Player und wartet vor der Suche bei Baidu auf Bestätigung.
- **Luma · Agent-Chat** (`dev.zisla.agent-chat`) Offizielles Plug-in, standardmäßig aus. Unter Einstellungen → Plug-ins aktivieren und über die Luma-Seite in der Dynamic Island oder die Befehlspalette öffnen. Werkzeuge laufen automatisch mit ausklappbarer Zeitleiste für Eingaben und Ergebnisse. Per Rechtsklick umbenennen, nach Finder-Ordnerpfad gruppieren oder archivieren; unter „Archivierte Chats“ unten in den Luma-Einstellungen wiederherstellen oder löschen. Unterstützt lokale Modelle, OpenAI-kompatible/Anthropic/Gemini-APIs, reine Textanmeldung über offizielle CLIs (claude, codex, gemini, grok, opencode; keine Bilder/Werkzeuge) sowie lokale Gateways CC Switch (15721) und magpie (3425) ohne kopierte Zugangsdaten. Chats und Archive werden auf diesem Mac gespeichert.
- **Orbit · Desktop-Assistenten (vorläufiger Name)** (`dev.zisla.orbit`) Offizielles Plug-in, standardmäßig aus. Unter Einstellungen → Plug-ins aktivieren und in der Dynamic Island pro Chat einen offiziellen (official.json offline) oder Drittanbieter-Assistenten (third-party.json) wählen – mit animiertem Avatar (beachtet Bewegung reduzieren), Anweisungen, Sprachchat, Besprechungsentwurf, Anhängen, einmaligen/täglichen Aufgaben und Vorschau-Übergabe an Glider. Lokal in Orbit/sessions.json gespeichert, getrennt von Luma. [Anleitung](https://wzz6423.github.io/zisla/help.html?lang=de#guide-orbit)

- Durchsuchen Sie Inselmodule, Funktionsschalter, Einstellungen und Werkzeuge per Tastatur. Die Befehlspalette ist standardmäßig eingeschaltet. Der Hauptschalter befindet sich unter Einstellungen → Funktionen → Fenster. Tastenkombination und Apple-Kurzbefehle lassen sich auf der letzten Seite unter Einstellungen → Info → Sonstige konfigurieren. Gespeicherte Auswahl und Tastenkombinationen bleiben erhalten. Die Palette übernimmt die Einstellung für Mattglas oder Liquid Glass der Insel. Oben ist sie schwarz, unten durchscheinend. [Befehlspalette](https://wzz6423.github.io/zisla/help.html?lang=de#guide-command-palette)

- Aktivieren Sie unter Einstellungen → AI → CLI und Skills bei Bedarf automatische Updates für installierte CLIs mit unterstützter Versionsprüfung. Wählen Sie unter Skills die Ziele und “Symlink” oder “Datei kopieren”; mit “Skills jetzt synchronisieren” aktualisieren Sie Kopien. Automatische CLI-Updates und Synchronisationsziele sind bei neuen Konfigurationen ausgeschaltet. Die Schalter für Synchronisationsziele und gefundene Skills befinden sich am Ende jeder Zeile.
- Die Skills-Synchronisierung unterstützt das standardmäßige Benutzerverzeichnis jedes verwalteten Agents. Alle Ziele bleiben standardmäßig ausgeschaltet. GLM Coding teilt sich Claude Code (~/.claude/skills). Grok nutzt ~/.grok/skills; OpenCode nutzt ~/.config/opencode/skills; Pi nutzt ~/.pi/agent/skills.
- Aktivieren Sie unter Einstellungen → Systeminformationen “Einzeln”, “Zusammengeführt” (zwei Zeilen) oder beides. “Kombiniertes Statussymbol” bündelt Akku, WLAN und einen Live-Messwert; ein Klick öffnet die Systemüberwachung. Diese Symbole können auch auf einer frei platzierten Insel erscheinen.
- Aktivieren Sie unter Einstellungen → Netzwerk einen http-, https-, socks5- oder socks5h-Proxy für KI-CLI-Befehle und Updateprüfungen, die Verwaltung von Abhängigkeiten und empfohlenen Werkzeugen sowie Mediendownloads. Der Verbindungsstatus prüft Host und Port des Proxys. Bei aktiviertem Proxy laufen auch GPT- und Codex-Kontingentabfragen darüber.
- Wählen Sie nach dem Kopieren eines Shell-Befehls “Im Vordergrund ausführen” für Terminal oder iTerm oder “Im Hintergrund ausführen” für eine stille Ausführung. Kopieren allein führt nichts aus. Die Ausführung im Vordergrund kann eine Automationsfreigabe anfordern.

[Benutzerhilfe](https://wzz6423.github.io/zisla/help.html?lang=de#help) — Die Benutzerhilfe beschreibt Zugänge, Schritte, Berechtigungen und Speicherorte. Der [macOS-Leitfaden](mac/README.md) nennt Speicherordner und Abhängigkeiten der Werkzeuge.

## Einstieg

### App installieren

Laden Sie die neueste DMG von [GitHub Releases](https://github.com/wzz6423/zisla/releases) oder [Gitee Releases](https://gitee.com/wzz6423/zisla/releases), binden Sie sie ein und ziehen Sie `zisla.app` nach `Applications`.

Alternativ können Sie Homebrew verwenden:

```bash
brew install --cask wzz6423/tap/zisla
```

Homebrew lädt den passenden Build für Ihren Chip, sodass Apple-Silicon- und Intel-Macs jeweils nur ihre eigene Architektur herunterladen. Der Cask stammt aus dem Drittanbieter-Tap `wzz6423/tap` statt aus Homebrews eigenem Cask-Repository; mit der Installation vertrauen Sie diesem Tap.

Bewegen Sie nach dem Start den Zeiger zur oberen Mitte des aktuellen Bildschirms oder wählen Sie **Insel anzeigen** im Menüleistensymbol. Die Pakete sind nicht notarisiert; unabhängig von der Installationsmethode ist beim ersten Start **Dennoch öffnen** unter **Systemeinstellungen > Datenschutz & Sicherheit** nötig, oder Sie entfernen das Quarantäneattribut selbst:

```bash
xattr -d com.apple.quarantine /Applications/zisla.app
```

### App aktualisieren

Einstellungen → Feedback und Updates bündelt Rückmeldungen, GitHub- und Gitee-Links, die Update-Richtlinie, Versionsinformationen und Update-Aktionen. Die chronologische Liste der Versionshinweise auf dieser Seite zeigt 3 Versionen pro Seite; der Text folgt der gewählten Sprache aus allen 17 Sprachen. Nach einem Update erscheint nur ein kurzer Hinweis. Öffnen Sie diese Seite für die Versionshinweise; beim Start öffnet sich kein Hinweisfenster automatisch. Mit × lässt sich der Download abbrechen. Sobald das Update bereit ist, wählen Sie „Zum Abschließen des Updates neu starten“. Wähle „Nach Updates suchen“ im kompakten Bedienelement auf dieser Seite und bei einer neuen Version „Update laden“; Suche, Downloadfortschritt und Neustart bleiben auf dieser Seite, ohne separate Updatefenster. zisla aktualisiert sich unabhängig von der Installation mit Sparkle. Für Homebrew gilt: `brew upgrade` ersetzt die App nur, wenn die installierte Kopie tatsächlich älter als die Tap-Version ist, weil Homebrew ab 5.1.6 die Version im App-Bundle liest. So behindert Homebrew Sparkle nicht und lässt auch keine veraltete Installation zurück. Bei ausdrücklicher Angabe des Casks gelten stattdessen Homebrews Installationsaufzeichnungen; dadurch kann eine durch Sparkle aktualisierte App wieder auf die Tap-Version gesetzt werden:  Updates und CLI-Versionsprüfungen laufen höchstens einmal täglich und fassen doppelte CLI-Schleifen zusammen.

```bash
brew upgrade --cask zisla
```

Der Tap enthält nur stabile Veröffentlichungen; Preview-Builds bleiben auf Releases, damit `brew upgrade` niemals auf eine Vorabversion wechselt. Die ausdrückliche Angabe des Casks ersetzt eine Preview durch den aktuellen stabilen Build. Sparkle führt selbst niemals Downgrades durch; nach Rückkehr zu Release bleibt die Preview installiert, bis eine stabile Veröffentlichung sie überholt. `brew uninstall --cask zisla` entfernt die App; `brew uninstall --zap --cask zisla` entfernt auch ihre lokalen Daten.

### Aus dem Quellcode starten

Verwende auf einem Mac mit Apple-Chip Xcode 27.2 (Swift 6.4.2 und macOS 27.2 SDK) mit der Metal Toolchain, um mit derselben Toolchain wie die CI zu bauen und zu testen.

```bash
cd mac
swift run zisla
```

Der Downloader benötigt `yt-dlp`; `ffmpeg` ist optional. Office-zu-PDF-Konvertierung benötigt LibreOffice oder OpenOffice. Hinweise zu Build, Tests und Paketierung stehen im [macOS-Entwicklungsleitfaden](mac/README.md).

## Für ungestörtes Arbeiten gestaltet

Zubehörbatterien, Anwendungskatalog und Kalender werden zeitlich versetzt alle 180 Sekunden aktualisiert. Fürsorgehinweise folgen dem gewählten Intervall, standardmäßig 45 Minuten, sowie Aufwach- und Sperrereignissen statt 30-Sekunden-Abfragen.

- Unter Einstellungen → Allgemein → Dynamic Island-Stil bietet „Dynamic Island-Optik“ die Optionen „Skeuomorph“ und „Flach“ (Standard); „Skeuomorph“ bietet einen mechanischen Timer mit skalierter Metallwalze und festem Zeiger, einstellbar durch Ziehen oder Scrollen, bewahrt dabei die klaren Button-Formen der Insel und ergänzt feine Glas-Schattierung, dezente Leuchtakzente beim Zeigen oder Aktivieren sowie eine Vertiefung beim Drücken; Glanzlichter bleiben dezent. Bei laufendem oder pausiertem Timer lässt sich die Dauer nicht mit der Walze ändern. „Bildschirm reinigen“ breitet Schwarz vom Klickpunkt über den gesamten Bildschirm aus (sofort bei „Bewegung reduzieren“); „Display aktiv halten“ behält im skeuomorphen Stil Sonne und Text links sowie einen weichen goldenen Lichtfluss rechts, mit dezenter Dauerbewegung nur im aktiven Zustand und Stillstand bei „Bewegung reduzieren“.
- Doppelklicke auf den Inhalt eines Eintrags im Zwischenablageverlauf, um ihn zu kopieren; in der Zeile erscheint kurz ein Häkchen. Ein Force Touch Trackpad kann zusätzlich leichtes haptisches Feedback geben. Beim Hinzufügen oder Entfernen eines Favoriten erscheint oben eine kurze Bestätigung, auch wenn der letzte Favorit verschwindet. Schnellnotizen nutzt dieselbe bewegliche Glasauswahl wie die Seitenleiste der Einstellungen. Flache Aktionsschaltflächen zeigen beim Drücken einen Hintergrund und werden kleiner; nicht stummgeschaltete Mixer-Prozentwerte haben mehr Textkontrast. Die Zwischenablagefilter stehen mittig in der Titelleiste. Im Modus Liquid Glass zeigt das Ziehen dieselbe farbige Lichtbrechung wie in den Einstellungen. Beim Erweitern der Insel erscheint die Seite direkt, während Modulwechsel ihre Gleit- und Überblendungseffekte behalten. Eine sanfte Farbwelle zeigt die Richtung des Energieflusses in der Batterieansicht. Bei „Bewegung reduzieren“ bleibt der Energiefluss still, die Messwerte werden aktualisiert und flache Schaltflächen behalten den Druckhintergrund ohne Größenänderung. Schlägt nach der Ortung die Suche nach dem Ortsnamen fehl, behält das Wetter die Koordinaten; Abbrechen beendet die Anfrage weiterhin. Beim Nachladen von Verlaufseinträgen liegt die Bildlaufleiste über der Liste und lässt keine leere Spalte frei. Beim Seitenwechsel springt die Liste nach oben. Einzelne gelöschte Einträge werden ausgeblendet; mit „Bewegung reduzieren“ verschwinden sie sofort.
- Unterstützt mehrere Displays, Spaces und gewöhnliche Vollbild-Apps, ohne die aktuelle App zu aktivieren oder ihr den Fokus zu nehmen.
- Bei mehreren angeschlossenen Bildschirmen lässt sich unter Einstellungen → Allgemein → Bildschirmmodi für jeden Bildschirm der Dynamic Island-Modus (Kameraposition oder eigene Position), der Notch-Modus oder das Ausblenden wählen. Bei einem Bildschirm ist diese Einstellung verborgen und die globale Darstellung gilt; beim erneuten Anschließen werden die gespeicherten Einstellungen wiederhergestellt. Aufklappen, Schnellaktionen, Aufnahmen und vorübergehende Meldungen ersetzen nur die Insel auf dem jeweiligen Bildschirm. Wähle die Bildschirme für Aktivitätsmitteilungen unabhängig vom Insellayout. Für jeden Bildschirm mit sichtbarer Insel lässt sich das Material im eingeklappten Zustand separat wählen: Schwarz, Milchglas oder Liquid Glass. Ohne eigene Materialauswahl gilt das globale Material.
- Aktiviere unter Einstellungen → Mitteilungen und Wohlbefinden die Option „Insel im Leerlauf anzeigen“. Im Aussparungsmodus und an der Kameraposition erscheint die Insel ohne Aktivität mit dem gewählten Material für den eingeklappten Zustand. Schalte die Option aus, um die Insel im Leerlauf auszublenden. Inseln an eigenen Positionen bleiben sichtbar. Bei unterschiedlichen Layouts nennt die Einstellung die betroffenen Bildschirme.
- Im verborgenen Zustand gibt es keine dauerhafte transparente Auslösefensterfläche und keine Bildschleife; globale Ereignisüberwachung und Geometrieprüfungen lösen das Aufklappen aus.
- Nutzt ein Systemmaterial und wechselt bei aktivierter Transparenzreduzierung zu einem undurchsichtigen Hintergrund.
- Erkennt eine physische Notch anhand des sicheren Systembereichs; externe Displays ohne Notch erhalten ein Overlay mit demselben Umriss.

Die [Architektur- und Leistungsplanung](mac/Docs/architecture.md) erläutert die Implementierungsentscheidungen.

## Datenschutz und Berechtigungen

zisla fordert eine Berechtigung erst an, wenn eine aktivierte Funktion sie erstmals benötigt. Module können jederzeit in den Einstellungen deaktiviert und Berechtigungen in den macOS-Systemeinstellungen widerrufen werden. Der Ring unter Einstellungen → Berechtigungen zeigt die Anzahl erteilter Berechtigungen im Verhältnis zur Gesamtzahl.

| Bereich | Grenze |
| --- | --- |
| KI-Aktivität | Liest nur strukturierte Ereignisse und lokale Aktivitätsmetadaten. Prompts und Antwortinhalte werden niemals gelesen. |
| Zwischenablage und Dateien | Verlauf und Schnellaktionen haben separate lokale Schalter; Schnellaktionen steuern die lokale Linkerkennung in der Zwischenablage sowie abgeschlossene Browserdownloads und empfangene AirDrop-Dateien unabhängig vom Downloadfortschrittschalter. Die Erkennung läuft vollständig auf dem Gerät; Links und Aktionen werden erst nach ausdrücklichem Klick oder Auslöserdruck geöffnet beziehungsweise ausgeführt. Die Übergabe nutzt sicherheitsbezogene Lesezeichen und kopiert die Originaldatei nicht. |
| Notizen, E-Mail und Sprache | Notizen und E-Mail nutzen AppleScript/JXA mit Automatisierungsberechtigung. Sprachaufnahme läuft nur während aktiver Nutzung; die Transkriptaufbereitung sendet Text ausschließlich an das gewählte lokale Modell, den entfernten Anbieter oder das CLI-Profil. |
| Browserdownloads und Medien | Nutzt öffentliche macOS-Dateifortschrittsinformationen, MediaRemote-Metadaten und Core-Audio-Ausgabestatus. Browser-Verlaufsdatenbanken werden nicht gelesen. Fehlen synchronisierte Liedtexte, sendet die App Titel und Interpret an LRCLIB; ohne passenden Treffer fragt sie zusätzlich NetEase Cloud Music, Kuwo Music, Kugou Music und QQ Music nach Liedtexten und vollständigen Interpretenangaben. Systemwellenformen und App-Mixing verarbeiten Audio lokal; Aufnahmen speichern Audio nur bei aktivierter entsprechender Quelle. |
| Netzwerk | Wetter, öffentliche IP-Abfrage, Update-Spiegelwahl, Downloads, aktivierte KI-Kontingentprüfungen und Abhängigkeits-/CLI-Installation kontaktieren ihre Dienste. Optionale Übersetzung, Sprachbereinigung und KI-Aufnahmebearbeitung nutzen den gewählten Anbieter oder die CLI. Apple-Spracherkennung kann je nach System und Sprache das Netzwerk verwenden. |

### Berechtigungen nach Funktion

zisla fordert die nötige Freigabe bei der ersten Nutzung an. Haben Sie sie zuvor verweigert, öffnen Sie den entsprechenden Eintrag unter **Systemeinstellungen > Datenschutz & Sicherheit** und erlauben Sie `zisla`; die Namen können sich zwischen macOS-Versionen unterscheiden.

| Berechtigung oder Systemeinstellung | Wann sie nötig ist | Freigegebener Umfang |
| --- | --- | --- |
| Gerätesteuerung und Datenzugriff (in einigen Versionen Bedienungshilfen) | Automatisches Einfügen von Sprachtranskripten in das Textfeld der aktuellen App | Liest und findet Eingabefelder ohne Passwortschutz und überträgt das Transkript über Bedienungshilfen-APIs oder `Cmd+V`. Ohne Freigabe wird es weiterhin in die Zwischenablage kopiert. |
| Mikrofon | Spracheingabe oder Aktivierung des Studiomikrofons | Erfasst das ausgewählte Mikrofon für Aufnahme oder aktiviertes Monitoring. |
| Spracherkennung | Umwandlung aufgenommener Sprache in Text | Verarbeitet nur aktiv aufgenommene Sprache. Spracheingabe benötigt sowohl Mikrofon- als auch Spracherkennungsfreigabe. |
| Festplattenvollzugriff | E-Mail-Anzeige, während Mail.app nicht läuft | Liest den lokalen Index unter `~/Library/Mail` für Konten, Absender, Betreff, Zusammenfassungen, Zeitstempel und Lesestatus. Dieser Zugriff auf den Mail-Index benötigt die Freigabe. |
| Automation | Mail.app-Nachrichten lesen, verfassen, beantworten, markieren oder löschen; Apple Notizen lesen und schreiben | Erlaubt zisla die Steuerung der betreffenden System-Apps. Mail- und Notizenfreigaben lassen sich getrennt widerrufen. |
| Kalender; Erinnerungen | Nutzung des Terminmoduls | Liest und verwaltet Kalenderereignisse und Erinnerungen mit getrennten Freigaben. |
| Ortungsdienste | Wetter am aktuellen Standort | Fragt den Standort einmal ohne dauernde Verfolgung ab. Manuell hinzugefügte Orte benötigen keinen Standortzugriff. |
| Kamera | Spiegel oder Kameravorschau/-aufnahme des Studios | Verwendet die ausgewählte Kamera nur während die entsprechende Funktion aktiv ist. |
| Eingabeüberwachung | Tastaturklänge, Tippstatistik, Tastaturreinigung sowie reine Modifikatortasten- oder Maus-Seitentasten-Kurzbefehle | Beobachtet Ereignisse der aktivierten Funktion; Tippstatistiken bleiben lokal. Gewöhnliche globale Kurzbefehle benötigen diese Berechtigung nicht. |
| Bluetooth | Zubehörbatterien unter System → Batterie | Liest ausschließlich öffentlich verfügbare Batterieinformationen verbundener oder gekoppelter Geräte. |
| Bildschirm- und Systemaudioaufnahme (auf älterem macOS Bildschirmaufnahme) | Screenshots, Fenstervorschauen, Aufnahmen, Systemaudio-Wellenformen und App-Mixer | Liest Bildschirmbilder und gewählte Audioquellen. Aufnahmen speichern aktivierte Quellen lokal; der Mixer benötigt macOS 14.4+. |
| Mitteilungen | Pomodoro-Hinweise | Spielt bei Timerende einen Signalton und zeigt eine lokale Mitteilung. |
| Vom Benutzer gewählte Ordner (keine manuelle Freigabe nötig) | Dateiübergabe, Import/Export oder Downloadordnerwahl | Der Systemdateidialog gibt Zugriff auf den gewählten Ordner. Diese Funktionen benötigen keinen Festplattenvollzugriff. |

Ein Widerruf deaktiviert nur die betreffende Funktion. Bleibt sie nach einer Einstellungsänderung unzugänglich, beenden und öffnen Sie zisla erneut und versuchen es nochmals.

Der [macOS-Leitfaden](mac/README.md) beschreibt das vollständige Berechtigungs- und Netzwerkverhalten.

## Dokumentation

| Dokument | Zweck |
| --- | --- |
| [macOS-Entwicklungsleitfaden](mac/README.md) | Module, KI, Build, Tests, JSONL-Leistungsaufzeichnung für Debug/Release, Berechtigungen und Systemgrenzen. |
| [Website-Leitfaden (Englisch)](../../../web/README.md) | Lokale Entwicklung, Produktionsbuilds und aktuelle Downloadlinks. |
| [Einführungsfilm-Leitfaden (Englisch)](../../../promo/README.md) | Remotion-Vorschau, Rendering, Kompositionen, Musik und Ressourcenlizenzen. |
| [Architektur- und Leistungsplanung](mac/Docs/architecture.md) | Auslösung am oberen Rand, Fensterverhalten, Nebenläufigkeit, Medien und Downloadsicherheit. |
| [CLI-Integrationsreferenz](mac/Docs/cli-reference.md) | `zislactl`-Anbieter, Befehle, Felder und Exit-Codes. |
| [Signatur- und Veröffentlichungsplanung](mac/Docs/releasing.md) | Signierung, Notarisierung, DMGs, Updatekanäle und Veröffentlichungsabnahme. |
| [Beitragsleitfaden](CONTRIBUTING.md) | Entwicklungsumgebung, Branches, Commits und Pull-Request-Anforderungen. |

## Beiträge

Issues und Pull Requests sind willkommen. Lesen Sie zuerst den [Beitragsleitfaden](CONTRIBUTING.md). Melden Sie Sicherheitsprobleme vertraulich über [GitHub Security Advisories](https://github.com/wzz6423/zisla/security/advisories/new), statt ein öffentliches Issue zu öffnen.

## Lizenz

[PolyForm Noncommercial License 1.0.0](../../../LICENSE.md). Nichtkommerzielle Nutzung ist erlaubt; der Verkauf dieser Software oder jede andere kommerzielle Nutzung ist untersagt.
