import type { SiteContent } from '../content';

export const de: SiteContent = {
  meta: {
    documentTitle: 'zisla · Dynamischer Arbeitsbereich',
    description:
      'zisla ist ein nativer macOS-Arbeitsbereich für KI-Aufgaben, Tagesberichte und Aufnahmen, mit eigenen Tieren, Screenshots und zentralen Berechtigungen.',
    ogTitle: 'zisla · Bring das Aktuelle dorthin, wo du es siehst',
    ogDescription:
      'Behalten Sie KI-Aufgaben und Ihren Tag im Blick, nehmen Sie auf dem Mac auf, bearbeiten Sie Videos, importieren Sie Tiere und verwalten Sie Berechtigungen zentral.',
  },
  tagline: 'Nativer dynamischer Arbeitsbereich für macOS',
  header: {
    navAriaLabel: 'Hauptnavigation',
    brandHomeAriaLabel: 'zisla Startseite',
    menuOpenLabel: 'Navigationsmenü öffnen',
    menuCloseLabel: 'Navigation schließen',
    menuButtonTitle: 'Navigation öffnen',
    navItems: {
      help: "Hilfe",
      showcase: 'Funktionen',
      ai: 'KI-Ablauf',
      download: 'Download',
      changelog: 'Änderungsprotokoll',
      faq: 'FAQ',
      developers: 'Entwickler',
    },
    downloadCta: 'Laden',
    downloadCtaAriaLabel: 'Zum Download-Abschnitt springen',
    languageLabel: 'Sprache der Oberfläche',
    themeLabel: 'Erscheinungsbild',
    themeModes: { auto: 'Automatisch (System)', light: 'Heller Modus', dark: 'Dunkler Modus' },
  },
  hero: {
    eyebrow: 'NATIVER MACOS-ARBEITSBEREICH',
    title: 'zisla<br><em>Was gerade<br>passiert, dort,<br>wo du es siehst.</em>',
    lede: 'Sammle KI-Aufgaben, Medien, Dateien und Termine am oberen Bildschirmrand. Nach dem Kopieren zeigt eine eigene Aktionsleiste dort oben eine Vorschau und schlägt den nächsten Schritt vor. Sie erscheint bei Bedarf und tritt danach zurück.',
    downloadCta: 'Laden',
    downloadCtaAriaLabel: 'Laden',
    sourceCta: 'Quellcode ansehen',
    sourceCtaAriaLabel: 'Den Quellcode von zisla auf GitHub ansehen',
    hints: [
      'Zeiger nach oben bewegen – ohne Klick öffnet sich alles',
      'Nach dem Kopieren führt Command+N den nächsten Schritt aus',
      'Klappt von selbst zu und unterbricht die Arbeit nicht',
    ],
  },
  proof: {
    ariaLabel: 'Produktübersicht',
    items: {
      modules: { title: '{count} Module oben', desc: 'Nur die Abläufe, die du brauchst' },
      os: { title: 'macOS 14+', desc: 'Ein natives Desktop-Erlebnis' },
      displays: { title: 'Mehrere Displays', desc: 'Mit Notch und an externen Bildschirmen' },
      local: { title: 'Lokal zuerst', desc: 'Der KI-Status liest keine Gespräche' },
    },
  },
  showcase: {
    eyebrow: 'EIN EINSTIEG / ABLÄUFE DES ALLTAGS',
    title: 'Alltägliche Abläufe, <span>oben am Bildschirm geparkt.</span>',
    lede: 'Von KI-Aufgaben über die Zwischenablage bis zu Terminen und Systemstatus: zisla bündelt verstreute Schreibtisch-Abläufe an einem Einstiegspunkt.',
    ariaLabel: 'Funktionsübersicht von zisla',
    summaryMono: '{modules} MODULE / {groups} KATEGORIEN',
    summaryLede:
      "Diese Funktionen entsprechen dem aktuellen Quellcode und umfassen noch nicht veröffentlichte Entwicklungen. Die Versionshinweise Ihrer installierten Version nennen die verfügbaren Funktionen.",
    summaryNote:
      '{modules} Module am oberen Bildschirmrand und {features} eigenständige Funktionen: von Fenstervorschauen und Aufnahmen bis zur KI-Verwaltung und empfohlenen Apps.',
    groupNames: {
      island: 'Abläufe oben am Bildschirm',
      ai: 'KI-Ablauf',
      daily: 'Alltägliche Informationen',
      tools: 'Werkzeuge',
    },
    groupCount: '{count} Module',
    pointsAriaLabel: 'Kernpunkte von {name}',
    modules: {
      dashboard: {
        name: 'Start',
        caption:
          'Live-Karten erscheinen nur, solange eine Fokuszeit, eine KI-Aufgabe, ein Download oder eine gesendete Statuskarte aktiv ist – ohne Aktivität nimmt nichts zusätzlichen Platz ein. Auf der Startseite werden laufende KI-Aufgaben nach Anwendung gruppiert, und per zislactl card-update gesendete Statuskarten erscheinen direkt samt optionaler Schnellaktionen.',
        points: ['Erscheint bei Bedarf', 'Fortschritt in Echtzeit', 'Layout passt sich selbst an'],
      },
      shelf: {
        name: 'Ablage',
        caption: "Dateien auf der Ablage suchen, auswählen und teilen. ZIP oder PDF erstellen, Bilder skalieren oder konvertieren und an Notizen oder das Studio senden. Klicken Sie mit der rechten Maustaste auf einen Eintrag in der Ablage, um ihn auf dem Schreibtisch anzuheften. „Zwischengelagerte Screenshots bearbeitbar halten“ ist standardmäßig aktiviert. Wählen Sie auf der Screenshotkarte in der Ablage „Weiter bearbeiten“. Ablagevorgaben kopieren und verschieben Dateien, erstellen ZIP-Dateien, legen Originale in den Papierkorb, skalieren oder konvertieren Bilder, konvertieren Audio und öffnen die LAN-Übertragung. Teile ausgewählte Dateien per LAN-Übertragung über einen QR-Code oder einen Link, der 1 bis 60 Minuten gültig ist und mehrfach verwendet werden kann. Zum Download müssen beide Geräte im selben lokalen Netzwerk bleiben.",
        points: ['Suche, Sammelaktionen und Ablagevorgaben', 'Bilder als PDF und Schnellnotizen', 'Videos im Studio bearbeiten'],
      },
      clipboard: {
        name: 'Zwischenablage',
        caption:
          "Durchsuche den lokalen Verlauf und Text in Bildern. Filtere nach Typ oder Quell-App, speichere Favoriten und sende Einträge an Schnellnotizen. Aktiviere Einfügen in Kopierreihenfolge, um Text, Bilder und Dateien nacheinander zu sammeln und per eigenem Tastenkürzel oder Menüleiste einzeln einzufügen.",
        points: ["Verlauf in der Island", "Filter nach Typ", "Warteschlange in Kopierreihenfolge"],
      },
      aiMonitor: {
        name: 'KI-Überblick',
        caption:
          'Bündelt Aufgaben und Status aus KI-CLIs, Desktop-Apps und IDEs. Verlässliche Zahlen liefern Token-Verläufe und eine Beitrags-Heatmap; wählen Sie ein Datum für Eingabe-, Ausgabe- und Gesamttokens nach Anbieter und Modell. In den Einstellungen können Sie den Verlauf ansehen, vollständig als .xlsx exportieren oder löschen. Zeigt echte Kontingente, Rücksetzzeiten und Warnungen bei wenig Restkontingent, einschließlich 5h/7d-Fenstern und Grok Build-Budgets in US-Dollar, soweit verfügbar. Prompt- und Antworttexte werden nicht gelesen. Auch die kompakten Ansichten zeigen verbleibende Kontingente als Ringe. Wählen Sie Kontoregionen unabhängig voneinander; tägliche Nutzungswerte und Farben des verbleibenden Kontingents stimmen in allen Ansichten überein. Die Gemini- und Claude/GPT-Kontingente von Antigravity werden unabhängig überwacht, angezeigt und gemeldet. Gemini App nutzt für Chat-Kontingente ein Web-Cookie eines ausgewählten Google-Kontos; Gemini CLI bleibt getrennt. Der Token-Verlauf enthält die in den lokalen Antigravity-Unterhaltungsdatenbanken gespeicherte Nutzung. Grok Build importiert anfangs bis zu 168 Tage Nutzung und liest danach inkrementell mit 24 Stunden Überlappung. Monatliche Drittanbieter-Kontingente für Google AI Ultra werden pro Agent getrennt als OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini und fx · Gemini erfasst; Amp · Gemini wird lokal als nicht unterstützt angezeigt.',
        points: ['Aufgaben aus mehreren KI-Werkzeugen', 'Modellverlauf und .xlsx-Export', 'Kontingente und Rücksetzzeiten'],
      },
      keyboardSound: {
        name: 'Tastaturklänge',
        caption:
          'Spielt zu jedem Tastendruck eine von 20 integrierten Klangfarben mechanischer Tastaturen, mit regelbarer Lautstärke und natürlicher Tonhöhenstreuung sowie Loslassgeräusch, wo die Klangfarbe es vorsieht. Mit aktivierter lokaler Tippstatistik siehst du in der Island die Tagesübersicht, Verläufe, Historie, eine Zeitleiste je App und eine Heatmap je Taste inklusive F1-F12. Sprachmengen, Diktierdauer, Geschwindigkeit und eingesparte Zeit erscheinen ebenfalls im Tastatur-Dashboard. Neue Konfigurationen aktivieren Klänge und Tippstatistik; beide lassen sich einzeln abschalten.',
        points: [
          '20 integrierte Klangfarben',
          'Loslassgeräusch und Tonhöhenstreuung',
          'Tippstatistik separat schaltbar',
        ],
      },
      download: {
        name: 'Downloader',
        caption:
          "Füge einen Link ein oder lass zisla nach dem Aktivieren Links aus der Zwischenablage erkennen. Wähle ein verfügbares Video- oder Audioformat und nutze Cookies eines installierten Browsers, wenn ein Douyin-Download sie benötigt. Speichere im Standardordner oder einem eigenen, mit Quellsymbol, Fortschritt in Prozent und einer Wellenanimation beim Abschluss. Wähle den Downloadordner unter Einstellungen → Speicherort unabhängig von Screenshots und Aufnahmen. Bilibili-Links laden den ausgewählten Videoteil. Verwalte Komponenten unter Einstellungen → Benötigte Komponenten und aktiviere bei Bedarf tägliche Updates für bereits installierte Komponenten. Die offizielle yt-dlp-Komponente enthält Browser-Imitation. Zisla prüft sie offline vor der Installation oder dem Ersetzen; curl-impersonate muss nicht separat installiert werden. Ein optionaler Proxy unterstützt Mediendownloads, KI-CLI-Anfragen und verwaltete Werkzeuge.",
        points: [
          'Verfügbare Video- oder Audioformate wählen',
          'Browser-Cookies für Douyin',
          'Quellsymbol und Fortschritt',
        ],
      },
      agenda: {
        name: 'Termine und Wetter',
        caption:
          'Zeigt das Wetter am aktuellen Standort und an bis zu sechs gewählten Orten. Kalenderereignisse und Erinnerungen lassen sich ansehen, hinzufügen, löschen und abschließen. Ereignisse mit einem Besprechungslink zeigen ab 10 Minuten vor Beginn einen Countdown und erlauben den Beitritt per Klick. Erstellen Sie eine Besprechungsnotiz oder verknüpfen und lösen Sie vorhandene ortsbezogene Notizen. Die Aktualisierungszeit der Wetterliste steht in der Kopfzeile links neben der Schaltfläche zum Aktualisieren. Bei unvollständigen Wetterdaten ergänzen weitere Quellen das vollständigste Ergebnis. Verfügbare Teilinformationen bleiben erhalten, wenn die übrigen Daten nicht abrufbar sind.',
        points: ['Wetter und Kalender', 'Countdown 10 Minuten vorher', 'Beitreten und Notizen verknüpfen'],
      },
      mail: {
        name: 'Mail',
        caption:
          'Liest die in Mail aktivierten Konten. Prüfen Sie den Posteingang, markieren Sie eine oder alle in der Liste angezeigten Nachrichten als gelesen, antworten Sie, verfassen Sie Nachrichten oder verschieben Sie sie in den Papierkorb. Anhänge lassen sich beim Schreiben auswählen; fehlende Berechtigungen werden klar erklärt. Der Posteingang wird alle 5 Minuten im Hintergrund aktualisiert. Die Mailliste scrollt nur vertikal; lange Absender, Betreffzeilen und Vorschauen werden am Zeilenende gekürzt. Ist die Liste scrollbar, bleibt die Bildlaufleiste sichtbar, ohne die Zeilenbreite zu ändern. Ist die ausgewählte Nachricht noch in der Liste, wird sie beim erneuten Öffnen der Insel wieder angezeigt.',
        points: ['Accounts aus Mail', 'Antworten und verfassen', 'Nachvollziehbare Hinweise'],
      },
      quickNotes: {
        name: 'Kurznotizen',
        caption:
          'Basiert auf der System-App Notizen: Notizen ansehen, bearbeiten, neu anlegen und löschen, mit Markdown-Vorschau in Echtzeit – und mit Command+1 bis 9 direkt zu den ersten neun Notizen springen. Entwürfe werden automatisch nach Notizen zurückgeschrieben. Handschriftliche Anhänge lassen sich ansehen und der Text davor oder danach bearbeiten, während die Originale erhalten bleiben. Navigieren Sie mit Command und den Pfeiltasten zwischen Notizen. Eingefügter Text übernimmt die native Schrift des Fließtexts.',
        points: ['Daten liegen in Notizen', 'Markdown-Editor', 'Entwürfe automatisch gesichert'],
      },
      volumeMixer: {
        name: 'Lautstärkemixer für Apps',
        caption: 'Regeln Sie Lautstärke und Stummschaltung einzeln für Apps, die Audio abspielen. Erfordert macOS 14.4 oder neuer und die Berechtigung zur Aufnahme von Systemaudio. Lautstärkeeinstellungen bleiben je Anwendung gespeichert; veraltete Audioquellen verschwinden, wenn die Wiedergabe endet. Regle im Mixer der Insel Ausgabelautstärke und Bildschirmhelligkeit nebeneinander oder schalte das Standardmikrofon stumm. Hinweise zur Kamera- und Mikrofonnutzung erscheinen in der eingeklappten Insel. Wenn eine andere App das Mikrofon verwendet, während es stummgeschaltet ist, zeigt die Insel kurz den Stummschaltungsstatus an. Jede App zeigt Symbol, Name, Lautstärkeregler und Stummschalttaste in einer Zeile. Externe Displays zeigen links die Lautstärke und rechts die Helligkeit in derselben Zeile.',
        points: ['Lautstärke pro App', 'Einzeln stummschalten', 'macOS 14.4+'],
      },
      toolbox: {
        name: 'Kleine Werkzeuge',
        caption:
          'Fokustimer, Bildschirm wach halten, Bildschirmreinigung, Tastaturreinigung mit Sperre auch für F1-F12, Teleprompter, Spiegel und Papierkorb auf einer Seite. Den Pomodoro können Sie auch in der horizontalen und vertikalen Kompaktansicht pausieren, fortsetzen oder zurücksetzen und den Fortschritt verfolgen. Starten Sie die Bereinigung unnötiger Dateien in den Dienstprogrammen mit Ihren Systemeinstellungen und verfolgen Sie Fortschritt und Ergebnisse in der Insel. Der Timername gilt nur für die aktuelle Sitzung und wird nach deren Ende oder Abbruch auf den Standardnamen zurückgesetzt. In der eingeklappten Insel zeigt eine Sonne an, dass das Display eingeschaltet bleibt. Ein Laptop zeigt an, dass der Mac bei Inaktivität nicht in den Ruhezustand wechselt. Starten Sie neben dem Pomodoro-Timer mehrere benannte Countdowns. Jeden können Sie pausieren, fortsetzen oder abbrechen. Die Notch zeigt den nächsten Ablauf, die schwebende Insel bis zu zwei Zeilen. Beim Einschalten von „Display aktiv halten“ wird die Einstellung für den Systemruhezustand deaktiviert. Beim Ausschalten wird sie wieder aktiviert, sofern der Timer zum Wachhalten gerade nicht läuft. Die Einstellung bleibt auch nach dem Beenden von zisla aktiv; öffnen Sie zisla erneut und schalten Sie die Funktion direkt aus, um den normalen Ruhezustand wiederherzustellen. „Mac und Display wach (Timer)“ ist ohne separaten Schalter in der Toolbox enthalten. Die Funktion hält das Display für die gewählte Zeit eingeschaltet und verhindert den Ruhezustand bei Inaktivität oder geschlossenem Deckel (standardmäßig 30 Minuten). Bestätige bei Bedarf die Administratoranfrage. Du kannst die Restzeit prüfen oder den Timer vorzeitig beenden. Im skeuomorphen Toolbox-Modul sind die Symbole für Bildschirmreinigung, Tastaturreinigung, Dateibereinigung und Papierkorb im Ruhezustand reinweiß. Die Innenflächen der Symbole für Bildschirm, Tastatur und Papierkorb bleiben bis zum Darüberfahren, zur Aktivierung oder während einer Animation transparent.',
        points: [
          'Fokus-Timer',
          'Blockiert F1-F12 beim Reinigen',
          'Teleprompter und Spiegel · mit × oben rechts schließen · beim Schließen zentrierte Größenänderung und Inselinhalt einblenden',
        ],
      },
      system: {
        name: 'Systemstatus',
        caption:
          "Überwacht CPU, GPU, Arbeitsspeicher, Laufwerke, Netzwerk, Lüfter und verfügbare NVMe-SMART-Temperatur. Sehen Sie in den Einstellungen den minütlichen Verlauf für einen Zeitraum an, exportieren Sie .xlsx oder löschen Sie ihn. Prüfen Sie Batteriezustand, Zyklen, Temperatur, Kapazität, Geräte in der Nähe und öffentliche IPv4/IPv6. Wählen Sie automatische Energiemodi für Netz- und Batteriebetrieb, optional mit Stromsparmodus bei 20 % oder weniger. Laden Sie sofort auf 100 %, wenn macOS dies anbietet. Prüfen Sie Caches, Protokolle, Einstellungsreste und verwaiste KI-Arbeitsbereiche vor dem Verschieben in den Papierkorb; die Bereinigung kann alle 7, 15 oder 30 Tage laufen. Die geplante Bereinigung ist standardmäßig aus; wählen Sie nur vertrauenswürdige oder alle bearbeitbaren Elemente, auch solche mit Prüfbedarf. Führen Sie die Bereinigung im Hintergrund aus und sehen Sie Fortschritt und Ergebnis in der Insel. Finden Sie doppelte App-Installationen und Überreste von App-Updates. Überwachungssymbole lassen sich einzeln, in zwei Zeilen oder als kombiniertes Statussymbol anzeigen. Verlaufsdiagramme laden den gewählten Datumsbereich; Exporte enthalten weiterhin den vollständigen Verlauf. Konfiguriere den automatischen Wechsel des Energiemodus unter Einstellungen → Systemstatus und Bereinigung → Energiemodus.",
        points: [
          'Überwachung bis zum Chip',
          'Verlaufsdiagramme und .xlsx-Export',
          'Vor dem Verschieben in den Papierkorb prüfen',
        ],
      },
    },
  },
  extensions: {
    eyebrow: 'IN DER ISLAND UND DANEBEN',
    title: 'Auch abseits der Island <span>ein Werkzeug für den Schreibtisch.</span>',
    lede: 'Bildschirmfotos, Bild- und Audiowerkzeuge, Spracheingabe, Medien, Browser-Downloads und KI-Verwaltung erscheinen dort, wo sie leicht erreichbar sind.',
    ariaLabel: 'Eigenständige Schreibtisch-Funktionen',
    summaryMono: 'JENSEITS DER ISLAND',
    summaryLede: 'Häufig genutzte Funktionen, jede an ihrem natürlichen Platz.',
    summaryNote:
      'Fenstervorschauen, Aufnahmen und Schnellaktionen bleiben griffbereit; empfohlene Apps helfen dir, weitere Desktop-Werkzeuge zu entdecken.',
    features: {
      floatingIsland: {
        title: 'Eine schwebende Insel für Ihre Anordnung',
        description: 'Nutzen Sie die Kameraposition oder wählen Sie eine eigene Position an einem Bildschirmrand. Sie bleibt beim Moduswechsel gespeichert. Horizontale und vertikale Kompaktansichten passen ihre Länge an Statussymbole, KI-Aufgaben, Downloads und Medien an und können weitere Informationen anzeigen. Ordnen Sie die Module unter Einstellungen → Dynamic Island-Layout per Drag-and-drop neu oder stellen Sie die Standardreihenfolge wieder her. Auf derselben Seite können Sie die Priorität kompakter Statusinformationen ändern. Bei mehreren angeschlossenen Bildschirmen lässt sich unter Einstellungen → Allgemein → Bildschirmmodi für jeden Bildschirm der Dynamic Island-Modus (Kameraposition oder eigene Position), der Notch-Modus oder das Ausblenden wählen. Bei einem Bildschirm ist diese Einstellung verborgen und die globale Darstellung gilt; beim erneuten Anschließen werden die gespeicherten Einstellungen wiederhergestellt. Aufklappen, Schnellaktionen, Aufnahmen und vorübergehende Meldungen ersetzen nur die Insel auf dem jeweiligen Bildschirm. Wähle die Bildschirme für Aktivitätsmitteilungen unabhängig vom Insellayout. Für jeden Bildschirm mit sichtbarer Insel lässt sich das Material im eingeklappten Zustand separat wählen: Schwarz, Milchglas oder Liquid Glass. Ohne eigene Materialauswahl gilt das globale Material. Drücken Sie bei ausgeklappter Insel Command+Linkspfeil oder Command+Rechtspfeil, um die sichtbaren Module der Reihe nach zu wechseln. „Schwebende Inseln im eingeklappten Zustand“ ist standardmäßig deaktiviert. An der Notch oder Kameraposition erscheinen kurzzeitige Hinweise, Kontingente und Downloadfortschritt in seitlichen Kapseln. Pro Seite gibt es höchstens eine Kapsel. Die Mikrofon-Stummschaltung ist ein kurzzeitiger Hinweis. Er folgt der Priorität temporärer Hinweise und verschwindet nach der bestehenden Anzeigedauer automatisch. Für ein stummgeschaltetes Gerät wird kein dauerhaftes Symbol angezeigt. Alle Kapseln sind so hoch wie die Stummschaltkapsel. Länger laufende KI-Aufgaben und Medien bleiben in der Hauptinsel. In beiden Kontingentansichten steht das Symbol des jeweiligen Anbieters in der Mitte des Rings. Die kompakte Ansicht zeigt nur Ring und Symbol, die detaillierte Ansicht zusätzlich Werte. Die Breite der detaillierten Kapsel richtet sich nach ihrem Inhalt. Das Haustier rückt auf seiner Seite nach außen. Bei der Animation im iPhone-Stil bewegt sich die Kapsel von der Hauptinsel weg. Der Verbindungssteg dehnt sich, ist an der Hauptinsel dicker und verjüngt sich zur Kapsel, links und rechts spiegelbildlich, bevor er sich einschnürt und abreißt. In Ruhe ist die Kapsel vollständig getrennt. Beim Ausblenden läuft die Bewegung rückwärts und die Kapsel verbindet sich wieder mit der Hauptinsel. Die Kapseln bleiben in Screenshots sichtbar. Alle schwebenden Inseln und temporären Stege übernehmen das gewählte Material im eingeklappten Zustand — Schwarz, Milchglas oder Liquid Glass — einschließlich der Auswahl pro Display. Unter Einstellungen → Allgemein → Dynamic Island-Stil bietet „Dynamic Island-Optik“ die Optionen „Skeuomorph“ und „Flach“ (Standard); „Skeuomorph“ bietet einen mechanischen Timer mit skalierter Metallwalze und festem Zeiger, einstellbar durch Ziehen oder Scrollen, bewahrt dabei die klaren Button-Formen der Insel und ergänzt feine Glas-Schattierung, dezente Leuchtakzente beim Zeigen oder Aktivieren sowie eine Vertiefung beim Drücken; Glanzlichter bleiben dezent. Bei laufendem oder pausiertem Timer lässt sich die Dauer nicht mit der Walze ändern. „Bildschirm reinigen“ breitet Schwarz vom Klickpunkt über den gesamten Bildschirm aus (sofort bei „Bewegung reduzieren“); „Display aktiv halten“ behält im skeuomorphen Stil Sonne und Text links sowie einen weichen goldenen Lichtfluss rechts, mit dezenter Dauerbewegung nur im aktiven Zustand und Stillstand bei „Bewegung reduzieren“. Die geöffnete Insel und gemeinsame Glasflächen (etwa Befehlspalette und Schnellaktionen) folgen sowohl im Modus Liquid Glass als auch bei Mattglas der Einstellung unter Einstellungen → Allgemein → Erscheinungsbild: In Hell verläuft der untere Bereich zu einem helleren, weißlich durchscheinenden Ton, in Dunkel zu einem rauchgrauen Ton (bei „Transparenz reduzieren“ mit entsprechenden undurchsichtigen Verläufen). Unter Einstellungen → Allgemein → Dynamic Island-Stil fügt „Jahreszeiten-, Fest- & Stadtkulisse“ (standardmäßig aus) dezente Eckenmotive hinzu, die automatisch der aktuellen Jahreszeit, Feiertagen und der App-Sprache folgen (zudem erscheinen dezente Live-Wettereffekte im Suchfeld und oben in den Einstellungen bei aktiviertem Wetter); bei „Bewegung reduzieren“ bleiben sie statisch. „Systemmitteilungen spiegeln“ (standardmäßig aus, unter Einstellungen → Funktionen → Infos und Mitteilungen) spiegelt macOS-Mitteilungsbanner anderer Apps über ereignisgesteuerte Bedienungshilfen ohne Polling in die Dynamic Island. Ein Klick öffnet die Quell-App, × schließt den Hinweis; eigene Zisla-Hinweise werden ausgeschlossen.',
        detail: 'Eigene Position · Dauerhafte Statussymbole · Anpassbare Informationen · Neue Verbindung ersetzt den alten Hinweis',
      },
      dailyBriefing: {
        title: 'Ihr Tag als Tagesbericht',
        description: "Wählen Sie aus acht Vorlagen und bestimmen Sie Nutzungs-, Tipp-, System- und zisla-Aktivitätsdaten. Prüfen Sie die Vorschau und exportieren Sie ein PNG manuell oder täglich zur gewählten Zeit. Der Bildschirmzeitverlauf wird nur bei Aktivierung und Verfügbarkeit verwendet. Wählen Sie einen eigenen Exportordner unter Einstellungen → Speicherort. Echte Kontingente der Konten und die Zeit ihrer Abfrage lassen sich ebenfalls aufnehmen. Der automatische Export wird zur gewählten Uhrzeit geplant und verwendet vorhandene Systemmesswerte erneut.",
        detail: '8 Vorlagen · Inhalte wählen · Vorschau und geplanter PNG-Export',
      },
      userCare: {
        title: 'Erinnerungen während der Arbeit',
        description: 'Stellen Sie das Intervall für Pausen, Trinken, Bewegung und Augenruhe ein. Die Meldungen wechseln je nach Thema und Tageszeit. Natürliche Pausen, Sperren und Ruhezustand setzen die Zeitmessung zurück. Fokusabschluss und Notizaktionen können kurze Rückmeldungen zeigen. In den Einstellungen aktivierbar.',
        detail: 'Einstellbares Intervall · Tageszeitbezogene Meldungen · Zufällige Emojis und Kaomojis',
      },
      contextNotes: {
        title: 'Notizen am passenden Ort',
        description: 'Speichern Sie eine bearbeitbare Notiz zu einer Webseite, einem App-Fenster oder dem Schreibtisch und sehen Sie sie bei der Rückkehr. Hängen Sie Fensterbilder an, verwalten Sie Notizen in der Ablage und setzen Sie wiederkehrende Erinnerungen von einer Stunde bis drei Tagen oder schalten Sie sie aus.',
        detail: 'Ortsbezogene Notizen · Fensterbilder · Wiederkehrende Erinnerungen',
      },
      recording: {
        title: 'Aufnehmen und bearbeiten im Studio',
        description: "Bildschirm, Fenster oder Bereich aufnehmen, Spuren, Untertitel und Bild-/Stimmeffekte bearbeiten und exportieren. Mit HDR auf unterstützten Geräten und Medienimport aus der Ablage. Bei Bildschirm- und Bereichsaufnahmen kannst du die Dynamic Island mit aufnehmen. Die Option ist standardmäßig aus und gilt nicht für Aufnahmen einzelner Fenster. Der Teleprompter in der Aufnahmeleiste bleibt im Vordergrund und wird standardmäßig nicht aufgenommen.",
        detail: 'Porträt- und Stimmeffekte · Farbige Cursorspuren · Mehrspurwiedergabe und Export',
      },
      permissions: {
        title: 'Systemberechtigungen an einem Ort',
        description: "Prüfen Sie den Status unter Einstellungen → Berechtigungen, starten Sie unterstützte Anfragen oder öffnen Sie die zuständige Systemseite. Nach erteilter Freigabe wird der Berechtigungsstatus aktualisiert. Eine Ziehhilfe erleichtert das Hinzufügen der Anwendung bei entsprechenden Berechtigungen. Der Ring unter Einstellungen → Berechtigungen zeigt die Anzahl erteilter Berechtigungen im Verhältnis zur Gesamtzahl.",
        detail: "Berechtigungsstatus · Anfragen und Links",
      },
      imageTools: {
        title: 'Bildwerkzeuge',
        description: 'Neun lokale Werkzeuge in den Einstellungen: Komprimieren; PNG, JPEG, WebP, AVIF und JPEG XL umwandeln; Skalieren und Zuschneiden; das kleinste Format vergleichen; Drehen und Spiegeln; Wasserzeichen; Mosaik und Weichzeichnen; Text- und Tabellenerkennung; Freistellen. Exportieren Sie Stapel oder ZIP-Dateien mit eigenem Bildordner unter Einstellungen → Speicherort. Text- und Bildwasserzeichen lassen sich einzeln oder wiederholt auf der ganzen Seite platzieren; Farbe (nur Text), Position (Einzelplatzierung), Größe, Deckkraft, Drehwinkel und Abstand (Kacheln) sind einstellbar.',
        detail: '9 lokale Werkzeuge · Fünf Formate · Stapel- und ZIP-Export · Animationen passend zum Vorgang',
      },
      audioTools: {
        title: 'Audiowerkzeuge',
        description: '27 lokale Vorgänge in den Einstellungen, etwa Umwandeln, Komprimieren, Schneiden, Aufteilen, Verbinden und Mischen, Audio aus Videos extrahieren, LUFS-Normalisierung, Blenden, Tempo und Tonhöhe, Rausch- und Stilleentfernung, EQ, Dynamik, Kanäle und Tags. FFmpeg und ffprobe sind erforderlich; wählen Sie eine Datei oder einen Ordner für den Export.',
        detail: '27 lokale Vorgänge · Bearbeiten und Mischen · FFmpeg und ffprobe · Animationen passend zum Vorgang',
      },
      pdf: {
        title: 'PDF-Werkzeuge',
        description: "In den Einstellungen verfügbar. 13 Vorgänge, die vollständig auf deinem Mac laufen: zusammenführen, aufteilen, drehen, beschneiden, Bilder und Office-Dateien umwandeln, in Bilder umwandeln, Text exportieren, Text- oder Bildwasserzeichen setzen, Seitenzahlen ergänzen, verschlüsseln, Passwort entfernen und Metadaten bearbeiten. Eine gemeinsame Seite zum Hinzufügen von Wasserzeichen bietet Text und Bild, einzeln oder wiederholt auf der ganzen Seite. Farbe (nur Text), Position (Einzelplatzierung), Größe, Deckkraft, Drehwinkel und Abstand (Kacheln) sind einstellbar. Der Dokumenttext bleibt auswählbar. Beim Wasserzeichenexport bleiben Zielseite, Position und Zoom interner PDF-Links erhalten.",
        detail: '13 lokale Werkzeuge · Reihenfolge selbst bestimmen · Nichts verlässt den Mac · Animationen passend zum Vorgang',
      },

      windowPreviews: {
        title: 'Fenster ansehen, per Klick wechseln',
        description:
          'Sehen Sie Fenster vom Dock oder über Command-Tab in der Vorschau und aktivieren Sie ein Fenster per Klick auf seine Karte. Fenster bleiben von älter (links) nach neuer (rechts) sortiert, und beim Zeigen auf eine Dock-Vorschaukarte wird das Fenster vorübergehend eingeblendet. Neue Konfigurationen aktivieren die Funktion; verwalten Sie sie und ihre Berechtigungen in den Einstellungen. Geschlossene und doppelte Fenster werden herausgefiltert; bei geöffneten Dock-Kontextmenüs bleiben die Vorschauen ausgeblendet.',
        detail: 'Dock und Command-Tab · Fenster per Klick wechseln · In Einstellungen regelbar',
      },
      capture: {
        title: 'Bildschirmfotos, Scroll-Aufnahmen und Anheften',
        description: 'Mit „Intelligente Bereichsauswahl“ folgen „Rechteck“ und „Textmarker“ Text und Links über Zeilenumbrüche hinweg. Der Eckenradius für „Rechteck“ ist einstellbar. ' +
          'Erstellen, anheften oder verbinden Sie scrollende Screenshots mit eigenen Kurzbefehlen. Markieren Sie Bereiche, extrahieren Sie Bildteile, runden Sie Ecken ab und behalten Sie Anmerkungen beim Export. Erkennen und kopieren Sie Text, übersetzen und kopieren Sie ihn oder exportieren Sie erkannte Tabellen als .xlsx. Legen Sie Screenshots in der Ablage ab. Kurzbefehle werden auf Konflikte mit Spracheingabe und Schnellaktionen geprüft. Der Speicherdialog öffnet sich im Screenshotordner unter Einstellungen → Speicherort. Angeheftete Screenshots bleiben bei weiteren Aufnahmen erhalten. Lange Aufnahmen unterstützen langsames automatisches Scrollen; auf kompatiblen Geräten sind HDR-Bildschirmfotos möglich. Das Einrasten an Fenstern berücksichtigt auch das Einstellungsfenster von zisla. Angeheftete Bilder passen sich ihrem Rahmen an, wenn Sie über die Werkzeugleiste oder das Trackpad zoomen oder eine Ecke ziehen. „Zwischengelagerte Screenshots bearbeitbar halten“ ist standardmäßig aktiviert. Wählen Sie auf der Screenshotkarte in der Ablage „Weiter bearbeiten“. „Änderungen anwenden“ aktualisiert denselben Eintrag und lässt den Editor geöffnet. Starten Sie nach dem Anheften eines Bildes eine weitere Bildschirmaufnahme und bewegen Sie den Zeiger über das angeheftete Bild, damit sich die Auswahl an dessen Fenster ausrichtet. Intelligentes Schwärzen erkennt ausgewählte sensible Texte lokal auf diesem Mac und deckt sie mit Weichzeichnen oder Mosaik ab. Die Stärke ist einstellbar; Weichzeichnen startet mittel. Mosaik ersetzt den abgedeckten Bereich durch deckende synthetische Blöcke, ohne Originalpixel abzutasten.',
        detail: 'Markieren und extrahieren · Erkennen, übersetzen und kopieren · Runde Ecken und .xlsx',
      },
      voice: {
        title: 'Spracheingabe und Aufbereitung',
        description:
'Mit einer Taste umschalten oder zum Sprechen gedrückt halten: Die Spracherkennung des Systems lässt sich mit Fachwortlisten und eigenen Schlüsselwörtern ergänzen. Optional korrigieren Ollama, LM Studio oder ein entferntes Modell das Transkript unter Beibehaltung des Sinns und formatieren ausdrücklich aufgezählte Punkte. Einstellungen → Systemmonitor und Bereinigung kann gespeicherte Audiodateien nach 7, 15 oder 30 Tagen löschen und Transkripte behalten; die automatische Bereinigung ist standardmäßig aus. Das optionale offizielle Plugin „LipSense“ (dev.zisla.lip-reading, standardmäßig aus) lädt lokale Lippenlesemodelle für Englisch und Mandarin getrennt herunter und entlädt das aktive Modell im Leerlauf. Lege Kurzbefehl und Aufnahmemodus unter Einstellungen → Spracheingabe fest. Aktiviere LipSense einmalig unter Einstellungen → Plugins. Die Seite Spracheingabe zeigt den Kombinationsstatus und den Modellzugang. Die System-Spracherkennung unterstützt Chinesisch und Englisch. LipSense bietet Lippenlesemodelle für beide Sprachen an. Das chinesische Modell ist etwa 1,1 GB groß und ausschließlich für nichtkommerzielle Forschung lizenziert. Für das Lippenlesemodell und den Wortschatz verwendet zisla bei der Mac-Region Festlandchina zuerst ModelScope, sonst Hugging Face. Schlägt der Download fehl, versucht zisla die andere Quelle. Laden Sie das Modell unter Einstellungen → Spracheingabe herunter. Der Download läuft nach dem Schließen der Einstellungen weiter. Auf der Dynamic Island zeigt „Start“ den Fortschritt auf einer eigenen Karte. Wähle unter Einstellungen → Spracheingabe eine Sprache oder folge dem System. Lade jedes Lippenlesemodell einzeln herunter. Wenn das passende Modell installiert und der Kamerazugriff erlaubt ist, kombiniert LipSense Audio und Lippenlesen bei der globalen Spracheingabe, in Glider und in Luma / Orbit. Zudem stehen in den Spracheingabe-Einstellungen der Standardmodus sowie optionale Kurzbefehle für kombiniert, nur Sprache und nur Lippenlesen bereit. Die Mandarin-Gewichte sind ausschließlich für nicht kommerzielle Forschung bestimmt.',
        detail: 'Zwei Aufnahmearten · Wortlisten und Schlüsselwörter · Modell optional',
      },
      media: {
        title: 'Medien und Systemklänge',
        description:
          'Steuere die laufende Wiedergabe oben in der Island oder wähle einen Hintergrundklang von macOS. Beim Sperren, beim Bildschirmschoner oder im Ruhezustand des Displays kann er sich automatisch beenden. Wählen Sie Wellenform oder Cover-Leuchten; der Wiedergabefortschritt erscheint auch in kompakten und schwebenden Ansichten. Sieh alle beteiligten Künstler und lies den Liedtext im Takt der Musik mit. Im eingeklappten Detailmodus wird ohne synchronisierten Liedtext (einschließlich Videos) automatisch in den Kompaktmodus gewechselt. Fehlen globale MediaRemote-Metadaten oder stammen sie von einer anderen App, fragt zisla die aktive Audio-App per Bundle-ID ab, um den Titel des abgespielten Inhalts vor dem Rückfall auf den App-Namen anzuzeigen.',
        detail: 'Wiedergabesteuerung · Songtexte synchron · Klang endet automatisch',
      },
      browserDownloads: {
        title: 'Fortschritt von Browser-Downloads',
        description:
          'Erkennt Downloads in Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera und Arc und zeigt Quelle und Fortschritt in Echtzeit am oberen Bildschirmrand. Der Fortschritt zeigt den tatsächlichen Zieldateinamen, wenn der Browser ihn bereitstellt. Eine .crdownload-Datei im temporären Systemordner allein löst keine Downloadanzeige aus. Die .part-Dateien von Kommandozeilenwerkzeugen erzeugen keine Browserdownloadkarten. Fehlt die temporäre Datei, verschwindet die Karte nach etwa 0,5 Sekunden. Ein später bestätigter erfolgreicher Transfer bietet weiterhin Ordner öffnen an.',
        detail: '8 Browser · Quelle erkannt · Hinweis bei Abschluss',
      },
      copyAssistant: {
        title: 'Schnellaktionen und nächste Schritte',
        description:
          "Nach dem Aktivieren erscheinen kopierter Text, Links, Dateien oder Bilder in einer eigenen Leiste am oberen Bildschirmrand. Er erkennt Links, Namen lokal installierter Apps und Emoji-Namen und kann kopierte Geldbeträge zu aktuellen Wechselkursen umrechnen; alle nächsten Schritte führt er erst nach deiner Bestätigung aus. Öffne nach einem Browserdownload oder AirDrop-Empfang den Zielordner über Schnellaktionen. Unterstützt die standardmäßigen und selbst gewählten Chrome-Downloadordner, unabhängig von der Anzeige des Downloadfortschritts. IP-Abfragen und das Öffnen von Links sind getrennte Aktionen. Währungsumrechnungen erkennen lokale Untereinheiten; der Emoji-Katalog enthält Emoji 18.0. Gespeicherte Texte und Bilder verwenden den separaten Schnellaktionenordner unter Einstellungen → Speicherort. Wenn sich eine App nicht öffnen lässt, prüfen Schnellaktionen ihre Integrität, Signatur und die macOS-Sicherheitsrichtlinien. Nach bestandener Prüfung können sie Quarantänemerkmale entfernen und die App öffnen. Ändere unter Einstellungen → Schnellaktionen die Aktionsreihenfolge je erkanntem Typ. Geldbeträge unterstützen regionale Währungssymbole und vorangestellte Währungscodes. Die Befehlserkennung unterstützt Here-Dokumente. Wählen Sie unter Einstellungen → Schnellaktionen → Suchmaschine Yuanbao-Suche oder eine andere Suchmaschine. Außerdem lassen sich kopierte Stichwörter über Einstellungen → Schnellaktionen nach wählbarer Abgleichspriorität (Schnellnotizen zuerst oder Zwischenablage zuerst) mit Schnellnotizen und dem Zwischenablageverlauf abgleichen (ohne identische Selbsttreffer) und als Treffer zum Einfügen in die Zwischenablage kopieren. „Hinweis, wenn macOS eine App nicht öffnen kann“ ist standardmäßig aktiviert und benötigt Zugriff auf die Bedienungshilfen. Eine ausdrückliche Aktion startet kopierte Shell-Befehle in Terminal oder iTerm oder still im Hintergrund.",
        detail: 'Lokale Erkennung · Schnellnotizen- & Verlaufsabgleich · Standard Command+N',
      },
      aiManagement: {
        title: 'KI-CLIs und Skills verwalten',
        description:
          "Erkenne, installiere, aktualisiere und entferne verbreitete KI-CLIs in den Einstellungen und sieh und verwalte lokale Skills – so wechselst du seltener zwischen Terminals und Werkzeugen. Wählen Sie automatische Updates für installierte CLIs mit unterstützter Versionsprüfung und synchronisieren Sie Skills per Symlink oder Dateikopie.",
        detail: 'Erkennen und installieren · Aktualisieren und entfernen · Lokale Skills',
      },
      pet: {
        title: 'Maskottchen in der Island',
        description:
          'Die Tiere bleiben in einem Raster mit 6 Spalten sichtbar; importierte Tiere stehen zuerst, und der 300 Punkte hohe Bereich lässt sich vertikal scrollen. Importieren Sie Tiere oben in diesem Bereich und entfernen Sie importierte Tiere über ihre Karten. Ausgewählte Karten verwenden dieselbe neutrale Liquid-Glass-Oberfläche wie die Darstellungseinstellungen. Die innere Bildlaufleiste bleibt sichtbar; oben und unten gelten dieselben Ausblend- und Skalierungseffekte wie auf der Einstellungsseite. Bei der Zufallsrotation steht Wechselintervall direkt unter Haustiermodus, gefolgt von der Seitenwahl. Bei der Zufallsrotation wird Alle auswählen zu Alle abwählen, sobald alle Tiere ausgewählt sind. Eine leere Auswahl blendet das Tier aus, bis Sie wieder eines auswählen. ' +
          'Wählen Sie aus dem erweiterten Tier- und Figurenkatalog oder importieren Sie ein unterstütztes Bild, eine Animation oder ein Video mit eigenem Namen. Sehen Sie sich die Tiere in der Vorschau an. Behalten Sie eines oder lassen Sie zisla um Mitternacht nach Ortszeit oder in einem eigenen Intervall ein Tier aus Ihrer Auswahl auslosen. Platzieren Sie das Tier auf einer Seite der Insel und entfernen Sie importierte Tiere in den Einstellungen. Animationen dürfen höchstens 30 Sekunden, Dateien höchstens 100 MB umfassen. Wenn Sie die Insel auf einem Bildschirm ausklappen, bleiben die Haustiere auf den anderen Bildschirmen an ihrem Platz. Prüfen Sie vor dem Import eines Haustiers die Vorschau des ersten Bildes.',
        detail: 'Tiervorschau und zufälliger Wechsel · Bilder und Videos importieren · Eigene Tiere entfernen',
      },
      lockScreen: {
        title: 'Informationen im Sperrbildschirm',
        description:
          "Zeig bei Bedarf Datum, Status und laufende Wiedergabe im Sperrbildschirm von macOS.",
        detail: "Selbst aktivieren · Nimmt keinen Fokus",
      },
      agentChat: {
        title: "Luma · Agent-Chat",
        description: "Offizielles Plug-in, standardmäßig aus. Unter Einstellungen → Plug-ins aktivieren und über die Luma-Seite in Dynamic Island oder die Befehlspalette öffnen. Werkzeuge laufen automatisch mit ausklappbarem Verlauf für Eingaben und Ergebnisse; wenn eine Desktop-Aktion nötig ist, ruft `operate_mac` den aktivierten und eingerichteten Glider automatisch gemäß dem Berechtigungsmodus des Chats auf, und pro Chat sind Denktiefe (oder aus), Kontextfenster und 3 Berechtigungsstufen (Jedes Mal fragen / Automatisch genehmigen / Voller Zugriff) einstellbar. Per Rechtsklick umbenennen, nach Finder-Ordnerpfad gruppieren oder archivieren; Wiederherstellung und Löschen erfolgen unter „Archivierte Chats“. Vollständig in eigenem Swift HTTP umgesetzt, mit lokalen Modellen, 4 Remote-Protokollen (OpenAI-kompatibel, OpenAI Responses, Anthropic-kompatibel, Gemini-kompatibel) samt Magpie-ähnlichem Editor (Protokollerkennung, Testmodell, Einzelmodell-Test, Mehrfachmodellliste, eigenes/abgerufenes Symbol, API-Schlüssel ein-/ausblenden, erkannte Kontextfenster) sowie lokalen Gateways CC Switch (15721) und magpie (3425) ohne Kopieren von Zugangsdaten. Automationen (geplante Aufgaben) stehen in der Luma-Seitenleiste bereit: einmalig, Intervall (alle N Minuten), täglich und wöchentlich, jeweils mit eigenem Modell, Berechtigungsmodus, Ein-/Ausschalter, „Jetzt ausführen“ und eigenem Chatverlauf (gespeichert in `Luma/sessions.sqlite`). Wähle Nachrichtentext aus, um ihn zu kommentieren oder zu beantworten. Verzweige ab einem Gesprächsschritt und füge Bilder und Dateien ein oder hänge sie an. Der Kurzbefehl für einen neuen Chat (Standard: ⌃⇧N) erweitert die Dynamic Island und öffnet den neuen Chat in Luma. Wähle das Modell unter dem Eingabefeld. Mit dem + links fügst du Anhänge, App-Schnappschuss und Schnappschuss auswählen (Einrast-Auswahl im Glider-Stil) hinzu, mit dem Mikrofon neben der Sendetaste diktierst du Text (⌘D). Standard-Kurzbefehle für App-Schnappschuss: dreimaliges Drücken von U für Luma und dreimaliges Drücken von R für Orbit. Nimm sie in den Luma- oder Orbit-Einstellungen neu auf (eine einzelne einfache Taste löst per Dreifachtipp aus, eine einzelne Modifikatortaste per Doppeltipp und eine Tastenkombination beim Drücken; Einzeltasten-Kurzbefehle benötigen Eingabeüberwachung, und gedrückte Tasten werden weiterhin in die App im Vordergrund eingegeben). Aufnahmen benötigen Bildschirmaufnahme, und Bedienungshilfen-Text (AX) benötigt Bedienungshilfen. Das Feld wächst von 1 auf 5 Zeilen. Danach kannst du darin scrollen. Bietet eine Live-Ansicht für Denken und Ausführungsablauf im nanobot-Stil (gestreamtes Reasoning, vertikale Zeitleiste, Schrittdauern sowie ausklappbare Markdown-Gedanken- und Tool-Ein-/Ausgabekarten in SQLite).",
        detail: "Chats und Archive werden auf diesem Mac gespeichert.",
      },
      orbit: {
        title: "Orbit · Desktop-Assistenten (vorläufiger Name)",
        description: "Offizielle Erweiterung, standardmäßig aus. In Einstellungen → Erweiterungen aktivieren und auf der Dynamic Island über „Neuer Bot“ Bots mit offiziellen (Offline-official.json) oder Drittanbieter-Vorlagen (third-party.json) anlegen. Jeder Bot hat einen dauerhaften Chat, ein editierbares „Langzeitgedächtnis“ (auch per `update_memory` aktualisierbar) und einen integrierten oder eigenen Bild-/GIF-Avatar (animiert bei Aktivität, mit Seitenleisten-Gruppen (ohne Archiv, mit eigener Orbit-Einstellungsseite für das App-Schnappschuss-Kürzel, Bot-Erstellung/-Verwaltung/-Delegation, geteilte Skills, Ausblenden/Duplizieren, ⌘K und @), beachtet Bewegung reduzieren) sowie Sprache, Besprechungsentwürfe, Anhänge, App-Schnappschuss / Schnappschuss auswählen (Einrast-Auswahl im Glider-Stil; Standard: dreimaliges Drücken von U für Luma und R für Orbit; konfigurierbar in den Luma- oder Orbit-Einstellungen, wobei eine einzelne einfache Taste per Dreifachtipp und eine einzelne Modifikatortaste per Doppeltipp mit Eingabeüberwachung auslöst, während Tasten weiterhin in die App im Vordergrund eingegeben werden, und eine Tastenkombination beim Drücken greift; es gelten Bildschirmaufnahme- und Bedienungshilfen-Berechtigungen) und geplante Aufgaben. Lokal in SQLite unter Orbit/bots.sqlite getrennt von Luma gespeichert. Jeder Bot unterstützt Denkintensität, Kontextfenster und 3 Berechtigungsstufen und nutzt automatisch `operate_mac` über Glider (falls aktiv und konfiguriert) oder integriertes Computer Use (wenn Glider aus ist). Das Gedächtnis nutzt ein 3-Schichten-System (Bot-Speicher, geteilter Speicher, Tagesprotokoll) mit `manage_memory`, Auto-Erinnerung, Deduplizierung, 30-Tage-Aufbewahrung, Referenzen mit Ein-Klick-Vergessen und Privatmodus.",
        detail: "Bots, Langzeitgedächtnis, GIF-Avatare, Sprache und geplante Aufgaben in der Dynamic Island verwalten.",
      },
      localPlugins: {
        title: "Plug-in-Verzeichnis",
        description: "Unter Einstellungen → Plug-ins können Sie offizielle Plug-ins und Plug-ins von Drittanbietern nach Name, ID oder URL suchen. Importieren Sie einen Ordner oder eine ZIP-Datei. „Ausprobieren“ zeigt die Meldung aus dem Manifest an. „Löschen“ entfernt den lokalen Eintrag. Aktivieren Sie auf derselben Seite das offizielle Plug-in Glider (vorläufiger Name, standardmäßig aus), um Ihren Mac per Sprache oder Text mit einem bildfähigen Modell anzuleiten oder zu steuern. Das Modell erhält nur ein Bild des Zielfensters. Sensible Aktionen warten auf Bestätigung. Standardmäßig startet ⌃⇧A die Spracheingabe, ⌃⇧B die Texteingabe und ⌃⇧C die Zielauswahl. Das Eingabefeld erscheint mittig unter der Dynamic Island. Das Eingabefeld schlägt den nächsten Schritt anhand des lokalen Kontexts und Verlaufs vor; zum Übernehmen Tab drücken. Auf einem Mac mit Apple-Chip und macOS 27 oder neuer laden Sie Qwen3-VL 2B unter Einstellungen → Glider herunter. Auf der Dynamic Island zeigt „Start“ für jeden Download eine eigene Fortschrittskarte. Glider öffnet die angegebene App und prüft vor jedem Schritt das Bild und die zugänglichen Bedienelemente des Zielfensters. Den Status von Glider sehen Sie unter KI-Info → Aufgabe ausführen. Esc schließt Glider und stoppt die Aufgabe nur, wenn das Glider-Panel den Tastaturfokus hat. Aktivierte Plug-ins mit eigener Seite erscheinen in der Gruppe Plug-ins unter Sonstige. Wählen Sie unter „Aktionsfreigabe“ die Option „Intelligente Freigabe“ (Standard) oder „Direkt ausführen“. „Aktionscursor anzeigen“ (`showCursor`) ist standardmäßig aktiviert und zeigt das Ziel an. Die Anzeige erscheint nicht in Bildschirmaufnahmen und verschwindet bei Stopp, Esc oder sicherer Eingabe. Esc stoppt die Aufgabe nur, wenn das Glider-Panel den Tastaturfokus hat. In unterstützten Apps kann Glider im Hintergrund arbeiten. Es sendet Eingaben nur an das bestätigte Ziel, ohne den Mauszeiger zu bewegen. Kann Glider das Ziel nicht bestätigen, stoppt die Aktion. Klicken Sie in den Glider-Einstellungen auf „Skill importieren“ und wählen Sie eine Datei (`.md`/`.markdown`/`.txt`) oder einen Ordner aus. Sie können jeden Skill einzeln aktivieren, deaktivieren oder löschen. Geben Sie im optionalen YAML-Kopf unter `apps` App-Namen oder Bundle-IDs an. Ein leeres Feld gilt für alle Apps. Skills geben nur Tipps. Die Regeln für Sicherheit, Datenschutz und Bestätigung bleiben gültig. Spracheingaben warten eine kurze Pause bis zur endgültigen Transkription ab, bevor sie gesendet werden, und hören nach Abschluss weiter auf den nächsten Sprachbefehl, bis Sie Glider stoppen oder schließen. Wählen Sie ein Ziel und geben Sie „click here 10 times“ oder „keep clicking here“ ein. Während Glider klickt, können Sie eine neue Anweisung oder „pause“, „resume“ oder „stop“ eingeben. Bei einem Start per Sprache hört Glider während der Klicks weiter zu. Klicken Sie auf das Mikrofon, um die Spracheingabe zu beenden. Drittanbieter-Plug-ins mit Links zu GitHub, Gitee, GitLab, Codeberg, Bitbucket oder GitCode zeigen neben ihren Aktionen eine Star-Schaltfläche, die den Repository-Link öffnet. Füge in den Glider-Einstellungen unter „Blockierte Apps“ .app-Pakete hinzu, um zu verhindern, dass Glider diese Apps aufnimmt, startet oder steuert (Abgleich per Bundle-ID ohne Berücksichtigung der Groß-/Kleinschreibung).",
        detail: "Quellcode · Lizenzen · Lokaler Import",
      },
      recommendedTools: {
        title: 'Empfohlene Apps',
        description:
          'Entdecke OpenScreen für Bildschirmaufnahmen und Videoschnitt, DockDoor für Fenstervorschauen und App-Wechsel, Zshell als nativen macOS-Terminal-Arbeitsbereich, CC Switch für KI-Coding-Konfiguration und Proxy-Wechsel sowie Magpie für KI-Kontoaggregation und lokales Routing – jeweils separat installierte Drittanbieter-Apps.',
        detail: 'Desktop-Werkzeuge entdecken · Drittanbieter-Apps · Separate Installation',
      },
      commandPalette: {
        title: 'Befehlspalette',
        description:
          "Durchsuche Inselmodule, Funktionsschalter, Einstellungen und Werkzeuge per Tastatur, um direkt zum Ziel zu springen oder Schalter umzulegen. Die Suche unterstützt alle verfügbaren Sprachen sowie chinesisches Pinyin und Anfangsbuchstaben. Aktiviere unter Sonstige Apple-Kurzbefehle für diesen Mac oder sende Anfragen über ein importiertes Anmeldeprofil für eine KI-CLI und lies Antworten direkt in der Palette. Die Befehlspalette ist standardmäßig eingeschaltet. Der Hauptschalter befindet sich unter Einstellungen → Funktionen → Fenster. Tastenkombination und Apple-Kurzbefehle lassen sich auf der letzten Seite unter Einstellungen → Info → Sonstige konfigurieren. Gespeicherte Auswahl und Tastenkombinationen bleiben erhalten. Sie öffnet standardmäßig mit ⇧⌘S oder einer eigenen globalen Kombination. Die Palette übernimmt die Einstellung für Mattglas oder Liquid Glass der Insel. Oben ist sie schwarz, unten durchscheinend.",
        detail: 'Mehrsprachige und Pinyin-Suche · Apple-Kurzbefehle & KI-CLI · Standard ⇧⌘S',
      },
    },
  },
  ai: {
    eyebrow: "KI-WORKFLOW",
    title: "KI-Aufgaben verfolgen, <span>Nutzung und Kontingente prüfen.</span>",
    lede: "Aufgaben nach App, Modellnutzung nach Datum und verbleibende Kontingente der Konten anzeigen.",
    summaryMono: "AUFGABEN / NUTZUNG / KONTINGENTE",
    summaryLede:
      "KI-Aufgaben, Nutzung und Kontingente an einem Ort.",
    toolsHeading: 'Unterstützte KI-Werkzeuge',
    toolsLede:
      "Erkennt Aufgaben unterstützter CLIs, Desktop-Apps und IDEs.",
    toolsAriaLabel: 'Unterstützte KI-Werkzeuge',
    boundariesHeading: "Datenschutz",
    privacyPoints: [
      "Aufgabenstatus und Nutzung bleiben auf deinem Mac",
      "Prompts und Antworten werden nicht gelesen",
      "Gespräche werden nicht hochgeladen",
    ],
    bridgeHeading: 'Eigene Aufgaben anbinden',
    bridgeLede:
      "Mit zislactl zeigst du Skripte und Build-Aufgaben in der Statusleiste an.",
    zislactlTaskTitle: 'Build und Release',
    copyZislactlAriaLabel: 'zislactl-Befehl kopieren',
  },
  flow: {
    eyebrow: 'RHYTHMUS DER BEDIENUNG',
    title: 'Nach oben, <span>hinsehen, wieder zuklappen.</span>',
    lede: 'Nimmt keinen Fokus und klappt nach dem Blick von selbst zu.',
    ariaLabel: 'Bedienrhythmus am oberen Bildschirmrand',
    summaryMono: 'STATUSLEISTE / 3 SCHRITTE',
    summaryLede: 'Öffnet sich bei Bedarf und zieht sich nach dem Lesen zurück.',
    summaryNote:
      'Ausgelöst durch die Zeigerposition. Ohne Inhalt nimmt sie keinen sichtbaren Platz ein und entzieht der aktiven App nie den Fokus.',
    steps: {
      trigger: {
        phase: 'Auslösen',
        title: 'Zeiger nach oben in die Mitte bewegen',
        desc: "Funktioniert auf Displays mit Notch und externen Bildschirmen.",
      },
      review: {
        phase: 'Ansehen',
        title: 'Den aktuellen Stand auf einen Blick',
        desc: 'Medien, Dateien, KI, Termine und Systemwerkzeuge liegen an derselben Stelle.',
      },
      dismiss: {
        phase: 'Zuklappen',
        title: 'Weiterarbeiten',
        desc: 'Zeiger weg – und sie klappt zu; beim Öffnen wird die App weder aktiviert noch der Fokus entzogen.',
      },
    },
  },
  help: {
    "title": "Mit zisla beginnen",
    "lede": "Wähle eine Aufgabe und prüfe Zugang, Schritte, Rechte und Speicherort. Diese Funktionen entsprechen dem aktuellen Quellcode und umfassen noch nicht veröffentlichte Entwicklungen. Die Versionshinweise Ihrer installierten Version nennen die verfügbaren Funktionen.",
    "labels": {
      "entry": "Zugang",
      "shortcuts": "Tastenkürzel",
      "permissions": "Berechtigungen",
      "output": "Ergebnis und Speicherort"
    },
    "guides": {
      "command-palette": {
        "title": "Befehlspalette",
        "summary": "Durchsuchen Sie Inselmodule, Funktionsschalter, Einstellungen und Werkzeuge per Tastatur.",
        "entry": "Die Befehlspalette ist standardmäßig eingeschaltet. Der Hauptschalter befindet sich unter Einstellungen → Funktionen → Fenster. Tastenkombination und Apple-Kurzbefehle lassen sich auf der letzten Seite unter Einstellungen → Info → Sonstige konfigurieren. Gespeicherte Auswahl und Tastenkombinationen bleiben erhalten.",
        "steps": [
          "Öffnen Sie die Palette und geben Sie einen Namen oder einen Teil davon ein. Wählen Sie ein Ergebnis, um das Ziel zu öffnen oder den Schalter umzulegen. Sie können in jeder unterstützten Sprache suchen oder chinesisches Pinyin eingeben: baochiliangping, bao chi liang ping oder die Anfangsbuchstaben bclp. Klicken Sie auf ×, um die Suche zu leeren und die vollständige Liste anzuzeigen. Die Schaltfläche × bleibt auch bei leerer Suche sichtbar. Nach dem Leeren bleibt der Fokus im Suchfeld.",
          "Die Palette übernimmt die Einstellung für Mattglas oder Liquid Glass der Insel. Oben ist sie schwarz, unten durchscheinend. Um die geöffnete Palette aufzunehmen, drücken Sie den Screenshot-Kurzbefehl von Zisla und ziehen Sie einen Rahmen um die Palette.",
          "Aktivieren Sie unter Einstellungen → Info → Sonstige die Apple-Kurzbefehle, um die vorhandenen Kurzbefehle dieses Macs anzuzeigen. Wählen Sie einen Kurzbefehl zum Ausführen.",
          "Wählen Sie ein importiertes Anmeldeprofil für eine KI-CLI, geben Sie eine Anfrage ein und wählen Sie Ausführen. Die CLI muss verfügbar sein und die Anzeige für KI-Fortschritt und -Nutzung muss aktiviert sein."
        ],
        "shortcuts": "Die Vorgabe ist ⇧⌘S. Eine andere globale Kombination wie ⌘K lässt sich aufzeichnen. Drücken Sie den Kurzbefehl erneut oder drücken Sie Esc, um die Befehlspalette zu schließen. Mit ↑ und ↓ bewegen Sie die Auswahl, mit der Eingabetaste bestätigen Sie.",
        "permissions": "Apple-Kurzbefehle und die konfigurierte KI-CLI verwenden ihre jeweiligen Berechtigungen und Anmeldungen.",
        "output": "macOS führt den gewählten Kurzbefehl aus. Antworten der KI-CLI erscheinen in der Palette."
      },
      "clipboard": {
        "title": "Kopierte Inhalte wiederverwenden",
        "summary": "Suche im Verlauf oder wähle nach dem Kopieren eine Aktion.",
        "entry": "Insel → Zwischenablage; Einstellungen → Schnellaktionen.",
        "steps": [
          "Aktiviere Verlauf oder Schnellaktionen und kopiere einen Beispieltext oder Link.",
          "Öffne die Zwischenablage, filtere oder suche und doppelklicke auf den Inhalt eines Eintrags, um ihn zu kopieren. Beim Nachladen von Verlaufseinträgen liegt die Bildlaufleiste über der Liste und lässt keine leere Spalte frei. Beim Seitenwechsel springt die Liste nach oben. Einzelne gelöschte Einträge werden ausgeblendet; mit „Bewegung reduzieren“ verschwinden sie sofort.",
          "Kopiere ein Beispielbild mit lesbarem Text, warte auf die lokale Erkennung im Hintergrund und suche dann nach einem Wort, um das Originalbild zu finden.",
          "Klicke mit der rechten Maustaste auf das Bild, um Text zu erkennen oder zu kopieren; laufende Erkennung kannst du abbrechen. Die Hintergrund-Erkennung kopiert den Text nicht automatisch.",
          "Füge ihn in der Ziel-App ein. Bei einer neuen Kopie kannst du im Aktionsfenster den nächsten Schritt wählen.",
          "Wähle die Suchmaschine unter Einstellungen → Schnellaktionen → Suchmaschine. Wenn macOS auf die Region Festlandchina eingestellt ist, ist die Yuanbao-Suche der Standard. In anderen Regionen ist es Google. Ein Upgrade übernimmt die gespeicherte Auswahl.",
          "Aktiviere unter Einstellungen → Schnellaktionen „Schnellnotizen- und Zwischenablage-Abgleich“ und wähle die Abgleichspriorität (Schnellnotizen zuerst oder Zwischenablage zuerst). Beim Kopieren eines Stichworts erscheint der erste Treffer (ohne identische Selbsttreffer); durch Bestätigen wird er zum manuellen Einfügen in die Zwischenablage kopiert.",
          "Wählen Sie nach dem Kopieren eines Shell-Befehls “Im Vordergrund ausführen” für Terminal oder iTerm oder “Im Hintergrund ausführen” für eine stille Ausführung. Kopieren allein führt nichts aus. Die Ausführung im Vordergrund kann eine Automationsfreigabe anfordern."
        ],
        "shortcuts": "Command+1…9 und Command+0 folgen der Aktionsreihenfolge. Neue Konfigurationen nutzen zusätzlich Command+N für die erste Aktion; Command+Delete schließt das Fenster. Gespeicherte oder gelöschte Belegungen bleiben erhalten.",
        "permissions": "Verlauf und Erkennung sind lokal. Sondertasten/Maustasten benötigen Eingabeüberwachung, die optionale Kopiergeste Bedienungshilfen. Übersetzung nutzt den gewählten Dienst.",
        "output": "Verlauf in lokalen App-Daten. Text/Bild speichern nutzt Einstellungen → Speicherort → Schnellaktionen; neuer Standard: ~/Downloads/quick."
      },
      "clipboard-paste-queue": {
        "title": "Einfügen in Kopierreihenfolge",
        "summary": "Sammle Text, Bilder und Dateien samt Duplikaten. Füge dann jedes Element in der Kopierreihenfolge ein. Die Funktion ist standardmäßig aus. Nach dem Sammeln und nach jedem Einfügen zeigt die Dynamic Island eine Vorschau des nächsten Elements und die Anzahl der verbleibenden Elemente.",
        "entry": "Aktiviere Einfügen in Kopierreihenfolge unter Einstellungen → Funktionen → Medien und Dateien. Die Tastenkürzel änderst du unter Einstellungen → Info → Sonstige.",
        "steps": [
          "Drücke einmal „Sammeln starten oder stoppen“ oder wähle „Sammeln starten“ über das zisla-Menüleistensymbol.",
          "Kopiere die Elemente in der gewünschten Reihenfolge und drücke dann dasselbe Tastenkürzel erneut oder beende das Sammeln über die Menüleiste. Die Dynamic Island meldet den Beginn und das Ende des Sammelns sowie jedes hinzugefügte Element.",
          "Fokussiere ein Ziel, das Einfügen unterstützt, und wähle pro Element einmal „Nächstes Element einfügen“ in der Menüleiste oder drücke das zugehörige Kürzel. Nutze die Menüleiste oder das Kürzel „Warteschlange leeren“, um verbleibende Elemente zu löschen."
        ],
        "shortcuts": "Die Standardkürzel sind ⌃⇧⌘D für „Sammeln starten oder stoppen“, ⌃⇧⌘P für „Nächstes Element einfügen“ und ⌃⇧⌘R für „Warteschlange leeren“. Jedes Tastenkürzel erfordert Control, Shift, Command und einen freien Buchstaben und lässt sich jederzeit löschen. Ungültige, kollidierende oder nicht verfügbare Kürzel werden automatisch geleert und in der Dynamic Island gemeldet. Command+V bleibt das Systemkürzel zum Einfügen.",
        "permissions": "Zum Einfügen benötigt zisla die macOS-Bedienungshilfen. Command+V fügt in das aktuelle Eingabefeld ein, auch in Passwortfelder und eigene Editoren. Beim Sammeln werden Quell-Apps, die in den Schnellaktionen ausgeschlossen sind, sowie als privat oder vorübergehend markierte Kopien übersprungen.",
        "output": "Schnellaktionen für kopierte Inhalte pausieren beim Sammeln und werden beim nächsten Kopieren danach wieder aktiv. Die Warteschlange bleibt im Arbeitsspeicher. Beim Ausschalten wird sie geleert. Ändern sich Ziel oder Zwischenablage vor dem Senden oder schlägt das Senden fehl, bleibt das Element für einen neuen Versuch erhalten. Eine neuere Kopie hat Vorrang. Zwischen zwei Prüfungen überschriebene Kopien lassen sich nicht wiederherstellen."
      },
      "capture": {
        "title": "Bildschirm aufnehmen und bearbeiten",
        "summary": "Bearbeite ein Bildschirmfoto oder eine Aufnahme und exportiere es.",
        "entry": "Menüleiste → Bildschirmfoto/Aufnahme; Einstellungen → Aufnahme → Studio.",
        "steps": [
          "Wähle einen Bereich oder ein Fenster für ein Bildschirmfoto und bearbeite, kopiere, speichere oder parke es. Pfeile verwenden standardmäßig „Zulaufend“. Die Stilauswahl zeigt „Zulaufend“ links und „Linie“ rechts. Ergebnisse der Texterkennung haben Abstand unter dem Symbol und an beiden Seiten; lange Zeilen werden umgebrochen. Die Höhe des Dialogs ist begrenzt, längere Ergebnisse lassen sich darin vertikal scrollen. Beim Kopieren bleibt der vollständige Text erhalten. Das Ergebnissymbol hat abgerundete Ecken. Die Scrollränder der Texterkennung und der Einstellungen werden allmählich unscharf; am Anfang oder Ende ist die erste beziehungsweise letzte Zeile wieder klar lesbar. Auch Mail- und Notizlisten sowie Notizeditoren in der Dynamic Island verwenden diese weichen Scrollränder. Der weichgezeichnete Text blendet zudem sanft in den Hintergrund aus, ohne sichtbare Trennlinie oder harte Schnittkante. Der Übergang in Notizeditoren ist breiter und umfasst auch den oberen Rand jeder Dynamic-Island-Seite sowie beide Einstellungsbereiche. Fenster mit Texterkennungsergebnissen öffnen sich mittig im nutzbaren Bereich des aktuellen Bildschirms. Das Einrasten von Screenshots berücksichtigt auch das Einstellungsfenster von zisla.",
          "„Zwischengelagerte Screenshots bearbeitbar halten“ ist standardmäßig aktiviert. Wählen Sie auf der Screenshotkarte in der Ablage „Weiter bearbeiten“. „Änderungen anwenden“ aktualisiert denselben Eintrag und lässt den Editor geöffnet. Wenn die Option aktiv ist, bleiben das Originalbild und die Anmerkungen auf diesem Mac. Beim Löschen des Screenshots werden beide entfernt. Kopieren und Exportieren verwenden das fertige PNG. Nach dem Ausschalten werden neue Bilder nur als PNG abgelegt. Vorhandene Originale bleiben erhalten. Wählen Sie mit „Pipette“ eine Farbe aus und kopieren Sie so ihren HEX-Code. Nach dem Kopieren eines Bildes oder einer Farbe zeigt die Dynamic Island „In die Zwischenablage kopiert“ an.",
          "Wähle Bildschirm, Fenster oder Bereich für die Aufnahme und aktiviere nur benötigte Audio-/Kameraquellen. Aktiviere „Zisla Dynamic Island aufnehmen“ in den Aufnahmeeinstellungen oder der Aufnahmeleiste, um die Island bei Bildschirm- und Bereichsaufnahmen einzubeziehen.",
          "Öffne den Teleprompter in der Aufnahmeleiste und gib den Text ein oder füge ihn ein. Ziehe am oberen Griff zum Verschieben und an den Rändern zum Skalieren. Bewege den Zeiger darüber, um Tempo, Schriftgröße, Zeilenabstand und Deckkraft von Text und Hintergrund einzustellen, den Text zu zentrieren oder horizontal zu spiegeln. Der Teleprompter bleibt standardmäßig ausgeblendet. Aktiviere vor dem Start „Teleprompter aufnehmen“, um ihn für diese Bildschirm- oder Bereichsaufnahme einzublenden.",
          "Stoppe die Aufnahme, bearbeite und prüfe sie im Studio, dann exportiere das gewünschte Format.",
          "Starten Sie nach dem Anheften eines Bildes eine weitere Bildschirmaufnahme und bewegen Sie den Zeiger über das angeheftete Bild, damit sich die Auswahl an dessen Fenster ausrichtet.",
          "Wählen Sie im Screenshot- oder Bildeditor „Rechteck“ oder „Textmarker“. Drücken Sie Control+C, um „Intelligente Bereichsauswahl“ ein- oder auszuschalten. Zeigen Sie auf lokal erkannte Texte, Links oder rechteckige Bereiche, um sie in der Vorschau zu sehen. Klicken Sie auf einen Vorschlag. Ziehen Sie über mehrere Textzeilen, folgt die Markierung den Zeilenumbrüchen. Ohne Textauswahl können Sie frei ein Rechteck aufziehen. In den Optionen für „Rechteck“ steht „Eckenradius“ in derselben Zeile wie Farbe und Strichstärke. Die Ecken sind standardmäßig rechtwinklig. Die Form bleibt beim PNG-Export und beim bearbeitbaren Ablegen erhalten. Nach der intelligenten Textauswahl können Sie den Bereich mit den beiden Griffen am Anfang und Ende anpassen; die Griffe rasten an Textgrenzen ein. Rechtecke und Ellipsen haben standardmäßig einen roten Rand und eine transparente Füllung. Wähle Rand oder Füllung und dann eine Vorgabe, die Palette oder die Pipette. Du kannst den Eckenradius auch direkt durch Ziehen des Griffs am ausgewählten Rechteck anpassen. Ellipsen lassen sich mit dem Drehgriff drehen. Beim Auswählen eines Pfeils zeigt der Regler die aktuelle Linienstärke an und übernimmt Änderungen sofort.",
          "Öffnen Sie in der Screenshot-Symbolleiste „Weichzeichnen“ und wählen Sie „Intelligentes Schwärzen“. Der Scan startet sofort. Findet der Scan keine Treffer, bleibt „Intelligentes Schwärzen“ ausgewählt und der Screenshot unverändert. Filtern Sie die Ergebnisse rechts unter „Kategorien“. Sie können jeden Bereich einzeln verschieben oder löschen. Wählen Sie E-Mail-Adresse, Telefonnummer, IP-Adresse, Webadresse, Kartennummer oder Zugriffsschlüssel. Wählen Sie Weichzeichnen oder Mosaik und stellen Sie die Stärke ein. Die schnelle Texterkennung läuft auf diesem Mac und nur auf Ihren Start hin. Die Erkennung kann Inhalte übersehen. Prüfen Sie jedes markierte Feld vor dem Teilen. Kopieren und Export verwenden das bearbeitete Bild. Wenn abgelegte Screenshots bearbeitbar bleiben, bleiben Originalbild und Anmerkungen auf diesem Mac. Mosaik ersetzt den abgedeckten Bereich durch deckende synthetische Blöcke, ohne Originalpixel abzutasten."
        ],
        "shortcuts": "Control+1 Bildschirmfoto; Control+2 langes Bildschirmfoto. Control+Shift+1/2/3 nehmen Bildschirm/Fenster/Bereich auf; Control+Shift+6 öffnet das Studio. In Einstellungen änderbar. Bewege bei der Auswahl eines Bildschirmbereichs den Zeiger über eine Farbe und drücke C, um ihren HEX-Wert zu kopieren; die Farbanzeige zeigt das Tastenkürzel. Nach dem Kopieren ersetzt „Kopiert“ den Hinweis kurz; danach erscheint er wieder. In der Studio-Zeitleiste löscht Delete/Forward Delete/Command+Delete ausgewählte Clips; Command+A wählt alle aus, Command+C kopiert, Command+X schneidet aus, Command+V fügt ein, Command+Z macht rückgängig und Command+Shift+Z stellt wieder her. Command+S speichert das Projekt. Bei einem fokussierten Textfeld wirken die Bearbeitungskurzbefehle auf den Text. Command-Klick schaltet die Auswahl eines Clips um.",
        "permissions": "Bildschirmaufnahme erforderlich. Mikrofon und Kamera benötigen ihre eigenen Rechte; dies gilt auch für die Kameravorschau.",
        "output": "Neue Standards: ~/Downloads/picture für Bilder, ~/Downloads/video für Aufnahmen/Projekte. Ordner separat einstellbar. Manche Exporte brauchen FFmpeg. Der MP4-Export wird auch dann abgeschlossen, wenn der Ton vor dem Video endet; die gesamte bearbeitete Dauer und stille Abschnitte bleiben erhalten."
      },
      "shelf": {
        "title": "Dateien über die Ablage weiterreichen",
        "summary": "Halte Dateien bereit, ohne die Originale zu kopieren.",
        "entry": "Insel → Ablage; an den oberen Auslöser ziehen.",
        "steps": [
          "Ziehe eine Beispieldatei nach oben oder schüttle beim Ziehen, wenn die Geste aktiv ist.",
          "Öffne die Ablage und wähle Kategorie oder benötigte Einträge.",
          "Ziehe zur Ziel-App, zeige in Finder oder teile; geparkte Bildschirmfotos kannst du als PNG speichern.",
          "Wähle Dateien oder Ordner und die ZIP-Komprimierung im Kontextmenü; das Archiv erscheint wieder in der Ablage.",
          "Wähle Bilder in der Ablage und Größenänderung oder Formatkonvertierung; führe die Bildwerkzeuge aus, damit erfolgreiche Ergebnisse in die Ablage zurückkehren.",
          "Wähle Bilder, Video oder Audio und importiere sie in die Medienbibliothek des Aufnahmestudios; das aktuelle Projekt und die Zeitleiste bleiben erhalten.",
          "Die LAN-Übertragung ist standardmäßig aktiv. Du kannst sie unter Einstellungen → Info → Sonstige → Ablage abschalten. Klicke in der Übergabeablage mit der rechten Maustaste auf eine Datei, einen Ordner oder ein abgelegtes Bildschirmfoto. Öffne bei einer Mehrfachauswahl das Aktionsmenü. Wähle LAN-Übertragung und gib für die Linkgültigkeit 1 bis 60 Minuten ein (Standard: 10). Klicke auf Teilen starten. Das Freigabefenster öffnet sich zentriert auf dem Bildschirm unter dem Mauszeiger und bleibt auch bei Größenänderungen des Inhalts zentriert.",
          "Klicke auf Link kopieren, um die URL zu teilen. Scanne auf einem iPhone, Android-Gerät oder Windows-PC im selben vertrauenswürdigen lokalen Netzwerk den QR-Code. Du kannst den kopierten Link auch im Browser öffnen. Klicke auf Herunterladen. Ordner oder mehrere Elemente werden als ZIP geladen.",
          "Du kannst den Link bis zum Ablauf mehrfach verwenden. Wird eines der Geräte vom lokalen Netzwerk getrennt, ist der Link nicht erreichbar. Verbinden sich beide Geräte vor Ablauf wieder mit demselben Netzwerk und behält der Mac seine Adresse, kann der Link wieder funktionieren. Klicke auf die Schließen-Taste in der Titelleiste, drücke Esc oder deaktiviere die LAN-Übertragung, um den Link zu widerrufen. Dateien werden per unverschlüsseltem HTTP übertragen.",
          "Wähle in der Symbolleiste „Ablage leeren“ und bestätige, um alle Einträge zu entfernen. Die Originaldateien bleiben im Finder erhalten.",
          "Die Ablagevorgaben sind standardmäßig aktiviert. Konfiguriere sie unter Einstellungen → Info → Sonstige → Ablage. Benenne eine Vorgabe und wähle Kopieren, Verschieben, Papierkorb, ZIP, Bildkonvertierung, Bildskalierung, Audiokonvertierung oder LAN-Übertragung. Wähle für Dateiausgaben einen Zielordner. Ziehe Dateien auf die Vorgabe in der Ablage oder im Schüttelfenster, oder wähle Dateien in der Ablage aus und klicke auf die Vorgabe. Verschieben und Papierkorb akzeptieren nur Originaldateien. Der Papierkorb erfordert eine Bestätigung. Nach erfolgreichem Verschieben oder Ablegen im Papierkorb werden die Ablagereferenzen entfernt. Bilder werden proportional auf die gewählte längste Seite verkleinert, kleinere Bilder behalten ihre Größe, und das Ergebnis wird als PNG gespeichert. Audio wird in das gewählte Format konvertiert, standardmäßig M4A. Die LAN-Übertragung öffnet ihr Freigabefenster. Klicke dort auf Teilen starten, um den Link zu erstellen. Vorhandene Zieldateien bleiben erhalten, neue Dateinamen werden nummeriert. Bildkonvertierung und Skalierung benötigen libvips aus den Abhängigkeitskomponenten. Audiokonvertierung benötigt FFmpeg und ffprobe."
        ],
        "shortcuts": "Mit dem Zeiger ziehen. Die Schüttelgeste ist separat einstellbar; kein festes Tastenkürzel nötig.",
        "permissions": "Dateiauswahl und sichere Lesezeichen erlauben Zugriff auf ausgewählte Dateien. Bildschirmfotos benötigen Bildschirmaufnahme.",
        "output": "Ablagereferenzen und zwischengelagerte Screenshots werden lokal gespeichert. Vorgaben speichern ihre Ergebnisse im gewählten Zielordner. Verschieben ändert den Ort der Originaldatei, Papierkorb legt die Originale in den Papierkorb. ZIP-Archive aus dem Kontextmenü und erfolgreiche Ergebnisse der Bildwerkzeuge kehren in die Ablage zurück. Importierte Medien kommen in die Bibliothek des Aufnahmeprojekts."
      },
      "weather": {
        "title": "Das vollständigste verfügbare Wetter anzeigen",
        "summary": "Wetter am aktuellen oder gespeicherten Standort prüfen und fehlende Daten aus weiteren Quellen ergänzen.",
        "entry": "Island → Termine; Einstellungen → Wetter.",
        "steps": [
          "Aktivieren Sie Wetter unter Einstellungen → Funktionen; weitere Orte suchen und speichern Sie in den Wettereinstellungen.",
          "Öffnen Sie Termine oder aktualisieren Sie das Wetter. Fehlende Daten werden aus weiteren Quellen anhand des vollständigsten Ergebnisses ergänzt.",
          "Sind zusätzliche Quellen nicht erreichbar, bleiben verfügbare Daten erhalten und fehlende Messwerte werden ausgeblendet.",
          "Prüfen Sie die beitragenden Quellen über die Links unter der Wetterliste; amtliche Warnungen werden separat abgerufen."
        ],
        "shortcuts": "Verwenden Sie die Aktualisierung in Termine; es gibt keinen festen globalen Kurzbefehl.",
        "permissions": "Der aktuelle Standort benötigt Standortzugriff; manuell hinzugefügte Orte nicht. Wetter und amtliche Warnungen nutzen das Netzwerk.",
        "output": "Wetterdaten bleiben im Arbeitsspeicher, gespeicherte Orte lokal. Verfügbare Teilinformationen werden auch ohne Ergänzung angezeigt; Vorhersagen älter als eine Stunde werden ausgeblendet."
      },
      "meeting": {
        "title": "An einem Meeting teilnehmen und Notizen behalten",
        "summary": "Verknüpfe einen Kalendertermin mit einer Kontextnotiz.",
        "entry": "Insel → Kalender; Kalender und Kontextnotizen in Einstellungen aktivieren.",
        "steps": [
          "Erstelle oder öffne einen Termin mit unterstütztem Meeting-Link und gültiger Start-/Endzeit.",
          "Wähle Teilnehmen; der Countdown erscheint 10 Minuten vor Beginn.",
          "Erstelle, speichere oder verknüpfe eine Notiz über die Terminaktion und öffne sie später über Termin oder Ablage."
        ],
        "shortcuts": "Teilnahme und Notizen sind Schaltflächen. Für andere Orte halte die konfigurierte Taste und schüttle; Standard ist Command.",
        "permissions": "Kalenderzugriff nötig. Fensternotizen können Bedienungshilfen benötigen; angehängte Bildschirmfotos benötigen Bildschirmaufnahme.",
        "output": "Meeting-Kontextnotizen sind lokale Ablagedaten. Schnellnotizen sind separat und verwenden Apple Notizen."
      },
      "ai": {
        "title": "KI verbinden und Kontingente prüfen",
        "summary": "Verfolge Aufgaben, aufgezeichnete Nutzung und Kontokontingente.",
        "entry": "Einstellungen → KI; Insel → KI-Monitor.",
        "steps": [
          "Einstellungen → AI → Aktivitäts- und Nutzungsüberwachung zeigt nur erkannte Agents und liest deren vorhandene lokale Pfade. Jeder Provider-Schalter steuert die Erfassung seiner Aktivität und Token-Nutzung; Kontingente werden separat eingestellt. Das Deaktivieren der KI-Überwachung beendet ihre Hintergrundarbeit.",
          "Kontingentschalter lassen sich auch ohne Zugangsdaten bedienen. Der Anbieterstatus zeigt an, ob eine Anmeldung oder eine Abrechnung über das verbundene Konto erforderlich ist. Installiere die App oder CLI, bevor du die Überwachung aktivierst. Speichere Website-Cookies vor dem Aktivieren des jeweiligen Kontingentschalters. Überwachung und Anzeige für Antigravity Gemini und Claude/GPT bleiben getrennt. Für Gemini App kannst du das Cookie eines beliebigen zu überwachenden Google-Kontos von gemini.google.com/usage speichern; Gemini CLI ist unabhängig. Delta und Zed nutzen dasselbe Budget für gehostete Modelle. Speichere unter „Zed / Delta“ das Cookie von dashboard.zed.dev für dein Delta-Konto. Das neue Cookie ersetzt das gespeicherte Cookie und legt das überwachte Konto für Zed und Delta fest. Auch bei ausgeschalteter Kontingentüberwachung zeigen die Einstellungen den erkannten Anmeldestatus. GPT und Codex nutzen den Proxy unter Einstellungen → Netzwerk, wenn er aktiviert ist. Cursor erscheint als Grok Build und behält seine bisherigen Einstellungen. Installiere und aktualisiere Antigravity CLI (agy) unabhängig von Gemini CLI. Das Kontingent für agy findest du unter Antigravity. Copilot CLI und Qoder können lokal angemeldete Konten nutzen. Klicke auf das Schlüsselsymbol, um den Zugriff für das gewählte Konto oder die gewählte Region zu erlauben. Wenn beide laufen, hat Antigravity.app Vorrang vor Gemini.app; nur bei Nichtverfügbarkeit wird auf Gemini.app oder die agy-CLI zurückgefallen. Angemeldete Drittanbieter-Monatskontingente für Google AI Ultra erscheinen getrennt als OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini und fx · Gemini (Schlüsselsymbol zur Freigabe des fx-Schlüsselbunds); Amp · Gemini besitzt keinen geprüften lokalen Endpunkt. Aktive Antigravity-Sitzungen (conversation_summaries.db, inklusive Hochstufung laufender Sub-Agenten) und OpenCode-v2-Sitzungen (session_v2) werden direkt aus lokalen schreibgeschützten SQLite-Datenbanken überwacht.",
          "Prüfe Abfrage-/Rücksetzzeit und Warnungen; öffne den Verlauf oder exportiere .xlsx. In derselben Qoder-Zeile lassen sich „International“ und „China“ getrennt auswählen. Titel, Eingabefeld und Aktionen jeder Website-Anmeldung bleiben in einer Zeile. Beim Scrollen werden aufgeklappte Einträge am oberen Rand etwas kleiner und am unteren Rand etwas größer. „Bewegung reduzieren“ deaktiviert diesen Effekt.",
          "Die KI-Überwachung zeigt laufende Bots von Rakazo Desktop. Zisla importiert den gespeicherten Token-Verlauf der nativen Installation unter Pi, auch wenn die Desktop-App geschlossen ist. Grok Build importiert abgeschlossene Runden aus ~/.grok/sessions. Datum und Modell bleiben erhalten; erneute Scans zählen die Nutzung nicht doppelt.",
          "Über zislactl gesendete Statuskarten erscheinen direkt unter „Start“ auf der Insel, optional mit einer Schnellaktion. Verwende card-update zum Aktualisieren derselben ID, card-list zum Auflisten aktiver Karten und card-remove zum Entfernen einer Karte. Karten bleiben bis zum Ablauf oder Entfernen sichtbar.",
          "Aktivieren Sie unter Einstellungen → AI → CLI und Skills bei Bedarf automatische Updates für installierte CLIs mit unterstützter Versionsprüfung. Wählen Sie unter Skills die Ziele und “Symlink” oder “Datei kopieren”; mit “Skills jetzt synchronisieren” aktualisieren Sie Kopien. Automatische CLI-Updates und Synchronisationsziele sind bei neuen Konfigurationen ausgeschaltet. Die Schalter für Synchronisationsziele und gefundene Skills befinden sich am Ende jeder Zeile.",
          "Die Skills-Synchronisierung unterstützt das standardmäßige Benutzerverzeichnis jedes verwalteten Agents. Alle Ziele bleiben standardmäßig ausgeschaltet. GLM Coding teilt sich Claude Code (~/.claude/skills). Grok nutzt ~/.grok/skills; OpenCode nutzt ~/.config/opencode/skills; Pi nutzt ~/.pi/agent/skills.",
          "„Warnung bei niedrigem Kontingent“ erscheint vorübergehend und schließt sich automatisch. Aktiviere „Dauerhafte Kontingentinformationen“ unter Einstellungen → AI, damit das Kontingent sichtbar bleibt. Diese Option ist für Inseln an einer benutzerdefinierten Position sowie im Aussparungsmodus oder an der Kameraposition verfügbar, wenn „Schwebende Inseln im eingeklappten Zustand“ aktiviert ist. Die dauerhafte Anzeige bleibt nach dem Ende von KI-Aufgaben aktiviert.",
          "Die optionale Funktion „KI-Freigabe und Schnellantwort in der Island“ (Einstellungen → KI) ist standardmäßig deaktiviert. Nach dem Aktivieren zeigen wartende (`blocked`) KI-Aufgabenzeilen Erlauben-, Ablehnen- und Schnellantwort-Steuerelemente, die strukturierte Antworten lokal für `zislactl`-Hooks einreihen, ohne Prompts oder Antworttexte zu lesen. Nutzen Sie response-poll mit --consume zum Auslesen, response-wait --id <id> --timeout <1-3600> im Hook und response-clear zum Löschen alter Einträge."
        ],
        "shortcuts": "KI-Monitor oder Einstellungen verwenden; kein festes globales Kürzel nötig. zislactl nutzt dokumentierte Argumente.",
        "permissions": "Lokale Erkennung liest strukturierte Zustände. Kontingente werden beim Anbieter abgefragt; optionale KI-Bearbeitung nutzt das gewählte Modell oder CLI.",
        "output": "Aufgaben/Nutzung: ~/Library/Application Support/zisla/ai-state.sqlite. Kontingente sind Anbieterwerte statt token-Schätzungen; fehlende Daten bleiben nicht verfügbar."
      },
      "orbit": {
        "title": "Orbit · Desktop-Assistenten (vorläufiger Name)",
        "summary": "Bots mit Langzeit-Chats, dauerhaftem Gedächtnis, Bild-/GIF-Avataren, Sprache, Anhängen, Zeitplänen und automatischer Desktopsteuerung konfigurieren.",
        "entry": "Orbit unter Einstellungen → Plug-ins aktivieren (standardmäßig aus), dann in der Dynamic Island öffnen oder über die Befehlspalette wechseln.",
        "steps": [
          "Öffne den Bot-Editor. Das gebündelte official.json liefert offizielle Offline-Vorlagen mit Vorschau von Quelle, Avatar und Anweisungen vor dem Speichern.",
          "Ergänze relative Pfade oder direkte HTTPS-.md-Links in ~/Library/Application Support/zisla/Orbit/bots/third-party.json und klicke im Editor auf Aktualisieren. Entfernte .md-Dateien werden erst bei Auswahl ohne Weiterleitungen geladen.",
          "Passe Name, Anweisungen, „Langzeitgedächtnis“ und einen integrierten oder eigenen Bild-/GIF-Avatar an. Avatare animieren bei Aktivität, schlafen im Archiv und beachten Bewegung reduzieren; das Gedächtnis wird mit jeder Nachricht gesendet und lässt sich per `update_memory` aktualisieren.",
          "Unter „Geplante Aufgabe“ Text und Uhrzeit eingeben, optional „Täglich“ aktivieren und Zisla laufen lassen. Archivieren pausiert den Zeitplan.",
          "Über + „Anhang hinzufügen“ (Bilder, PDF, UTF-8-Text), „App-Schnappschuss“ (Bild des vorderen Fensters und Bedienungshilfen-Text), „Schnappschuss auswählen“ (Einrast-Auswahl im Glider-Stil), „Sprachchat“ (sendet nach einer Pause) oder „Besprechungsnotizen“ (Transkript bleibt als Entwurf) starten.",
          "Wähle das Modell unter dem Eingabefeld. Mit dem + links fügst du Anhänge, App-Schnappschuss und Schnappschuss auswählen (Einrast-Auswahl im Glider-Stil) hinzu, mit dem Mikrofon neben der Sendetaste diktierst du Text (⌘D). Standard-Kurzbefehle für App-Schnappschuss: dreimaliges Drücken von U für Luma und dreimaliges Drücken von R für Orbit. Nimm sie in den Luma- oder Orbit-Einstellungen neu auf (eine einzelne einfache Taste löst per Dreifachtipp aus, eine einzelne Modifikatortaste per Doppeltipp und eine Tastenkombination beim Drücken; Einzeltasten-Kurzbefehle benötigen Eingabeüberwachung, und gedrückte Tasten werden weiterhin in die App im Vordergrund eingegeben). Aufnahmen benötigen Bildschirmaufnahme, und Bedienungshilfen-Text (AX) benötigt Bedienungshilfen. Das Feld wächst von 1 auf 5 Zeilen. Danach kannst du darin scrollen.",
          "Für Desktop-Aktionen ruft der Bot automatisch `operate_mac` gemäß seinem Berechtigungsmodus auf: Glider, wenn aktiviert und konfiguriert, oder integriertes Computer Use mit dem Bot-Modell, wenn Glider deaktiviert ist.",
          "Modelle und Chat-Steuerung: Luma und Orbit nutzen ausschließlich eigenes Swift HTTP für lokale Modelle und 4 Remote-Protokolle (OpenAI-kompatibel, OpenAI Responses, Anthropic-kompatibel, Gemini-kompatibel). Der Magpie-ähnliche Editor bietet Protokollerkennung, Testmodell, Einzelmodell-Test, Mehrfachmodellliste, eigenes/abgerufenes Symbol, API-Schlüssel ein-/ausblenden und erkannte Kontextfenster; pro Chat lassen sich Denktiefe (oder aus), Kontextgröße und 3 Berechtigungsstufen wählen. Unter „Lokales Gateway“ CC Switch (15721) oder magpie (3425) wählen, Liste aktualisieren oder Modellnamen eintragen (ohne Kopieren von Zugangsdaten)."
        ],
        "shortcuts": "⌘D schaltet Spracheingabe um; ⌘N Neuer Bot; ⌘Return sendet; Esc stoppt die Ausgabe.",
        "permissions": "Sprache benötigt Mikrofon und Spracherkennung. App-Schnappschuss, Schnappschuss auswählen, Glider und integriertes Computer Use (`operate_mac`) benötigen Bildschirmaufnahme und Bedienungshilfen; Kurzbefehle für App-Schnappschuss mit einer einzelnen Taste benötigen zudem Eingabeüberwachung. Nachrichten, Gedächtnis und Anhänge gehen an das gewählte Modell.",
        "output": "Bots, Langzeit-Chats, Avatare und Gedächtnis liegen lokal in SQLite unter ~/Library/Application Support/zisla/Orbit/bots.sqlite, getrennt von Luma/sessions.sqlite. Eigene Vorlagen liegen unter ~/Library/Application Support/zisla/Orbit/bots/third-party.json. Orbit besitzt kein Archiv; unter Einstellungen → Orbit wird das App-Schnappschuss-Kürzel festgelegt, und das Löschen einer Gruppe verschiebt deren Bots zurück nach „Nicht gruppiert“."
      },
      "media-tools": {
        "title": "Bilder, Audio und PDF verarbeiten",
        "summary": "Nutze die unabhängigen lokalen Werkzeuge mit Beispieldateien.",
        "entry": "Einstellungen → Bildwerkzeuge / Audiowerkzeuge / PDF-Werkzeuge.",
        "steps": [
          "Füge ein Bild hinzu, wähle Aktion und Optionen, führe sie aus und exportiere Ergebnis oder ZIP.",
          "Wähle Bilder in der Ablage und Größenänderung oder Formatkonvertierung; führe die Bildwerkzeuge aus, damit erfolgreiche Ergebnisse in die Ablage zurückkehren.",
          "Installiere FFmpeg und ffprobe über Abhängigkeiten, lade Audio, wähle Schneiden oder Mischen und eine Ausgabedatei oder einen Ordner. Beim Scrollen durch die Audioliste werden Beschriftungen und Symbole oben kleiner und unten größer.",
          "Füge PDF in der gewünschten Reihenfolge hinzu, führe die Aktion aus und speichere. Office-Konvertierung benötigt LibreOffice oder OpenOffice."
        ],
        "shortcuts": "Werkzeugschaltflächen; kein festes globales Kürzel.",
        "permissions": "Dateiauswahl erlaubt Zugriff auf gewählte Dateien und Ordner. Verarbeitung lokal; Abhängigkeiten werden heruntergeladen.",
        "output": "Neue Standards: Bilder ~/Downloads/picture, PDF ~/Downloads/pdf, separat einstellbar. Audio nutzt den Exportdialog."
      },
      "daily-briefing": {
        "title": "Einen Tagesbericht erstellen",
        "summary": "Prüfe gewählte Statistiken vor dem PNG-Export.",
        "entry": "Einstellungen → Tagesbericht.",
        "steps": [
          "Wähle Vorlage und Statistiken.",
          "Prüfe verfügbare Daten in der Vorschau und wähle den Ausgabeordner.",
          "Exportiere heute oder aktiviere tägliche Ausgabe mit Uhrzeit."
        ],
        "shortcuts": "Vorschau- und Exportknöpfe; kein festes Kürzel.",
        "permissions": "Aktiviere die zugehörigen Statistikfunktionen. Bildschirmzeit kann Festplattenvollzugriff benötigen; Kontingente werden beim Anbieter abgefragt.",
        "output": "PNG im Tagesberichtordner; neuer Standard ~/Downloads/daily. Fehlende Daten sind keine gemessene Null."
      },
      "desktop": {
        "title": "Fenster ansehen und Kontextnotizen schreiben",
        "summary": "Wechsle zum Fenster und hinterlasse eine Ortsnotiz.",
        "entry": "Einstellungen → Fenstervorschau / Kontextnotizen; Dock, Command+Tab und Ablage.",
        "steps": [
          "Aktiviere und erlaube Vorschauen, zeige auf eine Dock-App oder nutze Command+Tab und klicke eine Karte.",
          "Halte auf einer Beispielseite, einem Fenster oder Desktop die konfigurierte Taste und schüttle; schreibe und speichere die Notiz.",
          "Kehre zurück oder öffne die Notiz über die Ablage; ergänze bei Bedarf Erinnerungen oder Fensterbilder."
        ],
        "shortcuts": "Command+Tab wechselt Apps. Kontextnotizen nutzen standardmäßig gehaltenes Command, in Einstellungen änderbar.",
        "permissions": "Vorschauen brauchen Bedienungshilfen und Bildschirmaufnahme. Fenstererkennung nutzt Bedienungshilfen; Bildanhänge Bildschirmaufnahme.",
        "output": "Notizen und Bilder in lokalen Ablagedaten unter ~/Library/Application Support/zisla."
      },
      "timed-idle-sleep": {
        "title": "Mac und Display wach (Timer)",
        "summary": "Halte das Display für die gewählte Zeit eingeschaltet und verhindere den Ruhezustand bei Inaktivität oder geschlossenem Deckel.",
        "entry": "Einstellungen → Funktionen → Werkzeuge und Überwachung",
        "steps": [
          "Aktiviere „Toolbox“, um „Mac und Display wach (Timer)“ zu verwenden; es gibt keinen separaten Schalter.",
          "Öffne die Toolbox und klicke auf „Mac und Display wach (Timer)“. Wähle die Dauer und klicke auf „Start“. Voreingestellt sind 30 Minuten.",
          "Die verbleibende Zeit steht in der Toolbox. Der Timer hält das Display eingeschaltet und verhindert den Ruhezustand bei Inaktivität oder geschlossenem Deckel, wenn du „Display aktiv halten“ ausschaltest. Klicke auf ×, um ihn vorzeitig zu beenden, oder warte, bis er abläuft."
        ],
        "shortcuts": "Drücke in einem Feld für die Dauer die Eingabetaste, um zu starten.",
        "permissions": "Bestätige die Administratoranfrage, wenn sie erscheint. Das eingebaute Display kann sich bei geschlossenem Deckel ausschalten.",
        "output": "Nach Ablauf, beim Abbrechen, beim Deaktivieren der Funktion oder beim Beenden von zisla macht der Timer seine Änderungen am Ruhezustand rückgängig, sofern „Display aktiv halten“ ausgeschaltet ist. Andere aktive Energieanforderungen bleiben bestehen, solange die App läuft. „Display aktiv halten“ kann die Einstellung für den Systemruhezustand nach dem Beenden deaktiviert lassen."
      },
      "desktop-pins": {
        "title": "Desktop-Anheftungen",
        "summary": "Elemente aus der Ablage, dem Verlauf der Zwischenablage, den Schnellnotizen und dem Kalender bleiben auf dem Desktop sichtbar.",
        "entry": "Einstellungen → Funktionen → Fenster → Desktop-Anheftungen",
        "steps": [
          "Klicke mit der rechten Maustaste auf ein Element in „Ablage“, „Verlauf der Zwischenablage“, „Schnellnotizen“ oder „Kalenderereignisse“ und wähle „An den Desktop anheften“.",
          "Ziehe die Karte an der Kopfzeile. Ziehe am Griff unten rechts oder am Kartenrand, um die Größe der Karte zu ändern. Bilder behalten ihr ursprüngliches Seitenverhältnis. Ziehe die Vorschau einer angehefteten Datei in den Finder oder in eine andere App. Markiere Text in der Karte und drücke Command+C, um ihn zu kopieren. Klicke auf eine Karte, um sie hervorzuheben. Klicke auf eine freie Stelle auf dem Schreibtisch, um alle Karten hervorzuheben. Wenn du zu einem App-Fenster zurückkehrst, zeigen die Karten bei aktivierter Transparenz ab macOS 26 Liquid Glass und unter älteren Versionen einen Milchglaseffekt. Verkürzte Vorschauen zeigen den Anfang und das Ende des Textes. Klicke auf die Karte und scrolle darin, um den langen Text vollständig zu lesen. Wähle „Bearbeiten“, um den vollständigen Inhalt zu bearbeiten.",
          "Wähle „Immer im Vordergrund“, um die Karte vor den App-Fenstern zu halten. Wähle „Nicht mehr oben halten“, um sie auf den Desktop zurückzubringen. Wähle „Schließen“, um eine Karte zu entfernen. Schalte „Desktop-Anheftungen“ aus, um alle Karten auszublenden. Schalte die Funktion wieder ein, um die Karten wiederherzustellen."
        ],
        "shortcuts": "Drücke beim Bearbeiten von Kartentext Befehlstaste+S oder Befehlstaste+Return zum Speichern oder Esc zum Abbrechen. Kopiere mit Command+C und füge mit Command+V ein. Mache Änderungen mit Command+Z rückgängig und stelle sie mit Command+Shift+Z wieder her. Schließe die Karte mit Command+W.",
        "permissions": "Verwendet die vorhandenen Berechtigungen für Notizen, Kalender und Erinnerungen.",
        "output": "Beim Speichern einer bearbeiteten Zwischenablagekarte wird die Karte aktualisiert und ein neuer Verlaufseintrag hinzugefügt. Änderungen an Ablagetexten, Schnellnotizen und Kalendereinträgen werden im Original gespeichert. Bilder, Videos und andere Dateien sind schreibgeschützt."
      },
      "playback": {
        "title": "Wiedergabe wählen und App-Lautstärke mischen",
        "summary": "Wähle Ausgabe und passe spielende Apps an.",
        "entry": "Medienbereich → Ausgabegerät; Einstellungen → Medienquelle; Insel → App-Mixer.",
        "steps": [
          "Spiele Beispielaudio und wähle ein verfügbares Ausgabegerät.",
          "Wähle automatische Quelle oder bevorzugten Player, stelle das Sprungintervall ein (5, 10, 15, 30, 60 s oder Aus; Standard 15 s) und prüfe die Wiedergabe- und Sprungtasten.",
          "Öffne unter macOS 14.4+ den Mixer, erlaube Systemaudioaufnahme und regle oder mute eine App."
        ],
        "shortcuts": "Wiedergabeknöpfe und Regler; kein festes Kürzel.",
        "permissions": "Mixer benötigt macOS 14.4+ und Systemaudioaufnahme. Geräte hängen von Verbindungen ab; Bluetooth kann eine Berechtigung benötigen.",
        "output": "Ausgabegerät ist die Systemwahl. App-Lautstärken werden lokal gespeichert; keine Dateiausgabe."
      },
      "system-av": {
        "title": "Systemsteuerung für Ton und Bild",
        "summary": "Regle im Mixer der Insel Ausgabelautstärke und Bildschirmhelligkeit nebeneinander oder schalte das Standardmikrofon stumm. Hinweise zur Kamera- und Mikrofonnutzung erscheinen in der eingeklappten Insel. Wenn eine andere App das Mikrofon verwendet, während es stummgeschaltet ist, zeigt die Insel kurz den Stummschaltungsstatus an. Jede App zeigt Symbol, Name, Lautstärkeregler und Stummschalttaste in einer Zeile. Externe Displays zeigen links die Lautstärke und rechts die Helligkeit in derselben Zeile.",
        "entry": "Einstellungen → Systemeinstellungen für Ton und Bild",
        "steps": [
          "Alle Schalter sind standardmäßig eingeschaltet. Unter „Einstellungen → Funktionen → App-Lautstärkemixer“ lässt sich die gesamte Funktion ein- und ausschalten. Auf dieser Seite stellst du jede Funktion einzeln ein, auch die App-Lautstärke.",
          "Aktiviere DDC/CI im Menü des externen Monitors. Der Mixer zeigt nur die Regler für Helligkeit und Lautsprecherlautstärke an, die Monitor und Verbindung melden.",
          "Wähle unter „Anzeigestil“ zwischen „Eingeklappt“ und „Kompakt ausgeklappt“ für die Lautstärke- und Helligkeitsanzeige. Tastaturbeleuchtung und Feststelltaste haben eigene Schalter. macOS verarbeitet die Tasten, wenn die Anzeige in der Insel nicht verfügbar ist. Änderungen der Tastaturbeleuchtung zeigen deren Helligkeit in der Insel. Die Tastatur muss das Auslesen des Werts unterstützen. Beim Umschalten von Caps Lock zeigt die Insel den Ein- oder Aus-Zustand. Lautstärke- und Helligkeitsanzeigen folgen der Priorität „Kurzer Hinweis“. Sie ersetzen vorübergehend eingeklappte Inhalte mit niedrigerer Priorität auf dem betreffenden Bildschirm und stellen sie nach Ende der Anzeige wieder her. Aussparungsmodus und Dynamic Island-Modus werden unterstützt."
        ],
        "shortcuts": "Control–Option–Command–X schaltet das Mikrofon stumm oder wieder ein. Einen neuen Kurzbefehl kannst du im selben Bereich aufzeichnen. Gespeicherte Kurzbefehle bleiben erhalten.",
        "permissions": "Die Ersatzanzeige für Lautstärke und Helligkeit benötigt Eingabeüberwachung und Bedienungshilfen. Tastaturrückmeldungen benötigen Eingabeüberwachung. App-Lautstärke benötigt die Systemaudioaufnahme. Den Berechtigungsstatus und den Zugang zu den Systemeinstellungen findest du unter Einstellungen → Berechtigungen.",
        "output": "Die Nutzungshinweise lesen nur den Aktivitätsstatus. Ein rot durchgestrichenes Mikrofon zeigt an, dass der Standardeingang nachweislich stummgeschaltet ist. Bei geöffnetem Mixer und aktivierter Mikrofon-Stummschaltung zeigt eine bereits erteilte Mikrofonberechtigung einen horizontalen Pegelmesser, dessen Segmente mit der Sprechlautstärke aufleuchten und sonst grau bleiben. Die Erfassung endet beim Schließen der Seite, Deaktivieren der Steuerung, Stummschalten, Sperren des Bildschirms oder Entziehen der Berechtigung. Es wird kein Audio gespeichert. Der Pegelmesser füllt die verfügbare Zeilenbreite mit schmalen Segmenten. Über das Mikrofonsymbol schaltest du das Mikrofon stumm oder wieder ein. Der Mikrofon-Nutzungshinweis zeigt links ein weißes Symbol und rechts nur “In Verwendung”, ohne Schließen-Schaltfläche. Kurze Unterbrechungen des Aktivitätsstatus lösen den Hinweis nicht erneut aus. Bei ausgeklappter Insel erscheint die Rückmeldung zum Stummschalten und Aufheben der Stummschaltung innerhalb der Insel. Die Mikrofonanzeige zeigt den Eingabestatus: aus bei Stummschaltung und an nach dem Aufheben der Stummschaltung."
      }
    },
    "workflowsTitle": "Kurze Ablaufdemos",
    "workflows": {
      "copy-next": {
        "title": "Finden, kopieren und wiederverwenden",
        "steps": [
          "Suche im Verlauf nach dem Beispielwort „brew“.",
          "Kopiere den passenden Eintrag.",
          "Füge ihn in der Ziel-App ein. Der Ausschnitt zeigt Suche und Kopie; für neue Kopien sind Schnellaktionen separat verfügbar."
        ]
      },
      "drop-output": {
        "title": "Datei ablegen und Ausgabe vorbereiten",
        "steps": [
          "Ziehe ein Beispielbild aus Finder in die obere Ablage.",
          "Öffne die Ablage und wähle das Bild.",
          "Ziehe es zum Ziel oder speichere ein geparktes Bild als PNG. Der Ausschnitt zeigt das Ablegen."
        ]
      },
      "meeting-note": {
        "title": "Vom Meeting zur Notiz",
        "steps": [
          "Öffne das Meeting mit seinem Teilnahmelink.",
          "Wähle neue Meeting-Notiz oder vorhandene Notiz verknüpfen.",
          "Speichere und öffne sie über Termin oder Ablage. Der Ausschnitt zeigt Erstellen und Verknüpfen."
        ]
      }
    },
    "excerptLabel": "Ausschnitt abspielen",
    "guideLinkLabel": "Anleitung lesen",
    "videoNotice": "Ausschnitte der vorhandenen Produkttour mit Demodaten. Video-Untertitel sind Englisch, die Schritte folgen deiner Sprache. Die vollständige 2:40-Tour und Musikangaben stehen weiter unten.",
    "preferencesTitle": "Nützliche Einstellungen",
    "preferences": [
      "Aktiviere unter Einstellungen → Mitteilungen und Wohlbefinden die Option „Insel im Leerlauf anzeigen“. Im Aussparungsmodus und an der Kameraposition erscheint die Insel ohne Aktivität mit dem gewählten Material für den eingeklappten Zustand. Schalte die Option aus, um die Insel im Leerlauf auszublenden. Inseln an eigenen Positionen bleiben sichtbar. Bei unterschiedlichen Layouts nennt die Einstellung die betroffenen Bildschirme.",
      "Unter „Einstellungen → Haustier“ sehen Sie integrierte und importierte Tiere in der Vorschau. „Festes Haustier“ zeigt immer dasselbe Tier. „Zufälliger Wechsel“ lost standardmäßig unter allen Tieren aus. Unter „Haustiere für die Auslosung“ schränken Sie die Auswahl ein. Der Wechsel erfolgt standardmäßig um Mitternacht nach Ortszeit. Wählen Sie beim Wechselintervall „Eigen“, um eine Dauer zwischen 1 Sekunde und 99:59:59 einzustellen. Voreingestellt ist 1 Stunde. Prüfen Sie vor dem Import eines Haustiers die Vorschau des ersten Bildes. Die Tiere bleiben in einem Raster mit 6 Spalten sichtbar; importierte Tiere stehen zuerst, und der 300 Punkte hohe Bereich lässt sich vertikal scrollen. Importieren Sie Tiere oben in diesem Bereich und entfernen Sie importierte Tiere über ihre Karten. Ausgewählte Karten verwenden dieselbe neutrale Liquid-Glass-Oberfläche wie die Darstellungseinstellungen. Die innere Bildlaufleiste bleibt sichtbar; oben und unten gelten dieselben Ausblend- und Skalierungseffekte wie auf der Einstellungsseite. Bei der Zufallsrotation steht Wechselintervall direkt unter Haustiermodus, gefolgt von der Seitenwahl. Bei der Zufallsrotation wird Alle auswählen zu Alle abwählen, sobald alle Tiere ausgewählt sind. Eine leere Auswahl blendet das Tier aus, bis Sie wieder eines auswählen.",
      "Aktiviere Schütteln beim Ziehen, um die Ablage einzublenden. Kontextnotizen nutzen eine eigene gehaltene Taste.",
      "Wähle die Audioausgabe im Medienbereich und automatische Quelle oder bevorzugten Player in Einstellungen. Diese Wahl weist Apps keine getrennten Geräte zu.",
      "Tastentöne und Tippstatistik sind unabhängig und nutzen Eingabeüberwachung. Der App-Mixer benötigt macOS 14.4+ und Systemaudioaufnahme.",
      "Der Tagesbericht bietet 8 Vorlagen, Vorschau und manuelle oder tägliche PNG-Ausgabe mit eigenem Ordner.",
      "Aktivieren Sie unter Einstellungen → Systeminformationen “Einzeln”, “Zusammengeführt” (zwei Zeilen) oder beides. “Kombiniertes Statussymbol” bündelt Akku, WLAN und einen Live-Messwert; ein Klick öffnet die Systemüberwachung. Diese Symbole können auch auf einer frei platzierten Insel erscheinen.",
      "Aktivieren Sie unter Einstellungen → Netzwerk einen http-, https-, socks5- oder socks5h-Proxy für KI-CLI-Befehle und Updateprüfungen, die Verwaltung von Abhängigkeiten und empfohlenen Werkzeugen sowie Mediendownloads. Der Verbindungsstatus prüft Host und Port des Proxys. Bei aktiviertem Proxy laufen auch GPT- und Codex-Kontingentabfragen darüber.",
      "Beim Öffnen der Einstellungen erscheint eine schmale Bildlaufleiste, wenn der Inhalt der Seitenleiste den sichtbaren Bereich überschreitet. Ist der gesamte Inhalt sichtbar, bleibt sie ausgeblendet. Wählen Sie unten in der Seitenleiste der Einstellungen „Beenden“. Ausstehende Tippstatistiken und Aktivitäten des Tagesberichts werden vor dem Schließen gespeichert. Schlägt das Speichern fehl, bleibt die App für einen erneuten Versuch geöffnet.",
      "Die KI-Aktivitätsüberwachung gibt temporären Speicher nach jedem Detektordurchlauf frei, auch bei Fehlern. Deaktivierte Deckelanimationen stoppen Sensorabfragen; Medienerkennung und App-Mixer teilen die Wiedergabeüberwachung. Zubehörbatterien, Anwendungskatalog und Kalender werden zeitlich versetzt alle 180 Sekunden aktualisiert. Fürsorgehinweise folgen dem gewählten Intervall, standardmäßig 45 Minuten, und reagieren auf Aufwachen und Sperren.",
      "Die Bereinigung überspringt nachweislich fehlende Elemente und wiederholt unterbrochene Papierkorbvorgänge einmal nach Sicherheitsprüfungen. Zugriffsfehler bleiben sichtbar.",
      "Die Bereinigung schließt löschgeschützte Elemente, Kommunikationsdateien wie Sockets und unzugängliche Verzeichnisse anderer Konten aus. Festplattenvollzugriff hebt diese Einschränkungen nicht auf. Geschützte Verzeichnisse werden nicht rekursiv geleert; tatsächliche Zugriffsfehler bleiben sichtbar.",
      "Bei einem Zugriffsfehler während der Bereinigung wird der aktuelle Festplattenvollzugriff geprüft, bevor der Berechtigungsassistent erscheint. Eine vorhandene Freigabe löst keine erneute Anfrage aus; Dateifehler bleiben im Bereinigungsergebnis sichtbar.",
      "Beim Beenden werden Tippstatistiken und Aktivitäten des Tagesberichts gespeichert, ohne auf einen blockierten Hardware-Stopp des App-Mixers zu warten. Wird das Mixing bei laufendem zisla ausgeschaltet, wird die Wiedergabe weiterhin vor der Rückkehr wiederhergestellt.",
      "Doppelklicke auf den Inhalt eines Eintrags im Zwischenablageverlauf, um ihn zu kopieren; in der Zeile erscheint kurz ein Häkchen. Ein Force Touch Trackpad kann zusätzlich leichtes haptisches Feedback geben. Beim Hinzufügen oder Entfernen eines Favoriten erscheint oben eine kurze Bestätigung, auch wenn der letzte Favorit verschwindet. Schnellnotizen nutzt dieselbe bewegliche Glasauswahl wie die Seitenleiste der Einstellungen. Flache Aktionsschaltflächen zeigen beim Drücken einen Hintergrund und werden kleiner; nicht stummgeschaltete Mixer-Prozentwerte haben mehr Textkontrast. Die Zwischenablagefilter stehen mittig in der Titelleiste. Im Modus Liquid Glass zeigt das Ziehen dieselbe farbige Lichtbrechung wie in den Einstellungen. Beim Erweitern der Insel erscheint die Seite direkt, während Modulwechsel ihre Gleit- und Überblendungseffekte behalten. Eine sanfte Farbwelle zeigt die Richtung des Energieflusses in der Batterieansicht. Bei „Bewegung reduzieren“ bleibt der Energiefluss still, die Messwerte werden aktualisiert und flache Schaltflächen behalten den Druckhintergrund ohne Größenänderung. Schlägt nach der Ortung die Suche nach dem Ortsnamen fehl, behält das Wetter die Koordinaten; Abbrechen beendet die Anfrage weiterhin."
    ]
  },
  download: {
    eyebrow: 'JEDERZEIT EINSATZBEREIT',
    title: 'zisla laden',
    copy: 'Für Macs mit Apple Silicon. Versionen, weitere Architekturen und Prüfsummen stehen auf der Release-Seite. Nach der Installation prüft zisla im gewählten Update-Kanal auf neue Versionen: Sparkle verifiziert zuerst die Signatur und lädt, installiert und startet dann je nach Einstellung manuell oder automatisch neu; Updates behalten die bereits erteilten Berechtigungen. Einstellungen → Feedback und Updates bündelt Rückmeldungen, GitHub- und Gitee-Links, die Update-Richtlinie, Versionsinformationen und Update-Aktionen. Die chronologische Liste der Versionshinweise auf dieser Seite zeigt 3 Versionen pro Seite; der Text folgt der gewählten Sprache aus allen 17 Sprachen. Nach einem Update erscheint nur ein kurzer Hinweis. Öffnen Sie diese Seite für die Versionshinweise; beim Start öffnet sich kein Hinweisfenster automatisch. Mit × lässt sich der Download abbrechen. Sobald das Update bereit ist, wählen Sie „Zum Abschließen des Updates neu starten“. Wähle „Nach Updates suchen“ im kompakten Bedienelement auf dieser Seite und bei einer neuen Version „Update laden“; Suche, Downloadfortschritt und Neustart bleiben auf dieser Seite, ohne separate Updatefenster.',
    primaryCta: 'Laden',
    primaryCtaAriaLabel: 'Laden',
    releaseCta: 'Release ansehen',
    releaseCtaAriaLabel: 'Details des Release auf GitHub ansehen',
    brewMono: 'HOMEBREW / EIN BEFEHL',
    brewNote: 'Sparkle hält zisla selbst aktuell, deshalb ersetzt brew upgrade die App nur, wenn die installierte Version wirklich älter ist als die im Tap – ab Homebrew 5.1.6 wird die Version in der App selbst gelesen. Wird der Cask ausdrücklich genannt, etwa mit brew upgrade --cask zisla, zählen stattdessen die Installationsdaten von Homebrew, was nach einem Sparkle-Update zurück auf die Tap-Version führen kann. Der Tap liefert nur stabile Releases. Es ist ein Tap von Dritten und die App ist nicht notarisiert, daher braucht der erste Start „Dennoch öffnen“ unter „Systemeinstellungen → Datenschutz & Sicherheit“.',
    copyBrewCommandAriaLabel: 'Homebrew-Installationsbefehl kopieren',
    notes: {
      system: {
        term: 'System',
        value: 'macOS 14 oder neuer · unterstützte Konfiguration sind derzeit Macs mit Apple Silicon',
      },
      install: { term: 'Installation', value: 'DMG öffnen und in „Programme“ ziehen' },
      package: { term: 'Paket', value: 'Apple Silicon (arm64) · DMG' },
      architectures: { term: 'Weitere Architekturen', value: 'Release-Seite' },
      mirror: { term: 'Spiegel', value: 'Gitee Releases' },
    },
  },
  changelog: {
    releaseNotes: {
      'v0.1.28': [
        "Öffne über die Aufnahmeleiste einen Teleprompter, der immer im Vordergrund bleibt. Verschiebe ihn, ändere seine Größe, passe Scrolltempo, Schriftgröße, Zeilenabstand und Deckkraft an oder spiegele den Text. Die Aufnahme des Teleprompters ist standardmäßig ausgeschaltet.",
        "Die intelligente Schwärzung erkennt ausgewählte Arten vertraulicher Texte lokal auf diesem Mac und verdeckt sie mit einstellbarer Unschärfe oder Mosaik. Prüfe die Markierungen, bevor du einen Screenshot teilst.",
        "Die Dynamic Island zeigt das nächste Element der Einfügewarteschlange und die verbleibende Anzahl. Der Zwischenablageverlauf verwendet überlagerte Scrollleisten, springt nach Seitenwechseln nach oben und animiert das Löschen einzelner Einträge.",
        "Überwache Delta-Kontingente über das gemeinsame Zed-Budget. Speichere das Konto-Cookie von dashboard.zed.dev unter Zed / Delta. Ein neues Cookie wechselt das überwachte Konto für beide Apps.",
        "Auswahlelemente verwenden kompakte, ziehbare Liquid-Glass-Steuerelemente. Beim Kopieren erscheinen ein Häkchen und auf unterstützten Trackpads haptische Rückmeldungen; Favoritenaktionen zeigen eine Bestätigung. Die Glasauswahl folgt den Notizen, und Tasten sowie Stromfluss beachten Bewegung reduzieren.",
        "Bild- und Audiowerkzeuge zeigen Animationen zur gewählten Aktion. Vergrößere Bildvergleiche für Details und scrolle durch Audioaktionen, ohne den letzten Eintrag abzuschneiden.",
        "Temporäre Zwischenablageeinträge sind klarer benannt; Unicode-Kopien mit unterschiedlichen Bytes bleiben getrennt. Ausgewählte Schnellnotiztitel bleiben weiß. Shelf-Korrekturen verhindern Abstürze und doppelte Ordner nach dem Neuladen von Lesezeichen.",
        "Aufnahmeexporte enden am Medienende und beachten Abbrüche. Downloads behalten Ausgabedateien beim Multiplexen. Medienzeiten, die Ausweichbehandlung beim Wetterstandort und übersetzte Diagnosen werden zuverlässiger verarbeitet.",
        "Leerlaufüberwachung, Symbolcache und Countdown-Aktualisierungen verringern Hintergrundarbeit. Tagesübersichten behalten verschachtelte Bildschirmzeit; Tippstatistiken und unvollständige KI-Sitzungsdateien behalten ihr Wiederholungsverhalten.",
        "Die Website pausiert Partikel außerhalb des sichtbaren Bereichs und beachtet Bewegung reduzieren. Die Hilfenavigation folgt dem sichtbaren Leitfaden, und die pausierte Einführung wird nach Größenänderungen neu gezeichnet.",
      ],
      'v0.1.27': [
        'Mit ⇧⌘S findest du Module, Einstellungen und Werkzeuge. Die Befehlspalette führt auch Apple-Kurzbefehle aus und sendet Fragen an eine eingerichtete KI-CLI.',
        'Teile Dateien aus der Ablage im selben Netzwerk per QR-Code oder Link mit 1–60 Minuten Gültigkeit. Ziehe Dateien auf eine Vorlage, um sie zu verschieben, zu komprimieren oder umzuwandeln.',
        'Füge Text, Bilder und Dateien in Kopierreihenfolge ein, auch doppelte Einträge. Schnellaktionen suchen kopierte Begriffe in Kurznotizen und im Zwischenablageverlauf.',
        'Wähle das Material der eingeklappten Insel pro Display. An Notch oder Kamera kannst du die inaktive Insel ausblenden und Downloads oder Kontingente seitlich anzeigen. Der neue plastische Stil bietet einen mechanischen Timer.',
        'Bearbeite abgelegte Aufnahmen weiter oder richte den Ausschnitt an einem angehefteten Bild aus. Neu sind Pfeile mit variabler Breite, mehrzeilige Textauswahl mit Control+C bei Rechteck und Textmarker sowie ein Kopierhinweis beim Farbwähler.',
        'Wiederhole Text- oder Bildwasserzeichen auf Bildern und PDFs. Interne PDF-Links behalten ihre Ziele. Bildschirm- und Bereichsaufnahmen können die Insel enthalten.',
        'Regle Lautstärke und Helligkeit im Mixer oder schalte das Standardmikrofon stumm. Halte den Mac auf Zeit wach. Die Wiedergabe zeigt alle Mitwirkenden und synchronisierte Liedtexte.',
        'Installiere lokale Plugins aus Ordnern oder ZIP-Dateien. Mit zislactl erscheinen Statuskarten mit Aktionen auf der Startseite. Synchronisiere Skills mit allen verwalteten Agenten.',
        'Blende Kontingente auf Wunsch dauerhaft ein. Der KI-Monitor erfasst wieder den Verbrauch von Rakazo und Grok Build und bietet Aufgabenlisten mehr Platz.',
        'Beim ersten Start wechselt der Himmel von morgens bis nachts. Erinnerungen passen sich der Tageszeit an. Die neue mehrsprachige Versionsübersicht ergänzt ein kurzer Hinweis nach der Installation.',
        'Die Insel öffnet und schließt flüssiger. Hintergrundprüfungen und Speicherbedarf nehmen ab. Das Entwicklertool zeichnet CPU-, Speicher-, Datenträger-, Netzwerk- und Thread-Messwerte als JSONL auf.',
      ],
      'v0.1.26': [
        'Heften Sie Einträge aus Ablage, Zwischenablageverlauf, Schnellnotizen oder Kalender auf dem Schreibtisch an. Verschieben und skalieren Sie die Karten, bearbeiten Sie unterstützten Text oder halten Sie eine Karte über anderen Fenstern.',
        'Finden Sie Bilder der Zwischenablage anhand des auf Ihrem Mac erkannten Texts. Erstellen Sie eine ZIP-Datei aus der Auswahl in der Ablage, ändern Sie Bildgröße oder Format oder senden Sie Medien an das Aufnahmestudio.',
        'Wählen Sie für jeden Bildschirm Modus und Position der Insel oder blenden Sie sie aus. Command+Linkspfeil und Command+Rechtspfeil wechseln zwischen sichtbaren Modulen. Wenn „Bewegung reduzieren“ aus ist, werden die Module überblendet. In den Schnellnotizen führt Command+Aufwärtspfeil von der ersten zur letzten Notiz und Command+Abwärtspfeil von der letzten zurück zur ersten.',
        'Mehrere benannte Countdowns können gleichzeitig mit Pomodoro laufen. Sie lassen sich einzeln pausieren, fortsetzen oder abbrechen. In der eingeklappten Insel steht die Sonne für den aktiven Bildschirm, das Notebook für den verhinderten Ruhezustand bei Inaktivität.',
        'Sehen Sie sich Haustiere in der Vorschau an. Behalten Sie eines oder wechseln Sie zufällig zwischen ausgewählten Tieren, jeweils um Mitternacht Ortszeit oder in einem eigenen Intervall.',
        'Verfolgen Sie Antigravity-Kontingente für Gemini und Claude/GPT getrennt. Chat-Kontingente der Gemini App sind von Gemini CLI getrennt. Der Tokenverlauf ergänzt Nutzungsdaten aus Antigravity, lokalen Gemini-CLI-Protokollen und archivierten Codex-Sitzungen.',
        'Die Schnellaktionen unterstützen Yuanbao-Suche. Neue Konfigurationen verwenden bei der macOS-Region Festlandchina standardmäßig Yuanbao-Suche, sonst Google. Ein Upgrade übernimmt die gespeicherte Auswahl der Suchmaschine.',
        'Fehlende Wetterdaten werden aus anderen Quellen ergänzt. Die letzte Aktualisierung steht neben der Aktualisieren-Taste. Mail bleibt während der Hintergrundaktualisierung bedienbar. Das Pausieren von QQ Music blockiert die Insel nicht mehr.',
        'Downloadkarten ignorieren veraltete Ereignisse und temporäre Systemdateien. Die Insel lässt sich im aktiven Vollbild-Space ausklappen. Die Datenträgerbereinigung findet weitere Sicherungen von Agentenaufgaben und versteckte Duplikate. Die Tippstatistik verarbeitet jeden Tastendruck mit weniger Aufwand.',
        'Die Website bietet Schritt-für-Schritt-Hilfe in allen 17 Sprachen und einen aktualisierten, zweiminütigen Produktfilm.',
      ],
      'v0.1.25': [
        'Starten Sie die Bereinigung unnötiger Dateien in den Dienstprogrammen mit den vorhandenen Einstellungen. Fortschritt und Ergebnisse erscheinen in der Insel; KI-Ergebnisse bleiben lesbar, bevor die Bereinigungsanzeige zurückkehrt.',
        'Der Inhalt angehefteter Bildschirmaufnahmen skaliert beim Zoomen über Werkzeugleiste, Trackpad oder Ecken mit dem Rahmen, auch bei HDR-Bildern.',
        'Die Wetterliste zeigt einen gemeinsamen Aktualisierungszeitpunkt und fasst Quellenangaben ohne doppelte Einträge zusammen.',
        'Die Tippstatistik erhält ihre vertikale Bildlaufleiste zurück und das Dashboard bleibt innerhalb des sichtbaren Bereichs.',
        'Audiowerkzeuge passen in den sichtbaren Bereich der Einstellungen. Operationsliste und Bearbeitungsbereich lassen sich getrennt scrollen.',
        'Der Lautstärkemixer blendet inaktive Audioquellen aus, behält gespeicherte Lautstärke- und Stummschaltungssteuerungen bei und ermöglicht erneute Versuche bei fehlgeschlagener Audioerkennung.',
      ],
      'v0.1.24': [
        'Der Zwischenablageverlauf lässt sich nach Quellanwendung durchsuchen und gruppieren. Schnellaktionen erkennen Befehle mit Here-Dokumenten.',
        'Die Systembereinigung kann im Hintergrund laufen und Fortschritt sowie Ergebnisse in der Insel anzeigen. Die Datenträgerbereinigung erkennt doppelte App-Installationen und Überreste von App-Updates.',
        'Alle Ausgabeordner lassen sich mit einer Aktion auf ihre Standardwerte zurücksetzen. Einstellungsgruppen und Seitenreihenfolge wurden neu geordnet.',
        'Unterstützte Geräte können HDR aufnehmen. Texterkennung, Übersetzung und HDR-Vorschauen für Screenshots funktionieren wieder; das Einrasten an Fenstern berücksichtigt die Einstellungen.',
        'Schnellnotizen lassen sich mit Command und den Pfeiltasten durchblättern. Eingefügter Text übernimmt die native Schrift des Fließtexts.',
        'KI-Kontingente unterstützen unabhängige Regionen. Täglicher Nutzungsverlauf und Farben des Restkontingents stimmen zwischen ausgeklappten Karten und kompakten Hinweisen überein. Abgebrochene Kimi-Runden löschen Fehler; abgebrochene Abo-Aktualisierungen lesen keine Zugangsdaten mehr.',
        'Fenstervorschauen filtern geschlossene und doppelte Fenster, berücksichtigen bei alternativen Abrufen deren Identität und bleiben bei geöffneten Dock-Kontextmenüs ausgeblendet.',
        'Die Medienüberwachung aktualisiert veraltete Quellen und beendet den Audiostatus, wenn keine Samples mehr eintreffen. App-Lautstärken bleiben gespeichert; Überblendungen richten sich nach der Zeit dekodierter Samples. Tastaturklänge und Statistiken behandeln fehlende Wiedergabe und leere Daten zuverlässiger.',
        'Nach erteilter Freigabe aktualisiert sich der Berechtigungsstatus; eine Ziehhilfe unterstützt die Einrichtung. Fehlermeldungen empfohlener Werkzeuge bleiben lesbar.',
      ],
      'v0.1.23': [
        'Bildwerkzeuge bieten neun lokale Vorgänge: Komprimierung, Konvertierung zwischen fünf Formaten, Skalierung und Zuschnitt, Vergleich des kleinsten Formats, Drehen und Spiegeln, Wasserzeichen, Mosaik und Unschärfe, Text- und Tabellenerkennung sowie Hintergrundentfernung. Stapel- und ZIP-Export sowie eigene Speicherordner für PDF- und Bildwerkzeuge sind verfügbar.',
        'Audiowerkzeuge bieten 27 lokale Vorgänge für Konvertierung, Bearbeitung, Aufteilen, Verbinden, Mischen, Audioextraktion, LUFS-Normalisierung, Effekte, Kanäle und Tags. FFmpeg und ffprobe sind erforderlich; eine Exportdatei oder ein Ordner lässt sich wählen.',
        'Die KI-Kontoüberwachung zeigt Kontingentringe, Rücksetzzeiten und Hinweise bei niedrigem Kontingent in den Inselansichten, einschließlich 5h/7d-Fenstern und Cursor-Budgets in USD, sofern verfügbar. Tagesberichte können echte Kontingente und deren Erfassungszeiten enthalten.',
        'Wähle ein Datum im KI-Nutzungsverlauf oder in der Heatmap, um Eingabe-, Ausgabe- und Gesamttokens je Anbieter und Modell zu sehen. In Einstellungen kannst du den Verlauf anzeigen, vollständig als .xlsx exportieren oder löschen. Home gruppiert laufende KI-Arbeit je Anwendung und zeigt Berichtsexporte auf der Insel.',
        'Kalendertermine mit Meeting-Link zeigen ab 10 Minuten vor Beginn einen Countdown und einen Beitritt per Klick. Erstelle Meeting-Notizen oder verknüpfe und löse vorhandene Kontextnotizen. Mail kann den gesamten Posteingang als gelesen markieren.',
        'Die Ablage bietet Suche, Filter und Mehrfachauswahl zum Kopieren, Teilen oder Senden an Schnellnotizen. Wandle Bilder in PDF um, übernimm erkannten Bildtext in Notizen oder öffne ausgewählte Videos im Aufnahmestudio.',
        'Wähle automatische Energiemodi für Netz- und Akkubetrieb, optional mit Stromsparmodus bei 20% oder weniger. Lade sofort auf 100%, wenn macOS die Aktion anbietet. Systemverlauf, .xlsx-Export und Löschen sind in Einstellungen erreichbar.',
        'Horizontale und vertikale kompakte Pomodoro-Ansichten bieten Fortschritt, Pause, Fortsetzen und Zurücksetzen. Beim Überfahren der Bedienelemente bleibt die Insel eingeklappt, auch in vertikalen Ansichten mit mehr Informationen.',
        'Lange Screenshots unterstützen langsames automatisches Scrollen im gewählten Fenster. Auf unterstützten Geräten ist HDR-Aufnahme möglich; die Bearbeitung behält Einstellungen für Bilddarstellung und Export bei.',
        'Schnellaktionen können eine nicht startende App nach Prüfung von Integrität, Signatur und macOS-Sicherheitsrichtlinien reparieren. Ordne Aktionen je Typ neu, nutze erweiterte Beispiele sowie regionale Währungssymbole oder Codes mit Präfix. Flug-, Zug- und Paketsuchen werden bevorzugt erkannt.',
        'Einstellungen trennen Dynamic Island-Layout, Tagesbericht, Benachrichtigungen und Fürsorge sowie Workflow in eigene Seiten. Kompakte Statusprioritäten lassen sich ändern und installierte Komponenten optional täglich aktualisieren. Die Aufnahmebereinigung befindet sich unter Systemmonitor und Bereinigung und behält Transkripte.',
        'Browserdownloads zeigen echte Zieldateinamen, sofern verfügbar. Leerlaufdarstellung, KI-Scans, Laden des Systemverlaufs und Studiowiedergabe benötigen weniger Ressourcen. Kompakte KI-Logos, Kontingentkarten und Ergebnisanimationen wurden angepasst; Wetterscrollen, Ablagedrops, Mail-Schreibvorgänge und Erhalt des Zwischenablageverlaufs wurden korrigiert.',
        'Die Homepage bietet eine 160-sekündige Funktionstour mit Start per Klick und einem Link zum Originalvideo. Die Seite bleibt ohne WebGL nutzbar; zu den empfohlenen Apps gehört nun der Terminalarbeitsbereich Zshell.',
      ],
      'v0.1.22': [
        'Das Aufnahmestudio ergänzt Hautglättung, Aufhellung, Gesichts- und Körperkorrektur, einstellbare Stimmvorlagen und optionales Mikrofon-Monitoring. Die Effekte lassen sich vor der Aufnahme und beim Bearbeiten einstellen.',
        'Sanfte Cursorspuren haben eine frei wählbare Farbe. Die Studiowiedergabe zeigt das bearbeitete Ergebnis mit Spuren, Effekten und Audio.',
        'Einstellungen → Speicherort trennt Downloads, Screenshots, Aufnahmen, Schnellaktionen und Tagesberichte. Beim Update bleiben bisherige Speicherorte erhalten und können danach unabhängig geändert werden.',
        'Optionale Systembereinigung verschiebt Einträge alle 7, 15 oder 30 Tage in den Papierkorb. Wählbar sind vertrauenswürdige oder alle bearbeitbaren Einträge, einschließlich prüfpflichtiger; standardmäßig ist sie aus. KI-Arbeitsordner ohne gespeicherte Sitzung können geprüft werden, während gespeicherte Sitzungen und neue Ordner geschützt bleiben.',
        'Zwischenablageverlauf kann Einträge über 7, 15 oder 30 Tage automatisch löschen und Favoriten behalten. Automatisches Löschen ist standardmäßig aus.',
        'Kurznotizen zeigen handschriftliche Anhänge und erlauben das Bearbeiten des Texts davor oder danach über Notizen, während die Originalanhänge erhalten bleiben.',
        'Die KI-Überwachung blendet verbleibende Abonnementkontingente aus und behält tägliche Nutzung. Diagrammscrollen und Monatsbeschriftungen sind verbessert. Batterieeinstellungen sind unter Systemstatus zusammengefasst.',
        'Quiet.md für lokale Notizen gehört zu den empfohlenen Desktop-Apps und lässt sich in den Einstellungen installieren und verwalten.',
        'Bilibili lädt den ausgewählten Videoteil und unterstützt mehr Linkformate. Kalenderlöschen betrifft das ausgewählte wiederkehrende Vorkommen. Angeheftete Screenshots bleiben bei weiteren Aufnahmen sichtbar; Werkzeugbeschriftungen und Größenanzeigen sind zuverlässiger.',
      ],
      'v0.1.21': [
        'Die Systemüberwachung behält standardmäßig den gesamten vorhandenen und neuen minütlichen Verlauf, bis er manuell gelöscht wird. Diagramme für beliebige Zeiträume und der .xlsx-Export bleiben verfügbar.',
        'Downloads, Aufnahmen und Screenshots teilen einen Speicherort. Der Speicherdialog für Screenshots öffnet sich im aktuellen Download-Ordner; die doppelte Speicherort-Einstellung für Aufnahmen wurde entfernt.',
        'Die Einstellung für den Statusanzeigeort und ihr Sucheintrag erscheinen nur bei frei positionierten Pillenlayouts. Bei Notch- oder Kameraposition bleibt die Zeile verborgen, wenn nur die Menüleiste verfügbar ist.',
        'Der Countdown der Schnellaktionen verwendet im Notch-Layout einen unteren Fortschrittsbalken. Pillenlayouts behalten die Fortschrittsanzeige entlang des gesamten Randes.',
      ],
      'v0.1.20': [
        'Wählen Sie aus acht Vorlagen und bestimmen Sie Nutzungs-, Tipp-, System- und zisla-Aktivitätsdaten. Prüfen Sie die Vorschau und exportieren Sie ein PNG manuell oder täglich zur gewählten Zeit. Der Bildschirmzeitverlauf wird nur bei Aktivierung und Verfügbarkeit verwendet; fehlende Daten gelten nicht als gemessene Null.',
        'Stellen Sie das Intervall für Pausen, Trinken, Bewegung und Augenruhe ein. Meldungen berücksichtigen die Tageszeit. Natürliche Pausen, Sperren und Ruhezustand setzen die Zeitmessung zurück. Fokusabschluss und Notizaktionen können kurze Rückmeldungen zeigen. In den Einstellungen aktivierbar. Speichern Sie eine bearbeitbare Notiz zu einer Webseite, einem App-Fenster oder dem Schreibtisch und sehen Sie sie bei der Rückkehr. Hängen Sie Fensterbilder an, verwalten Sie Notizen in der Ablage und setzen Sie wiederkehrende Erinnerungen von einer Stunde bis drei Tagen oder schalten Sie sie aus.',
        'Nutzen Sie die Kameraposition oder wählen Sie eine eigene Position an einem Bildschirmrand. Sie bleibt beim Moduswechsel gespeichert. Horizontale und vertikale Kompaktansichten passen ihre Länge an Statussymbole, KI-Aufgaben, Downloads und Medien an und können weitere Informationen anzeigen. Wählen Sie Wellenform oder Cover-Leuchten; der Wiedergabefortschritt erscheint auch in kompakten und schwebenden Ansichten.',
        'Wählen Sie aus dem erweiterten Tier- und Figurenkatalog oder importieren Sie ein unterstütztes Bild, eine Animation oder ein Video mit eigenem Namen. Platzieren Sie das Tier auf einer Seite der Insel und entfernen Sie importierte Tiere in den Einstellungen. Animationen dürfen höchstens 30 Sekunden, Dateien höchstens 100 MB umfassen.',
        'Nehmen Sie Bildschirm, Fenster oder Bereich mit optionalem Systemaudio, Mikrofon und Kamera auf. Bearbeiten Sie Video, Audio, Bilder und Text auf mehreren Spuren, ergänzen Sie Animationen, Zooms und Untertitel und prüfen Sie eine scharfe Vorschau. Wählen Sie Original, 16:9, 9:16, 1:1 oder 4:3. Exportieren Sie Video, GIF, Live Photo oder Audio; manche Formate benötigen FFmpeg. Optionale KI-Vorschläge werden vor der Anwendung geprüft.',
        'Erstellen, anheften oder verbinden Sie scrollende Screenshots mit eigenen Kurzbefehlen. Markieren Sie Bereiche, extrahieren Sie Bildteile, runden Sie Ecken ab und behalten Sie Anmerkungen beim Export. Erkennen und kopieren Sie Text, übersetzen und kopieren Sie ihn oder exportieren Sie erkannte Tabellen als .xlsx. Legen Sie Screenshots in der Ablage ab. Kurzbefehle werden auf Konflikte mit Spracheingabe und Schnellaktionen geprüft.',
        'Die Aufgabenerkennung für Cursor sowie numerische Nutzung und verfügbare Abonnementkontingente für Cursor und Muse Code sind ergänzt. Lange Werkzeugläufe in Cursor bleiben sichtbar. IP-Abfragen und das Öffnen von Links sind getrennte Aktionen. Währungsumrechnungen erkennen lokale Untereinheiten; der Emoji-Katalog enthält Emoji 18.0.',
        'Regeln Sie Lautstärke und Stummschaltung einzeln für Apps, die Audio abspielen. Erfordert macOS 14.4 oder neuer und die Berechtigung zur Aufnahme von Systemaudio. In den Einstellungen verfügbar, außerhalb des Modulkarussells der Insel. Prüfen Sie den Status unter Einstellungen → Berechtigungen, starten Sie unterstützte Anfragen oder öffnen Sie die zuständige Systemseite. Die erste Begrüßung nutzt dieselbe Liste und kennzeichnet manuelle Einstellungen. Sprachmengen, Diktierdauer, Geschwindigkeit und eingesparte Zeit erscheinen ebenfalls im Tastatur-Dashboard. Neue Konfigurationen aktivieren Klänge und Tippstatistik; beide lassen sich einzeln abschalten. Wählen Sie beim Verfassen Dateien als Anhänge aus. Lesen Sie Versionshinweise vor der Installation und nach dem Neustart.',
      ],
    },
    eyebrow: 'Änderungsprotokoll',
    title: 'Was sich in jeder zisla-Version geändert hat: neue Funktionen, Verbesserungen und Fehlerbehebungen.',
    lede: 'Was sich in jeder zisla-Version geändert hat: neue Funktionen, Verbesserungen und Fehlerbehebungen.',
    ariaLabel: 'zisla-Änderungsprotokoll',
    releaseCountLabel: 'Versionen',
    latestLabel: 'Neueste',
    shippedLabel: 'Ausgeliefert',
    latestBadge: 'Neueste',
    noteLabel: 'Version',
    pagerAriaLabel: 'Changelog-Seiten',
    pageLabel: 'Seite {page}',
    prevPageLabel: 'Zurück',
    nextPageLabel: 'Weiter',
  },
  faq: {
    eyebrow: 'EIN PAAR KLARE ANTWORTEN',
    title: 'Häufige Fragen.',
    lede: 'Berechtigungen, Datenschutz und Kompatibilität.',
    items: {
      audience: {
        question: 'Für wen ist zisla gedacht?',
        answer:
          'Für Mac-Nutzer, die KI, Medien, Dateien und Termine an einem Ort sehen wollen. Displays ohne Notch werden ebenfalls unterstützt.',
      },
      aiPrivacy: {
        question: 'Liest zisla meine KI-Gespräche?',
        answer:
          'Nein. Die KI-Statusüberwachung liest nur den Aufgabenstatus, niemals Prompt- oder Antworttext.',
      },
      copyAssistant: {
        question: 'Öffnen oder übertragen Schnellaktionen, was ich kopiere?',
        answer:
          'Nein. Nach dem Aktivieren laufen Erkennung und Vorschau vollständig auf deinem Mac, und zisla führt einen nächsten Schritt erst aus, wenn du ihn anklickst oder das Kürzel drückst.',
      },
      permissions: {
        question: 'Welche Systemberechtigungen braucht zisla?',
        answer: '<p>Einstellungen → Berechtigungen bündelt Status, Anfragen und Links zu den Systemeinstellungen. Einige Berechtigungen erfordern manuelle Einrichtung. Sie wählen die Anfragen; auch die Begrüßung beim ersten Start bietet diese Steuerung.</p><p>Bildschirmaufnahme, Systemaudioaufnahme, Mikrofon und Kamera dienen je nach Funktion Aufnahmen, Mixer und Spiegel. Spracheingabe nutzt zusätzlich Spracherkennung. Kalender, Erinnerungen, Ortung, Bluetooth und Automation unterstützen die jeweiligen Funktionen. Manuell hinzugefügte Wetterorte benötigen keine Ortung.</p><p>Neue Konfigurationen aktivieren Tastaturklänge und Tippstatistik; beide sind einzeln abschaltbar. Globale Tastenereignisse benötigen Eingabeüberwachung. Die Statistik speichert nur Mengen, Tastencodes, Zeiten und App-Namen, niemals den eingegebenen Text. Bedienungshilfen unterstützen Einfügen, Gesten, Reinigung und Fenstersteuerung.</p><p>Vollzugriff auf die Festplatte kann für den lokalen Mail-Index und den Bildschirmzeitverlauf der Tagesberichte nötig sein. Die Dateiauswahl gewährt Zugriff auf den gewählten Ordner. Deaktivieren Sie Funktionen in zisla oder widerrufen Sie Berechtigungen unter Systemeinstellungen → Datenschutz &amp; Sicherheit.</p>',
      },
      localVoice: {
        question: 'Wie nutze ich ein lokales Modell zur Aufbereitung von Spracheingaben?',
        answer: `
      <p>Ollama, LM Studio und andere lokale OpenAI-kompatible Dienste werden unterstützt.</p>
      <ol>
        <li>Lade das gewünschte Modell in deiner lokalen Modell-App herunter oder in den Speicher und starte den Dienst.</li>
        <li>Öffne Einstellungen → Sprache → Lokale Modelle, füge eine Konfiguration hinzu und aktiviere sie. Wähle Ollama oder LM Studio und gib die Dienst-URL ein. Für andere OpenAI-kompatible Dienste wählst du ebenfalls LM Studio. Lass API Key leer, sofern der Dienst keine Authentifizierung verlangt.</li>
        <li>Wähle ein automatisch erkanntes Modell und anschließend diese Konfiguration unter Sprachorganisationsmodell → Modell verwenden.</li>
      </ol>
      <p>zisla empfiehlt anhand deines Chips und des gesamten Arbeitsspeichers ein Gemma 4 QAT-Modell. Das empfohlene Modell wird nicht automatisch heruntergeladen oder geladen.</p>
    `.trim(),
      },
      network: {
        question: 'Geht zisla ins Netz?',
        answer:
          'Wetter, signierte Update-Prüfungen, von dir gestartete Downloads und die optionale entfernte Sprachaufbereitung nutzen das Netz nach Bedarf. Wenn synchronisierte Liedtexte fehlen, sendet die App Titel und Interpret an LRCLIB; ohne Treffer fragt sie zusätzlich NetEase Cloud Music, Kuwo Music, Kugou Music und QQ Music nach Liedtexten und vollständigen Interpretenangaben. Die Linkerkennung in der Zwischenablage läuft rein lokal und startet nie selbst einen Download. Ein lokales Modell bereitet den Text nach der Transkription auf. Die Spracherkennung von Apple kann je nach Sprache und Systemunterstützung weiterhin das Netzwerk nutzen. Die aktivierte KI-Kontingentüberwachung fragt auch die Dienste der ausgewählten Anbieter ab.',
      },
      multiDisplay: {
        question: 'Unterstützt zisla mehrere Displays?',
        answer:
          'Ja – mehrere Displays, Spaces und gewöhnliche Vollbild-Apps, und das Öffnen nimmt nie den Fokus. Im Vollbildmodus des Browsers lässt sich die Insel im selben Space öffnen, indem du den Zeiger darüber bewegst. Bei mehreren angeschlossenen Bildschirmen lässt sich unter Einstellungen → Allgemein → Bildschirmmodi für jeden Bildschirm der Dynamic Island-Modus (Kameraposition oder eigene Position), der Notch-Modus oder das Ausblenden wählen. Bei einem Bildschirm ist diese Einstellung verborgen und die globale Darstellung gilt; beim erneuten Anschließen werden die gespeicherten Einstellungen wiederhergestellt. Aufklappen, Schnellaktionen, Aufnahmen und vorübergehende Meldungen ersetzen nur die Insel auf dem jeweiligen Bildschirm. Wähle die Bildschirme für Aktivitätsmitteilungen unabhängig vom Insellayout. Für jeden Bildschirm mit sichtbarer Insel lässt sich das Material im eingeklappten Zustand separat wählen: Schwarz, Milchglas oder Liquid Glass. Ohne eigene Materialauswahl gilt das globale Material.',
      },
      intel: {
        question: 'Läuft es auf einem Intel-Mac?',
        answer:
          'Für Intel-Rechner kann ein Build verfügbar sein, die Kompatibilität ist aber nicht garantiert. Unterstützte Konfiguration sind derzeit Macs mit Apple Silicon.',
      },
      storage: {
        question: 'Wo speichert zisla seine Daten?',
        answer:
          'Lokale Daten liegen in ~/Library/Application Support/zisla/. Die Tippstatistik wird getrennt in ~/Library/Application Support/zisla/typing-stats.sqlite3 gespeichert. Schnellnotizen verwenden die Notizen-App des Systems. Einstellungen → Speicherort bietet separate Ordner für Downloads, PDF-Werkzeuge, Bildwerkzeuge, Screenshots, Aufnahmen, Schnellaktionen und Tagesberichte. Beim Update bleiben zuvor gewählte Speicherorte erhalten; danach lässt sich jeder Ordner unabhängig ändern. Stellen Sie alle Speicherordner mit einer Aktion auf ihre Standardwerte zurück.',
      },
    },
  },
  developers: {
    eyebrow: 'STANDARDMÄSSIG OPEN SOURCE',
    title: 'Ressourcen für Entwickler.',
    lede: 'PolyForm Noncommercial 1.0.0: nur nicht-kommerzielle Nutzung – direkt nutzen oder aus dem Quellcode bauen.',
    docs: {
      macos: {
        title: 'macOS-Entwicklungsleitfaden',
        description: 'Funktionen, Build, Tests und JSONL-Aufzeichnung von CPU/CPI, Speicher, Netzwerk, Datenträger und Threads für Debug/Release',
      },
      architecture: {
        title: 'Architektur und Leistung',
        description: 'Auslösen am oberen Rand, Fenster und Leistung',
      },
      cli: { title: 'CLI-Anbindung', description: 'Befehle und Felder von zislactl' },
      releasing: {
        title: 'Signatur und Release',
        description: 'Signatur, Notarisierung und Release-Ablauf',
      },
      contributing: {
        title: 'Leitfaden für Beiträge',
        description: 'Umgebung, Branches, Commits und Anforderungen an Pull Requests',
      },
    },
    quickStartMono: 'SCHNELLSTART / QUELLCODE',
    quickStartHeading: 'Aus dem Quellcode starten oder eigene Aufgaben anbinden.',
    copyRunCommandAriaLabel: 'Befehl zum Start aus dem Quellcode kopieren',
    githubRepoLabel: 'GitHub-Repository',
    giteeRepoLabel: 'Gitee-Repository',
    checksumLabel: 'SHA-256',
    performancePoints: [
      'Unterstützt mehrere Displays, Spaces und gewöhnliche Vollbild-Apps; beim Öffnen wird die App weder aktiviert noch der Fokus entzogen',
      "Verwendet bei aktivierter Option „Transparenz reduzieren“ einen deckenden Hintergrund",
      'Liquid Glass ab macOS 26, mit automatischem Rückfall auf native Systemmaterialien unter macOS 14 und 15',
    ],
  },
  film: {
    title: "Produktfilm",
    videoAriaLabel: "zisla-Produktfilm",
    openVideoLabel: "Video öffnen",
    playbackError: "Das Video kann nicht abgespielt werden.",
    musicLabel: "Musik",
    excerptLabel: "Auszug",
  },
  footer: {
    brandHomeAriaLabel: 'Zurück zur Startseite von zisla',
    previewChannelLabel: 'Preview-Kanal',
    tagline: 'Open Source, nativ – und in deiner Hand.',
  },
  pageLoadError: { message: "Diese Seite konnte nicht geladen werden. Lade sie neu, um es erneut zu versuchen.", reloadLabel: "Neu laden" },
  common: {
    copyCommandTitle: 'Befehl kopieren',
    copiedAriaLabel: 'Kopiert',
  },
  toast: {
    runCommandCopied: 'Befehl zum Start aus dem Quellcode kopiert',
    zislactlCopied: 'zislactl-Befehl kopiert',
    brewCommandCopied: 'Homebrew-Installationsbefehl kopiert',
  },
};
