# pages

## Overview
Le schermate di Peak, una per percorso a hash. `../App.svelte` sceglie quale montare da `route.parts` (`../lib/router.svelte.ts`); le pagine compongono i componenti di [../components](../components/README.md) e leggono/scrivono tramite [../lib](../lib/README.md).

## Interface
Percorso -> pagina:
- `#/home` -> `Home`; `#/invito/<codice>` -> `Invite` (prop `code`); `#/scheda/<token>` -> `SharedPlan` (9.7: il piano di un link, senza pesi ne' note, e «Aggiungi alle mie schede»; il server porta qui `/scheda/<token>`, anche dopo il login).
- `#/macchinari` -> `Maxes`; `#/macchinari/<id>` -> `ExerciseDetail` (tre schede: Riepilogo, Storico, Come si fa; i corpi sono i componenti `Ex*`).
- `#/allenamento` -> `Workouts`; `/<id>` -> `Session`; `/<id>/salva` -> `SaveWorkout` (7.1: nome, descrizione, inizio e durata con `editTimes`, fino a 3 foto, chi lo vede con la domanda una tantum su `defaultVisibility`, e 6.8 «Aggiornare il giorno?» se `templateChanges` trova differenze, di base «Tieni l'originale»; un allenamento in corso si chiude solo qui, con «Salva»; per uno concluso e' «Modifica i dettagli»); `/<id>/riepilogo` -> `Summary` (7.2: «Il tuo N° allenamento» e schede da scorrere: record, ultimi 7 giorni, muscoli, esercizi, peso sollevato paragonato a un oggetto; ognuna si condivide con `ShareImageSheet`); `/<id>/dettaglio` -> `WorkoutDetail` (4.4: da leggere, con muscoli in percentuale e medaglia sulle serie record; menu 4.3: ripeti, modifica serie, modifica i dettagli, salva come giorno, condividi come immagine, elimina). Me, Calendario, report del mese e storico dell'esercizio aprono il dettaglio; il Calendario apre anche un giorno vuoto fino a oggi (4.2, `startPastWorkout`: un'ora a mezzogiorno, poi si corregge dalla sessione).
- `#/allenamento/allenatore` -> `Coach` (settimana e blocco, scarico, cambio degli esercizi secondari, esclusi); `/domande` e `/domande/rifai` -> `CoachQuestions` (domande e anteprima, `rifai` parte dalle risposte salvate); `/report` -> `CoachReport`.
- `#/me` -> `Me`; `#/me/statistiche` -> `Statistics` (con le voci «Report del mese» e, dove c'e', «Il tuo anno»); `#/me/statistiche/mese[/AAAA-MM]` -> `MonthReport` (barre degli ultimi 12 mesi a scelta, quattro riquadri con la differenza dal mese prima, record, calendario del mese, radar contro il mese prima, serie per muscolo, esercizi principali, condividi come immagine); `#/me/statistiche/anno/AAAA` -> `YearReview` (schede a tutto schermo: tocco a sinistra e a destra, trascinamento, frecce, Esc, ognuna salvabile come immagine; solo con le regole di `yearReportAvailable`, altrimenti uno stato vuoto); `#/me/calendario` -> `Calendar`; il pulsante Esercizi apre `#/macchinari`; `#/me/misure` -> `Measurements` (misure, media settimanale del peso, storico, foto dei progressi); `#/amici` -> `Friends` (9.1: «Attivita'», gli allenamenti visibili degli amici a pagine, con mi piace e commenti; «Lega» com'era); `#/amici/notifiche` -> `Notifications` (mi piace e commenti raggruppati per allenamento, «Segna come lette», avvisi sul telefono); `#/amici/classifiche` -> `Leaderboards` (9.6, gli esercizi in classifica per periodo); `#/amici/<id>` -> `FriendProfile` (9.4: numeri e grafico a 12 settimane, confronta, silenzia, allenamenti per mese); `#/amici/<id>/allenamenti/<uuid>` -> `FriendWorkout` (9.3: dettaglio, «Salva come scheda», mi piace e commenti); `#/amici/<id>/confronto` -> `Compare` (9.5: totali, radar, esercizi in comune con la differenza, periodo a scelta). I nomi degli esercizi del catalogo si mostrano nella lingua di chi legge.
- `#/impostazioni` -> `Settings` (la categoria «Versioni» mostra `Rilascio`, solo se `GET /api/rilascio` risponde 200); `#/impostazioni/archivio` -> `Archived`.
- `FirstRun` (account vuoto, prop `onstart`), non legata a un percorso.

## Invariants
- Le pagine non toccano IndexedDB né `fetch('/api/sync')`: scrivono solo con `../lib/actions.ts`.
- Testi sempre con `t()`/`tn()`; nessuna emoji.
- Primo avvio (`Onboarding`, fuori dai percorsi: lo monta `App.svelte` per un account vuoto): benvenuto, tre pagine di presentazione, unita', sesso, anno, altezza, peso (`ProfilePage`, ognuna si salta), «Come ci hai conosciuto?», poi «Costruisco da solo» (giorni, gruppi, macchinari, scheda) o «Voglio essere guidato» (`CoachQuestions` con `onback`/`ondone`), «Trova amici» (link d'invito), «Sei pronto». `#/me/profilo` -> `ProfileSetup` (11.8: le stesse pagine per i dati che mancano; ci porta il riquadro «Profilo completo al N %» in `Me`). `Rilascio` mostra anche i conteggi di «Come ci hai conosciuto?».
- Il remount avviene a ogni cambio di percorso (`{#key route.parts.join('/')}` in `App.svelte`).

## Side Effects
- `Session` (allenamento in corso o concluso, aperto per correggerlo) e' una testata fissa (`SessionHeader`) e una `ExerciseTable` per esercizio: tabella SERIE / PRECEDENTE / KG / RIP / (RPE) / spunta con numeri scritti nella riga, spunta istantanea e locale, recupero in barra fissa (`RestBar`). Decide cosa fare dopo una spunta (suoni, record, recupero se `restStarts`, scorrimento nei superset con `supersetScroll`); le scritture stanno in `lib/live.ts`. Un allenamento concluso mostra solo le serie fatte, senza timer ne' cronometri. Il consiglio di carico (`suggestionFor`, range della riga della *scheda*) e' il grigio delle righe spuntabili; `Session` avvia anche Web Push; `Summary` e `Me` usano coriandoli e animazioni (`fx.ts`).
- `Friends`, `FriendProfile`, `Invite` chiamano le API sociali del server in `server/`.
- `Settings` può cambiare lingua (ricarica la pagina), esportare/importare dati e cancellare tutto (`eraseAll`).

## Verification
- Run: `npm --prefix web run check`
- Run: `cd web && node scripts/check-i18n.mjs`
