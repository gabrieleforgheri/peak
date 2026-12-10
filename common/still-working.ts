// «Stai ancora allenandoti?»: un allenamento in corso senza novità da 3 ore chiede conferma (notifica sull'iPhone, avviso all'apertura
// su iPhone e web). «Novità» = l'ultima serie (o l'inizio, se non ce n'è); dire «sì» sposta la domanda di altre 3 ore.
// Gemello di Peak/Model/StillWorking.swift, fixture fixtures/still-working.json.

export const STILL_WORKING_MS = 3 * 3_600_000

/** Quando chiedere: 3 ore dopo l'ultima novità, ma mai prima della fine del rinvio (0 = nessun rinvio). */
export const stillWorkingAt = (lastActivityMs: number, snoozedUntilMs = 0): number => Math.max(lastActivityMs + STILL_WORKING_MS, snoozedUntilMs)

export const stillWorkingDue = (nowMs: number, lastActivityMs: number, snoozedUntilMs = 0): boolean => nowMs >= stillWorkingAt(lastActivityMs, snoozedUntilMs)
