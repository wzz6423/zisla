# Architectuur en prestatieontwerp

**Nederlands** | [English](../../../../../mac/Docs/architecture.md) | [简体中文](../../../../../mac/Docs/architecture.zh-CN.md) | [Andere talen](../../../README.md)

## Activering aan de bovenrand

In de verborgen toestand is er geen transparant venster. `PointerEdgeMonitor` installeert globale en lokale `NSEvent`-monitors voor muisbewegingen en slepen; `ScreenLayoutEngine` bepaalt uitsluitend met geometrie of de aanwijzer het centrale gebied van 6 px bovenaan elk scherm binnenkomt.

Elk scherm krijgt een stabiele identiteit door `NSScreenNumber` aan zijn `CGDirectDisplayID` te koppelen. Het ontwerp is verankerd aan `screen.frame.maxY` en ondersteunt negatieve coördinaten, verticaal gestapelde schermen en externe schermen zonder notch.

Als meerdere schermen zijn aangesloten, kun je onder Instellingen → Algemeen → Schermmodi per scherm de Dynamic Island-modus (camerapositie of eigen positie), notch-modus of verbergen kiezen. Met één scherm is deze instelling verborgen en geldt de algemene weergave; na opnieuw aansluiten worden de opgeslagen scherminstellingen hersteld. Uitklappen, snelle acties, opnemen en tijdelijke berichten vervangen alleen het eiland op hun eigen scherm. Je kunt apart kiezen op welke schermen activiteitsmeldingen verschijnen. Kies per scherm waarop het eiland zichtbaar is het materiaal voor de ingeklapte toestand: zwart, matglas of Liquid Glass. Schermen zonder eigen materiaalkeuze gebruiken het algemene materiaal.

Zet in Instellingen → Meldingen en welzijn ‘Toon eiland in rust’ aan om tussen activiteiten een eiland met het gekozen materiaal voor de ingeklapte toestand te zien in de inkepingsmodus of op de camerapositie. Zet de optie uit om het eiland in rust te verbergen. Eilanden op een eigen positie blijven zichtbaar. Bij verschillende indelingen toont de instelling de schermen waarop ze van toepassing is.

‘Zwevende eilanden in ingeklapte stand’ staat standaard uit. Bij de notch of camerapositie verschijnen tijdelijke meldingen, quota en downloadvoortgang in capsules aan weerszijden. Elke kant heeft maximaal één capsule. Het dempen van de microfoon is een tijdelijke melding die de prioriteit van tijdelijke herinneringen volgt en na de bestaande feedbackduur automatisch verdwijnt. Een gedempt apparaat krijgt geen permanent pictogram. Alle capsules zijn even hoog als de dempcapsule. Langlopende AI-taken en media blijven in het hoofdeiland. Beide quotaweergaven tonen het pictogram van de aanbieder in het midden van de ring. Compact toont alleen de ring en het pictogram; gedetailleerd toont ook de waarden. De breedte van de gedetailleerde capsule past zich aan de inhoud aan. Het huisdier schuift aan zijn eigen kant naar buiten. In de animatie in iPhone-stijl beweegt de capsule van het hoofdeiland weg. De verbinding rekt uit, is dikker bij het hoofdeiland en loopt dunner toe naar de capsule, gespiegeld aan beide kanten, voordat ze vernauwt en breekt. In rust is de capsule volledig los. Bij het verdwijnen loopt de beweging achteruit en sluit de capsule weer aan op het hoofdeiland. De capsules blijven zichtbaar in schermafbeeldingen. Alle zwevende eilanden en tijdelijke verbindingen nemen het gekozen ingeklapte materiaal over — zwart, matglas of Liquid Glass — inclusief de keuze per scherm.

In debugbuilds voegt `ZISLA_DEBUG_COLLAPSED_BUBBLES=1 make run` gesimuleerde AI-activiteit, quota en downloads toe. Gebruik `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed make update` voor gedetailleerde quotawaarden. `make run` en `make update` geven deze omgevingsvariabele alleen aan debugbuilds door. Gebruik `ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1 make update` om dezelfde in- en uitbeweging te herhalen, met een pauze tussen de fasen. Combineer dit met `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed` om quotawaarden te tonen. Deze animatie verandert de macOS-instelling voor minder beweging niet.

Voer `ZISLA_DEBUG_DOWNLOAD_PROGRESS=1 make update` uit om een download te simuleren in de notchmodus of op de camerapositie. De voortgangslijn begint links en volgt de omtrek in 4 seconden met de klok mee. De volledige omtrek blijft 1 seconde zichtbaar, waarna de cyclus opnieuw begint. Voer `make update` uit om het voorbeeld te sluiten.

## Venster

Een nieuwe koptelefoonverbinding vervangt een nog zichtbare verbindingsmelding. Dezelfde melding bezet niet beide zijcapsules.

Het hoofdeiland heeft één `.borderless + .nonactivatingPanel`:

- Gebruikt het niveau `.statusBar` en bedekt geen toegangsscherm of systeemmenu.
- `.canJoinAllSpaces + .fullScreenAuxiliary` ondersteunt Spaces en gewone schermvullende apps.
- Uitklappen bij aanwijzen roept nooit `NSApp.activate` aan en neemt de focus van de huidige app niet over.
- Verbergen gebruikt `orderOut`, zodat een transparant venster geen ruimte in de menubalk inneemt.

Linker- en rechtermeldingspanelen worden op aanvraag gemaakt en verdwijnen zodra hun wachtrijen leeg zijn.

De kaarten gebruiken panelen die de app niet activeren. Ze staan standaard boven bureaubladpictogrammen en onder gewone vensters. Zisla bewaart vastgemaakte items in desktop-pins in de eigen gegevensmap. De plank, notities en agenda verwijzen naar de oorspronkelijke items. Het klembord bewaart een lokale kopie.

Het opdrachtenpalet gebruikt een eigen paneel dat de app niet activeert. Bij het openen krijgt het toetsenbordfocus. Met de integratie aan geeft de selectie haar UUID als afzonderlijk argument door aan `/usr/bin/shortcuts`. Zisla legt het palet vast in de beelden van de schermen en sluit het venster voordat de selectie verschijnt.

## Overdracht via lokaal netwerk

De overdrachtsbak opent de HTTP-listener bij het starten van delen. De listener bindt aan een IPv4-adres van wifi of ethernet en controleert het subnet van de ontvanger. Met de willekeurige URL kan de selectie meerdere keren worden gedownload tot de vervaltijd. Elke download sluit zijn eigen verbinding. Bij het verlopen of annuleren, een fout in de listener of bij het lezen, of bij het afsluiten van de app komen de listener en bestandsdescriptor vrij. Tijdelijke ZIP-bestanden worden na het openen uit de map verwijderd.

## Toestand en gelijktijdigheid

Vink op dezelfde Qoder-regel ‘Internationaal’ en ‘China’ afzonderlijk aan. De titel, het invoerveld en de knoppen voor elke website blijven op één regel. Tijdens het scrollen worden uitgevouwen rijen bovenaan iets kleiner en onderaan iets groter. ‘Verminder beweging’ schakelt dit effect uit.

- AppKit, SwiftUI-toestand en vensterbediening blijven op `MainActor`.
- Opschoning sluit tegen verwijderen beschermde items, communicatiebestanden zoals sockets en ontoegankelijke mappen van andere accounts uit. Volledige schijftoegang heft deze beperkingen niet op. Beschermde mappen worden niet recursief geleegd; echte toegangsfouten blijven zichtbaar.
- Bij afsluiten worden typestatistieken en activiteiten van het dagoverzicht opgeslagen zonder te wachten op een geblokkeerde hardwarestop van de app-mixer. Mixing uitschakelen terwijl zisla open blijft herstelt de weergave voordat de handeling terugkeert.
- Achtergrondbewaking opent de dekselsensor en maakt de animatielaag alleen als de dekselanimatie aanstaat; uitschakelen of sessiepauze stopt het pollen. Mediadetectie en app-mixing delen één afspeelmonitor. Inactieve audioprocessen slaan microfoon-PID-opvragingen over.
- Opschoning registreert bevestigde ontbrekende items zonder het aantal verplaatste items of vrijgemaakte bytes te verhogen. Een onderbroken verplaatsing naar de prullenmand wordt eenmaal herhaald na controle van de oorspronkelijke bestandsidentiteit en geschiktheid. Machtigingsfouten blijven fouten.
- De debug-LaunchAgent start met `make run` of `make update`, herstart na abnormaal afsluiten en blijft gestopt na succesvol afsluiten. `make stop` verwijdert nog steeds de beheerde runtimebronnen.
- `CodexSessionActivityDetector` controleert elk gedeeld voorouderproces eenmaal per scan. Resultaten gaan niet mee naar de volgende scan, zodat proceswijzigingen opnieuw worden gecontroleerd.
- Na een fout bij bestandstoegang controleert de opschoning de huidige volledige schijftoegang. Alleen geweigerde of nog niet aangevraagde toegang opent de machtigingsassistent; bij verleende toegang of onbekende status blijft de fout zonder nieuwe aanvraag behouden.
- `AIStateMonitor` geeft tijdelijke Foundation-objecten vrij na elke uitvoering van een activiteitsdetector, ook bij fouten. Detectieresultaten en bewaakte paden blijven daarna beschikbaar.
- Downloads, weer en GitHub-verzoeken gebruiken actors.
- `VideoDownloadFaviconStore` deelt de lopende aanvraag per genormaliseerde host. Het annuleren van één wachtende stopt de gedeelde aanvraag niet; na voltooiing verdwijnt de registratie. De cache en terugvalvolgorde blijven behouden.
- `FocusModeStatusStore.Reader` hergebruikt verwerkte JSON zolang bestandsidentiteit, grootte en wijzigingstijden voor inhoud en status gelijk blijven. Elke controle beoordeelt het verlopen nog steeds op basis van de huidige tijd. Tijdens controles wordt de beschikbaarheid alleen bij wijzigingen gepubliceerd, zodat controles zonder wijzigingen de appweergaven niet vernieuwen.
- AI-status die hooks schrijven wordt via bestandssysteemgebeurtenissen op de map gevolgd. Elke AI-sessiebron vergelijkt wijzigingstijd en grootte van het nieuwste lokale sessie- of activiteitsbestand en gebruikt de parsercache opnieuw als niets veranderde.
- Automatische detectie leest alleen gestructureerde gebeurtenissen, vaste statusmarkeringen en activiteitsmetadata die nodig zijn om de taakstatus te bepalen. Prompt- en antwoordteksten worden niet gelezen; een parserfout bij één provider blokkeert andere providers niet.
- Als je Zed en Delta tegelijk bewaakt, wordt het gedeelde budget bij elke vernieuwing maar één keer opgevraagd. De Gemini- en Claude/GPT-tegoeden van Antigravity behouden eigen resetvensters en meldingen. Het gewone chattegoed van Gemini App gebruikt de opgeslagen web-Cookie van het gekozen Google-account; Gemini CLI behoudt de lokale OAuth-bron. Ontbrekende tegoeden worden nooit geschat. “Waarschuwingen bij laag quotum” zijn tijdelijk en verdwijnen automatisch. Schakel “Permanente quotuminformatie” in bij Instellingen → AI om het quotum zichtbaar te houden. Deze optie is beschikbaar voor eilanden op een aangepaste positie en voor Inkepingsmodus of Camerapositie als “Zwevende eilanden in ingeklapte stand” is ingeschakeld. De permanente weergave blijft ingeschakeld wanneer AI-taken eindigen. Tegoedschakelaars blijven uit zonder bruikbare inloggegevens. Installeer de app of CLI voordat je bewaking inschakelt. Sla website-Cookies op voordat je het bijbehorende tegoed inschakelt. Bewaking en weergave van Antigravity Gemini en Claude/GPT blijven gescheiden. Sla voor Gemini App de Cookie van gemini.google.com/usage op van elk Google-account dat je wilt bewaken; Gemini CLI is onafhankelijk. Delta en Zed delen het budget voor gehoste modellen. Sla onder ‘Zed / Delta’ de Cookie van dashboard.zed.dev op voor het account dat je in Delta gebruikt. De nieuwe Cookie vervangt de vorige en bepaalt welk account voor zowel Zed als Delta wordt bewaakt. Ook als quotabewaking uitstaat, tonen de instellingen de gedetecteerde aanmeldstatus. GPT en Codex gebruiken de proxy bij Instellingen → Netwerk als die is ingeschakeld. Cursor wordt weergegeven als Grok Build en behoudt de bestaande instellingen. Stel automatisch wisselen van energiemodus in via Instellingen → Systeemstatus en opschonen → Energiemodus.
- Vertraagd inklappen gebruikt annuleerbare `Task`s en een generatietoken, zodat een oude taak een opnieuw geopend eiland niet verbergt.
- De verborgen toestand heeft geen `TimelineView`, 60 Hz-timer of voortdurende aanlevering van animaties.
- De zoekfunctie voor opgeslagen inhoud in Snelle acties (`ClipboardAssistantSavedContentMatcher`) draait pas vertraagd als geen specifiekere detector de gekopieerde tekst opeist, doorzoekt Snelle notities en de SQLite-klembordgeschiedenis in de gekozen prioriteit zonder exacte zelfmatches, controleert bestaande Automatiseringsrechten vóór stille toegang tot Apple Notities zodat er geen dialoog of app-start optreedt, en voorkomt hertriggeren via de pasteboard-`changeCount` bij het kopiëren van een resultaat.

## Mediadetectie

MediaRemote levert titel, hoes, voortgang en bediening. Procesobjecteigenschappen van Core Audio 14.4+ bevestigen een actieve uitvoerstroom en vinden de bronapp wanneer metadata ontbreken. Proceslijsten en uitvoerstatus gebruiken eigenschapslisteners met begrensde periodieke controle; audio-inhoud wordt niet vastgelegd en Schermopname of Toegankelijkheid wordt niet gevraagd. Gepauzeerde, gestopte en gedempte bronnen blijven niet in het mediagebied staan. Core Audio-listeners voor de proceslijst en uitvoer worden buiten de hoofdthread na elkaar geregistreerd en verwijderd, en resultaten van verouderde sessies worden genegeerd.

## Opnemen en applicaties mixen

Schermopname en de applicatievolumemixer staan los van metadatadetectie. Opnemen vraagt Schermopname en de rechten van ingeschakelde microfoon/camera, bewaart gekozen media lokaal en beheert projecten in de gekozen opnamemap. De mixer gebruikt Core Audio-taps op macOS 14.4+ en vereist Systeemaudio-opname.

De teleprompter voor opnamen bewaart een eigen tekst lokaal. Het ScreenCaptureKit-filter neemt de venster-ID alleen op na uitdrukkelijke toestemming voor deze opname. Een vensteropname bevat alleen het gekozen venster.

GIF-exports met één of meerdere sporen gebruiken `RecordingExportFrameProviding` voor het lezen en samenstellen van frames. `RecordingExportGIFWriter` deelt de framelus, voortgang en afronding; uitvoer- en opslagregels blijven gelijk. GIF-compressie gebruikt een vaste opzoektabel van 32 KiB voor codes van maximaal 12 bits, met behoud van het bestaande palet, de tijdsinstellingen en annuleringscontroles.

De MP4-export wordt ook voltooid wanneer de audio eerder eindigt dan de video, met behoud van de volledige bewerkte duur en stille gedeelten.

Voor het vervangen van de volume- en helderheidsindicator zijn Invoermonitoring en Toegankelijkheid vereist. Toetsenbordindicatoren gebruiken Invoermonitoring. Systeemaudio-opname is vereist voor de appmixer. Bekijk de machtigingen en open Systeeminstellingen via Instellingen → Machtigingen. Meldingen over camera- en microfoongebruik verschijnen op het ingeklapte eiland. Meldingen lezen alleen of een apparaat actief is. Een rood doorgestreepte microfoon bevestigt dat de standaardinvoer is gedempt. Met de mixer open en de microfoondemping ingeschakeld maakt eerder verleende microfoontoegang een horizontale niveaumeter die oplicht met het stemvolume en niet-bereikte streepjes grijs laat mogelijk. De opname stopt bij sluiten van de pagina, uitschakelen van de bediening, dempen, schermvergrendeling of intrekken van toestemming. Er wordt geen audio opgeslagen. De meter vult de beschikbare breedte van de rij met smalle streepjes. Gebruik het microfoonpictogram om het geluid te dempen of weer in te schakelen. De melding voor microfoongebruik toont links een wit pictogram en rechts alleen “In gebruik”, zonder sluitknop. Korte onderbrekingen in de activiteitsstatus laten de melding niet opnieuw verschijnen. Als het eiland is uitgeklapt, verschijnt de bevestiging van dempen of inschakelen binnen het eiland. De microfoonindicator toont de invoerstatus: uit wanneer gedempt en aan wanneer het dempen is opgeheven.

## Materialen

Onder Instellingen → Algemeen → Dynamic Island-stijl biedt ‘Dynamic Island-uiterlijk’ de opties ‘Skeuomorf’ en ‘Plat’ (standaard); Skeuomorf biedt een mechanische timer met een metalen trommel met schaalverdeling en een vaste wijzer, instelbaar door slepen of scrollen, terwijl knoppen hun strakke vorm behouden met subtiele glasschaduw, zachte lichtaccenten bij aanwijzen of activeren en een ingedrukt uiterlijk bij indrukken; de glans blijft ingetogen. Met de trommel kan de duur niet worden gewijzigd terwijl de timer loopt of gepauzeerd is. ‘Scherm schoonmaken’ verspreidt zwart vanaf de klik over het hele scherm (direct bij Verminder beweging); ‘Houd scherm wakker’ behoudt skeuomorf de zon en tekst links en een diffuse gouden lichtstroom rechts, met subtiele doorlopende beweging alleen wanneer ingeschakeld en stilstand bij Verminder beweging.

macOS 26 gebruikt één SwiftUI-`glassEffect`-laag; macOS 14/15 gebruiken één `NSVisualEffectView`-laag. Verminder transparantie schakelt een ondoorzichtige achtergrond in. Het eiland stapelt geen meerdere vervagings- of materiaallagen.

Dubbelklik op de inhoud van een item in de klembordgeschiedenis om deze te kopiëren; er verschijnt kort een vinkje op de rij. Een Force Touch-trackpad kan ook lichte haptische feedback geven. Een favoriet toevoegen of verwijderen toont bovenaan kort een bevestiging, ook als de laatste favoriet verdwijnt. Snelle notities gebruikt dezelfde bewegende glazen selectie als de zijbalk van Instellingen. Platte actieknoppen tonen een achtergrond en worden kleiner bij indrukken; niet-gedempte mixerpercentages hebben meer tekstcontrast. De klembordfilters staan midden in de titelbalk. In de modus Liquid Glass toont slepen dezelfde gekleurde lichtbreking als Instellingen. De pagina verschijnt direct wanneer het eiland uitklapt en modulewisselingen behouden hun schuif- en vervaageffecten. Een zachte kleurgolf in het batterijpaneel geeft de richting van de energiestroom aan. Met Verminder beweging blijft de stroom stil terwijl meetwaarden worden bijgewerkt en behouden knoppen hun drukachtergrond zonder te schalen. Als de plaatsnaam niet kan worden opgezocht nadat de locatie is bepaald, behoudt het weer de coördinaten; annuleren stopt de aanvraag nog steeds. Bij het laden van meer geschiedenis ligt de schuifbalk over de lijst zonder een lege kolom te reserveren. Bij een paginawisseling gaat de lijst terug naar boven. Een verwijderde vermelding vervaagt; met Verminder beweging verdwijnt deze direct.

## Veiligheidsgrens voor downloads

Swift start `yt-dlp` met `Process.executableURL` en een argumentenarray; de URL is altijd een afzonderlijke argv-waarde na `--`. Runtimeconfiguratie, plugins en exec zijn uitgeschakeld, uitvoerpijpen worden gelijktijdig geleegd en voortgang wordt met een JSON-markering gelezen.

Een taak slaagt alleen bij afsluitcode 0, een bestaand uitvoerpad en een opgelost pad binnen de toegestane map. Elke taak ruimt alleen haar eigen tijdelijke UUID-map op.

## Updates controleren en downloaden

Het gekozen updatekanaal bepaalt eenmaal per appstart de landcode van het openbare IP. Sparkle haalt de ondertekende appcast voor de geïnstalleerde build op, downloadt de genoemde ZIP via HTTPS, controleert EdDSA-archief- en feedhandtekeningen vóór uitpakken, vervangt de app en start haar opnieuw. `CN` probeert eerst Gitee (`update-release` voor Release, `preview` voor Preview) en daarna eenmaal de overeenkomstige GitHub-feed; andere landcodes gebruiken de omgekeerde volgorde. Bij een mislukte landopvraag blijft Gitee eerst. Elke feed verwijst naar een ondertekende ZIP op zijn eigen host.

Een release publiceert per architectuur een appcast naast het gedeelde `appcast.xml`. Een installatie met één architectuur vraagt de feed voor haar eigen slice (een vertaald uitgevoerde x86_64-slice vraagt `arm64`) en wordt dus niet vervangen door Universal. Een Universal-installatie telt haar eigen uitvoerbare slices en blijft op `appcast.xml`, dat ook apps van vóór architectuurgebonden updates bedient. De instelling beïnvloedt automatische en handmatige controles en stelt Sparkle's volgende controlecyclus opnieuw in. De ingebouwde openbare sleutel bevat geen accountgegevens; de privésleutel blijft in de macOS-sleutelhanger van de releasebeheerder of in een apart beveiligd sleutelbestand.
