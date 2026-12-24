# zisla

**Italiano** | [English](../../../README.md) | [简体中文](../../../README.zh-CN.md) | [Altre lingue](../README.md)

**zisla è uno spazio di lavoro nativo per macOS che compare quando serve e si ritira quando hai finito.** Sposta il puntatore al centro del bordo superiore dello schermo per aprire un unico accesso leggero alle attività AI, ai media, al trasferimento di file, ai download e alle utilità del desktop. Gli schermi senza notch usano la stessa area di stato simulata.

Queste funzioni rispecchiano il codice sorgente attuale e includono implementazioni non ancora pubblicate. Consulta le note della versione installata per verificarne la disponibilità.

L'implementazione attuale richiede **macOS 14+**. Apple Silicon è la configurazione supportata; i pacchetti di rilascio Intel possono funzionare, ma la compatibilità non è garantita.

[Guarda la presentazione completa — 2:40 · 1080p / 60 fps](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

[![Guarda il video di lancio di zisla](../../../web/public/media/zisla-launch-poster.webp)](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

Musica: “Funkorama” di Kevin MacLeod · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) · [Fonte](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474).

## Perché tenerlo nella parte superiore dello schermo

- **Disponibile quando serve, senza sottrarre il focus.** Espandilo dal bordo superiore, fissalo se necessario e continua a lavorare nell'app corrente. «Isole fluttuanti in modalità ridotta» è disattivato per impostazione predefinita e, una volta attivato, mostra avvisi temporanei, quote e avanzamento dei download ai lati del notch o della fotocamera.
- **Un unico posto per le attività in corso.** Consulta riproduzione, attività AI, download, timer, posta, stato del sistema e batteria senza aprire una dashboard completa.
- **Attività AI senza accesso alle conversazioni.** zisla legge solo gli eventi strutturati e i metadati locali necessari a determinare lo stato delle attività. Non legge mai prompt o contenuti delle risposte.
- **Controlli locali.** Moduli, cronologia degli appunti e Azioni rapide hanno interruttori indipendenti; le autorizzazioni vengono richieste solo al primo utilizzo della funzione.

## Cosa può fare

Come lo specchio, il suggeritore si chiude con il pulsante × in alto a destra. Quando si chiude lo specchio o il suggeritore, il contenuto dello strumento scompare gradualmente e quello dell’isola appare. La superficie resta centrata orizzontalmente mentre cambiano larghezza e altezza. Con Riduci movimento attivo, il contenuto cambia subito.

### Continuare il lavoro sul desktop

| Funzione | Comportamento |
| --- | --- |
| In riproduzione | Mostra copertina, titolo, avanzamento, testi e controlli di riproduzione; Core Audio può identificare l'app che emette realmente audio quando i metadati non sono disponibili. |
| Trasferimento e condivisione | Trascina file, media o link nell'area superiore per conservarli nella vaschetta di trasferimento, mostrarli nel Finder o aprire il menu di condivisione di macOS. Comprimi file e cartelle selezionati in ZIP, ridimensiona o converti le immagini selezionate con gli strumenti immagini e rimanda i risultati riusciti alla vaschetta, oppure importa immagini, video e audio nella libreria dello studio di registrazione conservando progetto e timeline correnti. L’opzione «Mantieni modificabili le istantanee conservate» è attiva per impostazione predefinita. Scegli «Continua a modificare» sulla scheda dell’istantanea nello scaffale. Il trasferimento sulla rete locale condivide i file selezionati attraverso un link del browser riutilizzabile fino alla scadenza. Dopo aver fissato un’immagine, avvia un’altra cattura e passa il puntatore sull’immagine fissata per adattare la selezione alla sua finestra. L’oscuramento intelligente trova sul Mac il testo sensibile selezionato e lo copre con sfocatura o mosaico. Puoi regolare l’intensità; la sfocatura parte da un livello medio. |
| Appunti e notifiche | Registra facoltativamente la cronologia locale degli appunti, riconosce i nuovi link sul dispositivo e mostra media, attività AI, download del browser, timer, posta e aggiornamenti nello stato compatto. Le azioni rapide facoltative mostrano una piccola notifica nell'isola dopo ogni copia, con anteprima e azioni pertinenti: apri, mostra nel Finder, cerca, traduci, calcola o salva. Dopo un download del browser o l'arrivo di un file AirDrop, la stessa scorciatoia può aprirne la cartella. Le nuove immagini della cronologia entrano nella coda di riconoscimento del testo sul dispositivo; cerca il loro testo per ritrovare l'immagine originale oppure fai clic destro per riconoscere o copiare il testo. Le Azioni rapide possono anche cercare le parole copiate in Note rapide e nella cronologia degli appunti nell’ordine preferito e copiare il risultato trovato per incollarlo. |
| Incolla in sequenza | Raccogli testo, immagini e file, anche duplicati, e incollali uno alla volta nell’ordine di copia. Incolla in sequenza è disattivato per impostazione predefinita. Al termine della raccolta e ogni volta che incolli un elemento, l’Isola dinamica mostra un’anteprima del prossimo elemento e il numero di elementi rimasti. |
| Spazio quotidiano | Include meteo, calendario, promemoria, Mail.app, note Markdown archiviate in Note di Apple, informazioni nella schermata di blocco e animali desktop facoltativi. Controlla l’anteprima del primo fotogramma prima di importare un animale. Guarda l’anteprima degli animali e tienine uno fisso, oppure lascia che zisla ne estragga uno dalla tua lista a mezzanotte, ora locale, o con un intervallo personalizzato. Gli animali restano visibili in una griglia di 6 colonne, con quelli importati per primi e scorrimento verticale in un’area alta 300 punti. Importa gli animali dalla parte superiore di quest’area e rimuovi quelli importati dalle loro schede. Se i dati meteo sono incompleti, altre fonti completano il risultato più dettagliato; i dati disponibili restano visibili se non è possibile ottenere il resto. Le schede selezionate usano la stessa superficie neutra Liquid Glass delle impostazioni di aspetto. La barra di scorrimento interna resta visibile e i bordi superiore e inferiore usano gli stessi effetti di dissolvenza e ridimensionamento della pagina delle impostazioni. Nella rotazione casuale, Intervallo di cambio si trova subito sotto Modalità animale, seguito dalla scelta del lato. Nella rotazione casuale, Seleziona Tutto diventa Deseleziona Tutto quando sono selezionati tutti gli animali. Svuotare la selezione nasconde l’animale finché non ne selezioni di nuovo uno. |
| Elementi fissati sulla Scrivania | Tieni sulla Scrivania gli elementi del ripiano, degli appunti, delle note rapide e del calendario. |

### Rendere visibile il lavoro AI

Nella stessa riga di Qoder puoi selezionare separatamente “Internazionale” e “Cina”. Titolo, campo di inserimento e azioni di ogni credenziale web restano sulla stessa riga. Durante lo scorrimento, le righe espanse si riducono leggermente sul bordo superiore e si ingrandiscono su quello inferiore. “Riduci movimento” disattiva questo effetto.

zisla monitora l'attività locale di Codex, Claude Code, Pi, Rakazo, GitHub Copilot, Gemini, Grok, Kimi Code, Qwen Code, Qoder, ZCode, Zed Agent, Delta, Orca, TRAE, OpenCode, Harnext, WorkBuddy, WorkBuddy AI e altre fonti supportate. Mostra attività, stato, tendenze dei token, mappe dei contributi e notifiche laterali. Gli interruttori di attività e utilizzo per provider si applicano solo agli agenti locali rilevati. Disattivare un provider interrompe la raccolta di attività e utilizzo; disattivare il monitoraggio AI interrompe il lavoro in background. L’utilizzo di Grok Build viene letto in modo incrementale con una sovrapposizione di 24 ore e le cache limitate rilasciano i dati temporanei. Gli interruttori delle quote restano utilizzabili anche senza credenziali. Lo stato del provider indica se occorre accedere o usare un account collegato per la fatturazione. Installa l’app o la CLI prima di attivare il monitoraggio. Salva i Cookie del sito prima di attivare la quota corrispondente. Monitoraggio e visualizzazione di Gemini e Claude/GPT in Antigravity restano separati. Per Gemini App, salva il Cookie di gemini.google.com/usage di qualsiasi account Google da monitorare; Gemini CLI è indipendente. Delta e Zed condividono il budget per i modelli ospitati. In “Zed / Delta”, salva il Cookie di dashboard.zed.dev per lo stesso account che usi in Delta. Il nuovo Cookie sostituisce quello precedente e determina quale account viene monitorato per Zed e Delta. Anche con il monitoraggio delle quote disattivato, Impostazioni mostra lo stato di accesso rilevato. GPT e Codex usano il proxy di Impostazioni → Rete se è attivo. Cursor appare come Grok Build e conserva le impostazioni esistenti. Installa o aggiorna Antigravity CLI (agy) separatamente da Gemini CLI. Consulta le quote di agy in Antigravity. Copilot CLI e Qoder possono usare le sessioni locali. Fai clic sull’icona della chiave per autorizzare l’accesso all’account o alla regione selezionata.

Per gli strumenti senza una fonte locale stabile, `zislactl` consente a script, CI e hook di inviare avanzamento, utilizzo e notifiche mantenendo lo stato del protocollo su questo Mac. Le impostazioni possono anche rilevare, installare, aggiornare e rimuovere le CLI AI comuni e gestire Skills locali. Consulta il [riferimento per l'integrazione CLI](mac/Docs/cli-reference.md) per provider e comandi.

Le schede di stato inviate con zislactl compaiono direttamente nella schermata Home dell’isola, con un’azione rapida facoltativa.

### Svolgere le piccole attività utili

| Area | Strumenti inclusi |
| --- | --- |
| Download e documenti | Download di video e audio tramite `yt-dlp`; unione, divisione, rotazione, ritaglio, conversione e rendering dei PDF locali, esportazione del testo, filigrane, numeri di pagina, cifratura, sblocco e modifica dei metadati. Le filigrane di testo o immagine su immagini e PDF possono essere singole o ripetute su tutta la pagina, con colore (solo testo), posizione (filigrana singola), dimensione, opacità, rotazione e spaziatura (ripetizione) regolabili. I download mostrano l’avanzamento in percentuale e un’animazione a onde al termine. |
| Concentrazione e presentazioni | Timer Pomodoro con un singolo avviso sonoro e una notifica locale a fine sessione, modalità che mantiene il Mac attivo, prevenzione dello stop per inattività, pulizia di schermo e tastiera, suggeritore e specchio della fotocamera. Il nome del timer vale solo per la sessione corrente e torna a quello predefinito quando termina o viene annullata. Quando l’isola è compressa, il sole indica che lo schermo resta acceso e il portatile indica che la sospensione per inattività è bloccata. Attivare Mantieni Display Attivo disabilita l’impostazione di stop del sistema. Disattivare la funzione riabilita l’impostazione se il timer «Mac e schermo attivi a tempo» è inattivo. Se esci da zisla con la funzione attiva, lo stop del sistema resta disabilitato. Per ripristinarlo, riapri zisla, attiva la funzione e poi disattivala. Impostazioni → Funzioni → Strumenti e monitoraggio. Attiva «Strumenti» per usare «Mac e schermo attivi a tempo»; non esiste un interruttore separato. Apri Strumenti e fai clic su «Mac e schermo attivi a tempo». Imposta la durata e fai clic su «Avvia». La durata predefinita è di 30 minuti. Controlla il tempo rimanente in Strumenti. Il timer mantiene acceso lo schermo e impedisce lo stop per inattività o con il coperchio chiuso anche se disattivi «Mantieni Display Attivo». Fai clic su × per terminare prima oppure attendi la scadenza. Concedi l’autorizzazione di amministratore se richiesta. Lo schermo integrato può spegnersi quando il coperchio è chiuso. Il timer ripristina l’impostazione di stop che ha modificato quando scade, quando lo annulli, quando disattivi la funzione o quando esci da zisla, se «Mantieni Display Attivo» è disattivato. |
| Sistema e batteria | Configura il cambio automatico della modalità energetica in Impostazioni → Stato del sistema e pulizia → Modalità energetica. |
| Input vocale | Scorciatoie globali per registrazione e trascrizione, organizzazione facoltativa delle trascrizioni tramite modelli locali o remoti e cronologia vocale locale. |

### Accessi e flussi di lavoro attuali

Quando un’altra app usa il microfono mentre è disattivato, l’isola mostra brevemente lo stato di microfono disattivato. Richiede macOS 14.4+.

L'isola contiene 12 moduli: Home, Trasferimento, Appunti, Monitoraggio AI, Suoni della tastiera, Download, Agenda, Posta, Note, Mixer del volume delle applicazioni, Utilità e Sistema. I dettagli della batteria sono in Sistema; la visualizzazione nella schermata di blocco è separata. Apri gli strumenti PDF, immagini e audio dalle impostazioni e lo studio di registrazione dalle impostazioni o dalla barra dei menu. Regola fianco a fianco il volume di uscita e la luminosità nel mixer dell’isola oppure disattiva il microfono predefinito. Gli avvisi di utilizzo di fotocamera e microfono appaiono nell’isola compressa. Ogni app mostra icona, nome, cursore del volume e pulsante di silenziamento su una riga. I monitor esterni mostrano il volume a sinistra e la luminosità a destra sulla stessa riga.

- **Registrazione e creazione:** registra uno schermo, una finestra o un'area con audio di sistema, microfono e fotocamera facoltativi. Modifica sottotitoli, zoom ed effetti per ritratto e voce su più tracce, visualizza l'anteprima ed esporta video, GIF, Live Photo o audio. Gli strumenti immagini offrono 9 operazioni locali; quelli audio ne offrono 27.
  Il teleprompter della barra di registrazione resta in primo piano ed è escluso dal video per impostazione predefinita.
- **Mixer e riproduzione:** macOS 14.4+ supporta volume e silenziamento per app. Scegli l'uscita audio nell'area media e le preferenze del lettore nelle impostazioni.
- **Desktop e riunioni:** anteprime delle finestre nel Dock e con Command+Tab, note contestuali per pagine web, finestre e desktop, conto alla rovescia di 10 minuti per le riunioni, accesso e note collegate. Agita il puntatore mentre trascini file per mostrare la destinazione dello scaffale.
- **Riepilogo giornaliero:** 8 modelli, anteprima, esportazione PNG manuale o programmata, statistiche selezionate e cartella di salvataggio indipendente. Il briefing quotidiano viene esportato solo all’ora configurata e riutilizza gli eventi di campionamento del sistema già disponibili.
- **Account AI:** consulta quote disponibili, orari di ripristino, avvisi di quota bassa e tempi di campionamento supportati; esporta la cronologia locale dei token in `.xlsx`. Le quote Gemini e Claude/GPT di Antigravity hanno monitoraggio, visualizzazione e avvisi indipendenti. Le quote di chat di Gemini App usano un Cookie web dell’account Google scelto; Gemini CLI resta separato. Il monitoraggio dell’IA mostra i bot di Rakazo Desktop in esecuzione. Zisla importa in Pi la cronologia dei token dell’installazione nativa anche quando l’app desktop è chiusa. Grok Build importa i turni completati da ~/.grok/sessions. Date e modelli originali vengono conservati, senza duplicare l’uso nelle scansioni successive. Gli “Avvisi di quota bassa” sono temporanei e si chiudono automaticamente. Per mantenere visibile la quota, attiva “Informazioni permanenti sulla quota” in Impostazioni → AI. L’opzione è disponibile per le isole in posizione personalizzata e per Modalità tacca o Posizione della fotocamera con “Isole fluttuanti in modalità ridotta” attivato. La visualizzazione permanente resta attiva quando terminano le attività AI.
- **Azioni rapide:** nel popup, `Command+1` fino a `Command+0` seguono l'ordine delle azioni. Per le nuove configurazioni, il comando aggiuntivo predefinito `Command+N` esegue la prima azione. Gli aggiornamenti conservano scorciatoie salvate e comandi rimossi. Se la regione di macOS è la Cina continentale, il motore predefinito è Ricerca Yuanbao. Nelle altre regioni è Google. L’opzione “Avvisa quando macOS non può aprire un’app” è attiva per impostazione predefinita e richiede l’autorizzazione Accessibilità.
- **Preset di rilascio** — I Preset di rilascio sono attivi per impostazione predefinita. Configurali in Impostazioni → Info → Altri → Ripiano. Assegna un nome e scegli copia in una cartella, sposta in una cartella, cestino, ZIP, conversione di immagini, ridimensionamento di immagini, conversione audio o Trasferimento sulla rete locale. Scegli una cartella di destinazione per le operazioni che producono file. Rilascia i file sul preset nello scaffale o nella finestra che appare scuotendo il puntatore, oppure seleziona i file sullo scaffale e fai clic sul preset. Sposta e Cestino accettano solo file originali. Lo spostamento nel cestino richiede conferma. I riferimenti sullo scaffale vengono rimossi dopo uno spostamento riuscito. Le immagini vengono ridotte proporzionalmente al lato più lungo scelto, le immagini piccole mantengono le dimensioni e il risultato viene salvato in PNG. L’audio viene convertito nel formato scelto, M4A per impostazione predefinita. Trasferimento sulla rete locale apre la finestra di condivisione. Premi Avvia condivisione per creare il link. I file di destinazione esistenti vengono conservati e i nuovi nomi vengono numerati. Conversione e ridimensionamento delle immagini richiedono libvips in Componenti delle dipendenze. La conversione audio richiede FFmpeg e ffprobe.
- Fai clic su «Svuota ripiano» nella barra degli strumenti e conferma per rimuovere tutti gli elementi. I file originali restano nel Finder.

- **Catalogo dei plugin:** In Impostazioni → Plugin, cerca i link ufficiali e di terze parti per nome, ID o URL. Il catalogo si trova in `mac/Resources/PluginDirectory.json`. Importa una cartella o un file ZIP. Seleziona Prova per leggere il messaggio del manifest o Elimina per rimuovere la voce locale.
- **Glider (plugin ufficiale, disattivato per impostazione predefinita):** Attiva Glider (nome provvisorio) in Impostazioni → Plugin. Tieni premuta la scorciatoia per 1 secondo per parlare o per 2 secondi per scrivere o parlare. Glider può aprire app e riprodurre musica in locale. Per ascoltare la playlist del giorno di QQ Music, digita «打开QQ音乐并播放每日30首». Controlla lo stato di Glider in Info AI → Esegui l’attività. Scegli un modello locale o un canale con chiave API compatibile con le immagini per guidare o controllare il Mac con testo o voce (`⌘D` quando il pannello è attivo). Richiede i permessi Registrazione schermo e Accessibilità. Il modello riceve solo immagini della finestra di destinazione. Le richieste immagine bloccano i reindirizzamenti HTTP, le azioni sensibili si fermano per conferma e Premere Esc una volta chiude Glider e interrompe l’attività solo quando il pannello Glider ha il focus della tastiera. I plugin attivi con impostazioni compaiono nel gruppo Plugin sotto Altri. Durante la riproduzione digita “把当前播放的歌曲加入我喜欢，暂停播放，最小化播放器，然后百度搜索周杰伦”: Glider aggiunge il brano ai preferiti, mette in pausa e riduce a icona il lettore sul Mac, poi chiede conferma prima di cercare su Baidu. I comandi vocali attendono una breve pausa per completare la trascrizione prima dell’invio e restano in ascolto del comando successivo al termine finché non fermi o chiudi Glider.
  - «Mostra cursore di azione» (`showCursor`) è attivo per impostazione predefinita e indica la destinazione e il passaggio corrente. L’indicatore resta escluso dalle acquisizioni e scompare quando interrompi l’attività, premi Esc o attivi l’inserimento sicuro.
  - Nelle app compatibili, Glider può lavorare in background. Invia i comandi solo alla destinazione verificata senza spostare il puntatore del mouse. Se non riesce a verificarla, si ferma.
  - Nelle impostazioni di Glider, fai clic su «Importa skill» e scegli un file (`.md`/`.markdown`/`.txt`) o una cartella. Puoi attivare, disattivare o eliminare ogni skill separatamente. Nel campo `apps` dell’intestazione YAML facoltativa puoi indicare i nomi o i Bundle ID delle app. Se lo lasci vuoto, la skill vale per tutte le app. Le skill offrono solo suggerimenti. Le regole di sicurezza, privacy e conferma restano in vigore.
- **Luma · Chat agente** (`dev.zisla.agent-chat`) Plugin ufficiale disattivato per impostazione predefinita. Attivalo in Impostazioni → Plugin e aprilo dalla pagina Luma nell’Isola dinamica o dalla Tavolozza comandi. Gli strumenti si attivano automaticamente con una cronologia espandibile di input e risultati; richiama Glider tramite `operate_mac` o «Invia a Glider» e regola per chat livello di ragionamento (o disattivato), finestra di contesto e 3 modalità di autorizzazione (Chiedi ogni volta / Approva automaticamente / Accesso completo). Fai clic destro per rinominare, raggruppare per percorso cartella di Finder o archiviare; ripristina o elimina in «Chat archiviate» in fondo alle impostazioni di Luma. Basato interamente su Swift HTTP proprietario, supporta modelli locali, 4 protocolli remoti (Compatibile con OpenAI, OpenAI Responses, Compatibile Anthropic, Compatibile Gemini) con editor in stile Magpie (rilevamento protocollo, modello di prova, verifica per modello, elenco multimodello, icona personalizzata/recuperata, mostra/nascondi chiave API, finestre di contesto rilevate) e gateway locali CC Switch (15721) o magpie (3425) senza copiare le credenziali. Le automazioni (attività pianificate) sono accessibili dalla barra laterale di Luma e da Impostazioni → Luma: pianificazione singola, a intervallo (ogni N minuti), giornaliera e settimanale, con modello, modalità di autorizzazione e interruttore attiva/disattiva per attività, «Esegui ora» e cronologia in chat dedicata (salvata in `Luma/sessions.json`). Le chat e gli archivi vengono salvati su questo Mac. Seleziona il testo di un messaggio per commentarlo o rispondere, crea una diramazione da un turno e incolla o allega immagini e file.
- **Orbit · Assistenti desktop (nome provvisorio)** (`dev.zisla.orbit`) Plugin ufficiale disattivato per impostazione predefinita. Attivalo in Impostazioni → Plugin e aprilo nell’Isola dinamica per scegliere un assistente ufficiale (official.json offline) o di terze parti (third-party.json) per chat, con avatar animato (rispetta Riduci movimento), istruzioni, chat vocale, bozza riunione, allegati, attività singole o giornaliere e invio con anteprima a Glider. Salvato in Orbit/sessions.json, separato da Luma. Ogni chat supporta livello di ragionamento (o disattivato), finestra di contesto, 3 modalità di autorizzazione (Chiedi ogni volta / Approva automaticamente / Accesso completo) e chiamate a Glider via `operate_mac`. [Guida](https://wzz6423.github.io/zisla/help.html?lang=it#guide-orbit)

- Cerca con la tastiera moduli dell’isola, interruttori, impostazioni e strumenti. La tavolozza dei comandi è attiva per impostazione predefinita. Il suo interruttore si trova in Impostazioni → Funzioni → Finestra. Configura la scorciatoia e Comandi rapidi Apple in Impostazioni → Info → Altri, ultima pagina del gruppo Info. Le scelte e le scorciatoie salvate vengono mantenute. La tavolozza segue l’impostazione dell’isola per il vetro smerigliato o Liquid Glass, con la parte superiore nera e quella inferiore traslucida. [Tavolozza dei comandi](https://wzz6423.github.io/zisla/help.html?lang=it#guide-command-palette)

- In Impostazioni → AI → CLI e Skills, attiva, se necessario, gli aggiornamenti automatici per i CLI installati che supportano il controllo delle versioni. In Skills, scegli le destinazioni e “Link simbolico” o “Copia dei file”; usa “Sincronizza Skills Ora” per aggiornare le copie. Aggiornamenti automatici e destinazioni sono disattivati nelle nuove configurazioni. Gli interruttori delle destinazioni di sincronizzazione e degli Skill trovati si trovano alla fine di ogni riga.
- Le destinazioni di sincronizzazione Skills coprono la cartella utente predefinita di ogni Agent gestito e restano disattivate per impostazione predefinita. GLM Coding condivide Claude Code (~/.claude/skills). Grok usa ~/.grok/skills; OpenCode usa ~/.config/opencode/skills; Pi usa ~/.pi/agent/skills.
- In Impostazioni → Informazioni di sistema, attiva “Separato”, “Combinato” (due righe) o entrambi. “Icona di stato combinata” riunisce batteria, Wi-Fi e una metrica in tempo reale; un clic apre il monitoraggio del sistema. Anche le isole in posizione personalizzata possono mostrare queste icone.
- In Impostazioni → Rete, attiva un proxy http, https, socks5 o socks5h per comandi e controlli degli aggiornamenti dei CLI IA, gestione delle dipendenze e degli strumenti consigliati, e download multimediali. Lo stato della connessione verifica host e porta del proxy. Se attivo, questo proxy viene usato anche per le richieste di quota GPT e Codex.
- Dopo aver copiato un comando shell, scegli “Esegui in primo piano” per eseguirlo in Terminal o iTerm, oppure “Esegui in background” per l’esecuzione silenziosa. La sola copia non lo esegue. L’esecuzione in primo piano può richiedere l’autorizzazione Automazione.

[guida utente](https://wzz6423.github.io/zisla/help.html?lang=it#help) — La guida utente descrive i punti di accesso, i passaggi, i permessi e le posizioni di salvataggio. La [guida macOS](mac/README.md#posizioni-di-salvataggio) elenca cartelle di output e dipendenze.

## Iniziare

### Installare l'app

Scarica l'ultimo DMG da [GitHub Releases](https://github.com/wzz6423/zisla/releases) o [Gitee Releases](https://gitee.com/wzz6423/zisla/releases), montalo e trascina `zisla.app` in `Applications`.

Puoi anche usare Homebrew:

```bash
brew install --cask wzz6423/tap/zisla
```

Homebrew scarica la build corrispondente al tuo chip: un Mac Apple Silicon o Intel riceve solo la propria architettura. Il cask proviene dal tap di terze parti `wzz6423/tap`, non dal repository ufficiale dei cask Homebrew; installarlo significa quindi fidarsi di questo tap.

Dopo l'avvio, sposta il puntatore al centro del bordo superiore dello schermo corrente oppure scegli **Mostra isola** dall'icona nella barra dei menu. I pacchetti non sono autenticati da Apple; al primo avvio, qualunque sia il metodo di installazione, seleziona **Apri comunque** in **Impostazioni di Sistema > Privacy e sicurezza** oppure rimuovi manualmente l'attributo di quarantena:

```bash
xattr -d com.apple.quarantine /Applications/zisla.app
```

### Aggiornare l'app

Impostazioni → Feedback e aggiornamenti riunisce segnalazioni, collegamenti a GitHub e Gitee, criteri di aggiornamento, informazioni sulla versione e azioni di aggiornamento. La cronologia delle note in questa pagina mostra 3 versioni per pagina e il testo segue la lingua scelta tra tutte le 17 lingue. Al termine di un aggiornamento compare solo un breve avviso; apri questa pagina per leggere le note, la cui finestra non si apre più automaticamente all’avvio. Fai clic su × per annullare il download. Quando l’aggiornamento è pronto, scegli «Riavvia per completare l’aggiornamento». Scegli «Controlla Aggiornamenti» nel controllo compatto di questa pagina, poi «Scarica l'aggiornamento» se è disponibile una nuova versione; la ricerca, l’avanzamento del download e il riavvio restano qui, senza finestre di aggiornamento separate. zisla si aggiorna con Sparkle indipendentemente dal metodo di installazione. Con Homebrew, `brew upgrade` sostituisce l'app solo se la copia installata è davvero precedente alla versione nel tap: da Homebrew 5.1.6 viene letta la versione nel bundle, quindi un aggiornamento Sparkle non viene sovrascritto e l'installazione non resta obsoleta. Specificando il cask, invece, valgono i registri di installazione di Homebrew, che possono riportare un'app aggiornata da Sparkle alla versione del tap:  I controlli degli aggiornamenti e delle versioni CLI vengono eseguiti al massimo una volta al giorno e uniscono i cicli CLI duplicati.

```bash
brew upgrade --cask zisla
```

Il tap distribuisce solo rilasci stabili; le anteprime restano su Releases, quindi `brew upgrade` non passa a una versione preliminare. Se specifichi il cask mentre usi un'anteprima, la sostituisci con la build stabile corrente. Sparkle non effettua downgrade: tornando al canale Release resti sull'anteprima finché un rilascio stabile non la supera. `brew uninstall --cask zisla` rimuove l'app; `brew uninstall --zap --cask zisla` elimina anche i dati locali.

### Eseguire dai sorgenti

Su un Mac con chip Apple, usa Xcode 27.2 (Swift 6.4.2 e SDK macOS 27.2) con Metal Toolchain per compilare e testare nello stesso ambiente della CI.

```bash
cd mac
swift run zisla
```

Il downloader richiede `yt-dlp`; `ffmpeg` è facoltativo. Per convertire Office in PDF serve LibreOffice o OpenOffice. Le istruzioni di compilazione, test e creazione dei pacchetti sono nella [guida di sviluppo macOS](mac/README.md).


Le batterie degli accessori, il catalogo delle app e i calendari si aggiornano ogni 180 secondi con orari sfalsati. I promemoria seguono l’intervallo scelto, 45 minuti per impostazione predefinita, e gli eventi di riattivazione e blocco invece del polling ogni 30 secondi.

## Progettato per non intralciare

- In Impostazioni → Generale → Stile Dynamic Island, «Aspetto di Dynamic Island» offre «Scheumorfico» o «Piatto» (predefinito); lo stile scheumorfico include un timer meccanico con tamburo metallico graduato e indice fisso, regolabile trascinando o scorrendo, mantenendo le forme pulite dei pulsanti con sfumature vitree sottili, accenti luminosi al passaggio o all’attivazione ed effetto di incavo alla pressione; i riflessi restano discreti. Il tamburo non modifica la durata mentre il timer è in funzione o in pausa. «Pulisci Schermo» espande il nero dal clic all’intero schermo (subito con Riduci movimento); «Mantieni Display Attivo» scheumorfico mantiene sole e testo a sinistra e un flusso luminoso dorato diffuso a destra, con movimento tenue continuo solo quando attivo e immobile con Riduci movimento.
- Fai doppio clic sul contenuto di un elemento della cronologia degli appunti per copiarlo; sulla riga appare brevemente un segno di spunta. Un trackpad Force Touch può anche offrire un leggero feedback aptico. Aggiungere o rimuovere un preferito mostra una breve conferma in alto, anche quando scompare l’ultimo preferito. Le note rapide usano la stessa selezione in vetro mobile della barra laterale delle impostazioni. I pulsanti di azione piatti mostrano uno sfondo e si riducono alla pressione; le percentuali del mixer non silenziate hanno un testo più contrastato. I filtri degli appunti sono centrati nella barra del titolo. In modalità Liquid Glass, il trascinamento mostra la stessa rifrazione cromatica delle impostazioni. La pagina appare quando l’isola si espande e i cambi di modulo mantengono lo scorrimento e la dissolvenza. Nel pannello della batteria, una lieve onda di colore indica la direzione del flusso di energia. Con «Riduci movimento», il flusso resta fermo mentre i valori si aggiornano e i pulsanti mantengono lo sfondo di pressione senza cambiare dimensione. Se la ricerca del nome del luogo non riesce dopo la localizzazione, il meteo conserva le coordinate; annullare interrompe comunque la richiesta. Quando vengono caricate altre voci, la barra di scorrimento si sovrappone all’elenco senza lasciare una colonna vuota. Cambiando pagina, l’elenco torna in alto. Una voce eliminata scompare in dissolvenza; con «Riduci movimento», scompare subito.
- Supporta più schermi, Spaces e normali app a tutto schermo senza attivare l'app né sottrarre il focus a quella corrente.
- Con più schermi collegati, Impostazioni → Generali → Modalità degli schermi permette di scegliere per ciascuno la modalità Dynamic Island (posizione della fotocamera o personalizzata), la modalità notch o di nasconderla. Con un solo schermo questa impostazione è nascosta e si usa l’aspetto globale; ricollegando gli schermi si ripristinano le configurazioni salvate. L’espansione, le azioni rapide, la registrazione e i messaggi temporanei sostituiscono solo l’isola del proprio schermo. Puoi scegliere su quali schermi mostrare le notifiche di attività. Per ogni schermo su cui appare l’isola, scegli separatamente il materiale dello stato compresso: nero, vetro satinato o Liquid Glass. Gli schermi senza una scelta individuale usano il materiale globale.
- In Impostazioni → Notifiche e benessere, attiva «Mostra l’isola quando è inattiva» per vedere un’isola con il materiale scelto per lo stato compresso in modalità tacca o nella posizione della fotocamera quando non ci sono attività. Disattiva l’opzione per nasconderla quando è inattiva. Le isole in posizione personalizzata restano visibili. Se gli schermi usano modalità diverse, l’impostazione indica quelli interessati.
- Lo stato nascosto non usa una finestra trasparente permanente né un ciclo di rendering; l'espansione dipende da eventi globali e controlli geometrici.
- Usa un solo materiale di sistema e passa a uno sfondo opaco quando è attiva Riduci trasparenza.
- Rileva il notch fisico tramite l'area sicura di sistema; sugli schermi esterni senza notch usa una sovrapposizione con lo stesso contorno.

Consulta [architettura e prestazioni](mac/Docs/architecture.md) per le scelte implementative.

## Privacy e autorizzazioni

zisla richiede un'autorizzazione solo quando una funzione abilitata ne ha bisogno per la prima volta. Puoi disattivare i moduli nelle impostazioni e revocare le autorizzazioni nelle impostazioni di macOS in qualunque momento. L’anello in Impostazioni → Permessi mostra il numero di permessi concessi rispetto al totale.

| Ambito | Limite |
| --- | --- |
| Attività AI | Legge soltanto eventi strutturati e metadati locali. Non legge mai prompt o testo delle risposte. |
| Appunti e file | Cronologia e Azioni rapide sono interruttori locali separati. Azioni rapide gestisce il rilevamento locale dei link negli appunti, oltre ai download completati e ai file AirDrop ricevuti, indipendentemente dall'avanzamento dei download del browser. Il riconoscimento avviene interamente sul dispositivo; i link e le azioni si aprono solo dopo un clic o un comando esplicito. Il trasferimento usa segnalibri con ambito di sicurezza e non copia il file originale. |
| Note, posta e voce | Note e Mail usano AppleScript/JXA con l'autorizzazione Automazione. La voce viene registrata solo mentre la funzione è attiva; l'organizzazione della trascrizione invia testo solo al modello locale, provider remoto o profilo CLI selezionato. |
| Download del browser e media | Usa informazioni pubbliche di avanzamento file di macOS, metadati MediaRemote e stato di uscita Core Audio. Non legge i database della cronologia del browser. Se mancano i testi sincronizzati, il titolo e l'artista correnti vengono inviati a LRCLIB; se non trova una corrispondenza, l'app consulta anche NetEase Cloud Music, Kuwo Music, Kugou Music e QQ Music per i testi e i crediti completi degli artisti. Forme d'onda di sistema e mixer elaborano audio localmente; le registrazioni salvano audio solo quando la sorgente corrispondente è abilitata. |
| Rete | Meteo, ricerca dell'IP pubblico, selezione del mirror di aggiornamento, download, verifiche delle quote AI abilitate e installazione di dipendenze/CLI contattano i rispettivi servizi. Traduzione, pulizia vocale e modifiche AI delle registrazioni usano il provider o la CLI selezionati. Il riconoscimento vocale Apple può usare la rete secondo il supporto di sistema e lingua. |

### Autorizzazioni per funzione

zisla richiede l'autorizzazione necessaria al primo utilizzo. Se l'hai negata in precedenza, apri la relativa voce in **Impostazioni di Sistema > Privacy e sicurezza** e consenti l'accesso a `zisla`; i nomi possono variare tra versioni di macOS.

| Autorizzazione o impostazione | Quando serve | Ambito autorizzato |
| --- | --- | --- |
| Controllo dispositivo e accesso ai dati (Accessibilità in alcune versioni) | Inserire automaticamente le trascrizioni nel campo di testo dell'app corrente | Individua i campi di input non destinati a password e inserisce il testo tramite API di accessibilità o `Cmd+V`. Senza autorizzazione, la trascrizione viene comunque copiata negli appunti. |
| Microfono | Input vocale o attivazione del microfono nello studio | Acquisisce il microfono selezionato per registrazione o monitoraggio abilitato. |
| Riconoscimento vocale | Trasformare l'audio registrato in testo | Elabora soltanto la voce registrata attivamente. L'input vocale richiede sia Microfono sia Riconoscimento vocale. |
| Accesso completo al disco | Visualizzare la posta mentre Mail.app non è in esecuzione | Legge l'indice locale in `~/Library/Mail` per account, mittenti, oggetti, riepiloghi, orari e stato di lettura. Questo accesso all'indice richiede autorizzazione. |
| Automazione | Leggere, scrivere, rispondere, contrassegnare o eliminare messaggi Mail.app; leggere e scrivere Note di Apple | Consente a zisla di controllare le rispettive app di sistema. Le autorizzazioni di Mail e Note sono revocabili separatamente. |
| Calendari; Promemoria | Usare il modulo agenda | Legge e gestisce eventi e promemoria con autorizzazioni separate. |
| Localizzazione | Meteo della posizione corrente | Richiede la posizione una volta, senza tracciamento continuo. Le località aggiunte manualmente non richiedono accesso alla posizione. |
| Fotocamera | Aprire lo specchio o attivare anteprima/registrazione della fotocamera nello studio | Usa la fotocamera selezionata mentre la funzione corrispondente è attiva. |
| Monitoraggio input | Suoni della tastiera, statistiche di digitazione, pulizia tastiera e scorciatoie con soli modificatori o pulsanti laterali del mouse | Osserva gli eventi della funzione abilitata; le statistiche restano locali. Le normali scorciatoie globali non richiedono questa autorizzazione. |
| Bluetooth | Consultare la batteria degli accessori in Sistema → Batteria | Legge solo le informazioni di batteria pubbliche di dispositivi connessi o abbinati. |
| Registrazione schermo e audio di sistema (Registrazione schermo nelle versioni precedenti) | Screenshot, anteprime finestre, registrazione, forme d'onda audio e mixer delle app | Legge immagini dello schermo e sorgenti audio selezionate. Salva localmente le sorgenti abilitate; il mixer richiede macOS 14.4+. |
| Notifiche | Avvisi Pomodoro | Riproduce un singolo avviso sonoro e mostra una notifica locale a fine timer. |
| Cartelle selezionate dall'utente (nessuna autorizzazione manuale) | Trasferimento, importazione, esportazione e cartella dei download | Il selettore di file concede accesso alla cartella scelta. Non è necessario Accesso completo al disco. |

La revoca di un'autorizzazione disabilita solo la funzione corrispondente. Se una funzione resta indisponibile dopo una modifica, chiudi e riapri zisla, poi riprova.

La [guida macOS](mac/README.md#autorizzazioni-e-privacy) descrive tutte le autorizzazioni e il comportamento di rete.

## Documentazione

| Documento | Scopo |
| --- | --- |
| [Guida di sviluppo macOS](mac/README.md) | Moduli, AI, build, test, prestazioni in JSONL per debug/versione ufficiale, autorizzazioni e limiti. |
| [Guida del sito](../../../web/README.md) | Sviluppo locale, build di produzione e download correnti. |
| [Guida del video di lancio](../../../promo/README.md) | Anteprima e rendering Remotion, composizioni, musica e licenze degli asset. |
| [Architettura e prestazioni](mac/Docs/architecture.md) | Bordo superiore, finestre, concorrenza, media e sicurezza dei download. |
| [Riferimento CLI](mac/Docs/cli-reference.md) | Provider, comandi, campi e codici di uscita di `zislactl`. |
| [Firma e rilascio](mac/Docs/releasing.md) | Firma, autenticazione Apple, DMG, canali di aggiornamento e verifica del rilascio. |
| [Guida ai contributi](CONTRIBUTING.md) | Ambiente di sviluppo, branch, commit e requisiti delle pull request. |

## Contribuire

Issue e pull request sono benvenute. Leggi prima la [guida ai contributi](CONTRIBUTING.md). Segnala i problemi di sicurezza privatamente tramite [GitHub Security Advisories](https://github.com/wzz6423/zisla/security/advisories/new), senza aprire una issue pubblica.

## Licenza

[PolyForm Noncommercial License 1.0.0](../../../LICENSE.md). È consentito l'uso non commerciale; non sono consentiti la vendita del software o altri usi commerciali.
