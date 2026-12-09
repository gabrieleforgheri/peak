# lib

## Overview
Logica non visuale di Peak: stato locale offline-first, sincronizzazione col server, azioni di scrittura, formattazione, i18n, effetti. Le regole di dominio (record, statistiche, medaglie, formato dei documenti) sono in `common/` e arrivano con l'alias `@common/*`; qui si compongono con lo stato dell'app.

## Interface
- `store.svelte.ts`: stato reattivo `S` (ready, synced, online, auth, user, dirty, error...), `rows` (mappa chiave `kind:uuid` -> riga), `put`, `remove`, `batch`, `applyRemote`, `load`, `wipeLocal`, `onWrite`, `getModel()` (modello derivato: esercizi, allenamenti, schede, peso corporeo, misure, impostazioni). Il volume di un allenamento usa il peso corporeo del giorno solo per gli esercizi `reps`/`weighted`/`assisted` (`@common/volume.ts`).
- `types.ts`: tipi del modello (`Ex`, `Wk`, `Tpl`, `Prg`, `Bw`, `Settings`, `Model`, `SetItem`) costruiti sui tipi di `@common/docs.ts`.
- `sync.ts`: `boot()`, `syncNow()`, `resync()`, `call` (fetch con gestione sessione). Giro: foto in coda (quelle dei progressi solo con `photosOnAccount`), push dei documenti sporchi (`POST /api/sync` con `format: FORMAT`, 3; una misura parte senza `photo` se la foto non e' sull'account), pull (`GET /api/sync?after=&format=3`), download foto. Se in IndexedDB il formato salvato (`meta.formato`) e' precedente a un tipo (`kindsNewerThan`, oggi le misure) la prima pull riparte da 0: il server non mandava quel tipo e il cursore l'aveva saltato; un formato che aggiunge soli campi non lo richiede.
- `actions.ts`: tutte le scritture (`startWorkout`, `repeatWorkout`, `startPastWorkout`, `saveWorkout`, `templateChanges`/`updateTemplateFromWorkout`, `addSet`, `saveTemplate`, `saveProgram`, `saveExercise`, `addRecord`, `setSetting`, `changeUnit`, `eraseAll`, `saveCoachProgram`, ...).
- `live.ts`: le operazioni sulla tabella dell'allenamento in corso (`toggleRow` = spunta/toglie la spunta con uuid della serie = id della riga, `editRow`, `addRow`, `removeRow`, `materialize`, `setRpe`, `addExercises`, `removeExercise`, `replaceExercise`, `reorderExercises`, `setSuperset`/`clearSuperset`, `setExerciseRest`, `setNote`, `previousOf`, `weightCodec`). La logica pura sta in `common/session.ts`. Rilegge il modello da sola e non lo rilegge dentro un `batch()`. Il vecchio `sets` diventa `rows` solo al primo tocco di un allenamento in corso (`touch`), mai per uno concluso. L'RPE di una riga non ancora spuntata e' tenuto in `localStorage` (`peak.rpe`), il cronometro in `peak.sw`.
- `live.ts`, `recordsOfSet(ex, serie)`: i tipi di record battuti da una serie fatta (striscia in alto in `Session` e medaglione al posto del numero in `ExerciseTable`).
- `idb.ts`: IndexedDB (`docs`, `meta`, `photos`; una foto dei progressi ha `progress: true`, e `uploaded: false` vuol dire «solo su questo dispositivo»); `photo.ts`: `preparePhoto(file, progress?)`, `photoUrl`, `dropPhoto`.
- `progress.ts`: misure e foto dei progressi (`saveMeasurement`, `deleteMeasurement`, `setEntryPhoto`, `removeEntryPhoto`, `photoStats`, `setPhotosOnAccount`, `removePhotosFromAccount`, `sharePhoto`); `measure-names.ts`: nomi e coppie sinistra/destra.
- `derive.ts`: suggerimenti (`suggestionFor(ex, m, range?)`: senza `range` quello delle impostazioni), riscaldamento, programma attivo, giorno successivo. `exstats.ts` (colla con `common/exercise-stats.ts`: le serie di una linea, nomi e testo delle metriche, una serie scritta secondo il tipo di misura), `howto.ts` (`stepsFor(id)`: i passaggi di `common/howto.json`, caricati a parte come il catalogo). `coach.ts`: risposte, scorciatoie degli attrezzi e impostazione `coach` per le pagine dell'allenatore (le regole stanno in `common/coach.ts`). `catalog.ts`: `loadCatalog()` (import dinamico di `common/catalog.json`), `entryName`. `medalinfo.ts`, `fmt.ts` (pesi/date nell'unità e nella lingua scelte).
- `fmt.ts`, `wkSeconds(w, now)`: la durata di un allenamento (pause comprese) passa sempre da qui, cioe' da `workoutSeconds` di common; `actions.ts`: `setPaused`, `editWorkoutTimes`, `endWorkout` (chiude la pausa aperta).
- `fmt.ts`, `unitOf(ex)`/`fmtFor(() => ex)` (1.17): `W`, `toUnit`, `fromUnit` e `setLine` con l'unita' del macchinario (`ex.unit`, altrimenti la generale); chi mostra il peso di un macchinario le prende da qui. `wakelock.ts`: `keepAwake(on)`, schermo acceso con la Screen Wake Lock API (ripresa alla visibilita'; l'impostazione si nasconde dove manca). `sound.ts`/`timer.svelte.ts` seguono `checkVolume`, `recordVolume`, `timerVolume`.
- `statistics.svelte.ts`: `getDigests()`, i riassunti degli allenamenti conclusi (`@common/statistics.ts`) ricalcolati una volta per modifica del modello; le pagine Me, Statistiche e Calendario li aggregano.
- `i18n.ts`: `t`, `tn`, `pick` (dati con `it`/`en`/`es`, senza spagnolo vale l'inglese), `lang` (`it`/`en`/`es`), `locale`, `applyLang`; traduzioni in `en.json` e `es.json`.
- `router.svelte.ts`: `route`, `go`, `back` (percorsi a hash `#/...`).
- `social.svelte.ts` (amici, lega, classifiche, feed con mi piace e commenti, notifiche, link di condivisione via `/api/friends`, `/api/league`, `/api/feed`, `/api/notifications`, `/api/shares`, `/api/c/<token>`; il feed resta in `F` per ritrovarlo tornando indietro), `push.ts` (Web Push: fine del recupero e, se accesi, gli avvisi degli amici; una sola iscrizione, e il service worker distingue i due avvisi con «/recupero» e «/social» nella cache `peak-pref`), `timer.svelte.ts` (recupero), `install.svelte.ts` (installazione PWA), `toast.svelte.ts`, `fx.ts` (animazioni, coriandoli, `celebrated` con i report gia' visti), `share-image.ts` (una scheda con titolo, numeri grandi, elenco e un disegno facoltativo diventa un PNG con canvas 2D, sfondo chiaro, scuro o trasparente; `shareCard` usa `navigator.share` con un file o, dove non c'e', scarica; niente viene caricato; lo usano report del mese, riepilogo dell'anno, riepilogo e dettaglio dell'allenamento; le schede dell'allenamento le prepara `workout-view.ts`), `sound.ts`.

## Invariants
- Si scrive solo con `put()`/`remove()`; ogni lettura passa da `getModel()`, che ricalcola tutto a ogni modifica (`S.ver`).
- Il campo `m` di un documento cresce a ogni modifica; in conflitto vince la versione più recente e il server rimanda la propria (`rejected`).
- Una sola sincronizzazione alla volta (`running`); un documento toccato durante il push resta sporco.
- `sync.ts` manda `FORMAT` (common/docs.ts, 3: il web conosce tutti i campi): un campo assente e' il valore di base e il server lo cancella. Quindi ogni scrittura parte dal documento esistente (`{ ...d, ...patch }`) e non lo ricostruisce a mano: `saveExercise` tiene `measure`, l'editor delle schede (`TemplateEditor`) parte dalla riga com'era e cambia solo serie, ripetizioni e peso (se cambiano cadono le `rows`, restano recupero, nota, superset), `startWorkout` copia il piano con `withNewRowIds`.
- Foto dei progressi: il documento locale tiene sempre `photo`; `forWire` lo toglie al push se la foto non e' sull'account e `keepLocalPhoto` lo rimette quando la stessa voce torna da una pull (`common/measurements.ts`, fixture `measurements.json`). Con `photosOnAccount` acceso le foto locali salgono al giro dopo e le voci vengono rimandate con `photo`; spento, `removePhotosFromAccount` (dopo conferma) toglie `photo` dai documenti e tiene le copie locali. Il server rifiuta con 409 oltre 500 foto: `S.photosFull` lo mostra e il caricamento si riprova.
- Nessuna scrittura rimanda i documenti da sola: l'aggiornamento non cambia nessuna riga locale ne' `dirty`.
- Ogni documento rispetta lo schema di `@common/docs.ts` (`upgradeDoc`, `split`).
- Ogni chiave passata a `t()` esiste in `en.json` e `es.json` (`scripts/check-i18n.mjs` segnala anche le voci inutilizzate).
- In `DEV` con utente `dev` la sincronizzazione è simulata e si carica un seme di dati.

## Side Effects
- Rete: `/api/me`, `/api/sync`, `/api/photos/<sha>`, `/api/friends*`, `/api/league`, `/api/leaderboard/*`, `/api/invites*`, sottoscrizioni push.
- Disco del browser: IndexedDB, `localStorage` (`peak.sub`, `peak-lang`, chiavi di seme dev).
- `boot()` reindirizza a `/auth/login` senza sessione; `applyLang` ricarica la pagina.
- Timer (`setInterval` di sync ogni 60 s, recupero), notifiche, audio.

## Verification
- Run: `npm --prefix web run check`
- Run: `cd web && node scripts/check-i18n.mjs`
- La logica condivisa è testata in `common/` (vedi il repo root).
