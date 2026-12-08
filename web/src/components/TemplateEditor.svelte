<script lang="ts">
	import { MUSCLE_GROUPS, type TemplateIcon, type TemplateItem } from '@common/docs.ts'
	import { suggestTemplateIcon } from '@common/template-icon.ts'
	import { blankItem, joinSuperset, leaveSuperset, nextRow, removeItem, replaceItem, withRows } from '@common/plan.ts'
	import { deleteTemplate, saveTemplate } from '../lib/actions.ts'
	import { activeProgram } from '../lib/derive.ts'
	import { clock, weekdayName } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { ssColor } from '../lib/live.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import type { Ex, Tpl } from '../lib/types.ts'
	import CardBackground from './CardBackground.svelte'
	import ExercisePicker from './ExercisePicker.svelte'
	import FigThumb from './FigThumb.svelte'
	import Icon from './Icon.svelte'
	import IconPicker from './IconPicker.svelte'
	import MuscleDetailSheet from './MuscleDetailSheet.svelte'
	import PlanTable from './PlanTable.svelte'
	import ReorderSheet from './ReorderSheet.svelte'
	import RestSheet from './RestSheet.svelte'
	import Sheet from './Sheet.svelte'
	import SupersetSheet from './SupersetSheet.svelte'
	import TemplateIconView from './TemplateIcon.svelte'

	/** `tpl`: modifica un giorno; `initial`: righe già pronte (salva come giorno), il giorno è nuovo. */
	let { tpl = null, initial = null, where = '', onclose, onsaved }: {
		/** `where`: la scheda in cui nasce un giorno nuovo (di base quella in uso). */
		tpl?: Tpl | null; initial?: { name: string; items: TemplateItem[] } | null; where?: string; onclose: () => void; onsaved?: (id: string) => void
	} = $props()
	const m = getModel()

	const source = tpl ?? initial
	let name = $state(source?.name ?? '')
	// tutte le righe come sono nel documento, anche quelle di un macchinario sparito (non si vedono, ma salvando non si perdono)
	let items = $state<TemplateItem[]>((source?.items ?? []).map((i) => ({ ...i })))
	let hidden = $state(tpl?.hidden ?? false)
	let icon = $state<'' | TemplateIcon>(tpl?.icon ?? '')
	let allIcons = $state(false)
	let program = $state(tpl?.program ?? (where || activeProgram(m)?.uuid) ?? '')
	let weekday = $state(tpl?.weekday ?? -1)
	const prog = $derived(m.programs.find((p) => p.uuid === program))
	// la prima casella è l'icona che dice il nome (finché non ne scegli un'altra); poi i muscoli e qualche icona da palestra
	const auto = $derived(suggestTemplateIcon(name) || 'dumbbell')
	const QUICK: TemplateIcon[] = ['flame', 'bolt', 'trophy', 'timer', 'heart']

	// ---- cambi non salvati: si confronta con com'era all'apertura (aprire e chiudere non scrive nulla) ----
	const snapshot = () => JSON.stringify([name, items, hidden, icon, program, weekday])
	const start = snapshot()
	const dirty = $derived(snapshot() !== start)
	function leave() {
		// un altro foglio aperto sopra (Esc lo chiude): questo resta
		if (document.querySelectorAll('.backdrop').length > 1) return
		if (dirty && !confirm(t('Ci sono modifiche non salvate. Uscire senza salvarle?'))) return
		onclose()
	}

	const shown = $derived(items.flatMap((i) => { const ex = m.exById.get(i.exercise); return ex ? [{ item: i, ex }] : [] }))
	const set = (exercise: string, next: TemplateItem) => (items = items.map((i) => (i.exercise === exercise ? next : i)))

	// ---- fogli ----
	let picking = $state(false)
	let replacing = $state<Ex | null>(null)
	let menuFor = $state<Ex | null>(null)
	let restFor = $state<Ex | null>(null)
	let noteFor = $state<Ex | null>(null)
	let noteText = $state('')
	let supersetFor = $state<Ex | null>(null)
	let reordering = $state(false)
	let muscleDetailFor = $state<Ex | null>(null)
	const itemOf = (ex: Ex) => items.find((i) => i.exercise === ex.uuid)

	function added(exs: Ex[]) {
		const fresh = exs.filter((e) => !items.some((i) => i.exercise === e.uuid))
		items = [...items, ...fresh.map((e) => withRows(blankItem(e.uuid), [nextRow([])]))]
	}
	function replaced(ex: Ex) {
		if (items.some((i) => i.exercise === ex.uuid)) { toast(t('È già in lista.')); return }
		items = replaceItem(items, replacing!.uuid, ex.uuid)
	}
	function reorder(order: string[]) {
		const by = new Map(items.map((i) => [i.exercise, i]))
		const known = new Set(order)
		items = [...order.flatMap((id) => (by.get(id) ? [by.get(id)!] : [])), ...items.filter((i) => !known.has(i.exercise))]
	}
	function setRest(ex: Ex, v: 'off' | 'default' | number) {
		const { rest: _r, ...rest } = itemOf(ex)!
		set(ex.uuid, v === 'default' ? rest : { ...rest, rest: v === 'off' ? 0 : v })
	}
	function setNote(ex: Ex, text: string) {
		const { note: _n, ...rest } = itemOf(ex)!
		set(ex.uuid, text.trim() ? { ...rest, note: text.trim() } : rest)
	}
	const restLabel = (i: TemplateItem) => (i.rest === undefined ? t('Generale') : i.rest === 0 ? t('spento') : clock(i.rest))

	// serie, ripetizioni e peso tornano vuoti: restano gli esercizi (utile quando il giorno nasce da un allenamento)
	const reset = () => { items = items.map((i) => withRows(i, [])) }

	function save() {
		if (!name.trim()) return
		if (tpl && !dirty) { onclose(); return }
		// `$state.snapshot`: l'oggetto nello stato è un proxy, e a IndexedDB servono dati semplici
		const id = saveTemplate(tpl?.uuid ?? null, name, $state.snapshot(items) as TemplateItem[], hidden, icon, { program, weekday: prog?.useDays ? weekday : -1 })
		onsaved?.(id)
		onclose()
	}
	function remove() {
		if (!tpl || !confirm(t('Eliminare questo giorno? Gli allenamenti già fatti restano.'))) return
		deleteTemplate(tpl.uuid)
		onclose()
	}
</script>

<Sheet title={tpl ? t('Giorno') : t('Nuovo giorno')} onclose={leave}>
	{#snippet action()}<button class="btn primary small" onclick={save} disabled={!name.trim()}>{t('Salva')}</button>{/snippet}
	<div class="stack">
		<label class="field"><span>{t('Nome')}</span><input class="input" bind:value={name} placeholder={t('es. Push 1')} maxlength="80" /></label>

		{#if m.programs.length > 1}
			<div class="field"><span class="sec-title" style="margin:0 4px 6px">{t('Scheda')}</span>
				<div class="chips">{#each m.programs as p (p.uuid)}<button class="chip" class:on={program === p.uuid} onclick={() => (program = p.uuid)}>{p.name}</button>{/each}</div></div>
		{/if}
		{#if prog?.useDays}
			<div class="field"><span class="sec-title" style="margin:0 4px 6px">{t('Giorno della settimana')}</span>
				<div class="chips">
					<button class="chip" class:on={weekday === -1} onclick={() => (weekday = -1)}>{t('Nessuno')}</button>
					{#each [0, 1, 2, 3, 4, 5, 6] as d}<button class="chip" class:on={weekday === d} onclick={() => (weekday = d)}>{weekdayName(d)}</button>{/each}
				</div></div>
		{/if}
		<div class="field">
			<span class="sec-title" style="margin:0 4px 6px">{t('Icona')}</span>
			<div class="chips">
				<button class="chip" class:on={icon === ''} onclick={() => (icon = '')} style="padding:0 12px;gap:6px;display:inline-flex;align-items:center"><TemplateIconView icon="" {name} size={22} />{t('Automatica')}</button>
				{#each MUSCLE_GROUPS as g}
					<button class="chip" class:on={icon === `muscle:${g}`} onclick={() => (icon = `muscle:${g}`)} aria-label={g} style="padding:0 8px"><TemplateIconView icon={`muscle:${g}`} size={24} /></button>
				{/each}
				{#each QUICK as ic}
					<button class="chip" class:on={icon === ic} onclick={() => (icon = ic)} aria-label={ic} style="padding:0 10px"><Icon name={ic} size={20} /></button>
				{/each}
				<button class="chip" onclick={() => (allIcons = true)}>{t('Tutte')}</button>
			</div>
		</div>

		{#if items.length}<button class="btn small" style="align-self:flex-start" onclick={reset}>{t('Azzera i campi')}</button>{/if}

		{#each shown as { item, ex } (ex.uuid)}
			<div class="card ex" class:hasss={item.superset !== undefined} style:--ss={item.superset !== undefined ? ssColor(item.superset) : 'transparent'}>
				<CardBackground {ex} />
				<div class="content">
					<div class="head">
						{#if ex.figure.muscles.length}
							<button class="fig" onclick={() => (muscleDetailFor = ex)} aria-label={t('Mappa muscolare')}><FigThumb muscles={ex.figure.muscles} view={ex.figure.view} group={ex.muscleGroup} size={44} /></button>
						{/if}
						<div class="grow">
							<b class="name ellipsis" style:color="var(--{ex.muscleGroup})">{ex.name}</b>
							{#if item.superset !== undefined}<span class="tiny" style:color={ssColor(item.superset)} style="font-weight:800;letter-spacing:.06em">{t('SUPERSET')} {item.superset}</span>{/if}
						</div>
						<button class="icon-btn" onclick={() => (menuFor = ex)} aria-label={t('Altro')}><Icon name="more" /></button>
					</div>
					{#if item.note}<button class="note small" onclick={() => { noteText = item.note ?? ''; noteFor = ex }}>{item.note}</button>{/if}
					<button class="restline small" onclick={() => (restFor = ex)} aria-label={t('Cambia il recupero')}><Icon name="timer" size={14} />{t('Recupero')}: <b class="num">{restLabel(item)}</b></button>
					<PlanTable {ex} {item} onchange={(next) => set(ex.uuid, next)} />
				</div>
			</div>
		{/each}

		<button class="btn block" onclick={() => (picking = true)}><Icon name="plus" size={20} />{t('Aggiungi esercizio')}</button>
		{#if shown.length > 1}<button class="btn block" onclick={() => (reordering = true)}><Icon name="list" size={20} />{t('Riordina')}</button>{/if}
		<label class="row between card"><span>{t('Nascondi agli amici')}</span><input class="toggle" type="checkbox" bind:checked={hidden} /></label>
		{#if tpl}<button class="btn danger block" onclick={remove}><Icon name="trash" size={18} />{t('Elimina giorno')}</button>{/if}
	</div>
</Sheet>

{#if allIcons}<IconPicker current={icon} onpick={(i) => (icon = i)} onclose={() => (allIcons = false)} />{/if}
{#if picking}<ExercisePicker focus={new Set()} stats={false} onclose={() => (picking = false)} onpickmany={added} />{/if}
{#if replacing}<ExercisePicker focus={new Set()} stats={false} onclose={() => (replacing = null)} onpick={replaced} />{/if}
{#if muscleDetailFor}<MuscleDetailSheet ex={muscleDetailFor} onclose={() => (muscleDetailFor = null)} />{/if}
{#if reordering}
	<ReorderSheet names={shown.map((s) => ({ id: s.ex.uuid, name: s.ex.name }))} onorder={reorder} onclose={() => (reordering = false)} />
{/if}
{#if menuFor}
	{@const ex = menuFor}
	<Sheet title={ex.name} onclose={() => (menuFor = null)}>
		<div class="stack">
			<button class="btn block" onclick={() => { restFor = ex; menuFor = null }}><Icon name="timer" size={18} />{t('Recupero')}</button>
			<button class="btn block" onclick={() => { noteText = itemOf(ex)?.note ?? ''; noteFor = ex; menuFor = null }}><Icon name="edit" size={18} />{itemOf(ex)?.note ? t('Modifica note') : t('Aggiungi nota')}</button>
			{#if shown.length > 1}<button class="btn block" onclick={() => { supersetFor = ex; menuFor = null }}><Icon name="repeat" size={18} />{itemOf(ex)?.superset !== undefined ? t('Superset') : t('Aggiungi a superset')}</button>{/if}
			<button class="btn block" onclick={() => { replacing = ex; menuFor = null }}><Icon name="repeat" size={18} />{t('Sostituisci')}</button>
			<button class="btn danger block" onclick={() => { items = removeItem(items, ex.uuid); menuFor = null }}><Icon name="trash" size={18} />{t('Togli dalla lista')}</button>
		</div>
	</Sheet>
{/if}
{#if restFor}
	{@const ex = restFor}
	{@const cur = itemOf(ex)?.rest}
	<RestSheet name={ex.name} general={m.settings.restSeconds} current={cur === undefined ? 'default' : cur === 0 ? 'off' : cur} onpick={(v) => setRest(ex, v)} onclose={() => (restFor = null)} />
{/if}
{#if noteFor}
	{@const ex = noteFor}
	<Sheet title={ex.name} onclose={() => (noteFor = null)}>
		{#snippet action()}<button class="btn primary small" onclick={() => { setNote(ex, noteText); noteFor = null }}>{t('Salva')}</button>{/snippet}
		<div class="stack">
			<p class="small muted">{t('Resta nel giorno della scheda da cui parte l\'allenamento.')}</p>
			<textarea class="textarea" bind:value={noteText} maxlength="500" placeholder={t('Scrivi una nota')} aria-label={t('Nota')}></textarea>
		</div>
	</Sheet>
{/if}
{#if supersetFor}
	{@const ex = supersetFor}
	<SupersetSheet exercise={ex.uuid} items={shown.map((s) => s.item)} onjoin={(ids) => (items = joinSuperset(items, ids))} onleave={() => (items = leaveSuperset(items, ex.uuid))} onclose={() => (supersetFor = null)} />
{/if}

<style>
	.ex { position: relative; overflow: hidden; padding: var(--s-m); }
	.ex.hasss { border-left: 4px solid var(--ss); }
	.content { position: relative; z-index: 1; display: flex; flex-direction: column; gap: var(--s-s); }
	.head { display: flex; align-items: center; gap: var(--s-m); }
	.fig { background: none; border: 0; padding: 0; flex: none; }
	.name { display: block; font-size: var(--fs-title); font-weight: 800; letter-spacing: -0.02em; line-height: 1.2; }
	.note { display: block; text-align: left; background: none; border: 0; padding: 0; color: var(--text-2); }
	.restline { display: inline-flex; align-items: center; gap: var(--s-xs); align-self: flex-start; min-height: 32px; padding: 0 var(--s-s); border-radius: var(--r-xs); border: 0; background: var(--card-strong); color: var(--accent); }
</style>
