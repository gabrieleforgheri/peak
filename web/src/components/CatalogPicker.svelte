<script lang="ts">
	import { searchCatalog, type CatalogEntry } from '@common/catalog.ts'
	import { MUSCLE_GROUPS, type MuscleGroup } from '@common/docs.ts'
	import { entryName, entryOther, loadCatalog } from '../lib/catalog.ts'
	import { GROUP_NAMES } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { isFiltering, noFilter, passes, recentExercises } from '../lib/filters.ts'
	import { go } from '../lib/router.svelte.ts'
	import ExFilters from './ExFilters.svelte'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'
	import Tip from './Tip.svelte'

	/**
	 * Prima il gruppo muscolare, poi la ricerca in quel gruppo, con i filtri per attrezzo e muscolo. `onpick(null, gruppo)` = lo aggiungi a mano,
	 * fuori dal catalogo. `stats`: accanto a quelli che hai già, l'icona che apre la pagina dell'esercizio (solo dove andarsene non perde nulla).
	 */
	let { title = t('Scegli il macchinario'), custom = true, group = null, wizard = false, stats = false, onpick, onclose }: {
		title?: string; custom?: boolean; group?: MuscleGroup | null; wizard?: boolean; stats?: boolean; onpick: (entry: CatalogEntry | null, group: MuscleGroup, typed?: string) => void; onclose: () => void
	} = $props()
	let grp = $state<MuscleGroup | null>(group)

	let all = $state<CatalogEntry[] | null>(null)
	let failed = $state(false)
	let query = $state('')
	loadCatalog().then((l) => (all = l), () => (failed = true))

	let filter = $state(noFilter())
	const mine = $derived(new Map(getModel().exercises.filter((e) => !e.isArchived && e.catalog).map((e) => [e.catalog, e])))
	const owned = $derived(new Set(getModel().exercises.filter((e) => !e.isArchived).map((e) => e.catalog)))
	const found = $derived(all && grp ? searchCatalog(all, query, 1000, grp).filter((e) => passes(filter, e.equipment, e.muscles)) : [])
	// i tuoi usati di recente, in cima quando non cerchi: sono le voci del catalogo del gruppo che hai già fatto
	const recent = $derived.by(() => {
		if (!all || !grp || query.trim()) return []
		const byId = new Map(all.map((e) => [e.id, e]))
		return recentExercises(getModel(), (e) => !!e.catalog && e.muscleGroup === grp && passes(filter, e.equipment, e.figure.muscles))
			.flatMap((e) => { const c = byId.get(e.catalog); return c ? [c] : [] })
	})
	const results = $derived(recent.length ? found.filter((e) => !recent.includes(e)) : found)
	const narrowed = $derived(isFiltering(filter))

	// i suggerimenti della prima volta (solo nella creazione passo per passo): uno per passo, finché non hai nessun macchinario
	let tipsDone = $state<number[]>([])
	const tipStep = $derived(grp ? 2 : 1)
	const tipsOn = $derived(wizard && !getModel().settings.machineTipsSeen && getModel().exercises.length === 0 && !tipsDone.includes(tipStep))
</script>

{#snippet entryRow(e: CatalogEntry, i: number)}
	<div class="pick">
		<button class="item" data-tour={i === 0 ? 'tip-list' : undefined} onclick={() => onpick(e, e.group)}>
			<span style="width:10px;height:10px;border-radius:50%;flex:none;background:var(--{e.group})"></span>
			<div class="grow ellipsis"><div style="font-weight:600">{entryName(e)}</div><div class="small muted ellipsis">{entryOther(e)}</div></div>
			{#if owned.has(e.id)}<span class="small faint">{t('Ce l\'hai già')}</span>{/if}
		</button>
		{#if stats && mine.get(e.id)}<button class="icon-btn" onclick={() => go(`macchinari/${mine.get(e.id)!.uuid}`)} aria-label={t('Statistiche di {0}', entryName(e))}><Icon name="chart" /></button>{/if}
	</div>
{/snippet}

<Sheet {title} {onclose}>
	{#if !grp}
		<div class="stack">
			<p class="muted small" style="margin:0 4px">{wizard ? t('Passo 1 di 3 · Che muscoli lavora?') : t('Che muscoli lavora?')}</p>
			<div class="tiles" data-tour="tip-group">
				{#each MUSCLE_GROUPS as g}
					<button class="chip" onclick={() => (grp = g)} style="min-height:56px;border-radius:14px;color:var(--{g})">{GROUP_NAMES[g]}</button>
				{/each}
			</div>
		</div>
	{:else}
	<div class="stack">
		{#if wizard}<p class="muted small" style="margin:0 4px">{t('Passo 2 di 3 · Scegli il macchinario')}</p>{/if}
		<div class="row between"><button class="chip" onclick={() => { grp = null; query = ''; filter = noFilter() }}><span style="color:var(--{grp})">{GROUP_NAMES[grp]}</span> · {t('Cambia')}</button></div>
		<div style="position:relative">
			<!-- svelte-ignore a11y_autofocus -->
			<input class="input" style="padding-left:40px" type="search" placeholder={t('Cerca nel catalogo')} bind:value={query} autofocus />
			<span style="position:absolute;left:12px;top:12px;color:var(--text-3)"><Icon name="search" size={22} /></span>
		</div>
		{#if failed}
			<div class="empty">{t('Il catalogo non si carica: serve la connessione.')}</div>
		{:else if !all}
			<div class="empty">…</div>
		{:else}
			<ExFilters bind:filter />
			{#if recent.length}
				<div class="sec-title" style="margin:4px 0 0">{t('Usati di recente')}</div>
				<div class="card list">{#each recent as e (e.id)}{@render entryRow(e, -1)}{/each}</div>
				{#if results.length}<div class="sec-title" style="margin:4px 0 0">{t('Tutti')}</div>{/if}
			{/if}
			{#if results.length}<div class="card list">{#each results as e, i (e.id)}{@render entryRow(e, i)}{/each}</div>{/if}
			{#if !results.length && !recent.length}
				<div class="empty">
					{narrowed ? t('Nessun esercizio con questi filtri.') : t('Nessun risultato.')}
					{#if narrowed}<div style="margin-top:var(--s-m)"><button class="btn small" onclick={() => (filter = noFilter())}>{t('Azzera i filtri')}</button></div>{/if}
				</div>
			{/if}
			{#if custom}
				<button class="btn block" onclick={() => onpick(null, grp!, query.trim().slice(0, 80))}>{t('Non c\'è: crea un macchinario personalizzato')}</button>
				<p class="small faint">{t('Scegli il più vicino se puoi: solo i macchinari del catalogo entrano nelle classifiche con gli amici.')}</p>
			{/if}
		{/if}
	</div>
	{/if}
	{#if tipsOn}
		{#if tipStep === 1}
			<Tip target='[data-tour="tip-group"]' title={t('Il gruppo')} text={t('Parti dal gruppo muscolare: tocca quello che alleni.')} onnext={() => tipsDone.push(1)} />
		{:else}
			<Tip target='[data-tour="tip-list"]' title={t('Scegli dalla lista')} text={t('Tocca il tuo macchinario. Solo quelli del catalogo entrano nelle classifiche con gli amici; se non c\'è, in fondo lo crei tu.')} onnext={() => tipsDone.push(2)} />
		{/if}
	{/if}
</Sheet>

<style>
	/* la voce e, accanto, l'icona delle statistiche: due pulsanti, non uno dentro l'altro */
	.pick { display: flex; align-items: center; gap: var(--s-s); padding: var(--s-s) 0; }
	.pick .item { padding: 0; flex: 1; min-width: 0; width: auto; }
	.pick:first-child { padding-top: 0; } .pick:last-child { padding-bottom: 0; }
</style>
