# Modifiche a Peak prese da Hevy

Lista delle cose da fare, ricavata da tutte le 51 pagine di <https://www.hevyapp.com/features/> e dal codice di Peak 3.4 (8 dicembre 2026). Qui non c'è ancora codice: le modifiche si fanno in un ramo nuovo (`feature/hevy`), una fase alla volta.

**Regola generale.** Dove Hevy fa meglio si rifà la schermata come la sua, anche stravolgendo quella di oggi. I dati già registrati non si toccano.

**Cosa si copia.** Disposizione, grafici, comportamento, ordine delle voci nei menu. Non si copiano logo, illustrazioni, animazioni e testi di Hevy: il repo di Peak è pubblico e l'app ha altri utenti. Al loro posto ci sono già la figura dei muscoli, i pittogrammi dei macchinari e i colori di Peak.

## Come leggere la lista

- **Dati**: «no» = si calcola da quello che c'è già; «sì» = servono campi o documenti nuovi (iPhone, server, backup).
- **Dove**: i = iPhone, w = web, s = server, o = Watch.
- **Peso**: S = poche ore, M = circa una giornata, L = più giorni. Sono stime.
- Il nome fra parentesi è la pagina di Hevy; i link sono in fondo.

## Le fasi in ordine

| Fase | Cosa cambia per chi usa l'app | Dati | Peso |
|---|---|---|---|
| 0. Basi | Niente di visibile: dati nuovi e protezioni | sì | L |
| 1. Allenamento in corso | Tabella delle serie con la spunta, al posto del foglio «+ Serie» | sì | L |
| 2. Pagina dell'esercizio | Riepilogo, Storico, Come si fa | no | L |
| 3. Profilo e statistiche | «Me» come il profilo di Hevy, nuova pagina Statistiche | no | L |
| 4. Calendario e storico | Mese, anno, più anni; allenamenti in date passate | no | M |
| 5. Misure e foto | Circonferenze, massa grassa, foto a confronto | sì | L |
| 6. Schede e libreria | Schede con una riga per serie, programmi pronti, filtri | sì | L |
| 7. Fine allenamento e report | Salvataggio, riepilogo da condividere, report del mese e dell'anno | sì | L |
| 8. Fuori dall'app | Serie dalla schermata di blocco, widget, battito | sì | L |
| 9. Amici | Allenamenti degli amici, confronto, mi piace e commenti | sì | L |
| 10. Allenatore automatico | Programma generato e che si aggiorna da solo | sì | L |
| 11. Primo avvio | Presentazione, unità, chi sei, percorso da solo o guidato, benvenuto | sì | M |

L'ordine mette prima quello che si usa a ogni allenamento. Dopo le fasi 0 e 1, le fasi 2, 3 e 4 possono andare in qualsiasi ordine. Il report (7) usa i grafici della 3, l'allenatore (10) usa le schede della 6.

---

## Fase 0. Basi

Va fatta per prima: quasi tutto il resto scrive dati che oggi non esistono.

- [ ] **0.1 La serie «prevista» e la serie «fatta».** Dati sì, i w s o, L.
  - Hevy: le righe ci sono già prima di allenarsi e si spuntano. Salva solo quelle spuntate.
  - Peak oggi: una serie (`WorkoutSet`) esiste solo quando è fatta; il piano (`TemplateItem`) ha un solo numero di serie, un range e un peso per tutto l'esercizio.
  - Da fare: ogni riga del piano prende l'elenco delle sue serie previste (`rows`: id, tipo, peso, ripetizioni min e max, secondi). **Le serie previste stanno solo nel piano**; alla spunta nasce il `WorkoutSet` con lo stesso id della riga. Così statistiche, record, medaglie e amici continuano a leggere solo serie fatte, senza modifiche.
  - Togliere la spunta cancella la serie e rispuntarla la ricrea con lo stesso id: la sincronizzazione deve accettarlo. Serve un test su `server/store.ts` e sui due client.
  - I piani vecchi senza `rows` si leggono come «N serie uguali».
- [ ] **0.2 Campi nuovi della riga del piano.** Dati sì, i w s.
  - `rest` (recupero in quella scheda), `note` (nota della scheda), `superset` (numero del gruppo, 0 = nessuno).
- [ ] **0.3 Tipo di serie.** Dati sì, i w s.
  - `isWarmup` resta com'è. Si aggiunge `type`: normale, a cedimento, drop set. Le serie di oggi diventano «normale».
- [ ] **0.4 Tipo di esercizio.** Dati sì, i w s.
  - Gli otto di Hevy: peso e ripetizioni, corpo libero, corpo libero con zavorra, corpo libero assistito, durata, durata e peso, distanza e durata, peso e distanza. Predefinito: peso e ripetizioni.
  - Sulla serie si aggiungono `seconds` e `distance`.
  - Peak oggi: trazioni e piegamenti senza zavorra **non si possono registrare**: nel foglio della serie «Salva» resta spento con peso 0, su iPhone e sul web. Anche i record vogliono un peso maggiore di 0 (`MaxRanking`, `RecordRules`). Il plank si segna mettendo i secondi nelle ripetizioni, come dice la nota del catalogo.
  - I dati vecchi non si convertono da soli: quando un esercizio diventa «a durata» si chiede se le ripetizioni già segnate erano secondi.
  - Nuova regola dei record per tipo: più ripetizioni, più tempo, meno aiuto per gli assistiti. Va in `Peak/Model` e in `common/` insieme, con casi nuovi in `common/fixtures/records.json`.
- [ ] **0.5 Data della serie.** Dati no, i w, S.
  - Peak oggi: `RecordService.addSet` e `addSet` in `web/src/lib/actions.ts` mettono sempre «adesso» in `createdAt`, e i record si ordinano per `createdAt`. Una serie aggiunta oggi a un allenamento di una settimana fa diventa un record **di oggi**.
  - Da fare: se l'allenamento è concluso, la serie prende una data dentro l'allenamento. Serve alle fasi 4 e 7, ma è già un errore oggi.
- [ ] **0.6 Muscolo principale e secondari.** Dati no, i w, S.
  - Hevy conta 1 serie al principale e distingue i secondari. Nel catalogo di Peak ogni voce ha da 1 a 3 muscoli e il primo sembra il principale, ma non è scritto da nessuna parte.
  - Da fare: controllare le 293 voci, fissare la regola «il primo è il principale» e scriverla con una fixture. Conteggio proposto: 1 serie al principale, mezza ai secondari.
- [ ] **0.7 Protezioni per i dati** (dettagli in fondo, «Regole per non perdere dati»). Dati sì, s, M.

## Fase 1. Allenamento in corso

È la schermata più usata e quella più diversa. Oggi per ogni serie si apre un foglio (`AddSetSheet`); in Hevy si tocca una spunta.

- [ ] **1.1 Testata fissa.** Dati no, i w, S. (`start-empty-workout`)
  - Durata, volume e serie in una riga sola che resta in alto scorrendo, con «Termina» a destra, la barra di avanzamento sotto e la figura dei muscoli già lavorati.
  - Oggi: i numeri sono in una card che scorre via e «Termina allenamento» è in fondo alla pagina.
- [ ] **1.2 Tabella delle serie.** Dati sì (0.1), i w, L. (`track-exercises`, `how-to-write-sets-and-reps`)
  - Colonne: serie, precedente, kg, ripetizioni, RPE, spunta. Peso e ripetizioni si scrivono nella riga. La spunta colora la riga di verde e fa partire il recupero.
  - «+ Aggiungi serie» sotto la tabella; scorrendo a sinistra si elimina.
  - L'intestazione cambia col tipo di esercizio: solo ripetizioni, tempo, distanza.
  - Da conservare: il selettore «2 | 1» per un arto, il peso per lato e il carico senza sbarra, che Hevy non ha. Stanno nell'intestazione della colonna kg.
  - `AddSetSheet` resta per i dettagli di una serie (dischi, riscaldamento, storico), non più per registrarla.
- [ ] **1.3 Righe già compilate.** Dati no, i w, M.
  - Aggiungendo un esercizio già fatto compaiono lo stesso numero di serie, pesi e ripetizioni dell'ultima volta. In grigio finché non si spuntano.
  - Con una scheda valgono i suoi obiettivi e, al posto del peso, il carico consigliato.
- [ ] **1.4 Valori precedenti.** Dati no, i w, S.
  - La colonna «precedente» sostituisce il blocco «Scorso»; toccandola si copia nella riga.
  - Impostazione: ultima volta in assoluto, oppure ultima volta nella stessa scheda.
  - La pagina «ultimi 3 allenamenti» di oggi passa nello Storico dell'esercizio (2.4).
- [ ] **1.5 Tipi di serie.** Dati sì (0.3), i w o, M. (`workout-set-types`)
  - Toccando il numero si apre il foglio: riscaldamento (R, giallo), normale (numero), cedimento (C, rosso), drop set (D, azzurro), rimuovi.
  - Fra una serie e il suo drop set il recupero non parte.
- [ ] **1.6 RPE.** Dati no, i w, S. (`how-to-calculate-rpe`)
  - Il campo `rpe` c'è già nel modello, nella sincronizzazione e nel backup: **manca solo l'interfaccia**.
  - Foglio con i valori 6, 7, 7,5, 8, 8,5, 9, 9,5, 10 e una riga che li spiega. Si accende dalle impostazioni, spento di base.
- [ ] **1.7 Superset.** Dati sì (0.2), i w o, M. (`what-are-supersets`)
  - Dal menu dell'esercizio «Aggiungi a superset», elenco con una barra di colore per gruppo, due o più esercizi, «Togli dal superset».
  - Dopo la spunta la pagina scorre da sola all'esercizio successivo del gruppo; il recupero parte alla fine del giro. Impostazione per spegnere lo scorrimento.
- [ ] **1.8 Note su tre livelli.** Dati sì (0.2), i w, M. (`exercise-notes`)
  - Fissata all'esercizio (compare sempre: altezza del sedile, presa), fissata alla scheda, solo di oggi. Il tipo si cambia dall'icona.
  - Oggi: `Exercise.notes` c'è ma nella sessione si legge solo aprendo «Muscoli», e l'allenamento ha una nota sola in fondo. Le note esistenti diventano «fissate all'esercizio».
- [ ] **1.9 Recupero sotto il nome.** Dati no, i w, S. (`workout-rest-timer`)
  - Si vede e si cambia dalla card («Recupero: 2:00»), compreso «spento» per il singolo esercizio. In corso, barra fissa in basso con −15, tempo, +15, Salta.
  - Oggi: si cambia solo da «Modifica macchinario» e la card del recupero sta in alto e scorre via. Per «spento» serve un valore nuovo, perché 0 oggi vuol dire «usa quello generale».
  - Da conservare: la percentuale dopo il riscaldamento.
- [ ] **1.10 Riscaldamento inserito in un colpo.** Dati sì, i w, M. (`warm-up-set-calculator`)
  - «Aggiungi riscaldamento» dal menu: peso di arrivo, passi modificabili (% e ripetizioni), anteprima dei pesi, «Inserisci». Le righe finiscono in cima alla tabella.
  - Oggi: 40, 60 e 80 % fissi (`Warmup.ramp`), da registrare uno alla volta. La formula diventa un'impostazione; l'arrotondamento al passo del macchinario resta il nostro, che è più preciso.
- [ ] **1.11 Dischi dalla tastiera.** Dati sì, i w, M. (`weight-plate-calculator`)
  - Tasto sopra la tastiera quando si scrive il peso: disegno della sbarra, dischi e sbarra da accendere e spegnere lì, peso più vicino se quello esatto non si può fare.
  - Oggi: calcolatore e disegno ci sono già (`Plates`, `PlateBarView`). Mancano le sbarre su misura con un nome (EZ, corta, trap bar) e i dischi su misura.
- [ ] **1.12 Menu dell'esercizio.** Dati no, i w, S.
  - Riordina (trascinando, al posto di Su e Giù), sostituisci, superset, riscaldamento, rimuovi. Sostituisci e rimuovi anche con serie già fatte, chiedendo conferma.
- [ ] **1.13 Più esercizi insieme.** Dati no, i w, S.
  - Nella scelta degli esercizi si possono segnare più voci e aggiungerle con un tocco.
- [ ] **1.14 Durata e pausa.** Dati sì, i w o, M.
  - Toccando la durata si cambiano tempo e ora di inizio, si mette in pausa e si riprende. Oggi la durata è solo fine meno inizio: serve il totale delle pause.
- [ ] **1.15 Record in diretta.** Dati no, i w, M. (`live-pr`)
  - Alla spunta, striscia in alto con esercizio e tipo di record: peso, 1RM stimato, volume della serie, ripetizioni, durata. Al posto del numero della serie compare il medaglione.
  - Oggi: c'è la festa «Nuovo massimale!» per un solo tipo di record. Gli altri si calcolano, non si salvano.
  - Hevy non festeggia la prima volta di un esercizio. Da fare **solo per la festa**: il record resta nello storico, altrimenti calerebbe la medaglia «Cacciatore di record».
- [ ] **1.16 Esercizi a tempo.** Dati sì (0.4), i w, M.
  - Cronometro dentro la riga, che alla fine scrive i secondi.
- [ ] **1.17 Impostazioni dall'allenamento.** Dati sì, i w, M. (`workout-settings`)
  - Le stesse impostazioni raggiungibili dalla sessione. Nuove: schermo sempre acceso (oggi non c'è né su iPhone né sul web), suono e volume del timer, volume di spunta e record, riscaldamento contato o no nelle statistiche, kg o lb per singolo esercizio.
- [ ] **1.18 Ridurre a icona.** Dati no, i w, S.
  - La freccia in alto lascia l'allenamento aperto, con una barra sopra le schede per tornarci da ogni pagina.

## Fase 2. Pagina dell'esercizio

Tre schede in alto: Riepilogo, Storico, Come si fa. Si apre toccando il nome, anche durante l'allenamento. (`exercise-performance`)

- [ ] **2.1 Grafico con metriche.** Dati no, i w, M.
  - Pillole sotto il grafico: peso massimo, 1RM stimato, miglior serie, volume della sessione, ripetizioni totali. Altre per corpo libero, durata e cardio. Intervallo in alto a destra, valore e data del punto toccato.
  - Oggi: il grafico mostra solo i record, quindi sale sempre e non fa vedere cali e periodi fermi. Va disegnato un punto per allenamento.
- [ ] **2.2 Record personali.** Dati no, i w, S.
  - Elenco con i migliori per tipo; il tocco apre l'allenamento in cui sono stati fatti. Oggi i record non portano all'allenamento, ma l'id è lo stesso della serie, quindi il legame c'è.
- [ ] **2.3 Record per ripetizioni.** Dati no, i w, S.
  - Tabella con il peso migliore per 1, 2, 3… ripetizioni.
- [ ] **2.4 Storico per allenamento.** Dati no, i w, S.
  - Una card per allenamento con nome, data e serie; il tocco lo apre. Oggi le serie sono raggruppate per mese e non si aprono.
- [ ] **2.5 Come si fa.** Dati no (catalogo), i w, L.
  - Istruzioni numerate, figura dei muscoli con principale e secondari, note fissate. Oggi solo 75 voci su 293 hanno una riga di note.
  - I passi vanno scritti da noi in italiano e inglese, partendo dagli esercizi più usati.
- [ ] **2.6 Livello di forza.** Dati sì, i w, M.
  - Solo panca, squat e stacco con bilanciere: principiante, intermedio, avanzato, élite secondo sesso, età e peso. Servono sesso ed età (facoltativi) e tabelle di riferimento con licenza libera. Per ultimo in questa fase.
- [ ] **Da conservare:** «Prossima volta», classifica con gli amici, linea a un arto, storico modificabile dei massimali inseriti a mano.

## Fase 3. Profilo e statistiche

- [ ] **3.1 «Me» come il profilo di Hevy.** Dati no, i w, M. (`gym-progress`, `user-profiles`)
  - In ordine: nome e numeri, grafico dell'attività per settimana con pillole Durata, Volume, Ripetizioni, quattro pulsanti (Statistiche, Esercizi, Misure, Calendario), poi i propri allenamenti dal più recente.
  - Oggi: una colonna lunga con nove card. Andranno divise così: volume nel grafico in alto, torta in Statistiche, griglia delle 14 settimane nel Calendario, peso in Misure, progressione nell'esercizio.
  - Da conservare in alto: serie di settimane, obiettivo e medaglie.
- [ ] **3.2 Ultimi 7 giorni.** Dati no, i w, S.
  - In cima a Statistiche: striscia dei giorni e figura fronte e retro con i muscoli lavorati.
- [ ] **3.3 Serie per muscolo.** Dati no, i w, M. (`sets-per-muscle-group-per-week`)
  - Grafico a più linee, due filtri (periodo; per settimana, mese, anno), elenco dei muscoli con casella, colore e totale. Banda verde con l'intervallo consigliato, come nel report dell'allenatore.
- [ ] **3.4 Radar.** Dati no, i w, M. (`muscle-group-workout-chart`)
  - Sei assi, uno per ognuno dei nostri sei gruppi; periodo attuale contro precedente; sotto, quattro riquadri con la differenza (allenamenti, durata, volume, serie). Sostituisce la torta, che conta i kg e quindi gonfia le gambe.
- [ ] **3.5 Mappa del corpo per settimana.** Dati no, i w, M. (`training-chart`)
  - Frecce per cambiare settimana, figura più scura dove si è lavorato di più, serie per muscolo sotto.
- [ ] **3.6 Esercizi principali.** Dati no, i w, S. (`gym-performance`)
  - I più fatti nel periodo con il numero di volte; il tocco apre l'esercizio.
- [ ] **3.7 Progressi per esercizio.** Dati no, i w, S. (`workout-plan-generator`)
  - Elenco con mini grafico ed etichetta «in crescita» o «stabile». Prende il posto di «Cresciuti di più».

I calcoli vanno in `common/stats.ts` e `Peak/Utils/Stats.swift` insieme, con una fixture nuova (`common/fixtures/stats.json`). Componenti nuovi: radar e grafico a più linee, uno per iPhone e uno per web.

## Fase 4. Calendario e storico

- [ ] **4.1 Calendario.** Dati no, i w, M. (`gym-consistency`)
  - Mese (cerchi pieni con il nome dell'allenamento sotto), anno (12 mesi piccoli), più anni. In testata serie di settimane e giorni di riposo. Il tocco apre l'allenamento, anche se sono due nello stesso giorno. Sostituisce la griglia delle 14 settimane, che non si tocca.
- [ ] **4.2 Allenamento in una data passata.** Dati no, i w, M.
  - Toccando un giorno vuoto. Oggi non si può fare né su iPhone né sul web. Dipende da 0.5.
- [ ] **4.3 Menu di un allenamento concluso.** Dati no, i w, S. (`best-way-to-track-workouts`)
  - Salva come scheda, copia (ne avvia uno nuovo con gli stessi dati), modifica, condividi, elimina. La modifica comprende data, ora e durata.
- [ ] **4.4 Dettaglio di un allenamento concluso.** Dati no, i w, M. (`track-workouts`)
  - Pagina da leggere: tempo, volume, serie, record, divisione dei muscoli in percentuale, medaglione accanto alle serie record. Oggi si apre la stessa pagina della sessione.
- [ ] **4.5 Primo giorno della settimana.** Dati sì, i w, S.
  - Lunedì, domenica o sabato. Le settimane di Peak partono sempre da lunedì: l'impostazione vale per il calendario, non per serie e obiettivo, che cambierebbero all'indietro.

## Fase 5. Misure e foto

- [ ] **5.1 Misure.** Dati sì, i w s, L. (`track-body-measurements`)
  - Una voce per data, tutto facoltativo: peso, massa grassa %, massa magra, collo, spalle, petto, vita, addome, fianchi e, a destra e a sinistra, bicipite, avambraccio, coscia, polpaccio. I campi vuoti mostrano in grigio l'ultimo valore.
  - Un grafico con una pillola per misura, storico, voci modificabili.
  - Documento nuovo `measurement`, con le lunghezze in cm nei dati. **Il peso resta dov'è** (`BodyWeightEntry`): la pagina legge da entrambi, così Salute e storico non cambiano.
- [ ] **5.2 Media settimanale del peso.** Dati no, i w, S.
  - Linea della media accanto alle pesate.
- [ ] **5.3 Foto dei progressi.** Dati sì, i w s, L. (`progress-photos`)
  - Una per voce, galleria con le date, vista singola o due a confronto affiancate, sostituisci, elimina (le misure restano), condividi.
  - Private: mai visibili agli amici. Sull'account solo se si accende l'opzione.
  - **Prima cosa da fare**: il server cancella le foto che non sono legate a un esercizio (`sweepPhotos` in `server/store.ts`). Senza correggerlo le foto dei progressi sparirebbero. Vanno rivisti anche i limiti: 500 foto per utente e 1 MB l'una.
- [ ] **5.4 Peso corporeo negli esercizi.** Dati no, i w, S.
  - Negli esercizi a corpo libero il volume usa il peso del giorno, con «Aggiorna peso» nel menu. Vale solo per gli esercizi passati al tipo nuovo, così volume e medaglie già presi non cambiano.

## Fase 6. Schede e libreria

Corrispondenza: la «cartella» di Hevy è la nostra scheda (`WorkoutProgram`), la «routine» è il nostro giorno (`WorkoutTemplate`). Il giorno fisso della settimana e l'icona li abbiamo solo noi e restano.

- [ ] **6.1 Pagina Allenamento.** Dati no, i w, M. (`gym-routines`)
  - In ordine: avvia vuoto, nuova scheda ed esplora, schede che si aprono e si chiudono, un riquadro per giorno con gli esercizi in una riga e il pulsante per iniziare. La montagna resta in cima, più bassa. Lo storico passa in «Me» e nel Calendario.
- [ ] **6.2 Giorno con una riga per serie.** Dati sì (0.1, 0.2), i w, L. (`exercise-programming-options`)
  - Stessa tabella dell'allenamento: tipo, peso, ripetizioni o intervallo, durata; per esercizio recupero, nota, superset, riscaldamento. Oggi c'è un solo obiettivo per esercizio.
- [ ] **6.3 Riordinare trascinando.** Dati no, i w, M.
  - Esercizi nel giorno, giorni nella scheda e da una scheda all'altra. Duplica un giorno e una scheda.
- [ ] **6.4 Programmi pronti.** Dati no, i w s, L. (`gym-workout-routines`)
  - Pagina «Esplora» con filtri livello, obiettivo e attrezzatura, e categorie (a casa, in viaggio, solo manubri, elastici, corpo libero, cardio). Si salva tutto il programma o un giorno solo.
  - Contenuti nostri: 8-10 programmi classici (full body, push/pull/legs, upper/lower) per iniziare, in un JSON letto da iPhone e web come il catalogo.
- [ ] **6.5 Filtri nella scelta degli esercizi.** Dati no (catalogo), i w, M. (`exercise-library`)
  - Attrezzo e muscolo, recenti in cima, icona che apre le statistiche. Oggi c'è solo la ricerca e il filtro per gruppo. L'attrezzo non è nel catalogo: si ricava dal pittogramma e si controlla a mano.
- [ ] **6.6 Cardio ed elastici nel catalogo.** Dati no (catalogo), i w, M.
  - Nel catalogo di oggi non ci sono né macchine da cardio né esercizi con gli elastici. Tapis roulant, cyclette, ellittica e vogatore hanno senso solo dopo 0.4.
- [ ] **6.7 Esercizio personalizzato.** Dati sì (0.4), i w, M. (`custom-exercises`)
  - Tipo di esercizio, attrezzo, un muscolo principale e più secondari, duplica un esercizio esistente senza copiarne lo storico. Foto e muscoli ci sono già.
- [ ] **6.8 Aggiornare la scheda a fine allenamento.** Dati no, i w, S.
  - Dire cosa è cambiato («Hai aggiunto 2 serie») con «Aggiorna» e «Tieni l'originale». Oggi si chiede solo se cambiano gli esercizi o il loro ordine, non le serie.

## Fase 7. Fine allenamento e report

- [ ] **7.1 Pagina di salvataggio.** Dati sì, i w s, M. (`workout-log`, `gym-selfie-footage`)
  - Nome, durata, volume, serie, data e ora modificabili, fino a 3 foto, descrizione, chi può vederlo, invio a Salute, aggiornamento della scheda. I video no: peserebbero troppo sul server.
  - Se ci sono righe non spuntate si avvisa che non verranno salvate.
- [ ] **7.2 Riepilogo a schede.** Dati no, i w, M.
  - «Il tuo 472° allenamento», poi schede da scorrere: record, ultimi 7 giorni, muscoli e numeri, esercizi, paragone del peso sollevato con un oggetto. Restano settimana, obiettivo e medaglie di Peak.
- [ ] **7.3 Condividere come immagine.** Dati no, i w, M. (`shareable`)
  - Ogni scheda diventa un'immagine con sfondo chiaro, scuro o trasparente. Su iPhone `ImageRenderer`, sul web `canvas` e condivisione di sistema. Oggi nel riepilogo non si condivide nulla.
- [ ] **7.4 Report del mese.** Dati no, i w, L. (`monthly-report`)
  - Sul mese appena finito: barre degli ultimi 12 mesi con pillole, quattro riquadri con la differenza, record, calendario, radar contro il mese prima, serie per muscolo, esercizi principali, condividi. Avviso in «Allenamento» a inizio mese e voce in Statistiche.
- [ ] **7.5 Riepilogo dell'anno.** Dati no, i w, L. (`year-in-review`)
  - A dicembre, con almeno 12 allenamenti: schede a tutto schermo con primo e ultimo allenamento, totali, calendario, serie più lunga, mese migliore, muscoli, esercizi, record. Salvabili come immagini. Il video si lascia stare.

## Fase 8. Fuori dall'app

- [ ] **8.1 Serie dalla schermata di blocco.** Dati no, i, L. (`live-activity`)
  - «Serie 2 di 6», peso per ripetizioni e spunta; in recupero barra, −15, +15, Salta, e sotto la serie che viene dopo.
  - Oggi la Live Activity c'è ma si guarda soltanto. Servono azioni eseguite dall'app (`LiveActivityIntent`, da iOS 17, la nostra versione minima). Dipende da 0.1: senza serie previste non c'è niente da spuntare.
- [ ] **8.2 Widget.** Dati no, i, L. (`home-screen-widgets`)
  - Ultimi 7 giorni, calendario del mese, numeri della settimana, giorno di oggi, avvio rapido, schede, serie di settimane, ore di riposo.
  - Serve uno spazio condiviso fra app ed estensione (App Group), che oggi non c'è. **Da provare per primo con AltStore**, che ha già creato problemi con Salute. L'entitlement va anche in `docs/apps.json`.
- [ ] **8.3 Battito.** Dati sì, i w o s, L. (`hevy-heart-rate`)
  - Nel dettaglio: battito medio, minimo e massimo, calorie, grafico con gli esercizi sotto.
  - Oggi il Watch legge battito e calorie ma a fine allenamento butta tutto. Passo 1: mandare all'iPhone media, massimo, calorie e un campione ogni 10-15 secondi. Passo 2, facoltativo: fasce Bluetooth.
- [ ] **8.4 Watch allineato.** Dati sì, o, M.
  - Tipo di serie, superset, riga successiva già compilata, pausa. I messaggi nuovi devono restare leggibili da un Watch non aggiornato.

## Fase 9. Amici

Peak ha amicizie reciproche, non un pubblico. Si prende quello che ha senso fra persone che si conoscono.

- [ ] **9.1 Allenamenti degli amici.** Dati sì, i w s, L. (`content-feed`, `social-features`)
  - Elenco con nome, numeri, primi tre esercizi e «vedi gli altri». Oggi si vedono solo i record degli ultimi 14 giorni.
  - **Cambia quello che gli altri vedono di te.** Ogni allenamento ha una visibilità (amici o solo io), quelli già fatti restano privati e la prima volta si chiede. Le foto seguono la stessa regola.
- [ ] **9.2 Mi piace e commenti.** Dati sì, i w s, M.
  - Con le notifiche. Servono tabelle nuove sul server, fuori dai documenti personali.
- [ ] **9.3 Allenamento di un amico.** Dati no, i w s, M. (`athlete-workouts`)
  - Dettaglio, salva come scheda, copia. La copia di una scheda c'è già.
- [ ] **9.4 Profilo.** Dati no, i w s, M. (`user-profiles`)
  - Grafico dell'attività, schede, allenamenti, confronta, notifiche per persona.
- [ ] **9.5 Confronto.** Dati no, i w s, M. (`workout-comparison`)
  - Radar a due, allenamenti, tempo, volume; per ogni esercizio in comune barre di 1RM, peso massimo e miglior serie con la differenza. Scelta del periodo.
- [ ] **9.6 Classifiche.** Dati no, i w s, S. (`gym-leaderboard`)
  - Le nostre coprono già tutto il catalogo. Da aggiungere: elenco degli esercizi in classifica in Statistiche e il tocco che apre l'allenamento del record, se è visibile.
- [ ] **9.7 Condividere una scheda.** Dati sì, i w s, M. (`share-folders-routines`)
  - Link a un giorno o a una scheda intera, apribile anche da chi non è amico, e immagine.

## Fase 10. Allenatore automatico

- [ ] **10.1 Programma generato.** Dati sì, i w, L. (`workout-plan-generator`)
  - Domande: livello, obiettivo, attrezzatura, giorni, durata, muscoli da curare. Il primo avvio di Peak ne fa già alcune (giorni, gruppi, macchinari) e crea una scheda: si parte da lì. Regole scritte in `common/` e `Peak/Model`, niente intelligenza artificiale.
- [ ] **10.2 Carico che sale da solo.** Dati no, i w, S.
  - La regola è già la nostra doppia progressione. Da aggiungere: etichetta «Peso aumentato» o «In apprendimento» accanto al recupero, con la spiegazione al tocco.
- [ ] **10.3 Sostituzioni.** Dati sì, i w, M.
  - Quattro alternative per gli stessi muscoli, solo per oggi o per sempre, «non proporre più».
- [ ] **10.4 Report del programma.** Dati no, i w, M.
  - Obiettivo settimanale, esercizi in crescita, radar, serie contro intervallo consigliato, peso medio.
- [ ] **10.5 Scarico e varietà.** Dati sì, i w, M.
  - Settimana di scarico ogni 6 (−40 %), spenta di base; rotazione degli esercizi a blocchi.

## Fase 11. Primo avvio

Dalle schermate del primo avvio di Hevy (8 dicembre 2026). Si prende disposizione e comportamento, non testi, icone o immagini. Il primo avvio di oggi (giorni, gruppi, macchinari, scheda pronta) resta: diventa il ramo «da solo».

- [ ] **11.1 Presentazione.** Dati no, i w, S.
  - Tre pagine scorrevoli dopo il benvenuto (registrare le serie, vedere i progressi, gli amici) con puntini e «Salta», disegni nostri fatti in codice. In fondo «Sei pronto» prima di entrare nell'app.
- [ ] **11.2 Unità.** Dati no, i w, S.
  - Peso kg/lb (`unit`) e lunghezze cm/in (`lengthUnit`): impostazioni che esistono già, scelte all'inizio.
- [ ] **11.3 Chi sei.** Dati sì, i w s, M.
  - Sesso e anno di nascita (esistono già, servono al livello di forza 2.6), altezza (impostazione nuova, in cm), peso corporeo (una misura della fase 5, in kg). Ognuna si può saltare, con «restano privati»: non escono mai verso gli amici.
- [ ] **11.4 Apple Salute.** Dati no, i, S.
  - Solo iPhone: una pagina che chiede il permesso e poi precompila sesso, nascita, altezza e peso con «presi da Salute».
- [ ] **11.5 Da solo o guidato.** Dati no, i w, M.
  - «Costruisco da solo» porta al primo avvio di oggi; «Voglio essere guidato» porta alle domande dell'allenatore (10.1) e alla scheda generata. Un percorso solo, niente domande ripetute.
- [ ] **11.6 Come ci hai conosciuto.** Dati sì, i w s, S.
  - Domanda facoltativa con «Salta»; la risposta va sul server e i conteggi si vedono nella pagina admin.
- [ ] **11.7 Amici e benvenuto.** Dati sì, i w s, S.
  - Nel primo avvio «Trova amici» con il link d'invito che esiste già (niente rubrica). In Amici una lettera di benvenuto dell'autore di Peak, chiudibile, con il pulsante per aggiungerlo come amico.
- [ ] **11.8 Completa il profilo.** Dati no, i w, S.
  - In Me un riquadro «Profilo completo al N %» finché mancano dati di 11.2-11.3; apre le stesse pagine. Serve anche a chi ha già l'account e il primo avvio non lo rivede.

## In fondo alla lista

Si possono fare, ma rendono poco rispetto al lavoro. Da decidere quando il resto c'è.

- [ ] **Collegamento a Claude e ChatGPT** (`hevy-claude`, `hevy-chatgpt`): un accesso al server per leggere lo storico e creare schede. Richiede permessi revocabili e un'attenzione in più alla sicurezza.
- [ ] **Strava** (`strava-integration`): invio degli allenamenti. Serve registrare l'app presso Strava.
- [ ] **Palestre** (`gyms`): etichetta della palestra sull'allenamento e numeri per palestra. Utile se ti alleni in posti con macchinari diversi.

## Cosa non prendere

- **Coach e piattaforma per allenatori** (`strength-coach`, `trainer-platform`): sono un prodotto a parte, per professionisti con clienti.
- **Bacheca di sconosciuti e atleti consigliati** (`discovery-feed`): servono migliaia di utenti.
- **Emoji nei commenti**: in Peak l'interfaccia non ne usa.
- **Dal primo avvio di Hevy**: abbonamento, email promozionali, consenso alla pubblicità, rubrica dei contatti, atleti suggeriti, accesso con Apple o Google (l'accesso è già quello di yrb4g.com).

## Cosa Peak ha in più e resta

Obiettivo settimanale e medaglie, carico consigliato, linea a un arto, peso per lato, carico senza sbarra, recupero ridotto dopo il riscaldamento, arrotondamento al passo del macchinario, giorno fisso della settimana, foto del proprio macchinario, classifica su tutto il catalogo, uso del Watch con la corona, backup in un file.

---

## Regole per non perdere dati

1. **Copia prima di iniziare.** Backup JSON dall'iPhone e copia del database del server.
2. **Solo aggiunte.** Nessun campo esistente cambia nome o significato. Ogni campo nuovo ha un valore predefinito che lascia tutto com'è oggi.
3. **iPhone.** Ogni cambio ai modelli segue le regole scritte in `Peak/Store/PeakSchema.swift` e si prova sull'iPhone con una copia del backup, dopo il tuo OK.
4. **App vecchie ancora in giro.** Chi non ha aggiornato rimanda i documenti senza i campi nuovi.
   - Il server li conserva solo per le chiavi in `KEEP_IF_ABSENT`, e solo al primo livello del documento.
   - Il piano e le righe delle schede sono un elenco **dentro** il documento: un iPhone vecchio che tocca una scheda cancellerebbe serie previste, note e superset. Va aggiunta la stessa protezione riga per riga, con un test, **prima** di rilasciare la fase 1.
5. **Documenti nuovi.** Un server non aggiornato rifiuta i tipi che non conosce (`measurement`). Si rilascia sempre prima il server.
6. **Backup.** Ogni dato nuovo entra subito anche nel file di backup, su iPhone e server, come campo facoltativo: i file vecchi devono restare leggibili.
7. **Foto.** Correggere la pulizia del server prima di caricare la prima foto che non sia di un macchinario.
8. **Numeri già guadagnati.** Medaglie, serie di settimane, volume e record di oggi devono dare lo stesso risultato prima e dopo. Si controlla con una copia dei dati veri.

## Come si lavora

- Ramo `feature/hevy` da `main`. Commit piccoli, uno per voce, citando il numero (es. «1.2 tabella delle serie»).
- Ogni voce si fa su iPhone e web insieme, con i test e i controlli elencati in `CLAUDE.md`.
- Una fase si chiude quando l'hai provata. Poi si può unire e rilasciare senza aspettare le altre.
- A voce finita si mette la spunta qui; lo stato del lavoro in corso resta in `HANDOFF.md`.

## Da decidere

| Domanda | Proposta |
|---|---|
| La montagna in cima ad «Allenamento»? | Resta, più bassa |
| La torta dei kg per gruppo? | Via, al suo posto radar e serie per muscolo |
| Foto dei progressi sull'account? | Solo se accendi l'opzione |
| Allenamenti visibili agli amici? | Quelli vecchi mai, i nuovi si chiede una volta |
| Quanto contano i muscoli secondari? | Mezza serie |

## Le 51 pagine e dove sono finite

| Pagina di Hevy | Voci |
|---|---|
| [gym-progress](https://www.hevyapp.com/features/gym-progress/) | fasi 2-5, 3.1 |
| [gym-performance](https://www.hevyapp.com/features/gym-performance/) | 3.2, 3.6 |
| [monthly-report](https://www.hevyapp.com/features/monthly-report/) | 7.4 |
| [muscle-group-workout-chart](https://www.hevyapp.com/features/muscle-group-workout-chart/) | 3.4 |
| [sets-per-muscle-group-per-week](https://www.hevyapp.com/features/sets-per-muscle-group-per-week/) | 0.6, 3.3 |
| [training-chart](https://www.hevyapp.com/features/training-chart/) | 3.5 |
| [track-body-measurements](https://www.hevyapp.com/features/track-body-measurements/) | 5.1, 5.2, 5.4 |
| [progress-photos](https://www.hevyapp.com/features/progress-photos/) | 5.3 |
| [exercise-performance](https://www.hevyapp.com/features/exercise-performance/) | fase 2 |
| [gym-consistency](https://www.hevyapp.com/features/gym-consistency/) | 4.1, 4.2, 4.5 |
| [best-way-to-track-workouts](https://www.hevyapp.com/features/best-way-to-track-workouts/) | 4.2, 4.3 |
| [year-in-review](https://www.hevyapp.com/features/year-in-review/) | 7.5 |
| [track-workouts](https://www.hevyapp.com/features/track-workouts/) | fase 1, 4.4 |
| [start-empty-workout](https://www.hevyapp.com/features/start-empty-workout/) | 1.1, 1.3, 1.12-1.14, 1.18 |
| [exercise-notes](https://www.hevyapp.com/features/exercise-notes/) | 1.8 |
| [workout-rest-timer](https://www.hevyapp.com/features/workout-rest-timer/) | 1.9 |
| [how-to-write-sets-and-reps](https://www.hevyapp.com/features/how-to-write-sets-and-reps/) | 0.1, 1.2, 1.4 |
| [workout-set-types](https://www.hevyapp.com/features/workout-set-types/) | 0.3, 1.5 |
| [track-exercises](https://www.hevyapp.com/features/track-exercises/) | 1.2, 1.4 |
| [warm-up-set-calculator](https://www.hevyapp.com/features/warm-up-set-calculator/) | 1.10 |
| [weight-plate-calculator](https://www.hevyapp.com/features/weight-plate-calculator/) | 1.11 |
| [how-to-calculate-rpe](https://www.hevyapp.com/features/how-to-calculate-rpe/) | 1.6 |
| [what-are-supersets](https://www.hevyapp.com/features/what-are-supersets/) | 0.2, 1.7 |
| [workout-log](https://www.hevyapp.com/features/workout-log/) | 6.8, 7.1, 7.2 |
| [live-pr](https://www.hevyapp.com/features/live-pr/) | 1.15 |
| [live-activity](https://www.hevyapp.com/features/live-activity/) | 8.1 |
| [hevy-heart-rate](https://www.hevyapp.com/features/hevy-heart-rate/) | 8.3 |
| [social-features](https://www.hevyapp.com/features/social-features/) | fase 9 |
| [shareable](https://www.hevyapp.com/features/shareable/) | 7.3 |
| [gym-leaderboard](https://www.hevyapp.com/features/gym-leaderboard/) | 9.6 |
| [gyms](https://www.hevyapp.com/features/gyms/) | in fondo alla lista |
| [content-feed](https://www.hevyapp.com/features/content-feed/) | 9.1, 9.2 |
| [athlete-workouts](https://www.hevyapp.com/features/athlete-workouts/) | 9.3 |
| [user-profiles](https://www.hevyapp.com/features/user-profiles/) | 3.1, 9.4 |
| [workout-comparison](https://www.hevyapp.com/features/workout-comparison/) | 9.5 |
| [discovery-feed](https://www.hevyapp.com/features/discovery-feed/) | non si prende |
| [share-folders-routines](https://www.hevyapp.com/features/share-folders-routines/) | 9.7 |
| [gym-selfie-footage](https://www.hevyapp.com/features/gym-selfie-footage/) | 7.1 (foto sì, video no) |
| [strava-integration](https://www.hevyapp.com/features/strava-integration/) | in fondo alla lista |
| [strength-coach](https://www.hevyapp.com/features/strength-coach/) | non si prende |
| [trainer-platform](https://www.hevyapp.com/features/trainer-platform/) | non si prende |
| [workout-settings](https://www.hevyapp.com/features/workout-settings/) | 1.17 |
| [workout-plan-generator](https://www.hevyapp.com/features/workout-plan-generator/) | 3.3, 3.7, fase 10 |
| [hevy-chatgpt](https://www.hevyapp.com/features/hevy-chatgpt/) | in fondo alla lista |
| [hevy-claude](https://www.hevyapp.com/features/hevy-claude/) | in fondo alla lista |
| [gym-routines](https://www.hevyapp.com/features/gym-routines/) | 6.1, 6.3 |
| [gym-workout-routines](https://www.hevyapp.com/features/gym-workout-routines/) | 6.4 |
| [exercise-library](https://www.hevyapp.com/features/exercise-library/) | 6.5, 6.6 |
| [custom-exercises](https://www.hevyapp.com/features/custom-exercises/) | 0.4, 6.7 |
| [exercise-programming-options](https://www.hevyapp.com/features/exercise-programming-options/) | 0.4, 6.2 |
| [home-screen-widgets](https://www.hevyapp.com/features/home-screen-widgets/) | 8.2 |

Testo letto per intero su tutte le pagine. Schermate guardate: circa 70, quelle delle funzioni principali. Le altre si guardano quando si fa la voce corrispondente.
