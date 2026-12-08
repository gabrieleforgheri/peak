<script lang="ts">
	import { onDestroy } from 'svelte'
	import { quintOut } from 'svelte/easing'
	import { generateProgram, MAX_FOCUS, MAX_MINUTES, MIN_MINUTES } from '@common/coach.ts'
	import type { CatalogEntry } from '@common/catalog.ts'
	import type { Equipment } from '@common/docs.ts'
	import { MUSCLE_INFO, MUSCLES, type Muscle } from '@common/muscle-info.ts'
	import { PROGRAM_GOALS, PROGRAM_LEVELS } from '@common/programs.ts'
	import { saveCoachProgram } from '../lib/actions.ts'
	import { loadCatalog } from '../lib/catalog.ts'
	import { EQUIPMENT_PRESETS, GOAL_HINTS, LEVEL_HINTS, PICKABLE, answersOf, draftOf, ownedCatalog, settingOf } from '../lib/coach.ts'
	import { EQUIPMENT_NAMES } from '../lib/filters.ts'
	import { reduced } from '../lib/fx.ts'
	import { lang, t, tn } from '../lib/i18n.ts'
	import { GOAL_NAMES, LEVEL_NAMES } from '../lib/programs.ts'
	import { back as goBack, go } from '../lib/router.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import CoachPreview from '../components/CoachPreview.svelte'
	import Icon from '../components/Icon.svelte'
	import Stepper from '../components/Stepper.svelte'

	/**
	 * Le domande dell'allenatore (10.1), una per schermata come il primo avvio, e in fondo l'anteprima della scheda. `redo`: si riparte dalle
	 * risposte salvate (Rifai le domande). Le risposte vivono qui, quindi tornando indietro dall'anteprima restano. Nel primo avvio (11.5)
	 * `onback` e `ondone` sostituiscono la navigazione: indietro dalla prima domanda e dopo il salvataggio.
	 */
	let { redo = false, onback, ondone }: { redo?: boolean; onback?: () => void; ondone?: () => void } = $props()

	const m = getModel()
	const PREVIEW = 6
	const d = $state(draftOf(redo ? m.settings.coach : null, m.settings.weeklyGoal))
	let step = $state(0)
	let dir = 1
	let saving = $state(false)
	let catalog = $state.raw<CatalogEntry[] | null>(null)
	let failed = $state(false)
	loadCatalog().then((c) => (catalog = c), () => (failed = true))
	const owned = ownedCatalog(m)

	// l'anteprima si calcola solo arrivandoci (e di nuovo se si torna e si cambia qualcosa)
	const preview = $derived(step === PREVIEW && catalog ? generateProgram(answersOf(d, m.settings.excludedExercises), catalog, owned) : null)

	let movedAt = 0
	const settled = () => Date.now() - movedAt > 400
	function to(n: number) { dir = n > step ? 1 : -1; step = n; movedAt = Date.now() }
	const prev = () => (step === 0 ? (onback ? onback() : goBack('allenamento/allenatore')) : to(step - 1))

	const same = (a: readonly Equipment[], b: readonly Equipment[]) => a.length === b.length && a.every((x) => b.includes(x))
	const toggleEquipment = (e: Equipment) => { d.equipment = d.equipment.includes(e) ? d.equipment.filter((x) => x !== e) : [...d.equipment, e] }
	const toggleFocus = (mu: Muscle) => { d.focus = d.focus.includes(mu) ? d.focus.filter((x) => x !== mu) : d.focus.length < MAX_FOCUS ? [...d.focus, mu] : d.focus }
	const muscleName = (mu: Muscle) => MUSCLE_INFO[mu][lang]

	async function save() {
		if (!preview || saving) return
		saving = true
		try {
			await saveCoachProgram(preview, settingOf(d, m.settings.coach?.deload ?? false))
			toast(t('Programma salvato e in uso.'), 2600, 'check')
			if (ondone) ondone()
			else go('allenamento/allenatore', true)
		} finally { saving = false }
	}

	let timer: ReturnType<typeof setTimeout> | undefined
	onDestroy(() => clearTimeout(timer))
	function pane(sign: 1 | -1) {
		return (_: Element) => {
			const r = reduced(), dr = dir
			return { duration: r ? 160 : 350, easing: quintOut, css: (v: number, u: number) => (r ? `opacity:${v}` : `opacity:${v};transform:translateX(${sign * dr * u * 36}px)`) }
		}
	}
	const paneIn = pane(1)
	const paneOut = pane(-1)
	const focusTitle = (node: HTMLElement) => { node.focus({ preventScroll: true }) }
</script>

{#snippet title(text: string, sub = '')}
	<h1 class="ob-title" tabindex="-1" use:focusTitle>{text}</h1>
	{#if sub}<p class="ob-sub">{sub}</p>{/if}
{/snippet}

<main class="ob" aria-label={t('Il tuo programma su misura')}>
	<header class="ob-head ob-col">
		<button class="ob-back" onclick={prev} aria-label={t('Indietro')}><Icon name="left" size={26} /></button>
		<div class="ob-prog" role="progressbar" aria-label={t('Passo {0} di {1}', step + 1, PREVIEW + 1)} aria-valuemin="1" aria-valuemax={PREVIEW + 1} aria-valuenow={step + 1} style="--p:{(step + 1) / (PREVIEW + 1)}"><i></i></div>
		<span class="end"></span>
	</header>

	<div class="ob-stage">
		{#key step}
			<div class="ob-pane" in:paneIn out:paneOut onoutrostart={(e) => ((e.currentTarget as HTMLElement).inert = true)}>
				{#if step === 0}
					<div class="ob-body"><div class="ob-col">
						{@render title(t('Che livello hai?'), t('Decide quante serie e quali esercizi.'))}
						<div class="opts" role="radiogroup" aria-label={t('Che livello hai?')}>
							{#each PROGRAM_LEVELS as v}
								<label class="opt" class:on={d.level === v}><input type="radio" name="level" value={v} checked={d.level === v} onchange={() => (d.level = v)} />
									<b>{LEVEL_NAMES[v]}</b><span class="small muted">{LEVEL_HINTS[v]}</span></label>
							{/each}
						</div>
					</div></div>

				{:else if step === 1}
					<div class="ob-body"><div class="ob-col">
						{@render title(t('Qual è il tuo obiettivo?'))}
						<div class="opts" role="radiogroup" aria-label={t('Qual è il tuo obiettivo?')}>
							{#each PROGRAM_GOALS as v}
								<label class="opt" class:on={d.goal === v}><input type="radio" name="goal" value={v} checked={d.goal === v} onchange={() => (d.goal = v)} />
									<b>{GOAL_NAMES[v]}</b><span class="small muted">{GOAL_HINTS[v]}</span></label>
							{/each}
						</div>
					</div></div>

				{:else if step === 2}
					<div class="ob-body"><div class="ob-col">
						{@render title(t('Cosa hai a disposizione?'), t('Il corpo libero c\'è sempre.'))}
						<div class="chips wrap" role="group" aria-label={t('Scorciatoie')}>
							{#each EQUIPMENT_PRESETS as p (p.id)}
								<button class="chip" class:on={same(d.equipment, p.equipment)} aria-pressed={same(d.equipment, p.equipment)} onclick={() => (d.equipment = [...p.equipment])}>{p.name}</button>
							{/each}
						</div>
						<div class="sec-title">{t('Attrezzi')}</div>
						<div class="chips wrap" role="group" aria-label={t('Attrezzi')}>
							{#each PICKABLE as e (e)}
								<button class="chip" class:on={d.equipment.includes(e)} aria-pressed={d.equipment.includes(e)} onclick={() => toggleEquipment(e)}>{EQUIPMENT_NAMES[e]}</button>
							{/each}
						</div>
					</div></div>

				{:else if step === 3}
					<div class="ob-body"><div class="ob-col ob-mid">
						{@render title(t('Quanti giorni a settimana?'))}
						<div class="nums" role="radiogroup" aria-label={t('Quanti giorni a settimana?')}>
							{#each [1, 2, 3, 4, 5, 6, 7] as n}
								<label class="num-opt" class:on={d.days === n}><input type="radio" name="days" value={n} checked={d.days === n} onchange={() => (d.days = n)} />{n}</label>
							{/each}
						</div>
					</div></div>

				{:else if step === 4}
					<div class="ob-body"><div class="ob-col ob-mid">
						{@render title(t('Quanto dura un allenamento?'), t('Peak tiene la scheda dentro questi minuti.'))}
						<div class="card minutes">
							<Stepper bind:value={d.minutes} step={5} min={MIN_MINUTES} max={MAX_MINUTES} integer unit={t('minuti')} />
						</div>
					</div></div>

				{:else if step === 5}
					<div class="ob-body"><div class="ob-col">
						{@render title(t('Quali muscoli vuoi curare?'), t('Facoltativo, al massimo {0}: avranno più serie.', MAX_FOCUS))}
						<div class="chips wrap mus" role="group" aria-label={t('Muscoli da curare')}>
							{#each MUSCLES as mu (mu)}
								{@const on = d.focus.includes(mu)}
								<button class="mchip" class:on style="--c:var(--{MUSCLE_INFO[mu].group})" aria-pressed={on} disabled={!on && d.focus.length >= MAX_FOCUS} onclick={() => toggleFocus(mu)}>
									{#if on}<Icon name="check" size={14} />{/if}{muscleName(mu)}
								</button>
							{/each}
						</div>
						<p class="small muted count">{tn(d.focus.length, '1 muscolo scelto', '{0} muscoli scelti')}</p>
					</div></div>

				{:else}
					<div class="ob-body"><div class="ob-col">
						{#if failed}
							<h1 class="ob-title" tabindex="-1" use:focusTitle>{t('Il catalogo non si carica: serve la connessione.')}</h1>
						{:else if !preview}
							<div class="empty">…</div>
						{:else}
							<h1 class="ob-title" tabindex="-1" use:focusTitle>{t('Ecco la tua scheda')}</h1>
							<div class="pv"><CoachPreview g={preview} catalog={catalog!} /></div>
						{/if}
					</div></div>
				{/if}
			</div>
		{/key}
	</div>

	<div class="ob-foot"><div class="ob-col">
		{#if step === PREVIEW}
			<button class="btn primary block ob-cta" disabled={!preview || saving} onclick={save}>{t('Salva e usa questa scheda')}</button>
		{:else}
			<button class="btn primary block ob-cta" onclick={() => settled() && to(step + 1)}>{step === 5 ? t('Vedi la scheda') : t('Continua')}</button>
		{/if}
	</div></div>
</main>

<style>
	.end { flex: none; width: 34px; }
	.opts { display: flex; flex-direction: column; gap: var(--s-m); margin-top: var(--s-xl); }
	.opt { position: relative; display: flex; flex-direction: column; gap: var(--s-xs); padding: var(--s-l); border-radius: var(--r); border: 2px solid var(--stroke); background: var(--card); color: var(--text);
		transition: transform var(--dur-1) var(--ease-out), background-color var(--dur-2) var(--ease-out), border-color var(--dur-2) var(--ease-out); }
	.opt b { font-size: var(--fs-headline); }
	.opt:active { transform: scale(0.98); }
	.opt.on { border-color: var(--accent); background: rgba(var(--accent-rgb), 0.1); }
	.opt:has(input:focus-visible), .num-opt:has(input:focus-visible) { outline: 2px solid var(--accent); outline-offset: 3px; }
	input[type='radio'] { position: absolute; opacity: 0; inset: 0; margin: 0; pointer-events: none; }
	.wrap { flex-wrap: wrap; overflow: visible; margin-inline: 0; padding-inline: 0; margin-top: var(--s-l); }
	.sec-title { margin-top: var(--s-xl); }
	.sec-title + .wrap { margin-top: 0; }
	.nums { display: flex; flex-wrap: wrap; justify-content: center; gap: var(--s-m); margin-top: var(--s-xl); }
	.num-opt { position: relative; flex: 0 0 calc((100% - 3 * var(--s-m)) / 4); aspect-ratio: 1; display: grid; place-items: center; border-radius: var(--r); border: 2px solid var(--stroke); background: var(--card); color: var(--text);
		font-size: var(--fs-display); font-weight: 900; font-variant-numeric: tabular-nums; transition: transform var(--dur-1) var(--ease-out), background-color var(--dur-2) var(--ease-out), border-color var(--dur-2) var(--ease-out); }
	.num-opt:active { transform: scale(0.95); }
	.num-opt.on { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
	.minutes { margin-top: var(--s-xl); }
	.mus { gap: var(--s-s); }
	.mchip { display: inline-flex; align-items: center; gap: var(--s-xs); min-height: 40px; padding: 0 var(--s-m); border-radius: var(--r-s); border: 1px solid color-mix(in srgb, var(--c) 45%, transparent); background: color-mix(in srgb, var(--c) 12%, transparent); color: var(--text); font-weight: 600; font-size: var(--fs-subhead); }
	.mchip.on { background: color-mix(in srgb, var(--c) 35%, transparent); border-color: var(--c); }
	.mchip[disabled] { opacity: 0.4; }
	.count { margin-top: var(--s-m); }
	.pv { margin-top: var(--s-m); }
</style>
