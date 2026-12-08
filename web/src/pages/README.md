# pages

## Overview
Le schermate di Peak, una per percorso a hash. `../App.svelte` sceglie quale montare da `route.parts` (`../lib/router.svelte.ts`); le pagine compongono i componenti di [../components](../components/README.md) e leggono/scrivono tramite [../lib](../lib/README.md).

## Interface
Percorso -> pagina:
- `#/home` -> `Home`; `#/invito/<codice>` -> `Invite` (prop `code`).
- `#/macchinari` -> `Maxes`; `#/macchinari/<id>` -> `ExerciseDetail` (tre schede: Riepilogo, Storico, Come si fa; i corpi sono i componenti `Ex*`).
- `#/allenamento` -> `Workouts`; `/<id>` -> `Session`; `/<id>/riepilogo` -> `Summary`.
- `#/allenamento/allenatore` -> `Coach` (settimana e blocco, scarico, cambio degli esercizi secondari, esclusi); `/domande` e `/domande/rifai` -> `CoachQuestions` (domande e anteprima, `rifai` parte dalle risposte salvate); `/report` -> `CoachReport`.
- `#/me` -> `Me`; `#/me/statistiche` -> `Statistics`; `#/me/calendario` -> `Calendar`; il pulsante Esercizi apre `#/macchinari`; `#/me/misure` -> `Measurements` (misure, media settimanale del peso, storico, foto dei progressi); `#/amici` -> `Friends`; `#/amici/<id>` -> `FriendProfile`.
- `#/impostazioni` -> `Settings`; `#/impostazioni/archivio` -> `Archived`.
- `FirstRun` (account vuoto, prop `onstart`), non legata a un percorso.

## Invariants
- Le pagine non toccano IndexedDB né `fetch('/api/sync')`: scrivono solo con `../lib/actions.ts`.
- Testi sempre con `t()`/`tn()`; nessuna emoji.
- Il remount avviene a ogni cambio di percorso (`{#key route.parts.join('/')}` in `App.svelte`).

## Side Effects
- `Session` (allenamento in corso o concluso, aperto per correggerlo) e' una testata fissa (`SessionHeader`) e una `ExerciseTable` per esercizio: tabella SERIE / PRECEDENTE / KG / RIP / (RPE) / spunta con numeri scritti nella riga, spunta istantanea e locale, recupero in barra fissa (`RestBar`). Decide cosa fare dopo una spunta (suoni, record, recupero se `restStarts`, scorrimento nei superset con `supersetScroll`); le scritture stanno in `lib/live.ts`. Un allenamento concluso mostra solo le serie fatte, senza timer ne' cronometri. Il consiglio di carico (`suggestionFor`, range della riga della *scheda*) e' il grigio delle righe spuntabili; `Session` avvia anche Web Push; `Summary` e `Me` usano coriandoli e animazioni (`fx.ts`).
- `Friends`, `FriendProfile`, `Invite` chiamano le API sociali del server in `server/`.
- `Settings` può cambiare lingua (ricarica la pagina), esportare/importare dati e cancellare tutto (`eraseAll`).

## Verification
- Run: `npm --prefix web run check`
- Run: `cd web && node scripts/check-i18n.mjs`
