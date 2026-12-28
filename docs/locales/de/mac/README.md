# zisla für macOS

Bild-, PDF- und Audiovorgänge zeigen passende Animationen: ein schließendes Schloss beim Verschlüsseln, einen Stempel für Wasserzeichen, schrumpfende Inhalte bei der Dateikomprimierung und veränderte Wellenformen bei der Audiobearbeitung. Die Fortschrittszähler bleiben sichtbar. „Bewegung reduzieren“ hält die Illustration still. Starten Sie im Repository-Stamm `ZISLA_DEBUG_MOTION=processing make update`, um die Einstellungen mit ausgewählten Bildwerkzeugen zu öffnen. Jede Vorgangsseite zeigt ihre Verarbeitungsanimation. Wechseln Sie in der Seitenleiste zwischen Bild-, PDF- und Audiowerkzeugen, um alle 49 Animationen zu sehen. Dieser Modus verarbeitet keine Dateien. `make update` ohne Variable stellt das normale Verhalten wieder her.

**Deutsch** | [Dokumentationssprachen](../../README.md)

Dieses Verzeichnis enthält die macOS-Implementierung von zisla. Bewegen Sie den Zeiger zur oberen Bildschirmmitte, um die Insel aufzuklappen, und weg, um sie zu verbergen. Die App nutzt AppKit `NSPanel`, SwiftUI und ereignisgesteuerte Dienste ohne dauerhaftes transparentes Auslösefenster und ohne Bildschleife im verborgenen Zustand.

Diese Funktionen entsprechen dem aktuellen Quellcode und umfassen noch nicht veröffentlichte Entwicklungen. Die Versionshinweise Ihrer installierten Version nennen die verfügbaren Funktionen.

Swift-Targets, Bundle-ID, lokaler Datenordner und `zislactl` verwenden alle den Bezeichner zisla. Updates migrieren lokale Daten und Einstellungen älterer Versionen automatisch.

macOS 14 und neuer werden unterstützt. macOS 26 nutzt Liquid Glass; macOS 14/15 greifen auf das native Systemmaterial zurück.

Beim Öffnen der Einstellungen erscheint eine schmale Bildlaufleiste, wenn der Inhalt der Seitenleiste den sichtbaren Bereich überschreitet. Ist der gesamte Inhalt sichtbar, bleibt sie ausgeblendet. Wählen Sie unten in der Seitenleiste der Einstellungen „Beenden“. Ausstehende Tippstatistiken und Aktivitäten des Tagesberichts werden vor dem Schließen gespeichert. Schlägt das Speichern fehl, bleibt die App für einen erneuten Versuch geöffnet.

## Funktionen

### 12 Inselmodule

Wenn eine andere App das Mikrofon verwendet, während es stummgeschaltet ist, zeigt die Insel kurz den Stummschaltungsstatus an.

In derselben Qoder-Zeile lassen sich „International“ und „China“ getrennt auswählen. Titel, Eingabefeld und Aktionen jeder Website-Anmeldung bleiben in einer Zeile. Beim Scrollen werden aufgeklappte Einträge am oberen Rand etwas kleiner und am unteren Rand etwas größer. „Bewegung reduzieren“ deaktiviert diesen Effekt.

| Modul | Umgesetzte Funktionen |
| --- | --- |
| Startseite | Fasst bei Bedarf den aktuellen Pomodoro-Timer, die erste aktive KI-Aufgabe, native Downloads und den Fortschritt mehrerer Browserdownloads zusammen. |
| Tastaturklänge und Statistik | 20 integrierte Tastaturklänge; lokale Tippstatistik, Trends, Anwendungszeitleiste und Heatmap pro Taste lassen sich unabhängig umschalten. |
| Übergabe | Ziehen Sie Dateien, Medien oder Links in den oberen Auslösebereich, um sie in der Ablage zu behalten, im Finder anzuzeigen oder das Teilen-Menü zu öffnen. Abgelegte Screenshots haben blaue Karten doppelter Breite und eine eigene Kategorie mit Bildkopie, PNG-Export und Löschen. Komprimieren Sie ausgewählte Dateien und Ordner zu ZIP, ändern Sie die Größe ausgewählter Bilder oder konvertieren Sie sie in den Bildwerkzeugen und legen Sie erfolgreiche Ergebnisse wieder in die Ablage, oder importieren Sie ausgewählte Bilder, Videos und Audiodateien in die Medienbibliothek des Aufnahmestudios, während dessen aktuelles Projekt und Zeitleiste erhalten bleiben. Intelligentes Schwärzen erkennt ausgewählte sensible Texte lokal auf diesem Mac und deckt sie mit Weichzeichnen oder Mosaik ab. Die Stärke ist einstellbar; Weichzeichnen startet mittel. Mosaik ersetzt den abgedeckten Bereich durch deckende synthetische Blöcke, ohne Originalpixel abzutasten. |
| Zwischenablage | Speichert einen durchsuchbaren lokalen Verlauf, filtert nach Bild, URL und Datei und markiert Favoriten; Verlauf und Schnellaktionen (einschließlich lokaler Linkerkennung) haben unabhängige Schalter. Neue Verlaufsbilder werden zur Texterkennung auf dem Gerät eingereiht; suchen Sie ihren Text, um das Originalbild zu finden, oder klicken Sie mit der rechten Maustaste auf ein Bild, um seinen Text zu erkennen oder zu kopieren. Laufende Erkennung lässt sich abbrechen; Hintergrund-Erkennung kopiert Text nicht automatisch. |
| KI-Überwachung | Bündelt aktive Aufgaben, Status, Token-Trends, Beitrags-Heatmaps und seitliche Hinweise unterstützter CLIs, Desktop-Apps und IDEs. | Einstellungen → AI → Aktivitäts- und Nutzungsüberwachung zeigt nur erkannte Agents und liest deren vorhandene lokale Pfade. Jeder Provider-Schalter steuert die Erfassung seiner Aktivität und Token-Nutzung; Kontingente werden separat eingestellt. Das Deaktivieren der KI-Überwachung beendet ihre Hintergrundarbeit.
| Downloads | Nutzt `yt-dlp` für Video und Audio; ohne `ffmpeg` verpackt AVFoundation kompatible Spuren, und ein schreibgeschützter Bilibili-Ausweichweg steht bereit. Downloads zeigen den Fortschritt in Prozent und beim Abschluss eine Wellenanimation. |
| Terminplan | Zeigt Wetter am aktuellen Standort und bis zu sechs gespeicherten Orten; Kalenderereignisse und Erinnerungen ansehen, erstellen und löschen sowie Erinnerungen abschließen. Die Aktualisierungszeit der Wetterliste steht in der Kopfzeile links neben der Schaltfläche zum Aktualisieren. Bei unvollständigen Wetterdaten ergänzen weitere Quellen das vollständigste Ergebnis. Verfügbare Teilinformationen bleiben erhalten, wenn die übrigen Daten nicht abrufbar sind. |
| E-Mail | Liest ausgewählte Mail.app-Konten, zeigt Posteingänge, markiert Nachrichten als gelesen, beantwortet und verfasst E-Mails und verschiebt sie in den Papierkorb. Der Posteingang wird alle 5 Minuten im Hintergrund aktualisiert. Beim Sammelvorgang werden die Nachrichten der aktuellen Liste als gelesen markiert. Die Mailliste scrollt nur vertikal; lange Absender, Betreffzeilen und Vorschauen werden am Zeilenende gekürzt. Ist die Liste scrollbar, bleibt die Bildlaufleiste sichtbar, ohne die Zeilenbreite zu ändern. Ist die ausgewählte Nachricht noch in der Liste, wird sie beim erneuten Öffnen der Insel wieder angezeigt. | Das Deaktivieren von Mail gibt geladene Nachrichten und Konten im Arbeitsspeicher frei.
| Notizen | Nutzt ausschließlich Apple Notizen als Datenquelle für Anzeige, Bearbeitung, Erstellung und Löschung von Markdown-Notizen mit Live-Vorschau und automatischem Zurückschreiben. |
| Anwendungslautstärkemixer | Unter macOS 14.4+ Lautstärke jeder wiedergebenden App einstellen, stummschalten und merken; benötigt Systemaudioaufnahmeberechtigung. |
| Werkzeuge | Pomodoro-Timer mit einem Signalton und einer lokalen Mitteilung bei Sitzungsende, Wachhaltemodus, Verhinderung von Inaktivitätsruhe, Bildschirm- und Tastaturreinigung, Teleprompter, Kameraspiegel und bestätigtes Leeren des Papierkorbs. Der Timername gilt nur für die aktuelle Sitzung und wird nach deren Ende oder Abbruch auf den Standardnamen zurückgesetzt. In der eingeklappten Insel zeigt eine Sonne an, dass das Display eingeschaltet bleibt. Ein Laptop zeigt an, dass der Mac bei Inaktivität nicht in den Ruhezustand wechselt. Beim Einschalten von „Display aktiv halten“ wird die Einstellung für den Systemruhezustand deaktiviert. Beim Ausschalten wird sie wieder aktiviert, sofern der Timer zum Wachhalten gerade nicht läuft. Die Einstellung bleibt auch nach dem Beenden von zisla aktiv; öffnen Sie zisla erneut und schalten Sie die Funktion direkt aus, um den normalen Ruhezustand wiederherzustellen. Einstellungen → Funktionen → Werkzeuge und Überwachung. Aktiviere „Toolbox“, um „Mac und Display wach (Timer)“ zu verwenden; es gibt keinen separaten Schalter. Öffne die Toolbox und klicke auf „Mac und Display wach (Timer)“. Wähle die Dauer und klicke auf „Start“. Voreingestellt sind 30 Minuten. Die verbleibende Zeit steht in der Toolbox. Der Timer hält das Display eingeschaltet und verhindert den Ruhezustand bei Inaktivität oder geschlossenem Deckel, wenn du „Display aktiv halten“ ausschaltest. Klicke auf ×, um ihn vorzeitig zu beenden, oder warte, bis er abläuft. Bestätige die Administratoranfrage, wenn sie erscheint. Das eingebaute Display kann sich bei geschlossenem Deckel ausschalten. Nach Ablauf, beim Abbrechen, beim Deaktivieren der Funktion oder beim Beenden von zisla macht der Timer seine Änderungen am Ruhezustand rückgängig, sofern „Display aktiv halten“ ausgeschaltet ist. |
| System | Zeigt CPU, GPU, Speicher, Datenträger, Netzwerk, Temperatur und Lüfterstatus; gibt Speicher frei und prüft sicher entfernbaren Cache, Protokolle und temporäre Daten; enthält Batteriezustand und Zubehörladestände. | Verlaufsdiagramme laden den gewählten Datumsbereich; Exporte enthalten weiterhin den vollständigen Verlauf. Konfiguriere den automatischen Wechsel des Energiemodus unter Einstellungen → Systemstatus und Bereinigung → Energiemodus. |

Wie der Spiegel lässt sich der Teleprompter über die Schaltfläche × oben rechts schließen. Beim Schließen des Spiegels oder Teleprompters wird der Werkzeuginhalt aus- und der Inselinhalt eingeblendet. Die Oberfläche bleibt bei Änderungen von Breite und Höhe horizontal zentriert. Bei aktivierter Option „Bewegung reduzieren“ wechselt der Inhalt sofort.

**Systemsteuerung für Ton und Bild**

Einstellungen → Systemeinstellungen für Ton und Bild

Alle Schalter sind standardmäßig eingeschaltet. Unter „Einstellungen → Funktionen → App-Lautstärkemixer“ lässt sich die gesamte Funktion ein- und ausschalten. Auf dieser Seite stellst du jede Funktion einzeln ein, auch die App-Lautstärke. Aktiviere DDC/CI im Menü des externen Monitors. Der Mixer zeigt nur die Regler für Helligkeit und Lautsprecherlautstärke an, die Monitor und Verbindung melden. Wähle unter „Anzeigestil“ zwischen „Eingeklappt“ und „Kompakt ausgeklappt“ für die Lautstärke- und Helligkeitsanzeige. Tastaturbeleuchtung und Feststelltaste haben eigene Schalter. macOS verarbeitet die Tasten, wenn die Anzeige in der Insel nicht verfügbar ist. Jede App zeigt Symbol, Name, Lautstärkeregler und Stummschalttaste in einer Zeile. Externe Displays zeigen links die Lautstärke und rechts die Helligkeit in derselben Zeile. Lautstärke- und Helligkeitsanzeigen folgen der Priorität „Kurzer Hinweis“. Sie ersetzen vorübergehend eingeklappte Inhalte mit niedrigerer Priorität auf dem betreffenden Bildschirm und stellen sie nach Ende der Anzeige wieder her. Aussparungsmodus und Dynamic Island-Modus werden unterstützt.

Control–Option–Command–X schaltet das Mikrofon stumm oder wieder ein. Einen neuen Kurzbefehl kannst du im selben Bereich aufzeichnen. Gespeicherte Kurzbefehle bleiben erhalten. Die Ersatzanzeige für Lautstärke und Helligkeit benötigt Eingabeüberwachung und Bedienungshilfen. Tastaturrückmeldungen benötigen Eingabeüberwachung. App-Lautstärke benötigt die Systemaudioaufnahme. Den Berechtigungsstatus und den Zugang zu den Systemeinstellungen findest du unter Einstellungen → Berechtigungen. Der Ring unter Einstellungen → Berechtigungen zeigt die Anzahl erteilter Berechtigungen im Verhältnis zur Gesamtzahl. Hinweise zur Kamera- und Mikrofonnutzung erscheinen in der eingeklappten Insel. Die Nutzungshinweise lesen nur den Aktivitätsstatus. Ein rot durchgestrichenes Mikrofon zeigt an, dass der Standardeingang nachweislich stummgeschaltet ist. Bei geöffnetem Mixer und aktivierter Mikrofon-Stummschaltung zeigt eine bereits erteilte Mikrofonberechtigung einen horizontalen Pegelmesser, dessen Segmente mit der Sprechlautstärke aufleuchten und sonst grau bleiben. Die Erfassung endet beim Schließen der Seite, Deaktivieren der Steuerung, Stummschalten, Sperren des Bildschirms oder Entziehen der Berechtigung. Es wird kein Audio gespeichert. Der Pegelmesser füllt die verfügbare Zeilenbreite mit schmalen Segmenten. Über das Mikrofonsymbol schaltest du das Mikrofon stumm oder wieder ein. Der Mikrofon-Nutzungshinweis zeigt links ein weißes Symbol und rechts nur “In Verwendung”, ohne Schließen-Schaltfläche. Kurze Unterbrechungen des Aktivitätsstatus lösen den Hinweis nicht erneut aus. Bei ausgeklappter Insel erscheint die Rückmeldung zum Stummschalten und Aufheben der Stummschaltung innerhalb der Insel. Die Mikrofonanzeige zeigt den Eingabestatus: aus bei Stummschaltung und an nach dem Aufheben der Stummschaltung.

Änderungen der Tastaturbeleuchtung zeigen deren Helligkeit in der Insel. Die Tastatur muss das Auslesen des Werts unterstützen. Beim Umschalten von Caps Lock zeigt die Insel den Ein- oder Aus-Zustand.

### LAN-Übertragung

1. Die LAN-Übertragung ist standardmäßig aktiv. Du kannst sie unter Einstellungen → Info → Sonstige → Ablage abschalten. Klicke in der Übergabeablage mit der rechten Maustaste auf eine Datei, einen Ordner oder ein abgelegtes Bildschirmfoto. Öffne bei einer Mehrfachauswahl das Aktionsmenü. Wähle LAN-Übertragung und gib für die Linkgültigkeit 1 bis 60 Minuten ein (Standard: 10). Klicke auf Teilen starten. Das Freigabefenster öffnet sich zentriert auf dem Bildschirm unter dem Mauszeiger und bleibt auch bei Größenänderungen des Inhalts zentriert.
2. Klicke auf Link kopieren, um die URL zu teilen. Scanne auf einem iPhone, Android-Gerät oder Windows-PC im selben vertrauenswürdigen lokalen Netzwerk den QR-Code. Du kannst den kopierten Link auch im Browser öffnen. Klicke auf Herunterladen. Ordner oder mehrere Elemente werden als ZIP geladen.

Du kannst den Link bis zum Ablauf mehrfach verwenden. Wird eines der Geräte vom lokalen Netzwerk getrennt, ist der Link nicht erreichbar. Verbinden sich beide Geräte vor Ablauf wieder mit demselben Netzwerk und behält der Mac seine Adresse, kann der Link wieder funktionieren. Klicke auf die Schließen-Taste in der Titelleiste, drücke Esc oder deaktiviere die LAN-Übertragung, um den Link zu widerrufen. Dateien werden per unverschlüsseltem HTTP übertragen.

### Einfügen in Kopierreihenfolge

Sammle Text, Bilder und Dateien samt Duplikaten. Füge dann jedes Element in der Kopierreihenfolge ein. Die Funktion ist standardmäßig aus. Nach dem Sammeln und nach jedem Einfügen zeigt die Dynamic Island eine Vorschau des nächsten Elements und die Anzahl der verbleibenden Elemente.

Aktiviere Einfügen in Kopierreihenfolge unter Einstellungen → Funktionen → Medien und Dateien. Die Tastenkürzel änderst du unter Einstellungen → Info → Sonstige.

1. Drücke einmal „Sammeln starten oder stoppen“ oder wähle „Sammeln starten“ über das zisla-Menüleistensymbol.
2. Kopiere die Elemente in der gewünschten Reihenfolge und drücke dann dasselbe Tastenkürzel erneut oder beende das Sammeln über die Menüleiste. Die Dynamic Island meldet den Beginn und das Ende des Sammelns sowie jedes hinzugefügte Element.
3. Fokussiere ein Ziel, das Einfügen unterstützt, und wähle pro Element einmal „Nächstes Element einfügen“ in der Menüleiste oder drücke das zugehörige Kürzel. Nutze die Menüleiste oder das Kürzel „Warteschlange leeren“, um verbleibende Elemente zu löschen.

Die Standardkürzel sind ⌃⇧⌘D für „Sammeln starten oder stoppen“, ⌃⇧⌘P für „Nächstes Element einfügen“ und ⌃⇧⌘R für „Warteschlange leeren“. Jedes Tastenkürzel erfordert Control, Shift, Command und einen freien Buchstaben und lässt sich jederzeit löschen. Ungültige, kollidierende oder nicht verfügbare Kürzel werden automatisch geleert und in der Dynamic Island gemeldet. Command+V bleibt das Systemkürzel zum Einfügen. Zum Einfügen benötigt zisla die macOS-Bedienungshilfen. Command+V fügt in das aktuelle Eingabefeld ein, auch in Passwortfelder und eigene Editoren. Beim Sammeln werden Quell-Apps, die in den Schnellaktionen ausgeschlossen sind, sowie als privat oder vorübergehend markierte Kopien übersprungen.

Schnellaktionen für kopierte Inhalte pausieren beim Sammeln und werden beim nächsten Kopieren danach wieder aktiv. Die Warteschlange bleibt im Arbeitsspeicher. Beim Ausschalten wird sie geleert. Ändern sich Ziel oder Zwischenablage vor dem Senden oder schlägt das Senden fehl, bleibt das Element für einen neuen Versuch erhalten. Eine neuere Kopie hat Vorrang. Zwischen zwei Prüfungen überschriebene Kopien lassen sich nicht wiederherstellen.

### Modulübergreifende Funktionen

- **Desktop-Anheftungen** — Einstellungen → Funktionen → Fenster → Desktop-Anheftungen. Klicke mit der rechten Maustaste auf ein Element in „Ablage“, „Verlauf der Zwischenablage“, „Schnellnotizen“ oder „Kalenderereignisse“ und wähle „An den Desktop anheften“. Ziehe die Karte an der Kopfzeile. Ziehe am Griff unten rechts oder am Kartenrand, um die Größe der Karte zu ändern. Bilder behalten ihr ursprüngliches Seitenverhältnis. Ziehe die Vorschau einer angehefteten Datei in den Finder oder in eine andere App. Markiere Text in der Karte und drücke Command+C, um ihn zu kopieren. Klicke auf eine Karte, um sie hervorzuheben. Klicke auf eine freie Stelle auf dem Schreibtisch, um alle Karten hervorzuheben. Wenn du zu einem App-Fenster zurückkehrst, zeigen die Karten bei aktivierter Transparenz ab macOS 26 Liquid Glass und unter älteren Versionen einen Milchglaseffekt. Verkürzte Vorschauen zeigen den Anfang und das Ende des Textes. Klicke auf die Karte und scrolle darin, um den langen Text vollständig zu lesen. Wähle „Bearbeiten“, um den vollständigen Inhalt zu bearbeiten. Drücke beim Bearbeiten von Kartentext Befehlstaste+S oder Befehlstaste+Return zum Speichern oder Esc zum Abbrechen. Kopiere mit Command+C und füge mit Command+V ein. Mache Änderungen mit Command+Z rückgängig und stelle sie mit Command+Shift+Z wieder her. Wähle „Immer im Vordergrund“, um die Karte vor den App-Fenstern zu halten. Wähle „Nicht mehr oben halten“, um sie auf den Desktop zurückzubringen. Wähle „Schließen“, um eine Karte zu entfernen. Schalte „Desktop-Anheftungen“ aus, um alle Karten auszublenden. Schalte die Funktion wieder ein, um die Karten wiederherzustellen. Schließe die Karte mit Command+W. Beim Speichern einer bearbeiteten Zwischenablagekarte wird die Karte aktualisiert und ein neuer Verlaufseintrag hinzugefügt. Änderungen an Ablagetexten, Schnellnotizen und Kalendereinträgen werden im Original gespeichert. Bilder, Videos und andere Dateien sind schreibgeschützt.
- **Aktuelle Wiedergabe:** MediaRemote zeigt Cover, Titel, Fortschritt, laufenden Liedtext und Steuerung; Core Audio erkennt ersatzweise die tatsächliche Audioquelle. Pausierte, gestoppte und stumme Quellen werden verborgen.
- **Browserdownloads:** Zeigt Quelle und Fortschritt für Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera und Arc auf der Startseite, im eingeklappten Zustand und in seitlichen Hinweisen. Eine `.crdownload`-Datei im temporären Systemordner allein löst keine Downloadanzeige aus.
- **Spracheingabe:** Unterstützt Umschalt- oder Push-to-talk-Kurzbefehle, eigene globale Kurzbefehle, Systemspracherkennung, lokale oder entfernte Transkriptaufbereitung und lokalen Aufnahmeverlauf. Das optionale offizielle Plugin „LipSense“ (`dev.zisla.lip-reading`, standardmäßig aus) führt separate lokale Lippenlesemodelle für Englisch und Mandarin. LipSense führt die INT8-ONNX-Inferenz lokal aus und entlädt das inaktive Modell automatisch. Lege Kurzbefehl und Aufnahmemodus unter Einstellungen → Spracheingabe fest. Aktiviere LipSense einmalig unter Einstellungen → Plugins. Die Seite Spracheingabe zeigt den Kombinationsstatus und den Modellzugang. Die System-Spracherkennung unterstützt Chinesisch und Englisch. LipSense bietet Lippenlesemodelle für beide Sprachen an. Das chinesische Modell ist etwa 1,1 GB groß und ausschließlich für nichtkommerzielle Forschung lizenziert. Für das Lippenlesemodell und den Wortschatz verwendet zisla bei der Mac-Region Festlandchina zuerst ModelScope, sonst Hugging Face. Schlägt der Download fehl, versucht zisla die andere Quelle. Laden Sie das Modell unter Einstellungen → Spracheingabe herunter. Der Download läuft nach dem Schließen der Einstellungen weiter. Auf der Dynamic Island zeigt „Start“ den Fortschritt auf einer eigenen Karte Wähle unter Einstellungen → Spracheingabe eine Sprache oder folge dem System. Lade jedes Lippenlesemodell einzeln herunter. Wenn das passende Modell installiert und der Kamerazugriff erlaubt ist, kombiniert LipSense Audio und Lippenlesen bei der globalen Spracheingabe, in Glider und in Luma / Orbit. Zudem stehen in den Spracheingabe-Einstellungen der Standardmodus sowie optionale Kurzbefehle für kombiniert, nur Sprache und nur Lippenlesen bereit. Die Mandarin-Gewichte sind ausschließlich für nicht kommerzielle Forschung bestimmt.
- **Schnellaktionen:** Nach jedem Kopieren erscheint eine kleine Inselmitteilung mit ausführlicher Vorschau und passenden Folgeaktionen: Links öffnen, Dateien im Finder zeigen, mit wählbarer Suchmaschine suchen, übersetzen, berechnen, Termine aus erkannten Daten anlegen und langen Text oder Bilder speichern. Nach Browserdownload oder AirDrop-Empfang öffnet derselbe Kurzbefehl den Zielordner; dies wird unabhängig vom Downloadfortschritt durch Schnellaktionen gesteuert. Erkennt URLs, Dateipfade, E-Mail-Adressen, Telefonnummern, CSS-Farben mit Farbvorschau, Rechenoperationen, Datum und Uhrzeit, Text in anderer Systemsprache, Code, einfachen Text mit Zählwerten, Bilder mit Miniaturen und Dateireferenzen. Auslöser sind Aktionsschaltflächen, der zusätzliche Standardkurzbefehl Command+N oder konfigurierte Modifikatortasten/Maus-Seitentasten. Außerdem gibt es eine standardmäßig ausgeschaltete Kopiergeste mit gehaltenem linken und gedrücktem rechten Mausknopf, eine App-Sperrliste, Erkennungsschalter pro Typ und einen schlanken Erinnerungsmodus.
  „Hinweis, wenn macOS eine App nicht öffnen kann“ ist standardmäßig aktiviert und benötigt Zugriff auf die Bedienungshilfen.
  Wähle die Suchmaschine unter Einstellungen → Schnellaktionen → Suchmaschine. Wenn macOS auf die Region Festlandchina eingestellt ist, ist die Yuanbao-Suche der Standard. In anderen Regionen ist es Google. Ein Upgrade übernimmt die gespeicherte Auswahl.
  Schnellaktionen unterstützen „Schnellnotizen- und Zwischenablage-Abgleich“: Beim Kopieren eines Begriffs werden Schnellnotizen und der Zwischenablageverlauf gemäß der unter Einstellungen → Schnellaktionen festgelegten Abgleichspriorität (Schnellnotizen zuerst oder Zwischenablage zuerst) nach passenden Einträgen durchsucht (identische Selbsttreffer werden ausgeschlossen). Die Standardaktion kopiert den Treffer ohne erneutes Auslösen in die Zwischenablage, damit du ihn selbst einfügen kannst.
- **CLI- und Skills-Verwaltung:** Erkennt, installiert, aktualisiert und entfernt verbreitete KI-CLIs und verwaltet lokale Skills in den Einstellungen.
- **Desktop-Haustiere:** Unter „Einstellungen → Haustier“ sehen Sie integrierte und importierte Tiere in der Vorschau. „Festes Haustier“ zeigt immer dasselbe Tier. „Zufälliger Wechsel“ lost standardmäßig unter allen Tieren aus. Unter „Haustiere für die Auslosung“ schränken Sie die Auswahl ein. Der Wechsel erfolgt standardmäßig um Mitternacht nach Ortszeit. Wählen Sie beim Wechselintervall „Eigen“, um eine Dauer zwischen 1 Sekunde und 99:59:59 einzustellen. Voreingestellt ist 1 Stunde. Platzieren Sie das Tier links oder rechts der Insel. Wenn Sie die Insel auf einem Bildschirm ausklappen, bleiben die Haustiere auf den anderen Bildschirmen an ihrem Platz. Prüfen Sie vor dem Import eines Haustiers die Vorschau des ersten Bildes. Die Tiere bleiben in einem Raster mit 6 Spalten sichtbar; importierte Tiere stehen zuerst, und der 300 Punkte hohe Bereich lässt sich vertikal scrollen. Importieren Sie Tiere oben in diesem Bereich und entfernen Sie importierte Tiere über ihre Karten. Ausgewählte Karten verwenden dieselbe neutrale Liquid-Glass-Oberfläche wie die Darstellungseinstellungen. Die innere Bildlaufleiste bleibt sichtbar; oben und unten gelten dieselben Ausblend- und Skalierungseffekte wie auf der Einstellungsseite. Bei der Zufallsrotation steht Wechselintervall direkt unter Haustiermodus, gefolgt von der Seitenwahl. Bei der Zufallsrotation wird Alle auswählen zu Alle abwählen, sobald alle Tiere ausgewählt sind. Eine leere Auswahl blendet das Tier aus, bis Sie wieder eines auswählen.
- **Updates:** Der gewählte Release- oder Preview-Kanal ermittelt einmal pro App-Lauf den Ländercode des öffentlichen Netzausgangs. `CN` prüft zuerst den signierten Gitee-Appcast und versucht GitHub einmal; andere Ländercodes prüfen GitHub zuerst und versuchen Gitee einmal. Bei fehlender Abfrage bleibt Gitee zuerst. Sparkle lädt, prüft, installiert und startet Updates neu. Ein Kanalwechsel gilt für automatische und manuelle Prüfungen. Automatische Versionsprüfungen für App und CLIs laufen täglich; die CLIs teilen einen Zeitplan. Manuelle Prüfungen bleiben verfügbar. Einstellungen → Feedback und Updates bündelt Rückmeldungen, GitHub- und Gitee-Links, die Update-Richtlinie, Versionsinformationen und Update-Aktionen. Die chronologische Liste der Versionshinweise auf dieser Seite zeigt 3 Versionen pro Seite; der Text folgt der gewählten Sprache aus allen 17 Sprachen. Nach einem Update erscheint nur ein kurzer Hinweis. Öffnen Sie diese Seite für die Versionshinweise; beim Start öffnet sich kein Hinweisfenster automatisch. Mit × lässt sich der Download abbrechen. Sobald das Update bereit ist, wählen Sie „Zum Abschließen des Updates neu starten“. Wähle „Nach Updates suchen“ im kompakten Bedienelement auf dieser Seite und bei einer neuen Version „Update laden“; Suche, Downloadfortschritt und Neustart bleiben auf dieser Seite, ohne separate Updatefenster.
- **Darstellung und Bedienung:** Die Einstellungen folgen dem System oder nutzen helles beziehungsweise dunkles Design. Die Insel unterstützt transparente oder matte Flächen, angeheftetes Aufklappen, mehrere Displays, Spaces und externe Displays ohne Notch. Im Vollbildmodus des Browsers lässt sich die Insel im selben Space öffnen, indem du den Zeiger darüber bewegst. „Schwebende Inseln im eingeklappten Zustand“ ist standardmäßig deaktiviert. An der Notch oder Kameraposition erscheinen kurzzeitige Hinweise, Kontingente und Downloadfortschritt in seitlichen Kapseln. Pro Seite gibt es höchstens eine Kapsel. Die Mikrofon-Stummschaltung ist ein kurzzeitiger Hinweis. Er folgt der Priorität temporärer Hinweise und verschwindet nach der bestehenden Anzeigedauer automatisch. Für ein stummgeschaltetes Gerät wird kein dauerhaftes Symbol angezeigt. Länger laufende KI-Aufgaben und Medien bleiben in der Hauptinsel. In beiden Kontingentansichten steht das Symbol des jeweiligen Anbieters in der Mitte des Rings. Die kompakte Ansicht zeigt nur Ring und Symbol, die detaillierte Ansicht zusätzlich Werte. Das Haustier rückt auf seiner Seite nach außen. Die Kapseln trennen und verbinden sich im iPhone-Stil über Stege, die sich vom dickeren Ende an der Hauptinsel zur Kapsel verjüngen und auf beiden Seiten spiegelbildlich sind, und bleiben in Screenshots sichtbar. Alle schwebenden Inseln und temporären Stege übernehmen das gewählte Material im eingeklappten Zustand — Schwarz, Milchglas oder Liquid Glass — einschließlich der Auswahl pro Display.
- Unter Einstellungen → Allgemein → Dynamic Island-Stil bietet „Dynamic Island-Optik“ die Optionen „Skeuomorph“ und „Flach“ (Standard); „Skeuomorph“ bietet einen mechanischen Timer mit skalierter Metallwalze und festem Zeiger, einstellbar durch Ziehen oder Scrollen, bewahrt dabei die klaren Button-Formen der Insel und ergänzt feine Glas-Schattierung, dezente Leuchtakzente beim Zeigen oder Aktivieren sowie eine Vertiefung beim Drücken; Glanzlichter bleiben dezent. Bei laufendem oder pausiertem Timer lässt sich die Dauer nicht mit der Walze ändern. „Bildschirm reinigen“ breitet Schwarz vom Klickpunkt über den gesamten Bildschirm aus (sofort bei „Bewegung reduzieren“); „Display aktiv halten“ behält im skeuomorphen Stil Sonne und Text links sowie einen weichen goldenen Lichtfluss rechts, mit dezenter Dauerbewegung nur im aktiven Zustand und Stillstand bei „Bewegung reduzieren“. Im skeuomorphen Toolbox-Modul sind die Symbole für Bildschirmreinigung, Tastaturreinigung, Dateibereinigung und Papierkorb im Ruhezustand reinweiß. Die Innenflächen der Symbole für Bildschirm, Tastatur und Papierkorb bleiben bis zum Darüberfahren, zur Aktivierung oder während einer Animation transparent.
- **Voreinstellungen:** Neuinstallationen aktivieren Funktionsmodule standardmäßig. Jede Funktion, eingeklappte Anzeige, seitliche Mitteilung, Menüleistenkennzahl und das Updateverhalten sind einzeln einstellbar; bestehende Installationen behalten ihre Konfiguration.
- Bei mehreren angeschlossenen Bildschirmen lässt sich unter Einstellungen → Allgemein → Bildschirmmodi für jeden Bildschirm der Dynamic Island-Modus (Kameraposition oder eigene Position), der Notch-Modus oder das Ausblenden wählen. Bei einem Bildschirm ist diese Einstellung verborgen und die globale Darstellung gilt; beim erneuten Anschließen werden die gespeicherten Einstellungen wiederhergestellt. Aufklappen, Schnellaktionen, Aufnahmen und vorübergehende Meldungen ersetzen nur die Insel auf dem jeweiligen Bildschirm. Wähle die Bildschirme für Aktivitätsmitteilungen unabhängig vom Insellayout. Für jeden Bildschirm mit sichtbarer Insel lässt sich das Material im eingeklappten Zustand separat wählen: Schwarz, Milchglas oder Liquid Glass. Ohne eigene Materialauswahl gilt das globale Material.
- Aktiviere unter Einstellungen → Mitteilungen und Wohlbefinden die Option „Insel im Leerlauf anzeigen“. Im Aussparungsmodus und an der Kameraposition erscheint die Insel ohne Aktivität mit dem gewählten Material für den eingeklappten Zustand. Schalte die Option aus, um die Insel im Leerlauf auszublenden. Inseln an eigenen Positionen bleiben sichtbar. Bei unterschiedlichen Layouts nennt die Einstellung die betroffenen Bildschirme.

### Eigenständige Werkzeuge und Abläufe

- **Plug-in-Verzeichnis:** Unter Einstellungen → Plug-ins können Sie offizielle Plug-ins und Plug-ins von Drittanbietern nach Name, ID oder URL suchen. Der Katalog liegt in `mac/Resources/PluginDirectory.json`. Importieren Sie einen Ordner oder eine ZIP-Datei. „Ausprobieren“ zeigt die Meldung aus dem Manifest an. „Löschen“ entfernt den lokalen Eintrag. Legen Sie `plugin.json` im Hauptverzeichnis des Ordners ab. In einem ZIP kann das Manifest direkt oder in einem umschließenden Ordner liegen.
- **Glider (offizielles Plug-in, standardmäßig aus):** Aktivieren Sie Glider (vorläufiger Name) unter Einstellungen → Plug-ins. Standardmäßig startet ⌃⇧A die Spracheingabe, ⌃⇧B die Texteingabe und ⌃⇧C die Zielauswahl. Das Eingabefeld erscheint mittig unter der Dynamic Island. Das Eingabefeld schlägt den nächsten Schritt anhand des lokalen Kontexts und Verlaufs vor; zum Übernehmen Tab drücken. Auf einem Mac mit Apple-Chip und macOS 27 oder neuer laden Sie Qwen3-VL 2B unter Einstellungen → Glider herunter. Auf der Dynamic Island zeigt „Start“ für jeden Download eine eigene Fortschrittskarte. Glider öffnet die angegebene App und prüft vor jedem Schritt das Bild und die zugänglichen Bedienelemente des Zielfensters. Den Status von Glider sehen Sie unter KI-Info → Aufgabe ausführen. Wählen Sie ein bildfähiges lokales Modell oder einen API-Key-Kanal, um Ihren Mac per Text oder Sprache (`⌘D` bei fokussiertem Fenster) anzuleiten oder zu steuern. Erfordert Bildschirmaufnahme- und Bedienungshilfen-Rechte. Das Modell erhält nur ein Bild des Zielfensters. Bildanfragen blockieren HTTP-Weiterleitungen, sensible Aktionen erfordern standardmäßig eine Bestätigung und einmaliges Drücken von Esc schließt Glider und stoppt die Aufgabe nur, wenn das Glider-Panel den Tastaturfokus hat. Standardmäßig deaktiviert. Nutzt die offizielle ID `dev.wzz.zisla.desktop-assistant`, die lokale Manifeste nicht überschreiben können. Die Aktionsgeschwindigkeit bietet Langsam, Ausgewogen (Standard) und Schnell. Glider läuft weiter, während Sie andere Apps verwenden. Esc stoppt die Aufgabe nur, wenn das Glider-Panel den Tastaturfokus hat. Spracheingabe transkribiert nur ohne Audiodatei zu speichern. Unterstützt OpenAI-kompatibel, OpenAI Responses, Anthropic-kompatibel und Gemini-kompatibel. Sensible Aktionen (Senden, Absenden, Löschen, Kaufen, Teilen, Terminal/Einstellungen/Passwörter, Eingabe/Löschen/Speichern/Schließen, Ziehen oder vom Modell markierte Schritte) warten auf Bestätigung. Sichere Eingabe, Bildschirmsperre, Ruhezustand und Displaywechsel stoppen die Aufgabe; Zisla wird bei der Aufnahme ausgeschlossen. Aktivierte Plug-ins mit eigener Seite erscheinen in der Gruppe Plug-ins unter Sonstige. Wählen Sie unter „Aktionsfreigabe“ die Option „Intelligente Freigabe“ (Standard) oder „Direkt ausführen“. Spracheingaben warten eine kurze Pause bis zur endgültigen Transkription ab, bevor sie gesendet werden, und hören nach Abschluss weiter auf den nächsten Sprachbefehl, bis Sie Glider stoppen oder schließen.
  - „Aktionscursor anzeigen“ (`showCursor`) ist standardmäßig aktiviert und zeigt Ziel und aktuellen Schritt an. Die Anzeige erscheint nicht in Bildschirmaufnahmen und verschwindet bei Stopp, Esc oder sicherer Eingabe.
  - In unterstützten Apps kann Glider im Hintergrund arbeiten. Es sendet Eingaben nur an das bestätigte Ziel, ohne den Mauszeiger zu bewegen. Kann Glider das Ziel nicht bestätigen, stoppt die Aktion.
  - Wählen Sie ein Ziel und geben Sie „click here 10 times“ oder „keep clicking here“ ein. Während Glider klickt, können Sie eine neue Anweisung oder „pause“, „resume“ oder „stop“ eingeben. Bei einem Start per Sprache hört Glider während der Klicks weiter zu. Klappen Sie das Panel ein, um das Mikrofon stummzuschalten.
  - Klicken Sie in den Glider-Einstellungen auf „Skill importieren“ und wählen Sie eine Datei (`.md`/`.markdown`/`.txt`) oder einen Ordner aus. Sie können jeden Skill einzeln aktivieren, deaktivieren oder löschen. Geben Sie im optionalen YAML-Kopf unter `apps` App-Namen oder Bundle-IDs an. Ein leeres Feld gilt für alle Apps. Skills geben nur Tipps. Die Regeln für Sicherheit, Datenschutz und Bestätigung bleiben gültig.
- **Luma · Agent-Chat** (`dev.zisla.agent-chat`) Offizielles Plug-in, standardmäßig aus. Unter Einstellungen → Plug-ins aktivieren und über die Luma-Seite in Dynamic Island oder die Befehlspalette öffnen. Werkzeuge laufen automatisch mit ausklappbarem Verlauf für Eingaben und Ergebnisse; wenn eine Desktop-Aktion nötig ist, ruft `operate_mac` den aktivierten und eingerichteten Glider automatisch gemäß dem Berechtigungsmodus des Chats auf, und pro Chat sind Denktiefe (oder aus), Kontextfenster und 3 Berechtigungsstufen (Jedes Mal fragen / Automatisch genehmigen / Voller Zugriff) einstellbar. Per Rechtsklick umbenennen, nach Finder-Ordnerpfad gruppieren oder archivieren; Wiederherstellung und Löschen erfolgen unter „Archivierte Chats“. Vollständig in eigenem Swift HTTP umgesetzt, mit lokalen Modellen, 4 Remote-Protokollen (OpenAI-kompatibel, OpenAI Responses, Anthropic-kompatibel, Gemini-kompatibel) samt Magpie-ähnlichem Editor (Protokollerkennung, Testmodell, Einzelmodell-Test, Mehrfachmodellliste, eigenes/abgerufenes Symbol, API-Schlüssel ein-/ausblenden, erkannte Kontextfenster) sowie lokalen Gateways CC Switch (15721) und magpie (3425) ohne Kopieren von Zugangsdaten. Automationen (geplante Aufgaben) stehen in der Luma-Seitenleiste bereit: einmalig, Intervall (alle N Minuten), täglich und wöchentlich, jeweils mit eigenem Modell, Berechtigungsmodus, Ein-/Ausschalter, „Jetzt ausführen“ und eigenem Chatverlauf (gespeichert in `Luma/sessions.json`). Chats und Archive werden auf diesem Mac gespeichert. Wähle Nachrichtentext aus, um ihn zu kommentieren oder zu beantworten. Verzweige ab einem Gesprächsschritt und füge Bilder und Dateien ein oder hänge sie an. Der Kurzbefehl für einen neuen Chat (Standard: ⌃⇧N) erweitert die Dynamic Island und öffnet den neuen Chat in Luma. Wähle das Modell unter dem Eingabefeld. Mit dem + links fügst du Anhänge hinzu, mit dem Mikrofon neben der Sendetaste diktierst du Text (⌘D). Das Feld wächst von 1 auf 5 Zeilen. Danach kannst du darin scrollen.
- **Orbit · Desktop-Assistenten (vorläufiger Name)** (`dev.zisla.orbit`) Offizielle Erweiterung, standardmäßig aus. In Einstellungen → Erweiterungen aktivieren und auf der Dynamic Island über „Neuer Bot“ Bots mit offiziellen (Offline-official.json) oder Drittanbieter-Vorlagen (third-party.json) anlegen. Jeder Bot hat einen dauerhaften Chat, ein editierbares „Langzeitgedächtnis“ (auch per `update_memory` aktualisierbar) und einen integrierten oder eigenen Bild-/GIF-Avatar (animiert bei Aktivität, mit Seitenleisten-Gruppen (ohne Archiv oder eigene Einstellungsseite), beachtet Bewegung reduzieren) sowie Sprache, Besprechungsentwürfe, Anhänge und geplante Aufgaben. Lokal in SQLite unter Orbit/bots.sqlite getrennt von Luma gespeichert. Jeder Bot unterstützt Denkintensität, Kontextfenster und 3 Berechtigungsstufen und nutzt automatisch `operate_mac` über Glider (falls aktiv und konfiguriert) oder integriertes Computer Use (wenn Glider aus ist). Füge eigene Vorlagen in ~/Library/Application Support/zisla/Orbit/bots/third-party.json (relative Pfade oder direkte HTTPS-.md-Links) hinzu und klicke im Editor auf Aktualisieren. [Anleitung](https://wzz6423.github.io/zisla/help.html?lang=de#guide-orbit)
- **Aufnahmestudio:** Öffnen Sie es über die Menüleiste oder Einstellungen. Nehmen Sie Display, Fenster oder Bereich mit optionalem Systemaudio, Mikrofon und Kamera auf. Bearbeiten Sie Video, Audio, Bilder und Text auf mehreren Spuren mit Untertiteln, Zooms, Animationen sowie Porträt- und Stimmeffekten; prüfen Sie die Vorschau vor Export von Video, GIF, Live Photo oder Audio. Einige Formate benötigen FFmpeg; HDR-Aufnahme hängt von der Geräteunterstützung ab. Importieren Sie Bilder, Videos und Audio aus der Ablage in die Medienbibliothek und behalten Sie das aktuelle Projekt und die Zeitleiste. In der Studio-Zeitleiste löscht Delete/Forward Delete/Command+Delete ausgewählte Clips; Command+A wählt alle aus, Command+C kopiert, Command+X schneidet aus, Command+V fügt ein, Command+Z macht rückgängig und Command+Shift+Z stellt wieder her. Command+S speichert das Projekt. Bei einem fokussierten Textfeld wirken die Bearbeitungskurzbefehle auf den Text. Command-Klick schaltet die Auswahl eines Clips um.
  Öffne den Teleprompter in der Aufnahmeleiste und gib den Text ein oder füge ihn ein. Ziehe am oberen Griff zum Verschieben und an den Rändern zum Skalieren. Bewege den Zeiger darüber, um Tempo, Schriftgröße, Zeilenabstand und Deckkraft von Text und Hintergrund einzustellen, den Text zu zentrieren oder horizontal zu spiegeln. Der Teleprompter bleibt standardmäßig ausgeblendet. Aktiviere vor dem Start „Teleprompter aufnehmen“, um ihn für diese Bildschirm- oder Bereichsaufnahme einzublenden.
- **Bild-, Audio- und PDF-Werkzeuge:** Öffnen Sie die eigenständigen Werkzeuge in den Einstellungen. Bilder bieten 9 lokale Vorgänge und Stapel-/ZIP-Export. Audio bietet 27 Vorgänge einschließlich Mixing, LUFS-Normalisierung und Rauschbearbeitung und benötigt FFmpeg sowie ffprobe. Beim Scrollen durch die Audioliste werden Beschriftungen und Symbole oben kleiner und unten größer. PDF bietet 13 Vorgänge; Office-Konvertierung benötigt LibreOffice oder OpenOffice. Öffnen Sie in den Bild- oder PDF-Werkzeugen das Hinzufügen von Wasserzeichen, wählen Sie Text oder Bild und platzieren Sie es einzeln oder wiederholt auf der ganzen Seite. Stellen Sie Farbe (nur Text), Position (Einzelplatzierung), Größe, Deckkraft, Drehwinkel und Abstand (Kacheln) ein und exportieren Sie eine separate Datei; der PDF-Text bleibt auswählbar. Beim Wasserzeichenexport bleiben Zielseite, Position und Zoom interner PDF-Links erhalten.
- **Tagesbericht:** Wählen Sie aus 8 Vorlagen und bestimmen Sie Kennzahlen in den Einstellungen, prüfen Sie eine Vorschau und exportieren Sie PNG manuell oder zu einer täglichen Uhrzeit. Fehlende Kennzahlen werden nicht als gemessene Null dargestellt. Der automatische Export wird zur gewählten Uhrzeit geplant und verwendet vorhandene Systemmesswerte erneut.
- **Fenstervorschauen:** Bewegen Sie den Zeiger über das Dock oder wechseln Sie mit Command+Tab, dann aktivieren Sie ein Fenster per Klick auf seine Vorschau. Funktion und Berechtigungen stehen in den Einstellungen.
- **Kontextnotizen und Besprechungen:** Halten Sie den Notizkurzbefehl und schütteln Sie den Zeiger, um eine Notiz mit Webseite, Fenster oder Desktop zu verknüpfen. Kalendereinträge mit Besprechungslinks zeigen 10 Minuten vor Beginn einen Countdown; beitreten, eine Notiz erstellen oder eine vorhandene verknüpfen. Kontextnotizen werden in der Ablage verwaltet.
- **Schütteln zum Ablegen:** Schütteln Sie den Zeiger beim Ziehen von Dateien, um das Ablageziel zu zeigen; die Geste lässt sich unabhängig einstellen.
- **Audioausgabe und Player-Präferenzen:** Wählen Sie ein Ausgabegerät im Medienbereich. Die Einstellungen wählen automatische Quelle oder bevorzugten Player, kompakte Medienansicht und Stoppbedingungen für Umgebungsgeräusche.
- **KI-Kontingente und Rücksetzungen:** KI-Überwachung und Einstellungen zeigen unterstützte Kontingente, Stichproben- und Rücksetzungszeiten sowie Niedrigkontingenthinweise, einschließlich verfügbarer 5h/7d-Fenster und Grok Build-USD-Budgets. Diese Daten sind vom lokalen Token-Verlauf getrennt. Die Gemini- und Claude/GPT-Kontingente von Antigravity werden unabhängig überwacht, angezeigt und gemeldet. Gemini App nutzt für Chat-Kontingente ein Web-Cookie eines ausgewählten Google-Kontos; Gemini CLI bleibt getrennt. Der Token-Verlauf enthält die in den lokalen Antigravity-Unterhaltungsdatenbanken gespeicherte Nutzung. Die KI-Überwachung zeigt laufende Bots von Rakazo Desktop. Zisla importiert den gespeicherten Token-Verlauf der nativen Installation unter Pi, auch wenn die Desktop-App geschlossen ist. Grok Build importiert abgeschlossene Runden aus ~/.grok/sessions. Datum und Modell bleiben erhalten; erneute Scans zählen die Nutzung nicht doppelt. Grok Build importiert anfangs bis zu 168 Tage Nutzung und liest danach inkrementell mit 24 Stunden Überlappung. „Warnung bei niedrigem Kontingent“ erscheint vorübergehend und schließt sich automatisch. Aktiviere „Dauerhafte Kontingentinformationen“ unter Einstellungen → AI, damit das Kontingent sichtbar bleibt. Diese Option ist für Inseln an einer benutzerdefinierten Position sowie im Aussparungsmodus oder an der Kameraposition verfügbar, wenn „Schwebende Inseln im eingeklappten Zustand“ aktiviert ist. Die dauerhafte Anzeige bleibt nach dem Ende von KI-Aufgaben aktiviert. Kontingentschalter lassen sich auch ohne Zugangsdaten bedienen. Der Anbieterstatus zeigt an, ob eine Anmeldung oder eine Abrechnung über das verbundene Konto erforderlich ist. Installiere die App oder CLI, bevor du die Überwachung aktivierst. Speichere Website-Cookies vor dem Aktivieren des jeweiligen Kontingentschalters. Überwachung und Anzeige für Antigravity Gemini und Claude/GPT bleiben getrennt. Für Gemini App kannst du das Cookie eines beliebigen zu überwachenden Google-Kontos von gemini.google.com/usage speichern; Gemini CLI ist unabhängig. Delta und Zed nutzen dasselbe Budget für gehostete Modelle. Speichere unter „Zed / Delta“ das Cookie von dashboard.zed.dev für dein Delta-Konto. Das neue Cookie ersetzt das gespeicherte Cookie und legt das überwachte Konto für Zed und Delta fest. Auch bei ausgeschalteter Kontingentüberwachung zeigen die Einstellungen den erkannten Anmeldestatus. GPT und Codex nutzen den Proxy unter Einstellungen → Netzwerk, wenn er aktiviert ist. Cursor erscheint als Grok Build und behält seine bisherigen Einstellungen. Installiere und aktualisiere Antigravity CLI (agy) unabhängig von Gemini CLI. Das Kontingent für agy findest du unter Antigravity. Copilot CLI und Qoder können lokal angemeldete Konten nutzen. Klicke auf das Schlüsselsymbol, um den Zugriff für das gewählte Konto oder die gewählte Region zu erlauben.
- **Ablagevorgaben** — Die Ablagevorgaben sind standardmäßig aktiviert. Konfiguriere sie unter Einstellungen → Info → Sonstige → Ablage. Benenne eine Vorgabe und wähle Kopieren, Verschieben, Papierkorb, ZIP, Bildkonvertierung, Bildskalierung, Audiokonvertierung oder LAN-Übertragung. Wähle für Dateiausgaben einen Zielordner. Ziehe Dateien auf die Vorgabe in der Ablage oder im Schüttelfenster, oder wähle Dateien in der Ablage aus und klicke auf die Vorgabe. Verschieben und Papierkorb akzeptieren nur Originaldateien. Der Papierkorb erfordert eine Bestätigung. Nach erfolgreichem Verschieben oder Ablegen im Papierkorb werden die Ablagereferenzen entfernt. Bilder werden proportional auf die gewählte längste Seite verkleinert, kleinere Bilder behalten ihre Größe, und das Ergebnis wird als PNG gespeichert. Audio wird in das gewählte Format konvertiert, standardmäßig M4A. Die LAN-Übertragung öffnet ihr Freigabefenster. Klicke dort auf Teilen starten, um den Link zu erstellen. Vorhandene Zieldateien bleiben erhalten, neue Dateinamen werden nummeriert. Bildkonvertierung und Skalierung benötigen libvips aus den Abhängigkeitskomponenten. Audiokonvertierung benötigt FFmpeg und ffprobe.
- Wähle in der Symbolleiste „Ablage leeren“ und bestätige, um alle Einträge zu entfernen. Die Originaldateien bleiben im Finder erhalten.

- Die Befehlspalette ist standardmäßig eingeschaltet. Der Hauptschalter befindet sich unter Einstellungen → Funktionen → Fenster. Tastenkombination und Apple-Kurzbefehle lassen sich auf der letzten Seite unter Einstellungen → Info → Sonstige konfigurieren. Gespeicherte Auswahl und Tastenkombinationen bleiben erhalten. Die Vorgabe ist ⇧⌘S. Eine andere globale Kombination wie ⌘K lässt sich aufzeichnen. Drücken Sie den Kurzbefehl erneut oder drücken Sie Esc, um die Befehlspalette zu schließen. Mit ↑ und ↓ bewegen Sie die Auswahl, mit der Eingabetaste bestätigen Sie. Sie können in jeder unterstützten Sprache suchen oder chinesisches Pinyin eingeben: baochiliangping, bao chi liang ping oder die Anfangsbuchstaben bclp. „Display aktiv halten“ öffnet die Toolbox mit dem zugehörigen Schalter. Klicken Sie auf ×, um die Suche zu leeren und die vollständige Liste anzuzeigen. Die Palette übernimmt die Einstellung für Mattglas oder Liquid Glass der Insel. Oben ist sie schwarz, unten durchscheinend. Um die geöffnete Palette aufzunehmen, drücken Sie den Screenshot-Kurzbefehl von Zisla und ziehen Sie einen Rahmen um die Palette. [Befehlspalette](https://wzz6423.github.io/zisla/help.html?lang=de#guide-command-palette) Die Schaltfläche × bleibt auch bei leerer Suche sichtbar. Nach dem Leeren bleibt der Fokus im Suchfeld. Aktivieren Sie unter Einstellungen → Info → Sonstige die Apple-Kurzbefehle, um die vorhandenen Kurzbefehle dieses Macs anzuzeigen. Wählen Sie einen Kurzbefehl zum Ausführen.

- Die geöffnete Insel und gemeinsame Glasflächen (etwa Befehlspalette und Schnellaktionen) folgen sowohl im Modus Liquid Glass als auch bei Mattglas der Einstellung unter Einstellungen → Allgemein → Erscheinungsbild: In Hell verläuft der untere Bereich zu einem helleren, weißlich durchscheinenden Ton, in Dunkel zu einem rauchgrauen Ton (bei „Transparenz reduzieren“ mit entsprechenden undurchsichtigen Verläufen).

- Aktivieren Sie unter Einstellungen → AI → CLI und Skills bei Bedarf automatische Updates für installierte CLIs mit unterstützter Versionsprüfung. Wählen Sie unter Skills die Ziele und “Symlink” oder “Datei kopieren”; mit “Skills jetzt synchronisieren” aktualisieren Sie Kopien. Automatische CLI-Updates und Synchronisationsziele sind bei neuen Konfigurationen ausgeschaltet. Die Schalter für Synchronisationsziele und gefundene Skills befinden sich am Ende jeder Zeile.
- Die Skills-Synchronisierung unterstützt das standardmäßige Benutzerverzeichnis jedes verwalteten Agents. Alle Ziele bleiben standardmäßig ausgeschaltet. GLM Coding teilt sich Claude Code (~/.claude/skills). Grok nutzt ~/.grok/skills; OpenCode nutzt ~/.config/opencode/skills; Pi nutzt ~/.pi/agent/skills.
- Aktivieren Sie unter Einstellungen → Systeminformationen “Einzeln”, “Zusammengeführt” (zwei Zeilen) oder beides. “Kombiniertes Statussymbol” bündelt Akku, WLAN und einen Live-Messwert; ein Klick öffnet die Systemüberwachung. Diese Symbole können auch auf einer frei platzierten Insel erscheinen.
- Aktivieren Sie unter Einstellungen → Netzwerk einen http-, https-, socks5- oder socks5h-Proxy für KI-CLI-Befehle und Updateprüfungen, die Verwaltung von Abhängigkeiten und empfohlenen Werkzeugen sowie Mediendownloads. Der Verbindungsstatus prüft Host und Port des Proxys. Bei aktiviertem Proxy laufen auch GPT- und Codex-Kontingentabfragen darüber.
- Wählen Sie nach dem Kopieren eines Shell-Befehls “Im Vordergrund ausführen” für Terminal oder iTerm oder “Im Hintergrund ausführen” für eine stille Ausführung. Kopieren allein führt nichts aus. Die Ausführung im Vordergrund kann eine Automationsfreigabe anfordern.

### Tastenreihenfolge der Schnellaktionen

Das Schnellaktions-Popup vergibt `Command+1` bis `Command+9`, danach `Command+0`, in der aktuellen Aktionsreihenfolge. Der zusätzliche Standardauslöser für neue Konfigurationen ist `Command+N` für die erste Aktion; `Command+Delete` schließt das Popup. Stellen Sie Auslöser, Maus-Seitentaste und Reihenfolge in den Einstellungen ein. Aktualisierungen behalten jede ausdrücklich gespeicherte Kombination, darunter das alte `Command+1`, eigene Kurzbefehle und gelöschte Auslöser; nur neue Konfigurationen oder ein fehlendes Auslöserfeld übernehmen `Command+N`.

### Speicherorte

Einstellungen → Speicherort wählt separate Ordner für Downloads, Screenshots, Bildwerkzeuge, Aufnahmen, PDF, Schnellaktionen und Tagesberichte. Neue Konfigurationen verwenden Unterordner von `~/Downloads`: `picture` für Screenshots/Bilder, `video` für Aufnahmen, `pdf`, `quick` und `daily`. Audiowerkzeuge wählen Datei oder Ordner über einen Exportdialog. Ablagedateien behalten Verweise auf die Originale; abgelegte Screenshots und Kontextnotizstatus werden lokal unter `~/Library/Application Support/zisla` verwaltet, Aufnahmeprojekte im Aufnahmeordner. Schnellnotiztext liegt in Apple Notizen.

[Benutzerhilfe und Schrittanleitungen](https://wzz6423.github.io/zisla/help.html?lang=de#help) — Die Benutzerhilfe beschreibt Zugänge, Schritte, Berechtigungen und Speicherorte.

### Screenshot-Kurzbefehle und Ablage

Starten Sie nach dem Anheften eines Bildes eine weitere Bildschirmaufnahme und bewegen Sie den Zeiger über das angeheftete Bild, damit sich die Auswahl an dessen Fenster ausrichtet.

Ergebnisse der Texterkennung haben Abstand unter dem Symbol und an beiden Seiten; lange Zeilen werden umgebrochen. Die Höhe des Dialogs ist begrenzt, längere Ergebnisse lassen sich darin vertikal scrollen. Beim Kopieren bleibt der vollständige Text erhalten. Das Ergebnissymbol hat abgerundete Ecken. Die Scrollränder der Texterkennung und der Einstellungen werden allmählich unscharf; am Anfang oder Ende ist die erste beziehungsweise letzte Zeile wieder klar lesbar. Auch Mail- und Notizlisten sowie Notizeditoren in der Dynamic Island verwenden diese weichen Scrollränder. Der weichgezeichnete Text blendet zudem sanft in den Hintergrund aus, ohne sichtbare Trennlinie oder harte Schnittkante. Der Übergang in Notizeditoren ist breiter und umfasst auch den oberen Rand jeder Dynamic-Island-Seite sowie beide Einstellungsbereiche. Fenster mit Texterkennungsergebnissen öffnen sich mittig im nutzbaren Bereich des aktuellen Bildschirms. Das Einrasten von Screenshots berücksichtigt auch das Einstellungsfenster von zisla.

Pfeile verwenden standardmäßig „Zulaufend“. Die Stilauswahl zeigt „Zulaufend“ links und „Linie“ rechts.

Die Aktion **Ablegen** in der Screenshot-Leiste steht zwischen **Anheften** und **Kopieren**. Sie speichert das fertig bearbeitete Bild einschließlich Anmerkungen und abgeschlossener Scroll-Aufnahmen in der Übergabeablage, ohne es in die Zwischenablage zu kopieren. PNG und Aufnahmemetadaten mit Ursprungs-App und Aufnahmezeit werden lokal in SQLite gespeichert und überstehen App-Neustarts. Die Kategorie **Abgelegte Screenshots** zeigt nur diese Karten.

„Zwischengelagerte Screenshots bearbeitbar halten“ ist standardmäßig aktiviert. Wählen Sie auf der Screenshotkarte in der Ablage „Weiter bearbeiten“. „Änderungen anwenden“ aktualisiert denselben Eintrag und lässt den Editor geöffnet. Wenn die Option aktiv ist, bleiben das Originalbild und die Anmerkungen auf diesem Mac. Beim Löschen des Screenshots werden beide entfernt. Kopieren und Exportieren verwenden das fertige PNG. Nach dem Ausschalten werden neue Bilder nur als PNG abgelegt. Vorhandene Originale bleiben erhalten. Wählen Sie mit „Pipette“ eine Farbe aus und kopieren Sie so ihren HEX-Code. Nach dem Kopieren eines Bildes oder einer Farbe zeigt die Dynamic Island „In die Zwischenablage kopiert“ an.

**Textmarker** folgt auf **Pinsel** und zeichnet transparente Markierungen; Endlinien und kreisförmige Marken bleiben standardmäßig erhalten und lassen sich im Menü deaktivieren. **Extrahieren** folgt auf **Weichzeichnen** und bietet macOS-Motiv- oder Hintergrundextraktion sowie freie Auswahl beliebiger Bereiche. Mehrere Schleifen erhalten ihre vereinigten Bereiche; Alles auswählen und Leeren stehen bereit. Nicht gewählte Pixel werden transparent, die Extraktion lässt sich rückgängig machen. Screenshot-Ecken haben standardmäßig Radius 0. Ziehen Sie den Radiusgriff oberhalb der Auswahl oder nutzen Sie **Eckenradius**; die Größenmarke zeigt `r`. PNG-Exporte haben transparente Ecken, und Radius 0 stellt die ursprünglichen Eckpixel wieder her.

Bewege bei der Auswahl eines Bildschirmbereichs den Zeiger über eine Farbe und drücke `C`, um ihren HEX-Wert zu kopieren; die Farbanzeige zeigt das Tastenkürzel. Nach dem Kopieren ersetzt „Kopiert“ den Hinweis kurz; danach erscheint er wieder.

Wählen Sie im Screenshot- oder Bildeditor „Rechteck“ oder „Textmarker“. Drücken Sie `Control+C`, um „Intelligente Bereichsauswahl“ ein- oder auszuschalten. Zeigen Sie auf lokal erkannte Texte, Links oder rechteckige Bereiche, um sie in der Vorschau zu sehen. Klicken Sie auf einen Vorschlag. Ziehen Sie über mehrere Textzeilen, folgt die Markierung den Zeilenumbrüchen. Ohne Textauswahl können Sie frei ein Rechteck aufziehen. In den Optionen für „Rechteck“ steht „Eckenradius“ in derselben Zeile wie Farbe und Strichstärke. Die Ecken sind standardmäßig rechtwinklig. Die Form bleibt beim PNG-Export und beim bearbeitbaren Ablegen erhalten. Nach der intelligenten Textauswahl können Sie den Bereich mit den beiden Griffen am Anfang und Ende anpassen; die Griffe rasten an Textgrenzen ein. Rechtecke und Ellipsen haben standardmäßig einen roten Rand und eine transparente Füllung. Wähle Rand oder Füllung und dann eine Vorgabe, die Palette oder die Pipette. Du kannst den Eckenradius auch direkt durch Ziehen des Griffs am ausgewählten Rechteck anpassen. Ellipsen lassen sich mit dem Drehgriff drehen. Beim Auswählen eines Pfeils zeigt der Regler die aktuelle Linienstärke an und übernimmt Änderungen sofort.

Öffnen Sie in der Screenshot-Symbolleiste „Weichzeichnen“ und wählen Sie „Intelligentes Schwärzen“. Der Scan startet sofort. Findet der Scan keine Treffer, bleibt „Intelligentes Schwärzen“ ausgewählt und der Screenshot unverändert. Filtern Sie die Ergebnisse rechts unter „Kategorien“. Sie können jeden Bereich einzeln verschieben oder löschen. Wählen Sie E-Mail-Adresse, Telefonnummer, IP-Adresse, Webadresse, Kartennummer oder Zugriffsschlüssel. Wählen Sie Weichzeichnen oder Mosaik und stellen Sie die Stärke ein. Die schnelle Texterkennung läuft auf diesem Mac und nur auf Ihren Start hin. Die Erkennung kann Inhalte übersehen. Prüfen Sie jedes markierte Feld vor dem Teilen. Kopieren und Export verwenden das bearbeitete Bild. Wenn abgelegte Screenshots bearbeitbar bleiben, bleiben Originalbild und Anmerkungen auf diesem Mac. Mosaik ersetzt den abgedeckten Bereich durch deckende synthetische Blöcke, ohne Originalpixel abzutasten.

| Kontext | Aktion | Standardkurzbefehl |
| --- | --- | --- |
| Global | Screenshot | `Control+1` |
| Global | Scroll-Screenshot | `Control+2` |
| Screenshot-Editor | Anheften | `Control+1` |
| Screenshot-Editor | Ablegen | `Control+2` |
| Screenshot-Editor | Rechteck | `Control+3` |
| Screenshot-Editor | Ellipse | `Control+4` |
| Screenshot-Editor | Pinsel | `Control+5` |
| Screenshot-Editor | Textmarker | `Control+6` |
| Screenshot-Editor | Pfeil | `Control+7` |
| Screenshot-Editor | Nummer | `Control+8` |
| Screenshot-Editor | Text | `Control+9` |
| Screenshot-Editor | Weichzeichnen | `Control+0` |
| Screenshot-Editor | Extraktion | `Control+A` |
| Screenshot-Editor | Scroll-Aufnahme | `Control+B` |
| Screenshot-Editor | Intelligente Bereichsauswahl | `Control+C` |
| Screenshot-Editor | Kopieren | `Enter` |
| Screenshot-Editor | Speichern | `Command+S` |
| Screenshot-Editor | Rückgängig | `Command+Z` |
| Screenshot-Editor | Wiederholen | `Command+Shift+Z` |

Screenshot-Einstellungen zeigen und erfassen globale und Editor-Kurzbefehle. Kopieren, Speichern, Rückgängig und Wiederholen werden angezeigt, lassen sich aber nicht neu aufzeichnen. Benutzerkurzbefehle bleiben beim Update erhalten; Anheften ist eine Editoraktion statt eines eigenen globalen Kurzbefehls, der Menüeintrag bleibt bestehen.

Standard-Editor-Kurzbefehle folgen der Werkzeugreihenfolge: `Control+1` bis `Control+9`, dann `Control+0`, `Control+A`, `Control+B` und weitere Buchstaben. Die Standardvergabe überspringt `Q`, `M`, `N` und `W`, weil versehentliches Command die App beenden oder Fenster minimieren, öffnen oder schließen könnte. Eigene aufgezeichnete Kombinationen sind weiterhin erlaubt.

Beim Update wechseln unveränderte ältere Belegungen, einschließlich der bisherigen Anheften/Ablegen-Belegung, einmal zu den obigen Standards. Wurde irgendein Screenshot-Kurzbefehl angepasst, bleibt die bestehende Belegung erhalten; neue Aktionen wählen bei Konflikten eine freie Control-Kombination in derselben sicheren Reihenfolge. Auch diese Anfangskombinationen lassen sich ändern.


Zubehörbatterien, Anwendungskatalog und Kalender werden zeitlich versetzt alle 180 Sekunden aktualisiert. Fürsorgehinweise folgen dem gewählten Intervall, standardmäßig 45 Minuten, und reagieren auf Aufwachen und Sperren.

### Bewegung und haptisches Feedback

Doppelklicke auf den Inhalt eines Eintrags im Zwischenablageverlauf, um ihn zu kopieren; in der Zeile erscheint kurz ein Häkchen. Ein Force Touch Trackpad kann zusätzlich leichtes haptisches Feedback geben. Beim Hinzufügen oder Entfernen eines Favoriten erscheint oben eine kurze Bestätigung, auch wenn der letzte Favorit verschwindet. Schnellnotizen nutzt dieselbe bewegliche Glasauswahl wie die Seitenleiste der Einstellungen. Flache Aktionsschaltflächen zeigen beim Drücken einen Hintergrund und werden kleiner; nicht stummgeschaltete Mixer-Prozentwerte haben mehr Textkontrast. Die Zwischenablagefilter stehen mittig in der Titelleiste. Im Modus Liquid Glass zeigt das Ziehen dieselbe farbige Lichtbrechung wie in den Einstellungen. Beim Erweitern der Insel erscheint die Seite direkt, während Modulwechsel ihre Gleit- und Überblendungseffekte behalten. Eine sanfte Farbwelle zeigt die Richtung des Energieflusses in der Batterieansicht. Bei „Bewegung reduzieren“ bleibt der Energiefluss still, die Messwerte werden aktualisiert und flache Schaltflächen behalten den Druckhintergrund ohne Größenänderung. Schlägt nach der Ortung die Suche nach dem Ortsnamen fehl, behält das Wetter die Koordinaten; Abbrechen beendet die Anfrage weiterhin. Beim Nachladen von Verlaufseinträgen liegt die Bildlaufleiste über der Liste und lässt keine leere Spalte frei. Beim Seitenwechsel springt die Liste nach oben. Einzelne gelöschte Einträge werden ausgeblendet; mit „Bewegung reduzieren“ verschwinden sie sofort.

## Schnellstart

Sofern nicht anders angegeben, führe die folgenden SwiftPM- und `Scripts/`-Befehle im Verzeichnis `mac/` aus.

### Umgebung

- macOS 14 oder neuer zum Ausführen der App
- Verwende auf einem Mac mit Apple-Chip Xcode 27.2 (Swift 6.4.2 und macOS 27.2 SDK) mit der Metal Toolchain, um mit derselben Toolchain wie die CI zu bauen und zu testen.
- Optional: `yt-dlp` und `ffmpeg`; Office-zu-PDF benötigt zusätzlich LibreOffice oder OpenOffice

Wenn `xcrun --find metal` den Compiler nicht findet, führe `xcodebuild -downloadComponent MetalToolchain` aus.

Mit Homebrew:

```bash
brew install yt-dlp ffmpeg
brew install --cask libreoffice
```

### Aus dem Quellcode starten

```bash
swift run zisla
```

Die App startet als Menüleistenzubehör. Bewegen Sie den Zeiger in den 6 px hohen Bereich oben in der Mitte des aktuellen Displays oder wählen Sie „Insel anzeigen“ im Menüleistensymbol.

Um im Debug-Build alle 5 Sekunden zu wechseln, führen Sie im Stammverzeichnis des Repositorys `ZISLA_DEBUG_PET_ROTATION_SECONDS=5 make run` aus. Aktivieren Sie „Zufälliger Wechsel“ und wählen Sie mindestens zwei Tiere aus. Mit `make update` ohne die Variable gilt wieder das gespeicherte Intervall.

### App-Leistung aufzeichnen

Im Stammverzeichnis des Repositorys unter macOS mit Python 3 ausführen. Die Debug-App mit `make run` oder die installierte offizielle Version starten. Ohne passenden Prozess schreibt das Skript `waiting` und erfasst spätere Starts und Neustarts.

```bash
python3 -B mac/Scripts/monitor-performance.py --variant debug --output ~/Desktop/zisla-debug.jsonl
python3 -B mac/Scripts/monitor-performance.py --variant release --interval 2 --samples 60 --output ~/Desktop/zisla-release.jsonl
```

Ohne `--variant` werden beide Versionen erfasst. Nur die Auswahl nach Version verfolgt Neustarts. `--pid 12345` erfasst einen laufenden, lesbaren Prozess und seine Unterprozesse. Die Aufzeichnung endet, wenn der Prozess endet oder seine PID erneut vergeben wird. Das Standardintervall beträgt eine Sekunde; `--samples` begrenzt die Anzahl der Fenster. `Ctrl+C` oder `SIGTERM` beendet die Aufzeichnung. Übergeordnete Ordner werden erstellt, vorhandene Dateien abgelehnt und neue Protokolle mit Eigentümerrechten `0600` angelegt.

Das Metadatenfeld `total_fields` listet die in `totals` zusammengefassten Messwerte auf.

JSONL enthält Metadaten und sofort geschriebene Messungen mit Zeitstempel, Prozessdaten und Summen: CPU-Auslastung (100 % = ein Kern), CPU-Zeit, Zyklen, Befehle, Intervall-CPI (Zyklen pro Befehl), residenter/physischer/gesperrter/virtueller/maximaler Speicher, kumulierte Datenträgerzugriffe und Raten, logische Schreibvorgänge, TCP/UDP-Differenzen und Raten, Threads/laufende Threads, Priorität, Seitenfehler/eingelesene Seiten, Kontextwechsel, Mach-/Unix-Systemaufrufe, IPC-Nachrichten und Aufweckereignisse. `libproc` liefert Prozesswerte; Mach-CPU-Ticks werden in Sekunden umgerechnet. `nettop` liefert Netzwerkdifferenzen über das eingestellte Intervall.

Nicht verfügbare Zähler, fehlende Netzwerkzeilen und unvollständige Summen sind `null`; Fehler bleiben im Datensatz. CPI hängt von Hardware und macOS ab. Unterprozesse werden je Intervall neu erkannt. Abgekoppelte/XPC-Dienste und zwischen Messungen beendete Prozesse lassen sich nicht vollständig zuordnen. GPU, FPS und Leistung in Watt sind nicht verfügbar. Aufzeichnen erhöht die Last. Protokolle enthalten Programmpfade, aber keine Argumente oder Netzwerkadressen.

### Eine `.app` bauen

```bash
Scripts/generate-icon.sh
Scripts/build-app.sh
open "dist/zisla.app"
```

Zum Einpacken des offiziellen `yt-dlp`-Hilfsprogramms:

```bash
Scripts/fetch-yt-dlp.sh
Scripts/build-app.sh
```

`fetch-yt-dlp.sh` lädt eine festgelegte offizielle eigenständige Version von `yt-dlp_macos`, prüft die offiziellen `SHA2-256SUMS` und testet die Browser-Imitation offline, bevor sie unter `Tools/yt-dlp` installiert wird. Diese Version enthält `curl_cffi` und curl-impersonate; Homebrew installiert curl-impersonate als Abhängigkeit seiner yt-dlp-Formel. Zisla prüft die Imitation vor dem Ersetzen eines verwalteten Helpers und behält bei fehlgeschlagener Prüfung die vorhandene Version.

## KI-Werkzeugintegration

### Automatische Erkennung

zisla liest öffentliche oder stabile lokale Sitzungszustände unterstützter Werkzeuge und entnimmt ausschließlich strukturierte Ereignisse und lokale Metadaten zur Aufgabenstatusbestimmung. Prompts oder Antwortinhalte werden nicht gelesen.

| Umgebung | Automatische Erkennung |
| --- | --- |
| OpenAI / Anthropic | Codex CLI und Desktop, Claude Code und deren Hostumgebungen |
| GitHub / Google / xAI | GitHub Copilot CLI und VS Code, Gemini CLI und Desktop sowie Grok CLI |
| Unabhängige und regionale Werkzeuge | Pi, Kimi Code, Qwen Code, Qoder, ZCode Desktop und CLI, TRAE, OpenCode, Harnext/Harness und WorkBuddy |

Warten auf Freigabe oder Benutzerantwort ist gelb, Werkzeug- oder Befehlsfehler sind rot, normale Ausführung grün; gleichzeitige Quellen werden in der Reihenfolge rot, gelb, grün gruppiert. Der Qwen-Laufzeit-Sidecar gilt nur als aktiv, solange sein PID lebt, um veraltete Meldungen nach seinem Ende zu vermeiden.

Speichert eine Gesprächs-Desktop-App keine strukturierten Aktivitätsereignisse, kann das System eine geöffnete inaktive App nicht zuverlässig von einem gerade generierenden Modell unterscheiden. Solche Werkzeuge einschließlich ChatGPT sollten den folgenden `zislactl`-Hook nutzen; zisla täuscht keine Aktivität durch einen residenten Prozess vor.

### Lokales `zislactl`-Protokoll

`zislactl` schreibt Aufgabenstatus und Nutzungsverlauf in SQLite:

```text
~/Library/Application Support/zisla/ai-state.sqlite
```

Nutzungsverlauf übersteht Neustarts, Austauschupdates und das Leeren von Aufgaben. Er geht nur verloren, wenn der Benutzer App-Daten manuell löscht.

Beispiel:

```bash
swift run zislactl update \
  --id build-42 \
  --provider claude \
  --title "Refactor index" \
  --progress 68 \
  --detail "17/25"

swift run zislactl usage \
  --provider claude \
  --input-tokens 12400 \
  --output-tokens 2100 \
  --model claude-opus-4-8

swift run zislactl finish --id build-42 --detail "Complete"
```

Kanonische Anbieter sind `claude`, `codex`, `gemini`, `grok`, `gpt`, `copilot`, `kimi`, `qwen`, `coder`, `zcode`, `trae`, `opencode`, `pi`, `harness` und `doubao`; verbreitete Aliase werden automatisch normalisiert. Rufen Sie die CLI aus Werkzeug-Hooks, Shell-Wrappern oder Aufgabenskripten auf.

KI-Ausführungsliste und eingeklappter Zustand verwenden das offizielle Logo jedes Werkzeugs zur Quellenkennung.

Das Protokoll steht in der [CLI-Integrationsreferenz](Docs/cli-reference.md).

Über zislactl gesendete Statuskarten erscheinen direkt unter „Start“ auf der Insel, optional mit einer Schnellaktion.

## Browserdownloadfortschritt

zisla hört auf öffentliche macOS-Dateifortschrittsinformationen im Downloadordner und kombiniert temporäre Endungen, erweiterte Downloadquellenattribute und laufende Browser zur Quellenerkennung. Es liest keine Browser-Verlaufsdatenbanken und sendet keine Netzwerkabfragen für den Fortschritt; die Abschlussmarke bleibt etwa drei Sekunden sichtbar. Schnellaktionen verwenden dieselbe Ereignisquelle und bieten Ordner öffnen, sobald ein erfolgreicher Transfer sein endgültiges Ziel erreicht. Die Anzeigedauer folgt den Schnellaktionseinstellungen; die neueste Kopier- oder Transfermitteilung ersetzt die vorherige.

Bei der gemeinsam genutzten Endung .part prüft zisla im Hintergrund schreibbare Dateihandles, um Firefox als Quelle zu bestätigen. Ist die Prozessabfrage nicht verfügbar, muss Firefox laufen. Fehlt die temporäre Datei, wird die Karte nach etwa 0,5 Sekunden ausgeblendet. Die Angaben für eine spätere bestätigte Fertigstellung bleiben erhalten.

## Downloader

Ausführbare Dateien werden in dieser Reihenfolge aufgelöst:

1. `zisla.app/Contents/Helpers/yt-dlp`
2. `/opt/homebrew/bin/yt-dlp`
3. `/usr/local/bin/yt-dlp`
4. `~/.local/bin/yt-dlp`

Die URL wird als eigener argv-Wert an `Process` statt an eine Shell übergeben. Laufzeitkonfiguration und Plugins werden ignoriert, `--exec` deaktiviert, Einzelobjektgrenzen angewendet und der endgültige Dateipfad auf Verbleib im freigegebenen Ordner geprüft.

Ohne `ffmpeg`:

- Video bevorzugt AVC/MP4-Video und M4A-Audio und verpackt sie mit AVFoundation in MP4; ein Ein-Datei-Format bleibt unverändert.
- Audio bevorzugt M4A und behält andernfalls das Originalformat.
- Bei HTTP 412, fehlendem Format oder lokal fehlendem yt-dlp beschafft Bilibili DASH-Spuren über seine schreibgeschützte API und nutzt dieselbe native Verpackung ohne weiteres Werkzeug.

## Notizen

Markdown-Notizen in der Insel verwenden Apple Notizen als einzige Datenquelle. Sie können bestehende Notizen erstellen, ansehen, bearbeiten und löschen statt nur neue hinzuzufügen.

- **Liste:** Beim Einstieg liest JXA (`osascript -l JavaScript`) Titel und Änderungsdaten nicht gelöschter Notizen und sortiert nach letzter Änderung. Rückkehr aus Notizen aktualisiert die Liste; Zuletzt gelöscht bleibt verborgen. Wählen Sie eine Notiz zum Bearbeiten, aktualisieren oder erstellen Sie eine oder löschen Sie sie im Kontextmenü.
- **Ansehen und bearbeiten:** AppleScript liest das `plaintext` der gewählten Notiz, den Markdown-Quelltext, in den Editor. Der native `TextEditor` schreibt nach etwa 0,8 Sekunden Inaktivität zurück, damit nicht jeder Tastendruck AppleScript ausführt. Neue Notizen werden in Apple Notizen angelegt und ausgewählt.
- **Vorschau:** Der integrierte Blockparser stellt Überschriften, ungeordnete/geordnete/Aufgabenlisten, Zitate, Codeblöcke, Linien, Fett, Kursiv, Inline-Code, Durchstreichungen und Links als `AttributedString` dar.
- **Speicherung:** Markdown liegt als gewöhnlicher Text im `body` der Notiz, mit HTML-Escaping und erhaltenen Leerzeilen. `plaintext` stellt den Quelltext wieder her; Apple Notizen zeigt Klartext statt gerendertem Markdown.
- **Berechtigungen:** Der erste Lese- oder Schreibzugriff fordert macOS-Automatisierungszugriff auf Apple Notizen an; eine Ablehnung zeigt eine Fehlermitteilung in Liste oder Editor.

Das Notizenmodul hält keine zweite lokale Kopie; Apple Notizen ist das Speicherbackend.

## Berechtigungen und Datenschutz

- **Kalender:** Kalender- und Erinnerungsberechtigungen werden beim ersten Öffnen getrennt angefragt; Ereignisse und Erinnerungen aktualisieren sich nach Erstellung, Löschung oder Abschluss.
- **Standort:** Wetter fragt den Standort einmal ohne laufende Verfolgung ab; weitere Orte lassen sich in den Einstellungen suchen, speichern und entfernen.
- **Dateien und Downloads:** Vom Benutzer gewählte Ordner verwenden sicherheitsbezogene Lesezeichen; Übergabe kopiert das Original nicht.
- **Zwischenablage:** Neuinstallationen aktivieren Verlauf und Schnellaktionen (die die lokale Linkerkennung steuern) standardmäßig mit unabhängigen Schaltern. Bei jedem `changeCount` wird höchstens ein Link lokal erkannt; Abfrageparameter werden nicht protokolliert und keine Lösch-, Typdeklarations- oder Schreib-API aufgerufen, sodass die universelle Zwischenablage nicht ersetzt wird.
- **Schnellaktionen:** Laufen aktiviert lokal bei jedem `changeCount` und behandeln fertige Browserdownloads und AirDrop-Dateien. Reine Modifikatortasten und Maus-Seitentasten können Eingabeüberwachung benötigen; die optionale Kopiergeste sendet zusätzlich ein synthetisches ⌘C und braucht Bedienungshilfen. Erkennung nutzt niemals das Netzwerk; Öffnen, Suchen, Übersetzen und Speichern folgen erst auf ausdrücklichen Klick oder Auslöserdruck. App-Sperrliste und Typschalter steuern Kopierhinweise; der Schnellaktionsschalter steuert auch abgeschlossene Transfers.
- **KI-Status:** Automatische Erkennung liest ausschließlich strukturierte Ereignisse und lokale Metadaten zur Aufgabenstatusbestimmung.
- **Sprache:** Mikrofon und Spracherkennung werden nur nach ausdrücklicher Benutzeraktion genutzt. Aufnahmen, Rohtranskripte und aufbereiteter Text bleiben lokal verwaltet; aufbereiteter Text geht nur an das gewählte lokale Modell, den entfernten Anbieter oder das CLI-Profil, entfernte Zugangsdaten liegen in einer privaten Datenbank.
- **Bluetooth und Geräte:** Batterieinformationen von Zubehör und vertrauenswürdigen mobilen Apple-Geräten werden nur bei geöffneter Batterieansicht unter System gelesen.
- **Kamera und Eingabeüberwachung:** Spiegel und Studio-Kameravorschau/-aufnahme verlangen Kamerazugriff. Verwalte den Kamerazugriff von LipSense unter Einstellungen → Berechtigungen. Tastaturklänge, Tippstatistik, Reinigung und reine Modifikator-/Seitentasten-Auslöser nutzen Eingabeüberwachung; Statistiken bleiben lokal und die Schalter sind unabhängig.
- **Bildschirm und Systemaudio:** Screenshots, Aufnahmen und Vorschauen lesen Bildschirminhalte mit Bildschirmaufnahmeberechtigung. Aufnahmen speichern ausgewählte Quellen lokal; Mikrofon-/Kamerazugriff wird nur für aktivierte Quellen angefordert. Der Lautstärkemixer benötigt macOS 14.4+ und Systemaudioaufnahmeberechtigung und nutzt lokale Core-Audio-Taps.
- **Browserdownloads:** Geprüft werden öffentlicher Systemdateifortschritt, temporäre Download-Dateien und lokale Prozessinformationen zu schreibbaren Dateihandles. Prozessabfragen laufen über die macOS-libproc-APIs im Hintergrund. Browserverlauf und Seiteninhalte werden nicht gelesen.
- **Medien:** MediaRemote liefert Metadaten, der Core-Audio-Prozessausgabestatus bestätigt Wiedergabe. MediaRemote ist ein privates Framework; der aktuelle Build eignet sich deshalb nicht zur direkten Mac-App-Store-Einreichung. Fehlende Metadaten weichen auf die aktive Audioquell-App aus. Die Suche nach Liedtexten und vollständigen Interpretenangaben sendet Titel und Interpret bei Bedarf an LRCLIB, NetEase Cloud Music, Kuwo Music, Kugou Music und QQ Music.
- **Netzwerk:** Vorhersagen fragen je nach Region China Weather, Open-Meteo und MET Norway ab und ziehen bei unvollständigen Daten weitere Quellen hinzu. Amtliche Warnungen werden separat von China Weather oder WeatherKit abgerufen. Der Updatekanal ermittelt einmal pro Lauf über `ipinfo.io/country` den öffentlichen Ausgangsländercode: `CN` Gitee dann GitHub, andere GitHub dann Gitee, fehlende Abfrage Gitee zuerst. Bilibili nutzt schreibgeschützte Videoinformationen, Wiedergabe-URLs und Medien-CDN; Zwischenablage-Linkerkennung verbindet sich nicht. Aktivierte Kontingentprüfungen kontaktieren gewählte Anbieter; optionale Übersetzung, KI-Aufnahmebearbeitung und Transkriptbereinigung das gewählte Modell oder CLI. Spracherkennung kann je nach System/Sprache Apple-Dienste nutzen. Installation oder Updates von Abhängigkeiten und CLIs, öffentliche IP-Abfrage und ausdrücklich gewählte Netzwerkaktionen senden ebenfalls Anfragen.
- **Automation:** Notizen verwendet AppleScript/JXA zum Auflisten, Anzeigen, Bearbeiten, Erstellen und Löschen von Apple Notizen. Automatisierungsfreigabe ist nötig, das Netzwerk wird nicht verwendet, die Daten bleiben in Apple Notizen.

## Tests

```bash
swift test
```

## Dokumentation

- [Architektur- und Leistungsplanung](Docs/architecture.md)
- [CLI-Integrationsreferenz](Docs/cli-reference.md)
- [Signatur- und Veröffentlichungsplanung](Docs/releasing.md)
- [Im Repository enthaltene Abhängigkeiten (Englisch)](../../../../mac/Vendor/README.md)
- [Drittanbieterhinweise (Englisch)](../../../../mac/Resources/ThirdPartyLicenses/README.md)

## Systemgrenzen

- macOS besitzt keine öffentliche Dynamic-Island-API; eine physische Notch wird aus `safeAreaInsets` und dem oberen Hilfsbereich abgeleitet, Displays ohne Notch nutzen dieselbe eigene Overlay-Simulation.
- DRM-Video, Anmeldefenster, Sperrbildschirm und einige exklusive Vollbild-Apps stellen möglicherweise keine Wiedergabedaten oder Overlay-Möglichkeiten bereit.
- Apps ohne Systemmedienintegration können ihre Audioquelle zeigen, aber Titel, Cover und Fortschritt nicht garantieren; pausierte, gestoppte und stumme Videos werden absichtlich verborgen.
- Ein Browser muss macOS-Dateifortschritt veröffentlichen oder erkennbare temporäre Dateien im Downloadordner nutzen, damit zisla einen Prozentsatz zeigt.
- Batteriezustand, Temperatur, aktuelle Leistung und Zubehörladestand hängen von Hardware, Verbindung und macOS-Daten ab; fehlende Felder werden als nicht verfügbar angezeigt.
- Office-zu-PDF benötigt LibreOffice oder OpenOffice; andere PDF-Vorgänge laufen lokal.
- Pakete sind nicht notarisiert und können beim ersten Start **Dennoch öffnen** benötigen. Stabile Releases verwenden ein selbstsigniertes Zertifikat, damit macOS-Freigaben spätere Updates überstehen; Sparkle prüft jedes Update zusätzlich mit dem eingebetteten öffentlichen EdDSA-Schlüssel vor Entpacken, Ersetzen und Neustart.

## Lizenz

[PolyForm Noncommercial License 1.0.0](../../../../LICENSE.md). Nichtkommerzielle Nutzung ist erlaubt; Verkauf und andere kommerzielle Nutzung dieser Software sind untersagt.
