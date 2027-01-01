import { createCatalog } from './createCatalog';

export const it = createCatalog({
  meta: {
    documentTitle: 'zisla · Spazio di lavoro dinamico',
    description:
      'zisla è uno spazio macOS nativo per attività IA, resoconti giornalieri e montaggio delle registrazioni, con compagni propri, catture e permessi riuniti.',
    ogTitle: 'zisla · Porta ciò che accade dove puoi vederlo',
    ogDescription:
      'Tieni in vista attività IA e la tua giornata, registra e monta su Mac, importa il tuo compagno e gestisci i permessi in un solo posto.',
  },
  tagline: 'Spazio di lavoro dinamico nativo per macOS',
  header: {
    navAriaLabel: 'Navigazione principale',
    brandHomeAriaLabel: 'Home di zisla',
    menuOpenLabel: 'Apri il menu di navigazione',
    menuCloseLabel: 'Chiudi la navigazione',
    menuButtonTitle: 'Apri la navigazione',
    navItems: {
      help: "Aiuto",
      showcase: 'Funzioni',
      ai: 'Flusso IA',
      download: 'Download',
      changelog: 'Registro modifiche',
      faq: 'Domande frequenti',
      developers: 'Sviluppatori',
    },
    downloadCta: 'Scarica',
    downloadCtaAriaLabel: 'Vai alla sezione download',
    languageLabel: 'Lingua dell’interfaccia',
    themeLabel: 'Aspetto',
    themeModes: { auto: 'Automatico (sistema)', light: 'Modalità chiara', dark: 'Modalità scura' },
  },
  hero: {
    eyebrow: 'SPAZIO DI LAVORO NATIVO PER MACOS',
    title: 'zisla<br><em>Ciò che accade,<br>proprio dove puoi vederlo.</em>',
    lede:
      'Riunisci attività IA, media, file e agenda nella parte superiore dello schermo. Dopo una copia, una barra delle azioni rapide separata mostra un’anteprima e suggerisce il passo successivo. Appare quando serve e si fa da parte quando hai finito.',
    downloadCta: 'Scarica',
    downloadCtaAriaLabel: 'Scarica',
    sourceCta: 'Vedi il codice',
    sourceCtaAriaLabel: 'Vedi il codice sorgente di zisla su GitHub',
    hints: [
      'Porta il puntatore in alto per espandere, senza clic',
      'Dopo una copia, premi Command+N per il passo intelligente successivo',
      'Si richiude da sola senza interrompere il lavoro',
    ],
  },
  proof: {
    ariaLabel: 'Panoramica del prodotto',
    items: {
      modules: { title: '{count} moduli superiori', desc: 'Attiva i flussi che ti servono' },
      os: { title: 'macOS 14+', desc: 'Un’esperienza desktop nativa' },
      displays: { title: 'Più schermi', desc: 'Funziona con notch e schermi esterni' },
      local: { title: 'Prima locale', desc: 'Lo stato IA non legge mai le conversazioni' },
    },
  },
  showcase: {
    eyebrow: 'UN SOLO PUNTO DI ACCESSO / FLUSSI QUOTIDIANI',
    title: 'I flussi di ogni giorno, <span>in cima allo schermo.</span>',
    lede:
      'Dalle attività IA agli appunti, all’agenda e allo stato del sistema, zisla riunisce i flussi desktop dispersi dietro un unico punto di accesso.',
    ariaLabel: 'Catalogo delle funzioni di zisla',
    summaryMono: '{modules} MODULI / {groups} FLUSSI',
    summaryLede:
      "Queste funzioni rispecchiano il codice sorgente attuale e includono implementazioni non ancora pubblicate. Consulta le note della versione installata per verificarne la disponibilità.",
    summaryNote:
      '{modules} moduli superiori e {features} funzioni indipendenti, dalle anteprime delle finestre e catture alla gestione IA e alle app consigliate.',
    groupNames: {
      island: 'Flussi superiori',
      ai: 'Flusso IA',
      daily: 'Informazioni quotidiane',
      tools: 'Utility',
    },
    groupCount: '{count} moduli',
    pointsAriaLabel: 'Punti salienti di {name}',
    modules: {
      dashboard: {
        name: 'Home',
        caption:
          'Le schede dinamiche compaiono solo durante una sessione di concentrazione, un’attività IA, un download o una scheda di stato inviata; quando non succede nulla non occupano spazio. La pagina iniziale raggruppa per applicazione le attività IA in corso e mostra direttamente le schede di stato inviate con zislactl card-update con azioni rapide facoltative.',
        points: ['Appare quando serve', 'Progresso in tempo reale', 'Layout adattivo'],
      },
      shelf: {
        name: 'Scaffale',
        caption: "Tieni i file sullo scaffale per cercare, selezionare e condividere. Crea ZIP o PDF, ridimensiona o converti immagini e invia media alle note o allo studio. Fai clic con il tasto destro su un elemento dello scaffale per fissarlo alla scrivania. L’opzione «Mantieni modificabili le istantanee conservate» è attiva per impostazione predefinita. Scegli «Continua a modificare» sulla scheda dell’istantanea nello scaffale. I Preset di rilascio copiano o spostano file, creano ZIP, spostano gli originali nel cestino, ridimensionano o convertono immagini, convertono audio e aprono Trasferimento sulla rete locale. Condividi i file selezionati sulla rete locale con un codice QR o un link riutilizzabile valido da 1 a 60 minuti. Per scaricare, entrambi i dispositivi devono restare sulla stessa rete locale.",
        points: ['Ricerca, azioni in gruppo e Preset di rilascio', 'Immagini in PDF e Note rapide', 'Modifica video nello studio'],
      },
      clipboard: {
        name: 'Appunti',
        caption:
          "Cerca nella cronologia locale e nel testo delle immagini. Filtra per tipo o app, conserva preferiti e invia elementi alle note rapide. Attiva Incolla in sequenza per raccogliere testo, immagini e file in ordine di copia e incollarli uno alla volta tramite scorciatoie personalizzabili o dalla barra dei menu.",
        points: ["Cronologia nell’isola", "Filtro per tipo", "Coda di Incolla in sequenza"],
      },
      aiMonitor: {
        name: 'Monitor IA',
        caption:
          'Raccoglie attività e stato di CLI IA, app desktop e IDE. I dati numerici affidabili alimentano le tendenze dei token e la mappa dei contributi; scegli una data per vedere token di input, output e totali per fornitore e modello. Nelle impostazioni puoi consultare lo storico, esportarlo interamente in .xlsx o cancellarlo. Mostra quote reali, orari di ripristino e avvisi di quota bassa, incluse finestre 5h/7d e budget Grok Build in dollari quando disponibili. Non legge il testo di prompt o risposte. Anche i layout compatti mostrano le quote rimanenti con anelli. Scegli le regioni degli account in modo indipendente; i dati giornalieri e i colori della quota rimanente sono coerenti tra i layout. Le quote Gemini e Claude/GPT di Antigravity hanno monitoraggio, visualizzazione e avvisi indipendenti. Le quote di chat di Gemini App usano un Cookie web dell’account Google scelto; Gemini CLI resta separato. La cronologia dei token include l’utilizzo registrato nei database locali delle conversazioni di Antigravity. Grok Build importa inizialmente fino a 168 giorni di utilizzo, poi legge gli aggiornamenti con una sovrapposizione di 24 ore. Le quote mensili di terze parti di Google AI Ultra sono tracciate separatamente per agente come OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini e fx · Gemini; Amp · Gemini è indicato come non supportato localmente.',
        points: ['Attività di più strumenti IA', 'Storico dei modelli ed export .xlsx', 'Quote e orari di ripristino'],
      },
      keyboardSound: {
        name: 'Suoni della tastiera',
        caption:
          'Riproduce 20 timbri meccanici integrati per i tasti globali, con volume regolabile e variazione naturale del tono, oltre ai suoni di rilascio quando disponibili. Attiva le statistiche locali per vedere riepilogo, tendenze, cronologia, timeline delle app e mappa dei tasti F1-F12. Totali vocali, durata della dettatura, velocità e tempo risparmiato compaiono anche nel pannello della tastiera. Le nuove configurazioni attivano suoni e statistiche, disattivabili separatamente.',
        points: ['20 timbri integrati', 'Suono di rilascio e variazione del tono', 'Statistiche attivabili separatamente'],
      },
      download: {
        name: 'Downloader',
        caption:
          "Incolla un link o lascia che zisla lo riconosca dagli appunti quando è attivo. Scegli video o audio e scarica nella cartella predefinita o in una tua. I link supportati mostrano origine, avanzamento in percentuale e un’animazione a onde al termine. Scegli la cartella dei download in Impostazioni → Posizione di salvataggio, separata da schermate e registrazioni. I link Bilibili scaricano la parte scelta. Gestisci i componenti in Impostazioni → Componenti necessari e scegli se aggiornare ogni giorno quelli già installati. Il componente ufficiale yt-dlp include l’imitazione del browser. Zisla la verifica offline prima dell’installazione o della sostituzione; non serve installare curl-impersonate separatamente. Un proxy facoltativo supporta download multimediali, richieste CLI IA e strumenti gestiti.",
        points: ['Modalità video / audio', 'Cartella predefinita o personalizzata', 'Origine e progresso in tempo reale'],
      },
      agenda: {
        name: 'Agenda e meteo',
        caption:
          'Mostra il meteo della posizione attuale e di un massimo di sei luoghi scelti. Consulta, aggiungi o elimina eventi e promemoria e segna questi ultimi come completati. Gli eventi con un link di riunione mostrano un conto alla rovescia 10 minuti prima dell’inizio e permettono di partecipare con un clic. Crea una nota di riunione o collega e scollega note contestuali esistenti. L’ora di aggiornamento del meteo appare nell’intestazione, a sinistra del pulsante di aggiornamento. Se i dati meteo sono incompleti, altre fonti completano il risultato più dettagliato; i dati disponibili restano visibili se non è possibile ottenere il resto.',
        points: ['Meteo e calendario', 'Conto alla rovescia di 10 minuti', 'Partecipa e collega le note'],
      },
      mail: {
        name: 'Mail',
        caption:
          'Legge gli account attivati in Mail. Controlla la posta in arrivo, segna un messaggio o tutti i messaggi mostrati nell’elenco come letti, rispondi, scrivi e sposta messaggi nel Cestino dall’isola. Scegli gli allegati durante la composizione; le autorizzazioni mancanti sono spiegate chiaramente. La posta in arrivo si aggiorna in background ogni 5 minuti. L’elenco delle email scorre solo in verticale; mittenti, oggetti e anteprime lunghi vengono troncati a fine riga. Quando l’elenco può scorrere, la barra di scorrimento resta visibile senza cambiare la larghezza delle righe. Quando riapri l’isola, ritrovi il messaggio selezionato se è ancora nell’elenco.',
        points: ['Account Mail', 'Rispondi e componi nell’isola', 'Permessi trasparenti'],
      },
      quickNotes: {
        name: 'Note rapide',
        caption:
          'Usa l’app Note di sistema per visualizzare, modificare, creare ed eliminare note con anteprima Markdown dal vivo, e passare direttamente alle prime nove note con Command+1 a 9. Le bozze vengono riscritte automaticamente in Note. Visualizza gli allegati manoscritti e modifica il testo prima o dopo di essi preservando gli originali. Usa Command e i tasti freccia per navigare tra le note. Il testo incollato segue la tipografia nativa del corpo.',
        points: ['Dati nelle Note', 'Editor Markdown', 'Bozze salvate automaticamente'],
      },
      volumeMixer: {
        name: 'Mixer del volume per app',
        caption: 'Regola volume e silenzia separatamente le app che riproducono audio. Richiede macOS 14.4 o successivo e il permesso di registrazione audio del sistema. Il volume viene ricordato per ogni applicazione e le sorgenti audio inattive scompaiono quando la riproduzione si ferma. Regola fianco a fianco il volume di uscita e la luminosità nel mixer dell’isola oppure disattiva il microfono predefinito. Gli avvisi di utilizzo di fotocamera e microfono appaiono nell’isola compressa. Quando un’altra app usa il microfono mentre è disattivato, l’isola mostra brevemente lo stato di microfono disattivato. Ogni app mostra icona, nome, cursore del volume e pulsante di silenziamento su una riga. I monitor esterni mostrano il volume a sinistra e la luminosità a destra sulla stessa riga.',
        points: ['Volume per ogni applicazione', 'Silenzia separatamente', 'macOS 14.4+'],
      },
      toolbox: {
        name: 'Utility',
        caption:
          'Timer di concentrazione, schermo sempre attivo, pulizia dello schermo e della tastiera con blocco anche di F1-F12, teleprompter, specchio e Cestino su una pagina. Metti in pausa, riprendi o reimposta il Pomodoro e segui i progressi nelle viste compatte orizzontale e verticale. Avvia la pulizia dei file inutili dalle utilità con le impostazioni di pulizia del sistema e segui avanzamento e risultati nell’isola. Il nome del timer vale solo per la sessione corrente e torna a quello predefinito quando termina o viene annullata. Quando l’isola è compressa, il sole indica che lo schermo resta acceso e il portatile indica che la sospensione per inattività è bloccata. Avvia più conti alla rovescia con nome insieme a Pomodoro. Puoi mettere in pausa, riprendere o annullare ciascuno. La tacca mostra quello in scadenza per primo e l’isola fluttuante fino a due righe. Attivare Mantieni Display Attivo disabilita l’impostazione di stop del sistema. Disattivare la funzione riabilita l’impostazione se il timer «Mac e schermo attivi a tempo» è inattivo. L’impostazione resta attiva anche chiudendo zisla; riapri zisla e disattiva direttamente la funzione per ripristinare lo stop normale. «Mac e schermo attivi a tempo» è incluso in Strumenti senza un interruttore separato. Mantiene acceso lo schermo e impedisce lo stop del Mac per inattività o con il coperchio chiuso per il tempo scelto (30 minuti per impostazione predefinita). Concedi l’autorizzazione di amministratore se richiesta. Puoi vedere il tempo rimanente o annullare il timer in anticipo. Nello stile scheumorfico del Toolbox, le icone di pulizia schermo, pulizia tastiera, pulizia file e Cestino sono bianche pure a riposo. L’interno delle icone di schermo, tastiera e Cestino resta trasparente fino al passaggio del puntatore, all’attivazione o all’avvio di un’animazione.',
        points: ['Timer di concentrazione', 'Blocca F1-F12 durante la pulizia', 'Teleprompter e specchio · chiudi con × in alto a destra · alla chiusura, ridimensionamento centrato e comparsa graduale del contenuto dell’isola'],
      },
      system: {
        name: 'Stato del sistema',
        caption:
          "Monitora CPU, GPU, memoria, disco, rete, ventole e temperatura NVMe SMART disponibile. Consulta lo storico al minuto per un intervallo di date, esportalo in .xlsx o cancellalo nelle impostazioni. Controlla salute, cicli, temperatura e capacità della batteria, carica dei dispositivi vicini e IPv4/IPv6 pubblici. Scegli modalità energetiche automatiche con alimentatore o batteria, con risparmio energetico opzionale al 20% o meno. Carica subito al 100% quando macOS lo consente. Esamina cache, registri, preferenze residue e spazi IA orfani prima di spostarli nel Cestino; la pulizia opzionale può avvenire ogni 7, 15 o 30 giorni. La pulizia pianificata è disattivata per impostazione predefinita; scegli solo elementi affidabili o tutti quelli gestibili, inclusi quelli da verificare. Esegui la pulizia in background con avanzamento e risultati nell’isola. Trova installazioni duplicate e residui degli aggiornamenti delle applicazioni. Le icone di monitoraggio possono essere separate, unite su due righe o raccolte in un’icona di stato. I grafici caricano l’intervallo di date scelto; le esportazioni conservano la cronologia completa. Configura il cambio automatico della modalità energetica in Impostazioni → Stato del sistema e pulizia → Modalità energetica.",
        points: ['Monitoraggio a livello di chip', 'Grafici dello storico ed export .xlsx', 'Controlla prima di spostare nel Cestino'],
      },
    },
  },
  extensions: {
    eyebrow: 'DENTRO E FUORI DALL’ISOLA',
    title: 'Lontano dall’isola, <span>resta uno strumento desktop.</span>',
    lede:
      'Schermate, strumenti per immagini e audio, dettatura, media, download del browser e gestione IA compaiono dove sono facili da raggiungere.',
    ariaLabel: 'Capacità desktop indipendenti',
    summaryMono: 'OLTRE L’ISOLA',
    summaryLede: 'Funzioni frequenti, ognuna nel suo posto naturale.',
    summaryNote:
      'Anteprime delle finestre, catture e azioni rapide sono a portata di mano; le app consigliate aiutano a scoprire altri strumenti per il desktop.',
    features: {
      floatingIsland: {
        title: 'Un’isola fluttuante che si adatta',
        description: 'Usa la posizione della fotocamera o scegli un punto sul bordo dello schermo. La posizione personalizzata viene ricordata tra le modalità. I layout compatti orizzontali e verticali adattano la lunghezza a icone, attività IA, download e contenuti multimediali, con un’opzione per mostrare più informazioni. Riordina i moduli trascinandoli in Impostazioni → Layout di Dynamic Island o ripristina l’ordine predefinito. Nella stessa pagina puoi impostare la priorità delle informazioni di stato compatte. Con più schermi collegati, Impostazioni → Generali → Modalità degli schermi permette di scegliere per ciascuno la modalità Dynamic Island (posizione della fotocamera o personalizzata), la modalità notch o di nasconderla. Con un solo schermo questa impostazione è nascosta e si usa l’aspetto globale; ricollegando gli schermi si ripristinano le configurazioni salvate. L’espansione, le azioni rapide, la registrazione e i messaggi temporanei sostituiscono solo l’isola del proprio schermo. Puoi scegliere su quali schermi mostrare le notifiche di attività. Per ogni schermo su cui appare l’isola, scegli separatamente il materiale dello stato compresso: nero, vetro satinato o Liquid Glass. Gli schermi senza una scelta individuale usano il materiale globale. Con l’isola aperta, premi Comando+Freccia sinistra o Comando+Freccia destra per passare in sequenza tra i moduli visibili. «Isole fluttuanti in modalità ridotta» è disattivato per impostazione predefinita. Al notch o nella posizione della fotocamera, avvisi temporanei, quote e avanzamento dei download compaiono in capsule laterali. C’è al massimo una capsula per lato. Il silenziamento del microfono è un avviso temporaneo che segue la priorità dei promemoria temporanei e scompare automaticamente al termine della durata di feedback visivo esistente. Non compare un’icona permanente per un dispositivo silenziato. Tutte le capsule hanno la stessa altezza di quella della modalità silenziosa. Le attività IA prolungate e i contenuti multimediali restano nell’isola principale. In entrambi gli stili delle quote, l’icona del fornitore è al centro dell’anello. Lo stile compatto mostra solo l’anello e l’icona; quello dettagliato aggiunge i valori. La larghezza della capsula dettagliata si adatta al contenuto. La mascotte si sposta verso l’esterno sul proprio lato. Nell’animazione in stile iPhone, la capsula si allontana dall’isola principale e allunga un ponte più spesso sul lato dell’isola principale e più sottile verso la capsula, speculare a sinistra e a destra, che infine si restringe e si spezza. A riposo, la capsula è completamente separata. Quando scompare, il movimento si inverte e la capsula si ricongiunge all’isola principale. Le capsule restano visibili negli screenshot. Tutte le isole fluttuanti e i ponti temporanei ereditano il materiale ridotto selezionato — nero, vetro satinato o Liquid Glass —, inclusa la scelta per ciascuno schermo. In Impostazioni → Generale → Stile Dynamic Island, «Aspetto di Dynamic Island» offre «Scheumorfico» o «Piatto» (predefinito); lo stile scheumorfico include un timer meccanico con tamburo metallico graduato e indice fisso, regolabile trascinando o scorrendo, mantenendo le forme pulite dei pulsanti con sfumature vitree sottili, accenti luminosi al passaggio o all’attivazione ed effetto di incavo alla pressione; i riflessi restano discreti. Il tamburo non modifica la durata mentre il timer è in funzione o in pausa. «Pulisci Schermo» espande il nero dal clic all’intero schermo (subito con Riduci movimento); «Mantieni Display Attivo» scheumorfico mantiene sole e testo a sinistra e un flusso luminoso dorato diffuso a destra, con movimento tenue continuo solo quando attivo e immobile con Riduci movimento. L’isola espansa e le superfici in vetro condivise (come la tavolozza dei comandi e le azioni rapide) seguono Impostazioni → Generale → Aspetto sia in modalità Liquid Glass sia in Vetro Smerigliato: la modalità Chiaro sfuma verso una parte inferiore traslucida bianco sporco più luminosa, mentre la modalità Scuro sfuma verso un grigio fumé (con sfumature opache equivalenti quando Riduci trasparenza è attivo). In Impostazioni → Generali → Stile Dynamic Island, «Scenari di stagioni, feste e città» (disattivo per impostazione predefinita) aggiunge discreti dettagli negli angoli che seguono automaticamente stagione corrente, festività e lingua dell’app (con lievi effetti meteo in tempo reale nel campo di ricerca e nell’intestazione delle Impostazioni quando il meteo è attivo), restando fermo con Riduci movimento. «Specchia notifiche di sistema» (disattivato di default, in Impostazioni → Funzionalità → Info e notifiche) mostra i banner di macOS di altre app nella Dynamic Island tramite accesso Accessibilità basato su eventi, senza polling. Fai clic per aprire l’app di origine o premi × per chiuderlo; gli avvisi di Zisla sono esclusi.',
        detail: 'Posizione personalizzata · Icone persistenti · Informazioni adattive · La nuova connessione sostituisce il vecchio avviso',
      },
      dailyBriefing: {
        title: 'La tua giornata in un resoconto',
        description: "Scegli tra otto modelli e seleziona dati di utilizzo, digitazione, sistema e attività zisla. Controlla l’anteprima ed esporta un PNG manualmente o ogni giorno all’ora scelta. La cronologia Tempo di utilizzo è inclusa se attiva e disponibile. Scegli una cartella di esportazione indipendente in Impostazioni → Posizione di salvataggio. Puoi includere anche le quote reali degli account e l’ora del rilevamento. L’esportazione automatica è pianificata all’ora scelta e riutilizza le misurazioni di sistema esistenti.",
        detail: '8 modelli · Contenuti a scelta · Anteprima ed esportazione PNG programmata',
      },
      userCare: {
        title: 'Promemoria durante il lavoro',
        description: 'Regola l’intervallo per pause, acqua, movimento e riposo degli occhi. I messaggi variano in base al tema e all’ora del giorno. Pause naturali, blocco e stop azzerano il conteggio. Completare una sessione o lavorare sulle note può mostrare un breve riscontro. Attiva o disattiva nelle Impostazioni.',
        detail: 'Intervallo regolabile · Messaggi in base all’ora · Emoji e kaomoji casuali',
      },
      contextNotes: {
        title: 'Note legate a un luogo',
        description: 'Salva una nota modificabile per una pagina, una finestra o la scrivania e ritrovala al ritorno. Allega una cattura della finestra, gestisci le note sullo scaffale e imposta promemoria ricorrenti da un’ora a tre giorni, oppure disattivali.',
        detail: 'Note contestuali · Catture di finestre · Promemoria ricorrenti',
      },
      recording: {
        title: 'Registra e monta nello studio',
        description: "Registra schermo, finestra o area, modifica tracce, sottotitoli ed effetti ritratto/voce ed esporta. HDR sui dispositivi compatibili e importazione dallo scaffale. Puoi includere l’Isola dinamica quando registri lo schermo o un’area. Questa opzione è disattivata di default e non si applica alla registrazione di una singola finestra. Il teleprompter della barra di registrazione resta in primo piano ed è escluso dal video per impostazione predefinita.",
        detail: 'Effetti ritratto e voce · Scie colorate del cursore · Riproduzione ed export multitraccia',
      },
      permissions: {
        title: 'Permessi del sistema in un unico posto',
        description: "Controlla lo stato in Impostazioni → Permessi, avvia richieste supportate o apri la pagina di sistema corretta. Lo stato dei permessi si aggiorna dopo la concessione dell’accesso. Un assistente al trascinamento aiuta ad aggiungere l’app quando un permesso lo richiede. L’anello in Impostazioni → Permessi mostra il numero di permessi concessi rispetto al totale.",
        detail: "Stato dei permessi · Richieste e collegamenti",
      },
      imageTools: {
        title: 'Strumenti immagine',
        description: 'Nove strumenti locali nelle impostazioni: compressione; conversione PNG, JPEG, WebP, AVIF e JPEG XL; ridimensionamento e ritaglio; confronto del formato più piccolo; rotazione e specchio; filigrane; mosaico e sfocatura; riconoscimento di testo e tabelle; rimozione dello sfondo. Esporta in gruppo o in ZIP, con una cartella dedicata in Impostazioni → Posizione di salvataggio. Le filigrane di testo o immagine possono essere singole o ripetute su tutta la pagina, regolando colore (solo testo), posizione (filigrana singola), dimensione, opacità, rotazione e spaziatura (ripetizione).',
        detail: '9 strumenti locali · Cinque formati · Export in gruppo e ZIP · Animazioni specifiche per operazione',
      },
      audioTools: {
        title: 'Strumenti audio',
        description: 'Ventisette operazioni locali nelle impostazioni: conversione, compressione, taglio, divisione, unione e mixaggio, estrazione audio dai video, normalizzazione LUFS, dissolvenze, velocità e tono, riduzione del rumore e rimozione dei silenzi, EQ, dinamica, canali e tag. Richiede FFmpeg e ffprobe; scegli un file o una cartella per l’esportazione.',
        detail: '27 operazioni locali · Modifica e mixaggio · FFmpeg e ffprobe · Animazioni specifiche per operazione',
      },
      pdf: {
        title: 'Strumenti PDF',
        description: "Disponibile nelle Impostazioni. 13 operazioni sul Mac: unisci, dividi, ruota, ritaglia, converti immagini e file Office, renderizza immagini, estrai testo, aggiungi filigrane e numeri di pagina, cifra, rimuovi password e modifica metadati. Testo e immagini condividono una pagina per le filigrane, singole o ripetute su tutta la pagina, con colore (solo testo), posizione (filigrana singola), dimensione, opacità, rotazione e spaziatura (ripetizione) regolabili. Il testo del documento resta selezionabile. L’esportazione con filigrana conserva pagina di destinazione, posizione e zoom dei collegamenti interni del PDF.",
        detail: '13 strumenti sul dispositivo · Unisci nell’ordine che vuoi · Nulla lascia il Mac · Animazioni specifiche per operazione',
      },

      windowPreviews: {
        title: 'Guarda la finestra, passa con un clic',
        description:
          'Visualizza le finestre dal Dock o con Command-Tab e fai clic sulla scheda per attivare la finestra. Le finestre restano ordinate dalla più vecchia a sinistra alla più recente a destra e passando su una scheda del Dock viene mostrata temporaneamente la finestra sullo schermo prima del clic. Le nuove configurazioni attivano questa funzione; gestiscila e controlla i permessi nelle Impostazioni. Le finestre chiuse e duplicate vengono escluse e le anteprime del Dock restano nascoste mentre i menu contestuali sono aperti.',
        detail: 'Dock e Command-Tab · Cambia finestra con un clic · Configurabile',
      },
      capture: {
        title: 'Schermate, catture lunghe e fissaggio',
        description: 'Con «Selezione intelligente delle aree», Rettangolo ed Evidenziatore seguono testo e link su più righe. Puoi regolare gli angoli del rettangolo. ' +
          'Cattura, fissa o unisci schermate a scorrimento con scorciatoie personalizzabili. Evidenzia, estrai aree di immagine, arrotonda gli angoli e conserva le annotazioni all’esportazione. Riconosci e copia il testo, traducilo e copia il risultato oppure esporta tabelle riconosciute in .xlsx. Conserva le catture sullo scaffale. Le impostazioni verificano i conflitti con voce e azioni rapide. La finestra si apre nella cartella delle schermate definita in Impostazioni → Posizione di salvataggio. Le schermate fissate restano al loro posto nelle catture successive. Le acquisizioni lunghe supportano lo scorrimento automatico lento e i dispositivi compatibili possono acquisire in HDR. L’aggancio alle finestre include la finestra delle impostazioni. Le immagini fissate seguono le dimensioni della cornice quando usi lo zoom della barra degli strumenti o del trackpad, oppure trascini un angolo. L’opzione «Mantieni modificabili le istantanee conservate» è attiva per impostazione predefinita. Scegli «Continua a modificare» sulla scheda dell’istantanea nello scaffale. «Applica modifiche» aggiorna lo stesso elemento e lascia aperto l’editor. Dopo aver fissato un’immagine, avvia un’altra cattura e passa il puntatore sull’immagine fissata per adattare la selezione alla sua finestra. L’oscuramento intelligente trova sul Mac il testo sensibile selezionato e lo copre con sfocatura o mosaico. Puoi regolare l’intensità; la sfocatura parte da un livello medio. Il mosaico sostituisce l’area coperta con blocchi sintetici opachi senza campionare i pixel originali.',
        detail: 'Evidenziazione ed estrazione · Riconosci, traduci e copia · Angoli arrotondati e .xlsx',
      },
      voice: {
        title: 'Input vocale e pulizia',
        description:
'Attiva con un tasto o tienilo premuto per parlare usando il riconoscimento di sistema, con vocabolari specialistici e parole personalizzate. Se vuoi, usa Ollama, LM Studio o un modello remoto per correggere la trascrizione mantenendone il senso e formattare gli elementi elencati esplicitamente. Impostazioni → Monitor Sistema e Pulizia può eliminare l’audio più vecchio di 7, 15 o 30 giorni mantenendo le trascrizioni; la pulizia automatica è disattivata per impostazione predefinita. Il plugin ufficiale facoltativo «LipSense» (dev.zisla.lip-reading, disattivato per impostazione predefinita) permette di scaricare separatamente modelli locali per leggere le labbra in inglese e mandarino e libera il modello inattivo. Configura la scorciatoia e la modalità di registrazione in Impostazioni → Input Vocale. Attiva LipSense una sola volta in Impostazioni → Plugin. La pagina Input Vocale mostra lo stato della combinazione e l’accesso al modello. Il riconoscimento vocale di sistema supporta cinese e inglese. LipSense offre modelli di lettura labiale per entrambe le lingue. Il modello cinese occupa circa 1,1 GB ed è concesso in licenza solo per la ricerca non commerciale. Per scaricare il modello di lettura labiale e il vocabolario, zisla prova prima ModelScope se la zona del Mac è impostata su Cina continentale e Hugging Face nelle altre zone. Se il download non riesce, prova l’altra fonte. Scarica il modello in Impostazioni → Input Vocale. Il download continua quando chiudi le impostazioni. Segui l’avanzamento in una scheda dedicata nella pagina Inizio dell’Isola dinamica. In Impostazioni → Input vocale, scegli una lingua di riconoscimento oppure segui quella del sistema. Scarica ogni modello di lettura labiale separatamente. Quando il modello corrispondente è installato e l’accesso alla fotocamera è concesso, LipSense combina audio e lettura labiale nell’input vocale globale, in Glider e in Luma / Orbit. Aggiunge inoltre in Input vocale la modalità predefinita e scorciatoie facoltative per combinato, solo voce e solo lettura labiale. I pesi del modello mandarino sono destinati solo alla ricerca non commerciale.',
        detail: 'Due modalità di registrazione · Vocabolari e parole chiave · Pulizia opzionale',
      },
      media: {
        title: 'Media e suoni ambientali di sistema',
        description:
          'Controlla ciò che ascolti dalla parte superiore dell’isola oppure scegli un suono ambientale di macOS. Può fermarsi quando lo schermo si blocca, parte il salvaschermo o il monitor va in stop. Scegli una forma d’onda o il bagliore della copertina; l’avanzamento compare anche nei layout compatti e fluttuanti. Vedi tutti gli artisti del brano e segui il testo a tempo di musica. In stato compresso, la modalità dettagliata torna automaticamente a quella compatta quando mancano testi sincronizzati o durante la riproduzione video. Se i metadati MediaRemote globali mancano o si riferiscono a un’altra app, zisla interroga l’app audio attiva tramite bundle ID per mostrare il titolo del contenuto riprodotto prima di ripiegare sul nome dell’app.',
        detail: 'Controllo riproduzione · Testi sincronizzati · Stop automatico',
      },
      browserDownloads: {
        title: 'Progresso dei download del browser',
        description:
          'Rileva i download di Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera e Arc, mostrando origine e progresso in tempo reale in alto. L’avanzamento mostra il vero nome del file di destinazione quando il browser lo fornisce. La sola presenza di un file .crdownload nella cartella temporanea di sistema non fa comparire una scheda di download. I file .part degli strumenti da riga di comando non creano schede di download del browser. Quando il file temporaneo scompare, la scheda viene nascosta dopo circa 0,5 secondi. Un trasferimento confermato in seguito continua a offrire Apri cartella.',
        detail: '8 browser · Rilevamento origine · Avviso di completamento',
      },
      copyAssistant: {
        title: 'Azioni rapide e passi successivi',
        description:
          "Quando è attivo, mostra l’anteprima di testo, link, file o immagini copiati in una barra separata e propone apertura, Finder, ricerca, traduzione, calcolo o salvataggio solo dopo la tua conferma. Apri la cartella del file con le azioni rapide dopo un download del browser o un trasferimento AirDrop. Supporta le cartelle predefinite e scelte in Chrome, con un interruttore indipendente dall’avanzamento dei download. Gli IP hanno azioni separate per la ricerca e l’apertura dei link. Le conversioni riconoscono le unità monetarie minori e il catalogo include Emoji 18.0. Testo e immagini salvati usano la cartella indipendente delle azioni rapide in Impostazioni → Posizione di salvataggio. Se un’app non si apre, le Azioni rapide verificano integrità, firma e criteri di sicurezza di macOS. Superati i controlli, possono rimuovere gli attributi di quarantena e aprirla. Riordina le azioni di ogni tipo riconosciuto in Impostazioni → Azioni rapide. Gli importi supportano simboli regionali e codici valuta con prefisso. Il riconoscimento dei comandi supporta gli here-document. Scegli Ricerca Yuanbao o un altro motore in Impostazioni → Azioni rapide → Motore di ricerca. Possono inoltre cercare parole chiave copiate in Note rapide e nella cronologia degli appunti (escludendo corrispondenze identiche) secondo la Priorità di corrispondenza (Prima Note rapide o Prima appunti) in Impostazioni → Azioni rapide, copiando la voce trovata negli appunti per incollarla. L’opzione “Avvisa quando macOS non può aprire un’app” è attiva per impostazione predefinita e richiede l’autorizzazione Accessibilità. Un’azione esplicita esegue i comandi copiati in Terminal o iTerm, oppure silenziosamente in background.",
        detail: 'Riconoscimento locale · Corrispondenza Note e appunti · Command+N predefinito',
      },
      aiManagement: {
        title: 'Gestione di CLI IA e Skills',
        description:
          "Rileva, installa, aggiorna e rimuove CLI IA dalle Impostazioni, oltre a esaminare e gestire le Skills locali per cambiare meno tra terminali e strumenti. Scegli gli aggiornamenti automatici per i CLI installati che supportano il controllo delle versioni e sincronizza gli Skills tramite collegamenti simbolici o copie.",
        detail: 'Rileva e installa · Aggiorna e rimuovi · Skills locali',
      },
      pet: {
        title: 'Mascotte dell’isola',
        description: 'Gli animali restano visibili in una griglia di 6 colonne, con quelli importati per primi e scorrimento verticale in un’area alta 300 punti. Importa gli animali dalla parte superiore di quest’area e rimuovi quelli importati dalle loro schede. Scegli dal catalogo ampliato di animali e personaggi oppure importa un’immagine, animazione o video compatibile con un nome personalizzato. Guarda l’anteprima degli animali e tienine uno fisso, oppure lascia che zisla ne estragga uno dalla tua lista a mezzanotte, ora locale, o con un intervallo personalizzato. Posiziona il compagno ai lati dell’isola ed elimina quelli importati nelle Impostazioni. Animazioni fino a 30 secondi e file fino a 100 MB. Quando espandi l’isola su uno schermo, gli animali sugli altri schermi restano al loro posto. Controlla l’anteprima del primo fotogramma prima di importare un animale. Le schede selezionate usano la stessa superficie neutra Liquid Glass delle impostazioni di aspetto. La barra di scorrimento interna resta visibile e i bordi superiore e inferiore usano gli stessi effetti di dissolvenza e ridimensionamento della pagina delle impostazioni. Nella rotazione casuale, Intervallo di cambio si trova subito sotto Modalità animale, seguito dalla scelta del lato. Nella rotazione casuale, Seleziona Tutto diventa Deseleziona Tutto quando sono selezionati tutti gli animali. Svuotare la selezione nasconde l’animale finché non ne selezioni di nuovo uno.',
        detail: 'Anteprima e rotazione casuale · Importa immagini e video · Elimina compagni personalizzati',
      },
      lockScreen: {
        title: 'Informazioni della schermata di blocco',
        description:
          "Mostra facoltativamente data, stato e contenuti in riproduzione nella schermata di blocco di macOS.",
        detail: "Attivazione volontaria · Non ruba il focus",
      },
      agentChat: {
        title: "Luma · Chat agente",
        description: "Plugin ufficiale disattivato per impostazione predefinita. Attivalo in Impostazioni → Plugin e aprilo dalla pagina Luma nell’Isola dinamica o dalla Tavolozza comandi. Gli strumenti si attivano automaticamente con una cronologia espandibile di input e risultati; quando un’attività richiede il controllo del computer, `operate_mac` richiama Glider automaticamente se è attivo e configurato, nel rispetto dei permessi della chat e regola per chat livello di ragionamento (o disattivato), finestra di contesto e 3 modalità di autorizzazione (Chiedi ogni volta / Approva automaticamente / Accesso completo). Fai clic destro per rinominare, raggruppare per percorso cartella di Finder o archiviare; ripristina o elimina in «Chat archiviate». Basato interamente su Swift HTTP proprietario, supporta modelli locali, 4 protocolli remoti (Compatibile con OpenAI, OpenAI Responses, Compatibile Anthropic, Compatibile Gemini) con editor in stile Magpie (rilevamento protocollo, modello di prova, verifica per modello, elenco multimodello, icona personalizzata/recuperata, mostra/nascondi chiave API, finestre di contesto rilevate) e gateway locali CC Switch (15721) o magpie (3425) senza copiare le credenziali. Le automazioni (attività pianificate) sono accessibili dalla barra laterale di Luma: pianificazione singola, a intervallo (ogni N minuti), giornaliera e settimanale, con modello, modalità di autorizzazione e interruttore attiva/disattiva per attività, «Esegui ora» e cronologia in chat dedicata (salvata in `Luma/sessions.sqlite`). Seleziona il testo di un messaggio per commentarlo o rispondere, crea una diramazione da un turno e incolla o allega immagini e file. La scorciatoia per una nuova chat (di default ⌃⇧N) espande l’Isola dinamica e apre la nuova chat in Luma. Scegli il modello sotto il campo di testo. Usa il + a sinistra per aggiungere allegati, Istantanea app o Scegli istantanea (selettore ad aggancio in stile Glider), e il microfono accanto a Invia per dettare (⌘D). Scorciatoie predefinite per Istantanea app: premi tre volte U per Luma e tre volte R per Orbit. Puoi registrarle di nuovo nelle impostazioni di Luma o Orbit (un singolo tasto normale si attiva con triplo tocco, un singolo tasto modificatore con doppio tocco e una combinazione di tasti alla pressione; le scorciatoie a tasto singolo richiedono Monitoraggio input e i tasti premuti vengono comunque digitati nell’app in primo piano). Le acquisizioni richiedono Registrazione schermo e il testo di Accessibilità richiede Accessibilità. Il campo si espande da 1 a 5 righe, poi puoi scorrere il testo al suo interno. Include una traiettoria live di ragionamento ed esecuzione in stile nanobot (ragionamento in streaming, linea temporale verticale, durata per passaggio e schede espandibili di pensiero e input/output degli strumenti salvate in SQLite).",
        detail: "Le chat e gli archivi vengono salvati su questo Mac.",
      },
      orbit: {
        title: "Orbit · Assistenti desktop (nome provvisorio)",
        description: "Estensione ufficiale disattivata di default. Attivala in Impostazioni → Estensioni e apri Orbit nella Dynamic Island per creare bot con profili ufficiali (official.json offline) o di terze parti (third-party.json). Ogni bot mantiene una conversazione duratura, «Memoria a lungo termine» modificabile (aggiornabile anche tramite `update_memory`) e un avatar integrato o immagine/GIF personalizzata (si anima al lavoro, riposa se archiviato, rispetta Riduci movimento), con voce, bozze di riunione, allegati, Istantanea app / Scegli istantanea (selettore ad aggancio in stile Glider; predefinite: triplo tocco su U per Luma e su R per Orbit; configurabili nelle impostazioni di Luma o Orbit, dove un singolo tasto normale si attiva con triplo tocco e un singolo tasto modificatore con doppio tocco richiedendo Monitoraggio input mentre i tasti vengono comunque digitati nell’app in primo piano, e una combinazione si attiva alla pressione; si applicano i permessi Registrazione schermo e Accessibilità) e attività programmate. Salvato in locale in SQLite in Orbit/bots.sqlite, separato da Luma. Ogni bot supporta livello di ragionamento, finestra di contesto e 3 modalità di autorizzazione, richiamando automaticamente `operate_mac` via Glider se attivo e configurato oppure Computer Use integrato se Glider è spento. Include impostazioni Orbit per la scorciatoia Istantanea app, creazione/gestione/delega bot, abilità condivise, duplica/nascondi, @ e ⌘K. La memoria ora usa un sistema a 3 livelli (Memoria del Bot, Memoria condivisa e Registro giornaliero) con `manage_memory`, memoria automatica, deduplicazione, conservazione per 30 giorni, citazioni con rimozione rapida e Modalità privata.",
        detail: "Gestisci bot, memoria a lungo termine, avatar GIF, voce e attività programmate nella Dynamic Island.",
      },
      localPlugins: {
        title: "Catalogo dei plugin",
        description: "In Impostazioni → Plugin, cerca i link ufficiali e di terze parti per nome, ID o URL. Importa una cartella o un file ZIP. Seleziona Prova per leggere il messaggio del manifest o Elimina per rimuovere la voce locale. Nella stessa pagina puoi attivare il plugin ufficiale Glider (nome provvisorio, disattivato per impostazione predefinita) per guidare o controllare il Mac con voce o testo usando un modello compatibile con le immagini. Il modello riceve solo immagini della finestra di destinazione. Le azioni sensibili attendono conferma. Le scorciatoie predefinite sono ⌃⇧A per la voce, ⌃⇧B per il testo e ⌃⇧C per selezionare un obiettivo. Il campo di testo è centrato sotto l’Isola dinamica. Il campo di testo prevede l’azione successiva dal contesto locale e dalla cronologia; premi Tab per compilarlo. Su un Mac con chip Apple e macOS 27 o versioni successive, scarica Qwen3-VL 2B in Impostazioni → Glider. La pagina Inizio dell’Isola dinamica mostra una scheda di avanzamento per ogni download. Glider apre l’app indicata e controlla l’immagine e i comandi di accessibilità della finestra di destinazione prima di ogni passaggio. Controlla lo stato di Glider in Info AI → Esegui l’attività. Esc chiude Glider e interrompe l’attività solo quando il pannello Glider ha il focus della tastiera. I plugin attivi con impostazioni compaiono nel gruppo Plugin sotto Altri. In “Approvazione azioni”, scegli “Approvazione intelligente” (predefinita) o “Agisci direttamente”. «Mostra cursore di azione» (`showCursor`) è attivo per impostazione predefinita e indica la destinazione. L’indicatore resta escluso dalle acquisizioni e scompare quando interrompi l’attività, premi Esc o attivi l’inserimento sicuro. Esc interrompe l’attività solo quando il pannello Glider ha il focus della tastiera. Nelle app compatibili, Glider può lavorare in background. Invia i comandi solo alla destinazione verificata senza spostare il puntatore del mouse. Se non riesce a verificarla, si ferma. Nelle impostazioni di Glider, fai clic su «Importa skill» e scegli un file (`.md`/`.markdown`/`.txt`) o una cartella. Puoi attivare, disattivare o eliminare ogni skill separatamente. Nel campo `apps` dell’intestazione YAML facoltativa puoi indicare i nomi o i Bundle ID delle app. Se lo lasci vuoto, la skill vale per tutte le app. Le skill offrono solo suggerimenti. Le regole di sicurezza, privacy e conferma restano in vigore. I comandi vocali attendono una breve pausa per completare la trascrizione prima dell’invio e restano in ascolto del comando successivo al termine finché non fermi o chiudi Glider. Seleziona un elemento e digita «click here 10 times» o «keep clicking here». Durante i clic puoi dare una nuova istruzione o usare «pause», «resume» o «stop». Se inizi con la voce, Glider resta in ascolto durante i clic. Fai clic sul microfono per interrompere l’ascolto. I plugin di terze parti collegati a repository GitHub, Gitee, GitLab, Codeberg, Bitbucket o GitCode mostrano un pulsante Star accanto alle azioni per aprire il link del repository. Nelle impostazioni di Glider, aggiungi i pacchetti .app sotto «App bloccate» per impedire a Glider di acquisirli, avviarli o controllarli (confronto per Bundle ID senza distinzione tra maiuscole e minuscole).",
        detail: "Codice sorgente · Licenze · Importazione locale",
      },
      recommendedTools: {
        title: 'App consigliate',
        description:
          'Scopri OpenScreen per registrare e montare video, DockDoor per anteprime delle finestre e cambio app, Zshell come terminale nativo per macOS, CC Switch per configurazione e proxy di strumenti di coding IA, e Magpie per aggregazione di account IA e routing locale. Queste app di terze parti si installano separatamente.',
        detail: 'Scopri strumenti per il desktop · App di terze parti · Installazione separata',
      },
      commandPalette: {
        title: 'Tavolozza dei comandi',
        description:
          "Cerca con la tastiera moduli dell’isola, interruttori, impostazioni e strumenti per aprire subito la destinazione o cambiare stato. Supporta la ricerca in tutte le lingue disponibili, oltre al pinyin cinese completo e alle iniziali. Attiva Comandi rapidi Apple in Altri per eseguire i comandi rapidi presenti sul Mac, oppure invia richieste tramite un profilo di accesso importato per la CLI di IA leggendo la risposta direttamente nella tavolozza. La tavolozza dei comandi è attiva per impostazione predefinita. Il suo interruttore si trova in Impostazioni → Funzioni → Finestra. Configura la scorciatoia e Comandi rapidi Apple in Impostazioni → Info → Altri, ultima pagina del gruppo Info. Le scelte e le scorciatoie salvate vengono mantenute. Si apre con ⇧⌘S in modo predefinito o con una scorciatoia globale personalizzata. La tavolozza segue l’impostazione dell’isola per il vetro smerigliato o Liquid Glass, con la parte superiore nera e quella inferiore traslucida.",
        detail: 'Ricerca multilingue e pinyin · Comandi rapidi Apple e CLI di IA · ⇧⌘S predefinito',
      },
    },
  },
  ai: {
    eyebrow: "FLUSSO IA",
    title: "Segui le attività IA, <span>l’utilizzo e le quote.</span>",
    lede:
      "Consulta le attività per app, l’utilizzo dei modelli per data e le quote residue dei tuoi account.",
    summaryMono: "ATTIVITÀ / UTILIZZO / QUOTE",
    summaryLede: "Attività IA, utilizzo e quote in un solo posto.",
    toolsHeading: 'Strumenti IA supportati',
    toolsLede: "Rileva le attività di CLI, app desktop e IDE supportati.",
    toolsAriaLabel: 'Strumenti IA supportati',
    boundariesHeading: "Privacy",
    privacyPoints: [
      "Lo stato delle attività e l’utilizzo restano sul Mac",
      "Prompt e risposte non vengono letti",
      "Le conversazioni non vengono caricate",
    ],
    bridgeHeading: 'Collega le tue attività',
    bridgeLede: "Usa zislactl per mostrare script e attività di compilazione nella barra di stato.",
    zislactlTaskTitle: 'Build e rilascio',
    copyZislactlAriaLabel: 'Copia il comando zislactl',
  },
  flow: {
    eyebrow: 'RITMO DELL’INTERAZIONE',
    title: 'Sali, <span>guarda e lascia andare.</span>',
    lede: 'Non ruba mai il focus e si ritrae quando hai finito di guardare.',
    ariaLabel: 'Ritmo dell’interazione superiore',
    summaryMono: 'BARRA DI STATO / 3 PASSI',
    summaryLede: 'Si espande quando serve e si ritrae quando hai finito.',
    summaryNote: 'Si attiva con la posizione del puntatore, non occupa spazio da vuota e non ruba il focus.',
    steps: {
      trigger: {
        phase: 'Attiva',
        title: 'Porta il puntatore al centro in alto',
        desc: "Funziona su schermi con notch e monitor esterni.",
      },
      review: {
        phase: 'Controlla',
        title: 'Dai un’occhiata allo stato attuale',
        desc: 'Media, file, IA, agenda e strumenti di sistema sono nello stesso posto.',
      },
      dismiss: {
        phase: 'Chiudi',
        title: 'Torna a ciò che stavi facendo',
        desc: 'Allontana il puntatore e si ritrae; l’espansione non attiva l’app né prende il focus.',
      },
    },
  },
  help: {
    "title": "Inizia a usare zisla",
    "lede": "Scegli un’attività e segui accesso, passaggi, permessi e destinazione. Queste funzioni rispecchiano il codice sorgente attuale e includono implementazioni non ancora pubblicate. Consulta le note della versione installata per verificarne la disponibilità.",
    "labels": {
      "entry": "Accesso",
      "shortcuts": "Scorciatoie",
      "permissions": "Permessi",
      "output": "Risultato e salvataggio"
    },
    "guides": {
      "command-palette": {
        "title": "Tavolozza dei comandi",
        "summary": "Cerca con la tastiera moduli dell’isola, interruttori, impostazioni e strumenti.",
        "entry": "La tavolozza dei comandi è attiva per impostazione predefinita. Il suo interruttore si trova in Impostazioni → Funzioni → Finestra. Configura la scorciatoia e Comandi rapidi Apple in Impostazioni → Info → Altri, ultima pagina del gruppo Info. Le scelte e le scorciatoie salvate vengono mantenute.",
        "steps": [
          "Apri la tavolozza e digita il nome o parte del nome. Scegli un risultato per aprire la destinazione o cambiare lo stato dell’interruttore. Cerca in qualsiasi lingua supportata o usa il pinyin cinese, ad esempio baochiliangping, bao chi liang ping o le iniziali bclp. Fai clic su × per cancellare la ricerca e mostrare l’elenco completo. Il pulsante × resta visibile quando la ricerca è vuota. Dopo la cancellazione, il campo di ricerca mantiene il focus.",
          "La tavolozza segue l’impostazione dell’isola per il vetro smerigliato o Liquid Glass, con la parte superiore nera e quella inferiore traslucida. Per includere la tavolozza aperta in un’istantanea, premi la scorciatoia di acquisizione di Zisla e trascina per selezionare l’area della tavolozza.",
          "In Impostazioni → Info → Altri, attiva Comandi rapidi Apple per vedere i comandi rapidi già presenti sul Mac. Scegli un comando rapido per eseguirlo.",
          "Scegli un profilo di accesso importato per la CLI di IA, digita una richiesta e seleziona Esegui. La CLI deve essere disponibile e il monitoraggio di attività e utilizzo dell’IA deve essere attivo."
        ],
        "shortcuts": "La scorciatoia predefinita è ⇧⌘S. Puoi registrare un’altra scorciatoia globale, per esempio ⌘K. Premi di nuovo questa scorciatoia o premi Esc per chiudere la tavolozza dei comandi. Usa ↑ e ↓ per spostarti e Invio per scegliere.",
        "permissions": "I comandi rapidi Apple e la CLI di IA configurata rispettano le proprie autorizzazioni e impostazioni di accesso.",
        "output": "macOS esegue il comando rapido selezionato. Le risposte della CLI si visualizzano nella tavolozza."
      },
      "clipboard": {
        "title": "Riutilizza ciò che hai copiato",
        "summary": "Trova un elemento o scegli un’azione dopo la copia.",
        "entry": "Isola → Appunti; Impostazioni → Azioni rapide.",
        "steps": [
          "Attiva cronologia o azioni rapide e copia un testo o link di esempio.",
          "Apri gli appunti, filtra o cerca, poi fai doppio clic sul contenuto di un elemento per copiarlo. Quando vengono caricate altre voci, la barra di scorrimento si sovrappone all’elenco senza lasciare una colonna vuota. Cambiando pagina, l’elenco torna in alto. Una voce eliminata scompare in dissolvenza; con «Riduci movimento», scompare subito.",
          "Copia un’immagine di esempio con testo leggibile, attendi il riconoscimento locale in background e cerca una parola dell’immagine per ritrovare l’originale.",
          "Fai clic destro sull’immagine per riconoscere o copiare il testo; puoi annullare durante il riconoscimento. Il riconoscimento in background non copia automaticamente il testo.",
          "Incolla nell’app di destinazione; per una nuova copia, scegli l’azione successiva nella finestra rapida.",
          "Scegli il motore in Impostazioni → Azioni rapide → Motore di ricerca. Se la regione di macOS è la Cina continentale, il motore predefinito è Ricerca Yuanbao. Nelle altre regioni è Google. Gli aggiornamenti mantengono la scelta salvata.",
          "In Impostazioni → Azioni rapide attiva «Corrispondenza Note rapide e appunti» e imposta la Priorità di corrispondenza (Prima Note rapide o Prima appunti). Copiando una parola chiave appare la prima corrispondenza (esclusi testi identici); confermando il contenuto viene copiato negli appunti per incollarlo manualmente.",
          "Dopo aver copiato un comando shell, scegli “Esegui in primo piano” per eseguirlo in Terminal o iTerm, oppure “Esegui in background” per l’esecuzione silenziosa. La sola copia non lo esegue. L’esecuzione in primo piano può richiedere l’autorizzazione Automazione."
        ],
        "shortcuts": "Command+1…9 e Command+0 seguono l’ordine delle azioni. Le nuove configurazioni aggiungono Command+N per la prima; Command+Delete chiude. Le combinazioni salvate o rimosse restano tali.",
        "permissions": "Cronologia e riconoscimento sono locali. Tasti modificatori/mouse richiedono Monitoraggio input; il gesto facoltativo di copia richiede Accessibilità. Traduzione usa il servizio scelto.",
        "output": "Cronologia nei dati locali. Salva testo/immagine usa Impostazioni → Posizione di salvataggio → Azioni rapide; nuovo valore: ~/Downloads/quick."
      },
      "clipboard-paste-queue": {
        "title": "Incolla in sequenza",
        "summary": "Raccogli testo, immagini e file, anche duplicati, e incollali uno alla volta nell’ordine di copia. Incolla in sequenza è disattivato per impostazione predefinita. Al termine della raccolta e ogni volta che incolli un elemento, l’Isola dinamica mostra un’anteprima del prossimo elemento e il numero di elementi rimasti.",
        "entry": "Attiva Incolla in sequenza in Impostazioni → Funzioni → Media e file. Personalizza le scorciatoie in Impostazioni → Info → Altri.",
        "steps": [
          "Premi una volta la scorciatoia «Avvia o interrompi la raccolta» oppure scegli «Avvia raccolta» dall’icona di zisla nella barra dei menu.",
          "Copia gli elementi nell’ordine desiderato, poi premi di nuovo la stessa scorciatoia o termina la raccolta dalla barra dei menu. L’Isola dinamica segnala l’avvio e la fine della raccolta e ogni aggiunta alla coda.",
          "Attiva una destinazione che supporti Incolla e scegli «Incolla l’elemento successivo» nella barra dei menu oppure premi la relativa scorciatoia una volta per elemento. Usa la barra dei menu o la scorciatoia «Svuota coda» per svuotare gli elementi rimasti."
        ],
        "shortcuts": "Le scorciatoie predefinite sono ⌃⇧⌘D per «Avvia o interrompi la raccolta», ⌃⇧⌘P per «Incolla l’elemento successivo» e ⌃⇧⌘R per «Svuota coda». Ogni scorciatoia richiede Controllo, Maiuscole, Comando e una lettera libera e può essere cancellata in qualsiasi momento. Le scorciatoie non valide, in conflitto o non disponibili vengono cancellate automaticamente e segnalate nell’Isola dinamica. Comando+V resta la scorciatoia di sistema per incollare.",
        "permissions": "Per incollare serve l’accesso ad Accessibilità su macOS. Command+V incolla nel campo attuale, inclusi i campi password e gli editor personalizzati. La raccolta ignora le app di origine escluse in Azioni rapide e le copie contrassegnate come private o temporanee.",
        "output": "Le Azioni rapide per i contenuti copiati restano in pausa durante la raccolta e riprendono alla prima copia dopo la fine della raccolta. La coda resta in memoria e si svuota disattivando la funzione. Se la destinazione o gli appunti cambiano prima dell’invio, o se l’invio non riesce, l’elemento resta disponibile. Una copia più recente viene conservata. Le copie sovrascritte tra due controlli degli appunti non sono recuperabili."
      },
      "capture": {
        "title": "Cattura e modifica lo schermo",
        "summary": "Modifica una cattura o registrazione ed esportala.",
        "entry": "Barra dei menu → Cattura/Registrazione; Impostazioni → Registrazione → Studio.",
        "steps": [
          "Cattura una regione o finestra; modifica, copia, salva o metti nel vassoio. Le frecce usano lo stile «Rastremato» per impostazione predefinita. Il selettore mostra «Rastremato» a sinistra e «Linea» a destra. I risultati del riconoscimento del testo lasciano spazio sotto l’icona e su entrambi i lati e mandano a capo le righe lunghe. La finestra ha un’altezza massima; i risultati lunghi scorrono verticalmente al suo interno. La copia conserva il testo completo. L’icona del risultato ha angoli arrotondati. I bordi di scorrimento dei risultati del riconoscimento e delle impostazioni diventano gradualmente sfocati; all’inizio o alla fine, la prima o l’ultima riga torna nitida. Gli elenchi di posta e note e gli editor di note nell’Isola dinamica usano gli stessi bordi di scorrimento sfumati. Il testo sfocato sfuma anche gradualmente nello sfondo, senza linee di separazione visibili o tagli netti. La transizione è più ampia negli editor di note e copre anche la parte superiore di ogni pagina dell’Isola dinamica e i due pannelli delle impostazioni. Le finestre dei risultati del riconoscimento del testo si aprono al centro dell’area utilizzabile dello schermo corrente. L’aggancio delle schermate include anche la finestra delle impostazioni di zisla.",
          "L’opzione «Mantieni modificabili le istantanee conservate» è attiva per impostazione predefinita. Scegli «Continua a modificare» sulla scheda dell’istantanea nello scaffale. «Applica modifiche» aggiorna lo stesso elemento e lascia aperto l’editor. Quando l’opzione è attiva, l’immagine originale e le annotazioni restano su questo Mac. Eliminando l’istantanea conservata, elimini anche questi dati. La copia e l’esportazione usano il PNG finale. Disattivando l’opzione, le nuove istantanee vengono conservate solo in PNG. Le immagini originali già archiviate restano sul Mac. Usa «Contagocce» per campionare un colore e copiarne il codice HEX. L’Isola dinamica mostra «Copiato negli appunti» dopo aver copiato l’immagine o un colore.",
          "Scegli schermo, finestra o regione e attiva solo le fonti audio/video necessarie. Attiva «Registra l’Isola dinamica di Zisla» nelle impostazioni o nella barra di cattura per includere l’isola nelle registrazioni di schermo o area.",
          "Apri il teleprompter nella barra di registrazione e digita o incolla il testo. Trascina la maniglia superiore per spostarlo e i bordi per ridimensionarlo. Passa il puntatore sul pannello per regolare velocità, dimensioni del testo, interlinea e opacità di testo e sfondo, centrare il testo o specchiarlo in orizzontale. Il pannello è escluso per impostazione predefinita. Prima di iniziare, seleziona “Registra il teleprompter” per includerlo in questa registrazione dello schermo o di un’area.",
          "Ferma la registrazione, modifica e visualizza nello studio, poi esporta il formato scelto.",
          "Dopo aver fissato un’immagine, avvia un’altra cattura e passa il puntatore sull’immagine fissata per adattare la selezione alla sua finestra.",
          "Nell’editor di screenshot o immagini, scegli Rettangolo o Evidenziatore. Premi Control+C per attivare o disattivare «Selezione intelligente delle aree». Passa il puntatore su testo, link o aree rettangolari rilevati su questo Mac per vederne l’anteprima. Fai clic su un risultato. Trascina da una riga all’altra per seguire gli a capo. Se non selezioni il testo, puoi comunque tracciare un rettangolo a mano. Nelle opzioni di Rettangolo, «Raggio degli angoli» è sulla stessa riga di colore e spessore. Gli angoli sono retti per impostazione predefinita. La forma viene conservata nell’esportazione PNG e negli screenshot salvati per la modifica. Dopo aver selezionato il testo con la selezione intelligente, trascina le due maniglie alle estremità per regolare la selezione; si agganciano ai limiti del testo. Rettangoli ed ellissi hanno inizialmente il bordo rosso e il riempimento trasparente. Scegli il bordo o il riempimento e usa un colore predefinito, la tavolozza o il contagocce. Puoi regolare il raggio trascinando la maniglia direttamente sul rettangolo selezionato. Puoi ruotare le ellissi con la maniglia di rotazione. Quando selezioni una freccia, il cursore mostra lo spessore corrente e applica subito le modifiche.",
          "Apri “Sfocatura” nella barra degli strumenti dell’editor di screenshot e scegli “Oscuramento intelligente”. La scansione inizia subito. Se non ci sono corrispondenze, “Oscuramento intelligente” resta selezionato e lo screenshot rimane invariato. Filtra i risultati in Categorie a destra. Puoi spostare o eliminare ogni area separatamente. Seleziona e-mail, numero di telefono, indirizzo IP, indirizzo web, carta di pagamento o chiave di accesso. Scegli Sfocatura o Mosaico e regola l’intensità. L’analisi rapida del testo viene eseguita su questo Mac solo quando la avvii. Il riconoscimento può non rilevare alcuni contenuti: controlla ogni segno prima di condividere. Copia ed esportazione usano l’immagine elaborata. Se gli screenshot salvati restano modificabili, l’immagine originale e le annotazioni restano su questo Mac. Il mosaico sostituisce l’area coperta con blocchi sintetici opachi senza campionare i pixel originali."
        ],
        "shortcuts": "Control+1 cattura; Control+2 cattura lunga. Control+Shift+1/2/3 registrano schermo/finestra/regione; Control+Shift+6 apre lo studio. Modificabili nelle impostazioni. Durante la selezione di una schermata, punta un colore e premi C per copiarne il valore HEX; l’indicatore del colore mostra la scorciatoia. Dopo la copia, “Copiato” sostituisce brevemente il suggerimento, che poi riappare. Nella timeline dello studio, Delete/Forward Delete/Command+Delete elimina le clip selezionate; Command+A seleziona tutto, Command+C copia, Command+X taglia, Command+V incolla, Command+Z annulla e Command+Shift+Z ripristina. Command+S salva il progetto. Quando un campo di testo ha il focus, le scorciatoie di modifica agiscono sul testo. Fai clic con Command per cambiare lo stato di selezione di una clip.",
        "permissions": "Registrazione schermo necessaria. Microfono e fotocamera richiedono i rispettivi permessi, anche per l’anteprima fotocamera.",
        "output": "Nuovi valori: ~/Downloads/picture per catture, ~/Downloads/video per registrazioni/progetti. Cartelle indipendenti. Alcuni formati richiedono FFmpeg. L’esportazione MP4 si completa anche se l’audio termina prima del video, mantenendo l’intera durata del montaggio e gli intervalli di silenzio."
      },
      "shelf": {
        "title": "Passa i file attraverso il vassoio",
        "summary": "Prepara file per un’altra app senza copiarne gli originali.",
        "entry": "Isola → Vassoio; trascina nella zona superiore.",
        "steps": [
          "Trascina un file di esempio in alto o scuoti mentre trascini se il gesto è attivo.",
          "Apri il vassoio e scegli categoria o elementi necessari.",
          "Trascina alla destinazione, mostra in Finder o condividi; una cattura conservata si può salvare in PNG.",
          "Seleziona file o cartelle e scegli la compressione ZIP dal menu contestuale; l’archivio torna sullo scaffale.",
          "Seleziona immagini sullo scaffale e scegli il ridimensionamento o la conversione del formato; esegui gli strumenti immagini e i risultati riusciti tornano sullo scaffale.",
          "Seleziona immagini, video o audio e importali nella libreria dello studio di registrazione; il progetto e la timeline attuali vengono mantenuti.",
          "Trasferimento sulla rete locale è attivo per impostazione predefinita. Puoi disattivarlo in Impostazioni → Info → Altri → Ripiano. Nella vaschetta, fai clic destro su un file, una cartella o un’istantanea conservata, oppure apri Azioni dopo una selezione multipla. Seleziona Trasferimento sulla rete locale, inserisci la validità del link, da 1 a 60 minuti (10 per impostazione predefinita), poi premi Avvia condivisione. La finestra di condivisione si apre al centro dello schermo in cui si trova il puntatore e resta centrata quando le dimensioni del contenuto cambiano.",
          "Premi Copia link per condividere l’URL. Su un iPhone, un dispositivo Android o un PC Windows collegato alla stessa rete locale fidata, scansiona il codice QR o apri il link copiato nel browser. Premi Scarica. Le cartelle e le selezioni multiple si scaricano in formato ZIP.",
          "Puoi riutilizzare il link fino alla scadenza. Se uno dei dispositivi perde la connessione alla rete locale, il link è irraggiungibile. Se entrambi si riconnettono alla stessa rete prima della scadenza e il Mac mantiene l’indirizzo, il link può tornare a funzionare. Fai clic sul pulsante di chiusura nella barra del titolo, premi Esc o disattiva la funzione per revocare il link. I file viaggiano su HTTP senza cifratura.",
          "Fai clic su «Svuota ripiano» nella barra degli strumenti e conferma per rimuovere tutti gli elementi. I file originali restano nel Finder.",
          "I Preset di rilascio sono attivi per impostazione predefinita. Configurali in Impostazioni → Info → Altri → Ripiano. Assegna un nome e scegli copia in una cartella, sposta in una cartella, cestino, ZIP, conversione di immagini, ridimensionamento di immagini, conversione audio o Trasferimento sulla rete locale. Scegli una cartella di destinazione per le operazioni che producono file. Rilascia i file sul preset nello scaffale o nella finestra che appare scuotendo il puntatore, oppure seleziona i file sullo scaffale e fai clic sul preset. Sposta e Cestino accettano solo file originali. Lo spostamento nel cestino richiede conferma. I riferimenti sullo scaffale vengono rimossi dopo uno spostamento riuscito. Le immagini vengono ridotte proporzionalmente al lato più lungo scelto, le immagini piccole mantengono le dimensioni e il risultato viene salvato in PNG. L’audio viene convertito nel formato scelto, M4A per impostazione predefinita. Trasferimento sulla rete locale apre la finestra di condivisione. Premi Avvia condivisione per creare il link. I file di destinazione esistenti vengono conservati e i nuovi nomi vengono numerati. Conversione e ridimensionamento delle immagini richiedono libvips in Componenti delle dipendenze. La conversione audio richiede FFmpeg e ffprobe."
        ],
        "shortcuts": "Trascina con il puntatore. Il gesto di scuotimento si imposta separatamente; nessuna scorciatoia fissa richiesta.",
        "permissions": "Selettore file e segnalibri sicuri permettono l’accesso ai file scelti. Le catture richiedono Registrazione schermo.",
        "output": "I riferimenti dello scaffale e le istantanee conservate restano memorizzati localmente. I preset salvano i risultati nella destinazione scelta. Sposta cambia la posizione del file originale e Cestino vi sposta gli originali. Gli ZIP del menu contestuale e i risultati riusciti degli strumenti per immagini tornano sullo scaffale. I media importati vengono aggiunti alla libreria del progetto di registrazione."
      },
      "weather": {
        "title": "Visualizzare il meteo più completo disponibile",
        "summary": "Controlla il meteo della posizione attuale o dei luoghi salvati e completa i dati mancanti.",
        "entry": "Isola → Agenda; Impostazioni → Meteo.",
        "steps": [
          "Attiva Meteo in Impostazioni → Funzionalità; cerca e salva altri luoghi nelle impostazioni meteo.",
          "Apri Agenda o aggiorna il meteo. Se mancano informazioni, altre fonti completano il risultato più dettagliato.",
          "Se le fonti aggiuntive non sono disponibili, mantieni le informazioni ottenute e nascondi le misure mancanti.",
          "Controlla le fonti utilizzate nei link sotto l’elenco meteo; le allerte ufficiali vengono recuperate separatamente."
        ],
        "shortcuts": "Usa il pulsante di aggiornamento in Agenda; non è prevista una scorciatoia globale fissa.",
        "permissions": "La posizione attuale richiede accesso alla localizzazione; i luoghi aggiunti manualmente no. Meteo e allerte usano la rete.",
        "output": "Il meteo resta in memoria e i luoghi salvati rimangono sul dispositivo. I dati parziali sono visibili se non possono essere completati; le previsioni più vecchie di un’ora vengono nascoste."
      },
      "meeting": {
        "title": "Partecipa a una riunione e conserva note",
        "summary": "Collega una riunione del calendario a una nota di contesto.",
        "entry": "Isola → Agenda; abilita calendario e note di contesto nelle Impostazioni.",
        "steps": [
          "Crea o apri un evento con link riunione supportato e inizio/fine validi.",
          "Premi Partecipa; il conto alla rovescia compare 10 minuti prima.",
          "Crea, salva o collega una nota dall’evento e riaprila da agenda o vassoio."
        ],
        "shortcuts": "Partecipa e note sono pulsanti. Per altri luoghi, tieni premuto il tasto impostato e scuoti; il valore predefinito è Command.",
        "permissions": "Accesso al calendario necessario. Le note di finestra possono richiedere Accessibilità; le catture allegate richiedono Registrazione schermo.",
        "output": "Note di riunione nei dati locali del vassoio. Note rapide è una funzione separata basata su Note di Apple."
      },
      "ai": {
        "title": "Collega l’IA e controlla le quote",
        "summary": "Segui attività, uso registrato e quote del conto.",
        "entry": "Impostazioni → IA; isola → Monitor IA.",
        "steps": [
          "Impostazioni → AI → Monitoraggio di attività e utilizzo mostra solo gli agenti rilevati e legge i loro percorsi locali esistenti. Ogni interruttore controlla la raccolta di attività e token del provider; le quote degli account si configurano separatamente. Disattivare il monitoraggio AI interrompe il suo lavoro in background.",
          "Gli interruttori delle quote restano utilizzabili anche senza credenziali. Lo stato del provider indica se occorre accedere o usare un account collegato per la fatturazione. Installa l’app o la CLI prima di attivare il monitoraggio. Salva i Cookie del sito prima di attivare la quota corrispondente. Monitoraggio e visualizzazione di Gemini e Claude/GPT in Antigravity restano separati. Per Gemini App, salva il Cookie di gemini.google.com/usage di qualsiasi account Google da monitorare; Gemini CLI è indipendente. Delta e Zed condividono il budget per i modelli ospitati. In “Zed / Delta”, salva il Cookie di dashboard.zed.dev per lo stesso account che usi in Delta. Il nuovo Cookie sostituisce quello precedente e determina quale account viene monitorato per Zed e Delta. Anche con il monitoraggio delle quote disattivato, Impostazioni mostra lo stato di accesso rilevato. GPT e Codex usano il proxy di Impostazioni → Rete se è attivo. Cursor appare come Grok Build e conserva le impostazioni esistenti. Installa o aggiorna Antigravity CLI (agy) separatamente da Gemini CLI. Consulta le quote di agy in Antigravity. Copilot CLI e Qoder possono usare le sessioni locali. Fai clic sull’icona della chiave per autorizzare l’accesso all’account o alla regione selezionata. Antigravity.app ha la priorità su Gemini.app quando entrambe sono in esecuzione, ripiegando su Gemini.app o sulla CLI agy solo se Antigravity.app non è disponibile. Le quote mensili di terze parti di Google AI Ultra connesse appaiono separatamente come OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini e fx · Gemini (icona chiave per autorizzare il portachiavi di fx); Amp · Gemini non dispone di un endpoint locale verificato. Le conversazioni attive di Antigravity (conversation_summaries.db, con raggruppamento dei subagenti attivi) e le sessioni OpenCode v2 (session_v2) vengono monitorate direttamente dai database SQLite locali in sola lettura.",
          "Controlla rilevamento, ripristino e avvisi; visualizza la cronologia o esporta .xlsx. Nella stessa riga di Qoder puoi selezionare separatamente “Internazionale” e “Cina”. Titolo, campo di inserimento e azioni di ogni credenziale web restano sulla stessa riga. Durante lo scorrimento, le righe espanse si riducono leggermente sul bordo superiore e si ingrandiscono su quello inferiore. “Riduci movimento” disattiva questo effetto.",
          "Il monitoraggio dell’IA mostra i bot di Rakazo Desktop in esecuzione. Zisla importa in Pi la cronologia dei token dell’installazione nativa anche quando l’app desktop è chiusa. Grok Build importa i turni completati da ~/.grok/sessions. Date e modelli originali vengono conservati, senza duplicare l’uso nelle scansioni successive.",
          "Le schede di stato inviate con zislactl compaiono direttamente nella schermata Home dell’isola, con un’azione rapida facoltativa. Usa card-update per aggiornare la scheda con lo stesso ID, card-list per elencare le schede attive e card-remove per rimuovere una scheda. Ogni scheda rimane visibile fino alla scadenza o alla rimozione.",
          "In Impostazioni → AI → CLI e Skills, attiva, se necessario, gli aggiornamenti automatici per i CLI installati che supportano il controllo delle versioni. In Skills, scegli le destinazioni e “Link simbolico” o “Copia dei file”; usa “Sincronizza Skills Ora” per aggiornare le copie. Aggiornamenti automatici e destinazioni sono disattivati nelle nuove configurazioni. Gli interruttori delle destinazioni di sincronizzazione e degli Skill trovati si trovano alla fine di ogni riga.",
          "Le destinazioni di sincronizzazione Skills coprono la cartella utente predefinita di ogni Agent gestito e restano disattivate per impostazione predefinita. GLM Coding condivide Claude Code (~/.claude/skills). Grok usa ~/.grok/skills; OpenCode usa ~/.config/opencode/skills; Pi usa ~/.pi/agent/skills.",
          "Gli “Avvisi di quota bassa” sono temporanei e si chiudono automaticamente. Per mantenere visibile la quota, attiva “Informazioni permanenti sulla quota” in Impostazioni → AI. L’opzione è disponibile per le isole in posizione personalizzata e per Modalità tacca o Posizione della fotocamera con “Isole fluttuanti in modalità ridotta” attivato. La visualizzazione permanente resta attiva quando terminano le attività AI.",
          "L’opzione «Approvazione e risposta rapida IA nell’isola» (Impostazioni → IA) è disattivata per impostazione predefinita. Se abilitata, le attività IA in attesa (`blocked`) mostrano Consenti, Rifiuta e risposta rapida per accodare risposte strutturate in locale per gli hook di `zislactl`, senza leggere prompt né testi delle risposte. Usa response-poll con --consume per leggere le decisioni in coda, response-wait --id <id> --timeout <1-3600> in un hook e response-clear per ripulire le voci precedenti."
        ],
        "shortcuts": "Usa monitor o Impostazioni, senza scorciatoia globale fissa. zislactl accetta gli argomenti documentati.",
        "permissions": "Il rilevamento locale legge stato strutturato. Le quote contattano il fornitore; modifiche IA facoltative usano il modello o CLI scelto.",
        "output": "Attività/uso: ~/Library/Application Support/zisla/ai-state.sqlite. Quote rilevate dal fornitore, non stimate dai token; dati mancanti restano indisponibili."
      },
      "orbit": {
        "title": "Orbit · Assistenti desktop (nome provvisorio)",
        "summary": "Crea bot con conversazione continua, memoria persistente, avatar immagine/GIF, voce, allegati, attività programmate e controllo automatico del desktop.",
        "entry": "Attiva Orbit in Impostazioni → Plugin (disattivato per impostazione predefinita), poi apri la pagina Orbit nell’Isola dinamica o dalla Tavolozza dei comandi.",
        "steps": [
          "Apri l’editor dei bot. Il file official.json incluso offre profili ufficiali offline con anteprima di origine, avatar e istruzioni prima di salvare.",
          "Aggiungi percorsi relativi o link HTTPS diretti a file .md in ~/Library/Application Support/zisla/Orbit/bots/third-party.json e fai clic su Aggiorna nell’editor. I file .md remoti si caricano solo alla selezione senza reindirizzamenti.",
          "Personalizza nome, istruzioni, «Memoria a lungo termine» e un avatar integrato o immagine/GIF personalizzata. L’avatar si anima al lavoro, dorme se archiviato e rispetta Riduci movimento; la memoria viene inviata a ogni messaggio e aggiornata anche con `update_memory`.",
          "Inserisci “Attività pianificata” e orario, attiva “Ogni giorno” per ripetere ogni giorno e lascia Zisla aperto. Archiviare sospende la pianificazione.",
          "Usa + per “Aggiungi allegato” (immagini, PDF o testo UTF-8), “Istantanea app” (immagine della finestra in primo piano e testo di Accessibilità), “Scegli istantanea” (selettore ad aggancio in stile Glider), avviare “Chat vocale” (invia dopo una pausa) o preparare “Note della riunione” (la trascrizione resta in bozza).",
          "Scegli il modello sotto il campo di testo. Usa il + a sinistra per aggiungere allegati, Istantanea app o Scegli istantanea (selettore ad aggancio in stile Glider), e il microfono accanto a Invia per dettare (⌘D). Scorciatoie predefinite per Istantanea app: premi tre volte U per Luma e tre volte R per Orbit. Puoi registrarle di nuovo nelle impostazioni di Luma o Orbit (un singolo tasto normale si attiva con triplo tocco, un singolo tasto modificatore con doppio tocco e una combinazione di tasti alla pressione; le scorciatoie a tasto singolo richiedono Monitoraggio input e i tasti premuti vengono comunque digitati nell’app in primo piano). Le acquisizioni richiedono Registrazione schermo e il testo di Accessibilità richiede Accessibilità. Il campo si espande da 1 a 5 righe, poi puoi scorrere il testo al suo interno.",
          "Quando serve controllare il desktop, il bot richiama automaticamente `operate_mac` secondo la propria modalità di autorizzazione: Glider se attivo e configurato, oppure Computer Use integrato con il modello del bot se Glider è disattivato.",
          "Modelli e controlli: Luma e Orbit girano interamente su Swift HTTP proprietario e supportano modelli locali e 4 protocolli remoti (Compatibile con OpenAI, OpenAI Responses, Compatibile Anthropic, Compatibile Gemini). L’editor stile Magpie offre rilevamento del protocollo, modello di prova, test per modello, elenco multimodello, icona personalizzata/recuperata, mostra/nascondi chiave API e rilevamento delle finestre di contesto; ogni chat regola ragionamento (o disattivato), contesto e 3 modalità di autorizzazione. In «Gateway locale» scegli CC Switch (15721) o magpie (3425), aggiorna l’elenco o inserisci il modello (senza copiare credenziali)."
        ],
        "shortcuts": "⌘D attiva Dettatura; ⌘N Nuovo bot; ⌘Return invia; Esc interrompe la generazione.",
        "permissions": "La voce richiede microfono e riconoscimento vocale. Istantanea app, Scegli istantanea, Glider e Computer Use integrato (`operate_mac`) richiedono Registrazione schermo e Accessibilità; le scorciatoie a tasto singolo per Istantanea app richiedono inoltre Monitoraggio input. Messaggi, memoria e allegati vengono inviati al modello scelto.",
        "output": "Bot, conversazioni, avatar e memoria sono salvati in locale in SQLite su ~/Library/Application Support/zisla/Orbit/bots.sqlite, separati da Luma/sessions.sqlite. I profili personalizzati si trovano in ~/Library/Application Support/zisla/Orbit/bots/third-party.json. Orbit non ha archivio; Impostazioni → Orbit configura la scorciatoia Istantanea app e eliminare un gruppo riporta i bot in Senza gruppo."
      },
      "media-tools": {
        "title": "Elabora immagini, audio e PDF",
        "summary": "Usa gli strumenti locali indipendenti con esempi.",
        "entry": "Impostazioni → Strumenti immagine / Audio / PDF.",
        "steps": [
          "Aggiungi un’immagine, scegli operazione e opzioni, esegui ed esporta risultato o ZIP.",
          "Seleziona immagini sullo scaffale e scegli il ridimensionamento o la conversione del formato; esegui gli strumenti immagini e i risultati riusciti tornano sullo scaffale.",
          "Installa FFmpeg e ffprobe nei componenti, aggiungi audio, scegli taglio o mixaggio e file o cartella di esportazione. Scorrendo l’elenco delle operazioni, etichette e icone si rimpiccioliscono in alto e si ingrandiscono in basso.",
          "Aggiungi PDF nell’ordine richiesto, esegui e salva. La conversione Office richiede LibreOffice o OpenOffice."
        ],
        "shortcuts": "Pulsanti degli strumenti; nessuna scorciatoia globale fissa.",
        "permissions": "Il selettore dà accesso ai file e alle cartelle scelti. Elaborazione locale; installare componenti scarica file.",
        "output": "Nuovi valori: immagini ~/Downloads/picture, PDF ~/Downloads/pdf, impostabili separatamente. Audio usa la finestra di esportazione."
      },
      "daily-briefing": {
        "title": "Crea un riepilogo giornaliero",
        "summary": "Controlla le statistiche prima di esportare PNG.",
        "entry": "Impostazioni → Riepilogo giornaliero.",
        "steps": [
          "Scegli modello e statistiche.",
          "Apri l’anteprima, verifica dati disponibili e cartella di uscita.",
          "Esporta oggi o attiva l’esportazione giornaliera con orario."
        ],
        "shortcuts": "Pulsanti Anteprima ed Esporta; nessuna scorciatoia fissa.",
        "permissions": "Abilita le relative statistiche. Tempo di utilizzo può richiedere Accesso completo al disco; quote consultano il fornitore.",
        "output": "PNG nella cartella del riepilogo; nuovo valore ~/Downloads/daily. Dati assenti non sono zero misurato."
      },
      "desktop": {
        "title": "Visualizza finestre e annota il contesto",
        "summary": "Passa a una finestra e lascia una nota per quel luogo.",
        "entry": "Impostazioni → Anteprime finestre / Note di contesto; Dock, Command+Tab e vassoio.",
        "steps": [
          "Abilita anteprime e permessi, passa sul Dock o usa Command+Tab e scegli la scheda.",
          "Su una pagina, finestra o scrivania di esempio, tieni il tasto configurato e scuoti; scrivi e salva.",
          "Torna al luogo o apri dal vassoio; puoi aggiungere promemoria ricorrenti o una cattura della finestra."
        ],
        "shortcuts": "Command+Tab cambia app. Note: Command tenuto per impostazione predefinita, modificabile nelle Impostazioni.",
        "permissions": "Anteprime: Accessibilità e Registrazione schermo. Rilevare finestre usa Accessibilità; catture allegate Registrazione schermo.",
        "output": "Note e catture nei dati locali del vassoio sotto ~/Library/Application Support/zisla."
      },
      "timed-idle-sleep": {
        "title": "Mac e schermo attivi a tempo",
        "summary": "Mantieni acceso lo schermo e impedisci lo stop per inattività o con il coperchio chiuso per il tempo che scegli.",
        "entry": "Impostazioni → Funzioni → Strumenti e monitoraggio",
        "steps": [
          "Attiva «Strumenti» per usare «Mac e schermo attivi a tempo»; non esiste un interruttore separato.",
          "Apri Strumenti e fai clic su «Mac e schermo attivi a tempo». Imposta la durata e fai clic su «Avvia». La durata predefinita è di 30 minuti.",
          "Controlla il tempo rimanente in Strumenti. Il timer mantiene acceso lo schermo e impedisce lo stop per inattività o con il coperchio chiuso anche se disattivi «Mantieni Display Attivo». Fai clic su × per terminare prima oppure attendi la scadenza."
        ],
        "shortcuts": "Premi Invio in un campo della durata per avviare il timer.",
        "permissions": "Concedi l’autorizzazione di amministratore se richiesta. Lo schermo integrato può spegnersi quando il coperchio è chiuso.",
        "output": "Il timer ripristina l’impostazione di stop che ha modificato quando scade, quando lo annulli, quando disattivi la funzione o quando esci da zisla, se «Mantieni Display Attivo» è disattivato. Le altre richieste di alimentazione restano attive mentre l’app è aperta. «Mantieni Display Attivo» può lasciare disabilitata l’impostazione di stop del sistema dopo l’uscita."
      },
      "desktop-pins": {
        "title": "Elementi fissati sulla Scrivania",
        "summary": "Tieni sulla Scrivania gli elementi del ripiano, degli appunti, delle note rapide e del calendario.",
        "entry": "Impostazioni → Funzioni → Finestra → Elementi fissati sulla Scrivania",
        "steps": [
          "Fai clic con il tasto destro su un elemento in «Ripiano», «Cronologia degli appunti», «Note Rapide» o «Eventi Calendario» e scegli «Fissa sulla Scrivania».",
          "Trascina la scheda dall’intestazione. Trascina la maniglia nell’angolo in basso a destra o un bordo della scheda per ridimensionarla. Le immagini mantengono le proporzioni originali. Trascina l’anteprima di un file fissato nel Finder o in un’altra app. Seleziona il testo nella scheda e premi Command+C per copiarlo. Fai clic su una scheda per metterla in evidenza. Fai clic su un punto vuoto della scrivania per mettere in evidenza tutte le schede. Se la trasparenza è attiva, tornando alla finestra di un’app le schede usano Liquid Glass su macOS 26 o versioni successive e vetro satinato sulle versioni precedenti. Le anteprime compatte mostrano l’inizio e la fine del testo. Fai clic sulla scheda e scorri al suo interno per leggere tutto il testo. Scegli «Modifica» per modificare il contenuto completo.",
          "Scegli «Sempre in primo piano» per tenere la scheda davanti alle finestre delle app. Scegli «Non tenere più in alto» per riportarla sulla Scrivania. Scegli «Chiudi» per rimuovere una scheda. Disattiva «Elementi fissati sulla Scrivania» per nasconderle tutte e riattiva l’opzione per ripristinarle."
        ],
        "shortcuts": "Durante la modifica del testo in una scheda, premi Comando+S o Comando+Invio per salvare o Esc per annullare. Copia con Command+C e incolla con Command+V. Annulla con Command+Z e ripristina con Command+Shift+Z. Premi Command+W per chiudere la scheda.",
        "permissions": "Usa le autorizzazioni già concesse a Note, Calendario e Promemoria.",
        "output": "Salvare le modifiche a una scheda degli appunti aggiorna la scheda e aggiunge una nuova voce alla cronologia. Il testo del ripiano, le note e gli elementi del calendario vengono salvati nell’originale. Immagini, video e altri file sono di sola lettura."
      },
      "playback": {
        "title": "Scegli la riproduzione e i volumi delle app",
        "summary": "Seleziona uscita e regola le app in riproduzione.",
        "entry": "Area media → Uscita; Impostazioni → Sorgente media; isola → Mixer.",
        "steps": [
          "Riproduci audio di esempio e scegli un’uscita disponibile.",
          "Scegli sorgente automatica o lettore preferito, imposta l’intervallo di salto (5, 10, 15, 30, 60 s o disattivato; 15 s per impostazione predefinita) e prova i pulsanti di riproduzione e salto.",
          "Su macOS 14.4+, apri il mixer, consenti Registrazione audio di sistema e regola o silenzia un’app."
        ],
        "shortcuts": "Pulsanti e cursori; nessuna scorciatoia fissa.",
        "permissions": "Mixer: macOS 14.4+ e Registrazione audio di sistema. Dispositivi secondo le connessioni; Bluetooth può richiedere permesso.",
        "output": "L’uscita è la scelta del sistema. Volumi per app salvati localmente; nessun file esportato."
      },
      "system-av": {
        "title": "Controlli audio e video di sistema",
        "summary": "Regola fianco a fianco il volume di uscita e la luminosità nel mixer dell’isola oppure disattiva il microfono predefinito. Gli avvisi di utilizzo di fotocamera e microfono appaiono nell’isola compressa. Quando un’altra app usa il microfono mentre è disattivato, l’isola mostra brevemente lo stato di microfono disattivato. Ogni app mostra icona, nome, cursore del volume e pulsante di silenziamento su una riga. I monitor esterni mostrano il volume a sinistra e la luminosità a destra sulla stessa riga.",
        "entry": "Impostazioni → Impostazioni audio e video di sistema",
        "steps": [
          "Gli interruttori sono attivi per impostazione predefinita. Usa «Impostazioni → Funzioni → Mixer del volume delle app» per attivare o disattivare l’intera funzione. Gestisci ogni controllo in questa pagina, incluso il volume delle app.",
          "Abilita DDC/CI nel menu dello schermo esterno. Il mixer mostra solo i controlli di luminosità e volume degli altoparlanti supportati dallo schermo e dal collegamento.",
          "In «Stile di visualizzazione» scegli «Chiuso» o «Espansione compatta» per l’indicatore di volume e luminosità. La retroilluminazione della tastiera e il blocco maiuscole hanno interruttori separati. Se l’indicatore nell’isola non è disponibile, macOS gestisce i tasti. La regolazione della retroilluminazione della tastiera ne mostra la luminosità nell’isola. La tastiera deve consentire la lettura del livello. Premendo Caps Lock, l’isola mostra lo stato attivo o disattivo. Gli indicatori di volume e luminosità seguono la priorità «Suggerimento temporaneo». Sostituiscono temporaneamente i contenuti chiusi con priorità inferiore sullo schermo interessato e li ripristinano al termine. Sono supportate la Modalità tacca e la Modalità Dynamic Island."
        ],
        "shortcuts": "Premi Control–Option–Command–X per disattivare o riattivare il microfono. Puoi registrare una nuova scorciatoia nella stessa sezione. Le scorciatoie salvate vengono mantenute.",
        "permissions": "Per sostituire l’indicatore di volume e luminosità servono Monitoraggio input e Accessibilità. Gli indicatori della tastiera richiedono Monitoraggio input. Il mixer delle app usa Registrazione audio di sistema. Controlla i permessi e apri Impostazioni di Sistema da Impostazioni → Permessi.",
        "output": "Gli avvisi leggono solo lo stato di attività. Un microfono rosso barrato conferma che l’ingresso predefinito è disattivato. Con il mixer aperto e il controllo di silenziamento del microfono attivo, il permesso microfono già concesso abilita un indicatore orizzontale che si illumina con il volume della voce e mantiene grigie le tacche non raggiunte. L’acquisizione termina chiudendo la pagina, disattivando il controllo, silenziando il microfono, bloccando lo schermo o revocando il permesso. L’audio non viene salvato. L’indicatore riempie la larghezza disponibile della riga con tacche sottili. Usa l’icona del microfono per disattivarlo o riattivarlo. L’avviso di utilizzo del microfono mostra un’icona bianca a sinistra e solo “In uso” a destra, senza pulsante di chiusura. Brevi interruzioni dello stato di attività non ripetono l’avviso. Quando l’isola è espansa, la conferma di disattivazione o riattivazione del microfono appare al suo interno. L’indicatore del microfono mostra lo stato dell’ingresso: spento quando è silenziato e acceso quando viene riattivato."
      }
    },
    "workflowsTitle": "Brevi dimostrazioni",
    "workflows": {
      "copy-next": {
        "title": "Trova, copia e riutilizza",
        "steps": [
          "Cerca la parola di esempio “brew” nella cronologia.",
          "Copia l’elemento corrispondente.",
          "Incolla nell’app di destinazione. Il filmato mostra ricerca e copia; le nuove copie hanno azioni rapide separate."
        ]
      },
      "drop-output": {
        "title": "Deposita un file e prepara l’uscita",
        "steps": [
          "Trascina un’immagine di esempio da Finder al vassoio superiore.",
          "Apri il vassoio e seleziona l’immagine.",
          "Trascina alla destinazione o salva una cattura in PNG. Il filmato mostra l’inserimento nel vassoio."
        ]
      },
      "meeting-note": {
        "title": "Dalla riunione alla nota",
        "steps": [
          "Apri la riunione con il link di partecipazione.",
          "Scegli Nuova nota o Collega nota esistente.",
          "Salva e riapri da evento o vassoio. Il filmato mostra creazione e collegamento."
        ]
      }
    },
    "excerptLabel": "Riproduci estratto",
    "guideLinkLabel": "Leggi la guida",
    "videoNotice": "Estratti della presentazione esistente con dati dimostrativi. I sottotitoli del video sono in inglese; i passaggi seguono la tua lingua. Il video completo di 2:40 e i crediti musicali sono sotto.",
    "preferencesTitle": "Preferenze utili",
    "preferences": [
      "In Impostazioni → Notifiche e benessere, attiva «Mostra l’isola quando è inattiva» per vedere un’isola con il materiale scelto per lo stato compresso in modalità tacca o nella posizione della fotocamera quando non ci sono attività. Disattiva l’opzione per nasconderla quando è inattiva. Le isole in posizione personalizzata restano visibili. Se gli schermi usano modalità diverse, l’impostazione indica quelli interessati.",
      "In Impostazioni → Pet puoi vedere in anteprima gli animali integrati e importati. «Animale fisso» mantiene lo stesso animale. «Rotazione casuale» include tutti gli animali per impostazione predefinita. Limita la scelta in «Animali per il sorteggio». Il sorteggio avviene a mezzanotte, ora locale. In «Intervallo di cambio», seleziona «Personalizzato» per impostare una durata da 1 secondo a 99:59:59. Il valore iniziale è di 1 ora. Controlla l’anteprima del primo fotogramma prima di importare un animale. Gli animali restano visibili in una griglia di 6 colonne, con quelli importati per primi e scorrimento verticale in un’area alta 300 punti. Importa gli animali dalla parte superiore di quest’area e rimuovi quelli importati dalle loro schede. Le schede selezionate usano la stessa superficie neutra Liquid Glass delle impostazioni di aspetto. La barra di scorrimento interna resta visibile e i bordi superiore e inferiore usano gli stessi effetti di dissolvenza e ridimensionamento della pagina delle impostazioni. Nella rotazione casuale, Intervallo di cambio si trova subito sotto Modalità animale, seguito dalla scelta del lato. Nella rotazione casuale, Seleziona Tutto diventa Deseleziona Tutto quando sono selezionati tutti gli animali. Svuotare la selezione nasconde l’animale finché non ne selezioni di nuovo uno.",
      "Attiva lo scuotimento durante il trascinamento per mostrare il vassoio. Le note di contesto usano un proprio tasto da tenere premuto.",
      "Scegli l’uscita audio nell’area multimediale e sorgente automatica o lettore preferito nelle impostazioni. Questo non assegna dispositivi distinti alle app.",
      "Suoni e statistiche tastiera sono indipendenti e usano Monitoraggio input. Il mixer richiede macOS 14.4+ e Registrazione audio di sistema.",
      "Il riepilogo giornaliero offre 8 modelli, anteprima ed esportazione PNG manuale o giornaliera con cartella indipendente.",
      "In Impostazioni → Informazioni di sistema, attiva “Separato”, “Combinato” (due righe) o entrambi. “Icona di stato combinata” riunisce batteria, Wi-Fi e una metrica in tempo reale; un clic apre il monitoraggio del sistema. Anche le isole in posizione personalizzata possono mostrare queste icone.",
      "In Impostazioni → Rete, attiva un proxy http, https, socks5 o socks5h per comandi e controlli degli aggiornamenti dei CLI IA, gestione delle dipendenze e degli strumenti consigliati, e download multimediali. Lo stato della connessione verifica host e porta del proxy. Se attivo, questo proxy viene usato anche per le richieste di quota GPT e Codex.",
      "Quando apri le impostazioni, compare una barra di scorrimento sottile se il contenuto della barra laterale supera l’area visibile. Rimane nascosta quando tutto il contenuto rientra nell’area. Scegli Esci in fondo alla barra laterale delle impostazioni. Le statistiche di digitazione e le attività del riepilogo giornaliero in attesa vengono salvate prima della chiusura. Se il salvataggio non riesce, l’app resta aperta per consentire un nuovo tentativo.",
      "Il monitoraggio delle attività IA rilascia la memoria temporanea dopo ogni esecuzione di un rilevatore, anche in caso di errore. Disattivare l’animazione del coperchio interrompe il polling del sensore; rilevamento multimediale e mixer condividono il monitoraggio della riproduzione. Le batterie degli accessori, il catalogo delle app e i calendari si aggiornano ogni 180 secondi con orari sfalsati. I promemoria seguono l’intervallo scelto, 45 minuti per impostazione predefinita, e reagiscono a riattivazione e blocco.",
      "La pulizia ignora gli elementi di cui è confermata l’assenza e ritenta una volta gli spostamenti interrotti nel Cestino dopo i controlli di sicurezza. Gli errori di accesso restano visibili.",
      "La pulizia esclude elementi protetti dalla cancellazione, file di comunicazione come socket e cartelle inaccessibili di altri account. L’accesso completo al disco non elimina queste restrizioni. Le cartelle protette non vengono svuotate ricorsivamente; gli errori di accesso reali restano visibili.",
      "Se la pulizia incontra un errore di accesso, controlla lo stato attuale dell’accesso completo al disco prima di mostrare l’assistente di autorizzazione. Un’autorizzazione già concessa non genera un’altra richiesta; gli errori dei file restano visibili nei risultati.",
      "All’uscita vengono salvate le statistiche di digitazione e le attività del riepilogo giornaliero senza attendere un arresto hardware bloccato del mixer. Disattivare il mixaggio mentre zisla resta aperto ripristina comunque la riproduzione prima del termine dell’operazione.",
      "Fai doppio clic sul contenuto di un elemento della cronologia degli appunti per copiarlo; sulla riga appare brevemente un segno di spunta. Un trackpad Force Touch può anche offrire un leggero feedback aptico. Aggiungere o rimuovere un preferito mostra una breve conferma in alto, anche quando scompare l’ultimo preferito. Le note rapide usano la stessa selezione in vetro mobile della barra laterale delle impostazioni. I pulsanti di azione piatti mostrano uno sfondo e si riducono alla pressione; le percentuali del mixer non silenziate hanno un testo più contrastato. I filtri degli appunti sono centrati nella barra del titolo. In modalità Liquid Glass, il trascinamento mostra la stessa rifrazione cromatica delle impostazioni. La pagina appare quando l’isola si espande e i cambi di modulo mantengono lo scorrimento e la dissolvenza. Nel pannello della batteria, una lieve onda di colore indica la direzione del flusso di energia. Con «Riduci movimento», il flusso resta fermo mentre i valori si aggiornano e i pulsanti mantengono lo sfondo di pressione senza cambiare dimensione. Se la ricerca del nome del luogo non riesce dopo la localizzazione, il meteo conserva le coordinate; annullare interrompe comunque la richiesta."
    ]
  },
  download: {
    eyebrow: 'PRONTO QUANDO LO SEI TU',
    title: 'Scarica zisla',
    copy:
      'Per Mac con Apple Silicon. Versioni, altre architetture e checksum sono nella pagina delle release. Dopo l’installazione, Sparkle verifica prima la firma e poi scarica, installa e riavvia manualmente o automaticamente in base alle impostazioni, e gli aggiornamenti conservano i permessi già concessi. Impostazioni → Feedback e aggiornamenti riunisce segnalazioni, collegamenti a GitHub e Gitee, criteri di aggiornamento, informazioni sulla versione e azioni di aggiornamento. La cronologia delle note in questa pagina mostra 3 versioni per pagina e il testo segue la lingua scelta tra tutte le 17 lingue. Al termine di un aggiornamento compare solo un breve avviso; apri questa pagina per leggere le note, la cui finestra non si apre più automaticamente all’avvio. Fai clic su × per annullare il download. Quando l’aggiornamento è pronto, scegli «Riavvia per completare l’aggiornamento». Scegli «Controlla Aggiornamenti» nel controllo compatto di questa pagina, poi «Scarica l\'aggiornamento» se è disponibile una nuova versione; la ricerca, l’avanzamento del download e il riavvio restano qui, senza finestre di aggiornamento separate.',
    primaryCta: 'Scarica',
    primaryCtaAriaLabel: 'Scarica zisla',
    releaseCta: 'Vedi release',
    releaseCtaAriaLabel: 'Vedi i dettagli della release su GitHub',
    brewMono: 'HOMEBREW / UN COMANDO',
    brewNote: 'Sparkle aggiorna zisla da sé, quindi brew upgrade sostituisce l\'app solo se la copia installata è davvero più vecchia di quella nel tap: da Homebrew 5.1.6 viene letta la versione contenuta nell\'app. Indicare il cask, come in brew upgrade --cask zisla, si basa invece sui registri di installazione di Homebrew e dopo un aggiornamento Sparkle può riportarti alla versione del tap. Il tap distribuisce solo versioni stabili. È un tap di terze parti e l\'app non è notarizzata, quindi al primo avvio serve «Apri comunque» in Impostazioni di Sistema → Privacy e sicurezza.',
    copyBrewCommandAriaLabel: 'Copia il comando di installazione Homebrew',
    notes: {
      system: { term: 'Sistema', value: 'macOS 14 o successivo · Configurazione supportata: Mac con Apple Silicon' },
      install: { term: 'Installazione', value: 'Monta il DMG e trascinalo in Applicazioni' },
      package: { term: 'Pacchetto', value: 'Apple Silicon (arm64) · DMG' },
      architectures: { term: 'Altre architetture', value: 'Pagina delle release' },
      mirror: { term: 'Mirror', value: 'Gitee Releases' },
    },
  },
  changelog: {
    releaseNotes: {
      'v0.1.28': [
        "Apri dalla barra di acquisizione un teleprompter sempre in primo piano. Spostalo o ridimensionalo, regola velocità, dimensione del testo, interlinea e opacità, oppure specchia il testo. La registrazione del teleprompter è disattivata per impostazione predefinita.",
        "L’oscuramento intelligente rileva su questo Mac i tipi di testo sensibile selezionati e li copre con sfocatura o mosaico regolabile. Controlla i segni prima di condividere la schermata.",
        "La Dynamic Island mostra il prossimo elemento da incollare e quanti ne restano. La cronologia degli appunti usa barre sovrapposte, torna all’inizio dopo un cambio di pagina e anima l’eliminazione di una voce.",
        "Monitora le quote Delta tramite il budget condiviso con Zed. Salva il Cookie dell’account dashboard.zed.dev in Zed / Delta; sostituirlo cambia l’account monitorato per entrambe le app.",
        "I selettori usano controlli Liquid Glass compatti e trascinabili. La copia mostra una spunta e un feedback aptico sui trackpad compatibili; i preferiti mostrano una conferma. La selezione delle note sposta l’effetto vetro, mentre pulsanti e flusso di energia rispettano Riduci movimento.",
        "Gli strumenti immagine e audio animano l’operazione selezionata. Ingrandisci i confronti tra immagini per esaminare i dettagli e scorri le operazioni audio senza tagliare l’ultima voce.",
        "Le voci temporanee degli appunti hanno un nome più chiaro e vengono conservate le copie Unicode con byte diversi. I titoli delle note rapide selezionate restano bianchi. Shelf corregge arresti anomali e cartelle duplicate dopo il ricaricamento dei segnalibri.",
        "Le esportazioni delle registrazioni terminano alla fine del contenuto e rispettano l’annullamento. I download conservano i file durante il multiplexing. Migliora la gestione dei tempi multimediali, del ripiego della posizione meteo e della diagnostica tradotta.",
        "Il monitoraggio inattivo, la cache delle icone e gli aggiornamenti dei conto alla rovescia riducono il lavoro in background. I riepiloghi giornalieri mantengono il tempo di utilizzo annidato; le statistiche di digitazione e i file parziali delle sessioni IA mantengono i tentativi successivi.",
        "Il sito sospende le particelle fuori schermo e rispetta Riduci movimento. La navigazione della guida segue la sezione visibile e l’introduzione in pausa viene ridisegnata dopo il ridimensionamento.",
      ],
      'v0.1.27': [
        'Premi ⇧⌘S per cercare moduli, impostazioni e strumenti. La palette dei comandi può anche avviare le azioni di Comandi Rapidi e inviare domande a una CLI di IA configurata.',
        'Condividi i file del ripiano sulla stessa rete con un codice QR o un link valido da 1 a 60 minuti. Trascinali su un preset per spostarli, comprimerli o convertirli.',
        'Incolla testo, immagini e file nell’ordine di copia, inclusi i duplicati. Le azioni rapide cercano le parole copiate nelle note rapide e nella cronologia degli appunti.',
        'Scegli il materiale dell’isola chiusa per ogni schermo. Accanto alla tacca o alla fotocamera puoi nascondere l’isola inattiva o mostrare download e quote ai lati. Lo stile scheumorfico include un timer meccanico.',
        'Riprendi la modifica di una schermata salvata o allinea la selezione a un’immagine fissata. Usa frecce a spessore variabile o Control+C con rettangolo ed evidenziatore per seguire più righe. Il contagocce mostra la scorciatoia di copia.',
        'Ripeti una filigrana di testo o immagine su foto e PDF. I collegamenti interni dei PDF mantengono la destinazione. Puoi includere l’isola nelle registrazioni dello schermo o di un’area.',
        'Regola volume e luminosità o disattiva il microfono predefinito nel mixer. Impedisci lo stop del Mac per un periodo stabilito. Il lettore mostra tutti gli artisti e il testo sincronizzato.',
        'Installa plugin locali da cartelle o ZIP. Pubblica schede di stato con azioni nella Home tramite zislactl. Sincronizza le Skills con tutti gli agenti gestiti.',
        'Scegli se tenere sempre visibili le quote. Il monitor IA recupera i consumi di Rakazo e Grok Build e lascia più spazio alle attività.',
        'Al primo avvio il cielo cambia dal mattino alla notte. I promemoria variano con l’ora. Consulta la cronologia multilingue delle versioni e ricevi un breve avviso dopo l’aggiornamento.',
        'L’isola si apre e si chiude in modo più fluido. Diminuiscono i controlli in background e l’uso di memoria. Gli sviluppatori possono registrare le metriche di CPU, memoria, disco, rete e thread in JSONL.',
      ],
      'v0.1.26': [
        'Fissa sulla scrivania gli elementi dello scaffale, della cronologia degli appunti, delle note rapide o del calendario. Sposta le schede, ridimensionale, modifica il testo supportato o tieni una scheda sopra le finestre.',
        'Cerca le immagini degli appunti usando il testo riconosciuto sul Mac. Comprimi gli elementi selezionati sullo scaffale in un file ZIP, ridimensiona o converti le immagini, oppure invia i contenuti multimediali allo studio di registrazione.',
        'Scegli modalità e posizione dell’isola per ogni schermo oppure nascondila su uno schermo. Usa Comando+Freccia sinistra o Comando+Freccia destra per scorrere i moduli visibili. Se Riduci movimento è disattivato, il cambio usa una dissolvenza. Nelle note rapide, Comando+Freccia su passa dalla prima nota all’ultima, mentre Comando+Freccia giù passa dall’ultima alla prima.',
        'Usa più conti alla rovescia con nome insieme a Pomodoro. Sospendi, riprendi o annulla ognuno separatamente. Nell’isola ridotta il sole indica lo schermo sempre acceso e il portatile indica il blocco dello stop per inattività.',
        'Guarda l’anteprima dei compagni e scegline uno fisso o un gruppo da cui estrarre a caso a mezzanotte locale o a intervalli personalizzati.',
        'Controlla separatamente le quote Gemini e Claude/GPT di Antigravity. I limiti della chat di Gemini App sono distinti da quelli di Gemini CLI. La cronologia dei token recupera l’uso da Antigravity, dai log locali di Gemini CLI e dalle sessioni Codex archiviate.',
        'Le azioni rapide aggiungono Ricerca Yuanbao. Le nuove configurazioni usano Ricerca Yuanbao se la regione di macOS è la Cina continentale e Google altrove. Gli aggiornamenti mantengono il motore di ricerca salvato.',
        'Il meteo completa i dati mancanti da altre fonti e mostra l’ora accanto al pulsante di aggiornamento. Mail resta utilizzabile durante gli aggiornamenti in background. L’isola resta reattiva quando metti in pausa QQ Music.',
        'Le schede dei download ignorano gli eventi scaduti e i file temporanei di sistema. L’isola si apre nello spazio attivo a schermo intero. La pulizia del disco trova altri backup di attività degli agenti e duplicati nascosti. Le statistiche di digitazione eseguono meno operazioni per ogni pressione.',
        'Il sito aggiunge guide passo passo in tutte e 17 le lingue e un video di presentazione aggiornato di due minuti.',
      ],
      'v0.1.25': [
        'Avvia la pulizia dei file inutili dalle utilità con le impostazioni esistenti. Avanzamento e risultati appaiono nell’isola; i messaggi dei risultati IA restano leggibili prima del ritorno delle informazioni sulla pulizia.',
        'Il contenuto delle schermate fissate si ridimensiona insieme alla cornice usando la barra degli strumenti, il trackpad o gli angoli, anche per le immagini HDR.',
        'L’elenco del meteo mostra un solo orario di aggiornamento e raggruppa le fonti senza duplicati.',
        'Le statistiche di digitazione ripristinano la barra di scorrimento verticale e la dashboard rimane nell’area visibile.',
        'Gli strumenti audio si adattano all’area visibile delle impostazioni, con scorrimento separato per l’elenco delle operazioni e il pannello di modifica.',
        'Il mixer del volume delle applicazioni nasconde le sorgenti audio inattive, conserva i controlli di volume e silenziamento salvati e consente di riprovare il rilevamento audio in caso di errore.',
      ],
      'v0.1.24': [
        'La cronologia degli appunti può cercare e raggruppare gli elementi per applicazione di origine. Le Azioni rapide riconoscono i comandi che contengono here-document.',
        'La pulizia del sistema può funzionare in background con avanzamento e risultati nell’isola. La pulizia del disco trova installazioni duplicate e residui degli aggiornamenti delle applicazioni.',
        'Posizioni di salvataggio può ripristinare tutte le cartelle di output predefinite. I gruppi e l’ordine delle pagine delle impostazioni sono riorganizzati.',
        'Registra in HDR sui dispositivi compatibili. Sono ripristinati riconoscimento del testo, traduzione e anteprime HDR delle schermate; l’aggancio alle finestre include la finestra delle impostazioni.',
        'Note rapide supporta la navigazione con Command e i tasti freccia. Il testo incollato mantiene la tipografia nativa del corpo.',
        'Le impostazioni delle quote IA supportano regioni indipendenti. Lo storico giornaliero e i colori della quota rimanente sono coerenti tra schede espanse e avvisi compatti. Annullare un turno Kimi cancella gli errori; l’aggiornamento dell’abbonamento viene annullato prima di leggere le credenziali.',
        'Le anteprime escludono finestre chiuse e duplicate, rispettano l’identità della finestra nel percorso di ripiego e restano nascoste mentre i menu contestuali del Dock sono aperti.',
        'Il monitor multimediale aggiorna le sorgenti obsolete e fa scadere l’attività audio quando cessano i campioni. Il volume delle applicazioni viene conservato; le dissolvenze seguono i tempi dei campioni decodificati. Audio e statistiche della tastiera gestiscono la riproduzione non disponibile e i dati vuoti.',
        'I cambiamenti dei permessi vengono rilevati dopo la concessione dell’accesso, con un assistente al trascinamento delle applicazioni durante la configurazione. Gli errori degli strumenti consigliati restano leggibili.',
      ],
      'v0.1.23': [
        'Gli strumenti immagine aggiungono nove operazioni locali: compressione, conversione tra cinque formati, ridimensionamento e ritaglio, confronto del formato più piccolo, rotazione e specchio, filigrane, mosaico e sfocatura, riconoscimento di testo e tabelle e rimozione dello sfondo. Sono disponibili esportazione in blocco e ZIP e cartelle separate per PDF e immagini.',
        'Gli strumenti audio aggiungono 27 operazioni locali per conversione, montaggio, divisione, unione, mix, estrazione, normalizzazione LUFS, effetti, canali e tag. Servono FFmpeg e ffprobe; scegli il file o la cartella di esportazione.',
        'Il monitoraggio degli account IA aggiunge anelli delle quote rimanenti, orari di ripristino e avvisi di quota bassa nei layout dell’isola, comprese finestre 5h/7d e budget Cursor in USD quando disponibili. I riepiloghi giornalieri possono includere le quote reali e l’ora di rilevazione.',
        'Seleziona una data nelle tendenze IA o nella mappa di calore per vedere token in ingresso, in uscita e totali per fornitore e modello. Consulta, esporta tutta la cronologia in .xlsx o cancellala in Impostazioni. La pagina iniziale raggruppa i lavori IA per app e mostra nell’isola i risultati dell’esportazione dei riepiloghi.',
        'Gli eventi con un link riunione mostrano un conto alla rovescia da 10 minuti prima e un’azione per partecipare con un clic. Crea note di riunione o collega e scollega note contestuali. Mail può segnare tutta la posta in arrivo come letta.',
        'La raccolta aggiunge ricerca, filtri e selezione multipla per copiare, condividere o inviare alle note rapide. Converti immagini in PDF, riconoscine il testo per le note e apri i video selezionati nello studio di registrazione.',
        'Scegli modalità energetiche automatiche per alimentatore e batteria, mantenendo facoltativamente il risparmio energetico al 20% o meno. Carica subito al 100% quando macOS lo consente. Impostazioni offre cronologia di sistema, esportazione .xlsx e cancellazione.',
        'I layout Pomodoro compatti orizzontali e verticali aggiungono avanzamento, pausa, ripresa e azzeramento. Il passaggio del puntatore sui comandi mantiene l’isola chiusa, anche nei layout verticali con più informazioni.',
        'Le schermate lunghe aggiungono lo scorrimento automatico lento della finestra selezionata. La cattura HDR è disponibile sui dispositivi compatibili; l’editor mantiene le impostazioni di rendering ed esportazione delle immagini.',
        'Le azioni rapide possono riparare un’app che non si apre dopo aver verificato integrità, firma e politiche di sicurezza macOS. Riordina le azioni per tipo, usa nuovi esempi, simboli monetari regionali e codici con prefisso. Le ricerche di voli, treni e pacchi hanno priorità.',
        'Impostazioni divide layout di Dynamic Island, riepilogo giornaliero, notifiche e cura e flusso di lavoro in pagine separate. Riordina le priorità compatte e aggiorna facoltativamente ogni giorno i componenti installati. La pulizia delle registrazioni passa a Monitor Sistema e Pulizia mantenendo le trascrizioni.',
        'Gli avanzamenti dei download mostrano i nomi reali dei file di destinazione quando disponibili. Rendering a riposo, scansioni IA, caricamento della cronologia e riproduzione in studio usano meno risorse. Sono stati affinati loghi IA compatti, schede delle quote e animazioni e corretti scorrimento meteo, trascinamenti nella raccolta, scritture Mail e conservazione della cronologia degli appunti.',
        'La home aggiunge una presentazione di 160 secondi avviata al clic e un link al video originale. Il sito resta utilizzabile senza WebGL e le app consigliate includono l’ambiente terminale Zshell.',
      ],
      'v0.1.22': [
        'Lo studio aggiunge levigatura della pelle, luminosità, snellimento di viso e corpo, preset vocali regolabili e monitoraggio opzionale del microfono. Gli effetti si regolano prima di registrare e durante il montaggio.',
        'Le scie fluide del cursore consentono di scegliere il colore. La riproduzione nello studio mostra il montaggio con tracce, effetti e audio.',
        'Impostazioni → Posizione di salvataggio separa download, schermate, registrazioni, azioni rapide e resoconti giornalieri. L’aggiornamento mantiene le posizioni precedenti, poi ogni cartella può essere cambiata indipendentemente.',
        'La pulizia opzionale sposta gli elementi nel Cestino ogni 7, 15 o 30 giorni. Scegli elementi attendibili o tutti quelli gestibili, compresi quelli da verificare; inizialmente è disattivata. La pulizia disco aggiunge cartelle di lavoro IA senza sessioni conservate, proteggendo le sessioni mantenute e le cartelle nuove.',
        'La cronologia degli appunti può eliminare automaticamente voci più vecchie di 7, 15 o 30 giorni mantenendo i preferiti. L’eliminazione automatica è inizialmente disattivata.',
        'Note rapide visualizza gli allegati manoscritti e permette di modificare il testo prima o dopo tramite Note, preservando gli allegati originali.',
        'Il monitor IA nasconde le quote residue, mantiene l’utilizzo giornaliero e migliora lo scorrimento dei grafici e le etichette dei mesi. Le impostazioni batteria sono raggruppate in Stato del sistema.',
        'Quiet.md si aggiunge alle app consigliate per note locali, con installazione e gestione nelle impostazioni.',
        'Bilibili rispetta la parte video selezionata e gestisce più formati di link. La cancellazione del calendario riguarda l’occorrenza ricorrente scelta. Le schermate fissate restano nelle catture successive, con etichette più chiare e indicatori di dimensioni più affidabili.',
      ],
      'v0.1.21': [
        'Il monitoraggio del sistema conserva per impostazione predefinita tutta la cronologia al minuto, esistente e nuova, finché non la cancelli. Restano disponibili i grafici per qualsiasi periodo e l’esportazione .xlsx.',
        'Download, registrazioni e schermate condividono una posizione. Le finestre per salvare le schermate si aprono nella cartella dei download attuale; l’impostazione duplicata della posizione delle registrazioni è stata rimossa.',
        'La posizione degli indicatori di stato e la relativa voce di ricerca compaiono solo per le pillole con posizione personalizzata. La riga è nascosta nei layout con notch o nelle pillole sulla fotocamera quando è disponibile solo la barra dei menu.',
        'Il conto alla rovescia delle azioni rapide usa una barra di avanzamento inferiore nei layout con notch. Le pillole mantengono l’avanzamento lungo tutto il perimetro.',
      ],
      'v0.1.20': [
        'Scegli tra otto modelli e seleziona dati di utilizzo, digitazione, sistema e attività zisla. Controlla l’anteprima ed esporta un PNG manualmente o ogni giorno all’ora scelta. La cronologia Tempo di utilizzo è inclusa se attiva e disponibile; i dati mancanti non sono mostrati come uno zero misurato.',
        'Regola l’intervallo per pause, acqua, movimento e riposo degli occhi. I messaggi seguono l’ora del giorno. Pause naturali, blocco e stop azzerano il conteggio. Completare una sessione o lavorare sulle note può mostrare un breve riscontro. Attiva o disattiva nelle Impostazioni. Salva una nota modificabile per una pagina, una finestra o la scrivania e ritrovala al ritorno. Allega una cattura della finestra, gestisci le note sullo scaffale e imposta promemoria ricorrenti da un’ora a tre giorni, oppure disattivali.',
        'Usa la posizione della fotocamera o scegli un punto sul bordo dello schermo. La posizione personalizzata viene ricordata tra le modalità. I layout compatti orizzontali e verticali adattano la lunghezza a icone, attività IA, download e contenuti multimediali, con un’opzione per mostrare più informazioni. Scegli una forma d’onda o il bagliore della copertina; l’avanzamento compare anche nei layout compatti e fluttuanti.',
        'Scegli dal catalogo ampliato di animali e personaggi oppure importa un’immagine, animazione o video compatibile con un nome personalizzato. Posiziona il compagno ai lati dell’isola ed elimina quelli importati nelle Impostazioni. Animazioni fino a 30 secondi e file fino a 100 MB.',
        'Registra schermo, finestra o area con audio del sistema, microfono e fotocamera opzionali. Modifica video, audio, immagini e testo su più tracce, aggiungi animazioni, zoom e sottotitoli e controlla un’anteprima nitida. Scegli proporzioni originali, 16:9, 9:16, 1:1 o 4:3. Esporta video, GIF, Live Photo o audio; alcuni formati richiedono FFmpeg. Le proposte IA opzionali si controllano prima di applicarle.',
        'Cattura, fissa o unisci schermate a scorrimento con scorciatoie personalizzabili. Evidenzia, estrai aree di immagine, arrotonda gli angoli e conserva le annotazioni all’esportazione. Riconosci e copia il testo, traducilo e copia il risultato oppure esporta tabelle riconosciute in .xlsx. Conserva le catture sullo scaffale. Le impostazioni verificano i conflitti con voce e azioni rapide.',
        'Sono aggiunti il rilevamento delle attività Cursor e l’utilizzo numerico con quote di abbonamento disponibili di Cursor e Muse Code; le lunghe esecuzioni degli strumenti di Cursor restano visibili. Gli IP hanno azioni separate per la ricerca e l’apertura dei link. Le conversioni riconoscono le unità monetarie minori e il catalogo include Emoji 18.0.',
        'Regola volume e silenzia separatamente le app che riproducono audio. Richiede macOS 14.4 o successivo e il permesso di registrazione audio del sistema. Disponibile nelle Impostazioni, fuori dal carosello dei moduli dell’isola. Controlla lo stato in Impostazioni → Permessi, avvia richieste supportate o apri la pagina di sistema corretta. Il benvenuto iniziale usa lo stesso elenco e indica i permessi da configurare manualmente. Totali vocali, durata della dettatura, velocità e tempo risparmiato compaiono anche nel pannello della tastiera. Le nuove configurazioni attivano suoni e statistiche, disattivabili separatamente. Seleziona file durante la composizione per allegarli al messaggio. Leggi le note di versione prima dell’installazione e dopo il riavvio.',
      ],
    },
    eyebrow: 'Registro modifiche',
    title: 'Cosa cambia in ogni release di zisla: nuove funzioni, miglioramenti e correzioni.',
    lede: 'Cosa cambia in ogni release di zisla: nuove funzioni, miglioramenti e correzioni.',
    ariaLabel: 'cronologia delle release di zisla',
    releaseCountLabel: 'release',
    latestLabel: 'ultima',
    shippedLabel: 'pubblicata',
    latestBadge: 'Ultima',
    noteLabel: 'release',
    pagerAriaLabel: 'Pagine del changelog',
    pageLabel: 'Pagina {page}',
    prevPageLabel: 'Precedente',
    nextPageLabel: 'Successiva',
  },
  faq: {
    eyebrow: 'RISPOSTE CHIARE',
    title: 'Domande frequenti.',
    lede: 'Permessi, privacy e compatibilità.',
    items: {
      audience: {
        question: 'Per chi è pensato zisla?',
        answer: 'Per chi usa un Mac e vuole IA, media, file e agenda in un unico posto. Funziona anche sugli schermi senza notch.',
      },
      aiPrivacy: {
        question: 'zisla legge le mie conversazioni IA?',
        answer: 'No. Il monitor IA legge solo lo stato delle attività, mai il testo dei prompt o delle risposte.',
      },
      copyAssistant: {
        question: 'Le azioni rapide aprono o caricano ciò che copio?',
        answer: 'No. Riconoscimento e anteprima restano sul Mac e il passo successivo viene eseguito solo dopo la tua conferma.',
      },
      permissions: {
        question: 'Quali permessi di sistema richiede zisla?',
        answer: '<p>Impostazioni → Permessi riunisce stati, richieste e collegamenti alle Impostazioni di Sistema. Alcuni permessi richiedono configurazione manuale. Scegli tu quali richieste avviare; anche il benvenuto iniziale offre questi controlli.</p><p>Registrazione dello schermo e dell’audio di sistema, microfono e fotocamera servono per catture, registrazioni, mixer e specchio secondo la funzione. La dettatura usa anche riconoscimento vocale. Calendari, Promemoria, Posizione, Bluetooth e Automazione servono alle funzioni associate. Aggiungere una città meteo manualmente non richiede la posizione.</p><p>Le nuove configurazioni attivano suoni della tastiera e statistiche, disattivabili separatamente. Gli eventi globali richiedono monitoraggio input. Le statistiche salvano conteggi, codici dei tasti, orari e nomi delle app, mai il testo digitato. Accessibilità serve a inserimento, gesti, pulizia e controllo finestre.</p><p>L’accesso completo al disco può essere necessario per l’indice locale della posta e la cronologia Tempo di utilizzo dei resoconti giornalieri. Il selettore file concede accesso alla cartella scelta. Disattiva funzioni in zisla o revoca permessi in Impostazioni di Sistema → Privacy e sicurezza.</p>',
      },
      localVoice: {
        question: 'Come uso un modello locale per correggere la trascrizione vocale?',
        answer: `
      <p>Sono supportati Ollama, LM Studio e altri servizi locali compatibili con OpenAI.</p>
      <ol>
        <li>Scarica o carica il modello desiderato nell’app per modelli locali, quindi avvia il servizio.</li>
        <li>Apri Impostazioni → Voce → Modelli Locali, aggiungi e attiva una configurazione, scegli Ollama o LM Studio e inserisci l’URL del servizio. Per altri servizi compatibili con OpenAI, scegli sempre LM Studio. Lascia API Key vuoto se il servizio non richiede autenticazione.</li>
        <li>Seleziona un modello rilevato automaticamente e scegli la relativa configurazione in Modello Organizzazione Vocale → Usa Modello.</li>
      </ol>
      <p>zisla suggerisce un modello Gemma 4 QAT in base al chip e alla memoria RAM totale. Non scarica né carica automaticamente il modello consigliato.</p>
    `.trim(),
      },
      network: {
        question: 'zisla va online?',
        answer: 'Meteo, aggiornamenti firmati, download avviati da te e pulizia vocale remota opzionale usano la rete quando serve. Se mancano i testi sincronizzati, il titolo e l’artista correnti vengono inviati a LRCLIB; se non trova una corrispondenza, l’app consulta anche NetEase Cloud Music, Kuwo Music, Kugou Music e QQ Music per i testi e i crediti completi degli artisti. Il rilevamento dei link è locale. Il modello locale corregge il testo dopo la trascrizione; il riconoscimento vocale Apple può ancora usare la rete, a seconda della lingua e del supporto del sistema. Il monitoraggio attivo delle quote IA consulta anche i servizi dei fornitori selezionati.',
      },
      multiDisplay: {
        question: 'zisla supporta più schermi?',
        answer: 'Sì: più schermi, Spaces e app normali a tutto schermo; l’espansione non ruba mai il focus. Con il browser a tutto schermo, porta il puntatore sull’isola per espanderla nello stesso spazio. Con più schermi collegati, Impostazioni → Generali → Modalità degli schermi permette di scegliere per ciascuno la modalità Dynamic Island (posizione della fotocamera o personalizzata), la modalità notch o di nasconderla. Con un solo schermo questa impostazione è nascosta e si usa l’aspetto globale; ricollegando gli schermi si ripristinano le configurazioni salvate. L’espansione, le azioni rapide, la registrazione e i messaggi temporanei sostituiscono solo l’isola del proprio schermo. Puoi scegliere su quali schermi mostrare le notifiche di attività. Per ogni schermo su cui appare l’isola, scegli separatamente il materiale dello stato compresso: nero, vetro satinato o Liquid Glass. Gli schermi senza una scelta individuale usano il materiale globale.',
      },
      intel: {
        question: 'Posso usarlo su un Mac Intel?',
        answer: 'Può esistere una build per Intel, ma la compatibilità non è garantita. La configurazione supportata oggi è Apple Silicon.',
      },
      storage: {
        question: 'Dove salva i dati zisla?',
        answer: 'I dati locali si trovano in ~/Library/Application Support/zisla/. Le statistiche di digitazione sono separate in ~/Library/Application Support/zisla/typing-stats.sqlite3. Le note rapide usano l’app Note di sistema. Impostazioni → Posizione di salvataggio offre cartelle indipendenti per download, strumenti PDF e immagine, schermate, registrazioni, azioni rapide e riepiloghi giornalieri. L’aggiornamento mantiene le posizioni già scelte; ogni cartella può poi essere modificata separatamente. Ripristina tutte le cartelle di salvataggio predefinite con una sola azione.',
      },
    },
  },
  developers: {
    eyebrow: 'OPEN SOURCE PER IMPOSTAZIONE PREDEFINITA',
    title: 'Risorse per sviluppatori.',
    lede: 'Licenza PolyForm Noncommercial 1.0.0: solo uso non commerciale, così com’è o compilato dal codice sorgente.',
    docs: {
      macos: { title: 'Guida allo sviluppo macOS', description: 'Funzioni, build, test e registrazione CPU/CPI, memoria, rete, disco e thread in JSONL per debug/versione ufficiale' },
      architecture: { title: 'Architettura e prestazioni', description: 'Trigger superiore, finestre e progettazione delle prestazioni' },
      cli: { title: 'Integrazione CLI', description: 'Comandi e campi di zislactl' },
      releasing: { title: 'Firma e rilascio', description: 'Firma, notarizzazione e processo di rilascio' },
      contributing: { title: 'Guida ai contributi', description: 'Ambiente, branch, commit e requisiti delle pull request' },
    },
    quickStartMono: 'AVVIO RAPIDO / CODICE',
    quickStartHeading: 'Eseguilo dal codice o collega le tue attività.',
    copyRunCommandAriaLabel: 'Copia il comando per eseguire dal codice sorgente',
    githubRepoLabel: 'Repository GitHub',
    giteeRepoLabel: 'Repository Gitee',
    checksumLabel: 'SHA-256',
    performancePoints: [
      'Supporta più schermi, Spaces e app normali a tutto schermo; l’espansione non attiva l’app né ruba il focus',
      "Usa uno sfondo opaco quando Riduci trasparenza è attivo",
      'Liquid Glass su macOS 26+, con fallback automatico ai materiali nativi su macOS 14 e 15',
    ],
  },
  film: {
    title: "Video di presentazione",
    videoAriaLabel: "Video di presentazione di zisla",
    openVideoLabel: "Apri il video",
    playbackError: "Impossibile riprodurre il video.",
    musicLabel: "Musica",
    excerptLabel: "Estratto",
  },
  footer: {
    brandHomeAriaLabel: 'Torna alla home di zisla',
    previewChannelLabel: 'Canale Preview',
    tagline: 'Open source, nativo e sotto il tuo controllo.',
  },
  pageLoadError: { message: "Impossibile caricare la pagina. Ricaricala per riprovare.", reloadLabel: "Ricarica" },
  common: {
    copyCommandTitle: 'Copia comando',
    copiedAriaLabel: 'Copiato',
  },
  toast: {
    runCommandCopied: 'Comando di esecuzione copiato',
    zislactlCopied: 'Comando zislactl copiato',
    brewCommandCopied: 'Comando di installazione Homebrew copiato',
  },
});
