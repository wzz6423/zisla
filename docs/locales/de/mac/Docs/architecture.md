# Architektur- und Leistungsplanung

**Deutsch** | [Dokumentationssprachen](../../../README.md)

## Auslösung am oberen Rand

Der verborgene Zustand hat kein transparentes Fenster. `PointerEdgeMonitor` installiert globale und lokale `NSEvent`-Beobachter für Mausbewegung und Ziehen; `ScreenLayoutEngine` ermittelt allein geometrisch, ob der Zeiger den 6 px hohen Bereich oben in der Mitte eines Displays betritt.

Jedes Display besitzt eine stabile Kennung aus `NSScreenNumber` und seinem `CGDirectDisplayID`. Das Layout wird an `screen.frame.maxY` verankert und unterstützt deshalb negative Koordinaten, vertikal angeordnete Displays und externe Displays ohne Notch.

Bei mehreren angeschlossenen Bildschirmen lässt sich unter Einstellungen → Allgemein → Bildschirmmodi für jeden Bildschirm der Dynamic Island-Modus (Kameraposition oder eigene Position), der Notch-Modus oder das Ausblenden wählen. Bei einem Bildschirm ist diese Einstellung verborgen und die globale Darstellung gilt; beim erneuten Anschließen werden die gespeicherten Einstellungen wiederhergestellt. Aufklappen, Schnellaktionen, Aufnahmen und vorübergehende Meldungen ersetzen nur die Insel auf dem jeweiligen Bildschirm. Wähle die Bildschirme für Aktivitätsmitteilungen unabhängig vom Insellayout. Für jeden Bildschirm mit sichtbarer Insel lässt sich das Material im eingeklappten Zustand separat wählen: Schwarz, Milchglas oder Liquid Glass. Ohne eigene Materialauswahl gilt das globale Material.

Aktiviere unter Einstellungen → Mitteilungen und Wohlbefinden die Option „Insel im Leerlauf anzeigen“. Im Aussparungsmodus und an der Kameraposition erscheint die Insel ohne Aktivität mit dem gewählten Material für den eingeklappten Zustand. Schalte die Option aus, um die Insel im Leerlauf auszublenden. Inseln an eigenen Positionen bleiben sichtbar. Bei unterschiedlichen Layouts nennt die Einstellung die betroffenen Bildschirme.

„Schwebende Inseln im eingeklappten Zustand“ ist standardmäßig deaktiviert. An der Notch oder Kameraposition erscheinen kurzzeitige Hinweise, Kontingente und Downloadfortschritt in seitlichen Kapseln. Pro Seite gibt es höchstens eine Kapsel. Die Mikrofon-Stummschaltung ist ein kurzzeitiger Hinweis. Er folgt der Priorität temporärer Hinweise und verschwindet nach der bestehenden Anzeigedauer automatisch. Für ein stummgeschaltetes Gerät wird kein dauerhaftes Symbol angezeigt. Alle Kapseln sind so hoch wie die Stummschaltkapsel. Länger laufende KI-Aufgaben und Medien bleiben in der Hauptinsel. In beiden Kontingentansichten steht das Symbol des jeweiligen Anbieters in der Mitte des Rings. Die kompakte Ansicht zeigt nur Ring und Symbol, die detaillierte Ansicht zusätzlich Werte. Die Breite der detaillierten Kapsel richtet sich nach ihrem Inhalt. Das Haustier rückt auf seiner Seite nach außen. Bei der Animation im iPhone-Stil bewegt sich die Kapsel von der Hauptinsel weg. Der Verbindungssteg dehnt sich, ist an der Hauptinsel dicker und verjüngt sich zur Kapsel, links und rechts spiegelbildlich, bevor er sich einschnürt und abreißt. In Ruhe ist die Kapsel vollständig getrennt. Beim Ausblenden läuft die Bewegung rückwärts und die Kapsel verbindet sich wieder mit der Hauptinsel. Die Kapseln bleiben in Screenshots sichtbar. Alle schwebenden Inseln und temporären Stege übernehmen das gewählte Material im eingeklappten Zustand — Schwarz, Milchglas oder Liquid Glass — einschließlich der Auswahl pro Display.

In Debug-Builds speist `ZISLA_DEBUG_COLLAPSED_BUBBLES=1 make run` simulierte KI-Aktivität, Kontingente und Downloads ein. `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed make update` zeigt detaillierte Kontingentwerte. `make run` und `make update` geben diese Umgebungsvariable nur an Debug-Builds weiter. Mit `ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1 make update` wird dieselbe Ein- und Ausblendbewegung mit einer Pause zwischen den Phasen wiederholt. Zusammen mit `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed` werden Kontingentwerte angezeigt. Die Animation ändert die macOS-Einstellung „Bewegung reduzieren“ nicht.

## Fenster

Die Hauptinsel behält ein einziges `.borderless + .nonactivatingPanel`:

- Es nutzt die Ebene `.statusBar` und überdeckt weder Systemsperrbildschirm noch Systemmenü.
- `.canJoinAllSpaces + .fullScreenAuxiliary` unterstützt Spaces und gewöhnliche Vollbild-Apps.
- Aufklappen beim Zeigerkontakt ruft niemals `NSApp.activate` auf und nimmt der aktuellen App deshalb nicht den Fokus.
- Der verborgene Zustand verwendet `orderOut`, sodass kein transparentes Fenster den Menüleistenbereich belegt.

Linke und rechte Mitteilungsfenster werden bei Bedarf erstellt und sofort verborgen, wenn ihre Warteschlangen leer sind.

Desktop-Karten verwenden nicht aktivierende Panels. Standardmäßig liegen sie über den Desktop-Symbolen und unter gewöhnlichen Fenstern. Zisla speichert Anheftungen in desktop-pins im Ordner für Anwendungsdaten. Für Ablage, Notizen und Kalender bleiben Verweise auf die Originale erhalten. Einträge der Zwischenablage erhalten eine lokale Kopie.

Die Befehlspalette verwendet ein eigenes Panel ohne App-Aktivierung. Beim gezielten Öffnen erhält es den Tastaturfokus. Ist die Integration aktiv, übergibt die Auswahl die UUID als separates Argument an `/usr/bin/shortcuts`. Zisla erfasst die Palette in den Bildschirmaufnahmen und schließt das Panel, bevor es die Bereichsauswahl anzeigt.

## LAN-Übertragung

Die Übergabeablage öffnet den HTTP-Listener erst beim Start der Freigabe. Er bindet eine IPv4-Adresse von WLAN oder Ethernet und prüft das Subnetz der Gegenstelle. Der zufällige Link erlaubt bis zum Ablauf mehrere Downloads der Auswahl. Jeder Download schließt nur seine eigene Verbindung. Bei Ablauf, Abbruch, einem Listener- oder Lesefehler oder Programmende werden Listener und Datei-Handle freigegeben. Temporäre ZIP-Dateien werden nach dem Öffnen aus dem Verzeichnis entfernt.

## Status und Nebenläufigkeit

- AppKit, SwiftUI-Status und Fenstersteuerung bleiben auf `MainActor`.
- Die Bereinigung schließt löschgeschützte Elemente, Kommunikationsdateien wie Sockets und unzugängliche Verzeichnisse anderer Konten aus. Festplattenvollzugriff hebt diese Einschränkungen nicht auf. Geschützte Verzeichnisse werden nicht rekursiv geleert; tatsächliche Zugriffsfehler bleiben sichtbar.
- Beim Beenden werden Tippstatistiken und Aktivitäten des Tagesberichts gespeichert, ohne auf einen blockierten Hardware-Stopp des App-Mixers zu warten. Wird das Mixing bei laufendem zisla ausgeschaltet, wird die Wiedergabe weiterhin vor der Rückkehr wiederhergestellt.
- Die Hintergrundüberwachung öffnet den Deckelsensor und erstellt die Animationsebene nur bei aktivierter Deckelanimation; Deaktivierung oder Sitzungspause stoppt die Abfragen. Medienerkennung und App-Mixing teilen einen Wiedergabemonitor. Inaktive Audioprozesse überspringen Mikrofon-PID-Abfragen.
- Die Bereinigung erfasst nachweislich fehlende Elemente, ohne die Anzahl verschobener Elemente oder freigegebener Bytes zu erhöhen. Ein unterbrochener Papierkorbvorgang wird einmal wiederholt, nachdem die ursprüngliche Dateiidentität und Bereinigungsberechtigung erneut geprüft wurden. Berechtigungsfehler bleiben Fehler.
- Der Debug-LaunchAgent startet mit `make run` oder `make update`, startet nach abnormalem Beenden neu und bleibt nach erfolgreichem Beenden gestoppt. `make stop` entfernt weiterhin die verwalteten Laufzeitressourcen.
- `CodexSessionActivityDetector` prüft jeden gemeinsamen Vorfahrenprozess einmal pro Scan. Ergebnisse werden nicht in den nächsten Scan übernommen, sodass Prozessänderungen erneut geprüft werden.
- Nach einem Dateizugriffsfehler prüft die Bereinigung den aktuellen Festplattenvollzugriff. Nur verweigerter oder noch nicht angefragter Zugriff öffnet den Berechtigungsassistenten; bei vorhandener Freigabe oder unbekanntem Status bleibt der Dateifehler ohne neue Anfrage erhalten.
- `AIStateMonitor` gibt temporäre Foundation-Objekte nach jedem Durchlauf eines Aktivitätsdetektors frei, auch bei Fehlern. Erkennungsergebnisse und überwachte Pfade bleiben danach verfügbar.
- Downloads, Wetter und GitHub-Anfragen verwenden Actors.
- `VideoDownloadFaviconStore` teilt die laufende Anfrage je normalisiertem Host. Das Abbrechen eines Wartenden beendet die gemeinsame Anfrage nicht; nach Abschluss wird ihr Eintrag entfernt. Cache und Reihenfolge der Ausweichversuche bleiben erhalten.
- `FocusModeStatusStore.Reader` verwendet geparstes JSON erneut, solange Dateiidentität, Größe sowie Änderungszeiten für Inhalt und Status unverändert bleiben. Jeder Abruf bewertet den Ablauf weiterhin anhand der aktuellen Zeit. Während der Abfrage wird die Verfügbarkeit nur bei Änderungen veröffentlicht, sodass unveränderte Abfragen keine Aktualisierung der App-Ansichten auslösen.
- Von Hooks geschriebener KI-Status wird durch Dateisystemereignisse des Ordners überwacht. Jede KI-Sitzungsquelle vergleicht Änderungszeit und Größe der neuesten lokalen Sitzungs- oder Aktivitätsdatei und verwendet bei unveränderten Daten den Parsing-Cache erneut.
- Automatische Erkennung liest nur strukturierte Ereignisse, feste Statusmarker und Aktivitätsmetadaten zur Aufgabenstatusbestimmung. Prompts und Antwortinhalte werden nicht gelesen; ein Anbieterparserfehler blockiert andere Anbieter nicht.
- KI-Kontingente werden für jeden Anbieter getrennt abgefragt. Die Gemini- und Claude/GPT-Kontingente von Antigravity behalten eigene Rücksetzungsfenster und Warnungen. Das normale Chat-Kontingent von Gemini App nutzt das gespeicherte Web-Cookie desselben Google-Kontos; Gemini CLI behält die lokale OAuth-Quelle. Fehlende Kontingente werden nie geschätzt. „Warnung bei niedrigem Kontingent“ erscheint vorübergehend und schließt sich automatisch. Aktiviere „Dauerhafte Kontingentinformationen“ unter Einstellungen → AI, damit das Kontingent sichtbar bleibt. Diese Option ist für Inseln an einer benutzerdefinierten Position sowie im Aussparungsmodus oder an der Kameraposition verfügbar, wenn „Schwebende Inseln im eingeklappten Zustand“ aktiviert ist. Die dauerhafte Anzeige bleibt nach dem Ende von KI-Aufgaben aktiviert.
- Einklappverzögerungen nutzen abbrechbare `Task`s und einen Generations-Token, damit eine alte Aufgabe keine bereits wieder geöffnete Insel verbergen kann.
- Im verborgenen Zustand gibt es weder `TimelineView` noch 60-Hz-Timer oder dauerhaft eingereichte Animationen.
- Der Abgleich gespeicherter Inhalte in Schnellaktionen (`ClipboardAssistantSavedContentMatcher`) läuft verzögert nur dann, wenn kein spezifischerer Detektor greift, durchsucht Schnellnotizen und den SQLite-Zwischenablageverlauf in der gewählten Priorität ohne identische Selbsttreffer, prüft vor stillem Zugriff auf Apple Notizen die vorhandene Automationsberechtigung (kein Dialog, kein App-Start) und unterdrückt beim Kopieren eines Treffers erneutes Auslösen über den Pasteboard-`changeCount`.

## Medienerkennung

MediaRemote liefert Titel, Cover, Fortschritt und Steuerung. Prozessobjekteigenschaften von Core Audio 14.4+ bestätigen aktive Ausgabestreams und liefern bei fehlenden Metadaten eine Ersatzquell-App. Prozesslisten und Ausgabestatus verwenden Eigenschaftsbeobachter und begrenzte regelmäßige Überprüfung; Audioinhalte werden niemals aufgenommen, und Bildschirmaufnahme- oder Bedienungshilfenberechtigung wird nicht angefordert. Pausierte, gestoppte und stumme Quellen bleiben nicht im Medienbereich. Core-Audio-Listener für Prozessliste und Ausgabe werden außerhalb des Hauptthreads seriell registriert und entfernt; Ergebnisse veralteter Sitzungen werden verworfen.

## Aufnahme und Anwendungsmixing

Bildschirmaufnahme und Anwendungslautstärkemixer sind von der Metadatenerkennung getrennt. Aufnahmen verlangen Bildschirmaufnahmefreigabe und die Berechtigungen aktivierter Mikrofon-/Kameraquellen, speichern ausgewählte Medien lokal und verwalten Projekte im gewählten Aufnahmeordner. Der App-Mixer nutzt Core-Audio-Taps unter macOS 14.4+ und benötigt Systemaudioaufnahmeberechtigung.

GIF-Exporte mit einer oder mehreren Spuren lesen und komponieren Frames über `RecordingExportFrameProviding`. `RecordingExportGIFWriter` vereinheitlicht Frame-Schleife, Fortschritt und Abschluss; Ausgabe- und Speicherregeln bleiben unverändert. Die GIF-Komprimierung nutzt eine feste Nachschlagetabelle von 32 KiB für die begrenzten 12-Bit-Codes; Palette, Zeitsteuerung und Abbruchprüfungen bleiben erhalten.

Der MP4-Export wird auch dann abgeschlossen, wenn der Ton vor dem Video endet; die gesamte bearbeitete Dauer und stille Abschnitte bleiben erhalten.

Die Ersatzanzeige für Lautstärke und Helligkeit benötigt Eingabeüberwachung und Bedienungshilfen. Tastaturrückmeldungen benötigen Eingabeüberwachung. App-Lautstärke benötigt die Systemaudioaufnahme. Den Berechtigungsstatus und den Zugang zu den Systemeinstellungen findest du unter Einstellungen → Berechtigungen. Hinweise zur Kamera- und Mikrofonnutzung erscheinen in der eingeklappten Insel. Die Nutzungshinweise lesen nur den Aktivitätsstatus. Ein rot durchgestrichenes Mikrofon zeigt an, dass der Standardeingang nachweislich stummgeschaltet ist. Bei geöffnetem Mixer und aktivierter Mikrofon-Stummschaltung zeigt eine bereits erteilte Mikrofonberechtigung einen horizontalen Pegelmesser, dessen Segmente mit der Sprechlautstärke aufleuchten und sonst grau bleiben. Die Erfassung endet beim Schließen der Seite, Deaktivieren der Steuerung, Stummschalten, Sperren des Bildschirms oder Entziehen der Berechtigung. Es wird kein Audio gespeichert. Der Pegelmesser füllt die verfügbare Zeilenbreite mit schmalen Segmenten. Über das Mikrofonsymbol schaltest du das Mikrofon stumm oder wieder ein. Der Mikrofon-Nutzungshinweis zeigt links ein weißes Symbol und rechts nur “In Verwendung”, ohne Schließen-Schaltfläche. Kurze Unterbrechungen des Aktivitätsstatus lösen den Hinweis nicht erneut aus. Bei ausgeklappter Insel erscheint die Rückmeldung zum Stummschalten und Aufheben der Stummschaltung innerhalb der Insel. Die Mikrofonanzeige zeigt den Eingabestatus: aus bei Stummschaltung und an nach dem Aufheben der Stummschaltung.

## Materialien

Unter Einstellungen → Allgemein → Dynamic Island-Stil bietet „Dynamic Island-Optik“ die Optionen „Skeuomorph“ und „Flach“ (Standard); „Skeuomorph“ bietet einen mechanischen Timer mit skalierter Metallwalze und festem Zeiger, einstellbar durch Ziehen oder Scrollen, bewahrt dabei die klaren Button-Formen der Insel und ergänzt feine Glas-Schattierung, dezente Leuchtakzente beim Zeigen oder Aktivieren sowie eine Vertiefung beim Drücken; Glanzlichter bleiben dezent. Bei laufendem oder pausiertem Timer lässt sich die Dauer nicht mit der Walze ändern. „Bildschirm reinigen“ breitet Schwarz vom Klickpunkt über den gesamten Bildschirm aus (sofort bei „Bewegung reduzieren“); „Display aktiv halten“ behält im skeuomorphen Stil Sonne und Text links sowie einen weichen goldenen Lichtfluss rechts, mit dezenter Dauerbewegung nur im aktiven Zustand und Stillstand bei „Bewegung reduzieren“.

macOS 26 nutzt eine einzelne SwiftUI-`glassEffect`-Ebene; macOS 14/15 nutzen eine einzelne `NSVisualEffectView`. Transparenzreduzierung schaltet auf einen undurchsichtigen Hintergrund um. Die Insel stapelt keine mehreren Unschärfe- oder Materialebenen.

Wenn du einen Eintrag aus dem Verlauf der Zwischenablage kopierst, erscheint in der Zeile kurz ein Häkchen. Ein Force Touch Trackpad kann zusätzlich ein leichtes haptisches Feedback geben. Bei aktivierter Option „Bewegung reduzieren“ bleibt die Anzeige des Energieflusses der Batterie unbewegt. Die Messwerte werden weiterhin aktualisiert.

## Sicherheitsgrenze für Downloads

Swift startet `yt-dlp` mit `Process.executableURL` und einem Argumentarray; die URL ist immer ein eigener argv-Wert nach `--`. Laufzeitkonfiguration, Plugins und exec sind deaktiviert, Ausgabepipes werden gleichzeitig geleert und Fortschritt über einen JSON-Sentinel ausgewertet.

Eine Aufgabe ist nur erfolgreich, wenn Exit-Code 0 vorliegt, der Ausgabepfad existiert und der aufgelöste Pfad im freigegebenen Verzeichnis bleibt. Jede Aufgabe bereinigt nur ihr eigenes nach UUID benanntes temporäres Verzeichnis.

## Updateprüfungen und Downloads

Der gewählte Updatekanal ermittelt einmal pro App-Lauf den öffentlichen Ausgangsländercode und verwendet dann Sparkle, um den signierten Appcast des installierten Builds abzurufen, das referenzierte ZIP über HTTPS herunterzuladen, EdDSA-Archiv- und Feed-Signaturen vor Entpacken zu prüfen, die App zu ersetzen und neu zu starten. `CN` beginnt mit Gitee, `update-release` für Release und `preview` für Preview, und versucht den passenden GitHub-Feed einmal; andere Ländercodes beginnen mit GitHub und versuchen Gitee einmal. Fehlende Abfrage erhält Gitee zuerst; jeder Feed verweist auf ein signiertes ZIP auf seinem eigenen Host. Ein Release stellt neben dem gemeinsamen `appcast.xml` einen Appcast je Architektur bereit. Eine Einzelarchitekturinstallation fragt die eigene Slice an, eine übersetzt laufende x86_64-Slice dabei `arm64`, und wird nie durch den Universal-Build ersetzt. Eine Universalinstallation zählt ihre eigenen ausführbaren Slices und bleibt bei `appcast.xml`, das auch ältere Apps vor architekturspezifischen Updates versorgt. Ein Einstellungswechsel betrifft automatische und manuelle Prüfungen und setzt Sparkles nächsten Updatezyklus zurück. Der eingebettete öffentliche Schlüssel enthält keine Kontodaten; der private Signaturschlüssel bleibt im macOS-Schlüsselbund des Release-Verantwortlichen oder einer separat gesicherten privaten Datei.
