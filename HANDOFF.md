# Notte di prove su Peak (22 dicembre 2026) — rilasciata come 3.5.1 (build 18)

- **Corretto e provato nel browser** (utenti e DB finti): primo avvio (doppio tocco, ricarica a meta', ritorno indietro dopo l'allenatore, dati gia' presenti su un altro dispositivo, due persone sullo stesso browser), login yG (cookie bloccati, corpo `null`, testi tradotti), pesi oltre 2000 kg, tempi `h:mm:ss`, numero di superset rimasto solo, massimali a tempo/distanza (`setText`, `ExerciseText.max`).
- **Corretto, provato solo con i test**: `editTimes` (inizio dopo la fine, fine nel futuro; fixture `duration.json`). Tutta la parte iPhone ha solo typecheck e `check_records`.
- **Amici**: classifica, novita' e attivita' si aggiornano subito quando cambia l'elenco degli amici; gli allenamenti tornati privati e quelli di chi non e' piu' amico spariscono dal feed (web e `SocialStore` su iPhone).
- **Altro corretto**: doppio tocco su «Salva il programma» (Esplora, allenatore, scheda condivisa), backup rotto riconosciuto come non valido, link di invito tagliati, etichette tradotte delle icone, nome cercato nel catalogo riportato nel macchinario personalizzato (web e iPhone), numero tagliato sul podio basso.
- **Provato senza difetti**: login con yG spento e lento, commenti e mi piace (raffica, senza rete, eliminazione), avvisi silenziati, confronto, schede condivise e revocate, calendario, report e immagini, pesate, foto, timer di recupero, «Stai ancora allenandoti?», allenatore rifatto, nomi lunghi a 320 px in spagnolo, 1280 px.
- **Non provato**: niente su un iPhone vero ne' nel simulatore; Watch, Salute, notifiche push reali, pagina «Accessi di Peak» (sta su yrb4g.com).
- **Rilascio**: `main` = `0a2b34b`, backup `pre-release-20261222-105515.db` in `/root/peak-backups/` e `~/Backups/peak/`, blue aggiornata e attiva, green resta su `11ec8e8` per tornare indietro. App iPhone: tag `v3.5.1`.
- **Prossimo passo**: provare sull'iPhone vero i link `peak://`, la ripresa del primo avvio e il peso chiesto una volta sola: l'app esce senza essere stata provata su un telefono.

# Radar e selettore delle gambe (18 dicembre 2026) — in produzione

- **Radar**: gli assi a zero stanno su un anello all'8% invece che al centro (la forma non collassa piu' in spigoli), niente pallino sugli zeri. Web `Radar.svelte`, iPhone `RadarChart.swift`.
- **Uno o due arti**: selettore anche su `leg-press-calf-raise`, `standing-calf-machine`, `seated-calf-machine`, `hip-thrust-machine`, `glute-machine`, `hack-squat`. Fixture condivisa `common/fixtures/limbs.json` (Swift: `Limbs.swift` ora e' puro e lo prova `check_records`; le estensioni sui modelli sono in `LimbsModel.swift`). Vale solo per i macchinari senza scelta salvata: gabrieleforghieri ha «both» salvato su glute machine, hip thrust machine, standing calf e due hack squat (0 serie), da cambiare nell'editor.
- **Rilascio**: `main` = `11ec8e8` (merge con consenso e note delle release), backup `pre-release-20261218-003428.db` in `/root/peak-backups/` e `~/Backups/peak/`, green aggiornata e promossa (attiva), blue resta su `9894297` per tornare indietro. iPhone: serve una build nuova (non installata).

# Record, oro e Push 2 (11 dicembre 2026)

- **iPhone: coriandoli, striscia e medaglia del record non partivano**: `RecordService.liveRecords` contava anche i record automatici («Da allenamento»), e quello della serie appena fatta nasce prima del controllo: la serie «batteva» sé stessa e non era mai un record. Ora conta solo i massimali scritti a mano (come il web, `!isAuto`). Non provato sul telefono (solo typecheck); il web l'ho provato in headless: canvas dei coriandoli e striscia partono.
- **Serie record in oro**: la riga di una serie che batte un record e' dorata (web `ExerciseTable.svelte`, iPhone `SessionRow`/`ExerciseTableCard`), con medaglia e lampo in oro. Vale nella sessione in corso.
- **Push 2 del 9 dicembre recuperato in produzione**: aveva 9 serie scritte nelle righe ma mai spuntate (tabella con «Aggiungi serie» che aggiungeva solo una riga grigia; «Termina» le ha scartate). Ricreate come serie con l'uuid della riga (`/api/sync`, orari stimati dentro la sessione); backup `pre-push2-recovery-20261211-005557.db` in `/root/peak-backups/` e `~/Backups/peak/`. Ora il foglio e' il predefinito: «Aggiungi serie» registra subito; la tabella da spuntare resta come scelta.

# Correzioni dall'uso (10 dicembre 2026, sera)

- **Uno o due arti**: il selettore «2 | 1» resta solo sui macchinari (leg extension/curl/press, curl machine); manubri e cavi non lo hanno piu' (il peso e' gia' quello di un manico). `dumbbell-row`, i tre kickback e `leg-curl-cable` sono «sempre un arto». Regola in `common/domain.ts` e `Limbs.swift`; dati vecchi: le serie con `singleArm` su quegli esercizi ora finiscono sulla linea unica (nessun dato toccato). Hevy: non ho potuto verificare come tratta i singoli arti (ricordo: nessun selettore, voci separate nel catalogo). Restano «both» ma a una gamba per natura: affondi, step up, squat bulgaro, pistol (decisione dell'utente: solo i casi evidenti).
- **Fine allenamento, una schermata sola**: «Termina» chiude e salva subito e apre il riepilogo, che ora ha «Dettagli» (nome, descrizione, foto, chi lo vede, salvataggio automatico) e «Aggiornare il giorno?». La pagina `SaveWorkout`/`SaveWorkoutView` resta solo per «Modifica i dettagli» (inizio e durata) e ha un solo «Salva» (era doppio, anche su iPhone). Non provato a occhio: il browser di prova non era collegato; web con `svelte-check`, iPhone solo typecheck. Da provare: «Termina» dal telefono e dal Watch, domanda sulla visibilita' la prima volta, foto aggiunte dal riepilogo.

- **Allenamento vuoto**: il tasto «Termina» e' grigio e spento finche' l'allenamento non ha almeno una serie registrata (web `SessionHeader.svelte`, iPhone `SessionHeader.swift`); niente dialogo (accanto c'e' gia' «Elimina»). Dal Watch il comando «Termina» su un allenamento vuoto viene ignorato (`WatchBridge`). Cosi' niente settimana, serie di settimane o medaglie per un allenamento vuoto. I 4 allenamenti vuoti gia' chiusi in produzione (gab, Stefano, federicobuffagni, francescosalerno) sono stati eliminati il 10 dicembre sera, uno alla volta, con backup `pre-delete-*.db` in `/root/peak-backups/` e una sessione temporanea per utente tramite `/api/sync` (tombstone).

# Correzioni dalla produzione (10 dicembre 2026)

- **Animazioni non visibili in produzione**: causa trovata, niente da correggere nel codice. Prod (verde) gira `main` a `1d134ef`, che non ha i 5 commit delle animazioni (solo su `feature/hevy`); le GIF (430 file) sono GIA' in `data/animations` di prod. Serve il rilascio: merge di `feature/hevy` in `main`, push, riavvio del container (smistatore), poi aggiornare la versione dalla pagina Versioni; sull'iPhone serve una build nuova. FATTO il 10 dicembre: backup (`/root/peak-backups/pre-release-20261210-112435.db` + copia in `~/Backups/peak/`), `main` e `feature/hevy` a `849d6bf` su GitHub, container riavviato (smistatore nuovo). Restano a mano: dalla pagina Versioni «Aggiorna» la versione nuova e poi «Promuovi»; sull'iPhone `./scripts/install_device.sh` (il telefono era non raggiungibile).
- **Animazioni, seconda tornata** (10 dicembre, sera): `scripts/animation-review.ts` genera una pagina locale per scegliere le GIF; scelte 97 voci in piu' (320 su 490, `common/animations.json`). Le GIF nuove (73 + miniature) sono gia' copiate su prod (`animations/` = 576 file; backup `pre-animations2-20261210-150200.db`). La mappa e' nel codice: serve «Aggiorna» e «Promuovi» dalla pagina Versioni. Voci ancora senza animazione: 170.
- **Catalogo ripulito** (10 dicembre, sera): tolte 14 voci (riscaldamento, stretching, yoga, pilates, HIIT, aerobica, nuoto, sci, snowboard, pattinaggio, boxe, arrampicata, escursionismo, cane a testa in giu') da `catalog.json`, `howto.json`, `catalog-muscles.txt`. Nessuna era usata nei dati di prod (backup del 10 dicembre) ne' nelle schede pronte. Il server serve il catalogo dal repo: serve il rilascio; l'iPhone lo ha nel bundle: serve una build nuova. Tenute (da dire se vanno tolte): burpee, ginocchia alte, jumping jack, corde oscillanti, scatti, corsa, camminata, ciclismo, vogatore, ski erg.
- **Medaglie piu' difficili** (10 dicembre, sera): soglie alzate (oro = 365 allenamenti, 52 settimane, 1.000 t, 200 kg di 1RM...) e due medaglie nuove, «Serie» e «Sessione pesante»: 9 traguardi, 27 livelli. `common/medals.ts` + `Peak/Model/Medals.swift` con fixture `common/fixtures/medals.json` (letta anche da `check_records`). `Motivation` spostata in `Peak/Model/Motivation.swift` per compilare `Medals.swift` da solo. I due input nuovi li calcolano `medalinfo.ts`, `HomeStats` e `Medals.at`. Le medaglie gia' prese si ricalcolano: alcune livelli scendono. Scheda «amici» nel profilo spostata sotto i pulsanti delle sezioni (web e iPhone).
- **Report dell'anno**: sul web l'avviso si segnava come visto solo con la X; ora anche aprendolo (iPhone lo faceva gia'). Resta nelle Statistiche.
- **Foglio o tabella** (`web/src/lib/entry.svelte.ts`, `AppSettings.entryMode`): per dispositivo, NON sincronizzato (nessun campo nuovo nel formato), predefinito il foglio. Foglio = righe da toccare + `AddSetSheet`, «Scorso» a due pagine (`PrevPager`, `prevPager` in Swift). Riga prevista dalla scheda: il foglio si apre coi suoi valori e la riempie (`materialize` prima di scrivere: l'id di una riga virtuale cambia); senza righe o finite: serie libera. Solo per peso x ripetizioni; le altre misure restano in tabella. Provato sul web (headless); iPhone solo typecheck.
- **Note e Recupero** solo nei tre puntini dell'esercizio (web `tool`, iPhone menu); tolti la riga «Aggiungi nota» e «Recupero: m:ss».
- **«Stai ancora allenandoti?»**: regola `common/still-working.ts` / `Peak/Model/StillWorking.swift` con fixture (3 ore dall'ultima serie, un «si'» rinvia di 3 ore). iPhone: notifica locale quando l'app va in secondo piano (solo se il permesso c'e' gia', lo chiede il recupero) e avviso all'apertura. Web: solo avviso all'apertura. Una notifica a pagina chiusa sul web richiede il Web Push con un secondo tipo di avviso (colonna nuova in `push_subs` e testo nel service worker): non fatto.

# Spagnolo, in tre passaggi (9 dicembre 2026)

Stima e simulazione: un telefono spagnolo oggi riceve l'interfaccia in inglese (`Lang.code(for:)` ricade sull'inglese) e la ricerca non trova i termini spagnoli. Si procede in quest'ordine, uno finito e controllato prima del successivo; revisione di un madrelingua prima del rilascio.

1. **Solo ricerca spagnola** (FATTO nel catalogo, `npm test` 461 passati; manca la prova di ricerca sul telefono): sinonimi spagnoli nel campo `alias` dei 490 esercizi di `common/catalog.json` («sentadilla», «press de banca», «mancuernas»). Nessun formato nuovo; l'interfaccia resta in inglese. Controllo: `npm test` (nomi unici dopo `norm`), prova di ricerca spagnola sul telefono.
2. **Interfaccia in spagnolo** (FATTO nel codice, da provare a occhio: web nel browser e iPhone Prova con `-AppleLanguages "(es)"`): terza lingua `es`. Web: `es.json` (1449 voci), `i18n.ts` (`Lang`, `pick`, `locale es-ES`), Impostazioni con tre pulsanti, `check-i18n.mjs` controlla en e es (e i segnaposto), `welcome.js`. iPhone: `Lang.supported`, `es.lproj/Localizable.strings` (492 voci solo iPhone) + `es.json` come risorsa (project.yml), `CFBundleLocalizations`, selettore con «Español», `SyncDocs` accetta `es`, `check-i18n-ios.mjs --es`. Dati con `it`/`en` ora anche `es`: `programs.json` (11 programmi, 36 giorni, 8 note), `coach.ts`/`Coach.swift`, `MUSCLE_INFO`, `sideText`, login del server (`auth.ts`); fixture `programs-save.json` e `coach.json` con `es`. Controlli: npm test 462, typecheck, check_rules, check_records 118, swift_typecheck 0 errori/34 avvisi, check-i18n e check-i18n-ios (anche `--es`) puliti.
   - Limiti noti: la Live Activity e il Watch restano in inglese per lo spagnolo. Un client web VECCHIO che riceve `language: 'es'` dal sync chiama `applyLang('es')` in giro: prima server, poi web, e il PWA si aggiorna da solo (rischio basso). Permessi di Info.plist solo in italiano come prima.
   - Provato sull'iPhone Prova il 9 dicembre (avvio con `-AppleLanguages "(es)" -AppleLocale es_ES`; copia di prova, nessun collegamento a yG): Entrenamiento, Máquinas, ricerca nel catalogo («sentadilla bulgara» senza accento trova «Sentadilla búlgara»), pagina dell'esercizio con «Cómo se hace» e «Músculos», Yo, Amigos, Ajustes › General con il selettore a quattro voci, sessione in corso. Corretti lungo la prova: pillola «PECHO» che andava a capo (`MuscleGroupChip`, `lineLimit(1)` + `fixedSize()`) e «Mejor serie» ritradotto in «Mejor series» (`Lang.translated`). Anche «Omitir» nella barra del recupero andava a capo (`SessionHeader`, `fixedSize()`). Live Activity (`WorkoutActivityAttributes.spanish`, testi `w(context, it, en, es)`), Watch (`w(it, en, es)`) e testi dei permessi (`InfoPlist.strings` di Peak e PeakWatch, it/en/es) ora sono in spagnolo: compilano e il pacchetto del Watch contiene le tre lingue; la Live Activity è partita sul telefono (anello nella Dynamic Island) ma il testo della schermata di blocco non l'ho letto; il Watch non l'ho installato. Il web l'ho provato il 9 dicembre in Chrome headless (playwright-core, `es-ES`, vite + server di prova con dati finti): benvenuto, onboarding, Allenamento, Máquinas, Yo, Amigos, Ajustes, Explorar e Entrenador sono in spagnolo, con i nomi del catalogo, senza errori in console. Resta da fare la rilettura di un madrelingua.
   - Traduzione fatta da me: serve la revisione di un madrelingua (soprattutto tono «tú», «rutina» per scheda, «máximo» per massimale, «pesaje», «descanso»).
3. **Tutto in spagnolo** (FATTO nel codice; `npm test` 463 passati): campo `es` nelle 490 voci di `common/catalog.json` (nome, ricerca, collegamento dei nomi su TS, Swift, web e server `shares.ts`; senza `es` vale l'inglese), 18 note del catalogo tradotte in `en.json`/`es.json` (test nuovo: ogni nota ha en ed es), `es` in ogni voce di `common/howto.json` (1960 passaggi, stessi conteggi e limiti di it/en, il test li controlla). Swift: `CatalogEntry.es`, `Catalog.names`, `CatalogEntry.name`, `Exercise.displayName`, `HowTo.steps`. Da fare: revisione di un madrelingua dei nomi e dei passaggi; prova sull'iPhone Prova in spagnolo (serve l'OK per installare).

# Hevy su `feature/hevy` (8 dicembre 2026)

## Stato del 9 dicembre (notte)

Fatto dopo il giro dell'app Hevy (appunti in `docs/hevy-notes.md`, decisioni in fondo a quel file):
- **Coach, regole** (Swift e TypeScript con fixture `common/fixtures/coach.json`): risposta `cardio` (`none`/`start`/`end`; assente = regola di prima), salvata in `CoachSetting.cardio` (sync, facoltativa, `cleanCoach` e `SyncDocs`); `COACH_PLACES`/`Coach.places` (4 posti = profili di attrezzi), `COACH_FOCUS_GROUPS` (un gruppo da curare), giorni 1-6, durate 40/60/80, `placeOf`, `focusGroupOf`.
- **Questionario a 9 passi come Hevy** su iPhone (`CoachQuestionsView`) e web (`CoachQuestions.svelte`): obiettivo, esperienza, peso (si salva come pesata solo se lo tocchi), giorni, cardio, durata, gruppo, posto, attrezzi, riepilogo a quattro carte con gli esercizi a richiesta. Non fatto di proposito: promemoria (Peak non ha le notifiche locali) e «Genera un altro programma» (il blocco dipende dalle settimane).
- **Menu Workout / Trainer** nel tab Allenamento (iPhone `WorkoutModeMenu`/`TrainerIntro`, web `Workouts.svelte`).
- **Animazioni** (9 dicembre 2026): fatte con le GIF di Gym visual (repo hasaneyldrm/exercises-dataset, 180 px, «© Gym visual — gymvisual.com» sempre sotto), SOLO sul server in `DATA_DIR/animations/` (`<file>.gif` e `<file>.jpg`, fuori da git; sul server di produzione NON ancora copiate: serve l'OK). Mappa `common/animations.json` (223 voci su 490, solo abbinamenti sicuri), rotte `GET /api/animations` e `/api/animations/<id>.gif|jpg` (solo con sessione). Web e iPhone: miniatura ferma negli elenchi, GIF nella sessione e in «Come si fa». Provato sul web con un server di prova; iPhone solo typecheck (da provare sul telefono). Ricerca delle fonti: `docs/exercise-animations-research.md`.

Provato: il web nel browser (percorso completo del questionario e del menu, nessun errore in console, schermate guardate); iPhone solo typecheck, `check_records` e controlli. «Peak Prova» e' stata ricostruita e installata col codice di questa notte (l'avvio e' fallito perche' il telefono era bloccato: apri l'app a mano). Da provare sul telefono: il questionario, il menu Trainer, la Live Activity (8.1: il telefono non ha posto per l'app di prova e il Driver insieme, limite di 3 app con l'account gratuito).

Non provato sul web: la pesata precaricata dall'ultima misura quando i dati arrivano dal server (nel mio ambiente di prova i pesi seminati sul server non comparivano nel modello; con una pesata creata dall'app il modello li ha). Controllare con i dati veri.

Da fare con l'OK dell'utente (domattina): installare sul telefono, provare i tasti della Live Activity, widget (8.2, App Group con AltStore), battito (8.3), Watch (8.4), `web/dist` da ricostruire al rilascio, scelta sulle animazioni.

## Da dove riprendere (stato dell'8 dicembre)

Web e server sono finiti; mancano schermate dell'iPhone, Watch e widget. Niente è stato pubblicato né mandato su GitHub. Richiesta aperta dell'utente: «implementi le ultime features che dovevi fare dall'inizio e fai i test mirati».

**Fatto nell'ultima sessione** (commit da `a5efbfa` in poi): README di tutte le cartelle; inglese corretto (W/F, «1 set», punto decimale); lettera di benvenuto; regole Swift di programmi pronti, report e allenatore con le fixture di `common/` e le impostazioni sincronizzate `coach`, `excludedExercises`, `defaultVisibility`, `mutedFriends` (`e6a2db7`); schermate 4.2, 4.3, 4.4, 7.1, 7.3 (più 6.8 nella pagina di salvataggio).

**Le schermate nuove hanno passato solo il typecheck e i controlli: non sono mai state aperte**, né sul telefono né altrove. Da provare per prime, con la copia `com.gabrieleforghieri.peakprova` (vedi «Prova sul telefono»):
1. «Termina» -> pagina di salvataggio -> «Salva» -> riepilogo; «Annulla» lascia l'allenamento in corso. Inizio e durata: vale l'ultimo toccato.
2. Foto scattata e dalla libreria, tolta, e caricata sul server (`newPhotos` in `SyncService.takeSnapshot`); poi vista dal web.
3. Calendario: tocco su un giorno vuoto, conferma, sessione già conclusa da riempire («Aggiungi esercizio» ora c'è anche lì).
4. Dettaglio: «Ripeti» da Me, dal Calendario, dallo storico di un esercizio e dalla scheda Allenamento; elimina; salva come giorno.
5. Immagine da condividere nei tre sfondi: il PNG trasparente deve restare trasparente.
6. Il punto decimale in inglese con la regione italiana (`Lang.useEnglishNumbers`), provato solo con un programmino sul Mac.

Casi noti, non gestiti: se il Watch chiude l'allenamento mentre la pagina di salvataggio è aperta, si possono presentare insieme la domanda sul giorno e il riepilogo; le foto aggiunte e poi abbandonate con «Annulla» restano file senza padrone (li toglie solo `ProgressPhotos.prune`).

**Resta da fare, in quest'ordine** (il web è il modello, i file sono in `web/src/pages` e `web/src/components`):
1. ~~**7.2**~~ FATTO (solo typecheck): schede da scorrere in `WorkoutSummaryView` (record, ultimi 7 giorni, muscoli con davanti/dietro, esercizi, peso sollevato con `Workout.liftText`), ognuna con `ShareImageSheet`; «Il tuo N° allenamento» sotto il titolo al posto della data. Da provare sul telefono: aggancio della fila, condivisione di ogni scheda, animazione dei record dentro la scheda.
2. ~~**7.4, 7.5**~~ FATTO (solo typecheck): `Peak/Features/Progress/ReportViews.swift`. Si aprono dalle Statistiche (sezione «Report» in testa) e dall'avviso sotto la testata di «Allenamento». Da provare sul telefono: scelta del mese con le frecce e con le barre, tocco su un giorno del calendario, schede dell'anno trascinando e toccando a sinistra e a destra, condivisione con le barre, avviso che sparisce dopo X o apertura. Per vedere l'avviso del mese serve un giorno 1-7 del mese; quello dell'anno compare solo a dicembre con almeno 12 allenamenti.
3. ~~**Fase 6**~~ FATTO (solo typecheck): 6.1 e 6.3 pagina Allenamento con tutte le schede, duplica, sposta, riordina (`WorkoutsListView`, `Programs`); 6.2 giorno con una riga per serie (`TemplateEditorView`); 6.4 Esplora (`ExploreView`, `ReadyPrograms.bundled`, `Programs.save`); 6.5 filtri per attrezzo e muscolo e statistiche nella scelta degli esercizi; 6.6 sono solo dati del catalogo (12 cardio, 17 elastici), niente da fare sull'iPhone; 6.7 nell'editor del macchinario tipo di misura (ricalcola i record), attrezzo, muscolo principale e secondari (`MuscleEdit`, fixture `muscles-edit.json`), «Duplica» (`Exercise.duplicate`). Da provare sul telefono: aprire e chiudere le schede, menu del giorno, riordino, editor del giorno (righe, superset, sostituisci), salvataggio di un programma pronto e di un giorno, filtri, duplica.
4. ~~**Fase 9**~~ FATTO (solo typecheck): feed («Attività» in Amici), mi piace, commenti, notifiche (campanella, senza push sul telefono: ci sono solo sul web), dettaglio con «Salva come scheda», profilo con attività e silenzia, confronto, classifiche, link di condivisione dai menu di Allenamento. Un link `/shared/<token>` aperto sull'iPhone va nel browser (pagina web), l'app non lo apre. Da provare sul telefono con due account. Note di partenza: le API del server ci sono già; `defaultVisibility` è in uso, `mutedFriends` ancora senza schermata. Sull'iPhone `PeakSocial.swift` ha solo amici, lega, classifica per esercizio, novità e profilo vecchio. Da portare da `web/src/lib/social.svelte.ts` (tipi e chiamate: feed a pagine con cursore, dettaglio, mi piace, commenti, `/profile`, `/compare`, `/leaderboards`, notifiche, `/api/shares`) e dalle pagine `Friends`, `FriendWorkout`, `FriendProfile`, `Leaderboards.svelte`. Conviene usare `Decodable` per i tipi nuovi (le date del feed sono ISO, le altre millisecondi).
5. **Fase 10** FATTO (solo typecheck): `CoachViews.swift`, `Programs.coachCatalog`/`saveCoach`. Come sul web, `loadStatus`, `alternatives` e `deloadPlan` non sono collegati all'allenamento in corso (nemmeno sul web). **11.5** FATTO (solo typecheck): passo «Come vuoi cominciare?» in `OnboardingView`.
6. **Fase 8** Live Activity con azioni (`LiveActivityIntent`), widget (App Group: prima provarlo con AltStore, poi `docs/apps.json`), battito (dati nuovi: formato di sync e backup), Watch allineato (messaggi leggibili da un Watch non aggiornato).

Ultimi controlli: `npm test` 459 passati e 0 falliti, `npm run typecheck` pulito, `check_rules` ok, `check_records.sh` passato, `swift_typecheck.sh` 0 errori e 34 avvisi (baseline), `check-i18n-ios` 0 mancanti.

## Stato per fase

Piano: `HEVY.md` (le caselle non sono ancora spuntate: vale questa tabella). Codice scritto da subagenti Sonnet nei worktree `.claude/worktrees/agent-*`, rivisto e unito qui. Provato sull'iPhone vero l'8 dicembre, web e nativa, contro un server locale (vedi «Prova sul telefono»); prima il web era stato provato dagli agenti con Chrome senza finestra a 375x812 e dati di prova.

| Fase | Web | iPhone | Server |
|---|---|---|---|
| 0 Basi | fatto | fatto | fatto |
| 1 Allenamento | 1.1-1.18 | 1.1-1.18 (migrazione provata sull'iPhone con una copia dei dati) | — |
| 2 Pagina dell'esercizio | fatto | fatto | — |
| 3 Me e statistiche | fatto | fatto | — |
| 4 Calendario | fatto | fatto (4.2-4.4 solo typecheck) | — |
| 5 Misure e foto | fatto | fatto (BodyMeasurement aggiunto a PeakSchemaV1: migrazione provata sul telefono) | fatto |
| 6 Schede | fatto | fatto (6.1-6.7 solo typecheck) | 6.4 |
| 7 Fine allenamento | fatto | fatto (7.1-7.5 solo typecheck) | 7.1 dati |
| 8 Fuori dall'app | — | 8.1 fatto (solo typecheck); 8.2-8.4 da fare | — |
| 9 Amici | fatto | fatto (9.1-9.7 solo typecheck) | 9.1-9.7 API |
| 10 Allenatore | fatto | fatto (solo typecheck) | — |
| 11 Primo avvio | fatto | fatto (11.5 solo typecheck; nuovi permessi di lettura di Salute da provare sul telefono) | 11.6 conteggi, 11.7 `/api/author` |

- Formato di sync per campo (`FIELD_FORMAT`): web 3, iPhone 3 (`PeakAPI.format`).
- Blu e verde: ramo `feature/blu-verde` (da `main`, gia' unito anche qui), non rilasciato. Prima del primo rilascio: controllare il comando di avvio dell'egg Pelican (deve essere `npm start`), impostare `PEAK_ADMIN`, `git` nel container. Avvisi social per processo: con due versioni un proprietario puo' ricevere due avvisi in una raffica.
- **Come si lavora dall'8 dicembre**: niente subagenti, un lavoro alla volta (CLAUDE.md). I quattro lavori degli agenti fermati a meta' sono salvati come commit «WIP» sui rami `worktree-agent-*` (worktree in `.claude/worktrees/`), da finire in ordine: (1) web fine allenamento e storico: FATTO e unito; (2) web amici 9.1-9.7: FATTO e unito; (3) iPhone 1.10-1.18 + formato 3: FATTO e unito; (4) primo avvio fase 11: FATTO e unito, web (c02d531) e iPhone (7b2a410, solo typecheck). Restano, in quest'ordine:
  - **(5) Backend tutto in inglese**: FATTO (95d1b4c file, b3f3a7a rotte e chiavi, 84c48ae smistatore, 9a6422b commenti e messaggi). Server, web e iPhone parlano i nomi nuovi; `server/legacy.ts` tiene i vecchi per chi è installato. Da sapere:
    - Hanno un alias solo le rotte uscite su `main` e `/api/rilascio*` (blu e verde esce prima di questo). Le rotte nate su `feature/hevy` sono state rinominate e basta. `POST /api/sync` ha lo stesso percorso: senza `format` nel corpo il server risponde con `rifiutati`/`scartati`. Prova: `server/legacy.test.ts` e l'ultimo test di `switchboard.test.ts`.
    - **Ordine del rilascio**: dopo il push su `main` prima si riavvia il container (smistatore nuovo), poi si aggiorna la versione nuova dalla pagina Versioni. Al contrario la pagina nuova chiederebbe `/api/release` a uno smistatore che non lo conosce. `web/dist` va ricostruito prima del push: quello nel repo è ancora il vecchio.
    - Le cartelle `.slots/blu|verde` non si spostano (niente `git worktree move`): se ci sono restano quelle di `blue` e `green`.
    - Restano in italiano di proposito: `friends.status` nel database ('richiesta'/'amici', le due versioni lo condividono: si cambia con una migrazione quando nessuna versione vecchia è più in piedi), i valori dei dati (`petto`, …), la riga «Server avviato» che Wings cerca, il seme `peak-rilascio:`, i titoli dei test.
    - Il sito yG usa ancora `/portale/*`: si può passare a `/portal/*` quando questo server è in produzione.
  - **(6)** Gemelle Swift di `planChanges`/`updatedTemplateItems`: FATTO (`Plan.changes`, `Plan.updatedItems`), collegate alla domanda «Aggiornare il giorno…?» a fine allenamento, che ora compare anche per le sole serie in più. Provato sul telefono.
  - **Test con i dati veri**: FATTO sul web l'8 dicembre, con una copia locale di 1007 documenti (nessuna foto) e un'amica finta, dietro lo smistatore vero: tutte le pagine principali, «Completa il profilo» in Me, la lettera in Amici, Versioni con i conteggi, mi piace, commento, link condiviso, link d'invito vecchio, percentuale e ritorno indietro. Trovato e corretto un errore nel profilo dell'amico. La copia è stata cancellata. Per rifarla: `ssh pve "pct exec 202 -- sqlite3 -readonly -json <peak.db> \"SELECT … FROM docs WHERE user_id = …\""` (solo le righe dell'utente, nessun file sul server), poi si inseriscono in un database locale nuovo. Serve la build di produzione (`vite build --outDir` altrove): `vite dev` carica dati finti e non sincronizza. Dietro lo smistatore `/auth/dev` non vale (c'è `X-Forwarded-For`): la sessione si crea con `store.createSession`.
  - **Prova sul telefono (8 dicembre)**: FATTA con una copia separata dell'app (`com.gabrieleforghieri.peakprova`), un server locale via cavo e una copia dei dati veri. Produzione, app vera e Salute non toccate.
    - App nativa, va: migrazione dalla versione vecchia (63 macchinari, 49 allenamenti, 800 serie, 280 massimali prima e dopo), allenamento completo, schede, misure, primo avvio e giro guidato, collegamento a un account con dati da entrambe le parti («Unisci»), allenamento iniziato sul web e finito sull'iPhone, rete assente e ripresa, copia automatica, Live Activity e notifica di fine recupero.
    - Web, va: tutte le pagine e le impostazioni, allenamento completo, primo avvio «da solo» e giro guidato da utente nuovo.
    - Corretti lungo la prova: i commit da 4a703ab a c64fc17. Da ricordare: lo smistatore manda subito le intestazioni (`flushHeaders`), altrimenti un client lento prende 502 e la versione sembra giù; il web ha un tempo massimo sulle richieste; il giro guidato punta alla riga da spuntare (`data-tour="row"`, `tourTarget("row")`).
    - **Non provati**: Apple Watch, Salute (il permesso va toccato a mano, le scritture erano spente), il foglio di accesso vero di yG, scelta e scatto di foto, il primo avvio «guidato» sul web, l'iPhone in produzione.
    - Visti e lasciati: la lingua cambia alla riapertura dell'app (scelta, `Lang.swift`); chi chiude il web a metà del primo avvio dopo aver dato il peso passa alla scelta dell'obiettivo, non riprende da lì (`hasData`).
- Anteprima locale: vite :5173 (PEAK=http://127.0.0.1:3416), server :3416 con `DATA_DIR` nello scratchpad, utente `dev` da `/auth/dev`.

---

# Watch: gestire tutto dal polso (31 ottobre 2026)

iPhone + Watch. Codice scritto da un subagente Sonnet, da rivedere. Compilano `Peak`, `PeakWatch` e `build-for-testing`, `check-i18n-ios` 0 mancanti. Nel simulatore iPhone (nessun simulatore watchOS, nessun orologio vero) provato solo il foglio «Terminare l'allenamento?» e la chiusura col riepilogo; il resto (Watch, comandi, avvio automatico) non è provato su dispositivo.

| Fatto | Dove |
|---|---|
| Pagina «Esercizi» sul Watch, dopo i numeri e prima della serie: lista di oggi nell'ordine del piano, «2/4 serie» (solo il conteggio se il piano non ha un obiettivo), segno quando l'obiettivo è raggiunto, riga in corso evidenziata. Il tocco manda il comando `select`; la riga resta accesa finché l'iPhone risponde (6 s al massimo) e il Watch salta alla serie quando arriva il nuovo esercizio. Se tocchi quello già in corso vai alla serie senza comando | `PeakWatch/ExercisesPage.swift`, `WatchModel.select` |
| Messaggi: `WatchContext.plan: [WatchPlanItem]?` (uuid, name, done, target; `nil` = nessun allenamento, `[]` = allenamento vuoto) più `workoutSets`/`workoutVolume` per il riepilogo, tutti opzionali (i vecchi messaggi si leggono). `WatchCommand` (action `select` con `exerciseUUID`, o `end`; `id` e `sentAt`) con `sendMessage` e ripiego su `transferUserInfo`, chiave `command` | `WatchShared/WatchMessages.swift`, `WatchModel.transmit` |
| iPhone: `WatchBridge.handle` scarta i comandi con id già visto o `sentAt` prima dell'inizio dell'allenamento in corso (o senza allenamento in corso). `select` alza `selectedFromWatch` + `selectionTick`, che la sessione osserva per aggiornare `currentExerciseID`, e rimanda il contesto. La lista si rimanda a ogni `show()` (quindi dopo ogni serie) | `WatchBridge.swift`, `WorkoutSessionView.swift` |
| «Termina» sul Watch: dopo la conferma mostra il riepilogo (tempo, calorie attive · totali, battito medio, serie · volume, su due righe in meno per il 41 mm) e manda `end`. L'iPhone chiude come il tasto «Termina allenamento»: la logica sta in `WorkoutFinisher.shared.finish` (fine, recupero, Live Activity, `WatchBridge.clear()`, backup, Salute con la guardia sui doppioni, vibrazione), usata anche dalla sessione. Chiudere dall'iPhone porta il Watch al riepilogo (già era così; ora vale «c'era un allenamento», non «c'era un esercizio») | `Peak/Store/WorkoutFinisher.swift`, `WatchModel.swift` |
| Riepilogo completo dopo «end» dal Watch: `AppNav.pendingSummary` (uuid). Se la sessione di quell'allenamento è a schermo (`AppNav.visibleSession`) fa lei come col tasto (domanda sull'aggiornare il giorno, poi `WorkoutSummaryView`); altrimenti `RootView` apre il riepilogo in un foglio appena l'app è attiva (anche al ritorno dal background). Se la chiusura arriva con un altro foglio già aperto, il riepilogo non compare finché non si chiude. Chiusura dal Watch senza sessione a schermo: niente domanda sul giorno | `AppNav.swift`, `RootView.swift`, `WorkoutSessionView.swift` |
| «Terminare l'allenamento?» e «Elimina allenamento» (menu in alto della sessione): foglio basso con maniglia, titolo, tasto principale (accento / rosso) e «Continua ad allenarti» / «Annulla», altezza fissa 210 pt; l'azione parte a foglio chiuso. Anche l'eliminazione usa lo stesso foglio (era un `confirmationDialog` attaccato alla vista, non provato se avesse lo stesso difetto: portata per coerenza). NON toccata la conferma «Eliminare questo allenamento…» in `WorkoutsListView` (lista) | `Peak/Design/ConfirmSheet.swift` (`.confirmSheet`) |
| Avvio automatico: `begin()` in `WorkoutsListView` (unico punto: con giorno e libero) chiama `WatchBridge.startForNewWorkout`, se `watchEnabled` e l'app Watch è installata: `startWatchApp` sul primo esercizio della lista, o senza esercizio se è vuota (contesto con `plan: []`: il Watch resta in attesa e non chiude la sessione; togliere l'ultimo esercizio dalla lista idem). Il 3-2-1 non si ripete: `startWorkout` ignora l'avvio se la sessione c'è già (il tasto Watch sulla card rimette solo la pagina della serie). Un avvio dal riepilogo precedente lo chiude e riparte | `WatchBridge.swift`, `WatchModel.startWorkout` |
| Dal Watch la serie conta nel riepilogo anche se fatta sull'iPhone (`max(serie dall'iPhone, serie mandate dal Watch)`); il volume può essere indietro di una serie se `end` parte subito dopo un Salva | `WatchModel.summarySets` |
| Non fatto / aperto: niente prova sull'orologio; i comandi in coda da `transferUserInfo` arrivano a iPhone sveglio (la sessione chiusa in background si ripresenta all'apertura, grazie a `pendingSummary`); manca un test unitario di `WorkoutFinisher` | — |

---

# Uno o due arti, parte iPhone (31 ottobre 2026)

Solo iPhone (Peak/, regole in `common/domain.ts`, commit dba9897). Codice scritto da un subagente Sonnet, da rivedere. `xcodebuild build` di Peak e PeakWatch ok, `build-for-testing` ok, `check-i18n-ios` 0 mancanti; test non eseguiti, non provato sul telefono né nel simulatore. Nessuna migrazione riscrive serie: le 4 serie di ieri (`singleArm` su macchinari «insieme» e «un arto») restano com'erano nel database, ma ora stanno sulla linea principale.

| Fatto | Dove |
|---|---|
| `Limbs` (both/one/either), `defaultLimbs`, `limbsOf`, `lineArm`, `twoHandles` identici al TypeScript; estensioni `Exercise.limbs`, `setLimbs` (tiene `isUnilateral == (limbs == one)`), `isOneLimbLine` su serie e massimali | `Model/Limbs.swift` (nuovo), `Exercise.limbsRaw: String?` (opzionale, migrazione leggera) |
| Linea a un arto solo sui macchinari «a scelta»: record, PR, massimo, «1 br/1 gb», quaderno, medaglie, progressione 1RM, amici, ultimi massimali. Ricalcolo record con il flag effettivo (`RecordRules` invariata) | `RecordService`, `Exercise.twoArmRecords/singleArmRecords`, `MedalsAt`, `MeSections`, `ProgressionCard`, `FriendProfileView`, `Insights`, viste che usano `Fmt.setLine` |
| Volume = peso × ripetizioni (niente ×2) | `WorkoutSet.volume` |
| Selettore «2 \| 1» solo su «a scelta»; nuove serie partono col selettore dell'ultima serie; a uno il peso si dimezza solo se non è `twoHandles` (manubri e cavi restano); sui macchinari «insieme»/«un arto» si salva sempre `singleArm` falso | `AddSetSheet`, `EditMaxSheet`, ripeti ultima in `WorkoutSessionView` |
| Dettaglio macchinario: linea a un arto solo per «a scelta», confronto «Per gamba: 70 kg · a due 62,5 kg» se non `twoHandles`, badge «Un braccio/Una gamba» solo per «un arto» | `ExerciseDetailView` |
| Editor: tre chip «Insieme / Un braccio (Una gamba) / A scelta» sotto «Come si fa», con riga di spiegazione, nascosti per il core; scrive `limbs` solo se lo scegli (nuovo macchinario: quello di base). Creazione da catalogo (primo avvio, scheda di un amico) imposta `limbs` | `ExerciseEditorView`, `Onboarding`, `FriendProfileView` |
| Sync: `limbs` inviato solo se scelto, letto se valido, assente = resta il valore locale. Backup: chiave `limbs` come `server/backup.ts` | `SyncDocs`, `BackupDTO`, `BackupService` |
| Testi inglesi in `Localizable.strings`; `Limbs.swift` nell'elenco `SKIP` di `check-i18n-ios.mjs` (contiene la regex dei nomi) | `Peak/en.lproj/Localizable.strings`, `scripts/check-i18n-ios.mjs` |
| Test gemelli di «uno o due arti» e «due manici» (non eseguiti) | `PeakTests/LimbsTests.swift` |
| Dal Watch le serie restano `singleArm` falso. Progressione (`Exercise.progression`): sulla linea dell'ultima serie della sessione. Non fatto: `ArmSwitch` per twoHandles non ha un test a parte | — |

---

# Uno o due arti: web (31 ottobre 2026)

Solo web; le regole sono in `common/` (`limbsOf`, `lineArm`, `twoHandles`, `switchArm`). Il peso scritto è sempre quello sull'attrezzo, mai raddoppiato o dimezzato al salvataggio. Nessuna serie salvata è stata toccata: il segno `singleArm` viene normalizzato (`lineArm`) solo quando si costruisce il modello. Provato nel browser su build vera (:3516, dati di prova): gambe «A scelta» con selettore, 125 → 62,5 passando a una gamba; manubri «A scelta» con peso invariato; Cable Fly («Insieme») senza selettore e con la serie segnata a un braccio sulla linea principale, senza «1 br»; alzate a un braccio al cavo («Un braccio») senza selettore, badge sul dettaglio; selettore ricordato dall'ultima serie; volume = peso × rip.

| Fatto | Dove |
|---|---|
| `Ex.limbs` già risolto (salvato o di base). `singleArm` di serie e massimali normalizzato con `lineArm` una volta sola nel modello: massimali, PR, «Scorso», righe del taccuino, riepilogo, medaglie, amici lo leggono già giusto | `store.svelte.ts`, `types.ts` |
| Foglio serie: il selettore «2 \| 1» c'è solo su «A scelta»; la serie nuova parte dal selettore dell'ultima serie dell'esercizio (nell'allenamento, poi in archivio); su «Insieme»/«Un braccio» si salva sempre `singleArm` falso; passando a uno si dimezza sulla griglia solo se `!twoHandles` (manubri e cavi restano uguali) | `AddSetSheet.svelte` |
| Aggiorna massimale: il selettore solo su «A scelta» | `EditMaxSheet.svelte` |
| Prossimo carico: su «A scelta» si propone per la linea dell'ultima serie (a due o a uno), senza mescolarle | `derive.ts` |
| Dettaglio: la linea «Massimale a un braccio/una gamba» resta solo su «A scelta»; su una pila sola (`!twoHandles`) sotto c'è «Per gamba: 70 kg · a due 62,5 kg»; il badge «Un braccio/Una gamba» solo per «Un braccio» (non più `isUnilateral`) | `ExerciseDetail.svelte` |
| Modifica macchinario: «Come si fa» con «Insieme» / «Un braccio» (o «Una gamba») / «A scelta» e una riga che spiega la scelta; nascosto per il core. Salva `limbs` e `isUnilateral: limbs === 'one'` per i client vecchi | `ExerciseEditor.svelte` |
| Macchinario nuovo dal catalogo: `limbs` da `defaultLimbs` | `catalog.ts`, `actions.ts` |
| Stringhe inglesi | `en.json` |
| Non provato: il passo guidato «nuovo macchinario dal catalogo» nel browser (solo il codice); `npm test` 134 verdi, `svelte-check` e `check-i18n` puliti | — |

---

# Correzioni web dalla prova nel browser (31 ottobre 2026, notte)

Solo web. Scritto a mano (i subagenti avevano finito i limiti). Provato nel browser su build vera (:3416, dati di prova): campo numerico in inglese, percorsi sconosciuti, «Scorso» ricordato dopo il ricaricamento, recupero 1:00 dopo un riscaldamento con 120 s, modifica di un riscaldamento che resta tale, impostazione 0–100 %. Nessun errore in console né nel log del server.

| Fatto | Dove |
|---|---|
| Campo numerico in inglese: toccando «72.6» e scrivendo 80 veniva «7280,6». Ora il testo da modificare ha lo stesso separatore di quello mostrato, senza separatore delle migliaia, e si seleziona tutto | `Stepper.svelte` (`plain`) |
| Opzione `integer` dello Stepper: ripetizioni, obiettivo, recuperi e intervallo rip. sono interi (il server rifiutava 8,5 rip) | `Stepper.svelte`, `AddSetSheet`, `EditMaxSheet`, `Settings.svelte`, `ExerciseEditor` |
| Peso della serie al massimo 2000 kg (limite del server) nell'unità del campo; date fra il 2000 e oggi | `AddSetSheet.svelte`, `fmt.ts` `fromDateInput`, `EditMaxSheet`, `BodyWeightSheet` |
| Modificare una serie di riscaldamento la lascia di riscaldamento (come su iPhone) | `AddSetSheet.svelte` |
| Conteggio esercizi dei giorni senza i macchinari eliminati; serie orfane eliminabili | `Workouts.svelte`, `FocusPicker.svelte`, `Session.svelte` |
| Import: l'esito va in un avviso (il resync rimontava la pagina e il messaggio spariva); risposta non JSON non è più «Serve la connessione» | `Settings.svelte` |
| Invito: dopo l'accettazione l'indirizzo diventa il profilo dell'amico, ricaricare non dice più «invito non valido» | `Invite.svelte` |
| Più schede aperte: le righe scritte passano alle altre schede (`BroadcastChannel` per utente), una scheda ferma non fa più risorgere ciò che un'altra ha cancellato | `store.svelte.ts` |
| Primo avvio: un doppio tocco su «Continua» non salta «Tutto pronto» (400 ms dopo il cambio di passo) | `Onboarding.svelte` |
| Percorso sconosciuto (#/foo/bar) → scheda di partenza, non «Allenamento non trovato»; cambio lingua senza archivio non ricarica all'infinito | `router.svelte.ts`, `i18n.ts` |
| Aperti: utente in cache per l'avvio offline (nome «—», amici vuoti), riscaldamento in lb con valori strani (65,35 lb), «klb» nel volume, «Altro»→«Other» | — |

---

# Correzioni iPhone dopo l'audit (31 ottobre 2026)

Solo iPhone. Codice scritto da un subagente Sonnet, da rivedere. Build `xcodebuild build` ok, `check-i18n-ios` 0 mancanti; non provato sul telefono né nel simulatore.

| Fatto | Dove |
|---|---|
| Elimina allenamento dalla lista: niente più cancellazione con scorrimento pieno, conferma «Eliminare questo allenamento e le sue serie?» | `WorkoutsListView.swift` |
| Modificare una serie di riscaldamento ne mantiene il flag (prima diventava serie vera). Sul web «Salva» passa ancora `false`: lì resta il bug | `AddSetSheet.swift` |
| Operazioni distruttive con allenamento in corso rifiutate: «Cancella tutti i dati», import locale «Sostituisci tutto» (`BackupError.workoutInProgress`), import da connesso (controllo prima di toccare il server, poi `replaceLocalWithServer` ha la stessa guardia). L'import connesso fa prima `syncNow()` per non perdere le modifiche non salite | `DataSettingsView.swift`, `BackupService.swift`, `BackupSettingsView.swift`, `SyncService.swift` |
| Eliminare una scheda: prima chiude il foglio, poi cancella dopo 0,35 s (come i macchinari) | `ProgramEditorView.swift` |
| Salute: l'allenamento inviato si ricorda (`UserDefaults` `peak.healthSentWorkouts`, uuid), il tasto diventa «Già in Salute» e non duplica; un invio automatico fallito alla fine non mostra più l'avviso sopra il riepilogo (resta il tasto manuale) | `WorkoutSessionView.swift` |
| «Elimina allenamento» nel menu in alto della sessione in corso (con conferma): ferma recupero, Live Activity, svuota il Watch (`WatchBridge.clear()`), chiude la vista e cancella dopo 0,35 s. Il web con 0 serie NON scarta l'allenamento al termine: l'iPhone idem | `WorkoutSessionView.swift` |
| Sezione «Esercizio rimosso» per le serie senza macchinario (si eliminano col tasto lungo; la modifica no, serve un macchinario) | `WorkoutSessionView.swift` |
| `RestTimer`: la notifica in programma ha il suo `Task`, annullato da `set`/`stop`; prima di aggiungerla ricontrolla che la fine sia ancora quella | `RestTimer.swift` |
| Modifica macchinario: il nome si riscrive solo se l'hai cambiato (non più l'italiano sovrascritto dal nome inglese del catalogo) | `ExerciseEditorView.swift` |
| `≈ 1RM` nascosto sulle serie di riscaldamento | `WorkoutSessionView.swift` (`SetRow`) |
| Non fatto: scelta obiettivo 1–7 (il web ha 2–6 nel selettore, 1–7 solo nello stepper delle Impostazioni, già uguale sull'iPhone); date delle medaglie fuori dal main (gli ingressi sono modelli SwiftData, non Sendable) | — |

---

# Correzioni da audit: sync, import, server, formule (31 ottobre 2026)

Web + iPhone in parità dove c'è logica condivisa. Codice scritto da un subagente Sonnet, da rivedere e unire a mano. **Ordine di rilascio: prima il server** (la `m` nel futuro, i `null`, la sicurezza e `/api/importa` sono lì; il web nuovo funziona anche col server vecchio, ma perde le correzioni di sync finché non è aggiornato).

| Fatto | Dove |
|---|---|
| `/auth/dev` solo senza OIDC, solo dal loopback e senza `X-Forwarded-For`; senza OIDC fuori dal loopback `/auth/login` dà «non configurato» (503) invece di rimandare a `/auth/dev`. Commento di `dev-session.ts` corretto | `server/auth.ts`, `scripts/dev-session.ts`, `api.test.ts` |
| Token OIDC senza `exp` numerico rifiutato; Web Push con `redirect: 'error'`; `/api/importa` rispetta `MAX_PHOTOS_PER_USER` (409 `troppe foto`, nulla importato) | `server/auth.ts`, `server/push.ts`, `server/api.ts` |
| Sync, server: una `m` più di 2 giorni nel futuro si porta a adesso invece di scartare il documento; `deleted` deve essere booleano; `Object.hasOwn` per le chiavi delle impostazioni (`constructor` non passa più); corpo JSON `null` → 400 invece di 500; `GET /api/sync?dopo=` oltre la revisione del server (database ripristinato) rilegge da 0 | `server/store.ts`, `server/http.ts` (`readJson`), `server/api.ts`, `api.test.ts` |
| Sync, web: i documenti scartati dal server restano sporchi (non si perdono) ma non si rimandano finché non cambiano (`rejected`, per `key` + `m`); `S.error` dice quanti. Foto: segnata caricata solo con `res.ok`; 4xx (409 troppe foto, 400, 413) segnata `failed` e non ritentata ogni giro, 5xx/408/429 ritentate | `web/src/lib/sync.ts`, `idb.ts` (`PhotoRow.failed`) |
| Limiti in kg come il server: peso corporeo 20-400 kg (prima `>= 20` nell'unità mostrata: sotto 44 lb passava e il server scartava), massimale 0,01-2000 kg (prima 5000 nell'unità mostrata). iPhone: i pesi sono già in kg ma il Salva accettava fuori scala: ora disabilitato fuori dagli stessi limiti | `BodyWeightSheet.svelte`, `EditMaxSheet.svelte`, `BodyWeightCard.swift`, `EditMaxSheet.swift` |
| Importa backup: valori fuori scala e testi lunghi si riportano nei limiti (nome 80, note 2000, peso, ripetizioni, rpe, passo, recupero, peso corporeo…) invece di scartare il documento; «sostituisci» con ancora qualcosa di scartato è rifiutato con 422 `scartati` (nessuna cancellazione); `scartati` mostrato nel risultato e nuovi messaggi tradotti | `server/backup.ts`, `server/api.ts`, `Settings.svelte`, `en.json`, `backup.test.ts` |
| Importa backup: un esercizio `isCustom` non si ricollega al catalogo per nome | `server/backup.ts` |
| Utenti in lb: i macchinari presi dal catalogo / dal primo avvio hanno la sbarra dell'unità (20 kg → 45 lb; le altre al multiplo di 5 lb più vicino) invece di 44,09 lb che dava «Mancano 0,45 lb per lato». Nuova `barForUnit` (web) / `Plates.bar(_:in:)` (iPhone) | `common/domain.ts`, `catalog.ts`, `actions.ts`, `ExerciseEditor.svelte`, `Plates.swift`, `Onboarding.swift` |
| Lega fra amici: il volume dei 30 giorni non conta le serie di esercizi nascosti o archiviati | `server/social.ts` |
| Dischi su misura: se il greedy lascia un resto si cerca (max 6 dischi per taglia, 200 000 passi) il resto minore con meno dischi (`loadPlates(100, 20, [25, 20])` → 20+20). iPhone identico | `common/domain.ts`, `Plates.swift` |
| Riscaldamento: niente pesi ripetuti né uguali o sopra il carico vero (base 10 passo 5 → un solo passo). iPhone identico | `common/domain.ts`, `Warmup.swift` |
| Obiettivo settimanale: la media divide per `min(8, settimane di storia)`, almeno 1 (prima sempre 8). Serie di settimane: viva durante la settimana in corso (test aggiornato in `domain.test.ts`). iPhone identico | `common/stats.ts`, `Stats.swift` |
| `parseIso` rifiuta le date impossibili (30 febbraio, `T24:00`); `fromDateInput('')` → adesso (prima NaN e `isoSec` lanciava); `clock(NaN)` → `0:00`; `delta(±0.04)` → `0%` (non `-0%`) | `common/docs.ts`, `web/src/lib/fmt.ts`, `common/format.ts` |
| **Non fatto, da fare nei file di altri agenti**: (1) `SyncService.swift` riga ~284 ha lo stesso difetto del web: i documenti in `discarded` diventano puliti e non si rimandano mai; (2) `ExerciseEditorView.swift` riga ~480 chiama `Plates.defaultBar(for:name:)` (kg): passare `unit: settings.unit`; (3) `AddSetSheet.svelte` ha lo stesso tetto sbagliato del massimale (`max={5000}` nell'unità mostrata, il server accetta 2000 kg): usare `Math.floor(toDisplay(2000, unit) * 100) / 100` | — |
| Non verificato nel browser/sul telefono: solo `npm test`, svelte-check, check i18n, build web e xcodebuild build (nessun test Swift eseguito) | — |

---

# «Scorso» ricorda la pagina, recupero dopo il riscaldamento (31 ottobre 2026)

Web + iPhone in parità. Codice scritto da un subagente Sonnet, rivisto e unito a mano.

| Fatto | Dove |
|---|---|
| «Scorso» si ricorda l'ultima pagina scelta (0 ultime serie, 1 ultimi allenamenti), una sola per tutte le card, per dispositivo: web `localStorage` `peak.prevPage` (try/catch), si posa sulla pagina salvata senza animazione all'apertura e scrive solo se lo scorrimento cambia pagina (lo scatto iniziale non riscrive); iPhone `@AppStorage("peak.prevPage")`, `prevPage` parte da lì | `Session.svelte` (`restorePrev`, `prevScrolled`), `WorkoutSessionView.swift` |
| Impostazione sincronizzata `warmupRestPercent` (intero 0..100, predefinito 50): dopo una serie di riscaldamento il timer dura `round(recupero × %)`, minimo 5 s, 0 = nessun timer. Vale anche per il recupero proprio del macchinario | `common/docs.ts`, `restAfter` in `common/domain.ts` (+ test), `AppSettings.restDuration(for:warmup:)` |
| Dove parte il timer: web `Session.svelte` `added()` (tocca anche «Ripeti» e modifica); iPhone `WorkoutSessionView.addSet` e serie dal Watch in `WatchBridge.record` (la Live Activity segue `RestTimer`, nessuna modifica) | — |
| Impostazioni → Allenamento: scelta 0/25/50/75/100 % «Recupero dopo il riscaldamento» sotto il recupero predefinito, visibile solo con il timer attivo | `Settings.svelte`, `TrainingSettingsView.swift`, `en.json` |
| Ordine di rilascio: prima il server. Verificato in `cleanSetting`/`store.push`: una chiave non nota dà `fail('value')` e il documento finisce in `scartati` (non è un errore fatale, ma l'impostazione non viene salvata né sincronizzata finché il server non è aggiornato) | `common/docs.ts`, `server/store.ts` |
| Non verificato nel browser/sul telefono: solo `npm test`, svelte-check, build web e xcodebuild | — |

---

# Watch come l'app Allenamento (31 ottobre 2026)

Solo Watch (+ due campi opzionali nel messaggio dall'iPhone). Installazione: NON da AltStore (l'ipa non contiene il Watch), ma dal Mac con `scripts/install_device.sh`, poi si rinnova ogni 7 giorni. Codice scritto da un subagente Sonnet, da rivedere. Provato solo compilando e con un banco di prova iOS: nessun simulatore watchOS installato e nessun orologio vero.

| Fatto | Dove |
|---|---|
| Pagine da scorrere come in Allenamento: Comandi (Termina rosso, Pausa/Riprendi giallo, Nuova serie verde) · Numeri (tempo giallo `mm:ss.cc`, kcal attive e totali, battito con cuore che pulsa, esercizio, obiettivo, serie fatte) · Serie (peso con Digital Crown, ripetizioni, riscaldamento, Salva) · Musica (`NowPlayingView`) | `ContentView.swift`, `WorkoutPages.swift`, `LogPage.swift` |
| Misure in diretta con `HKLiveWorkoutBuilder` (battito, calorie attive, basali). A fine sessione l'allenamento si SCARTA (`discardWorkout()`): in Salute lo scrive già l'iPhone, salvarlo anche qui lo duplicherebbe. Prezzo: battito e kcal del Watch non restano in Salute | `WorkoutController.swift` |
| Recupero dopo «Salva»: anello a tutto schermo che si svuota, «Salta», vibrazione alla fine. Durata dall'iPhone: nuovi campi opzionali `restSeconds` / `warmupRestSeconds` in `WatchExercise` (vecchi messaggi si leggono lo stesso; senza `restSeconds` il Watch non recupera). Il riscaldamento recupera la metà (`// TODO warmupRestPercent` in `WatchBridge.swift`, da collegare quando c'è l'impostazione) | `WatchModel.swift`, `WatchMessages.swift`, `WatchBridge.swift` |
| Riepilogo a fine sessione (tempo, kcal, battito medio, serie) e «Fine». Conto alla rovescia 3-2-1 quando parte dall'iPhone | `SummaryView.swift`, `ContentView.swift` |
| Senza allenamento: scheda «Allenamento di forza»; il tocco avvia la sessione sul polso e dice di aprire un esercizio sull'iPhone. Schermo attenuato (`isLuminanceReduced`): niente centesimi, niente puntini | `ContentView.swift` |
| (SUPERATO dalla sezione «Watch: gestire tutto dal polso» in cima: ora Termina sul Watch chiude anche l'allenamento dell'iPhone) Termina sul Watch chiudeva solo la sessione del polso: l'allenamento dell'iPhone restava aperto. L'iPhone che chiude l'allenamento porta il Watch al riepilogo (solo se prima c'era un esercizio: un contesto vuoto vecchio non chiude più la sessione appena partita) | `WatchModel.swift` |
| `NSHealthShareUsageDescription` del Watch ora cita battito e calorie (`project.yml` + `Info.plist`). `docs/apps.json` invariato: il Watch non è nell'ipa di AltStore | — |
| Aperto: la sessione non si recupera se il sistema chiude l'app a metà (`handleActiveWorkoutRecovery`); sullo schermo vero vanno controllati spazi del 41 mm e comportamento della corona dentro il `TabView` | — |

---

# Benvenuto nuovo, medaglie, animazioni, zoom dei muscoli (29 ottobre 2026 — Peak 3.4, build 16)

Onboarding, medaglie e animazioni solo sul web per ora (iPhone dopo); zoom e dimezzamento a un braccio su web + iPhone. Codice scritto da subagenti Sonnet, rivisto e unito a mano.

| Fatto | Dove |
|---|---|
| Primo avvio a tutta pagina: montagna disegnata come un grafico, giorni a settimana, gruppi (un giorno per gruppo nella scheda «La mia scheda»), macchinari proposti; niente import per i nuovi (resta nelle Impostazioni) | `Onboarding.svelte`, `SummitDraw.svelte`, `common/onboarding.ts` |
| Tutorial misto: 4 idee animate, poi riquadri sui controlli veri fino alla prima serie salvata (scelta giorno, «+ Serie», peso e ripetizioni, «Salva la serie»); saltabile | `Ideas.svelte`, `Tour.svelte`, `AddSetSheet.svelte` |
| Medaglie in Me: tre righe vicine al livello dopo, «Mostra tutte», foglio con anello, percorso e date | `Me.svelte`, `MedalSheet.svelte`, `Medal.svelte`, `common/medals.ts` `tierDates` |
| Animazioni sobrie: pagine, contenuti, numeri, grafici, fogli; rispettano «riduci movimento» | `app.css`, `fx.ts`, `App.svelte`, `Sheet.svelte` |
| Scheda Muscoli: tocca una figura per ingrandirla | `MuscleZoomView.swift`, `MuscleZoom.svelte` |
| Da 2 a 1 braccio il peso si dimezza sulla griglia del macchinario (pari verso il basso); tornando a 2 si ripristina o raddoppia. Macchine senza sbarra di default | `common/domain.ts` `switchArm`, `Warmup.swift` `ArmSwitch` |
| Aperto: sbarra di default di Preacher Curl (iPhone) e EZ-Bar Preacher Curl (web) non allineate | — |

---

# «Scorso» a due pagine e serie a un braccio (28 ottobre 2026 — Peak 3.3, build 14)

Web + iPhone in parità. Codice scritto da subagenti Sonnet, rivisto e unito a mano.

| Fatto | Dove |
|---|---|
| «Scorso» nella card dell'esercizio: due pagine da scorrere (ultime serie / ultimi 3 allenamenti in riga da taccuino `71,5 kg 8·6 · 54 kg 8`), puntini sotto | `WorkoutSessionView.swift`, `Session.svelte`, `Fmt.notebookLine`, `common/format.ts` `notebookLine` |
| Serie «Un braccio» (`singleArm` su serie e massimali manuali): peso del singolo manico, rip per lato; linea di massimali separata («Massimale a un braccio» nel dettaglio), tutto il resto usa solo le due braccia; volume ×2; segno «1 br» | `common/docs.ts` (+`KEEP_IF_ABSENT`), `common/records.ts`, `RecordRules.swift`, `AddSetSheet`, `EditMaxSheet`, `WatchMessages.swift` |
| 3.3.1: controllo «2 \| 1» accanto a «Peso» (non più la card), parole secondo il gruppo (gambe «1 gb», core senza controllo), le serie nuove partono sempre a 2, Watch senza segno | `SideSegment.swift`, `SideSegment.svelte`, `MuscleGroup.side`, `sideText` in `common/format.ts` |
| Primo sync dopo l'aggiornamento: l'iPhone rimanda una volta tutte le serie e i record (nuovo campo `singleArm`) | `SyncDocs.swift` |
| Manichino 3D scartato e archiviato in `scripts/archive/gen-muscle3d.py` (Z-Anatomy CC BY-SA 4.0, serve Blender) | — |

Ordine di rilascio: prima il server (un server vecchio scarta `singleArm`), poi l'iPhone.

---

# Macchinario nuovo passo per passo, barre amici in proporzione (27 ottobre 2026 — Peak 3.2, build 12)

Web + iPhone in parità. Codice scritto da subagenti Sonnet, rivisto e unito a mano.

| Fatto | Dove |
|---|---|
| Podio amici: altezza in proporzione al primo (minimo 28); le barre delle righe passano dalla stessa `barFraction` | `FriendsView.swift` (`Podium.barFraction`), `Podium.svelte`, `fmt.ts`, `Friends.svelte` |
| Bug: scelto il gruppo, la lista del catalogo era vuota (taglio a 40 prima del filtro). Ora `search(query, group:)` filtra prima; ricerca vuota + gruppo = tutto il gruppo | `Catalog.swift`, `common/catalog.ts` (+ test) |
| Macchinario nuovo in 3 passi: gruppo → lista (già piena, con ricerca) → nome + incremento, con «Altro» chiuso (sbarra, dischi, foto, recupero, note). La modifica resta la pagina di prima | `ExerciseEditorView.swift`, `CatalogPickerSheet.swift`, `ExerciseEditor.svelte`, `CatalogPicker.svelte` |
| Suggerimenti della prima volta sui controlli veri (uno per passo), solo se `machineTipsSeen` è falso e non hai macchinari; setting sincronizzato | `TourOverlay.swift` (`machineTip`), `Tip.svelte`, `AppSettings`, `SyncDocs`, `common/docs.ts` |
| `seed-dev.ts` scriveva l'amicizia nei due versi (il server ne tiene una per coppia): amici doppi nei dati di prova | `scripts/seed-dev.ts` |
| 3.2.1: tolto il titolo grande «Allenamenti» in cima alla scheda Allenamento (c'è già la montagna) | `WorkoutsListView.swift`, `Workouts.svelte` |
| Aperto: «Rivedi il tutorial» non azzera `machineTipsSeen` | — |

Ordine di rilascio: prima il server (un server vecchio scarta `machineTipsSeen`), poi l'iPhone.

---

# Via la Home: montagna in Allenamento, record recenti in Me (27 ottobre 2026 — PUBBLICATO: Peak 3.1, server 3414196, AltStore v3.1, pagina studio)

Web + iPhone in parità. Codice scritto da subagenti Sonnet, rivisto e unito a mano.

| Fatto | Dove |
|---|---|
| Schede: Allenamento (si apre lì), Macchinari, Me, Amici. Il vecchio `#/home` porta ad Allenamento | `AppNav.swift`, `RootView.swift`, `App.svelte`, `router.svelte.ts` |
| In cima ad Allenamento la montagna, ~30% più bassa (altezza minima 320 → 224), con le feste di settimana e serie | `Workouts/WorkoutHero.swift`, `SummitHero.svelte`, `Workouts.svelte` |
| Pulsante: con i giorni fissi e un giorno oggi «Avvia X» + link «oppure scegli tu»; altrimenti (anche a riposo) «Avvia allenamento» che apre la scelta. Tolti `Programs.next`/`nextDay`, nuovi `Programs.today`/`todayDay` | `Programs.swift`, `derive.ts`, `ProgramTests.swift` |
| Me: «Record recenti» (uno per macchinario) dopo Panoramica; tolto il vecchio «Ultimi record». Novità degli amici solo in Amici | `MeView.swift`, `Me.svelte` |
| Tutorial: passi spostati su Allenamento e Me | `TourOverlay.swift`, `Tour.svelte` |
| Verifiche: `swiftc -typecheck` ok, svelte-check 0, i18n 0 mancanti, `npm test` 107/107, prova in Chrome (build vera su :3016) con e senza il giorno di oggi. | Rilascio: 85/85 test sul telefono vero, installata su iPhone e Watch (il Watch non era nel profilo: registrato con una build di `PeakWatch` verso l'orologio), avvio con i dati veri senza errori nel log; i README di documentazione esclusi dai target in `project.yml`; pagina studio rifatta (clip «home» ora è Allenamento) e testi aggiornati in yG (`lib/seeds.js` + `data/site` sul server, backup `*.bak-peak31-*`) | — |
| Risolto (31 ottobre 2026): la serie di settimane resta viva finché la settimana in corso non finisce (si conta da quella scorsa); `weeklyStreak` web, server e iPhone | `common/stats.ts`, `Stats.swift` |

---

# Carico a dischi, peso per lato, storici per mese e banner Installa (24 ottobre 2026 — PUBBLICATO: PR #7, server 5708d13, AltStore v3.0, pagina studio)

Web + iPhone in parità (tranne il banner, solo web). Codice scritto da subagenti Sonnet, rivisto e unito a mano. Pubblicato: server riavviato (commit 5708d13), tag `v3.0` → AltStore 3.0, clip della pagina studio rifatte e yG pubblicato. Da provare: la 3.0 sul telefono vero (migrazione SwiftData con `plateLoaded`/`perSide`).

| Fatto | Dove |
|---|---|
| **Carico a dischi**: campo esercizio `plateLoaded`; `plateMode`/`Plates.barBase` mostrano il calcolatore senza sbarra anche con sbarra 0 se il flag è acceso, il pittogramma è plate loaded o il nome contiene «plate» (es. «Plated row»). Interruttore nell'editor quando la sbarra è 0. Limite: il nome in OR col flag, l'interruttore non spegne un nome con «plate» | `common/domain.ts`, `Peak/Model/Plates.swift`, `ExerciseEditor.svelte`, `ExerciseEditorView.swift` |
| **Peso per lato**: campo `perSide`; nel foglio serie si inserisce un lato, si salva sempre il totale (2 x + sbarra) e sotto c'è «Totale X». Record, 1RM, amici invariati | `AddSetSheet.svelte`, `AddSetSheet.swift`, badge «Per lato» nei dettagli |
| **Serie recenti per giorno** nel foglio serie, ultimi 5 giorni, l'ultimo aperto | come sopra |
| **Storici per mese** (allenamenti, massimali, serie del macchinario, pesate «Tutte le pesate»): mese più recente aperto, tolti i limiti 8/12 | `common/format.ts` `byMonth`, `MonthGroups.svelte`, `Components.swift` `MonthSections`/`MonthStack` |
| **Banner Installa Peak** in Home: istruzioni per iPhone Safari/altri, Android (prompt nativo, Samsung, Firefox, altri), desktop col prompt; chiuso = 30 giorni | `common/install.ts`, `web/src/lib/install.svelte.ts`, `InstallBanner.svelte` |
| Suono: l'interruttore esiste già (Impostazioni → Generale), nessuna modifica | — |
| Verifiche: `npm test` 107/107, svelte-check 0, i18n 0 mancanti, `swiftc -typecheck` di tutto `Peak/` ok, prova in Chrome (build vera su :3016) di banner, storici, Plated row per lato con calcolatore e serie per giorno. iPhone non provato a schermo | — |

Nota sviluppo: in `vite dev` l'utente `dev` non sincronizza (`syncNow` esce subito): per provare con i dati del server usare la build (`vite build`) servita dal server, riavviandolo dopo ogni build.

---

# Visualizzazione serie precedenti, orizzonte temporale grafici, PR retroattivi e UI (20 ottobre 2026 — su `feature/workout-enhancements`, PR #2 aperta)

Ramo di sviluppo `feature/workout-enhancements` (creata la Pull Request #2 verso `main`). Comprende miglioramenti su allenamenti, grafici temporali, visualizzazione schede e gestione record, mantenendo la parità completa tra **Web (Svelte 5)** e **iOS (SwiftUI)**, con traduzioni integrali italiano/inglese e copertura test unitari e corner case.

| Fatto | Dove |
|---|---|
| **Serie precedenti dell'ultimo allenamento**: nella card dell'esercizio durante la sessione vengono mostrate le serie allenanti (escluso il riscaldamento) dell'ultima sessione conclusa in cui è stato eseguito quel macchinario, anziché solo il massimale. Rimossa la dicitura duplicata di carico/ripetizioni. | `web/src/pages/Session.svelte`, `web/src/components/ExerciseCard.svelte`, `Peak/Features/Workouts/WorkoutSessionView.swift`, `Peak/Design/Components.swift` |
| **Titolo esercizio posizionato in cima**: sia nella sessione di allenamento sia nell'editor delle schede (`TemplateEditor`), il nome del macchinario è posizionato sopra le miniature del corpo e del macchinario con pulsanti di azione allineati a destra, garantendo visibilità immediata in ogni risoluzione e viewport. | `web/src/components/TemplateEditor.svelte`, `Peak/Features/Templates/TemplateEditorView.swift` |
| **Pulsante "Vedi macchinario" nei tre puntini**: aggiunta opzione nel menu contestuale a 3 puntini della card esercizio in sessione per aprire direttamente la scheda del macchinario. | `web/src/pages/Session.svelte`, `Peak/Features/Workouts/WorkoutSessionView.swift` |
| **Orizzonte temporale dinamico su TUTTI i grafici**: selettore (`1 mese`, `3 mesi`, `1 anno`, `Tutto`) calcolato dinamicamente in base all'anzianità dei dati (`<30gg` nasconde il selettore, `30..89gg` offre 1m/Tutto, `90..364gg` offre 1m/3m/Tutto, `≥365gg` offre 3m/1y/Tutto). Esteso a: Dettaglio Esercizio, Peso Corporeo, Progressione 1RM (Me / ProgressionCard) e LiftChartCard. Con fallback *"Dati non sufficienti per questo intervallo"* se un intervallo ha < 2 punti. | `Peak/Utils/Stats.swift` (`ChartRange`), `Peak/Features/Maxes/ExerciseDetailView.swift`, `Peak/Features/Progress/BodyWeightCard.swift`, `Peak/Features/Progress/ProgressionCard.swift`, `Peak/Features/Home/HomeSections.swift`, `web/src/pages/ExerciseDetail.svelte`, `web/src/components/BodyWeightCard.svelte`, `web/src/pages/Me.svelte` |
| **PR retroattivo alla modifica serie**: modificare una serie (anche da non-PR a PR o viceversa) ricalcola istantaneamente i massimali automatici e aggiorna il badge verde Personal Record. | `web/src/pages/Session.svelte`, `Peak/Features/Workouts/WorkoutSessionView.swift`, `common/records.test.ts` |
| **Menu a tendina storico serie passate**: menu/foglio a comparsa per visualizzare tutte le serie precedenti eseguite con il macchinario durante l'inserimento o modifica di una serie. | `web/src/pages/Session.svelte`, `Peak/Features/Workouts/WorkoutSessionView.swift` |
| **Localizzazione e testi**: aggiunte traduzioni per tutte le nuove etichette in `en.json` e `Localizable.strings`. | `web/src/lib/en.json`, `Peak/en.lproj/Localizable.strings` |
| **Script di test per macchinari**: creato script per generare macchinari di test che coprono corner case temporali (<30gg, 45gg, 120gg, >1 anno, serie precedenti, PR retroattivo). | `scripts/create-test-machines.ts` |
| **Verifiche e build**: `npm test` (105/105 passati), `npm run check --prefix web` (0 errori, 0 avvisi), `npm run build --prefix web` (dist aggiornato), Xcode build (compilazione iOS Simulator completata con successo). | Verificato in ambiente locale |

---

# Frasi motivazionali ampliate e rotazione a 7s (18 ottobre 2026, sera — su `main`, PR #1 mergiata)

Unite su `main` tramite PR #1. Aggiunte 16 nuove frasi motivazionali (32 totali) con traduzioni complete in italiano e inglese e virgola singola per l'a capo armonioso sia su web che su iOS. Intervallo di rotazione accelerato a 7 secondi (prima 10s). Ambiente locale verificato con Google Chrome su account `dev` con dati di test realistici (8 settimane di allenamenti, medaglie e record). **Installato con successo su iPhone e Apple Watch via wireless** (`scripts/install_device.sh`).

| Fatto | Dove |
|---|---|
| 16 nuove frasi motivazionali (32 totali) con rotazione a 7 secondi (era 10s) | `web/src/components/SummitHero.svelte`, `web/src/lib/en.json` |
| Parità iOS: 16 nuove frasi nell'enum `Motivation`, rotazione a 7s nel task della Home e traduzioni inglesi | `Peak/Model/Medals.swift`, `Peak/Features/Home/HomeSections.swift`, `Peak/en.lproj/Localizable.strings` |
| Login rapido locale `/auth/dev` (attivo solo se OIDC non è configurato) che rilascia il cookie di sessione per l'utente dev | `server/auth.ts` |
| Script per popolare l'account dev locale con 8 settimane di allenamenti, macchinari dal catalogo, schede e amici | `scripts/seed-dev.ts` |
| Verifiche: `npm test` (102/102 verdi), `svelte-check` (0 errori/avvisi), `check-i18n` (0 mancanti), `vite build` | Eseguite in locale |
| Installazione su dispositivi fisici: iPhone e Watch aggiornati via wireless | `scripts/install_device.sh` |

---

# Lag, web a tutto schermo, animazioni e suoni (18 ottobre 2026, sera — su `main`, NON pushato né pubblicato)

**iPhone installato sul telefono e sul Watch** (`scripts/install_device.sh`) con tutto quello qui sotto. Il web è unito ma `web/dist` NON è ricostruito e niente è online: per pubblicare servono build (`cd web && npx svelte-check && node scripts/check-i18n.mjs && npx vite build`), commit di `web/dist`, push e deploy, **ognuno con l'OK dell'utente**. Dopo il deploy: purge Cloudflare di `/sw.js` (con OK).

| Fatto | Dove |
|---|---|
| Lag iPhone: Home e Me leggono i numeri da `Insights` (ricalcolati una volta per raffica di salvataggi, subito dopo una cancellazione); record ricalcolati per differenza; sessione e riepilogo senza conti ripetuti; note salvate a fine digitazione; figure dei muscoli appiattite | `Peak/Store/Insights.swift`, `RecordService.swift`, `MeView.swift`, `HomeView.swift`, `ProgressionCard.swift`, `WorkoutSessionView.swift`, `WorkoutSummaryView.swift`, `MuscleFigureView.swift` |
| Sincronizzazione iPhone fuori dal main: un'istantanea in background (contesto nuovo) per giro, hash uguali a prima, giro in più se si salva durante la sincronizzazione; `commit` resta sul main | `Peak/Store/SyncService.swift`, `SyncDocs.swift` |
| Frasi della Home tradotte anche con la virgola | `Peak/Model/Medals.swift` (`Motivation`) |
| Suoni: 14 file (set, record, finish, streak, goal, medal, remove, day1–7) uguali su web e iPhone; interruttore «Suoni» (del dispositivo) in Impostazioni → Generale; iPhone sessione `.ambient` | `scripts/make-sounds.mjs` (sintetizzati), `web/src/sounds/`, `Peak/Sounds/`, `web/src/lib/sound.ts`, `Peak/Utils/SoundFX.swift` |
| Animazioni iPhone: fine allenamento (coriandoli, numeri, giorni con note che salgono, obiettivo, serie di settimane, medaglie, record), record in sessione (badge, coriandoli, avviso), Home che festeggia solo novità non viste e solo quando si vede | `Peak/Design/Celebration.swift`, `WorkoutSummaryView.swift`, `WorkoutSessionView.swift`, `HomeSections.swift` |
| Web a tutto schermo ≥900px (binario a sinistra, pagine a 2–3 colonne, fogli come finestre); barra in basso che arriva al bordo; fascia piena sotto la barra di stato (meta `black-translucent`) al posto del blur | `web/src/app.css`, `App.svelte`, pagine principali, `index.html` |

**In corso / da fare**
- Suoni scelti dall'utente (18 ott): serie = Kenney `drop_002`, record = Pixabay `notification`, gli altri restano quelli sintetizzati (crediti in `web/src/sounds/CREDITS.md`; `make-sounds.mjs` non li sovrascrive). Pagina di ascolto: `scratchpad/suoni-prova/index.html` della sessione 7e2d33df.
- Animazioni web: unite su `main` (9a4f224), check e build ok; `web/dist` da ricostruire prima del deploy.
- Da provare sul telefono: lag di Allenamento e Me, animazioni, barra in basso e blur in alto della web app (solo dopo il deploy).
- Riga vecchia più sotto: «Impostazioni → Apple Watch» ora esiste davvero (interruttore «Usa l'Apple Watch»).

# Web: ME, scheda generale, icone (18 ottobre 2026, ramo feature/figure-muscoli, non committato)

Web e server pubblicati il 18 ott. **iPhone portato** (scheda generale, Me, riepilogo, macchinario per gruppo, passo 0,25, dischi su due lati): compila (`swiftc -typecheck`), **non provato su telefono né con i test** (da chiedere prima). Manca sull'iPhone: inglese (l'app ha solo italiano; la lingua si sincronizza ma non cambia nulla), icone SVG (qui simboli di sistema), selettore icone «Tutte», montagna della Home.

| Pezzo | Dove |
|---|---|
| Tab **Me** (dopo Macchinari): profilo, panoramica, medaglie, tutti i grafici; la Home resta veloce (medaglie a carosello `Medal.svelte`) | `web/src/pages/Me.svelte`, `Home.svelte`, `lib/medalinfo.ts` (medaglie a una data: «cosa hai guadagnato oggi») |
| Riepilogo: la tua settimana (giorni, obiettivo, settimane di fila) e medaglie salite | `Summary.svelte` |
| Assi veri su attività e volume settimanale | `Heatmap.svelte`, `WeekBars.svelte` |
| **Scheda generale** (kind `program`) che contiene i **giorni** (i vecchi `template`): `program` e `weekday` sul giorno, `useDays` sulla scheda, impostazione `activeProgram`; i giorni di prima finiscono in «La mia scheda» (id fisso `DEFAULT_PROGRAM`, una volta sola dopo la sync) | `common/docs.ts`, `server/backup.ts` (`programs`, `programID`, `weekday`), `lib/actions.ts`, `lib/derive.ts` (`nextDay`), `Workouts.svelte`, `ProgramEditor.svelte`, `TemplateEditor.svelte` |
| Icona del giorno: automatica dal nome (`common/template-icon.ts`) o scelta (muscoli, corpo, attrezzi, generali) | `TemplateIcon.svelte`, `IconPicker.svelte`, `solid-icons.ts` |
| Macchinario creato a mano di proposito (`custom`) non entra nel banner «fuori catalogo» | `Maxes.svelte`, `ExerciseEditor.svelte` |
| Lingua in Impostazioni (impostazione `language`, sincronizzata) | `i18n.ts`, `Settings.svelte`, `App.svelte` |
| Nuovo macchinario: prima il gruppo, poi la ricerca, poi a mano | `CatalogPicker.svelte` |
| Incremento del carico: − / + da 0,25 | `Stepper.svelte` (`compact`) |

Da sapere:
- **Licenze icone**: Lucide (ISC) in `Icon.svelte`, game-icons.net (**CC BY 3.0, serve citare**) in `solid-icons.ts`; i testi in `web/src/components/*LICENSE.txt` e riga nelle Impostazioni.
- **Ordine di rilascio**: prima il server (nuovo kind `program`, nuovi campi). Un iPhone vecchio salta il kind `program` (`SyncDocs.apply` → `skipped`, mai cancellato): letto nel codice, non provato. `KEEP_IF_ABSENT` protegge `program`, `weekday`, `icon`, `custom`.
- Nei testi italiani «scheda» = la generale, «giorno» = il vecchio piano; in inglese Program / Plan.
- Corretto un `XX` che compariva nel selettore dei gruppi (`FocusPicker.svelte`).
- Verifica: `npm test` 102; `svelte-check` 0; `check-i18n` ok; `vite build`; prova nel browser con dati finti.

---

# Figure dei muscoli e Home (18 ottobre 2026, ramo feature/figure-muscoli)

Stato da leggere per primo. Non è ancora su main né pubblicato.

| Pezzo | Dove |
|---|---|
| Disegno del corpo (fronte e schiena) con 16 muscoli, dai contorni MIT di react-muscle-highlighter | `scripts/anatomy-src/` (sorgente e LICENSE.txt, © My Muscle Contributors), generato in `common/anatomy.ts` e `Peak/Design/MuscleFigureShapes.swift` da `node scripts/gen-anatomy.ts` |
| Muscoli e gruppi, nomi IT/EN | `common/muscle-info.ts` (id mai rinominati) |
| Zoom sulla zona che lavora e scelta della vista (regola identica web e iPhone) | `common/muscles.ts` (`zoomFor`, `viewFor`), `AnatomyZoom` e `anatomyView` nel Swift |
| Muscoli principali delle 291 voci del catalogo + vista forzata | `scripts/catalog-muscles.txt` → `common/catalog.json` (campi `muscles`, `view`) con `node scripts/gen-catalog-muscles.ts` |
| Macchinari personalizzati: muscoli toccati sulla figura | documento `exercise` (`muscles`, `view`) in `common/docs.ts`, `KEEP_IF_ABSENT`, backup del server, `SyncDocs`/`BackupDTO` su iPhone |
| Figura nel web | `web/src/components/MuscleFigure.svelte`, `FigThumb.svelte`; posti: sessione, scheda, lista macchinari, dettaglio, riepilogo, editor |
| Figura nel iPhone | `Peak/Design/MuscleFigureView.swift` (`MuscleFigureView`, `ExerciseFigure`); posti: sessione, scheda, lista, dettaglio, riepilogo, editor |
| Home: medaglie come elenco con livelli e cosa manca; obiettivo e sezioni spiegati | `web/src/pages/Home.svelte`, `Peak/Features/Home/` |
| Tutorial: due passi nuovi (medaglie e obiettivo, figure) per chi l'ha già finito | setting `tourSeen` (default 1, sincronizzato); `Tour.svelte`, `TourOverlay.swift` |

Da sapere prima di toccare:
- **Ordine di rilascio**: prima il server (`web/dist` e `common/`), poi i client. Il server vecchio scarta `muscles`/`view`
  e il setting `tourSeen`; l'iPhone con AltStore 2.1 non li manda e `KEEP_IF_ABSENT` tiene quelli che ci sono.
- Il catalogo sul iPhone è una copia nell'app: `Catalog.swift` decodifica `muscles` e `view` con un default, così una copia vecchia non rompe il decode.
- Le figure non sono le foto dei macchinari (quei disegni sono del costruttore): sono i contorni MIT colorati per gruppo.

Verifica fatta (18 ottobre): `npm test` 101 verdi; `svelte-check` 0 errori e 0 avvisi; `check-i18n` ok; `vite build` ok;
`swiftc -typecheck` dell'app ok (i test XCTest non si caricano senza Xcode). Nel browser, con dati di prova: Home, lista
macchinari, dettaglio, riepilogo con fronte e retro.

Non fatto: `xcodebuild test` sul telefono (telefono offline, era stato approvato); l'editor del macchinario personalizzato
in modalità «tocco» non è stato provato nel browser; l'app Watch non è toccata.

---

# Peak 3.0 — stato al 15 ottobre 2026 (leggere per primo)

Il piano è `~/.claude/plans/semplifica-l-app-implementiamo-una-goofy-coral.md`. **Tutto è su `main`, niente è pubblicato**: web, server e iPhone
compilano e i test passano (`npm test`: 94; iPhone: `build-for-testing` per dispositivo, i test Swift non sono mai stati eseguiti).

| Pezzo | Dove |
|---|---|
| Tolti: formula 1RM (solo Epley), sottopagina Schede, promemoria backup, Catalogo/«La tua palestra», conteggio ripetizioni del Watch, codice di migrazione 2.0; `SettingsView.swift` diviso in un file per sottopagina | `Peak/Features/Settings/`, `common/domain.ts`, `PeakWatch/` |
| **Catalogo con id**: 291 esercizi, IT+EN+sinonimi, id slug stabili; ricerca, collegamento per nome, `catalog` sull'esercizio | `common/catalog.json` (fonte unica), `common/catalog.ts`, `server/catalog.ts`, `Peak/Model/Catalog.swift`, `web/src/components/CatalogPicker.svelte` |
| **Amici**: richieste per username, invito monouso (link + QR), lega (volume/allenamenti/settimane di fila), classifica per esercizio sull'1RM, profilo con schede copiabili, «nascondi agli amici» | `server/social.ts`, `server/api.ts` (`/api/amici`, `/api/inviti`, `/api/lega`, `/api/classifica`, `/api/novita`), `web/src/pages/Friends.svelte`, `Peak/Features/Friends/` |
| **Nuova navigazione** a 6 schede: Home, Allenamento, Progressi, Macchinari, Amici, Impostazioni | `web/src/App.svelte`, `Peak/Features/Root/RootView.swift` |
| **Home**: montagna con frasi a rotazione, barra dell'obiettivo, attività, grafici, medaglie | `web/src/pages/Home.svelte`, `Peak/Features/Home/`, `common/medals.ts` |
| **Obiettivo settimanale** scelto all'apertura (schermata a tutto schermo) e **tutorial** sulle schermate vere; impostazioni `weeklyGoal` e `tutorialDone` sincronizzate | `GoalPicker.svelte`, `Tour.svelte`, `GoalPickerView.swift`, `TourOverlay.swift` |
| **Icone per attrezzo** (16 ott): 26 pittogrammi nuovi (48 in tutto), ogni voce del catalogo riassegnata a mano; un collegato mostra sempre l'attrezzo del catalogo, un personalizzato nessuna immagine finché non la scegli; i personalizzati di prima tengono l'icona dedotta dal nome (fissata una volta: sul server `migrateCatalog` con `user_version` 2, sull'iPhone `freezeGlyphsOnce`, e all'import di backup vecchi). Calcolatore dischi anche per hip thrust, EZ, trap bar e ogni «plate loaded» | `common/glyph.ts` (fonte), `scripts/gen-glyphs.ts` → `Peak/Design/MachineGlyphShapes.swift` (test di parità in `npm test`) |

Da sapere:
- Un client vecchio (AltStore 2.1) che non manda `catalog`/`hidden` non li cancella (`KEEP_IF_ABSENT`, `server/store.ts`); le impostazioni tolte restano accettate e ignorate (`LEGACY_SETTINGS`).
- Il server collega al catalogo gli esercizi senza id all'avvio (`migrateCatalog`), l'iPhone una volta (`linkCatalogOnce`).
- **Mai emoji nell'interfaccia**: SVG sul web, SF Symbols su iPhone.
- Versione 3.0 (build 9) in `project.yml` e `web/package.json`: tenerle uguali.

Da fare, con il via libera dell'utente: **riavviare il server prima di installare l'iPhone** (il server vecchio rifiuta i nomi dei pittogrammi nuovi); provare l'app sul telefono vero **dopo un backup** (migrazione SwiftData con i nuovi campi, sopra quella delle schede mai provata), installare (e rimettere il Watch senza conteggio), deploy/riavvio su Pelican, tag `v3.0` e AltStore.
Non fatto di proposito: pagina `/portale` invariata. (Il link `peak://` nell'app c'è dal 21 dicembre 2026: vedi `DeepLink`.)

---

# Peak — stato al 15 ottobre 2026 (leggere per primo)

Massimali diventa **Peak**: l'app web su `peak.yrb4g.com` (stessi dati dell'iPhone, sul server, col login di yG) e
l'iPhone che sincronizza con lo stesso server. Le decisioni prese con l'utente stanno nel piano approvato
(`~/.claude/plans/the-task-is-to-gentle-planet.md`, fuori dal repo).

## Fatto e verificato (ramo `main`)

| Pezzo | Dove | Prova |
|---|---|---|
| Logica condivisa web+server (1RM, record derivati, riscaldamento, progressione, dischi, statistiche, pittogrammi, catalogo da 98, formati) | `common/` | `npm test` |
| Server senza dipendenze (`node:http`, `node:sqlite`): login yG (OIDC+PKCE a mano), sync, foto, import/export backup, dispositivi, Web Push, portale per yG | `server/` | `npm test` (58 test, con un finto authentik) |
| Client web offline (Svelte 5, IndexedDB, service worker), tutte le schermate, IT+EN | `web/` (build committata in `web/dist`) | `cd web && npx svelte-check && node scripts/check-i18n.mjs && npx vite build`; prova nel browser con coda offline e secondo dispositivo |
| Pagina `/account/peak`, tile, blueprint 210, script dei segreti, selftest | repo **yG** (commit `c01f50a`, spinto e deployato il 14 ott) | `npm test` in yG, 100 controlli |
| Benvenuto web prima del login: `/` senza sessione → `/benvenuto.html` (5 scene animate, logo che passa in alto a sinistra, sfondo video fatto con `/brag`, «Accedi con yG») | `web/public/benvenuto.*`, `server/index.ts`; sfondo in `brag-output-sfondo/` (non tracciata) | `npm test` (anche il `Range` dei `.mp4`); Chrome headless a 390 px |
| App iPhone rinominata Peak (cartelle, target, nome visibile, 2.0) | `main` | compila per dispositivo (senza simulatore) |
| **Schede di allenamento** (nome, esercizi con serie / rip min–max / peso; si scelgono all'avvio, si cambiano in sessione, «Salva come scheda», domanda di aggiornamento a fine allenamento; Watch e Live Activity mostrano obiettivo e prossimo esercizio) | documento `template` + `plan`/`template` nel `workout` (`common/docs.ts`, `common/plan.ts`), backup (`server/backup.ts`), web (`TemplateEditor.svelte`, `Session.svelte`), iPhone (`WorkoutTemplate.swift`, `TemplateEditorView.swift`, `Plan`) | `npm test` (anche `common/plan.test.ts`), prova nel browser, `PeakTests/TemplateTests` (78 test sul telefono, tutti verdi) |
| Impostazioni a sottopagine (Generale, Allenamento, Schede, Account, Backup, Catalogo; l'iPhone anche Watch e Salute) e tre interruttori sincronizzati: serie / rip / peso nelle schede | `web/src/pages/Settings.svelte`, `SettingsView.swift`, `SETTING_DEFAULTS` | idem |
| Benvenuto a sei scene (Schede terza) sul web e in SwiftUI (con l'icona dell'app); video di lancio nuovo | `web/public/benvenuto.*`, `WelcomeView.swift`, `brag-output-peak/` (non tracciata) | Chrome headless a 390 px; `npx hyperframes check` e render |

Bundle id, nome dello store SwiftData, chiavi UserDefaults e **modulo Swift (`PRODUCT_MODULE_NAME: Massimali`)** non sono
cambiati di proposito: i dati degli utenti non si toccano.

## Da fare

1. **Sito online dal 14 ott** (peak.yrb4g.com): server Pelican, proxy NPM, blueprint 210 + `svc-peak`, segreti, deploy di yG e cron notturno
   (`peak-sincronizza-accessi.sh --locale`, 03:30 sull'Oracle) sono a posto. Mancano due cose che solo l'utente può fare: **Restart del server
   in Pelican** (porta `/sw.js` con `no-store`: Cloudflare lo teneva 4 ore; poi `curl -sI https://peak.yrb4g.com/sw.js` non deve dire `HIT`)
   e **un primo login** con un utente in `svc-peak`. Dopo il login: `/account/peak` su yG deve mostrare i dati, e si lancia una volta a mano
   `peak-sincronizza-accessi.sh`. Il `sub` è lo stesso in yG e Peak (entrambi i provider usano `hashed_user_id`); l'email è solo il ripiego.
2. **iPhone** (tutto su `main`): compila e i 78 test di `PeakTests` passano sul telefono (15 ott; un test vecchio, `testEditingASetRechecksTheLaterOnes`, leggeva `recordList` prima del salvataggio ed è stato sistemato). Il 15 ott l'app con le schede è stata installata sul telefono vero con `SENZA_WATCH=1 scripts/install_device.sh` (bundle id `…massimali.HKR6AKCLPA`): **la migrazione SwiftData sui dati veri e le schede a mano le deve ancora provare l'utente**. **App Watch**: il tentativo di installarla è scaduto (tunnel) dopo che lo script aveva già tolto la vecchia: serve rilanciare `scripts/install_device.sh` con l'orologio sbloccato. Sul telefono c'è anche l'app `…massimali` (senza suffisso) messa dall'esecuzione dei test: è una copia a parte, con dati suoi. Sotto, la descrizione della parte di sincronizzazione scritta prima.
   Collegato: `SyncService` in `PeakApp`/`RootView` (avvio, ritorno in primo piano, dopo ogni salvataggio), `WelcomeView` («Collega a yG»
   grande, «Salta» piccolo, una volta sola anche per chi aggiorna), `ConnectFlow`/`ConnectFlowView` (login, server vuoto, conflitto «Unisci /
   Usa i dati del server», copia `Peak-prima-del-collegamento.json` prima di toccare qualcosa; il token si salva solo a scelta finita), banner
   fisso nella lista, sezione «Account yG» nelle impostazioni, import via server da collegati, «Cancella tutto» anche per le pesate e fino al
   server. Correzioni: passi e dischi in lb (dischi americani, bilanciere 45 lb), calcolatore dischi anche per panche e rack (non «manubri»),
   pittogramma dedotto dal nome finché non lo scegli a mano, pesate modificabili e cancellabili, riscaldamento e progressione nell'unità
   scelta. **Da provare sul telefono vero** (dopo un backup): migrazione SwiftData, login, le due scelte del conflitto, una serie offline che
   si sincronizza, `RecordRulesTests`/`RecordServiceTests` (mai eseguiti: serve il via libera per il simulatore).
3. Rinominare il repo GitHub in `peak` **insieme** a `docs/apps.json` e a `lib/studio.js` di yG (GitHub Pages non fa redirect).
4. Tag `v2.0` (pubblica su AltStore) e installazione sul telefono vero **con un backup prima**.

## Trappole

- Il benvenuto è HTML/CSS/JS a parte (`web/public/benvenuto.*`), non Svelte: `APP_CSP` non ammette script inline. Il server legge `web/dist` all'avvio, quindi dopo `vite build` va riavviato. Un `.mp4` ha bisogno delle risposte `206` (Range), altrimenti Safari non lo riproduce. Il redirect di `/` senza sessione deve restare un redirect: il service worker non mette in cache i redirect, una pagina 200 finirebbe nel guscio offline.
- Per rifare lo sfondo: `brag-output-sfondo/composition` (`npx hyperframes check`, poi `render --output ../brag.mp4`) e copiare in `web/public/benvenuto.mp4`.

- Il codice TypeScript sta in `common/`, non in `shared/`: su macOS `shared/` e `Shared/` (Swift) sono la stessa cartella.
- Su Pelican (egg 1) ogni riavvio è anche un deploy: `git pull --ff-only` e `node server/index.ts`, **niente npm**. Il server stampa
  `Server avviato sulla porta N`: Wings lo cerca per segnare il server come avviato.
- Provato solo con Node 26; l'egg usa `nodejs_24`.
- Mai `xcodebuild test` o simulatore senza chiedere (blocca il Mac). La regola dei record in Swift si prova con
  `scripts/check_records.sh` (solo swiftc) sugli stessi vettori di `common/fixtures/records.json`.

---

# Handoff — Massimali 1.3 (ottobre 2026)

Stato del lavoro per chi riprende, persona o agente. Il "come funziona" sta nel README;
qui ci sono cosa è stato fatto, cosa è verificato e cosa resta aperto.

## Fatto (un commit per funzionalità, su `main`)

| Funzionalità | Dove | Interruttore |
|---|---|---|
| Riscaldamento sulla griglia del macchinario: dal massimale si scende di N passi fino al peso più vicino al calcolato | `Model/Warmup.swift` | — |
| Esecuzione mono/bilaterale per macchinario (editor, dettaglio, backup) | `Model/Exercise.swift` `isUnilateral` | — |
| Timer di recupero: globale + per macchinario, ±15 s, Live Activity, notifica locale | `Store/RestTimer.swift` | Impostazioni → Allenamento |
| Prossimo carico (doppia progressione, range rip nelle impostazioni) | `Model/Progression.swift` | idem |
| Calcolatore dischi animato (bilanciere / plate loaded, dal pittogramma) | `Model/Plates.swift`, `Design/PlateBarView.swift` | idem |
| App Watch: conta le ripetizioni sulle braccia, vibra, registra la serie sull'iPhone | `MassimaliWatch/`, `WatchShared/`, `Store/WatchBridge.swift` | Impostazioni → Apple Watch |
| Installazione con il Watch dal Mac | `scripts/install_device.sh` | — |

Le serie dall'iPhone e dal Watch passano dallo stesso `RecordService.addSet`.

## Decisioni prese con l'utente

- Riscaldamento: peso **più vicino** a quello calcolato, non per difetto.
- Mono/bilaterale: solo etichetta, più il Watch. Nessun effetto su volume o serie per lato.
  Braccia/gambe si deducono dal gruppo muscolare (`worksLegs`).
- Watch, modalità di default: via (dal telefono o dal Watch) e fine automatica dopo N s
  fermo (default 4). Le altre due: via e fine a mano, tutto automatico. Tutto regolabile.
- Tutte le funzioni nuove si possono disattivare nelle impostazioni.
- **AltStore resta senza Watch; l'utente usa la versione con il Watch installata dal Mac.**

## Perché il Watch non passa da AltStore (verificato, non teoria)

Prove fatte sui dispositivi reali con una build di diagnostica (log `PROBE`):

1. App Watch installata da sola, app iPhone senza `Watch/`: entrambe le parti rispondono
   `watchAppInstalled`/`companionInstalled=false`.
2. App iPhone con `Watch/`: l'iPhone non installa da solo l'app sull'orologio (le build
   di sviluppo non vengono spinte).
3. App iPhone con `Watch/` e **poi** app Watch installata direttamente: collegate.
   Contesto ricevuto, app aperta da HealthKit, serie 42,5 × 7 arrivata all'iPhone.
4. App iPhone sostituita con una senza `Watch/`: il Watch torna a `companionInstalled=false`.

AltSign (`rileytestut/AltSign`, `ALTSigner.mm` + `ldid.cpp` riga ~2240) considera
annidati solo `Frameworks/*.framework` e `PlugIns/*.appex`. Così rifirma l'eseguibile in
`Watch/` senza entitlement e l'installazione fallisce. Si sblocca solo con un account a
pagamento (TestFlight/App Store) o se AltStore risolve le issue #229 e #684.

## Verificato / non verificato

- ✅ Test unitari fino al calcolatore dischi: 66 test verdi (Warmup, Progression, Plates,
  backup con i nuovi campi, ecc.).
- ✅ `RepCounter`: algoritmo provato con uno script sul Mac su segnali sintetici
  (10 rip verticali, 8 diagonali, polso fermo = 0, sensibilità, rip veloci da 1,2 s).
- ✅ Collegamento iPhone ↔ Watch end-to-end sui dispositivi (prova 3 sopra).
- ⚠️ `RepCounterTests.swift` e la suite completa dopo i commit Watch **non sono stati
  eseguiti nel simulatore**: l'utente ha chiesto di non lanciare test (il Mac si blocca).
  L'app iPhone e il Watch compilano.
- ⚠️ **Precisione del conteggio su esercizi veri: da provare in palestra.** La manopola
  è la sensibilità nelle impostazioni. Se sbaglia sistematicamente, il passo successivo è
  una soglia adattiva sull'ampiezza delle prime ripetizioni (commento `ponytail:` in
  `RepCounter.swift`).
- ⚠️ Il riferimento fisso per l'accelerazione (`WatchModel.handle`) usa la trasposta di
  `attitude.rotationMatrix`. Non è verificato che z sia davvero verticale; l'asse
  principale lo rende comunque robusto.
- ⚠️ Live Activity: a recupero finito con l'app in background resta su 0:00 finché l'app
  non la aggiorna (commento `ponytail:`).

## Da sapere prima di toccare qualcosa

- **Non lanciare test o simulatore senza chiedere**: su questo Mac lo bloccano. Per
  controllare che compili, build per `generic/platform=watchOS Simulator` o per il
  dispositivo. Per la logica pura basta uno script `swiftc` sul Mac.
- Il simulatore iPhone 17 Pro del README non esiste più: c'è `iPhone 18 Pro`.
- Bundle id: l'app AltStore è `com.gabrieleforghieri.massimali.HKR6AKCLPA`, il Watch è
  `….HKR6AKCLPA.watchkitapp` (fisso in `project.yml`). Se cambia team va cambiato lì,
  e lo script si ferma se non corrisponde.
- Nessun nuovo entitlement o chiave privacy nell'app iPhone, quindi `docs/apps.json`
  non è cambiato. HealthKit e Motion sono solo nel target Watch, che non va su AltStore.
- Su AltStore è pubblicata la 1.3.2 (tag `v1.3.2`, CI `altstore-release.yml`) **senza Watch**. È identica alla
  1.3.1: serve solo a far **rifirmare** l'app. Il refresh del 9 ottobre aveva scaricato un profilo senza HealthKit
  mentre l'app era firmata con HealthKit, e iOS non la apriva più («Profile Missing»); il refresh rinnova il
  profilo, non la firma. Finché l'App ID non riottiene HealthKit (build Xcode, serve l'Apple ID in Xcode),
  su AltStore la parte Salute non funziona.
- L'utente è tornato alla versione AltStore sull'iPhone: per lui la versione con il Watch **non è ancora pronta** (problemi da raccogliere con l'utente prima di riprendere).

## Prossimi passi possibili

1. Prova in palestra del conteggio (curl, spinte, lat machine, rematore) e taratura della
   sensibilità o soglia adattiva.
2. Eseguire la suite di test quando il Mac è libero
   (`xcodebuild test … -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`).
3. Ricordare che aggiornare Massimali da AltStore toglie il Watch: dopo, rilanciare
   `install_device.sh`.
4. Eventuale: countdown del recupero anche sul Watch, vibrazione a fine recupero al polso.

## Sincronizzazione iPhone: due correzioni (da provare sul telefono)

- `SyncService.downloadPhotos`: una foto che il server non ha (404) viene saltata, il macchinario resta senza; prima l'errore bloccava ogni giro. Gli altri errori di rete fermano ancora il giro.
- `SyncService.push`: i documenti scartati dal server (`scartati`) non vengono più segnati puliti, restano sporchi come sul web e non si rimandano finché non cambia la loro `m`.
- Non provato sul telefono: giro con una foto assente sul server, e documento scartato che resta in coda (`pendingCount`).
