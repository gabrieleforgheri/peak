# components

## Overview
Componenti Svelte 5 riusabili dell'app Peak: fogli modali, selettori, grafici e figure. Non tengono stato proprio dell'app: leggono il modello da `../lib/store.svelte.ts` e scrivono tramite `../lib/actions.ts`, oppure ricevono tutto dalle proprietà (`$props()`) e avvisano con callback (`onclose`, `onstart`, ...).

## Interface
- Fogli: `Sheet.svelte` (base: `title`, `onclose`, `children`, `action`; blocca lo scroll del body, chiude con Esc), `AddSetSheet`, `BodyWeightSheet`, `MeasureSheet` (aggiungi/modifica una voce delle misure), `EditMaxSheet`, `MuscleDetailSheet`.
- Editor: `ExerciseEditor`, `TemplateEditor` (il giorno: una riga per serie con `PlanTable`, che ne e' la tabella; recupero, nota, superset, sostituisci e riordina; chiede prima di uscire con modifiche non salvate), `ProgramEditor`.
- Allenamento in corso (pagina `Session`): `SessionHeader` (testata fissa; toccando la durata si apre `DurationSheet`: pausa, ripresa, inizio e durata a mano, 1.14), `ExerciseTable` (la card: foglio con «Scorso» (`PrevPager`) o tabella delle serie, secondo `entry.mode`; «Note» e «Recupero» si aprono dal menu dell'esercizio in `Session` con `tool`; ospita i fogli `SetTypeSheet`, `RpeSheet`, `RestSheet`, `NoteSheet` e, per i dettagli di una riga, `AddSetSheet` con `onsave`), `NumField` (numero scritto nella riga: tastiera decimale, virgola e punto, tutto selezionato al tocco, registra uscendo dal campo), `RestBar`, `SupersetSheet`, `ReorderSheet`. `ExercisePicker` con `onpickmany` e' la scelta multipla.
- `WarmupSheet` (1.10, «Aggiungi riscaldamento» dal menu dell'esercizio): peso di arrivo, passi modificabili che si ricordano nell'impostazione `warmupSteps`, anteprima e «Inserisci» (`insertWarmup` di `live.ts`: righe `warmup` in cima alla tabella).
- `PlateKey` (1.11): il tasto «Dischi» fisso sopra la tastiera (visualViewport) mentre un campo peso ha il fuoco, solo dove il calcolatore dischi c'e'; apre `PlateSheet` (disegno `PlateBar`, sbarre e dischi da accendere e spegnere, peso montabile piu' vicino con «Usa»). `PlateChips`: i dischi disponibili, anche su misura; lo usano anche le impostazioni.
- `WorkoutSettings` (1.17): le impostazioni dell'allenamento, un solo componente per la pagina Impostazioni e per il foglio che si apre dall'ingranaggio della testata di `Session`. Il kg/lb del singolo macchinario si sceglie dal menu dell'esercizio (`setExerciseUnit`).
- `ActiveBar` (1.18, allenamento ridotto a icona): barra fissa su ogni pagina tranne la sessione dell'allenamento in corso, con nome, tempo (`wkSeconds`) e recupero; sta sopra le schede (o in fondo dove non ci sono, o accanto al binario a schermo largo). Lascia la sua altezza alla pagina con `--bar` (`.app.has-bar` in `app.css`: padding di `.screen`, `.fab` e `.toast`), cosi' non copre niente. In `Session` la freccia della testata (una chevron in basso se l'allenamento e' in corso) riduce a icona.
- Selettori: `CatalogPicker`, `ExercisePicker`, `FocusPicker`, `GoalPicker`, `IconPicker`, `Stepper`.
- Pagina dell'esercizio (fase 2), una per scheda: `ExSummary` (Riepilogo: compone `ExProgress` = grafico con pillole delle metriche e intervallo, su `ExerciseChart`, che disegna un punto per allenamento nel tempo e si scorre con tocco o frecce; `ExRecords` = record personali e peso per ripetizioni, ogni riga apre l'allenamento; `ExStrength` = livello di forza; `ExMaxes` = storico dei massimali, eliminabili, e linea a un braccio), `ExHistory` (Storico: una card per allenamento, a blocchi di 20), `ExHowTo` (Come si fa: la GIF dell'esercizio con «© Gym visual» se il server ce l'ha, passaggi, figura con principale e secondari, note fissate modificabili). Il calcolo sta in `common/exercise-stats.ts`; qui solo disegno.
- Grafici e figure: `Heatmap`, `LineChart`, `WeekBars` (valori e formato dalle proprieta'), `MultiLineChart`, `Radar`, `BodyMap`, `Sparkline`, `MonthGrid` (questi cinque sono puri: proprieta' in, nessun accesso allo store, alternativa testuale con `label`/`summary`; riusabili per il report e il confronto con gli amici; colori dalle variabili `--cat-1..16`, `--band` di `app.css`), `Podium`, `MuscleFigure` (con `split` il primo muscolo e' il principale, gli altri tenui), `PlateBar`, `SummitHero`, `MonthGroups`, `ProgressPhotos` (galleria, vista singola, confronto, sostituisci, elimina, condividi), `Medal`, `CardBackground`, `SetsBar` (serie contro la fascia consigliata, puro), `MonthBars` (una barra per mese, la scelta si tocca; puro).
- Report e immagini: `ReportNotice` (l'avviso «Il report del mese e' pronto» / «Il tuo anno e' pronto» in `Workouts`, si chiude con la X o aprendo il report; il «gia' visto» e' `fx.celebrated.reports`, solo su questo dispositivo), `WorkoutPhotos` (fino a 3 foto di un allenamento, scatto o libreria come le foto dei macchinari; senza `onchange` solo da guardare), `ShareImageSheet` (anteprima della scheda con sfondo chiaro, scuro o trasparente e pulsante Condividi, sopra `lib/share-image.ts`).
- Allenatore automatico: `CoachCard` (ingresso in Esplora e Allenamento), `CoachPreview` (anteprima di una scheda generata).
- Icone e miniature: `Icon` (nome -> glifo), `Glyph`, `TemplateIcon`, `Thumb`, `FigThumb`; `solid-icons.ts` (set di icone); licenze in `Icon.LICENSE.txt` e `solid-icons.LICENSE.txt`.
- Altro: `Ideas` (le quattro idee animate: aprono il primo avvio), `Tour` (giro sulle schermate vere dopo il primo avvio, ancorato agli attributi `data-tour`), `InstallBanner`, `FriendsList`. Amici (fase 9): `FeedCard` (un allenamento nel feed), `Comments` e `CommentsSheet` (commenti di un allenamento), `ShareLinkSheet` (crea, mostra una volta e revoca i link a una scheda o a un giorno, dal menu di `Workouts`), `WelcomeLetter` (lettera di benvenuto in Amici, 11.7: si chiude con `welcomeLetterClosed`, pulsante per aggiungere l'autore). Primo avvio (fase 11): `ProfilePage` (una pagina del profilo dentro uno schermo `.ob`), `Wheel` (ruota verticale a scatti), `Ruler` (righello orizzontale).
- Le pagine che li montano sono in [../pages](../pages/README.md); logica e stato in [../lib](../lib/README.md).

## Invariants
- Ogni testo visibile passa da `t()`/`tn()` (`../lib/i18n.ts`) con chiave italiana e voce in `en.json` e `es.json`; `scripts/check-i18n.mjs` lo verifica.
- La logica di dominio (record, medaglie, anatomia, formati) viene da `@common/*`, non è riscritta qui.
- Le proprietà dei fogli sono lette una volta all'apertura (il warning `state_referenced_locally` è disattivato in `svelte.config.js`).
- Niente emoji nell'interfaccia: solo SVG (`Icon`, `Glyph`).

## Side Effects
- `Sheet` modifica `document.body.style.overflow` finché è aperto e lo ripristina alla chiusura.
- Gli editor e i fogli di inserimento scrivono dati chiamando le funzioni di `../lib/actions.ts` (quindi IndexedDB e coda di sincronizzazione).
- `Tour`, `Heatmap` e altri usano animazioni da `../lib/fx.ts` e suoni da `../lib/sound.ts`.

## Verification
- Run: `npm --prefix web run check`
- Run: `cd web && node scripts/check-i18n.mjs`
