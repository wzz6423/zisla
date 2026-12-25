# zisla

**Nederlands** | [English](../../../README.md) | [简体中文](../../../README.zh-CN.md) | [Andere talen](../README.md)

**zisla is een native macOS-werkplek die verschijnt wanneer je haar nodig hebt en daarna uit beeld gaat.** Beweeg de aanwijzer naar het midden van de bovenrand om één lichte toegang te openen voor AI-werk, media, bestandsoverdracht, downloads en desktopgereedschap. Schermen zonder notch gebruiken hetzelfde nagebootste statusgebied.

Deze functies weerspiegelen de huidige broncode, inclusief nog niet uitgebrachte ontwikkelingen. Raadpleeg de uitgaveopmerkingen van je geïnstalleerde versie voor de beschikbaarheid.

De huidige implementatie vereist **macOS 14+**. Apple Silicon is de ondersteunde configuratie; Intel-releasepakketten kunnen werken, maar compatibiliteit is niet gegarandeerd.

[Bekijk de volledige rondleiding — 2:40 · 1080p / 60 fps](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

[![Bekijk de introductiefilm van zisla](../../../web/public/media/zisla-launch-poster.webp)](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

Muziek: “Funkorama” van Kevin MacLeod · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) · [Bron](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474).

## Waarom het bovenaan je scherm past

- **Op aanvraag, zonder de focus over te nemen.** Klap het eiland uit vanaf de bovenrand, zet het zo nodig vast en werk verder in je huidige app. ‘Zwevende eilanden in ingeklapte stand’ staat standaard uit en toont na inschakelen tijdelijke meldingen, quota en downloadvoortgang naast de notch of camera.
- **Eén plek voor lopend werk.** Bekijk afspelen, AI-taken, downloads, timers, mail, systeemstatus en batterijgegevens zonder een volledig dashboard te openen.
- **AI-activiteit zonder gesprekken te lezen.** zisla leest alleen gestructureerde gebeurtenissen en lokale activiteitsmetadata die nodig zijn om de taakstatus te bepalen. Het leest nooit prompts of antwoordteksten.
- **Lokale bediening.** Modules, klembordgeschiedenis en Snelle acties hebben onafhankelijke schakelaars; rechten worden pas gevraagd wanneer een functie voor het eerst wordt gebruikt.

## Wat het kan

Net als de spiegel sluit je de teleprompter met de knop × rechtsboven. Bij het sluiten van de spiegel of teleprompter vervaagt de inhoud van het hulpmiddel en verschijnt de eilandinhoud geleidelijk. Het oppervlak blijft horizontaal gecentreerd terwijl de breedte en hoogte veranderen. Als Verminder beweging aanstaat, wisselt de inhoud direct.

### Desktopwerk voortzetten

| Mogelijkheid | Werking |
| --- | --- |
| Nu afgespeeld | Toont hoes, titel, voortgang, songteksten en afspeelknoppen; Core Audio kan de app vinden die werkelijk geluid uitvoert wanneer metadata ontbreken. |
| Overdracht en delen | Sleep bestanden, media of links naar het bovenste activeringsgebied om ze in de overdrachtsbak te bewaren, in Finder te tonen of het macOS-deelmenu te openen. Comprimeer geselecteerde bestanden en mappen naar ZIP, wijzig of converteer afbeeldingen met Afbeeldingstools en stuur geslaagde resultaten terug naar de bak, of importeer afbeeldingen, video en audio in de opnamebibliotheek terwijl het huidige project en de tijdlijn behouden blijven. ‘Bewaarde schermafbeeldingen bewerkbaar houden’ staat standaard aan. Kies ‘Verder bewerken’ op de kaart van de schermafbeelding op de plank. Met overdracht via het lokale netwerk deel je geselecteerde bestanden in een browser op hetzelfde netwerk via een link die je kunt hergebruiken tot de vervaltijd. Start na het vastzetten van een afbeelding een nieuwe schermafbeelding en beweeg de aanwijzer over de vastgezette afbeelding om de selectie op het venster te laten aansluiten. Slim afschermen vindt de geselecteerde gevoelige tekst lokaal op deze Mac en bedekt die met vervaging of mozaïek. Pas de sterkte aan; vervaging start op gemiddeld. Mozaïek vervangt het bedekte gebied door ondoorzichtige synthetische blokken zonder originele pixels te bemonsteren. |
| Klembord en meldingen | Slaat optioneel lokale klembordgeschiedenis op, herkent nieuwe links op het apparaat en toont media, AI-activiteit, browserdownloads, timers, mail en updates in de ingeklapte weergave. Optionele Snelle acties tonen na elke kopie een kleine eilandmelding met een rijke voorvertoning en passende vervolgacties: openen, tonen in Finder, zoeken, vertalen, rekenen en opslaan. Na een browserdownload of ontvangen AirDrop-bestand kan dezelfde sneltoets de bijbehorende map openen. Nieuwe afbeeldingen in de geschiedenis worden ingepland voor tekstherkenning op het apparaat; zoek hun tekst om het origineel te vinden of klik met rechts om de tekst te herkennen of kopiëren. Snelle acties kunnen gekopieerde trefwoorden ook in de gekozen volgorde opzoeken in Snelle notities en de klembordgeschiedenis en de treffer kopiëren om zelf te plakken. |
| Op volgorde plakken | Verzamel tekst, afbeeldingen en bestanden, inclusief duplicaten, en plak ze één voor één in kopieervolgorde. Op volgorde plakken staat standaard uit. Na het verzamelen en telkens als je iets plakt, toont het Dynamic Island een voorvertoning van het volgende item en het aantal resterende items. |
| Dagelijkse werkplek | Bevat weer, agenda, herinneringen, Mail.app, Markdown-notities met Apple Notities als opslag, informatie op het toegangsscherm en optionele desktophuisdieren. Bekijk een voorbeeld van het eerste frame voordat je een huisdier importeert. Bekijk de huisdieren vooraf en houd er één, of laat zisla om middernacht lokale tijd of met een eigen interval een dier uit je selectie loten. De huisdieren blijven zichtbaar in een raster met 6 kolommen, met geïmporteerde dieren vooraan en verticaal scrollen binnen een gebied van 300 punten hoog. Importeer dieren bovenaan dit gebied en verwijder geïmporteerde dieren via hun kaarten. Bij onvolledige weergegevens vullen andere bronnen het meest volledige resultaat aan; beschikbare gegevens blijven behouden als de rest niet kan worden opgehaald. Geselecteerde kaarten gebruiken hetzelfde neutrale Liquid Glass als de weergave-instellingen. De interne schuifbalk blijft zichtbaar en de boven- en onderrand gebruiken dezelfde vervagings- en schaaleffecten als de instellingenpagina. Bij willekeurig wisselen staat Wisselinterval direct onder Huisdiermodus, gevolgd door de zijdekiezer. Bij willekeurig wisselen wordt Selecteer alles gewijzigd in Deselecteer alles zodra alle dieren zijn geselecteerd. Een lege selectie verbergt het huisdier totdat je er weer een selecteert. |
| Vastgemaakt op het bureaublad | Houd items van de plank, het klembord, snelle notities en de agenda zichtbaar op het bureaublad. |

### AI-werk zichtbaar maken

Vink op dezelfde Qoder-regel ‘Internationaal’ en ‘China’ afzonderlijk aan. De titel, het invoerveld en de knoppen voor elke website blijven op één regel. Tijdens het scrollen worden uitgevouwen rijen bovenaan iets kleiner en onderaan iets groter. ‘Verminder beweging’ schakelt dit effect uit.

zisla volgt lokale activiteit van Codex, Claude Code, Pi, Rakazo, GitHub Copilot, Gemini, Grok, Kimi Code, Qwen Code, Qoder, ZCode, Zed Agent, Delta, Orca, TRAE, OpenCode, Harnext, WorkBuddy, WorkBuddy AI en andere ondersteunde bronnen. Het toont taken, status, tokentrends, bijdragekaarten en zijmeldingen. Schakelaars voor activiteit en gebruik per provider gelden alleen voor gedetecteerde lokale agents. Een uitgeschakelde provider stopt de verzameling van activiteit en gebruik; uitgeschakelde AI-monitoring stopt achtergrondwerk. Grok Build-gebruik wordt incrementeel gelezen met een overlap van 24 uur en begrensde caches geven tijdelijke gegevens vrij. Quotavoorzieningen blijven instelbaar zonder inloggegevens. De providerstatus geeft aan of inloggen of facturering via een gekoppeld account nodig is. Installeer de app of CLI voordat je bewaking inschakelt. Sla website-Cookies op voordat je het bijbehorende tegoed inschakelt. Bewaking en weergave van Antigravity Gemini en Claude/GPT blijven gescheiden. Sla voor Gemini App de Cookie van gemini.google.com/usage op van elk Google-account dat je wilt bewaken; Gemini CLI is onafhankelijk. Delta en Zed delen het budget voor gehoste modellen. Sla onder ‘Zed / Delta’ de Cookie van dashboard.zed.dev op voor het account dat je in Delta gebruikt. De nieuwe Cookie vervangt de vorige en bepaalt welk account voor zowel Zed als Delta wordt bewaakt. Ook als quotabewaking uitstaat, tonen de instellingen de gedetecteerde aanmeldstatus. GPT en Codex gebruiken de proxy bij Instellingen → Netwerk als die is ingeschakeld. Cursor wordt weergegeven als Grok Build en behoudt de bestaande instellingen. Installeer Antigravity CLI (agy) los van Gemini CLI en werk ze apart bij. Bekijk het quotum van agy onder Antigravity. Copilot CLI en Qoder kunnen lokaal aangemelde accounts gebruiken. Klik op het sleutelpictogram om toegang te verlenen voor het gekozen account of de gekozen regio.

Voor gereedschap zonder stabiele lokale activiteitsbron kunnen scripts, CI en hooks met `zislactl` voortgang, gebruik en meldingen doorgeven. De protocolstatus blijft op deze Mac. Instellingen kunnen ook veelgebruikte AI-CLI's detecteren, installeren, bijwerken en verwijderen en lokale Skills beheren. De [CLI-integratiereferentie](mac/Docs/cli-reference.md) beschrijft providers en opdrachten.

Statuskaarten die via zislactl worden verstuurd, verschijnen direct onder Home op het eiland, met optioneel een snelle actie.

### Handige kleine taken uitvoeren

| Gebied | Inbegrepen gereedschap |
| --- | --- |
| Downloads en documenten | Video en audio downloaden via `yt-dlp`; lokaal PDF's samenvoegen, splitsen, draaien, bijsnijden, converteren en renderen, tekst exporteren, watermerken, paginanummers, versleuteling, ontgrendeling en metadata bewerken. Tekst- en afbeeldingswatermerken op afbeeldingen en PDF’s kunnen eenmalig of herhaald over de hele pagina worden geplaatst, met instelbare kleur (alleen tekst), positie (eenmalige plaatsing), grootte, dekking, draaihoek en tussenruimte (herhaling). Downloads tonen de voortgang in procenten en een golfanimatie bij voltooiing. |
| Focus en presenteren | Pomodoro met één geluidssignaal en een lokale melding aan het einde van een sessie, wakker houden, inactieve sluimerstand voorkomen, scherm- en toetsenbordreiniging, teleprompter en cameraspiegel. De timernaam geldt alleen voor de huidige sessie en keert terug naar de standaardnaam na afloop of annulering. Op het ingeklapte eiland geeft een zon aan dat het scherm aan blijft. Een laptop geeft aan dat de Mac bij inactiviteit niet in de sluimerstand gaat. Met Houd scherm wakker schakel je de systeeminstelling voor de sluimerstand uit. Als je de functie uitschakelt terwijl de timer om de Mac wakker te houden niet loopt, gaat die instelling weer aan. Sluit je zisla af terwijl de functie aanstaat, dan blijft de sluimerstand van het systeem uitgeschakeld. Open zisla opnieuw en schakel de functie eerst in en dan uit om sluimeren weer toe te staan. Instellingen → Functies → Hulpmiddelen en monitoring. Schakel ‘Hulpmiddelen’ in om ‘Mac en scherm wakker (timer)’ te gebruiken; er is geen aparte schakelaar. Open Hulpmiddelen en klik op ‘Mac en scherm wakker (timer)’. Kies de duur en klik op ‘Start’. De standaardduur is 30 minuten. Bekijk de resterende tijd in Hulpmiddelen. De timer houdt het scherm aan en voorkomt slaapstand bij inactiviteit of met gesloten deksel als je ‘Houd scherm wakker’ uitschakelt. Klik op × om eerder te stoppen of laat de timer aflopen. Geef toestemming als om beheerdersrechten wordt gevraagd. Het ingebouwde scherm kan uitgaan als je het deksel sluit. De timer herstelt de slaapstandinstelling die hij heeft gewijzigd wanneer hij afloopt, je hem annuleert, je de functie uitzet of je zisla afsluit als ‘Houd scherm wakker’ uitstaat. |
| Systeem en batterij | CPU-, GPU-, geheugen-, schijf-, netwerk-, ventilator- en batterijgegevens en het opruimen van veilig verwijderbare caches en logs.  De systeemgeschiedenis leest alleen het gekozen datumbereik; exports bevatten nog steeds het volledige archief. Categorie-aantallen van het klembord gebruiken één scan en het uitschakelen van Mail geeft geladen berichten en accounts vrij.  Stel automatisch wisselen van energiemodus in via Instellingen → Systeemstatus en opschonen → Energiemodus. |
| Spraakinvoer | Globale sneltoetsen voor opnemen en transcriberen, optionele lokale of externe verwerking van transcripties en lokale spraakgeschiedenis. Liplezen voor Engelse spraakinvoer werkt lokaal en staat standaard uit. Voor het lipleesmodel en de woordenlijst probeert zisla eerst ModelScope als de Mac-regio op het Chinese vasteland staat, en anders Hugging Face. Mislukt de download, dan probeert zisla de andere bron. |

### Huidige toegangen en werkstromen

Wanneer een andere app de microfoon gebruikt terwijl deze is gedempt, toont het eiland kort de gedempte status. Vereist macOS 14.4+.

Het eiland heeft 12 modules: Home, Overdracht, Klembord, AI-monitor, Toetsenbordgeluiden, Downloads, Agenda, Mail, Notities, Applicatievolumemixer, Hulpprogramma's en Systeem. Batterijgegevens staan onder Systeem; de toegangsschermweergave is apart. Open PDF-, afbeelding- en audiotools via Instellingen; open de opnamestudio via Instellingen of de menubalk. Regel het uitvoervolume en de schermhelderheid naast elkaar in de mixer op het eiland, of demp de standaardmicrofoon. Meldingen over camera- en microfoongebruik verschijnen op het ingeklapte eiland. Elke app toont het pictogram, de naam, de volumeregelaar en de dempknop op één rij. Externe schermen tonen volume links en helderheid rechts op dezelfde rij.

- **Opnemen en maken:** neem een scherm, venster of gebied op met optioneel systeemgeluid, microfoon en camera. Bewerk ondertitels, zoom en portret- en stemeffecten over meerdere sporen, bekijk de voorvertoning en exporteer video, GIF, Live Photo of audio. Afbeeldingstools bieden 9 lokale bewerkingen; audiotools bieden er 27.
  De teleprompter op de opnamebalk blijft op de voorgrond en komt standaard niet in beeld in de opname.
- **Mixen en afspelen:** macOS 14.4+ ondersteunt volume en dempen per app. Kies audio-uitvoer in het mediagebied en spelerinstellingen in Instellingen.
- **Desktop en vergaderingen:** venstervoorbeelden via Dock en Command+Tab, contextnotities voor webpagina's, vensters en desktop, een aftelling van 10 minuten voor vergaderingen, deelnemen en gekoppelde notities. Schud tijdens het slepen van bestanden om de plankbestemming te tonen.
- **Dagoverzicht:** 8 sjablonen, voorvertoning, handmatige of geplande PNG-export, geselecteerde statistieken en een afzonderlijke opslagmap. De dagelijkse briefing wordt alleen op het ingestelde tijdstip geëxporteerd en gebruikt bestaande systeem-samplinggebeurtenissen opnieuw.
- **AI-accounts:** bekijk ondersteunde accounttegoeden, resetmomenten, waarschuwingen bij laag tegoed en meetmomenten; exporteer lokale tokengeschiedenis als `.xlsx`. De Gemini- en Claude/GPT-tegoeden van Antigravity hebben afzonderlijke bewaking, weergave en meldingen. Gemini App gebruikt voor chattegoeden een web-Cookie van het gekozen Google-account; Gemini CLI blijft apart. AI-bewaking toont bots van Rakazo Desktop die actief zijn. Zisla importeert het opgeslagen tokenverbruik van de native installatie onder Pi, ook als de desktopapp is gesloten. Grok Build importeert voltooide beurten uit ~/.grok/sessions. De oorspronkelijke datums en modellen blijven behouden; nieuwe scans tellen het gebruik niet dubbel. “Waarschuwingen bij laag quotum” zijn tijdelijk en verdwijnen automatisch. Schakel “Permanente quotuminformatie” in bij Instellingen → AI om het quotum zichtbaar te houden. Deze optie is beschikbaar voor eilanden op een aangepaste positie en voor Inkepingsmodus of Camerapositie als “Zwevende eilanden in ingeklapte stand” is ingeschakeld. De permanente weergave blijft ingeschakeld wanneer AI-taken eindigen.
- **Snelle acties:** popupacties gebruiken `Command+1` tot en met `Command+0` in volgorde. De aanvullende standaardsneltoets voor nieuwe configuraties is `Command+N` voor de eerste actie. Updates behouden opgeslagen en gewiste sneltoetsen. Als in macOS het vasteland van China als regio is ingesteld, is Yuanbao Zoeken de standaard. In andere regio’s is dat Google. “Melden wanneer macOS een app niet kan openen” staat standaard aan en vereist toestemming voor Toegankelijkheid.
- **Sleepvoorinstellingen** — Sleepvoorinstellingen staan standaard aan. Configureer ze via Instellingen → Info → Overig → Legplank. Geef een voorinstelling een naam en kies kopiëren naar een map, verplaatsen naar een map, prullenmand, ZIP, afbeeldingen converteren, afbeeldingen verkleinen, audio converteren of Overdracht via lokaal netwerk. Kies een doelmap voor bewerkingen die bestanden uitvoeren. Sleep bestanden naar de voorinstelling op de plank of in het schudvenster, of selecteer bestanden op de plank en klik op de voorinstelling. Verplaatsen en Prullenmand accepteren alleen bronbestanden. Verplaatsen naar de prullenmand vraagt om bevestiging. Na een geslaagde verplaatsing worden de verwijzingen op de plank verwijderd. Afbeeldingen worden proportioneel verkleind tot de gekozen langste zijde, kleine afbeeldingen behouden hun formaat, en het resultaat wordt als PNG opgeslagen. Audio wordt geconverteerd naar het gekozen formaat, standaard M4A. Overdracht via lokaal netwerk opent het deelvenster. Klik daar op Delen starten om de link te maken. Bestaande doelbestanden blijven behouden en nieuwe bestandsnamen krijgen een nummer. Afbeeldingen converteren en verkleinen vereist libvips uit de afhankelijkheidscomponenten. Audio converteren vereist FFmpeg en ffprobe.
- Klik op ‘Legplank wissen’ in de werkbalk en bevestig om alle items te verwijderen. De originele bestanden blijven in de Finder staan.

- **Plug-incatalogus:** Zoek op de pagina Instellingen → Plug-ins naar officiële links en links van derden op naam, ID of URL. De catalogus staat in `mac/Resources/PluginDirectory.json`. Importeer een map of ZIP-bestand. Kies Uitproberen om het bericht uit het manifest te lezen of Verwijder om de lokale registratie te wissen.
- **Glider (officiële plug-in, standaard uit):** Schakel Glider (voorlopige naam) in via Instellingen → Plug-ins. Houd de sneltoets 1 seconde ingedrukt om te spreken of 2 seconden om te typen of te spreken. Glider kan lokaal apps openen en muziek afspelen. Typ ‘打开QQ音乐并播放每日30首’ om de dagelijkse afspeellijst van QQ Music af te spelen. Bekijk de status van Glider onder AI-info → Taak uitvoeren. Kies een lokaal model of een API-sleutelkanaal met beeldondersteuning om je Mac via tekst of spraak (`⌘D` als het paneel focus heeft) te begeleiden of te bedienen. Vereist machtigingen voor Schermopname en Toegankelijkheid. Het model ontvangt alleen een afbeelding van het doelvenster. Afbeeldingsverzoeken blokkeren HTTP-omleidingen, gevoelige acties wachten op bevestiging en Esc sluit Glider en stopt de taak alleen wanneer het Glider-paneel toetsenbordfocus heeft. Ingeschakelde plug-ins met instellingen verschijnen in een groep Plug-ins onder Overig. Typ tijdens het afspelen ‘把当前播放的歌曲加入我喜欢，暂停播放，最小化播放器，然后百度搜索周杰伦’: Glider zet het nummer bij favorieten, pauzeert en minimaliseert de speler lokaal en vraagt bevestiging voordat bij Baidu wordt gezocht. Spraakopdrachten wachten na een korte pauze tot de definitieve transcriptie klaar is voordat ze worden verzonden, en blijven na afloop luisteren naar de volgende opdracht totdat je Glider stopt of sluit.
  - ‘Actiecursor tonen’ (`showCursor`) staat standaard aan en toont het doel en de huidige stap. De aanwijzing blijft buiten schermafbeeldingen en verdwijnt bij stoppen, Esc of beveiligde invoer.
  - In ondersteunde apps kan Glider op de achtergrond werken. Glider stuurt invoer alleen naar het gecontroleerde doel zonder je muisaanwijzer te verplaatsen. Als Glider het doel niet kan verifiëren, stopt de actie.
  - Klik in de instellingen van Glider op ‘Skill importeren’ en kies een bestand (`.md`/`.markdown`/`.txt`) of map. Je kunt elke skill apart in- of uitschakelen of verwijderen. Geef in de optionele YAML-kop onder `apps` appnamen of bundel-ID’s op. Laat dit veld leeg voor alle apps. Skills geven alleen tips. De regels voor veiligheid, privacy en bevestiging blijven gelden.
- **Luma · Agent-chat** (`dev.zisla.agent-chat`) Officiële plug-in, standaard uit. Schakel in via Instellingen → Plug-ins en open via de Luma-pagina in het Dynamic Island of het Commandopalet. Hulpmiddelen worden automatisch ingeschakeld met een uitklapbare tijdlijn voor invoer en resultaten; roep Glider aan via `operate_mac` of handmatig via ‘Naar Glider sturen’ en stel per chat denkinspanning (of uit), contextvenster en 3 machtigingsniveaus in (Elke keer vragen / Automatisch goedkeuren / Volledige toegang). Klik rechts om te hernoemen, te groeperen op Finder-mappad of te archiveren; herstel of verwijder onder ‘Gearchiveerde chats’ onderaan de Luma-instellingen. Volledig gebouwd op eigen Swift HTTP, met lokale modellen, 4 externe protocollen (OpenAI-compatibel, OpenAI Responses, Anthropic-compatibel, Gemini-compatibel) en een Magpie-achtige editor (protocoldetectie, testmodel, test per model, multimodellijst, eigen/opgehaald pictogram, API-sleutel tonen/verbergen, gedetecteerde contextvensters), plus lokale gateways CC Switch (15721) en magpie (3425) zonder inloggegevens te kopiëren. Automatiseringen (geplande taken) zijn bereikbaar via de Luma-zijbalk en Instellingen → Luma: eenmalig, interval (elke N minuten), dagelijks en wekelijks, met model, machtigingsmodus en aan/uit-schakelaar per taak, ‘Nu uitvoeren’ en een eigen chatgeschiedenis (opgeslagen in `Luma/sessions.json`). Chats en archieven worden op deze Mac bewaard. Selecteer berichttekst om erop te reageren of een antwoord te schrijven. Vertak vanaf een beurt en plak of voeg afbeeldingen en bestanden toe.
- **Orbit · Bureaubladassistenten (voorlopige naam)** (`dev.zisla.orbit`) Officiële plug-in, standaard uit. Schakel in via Instellingen → Plug-ins en open op het Dynamic Island om per chat een officiële (official.json offline) of externe (third-party.json) assistent te kiezen, met geanimeerde avatar (respecteert Verminder beweging), instructies, spraakchat, vergaderconcept, bijlagen, eenmalige of dagelijkse taken en voorbeeldoverdracht naar Glider. Lokaal opgeslagen in Orbit/sessions.json, apart van Luma. Elke chat biedt denkinspanning (of uit), contextvenster, 3 machtigingsniveaus (Elke keer vragen / Automatisch goedkeuren / Volledige toegang) en Glider-aanroepen via `operate_mac`. [Handleiding](https://wzz6423.github.io/zisla/help.html?lang=nl#guide-orbit)

- Zoek met het toetsenbord naar eilandmodules, schakelaars, instellingen en hulpmiddelen. Het Opdrachtenpalet is standaard ingeschakeld. De hoofdschakelaar staat onder Instellingen → Functies → Venster. Stel de toetscombinatie en Apple Opdrachten in via Instellingen → Info → Overig, de laatste pagina in de groep Info. Opgeslagen keuzes en toetscombinaties blijven behouden. Het palet volgt de eilandinstelling voor mat glas of Liquid Glass, met een zwarte bovenkant en een doorschijnende onderkant. [Opdrachtenpalet](https://wzz6423.github.io/zisla/help.html?lang=nl#guide-command-palette)

- Schakel bij Instellingen → AI → CLI en Skills naar behoefte automatische updates in voor geïnstalleerde CLI’s met ondersteuning voor versiecontroles. Kies bij Skills de bestemmingen en “Symbolische link” of “Bestanden kopiëren”; gebruik “Synchroniseer Skills nu” om kopieën bij te werken. Automatische updates en synchronisatiebestemmingen staan uit bij nieuwe configuraties. De schakelaars voor synchronisatiebestemmingen en gevonden Skills staan aan het einde van elke rij.
- Skills-synchronisatie ondersteunt de standaard gebruikersmap van elke beheerde Agent; alle bestemmingen staan standaard uit. GLM Coding deelt Claude Code (~/.claude/skills). Grok gebruikt ~/.grok/skills; OpenCode gebruikt ~/.config/opencode/skills; Pi gebruikt ~/.pi/agent/skills.
- Schakel bij Instellingen → Systeeminformatie “Afzonderlijk”, “Samengevoegd” (twee rijen) of beide in. “Gecombineerd statuspictogram” bundelt batterij, wifi en een actuele meetwaarde; klik erop om systeembewaking te openen. Eilanden op een aangepaste positie kunnen deze pictogrammen ook tonen.
- Schakel bij Instellingen → Netwerk een http-, https-, socks5- of socks5h-proxy in voor AI-CLI-opdrachten en updatecontroles, beheer van afhankelijkheden en aanbevolen hulpmiddelen, en mediadownloads. De verbindingsstatus controleert de host en poort van de proxy. Als deze proxy is ingeschakeld, gebruiken ook GPT- en Codex-quota-aanvragen hem.
- Kies na het kopiëren van een shellopdracht “Op voorgrond uitvoeren” voor Terminal of iTerm, of “Op achtergrond uitvoeren” voor stille uitvoering. Alleen kopiëren voert niets uit. Uitvoering op de voorgrond kan toestemming voor Automatisering vragen.

[gebruikershulp](https://wzz6423.github.io/zisla/help.html?lang=nl#help) — De gebruikershulp beschrijft ingangen, stappen, machtigingen en opslaglocaties. De [macOS-gids](mac/README.md#opslaglocaties) beschrijft uitvoermappen en afhankelijkheden.

## Aan de slag

### De app installeren

Download de nieuwste DMG van [GitHub Releases](https://github.com/wzz6423/zisla/releases) of [Gitee Releases](https://gitee.com/wzz6423/zisla/releases), koppel die en sleep `zisla.app` naar `Applications`.

Installeren kan ook met Homebrew:

```bash
brew install --cask wzz6423/tap/zisla
```

Homebrew haalt de build voor je chip op: Apple Silicon- en Intel-Macs downloaden alleen hun eigen architectuur. De cask komt van de externe tap `wzz6423/tap`, niet uit Homebrew's officiële caskrepository; installeren betekent deze tap vertrouwen.

Beweeg na starten de aanwijzer naar het midden van de bovenrand van het huidige scherm of kies **Toon eiland** bij het menubalkpictogram. Pakketten zijn niet door Apple genotariseerd; bij de eerste start moet je daarom, ongeacht de installatiemethode, **Open toch** kiezen in **Systeeminstellingen > Privacy en beveiliging** of zelf de quarantainemarkering verwijderen:

```bash
xattr -d com.apple.quarantine /Applications/zisla.app
```

### De app bijwerken

Instellingen → Feedback en updates brengt feedback, GitHub- en Gitee-links, het updatebeleid, versiegegevens en updateacties samen. De tijdlijn met versieopmerkingen op deze pagina toont 3 versies per pagina, met tekst in de gekozen taal uit alle 17 talen. Na een update verschijnt alleen een korte melding; open deze pagina om de opmerkingen te lezen, zonder dat bij het opstarten automatisch een venster verschijnt. Klik op × om de download te annuleren. Kies ‘Herstart om de update te voltooien’ zodra de update klaar is. Kies ‘Controleer op updates’ in de compacte bediening op deze pagina en daarna ‘Update downloaden’ als er een nieuwe versie is; controleren, downloadvoortgang en herstart blijven op deze pagina, zonder afzonderlijke updatevensters. zisla werkt zichzelf bij via Sparkle, ongeacht hoe het is geïnstalleerd. Bij Homebrew vervangt `brew upgrade` de app alleen als de geïnstalleerde versie werkelijk ouder is dan de versie in de tap: Homebrew 5.1.6 en later lezen de versie uit de appbundle. Zo wordt een Sparkle-update niet overschreven en blijft een oude installatie niet achter. Als je de cask expliciet noemt, gebruikt Homebrew zijn installatieregistratie en kan het een door Sparkle bijgewerkte app terugzetten naar de tapversie:  Updates en CLI-versiecontroles draaien maximaal eenmaal per dag en voegen dubbele CLI-lussen samen.

```bash
brew upgrade --cask zisla
```

De tap levert alleen stabiele releases; previews staan op Releases. `brew upgrade` zet je dus niet op een prerelease. Als je tijdens een preview de cask expliciet noemt, vervangt Homebrew die door de huidige stabiele build. Sparkle voert geen downgrade uit: terugschakelen naar Release laat de preview staan totdat een stabiele release nieuwer is. `brew uninstall --cask zisla` verwijdert de app; `brew uninstall --zap --cask zisla` verwijdert ook lokale gegevens.

### Vanuit broncode uitvoeren

Gebruik Xcode 27.2 (Swift 6.4.2 en de macOS 27.2 SDK) en Metal Toolchain op een Mac met Apple silicon om in dezelfde omgeving als CI te bouwen en testen.

```bash
cd mac
swift run zisla
```

De downloader vereist `yt-dlp`; `ffmpeg` is optioneel. Office naar PDF converteren vereist LibreOffice of OpenOffice. Bouw-, test- en verpakkingsinstructies staan in de [macOS-ontwikkelgids](mac/README.md).


Accessoirebatterijen, appcatalogus en agenda’s verversen elke 180 seconden op gespreide tijdstippen. Welzijnsherinneringen volgen het gekozen interval, standaard 45 minuten, met ontwaak- en vergrendelgebeurtenissen in plaats van polling elke 30 seconden.

## Ontworpen om niet in de weg te zitten

- Onder Instellingen → Algemeen → Dynamic Island-stijl biedt ‘Dynamic Island-uiterlijk’ de opties ‘Skeuomorf’ en ‘Plat’ (standaard); Skeuomorf biedt een mechanische timer met een metalen trommel met schaalverdeling en een vaste wijzer, instelbaar door slepen of scrollen, terwijl knoppen hun strakke vorm behouden met subtiele glasschaduw, zachte lichtaccenten bij aanwijzen of activeren en een ingedrukt uiterlijk bij indrukken; de glans blijft ingetogen. Met de trommel kan de duur niet worden gewijzigd terwijl de timer loopt of gepauzeerd is. ‘Scherm schoonmaken’ verspreidt zwart vanaf de klik over het hele scherm (direct bij Verminder beweging); ‘Houd scherm wakker’ behoudt skeuomorf de zon en tekst links en een diffuse gouden lichtstroom rechts, met subtiele doorlopende beweging alleen wanneer ingeschakeld en stilstand bij Verminder beweging. In de skeuomorfe Toolbox zijn de pictogrammen voor schermreiniging, toetsenbordreiniging, bestandsopruiming en prullenbak in rust zuiver wit. De binnenkant van de scherm-, toetsenbord- en prullenbakpictogrammen blijft transparant tot aanwijzen, activering of een animatie.
- Dubbelklik op de inhoud van een item in de klembordgeschiedenis om deze te kopiëren; er verschijnt kort een vinkje op de rij. Een Force Touch-trackpad kan ook lichte haptische feedback geven. Een favoriet toevoegen of verwijderen toont bovenaan kort een bevestiging, ook als de laatste favoriet verdwijnt. Snelle notities gebruikt dezelfde bewegende glazen selectie als de zijbalk van Instellingen. Platte actieknoppen tonen een achtergrond en worden kleiner bij indrukken; niet-gedempte mixerpercentages hebben meer tekstcontrast. De klembordfilters staan midden in de titelbalk. In de modus Liquid Glass toont slepen dezelfde gekleurde lichtbreking als Instellingen. De pagina verschijnt direct wanneer het eiland uitklapt en modulewisselingen behouden hun schuif- en vervaageffecten. Een zachte kleurgolf in het batterijpaneel geeft de richting van de energiestroom aan. Met Verminder beweging blijft de stroom stil terwijl meetwaarden worden bijgewerkt en behouden knoppen hun drukachtergrond zonder te schalen. Als de plaatsnaam niet kan worden opgezocht nadat de locatie is bepaald, behoudt het weer de coördinaten; annuleren stopt de aanvraag nog steeds. Bij het laden van meer geschiedenis ligt de schuifbalk over de lijst zonder een lege kolom te reserveren. Bij een paginawisseling gaat de lijst terug naar boven. Een verwijderde vermelding vervaagt; met Verminder beweging verdwijnt deze direct.
- Ondersteunt meerdere schermen, Spaces en gewone schermvullende apps zonder de huidige app te activeren of haar focus over te nemen.
- Als meerdere schermen zijn aangesloten, kun je onder Instellingen → Algemeen → Schermmodi per scherm de Dynamic Island-modus (camerapositie of eigen positie), notch-modus of verbergen kiezen. Met één scherm is deze instelling verborgen en geldt de algemene weergave; na opnieuw aansluiten worden de opgeslagen scherminstellingen hersteld. Uitklappen, snelle acties, opnemen en tijdelijke berichten vervangen alleen het eiland op hun eigen scherm. Je kunt apart kiezen op welke schermen activiteitsmeldingen verschijnen. Kies per scherm waarop het eiland zichtbaar is het materiaal voor de ingeklapte toestand: zwart, matglas of Liquid Glass. Schermen zonder eigen materiaalkeuze gebruiken het algemene materiaal.
- Zet in Instellingen → Meldingen en welzijn ‘Toon eiland in rust’ aan om tussen activiteiten een eiland met het gekozen materiaal voor de ingeklapte toestand te zien in de inkepingsmodus of op de camerapositie. Zet de optie uit om het eiland in rust te verbergen. Eilanden op een eigen positie blijven zichtbaar. Bij verschillende indelingen toont de instelling de schermen waarop ze van toepassing is.
- De verborgen toestand heeft geen permanent transparant venster en geen renderlus; globale gebeurtenissen en geometrie activeren het uitklappen.
- Gebruikt één systeemmateriaal en een ondoorzichtige achtergrond wanneer Verminder transparantie is ingeschakeld.
- Het uitgeklapte eiland en gedeelde glasvlakken (zoals het Opdrachtenpalet en Snelle acties) volgen Instellingen → Algemeen → Uiterlijk in zowel Liquid Glass als Mat glas: de modus Licht verloopt naar een lichtere, gebroken witte doorschijnende onderkant, terwijl Donker verloopt naar rookgrijs (met bijpassende ondoorzichtige verlopen wanneer Verminder transparantie actief is).
- Vindt een fysieke notch via het veilige systeemgebied; externe schermen zonder notch krijgen een overlay met dezelfde omtrek.

De [architectuur- en prestatiegids](mac/Docs/architecture.md) beschrijft de implementatiekeuzes.

## Privacy en rechten

zisla vraagt een recht alleen als een ingeschakelde functie het voor het eerst nodig heeft. Je kunt modules uitschakelen in Instellingen en rechten op elk moment intrekken in macOS Systeeminstellingen. De ring onder Instellingen → Toestemmingen toont het aantal verleende toestemmingen ten opzichte van het totaal.

| Gebied | Grens |
| --- | --- |
| AI-activiteit | Leest uitsluitend gestructureerde gebeurtenissen en lokale activiteitsmetadata, nooit prompts of antwoordteksten. |
| Klembord en bestanden | Geschiedenis en Snelle acties zijn afzonderlijke lokale schakelaars. Snelle acties regelen lokale linkdetectie op het klembord, evenals afgeronde browserdownloads en ontvangen AirDrop-bestanden, onafhankelijk van browserdownloadvoortgang. Herkenning gebeurt geheel op het apparaat; openen en acties uitvoeren gebeurt pas na een expliciete klik of sneltoets. Overdracht gebruikt security-scoped bookmarks en kopieert het origineel niet. |
| Notities, mail en spraak | Notities en Mail gebruiken AppleScript/JXA met Automatiseringstoestemming. Spraak wordt alleen tijdens actieve opname vastgelegd; tekstverwerking stuurt transcripties alleen naar het gekozen lokale model, de externe provider of het CLI-profiel. |
| Browserdownloads en media | Gebruikt openbare macOS-bestandsvoortgang, MediaRemote-metadata en Core Audio-uitvoerstatus. Leest geen browsergeschiedenisdatabases. Als gesynchroniseerde songteksten ontbreken, stuurt de app de huidige titel en artiest naar LRCLIB; bij geen overeenkomst vraagt de app ook NetEase Cloud Music, Kuwo Music, Kugou Music en QQ Music om songteksten en volledige artiestgegevens. Systeemgolfvormen en appmixen verwerken audio lokaal; een opname slaat audio alleen op als de betreffende bron is ingeschakeld. |
| Netwerk | Weer, openbaar IP, updatebronnen, downloads, ingeschakelde AI-tegoedcontroles en installatie van afhankelijkheden/CLI's benaderen hun diensten. Optionele vertaling, spraakopschoning en AI-opnamebewerking gebruiken de gekozen provider of CLI. Apple-spraakherkenning kan afhankelijk van systeem en taal een netwerkverbinding gebruiken. |

### Rechten per functie

zisla vraagt de vereiste toestemming bij het eerste gebruik. Als je toegang eerder weigerde, open de betreffende instelling onder **Systeeminstellingen > Privacy en beveiliging** en geef `zisla` toegang; namen verschillen soms per macOS-versie.

| Recht of systeeminstelling | Wanneer nodig | Toegestaan bereik |
| --- | --- | --- |
| Apparaatbediening en gegevenstoegang (Toegankelijkheid in sommige versies) | Transcripties automatisch invoegen in het tekstveld van de huidige app | Vindt invoervelden die geen wachtwoordveld zijn en voegt tekst in via toegankelijkheids-API's of `Cmd+V`. Zonder toestemming wordt de transcriptie nog steeds gekopieerd. |
| Microfoon | Spraakinvoer of studiomicrofoon inschakelen | Legt de geselecteerde microfoon vast voor opname of ingeschakelde monitoring. |
| Spraakherkenning | Opgenomen spraak naar tekst omzetten | Verwerkt alleen actief opgenomen spraak. Spraakinvoer vereist zowel Microfoon als Spraakherkenning. |
| Volledige schijftoegang | Mail bekijken als Mail.app niet draait | Leest de lokale index in `~/Library/Mail` voor accounts, afzenders, onderwerpen, samenvattingen, tijden en leesstatus. Dit pad vereist toestemming. |
| Automatisering | Mail.app-berichten lezen, schrijven, beantwoorden, markeren of verwijderen; Apple Notities lezen en schrijven | Laat zisla de bijbehorende systeemapps aansturen. Mail- en Notitiestoestemming kunnen apart worden ingetrokken. |
| Agenda's; Herinneringen | De agendamodule gebruiken | Leest en beheert afspraken en herinneringen met afzonderlijke rechten. |
| Locatievoorzieningen | Weer voor huidige locatie | Vraagt de locatie eenmaal zonder continue tracking. Handmatig toegevoegde locaties vereisen geen locatietoegang. |
| Camera | De spiegel openen of cameravoorvertoning/opname in de studio inschakelen | Gebruikt de gekozen camera zolang de functie actief is. |
| Invoercontrole | Toetsenbordgeluiden, typstatistieken, toetsenbordreiniging en sneltoetsen met alleen modificatietoetsen of muiszijtoetsen | Observeert gebeurtenissen voor de ingeschakelde functie; typstatistieken blijven lokaal. Gewone globale sneltoetsen vereisen dit recht niet. |
| Bluetooth | Accessoirebatterijen onder Systeem → Batterij bekijken | Leest alleen openbare batterijniveaus van verbonden of gekoppelde apparaten. |
| Scherm- en systeemaudio-opname (Schermopname in oudere versies) | Schermafbeeldingen, venstervoorbeelden, opnames, audiogolfvormen en appmixer | Leest schermbeelden en geselecteerde audiobronnen. Opnames bewaren ingeschakelde bronnen lokaal; de mixer vereist macOS 14.4+. |
| Meldingen | Pomodoro-waarschuwingen | Speelt één geluidssignaal en toont een lokale melding wanneer de timer eindigt. |
| Door gebruiker geselecteerde mappen (geen handmatige toestemming) | Overdracht, import, export en downloadmap kiezen | De bestandskiezer geeft toegang tot de gekozen map. Volledige schijftoegang is hiervoor niet nodig. |

Een ingetrokken recht schakelt alleen de bijbehorende functie uit. Als een functie na wijziging nog niet werkt, sluit zisla, open het opnieuw en probeer het nogmaals.

De [macOS-gids](mac/README.md#rechten-en-privacy) beschrijft alle rechten en het netwerkgedrag.

## Documentatie

| Document | Doel |
| --- | --- |
| [macOS-ontwikkelgids](mac/README.md) | Modules, AI, bouwen, testen, prestaties in JSONL voor debug/release, rechten en systeemgrenzen. |
| [Websitegids](../../../web/README.md) | Lokale ontwikkeling, productiebuilds en huidige downloadlinks. |
| [Introductiefilmgids](../../../promo/README.md) | Remotion-voorvertoning, rendering, composities, muziek en assetlicenties. |
| [Architectuur en prestaties](mac/Docs/architecture.md) | Bovenrand, vensters, gelijktijdigheid, media en downloadveiligheid. |
| [CLI-integratiereferentie](mac/Docs/cli-reference.md) | `zislactl`-providers, opdrachten, velden en afsluitcodes. |
| [Ondertekening en releases](mac/Docs/releasing.md) | Ondertekenen, notarissen, DMG's, updatekanalen en releasecontrole. |
| [Bijdragegids](CONTRIBUTING.md) | Ontwikkelomgeving, branches, commits en pullrequestvereisten. |

## Bijdragen

Issues en pullrequests zijn welkom. Lees eerst de [bijdragegids](CONTRIBUTING.md). Meld beveiligingsproblemen privé via [GitHub Security Advisories](https://github.com/wzz6423/zisla/security/advisories/new) in plaats van een openbare issue te openen.

## Licentie

[PolyForm Noncommercial License 1.0.0](../../../LICENSE.md). Niet-commercieel gebruik is toegestaan; verkoop van deze software en ander commercieel gebruik niet.
