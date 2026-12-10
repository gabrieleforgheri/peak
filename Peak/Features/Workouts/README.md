# Features/Workouts

## Overview
Scheda "Allenamento": elenco sessioni e schede, sessione in corso, aggiunta di serie, riepilogo, editor di schede e programmi.

## Interface
- `WorkoutsListView` (con `MiniStat`, `ReorderDaysSheet`), HEVY 6.1: montagna, avvisi dei report, sessione in corso (riprendi, elimina) o «Avvia allenamento vuoto», poi tutte le schede (quella in uso aperta per prima; aperte e chiuse si ricordano in `peak.progOpen`), un riquadro per giorno con «Inizia» e menu (modifica, duplica, sposta, riordina). Lo storico sta in Me e nel Calendario. Duplica, sposta e riordina passano da `Programs` (`Plan.placeDays`).
- `WorkoutSessionView`: sessione attiva (recupero con `RestTimer`, Live Activity, ponte Watch). Tocco sulla durata della testata -> `WorkoutTimeSheet` (inizio, durata, pausa; HEVY 1.14); menu in alto: pausa e «Impostazioni allenamento» (apre `TrainingSettingsView`, 1.17); menu dell'esercizio: «Aggiungi riscaldamento» -> `WarmupSheet` (1.10) e unita' dell'esercizio (1.17); tasto «Dischi» sopra la tastiera di un peso -> `PlatesSheet` (sbarra, dischi, carico piu' vicino; 1.11). Record in diretta (1.15): `RecordService.liveRecords` a ogni serie nuova, striscia in alto e medaglione al posto del numero; la prima volta di un esercizio non si festeggia. Schermo acceso con `keepAwake`. I fogli nuovi stanno in `SessionToolSheets.swift`. Ogni card esercizio mostra sotto l'obiettivo un consiglio di carico («Sali a…» / «Resta a…») solo se `progressionEnabled` e la riga della scheda ha `repsMin`/`repsMax` validi: usa quel range, non quello delle impostazioni.
- `ExerciseTableCard` ha due modi (`AppSettings.entryMode`, per iPhone, predefinito `sheet`): foglio (righe da toccare che aprono `AddSetSheet` con i valori della riga, «Scorso» a due pagine) o tabella da spuntare; «Note» e «Recupero» stanno nel menu dell'esercizio.
- `AddSetSheet` (`Mode`), `FocusPickerSheet`, `MuscleDetailSheet`.
- `ExercisePickerSheet` (HEVY 6.5): ricerca, filtri per attrezzo (`Exercise.equipment`, nomi in `EquipmentNames`) e muscolo, usati di recente in cima, statistiche dell'esercizio; coi filtri propone anche le voci del catalogo che non hai.
- `WorkoutDestination`: dove porta il tocco su un allenamento, deciso all'apertura: la sessione se è in corso, `WorkoutDetailView` (lettura e menu, HEVY 4.3-4.4) se è concluso.
- `SaveWorkoutView`: «Modifica i dettagli» di uno concluso (nome, descrizione, inizio e durata, foto, chi lo vede; un solo «Salva», in alto). «Termina» chiude e salva subito (`WorkoutFinisher`) e apre il riepilogo. `WorkoutPhotosRow`: fino a 3 foto. `WorkoutFacts.swift`: muscoli in percentuale, serie migliore, scheda da condividere.
- `WorkoutSummaryView`: riepilogo dopo la sessione: «Il tuo N° allenamento», schede da scorrere (record, ultimi 7 giorni, muscoli, esercizi, peso sollevato) ognuna condivisibile con `ShareImageSheet`, settimana, medaglie e «Dettagli» (nome, descrizione, foto, chi lo vede, «Aggiornare il giorno?»), che si salvano da soli: è l'unica schermata di fine allenamento. Come `web/src/pages/Summary.svelte`.
- `ExploreView`, `ExploreProgramView` (HEVY 6.4): programmi pronti di `ReadyPrograms.bundled` con filtri; si salvano tutti (scheda nuova, in uso) o un giorno solo con `Programs.save`, che crea dal catalogo gli esercizi che mancano.
- `CoachViews.swift` (HEVY fase 10): `WorkoutModeMenu` e `TrainerIntro` (il titolo «Workout / Trainer» con la freccia del tab Allenamento: Trainer mostra il programma dell'allenatore o la presentazione), `CoachCard` in Allenamento, `CoachView` (settimana e blocco, scarico, cambio degli esercizi secondari, esclusi), `CoachQuestionsView` (9 domande come il Trainer di Hevy, riepilogo a quattro carte con gli esercizi a richiesta, `Programs.saveCoach`; scelte comuni in `Coach.places`/`focusGroups`; il peso si salva come pesata solo se lo tocchi), `CoachPreview`, `CoachReportView`. Come sul web, etichetta del carico, alternative e scarico non toccano ancora l'allenamento in corso: sono solo regole in `Coach`.
- `TemplateEditorView` (HEVY 6.2): un giorno con una riga per serie come la tabella dell'allenamento (`SessionField`, `SessionDrafts`, campi chiavati per posizione), recupero, nota, superset, sostituisci, riordina. Un giorno vecchio senza `rows` si scrive solo all'esercizio cambiato. `ProgramEditorView`: `WorkoutProgram`.
- Dipende da [Model](../../Model/README.md) (`Workout`, `Plan`, `Warmup`, `Plates`), [Store](../../Store/README.md) (`RecordService`, `WatchBridge`, `WorkoutActivity`, `HealthService`).

## Invariants
- Le serie si registrano solo con `RecordService.addSet`, lo stesso percorso usato dal Watch.
- Una sessione ha `endedAt == nil` finché è in corso; la lista di oggi è la copia (`planRaw`) della scheda.

## Side Effects
- Scrittura SwiftData; Live Activity, suoni e aptica; messaggi al Watch; scrittura dell'allenamento in Salute alla fine.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
