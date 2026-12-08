<script module lang="ts">
	export type ProfileStep = 'units' | 'sex' | 'birth' | 'height' | 'weight'
</script>

<script lang="ts">
	import { cmToFtIn, ftInToCm } from '@common/onboarding.ts'
	import { addBodyWeight, setSetting } from '../lib/actions.ts'
	import { fromUnit, toUnit } from '../lib/fmt.ts'
	import { t } from '../lib/i18n.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import Ruler from './Ruler.svelte'
	import Wheel from './Wheel.svelte'

	/**
	 * Una pagina del profilo (HEVY 11.2-11.3), uguale nel primo avvio e in «Completa il profilo» (11.8): unità, sesso, anno di nascita,
	 * altezza, peso corporeo. Corpo e piede dello schermo `.ob`; ogni dato si può saltare e resta privato. `onnext` quando si va avanti.
	 */
	let { page, onnext }: { page: ProfileStep; onnext: () => void } = $props()

	const m = getModel()
	const s = $derived(m.settings)
	const focusTitle = (node: HTMLElement) => { node.focus({ preventScroll: true }) }

	// anno di nascita: dai 10 anni in giù, fino al limite di parseDoc
	const YEAR_MAX = Math.min(2025, new Date().getFullYear() - 10)
	const years = Array.from({ length: YEAR_MAX - 1930 + 1 }, (_, i) => ({ v: YEAR_MAX - i, text: String(YEAR_MAX - i) }))
	let year = $state(m.settings.birthYear || 1995)

	// altezza: in cm interi nei dati; in pollici la ruota va di pollice in pollice
	const heights = $derived(
		s.lengthUnit === 'in'
			? Array.from({ length: 86 - 48 + 1 }, (_, i) => { const ft = Math.floor((48 + i) / 12), inch = (48 + i) % 12; return { v: ftInToCm(ft, inch), text: `${ft}′ ${inch}″` } })
			: Array.from({ length: 220 - 120 + 1 }, (_, i) => ({ v: 120 + i, text: `${120 + i} cm` })),
	)
	let height = $state(m.settings.height || 170)
	$effect(() => {
		// passando ai pollici il valore va sulla griglia dei pollici
		if (s.lengthUnit === 'in') { const f = cmToFtIn(height); const v = ftInToCm(f.ft, f.inch); if (v !== height) height = v }
	})

	// peso corporeo: nell'unità scelta, si salva in kg come una pesata di oggi
	const last = m.bodyweights.length ? m.bodyweights.reduce((a, b) => (a.dateMs > b.dateMs ? a : b)).weight : 70
	let weight = $state(toUnit(last))
	const WMIN = $derived(s.unit === 'lb' ? 66 : 30)
	const WMAX = $derived(s.unit === 'lb' ? 550 : 250)

	function pickSex(v: 'm' | 'f') { setSetting('sex', v); onnext() }
</script>

{#if page === 'units'}
	<div class="ob-body"><div class="ob-col ob-mid">
		<h1 class="ob-title" tabindex="-1" use:focusTitle>{t('Le tue unità')}</h1>
		<p class="ob-sub">{t('Le cambi quando vuoi dalle impostazioni.')}</p>
		<div class="grp">
			<div class="lbl">{t('Peso')}</div>
			<div class="seg" role="radiogroup" aria-label={t('Peso')}>
				{#each [['kg', 'kg'], ['lb', 'lb']] as [v, label]}<button role="radio" aria-checked={s.unit === v} class:on={s.unit === v} onclick={() => setSetting('unit', v as 'kg' | 'lb')}>{label}</button>{/each}
			</div>
			<div class="lbl">{t('Misure del corpo')}</div>
			<div class="seg" role="radiogroup" aria-label={t('Misure del corpo')}>
				{#each [['cm', 'cm'], ['in', 'in']] as [v, label]}<button role="radio" aria-checked={s.lengthUnit === v} class:on={s.lengthUnit === v} onclick={() => setSetting('lengthUnit', v as 'cm' | 'in')}>{label}</button>{/each}
			</div>
		</div>
	</div></div>
	<div class="ob-foot"><div class="ob-col"><button class="btn primary block ob-cta" onclick={onnext}>{t('Continua')}</button></div></div>

{:else if page === 'sex'}
	<div class="ob-body"><div class="ob-col ob-mid">
		<h1 class="ob-title" tabindex="-1" use:focusTitle>{t('Sesso')}</h1>
		<p class="ob-sub">{t('Serve a confrontare la tua forza con chi ti somiglia. Resta privato: non esce mai verso gli amici.')}</p>
		<div class="choices">
			<button class="choice" class:on={s.sex === 'm'} aria-pressed={s.sex === 'm'} onclick={() => pickSex('m')}>{t('Uomo')}</button>
			<button class="choice" class:on={s.sex === 'f'} aria-pressed={s.sex === 'f'} onclick={() => pickSex('f')}>{t('Donna')}</button>
		</div>
	</div></div>
	<div class="ob-foot"><div class="ob-col"><button class="btn block ob-cta" onclick={onnext}>{t('Salta')}</button></div></div>

{:else if page === 'birth'}
	<div class="ob-body"><div class="ob-col ob-mid">
		<h1 class="ob-title" tabindex="-1" use:focusTitle>{t('Anno di nascita')}</h1>
		<p class="ob-sub">{t('Resta privato: non esce mai verso gli amici.')}</p>
		<div class="pick"><Wheel items={years} bind:value={year} label={t('Anno di nascita')} /></div>
	</div></div>
	<div class="ob-foot"><div class="ob-col">
		<button class="btn primary block ob-cta" onclick={() => { setSetting('birthYear', year); onnext() }}>{t('Continua')}</button>
		<button class="btn block" onclick={onnext}>{t('Salta')}</button>
	</div></div>

{:else if page === 'height'}
	<div class="ob-body"><div class="ob-col ob-mid">
		<h1 class="ob-title" tabindex="-1" use:focusTitle>{t('Altezza')}</h1>
		<p class="ob-sub">{t('Resta privata: non esce mai verso gli amici.')}</p>
		<div class="pick"><Wheel items={heights} bind:value={height} label={t('Altezza')} /></div>
	</div></div>
	<div class="ob-foot"><div class="ob-col">
		<button class="btn primary block ob-cta" onclick={() => { setSetting('height', height); onnext() }}>{t('Continua')}</button>
		<button class="btn block" onclick={onnext}>{t('Salta')}</button>
	</div></div>

{:else}
	<div class="ob-body"><div class="ob-col ob-mid">
		<h1 class="ob-title" tabindex="-1" use:focusTitle>{t('Peso corporeo')}</h1>
		<p class="ob-sub">{t('Diventa la prima pesata delle tue misure. Resta privato.')}</p>
		<div class="big num">{weight.toLocaleString(undefined, { minimumFractionDigits: 1, maximumFractionDigits: 1 })} <small>{s.unit}</small></div>
		<Ruler bind:value={weight} min={WMIN} max={WMAX} step={0.1} label={s.unit === 'lb' ? 10 : 5} name={t('Peso corporeo')} />
	</div></div>
	<div class="ob-foot"><div class="ob-col">
		<button class="btn primary block ob-cta" onclick={() => { addBodyWeight(fromUnit(weight), Date.now()); onnext() }}>{t('Continua')}</button>
		<button class="btn block" onclick={onnext}>{t('Salta')}</button>
	</div></div>
{/if}

<style>
	.grp { display: flex; flex-direction: column; gap: var(--s-s); margin-top: var(--s-xl); }
	.lbl { font-weight: 700; margin-top: var(--s-s); }
	.choices { display: flex; flex-direction: column; gap: var(--s-m); margin-top: var(--s-xl); }
	.choice { min-height: 64px; border-radius: var(--r-l); border: 2px solid var(--stroke); background: var(--card); color: var(--text); font-size: var(--fs-title); font-weight: 800; }
	.choice.on { border-color: var(--accent); background: rgba(var(--accent-rgb), 0.12); }
	.pick { margin-top: var(--s-xl); }
	.big { margin-top: var(--s-xl); text-align: center; font-size: var(--fs-display); font-weight: 900; }
	.big small { font-size: var(--fs-title); color: var(--text-2); }
</style>
