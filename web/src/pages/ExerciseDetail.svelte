<script lang="ts">
	import { hasOneRm, oneRepMax } from '@common/domain.ts'
	import { manualMax, setText } from '../lib/exstats.ts'
	import { GROUP_NAMES, W, dateLong, delta, toUnit, unitOf } from '../lib/fmt.ts'
	import { deltaOf } from '../lib/derive.ts'
	import { locale, t } from '../lib/i18n.ts'
	import { back } from '../lib/router.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import CardBackground from '../components/CardBackground.svelte'
	import EditMaxSheet from '../components/EditMaxSheet.svelte'
	import ExerciseEditor from '../components/ExerciseEditor.svelte'
	import ExHistory from '../components/ExHistory.svelte'
	import ExHowTo from '../components/ExHowTo.svelte'
	import ExSummary from '../components/ExSummary.svelte'
	import FigThumb from '../components/FigThumb.svelte'
	import Icon from '../components/Icon.svelte'
	import { animationUrl, hasAnimation, loadAnimations } from '../lib/animations.svelte.ts'
	import { stagger } from '../lib/fx.ts'

	let { id }: { id: string } = $props()
	const m = $derived(getModel())
	const ex = $derived(m.exById.get(id))
	loadAnimations()
	let gifBroken = $state(false)
	const gif = $derived(!!ex?.catalog && !gifBroken && hasAnimation(ex.catalog))
	let editing = $state(false)
	let updating = $state(false)

	// le tre schede: Riepilogo (andamento, record, ripetizioni), Storico (un allenamento per card), Come si fa (passaggi, muscoli, note)
	type Tab = 'riepilogo' | 'storico' | 'come'
	const TABS: [Tab, string][] = [['riepilogo', t('Riepilogo')], ['storico', t('Storico')], ['come', t('Come si fa')]]
	let tab = $state<Tab>('riepilogo')
	function tabKey(e: KeyboardEvent) {
		const i = TABS.findIndex(([k]) => k === tab)
		const to = e.key === 'ArrowRight' ? (i + 1) % TABS.length : e.key === 'ArrowLeft' ? (i + TABS.length - 1) % TABS.length : e.key === 'Home' ? 0 : e.key === 'End' ? TABS.length - 1 : -1
		if (to < 0) return
		e.preventDefault()
		tab = TABS[to][0]
		queueMicrotask(() => document.getElementById(`ex-tab-${tab}`)?.focus())
	}

	const nf = (v: number) => new Intl.NumberFormat(locale, { maximumFractionDigits: 2 }).format(v)
</script>

<main class="screen no-tabs wide page two" use:stagger>
	{#if !ex}
		<div class="bar span"><button class="icon-btn" onclick={() => back('macchinari')} aria-label={t('Indietro')}><Icon name="left" /></button></div>
		<div class="empty span">{t('Macchinario non trovato.')}</div>
	{:else}
		<div class="bar span">
			<button class="icon-btn" onclick={() => back('macchinari')} aria-label={t('Indietro')}><Icon name="left" /></button>
			<h1 class="small ellipsis">{ex.name}</h1>
			<button class="icon-btn" onclick={() => (editing = true)} aria-label={t('Modifica')}><Icon name="edit" /></button>
		</div>

		<div class="seg span" style="margin-bottom:var(--s-m)" role="tablist" aria-label={ex.name}>
			{#each TABS as [k, label]}
				<button role="tab" id="ex-tab-{k}" class:on={tab === k} aria-selected={tab === k} aria-controls="ex-panel" tabindex={tab === k ? 0 : -1} onclick={() => (tab = k)} onkeydown={tabKey}>{label}</button>
			{/each}
		</div>

		<!-- il pannello è esso stesso una griglia a due colonne, come la pagina: a sinistra il massimale, l'andamento e cosa fare, a destra record e storico -->
		<div class="page two span" id="ex-panel" role="tabpanel" aria-labelledby="ex-tab-{tab}">
			{#if tab === 'riepilogo'}
				<ExSummary {ex} {m}>
					{#snippet top()}
			<div class="card" style="--tint:var(--{ex.muscleGroup});position:relative;overflow:hidden">
				<CardBackground {ex} />
				<div class="card-content-wrap">
					<div class="row between" style="align-items:flex-start;gap:12px">
						<div class="grow" style="min-width:0">
							<div class="row wrap" style="gap:6px">
								<span class="badge" style="color:var(--{ex.muscleGroup});background:color-mix(in srgb, var(--{ex.muscleGroup}) 16%, transparent)">{GROUP_NAMES[ex.muscleGroup]}</span>
								{#if ex.limbs === 'one'}<span class="badge">{ex.muscleGroup === 'gambe' ? t('Una gamba') : t('Un braccio')}</span>{/if}
								{#if ex.perSide}<span class="badge">{t('Per lato')}</span>{/if}
								{#if (ex.barWeight ?? 0) > 0}<span class="badge">{t('Sbarra')} {nf(toUnit(ex.barWeight, unitOf(ex)))} {unitOf(ex)}</span>{/if}
								{#if (ex.barWeight ?? 0) > 0 && ex.weightDisplay === 'relative' && !ex.perSide}<span class="badge">{t('Dischi')}</span>{/if}
								{#if ex.best?.isAuto}<span class="badge">{t('da allenamento')}</span>{/if}
							</div>
							{#if ex.best}
								<div class="big num" style="margin-top:6px">{#if ex.measure}{setText(ex, ex.best)}{:else}{W(ex.best.weight, false, unitOf(ex))}<span class="mid muted"> {unitOf(ex)} × {ex.best.reps}</span>{/if}</div>
								<div class="small muted">{dateLong(ex.best.date)}
									{#if deltaOf(ex) !== null}<span class="badge pos" style="margin-left:6px">{delta(deltaOf(ex)!)}</span>{/if}
								</div>
								{#if ex.best.reps > 1 && hasOneRm(ex.measure)}<div class="small muted">≈ {W(oneRepMax(ex.best.weight, ex.best.reps), true, unitOf(ex))} {t('di 1RM stimato')}</div>{/if}
							{:else}
								<div class="mid" style="margin-top:6px">{t('Nessun massimale')}</div>
							{/if}
						</div>
		
						{#if ex.figure.muscles.length || gif}
							<button
								class="muscle-btn"
								onclick={() => (tab = 'come')}
								aria-label={t('Come si fa')}
							>
								{#if gif}
									<img class="gif" src={animationUrl(ex.catalog)} alt="" onerror={() => (gifBroken = true)} />
								{:else}
									<FigThumb muscles={ex.figure.muscles} view={ex.figure.view} group={ex.muscleGroup} size={68} />
								{/if}
								<span class="muscle-sub-label" style="color:var(--{ex.muscleGroup})">
									{t('Muscoli')} ↗
								</span>
							</button>
						{/if}
					</div>
					{#if manualMax(ex)}<button class="btn primary block" style="margin-top:14px" onclick={() => (updating = true)}>{t('Aggiorna massimale')}</button>{/if}
				</div>
			</div>
		
		
					{/snippet}
				</ExSummary>
			{:else if tab === 'storico'}
				<ExHistory {ex} {m} />
			{:else}
				<ExHowTo {ex} />
			{/if}
		</div>
	{/if}
</main>

{#if ex && editing}<ExerciseEditor id={ex.uuid} onclose={() => (editing = false)} ondeleted={() => back('macchinari')} />{/if}
{#if ex && updating}<EditMaxSheet {ex} onclose={() => (updating = false)} />{/if}

<style>
	.card-content-wrap { position: relative; z-index: 1; }
	.muscle-btn {
		background: none;
		border: 0;
		padding: 0;
		cursor: pointer;
		display: flex;
		flex-direction: column;
		align-items: center;
		gap: 5px;
		flex-shrink: 0;
		transition: transform var(--dur-1) var(--ease-out);
	}
	.muscle-btn:active { transform: scale(0.96); }
	.gif { width: 5.5rem; height: 5.5rem; object-fit: contain; border-radius: var(--r); background: white; }
	.muscle-sub-label {
		font-size: 11px;
		font-weight: 700;
		padding: 2px 7px;
		border-radius: 999px;
		background: rgba(255, 255, 255, 0.08);
		letter-spacing: .02em;
		display: inline-flex;
		align-items: center;
	}
</style>
