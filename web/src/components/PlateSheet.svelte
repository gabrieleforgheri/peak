<script lang="ts">
	import { defaultBarWeightFor, nearestLoadable, plateMode, round2, toDisplay } from '@common/domain.ts'
	import { suggestedGlyph } from '@common/glyph.ts'
	import { setSetting } from '../lib/actions.ts'
	import { stepOf } from '../lib/derive.ts'
	import { fmtFor } from '../lib/fmt.ts'
	import { locale, t } from '../lib/i18n.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import type { Ex } from '../lib/types.ts'
	import Icon from './Icon.svelte'
	import PlateBar from './PlateBar.svelte'
	import PlateChips from './PlateChips.svelte'
	import Sheet from './Sheet.svelte'
	import Stepper from './Stepper.svelte'

	/**
	 * Dal tasto sopra la tastiera del peso: il disegno della sbarra con i dischi, i dischi e le sbarre da accendere e spegnere, e il peso montabile
	 * piu' vicino quando quello scritto non si puo' fare. `kg` e' il totale scritto nel campo; `onuse` riceve il totale (kg) scelto.
	 */
	let { ex, kg, onuse, onclose }: { ex: Ex; kg: number | null; onuse: (kg: number) => void; onclose: () => void } = $props()
	const m = $derived(getModel())
	const { fromUnit, toUnit, unit } = fmtFor(() => ex)
	const nf = (v: number) => new Intl.NumberFormat(locale, { maximumFractionDigits: 2 }).format(v)

	const exBarKg = ex.barWeight ?? defaultBarWeightFor(ex.glyphName ?? suggestedGlyph(ex.name, ex.muscleGroup), ex.name)
	const mode = plateMode(ex.glyphName ?? suggestedGlyph(ex.name, ex.muscleGroup), ex.name, exBarKg, ex.plateLoaded)
	// la sbarra scelta qui vale per il disegno e il calcolo, non cambia il macchinario
	const bars = $derived([
		...(mode?.bar && exBarKg > 0 ? [{ id: 'ex', name: t('Del macchinario'), kg: exBarKg }] : []),
		{ id: 'none', name: t('Nessuna'), kg: 0 },
		...m.settings.bars.map((b) => ({ id: b.id, name: b.name, kg: b.weight })),
	])
	let barId = $state(mode?.bar && exBarKg > 0 ? 'ex' : 'none')
	const bar = $derived(toUnit((bars.find((b) => b.id === barId) ?? bars[0]!).kg))
	const plates = $derived(m.settings.availablePlates.map((p) => round2(toDisplay(p, ex.unit ?? m.settings.unit))))

	let total = $state(kg ? toUnit(kg) : 0)
	const near = $derived(nearestLoadable(total, bar, plates))
	const lone = $derived(near.exact || total <= 0)

	// sbarre su misura: nome e peso, al massimo 12
	let name = $state('')
	let weight = $state('')
	function addBar() {
		const w = Number(weight.trim().replace(',', '.'))
		const n = name.trim().slice(0, 30)
		if (!n || !(w >= 0) || weight.trim() === '' || !Number.isFinite(w) || m.settings.bars.length >= 12) return
		const id = crypto.randomUUID().toUpperCase()
		setSetting('bars', [...m.settings.bars, { id, name: n, weight: Math.min(200, fromUnit(round2(w))) }])
		barId = id
		name = ''; weight = ''
	}
	function dropBar(id: string) {
		setSetting('bars', m.settings.bars.filter((b) => b.id !== id))
		if (barId === id) barId = bars[0]!.id
	}
	const use = (u: number) => { onuse(fromUnit(u)); onclose() }
</script>

<Sheet title={t('Calcolatore dischi')} {onclose}>
	<div class="stack">
		<p class="small muted">{ex.name}</p>
		<div class="card">
			<div class="sec-title" style="margin-top:0">{t('Carico totale')}</div>
			<Stepper bind:value={total} step={stepOf(ex, m)} min={0} max={Math.floor(toUnit(2000) * 100) / 100} unit={unit()} />
		</div>
		{#if total > 0}<PlateBar {total} {bar} {plates} unit={unit()} />{/if}

		{#if !lone}
			<div class="card near" role="status">
				<div class="small">{t('Con questi dischi {0} {1} non si può montare.', nf(total), unit())}</div>
				<div class="row wrap">
					<button class="btn" onclick={() => use(near.below)}>{t('Usa')} {nf(near.below)}</button>
					{#if near.above !== null}<button class="btn" onclick={() => use(near.above!)}>{t('Usa')} {nf(near.above)}</button>{/if}
				</div>
				<div class="small muted">{t('Il più vicino: {0} {1}.', nf(near.nearest), unit())}</div>
			</div>
		{:else if total > 0}
			<button class="btn primary block" onclick={() => use(total)}>{t('Usa')} {nf(total)} {unit()}</button>
		{/if}

		<div class="field"><span class="sec-title" style="margin:0 4px 6px">{t('Sbarra')}</span>
			<div class="chips wrap" role="group" aria-label={t('Sbarra')}>
				{#each bars as b (b.id)}
					<span class="bchip">
						<button class="chip" class:on={barId === b.id} aria-pressed={barId === b.id} onclick={() => (barId = b.id)}>{b.name}{b.kg > 0 ? ` · ${nf(toUnit(b.kg))}` : ''}</button>
						{#if b.id !== 'ex' && b.id !== 'none'}<button class="icon-btn" onclick={() => dropBar(b.id)} aria-label={t('Togli la sbarra {0}', b.name)}><Icon name="x" size={16} /></button>{/if}
					</span>
				{/each}
			</div>
			{#if m.settings.bars.length < 12}
				<div class="row" style="margin-top:var(--s-s)">
					<input class="input" placeholder={t('Nome (EZ, corta…)')} aria-label={t('Nome della sbarra')} maxlength="30" bind:value={name} />
					<input class="input num w" inputmode="decimal" placeholder={unit()} aria-label={t('Peso della sbarra')} bind:value={weight} onkeydown={(e) => e.key === 'Enter' && addBar()} />
					<button class="btn" onclick={addBar} disabled={!name.trim() || !weight.trim()}>{t('Aggiungi')}</button>
				</div>
			{/if}
		</div>

		<div class="field"><span class="sec-title" style="margin:0 4px 6px">{t('Dischi disponibili')}</span><PlateChips unit={unit()} /></div>
	</div>
</Sheet>

<style>
	.near { display: flex; flex-direction: column; gap: var(--s-s); border-color: var(--accent); }
	.row.wrap { flex-wrap: wrap; }
	.chips.wrap { flex-wrap: wrap; overflow: visible; }
	.bchip { display: inline-flex; align-items: center; gap: var(--s-xs); }
	.bchip .chip { min-height: 44px; }
	.bchip .icon-btn { width: 44px; height: 44px; }
	.w { max-width: 96px; }
</style>
