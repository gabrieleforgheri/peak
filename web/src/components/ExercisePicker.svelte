<script lang="ts">
	import { tick } from 'svelte'
	import { searchCatalog, type CatalogEntry } from '@common/catalog.ts'
	import { MUSCLE_GROUPS, type MuscleGroup } from '@common/docs.ts'
	import { addCatalogExercise } from '../lib/actions.ts'
	import { entryName, entryOther, exMatches, loadCatalog } from '../lib/catalog.ts'
	import { GROUP_NAMES, W } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import type { Ex } from '../lib/types.ts'
	import { isFiltering, noFilter, passes, recentExercises } from '../lib/filters.ts'
	import { go } from '../lib/router.svelte.ts'
	import ExerciseEditor from './ExerciseEditor.svelte'
	import ExFilters from './ExFilters.svelte'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'
	import Thumb from './Thumb.svelte'

	/** Con `onpickmany` si segnano più voci e si aggiungono con un tocco (la lista dell'allenamento); senza, un tocco sceglie e chiude.
	 *  `stats`: l'icona che apre la pagina dell'esercizio; si toglie dove uscire dalla pagina farebbe perdere ciò che si sta scrivendo. */
	let { focus, onpick, onpickmany, onclose, stats = true }: { focus: Set<MuscleGroup>; onpick?: (ex: Ex) => void; onpickmany?: (exs: Ex[]) => void; onclose: () => void; stats?: boolean } = $props()
	const m = getModel()
	let query = $state('')
	let all = $state(false)
	let creating = $state(false)
	let filter = $state(noFilter())

	const filtering = $derived(focus.size > 0 && !all)
	const pool = $derived(m.exercises.filter((e) => !e.isArchived && (!filtering || focus.has(e.muscleGroup))))
	const searching = $derived(query.trim().length > 0)
	const narrowed = $derived(isFiltering(filter))
	const list = $derived(pool.filter((e) => exMatches(e, query) && passes(filter, e.equipment, e.figure.muscles)))

	// il catalogo: solo i macchinari che non hai già, con lo stesso filtro per gruppo dei tuoi
	let catalog = $state<CatalogEntry[]>([])
	loadCatalog().then((l) => (catalog = l), () => {})
	const owned = $derived(new Set(m.exercises.filter((e) => !e.isArchived).map((e) => e.catalog)))
	// anche solo coi filtri: «tutto ciò che si fa coi manubri» mostra anche quello che non hai ancora
	const fromCatalog = $derived(searching || narrowed ? searchCatalog(catalog, query, 1000).filter((e) => !owned.has(e.id) && (!filtering || focus.has(e.group)) && passes(filter, e.equipment, e.muscles)).slice(0, 30) : [])
	// nel gestore del tocco il modello si ricalcola solo al tick dopo la scrittura
	const addFromCatalog = async (e: CatalogEntry) => { const id = addCatalogExercise(e); await tick(); const ex = getModel().exById.get(id); if (ex) { onpick?.(ex); onclose() } }

	// la scelta multipla: i tuoi macchinari per uuid, le voci del catalogo per id (si creano solo alla conferma)
	let marked = $state<string[]>([])
	const mark = (key: string) => (marked = marked.includes(key) ? marked.filter((k) => k !== key) : [...marked, key])
	const choose = (ex: Ex) => { if (onpickmany) mark(ex.uuid); else { onpick?.(ex); onclose() } }
	async function confirmMany() {
		const mine = marked.flatMap((k) => (m.exById.get(k) ? [k] : []))
		const fresh = marked.flatMap((k) => (catalog.find((c) => c.id === k && !m.exById.has(k)) ? [catalog.find((c) => c.id === k)!] : []))
		const made = fresh.map((c) => addCatalogExercise(c))
		if (made.length) await tick()
		const model = getModel()
		onpickmany?.([...mine, ...made].flatMap((id) => (model.exById.get(id) ? [model.exById.get(id)!] : [])))
		onclose()
	}

	// i più usati di recente, dentro gli stessi limiti di gruppo e di filtri
	const recent = $derived(recentExercises(m, (e) => (!filtering || focus.has(e.muscleGroup)) && passes(filter, e.equipment, e.figure.muscles)))
	const groups = $derived(MUSCLE_GROUPS.map((g) => ({ g, items: list.filter((e) => e.muscleGroup === g) })).filter((x) => x.items.length))
</script>

{#snippet exRow(ex: Ex)}
	<div class="pick">
		<button class="item" onclick={() => choose(ex)} aria-pressed={onpickmany ? marked.includes(ex.uuid) : undefined}><Thumb {ex} /><div class="grow ellipsis" style="font-weight:600">{ex.name}</div>{#if ex.best && !onpickmany}<span class="num muted">{W(ex.best.weight)}</span>{/if}{#if onpickmany}<span class="chk" class:on={marked.includes(ex.uuid)}>{#if marked.includes(ex.uuid)}<Icon name="check" size={16} />{/if}</span>{/if}</button>
		{#if stats}<button class="icon-btn" onclick={() => go(`macchinari/${ex.uuid}`)} aria-label={t('Statistiche di {0}', ex.name)}><Icon name="chart" /></button>{/if}
	</div>
{/snippet}

<Sheet title={t('Scegli esercizio')} {onclose}>
	{#snippet action()}<button class="icon-btn" onclick={() => (creating = true)} aria-label={t('Nuovo macchinario')}><Icon name="plus" /></button>{/snippet}
	<div class="stack">
		<div style="position:relative">
			<input class="input" style="padding-left:40px" type="search" placeholder={t('Cerca macchinario')} bind:value={query} />
			<span style="position:absolute;left:12px;top:12px;color:var(--text-3)"><Icon name="search" size={22} /></span>
		</div>
		<ExFilters bind:filter />
		{#if !searching && recent.length}
			<div class="sec-title" style="margin:4px 0 0">{t('Usati di recente')}</div>
			<div class="card list">
				{#each recent as ex (ex.uuid)}
					{@render exRow(ex)}
				{/each}
			</div>
		{/if}
		{#each groups as { g, items }}
			<div class="sec-title" style="margin:4px 0 0;color:var(--{g})">{GROUP_NAMES[g]}</div>
			<div class="card list">
				{#each items as ex (ex.uuid)}
					{@render exRow(ex)}
				{/each}
			</div>
		{/each}
		{#if fromCatalog.length}
			<div class="sec-title" style="margin:4px 0 0">{t('Dal catalogo')}</div>
			<div class="card list">
				{#each fromCatalog as e (e.id)}
					<button class="item" onclick={() => (onpickmany ? mark(e.id) : addFromCatalog(e))} aria-pressed={onpickmany ? marked.includes(e.id) : undefined}>
						<span style="width:10px;height:10px;border-radius:50%;flex:none;background:var(--{e.group})"></span>
						<div class="grow ellipsis"><div style="font-weight:600">{entryName(e)}</div><div class="small muted ellipsis">{entryOther(e)} · {GROUP_NAMES[e.group]}</div></div>
						{#if onpickmany}<span class="chk" class:on={marked.includes(e.id)}>{#if marked.includes(e.id)}<Icon name="check" size={16} />{/if}</span>{:else}<span class="muted"><Icon name="plus" size={20} /></span>{/if}
					</button>
				{/each}
			</div>
		{/if}
		{#if !list.length && !fromCatalog.length}
			<div class="empty">
				{narrowed ? t('Nessun esercizio con questi filtri.') : t('Nessun risultato.')}
				{#if narrowed}<div style="margin-top:var(--s-m)"><button class="btn small" onclick={() => (filter = noFilter())}>{t('Azzera i filtri')}</button></div>{/if}
			</div>
		{/if}
		{#if focus.size > 0 && !all}<button class="btn block" onclick={() => (all = true)}>{t('Mostra tutti i macchinari')}</button>{/if}
		{#if onpickmany && marked.length}<div class="more"><button class="btn primary block" onclick={confirmMany}>{marked.length === 1 ? t('Aggiungi 1 esercizio') : t('Aggiungi {0} esercizi', marked.length)}</button></div>{/if}
	</div>
</Sheet>
{#if creating}<ExerciseEditor name={query.trim()} onclose={() => (creating = false)} onsaved={(id) => { const e = getModel().exById.get(id); if (e) { if (onpickmany) { mark(id) } else { onpick?.(e); onclose() } } }} />{/if}

<style>
	.chk { width: 26px; height: 26px; border-radius: 50%; border: 2px solid var(--stroke-strong); display: grid; place-items: center; flex: none; color: var(--on-accent); }
	.chk.on { background: var(--accent); border-color: var(--accent); }
	.more { position: sticky; bottom: 0; padding-top: var(--s-s); background: linear-gradient(transparent, var(--bg) 30%); }
	/* la riga dell'esercizio e, accanto, l'icona delle statistiche: due pulsanti, non uno dentro l'altro */
	.pick { display: flex; align-items: center; gap: var(--s-s); padding: var(--s-s) 0; }
	.pick .item { padding: 0; flex: 1; min-width: 0; width: auto; }
	.pick:first-child { padding-top: 0; } .pick:last-child { padding-bottom: 0; }
</style>
