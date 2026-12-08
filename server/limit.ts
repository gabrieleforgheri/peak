// Limite di richieste in memoria: al massimo `max` colpi per chiave (utente, indirizzo) in `windowMs`.
// ponytail: un solo processo, quindi basta una mappa; si azzera a ogni riavvio. Una tabella se i processi diventano due.

export function createLimiter(max: number, windowMs: number) {
  const hits = new Map<string, number[]>()
  /** `true` se la richiesta passa (e la conta). */
  return (key: string, now = Date.now()): boolean => {
    const recent = (hits.get(key) ?? []).filter((t) => t > now - windowMs)
    if (recent.length >= max) { hits.set(key, recent); return false }
    recent.push(now)
    hits.set(key, recent)
    // le chiavi vecchie non si accumulano: ogni tanto si fa pulizia
    if (hits.size > 5000) for (const [k, v] of hits) if (!v.some((t) => t > now - windowMs)) hits.delete(k)
    return true
  }
}
