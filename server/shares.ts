// Sharing a program or a day with a link (9.7). The link carries a random token: the database only has its hash,
// it is read without an account, it can be revoked. Who opens it only sees the plan (exercises, sets, reps) and the name of who made it:
// no weights, notes, rests, supersets, planned rows, hidden or archived exercises, nothing else about the owner.

import { isoSec, newUuid, parseDoc, type ExerciseDoc, type Kind, type LiveDoc, type TemplateDoc } from '../common/docs.ts'
import type { Measure } from '../common/domain.ts'
import type { Muscle } from '../common/muscle-info.ts'
import { CATALOG } from './catalog.ts'
import { lookupOf, musclesOfExercise } from './feed.ts'
import type { Store } from './store.ts'

const CATALOG_BY_ID = new Map(CATALOG.map((e) => [e.id, e]))
export const MAX_SHARES = 30
const MAX_DAYS = 30

export interface PlanRow { catalog: string; name: string; group: string; measure?: Measure; muscles?: readonly Muscle[]; sets: number; repsMin: number; repsMax: number }
export interface PlanDay { name: string; weekday: number; rows: PlanRow[] }
/** What gets out of the public link. */
export interface SharedPlan { kind: 'template' | 'program'; name: string; from: string; useDays?: boolean; days: PlanDay[] }

const dayOf = (t: TemplateDoc, lk: ReturnType<typeof lookupOf>): PlanDay => ({
  name: t.name, weekday: t.weekday,
  rows: t.items.flatMap((i): PlanRow[] => {
    const e = lk.shown.get(i.exercise)?.data
    return e ? [{ catalog: e.catalog, name: e.name, group: e.muscleGroup, ...(e.measure ? { measure: e.measure } : {}), ...(e.catalog ? {} : { muscles: musclesOfExercise(e) }), sets: i.sets, repsMin: i.repsMin, repsMax: i.repsMax }] : []
  }),
})

/** The shared plan, read now from the owner's documents; `null` if the program or the day no longer exist. */
export function planOf(store: Store, share: { userId: number; kind: 'template' | 'program'; uuid: string }): SharedPlan | null {
  const owner = store.person(share.userId)
  if (!owner) return null
  const from = owner.name || owner.username
  const lk = lookupOf(store.docsOfKind(share.userId, 'exercise'))
  const templates = store.docsOfKind(share.userId, 'template')
  if (share.kind === 'template') {
    const t = templates.find((x) => x.uuid === share.uuid)
    return t ? { kind: 'template', name: t.data.name, from, days: [dayOf(t.data, lk)] } : null
  }
  const program = store.docsOfKind(share.userId, 'program').find((x) => x.uuid === share.uuid)
  if (!program) return null
  const days = templates.filter((t) => t.data.program === share.uuid && !t.data.hidden)
    .sort((a, b) => (a.data.weekday < 0 ? 9 : a.data.weekday) - (b.data.weekday < 0 ? 9 : b.data.weekday) || a.data.sortIndex - b.data.sortIndex || (a.uuid < b.uuid ? -1 : 1))
    .slice(0, MAX_DAYS).map((t) => dayOf(t.data, lk))
  return { kind: 'program', name: program.data.name, from, useDays: program.data.useDays, days }
}

/**
 * Imports a plan into the account of `user` as normal documents: a template per day (and the general program if it was a
 * program), and the missing exercises (from the catalog, or custom). The exercises you already have are reused.
 */
export function importPlan(store: Store, user: number, plan: SharedPlan, now = Date.now()) {
  const mine = store.docsOfKind(user, 'exercise')
  const language = store.setting(user, 'language')
  const created: LiveDoc<'exercise'>[] = []
  const put: { kind: Kind; uuid: string; data: unknown }[] = []
  const exerciseFor = (row: PlanRow): string => {
    const all = [...mine, ...created]
    const same = row.catalog
      ? all.find((e) => e.data.catalog === row.catalog && !e.data.isArchived) ?? all.find((e) => e.data.catalog === row.catalog)
      : all.find((e) => !e.data.catalog && e.data.name.trim().toLowerCase() === row.name.trim().toLowerCase())
    if (same) return same.uuid
    const entry = row.catalog ? CATALOG_BY_ID.get(row.catalog) : undefined
    // a catalog entry this server does not know becomes a custom exercise with that name
    const data: ExerciseDoc = {
      name: (entry ? (language === 'en' ? entry.en : language === 'es' ? entry.es ?? entry.en : entry.it) : row.name).slice(0, 80) || 'Senza nome', muscleGroup: (entry?.group ?? row.group) as ExerciseDoc['muscleGroup'],
      notes: '', incrementStep: entry?.step ?? 2.5, sortIndex: mine.length + created.length, isArchived: false, createdAt: isoSec(now),
      glyph: entry?.glyph ?? '', photo: '', photoOffset: 0, isUnilateral: false, restSeconds: 0, catalog: entry ? entry.id : '',
      muscles: entry ? [] : [...(row.muscles ?? [])], view: '', hidden: false, custom: !entry, barWeight: 0, weightDisplay: 'absolute', plateLoaded: false, perSide: false,
      ...((entry?.measure ?? row.measure) ? { measure: (entry?.measure ?? row.measure) as Measure } : {}),
    }
    const uuid = newUuid()
    created.push({ kind: 'exercise', uuid, data })
    put.push({ kind: 'exercise', uuid, data })
    return uuid
  }
  const programUuid = plan.kind === 'program' ? newUuid() : ''
  if (programUuid) put.push({ kind: 'program', uuid: programUuid, data: { name: plan.name, sortIndex: store.docsOfKind(user, 'program').length, createdAt: isoSec(now), useDays: plan.useDays === true } })
  const base = store.docsOfKind(user, 'template').length
  const templates = plan.days.map((day, i) => {
    const uuid = newUuid()
    const items = day.rows.map((r) => ({ exercise: exerciseFor(r), sets: r.sets, repsMin: r.repsMin, repsMax: r.repsMax, weight: null }))
    put.push({ kind: 'template', uuid, data: { name: day.name, items, sortIndex: base + i, createdAt: isoSec(now), hidden: false, icon: '', program: programUuid, weekday: day.weekday } })
    return uuid
  })
  // everything goes through parseDoc, like every incoming document
  const checked = put.map((p) => {
    const parsed = parseDoc(p.kind, p.uuid, p.data)
    if ('error' in parsed) throw new Error(`import: ${p.kind} ${parsed.error}`)
    return { kind: p.kind, uuid: p.uuid, data: parsed.data }
  })
  store.applyPlan(user, { put: checked, del: [], photos: new Map() }, now)
  return { program: programUuid || null, templates, exercises: created.length }
}

