<script lang="ts">
	import type { CatalogEntry } from '@common/catalog.ts'
	import { estimateMinutes, type Program } from '@common/programs.ts'
	import { savePreset } from '../lib/actions.ts'
	import { entryName, loadCatalog } from '../lib/catalog.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { GOAL_NAMES, LEVEL_NAMES, PROGRAM_EQUIPMENT_NAMES, dayName, loadPrograms, programText, setsText, warmupText } from '../lib/programs.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import FigThumb from '../components/FigThumb.svelte'
	import Icon from '../components/Icon.svelte'
	import TemplateIconView from '../components/TemplateIcon.svelte'

	let { id }: { id: string } = $props()
	let programs = $state<Program[] | null>(null)
	let catalog = $state<CatalogEntry[]>([])
	let failed = $state(false)
	Promise.all([loadPrograms(), loadCatalog()]).then(([p, c]) => { programs = p; catalog = c }, () => (failed = true))

	const p = $derived(programs?.find((x) => x.id === id))
	const byId = $derived(new Map(catalog.map((e) => [e.id, e])))
	let saving = $state(false)
	/** I giorni già salvati da questa pagina: il tasto lo dice e non lo rifà per sbaglio. */
	let saved = $state<number[]>([])

	async function saveAll() {
		if (!p || saving) return
		saving = true
		try {
			const r = await savePreset(p)
			toast(tn(r.days.length, 'Programma salvato: 1 giorno.', 'Programma salvato: {0} giorni.'), 2600, 'check')
			go('allenamento') // `saving` resta acceso: un secondo tocco prima del cambio pagina creerebbe una scheda doppia
		} catch (e) { saving = false; throw e }
	}
	async function saveDay(i: number) {
		if (!p || saving) return
		saving = true
		try {
			await savePreset(p, i)
			saved = [...saved, i]
			toast(t('Giorno salvato fra i tuoi.'), 2600, 'check')
		} finally { saving = false }
	}
</script>

<main class="screen no-tabs" use:stagger={p || failed}>
	<div class="bar">
		<button class="icon-btn" onclick={() => back('allenamento/esplora')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small ellipsis">{p ? programText(p).name : t('Esplora')}</h1>
		<span style="width:40px"></span>
	</div>

	{#if failed}
		<div class="empty">{t('I programmi non si caricano: serve la connessione.')}</div>
	{:else if !programs}
		<div class="empty">…</div>
	{:else if !p}
		<div class="empty">{t('Programma non trovato.')}</div>
	{:else}
		<p class="muted" style="margin:0 var(--s-xs) var(--s-m)">{programText(p).description}</p>
		<div class="row wrap tags">
			<span class="badge accent">{LEVEL_NAMES[p.level]}</span>
			<span class="badge">{GOAL_NAMES[p.goal]}</span>
			<span class="badge">{PROGRAM_EQUIPMENT_NAMES[p.equipment]}</span>
			<span class="badge">{tn(p.daysPerWeek, '1 giorno a settimana', '{0} giorni a settimana')}</span>
		</div>
		<button class="btn primary block" style="margin-top:var(--s-l)" onclick={saveAll} disabled={saving}>{t('Salva il programma')}</button>
		<p class="small faint" style="margin:var(--s-s) var(--s-xs) 0">{t('Crea una scheda con questi giorni. Gli esercizi che hai già restano i tuoi, gli altri si aggiungono dal catalogo. I pesi li scegli tu.')}</p>

		{#each p.days as d, i}
			<div class="row between sec-row">
				<div class="sec-title row" style="gap:var(--s-s)"><span class="ti"><TemplateIconView icon={d.icon ?? ''} name={dayName(d)} size={18} /></span>{dayName(d)}</div>
				<span class="small muted">{tn(estimateMinutes(d), '1 min', '{0} min')}</span>
			</div>
			<div class="card list">
				{#each d.items as it}
					{@const e = byId.get(it.catalog)}
					<div class="item" class:ss={it.superset !== undefined}>
						{#if e}<FigThumb muscles={e.muscles} view={e.view} group={e.group} size={44} />{:else}<span style="width:44px;flex:none"></span>{/if}
						<div class="grow">
							<b class="ellipsis" style="display:block">{e ? entryName(e) : it.catalog}</b>
							<span class="small muted">{warmupText(it)}</span>
						</div>
						<div class="col">
							<span class="num">{setsText(it)}</span>
							{#if it.superset !== undefined}<span class="badge accent">{t('Superset')} {it.superset}</span>{/if}
						</div>
					</div>
				{/each}
			</div>
			<button class="btn block" style="margin-top:var(--s-s)" onclick={() => saveDay(i)} disabled={saving || saved.includes(i)}>
				{#if saved.includes(i)}<Icon name="check" size={18} />{t('Salvato')}{:else}{t('Salva solo questo giorno')}{/if}
			</button>
		{/each}
	{/if}
</main>

<style>
	.tags { gap: var(--s-xs); flex-wrap: wrap; }
	.ti { width: 28px; height: 28px; border-radius: var(--r-xs); display: grid; place-items: center; background: rgba(var(--accent-rgb), .16); color: var(--accent); flex: none; }
	.col { display: flex; flex-direction: column; align-items: flex-end; gap: var(--s-xs); flex: none; }
	.item.ss { border-left: 3px solid var(--accent); padding-left: var(--s-s); }
</style>
