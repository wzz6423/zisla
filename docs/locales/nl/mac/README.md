# zisla voor macOS

Afbeeldings-, PDF- en audiotaken tonen passende animaties: een sluitend slot voor versleuteling, een stempel voor watermerken, krimpende inhoud voor compressie en veranderende golfvormen voor audiobewerking. Voortgangstellers blijven zichtbaar. Verminder beweging toont een stilstaande illustratie. Voer in de hoofdmap van de repository `ZISLA_DEBUG_MOTION=processing make update` uit om Instellingen te openen met Afbeeldingstools geselecteerd. Elke bewerkingspagina toont de eigen verwerkingsanimatie. Wissel in de zijbalk tussen afbeeldings-, PDF- en audiotools om alle 49 animaties te bekijken. Deze modus verwerkt geen bestanden. Voer `make update` zonder variabele uit om normaal gedrag te herstellen.

**Nederlands** | [English](../../../../mac/README.md) | [简体中文](../../../../mac/README.zh-CN.md) | [Andere talen](../../README.md)

Deze map bevat de macOS-implementatie van zisla. Beweeg naar het midden van de bovenrand om het eiland te openen en weg om het te verbergen. AppKit `NSPanel`, SwiftUI en gebeurtenisgestuurde diensten vermijden een permanent transparant raakvenster en een renderlus in verborgen toestand.

Deze functies weerspiegelen de huidige broncode, inclusief nog niet uitgebrachte ontwikkelingen. Raadpleeg de uitgaveopmerkingen van je geïnstalleerde versie voor de beschikbaarheid.

Swift-targets, bundle-ID, lokale gegevensmap en `zislactl` gebruiken de zisla-identificatie. Updates migreren gegevens en voorkeuren uit eerdere versies automatisch.

macOS 14 en later zijn ondersteund. macOS 26 gebruikt Liquid Glass; macOS 14/15 gebruiken het native systeemmateriaal.

Bij het openen van Instellingen verschijnt een smalle schuifbalk als de inhoud van de zijbalk buiten het zichtbare gebied valt. De schuifbalk blijft verborgen als alle inhoud in het gebied past. Kies Stop onderaan de zijbalk van Instellingen. Openstaande typestatistieken en activiteiten voor het dagoverzicht worden opgeslagen voordat de app sluit. Als het opslaan mislukt, blijft de app open zodat je het opnieuw kunt proberen.

## Functies

### 12 eilandmodules

Wanneer een andere app de microfoon gebruikt terwijl deze is gedempt, toont het eiland kort de gedempte status.

Vink op dezelfde Qoder-regel ‘Internationaal’ en ‘China’ afzonderlijk aan. De titel, het invoerveld en de knoppen voor elke website blijven op één regel. Tijdens het scrollen worden uitgevouwen rijen bovenaan iets kleiner en onderaan iets groter. ‘Verminder beweging’ schakelt dit effect uit.

| Module | Geïmplementeerde mogelijkheden |
| --- | --- |
| Home | Bundelt op aanvraag huidige Pomodoro, eerste actieve AI-taak, native downloads en voortgang van meerdere browserdownloads. |
| Toetsenbordgeluiden en statistieken | 20 ingebouwde klanken; lokale typstatistieken zijn apart schakelbaar, met trends, app-tijdlijn en kaart per toets. |
| Overdracht | Sleep bestanden, media of links naar boven om ze te bewaren, in Finder te tonen of te delen. Bewaarde schermafbeeldingen hebben blauwe dubbelbrede kaarten en een eigen categorie voor kopiëren, PNG-export en verwijderen. Comprimeer geselecteerde bestanden/mappen naar ZIP, wijzig of converteer afbeeldingen met Afbeeldingstools en stuur geslaagde resultaten terug. Importeer afbeeldingen, video en audio in de opnamebibliotheek met behoud van huidig project en tijdlijn. Slim afschermen vindt de geselecteerde gevoelige tekst lokaal op deze Mac en bedekt die met vervaging of mozaïek. Pas de sterkte aan; vervaging start op gemiddeld. Mozaïek vervangt het bedekte gebied door ondoorzichtige synthetische blokken zonder originele pixels te bemonsteren. |
| Klembord | Doorzoekbare lokale geschiedenis, filters voor afbeelding, URL en bestand en favorieten; geschiedenis en Snelle acties (inclusief lokale linkdetectie) hebben aparte schakelaars. Nieuwe afbeeldingen krijgen lokale tekstherkenning: vind het origineel via tekst of klik rechts voor herkennen/kopiëren. Lopende herkenning is annuleerbaar; achtergrondherkenning kopieert niet automatisch. |
| AI-monitor | Verzamelt taken, status, tokentrends, bijdragekaarten en zijmeldingen uit ondersteunde CLI's, desktopapps en IDE's. |
| Downloads | `yt-dlp` voor video/audio; zonder `ffmpeg` verpakt AVFoundation compatibele sporen en is een alleen-lezen Bilibili-alternatief beschikbaar. Downloads tonen de voortgang in procenten en een golfanimatie bij voltooiing. |
| Agenda | Weer voor huidige en maximaal zes opgeslagen locaties; afspraken en herinneringen bekijken, maken, verwijderen en herinneringen voltooien. Het tijdstip van de weerupdate staat in de kop, links van de vernieuwknop. Bij onvolledige weergegevens vullen andere bronnen het meest volledige resultaat aan; beschikbare gegevens blijven behouden als de rest niet kan worden opgehaald. |
| Mail | Geselecteerde Mail.app-accounts voor inbox, gelezen markeren, antwoorden, schrijven en naar prullenmand verplaatsen. De inbox wordt elke 5 minuten op de achtergrond vernieuwd. De bulkactie markeert de berichten in de huidige lijst als gelezen. De maillijst scrolt alleen verticaal; lange afzenders, onderwerpen en voorbeelden worden aan het regeleinde afgekapt. Als de lijst kan scrollen, blijft de schuifbalk zichtbaar zonder de regelbreedte te wijzigen. Als het geselecteerde bericht nog in de lijst staat, zie je het weer wanneer je het eiland opent. |
| Notities | Apple Notities is de enige bron voor Markdown-notities bekijken, bewerken, maken en verwijderen, met voorvertoning en automatisch terugschrijven. |
| Appvolumemixer | Volume en dempen per spelende app op macOS 14.4+, met onthouden volume; vereist Systeemaudio-opname. |
| Hulpprogramma's | Pomodoro met één signaal en lokale melding, wakker houden, inactieve sluimerstand voorkomen, scherm/toetsenbordreiniging, teleprompter, cameraspiegel en bevestigd legen van prullenmand. De timernaam geldt alleen voor de huidige sessie en keert terug naar de standaardnaam na afloop of annulering. Op het ingeklapte eiland geeft een zon aan dat het scherm aan blijft. Een laptop geeft aan dat de Mac bij inactiviteit niet in de sluimerstand gaat. Met Houd scherm wakker schakel je de systeeminstelling voor de sluimerstand uit. Als je de functie uitschakelt terwijl de timer om de Mac wakker te houden niet loopt, gaat die instelling weer aan. De instelling blijft actief na het afsluiten van zisla; open zisla opnieuw en schakel de functie direct uit om de normale sluimerstand te herstellen. Instellingen → Functies → Hulpmiddelen en monitoring. Schakel ‘Hulpmiddelen’ in om ‘Mac en scherm wakker (timer)’ te gebruiken; er is geen aparte schakelaar. Open Hulpmiddelen en klik op ‘Mac en scherm wakker (timer)’. Kies de duur en klik op ‘Start’. De standaardduur is 30 minuten. Bekijk de resterende tijd in Hulpmiddelen. De timer houdt het scherm aan en voorkomt slaapstand bij inactiviteit of met gesloten deksel als je ‘Houd scherm wakker’ uitschakelt. Klik op × om eerder te stoppen of laat de timer aflopen. Geef toestemming als om beheerdersrechten wordt gevraagd. Het ingebouwde scherm kan uitgaan als je het deksel sluit. De timer herstelt de slaapstandinstelling die hij heeft gewijzigd wanneer hij afloopt, je hem annuleert, je de functie uitzet of je zisla afsluit als ‘Houd scherm wakker’ uitstaat. |
| Systeem | CPU, GPU, geheugen, schijf, netwerk, temperatuur, ventilatoren, geheugen vrijmaken en veilige caches/logs/tijdelijke gegevens scannen; batterijgezondheid en accessoireniveaus. | Grafieken laden het gekozen datumbereik; exports behouden de volledige geschiedenis. Stel automatisch wisselen van energiemodus in via Instellingen → Systeemstatus en opschonen → Energiemodus. |

Net als de spiegel sluit je de teleprompter met de knop × rechtsboven. Bij het sluiten van de spiegel of teleprompter vervaagt de inhoud van het hulpmiddel en verschijnt de eilandinhoud geleidelijk. Het oppervlak blijft horizontaal gecentreerd terwijl de breedte en hoogte veranderen. Als Verminder beweging aanstaat, wisselt de inhoud direct. Zowel de teleprompter in Hulpmiddelen als in de Opnamestudio ondersteunt optioneel spraakvolgen in drie modi via het menu naast de knop: Alleen spraak, Spraak + liplezen en Alleen liplezen. Audiomodi geven op macOS 26+ voorrang aan systeemdicteren met script-contextversterking (automatische terugval op `SFSpeechRecognizer`), met traditioneel-naar-vereenvoudigd normalisatie, pinyin-homofoon- en fuzzy-matching, progressief herstel voor lange scripts en naadloze automatische herstart. Liplezen-modi gebruiken LipSense met een doorlopend cameravenster (in gecombineerde modus alleen spraak als LipSense uitstaat, een model ontbreekt of cameratoegang is geweigerd). Microfoon-, spraakherkennings- en cameratoestemming worden pas gevraagd bij het starten van de gekozen modus; audio en video worden nooit opgeslagen. Inschakelen pauzeert automatisch scrollen met vaste snelheid (en omgekeerd), pauzeert bij stilte, respecteert Verminder beweging en herankert alleen bij echt handmatig scrollen.

**Systeembediening voor audio en video**

Instellingen → Systeeminstellingen voor audio en video

De schakelaars staan standaard aan. Gebruik ‘Instellingen → Functies → Appvolumemixer’ om de hele functie in of uit te schakelen. Beheer elke instelling afzonderlijk op deze pagina, inclusief het appvolume. Schakel DDC/CI in via het menu van het externe beeldscherm. De mixer toont de helderheids- en volumeregelaars die het scherm en de aansluiting ondersteunen. Kies bij ‘Weergavestijl’ ‘Ingeklapt’ of ‘Compact uitgeklapt’ voor de volume- en helderheidsindicator. Toetsenbordverlichting en Caps Lock hebben elk een schakelaar. macOS verwerkt de toetsen als het eiland de indicator niet kan tonen. Elke app toont het pictogram, de naam, de volumeregelaar en de dempknop op één rij. Externe schermen tonen volume links en helderheid rechts op dezelfde rij. Volume- en helderheidsindicatoren volgen de prioriteit ‘Tijdelijke tip’. Ze vervangen tijdelijk ingeklapte inhoud met een lagere prioriteit op het betreffende scherm en herstellen die zodra de indicator verdwijnt. Zowel Inkepingsmodus als Dynamic Island-modus wordt ondersteund.

Druk op Control–Option–Command–X om de microfoon te dempen of weer aan te zetten. Leg desgewenst in hetzelfde onderdeel een nieuwe sneltoets vast. Opgeslagen sneltoetsen blijven behouden. Voor het vervangen van de volume- en helderheidsindicator zijn Invoermonitoring en Toegankelijkheid vereist. Toetsenbordindicatoren gebruiken Invoermonitoring. Systeemaudio-opname is vereist voor de appmixer. Bekijk de machtigingen en open Systeeminstellingen via Instellingen → Machtigingen. De ring onder Instellingen → Toestemmingen toont het aantal verleende toestemmingen ten opzichte van het totaal. Meldingen over camera- en microfoongebruik verschijnen op het ingeklapte eiland. Meldingen lezen alleen of een apparaat actief is. Een rood doorgestreepte microfoon bevestigt dat de standaardinvoer is gedempt. Met de mixer open en de microfoondemping ingeschakeld maakt eerder verleende microfoontoegang een horizontale niveaumeter die oplicht met het stemvolume en niet-bereikte streepjes grijs laat mogelijk. De opname stopt bij sluiten van de pagina, uitschakelen van de bediening, dempen, schermvergrendeling of intrekken van toestemming. Er wordt geen audio opgeslagen. De meter vult de beschikbare breedte van de rij met smalle streepjes. Gebruik het microfoonpictogram om het geluid te dempen of weer in te schakelen. De melding voor microfoongebruik toont links een wit pictogram en rechts alleen “In gebruik”, zonder sluitknop. Korte onderbrekingen in de activiteitsstatus laten de melding niet opnieuw verschijnen. Als het eiland is uitgeklapt, verschijnt de bevestiging van dempen of inschakelen binnen het eiland. De microfoonindicator toont de invoerstatus: uit wanneer gedempt en aan wanneer het dempen is opgeheven.

Bij aanpassing van de toetsenbordverlichting toont het eiland de helderheid. Het toetsenbord moet het uitlezen van dit niveau ondersteunen. Bij het schakelen van Caps Lock toont het eiland de aan- of uitstand.
- ‘Systeemmeldingen spiegelen’ (standaard uit, onder Instellingen → Info → Overig) spiegelt macOS-meldingsbanners van andere apps via gebeurtenisgestuurde toegankelijkheidsmachtiging zonder polling in het Dynamic Island. Klik om de bron-app te openen of op × om te sluiten; eigen meldingen van Zisla worden uitgesloten. De uitgeklapte Startpagina bewaart recente meldingen 30 minuten (gepauzeerd zolang uitgeklapt), stapelt en klapt meldingen van dezelfde bron uit en biedt een knop om alles te wissen in de Start-werkbalk.

### Overdracht via lokaal netwerk

1. Overdracht via lokaal netwerk staat standaard aan. Je kunt dit uitschakelen via Instellingen → Info → Overig → Legplank. Klik in de overdrachtsbak met rechts op een bestand, map of bewaarde schermafbeelding, of open Acties na het selecteren van meerdere onderdelen. Kies Overdracht via lokaal netwerk en voer een geldigheid van 1 tot 60 minuten in (standaard 10). Klik op Delen starten. Het deelvenster opent in het midden van het scherm onder de aanwijzer en blijft gecentreerd wanneer de inhoud van grootte verandert.
2. Klik op Link kopiëren om de URL te delen. Scan op een iPhone, Android-apparaat of Windows-pc op hetzelfde vertrouwde lokale netwerk de QR-code. Je kunt ook de gekopieerde link in een browser openen. Klik op Downloaden. Een map of meerdere onderdelen worden als ZIP gedownload.

Je kunt de link tot de vervaltijd opnieuw gebruiken. Als een van de apparaten de verbinding met het lokale netwerk verliest, is de link onbereikbaar. Als beide apparaten voor de vervaltijd opnieuw verbinding maken met hetzelfde netwerk en de Mac hetzelfde adres houdt, kan de link weer werken. Klik op de sluitknop in de titelbalk, druk op Esc of schakel de functie uit om de link in te trekken. Bestanden gaan via onversleuteld HTTP.

### Op volgorde plakken

Verzamel tekst, afbeeldingen en bestanden, inclusief duplicaten, en plak ze één voor één in kopieervolgorde. Op volgorde plakken staat standaard uit. Na het verzamelen en telkens als je iets plakt, toont het Dynamic Island een voorvertoning van het volgende item en het aantal resterende items.

Schakel Op volgorde plakken in via Instellingen → Functies → Media en bestanden. Pas de sneltoetsen aan via Instellingen → Info → Overig.

1. Druk één keer op de sneltoets ‘Verzamelen starten of stoppen’ of kies ‘Verzamelen starten’ via het zisla-symbool in de menubalk.
2. Kopieer de items in de gewenste volgorde en druk daarna nogmaals op dezelfde sneltoets of rond het verzamelen af via de menubalk. Het Dynamic Island meldt het begin en einde van het verzamelen en elke toevoeging aan de wachtrij.
3. Focus een bestemming die plakken ondersteunt en kies per item ‘Volgend item plakken’ in de menubalk of druk eenmaal op de sneltoets. Gebruik de menubalk of je sneltoets voor ‘Wachtrij wissen’ om resterende items te wissen.

De standaardsneltoetsen zijn ⌃⇧⌘D voor ‘Verzamelen starten of stoppen’, ⌃⇧⌘P voor ‘Volgend item plakken’ en ⌃⇧⌘R voor ‘Wachtrij wissen’. Elke sneltoets vereist Control, Shift, Command en een vrije letter en kan op elk moment worden gewist. Ongeldige, conflicterende of niet-beschikbare sneltoetsen worden automatisch gewist en gemeld in de Dynamic Island. Command+V blijft de systeemsneltoets voor plakken. Plakken vereist macOS-toegang tot Toegankelijkheid. Command+V plakt in het huidige invoerveld, ook in wachtwoordvelden en aangepaste editors. Bij het verzamelen worden bronapps die zijn uitgesloten in Snelle acties en als privé of tijdelijk gemarkeerde kopieën overgeslagen.

Snelle acties voor gekopieerde inhoud pauzeren tijdens het verzamelen en worden hervat wanneer je na afloop opnieuw kopieert. De wachtrij staat in het geheugen en wordt geleegd als je de functie uitzet. Wijzigt het doel of klembord vóór verzending, of mislukt verzending, dan blijft het item beschikbaar. Een nieuwere kopie krijgt voorrang. Tussen klembordcontroles overschreven kopieën kunnen niet worden hersteld.

### Functies over modules heen

- **Vastgemaakt op het bureaublad** — Instellingen → Functies → Venster → Vastgemaakt op het bureaublad. Klik met de rechtermuisknop op een item in ‘Legplank’, ‘Klembordgeschiedenis’, ‘Snelle notities’ of ‘Agenda-evenementen’ en kies ‘Vastmaken op het bureaublad’. Sleep de kaart aan de bovenkant. Sleep de greep rechtsonder of een rand van de kaart om het formaat te wijzigen. Afbeeldingen behouden hun oorspronkelijke verhoudingen. Sleep de voorvertoning van een vastgemaakt bestand naar de Finder of een andere app. Selecteer tekst in de kaart en druk op Command+C om die te kopiëren. Klik op een kaart om deze te benadrukken. Klik op een lege plek op het bureaublad om alle kaarten te benadrukken. Als transparantie actief is, gebruiken de kaarten bij terugkeer naar een appvenster Liquid Glass op macOS 26 of nieuwer en matglas op eerdere versies. Verkorte voorbeelden tonen het begin en het einde van de tekst. Klik op de kaart en scrol binnen de kaart om de hele tekst te lezen. Kies ‘Bewerk’ om de volledige inhoud te bewerken. Druk bij het bewerken van kaarttekst op Command+S of Command+Return om te bewaren of op Esc om te annuleren. Kopieer met Command+C en plak met Command+V. Maak ongedaan met Command+Z en voer opnieuw uit met Command+Shift+Z. Kies ‘Altijd op voorgrond’ om de kaart voor appvensters te houden. Kies ‘Niet meer bovenaan houden’ om de kaart terug te zetten op het bureaublad. Kies ‘Sluit’ om een kaart te verwijderen. Zet ‘Vastgemaakt op het bureaublad’ uit om alle kaarten te verbergen en weer aan om ze terug te zetten. Druk op Command+W om de kaart te sluiten. Als je wijzigingen in een klembordkaart opslaat, wordt de kaart bijgewerkt en verschijnt er een nieuw item in de geschiedenis. Wijzigingen aan planktekst, notities en agenda-items komen in het oorspronkelijke item. Afbeeldingen, video’s en andere bestanden zijn alleen-lezen.
- **Nu afgespeeld:** MediaRemote toont hoes, titel, voortgang, scrollende tekst en bediening, inclusief knoppen om terug en vooruit te springen (standaard 15 s; 5, 10, 15, 30, 60 s of uit via Instellingen → Systeeminformatie → Spronginterval); Core Audio vindt de werkelijke bronapp als alternatief. Gepauzeerde, gestopte en gedempte bronnen zijn verborgen. In ingeklapte weergave valt de detailmodus automatisch terug op de compacte modus zonder gesynchroniseerde songtekst of bij video. Als globale MediaRemote-metadata ontbreken of naar een andere app verwijzen, bevraagt zisla de actieve audio-app op bundel-ID om de titel van de afgespeelde inhoud te tonen voordat naar de appnaam wordt teruggevallen.
- **Bluetooth-bediening en vergrendelscherm:** CPU → Apparaatbatterij biedt snel verbinden/verbreken en runtime gedetecteerde AirPods-luistermodi (ruisonderdrukking, transparantie, adaptief, uit) met Bluetooth-toestemming zonder extra polling. Instellingen → Meldingen en welzijn voegt losse schakelaars toe—alleen zichtbaar wanneer ‘Vergrendelscherm-info’ is ingeschakeld onder Instellingen → Functies → Info en meldingen—voor de Pomodoro-kaart (standaard aan, zonder eigen namen), AI-taakstatus (standaard uit, alleen pictogram, status en aantal) en Bluetooth-batterijbadges (standaard aan).
- **Browserdownloads:** bron en voortgang voor Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera en Arc in Home, ingeklapte toestand en zijmeldingen. Een `.crdownload`-bestand in de tijdelijke systeemmap is op zichzelf geen reden om een downloadkaart te tonen.
- **Spraakinvoer:** schakelen of ingedrukt praten, eigen globale sneltoetsen, systeemspraakherkenning, lokale/externe tekstverwerking en lokale opnamegeschiedenis. De optionele officiële plug-in ‘LipSense’ (`dev.zisla.lip-reading`, standaard uit) draait afzonderlijke lokale lipleesmodellen voor Engels en Mandarijn. LipSense voert de INT8 ONNX-inferentie lokaal uit en ontlaadt inactieve modellen automatisch. Stel de sneltoets en opnamemodus in via Instellingen → Spraakinvoer. Schakel LipSense eenmalig in via Instellingen → Plugins. De pagina Spraakinvoer toont de combinatiestatus en modelbediening. Systeemspraakherkenning ondersteunt Chinees en Engels. LipSense biedt modellen voor liplezen in beide talen. Het Chinese model is ongeveer 1,1 GB groot en mag alleen voor niet-commercieel onderzoek worden gebruikt. Voor het lipleesmodel en de woordenlijst probeert zisla eerst ModelScope als de Mac-regio op het Chinese vasteland staat, en anders Hugging Face. Mislukt de download, dan probeert zisla de andere bron. Download het model via Instellingen → Spraakinvoer. De download gaat door als je de instellingen sluit. Volg de voortgang op een aparte kaart op het tabblad Start van het Dynamic Island Kies bij Instellingen → Spraakinvoer een herkenningstaal of volg het systeem. Download elk lipleesmodel afzonderlijk. Zodra het passende model is geïnstalleerd en cameratoegang is verleend, combineert LipSense audio en liplezen in globale spraakinvoer, Glider en Luma / Orbit. Instellingen voor Spraakinvoer bieden ook een standaardmodus en optionele sneltoetsen voor gecombineerd, alleen spraak en alleen liplezen. De Mandarin-gewichten zijn uitsluitend bestemd voor niet-commercieel onderzoek. Ondersteunt ook directe spraakvertaling (doeltaal en eigen sneltoets (standaard ⌥T); gebruikt een ingesteld spraakmodel en valt anders automatisch terug op ingebouwde/systeemvertaling, toont een vertaalbadge op het Dynamic Island en bewaart origineel en vertaling in de geschiedenis) en stijl per app (alleen getoond onder het spraakmodel wanneer een AI-model is geselecteerd; koppeling via bundle-ID van de actieve app bij opnamestart met Standaard getrouw, Informele chat, Formele e-mail, Technische code, Beknopte notitie of Aangepast tot 300 tekens als onbetrouwbare hint).
- **Snelle acties:** na kopiëren toont een kleine eilandmelding voorvertoning en acties voor links openen, Finder, zoeken met gekozen zoekmachine, vertalen, rekenen, agenda uit datums en lange tekst/afbeeldingen opslaan. Na browserdownload of AirDrop opent dezelfde toets de map, onafhankelijk van de voortgangschakelaar. Herkent URL's, paden, mail, telefoon, CSS-kleuren met voorbeelden, sommen, datum/tijd, tekst in andere taal, code, tekst met tellingen, afbeeldingen met miniaturen en bestandsverwijzingen. Toegang via knoppen, aanvullende standaard `Command+N` of ingestelde modificatietoets/muiszijtoets. Optioneel links vasthouden plus rechts klikken kopieert, standaard uit; appuitsluitingen, typen en lichte herinneringsmodus zijn instelbaar.
  “Melden wanneer macOS een app niet kan openen” staat standaard aan en vereist toestemming voor Toegankelijkheid.
  Kies de zoekmachine bij Instellingen → Snelle acties → Zoekmachine. Als in macOS het vasteland van China als regio is ingesteld, is Yuanbao Zoeken de standaard. In andere regio’s is dat Google. Bij een update blijft je opgeslagen keuze behouden.
  Snelle acties ondersteunen ‘Snelle notities- en klembordovereenkomst’: bij het kopiëren van een trefwoord zoeken ze volgens de gekozen Overeenkomstprioriteit in Instellingen → Snelle acties (Eerst Snelle notities of Eerst klembord) naar items met die tekst in Snelle notities en de klembordgeschiedenis (exacte zelfmatches worden uitgesloten). De standaardactie kopieert de treffer zonder opnieuw te triggeren naar het klembord, zodat je deze zelf kunt plakken.
- **CLI en Skills:** detecteren, installeren, bijwerken, verwijderen en lokale Skills beheren in Instellingen.
- **Desktophuisdieren:** Bekijk ingebouwde en geïmporteerde dieren via Instellingen → Huisdier. ‘Vast huisdier’ toont steeds hetzelfde dier. ‘Willekeurig wisselen’ loot standaard uit alle dieren. Beperk de selectie via ‘Huisdieren voor de loting’. Standaard wisselt het dier om middernacht lokale tijd. Kies bij ‘Wisselinterval’ voor ‘Aangepast’ om een duur van 1 seconde tot 99:59:59 in te stellen. De beginwaarde is 1 uur. Plaats je huisdier links of rechts van het eiland. Als je het eiland op één scherm uitklapt, blijven de huisdieren op de andere schermen op hun plek. Bekijk een voorbeeld van het eerste frame voordat je een huisdier importeert. De huisdieren blijven zichtbaar in een raster met 6 kolommen, met geïmporteerde dieren vooraan en verticaal scrollen binnen een gebied van 300 punten hoog. Importeer dieren bovenaan dit gebied en verwijder geïmporteerde dieren via hun kaarten. Geselecteerde kaarten gebruiken hetzelfde neutrale Liquid Glass als de weergave-instellingen. De interne schuifbalk blijft zichtbaar en de boven- en onderrand gebruiken dezelfde vervagings- en schaaleffecten als de instellingenpagina. Bij willekeurig wisselen staat Wisselinterval direct onder Huisdiermodus, gevolgd door de zijdekiezer. Bij willekeurig wisselen wordt Selecteer alles gewijzigd in Deselecteer alles zodra alle dieren zijn geselecteerd. Een lege selectie verbergt het huisdier totdat je er weer een selecteert.
- **Updates:** Release/Preview vraagt eenmaal per start de openbare landcode. `CN` controleert ondertekende Gitee-feed en probeert eenmaal GitHub; andere landen andersom. Fout behoudt Gitee eerst. Sparkle downloadt, verifieert, installeert en herstart. Kanaal geldt voor automatische/handmatige checks. Automatische versiecontroles voor de app en CLI’s draaien dagelijks; CLI’s delen één schema. Handmatige controles blijven beschikbaar. Instellingen → Feedback en updates brengt feedback, GitHub- en Gitee-links, het updatebeleid, versiegegevens en updateacties samen. De tijdlijn met versieopmerkingen op deze pagina toont 3 versies per pagina, met tekst in de gekozen taal uit alle 17 talen. Na een update verschijnt alleen een korte melding; open deze pagina om de opmerkingen te lezen, zonder dat bij het opstarten automatisch een venster verschijnt. Klik op × om de download te annuleren. Kies ‘Herstart om de update te voltooien’ zodra de update klaar is. Kies ‘Controleer op updates’ in de compacte bediening op deze pagina en daarna ‘Update downloaden’ als er een nieuwe versie is; controleren, downloadvoortgang en herstart blijven op deze pagina, zonder afzonderlijke updatevensters.
- **Uiterlijk en bediening:** systeem/licht/donker, transparant/mat, vastgezet uitklappen, meerdere schermen, Spaces en externe schermen zonder notch. Als de browser het volledige scherm vult, beweeg je de aanwijzer over het eiland om het in dezelfde Space uit te klappen. ‘Zwevende eilanden in ingeklapte stand’ staat standaard uit. Bij de notch of camerapositie verschijnen tijdelijke meldingen, quota en downloadvoortgang in capsules aan weerszijden. Elke kant heeft maximaal één capsule. Het dempen van de microfoon is een tijdelijke melding die de prioriteit van tijdelijke herinneringen volgt en na de bestaande feedbackduur automatisch verdwijnt. Een gedempt apparaat krijgt geen permanent pictogram. Langlopende AI-taken en media blijven in het hoofdeiland. Beide quotaweergaven tonen het pictogram van de aanbieder in het midden van de ring. Compact toont alleen de ring en het pictogram; gedetailleerd toont ook de waarden. Het huisdier schuift aan zijn eigen kant naar buiten. De capsules splitsen en versmelten in iPhone-stijl via verbindingen die van het dikkere hoofdeilanduiteinde naar de capsule versmallen, gespiegeld aan beide kanten, en blijven zichtbaar in schermafbeeldingen. Alle zwevende eilanden en tijdelijke verbindingen nemen het gekozen ingeklapte materiaal over — zwart, matglas of Liquid Glass — inclusief de keuze per scherm.
- Onder Instellingen → Algemeen → Dynamic Island-stijl biedt ‘Dynamic Island-uiterlijk’ de opties ‘Skeuomorf’ en ‘Plat’ (standaard); Skeuomorf biedt een mechanische timer met een metalen trommel met schaalverdeling en een vaste wijzer, instelbaar door slepen of scrollen, terwijl knoppen hun strakke vorm behouden met subtiele glasschaduw, zachte lichtaccenten bij aanwijzen of activeren en een ingedrukt uiterlijk bij indrukken; de glans blijft ingetogen. Met de trommel kan de duur niet worden gewijzigd terwijl de timer loopt of gepauzeerd is. ‘Scherm schoonmaken’ verspreidt zwart vanaf de klik over het hele scherm (direct bij Verminder beweging); ‘Houd scherm wakker’ behoudt skeuomorf de zon en tekst links en een diffuse gouden lichtstroom rechts, met subtiele doorlopende beweging alleen wanneer ingeschakeld en stilstand bij Verminder beweging. In de skeuomorfe Toolbox zijn de pictogrammen voor schermreiniging, toetsenbordreiniging, bestandsopruiming en prullenbak in rust zuiver wit. De binnenkant van de scherm-, toetsenbord- en prullenbakpictogrammen blijft transparant tot aanwijzen, activering of een animatie.
- **Standaarden:** nieuwe installaties activeren modules. Functie, compacte indicator, zijmelding, menubalkstatistiek en updategedrag zijn apart instelbaar; bestaande configuraties blijven behouden.
- Als meerdere schermen zijn aangesloten, kun je onder Instellingen → Algemeen → Schermmodi per scherm de Dynamic Island-modus (camerapositie of eigen positie), notch-modus of verbergen kiezen. Met één scherm is deze instelling verborgen en geldt de algemene weergave; na opnieuw aansluiten worden de opgeslagen scherminstellingen hersteld. Uitklappen, snelle acties, opnemen en tijdelijke berichten vervangen alleen het eiland op hun eigen scherm. Je kunt apart kiezen op welke schermen activiteitsmeldingen verschijnen. Kies per scherm waarop het eiland zichtbaar is het materiaal voor de ingeklapte toestand: zwart, matglas of Liquid Glass. Schermen zonder eigen materiaalkeuze gebruiken het algemene materiaal.
- Zet in Instellingen → Meldingen en welzijn ‘Toon eiland in rust’ aan om tussen activiteiten een eiland met het gekozen materiaal voor de ingeklapte toestand te zien in de inkepingsmodus of op de camerapositie. Zet de optie uit om het eiland in rust te verbergen. Eilanden op een eigen positie blijven zichtbaar. Bij verschillende indelingen toont de instelling de schermen waarop ze van toepassing is.

### Afzonderlijk gereedschap en werkstromen

- **Plug-incatalogus:** Zoek op de pagina Instellingen → Plug-ins naar officiële links en links van derden op naam, ID of URL. De catalogus staat in `mac/Resources/PluginDirectory.json`. Importeer een map of ZIP-bestand. Kies Uitproberen om het bericht uit het manifest te lezen of Verwijder om de lokale registratie te wissen. Plaats `plugin.json` in de hoofdmap van de plug-in. In een ZIP kan het manifest direct of in één bovenliggende map staan. Plug-ins van derden met een link naar een GitHub-, Gitee-, GitLab-, Codeberg-, Bitbucket- of GitCode-repository tonen naast hun acties een Star-knop die de repositorylink opent. De pagina biedt ook categoriefilters (AI, Productiviteit, Ontwikkeling, Media, Systeem, Hulpprogramma’s), een detailvenster, optionele metadata (`summary`, `category`, `tags`, `capabilities`). **Live-activiteit** is beschikbaar als standaard uitgeschakelde officiële plug-in (categorie Ontwikkeling): schakel deze in via Instellingen → Plug-ins om de eigen instellingenpagina te openen met optionele loopback HTTP-API op `127.0.0.1`, tonen/kopiëren/roteren van het Bearer-token en inklapbare verbindingsgids (`live-activity.sock` `0600` en meegeleverde `Contents/Helpers/zislactl`).
- **Glider (officiële plug-in, standaard uit):** Schakel Glider (voorlopige naam) in via Instellingen → Plug-ins. Gebruik standaard ⌃⇧A voor spraak, ⌃⇧B voor tekst en ⌃⇧C om een doel te selecteren. Het invoerveld staat in het midden onder het Dynamic Island. Het invoerveld voorspelt je volgende actie op basis van lokale context en geschiedenis; druk op Tab om in te vullen. Op een Mac met Apple silicon en macOS 27 of nieuwer download je Qwen3-VL 2B via Instellingen → Glider. Op het tabblad Start van het Dynamic Island heeft elke download een eigen voortgangskaart. Glider opent de opgegeven app en controleert voor elke stap het beeld en de toegankelijke bedieningselementen van het doelvenster. Bekijk de status van Glider onder AI-info → Taak uitvoeren. Kies een lokaal model of een API-sleutelkanaal met beeldondersteuning om je Mac via tekst of spraak (`⌘D` als het paneel focus heeft) te begeleiden of te bedienen. Vereist machtigingen voor Schermopname en Toegankelijkheid. Het model ontvangt alleen een afbeelding van het doelvenster. Afbeeldingsverzoeken blokkeren HTTP-omleidingen, gevoelige acties vereisen standaard bevestiging en Esc sluit Glider en stopt de taak alleen wanneer het Glider-paneel toetsenbordfocus heeft. Standaard uitgeschakeld. Gebruikt de officiële ID `dev.wzz.zisla.desktop-assistant`, die lokale manifesten niet kunnen overschrijven. Actiesnelheid biedt Langzaam, Gebalanceerd (standaard) en Snel. Glider blijft actief terwijl je andere apps gebruikt. Esc stopt de taak alleen wanneer het Glider-paneel toetsenbordfocus heeft. Spraak wordt alleen getranscribeerd zonder audiobestand op te slaan. Ondersteunt OpenAI-compatibel, OpenAI Responses, Anthropic-compatibel en Gemini-compatibel. Gevoelige acties (verzenden, indienen, verwijderen, kopen, delen, Terminal/Instellingen/Wachtwoorden, toetsen Return/Verwijder/Bewaar/Sluit, slepen of door het model gemarkeerde stappen) wachten op bevestiging. Stopt ook bij beveiligde invoer, schermvergrendeling, sluimerstand of schermwijzigingen en sluit Zisla uit van de opname. Ingeschakelde plug-ins met instellingen verschijnen in een groep Plug-ins onder Overig. Kies bij ‘Actiegoedkeuring’ voor ‘Slimme goedkeuring’ (standaard) of ‘Direct uitvoeren’. Spraakopdrachten wachten na een korte pauze tot de definitieve transcriptie klaar is voordat ze worden verzonden, en blijven na afloop luisteren naar de volgende opdracht totdat je Glider stopt of sluit.
  - ‘Actiecursor tonen’ (`showCursor`) staat standaard aan en toont het doel en de huidige stap. De aanwijzing blijft buiten schermafbeeldingen en verdwijnt bij stoppen, Esc of beveiligde invoer.
  - In ondersteunde apps kan Glider op de achtergrond werken. Glider stuurt invoer alleen naar het gecontroleerde doel zonder je muisaanwijzer te verplaatsen. Als Glider het doel niet kan verifiëren, stopt de actie.
  - Selecteer een doel en typ ‘click here 10 times’ of ‘keep clicking here’. Geef tijdens het klikken een nieuwe opdracht of gebruik ‘pause’, ‘resume’ of ‘stop’. Als je met je stem begint, blijft Glider tijdens het klikken luisteren. Klap het paneel in om de microfoon te dempen.
  - Klik in de instellingen van Glider op ‘Skill importeren’ en kies een bestand (`.md`/`.markdown`/`.txt`) of map. Je kunt elke skill apart in- of uitschakelen of verwijderen. Geef in de optionele YAML-kop onder `apps` appnamen of bundel-ID’s op. Laat dit veld leeg voor alle apps. Skills geven alleen tips. De regels voor veiligheid, privacy en bevestiging blijven gelden.
  - Voeg in de instellingen van Glider `.app`-bundels toe onder ‘Geblokkeerde apps’ om te voorkomen dat Glider ze vastlegt, opent of bedient (hoofdletterongevoelige vergelijking op bundel-ID).
- **Luma · Agent-chat** (`dev.zisla.agent-chat`) Officiële plug-in, standaard uit. Schakel in via Instellingen → Plug-ins en open via de Luma-pagina in het Dynamic Island of het Commandopalet. Hulpmiddelen worden automatisch ingeschakeld met een uitklapbare tijdlijn voor invoer en resultaten; als een taak desktopbediening nodig heeft, roept `operate_mac` Glider automatisch aan zodra deze is ingeschakeld en ingesteld, volgens de machtigingen van de chat en stel per chat denkinspanning (of uit), contextvenster en 3 machtigingsniveaus in (Elke keer vragen / Automatisch goedkeuren / Volledige toegang). Klik rechts om te hernoemen, te groeperen op Finder-mappad of te archiveren; herstel of verwijder onder ‘Gearchiveerde chats’. Volledig gebouwd op eigen Swift HTTP, met lokale modellen, 4 externe protocollen (OpenAI-compatibel, OpenAI Responses, Anthropic-compatibel, Gemini-compatibel) en een Magpie-achtige editor (protocoldetectie, testmodel, test per model, multimodellijst, eigen/opgehaald pictogram, API-sleutel tonen/verbergen, gedetecteerde contextvensters), plus lokale gateways CC Switch (15721) en magpie (3425) zonder inloggegevens te kopiëren. Automatiseringen (geplande taken) zijn bereikbaar via de Luma-zijbalk: eenmalig, interval (elke N minuten), dagelijks en wekelijks, met model, machtigingsmodus en aan/uit-schakelaar per taak, ‘Nu uitvoeren’ en een eigen chatgeschiedenis (opgeslagen in `Luma/sessions.json`). Chats en archieven worden op deze Mac bewaard. Selecteer berichttekst om erop te reageren of een antwoord te schrijven. Vertak vanaf een beurt en plak of voeg afbeeldingen en bestanden toe. De sneltoets voor een nieuwe chat (standaard ⌃⇧N) vouwt het Dynamic Island uit en opent de nieuwe chat in Luma. Kies het model onder het invoerveld. Gebruik de + links voor bijlagen, App-snapshot en Snapshot kiezen (vastklikkiezer in Glider-stijl), en dicteer met de microfoon naast de verzendknop (⌘D). Standaardsneltoetsen voor App-snapshot: druk drie keer op U voor Luma en drie keer op R voor Orbit. Neem ze opnieuw op in de instellingen van Luma of Orbit (een enkele gewone toets werkt met drie keer tikken, een enkele modificatietoets met dubbeltikken en een toetscombinatie direct bij indrukken; sneltoetsen met één toets vereisen Invoercontrole en ingedrukte toetsen worden nog steeds in de voorste app getypt). Vastleggen vereist Schermopname en Toegankelijkheidstekst vereist Toegankelijkheid. Het veld groeit van 1 tot 5 regels. Daarna kun je erin scrollen.
- **Orbit · Bureaubladassistenten (voorlopige naam)** (`dev.zisla.orbit`) Officiële extensie, standaard uit. Schakel in via Instellingen → Extensies en open Orbit in de Dynamic Island om bots aan te maken met officiële (offline official.json) of externe (third-party.json) profielen. Elke bot houdt één langlopend gesprek, bewerkbaar ‘Langetermijngeheugen’ (ook bij te werken via `update_memory`) en een ingebouwde of eigen afbeelding-/GIF-avatar (animeert tijdens werk, met zijbalkgroepen (zonder archief of eigen instellingenpagina), respecteert Verminder beweging), met spraak, vergadernotities, bijlagen, App-snapshot / Snapshot kiezen (vastklikkiezer in Glider-stijl; standaard: drie keer drukken op U voor Luma en op R voor Orbit; instelbaar in de instellingen van Luma of Orbit, waarbij een enkele gewone toets met drie keer tikken werkt en een enkele modificatietoets met dubbeltikken met Invoercontrole terwijl toetsen nog steeds in de voorste app worden getypt, en een combinatie direct bij indrukken werkt; Schermopname en Toegankelijkheid zijn vereist) en geplande taken. Lokaal opgeslagen in SQLite onder Orbit/bots.sqlite, gescheiden van Luma. Elke bot biedt denkniveau, contextvenster en 3 machtigingsmodi en roept automatisch `operate_mac` aan via Glider als die aanstaat en is ingesteld, of via ingebouwde Computer Use als Glider uitstaat. Voeg eigen profielen toe aan ~/Library/Application Support/zisla/Orbit/bots/third-party.json (relatieve paden of directe HTTPS-.md-links) en klik op Vernieuwen in de editor. [Handleiding](https://wzz6423.github.io/zisla/help.html?lang=nl#guide-orbit)
- **Opdrachtenpaneel** (`dev.zisla.shortcuts-panel`) Officiële plug-in, standaard uit. Schakel in via Instellingen → Plug-ins en klik op Vernieuwen in Instellingen → Opdrachtenpaneel of in de eilandmodule om Apple Opdrachten op verzoek te laden (nooit automatisch bij het opstarten). Zet opdrachten vast, maak ze los, herschik ze, pas SF Symbol en accentkleur aan, wissel tussen compact raster en lijst, zoek en voer met één klik uit met voortgangsindicator, bescherming tegen dubbel starten en tijdelijke meldingen in het ingeklapte eiland. Atomair opgeslagen in `~/Library/Application Support/zisla/ShortcutsPanel/pins.json`.
- **Beam** (`dev.zisla.cloud-share`) Officiële plug-in, standaard uitgeschakeld. Schakel in via Instellingen → Plug-ins om Beam naast LAN-overdracht te tonen in het context- en meervoudige selectiemenu van de Plank. Upload bestanden (of automatisch opgeruimde tijdelijke ZIP-archieven voor mappen/meervoudige selectie) naar je eigen S3-compatibele / Cloudflare R2-bucket via pure Swift AWS SigV4 (alleen HTTPS, omleidingen geblokkeerd, Secret Access Key uitsluitend in macOS-sleutelhanger, optionele aangepaste CDN-URL of vooraf ondertekende GET-links van 15m/1u/24u/7d — zonder aangepaste CDN bevatten ze de niet-geheime Access Key ID in de lokale geschiedenis — en extern verwijderen), kopieer daarna de link of scan de QR-code. Geen centrale server. Enkele PUT-uploads zijn beperkt tot 5 GiB en S3-/R2-inloggegevens worden atomisch opgeslagen in één sleutelhangeritem.
- **Harbor** (`dev.zisla.dev-ports`) Officiële plug-in, standaard uitgeschakeld. Schakel in via Instellingen → Plug-ins om luisterende TCP-poorten via native Darwin `libproc` (zonder subproces of shell) te bekijken met runtime-herkenning (Next.js, Vite, Node.js, Bun, Deno, Python/Uvicorn/Django/Flask, Ruby/Rails, Go, Rust, Swift, Docker, Java, PHP, PostgreSQL, Redis), te zoeken/filteren, de loopback-URL (`http://127.0.0.1:<port>`, `http://[::1]:<port>` of `http://localhost:<port>`) te openen, de URL te kopiëren, geverifieerde projectmappen in Finder te tonen en processen van dezelfde UID met bevestiging en veiligheidsregels te stoppen. Stel poortbereik (`1024–65535`), genegeerde poorten, systeempoorten, en badge in ingeklapte staat via Instellingen → Harbor. Vernieuwen op de achtergrond gebeurt vast elke 15 seconden zolang het paneel of de badge actief is, met daarnaast een handmatige vernieuwknop.
- **Relay** (`dev.zisla.shortcuts-panel`) Officiële plug-in, standaard uit. Schakel in via Instellingen → Plug-ins; bij het eerste openen van Instellingen → Relay of de eilandmodule worden Apple Opdrachten automatisch eenmaal geladen (nooit bij het opstarten of wanneer uitgeschakeld), en handmatig vernieuwen blijft beschikbaar. Een lijst met twee kolommen ondersteunt vastzetten, losmaken, herschikken, SF Symbol en accentkleur aanpassen, zoeken en met één klik asynchroon uitvoeren via een pseudo-terminal (TTY op stdin/stdout) met voortgangsindicator, bescherming tegen dubbel starten, sluitbare foutbanner en tijdelijke meldingen in het ingeklapte eiland. Atomair opgeslagen in `~/Library/Application Support/zisla/ShortcutsPanel/pins.json` (oude `layout`-sleutel wordt genegeerd).
- **Invert** (`dev.zisla.scroll-reverser`) Officiële plug-in, standaard uitgeschakeld. Schakel in via Instellingen → Plug-ins om verticaal en horizontaal scrollen voor muiswiel en trackpad/Magic Mouse apart om te keren, met uitzonderingen per app op basis van de doelvenster-PID (terugval op de actieve app, hoofdletterongevoelige bundel-ID) en een inline melding alleen wanneer Toegankelijkheid ontbreekt of starten mislukt.
- **Opnamestudio:** open via menubalk of Instellingen. Neem scherm, venster of gebied met optionele systeemaudio, microfoon en camera op. Bewerk video, audio, afbeeldingen en tekst op meerdere sporen met ondertitels, zoom, animaties en portret-/stemeffecten. Bekijk en exporteer video, GIF, Live Photo of audio. Sommige formaten vereisen FFmpeg; HDR hangt van hardware af. Importeer plankmedia in de bibliotheek met behoud van project en tijdlijn. In de tijdlijn van de studio verwijdert Delete/Forward Delete/Command+Delete de geselecteerde clips; Command+A selecteert alles, Command+C kopieert, Command+X knipt, Command+V plakt, Command+Z maakt ongedaan en Command+Shift+Z voert opnieuw uit. Command+S slaat het project op. Als een tekstveld focus heeft, werken de bewerkingssneltoetsen op de tekst. Command-klik schakelt de selectie van een clip in of uit.
  Open de teleprompter op de opnamebalk en typ of plak je tekst. Sleep de bovenste greep om het venster te verplaatsen en de randen om het formaat te wijzigen. Beweeg de aanwijzer erover om snelheid, lettergrootte, regelafstand en dekking van tekst en achtergrond aan te passen, de tekst te centreren of horizontaal te spiegelen. Standaard wordt het paneel niet opgenomen. Vink vóór de start ‘Teleprompter opnemen’ aan voor deze opname van een scherm of gebied.
- **Afbeelding-, audio- en PDF-tools:** via Instellingen. Afbeeldingen bieden 9 lokale bewerkingen en batch/ZIP-export. Audio biedt 27 bewerkingen, waaronder mixen, LUFS-normalisatie en ruisverwerking, en vereist FFmpeg/ffprobe. Tijdens het scrollen krimpen de labels en pictogrammen bovenaan en vergroten ze onderaan. PDF biedt 13 bewerkingen; Office-conversie vereist LibreOffice/OpenOffice. Open Watermerk toevoegen in de afbeeldings- of PDF-tools, kies tekst of een afbeelding en plaats deze eenmalig of herhaald over de hele pagina. Stel kleur (alleen tekst), positie (eenmalige plaatsing), grootte, dekking, draaihoek en tussenruimte (herhaling) in en exporteer een apart bestand; PDF-tekst blijft selecteerbaar. Export met een watermerk behoudt de doelpagina, positie en zoom van interne PDF-links.
- **Dagoverzicht:** kies uit 8 sjablonen en statistieken, bekijk voorvertoning en exporteer PNG handmatig of dagelijks. Ontbrekende gegevens worden geen gemeten nul. Automatische export wordt op het gekozen tijdstip gepland en hergebruikt bestaande systeemmetingen.
- **Venstervoorbeelden:** wijs Dock aan of gebruik Command+Tab en klik een voorbeeld om het venster te activeren. Voorbeelden staan van oud (links) naar nieuw (rechts), en aanwijzen van een Dock-voorbeeldkaart toont het venster tijdelijk op het scherm. Beheer functie en rechten in Instellingen.
- **Contextnotities en vergaderingen:** houd de ingestelde toets vast en schud voor een notitie bij pagina, venster of desktop. Afspraken met vergaderlink tonen 10 minuten aftelling, deelnemen en nieuwe/bestaande notities koppelen. Beheer ze op de plank.
- **Schudden om neer te zetten:** schud tijdens slepen om een bestemming te tonen; apart instelbaar.
- **Uitvoer en speler:** kies apparaat in het mediagebied, automatische bron/voorkeurspeler, compacte weergave en stopvoorwaarden voor omgevingsgeluiden in Instellingen.
- **AI-tegoeden en resets:** accounttegoeden, meet- en resetmomenten en waarschuwingen, inclusief beschikbare 5h/7d-vensters en Grok Build USD-budgetten. Los van lokale tokengeschiedenis. De Gemini- en Claude/GPT-tegoeden van Antigravity hebben afzonderlijke bewaking, weergave en meldingen. Gemini App gebruikt voor chattegoeden een web-Cookie van het gekozen Google-account; Gemini CLI blijft apart. De tokengeschiedenis bevat het gebruik dat in de lokale gespreksdatabases van Antigravity is opgeslagen. AI-bewaking toont bots van Rakazo Desktop die actief zijn. Zisla importeert het opgeslagen tokenverbruik van de native installatie onder Pi, ook als de desktopapp is gesloten. Grok Build importeert voltooide beurten uit ~/.grok/sessions. De oorspronkelijke datums en modellen blijven behouden; nieuwe scans tellen het gebruik niet dubbel. Grok Build importeert eerst maximaal 168 dagen gebruik en leest daarna wijzigingen met 24 uur overlap. “Waarschuwingen bij laag quotum” zijn tijdelijk en verdwijnen automatisch. Schakel “Permanente quotuminformatie” in bij Instellingen → AI om het quotum zichtbaar te houden. Deze optie is beschikbaar voor eilanden op een aangepaste positie en voor Inkepingsmodus of Camerapositie als “Zwevende eilanden in ingeklapte stand” is ingeschakeld. De permanente weergave blijft ingeschakeld wanneer AI-taken eindigen. Quotavoorzieningen blijven instelbaar zonder inloggegevens. De providerstatus geeft aan of inloggen of facturering via een gekoppeld account nodig is. Installeer de app of CLI voordat je bewaking inschakelt. Sla website-Cookies op voordat je het bijbehorende tegoed inschakelt. Bewaking en weergave van Antigravity Gemini en Claude/GPT blijven gescheiden. Sla voor Gemini App de Cookie van gemini.google.com/usage op van elk Google-account dat je wilt bewaken; Gemini CLI is onafhankelijk. Delta en Zed delen het budget voor gehoste modellen. Sla onder ‘Zed / Delta’ de Cookie van dashboard.zed.dev op voor het account dat je in Delta gebruikt. De nieuwe Cookie vervangt de vorige en bepaalt welk account voor zowel Zed als Delta wordt bewaakt. Ook als quotabewaking uitstaat, tonen de instellingen de gedetecteerde aanmeldstatus. GPT en Codex gebruiken de proxy bij Instellingen → Netwerk als die is ingeschakeld. Cursor wordt weergegeven als Grok Build en behoudt de bestaande instellingen. Installeer Antigravity CLI (agy) los van Gemini CLI en werk ze apart bij. Bekijk het quotum van agy onder Antigravity. Copilot CLI en Qoder kunnen lokaal aangemelde accounts gebruiken. Klik op het sleutelpictogram om toegang te verlenen voor het gekozen account of de gekozen regio. Antigravity.app krijgt voorrang op Gemini.app wanneer beide actief zijn en valt alleen terug op Gemini.app of de agy-CLI als Antigravity.app niet beschikbaar is. Aangemelde Google AI Ultra-limieten voor derden verschijnen afzonderlijk als OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini en fx · Gemini (sleutelpictogram om de fx-sleutelhanger te machtigen); Amp · Gemini heeft geen geverifieerd lokaal eindpunt. Actieve Antigravity-gesprekken (conversation_summaries.db, met bundeling van actieve subagents) en OpenCode v2-sessies (session_v2) worden rechtstreeks uit lokale alleen-lezen SQLite-databases gevolgd.
- **Sleepvoorinstellingen** — Sleepvoorinstellingen staan standaard aan. Configureer ze via Instellingen → Info → Overig → Legplank. Geef een voorinstelling een naam en kies kopiëren naar een map, verplaatsen naar een map, prullenmand, ZIP, afbeeldingen converteren, afbeeldingen verkleinen, audio converteren of Overdracht via lokaal netwerk. Kies een doelmap voor bewerkingen die bestanden uitvoeren. Sleep bestanden naar de voorinstelling op de plank of in het schudvenster, of selecteer bestanden op de plank en klik op de voorinstelling. Verplaatsen en Prullenmand accepteren alleen bronbestanden. Verplaatsen naar de prullenmand vraagt om bevestiging. Na een geslaagde verplaatsing worden de verwijzingen op de plank verwijderd. Afbeeldingen worden proportioneel verkleind tot de gekozen langste zijde, kleine afbeeldingen behouden hun formaat, en het resultaat wordt als PNG opgeslagen. Audio wordt geconverteerd naar het gekozen formaat, standaard M4A. Overdracht via lokaal netwerk opent het deelvenster. Klik daar op Delen starten om de link te maken. Bestaande doelbestanden blijven behouden en nieuwe bestandsnamen krijgen een nummer. Afbeeldingen converteren en verkleinen vereist libvips uit de afhankelijkheidscomponenten. Audio converteren vereist FFmpeg en ffprobe.
- Klik op ‘Legplank wissen’ in de werkbalk en bevestig om alle items te verwijderen. De originele bestanden blijven in de Finder staan.

- Het Opdrachtenpalet is standaard ingeschakeld. De hoofdschakelaar staat onder Instellingen → Functies → Venster. Stel de toetscombinatie en Apple Opdrachten in via Instellingen → Info → Overig, de laatste pagina in de groep Info. Opgeslagen keuzes en toetscombinaties blijven behouden. Gebruik standaard ⇧⌘S of leg een andere globale toetscombinatie vast, zoals ⌘K. Druk opnieuw op deze toetscombinatie of druk op Esc om het opdrachtenpalet te sluiten. Gebruik ↑ en ↓ om te bladeren en Return om te kiezen. Zoek in elke ondersteunde taal of gebruik Chinees pinyin, zoals baochiliangping, bao chi liang ping of de beginletters bclp. Kies Houd scherm wakker om de bijbehorende schakelaar in Hulpmiddelen te openen. Klik op × om de zoekopdracht te wissen en de volledige lijst te tonen. Het palet volgt de eilandinstelling voor mat glas of Liquid Glass, met een zwarte bovenkant en een doorschijnende onderkant. Gebruik de schermafbeeldingstoets van Zisla en sleep een kader rond het geopende palet om het vast te leggen. [Opdrachtenpalet](https://wzz6423.github.io/zisla/help.html?lang=nl#guide-command-palette) De knop × blijft zichtbaar wanneer de zoekopdracht leeg is. Na het wissen blijft de focus in het zoekveld. Schakel onder Instellingen → Info → Overig Apple Opdrachten in om bestaande opdrachten op deze Mac te tonen. Selecteer een opdracht om die uit te voeren.

- Het uitgeklapte eiland en gedeelde glasvlakken (zoals het Opdrachtenpalet en Snelle acties) volgen Instellingen → Algemeen → Uiterlijk in zowel Liquid Glass als Mat glas: de modus Licht verloopt naar een lichtere, gebroken witte doorschijnende onderkant, terwijl Donker verloopt naar rookgrijs (met bijpassende ondoorzichtige verlopen wanneer Verminder transparantie actief is).
- Onder Instellingen → Algemeen → Dynamic Island-stijl voegt ‘Seizoens-, feest- en stadsscènes’ (standaard uit) subtiele hoekaccenten toe die automatisch het huidige seizoen, feestdagen en de app-taal volgen (plus subtiele live weereffecten in het zoekveld en bovenaan Instellingen wanneer weer is ingeschakeld); met Verminder beweging blijft alles stil.
- Onder Instellingen → Algemeen → Trackpadgebaren staan alle drie de tweevingergebaren standaard aan en kunnen ze afzonderlijk worden in- of uitgeschakeld: horizontaal vegen op de koptekst om tussen ingeschakelde modules te wisselen (RTL-ondersteuning), horizontaal vegen op de ingeklapte mediacapsule om nummers over te slaan en horizontaal vegen op een ingeklapte tijdelijke melding of HUD om deze direct te sluiten. Scrollbare lijsten, schuifregelaars en mechanische draaiknoppen worden nooit gekaapt en Verminder beweging wordt gerespecteerd.

- Schakel bij Instellingen → AI → CLI en Skills naar behoefte automatische updates in voor geïnstalleerde CLI’s met ondersteuning voor versiecontroles. Kies bij Skills de bestemmingen en “Symbolische link” of “Bestanden kopiëren”; gebruik “Synchroniseer Skills nu” om kopieën bij te werken. Automatische updates en synchronisatiebestemmingen staan uit bij nieuwe configuraties. De schakelaars voor synchronisatiebestemmingen en gevonden Skills staan aan het einde van elke rij.
- Skills-synchronisatie ondersteunt de standaard gebruikersmap van elke beheerde Agent; alle bestemmingen staan standaard uit. GLM Coding deelt Claude Code (~/.claude/skills). Grok gebruikt ~/.grok/skills; OpenCode gebruikt ~/.config/opencode/skills; Pi gebruikt ~/.pi/agent/skills.
- Schakel bij Instellingen → Systeeminformatie “Afzonderlijk”, “Samengevoegd” (twee rijen) of beide in. “Gecombineerd statuspictogram” bundelt batterij, wifi en een actuele meetwaarde; klik erop om systeembewaking te openen. Eilanden op een aangepaste positie kunnen deze pictogrammen ook tonen.
- Schakel bij Instellingen → Netwerk een http-, https-, socks5- of socks5h-proxy in voor AI-CLI-opdrachten en updatecontroles, beheer van afhankelijkheden en aanbevolen hulpmiddelen, en mediadownloads. De verbindingsstatus controleert de host en poort van de proxy. Als deze proxy is ingeschakeld, gebruiken ook GPT- en Codex-quota-aanvragen hem.
- Kies na het kopiëren van een shellopdracht “Op voorgrond uitvoeren” voor Terminal of iTerm, of “Op achtergrond uitvoeren” voor stille uitvoering. Alleen kopiëren voert niets uit. Uitvoering op de voorgrond kan toestemming voor Automatisering vragen.

### Toetsvolgorde van Snelle acties

De popup gebruikt `Command+1`…`Command+9` en `Command+0` in actievolgorde. Nieuwe configuraties krijgen aanvullend `Command+N` voor de eerste actie; `Command+Delete` sluit. Stel toets, muiszijtoets en volgorde in. Elke expliciet opgeslagen combinatie blijft bij updates behouden, ook oude `Command+1`, eigen toetsen en gewiste triggers. Alleen nieuw of ontbrekend triggerveld neemt N over.

### Opslaglocaties

Instellingen → Opslaglocatie biedt afzonderlijke mappen voor downloads, schermafbeeldingen, afbeeldingstools, opnames, PDF, Snelle acties en dagoverzicht. Nieuwe configuraties gebruiken `~/Downloads` met `picture`, `video`, `pdf`, `quick`, `daily`. Audiotools kiezen bestand/map met exportdialoog. De plank bewaart verwijzingen naar originelen; schermafbeeldingen en contextnotities onder `~/Library/Application Support/zisla`, projecten in de opnamemap en Snelle notities in Apple Notities.

[Gebruikershulp](https://wzz6423.github.io/zisla/help.html?lang=nl#help) — De gebruikershulp beschrijft ingangen, stappen, machtigingen en opslaglocaties.

### Schermafbeeldingstoetsen en bewaren

Start na het vastzetten van een afbeelding een nieuwe schermafbeelding en beweeg de aanwijzer over de vastgezette afbeelding om de selectie op het venster te laten aansluiten.

Resultaten van tekstherkenning houden ruimte onder het pictogram en aan beide kanten, en laten lange regels doorlopen op een nieuwe regel. Het venster heeft een maximale hoogte; langere resultaten kunnen daarin verticaal worden gescrold. Kopiëren behoudt de volledige tekst. Het resultaatpictogram heeft afgeronde hoeken. De scrollranden van tekstherkenningsresultaten en instellingen vervagen geleidelijk; aan het begin of einde is de eerste of laatste regel weer scherp leesbaar. Maillijsten, notitielijsten en notitie-editors in het Dynamic Island gebruiken dezelfde zachte scrollranden. De vervaagde tekst vloeit ook geleidelijk over in de achtergrond, zonder zichtbare scheidslijn of harde afsnijding. De overgang in notitie-editors is breder en geldt ook voor de bovenkant van elke Dynamic Island-pagina en beide instellingenpanelen. Vensters met tekstherkenningsresultaten openen in het midden van het bruikbare deel van het huidige scherm. Screenshots uitlijnen op vensters omvat ook het instellingenvenster van zisla.

Pijlen gebruiken standaard de stijl ‘Taps’. De stijlkiezer toont ‘Taps’ links en ‘Lijn’ rechts.

**Bewaren** staat tussen **Vastzetten** en **Kopiëren**. Het bewaart het eindbeeld met annotaties en voltooide scrollopnames op de plank zonder te kopiëren. PNG en metadata, waaronder bronapp en tijd, staan lokaal in SQLite en overleven herstart. De aparte categorie bevat alleen deze kaarten.

‘Bewaarde schermafbeeldingen bewerkbaar houden’ staat standaard aan. Kies ‘Verder bewerken’ op de kaart van de schermafbeelding op de plank. ‘Bewerkingen toepassen’ werkt hetzelfde item bij en laat de editor open. Wanneer de optie aanstaat, blijven de oorspronkelijke afbeelding en de annotaties op deze Mac. Verwijder je de afbeelding van de legplank, dan worden beide verwijderd. Kopiëren en exporteren gebruiken de afgewerkte PNG. Als je de optie uitschakelt, worden nieuwe schermafbeeldingen alleen als PNG bewaard. Eerder bewaarde originelen blijven behouden. Gebruik ‘Pipet’ om een kleur te kiezen en de HEX-code te kopiëren. Het Dynamic Island toont ‘Naar het klembord gekopieerd’ nadat je de afbeelding of een kleur hebt gekopieerd.

**Markeerstift** volgt **Penseel** en tekent transparante markering, met eindlijnen en cirkelmarkeringen standaard aan en uitzetbaar in het menu. **Uitsnijden** volgt **Vervagen** en ondersteunt macOS-onderwerp/achtergrondextractie en vrije selectie. Meerdere lussen worden samengevoegd; Alles selecteren/Wissen, transparantie buiten selectie en ongedaan maken zijn beschikbaar. Hoekradius begint op 0; handgreep of schuifregelaar verandert hem, de badge toont `r`, PNG-hoeken zijn transparant en terug naar 0 herstelt originelen.

Wijs tijdens het selecteren van een schermafbeelding een kleur aan en druk op `C` om de HEX-waarde te kopiëren; de kleuraanduiding toont de sneltoets. Na het kopiëren vervangt ‘Gekopieerd’ de hint kort; daarna verschijnt de hint weer.

Kies in de screenshot- of afbeeldingseditor Rechthoek of Markeerstift. Druk op `Control+C` om Slimme gebiedsselectie in of uit te schakelen. Wijs tekst, links of rechthoekige gebieden aan die op deze Mac zijn herkend om een voorbeeld te bekijken. Klik op een kandidaat. Sleep van de ene tekstregel naar de andere om de regelafbrekingen te volgen. Zonder tekstselectie kun je zelf een rechthoek tekenen. Bij Rechthoek staat Hoekradius op dezelfde regel als kleur en lijndikte. Standaard blijven de hoeken recht. De vorm blijft behouden bij PNG-export en bewerkbaar bewaren. Na het slim selecteren van tekst kun je de twee grepen aan de uiteinden verslepen om het bereik aan te passen; ze klikken vast op tekstgrenzen. Rechthoeken en ellipsen hebben standaard een rode rand en een transparante vulling. Kies de rand of de vulling en gebruik een vaste kleur, het palet of het pipet. Je kunt de hoekradius ook aanpassen door de greep op de geselecteerde rechthoek te verslepen. Je kunt ellipsen draaien met de draaigreep. Als je een pijl selecteert, toont de lijndiktregelaar de huidige dikte en worden wijzigingen direct toegepast.

Open Vervagen in de werkbalk van de screenshoteditor en kies Slim afschermen. De scan start meteen. Als de scan niets vindt, blijft Slim afschermen geselecteerd en verandert de schermafbeelding niet. Filter de resultaten rechts onder Categorieën. Je kunt elk gebied apart verplaatsen of verwijderen. Selecteer e-mail, telefoonnummer, IP-adres, webadres, betaalpas of toegangssleutel. Kies Vervagen of Mozaïek en stel de sterkte in. De snelle tekstscan draait op deze Mac en alleen wanneer je die start. Tekstherkenning kan inhoud missen; controleer elke markering voordat je deelt. Kopiëren en exporteren gebruiken de bewerkte afbeelding. Als bewaarde screenshots bewerkbaar blijven, blijven de originele afbeelding en annotaties op deze Mac. Mozaïek vervangt het bedekte gebied door ondoorzichtige synthetische blokken zonder originele pixels te bemonsteren.

| Context | Actie | Standaardtoets |
| --- | --- | --- |
| Globaal | Schermafbeelding | `Control+1` |
| Globaal | Scrollende schermafbeelding | `Control+2` |
| Editor | Vastzetten | `Control+1` |
| Editor | Bewaren | `Control+2` |
| Editor | Rechthoek | `Control+3` |
| Editor | Ellips | `Control+4` |
| Editor | Penseel | `Control+5` |
| Editor | Markeerstift | `Control+6` |
| Editor | Pijl | `Control+7` |
| Editor | Nummer | `Control+8` |
| Editor | Tekst | `Control+9` |
| Editor | Vervagen | `Control+0` |
| Editor | Uitsnijden | `Control+A` |
| Editor | Scrollopname | `Control+B` |
| Editor | Slimme gebiedsselectie | `Control+C` |
| Editor | Kopiëren | `Enter` |
| Editor | Opslaan | `Command+S` |
| Editor | Ongedaan maken | `Command+Z` |
| Editor | Opnieuw | `Command+Shift+Z` |

Instellingen tonen en registreren globale/editor-toetsen. Kopiëren, Opslaan, Ongedaan en Opnieuw zijn alleen zichtbaar. Gebruikerstoetsen blijven bij update behouden; Vastzetten is een editoractie, geen aparte globale toets, met behoud van menu-ingang.

Standaarden volgen de werkbalk: `Control+1`…`Control+9`, `Control+0`, `Control+A`, `Control+B`, daarna letters. `Q`, `M`, `N`, `W` worden overgeslagen omdat per ongeluk Command afsluiten, minimaliseren, nieuw venster of sluiten kan activeren. Eigen combinaties zijn toegestaan.

Onaangepaste oude indelingen, ook Vastzetten/Bewaren, gaan eenmaal naar nieuwe standaarden. Zodra een screenshottoets aangepast is blijft de indeling staan; nieuwe acties bij conflict nemen een vrije Control-combinatie in dezelfde veilige volgorde. Ook deze zijn opnieuw opneembaar.


Accessoirebatterijen, de appcatalogus en agenda’s verversen elke 180 seconden op gespreide tijdstippen. Welzijnsherinneringen volgen het gekozen interval, standaard 45 minuten, en reageren op ontwaken en vergrendelen.

### Beweging en haptische feedback

Dubbelklik op de inhoud van een item in de klembordgeschiedenis om deze te kopiëren; er verschijnt kort een vinkje op de rij. Een Force Touch-trackpad kan ook lichte haptische feedback geven. Een favoriet toevoegen of verwijderen toont bovenaan kort een bevestiging, ook als de laatste favoriet verdwijnt. Snelle notities gebruikt dezelfde bewegende glazen selectie als de zijbalk van Instellingen. Platte actieknoppen tonen een achtergrond en worden kleiner bij indrukken; niet-gedempte mixerpercentages hebben meer tekstcontrast. De klembordfilters staan midden in de titelbalk. In de modus Liquid Glass toont slepen dezelfde gekleurde lichtbreking als Instellingen. De pagina verschijnt direct wanneer het eiland uitklapt en modulewisselingen behouden hun schuif- en vervaageffecten. Een zachte kleurgolf in het batterijpaneel geeft de richting van de energiestroom aan. Met Verminder beweging blijft de stroom stil terwijl meetwaarden worden bijgewerkt en behouden knoppen hun drukachtergrond zonder te schalen. Als de plaatsnaam niet kan worden opgezocht nadat de locatie is bepaald, behoudt het weer de coördinaten; annuleren stopt de aanvraag nog steeds. Bij het laden van meer geschiedenis ligt de schuifbalk over de lijst zonder een lege kolom te reserveren. Bij een paginawisseling gaat de lijst terug naar boven. Een verwijderde vermelding vervaagt; met Verminder beweging verdwijnt deze direct.

## Snel starten

Voer de onderstaande SwiftPM- en `Scripts/`-opdrachten uit vanuit de map `mac/`, tenzij anders aangegeven.

### Omgeving

- macOS 14 of nieuwer om de app uit te voeren
- Gebruik Xcode 27.2 (Swift 6.4.2 en de macOS 27.2 SDK) en Metal Toolchain op een Mac met Apple silicon om in dezelfde omgeving als CI te bouwen en testen.
- Optioneel `yt-dlp`/`ffmpeg`; Office-PDF vereist LibreOffice/OpenOffice

Als `xcrun --find metal` de compiler niet vindt, voer dan `xcodebuild -downloadComponent MetalToolchain` uit.

Met Homebrew:

```bash
brew install yt-dlp ffmpeg
brew install --cask libreoffice
```

### Uit bron draaien

```bash
swift run zisla
```

Start als menubalkaccessoire. Beweeg binnen de bovenste centrale 6 px van het huidige scherm of kies “Toon eiland” in het menu.

Voer vanuit de hoofdmap van de repository `ZISLA_DEBUG_PET_ROTATION_SECONDS=5 make run` uit om in een debugbuild een interval van 5 seconden te testen. Kies ‘Willekeurig wisselen’ en selecteer minstens twee dieren. Voer `make update` zonder de variabele uit om het opgeslagen interval te herstellen.

### App-prestaties vastleggen

Voer dit uit vanuit de hoofdmap van de repository op macOS met Python 3. Start de debugversie via `make run` of open de geïnstalleerde officiële versie. Zonder passend proces schrijft het script `waiting` en volgt het latere starts en herstarts.

```bash
python3 -B mac/Scripts/monitor-performance.py --variant debug --output ~/Desktop/zisla-debug.jsonl
python3 -B mac/Scripts/monitor-performance.py --variant release --interval 2 --samples 60 --output ~/Desktop/zisla-release.jsonl
```

Laat `--variant` weg om beide versies vast te leggen. Alleen selectie op versie volgt herstarts. `--pid 12345` volgt een actief proces waarvan de gegevens leesbaar zijn, inclusief afstammelingen. De opname stopt zodra het proces eindigt of de PID opnieuw wordt gebruikt. Het standaardinterval is één seconde; `--samples` beperkt het aantal vensters. `Ctrl+C` of `SIGTERM` stopt de opname. Bovenliggende mappen worden gemaakt, bestaande bestanden geweigerd en nieuwe logs krijgen eigenaarsrechten `0600`.

In de metadata staat onder `total_fields` welke metingen in `totals` worden samengevat.

JSONL bevat metagegevens en direct geschreven metingen met tijdstempel, procesgegevens en totalen: CPU-gebruik (100% = één kern), CPU-tijd, cycli, instructies, interval-CPI (cycli per instructie), resident/fysiek/vergrendeld/virtueel/piekgeheugen, totale schijflezingen en -schrijfacties en snelheden, logische schrijfacties, TCP/UDP-verschillen en snelheden, threads/actieve threads, prioriteit, paginafouten/ingelezen pagina’s, contextwissels, Mach-/Unix-systeemaanroepen, IPC-berichten en ontwaakacties. `libproc` levert procesmetingen en rekent Mach-CPU-ticks om naar seconden; `nettop` levert netwerkverschillen over het ingestelde interval.

Niet-beschikbare tellers, ontbrekende netwerkrijen en onvolledige totalen zijn `null`; fouten blijven staan. CPI hangt af van hardware en macOS. Afstammelingen worden elk interval opnieuw gezocht; losgekoppelde/XPC-diensten en tussentijds beëindigde processen worden niet volledig toegerekend. GPU, FPS en vermogen in watt zijn niet beschikbaar. Opnemen verhoogt de belasting. Logs bevatten programmapaden, zonder argumenten of netwerkadressen.

### Een `.app` bouwen

```bash
Scripts/generate-icon.sh
Scripts/build-app.sh
open "dist/zisla.app"
```

Officiële `yt-dlp`-helper verpakken:

```bash
Scripts/fetch-yt-dlp.sh
Scripts/build-app.sh
```

`fetch-yt-dlp.sh` downloadt een vastgelegde officiële zelfstandige versie van `yt-dlp_macos`, controleert de officiële `SHA2-256SUMS` en test browserimitatie offline voordat die onder `Tools/yt-dlp` wordt geïnstalleerd. Deze versie bevat `curl_cffi` en curl-impersonate; Homebrew installeert curl-impersonate als afhankelijkheid van zijn eigen yt-dlp-formule. Zisla controleert imitatie voordat een beheerde Helper wordt vervangen en behoudt de bestaande versie als de controle mislukt.

## AI-integratie

### Automatisch detecteren

zisla leest openbare of stabiele lokale sessiestatus en alleen gestructureerde gebeurtenissen/metadata die nodig zijn voor taakstatus. Geen prompts of antwoordteksten.

| Omgeving | Detectie |
| --- | --- |
| OpenAI / Anthropic | Codex CLI/Desktop, Claude Code en hun hosts |
| GitHub / Google / xAI | Copilot CLI/VS Code, Gemini CLI/Desktop en Grok CLI |
| Onafhankelijke/regionale tools | Pi, Kimi Code, Qwen Code, Qoder, ZCode Desktop/CLI, TRAE, OpenCode, Harnext/Harness en WorkBuddy |

Wachten op goedkeuring/antwoord is geel, tool-/opdrachtfouten rood en normaal werk groen. Bronnen worden in rood/geel/groen gegroepeerd. Qwen-sidecar is alleen actief bij levende PID, zodat na afsluiten geen oude activiteit resteert.

Een chatdesktopapp zonder gestructureerde gebeurtenissen onderscheidt open maar inactief niet betrouwbaar van genereren. Gebruik voor zulke tools, waaronder ChatGPT, de `zislactl`-hook; een blijvend proces wordt niet als activiteit verzonnen.

### Lokaal `zislactl`-protocol

`zislactl` schrijft taakstatus en gebruik in SQLite:

```text
~/Library/Application Support/zisla/ai-state.sqlite
```

Gebruiksgeschiedenis overleeft herstart, vervangende updates en wissen van taken; alleen handmatig verwijderen van appgegevens verwijdert haar.

Voorbeeld:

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

Canonieke providers: `claude`, `codex`, `gemini`, `grok`, `gpt`, `copilot`, `kimi`, `qwen`, `coder`, `zcode`, `trae`, `opencode`, `pi`, `harness`, `doubao`. Aliassen worden automatisch genormaliseerd. Aanroep vanuit hook, shellwrapper of script.

AI-lijst en compacte status gebruiken officiële bronlogo's. Zie de [CLI-referentie](Docs/cli-reference.md).

Statuskaarten die via zislactl worden verstuurd, verschijnen direct onder Home op het eiland, met optioneel een snelle actie.

De optionele instelling “AI-goedkeuring en snel antwoord in het eiland” (Instellingen → AI) staat standaard uit. Indien ingeschakeld tonen wachtende (`blocked`) AI-taakrijen knoppen voor Toestaan, Weigeren en snel antwoord die gestructureerde antwoorden lokaal voor `zislactl`-hooks in de wachtrij plaatsen, zonder prompts of antwoordtekst te lezen.

## Browserdownloadvoortgang

zisla volgt openbare macOS-bestandsvoortgang in Downloads en combineert tijdelijke extensies, uitgebreide bronattributen en draaiende browsers. Geen browsergeschiedenis of netwerkopvragen om voortgang te bepalen. De afronding blijft ongeveer drie seconden. Snelle acties gebruiken dezelfde bron en bieden Map openen nadat overdracht de eindlocatie bereikt. De meldingduur volgt Instellingen; de laatste kopie of overdracht vervangt de vorige.

De gedeelde extensie .part wordt aan Firefox toegewezen nadat schrijfbare bestandshandles op de achtergrond zijn gecontroleerd. Als procesinspectie niet beschikbaar is, moet Firefox actief zijn. Als het tijdelijke bestand verdwijnt, wordt de kaart na ongeveer 0,5 seconde verborgen. De gegevens voor een latere bevestiging van voltooiing blijven bewaard.

## Downloader

Volgorde van uitvoerbare bestanden:

1. `zisla.app/Contents/Helpers/yt-dlp`
2. `/opt/homebrew/bin/yt-dlp`
3. `/usr/local/bin/yt-dlp`
4. `~/.local/bin/yt-dlp`

URL gaat als apart argv naar `Process`, zonder shell. Runtimeconfiguratie/plugins worden genegeerd, `--exec` staat uit, één-itemlimieten gelden en het eindbestand wordt binnen de toegestane map gecontroleerd.

Zonder `ffmpeg`:

- Video: voorkeur AVC/MP4 en M4A, AVFoundation verpakt in MP4; enkelbestand blijft ongewijzigd.
- Audio: voorkeur M4A, anders origineel formaat.
- Bij HTTP 412, ontbrekend formaat of ontbrekende yt-dlp gebruikt Bilibili alleen-lezen API voor DASH en dezelfde native verpakking, zonder extra installatie.

## Notities

Markdown gebruikt alleen Apple Notities als bron. Maken, lezen, bewerken en verwijderen, niet alleen toevoegen.

- **Lijst:** JXA (`osascript -l JavaScript`) leest titels en wijzigingsmomenten van niet-verwijderde notities en sorteert nieuwst eerst. Terugkeer uit Notities ververst; Recent verwijderd is verborgen. Selecteer voor bewerken, vernieuwen, maken of verwijderen via contextmenu.
- **Lezen/bewerken:** AppleScript leest `plaintext`, de Markdown-bron. `TextEditor` schrijft na circa 0,8 s inactiviteit terug om niet bij elke toets een AppleScript-call te doen. Nieuwe notities worden in Apple Notities gemaakt en geselecteerd.
- **Voorvertoning:** blokparser voor koppen, ongenummerde/genummerde/takenlijsten, citaten, codeblokken, lijnen, vet, cursief, inlinecode, doorhalen en links als `AttributedString`.
- **Opslag:** gewone tekst in `body`, HTML-escaping en lege regels behouden. `plaintext` herstelt bron; Apple Notities toont tekst, geen gerenderde Markdown.
- **Rechten:** eerste lezen/schrijven vraagt Automatisering voor Notities; weigeren levert melding uit lijst/editor.

Geen tweede lokale kopie; Apple Notities is opslagbackend.

## Rechten en privacy

- **Agenda:** agenda- en herinneringsrechten apart bij eerste bezoek; na maken, verwijderen of voltooien verversen ze.
- **Locatie:** weer vraagt eenmalig positie, geen tracking; andere locaties zoek, bewaar en verwijder je in Instellingen.
- **Bestanden/downloads:** gekozen mappen via security-scoped bookmarks; overdracht kopieert origineel niet.
- **Klembord:** nieuwe installatie activeert geschiedenis en Snelle acties (die lokale linkdetectie regelen) afzonderlijk. Per `changeCount` maximaal één lokale link; query's worden niet gelogd en geen clear-, type- of schrijf-API gebruikt, zodat Universal Clipboard intact blijft.
- **Snelle acties:** lokaal per `changeCount` wanneer aan, plus downloads/AirDrop. Modificatietoets/muis kan Invoercontrole vragen; kopiegebaar plaatst synthetische ⌘C en vereist Toegankelijkheid. Herkenning offline; openen, zoeken, vertalen, opslaan na expliciete actie. Appuitsluiting en typen sturen kopiemeldingen; algemene schakelaar stuurt ook overdrachtmeldingen.
- **AI-status:** alleen noodzakelijke gestructureerde gebeurtenissen en lokale metadata.
- **Spraak:** microfoon/herkenning pas na actie. Opname, ruwe en bewerkte tekst lokaal; tekst alleen naar gekozen model/provider/CLI en externe inloggegevens in privédatabase.
- **Bluetooth/apparaten:** openbare accessoire- en vertrouwde Apple-mobiele batterijgegevens alleen bij Systeem-batterijweergave.
- **Camera/input:** spiegel en studiovoorvertoning/opname vragen Camera. Beheer de cameratoegang voor LipSense via Instellingen → Machtigingen. Toetsgeluid, statistiek, reinigen en modificatie/muis gebruiken Invoercontrole; statistieken lokaal, schakelaars apart.
- **Scherm/audio:** screenshot, opname, venstervoorbeelden met Schermopname. Opname bewaart gekozen bronnen lokaal; microfoon/camera alleen voor aanstaande bronnen. Mixer vereist macOS 14.4+ en Systeemaudio-opname met lokale Core Audio-taps.
- **Browser:** Openbare bestandsvoortgang, tijdelijke downloadbestanden en lokale procesinformatie over schrijfbare bestandshandles worden gecontroleerd. Procesvragen gebruiken de libproc-API’s van macOS op de achtergrond. Browsergeschiedenis en pagina-inhoud worden niet gelezen.
- **Media:** MediaRemote-metadata en Core Audio-uitvoer. MediaRemote is privaat, dus huidige build niet rechtstreeks geschikt voor Mac App Store; ontbrekende metadata vallen terug op actieve bronapp. Zoeken naar songteksten en volledige artiestgegevens stuurt zo nodig de titel en artiest naar LRCLIB, NetEase Cloud Music, Kuwo Music, Kugou Music en QQ Music.
- **Netwerk:** Voorspellingen raadplegen China Weather, Open-Meteo en MET Norway afhankelijk van de regio, met aanvullende bronnen bij onvolledige gegevens. Officiële waarschuwingen worden afzonderlijk opgehaald bij China Weather of WeatherKit. `ipinfo.io/country` eenmaal per start: `CN` Gitee/GitHub, elders omgekeerd, fout Gitee eerst. Bilibili alleen-lezen video/playback/CDN; klembordlinkherkenning offline. Actieve accountcontroles benaderen providers; vertaling, AI-opnamebewerking en transcriptieopschoning gekozen model/CLI. Apple-spraak kan netwerk gebruiken naar systeem/taal. Installatie/update afhankelijkheden/CLI, openbaar IP en gekozen netwerkacties doen verzoeken.
- **Automatisering:** AppleScript/JXA voor lijst, lezen, bewerken, maken, verwijderen van Apple Notities; vraagt toestemming, geen netwerk, opslag in Notities.

## Tests

```bash
swift test
```

## Documentatie

- [Architectuur en prestaties](Docs/architecture.md)
- [CLI-referentie](Docs/cli-reference.md)
- [Ondertekenen en releases](Docs/releasing.md)
- [Meegeleverde afhankelijkheden](../../../../mac/Vendor/README.md)
- [Derdenverklaringen](../../../../mac/Resources/ThirdPartyLicenses/README.md)

## Systeemgrenzen

- Geen publieke Dynamic Island-API; fysieke notch uit `safeAreaInsets` en bovenste hulpgebied, andere schermen dezelfde overlay.
- DRM, login, toegangsscherm en sommige exclusieve schermvullende apps kunnen media of overlay blokkeren.
- Apps zonder mediacenterintegratie kunnen bron tonen, geen titel/hoes/voortgang garanderen; gepauzeerde/gestopte/gedempte video bewust verborgen.
- Browser moet openbare voortgang of herkenbare tijdelijke Downloads-bestanden gebruiken voor percentages.
- Batterij, temperatuur, vermogen en accessoires hangen af van hardware, verbinding en macOS-data; ontbrekend is niet beschikbaar.
- Office-PDF vereist LibreOffice/OpenOffice; overige PDF-bewerkingen lokaal.
- Niet-genotariseerde pakketten vragen mogelijk **Open toch**. Stabiele releases houden één zelfondertekend certificaat voor blijvende rechten; Sparkle controleert updates apart met ingebouwde EdDSA-sleutel vóór uitpakken, vervangen en herstarten.

## Licentie

[PolyForm Noncommercial License 1.0.0](../../../../LICENSE.md). Niet-commercieel gebruik toegestaan, verkoop/overig commercieel niet.
