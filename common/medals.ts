// Le medaglie: nove traguardi, ognuno con tre livelli (bronzo, argento, oro). Si ricavano dai numeri che l'app ha già,
// niente da salvare: se cancelli un allenamento, la medaglia si ricalcola. Soglie alzate il 10 dicembre 2026 (erano troppo facili):
// l'oro è per chi si allena da un anno. Fixture: fixtures/medals.json (gemella Swift: Peak/Model/Medals.swift).

export type MedalId = 'sessions' | 'records' | 'streak' | 'volume' | 'strength' | 'variety' | 'friends' | 'sets' | 'heaviest'
export interface MedalInput {
  /** Allenamenti conclusi. */
  sessions: number
  /** Massimali battuti (manuali e da allenamento). */
  records: number
  /** Settimane di fila con almeno un allenamento. */
  streak: number
  /** Volume totale sollevato, in kg. */
  volumeKg: number
  /** Il miglior 1RM stimato fra tutti i macchinari, in kg. */
  bestOneRm: number
  /** Macchinari con almeno una serie o un massimale. */
  machines: number
  friends: number
  /** Serie di lavoro fatte (il riscaldamento non conta). */
  sets: number
  /** Il volume dell'allenamento più pesante, in kg. */
  heaviestKg: number
}
export interface Medal {
  id: MedalId
  value: number
  /** Soglie di bronzo, argento, oro. */
  tiers: [number, number, number]
  /** 0 = ancora niente, 1 bronzo, 2 argento, 3 oro. */
  tier: 0 | 1 | 2 | 3
  /** Quanto manca al prossimo livello, da 0 a 1 (1 = oro già preso). */
  progress: number
  next: number | null
}

const DEFS: { id: MedalId; key: keyof MedalInput; tiers: [number, number, number] }[] = [
  { id: 'sessions', key: 'sessions', tiers: [10, 100, 365] },
  { id: 'records', key: 'records', tiers: [10, 100, 500] },
  { id: 'streak', key: 'streak', tiers: [4, 12, 52] },
  { id: 'volume', key: 'volumeKg', tiers: [10_000, 100_000, 1_000_000] },
  { id: 'strength', key: 'bestOneRm', tiers: [80, 140, 200] },
  { id: 'variety', key: 'machines', tiers: [10, 30, 60] },
  { id: 'friends', key: 'friends', tiers: [3, 10, 25] },
  { id: 'sets', key: 'sets', tiers: [100, 1_000, 10_000] },
  { id: 'heaviest', key: 'heaviestKg', tiers: [5_000, 10_000, 20_000] },
]

export function medals(input: MedalInput): Medal[] {
  return DEFS.map(({ id, key, tiers }) => {
    const value = input[key]
    const tier = (tiers.filter((t) => value >= t).length) as Medal['tier']
    const list: readonly number[] = tiers
    const next = tier < 3 ? list[tier]! : null
    const base = tier === 0 ? 0 : list[tier - 1]!
    const progress = next === null ? 1 : Math.max(0, Math.min(1, (value - base) / (next - base)))
    return { id, value, tiers, tier, progress, next }
  })
}

/** Quante medaglie (livelli) hai preso sul massimo possibile. */
export const medalTotals = (list: Medal[]): { earned: number; total: number } =>
  ({ earned: list.reduce((n, m) => n + m.tier, 0), total: list.length * 3 })

/**
 * Quando ogni livello già preso è scattato la prima volta: scorre gli istanti `times` (ms, in ordine qualsiasi) e li chiede a `at`
 * (le medaglie com'erano allora), fermandosi quando ha trovato tutto. Per i livelli non ancora presi (`current`) o non trovati: null.
 * Vale il primo istante in cui il livello c'era, anche se poi è stato perso (la serie settimanale può interrompersi).
 */
export function tierDates(times: number[], at: (ms: number) => Medal[], current: Medal[]): Record<MedalId, (number | null)[]> {
  const out = Object.fromEntries(current.map((m) => [m.id, [null, null, null] as (number | null)[]])) as Record<MedalId, (number | null)[]>
  let left = current.reduce((n, m) => n + m.tier, 0)
  for (const ms of [...new Set(times)].sort((a, b) => a - b)) {
    if (left === 0) break
    for (const m of at(ms)) {
      const slot = out[m.id]
      const cap = current.find((c) => c.id === m.id)!.tier
      for (let i = 0; i < Math.min(m.tier, cap); i++) if (slot[i] === null) { slot[i] = ms; left-- }
    }
  }
  return out
}
