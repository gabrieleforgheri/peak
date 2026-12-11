<script lang="ts">
	import { onMount } from 'svelte'
	import type { RowType, TemplateItem } from '@common/docs.ts'
	import { plateMode, snapToGrid, switchArm, twoHandles, type ArmMemo } from '@common/domain.ts'
	import { suggestedGlyph } from '@common/glyph.ts'
	import { columnsOf, effectiveValues, rowLabels, rowType, tableRows, type Field, type PrevSet, type TickRow, type TRow } from '@common/session.ts'
	import { addRow, editRow, lastArm, materialize, notesOf, pendingRpeOf, previousOf, previousRowsFor, recordsOfSet, removeRow, setExerciseRest, setNote, setRpe, toggleRow, weightCodec, type NoteLevel, type RowEdit, type Tick } from '../lib/live.ts'
	import { suggestionFor, stepOf } from '../lib/derive.ts'
	import { entry } from '../lib/entry.svelte.ts'
	import { clock, fmtFor, hasSides, targetLine } from '../lib/fmt.ts'
	import { locale, t } from '../lib/i18n.ts'
	import { patchExercise, patchSet } from '../lib/actions.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import type { Ex, SetItem, Wk } from '../lib/types.ts'
	import AddSetSheet from './AddSetSheet.svelte'
	import CardBackground from './CardBackground.svelte'
	import FigThumb from './FigThumb.svelte'
	import Thumb from './Thumb.svelte'
	import { hasAnimation } from '../lib/animations.svelte.ts'
	import Icon from './Icon.svelte'
	import NoteSheet from './NoteSheet.svelte'
	import NumField from './NumField.svelte'
	import PrevPager from './PrevPager.svelte'
	import RestSheet from './RestSheet.svelte'
	import RpeSheet from './RpeSheet.svelte'
	import SetTypeSheet from './SetTypeSheet.svelte'
	import Sheet from './Sheet.svelte'
	import SideSegment from './SideSegment.svelte'

	let { wk, it, ex, ss = null, fresh = '', tool = null, ontool, ontick, onmenu, onmuscles }: {
		wk: Wk; it: TemplateItem; ex: Ex; ss?: { n: number; color: string } | null; fresh?: string
		/** Dal menu dell'esercizio (i tre puntini): apre il foglio delle note o del recupero di questo esercizio. */
		tool?: 'note' | 'rest' | null; ontool?: () => void
		ontick: (ex: Ex, t: Extract<Tick, { kind: 'ticked' | 'unticked' }>, rowId: string) => void
		onmenu: () => void; onmuscles: () => void
	} = $props()

	type R = TRow<SetItem>
	// i pesi di questo macchinario seguono la sua unita' (kg o lb), se ne ha una
	const { W, fromUnit, toUnit, unit } = fmtFor(() => ex)
	const m = $derived(getModel())
	const active = $derived(wk.isActive)

	// ---- le righe ---------------------------------------------------------------------------------------------------------
	// in un allenamento concluso si vedono solo le serie fatte: le righe mai spuntate e quelle «virtuali» del vecchio `sets` non c'entrano più
	const sets = $derived(wk.sets.filter((s) => s.exercise === ex.uuid))
	const trows = $derived(tableRows(it, sets).filter((r) => active || r.set))
	const types = $derived(trows.map(rowType))
	const labels = $derived(rowLabels(types).map((l) => t(l)))
	// le serie fatte che battono un record (calcolato, non salvato): al posto del numero compare il medaglione
	const medals = $derived(trows.map((r) => (r.set ? recordsOfSet(ex, r.set).length > 0 : false)))
	const cols = $derived(columnsOf(ex.measure))
	const codec = $derived(weightCodec(ex))
	const either = $derived(ex.limbs === 'either' && hasSides(ex.muscleGroup))
	// foglio (peso e ripetizioni in un foglio, come prima) o tabella da spuntare: lo sceglie chi usa l'app, in Impostazioni
	// (solo per peso × ripetizioni: tempo, distanza, zavorra e assistenza restano in tabella)
	const sheet = $derived(entry.mode === 'sheet' && ex.measure === undefined)
	const goalLine = $derived(targetLine(it, sets.filter((s) => !s.isWarmup).length, null))

	function initialArm() { return either && lastArm(wk, ex) }
	let arm = $state(initialArm())
	const memos = new Map<string, ArmMemo>()

	const prev = $derived(previousOf(wk, ex))
	const prevOf = $derived(previousRowsFor(prev, trows, either && arm))

	// il consiglio di carico: solo se l'allenamento viene da una scheda che dà un intervallo di ripetizioni a questo esercizio
	const hint = $derived.by(() => {
		if (!active) return null
		const tplItem = m.tplById.get(wk.template)?.items.find((i) => i.exercise === ex.uuid)
		if (!tplItem || !(tplItem.repsMin > 0 && tplItem.repsMax >= tplItem.repsMin)) return null
		const next = suggestionFor(ex, m, [tplItem.repsMin, tplItem.repsMax])
		return next ? { up: next.up, kg: fromUnit(next.weight), reps: next.reps } : null
	})
	const hintLine = $derived(hint ? (hint.up ? t('Sali a {0} · {1} rip', W(hint.kg), hint.reps) : t('Resta a {0} · punta a {1} rip', W(hint.kg), hint.reps)) : '')

	const num = (v: number) => new Intl.NumberFormat(locale, { maximumFractionDigits: 2, useGrouping: false }).format(v)
	const ref = (p: PrevSet | null) => (p ? { weight: p.weight, reps: p.reps, seconds: p.seconds, distance: p.distance } : null)
	const tickRow = (r: R, type: RowType): TickRow => ({
		type, weight: r.set ? r.set.weight : r.row?.weight ?? null, repsMin: r.set ? r.set.reps : r.row?.repsMin ?? 0, repsMax: r.set ? r.set.reps : r.row?.repsMax ?? 0,
		seconds: r.set ? r.set.seconds : r.row?.seconds, distance: r.set ? r.set.distance : r.row?.distance,
	})
	const eff = (r: R, i: number) => effectiveValues(ex.measure, tickRow(r, types[i]!), ref(prevOf[i] ?? null), hint ? { weight: hint.kg, reps: hint.reps } : null)
	/** Il valore scritto nella riga (non il grigio): null se vuoto. */
	function own(r: R, f: Field): number | null {
		const w = r.set ? r.set.weight : r.row?.weight ?? null
		if (f === 'weight') return w !== null && (w > 0 || (ex.measure !== undefined && w === 0)) ? w : null
		if (f === 'reps') { const v = r.set ? r.set.reps : r.row && r.row.repsMin === r.row.repsMax ? r.row.repsMax : 0; return v > 0 ? v : null }
		const v = r.set ? r.set[f] : r.row?.[f]
		return v && v > 0 ? v : null
	}

	// ---- scrivere ----------------------------------------------------------------------------------------------------------
	const commit = (r: R, p: RowEdit) => editRow(wk.uuid, ex.uuid, r.id, p)
	const commitField = (r: R, f: Field, v: number | null) => commit(r, f === 'weight' ? { weight: v === null ? null : codec.toKg(v) } : { [f]: v })

	function tick(r: R, id = r.id) {
		// su iOS un tasto non toglie il fuoco al campo: si esce da lì, così il numero appena scritto è già registrato
		;(document.activeElement as HTMLElement | null)?.blur?.()
		const i = trows.findIndex((x) => x.id === r.id)
		const res = toggleRow(wk.uuid, ex.uuid, id, { measure: ex.measure, arm: either && arm, prev: ref(prevOf[i] ?? null), hint: hint ? { weight: hint.kg, reps: hint.reps } : null })
		if (res.kind === 'ignored') return
		if (res.kind === 'missing') { document.querySelector<HTMLInputElement>(`[data-key="${CSS.escape(`${ex.uuid}:${res.rowId}:${res.field}`)}"]`)?.focus(); return }
		ontick(ex, res, r.id)
	}
	function usePrev(r: R, p: PrevSet) {
		commit(r, {
			...(cols.includes('weight') ? { weight: p.weight } : {}), ...(cols.includes('reps') ? { reps: p.reps } : {}),
			...(cols.includes('seconds') ? { seconds: p.seconds ?? null } : {}), ...(cols.includes('distance') ? { distance: p.distance ?? null } : {}),
		})
	}

	// «2 | 1»: il peso delle righe ancora da fare passa a metà o al doppio, sulla griglia del macchinario (manubri e cavi: resta com'è)
	function onArm(toSingle: boolean) {
		arm = toSingle
		if (twoHandles({ catalog: ex.catalog, name: ex.name, glyph: ex.glyphName ?? ex.glyph })) return
		const pm = m.settings.plateCalculatorEnabled ? plateMode(ex.glyphName ?? suggestedGlyph(ex.name, ex.muscleGroup), ex.name, ex.barWeight, ex.plateLoaded) : null
		const grid = codec.mode !== 'total' || pm?.bar ? codec.bar : 0
		const step = stepOf(ex, m)
		for (const r of trows) {
			if (r.set || !r.row || !(r.row.weight && r.row.weight > 0)) continue
			const out = switchArm(toSingle, toUnit(r.row.weight), memos.get(r.id) ?? null, grid, codec.mode === 'side' ? step * 2 : step)
			if (out.memo) memos.set(r.id, out.memo); else memos.delete(r.id)
			commit(r, { weight: fromUnit(out.weight) })
		}
	}

	// ---- cronometro nella riga (esercizi a tempo) ------------------------------------------------------------------------
	const SW = 'peak.sw'
	let sw = $state<Record<string, number>>((() => { try { return JSON.parse(localStorage.getItem(SW) ?? '{}') } catch { return {} } })())
	let now = $state(Date.now())
	const saveSw = () => { try { localStorage.setItem(SW, JSON.stringify(sw)) } catch { /* vale finché la pagina è aperta */ } }
	onMount(() => { const i = setInterval(() => (now = Date.now()), 500); return () => clearInterval(i) })
	function stopwatch(r: R) {
		const id = materialize(wk.uuid, ex.uuid, r.id)
		if (!id) return
		const key = `${ex.uuid}:${id}`
		if (sw[key]) {
			const secs = Math.max(1, Math.round((Date.now() - sw[key]!) / 1000))
			delete sw[key]
			saveSw()
			editRow(wk.uuid, ex.uuid, id, { seconds: secs })
		} else { sw[key] = Date.now(); saveSw() }
	}
	const swSeconds = (r: R) => { const s = sw[`${ex.uuid}:${r.id}`]; return s ? Math.max(0, Math.round((now - s) / 1000)) : null }

	// ---- scorrendo a sinistra si toglie la riga (sul tocco; da tastiera e mouse c'è «Rimuovi serie» nel foglio del numero) ------------
	function swipe(node: HTMLElement, o: { enabled: boolean; remove: () => void }) {
		let x0 = 0, y0 = 0, dx = 0, mode: 'idle' | 'maybe' | 'swipe' = 'idle'
		const inner = node.querySelector<HTMLElement>('.swipe-in')!
		const move = (v: number) => { dx = v; inner.style.transform = v ? `translateX(${v}px)` : ''; node.style.setProperty('--reveal', String(Math.min(1, -v / 90))); node.toggleAttribute('data-sw', v < 0) }
		const down = (e: PointerEvent) => { if (!o.enabled || e.pointerType === 'mouse') return; x0 = e.clientX; y0 = e.clientY; mode = 'maybe' }
		const mv = (e: PointerEvent) => {
			if (mode === 'idle') return
			const ddx = e.clientX - x0, ddy = e.clientY - y0
			if (mode === 'maybe') { if (Math.abs(ddx) > 12 && Math.abs(ddx) > Math.abs(ddy) * 1.5) { mode = 'swipe'; node.setPointerCapture(e.pointerId); (document.activeElement as HTMLElement | null)?.blur?.() } else if (Math.abs(ddy) > 12) mode = 'idle' }
			if (mode === 'swipe') move(Math.min(0, Math.max(-140, ddx)))
		}
		const up = () => {
			const go = mode === 'swipe' && dx < -90
			mode = 'idle'
			inner.style.transition = 'transform var(--dur-2) var(--ease-out)'
			move(0)
			setTimeout(() => (inner.style.transition = ''), 220)
			if (go) o.remove()
		}
		node.addEventListener('pointerdown', down); node.addEventListener('pointermove', mv); node.addEventListener('pointerup', up); node.addEventListener('pointercancel', up)
		return { update(n: typeof o) { o = n }, destroy() { node.removeEventListener('pointerdown', down); node.removeEventListener('pointermove', mv); node.removeEventListener('pointerup', up); node.removeEventListener('pointercancel', up) } }
	}

	// ---- fogli -------------------------------------------------------------------------------------------------------------
	let typing = $state<string | null>(null)
	let rpeFor = $state<string | null>(null)
	let details = $state<string | null>(null)
	let noting = $state<NoteLevel | null>(null)
	let resting = $state(false)
	let weightMode = $state(false)
	let adding = $state(false)
	// foglio: la riga ancora da fare che si sta riempiendo (il suo peso e le sue ripetizioni vengono dalla scheda, dalla volta scorsa o da niente)
	let filling = $state<string | null>(null)
	$effect(() => { if (tool === 'note') { noting = 'today'; ontool?.() } else if (tool === 'rest') { resting = true; ontool?.() } })
	let pending = $state<Record<string, number | null>>({})
	const rpeOf = (r: R): number | null => (r.set ? r.set.rpe : pending[r.id] !== undefined ? pending[r.id]! : pendingRpeOf(r.id))
	const typeRow = $derived(typing === null ? null : trows.find((r) => r.id === typing) ?? null)
	const detailRow = $derived(details === null ? null : trows.find((r) => r.id === details) ?? null)
	const fillRow = $derived(filling === null ? null : trows.find((r) => r.id === filling && !r.set) ?? null)
	/** Il testo di una riga nel foglio: la serie fatta, o quello che la riga prevede (scheda, poi volta scorsa); «–» se non c'è niente. */
	function rowText(r: R, i: number): string {
		const e = r.set ? { weight: r.set.weight, reps: r.set.reps, seconds: r.set.seconds, distance: r.set.distance } : eff(r, i)
		const none = (e.weight ?? 0) <= 0 && !e.reps && !e.seconds && !e.distance
		if (none) return '–'
		// una riga con il peso ma senza ripetizioni (scheda a metà): «60×–», non «60×0»
		return e.reps || e.seconds || e.distance ? prevText({ weight: e.weight ?? 0, reps: e.reps, seconds: e.seconds, distance: e.distance }) : `${num(codec.toField(e.weight ?? 0))}×–`
	}
	/** «Aggiungi serie»: nel foglio riempie la prossima riga prevista; finite quelle (o senza scheda) è una serie libera. */
	function add() {
		if (!active) { adding = true; return }
		if (!sheet) { addRow(wk.uuid, ex.uuid); return }
		const next = trows.find((r) => !r.set)
		if (next) filling = next.id; else adding = true
	}

	const notes = $derived(notesOf(ex, it))
	const LEVEL_NAME: Record<NoteLevel, string> = { exercise: t('Macchinario'), template: t('Scheda'), today: t('Oggi') }
	const restChoice = $derived<'off' | 'default' | number>(it.rest !== undefined ? (it.rest === 0 ? 'off' : it.rest) : ex.restOff ? 'off' : ex.restSeconds > 0 ? ex.restSeconds : 'default')

	const WIDTH: Record<Field, string> = { weight: '60px', reps: '52px', seconds: '84px', distance: '60px' }
	const rpeOn = $derived(m.settings.rpeEnabled)
	const grid = $derived(`40px minmax(0, 1fr) ${cols.map((c) => (c === 'seconds' && !active ? '64px' : WIDTH[c])).join(' ')}${rpeOn ? ' 40px' : ''} 44px`)
	const unitName = $derived(unit().toUpperCase())
	const HEAD: Record<Field, string> = $derived({
		weight: ex.measure === 'weighted' || ex.measure === 'durationWeight' ? `+${unitName}` : ex.measure === 'assisted' ? `−${unitName}` : unitName,
		reps: t('RIP'), seconds: t('TEMPO'), distance: t('METRI'),
	})
	const MODE_TAG = $derived(codec.mode === 'side' ? t('/lato') : codec.mode === 'rel' ? t('dischi') : '')

	function prevText(p: Pick<PrevSet, 'weight' | 'reps' | 'seconds' | 'distance'>): string {
		const w = num(codec.toField(p.weight)), s = clock(p.seconds ?? 0), d = `${num(p.distance ?? 0)} m`
		switch (ex.measure) {
			case undefined: case 'weighted': case 'assisted': return `${w}×${p.reps}`
			case 'reps': return String(p.reps)
			case 'duration': return s
			case 'durationWeight': return `${w}×${s}`
			case 'distanceDuration': return p.seconds ? `${d} · ${s}` : d
			case 'weightDistance': return `${w}×${d}`
		}
	}
</script>

<div class="card ex" class:hasss={!!ss} style:--ss={ss?.color ?? 'transparent'} id="ex-{ex.uuid}">
	<CardBackground {ex} />
	<div class="content">
		<div class="head">
			{#if ex.figure.muscles.length}
				<button class="fig" onclick={onmuscles} aria-label={t('Mappa muscolare')}><FigThumb muscles={ex.figure.muscles} view={ex.figure.view} group={ex.muscleGroup} size={44} /></button>
			{/if}
			{#if hasAnimation(ex.catalog) && !ex.photo}<Thumb {ex} animated />{/if}
			<div class="grow">
				<b class="name ellipsis" style:color="var(--{ex.muscleGroup})">{ex.name}</b>
				{#if ss}<span class="tiny" style:color={ss.color} style="font-weight:800;letter-spacing:.06em">{t('SUPERSET')} {ss.n}</span>{/if}
			</div>
			{#if active}<button class="icon-btn" onclick={onmenu} aria-label={t('Altro')}><Icon name="more" /></button>{/if}
		</div>

		{#if notes.length}
			<div class="notes">
				{#each notes as n (n.level)}
					<button class="note" onclick={() => (noting = n.level)}><span class="tag">{LEVEL_NAME[n.level]}</span><span class="small">{n.text}</span></button>
				{/each}
			</div>
		{/if}

		{#if !sheet && either && cols.includes('weight')}<div class="row"><SideSegment value={arm} group={ex.muscleGroup} onchange={onArm} /></div>{/if}
		{#if sheet && goalLine}<div class="small muted num" style="font-weight:600">{goalLine}</div>{/if}
		{#if hintLine}<div class="row small num" style="gap:var(--s-xs);font-weight:600"><Icon name={hint?.up ? 'arrow-up' : 'equal'} size={14} />{hintLine}</div>{/if}

		{#if sheet}
			<PrevPager {ex} {wk} {prev} text={prevText} />
			{#if trows.length}
				<div class="list">
					{#each trows as r, i (r.id)}
						<button class="item srow" class:gold={medals[i]} class:flash={!!r.set && r.set.uuid === fresh && medals[i]} disabled={!r.set && !active} onclick={() => (r.set ? (details = r.id) : (filling = r.id))}
							aria-label="{t('Serie')} {labels[i]}, {rowText(r, i)}">
							<span class="no sn {types[i]}" class:medal={medals[i]}>{#if medals[i]}<Icon name="medal" size={20} />{:else}{labels[i]}{/if}</span>
							<span class="grow num" class:faint={!r.set} style="font-weight:700">{rowText(r, i)}</span>
							{#if r.set && rpeOf(r) !== null}<span class="small muted num">{t('RPE')} {num(rpeOf(r)!)}</span>{/if}
							{#if r.set}<Icon name="check" size={18} />{/if}
						</button>
					{/each}
				</div>
			{/if}
		{:else}
			<div class="table" role="table" aria-label={ex.name}>
				<div class="tr th" role="row" style:grid-template-columns={grid}>
					<span role="columnheader">{t('SERIE')}</span>
					<span role="columnheader" class="l">{t('PRECEDENTE')}</span>
					{#each cols as c (c)}
						<span role="columnheader" class="hc">
							{#if c === 'weight' && (either || codec.mode !== 'total' || active)}
								<button class="hb" onclick={() => (weightMode = true)} aria-label={t('Come scrivi il peso')}>{HEAD[c]}{#if MODE_TAG}<i>{MODE_TAG}</i>{/if}</button>
							{:else}{HEAD[c]}{/if}
						</span>
					{/each}
					{#if rpeOn}<span role="columnheader">{t('RPE')}</span>{/if}
					<span role="columnheader" aria-label={t('Fatta')}><Icon name="check" size={14} /></span>
				</div>

				{#each trows as r, i (r.id)}
					{@const ty = types[i]!}
					{@const e = eff(r, i)}
					{@const p = prevOf[i] ?? null}
					<div class="tr-wrap" role="presentation" data-tour={active && !r.set ? 'row' : undefined} use:swipe={{ enabled: active, remove: () => removeRow(wk.uuid, ex.uuid, r.id) }}>
						<div class="reveal" aria-hidden="true"><Icon name="trash" size={20} /></div>
						<div class="tr swipe-in" class:done={!!r.set} class:gold={medals[i]} class:flash={!!r.set && r.set.uuid === fresh && medals[i]} role="row" style:grid-template-columns={grid}>
							<button class="no {ty}" class:medal={medals[i]} onclick={() => (typing = r.id)} aria-label={medals[i] ? `${t('Tipo di serie')}, ${t('record')}` : t('Tipo di serie')}>{#if medals[i]}<Icon name="medal" size={22} />{:else}{labels[i]}{/if}</button>
							{#if p}
								<button class="pv num" onclick={() => usePrev(r, p)} disabled={!active && !r.set} title={t('Usa il valore della volta scorsa')}>{prevText(p)}</button>
							{:else}<span class="pv faint">–</span>{/if}
							{#each cols as c (c)}
								<span role="cell" class="cell">
									{#if c === 'seconds'}
										{@const live = swSeconds(r)}
										<NumField kind="time" max={86400} label="{HEAD[c]}, {t('Serie')} {labels[i]}" dataKey="{ex.uuid}:{r.id}:{c}" value={live ?? own(r, c)} placeholder={e.seconds ? clock(e.seconds) : '0:00'} tone={r.set ? 'on' : 'muted'}
											oncommit={(v) => commitField(r, c, v)} />
										{#if active}<button class="sw" class:on={live !== null} onclick={() => stopwatch(r)} aria-label={live !== null ? t('Ferma il cronometro') : t('Avvia il cronometro')}><Icon name={live !== null ? 'x' : 'timer'} size={16} /></button>{/if}
									{:else if c === 'weight'}
										<NumField kind="decimal" max={9999} label="{HEAD[c]}, {t('Serie')} {labels[i]}" dataKey="{ex.uuid}:{r.id}:{c}" value={own(r, c) === null ? null : codec.toField(own(r, c)!)} placeholder={e.weight !== null ? num(codec.toField(e.weight)) : ''} tone={r.set ? 'on' : 'muted'}
											oncommit={(v) => commitField(r, c, v)} />
									{:else if c === 'reps'}
										<NumField kind="int" max={1000} label="{HEAD[c]}, {t('Serie')} {labels[i]}" dataKey="{ex.uuid}:{r.id}:{c}" value={own(r, c)} placeholder={e.reps ? String(e.reps) : it.repsMax > it.repsMin && it.repsMin > 0 && !r.set ? `${it.repsMin}–${it.repsMax}` : ''} tone={r.set ? 'on' : 'muted'}
											oncommit={(v) => commitField(r, c, v)} />
									{:else}
										<NumField kind="decimal" max={1e6} label="{HEAD[c]}, {t('Serie')} {labels[i]}" dataKey="{ex.uuid}:{r.id}:{c}" value={own(r, c)} placeholder={e.distance ? num(e.distance) : ''} tone={r.set ? 'on' : 'muted'}
											oncommit={(v) => commitField(r, c, v)} />
									{/if}
								</span>
							{/each}
							{#if rpeOn}
								<button class="rpe num" class:set={rpeOf(r) !== null} onclick={() => (rpeFor = r.id)} aria-label={t('RPE')}>{rpeOf(r) !== null ? num(rpeOf(r)!) : '–'}</button>
							{/if}
							<button class="tk" class:on={!!r.set} onclick={() => tick(r)} disabled={!active} aria-pressed={!!r.set} aria-label={r.set ? t('Togli la spunta') : t('Spunta la serie')}>
								<span><Icon name="check" size={18} /></span>
							</button>
						</div>
					</div>
				{/each}
			</div>

		{/if}

		<button class="btn small block add" onclick={add} data-tour="add-set"><Icon name="plus" size={18} />{t('Aggiungi serie')}</button>
	</div>
</div>

{#if typeRow}
	{@const r = typeRow}
	<SetTypeSheet
		title={t('Serie {0}', labels[trows.findIndex((x) => x.id === r.id)] ?? '')} type={rowType(r)} group={ex.muscleGroup} arm={either && r.set ? r.set.singleArm === true : null}
		onpick={(ty) => commit(r, { type: ty })}
		onarm={(v) => { if (r.set) patchSet(r.set.uuid, { singleArm: v }) }}
		ondetails={cols.includes('weight') && cols.includes('reps') ? () => (details = r.id) : undefined}
		onremove={() => removeRow(wk.uuid, ex.uuid, r.id)} onclose={() => (typing = null)} />
{/if}
{#if rpeFor}
	{@const r = trows.find((x) => x.id === rpeFor)}
	{#if r}<RpeSheet value={rpeOf(r)} onpick={(v) => { setRpe(wk.uuid, ex.uuid, r.id, v); pending[r.id] = v }} onclose={() => (rpeFor = null)} />{/if}
{/if}
{#if detailRow}
	{@const r = detailRow}
	{@const i = trows.findIndex((x) => x.id === r.id)}
	<AddSetSheet workout={wk} {ex} initial={{ kg: own(r, 'weight') ?? eff(r, i).weight ?? 0, reps: own(r, 'reps') ?? eff(r, i).reps, warm: types[i] === 'warmup', arm: either && arm }}
		onsave={(v) => commit(r, { weight: v.kg, reps: v.reps, type: v.warm ? 'warmup' : types[i] === 'warmup' ? 'normal' : types[i] })}
		onremove={sheet ? () => removeRow(wk.uuid, ex.uuid, r.id) : undefined} onclose={() => (details = null)} />
{/if}
{#if fillRow}
	{@const r = fillRow}
	{@const i = trows.findIndex((x) => x.id === r.id)}
	<AddSetSheet workout={wk} {ex} initial={{ kg: own(r, 'weight') ?? eff(r, i).weight ?? 0, reps: own(r, 'reps') ?? eff(r, i).reps, warm: types[i] === 'warmup', arm: either && arm }}
		onsave={(v) => {
			arm = v.arm
			// una riga «virtuale» prende il suo id vero alla prima modifica: scrivere e spuntare vanno con quello
			const id = materialize(wk.uuid, ex.uuid, r.id) ?? r.id
			editRow(wk.uuid, ex.uuid, id, { weight: v.kg, reps: v.reps, type: v.warm ? 'warmup' : types[i] === 'warmup' ? 'normal' : types[i] })
			tick(r, id)
		}}
		onremove={() => removeRow(wk.uuid, ex.uuid, r.id)} onclose={() => (filling = null)} />
{/if}
{#if adding}<AddSetSheet workout={wk} {ex} onclose={() => (adding = false)} onadded={(res) => ontick(ex, { kind: 'ticked', uuid: res.uuid ?? '', isPR: res.isPR, type: res.isWarmup ? 'warmup' : 'normal' }, '')} />{/if}
{#if noting}
	<NoteSheet name={ex.name} level={noting} texts={{ exercise: ex.notes, template: it.note ?? '', today: it.today ?? '' }} hasTemplate={!!m.tplById.get(wk.template)}
		onsave={(level, text) => setNote(wk.uuid, ex.uuid, level, text)} onclose={() => (noting = null)} />
{/if}
{#if resting}<RestSheet name={ex.name} general={m.settings.restSeconds} current={restChoice} onpick={(v) => setExerciseRest(wk.uuid, ex.uuid, v)} onclose={() => (resting = false)} />{/if}
{#if weightMode}
	<Sheet title={t('Come scrivi il peso')} onclose={() => (weightMode = false)}>
		<div class="stack">
			{#each [['total', t('Totale'), t('Il peso di tutto il carico, sbarra compresa.')], ['side', t('Per lato'), t('Il peso di un lato: il totale è il doppio più la sbarra.')], ['rel', t('Solo i dischi'), t('Il totale senza la sbarra.')]] as [id, name, text] (id)}
				<button class="btn block" class:primary={codec.mode === id} style="flex-direction:column;align-items:flex-start;height:auto;padding:var(--s-m) var(--s-l)"
					onclick={() => { patchExercise(ex.uuid, { perSide: id === 'side', weightDisplay: id === 'rel' ? 'relative' : 'absolute' }); weightMode = false }}>
					<span>{name}</span><span class="small" style="font-weight:500;opacity:.8">{text}</span>
				</button>
			{/each}
			{#if either}<p class="small muted">{t('Il selettore «2 | 1» sta sotto l\'intestazione: vale per le serie nuove e per quelle ancora da fare.')}</p>{/if}
		</div>
	</Sheet>
{/if}

<style>
	/* scroll-margin: lo scorrimento dei superset si ferma sotto la testata fissa (SessionHeader) */
	.ex { position: relative; overflow: hidden; padding: var(--s-m); scroll-margin-top: calc(env(safe-area-inset-top, 0px) + 8.5rem); }
	.ex.hasss { border-left: 4px solid var(--ss); }
	.content { position: relative; z-index: 1; display: flex; flex-direction: column; gap: var(--s-s); }
	.head { display: flex; align-items: center; gap: var(--s-m); }
	.fig { background: none; border: 0; padding: 0; flex: none; }
	.name { display: block; font-size: var(--fs-title); font-weight: 800; letter-spacing: -0.02em; line-height: 1.2; }
	.notes { display: flex; flex-direction: column; gap: var(--s-xs); align-items: flex-start; }
	.note { display: flex; gap: var(--s-s); align-items: baseline; text-align: left; background: none; border: 0; padding: 0; color: var(--text-2); }
	.tag { font-size: var(--fs-micro); font-weight: 800; letter-spacing: .06em; text-transform: uppercase; color: var(--accent); flex: none; }
	.sn { display: grid; place-items: center; width: 28px; flex: none; }
	.srow { min-height: 44px; padding: var(--s-xs) 0; }
	.srow.flash { animation: flash 600ms var(--ease-out); }
	/* una serie che e' un record: riga in oro */
	.srow.gold { background: color-mix(in srgb, var(--gold) 16%, transparent); border-radius: var(--r-xs); }
	.srow.gold.flash { animation-name: flash-gold; }
	.table { margin: 0 calc(var(--s-xs) * -1); }
	.tr { display: grid; align-items: center; gap: var(--s-xs); min-height: 48px; padding: 0 var(--s-xs); border-radius: var(--r-xs); }
	.th { min-height: 28px; font-size: var(--fs-micro); font-weight: 800; letter-spacing: .02em; color: var(--text-3); text-align: center; }
	.th > span { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
	.th .l { text-align: center; }
	.th .hc { display: flex; align-items: center; justify-content: center; }
	.hb { background: none; border: 0; padding: 0; min-height: 28px; font: inherit; color: var(--text-2); display: inline-flex; flex-direction: column; align-items: center; justify-content: center; line-height: 1.1; }
	.hb i { font-style: normal; font-size: var(--fs-micro); font-weight: 600; letter-spacing: 0; color: var(--accent); }
	.tr-wrap { position: relative; border-radius: var(--r-xs); overflow: hidden; touch-action: pan-y; --reveal: 0; }
	.reveal { position: absolute; pointer-events: none; inset: 0; display: flex; align-items: center; justify-content: flex-end; padding-right: var(--s-l); background: var(--neg); color: var(--on-accent); opacity: var(--reveal); }
	/* sopra .reveal, che è posizionato: senza, lo sfondo «elimina» invisibile si prende i tocchi della riga */
	.swipe-in { position: relative; }
	.tr-wrap:global([data-sw]) .swipe-in { background: var(--bg); }
	.tr.done { background: color-mix(in srgb, var(--pos) 16%, transparent); }
	.tr-wrap:global([data-sw]) .tr.done { background: color-mix(in srgb, var(--pos) 16%, var(--bg)); }
	.tr.done.gold, .tr-wrap:global([data-sw]) .tr.done.gold { background: color-mix(in srgb, var(--gold) 18%, transparent); }
	.tr-wrap:global([data-sw]) .tr.done.gold { background: color-mix(in srgb, var(--gold) 18%, var(--bg)); }
	.tr.flash { animation: flash 600ms var(--ease-out); }
	.tr.gold.flash { animation-name: flash-gold; }
	@keyframes flash { 0% { background: color-mix(in srgb, var(--pos) 40%, var(--bg)); } }
	@keyframes flash-gold { 0% { background: color-mix(in srgb, var(--gold) 50%, var(--bg)); } }
	.no { height: 44px; border: 0; background: none; font-weight: 800; font-size: var(--fs-subhead); color: var(--text-2); padding: 0; }
	.no.medal { color: var(--gold); display: grid; place-items: center; }
	.no.warmup { color: var(--set-warmup); }
	.no.failure { color: var(--set-failure); }
	.no.drop { color: var(--set-drop); }
	.pv { height: 44px; line-height: 44px; min-width: 0; padding: 0; border: 0; background: none; text-align: center; color: var(--text-3); font-size: var(--fs-footnote); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
	button.pv:active { color: var(--text); }
	.cell { display: flex; align-items: center; gap: var(--s-xs); min-width: 0; }
	.sw { width: 28px; height: 40px; flex: none; display: grid; place-items: center; border: 0; background: none; color: var(--text-3); padding: 0; }
	.sw.on { color: var(--accent); }
	.rpe { height: 40px; border: 0; border-radius: var(--s-s); background: none; color: var(--text-3); font-weight: 700; padding: 0; }
	.rpe.set { color: var(--text); background: var(--card-strong); }
	.tk { height: 44px; border: 0; background: none; padding: 0; display: grid; place-items: center; }
	.tk span { width: 34px; height: 34px; border-radius: var(--s-s); display: grid; place-items: center; background: var(--card-strong); color: var(--text-3); transition: background-color var(--dur-2) var(--ease-out), color var(--dur-2) var(--ease-out), transform var(--dur-1) var(--ease-out); }
	.tk:active span { transform: scale(0.92); }
	.tk.on span { background: var(--pos); color: var(--on-accent); }
	.add { margin-top: var(--s-xs); }
</style>
