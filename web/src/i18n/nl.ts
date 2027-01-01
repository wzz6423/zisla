import { createCatalog } from './createCatalog';

export const nl = createCatalog({
  meta: {
    documentTitle: 'zisla · Dynamische werkruimte',
    description:
      'zisla is een native macOS-werkruimte voor AI-taken, dagoverzichten en opnames bewerken, met eigen dieren, schermafbeeldingen en centrale toestemmingen.',
    ogTitle: 'zisla · Zet wat er gebeurt waar je het kunt zien',
    ogDescription:
      'Houd AI-taken en uw dag in beeld, neem op en bewerk op uw Mac, importeer een eigen dier en beheer toestemmingen op één plek.',
  },
  tagline: 'Native dynamische werkruimte voor macOS',
  header: {
    navAriaLabel: 'Hoofdnavigatie',
    brandHomeAriaLabel: 'zisla-home',
    menuOpenLabel: 'Navigatiemenu openen',
    menuCloseLabel: 'Navigatie sluiten',
    menuButtonTitle: 'Navigatie openen',
    navItems: {
      help: "Hulp",
      showcase: 'Functies',
      ai: 'AI-workflow',
      download: 'Download',
      changelog: 'Wijzigingslog',
      faq: 'Veelgestelde vragen',
      developers: 'Ontwikkelaars',
    },
    downloadCta: 'Download',
    downloadCtaAriaLabel: 'Naar de downloadsectie',
    languageLabel: 'Interfacetaal',
    themeLabel: 'Weergave',
    themeModes: { auto: 'Automatisch (systeem)', light: 'Lichte modus', dark: 'Donkere modus' },
  },
  hero: {
    eyebrow: 'NATIVE MACOS-WERKRUIMTE',
    title: 'zisla<br><em>Wat er gebeurt,<br>precies waar je het ziet.</em>',
    lede:
      'Verzamel AI-taken, media, bestanden en je agenda bovenaan het scherm. Na het kopiëren toont een aparte balk met snelle acties een voorbeeld en stelt de volgende stap voor. Ze verschijnt wanneer nodig en verdwijnt daarna weer.',
    downloadCta: 'Download',
    downloadCtaAriaLabel: 'Download',
    sourceCta: 'Broncode bekijken',
    sourceCtaAriaLabel: 'De broncode van zisla op GitHub bekijken',
    hints: [
      'Beweeg naar de bovenkant om uit te klappen, zonder klik',
      'Druk na het kopiëren op Command+N voor de slimme volgende stap',
      'Klapt vanzelf in zonder je werk te onderbreken',
    ],
  },
  proof: {
    ariaLabel: 'Productoverzicht',
    items: {
      modules: { title: '{count} modules bovenaan', desc: 'Schakel de workflows in die je nodig hebt' },
      os: { title: 'macOS 14+', desc: 'Een native desktopervaring' },
      displays: { title: 'Meerdere schermen', desc: 'Werkt op schermen met notch en externe schermen' },
      local: { title: 'Lokaal eerst', desc: 'AI-status leest nooit je gesprekken' },
    },
  },
  showcase: {
    eyebrow: 'ÉÉN INGANG / DAGELIJKSE WORKFLOWS',
    title: 'Dagelijkse workflows, <span>bovenaan het scherm.</span>',
    lede:
      'Van AI-taken tot klembord, agenda en systeemstatus: zisla verzamelt verspreide desktopworkflows achter één ingang.',
    ariaLabel: 'Functiecatalogus van zisla',
    summaryMono: '{modules} MODULES / {groups} WORKFLOWS',
    summaryLede:
      "Deze functies weerspiegelen de huidige broncode, inclusief nog niet uitgebrachte ontwikkelingen. Raadpleeg de uitgaveopmerkingen van je geïnstalleerde versie voor de beschikbaarheid.",
    summaryNote:
      '{modules} modules bovenaan en {features} zelfstandige functies, van venstervoorbeelden en opnamen tot AI-beheer en aanbevolen apps.',
    groupNames: {
      island: 'Workflows bovenaan',
      ai: 'AI-workflow',
      daily: 'Dagelijkse informatie',
      tools: 'Hulpprogramma’s',
    },
    groupCount: '{count} modules',
    pointsAriaLabel: 'Hoogtepunten van {name}',
    modules: {
      dashboard: {
        name: 'Home',
        caption:
          'Livekaarten verschijnen alleen tijdens een focussessie, AI-taak, download of actieve statuskaart; als er niets gebeurt, nemen ze geen ruimte in. Op de startpagina wordt lopend AI-werk per app gegroepeerd en verschijnen statuskaarten van zislactl card-update direct met optionele snelle acties.',
        points: ['Verschijnt op aanvraag', 'Live voortgang', 'Lay-out past zich aan'],
      },
      shelf: {
        name: 'Plank',
        caption: "Bewaar bestanden op de plank om te zoeken, selecteren en delen. Maak ZIP of PDF, wijzig of converteer afbeeldingen en stuur media naar notities of studio. Klik met de rechtermuisknop op een item op de plank om het op het bureaublad vast te zetten. ‘Bewaarde schermafbeeldingen bewerkbaar houden’ staat standaard aan. Kies ‘Verder bewerken’ op de kaart van de schermafbeelding op de plank. Sleepvoorinstellingen kopiëren of verplaatsen bestanden, maken ZIP-bestanden, verplaatsen bronbestanden naar de prullenmand, wijzigen het formaat van afbeeldingen, converteren audio en openen Overdracht via lokaal netwerk. Deel geselecteerde bestanden via het lokale netwerk met een QR-code of een herbruikbare link die 1 tot 60 minuten geldig is. Beide apparaten moeten voor de download op hetzelfde lokale netwerk blijven.",
        points: ['Zoeken, batchacties en Sleepvoorinstellingen', 'Afbeeldingen naar PDF en Snelle notities', 'Video’s bewerken in de studio'],
      },
      clipboard: {
        name: 'Klembord',
        caption:
          "Doorzoek lokale geschiedenis en tekst in afbeeldingen. Filter op type of bronapp, bewaar favorieten en stuur items naar Snelle notities. Schakel Op volgorde plakken in om tekst, afbeeldingen en bestanden in kopieervolgorde te verzamelen en ze één voor één te plakken via aanpasbare sneltoetsen of de menubalk.",
        points: ["Geschiedenis in het eiland", "Filteren op type", "Wachtrij op volgorde plakken"],
      },
      aiMonitor: {
        name: 'AI-monitor',
        caption:
          'Bundelt taken en status van AI-CLI’s, desktopapps en IDE’s. Betrouwbare cijfers vormen tokentrends en een bijdrageheatmap; kies een datum voor invoer-, uitvoer- en totaaltokens per aanbieder en model. Bekijk de geschiedenis in Instellingen, exporteer alles als .xlsx of wis het. Toont echte accountquota, resettijden en waarschuwingen bij weinig quota, waaronder 5h/7d-periodes en Grok Build-budgetten in dollars wanneer beschikbaar. Leest geen prompt- of antwoordtekst. Ook compacte eilandweergaven tonen het resterende tegoed in ringen. Kies accountregio’s afzonderlijk; dagelijkse gebruiksgegevens en kleuren voor resterende quota blijven gelijk in alle indelingen. De Gemini- en Claude/GPT-tegoeden van Antigravity hebben afzonderlijke bewaking, weergave en meldingen. Gemini App gebruikt voor chattegoeden een web-Cookie van het gekozen Google-account; Gemini CLI blijft apart. De tokengeschiedenis bevat het gebruik dat in de lokale gespreksdatabases van Antigravity is opgeslagen. Grok Build importeert eerst maximaal 168 dagen gebruik en leest daarna wijzigingen met 24 uur overlap. Maandelijkse Google AI Ultra-limieten voor derden worden per agent afzonderlijk gevolgd als OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini en fx · Gemini; Amp · Gemini wordt lokaal als niet ondersteund vermeld.',
        points: ['Taken uit meerdere AI-tools', 'Modelgeschiedenis en .xlsx-export', 'Accountquota en resettijden'],
      },
      keyboardSound: {
        name: 'Toetsenbordgeluiden',
        caption:
          'Speelt 20 ingebouwde mechanische toetsenbordgeluiden af voor globale toetsaanslagen, met instelbaar volume en natuurlijke toonvariatie. Schakel lokale typestatistieken in voor overzicht, trends, geschiedenis, app-tijdlijn en een heatmap met F1-F12. Spraaktotalen, dicteerduur, snelheid en bespaarde tijd staan ook in het toetsenborddashboard. Nieuwe configuraties schakelen geluiden en typstatistieken in; beide zijn apart uit te zetten.',
        points: ['20 ingebouwde geluiden', 'Loslaatgeluid en toonvariatie', 'Typstatistieken apart schakelbaar'],
      },
      download: {
        name: 'Downloader',
        caption:
          "Plak een link of laat zisla links uit het klembord herkennen zodra de functie is ingeschakeld. Kies video of audio en download naar de standaardmap of een map naar keuze. Ondersteunde links tonen bron, voortgang in procenten en een golfanimatie bij voltooiing. Kies de downloadmap onder Instellingen → Opslaglocatie, los van schermafbeeldingen en opnamen. Bilibili-links downloaden het gekozen videodeel. Beheer onderdelen via Instellingen → Vereiste componenten en kies desgewenst dagelijkse updates voor al geïnstalleerde onderdelen. De officiële yt-dlp-component bevat browserimitatie. Zisla controleert dit offline vóór installatie of vervanging; curl-impersonate hoeft niet apart te worden geïnstalleerd. Een optionele proxy ondersteunt mediadownloads, AI-CLI-verzoeken en beheerde hulpmiddelen.",
        points: ['Video- / audiomodi', 'Standaard- of eigen map', 'Bron en live voortgang'],
      },
      agenda: {
        name: 'Agenda en weer',
        caption:
          'Toont het weer op je locatie en op maximaal zes gekozen plaatsen. Bekijk, voeg toe of verwijder agenda-items en herinneringen en markeer herinneringen als voltooid. Items met een vergaderlink tellen vanaf 10 minuten voor de start af en laten je met één klik deelnemen. Maak een vergadernotitie of koppel en ontkoppel bestaande contextnotities. Het tijdstip van de weerupdate staat in de kop, links van de vernieuwknop. Bij onvolledige weergegevens vullen andere bronnen het meest volledige resultaat aan; beschikbare gegevens blijven behouden als de rest niet kan worden opgehaald.',
        points: ['Weer en agenda', 'Aftellen vanaf 10 minuten vooraf', 'Deelnemen en notities koppelen'],
      },
      mail: {
        name: 'Mail',
        caption:
          'Leest de accounts die in Mail zijn ingeschakeld. Bekijk de inbox, markeer één bericht of alle berichten die in de lijst staan als gelezen, antwoord, schrijf en verplaats berichten naar de prullenmand vanuit het eiland. Kies bijlagen tijdens het schrijven; ontbrekende rechten worden duidelijk uitgelegd. De inbox wordt elke 5 minuten op de achtergrond vernieuwd. De maillijst scrolt alleen verticaal; lange afzenders, onderwerpen en voorbeelden worden aan het regeleinde afgekapt. Als de lijst kan scrollen, blijft de schuifbalk zichtbaar zonder de regelbreedte te wijzigen. Als het geselecteerde bericht nog in de lijst staat, zie je het weer wanneer je het eiland opent.',
        points: ['Mail-accounts', 'Antwoorden en opstellen in het eiland', 'Heldere machtigingsuitleg'],
      },
      quickNotes: {
        name: 'Snelle notities',
        caption:
          'Gebruikt de systeemapp Notities om notities te bekijken, bewerken, maken en verwijderen met live Markdown-voorbeeld, en met Command+1 tot 9 meteen naar de eerste negen notities te springen. Concepten worden automatisch teruggeschreven. Bekijk handgeschreven bijlagen en bewerk de tekst ervoor of erna, met behoud van de originelen. Navigeer tussen notities met Command en de pijltjestoetsen. Geplakte tekst volgt de standaardtypografie van de hoofdtekst.',
        points: ['Gegevens in Notities', 'Markdown-editor', 'Concepten automatisch opgeslagen'],
      },
      volumeMixer: {
        name: 'Volumemixer per app',
        caption: 'Pas het volume en dempen apart aan voor apps die geluid afspelen. Vereist macOS 14.4 of nieuwer en toestemming voor opname van systeemaudio. Volume-instellingen worden per applicatie onthouden en verouderde audiobronnen verdwijnen wanneer het afspelen stopt. Regel het uitvoervolume en de schermhelderheid naast elkaar in de mixer op het eiland, of demp de standaardmicrofoon. Meldingen over camera- en microfoongebruik verschijnen op het ingeklapte eiland. Wanneer een andere app de microfoon gebruikt terwijl deze is gedempt, toont het eiland kort de gedempte status. Elke app toont het pictogram, de naam, de volumeregelaar en de dempknop op één rij. Externe schermen tonen volume links en helderheid rechts op dezelfde rij.',
        points: ['Volume per toepassing', 'Apart dempen', 'macOS 14.4+'],
      },
      toolbox: {
        name: 'Hulpprogramma’s',
        caption:
          'Focustimer, scherm wakker houden, schermreiniging, toetsenbordreiniging die ook F1-F12 blokkeert, teleprompter, spiegel en prullenmand op één pagina. Pauzeer, hervat of reset de Pomodoro en volg de voortgang in compacte horizontale en verticale weergaven. Start het opruimen van onnodige bestanden vanuit de hulpprogramma’s met je instellingen voor systeemopruiming en volg de voortgang en resultaten in het eiland. De timernaam geldt alleen voor de huidige sessie en keert terug naar de standaardnaam na afloop of annulering. Op het ingeklapte eiland geeft een zon aan dat het scherm aan blijft. Een laptop geeft aan dat de Mac bij inactiviteit niet in de sluimerstand gaat. Gebruik meerdere afteltimers met een naam naast Pomodoro en pauzeer, hervat of annuleer ze afzonderlijk. De inkeping toont de eerstvolgende timer en het zwevende eiland toont er maximaal twee. Met Houd scherm wakker schakel je de systeeminstelling voor de sluimerstand uit. Als je de functie uitschakelt terwijl de timer om de Mac wakker te houden niet loopt, gaat die instelling weer aan. De instelling blijft actief na het afsluiten van zisla; open zisla opnieuw en schakel de functie direct uit om de normale sluimerstand te herstellen. ‘Mac en scherm wakker (timer)’ maakt deel uit van Hulpmiddelen zonder aparte schakelaar. De functie houdt het scherm aan en voorkomt slaapstand bij inactiviteit of met gesloten deksel, gedurende de gekozen tijd (standaard 30 minuten). Geef toestemming als om beheerdersrechten wordt gevraagd. Bekijk de resterende tijd of annuleer eerder. In de skeuomorfe Toolbox zijn de pictogrammen voor schermreiniging, toetsenbordreiniging, bestandsopruiming en prullenbak in rust zuiver wit. De binnenkant van de scherm-, toetsenbord- en prullenbakpictogrammen blijft transparant tot aanwijzen, activering of een animatie.',
        points: ['Focusafteller', 'Blokkeert F1-F12 tijdens reinigen', 'Teleprompter en spiegel · sluit met × rechtsboven · gecentreerde formaatwijziging en geleidelijke overgang naar eilandinhoud bij sluiten'],
      },
      system: {
        name: 'Systeemstatus',
        caption:
          "Bewaakt CPU, GPU, geheugen, schijf, netwerk, ventilatoren en beschikbare NVMe-SMART-temperatuur. Bekijk geschiedenis per minuut voor een datumbereik, exporteer .xlsx of wis het in Instellingen. Controleer batterijconditie, cycli, temperatuur, capaciteit, apparaten in de buurt en openbare IPv4/IPv6. Kies automatische energiemodi voor netstroom en batterij, optioneel met energiebesparing bij 20% of minder. Laad direct tot 100% wanneer macOS dat aanbiedt. Controleer caches, logs, achtergebleven voorkeuren en verweesde AI-werkruimten voor je ze naar de prullenmand verplaatst; optioneel opruimen kan elke 7, 15 of 30 dagen. Gepland opruimen staat standaard uit; kies alleen vertrouwde items of alle verwerkbare items, ook die nog beoordeeld moeten worden. Voer opruimen op de achtergrond uit met voortgang en resultaten in het eiland. Vind dubbele appinstallaties en resten van applicatie-updates. Bewakingspictogrammen kunnen apart, in twee rijen of als gecombineerd statuspictogram verschijnen. Grafieken laden het gekozen datumbereik; exports behouden de volledige geschiedenis. Stel automatisch wisselen van energiemodus in via Instellingen → Systeemstatus en opschonen → Energiemodus.",
        points: ['Monitoring op chipniveau', 'Geschiedenisgrafieken en .xlsx-export', 'Controleren vóór verplaatsen naar prullenmand'],
      },
    },
  },
  extensions: {
    eyebrow: 'BINNEN EN BUITEN HET EILAND',
    title: 'Buiten het eiland, <span>nog steeds een desktoptool.</span>',
    lede:
      'Schermafbeeldingen, beeld- en audiotools, dicteren, media, browserdownloads en AI-beheer verschijnen waar ze makkelijk bereikbaar zijn.',
    ariaLabel: 'Zelfstandige desktopfuncties',
    summaryMono: 'VOORBIJ HET EILAND',
    summaryLede: 'Veelgebruikte functies, elk op een natuurlijke plek.',
    summaryNote:
      'Venstervoorbeelden, opnamen en snelle acties zijn binnen handbereik; aanbevolen apps helpen je meer hulpmiddelen voor je bureaublad te ontdekken.',
    features: {
      floatingIsland: {
        title: 'Een zwevend eiland dat zich aanpast',
        description: 'Gebruik de camerapositie of kies een plek aan een schermrand. De eigen positie blijft bewaard bij het wisselen van modus. Horizontale en verticale compacte weergaven passen hun lengte aan pictogrammen, AI-taken, downloads en media aan en kunnen meer informatie tonen. Sleep modules in Instellingen → Dynamic Island-indeling naar een andere plek of herstel de standaardvolgorde. Op dezelfde pagina kun je de prioriteit van compacte statusinformatie wijzigen. Als meerdere schermen zijn aangesloten, kun je onder Instellingen → Algemeen → Schermmodi per scherm de Dynamic Island-modus (camerapositie of eigen positie), notch-modus of verbergen kiezen. Met één scherm is deze instelling verborgen en geldt de algemene weergave; na opnieuw aansluiten worden de opgeslagen scherminstellingen hersteld. Uitklappen, snelle acties, opnemen en tijdelijke berichten vervangen alleen het eiland op hun eigen scherm. Je kunt apart kiezen op welke schermen activiteitsmeldingen verschijnen. Kies per scherm waarop het eiland zichtbaar is het materiaal voor de ingeklapte toestand: zwart, matglas of Liquid Glass. Schermen zonder eigen materiaalkeuze gebruiken het algemene materiaal. Druk in het uitgeklapte eiland op Command+Pijl-links of Command+Pijl-rechts om de zichtbare modules achtereenvolgens te doorlopen. ‘Zwevende eilanden in ingeklapte stand’ staat standaard uit. Bij de notch of camerapositie verschijnen tijdelijke meldingen, quota en downloadvoortgang in capsules aan weerszijden. Elke kant heeft maximaal één capsule. Het dempen van de microfoon is een tijdelijke melding die de prioriteit van tijdelijke herinneringen volgt en na de bestaande feedbackduur automatisch verdwijnt. Een gedempt apparaat krijgt geen permanent pictogram. Alle capsules zijn even hoog als de dempcapsule. Langlopende AI-taken en media blijven in het hoofdeiland. Beide quotaweergaven tonen het pictogram van de aanbieder in het midden van de ring. Compact toont alleen de ring en het pictogram; gedetailleerd toont ook de waarden. De breedte van de gedetailleerde capsule past zich aan de inhoud aan. Het huisdier schuift aan zijn eigen kant naar buiten. In de animatie in iPhone-stijl beweegt de capsule van het hoofdeiland weg. De verbinding rekt uit, is dikker bij het hoofdeiland en loopt dunner toe naar de capsule, gespiegeld aan beide kanten, voordat ze vernauwt en breekt. In rust is de capsule volledig los. Bij het verdwijnen loopt de beweging achteruit en sluit de capsule weer aan op het hoofdeiland. De capsules blijven zichtbaar in schermafbeeldingen. Alle zwevende eilanden en tijdelijke verbindingen nemen het gekozen ingeklapte materiaal over — zwart, matglas of Liquid Glass — inclusief de keuze per scherm. Onder Instellingen → Algemeen → Dynamic Island-stijl biedt ‘Dynamic Island-uiterlijk’ de opties ‘Skeuomorf’ en ‘Plat’ (standaard); Skeuomorf biedt een mechanische timer met een metalen trommel met schaalverdeling en een vaste wijzer, instelbaar door slepen of scrollen, terwijl knoppen hun strakke vorm behouden met subtiele glasschaduw, zachte lichtaccenten bij aanwijzen of activeren en een ingedrukt uiterlijk bij indrukken; de glans blijft ingetogen. Met de trommel kan de duur niet worden gewijzigd terwijl de timer loopt of gepauzeerd is. ‘Scherm schoonmaken’ verspreidt zwart vanaf de klik over het hele scherm (direct bij Verminder beweging); ‘Houd scherm wakker’ behoudt skeuomorf de zon en tekst links en een diffuse gouden lichtstroom rechts, met subtiele doorlopende beweging alleen wanneer ingeschakeld en stilstand bij Verminder beweging. Het uitgeklapte eiland en gedeelde glasvlakken (zoals het Opdrachtenpalet en Snelle acties) volgen Instellingen → Algemeen → Uiterlijk in zowel Liquid Glass als Mat glas: de modus Licht verloopt naar een lichtere, gebroken witte doorschijnende onderkant, terwijl Donker verloopt naar rookgrijs (met bijpassende ondoorzichtige verlopen wanneer Verminder transparantie actief is). Onder Instellingen → Algemeen → Dynamic Island-stijl voegt ‘Seizoens-, feest- en stadsscènes’ (standaard uit) subtiele hoekaccenten toe die automatisch het huidige seizoen, feestdagen en de app-taal volgen (plus subtiele live weereffecten in het zoekveld en bovenaan Instellingen wanneer weer is ingeschakeld); met Verminder beweging blijft alles stil. ‘Systeemmeldingen spiegelen’ (standaard uit, onder Instellingen → Functies → Info en meldingen) spiegelt macOS-meldingsbanners van andere apps via gebeurtenisgestuurde toegankelijkheidsmachtiging zonder polling in het Dynamic Island. Klik om de bron-app te openen of op × om te sluiten; eigen meldingen van Zisla worden uitgesloten.',
        detail: 'Eigen positie · Blijvende statuspictogrammen · Aanpasbare informatie · Nieuwe verbinding vervangt de vorige melding',
      },
      dailyBriefing: {
        title: 'Uw dag in een dagoverzicht',
        description: "Kies uit acht sjablonen, selecteer gebruiks-, typ-, systeem- en zisla-activiteitsgegevens en bekijk de voorvertoning. Exporteer een PNG handmatig of dagelijks op een gekozen tijd. Schermtijdgeschiedenis wordt gebruikt als deze is ingeschakeld en beschikbaar. Kies een aparte exportmap onder Instellingen → Opslaglocatie. Je kunt ook echte accountquota en de tijd van de meting opnemen. Automatische export wordt op het gekozen tijdstip gepland en hergebruikt bestaande systeemmetingen.",
        detail: '8 sjablonen · Inhoud kiezen · Voorvertoning en geplande PNG-export',
      },
      userCare: {
        title: 'Herinneringen tijdens het werk',
        description: 'Stel een interval in voor pauzes, water, beweging en rust voor de ogen. Berichten verschillen per onderwerp en tijdstip. Natuurlijke pauzes, vergrendelen en sluimerstand resetten de tijdmeting. Voltooide focus en notitiehandelingen kunnen korte feedback tonen. In Instellingen aan of uit te zetten.',
        detail: 'Instelbaar interval · Berichten per tijdstip · Willekeurige emoji en kaomoji',
      },
      contextNotes: {
        title: 'Notities op de juiste plek',
        description: 'Bewaar een bewerkbare notitie voor een webpagina, appvenster of bureaublad en zie die bij terugkeer. Voeg een vensterafbeelding toe, beheer notities op de plank en stel herhalingen van één uur tot drie dagen in, of zet ze uit.',
        detail: 'Plaatsgebonden notities · Vensterafbeeldingen · Terugkerende herinneringen',
      },
      recording: {
        title: 'Opnemen en bewerken in de studio',
        description: "Neem scherm, venster of gebied op, bewerk sporen, ondertitels en portret-/stemeffecten en exporteer. Met HDR op geschikte apparaten en media-import van de plank. Bij opnamen van het scherm of een deel ervan kun je ook het Dynamic Island opnemen. Deze optie staat standaard uit en geldt niet voor opnamen van één venster. De teleprompter op de opnamebalk blijft op de voorgrond en komt standaard niet in beeld in de opname.",
        detail: 'Portret- en stemeffecten · Gekleurde cursorsporen · Meersporenweergave en export',
      },
      permissions: {
        title: 'Systeemtoestemmingen op één plek',
        description: "Bekijk status in Instellingen → Toestemmingen, start ondersteunde aanvragen of open de juiste systeempagina. De status van machtigingen wordt vernieuwd nadat toegang is verleend. Een sleephulp helpt bij machtigingen waarvoor de app moet worden toegevoegd. De ring onder Instellingen → Toestemmingen toont het aantal verleende toestemmingen ten opzichte van het totaal.",
        detail: "Toestemmingsstatus · Aanvragen en links",
      },
      imageTools: {
        title: 'Afbeeldingstools',
        description: 'Negen lokale tools in Instellingen: comprimeren; PNG, JPEG, WebP, AVIF en JPEG XL omzetten; schalen en bijsnijden; het kleinste formaat vergelijken; draaien en spiegelen; watermerken; mozaïek en vervaging; tekst en tabellen herkennen; achtergronden verwijderen. Exporteer batches of ZIP-bestanden, met een eigen map in Instellingen → Opslaglocatie. Plaats een tekst- of afbeeldingswatermerk één keer of herhaald over de hele pagina, met instelbare kleur (alleen tekst), positie (eenmalige plaatsing), grootte, dekking, draaihoek en tussenruimte (herhaling).',
        detail: '9 lokale tools · Vijf formaten · Batch- en ZIP-export · Animaties per bewerking',
      },
      audioTools: {
        title: 'Audiogereedschap',
        description: '27 lokale bewerkingen in Instellingen, zoals omzetten, comprimeren, knippen, splitsen, samenvoegen en mixen, audio uit video halen, LUFS-normalisatie, fades, snelheid en toonhoogte, ruis en stilte verwijderen, EQ, dynamiek, kanalen en tags. Vereist FFmpeg en ffprobe; kies een bestand of map voor de export.',
        detail: '27 lokale bewerkingen · Bewerken en mixen · FFmpeg en ffprobe · Animaties per bewerking',
      },
      pdf: {
        title: 'PDF-tools',
        description: "Beschikbaar in Instellingen. 13 bewerkingen op je Mac: samenvoegen, splitsen, draaien, bijsnijden, afbeeldingen en Office-bestanden converteren, renderen, tekst exporteren, watermerken en paginanummers toevoegen, versleutelen, wachtwoord verwijderen en metadata bewerken. Tekst en afbeeldingen delen één watermerkpagina voor enkele plaatsing of herhaling over de hele pagina, met instelbare kleur (alleen tekst), positie (eenmalige plaatsing), grootte, dekking, draaihoek en tussenruimte (herhaling). De documenttekst blijft selecteerbaar. Export met een watermerk behoudt de doelpagina, positie en zoom van interne PDF-links.",
        detail: '13 lokale tools · Samenvoegen in eigen volgorde · Niets verlaat je Mac · Animaties per bewerking',
      },

      windowPreviews: {
        title: 'Bekijk een venster, wissel met een klik',
        description:
          'Bekijk vensters vanuit het Dock of met Command-Tab en klik op een kaart om dat venster te activeren. Vensters blijven van oud (links) naar nieuw (rechts) gerangschikt, en aanwijzen van een Dock-voorbeeldkaart toont het venster tijdelijk op het scherm voordat je klikt. Nieuwe configuraties schakelen dit in; beheer de functie en toestemming in Instellingen. Gesloten en dubbele vensters worden weggefilterd; Dock-voorbeelden blijven verborgen zolang contextmenu’s open zijn.',
        detail: 'Dock en Command-Tab · Klik om te wisselen · Instelbaar',
      },
      capture: {
        title: 'Schermafbeeldingen, scrollcaptures en vastzetten',
        description: 'Met Slimme gebiedsselectie volgen Rechthoek en Markeerstift tekst en links over meerdere regels. De hoekradius van Rechthoek is instelbaar. ' +
          'Maak, zet vast of voeg scrollende schermafbeeldingen samen met eigen sneltoetsen. Markeer gebieden, haal afbeeldingsdelen eruit, rond hoeken af en behoud annotaties bij export. Herken en kopieer tekst, vertaal en kopieer het resultaat of exporteer herkende tabellen als .xlsx. Bewaar afbeeldingen op de plank. Instellingen controleren conflicten met spraak en snelle acties. Het opslagvenster opent in de screenshotmap onder Instellingen → Opslaglocatie. Vastgezette afbeeldingen blijven bij nieuwe captures staan. Gebruik langzaam automatisch scrollen voor lange schermafbeeldingen; ondersteunde apparaten kunnen HDR vastleggen. Het uitlijnen op vensters omvat ook het instellingenvenster. Vastgezette afbeeldingen schalen mee met hun kader wanneer je zoomt via de werkbalk of het trackpad, of aan een hoek sleept. ‘Bewaarde schermafbeeldingen bewerkbaar houden’ staat standaard aan. Kies ‘Verder bewerken’ op de kaart van de schermafbeelding op de plank. ‘Bewerkingen toepassen’ werkt hetzelfde item bij en laat de editor open. Start na het vastzetten van een afbeelding een nieuwe schermafbeelding en beweeg de aanwijzer over de vastgezette afbeelding om de selectie op het venster te laten aansluiten. Slim afschermen vindt de geselecteerde gevoelige tekst lokaal op deze Mac en bedekt die met vervaging of mozaïek. Pas de sterkte aan; vervaging start op gemiddeld. Mozaïek vervangt het bedekte gebied door ondoorzichtige synthetische blokken zonder originele pixels te bemonsteren.',
        detail: 'Markeren en extraheren · Herkennen, vertalen en kopiëren · Ronde hoeken en .xlsx',
      },
      voice: {
        title: 'Spraakinvoer en opschonen',
        description:
'Schakel met een toets of houd die ingedrukt om te praten via de spraakherkenning van het systeem, met vakwoordenlijsten en eigen trefwoorden. Gebruik desgewenst Ollama, LM Studio of een extern model om de transcriptie met behoud van betekenis te corrigeren en expliciet opgesomde punten op te maken. Instellingen → Systeemmonitor en opschonen kan audio ouder dan 7, 15 of 30 dagen verwijderen en transcripties bewaren; automatisch opschonen staat standaard uit. De optionele officiële plug-in ‘LipSense’ (dev.zisla.lip-reading, standaard uit) biedt afzonderlijke downloads van lokale lipleesmodellen voor Engels en Mandarijn en ontlaadt het inactieve model automatisch. Stel de sneltoets en opnamemodus in via Instellingen → Spraakinvoer. Schakel LipSense eenmalig in via Instellingen → Plugins. De pagina Spraakinvoer toont de combinatiestatus en modelbediening. Systeemspraakherkenning ondersteunt Chinees en Engels. LipSense biedt modellen voor liplezen in beide talen. Het Chinese model is ongeveer 1,1 GB groot en mag alleen voor niet-commercieel onderzoek worden gebruikt. Voor het lipleesmodel en de woordenlijst probeert zisla eerst ModelScope als de Mac-regio op het Chinese vasteland staat, en anders Hugging Face. Mislukt de download, dan probeert zisla de andere bron. Download het model via Instellingen → Spraakinvoer. De download gaat door als je de instellingen sluit. Volg de voortgang op een aparte kaart op het tabblad Start van het Dynamic Island. Kies bij Instellingen → Spraakinvoer een herkenningstaal of volg het systeem. Download elk lipleesmodel afzonderlijk. Zodra het passende model is geïnstalleerd en cameratoegang is verleend, combineert LipSense audio en liplezen in globale spraakinvoer, Glider en Luma / Orbit. Instellingen voor Spraakinvoer bieden ook een standaardmodus en optionele sneltoetsen voor gecombineerd, alleen spraak en alleen liplezen. De Mandarin-gewichten zijn uitsluitend bestemd voor niet-commercieel onderzoek.',
        detail: 'Twee opnamemodi · Woordenlijsten en trefwoorden · Optionele modelbewerking',
      },
      media: {
        title: 'Media en omgevingsgeluiden',
        description:
          'Bedien wat er speelt bovenaan het eiland of kies een omgevingsgeluid van macOS. Het kan stoppen wanneer het scherm vergrendelt, de schermbeveiliging start of het scherm slaapt. Kies een golfvorm of hoesgloed; de afspeelvoortgang staat ook in compacte en zwevende weergaven. Bekijk alle artiesten van het nummer en lees de songtekst mee op de maat van de muziek. In ingeklapte weergave valt de detailmodus automatisch terug op de compacte modus zonder gesynchroniseerde songtekst of bij video. Als globale MediaRemote-metadata ontbreken of naar een andere app verwijzen, bevraagt zisla de actieve audio-app op bundel-ID om de titel van de afgespeelde inhoud te tonen voordat naar de appnaam wordt teruggevallen.',
        detail: 'Afspeelbediening · Gesynchroniseerde songteksten · Automatisch stoppen',
      },
      browserDownloads: {
        title: 'Voortgang van browserdownloads',
        description:
          'Herkent downloads in Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera en Arc en toont bron en live voortgang bovenaan. De voortgang toont de echte doelbestandsnaam wanneer de browser die beschikbaar stelt. Een .crdownload-bestand in de tijdelijke systeemmap is op zichzelf geen reden om een downloadkaart te tonen. De .part-bestanden van opdrachtregelprogramma’s maken geen browserdownloadkaarten. Als het tijdelijke bestand verdwijnt, wordt de kaart na ongeveer 0,5 seconde verborgen. Een later bevestigde geslaagde overdracht biedt nog steeds Map openen.',
        detail: '8 browsers · Bronherkenning · Melding bij voltooiing',
      },
      copyAssistant: {
        title: 'Snelle acties en volgende stappen',
        description:
          "Na inschakelen worden gekopieerde tekst, links, bestanden of afbeeldingen in een aparte balk getoond, met opties om te openen, in Finder te tonen, te zoeken, vertalen, berekenen of opslaan — alleen na jouw bevestiging. Open de bestandsmap via snelle acties na een browserdownload of AirDrop-overdracht. Ondersteunt standaard en zelfgekozen Chrome-downloadmappen, met een aparte schakelaar naast de downloadvoortgang. IP-adressen hebben aparte acties voor opzoeken en links openen. Conversies herkennen kleine munteenheden; de catalogus bevat Emoji 18.0. Opgeslagen tekst en afbeeldingen gebruiken de aparte map voor snelle acties onder Instellingen → Opslaglocatie. Als een app niet opent, kunnen Snelle acties de integriteit, handtekening en het macOS-beveiligingsbeleid controleren. Na geslaagde controles kunnen ze quarantainekenmerken verwijderen en de app openen. Wijzig de actievolgorde per herkend type in Instellingen → Snelle acties. Bedragen ondersteunen regionale valutasymbolen en valutacodes met een voorvoegsel. Commandodetectie ondersteunt here-documenten. Kies Yuanbao Zoeken of een andere zoekmachine in Instellingen → Snelle acties → Zoekmachine. Ze kunnen ook gekopieerde trefwoorden opzoeken in Snelle notities en de klembordgeschiedenis (zonder exacte zelfmatches) volgens de Overeenkomstprioriteit (Eerst Snelle notities of Eerst klembord) in Instellingen → Snelle acties, en de gevonden tekst kopiëren om zelf te plakken. “Melden wanneer macOS een app niet kan openen” staat standaard aan en vereist toestemming voor Toegankelijkheid. Met een bewuste actie voer je gekopieerde shellopdrachten uit in Terminal of iTerm, of stil op de achtergrond.",
        detail: 'Lokale herkenning · Notitie- & klembordmatch · Command+N standaard',
      },
      aiManagement: {
        title: 'AI-CLI- en Skills-beheer',
        description:
          "Detecteer, installeer, werk AI-CLI’s bij en verwijder ze via Instellingen, en bekijk en beheer lokale Skills zodat je minder tussen terminals hoeft te wisselen. Kies automatische updates voor geïnstalleerde CLI’s met ondersteuning voor versiecontroles en synchroniseer Skills via symbolische koppelingen of kopieën.",
        detail: 'Detecteren en installeren · Bijwerken en verwijderen · Lokale Skills',
      },
      pet: {
        title: 'Huisdier in het eiland',
        description: 'De huisdieren blijven zichtbaar in een raster met 6 kolommen, met geïmporteerde dieren vooraan en verticaal scrollen binnen een gebied van 300 punten hoog. Importeer dieren bovenaan dit gebied en verwijder geïmporteerde dieren via hun kaarten. Kies uit de uitgebreide dieren- en personagecatalogus of importeer een ondersteunde afbeelding, animatie of video met een eigen naam. Bekijk de huisdieren vooraf en houd er één, of laat zisla om middernacht lokale tijd of met een eigen interval een dier uit je selectie loten. Plaats het dier aan een kant van het eiland en verwijder geïmporteerde dieren in Instellingen. Animaties tot 30 seconden en bestanden tot 100 MB. Als je het eiland op één scherm uitklapt, blijven de huisdieren op de andere schermen op hun plek. Bekijk een voorbeeld van het eerste frame voordat je een huisdier importeert. Geselecteerde kaarten gebruiken hetzelfde neutrale Liquid Glass als de weergave-instellingen. De interne schuifbalk blijft zichtbaar en de boven- en onderrand gebruiken dezelfde vervagings- en schaaleffecten als de instellingenpagina. Bij willekeurig wisselen staat Wisselinterval direct onder Huisdiermodus, gevolgd door de zijdekiezer. Bij willekeurig wisselen wordt Selecteer alles gewijzigd in Deselecteer alles zodra alle dieren zijn geselecteerd. Een lege selectie verbergt het huisdier totdat je er weer een selecteert.',
        detail: 'Voorvertoning en willekeurig wisselen · Afbeeldingen en video importeren · Eigen dieren verwijderen',
      },
      lockScreen: {
        title: 'Informatie op het vergrendelscherm',
        description:
          "Toon optioneel datum, status en huidige media op het macOS-vergrendelscherm.",
        detail: "Opt-in · Neemt geen focus",
      },
      agentChat: {
        title: "Luma · Agent-chat",
        description: "Officiële plug-in, standaard uit. Schakel in via Instellingen → Plug-ins en open via de Luma-pagina in het Dynamic Island of het Commandopalet. Hulpmiddelen worden automatisch ingeschakeld met een uitklapbare tijdlijn voor invoer en resultaten; als een taak desktopbediening nodig heeft, roept `operate_mac` Glider automatisch aan zodra deze is ingeschakeld en ingesteld, volgens de machtigingen van de chat en stel per chat denkinspanning (of uit), contextvenster en 3 machtigingsniveaus in (Elke keer vragen / Automatisch goedkeuren / Volledige toegang). Klik rechts om te hernoemen, te groeperen op Finder-mappad of te archiveren; herstel of verwijder onder ‘Gearchiveerde chats’. Volledig gebouwd op eigen Swift HTTP, met lokale modellen, 4 externe protocollen (OpenAI-compatibel, OpenAI Responses, Anthropic-compatibel, Gemini-compatibel) en een Magpie-achtige editor (protocoldetectie, testmodel, test per model, multimodellijst, eigen/opgehaald pictogram, API-sleutel tonen/verbergen, gedetecteerde contextvensters), plus lokale gateways CC Switch (15721) en magpie (3425) zonder inloggegevens te kopiëren. Automatiseringen (geplande taken) zijn bereikbaar via de Luma-zijbalk: eenmalig, interval (elke N minuten), dagelijks en wekelijks, met model, machtigingsmodus en aan/uit-schakelaar per taak, ‘Nu uitvoeren’ en een eigen chatgeschiedenis (opgeslagen in `Luma/sessions.sqlite`). Selecteer berichttekst om erop te reageren of een antwoord te schrijven. Vertak vanaf een beurt en plak of voeg afbeeldingen en bestanden toe. De sneltoets voor een nieuwe chat (standaard ⌃⇧N) vouwt het Dynamic Island uit en opent de nieuwe chat in Luma. Kies het model onder het invoerveld. Gebruik de + links voor bijlagen, App-snapshot en Snapshot kiezen (vastklikkiezer in Glider-stijl), en dicteer met de microfoon naast de verzendknop (⌘D). Standaardsneltoetsen voor App-snapshot: druk drie keer op U voor Luma en drie keer op R voor Orbit. Neem ze opnieuw op in de instellingen van Luma of Orbit (een enkele gewone toets werkt met drie keer tikken, een enkele modificatietoets met dubbeltikken en een toetscombinatie direct bij indrukken; sneltoetsen met één toets vereisen Invoercontrole en ingedrukte toetsen worden nog steeds in de voorste app getypt). Vastleggen vereist Schermopname en Toegankelijkheidstekst vereist Toegankelijkheid. Het veld groeit van 1 tot 5 regels. Daarna kun je erin scrollen. Bevat een live denk- en uitvoertijdlijn in nanobot-stijl (streaming redenering, verticale rail, duur per stap en uitvouwbare Markdown-denk- en tool-invoer/uitvoerkaarten in SQLite).",
        detail: "Chats en archieven worden op deze Mac bewaard.",
      },
      orbit: {
        title: "Orbit · Bureaubladassistenten (voorlopige naam)",
        description: "Officiële extensie, standaard uit. Schakel in via Instellingen → Extensies en open Orbit in de Dynamic Island om bots aan te maken met officiële (offline official.json) of externe (third-party.json) profielen. Elke bot houdt één langlopend gesprek, bewerkbaar ‘Langetermijngeheugen’ (ook bij te werken via `update_memory`) en een ingebouwde of eigen afbeelding-/GIF-avatar (animeert tijdens werk, met zijbalkgroepen (zonder archief; met eigen Orbit-instellingenpagina voor de App-snapshot-sneltoets, bot-aanmaak/-beheer/-delegatie, gedeelde vaardigheden, dupliceren/verbergen, @ en ⌘K), respecteert Verminder beweging), met spraak, vergadernotities, bijlagen, App-snapshot / Snapshot kiezen (vastklikkiezer in Glider-stijl; standaard: drie keer drukken op U voor Luma en op R voor Orbit; instelbaar in de instellingen van Luma of Orbit, waarbij een enkele gewone toets met drie keer tikken werkt en een enkele modificatietoets met dubbeltikken met Invoercontrole terwijl toetsen nog steeds in de voorste app worden getypt, en een combinatie direct bij indrukken werkt; Schermopname en Toegankelijkheid zijn vereist) en geplande taken. Lokaal opgeslagen in SQLite onder Orbit/bots.sqlite, gescheiden van Luma. Elke bot biedt denkniveau, contextvenster en 3 machtigingsmodi en roept automatisch `operate_mac` aan via Glider als die aanstaat en is ingesteld, of via ingebouwde Computer Use als Glider uitstaat. Het geheugen gebruikt nu 3 lagen (Bot-geheugen, gedeeld geheugen en daglogboek) met `manage_memory`, autogeheugen, ontdubbeling, 30 dagen bewaring, verwijzingen met één klik vergeten en privémodus.",
        detail: "Beheer bots, langetermijngeheugen, GIF-avatars, spraak en geplande taken in de Dynamic Island.",
      },
      localPlugins: {
        title: "Plug-incatalogus",
        description: "Zoek op de pagina Instellingen → Plug-ins naar officiële links en links van derden op naam, ID of URL. Importeer een map of ZIP-bestand. Kies Uitproberen om het bericht uit het manifest te lezen of Verwijder om de lokale registratie te wissen. Schakel op dezelfde pagina de officiële plug-in Glider (voorlopige naam, standaard uit) in om je Mac met spraak of tekst te begeleiden of bedienen via een beeldgeschikt model. Het model ontvangt alleen een afbeelding van het doelvenster. Gevoelige acties wachten op bevestiging. Gebruik standaard ⌃⇧A voor spraak, ⌃⇧B voor tekst en ⌃⇧C om een doel te selecteren. Het invoerveld staat in het midden onder het Dynamic Island. Het invoerveld voorspelt je volgende actie op basis van lokale context en geschiedenis; druk op Tab om in te vullen. Op een Mac met Apple silicon en macOS 27 of nieuwer download je Qwen3-VL 2B via Instellingen → Glider. Op het tabblad Start van het Dynamic Island heeft elke download een eigen voortgangskaart. Glider opent de opgegeven app en controleert voor elke stap het beeld en de toegankelijke bedieningselementen van het doelvenster. Bekijk de status van Glider onder AI-info → Taak uitvoeren. Esc sluit Glider en stopt de taak alleen wanneer het Glider-paneel toetsenbordfocus heeft. Ingeschakelde plug-ins met instellingen verschijnen in een groep Plug-ins onder Overig. Kies bij ‘Actiegoedkeuring’ voor ‘Slimme goedkeuring’ (standaard) of ‘Direct uitvoeren’. ‘Actiecursor tonen’ (`showCursor`) staat standaard aan en toont het doel. De aanwijzing blijft buiten schermafbeeldingen en verdwijnt bij stoppen, Esc of beveiligde invoer. In ondersteunde apps kan Glider op de achtergrond werken. Glider stuurt invoer alleen naar het gecontroleerde doel zonder je muisaanwijzer te verplaatsen. Als Glider het doel niet kan verifiëren, stopt de actie. Klik in de instellingen van Glider op ‘Skill importeren’ en kies een bestand (`.md`/`.markdown`/`.txt`) of map. Je kunt elke skill apart in- of uitschakelen of verwijderen. Geef in de optionele YAML-kop onder `apps` appnamen of bundel-ID’s op. Laat dit veld leeg voor alle apps. Skills geven alleen tips. De regels voor veiligheid, privacy en bevestiging blijven gelden. Spraakopdrachten wachten na een korte pauze tot de definitieve transcriptie klaar is voordat ze worden verzonden, en blijven na afloop luisteren naar de volgende opdracht totdat je Glider stopt of sluit. Selecteer een doel en typ ‘click here 10 times’ of ‘keep clicking here’. Geef tijdens het klikken een nieuwe opdracht of gebruik ‘pause’, ‘resume’ of ‘stop’. Als je met je stem begint, blijft Glider tijdens het klikken luisteren. Klik op de microfoon om te stoppen met luisteren. Plug-ins van derden met een link naar een GitHub-, Gitee-, GitLab-, Codeberg-, Bitbucket- of GitCode-repository tonen naast hun acties een Star-knop die de repositorylink opent. Voeg in de instellingen van Glider .app-bundels toe onder ‘Geblokkeerde apps’ om te voorkomen dat Glider ze vastlegt, opent of bedient (hoofdletterongevoelige vergelijking op bundel-ID).",
        detail: "Broncode · Licenties · Lokaal importeren",
      },
      recommendedTools: {
        title: 'Aanbevolen apps',
        description:
          'Ontdek OpenScreen voor schermopnamen en videobewerking, DockDoor voor venstervoorbeelden en appwisseling, Zshell als native macOS-terminalwerkruimte, CC Switch voor AI-coderingconfiguratie en proxybeheer, en Magpie voor aggregatie van AI-accounts en lokale routing. Deze apps van derden worden afzonderlijk geïnstalleerd.',
        detail: 'Ontdek bureaubladtools · Apps van derden · Aparte installatie',
      },
      commandPalette: {
        title: 'Opdrachtenpalet',
        description:
          "Zoek met het toetsenbord naar eilandmodules, schakelaars, instellingen en hulpmiddelen om direct een bestemming te openen of een schakelaar om te zetten. Ondersteunt zoeken in elke beschikbare taal én Chinees pinyin en beginletters. Schakel Apple Opdrachten onder Overig in om bestaande opdrachten op deze Mac uit te voeren, of stuur een prompt naar een geïmporteerd aanmeldprofiel van een AI-CLI en lees het antwoord in het palet. Het Opdrachtenpalet is standaard ingeschakeld. De hoofdschakelaar staat onder Instellingen → Functies → Venster. Stel de toetscombinatie en Apple Opdrachten in via Instellingen → Info → Overig, de laatste pagina in de groep Info. Opgeslagen keuzes en toetscombinaties blijven behouden. Opent standaard met ⇧⌘S of een eigen globale toetscombinatie. Het palet volgt de eilandinstelling voor mat glas of Liquid Glass, met een zwarte bovenkant en een doorschijnende onderkant.",
        detail: 'Meertalig en pinyin zoeken · Apple Opdrachten en AI-CLI · Standaard ⇧⌘S',
      },
    },
  },
  ai: {
    eyebrow: "AI-WORKFLOW",
    title: "Volg AI-taken, <span>gebruik en quota.</span>",
    lede:
      "Bekijk taken per app, modelgebruik per datum en resterende accountquota.",
    summaryMono: "TAKEN / GEBRUIK / QUOTA",
    summaryLede: "AI-taken, gebruik en quota op één plek.",
    toolsHeading: 'Ondersteunde AI-tools',
    toolsLede: "Detecteert taken van ondersteunde CLI’s, desktopapps en IDE’s.",
    toolsAriaLabel: 'Ondersteunde AI-tools',
    boundariesHeading: "Privacy",
    privacyPoints: [
      "Taakstatus en gebruik blijven op je Mac",
      "Prompts en antwoorden worden niet gelezen",
      "Gesprekken worden niet geüpload",
    ],
    bridgeHeading: 'Verbind je eigen taken',
    bridgeLede: "Gebruik zislactl om scripts en bouwtaken in de statusbalk te tonen.",
    zislactlTaskTitle: 'Build en release',
  },
  flow: {
    eyebrow: 'INTERACTIERITME',
    title: 'Ga omhoog, <span>kijk en laat los.</span>',
    lede: 'Het neemt nooit de focus over en klapt weer in zodra je klaar bent met kijken.',
    ariaLabel: 'Interactieritme bovenaan',
    summaryMono: 'STATUSBALK / 3 STAPPEN',
    summaryLede: 'Klapt uit wanneer je haar nodig hebt en in wanneer je klaar bent.',
    summaryNote: 'Wordt door de cursorpositie geactiveerd, neemt geen ruimte in als ze leeg is en steelt nooit de focus.',
    steps: {
      trigger: { phase: 'Activeren', title: 'Beweeg naar het midden bovenaan', desc: "Werkt op schermen met een notch en externe schermen." },
      review: { phase: 'Bekijken', title: 'Bekijk de huidige status', desc: 'Media, bestanden, AI, agenda en systeemtools staan op één plek.' },
      dismiss: { phase: 'Sluiten', title: 'Ga terug naar je werk', desc: 'Beweeg de cursor weg en het eiland klapt in; uitklappen activeert de app niet en neemt geen focus.' },
    },
  },
  help: {
    "title": "Begin met zisla",
    "lede": "Kies een taak en volg toegang, stappen, rechten en opslaglocatie. Deze functies weerspiegelen de huidige broncode, inclusief nog niet uitgebrachte ontwikkelingen. Raadpleeg de uitgaveopmerkingen van je geïnstalleerde versie voor de beschikbaarheid.",
    "labels": {
      "entry": "Toegang",
      "shortcuts": "Sneltoetsen",
      "permissions": "Rechten",
      "output": "Resultaat en opslag"
    },
    "guides": {
      "command-palette": {
        "title": "Opdrachtenpalet",
        "summary": "Zoek met het toetsenbord naar eilandmodules, schakelaars, instellingen en hulpmiddelen.",
        "entry": "Het Opdrachtenpalet is standaard ingeschakeld. De hoofdschakelaar staat onder Instellingen → Functies → Venster. Stel de toetscombinatie en Apple Opdrachten in via Instellingen → Info → Overig, de laatste pagina in de groep Info. Opgeslagen keuzes en toetscombinaties blijven behouden.",
        "steps": [
          "Open het palet en typ een naam of een deel ervan. Kies een resultaat om de bestemming te openen of de schakelaar om te zetten. Zoek in elke ondersteunde taal of gebruik Chinees pinyin, zoals baochiliangping, bao chi liang ping of de beginletters bclp. Klik op × om de zoekopdracht te wissen en de volledige lijst te tonen. De knop × blijft zichtbaar wanneer de zoekopdracht leeg is. Na het wissen blijft de focus in het zoekveld.",
          "Het palet volgt de eilandinstelling voor mat glas of Liquid Glass, met een zwarte bovenkant en een doorschijnende onderkant. Gebruik de schermafbeeldingstoets van Zisla en sleep een kader rond het geopende palet om het vast te leggen.",
          "Schakel onder Instellingen → Info → Overig Apple Opdrachten in om bestaande opdrachten op deze Mac te tonen. Selecteer een opdracht om die uit te voeren.",
          "Kies een geïmporteerd aanmeldprofiel van een AI-CLI, voer een prompt in en kies Uitvoeren. De CLI moet beschikbaar zijn en de weergave van AI-voortgang en -gebruik moet aanstaan."
        ],
        "shortcuts": "Gebruik standaard ⇧⌘S of leg een andere globale toetscombinatie vast, zoals ⌘K. Druk opnieuw op deze toetscombinatie of druk op Esc om het opdrachtenpalet te sluiten. Gebruik ↑ en ↓ om te bladeren en Return om te kiezen.",
        "permissions": "Apple Opdrachten en de ingestelde AI-CLI gebruiken hun eigen machtigingen en aanmeldvereisten.",
        "output": "macOS voert de gekozen opdracht uit. Antwoorden van de CLI verschijnen in het palet."
      },
      "clipboard": {
        "title": "Gebruik gekopieerde inhoud opnieuw",
        "summary": "Zoek een item of kies een actie na het kopiëren.",
        "entry": "Eiland → Klembord; Instellingen → Snelle acties.",
        "steps": [
          "Schakel geschiedenis of snelle acties in en kopieer een voorbeeldtekst of link.",
          "Open het klembord, filter of zoek en dubbelklik op de inhoud van een item om deze te kopiëren. Bij het laden van meer geschiedenis ligt de schuifbalk over de lijst zonder een lege kolom te reserveren. Bij een paginawisseling gaat de lijst terug naar boven. Een verwijderde vermelding vervaagt; met Verminder beweging verdwijnt deze direct.",
          "Kopieer een voorbeeldafbeelding met leesbare tekst, wacht op lokale herkenning op de achtergrond en zoek een woord uit de afbeelding om het origineel terug te vinden.",
          "Klik met rechts op de afbeelding om tekst te herkennen of te kopiëren; je kunt lopende herkenning annuleren. Herkenning op de achtergrond kopieert tekst niet automatisch.",
          "Plak in de doelapp; kies bij een nieuwe kopie de volgende actie in het actievenster.",
          "Kies de zoekmachine bij Instellingen → Snelle acties → Zoekmachine. Als in macOS het vasteland van China als regio is ingesteld, is Yuanbao Zoeken de standaard. In andere regio’s is dat Google. Bij een update blijft je opgeslagen keuze behouden.",
          "Schakel in Instellingen → Snelle acties ‘Snelle notities- en klembordovereenkomst’ in en kies de Overeenkomstprioriteit (Eerst Snelle notities of Eerst klembord). Kopieer een trefwoord om de eerste treffer te zien (zonder identieke tekst); bevestigen kopieert het resultaat naar het klembord om handmatig te plakken.",
          "Kies na het kopiëren van een shellopdracht “Op voorgrond uitvoeren” voor Terminal of iTerm, of “Op achtergrond uitvoeren” voor stille uitvoering. Alleen kopiëren voert niets uit. Uitvoering op de voorgrond kan toestemming voor Automatisering vragen."
        ],
        "shortcuts": "Command+1…9 en Command+0 volgen de actievolgorde. Nieuwe instellingen voegen Command+N toe voor de eerste actie; Command+Delete sluit. Opgeslagen of gewiste toetsen blijven behouden.",
        "permissions": "Geschiedenis en herkenning zijn lokaal. Modificatietoets/muis vereist Invoercontrole; de optionele kopieerbeweging Toegankelijkheid. Vertaling gebruikt de gekozen dienst.",
        "output": "Geschiedenis in lokale appgegevens. Tekst/afbeelding opslaan gebruikt Instellingen → Opslaglocatie → Snelle acties; nieuw standaardpad: ~/Downloads/quick."
      },
      "clipboard-paste-queue": {
        "title": "Op volgorde plakken",
        "summary": "Verzamel tekst, afbeeldingen en bestanden, inclusief duplicaten, en plak ze één voor één in kopieervolgorde. Op volgorde plakken staat standaard uit. Na het verzamelen en telkens als je iets plakt, toont het Dynamic Island een voorvertoning van het volgende item en het aantal resterende items.",
        "entry": "Schakel Op volgorde plakken in via Instellingen → Functies → Media en bestanden. Pas de sneltoetsen aan via Instellingen → Info → Overig.",
        "steps": [
          "Druk één keer op de sneltoets ‘Verzamelen starten of stoppen’ of kies ‘Verzamelen starten’ via het zisla-symbool in de menubalk.",
          "Kopieer de items in de gewenste volgorde en druk daarna nogmaals op dezelfde sneltoets of rond het verzamelen af via de menubalk. Het Dynamic Island meldt het begin en einde van het verzamelen en elke toevoeging aan de wachtrij.",
          "Focus een bestemming die plakken ondersteunt en kies per item ‘Volgend item plakken’ in de menubalk of druk eenmaal op de sneltoets. Gebruik de menubalk of je sneltoets voor ‘Wachtrij wissen’ om resterende items te wissen."
        ],
        "shortcuts": "De standaardsneltoetsen zijn ⌃⇧⌘D voor ‘Verzamelen starten of stoppen’, ⌃⇧⌘P voor ‘Volgend item plakken’ en ⌃⇧⌘R voor ‘Wachtrij wissen’. Elke sneltoets vereist Control, Shift, Command en een vrije letter en kan op elk moment worden gewist. Ongeldige, conflicterende of niet-beschikbare sneltoetsen worden automatisch gewist en gemeld in de Dynamic Island. Command+V blijft de systeemsneltoets voor plakken.",
        "permissions": "Plakken vereist macOS-toegang tot Toegankelijkheid. Command+V plakt in het huidige invoerveld, ook in wachtwoordvelden en aangepaste editors. Bij het verzamelen worden bronapps die zijn uitgesloten in Snelle acties en als privé of tijdelijk gemarkeerde kopieën overgeslagen.",
        "output": "Snelle acties voor gekopieerde inhoud pauzeren tijdens het verzamelen en worden hervat wanneer je na afloop opnieuw kopieert. De wachtrij staat in het geheugen en wordt geleegd als je de functie uitzet. Wijzigt het doel of klembord vóór verzending, of mislukt verzending, dan blijft het item beschikbaar. Een nieuwere kopie krijgt voorrang. Tussen klembordcontroles overschreven kopieën kunnen niet worden hersteld."
      },
      "capture": {
        "title": "Leg het scherm vast en bewerk het",
        "summary": "Bewerk een schermafbeelding of opname en exporteer het resultaat.",
        "entry": "Menubalk → Schermafbeelding/Opname; Instellingen → Opname → Studio.",
        "steps": [
          "Leg een gebied of venster vast; bewerk, kopieer, bewaar of zet het op de plank. Pijlen gebruiken standaard de stijl ‘Taps’. De stijlkiezer toont ‘Taps’ links en ‘Lijn’ rechts. Resultaten van tekstherkenning houden ruimte onder het pictogram en aan beide kanten, en laten lange regels doorlopen op een nieuwe regel. Het venster heeft een maximale hoogte; langere resultaten kunnen daarin verticaal worden gescrold. Kopiëren behoudt de volledige tekst. Het resultaatpictogram heeft afgeronde hoeken. De scrollranden van tekstherkenningsresultaten en instellingen vervagen geleidelijk; aan het begin of einde is de eerste of laatste regel weer scherp leesbaar. Maillijsten, notitielijsten en notitie-editors in het Dynamic Island gebruiken dezelfde zachte scrollranden. De vervaagde tekst vloeit ook geleidelijk over in de achtergrond, zonder zichtbare scheidslijn of harde afsnijding. De overgang in notitie-editors is breder en geldt ook voor de bovenkant van elke Dynamic Island-pagina en beide instellingenpanelen. Vensters met tekstherkenningsresultaten openen in het midden van het bruikbare deel van het huidige scherm. Screenshots uitlijnen op vensters omvat ook het instellingenvenster van zisla.",
          "‘Bewaarde schermafbeeldingen bewerkbaar houden’ staat standaard aan. Kies ‘Verder bewerken’ op de kaart van de schermafbeelding op de plank. ‘Bewerkingen toepassen’ werkt hetzelfde item bij en laat de editor open. Wanneer de optie aanstaat, blijven de oorspronkelijke afbeelding en de annotaties op deze Mac. Verwijder je de afbeelding van de legplank, dan worden beide verwijderd. Kopiëren en exporteren gebruiken de afgewerkte PNG. Als je de optie uitschakelt, worden nieuwe schermafbeeldingen alleen als PNG bewaard. Eerder bewaarde originelen blijven behouden. Gebruik ‘Pipet’ om een kleur te kiezen en de HEX-code te kopiëren. Het Dynamic Island toont ‘Naar het klembord gekopieerd’ nadat je de afbeelding of een kleur hebt gekopieerd.",
          "Kies scherm, venster of gebied en schakel alleen benodigde audio-/camerabronnen in. Schakel “Zisla Dynamic Island opnemen” in via de opname-instellingen of opnamebalk om het eiland mee te nemen in scherm- en gebiedsopnamen.",
          "Open de teleprompter op de opnamebalk en typ of plak je tekst. Sleep de bovenste greep om het venster te verplaatsen en de randen om het formaat te wijzigen. Beweeg de aanwijzer erover om snelheid, lettergrootte, regelafstand en dekking van tekst en achtergrond aan te passen, de tekst te centreren of horizontaal te spiegelen. Standaard wordt het paneel niet opgenomen. Vink vóór de start ‘Teleprompter opnemen’ aan voor deze opname van een scherm of gebied.",
          "Stop, bewerk en bekijk in de studio, en exporteer het gekozen formaat.",
          "Start na het vastzetten van een afbeelding een nieuwe schermafbeelding en beweeg de aanwijzer over de vastgezette afbeelding om de selectie op het venster te laten aansluiten.",
          "Kies in de screenshot- of afbeeldingseditor Rechthoek of Markeerstift. Druk op Control+C om Slimme gebiedsselectie in of uit te schakelen. Wijs tekst, links of rechthoekige gebieden aan die op deze Mac zijn herkend om een voorbeeld te bekijken. Klik op een kandidaat. Sleep van de ene tekstregel naar de andere om de regelafbrekingen te volgen. Zonder tekstselectie kun je zelf een rechthoek tekenen. Bij Rechthoek staat Hoekradius op dezelfde regel als kleur en lijndikte. Standaard blijven de hoeken recht. De vorm blijft behouden bij PNG-export en bewerkbaar bewaren. Na het slim selecteren van tekst kun je de twee grepen aan de uiteinden verslepen om het bereik aan te passen; ze klikken vast op tekstgrenzen. Rechthoeken en ellipsen hebben standaard een rode rand en een transparante vulling. Kies de rand of de vulling en gebruik een vaste kleur, het palet of het pipet. Je kunt de hoekradius ook aanpassen door de greep op de geselecteerde rechthoek te verslepen. Je kunt ellipsen draaien met de draaigreep. Als je een pijl selecteert, toont de lijndiktregelaar de huidige dikte en worden wijzigingen direct toegepast.",
          "Open Vervagen in de werkbalk van de screenshoteditor en kies Slim afschermen. De scan start meteen. Als de scan niets vindt, blijft Slim afschermen geselecteerd en verandert de schermafbeelding niet. Filter de resultaten rechts onder Categorieën. Je kunt elk gebied apart verplaatsen of verwijderen. Selecteer e-mail, telefoonnummer, IP-adres, webadres, betaalpas of toegangssleutel. Kies Vervagen of Mozaïek en stel de sterkte in. De snelle tekstscan draait op deze Mac en alleen wanneer je die start. Tekstherkenning kan inhoud missen; controleer elke markering voordat je deelt. Kopiëren en exporteren gebruiken de bewerkte afbeelding. Als bewaarde screenshots bewerkbaar blijven, blijven de originele afbeelding en annotaties op deze Mac. Mozaïek vervangt het bedekte gebied door ondoorzichtige synthetische blokken zonder originele pixels te bemonsteren."
        ],
        "shortcuts": "Control+1 schermafbeelding; Control+2 lange afbeelding. Control+Shift+1/2/3 nemen scherm/venster/gebied op; Control+Shift+6 opent de studio. Aanpasbaar in instellingen. Wijs tijdens het selecteren van een schermafbeelding een kleur aan en druk op C om de HEX-waarde te kopiëren; de kleuraanduiding toont de sneltoets. Na het kopiëren vervangt ‘Gekopieerd’ de hint kort; daarna verschijnt de hint weer. In de tijdlijn van de studio verwijdert Delete/Forward Delete/Command+Delete de geselecteerde clips; Command+A selecteert alles, Command+C kopieert, Command+X knipt, Command+V plakt, Command+Z maakt ongedaan en Command+Shift+Z voert opnieuw uit. Command+S slaat het project op. Als een tekstveld focus heeft, werken de bewerkingssneltoetsen op de tekst. Command-klik schakelt de selectie van een clip in of uit.",
        "permissions": "Schermopname vereist. Microfoon en camera vereisen hun eigen rechten, ook voor cameravoorbeeld.",
        "output": "Nieuwe paden: ~/Downloads/picture voor beelden, ~/Downloads/video voor opnamen/projecten. Apart instelbaar. Sommige exports vereisen FFmpeg. De MP4-export wordt ook voltooid wanneer de audio eerder eindigt dan de video, met behoud van de volledige bewerkte duur en stille gedeelten."
      },
      "shelf": {
        "title": "Geef bestanden door via de plank",
        "summary": "Houd bestanden klaar zonder originelen te kopiëren.",
        "entry": "Eiland → Plank; sleep naar de bovenste zone.",
        "steps": [
          "Sleep een voorbeeldbestand naar boven of schud tijdens slepen als dat is ingeschakeld.",
          "Open de plank en kies een categorie of benodigde items.",
          "Sleep naar de bestemming, toon in Finder of deel; bewaarde schermafbeeldingen kun je als PNG opslaan.",
          "Selecteer bestanden of mappen en kies ZIP-compressie in het contextmenu; het archief keert terug naar de plank.",
          "Selecteer afbeeldingen op de plank en kies formaat wijzigen of omzetten; voer de afbeeldingstools uit en geslaagde resultaten keren terug naar de plank.",
          "Selecteer afbeeldingen, video of audio en importeer ze in de mediabibliotheek van de opnamestudio; het huidige project en de tijdlijn blijven behouden.",
          "Overdracht via lokaal netwerk staat standaard aan. Je kunt dit uitschakelen via Instellingen → Info → Overig → Legplank. Klik in de overdrachtsbak met rechts op een bestand, map of bewaarde schermafbeelding, of open Acties na het selecteren van meerdere onderdelen. Kies Overdracht via lokaal netwerk en voer een geldigheid van 1 tot 60 minuten in (standaard 10). Klik op Delen starten. Het deelvenster opent in het midden van het scherm onder de aanwijzer en blijft gecentreerd wanneer de inhoud van grootte verandert.",
          "Klik op Link kopiëren om de URL te delen. Scan op een iPhone, Android-apparaat of Windows-pc op hetzelfde vertrouwde lokale netwerk de QR-code. Je kunt ook de gekopieerde link in een browser openen. Klik op Downloaden. Een map of meerdere onderdelen worden als ZIP gedownload.",
          "Je kunt de link tot de vervaltijd opnieuw gebruiken. Als een van de apparaten de verbinding met het lokale netwerk verliest, is de link onbereikbaar. Als beide apparaten voor de vervaltijd opnieuw verbinding maken met hetzelfde netwerk en de Mac hetzelfde adres houdt, kan de link weer werken. Klik op de sluitknop in de titelbalk, druk op Esc of schakel de functie uit om de link in te trekken. Bestanden gaan via onversleuteld HTTP.",
          "Klik op ‘Legplank wissen’ in de werkbalk en bevestig om alle items te verwijderen. De originele bestanden blijven in de Finder staan.",
          "Sleepvoorinstellingen staan standaard aan. Configureer ze via Instellingen → Info → Overig → Legplank. Geef een voorinstelling een naam en kies kopiëren naar een map, verplaatsen naar een map, prullenmand, ZIP, afbeeldingen converteren, afbeeldingen verkleinen, audio converteren of Overdracht via lokaal netwerk. Kies een doelmap voor bewerkingen die bestanden uitvoeren. Sleep bestanden naar de voorinstelling op de plank of in het schudvenster, of selecteer bestanden op de plank en klik op de voorinstelling. Verplaatsen en Prullenmand accepteren alleen bronbestanden. Verplaatsen naar de prullenmand vraagt om bevestiging. Na een geslaagde verplaatsing worden de verwijzingen op de plank verwijderd. Afbeeldingen worden proportioneel verkleind tot de gekozen langste zijde, kleine afbeeldingen behouden hun formaat, en het resultaat wordt als PNG opgeslagen. Audio wordt geconverteerd naar het gekozen formaat, standaard M4A. Overdracht via lokaal netwerk opent het deelvenster. Klik daar op Delen starten om de link te maken. Bestaande doelbestanden blijven behouden en nieuwe bestandsnamen krijgen een nummer. Afbeeldingen converteren en verkleinen vereist libvips uit de afhankelijkheidscomponenten. Audio converteren vereist FFmpeg en ffprobe."
        ],
        "shortcuts": "Sleep met de aanwijzer. Schudden is apart instelbaar; geen vaste sneltoets nodig.",
        "permissions": "Bestandskiezer en beveiligde bladwijzers geven toegang tot gekozen bestanden. Vastleggen vereist Schermopname.",
        "output": "Verwijzingen op de plank en bewaarde schermafbeeldingen worden lokaal opgeslagen. Voorinstellingen bewaren resultaten op de gekozen bestemming. Verplaatsen wijzigt de locatie van het bronbestand en Prullenmand verplaatst de bronbestanden naar de prullenmand. ZIP-bestanden uit het contextmenu en geslaagde resultaten van Afbeeldingshulpmiddelen keren terug naar de plank. Geïmporteerde media worden aan de bibliotheek van het opnameproject toegevoegd."
      },
      "weather": {
        "title": "Het meest volledige beschikbare weer bekijken",
        "summary": "Bekijk weer voor je huidige of opgeslagen locaties en vul ontbrekende gegevens aan.",
        "entry": "Island → Agenda; Instellingen → Weer.",
        "steps": [
          "Schakel Weer in via Instellingen → Functies; zoek en bewaar andere plaatsen bij de weerinstellingen.",
          "Open Agenda of vernieuw het weer. Andere bronnen vullen ontbrekende gegevens aan op basis van het meest volledige resultaat.",
          "Als aanvullende bronnen niet beschikbaar zijn, blijven beschikbare gegevens staan en worden ontbrekende waarden verborgen.",
          "Bekijk de gebruikte bronnen via de links onder de weerlijst; officiële waarschuwingen worden afzonderlijk opgehaald."
        ],
        "shortcuts": "Gebruik de vernieuwknop in Agenda; er is geen vaste algemene sneltoets.",
        "permissions": "De huidige locatie vraagt locatietoegang; handmatig toegevoegde plaatsen niet. Weer en officiële waarschuwingen gebruiken het netwerk.",
        "output": "Weer blijft in het geheugen en opgeslagen plaatsen blijven lokaal. Beschikbare deelgegevens blijven zichtbaar als aanvullen niet lukt; voorspellingen ouder dan een uur worden verborgen."
      },
      "meeting": {
        "title": "Neem deel aan een vergadering en bewaar notities",
        "summary": "Koppel een agendavergadering aan een contextnotitie.",
        "entry": "Eiland → Agenda; schakel agenda en contextnotities in bij Instellingen.",
        "steps": [
          "Maak of open een afspraak met ondersteunde vergaderlink en geldige begin-/eindtijd.",
          "Kies Deelnemen; aftellen verschijnt 10 minuten voor het begin.",
          "Maak, bewaar of koppel een notitie via de afspraak en open die later vanuit agenda of plank."
        ],
        "shortcuts": "Deelnemen en notities zijn knoppen. Houd elders de ingestelde toets vast en schud; standaard is Command.",
        "permissions": "Agendatoegang vereist. Vensternotities kunnen Toegankelijkheid nodig hebben; bijgevoegde beelden vereisen Schermopname.",
        "output": "Vergadernotities staan in lokale plankgegevens. Snelle notities is een aparte functie met Apple Notities."
      },
      "ai": {
        "title": "Verbind AI en controleer tegoeden",
        "summary": "Volg taken, vastgelegd gebruik en accountlimieten.",
        "entry": "Instellingen → AI; eiland → AI-monitor.",
        "steps": [
          "Instellingen → AI → Activiteits- en gebruiksmonitoring toont alleen gedetecteerde agents en leest hun bestaande lokale paden. Elke providerschakelaar regelt het verzamelen van activiteit en tokens; accountquota hebben aparte instellingen. AI-monitoring uitschakelen stopt het achtergrondwerk ervan.",
          "Quotavoorzieningen blijven instelbaar zonder inloggegevens. De providerstatus geeft aan of inloggen of facturering via een gekoppeld account nodig is. Installeer de app of CLI voordat je bewaking inschakelt. Sla website-Cookies op voordat je het bijbehorende tegoed inschakelt. Bewaking en weergave van Antigravity Gemini en Claude/GPT blijven gescheiden. Sla voor Gemini App de Cookie van gemini.google.com/usage op van elk Google-account dat je wilt bewaken; Gemini CLI is onafhankelijk. Delta en Zed delen het budget voor gehoste modellen. Sla onder ‘Zed / Delta’ de Cookie van dashboard.zed.dev op voor het account dat je in Delta gebruikt. De nieuwe Cookie vervangt de vorige en bepaalt welk account voor zowel Zed als Delta wordt bewaakt. Ook als quotabewaking uitstaat, tonen de instellingen de gedetecteerde aanmeldstatus. GPT en Codex gebruiken de proxy bij Instellingen → Netwerk als die is ingeschakeld. Cursor wordt weergegeven als Grok Build en behoudt de bestaande instellingen. Installeer Antigravity CLI (agy) los van Gemini CLI en werk ze apart bij. Bekijk het quotum van agy onder Antigravity. Copilot CLI en Qoder kunnen lokaal aangemelde accounts gebruiken. Klik op het sleutelpictogram om toegang te verlenen voor het gekozen account of de gekozen regio. Antigravity.app krijgt voorrang op Gemini.app wanneer beide actief zijn en valt alleen terug op Gemini.app of de agy-CLI als Antigravity.app niet beschikbaar is. Aangemelde Google AI Ultra-limieten voor derden verschijnen afzonderlijk als OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini en fx · Gemini (sleutelpictogram om de fx-sleutelhanger te machtigen); Amp · Gemini heeft geen geverifieerd lokaal eindpunt. Actieve Antigravity-gesprekken (conversation_summaries.db, met bundeling van actieve subagents) en OpenCode v2-sessies (session_v2) worden rechtstreeks uit lokale alleen-lezen SQLite-databases gevolgd.",
          "Bekijk meet-/hersteltijd en waarschuwingen; open de geschiedenis of exporteer .xlsx. Vink op dezelfde Qoder-regel ‘Internationaal’ en ‘China’ afzonderlijk aan. De titel, het invoerveld en de knoppen voor elke website blijven op één regel. Tijdens het scrollen worden uitgevouwen rijen bovenaan iets kleiner en onderaan iets groter. ‘Verminder beweging’ schakelt dit effect uit.",
          "AI-bewaking toont bots van Rakazo Desktop die actief zijn. Zisla importeert het opgeslagen tokenverbruik van de native installatie onder Pi, ook als de desktopapp is gesloten. Grok Build importeert voltooide beurten uit ~/.grok/sessions. De oorspronkelijke datums en modellen blijven behouden; nieuwe scans tellen het gebruik niet dubbel.",
          "Statuskaarten die via zislactl worden verstuurd, verschijnen direct onder Home op het eiland, met optioneel een snelle actie. Gebruik card-update om de kaart met dezelfde ID bij te werken, card-list om actieve kaarten te tonen en card-remove om een kaart te verwijderen. Een kaart blijft zichtbaar tot deze vervalt of wordt verwijderd.",
          "Schakel bij Instellingen → AI → CLI en Skills naar behoefte automatische updates in voor geïnstalleerde CLI’s met ondersteuning voor versiecontroles. Kies bij Skills de bestemmingen en “Symbolische link” of “Bestanden kopiëren”; gebruik “Synchroniseer Skills nu” om kopieën bij te werken. Automatische updates en synchronisatiebestemmingen staan uit bij nieuwe configuraties. De schakelaars voor synchronisatiebestemmingen en gevonden Skills staan aan het einde van elke rij.",
          "Skills-synchronisatie ondersteunt de standaard gebruikersmap van elke beheerde Agent; alle bestemmingen staan standaard uit. GLM Coding deelt Claude Code (~/.claude/skills). Grok gebruikt ~/.grok/skills; OpenCode gebruikt ~/.config/opencode/skills; Pi gebruikt ~/.pi/agent/skills.",
          "“Waarschuwingen bij laag quotum” zijn tijdelijk en verdwijnen automatisch. Schakel “Permanente quotuminformatie” in bij Instellingen → AI om het quotum zichtbaar te houden. Deze optie is beschikbaar voor eilanden op een aangepaste positie en voor Inkepingsmodus of Camerapositie als “Zwevende eilanden in ingeklapte stand” is ingeschakeld. De permanente weergave blijft ingeschakeld wanneer AI-taken eindigen.",
          "De optionele instelling “AI-goedkeuring en snel antwoord in het eiland” (Instellingen → AI) staat standaard uit. Indien ingeschakeld tonen wachtende (`blocked`) AI-taakrijen knoppen voor Toestaan, Weigeren en snel antwoord die gestructureerde antwoorden lokaal voor `zislactl`-hooks in de wachtrij plaatsen, zonder prompts of antwoordtekst te lezen. Gebruik response-poll met --consume om beslissingen uit te lezen, response-wait --id <id> --timeout <1-3600> in een hook en response-clear om oude items te wissen."
        ],
        "shortcuts": "Gebruik monitor of Instellingen; geen vaste globale toets nodig. zislactl gebruikt gedocumenteerde argumenten.",
        "permissions": "Lokale detectie leest gestructureerde status. Limietcontrole benadert de aanbieder; optionele AI-bewerking gebruikt het gekozen model of CLI.",
        "output": "Taken/gebruik: ~/Library/Application Support/zisla/ai-state.sqlite. Limieten komen van de aanbieder en zijn geen token-schattingen; ontbrekende gegevens blijven niet beschikbaar."
      },
      "orbit": {
        "title": "Orbit · Bureaubladassistenten (voorlopige naam)",
        "summary": "Maak bots met langlopende gesprekken, blijvend geheugen, afbeelding-/GIF-avatars, spraak, bijlagen, geplande taken en automatische desktopbediening.",
        "entry": "Schakel Orbit in via Instellingen → Plug-ins (standaard uit) en open de Orbit-pagina op het Dynamic Island of via het Opdrachtenpalet.",
        "steps": [
          "Open de bot-editor. Het meegeleverde official.json biedt offline officiële profielen met voorbeeld van bron, avatar en instructies voordat je opslaat.",
          "Voeg relatieve paden of directe HTTPS-.md-links toe aan ~/Library/Application Support/zisla/Orbit/bots/third-party.json en klik op Vernieuwen in de editor. Externe .md-bestanden worden pas bij selectie geladen zonder omleidingen.",
          "Pas naam, instructies, ‘Langetermijngeheugen’ en een ingebouwde of eigen afbeelding-/GIF-avatar aan. Avatars animeren tijdens werk, slapen in archief en respecteren Verminder beweging; het geheugen gaat met elk bericht mee en is bij te werken via `update_memory`.",
          "Vul ‘Geplande taak’ en tijd in, schakel ‘Elke dag’ in voor herhaling en laat Zisla actief. Archiveren pauzeert de planning.",
          "Gebruik + voor ‘Bijlage toevoegen’ (afbeeldingen, pdf of UTF-8-tekst), ‘App-snapshot’ (afbeelding van het voorste venster en Toegankelijkheidstekst), ‘Snapshot kiezen’ (vastklikkiezer in Glider-stijl), ‘Spraakchat’ (verzendt na pauze) of ‘Vergadernotities’ (transcript blijft als concept).",
          "Kies het model onder het invoerveld. Gebruik de + links voor bijlagen, App-snapshot en Snapshot kiezen (vastklikkiezer in Glider-stijl), en dicteer met de microfoon naast de verzendknop (⌘D). Standaardsneltoetsen voor App-snapshot: druk drie keer op U voor Luma en drie keer op R voor Orbit. Neem ze opnieuw op in de instellingen van Luma of Orbit (een enkele gewone toets werkt met drie keer tikken, een enkele modificatietoets met dubbeltikken en een toetscombinatie direct bij indrukken; sneltoetsen met één toets vereisen Invoercontrole en ingedrukte toetsen worden nog steeds in de voorste app getypt). Vastleggen vereist Schermopname en Toegankelijkheidstekst vereist Toegankelijkheid. Het veld groeit van 1 tot 5 regels. Daarna kun je erin scrollen.",
          "Wanneer desktopbediening nodig is, roept de bot automatisch `operate_mac` aan volgens zijn machtigingsmodus: via Glider als die aanstaat en is ingesteld, of via ingebouwde Computer Use met het botmodel als Glider uitstaat.",
          "Modellen en bediening: Luma en Orbit draaien volledig op eigen Swift HTTP en ondersteunen lokale modellen plus 4 externe protocollen (OpenAI-compatibel, OpenAI Responses, Anthropic-compatibel, Gemini-compatibel). De Magpie-achtige editor biedt protocoldetectie, testmodel, test per model, multimodellijst, eigen/opgehaald pictogram, API-sleutel tonen/verbergen en gedetecteerde contextvensters; elke chat regelt denkinspanning (of uit), contextgrootte en 3 machtigingsniveaus. Kies onder ‘Lokale gateway’ CC Switch (15721) of magpie (3425), ververs de lijst of vul een modelnaam in (zonder inloggegevens te kopiëren)."
        ],
        "shortcuts": "⌘D schakelt Spraakinvoer in of uit; ⌘N Nieuwe bot; ⌘Return verzendt; Esc stopt genereren.",
        "permissions": "Spraak vereist microfoon en spraakherkenning. App-snapshot, Snapshot kiezen, Glider en ingebouwde Computer Use (`operate_mac`) vereisen Schermopname en Toegankelijkheid; sneltoetsen met één toets voor App-snapshot vereisen ook Invoercontrole. Berichten, geheugen en bijlagen worden naar het gekozen model gestuurd.",
        "output": "Bots, gesprekken, avatars en geheugen worden lokaal opgeslagen in SQLite op ~/Library/Application Support/zisla/Orbit/bots.sqlite, los van Luma/sessions.sqlite. Eigen profielen staan in ~/Library/Application Support/zisla/Orbit/bots/third-party.json. Orbit heeft geen archief; Instellingen → Orbit stelt de App-snapshot-sneltoets in en een groep verwijderen zet bots terug naar Niet gegroepeerd."
      },
      "media-tools": {
        "title": "Verwerk beelden, audio en PDF",
        "summary": "Gebruik de zelfstandige lokale tools met voorbeelden.",
        "entry": "Instellingen → Beeldtools / Audiotools / PDF-tools.",
        "steps": [
          "Voeg een beeld toe, kies bewerking en opties, voer uit en exporteer resultaat of ZIP.",
          "Selecteer afbeeldingen op de plank en kies formaat wijzigen of omzetten; voer de afbeeldingstools uit en geslaagde resultaten keren terug naar de plank.",
          "Installeer FFmpeg en ffprobe bij afhankelijkheden, voeg audio toe, kies knippen of mengen en een uitvoerbestand of map. Tijdens het scrollen krimpen de labels en pictogrammen bovenaan en vergroten ze onderaan.",
          "Voeg PDF in de juiste volgorde toe, voer de bewerking uit en bewaar. Office-conversie vereist LibreOffice of OpenOffice."
        ],
        "shortcuts": "Toolknoppen; geen vaste globale sneltoets.",
        "permissions": "De kiezer geeft toegang tot gekozen bestanden en mappen. Verwerking lokaal; installatie downloadt componenten.",
        "output": "Nieuwe paden: beelden ~/Downloads/picture, PDF ~/Downloads/pdf, apart instelbaar. Audio gebruikt het exportvenster."
      },
      "daily-briefing": {
        "title": "Maak een dagoverzicht",
        "summary": "Bekijk statistieken voordat je PNG exporteert.",
        "entry": "Instellingen → Dagoverzicht.",
        "steps": [
          "Kies sjabloon en statistieken.",
          "Open het voorbeeld, controleer beschikbare data en kies uitvoermap.",
          "Exporteer vandaag of schakel dagelijkse uitvoer in met een tijdstip."
        ],
        "shortcuts": "Voorbeeld- en exportknoppen; geen vaste toets.",
        "permissions": "Schakel bijbehorende statistieken in. Schermtijd kan Volledige schijftoegang vereisen; limieten worden bij de aanbieder opgevraagd.",
        "output": "PNG in de dagoverzichtmap; nieuw standaardpad ~/Downloads/daily. Ontbrekende data is geen gemeten nul."
      },
      "desktop": {
        "title": "Bekijk vensters en schrijf een contextnotitie",
        "summary": "Wissel naar een venster en laat er een notitie achter.",
        "entry": "Instellingen → Venstervoorbeelden / Contextnotities; Dock, Command+Tab en plank.",
        "steps": [
          "Schakel voorbeelden en rechten in, wijs op een Dock-app of gebruik Command+Tab en klik de kaart.",
          "Houd op een voorbeeldpagina, venster of bureaublad de ingestelde toets vast en schud; schrijf en bewaar.",
          "Keer terug of open via de plank; voeg zo nodig herhaalde herinnering of vensterbeeld toe."
        ],
        "shortcuts": "Command+Tab wisselt apps. Contextnotities gebruiken standaard vastgehouden Command, instelbaar in voorkeuren.",
        "permissions": "Voorbeelden vereisen Toegankelijkheid en Schermopname. Vensterdetectie gebruikt Toegankelijkheid; beeldbijlagen Schermopname.",
        "output": "Notities en beelden in lokale plankdata onder ~/Library/Application Support/zisla."
      },
      "timed-idle-sleep": {
        "title": "Mac en scherm wakker (timer)",
        "summary": "Houd het scherm aan en voorkom slaapstand bij inactiviteit of met gesloten deksel gedurende de gekozen tijd.",
        "entry": "Instellingen → Functies → Hulpmiddelen en monitoring",
        "steps": [
          "Schakel ‘Hulpmiddelen’ in om ‘Mac en scherm wakker (timer)’ te gebruiken; er is geen aparte schakelaar.",
          "Open Hulpmiddelen en klik op ‘Mac en scherm wakker (timer)’. Kies de duur en klik op ‘Start’. De standaardduur is 30 minuten.",
          "Bekijk de resterende tijd in Hulpmiddelen. De timer houdt het scherm aan en voorkomt slaapstand bij inactiviteit of met gesloten deksel als je ‘Houd scherm wakker’ uitschakelt. Klik op × om eerder te stoppen of laat de timer aflopen."
        ],
        "shortcuts": "Druk in een veld voor de duur op Return om te beginnen.",
        "permissions": "Geef toestemming als om beheerdersrechten wordt gevraagd. Het ingebouwde scherm kan uitgaan als je het deksel sluit.",
        "output": "De timer herstelt de slaapstandinstelling die hij heeft gewijzigd wanneer hij afloopt, je hem annuleert, je de functie uitzet of je zisla afsluit als ‘Houd scherm wakker’ uitstaat. Andere energieverzoeken blijven actief zolang de app draait. ‘Houd scherm wakker’ kan de systeeminstelling voor de slaapstand uitgeschakeld laten na het afsluiten."
      },
      "desktop-pins": {
        "title": "Vastgemaakt op het bureaublad",
        "summary": "Houd items van de plank, het klembord, snelle notities en de agenda zichtbaar op het bureaublad.",
        "entry": "Instellingen → Functies → Venster → Vastgemaakt op het bureaublad",
        "steps": [
          "Klik met de rechtermuisknop op een item in ‘Legplank’, ‘Klembordgeschiedenis’, ‘Snelle notities’ of ‘Agenda-evenementen’ en kies ‘Vastmaken op het bureaublad’.",
          "Sleep de kaart aan de bovenkant. Sleep de greep rechtsonder of een rand van de kaart om het formaat te wijzigen. Afbeeldingen behouden hun oorspronkelijke verhoudingen. Sleep de voorvertoning van een vastgemaakt bestand naar de Finder of een andere app. Selecteer tekst in de kaart en druk op Command+C om die te kopiëren. Klik op een kaart om deze te benadrukken. Klik op een lege plek op het bureaublad om alle kaarten te benadrukken. Als transparantie actief is, gebruiken de kaarten bij terugkeer naar een appvenster Liquid Glass op macOS 26 of nieuwer en matglas op eerdere versies. Verkorte voorbeelden tonen het begin en het einde van de tekst. Klik op de kaart en scrol binnen de kaart om de hele tekst te lezen. Kies ‘Bewerk’ om de volledige inhoud te bewerken.",
          "Kies ‘Altijd op voorgrond’ om de kaart voor appvensters te houden. Kies ‘Niet meer bovenaan houden’ om de kaart terug te zetten op het bureaublad. Kies ‘Sluit’ om een kaart te verwijderen. Zet ‘Vastgemaakt op het bureaublad’ uit om alle kaarten te verbergen en weer aan om ze terug te zetten."
        ],
        "shortcuts": "Druk bij het bewerken van kaarttekst op Command+S of Command+Return om te bewaren of op Esc om te annuleren. Kopieer met Command+C en plak met Command+V. Maak ongedaan met Command+Z en voer opnieuw uit met Command+Shift+Z. Druk op Command+W om de kaart te sluiten.",
        "permissions": "Gebruikt de bestaande machtigingen voor Notities, Agenda en Herinneringen.",
        "output": "Als je wijzigingen in een klembordkaart opslaat, wordt de kaart bijgewerkt en verschijnt er een nieuw item in de geschiedenis. Wijzigingen aan planktekst, notities en agenda-items komen in het oorspronkelijke item. Afbeeldingen, video’s en andere bestanden zijn alleen-lezen."
      },
      "playback": {
        "title": "Kies weergave en meng appvolume",
        "summary": "Selecteer uitvoer en regel spelende apps.",
        "entry": "Mediagebied → Uitvoer; Instellingen → Mediabron; eiland → Appmixer.",
        "steps": [
          "Speel voorbeeldaudio en kies beschikbare uitvoer.",
          "Kies automatische bron of favoriete speler, stel het spronginterval in (5, 10, 15, 30, 60 s of uit; standaard 15 s) en test de afspeel- en sprongknoppen.",
          "Open op macOS 14.4+ de mixer, sta systeemaudio-opname toe en regel of demp een app."
        ],
        "shortcuts": "Knoppen en schuifregelaars; geen vaste toets.",
        "permissions": "Mixer vereist macOS 14.4+ en systeemaudio-opname. Apparaten hangen af van verbindingen; Bluetooth kan rechten vragen.",
        "output": "Uitvoer is de systeemkeuze. Appvolumes worden lokaal onthouden; geen bestanden geëxporteerd."
      },
      "system-av": {
        "title": "Systeembediening voor audio en video",
        "summary": "Regel het uitvoervolume en de schermhelderheid naast elkaar in de mixer op het eiland, of demp de standaardmicrofoon. Meldingen over camera- en microfoongebruik verschijnen op het ingeklapte eiland. Wanneer een andere app de microfoon gebruikt terwijl deze is gedempt, toont het eiland kort de gedempte status. Elke app toont het pictogram, de naam, de volumeregelaar en de dempknop op één rij. Externe schermen tonen volume links en helderheid rechts op dezelfde rij.",
        "entry": "Instellingen → Systeeminstellingen voor audio en video",
        "steps": [
          "De schakelaars staan standaard aan. Gebruik ‘Instellingen → Functies → Appvolumemixer’ om de hele functie in of uit te schakelen. Beheer elke instelling afzonderlijk op deze pagina, inclusief het appvolume.",
          "Schakel DDC/CI in via het menu van het externe beeldscherm. De mixer toont de helderheids- en volumeregelaars die het scherm en de aansluiting ondersteunen.",
          "Kies bij ‘Weergavestijl’ ‘Ingeklapt’ of ‘Compact uitgeklapt’ voor de volume- en helderheidsindicator. Toetsenbordverlichting en Caps Lock hebben elk een schakelaar. macOS verwerkt de toetsen als het eiland de indicator niet kan tonen. Bij aanpassing van de toetsenbordverlichting toont het eiland de helderheid. Het toetsenbord moet het uitlezen van dit niveau ondersteunen. Bij het schakelen van Caps Lock toont het eiland de aan- of uitstand. Volume- en helderheidsindicatoren volgen de prioriteit ‘Tijdelijke tip’. Ze vervangen tijdelijk ingeklapte inhoud met een lagere prioriteit op het betreffende scherm en herstellen die zodra de indicator verdwijnt. Zowel Inkepingsmodus als Dynamic Island-modus wordt ondersteund."
        ],
        "shortcuts": "Druk op Control–Option–Command–X om de microfoon te dempen of weer aan te zetten. Leg desgewenst in hetzelfde onderdeel een nieuwe sneltoets vast. Opgeslagen sneltoetsen blijven behouden.",
        "permissions": "Voor het vervangen van de volume- en helderheidsindicator zijn Invoermonitoring en Toegankelijkheid vereist. Toetsenbordindicatoren gebruiken Invoermonitoring. Systeemaudio-opname is vereist voor de appmixer. Bekijk de machtigingen en open Systeeminstellingen via Instellingen → Machtigingen.",
        "output": "Meldingen lezen alleen of een apparaat actief is. Een rood doorgestreepte microfoon bevestigt dat de standaardinvoer is gedempt. Met de mixer open en de microfoondemping ingeschakeld maakt eerder verleende microfoontoegang een horizontale niveaumeter die oplicht met het stemvolume en niet-bereikte streepjes grijs laat mogelijk. De opname stopt bij sluiten van de pagina, uitschakelen van de bediening, dempen, schermvergrendeling of intrekken van toestemming. Er wordt geen audio opgeslagen. De meter vult de beschikbare breedte van de rij met smalle streepjes. Gebruik het microfoonpictogram om het geluid te dempen of weer in te schakelen. De melding voor microfoongebruik toont links een wit pictogram en rechts alleen “In gebruik”, zonder sluitknop. Korte onderbrekingen in de activiteitsstatus laten de melding niet opnieuw verschijnen. Als het eiland is uitgeklapt, verschijnt de bevestiging van dempen of inschakelen binnen het eiland. De microfoonindicator toont de invoerstatus: uit wanneer gedempt en aan wanneer het dempen is opgeheven."
      }
    },
    "workflowsTitle": "Korte demonstraties",
    "workflows": {
      "copy-next": {
        "title": "Vind, kopieer en hergebruik",
        "steps": [
          "Zoek het voorbeeldwoord “brew” in de geschiedenis.",
          "Kopieer het gevonden item.",
          "Plak in de doelapp. Het fragment toont zoeken en kopiëren; nieuwe kopieën bieden afzonderlijke snelle acties."
        ]
      },
      "drop-output": {
        "title": "Zet een bestand klaar voor uitvoer",
        "steps": [
          "Sleep een voorbeeldafbeelding uit Finder naar de bovenste plank.",
          "Open de plank en selecteer het beeld.",
          "Sleep naar het doel of bewaar een afbeelding als PNG. Het fragment toont neerzetten op de plank."
        ]
      },
      "meeting-note": {
        "title": "Van vergadering naar notitie",
        "steps": [
          "Open de vergadering met de deelnamelink.",
          "Kies Nieuwe notitie of Bestaande notitie koppelen.",
          "Bewaar en open via afspraak of plank. Het fragment toont maken en koppelen."
        ]
      }
    },
    "excerptLabel": "Speel fragment",
    "guideLinkLabel": "Lees de gids",
    "videoNotice": "Fragmenten uit de bestaande rondleiding met demogegevens. Video-onderschriften zijn Engels; deze stappen volgen je taal. De volledige 2:40-rondleiding en muziekvermelding staan hieronder.",
    "preferencesTitle": "Handige voorkeuren",
    "preferences": [
      "Zet in Instellingen → Meldingen en welzijn ‘Toon eiland in rust’ aan om tussen activiteiten een eiland met het gekozen materiaal voor de ingeklapte toestand te zien in de inkepingsmodus of op de camerapositie. Zet de optie uit om het eiland in rust te verbergen. Eilanden op een eigen positie blijven zichtbaar. Bij verschillende indelingen toont de instelling de schermen waarop ze van toepassing is.",
      "Bekijk ingebouwde en geïmporteerde dieren via Instellingen → Huisdier. ‘Vast huisdier’ toont steeds hetzelfde dier. ‘Willekeurig wisselen’ loot standaard uit alle dieren. Beperk de selectie via ‘Huisdieren voor de loting’. Standaard wisselt het dier om middernacht lokale tijd. Kies bij ‘Wisselinterval’ voor ‘Aangepast’ om een duur van 1 seconde tot 99:59:59 in te stellen. De beginwaarde is 1 uur. Bekijk een voorbeeld van het eerste frame voordat je een huisdier importeert. De huisdieren blijven zichtbaar in een raster met 6 kolommen, met geïmporteerde dieren vooraan en verticaal scrollen binnen een gebied van 300 punten hoog. Importeer dieren bovenaan dit gebied en verwijder geïmporteerde dieren via hun kaarten. Geselecteerde kaarten gebruiken hetzelfde neutrale Liquid Glass als de weergave-instellingen. De interne schuifbalk blijft zichtbaar en de boven- en onderrand gebruiken dezelfde vervagings- en schaaleffecten als de instellingenpagina. Bij willekeurig wisselen staat Wisselinterval direct onder Huisdiermodus, gevolgd door de zijdekiezer. Bij willekeurig wisselen wordt Selecteer alles gewijzigd in Deselecteer alles zodra alle dieren zijn geselecteerd. Een lege selectie verbergt het huisdier totdat je er weer een selecteert.",
      "Schakel schudden tijdens slepen in om de plank te tonen. Contextnotities gebruiken een eigen vastgehouden toets.",
      "Kies audio-uitvoer in het mediagebied en automatische bron of favoriete speler in instellingen. Dit wijst apps geen aparte apparaten toe.",
      "Toetsgeluiden en typstatistiek zijn onafhankelijk en gebruiken Invoercontrole. De appmixer vereist macOS 14.4+ en systeemaudio-opname.",
      "Het dagoverzicht biedt 8 sjablonen, voorbeeld en handmatige of dagelijkse PNG-export met eigen map.",
      "Schakel bij Instellingen → Systeeminformatie “Afzonderlijk”, “Samengevoegd” (twee rijen) of beide in. “Gecombineerd statuspictogram” bundelt batterij, wifi en een actuele meetwaarde; klik erop om systeembewaking te openen. Eilanden op een aangepaste positie kunnen deze pictogrammen ook tonen.",
      "Schakel bij Instellingen → Netwerk een http-, https-, socks5- of socks5h-proxy in voor AI-CLI-opdrachten en updatecontroles, beheer van afhankelijkheden en aanbevolen hulpmiddelen, en mediadownloads. De verbindingsstatus controleert de host en poort van de proxy. Als deze proxy is ingeschakeld, gebruiken ook GPT- en Codex-quota-aanvragen hem.",
      "Bij het openen van Instellingen verschijnt een smalle schuifbalk als de inhoud van de zijbalk buiten het zichtbare gebied valt. De schuifbalk blijft verborgen als alle inhoud in het gebied past. Kies Stop onderaan de zijbalk van Instellingen. Openstaande typestatistieken en activiteiten voor het dagoverzicht worden opgeslagen voordat de app sluit. Als het opslaan mislukt, blijft de app open zodat je het opnieuw kunt proberen.",
      "AI-activiteitsbewaking geeft tijdelijk geheugen vrij na elke uitvoering van een detector, ook bij fouten. Uitgeschakelde dekselanimaties stoppen sensorpolling; mediadetectie en app-mixer delen afspeelbewaking. Accessoirebatterijen, de appcatalogus en agenda’s verversen elke 180 seconden op gespreide tijdstippen. Welzijnsherinneringen volgen het gekozen interval, standaard 45 minuten, en reageren op ontwaken en vergrendelen.",
      "Opschoning slaat bevestigde ontbrekende items over en herhaalt een onderbroken prullenmandverplaatsing eenmaal na veiligheidscontroles. Toegangsfouten blijven zichtbaar.",
      "Opschoning sluit tegen verwijderen beschermde items, communicatiebestanden zoals sockets en ontoegankelijke mappen van andere accounts uit. Volledige schijftoegang heft deze beperkingen niet op. Beschermde mappen worden niet recursief geleegd; echte toegangsfouten blijven zichtbaar.",
      "Bij een toegangsfout tijdens het opschonen controleert de app de huidige volledige schijftoegang voordat de machtigingsassistent verschijnt. Bestaande toestemming leidt niet tot een nieuwe aanvraag; bestandsfouten blijven zichtbaar in de resultaten.",
      "Bij afsluiten worden typestatistieken en activiteiten van het dagoverzicht opgeslagen zonder te wachten op een geblokkeerde hardwarestop van de app-mixer. Mixing uitschakelen terwijl zisla open blijft herstelt de weergave voordat de handeling terugkeert.",
      "Dubbelklik op de inhoud van een item in de klembordgeschiedenis om deze te kopiëren; er verschijnt kort een vinkje op de rij. Een Force Touch-trackpad kan ook lichte haptische feedback geven. Een favoriet toevoegen of verwijderen toont bovenaan kort een bevestiging, ook als de laatste favoriet verdwijnt. Snelle notities gebruikt dezelfde bewegende glazen selectie als de zijbalk van Instellingen. Platte actieknoppen tonen een achtergrond en worden kleiner bij indrukken; niet-gedempte mixerpercentages hebben meer tekstcontrast. De klembordfilters staan midden in de titelbalk. In de modus Liquid Glass toont slepen dezelfde gekleurde lichtbreking als Instellingen. De pagina verschijnt direct wanneer het eiland uitklapt en modulewisselingen behouden hun schuif- en vervaageffecten. Een zachte kleurgolf in het batterijpaneel geeft de richting van de energiestroom aan. Met Verminder beweging blijft de stroom stil terwijl meetwaarden worden bijgewerkt en behouden knoppen hun drukachtergrond zonder te schalen. Als de plaatsnaam niet kan worden opgezocht nadat de locatie is bepaald, behoudt het weer de coördinaten; annuleren stopt de aanvraag nog steeds."
    ]
  },
  download: {
    eyebrow: 'KLAAR WANNEER JIJ KLAAR BENT',
    title: 'zisla downloaden',
    copy:
      'Voor Macs met Apple Silicon. Versies, andere architecturen en checksums staan op de releasepagina. Na installatie controleert Sparkle eerst de handtekening en downloadt, installeert en herstart het handmatig of automatisch volgens je instellingen; updates behouden de al verleende machtigingen. Instellingen → Feedback en updates brengt feedback, GitHub- en Gitee-links, het updatebeleid, versiegegevens en updateacties samen. De tijdlijn met versieopmerkingen op deze pagina toont 3 versies per pagina, met tekst in de gekozen taal uit alle 17 talen. Na een update verschijnt alleen een korte melding; open deze pagina om de opmerkingen te lezen, zonder dat bij het opstarten automatisch een venster verschijnt. Klik op × om de download te annuleren. Kies ‘Herstart om de update te voltooien’ zodra de update klaar is. Kies ‘Controleer op updates’ in de compacte bediening op deze pagina en daarna ‘Update downloaden’ als er een nieuwe versie is; controleren, downloadvoortgang en herstart blijven op deze pagina, zonder afzonderlijke updatevensters.',
    primaryCta: 'Download',
    primaryCtaAriaLabel: 'zisla downloaden',
    releaseCta: 'Release bekijken',
    releaseCtaAriaLabel: 'Releasedetails op GitHub bekijken',
    brewMono: 'HOMEBREW / ÉÉN OPDRACHT',
    brewNote: 'Sparkle houdt zisla zelf bij, dus brew upgrade vervangt de app alleen als de geïnstalleerde versie echt ouder is dan die in de tap — vanaf Homebrew 5.1.6 wordt de versie in de app zelf gelezen. Noem je de cask expliciet, zoals in brew upgrade --cask zisla, dan gelden de installatiegegevens van Homebrew en kun je na een Sparkle-update terugvallen op de versie uit de tap. De tap levert alleen stabiele releases. Het is een tap van derden en de app is niet genotariseerd, dus de eerste start vraagt om "Toch openen" in Systeeminstellingen → Privacy en beveiliging.',
    copyBrewCommandAriaLabel: 'Homebrew-installatieopdracht kopiëren',
    notes: {
      system: { term: 'Systeem', value: 'macOS 14 of later · Huidige ondersteunde configuratie: Mac met Apple Silicon' },
      install: { term: 'Installeren', value: 'Koppel de DMG en sleep hem naar Programma’s' },
      package: { term: 'Pakket', value: 'Apple Silicon (arm64) · DMG' },
      architectures: { term: 'Andere architecturen', value: 'Releasepagina' },
      mirror: { term: 'Mirror', value: 'Gitee Releases' },
    },
  },
  changelog: {
    releaseNotes: {
      'v0.1.28': [
        "Open via de opnamebalk een teleprompter die altijd op de voorgrond blijft. Verplaats of vergroot het venster, pas snelheid, tekstgrootte, regelafstand en dekking aan of spiegel de tekst. Het opnemen van de teleprompter staat standaard uit.",
        "Slim afschermen vindt geselecteerde soorten gevoelige tekst op deze Mac en bedekt ze met instelbare vervaging of mozaïek. Controleer de markeringen voordat je een schermafbeelding deelt.",
        "De Dynamic Island toont het volgende item in de plakrij en hoeveel items overblijven. De klembordgeschiedenis gebruikt overlappende schuifbalken, springt na een paginawissel naar boven en animeert het verwijderen van één item.",
        "Volg Delta-quota via het gedeelde Zed-budget. Sla de account-Cookie van dashboard.zed.dev op onder Zed / Delta; bij vervanging verandert het gevolgde account voor beide apps.",
        "Keuzes gebruiken compacte, versleepbare Liquid Glass-regelaars. Kopiëren toont een vinkje en voelbare feedback op ondersteunde trackpads; favorieten tonen een bevestiging. De glasselectie beweegt met notities mee, en knoppen en energiestromen volgen Verminder beweging.",
        "Beeld- en audiotools tonen animaties voor de gekozen bewerking. Zoom in op beeldvergelijkingen om details te bekijken en blader door audiobewerkingen zonder het laatste item af te snijden.",
        "Tijdelijke klemborditems hebben een duidelijkere naam en Unicode-kopieën met verschillende bytes blijven behouden. Titels van geselecteerde snelle notities blijven wit. Shelf verhelpt crashes en dubbele mappen na het herladen van bladwijzers.",
        "Opname-exports stoppen aan het einde van de media en respecteren annuleren. Downloads behouden uitvoerbestanden tijdens het samenvoegen. Mediatijden, de terugval bij de weerlocatie en vertaalde diagnostiek worden betrouwbaarder verwerkt.",
        "Bewaking bij inactiviteit, de pictogramcache en aftelupdates verminderen achtergrondwerk. Dagoverzichten behouden geneste schermtijd; typestatistieken en onvolledige AI-sessiebestanden behouden hun herhaalgedrag.",
        "De website pauzeert deeltjes buiten beeld en volgt Verminder beweging. De hulpnavigatie volgt de zichtbare gids, en de gepauzeerde introductie wordt na een formaatwijziging opnieuw getekend.",
      ],
      'v0.1.27': [
        'Zoek met ⇧⌘S naar modules, instellingen en hulpmiddelen. Het commandopalet kan ook Apple-opdrachten uitvoeren en vragen naar een ingestelde AI-CLI sturen.',
        'Deel bestanden van de plank op hetzelfde netwerk met een QR-code of een link die 1–60 minuten geldig is. Sleep bestanden naar een voorinstelling om ze te verplaatsen, comprimeren of converteren.',
        'Plak tekst, afbeeldingen en bestanden in de gekopieerde volgorde, ook bij herhalingen. Snelle acties zoeken gekopieerde trefwoorden in snelle notities en de klembordgeschiedenis.',
        'Kies per scherm het materiaal van het ingeklapte eiland. Verberg het inactieve eiland bij de inkeping of camera, of toon downloads en quota aan de zijkanten. De skeuomorfe stijl heeft een mechanische timer.',
        'Bewerk bewaarde schermafbeeldingen verder of lijn de selectie uit met een vastgezette afbeelding. Gebruik taps toelopende pijlen of selecteer meerdere regels met Control+C bij de rechthoek of markeerstift. De pipet toont de kopieertoets.',
        'Herhaal een tekst- of afbeeldingswatermerk op afbeeldingen en pdf’s. Interne pdf-links behouden hun bestemming. Neem het eiland desgewenst mee bij scherm- of gebiedsopnamen.',
        'Pas volume en helderheid aan of demp de standaardmicrofoon in de mixer. Houd de Mac een ingestelde tijd wakker. De speler toont alle artiesten en gesynchroniseerde songteksten.',
        'Installeer lokale plug-ins uit mappen of ZIP-bestanden. Publiceer met zislactl statuskaarten met acties op het beginscherm. Synchroniseer Skills met alle beheerde agents.',
        'Kies of quota zichtbaar blijven. De AI-monitor toont het verbruik van Rakazo en Grok Build weer en biedt meer ruimte voor taken.',
        'Bij de eerste start verandert de lucht van ochtend naar nacht. Herinneringen volgen het tijdstip. Bekijk de meertalige versiegeschiedenis en krijg na de update een korte melding.',
        'Het eiland opent en sluit vloeiender. Er zijn minder achtergrondcontroles en het geheugengebruik daalt. Ontwikkelaars kunnen CPU-, geheugen-, schijf-, netwerk- en threadgegevens in JSONL vastleggen.',
      ],
      'v0.1.26': [
        'Zet items van de plank, klembordgeschiedenis, snelle notities of agenda vast op het bureaublad. Verplaats of vergroot de kaarten, bewerk ondersteunde tekst of houd een kaart boven toepassingsvensters.',
        'Zoek klembordafbeeldingen op tekst die je Mac lokaal herkent. Comprimeer geselecteerde items van de plank tot een ZIP, wijzig het formaat of de afmetingen van afbeeldingen of stuur media naar de opnamestudio.',
        'Kies per scherm de modus en positie van het eiland, of verberg het op een scherm. Met Command+Pijl-links en Command+Pijl-rechts doorloop je de zichtbare modules. Een zachte overgang is zichtbaar als Beperk beweging uitstaat. In snelle notities spring je met Command+Pijl-omhoog van de eerste notitie naar de laatste, en met Command+Pijl-omlaag van de laatste naar de eerste.',
        'Gebruik naast Pomodoro meerdere afteltimers met een naam. Pauzeer, hervat of annuleer elke timer apart. Op het ingeklapte eiland staat de zon voor een ingeschakeld scherm en de laptop voor het voorkomen van sluimerstand bij inactiviteit.',
        'Bekijk huisdieren vooraf en kies er één of stel een groep samen waaruit om lokale middernacht of met een eigen interval willekeurig wordt gekozen.',
        'Volg de Antigravity-limieten voor Gemini en Claude/GPT afzonderlijk. De chatlimieten van Gemini App staan los van Gemini CLI. De tokengeschiedenis vult gebruik aan uit Antigravity, lokale logboeken van Gemini CLI en gearchiveerde Codex-sessies.',
        'Snelle acties ondersteunen Yuanbao Zoeken. Een nieuwe configuratie gebruikt standaard Yuanbao Zoeken als de macOS-regio het Chinese vasteland is, en anders Google. Bij een update blijft je opgeslagen zoekmachine behouden.',
        'Het weer vult ontbrekende gegevens aan uit andere bronnen en toont de tijd naast de vernieuwingsknop. Mail blijft bruikbaar tijdens verversen op de achtergrond. Het eiland blijft reageren als je QQ Music pauzeert.',
        'Downloadkaarten negeren verouderde gebeurtenissen en tijdelijke systeembestanden. Het eiland opent in de actieve schermvullende Space. Schijfopruiming vindt meer back-ups van agenttaken en verborgen duplicaten. Typstatistieken doen minder werk per toetsaanslag.',
        'De website biedt stapsgewijze hulp in alle 17 talen en een bijgewerkte productvideo van twee minuten.',
      ],
      'v0.1.25': [
        'Start het opruimen van onnodige bestanden vanuit de hulpprogramma’s met je bestaande instellingen. Voortgang en resultaten verschijnen in het eiland; AI-resultaten blijven leesbaar voordat de opruiminformatie terugkeert.',
        'De inhoud van vastgezette schermafbeeldingen schaalt mee met het kader bij gebruik van de werkbalk, het trackpad of de hoeken, ook bij HDR-afbeeldingen.',
        'De weerlijst toont één bijwerktijd en groepeert bronvermeldingen zonder dubbele vermeldingen.',
        'De typstatistieken krijgen de verticale schuifbalk terug en het dashboard blijft binnen het zichtbare gebied.',
        'Audiogereedschappen passen binnen het zichtbare deel van de instellingen, met afzonderlijk scrollen voor de bewerkingenlijst en het bewerkingspaneel.',
        'De volumemixer verbergt inactieve audiobronnen, behoudt opgeslagen volume- en dempbediening en laat je mislukte audiodetectie opnieuw proberen.',
      ],
      'v0.1.24': [
        'De klembordgeschiedenis kan items op bronapplicatie doorzoeken en groeperen. Snelle acties herkent commando’s met here-documenten.',
        'Systeemopruiming kan op de achtergrond draaien met voortgang en resultaten in het eiland. Schijfopruiming vindt dubbele appinstallaties en resten van applicatie-updates.',
        'Opslaglocaties kan alle uitvoermappen terugzetten naar de standaardlocaties. De groepen en paginavolgorde van de instellingen zijn opnieuw ingedeeld.',
        'Neem HDR op met ondersteunde apparaten. Tekstherkenning, vertaling en HDR-voorbeelden van schermafbeeldingen zijn hersteld; uitlijnen op vensters omvat het instellingenvenster.',
        'Snelle notities ondersteunt navigatie met Command en de pijltjestoetsen. Geplakte tekst behoudt de standaardtypografie van de hoofdtekst.',
        'Instellingen voor AI-quota ondersteunen afzonderlijke regio’s. Dagelijkse gebruiksgeschiedenis en kleuren voor resterende quota blijven gelijk in uitgevouwen kaarten en compacte meldingen. Geannuleerde Kimi-beurten wissen fouten en het vernieuwen van abonnementen wordt geannuleerd voordat inloggegevens worden gelezen.',
        'Venstervoorbeelden filteren gesloten en dubbele vensters, respecteren de vensteridentiteit bij terugval en blijven verborgen zolang Dock-contextmenu’s open zijn.',
        'Mediamonitoring vernieuwt verouderde bronnen en laat audioactiviteit vervallen wanneer er geen samples meer zijn. Volume-instellingen per app blijven bewaard; audiofades volgen de tijd van gedecodeerde samples. Toetsenbordaudio en statistieken verwerken ontbrekend afspelen en lege gegevens.',
        'Veranderingen in machtigingen worden vernieuwd nadat toegang is verleend, met een sleephulp voor apps tijdens het instellen. Fouten van aanbevolen hulpmiddelen blijven leesbaar.',
      ],
      'v0.1.23': [
        'Afbeeldingsgereedschap voegt negen lokale bewerkingen toe: compressie, conversie tussen vijf formaten, schalen en bijsnijden, vergelijking van het kleinste formaat, draaien en spiegelen, watermerken, mozaïek en vervagen, tekst- en tabelherkenning en achtergrond verwijderen. Batch- en ZIP-export en aparte opslagmappen voor PDF- en afbeeldingsgereedschap zijn beschikbaar.',
        'Audiogereedschap voegt 27 lokale bewerkingen toe voor conversie, montage, splitsen, samenvoegen, mixen, audio-extractie, LUFS-normalisatie, effecten, kanalen en tags. FFmpeg en ffprobe zijn vereist; kies een exportbestand of map.',
        'AI-accountbewaking toont resterend tegoed met ringen, hersteltijden en waarschuwingen voor laag tegoed in eilandweergaven, inclusief 5h/7d-vensters en Cursor-budgetten in USD wanneer beschikbaar. Dagoverzichten kunnen echte tegoeden met hun meettijd tonen.',
        'Kies een datum in AI-gebruikstrends of de heatmap om invoer-, uitvoer- en totale tokens per aanbieder en model te zien. Bekijk, exporteer alle geschiedenis naar .xlsx of wis deze in Instellingen. Home groepeert lopend AI-werk per app en toont resultaten van dagoverzichtsexports op het eiland.',
        'Agenda-afspraken met een vergaderlink tonen vanaf 10 minuten voor de start een afteller en een actie om met één klik deel te nemen. Maak vergadernotities of koppel en ontkoppel contextnotities. Mail kan de hele inbox als gelezen markeren.',
        'De plank voegt zoeken, filters en meervoudige selectie toe om te kopiëren, delen of naar snelle notities te sturen. Zet afbeeldingen om naar PDF, herken tekst voor notities en open geselecteerde video’s in de opnamestudio.',
        'Kies automatische energiemodi voor netvoeding en batterij, eventueel met energiebesparing bij 20% of minder. Laad direct tot 100% wanneer macOS dat aanbiedt. Instellingen biedt systeemgeschiedenis, .xlsx-export en wissen.',
        'Horizontale en verticale compacte Pomodoro-weergaven voegen voortgang, pauze, hervatten en reset toe. Als de aanwijzer boven de knoppen staat, blijft het eiland ingeklapt, ook in verticale weergaven met meer informatie.',
        'Lange screenshots krijgen langzaam automatisch scrollen voor het gekozen venster. HDR-opnamen zijn beschikbaar op ondersteunde apparaten; bewerken behoudt de instellingen voor beeldweergave en export.',
        'Snelle acties kunnen een app die niet opent repareren na controle van integriteit, handtekening en macOS-beveiligingsbeleid. Wijzig acties per type, gebruik extra voorbeelden en regionale valutasymbolen of codes met voorvoegsel. Vlucht-, trein- en pakketzoekacties krijgen voorrang.',
        'Instellingen verdeelt Dynamic Island-indeling, dagoverzicht, meldingen en zorg en workflow over aparte pagina’s. Pas compacte statusprioriteiten aan en werk geïnstalleerde onderdelen desgewenst dagelijks bij. Opnameopschoning staat onder Systeemmonitor en opschonen en behoudt transcripties.',
        'Browserdownloads tonen echte doelbestandsnamen wanneer beschikbaar. Inactieve beeldweergave, AI-scans, systeemgeschiedenis laden en studioweergave gebruiken minder middelen. Compacte AI-logo’s, tegoedkaarten en resultaatanimaties zijn aangepast; weerscrollen, plankdrops, Mail-schrijfacties en behoud van klembordgeschiedenis zijn hersteld.',
        'De homepage krijgt een rondleiding van 160 seconden die je met een klik start en een link naar de oorspronkelijke video. De site blijft bruikbaar zonder WebGL en aanbevolen apps bevatten nu de terminalwerkruimte Zshell.',
      ],
      'v0.1.22': [
        'De studio voegt huidverzachting, helderheid, versmalling van gezicht en lichaam, verstelbare stempresets en optionele microfoonmonitoring toe. Effecten zijn vóór opname en tijdens bewerken aanpasbaar.',
        'Vloeiende cursorsporen hebben een kleur naar keuze. De studio speelt het bewerkte resultaat af met sporen, effecten en audio.',
        'Instellingen → Opslaglocatie scheidt downloads, schermafbeeldingen, opnamen, snelle acties en dagoverzichten. De update behoudt bestaande locaties; daarna is elke map afzonderlijk aanpasbaar.',
        'Optionele systeemopruiming verplaatst items elke 7, 15 of 30 dagen naar de prullenmand. Kies vertrouwde of alle verwerkbare items, inclusief items die controle vereisen; standaard uit. Schijfopruiming voegt AI-werkmappen zonder bewaarde sessie toe voor controle en beschermt bewaarde sessies en nieuwe mappen.',
        'Klembordgeschiedenis kan items ouder dan 7, 15 of 30 dagen automatisch verwijderen en favorieten behouden. Automatisch verwijderen staat standaard uit.',
        'Snelle notities toont handgeschreven bijlagen en laat tekst ervoor of erna via Notities bewerken, met behoud van originele bijlagen.',
        'AI-monitoring verbergt resterende abonnementsquota, houdt dagelijks gebruik bij en verbetert grafiekscrollen en maandlabels. Batterijinstellingen staan onder Systeemstatus.',
        'Quiet.md voor lokale notities hoort bij de aanbevolen apps en is via Instellingen te installeren en beheren.',
        'Bilibili downloadt het gekozen videodeel en verwerkt meer linkformaten. Kalenderverwijdering richt zich op het gekozen herhalingsmoment. Vastgezette afbeeldingen blijven tussen captures zichtbaar; gereedschapslabels en maatbadges zijn betrouwbaarder.',
      ],
      'v0.1.21': [
        'De systeembewaking bewaart standaard alle bestaande en nieuwe geschiedenis per minuut totdat je die wist. Grafieken voor elke periode en export naar .xlsx blijven beschikbaar.',
        'Downloads, opnamen en schermafbeeldingen delen één opslaglocatie. Het opslagvenster voor schermafbeeldingen opent in de huidige downloadmap; de dubbele instelling voor de opslaglocatie van opnamen is verwijderd.',
        'De locatie voor statusindicatoren en de bijbehorende zoekvermelding verschijnen alleen bij pillen met een aangepaste positie. De rij is verborgen bij inkepingen of pillen op de camerapositie wanneer alleen de menubalk beschikbaar is.',
        'De aftelling van snelle acties gebruikt een voortgangsbalk onderaan bij inkepingslayouts. Pillen houden de voortgang langs de volledige omtrek.',
      ],
      'v0.1.20': [
        'Kies uit acht sjablonen, selecteer gebruiks-, typ-, systeem- en zisla-activiteitsgegevens en bekijk de voorvertoning. Exporteer een PNG handmatig of dagelijks op een gekozen tijd. Schermtijdgeschiedenis wordt gebruikt als deze is ingeschakeld en beschikbaar; ontbrekende gegevens gelden niet als gemeten nul.',
        'Stel een interval in voor pauzes, water, beweging en rust voor de ogen. Berichten volgen het tijdstip. Natuurlijke pauzes, vergrendelen en sluimerstand resetten de tijdmeting. Voltooide focus en notitiehandelingen kunnen korte feedback tonen. In Instellingen aan of uit te zetten. Bewaar een bewerkbare notitie voor een webpagina, appvenster of bureaublad en zie die bij terugkeer. Voeg een vensterafbeelding toe, beheer notities op de plank en stel herhalingen van één uur tot drie dagen in, of zet ze uit.',
        'Gebruik de camerapositie of kies een plek aan een schermrand. De eigen positie blijft bewaard bij het wisselen van modus. Horizontale en verticale compacte weergaven passen hun lengte aan pictogrammen, AI-taken, downloads en media aan en kunnen meer informatie tonen. Kies een golfvorm of hoesgloed; de afspeelvoortgang staat ook in compacte en zwevende weergaven.',
        'Kies uit de uitgebreide dieren- en personagecatalogus of importeer een ondersteunde afbeelding, animatie of video met een eigen naam. Plaats het dier aan een kant van het eiland en verwijder geïmporteerde dieren in Instellingen. Animaties tot 30 seconden en bestanden tot 100 MB.',
        'Neem scherm, venster of gebied op met optionele systeemaudio, microfoon en camera. Bewerk video, audio, afbeeldingen en tekst op meerdere sporen, voeg animaties, zoom en ondertitels toe en bekijk een scherpe voorvertoning. Kies origineel, 16:9, 9:16, 1:1 of 4:3. Exporteer video, GIF, Live Photo of audio; sommige formaten vereisen FFmpeg. Optionele AI-plannen worden bekeken voor toepassing.',
        'Maak, zet vast of voeg scrollende schermafbeeldingen samen met eigen sneltoetsen. Markeer gebieden, haal afbeeldingsdelen eruit, rond hoeken af en behoud annotaties bij export. Herken en kopieer tekst, vertaal en kopieer het resultaat of exporteer herkende tabellen als .xlsx. Bewaar afbeeldingen op de plank. Instellingen controleren conflicten met spraak en snelle acties.',
        'Taakdetectie voor Cursor en numeriek gebruik met beschikbare abonnementsquota voor Cursor en Muse Code zijn toegevoegd; lange tooltaken in Cursor blijven zichtbaar. IP-adressen hebben aparte acties voor opzoeken en links openen. Conversies herkennen kleine munteenheden; de catalogus bevat Emoji 18.0.',
        'Pas het volume en dempen apart aan voor apps die geluid afspelen. Vereist macOS 14.4 of nieuwer en toestemming voor opname van systeemaudio. Beschikbaar in Instellingen, buiten de modulecarrousel van het eiland. Bekijk status in Instellingen → Toestemmingen, start ondersteunde aanvragen of open de juiste systeempagina. Het eerste welkomstscherm gebruikt dezelfde lijst en markeert handmatige instellingen. Spraaktotalen, dicteerduur, snelheid en bespaarde tijd staan ook in het toetsenborddashboard. Nieuwe configuraties schakelen geluiden en typstatistieken in; beide zijn apart uit te zetten. Kies tijdens het schrijven bestanden om als bijlagen toe te voegen. Lees versienotities vóór installatie en na het herstarten.',
      ],
    },
    eyebrow: 'Wijzigingslog',
    title: 'Wat er in elke zisla-release is veranderd: nieuwe functies, verbeteringen en oplossingen.',
    lede: 'Wat er in elke zisla-release is veranderd: nieuwe functies, verbeteringen en oplossingen.',
    ariaLabel: 'zisla-releasegeschiedenis',
    releaseCountLabel: 'releases',
    latestLabel: 'nieuwste',
    shippedLabel: 'uitgebracht',
    latestBadge: 'Nieuwste',
    noteLabel: 'release',
    pagerAriaLabel: "Changelog-pagina's",
    pageLabel: 'Pagina {page}',
    prevPageLabel: 'Vorige',
    nextPageLabel: 'Volgende',
  },
  faq: {
    eyebrow: 'EEN PAAR DUIDELIJKE ANTWOORDEN',
    title: 'Veelgestelde vragen.',
    lede: 'Machtigingen, privacy en compatibiliteit.',
    items: {
      audience: { question: 'Voor wie is zisla?', answer: 'Voor Mac-gebruikers die AI, media, bestanden en agenda op één plek willen. Ook schermen zonder notch worden ondersteund.' },
      aiPrivacy: { question: 'Leest zisla mijn AI-gesprekken?', answer: 'Nee. AI-statusbewaking leest alleen de taakstatus, nooit de tekst van prompts of antwoorden.' },
      copyAssistant: { question: 'Openen of uploaden snelle acties wat ik kopieer?', answer: 'Nee. Herkenning en voorbeeldweergave gebeuren op je Mac; een volgende stap wordt pas na jouw bevestiging uitgevoerd.' },
      permissions: {
        question: 'Welke systeemmachtigingen heeft zisla nodig?',
        answer: '<p>Instellingen → Toestemmingen bundelt status, aanvragen en links naar Systeeminstellingen. Sommige toestemmingen moeten handmatig worden ingesteld. U kiest welke aanvragen starten; het eerste welkomstscherm biedt dezelfde bediening.</p><p>Schermopname, systeemaudio, microfoon en camera ondersteunen opname, mixer en spiegel waar nodig. Dictaat gebruikt ook spraakherkenning. Agenda’s, Herinneringen, Locatie, Bluetooth en Automatisering horen bij hun functies. Een weerstad handmatig toevoegen vereist geen locatie.</p><p>Nieuwe configuraties schakelen toetsenbordgeluid en typstatistieken in; beide zijn apart uit te zetten. Globale toetsen vereisen invoermonitoring. Statistieken bewaren aantallen, toetscodes, tijden en appnamen, nooit uw ingevoerde tekst. Toegankelijkheid dient voor invoegen, gebaren, reinigen en vensterbediening.</p><p>Volledige schijftoegang kan nodig zijn voor de lokale mailindex en Schermtijdgeschiedenis van dagoverzichten. De bestandskiezer geeft toegang tot de gekozen map. Schakel functies uit in zisla of trek toestemming in via Systeeminstellingen → Privacy en beveiliging.</p>',
      },
      localVoice: {
        question: 'Hoe gebruik ik een lokaal model om spraaktranscripties te corrigeren?',
        answer: `
      <p>Ollama, LM Studio en andere lokale OpenAI-compatibele diensten worden ondersteund.</p>
      <ol>
        <li>Download of laad het gewenste model in je lokale model-app en start de dienst.</li>
        <li>Open Instellingen → Spraak → Lokale modellen, voeg een configuratie toe en schakel die in. Kies Ollama of LM Studio en vul de URL van de dienst in. Kies ook voor andere OpenAI-compatibele diensten LM Studio. Laat API Key leeg als de dienst geen authenticatie vereist.</li>
        <li>Selecteer een automatisch gevonden model en kies die configuratie onder Spraakorganisatiemodel → Gebruik model.</li>
      </ol>
      <p>zisla stelt een Gemma 4 QAT-model voor op basis van je chip en het totale werkgeheugen. Het aanbevolen model wordt niet automatisch gedownload of geladen.</p>
    `.trim(),
      },
      network: { question: 'Gaat zisla online?', answer: 'Weer, ondertekende updatecontroles, downloads die je start en optionele externe spraakbewerking gebruiken indien nodig het netwerk. Als gesynchroniseerde songteksten ontbreken, stuurt de app de huidige titel en artiest naar LRCLIB; bij geen overeenkomst vraagt de app ook NetEase Cloud Music, Kuwo Music, Kugou Music en QQ Music om songteksten en volledige artiestgegevens. Linkherkenning gebeurt lokaal. Een lokaal model corrigeert de tekst na de transcriptie; de spraakherkenning van Apple kan nog steeds het netwerk gebruiken, afhankelijk van de taal en de systeemondersteuning. Ingeschakelde AI-tegoedcontrole raadpleegt ook de diensten van de geselecteerde aanbieders.' },
      multiDisplay: { question: 'Ondersteunt zisla meerdere schermen?', answer: 'Ja: meerdere schermen, Spaces en gewone apps op volledig scherm; uitklappen neemt nooit de focus. Als de browser het volledige scherm vult, beweeg je de aanwijzer over het eiland om het in dezelfde Space uit te klappen. Als meerdere schermen zijn aangesloten, kun je onder Instellingen → Algemeen → Schermmodi per scherm de Dynamic Island-modus (camerapositie of eigen positie), notch-modus of verbergen kiezen. Met één scherm is deze instelling verborgen en geldt de algemene weergave; na opnieuw aansluiten worden de opgeslagen scherminstellingen hersteld. Uitklappen, snelle acties, opnemen en tijdelijke berichten vervangen alleen het eiland op hun eigen scherm. Je kunt apart kiezen op welke schermen activiteitsmeldingen verschijnen. Kies per scherm waarop het eiland zichtbaar is het materiaal voor de ingeklapte toestand: zwart, matglas of Liquid Glass. Schermen zonder eigen materiaalkeuze gebruiken het algemene materiaal.' },
      intel: { question: 'Kan ik zisla op een Intel-Mac gebruiken?', answer: 'Er kan een Intel-build bestaan, maar compatibiliteit is niet gegarandeerd. De huidige ondersteunde configuratie is Apple Silicon.' },
      storage: { question: 'Waar slaat zisla gegevens op?', answer: 'Lokale gegevens staan in ~/Library/Application Support/zisla/. Typestatistieken staan apart in ~/Library/Application Support/zisla/typing-stats.sqlite3. Snelle notities gebruiken de Notities-app van het systeem. Instellingen → Opslaglocatie biedt aparte mappen voor downloads, PDF- en afbeeldingsgereedschap, screenshots, opnamen, snelle acties en dagoverzichten. Bijwerken behoudt eerder gekozen locaties; daarna kan elke map apart worden gewijzigd. Zet alle opslagmappen met één actie terug naar hun standaardlocatie.' },
    },
  },
  developers: {
    eyebrow: 'STANDAARD OPEN SOURCE',
    title: 'Bronnen voor ontwikkelaars.',
    lede: 'PolyForm Noncommercial 1.0.0-licentie: alleen niet-commercieel gebruik, zoals het is of gebouwd vanuit de broncode.',
    docs: {
      macos: { title: 'macOS-ontwikkelgids', description: 'Functies, bouwen, testen en CPU/CPI, geheugen, netwerk, schijf en threads vastleggen in JSONL voor debug/release' },
      architecture: { title: 'Architectuur en prestaties', description: 'Triggers, vensters en prestatieontwerp bovenaan' },
      cli: { title: 'CLI-integratie', description: 'zislactl-opdrachten en velden' },
      releasing: { title: 'Ondertekenen en releasen', description: 'Ondertekening, notarization en releaseproces' },
      contributing: { title: 'Bijdragegids', description: 'Omgeving, branches, commits en pull-requestvereisten' },
    },
    quickStartMono: 'SNEL STARTEN / BRONCODE',
    quickStartHeading: 'Voer het uit vanuit de broncode of verbind je eigen taken.',
    copyRunCommandAriaLabel: 'Opdracht om vanuit de broncode te starten kopiëren',
    githubRepoLabel: 'GitHub-repository',
    giteeRepoLabel: 'Gitee-repository',
    checksumLabel: 'SHA-256',
    performancePoints: [
      'Ondersteunt meerdere schermen, Spaces en gewone apps op volledig scherm; uitklappen activeert de app niet en neemt geen focus',
      "Gebruikt een ondoorzichtige achtergrond als Verminder transparantie aanstaat",
      'Liquid Glass op macOS 26+, met automatische terugval naar native materialen op macOS 14 en 15',
    ],
  },
  film: {
    title: "Productvideo",
    videoAriaLabel: "Productvideo van zisla",
    openVideoLabel: "Video openen",
    playbackError: "De video kan niet worden afgespeeld.",
    musicLabel: "Muziek",
    excerptLabel: "Fragment",
  },
  footer: {
    brandHomeAriaLabel: 'Terug naar de zisla-home',
    previewChannelLabel: 'Previewkanaal',
    tagline: 'Open source, native en onder jouw controle.',
  },
  pageLoadError: { message: "Deze pagina kan niet worden geladen. Herlaad de pagina om het opnieuw te proberen.", reloadLabel: "Opnieuw laden" },
  common: { copyCommandTitle: 'Opdracht kopiëren', copiedAriaLabel: 'Gekopieerd' },
  toast: { runCommandCopied: 'Startopdracht gekopieerd', zislactlCopied: 'zislactl-opdracht gekopieerd', brewCommandCopied: 'Homebrew-installatieopdracht gekopieerd' },
});
