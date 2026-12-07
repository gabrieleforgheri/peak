# common

## Overview
Logica di dominio pura in TypeScript, condivisa da `server/` (Node 24, type stripping) e da `web/` (Vite). Nessuna dipendenza, nessun I/O: solo sintassi cancellabile (niente `enum`, niente parameter properties).

Attenzione, non confondere: `common/` (TypeScript, questa cartella) non e' `Shared/` (Swift, radice del repo, contiene solo `WorkoutActivityAttributes.swift` per le Live Activity). `common/` e' invece il *gemello TypeScript* della logica Swift in `Peak/Model`, `Peak/Utils`, `Peak/Design`: i file portano in testa il riferimento allo Swift corrispondente (es. `domain.ts` da `Massimali/Model`, `stats.ts` da `Utils/Stats.swift`, `plan.ts` da `WorkoutTemplate.swift`, `medals.ts` da `Medals.swift`, `records.ts` da `RecordRules.swift`).

## Interface
- `docs.ts`: i documenti sincronizzati e il loro confine di fiducia. `KINDS`, `parseDoc(kind, uuid, data)` (validatore, ritorna `{data}` o `{error}`), `upgradeDoc`, `KEEP_IF_ABSENT`, `SETTING_DEFAULTS`, `LEGACY_SETTINGS`, `split(docs)`, `LiveDoc`, `normUuid`, `newUuid`, `isoSec`, `parseIso`, `floorSec`, `cleanItems` (righe di scheda/piano con `rows`, `rest`, `note`, `superset`), `cleanMuscles`, `PlanRow`, `ROW_TYPES`, `SET_TYPES`, `isTemplateIcon`, `MUSCLE_GROUPS`, `GLYPHS`, `TEMPLATE_ICONS`, `ACCENTS`, `CATALOG_ID_RE`.
- `domain.ts`: `oneRepMax` (Epley), `beats`, `bestOf(records, measure?)`, `MEASURES`/`Measure`, `counts`/`beatsFor` (massimali per tipo di misura), `hasOneRm`/`oneRepMaxFor` (il 1RM esiste solo per peso x ripetizioni e zavorra), `EPSILON`, `warmupPlan`, `nextLoad`, `progressionFor`, `loadPlates`, `plateMode`, `toDisplay`/`toKg` (kg <-> lb, `KG_PER_LB`), `settingsForUnitChange`.
- `records.ts`: `deriveRecords(manual, sets, liveWorkouts, measures?)` (`measures`: uuid esercizio -> tipo di misura; assente = peso x ripetizioni) ricava i PR automatici e i flag PR delle serie; `recordsByExercise`, `currentBest`.
- `stats.ts`: `weekStart` (settimane da lunedi'), `workoutVolume`, `weeklyVolume`, `volumeByGroup`, `setsByMuscle` (1 serie al primo muscolo dell'esercizio, mezza agli altri, riscaldamento escluso; fixture `fixtures/stats.json`, gemella `Peak/Model/MuscleSets.swift`), `topMovers`, `sessionCount`, `weeklyStreak`, `weeklyGoal`.
- `plan.ts`: `sessionItems`, `itemFromSets`, `addItem`/`removeItem`/`replaceItem`/`moveItem`, `differsFromTemplate`; serie previste (fixture `fixtures/plan.json`): `summarizeRows` (i vecchi campi `sets/repsMin/repsMax/weight` ricavati da `rows`), `expandItem` (una riga senza `rows` in N righe uguali), `withNewRowIds` (copia di un piano con id nuovi per le serie previste), `withTargets` (obiettivo cambiato: cadono le `rows`, restano recupero, nota, superset).
- `catalog.ts` + `catalog.json`: tipo `CatalogEntry`, `EQUIPMENT`, `matchByName`, `searchCatalog`, `norm`. Ogni voce ha `equipment` (scelto a mano, non ricavato dal pittogramma); `measure` (opzionale) e' solo il tipo di misura di partenza per gli esercizi creati dal catalogo da ora in poi, non tocca mai quelli che esistono. Le voci cardio (`equipment: 'cardio'`, misura `distanceDuration` o `duration`) e quelle con elastico (`'band'`) stanno nel gruppo del muscolo principale: non esiste un gruppo cardio. Le voci nuove vanno anche in `scripts/catalog-muscles.txt` (poi `node scripts/gen-catalog-muscles.ts`). `catalog.json` e' la fonte unica del catalogo (id slug mai cambiati ne' riusati); `server/catalog.ts` lo legge e lo serve.
- `muscle-info.ts` (`MUSCLES`, `MUSCLE_INFO`, `isMuscle`), `muscles.ts` (`figureFor`, `viewFor`, `zoomFor`, `pieces`, `groupOf`), `anatomy.ts` (contorni, GENERATO da `scripts/gen-anatomy.ts`: non modificarlo a mano).
- `glyph.ts` (`SHAPES`, `suggestedGlyph`, `isGlyph`, `glyphOf`, `glyphSvg`), `template-icon.ts` (`suggestTemplateIcon`), `medals.ts` (`medals`, `medalTotals`), `format.ts` (`weight`, `volume`, `duration`, `byMonth`...), `install.ts` (`installTarget`), `qr.ts` (`qrMatrix`, `qrSvg`, versioni 1-10).
- `fixtures/`: vettori di prova condivisi con Swift (`records.json`, `records-measure.json` per i tipi di misura oltre peso x ripetizioni, `progression.json`, `stats.json`, `plan.json`), non codice. `records-measure.json` ha la forma di `records.json` piu' `measure` per caso e `seconds`/`distance` per serie; `plan.json` ha `summary`, `expand`, `copy`, `targets`.

## Invariants
- Invariante di allineamento con Swift: la stessa regola esiste due volte (TS qui, Swift in `Peak/`) e deve dare gli stessi risultati. Per i record e' verificato: `common/fixtures/records.json` e' letto sia da `records.test.ts` sia da `scripts/check_records.sh` (compila `Peak/Model/RecordRules.swift` con `swiftc`, senza Xcode). Lo stesso vale per la doppia progressione (`nextLoad` -> `{weight, reps, up}`, `up` = si sale di carico): `progression.json` e' letto da `domain.test.ts` e da `scripts/check_records.sh` (compila anche `Peak/Model/Progression.swift`). Anche le serie per muscolo (`setsByMuscle`): `stats.json` e' letto da `domain.test.ts` e da `scripts/check_records.sh` (compila `Peak/Model/MuscleSets.swift`). Per le altre regole l'allineamento e' per convenzione: cambiando una regola si cambia anche lo Swift gemello.
- I record automatici e il flag PR delle serie non si sincronizzano mai: si ricalcolano con `deriveRecords`, uguale su web, server e iPhone.
- I pesi sono sempre in kg nei dati; la conversione in lb avviene solo ai bordi (`toDisplay`/`toKg`).
- `parseDoc` e' l'unico confine di fiducia dei documenti in ingresso; i campi nati dopo un client vecchio stanno in `KEEP_IF_ABSENT` perche' non spariscano.
- Campi della fase 0 (`measure` dell'esercizio; `type`, `seconds`, `distance` della serie; `rows`, `rest`, `note`, `superset` delle righe di scheda e piano): assenti quando hanno il valore di base, mai scritti come `null`/`''`/`'weightReps'`, e `upgradeDoc` non li aggiunge: l'iPhone marca un documento sporco se l'hash della sua codifica cambia, e scrivere i default rimanderebbe tutto con `m` nuova sopra le modifiche del web. `rest` 0 (timer spento) NON e' il valore di base e si scrive. Non si distingue «default» da «client che non conosce il campo» dal documento: lo dice `formato: 2` nel corpo di `POST /api/sync` (vedi `server/`).
- Il 1RM stimato esiste solo per peso x ripetizioni e zavorra (`hasOneRm`); per gli altri tipi di misura classifiche, medaglia di forza, progressione e grafici non lo calcolano. Il volume non cambia (fase 5.4).
- Gli id di `MUSCLES` e del catalogo non si rinominano ne' si riusano (finiscono nei documenti).
- Le date dei documenti sono ISO a secondi interi (`isoSec`), gli uuid maiuscoli (`normUuid`), come nell'app iPhone.
- Ordine di rilascio: se cambia il formato dei documenti, prima il server (`common/` + `web/dist`), poi i client.

## Side Effects
- Nessuno: funzioni pure. Unica fonte di tempo implicito `Date.now()` come default di `now` in `stats.ts`; `weekStart` usa il fuso del runtime (il server imposta `TZ=Europe/Rome`).

## Verification
- Run: `npm test` (`node --test common/ server/`)
- Run: `npm run typecheck` (pulito)
- Record Swift vs TS: `scripts/check_records.sh`
