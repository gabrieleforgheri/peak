// Request limit in memory: at most `max` hits per key (user, address) in `windowMs`.
// ponytail: one map per process, reset at every restart; with blue and green each version counts its own. A table if that is not enough.

export function createLimiter(max: number, windowMs: number) {
  const hits = new Map<string, number[]>()
  /** `true` if the request passes (and counts it). */
  return (key: string, now = Date.now()): boolean => {
    const recent = (hits.get(key) ?? []).filter((t) => t > now - windowMs)
    if (recent.length >= max) { hits.set(key, recent); return false }
    recent.push(now)
    hits.set(key, recent)
    // old keys do not pile up: clean up every now and then
    if (hits.size > 5000) for (const [k, v] of hits) if (!v.some((t) => t > now - windowMs)) hits.delete(k)
    return true
  }
}
