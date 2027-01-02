# zisla per macOS

Le attività di immagini, PDF e audio mostrano animazioni specifiche: lucchetto che si chiude per la cifratura, timbro per la filigrana, contenuto che si restringe nella compressione e forme d’onda che cambiano nel montaggio audio. I conteggi restano visibili. Riduci movimento mantiene ferma l’illustrazione. Esegui `ZISLA_DEBUG_MOTION=processing make update` dalla radice del repository per aprire Impostazioni con Strumenti immagine selezionato. Ogni pagina dell’operazione mostra la propria animazione di elaborazione. Passa tra gli strumenti immagine, PDF e audio dalla barra laterale per vedere tutte le 49 animazioni. Questa modalità non elabora file. Esegui `make update` senza la variabile per ripristinare il funzionamento normale.

**Italiano** | [English](../../../../mac/README.md) | [简体中文](../../../../mac/README.zh-CN.md) | [Altre lingue](../../README.md)

Questa directory contiene l'implementazione macOS di zisla. Sposta il puntatore al centro della parte superiore dello schermo per espandere l'isola; allontanalo per nasconderla. L'app usa AppKit `NSPanel`, SwiftUI e servizi basati su eventi, senza una finestra trasparente permanente né un ciclo di rendering mentre è nascosta.

Queste funzioni rispecchiano il codice sorgente attuale e includono implementazioni non ancora pubblicate. Consulta le note della versione installata per verificarne la disponibilità.

Target Swift, ID del bundle, directory dei dati locali e `zislactl` usano tutti l'identificatore zisla. Gli aggiornamenti migrano automaticamente dati e preferenze delle versioni precedenti.

Sono supportati macOS 14 e successivi. macOS 26 usa Liquid Glass; macOS 14/15 usano il materiale di sistema nativo.

Quando apri le impostazioni, compare una barra di scorrimento sottile se il contenuto della barra laterale supera l’area visibile. Rimane nascosta quando tutto il contenuto rientra nell’area. Scegli Esci in fondo alla barra laterale delle impostazioni. Le statistiche di digitazione e le attività del riepilogo giornaliero in attesa vengono salvate prima della chiusura. Se il salvataggio non riesce, l’app resta aperta per consentire un nuovo tentativo.

## Funzioni

### 12 moduli dell'isola

Quando un’altra app usa il microfono mentre è disattivato, l’isola mostra brevemente lo stato di microfono disattivato.

Nella stessa riga di Qoder puoi selezionare separatamente “Internazionale” e “Cina”. Titolo, campo di inserimento e azioni di ogni credenziale web restano sulla stessa riga. Durante lo scorrimento, le righe espanse si riducono leggermente sul bordo superiore e si ingrandiscono su quello inferiore. “Riduci movimento” disattiva questo effetto.

| Modulo | Funzioni implementate |
| --- | --- |
| Home | Riassume quando serve il timer Pomodoro corrente, la prima attività AI attiva, i download nativi e l'avanzamento di più download del browser. |
| Suoni e statistiche della tastiera | 20 timbri integrati; statistiche di digitazione locali attivabili separatamente, tendenze, timeline delle applicazioni e mappa per singolo tasto. |
| Trasferimento | Trascina file, media o link nell'area superiore per conservarli nella vaschetta, mostrarli nel Finder o aprire il menu di condivisione di sistema. Gli screenshot conservati hanno schede blu larghe il doppio e una categoria propria, con copia immagine, esportazione PNG ed eliminazione. Comprimi file e cartelle selezionati in ZIP, ridimensiona o converti immagini con gli strumenti immagini e rimanda i risultati riusciti alla vaschetta; importa immagini, video e audio nella libreria dello studio conservando progetto e timeline correnti. L’oscuramento intelligente trova sul Mac il testo sensibile selezionato e lo copre con sfocatura o mosaico. Puoi regolare l’intensità; la sfocatura parte da un livello medio. Il mosaico sostituisce l’area coperta con blocchi sintetici opachi senza campionare i pixel originali. |
| Appunti | Cronologia locale ricercabile, filtri per immagini, URL e file e preferiti; cronologia e Azioni rapide (incluso il rilevamento locale dei link) hanno interruttori indipendenti. Le nuove immagini entrano nella coda locale di riconoscimento: cerca il testo per ritrovare l'originale oppure fai clic destro per riconoscerlo o copiarlo. La riconoscizione in corso può essere annullata; quella in background non copia automaticamente il testo. |
| Monitoraggio AI | Riunisce attività, stato, tendenze token, mappe dei contributi e notifiche laterali da CLI, app desktop e IDE supportati. | Impostazioni → AI → Monitoraggio di attività e utilizzo mostra solo gli agenti rilevati e legge i loro percorsi locali esistenti. Ogni interruttore controlla la raccolta di attività e token del provider; le quote degli account si configurano separatamente. Disattivare il monitoraggio AI interrompe il suo lavoro in background.
| Download | Usa `yt-dlp` per video e audio; senza `ffmpeg`, AVFoundation combina le tracce compatibili ed è disponibile un percorso Bilibili di sola lettura. I download mostrano l’avanzamento in percentuale e un’animazione a onde al termine. |
| Agenda | Meteo della posizione corrente e di fino a sei località salvate; consulta, crea ed elimina eventi e promemoria e segna questi ultimi come completati. L’ora di aggiornamento del meteo appare nell’intestazione, a sinistra del pulsante di aggiornamento. Se i dati meteo sono incompleti, altre fonti completano il risultato più dettagliato; i dati disponibili restano visibili se non è possibile ottenere il resto. |
| Posta | Legge account Mail.app selezionati: posta in arrivo, stato di lettura, risposte, composizione e spostamento nel cestino. La posta in arrivo si aggiorna in background ogni 5 minuti. L’azione in blocco contrassegna come letti i messaggi già mostrati nell’elenco corrente. L’elenco delle email scorre solo in verticale; mittenti, oggetti e anteprime lunghi vengono troncati a fine riga. Quando l’elenco può scorrere, la barra di scorrimento resta visibile senza cambiare la larghezza delle righe. Quando riapri l’isola, ritrovi il messaggio selezionato se è ancora nell’elenco. |
| Note | Usa Note di Apple come unica fonte per consultare, modificare, creare ed eliminare note Markdown, con anteprima e scrittura automatica delle modifiche. |
| Mixer volume applicazioni | Su macOS 14.4+, modifica volume e silenziamento di ogni app in riproduzione e ne ricorda il volume; richiede Registrazione audio di sistema. |
| Utilità | Timer Pomodoro con un singolo suono e notifica locale alla fine, modalità attiva, prevenzione dello stop per inattività, pulizia schermo/tastiera, suggeritore, specchio fotocamera e svuotamento del cestino con conferma. Il nome del timer vale solo per la sessione corrente e torna a quello predefinito quando termina o viene annullata. Quando l’isola è compressa, il sole indica che lo schermo resta acceso e il portatile indica che la sospensione per inattività è bloccata. Attivare Mantieni Display Attivo disabilita l’impostazione di stop del sistema. Disattivare la funzione riabilita l’impostazione se il timer «Mac e schermo attivi a tempo» è inattivo. L’impostazione resta attiva anche chiudendo zisla; riapri zisla e disattiva direttamente la funzione per ripristinare lo stop normale. Impostazioni → Funzioni → Strumenti e monitoraggio. Attiva «Strumenti» per usare «Mac e schermo attivi a tempo»; non esiste un interruttore separato. Apri Strumenti e fai clic su «Mac e schermo attivi a tempo». Imposta la durata e fai clic su «Avvia». La durata predefinita è di 30 minuti. Controlla il tempo rimanente in Strumenti. Il timer mantiene acceso lo schermo e impedisce lo stop per inattività o con il coperchio chiuso anche se disattivi «Mantieni Display Attivo». Fai clic su × per terminare prima oppure attendi la scadenza. Concedi l’autorizzazione di amministratore se richiesta. Lo schermo integrato può spegnersi quando il coperchio è chiuso. Il timer ripristina l’impostazione di stop che ha modificato quando scade, quando lo annulli, quando disattivi la funzione o quando esci da zisla, se «Mantieni Display Attivo» è disattivato. |
| Sistema | CPU, GPU, memoria, disco, rete, temperatura e ventole; libera memoria e analizza cache, registri e dati temporanei eliminabili in sicurezza, oltre alla salute della batteria e ai livelli degli accessori. | I grafici caricano l’intervallo di date scelto; le esportazioni conservano la cronologia completa. Configura il cambio automatico della modalità energetica in Impostazioni → Stato del sistema e pulizia → Modalità energetica. |

Come lo specchio, il suggeritore si chiude con il pulsante × in alto a destra. Quando si chiude lo specchio o il suggeritore, il contenuto dello strumento scompare gradualmente e quello dell’isola appare. La superficie resta centrata orizzontalmente mentre cambiano larghezza e altezza. Con Riduci movimento attivo, il contenuto cambia subito.

**Controlli audio e video di sistema**

Impostazioni → Impostazioni audio e video di sistema

Gli interruttori sono attivi per impostazione predefinita. Usa «Impostazioni → Funzioni → Mixer del volume delle app» per attivare o disattivare l’intera funzione. Gestisci ogni controllo in questa pagina, incluso il volume delle app. Abilita DDC/CI nel menu dello schermo esterno. Il mixer mostra solo i controlli di luminosità e volume degli altoparlanti supportati dallo schermo e dal collegamento. In «Stile di visualizzazione» scegli «Chiuso» o «Espansione compatta» per l’indicatore di volume e luminosità. La retroilluminazione della tastiera e il blocco maiuscole hanno interruttori separati. Se l’indicatore nell’isola non è disponibile, macOS gestisce i tasti. Ogni app mostra icona, nome, cursore del volume e pulsante di silenziamento su una riga. I monitor esterni mostrano il volume a sinistra e la luminosità a destra sulla stessa riga. Gli indicatori di volume e luminosità seguono la priorità «Suggerimento temporaneo». Sostituiscono temporaneamente i contenuti chiusi con priorità inferiore sullo schermo interessato e li ripristinano al termine. Sono supportate la Modalità tacca e la Modalità Dynamic Island.

Premi Control–Option–Command–X per disattivare o riattivare il microfono. Puoi registrare una nuova scorciatoia nella stessa sezione. Le scorciatoie salvate vengono mantenute. Per sostituire l’indicatore di volume e luminosità servono Monitoraggio input e Accessibilità. Gli indicatori della tastiera richiedono Monitoraggio input. Il mixer delle app usa Registrazione audio di sistema. Controlla i permessi e apri Impostazioni di Sistema da Impostazioni → Permessi. L’anello in Impostazioni → Permessi mostra il numero di permessi concessi rispetto al totale. Gli avvisi di utilizzo di fotocamera e microfono appaiono nell’isola compressa. Gli avvisi leggono solo lo stato di attività. Un microfono rosso barrato conferma che l’ingresso predefinito è disattivato. Con il mixer aperto e il controllo di silenziamento del microfono attivo, il permesso microfono già concesso abilita un indicatore orizzontale che si illumina con il volume della voce e mantiene grigie le tacche non raggiunte. L’acquisizione termina chiudendo la pagina, disattivando il controllo, silenziando il microfono, bloccando lo schermo o revocando il permesso. L’audio non viene salvato. L’indicatore riempie la larghezza disponibile della riga con tacche sottili. Usa l’icona del microfono per disattivarlo o riattivarlo. L’avviso di utilizzo del microfono mostra un’icona bianca a sinistra e solo “In uso” a destra, senza pulsante di chiusura. Brevi interruzioni dello stato di attività non ripetono l’avviso. Quando l’isola è espansa, la conferma di disattivazione o riattivazione del microfono appare al suo interno. L’indicatore del microfono mostra lo stato dell’ingresso: spento quando è silenziato e acceso quando viene riattivato.

La regolazione della retroilluminazione della tastiera ne mostra la luminosità nell’isola. La tastiera deve consentire la lettura del livello. Premendo Caps Lock, l’isola mostra lo stato attivo o disattivo.
- «Specchia notifiche di sistema» (disattivato di default, in Impostazioni → Info → Altri) mostra i banner di macOS di altre app nella Dynamic Island tramite accesso Accessibilità basato su eventi, senza polling. Fai clic per aprire l’app di origine o premi × per chiuderlo; gli avvisi di Zisla sono esclusi. La pagina Home espansa conserva le notifiche recenti per 30 minuti (in pausa finché è aperta), impila ed espande quelle della stessa app e aggiunge un pulsante di cancellazione rapida nella barra Home.

### Trasferimento sulla rete locale

1. Trasferimento sulla rete locale è attivo per impostazione predefinita. Puoi disattivarlo in Impostazioni → Info → Altri → Ripiano. Nella vaschetta, fai clic destro su un file, una cartella o un’istantanea conservata, oppure apri Azioni dopo una selezione multipla. Seleziona Trasferimento sulla rete locale, inserisci la validità del link, da 1 a 60 minuti (10 per impostazione predefinita), poi premi Avvia condivisione. La finestra di condivisione si apre al centro dello schermo in cui si trova il puntatore e resta centrata quando le dimensioni del contenuto cambiano.
2. Premi Copia link per condividere l’URL. Su un iPhone, un dispositivo Android o un PC Windows collegato alla stessa rete locale fidata, scansiona il codice QR o apri il link copiato nel browser. Premi Scarica. Le cartelle e le selezioni multiple si scaricano in formato ZIP.

Puoi riutilizzare il link fino alla scadenza. Se uno dei dispositivi perde la connessione alla rete locale, il link è irraggiungibile. Se entrambi si riconnettono alla stessa rete prima della scadenza e il Mac mantiene l’indirizzo, il link può tornare a funzionare. Fai clic sul pulsante di chiusura nella barra del titolo, premi Esc o disattiva la funzione per revocare il link. I file viaggiano su HTTP senza cifratura.

### Incolla in sequenza

Raccogli testo, immagini e file, anche duplicati, e incollali uno alla volta nell’ordine di copia. Incolla in sequenza è disattivato per impostazione predefinita. Al termine della raccolta e ogni volta che incolli un elemento, l’Isola dinamica mostra un’anteprima del prossimo elemento e il numero di elementi rimasti.

Attiva Incolla in sequenza in Impostazioni → Funzioni → Media e file. Personalizza le scorciatoie in Impostazioni → Info → Altri.

1. Premi una volta la scorciatoia «Avvia o interrompi la raccolta» oppure scegli «Avvia raccolta» dall’icona di zisla nella barra dei menu.
2. Copia gli elementi nell’ordine desiderato, poi premi di nuovo la stessa scorciatoia o termina la raccolta dalla barra dei menu. L’Isola dinamica segnala l’avvio e la fine della raccolta e ogni aggiunta alla coda.
3. Attiva una destinazione che supporti Incolla e scegli «Incolla l’elemento successivo» nella barra dei menu oppure premi la relativa scorciatoia una volta per elemento. Usa la barra dei menu o la scorciatoia «Svuota coda» per svuotare gli elementi rimasti.

Le scorciatoie predefinite sono ⌃⇧⌘D per «Avvia o interrompi la raccolta», ⌃⇧⌘P per «Incolla l’elemento successivo» e ⌃⇧⌘R per «Svuota coda». Ogni scorciatoia richiede Controllo, Maiuscole, Comando e una lettera libera e può essere cancellata in qualsiasi momento. Le scorciatoie non valide, in conflitto o non disponibili vengono cancellate automaticamente e segnalate nell’Isola dinamica. Comando+V resta la scorciatoia di sistema per incollare. Per incollare serve l’accesso ad Accessibilità su macOS. Command+V incolla nel campo attuale, inclusi i campi password e gli editor personalizzati. La raccolta ignora le app di origine escluse in Azioni rapide e le copie contrassegnate come private o temporanee.

Le Azioni rapide per i contenuti copiati restano in pausa durante la raccolta e riprendono alla prima copia dopo la fine della raccolta. La coda resta in memoria e si svuota disattivando la funzione. Se la destinazione o gli appunti cambiano prima dell’invio, o se l’invio non riesce, l’elemento resta disponibile. Una copia più recente viene conservata. Le copie sovrascritte tra due controlli degli appunti non sono recuperabili.

### Funzioni tra moduli

- **Elementi fissati sulla Scrivania** — Impostazioni → Funzioni → Finestra → Elementi fissati sulla Scrivania. Fai clic con il tasto destro su un elemento in «Ripiano», «Cronologia degli appunti», «Note Rapide» o «Eventi Calendario» e scegli «Fissa sulla Scrivania». Trascina la scheda dall’intestazione. Trascina la maniglia nell’angolo in basso a destra o un bordo della scheda per ridimensionarla. Le immagini mantengono le proporzioni originali. Trascina l’anteprima di un file fissato nel Finder o in un’altra app. Seleziona il testo nella scheda e premi Command+C per copiarlo. Fai clic su una scheda per metterla in evidenza. Fai clic su un punto vuoto della scrivania per mettere in evidenza tutte le schede. Se la trasparenza è attiva, tornando alla finestra di un’app le schede usano Liquid Glass su macOS 26 o versioni successive e vetro satinato sulle versioni precedenti. Le anteprime compatte mostrano l’inizio e la fine del testo. Fai clic sulla scheda e scorri al suo interno per leggere tutto il testo. Scegli «Modifica» per modificare il contenuto completo. Durante la modifica del testo in una scheda, premi Comando+S o Comando+Invio per salvare o Esc per annullare. Copia con Command+C e incolla con Command+V. Annulla con Command+Z e ripristina con Command+Shift+Z. Scegli «Sempre in primo piano» per tenere la scheda davanti alle finestre delle app. Scegli «Non tenere più in alto» per riportarla sulla Scrivania. Scegli «Chiudi» per rimuovere una scheda. Disattiva «Elementi fissati sulla Scrivania» per nasconderle tutte e riattiva l’opzione per ripristinarle. Premi Command+W per chiudere la scheda. Salvare le modifiche a una scheda degli appunti aggiorna la scheda e aggiunge una nuova voce alla cronologia. Il testo del ripiano, le note e gli elementi del calendario vengono salvati nell’originale. Immagini, video e altri file sono di sola lettura.
- **In riproduzione:** MediaRemote mostra copertina, titolo, avanzamento, testi scorrevoli e controlli, inclusi i pulsanti per saltare indietro e avanti (15 s per impostazione predefinita; 5, 10, 15, 30, 60 s o disattivato in Impostazioni → Informazioni di sistema → Intervallo di salto); Core Audio identifica l'app sorgente come ripiego. Le sorgenti in pausa, ferme o silenziate sono nascoste. In stato compresso, la modalità dettagliata torna automaticamente a quella compatta quando mancano testi sincronizzati o durante la riproduzione video. Se i metadati MediaRemote globali mancano o si riferiscono a un’altra app, zisla interroga l’app audio attiva tramite bundle ID per mostrare il titolo del contenuto riprodotto prima di ripiegare sul nome dell’app.
- **Download del browser:** mostra fonte e avanzamento di Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera e Arc nella Home, nello stato compatto e nelle notifiche laterali. La sola presenza di un file `.crdownload` nella cartella temporanea di sistema non fa comparire una scheda di download.
- **Input vocale:** scorciatoie a commutazione o premi-per-parlare, scorciatoie globali personalizzate, riconoscimento di sistema, organizzazione locale o remota delle trascrizioni e cronologia locale delle registrazioni. Il plugin ufficiale facoltativo «LipSense» (`dev.zisla.lip-reading`, disattivato per impostazione predefinita) esegue modelli locali di lettura labiale in inglese e mandarino, scaricabili separatamente. LipSense esegue l’inferenza INT8 ONNX in locale e scarica automaticamente il modello inattivo. Configura la scorciatoia e la modalità di registrazione in Impostazioni → Input Vocale. Attiva LipSense una sola volta in Impostazioni → Plugin. La pagina Input Vocale mostra lo stato della combinazione e l’accesso al modello. Il riconoscimento vocale di sistema supporta cinese e inglese. LipSense offre modelli di lettura labiale per entrambe le lingue. Il modello cinese occupa circa 1,1 GB ed è concesso in licenza solo per la ricerca non commerciale. Per scaricare il modello di lettura labiale e il vocabolario, zisla prova prima ModelScope se la zona del Mac è impostata su Cina continentale e Hugging Face nelle altre zone. Se il download non riesce, prova l’altra fonte. Scarica il modello in Impostazioni → Input Vocale. Il download continua quando chiudi le impostazioni. Segui l’avanzamento in una scheda dedicata nella pagina Inizio dell’Isola dinamica In Impostazioni → Input vocale, scegli una lingua di riconoscimento oppure segui quella del sistema. Scarica ogni modello di lettura labiale separatamente. Quando il modello corrispondente è installato e l’accesso alla fotocamera è concesso, LipSense combina audio e lettura labiale nell’input vocale globale, in Glider e in Luma / Orbit. Aggiunge inoltre in Input vocale la modalità predefinita e scorciatoie facoltative per combinato, solo voce e solo lettura labiale. I pesi del modello mandarino sono destinati solo alla ricerca non commerciale.
- **Azioni rapide:** dopo ogni copia, una piccola notifica dell'isola mostra anteprima e azioni: aprire link, mostrare file nel Finder, cercare con motore selezionabile, tradurre, calcolare, creare eventi dalle date riconosciute e salvare testi lunghi o immagini. A download completato o file AirDrop ricevuto, la stessa scorciatoia apre la cartella; ciò dipende dalle azioni rapide e non dall'avanzamento download. Riconosce URL, percorsi, email, telefoni, colori CSS con campioni, calcoli, date/orari, testo in lingua diversa dal sistema, codice, testo con conteggi, immagini con miniature e riferimenti a file. Si attiva con pulsanti, `Command+N` aggiuntivo predefinito o modificatore/pulsante laterale configurato. Offre anche copia tramite pulsante sinistro tenuto più clic destro, inizialmente disattivata, blacklist di app, interruttori per tipo e modalità promemoria leggera.
  L’opzione “Avvisa quando macOS non può aprire un’app” è attiva per impostazione predefinita e richiede l’autorizzazione Accessibilità.
  Scegli il motore in Impostazioni → Azioni rapide → Motore di ricerca. Se la regione di macOS è la Cina continentale, il motore predefinito è Ricerca Yuanbao. Nelle altre regioni è Google. Gli aggiornamenti mantengono la scelta salvata.
  Le Azioni rapide includono «Corrispondenza Note rapide e appunti»: quando copi una parola chiave, cercano voci che contengono quel testo in Note rapide e nella cronologia degli appunti (escludendo corrispondenze identiche) secondo la Priorità di corrispondenza scelta in Impostazioni → Azioni rapide (Prima Note rapide o Prima appunti). L’azione predefinita copia il risultato negli appunti senza riattivare le Azioni rapide, così puoi incollarlo manualmente.
- **CLI e Skills:** rileva, installa, aggiorna e rimuove CLI AI comuni e gestisce Skills locali dalle impostazioni.
- **Animali desktop:** In Impostazioni → Pet puoi vedere in anteprima gli animali integrati e importati. «Animale fisso» mantiene lo stesso animale. «Rotazione casuale» include tutti gli animali per impostazione predefinita. Limita la scelta in «Animali per il sorteggio». Il sorteggio avviene a mezzanotte, ora locale. In «Intervallo di cambio», seleziona «Personalizzato» per impostare una durata da 1 secondo a 99:59:59. Il valore iniziale è di 1 ora. Puoi posizionare l’animale a destra o a sinistra dell’isola. Quando espandi l’isola su uno schermo, gli animali sugli altri schermi restano al loro posto. Controlla l’anteprima del primo fotogramma prima di importare un animale. Gli animali restano visibili in una griglia di 6 colonne, con quelli importati per primi e scorrimento verticale in un’area alta 300 punti. Importa gli animali dalla parte superiore di quest’area e rimuovi quelli importati dalle loro schede. Le schede selezionate usano la stessa superficie neutra Liquid Glass delle impostazioni di aspetto. La barra di scorrimento interna resta visibile e i bordi superiore e inferiore usano gli stessi effetti di dissolvenza e ridimensionamento della pagina delle impostazioni. Nella rotazione casuale, Intervallo di cambio si trova subito sotto Modalità animale, seguito dalla scelta del lato. Nella rotazione casuale, Seleziona Tutto diventa Deseleziona Tutto quando sono selezionati tutti gli animali. Svuotare la selezione nasconde l’animale finché non ne selezioni di nuovo uno.
- **Aggiornamenti:** Release/Preview determina il paese dell'IP pubblico una volta per avvio. `CN` verifica prima l'appcast firmato Gitee e ritenta GitHub una volta; gli altri paesi fanno il contrario. Se la ricerca fallisce, Gitee resta primo. Sparkle scarica, verifica, installa e riavvia. Il canale vale per verifiche automatiche e manuali. I controlli automatici delle versioni dell’app e dei CLI sono giornalieri; i CLI condividono una pianificazione. I controlli manuali restano disponibili. Impostazioni → Feedback e aggiornamenti riunisce segnalazioni, collegamenti a GitHub e Gitee, criteri di aggiornamento, informazioni sulla versione e azioni di aggiornamento. La cronologia delle note in questa pagina mostra 3 versioni per pagina e il testo segue la lingua scelta tra tutte le 17 lingue. Al termine di un aggiornamento compare solo un breve avviso; apri questa pagina per leggere le note, la cui finestra non si apre più automaticamente all’avvio. Fai clic su × per annullare il download. Quando l’aggiornamento è pronto, scegli «Riavvia per completare l’aggiornamento». Scegli «Controlla Aggiornamenti» nel controllo compatto di questa pagina, poi «Scarica l'aggiornamento» se è disponibile una nuova versione; la ricerca, l’avanzamento del download e il riavvio restano qui, senza finestre di aggiornamento separate.
- **Aspetto e interazione:** tema di sistema, chiaro o scuro, superfici trasparenti o satinate, espansione fissata, più schermi, Spaces e schermi esterni senza notch. Con il browser a tutto schermo, porta il puntatore sull’isola per espanderla nello stesso spazio. «Isole fluttuanti in modalità ridotta» è disattivato per impostazione predefinita. Al notch o nella posizione della fotocamera, avvisi temporanei, quote e avanzamento dei download compaiono in capsule laterali. C’è al massimo una capsula per lato. Il silenziamento del microfono è un avviso temporaneo che segue la priorità dei promemoria temporanei e scompare automaticamente al termine della durata di feedback visivo esistente. Non compare un’icona permanente per un dispositivo silenziato. Le attività IA prolungate e i contenuti multimediali restano nell’isola principale. In entrambi gli stili delle quote, l’icona del fornitore è al centro dell’anello. Lo stile compatto mostra solo l’anello e l’icona; quello dettagliato aggiunge i valori. La mascotte si sposta verso l’esterno sul proprio lato. Le capsule si separano e si fondono in stile iPhone lungo ponti che si assottigliano dall’isola principale verso la capsula, speculari sui due lati, e restano visibili negli screenshot. Tutte le isole fluttuanti e i ponti temporanei ereditano il materiale ridotto selezionato — nero, vetro satinato o Liquid Glass —, inclusa la scelta per ciascuno schermo.
- In Impostazioni → Generale → Stile Dynamic Island, «Aspetto di Dynamic Island» offre «Scheumorfico» o «Piatto» (predefinito); lo stile scheumorfico include un timer meccanico con tamburo metallico graduato e indice fisso, regolabile trascinando o scorrendo, mantenendo le forme pulite dei pulsanti con sfumature vitree sottili, accenti luminosi al passaggio o all’attivazione ed effetto di incavo alla pressione; i riflessi restano discreti. Il tamburo non modifica la durata mentre il timer è in funzione o in pausa. «Pulisci Schermo» espande il nero dal clic all’intero schermo (subito con Riduci movimento); «Mantieni Display Attivo» scheumorfico mantiene sole e testo a sinistra e un flusso luminoso dorato diffuso a destra, con movimento tenue continuo solo quando attivo e immobile con Riduci movimento. Nello stile scheumorfico del Toolbox, le icone di pulizia schermo, pulizia tastiera, pulizia file e Cestino sono bianche pure a riposo. L’interno delle icone di schermo, tastiera e Cestino resta trasparente fino al passaggio del puntatore, all’attivazione o all’avvio di un’animazione.
- **Predefiniti:** le nuove installazioni abilitano i moduli. Funzioni, indicatori compatti, notifiche laterali, statistiche della barra dei menu e aggiornamenti sono regolabili separatamente; le installazioni esistenti conservano la configurazione.
- Con più schermi collegati, Impostazioni → Generali → Modalità degli schermi permette di scegliere per ciascuno la modalità Dynamic Island (posizione della fotocamera o personalizzata), la modalità notch o di nasconderla. Con un solo schermo questa impostazione è nascosta e si usa l’aspetto globale; ricollegando gli schermi si ripristinano le configurazioni salvate. L’espansione, le azioni rapide, la registrazione e i messaggi temporanei sostituiscono solo l’isola del proprio schermo. Puoi scegliere su quali schermi mostrare le notifiche di attività. Per ogni schermo su cui appare l’isola, scegli separatamente il materiale dello stato compresso: nero, vetro satinato o Liquid Glass. Gli schermi senza una scelta individuale usano il materiale globale.
- In Impostazioni → Notifiche e benessere, attiva «Mostra l’isola quando è inattiva» per vedere un’isola con il materiale scelto per lo stato compresso in modalità tacca o nella posizione della fotocamera quando non ci sono attività. Disattiva l’opzione per nasconderla quando è inattiva. Le isole in posizione personalizzata restano visibili. Se gli schermi usano modalità diverse, l’impostazione indica quelli interessati.

### Strumenti indipendenti e flussi

- **Catalogo dei plugin:** In Impostazioni → Plugin, cerca i link ufficiali e di terze parti per nome, ID o URL. Il catalogo si trova in `mac/Resources/PluginDirectory.json`. Importa una cartella o un file ZIP. Seleziona Prova per leggere il messaggio del manifest o Elimina per rimuovere la voce locale. Metti `plugin.json` nella radice della cartella. Nel file ZIP il manifesto può trovarsi nella radice o all’interno di una sola cartella. I plugin di terze parti collegati a repository GitHub, Gitee, GitLab, Codeberg, Bitbucket o GitCode mostrano un pulsante Star accanto alle azioni per aprire il link del repository.
- **Glider (plugin ufficiale, disattivato per impostazione predefinita):** Attiva Glider (nome provvisorio) in Impostazioni → Plugin. Le scorciatoie predefinite sono ⌃⇧A per la voce, ⌃⇧B per il testo e ⌃⇧C per selezionare un obiettivo. Il campo di testo è centrato sotto l’Isola dinamica. Il campo di testo prevede l’azione successiva dal contesto locale e dalla cronologia; premi Tab per compilarlo. Su un Mac con chip Apple e macOS 27 o versioni successive, scarica Qwen3-VL 2B in Impostazioni → Glider. La pagina Inizio dell’Isola dinamica mostra una scheda di avanzamento per ogni download. Glider apre l’app indicata e controlla l’immagine e i comandi di accessibilità della finestra di destinazione prima di ogni passaggio. Controlla lo stato di Glider in Info AI → Esegui l’attività. Scegli un modello locale o un canale con chiave API compatibile con le immagini per guidare o controllare il Mac con testo o voce (`⌘D` quando il pannello è attivo). Richiede i permessi Registrazione schermo e Accessibilità. Il modello riceve solo immagini della finestra di destinazione. Le richieste immagine bloccano i reindirizzamenti HTTP, le azioni sensibili richiedono conferma per impostazione predefinita e premere Esc una volta chiude Glider e interrompe l’attività solo quando il pannello Glider ha il focus della tastiera. Disattivato per impostazione predefinita. Usa l’ID ufficiale `dev.wzz.zisla.desktop-assistant`, non sovrascrivibile dai manifesti locali. La velocità di azione include Lento, Bilanciato (predefinito) e Veloce. Glider continua mentre usi altre app. Esc interrompe l’attività solo quando il pannello Glider ha il focus della tastiera. La voce è solo trascritta senza salvare file audio. Supporta protocolli Compatibile con OpenAI, OpenAI Responses, Compatibile Anthropic e Compatibile Gemini. Le azioni sensibili (invio, conferma, eliminazione, acquisto, condivisione, Terminale/Impostazioni/Password, tasti Invio/Elimina/Salva/Chiudi, trascinamenti o passaggi segnalati dal modello) attendono conferma. Si arresta anche in caso di input sicuro, blocco schermo, stop o cambio schermo, escludendo Zisla dall’acquisizione. I plugin attivi con impostazioni compaiono nel gruppo Plugin sotto Altri. In “Approvazione azioni”, scegli “Approvazione intelligente” (predefinita) o “Agisci direttamente”. I comandi vocali attendono una breve pausa per completare la trascrizione prima dell’invio e restano in ascolto del comando successivo al termine finché non fermi o chiudi Glider.
  - «Mostra cursore di azione» (`showCursor`) è attivo per impostazione predefinita e indica la destinazione e il passaggio corrente. L’indicatore resta escluso dalle acquisizioni e scompare quando interrompi l’attività, premi Esc o attivi l’inserimento sicuro.
  - Nelle app compatibili, Glider può lavorare in background. Invia i comandi solo alla destinazione verificata senza spostare il puntatore del mouse. Se non riesce a verificarla, si ferma.
  - Seleziona un elemento e digita «click here 10 times» o «keep clicking here». Durante i clic puoi dare una nuova istruzione o usare «pause», «resume» o «stop». Se inizi con la voce, Glider resta in ascolto durante i clic. Comprimi il pannello per disattivare il microfono.
  - Nelle impostazioni di Glider, fai clic su «Importa skill» e scegli un file (`.md`/`.markdown`/`.txt`) o una cartella. Puoi attivare, disattivare o eliminare ogni skill separatamente. Nel campo `apps` dell’intestazione YAML facoltativa puoi indicare i nomi o i Bundle ID delle app. Se lo lasci vuoto, la skill vale per tutte le app. Le skill offrono solo suggerimenti. Le regole di sicurezza, privacy e conferma restano in vigore.
  - Nelle impostazioni di Glider, aggiungi i pacchetti `.app` sotto «App bloccate» per impedire a Glider di acquisirli, avviarli o controllarli (confronto per Bundle ID senza distinzione tra maiuscole e minuscole).
- **Luma · Chat agente** (`dev.zisla.agent-chat`) Plugin ufficiale disattivato per impostazione predefinita. Attivalo in Impostazioni → Plugin e aprilo dalla pagina Luma nell’Isola dinamica o dalla Tavolozza comandi. Gli strumenti si attivano automaticamente con una cronologia espandibile di input e risultati; quando un’attività richiede il controllo del computer, `operate_mac` richiama Glider automaticamente se è attivo e configurato, nel rispetto dei permessi della chat e regola per chat livello di ragionamento (o disattivato), finestra di contesto e 3 modalità di autorizzazione (Chiedi ogni volta / Approva automaticamente / Accesso completo). Fai clic destro per rinominare, raggruppare per percorso cartella di Finder o archiviare; ripristina o elimina in «Chat archiviate». Basato interamente su Swift HTTP proprietario, supporta modelli locali, 4 protocolli remoti (Compatibile con OpenAI, OpenAI Responses, Compatibile Anthropic, Compatibile Gemini) con editor in stile Magpie (rilevamento protocollo, modello di prova, verifica per modello, elenco multimodello, icona personalizzata/recuperata, mostra/nascondi chiave API, finestre di contesto rilevate) e gateway locali CC Switch (15721) o magpie (3425) senza copiare le credenziali. Le automazioni (attività pianificate) sono accessibili dalla barra laterale di Luma: pianificazione singola, a intervallo (ogni N minuti), giornaliera e settimanale, con modello, modalità di autorizzazione e interruttore attiva/disattiva per attività, «Esegui ora» e cronologia in chat dedicata (salvata in `Luma/sessions.json`). Le chat e gli archivi vengono salvati su questo Mac. Seleziona il testo di un messaggio per commentarlo o rispondere, crea una diramazione da un turno e incolla o allega immagini e file. La scorciatoia per una nuova chat (di default ⌃⇧N) espande l’Isola dinamica e apre la nuova chat in Luma. Scegli il modello sotto il campo di testo. Usa il + a sinistra per aggiungere allegati, Istantanea app o Scegli istantanea (selettore ad aggancio in stile Glider), e il microfono accanto a Invia per dettare (⌘D). Scorciatoie predefinite per Istantanea app: premi tre volte U per Luma e tre volte R per Orbit. Puoi registrarle di nuovo nelle impostazioni di Luma o Orbit (un singolo tasto normale si attiva con triplo tocco, un singolo tasto modificatore con doppio tocco e una combinazione di tasti alla pressione; le scorciatoie a tasto singolo richiedono Monitoraggio input e i tasti premuti vengono comunque digitati nell’app in primo piano). Le acquisizioni richiedono Registrazione schermo e il testo di Accessibilità richiede Accessibilità. Il campo si espande da 1 a 5 righe, poi puoi scorrere il testo al suo interno.
- **Orbit · Assistenti desktop (nome provvisorio)** (`dev.zisla.orbit`) Estensione ufficiale disattivata di default. Attivala in Impostazioni → Estensioni e apri Orbit nella Dynamic Island per creare bot con profili ufficiali (official.json offline) o di terze parti (third-party.json). Ogni bot mantiene una conversazione duratura, «Memoria a lungo termine» modificabile (aggiornabile anche tramite `update_memory`) e un avatar integrato o immagine/GIF personalizzata (si anima al lavoro, riposa se archiviato, rispetta Riduci movimento), con voce, bozze di riunione, allegati, Istantanea app / Scegli istantanea (selettore ad aggancio in stile Glider; predefinite: triplo tocco su U per Luma e su R per Orbit; configurabili nelle impostazioni di Luma o Orbit, dove un singolo tasto normale si attiva con triplo tocco e un singolo tasto modificatore con doppio tocco richiedendo Monitoraggio input mentre i tasti vengono comunque digitati nell’app in primo piano, e una combinazione si attiva alla pressione; si applicano i permessi Registrazione schermo e Accessibilità) e attività programmate. Salvato in locale in SQLite in Orbit/bots.sqlite, separato da Luma. Ogni bot supporta livello di ragionamento, finestra di contesto e 3 modalità di autorizzazione, richiamando automaticamente `operate_mac` via Glider se attivo e configurato oppure Computer Use integrato se Glider è spento. Aggiungi profili personalizzati in ~/Library/Application Support/zisla/Orbit/bots/third-party.json con percorsi relativi o link HTTPS .md diretti e fai clic su Aggiorna nell’editor. [Guida](https://wzz6423.github.io/zisla/help.html?lang=it#guide-orbit)
- **Beam** (`dev.zisla.cloud-share`) Plugin ufficiale, disattivato per impostazione predefinita. Attivalo in Impostazioni → Plugin per mostrare l’azione Beam accanto a Trasferimento LAN nei menu contestuale e di selezione multipla del Ripiano. Carica file (o archivi ZIP temporanei rimossi automaticamente per cartelle o selezioni multiple) sul tuo bucket S3 / Cloudflare R2 con AWS SigV4 in Swift puro (solo HTTPS, reindirizzamenti bloccati, Secret Access Key salvata esclusivamente nel Portachiavi di macOS, URL CDN opzionale o link GET prefirmati da 15 min/1 h/24 h/7 g — che includono l’Access Key ID non segreto nella cronologia locale senza CDN personalizzato — ed eliminazione remota), poi copia il link o scansiona il codice QR. Nessun server centrale. I caricamenti PUT singoli hanno un limite di 5 GiB e le credenziali S3 / R2 sono salvate atomicamente in un unico elemento del Portachiavi.
- **Harbor** (`dev.zisla.dev-ports`) Plugin ufficiale, disattivato per impostazione predefinita. Attivalo in Impostazioni → Plugin per ispezionare le porte TCP in ascolto tramite Darwin `libproc` nativo (senza sottoprocesso né shell) con suggerimenti di runtime (Next.js, Vite, Node.js, Bun, Deno, Python/Uvicorn/Django/Flask, Ruby/Rails, Go, Rust, Swift, Docker, Java, PHP, PostgreSQL, Redis), cercare/filtrare, aprire l’URL di loopback (`http://127.0.0.1:<port>`, `http://[::1]:<port>` o `http://localhost:<port>`), copiare l’URL, mostrare la cartella del progetto verificata nel Finder e arrestare processi dello stesso UID con conferma e protezioni di sicurezza. Configura intervallo porte (`1024–65535`), porte ignorate, porte di sistema, e badge da compresso in Impostazioni → Harbor. L’aggiornamento in background avviene ogni 15 secondi mentre il pannello o il badge sono attivi, oltre al pulsante di aggiornamento manuale.
- **Studio di registrazione:** aprilo dalla barra dei menu o dalle impostazioni. Registra schermo, finestra o area con audio di sistema, microfono e camera facoltativi. Modifica video, audio, immagini e testo su più tracce, con sottotitoli, zoom, animazioni ed effetti ritratto/voce; anteprima ed esportazione video, GIF, Live Photo o audio. Alcuni formati richiedono FFmpeg; HDR dipende dal dispositivo. Importa media dallo scaffale nella libreria conservando progetto e timeline correnti. Nella timeline dello studio, Delete/Forward Delete/Command+Delete elimina le clip selezionate; Command+A seleziona tutto, Command+C copia, Command+X taglia, Command+V incolla, Command+Z annulla e Command+Shift+Z ripristina. Command+S salva il progetto. Quando un campo di testo ha il focus, le scorciatoie di modifica agiscono sul testo. Fai clic con Command per cambiare lo stato di selezione di una clip.
  Apri il teleprompter nella barra di registrazione e digita o incolla il testo. Trascina la maniglia superiore per spostarlo e i bordi per ridimensionarlo. Passa il puntatore sul pannello per regolare velocità, dimensioni del testo, interlinea e opacità di testo e sfondo, centrare il testo o specchiarlo in orizzontale. Il pannello è escluso per impostazione predefinita. Prima di iniziare, seleziona “Registra il teleprompter” per includerlo in questa registrazione dello schermo o di un’area.
- **Immagini, audio e PDF:** accesso dalle impostazioni. Immagini: 9 operazioni locali ed export batch/ZIP. Audio: 27 operazioni, tra cui mixer, normalizzazione LUFS ed elaborazione rumore, con FFmpeg e ffprobe. Scorrendo l’elenco delle operazioni audio, etichette e icone si rimpiccioliscono in alto e si ingrandiscono in basso. PDF: 13 operazioni; Office richiede LibreOffice o OpenOffice. Negli strumenti immagine o PDF, apri Aggiungi filigrana, scegli testo o immagine e una posizione singola o la ripetizione su tutta la pagina. Regola colore (solo testo), posizione (filigrana singola), dimensione, opacità, rotazione e spaziatura (ripetizione) ed esporta un file separato; il testo del PDF resta selezionabile. L’esportazione con filigrana conserva pagina di destinazione, posizione e zoom dei collegamenti interni del PDF.
- **Riepilogo giornaliero:** scegli 8 modelli e statistiche, visualizza l'anteprima ed esporta PNG manualmente o a un orario giornaliero. I dati indisponibili non diventano zero misurato. L’esportazione automatica è pianificata all’ora scelta e riutilizza le misurazioni di sistema esistenti.
- **Anteprime finestre:** passa sul Dock o usa Command+Tab e fai clic sull'anteprima per attivare la finestra. Le anteprime sono ordinate dalla più vecchia a sinistra alla più recente a destra e passando su una scheda del Dock viene mostrata temporaneamente la finestra sullo schermo. Gestisci funzione e autorizzazioni nelle impostazioni.
- **Note contestuali e riunioni:** tieni il tasto configurato e agita il puntatore per annotare pagina, finestra o desktop. Gli eventi con link riunione mostrano 10 minuti di conto alla rovescia: partecipa, crea o collega una nota. Gestisci le note sullo scaffale.
- **Agita per rilasciare:** durante il trascinamento mostra una destinazione; l'interruttore nelle impostazioni è indipendente.
- **Uscita e lettore:** scegli dispositivo nell'area media. Impostazioni: sorgente automatica o lettore preferito, layout compatto e condizioni di arresto dei suoni ambientali.
- **Quote AI e ripristini:** mostra quote supportate, tempi di campionamento e ripristino e avvisi bassi, con finestre 5h/7d e budget Grok Build USD disponibili. Sono separati dalla cronologia locale dei token. Le quote Gemini e Claude/GPT di Antigravity hanno monitoraggio, visualizzazione e avvisi indipendenti. Le quote di chat di Gemini App usano un Cookie web dell’account Google scelto; Gemini CLI resta separato. La cronologia dei token include l’utilizzo registrato nei database locali delle conversazioni di Antigravity. Il monitoraggio dell’IA mostra i bot di Rakazo Desktop in esecuzione. Zisla importa in Pi la cronologia dei token dell’installazione nativa anche quando l’app desktop è chiusa. Grok Build importa i turni completati da ~/.grok/sessions. Date e modelli originali vengono conservati, senza duplicare l’uso nelle scansioni successive. Grok Build importa inizialmente fino a 168 giorni di utilizzo, poi legge gli aggiornamenti con una sovrapposizione di 24 ore. Gli “Avvisi di quota bassa” sono temporanei e si chiudono automaticamente. Per mantenere visibile la quota, attiva “Informazioni permanenti sulla quota” in Impostazioni → AI. L’opzione è disponibile per le isole in posizione personalizzata e per Modalità tacca o Posizione della fotocamera con “Isole fluttuanti in modalità ridotta” attivato. La visualizzazione permanente resta attiva quando terminano le attività AI. Gli interruttori delle quote restano utilizzabili anche senza credenziali. Lo stato del provider indica se occorre accedere o usare un account collegato per la fatturazione. Installa l’app o la CLI prima di attivare il monitoraggio. Salva i Cookie del sito prima di attivare la quota corrispondente. Monitoraggio e visualizzazione di Gemini e Claude/GPT in Antigravity restano separati. Per Gemini App, salva il Cookie di gemini.google.com/usage di qualsiasi account Google da monitorare; Gemini CLI è indipendente. Delta e Zed condividono il budget per i modelli ospitati. In “Zed / Delta”, salva il Cookie di dashboard.zed.dev per lo stesso account che usi in Delta. Il nuovo Cookie sostituisce quello precedente e determina quale account viene monitorato per Zed e Delta. Anche con il monitoraggio delle quote disattivato, Impostazioni mostra lo stato di accesso rilevato. GPT e Codex usano il proxy di Impostazioni → Rete se è attivo. Cursor appare come Grok Build e conserva le impostazioni esistenti. Installa o aggiorna Antigravity CLI (agy) separatamente da Gemini CLI. Consulta le quote di agy in Antigravity. Copilot CLI e Qoder possono usare le sessioni locali. Fai clic sull’icona della chiave per autorizzare l’accesso all’account o alla regione selezionata. Antigravity.app ha la priorità su Gemini.app quando entrambe sono in esecuzione, ripiegando su Gemini.app o sulla CLI agy solo se Antigravity.app non è disponibile. Le quote mensili di terze parti di Google AI Ultra connesse appaiono separatamente come OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini e fx · Gemini (icona chiave per autorizzare il portachiavi di fx); Amp · Gemini non dispone di un endpoint locale verificato. Le conversazioni attive di Antigravity (conversation_summaries.db, con raggruppamento dei subagenti attivi) e le sessioni OpenCode v2 (session_v2) vengono monitorate direttamente dai database SQLite locali in sola lettura.
- **Preset di rilascio** — I Preset di rilascio sono attivi per impostazione predefinita. Configurali in Impostazioni → Info → Altri → Ripiano. Assegna un nome e scegli copia in una cartella, sposta in una cartella, cestino, ZIP, conversione di immagini, ridimensionamento di immagini, conversione audio o Trasferimento sulla rete locale. Scegli una cartella di destinazione per le operazioni che producono file. Rilascia i file sul preset nello scaffale o nella finestra che appare scuotendo il puntatore, oppure seleziona i file sullo scaffale e fai clic sul preset. Sposta e Cestino accettano solo file originali. Lo spostamento nel cestino richiede conferma. I riferimenti sullo scaffale vengono rimossi dopo uno spostamento riuscito. Le immagini vengono ridotte proporzionalmente al lato più lungo scelto, le immagini piccole mantengono le dimensioni e il risultato viene salvato in PNG. L’audio viene convertito nel formato scelto, M4A per impostazione predefinita. Trasferimento sulla rete locale apre la finestra di condivisione. Premi Avvia condivisione per creare il link. I file di destinazione esistenti vengono conservati e i nuovi nomi vengono numerati. Conversione e ridimensionamento delle immagini richiedono libvips in Componenti delle dipendenze. La conversione audio richiede FFmpeg e ffprobe.
- Fai clic su «Svuota ripiano» nella barra degli strumenti e conferma per rimuovere tutti gli elementi. I file originali restano nel Finder.

- La tavolozza dei comandi è attiva per impostazione predefinita. Il suo interruttore si trova in Impostazioni → Funzioni → Finestra. Configura la scorciatoia e Comandi rapidi Apple in Impostazioni → Info → Altri, ultima pagina del gruppo Info. Le scelte e le scorciatoie salvate vengono mantenute. La scorciatoia predefinita è ⇧⌘S. Puoi registrare un’altra scorciatoia globale, per esempio ⌘K. Premi di nuovo questa scorciatoia o premi Esc per chiudere la tavolozza dei comandi. Usa ↑ e ↓ per spostarti e Invio per scegliere. Cerca in qualsiasi lingua supportata o usa il pinyin cinese, ad esempio baochiliangping, bao chi liang ping o le iniziali bclp. Seleziona Mantieni Display Attivo per aprire il relativo interruttore in Strumenti. Fai clic su × per cancellare la ricerca e mostrare l’elenco completo. La tavolozza segue l’impostazione dell’isola per il vetro smerigliato o Liquid Glass, con la parte superiore nera e quella inferiore traslucida. Per includere la tavolozza aperta in un’istantanea, premi la scorciatoia di acquisizione di Zisla e trascina per selezionare l’area della tavolozza. [Tavolozza dei comandi](https://wzz6423.github.io/zisla/help.html?lang=it#guide-command-palette) Il pulsante × resta visibile quando la ricerca è vuota. Dopo la cancellazione, il campo di ricerca mantiene il focus. In Impostazioni → Info → Altri, attiva Comandi rapidi Apple per vedere i comandi rapidi già presenti sul Mac. Scegli un comando rapido per eseguirlo.

- L’isola espansa e le superfici in vetro condivise (come la tavolozza dei comandi e le azioni rapide) seguono Impostazioni → Generale → Aspetto sia in modalità Liquid Glass sia in Vetro Smerigliato: la modalità Chiaro sfuma verso una parte inferiore traslucida bianco sporco più luminosa, mentre la modalità Scuro sfuma verso un grigio fumé (con sfumature opache equivalenti quando Riduci trasparenza è attivo).
- In Impostazioni → Generali → Stile Dynamic Island, «Scenari di stagioni, feste e città» (disattivo per impostazione predefinita) aggiunge discreti dettagli negli angoli che seguono automaticamente stagione corrente, festività e lingua dell’app (con lievi effetti meteo in tempo reale nel campo di ricerca e nell’intestazione delle Impostazioni quando il meteo è attivo), restando fermo con Riduci movimento.
- In Impostazioni → Generali → Gesti del trackpad, tutti e tre i gesti con due dita sono attivi per impostazione predefinita e attivabili singolarmente: scorri orizzontalmente sull’intestazione per cambiare modulo attivo (supporto RTL), orizzontalmente sulla capsula multimediale compressa per cambiare brano e orizzontalmente su un avviso temporaneo o HUD compresso per chiuderlo subito. Elenchi scorrevoli, cursori e quadranti meccanici non vengono mai intercettati e Riduci movimento è rispettato.

- In Impostazioni → AI → CLI e Skills, attiva, se necessario, gli aggiornamenti automatici per i CLI installati che supportano il controllo delle versioni. In Skills, scegli le destinazioni e “Link simbolico” o “Copia dei file”; usa “Sincronizza Skills Ora” per aggiornare le copie. Aggiornamenti automatici e destinazioni sono disattivati nelle nuove configurazioni. Gli interruttori delle destinazioni di sincronizzazione e degli Skill trovati si trovano alla fine di ogni riga.
- Le destinazioni di sincronizzazione Skills coprono la cartella utente predefinita di ogni Agent gestito e restano disattivate per impostazione predefinita. GLM Coding condivide Claude Code (~/.claude/skills). Grok usa ~/.grok/skills; OpenCode usa ~/.config/opencode/skills; Pi usa ~/.pi/agent/skills.
- In Impostazioni → Informazioni di sistema, attiva “Separato”, “Combinato” (due righe) o entrambi. “Icona di stato combinata” riunisce batteria, Wi-Fi e una metrica in tempo reale; un clic apre il monitoraggio del sistema. Anche le isole in posizione personalizzata possono mostrare queste icone.
- In Impostazioni → Rete, attiva un proxy http, https, socks5 o socks5h per comandi e controlli degli aggiornamenti dei CLI IA, gestione delle dipendenze e degli strumenti consigliati, e download multimediali. Lo stato della connessione verifica host e porta del proxy. Se attivo, questo proxy viene usato anche per le richieste di quota GPT e Codex.
- Dopo aver copiato un comando shell, scegli “Esegui in primo piano” per eseguirlo in Terminal o iTerm, oppure “Esegui in background” per l’esecuzione silenziosa. La sola copia non lo esegue. L’esecuzione in primo piano può richiedere l’autorizzazione Automazione.

### Ordine dei tasti delle azioni rapide

Il popup assegna `Command+1`…`Command+9`, poi `Command+0`, nell'ordine delle azioni. La scorciatoia aggiuntiva per nuove configurazioni è `Command+N` per la prima azione; `Command+Delete` chiude. Configura tasto, pulsante laterale e ordine nelle impostazioni. L'aggiornamento conserva ogni combinazione esplicitamente salvata, compresi vecchio `Command+1`, personalizzazioni e comandi rimossi; soltanto nuove configurazioni o campo assente adottano `Command+N`.

### Posizioni di salvataggio

Impostazioni → Posizione di salvataggio separa download, screenshot, immagini, registrazioni, PDF, azioni rapide e riepiloghi. Le nuove configurazioni usano sottocartelle di `~/Downloads`: `picture` per immagini/screenshot, `video` per registrazioni, `pdf`, `quick`, `daily`. L'audio usa la finestra di export per scegliere file o cartella. Lo scaffale conserva riferimenti agli originali; screenshot e stato delle note contestuali sono locali in `~/Library/Application Support/zisla`, i progetti nella cartella registrazioni e le Note rapide in Note di Apple.

[guida utente](https://wzz6423.github.io/zisla/help.html?lang=it#help) — La guida utente descrive i punti di accesso, i passaggi, i permessi e le posizioni di salvataggio.

### Screenshot: scorciatoie e conservazione

Dopo aver fissato un’immagine, avvia un’altra cattura e passa il puntatore sull’immagine fissata per adattare la selezione alla sua finestra.

I risultati del riconoscimento del testo lasciano spazio sotto l’icona e su entrambi i lati e mandano a capo le righe lunghe. La finestra ha un’altezza massima; i risultati lunghi scorrono verticalmente al suo interno. La copia conserva il testo completo. L’icona del risultato ha angoli arrotondati. I bordi di scorrimento dei risultati del riconoscimento e delle impostazioni diventano gradualmente sfocati; all’inizio o alla fine, la prima o l’ultima riga torna nitida. Gli elenchi di posta e note e gli editor di note nell’Isola dinamica usano gli stessi bordi di scorrimento sfumati. Il testo sfocato sfuma anche gradualmente nello sfondo, senza linee di separazione visibili o tagli netti. La transizione è più ampia negli editor di note e copre anche la parte superiore di ogni pagina dell’Isola dinamica e i due pannelli delle impostazioni. Le finestre dei risultati del riconoscimento del testo si aprono al centro dell’area utilizzabile dello schermo corrente. L’aggancio delle schermate include anche la finestra delle impostazioni di zisla.

Le frecce usano lo stile «Rastremato» per impostazione predefinita. Il selettore mostra «Rastremato» a sinistra e «Linea» a destra.

**Conserva** è tra **Fissa** e **Copia** e salva nello scaffale l'immagine modificata finale, con annotazioni e catture scorrevoli completate, senza copiarla negli appunti. PNG e metadati, tra cui app originale e ora, sono in SQLite locale e sopravvivono al riavvio. La categoria **Screenshot conservati** mostra solo queste schede.

L’opzione «Mantieni modificabili le istantanee conservate» è attiva per impostazione predefinita. Scegli «Continua a modificare» sulla scheda dell’istantanea nello scaffale. «Applica modifiche» aggiorna lo stesso elemento e lascia aperto l’editor. Quando l’opzione è attiva, l’immagine originale e le annotazioni restano su questo Mac. Eliminando l’istantanea conservata, elimini anche questi dati. La copia e l’esportazione usano il PNG finale. Disattivando l’opzione, le nuove istantanee vengono conservate solo in PNG. Le immagini originali già archiviate restano sul Mac. Usa «Contagocce» per campionare un colore e copiarne il codice HEX. L’Isola dinamica mostra «Copiato negli appunti» dopo aver copiato l’immagine o un colore.

**Evidenziatore** segue **Pennello**: evidenziazioni traslucide, linee terminali e segni circolari predefiniti disattivabili nel menu. **Estrai** segue **Sfoca**: estrazione soggetto/sfondo di macOS o selezione libera, anche con più aree unite. Seleziona tutto e Cancella gestiscono le aree; i pixel esterni diventano trasparenti e si può annullare. Raggio angoli iniziale 0, modificabile con maniglia o cursore; il badge mostra `r`. PNG conserva trasparenza e 0 ripristina i pixel originali.

Durante la selezione di una schermata, punta un colore e premi `C` per copiarne il valore HEX; l’indicatore del colore mostra la scorciatoia. Dopo la copia, “Copiato” sostituisce brevemente il suggerimento, che poi riappare.

Nell’editor di screenshot o immagini, scegli Rettangolo o Evidenziatore. Premi `Control+C` per attivare o disattivare «Selezione intelligente delle aree». Passa il puntatore su testo, link o aree rettangolari rilevati su questo Mac per vederne l’anteprima. Fai clic su un risultato. Trascina da una riga all’altra per seguire gli a capo. Se non selezioni il testo, puoi comunque tracciare un rettangolo a mano. Nelle opzioni di Rettangolo, «Raggio degli angoli» è sulla stessa riga di colore e spessore. Gli angoli sono retti per impostazione predefinita. La forma viene conservata nell’esportazione PNG e negli screenshot salvati per la modifica. Dopo aver selezionato il testo con la selezione intelligente, trascina le due maniglie alle estremità per regolare la selezione; si agganciano ai limiti del testo. Rettangoli ed ellissi hanno inizialmente il bordo rosso e il riempimento trasparente. Scegli il bordo o il riempimento e usa un colore predefinito, la tavolozza o il contagocce. Puoi regolare il raggio trascinando la maniglia direttamente sul rettangolo selezionato. Puoi ruotare le ellissi con la maniglia di rotazione. Quando selezioni una freccia, il cursore mostra lo spessore corrente e applica subito le modifiche.

Apri “Sfocatura” nella barra degli strumenti dell’editor di screenshot e scegli “Oscuramento intelligente”. La scansione inizia subito. Se non ci sono corrispondenze, “Oscuramento intelligente” resta selezionato e lo screenshot rimane invariato. Filtra i risultati in Categorie a destra. Puoi spostare o eliminare ogni area separatamente. Seleziona e-mail, numero di telefono, indirizzo IP, indirizzo web, carta di pagamento o chiave di accesso. Scegli Sfocatura o Mosaico e regola l’intensità. L’analisi rapida del testo viene eseguita su questo Mac solo quando la avvii. Il riconoscimento può non rilevare alcuni contenuti: controlla ogni segno prima di condividere. Copia ed esportazione usano l’immagine elaborata. Se gli screenshot salvati restano modificabili, l’immagine originale e le annotazioni restano su questo Mac. Il mosaico sostituisce l’area coperta con blocchi sintetici opachi senza campionare i pixel originali.

| Contesto | Azione | Scorciatoia |
| --- | --- | --- |
| Globale | Screenshot | `Control+1` |
| Globale | Screenshot scorrevole | `Control+2` |
| Editor | Fissa | `Control+1` |
| Editor | Conserva | `Control+2` |
| Editor | Rettangolo | `Control+3` |
| Editor | Ellisse | `Control+4` |
| Editor | Pennello | `Control+5` |
| Editor | Evidenziatore | `Control+6` |
| Editor | Freccia | `Control+7` |
| Editor | Numero | `Control+8` |
| Editor | Testo | `Control+9` |
| Editor | Sfoca | `Control+0` |
| Editor | Estrai | `Control+A` |
| Editor | Cattura scorrevole | `Control+B` |
| Editor | Selezione intelligente delle aree | `Control+C` |
| Editor | Copia | `Enter` |
| Editor | Salva | `Command+S` |
| Editor | Annulla | `Command+Z` |
| Editor | Ripeti | `Command+Shift+Z` |

Le impostazioni mostrano e registrano tasti globali e dell'editor. Copia, Salva, Annulla e Ripeti sono visibili ma non registrabili. Gli aggiornamenti conservano i tasti dell'utente. Fissa è un'azione dell'editor, non un tasto globale separato; resta l'accesso nel menu.

I predefiniti seguono la barra: `Control+1`…`Control+9`, `Control+0`, `Control+A`, `Control+B` e lettere successive. Saltano `Q`, `M`, `N`, `W`, perché premere Command per errore potrebbe uscire, minimizzare, aprire o chiudere una finestra. Le combinazioni registrate dall'utente sono comunque consentite.

Gli schemi precedenti non modificati, compreso il vecchio Fissa/Conserva, passano una volta ai nuovi valori. Se qualsiasi tasto screenshot è personalizzato, l'intero schema resta; le nuove azioni con conflitto prendono una combinazione Control libera nello stesso ordine sicuro. Anche queste combinazioni possono essere registrate di nuovo.


Le batterie degli accessori, il catalogo delle app e i calendari si aggiornano ogni 180 secondi con orari sfalsati. I promemoria seguono l’intervallo scelto, 45 minuti per impostazione predefinita, e reagiscono a riattivazione e blocco.

### Movimento e feedback aptico

Fai doppio clic sul contenuto di un elemento della cronologia degli appunti per copiarlo; sulla riga appare brevemente un segno di spunta. Un trackpad Force Touch può anche offrire un leggero feedback aptico. Aggiungere o rimuovere un preferito mostra una breve conferma in alto, anche quando scompare l’ultimo preferito. Le note rapide usano la stessa selezione in vetro mobile della barra laterale delle impostazioni. I pulsanti di azione piatti mostrano uno sfondo e si riducono alla pressione; le percentuali del mixer non silenziate hanno un testo più contrastato. I filtri degli appunti sono centrati nella barra del titolo. In modalità Liquid Glass, il trascinamento mostra la stessa rifrazione cromatica delle impostazioni. La pagina appare quando l’isola si espande e i cambi di modulo mantengono lo scorrimento e la dissolvenza. Nel pannello della batteria, una lieve onda di colore indica la direzione del flusso di energia. Con «Riduci movimento», il flusso resta fermo mentre i valori si aggiornano e i pulsanti mantengono lo sfondo di pressione senza cambiare dimensione. Se la ricerca del nome del luogo non riesce dopo la localizzazione, il meteo conserva le coordinate; annullare interrompe comunque la richiesta. Quando vengono caricate altre voci, la barra di scorrimento si sovrappone all’elenco senza lasciare una colonna vuota. Cambiando pagina, l’elenco torna in alto. Una voce eliminata scompare in dissolvenza; con «Riduci movimento», scompare subito.

## Avvio rapido

Salvo diversa indicazione, esegui i comandi SwiftPM e `Scripts/` riportati di seguito dalla directory `mac/`.

### Ambiente

- macOS 14 o versioni successive per eseguire l’app
- Su un Mac con chip Apple, usa Xcode 27.2 (Swift 6.4.2 e SDK macOS 27.2) con Metal Toolchain per compilare e testare nello stesso ambiente della CI.
- Facoltativi: `yt-dlp`, `ffmpeg`; Office-PDF richiede LibreOffice/OpenOffice

Se `xcrun --find metal` non trova il compilatore, esegui `xcodebuild -downloadComponent MetalToolchain`.

Con Homebrew:

```bash
brew install yt-dlp ffmpeg
brew install --cask libreoffice
```

### Esecuzione dai sorgenti

```bash
swift run zisla
```

L'app parte come accessorio della barra dei menu. Entra con il puntatore nei 6 px superiori centrali dello schermo corrente oppure scegli “Mostra isola” dal menu.

Per provare un intervallo di 5 secondi nella build di debug, esegui `ZISLA_DEBUG_PET_ROTATION_SECONDS=5 make run` dalla radice del repository, attiva «Rotazione casuale» e scegli almeno due animali. Esegui `make update` senza la variabile per ripristinare l’intervallo salvato.

### Registrare le prestazioni

Esegui dalla radice del repository su macOS con Python 3. Avvia la versione di debug con `make run` oppure apri la versione ufficiale installata. Se non ci sono processi corrispondenti, lo script registra `waiting` e segue gli avvii e riavvii successivi.

```bash
python3 -B mac/Scripts/monitor-performance.py --variant debug --output ~/Desktop/zisla-debug.jsonl
python3 -B mac/Scripts/monitor-performance.py --variant release --interval 2 --samples 60 --output ~/Desktop/zisla-release.jsonl
```

Ometti `--variant` per registrare entrambe le versioni. Solo la selezione per versione segue i riavvii. `--pid 12345` registra un processo in esecuzione con dati accessibili e i suoi discendenti. La registrazione si interrompe quando il processo termina o il suo PID viene riutilizzato. L’intervallo predefinito è un secondo; `--samples` limita le finestre. `Ctrl+C` o `SIGTERM` interrompe la registrazione. Le cartelle superiori vengono create, i file esistenti rifiutati e i nuovi registri riservati al proprietario (`0600`).

Il campo `total_fields` nei metadati elenca le metriche aggregate in `totals`.

JSONL contiene metadati e campioni con data e ora, scritti subito, per processo e con totali: uso CPU (100% = un core), tempo CPU, cicli, istruzioni, CPI dell’intervallo (cicli per istruzione), memoria residente/fisica/bloccata/virtuale/massima, totali e velocità di lettura/scrittura disco, scritture logiche, incrementi e velocità TCP/UDP, thread/thread attivi, priorità, errori di pagina/pagine caricate, cambi di contesto, chiamate Mach/Unix, messaggi IPC e risvegli. `libproc` fornisce le metriche e converte i tick CPU Mach in secondi; `nettop` fornisce gli incrementi di rete nell’intervallo configurato.

Contatori non disponibili, righe di rete mancanti e totali incompleti valgono `null`; gli errori restano nel campione. CPI dipende da hardware e macOS. I discendenti sono rilevati a ogni intervallo; servizi separati/XPC e processi terminati tra i campioni non sono attribuiti completamente. GPU, FPS e potenza in watt non sono disponibili. La registrazione aggiunge carico. I registri includono i percorsi eseguibili, senza argomenti o indirizzi di rete.

### Compilare una `.app`

```bash
Scripts/generate-icon.sh
Scripts/build-app.sh
open "dist/zisla.app"
```

Per includere l'helper ufficiale `yt-dlp`:

```bash
Scripts/fetch-yt-dlp.sh
Scripts/build-app.sh
```

`fetch-yt-dlp.sh` scarica una versione autonoma ufficiale fissata di `yt-dlp_macos`, verifica il file ufficiale `SHA2-256SUMS` e controlla offline l’imitazione del browser prima di installarla in `Tools/yt-dlp`. Questa versione include `curl_cffi` e curl-impersonate; Homebrew installa curl-impersonate come dipendenza della propria formula yt-dlp. Zisla verifica questa capacità prima di sostituire un Helper gestito e conserva la versione esistente se la verifica fallisce.

## Integrazione degli strumenti AI

### Rilevamento automatico

zisla legge stato di sessione pubblico o locale stabile ed estrae solo eventi strutturati e metadati necessari. Non legge prompt o risposte.

| Ambiente | Rilevamento |
| --- | --- |
| OpenAI / Anthropic | Codex CLI e Desktop, Claude Code e ambienti ospitanti |
| GitHub / Google / xAI | Copilot CLI e VS Code, Gemini CLI e Desktop, Grok CLI |
| Strumenti indipendenti e regionali | Pi, Kimi Code, Qwen Code, Qoder, ZCode Desktop/CLI, TRAE, OpenCode, Harnext/Harness, WorkBuddy |

Attesa di approvazione/risposta: giallo; errori di comandi/strumenti: rosso; esecuzione normale: verde. Fonti simultanee sono raggruppate rosso, giallo, verde. Il sidecar Qwen è attivo solo finché il PID esiste, evitando stati obsoleti dopo l'uscita.

Se un'app desktop conversazionale non salva eventi strutturati, non si può distinguere un'app aperta inattiva da una generazione in corso. Strumenti come ChatGPT devono usare l'hook `zislactl`; il processo residente non simula attività.

### Protocollo locale `zislactl`

`zislactl` scrive stato e utilizzo in SQLite:

```text
~/Library/Application Support/zisla/ai-state.sqlite
```

La cronologia sopravvive a riavvii, sostituzioni dell'app e pulizia delle attività; si perde solo eliminando manualmente i dati dell'app.

Esempio:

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

Provider canonici: `claude`, `codex`, `gemini`, `grok`, `gpt`, `copilot`, `kimi`, `qwen`, `coder`, `zcode`, `trae`, `opencode`, `pi`, `harness`, `doubao`. Gli alias comuni vengono normalizzati. Invocalo da hook, wrapper shell o script.

Elenco AI e stato compatto usano i loghi ufficiali per identificare la fonte. Vedi il [riferimento CLI](Docs/cli-reference.md).

Le schede di stato inviate con zislactl compaiono direttamente nella schermata Home dell’isola, con un’azione rapida facoltativa.

L’opzione «Approvazione e risposta rapida IA nell’isola» (Impostazioni → IA) è disattivata per impostazione predefinita. Se abilitata, le attività IA in attesa (`blocked`) mostrano Consenti, Rifiuta e risposta rapida per accodare risposte strutturate in locale per gli hook di `zislactl`, senza leggere prompt né testi delle risposte.

## Avanzamento download del browser

zisla ascolta l'avanzamento pubblico dei file nella directory Download e combina estensioni temporanee, attributi di origine e browser in esecuzione. Non legge cronologia né fa richieste per rilevare avanzamento. Il completamento resta circa tre secondi. Le azioni rapide usano gli stessi eventi e offrono Apri cartella quando il trasferimento riuscito raggiunge il percorso finale; la durata segue le impostazioni e l'ultima copia o trasferimento sostituisce il messaggio precedente.

L’estensione condivisa .part viene attribuita a Firefox dopo un controllo in background degli handle di file aperti in scrittura. Se i processi non possono essere esaminati, Firefox deve essere in esecuzione. Quando il file temporaneo scompare, la scheda viene nascosta dopo circa 0,5 secondi e conserva i dati per una successiva conferma di completamento.

## Downloader

Ordine degli eseguibili:

1. `zisla.app/Contents/Helpers/yt-dlp`
2. `/opt/homebrew/bin/yt-dlp`
3. `/usr/local/bin/yt-dlp`
4. `~/.local/bin/yt-dlp`

L'URL è un argv separato di `Process`, senza shell. Configurazione runtime e plugin sono ignorati, `--exec` è disabilitato, si applica il limite a un elemento e si verifica che il file finale resti nella directory autorizzata.

Senza `ffmpeg`:

- Video: preferisce AVC/MP4 e audio M4A, combinati in MP4 con AVFoundation; il formato singolo rimane invariato.
- Audio: preferisce M4A o mantiene il formato originale.
- Con HTTP 412, formato assente o yt-dlp locale mancante, Bilibili recupera tracce DASH tramite API di sola lettura e usa lo stesso confezionamento nativo, senza altri strumenti.

## Note

Markdown usa Note di Apple come unica fonte: creazione, lettura, modifica ed eliminazione, non solo aggiunta.

- **Elenco:** all'apertura JXA (`osascript -l JavaScript`) legge titolo e data delle note non eliminate e ordina per modifica recente. Tornando da Note aggiorna l'elenco, esclude Eliminate di recente e consente selezione, aggiornamento, nuova nota o eliminazione contestuale.
- **Vista e modifica:** AppleScript legge `plaintext`, il sorgente Markdown. `TextEditor` salva dopo circa 0,8 s di inattività, evitando una chiamata per tasto. Le nuove note sono create in Note di Apple e selezionate.
- **Anteprima:** il parser a blocchi rende titoli, liste non ordinate/ordinate/attività, citazioni, codice recintato, linee, grassetto, corsivo, codice inline, barrato e link con `AttributedString`.
- **Archiviazione:** salva il sorgente nel `body` come testo ordinario con escape HTML e righe vuote conservate. `plaintext` lo ripristina; Note di Apple mostra testo normale, non Markdown renderizzato.
- **Autorizzazioni:** la prima lettura/scrittura richiede Automazione per Note; una negazione produce un avviso dall'elenco o editor.

Nessuna seconda copia locale: Note di Apple è il backend.

## Autorizzazioni e privacy

- **Calendario:** Calendari e Promemoria hanno richieste separate al primo accesso; dopo creazione, eliminazione o completamento si aggiornano.
- **Posizione:** richiesta meteo una sola volta, senza tracciamento continuo; cerca, salva e rimuovi altre località nelle impostazioni.
- **File e download:** directory selezionate con segnalibri ad ambito di sicurezza; trasferire non copia l'originale.
- **Appunti:** nuove installazioni con cronologia e Azioni rapide (che gestiscono il rilevamento locale dei link) attive separatamente. Ogni `changeCount` riconosce al massimo un link localmente; non registra query né chiama API di svuotamento, dichiarazione tipo o scrittura, così non sostituisce gli appunti universali.
- **Azioni rapide:** opera localmente a ogni `changeCount` se abilitata, anche per download finiti e AirDrop ricevuti. Modificatori/mouse possono usare Monitoraggio input; il gesto copia invia ⌘C sintetico e richiede Accessibilità. Il riconoscimento non usa rete; apri, cerca, traduci, salva solo su comando. Blacklist e interruttori per tipo controllano prompt di copia; l'interruttore generale controlla anche quelli di trasferimento.
- **Stato AI:** solo eventi strutturati e metadati locali necessari a determinare lo stato.
- **Voce:** microfono e riconoscimento solo dopo azione esplicita. Registrazioni, testo grezzo e organizzato locali; il testo va solo al modello/provider/profilo CLI scelto e le credenziali remote sono in un database privato.
- **Bluetooth e dispositivi:** livelli degli accessori e dispositivi mobili Apple fidati solo con vista Batteria di Sistema aperta.
- **Fotocamera e input:** specchio e studio richiedono Camera per anteprima/registrazione. Gestisci l’accesso di LipSense alla fotocamera in Impostazioni → Permessi. Suoni, statistiche, pulizia e modificatori/mouse usano Monitoraggio input; statistiche locali e interruttori indipendenti.
- **Schermo e audio:** screenshot, registrazioni e anteprime con Registrazione schermo. Registra sorgenti selezionate localmente; microfono/camera solo se abilitati. Mixer su macOS 14.4+ con Registrazione audio di sistema e tap Core Audio locali.
- **Browser:** Vengono controllati l’avanzamento pubblico dei file, i file temporanei dei download e le informazioni sui processi locali con handle di file aperti in scrittura. Le richieste usano le API libproc di macOS in background. Non vengono letti la cronologia del browser o il contenuto delle pagine.
- **Media:** MediaRemote fornisce metadati e Core Audio verifica uscita. MediaRemote è privato, quindi la build non è idonea all'invio diretto al Mac App Store. Se mancano metadati, mostra l'app audio attiva. La ricerca di testi e crediti completi invia titolo e artista a LRCLIB, NetEase Cloud Music, Kuwo Music, Kugou Music e QQ Music secondo necessità.
- **Rete:** Le previsioni interrogano China Weather, Open-Meteo e MET Norway secondo la regione e consultano altre fonti se i dati sono incompleti. Le allerte ufficiali vengono recuperate separatamente da China Weather o WeatherKit. `ipinfo.io/country` determina una volta per avvio il paese: `CN` Gitee poi GitHub, altri inverso, errore Gitee primo. Bilibili usa informazioni/playback/CDN di sola lettura; link appunti riconosciuti offline. Quote account attive contattano provider; traduzione, AI registrazioni e pulizia trascrizioni usano modello/CLI scelti. Apple può usare rete per voce secondo sistema/lingua. Installazioni e aggiornamenti dipendenze/CLI, IP pubblico e azioni di rete scelte contattano servizi.
- **Automazione:** AppleScript/JXA elenca, legge, modifica, crea ed elimina Note di Apple, con autorizzazione, senza rete e con dati in Note.

## Test

```bash
swift test
```

## Documentazione

- [Architettura e prestazioni](Docs/architecture.md)
- [Riferimento CLI](Docs/cli-reference.md)
- [Firma e rilascio](Docs/releasing.md)
- [Dipendenze incluse](../../../../mac/Vendor/README.md)
- [Avvisi di terze parti](../../../../mac/Resources/ThirdPartyLicenses/README.md)

## Limiti di sistema

- macOS non ha API pubblica Dynamic Island. Il notch viene dedotto da `safeAreaInsets` e area ausiliaria superiore; sugli altri schermi si usa la stessa sovrapposizione.
- Video DRM, finestre login, blocco schermo e alcune app a tutto schermo esclusivo possono non offrire dati media né sovrapposizioni.
- App senza integrazione media possono mostrare la sorgente audio ma non garantiscono titolo, copertina o avanzamento; video in pausa, fermi e silenziati sono nascosti volutamente.
- Il browser deve pubblicare avanzamento macOS o usare temporanei riconoscibili in Download per mostrare percentuali.
- Batteria, temperatura, potenza e accessori dipendono da hardware, connessione e dati macOS; campi assenti sono indisponibili.
- Office-PDF richiede LibreOffice/OpenOffice; il resto del PDF è locale.
- Pacchetti non autenticati possono richiedere **Apri comunque**. I rilasci stabili mantengono un certificato autofirmato, preservando le autorizzazioni negli aggiornamenti; Sparkle verifica separatamente ciascun aggiornamento con la chiave EdDSA integrata prima di estrarre, sostituire e riavviare.

## Licenza

[PolyForm Noncommercial License 1.0.0](../../../../LICENSE.md). Uso non commerciale consentito; vendita o altro uso commerciale vietati.
