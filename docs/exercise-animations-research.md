# Animazioni degli esercizi: ricerca delle fonti con licenza libera

Ricerca del 9 dicembre 2026, solo lettura (nessun file di terze parti è entrato nel repo). Scopo: capire se esiste un catalogo di animazioni o immagini degli esercizi che Peak può includere senza chiedere permessi a Hevy. Il catalogo di Peak ha 326 voci (`common/catalog.json`).

## Esito in breve

**Nessuna fonte trovata è insieme animata, libera da vincoli e con una copertura vicina alle 326 voci.** Le animazioni di Hevy sono di Hevy e non si possono riusare. Quello che esiste in libero sono immagini ferme, poche o con origine incerta.

## Fonti guardate

| Fonte | Cosa offre | Licenza | Verdetto |
|---|---|---|---|
| wger (wger.de, API pubblica) | 402 immagini in tutto (PNG/JPG, ferme), per esercizio | CC-BY-SA 3.0 o 4.0 per immagine, con autore da citare (letto dall'API `exerciseimage` e `license`) | Utilizzabile con attribuzione per ogni immagine e obbligo di condividere allo stesso modo le immagini modificate. Copertura bassa (402 immagini per un catalogo di 326 voci: molte voci resterebbero scoperte) e niente animazioni. |
| free-exercise-db (yuhonas) | Oltre 800 esercizi in JSON e le loro foto (JPG) | Unlicense per il JSON. Per le immagini il maintainer scrive (issue 2) che non sa da dove vengano né se siano libere da diritti, «a proprio rischio» | **Da non usare**: provenienza delle immagini sconosciuta. Il progetto da cui deriva (`wrkout/exercises.json`) ha un'issue (305) secondo cui le immagini non sono libere. |
| exercises-dataset (hasaneyldrm) | 1.324 esercizi con GIF animate | Dati MIT, ma GIF e miniature sono di proprietà di «Gym visual» e ridistribuite con suo permesso (NOTICE del repo); clonare il repo non dà una licenza | Le animazioni ci sono ma serve una licenza di Gym visual. Non l'ho contattato. |
| RepDB (piano gratuito) | Illustrazioni WebP 512 px | Uso gratuito anche commerciale con attribuzione, secondo il risultato di ricerca (non ho letto i termini originali) | Illustrazioni ferme, non animate. Termini da verificare sul sito prima di qualsiasi uso. |
| Workoutlabs | Illustrazioni a pagamento | Licenza commerciale, con divieto di ripubblicare le singole illustrazioni | Non è una fonte libera. |
| Mirror Kaggle «Fitness Exercises with Animations» | GIF | Nessuna licenza chiara, i link originali non funzionano più | Da escludere. |

Cosa non ho verificato: i termini originali di RepDB, il contenuto dei file SOURCES di wger per le immagini prese da Wikipedia, e la qualità visiva delle immagini di wger (non le ho scaricate).

## Strade possibili

1. **Chiedere una licenza a Gym visual** (o a un fornitore simile) per le GIF: copertura alta (oltre 1.300), costo e condizioni da conoscere. Decisione tua.
2. **Fare le nostre**: due pose in SVG, in stile Peak, con dissolvenza fra una e l'altra, per i 30-40 esercizi più usati. Tutto nostro, leggero, senza obblighi di licenza. La figura anatomica di Peak (muscoli evidenziati) c'è già; mancano le figure in movimento. Lavoro lungo.
3. **Immagini wger come ripiego** per le voci che coprono, con attribuzione e un'indicazione dell'autore su ogni scheda. Poche e ferme: non è quello che ti piace di Hevy.
4. **Per ora niente**: restano le figure anatomiche fisse.

La mia proposta: provare la strada 1 (una mail per sapere condizioni e prezzo) e, in parallelo, un prototipo della strada 2 su cinque esercizi base (panca, squat, stacco, trazioni, military press) per vedere se il risultato convince.
