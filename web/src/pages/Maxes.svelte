<script lang="ts">
	import { MUSCLE_GROUPS, type MuscleGroup } from '@common/docs.ts'
	import { flip } from 'svelte/animate'
		import { patchExercise } from '../lib/actions.ts'
	import { exMatches } from '../lib/catalog.ts'
	import { deltaOf, warmupFor } from '../lib/derive.ts'
	import { setText } from '../lib/exstats.ts'
	import { GROUP_NAMES, W, delta, relDay, unitOf } from '../lib/fmt.ts'
	import { locale, t, tn } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import type { Ex } from '../lib/types.ts'
	import { move, rowIn, stagger } from '../lib/fx.ts'
	import ExerciseEditor from '../components/ExerciseEditor.svelte'
	import Icon from '../components/Icon.svelte'
	import Sheet from '../components/Sheet.svelte'
	import Thumb from '../components/Thumb.svelte'

	const m = $derived(getModel())
	let query = $state('')
	let filter = $state<MuscleGroup | null>(null)
	let creating = $state(false)
	let menu = $state<Ex | null>(null)

	const visible = $derived(m.exercises.filter((e) => !e.isArchived && (!filter || e.muscleGroup === filter) && exMatches(e, query)))
	const groups = $derived(MUSCLE_GROUPS.map((g) => ({ g, items: visible.filter((e) => e.muscleGroup === g) })).filter((x) => x.items.length))
	const active = $derived(m.exercises.filter((e) => !e.isArchived))
	const withMax = $derived(active.filter((e) => e.best).length)
	// fuori catalogo e non creati a mano di proposito: da collegare
	const unlinked = $derived(active.filter((e) => !e.catalog && !e.custom))

	// tenere premuto (o tasto destro) apre le azioni, al posto dello swipe di iOS
	let pressTimer: ReturnType<typeof setTimeout> | undefined
	let longPressed = false
	function press(e: PointerEvent, ex: Ex) {
		longPressed = false
		clearTimeout(pressTimer)
		pressTimer = setTimeout(() => { longPressed = true; menu = ex }, 520)
	}
	const release = () => clearTimeout(pressTimer)
	function open(ex: Ex) { if (!longPressed) go(`macchinari/${ex.uuid}`) }

	function sub(ex: Ex): string {
		if (!ex.best) return t('Nessun massimale')
		const w = warmupFor(ex, m)[0]
		const first = w ? `${t('Risc.')} ${new Intl.NumberFormat(locale, { maximumFractionDigits: 2 }).format(w.weight)} ${unitOf(ex)} · ` : ''
		return first + relDay(ex.best.date)
	}
</script>

<main class="screen" use:stagger>
	<div class="bar">
		<h1>{t('Macchinari')}</h1>
		<button class="icon-btn" onclick={() => (creating = true)} aria-label={t('Nuovo macchinario')}><Icon name="plus" /></button>
	</div>

	{#if unlinked.length > 0}
		<div class="banner" style="align-items:flex-start"><Icon name="trophy" /><div class="grow"><b>{tn(unlinked.length, '1 macchinario fuori catalogo', '{0} macchinari fuori catalogo')}</b>{t('Aprine uno → Modifica → Collega: così entra nelle classifiche con gli amici.')}
			<div style="display:flex;flex-wrap:wrap;gap:8px;margin-top:8px">{#each unlinked as u (u.uuid)}<button class="chip" onclick={() => go(`macchinari/${u.uuid}`)}>{u.name}</button>{/each}</div></div></div>
	{/if}
	<div class="tools">
		<div class="find">
			<input class="input" style="padding-left:40px" type="search" placeholder={t('Cerca macchinario')} bind:value={query} />
			<span style="position:absolute;left:12px;top:12px;color:var(--text-3)"><Icon name="search" size={22} /></span>
		</div>
		<div class="chips">
			<button class="chip" class:on={filter === null} onclick={() => (filter = null)}>{t('Tutti')}</button>
			{#each MUSCLE_GROUPS as g}
				<button class="chip" class:on={filter === g} onclick={() => (filter = filter === g ? null : g)}>{GROUP_NAMES[g]}</button>
			{/each}
		</div>
	</div>

	{#if active.length === 0}
		<div class="empty"><div class="mid">{t('Aggiungi macchinario')}</div>{t('Tocca + per creare il primo.')}</div>
	{:else}
		{#each groups as { g, items }}
			<div class="sec-title" style="display:flex;justify-content:space-between"><span style="color:var(--{g})">{GROUP_NAMES[g]}</span><span>{items.length}</span></div>
			<div class="card list cells">
				{#each items as ex (ex.uuid)}
					<button class="item" animate:flip={move()} in:rowIn onclick={() => open(ex)} onpointerdown={(e) => press(e, ex)} onpointerup={release} onpointerleave={release} onpointercancel={release}
						oncontextmenu={(e) => { e.preventDefault(); menu = ex }}>
						<Thumb {ex} />
						<div class="grow">
							<div class="ellipsis" style="font-weight:600">{ex.name}</div>
							<div class="small muted ellipsis">{sub(ex)}</div>
						</div>
						{#if ex.best}
							<div style="text-align:right">
								<div class="num" style="font-weight:800;font-size:19px">{#if ex.measure}{setText(ex, ex.best)}{:else}{W(ex.best.weight, false, unitOf(ex))} <span class="small muted" style="font-weight:600">{unitOf(ex)} × {ex.best.reps}</span>{/if}</div>
								{#if deltaOf(ex) !== null}<span class="badge pos">{delta(deltaOf(ex)!)}</span>{/if}
							</div>
						{/if}
					</button>
				{/each}
			</div>
		{/each}
		{#if visible.length === 0}<div class="empty">{t('Nessun risultato.')}</div>{/if}
		<p class="faint small" style="text-align:center;margin-top:16px">{t('{0} macchinari con massimale su {1}', withMax, active.length)}</p>
	{/if}
</main>

{#if creating}<ExerciseEditor stats onclose={() => (creating = false)} onsaved={(id) => go(`macchinari/${id}`)} />{/if}
{#if menu}
	<Sheet title={menu.name} onclose={() => (menu = null)}>
		<div class="stack">
			<button class="btn block" onclick={() => { go(`macchinari/${menu!.uuid}`); menu = null }}>{t('Apri')}</button>
			<button class="btn block" onclick={() => { patchExercise(menu!.uuid, { isArchived: true }); menu = null }}><Icon name="archive" size={18} />{t('Archivia')}</button>
		</div>
	</Sheet>
{/if}

<style>
	.find { position: relative; margin-bottom: 10px; }
	.chips { margin-bottom: 6px; }
	/* schermi larghi: ricerca e filtri sulla stessa riga */
	@media (min-width: 900px) {
		.tools { display: flex; align-items: center; gap: 16px; margin-bottom: 4px; }
		.find { flex: 0 0 min(340px, 40%); margin-bottom: 0; }
		.tools .chips { flex: 1; min-width: 0; margin-bottom: 0; }
	}
</style>
