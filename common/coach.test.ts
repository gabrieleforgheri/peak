// Il fuso va fissato prima di qualsiasi Date: giorni e settimane sono locali (vedi statistics.ts) e i vettori sono scritti per Roma.
process.env.TZ = 'Europe/Rome'

import assert from 'node:assert/strict'
import { readFileSync, writeFileSync } from 'node:fs'
import { test } from 'node:test'
import {
  equipmentAllows, generateProgram, isCompoundMovement, MAX_WEEKLY_SETS, movementOf, splitFor, TARGET_SETS,
  type CoachAnswers, type DayKind, type GeneratedProgram,
  alternatives, type AlternativesContext,
  loadStatus, type LoadStatus,
  coachReport,
  BLOCK_WEEKS, coachBlock, coachWeek, deloadPlan, deloadWeek, deloadWeight, rotate,
  COACH_DAY_OPTIONS, COACH_FOCUS_GROUPS, COACH_MINUTE_OPTIONS, COACH_PLACES, focusGroupOf, placeOf, RECOMMENDED_DAYS, RECOMMENDED_MINUTES,
} from './coach.ts'
import type { CatalogEntry } from './catalog.ts'
import { EQUIPMENT, type Equipment } from './docs.ts'
import type { TemplateItem } from './docs.ts'
import type { Muscle } from './muscle-info.ts'
import {
  estimateMinutes, isTimed, PROGRAM_GOALS, PROGRAM_LEVELS, type ProgramDay, type ProgramItem, type ProgramLevel,
} from './programs.ts'
import { setsByMuscle } from './stats.ts'
import { digestWorkout, type StatsWorkoutIn } from './statistics.ts'

const CATALOG = JSON.parse(readFileSync(new URL('./catalog.json', import.meta.url), 'utf8')) as CatalogEntry[]
const byId = new Map(CATALOG.map((e) => [e.id, e]))
const entry = (id: string): CatalogEntry => byId.get(id)!
const FIXTURE = new URL('./fixtures/coach.json', import.meta.url)

const GYM: Equipment[] = [...EQUIPMENT]
const answers = (a: Partial<CoachAnswers> = {}): CoachAnswers => ({ level: 'intermediate', goal: 'muscle', equipment: GYM, days: 4, minutes: 60, focus: [], ...a })

// ---- la forma di un programma, in compatto (per la fixture e per leggere i fallimenti) ---------------------------------

interface CompactItem { catalog: string; warmup: number; sets: number; reps?: [number, number]; seconds?: number; rest: number }
const compact = (it: ProgramItem): CompactItem => {
  const work = it.rows.filter((r) => r.type !== 'warmup')
  return {
    catalog: it.catalog, warmup: it.rows.length - work.length, sets: work.length, rest: it.rest!,
    ...(work[0]!.seconds !== undefined ? { seconds: work[0]!.seconds } : { reps: [work[0]!.repsMin, work[0]!.repsMax] as [number, number] }),
  }
}
const expand = (c: CompactItem): ProgramItem => ({
  catalog: c.catalog, rest: c.rest,
  rows: [
    ...Array.from({ length: c.warmup }, () => ({ type: 'warmup' as const, repsMin: 8, repsMax: 8 })),
    ...Array.from({ length: c.sets }, () => (c.seconds !== undefined ? { type: 'normal' as const, repsMin: 0, repsMax: 0, seconds: c.seconds } : { type: 'normal' as const, repsMin: c.reps![0], repsMax: c.reps![1] })),
  ],
})
const compactProgram = (p: GeneratedProgram) => ({
  split: p.split, kinds: p.kinds, daysPerWeek: p.daysPerWeek, name: { it: p.it.name, en: p.en.name, es: p.es.name }, minutes: p.minutes, weeklySets: p.weeklySets,
  days: p.days.map((d) => ({ it: d.it, en: d.en, es: d.es, icon: d.icon, items: d.items.map(compact) })),
})

// ---- fixture ----------------------------------------------------------------------------------------------------------------

interface Fx {
  generate: { name: string; answers: CoachAnswers; owned: string[]; expected: ReturnType<typeof compactProgram> }[]
  alternatives: { name: string; exercise: { id: string; muscles: string[] }; context: AlternativesContext; expected: string[] }[]
  loadStatus: { name: string; history: { weight: number; reps: number }[][]; range?: [number, number]; expected: LoadStatus }[]
  coachWeek: { name: string; coach: { startedAt: string; deload: boolean } | null; now: string; week: number | null; block: number; deload: boolean }[]
  deloadWeight: { weight: number; step: number; expected: number }[]
  deloadPlan: { name: string; plan: TemplateItem[]; steps: Record<string, number | null>; expected: TemplateItem[] }[]
  report: { name: string; weeklyGoal: number; focus: Muscle[]; now: string; expected: unknown }[]
  questions: {
    places: { id: string; equipment: string[] }[]; focusGroups: { id: string; muscles: string[] }[]
    days: number[]; minutes: number[]; recommendedDays: number; recommendedMinutes: number
    placeOf: { equipment: string[]; expected: string | null }[]; focusGroupOf: { focus: string[]; expected: string | null }[]
  }
}

const A = 'A0000000-0000-4000-8000-000000000001', B = 'A0000000-0000-4000-8000-000000000002'
const R = (n: number) => `B0000000-0000-4000-8000-00000000000${n}`

const GENERATE: { name: string; answers: CoachAnswers; owned?: string[]; rotateTo?: number }[] = [
  { name: 'principiante, forma fisica, 3 giorni, solo manubri, 45 minuti', answers: answers({ level: 'beginner', goal: 'fitness', equipment: ['dumbbell'], days: 3, minutes: 45 }) },
  { name: 'intermedio, massa, 4 giorni, palestra completa, 60 minuti, bicipiti da curare', answers: answers({ focus: ['biceps'] }) },
  { name: 'avanzato, forza, 3 giorni, 90 minuti, quadricipiti da curare', answers: answers({ level: 'advanced', goal: 'strength', days: 3, minutes: 90, focus: ['quadriceps'] }) },
  { name: 'principiante, massa, 2 giorni, palestra, 40 minuti', answers: answers({ level: 'beginner', days: 2, minutes: 40 }) },
  { name: 'intermedio, massa, 6 giorni, 75 minuti, con esercizi già tuoi', answers: answers({ days: 6, minutes: 75 }), owned: ['cable-curl-ez', 'squat-smith'] },
  { name: 'principiante, forma fisica, 5 giorni, solo corpo libero, 30 minuti', answers: answers({ level: 'beginner', goal: 'fitness', equipment: [], days: 5, minutes: 30 }) },
  { name: 'avanzato, massa, 7 giorni, 60 minuti, due esercizi esclusi', answers: answers({ level: 'advanced', days: 7, excluded: ['bench-press-barbell', 'squat-barbell'] }) },
  { name: 'intermedio, forza, 1 giorno, 20 minuti', answers: answers({ goal: 'strength', days: 1, minutes: 20 }) },
  { name: 'intermedio, massa, 3 giorni, elastici, 45 minuti, glutei e polpacci da curare', answers: answers({ equipment: ['band'], days: 3, minutes: 45, focus: ['gluteal', 'calves'] }) },
  { name: 'intermedio, massa, 5 giorni, macchine e cavi, 60 minuti, addominali da curare', answers: answers({ equipment: ['machine', 'cable'], days: 5, focus: ['abs'] }) },
  { name: 'cardio all\'inizio: intermedio, massa, 4 giorni, palestra completa, 60 minuti', answers: answers({ cardio: 'start' }) },
  { name: 'cardio alla fine: avanzato, forza, 3 giorni, 45 minuti', answers: answers({ level: 'advanced', goal: 'strength', days: 3, minutes: 45, cardio: 'end' }) },
  { name: 'cardio alla fine, 40 minuti: principiante, massa, 3 giorni, solo manubri (cardio all\'aperto)', answers: answers({ level: 'beginner', equipment: ['dumbbell'], days: 3, minutes: 40, cardio: 'end' }) },
  { name: 'nessun cardio: forma fisica, 60 minuti (spegne quello di base)', answers: answers({ goal: 'fitness', cardio: 'none' }) },
  { name: 'rotazione: la scheda del caso 2 nel secondo blocco', answers: answers({ focus: ['biceps'] }), rotateTo: 1 },
  { name: 'rotazione: la scheda del caso 2 nel terzo blocco', answers: answers({ focus: ['biceps'] }), rotateTo: 2 },
]
const build = (c: (typeof GENERATE)[number]): GeneratedProgram => (c.rotateTo === undefined ? generateProgram(c.answers, CATALOG, c.owned) : rotate(c.rotateTo, c.answers, CATALOG, c.owned))

const ALTERNATIVES: { name: string; exercise: { id: string; muscles: string[] }; context: AlternativesContext }[] = [
  { name: 'panca con bilanciere, tutta la palestra', exercise: { id: 'bench-press-barbell', muscles: ['chest', 'triceps'] }, context: { equipment: GYM } },
  { name: 'panca con bilanciere, solo manubri', exercise: { id: 'bench-press-barbell', muscles: ['chest', 'triceps'] }, context: { equipment: ['dumbbell'] } },
  { name: 'panca con bilanciere, uno escluso, uno già nel giorno, uno tuo', exercise: { id: 'bench-press-barbell', muscles: ['chest', 'triceps'] }, context: { equipment: GYM, excluded: ['bench-press-dumbbell'], inDay: ['chest-press-machine', 'bench-press-barbell'], owned: ['push-up'] } },
  { name: 'esercizio personalizzato (senza id): solo i muscoli', exercise: { id: '', muscles: ['chest', 'triceps'] }, context: { equipment: GYM } },
  { name: 'lat machine: stessa famiglia, poi i composti di schiena', exercise: { id: 'lat-pulldown', muscles: ['upperBack'] }, context: { equipment: GYM } },
  { name: 'leg curl da seduto: solo isolamenti dei femorali', exercise: { id: 'seated-leg-curl', muscles: ['hamstring'] }, context: { equipment: ['machine', 'cable'] } },
  { name: 'senza filtro di attrezzi', exercise: { id: 'dumbbell-curl', muscles: ['biceps'] }, context: {} },
]

const LOAD: { name: string; history: { weight: number; reps: number }[][]; range?: [number, number] }[] = [
  { name: 'nessuna sessione', history: [] },
  { name: 'una sola sessione, anche in cima alle ripetizioni', history: [[{ weight: 60, reps: 12 }, { weight: 60, reps: 12 }]] },
  { name: 'due sessioni, tutte le serie in cima: sale', history: [[{ weight: 60, reps: 10 }], [{ weight: 60, reps: 12 }, { weight: 60, reps: 12 }, { weight: 60, reps: 12 }]] },
  { name: 'due sessioni, una serie sotto la cima: resta', history: [[{ weight: 60, reps: 12 }], [{ weight: 60, reps: 12 }, { weight: 60, reps: 11 }]] },
  { name: 'la serie leggera non conta, conta il carico massimo', history: [[{ weight: 60, reps: 8 }], [{ weight: 40, reps: 12 }, { weight: 60, reps: 12 }, { weight: 60, reps: 12 }]] },
  { name: 'fascia personale 6-8: otto ripetizioni bastano', history: [[{ weight: 100, reps: 6 }], [{ weight: 100, reps: 8 }, { weight: 100, reps: 8 }]], range: [6, 8] },
  { name: 'a corpo libero (peso 0): niente da far salire', history: [[{ weight: 0, reps: 20 }], [{ weight: 0, reps: 25 }]] },
]

const COACH = { startedAt: '2026-01-05T09:00:00Z', deload: true } // un lunedì
const WEEKS: { name: string; coach: { startedAt: string; deload: boolean } | null; now: string }[] = [
  { name: 'la prima settimana', coach: COACH, now: '2026-01-07T12:00:00Z' },
  { name: 'la quinta, ultimo giorno', coach: COACH, now: '2026-02-08T12:00:00Z' },
  { name: 'la sesta (indice 5): scarico', coach: COACH, now: '2026-02-09T12:00:00Z' },
  { name: 'la sesta, ultimo giorno: scarico', coach: COACH, now: '2026-02-15T22:30:00Z' },
  { name: 'la settima: nuovo blocco, niente scarico', coach: COACH, now: '2026-02-16T12:00:00Z' },
  { name: 'la dodicesima: scarico', coach: COACH, now: '2026-03-29T12:00:00Z' },
  { name: 'scarico spento (di base)', coach: { ...COACH, deload: false }, now: '2026-02-11T12:00:00Z' },
  { name: 'senza allenatore', coach: null, now: '2026-02-11T12:00:00Z' },
  { name: 'prima della data di partenza', coach: COACH, now: '2025-12-20T12:00:00Z' },
]

const PLACE_OF: string[][] = [
  ['barbell', 'dumbbell', 'kettlebell', 'machine', 'cable', 'smith', 'plates', 'band', 'cardio', 'other'], // tutto
  ['cardio', 'smith', 'cable', 'machine', 'dumbbell', 'barbell'], // palestra commerciale, in un altro ordine
  ['band', 'plates', 'kettlebell', 'dumbbell', 'barbell'], ['dumbbell', 'kettlebell', 'band'], ['dumbbell'], [],
]
const FOCUS_GROUP_OF: string[][] = [[], ['chest'], ['triceps', 'forearm', 'biceps'], ['quadriceps', 'hamstring', 'gluteal', 'calves'], ['biceps'], ['trapezius', 'deltoids'], ['abs', 'obliques', 'chest']]
const DELOAD_WEIGHT: [number, number][] = [[100, 2.5], [80, 2.5], [60, 5], [32.5, 2.5], [2.5, 5], [1.25, 2.5], [40, 0], [0, 2.5], [22, 1.25]]
const C = 'A0000000-0000-4000-8000-000000000003'
/** null nei passi = esercizio assistito: non si tocca. */
const stepIn = (steps: Record<string, number | null>, id: string): number | null => (id in steps ? steps[id]! : 0)
const DELOAD_PLAN: { name: string; plan: TemplateItem[]; steps: Record<string, number | null> }[] = [{
  name: 'peso della riga, serie previste (riscaldamento compreso), peso mancante, un esercizio senza passo e uno assistito (resta uguale)',
  plan: [
    { exercise: A, sets: 3, repsMin: 8, repsMax: 10, weight: 100, rest: 120, note: 'ok', superset: 1, rows: [
      { id: R(1), type: 'warmup', weight: 60, repsMin: 8, repsMax: 8 }, { id: R(2), type: 'normal', weight: 100, repsMin: 8, repsMax: 10 }, { id: R(3), type: 'normal', weight: null, repsMin: 8, repsMax: 10 },
    ] },
    { exercise: B, sets: 3, repsMin: 10, repsMax: 12, weight: null },
    { exercise: C, sets: 3, repsMin: 8, repsMax: 10, weight: 30 },
  ],
  steps: { [A]: 2.5, [C]: null },
}]

const writeFixture = (): void => {
  const fx: Fx = {
    generate: GENERATE.map((c) => ({ name: c.name, answers: c.rotateTo === undefined ? c.answers : { ...c.answers, block: c.rotateTo }, owned: c.owned ?? [], expected: compactProgram(build(c)) })),
    alternatives: ALTERNATIVES.map((c) => ({ ...c, expected: alternatives(c.exercise, CATALOG, c.context).map((e) => e.id) })),
    loadStatus: LOAD.map((c) => ({ ...c, expected: loadStatus(c.history, c.range) })),
    coachWeek: WEEKS.map((c) => ({ ...c, week: coachWeek(c.coach, Date.parse(c.now)), block: coachBlock(c.coach, Date.parse(c.now)), deload: deloadWeek(c.coach, Date.parse(c.now)) })),
    deloadWeight: DELOAD_WEIGHT.map(([weight, step]) => ({ weight, step, expected: deloadWeight(weight, step) })),
    deloadPlan: DELOAD_PLAN.map((c) => ({ ...c, expected: deloadPlan(c.plan, (id) => stepIn(c.steps, id)) })),
    report: REPORT.map((c) => ({ ...c, expected: coachReport(ds, { weeklyGoal: c.weeklyGoal, focus: c.focus, now: Date.parse(c.now) }) })),
    questions: {
      places: COACH_PLACES.map((p) => ({ id: p.id, equipment: [...p.equipment] })), focusGroups: COACH_FOCUS_GROUPS.map((g) => ({ id: g.id, muscles: [...g.muscles] })),
      days: [...COACH_DAY_OPTIONS], minutes: [...COACH_MINUTE_OPTIONS], recommendedDays: RECOMMENDED_DAYS, recommendedMinutes: RECOMMENDED_MINUTES,
      placeOf: PLACE_OF.map((equipment) => ({ equipment, expected: placeOf(equipment as Equipment[]) })), focusGroupOf: FOCUS_GROUP_OF.map((focus) => ({ focus, expected: focusGroupOf(focus as Muscle[]) })),
    },
  }
  writeFileSync(FIXTURE, JSON.stringify({ _: 'Vettori di prova dell\'allenatore (coach.ts). Generati da coach.test.ts con COACH_FIXTURE_WRITE=1; i programmi sono in forma compatta (righe di riscaldamento da 8 ripetizioni + serie uguali). Il catalogo è catalog.json; il report usa gli allenamenti di statistics.json.', ...fx }, null, 2) + '\n')
}

// il report si prova sugli stessi allenamenti delle statistiche
interface StatsFx { now: string; exercises: Record<string, { muscles: string[]; group: never; measure?: never }>; workouts: { id: string; at: string; seconds: number; sets: { exercise: string; weight: number; reps: number; isWarmup?: boolean }[] }[] }
const sfx: StatsFx = JSON.parse(readFileSync(new URL('./fixtures/statistics.json', import.meta.url), 'utf8'))
const lookup = { musclesOf: (e: string) => sfx.exercises[e]?.muscles ?? [], groupOf: (e: string) => sfx.exercises[e]?.group, measureOf: (e: string) => sfx.exercises[e]?.measure }
const ds = sfx.workouts.map((w): StatsWorkoutIn => ({ id: w.id, date: Date.parse(w.at), seconds: w.seconds, sets: w.sets.map((s) => ({ isWarmup: false, ...s })) })).map((w) => digestWorkout(w, lookup))
const REPORT: { name: string; weeklyGoal: number; focus: Muscle[]; now: string }[] = [
  { name: 'obiettivo scelto 3, nessun muscolo da curare', weeklyGoal: 3, focus: [], now: sfx.now },
  { name: 'obiettivo automatico (0), bicipiti e polpacci da curare', weeklyGoal: 0, focus: ['biceps', 'calves'], now: sfx.now },
  { name: 'una settimana dopo: nessun allenamento negli ultimi 7 giorni', weeklyGoal: 4, focus: [], now: '2026-04-30T08:00:00Z' },
]

if (process.env.COACH_FIXTURE_WRITE) writeFixture()
const fx: Fx = JSON.parse(readFileSync(FIXTURE, 'utf8'))

// ---- invariante di ogni scheda --------------------------------------------------------------------------------------------

function check(p: GeneratedProgram, a: CoachAnswers, tag: string): void {
  const excluded = new Set(a.excluded ?? [])
  assert.ok(p.days.length >= 1, `${tag}: nessun giorno`)
  assert.equal(p.days.length, p.daysPerWeek, tag)
  assert.equal(p.days.length, p.kinds.length, tag)
  assert.ok(p.days.length <= a.days, tag)
  const sets: { muscles: readonly string[]; isWarmup: boolean }[] = []
  p.days.forEach((d: ProgramDay, i) => {
    const dt = `${tag} / ${d.it}`
    assert.ok(d.items.length >= 1 && d.items.length <= 9 + 1, dt)
    const ids = d.items.map((it) => it.catalog)
    assert.equal(new Set(ids).size, ids.length, `${dt}: esercizio doppio`)
    const fams = d.items.map((it) => movementOf(it.catalog))
    assert.equal(new Set(fams).size, fams.length, `${dt}: due esercizi quasi identici (${fams.join(', ')})`)
    for (const it of d.items) {
      const e = entry(it.catalog)
      assert.ok(e, `${dt}: ${it.catalog} non è nel catalogo`)
      assert.ok(equipmentAllows(a.equipment, e), `${dt}: ${it.catalog} (${e.equipment}) non è fra gli attrezzi`)
      assert.ok(!excluded.has(it.catalog), `${dt}: ${it.catalog} è escluso`)
      assert.ok(it.rest !== undefined && it.rest >= 0, dt)
      assert.ok(it.rows.some((r) => r.type !== 'warmup') && it.rows.length <= 12, dt)
      for (const r of it.rows) {
        if (isTimed(e.measure)) assert.ok(r.seconds! > 0 && r.repsMax === 0, `${dt}: ${it.catalog} a tempo`)
        else assert.ok(r.repsMin >= 1 && r.repsMax >= r.repsMin && r.seconds === undefined && !('weight' in r), `${dt}: ${it.catalog} righe`)
      }
      for (const r of it.rows) sets.push({ muscles: e.muscles, isWarmup: r.type === 'warmup' })
    }
    const lead = a.cardio === 'start' && movementOf(d.items[0]!.catalog) === 'cardio' ? d.items[1] ?? d.items[0]! : d.items[0]!
    assert.ok(isCompoundMovement(lead.catalog), `${dt}: il primo esercizio è ${lead.catalog}, non un composto`)
    const min = estimateMinutes(d)
    assert.equal(min, p.minutes[i], dt)
    assert.ok(min <= a.minutes + 5, `${dt}: ${min} minuti su ${a.minutes}`)
  })
  const weekly = setsByMuscle(sets)
  assert.deepEqual(weekly, p.weeklySets, tag)
  for (const [m, n] of Object.entries(weekly)) assert.ok(n <= MAX_WEEKLY_SETS, `${tag}: ${m} ${n} serie a settimana`)
}

// ---- 10.1 ------------------------------------------------------------------------------------------------------------------------

test('coach: la griglia di tutte le risposte dà schede valide (giorni pieni, attrezzi giusti, niente doppioni, tempo, serie al massimo)', () => {
  const sets: Equipment[][] = [GYM, ['dumbbell'], [], ['band'], ['machine', 'cable'], ['barbell', 'dumbbell']]
  const focuses: Muscle[][] = [[], ['chest'], ['gluteal', 'calves'], ['abs', 'biceps', 'deltoids', 'upperBack']]
  let n = 0
  for (const level of PROGRAM_LEVELS) for (const goal of PROGRAM_GOALS) for (let days = 1; days <= 7; days++) {
    sets.forEach((equipment, ei) => [20, 45, 75, 120].forEach((minutes, mi) => {
      const a: CoachAnswers = { level, goal, equipment, days, minutes, focus: focuses[(ei + mi + days) % focuses.length]! }
      const p = generateProgram(a, CATALOG)
      check(p, a, `${level}/${goal}/${days}g/${equipment.join('+') || 'corpo libero'}/${minutes}m/${a.focus.join('+')}`)
      assert.equal(p.days.length, days, 'nessun giorno perso')
      n++
    }))
  }
  assert.equal(n, 3 * 3 * 7 * 6 * 4)
})

test('coach: stesse risposte, stessa scheda; nessun ingresso modificato', () => {
  const a = answers({ focus: ['chest'], excluded: ['bench-press-barbell'] })
  const copy = structuredClone(a)
  assert.deepEqual(generateProgram(a, CATALOG, ['dumbbell-curl']), generateProgram(structuredClone(a), CATALOG, ['dumbbell-curl']))
  assert.deepEqual(a, copy)
})

test('coach: lo schema dei giorni dipende da giorni e livello', () => {
  const k = (days: number, level: ProgramLevel): DayKind[] => splitFor(days, level)
  assert.deepEqual(k(1, 'advanced'), ['full-a'])
  assert.deepEqual(k(2, 'beginner'), ['full-a', 'full-b'])
  assert.deepEqual(k(3, 'beginner'), ['full-a', 'full-b', 'full-c'])
  assert.deepEqual(k(3, 'intermediate'), ['push', 'pull', 'legs'])
  assert.deepEqual(k(4, 'beginner'), ['upper', 'lower', 'upper', 'lower'])
  assert.deepEqual(k(5, 'advanced'), ['push', 'pull', 'legs', 'upper', 'lower'])
  assert.deepEqual(k(6, 'intermediate'), ['push', 'pull', 'legs', 'push', 'pull', 'legs'])
  assert.equal(k(7, 'advanced').length, 7)
  assert.equal(generateProgram(answers({ days: 4 }), CATALOG).split, 'upper-lower')
  assert.equal(generateProgram(answers({ days: 3 }), CATALOG).split, 'push-pull-legs')
  assert.equal(generateProgram(answers({ days: 2 }), CATALOG).split, 'full-body')
})

test('coach: i muscoli da curare hanno più serie, e le serie restano nella fascia consigliata dove il tempo lo permette', () => {
  const base = generateProgram(answers({ days: 4, minutes: 90 }), CATALOG)
  for (const m of ['biceps', 'deltoids', 'gluteal'] as const) {
    const cured = generateProgram(answers({ days: 4, minutes: 90, focus: [m] }), CATALOG)
    assert.ok((cured.weeklySets[m] ?? 0) > (base.weeklySets[m] ?? 0), `${m}: ${cured.weeklySets[m]} contro ${base.weeklySets[m]}`)
    assert.ok((cured.weeklySets[m] ?? 0) <= MAX_WEEKLY_SETS)
  }
  // un utente normale con tempo a sufficienza: i muscoli grandi stanno fra 10 e 20 serie
  for (const days of [3, 4, 5, 6]) {
    const p = generateProgram(answers({ days, minutes: 75 }), CATALOG)
    for (const m of ['chest', 'upperBack', 'quadriceps', 'deltoids'] as const) assert.ok(p.weeklySets[m]! >= 9 && p.weeklySets[m]! <= MAX_WEEKLY_SETS, `${days} giorni: ${m} ${p.weeklySets[m]}`)
  }
  assert.ok(TARGET_SETS.beginner >= 10 && TARGET_SETS.advanced + 4 <= MAX_WEEKLY_SETS)
})

test('coach: solo gli attrezzi che hai, mai gli esclusi, a parità ciò che hai già', () => {
  const dumbbell = generateProgram(answers({ equipment: ['dumbbell'], days: 3 }), CATALOG)
  for (const d of dumbbell.days) for (const it of d.items) assert.ok(['dumbbell', 'bodyweight'].includes(entry(it.catalog).equipment!), it.catalog)
  const ex = generateProgram(answers({ excluded: ['bench-press-barbell', 'squat-barbell'] }), CATALOG)
  assert.ok(!ex.days.some((d) => d.items.some((it) => it.catalog === 'bench-press-barbell' || it.catalog === 'squat-barbell')))
  const plain = generateProgram(answers(), CATALOG), mine = generateProgram(answers(), CATALOG, ['cable-curl-ez'])
  const firstCurl = (p: GeneratedProgram) => p.days[0]!.items.find((it) => movementOf(it.catalog) === 'curl')!.catalog
  assert.equal(firstCurl(plain), 'cable-curl')
  assert.equal(firstCurl(mine), 'cable-curl-ez') // a parità di famiglia e attrezzo, quello che hai già viene prima
  // ma ciò che hai già non vince su un attrezzo che il tuo programma non preferisce: il bilanciere resta il principale
  assert.equal(generateProgram(answers(), CATALOG, ['bench-press-dumbbell']).days[0]!.items[0]!.catalog, 'bench-press-barbell')
})

test('coach: i principianti partono dalle macchine, la forza dal bilanciere', () => {
  assert.equal(entry(generateProgram(answers({ level: 'beginner', goal: 'fitness', days: 2 }), CATALOG).days[0]!.items[0]!.catalog).equipment, 'machine')
  assert.equal(entry(generateProgram(answers({ level: 'beginner', goal: 'muscle', days: 4 }), CATALOG).days[0]!.items[0]!.catalog).equipment, 'machine')
  assert.equal(generateProgram(answers({ level: 'advanced', goal: 'strength', days: 3 }), CATALOG).days[0]!.items[0]!.catalog, 'bench-press-barbell')
})

test('coach: ogni giorno sta nei minuti, anche con solo venti minuti', () => {
  for (const level of PROGRAM_LEVELS) for (const goal of PROGRAM_GOALS) {
    const p = generateProgram({ level, goal, equipment: GYM, days: 5, minutes: 20, focus: ['chest'] }, CATALOG)
    for (const m of p.minutes) assert.ok(m <= 20, `${level}/${goal}: ${m}`)
  }
})

test('coach: «forma fisica» chiude con un po\' di cardio a tempo, solo se i minuti bastano', () => {
  const long = generateProgram(answers({ goal: 'fitness', days: 3, minutes: 60 }), CATALOG)
  assert.ok(long.days.every((d) => entry(d.items.at(-1)!.catalog).equipment === 'cardio' && d.items.at(-1)!.rows[0]!.seconds === 600))
  const short = generateProgram(answers({ goal: 'fitness', days: 3, minutes: 30 }), CATALOG)
  assert.ok(short.days.every((d) => d.items.every((it) => entry(it.catalog).equipment !== 'cardio')))
  assert.ok(generateProgram(answers({ goal: 'muscle', days: 3 }), CATALOG).days.every((d) => d.items.every((it) => entry(it.catalog).equipment !== 'cardio')))
})

test('coach: gli esercizi nello stesso giorno sono di famiglie diverse; le voci simili stanno nella stessa famiglia', () => {
  assert.equal(movementOf('bench-press-barbell'), movementOf('bench-press-dumbbell'))
  assert.notEqual(movementOf('bench-press-barbell'), movementOf('incline-bench-press-barbell'))
  assert.equal(movementOf('lat-pulldown'), movementOf('pull-up'))
  assert.equal(movementOf('shoulder-press-machine'), movementOf('overhead-press-barbell'))
  assert.equal(movementOf('sled-push'), 'sled-push') // senza regola: l'id
  assert.ok(isCompoundMovement('squat-barbell') && !isCompoundMovement('lateral-raise'))
  for (const e of CATALOG) assert.ok(movementOf(e.id).length > 0, e.id)
})

test('coach: le schede della fixture (da leggere come specifica per Swift)', () => {
  assert.equal(fx.generate.length, GENERATE.length)
  fx.generate.forEach((c, i) => {
    const p = build(GENERATE[i]!)
    assert.deepEqual(compactProgram(p), c.expected, c.name)
    check(p, c.answers, c.name)
    // la forma compatta è la stessa dei programmi pronti
    assert.deepEqual(p.days.map((d) => d.items), c.expected.days.map((d) => d.items.map(expand)), c.name)
  })
})

// ---- 10.5 rotazione --------------------------------------------------------------------------------------------------------------

test('rotazione: il blocco cambia gli accessori e tiene gli esercizi principali; il blocco 0 è la scheda di base', () => {
  const a = answers({ focus: ['biceps'] })
  const b0 = generateProgram(a, CATALOG)
  assert.deepEqual(rotate(0, a, CATALOG), b0)
  assert.deepEqual(rotate(1, a, CATALOG), rotate(1, a, CATALOG))
  let changed = 0
  for (const block of [1, 2, 3, 5]) {
    const p = rotate(block, a, CATALOG)
    check(p, a, `blocco ${block}`)
    p.days.forEach((d, i) => {
      assert.equal(d.items[0]!.catalog, b0.days[i]!.items[0]!.catalog, `blocco ${block}: il principale di ${d.it} resta`)
      const before = new Set(b0.days[i]!.items.map((it) => it.catalog))
      changed += d.items.filter((it) => !before.has(it.catalog)).length
    })
  }
  assert.ok(changed >= 20, `${changed} accessori cambiati in quattro blocchi`)
  // ogni scheda ha gli stessi giorni e le stesse serie per muscolo del blocco 0, circa: la scheda non diventa un'altra
  assert.equal(rotate(2, a, CATALOG).days.length, b0.days.length)
})

// ---- 10.2 ------------------------------------------------------------------------------------------------------------------------

test('loadStatus: in apprendimento, sale o resta (il carico resta nextLoad)', () => {
  assert.equal(fx.loadStatus.length, LOAD.length)
  for (const c of fx.loadStatus) assert.equal(loadStatus(c.history, c.range), c.expected, c.name)
  assert.deepEqual(fx.loadStatus.map((c) => c.expected), ['learning', 'learning', 'up', 'hold', 'up', 'up', 'hold'])
})

// ---- 10.3 ------------------------------------------------------------------------------------------------------------------------

test('alternatives: fino a quattro, stesso muscolo principale e movimento simile, senza esclusi né già nel giorno, ordine stabile', () => {
  assert.equal(fx.alternatives.length, ALTERNATIVES.length)
  for (const c of fx.alternatives) {
    const list = alternatives(c.exercise, CATALOG, c.context)
    assert.deepEqual(list.map((e) => e.id), c.expected, c.name)
    assert.deepEqual(alternatives(c.exercise, CATALOG, c.context).map((e) => e.id), c.expected, 'stabile')
    assert.ok(list.length <= 4 && list.length > 0, c.name)
    for (const e of list) {
      assert.equal(e.muscles[0], c.exercise.muscles[0], `${c.name}: ${e.id}`)
      assert.ok(!(c.context.excluded ?? []).includes(e.id) && !(c.context.inDay ?? []).includes(e.id) && e.id !== c.exercise.id, `${c.name}: ${e.id}`)
      if (c.context.equipment) assert.ok(equipmentAllows(c.context.equipment, e), `${c.name}: ${e.id}`)
    }
  }
  const bench = fx.alternatives[0]!.expected
  assert.ok(movementOf(bench[0]!) === movementOf('bench-press-barbell'), 'prima la stessa famiglia')
  assert.deepEqual(fx.alternatives[6]!.expected.length, 4)
  assert.deepEqual(alternatives({ id: 'x', muscles: [] }, CATALOG), [])
  // «tuo» viene prima, a parità di famiglia
  assert.ok(fx.alternatives[2]!.expected.includes('push-up') && !fx.alternatives[2]!.expected.includes('bench-press-dumbbell'))
})

// ---- 10.5 scarico ------------------------------------------------------------------------------------------------------------------

test('scarico: ogni sesta settimana da startedAt, spento di base, e il blocco', () => {
  for (const c of fx.coachWeek) {
    const now = Date.parse(c.now)
    assert.equal(coachWeek(c.coach, now), c.week, c.name)
    assert.equal(coachBlock(c.coach, now), c.block, c.name)
    assert.equal(deloadWeek(c.coach, now), c.deload, c.name)
  }
  assert.deepEqual(fx.coachWeek.map((c) => c.deload), [false, false, true, true, false, true, false, false, false])
  assert.deepEqual(fx.coachWeek.map((c) => c.block), [0, 0, 0, 0, 1, 1, 0, 0, 0])
  assert.equal(BLOCK_WEEKS, 6)
})

test('scarico: -40 % arrotondato al passo dell\'esercizio, mai sopra il peso né a zero', () => {
  for (const c of fx.deloadWeight) assert.equal(deloadWeight(c.weight, c.step), c.expected, `${c.weight} / ${c.step}`)
  assert.deepEqual(fx.deloadWeight.map((c) => c.expected), [60, 47.5, 35, 20, 2.5, 1.25, 24, 0, 13.75])
  for (let w = 0.5; w <= 300; w += 0.5) for (const step of [1.25, 2.5, 5]) {
    const d = deloadWeight(w, step)
    assert.ok(d > 0 && d <= w, `${w}/${step} → ${d}`)
    if (w >= step * 2) assert.ok(Math.abs(d / step - Math.round(d / step)) < 1e-6, `${w}/${step} → ${d} non è sul passo`)
  }
})

test('scarico: cambia solo il piano proposto, mai l\'ingresso (la scheda)', () => {
  for (const c of fx.deloadPlan) {
    const frozen = structuredClone(c.plan)
    const deep = (o: unknown): void => { if (o && typeof o === 'object') { Object.freeze(o); Object.values(o).forEach(deep) } }
    deep(c.plan)
    const out = deloadPlan(c.plan, (id) => stepIn(c.steps, id))
    assert.deepEqual(out, c.expected, c.name)
    assert.deepEqual(c.plan, frozen, 'la scheda non cambia')
    assert.notEqual(out, c.plan)
    // il resto della riga resta com'è
    const [a, b] = [out[0]!, c.plan[0]!]
    assert.deepEqual({ ...a, weight: 0, rows: [] }, { ...b, weight: 0, rows: [] })
    assert.deepEqual(a.rows!.map((r) => ({ ...r, weight: 0 })), b.rows!.map((r) => ({ ...r, weight: 0 })))
  }
  const o = fx.deloadPlan[0]!.expected
  assert.deepEqual([o[0]!.weight, o[0]!.rows!.map((r) => r.weight), o[1]!.weight], [60, [35, 60, null], null])
})

// ---- 10.4 report ------------------------------------------------------------------------------------------------------------------

test('coachReport: obiettivo, esercizi in crescita, serie per muscolo contro la fascia, peso medio', () => {
  for (const c of fx.report) assert.deepEqual(JSON.parse(JSON.stringify(coachReport(ds, { weeklyGoal: c.weeklyGoal, focus: c.focus, now: Date.parse(c.now) }))), c.expected, c.name)
  const empty = coachReport(ds, { weeklyGoal: 4, now: Date.parse('2026-04-30T08:00:00Z') })
  assert.deepEqual(empty.muscles, [])
  assert.equal(empty.averageWeight, 0)
  assert.deepEqual(empty.goal, { target: 4, done: 0, reached: false })
})

// ---- le scelte delle domande -----------------------------------------------------------------------------------------------------

test('domande: posti, gruppi da curare, giorni e durate come nella fixture (la leggono anche l\'iPhone e il web)', () => {
  const q = fx.questions
  assert.deepEqual(q.places, COACH_PLACES.map((p) => ({ id: p.id, equipment: [...p.equipment] })))
  assert.deepEqual(q.focusGroups, COACH_FOCUS_GROUPS.map((g) => ({ id: g.id, muscles: [...g.muscles] })))
  assert.deepEqual([q.days, q.minutes, q.recommendedDays, q.recommendedMinutes], [[...COACH_DAY_OPTIONS], [...COACH_MINUTE_OPTIONS], RECOMMENDED_DAYS, RECOMMENDED_MINUTES])
  for (const c of q.placeOf) assert.equal(placeOf(c.equipment as Equipment[]), c.expected, c.equipment.join())
  for (const c of q.focusGroupOf) assert.equal(focusGroupOf(c.focus as Muscle[]), c.expected, c.focus.join())
  assert.deepEqual(q.placeOf.map((c) => c.expected), ['large', 'commercial', 'garage', 'home', null, null])
  for (const g of COACH_FOCUS_GROUPS) assert.ok(g.muscles.length <= 4, g.id)
  for (const p of COACH_PLACES) assert.ok(!p.equipment.includes('bodyweight'), p.id)
})

test('coach: le voci «niche» del catalogo non entrano mai nelle schede generate (la fixture le copre: legge il catalogo vero)', () => {
  const niche = new Set(CATALOG.filter((e) => e.niche).map((e) => e.id))
  assert.ok(niche.size > 0)
  for (const c of GENERATE) for (const d of build(c).days) for (const it of d.items) assert.ok(!niche.has(it.catalog), `${it.catalog} in «${c.name}»`)
})
