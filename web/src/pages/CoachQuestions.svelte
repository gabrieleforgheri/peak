<script lang="ts">
	import { onDestroy } from 'svelte'
	import { quintOut } from 'svelte/easing'
	import { COACH_DAY_OPTIONS, COACH_FOCUS_GROUPS, COACH_MINUTE_OPTIONS, COACH_PLACES, focusGroupOf, generateProgram, placeOf, RECOMMENDED_DAYS, RECOMMENDED_MINUTES } from '@common/coach.ts'
	import type { CatalogEntry } from '@common/catalog.ts'
	import { COACH_CARDIO, type Equipment } from '@common/docs.ts'
	import { PROGRAM_GOALS, PROGRAM_LEVELS } from '@common/programs.ts'
	import { addBodyWeight, saveCoachProgram } from '../lib/actions.ts'
	import { loadCatalog } from '../lib/catalog.ts'
	import { CARDIO_NAMES, FOCUS_GROUP_NAMES, GOAL_QUESTION_HINTS, GOAL_QUESTION_NAMES, LEVEL_HINTS, PICKABLE, PLACE_NAMES, answersOf, draftOf, minutesText, ownedCatalog, settingOf } from '../lib/coach.ts'
	import { EQUIPMENT_NAMES } from '../lib/filters.ts'
	import { fromUnit, toUnit, unit } from '../lib/fmt.ts'
	import { reduced } from '../lib/fx.ts'
	import { t } from '../lib/i18n.ts'
	import { LEVEL_NAMES } from '../lib/programs.ts'
	import { back as goBack, go } from '../lib/router.svelte.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import CoachPreview from '../components/CoachPreview.svelte'
	import Icon from '../components/Icon.svelte'
	import Stepper from '../components/Stepper.svelte'

	/**
	 * Le domande dell'allenatore (10.1, come il Trainer di Hevy), una per schermata come il primo avvio: obiettivo, esperienza, peso, giorni,
	 * cardio, durata, gruppo da curare, dove ti alleni, attrezzi; in fondo il riepilogo. `redo`: si riparte dalle risposte salvate (Rifai le
	 * domande). Le risposte vivono qui, quindi tornando indietro dal riepilogo restano. Nel primo avvio (11.5) `onback` e `ondone` sostituiscono
	 * la navigazione: indietro dalla prima domanda e dopo il salvataggio.
	 */
	let { redo = false, onback, ondone }: { redo?: boolean; onback?: () => void; ondone?: () => void } = $props()

	const m = getModel()
	const SUMMARY = 9
	const WEIGHT = 2
	// chi ha già una pesata (per esempio dalle pagine del primo avvio) non se la sente chiedere di nuovo; deciso all'apertura
	const skipWeight = m.bodyweights.length > 0
	const d = $state(draftOf(redo ? m.settings.coach : null, m.settings.weeklyGoal))
	// l'ultima pesata (o 75 kg), nell'unità scelta; si salva solo se la tocchi
	const lastKg = m.bodyweights.reduce<{ dateMs: number; weight: number } | null>((best, b) => (!best || b.dateMs > best.dateMs ? b : best), null)?.weight ?? 75
	let weight = $state(toUnit(lastKg))
	let weightTouched = $state(false)
	let step = $state(0)
	let dir = 1
	let saving = $state(false)
	let showPlan = $state(false)
	let catalog = $state.raw<CatalogEntry[] | null>(null)
	let failed = $state(false)
	loadCatalog().then((c) => (catalog = c), () => (failed = true))
	const owned = ownedCatalog(m)

	// il riepilogo calcola la scheda solo arrivandoci (e di nuovo se si torna e si cambia qualcosa)
	const preview = $derived(step === SUMMARY && catalog ? generateProgram(answersOf(d, m.settings.excludedExercises), catalog, owned) : null)
	const place = $derived(placeOf(d.equipment))
	const group = $derived(focusGroupOf(d.focus))
	const levelIndex = $derived(PROGRAM_LEVELS.indexOf(d.level) + 1)

	let movedAt = 0
	const settled = () => Date.now() - movedAt > 400
	function to(n: number) { dir = n > step ? 1 : -1; step = skipWeight && n === WEIGHT ? n + dir : n; movedAt = Date.now() }
	const total = SUMMARY + (skipWeight ? 0 : 1)
	const shown = $derived(step + (skipWeight && step > WEIGHT ? 0 : 1))
	const prev = () => (step === 0 ? (onback ? onback() : goBack('allenamento/allenatore')) : to(step - 1))

	const toggleEquipment = (e: Equipment) => { d.equipment = d.equipment.includes(e) ? d.equipment.filter((x) => x !== e) : [...d.equipment, e] }
	const days = $derived(COACH_DAY_OPTIONS.includes(d.days as never) ? [...COACH_DAY_OPTIONS] : [...COACH_DAY_OPTIONS, d.days])
	const minutes = $derived(COACH_MINUTE_OPTIONS.includes(d.minutes as never) ? [...COACH_MINUTE_OPTIONS] : [...COACH_MINUTE_OPTIONS, d.minutes])

	async function save() {
		if (!preview || saving) return
		saving = true
		try {
			await saveCoachProgram(preview, settingOf(d, m.settings.coach?.deload ?? false))
			// il peso si scrive solo se l'hai toccato (e dentro i limiti del server): il valore di partenza non è una pesata
			const kg = fromUnit(weight)
			if (weightTouched && kg >= 20 && kg <= 400) addBodyWeight(kg, Date.now())
			toast(t('Programma salvato e in uso.'), 2600, 'check')
			if (ondone) ondone()
			else go('allenamento/allenatore', true)
		} catch (e) { saving = false; throw e } // riuscito: resta spento fino al cambio pagina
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

{#snippet opt(name: string, hint: string, on: boolean, group: string, pick: () => void)}
	<label class="opt" class:on><input type="radio" name={group} checked={on} onchange={pick} /><b>{name}</b>{#if hint}<span class="small muted">{hint}</span>{/if}</label>
{/snippet}

<main class="ob" aria-label={t('Il tuo programma su misura')}>
	<header class="ob-head ob-col">
		<button class="ob-back" onclick={prev} aria-label={t('Indietro')}><Icon name="left" size={26} /></button>
		<div class="ob-prog" role="progressbar" aria-label={t('Passo {0} di {1}', shown, total)} aria-valuemin="1" aria-valuemax={total} aria-valuenow={shown} style="--p:{shown / total}"><i></i></div>
		<span class="end"></span>
	</header>

	<div class="ob-stage">
		{#key step}
			<div class="ob-pane" in:paneIn out:paneOut onoutrostart={(e) => ((e.currentTarget as HTMLElement).inert = true)}>
				{#if step === 0}
					<div class="ob-body"><div class="ob-col">
						{@render title(t('Qual è il tuo obiettivo principale?'))}
						<div class="opts" role="radiogroup" aria-label={t('Qual è il tuo obiettivo principale?')}>
							{#each ['muscle', 'strength', 'fitness'] as const as v (v)}
								{@render opt(GOAL_QUESTION_NAMES[v], GOAL_QUESTION_HINTS[v], d.goal === v, 'goal', () => (d.goal = v))}
							{/each}
						</div>
					</div></div>

				{:else if step === 1}
					<div class="ob-body"><div class="ob-col">
						{@render title(t('Che esperienza hai?'), t('Decide quante serie e quali esercizi.'))}
						<div class="opts" role="radiogroup" aria-label={t('Che esperienza hai?')}>
							{#each PROGRAM_LEVELS as v (v)}
								{@render opt(LEVEL_NAMES[v], LEVEL_HINTS[v], d.level === v, 'level', () => (d.level = v))}
							{/each}
						</div>
					</div></div>

				{:else if step === WEIGHT}
					<div class="ob-body"><div class="ob-col ob-mid">
						{@render title(t('Quanto pesi?'), t('I tuoi dati sono privati e al sicuro.'))}
						<div class="card minutes">
							<Stepper bind:value={weight} step={unit() === 'kg' ? 0.1 : 0.2} min={unit() === 'kg' ? 20 : 44} max={unit() === 'kg' ? 400 : 880} unit={unit()} onchange={() => (weightTouched = true)} />
						</div>
						<p class="small muted count">{t('Se lo cambi, lo salvo come pesata di oggi.')}</p>
					</div></div>

				{:else if step === 3}
					<div class="ob-body"><div class="ob-col ob-mid">
						{@render title(t('Quante volte a settimana vuoi allenarti?'))}
						<div class="nums" role="radiogroup" aria-label={t('Quante volte a settimana vuoi allenarti?')}>
							{#each days as n (n)}
								<label class="num-opt" class:on={d.days === n}><input type="radio" name="days" value={n} checked={d.days === n} onchange={() => (d.days = n)} />
									<span>{n}</span><small>{n === RECOMMENDED_DAYS ? t('Consigliato') : ''}</small></label>
							{/each}
						</div>
					</div></div>

				{:else if step === 4}
					<div class="ob-body"><div class="ob-col">
						{@render title(t('Vuoi aggiungere del cardio agli allenamenti?'))}
						<div class="opts" role="radiogroup" aria-label={t('Vuoi aggiungere del cardio agli allenamenti?')}>
							{#each COACH_CARDIO as v (v)}
								{@render opt(CARDIO_NAMES[v], '', d.cardio === v, 'cardio', () => (d.cardio = v))}
							{/each}
						</div>
					</div></div>

				{:else if step === 5}
					<div class="ob-body"><div class="ob-col">
						{@render title(t('Quanto devono durare gli allenamenti?'), t('Peak tiene la scheda dentro questi minuti.'))}
						<div class="opts" role="radiogroup" aria-label={t('Quanto devono durare gli allenamenti?')}>
							{#each minutes as v (v)}
								{@render opt(minutesText(v), v === RECOMMENDED_MINUTES ? t('Consigliato') : '', d.minutes === v, 'minutes', () => (d.minutes = v))}
							{/each}
						</div>
					</div></div>

				{:else if step === 6}
					<div class="ob-body"><div class="ob-col">
						{@render title(t('Su quale gruppo muscolare vuoi concentrarti?'), t('La scheda sarà completa, ma puoi dare più attenzione a un gruppo.'))}
						<div class="opts" role="radiogroup" aria-label={t('Su quale gruppo muscolare vuoi concentrarti?')}>
							{#each COACH_FOCUS_GROUPS as g (g.id)}
								{@render opt(FOCUS_GROUP_NAMES[g.id], '', group === g.id, 'focus', () => (d.focus = [...g.muscles]))}
							{/each}
							{#if group === null}
								{@render opt(t('Muscoli scelti prima ({0})', d.focus.length), '', true, 'focus', () => {})}
							{/if}
						</div>
					</div></div>

				{:else if step === 7}
					<div class="ob-body"><div class="ob-col">
						{@render title(t('Dove ti alleni?'), t('Scegli dove ti alleni di solito.'))}
						<div class="opts" role="radiogroup" aria-label={t('Dove ti alleni?')}>
							{#each COACH_PLACES as p (p.id)}
								{@render opt(PLACE_NAMES[p.id].name, PLACE_NAMES[p.id].hint, place === p.id, 'place', () => (d.equipment = [...p.equipment]))}
							{/each}
						</div>
					</div></div>

				{:else if step === 8}
					<div class="ob-body"><div class="ob-col">
						{@render title(t('Personalizza gli attrezzi'), t('Il corpo libero c\'è sempre. Puoi cambiare la scelta più avanti.'))}
						<div class="chips wrap" role="group" aria-label={t('Attrezzi')}>
							{#each PICKABLE as e (e)}
								<button class="chip" class:on={d.equipment.includes(e)} aria-pressed={d.equipment.includes(e)} onclick={() => toggleEquipment(e)}>{EQUIPMENT_NAMES[e]}</button>
							{/each}
						</div>
					</div></div>

				{:else}
					<div class="ob-body"><div class="ob-col">
						{#if failed}
							<h1 class="ob-title" tabindex="-1" use:focusTitle>{t('Il catalogo non si carica: serve la connessione.')}</h1>
						{:else if !preview}
							<div class="empty">…</div>
						{:else}
							{@render title(t('Il tuo programma'), t('Su misura per il tuo livello, con il progresso incluso.'))}
							<div class="cards">
								<div class="card sum"><Icon name="target" size={20} /><span class="small muted">{t('Obiettivo')}</span><b>{GOAL_QUESTION_NAMES[d.goal]}</b></div>
								<div class="card sum"><Icon name="dumbbell" size={20} /><span class="small muted">{t('Attrezzatura')}</span><b>{place ? PLACE_NAMES[place].name : t('Personalizzata')}</b></div>
								<div class="card sum"><Icon name="chart" size={20} /><span class="small muted">{t('Livello')}</span><b>{LEVEL_NAMES[d.level]}</b>
									<div class="bar">{#each [1, 2, 3] as i}<i class:on={i <= levelIndex}></i>{/each}</div></div>
								<div class="card sum"><Icon name="calendar" size={20} /><span class="small muted">{t('Allenamenti a settimana')}</span><b>{d.days}</b>
									<div class="bar">{#each [1, 2, 3, 4, 5, 6, 7] as i}<i class:on={i <= d.days}></i>{/each}</div></div>
							</div>
							<div class="sec-title">{t('Strategia di allenamento')}</div>
							<div class="card strat">
								<div><b>{t('Sovraccarico progressivo')}</b><span class="small muted">{t('Aumenta gradualmente peso o ripetizioni per continuare a migliorare.')}</span></div>
								<div><b>{t('Report dei progressi')}</b><span class="small muted">{t('Guarda come migliori, così sai sempre a che punto sei.')}</span></div>
								<div><b>{t('Consigli dell\'allenatore')}</b><span class="small muted">{t('Suggerimenti su quando cambiare o sostituire gli esercizi.')}</span></div>
							</div>
							<button class="link" onclick={() => (showPlan = !showPlan)} aria-expanded={showPlan}>{showPlan ? t('Nascondi gli esercizi') : t('Vedi gli esercizi della scheda')}</button>
							{#if showPlan}<div class="pv"><CoachPreview g={preview} catalog={catalog!} /></div>{/if}
						{/if}
					</div></div>
				{/if}
			</div>
		{/key}
	</div>

	<div class="ob-foot"><div class="ob-col">
		{#if step === SUMMARY}
			<button class="btn primary block ob-cta" disabled={!preview || saving} onclick={save}>{t('Salva e usa questa scheda')}</button>
		{:else}
			<button class="btn primary block ob-cta" onclick={() => settled() && to(step + 1)}>{step === SUMMARY - 1 ? t('Vedi il riepilogo') : t('Continua')}</button>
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
	.nums { display: grid; grid-template-columns: repeat(3, 1fr); gap: var(--s-m); margin-top: var(--s-xl); }
	.num-opt { position: relative; aspect-ratio: 1; display: flex; flex-direction: column; align-items: center; justify-content: center; border-radius: var(--r); border: 2px solid var(--stroke); background: var(--card); color: var(--text);
		transition: transform var(--dur-1) var(--ease-out), background-color var(--dur-2) var(--ease-out), border-color var(--dur-2) var(--ease-out); }
	.num-opt span { font-size: var(--fs-display); font-weight: 900; font-variant-numeric: tabular-nums; }
	.num-opt small { font-size: var(--fs-caption); min-height: 1em; }
	.num-opt:active { transform: scale(0.95); }
	.num-opt.on { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
	.minutes { margin-top: var(--s-xl); }
	.count { margin-top: var(--s-m); }
	.cards { display: grid; grid-template-columns: 1fr 1fr; gap: var(--s-m); margin-top: var(--s-l); }
	.sum { display: flex; flex-direction: column; gap: var(--s-s); padding: var(--s-m); }
	.bar { display: flex; gap: var(--s-xs); }
	.bar i { flex: 1; height: var(--s-xs); border-radius: var(--r-s); background: var(--stroke); }
	.bar i.on { background: var(--accent); }
	.strat { display: flex; flex-direction: column; gap: var(--s-m); padding: var(--s-m); margin-top: var(--s-s); }
	.strat div { display: flex; flex-direction: column; gap: var(--s-xs); }
	.link { margin-top: var(--s-l); color: var(--accent); font-weight: 600; text-align: left; }
	.pv { margin-top: var(--s-m); }
</style>
