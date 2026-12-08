<script lang="ts">
	import { PROGRAM_CATEGORIES, PROGRAM_EQUIPMENT, PROGRAM_GOALS, PROGRAM_LEVELS, type Program, type ProgramCategory, type ProgramEquipment, type ProgramGoal, type ProgramLevel } from '@common/programs.ts'
	import { t, tn } from '../lib/i18n.ts'
	import { CATEGORY_NAMES, GOAL_NAMES, LEVEL_NAMES, PROGRAM_EQUIPMENT_NAMES, loadPrograms, programText } from '../lib/programs.ts'
	import { back, go } from '../lib/router.svelte.ts'
	import { stagger } from '../lib/fx.ts'
	import CoachCard from '../components/CoachCard.svelte'
	import Icon from '../components/Icon.svelte'

	/** «Esplora»: i programmi pronti, da filtrare per categoria, livello, obiettivo e attrezzatura. Si apre uno per vedere i giorni e salvarlo. */
	let all = $state<Program[] | null>(null)
	let failed = $state(false)
	loadPrograms().then((l) => (all = l), () => (failed = true))

	let category = $state<'' | ProgramCategory>('')
	let level = $state<'' | ProgramLevel>('')
	let goal = $state<'' | ProgramGoal>('')
	let equipment = $state<'' | ProgramEquipment>('')
	const filtering = $derived(!!(category || level || goal || equipment))
	const reset = () => { category = ''; level = ''; goal = ''; equipment = '' }

	// le categorie che esistono davvero nei dati, nell'ordine di sempre
	const categories = $derived(PROGRAM_CATEGORIES.filter((c) => all?.some((p) => p.category.includes(c))))
	const list = $derived((all ?? []).filter((p) => (!category || p.category.includes(category)) && (!level || p.level === level) && (!goal || p.goal === goal) && (!equipment || p.equipment === equipment)))
</script>

{#snippet row(label: string, values: readonly string[], names: Record<string, string>, current: string, pick: (v: string) => void)}
	<div class="fgroup">
		<span class="tiny faint">{label}</span>
		<div class="chips" role="group" aria-label={label}>
			<button class="chip" class:on={current === ''} onclick={() => pick('')}>{t('Tutti')}</button>
			{#each values as v}<button class="chip" class:on={current === v} onclick={() => pick(v)}>{names[v]}</button>{/each}
		</div>
	</div>
{/snippet}

<main class="screen no-tabs" use:stagger={all || failed}>
	<div class="bar">
		<button class="icon-btn" onclick={() => back('allenamento')} aria-label={t('Indietro')}><Icon name="left" /></button>
		<h1 class="small">{t('Esplora')}</h1>
		<span style="width:40px"></span>
	</div>

	{#if failed}
		<div class="empty">{t('I programmi non si caricano: serve la connessione.')}</div>
	{:else if !all}
		<div class="empty">…</div>
	{:else}
		<p class="muted small" style="margin:0 4px var(--s-m)">{t('Programmi pronti da salvare fra i tuoi: li trovi in Allenamento, con i tuoi pesi da scegliere.')}</p>
		<div style="margin-bottom:var(--s-l)"><CoachCard /></div>
		<div class="stack">
			{@render row(t('Categoria'), categories, CATEGORY_NAMES, category, (v) => (category = v as typeof category))}
			{@render row(t('Livello'), PROGRAM_LEVELS, LEVEL_NAMES, level, (v) => (level = v as typeof level))}
			{@render row(t('Obiettivo'), PROGRAM_GOALS, GOAL_NAMES, goal, (v) => (goal = v as typeof goal))}
			{@render row(t('Attrezzatura'), PROGRAM_EQUIPMENT, PROGRAM_EQUIPMENT_NAMES, equipment, (v) => (equipment = v as typeof equipment))}
		</div>

		<div class="row between sec-row">
			<div class="sec-title">{tn(list.length, '1 programma', '{0} programmi')}</div>
			{#if filtering}<button class="link small" onclick={reset}>{t('Azzera i filtri')}</button>{/if}
		</div>
		<div class="stack">
			{#each list as p (p.id)}
				<button class="card prog" onclick={() => go(`allenamento/esplora/${p.id}`)}>
					<div class="row between"><b class="ellipsis">{programText(p).name}</b><Icon name="right" size={20} /></div>
					<div class="small muted desc">{programText(p).description}</div>
					<div class="row wrap tags">
						<span class="badge accent">{LEVEL_NAMES[p.level]}</span>
						<span class="badge">{GOAL_NAMES[p.goal]}</span>
						<span class="badge">{PROGRAM_EQUIPMENT_NAMES[p.equipment]}</span>
						<span class="badge">{tn(p.daysPerWeek, '1 giorno a settimana', '{0} giorni a settimana')}</span>
					</div>
				</button>
			{/each}
		</div>
		{#if !list.length}
			<div class="empty">{t('Nessun programma con questi filtri.')}<div style="margin-top:var(--s-m)"><button class="btn small" onclick={reset}>{t('Azzera i filtri')}</button></div></div>
		{/if}
	{/if}
</main>

<style>
	.fgroup { display: flex; flex-direction: column; gap: var(--s-xs); }
	.fgroup .tiny { margin: 0 var(--s-xs); text-transform: uppercase; letter-spacing: .06em; }
	.prog { text-align: left; color: inherit; display: block; width: 100%; }
	.prog .desc { display: -webkit-box; -webkit-line-clamp: 2; line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; margin-top: var(--s-xs); }
	.tags { gap: var(--s-xs); margin-top: var(--s-s); flex-wrap: wrap; }
</style>
