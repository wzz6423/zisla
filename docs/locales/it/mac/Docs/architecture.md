# Architettura e progettazione delle prestazioni

**Italiano** | [English](../../../../../mac/Docs/architecture.md) | [简体中文](../../../../../mac/Docs/architecture.zh-CN.md) | [Altre lingue](../../../README.md)

## Attivazione dal bordo superiore

Lo stato nascosto non usa una finestra trasparente. `PointerEdgeMonitor` installa monitor `NSEvent` globali e locali per movimenti e trascinamenti del mouse; `ScreenLayoutEngine` usa soltanto la geometria per verificare l'ingresso nei 6 px centrali del bordo superiore di ogni schermo.

Ogni schermo ha un'identità stabile che associa `NSScreenNumber` al relativo `CGDirectDisplayID`. Il layout è ancorato a `screen.frame.maxY`, quindi supporta coordinate negative, schermi sovrapposti verticalmente e schermi esterni senza notch.

Con più schermi collegati, Impostazioni → Generali → Modalità degli schermi permette di scegliere per ciascuno la modalità Dynamic Island (posizione della fotocamera o personalizzata), la modalità notch o di nasconderla. Con un solo schermo questa impostazione è nascosta e si usa l’aspetto globale; ricollegando gli schermi si ripristinano le configurazioni salvate. L’espansione, le azioni rapide, la registrazione e i messaggi temporanei sostituiscono solo l’isola del proprio schermo. Puoi scegliere su quali schermi mostrare le notifiche di attività. Per ogni schermo su cui appare l’isola, scegli separatamente il materiale dello stato compresso: nero, vetro satinato o Liquid Glass. Gli schermi senza una scelta individuale usano il materiale globale.

In Impostazioni → Notifiche e benessere, attiva «Mostra l’isola quando è inattiva» per vedere un’isola con il materiale scelto per lo stato compresso in modalità tacca o nella posizione della fotocamera quando non ci sono attività. Disattiva l’opzione per nasconderla quando è inattiva. Le isole in posizione personalizzata restano visibili. Se gli schermi usano modalità diverse, l’impostazione indica quelli interessati.

«Isole fluttuanti in modalità ridotta» è disattivato per impostazione predefinita. Al notch o nella posizione della fotocamera, avvisi temporanei, quote e avanzamento dei download compaiono in capsule laterali. C’è al massimo una capsula per lato. Il silenziamento del microfono è un avviso temporaneo che segue la priorità dei promemoria temporanei e scompare automaticamente al termine della durata di feedback visivo esistente. Non compare un’icona permanente per un dispositivo silenziato. Tutte le capsule hanno la stessa altezza di quella della modalità silenziosa. Le attività IA prolungate e i contenuti multimediali restano nell’isola principale. In entrambi gli stili delle quote, l’icona del fornitore è al centro dell’anello. Lo stile compatto mostra solo l’anello e l’icona; quello dettagliato aggiunge i valori. La larghezza della capsula dettagliata si adatta al contenuto. La mascotte si sposta verso l’esterno sul proprio lato. Nell’animazione in stile iPhone, la capsula si allontana dall’isola principale e allunga un ponte più spesso sul lato dell’isola principale e più sottile verso la capsula, speculare a sinistra e a destra, che infine si restringe e si spezza. A riposo, la capsula è completamente separata. Quando scompare, il movimento si inverte e la capsula si ricongiunge all’isola principale. Le capsule restano visibili negli screenshot. Tutte le isole fluttuanti e i ponti temporanei ereditano il materiale ridotto selezionato — nero, vetro satinato o Liquid Glass —, inclusa la scelta per ciascuno schermo.

Nelle build di debug, `ZISLA_DEBUG_COLLAPSED_BUBBLES=1 make run` inserisce attività IA, quote e download simulati. Usa `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed make update` per i valori dettagliati delle quote. `make run` e `make update` passano questa variabile di ambiente solo alle build di debug. Usa `ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1 make update` per ripetere la stessa sequenza di entrata e uscita, con una pausa tra le fasi. Puoi abbinarlo a `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed` per mostrare i valori delle quote. Questa animazione non modifica l’impostazione Riduci movimento di macOS.

Esegui `ZISLA_DEBUG_DOWNLOAD_PROGRESS=1 make update` per simulare un download in modalità tacca o nella posizione della fotocamera. La linea di avanzamento parte da sinistra e percorre il contorno in senso orario in 4 secondi. Il contorno resta completo per 1 secondo, poi il ciclo si ripete. Esegui `make update` per chiudere l’anteprima.

## Finestra

L'isola principale mantiene un solo pannello `.borderless + .nonactivatingPanel`:

- Usa il livello `.statusBar` e non copre il blocco schermo o i menu di sistema.
- `.canJoinAllSpaces + .fullScreenAuxiliary` supporta Spaces e normali app a tutto schermo.
- L'espansione al passaggio del puntatore non chiama mai `NSApp.activate`, quindi non sottrae il focus all'app corrente.
- Lo stato nascosto usa `orderOut`, evitando che una finestra trasparente occupi l'area della barra dei menu.

I pannelli di notifica sinistro e destro vengono creati quando servono e nascosti appena le code sono vuote.

Le schede usano pannelli senza attivazione. Per impostazione predefinita, si trovano sopra le icone della Scrivania e sotto le finestre normali. Zisla salva i fissaggi in desktop-pins nella propria cartella dati. Le schede del ripiano, delle note e del calendario fanno riferimento agli originali. Quelle degli appunti conservano una copia locale.

La tavolozza usa un pannello indipendente che non attiva l’app. Riceve il focus della tastiera quando lo apri. Se l’integrazione è attiva, la selezione passa il relativo UUID a `/usr/bin/shortcuts` come argomento separato. Zisla include la tavolozza nelle immagini degli schermi e chiude il pannello prima di mostrare la selezione dell’area da acquisire.

## Trasferimento sulla rete locale

La vaschetta apre il listener HTTP all'avvio della condivisione. Il listener si associa a un indirizzo IPv4 Wi-Fi o Ethernet e verifica la sottorete del destinatario. L’URL casuale autorizza più download della selezione fino alla scadenza. Ogni download chiude la propria connessione. Il listener e il descrittore del file vengono rilasciati alla scadenza, all’annullamento, se il listener o la lettura non riescono, oppure all’uscita dall’app. Le voci ZIP temporanee vengono rimosse dalla directory dopo l'apertura.

## Stato e concorrenza

Nella stessa riga di Qoder puoi selezionare separatamente “Internazionale” e “Cina”. Titolo, campo di inserimento e azioni di ogni credenziale web restano sulla stessa riga. Durante lo scorrimento, le righe espanse si riducono leggermente sul bordo superiore e si ingrandiscono su quello inferiore. “Riduci movimento” disattiva questo effetto.

- AppKit, stato SwiftUI e gestione delle finestre restano su `MainActor`.
- La pulizia esclude elementi protetti dalla cancellazione, file di comunicazione come socket e cartelle inaccessibili di altri account. L’accesso completo al disco non elimina queste restrizioni. Le cartelle protette non vengono svuotate ricorsivamente; gli errori di accesso reali restano visibili.
- All’uscita vengono salvate le statistiche di digitazione e le attività del riepilogo giornaliero senza attendere un arresto hardware bloccato del mixer. Disattivare il mixaggio mentre zisla resta aperto ripristina comunque la riproduzione prima del termine dell’operazione.
- Il monitoraggio in background apre il sensore del coperchio e crea il livello di animazione solo quando l’animazione è attiva; disattivarla o sospendere la sessione interrompe il polling. Rilevamento multimediale e mixaggio delle app condividono un monitor di riproduzione. I processi audio inattivi saltano le richieste PID del microfono.
- La pulizia registra gli elementi di cui è confermata l’assenza senza aumentare il numero di elementi spostati o i byte liberati. Uno spostamento interrotto nel Cestino viene ritentato una sola volta dopo la verifica dell’identità originale del file e dell’idoneità alla pulizia. Gli errori di autorizzazione restano errori.
- Il LaunchAgent di debug parte con `make run` o `make update`, riparte dopo uscite anomale e resta fermo dopo un’uscita riuscita. `make stop` continua a rimuovere le risorse gestite.
- `CodexSessionActivityDetector` interroga ogni processo antenato condiviso una volta per scansione. I risultati non passano alla scansione successiva, che verifica nuovamente i cambiamenti dei processi.
- Dopo un errore di accesso a un file, la pulizia verifica l’accesso completo al disco attuale. Solo un accesso negato o non ancora richiesto apre l’assistente; un’autorizzazione concessa o uno stato sconosciuto mantiene l’errore senza una nuova richiesta.
- `AIStateMonitor` rilascia gli oggetti Foundation temporanei dopo ogni esecuzione di un rilevatore di attività, anche in caso di errore. I risultati e i percorsi monitorati restano disponibili dopo il rilascio.
- Download, meteo e richieste GitHub usano actor.
- `VideoDownloadFaviconStore` condivide la richiesta in corso per ogni host normalizzato. Annullare un’attesa non annulla la richiesta condivisa; al termine ne rimuove il riferimento, mantenendo cache e ordine dei tentativi alternativi.
- `FocusModeStatusStore.Reader` riutilizza il JSON analizzato finché identità, dimensione e date di modifica e cambiamento di stato del file restano invariate. Ogni controllo valuta comunque la scadenza rispetto all’ora attuale. Durante i controlli periodici, la disponibilità viene pubblicata solo quando cambia, così i controlli senza variazioni non aggiornano le viste dell’applicazione.
- Lo stato AI scritto dagli hook viene osservato tramite eventi del filesystem sulla directory. Ogni fonte di sessioni AI confronta data di modifica e dimensione dell'ultimo file locale di sessione o attività e riutilizza la cache di parsing se nulla cambia.
- Il rilevamento automatico legge solo eventi strutturati, marcatori fissi e metadati necessari a determinare lo stato delle attività. Non legge prompt o risposte; un errore del parser di un provider non blocca gli altri.
- Le quote degli account AI sono rilevate separatamente dai fornitori. Le quote Gemini e Claude/GPT di Antigravity mantengono periodi di ripristino e avvisi propri. La quota di chat ordinaria di Gemini App usa il Cookie web salvato dell’account Google scelto; Gemini CLI mantiene la fonte OAuth locale. Le quote mancanti non vengono stimate. Gli “Avvisi di quota bassa” sono temporanei e si chiudono automaticamente. Per mantenere visibile la quota, attiva “Informazioni permanenti sulla quota” in Impostazioni → AI. L’opzione è disponibile per le isole in posizione personalizzata e per Modalità tacca o Posizione della fotocamera con “Isole fluttuanti in modalità ridotta” attivato. La visualizzazione permanente resta attiva quando terminano le attività AI. Gli interruttori delle quote restano disattivati senza credenziali di accesso valide. Installa l’app o la CLI prima di attivare il monitoraggio. Salva i Cookie del sito prima di attivare la quota corrispondente. Monitoraggio e visualizzazione di Gemini e Claude/GPT in Antigravity restano separati. Per Gemini App, salva il Cookie di gemini.google.com/usage di qualsiasi account Google da monitorare; Gemini CLI è indipendente. Configura il cambio automatico della modalità energetica in Impostazioni → Stato del sistema e pulizia → Modalità energetica.
- Il ritardo di chiusura usa `Task` annullabili e un token di generazione, così una vecchia operazione non può nascondere un'isola già riaperta.
- Lo stato nascosto non usa `TimelineView`, timer a 60 Hz o invii continui di animazioni.
- La corrispondenza dei contenuti salvati di Azioni rapide (`ClipboardAssistantSavedContentMatcher`) viene eseguita in modo differito solo se nessun rilevatore più specifico reclama il testo copiato, controlla Note rapide e la cronologia SQLite nell’ordine di priorità configurato escludendo le autocorrispondenze esatte, verifica il permesso di Automazione prima di leggere silenziosamente Apple Note senza aprire l’app né mostrare richieste, e sopprime il riavvio tramite il `changeCount` degli appunti quando copia il risultato.

## Rilevamento dei media

MediaRemote fornisce titolo, copertina, avanzamento e controlli. Le proprietà degli oggetti processo di Core Audio 14.4+ confermano un flusso di uscita attivo e identificano l'app sorgente quando mancano i metadati. Elenco dei processi e stato di uscita usano listener delle proprietà con verifiche periodiche limitate; non acquisiscono contenuti audio e non richiedono Registrazione schermo o Accessibilità. Sorgenti in pausa, ferme o silenziate non restano nell'area media. I listener Core Audio per l’elenco dei processi e l’uscita vengono registrati e rimossi in serie fuori dal thread principale, scartando i risultati delle sessioni obsolete.

## Registrazione e mixer delle applicazioni

Registrazione schermo e mixer del volume sono percorsi separati dal rilevamento dei metadati. La registrazione richiede Registrazione schermo e le autorizzazioni dei microfoni/fotocamere abilitati, salva localmente i media selezionati e gestisce i progetti nella cartella di registrazione scelta. Il mixer usa tap Core Audio su macOS 14.4+ e richiede Registrazione audio di sistema.

Le esportazioni GIF a una o più tracce usano `RecordingExportFrameProviding` per leggere e comporre i fotogrammi. `RecordingExportGIFWriter` condivide il ciclo, l’avanzamento e la finalizzazione; le regole di output e salvataggio restano invariate. La compressione GIF usa una tabella di ricerca fissa da 32 KiB per i codici limitati a 12 bit, mantenendo la tavolozza, le durate e i controlli di annullamento esistenti.

L’esportazione MP4 si completa anche se l’audio termina prima del video, mantenendo l’intera durata del montaggio e gli intervalli di silenzio.

Per sostituire l’indicatore di volume e luminosità servono Monitoraggio input e Accessibilità. Gli indicatori della tastiera richiedono Monitoraggio input. Il mixer delle app usa Registrazione audio di sistema. Controlla i permessi e apri Impostazioni di Sistema da Impostazioni → Permessi. Gli avvisi di utilizzo di fotocamera e microfono appaiono nell’isola compressa. Gli avvisi leggono solo lo stato di attività. Un microfono rosso barrato conferma che l’ingresso predefinito è disattivato. Con il mixer aperto e il controllo di silenziamento del microfono attivo, il permesso microfono già concesso abilita un indicatore orizzontale che si illumina con il volume della voce e mantiene grigie le tacche non raggiunte. L’acquisizione termina chiudendo la pagina, disattivando il controllo, silenziando il microfono, bloccando lo schermo o revocando il permesso. L’audio non viene salvato. L’indicatore riempie la larghezza disponibile della riga con tacche sottili. Usa l’icona del microfono per disattivarlo o riattivarlo. L’avviso di utilizzo del microfono mostra un’icona bianca a sinistra e solo “In uso” a destra, senza pulsante di chiusura. Brevi interruzioni dello stato di attività non ripetono l’avviso. Quando l’isola è espansa, la conferma di disattivazione o riattivazione del microfono appare al suo interno. L’indicatore del microfono mostra lo stato dell’ingresso: spento quando è silenziato e acceso quando viene riattivato.

## Materiali

In Impostazioni → Generale → Stile Dynamic Island, «Aspetto di Dynamic Island» offre «Scheumorfico» o «Piatto» (predefinito); lo stile scheumorfico include un timer meccanico con tamburo metallico graduato e indice fisso, regolabile trascinando o scorrendo, mantenendo le forme pulite dei pulsanti con sfumature vitree sottili, accenti luminosi al passaggio o all’attivazione ed effetto di incavo alla pressione; i riflessi restano discreti. Il tamburo non modifica la durata mentre il timer è in funzione o in pausa. «Pulisci Schermo» espande il nero dal clic all’intero schermo (subito con Riduci movimento); «Mantieni Display Attivo» scheumorfico mantiene sole e testo a sinistra e un flusso luminoso dorato diffuso a destra, con movimento tenue continuo solo quando attivo e immobile con Riduci movimento.

macOS 26 usa un singolo livello SwiftUI `glassEffect`; macOS 14/15 usano un singolo livello `NSVisualEffectView`. Riduci trasparenza attiva uno sfondo opaco. L'isola non sovrappone più livelli di sfocatura o materiale.

## Limiti di sicurezza dei download

Swift avvia `yt-dlp` con `Process.executableURL` e un array di argomenti; l'URL è sempre un valore argv separato dopo `--`. Configurazione a runtime, plugin ed exec sono disabilitati, le pipe di output vengono svuotate contemporaneamente e l'avanzamento viene analizzato tramite un marcatore JSON.

Un'attività riesce solo se il codice di uscita è 0, il percorso di output esiste e il percorso risolto resta dentro la directory autorizzata. Ogni attività pulisce solo la propria directory temporanea identificata da UUID.

## Verifica e download degli aggiornamenti

Il canale selezionato determina il codice del paese dell'IP pubblico una volta per avvio. Sparkle recupera l'appcast firmato per la build installata, scarica lo ZIP via HTTPS, verifica le firme EdDSA dell'archivio e del feed prima dell'estrazione, sostituisce l'app e la riavvia. `CN` usa prima Gitee (`update-release` per Release, `preview` per Preview), poi ritenta una volta il feed GitHub corrispondente; gli altri paesi usano l'ordine inverso. Se la ricerca del paese non riesce, resta la priorità Gitee. Ogni feed punta a uno ZIP firmato sul proprio host.

Il rilascio pubblica un appcast per architettura accanto al comune `appcast.xml`. Un'installazione a singola architettura richiede il feed della propria slice (una slice x86_64 eseguita tramite traduzione richiede `arm64`), quindi non viene sostituita dalla build Universal. Un'installazione Universal conta le slice del proprio eseguibile e continua a usare `appcast.xml`, che serve anche le versioni precedenti agli aggiornamenti separati per architettura. Cambiare canale modifica le verifiche automatiche e manuali e reimposta il prossimo ciclo Sparkle. La chiave pubblica integrata non contiene informazioni di account; quella privata resta nel Portachiavi macOS del responsabile del rilascio o in un file protetto separato.
